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

-type options() :: openai_request:resource_options().

-type create_params() :: #{
    event_types => [binary()] | omit | undefined,
    name => binary() | omit | undefined,
    url => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.

-type update_params() :: create_params().

-type list_params() :: #{
    'after' => binary() | null | omit | undefined,
    limit => integer() | omit | undefined,
    order => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.

-type rotate_secret_params() :: #{
    keep_old_secret_active_for_24_hours => boolean() | omit | undefined,
    binary() => openai_request:named_value()
}.

-type test_params() :: #{
    event_type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.

-doc "Create an organization endpoint. Signing secrets are returned once; automatic retries are disabled even when enabled on the Client.".
-spec create(openai:client(), create_params()) -> openai:result().
create(Client, Params) ->
    create(Client, Params, #{}).

-spec create(openai:client(), create_params(), options()) -> openai:result().
create(Client, Params, Options) ->
    request(Client, post, [], Params, Options, #{
        keys => [event_types, name, url],
        required => [event_types, name, url],
        schema => <<"openai.types.admin.organization.webhook_create_params:WebhookCreateParams">>,
        mode => admin_webhooks_create,
        no_retry => true
    }).

-doc "Retrieve an organization webhook endpoint without its signing secret.".
-spec retrieve(openai:client(), binary()) -> openai:result().
retrieve(Client, EndpointID) ->
    retrieve(Client, EndpointID, #{}).

-spec retrieve(openai:client(), binary(), options()) -> openai:result().
retrieve(Client, EndpointID, Options) ->
    request(Client, get, [<<"/">>, #{id => EndpointID}], #{}, Options, #{
        mode => admin_webhooks_retrieve
    }).

-doc "Update the supplied organization endpoint fields; omitted fields are preserved by the service.".
-spec update(openai:client(), binary(), update_params()) -> openai:result().
update(Client, EndpointID, Params) ->
    update(Client, EndpointID, Params, #{}).

-spec update(openai:client(), binary(), update_params(), options()) -> openai:result().
update(Client, EndpointID, Params, Options) ->
    request(Client, post, [<<"/">>, #{id => EndpointID}], Params, Options, #{
        keys => [event_types, name, url],
        schema => <<"openai.types.admin.organization.webhook_update_params:WebhookUpdateParams">>,
        mode => admin_webhooks_update
    }).

-doc "List organization endpoints as a lazy cursor page; this call fetches only the first page.".
-spec list(openai:client()) -> openai_page:result().
list(Client) ->
    list(Client, #{}).

-spec list(openai:client(), list_params()) -> openai_page:result().
list(Client, Params) ->
    list(Client, Params, #{}).

-spec list(openai:client(), list_params(), options()) -> openai_page:result().
list(Client, Params, Options) ->
    request(Client, get, [], Params, Options, #{
        keys => ['after', limit, order],
        query_keys => ['after', limit, order],
        schema => <<"openai.types.admin.organization.webhook_list_params:WebhookListParams">>,
        mode => admin_webhooks_list,
        page_kind => cursor
    }).

-doc "Delete an organization webhook endpoint.".
-spec delete(openai:client(), binary()) -> openai:result().
delete(Client, EndpointID) ->
    delete(Client, EndpointID, #{}).

-spec delete(openai:client(), binary(), options()) -> openai:result().
delete(Client, EndpointID, Options) ->
    request(Client, delete, [<<"/">>, #{id => EndpointID}], #{}, Options, #{
        mode => admin_webhooks_delete
    }).

-doc "Rotate the signing secret without automatic retries. Omission leaves the grace-period default to the service.".
-spec rotate_secret(openai:client(), binary()) -> openai:result().
rotate_secret(Client, EndpointID) ->
    rotate_secret(Client, EndpointID, #{}).

-spec rotate_secret(openai:client(), binary(), rotate_secret_params()) -> openai:result().
rotate_secret(Client, EndpointID, Params) ->
    rotate_secret(Client, EndpointID, Params, #{}).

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

-doc "Ask the service to send one synthetic event to this endpoint; no producer resource is created by the SDK.".
-spec test(openai:client(), binary(), test_params()) -> openai:result().
test(Client, EndpointID, Params) ->
    test(Client, EndpointID, Params, #{}).

-spec test(openai:client(), binary(), test_params(), options()) -> openai:result().
test(Client, EndpointID, Params, Options) ->
    request(Client, post, [<<"/">>, #{id => EndpointID}, <<"/test">>], Params, Options, #{
        keys => [event_type],
        required => [event_type],
        schema => <<"openai.types.admin.organization.webhook_test_params:WebhookTestParams">>,
        mode => admin_webhooks_test
    }).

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
