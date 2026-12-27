%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_body).

-moduledoc "Lazy HTTP entity, decoded cache and explicit release. Iterators have no process.".

-behaviour(gen_server).

-export([
    open/4,
    buffered/4,
    cached/4,
    valid_limits/1,
    configure_agent_stream/2,
    read/1,
    read_controlled/2,
    text/1,
    json/1,
    parse/1, parse/2,
    content/1,
    metadata/1,
    encoding/1,
    charset_encoding/1,
    is_closed/1,
    close/1,
    release/1,
    with/2,
    with_page/2,
    iter_bytes/1, iter_bytes/2,
    iter_raw/1, iter_raw/2,
    iter_text/1, iter_text/2,
    iter_lines/1,
    next/1,
    fold/3,
    write_to_file/2,
    stream_to_file/3
]).
-export([init/1, handle_call/3, handle_cast/2, handle_info/2, terminate/2, format_status/1]).

-export_type([body/0, reader/0, limits/0]).

-doc "Caller-owned response body. Release it when consumption ends, including on early exit.".
-opaque body() :: #{'$openai_body' := true, pid := pid(), ref := reference()}.
-doc "Single-pass body reader. Continue with the generation returned by the last read.".
-opaque reader() :: #{
    '$openai_body_reader' := true,
    body := body(),
    id := reference(),
    generation := reference(),
    kind := bytes | raw | text | lines,
    size := pos_integer() | null,
    offset := non_neg_integer(),
    buffer := binary(),
    eof := boolean(),
    text_state := map()
}.
%% One actual network/EOF progress packet. The existing reader and actor state
%% remain separate arguments; opaque public handles are not inspected elsewhere.
-type reader_input() :: #{bytes := binary(), eof := boolean()}.
-type cursor_reader() :: #{
    '$openai_body_reader' := true,
    body := body(),
    id := cursor,
    kind := bytes,
    size := null,
    offset := non_neg_integer(),
    buffer := binary(),
    eof := boolean(),
    text_state := map()
}.

-doc "Byte budgets for wire data, decoded content and individual lines.".
-type limits() :: #{
    raw_bytes => non_neg_integer() | null,
    decoded_bytes => non_neg_integer() | null,
    line_bytes => non_neg_integer() | null
}.

-define(CLEANUP, 2000).

-type state() :: #{
    owner := pid(),
    ref := reference(),
    opened := boolean(),
    closed := boolean(),
    eof := boolean(),
    error := undefined | {error, openai:error()},
    raw_count := non_neg_integer(),
    decoded_count := non_neg_integer(),
    limits := limits(),
    atom() => term()
}.

-type call_result() ::
    {reply, term(), state()} | {noreply, state()} | {stop, normal, term(), state()}.

%% Read the entire response within the buffering limits and finish network cleanup.
-doc false.
-spec buffered(openai:client(), map(), map(), atom()) -> openai:result().
buffered(Client, Request, Options, Cast) ->
    case valid_limits(maps:get(body_limits, Options, #{})) of
        false -> error_value(invalid_argument);
        true -> buffered_start(Client, Request, Options, Cast)
    end.

%% Start buffered consumption with the selected parser and limits.
-spec buffered_start(openai:client(), openai_request:request(), map(), atom()) -> openai:result().
buffered_start(Client, Request, Options, Cast) ->
    BodyRef = make_ref(),
    case
        gen_server:start(?MODULE, {self(), BodyRef, Client, Request, Options, {buffered, Cast}}, [])
    of
        {ok, BodyPid} ->
            MonitorRef = monitor(process, BodyPid),
            try
                Handle = #{'$openai_body' => true, pid => BodyPid, ref => BodyRef},
                Result = call(Handle, open),
                case release(Handle) of
                    ok ->
                        receive
                            {'DOWN', MonitorRef, process, BodyPid, _} -> Result
                        after ?CLEANUP -> error_value(cleanup_timeout)
                        end;
                    Error ->
                        Error
                end
            after
                demonitor(MonitorRef, [flush])
            end;
        _ ->
            error_value(internal_error)
    end.

-type post_parser() :: fun(
    (openai_response:response()) -> {ok, openai_response:response()} | {error, openai:error()}
).

%% Open a caller-owned response body for incremental reading and explicit close.
-doc false.
-spec open(openai:client(), map(), map(), atom() | {structured, atom(), post_parser()}) ->
    {ok, body()} | {error, openai:error()}.
open(Client, Request, Options, Mode) ->
    Limits = maps:get(body_limits, Options, #{}),
    case valid_limits(Limits) of
        false ->
            error_value(invalid_argument);
        true ->
            Ref = make_ref(),
            case gen_server:start(?MODULE, {self(), Ref, Client, Request, Options, Mode}, []) of
                {ok, Pid} -> call(#{'$openai_body' => true, pid => Pid, ref => Ref}, open);
                _ -> error_value(internal_error)
            end
    end.

%% Create a body handle backed by already available response bytes.
-doc false.
-spec cached(openai_response:response(), atom(), post_parser(), limits() | null | undefined) ->
    {ok, body()} | {error, openai:error()}.
cached(Response, Mode, Parser, Limits0) ->
    case valid_limits(Limits0) of
        false ->
            error_value(invalid_argument);
        true ->
            Limits =
                case Limits0 of
                    RequestedLimits when is_map(RequestedLimits) -> RequestedLimits;
                    _ -> #{}
                end,
            Raw = openai_response:body(Response),
            Meta = openai_response:metadata(Response),
            case within(byte_size(Raw), raw_bytes, Limits) of
                false ->
                    error_value(body_too_large);
                true ->
                    case
                        openai_content:decode_unbounded(
                            Raw, maps:get(headers, Meta), maps:get(decoded_bytes, Limits, null)
                        )
                    of
                        {ok, Bytes} ->
                            BodyRef = make_ref(),
                            case
                                gen_server:start(
                                    ?MODULE,
                                    {cached, self(), BodyRef, Raw, Bytes, Meta, Mode, Parser,
                                        Limits},
                                    []
                                )
                            of
                                {ok, BodyPid} ->
                                    {ok, #{'$openai_body' => true, pid => BodyPid, ref => BodyRef}};
                                _ ->
                                    error_value(invalid_response)
                            end;
                        Error ->
                            Error
                    end
            end
    end.

-doc "Read and cache all decoded bytes. Repeated full reads do not perform HTTP.".
-spec read(body()) -> {ok, binary()} | {error, openai:error()}.
read(Body) ->
    call(Body, read).

%% Read under caller control while preserving borrowed body ownership on interruption.
-doc false.
-spec read_controlled(body() | openai_response:response(), fun(() -> ok | {error, atom()})) ->
    {ok, binary()} | {error, openai:error()}.
read_controlled(#{'$openai_body' := true, pid := Pid, ref := Ref} = Body, Check) when
    is_pid(Pid), node(Pid) =:= node(), is_function(Check, 0)
->
    case Check() of
        ok ->
            Ticket = make_ref(),
            Request = gen_server:send_request(Pid, {body, Ref, {controlled_read, Ticket}}),
            controlled_wait(Body, Ticket, Request, Check);
        {error, Kind} when is_atom(Kind) -> error_value(Kind);
        _ ->
            error_value(invalid_argument)
    end;
read_controlled(Response, Check) when is_function(Check, 0) ->
    case Check() of
        ok -> openai_response:read(Response);
        {error, Kind} when is_atom(Kind) -> error_value(Kind);
        _ -> error_value(invalid_argument)
    end;
read_controlled(_, _) ->
    error_value(invalid_argument).

%% Wait for the outstanding read while checking for cancellation.
-spec controlled_wait(body(), reference(), gen_server:request_id(), fun(() -> ok | {error, atom()})) ->
    {ok, binary()} | {error, openai:error()}.
controlled_wait(Body, Ticket, Request, Check) ->
    case gen_server:wait_response(Request, 10) of
        {reply, Result} ->
            Result;
        {error, _} ->
            error_value(closed);
        timeout ->
            case Check() of
                ok ->
                    controlled_wait(Body, Ticket, Request, Check);
                {error, Kind} when is_atom(Kind) ->
                    _ = call(Body, {pause_controlled_read, Ticket}),
                    _ = gen_server:receive_response(Request, 0),
                    error_value(Kind);
                _ ->
                    _ = call(Body, {pause_controlled_read, Ticket}),
                    _ = gen_server:receive_response(Request, 0),
                    error_value(invalid_argument)
            end
    end.

-doc "Read decoded UTF-8 text using the supported HTTP charset subset.".
-spec text(body()) -> {ok, binary()} | {error, openai:error()}.
text(Body) ->
    case read(Body) of
        {ok, Bytes} ->
            case metadata(Body) of
                #{headers := Headers} -> openai_text:decode(Bytes, Headers);
                {error, _} = Error -> Error
            end;
        Error ->
            Error
    end.

-doc "Read JSON from bytes, independently of Content-Type charset.".
-spec json(body()) -> {ok, openai_request:json_value()} | {error, openai:error()}.
json(Body) ->
    case read(Body) of
        {ok, Bytes} -> safe_json(Bytes);
        Error -> Error
    end.

-doc "Parse the original resource cast; semantic SSE reuses one cursor.".
-spec parse(body()) -> {ok, term()} | {error, openai:error()}.
parse(Body) ->
    case call(Body, structured_begin) of
        ordinary ->
            call(Body, {parse, original});
        {run, Ticket, Parser} ->
            Result =
                try
                    case call(Body, {parse, original}) of
                        {ok, Value} -> Parser(Value);
                        Error -> Error
                    end
                catch
                    _:_ -> error_value(validator_failed)
                end,
            call(Body, {structured_end, Ticket, Result});
        Result ->
            Result
    end.

-doc "Parse a finite SDK cast, not an arbitrary Python class.".
-spec parse(body(), openai_response:mode()) -> {ok, term()} | {error, openai:error()}.
parse(Body, Mode) ->
    call(Body, {parse, Mode}).

-doc "Return complete cached decoded bytes, without triggering a read.".
-spec content(body()) -> {ok, binary()} | {error, openai:error()}.
content(Body) ->
    call(Body, content).

-doc "HTTP status, headers and request_id; never API data.".
-spec metadata(body()) -> openai_response:metadata() | {error, openai:error()}.
metadata(Body) ->
    call(Body, metadata).

-doc "Nominal effective charset from metadata only; never reads the Body or adds codec support.".
-spec encoding(body()) -> {ok, binary()} | {error, openai:error()}.
encoding(Body) ->
    case metadata(Body) of
        #{headers := Headers} -> {ok, openai_text:encoding(Headers)};
        Error -> Error
    end.

-doc "Declared charset or null; pure metadata lookup without changing reader/cache state.".
-spec charset_encoding(body()) -> {ok, binary() | null} | {error, openai:error()}.
charset_encoding(Body) ->
    case metadata(Body) of
        #{headers := Headers} -> {ok, openai_text:charset_encoding(Headers)};
        Error -> Error
    end.

-doc "Whether network reading has closed; a completed cache may still be available.".
-spec is_closed(body()) -> boolean() | {error, openai:error()}.
is_closed(Body) ->
    call(Body, is_closed).

-doc "Confirm network driver cleanup; preserve cache and received parser buffers.".
-spec close(body()) -> ok | {error, openai:error()}.
close(Body) ->
    call(Body, close).

-doc "Finally close I/O/cursors, free cache and confirm cache-owner DOWN.".
-spec release(body()) -> ok | {error, openai:error()}.
release(#{'$openai_body' := true, pid := BodyPid} = Body) when
    is_pid(BodyPid), node(BodyPid) =:= node()
->
    MonitorRef = monitor(process, BodyPid),
    try call(Body, release) of
        ok ->
            receive
                {'DOWN', MonitorRef, process, BodyPid, normal} -> ok
            after ?CLEANUP -> error_value(cleanup_timeout)
            end;
        {error, #{kind := closed}} ->
            receive
                {'DOWN', MonitorRef, process, BodyPid, _} -> ok
            after ?CLEANUP -> error_value(cleanup_timeout)
            end;
        Error ->
            Error
    after
        demonitor(MonitorRef, [flush])
    end;
release(_) ->
    error_value(invalid_argument).

-doc "Call Fun and always finally release, including early halt and exceptions.".
-spec with(body(), fun((body()) -> term())) -> term().
with(Body, Fun) when is_function(Fun, 1) ->
    try
        Fun(Body)
    after
        ok = release(Body)
    end;
with(_, _) ->
    error_value(invalid_argument).

%% Attach pagination context without fetching the next page.
-doc false.
-spec with_page(body(), map()) -> {ok, body()} | {error, openai:error()}.
with_page(Body, Setup) ->
    call(Body, {page, Setup}).

-doc """
Iterate decoded entity bytes without materializing a full cache. Equivalent to `iter_bytes(Body,
#{})`.
""".
-spec iter_bytes(body()) -> {ok, reader()} | {error, openai:error()}.
iter_bytes(Body) ->
    iter_bytes(Body, #{}).

-doc "Return a pull reader for decoded bytes with the requested chunk size.".
-spec iter_bytes(body(), map()) -> {ok, reader()} | {error, openai:error()}.
iter_bytes(Body, Options) ->
    reader(Body, bytes, Options).

-doc """
Iterate original entity bytes before Content-Encoding decoding. Equivalent to `iter_raw(Body,
#{})`.
""".
-spec iter_raw(body()) -> {ok, reader()} | {error, openai:error()}.
iter_raw(Body) ->
    iter_raw(Body, #{}).

-doc "Return a pull reader for wire bytes before content decoding.".
-spec iter_raw(body(), map()) -> {ok, reader()} | {error, openai:error()}.
iter_raw(Body, Options) ->
    reader(Body, raw, Options).

-doc """
Iterate UTF-8 text; chunk_size counts Unicode characters. Equivalent to `iter_text(Body, #{})`.
""".
-spec iter_text(body()) -> {ok, reader()} | {error, openai:error()}.
iter_text(Body) ->
    iter_text(Body, #{}).

-doc "Return a pull reader that preserves partial characters between chunks.".
-spec iter_text(body(), map()) -> {ok, reader()} | {error, openai:error()}.
iter_text(Body, Options) ->
    reader(Body, text, Options).

-doc "Iterate lines using HTTPX splitlines rules, without line delimiters.".
-spec iter_lines(body()) -> {ok, reader()} | {error, openai:error()}.
iter_lines(Body) ->
    reader(Body, lines, #{}).

%% Reserve a reader for the requested representation and chunk size.
-spec reader(body(), bytes | raw | lines | text, map()) -> {ok, reader()} | {error, openai:error()}.
reader(Body, Kind, Options) when is_map(Options) ->
    Size = maps:get(chunk_size, Options, null),
    case
        maps:keys(Options) -- [chunk_size] =:= [] andalso
            (Size =:= null orelse Size =:= undefined orelse (is_integer(Size) andalso Size > 0))
    of
        true ->
            case metadata(Body) of
                #{headers := Headers} ->
                    {ok, #{
                        '$openai_body_reader' => true,
                        body => Body,
                        id => make_ref(),
                        generation => make_ref(),
                        kind => Kind,
                        size =>
                            case Size of
                                undefined -> null;
                                _ -> Size
                            end,
                        offset => 0,
                        buffer => <<>>,
                        eof => false,
                        text_state => openai_text:incremental(Headers)
                    }};
                Error ->
                    Error
            end;
        false ->
            error_value(invalid_argument)
    end;
reader(_, _, _) ->
    error_value(invalid_argument).

-doc "Pull one chunk. Pass the returned Reader to the next call; no prefetch or rewind.".
-spec next(reader()) -> {ok, binary(), reader()} | eos | {error, openai:error()}.
next(#{'$openai_body_reader' := true, body := Body} = Reader) ->
    call(Body, {next, Reader});
next(_) ->
    error_value(invalid_argument).

-doc "Fold chunks with optional {halt,Acc}; always finally release the Body.".
-spec fold(reader(), fun((binary(), term()) -> term()), term()) ->
    {ok, term()} | {error, openai:error()}.
fold(#{body := Body} = Reader, Fun, Acc) when is_function(Fun, 2) ->
    with(Body, fun(_) ->
        fold_loop(Reader, Fun, Acc)
    end);
fold(_, _, _) ->
    error_value(invalid_argument).

%% Apply the fold callback until the reader reaches EOF or fails.
-spec fold_loop(reader(), fun((binary(), term()) -> term()), term()) ->
    {ok, term()} | {error, openai:error()}.
fold_loop(Reader, Fun, Acc) ->
    case next(Reader) of
        {ok, Bytes, New} ->
            case Fun(Bytes, Acc) of
                {halt, Value} -> {ok, Value};
                Value -> fold_loop(New, Fun, Value)
            end;
        eos ->
            {ok, Acc};
        Error ->
            Error
    end.

-doc "Write decoded bytes, truncating destination; does not create parents.".
-spec write_to_file(body(), file:name_all()) -> ok | {error, openai:error()}.
write_to_file(Body, Path) ->
    stream_to_file(Body, Path, #{}).

-doc "Stream decoded chunks to a file; retain partial file on failure, always release.".
-spec stream_to_file(body(), file:name_all(), map()) -> ok | {error, openai:error()}.
stream_to_file(Body, Path, Options) ->
    with(Body, fun(_) ->
        case file:open(Path, [write, binary, raw]) of
            {ok, File} ->
                try
                    case iter_bytes(Body, Options) of
                        {ok, Reader} -> file_loop(Reader, File);
                        Error -> Error
                    end
                after
                    ok = file:close(File)
                end;
            _ ->
                error_value(file_error)
        end
    end).

%% Write successive byte chunks to the open destination.
-spec file_loop(reader(), file:io_device()) -> ok | {error, openai:error()}.
file_loop(Reader, File) ->
    case next(Reader) of
        {ok, Bytes, New} ->
            case file:write(File, Bytes) of
                ok -> file_loop(New, File);
                _ -> error_value(file_error)
            end;
        eos ->
            ok;
        Error ->
            Error
    end.

%% Dispatch a body operation to its owner process and handle a closed cursor.
-spec call(body(), term()) -> term().
call(#{'$openai_body' := true, pid := Pid, ref := Ref}, Action) when
    is_pid(Pid), node(Pid) =:= node()
->
    try
        gen_server:call(Pid, {body, Ref, Action}, infinity)
    catch
        exit:_ -> error_value(closed)
    end;
call(_, _) ->
    error_value(invalid_argument).

%% Initialize the owner monitor, byte counters and parser state.
-doc false.
-spec init(
    {pid(), reference(), openai:client() | undefined, map(), map(), term()}
    | {cached, pid(), reference(), binary(), binary(), map(), atom(), post_parser(), limits()}
) -> {ok, state()}.
init({cached, Owner, Ref, Raw, Bytes, Meta, Mode, Parser, Limits}) ->
    {ok, State} = init(
        {Owner, Ref, undefined, #{}, #{body_limits => Limits}, {structured, Mode, Parser}}
    ),
    {ok, State#{
        opened := true,
        closed := true,
        eof := true,
        cache := Bytes,
        raw_cache := Raw,
        metadata => Meta
    }};
init({Owner, BodyRef, Client, Request, Options, Mode}) ->
    OM = monitor(process, Owner),
    AM = monitor(process, whereis(openai_sup)),
    {BaseMode, Parser} =
        case Mode of
            {structured, Base, ParseFun} -> {Base, ParseFun};
            {buffered, Base} -> {Base, undefined};
            _ -> {Mode, undefined}
        end,
    {ok, #{
        owner => Owner,
        owner_monitor => OM,
        app_monitor => AM,
        ref => BodyRef,
        client => Client,
        request => Request,
        options => Options,
        mode => BaseMode,
        pending => undefined,
        driver => undefined,
        driver_monitor => undefined,
        network => undefined,
        opened => false,
        closed => false,
        eof => false,
        cache => undefined,
        raw_cache => undefined,
        consumed => undefined,
        reader_generation => undefined,
        operation => undefined,
        controlled_read => undefined,
        read_prefix => undefined,
        decoder => undefined,
        raw_count => 0,
        decoded_count => 0,
        limits =>
            case maps:get(body_limits, Options, #{}) of
                undefined -> #{};
                null -> #{};
                Limits -> Limits
            end,
        parsed => #{},
        structured => Parser,
        buffered =>
            case Mode of
                {buffered, _} -> true;
                _ -> false
            end,
        structured_result => undefined,
        structured_ticket => undefined,
        page => undefined,
        cursor => undefined,
        cursor_process => undefined,
        error => undefined
    }}.

%% Route a matching handle request to the body operation dispatcher.
-doc false.
-spec handle_call(term(), gen_server:from(), state()) -> call_result().
handle_call(
    {body, Ref, {agent_runtime, Runtime}}, {Owner, _}, #{ref := Ref, owner := Owner} = State
) ->
    {reply, ok, State#{agent_runtime => Runtime}};
handle_call({body, Ref, open}, From, #{ref := Ref, opened := false} = State) ->
    Opt = maps:without([response_mode, security], maps:get(options, State)),
    Req = maps:merge(maps:get(request, State), maps:with([security], maps:get(options, State))),
    case
        openai_http:request_async(maps:get(client, State), Req#{ref => make_ref()}, Opt#{
            body_stream => true
        })
    of
        {ok, Pid, Pending} ->
            {noreply, State#{
                driver := Pid,
                driver_monitor := monitor(process, Pid),
                pending := Pending,
                operation := {open, From}
            }};
        Error ->
            {stop, normal, Error, State}
    end;
handle_call({body, Ref, Action}, From, #{ref := Ref} = State) ->
    body_call(Action, From, State);
handle_call({cursor_next, Caller}, {Caller, _} = From, State) ->
    case cursor_pid(Caller, State) of
        true -> owner_call(cursor_next, From, State);
        false -> {reply, error_value(not_owner), State}
    end;
handle_call({cursor_close, Caller}, {Caller, _}, State) ->
    case cursor_pid(Caller, State) of
        true ->
            {Result, New} = close_network(State),
            {reply, Result, New};
        false ->
            {reply, error_value(not_owner), State}
    end;
handle_call(_, _, State) ->
    {reply, error_value(invalid_argument), State}.

%% Check handle identity before accessing the body.
-spec body_call(term(), gen_server:from(), state()) -> call_result().
body_call(metadata, _, State) ->
    {reply, maps:get(metadata, State), State};
body_call(is_closed, _, State) ->
    {reply, maps:get(closed, State), State};
body_call({page, Setup}, _, State) ->
    {reply, {ok, handle(State)}, State#{page := Setup}};
body_call(content, _, #{cache := Cache} = State) when is_binary(Cache) ->
    {reply, {ok, Cache}, State};
body_call(content, _, State) ->
    {reply, error_value(response_not_read), State};
body_call(close, _, State) ->
    {Result, New} = close_network(State),
    {reply, Result, New#{structured_ticket := undefined}};
body_call(release, _, State) ->
    {Result, New} = close_network(State),
    CursorResult =
        case maps:get(cursor_process, New) of
            undefined -> ok;
            Cursor -> openai_body_cursor:release(Cursor)
        end,
    Reply =
        case Result of
            ok -> CursorResult;
            _ -> Result
        end,
    {stop, normal, Reply, New};
body_call(Action, {Caller, _} = From, State) ->
    case Caller =:= maps:get(owner, State) orelse cursor_pid(Caller, State) of
        false -> {reply, error_value(not_owner), State};
        true -> owner_call(Action, From, State)
    end.

%% Apply ownership and operation checks before reading or parsing.
-spec owner_call(term(), gen_server:from(), state()) ->
    {noreply, state()} | {reply, term(), state()}.
owner_call(structured_begin, _, #{structured := undefined} = State) ->
    {reply, ordinary, State};
owner_call(structured_begin, _, #{structured_result := {ok, _} = Result} = State) ->
    {reply, Result, State};
owner_call(structured_begin, _, #{structured_ticket := Ticket} = State) when Ticket =/= undefined ->
    {reply, error_value(concurrent_read), State};
owner_call(structured_begin, _, State) ->
    Ticket = make_ref(),
    {reply, {run, Ticket, maps:get(structured, State)}, State#{structured_ticket := Ticket}};
owner_call({structured_end, Ticket, Result}, _, #{structured_ticket := Ticket} = State) when
    is_reference(Ticket)
->
    Cached =
        case Result of
            {ok, _} -> Result;
            _ -> undefined
        end,
    {reply, Result, State#{structured_ticket := undefined, structured_result := Cached}};
owner_call({structured_end, _, _}, _, State) ->
    {reply, error_value(closed), State};
owner_call({parse, Which}, _, #{structured := Parser} = State) when
    Parser =/= undefined, Which =/= original
->
    {reply, error_value(unsupported_option), State};
owner_call({parse, Which}, _, #{page := Page} = State) when is_map(Page), Which =/= original ->
    {reply, error_value(unsupported_option), State};
owner_call({parse, Which}, From, State) ->
    Mode =
        case Which of
            original -> maps:get(mode, State);
            _ -> Which
        end,
    case
        openai_resource_schema:materializes(Mode) orelse
            lists:member(Mode, [
                responses,
                compaction,
                input_token_count,
                chat_completion,
                chat_completion_deleted,
                embedding_response,
                embedding_response_explicit,
                file_object,
                file_deleted,
                model,
                model_deleted,
                moderation_response,
                file_bytes,
                media_bytes,
                transcription,
                transcription_verbose,
                transcription_diarized,
                voice_consent,
                voice_consent_deleted,
                voice,
                voice_deleted,
                images_response,
                upload,
                upload_part,
                transcription_event,
                image_gen_event,
                image_edit_event,
                json,
                text,
                binary,
                none
            ])
    of
        false ->
            {reply, error_value(unsupported_option), State};
        true ->
            case maps:find(Mode, maps:get(parsed, State)) of
                {ok, Value} -> {reply, {ok, Value}, State};
                error -> parse_start(Mode, From, State)
            end
    end;
owner_call(read, _, #{cache := Cache} = State) when is_binary(Cache) ->
    {reply, {ok, Cache}, State};
owner_call(read, From, State) ->
    start_complete(read, From, State);
owner_call({controlled_read, Ticket}, From, State) ->
    case owner_call(read, From, State) of
        {noreply, New} -> {noreply, New#{controlled_read := Ticket}};
        Reply -> Reply
    end;
owner_call(
    {pause_controlled_read, Ticket},
    _,
    #{
        controlled_read := Ticket, operation := {complete, From, read, Parts, Raw}
    } = State
) ->
    gen_server:reply(From, error_value(cancelled)),
    {reply, ok, State#{
        operation := undefined, controlled_read := undefined, read_prefix := {Parts, Raw}
    }};
owner_call({pause_controlled_read, _}, _, State) ->
    {reply, ok, State};
owner_call({next, Reader}, From, State) ->
    start_reader(Reader, From, State);
owner_call(cursor_next, From, State) ->
    start_reader(
        #{
            '$openai_body_reader' => true,
            body => handle(State),
            kind => bytes,
            size => null,
            id => cursor,
            offset => maps:get(cursor_offset, State, 0),
            buffer => <<>>,
            eof => false,
            text_state => #{}
        },
        From,
        State
    );
owner_call(_, _, State) ->
    {reply, error_value(invalid_argument), State}.

%% Use a cached parse or begin reading for the requested mode.
-spec parse_start(openai_response:mode(), gen_server:from(), state()) ->
    {noreply, state()} | {reply, term(), state()}.
parse_start(Mode, _From, #{options := #{stream := true}} = State) ->
    case Mode =:= maps:get(mode, State) of
        false ->
            {reply, error_value(unsupported_option), State};
        true ->
            case start_cursor(State) of
                {ok, Cursor, Pid} ->
                    Parsed = maps:get(parsed, State),
                    {reply, {ok, Cursor}, State#{
                        cursor := Cursor, cursor_process := Pid, parsed := Parsed#{Mode => Cursor}
                    }};
                Error ->
                    {reply, Error, State}
            end
    end;
parse_start(Mode, _, #{cache := Cache} = State) when is_binary(Cache) ->
    {Result, New} = parse_cache(Mode, State),
    {reply, Result, New};
parse_start(Mode, From, State) ->
    start_complete({parse, Mode}, From, State).

%% Reserve the outstanding read operation until EOF or failure.
-spec start_complete(read | {parse, term()}, gen_server:from(), state()) ->
    {noreply, state()} | {reply, term(), state()}.
start_complete(
    Kind, From, #{operation := undefined, consumed := undefined, closed := false} = State
) ->
    {noreply, advance(State#{consumed := complete, operation := {complete, From, Kind, [], []}})};
start_complete(
    Kind,
    From,
    #{
        operation := undefined, consumed := complete, closed := false, read_prefix := {Parts, Raw}
    } = State
) ->
    {noreply,
        advance(State#{
            read_prefix := undefined, operation := {complete, From, Kind, Parts, Raw}
        })};
start_complete(_, _, #{operation := Op} = State) when Op =/= undefined ->
    {reply, error_value(concurrent_read), State};
start_complete(_, _, #{consumed := Consumed} = State) when Consumed =/= undefined ->
    {reply, error_value(stream_consumed), State};
start_complete(_, _, State) ->
    {reply, error_value(closed), State}.

%% Start one reader step with its caller's reply target.
-spec start_reader(reader() | cursor_reader(), gen_server:from(), state()) ->
    {noreply, state()} | {reply, term(), state()}.
start_reader(Reader, From, #{operation := undefined} = State) ->
    ID = maps:get(id, Reader),
    case {maps:get(cache, State), maps:get(consumed, State), maps:get(closed, State)} of
        {Cache, _, _} when is_binary(Cache), map_get(kind, Reader) =:= raw ->
            {reply, error_value(stream_consumed), State};
        {Cache, _, _} when is_binary(Cache) ->
            Bytes =
                case maps:get(kind, Reader) of
                    raw -> maps:get(raw_cache, State);
                    _ -> Cache
                end,
            Offset = maps:get(offset, Reader),
            Part = binary:part(Bytes, Offset, byte_size(Bytes) - Offset),
            NewReader = Reader#{offset := byte_size(Bytes), eof := true},
            {noreply,
                reader_progress(#{bytes => Part, eof => true}, NewReader, From, State#{
                    operation := {reader, From, NewReader}
                })};
        {_, Consumed, _} when Consumed =/= undefined, Consumed =/= ID ->
            {reply, error_value(stream_consumed), State};
        {_, ID, _} when
            ID =/= cursor,
            map_get(generation, Reader) =/= map_get(reader_generation, State)
        ->
            {reply, error_value(stream_consumed), State};
        {_, cursor, true} when ID =:= cursor, map_get(error, State) =:= undefined ->
            %% Only drain already-owned decoded input after network close.
            {noreply, advance(State#{operation := {reader, From, Reader}})};
        {_, _, true} ->
            case {maps:get(error, State), take(Reader, maps:get(limits, State))} of
                {undefined, {item, Bytes, NewReader}} ->
                    {NextReader, UpdatedState} = renew_reader(NewReader, State),
                    {reply, {ok, Bytes, NextReader}, UpdatedState};
                {undefined, eos} ->
                    {reply, eos, State};
                {undefined, more} when ID =:= map_get(consumed, State) ->
                    {noreply, advance(State#{operation := {reader, From, Reader}})};
                _ ->
                    {reply, terminal_error(State), State}
            end;
        _ ->
            case take(Reader, maps:get(limits, State)) of
                {item, Bytes, NewReader} ->
                    {NextReader, UpdatedState} = renew_reader(NewReader, State),
                    {reply, {ok, Bytes, NextReader}, UpdatedState};
                eos ->
                    {Result, UpdatedState} = close_network(State),
                    {reply,
                        case Result of
                            ok -> eos;
                            _ -> Result
                        end, UpdatedState};
                more ->
                    {noreply,
                        advance(State#{
                            consumed := ID,
                            reader_generation := maps:get(generation, Reader, undefined),
                            operation := {reader, From, Reader}
                        })};
                Error ->
                    fail_reply(Error, State)
            end
    end;
start_reader(_, _, State) ->
    {reply, error_value(concurrent_read), State}.

%% Continue from buffered data before requesting another network chunk.
-spec advance(state()) -> state().
advance(#{operation := undefined} = State) ->
    State;
advance(#{pending := Pending} = State) when Pending =/= undefined ->
    State;
advance(#{operation := {reader, _, #{kind := raw}}, eof := true} = State) ->
    complete_eof(State);
advance(#{operation := {reader, _, #{kind := raw}}, closed := true} = State) ->
    fail_operation(terminal_error(State), State);
advance(#{operation := {reader, _, #{kind := raw}}, network := Net} = State) ->
    State#{pending := network_next(Net)};
advance(#{decoder := Decoder} = State) ->
    case openai_content:next(Decoder) of
        {data, Bytes, NewDecoder} ->
            decoded(Bytes, State#{decoder := NewDecoder});
        {more, NewDecoder} ->
            case {maps:get(eof, State), maps:get(closed, State)} of
                {true, _} ->
                    complete_eof(State#{decoder := NewDecoder});
                {false, true} ->
                    fail_operation(terminal_error(State), State#{decoder := NewDecoder});
                {false, false} ->
                    State#{decoder := NewDecoder, pending := network_next(maps:get(network, State))}
            end;
        Error ->
            fail_operation(Error, State)
    end.

%% Equivalent to `openai_stream:send_next(Stream)`.
-spec network_next(openai_stream:stream()) -> gen_server:request_id().
network_next(Stream) ->
    openai_stream:send_next(Stream).

%% Feed decoded bytes into the pending operation under the configured limits.
-spec decoded(binary(), state()) -> state().
decoded(Bytes, State) ->
    Count = maps:get(decoded_count, State) + byte_size(Bytes),
    case within(Count, decoded_bytes, maps:get(limits, State)) of
        false ->
            fail_operation(error_value(body_too_large), State);
        true ->
            New = State#{decoded_count := Count},
            case maps:get(operation, New) of
                {complete, From, Kind, Parts, Raw} ->
                    advance(New#{operation := {complete, From, Kind, [Bytes | Parts], Raw}});
                {reader, From, Reader} ->
                    reader_progress(#{bytes => Bytes, eof => false}, Reader, From, New)
            end
    end.

%% Finish the pending operation after the decoder reaches EOF.
-spec complete_eof(state()) -> state().
complete_eof(#{operation := {complete, From, Kind, Parts, Raw}} = State) ->
    New0 = State#{
        cache := iolist_to_binary(lists:reverse(Parts)),
        raw_cache := iolist_to_binary(lists:reverse(Raw)),
        operation := undefined,
        controlled_read := undefined
    },
    {Closed, ClosedState} = close_network(New0),
    case Closed of
        ok ->
            {Result, Parsed} =
                case Kind of
                    read ->
                        {{ok, maps:get(cache, ClosedState)}, ClosedState};
                    return_body ->
                        {{ok, handle(ClosedState)}, ClosedState};
                    {escape, Mode} ->
                        self() ! release_materialized,
                        {
                            openai_response:from_decoded(
                                maps:get(cache, ClosedState),
                                maps:get(raw_cache, ClosedState),
                                Mode,
                                maps:get(metadata, ClosedState)
                            ),
                            ClosedState
                        };
                    {parse, Mode} ->
                        parse_cache(Mode, ClosedState)
                end,
            gen_server:reply(From, Result),
            Parsed;
        Error ->
            gen_server:reply(From, Error),
            ClosedState
    end;
complete_eof(#{operation := {reader, From, Reader}} = State) ->
    reader_progress(#{bytes => <<>>, eof => true}, Reader, From, State).

%% Emit available reader data or request another input chunk.
-spec reader_progress(reader_input(), reader() | cursor_reader(), gen_server:from(), map()) ->
    map().
reader_progress(#{bytes := Bytes, eof := EOF}, Reader, From, State) ->
    case convert(Bytes, EOF, Reader) of
        {ok, Text, Updated} ->
            Buffer = maps:get(buffer, Reader),
            NewReader = Updated#{buffer := <<Buffer/binary, Text/binary>>, eof := EOF},
            case take(NewReader, maps:get(limits, State)) of
                {item, Part, NextReader} ->
                    {ReplyReader, Ready} = renew_reader(NextReader, State),
                    gen_server:reply(From, {ok, Part, ReplyReader}),
                    case maps:get(id, Reader) of
                        cursor ->
                            Ready#{
                                operation := undefined,
                                cursor_offset => maps:get(cursor_offset, State, 0) +
                                    byte_size(Bytes)
                            };
                        _ ->
                            Ready#{operation := undefined}
                    end;
                eos ->
                    {Result, ClosedState} = close_network(State#{operation := undefined}),
                    gen_server:reply(
                        From,
                        case Result of
                            ok -> eos;
                            _ -> Result
                        end
                    ),
                    ClosedState;
                more ->
                    advance(State#{operation := {reader, From, NewReader}});
                Error ->
                    fail_operation(Error, State)
            end;
        Error ->
            fail_operation(Error, State)
    end.

%% Issue the next reader generation with the unconsumed suffix.
-spec renew_reader(reader() | cursor_reader(), state()) -> {reader() | cursor_reader(), state()}.
renew_reader(#{id := cursor} = Reader, State) ->
    {Reader, State};
renew_reader(Reader, State) ->
    Generation = make_ref(),
    {Reader#{generation => Generation}, State#{reader_generation := Generation}}.

%% Convert a chunk to the requested representation and preserve decoder state.
-spec convert(binary(), boolean(), reader() | cursor_reader()) ->
    {ok, binary(), reader() | cursor_reader()} | {error, openai:error()}.
convert(Bytes, EOF, #{kind := Kind, text_state := TextState} = Reader) when
    Kind =:= text; Kind =:= lines
->
    case openai_text:feed(Bytes, EOF, TextState) of
        {ok, Text, New} -> {ok, Text, Reader#{text_state := New}};
        Error -> Error
    end;
convert(Bytes, _, Reader) ->
    {ok, Bytes, Reader}.

%% Take available bytes up to the reader's requested boundary.
-spec take(reader() | cursor_reader(), limits()) ->
    more | eos | {item, binary(), reader() | cursor_reader()} | {error, openai:error()}.
take(#{buffer := <<>>, eof := true}, _) ->
    eos;
take(#{kind := lines, buffer := Buffer, eof := EOF} = Reader, Limits) ->
    case
        re:run(
            Buffer,
            <<"\\r\\n|[\\n\\r\\v\\f\\x{1c}-\\x{1e}\\x{85}\\x{2028}\\x{2029}]">>,
            [unicode, {capture, first, index}]
        )
    of
        {match, [{Pos, Length}]} ->
            <<Line:Pos/binary, _:Length/binary, Rest/binary>> = Buffer,
            case
                Pos + Length =:= byte_size(Buffer) andalso not EOF andalso
                    binary:at(Buffer, Pos) =:= 13 andalso Length =:= 1
            of
                true -> more;
                false -> line_item(Line, Reader#{buffer := Rest}, Limits)
            end;
        nomatch when EOF -> line_item(Buffer, Reader#{buffer := <<>>}, Limits);
        nomatch ->
            case within(byte_size(Buffer), line_bytes, Limits) of
                true -> more;
                false -> error_value(body_too_large)
            end
    end;
take(#{buffer := <<>>, eof := false}, _) ->
    more;
take(#{buffer := Buffer, size := null} = Reader, _) ->
    {item, Buffer, Reader#{buffer := <<>>}};
take(#{buffer := Buffer, size := Size, kind := text, eof := EOF} = Reader, _) ->
    Chars = unicode:characters_to_list(Buffer),
    case length(Chars) >= Size orelse EOF of
        false ->
            more;
        true ->
            {First, Rest} = lists:split(min(Size, length(Chars)), Chars),
            {item, unicode:characters_to_binary(First), Reader#{
                buffer := unicode:characters_to_binary(Rest)
            }}
    end;
take(#{buffer := Buffer, size := Size, eof := EOF} = Reader, _) ->
    case byte_size(Buffer) >= Size orelse EOF of
        false ->
            more;
        true ->
            Count = min(Size, byte_size(Buffer)),
            <<Part:Count/binary, Rest/binary>> = Buffer,
            {item, Part, Reader#{buffer := Rest}}
    end.

%% Split a complete line from the buffered suffix.
-spec line_item(binary(), reader(), limits()) ->
    {item, binary(), reader()} | {error, openai:error()}.
line_item(Line, Reader, Limits) ->
    case within(byte_size(Line), line_bytes, Limits) of
        true -> {item, Line, Reader};
        false -> error_value(body_too_large)
    end.

%% Return a cached parse or store the result for this mode.
-spec parse_cache(term(), state()) -> {{ok, term()} | {error, openai:error()}, state()}.
parse_cache(Mode, State) ->
    Meta = maps:get(metadata, State),
    Result0 = openai_response:from_decoded(
        maps:get(cache, State), maps:get(raw_cache, State), Mode, Meta
    ),
    Result =
        case {Result0, maps:get(page, State)} of
            {{ok, Value}, Setup} when is_map(Setup) -> openai_response:with_page(Value, Setup);
            _ -> Result0
        end,
    case Result of
        {ok, Value1} -> {Result, State#{parsed := (maps:get(parsed, State))#{Mode => Value1}}};
        _ -> {Result, State}
    end.

%% Distinguish network replies from monitor and lifecycle messages.
-doc false.
-spec handle_info(term(), state()) -> {noreply, state()} | {stop, normal, state()}.
handle_info({'DOWN', MonitorRef, process, _, _}, #{owner_monitor := MonitorRef} = State) ->
    {stop, normal, State};
handle_info({'DOWN', MonitorRef, process, _, _}, #{app_monitor := MonitorRef} = State) ->
    {stop, normal, State};
handle_info({'DOWN', MonitorRef, process, _, _}, #{escape_cursor_monitor := MonitorRef} = State) ->
    {stop, normal, State#{cursor := undefined, cursor_process := undefined}};
handle_info(release_materialized, State) ->
    {stop, normal, State};
handle_info(Message, #{pending := Pending} = State) when Pending =/= undefined ->
    case gen_server:check_response(Message, Pending) of
        {reply, Reply} ->
            network_reply(Reply, State#{pending := undefined});
        {error, _} ->
            {noreply, fail_operation(error_value(connection_error), State#{pending := undefined})};
        no_reply ->
            other_info(Message, State)
    end;
handle_info(Message, State) ->
    other_info(Message, State).

%% Resume the pending operation with the transport result.
-spec network_reply(term(), state()) -> {noreply, state()} | {stop, normal, state()}.
network_reply(
    {ok, #{stream_cursor := Net, status := Status, headers := Headers} = Http},
    #{operation := {open, From}} = State
) ->
    {ok, Decoder} = openai_content:new(Headers, unbounded),
    Meta = (maps:with([call_summary], Http))#{
        status => Status, headers => Headers, request_id => header(<<"x-request-id">>, Headers)
    },
    New = maps:without([client, request], State#{
        network := Net,
        decoder := Decoder,
        metadata => Meta,
        operation := undefined,
        opened := true
    }),
    opened(From, maps:get(raw_response, Http, undefined), New);
network_reply({ok, Http}, #{operation := {open, From}} = State) when is_map(Http) ->
    Bytes = maps:get(body, Http),
    Headers = maps:get(headers, Http),
    Result =
        case
            openai_content:decode_unbounded(
                Bytes, Headers, maps:get(decoded_bytes, maps:get(limits, State), null)
            )
        of
            {ok, Decoded} ->
                case
                    within(byte_size(Bytes), raw_bytes, maps:get(limits, State)) andalso
                        within(byte_size(Decoded), decoded_bytes, maps:get(limits, State))
                of
                    true ->
                        case openai_text:decode(Decoded, Headers) of
                            {ok, Text} ->
                                {error,
                                    openai_error:from_http(Http#{body := Text, raw_body => Bytes})};
                            DecodeError ->
                                DecodeError
                        end;
                    false ->
                        error_value(body_too_large)
                end;
            Error ->
                Error
        end,
    gen_server:reply(From, Result),
    {stop, normal, State#{operation := undefined}};
network_reply({error, _} = Error, #{operation := {open, From}} = State) ->
    gen_server:reply(From, Error),
    {stop, normal, State#{operation := undefined}};
network_reply({ok, Bytes}, State) when is_binary(Bytes) ->
    RawCount = maps:get(raw_count, State) + byte_size(Bytes),
    CountedState = State#{raw_count := RawCount},
    case within(RawCount, raw_bytes, maps:get(limits, State)) of
        false ->
            {noreply, fail_operation(error_value(body_too_large), CountedState)};
        true ->
            case maps:get(operation, CountedState) of
                {reader, From, #{kind := raw} = Reader} ->
                    {noreply,
                        reader_progress(
                            #{bytes => Bytes, eof => false}, Reader, From, CountedState
                        )};
                {complete, From, Kind, Parts, Raw} ->
                    {noreply,
                        advance(CountedState#{
                            decoder := openai_content:push(Bytes, maps:get(decoder, CountedState)),
                            operation := {complete, From, Kind, Parts, [Bytes | Raw]}
                        })};
                undefined when is_tuple(map_get(read_prefix, CountedState)) ->
                    {Parts, Raw} = maps:get(read_prefix, CountedState),
                    {noreply, CountedState#{
                        read_prefix := {Parts, [Bytes | Raw]},
                        decoder := openai_content:push(Bytes, maps:get(decoder, CountedState))
                    }};
                _ ->
                    {noreply,
                        advance(CountedState#{
                            decoder := openai_content:push(Bytes, maps:get(decoder, CountedState))
                        })}
            end
    end;
network_reply(eos, State) ->
    {noreply, advance(State#{eof := true})};
network_reply({error, _} = Error, State) ->
    {noreply, fail_operation(Error, State)};
network_reply(_, State) ->
    {noreply, fail_operation(error_value(invalid_response), State)}.

%% Handle owner loss and other cursor lifecycle notifications.
-spec other_info(term(), state()) -> {noreply, state()}.
other_info(
    {'DOWN', MonitorRef, process, _, _}, #{driver_monitor := MonitorRef, closed := false} = State
) ->
    {noreply, fail_operation(error_value(closed), State)};
other_info(_, State) ->
    {noreply, State}.

%% Release the transport associated with this body.
-spec close_network(state()) -> {ok | {error, openai:error()}, state()}.
close_network(#{closed := true, error := {error, #{kind := cleanup_timeout}} = Error} = State) ->
    {Error, State};
close_network(#{closed := true} = State) ->
    {ok, State};
close_network(#{network := undefined, driver := Pid, driver_monitor := MonitorRef} = State) when
    is_pid(Pid)
->
    Pid ! {http_stop, closed},
    Result =
        receive
            {'DOWN', MonitorRef, process, Pid, _} -> ok
        after ?CLEANUP -> error_value(cleanup_timeout)
        end,
    {Result, reply_operation(error_value(closed), State#{closed := true})};
close_network(#{network := undefined} = State) ->
    {ok, State#{closed := true}};
close_network(#{network := Net} = State) ->
    Result = openai_stream:close(Net),
    New = reply_operation(error_value(closed), State),
    {Result, New#{
        closed := true,
        pending := undefined,
        error :=
            case Result of
                ok -> maps:get(error, State);
                _ -> Result
            end
    }}.

%% Reply to the current reader and clear the pending operation.
-spec reply_operation(term(), state()) -> state().
reply_operation(_Reply, #{operation := undefined} = State) ->
    State;
reply_operation(Reply, #{operation := Op} = State) ->
    gen_server:reply(element(2, Op), Reply),
    State#{operation := undefined}.

%% Record the error and terminate the pending read.
-spec fail_operation({error, openai:error()}, state()) -> state().
fail_operation(Error, State) ->
    New = reply_operation(Error, State),
    {_, Closed} = close_network(New),
    Closed#{error := Error}.

%% Finish a synchronous body call with a terminal failure.
-spec fail_reply({error, Error}, state()) -> {reply, {error, Error}, state()} when
    Error :: #{kind := atom(), message := binary()}.
fail_reply(Error, State) ->
    {_, New} = close_network(State),
    {reply, Error, New#{error := Error}}.

%% Select the stored failure for a terminal cursor.
-spec terminal_error(state()) -> {error, openai:error()}.
terminal_error(#{error := {error, _} = Error}) ->
    Error;
terminal_error(_) ->
    error_value(closed).

%% Complete the open handshake and return the body handle.
-spec opened(gen_server:from(), term(), state()) -> {noreply, state()} | {stop, normal, state()}.
opened(From, _, #{structured := Parser} = State) when Parser =/= undefined ->
    gen_server:reply(From, {ok, handle(State)}),
    {noreply, State};
opened(From, Marker, #{buffered := true} = State) ->
    Cast = maps:get(mode, State),
    Kind =
        case Marker of
            <<"true">> -> {escape, {raw, Cast}};
            undefined -> {escape, Cast};
            <<>> -> {escape, Cast};
            _ -> unsupported
        end,
    case Kind of
        unsupported ->
            {_, Closed} = close_network(State),
            gen_server:reply(From, error_value(unsupported_option)),
            {stop, normal, Closed#{operation := undefined}};
        _ ->
            {noreply,
                advance(State#{consumed := complete, operation := {complete, From, Kind, [], []}})}
    end;
opened(From, <<"stream">>, State) ->
    gen_server:reply(From, {ok, handle(State)}),
    {noreply, State};
opened(From, Marker, #{options := #{stream := true}} = State) ->
    case Marker of
        <<"true">> ->
            escaped_cursor(From, raw, State);
        undefined ->
            escaped_cursor(From, plain, State);
        <<>> ->
            escaped_cursor(From, plain, State);
        _ ->
            gen_server:reply(From, {ok, handle(State)}),
            {noreply, State}
    end;
opened(From, Marker, State) ->
    Kind =
        case Marker of
            <<"true">> -> {escape, {raw, maps:get(mode, State)}};
            undefined -> {escape, maps:get(mode, State)};
            <<>> -> {escape, maps:get(mode, State)};
            _ -> return_body
        end,
    {noreply, advance(State#{consumed := complete, operation := {complete, From, Kind, [], []}})}.

%% Hand the caller a cursor while preserving its cleanup responsibility.
-spec escaped_cursor(gen_server:from(), plain | raw, state()) -> {noreply, state()}.
escaped_cursor(From, Kind, State) ->
    {ok, Cursor, Pid} = start_cursor(State),
    Reply =
        case Kind of
            plain ->
                {ok, Cursor};
            raw ->
                openai_response:from_http(
                    (maps:get(metadata, State))#{
                        stream_cursor => Cursor, body => <<>>, raw_response => <<"true">>
                    },
                    {raw, maps:get(mode, State)}
                )
        end,
    gen_server:reply(From, Reply),
    {noreply, State#{
        cursor := Cursor, cursor_process := Pid, escape_cursor_monitor => monitor(process, Pid)
    }}.

%% Check the process identity associated with a body cursor.
-spec cursor_pid(pid(), state()) -> boolean().
cursor_pid(Pid, #{cursor_process := Pid}) ->
    true;
cursor_pid(_, _) ->
    false.

%% Start the network cursor using the validated body options.
-spec start_cursor(state()) -> {ok, openai_stream:stream(), pid()} | {error, openai:error()}.
start_cursor(State) ->
    Limits =
        case maps:get(stream_limits, maps:get(options, State), #{}) of
            undefined -> #{};
            RequestedLimits -> RequestedLimits
        end,
    case
        openai_body_cursor:start(self(), maps:get(owner, State), maps:get(metadata, State), Limits)
    of
        {ok, Cursor, CursorPid} ->
            Adapted =
                case maps:get(mode, State) of
                    EventMode when
                        EventMode =:= beta_agent_event; EventMode =:= beta_response_event
                    ->
                        openai_stream:as_resource(Cursor, EventMode);
                    Mode when
                        Mode =:= completion;
                        Mode =:= transcription_event;
                        Mode =:= image_gen_event;
                        Mode =:= image_edit_event
                    ->
                        openai_stream:as_media(Cursor, Mode);
                    _ ->
                        Cursor
                end,
            Configured =
                case maps:find(agent_runtime, State) of
                    {ok, Runtime} -> openai_agent_stream:bind(Adapted, Runtime);
                    error -> Adapted
                end,
            {ok, Configured, CursorPid};
        Error ->
            Error
    end.

%% Construct the opaque handle for the current cursor.
-spec handle(state()) -> body().
handle(State) ->
    #{'$openai_body' => true, pid => self(), ref => maps:get(ref, State)}.

%% Configure agent event handling before stream consumption.
-doc false.
-spec configure_agent_stream(openai:result(), openai_agent_stream:runtime()) -> openai:result().
configure_agent_stream({ok, #{'$openai_body' := true} = Body}, Runtime) ->
    case call(Body, {agent_runtime, Runtime}) of
        ok -> {ok, Body};
        Error -> Error
    end;
configure_agent_stream(Result, Runtime) ->
    openai_stream:configure_agent_stream(Result, Runtime).

%% Check that byte limits use supported values.
-doc false.
-spec valid_limits(term()) -> boolean().
valid_limits(Limits) when Limits =:= undefined; Limits =:= null ->
    true;
valid_limits(Limits) when is_map(Limits) ->
    maps:keys(Limits) -- [raw_bytes, decoded_bytes, line_bytes] =:= [] andalso
        lists:all(
            fun(Value) ->
                Value =:= null orelse Value =:= undefined orelse
                    (is_integer(Value) andalso Value >= 0)
            end,
            maps:values(Limits)
        );
valid_limits(_) ->
    false.

%% Check a running byte count against the selected limit.
-spec within(non_neg_integer(), raw_bytes | decoded_bytes | line_bytes, limits()) -> boolean().
within(Size, Key, Limits) ->
    case maps:get(Key, Limits, null) of
        null -> true;
        undefined -> true;
        Limit -> Size =< Limit
    end.

%% Look up a response header by name.
-spec header(<<_:96>>, [{binary(), binary()}]) -> binary() | undefined.
header(Name, Headers) ->
    case [Value || {Key, Value} <- Headers, string:lowercase(Key) =:= Name] of
        [Value | _] -> Value;
        [] -> undefined
    end.

%% Decode buffered JSON into a value or a public parse failure.
-spec safe_json(binary()) -> {ok, openai_request:json_value()} | {error, openai:error()}.
safe_json(Bytes) ->
    try
        {ok, json:decode(openai_text:json_bytes(Bytes))}
    catch
        _:_ -> error_value(invalid_response)
    end.

%% Build a body error without including response bytes.
-spec error_value(atom()) -> {error, #{kind := atom(), message := <<_:208>>}}.
error_value(Kind) ->
    {error, #{kind => Kind, message => <<"HTTP body operation failed">>}}.

%% Ignore unsupported asynchronous messages without advancing the body.
-doc false.
-spec handle_cast(term(), state()) -> {noreply, state()}.
handle_cast(_, State) ->
    {noreply, State}.

%% Release remaining network resources when the body process exits.
-doc false.
-spec terminate(term(), state()) -> ok.
terminate(_, State) ->
    _ = close_network(State),
    _ =
        case maps:get(cursor_process, State) of
            undefined -> ok;
            Cursor -> _ = openai_body_cursor:release(Cursor)
        end,
    case maps:get(decoder, State) of
        undefined -> ok;
        Decoder -> openai_content:close(Decoder)
    end,
    ok.

%% Redact buffered response data from OTP status output.
-doc false.
-spec format_status(map()) -> #{state := redacted}.
format_status(_) ->
    #{state => redacted}.
