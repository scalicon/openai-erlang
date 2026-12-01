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

-type producer() :: #{
    open := fun(() -> {ok, term()} | {error, term()}),
    next := fun(
        (term(), pos_integer()) -> {ok, binary(), term()} | {eof, term()} | {error, term(), term()}
    ),
    close := fun((term()) -> ok | {error, term()}),
    reset => fun((term()) -> {ok, term()} | {error, term(), term()}),
    length => non_neg_integer()
}.
-type source() ::
    binary() | {path, file:filename_all()} | {file, file:filename_all()} | {producer, producer()}.
-type part() ::
    source()
    | {binary() | null, source()}
    | {binary() | null, source(), binary() | null}
    | {binary() | null, source(), binary() | null, [{binary(), binary()}]}.
-type plan() :: #{
    upload_segments := [source()],
    upload_content_type := binary() | undefined,
    upload_files => [{binary(), part()}],
    upload_form => openai_request:json_value() | omit | undefined
}.
-type ready() :: #{
    upload_pid := pid(),
    upload_length := non_neg_integer() | undefined,
    upload_replayable := boolean(),
    upload_hash := binary() | undefined,
    upload_content_type := binary() | undefined
}.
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
            fun(_, V) ->
                V =/= omit andalso V =/= undefined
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
                            {V, Rest} ->
                                Bytes =
                                    case Mode of
                                        text ->
                                            true = is_binary(V),
                                            V = unicode:characters_to_binary(V, utf8, utf8);
                                        json ->
                                            iolist_to_binary(json:encode(V))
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

-doc false.
-spec plan(map()) -> plan().
plan(#{files := Files} = Request) ->
    true = is_list(Files),
    false = maps:is_key(body, Request),
    Boundary = boundary(maps:get(headers, Request, [])),
    P = multipart(#{}, Files, Boundary),
    P#{upload_files => Files, upload_form => maps:get(json, Request, undefined)};
plan(#{body := Source}) ->
    ok = valid_source(Source),
    #{upload_segments => [Source], upload_content_type => undefined}.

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
            quote(K),
            <<"\"\r\n\r\n">>,
            V,
            <<"\r\n">>
        ]
     || {K, V} <- Fields
    ],
    FileSegments = [part(K, V, Boundary) || {K, V} <- Files],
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
form_pairs(Pairs) ->
    {Order, Values} = lists:foldl(
        fun({K, V}, {Keys, Map}) ->
            case maps:find(K, Map) of
                error -> {Keys ++ [K], Map#{K => V}};
                {ok, <<>>} -> {Keys, Map#{K := V}};
                {ok, Old} when is_binary(Old) -> {Keys, Map#{K := [Old, V]}};
                {ok, List} -> {Keys, Map#{K := List ++ [V]}}
            end
        end,
        {[], #{}},
        Pairs
    ),
    lists:append([
        case maps:get(K, Values) of
            V when is_binary(V) -> [{K, V}];
            Vs -> [{K, V} || V <- Vs]
        end
     || K <- Order
    ]).

boundary(Headers) ->
    CT = [V || {K, V} <- Headers, string:lowercase(K) =:= <<"content-type">>, is_binary(V)],
    case CT of
        [<<"multipart/form-data", _/binary>> = Value | _] ->
            Sections = [string:trim(S) || S <- binary:split(Value, <<";">>, [global])],
            Parameters = [
                S
             || S <- Sections,
                case string:lowercase(S) of
                    <<"boundary=", _/binary>> -> true;
                    _ -> false
                end
            ],
            case {binary:match(Value, <<"boundary">>), Parameters} of
                {Match, [Parameter | _]} when Match =/= nomatch ->
                    <<_:9/binary, B0/binary>> = Parameter,
                    B = string:trim(B0, both, "\""),
                    true = byte_size(B) > 0,
                    true = binary:match(B, [<<"\r">>, <<"\n">>, <<0>>]) =:= nomatch,
                    B;
                _ ->
                    random_boundary()
            end;
        _ ->
            random_boundary()
    end.

random_boundary() ->
    binary:encode_hex(crypto:strong_rand_bytes(16), lowercase).

part(Name, Value, Boundary) ->
    true = is_binary(Name),
    {Filename, Source, Mime0, Extra} =
        case Value of
            {N, S, M, H} ->
                {N, S, M, H};
            {N, S, M} ->
                {N, S, M, []};
            {N, S} when N =/= file, N =/= path, N =/= producer -> {N, S, null, []};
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
        fun({K, V}) ->
            is_binary(K) andalso is_binary(V)
        end,
        Extra
    ),
    {ok, _} = openai_request:merge_headers([Extra]),
    Mime =
        case Mime0 of
            null when Filename =:= null; Filename =:= <<>> -> undefined;
            null ->
                {A, B, []} = cow_mimetypes:all(Filename),
                <<A/binary, "/", B/binary>>;
            _ ->
                Mime0
        end,
    Hs =
        case
            lists:any(
                fun({K, _}) ->
                    binary:match(string:lowercase(K), <<"content-type">>) =/= nomatch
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
        [[<<"\r\n">>, K, <<": ">>, V] || {K, V} <- Hs],
        <<"\r\n\r\n">>
    ]),
    [Head, Source, <<"\r\n">>].

quote(Bin) ->
    true = is_binary(Bin),
    Bin = unicode:characters_to_binary(Bin, utf8, utf8),
    iolist_to_binary([
        case C of
            $" -> <<"%22">>;
            $\\ -> <<"\\\\">>;
            _ when C =< 31, C =/= 27 -> ["%", binary:encode_hex(<<C>>)];
            _ -> <<C>>
        end
     || <<C>> <= Bin
    ]).

valid_source(B) when is_binary(B) ->
    ok;
valid_source({Tag, Path}) when Tag =:= path; Tag =:= file ->
    true = is_binary(Path) orelse is_list(Path),
    ok;
valid_source({producer, Spec}) when is_map(Spec) ->
    true = lists:all(
        fun(K) ->
            lists:member(K, [open, next, close, reset, length])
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

worker(Parent, Tag, #{upload_segments := Segments, upload_content_type := CT}, NeedHash) ->
    ParentM = monitor(process, Parent),
    put(upload_opened, []),
    put(upload_transport_tag, make_ref()),
    put(upload_action, open),
    try
        Sources = [open_source(S) || S <- Segments],
        Replay = lists:all(fun can_reset/1, Sources),
        Lengths = [source_length(S) || S <- Sources],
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
                    H = hash_sources(Sources, crypto:hash_init(sha256)),
                    _ = reset_sources(Sources),
                    crypto:hash_final(H)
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

open_source(B) when is_binary(B) ->
    B;
open_source({path, Path}) ->
    {ok, B} = file:read_file(Path),
    B;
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

source_length(B) when is_binary(B) ->
    byte_size(B);
source_length({opened_file, _, Size}) ->
    Size;
source_length({opened_producer, Spec, _}) ->
    maps:get(length, Spec, undefined).

can_reset({opened_producer, Spec, _}) ->
    maps:is_key(reset, Spec);
can_reset(_) ->
    true.

reset_sources(Sources) ->
    lists:foreach(
        fun
            ({opened_file, IO, _}) ->
                {ok, 0} = file:position(IO, bof);
            ({opened_producer, Spec, Ref}) ->
                case (maps:get(reset, Spec))(get(Ref)) of
                    {ok, S} ->
                        put(Ref, S),
                        ok;
                    {error, _, S} ->
                        put(Ref, S),
                        error(reset_failed)
                end;
            (_) ->
                ok
        end,
        Sources
    ).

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
                        fun(S) ->
                            stream_source(
                                S,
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

-spec stream_source(opened_source(), send_channel(), non_neg_integer()) -> ok.
stream_source(
    B, #{gun_pid := Gun, stream_ref := Stream, parent_pid := Parent, control_ref := Tag}, _
) when is_binary(B) ->
    check_pause(Parent, Tag),
    case B of
        <<>> ->
            ok;
        _ ->
            N = min(?CHUNK, byte_size(B)),
            <<Chunk:N/binary, Rest/binary>> = B,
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
    S, #{gun_pid := Gun, stream_ref := Stream, parent_pid := Parent, control_ref := Tag}, Count
) ->
    check_pause(Parent, Tag),
    case read_source(S) of
        eof ->
            case source_length(S) of
                undefined -> ok;
                Count -> ok;
                _ -> error(length_mismatch)
            end;
        {ok, B} ->
            case source_length(S) of
                N when is_integer(N), N =:= Count + byte_size(B) ->
                    eof = read_source(S),
                    chunk(B, #{
                        gun_pid => Gun,
                        stream_ref => Stream,
                        parent_pid => Parent,
                        control_ref => Tag
                    });
                _ ->
                    chunk(B, #{
                        gun_pid => Gun,
                        stream_ref => Stream,
                        parent_pid => Parent,
                        control_ref => Tag
                    }),
                    stream_source(
                        S,
                        #{
                            gun_pid => Gun,
                            stream_ref => Stream,
                            parent_pid => Parent,
                            control_ref => Tag
                        },
                        Count + byte_size(B)
                    )
            end
    end.

validate_zero(Sources) ->
    lists:foreach(
        fun
            (B) when is_binary(B) ->
                0 = byte_size(B),
                ok;
            (S) ->
                eof = read_source(S),
                ok
        end,
        Sources
    ).

read_source({opened_file, IO, _}) ->
    case file:read(IO, ?CHUNK) of
        eof -> eof;
        {ok, B} -> {ok, B}
    end;
read_source({opened_producer, Spec, Ref}) ->
    case (maps:get(next, Spec))(get(Ref), ?CHUNK) of
        {ok, B, S} when is_binary(B), byte_size(B) > 0, byte_size(B) =< ?CHUNK ->
            put(Ref, S),
            {ok, B};
        {eof, S} ->
            put(Ref, S),
            eof;
        {error, _, S} ->
            put(Ref, S),
            error(source_failed)
    end.

-spec chunk(binary(), send_channel()) -> ok.
chunk(B, #{gun_pid := Gun, stream_ref := Stream, parent_pid := Parent, control_ref := Tag}) ->
    check_pause(Parent, Tag),
    Fin =
        case get(upload_remaining) of
            undefined ->
                nofin;
            N when N >= byte_size(B) ->
                Left = N - byte_size(B),
                put(upload_remaining, Left),
                case Left of
                    0 -> fin;
                    _ -> nofin
                end
        end,
    Parent ! {upload_sending, self(), Tag},
    ok = gun:data(Gun, Stream, Fin, B),
    ok = barrier(Gun, Stream, Fin =:= fin),
    Parent ! {upload_progress, self(), Tag},
    ok.

check_pause(Parent, Tag) ->
    receive
        {upload_pause, Parent, Tag} -> throw({upload_paused, get(upload_transport_tag)})
    after 0 -> ok
    end.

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

hash_sources([], H) ->
    H;
hash_sources([B | Rest], H) when is_binary(B) ->
    hash_sources(Rest, crypto:hash_update(H, B));
hash_sources([S | Rest], H) ->
    case read_source(S) of
        eof -> hash_sources(Rest, H);
        {ok, B} -> hash_sources([S | Rest], crypto:hash_update(H, B))
    end.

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
            fun(R) ->
                R =:= ok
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

-spec send(ready(), pid(), gun:stream_ref(), pid()) -> ok.
send(#{upload_pid := P}, Gun, Stream, Parent) ->
    P ! {upload_send, Parent, Gun, Stream},
    ok.

-spec stop({pid(), reference(), reference()}) -> ok | {error, openai:error()}.
stop(Worker) ->
    stop(Worker, 2000).

-spec reset({pid(), reference(), reference()}) -> ok.
reset({P, _, Tag}) ->
    P ! {upload_reset, self(), Tag},
    ok.

-spec stop({pid(), reference(), reference()}, non_neg_integer()) -> ok | {error, openai:error()}.
stop({P, M, Tag}, Budget) ->
    Deadline = erlang:monotonic_time(millisecond) + Budget,
    P ! {upload_stop, self(), Tag},
    receive
        {upload_closed, P, Tag, Result} ->
            receive
                {'DOWN', M, process, P, normal} ->
                    case Result of
                        ok -> ok;
                        source_failed -> failure(upload_source_failed);
                        _ -> failure(cleanup_timeout)
                    end
            after max(0, Deadline - erlang:monotonic_time(millisecond)) ->
                failed_cleanup(P, M, Deadline)
            end;
        {'DOWN', M, process, P, _} ->
            failure(cleanup_timeout)
    after Budget -> failed_cleanup(P, M, Deadline)
    end.

failed_cleanup(P, M, Deadline) ->
    exit(P, kill),
    receive
        {'DOWN', M, process, P, _} -> failure(cleanup_timeout)
    after max(0, Deadline - erlang:monotonic_time(millisecond)) -> failure(cleanup_timeout)
    end.

-spec replayable(body()) -> boolean().
replayable(#{upload_replayable := R}) ->
    R;
replayable(B) when is_binary(B) ->
    true.

-spec framing(ready()) -> [{binary(), binary()}].
framing(#{upload_length := undefined}) ->
    [{<<"transfer-encoding">>, <<"chunked">>}];
framing(#{upload_length := N}) ->
    [{<<"content-length">>, integer_to_binary(N)}].

-spec headers(ready(), [{binary(), binary()}]) -> [{binary(), binary()}].
headers(#{upload_content_type := undefined}, H) ->
    H;
headers(#{upload_content_type := CT}, H) ->
    case lists:keyfind(<<"content-type">>, 1, H) of
        false ->
            H ++ [{<<"content-type">>, CT}];
        {_, <<"multipart/form-data", _/binary>> = Old} ->
            case binary:match(Old, <<"boundary">>) of
                nomatch -> lists:keyreplace(<<"content-type">>, 1, H, {<<"content-type">>, CT});
                _ -> H
            end;
        _ ->
            H
    end.

-spec hash(binary() | ready()) -> binary().
hash(B) when is_binary(B) ->
    crypto:hash(sha256, B);
hash(#{upload_hash := H}) when is_binary(H) ->
    H.

failure(Kind) ->
    {error, #{kind => Kind, message => <<"Upload source operation failed">>}}.
