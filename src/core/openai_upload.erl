%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_upload).

-moduledoc "Request-owned multipart plans and cancellable source reading; no independent transport.".

-export([
    plan/1,
    configure/2,
    encode_fields/3,
    start/2,
    send/4,
    reset/1,
    stop/1, stop/2,
    replayable/1,
    framing/1,
    headers/2,
    hash/1
]).

-export_type([source/0, part/0, producer/0, plan/0, body/0, ready/0]).

%% One source worker owns sources/files and its parent monitor until finally.
%% This is distinct from a send channel, whose Gun/stream can change on replay.
-type source_owner() :: #{
    parent_pid := pid(), parent_monitor := reference(), control_ref := reference()
}.
-type send_channel() :: #{
    gun_pid := pid(),
    stream_ref := gun:stream_ref(),
    parent_pid := pid(),
    control_ref := reference()
}.
-type opened_source() ::
    binary()
    | {opened_file, file:io_device(), non_neg_integer()}
    | {opened_producer, producer(), reference()}.
%% Endpoint-specific multipart field encodings; raw_field=null disables the
%% sole-field raw alternative. Existing precedence and file ownership are unchanged.
-type field_encoding() :: #{
    encodings := [{binary(), binary(), json | text}],
    raw_field := binary() | null,
    files := [{binary(), part()}]
}.

-doc "Upload callbacks and optional length and rewind support.".
-type producer() :: #{
    open := fun(() -> {ok, term()} | {error, term()}),
    next := fun(
        (term(), pos_integer()) -> {ok, binary(), term()} | {eof, term()} | {error, term(), term()}
    ),
    close := fun((term()) -> ok | {error, term()}),
    reset => fun((term()) -> {ok, term()} | {error, term(), term()}),
    length => non_neg_integer()
}.
-doc "Bytes, file source or producer supplying upload data.".
-type source() ::
    binary() | {path, file:filename_all()} | {file, file:filename_all()} | {producer, producer()}.
-doc "File data and optional multipart filename and content metadata.".
-type part() ::
    source()
    | {binary() | null, source()}
    | {binary() | null, source(), binary() | null}
    | {binary() | null, source(), binary() | null, [{binary(), binary()}]}.
-doc "Multipart framing and sources prepared before network transmission.".
-type plan() :: #{
    upload_segments := [source()],
    upload_content_type := binary() | undefined,
    upload_files => [{binary(), part()}],
    upload_form => openai_request:json_value() | omit | undefined
}.
-doc "Opened upload state for an admitted request.".
-type ready() :: #{
    upload_pid := pid(),
    upload_length := non_neg_integer() | undefined,
    upload_replayable := boolean(),
    upload_hash := binary() | undefined,
    upload_content_type := binary() | undefined
}.
-doc "Body representation accepted by the upload pipeline.".
-type body() :: binary() | plan() | ready().

-define(CHUNK, 65536).

-doc "Internal per-endpoint text/JSON parts and sole-field raw alternative; not a resource API.".
-spec encode_fields(map(), map() | null, field_encoding()) -> {ok, map()} | {error, openai:error()}.
encode_fields(Body, Extra, #{encodings := Encodings, raw_field := RawField, files := Files}) ->
    try
        true = is_map(Body),
        Overrides =
            case Extra of
                null ->
                    #{};
                _ ->
                    true = is_map(Extra),
                    Extra
            end,
        Merged = maps:filter(
            fun(_, Value) ->
                Value =/= omit andalso Value =/= undefined
            end,
            maps:merge(Body, Overrides)
        ),
        case {Files, maps:keys(Merged)} of
            {[], [RawField]} when is_binary(RawField) ->
                Text = maps:get(RawField, Merged),
                true = is_binary(Text),
                Text = unicode:characters_to_binary(Text, utf8, utf8),
                {_, Mime, text} = lists:keyfind(RawField, 1, Encodings),
                {ok, #{body => Text, headers => [{<<"Content-Type">>, Mime}]}};
            _ ->
                {Data, Encoded} = lists:foldl(
                    fun({Name, Mime, Mode}, {Map, Acc}) ->
                        case maps:take(Name, Map) of
                            error ->
                                {Map, Acc};
                            {Value, Rest} ->
                                Bytes =
                                    case Mode of
                                        text ->
                                            true = is_binary(Value),
                                            Value = unicode:characters_to_binary(Value, utf8, utf8);
                                        json ->
                                            iolist_to_binary(json:encode(Value))
                                    end,
                                {Rest, Acc ++ [{Name, {null, Bytes, Mime}}]}
                        end
                    end,
                    {Merged, Files},
                    Encodings
                ),
                {ok, #{
                    json => Data,
                    files => Encoded,
                    headers => [{<<"Content-Type">>, <<"multipart/form-data">>}]
                }}
        end
    catch
        _:_ -> failure(invalid_argument)
    end.

%% Prepare a replay plan before opening any upload source.
-doc false.
-spec plan(map()) -> plan().
plan(#{files := Files} = Request) ->
    true = is_list(Files),
    false = maps:is_key(body, Request),
    Boundary = boundary(maps:get(headers, Request, [])),
    Plan = multipart(#{}, Files, Boundary),
    Plan#{upload_files => Files, upload_form => maps:get(json, Request, undefined)};
plan(#{body := Source}) ->
    ok = valid_source(Source),
    #{upload_segments => [Source], upload_content_type => undefined}.

-doc "Set up request framing and body handling for the selected plan.".
-spec configure(plan(), [{binary(), binary()}]) -> plan().
configure(#{upload_files := [], upload_form := Form}, Headers) ->
    case lists:keyfind(<<"content-type">>, 1, Headers) of
        {_, <<"multipart/form-data", _/binary>>} ->
            multipart(Form, [], boundary(Headers));
        _ ->
            {ok, Prepared} = openai_request:prepare(#{
                ref => make_ref(),
                method => post,
                path => <<"/">>,
                json => Form
            }),
            #{upload_segments => [maps:get(body, Prepared)], upload_content_type => undefined}
    end;
configure(#{upload_files := Files, upload_form := Form}, Headers) ->
    Data =
        case lists:keyfind(<<"content-type">>, 1, Headers) of
            {_, <<"multipart/form-data", _/binary>>} -> Form;
            _ -> undefined
        end,
    multipart(Data, Files, boundary(Headers));
configure(Plan, _) ->
    Plan.

%% Assemble multipart fields and file sources around a common boundary.
-spec multipart(openai_request:json_value() | undefined | omit, [{binary(), part()}], binary()) ->
    plan().
multipart(Data, Files, Boundary) ->
    Fields =
        case Data of
            undefined ->
                [];
            omit ->
                [];
            null ->
                [];
            false ->
                [];
            <<>> ->
                [];
            [] ->
                [];
            Zero when Zero == 0 -> [];
            _ ->
                true = is_map(Data),
                Encoded = openai_request:encode_query(Data),
                true = is_binary(Encoded),
                form_pairs(uri_string:dissect_query(Encoded))
        end,
    Form = [
        [
            <<"--", Boundary/binary, "\r\nContent-Disposition: form-data; name=\"">>,
            quote(Key),
            <<"\"\r\n\r\n">>,
            Value,
            <<"\r\n">>
        ]
     || {Key, Value} <- Fields
    ],
    FileSegments = [part(Key, Value, Boundary) || {Key, Value} <- Files],
    true = length(FileSegments) =:= length(Files),
    #{
        upload_segments => lists:append([
            lists:append(Form),
            lists:append(FileSegments),
            [<<"--", Boundary/binary, "--\r\n">>]
        ]),
        upload_content_type => <<"multipart/form-data; boundary=", Boundary/binary>>
    }.

%% Python groups repeated flattened keys before HTTPX. An initial empty value
%% is replaced because its serializer tests the existing string's truthiness.
-spec form_pairs([{binary() | string(), binary() | string() | true}]) -> [{binary(), binary()}].
form_pairs(Pairs) ->
    {Order, Values} = lists:foldl(
        fun({Key, Value}, {Keys, Map}) ->
            case maps:find(Key, Map) of
                error -> {Keys ++ [Key], Map#{Key => Value}};
                {ok, <<>>} -> {Keys, Map#{Key := Value}};
                {ok, Old} when is_binary(Old) -> {Keys, Map#{Key := [Old, Value]}};
                {ok, List} -> {Keys, Map#{Key := List ++ [Value]}}
            end
        end,
        {[], #{}},
        Pairs
    ),
    lists:append([
        case maps:get(Key, Values) of
            Value when is_binary(Value) -> [{Key, Value}];
            Vs -> [{Key, Value} || Value <- Vs]
        end
     || Key <- Order
    ]).

%% Validate or generate the delimiter for this multipart body.
-spec boundary(openai_request:headers()) -> binary().
boundary(Headers) ->
    CT = [
        HeaderValue
     || {Key, HeaderValue} <- Headers,
        string:lowercase(Key) =:= <<"content-type">>,
        is_binary(HeaderValue)
    ],
    case CT of
        [<<"multipart/form-data", _/binary>> = Value | _] ->
            Sections = [
                string:trim(PartText)
             || PartText <- binary:split(Value, <<";">>, [global])
            ],
            Parameters = [
                PartText
             || PartText <- Sections,
                case string:lowercase(PartText) of
                    <<"boundary=", _/binary>> -> true;
                    _ -> false
                end
            ],
            case {binary:match(Value, <<"boundary">>), Parameters} of
                {Match, [Parameter | _]} when Match =/= nomatch ->
                    <<_:9/binary, RawBoundary/binary>> = Parameter,
                    BoundaryValue = string:trim(RawBoundary, both, "\""),
                    true = byte_size(BoundaryValue) > 0,
                    true = binary:match(BoundaryValue, [<<"\r">>, <<"\n">>, <<0>>]) =:= nomatch,
                    BoundaryValue;
                _ ->
                    random_boundary()
            end;
        _ ->
            random_boundary()
    end.

%% Generate a fresh multipart boundary for a request.
-spec random_boundary() -> <<_:256>>.
random_boundary() ->
    binary:encode_hex(crypto:strong_rand_bytes(16), lowercase).

%% Construct one multipart section with its disposition and content headers.
-spec part(binary(), part(), binary()) -> [source()].
part(Name, Value, Boundary) ->
    true = is_binary(Name),
    {Filename, Source, Mime0, Extra} =
        case Value of
            {PartFilename, PartSource, MediaType, Headers} ->
                {PartFilename, PartSource, MediaType, Headers};
            {PartFilename, PartSource, MediaType} ->
                {PartFilename, PartSource, MediaType, []};
            {PartFilename, PartSource} when
                PartFilename =/= file, PartFilename =/= path, PartFilename =/= producer
            ->
                {PartFilename, PartSource, null, []};
            {Tag, Path} when Tag =:= file; Tag =:= path ->
                {unicode:characters_to_binary(filename:basename(Path)), Value, null, []};
            _ ->
                {<<"upload">>, Value, null, []}
        end,
    true = Filename =:= null orelse is_binary(Filename),
    ok = valid_source(Source),
    true = Mime0 =:= null orelse is_binary(Mime0),
    true = is_list(Extra),
    true = lists:all(
        fun({Key, HeaderValue}) ->
            is_binary(Key) andalso is_binary(HeaderValue)
        end,
        Extra
    ),
    {ok, _} = openai_request:merge_headers([Extra]),
    Mime =
        case Mime0 of
            null when Filename =:= null; Filename =:= <<>> -> undefined;
            null ->
                {MainType, Subtype, []} = cow_mimetypes:all(Filename),
                <<MainType/binary, "/", Subtype/binary>>;
            _ ->
                Mime0
        end,
    Hs =
        case
            lists:any(
                fun({Key, _}) ->
                    binary:match(string:lowercase(Key), <<"content-type">>) =/= nomatch
                end,
                Extra
            )
        of
            true -> Extra;
            false when Mime =:= undefined -> Extra;
            false -> Extra ++ [{<<"Content-Type">>, Mime}]
        end,
    FN =
        case Filename of
            null -> <<>>;
            <<>> -> <<>>;
            _ -> <<"; filename=\"", (quote(Filename))/binary, "\"">>
        end,
    {ok, _} = openai_request:merge_headers([Hs]),
    Head = iolist_to_binary([
        <<"--", Boundary/binary, "\r\nContent-Disposition: form-data; name=\"">>,
        quote(Name),
        <<"\"">>,
        FN,
        [[<<"\r\n">>, Key, <<": ">>, HeaderValue] || {Key, HeaderValue} <- Hs],
        <<"\r\n\r\n">>
    ]),
    [Head, Source, <<"\r\n">>].

%% Escape a value for a quoted multipart header.
-spec quote(binary()) -> binary().
quote(Bin) ->
    true = is_binary(Bin),
    Bin = unicode:characters_to_binary(Bin, utf8, utf8),
    iolist_to_binary([
        case Byte of
            $" -> <<"%22">>;
            $\\ -> <<"\\\\">>;
            _ when Byte =< 31, Byte =/= 27 -> ["%", binary:encode_hex(<<Byte>>)];
            _ -> <<Byte>>
        end
     || <<Byte>> <= Bin
    ]).

%% Check a producer definition before invoking any callbacks.
-spec valid_source(source()) -> ok.
valid_source(Bytes) when is_binary(Bytes) ->
    ok;
valid_source({Tag, Path}) when Tag =:= path; Tag =:= file ->
    true = is_binary(Path) orelse is_list(Path),
    ok;
valid_source({producer, Spec}) when is_map(Spec) ->
    true = lists:all(
        fun(Key) ->
            lists:member(Key, [open, next, close, reset, length])
        end,
        maps:keys(Spec)
    ),
    true = is_function(maps:get(open, Spec), 0),
    true = is_function(maps:get(next, Spec), 2),
    true = is_function(maps:get(close, Spec), 1),
    true = not maps:is_key(reset, Spec) orelse is_function(maps:get(reset, Spec), 1),
    true =
        not maps:is_key(length, Spec) orelse
            (is_integer(maps:get(length, Spec)) andalso maps:get(length, Spec) >= 0),
    ok.

-doc "Start the upload worker for the current attempt.".
-spec start(plan(), boolean()) -> {pid(), reference(), reference()}.
start(Plan, NeedHash) ->
    Parent = self(),
    Tag = make_ref(),
    {Pid, Monitor} = spawn_opt(
        fun() ->
            worker(Parent, Tag, Plan, NeedHash)
        end,
        [link, monitor]
    ),
    {Pid, Monitor, Tag}.

%% Own the upload sources and close them when the worker exits.
-spec worker(pid(), reference(), plan(), boolean()) ->
    ok | failed | source_failed | {upload_closed, pid(), reference(), ok | failed | source_failed}.
worker(Parent, Tag, #{upload_segments := Segments, upload_content_type := CT}, NeedHash) ->
    ParentM = monitor(process, Parent),
    put(upload_opened, []),
    put(upload_transport_tag, make_ref()),
    put(upload_action, open),
    try
        Sources = [open_source(Segment) || Segment <- Segments],
        Replay = lists:all(fun can_reset/1, Sources),
        Lengths = [source_length(Segment) || Segment <- Sources],
        Length =
            case lists:member(undefined, Lengths) of
                true -> undefined;
                false -> lists:sum(Lengths)
            end,
        put(upload_length, Length),
        Hash =
            case NeedHash of
                false ->
                    undefined;
                true ->
                    true = Replay,
                    UploadHash = hash_sources(Sources, crypto:hash_init(sha256)),
                    _ = reset_sources(Sources),
                    crypto:hash_final(UploadHash)
            end,
        case Length of
            0 -> validate_zero(Sources);
            _ -> ok
        end,
        Ready = #{
            upload_content_type => CT,
            upload_pid => self(),
            upload_length => Length,
            upload_replayable => Replay,
            upload_hash => Hash
        },
        Parent ! {upload_ready, self(), Tag, Ready},
        run_sources(
            #{parent_pid => Parent, parent_monitor => ParentM, control_ref => Tag}, Sources, false
        )
    catch
        _:_ ->
            ResetFailed = get(upload_action) =:= reset,
            put(upload_failed, not ResetFailed),
            Parent !
                {
                    case ResetFailed of
                        true -> upload_reset_failed;
                        false -> upload_failed
                    end,
                    self(),
                    Tag
                },
            receive
                {upload_stop, Parent, Tag} -> Parent ! {upload_closed, self(), Tag, close_sources()}
            after 2000 -> close_sources()
            end
    end.

%% Acquire a source and retain its cleanup state.
-spec open_source(source()) -> opened_source().
open_source(Bytes) when is_binary(Bytes) ->
    Bytes;
open_source({path, Path}) ->
    {ok, Bytes} = file:read_file(Path),
    Bytes;
open_source({file, Path}) ->
    {ok, IO} = file:open(Path, [read, binary, raw]),
    put(upload_opened, [{file, IO} | get(upload_opened)]),
    {ok, Size} = file:position(IO, eof),
    {ok, 0} = file:position(IO, bof),
    {opened_file, IO, Size};
open_source({producer, Spec}) ->
    {ok, State} = (maps:get(open, Spec))(),
    Ref = make_ref(),
    put(Ref, State),
    put(upload_opened, [{producer, Spec, Ref} | get(upload_opened)]),
    {opened_producer, Spec, Ref}.

%% Determine whether the source declares a byte length.
-spec source_length(opened_source()) -> non_neg_integer() | undefined.
source_length(Bytes) when is_binary(Bytes) ->
    byte_size(Bytes);
source_length({opened_file, _, Size}) ->
    Size;
source_length({opened_producer, Spec, _}) ->
    maps:get(length, Spec, undefined).

%% Check whether the producer can be rewound for another attempt.
-spec can_reset(opened_source()) -> boolean().
can_reset({opened_producer, Spec, _}) ->
    maps:is_key(reset, Spec);
can_reset(_) ->
    true.

%% Rewind all opened sources before replay.
-spec reset_sources([opened_source()]) -> ok.
reset_sources(Sources) ->
    lists:foreach(
        fun
            ({opened_file, IO, _}) ->
                {ok, 0} = file:position(IO, bof);
            ({opened_producer, Spec, Ref}) ->
                case (maps:get(reset, Spec))(get(Ref)) of
                    {ok, ResetSource} ->
                        put(Ref, ResetSource),
                        ok;
                    {error, _, ResetSource} ->
                        put(Ref, ResetSource),
                        error(reset_failed)
                end;
            (_) ->
                ok
        end,
        Sources
    ).

%% Process the ordered sources for this attempt.
-spec run_sources(source_owner(), [opened_source()], boolean()) -> ok.
run_sources(#{parent_pid := Parent, parent_monitor := ParentM, control_ref := Tag}, Sources, Sent) ->
    Token = get(upload_transport_tag),
    try
        source_loop(
            #{parent_pid => Parent, parent_monitor => ParentM, control_ref => Tag}, Sources, Sent
        )
    catch
        throw:{upload_transport_failed, Token} ->
            Parent ! {upload_transport_failed, self(), Tag},
            run_sources(
                #{parent_pid => Parent, parent_monitor => ParentM, control_ref => Tag},
                Sources,
                true
            );
        throw:{upload_paused, Token} ->
            run_sources(
                #{parent_pid => Parent, parent_monitor => ParentM, control_ref => Tag},
                Sources,
                true
            )
    end.

%% Advance through multipart sources in wire order.
-spec source_loop(source_owner(), [opened_source()], boolean()) -> ok.
source_loop(#{parent_pid := Parent, parent_monitor := ParentM, control_ref := Tag}, Sources, Sent) ->
    receive
        {upload_pause, Parent, Tag} ->
            source_loop(
                #{parent_pid => Parent, parent_monitor => ParentM, control_ref => Tag},
                Sources,
                Sent
            );
        {upload_reset, Parent, Tag} ->
            put(upload_action, reset),
            case Sent of
                true -> reset_sources(Sources);
                false -> ok
            end,
            case get(upload_length) of
                0 -> validate_zero(Sources);
                _ -> ok
            end,
            put(upload_action, idle),
            Parent ! {upload_reset_ready, self(), Tag},
            source_loop(
                #{parent_pid => Parent, parent_monitor => ParentM, control_ref => Tag},
                Sources,
                false
            );
        {upload_send, Parent, Gun, Stream} ->
            put(upload_action, send),
            put(upload_remaining, get(upload_length)),
            case Sent of
                true -> reset_sources(Sources);
                false -> ok
            end,
            ok = barrier(Gun, Stream, get(upload_length) =:= 0),
            Parent ! {upload_progress, self(), Tag},
            case get(upload_length) of
                0 ->
                    ok;
                _ ->
                    lists:foreach(
                        fun(Source) ->
                            stream_source(
                                Source,
                                #{
                                    gun_pid => Gun,
                                    stream_ref => Stream,
                                    parent_pid => Parent,
                                    control_ref => Tag
                                },
                                0
                            )
                        end,
                        Sources
                    )
            end,
            case get(upload_remaining) of
                undefined ->
                    Parent ! {upload_sending, self(), Tag},
                    ok = gun:data(Gun, Stream, fin, <<>>),
                    ok = barrier(Gun, Stream, true),
                    ok;
                0 ->
                    ok;
                _ ->
                    error(length_mismatch)
            end,
            Parent ! {upload_sent, self(), Tag},
            put(upload_action, idle),
            source_loop(
                #{parent_pid => Parent, parent_monitor => ParentM, control_ref => Tag},
                Sources,
                true
            );
        {upload_stop, Parent, Tag} ->
            Parent ! {upload_closed, self(), Tag, close_sources()};
        {'DOWN', ParentM, process, Parent, _} ->
            close_sources()
    end.

%% Pull from one source until completion or cancellation.
-spec stream_source(opened_source(), send_channel(), non_neg_integer()) -> ok.
stream_source(
    Bytes, #{gun_pid := Gun, stream_ref := Stream, parent_pid := Parent, control_ref := Tag}, _
) when is_binary(Bytes) ->
    check_pause(Parent, Tag),
    case Bytes of
        <<>> ->
            ok;
        _ ->
            Size = min(?CHUNK, byte_size(Bytes)),
            <<Chunk:Size/binary, Rest/binary>> = Bytes,
            chunk(Chunk, #{
                gun_pid => Gun, stream_ref => Stream, parent_pid => Parent, control_ref => Tag
            }),
            stream_source(
                Rest,
                #{gun_pid => Gun, stream_ref => Stream, parent_pid => Parent, control_ref => Tag},
                0
            )
    end;
stream_source(
    Source, #{gun_pid := Gun, stream_ref := Stream, parent_pid := Parent, control_ref := Tag}, Count
) ->
    check_pause(Parent, Tag),
    case read_source(Source) of
        eof ->
            case source_length(Source) of
                undefined -> ok;
                Count -> ok;
                _ -> error(length_mismatch)
            end;
        {ok, Bytes} ->
            case source_length(Source) of
                Size when is_integer(Size), Size =:= Count + byte_size(Bytes) ->
                    eof = read_source(Source),
                    chunk(Bytes, #{
                        gun_pid => Gun,
                        stream_ref => Stream,
                        parent_pid => Parent,
                        control_ref => Tag
                    });
                _ ->
                    chunk(Bytes, #{
                        gun_pid => Gun,
                        stream_ref => Stream,
                        parent_pid => Parent,
                        control_ref => Tag
                    }),
                    stream_source(
                        Source,
                        #{
                            gun_pid => Gun,
                            stream_ref => Stream,
                            parent_pid => Parent,
                            control_ref => Tag
                        },
                        Count + byte_size(Bytes)
                    )
            end
    end.

%% Check that a zero-length source produces no bytes.
-spec validate_zero([opened_source()]) -> ok.
validate_zero(Sources) ->
    lists:foreach(
        fun
            (Bytes) when is_binary(Bytes) ->
                0 = byte_size(Bytes),
                ok;
            (Source) ->
                eof = read_source(Source),
                ok
        end,
        Sources
    ).

%% Read and validate the producer's next result.
-spec read_source(opened_source()) -> eof | {ok, binary() | string()}.
read_source({opened_file, IO, _}) ->
    case file:read(IO, ?CHUNK) of
        eof -> eof;
        {ok, Bytes} -> {ok, Bytes}
    end;
read_source({opened_producer, Spec, Ref}) ->
    case (maps:get(next, Spec))(get(Ref), ?CHUNK) of
        {ok, Bytes, Source} when
            is_binary(Bytes), byte_size(Bytes) > 0, byte_size(Bytes) =< ?CHUNK
        ->
            put(Ref, Source),
            {ok, Bytes};
        {eof, Source} ->
            put(Ref, Source),
            eof;
        {error, _, Source} ->
            put(Ref, Source),
            error(source_failed)
    end.

%% Validate a chunk against the remaining source length.
-spec chunk(binary(), send_channel()) -> ok.
chunk(Bytes, #{gun_pid := Gun, stream_ref := Stream, parent_pid := Parent, control_ref := Tag}) ->
    check_pause(Parent, Tag),
    Fin =
        case get(upload_remaining) of
            undefined ->
                nofin;
            Size when Size >= byte_size(Bytes) ->
                Left = Size - byte_size(Bytes),
                put(upload_remaining, Left),
                case Left of
                    0 -> fin;
                    _ -> nofin
                end
        end,
    Parent ! {upload_sending, self(), Tag},
    ok = gun:data(Gun, Stream, Fin, Bytes),
    ok = barrier(Gun, Stream, Fin =:= fin),
    Parent ! {upload_progress, self(), Tag},
    ok.

%% Check for a pause request before pulling more bytes.
-spec check_pause(pid(), reference()) -> ok.
check_pause(Parent, Tag) ->
    receive
        {upload_pause, Parent, Tag} -> throw({upload_paused, get(upload_transport_tag)})
    after 0 -> ok
    end.

%% Wait for permission to continue producing upload data.
-spec barrier(pid(), reference() | [reference()], boolean()) -> ok.
barrier(Gun, Stream, AllowClosed) ->
    Result =
        try
            gun:stream_info(Gun, Stream)
        catch
            exit:_ -> failed
        end,
    case Result of
        {ok, Info} when is_map(Info) -> ok;
        {ok, undefined} when AllowClosed -> ok;
        _ -> throw({upload_transport_failed, get(upload_transport_tag)})
    end.

%% Compute the request digest across the opened sources.
-spec hash_sources([opened_source()], crypto:hash_state()) -> crypto:hash_state().
hash_sources([], HashState) ->
    HashState;
hash_sources([Bytes | Rest], HashState) when is_binary(Bytes) ->
    hash_sources(Rest, crypto:hash_update(HashState, Bytes));
hash_sources([Source | Rest], HashState) ->
    case read_source(Source) of
        eof -> hash_sources(Rest, HashState);
        {ok, Bytes} -> hash_sources([Source | Rest], crypto:hash_update(HashState, Bytes))
    end.

%% Release every source acquired by this worker.
-spec close_sources() -> failed | ok | source_failed.
close_sources() ->
    Results = [
        try
            case Source of
                {file, IO} -> file:close(IO);
                {producer, Spec, Ref} -> (maps:get(close, Spec))(get(Ref))
            end
        catch
            _:_ -> failed
        end
     || Source <- get(upload_opened)
    ],
    put(upload_opened, []),
    case
        lists:all(
            fun(Resource) ->
                Resource =:= ok
            end,
            Results
        )
    of
        true ->
            case get(upload_failed) of
                true -> source_failed;
                _ -> ok
            end;
        false ->
            failed
    end.

-doc "Deliver one chunk using the attempt's flow control.".
-spec send(ready(), pid(), gun:stream_ref(), pid()) -> ok.
send(#{upload_pid := UploadPid}, Gun, Stream, Parent) ->
    UploadPid ! {upload_send, Parent, Gun, Stream},
    ok.

-doc "Equivalent to `stop(Worker, 2000)`.".
-spec stop({pid(), reference(), reference()}) -> ok | {error, openai:error()}.
stop(Worker) ->
    stop(Worker, 2000).

-doc "Ask the worker to rewind for another attempt.".
-spec reset({pid(), reference(), reference()}) -> ok.
reset({UploadPid, _, Tag}) ->
    UploadPid ! {upload_reset, self(), Tag},
    ok.

-doc "Stop the worker and await cleanup under the supplied budget.".
-spec stop({pid(), reference(), reference()}, non_neg_integer()) -> ok | {error, openai:error()}.
stop({UploadPid, MonitorRef, Tag}, Budget) ->
    Deadline = erlang:monotonic_time(millisecond) + Budget,
    UploadPid ! {upload_stop, self(), Tag},
    receive
        {upload_closed, UploadPid, Tag, Result} ->
            receive
                {'DOWN', MonitorRef, process, UploadPid, normal} ->
                    case Result of
                        ok -> ok;
                        source_failed -> failure(upload_source_failed);
                        _ -> failure(cleanup_timeout)
                    end
            after max(0, Deadline - erlang:monotonic_time(millisecond)) ->
                failed_cleanup(UploadPid, MonitorRef, Deadline)
            end;
        {'DOWN', MonitorRef, process, UploadPid, _} ->
            failure(cleanup_timeout)
    after Budget -> failed_cleanup(UploadPid, MonitorRef, Deadline)
    end.

%% Handle cleanup that could not be confirmed before the deadline.
-spec failed_cleanup(pid(), reference(), integer()) -> {error, openai:error()}.
failed_cleanup(UploadPid, MonitorRef, Deadline) ->
    exit(UploadPid, kill),
    receive
        {'DOWN', MonitorRef, process, UploadPid, _} -> failure(cleanup_timeout)
    after max(0, Deadline - erlang:monotonic_time(millisecond)) -> failure(cleanup_timeout)
    end.

-doc "Check whether all upload components can be sent again.".
-spec replayable(body()) -> boolean().
replayable(#{upload_replayable := Replayable}) ->
    Replayable;
replayable(Bytes) when is_binary(Bytes) ->
    true.

-doc "Select known-length or streaming upload framing.".
-spec framing(ready()) -> [{binary(), binary()}].
framing(#{upload_length := undefined}) ->
    [{<<"transfer-encoding">>, <<"chunked">>}];
framing(#{upload_length := Size}) ->
    [{<<"content-length">>, integer_to_binary(Size)}].

-doc "Apply the content headers required by the upload plan.".
-spec headers(ready(), [{binary(), binary()}]) -> [{binary(), binary()}].
headers(#{upload_content_type := undefined}, Headers) ->
    Headers;
headers(#{upload_content_type := CT}, Headers) ->
    case lists:keyfind(<<"content-type">>, 1, Headers) of
        false ->
            Headers ++ [{<<"content-type">>, CT}];
        {_, <<"multipart/form-data", _/binary>> = Old} ->
            case binary:match(Old, <<"boundary">>) of
                nomatch ->
                    lists:keyreplace(<<"content-type">>, 1, Headers, {<<"content-type">>, CT});
                _ ->
                    Headers
            end;
        _ ->
            Headers
    end.

-doc "Request the payload digest used for signing.".
-spec hash(binary() | ready()) -> binary().
hash(Bytes) when is_binary(Bytes) ->
    crypto:hash(sha256, Bytes);
hash(#{upload_hash := UploadHash}) when is_binary(UploadHash) ->
    UploadHash.

%% Return an upload error without exposing producer state.
-spec failure(cleanup_timeout | invalid_argument | upload_source_failed) ->
    {error, #{
        kind := cleanup_timeout | invalid_argument | upload_source_failed, message := <<_:240>>
    }}.
failure(Kind) ->
    {error, #{kind => Kind, message => <<"Upload source operation failed">>}}.
