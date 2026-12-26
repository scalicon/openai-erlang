%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_hooks).

-moduledoc false.

-export([valid/1, callbacks/2, snapshot/3, start/2]).

-export_type([options/0, snapshot/0]).

-doc "Observers invoked for request and response metadata.".
-type options() :: #{
    request => [fun((snapshot()) -> term())], response => [fun((snapshot()) -> term())]
}.
-doc "Redacted request or response information passed to an observational hook.".
-type snapshot() :: #{
    event := request | response,
    method := binary(),
    url := binary(),
    headers := [{binary(), redacted}],
    retry_count := non_neg_integer(),
    redirect_count := non_neg_integer(),
    status => 200..599,
    request_id => binary()
}.

-doc "Validate callback lists and arities before registering observers.".
-spec valid(term()) -> boolean().
valid(Hooks) when is_map(Hooks) ->
    lists:all(
        fun({Key, Values}) ->
            lists:member(Key, [request, response]) andalso is_list(Values) andalso
                lists:all(
                    fun(Callback) ->
                        is_function(Callback, 1)
                    end,
                    Values
                )
        end,
        maps:to_list(Hooks)
    );
valid(_) ->
    false.

-doc "Select the ordered observers for one transport phase.".
-spec callbacks(request | response, openai_client:config()) -> [fun((snapshot()) -> term())].
callbacks(_, #{auth_io := _}) ->
    [];
callbacks(Event, Config) ->
    maps:get(Event, maps:get(event_hooks, Config, #{}), []).

-doc "Build an immutable event without credentials, cookies or body consumption.".
-spec snapshot(request | response, map(), map()) -> snapshot().
snapshot(Event, Wire, Details) ->
    URI = uri_string:parse(maps:get(url, Wire)),
    URL = uri_string:recompose(maps:without([query, fragment, userinfo], URI)),
    Headers =
        case Event of
            request -> maps:get(headers, Wire);
            response -> maps:get(headers, Details)
        end,
    Base = #{
        event => Event,
        method => maps:get(method, Wire),
        url => URL,
        headers => [{Name, redacted} || {Name, _} <- Headers],
        retry_count => maps:get(retries_taken, Details),
        redirect_count => maps:get(redirects, Details)
    },
    case Event of
        request ->
            Base;
        response ->
            WithStatus = Base#{status => maps:get(status, Details)},
            case proplists:get_value(<<"x-request-id">>, Headers) of
                undefined -> WithStatus;
                ID -> WithStatus#{request_id => ID}
            end
    end.

-doc "Run observers in order in a monitored worker, ignoring their return values.".
-spec start([fun((snapshot()) -> term())], snapshot()) -> {pid(), reference(), reference()}.
start(Callbacks, Snapshot) ->
    %% Reuse the existing cancellable callback worker and its DOWN confirmation.
    %% Return values cannot alter wire/auth; failures remain opaque.
    openai_credentials:start(fun() ->
        lists:foreach(
            fun(Callback) ->
                _ = Callback(Snapshot),
                ok
            end,
            Callbacks
        ),
        <<"observed">>
    end).
