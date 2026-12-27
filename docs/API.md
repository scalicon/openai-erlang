# Public API reference

See the [SDK guides](README.md) and [example catalogue](../examples/README.md#example-catalogue). Start with [Chat Completions](../examples/README.md#demo) or [Responses](../examples/README.md#responses).

- [Agents, ChatKit and Beta Responses](#agents-chatkit-and-beta-responses)
- [Pinned Python → Erlang API mapping](PYTHON-ERLANG-API-MAPPING.md)
- [Public helpers](HELPERS.md)
- [Reading the catalogue](#reading-the-catalogue)
- [Organization administration](#organization-administration)
- [Platform resources](#platform-resources)
- [Buffered structured parsing](#buffered-structured-parsing)
- [openai:new/1](#openainew1)
- [openai:with_options/2](#openaiwith_options2)
- [openai:copy/2](#openaicopy2)
- [openai:is_closed/1](#openaiis_closed1)
- [openai:close/1](#openaiclose1)
- [openai:platform_headers/0](#openaiplatform_headers0)
- [Client request methods](#client-request-methods)
  - [Multipart and upload sources](#multipart-and-upload-sources)
  - [Request security](#request-security)
- [Basic resources](#basic-resources)
  - [Embeddings](#embeddings)
  - [Models and moderations](#models-and-moderations)
  - [Files](#files)
- [Responses](#responses)
  - [openai_responses:create/2,3](#openai_responsescreate23)
  - [Responses SSE streams](#responses-sse-streams)
  - [openai_responses:retrieve/2,3,4](#openai_responsesretrieve234)
  - [openai_responses:delete/2,3](#openai_responsesdelete23)
  - [openai_responses:cancel/2,3](#openai_responsescancel23)
  - [openai_responses:compact/2,3](#openai_responsescompact23)
  - [openai_responses_input_tokens:count/2,3](#openai_responses_input_tokenscount23)
- [Chat Completions](#chat-completions)
  - [Buffered Chat methods](#buffered-chat-methods)
  - [Raw Chat streaming](#raw-chat-streaming)
  - [Chat streaming helpers](#chat-streaming-helpers)
- [Pagination and list resources](#pagination-and-list-resources)
- [Lazy HTTP bodies](#lazy-http-bodies)
- [Realtime raw WSS](#realtime-raw-wss)
  - [openai_realtime:connect/2](#openai_realtimeconnect2)
  - [openai_realtime_connection](#openai_realtime_connection)
- [Webhooks](#webhooks)
  - [openai_webhooks:verify_signature/3,4](#openai_webhooksverify_signature34)
- [Responses WSS frames](#responses-wss-frames)
- [Typed WebSocket protocols](#typed-websocket-protocols)
  - [WebSocket connection options](#websocket-connection-options)
- [Response values](#response-values)
- [Options](#options)
- [HTTP providers](#http-providers)
  - [Azure and legacy Bedrock clients](#azure-and-legacy-bedrock-clients)
- [Subject workload authentication](#subject-workload-authentication)
  - [X.509 workload authentication](#x509-workload-authentication)
- [TLS, proxy and redirects](#tls-proxy-and-redirects)
- [Transport extensions](#transport-extensions)
- [OpenAI and AsyncOpenAI](#openai-and-asyncopenai)
- [Error values](#error-values)
- [Media resources](#media-resources)
  - [Audio](#audio)
  - [Images](#images)
  - [Uploads](#uploads)
- [Batches and vector stores](#batches-and-vector-stores)
- [Computed and encoding accessors](#computed-and-encoding-accessors)
- [Audio application drivers](#audio-application-drivers)
- [Trusted HTTP adapters](#trusted-http-adapters)
- [Frozen proxy discovery](#frozen-proxy-discovery)

This reference covers direct resource operations and common SDK APIs.
[Public helpers](HELPERS.md) documents composed parsing, polling, uploads,
accumulation, traversal and lifetime workflows. Classification follows behavior,
not function names. Local signature verification and model accessors remain here.
Start the `openai` application before Client operations. Client creation and
option derivation do not open network connections.

See [CONTRACTS](CONTRACTS.md) for shared lifecycle, cleanup guarantees and
Python compatibility rules, and [examples](../examples/README.md) for exact
compile/run commands. Client handles are opaque; do not inspect their fields.
The [canonical API mapping](PYTHON-ERLANG-API-MAPPING.md) links pinned Python
methods to current Erlang exports and usage sections.
The tables here are usage summaries; they do not claim complete SDK parity.

### Reading the catalogue

| Term | Meaning |
|---|---|
| Client | Opaque configuration handle sharing an HTTP context; close it when its work is finished. |
| Params | Method-specific request data; required fields and defaults depend on the method. |
| Options | Request controls such as timeout, retries, headers and supported result mode. |
| IDs | Nonempty binary path identifiers, or a named map for composite paths. |
| Response | Materialized model value with serialization and metadata accessors. |
| Page | Immutable list result; another page is fetched only on demand. |
| Stream | Pull cursor for events; close it to terminate reading and confirm cleanup. |
| Body | Lazy HTTP body handle; release it to free I/O, cursors and cached bytes. |

Named Params/Options keys shown as atoms are SDK controls or known request fields.
Nested JSON normally uses binary wire keys, for example
`#{messages => [#{<<"role">> => <<"user">>, <<"content">> => <<"Hello">>}]}`.
Some finite resource builders also accept known binary spellings; older Responses
builders use atom keys. Follow each method's Params contract rather than converting
all keys uniformly. Omission, `undefined` and JSON `null` are not interchangeable.

| Choose | Use | Result / ownership |
|---|---|---|
| Normal | Materialize the method's default value | Response, Page, binary or null, as documented per method. |
| Raw | Inspect bytes and metadata, then parse | Usually RawResponse; parsed-raw helpers instead return a buffered Body requiring `openai_body:release/1`. See [parsed-raw lifetime](HELPERS.md#buffered-structured-parsing); cache/modes are method-specific. |
| Body | Read HTTP chunks or materialize explicitly | Body; explicit release is required. |
| SSE | Pull semantic events from a streaming endpoint | Stream; close after consumption, including errors. |

These are choices only where a method supports them, not universal modes.
Raw HTTP body iteration and SSE event iteration are different operations.
Limits and buffering also differ by path; see the specific method below.

## Organization administration

The 35 `openai_admin_organization_*` modules implement 143 direct HTTP methods.
See the [compact administration method tables](PYTHON-ERLANG-API-MAPPING.md).
They reuse Client/Response/Page/Body; no call polls, grants access or rolls back
remote resources implicitly. Service permissions/availability remain separate.

Examples in this reference are independent. Bind the required IDs and request
data and supply a separate open `Client` for each example. The following example
requires an authorized `AdminKey` and `OrgID`; its `AdminClient` is closed locally
and is not the `Client` used in subsequent snippets.

```erlang
{ok, AdminClient} = openai:new(#{
    api_key => <<>>,
    admin_api_key => AdminKey,
    organization => OrgID,
    max_retries => 0,
    follow_redirects => false
}),
try
    {ok, Page} = openai_admin_organization_groups:list(AdminClient, #{limit => 20}),
    io:format("Groups: ~p~n", [length(openai_page:items(Page))])
after
    ok = openai:close(AdminClient)
end.
```

All 143 select admin authentication explicitly; an ordinary credential/provider is
not fallback and its callback is not invoked. AdminKey may instead come from
OPENAI_ADMIN_KEY. Existing constructor/copy/env and header override/omission
semantics remain unchanged; security is never inferred from URL.

| Family | Module and methods |
|---|---|
|admin_api_keys|[openai_admin_organization_admin_api_keys](https://github.com/scalicon/openai-erlang/blob/0.2.0/src/resources/openai_admin_organization_admin_api_keys.erl): `create`, `delete`, `list`, `retrieve`|
|audit_logs|[openai_admin_organization_audit_logs](https://github.com/scalicon/openai-erlang/blob/0.2.0/src/resources/openai_admin_organization_audit_logs.erl): `list`|
|certificates|[openai_admin_organization_certificates](https://github.com/scalicon/openai-erlang/blob/0.2.0/src/resources/openai_admin_organization_certificates.erl): `activate`, `create`, `deactivate`, `delete`, `list`, `retrieve`, `update`|
|data_retention|[openai_admin_organization_data_retention](https://github.com/scalicon/openai-erlang/blob/0.2.0/src/resources/openai_admin_organization_data_retention.erl): `retrieve`, `update`|
|external_keys|[openai_admin_organization_external_keys](https://github.com/scalicon/openai-erlang/blob/0.2.0/src/resources/openai_admin_organization_external_keys.erl): `create`, `delete`, `list`, `retrieve`, `validate`|
|external_storage|[openai_admin_organization_external_storage](https://github.com/scalicon/openai-erlang/blob/0.2.0/src/resources/openai_admin_organization_external_storage.erl): `create`, `delete`, `list`, `retrieve`, `validate`|
|groups|[openai_admin_organization_groups](https://github.com/scalicon/openai-erlang/blob/0.2.0/src/resources/openai_admin_organization_groups.erl): `create`, `delete`, `list`, `retrieve`, `update`|
|groups.roles|[openai_admin_organization_groups_roles](https://github.com/scalicon/openai-erlang/blob/0.2.0/src/resources/openai_admin_organization_groups_roles.erl): `create`, `delete`, `list`, `retrieve`|
|groups.users|[openai_admin_organization_groups_users](https://github.com/scalicon/openai-erlang/blob/0.2.0/src/resources/openai_admin_organization_groups_users.erl): `create`, `delete`, `list`, `retrieve`|
|invites|[openai_admin_organization_invites](https://github.com/scalicon/openai-erlang/blob/0.2.0/src/resources/openai_admin_organization_invites.erl): `create`, `delete`, `list`, `retrieve`|
|projects|[openai_admin_organization_projects](https://github.com/scalicon/openai-erlang/blob/0.2.0/src/resources/openai_admin_organization_projects.erl): `archive`, `create`, `list`, `retrieve`, `update`|
|projects.api_keys|[openai_admin_organization_projects_api_keys](https://github.com/scalicon/openai-erlang/blob/0.2.0/src/resources/openai_admin_organization_projects_api_keys.erl): `delete`, `list`, `retrieve`, `update`|
|projects.certificates|[openai_admin_organization_projects_certificates](https://github.com/scalicon/openai-erlang/blob/0.2.0/src/resources/openai_admin_organization_projects_certificates.erl): `activate`, `deactivate`, `list`|
|projects.data_retention|[openai_admin_organization_projects_data_retention](https://github.com/scalicon/openai-erlang/blob/0.2.0/src/resources/openai_admin_organization_projects_data_retention.erl): `retrieve`, `update`|
|projects.groups|[openai_admin_organization_projects_groups](https://github.com/scalicon/openai-erlang/blob/0.2.0/src/resources/openai_admin_organization_projects_groups.erl): `create`, `delete`, `list`, `retrieve`|
|projects.groups.roles|[openai_admin_organization_projects_groups_roles](https://github.com/scalicon/openai-erlang/blob/0.2.0/src/resources/openai_admin_organization_projects_groups_roles.erl): `create`, `delete`, `list`, `retrieve`|
|projects.hosted_tool_permissions|[openai_admin_organization_projects_hosted_tool_permissions](https://github.com/scalicon/openai-erlang/blob/0.2.0/src/resources/openai_admin_organization_projects_hosted_tool_permissions.erl): `retrieve`, `update`|
|projects.model_permissions|[openai_admin_organization_projects_model_permissions](https://github.com/scalicon/openai-erlang/blob/0.2.0/src/resources/openai_admin_organization_projects_model_permissions.erl): `delete`, `retrieve`, `update`|
|projects.rate_limits|[openai_admin_organization_projects_rate_limits](https://github.com/scalicon/openai-erlang/blob/0.2.0/src/resources/openai_admin_organization_projects_rate_limits.erl): `list_rate_limits`, `update_rate_limit`|
|projects.roles|[openai_admin_organization_projects_roles](https://github.com/scalicon/openai-erlang/blob/0.2.0/src/resources/openai_admin_organization_projects_roles.erl): `create`, `delete`, `list`, `retrieve`, `update`|
|projects.service_accounts|[openai_admin_organization_projects_service_accounts](https://github.com/scalicon/openai-erlang/blob/0.2.0/src/resources/openai_admin_organization_projects_service_accounts.erl): `create`, `delete`, `list`, `retrieve`, `update`|
|projects.service_accounts.api_keys|[openai_admin_organization_projects_service_accounts_api_keys](https://github.com/scalicon/openai-erlang/blob/0.2.0/src/resources/openai_admin_organization_projects_service_accounts_api_keys.erl): `create`|
|projects.service_tier_settings|[openai_admin_organization_projects_service_tier_settings](https://github.com/scalicon/openai-erlang/blob/0.2.0/src/resources/openai_admin_organization_projects_service_tier_settings.erl): `retrieve`, `update`|
|projects.spend_alerts|[openai_admin_organization_projects_spend_alerts](https://github.com/scalicon/openai-erlang/blob/0.2.0/src/resources/openai_admin_organization_projects_spend_alerts.erl): `create`, `delete`, `list`, `retrieve`, `update`|
|projects.spend_limit|[openai_admin_organization_projects_spend_limit](https://github.com/scalicon/openai-erlang/blob/0.2.0/src/resources/openai_admin_organization_projects_spend_limit.erl): `delete`, `retrieve`, `update`|
|projects.users|[openai_admin_organization_projects_users](https://github.com/scalicon/openai-erlang/blob/0.2.0/src/resources/openai_admin_organization_projects_users.erl): `create`, `delete`, `list`, `retrieve`, `update`|
|projects.users.roles|[openai_admin_organization_projects_users_roles](https://github.com/scalicon/openai-erlang/blob/0.2.0/src/resources/openai_admin_organization_projects_users_roles.erl): `create`, `delete`, `list`, `retrieve`|
|roles|[openai_admin_organization_roles](https://github.com/scalicon/openai-erlang/blob/0.2.0/src/resources/openai_admin_organization_roles.erl): `create`, `delete`, `list`, `retrieve`, `update`|
|spend_alerts|[openai_admin_organization_spend_alerts](https://github.com/scalicon/openai-erlang/blob/0.2.0/src/resources/openai_admin_organization_spend_alerts.erl): `create`, `delete`, `list`, `retrieve`, `update`|
|spend_limit|[openai_admin_organization_spend_limit](https://github.com/scalicon/openai-erlang/blob/0.2.0/src/resources/openai_admin_organization_spend_limit.erl): `delete`, `retrieve`, `update`|
|usage|[openai_admin_organization_usage](https://github.com/scalicon/openai-erlang/blob/0.2.0/src/resources/openai_admin_organization_usage.erl): `audio_speeches`, `audio_transcriptions`, `code_interpreter_sessions`, `completions`, `costs`, `decisions`, `embeddings`, `file_search_calls`, `images`, `moderations`, `vector_stores`, `web_search_calls`|
|users|[openai_admin_organization_users](https://github.com/scalicon/openai-erlang/blob/0.2.0/src/resources/openai_admin_organization_users.erl): `delete`, `list`, `retrieve`, `update`|
|users.roles|[openai_admin_organization_users_roles](https://github.com/scalicon/openai-erlang/blob/0.2.0/src/resources/openai_admin_organization_users_roles.erl): `create`, `delete`, `list`, `retrieve`|
|workload_identity_providers|[openai_admin_organization_workload_identity_providers](https://github.com/scalicon/openai-erlang/blob/0.2.0/src/resources/openai_admin_organization_workload_identity_providers.erl): `create`, `delete`, `list`, `retrieve`, `update`|
|workload_identity_providers.federation_rules|[openai_admin_organization_workload_identity_providers_federation_rules](https://github.com/scalicon/openai-erlang/blob/0.2.0/src/resources/openai_admin_organization_workload_identity_providers_federation_rules.erl): `create`, `delete`, `list`, `retrieve`, `update`|

Path IDs are nonempty unescaped binaries; compound IDs are exact named typed maps.
Params accept atom/binary wire names; duplicates fail locally. Required presence,
omit/undefined and null stay distinct. `openai_admin_organization_external_keys:create/2,3` accepts the four
pinned AWS/GCP/Azure/OCI required groups; presence validation does not verify cloud
configuration or add server policy rules. Exported specs describe nested maps.

Project API key `list` accepts `status`. The additive
`openai_admin_organization_projects_api_keys:retrieve/4` takes
`Client, IDs, Params, Options`, with `include_disabled` in Params;
`retrieve/2,3` retain their existing IDs/Options meanings.
Project API key `update` and service-account/API-key `create` accept
`spend_limit`: a map with `currency`, `interval` and `threshold_amount`.
Explicit null is sent unchanged; on key update it removes the limit.
Omit/undefined leave the field absent.
Organization/project spend-limit `update` accepts `notification_channel`;
see [notification and presence rules](CONTRACTS.md#reference-scope-and-openapi-differences).

```erlang
{ok, RawResponse} = openai_admin_organization_groups:retrieve(
    Client,
    GroupID,
    #{response_mode => {raw, admin_groups_retrieve}}
),
{ok, Group} = openai_response:parse(RawResponse),
{ok, Group} = openai_response:parse(RawResponse),
Metadata = openai_response:metadata(RawResponse),
{ok, Binding} = openai_admin_organization_projects_groups_roles:retrieve(
    Client,
    #{
        project_id => ProjectID,
        group_id => ExistingGroupID,
        role_id => RoleID
    }
).
```

Groups/role lists use next-cursor Page: `next` becomes `after` only on explicit
get_next_page/traversal. Query/options/security are retained; no prefetch. Four
certificate activate/deactivate operations return single Pages via POST. Usage/
costs return Response models, not Pages despite data arrays. Page wrappers use
`{raw,page}` / `{body,page}`. Unix time filters and expiry use seconds; HTTP options
use milliseconds, without new polling/deadline defaults.

```erlang
{ok, Body} = openai_admin_organization_usage:completions(
    Client,
    #{
        start_time => StartSeconds,
        end_time => EndSeconds,
        limit => 1
    },
    #{response_mode => {body, admin_usage_completions}}
),
try
    {ok, Usage} = openai_body:parse(Body),
    {ok, Usage} = openai_body:parse(Body),
    io:format("Usage: ~p~n", [openai_response:to_map(Usage)])
after
    ok = openai_body:release(Body)
end.
```

Non-page models retain the non-strict successful text fallback: handle `{ok,Text}`
when `is_binary(Text)` before model helpers. Metadata/raw bytes, Body cache/
close/release and materialized values follow [common contracts](CONTRACTS.md#lifetime-ownership-and-cleanup).
`openai:close/1` only cleans local resources; remote deletion is explicit. The
[runnable local example](../examples/README.md#organization-administration) uses
fake credentials and no real organization changes.

## Platform resources

All functions below use the existing Client pipeline and return `{ok, Value}` or
`{error, Error}`. `Options` is optional (omit its final argument for defaults).
Params accept atom or binary wire names; duplicate spellings are rejected.
Composite identifiers are named maps with exactly the documented keys.
No call polls, creates children or deletes remote resources implicitly.
Model casts retain the shared non-strict text fallback: a successful non-JSON
response can be a decoded binary rather than a Response. Check the value before
calling model helpers. `none` still returns `null`; binary casts return decoded
body bytes, with original entity bytes retained by raw/Body.

| Public signature | Required Params | Normal result / raw or Body cast |
|---|---|---|
| `openai_containers:create(Client, Params, Options)` | `name` | Response / `container_create_response` |
| `openai_containers:delete(Client, ID, Options); IDs: container_id` | none | null / `none` |
| `openai_containers:list(Client, Params, Options)` | none | Page / `page` |
| `openai_containers:retrieve(Client, ID, Options); IDs: container_id` | none | Response / `container_retrieve_response` |
| `openai_containers_files:create(Client, ID, Params, Options); IDs: container_id` | none | Response / `file_create_response` |
| `openai_containers_files:delete(Client, IDs, Options); IDs: container_id, file_id` | none | null / `none` |
| `openai_containers_files:list(Client, ID, Params, Options); IDs: container_id` | none | Page / `page` |
| `openai_containers_files:retrieve(Client, IDs, Options); IDs: container_id, file_id` | none | Response / `file_retrieve_response` |
| `openai_containers_files_content:retrieve(Client, IDs, Options); IDs: container_id, file_id` | none | binary / `binary` |
| `openai_content_provenance_checks:create(Client, Params, Options)` | `file` | Response / `content_provenance_check` |
| `openai_conversations:create(Client, Params, Options)` — optional `safety_identifier` in Params | none | Response / `conversation` |
| `openai_conversations:delete(Client, ID, Options); IDs: conversation_id` | none | Response / `conversation_deleted_resource` |
| `openai_conversations:retrieve(Client, ID, Options); IDs: conversation_id` | none | Response / `conversation` |
| `openai_conversations:update(Client, ID, Params, Options); IDs: conversation_id` | `metadata` | Response / `conversation` |
| `openai_conversations_items:create(Client, ID, Params, Options); IDs: conversation_id` | `items` | Response / `conversation_item_list` |
| `openai_conversations_items:delete(Client, IDs, Options); IDs: conversation_id, item_id` | none | Response / `conversation` |
| `openai_conversations_items:list(Client, ID, Params, Options); IDs: conversation_id` | none | Page / `page` |
| `openai_conversations_items:retrieve(Client, IDs, Params, Options); IDs: conversation_id, item_id` | none | Response / `conversation_item` |
| `openai_decisions:create(Client, Params, Options)` | `input`, `model`, `questions` | Response / `decision` |
| `openai_live:create(Client, Params, Options)` | `session`, `transport` | Response / `live_create_response` |
| `openai_live_sessions:accept(Client, ID, Params, Options); IDs: session_id` | `session` | null / `none` |
| `openai_live_sessions:download_recording(Client, ID, Options); IDs: session_id` | none | binary / `binary` |
| `openai_live_sessions:fork(Client, ID, Params, Options); IDs: session_id` | `transport` | Response / `session_fork_response` |
| `openai_live_sessions:hangup(Client, ID, Options); IDs: session_id` | none | null / `none` |
| `openai_live_sessions:refer(Client, ID, Params, Options); IDs: session_id` | `target_uri` | null / `none` |
| `openai_live_sessions:reject(Client, ID, Params, Options); IDs: session_id` | `status_code` | null / `none` |
| `openai_realtime_calls:accept(Client, ID, Params, Options); IDs: call_id` | `type` | null / `none` |
| `openai_realtime_calls:create(Client, Params, Options)` | `sdp` | binary / `binary` |
| `openai_realtime_calls:hangup(Client, ID, Options); IDs: call_id` | none | null / `none` |
| `openai_realtime_calls:refer(Client, ID, Params, Options); IDs: call_id` | `target_uri` | null / `none` |
| `openai_realtime_calls:reject(Client, ID, Params, Options); IDs: call_id` | none | null / `none` |
| `openai_realtime_client_secrets:create(Client, Params, Options)` | none | Response / `client_secret_create_response` |
| `openai_realtime_translations_client_secrets:create(Client, Params, Options)` | `session` | Response / `realtime_translation_client_secret_create_response` |
| `openai_safety_alerts:retrieve(Client, ID, Options); IDs: id` | none | Response / `safety_alert` |
| `openai_safety_cases:retrieve(Client, ID, Options); IDs: id` | none | Response / `safety_case` |
| `openai_skills:create(Client, Params, Options)` | none | Response / `skill` |
| `openai_skills:delete(Client, ID, Options); IDs: skill_id` | none | Response / `deleted_skill` |
| `openai_skills:list(Client, Params, Options)` | none | Page / `page` |
| `openai_skills:retrieve(Client, ID, Options); IDs: skill_id` | none | Response / `skill` |
| `openai_skills:update(Client, ID, Params, Options); IDs: skill_id` | `default_version` | Response / `skill` |
| `openai_skills_content:retrieve(Client, ID, Options); IDs: skill_id` | none | binary / `binary` |
| `openai_skills_versions:create(Client, ID, Params, Options); IDs: skill_id` | none | Response / `skill_version` |
| `openai_skills_versions:delete(Client, IDs, Options); IDs: skill_id, version` | none | Response / `deleted_skill_version` |
| `openai_skills_versions:list(Client, ID, Params, Options); IDs: skill_id` | none | Page / `page` |
| `openai_skills_versions:retrieve(Client, IDs, Options); IDs: skill_id, version` | none | Response / `skill_version` |
| `openai_skills_versions_content:retrieve(Client, IDs, Options); IDs: skill_id, version` | none | binary / `binary` |

```erlang
{ok, RawResponse} = openai_conversations:retrieve(
    Client,
    ConversationID,
    #{response_mode => {raw, conversation}}
),
{ok, Value} = openai_response:parse(RawResponse),
{ok, Value} = openai_response:parse(RawResponse),
Data = openai_response:to_map(Value),
Metadata = openai_response:metadata(RawResponse),

{ok, Body} = openai_containers_files_content:retrieve(
    Client,
    #{
        container_id => ContainerID,
        file_id => FileID
    },
    #{response_mode => {body, binary}}
),
try
    {ok, Bytes} = openai_body:parse(Body),
    {ok, Bytes} = openai_body:parse(Body)
after
    ok = openai_body:release(Body)
end,

{ok, Items} = openai_conversations_items:list(
    Client,
    ConversationID,
    #{limit => 10}
),
FirstItems = openai_page:items(Items),
Continuation = openai_page:next_page_info(Items).
```

HTTP SDP signaling is `openai_realtime_calls:create(Client, #{sdp => SDP}, Options)`.
It returns SDP bytes, **not a media connection**. Session omitted sends SDP directly;
session null/present uses multipart. The encoder owns Content-Type; extra Accept
overrides the endpoint default. No WebRTC engine, SIP call creation, NIF or automatic
session connection is provided. Secret values are sensitive: do not print them.

See [platform_resources.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/platform_resources.erl) for a runnable local
example and [Platform contracts](CONTRACTS.md#resource-specific-behavior) for lifecycle,
schema coverage and cleanup responsibilities.

## Buffered structured parsing

See [public parsing helpers](HELPERS.md#buffered-structured-parsing).

## openai:new/1

Signature: `openai:new(openai:options()) -> {ok, openai:client()} | {error, openai:error()}`.

Validate options and create an independent Client context under the running
application. On success, the returned opaque handle may be used by different
processes. No network or credential callback is invoked.

```erlang
{ok, _} = application:ensure_all_started(openai),
{ok, Client} = openai:new(#{api_key => <<"fake-example-key">>}),
try
    ok
after
    ok = openai:close(Client)
end.
```

Errors include [option/credential errors](#options), `application_not_started`,
`client_start_failed` or `timeout` on startup failures.
Supervisor startup has no hard overall deadline; see the lifecycle contract.

## openai:with_options/2

Signature: `openai:with_options(openai:client(), openai:copy_options()) -> {ok, openai:client()} | {error, openai:error()}`.

Return a derived handle with immutable overrides. It shares the original
context's lifecycle; it does not mutate the original or other derived handles.
`openai:with_options(Client, #{})` inherits effective options, subject to the
documented environment rules: custom headers are re-read, and absent/`null`
organization/project or an inherited null admin key/webhook secret may read their environment again. This can change the
derived configuration or produce a validation error. API-key/base-URL environment
is not re-read. An explicit API key replaces an inherited binary or callback;
absent/`undefined` preserves it. These are the ordinary Client rules;
Azure/Bedrock Clients also accept their [provider-specific copy options](#azure-and-legacy-bedrock-clients).
See [Options](#options) and
[CONTRACTS](CONTRACTS.md#lifetime-ownership-and-cleanup).

```erlang
{ok, Client} = openai:new(#{api_key => <<"fake-example-key">>}),
try
    {ok, Derived} = openai:with_options(Client, #{base_url => <<"https://example.com/v1">>}),
    ok = openai:close(Derived)
after
    ok = openai:close(Client)
end.
```

Errors include `invalid_argument` for an invalid handle/value,
`unsupported_option`, `closed` for an unavailable context, and normalized
`timeout`/`internal_error` failures. No callback is evaluated here.

## openai:copy/2

Signature: `openai:copy(openai:client(), openai:copy_options()) -> {ok, openai:client()} | {error, openai:error()}`.

Alias of [with_options/2](#openaiwith_options2), including validation, environment
re-read rules and errors. It creates no new context or process. For example,
`openai:copy(Client, #{max_retries => 0})` derives a handle sharing close lifecycle.
Python [`copy` and `with_options`](https://github.com/openai/openai-python/blob/81c165b9793f72bc6d5f1d55ba318b2adde8a27f/src/openai/_client.py)
are also aliases; the supported Erlang options remain those in [Options](#options).

## openai:is_closed/1

Signature: `openai:is_closed(openai:client()) -> boolean() | {error, openai:error()}`.

Return `false` for a running context and `true` for closing/terminated contexts,
including a coordinator that crashed or belongs to an earlier application run.
The result is a snapshot, not a reservation for another request or confirmation
of cleanup. Invalid handles return `invalid_argument`; unexpected/query timeout
failures remain normalized errors. Example: `true = openai:is_closed(Client)`
after close. Python counterpart:
[`is_closed()`](https://github.com/openai/openai-python/blob/81c165b9793f72bc6d5f1d55ba318b2adde8a27f/src/openai/_base_client.py).

## openai:close/1

Signature: `openai:close(openai:client()) -> ok | {error, openai:error()}`.

Close the shared HTTP context through any original or derived handle.
Repeated close of a completed context safely returns `ok`. For an active
context, `ok` confirms resource cleanup and coordinator termination; for an
already dead context it is a no-op without historical cleanup confirmation.
See [CONTRACTS](CONTRACTS.md#lifetime-ownership-and-cleanup) for concurrent close,
failure and application shutdown semantics.

Example: `ok = openai:close(Client)` (also used in every `try/after` above).

An invalid handle returns `invalid_argument`. Timeout errors distinguish
`phase => acceptance, close_state => unconfirmed` from
`phase => termination, close_state => closing`. Timeout does not confirm
cleanup. Active-close failures may return `closed` or `internal_error`.

## openai:platform_headers/0

Signature: `openai:platform_headers() -> nonempty_list({binary(), binary()})`.

Return six ordered binary pairs for language, package version, OS, architecture,
runtime and runtime version. No Client is needed. The package version is `unknown`
if the application is not loaded. Actual requests include these defaults, with
Client/request header override/removal rules. Example:
`Headers = openai:platform_headers()`.
Python [`client.platform_headers()`](https://github.com/openai/openai-python/blob/81c165b9793f72bc6d5f1d55ba318b2adde8a27f/src/openai/_base_client.py)
describes Python; ours identifies Erlang/OTP. See the
[platform contract](CONTRACTS.md#encoding-headers-and-query) for values and differences.

## Client request methods

| Function | Signature |
|---|---|
| Generic request | `openai:request(openai:client(), openai:request(), openai:request_options()) -> openai:result()` |
| GET | `openai:get(openai:client(), binary(), openai:verb_options()) -> openai:result()` |
| POST | `openai:post(openai:client(), binary(), openai:verb_options()) -> openai:result()` |
| PUT | `openai:put(openai:client(), binary(), openai:verb_options()) -> openai:result()` |
| PATCH | `openai:patch(openai:client(), binary(), openai:verb_options()) -> openai:result()` |
| DELETE | `openai:delete(openai:client(), binary(), openai:verb_options()) -> openai:result()` |

All return `{ok, Value} | {error, openai:error()}` through the same Client,
timeout/retry and Response/error pipeline. Python counterparts are
[`request`, `get`, `post`, `put`, `patch`, `delete`](https://github.com/openai/openai-python/blob/81c165b9793f72bc6d5f1d55ba318b2adde8a27f/src/openai/_base_client.py).
These are low-level Client methods; buffered Responses create is documented below.

`openai:request()` requires atom `method` (`get`, `head`, `post`, `put`, `patch`,
`delete`, `options`) and binary `path`. Optional fields are `query`, `headers`,
`json`, `body` and `files`. `json` is JSON-native input; binary `body` is raw bytes, the
counterpart of Python `content`. All verbs, including GET, reject simultaneous
JSON and raw bodies. GET supports either body. Content-Type defaults to
application/json unless overridden or omitted. Body omission/null rules are in the
[serialization contract](CONTRACTS.md#encoding-headers-and-query).
An internal request reference is generated; callers do not supply one.

`request_options()` requires `response_mode`. It also accepts `security`, `timeout`,
`total_timeout_ms`, `max_retries`, and `follow_redirects`; absent/`undefined`
timing/retry options inherit Client values. `verb_options()` additionally accepts
`query`, `headers`, `json` and `body`; the verb fixes method and takes `path` as
its second argument. TLS/proxy settings belong to Client options. Arbitrary
casts and unknown options are explicitly rejected. `stream => true`
is supported with `responses` / `{raw,responses}` and the same optional
`stream_limits`; it selects the SSE cursor described below.

| `response_mode` | Successful return value |
|---|---|
| `responses` | Audited ordinary Response wrapper for a JSON object; JSON-native values or decoded binary text on the non-strict branches below |
| `compaction` / `input_token_count` | Distinct CompactedResponse / InputTokenCountResponse wrapper for an object; the same non-strict fallback branches |
| `json` | `{ok, openai_request:json_value()}`; maps, lists, scalars and `null`; no wrapper metadata |
| `text` | `{ok, binary()}`; decoded UTF-8 text, including replacement characters; use raw mode for original bytes/metadata |
| `binary` | `{ok, openai_response:response()}`; original bytes via `body/1`, including empty/non-UTF-8 data |
| `none` | `{ok, null}` for successful status, without interpreting the body; Python NoneType cast |
| `{raw, Mode}` | `{ok, openai_response:response()}`; buffered bytes/metadata now, `parse/1` later using the stored mode |

These are common generic casts. Resource methods expose their own finite casts
listed in the [mapping](PYTHON-ERLANG-API-MAPPING.md), and
`{body, Cast}` uses the [Body contract](#lazy-http-bodies). Raw does not
turn HTTP errors into successes: non-2xx statuses are classified after retries.
For JSON Content-Type, malformed JSON returns `invalid_response`. With a non-JSON
or missing Content-Type, `json` returns decoded text; model modes first attempt
JSON, otherwise return decoded text. Non-object JSON remains JSON-native data.
These are the pinned non-strict branches, not a promise of full model coercion.
An empty body is usable as text/binary/raw; JSON decoding still depends on these
rules. All values remain usable after close. See [decoding](CONTRACTS.md#bytes-decoding-and-limits)
for supported charsets and raw-marker precedence. Any explicitly unsupported charset and
header-only modern wrapper requests without an explicit Body mode return `unsupported_option`.
Use [Body mode](#lazy-http-bodies) for lazy wrappers.
This mode selection is a limited analogue of Python's required
`cast_to`, not arbitrary Pydantic coercion or complete model parity.

The exact `X-Stainless-Raw-Response: true` request marker selects a buffered raw
value even for a parsed mode. Explicit raw modes insert the canonical marker as
Python's raw helper does; other nonempty values without an explicit Body mode
require an unsupported modern-wrapper selection and are rejected. Explicit
`{body, Cast}` selects the implemented Body lifecycle. An explicit raw mode still
works if the marker is absent.

```erlang
{ok, Models} = openai:get(Client, <<"/models">>, #{response_mode => json}),
{ok, RawResponse} = openai:request(
    Client,
    #{
        method => get,
        path => <<"/models">>
    },
    #{response_mode => {raw, json}}
),
#{status := 200} = openai_response:metadata(RawResponse),
{ok, Models} = openai_response:parse(RawResponse).
```

Paths can be relative to the API base URL or absolute HTTP or HTTPS URLs under the
[URL/security contract](CONTRACTS.md#url-and-redirect-boundaries). An absolute URL uses
its own path. HTTP requires the same origin. Between HTTPS origins, foreign requests require explicit request Authorization omission.
For example, `openai:get(Client, <<"https://api.openai.com/v1/models">>,
#{response_mode => json})` matches a Client using that origin. This is a call
example, not a request automatically run by the SDK.

Handle results with `case`, including `authentication_error`, `rate_limit`,
status/transport/timeout errors; inspect safe `kind`/`status` rather than logging
the entire Error. See [errors](#error-values), [contracts](CONTRACTS.md#requests-urls-and-transport-security)
and the runnable sequential/concurrent [example](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/public_requests.erl).

### Multipart and upload sources

`openai:request/3` and the verb helpers accept `files => [{Field, Part}]`.
Use ordered binary pairs for repeated file fields. For an ordinary multipart form,
set Content-Type to `multipart/form-data` and supply form values through `json`:

```erlang
openai:post(Client, <<"/files">>, #{
    response_mode => json,
    headers => [{<<"Content-Type">>, <<"multipart/form-data">>}],
    json => #{<<"purpose">> => <<"user_data">>},
    files => [{<<"file">>, {<<"smoke.txt">>, {file, Path}, <<"text/plain">>}}]
}).
```

This illustrates the generic Client API; dedicated [Files methods](#files) use the same encoder.
Remote objects require endpoint-specific cleanup. In particular, an upload200
does not imply that the service permits downloading that purpose.

`openai_upload:source()` is a binary, `{path, Path}`, `{file, Path}` or
`{producer, Spec}`. Path is `file:filename_all()`: `path` takes an eager byte
snapshot during request preparation; `file` opens an SDK-owned binary file in
the request's source worker. Raw `body` accepts the same sources.
`Part` is a source or `{Filename, Source}`, `{Filename, Source, MIME}`,
`{Filename, Source, MIME, Headers}`. Filename and MIME are binary or `null`;
`null`/empty filename omits filename. MIME `null` selects inference using cowlib;
explicit part Content-Type wins over MIME. Part headers are ordered binary pairs.

A producer Spec requires `open/0`, `next/2` and `close/1` callbacks; optional
`reset/1` enables replay, and optional nonnegative `length` declares exact bytes.
`open()` returns `{ok, State}` or `{error, Reason}`. `next(State, MaxBytes)`
returns `{ok, NonemptyBinary, NewState}`, `{eof, NewState}` or
`{error, Reason, NewState}`; the binary must fit MaxBytes. `reset(State)` returns
`{ok, NewState}` or `{error, Reason, NewState}`; `close(State)` returns `ok` or
`{error, Reason}`. Callbacks run in a cancellable request-owned worker, not the
calling process. Callback errors never append their Reason or state to diagnostics.
If open fails before returning State, the callback owns its partial-resource cleanup.

Without reset, retryable HTTP status is returned without another attempt;
body-preserving redirect/auth replay fails with `body_not_replayable`.
Local source failures use `upload_source_failed`; unconfirmed close/cleanup uses
`cleanup_timeout`. A reset failure before retry preserves the previous HTTP error.
The multipart selector can encode a form without files; it cannot be combined
with raw `body`. Use a suitable raw Content-Type for a raw source.
See [ownership, framing, replay and differences](CONTRACTS.md#multipart-sources-and-replay)
and the [local runnable example](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/multipart_upload.erl).
Python counterparts: pinned [file conversion](https://github.com/openai/openai-python/blob/81c165b9793f72bc6d5f1d55ba318b2adde8a27f/src/openai/_files.py)
and [Client replay/building](https://github.com/openai/openai-python/blob/81c165b9793f72bc6d5f1d55ba318b2adde8a27f/src/openai/_base_client.py).

### Request security

`openai:security()` is a map with only optional boolean fields `bearer_auth`
and `admin_api_key_auth`. Absent `security` defaults to both true for generic
Client requests, matching Python FinalRequestOptions. An explicit map replaces
that default; missing flags are false. With both enabled, a nonempty regular key
wins, otherwise admin key is used. Admin-only never evaluates the API-key
callback or falls back to it. Bearer-only never falls back to admin. No URL-path
heuristic selects credentials.

All implemented Responses resource methods select bearer-only internally;
they do not accept a caller `security` override. Existing header precedence,
override/omission and missing-auth errors still apply. See the
[detailed security contract](CONTRACTS.md#api-keys-admin-credentials-and-callbacks).

```erlang
{ok, Client} = openai:new(#{
    admin_api_key => <<"fake-admin-key">>,
    base_url => LocalBaseURL,
    tls => #{cacertfile => LocalCAFile}
}),
try
    openai:get(Client, <<"/organization/projects">>, #{
        security => #{admin_api_key_auth => true},
        query => #{<<"limit">> => 1},
        response_mode => json
    })
after
    ok = openai:close(Client)
end.
```

Use a local fixture/fake key for the [runnable example](../examples/README.md#local-admin-security).
Real administration calls require an appropriate admin credential and permissions.
This is a generic JSON request, not an implemented administration resource or Page.
Python counterpart: [`SecurityOptions` and default flags](https://github.com/openai/openai-python/blob/81c165b9793f72bc6d5f1d55ba318b2adde8a27f/src/openai/_models.py#L1030).

## Basic resources

These modules use the existing Client authentication, retries, timeouts and error
classification. Resource calls select Bearer authentication; an admin key is not
a fallback. `Options` supports `extra_headers`, `extra_query`, `extra_body`,
`timeout`, `total_timeout_ms`, `max_retries`, `follow_redirects`, `body_limits`
and the method's finite `response_mode`. Parameter maps accept atom or binary
names; duplicate spellings are rejected. No server model/input defaults or token
limits are injected. Unknown wire fields belong in extras.

Model results are `{ok, openai_response:response()}`; non-strict responses can
instead return a binary or JSON-native value. All methods can return
`{error, openai:error()}`. For model mode `M`, `{raw,M}` returns an immutable
Response retaining entity bytes/metadata and repeatable parse; `{body,M}` returns
an [HTTP Body](#lazy-http-bodies), not SSE. Materialized values survive close/release.
See [detailed contracts](CONTRACTS.md#resource-specific-behavior) and the runnable
[local example](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/basic_resources.erl).

### Embeddings

`openai_embeddings:create(Client, Params)` and `create(Client, Params, Options)`
accept required `input`, `model`, optional `dimensions`, `encoding_format`, `user`.
Input is a binary, list of binaries, token integers or lists of token integers.
Modes: `embedding_response` (default), `{raw,embedding_response}`,
`{body,embedding_response}`.

```erlang
case
    openai_embeddings:create(Client, #{
        model => <<"text-embedding-3-small">>,
        input => <<"SDK smoke">>,
        dimensions => 8
    })
of
    % Model or admitted non-strict fallback
    {ok, Value} -> {ok, Value};
    {error, Error} -> {error, maps:get(kind, Error)}
end.
```

Omitted `encoding_format` requests base64 and automatically decodes encoded vectors
to float32 numbers. Explicit `<<"float">>`, `<<"base64">>` or `null` bypasses that
post-parser. Raw bytes are retained. Decoded non-finite float32 values use
`json_nan`, `json_positive_infinity`, `json_negative_infinity`: native/json maps
retain them, `to_json` emits null. They are not valid request values.
Python counterpart: pinned [embeddings resource](https://github.com/openai/openai-python/blob/81c165b9793f72bc6d5f1d55ba318b2adde8a27f/src/openai/resources/embeddings.py).

### Models and moderations

| Call | Default result / parameters |
|---|---|
| `openai_models:list(Client)` / `list(Client, Options)` | Single Page<Model>, no cursor or prefetch; `page`, `{raw,page}`, `{body,page}` |
| `openai_models:retrieve(Client, ID)` / `retrieve(Client, ID, Options)` | Model; `model`, `{raw,model}`, `{body,model}` |
| `openai_models:delete(Client, ID)` / `delete(Client, ID, Options)` | ModelDeleted; `model_deleted` and raw/Body variants. Deletes a fine-tuned model; explicit permission required |
| `openai_moderations:create(Client, Params)` / `create(Client, Params, Options)` | ModerationCreateResponse; `moderation_response` and raw/Body variants. Required input, optional model |

IDs are nonempty unescaped binaries. Moderation input can be a binary, binary list,
or text/image objects such as `#{type => <<"text">>, text => <<"hello">>}` and
`#{type => <<"image_url">>, image_url => #{url => URL}}`. URLs/data URIs are passed
as supplied; the SDK does not fetch them. Category slash/hyphen aliases are
preserved by default; `use_api_names => false` selects field names under the
[serialization contract](#response-values).

```erlang
{ok, RawResponse} = openai_models:retrieve(
    Client,
    <<"text-embedding-3-small">>,
    #{response_mode => {raw, model}}
),
{ok, Model} = openai_response:parse(RawResponse),
{ok, Model} = openai_response:parse(RawResponse),
ModelData = openai_response:to_map(Model, #{mode => native}).
```

Counterparts: pinned [Models](https://github.com/openai/openai-python/blob/81c165b9793f72bc6d5f1d55ba318b2adde8a27f/src/openai/resources/models.py),
[Moderations](https://github.com/openai/openai-python/blob/81c165b9793f72bc6d5f1d55ba318b2adde8a27f/src/openai/resources/moderations.py).

### Files

| Call | Params / default result |
|---|---|
| `openai_files:create(Client, Params)` / `create(Client, Params, Options)` | Required file/purpose; optional expires_after with anchor/seconds. FileObject, `file_object` and raw/Body variants |
| `openai_files:retrieve(Client, ID)` / `retrieve(Client, ID, Options)` | FileObject, `file_object` and raw/Body variants |
| `openai_files:delete(Client, ID)` / `delete(Client, ID, Options)` | FileDeleted, `file_deleted` and raw/Body variants |
| `openai_files:list(Client, Params)` / `list(Client, Params, Options)` | after/limit/order/purpose; CursorPage<FileObject>, `page` and raw/Body variants |
| `openai_files:content(Client, ID)` / `content(Client, ID, Options)` | **Decoded binary bytes**; `binary`, `{raw,binary}`, `{body,binary}` |
| `openai_files:retrieve_content(Client, ID)` / `retrieve_content(Client, ID, Options)` | Deprecated text counterpart; UTF-8 binary, `text` and raw/Body variants |

`file` uses the [source/part descriptors](#multipart-and-upload-sources), for example
`#{file => {<<"smoke.jsonl">>, {file, Path}, <<"application/jsonl">>}, purpose => <<"batch">>}`.
Create does not submit a batch, start training or use the file in another resource.
Only delete objects you explicitly own; use `try/after` cleanup in applications.

`content` returns bytes **after Content-Encoding decode**. Raw `body/1` retains
the original entity bytes; raw `parse/1` returns decoded binary and metadata
remains separate. This maps the reference's legacy binary wrapper to binary plus
existing raw/Body helpers, rather than exposing a foreign object. `retrieve_content`
returns decoded text and retains its different Accept default. Service permission
to upload a purpose does not guarantee permission to download it.

```erlang
{ok, Body} = openai_files:content(Client, FileID, #{response_mode => {body, binary}}),
try
    openai_body:stream_to_file(Body, DownloadPath, #{})
after
    ok = openai_body:release(Body)
end.
```

See [Files processing helper](HELPERS.md#files-processing) for polling options,
terminal statuses and timeout ordering.

## Responses

Guides: [Overview](responses/overview.md), [Text generation](core-concepts/text.md), [Streaming](responses/streaming.md) and [Function calling](tools/function-calling.md).

Buffered model methods use `openai_responses:result()`:
`{ok, openai_response:response() | openai_request:json_value()} | {error, openai:error()}`.
Usually the value is a model wrapper, but pinned non-strict parsing may return
binary text or another native value. Use model helpers only on model results;
raw mode preserves metadata/bytes when the parsed result has no wrapper.

### openai_responses:create/2,3

`create(Client, Params) -> openai_responses:result()`.
`create(Client, Params, Options)` has the same return type; `/2` uses `#{}`.
`Client` is `openai:client()`, `Params` is `openai_responses:create_params()`,
and `Options` is `openai_responses:create_options()`.

Creates a buffered Response with `POST /responses`. All named parameters from
the pinned Python create signature are accepted as JSON-native values with known
atom keys. Neither `model` nor `input` is required locally; no server defaults are
inserted. Missing/`undefined`/`omit` omit a named parameter, while explicit `null`
remains JSON null. Nested API dictionaries use binary keys. See the exported type
for the full parameter list and [schema boundaries](CONTRACTS.md#resource-specific-behavior)
for supported conversions and opaque unions.

```erlang
Params = #{
    model => <<"gpt-6-luna">>,
    input => <<"Reply with exactly OK.">>,
    max_output_tokens => 32,
    reasoning => #{<<"effort">> => <<"none">>},
    store => false,
    stream => false
},
case openai_responses:create(Client, Params) of
    {ok, Text} when is_binary(Text) -> {non_json_success, Text};
    {ok, Response} -> openai_response:output_text(Response);
    {error, Error} -> {error, maps:get(kind, Error)}
end.
```

Options accept `extra_headers` (ordered binary pairs), `extra_query` (the existing
map/ordered-pair query type), and `extra_body` (binary-key map). Extra body fields
shallowly override named fields; headers/query have request precedence over Client
defaults. Whole-extra `null`/`undefined` means no extra override. Existing `timeout`,
`max_retries`, `total_timeout_ms` and `follow_redirects` request overrides apply.
`body_limits` supplies optional raw/decoded/line byte limits. Explicit limits on
buffered normal/raw `openai_responses:create/2,3` use incremental Body
materialization. Without an override, the legacy raw and decoded defaults remain
1 MiB each; an omitted key inherits its default and `null` disables that boundary.
The raw boundary is checked before retaining a wire chunk, the decoded boundary
before retaining its expanded output. Explicit Body mode retains its no-aggregate-
cap default. Already materialized media/parsing paths retain their own defaults.
`stream_limits` separately controls SSE; see
[bytes and limits](CONTRACTS.md#bytes-decoding-and-limits).
Timeout units are milliseconds; the latter two and per-request retries reuse the
documented Erlang extensions rather than adding generated Python kwargs.

`response_mode` defaults to `responses`; `{raw, responses}` and
`{body, responses}` are also supported. Body success returns
`{ok, openai_body:body()}` and follows the [Body lifecycle](#lazy-http-bodies).
Raw success returns the same opaque Response type with original buffered bytes
and metadata, deferring model parsing:

```erlang
{ok, RawResponse} = openai_responses:create(
    Client,
    Params,
    #{
        response_mode => {raw, responses},
        max_retries => 0
    }
),
Metadata = openai_response:metadata(RawResponse),
Bytes = openai_response:body(RawResponse),
{ok, Parsed} = openai_response:parse(RawResponse).
```

Parsing is repeatable and does not send another request. Values remain usable after
Client close. Non-2xx statuses are classified after retries, subject to the
selected path's limits described above; the limits are not uniform across modes.
The `body` and `raw_body` keys in the error map remain separate. A successful HTTP response whose
Response status is `failed` or `incomplete` remains `{ok, Response}`. Handle errors
with `case` as in the [runnable local example](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/responses_create.erl).

The named `stream => true` returns a pull cursor instead
of a buffered Response. `{raw,responses}` preserves opening metadata and
`parse/1` returns that same cursor, without a request or rewind. See
[Responses SSE streams](#responses-sse-streams). [Lazy HTTP bodies](#lazy-http-bodies)
use an explicit Body mode. Tool execution and non-JSON Python objects remain unsupported. As in Python,
`extra_body` changes wire JSON, not the independently selected return mode;
`extra_query` on retrieve likewise does not change the named stream selection.
Python counterparts: [Responses.create / with_raw_response](https://github.com/openai/openai-python/blob/81c165b9793f72bc6d5f1d55ba318b2adde8a27f/src/openai/resources/responses/responses.py#L1401),
[request types](https://github.com/openai/openai-python/blob/81c165b9793f72bc6d5f1d55ba318b2adde8a27f/src/openai/types/responses/response_create_params.py).

### Responses SSE streams

Direct `create`/`retrieve` with `stream => true` return a pull-based Stream
(or raw/Body wrapper according to Options). `openai_stream:next/1` returns
`{ok, Event}`, `eos` or `{error, Error}`; metadata/1 reads opening metadata,
close/1 confirms bounded cleanup. Reads belong to the creating process; close
may be called by another holder. Read metadata before closing. No replay or
reconnect occurs. A raw parse returns the same cursor even after it is closed.
Semantic media streams use their finite event cast, not a Responses accumulator.
See [stream contracts](CONTRACTS.md#event-streams) and the
[high-level Responses helper](HELPERS.md#responses-sse-streams).

#### Raw streaming

Repeated parse returns the same cursor, including after reads; it does not rewind.

```erlang
{ok, RawResponse} = openai_responses:create(
    Client,
    #{
        model => <<"gpt-6-luna">>,
        input => <<"Hi.">>,
        stream => true,
        store => false
    },
    #{response_mode => {raw, responses}}
),
{ok, Stream} = openai_response:parse(RawResponse),
try
    {ok, Stream} = openai_response:parse(RawResponse),
    Event = openai_stream:next(Stream),
    {ok, Stream} = openai_response:parse(RawResponse),
    {openai_response:metadata(RawResponse), Event}
after
    ok = openai_stream:close(Stream)
end.
```

#### Typed text format

See [typed streaming helpers](HELPERS.md#typed-text-format).

#### Streaming retrieve

Direct `openai_responses:retrieve(Client, ID, #{stream => true,
starting_after => SequenceNumber}, Options)` sends the cursor to the server. The
[high-level retrieve helper](HELPERS.md#streaming-retrieve) instead accumulates
lifecycle events before filtering locally. These are different operations.

### openai_responses:retrieve/2,3,4

`retrieve(Client, ID)`, `retrieve(Client, ID, Params)` and
`retrieve(Client, ID, Params, Options)` return
`openai_responses:result()`.
`Client` is `openai:client()` and `ID` is a nonempty UTF-8 binary used as one raw
path segment; do not pre-encode it. No `resp_` prefix validation is imposed.

`Params` is `openai_responses:retrieve_params()` with optional `include` (binary
list), `include_obfuscation` (boolean), `starting_after` (integer) and `stream`
(boolean/null/absent). There are no inserted query defaults. `undefined`/`omit`
omit a named parameter; query `null` removes an inherited value at encoding.
Options use `openai_responses:create_options()`: `responses` default or
`{raw,responses}` or `{body,responses}`, optional `body_limits`/`stream_limits`,
extra headers/query/body and existing timing/retry overrides.
Extra query overrides named query before Client merge; arrays use brackets,
ordered pairs retain explicit repetitions. GET sends no JSON body/Content-Type,
including when valid JSON `extra_body` is supplied. `stream=true` supports SSE;
lazy HTTP bodies use `{body,responses}`. Retrieval requires a stored, accessible response; `store=false`
create IDs must not be assumed retrievable.

```erlang
{ok, Response} = openai_responses:retrieve(Client, StoredID),
{ok, RawResponse} = openai_responses:retrieve(
    Client,
    StoredID,
    #{},
    #{response_mode => {raw, responses}}
),
{ok, Parsed} = openai_response:parse(RawResponse).
```

### openai_responses:delete/2,3

`delete(Client, ID) -> {ok, null} | {error, openai:error()}`.
`delete(Client, ID, Options) -> {ok, null | openai_response:response() | openai_body:body()}
| {error, openai:error()}`. Options are `openai_responses:delete_options()`:
the same extras/timing/retry fields and `body_limits`, with `none` default,
`{raw,none}` or `{body,none}`. Body parse returns `{ok, null}`; release it after
use. Body/raw wrappers expose metadata independently of that null value.

Python `cast_to=NoneType` determines the success value, irrespective of empty,
JSON or non-JSON server acknowledgement. It does not decode a `deleted` field.
Raw mode retains the exact body bytes and metadata; repeated parse returns
`{ok,null}` without HTTP. Non-2xx statuses are classified before either cast.
Loaded values survive Client close. Generated `Accept: */*` and the DELETE
backend fallback follow the [detailed contracts](CONTRACTS.md#resource-specific-behavior).

```erlang
{ok, RawDeleteResponse} = openai_responses:delete(
    Client,
    StoredID,
    #{response_mode => {raw, none}}
),
Bytes = openai_response:body(RawDeleteResponse),
Metadata = openai_response:metadata(RawDeleteResponse),
{ok, null} = openai_response:parse(RawDeleteResponse).
```

Server deletion is distinct from `openai:close/1`, which closes local HTTP
resources. The [local lifecycle example](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/responses_create.erl) attempts
deletion in `after`, then closes Client; a failed delete is not successful cleanup.
Python counterparts: [retrieve/delete and raw wrappers](https://github.com/openai/openai-python/blob/81c165b9793f72bc6d5f1d55ba318b2adde8a27f/src/openai/resources/responses/responses.py#L1649),
[query types](https://github.com/openai/openai-python/blob/81c165b9793f72bc6d5f1d55ba318b2adde8a27f/src/openai/types/responses/response_retrieve_params.py).

### openai_responses:cancel/2,3

`cancel(Client, ID)` and `cancel(Client, ID, Options)` return
`openai_responses:result()`. ID is a nonempty raw
UTF-8 binary escaped once. Options are `openai_responses:create_options()`:
`responses` (default), `{raw,responses}` or `{body,responses}`, plus optional
`body_limits`/`stream_limits` and existing extras/timing/retries. Body success
is `{ok, Body}`; parse/release it using the shared Body lifecycle.
There are no named body parameters; `extra_body` can supply JSON properties.

This is server-side cancellation of a background Response, not cancellation of
the local HTTP request. Completion can win the race; inspect the returned status
rather than treating HTTP 200 as proof of cancellation. Deletion remains a
separate server operation.

```erlang
{ok, Result} = openai_responses:cancel(Client, ResponseID),
State = maps:get(<<"status">>, openai_response:to_map(Result)).
```

Python counterpart: [`responses.cancel`](https://github.com/openai/openai-python/blob/81c165b9793f72bc6d5f1d55ba318b2adde8a27f/src/openai/resources/responses/responses.py#L1727).

### openai_responses:compact/2,3

`compact(Client, Params)` and `compact(Client, Params, Options)` return
`openai_responses:result()` for CompactedResponse.
`Params` is `openai_responses:compact_params()`: required `model` (binary or null);
optional `image`, `input`, `instructions`, `previous_response_id`,
`prompt_cache_key`, `prompt_cache_options`, `prompt_cache_retention`, `service_tier`.
No local requirement for input and no invented server defaults.

Options are `openai_responses:compact_options()` with `compaction` default or
`{raw,compaction}` or `{body,compaction}`, optional `body_limits`/`stream_limits`,
and the existing extras/timing/retry fields. Body success is `{ok, Body}` and
must be released. The model has
`id/created_at/object/output/usage` and optional `image`; it is not ordinary
Response. Preserve opaque encrypted output; `output_text` is unsupported.
Standalone compaction does not create an ordinary stored Response to delete.

```erlang
{ok, RawResponse} = openai_responses:compact(
    Client,
    #{
        model => <<"gpt-6-luna">>,
        input => <<"Hi.">>
    },
    #{response_mode => {raw, compaction}}
),
{ok, Compacted} = openai_response:parse(RawResponse),
Window = maps:get(<<"output">>, openai_response:to_map(Compacted)).
```

Python counterpart: [`responses.compact`](https://github.com/openai/openai-python/blob/81c165b9793f72bc6d5f1d55ba318b2adde8a27f/src/openai/resources/responses/responses.py#L1767).
See the [schema and serialization boundaries](CONTRACTS.md#resource-specific-behavior).

### openai_responses_input_tokens:count/2,3

`count(Client, Params)` and `count(Client, Params, Options)` return
`openai_responses:result()` for InputTokenCountResponse.
`Params` is `openai_responses_input_tokens:count_params()`; all twelve fields are
optional: `conversation`, `input`, `instructions`, `model`, `parallel_tool_calls`,
`personality`, `previous_response_id`, `reasoning`, `text`, `tool_choice`, `tools`,
`truncation`. `#{}` matches the pinned SDK no-argument call; the server can reject it.

Options are `openai_responses_input_tokens:count_options()`: `input_token_count`
default, `{raw,input_token_count}` or `{body,input_token_count}`, plus optional
`body_limits`/`stream_limits` and existing extras/timing/retry fields. Body success
is `{ok, Body}`; repeated parse returns the count model until release.
The model has `input_tokens` and `object`; it does not generate an answer or
return a stored Response ID. `output_text` is unsupported.

```erlang
{ok, Count} = openai_responses_input_tokens:count(
    Client,
    #{
        model => <<"gpt-6-luna">>,
        input => <<"Hi.">>
    }
),
Tokens = maps:get(<<"input_tokens">>, openai_response:to_map(Count)).
```

Python counterpart: [`responses.input_tokens.count`](https://github.com/openai/openai-python/blob/81c165b9793f72bc6d5f1d55ba318b2adde8a27f/src/openai/resources/responses/input_tokens.py#L48).
Both new models share buffered body/metadata/request_id, repeated raw parse and
post-Client-close value lifetime. See [contracts](CONTRACTS.md#resource-specific-behavior)
and the [local example](../examples/README.md#count-compaction-and-background-cancellation).

## Chat Completions

See [Chat Completions through Bifrost](integrations/bifrost.md).

Counterparts: pinned Python [`chat.completions`](https://github.com/openai/openai-python/blob/81c165b9793f72bc6d5f1d55ba318b2adde8a27f/src/openai/resources/chat/completions/completions.py)
and its [`stream` helpers](https://github.com/openai/openai-python/blob/81c165b9793f72bc6d5f1d55ba318b2adde8a27f/src/openai/lib/streaming/chat/_completions.py).
These methods reuse Client headers/query/security, retries, timeouts and HTTP errors.
See the [detailed Chat contract](CONTRACTS.md#chat-and-media-streams)
and [local runnable examples](../examples/README.md#chat-completions).

### Buffered Chat methods

| Signature | Parameters | Default successful result |
| --- | --- | --- |
| `openai_chat_completions:create(Client, Params[, Options])` | Map with `model` and `messages`; optional named Chat parameters | `{ok, Response}`; non-strict fallback can return `{ok, Binary}` |
| `openai_chat_completions:retrieve(Client, ID[, Options])` | Nonempty binary, unescaped stored ID | Same buffered result |
| `openai_chat_completions:update(Client, ID, #{metadata => MapOrNull}[, Options])` | Required metadata replacement, including `null` | Same buffered result |
| `openai_chat_completions:delete(Client, ID[, Options])` | Nonempty binary, unescaped stored ID | `{ok, Response}` with ChatCompletionDeleted fields; binary fallback remains possible |

`Client` is `openai:client()`. `Params` accepts atom or binary spellings of named
keys, with duplicates rejected. All 37 named create body parameters are accepted;
see the pinned counterpart for server-side meanings. `undefined`/`omit` omit
typed request fields; `null` is explicit JSON null. Nested application JSON is
not validated against a model. No model, token cap, storage or reasoning defaults
are invented by these methods.

`Options` defaults to `#{}`: `extra_headers`, `extra_query`, `extra_body`,
`timeout`, `total_timeout_ms`, `max_retries`, `follow_redirects`, `body_limits`,
`stream_limits` and `response_mode`.
Body extras override named wire fields; see CONTRACTS for position-specific
omission. Default mode is `chat_completion`, or `chat_completion_deleted` for
delete. `{raw, Mode}` returns an immutable raw Response with original bytes,
metadata and repeatable `openai_response:parse/1`; HTTP errors are classified
before parsing. `{body, Mode}` returns `{ok, openai_body:body()}` for the method's
`chat_completion` or `chat_completion_deleted` cast. Parse can return the model
or the non-strict binary/JSON fallback; release the Body after use. Create with
`stream => true` yields a Stream (raw/Body parse returns the same cursor).
Arbitrary casts remain unsupported. These direct resource modes do not widen
the narrower [parse/stream helper contracts](HELPERS.md).

```erlang
Params = #{
    model => <<"gpt-6-luna">>,
    messages => [
        #{
            <<"role">> => <<"user">>,
            <<"content">> => <<"Reply OK.">>
        }
    ],
    store => false,
    reasoning_effort => <<"none">>,
    max_completion_tokens => 64
},
case openai_chat_completions:create(Client, Params) of
    {ok, Bytes} when is_binary(Bytes) -> {text_fallback, Bytes};
    {ok, Completion} -> openai_response:to_map(Completion);
    {error, Error} -> {error, maps:get(kind, Error)}
end.
```

### Raw Chat streaming

`create/2,3` with `stream => true` returns `{ok, openai_stream:stream()}`;
`response_mode => {raw, chat_completion}` instead returns a raw wrapper. It
parses to the same forward-only cursor each time, including after consumption.
Chunks are JSON maps, with an optional usage-only chunk and `[DONE]` terminator.
Optional `stream_limits` is the same explicit setting used by Responses streams.

```erlang
{ok, RawResponse} = openai_chat_completions:create(
    Client,
    Params#{stream => true},
    #{response_mode => {raw, chat_completion}}
),
{ok, Cursor} = openai_response:parse(RawResponse),
try
    {ok, Cursor} = openai_response:parse(RawResponse),
    openai_stream:consume(Cursor, fun(Chunk) ->
        io:format("Choices: ~p~n", [maps:get(<<"choices">>, Chunk)])
    end)
after
    ok = openai_stream:close(Cursor)
end.
```

### Chat streaming helpers

See [Chat accumulation and typed streaming](HELPERS.md#chat-streaming-helpers).

## Pagination and list resources

The Python `chat.completions.list`, `chat.completions.messages.list` and
`responses.input_items.list` counterparts return immutable Pages here:

| Erlang signature | Named Params, all optional |
|---|---|
| `openai_chat_completions:list(Client, Params[, Options]) -> openai_page:result()` | `'after'`, `limit`, `metadata`, `model`, `order` |
| `openai_chat_completions_messages:list(Client, ID, Params[, Options]) -> openai_page:result()` | `'after'`, `limit`, `order` |
| `openai_responses_input_items:list(Client, ID, Params[, Options]) -> openai_page:result()` | `'after'`, `include`, `limit`, `order` |

IDs are nonempty, unescaped binaries. Params are maps with atom or binary keys;
two spellings of the same name are invalid. Values use the common JSON/query
mapping, including omission/null; no server defaults are inserted. Options have
type `openai_page:resource_options()`: `extra_headers`, `extra_query`,
`extra_body`, `body_limits`, `timeout`, `total_timeout_ms`, `max_retries`, `follow_redirects`,
and `response_mode => page | {raw,page} | {body,page}` (default `page`). Extras override named
query parameters. Resource requests use Bearer security through the Client.
The result is `{ok, Page | RawResponse | Body}` or `{error, Error}`; status errors are classified
before Page parsing. Legacy raw-response headers can also select Raw.

```erlang
{ok, RawResponse} = openai_chat_completions:list(
    Client,
    #{limit => 1},
    #{response_mode => {raw, page}}
),
{ok, Page} = openai_response:parse(RawResponse),
% same value, no HTTP
{ok, Page} = openai_response:parse(RawResponse),
Items = openai_page:items(Page).
```

Token pages may be empty while `has_more=true` and `next` identifies a continuation; do not stop solely because `items/1` is empty. With absent/null `has_more`, empty data still stops ordinary traversal. Continuations from a parsed raw/Body page normally return an ordinary Page; Client-default raw markers can still affect that later request.

Use `has_next_page/1` before ordinary traversal and `get_next_page/1` to fetch
explicitly. [Page folds](HELPERS.md#iteration-and-lifetime-helpers) compose lazy
traversal and early stopping; repeated traversals may repeat HTTP requests.

| Page function | Result |
|---|---|
| `items(Page)` | List of model Response values or JSON-native items; safe error for non-iterable data |
| `metadata(Page)` | This page's HTTP metadata |
| `has_next_page(Page)` | `boolean() | {error, Error}` |
| `next_page_info(Page)` | `null | {params, Query} | {url, Binary} | {json, Map} | {error, Error}` |
| `get_next_page(Page)` | `{ok, Page | RawResponse | Body} | {error, Error}`; parse/release wrappers according to their mode |
| `to_map(Page[, Options])`, `to_json(Page[, Options])` | API data map/JSON binary or safe error; common model serialization options |

Loaded items, serialization, metadata and raw parse survive Client close.
Following a page requires its originating HTTP context to remain open.
No continuation returns `no_next_page` without HTTP. Client-default raw markers
also apply to later requests; see the [pagination contract](CONTRACTS.md#pagination).

`openai:get_api_list(Client, Path, Options) -> openai_page:result()` maps Python
`get_api_list` with required `page_kind => single | cursor | conversation_cursor |
next_cursor | token` and `item_mode => openai_page:item_mode()`, including
`json`, `chat_completion`, `chat_completion_store_message` and `response_item`.
The exported finite type also lists the implemented Files/media/platform/admin
item casts. The `openai_page:options()` type
also accepts `method` (default `get`), `query`, `headers`, `json`, `body`,
`security` and request timeout/retry/redirect options. It reuses Client URL and
credential policies; it does not instantiate arbitrary Python classes.

Pinned sources: [pagination.py](https://github.com/openai/openai-python/blob/81c165b9793f72bc6d5f1d55ba318b2adde8a27f/src/openai/pagination.py),
[messages](https://github.com/openai/openai-python/blob/81c165b9793f72bc6d5f1d55ba318b2adde8a27f/src/openai/resources/chat/completions/messages.py),
[input_items](https://github.com/openai/openai-python/blob/81c165b9793f72bc6d5f1d55ba318b2adde8a27f/src/openai/resources/responses/input_items.py).
See the [runnable local example](../examples/README.md#pagination).

## Lazy HTTP bodies

[Body lifetime, fold and file helpers](HELPERS.md#iteration-and-lifetime-helpers)
compose these primitives; `read`, `parse` and iterator pulls remain core APIs.

All implemented Chat Completions and Responses resource methods accept
`response_mode => {body, Mode}` in their existing Options argument. For list
methods Mode is `page`; other modes are the method's ordinary model or `none`.
Client request/verb methods also accept `{body,json|text|binary|none}` and the
existing model casts. In the canonical helper-marker lane, a successful call returns `{ok, openai_body:body()}` after
headers, before reading the body. HTTP errors are read and classified first.
This maps Python `.with_streaming_response`, **not** semantic SSE by itself.
See the [pinned wrapper](https://github.com/openai/openai-python/blob/81c165b9793f72bc6d5f1d55ba318b2adde8a27f/src/openai/_response.py)
and [detailed contract](CONTRACTS.md#body-cache-close-and-release).

```erlang
{ok, Body} = openai_chat_completions:retrieve(
    Client,
    ID,
    #{response_mode => {body, chat_completion}}
),
try
    {ok, Bytes} = openai_body:read(Body),
    {ok, Completion} = openai_body:parse(Body),
    ok = openai_body:close(Body),
    {ok, Completion} = openai_body:parse(Body)
after
    ok = openai_body:release(Body)
end.
```

| Function | Result / purpose |
|---|---|
| `read(Body)`, `content(Body)` | `{ok,binary()}` decoded bytes; read materializes/cache, content is cache-only |
| `text(Body)` | `{ok,binary()}` decoded UTF-8 text |
| `json(Body)` | `{ok,JSONValue}`; JSON byte encoding is independent of Content-Type charset |
| `parse(Body)`, `parse(Body,Mode)` | `{ok,Response|Page|JSONValue|binary()|null|Stream}` according to the finite resource cast; non-strict model fallback retained |
| `metadata(Body)`, `is_closed(Body)` | metadata map / boolean |
| `iter_bytes(Body[, Options])`, `iter_raw(Body[, Options])` | `{ok,Reader}` decoded/original entity bytes |
| `iter_text(Body[, Options])`, `iter_lines(Body)` | `{ok,Reader}` UTF-8 text/lines without delimiters |
| `next(Reader)` | `{ok,Chunk,NextReader}` / `eos`; use NextReader for continuation |
| `close(Body)` | `ok`; confirms network cleanup, retains full cache/parser buffers |
| `release(Body)` | `ok`; finally closes I/O/cursors, frees cache, confirms owner DOWN |

All operations can return `{error,openai:error()}`. Iterator Options support
`chunk_size => positive_integer() | null | undefined`; bytes count bytes, text
counts Unicode characters. Partial iteration does not create full cache: later
read/parse returns `stream_consumed`. Always continue with NextReader: reusing
an older streaming Reader returns `stream_consumed`. Full read permits repeated cached access
after Body/Client close, until release. `stream=>true` resource parse returns
the same raw SSE Stream cursor on every parse, including after `openai_stream:close/1`;
it never rewinds or issues another HTTP request.

As in HTTPX, `iter_raw` does not replay a completed read cache: its next pull
returns `stream_consumed`. Use bytes/text/lines for cached iteration. Page Body
parse supports its original Page cast; alternate finite casts return
`unsupported_option`, rather than bypassing the Page post-parser. Use `json(Body)`
for JSON-native Page data.

Read/parse/iterator pulls belong to the creating process; close/release can be
called by another process. Metadata and materialized immutable values are shareable.
Mixed-case ordered headers preserve the pinned raw-marker escape lanes: an
effective exact `true` returns the existing raw wrapper, an empty marker the
ordinary result; other nonempty markers give a fully read Body for non-SSE.
The ordinary helper sets canonical `X-Stainless-Raw-Response: stream`.

Request-only `body_limits => #{raw_bytes=>ByteLimit, decoded_bytes=>ByteLimit,line_bytes=>ByteLimit}` is
optional; each field defaults to unbounded (`null`/`undefined`), zero permits
zero bytes. No new timeout defaults. Full read/text/json/parse intentionally
materialize data; iterators pull gradually. See [runnable local example](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/http_body.erl).

## Realtime raw WSS

### openai_realtime:connect/2

`openai_realtime:connect(Client, Options) -> {ok, Connection} | {error, openai:error()}`.
`Connection` is an opaque `openai_realtime_connection:connection()`; the call
returns after verified TLS and WebSocket upgrade. Python counterpart:
[`client.realtime.connect(...).enter()` / async context entry](https://github.com/openai/openai-python/blob/81c165b9793f72bc6d5f1d55ba318b2adde8a27f/src/openai/resources/realtime/realtime.py#L115).
There is no separate async Client. [Deferred managers](HELPERS.md#websocket-workflows)
provide explicit pre-open buffering without changing this eager entry point.

`Options` (`openai_realtime:connect_options()`) supports optional binary `model`
and `call_id` (`omit`/`undefined` means absent), `extra_query` and `extra_headers`
(the existing query/map and ordered header-pair types, empty by default).
`extra_query` can override model; explicit call_id overrides the query call_id.
Neither is locally required. `websocket_connection_options` accepts the
[bounded native subset](#websocket-connection-options), and `on_reconnecting`
is `null` by default. Opt in with a one-argument reconnect
callback and optional `max_retries` (5), `initial_delay_ms` (500) and
`max_delay_ms` (8000); see [recovery policy](CONTRACTS.md#wss-reconnect-and-credential-refresh).
Other native settings return `unsupported_option`.
`total_timeout_ms` is an opening-only Erlang extension: nonnegative milliseconds
or null, absent/undefined inherits the Client total. It covers config/startup
elapsed time, callback and network opening. Opt-in recovery keeps that original
absolute deadline; it is not a limit on an uninterrupted open session.
Supervisor queue waiting still has no hard caller deadline.

```erlang
{ok, Connection} = openai_realtime:connect(
    Client,
    #{
        model => <<"gpt-realtime">>,
        total_timeout_ms => 15000
    }
).
```

Direct WSS and HTTP/HTTPS CONNECT use the existing checked transport. Proxy
and target CA/client certificates remain separate; target CA/hostname verification
is mandatory. SOCKS remains blocked. X.509 workload connections retain the API
origin/header preflight and do not send certificates to a foreign WS override. A live HTTP Client is needed for opening; an opened Connection survives
`openai:close/1`. Opening owner death cancels a pending connect; no separate connect
cancel API is provided. Credentials are resolved before each handshake, including
Authorization override/removal. Admin key is never an automatic fallback; as in
Python Realtime, an admin-only Client or empty callback may send no Authorization
and receive a server authentication error. Header overrides still apply.

Errors include safe `invalid_argument`, `unsupported_option`,
`credential_provider_failed`, `connection_error`, `timeout` and `closed`.
Rejected HTTP upgrades use the existing status Error classification with original
body/metadata. No handshake redirect following or automatic retry occurs.
Detailed URL, credential, timing and queue differences are in
[CONTRACTS](CONTRACTS.md#raw-realtime-websockets).

### openai_realtime_connection

| Function | Result and parameters |
|---|---|
| `send_raw(Connection, {text, UTF8Binary} \| {binary, Bytes})` | `ok \| {error, Error}`. Explicit Python str/bytes mapping; no JSON serialization. `ok` confirms transport send completion, not server receipt. |
| `recv_bytes(Connection)` | `{ok, binary()} \| {error, Error}`. Original bytes of one complete application message; no read timeout. Only the opening owner may receive. |
| `recv_bytes(Connection, TimeoutMsOrNull)` | Same result. Erlang extension: nonnegative milliseconds/null; zero polls already-buffered data. Timeout preserves undelivered data. |
| `close(Connection)` | `ok \| {error, Error}`. Defaults code 1000 and empty reason; any holder may close. |
| `close(Connection, #{code => Code, reason => UTF8Binary})` | Same result; valid RFC client code, reason at most 123 bytes. Active success confirms resource/driver DOWN. Repeat close is safe. |

All functions above belong to `openai_realtime_connection`.

```erlang
try
    %% Event bytes are supplied by the application; this example does not
    %% imply that this event is valid for every OpenAI session/model.
    ok = openai_realtime_connection:send_raw(Connection, {text, EventBytes}),
    openai_realtime_connection:recv_bytes(Connection, 5000)
after
    ok = openai_realtime_connection:close(Connection)
end.
```

Raw server JSON error events are bytes, not automatic SDK errors or a reason to
close. Peer normal close returns `closed` after queued messages; abnormal closure
returns `connection_error`, with available `ws_close` code/reason. Non-owner reads
return `not_owner`. Queue exhaustion/oversized messages are explicit errors;
see the fixed [buffer budgets](CONTRACTS.md#raw-realtime-websockets).
Typed `send/recv/parse_event`, handlers and the namespaces below use this same
transport. Complete native-backend parity is not implied. Python counterparts:
[`RealtimeConnection`](https://github.com/openai/openai-python/blob/81c165b9793f72bc6d5f1d55ba318b2adde8a27f/src/openai/resources/realtime/realtime.py#L762),
[`send_raw/close`](https://github.com/openai/openai-python/blob/81c165b9793f72bc6d5f1d55ba318b2adde8a27f/src/openai/_websocket_connection.py#L250).
Use the [runnable local echo example](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/realtime_raw.erl) with the
[commands](../examples/README.md#local-raw-realtime-wss) to exercise this subset
without contacting OpenAI.

## Webhooks

### openai_webhooks:verify_signature/3,4

Signatures:

- `verify_signature(Client, Payload, Headers) -> ok | {error, openai:error()}`.
- `verify_signature(Client, Payload, Headers, Options) -> ok | {error, openai:error()}`.

`Client` is an `openai:client()`, `Payload` the original UTF-8 binary HTTP body,
and `Headers` an ordered list of `{binary(), binary()}` pairs. Pass the bytes
received, without decoding/re-encoding JSON. Verification is local: it makes no
request, invokes no Bearer provider, and remains available after HTTP Client close.

Options (`openai_webhooks:options()`) are `secret => binary() | null | undefined`
and `tolerance => integer()`. An absent/null/undefined secret uses the Client's
immutable snapshot. An explicit binary overrides it. An empty decoded key returns `invalid_argument`. Tolerance
is **seconds**, default `300`; the boundaries are inclusive. Negative tolerance
rejects every timestamp. Unknown options and invalid inputs, missing secret/header,
invalid UTF-8 or malformed secret encoding return `invalid_argument`.
Invalid/stale/future timestamps and signature mismatches return
`invalid_webhook_signature`. Errors do not include inputs.

```erlang
%% OriginalBody and IncomingHeaders come from your HTTP receiver.
openai_webhooks:verify_signature(Client, OriginalBody, IncomingHeaders),
openai_webhooks:verify_signature(
    Client,
    OriginalBody,
    IncomingHeaders,
    #{
        secret => <<"whsec_c3ludGhldGlj">>,
        tolerance => 300
    }
).
```

See the [runnable synthetic example](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/webhook_signature.erl) and
[detailed contract](CONTRACTS.md#webhook-verification).
Python counterparts: synchronous `client.webhooks.verify_signature(...)` on both
[`OpenAI` and `AsyncOpenAI`](https://github.com/openai/openai-python/blob/81c165b9793f72bc6d5f1d55ba318b2adde8a27f/src/openai/resources/webhooks/webhooks.py#L511).
### Webhook endpoints and events

Webhook endpoint methods use an ordinary project bearer credential; no automatic
Admin-key fallback.
Endpoint IDs are nonempty binaries. Params accept known atom or binary keys;
unknown keys are rejected, with `extra_body` available for explicit wire extras.

| Erlang API | Required/optional Params | HTTP / normal result |
|---|---|---|
| `openai_webhooks:create/2,3` | Required `name`, `url`, `event_types` | POST `/webhook_endpoints`; Response with signing secret |
| `openai_webhooks:retrieve/2,3` | Endpoint ID | GET `/webhook_endpoints/{id}`; Response |
| `openai_webhooks:update/3,4` | Endpoint ID, optional `name`, `url`, `event_types` | POST `/webhook_endpoints/{id}`; Response |
| `openai_webhooks:list/1,2,3` | Optional `'after'` (binary/null), `limit` (integer) | GET `/webhook_endpoints`; cursor Page |
| `openai_webhooks:delete/2,3` | Endpoint ID | DELETE `/webhook_endpoints/{id}`; deleted-object Response |
| `openai_webhooks:rotate_secret/2,3,4` | Endpoint ID, optional `keep_old_secret_active_for_24_hours` | POST `/webhook_endpoints/{id}/rotate_secret`; Response with new secret |
| `openai_webhooks:test/3,4` | Endpoint ID, required `event_type` | POST `/webhook_endpoints/{id}/test`; test-result Response |
| `openai_webhooks_event_types:list/1,2` | No Params | GET `/webhook_event_types`; ordinary Response, not Page |

Signatures put Client first, endpoint ID next where needed, Params next where
listed, Options last. For `list/2` and `rotate_secret/3` the last map is Params;
use `/3` and `/4` respectively for request Options. No-Params overloads omit server
defaults. List has a server default limit of 20; the SDK does not inject it.
Update replaces the entire supplied event-types set. Rotation defaults to immediate
old-secret invalidation; explicit true keeps it valid for 24 hours.

Each method supports normal, raw and Body through `request_options()` with its
finite `response_mode`: `webhooks_create`, `webhooks_retrieve`, `webhooks_update`,
`webhooks_delete`, `webhooks_rotate_secret`, `webhooks_test`,
`webhooks_event_types_list`, and `page` for endpoint lists. For example:

```erlang
{ok, EndpointBody} = openai_webhooks:retrieve(
    Client,
    <<"whe_owned_example">>,
    #{response_mode => {body, webhooks_retrieve}}
),
try
    {ok, Endpoint} = openai_body:parse(EndpointBody),
    openai_response:to_map(Endpoint)
after
    ok = openai_body:release(EndpointBody)
end.
```

Options, limits, errors and lifecycle follow the existing per-resource contracts:
normal returns immutable Response/Page; raw parses without a second HTTP request;
Body requires release. These JSON endpoints do not return semantic SSE streams.
Webhook testing returns `success=true` when the test completed, even if the receiver
returned an error status; inspect `status_code` and the actual delivery separately.
Create/rotation return sensitive signing secrets: never log their bodies or persist
unredacted captures. Deleting an endpoint is a remote operation, not Client cleanup.

Local event parsing is described under [webhook unwrap](HELPERS.md#webhook-unwrap).

Organization endpoints use `openai_admin_organization_webhooks` with the same create/retrieve/update/list/delete/rotate_secret/test arities, and `openai_admin_organization_webhooks_event_types:list/1,2`. They require `admin_api_key` and use `/organization/webhook_endpoints` and `/organization/webhook_event_types`; an ordinary project key is not a fallback. Organization list also accepts `order => <<"asc">> | <<"desc">>`. Non-page modes are `admin_webhooks_create`, `admin_webhooks_retrieve`, `admin_webhooks_update`, `admin_webhooks_delete`, `admin_webhooks_rotate_secret`, `admin_webhooks_test` and `admin_webhooks_event_types_list`; list uses `page`. Organization creation and secret rotation force `max_retries=0`, including when Client/request options enable retries, because the secret is returned once. After a lost response, reconciliation is an explicit application action; these methods do not list endpoints or rotate secrets automatically.

Organization health resources require admin credentials. `openai_admin_organization_health_alert_rules` provides `create/2,3` (required `condition`, `name`), `retrieve/2,3`, `update/3,4` (required `expected_version`), `list/1,2,3` and `delete/3,4` (required `expected_version`). `openai_admin_organization_projects_health_alert_rules` provides `create/3,4`, `retrieve/2,3`, `update/3,4`, `list/2,3,4` and `delete/3,4`; project create/list take ProjectID, while item operations take `#{project_id => ProjectID, alert_rule_id => RuleID}`. DELETE carries `expected_version` in query, not in a JSON body. List accepts `enabled`, `limit`, `page`, `type` and returns a token Page; the response's `next` token is sent as `page` on explicit continuation. There is no automatic pagination.

Health rule conditions are `error_rate`, `prompt_cache_hit_rate`, `rate_limit_utilization` or `service_tier_fallback_rate`; the service validates thresholds, windows and policy combinations. Optional create values can be null, and nested omission is preserved. Update omission leaves settings unchanged; an empty `notifications` object requests the documented channel reset. `openai_admin_organization_health_alerts:retrieve/2,3` takes AlertID; `openai_admin_organization_projects_health_alerts:retrieve/2,3` takes `#{project_id => ProjectID, alert_id => AlertID}`. Their immutable alert snapshots contain typed dimensions, a discriminated measurement and an evaluation window. Modes are `admin_health_rule`, `admin_health_rule_deleted`, `admin_health_alert` and `page` for lists, including corresponding raw/Body wrappers.

Text watermarking uses `openai_admin_organization_text_watermarking:retrieve/1,2,update/2,3` and `openai_admin_organization_projects_text_watermarking:retrieve/2,3,update/3,4`. Both require admin credentials; project methods take ProjectID after Client. Update accepts `enabled_model_ids` (an empty list disables selection); project update also accepts `source` for organization inheritance or project override. Omitted IDs are not replaced with an empty list. The service validates eligibility. Modes are `admin_text_watermarking` and `admin_projects_text_watermarking`, with normal/raw/Body support.

## Responses WSS frames

`openai_responses_connection:connect/2` and
`openai_beta_responses_connection:connect/2` reuse the direct verified WSS
transport at `/responses`. They return `{ok, Connection}` or a safe error; no
new HTTP resource endpoint, implicit frame replay or tool execution is added.
The shared transport supports the same opt-in reconnect contract.

| Public method | Result / frame |
|---|---|
| `openai_responses_connection:create(Connection, Params)` | `ok` after sending a finite typed `response.create` frame; Params include `model`, `input`, `store` and the supported Responses fields. This does not wait for model completion. |
| `openai_responses_connection:steer(Connection, #{input => <<"Continue">>, previous_response_id => <<"resp_example">>})` | `ok` after sending the corresponding steer frame. Both named fields are required. |
| `openai_beta_responses_connection:create/2` and `openai_beta_responses_connection:steer/2` | The pinned Beta frame contracts, using the same connection mechanism. |
| `openai_beta_responses_connection:inject(Connection, #{input => [], response_id => <<"resp_example">>})` | `ok` after sending an inject frame. Both named fields are required. |
| `openai_responses_connection:recv_bytes(Connection)` and `/2` with a millisecond timeout | `{ok, RawMessageBytes}` or a safe error. The Beta module provides the same functions. |
| `openai_responses_connection:close(Connection)` | `ok` after the existing connection cleanup contract; the Beta module has the same function. |

Connection options retain explicit extra headers/query and total timeout controls.
`websocket_connection_options` supports only the bounded subset below. Reconnect
is opt-in and refreshes provider/workload credentials before a new handshake.
Use the [explicit accumulator/session helpers](HELPERS.md#websocket-workflows)
for typed server-event accumulation.
WSS ownership, close and provider/proxy/TLS behavior remain those of the
[raw connection contract](CONTRACTS.md#raw-realtime-websockets); opening these
connections does not establish cloud coverage or WSS transport-option parity.

## Typed WebSocket protocols

Stable and Beta Responses WSS `create/2` expose the pinned `background_options` and `storage_routing` fields, including nested omission, alongside `reasoning.experimental.persistent`. These builders serialize client events; exposing a field does not change the server's HTTP-only background-execution rules or confirm server acceptance.

Responses audio buffers use `openai_responses_connection_content_part_buffer:create/2,append/2,delete/2` and the corresponding `openai_beta_responses_connection_content_part_buffer` functions. Each takes an open Connection and Params. Create requires `buffer_id` and `content`, append requires `buffer_id` and binary base64 `data`, and delete requires `buffer_id`; all accept optional `stream_id`. Content is `#{<<"type">> => <<"input_audio">>, <<"format">> => #{<<"type">> => <<"audio/pcm">>, <<"sample_rate">> => 16000}}` for raw PCM, or a declared encoded audio format. Omission is transformed in the declared nested positions; no file is read or transferred implicitly by these helpers. Send success is local admission, so wait explicitly for `content_part_buffer.created`/`.appended` acknowledgements before dependent operations. There is no automatic append replay, polling or response creation. Connection-local audio is subject to the [deferred-queue reconnect restriction](CONTRACTS.md#wss-reconnect-and-credential-refresh).

These are WSS entry points, not additional HTTP resource operations. Each returns
`{ok, Connection}` after checked target TLS and upgrade, or `{error, Error}`.
No namespace owns a browser, media device or automatic tool executor.

| Entry point | Route and required named arguments | Connection module |
|---|---|---|
| `openai_realtime:connect/2` | `/realtime`; optional binary `model`/`call_id` | `openai_realtime_connection` |
| `openai_responses:connect/2` | `/responses` | `openai_responses_connection` |
| `openai_beta_responses:connect/2` | `/responses`, pinned Beta event schemas | `openai_beta_responses_connection` |
| `openai_live:connect/2` | `/live/sessions` | `openai_live_connection` |
| `openai_live_forks:connect/2` | `/live/sessions/{session_id}/fork`; binary `session_id`, escaped as one path segment | `openai_live_forks_connection` |
| `openai_live_sideband:connect/2` | `/live/sessions/{session_id}/attach`; binary `session_id`, optional boolean `graceful_close` | `openai_live_sideband_connection` |
| `openai_realtime_translations:connect/2` | `/realtime/translations`; binary `model` | `openai_realtime_translations_connection` |

The retired `OpenAI-Beta: realtime=v1` interface is excluded. Beta Responses and
stable Realtime remain separate supported namespaces. Connection options retain
extra query/headers, explicit recovery and total opening budgets; no handshake
redirect following or implicit inference retries are added.

Each Connection module exposes `send/2`, `send_raw/2`, `recv/1,2`, `recv_bytes/1,2`,
`parse_event/1`, `on/3`, `off/3`, `once/3`, `dispatch_events/1` and `close/1,2`.
Typed sends accept an immutable Response or an event map, preserving the pinned
client-event transformation, omission and binary wire keys. Nested resource
modules build the same events: session update/start/close, conversation item
create/retrieve/delete/truncate, response create/cancel, audio buffer
append/commit/clear/mute/unmute, Live decision/response item controls,
instructions/commentary/thinking, output fixture play and sideband DTMF.
Use each method's spec for its concrete fields; the pinned
[mapping](PYTHON-ERLANG-API-MAPPING.md) identifies every method. These operations
send frames; server-side state/fixture constraints are not simulated as local
device actions.

`recv/1,2` and pure `parse_event/1` return `{ok, Event}`. Model-shaped events use
immutable `openai_response` projections, including repeatable `to_map/1,2`;
JSON-native scalars/lists preserve pinned fallback behavior. Unknown
event fields remain available. These values have no HTTP status/request ID and
do not need close. Malformed JSON returns `invalid_response`.

Typed and raw receives consume the same owner-bound queue. A claimed Responses
session owns that reader and direct Connection reads return `busy`. Timeout
arguments are milliseconds, `null` unlimited, `0` an immediate buffered attempt.
Callbacks run serially in the dispatching caller, outside the transport actor;
specific handlers precede generic `<<"event">>` handlers. Duplicates are retained,
`off/3` removes one match, and `once/3` removes its registration before callbacks.
An unhandled protocol error becomes `api_error`; a handler exception becomes
safe `callback_failed`. A mismatched namespace handle fails before wire or close.

### WebSocket connection options

`websocket_connection_options` is a strict map, not a pass-through Gun/Python
options object. TLS verification remains mandatory.

| Key | Default and units | Accepted values and behavior |
|---|---|---|
| `max_size` | 1048576 bytes per received complete message | Positive integer; `null`/`0` reject. Does not change the 1 MiB send-message cap. |
| `max_queue` | 16 received complete messages | Positive integer; `null`/`0` and watermark tuples reject. Gun credits pause subsequent socket reads. A coalesced packet can exceed credits; crossing the bounded SDK queue fails explicitly rather than spilling without limit. |
| `open_timeout` | 10 seconds | Nonnegative number rounded up once to milliseconds; `null` disables this phase, `0` fails immediately. Does not disable total budgets. |
| `close_timeout` | 10 seconds | Nonnegative seconds rounded up to milliseconds; `null` removes the peer-close phase limit, `0` skips grace. Confirmed resource cleanup remains separate. |
| `ping_interval` | 20 seconds | Positive seconds rounded up to milliseconds; `null` disables heartbeat, `0` rejects. This does not implement a pong deadline. |

Without size/queue overrides the aggregate receive queue remains capped at 1 MiB.
If either is supplied, its byte bound is the resolved `max_size * max_queue`,
without preallocation. The count is complete messages, unlike Python backend
frame-watermark semantics. Unlimited sizes, zero heartbeat and arbitrary native
objects are intentionally not approximated. Unsupported `ping_timeout`, SSL,
socket/factory, compression, subprotocol and watermark options return
`unsupported_option`; invalid supported values return `invalid_argument` before
credentials/network. Configure approved CA/proxy/client identity through the
existing Client options. Full native-option parity remains open.

`max_queue_size` is a separate outgoing byte budget: 1048576 by default, 2097152
for Live/forks/sideband. It is not a receive-message count. The established driver
also retains its bounded send count and existing write/cleanup deadlines.

## Response values

`openai_response:parsed(Response)` returns `{ok, #{values := [{Path, Value}]}}`
or a safe error for supported parsed values. It only reads already-derived
values; [resource parsing helpers](HELPERS.md#buffered-structured-parsing)
perform schema/validator workflows.

`openai_response:construct(Data, Mode)` returns `{ok, Response}` or a safe
error for the finite supported model modes, without HTTP. It adds no server
metadata: for example `construct(EventMap, stream_event)` wraps an already
decoded event; it does not open or accumulate a stream.

`openai_response:response()` is an opaque immutable value, without a process.
Public Client requests and buffered Responses create/retrieve produce these values.
The examples below describe operations on a
Response obtained through that pipeline. Values remain usable after Client close.

| Function | Return type | Example value |
|---|---|---|
| `openai_response:to_map(Response)` | `map() \| {error, openai:error()}` | `#{<<"id">> => <<"resp_example">>}` |
| `openai_response:to_map(Response, Options)` | `map() \| {error, openai:error()}` | With `#{exclude_null => true}`, omit null model fields |
| `openai_response:to_json(Response)` | `binary() \| {error, openai:error()}` | UTF-8 JSON, indent 2 |
| `openai_response:to_json(Response, Options)` | `binary() \| {error, openai:error()}` | `#{indent => compact}` selects compact JSON |
| `openai_response:metadata(Response)` | `openai_response:metadata() \| {error, openai:error()}` | `#{status => 200, headers => [], request_id => undefined}` |
| `openai_response:request_id(Response)` | `binary() \| undefined \| {error, openai:error()}` | `<<"req_example">>` or `undefined` |
| `openai_response:body(Response)` | `binary() \| {error, openai:error()}` | Original buffered bytes, including for a model value |
| `openai_response:read(Response)` | `{ok, binary()} \| {error, openai:error()}` | Decoded buffered bytes, without HTTP |
| `openai_response:text(Response)` | `{ok, binary()} \| {error, openai:error()}` | Existing content/charset decoding to text |
| `openai_response:json(Response)` | `{ok, JSONValue} \| {error, openai:error()}` | Decode JSON bytes, without inserting model defaults |
| `openai_response:parse(RawResponse)` | `{ok, Parsed} \| {error, openai:error()}` | A model/binary wrapper, JSON-native value or decoded UTF-8 binary text, according to the stored mode and non-strict rules |
| `openai_response:output_text(Response)` | `binary() \| {error, openai:error()}` | `<<"hello">>` or `<<>>` when no output text exists |

The model-based helpers accept the audited ordinary Responses subset.
`openai_response:options()` has boolean `use_api_names`, `exclude_unset`,
`exclude_defaults` and `exclude_null`; defaults are respectively `true`, `true`,
`false`, `false`. `openai_response:json_options()` additionally accepts
`indent => non_neg_integer() | compact`. `exclude_null` omits applicable null model
fields; the former `exclude_none` name returns `unsupported_option`, without an alias.
For example: `openai_response:to_map(Model, #{exclude_null => true})`.
An option is not silently ignored when
the selected nested model lacks its required descriptor: return `unsupported_option`.
`to_map`/`to_json` reject native fallback values and binary/raw wrappers rather
than inventing model objects.
Chat, Page and basic-resource descriptors also accept `mode => native` (default)
or `mode => json` in `to_map`. The old name `python` is unsupported, without an
alias. `to_json` selects JSON serialization directly and does not accept `mode`.
The ordinary Responses subset retains its existing serialization-option limits.
Default/API-name serialization retains unknown input extras, including literal
`schema_` or `async_` keys. Existing field/default and exclusion rules still apply.
The optional `use_api_names => false` projection can be lossy: an extra `schema_`
or `async_` can collide with a renamed field. Use API names to retain those
distinct keys; raw bytes remain available separately.
Metadata is never part of API data. `output_text` concatenates only
the `<<"text">>` values of `output_text` content within output messages, in order, skipping null text,
without separators; it does not search arbitrary dictionaries for text.

Python counterparts: [`BaseModel.to_dict/to_json`](https://github.com/openai/openai-python/blob/81c165b9793f72bc6d5f1d55ba318b2adde8a27f/src/openai/_models.py),
[`Response.output_text`](https://github.com/openai/openai-python/blob/81c165b9793f72bc6d5f1d55ba318b2adde8a27f/src/openai/types/responses/response.py).
See [value contracts](CONTRACTS.md#values-presence-and-serialization) for the
descriptor boundary, JSON-native differences and raw modes. A runnable public
request/Response example is available in [responses_create.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/responses_create.erl).

## Options

Clients, including Azure and Bedrock, accept `on_retry` and `on_call_finished`
as one-argument functions. Copies inherit callbacks and `null` clears a callback.
See [retry events and budgets](CONTRACTS.md#timeouts-and-retries).
HTTP metadata can include a `call_summary` map even without callbacks.

`openai_response:session_cyber_access_program/1` reads the explicit Agent session
selection as a binary or returns `null`. It leaves omitted response fields absent.

Options are maps with only the atom keys below. Unknown or binary keys return
`unsupported_option`; invalid values or a non-map return `invalid_argument`.

Gun is the default HTTP transport. A trusted application adapter can be supplied
through `http_client`; see [adapter callbacks](#trusted-http-adapters). This is a
typed Erlang contract, not acceptance of arbitrary Python HTTPX objects. Copies
share the adapter and cannot replace it, including with `null`.

| Key | Accepted value | `new/1` default | `with_options/2` when absent/`undefined` |
|---|---|---|---|
| `provider` | Factory value from `openai_providers:vertex/1` or `bedrock/1`; see supported modes below | `null`; account credential/routing environment is not inherited by a provider | Preserve factory, configure a fresh auth view; explicit `null` exits provider mode |
| `workload_identity` | Subject/X.509 identity map or explicit `openai_auth:auth()`; see below | `null`; a configured identity suppresses API-key environment fallback | Preserve identity; ordinary identity copies have independent caches; an explicit Auth is shared |
| `api_key` | UTF-8 binary without NUL/CR/LF, callback, `null` or `undefined`; empty needs another configured credential | Absent/null/undefined reads `OPENAI_API_KEY` once; explicit empty does not | Null/empty/undefined inherits the ordinary key or callback; subject-auth transition is described [below](#subject-workload-authentication) |
| `admin_api_key` | UTF-8 binary without NUL/CR/LF, including empty, or `null`/`undefined`; no callable | Read `OPENAI_ADMIN_KEY` for absent/`null`/`undefined` | Inherit; inherited null re-reads environment |
| `webhook_secret` | UTF-8 binary (including empty), `null` or `undefined`; no callable | Read `OPENAI_WEBHOOK_SECRET` for absent/`null`/`undefined` | Inherit; an inherited null re-reads environment; explicit empty also inherits |
| `websocket_base_url` | HTTPS/WSS binary URL (query allowed), empty binary, `null` or `undefined` | Derive from effective HTTP base; no dedicated environment variable | Inherit for absent/undefined/null/empty; a nonempty explicit URL replaces WS routing |
| `base_url` | Absolute HTTPS URL or [explicit HTTP](integrations/ollama.md) without userinfo/query/fragment | Absent/null/undefined reads HTTPS-only `OPENAI_BASE_URL`, otherwise default OpenAI URL | HTTPS copies inherit on null/empty/undefined. Use a separate client to change an HTTP endpoint |
| `data_residency` | `<<"global">>`, `<<"us">>`, `<<"eu">>`, `<<"ae">>`, `<<"au">>`, `<<"in">>`, `<<"jp">>`, `null` or `undefined` | Absent/`null`/`undefined`: no region selection | Preserve URL when absent/`null`/`undefined`; a region replaces it |
| `organization` | UTF-8 binary without NUL/CR/LF (including empty), `null` or `omit` | Read `OPENAI_ORG_ID` for absent/`undefined`/`null`; otherwise use the explicit value | Inherit; an inherited `null` reads environment again |
| `project` | Same values as `organization` | Read `OPENAI_PROJECT_ID` for absent/`undefined`/`null`; otherwise use the explicit value | Inherit; an inherited `null` reads environment again |
| `default_headers` | Ordered `{binary(), binary() \| omit \| undefined}` pairs or `null`; values are ready header bytes | Merge environment and explicit pairs; null means no explicit pairs | Null inherits; pairs merge and re-read header environment |
| `set_default_headers` | Same pairs or `null`, only in `with_options/2` | Rejected with `unsupported_option` | Null inherits; empty list clears inherited pairs; environment still applies |
| `default_query` | Binary-key query map or `null` | Empty map; no query environment variable | Null inherits; map merges shallowly |
| `set_default_query` | Same map or `null`, only in `with_options/2` | Rejected with `unsupported_option` | Null inherits; empty map clears; map replaces inherited query |
| `follow_redirects` | Boolean | `true`, matching the Python SDK wrapper | Preserve inherited value |
| `max_redirects` | Nonnegative integer | `20` | Preserve inherited value |
| `max_retries` | Nonnegative integer; booleans and `null` are invalid | `2` (up to three attempts) | Preserve inherited value; `0` disables retries |
| `tls` | Typed TLS map; see below | System trust, subject to certificate environment | Preserve loaded settings; an explicit map replaces TLS settings |
| `trust_env` | Boolean | `true` for certificate environment and frozen environment proxy discovery | Preserve captured proxy routes; explicit changes re-resolve TLS environment settings |
| `proxy` | `null`, HTTP/HTTPS binary URL or typed proxy map | Frozen environment discovery when absent and trusted; explicit `null` is direct | Preserve captured routes; explicit `null` selects direct transport |
| `proxy_resolver` | `fun(Snapshot) -> {ok, Mounts}` or `null` | No application resolver | Inherit; replacement is rejected |
| `http_client` | `null` or a trusted adapter descriptor | `null` selects Gun | Inherit; explicit replacement is rejected |
| `transport_limits` | Context settings; see [transport extensions](#transport-extensions) | Separate request/connection capacities of 8; no waiting | Absent/undefined inherits; an explicit value is rejected, even when equal; copies share settings |
| `protocols` | Nonempty unique subset of `[http, http2]` | `[http]` | Preserve; explicit set replaces it; both orders normalize identically |
| `event_hooks` | Map of `request`/`response` callback lists | Empty map | Preserve; explicit map replaces the callbacks for that copy |
| `timeout` | Nonnegative integer milliseconds, `null`, or a complete phase map | `#{connect => 5000, read => 600000, write => 600000, pool => 600000}` | Preserve inherited value |
| `total_timeout_ms` | Nonnegative integer milliseconds or `null` | `null` (disabled) | Preserve inherited value |

At `new/1`, an absent, `null` or `undefined` key uses environment fallback. An explicit
valid binary or callback takes precedence; an invalid explicit value fails
without fallback. A Client with only admin credentials is allowed. Missing both
credentials returns `missing_credentials`; invalid environment values return
`invalid_argument`. An empty key/environment without an admin credential returns
`missing_credentials`. `with_options/2` never re-reads the API-key environment.
Whole `default_headers`/`default_query` null means no explicit constructor defaults;
in copy both those and `set_default_*` null inherit. Empty list/map in a replacement
clears inherited defaults. Only non-null merge/replacement pairs conflict.
Other null/omit positions retain their individually documented rules.
The URL policy is a current implementation restriction.

`websocket_base_url` only changes Realtime WS routing; it does not rewrite HTTP
base_url. Construction preserves empty binary, which ultimately uses HTTP routing;
copy follows Python's given-or-inherited rule. A regional data_residency copy
clears inherited WS routing. Explicit non-null WS URL, including empty, conflicts
with a region. For example, `openai:copy(Client, #{websocket_base_url =>
<<"wss://your-endpoint.example/custom?route=a&route=b">>})` selects
`/custom/realtime` on that configured endpoint. See
[full URL/query contract](CONTRACTS.md#raw-realtime-websockets) and the pinned
[constructor/copy source](https://github.com/openai/openai-python/blob/81c165b9793f72bc6d5f1d55ba318b2adde8a27f/src/openai/lib/_client_auth.py).

Explicit admin key overrides its environment, including an empty binary.
Copy/with_options uses Python's given-or-inherited rule: absent, undefined, null
and empty admin values inherit; if that result is null, environment is read again.
There is no mutable `client.admin_api_key` property; derive a handle instead.
`webhook_secret` follows the same constructor/copy given-or-inherited rules,
but is only for local [signature verification](#openai_webhooksverify_signature34),
never HTTP authentication. A webhook secret alone is not an API credential.
For example, `openai:copy(Client, #{webhook_secret => <<"synthetic-secret">>})`
replaces the snapshot without changing the original Client.
An empty callback result is a missing Bearer key: generic requests can use an
enabled admin key; bearer-only returns `missing_credentials` unless headers
provide/explicitly omit authentication. Exceptions or invalid callback values
remain `credential_provider_failed`, without environment/admin fallback.
Python counterparts: [constructor/copy](https://github.com/openai/openai-python/blob/81c165b9793f72bc6d5f1d55ba318b2adde8a27f/src/openai/lib/_client_auth.py),
[admin header](https://github.com/openai/openai-python/blob/81c165b9793f72bc6d5f1d55ba318b2adde8a27f/src/openai/_client.py#L563).

`timeout` maps require exactly `connect`, `read`, `write` and `pool`; all values
are nonnegative integer milliseconds or `null` (`openai:duration_ms()`).
The complete value has type `openai:request_timeout()`. A scalar supplies all four phase
values; a map replaces the whole value. `null` disables phase timers, while
`undefined` inherits. `total_timeout_ms` is a separate Erlang extension and is
disabled by default; a scalar `timeout` does not create a total deadline.
By default capacity refusal is immediate; Clients can opt into bounded
pool waiting with `transport_limits`. Write-timeout
guarantees through HTTPS CONNECT remain unverified. See the detailed
[timeout contract](CONTRACTS.md#timeouts-and-retries) and Python
[`OpenAI` / `AsyncOpenAI` timeout counterpart](https://github.com/openai/openai-python/blob/81c165b9793f72bc6d5f1d55ba318b2adde8a27f/src/openai/_constants.py).

For example, create with `openai:new(#{api_key => Key, timeout => 10000})`, then
derive with `openai:with_options(Client, #{timeout => null, total_timeout_ms => 30000})`.
The first sets phase limits without a total cap; the derived handle instead has
only a total cap. Neither call sends a request. Close the shared Client in `after`.

`max_retries` controls additional attempts, with no environment variable.
For example, create with `openai:new(#{api_key => Key, max_retries => 2})`, then
derive with `openai:with_options(Client, #{max_retries => 0})` to disable retries
for that handle without changing the original. `undefined` inherits.
The shared mechanism maps both Python
[`OpenAI` and `AsyncOpenAI.max_retries`](https://github.com/openai/openai-python/blob/81c165b9793f72bc6d5f1d55ba318b2adde8a27f/src/openai/_base_client.py).
See the [retry contract](CONTRACTS.md#retry-decisions-and-replay) for statuses, server hints,
callback refresh, replay and cancellation. Retries can repeat side effects;
the SDK does not automatically send an `Idempotency-Key`.

`organization` supplies the OpenAI-Organization header. Python counterpart:
[`OpenAI(organization=...)` and `copy(organization=...)`](https://github.com/openai/openai-python/blob/81c165b9793f72bc6d5f1d55ba318b2adde8a27f/src/openai/lib/_client_auth.py).
Construction accepts an empty binary as an empty header; copy treats it, `null`
and `omit` as inheritance. See the [organization contract](CONTRACTS.md#environment-and-copy-rules)
for environment, omission and header precedence details.

`project` independently supplies OpenAI-Project with the same construction/copy
rules, using `OPENAI_PROJECT_ID`. Python counterpart:
[`OpenAI(project=...)` and `copy(project=...)`](https://github.com/openai/openai-python/blob/81c165b9793f72bc6d5f1d55ba318b2adde8a27f/src/openai/lib/_client_auth.py).
See the [project contract](CONTRACTS.md#environment-and-copy-rules) for detailed rules and differences.

```erlang
{ok, Client} = openai:new(#{
    api_key => <<"fake-key">>,
    organization => <<"org-example">>,
    project => <<"proj-example">>
}),
try
    {ok, Derived} = openai:with_options(Client, #{project => <<"proj-other">>}),
    ok = openai:close(Derived)
after
    ok = openai:close(Client)
end.
```

For `base_url`, `new/1` uses an explicit value first, then `OPENAI_BASE_URL`
when absent/`undefined`, then the standard URL when the variable is unset.
An invalid explicit URL never falls back; an empty or invalid environment URL
returns `invalid_argument`. `with_options/2` inherits the effective URL without
reading environment again. Request paths add a missing trailing slash to the
base path, preserving existing slashes and percent-encoded segments. Unlike
Python's URL object and mutable setter, Erlang stores a binary and uses
immutable overrides; the stored binary need not end in `/`.

`data_residency` selects a named HTTP endpoint before environment fallback;
it cannot be combined with explicit `base_url`, including `null`. `base_url =>
undefined` means absent and does not conflict. A later `with_options` may replace
the selected URL explicitly. Python counterpart:
[`OpenAI(data_residency=...)` / `with_options(data_residency=...)`](https://github.com/openai/openai-python/blob/81c165b9793f72bc6d5f1d55ba318b2adde8a27f/src/openai/_data_residency.py).
See the [detailed HTTP residency contract](CONTRACTS.md#residency-and-destination-selection).
Endpoint selection does not certify where data is processed or stored.

```erlang
{ok, Regional} = openai:new(#{
    api_key => <<"fake-key">>,
    data_residency => <<"eu">>
}),
try
    {ok, Global} = openai:with_options(Regional, #{data_residency => <<"global">>}),
    ok = openai:close(Global)
after
    ok = openai:close(Regional)
end.
```

`default_headers` uses ordered binary pairs. Copy merges them; `set_default_headers`
replaces them. `OPENAI_CUSTOM_HEADERS` is read at construction and copy; request
headers override defaults within the supported transport rules. For validation,
casing, parsing and `omit`/`undefined` rules, see
[header serialization](CONTRACTS.md#encoding-headers-and-query).
Authorization overrides use the same merge and produce at most one header.
Explicit request omission can suppress it; Client-only omission may return
`missing_credentials`. Bearer callbacks still run when headers override or remove
Authorization. See the contract for these distinctions and safe failure behavior.

```erlang
{ok, Client} = openai:new(#{
    api_key => <<"fake-key">>,
    default_headers => [{<<"X-Example">>, <<"base">>}]
}),
try
    {ok, Merged} = openai:with_options(Client, #{
        default_headers => [{<<"X-Example">>, <<"derived">>}]
    }),
    {ok, Replaced} = openai:with_options(Merged, #{set_default_headers => []}),
    ok = openai:close(Replaced)
after
    ok = openai:close(Client)
end.
```

`default_query` supplies binary-key map defaults. `with_options` shallow-merges
them; `set_default_query` replaces them (`#{}` clears them). Request query has
precedence. Python counterparts are pinned
[`OpenAI(default_query=...)` and `copy(default_query=... / set_default_query=...)`](https://github.com/openai/openai-python/blob/81c165b9793f72bc6d5f1d55ba318b2adde8a27f/src/openai/lib/_client_auth.py).
See the [detailed query contract](CONTRACTS.md#encoding-headers-and-query)
for encoding, nested values, omission and ordered-pair differences.

```erlang
{ok, _} = application:ensure_all_started(openai),
{ok, Client} = openai:new(#{
    api_key => <<"fake-example-key">>,
    default_query => #{<<"limit">> => 20}
}),
try
    {ok, Merged} = openai:with_options(Client, #{
        default_query => #{
            <<"limit">> => 5,
            <<"tag">> => [<<"example">>]
        }
    }),
    {ok, Replaced} = openai:with_options(Merged, #{set_default_query => #{}}),
    ok = openai:close(Replaced)
after
    ok = openai:close(Client)
end.
```

This creates and closes handles only; it sends no requests.

A binary is a ready key value; a callback provides the value later:

```erlang
BinaryOptions = #{api_key => <<"fake-example-key">>},
CallbackOptions = #{
    api_key => fun() ->
        <<"fake-example-provider-key">>
    end
}.
```

Pass either map to `openai:new/1` or `openai:with_options/2`.
A callback is stored without evaluation by both Client functions. Evaluation
occurs only for a Bearer-authenticated request, before connection checkout.
It must return a valid binary key. Failure is normalized as
`credential_provider_failed` without environment fallback or revealing the
exception reason, stack or value. Public request methods evaluate it for each
Bearer attempt. The lifecycle-only callback example still makes no request. Callback lifecycle
and the difference from Python's mutable last-key property are described in
[CONTRACTS](CONTRACTS.md#lifetime-ownership-and-cleanup).

## HTTP providers

`openai_providers:vertex(Options)` and `openai_providers:bedrock(Options)` return
`{ok, openai_providers:provider()} | {error, openai:error()}`. Pass the factory
value as `openai:new(#{provider => Provider})`. Top-level `api_key`,
`admin_api_key`, `base_url`, `data_residency` and `workload_identity` cannot
also configure a provider's credentials/routing. Provider options belong inside
the factory. No callback/network operation occurs at construction/copy;
profile-based region resolution may read local configuration.

Implemented request modes:

| Provider | Configuration | Authentication |
|---|---|---|
| Vertex | `base_url`, or `project`/`location` with Google environment fallback | `token_provider => fun(() -> binary())`, evaluated once per attempt |
| Bedrock | `endpoint => mantle` (default) or `runtime`, `region` and optional `base_url` | `api_key` binary, `token_provider`, or selected `AWS_BEARER_TOKEN_BEDROCK` |
| Bedrock SigV4 | Same endpoint settings | `access_key_id` + `secret_access_key`, optional `session_token`; or `credential_provider` returning an atom-keyed map with those binary values |
| Bedrock native subset | Explicit `profile`, or default AWS source selection | Environment/static/legacy files, ordinary AssumeRole/web identity, cached/session SSO, Login/DPoP and ECS/IMDS, per auth view |
| Vertex Google file subset | `credentials => #{file => Path}` or `#{info => JSONMap}`; optional separate `tls`, `trust_env`, `proxy` in that descriptor | Authorized-user refresh, service-account JWT, external-account file/HTTPS/certificate/AWS subjects, external authorized user, impersonation and GDCH exchanges |

Native executable discovery remains unsupported; supplied callbacks are a
separate mechanism. MFA requires an explicit `mfa_token_provider` application callback; without it,
a configured `mfa_serial` is rejected before STS without a prompt. Advanced native configuration remains
limited; see [CONTRACTS](CONTRACTS.md#authentication).
Google explicit-file or `GOOGLE_APPLICATION_CREDENTIALS`/Cloud SDK/GCE discovery
is lazy. The configured Google file types have the subset described in
[CONTRACTS](CONTRACTS.md#authentication), not arbitrary
Python Credentials objects or complete native parity.

An explicitly shared Google credential runtime uses the same owned Auth context:
`{ok, Auth} = openai_auth:new(#{google_credentials => Descriptor})`, then
`openai_providers:vertex(#{base_url => URL, credentials => Auth})`. Close Auth
explicitly after its borrowing Clients. This is opt-in sharing with a separate
lifetime, not the default for ordinary descriptor/copy handles. Native token
retrieval/invalidation is internal: public `get_token`/`invalidate_token` reject
this Auth kind with `invalid_argument`. It is not a `workload_identity` value.
Configured unsupported sources return `unsupported_option` before execution or
network acquisition. Executable programs are never launched. This is not full
provider/native compatibility. Current static profile parsing does not implement
the complete botocore configuration surface. The implementation uses Erlang/OTP
only; no native executable cleanup helper is included.

```erlang
{ok, Provider} = openai_providers:vertex(#{
    project => <<"example-project">>,
    location => <<"global">>,
    token_provider => fun() -> <<"supplied-bearer-token">> end
}),
{ok, Client} = openai:new(#{provider => Provider}).
```

Close `Client` in `try/after` when using it. See the
[local fake-key examples](../examples/README.md#local-provider-and-subject-authentication),
[detailed auth contract](CONTRACTS.md#authentication),
and pinned [Vertex](https://github.com/openai/openai-python/blob/81c165b9793f72bc6d5f1d55ba318b2adde8a27f/src/openai/providers/vertex.py)
and [Bedrock](https://github.com/openai/openai-python/blob/81c165b9793f72bc6d5f1d55ba318b2adde8a27f/src/openai/providers/bedrock.py).

### Azure and legacy Bedrock clients

`openai_azure:new/1` and `openai_bedrock:new/1` return the existing
`{ok, Client} | {error, Error}`. Resource calls use the same modules as ordinary
Clients; there are no duplicate Azure resource endpoints or async client classes.
Both adapters expose `copy/2` and `with_options/2`; `openai:copy/2` and
`openai:with_options/2` also dispatch the provider-specific options for these Clients.
Copies share the HTTP context and close lifecycle. Errors do not contain callback
values or exception details. New constructors invoke no credential callback or HTTP.

| Client | Provider-specific options | Defaults and omission |
|---|---|---|
| Azure | `azure_endpoint`, `azure_deployment`, `api_version`, `api_key`, `azure_ad_token`, `azure_ad_token_provider` | Version from `OPENAI_API_VERSION`; endpoint from `AZURE_OPENAI_ENDPOINT`; with no explicit credential, `AZURE_OPENAI_AD_TOKEN` precedes `AZURE_OPENAI_API_KEY` |
| Legacy Bedrock | `api_key`, `bedrock_token_provider`, `aws_region`, `aws_profile`, `aws_access_key_id`, `aws_secret_access_key`, `aws_session_token`, `aws_credentials_provider` | Existing Bedrock provider selection; environment bearer is captured at construction, unlike the modern factory's per-request environment source |

Known option names are atom keys. `undefined` is omitted. Provider-specific
credential/routing `null` values inherit/default as described above. Common
settings retain their key-specific Client contract: `timeout => null` disables
phase timeouts, `total_timeout_ms => null` disables the total deadline, and
`proxy => null` selects a direct connection, including when copying a Client.
`null` is invalid for `max_retries`, `max_redirects`, `follow_redirects`, `trust_env`
and `tls`; it is not an omission for these settings. Unknown keys, including
unknown null keys, are invalid. Both clients reuse timeout/retry/TLS/proxy, organization/project,
webhook_secret, websocket_base_url and default header/query options from
[Client options](#options). `http_client => null` or `undefined` selects the
Gun transport. A [trusted adapter](#trusted-http-adapters) supplies custom HTTP
I/O; arbitrary HTTPX objects are not accepted. WSS uses Gun separately and resolves
provider credentials before every handshake. Non-null Azure
`workload_identity` returns `unsupported_option`, intentionally differing from the
pinned Python argument that can be ignored. Azure `admin_api_key` is validated and
retained as configuration, but never replaces the Azure inference credential.
Bedrock rejects non-null workload/admin/data-residency options and replacement
`provider` options. Request modes remain method-specific.

Azure requires at most one explicit key/static AD token/AD callback. Callbacks run
per HTTP attempt, before admission. `azure_endpoint` and `base_url` are mutually
exclusive; deployment-based calls add the model path when no deployment is already
in the base URL path; a hostname containing `deployments` does not select one.
Non-deployment resources such as Responses use the resource's
`/openai` root even when the Client has a fixed deployment. The constructor's
`api_version` wins over the `api-version` key in its default query; request query
merging still follows the existing request precedence. Copy preserves the Azure
endpoint/deployment context unless `base_url` is overridden. Default headers/query
merge; query values of `undefined` inherit, while `omit` suppresses the parameter
in the request. `set_default_query` starts a replacement set, so its `undefined`
entries do not restore earlier defaults. Azure still applies its configured
`api_version` after either default-query operation. `set_default_headers`/`set_default_query` replace and cannot accompany their
merge alternatives. Cross-origin redirects strip the Azure API key.

```erlang
{ok, Client} = openai_azure:new(#{
    azure_endpoint => <<"https://OWNER-RESOURCE.openai.azure.com">>,
    azure_deployment => <<"OWNER-DEPLOYMENT">>,
    api_version => <<"OWNER-SUPPORTED-VERSION">>,
    api_key => AzureKey,
    max_retries => 0
}),
try
    {ok, Response} = openai_chat_completions:create(Client, #{
        model => <<"OWNER-DEPLOYMENT">>,
        messages => [
            #{
                role => <<"user">>,
                content => <<"Say exactly OK.">>
            }
        ],
        max_completion_tokens => 64
    }),
    io:format("~p~n", [openai_response:to_map(Response)])
after
    ok = openai:close(Client)
end.
```

Prerequisites: an existing Azure resource, active API version, deployed model and
an owner-provided key bound as `AzureKey`. This template does not establish access.
For Bedrock use `openai_bedrock:new(#{aws_region => <<"us-east-1">>,
api_key => BedrockKey})`; use `bedrock_token_provider`, not a callable `api_key`.
Existing modern factory options remain unchanged. Both constructors reuse the
existing native source/cache pipeline. See [Deprecated APIs](#deprecated-apis) for the retained operations.
See [provider contracts](CONTRACTS.md#authentication),
[copy helpers](HELPERS.md#provider-client-copies) and the
[local example](../examples/README.md#provider-client-adapters).

## Subject workload authentication

An identity has binary `identity_provider_id` and `service_account_id`, a
`provider => #{token_type => jwt | id, get_token => fun(() -> binary())}`, and
optional numeric `refresh_buffer_seconds` (default `1200`, seconds).
Use `openai:new(#{workload_identity => Identity})` for a context-owned lazy cache.
No subject evaluation or exchange occurs at `new`/`copy`. Every ordinary identity
copy has an independent cache; concurrent uses of the same handle share refresh.
X.509 authentication is described below. GCP and Azure helpers return lazy typed
subject-provider descriptors; they do not contact metadata at construction.

For the pinned subject-auth copy transition only, `copy(Client, #{api_key => <<>>})`
disables workload auth and sends the reference literal `Bearer workload-identity-auth`.
It does not evaluate the subject or change the original Client.

For explicit sharing and a separate lifetime:

```erlang
Identity = #{
    identity_provider_id => <<"idp_example">>,
    service_account_id => <<"sa_example">>,
    provider => #{
        token_type => jwt,
        get_token => fun() -> <<"subject-token">> end
    }
},
{ok, Auth} = openai_auth:new(Identity),
{ok, Client} = openai:new(#{workload_identity => Auth}).
```

Close `Client` and then `Auth` in `try/after`. Client close does not close a
borrowed Auth. Auth close does not close borrowing HTTP clients; later token
acquisition returns `closed`. This explicit shared object is an Erlang extension.
Active Auth close has a separate two-second cleanup wait; timeout does not
confirm cleanup. It does not change the ordinary Client close budget.

| Function | Result / parameters |
|---|---|
| `openai_auth:new(Identity)` / `new(Identity, Options)` | `{ok, auth()} | {error, openai:error()}`; options: HTTPS `token_exchange_url`, separate `tls`, `trust_env` and typed `proxy`; default exchange is `https://auth.openai.com/oauth/token`. HTTP proxy control-leg restrictions are described [below](#tls-proxy-and-redirects). |
| `openai_auth:get_token(Auth)` / `get_token(Auth, #{total_timeout_ms => TimeoutMilliseconds})` | `{ok, binary()} | {error, openai:error()}`; `TimeoutMilliseconds` is nonnegative milliseconds or `null`; default `null`; source HTTP phases retain their separate 10-second budget |
| `openai_auth:invalidate_token(Auth)` / `invalidate_token(Auth, Expected)` | `ok | {error, openai:error()}`; binary invalidates only that cached token, `null` always invalidates; no exchange |
| `openai_auth:close(Auth)` | `ok | {error, openai:error()}`; confirmed owned-resource cleanup for an active context, safe dead-context no-op with the same historical-cleanup limit as Client close |
| `openai_auth:k8s_service_account_token_provider()` / `...(Path)` | `{ok, subject_provider()} | {error, openai:error()}`; UTF-8 binary path, default `/var/run/secrets/kubernetes.io/serviceaccount/token`; refresh reads and strips the file, not construction or each cached use |
| `openai_auth:gcp_id_token_provider()` / `...(Options)` | Lazy ID-token descriptor; `audience` binary defaults to `https://api.openai.com/v1`; `timeout` milliseconds or null, default `10000` |
| `openai_auth:azure_managed_identity_token_provider()` / `...(Options)` | Lazy JWT descriptor; binary `resource` defaults to `https://management.azure.com/`, `api_version` to `2018-02-01`; optional binary/null `object_id`, `client_id`, `msi_res_id`; millisecond/null `timeout`, default `10000` |

Errors include safe `subject_token_provider_failed`, `credential_provider_failed`,
`oauth_error`, `timeout`, `closed` and transport errors. Messages do not contain
subject/access tokens or callback exception details. See
[CONTRACTS](CONTRACTS.md#authentication) and pinned
[subject helper/cache](https://github.com/openai/openai-python/blob/81c165b9793f72bc6d5f1d55ba318b2adde8a27f/src/openai/auth/_workload.py).
Sync/async callers use this same Erlang mechanism in separate calling processes.

### X.509 workload authentication

```erlang
Identity = #{
    type => x509,
    identity_provider_id => <<"idp_example">>,
    service_account_id => <<"sa_example">>
},
{ok, Client} = openai:new(#{
    workload_identity => Identity,
    tls => #{
        certfile => <<"client.pem">>,
        keyfile => <<"client-key.pem">>
    }
}).
```

Use `try/after` to close Client. The default API endpoint is
`https://mtls.api.openai.com/v1`; `data_residency` supports global/us/eu for this
mode. The authentication endpoint is fixed and cannot be replaced through
`token_exchange_url`. Identity IDs must be nonempty binaries; optional
`refresh_buffer_seconds` is nonnegative, default `1200`. API TLS settings supply
the client certificate, with peer/hostname verification. This authenticates tokens
using X.509 and is distinct from merely enabling transport mTLS.
See [protected exchange/lifecycle rules](CONTRACTS.md#x509-workload-identity)
and pinned [X.509 implementation](https://github.com/openai/openai-python/blob/81c165b9793f72bc6d5f1d55ba318b2adde8a27f/src/openai/auth/_x509.py).

## TLS, proxy and redirects

The SDK still owns Gun; these options do not inject an HTTP client. Python
counterparts are
[`DefaultHttpxClient` / `DefaultAsyncHttpxClient`](https://github.com/openai/openai-python/blob/81c165b9793f72bc6d5f1d55ba318b2adde8a27f/src/openai/_base_client.py).

```erlang
{ok, Client} = openai:new(#{
    api_key => <<"fake-key">>,
    trust_env => false
}),
try
    {ok, Derived} = openai:with_options(Client, #{
        follow_redirects => false,
        max_redirects => 3,
        proxy => #{
            url => <<"https://localhost:8443">>,
            auth => {<<"fake-user">>, <<"fake-password">>}
        }
    }),
    ok = openai:close(Derived)
after
    ok = openai:close(Client)
end.
```

This example creates and closes handles without connecting to a proxy. File
downloads use the public [Files methods](#files). Redirect following defaults to `true`;
disabling it returns the original response. The hop limit is independent of
retries; HTTPS downgrade is rejected.

`tls` accepts one of `cacerts => [DERBinary]`, `cacertfile => PEMPathBinary` or
`capath => DirectoryBinary`; omitting all three selects system trust.
Client certificates use both `certfile` and `keyfile` (PEM path binaries), with
optional `password => Binary` for an encrypted key. Files are loaded at
construction or explicit TLS replacement; malformed/unreadable material returns
`invalid_argument` without its contents. Peer and hostname verification cannot
be disabled. For example, with existing PEM files:

```erlang
{ok, Client} = openai:new(#{
    api_key => <<"fake-key">>,
    trust_env => false,
    tls => #{
        cacertfile => <<"local-ca.pem">>,
        certfile => <<"client-cert.pem">>,
        keyfile => <<"client-key.pem">>
    }
}),
try
    ok
after
    ok = openai:close(Client)
end.
```

Explicit CA settings take precedence over `SSL_CERT_FILE`, then `SSL_CERT_DIR`,
then system trust. `trust_env => false` ignores certificate environment. An
empty copy inherits the loaded configuration; explicit `tls` or `trust_env`
resolves it again. System trust is loaded lazily at connection time.

The proxy map accepts `url`, optional `auth => {UserBinary, PasswordBinary}`,
ordered binary `headers` pairs and a separate `tls` map for proxy verification
or its client certificate. Proxy URL userinfo is also supported; explicit `auth`
wins. Target TLS settings never become proxy TLS settings. HTTP CONNECT supports
plaintext control connections; the target remains verified
HTTPS. Proxy credentials and target addresses on that control leg are unencrypted.
SOCKS remains blocked by upstream defects. Environment/NO_PROXY selection uses a
[frozen construction snapshot](#frozen-proxy-discovery); WSS uses the same CONNECT
transport with verified target TLS. Automatic native discovery remains unavailable.
This is not full HTTPX configuration parity.

See [transport contracts](CONTRACTS.md#tls-and-proxy-isolation) for credential
isolation, CA-directory differences, cleanup and compatibility limits.

## Transport extensions

Transport extensions reuse the shared HTTP context and do not add direct
resource endpoints.

`transport_limits` is accepted only by `openai:new/1`:

```erlang
{ok, Client} = openai:new(#{
    api_key => <<"replace-with-application-credential">>,
    transport_limits => #{
        max_requests => 16,
        max_connections => 16,
        max_idle_connections => 4,
        keepalive_expiry_ms => 30000,
        pool_wait => true,
        max_waiters => 32
    }
}),
ok = openai:close(Client).
```

Request and connection capacities are positive integers; 1000 is accepted without
preallocation or a performance guarantee. Defaults are 8 each. Idle retention
defaults to `min(8, max_connections)`; its range is zero through connection capacity.
Expiry is milliseconds, default `null` (no idle expiry); zero disables retention.
Waiting defaults to `false`; enabling it requires an explicit finite nonnegative
`max_waiters`, counting queued entries across both admission lanes. Zero allows
no queued entries. Copies share all these settings and cannot change them. See
[admission, queue and cleanup rules](CONTRACTS.md#http-context-capacity).

`protocols => [http]` selects HTTP/1.1 (the default). `[http2]` requires HTTP/2,
without HTTP/1.1 fallback. `[http, http2]` and `[http2, http]` are equivalent sets;
input order is not priority, and the common normalized representation is
`[http2, http]`. Empty/duplicate/unknown entries are invalid. Dual sets permit
HTTP/1.1 fallback through TLS ALPN; HTTP/2-only does not. Direct HTTP/2 requests share
one connection through independent stream leases, bounded by request capacity
and the peer's current concurrent-stream limit. CONNECT remains exclusive.
HTTP/1.1 CONNECT control negotiation is separate from the selected target
protocols. Realtime/Responses WSS requires `http` in the set and uses HTTP/1.1
Upgrade; an HTTP/2-only Client is explicitly rejected before handshake. See [stream admission and GOAWAY](CONTRACTS.md#http-context-capacity).

`event_hooks => #{request => [RequestHook], response => [ResponseHook]}` accepts
one-argument application callbacks. Each receives an immutable map with `event`,
`method`, `url`, `headers`, `retry_count` and `redirect_count`; response snapshots
also contain `status` and, when supplied, `request_id`. URL query/userinfo/fragment
are removed, and all header values are replaced by `redacted`. Snapshots contain
no body or stream cursor. Return values are ignored; exceptions return a safe
`hook_failed` error. These are observational hooks, not HTTP-client injection.
Phase timers do not run inside callbacks; after a response hook completes, the
read phase restarts for any remaining network wait. Total/lifecycle cancellation
and cleanup still apply.
See [hook ordering and cancellation](CONTRACTS.md#cookies-and-observational-hooks).

| API | Result and local effect |
|---|---|
| `openai_cookies:entries(Client)` | `{ok, Entries}` with name/domain/path/security/expiry metadata; cookie values are intentionally not returned. No HTTP. |
| `openai_cookies:clear(Client)` | `ok`; atomically clears the shared context jar. No HTTP. |

The jar starts empty, is shared by copies and isolated between independent Clients.
An explicit Cookie header overrides selection for that request without rewriting
the jar. Domain/path/Secure/expiry rules and response `Set-Cookie` processing apply
also to redirect responses. Do not log request headers or cookie values.

## OpenAI and AsyncOpenAI

Python `OpenAI` and `AsyncOpenAI` map to one Erlang Client; there is no separate
AsyncClient. A synchronous call waits for its result in the calling process.
Concurrent requests run in separate Erlang processes sharing a Client as allowed
by its lifecycle contract. A sync/async mapping records matching verified behavior,
not two separate implementations. See the runnable
[concurrent Client GET example](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/public_requests.erl).

## Error values

Errors are extensible maps with `kind` (atom) and `message` (UTF-8 binary).
Optional diagnostic fields include `operation`, `phase`, `close_state` and
`cause`; callers must tolerate extra fields. Match the fields needed, rather
than requiring an exact map. SDK-generated diagnostic messages do not append
configured credentials; avoid printing handles, configuration or arbitrary
callback data. Explicit HTTP data fields retain untrusted server data and may
contain information reflected by the server; do not log the whole error.

The response layer maps HTTP status errors to `bad_request` (400),
`authentication_error` (401), `permission_denied` (403), `not_found` (404),
`conflict` (409), `unprocessable_entity` (422), `rate_limit` (429),
`internal_server_error` (5xx) or `api_status_error` (other non-success statuses).
Transport `connection_error` and `timeout` remain distinct. Internal raw HTTP
requests still return every HTTP status as a result; classification is a separate
layer used by the public Client request functions.

Available HTTP error fields are `status`, `request_id`, `headers`, selected API
`body`, `type`, `code` and `param`. Optional `raw_body` is an Erlang extension
retaining the original HTTP body bytes independently of the error map’s `body` key.
The `body` key in the error map may be the value extracted from the decoded response's `error` field.
Missing fields are omitted; explicit API null stays `null`.
`code` preserves its JSON type: string → binary, number → integer/float,
boolean → boolean, array → list, object → map. For example,
`{"x":[true,null]}` becomes `#{<<"x">> => [true,null]}`. This deliberately differs
from the Python SDK's string projection for non-string codes.
`message` is a safe status summary, not the API message/body or response headers.
Inspect data fields explicitly; do not log whole errors automatically. See
[error/value contracts](CONTRACTS.md#values-presence-and-serialization) and the
[Python error counterpart](https://github.com/openai/openai-python/blob/81c165b9793f72bc6d5f1d55ba318b2adde8a27f/src/openai/_exceptions.py).

```erlang
case openai:new(#{api_key => <<>>}) of
    {error, #{kind := missing_credentials}} -> ok;
    {error, #{kind := Kind}} -> {error, Kind};
    {ok, Client} -> openai:close(Client)
end.
```

## Media resources

All methods return `{ok, Value} | {error, openai:error()}` and reuse the Client's
credentials, retry, timeout and TLS settings. `Client` is `openai:client()`, IDs are
unescaped nonempty binaries, `Params` is the module's exported `params()` map, and `Options`
is its `options()` type. Named parameters accept atom/binary keys; conflicting
spellings are rejected. Extra body/query/headers use existing resource precedence.
No model, voice, size or other server default is inserted for omitted parameters.
Modules also export finite per-method types such as `create_params()`,
`update_params()` and `list_params()`; `params()` is their namespace union.
Specs list named fields and source types. Binary keys are equivalent spellings of
those names, not unrestricted extras. Required groups are documented beside the
types; `omit`/`undefined` omit a value, while `null` remains a supplied JSON value.

Normal model results are `openai_response:response()` (with the existing non-strict
JSON/text fallback). Use `openai_response:to_map/1,2` or `to_json/1,2`; metadata is
separate. `response_mode => {raw, Mode}` returns an immutable raw Response;
`{body, Mode}` returns `openai_body:body()`, which must be released in `try/after`.
Raw parse preserves bytes/metadata and is repeatable; a raw semantic stream parses
to the same cursor, without rewind or another request. Materialized values survive
Client close and Body release. Binary outputs contain Content-Encoding decoded
bytes; raw stores the original entity bytes separately.

### Audio

| Public signature (default-options form) | Required / optional named parameters | Default result / mode |
|---|---|---|
| `openai_audio_speech:create(Client, Params, Options)` (`/2`) | input, model, voice; instructions, response_format, speed, stream_format | decoded `binary()`; `binary` |
| `openai_audio_transcriptions:create(Client, Params, Options)` (`/2`) | file, model; chunking_strategy, include, keywords, known_speaker_names, known_speaker_references, language, languages, prompt, response_format, stream, temperature, timestamp_granularities | Transcription / Verbose / Diarized Response; text or semantic Stream according to format |
| `openai_audio_voice_consents:create(Client, Params, Options)` (`/2`) | language, name, recording | VoiceConsent Response; `voice_consent` |
| `openai_audio_voice_consents:retrieve(Client, ID, Options)` (`/2`) | ID | VoiceConsent Response |
| `openai_audio_voice_consents:update(Client, ID, Params, Options)` (`/3`) | name | VoiceConsent Response |
| `openai_audio_voice_consents:delete(Client, ID, Options)` (`/2`) | ID | VoiceConsentDeleted Response; `voice_consent_deleted` |
| `openai_audio_voice_consents:list(Client, Params, Options)` (`/2`) | optional after, limit | cursor Page; `page` |
| `openai_audio_voices:create(Client, Params, Options)` (`/2`) | name + audio_sample + consent **or** name + prompt + type; optional model, script_hint | Voice Response; `voice` |
| `openai_audio_voices:delete(Client, ID, Options)` (`/2`) | ID | VoiceDeleted Response; `voice_deleted` |

Counterparts are the identically named methods under Python `client.audio`.
Files/recordings use [finite upload sources](#multipart-and-upload-sources), not
filename strings. Custom sample voices require an enabled account and genuine
consent/sample recordings; examples use controlled local fixtures.

Transcription modes: default/`json` → `transcription`, `verbose_json` →
`transcription_verbose`, `diarized_json` → `transcription_diarized`;
`text`/`srt`/`vtt` → `text` (UTF-8 binary). Unknown formats follow the base-model non-strict
fallback; model-specific support remains a service decision. `stream=true` on
transcriptions selects `transcription_event`.
Speech `stream_format=sse` still returns binary/raw/Body bytes, not typed events.
Text/srt/vtt transcriptions use the same media materialization and
optional `body_limits` in normal, raw, header-selected raw and Body modes.
Voice creation checks the alternative required groups before credentials or HTTP;
enum values and other server policy remain the server's responsibility.

```erlang
{ok, RawResponse} = openai_audio_speech:create(
    Client,
    #{
        model => <<"gpt-4o-mini-tts">>,
        input => <<"Hello.">>,
        voice => <<"coral">>
    },
    #{response_mode => {raw, binary}}
),
{ok, Audio} = openai_response:parse(RawResponse),
{ok, Audio} = openai_response:parse(RawResponse),
Metadata = openai_response:metadata(RawResponse).
```

Speech model availability and deprecations must be checked before
real use; the SDK does not silently substitute a Realtime workflow.

### Images

`openai_images:generate(Client, Params, Options)` and `openai_images:edit(Client, Params, Options)` each
have `/2` forms. Both require `prompt`. Edit accepts file parts in `image`, JSON references in `images` (`image_url` or `file_id`), or `previous_request_id` to continue a stored edit. Optional `encrypted_edit_state`, `moderation` and `store` are sent unchanged. The service validates image combinations; the SDK does not reject an absent image locally. Edit uses JSON when no file part is supplied, and multipart otherwise. File arrays preserve repeated image fields. All named
options in the module's function docs are supported, including model, n, quality,
size, response_format, output_format, background, compression, stream/partial_images,
and finite SVG/markup/GIF settings where present in the pinned method signature.
Model-specific restrictions remain with the server.

Default mode `images_response` returns an ImagesResponse Response. Base64 strings
and URLs are data; neither is automatically decoded or downloaded. `stream=true`
selects `image_gen_event` for generate and `image_edit_event` for edit. `next/1`
returns event Response values, `eos`, or a safe error; non-model scalar events
retain the reference non-strict JSON fallback. No Chat/Responses accumulator is used.

```erlang
{ok, RawResponse} = openai_images:generate(
    Client,
    #{
        prompt => <<"A blue square on white.">>,
        model => <<"gpt-image-2.6-flare">>,
        stream => true
    },
    #{response_mode => {raw, image_gen_event}}
),
{ok, Stream} = openai_response:parse(RawResponse),
{ok, Stream} = openai_response:parse(RawResponse),
try
    openai_stream:next(Stream)
after
    openai_stream:close(Stream)
end.
```

Partial images may be absent even when requested. Preserve the actual terminal
event/usage; a heartbeat or partial image is not completion.

### Uploads

| Signature (default-options form) | Parameters | Result |
|---|---|---|
| `openai_uploads:create(Client, Params, Options)` (`/2`) | bytes, filename, mime_type, purpose; optional expires_after | Upload Response; `upload` |
| `openai_uploads_parts:create(Client, ID, Params, Options)` (`/3`) | data (finite upload part) | UploadPart Response; `upload_part` |
| `openai_uploads:complete(Client, ID, Params, Options)` (`/3`) | ordered part_ids; optional md5 | Upload Response |
| `openai_uploads:cancel(Client, ID, Options)` (`/2`) | ID | Upload Response |

See [chunked upload helper](HELPERS.md#chunked-uploads) for sequential parts,
source handling, request overrides and remote ownership. Completed Uploads
contain a File that must be deleted separately when no longer needed.

See [media contracts](CONTRACTS.md#resource-specific-behavior) and
[runnable local examples](../examples/README.md#media-resources).

## Batches and vector stores

All methods below use the existing Client pipeline, errors, retries and timeouts.
`Client` is `openai:client()`, each ID is a nonempty binary, `Params` is the module's
finite `METHOD_params()` map, and `Options` is `openai_request:resource_options()`.
The final Options argument may be omitted. Atom or binary parameter spellings
are accepted; conflicting spellings are rejected. Required fields are listed
in each exported spec's documentation. Nested JSON data is not server-policy validation.
Python counterparts use the resource names in the first column.

Normal returns `{ok, Response}` or `{ok, Page}` as indicated; non-JSON successful
model fallback can be binary. Errors return `{error, openai:error()}`. Options
`response_mode => {raw, Mode}` return the existing raw Response; `{body, Mode}`
returns `openai_body:body()`, which must be released. For list/search/content use
`page` as Mode; other modes are in the last column. Repeated raw parse preserves
the same materialized result and metadata; Body follows the existing close/release
contract. There is no new wrapper or transport.

| Pinned Python resource method | Erlang signature (with Options) | Result / Mode |
| --- | --- | --- |
| `batches.create` | `openai_batches:create(Client, Params, Options)` | Response / `batch` |
| `batches.retrieve` | `openai_batches:retrieve(Client, ID, Options)` | Response / `batch` |
| `batches.list` | `openai_batches:list(Client, Params, Options)` | Page / `page` |
| `batches.cancel` | `openai_batches:cancel(Client, ID, Options)` | Response / `batch` |
| `vector_stores.create` | `openai_vector_stores:create(Client, Params, Options)` | Response / `vector_store` |
| `vector_stores.retrieve` | `openai_vector_stores:retrieve(Client, ID, Options)` | Response / `vector_store` |
| `vector_stores.update` | `openai_vector_stores:update(Client, ID, Params, Options)` | Response / `vector_store` |
| `vector_stores.list` | `openai_vector_stores:list(Client, Params, Options)` | Page / `page` |
| `vector_stores.delete` | `openai_vector_stores:delete(Client, ID, Options)` | Response / `vector_store_deleted` |
| `vector_stores.search` | `openai_vector_stores:search(Client, ID, Params, Options)` | Page / `page` |
| `vector_stores.files.create` | `openai_vector_stores_files:create(Client, ID, Params, Options)` | Response / `vector_store_file` |
| `vector_stores.files.retrieve` | `openai_vector_stores_files:retrieve(Client, IDs, Options)` | Response / `vector_store_file` |
| `vector_stores.files.update` | `openai_vector_stores_files:update(Client, IDs, Params, Options)` | Response / `vector_store_file` |
| `vector_stores.files.list` | `openai_vector_stores_files:list(Client, ID, Params, Options)` | Page / `page` |
| `vector_stores.files.delete` | `openai_vector_stores_files:delete(Client, IDs, Options)` | Response / `vector_store_file_deleted` |
| `vector_stores.files.content` | `openai_vector_stores_files:content(Client, IDs, Options)` | Page / `page` |
| `vector_stores.file_batches.create` | `openai_vector_stores_file_batches:create(Client, ID, Params, Options)` | Response / `vector_store_file_batch` |
| `vector_stores.file_batches.retrieve` | `openai_vector_stores_file_batches:retrieve(Client, IDs, Options)` | Response / `vector_store_file_batch` |
| `vector_stores.file_batches.cancel` | `openai_vector_stores_file_batches:cancel(Client, IDs, Options)` | Response / `vector_store_file_batch` |
| `vector_stores.file_batches.list_files` | `openai_vector_stores_file_batches:list_files(Client, IDs, Params, Options)` | Page / `page` |

Composite IDs are typed maps, not positional tuples:

```erlang
FileIDs = #{
    vector_store_id => <<"vs_example">>,
    file_id => <<"file_example">>
},
BatchIDs = #{
    vector_store_id => <<"vs_example">>,
    batch_id => <<"vsfb_example">>
},
{ok, RawResponse} = openai_vector_stores_files:retrieve(
    Client,
    FileIDs,
    #{response_mode => {raw, vector_store_file}}
),
{ok, File} = openai_response:parse(RawResponse),
{ok, File} = openai_response:parse(RawResponse),
#{request_id := RequestID} = openai_response:metadata(RawResponse).
```

See [vector-store upload and polling workflows](HELPERS.md#vector-store-workflows)
for create_and_poll, upload, upload_and_poll, poll and upload_summary.

Batches require caller-owned input Files; examples do not create inference jobs automatically. See the runnable
[local vector-store example](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/vector_stores.erl) and detailed
[contracts](CONTRACTS.md#resource-specific-behavior).

## Agents, ChatKit and Beta Responses

Agents storage resources use ordinary bearer authentication and `OpenAI-Beta: agents=v1`. History stores expose `openai_beta_agents_history_stores:create/2,3,retrieve/2,3,update/3,4,list/1,2,3,delete/2,3`; memory stores expose the same create/retrieve/update/list forms through `openai_beta_agents_memory_stores`, with no delete method. Create/update accept optional `name` and `metadata`; list accepts nullable `limit` and `page` and returns token pages. `openai_beta_agents_history_stores_sessions:list/2,3,4` takes StoreID and optional `limit`/`page`, returning existing AgentSession models. Empty token pages can continue when `has_more=true`.

Memory notes use `openai_beta_agents_memory_stores_notes:create/3,4,retrieve/2,3,update/3,4,list/2,3,4,delete/3,4`. Create takes StoreID and required `content`/`path` Params; item operations take `#{store_id => StoreID, note_id => NoteID}`. Update requires `content` and `expected_revision`; DELETE requires `expected_revision` in query. Note paths are logical service paths, not local files. List takes StoreID, optional nullable `'after'`/`limit`, and returns cursor pages of MemoryNoteMetadata without content. The SDK performs no conflict reconciliation or implicit merge; ordinary retry options still apply.

Outcome evaluations are read through `openai_beta_agents_sessions_outcome_evaluations:retrieve/2,3` with `#{session_id => SessionID, outcome_id => OutcomeID, evaluation_id => EvaluationID}`, or `list/2,3,4` with `#{session_id => SessionID, outcome_id => OutcomeID}` and optional `'after'`, `limit`, `order`. List returns cursor pages; neither method creates or polls an evaluation. Responses retain typed error/token-usage fields and nullable feedback/verdict. Resource modes are `beta_agents_history_store`, `beta_agents_history_store_deleted`, `beta_agents_memory_store`, `beta_agents_memory_note`, `beta_agents_memory_note_deleted`, `beta_agents_outcome_evaluation`, and `page` for lists, including raw/Body wrappers. IDs are validated and escaped as individual path segments.

Service availability and permissions are separate from local implementation;
no positive service coverage is implied here.

All methods below share [request options](#options), authentication, error values
and [Body ownership](#lazy-http-bodies). Named top-level Params keys accept their
listed atom or binary spelling; unknown top-level keys fail before credentials.
Nested JSON uses wire names, including `async` and `schema`, rather than importing
Python field-name aliases. `omit`/`undefined` omit known request fields; explicit
`null` is retained where supplied. Required groups check presence, not server policy.
Optional named parameters are omitted by default. Common options retain their
Client/request precedence and explicit millisecond timeout contracts.

Normal JSON operations return immutable Response values; lists return Page values.
Use the cast in the table with `response_mode => {raw, Cast}` or `{body, Cast}`;
list wrappers use `{raw, page}` / `{body, page}`. Raw parse is repeatable. Body
parse caches follow the existing close/release contract and require release.
Artifact content returns decoded binary by default, with `{raw, binary}` and
`{body, binary}` alternatives. Void operations return `null` after a successful HTTP
response. These are method-specific modes, not a universal promise for all helpers.

Agents sends `OpenAI-Beta: agents=v1`; ChatKit sends `chatkit_beta=v1`.
Beta Responses retains `?beta=true`, its own schemas/events and optional `betas`
header values. It is not an alias of ordinary Responses. Caller extra headers
retain their later precedence. `idempotency_key` is a header parameter, never JSON.

For composite identifiers, pass a typed map with every listed atom key; each
nonempty binary is validated and escaped as one path segment. Optional GET Params
are still passed as `#{}` where the signature includes Params.

| Erlang API | HTTP | IDs / named Params | Default cast / result |
|---|---|---|---|
| `openai_beta_agents:create/2,3` | `POST /agents` | Params: model, compaction, experimental, instructions, metadata, multi_agent, name, reasoning, service_tier, text, tools; required model | `beta_agents_create / Response` |
| `openai_beta_agents:delete/2,3` | `DELETE /agents/{agent_id}` | No Params | `beta_agents_delete / Response` |
| `openai_beta_agents:list/2,3` | `GET /agents` | Params: after, limit, order | `page / Page` |
| `openai_beta_agents:retrieve/2,3` | `GET /agents/{agent_id}` | No Params | `beta_agents_retrieve / Response` |
| `openai_beta_agents:update/3,4` | `POST /agents/{agent_id}` | Params: compaction, experimental, instructions, metadata, model, multi_agent, name, reasoning, service_tier, text, tools | `beta_agents_update / Response` |
| `openai_beta_agents_automations:create/2,3` | `POST /agents/automations` | Params: expression, name, target, timezone, type, metadata, run_at; required expression + name + target + timezone + type OR name + run_at + target + type | `beta_agents_automations_create / Response` |
| `openai_beta_agents_automations:delete/2,3` | `DELETE /agents/automations/{automation_id}` | No Params | `beta_agents_automations_delete / Response` |
| `openai_beta_agents_automations:list/2,3` | `GET /agents/automations` | Params: after, limit, order, session_id | `page / Page` |
| `openai_beta_agents_automations:pause/2,3` | `POST /agents/automations/{automation_id}/pause` | No Params | `beta_agents_automations_pause / Response` |
| `openai_beta_agents_automations:resume/2,3` | `POST /agents/automations/{automation_id}/resume` | No Params | `beta_agents_automations_resume / Response` |
| `openai_beta_agents_automations:retrieve/2,3` | `GET /agents/automations/{automation_id}` | No Params | `beta_agents_automations_retrieve / Response` |
| `openai_beta_agents_automations:update/3,4` | `POST /agents/automations/{automation_id}` | Params: expression, metadata, name, run_at, target, timezone | `beta_agents_automations_update / Response` |
| `openai_beta_agents_automations_invocations:create/2,3` | `POST /agents/automations/{automation_id}/invocations` | No Params | `beta_agents_automations_invocations_create / Response` |
| `openai_beta_agents_automations_invocations:list/3,4` | `GET /agents/automations/{automation_id}/invocations` | Params: after, limit, order | `page / Page` |
| `openai_beta_agents_automations_invocations:retrieve/2,3` | `GET /agents/automations/{automation_id}/invocations/{invocation_id}` | IDs: automation_id, invocation_id; No Params | `beta_agents_automations_invocations_retrieve / Response` |
| `openai_beta_agents_environments:create/2,3` | `POST /agents/environments` | Params: environment, vault_ids, idempotency_key; required environment | `beta_agents_environments_create / Response` |
| `openai_beta_agents_environments:list/2,3` | `GET /agents/environments` | Params: after, limit, order, type | `page / Page` |
| `openai_beta_agents_environments:retrieve/2,3` | `GET /agents/environments/{environment_id}` | No Params | `beta_agents_environments_retrieve / Response` |
| `openai_beta_agents_environments_files:create/3,4` | `POST /agents/environments/{environment_id}/files` | Params: file_id, path, type, data; required file_id + path + type OR data + path + type | `beta_agents_environments_files_create / Response` |
| `openai_beta_agents_environments_files:list/3,4` | `GET /agents/environments/{environment_id}/files` | Params: limit, order, page, path | `page / Page` |
| `openai_beta_agents_environments_templates:create/2,3` | `POST /agents/environments/templates` | Params: capability_directories, desktop, env, files, name, network, packages, plugins, setup_commands, skills | `beta_agents_environments_templates_create / Response` |
| `openai_beta_agents_environments_templates:delete/2,3` | `DELETE /agents/environments/templates/{environment_template_id}` | No Params | `beta_agents_environments_templates_delete / Response` |
| `openai_beta_agents_environments_templates:list/2,3` | `GET /agents/environments/templates` | Params: after, limit, order | `page / Page` |
| `openai_beta_agents_environments_templates:retrieve/2,3` | `GET /agents/environments/templates/{environment_template_id}` | No Params | `beta_agents_environments_templates_retrieve / Response` |
| `openai_beta_agents_environments_templates:update/3,4` | `POST /agents/environments/templates/{environment_template_id}` | Params: capability_directories, desktop, env, files, name, network, packages, plugins, setup_commands, skills | `beta_agents_environments_templates_update / Response` |
| `openai_beta_agents_sessions:create/2,3` | `POST /agents/sessions` | Params: access_programs, environment, events, expires_after, text_format, tool_handlers, agent, agent_id, input, metadata, prompt_cache_options, review, spend_control, stream, stream_options, vault_ids; environment is optional; callbacks require stream=true | `beta_agents_sessions_create / Response or Stream` |
| `openai_beta_agents_sessions:delete/2,3` | `DELETE /agents/sessions/{session_id}` | No Params | `beta_agents_sessions_delete / Response` |
| `openai_beta_agents_sessions:list/2,3` | `GET /agents/sessions` | Params: after, agent_id, limit, metadata, order | `page / Page` |
| `openai_beta_agents_sessions:retrieve/2,3` | `GET /agents/sessions/{session_id}` | No Params | `beta_agents_sessions_retrieve / Response` |
| `openai_beta_agents_sessions:update/3,4` | `POST /agents/sessions/{session_id}` | Params: agent, metadata, prompt_cache_options, review, spend_control | `beta_agents_sessions_update / Response` |
| `openai_beta_agents_sessions_artifacts:content/2,3` | `GET /agents/sessions/{session_id}/artifacts/{artifact_id}/content` | IDs: session_id, artifact_id; No Params | `binary / binary` |
| `openai_beta_agents_sessions_artifacts:delete/2,3` | `DELETE /agents/sessions/{session_id}/artifacts/{artifact_id}` | IDs: session_id, artifact_id; No Params | `beta_agents_sessions_artifacts_delete / Response` |
| `openai_beta_agents_sessions_artifacts:list/3,4` | `GET /agents/sessions/{session_id}/artifacts` | Params: after, environment_id, limit, order | `page / Page` |
| `openai_beta_agents_sessions_artifacts:retrieve/2,3` | `GET /agents/sessions/{session_id}/artifacts/{artifact_id}` | IDs: session_id, artifact_id; No Params | `beta_agents_sessions_artifacts_retrieve / Response` |
| `openai_beta_agents_sessions_events:create/3,4` | `POST /agents/sessions/{session_id}/events` | Params: events, idempotency_key; required events | `none / null` |
| `openai_beta_agents_sessions_events:stream/3,4` | `GET /agents/sessions/{session_id}/events` | Params: include_obfuscation | `beta_agent_event / Stream` (SSE; raw/Body use `{raw, beta_agent_event}` / `{body, beta_agent_event}`) |
| `openai_beta_agents_sessions_items:list/3,4` | `GET /agents/sessions/{session_id}/items` | Params: after, limit, order | `page / Page` |
| `openai_beta_agents_sessions_subagents:list/3,4` | `GET /agents/sessions/{session_id}/subagents` | Params: after, limit, order | `page / Page` |
| `openai_beta_agents_sessions_subagents:retrieve/2,3` | `GET /agents/sessions/{session_id}/subagents/{subagent_id}` | IDs: session_id, subagent_id; No Params | `beta_agents_sessions_subagents_retrieve / Response` |
| `openai_beta_agents_sessions_subagents_items:list/3,4` | `GET /agents/sessions/{session_id}/subagents/{subagent_id}/items` | IDs: session_id, subagent_id; Params: after, limit, order | `page / Page` |
| `openai_beta_agents_sessions_subagents_turns:list/3,4` | `GET /agents/sessions/{session_id}/subagents/{subagent_id}/turns` | IDs: session_id, subagent_id; Params: after, limit, order | `page / Page` |
| `openai_beta_agents_sessions_subagents_turns:retrieve/2,3` | `GET /agents/sessions/{session_id}/subagents/{subagent_id}/turns/{turn_id}` | IDs: session_id, subagent_id, turn_id; No Params | `beta_agents_sessions_subagents_turns_retrieve / Response` |
| `openai_beta_agents_sessions_subagents_turns_items:list/3,4` | `GET /agents/sessions/{session_id}/subagents/{subagent_id}/turns/{turn_id}/items` | IDs: session_id, subagent_id, turn_id; Params: after, limit, order | `page / Page` |
| `openai_beta_agents_sessions_traces:list/3,4` | `GET /agents/sessions/{session_id}/traces` | Params: after, limit, order | `page / Page` |
| `openai_beta_agents_sessions_turns:list/3,4` | `GET /agents/sessions/{session_id}/turns` | Params: after, limit, order | `page / Page` |
| `openai_beta_agents_sessions_turns:retrieve/2,3` | `GET /agents/sessions/{session_id}/turns/{turn_id}` | IDs: session_id, turn_id; No Params | `beta_agents_sessions_turns_retrieve / Response` |
| `openai_beta_agents_sessions_turns_items:list/3,4` | `GET /agents/sessions/{session_id}/turns/{turn_id}/items` | IDs: session_id, turn_id; Params: after, limit, order | `page / Page` |
| `openai_beta_agents_vaults:create/2,3` | `POST /vaults` | Params: metadata, name | `beta_agents_vaults_create / Response` |
| `openai_beta_agents_vaults:delete/2,3` | `DELETE /vaults/{vault_id}` | No Params | `beta_agents_vaults_delete / Response` |
| `openai_beta_agents_vaults:list/2,3` | `GET /vaults` | Params: after, limit, metadata, order, status | `page / Page` |
| `openai_beta_agents_vaults:retrieve/2,3` | `GET /vaults/{vault_id}` | No Params | `beta_agents_vaults_retrieve / Response` |
| `openai_beta_agents_vaults:update/3,4` | `POST /vaults/{vault_id}` | Params: metadata, name | `beta_agents_vaults_update / Response` |
| `openai_beta_agents_vaults_credentials:create/3,4` | `POST /vaults/{vault_id}/credentials` | Params: auth, name, metadata; required auth + name | `beta_agents_vaults_credentials_create / Response` |
| `openai_beta_agents_vaults_credentials:delete/2,3` | `DELETE /vaults/{vault_id}/credentials/{credential_id}` | IDs: vault_id, credential_id; No Params | `beta_agents_vaults_credentials_delete / Response` |
| `openai_beta_agents_vaults_credentials:list/3,4` | `GET /vaults/{vault_id}/credentials` | Params: after, limit, metadata, order, status | `page / Page` |
| `openai_beta_agents_vaults_credentials:retrieve/2,3` | `GET /vaults/{vault_id}/credentials/{credential_id}` | IDs: vault_id, credential_id; No Params | `beta_agents_vaults_credentials_retrieve / Response` |
| `openai_beta_agents_vaults_credentials:update/3,4` | `POST /vaults/{vault_id}/credentials/{credential_id}` | IDs: vault_id, credential_id; Params: auth, metadata | `beta_agents_vaults_credentials_update / Response` |
| `openai_beta_chatkit_sessions:cancel/2,3` | `POST /chatkit/sessions/{session_id}/cancel` | No Params | `beta_chatkit_sessions_cancel / Response` |
| `openai_beta_chatkit_sessions:create/2,3` | `POST /chatkit/sessions` | Params: user, workflow, chatkit_configuration, expires_after, rate_limits; required user + workflow | `beta_chatkit_sessions_create / Response` |
| `openai_beta_chatkit_threads:delete/2,3` | `DELETE /chatkit/threads/{thread_id}` | No Params | `beta_chatkit_threads_delete / Response` |
| `openai_beta_chatkit_threads:list/2,3` | `GET /chatkit/threads` | Params: after, before, limit, order, user | `page / Page` |
| `openai_beta_chatkit_threads:list_items/3,4` | `GET /chatkit/threads/{thread_id}/items` | Params: after, before, limit, order | `page / Page` |
| `openai_beta_chatkit_threads:retrieve/2,3` | `GET /chatkit/threads/{thread_id}` | No Params | `beta_chatkit_threads_retrieve / Response` |
| `openai_beta_responses:cancel/3,4` | `POST /responses/{response_id}/cancel?beta=true` | Params: betas | `beta_responses_cancel / Response` |
| `openai_beta_responses:compact/2,3` | `POST /responses/compact?beta=true` | Params: model, image, input, instructions, previous_response_id, prompt_cache_key, prompt_cache_options, prompt_cache_retention, service_tier, betas; required model | `beta_responses_compact / Response` |
| `openai_beta_responses:create/2,3` | `POST /responses?beta=true` | Params: access_programs, background, context_management, conversation, image, include, input, instructions, max_output_tokens, max_tool_calls, metadata, model, moderation, multi_agent, parallel_tool_calls, previous_response_id, prompt, prompt_cache_key, prompt_cache_options, prompt_cache_retention, reasoning, safety_identifier, service_tier, store, stream, stream_options, temperature, text, tool_choice, tools, top_logprobs, top_p, truncation, user, betas | `beta_responses_create / Response` by default; `stream => true` selects `beta_response_event / Stream`, including `{raw, beta_response_event}` / `{body, beta_response_event}` wrappers |
| `openai_beta_responses:delete/3,4` | `DELETE /responses/{response_id}?beta=true` | Params: betas | `none / null` |
| `openai_beta_responses:retrieve/3,4` | `GET /responses/{response_id}?beta=true` | Params: include, include_obfuscation, starting_after, stream, betas | `beta_responses_retrieve / Response` by default; named `stream => true` selects `beta_response_event / Stream`, including `{raw, beta_response_event}` / `{body, beta_response_event}` wrappers |
| `openai_beta_responses_input_items:list/3,4` | `GET /responses/{response_id}/input_items?beta=true` | Params: after, include, limit, order, betas | `page / Page` |
| `openai_beta_responses_input_tokens:count/2,3` | `POST /responses/input_tokens?beta=true` | Params: conversation, input, instructions, model, parallel_tool_calls, personality, previous_response_id, reasoning, text, tool_choice, tools, truncation, betas | `beta_responses_input_tokens_count / Response` |

```erlang
{ok, RawAgent} = openai_beta_agents:retrieve(
    Client, <<"agent_example">>, #{response_mode => {raw, beta_agents_retrieve}}
),
{ok, Agent} = openai_response:parse(RawAgent),
{ok, Agent} = openai_response:parse(RawAgent),
AgentData = openai_response:to_map(Agent).
```

```erlang
{ok, ArtifactBytes} = openai_beta_agents_sessions_artifacts:content(
    Client,
    #{
        session_id => <<"session_example">>,
        artifact_id => <<"artifact_example">>
    }
).
```

List pagination uses cursor pages except ChatKit's conversation cursor and Agents
environment files' token cursor (`next` becomes query `page`). Traversal is explicit;
the SDK does not prefetch pages. Agents event subscription is GET SSE. Sessions
create and Beta Responses create/retrieve select SSE with `stream => true`.
Normal SSE yields the existing Stream; raw parse yields its cursor, and explicit
Body parse yields an owned cursor that also requires Body release. Event models
support native/json serialization; raw Agents `type=error` events remain values.
Malformed JSON, connection failures and HTTP errors remain errors.

Python beta Chat's seven names reuse `openai_chat_completions:create/2,3`,
`delete/2,3`, `list/2,3`, `retrieve/2,3`, `update/3,4`, `stream/2,3` and
`openai_chat_completions_messages:list/3,4`. There is no second implementation or
second set of lifecycle rules. The existing beta parse alias is unchanged.
See [Agents workflows](HELPERS.md#agents-workflows) for compound operations.
Deprecated Assistants, Threads and old beta Realtime endpoints are excluded;
their exclusive helpers and schemas are not exposed by this implementation.

## Computed and encoding accessors

| Public API | Result | I/O |
|---|---|---|
| `openai_response:output_parsed/1` | `{ok, Value}` for the first truthy explicitly parsed Responses text value, or `{ok, null}`; wrong Response kind returns an error | None. |
| `openai_response:message_output_text/1` | Concatenated output text from a binary-key standalone message map; invalid shape returns an error | None. |
| `openai_response:encoding/1`, `openai_response:charset_encoding/1` | `{ok, Encoding}` or error; declared charset can be `null`, effective encoding falls back to UTF-8 for an unknown codec name | Metadata only. |
| `openai_body:encoding/1`, `openai_body:charset_encoding/1` | Same metadata results for a Body | Does not read, parse or release the Body. |

`output_parsed/1` follows pinned truthiness, skipping false/zero/empty text,
lists and maps; `openai_response:parsed/1` still retains all parsed values.
Computed fields do not replace ordinary server JSON fields. Recognizing a codec
name in metadata does not add a decoder or change existing decoding errors.
Structured SSE final Responses retain local parsed fields in the native view;
`openai_response:to_json/1,2` serializes the separately retained API form instead.
Original wire fields are preserved, and repeated final access does not rerun the
parser. Both cached forms remain subject to existing snapshot byte limits.
See [bytes and decoding](CONTRACTS.md#bytes-decoding-and-limits).

Browser and Responses runner APIs are compound callback workflows, described in
[Browser helpers](HELPERS.md#browser-callback-toolsets) and
[Responses runner](HELPERS.md#foreground-responses-runner); they introduce no
resource endpoint or native backend.

## Audio application drivers

| Public API | Result |
|---|---|
| `openai_audio_input:new(Client, Definition)` | `{ok, Input}` or safe error; constructor does not open a device. |
| `openai_audio_input:record(Input, Options)` | `{ok, {<<"audio.wav">>, WavBytes, <<"audio/wav">>}}` or `{ok, PCM}` with `return_pcm => true`. |
| `openai_audio_input:to_wav(PCM)` | Pure WAV conversion of explicit little-endian samples. |
| `openai_audio_pcm:validate(PCM)` | `boolean()`; validates complete frames, finite float32 data and format values. |
| `openai_audio_pcm:wav(PCM)` | `{ok, {FileName, WavBytes, ContentType}}` or safe error; pure conversion. |
| `openai_audio_pcm:float32(PCM)` | `{ok, FloatPCM}` or safe error; accepts int16/float32. |
| `openai_audio_pcm:frame_bytes(Format)` | Bytes per frame for an already valid format; this low-level helper does not validate its argument. |
| `openai_audio_player:new(Client, Definition)` | `{ok, Player}` or safe error; borrowed application driver. |
| `openai_audio_player:play(Player, Source)` (`/3` with Options) | `ok` or safe partial error. Source is PCM, binary, immutable Response or a Body owned by the caller. Binary/Response/Body bytes mean mono24kHz little-endian PCM16. |
| `openai_audio_player:play_stream(Player, Pull)` (`/3` with Options) | Pull returns `{ok, PCM, NextPull}`, `eof` or error; finite backpressure. This array/pull path does not accept a Body as a chunk. |
| `openai_audio_input:cancel/1`, `openai_audio_player:cancel/1` | Cooperative cancellation, separate from close. |
| `openai_audio_input:close/1`, `openai_audio_player:close/1` | `{ok, #{status := closed | draining}}` or safe error. |

Definition contains `driver`, optional `dtype`, `channels` and `sample_rate`.
Input defaults: `int16`,1 channel,24000Hz. Player defaults: `float32`,1 channel,
24000Hz. PCM is `#{data := Bytes, dtype := DType, channels := Channels,
sample_rate => Rate}`. Capture supports int8/uint8/int16/int32/float32; playback
accepts int16/float32. Record options are `timeout_ms` (default `null`),
`cancelled` and `should_record` zero-argument boolean callbacks, and `return_pcm`.

Playback Options accepts only `timeout_ms` (milliseconds, default `null`,0 is an
immediate deadline) and `cancelled => fun() -> boolean() end`. The same absolute
budget covers source materialization and driver effects; it never restarts at
playback. Other options are rejected before source reads or device effects.
Lazy Body reading runs in its original owner after audio admission. The SDK
does not transfer ownership or release the borrowed Body. See
[audio source ownership and cancellation](CONTRACTS.md#application-audio-drivers).

Playback returns `openai_audio_driver:error()`: common SDK errors or a safe audio
error containing `partial => #{frames => Count}`. Unconfirmed application-session
cleanup instead includes `cleanup => unconfirmed` and `partial_result` and makes
the handle unavailable for reuse. Session tokens and callback data are omitted.

The driver contains function-valued keys `open(Format, Control)/2 -> {ok, Session}`,
`read(Session, Frames, Control)/3 -> {ok, Bytes} | eof | error` for capture or
`write(Session, Float32Bytes, Control)/3 -> ok | error` for playback,
`stop(Session)/1 -> ok | error`, `await_closed(Session, CleanupBudgetMs)/2 -> ok | error`.
Control has `cancelled` and `remaining_ms`; callbacks must cooperate with cancellation.
See [ownership, conversion and cleanup](CONTRACTS.md#application-audio-drivers).

## Trusted HTTP adapters

`http_client => #{driver => Driver, ownership => borrowed}` selects an application
HTTP implementation. `borrowed` is the default; `owned` additionally requires
`close => fun() -> ok | {error, Reason} end`. Construction does no HTTP. Copies
share this context-owned descriptor; changing it by copy is rejected. Combining
it with any `protocols` set other than `[http]` is rejected rather than silently ignoring a setting. The trusted driver receives `protocols => [http]` in Control and must honor it.

| Driver callback | Required result |
|---|---|
| `start(Request, Control)` | `{ok, Session}` after allocating local session state; `Session` cannot be `undefined` |
| `send(Session, Bytes, fin_or_nofin, Control)` | `ok`; sends one binary chunk and acknowledges backpressure |
| `response(Session, Control)` | `{ok, Status, Headers}` with status 200–599 and binary header pairs |
| `next(Session, Control)` | `{ok, NonemptyBinary}` or `eof`; one pull at a time |
| `cancel(Session)` | `ok`; idempotently stops session I/O, including after EOF |
| `await_closed(Session, CleanupBudgetMs)` | `ok` only after session I/O is released; supplied budget is 2000ms |

Callbacks may return `{error, Reason}`; private reasons and exceptions are not
returned to callers. `Request` contains the HTTPS `url`, binary `method` and wire
`headers`. `Control` contains the unchanged absolute `deadline`, phase `timeouts`,
a cooperative `cancelled` callback, resolved `proxy` and checked target `tls`
options. The adapter is trusted with request credentials. It must enforce TLS
verification, hostname/SNI, deadlines and cancellation in its own backend;
Gun's guarantees cannot certify another implementation. Do not log callback
arguments or private sessions.

The SDK retains serialization, authentication, redirect/retry decisions,
metadata, Body/SSE parsing and incremental response limits. The adapter must not
add hidden retries, redirects or buffering of an unbounded response. `next` must
not prefetch another chunk until it is requested. Session cleanup is separate
from global driver close. `openai:close/1` drains and closes an owned driver once;
it never closes a borrowed driver. An unconfirmed session cleanup retains failed
admission rather than reporting a successful release. WSS does not use this
HTTP adapter.

## Frozen proxy discovery

With `trust_env => true` and no explicit proxy, construction captures environment
proxy routes once. CPython-style casing/CGI precedence, HTTP/HTTPS/ALL mounts and
NO_PROXY host/domain/port/IP/CIDR matching apply; matching itself performs no DNS.
Later environment changes do not alter a Client or its copies. Explicit
`proxy => null` chooses direct transport. `trust_env => false` disables discovery
at construction, including the optional application resolver. Copies inherit the
snapshot; explicit proxy replacement is the way to change their route selection.
TLS environment re-resolution does not silently refresh proxy routes.

`proxy_resolver => fun(Snapshot) -> {ok, Mounts} end` is an opt-in application
subset, invoked once before any I/O. Snapshot has `platform` (`darwin`, `win32` or
`unix`) and an `environment` projection containing only proxy discovery keys.
Mounts is a list of `#{match => <<"https://*.example.test">>, proxy => Proxy}`;
`proxy => null` in a matching mount bypasses a proxy. Constructor validation
rejects invalid results without exposing callback data. An explicit proxy bypasses
the resolver. Copy cannot replace it. No macOS/Windows native discovery, PAC or
WPAD integration is implied. Proxy values may contain credentials: do not log or
persist snapshots, resolver results or Client configuration.

## Deprecated APIs

> [!WARNING]
> OpenAI has deprecated these 14 operations. The SDK retains the public functions
> and types for existing applications. A provider may reject a request even if the function is
> present. Erlang may warn at compile time. The SDK does not redirect these calls.

Each signature below also accepts a final `Options` map. Use a configured Client
with bearer credentials. Supply documented parameter names as atoms or binaries,
use `undefined` or `omit` to leave out a field and `null` for explicit JSON null
where supported. Results are `{ok, Value}` or `{error, Error}`. The tables show
the default value and the cast for `response_mode => {raw, Cast}` or
`response_mode => {body, Cast}`. Parse raw results with `openai_response:parse/1`.
Read or parse Body handles as their owner and release them with
`openai_body:release/1`. See [lifetime and cleanup](CONTRACTS.md#lifetime-ownership-and-cleanup).

### Legacy Completions

`openai_completions:create(Client, Params)` sends `POST /completions`.
Supply `model` and `prompt` (text, a list of texts, token IDs, lists of token IDs
or null). Optional fields are `best_of`, `echo`, `frequency_penalty`, `logit_bias`,
`logprobs`, `max_tokens`, `n`, `presence_penalty`, `seed`, `stop`, `stream`,
`stream_options`, `suffix`, `temperature`, `top_p` and `user`. Stream options
include `include_usage` and `include_obfuscation`.

```erlang
{ok, Completion} = openai_completions:create(Client, #{
    model => Model,
    prompt => <<"Continue this sentence">>,
    max_tokens => 12
}),
Choices = maps:get(<<"choices">>, openai_response:to_map(Completion)).
```

The default is a buffered Response. With `stream => true`, consume the SSE Stream
with `openai_stream:next/1` and close it with `openai_stream:close/1`. Both paths
use cast `completion`. Parsing a streaming raw or Body result again returns the
same cursor.

The [pinned specification](https://github.com/openai/openai-python/blob/81c165b9793f72bc6d5f1d55ba318b2adde8a27f/api_reference/openapi.transformed.yml)
records shutdown of the listed legacy base models. For new OpenAI applications,
[migrate to Responses](https://developers.openai.com/api/docs/guides/migrate-to-responses).
Use `input` for a text prompt and read `openai_response:output_text/1` or
`response.output_text.delta` events. The legacy `suffix` has no direct equivalent.
Token arrays and multiple prompts need application-specific conversion.

### Fine-Tuning

See the [OpenAI self-serve fine-tuning deprecation notice](https://developers.openai.com/api/docs/deprecations#update-to-openais-self-serve-fine-tuning).
Check endpoint access and model support with your provider. There is no automatic
substitution. IDs are binaries. For cursor pages, use `openai_page:has_next_page/1`
and `openai_page:get_next_page/1` while the Client remains open.

#### Jobs

Use `openai_fine_tuning_jobs`. Job and event pages continue from the last item's ID.

| Call | Parameters and route | Result / cast |
|---|---|---|
| `create(Client, Params)` | POST /fine_tuning/jobs. Required `model`, `training_file`. Optional `method`, `hyperparameters`, `integrations`, `metadata`, `seed`, `suffix`, `validation_file`. | Response / `fine_tuning_job` |
| `list(Client, Params)` | GET /fine_tuning/jobs. Optional `'after'`, `limit`, `metadata`. | Page / `page` |
| `retrieve(Client, JobID)` | GET /fine_tuning/jobs/{fine_tuning_job_id} | Response / `fine_tuning_job` |
| `cancel(Client, JobID)` | POST /fine_tuning/jobs/{fine_tuning_job_id}/cancel | Response / `fine_tuning_job` |
| `pause(Client, JobID)` | POST /fine_tuning/jobs/{fine_tuning_job_id}/pause | Response / `fine_tuning_job` |
| `resume(Client, JobID)` | POST /fine_tuning/jobs/{fine_tuning_job_id}/resume | Response / `fine_tuning_job` |
| `list_events(Client, JobID, Params)` | GET /fine_tuning/jobs/{fine_tuning_job_id}/events. Optional `'after'`, `limit`. | Page / `page` |

#### Checkpoints

`openai_fine_tuning_jobs_checkpoints:list(Client, JobID, Params)` sends
`GET /fine_tuning/jobs/{fine_tuning_job_id}/checkpoints`. Optional `'after'`
and `limit` select the page. The result is a cursor Page (cast `page`).

#### Checkpoint permissions

Use `openai_fine_tuning_checkpoints_permissions` and the base path
`/fine_tuning/checkpoints/{fine_tuned_model_checkpoint}/permissions`.
Both GET functions support `'after'`, `limit`, `order` and `project_id`.

| Call | Operation | Result / cast |
|---|---|---|
| `create(Client, Checkpoint, Params)` | POST with required `project_ids` list | Single Page / `page` |
| `list(Client, Checkpoint, Params)` | GET, continues from `last_id` | Cursor Page / `page` |
| `retrieve(Client, Checkpoint, Params)` | GET alias without pagination | Response / `permission_retrieve_response` |
| `delete(Client, IDs)` | DELETE with `/{permission_id}` appended. Supply `fine_tuned_model_checkpoint` and `permission_id` in the IDs map. | Response / `permission_delete_response` |

```erlang
{ok, Page} = openai_fine_tuning_checkpoints_permissions:list(
    Client, Checkpoint, #{
        limit => 10,
        order => <<"asc">>
    }
).
```

#### Alpha graders

Use `openai_fine_tuning_alpha_graders`. Supply a grader map with its type and
type-specific configuration.

| Call | Parameters and route | Result / cast |
|---|---|---|
| `run(Client, Params)` | POST /fine_tuning/alpha/graders/run. Required `grader`, `model_sample`. Optional `item`. | Response / `grader_run_response` |
| `validate(Client, Params)` | POST /fine_tuning/alpha/graders/validate. Required `grader`. | Response / `grader_validate_response` |
