%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_admin_organization_certificates).

-moduledoc "Finite admin.organization.certificates resource API; immutable results over shared Client/Response/Page/Body/Stream. No remote rollback or extra lifecycle process.".

-export([
    activate/2, activate/3,
    create/2, create/3,
    deactivate/2, deactivate/3,
    delete/2, delete/3,
    list/2, list/3,
    retrieve/3, retrieve/4,
    update/3, update/4
]).

-export_type([
    options/0,
    activate_params/0,
    create_params/0,
    deactivate_params/0,
    list_params/0,
    retrieve_params/0,
    update_params/0
]).

-type options() :: openai_request:resource_options().

%% Required across atom/binary spellings: certificate_ids.
-type activate_params() :: #{
    certificate_ids => [binary()] | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Required across atom/binary spellings: certificate.
-type create_params() :: #{
    certificate => binary() | omit | undefined,
    name => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Required across atom/binary spellings: certificate_ids.
-type deactivate_params() :: #{
    certificate_ids => [binary()] | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["asc", "desc"]. Erlang specs express JSON strings as binary().
%% Required across atom/binary spellings: none.
-type list_params() :: #{
    'after' => binary() | omit | undefined,
    limit => integer() | omit | undefined,
    order => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["content"]. Erlang specs express JSON strings as binary().
%% Required across atom/binary spellings: none.
-type retrieve_params() :: #{
    include => [binary()] | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Required across atom/binary spellings: none.
-type update_params() :: #{
    name => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.

-spec activate(openai:client(), activate_params()) -> openai_page:result().
activate(Client, Params) ->
    activate(Client, Params, #{}).

-doc "POST /organization/certificates/activate; required Params certificate_ids; admin-only. Normal/raw/Body share existing lifecycle.".
-spec activate(openai:client(), activate_params(), options()) -> openai_page:result().
activate(Client, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => post,
            path => [<<"/organization/certificates/activate">>],
            keys => [certificate_ids],
            required => [certificate_ids],
            schema =>
                <<"openai.types.admin.organization.certificate_activate_params:CertificateActivateParams">>,
            mode => admin_certificates_activate,
            page_kind => single,
            beta => false,
            security => #{admin_api_key_auth => true},
            required_param_sets => [[certificate_ids]],
            query_keys => [],
            encoding => json
        },
        Params,
        Options
    ).

-spec create(openai:client(), create_params()) -> openai:result().
create(Client, Params) ->
    create(Client, Params, #{}).

-doc "POST /organization/certificates; required Params certificate; admin-only. Normal/raw/Body share existing lifecycle.".
-spec create(openai:client(), create_params(), options()) -> openai:result().
create(Client, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => post,
            path => [<<"/organization/certificates">>],
            keys => [certificate, name],
            required => [certificate],
            schema =>
                <<"openai.types.admin.organization.certificate_create_params:CertificateCreateParams">>,
            mode => admin_certificates_create,
            page_kind => none,
            beta => false,
            security => #{admin_api_key_auth => true},
            required_param_sets => [[certificate]],
            query_keys => [],
            encoding => json
        },
        Params,
        Options
    ).

-spec deactivate(openai:client(), deactivate_params()) -> openai_page:result().
deactivate(Client, Params) ->
    deactivate(Client, Params, #{}).

-doc "POST /organization/certificates/deactivate; required Params certificate_ids; admin-only. Normal/raw/Body share existing lifecycle.".
-spec deactivate(openai:client(), deactivate_params(), options()) -> openai_page:result().
deactivate(Client, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => post,
            path => [<<"/organization/certificates/deactivate">>],
            keys => [certificate_ids],
            required => [certificate_ids],
            schema =>
                <<"openai.types.admin.organization.certificate_deactivate_params:CertificateDeactivateParams">>,
            mode => admin_certificates_deactivate,
            page_kind => single,
            beta => false,
            security => #{admin_api_key_auth => true},
            required_param_sets => [[certificate_ids]],
            query_keys => [],
            encoding => json
        },
        Params,
        Options
    ).

-spec delete(openai:client(), binary()) -> openai:result().
delete(Client, CertificateId) ->
    delete(Client, CertificateId, #{}).

-doc "DELETE /organization/certificates/{certificate_id}; required Params none; admin-only. Normal/raw/Body share existing lifecycle.".
-spec delete(openai:client(), binary(), options()) -> openai:result().
delete(Client, CertificateId, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => delete,
            path => [<<"/organization/certificates/">>, #{id => CertificateId}],
            keys => [],
            required => [],
            schema => raw,
            mode => admin_certificates_delete,
            page_kind => none,
            beta => false,
            security => #{admin_api_key_auth => true},
            required_param_sets => [[]],
            query_keys => [],
            encoding => json
        },
        #{},
        Options
    ).

-spec list(openai:client(), list_params()) -> openai_page:result().
list(Client, Params) ->
    list(Client, Params, #{}).

-doc "GET /organization/certificates; required Params none; admin-only. Normal/raw/Body share existing lifecycle.".
-spec list(openai:client(), list_params(), options()) -> openai_page:result().
list(Client, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => get,
            path => [<<"/organization/certificates">>],
            keys => ['after', limit, order],
            required => [],
            schema =>
                <<"openai.types.admin.organization.certificate_list_params:CertificateListParams">>,
            mode => admin_certificates_list,
            page_kind => conversation_cursor,
            beta => false,
            security => #{admin_api_key_auth => true},
            required_param_sets => [[]],
            query_keys => ['after', limit, order],
            encoding => json
        },
        Params,
        Options
    ).

-spec retrieve(openai:client(), binary(), retrieve_params()) -> openai:result().
retrieve(Client, CertificateId, Params) ->
    retrieve(Client, CertificateId, Params, #{}).

-doc "GET /organization/certificates/{certificate_id}; required Params none; admin-only. Normal/raw/Body share existing lifecycle.".
-spec retrieve(openai:client(), binary(), retrieve_params(), options()) -> openai:result().
retrieve(Client, CertificateId, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => get,
            path => [<<"/organization/certificates/">>, #{id => CertificateId}],
            keys => [include],
            required => [],
            schema =>
                <<"openai.types.admin.organization.certificate_retrieve_params:CertificateRetrieveParams">>,
            mode => admin_certificates_retrieve,
            page_kind => none,
            beta => false,
            security => #{admin_api_key_auth => true},
            required_param_sets => [[]],
            query_keys => [include],
            encoding => json
        },
        Params,
        Options
    ).

-spec update(openai:client(), binary(), update_params()) -> openai:result().
update(Client, CertificateId, Params) ->
    update(Client, CertificateId, Params, #{}).

-doc "POST /organization/certificates/{certificate_id}; required Params none; admin-only. Normal/raw/Body share existing lifecycle.".
-spec update(openai:client(), binary(), update_params(), options()) -> openai:result().
update(Client, CertificateId, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => post,
            path => [<<"/organization/certificates/">>, #{id => CertificateId}],
            keys => [name],
            required => [],
            schema =>
                <<"openai.types.admin.organization.certificate_update_params:CertificateUpdateParams">>,
            mode => admin_certificates_update,
            page_kind => none,
            beta => false,
            security => #{admin_api_key_auth => true},
            required_param_sets => [[]],
            query_keys => [],
            encoding => json
        },
        Params,
        Options
    ).
