%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_admin_organization_webhooks).

-moduledoc "Organization webhook endpoints using admin credentials and the shared HTTP lifecycle. Creation and secret rotation never retry automatically.".

-export([
    create/2, create/3,
    retrieve/2, retrieve/3,
    update/3, update/4,
    list/1, list/2, list/3,
    delete/2, delete/3,
    rotate_secret/2, rotate_secret/3, rotate_secret/4,
    test/3, test/4
]).

-export_type([
    options/0,
    create_params/0,
    update_params/0,
    list_params/0,
    rotate_secret_params/0,
    test_params/0
]).

-doc """
Request overrides including response mode, timeouts and extra headers. Omitted settings inherit
client defaults where applicable.
""".
-type options() :: openai_request:resource_options().

-doc """
Request fields for the create operation, separate from transport settings. Supported keys
include `event_types`, `name`, `url`.
""".
-type create_params() :: #{
    event_types => [binary()] | omit | undefined,
    name => binary() | omit | undefined,
    url => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.

-doc "Request fields for the update operation, separate from transport settings.".
-type update_params() :: create_params().

-doc """
Request fields for the list operation, separate from transport settings. Supported keys include
`limit`, `order`.
""".
-type list_params() :: #{
    'after' => binary() | null | omit | undefined,
    limit => integer() | omit | undefined,
    order => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.

-doc """
Request fields for the rotate secret operation, separate from transport settings. Supported
keys include `keep_old_secret_active_for_24_hours`.
""".
-type rotate_secret_params() :: #{
    keep_old_secret_active_for_24_hours => boolean() | omit | undefined,
    binary() => openai_request:named_value()
}.

-doc """
Request fields for the test operation, separate from transport settings. Supported keys include
`event_type`.
""".
-type test_params() :: #{
    event_type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.

-doc """
Create an organization endpoint. Signing secrets are returned once; automatic retries are
disabled even when enabled on the Client. Equivalent to `create(Client, Params, #{})`.
""".
-spec create(openai:client(), create_params()) -> openai:result().
create(Client, Params) ->
    create(Client, Params, #{}).

-doc "Create a organization webhook using the supplied fields and transport overrides.".
-spec create(openai:client(), create_params(), options()) -> openai:result().
create(Client, Params, Options) ->
    request(Client, post, [], Params, Options, #{
        keys => [event_types, name, url],
        required => [event_types, name, url],
        schema => <<"openai.types.admin.organization.webhook_create_params:WebhookCreateParams">>,
        mode => admin_webhooks_create,
        no_retry => true
    }).

-doc """
Retrieve an organization webhook endpoint without its signing secret. Equivalent to
`retrieve(Client, EndpointID, #{})`.
""".
-spec retrieve(openai:client(), binary()) -> openai:result().
retrieve(Client, EndpointID) ->
    retrieve(Client, EndpointID, #{}).

-doc "Fetch the selected organization webhook using per-call request options.".
-spec retrieve(openai:client(), binary(), options()) -> openai:result().
retrieve(Client, EndpointID, Options) ->
    request(Client, get, [<<"/">>, #{id => EndpointID}], #{}, Options, #{
        mode => admin_webhooks_retrieve
    }).

-doc """
Update the supplied organization endpoint fields; omitted fields are preserved by the service.
Equivalent to `update(Client, EndpointID, Params, #{})`.
""".
-spec update(openai:client(), binary(), update_params()) -> openai:result().
update(Client, EndpointID, Params) ->
    update(Client, EndpointID, Params, #{}).

-doc "Apply the supplied changes to the selected organization webhook.".
-spec update(openai:client(), binary(), update_params(), options()) -> openai:result().
update(Client, EndpointID, Params, Options) ->
    request(Client, post, [<<"/">>, #{id => EndpointID}], Params, Options, #{
        keys => [event_types, name, url],
        schema => <<"openai.types.admin.organization.webhook_update_params:WebhookUpdateParams">>,
        mode => admin_webhooks_update
    }).

-doc """
List organization endpoints as a lazy cursor page; this call fetches only the first page.
Equivalent to `list(Client, #{})`.
""".
-spec list(openai:client()) -> openai_page:result().
list(Client) ->
    list(Client, #{}).

-doc "Equivalent to `list(Client, Params, #{})`.".
-spec list(openai:client(), list_params()) -> openai_page:result().
list(Client, Params) ->
    list(Client, Params, #{}).

-doc "Fetch the first page of organization webhooks without prefetching later pages.".
-spec list(openai:client(), list_params(), options()) -> openai_page:result().
list(Client, Params, Options) ->
    request(Client, get, [], Params, Options, #{
        keys => ['after', limit, order],
        query_keys => ['after', limit, order],
        schema => <<"openai.types.admin.organization.webhook_list_params:WebhookListParams">>,
        mode => admin_webhooks_list,
        page_kind => cursor
    }).

-doc "Delete an organization webhook endpoint. Equivalent to `delete(Client, EndpointID, #{})`.".
-spec delete(openai:client(), binary()) -> openai:result().
delete(Client, EndpointID) ->
    delete(Client, EndpointID, #{}).

-doc "Delete the selected organization webhook and return the service result.".
-spec delete(openai:client(), binary(), options()) -> openai:result().
delete(Client, EndpointID, Options) ->
    request(Client, delete, [<<"/">>, #{id => EndpointID}], #{}, Options, #{
        mode => admin_webhooks_delete
    }).

-doc """
Rotate the signing secret without automatic retries. Omission leaves the grace-period default
to the service. Equivalent to `rotate_secret(Client, EndpointID, #{})`.
""".
-spec rotate_secret(openai:client(), binary()) -> openai:result().
rotate_secret(Client, EndpointID) ->
    rotate_secret(Client, EndpointID, #{}).

-doc "Equivalent to `rotate_secret(Client, EndpointID, Params, #{})`.".
-spec rotate_secret(openai:client(), binary(), rotate_secret_params()) -> openai:result().
rotate_secret(Client, EndpointID, Params) ->
    rotate_secret(Client, EndpointID, Params, #{}).

-doc "Request a new signing secret for this endpoint using the supplied rotation settings.".
-spec rotate_secret(openai:client(), binary(), rotate_secret_params(), options()) ->
    openai:result().
rotate_secret(Client, EndpointID, Params, Options) ->
    request(Client, post, [<<"/">>, #{id => EndpointID}, <<"/rotate_secret">>], Params, Options, #{
        keys => [keep_old_secret_active_for_24_hours],
        schema =>
            <<"openai.types.admin.organization.webhook_rotate_secret_params:WebhookRotateSecretParams">>,
        mode => admin_webhooks_rotate_secret,
        no_retry => true
    }).

-doc """
Ask the service to send one synthetic event to this endpoint; no producer resource is created
by the SDK. Equivalent to `test(Client, EndpointID, Params, #{})`.
""".
-spec test(openai:client(), binary(), test_params()) -> openai:result().
test(Client, EndpointID, Params) ->
    test(Client, EndpointID, Params, #{}).

-doc "Request a synthetic webhook delivery for the selected event type.".
-spec test(openai:client(), binary(), test_params(), options()) -> openai:result().
test(Client, EndpointID, Params, Options) ->
    request(Client, post, [<<"/">>, #{id => EndpointID}, <<"/test">>], Params, Options, #{
        keys => [event_type],
        required => [event_type],
        schema => <<"openai.types.admin.organization.webhook_test_params:WebhookTestParams">>,
        mode => admin_webhooks_test
    }).

%% Build the organization webhooks route and dispatch with the operation’s authentication and
%% response mode.
-spec request(
    openai:client(),
    get | post | delete,
    [binary() | #{id := binary()}],
    create_params() | update_params() | list_params() | rotate_secret_params() | test_params(),
    options(),
    #{atom() => term()}
) -> openai:result() | openai_page:result().
request(Client, Method, Suffix, Params, Options, Descriptor) when is_map(Options) ->
    Defaults = #{
        method => Method,
        path => [<<"/organization/webhook_endpoints">> | Suffix],
        keys => [],
        required => [],
        schema => raw,
        page_kind => none,
        beta => false,
        security => #{admin_api_key_auth => true},
        query_keys => [],
        encoding => json
    },
    EffectiveOptions =
        case maps:get(no_retry, Descriptor, false) of
            true -> Options#{max_retries => 0};
            false -> Options
        end,
    openai_request:resource_call(
        Client, maps:merge(Defaults, maps:remove(no_retry, Descriptor)), Params, EffectiveOptions
    );
request(_, _, _, _, _, _) ->
    {error, #{kind => invalid_argument, message => <<"Invalid resource options">>}}.
