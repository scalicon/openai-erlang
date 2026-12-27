%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_client).

-moduledoc "Internal client configuration, connection leases and lifecycle coordination.".

-behaviour(gen_server).

-export([new/1, with_options/2, close/1, is_closed/1, config/1, start_link/2]).
-export([provider_adapter/2, with_provider_options/2]).
-export([webhook_secret/1]).
-export([acquire/4, release/1, cancel/2]).
-export([http_target/1, http_cancel/3, http_await_cleanup/3]).
-export([rate_limit_retry_budget/3]).
-export([with_retry_check/2, retry_check/1]).
-export([new_auth/0, new_auth/1, auth_close/1, auth_token/3, auth_invalidate/3, auth_transport/4]).
-export([
    init/1,
    handle_call/3,
    handle_cast/2,
    handle_info/2,
    handle_continue/2,
    terminate/2,
    format_status/1
]).

-export_type([client/0, options/0, config/0, error/0, lease/0, trust/0, proxy/0, transport/0]).

%% Constructor defaults; configured capacities do not preallocate resources.
-define(DEFAULT_CAPACITY, 8).

%% Pinned Python copy(api_key="") transition out of subject workload auth only.
%% Never used for auth I/O, workload requests or missing-credential validation.
-define(WORKLOAD_TRANSITION_KEY, <<"workload-identity-auth">>).

%% Per-attempt admission is distinct from request registration. Required layers
%% remain separate; grouping does not alter reuse isolation or capacity policy.
%% Standalone and HTTP auth waits share existing views/jobs. No callback is run
%% by this grouping; total_deadline is absolute monotonic ms or infinity.
%% The close caller owns this monitor. wait_budget_ms is the existing finite
%% cleanup wait, not a successful-cleanup promise or an HTTP deadline.
-type close_wait() :: #{
    client_pid := pid(),
    monitor := reference(),
    context_ref := reference(),
    wait_budget_ms := 1000 | 2000
}.

-type token_wait() :: #{
    view := reference(),
    total_deadline := openai_timeout:deadline(),
    request_ref := reference() | undefined
}.

-type connection_admission() :: #{
    attempt_ref := reference(),
    config := config(),
    timeouts := pos_integer() | openai_timeout:phases(),
    transport := trust(),
    pool_budget_ms => openai:duration_ms(),
    total_deadline => openai_timeout:deadline()
}.

-type connection_identity() :: #{
    attempt_ref := reference(),
    lease_ref := reference(),
    worker_pid := pid(),
    gun_pid := pid()
}.

%% Absolute monotonic total deadline; capacity is computed at registration, not
%% a pool timeout. The coordinator owns links/monitors until confirmed cleanup.
-type request_admission() :: #{
    owner_pid => pid(),
    tool_scopes => [reference()],
    config := config(),
    request_ref := reference(),
    total_deadline := openai_timeout:deadline(),
    pool_budget_ms => openai:duration_ms(),
    capacity_available => boolean()
}.

-type api_key() ::
    binary()
    | fun(() -> binary()).

-type organization() :: binary() | null | omit.

-type project() :: binary() | null | omit.

%% Named HTTP regions: global, us, eu, ae, au, in, jp (UTF-8 binaries).
-type data_residency() :: binary().

-doc "Explicit proxy configuration or null for a direct connection.".
-type proxy() ::
    null
    | binary()
    | #{
        url := binary(),
        auth => {binary(), binary()},
        headers => openai_request:headers(),
        tls => openai_tls:settings()
    }.

-doc "Resolved TLS, routing and HTTP protocol settings for the shared context.".
-type transport() :: #{
    proxy_routes => [openai_proxy_routes:route()],
    http_client => openai_adapter_worker:definition() | null,
    metadata_peer => inet:ip_address(),
    metadata_secure => boolean(),
    metadata_origin => {binary(), inet:port_number()},
    ws => true,
    tls := [ssl:tls_client_option()],
    protocols => [http | http2],
    proxy :=
        null
        | #{
            url := binary(), headers := [{binary(), binary()}], tls := [ssl:tls_client_option()]
        }
}.

-doc "Client settings before provider and environment defaults are resolved.".
-type options() :: #{
    workload_identity => openai_auth:identity() | openai_auth:auth() | null | undefined,
    provider => openai_providers:provider() | null | undefined,
    timeout => openai_timeout:request_timeout() | undefined,
    max_retries => non_neg_integer() | undefined,
    total_timeout_ms => openai_timeout:duration() | undefined,
    follow_redirects => boolean() | undefined,
    max_redirects => non_neg_integer() | undefined,
    tls => openai_tls:settings() | undefined,
    trust_env => boolean() | undefined,
    protocols => [http | http2] | undefined,
    event_hooks => openai_hooks:options() | undefined,
    on_retry => fun((map()) -> term()) | null | undefined,
    on_call_finished => fun((map()) -> term()) | null | undefined,
    proxy => proxy() | undefined,
    http_client => openai_adapter_worker:definition() | null | undefined,
    proxy_resolver => fun((map()) -> {ok, [map()]} | {error, term()}) | null | undefined,
    transport_limits => openai_limits:options() | undefined,
    data_residency => data_residency() | null | undefined,
    organization => organization() | undefined,
    project => project() | undefined,
    api_key => api_key() | null | undefined,
    admin_api_key => binary() | null | undefined,
    webhook_secret => binary() | null | undefined,
    websocket_base_url => binary() | null | undefined,
    base_url => binary() | null | undefined,
    default_headers => openai_request:headers() | null | undefined,
    set_default_headers => openai_request:headers() | null | undefined,
    default_query => openai_request:query_defaults() | null | undefined,
    set_default_query => openai_request:query_defaults() | null | undefined
}.

-type normalized_options() :: #{
    auth_signing => map() | null,
    routing => #{default := boolean(), residency := data_residency() | null},
    ambient_authorizations => [binary()],
    provider_runtime => openai_providers:definition(),
    workload_identity => openai_auth:identity() | openai_auth:auth() | null,
    auth_source => map(),
    provider => openai_providers:provider() | null,
    auth_view => reference(),
    timeout => openai_timeout:request_timeout(),
    max_retries => non_neg_integer(),
    total_timeout_ms => openai_timeout:duration(),
    follow_redirects => boolean(),
    max_redirects => non_neg_integer(),
    tls => openai_tls:settings(),
    trust_env => boolean(),
    protocols => [http | http2],
    event_hooks => openai_hooks:options(),
    on_retry => fun((map()) -> term()) | null,
    on_call_finished => fun((map()) -> term()) | null,
    http_client => openai_adapter_worker:definition() | null,
    proxy => proxy(),
    proxy_resolver => fun((map()) -> {ok, [map()]} | {error, term()}) | null,
    transport_limits => openai_limits:settings(),
    pool_remaining_ms => openai:duration_ms(),
    transport => transport(),
    data_residency => data_residency() | null,
    organization => organization(),
    project => project(),
    api_key => api_key() | null,
    admin_api_key => binary() | null,
    webhook_secret => binary() | null,
    websocket_base_url => binary() | null,
    base_url => binary() | null,
    default_headers => openai_request:headers(),
    set_default_headers => openai_request:headers(),
    default_query => openai_request:query_defaults(),
    set_default_query => openai_request:query_defaults()
}.

-doc "Effective request settings after applying client overrides.".
-type config() :: #{
    auth_owner => undefined | pid(),
    auth_signing => map() | null,
    routing => #{default := boolean(), residency := data_residency() | null},
    ambient_authorizations => [binary()],
    provider_runtime => openai_providers:definition(),
    workload_identity => openai_auth:identity() | openai_auth:auth() | null,
    auth_source => map(),
    auth_io => reference(),
    auth_job => pid(),
    provider => openai_providers:provider() | null,
    auth_view => reference(),
    timeout => openai_timeout:request_timeout(),
    max_retries => non_neg_integer(),
    total_timeout_ms => openai_timeout:duration(),
    follow_redirects => boolean(),
    max_redirects => non_neg_integer(),
    tls => openai_tls:settings(),
    trust_env => boolean(),
    protocols => [http | http2],
    event_hooks => openai_hooks:options(),
    on_retry => fun((map()) -> term()) | null,
    on_call_finished => fun((map()) -> term()) | null,
    http_client => openai_adapter_worker:definition() | null,
    proxy => proxy(),
    proxy_resolver => fun((map()) -> {ok, [map()]} | {error, term()}) | null,
    transport_limits => openai_limits:settings(),
    pool_remaining_ms => openai:duration_ms(),
    transport => transport(),
    organization => organization(),
    project => project(),
    api_key := api_key() | null,
    admin_api_key := binary() | null,
    webhook_secret := binary() | null,
    websocket_base_url => binary() | null,
    base_url := binary(),
    default_headers => openai_request:headers(),
    default_query => openai_request:query_defaults()
}.

-type overrides() :: #{
    rate_limit_budget => {integer(), non_neg_integer() | undefined},
    auth_signing => map() | null,
    routing => #{default := boolean(), residency := data_residency() | null},
    ambient_authorizations => [binary()],
    provider_runtime => openai_providers:definition(),
    workload_identity => openai_auth:identity() | openai_auth:auth() | null,
    auth_source => map(),
    auth_io => reference(),
    auth_job => pid(),
    provider => openai_providers:provider() | null,
    auth_view => reference(),
    timeout => openai_timeout:request_timeout(),
    max_retries => non_neg_integer(),
    total_timeout_ms => openai_timeout:duration(),
    follow_redirects => boolean(),
    max_redirects => non_neg_integer(),
    tls => openai_tls:settings(),
    trust_env => boolean(),
    protocols => [http | http2],
    event_hooks => openai_hooks:options(),
    on_retry => fun((map()) -> term()) | null,
    on_call_finished => fun((map()) -> term()) | null,
    http_client => openai_adapter_worker:definition() | null,
    proxy => proxy(),
    proxy_resolver => fun((map()) -> {ok, [map()]} | {error, term()}) | null,
    transport_limits => openai_limits:settings(),
    pool_remaining_ms => openai:duration_ms(),
    transport => transport(),
    organization => organization(),
    project => project(),
    api_key => api_key() | null,
    admin_api_key => binary() | null,
    webhook_secret => binary() | null,
    websocket_base_url => binary() | null,
    base_url => binary(),
    default_headers => openai_request:headers(),
    default_query => openai_request:query_defaults()
}.

-doc "Immutable client view. Copies share a context and closing any view closes that context.".
-opaque client() :: #{
    retry_check => fun(() -> boolean()),
    coordinator := pid(),
    context := reference(),
    overrides := overrides(),
    provider_adapter => openai_azure | openai_bedrock
}.

-doc "Admission to a transport resource until confirmed release.".
-type lease() :: #{
    coordinator := pid(),
    context := reference(),
    attempt := reference(),
    lease := reference(),
    worker := pid(),
    connection := pid(),
    route => #{tunnel => gun:stream_ref(), protocol => http | http2, adapter => boolean()}
}.

-doc "Trust policy used when selecting a reusable connection.".
-type trust() :: system | [binary()] | transport().

-type reuse_key() :: {binary(), binary(), inet:port_number(), trust()}.

-type entry() :: #{
    worker := pid() | undefined,
    worker_monitor := reference(),
    gun := pid() | undefined,
    gun_monitor := reference() | undefined,
    holder := pid() | undefined,
    holder_monitor := reference() | undefined,
    lease := reference(),
    phase := connecting | ready | idle | stopping,
    idle_tag => reference(),
    idle_deadline => openai_timeout:deadline(),
    timer := reference() | undefined,
    key := reuse_key(),
    route => #{tunnel => gun:stream_ref(), protocol => http | http2, adapter => boolean()},
    from := gen_server:from() | undefined,
    waiters := [gen_server:from()],
    multiplex => #{reference() => map()},
    peer_stream_limit => non_neg_integer() | infinity,
    adapter_confirmed => boolean()
}.

-type driver() :: #{
    owner_pid => pid(),
    tool_scopes => [reference()],
    auth_io => reference(),
    auth_view => reference(),
    pid := pid(),
    monitor := reference(),
    down := boolean(),
    reported := boolean(),
    streaming => boolean(),
    waiters := [gen_server:from()]
}.

%% State has no derived handles/credentials. Closed means the process is gone.
-type state() :: #{
    auth := openai_auth_cache:cache(),
    auth_owner_monitor := undefined | reference(),
    adapter_close => {pid(), reference(), reference()},
    adapter_closed => boolean(),
    adapter_close_result => ok | failed,
    context := reference(),
    config := config(),
    pool_waiters := [map()],
    tool_handles := openai_tool_lifecycle:records(),
    cookies := openai_cookies:jar(),
    pool_draining => boolean(),
    status := running | closing,
    connections := #{reference() => entry()},
    requests := #{reference() => driver()}
}.

-type operation() ::
    new | with_options | close | is_closed | config | acquire | release | cancel | request.

-type error_kind() ::
    invalid_argument
    | unsupported_option
    | missing_credentials
    | credential_provider_failed
    | subject_token_provider_failed
    | oauth_error
    | invalid_webhook_signature
    | not_owner
    | busy
    | tool_error
    | hook_failed
    | application_not_started
    | client_start_failed
    | closed
    | timeout
    | internal_error
    | pool_queue_full
    | capacity_exceeded
    | connection_error
    | cancelled
    | unknown_request
    | duplicate_request_ref
    | response_not_read
    | stream_consumed
    | concurrent_read
    | file_error
    | body_too_large
    | invalid_response
    | length_finish_reason
    | content_filter_finish_reason
    | validator_failed
    | artifact_not_found
    | ambiguous_artifact
    | session_not_idle
    | collection_started_late
    | observation_failed
    | incomplete
    | failed
    | requires_action
    | stream_limit_exceeded
    | cleanup_timeout
    | too_many_redirects
    | invalid_redirect
    | openai_error:api_kind().

-type fault_tag() ::
    badarg
    | badmatch
    | badarith
    | case_clause
    | function_clause
    | undef
    | bad_return_value
    | killed
    | unexpected_exit
    | connection_closed
    | connection_refused
    | dns_error
    | tls_error.

-type diagnostic() :: #{tag := fault_tag(), stack := [mfa()]}.

-doc "Failure details returned by client and request operations.".
-type error() :: #{
    kind := error_kind(),
    message := binary(),
    operation => operation(),
    phase =>
        startup
        | acceptance
        | termination
        | connect
        | read
        | write
        | pool
        | total
        | file_processing,
    close_state => unconfirmed | closing,
    status => 200..599,
    request_id => binary(),
    attempted_ids => [binary()],
    completed_ids => [binary()],
    unknown_ids => [binary()],
    partial_results => [openai_response:response()],
    attempted_call_ids => [binary()],
    completed_call_ids => [binary()],
    unknown_call_ids => [binary()],
    partial_responses => [openai_response:response()],
    partial_browser_state => map() | null,
    partial_browser_result => openai_request:json_value(),
    returned_outputs => [#{binary() => openai_request:json_value()}],
    headers => [{binary(), binary()}],
    body => openai_request:json_value(),
    raw_body => binary(),
    completion => openai_response:response(),
    upload_summary => openai_vector_store_helpers:upload_summary() | openai_agent_files:summary(),
    prepared => openai_agent_files:prepared(),
    uploaded_file_id => binary(),
    partial_result => openai_agent_stream:partial_result(),
    original_result => ok | {error, error()},
    oauth_error => openai_request:json_value(),
    ws_close => #{code => integer(), reason => binary()},
    %% Explicit application recovery data, omitted by transport diagnostics.
    unsent_frames => [openai_ws:message()],
    unknown_frames => [openai_ws:message()],
    event => map(),
    cleanup_error => error(),
    type => openai_request:json_value(),
    %% HTTP code retains its JSON type; it is data, not a diagnostic string.
    code => openai_request:json_value(),
    param => openai_request:json_value(),
    cause => diagnostic()
}.

-type failure() :: {error, error()}.

%% Local coordinator failures do not contain HTTP response/payload fields.
%% These are narrower than failure(), which also serves resource requests.
-type call_failure() ::
    {error, #{
        kind := application_not_started | closed | timeout | client_start_failed | internal_error,
        message := binary(),
        operation => operation(),
        phase => startup,
        cause => diagnostic()
    }}.

%% Awaiting DOWN can only fail locally or expire during termination; it cannot
%% produce a startup/HTTP failure. The close caller retains monitor ownership.
-type close_wait_failure() ::
    {error, #{
        kind := closed | timeout | internal_error,
        message := binary(),
        operation => close,
        phase => termination,
        close_state => unconfirmed | closing,
        cause => diagnostic()
    }}.

-type request() ::
    {auth_get, reference(), reference(), map(), openai_timeout:deadline(), reference() | undefined}
    | {auth_invalidate, reference(), reference(), binary() | null}
    | {check, reference()}
    | {is_closed, reference()}
    | {config, reference(), overrides()}
    | {close, reference()}
    | {acquire, reference(), overrides(), reference(), pos_integer(), trust()}
    | {release, reference(), reference(), reference()}
    | {cancel, reference(), reference()}
    | {connection_started, reference(), reference(), pid(), pid()}
    | {http_register, reference(), overrides(), reference(), openai_timeout:deadline(),
        openai:duration_ms()}
    | {http_register, reference(), overrides(), reference(), openai_timeout:deadline(),
        openai:duration_ms(), pid()}
    | {tool_lifecycle, reference(), term()}
    | {cookies, reference(), entries | clear | {headers | store, binary(), [{binary(), binary()}]}}
    | {http_register, reference(), overrides(), reference(), openai_timeout:deadline()}
    | {http_cancel, reference(), reference()}
    | {http_detach_cache, reference()}
    | {checkout, reference(), binary(), reference(), openai_timeout:phases(), trust()}
    | {checkin, reference(), reference(), reference()}.

-type reply() ::
    ok
    | boolean()
    | closing
    | config()
    | {ok, lease()}
    | {ok, config()}
    | {ok, binary() | openai_sigv4:credentials()}
    | failure().

-type closed_reason() :: {shutdown, {client_closed, reference()}}.

-doc "Validate options and synchronously start a temporary context under the running application.".
-spec new(options()) -> {ok, client()} | failure().
new(#{set_default_headers := _}) ->
    failure(unsupported_option, <<"set_default_headers is only supported by with_options">>);
new(#{set_default_query := _}) ->
    failure(unsupported_option, <<"set_default_query is only supported by with_options">>);
new(Options) ->
    case options(Options) of
        {ok, Normalized} ->
            case webhook_option(#{}, Normalized) of
                {ok, WithSecret} -> new_config(credentials(WithSecret));
                Error -> Error
            end;
        Error ->
            Error
    end.

-doc "Derive immutable overrides without registering them in the coordinator.".
-spec with_options(client(), openai:copy_options()) -> {ok, client()} | failure().
with_options(#{provider_adapter := Adapter} = Client, Options) when
    Adapter =:= openai_azure; Adapter =:= openai_bedrock
->
    Adapter:copy(Client, Options);
with_options(Client, Options) ->
    with_provider_options(Client, Options).

%% Internal adapter delegation bypasses dispatch only after facade validation.
-doc "Attach the provider adapter to a derived client handle.".
-spec provider_adapter(client(), openai_azure | openai_bedrock) -> client().
provider_adapter(Client, Adapter) ->
    Client#{provider_adapter => Adapter}.

-doc "Apply provider overrides without allowing changes to shared transport limits.".
-spec with_provider_options(client(), options()) -> {ok, client()} | failure().
with_provider_options(_, #{transport_limits := Limits}) when Limits =/= undefined ->
    failure(invalid_argument, <<"transport_limits belongs to new shared contexts only">>);
with_provider_options(Client, Options) ->
    case options(Options) of
        {ok, Normalized} ->
            derive(
                Client,
                Normalized,
                maps:get(data_residency, Options, null) =/= null andalso
                    maps:get(data_residency, Options, undefined) =/= undefined
            );
        Error ->
            Error
    end.

-doc "Internal effective configuration accessor; its result contains plaintext credentials.".
-spec config(client()) -> {ok, config()} | failure().
config(#{context := Context, overrides := Overrides} = Client) ->
    case call(Client, {config, Context, Overrides}, config) of
        #{api_key := _, base_url := _} = Config -> {ok, Config};
        Error -> Error
    end;
config(_) ->
    invalid_handle().

-doc "Internal immutable secret snapshot for local verification, including after HTTP close.".
-spec webhook_secret(client()) -> {ok, binary() | null} | failure().
webhook_secret(#{coordinator := Pid, context := Context, overrides := #{webhook_secret := Secret}}) when
    is_pid(Pid), is_reference(Context), (is_binary(Secret) orelse Secret =:= null)
->
    {ok, Secret};
webhook_secret(_) ->
    invalid_handle().

-doc "Internal exclusive connection acquisition; Attempt is a fresh caller-created reference.".
-spec acquire(client(), reference(), pos_integer(), trust()) -> {ok, lease()} | failure().
acquire(#{context := Context, overrides := Overrides} = Client, Attempt, Timeout, Trust) when
    is_reference(Attempt), is_integer(Timeout), Timeout > 0, Timeout =< 16#ffffffff
->
    transport_call(Client, {acquire, Context, Overrides, Attempt, Timeout, Trust}, acquire);
acquire(_, _, _, _) ->
    invalid_handle().

-doc "Internal release; ok confirms worker and connection termination. Idempotent.".
-spec release(lease()) -> ok | failure().
release(#{coordinator := Pid, context := Context, attempt := Attempt, lease := Lease}) ->
    transport_call(
        #{coordinator => Pid, context => Context, overrides => #{}},
        {release, Context, Attempt, Lease},
        release
    );
release(_) ->
    invalid_handle().

-doc "Internal cancellation of an attempt; capacity remains occupied until cleanup completes.".
-spec cancel(client(), reference()) -> ok | failure().
cancel(#{context := Context} = Client, Attempt) when is_reference(Attempt) ->
    transport_call(Client, {cancel, Context, Attempt}, cancel);
cancel(_, _) ->
    invalid_handle().

-doc "Derive a client with a shared deadline and bounded retention of rate-limit errors.".
-spec rate_limit_retry_budget(client(), non_neg_integer(), map()) -> {ok, client()} | failure().
rate_limit_retry_budget(#{overrides := Parent} = Client, Milliseconds, Options) when
    is_integer(Milliseconds), Milliseconds >= 0, is_map(Options)
->
    Bytes = maps:get(max_saved_error_bytes, Options, undefined),
    case
        maps:keys(Options) -- [max_saved_error_bytes] =:= [] andalso
            (Bytes =:= undefined orelse (is_integer(Bytes) andalso Bytes >= 0))
    of
        true ->
            End = erlang:monotonic_time(millisecond) + Milliseconds,
            {Outer, Limit} = maps:get(rate_limit_budget, Parent, {End, undefined}),
            {ok, Client#{
                overrides := Parent#{rate_limit_budget => {min(End, Outer), min(Bytes, Limit)}}
            }};
        false ->
            failure(invalid_argument, <<"Invalid rate limit retry budget">>)
    end;
rate_limit_retry_budget(_, _, _) ->
    failure(invalid_argument, <<"Invalid rate limit retry budget">>).

%% Install the runner’s cooperative cancellation predicate on a client view.
-doc false.
-spec with_retry_check(client(), fun(() -> boolean())) -> client().
with_retry_check(Client, Callback) ->
    Client#{retry_check => Callback}.

%% Look up the optional cancellation check for retry boundaries.
-doc false.
-spec retry_check(client()) -> undefined | fun(() -> boolean()).
retry_check(Client) ->
    maps:get(retry_check, Client, undefined).

-doc "Internal control address; neither outbound nor inbound bodies pass through coordinator.".
-spec http_target(client()) -> {ok, pid(), reference(), overrides()} | failure().
http_target(#{coordinator := Pid, context := Context, overrides := Overrides}) when
    is_pid(Pid), node(Pid) =:= node(), is_reference(Context), is_map(Overrides)
->
    {ok, Pid, Context, Overrides};
http_target(_) ->
    invalid_handle().

-doc "Internal cancellation; unknown/completed references have no remembered history.".
-spec http_cancel(client(), reference(), pos_integer()) -> ok | failure().
http_cancel(#{coordinator := Pid, context := Context}, Ref, Wait) when is_pid(Pid) ->
    try
        gen_server:call(Pid, {http_cancel, Context, Ref}, Wait)
    catch
        exit:Reason -> call_error(cancel, Reason)
    end;
http_cancel(_, _, _) ->
    invalid_handle().

%% Internal async-resource barrier, called after the known driver's result/DOWN.
%% It reuses the request's existing waiters and lease-ownership predicate; a
%% driver exiting alone is not evidence that its connection/source was released.
-doc false.
-spec http_await_cleanup(client(), reference(), pos_integer()) -> ok | failure().
http_await_cleanup(#{coordinator := Pid, context := Context}, Ref, Budget) ->
    try
        gen_server:call(Pid, {http_await_cleanup, Context, Ref}, Budget)
    catch
        exit:_ -> failure(cleanup_timeout, <<"Request cleanup was not confirmed">>)
    end.

%% Connection timeout is managed by the coordinator, not by a caller abandoning
%% an RPC. This internal wait also observes coordinator death via gen_server.
-spec transport_call(client(), request(), operation()) -> reply().
transport_call(#{coordinator := Pid}, Request, Operation) when is_pid(Pid) ->
    try
        gen_server:call(Pid, Request, infinity)
    catch
        exit:Reason -> call_error(Operation, Reason)
    end;
transport_call(_, _, _) ->
    invalid_handle().

-doc "Active close confirms resource cleanup; an already dead coordinator is a safe no-op.".
-spec close(client()) -> ok | failure().
close(Client) ->
    close_with_budget(Client, call_timeout()).

-doc "Give an internal credential context a two-second close budget.".
-spec auth_close(client()) -> ok | failure().
auth_close(Client) ->
    close_with_budget(Client, 2000).

%% Monitor the coordinator until cleanup completes or the caller’s budget expires.
-spec close_with_budget(client(), timeout()) -> ok | failure().
close_with_budget(
    #{coordinator := Pid, context := Context, overrides := Overrides} = Client, Wait
) when
    is_pid(Pid), node(Pid) =:= node(), is_reference(Context), is_map(Overrides)
->
    Monitor = monitor(process, Pid),
    try
        close_result(call(Client, {close, Context}, close), #{
            client_pid => Pid, monitor => Monitor, context_ref => Context, wait_budget_ms => Wait
        })
    after
        demonitor(Monitor, [flush])
    end;
close_with_budget(_, _) ->
    invalid_handle().

-doc "Internal status snapshot; closed includes closing/dead contexts, not proof of cleanup.".
-spec is_closed(client()) -> boolean() | failure().
is_closed(#{context := Context} = Client) ->
    case call(Client, {is_closed, Context}, is_closed) of
        Closed when is_boolean(Closed) -> Closed;
        {error, #{kind := closed}} -> true;
        {error, _} = Error -> Error
    end;
is_closed(_) ->
    invalid_handle().

-doc """
Internal startup linked to the calling supervisor. Context is a reference
created by make_ref() for matching requests to this client context; Config
contains validated client settings. Context is passed separately because it
is runtime identity, not part of the user's configurable settings.

init/1 receives {Context, Config}, enables exit trapping and stores context,
base config, status=running and an empty connection registry. It does no network
work. The init timeout does not bound supervisor queue
waiting or guarantee an overall new/1 deadline.
""".
-spec start_link(reference(), config()) -> gen_server:start_ret().
start_link(Context, Config) ->
    gen_server:start_link(openai_client, {Context, Config}, [{timeout, call_timeout()}]).

%% Initialize shared transport capacity, ownership and connection bookkeeping.
-doc false.
-spec init({reference(), config()}) -> {ok, state()}.
init({Context, Config}) ->
    process_flag(trap_exit, true),
    {ok, #{
        context => Context,
        config => Config,
        auth_owner_monitor =>
            case maps:get(auth_owner, Config, undefined) of
                undefined -> undefined;
                Owner -> monitor(process, Owner)
            end,
        status => running,
        connections => #{},
        pool_waiters => [],
        tool_handles => openai_tool_lifecycle:new_records(),
        cookies => openai_cookies:new(),
        requests => #{},
        auth => openai_auth_cache:new()
    }}.

%% Serialize configuration, admission, cancellation and shutdown requests.
-doc false.
-spec handle_call(request(), gen_server:from(), state()) ->
    {reply, reply(), state()}
    | {noreply, state()}
    | {reply, closing, state(), {continue, close}}.
handle_call({close, Context}, _, #{context := Context} = State) ->
    {reply, closing, State#{status => closing}, {continue, close}};
handle_call({is_closed, Context}, _, #{context := Context, status := Status} = State) ->
    {reply, Status =/= running, State};
%% Only a fully cleaned streaming driver may become an owner-local result cache.
%% This acknowledgement removes its admission entry before the helper returns.
handle_call({http_detach_cache, Ref}, {Pid, _}, #{status := running, requests := Requests} = State) ->
    case maps:find(Ref, Requests) of
        {ok, #{pid := Pid, streaming := true, waiters := []} = Driver} ->
            case request_owns_resources(Ref, Driver, State) of
                false ->
                    demonitor(maps:get(monitor, Driver), [flush]),
                    unlink(Pid),
                    {reply, ok, State#{requests := maps:remove(Ref, Requests)}};
                true ->
                    {reply, failure(cleanup_timeout, <<"Request still owns I/O">>), State}
            end;
        _ ->
            {reply, failure(unknown_request, <<"Request is not detachable">>), State}
    end;
handle_call({connection_started, Attempt, Lease, Worker, Gun}, _, State) ->
    register_connection(
        #{attempt_ref => Attempt, lease_ref => Lease, worker_pid => Worker, gun_pid => Gun}, State
    );
handle_call({release, Context, Attempt, Lease}, From, #{context := Context} = State) ->
    stop_attempt(Attempt, Lease, From, State);
handle_call({cancel, Context, Attempt}, From, #{context := Context} = State) ->
    Clean = pool_drop(
        fun(Waiter) ->
            maps:get(kind, Waiter) =:= connection andalso
                maps:get(attempt_ref, maps:get(admission, Waiter)) =:= Attempt
        end,
        State,
        failure(cancelled, <<"Capacity wait cancelled">>)
    ),
    stop_attempt(Attempt, any, From, Clean);
handle_call({release_stream, Context, Attempt, Lease, Stream}, From, #{context := Context} = State) ->
    release_stream(Attempt, Lease, Stream, From, State);
handle_call({checkin, Context, Attempt, Lease}, _, #{context := Context} = State) ->
    checkin(Attempt, Lease, State);
handle_call({http_cancel, Context, Ref}, From, #{context := Context} = State) ->
    cancel_request(Ref, From, State);
handle_call(
    {http_await_cleanup, Context, Ref}, From, #{context := Context, requests := Requests} = State
) ->
    case maps:find(Ref, Requests) of
        error ->
            {reply, ok, State};
        {ok, #{waiters := Waiters} = Driver} ->
            transition(State#{requests := Requests#{Ref := Driver#{waiters := [From | Waiters]}}})
    end;
handle_call({adapter_state, Worker, Status}, _, #{connections := Entries} = State) ->
    Updated = maps:map(
        fun(_, Entry) ->
            case maps:get(worker, Entry) of
                Worker -> Entry#{adapter_confirmed => Status =:= clean};
                _ -> Entry
            end
        end,
        Entries
    ),
    {reply, ok, State#{connections := Updated}};
handle_call(_, _, #{status := closing} = State) ->
    {reply, closed(), State};
handle_call(
    {tool_lifecycle, Context, Request},
    {Owner, _},
    #{context := Context, tool_handles := Handles} = State
) ->
    {Reply, NewHandles} = openai_tool_lifecycle:dispatch(Request, Owner, Handles),
    Updated = State#{tool_handles := NewHandles},
    case Request of
        {cursor, _, _, cancel} when Reply =:= ok ->
            {reply, Reply,
                cancel_tool_requests(openai_tool_lifecycle:cancelled_scopes(NewHandles), Updated)};
        _ ->
            {reply, Reply, Updated}
    end;
handle_call({cookies, Context, Action}, _, #{context := Context} = State) ->
    cookie_action(Action, State);
handle_call({check, Context}, _, #{context := Context} = State) ->
    {reply, ok, State};
handle_call({config, Context, Overrides}, _, #{context := Context, config := Base} = State) ->
    {reply, maps:merge(Base, Overrides), State};
handle_call(
    {auth_get, Context, View, Source, Deadline, Request},
    From,
    #{context := Context, auth := Cache} = State
) ->
    case
        openai_auth_cache:get(
            Source,
            #{
                view => View,
                target => {self(), Context},
                total_deadline => Deadline,
                reply_to => From,
                request_ref => Request
            },
            Cache,
            erlang:monotonic_time(millisecond)
        )
    of
        {reply, Reply, New} ->
            {reply, Reply, mark_auth_request(Request, View, State#{auth := New})};
        {noreply, New} ->
            {noreply, mark_auth_request(Request, View, State#{auth := New})}
    end;
handle_call(
    {auth_invalidate, Context, View, Expected}, _, #{context := Context, auth := Cache} = State
) ->
    {reply, ok, State#{auth := openai_auth_cache:invalidate(View, Expected, Cache)}};
handle_call(
    {acquire, Context, Overrides, Attempt, Timeout, Trust},
    From,
    #{context := Context, config := Base} = State
) ->
    acquire_connection(
        #{
            attempt_ref => Attempt,
            config => maps:merge(Base, Overrides),
            timeouts => Timeout,
            transport => Trust
        },
        From,
        State
    );
handle_call(
    {checkout, Context, URL, Attempt, Timeout, Trust},
    From,
    #{context := Context, config := Base} = State
) ->
    checkout(
        #{
            attempt_ref => Attempt,
            config => Base#{base_url := URL},
            timeouts => Timeout,
            transport => maps:without([pool_budget_ms, total_deadline], Trust),
            pool_budget_ms => maps:get(pool_budget_ms, Trust, null),
            total_deadline => maps:get(total_deadline, Trust, infinity)
        },
        From,
        State
    );
handle_call(
    {http_register, Context, Overrides, Ref, Deadline, Pool, Owner},
    From,
    #{context := Context, config := Base} = State
) when is_pid(Owner) ->
    case
        lists:member(Owner, openai_tool_lifecycle:cancelled_owners(maps:get(tool_handles, State)))
    of
        true ->
            {reply, failure(cancelled, <<"Tool operation cancelled">>), State};
        false ->
            register_request(
                #{
                    config => maps:merge(Base, Overrides),
                    request_ref => Ref,
                    total_deadline => Deadline,
                    pool_budget_ms => Pool,
                    owner_pid => Owner
                },
                From,
                State
            )
    end;
handle_call(
    {http_register, Context, Overrides, Ref, Deadline, Pool},
    From,
    #{context := Context, config := Base} = State
) ->
    register_request(
        #{
            config => maps:merge(Base, Overrides),
            request_ref => Ref,
            total_deadline => Deadline,
            pool_budget_ms => Pool
        },
        From,
        State
    );
handle_call(
    {http_register, Context, Overrides, Ref, Deadline},
    From,
    #{context := Context, config := Base} = State
) ->
    register_request(
        #{config => maps:merge(Base, Overrides), request_ref => Ref, total_deadline => Deadline},
        From,
        State
    );
handle_call(_, _, State) ->
    {reply, invalid_handle(), State}.

%% Resume deferred coordinator work after initialization.
-doc false.
-spec handle_continue(close, state()) -> {stop, closed_reason(), state()} | {noreply, state()}.
handle_continue(close, State) ->
    transition(
        stop_all(
            pool_drop(
                fun(_) ->
                    true
                end,
                State,
                closed()
            )
        )
    ).

%% Handle asynchronous coordinator notifications without a caller reply.
-doc false.
-spec handle_cast(term(), state()) -> {noreply, state()}.
handle_cast(_, State) ->
    {noreply, State}.

%% Reconcile resource monitors, timers and worker completions with pending callers.
-doc false.
-spec handle_info(term(), state()) -> {noreply, state()} | {stop, closed_reason(), state()}.
handle_info(pool_drain, State) ->
    {noreply, pool_drain(State)};
handle_info({pool_expired, Ref}, State) ->
    transition(pool_expired(Ref, State));
handle_info({idle_expired, Attempt, Lease, Tag}, #{connections := Entries} = State) ->
    case maps:find(Attempt, Entries) of
        {ok, #{phase := idle, lease := Lease, idle_tag := Tag, idle_deadline := Deadline} = Entry} ->
            case openai_timeout:remaining(Deadline) of
                0 ->
                    transition(put_stopping(Attempt, Entry, closed(), State));
                _ ->
                    Timer = idle_timer(Attempt, Lease, Tag, Deadline),
                    {noreply, State#{connections := Entries#{Attempt := Entry#{timer := Timer}}}}
            end;
        _ ->
            {noreply, State}
    end;
handle_info({connection_ready, Attempt, Lease, Worker, Gun}, State) ->
    connection_ready(
        #{attempt_ref => Attempt, lease_ref => Lease, worker_pid => Worker, gun_pid => Gun},
        #{},
        State
    );
handle_info({connection_ready, Attempt, Lease, Worker, Gun, Route}, State) ->
    connection_ready(
        #{attempt_ref => Attempt, lease_ref => Lease, worker_pid => Worker, gun_pid => Gun},
        Route,
        State
    );
handle_info({multiplex_owner_down, _Physical, Attempt, Lease}, State) ->
    case stop_attempt(Attempt, Lease, undefined, State) of
        {reply, _, Next} -> {noreply, Next};
        {noreply, Next} -> {noreply, Next}
    end;
handle_info({'DOWN', Monitor, process, _, _}, #{auth_owner_monitor := Monitor} = State) when
    is_reference(Monitor)
->
    handle_continue(close, State#{status := closing});
handle_info({adapter_close_result, Ref, Result}, #{adapter_close := {_, _, Ref}} = State) ->
    {noreply, State#{adapter_close_result => Result}};
handle_info(
    {'DOWN', Monitor, process, Worker, _}, #{adapter_close := {Worker, Monitor, _}} = State
) ->
    case maps:get(adapter_close_result, State, failed) of
        ok -> transition(State#{adapter_closed => true});
        _ -> {noreply, State#{adapter_closed => false}}
    end;
handle_info({connection_settings, Physical, Worker, Settings}, State) ->
    {noreply, multiplex_settings(Physical, Worker, Settings, State)};
handle_info({connection_stream, Physical, Worker, Holder, Stream}, State) ->
    {noreply, multiplex_stream(Physical, Worker, Holder, Stream, State)};
handle_info({connection_draining, Attempt, Lease, Holder}, State) ->
    case multiplex_member(Attempt, State) of
        {ok, Physical, Entry, #{lease := Lease, holder := Holder}} ->
            Entries = maps:get(connections, State),
            {noreply, State#{connections := Entries#{Physical := Entry#{draining => true}}}};
        _ ->
            {noreply, State}
    end;
handle_info({connection_stream_done, Physical, Worker, Stream}, State) ->
    {noreply, multiplex_done(Physical, Worker, Stream, State)};
handle_info({connection_failed, Attempt, Lease, Worker}, State) ->
    connection_failed(Attempt, Lease, Worker, State);
handle_info({connection_timeout, Attempt, Lease, Worker, Phase}, #{connections := Entries} = State) ->
    case maps:find(Attempt, Entries) of
        {ok, #{lease := Lease, worker := Worker} = Entry} ->
            {error, Error} = failure(timeout, <<"HTTP transport phase expired">>),
            {noreply, put_stopping(Attempt, Entry, {error, Error#{phase => Phase}}, State)};
        _ ->
            {noreply, State}
    end;
handle_info({connect_timeout, Attempt, Lease}, State) ->
    timeout_attempt(Attempt, Lease, State);
handle_info({'DOWN', Monitor, process, _, _}, State) ->
    Targets = openai_tool_lifecycle:owner_down_scopes(Monitor, maps:get(tool_handles, State)),
    resource_down(
        Monitor,
        cancel_tool_requests(Targets, (pool_drop(
            fun(Waiter) ->
                maps:get(monitor, Waiter) =:= Monitor
            end,
            State,
            closed()
        ))#{
            auth := openai_auth_cache:down(Monitor, maps:get(auth, State)),
            tool_handles := openai_tool_lifecycle:down(Monitor, maps:get(tool_handles, State))
        })
    );
handle_info({auth_source_selected, View, Pid, JobRef, Selected}, #{auth := Cache} = State) when
    is_map(Selected)
->
    {noreply, State#{
        auth := openai_auth_cache:selected(
            #{view => View, pid => Pid, request_ref => JobRef}, Selected, Cache
        )
    }};
handle_info({auth_result, View, Pid, JobRef, Result}, #{auth := Cache} = State) ->
    transition(State#{
        auth := openai_auth_cache:result(
            #{view => View, pid => Pid, request_ref => JobRef}, Result, Cache
        )
    });
handle_info({auth_timeout, View, MonitorRef}, #{auth := Cache} = State) ->
    transition(State#{auth := openai_auth_cache:timeout(View, MonitorRef, Cache)});
handle_info({http_stream_opened, Ref, Pid}, #{requests := Requests} = State) ->
    case maps:find(Ref, Requests) of
        {ok, #{pid := Pid} = Driver} ->
            {noreply, State#{requests := Requests#{Ref := Driver#{streaming => true}}}};
        _ ->
            {noreply, State}
    end;
handle_info({http_result_sent, Ref, Pid}, #{requests := Requests} = State) ->
    case maps:find(Ref, Requests) of
        {ok, #{pid := Pid} = Driver} ->
            {noreply, State#{requests := Requests#{Ref := Driver#{reported := true}}}};
        _ ->
            {noreply, State}
    end;
handle_info(_, State) ->
    {noreply, State}.

%% Tear down remaining context resources during coordinator shutdown.
-doc false.
-spec terminate(term(), state()) -> ok.
terminate(_, #{connections := Connections, requests := Requests, auth := Cache}) ->
    _ = openai_auth_cache:close(Cache),
    %% Parent shutdown bypasses handle_continue(close). Do not wait in this
    %% callback: workers trap the link exit and also monitor this coordinator.
    maps:foreach(
        fun(_, Entry) ->
            stop_worker(Entry)
        end,
        Connections
    ),
    maps:foreach(
        fun(_, #{pid := Pid}) ->
            Pid ! {http_stop, closed}
        end,
        Requests
    ),
    ok.

-doc "Redact sensitive status data while preserving a safe failure category and stack MFAs.".
-spec format_status(gen_server:format_status()) -> gen_server:format_status().
format_status(Status) ->
    maps:map(
        fun
            (state, #{context := Context, status := Phase}) ->
                #{context => Context, status => Phase};
            (state, _) ->
                redacted;
            (message, _) ->
                redacted;
            (log, _) ->
                [];
            (reason, Reason) ->
                diagnostic(Reason);
            (_, Value) ->
                Value
        end,
        Status
    ).

%% Return the control-call budget in milliseconds.
-spec call_timeout() -> 1000.
call_timeout() ->
    1000.

%% Apply cookie operations in the shared context so reads and updates are ordered.
-spec cookie_action(term(), state()) -> {reply, term(), state()}.
cookie_action(Action, #{cookies := Jar} = State) ->
    try
        case Action of
            entries ->
                {Entries, NewJar} = openai_cookies:metadata(Jar),
                {reply, {ok, Entries}, State#{cookies := NewJar}};
            clear ->
                {reply, ok, State#{cookies := openai_cookies:new()}};
            {headers, URL, Headers} ->
                {WithCookies, NewJar} = openai_cookies:headers(URL, Headers, Jar),
                {reply, {ok, WithCookies}, State#{cookies := NewJar}};
            {store, URL, Headers} ->
                {reply, ok, State#{cookies := openai_cookies:store(URL, Headers, Jar)}};
            _ ->
                {reply, failure(invalid_argument, <<"Invalid cookie operation">>), State}
        end
    catch
        _:_ ->
            %% Header/cookie values must never become exception arguments in logs.
            {reply, failure(internal_error, <<"Cookie operation failed">>), State}
    end.

%% Reuse an eligible connection or admit a new connection attempt.
-spec acquire_connection(connection_admission(), gen_server:from(), state()) ->
    {reply, failure(), state()} | {noreply, state()}.
acquire_connection(
    #{attempt_ref := Attempt, config := Config, timeouts := Timeout, transport := Trust} =
        Admission,
    From,
    #{connections := Entries} = State
) ->
    case
        {
            maps:is_key(Attempt, Entries),
            map_size(Entries) < openai_limits:value(maps:get(config, State), max_connections)
        }
    of
        {true, _} ->
            {reply, failure(invalid_argument, <<"Attempt reference already in use">>), State};
        {_, false} ->
            pool_wait(connection, Admission, From, State);
        {false, true} ->
            start_connection(
                #{
                    attempt_ref => Attempt,
                    config => Config,
                    timeouts => Timeout,
                    transport => Trust
                },
                From,
                State
            )
    end.

%% Start the connection worker and track it until readiness or failure.
-spec start_connection(connection_admission(), gen_server:from(), state()) ->
    {reply, failure(), state()} | {noreply, state()}.
start_connection(
    #{
        attempt_ref := Attempt,
        config := #{base_url := URL},
        timeouts := Timeouts,
        transport := Trust
    },
    From,
    #{connections := Entries} = State
) ->
    Lease = make_ref(),
    case
        openai_connection_worker:start_link(#{
            coordinator_pid => self(),
            attempt_ref => Attempt,
            lease_ref => Lease,
            url => URL,
            timeouts => Timeouts,
            transport => Trust
        })
    of
        {ok, Worker} ->
            Holder = element(1, From),
            Entry = #{
                worker => Worker,
                worker_monitor => monitor(process, Worker),
                gun => undefined,
                gun_monitor => undefined,
                holder => Holder,
                holder_monitor => monitor(process, Holder),
                lease => Lease,
                phase => connecting,
                timer => connection_timer(Timeouts, Attempt, Lease),
                from => From,
                waiters => [],
                key => reuse_key(URL, Trust)
            },
            {noreply, State#{connections := Entries#{Attempt => Entry}}};
        {error, _} ->
            {reply, connection_error(), State}
    end.

%% Gun init registers before starting DNS/TCP/TLS. This closes the worker-death
%% window between creating Gun and learning its PID; stale startups cannot connect.
-spec register_connection(connection_identity(), state()) -> {reply, ok | failure(), state()}.
register_connection(
    #{attempt_ref := Attempt, lease_ref := Lease, worker_pid := Worker, gun_pid := Gun},
    #{connections := Entries} = State
) ->
    case maps:find(Attempt, Entries) of
        {ok, #{lease := Lease, worker := Worker, gun := undefined} = Entry} ->
            New = Entry#{gun := Gun, gun_monitor := monitor(process, Gun)},
            Reply =
                case maps:get(phase, Entry) of
                    connecting -> ok;
                    _ -> failure(cancelled, <<"Connection attempt cancelled">>)
                end,
            {reply, Reply, State#{connections := Entries#{Attempt := New}}};
        _ ->
            {reply, failure(cancelled, <<"Stale connection attempt">>), State}
    end.

%% Publish a usable connection only to the matching pending attempt.
-spec connection_ready(connection_identity(), #{tunnel => gun:stream_ref()}, state()) ->
    {noreply, state()}.
connection_ready(
    #{attempt_ref := Attempt, lease_ref := Lease, worker_pid := Worker, gun_pid := Gun},
    Route,
    #{context := Context, connections := Entries} = State
) ->
    case maps:find(Attempt, Entries) of
        {ok, #{lease := Lease, worker := Worker, gun := Gun, phase := connecting} = Entry} ->
            cancel_timer(maps:get(timer, Entry)),
            Handle = #{
                coordinator => self(),
                context => Context,
                attempt => Attempt,
                lease => Lease,
                worker => Worker,
                connection => Gun,
                route => Route
            },
            reply_pending(Entry, {ok, Handle}),
            ReadyEntry =
                case Route of
                    #{protocol := http2} ->
                        Entry#{
                            holder := undefined,
                            holder_monitor := undefined,
                            multiplex => #{
                                Attempt => #{
                                    lease => Lease,
                                    sent => false,
                                    received => false,
                                    holder => maps:get(holder, Entry),
                                    holder_monitor => maps:get(holder_monitor, Entry),
                                    done => false
                                }
                            }
                        };
                    _ ->
                        Entry
                end,
            {noreply, State#{
                connections := Entries#{
                    Attempt := ReadyEntry#{
                        phase := ready,
                        route => Route,
                        from := undefined
                    }
                }
            }};
        _ ->
            {noreply, State}
    end.

%% Report a failed connection attempt and begin resource reclamation.
-spec connection_failed(reference(), reference(), pid(), state()) -> {noreply, state()}.
connection_failed(Attempt, Lease, Worker, #{connections := Entries} = State) ->
    case maps:find(Attempt, Entries) of
        {ok, #{lease := Lease, worker := Worker} = Entry} ->
            {noreply, put_stopping(Attempt, Entry, connection_error(), State)};
        _ ->
            {noreply, State}
    end.

%% Expire the matching attempt without affecting a later holder.
-spec timeout_attempt(reference(), reference(), state()) -> {noreply, state()}.
timeout_attempt(Attempt, Lease, #{connections := Entries} = State) ->
    case maps:find(Attempt, Entries) of
        {ok, #{lease := Lease, phase := connecting} = Entry} ->
            Error = failure(timeout, <<"Connection readiness timed out">>),
            {noreply, put_stopping(Attempt, Entry, Error, State)};
        _ ->
            {noreply, State}
    end.

%% Select exclusive or shared-stream cancellation for a tracked attempt.
-spec stop_attempt(reference(), reference() | any, undefined | gen_server:from(), state()) ->
    {noreply, state()} | {reply, ok | failure(), state()}.
stop_attempt(Attempt, Lease, From, State) ->
    case multiplex_member(Attempt, State) of
        {ok, Physical, Entry, Member} ->
            case Lease =:= any orelse Lease =:= maps:get(lease, Member) of
                true -> multiplex_release({Physical, Attempt}, Entry, Member, From, State);
                false -> {reply, ok, State}
            end;
        error ->
            stop_exclusive(Attempt, Lease, From, State)
    end.

%% Retire an exclusive connection before returning its capacity.
-spec stop_exclusive(reference(), reference() | any, undefined | gen_server:from(), state()) ->
    {noreply, state()} | {reply, ok | failure(), state()}.
stop_exclusive(Attempt, Lease, From, #{connections := Entries} = State) ->
    case maps:find(Attempt, Entries) of
        {ok, #{lease := Stored, waiters := Waiters} = Entry} when
            Lease =:= any; Lease =:= Stored
        ->
            UpdatedEntry = Entry#{waiters := [From | Waiters]},
            Error = failure(cancelled, <<"Connection attempt cancelled">>),
            {noreply, put_stopping(Attempt, UpdatedEntry, Error, State)};
        _ ->
            {reply, ok, State}
    end.

%% Record shutdown progress and any pending cleanup acknowledgement.
-spec put_stopping(reference(), entry(), failure(), state()) -> state().
put_stopping(Attempt, Entry, Error, #{connections := Entries} = State) ->
    State#{connections := Entries#{Attempt := stop_entry(Entry, Error)}}.

%% Initiate termination of the resources associated with a connection entry.
-spec stop_entry(entry(), failure()) -> entry().
stop_entry(Entry, Error) ->
    reply_pending(Entry, Error),
    cancel_timer(maps:get(timer, Entry)),
    stop_worker(Entry),
    Entry#{phase := stopping, from := undefined}.

%% Signal a live transport worker to stop.
-spec stop_worker(#{worker := pid() | undefined, gun := pid() | undefined, atom() => term()}) -> ok.
stop_worker(#{worker := Worker, gun := Gun}) ->
    case Worker of
        undefined -> ok;
        _ -> Worker ! stop
    end,
    %% If the worker crashed, it cannot confirm cleanup. A tracked Gun PID is
    %% still monitored by the coordinator and must die before capacity is freed.
    case {Worker, Gun} of
        {undefined, Pid} when is_pid(Pid) ->
            exit(Pid, kill),
            ok;
        _ ->
            ok
    end.

%% Reply only when an entry still has a pending caller.
-spec reply_pending(#{from := undefined | gen_server:from(), atom() => term()}, reply()) -> ok.
reply_pending(#{from := undefined}, _) ->
    ok;
reply_pending(#{from := From}, Reply) ->
    gen_server:reply(From, Reply).

%% Begin draining all connections owned by the closing context.
-spec stop_all(state()) -> state().
stop_all(#{connections := Entries} = State) ->
    maps:foreach(
        fun(_, #{pid := Pid}) ->
            Pid ! {http_stop, closed}
        end,
        maps:get(requests, State)
    ),
    maps:fold(
        fun(Attempt, Entry, Acc) ->
            put_stopping(Attempt, Entry, closed(), Acc)
        end,
        State#{auth := openai_auth_cache:close(maps:get(auth, State))},
        Entries
    ).

%% Apply a monitor notification to the corresponding resource record.
-spec resource_down(reference(), state()) -> {noreply, state()} | {stop, closed_reason(), state()}.
resource_down(Monitor, #{connections := Entries} = State) ->
    Remaining = maps:fold(
        fun(Attempt, Entry, Acc) ->
            Updated = multiplex_down(Attempt, Monitor, Entry),
            case completed(Updated) of
                true ->
                    finalize(Updated),
                    Acc;
                false ->
                    Acc#{Attempt => Updated}
            end
        end,
        #{},
        Entries
    ),
    Requests = maps:map(
        fun(_, Driver) ->
            case maps:get(monitor, Driver) of
                Monitor -> Driver#{down := true};
                _ -> Driver
            end
        end,
        maps:get(requests, State)
    ),
    transition(finish_requests(State#{connections := Remaining, requests := Requests})).

%% Remove a terminated resource from the entry’s pending cleanup set.
-spec entry_down(reference(), entry()) -> entry().
entry_down(Monitor, #{holder_monitor := Monitor} = Entry) ->
    stop_entry(Entry, failure(cancelled, <<"Connection holder terminated">>));
entry_down(Monitor, #{worker_monitor := Monitor} = Entry) ->
    stop_entry(Entry#{worker := undefined}, connection_error());
entry_down(Monitor, #{gun_monitor := Monitor, phase := connecting, worker := Worker} = Entry) when
    is_pid(Worker)
->
    %% The worker observes native phase errors before its Gun DOWN. Let its
    %% correlated result win over this independently delivered monitor signal.
    Entry#{gun := undefined};
entry_down(Monitor, #{gun_monitor := Monitor} = Entry) ->
    stop_entry(Entry#{gun := undefined}, connection_error());
entry_down(_, Entry) ->
    Entry.

%% Check whether every resource required for cleanup has terminated.
-spec completed(entry()) -> boolean().
completed(#{adapter_confirmed := false}) -> false;
completed(#{worker := undefined, gun := undefined}) -> true;
completed(_) -> false.

%% Finish an entry and acknowledge its pending cleanup.
-spec finalize(entry()) -> ok.
finalize(Entry) ->
    maps:foreach(
        fun(_, Member) ->
            clear_holder(Member),
            lists:foreach(
                fun reply_stream_waiter/1,
                maps:get(waiters, Member, [])
            )
        end,
        maps:get(multiplex, Entry, #{})
    ),
    cancel_timer(maps:get(timer, Entry)),
    clear_holder(Entry),
    lists:foreach(
        fun(From) ->
            gen_server:reply(From, ok)
        end,
        maps:get(waiters, Entry)
    ).

%% Waiters are owned by this existing context. Separate FIFO lanes prevent a
%% later compatible origin from indefinitely retaining idle capacity ahead of
%% an older incompatible origin; that idle entry is retired before a new lease.
-spec pool_wait(request | connection, map(), gen_server:from(), state()) ->
    {reply, failure(), state()} | {noreply, state()}.
pool_wait(Kind, Admission, From, #{config := Config, pool_waiters := Waiters} = State) ->
    case openai_limits:value(Config, pool_wait) of
        false ->
            {reply, failure(capacity_exceeded, <<"Capacity exhausted">>), State};
        true ->
            Now = erlang:monotonic_time(millisecond),
            Budget = maps:get(
                pool_budget_ms,
                Admission,
                maps:get(pool, openai_timeout:phases(maps:get(timeout, Config)))
            ),
            Total = maps:get(total_deadline, Admission, infinity),
            Phase = openai_timeout:deadline(Now, Budget),
            DeadlineMs = openai_timeout:minimum(Phase, Total),
            case openai_timeout:remaining(DeadlineMs) of
                0 ->
                    {reply, pool_error(Phase, Total), State};
                _ when length(Waiters) >= map_get(max_waiters, map_get(transport_limits, Config)) ->
                    {reply, failure(pool_queue_full, <<"Pool waiter capacity exhausted">>), State};
                RemainingMs ->
                    WaiterRef = make_ref(),
                    Timer =
                        case RemainingMs of
                            infinity ->
                                undefined;
                            _ ->
                                erlang:send_after(
                                    min(RemainingMs, 16#ffffffff), self(), {pool_expired, WaiterRef}
                                )
                        end,
                    Waiter = #{
                        id => WaiterRef,
                        kind => Kind,
                        admission => Admission,
                        from => From,
                        phase_deadline => Phase,
                        total_deadline => Total,
                        deadline => DeadlineMs,
                        monitor => monitor(process, element(1, From)),
                        timer => Timer
                    },
                    self() ! pool_drain,
                    {noreply, State#{pool_waiters := Waiters ++ [Waiter]}}
            end
    end.

%% Classify queue overflow, timeout or closure for the waiting caller.
-spec pool_error(openai_timeout:deadline(), openai_timeout:deadline()) -> failure().
pool_error(Phase, Total) ->
    {error, Error} = failure(timeout, <<"Capacity wait expired">>),
    {error, Error#{
        phase =>
            case Total =< Phase of
                true -> total;
                false -> pool
            end
    }}.

%% Check for work still awaiting admission in the selected pool.
-spec pool_pending(request | connection, state()) -> boolean().
pool_pending(Kind, State) ->
    not maps:get(pool_draining, State, false) andalso
        lists:any(
            fun(Waiter) ->
                maps:get(kind, Waiter) =:= Kind
            end,
            maps:get(pool_waiters, State)
        ).

%% Discard queued requests during context shutdown.
-spec pool_clear(#{monitor := reference(), timer := reference() | undefined, atom() => term()}) ->
    ok.
pool_clear(#{monitor := Monitor, timer := Timer}) ->
    demonitor(Monitor, [flush]),
    cancel_timer(Timer).

%% Remove a waiter and release its timer and monitor.
-spec pool_drop(fun((map()) -> boolean()), state(), failure()) -> state().
pool_drop(Predicate, #{pool_waiters := Waiters} = State, Error) ->
    {Removed, Kept} = lists:partition(Predicate, Waiters),
    lists:foreach(
        fun(Waiter) ->
            pool_clear(Waiter),
            gen_server:reply(maps:get(from, Waiter), Error)
        end,
        Removed
    ),
    State#{pool_waiters := Kept}.

%% Determine which admission deadline, if any, has expired.
-spec pool_expired(reference(), state()) -> state().
pool_expired(WaiterRef, #{pool_waiters := Waiters} = State) ->
    case [PendingWaiter || PendingWaiter <- Waiters, maps:get(id, PendingWaiter) =:= WaiterRef] of
        [#{deadline := Deadline, phase_deadline := Phase, total_deadline := Total} = Waiter] ->
            case openai_timeout:remaining(Deadline) of
                0 ->
                    pool_drop(
                        fun(PendingWaiter) ->
                            maps:get(id, PendingWaiter) =:= WaiterRef
                        end,
                        State,
                        pool_error(Phase, Total)
                    );
                RemainingMs ->
                    Timer = erlang:send_after(
                        min(RemainingMs, 16#ffffffff), self(), {pool_expired, WaiterRef}
                    ),
                    State#{
                        pool_waiters := [
                            case maps:get(id, PendingWaiter) of
                                WaiterRef -> Waiter#{timer := Timer};
                                _ -> PendingWaiter
                            end
                         || PendingWaiter <- Waiters
                        ]
                    }
            end;
        [] ->
            State
    end.

%% Wake eligible waiters without resetting their budgets.
-spec pool_drain(state()) -> state().
pool_drain(#{status := running} = State0) ->
    State = retire_expired_idle(State0),
    maps:remove(pool_draining, pool_drain_kind(connection, pool_drain_kind(request, State)));
pool_drain(State) ->
    pool_drop(
        fun(_) ->
            true
        end,
        State,
        closed()
    ).

%% Advance one queue in admission order while capacity is available.
-spec pool_drain_kind(request | connection, state()) -> state().
pool_drain_kind(Kind, #{pool_waiters := Waiters} = State) ->
    case [PendingWaiter || PendingWaiter <- Waiters, maps:get(kind, PendingWaiter) =:= Kind] of
        [] ->
            State;
        [
            #{
                id := WaiterRef,
                deadline := DeadlineMs,
                phase_deadline := Phase,
                total_deadline := Total,
                admission := Admission,
                from := From
            } = Waiter
            | _
        ] ->
            case {is_process_alive(element(1, From)), openai_timeout:remaining(DeadlineMs)} of
                {false, _} ->
                    pool_drain_kind(
                        Kind,
                        pool_drop(
                            fun(PendingWaiter) ->
                                maps:get(id, PendingWaiter) =:= WaiterRef
                            end,
                            State,
                            closed()
                        )
                    );
                {_, 0} ->
                    pool_drain_kind(
                        Kind,
                        pool_drop(
                            fun(PendingWaiter) ->
                                maps:get(id, PendingWaiter) =:= WaiterRef
                            end,
                            State,
                            pool_error(Phase, Total)
                        )
                    );
                {true, _} ->
                    case pool_eligible(Kind, Admission, State) of
                        false ->
                            pool_retire(Kind, State);
                        true ->
                            pool_clear(Waiter),
                            Next = State#{
                                pool_waiters := [
                                    PendingWaiter
                                 || PendingWaiter <- Waiters,
                                    maps:get(id, PendingWaiter) =/= WaiterRef
                                ],
                                pool_draining => true
                            },
                            UpdatedAdmission =
                                case Kind of
                                    request ->
                                        Config = maps:get(config, Admission),
                                        Admission#{
                                            capacity_available => true,
                                            config := Config#{
                                                pool_remaining_ms =>
                                                    case openai_timeout:remaining(Phase) of
                                                        infinity -> null;
                                                        Ms -> Ms
                                                    end
                                            }
                                        };
                                    connection ->
                                        Admission
                                end,
                            Result =
                                case Kind of
                                    request -> register_admitted(UpdatedAdmission, From, Next);
                                    connection -> checkout(UpdatedAdmission, From, Next)
                                end,
                            New =
                                case Result of
                                    {reply, Reply, Returned} ->
                                        gen_server:reply(From, Reply),
                                        Returned;
                                    {noreply, Returned} ->
                                        Returned
                                end,
                            pool_drain_kind(Kind, New)
                    end
            end
    end.

%% Check capacity and origin compatibility before waking a waiter.
-spec pool_eligible(request | connection, map(), state()) -> boolean().
pool_eligible(request, _, #{config := Config} = State) ->
    public_requests(State) < openai_limits:value(Config, max_requests);
pool_eligible(connection, #{config := #{base_url := URL}, transport := Trust}, #{
    connections := Entries, config := Config
}) ->
    Key = reuse_key(URL, Trust),
    map_size(Entries) < openai_limits:value(Config, max_connections) orelse
        lists:any(
            fun(Entry) ->
                maps:get(key, Entry) =:= Key andalso
                    ((maps:get(phase, Entry) =:= idle andalso idle_current(Entry) andalso
                        not is_map_key(multiplex, Entry) andalso
                        not maps:get(draining, Entry, false)) orelse
                        multiplex_available(Entry))
            end,
            maps:values(Entries)
        ).

%% Count idle entries still eligible for reuse.
-spec idle_current(entry()) -> boolean().
idle_current(Entry) ->
    openai_timeout:remaining(maps:get(idle_deadline, Entry, infinity)) =/= 0.

%% Retire connections past their keepalive deadline.
-spec retire_expired_idle(state()) -> state().
retire_expired_idle(#{connections := Entries} = State) ->
    maps:fold(
        fun
            (Attempt, #{phase := idle} = Entry, Current) ->
                case idle_current(Entry) of
                    true -> Current;
                    false -> put_stopping(Attempt, Entry, closed(), Current)
                end;
            (_, _, Current) ->
                Current
        end,
        State,
        Entries
    ).

%% Select an idle entry to retire so capacity can be reclaimed.
-spec pool_retire(request | connection, state()) -> state().
pool_retire(connection, #{connections := Entries} = State) ->
    case
        [
            {IdleAttempt, IdleEntry}
         || {IdleAttempt, #{phase := idle} = IdleEntry} <- maps:to_list(Entries)
        ]
    of
        [{Attempt, Entry} | _] -> put_stopping(Attempt, Entry, closed(), State);
        [] -> State
    end;
pool_retire(request, State) ->
    State.

%% Count ordinary requests separately from private authentication traffic.
-spec public_requests(state()) -> non_neg_integer().
public_requests(#{requests := Requests} = State) ->
    length([
        Request
     || {Ref, Request} <- maps:to_list(Requests),
        not maps:is_key(auth_io, Request),
        not (maps:get(streaming, Request, false) andalso maps:get(reported, Request) andalso
            not request_owns_resources(Ref, Request, State))
    ]).

%% Advance draining and queue admission after a resource transition.
-spec transition(state()) -> {noreply, state()} | {stop, closed_reason(), state()}.
transition(State0) ->
    ActiveIO = [View || #{auth_io := View} <- maps:values(maps:get(requests, State0))],
    Cache = openai_auth_cache:settle(maps:get(auth, State0), ActiveIO),
    transition_complete(finish_requests(State0#{auth := Cache})).

%% Determine whether shutdown can be acknowledged or more cleanup is needed.
-spec transition_complete(state()) -> {noreply, state()} | {stop, closed_reason(), state()}.
transition_complete(
    #{
        status := closing,
        context := Context,
        connections := Entries,
        requests := Requests
    } = State
) when map_size(Entries) =:= 0, map_size(Requests) =:= 0 ->
    %% Only this path certifies cleanup, including a context with no connections.
    %% All concurrent close monitors observe the same context-specific proof.
    case
        openai_auth_cache:active(maps:get(auth, State)) orelse
            openai_tool_lifecycle:has_workers(maps:get(tool_handles, State))
    of
        false -> close_adapter(Context, State);
        true -> {noreply, State}
    end;
transition_complete(State) ->
    case maps:get(pool_waiters, State) of
        [] -> ok;
        _ -> self() ! pool_drain
    end,
    {noreply, State}.

%% Close an owned transport adapter while preserving borrowed adapters.
-spec close_adapter(reference(), state()) -> {noreply, state()} | {stop, closed_reason(), state()}.
close_adapter(Context, #{config := Config} = State) ->
    case maps:get(http_client, Config, null) of
        #{ownership := owned, driver := #{close := Close}} ->
            case {maps:get(adapter_closed, State, false), maps:is_key(adapter_close, State)} of
                {true, _} ->
                    {stop, {shutdown, {client_closed, Context}}, State};
                {false, true} ->
                    {noreply, State};
                {false, false} ->
                    Parent = self(),
                    Ref = make_ref(),
                    {Worker, Monitor} = spawn_monitor(fun() ->
                        Result =
                            try
                                Close()
                            catch
                                _:_ -> failed
                            end,
                        Parent !
                            {adapter_close_result, Ref,
                                case Result of
                                    ok -> ok;
                                    _ -> failed
                                end}
                    end),
                    {noreply, State#{adapter_close => {Worker, Monitor, Ref}}}
            end;
        _ ->
            {stop, {shutdown, {client_closed, Context}}, State}
    end.

%% Report failure to establish a usable connection without peer details.
-spec connection_error() -> {error, #{kind := connection_error, message := binary()}}.
connection_error() ->
    failure(connection_error, <<"Connection failed">>).

%% HTTP phases are timed by the worker. Legacy acquire keeps its explicit budget.
-spec connection_timer(timeout() | null, reference(), reference()) -> undefined | reference().
connection_timer(Timeout, Attempt, Lease) when is_integer(Timeout) ->
    erlang:send_after(Timeout, self(), {connect_timeout, Attempt, Lease});
connection_timer(#{connect := _}, _, _) ->
    undefined.

%% Cancel an outstanding timer if one was registered.
-spec cancel_timer(undefined | reference()) -> ok.
cancel_timer(undefined) ->
    ok;
cancel_timer(Ref) ->
    _ = erlang:cancel_timer(Ref),
    ok.

%% Reuse is confined to this context and these actual transport settings.
%% Bearer credentials are per-request headers, never connection identity.
-spec reuse_key(binary(), trust()) -> reuse_key().
reuse_key(URL, Trust) ->
    #{host := Host} = URI = uri_string:parse(URL),
    CAs =
        case Trust of
            system -> system;
            Map when is_map(Map) -> Map;
            _ -> lists:usort(Trust)
        end,
    Scheme = string:lowercase(maps:get(scheme, URI)),
    Default =
        case Scheme of
            <<"http">> -> 80;
            _ -> 443
        end,
    {Scheme, string:lowercase(Host), maps:get(port, URI, Default), CAs}.

%% Select a reusable lease according to the negotiated protocol.
-spec checkout(connection_admission(), gen_server:from(), state()) ->
    {noreply, state()} | {reply, reply(), state()}.
checkout(
    #{config := #{base_url := URL}, transport := Trust, attempt_ref := Attempt} = Admission,
    From,
    State
) ->
    Key = reuse_key(URL, Trust),
    Available = [
        {Physical, Entry}
     || {Physical, Entry} <- maps:to_list(maps:get(connections, State)),
        maps:get(key, Entry) =:= Key,
        multiplex_available(Entry)
    ],
    case {pool_pending(connection, State), Available} of
        {false, [{Physical, Entry} | _]} ->
            multiplex_checkout(Physical, Attempt, Entry, From, State);
        _ ->
            checkout_exclusive(Admission, From, State)
    end.

%% Put one idle connection under exclusive control of an attempt.
-spec checkout_exclusive(connection_admission(), gen_server:from(), state()) ->
    {noreply, state()} | {reply, reply(), state()}.
checkout_exclusive(
    #{
        attempt_ref := Attempt,
        config := #{base_url := URL} = Config,
        timeouts := Timeouts,
        transport := Trust
    } = Admission,
    From,
    State0
) ->
    State = retire_expired_idle(State0),
    Entries = maps:get(connections, State),
    Key = reuse_key(URL, Trust),
    Idle = [
        {CandidateAttempt, CandidateEntry}
     || {CandidateAttempt, #{phase := idle, key := ConnectionKey} = CandidateEntry} <- maps:to_list(
            Entries
        ),
        ConnectionKey =:= Key,
        idle_current(CandidateEntry),
        not is_map_key(multiplex, CandidateEntry)
    ],
    case {maps:is_key(Attempt, Entries), Idle, pool_pending(connection, State)} of
        {false, _, true} ->
            pool_wait(connection, Admission, From, State);
        {true, _, _} ->
            {reply, failure(invalid_argument, <<"Attempt already active">>), State};
        {false, [{Old, Entry} | _], false} ->
            cancel_timer(maps:get(timer, Entry)),
            Holder = element(1, From),
            Lease = make_ref(),
            LeasedEntry = Entry#{
                phase := ready,
                lease := Lease,
                holder := Holder,
                holder_monitor := monitor(process, Holder)
            },
            Handle = #{
                coordinator => self(),
                context => maps:get(context, State),
                attempt => Attempt,
                lease => Lease,
                worker => maps:get(worker, Entry),
                connection => maps:get(gun, Entry),
                route => maps:get(route, Entry, #{})
            },
            Updated = (maps:remove(Old, Entries))#{Attempt => LeasedEntry},
            {reply, {ok, Handle}, State#{connections := Updated}};
        {false, [], false} ->
            acquire_connection(
                #{
                    attempt_ref => Attempt,
                    config => Config,
                    timeouts => Timeouts,
                    transport => Trust,
                    pool_budget_ms => maps:get(pool_budget_ms, Admission, null),
                    total_deadline => maps:get(total_deadline, Admission, infinity)
                },
                From,
                State
            )
    end.

%% Return the lease using protocol-specific cleanup rules.
-spec checkin(reference(), reference(), state()) -> {reply, ok | failure(), state()}.
checkin(Attempt, Lease, State) ->
    case multiplex_member(Attempt, State) of
        {ok, Physical, Entry, #{lease := Lease} = Member} ->
            multiplex_checkin(Physical, Attempt, Entry, Member, State);
        _ ->
            checkin_exclusive(Attempt, Lease, State)
    end.

%% Restore idle retention or retire the exclusive connection.
-spec checkin_exclusive(reference(), reference(), state()) -> {reply, ok | failure(), state()}.
checkin_exclusive(Attempt, Lease, #{connections := Entries, status := Status} = State) ->
    case maps:find(Attempt, Entries) of
        {ok, #{lease := Lease, phase := ready} = Entry} when Status =:= running ->
            clear_holder(Entry),
            Config = maps:get(config, State),
            IdleCount = length([
                OtherEntry
             || OtherEntry <- maps:values(Entries), maps:get(phase, OtherEntry) =:= idle
            ]),
            case IdleCount < openai_limits:value(Config, max_idle_connections) of
                false ->
                    {reply, ok, put_stopping(Attempt, Entry, closed(), State)};
                true ->
                    Tag = make_ref(),
                    Deadline = openai_timeout:deadline(
                        erlang:monotonic_time(millisecond),
                        openai_limits:value(Config, keepalive_expiry_ms)
                    ),
                    Timer = idle_timer(Attempt, Lease, Tag, Deadline),
                    Idle = Entry#{
                        phase := idle,
                        holder := undefined,
                        holder_monitor := undefined,
                        idle_tag => Tag,
                        idle_deadline => Deadline,
                        timer := Timer
                    },
                    self() ! pool_drain,
                    {reply, ok, State#{connections := Entries#{Attempt := Idle}}}
            end;
        _ ->
            {reply, closed(), State}
    end.

%% Physical entries retain the existing worker/Gun monitors. HTTP/2 members
%% hold independent request leases; capacity is returned only after stream I/O
%% completes or Gun confirms RST_STREAM. No HTTP/1 lease is shared.
-spec multiplex_available(entry()) -> boolean().
multiplex_available(#{multiplex := Members, phase := Phase, peer_stream_limit := Limit} = Entry) ->
    not maps:get(draining, Entry, false) andalso
        (Phase =:= ready orelse (Phase =:= idle andalso idle_current(Entry))) andalso
        (Limit =:= infinity orelse map_size(Members) < Limit);
multiplex_available(_) ->
    false.

%% Check whether a request belongs to this multiplexed connection.
-spec multiplex_member(reference(), state()) -> error | {ok, reference(), entry(), map()}.
multiplex_member(Attempt, #{connections := Entries}) ->
    case
        [
            {Physical, Entry, Member}
         || {Physical, Entry} <- maps:to_list(Entries),
            {Key, Member} <- maps:to_list(maps:get(multiplex, Entry, #{})),
            Key =:= Attempt
        ]
    of
        [{Physical, Entry, Member}] -> {ok, Physical, Entry, Member};
        [] -> error
    end.

%% Reserve an HTTP/2 stream on a compatible connection.
-spec multiplex_checkout(reference(), reference(), entry(), gen_server:from(), state()) ->
    {reply, reply(), state()}.
multiplex_checkout(Physical, Attempt, Entry, From, #{connections := Entries} = State) ->
    cancel_timer(maps:get(timer, Entry)),
    Holder = element(1, From),
    Lease = make_ref(),
    Member = #{
        holder => Holder,
        holder_monitor => monitor(process, Holder),
        lease => Lease,
        sent => false,
        received => false,
        done => false
    },
    Members = maps:get(multiplex, Entry),
    Updated = Entry#{phase := ready, multiplex := Members#{Attempt => Member}, timer := undefined},
    Handle = #{
        coordinator => self(),
        context => maps:get(context, State),
        attempt => Attempt,
        lease => Lease,
        worker => maps:get(worker, Entry),
        connection => maps:get(gun, Entry),
        route => maps:get(route, Entry)
    },
    {reply, {ok, Handle}, State#{connections := Entries#{Physical := Updated}}}.

%% Update peer concurrency limits for the negotiated HTTP/2 connection.
-spec multiplex_settings(reference(), pid(), map(), state()) -> state().
multiplex_settings(Physical, Worker, Settings, #{connections := Entries} = State) ->
    case maps:find(Physical, Entries) of
        {ok, #{worker := Worker} = Entry} ->
            %% A SETTINGS update is cumulative. The peer's omitted setting has
            %% the RFC default only on the first notification.
            Limit = maps:get(
                max_concurrent_streams,
                Settings,
                maps:get(peer_stream_limit, Entry, infinity)
            ),
            self() ! pool_drain,
            State#{connections := Entries#{Physical := Entry#{peer_stream_limit => Limit}}};
        _ ->
            State
    end.

%% Associate an admitted attempt with its wire stream.
-spec multiplex_stream(reference(), pid(), pid(), gun:stream_ref(), state()) -> state().
multiplex_stream(Physical, Worker, Holder, Stream, #{connections := Entries} = State) ->
    case maps:find(Physical, Entries) of
        {ok, #{worker := Worker, multiplex := Members} = Entry} ->
            Updated = maps:map(
                fun(_, Member) ->
                    case maps:get(holder, Member) =:= Holder of
                        true -> Member#{stream => Stream};
                        false -> Member
                    end
                end,
                Members
            ),
            State#{connections := Entries#{Physical := Entry#{multiplex := Updated}}};
        _ ->
            State
    end.

%% Record completion of the matching HTTP/2 stream.
-spec multiplex_done(reference(), pid(), {atom(), gun:stream_ref()}, state()) -> state().
multiplex_done(Physical, Worker, {Event, Stream}, #{connections := Entries} = State) ->
    case maps:find(Physical, Entries) of
        {ok, #{worker := Worker, multiplex := Members} = Entry} ->
            Updated = maps:map(
                fun(_, Member) ->
                    case maps:get(stream, Member, undefined) =:= Stream of
                        true ->
                            Changed = Member#{Event => true},
                            Changed#{
                                done := Event =:= cancelled orelse
                                    (maps:get(sent, Changed, false) andalso
                                        maps:get(received, Changed, false))
                            };
                        false ->
                            Member
                    end
                end,
                Members
            ),
            Current = State#{connections := Entries#{Physical := Entry#{multiplex := Updated}}},
            lists:foldl(
                fun({Attempt, Member}, Acc) ->
                    case {maps:get(done, Member), maps:get(waiters, Member, [])} of
                        {true, [_ | _] = Waiters} ->
                            {ok, _, Latest, LatestMember} = multiplex_member(Attempt, Acc),
                            {reply, ok, Next} = multiplex_checkin(
                                Physical, Attempt, Latest, LatestMember, Acc
                            ),
                            lists:foreach(fun reply_stream_waiter/1, Waiters),
                            Next;
                        _ ->
                            Acc
                    end
                end,
                Current,
                maps:to_list(Updated)
            );
        _ ->
            State
    end.

%% Acknowledge a stream waiter after cleanup.
-spec reply_stream_waiter(undefined | gen_server:from()) -> ok.
reply_stream_waiter(undefined) -> ok;
reply_stream_waiter(From) -> gen_server:reply(From, ok).

%% Release one stream while preserving its neighbors.
-spec release_stream(reference(), reference(), gun:stream_ref(), gen_server:from(), state()) ->
    {noreply, state()} | {reply, reply(), state()}.
release_stream(Attempt, Lease, Stream, From, State) ->
    case multiplex_member(Attempt, State) of
        {ok, Physical, Entry, #{lease := Lease} = Member} ->
            multiplex_release({Physical, Attempt}, Entry, Member#{stream => Stream}, From, State);
        _ ->
            stop_attempt(Attempt, Lease, From, State)
    end.

%% Apply release policy to a shared connection entry.
-spec multiplex_release({reference(), reference()}, entry(), map(), gen_server:from(), state()) ->
    {noreply, state()} | {reply, reply(), state()}.
multiplex_release({Physical, Attempt}, Entry, #{done := true} = Member, _From, State) ->
    multiplex_checkin(Physical, Attempt, Entry, Member, State);
multiplex_release({Physical, Attempt}, Entry, Member, From, #{connections := Entries} = State) ->
    case maps:find(stream, Member) of
        {ok, Stream} ->
            maps:get(worker, Entry) ! {cancel_stream, Stream},
            Waiting = Member#{waiters => [From | maps:get(waiters, Member, [])]},
            Members = maps:get(multiplex, Entry),
            {noreply, State#{
                connections := Entries#{
                    Physical :=
                        Entry#{multiplex := Members#{Attempt := Waiting}}
                }
            }};
        error ->
            %% Holder death before stream registration cannot prove that no
            %% bytes were sent. Retain conservative whole-connection cleanup.
            Waiters =
                case From of
                    undefined -> maps:get(waiters, Entry);
                    _ -> [From | maps:get(waiters, Entry)]
                end,
            {noreply,
                put_stopping(
                    Physical,
                    Entry#{waiters := Waiters},
                    failure(cancelled, <<"Connection holder terminated">>),
                    State
                )}
    end.

%% Return a completed stream slot without reviving a draining connection.
-spec multiplex_checkin(reference(), reference(), entry(), map(), state()) ->
    {reply, ok | failure(), state()}.
multiplex_checkin(Physical, Attempt, Entry, Member, #{connections := Entries} = State) ->
    clear_holder(Member),
    Members = maps:remove(Attempt, maps:get(multiplex, Entry)),
    Updated = Entry#{multiplex := Members},
    Next = State#{connections := Entries#{Physical := Updated}},
    self() ! pool_drain,
    case
        {
            map_size(Members),
            maps:get(status, State),
            maps:get(phase, Entry),
            maps:get(draining, Entry, false)
        }
    of
        {0, running, ready, true} -> {reply, ok, put_stopping(Physical, Updated, closed(), Next)};
        {0, running, ready, false} -> checkin_exclusive(Physical, maps:get(lease, Entry), Next);
        _ -> {reply, ok, Next}
    end.

%% Reconcile all stream owners when their shared connection goes down.
-spec multiplex_down(reference(), reference(), entry()) -> entry().
multiplex_down(Physical, Monitor, #{multiplex := Members} = Entry) ->
    maps:foreach(
        fun(Attempt, Member) ->
            case maps:get(holder_monitor, Member) of
                Monitor ->
                    self() ! {multiplex_owner_down, Physical, Attempt, maps:get(lease, Member)};
                _ ->
                    ok
            end
        end,
        Members
    ),
    entry_down(Monitor, Entry);
multiplex_down(_, Monitor, Entry) ->
    entry_down(Monitor, Entry).

%% Schedule expiry for the current idle generation.
-spec idle_timer(reference(), reference(), reference(), openai_timeout:deadline()) ->
    reference() | undefined.
idle_timer(_, _, _, infinity) ->
    undefined;
idle_timer(Attempt, Lease, Tag, Deadline) ->
    erlang:send_after(openai_timeout:wait(Deadline), self(), {idle_expired, Attempt, Lease, Tag}).

%% Remove exclusive holder metadata before reuse.
-spec clear_holder(#{holder_monitor := undefined | reference(), term() => term()}) -> ok.
clear_holder(#{holder_monitor := undefined}) ->
    ok;
clear_holder(#{holder_monitor := Monitor}) ->
    demonitor(Monitor, [flush]),
    ok.

%% Admit a caller immediately or enqueue it within the configured bound.
-spec register_request(request_admission(), gen_server:from(), state()) ->
    {noreply, state()} | {reply, reply(), state()}.
register_request(
    #{config := Config, request_ref := RequestRef, total_deadline := Deadline} = Admission,
    From,
    State
) ->
    Owner = maps:get(owner_pid, Admission, element(1, From)),
    Scopes = maps:get(
        tool_scopes,
        Admission,
        openai_tool_lifecycle:request_scopes(Owner, maps:get(tool_handles, State))
    ),
    IO = maps:get(auth_io, Config, undefined),
    Private =
        case IO of
            undefined ->
                false;
            _ ->
                openai_auth_cache:permits(
                    IO, maps:get(auth_job, Config, undefined), maps:get(auth, State)
                )
        end,
    PublicCount = public_requests(State),
    case IO =/= undefined andalso not Private of
        true ->
            {reply, closed(), State};
        false ->
            register_admitted(
                #{
                    config => Config,
                    request_ref => RequestRef,
                    total_deadline => Deadline,
                    owner_pid => maps:get(owner_pid, Admission, element(1, From)),
                    tool_scopes => Scopes,
                    pool_budget_ms => maps:get(
                        pool_budget_ms,
                        Admission,
                        maps:get(pool, openai_timeout:phases(maps:get(timeout, Config)))
                    ),
                    capacity_available => Private orelse
                        (PublicCount < openai_limits:value(Config, max_requests) andalso
                            not pool_pending(request, State))
                },
                From,
                State
            )
    end.

%% Monitor the admitted owner and start its request driver.
-spec register_admitted(request_admission(), gen_server:from(), state()) ->
    {reply, {ok, config()} | failure(), state()} | {noreply, state()}.
register_admitted(
    #{
        config := Config,
        request_ref := RequestRef,
        total_deadline := Deadline,
        capacity_available := Capacity
    } = Admission,
    From,
    #{requests := Requests} = State
) ->
    case
        {
            maps:is_key(RequestRef, Requests),
            Capacity,
            Deadline > erlang:monotonic_time(millisecond)
        }
    of
        {true, _, _} ->
            {reply, failure(duplicate_request_ref, <<"Request reference already active">>), State};
        {_, _, false} ->
            {reply, failure(timeout, <<"Request deadline expired">>), State};
        {_, false, _} ->
            pool_wait(request, Admission, From, State);
        {false, true, true} ->
            RequestPid = element(1, From),
            link(RequestPid),
            Driver0 = #{
                owner_pid => maps:get(owner_pid, Admission, RequestPid),
                tool_scopes => maps:get(tool_scopes, Admission, []),
                pid => RequestPid,
                monitor => monitor(process, RequestPid),
                down => false,
                reported => false,
                waiters => []
            },
            Driver =
                case maps:find(auth_io, Config) of
                    error -> Driver0;
                    {ok, View} -> Driver0#{auth_io => View}
                end,
            {reply, {ok, Config}, State#{requests := Requests#{RequestRef => Driver}}}
    end.

%% Cancel only the matching active request.
-spec cancel_request(reference(), gen_server:from(), state()) ->
    {noreply, state()} | {reply, reply(), state()}.
cancel_request(RequestRef, From, #{requests := Requests} = State0) ->
    Queued = lists:any(
        fun(Waiter) ->
            maps:get(kind, Waiter) =:= request andalso
                maps:get(request_ref, maps:get(admission, Waiter)) =:= RequestRef
        end,
        maps:get(pool_waiters, State0)
    ),
    State = pool_drop(
        fun(Waiter) ->
            maps:get(kind, Waiter) =:= request andalso
                maps:get(request_ref, maps:get(admission, Waiter)) =:= RequestRef
        end,
        State0,
        failure(cancelled, <<"Capacity wait cancelled">>)
    ),
    case maps:find(RequestRef, Requests) of
        {ok, #{reported := false, down := false, pid := RequestPid, waiters := Waiters} = Driver} ->
            RequestPid ! {http_stop, cancelled},
            {noreply, State#{
                requests := Requests#{RequestRef := Driver#{waiters := [From | Waiters]}}
            }};
        _ when Queued -> {reply, ok, State};
        _ ->
            {reply, failure(unknown_request, <<"Request is not active">>), State}
    end.

%% Cancel only the current tool invocation's request owners. Actual HTTP cleanup
%% and admission release still belong to the existing driver/monitor protocol.
-spec cancel_tool_requests([reference()], state()) -> state().
cancel_tool_requests([], State) ->
    State;
cancel_tool_requests(Scopes, #{requests := Requests} = State) ->
    maps:foreach(
        fun(_, Driver) ->
            case scope_matches(maps:get(tool_scopes, Driver, []), Scopes) of
                true -> maps:get(pid, Driver) ! {http_stop, cancelled};
                false -> ok
            end
        end,
        Requests
    ),
    pool_drop(
        fun(Waiter) ->
            maps:get(kind, Waiter) =:= request andalso
                scope_matches(maps:get(tool_scopes, maps:get(admission, Waiter), []), Scopes)
        end,
        State,
        failure(cancelled, <<"Tool operation cancelled">>)
    ).

%% Check whether the cancellation scope covers this request.
-spec scope_matches([reference()], [reference()]) -> boolean().
scope_matches(Registered, Cancelled) ->
    lists:any(
        fun(Token) ->
            lists:member(Token, Cancelled)
        end,
        Registered
    ).

%% Acknowledge finished requests after their owned resources have gone away.
-spec finish_requests(state()) -> state().
finish_requests(#{requests := Requests} = State) ->
    Remaining = maps:filter(
        fun(Ref, Driver) ->
            case maps:get(down, Driver) andalso not request_owns_resources(Ref, Driver, State) of
                true ->
                    lists:foreach(
                        fun(From) ->
                            gen_server:reply(From, ok)
                        end,
                        maps:get(waiters, Driver)
                    ),
                    false;
                false ->
                    true
            end
        end,
        Requests
    ),
    State#{requests := Remaining}.

%% Find outstanding connection resources associated with a driver.
-spec request_owns_resources(reference(), driver(), state()) -> boolean().
request_owns_resources(Ref, Driver, State) ->
    ConnectionOwned = lists:any(
        fun(#{holder := Holder} = Entry) ->
            Holder =:= maps:get(pid, Driver) orelse
                lists:any(
                    fun(Member) -> maps:get(holder, Member) =:= maps:get(pid, Driver) end,
                    maps:values(maps:get(multiplex, Entry, #{}))
                )
        end,
        maps:values(maps:get(connections, State))
    ),
    AuthOwned =
        case maps:find(auth_view, Driver) of
            {ok, View} -> openai_auth_cache:owns(View, Ref, maps:get(auth, State));
            error -> false
        end,
    ConnectionOwned orelse AuthOwned.

%% Tag private authentication I/O so it does not consume ordinary request slots.
-spec mark_auth_request(reference(), reference(), state()) -> state().
mark_auth_request(Ref, View, #{requests := Requests} = State) ->
    case maps:find(Ref, Requests) of
        {ok, Driver} -> State#{requests := Requests#{Ref := Driver#{auth_view => View}}};
        error -> State
    end.

%% Build a context from validated options and resolved credentials.
-spec new_config({ok, config()} | failure()) -> {ok, client()} | failure().
new_config({ok, Config0}) ->
    {ok, Limits} = openai_limits:normalize(
        maps:get(transport_limits, Config0, #{
            max_requests => ?DEFAULT_CAPACITY, max_connections => ?DEFAULT_CAPACITY
        })
    ),
    Config = Config0#{transport_limits => Limits},
    case {whereis(openai_sup), lists:keymember(openai, 1, application:which_applications())} of
        {Supervisor, true} when is_pid(Supervisor) ->
            start_context(
                Supervisor,
                maps:merge(
                    #{
                        timeout => openai_timeout:default(),
                        total_timeout_ms => null,
                        max_retries => 2
                    },
                    Config
                )
            );
        _ ->
            unavailable(new)
    end;
new_config(Error) ->
    Error.

%% Internal standalone auth owner uses exactly the existing context lifecycle.
%% No credential/environment discovery is performed by this constructor.
-doc "Equivalent to `new_auth(undefined)`.".
-spec new_auth() -> {ok, client()} | failure().
new_auth() -> new_auth(undefined).

%% Internal auth contexts used by long-lived WSS follow that driver rather than
%% the public Client creator. Ordinary Client lifetime remains independent.
-doc "Create a private authentication context bound to the supplied owner.".
-spec new_auth(undefined | pid()) -> {ok, client()} | failure().
new_auth(Owner) ->
    new_config(
        {ok, #{
            auth_owner => Owner,
            api_key => null,
            admin_api_key => null,
            webhook_secret => null,
            base_url => <<"https://api.openai.com/v1">>,
            transport => #{tls => [], proxy => null},
            follow_redirects => false,
            max_redirects => 0,
            trust_env => false
        }}
    ).

-doc "Obtain a cached token or join the in-flight refresh for this view.".
-spec auth_token(client() | {pid(), reference()}, map(), token_wait()) ->
    {ok,
        binary()
        | openai_sigv4:credentials()
        | #{google_token := binary(), quota_project := binary() | null}}
    | failure().
auth_token(#{coordinator := Pid, context := Context}, Source, #{
    view := View, total_deadline := Deadline, request_ref := Request
}) ->
    auth_call(Pid, {auth_get, Context, View, Source, Deadline, Request});
auth_token({Pid, Context}, Source, #{
    view := View, total_deadline := Deadline, request_ref := Request
}) when
    is_pid(Pid), is_reference(Context)
->
    auth_call(Pid, {auth_get, Context, View, Source, Deadline, Request});
auth_token(_, _, #{view := _, total_deadline := _, request_ref := _}) ->
    invalid_handle().

-doc "Invalidate only the token generation observed by the caller.".
-spec auth_invalidate(client() | {pid(), reference()}, reference(), binary() | null) ->
    ok | failure().
auth_invalidate(#{coordinator := Pid, context := Context}, View, Expected) ->
    auth_call(Pid, {auth_invalidate, Context, View, Expected}, call_timeout());
auth_invalidate({Pid, Context}, View, Expected) when is_pid(Pid), is_reference(Context) ->
    auth_call(Pid, {auth_invalidate, Context, View, Expected}, call_timeout());
auth_invalidate(_, _, _) ->
    invalid_handle().

%% Equivalent to `auth_call(Pid, Message, infinity)`.
-spec auth_call(pid(), request()) -> reply().
auth_call(Pid, Message) ->
    auth_call(Pid, Message, infinity).

%% Submit an internal credential operation to its owning context.
-spec auth_call(pid(), request(), timeout()) -> reply().
auth_call(Pid, Message, Wait) ->
    try
        gen_server:call(Pid, Message, Wait)
    catch
        exit:{timeout, _} -> failure(timeout, <<"Auth operation was not confirmed">>);
        exit:_ -> closed()
    end.

%% Only a currently tracked refresh job may register private auth I/O. Its
%% drivers and connections remain in the same cleanup registry, but do not
%% consume public admission slots while those slots wait for authentication.
-doc "Create a restricted transport view for registered credential refresh work.".
-spec auth_transport({pid(), reference()}, reference(), binary(), map()) ->
    {ok, client()} | failure().
auth_transport({Pid, Context}, View, URL, Options) ->
    case auth_transport_options(Options) of
        {{ok, TLS}, {ok, Proxy}} ->
            {ok, #{
                coordinator => Pid,
                context => Context,
                overrides => #{
                    api_key => null,
                    admin_api_key => null,
                    webhook_secret => null,
                    provider => null,
                    workload_identity => null,
                    base_url => URL,
                    organization => null,
                    project => null,
                    default_headers => [],
                    default_query => #{},
                    transport => maps:get(resolved_transport, Options, #{tls => TLS, proxy => Proxy}),
                    auth_io => View,
                    auth_signing => maps:get(signing, Options, null),
                    auth_job => self(),
                    follow_redirects => maps:get(redirect_limit, Options, 0) > 0,
                    max_redirects => maps:get(redirect_limit, Options, 0),
                    max_retries => 0
                }
            }};
        _ ->
            failure(invalid_argument, <<"Invalid auth transport settings">>)
    end.

%% Validate the TLS and routing policy for private authentication requests.
-spec auth_transport_options(map()) ->
    {
        {error, invalid_tls} | {ok, [ssl:tls_client_option()]},
        {error, invalid_proxy} | {ok, null | openai_proxy:resolved()}
    }.
auth_transport_options(#{resolved_transport := #{tls := TLS, proxy := Proxy}}) ->
    {{ok, TLS}, {ok, Proxy}};
auth_transport_options(Options) ->
    Env = maps:get(trust_env, Options, true),
    {
        case maps:find(resolved_tls, Options) of
            {ok, Snapshot} when is_list(Snapshot) -> {ok, Snapshot};
            error -> openai_tls:resolve(maps:get(tls, Options, #{}), Env)
        end,
        resolve_proxy(maps:get(proxy, Options, null), Env)
    }.

%% Start a supervised context and return its initial client view.
-spec start_context(pid(), config()) -> {ok, client()} | failure().
start_context(Supervisor, Config) ->
    Context = make_ref(),
    %% Init's timeout does not bound supervisor queue waiting. A suspended or
    %% stuck supervisor can delay new; there is no hard overall startup deadline.
    try openai_sup:start_client(Supervisor, Context, Config) of
        {ok, Pid} when is_pid(Pid) ->
            %% Immutable timing snapshots let a driver enforce inherited total
            %% deadlines while waiting for coordinator admission/configuration.
            {ok, #{
                coordinator => Pid,
                context => Context,
                overrides => maps:with([timeout, total_timeout_ms, webhook_secret], Config)
            }};
        {error, Reason} ->
            call_error(new, Reason);
        _ ->
            internal_error(new, unexpected_exit)
    catch
        exit:Reason -> call_error(new, Reason)
    end.

%% Merge overrides into a new view without mutating the shared context.
-spec derive(client(), normalized_options(), boolean()) -> {ok, client()} | failure().
derive(#{context := Context, overrides := Parent} = Client, Options, ResetWS) when is_map(Parent) ->
    case call(Client, {config, Context, Parent}, with_options) of
        #{api_key := _} = Config ->
            case derived_options(Config, Options) of
                {ok, Overrides} ->
                    Effective =
                        case ResetWS of
                            true -> Overrides#{websocket_base_url => null};
                            false -> Overrides
                        end,
                    {ok, Client#{overrides := maps:merge(Parent, Effective)}};
                Error ->
                    Error
            end;
        Error ->
            Error
    end;
derive(_, _, _) ->
    invalid_handle().

%% Validate copy options and determine the effective routing policy.
-spec derived_options(config(), normalized_options()) -> {ok, normalized_options()} | failure().
derived_options(#{base_url := <<"http://", _/binary>>} = Config, Options) ->
    http_options(Config, Options);
derived_options(_, #{base_url := <<"http://", _/binary>>}) ->
    failure(invalid_argument, <<"Create a separate client for HTTP">>);
derived_options(Config, Options0) ->
    case routing_copy(Config, Options0) of
        {ok, Options} ->
            case maps:get(provider, Options, maps:get(provider, Config, null)) of
                null -> workload_copy_or_ordinary(Config, Options);
                Provider -> provider_copy(Config, Options#{provider => Provider})
            end;
        Error ->
            Error
    end.

%% Resolve endpoint and residency changes on a copied view.
-spec routing_copy(config(), normalized_options()) -> {ok, normalized_options()} | failure().
routing_copy(Config, Options) ->
    Old = maps:get(workload_identity, Config, null),
    Next =
        case {maps:get(workload_identity, Options, null), maps:get(api_key, Options, null)} of
            {null, null} -> Old;
            {null, _} -> null;
            {Identity, _} -> Identity
        end,
    Changed = openai_x509:is_identity(Old) =/= openai_x509:is_identity(Next),
    Routing = maps:get(routing, Config, #{default => false, residency => null}),
    Explicit =
        case maps:get(base_url, Options, null) of
            null -> false;
            _ -> true
        end,
    Region = maps:get(residency, maps:get(routing, Options, Routing), null),
    try
        case {maps:is_key(routing, Options), Changed, Explicit, Region} of
            {true, _, _, _} ->
                URL = residency_url(Region, Next),
                {ok, Options#{base_url => URL, routing => #{default => false, residency => Region}}};
            {false, true, false, SelectedRegion} when SelectedRegion =/= null ->
                {ok, Options#{
                    base_url => residency_url(SelectedRegion, Next),
                    routing => Routing,
                    websocket_base_url => null
                }};
            {false, true, false, null} ->
                case maps:get(default, Routing) of
                    true -> base_url((maps:remove(base_url, Options))#{workload_identity => Next});
                    false -> {ok, Options#{routing => Routing}}
                end;
            {false, true, true, null} ->
                case {maps:get(base_url, Options), maps:get(default, Routing)} of
                    {<<>>, true} ->
                        base_url((maps:remove(base_url, Options))#{workload_identity => Next});
                    _ ->
                        {ok, Options#{routing => #{default => false, residency => null}}}
                end;
            {false, _, true, _} ->
                {ok, Options#{routing => #{default => false, residency => null}}};
            _ ->
                {ok, Options#{routing => Routing}}
        end
    catch
        _:_ -> failure(invalid_argument, <<"Unsupported X.509 residency">>)
    end.

%% Select workload identity or ordinary credential inheritance.
-spec workload_copy_or_ordinary(config(), normalized_options()) ->
    {ok, normalized_options()} | failure().
workload_copy_or_ordinary(Config, Options) ->
    Explicit = maps:get(workload_identity, Options, null),
    Next =
        case {Explicit, maps:get(api_key, Options, null)} of
            {null, Key} when Key =/= null -> null;
            {null, _} -> maps:get(workload_identity, Config, null);
            {Identity, _} -> Identity
        end,
    case Next of
        null ->
            case ordinary_derived_options(Config, workload_transition(Config, Options)) of
                {ok, New} -> {ok, New#{workload_identity => null, auth_source => #{}}};
                Error -> Error
            end;
        _ ->
            workload_copy(Config, Options#{workload_identity => Next}, Explicit =:= null)
    end.

%% Check whether a copy switches authentication strategy.
-spec workload_transition(config(), normalized_options()) -> normalized_options().
workload_transition(#{workload_identity := Identity}, #{api_key := <<>>} = Options) when
    Identity =/= null
->
    Options#{api_key := ?WORKLOAD_TRANSITION_KEY};
workload_transition(_, Options) ->
    Options.

%% Construct a workload identity view without inheriting conflicting credentials.
-spec workload_copy(config(), normalized_options(), boolean()) ->
    {ok, normalized_options()} | failure().
workload_copy(Config, Options, Inherit) ->
    case workload_definition(Options) of
        {ok, Defined} ->
            Source =
                case Inherit of
                    true -> maps:get(auth_source, Config, maps:get(auth_source, Defined));
                    false -> maps:get(auth_source, Defined)
                end,
            case ordinary_derived_options(Config, Defined) of
                {ok, New} ->
                    {ok, New#{
                        api_key => null,
                        workload_identity => maps:get(workload_identity, Options),
                        auth_source => Source,
                        auth_view => make_ref()
                    }};
                Error ->
                    Error
            end;
        Error ->
            Error
    end.

%% Merge standard request defaults and explicit credential overrides.
-spec ordinary_derived_options(config(), normalized_options()) ->
    {ok, normalized_options()} | failure().
ordinary_derived_options(#{provider := Provider} = Config, Options) when Provider =/= null ->
    Inherited = maps:without(
        [
            provider,
            auth_view,
            api_key,
            admin_api_key,
            base_url,
            organization,
            project,
            default_headers
        ],
        Config
    ),
    credentials(maps:merge(Inherited, Options#{provider => null}));
ordinary_derived_options(Config, Options0) ->
    Inherited = maps:filter(
        fun(Key, Value) ->
            not ((Key =:= api_key orelse Key =:= base_url) andalso
                (Value =:= null orelse Value =:= <<>>))
        end,
        Options0
    ),
    Options = websocket_option(Config, Inherited),
    case webhook_option(Config, Options) of
        {ok, WithSecret} ->
            case admin_option(Config, WithSecret) of
                {ok, WithAdmin} -> identity_options(Config, WithAdmin);
                Error -> Error
            end;
        Error ->
            Error
    end.

%% Resolve WebSocket settings after endpoint changes.
-spec websocket_option(config(), normalized_options()) -> normalized_options().
websocket_option(Config, #{websocket_base_url := Given} = Options) when
    Given =:= null; Given =:= <<>>
->
    Options#{websocket_base_url => maps:get(websocket_base_url, Config, null)};
websocket_option(_, Options) ->
    Options.

%% Like Python copy: empty/None inherits, then an effective None re-reads env.
-spec webhook_option(normalized_options(), normalized_options()) ->
    {ok, normalized_options()} | failure().
webhook_option(Existing, Options) ->
    Given = maps:get(webhook_secret, Options, null),
    Inherited =
        case Given of
            null -> maps:get(webhook_secret, Existing, null);
            <<>> when map_size(Existing) > 0 -> maps:get(webhook_secret, Existing, null);
            _ -> Given
        end,
    Value =
        case Inherited of
            null ->
                case os:getenv("OPENAI_WEBHOOK_SECRET") of
                    false -> null;
                    Env -> unicode:characters_to_binary(Env)
                end;
            _ ->
                Inherited
        end,
    case valid_option(webhook_secret, Value) of
        true -> {ok, Options#{webhook_secret => Value}};
        false -> failure(invalid_argument, <<"Invalid webhook secret value">>)
    end.

%% Constructor None/env; copy uses `given or inherited`, then None/env again.
-spec admin_option(normalized_options(), normalized_options()) ->
    {ok, normalized_options()} | failure().
admin_option(Existing, Options) ->
    Given = maps:get(admin_api_key, Options, null),
    Inherited =
        case Given of
            null -> maps:get(admin_api_key, Existing, null);
            <<>> when map_size(Existing) > 0 -> maps:get(admin_api_key, Existing, null);
            _ -> Given
        end,
    Value =
        case Inherited of
            null ->
                case os:getenv("OPENAI_ADMIN_KEY") of
                    false -> null;
                    Env -> unicode:characters_to_binary(Env)
                end;
            _ ->
                Inherited
        end,
    case valid_option(admin_api_key, Value) of
        true -> {ok, Options#{admin_api_key => Value}};
        false -> failure(invalid_argument, <<"Invalid admin credential value">>)
    end.

%% Send a monitored coordinator call and normalize process exits.
-spec call(client(), request(), operation()) -> reply().
call(#{coordinator := Pid, context := Context, overrides := Overrides}, Request, Operation) when
    is_pid(Pid), node(Pid) =:= node(), is_reference(Context), is_map(Overrides)
->
    try
        gen_server:call(Pid, Request, call_timeout())
    catch
        exit:Reason -> call_error(Operation, Reason)
    end;
call(_, _, _) ->
    invalid_handle().

%% Interpret the coordinator’s close reply within the remaining budget.
-spec close_result(reply(), close_wait()) -> ok | failure().
close_result(closing, #{
    client_pid := Pid, monitor := Monitor, context_ref := Context, wait_budget_ms := Wait
}) ->
    await_closed(
        #{client_pid => Pid, monitor => Monitor, context_ref => Context, wait_budget_ms => Wait},
        closing
    );
close_result({error, #{kind := closed}}, #{
    client_pid := Pid, monitor := Monitor, context_ref := Context, wait_budget_ms := Wait
}) ->
    await_closed(
        #{client_pid => Pid, monitor => Monitor, context_ref => Context, wait_budget_ms => Wait},
        unconfirmed
    );
close_result({error, #{kind := timeout}}, #{
    client_pid := Pid, monitor := Monitor, context_ref := Context, wait_budget_ms := _Wait
}) ->
    receive
        {'DOWN', Monitor, process, Pid, Reason} -> down_result(Reason, Context)
    after 0 -> close_timeout(acceptance, unconfirmed)
    end;
close_result({error, _} = Error, #{
    client_pid := _, monitor := _, context_ref := _, wait_budget_ms := _
}) ->
    Error.

%% Wait for confirmed coordinator exit.
-spec await_closed(close_wait(), unconfirmed | closing) ->
    ok | close_wait_failure().
await_closed(
    #{client_pid := Pid, monitor := Monitor, context_ref := Context, wait_budget_ms := Wait}, State
) ->
    receive
        {'DOWN', Monitor, process, Pid, Reason} -> down_result(Reason, Context)
    after Wait -> close_timeout(termination, State)
    end.

%% Classify termination according to the outstanding operation.
-spec down_result(term(), reference()) -> ok | failure().
down_result({shutdown, {client_closed, Context}}, Context) ->
    ok;
down_result(noproc, _) ->
    ok;
down_result(normal, _) ->
    interrupted_close();
down_result(shutdown, _) ->
    interrupted_close();
down_result({shutdown, _}, _) ->
    interrupted_close();
down_result(Reason, _) ->
    internal_error(close, Reason).

%% Report an interrupted shutdown without claiming successful cleanup.
-spec interrupted_close() -> {error, #{kind := closed, message := binary()}}.
interrupted_close() ->
    failure(closed, <<"Context stopped before resource cleanup was confirmed">>).

%% Report unconfirmed closure when the bounded wait expires.
-spec close_timeout(acceptance | termination, closing | unconfirmed) -> close_wait_failure().
close_timeout(Phase, State) ->
    {error, #{
        kind => timeout,
        message => <<"Client termination has not been confirmed">>,
        operation => close,
        phase => Phase,
        close_state => State
    }}.

%% Match expected OTP failure shapes explicitly; never turn every exit into closed.
-spec call_error(operation(), term()) -> call_failure().
call_error(Operation, {Reason, {gen_server, call, _}}) ->
    call_error(Operation, Reason);
call_error(Operation, noproc) ->
    unavailable(Operation);
call_error(Operation, normal) ->
    unavailable(Operation);
call_error(Operation, shutdown) ->
    unavailable(Operation);
call_error(Operation, {shutdown, _}) ->
    unavailable(Operation);
call_error(new, timeout) ->
    {error, #{
        kind => timeout,
        message => <<"Client initialization timed out">>,
        operation => new,
        phase => startup
    }};
call_error(Operation, timeout) ->
    {error, #{
        kind => timeout,
        message => <<"Client operation was not confirmed">>,
        operation => Operation
    }};
call_error(Operation, Reason) ->
    internal_error(Operation, Reason).

%% Distinguish a closed context from an unavailable operation.
-spec unavailable(operation()) ->
    {error, #{kind := closed | application_not_started, message := binary()}}.
unavailable(new) ->
    failure(application_not_started, <<"The openai application is not running">>);
unavailable(_) ->
    closed().

%% Build a sanitized coordinator fault without callback arguments.
-spec internal_error(operation(), term()) ->
    {error, #{
        kind := client_start_failed | internal_error,
        operation := operation(),
        cause := diagnostic(),
        message := nonempty_binary()
    }}.
internal_error(new, Reason) ->
    {error, #{
        kind => client_start_failed,
        message => <<"Client initialization failed">>,
        operation => new,
        cause => diagnostic(Reason)
    }};
internal_error(Operation, Reason) ->
    {error, #{
        kind => internal_error,
        message => <<"Unexpected coordinator failure">>,
        operation => Operation,
        cause => diagnostic(Reason)
    }}.

%% Reduce exception details to safe diagnostic fields.
-spec diagnostic(term()) -> diagnostic().
diagnostic({Reason, Stack}) when is_list(Stack) ->
    #{tag => fault_tag(Reason), stack => [frame(Frame) || Frame <- Stack, is_frame(Frame)]};
diagnostic(Reason) ->
    #{tag => fault_tag(Reason), stack => []}.

%% Recognize stack frames eligible for diagnostic output.
-spec is_frame(term()) -> boolean().
is_frame({Module, Function, Arity, _}) when is_atom(Module), is_atom(Function), is_integer(Arity) ->
    Arity >= 0 andalso Arity =< 255;
is_frame({Module, Function, Arity, _}) when is_atom(Module), is_atom(Function), is_list(Arity) ->
    true;
is_frame(_) ->
    false.

%% Keep module, function and arity without exposing argument values.
-spec frame({module(), atom(), arity() | [term()], [term()]}) -> mfa().
frame({Module, Function, Arity, _}) when is_integer(Arity) ->
    {Module, Function, Arity};
frame({Module, Function, Arity, _}) ->
    {Module, Function, length(Arity)}.

%% Classify a failure without retaining arbitrary exception data.
-spec fault_tag(term()) -> fault_tag().
fault_tag({Tag, _}) ->
    fault_tag(Tag);
fault_tag(Tag) ->
    case
        lists:member(Tag, [
            badarg,
            badmatch,
            badarith,
            case_clause,
            function_clause,
            undef,
            bad_return_value,
            killed
        ])
    of
        true -> Tag;
        false -> unexpected_exit
    end.

%% Normalize constructor options before starting any process.
-spec options(options()) -> {ok, normalized_options()} | failure().
%% Presence matters: explicit base_url=null conflicts too; undefined is absent.
options(#{data_residency := Region, base_url := Base}) when
    Region =/= null, Region =/= undefined, Base =/= undefined
->
    failure(invalid_argument, <<"data_residency and base_url are mutually exclusive">>);
options(#{data_residency := Region, websocket_base_url := WS}) when
    Region =/= null, Region =/= undefined, WS =/= null, WS =/= undefined
->
    failure(invalid_argument, <<"data_residency and websocket_base_url are mutually exclusive">>);
options(Options) when is_map(Options) ->
    case maps:fold(fun option/3, {ok, #{}}, Options) of
        {ok, Normalized} ->
            Filtered = maps:filter(
                fun(Key, Value) ->
                    Value =/= undefined andalso
                        not (Value =:= null andalso
                            lists:member(Key, [
                                default_headers,
                                set_default_headers,
                                default_query,
                                set_default_query
                            ]))
                end,
                Normalized
            ),
            case
                {
                    maps:is_key(default_headers, Filtered) andalso
                        maps:is_key(set_default_headers, Filtered),
                    maps:is_key(default_query, Filtered) andalso
                        maps:is_key(set_default_query, Filtered)
                }
            of
                {true, _} ->
                    failure(
                        invalid_argument,
                        <<"default_headers and set_default_headers are mutually exclusive">>
                    );
                {_, true} ->
                    failure(
                        invalid_argument,
                        <<"default_query and set_default_query are mutually exclusive">>
                    );
                {false, false} ->
                    {ok, residency_options(Filtered)}
            end;
        Error ->
            Error
    end;
options(_) ->
    failure(invalid_argument, <<"Options must be a map">>).

%% Validate one supplied setting before adding it to the configuration.
-spec option(atom(), term(), {ok, normalized_options()} | failure()) ->
    {ok, normalized_options()} | failure().
option(_, _, {error, _} = Error) ->
    Error;
option(Key, Value, {ok, Acc}) when
    Key =:= timeout;
    Key =:= provider;
    Key =:= workload_identity;
    Key =:= total_timeout_ms;
    Key =:= api_key;
    Key =:= admin_api_key;
    Key =:= webhook_secret;
    Key =:= websocket_base_url;
    Key =:= base_url;
    Key =:= data_residency;
    Key =:= organization;
    Key =:= project;
    Key =:= default_headers;
    Key =:= set_default_headers;
    Key =:= default_query;
    Key =:= set_default_query;
    Key =:= follow_redirects;
    Key =:= max_redirects;
    Key =:= max_retries;
    Key =:= tls;
    Key =:= trust_env;
    Key =:= protocols;
    Key =:= event_hooks;
    Key =:= on_retry;
    Key =:= on_call_finished;
    Key =:= http_client;
    Key =:= proxy;
    Key =:= proxy_resolver;
    Key =:= transport_limits
->
    case valid_option(Key, Value) of
        true ->
            Normalized =
                case {Key, Value} of
                    {protocols, List} when is_list(List) ->
                        [Protocol || Protocol <- [http2, http], lists:member(Protocol, List)];
                    _ ->
                        Value
                end,
            {ok, Acc#{Key => Normalized}};
        false ->
            failure(invalid_argument, <<"Invalid Client option value">>)
    end;
option(_, _, _) ->
    failure(unsupported_option, <<"Unsupported Client option">>).

%% Check the accepted value domain for a specific client setting.
-spec valid_option(atom(), term()) -> boolean().
valid_option(_, undefined) ->
    true;
valid_option(provider, null) ->
    true;
valid_option(provider, Provider) ->
    case openai_providers:definition(Provider) of
        {ok, _} -> true;
        _ -> false
    end;
valid_option(workload_identity, null) ->
    true;
valid_option(workload_identity, Identity) when is_map(Identity) ->
    case openai_auth:source(Identity, #{}) of
        {ok, #{kind := native_google}} -> false;
        {ok, _} -> true;
        _ -> false
    end;
valid_option(workload_identity, Auth) ->
    case openai_auth:borrowed(Auth) of
        {ok, _, _, #{kind := native_google}} -> false;
        {ok, _, _, _} -> true;
        _ -> false
    end;
valid_option(transport_limits, Value) ->
    case openai_limits:normalize(Value) of
        {ok, _} -> true;
        _ -> false
    end;
valid_option(timeout, Value) ->
    openai_timeout:valid(Value);
valid_option(total_timeout_ms, Value) ->
    openai_timeout:valid_duration(Value);
valid_option(Key, Value) when Key =:= on_retry; Key =:= on_call_finished ->
    Value =:= null orelse is_function(Value, 1);
valid_option(event_hooks, Value) ->
    openai_hooks:valid(Value);
valid_option(protocols, List) when is_list(List), List =/= [] ->
    length(List) =:= length(lists:usort(List)) andalso
        lists:all(fun(Protocol) -> Protocol =:= http orelse Protocol =:= http2 end, List);
valid_option(protocols, _) ->
    false;
valid_option(Key, Value) when Key =:= follow_redirects; Key =:= trust_env ->
    is_boolean(Value);
valid_option(Key, Value) when Key =:= max_redirects; Key =:= max_retries ->
    is_integer(Value) andalso Value >= 0;
valid_option(tls, Value) ->
    openai_tls:valid(Value);
valid_option(proxy_resolver, Value) ->
    Value =:= null orelse is_function(Value, 1);
valid_option(http_client, Value) ->
    openai_adapter_worker:valid(Value);
valid_option(proxy, Value) ->
    valid_proxy(Value);
valid_option(admin_api_key, null) ->
    true;
valid_option(admin_api_key, Value) ->
    utf8(Value) andalso binary:match(Value, [<<0>>, <<"\r">>, <<"\n">>]) =:= nomatch;
valid_option(webhook_secret, null) ->
    true;
valid_option(webhook_secret, Value) ->
    utf8(Value);
valid_option(websocket_base_url, Value) ->
    openai_ws_request:valid_url(Value);
valid_option(api_key, Value) when is_function(Value, 0) ->
    true;
valid_option(api_key, null) ->
    true;
valid_option(api_key, Value) ->
    utf8(Value) andalso
        binary:match(Value, [<<0>>, <<"\r">>, <<"\n">>]) =:= nomatch;
valid_option(base_url, Value) when Value =:= null; Value =:= <<>> ->
    true;
valid_option(base_url, Value) ->
    utf8(Value) andalso valid_url(Value);
valid_option(data_residency, null) ->
    true;
valid_option(data_residency, Value) ->
    lists:member(Value, [<<"global">>, <<"us">>, <<"eu">>, <<"ae">>, <<"au">>, <<"in">>, <<"jp">>]);
valid_option(Key, Value) when
    (Key =:= organization orelse Key =:= project) andalso (Value =:= null orelse Value =:= omit)
->
    true;
valid_option(Key, Value) when Key =:= organization; Key =:= project ->
    utf8(Value) andalso binary:match(Value, [<<0>>, <<"\r">>, <<"\n">>]) =:= nomatch;
valid_option(Key, null) when
    Key =:= default_headers;
    Key =:= set_default_headers;
    Key =:= default_query;
    Key =:= set_default_query
->
    true;
valid_option(Key, Value) when Key =:= default_headers; Key =:= set_default_headers ->
    openai_request:validate_headers(Value) =:= ok;
valid_option(Key, Value) when Key =:= default_query; Key =:= set_default_query ->
    is_map(Value) andalso openai_request:validate_query(Value) =:= ok.

%% Require complete UTF-8 input for textual configuration.
-spec utf8(term()) -> boolean().
utf8(Value) when is_binary(Value) ->
    unicode:characters_to_binary(Value, utf8, utf8) =:= Value;
utf8(_) ->
    false.

%% Validate the endpoint before transport resolution.
-spec valid_url(term()) -> boolean().
valid_url(Value) ->
    try uri_string:parse(Value) of
        #{scheme := Scheme, host := Host} = Uri ->
            ValidPort =
                case maps:find(port, Uri) of
                    error -> true;
                    {ok, Port} -> is_integer(Port) andalso Port > 0 andalso Port =< 65535
                end,
            (string:lowercase(Scheme) =:= <<"https">> orelse
                (Scheme =:= <<"http">> andalso binary:match(Value, <<"http://">>) =:= {0, 7} andalso
                    binary:match(Host, <<"%">>) =:= nomatch)) andalso byte_size(Host) > 0 andalso
                ValidPort andalso
                not lists:any(
                    fun(Key) ->
                        maps:is_key(Key, Uri)
                    end,
                    [userinfo, query, fragment]
                );
        _ ->
            false
    catch
        error:_ -> false
    end.

%% Resolve only HTTP routing; no persistent region state or residency header.
-spec residency_options(normalized_options()) -> normalized_options().
residency_options(Options) ->
    Clean = maps:remove(data_residency, Options),
    case maps:get(data_residency, Options, null) of
        null ->
            Clean;
        <<"global">> ->
            Clean#{
                base_url => <<"https://api.openai.com/v1">>,
                websocket_base_url => null,
                routing => #{default => false, residency => <<"global">>}
            };
        Region ->
            Clean#{
                base_url => <<"https://", Region/binary, ".api.openai.com/v1">>,
                websocket_base_url => null,
                routing => #{default => false, residency => Region}
            }
    end.

%% Resolve the service URL from the selected data residency.
-spec residency_url(null | binary(), openai_auth:identity() | openai_auth:auth() | null) ->
    nonempty_binary().
residency_url(Region, Identity) ->
    case openai_x509:is_identity(Identity) of
        true -> openai_x509:base_url(Region);
        false when Region =:= <<"global">> -> <<"https://api.openai.com/v1">>;
        false -> <<"https://", Region/binary, ".api.openai.com/v1">>
    end.

%% Select an authentication strategy after processing explicit and environment values.
-spec credentials(normalized_options()) -> {ok, config()} | failure().
credentials(#{base_url := <<"http://", _/binary>>} = Options) ->
    http_options(#{}, Options);
credentials(#{provider := Provider} = Options) when Provider =/= null ->
    provider_new(Options);
credentials(#{workload_identity := Identity} = Options) when Identity =/= null ->
    case workload_definition(Options) of
        {ok, Defined} ->
            case admin_option(#{}, Defined) of
                {ok, WithAdmin} ->
                    case base_url(WithAdmin) of
                        {ok, Config} -> identity_options(#{}, Config);
                        Error -> Error
                    end;
                Error ->
                    Error
            end;
        Error ->
            Error
    end;
credentials(#{api_key := null} = Options) ->
    environment_credentials(os:getenv("OPENAI_API_KEY"), Options);
credentials(#{api_key := _} = Options) ->
    admin_credentials(Options);
credentials(Options) ->
    environment_credentials(os:getenv("OPENAI_API_KEY"), Options).

%% Validate a workload identity definition and its provider.
-spec workload_definition(normalized_options()) -> {ok, normalized_options()} | failure().
workload_definition(#{workload_identity := Identity} = Options) ->
    case maps:get(api_key, Options, null) of
        null ->
            Definition = workload_source(Identity),
            case Definition of
                {ok, Source} ->
                    {ok, Options#{api_key => null, auth_view => make_ref(), auth_source => Source}};
                Error ->
                    Error
            end;
        _ ->
            failure(invalid_argument, <<"api_key and workload_identity are mutually exclusive">>)
    end.

%% Extract the subject source used by the credential exchange.
-spec workload_source(openai_auth:identity() | openai_auth:auth()) -> {ok, map()} | failure().
workload_source(Identity) when is_map(Identity) ->
    openai_auth:source(Identity, #{});
workload_source(Auth) ->
    case openai_auth:borrowed(Auth) of
        {ok, _, _, #{kind := native_google}} ->
            failure(invalid_argument, <<"Google Auth belongs to provider credentials">>);
        {ok, _, _, #{kind := x509}} ->
            {ok, #{borrowed => Auth, kind => x509}};
        {ok, _, _, _} ->
            {ok, #{borrowed => Auth}};
        Error ->
            Error
    end.

%% Resolve provider authentication for a new client.
-spec provider_new(normalized_options()) -> {ok, config()} | failure().
provider_new(Options) ->
    case provider_config(Options) of
        {ok, Config} -> client_headers(#{}, Config);
        Error -> Error
    end.

%% Inherit provider configuration except where explicitly overridden.
-spec provider_copy(config(), normalized_options()) -> {ok, normalized_options()} | failure().
provider_copy(Config, Options) ->
    case provider_config(Options) of
        {ok, Normalized} ->
            Changed = maps:get(provider, Config, null) =/= maps:get(provider, Options),
            Inherited =
                case Changed of
                    true -> maps:without([default_headers, organization, project], Config);
                    false -> Config
                end,
            case webhook_option(Config, Normalized) of
                {ok, WithSecret} ->
                    Defaults = #{
                        organization => maps:get(organization, Inherited, null),
                        project => maps:get(project, Inherited, null),
                        default_headers => []
                    },
                    Given = maps:merge(Defaults, WithSecret),
                    IdentityOptions = lists:foldl(
                        fun(Key, Acc) ->
                            Value = maps:get(Key, Acc, null),
                            case lists:member(Value, [null, omit, <<>>]) of
                                true -> Acc#{Key => maps:get(Key, Inherited, null)};
                                false -> Acc
                            end
                        end,
                        Given,
                        [organization, project]
                    ),
                    client_headers(Inherited, IdentityOptions);
                Error ->
                    Error
            end;
        Error ->
            Error
    end.

%% Validate the provider definition before attaching it to a view.
-spec provider_config(normalized_options()) -> {ok, normalized_options()} | failure().
provider_config(#{provider := Provider} = Options) ->
    Conflicts = [
        Key
     || Key <- [api_key, admin_api_key, base_url, workload_identity],
        maps:get(Key, Options, null) =/= null
    ],
    case Conflicts of
        [] -> configure_provider(Options, Provider);
        _ -> failure(invalid_argument, <<"Provider conflicts with account routing or credentials">>)
    end.

%% Populate the effective provider route and authentication fields.
-spec configure_provider(normalized_options(), openai_providers:provider()) ->
    {ok, normalized_options()} | failure().
configure_provider(Options, Provider) ->
    case openai_providers:configure(Provider) of
        {ok, #{base_url := URL} = Runtime} when is_binary(URL) ->
            {ok, Options#{
                api_key => null,
                admin_api_key => null,
                base_url => URL,
                auth_view => make_ref(),
                workload_identity => null,
                auth_source => #{},
                provider_runtime => Runtime
            }};
        {ok, _} ->
            failure(unsupported_option, <<"Provider region discovery is not available">>);
        Error ->
            Error
    end.

%% Resolve administrative credentials separately from ordinary API keys.
-spec admin_credentials(normalized_options()) -> {ok, config()} | failure().
admin_credentials(Options) ->
    case admin_option(#{}, Options) of
        {ok, WithAdmin} -> checked_credentials(WithAdmin);
        Error -> Error
    end.

%% Reject conflicting credential sources before starting a context.
-spec checked_credentials(normalized_options()) -> {ok, normalized_options()} | failure().
checked_credentials(#{api_key := null, admin_api_key := null}) ->
    failure(missing_credentials, <<"Set api_key/admin_api_key or their environment variables">>);
checked_credentials(#{api_key := <<>>, admin_api_key := null}) ->
    failure(missing_credentials, <<"Set api_key/admin_api_key or their environment variables">>);
checked_credentials(Options) ->
    case base_url(Options) of
        {ok, Config} -> identity_options(#{}, Config);
        Error -> Error
    end.

%% Resolve the configured endpoint and service default.
-spec base_url(normalized_options()) -> {ok, normalized_options()} | failure().
base_url(#{base_url := null} = Options) ->
    base_url(maps:remove(base_url, Options));
base_url(#{base_url := <<>>}) ->
    failure(invalid_argument, <<"Invalid base_url value">>);
base_url(#{base_url := _} = Options) ->
    case maps:get(routing, Options, #{default => false, residency => null}) of
        #{residency := Region} = Routing when Region =/= null ->
            try
                {ok, Options#{
                    base_url := residency_url(Region, maps:get(workload_identity, Options, null)),
                    routing => Routing
                }}
            catch
                _:_ -> failure(invalid_argument, <<"Unsupported X.509 residency">>)
            end;
        Routing ->
            {ok, Options#{routing => Routing}}
    end;
base_url(Options) ->
    case os:getenv("OPENAI_BASE_URL") of
        false ->
            URL =
                case openai_x509:is_identity(maps:get(workload_identity, Options, null)) of
                    true -> openai_x509:base_url(null);
                    false -> <<"https://api.openai.com/v1">>
                end,
            {ok, Options#{base_url => URL, routing => #{default => true, residency => null}}};
        Env ->
            URL = unicode:characters_to_binary(Env),
            case
                URL =/= <<>> andalso valid_option(base_url, URL) andalso
                    string:lowercase(maps:get(scheme, uri_string:parse(URL))) =:= <<"https">>
            of
                true ->
                    {ok, Options#{
                        base_url => URL, routing => #{default => false, residency => null}
                    }};
                false ->
                    failure(invalid_argument, <<"Invalid OPENAI_BASE_URL value">>)
            end
    end.

%% Both Python identity options use `given or inherited`, then None/env fallback.
-spec identity_options(normalized_options(), normalized_options()) ->
    {ok, normalized_options()} | failure().
identity_options(Existing, Options) ->
    case identity_option(organization, "OPENAI_ORG_ID", Existing, Options) of
        {ok, WithOrganization} ->
            case identity_option(project, "OPENAI_PROJECT_ID", Existing, WithOrganization) of
                {ok, WithProject} -> client_headers(Existing, WithProject);
                Error -> Error
            end;
        Error ->
            Error
    end.

%% Apply explicit identity settings before environment fallbacks.
-spec identity_option(organization | project, string(), normalized_options(), normalized_options()) ->
    {ok, normalized_options()} | failure().
identity_option(Key, Environment, Existing, Options) ->
    Given = maps:get(Key, Options, null),
    Value =
        case
            map_size(Existing) > 0 andalso
                (Given =:= null orelse Given =:= omit orelse Given =:= <<>>)
        of
            true -> maps:get(Key, Existing, null);
            false -> Given
        end,
    Resolved =
        case Value of
            null ->
                case os:getenv(Environment) of
                    false -> null;
                    Env -> unicode:characters_to_binary(Env)
                end;
            _ ->
                Value
        end,
    case Resolved of
        null ->
            {ok, maps:remove(Key, Options)};
        _ ->
            case valid_option(Key, Resolved) of
                true -> {ok, Options#{Key => Resolved}};
                false -> failure(invalid_argument, <<"Invalid organization or project value">>)
            end
    end.

%% Plaintext clients use explicit credentials and a fixed endpoint. Never
%% resolve ambient keys, organization, headers or proxy settings on copies.
-spec http_options(normalized_options(), normalized_options()) ->
    {ok, normalized_options()} | failure().
http_options(Existing, Options) ->
    Effective = maps:merge(Existing, Options),
    Key = maps:get(api_key, Effective, null),
    URL = maps:get(base_url, Effective),
    Allowed =
        is_binary(Key) andalso Key =/= <<>> andalso
            maps:get(base_url, Existing, URL) =:= URL andalso
            maps:get(protocols, Effective, [http]) =:= [http] andalso
            maps:get(tls, Effective, #{}) =:= #{} andalso
            maps:get(trust_env, Effective, false) =:= false andalso
            maps:get(residency, maps:get(routing, Effective, #{}), null) =:= null andalso
            lists:all(
                fun(Name) -> maps:get(Name, Effective, null) =:= null end,
                [
                    admin_api_key,
                    provider,
                    workload_identity,
                    websocket_base_url,
                    proxy,
                    proxy_resolver,
                    http_client
                ]
            ),
    case Allowed of
        true ->
            client_headers(Existing, Options#{
                trust_env => false,
                proxy => null,
                admin_api_key => null,
                routing => #{default => false, residency => null}
            });
        false ->
            failure(
                invalid_argument, <<"HTTP requires a dedicated direct client and explicit API key">>
            )
    end.

%% Python copy merges case-sensitive dictionaries before the final wire merge.
-spec client_headers(normalized_options(), normalized_options()) ->
    {ok, normalized_options()} | failure().
client_headers(Existing, Options) ->
    Environment =
        case
            {
                maps:get(base_url, Options, maps:get(base_url, Existing, null)),
                maps:get(provider, Options, maps:get(provider, Existing, null))
            }
        of
            {<<"http://", _/binary>>, _} -> {ok, []};
            {_, null} -> environment_headers();
            _ -> {ok, []}
        end,
    case Environment of
        {ok, Env0} ->
            Identity = maps:get(
                workload_identity, Options, maps:get(workload_identity, Existing, null)
            ),
            X509 = openai_x509:is_identity(Identity),
            Env =
                case X509 of
                    true ->
                        [
                            {Key, Value}
                         || {Key, Value} <- Env0, string:lowercase(Key) =/= <<"authorization">>
                        ];
                    false ->
                        Env0
                end,
            Previous =
                case
                    X509 andalso
                        not openai_x509:is_identity(maps:get(workload_identity, Existing, null))
                of
                    true ->
                        Ambient = maps:get(ambient_authorizations, Existing, []),
                        [
                            {Key, Value}
                         || {Key, Value} <- maps:get(default_headers, Existing, []),
                            not (string:lowercase(Key) =:= <<"authorization">> andalso
                                lists:member(Value, Ambient))
                        ];
                    false ->
                        maps:get(default_headers, Existing, [])
                end,
            Explicit =
                case maps:find(set_default_headers, Options) of
                    {ok, Replacement} ->
                        dictionary_headers([], Replacement);
                    error ->
                        dictionary_headers(
                            Previous,
                            maps:get(default_headers, Options, [])
                        )
                end,
            Headers = dictionary_headers(Env, Explicit),
            Clean0 = maps:remove(set_default_headers, Options),
            HasAuthorization = fun(Pairs) ->
                lists:any(
                    fun({Key, _}) ->
                        string:lowercase(Key) =:= <<"authorization">>
                    end,
                    Pairs
                )
            end,
            NewAmbient =
                case X509 orelse HasAuthorization(Explicit) of
                    true ->
                        [];
                    false ->
                        [
                            Value
                         || {Key, Value} <- Env, string:lowercase(Key) =:= <<"authorization">>
                        ]
                end,
            InheritedAmbient =
                case
                    HasAuthorization(
                        maps:get(
                            default_headers,
                            Options,
                            maps:get(set_default_headers, Options, [])
                        )
                    )
                of
                    true -> [];
                    false -> maps:get(ambient_authorizations, Existing, [])
                end,
            Clean = Clean0#{ambient_authorizations => lists:usort(NewAmbient ++ InheritedAmbient)},
            case
                Headers =/= [] orelse maps:is_key(default_headers, Existing) orelse
                    maps:is_key(default_headers, Options) orelse
                    maps:is_key(set_default_headers, Options)
            of
                true ->
                    transport_options(
                        Existing, client_query(Existing, Clean#{default_headers => Headers})
                    );
                false ->
                    transport_options(Existing, client_query(Existing, Clean))
            end;
        Error ->
            Error
    end.

%% Resolve default query values and explicit replacements.
-spec client_query(normalized_options(), normalized_options()) -> normalized_options().
client_query(Existing, Options) ->
    Query =
        case maps:find(set_default_query, Options) of
            {ok, Replacement} ->
                maps:filter(
                    fun(_, Value) ->
                        Value =/= undefined
                    end,
                    Replacement
                );
            error ->
                maps:merge(
                    maps:get(default_query, Existing, #{}),
                    maps:filter(
                        fun(_, Value) ->
                            Value =/= undefined
                        end,
                        maps:get(default_query, Options, #{})
                    )
                )
        end,
    Clean = maps:remove(set_default_query, Options),
    case
        maps:is_key(default_query, Existing) orelse maps:is_key(default_query, Options) orelse
            maps:is_key(set_default_query, Options)
    of
        true -> Clean#{default_query => Query};
        false -> Clean
    end.

%% Freeze TLS and proxy settings for the client view.
-spec transport_options(normalized_options(), normalized_options()) ->
    {ok, normalized_options()} | failure().
transport_options(Existing, #{http_client := _}) when map_size(Existing) > 0 ->
    failure(
        invalid_argument,
        <<"HTTP adapter belongs to the shared context and cannot be replaced by copy">>
    );
transport_options(Existing, Options) ->
    Defaults = #{
        follow_redirects => true,
        max_redirects => 20,
        tls => #{},
        trust_env => true,
        protocols => [http],
        proxy => null,
        http_client => null
    },
    Effective = maps:merge(maps:merge(Defaults, Existing), Options),
    Changed =
        map_size(Existing) =:= 0 orelse
            lists:any(
                fun(Key) ->
                    maps:is_key(Key, Options)
                end,
                [tls, trust_env, proxy, proxy_resolver, protocols, http_client]
            ),
    case
        {Changed,
            maps:get(protocols, Effective) =/= [http] andalso
                maps:get(http_client, Effective) =/= null}
    of
        {_, true} ->
            failure(
                unsupported_option,
                <<"The trusted HTTP adapter owns protocol selection; Gun HTTP/2 options cannot be combined with it">>
            );
        {false, false} ->
            {ok, Options};
        {true, false} ->
            Env = maps:get(trust_env, Effective),
            case
                {
                    openai_tls:resolve(maps:get(tls, Effective), Env),
                    resolve_proxy(maps:get(proxy, Effective), Env),
                    openai_proxy_routes:configure(Existing, Options, Effective)
                }
            of
                {{ok, TLS}, {ok, Proxy}, {ok, Routes}} ->
                    Base =
                        case map_size(Existing) of
                            0 -> Defaults;
                            _ -> #{}
                        end,
                    {ok, (maps:merge(Base, Options))#{
                        transport => #{
                            tls => TLS,
                            proxy => Proxy,
                            proxy_routes => Routes,
                            protocols => maps:get(protocols, Effective),
                            http_client => maps:get(http_client, Effective)
                        }
                    }};
                _ ->
                    failure(invalid_argument, <<"Invalid TLS or HTTPS proxy configuration">>)
            end
    end.

%% Equivalent to `openai_proxy:valid(Value)`.
-spec valid_proxy(term()) -> boolean().
valid_proxy(Value) ->
    openai_proxy:valid(Value).

%% Equivalent to `openai_proxy:resolve(Value, Env)`.
-spec resolve_proxy(proxy(), boolean()) ->
    {ok, null | openai_proxy:resolved()} | {error, invalid_proxy}.
resolve_proxy(Value, Env) ->
    openai_proxy:resolve(Value, Env).

%% Read configured environment header defaults.
-spec environment_headers() -> {ok, openai_request:headers()} | failure().
environment_headers() ->
    case os:getenv("OPENAI_CUSTOM_HEADERS") of
        false ->
            {ok, []};
        Value ->
            Lines = binary:split(unicode:characters_to_binary(Value), <<"\n">>, [global]),
            Headers = lists:filtermap(
                fun(Line) ->
                    case binary:split(Line, <<":">>) of
                        [Name, HeaderValue] ->
                            {true, {string:trim(Name), string:trim(HeaderValue)}};
                        _ ->
                            false
                    end
                end,
                Lines
            ),
            case openai_request:validate_headers(Headers) of
                ok -> {ok, dictionary_headers([], Headers)};
                _ -> failure(invalid_argument, <<"Invalid OPENAI_CUSTOM_HEADERS value">>)
            end
    end.

%% Normalize header dictionaries before merging ordered overrides.
-spec dictionary_headers(openai_request:headers(), openai_request:headers()) ->
    openai_request:headers().
dictionary_headers(Left, Right) ->
    lists:foldl(
        fun
            ({_, undefined}, Acc) ->
                Acc;
            ({Name, Value}, Acc) ->
                case lists:keymember(Name, 1, Acc) of
                    true -> lists:keyreplace(Name, 1, Acc, {Name, Value});
                    false -> Acc ++ [{Name, Value}]
                end
        end,
        [],
        Left ++ Right
    ).

%% Apply credential environment defaults only where permitted.
-spec environment_credentials(false | string(), normalized_options()) -> {ok, config()} | failure().
environment_credentials(false, Options) ->
    admin_credentials(Options#{api_key => null});
environment_credentials([], Options) ->
    admin_credentials(Options#{api_key => <<>>});
environment_credentials(Env, Options) ->
    Key = unicode:characters_to_binary(Env),
    case valid_option(api_key, Key) of
        true -> credentials(Options#{api_key => Key});
        false -> failure(invalid_argument, <<"Invalid OPENAI_API_KEY value">>)
    end.

%% Return a typed client error with a safe message.
-spec failure(Kind, Message) -> {error, #{kind := Kind, message := Message}} when
    Kind :: error_kind(), Message :: <<_:64, _:_*8>>.
failure(Kind, Message) ->
    {error, #{kind => Kind, message => Message}}.

%% Signal that the shared context has already closed.
-spec closed() -> {error, #{kind := closed, message := binary()}}.
closed() ->
    failure(closed, <<"The client context is closed or unavailable">>).

%% Reject a value that cannot identify a client context.
-spec invalid_handle() -> {error, #{kind := invalid_argument, message := binary()}}.
invalid_handle() ->
    failure(invalid_argument, <<"Invalid client handle">>).
