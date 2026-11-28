%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0
-module(openai_videos).

-moduledoc "Pinned finite videos resources over the existing Client/Response/multipart pipeline.".

-export([
    create/2, create/3,
    retrieve/2, retrieve/3,
    list/2, list/3,
    delete/2, delete/3,
    create_character/2, create_character/3,
    download_content/2, download_content/3,
    edit/2, edit/3,
    extend/2, extend/3,
    get_character/2, get_character/3,
    remix/3, remix/4
]).

-export_type([params/0, options/0, result/0]).
-export_type([
    create_params/0,
    list_params/0,
    create_character_params/0,
    download_content_params/0,
    edit_params/0,
    extend_params/0,
    remix_params/0,
    create_poll_params/0
]).

-export([poll/2, poll/3, create_and_poll/2, create_and_poll/3]).

-export_type([poll_options/0]).
-export_type([download_options/0]).

-type download_options() :: #{
    variant => binary() | omit | undefined | null,
    response_mode => binary | {raw, binary} | {body, binary},
    extra_headers => openai_request:headers() | null | undefined,
    extra_query => openai_request:query() | null | undefined,
    extra_body => openai_request:json_value() | undefined,
    timeout => openai_timeout:request_timeout() | undefined,
    total_timeout_ms => openai:duration_ms() | undefined,
    max_retries => non_neg_integer(),
    follow_redirects => boolean(),
    body_limits => openai_body:limits()
}.
-type poll_options() :: #{poll_interval_ms => non_neg_integer()}.
-type object_value() ::
    openai_request:json_value() | #{atom() | binary() => object_value()} | [object_value()].
%% Finite named request contracts. All names also accept their binary spelling;
%% the builder rejects unknown names and atom/binary collisions before credentials.
%% omit/undefined omit a value; null is supplied JSON null, without server-policy
%% validation. Required groups below are checked independently of optional fields.
% create: required prompt.
% list: required none.
% create_character: required name, video.
% download_content: required none.
% edit: required prompt, video.
% extend: required prompt, seconds, video.
% remix: required prompt.
% create_and_poll: prompt; poll_interval_ms is optional milliseconds.
-type create_params() :: #{
    prompt => binary() | null | omit | undefined,
    input_reference =>
        openai_upload:part() | [openai_upload:part()] | object_value() | null | omit | undefined,
    model => binary() | null | omit | undefined,
    seconds => binary() | null | omit | undefined,
    size => binary() | null | omit | undefined,
    binary() => object_value() | openai_upload:part() | [openai_upload:part()] | omit | undefined
}.
-type list_params() :: #{
    'after' => binary() | null | omit | undefined,
    limit => integer() | null | omit | undefined,
    order => binary() | null | omit | undefined,
    binary() => object_value() | openai_upload:part() | [openai_upload:part()] | omit | undefined
}.
-type create_character_params() :: #{
    name => binary() | null | omit | undefined,
    video =>
        openai_upload:part() | [openai_upload:part()] | object_value() | null | omit | undefined,
    binary() => object_value() | openai_upload:part() | [openai_upload:part()] | omit | undefined
}.
-type download_content_params() :: #{
    variant => binary() | null | omit | undefined,
    binary() => object_value() | openai_upload:part() | [openai_upload:part()] | omit | undefined
}.
-type edit_params() :: #{
    prompt => binary() | null | omit | undefined,
    video =>
        openai_upload:part() | [openai_upload:part()] | object_value() | null | omit | undefined,
    binary() => object_value() | openai_upload:part() | [openai_upload:part()] | omit | undefined
}.
-type extend_params() :: #{
    prompt => binary() | null | omit | undefined,
    seconds => binary() | null | omit | undefined,
    video =>
        openai_upload:part() | [openai_upload:part()] | object_value() | null | omit | undefined,
    binary() => object_value() | openai_upload:part() | [openai_upload:part()] | omit | undefined
}.
-type remix_params() :: #{
    prompt => binary() | null | omit | undefined,
    binary() => object_value() | openai_upload:part() | [openai_upload:part()] | omit | undefined
}.
-type create_poll_params() :: #{
    prompt => binary(),
    input_reference => openai_upload:part(),
    model => binary() | omit | undefined,
    seconds => binary() | omit | undefined,
    size => binary() | omit | undefined,
    poll_interval_ms => non_neg_integer(),
    binary() => object_value() | openai_upload:part() | omit | undefined
}.
-type params() ::
    create_params()
    | list_params()
    | create_character_params()
    | download_content_params()
    | edit_params()
    | extend_params()
    | remix_params()
    | create_poll_params().
-type options() :: openai_request:resource_options().
-type result() :: openai:result() | openai_page:result().

-spec create(openai:client(), create_params()) -> result().
create(C, P) ->
    create(C, P, #{}).

-doc "Pinned videos.create; POST /videos. Named fields: prompt, input_reference, model, seconds, size.".
-spec create(openai:client(), create_params(), options()) -> result().
create(C, P, O) ->
    openai:request_resource(
        C,
        #{
            method => post,
            path => <<"/videos">>,
            resource_id => undefined,
            allowed_params => [prompt, input_reference, model, seconds, size],
            required_param_sets => [[prompt]],
            response_kind => video,
            file_fields => [input_reference],
            encoding => multipart,
            body_policy => always
        },
        P,
        O
    ).

-spec retrieve(openai:client(), binary()) -> result().
retrieve(C, ID) ->
    retrieve(C, ID, #{}).

-doc "Pinned videos.retrieve; GET /videos/{video_id}. Named fields: .".
-spec retrieve(openai:client(), binary(), options()) -> result().
retrieve(C, ID, O) ->
    openai:request_resource(
        C,
        #{
            method => get,
            path => {<<"/videos/">>, <<"">>},
            resource_id => ID,
            allowed_params => [],
            required_param_sets => [[]],
            response_kind => video,
            file_fields => [],
            encoding => json,
            body_policy => extras_only
        },
        #{},
        O
    ).

-spec list(openai:client(), list_params()) -> result().
list(C, P) ->
    list(C, P, #{}).

-doc "Pinned videos.list; GET /videos. Named fields: after, limit, order.".
-spec list(openai:client(), list_params(), options()) -> result().
list(C, P, O) ->
    openai_page:resource_request(
        C,
        #{
            path => <<"/videos">>,
            item_mode => video,
            allowed_query_params => ['after', limit, order]
        },
        P,
        O
    ).

-spec delete(openai:client(), binary()) -> result().
delete(C, ID) ->
    delete(C, ID, #{}).

-doc "Pinned videos.delete; DELETE /videos/{video_id}. Named fields: .".
-spec delete(openai:client(), binary(), options()) -> result().
delete(C, ID, O) ->
    openai:request_resource(
        C,
        #{
            method => delete,
            path => {<<"/videos/">>, <<"">>},
            resource_id => ID,
            allowed_params => [],
            required_param_sets => [[]],
            response_kind => video_delete_response,
            file_fields => [],
            encoding => json,
            body_policy => extras_only
        },
        #{},
        O
    ).

-spec create_character(openai:client(), create_character_params()) -> result().
create_character(C, P) ->
    create_character(C, P, #{}).

-doc "Pinned videos.create_character; POST /videos/characters. Named fields: name, video.".
-spec create_character(openai:client(), create_character_params(), options()) -> result().
create_character(C, P, O) ->
    openai:request_resource(
        C,
        #{
            method => post,
            path => <<"/videos/characters">>,
            resource_id => undefined,
            allowed_params => [name, video],
            required_param_sets => [[name, video]],
            response_kind => video_create_character_response,
            file_fields => [video],
            encoding => multipart,
            body_policy => always
        },
        P,
        O
    ).

-spec download_content(openai:client(), binary()) -> result().
download_content(C, ID) ->
    download_content(C, ID, #{}).

-doc "Pinned videos.download_content; GET /videos/{video_id}/content. Named fields: variant.".
-spec download_content(openai:client(), binary(), download_options()) -> result().
download_content(C, ID, O) when is_map(O) ->
    openai:request_resource(
        C,
        #{
            method => get,
            path => {<<"/videos/">>, <<"/content">>},
            resource_id => ID,
            allowed_params => [variant],
            required_param_sets => [[]],
            response_kind => file_bytes,
            file_fields => [],
            encoding => json,
            body_policy => extras_only
        },
        maps:with([variant, <<"variant">>], O),
        maps:without([variant, <<"variant">>], O)
    );
download_content(_, _, _) ->
    failure(invalid_argument).

-spec edit(openai:client(), edit_params()) -> result().
edit(C, P) ->
    edit(C, P, #{}).

-doc "Pinned videos.edit; POST /videos/edits. Named fields: prompt, video.".
-spec edit(openai:client(), edit_params(), options()) -> result().
edit(C, P, O) ->
    openai:request_resource(
        C,
        #{
            method => post,
            path => <<"/videos/edits">>,
            resource_id => undefined,
            allowed_params => [prompt, video],
            required_param_sets => [[prompt, video]],
            response_kind => video,
            file_fields => [video],
            encoding => multipart,
            body_policy => always
        },
        P,
        O
    ).

-spec extend(openai:client(), extend_params()) -> result().
extend(C, P) ->
    extend(C, P, #{}).

-doc "Pinned videos.extend; POST /videos/extensions. Named fields: prompt, seconds, video.".
-spec extend(openai:client(), extend_params(), options()) -> result().
extend(C, P, O) ->
    openai:request_resource(
        C,
        #{
            method => post,
            path => <<"/videos/extensions">>,
            resource_id => undefined,
            allowed_params => [prompt, seconds, video],
            required_param_sets => [[prompt, seconds, video]],
            response_kind => video,
            file_fields => [video],
            encoding => multipart,
            body_policy => always
        },
        P,
        O
    ).

-spec get_character(openai:client(), binary()) -> result().
get_character(C, ID) ->
    get_character(C, ID, #{}).

-doc "Pinned videos.get_character; GET /videos/characters/{character_id}. Named fields: .".
-spec get_character(openai:client(), binary(), options()) -> result().
get_character(C, ID, O) ->
    openai:request_resource(
        C,
        #{
            method => get,
            path => {<<"/videos/characters/">>, <<"">>},
            resource_id => ID,
            allowed_params => [],
            required_param_sets => [[]],
            response_kind => video_get_character_response,
            file_fields => [],
            encoding => json,
            body_policy => extras_only
        },
        #{},
        O
    ).

-spec remix(openai:client(), binary(), remix_params()) -> result().
remix(C, ID, P) ->
    remix(C, ID, P, #{}).

-doc "Pinned videos.remix; POST /videos/{video_id}/remix. Named fields: prompt.".
-spec remix(openai:client(), binary(), remix_params(), options()) -> result().
remix(C, ID, P, O) ->
    openai:request_resource(
        C,
        #{
            method => post,
            path => {<<"/videos/">>, <<"/remix">>},
            resource_id => ID,
            allowed_params => [prompt],
            required_param_sets => [[prompt]],
            response_kind => video,
            file_fields => [],
            encoding => json,
            body_policy => always
        },
        P,
        O
    ).

-doc "Create then poll. Creation request overrides are not inherited by subsequent polling requests.".
-spec create_and_poll(openai:client(), create_poll_params()) -> result().
create_and_poll(C, P) ->
    create_and_poll(C, P, #{}).

-spec create_and_poll(openai:client(), create_poll_params(), options()) -> result().
create_and_poll(C, P, O) ->
    try
        false = maps:is_key(response_mode, O),
        {ok, N} = openai_request:resource_params(P, [
            prompt, input_reference, model, seconds, size, poll_interval_ms
        ]),
        case create(C, maps:remove(<<"poll_interval_ms">>, N), O) of
            {ok, R} ->
                Parsed =
                    case openai_response:is_raw(R) of
                        true ->
                            {ok, V0} = openai_response:parse(R),
                            V0;
                        false ->
                            R
                    end,
                #{<<"id">> := ID} = openai_response:to_map(Parsed),
                Interval =
                    case maps:find(<<"poll_interval_ms">>, N) of
                        {ok, V} -> #{poll_interval_ms => V};
                        error -> #{}
                    end,
                poll(C, ID, Interval);
            Error ->
                Error
        end
    catch
        _:_ -> failure(invalid_argument)
    end.

-doc "Immediate retrieve, then cancellable waits for queued/in_progress; no implicit total workflow deadline.".
-spec poll(openai:client(), binary()) -> result().
poll(C, ID) ->
    poll(C, ID, #{}).

-spec poll(openai:client(), binary(), poll_options()) -> result().
poll(C, ID, O) when is_map(O) ->
    try
        true = maps:keys(O) -- [poll_interval_ms] =:= [],
        I = maps:get(poll_interval_ms, O, undefined),
        true = I =:= undefined orelse (is_integer(I) andalso I >= 0),
        {ok, Coordinator, _, _} = openai_client:http_target(C),
        M = monitor(process, Coordinator),
        try
            poll_loop(C, ID, #{supplied_interval_ms => I, effective_delay_ms => I}, M)
        after
            demonitor(M, [flush])
        end
    catch
        _:_ -> failure(invalid_argument)
    end;
poll(_, _, _) ->
    failure(invalid_argument).

poll_loop(C, ID, #{supplied_interval_ms := I, effective_delay_ms := Effective} = Timing, M) ->
    H = [{<<"X-Stainless-Poll-Helper">>, <<"true">>}],
    Headers =
        case I of
            undefined -> H;
            _ -> H ++ [{<<"X-Stainless-Custom-Poll-Interval">>, integer_to_binary(I)}]
        end,
    case retrieve(C, ID, #{response_mode => {raw, video}, extra_headers => Headers}) of
        {ok, Raw} ->
            {ok, R} = openai_response:parse(Raw),
            case openai_response:to_map(R) of
                #{<<"status">> := Status} when
                    Status =:= <<"queued">>; Status =:= <<"in_progress">>
                ->
                    Delay =
                        case Effective of
                            undefined -> poll_header(openai_response:metadata(Raw));
                            _ -> Effective
                        end,
                    receive
                        {'DOWN', M, process, _, _} -> failure(closed)
                    after Delay -> poll_loop(C, ID, Timing#{effective_delay_ms := Delay}, M)
                    end;
                _ ->
                    {ok, R}
            end;
        Error ->
            Error
    end.

poll_header(#{headers := Headers}) ->
    case [V || {K, V} <- Headers, string:lowercase(K) =:= <<"openai-poll-after-ms">>] of
        [V | _] -> binary_to_integer(V);
        [] -> 1000
    end.

failure(K) ->
    {error, #{kind => K, message => <<"Invalid media resource request">>}}.
