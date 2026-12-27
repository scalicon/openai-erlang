%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_files).

-moduledoc "Files resources and in-caller processing wait over existing upload/HTTP/Page/Body mechanisms.".

-export([
    create/2, create/3,
    retrieve/2, retrieve/3,
    delete/2, delete/3,
    list/2, list/3,
    content/2, content/3,
    retrieve_content/2, retrieve_content/3,
    wait_for_processing/2, wait_for_processing/3
]).

-export_type([create_params/0, options/0, poll_options/0]).

-export([prepare_create/2]).

%% Existing-object operation: ID escaping remains in existing/4, headers are
%% defaults only; request options keep their later override/omission precedence.
-type existing_endpoint() :: #{
    method := get | delete,
    response_mode := openai_response:mode(),
    suffix := binary(),
    headers := openai_request:headers()
}.
%% Monotonic milliseconds and a monitor owned by wait_for_processing's finally.
%% No deadline is added to each HTTP request; the reference checking order is kept.
-type processing_wait() :: #{
    started_at_ms := integer(),
    poll_interval_ms := non_neg_integer(),
    max_wait_ms := non_neg_integer(),
    coordinator_monitor := reference()
}.

-doc "Request fields for the create operation, separate from transport settings.".
-type create_params() :: #{
    atom() | binary() =>
        openai_upload:part() | openai_request:json_value() | map() | omit | undefined
}.
-doc """
Request overrides including response mode, timeouts and extra headers. Omitted settings inherit
client defaults where applicable.
""".
-type options() :: openai_request:resource_options().
-doc "Polling cadence and timeout settings for a resource workflow.".
-type poll_options() :: #{poll_interval_ms => non_neg_integer(), max_wait_ms => non_neg_integer()}.

-doc "Equivalent to `create(Client, Params, #{})`.".
-spec create(openai:client(), create_params()) -> openai:result().
create(Client, Params) ->
    create(Client, Params, #{}).

-doc "Required file/purpose; optional expires_after. File is a finite source/part descriptor, not a filename string.".
-spec create(openai:client(), create_params(), options()) -> openai:result().
create(Client, Params, Options) ->
    case prepare_create(Params, Options) of
        {ok, Request, Effective} -> openai:request(Client, Request, Effective);
        Error -> Error
    end.

%% The bulk helper starts these same prepared uploads with the existing async
%% HTTP driver, retaining its request ref for cancellation/cleanup confirmation.
-doc false.
-spec prepare_create(create_params(), options()) ->
    {ok, openai:request(), openai:request_options()} | {error, openai:error()}.
prepare_create(InputParams, Options) ->
    try
        {ok, #{<<"file">> := File, <<"purpose">> := _} = Params} = openai_request:resource_params(
            InputParams, [file, purpose, expires_after]
        ),
        Data = maps:map(
            fun(Key, Value) ->
                case {Key, Value} of
                    {<<"expires_after">>, Expiration} when is_map(Expiration) ->
                        canonical(Expiration);
                    _ ->
                        Value
                end
            end,
            maps:remove(<<"file">>, Params)
        ),
        Files =
            case File of
                Absent when Absent =:= omit; Absent =:= undefined -> [];
                _ -> [{<<"file">>, File}]
            end,
        case openai_request:resource_options(Data, Options, file_object) of
            {ok, RequestOptions} ->
                {ok,
                    #{
                        method => post,
                        path => <<"/files">>,
                        json => maps:get(json, RequestOptions),
                        query => maps:get(query, RequestOptions),
                        files => Files,
                        headers => [
                            {<<"Content-Type">>, <<"multipart/form-data">>}
                            | maps:get(headers, RequestOptions)
                        ]
                    },
                    (maps:without([json, query, headers], RequestOptions))#{
                        security => #{bearer_auth => true}
                    }};
            Error ->
                Error
        end
    catch
        _:_ -> invalid()
    end.

-doc "Equivalent to `retrieve(Client, ID, #{})`.".
-spec retrieve(openai:client(), binary()) -> openai:result().
retrieve(Client, ID) ->
    retrieve(Client, ID, #{}).

-doc "Fetch file metadata by ID using the requested response representation.".
-spec retrieve(openai:client(), binary(), options()) -> openai:result().
retrieve(Client, ID, Options) ->
    existing(
        Client,
        ID,
        #{method => get, response_mode => file_object, suffix => <<>>, headers => []},
        Options
    ).

-doc "Equivalent to `delete(Client, ID, #{})`.".
-spec delete(openai:client(), binary()) -> openai:result().
delete(Client, ID) ->
    delete(Client, ID, #{}).

-doc "Delete an explicitly selected file; parsed result is FileDeleted.".
-spec delete(openai:client(), binary(), options()) -> openai:result().
delete(Client, ID, Options) ->
    existing(
        Client,
        ID,
        #{method => delete, response_mode => file_deleted, suffix => <<>>, headers => []},
        Options
    ).

-doc "Equivalent to `list(Client, Params, #{})`.".
-spec list(openai:client(), map()) -> openai_page:result().
list(Client, Params) ->
    list(Client, Params, #{}).

-doc "CursorPage<FileObject>; optional after/limit/order/purpose, no eager continuation.".
-spec list(openai:client(), map(), options()) -> openai_page:result().
list(Client, Params, Options) ->
    openai_page:resource_request(
        Client,
        #{
            path => <<"/files">>,
            item_mode => file_object,
            allowed_query_params => [
                'after', limit, order, purpose
            ]
        },
        Params,
        Options
    ).

-doc "Equivalent to `content(Client, ID, #{})`.".
-spec content(openai:client(), binary()) -> openai:result().
content(Client, ID) ->
    content(Client, ID, #{}).

-doc "Decoded binary bytes by default. Raw retains original entity bytes; Body exposes incremental decoding and helpers.".
-spec content(openai:client(), binary(), options()) -> openai:result().
content(Client, ID, Options) ->
    existing(
        Client,
        ID,
        #{
            method => get,
            response_mode => binary,
            suffix => <<"/content">>,
            headers => [{<<"Accept">>, <<"application/binary">>}]
        },
        Options
    ).

-doc "Equivalent to `retrieve_content(Client, ID, #{})`.".
-spec retrieve_content(openai:client(), binary()) -> openai:result().
retrieve_content(Client, ID) ->
    retrieve_content(Client, ID, #{}).

-doc "Deprecated reference text contract: decoded UTF-8 binary, with ordinary Accept defaults.".
-spec retrieve_content(openai:client(), binary(), options()) -> openai:result().
retrieve_content(Client, ID, Options) ->
    existing(
        Client,
        ID,
        #{method => get, response_mode => text, suffix => <<"/content">>, headers => []},
        Options
    ).

%% Escape the file ID and combine the endpoint suffix and headers before dispatch.
-spec existing(openai:client(), binary(), existing_endpoint(), options()) -> openai:result().
existing(
    Client,
    ID,
    #{method := Method, response_mode := Mode, suffix := Suffix, headers := Headers},
    Options
) when is_binary(ID), byte_size(ID) > 0 ->
    case
        {
            openai_request:escape_path_segment(ID),
            openai_request:resource_options(#{}, Options, Mode)
        }
    of
        {{ok, Segment}, {ok, RequestOptions}} ->
            Public = maps:get(response_mode, RequestOptions),
            Effective =
                case {Mode, Public} of
                    {binary, binary} -> file_bytes;
                    {binary, {ModeTag, binary}} -> {ModeTag, file_bytes};
                    _ -> Public
                end,
            openai:request(
                Client,
                #{
                    method => Method,
                    path => <<"/files/", Segment/binary, Suffix/binary>>,
                    json => maps:get(json, RequestOptions),
                    headers => Headers ++ maps:get(headers, RequestOptions),
                    query => maps:get(query, RequestOptions)
                },
                (maps:without([json, headers, query], RequestOptions))#{
                    response_mode := Effective, security => #{bearer_auth => true}
                }
            );
        {{error, _} = Error, _} ->
            Error;
        {_, Error} ->
            Error
    end;
existing(_, _, #{method := _, response_mode := _, suffix := _, headers := _}, _) ->
    invalid().

%% Normalize atom and binary file fields into a single wire map.
-spec canonical(#{atom() | binary() => term()}) -> map().
canonical(Fields) ->
    maps:fold(
        fun(Key, Value, Acc) ->
            Name =
                case Key of
                    Atom when is_atom(Atom) -> atom_to_binary(Atom);
                    Bin when is_binary(Bin) -> Bin
                end,
            false = maps:is_key(Name, Acc),
            case Value of
                Absent when Absent =:= omit; Absent =:= undefined -> Acc;
                _ -> Acc#{Name => Value}
            end
        end,
        #{},
        Fields
    ).

-doc "Equivalent to `wait_for_processing(Client, ID, #{})`.".
-spec wait_for_processing(openai:client(), binary()) -> openai:result().
wait_for_processing(Client, ID) ->
    wait_for_processing(Client, ID, #{}).

-doc "Polling milliseconds, defaults interval5000/wait1800000; wait is checked after subsequent retrieves, not a hidden HTTP deadline.".
-spec wait_for_processing(openai:client(), binary(), poll_options()) -> openai:result().
wait_for_processing(Client, ID, Options) when is_binary(ID), byte_size(ID) > 0, is_map(Options) ->
    try
        true = lists:all(
            fun(Key) ->
                lists:member(Key, [poll_interval_ms, max_wait_ms])
            end,
            maps:keys(Options)
        ),
        Interval = maps:get(poll_interval_ms, Options, 5000),
        Max = maps:get(max_wait_ms, Options, 1800000),
        true = is_integer(Interval) andalso Interval >= 0,
        true = is_integer(Max) andalso Max >= 0,
        {ok, Coordinator, _, _} = openai_client:http_target(Client),
        CoordinatorMonitor = monitor(process, Coordinator),
        try
            Start = erlang:monotonic_time(millisecond),
            poll(Client, ID, retrieve(Client, ID), #{
                started_at_ms => Start,
                poll_interval_ms => Interval,
                max_wait_ms => Max,
                coordinator_monitor => CoordinatorMonitor
            })
        after
            demonitor(CoordinatorMonitor, [flush])
        end
    catch
        _:_ -> invalid()
    end;
wait_for_processing(_, _, _) ->
    invalid().

%% Propagate retrieval errors and repeat status reads within the original polling budget.
-spec poll(openai:client(), binary(), openai:result(), processing_wait()) -> openai:result().
poll(_, _, {error, _} = Error, #{
    started_at_ms := _, poll_interval_ms := _, max_wait_ms := _, coordinator_monitor := _
}) ->
    Error;
poll(Client, ID, {ok, Value}, #{
    started_at_ms := Start,
    poll_interval_ms := Interval,
    max_wait_ms := Max,
    coordinator_monitor := CoordinatorMonitor
}) ->
    case openai_response:to_map(Value) of
        #{<<"status">> := Status} ->
            case lists:member(Status, [<<"processed">>, <<"error">>, <<"deleted">>]) of
                true ->
                    {ok, Value};
                false ->
                    receive
                        {'DOWN', CoordinatorMonitor, process, _, _} ->
                            {error, #{kind => closed, message => <<"Client is closed">>}}
                    after Interval ->
                        Next = retrieve(Client, ID),
                        case Next of
                            {error, _} ->
                                Next;
                            _ ->
                                case erlang:monotonic_time(millisecond) - Start > Max of
                                    true ->
                                        {error, #{
                                            kind => timeout,
                                            phase => file_processing,
                                            message => <<"File processing wait expired">>
                                        }};
                                    false ->
                                        poll(Client, ID, Next, #{
                                            started_at_ms => Start,
                                            poll_interval_ms => Interval,
                                            max_wait_ms => Max,
                                            coordinator_monitor => CoordinatorMonitor
                                        })
                                end
                        end
                    end
            end;
        _ ->
            {error, #{kind => invalid_response, message => <<"Invalid file processing response">>}}
    end.

%% Reject malformed file parameters or options before dispatch.
-spec invalid() -> {error, #{kind := invalid_argument, message := <<_:272>>}}.
invalid() ->
    {error, #{kind => invalid_argument, message => <<"Invalid file parameters or options">>}}.
