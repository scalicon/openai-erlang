%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_admin_organization_audit_logs).

-moduledoc "Operations on admin.organization.audit_logs: list. Calls share the client context. Closing a local handle does not roll back remote changes.".

-export([list/2, list/3]).

-export_type([options/0, list_params/0]).

-doc """
Request overrides including response mode, timeouts and extra headers. Omitted settings inherit
client defaults where applicable.
""".
-type options() :: openai_request:resource_options().

%% Wire enum values: ["api_key.created", "api_key.updated", "api_key.deleted", "certificate.created", "certificate.updated", "certificate.deleted", "certificates.activated", "certificates.deactivated", "checkpoint.permission.created", "checkpoint.permission.deleted", "external_key.registered", "external_key.removed", "external_storage.registered", "external_storage.removed", "group.created", "group.updated", "group.deleted", "invite.sent", "invite.accepted", "invite.deleted", "ip_allowlist.created", "ip_allowlist.updated", "ip_allowlist.deleted", "ip_allowlist.config.activated", "ip_allowlist.config.deactivated", "login.succeeded", "login.failed", "logout.succeeded", "logout.failed", "organization.updated", "project.created", "project.updated", "project.archived", "project.deleted", "rate_limit.updated", "rate_limit.deleted", "resource.deleted", "tunnel.created", "tunnel.updated", "tunnel.deleted", "workload_identity_provider.created", "workload_identity_provider.updated", "workload_identity_provider.deleted", "workload_identity_provider_mapping.created", "workload_identity_provider_mapping.updated", "workload_identity_provider_mapping.deleted", "role.created", "role.updated", "role.deleted", "role.assignment.created", "role.assignment.deleted", "role.bound_to_resource", "role.unbound_from_resource", "scim.enabled", "scim.disabled", "service_account.created", "service_account.updated", "service_account.deleted", "user.added", "user.updated", "user.deleted", "tenant.metadata.updated", "tenant.microsoft_entra_mapping.upserted", "tenant.microsoft_entra_mapping.deleted", "tenant.workload_identity.provider.created", "tenant.workload_identity.provider.updated", "tenant.workload_identity.provider.archived", "tenant.workload_identity.mapping.created", "tenant.workload_identity.mapping.updated", "tenant.workload_identity.mapping.archived", "tenant.workload_identity.binding.created", "tenant.workload_identity.principal.provisioned", "tenant.workload_identity.access_token.issued", "tenant.admin_api_key.created", "tenant.admin_api_key.updated", "tenant.admin_api_key.deleted", "tenant.project_api_key.created", "tenant.trusted_access.business_verification.started", "tenant.trusted_access.application.submitted", "tenant.chatgpt_access_token.revoked", "tenant.migration.completed", "tenant.sso.migrated", "tenant.domains.migrated", "tenant.sso_connection.created", "tenant.sso_connection.updated", "tenant.sso_connection.deleted", "tenant.sso_connection.setup.started", "tenant.policy.created", "tenant.policy.updated", "tenant.policy.deleted", "tenant.policy.attached", "tenant.policy.detached", "tenant.principal_authentication_policy.resolved", "tenant.scim.setup.started", "tenant.scim.deletion.requested", "tenant.scim.directory.created", "tenant.product_access_policy.updated", "tenant.resource_share_grant.created", "tenant.resource_share_grant.updated", "tenant.resource_share_grant.accepted", "tenant.resource_share_grant.declined", "tenant.resource_share_grant.revoked", "tenant.resource_share_grant.deleted", "tenant.service_account.updated", "tenant.service_account.deleted", "tenant.service_account.token.revoked", "tenant.billing.overage_limit.updated", "tenant.billing.alerts.updated", "tenant.billing.info.updated", "tenant.usage_limit.workspace.updated", "tenant.usage_limit.group.updated", "tenant.usage_limit.user.updated", "tenant.usage_limit.increase_request.updated", "tenant.usage_limit.increase_request.resolved", "tenant.group.created", "tenant.group.updated", "tenant.group.deleted", "tenant.group.member.added", "tenant.group.member.removed", "tenant.migration_rollout.status.updated", "tenant.migration_rollout.tier.updated", "tenant.role.metadata.updated", "tenant.custom_role.created", "tenant.custom_role.updated", "tenant.custom_role.deleted", "tenant.role_assignment.created", "tenant.role_assignment.deleted", "tenant.resource_role_assignment.created", "tenant.resource_role_assignment.deleted", "tenant.resource_access.updated", "tenant.resource_access.deleted", "tenant.ads_account.onboarding.redemption", "tenant.session_policy.created", "tenant.session_policy.updated", "tenant.session_policy.deleted", "tenant.session_revocation.started", "tenant.third_party_app_policy.updated", "tenant.user.added", "tenant.user.updated", "tenant.user.removed", "tenant.user.looked_up", "tenant.user.invited", "tenant.membership.revoked", "tenant.api_organization_invite.upserted", "tenant.api_organization_invite.deleted", "tenant.chatgpt_workspace_invite.upserted", "tenant.membership.accepted", "tenant.membership.declined", "tenant.workspace_invite_email_settings.updated"]. Erlang specs express JSON strings as binary().
%% Required across atom/binary spellings: none.
-doc """
Request fields for the list operation, separate from transport settings. Supported keys include
`actor_emails`, `actor_ids`, `before`, `effective_at`.
""".
-type list_params() :: #{
    actor_emails => [binary()] | omit | undefined,
    actor_ids => [binary()] | omit | undefined,
    'after' => binary() | omit | undefined,
    before => binary() | omit | undefined,
    effective_at => audit_log_list_params__effective_at() | omit | undefined,
    event_types => [binary()] | omit | undefined,
    limit => integer() | omit | undefined,
    project_ids => [binary()] | omit | undefined,
    resource_ids => [binary()] | omit | undefined,
    tenant_only => boolean() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type audit_log_list_params__effective_at() :: #{
    gt => integer() | omit | undefined,
    gte => integer() | omit | undefined,
    lt => integer() | omit | undefined,
    lte => integer() | omit | undefined,
    binary() => openai_request:named_value()
}.

-doc "Equivalent to `list(Client, Params, #{})`.".
-spec list(openai:client(), list_params()) -> openai_page:result().
list(Client, Params) ->
    list(Client, Params, #{}).

-doc """
`GET /organization/audit_logs`. Use an admin key. Fetch one page without prefetching subsequent
pages. In Body mode, close the handle after use.
""".
-spec list(openai:client(), list_params(), options()) -> openai_page:result().
list(Client, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => get,
            path => [<<"/organization/audit_logs">>],
            keys => [
                actor_emails,
                actor_ids,
                'after',
                before,
                effective_at,
                event_types,
                limit,
                project_ids,
                resource_ids,
                tenant_only
            ],
            required => [],
            schema =>
                <<"openai.types.admin.organization.audit_log_list_params:AuditLogListParams">>,
            mode => admin_audit_logs_list,
            page_kind => conversation_cursor,
            beta => false,
            security => #{admin_api_key_auth => true},
            required_param_sets => [[]],
            query_keys => [
                actor_emails,
                actor_ids,
                'after',
                before,
                effective_at,
                event_types,
                limit,
                project_ids,
                resource_ids,
                tenant_only
            ],
            encoding => json
        },
        Params,
        Options
    ).
