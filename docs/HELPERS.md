# Public helpers

Public workflows built on the [resource and common SDK APIs](API.md). These
functions compose requests, iteration, parsing or resource lifetime. Basic
Client/auth operations, Response parsing/accessors, Body readers, Stream pulls
and Page accessors remain in API.md. A name containing `parse`, `stream` or
`fold` alone does not determine the classification: `files:retrieve_content`
performs one direct HTTP operation.

- [WebSocket workflows](#websocket-workflows)
- [Query and tool builders](#query-and-tool-builders)
- [Application tool workflows](#application-tool-workflows)
- [Webhook unwrap](#webhook-unwrap)
- [Embedding billing](#embedding-billing)
- [Buffered structured parsing](#buffered-structured-parsing)
- [Responses SSE streams](#responses-sse-streams)
- [Chat streaming helpers](#chat-streaming-helpers)
- [Polling comparison](#polling-comparison)
- [Files processing](#files-processing)
- [Chunked uploads](#chunked-uploads)
- [Vector-store workflows](#vector-store-workflows)
- [Iteration and lifetime helpers](#iteration-and-lifetime-helpers)
- [Pure accumulators](#pure-accumulators)
- [Agents workflows](#agents-workflows)
- [Provider client copies](#provider-client-copies)
- [Browser callback toolsets](#browser-callback-toolsets)
- [Foreground Responses runner](#foreground-responses-runner)
- [Application audio capture and playback](#application-audio-capture-and-playback)

## WebSocket workflows

`openai_responses_connection_content_part_buffer` and
`openai_beta_responses_connection_content_part_buffer` provide `create/2`,
`append/2` and `delete/2`. Wait for the matching server acknowledgement.
Pass pre-encoded base64 as a binary or supply `{bytes, Binary}`,
`{path, Filename}` or `{io, BinaryFilePid}` for local encoding. A borrowed file
is read from its current position and stays open. File input is synchronous.
The 1 MiB frame ceiling includes base64 expansion and the JSON envelope.
Named lanes scope buffer commands. An outstanding unscoped steering reply
can temporarily prevent a default-lane create with `busy`.

The [typed connections](API.md#typed-websocket-protocols) perform the actual WSS
operations. Helpers add explicit lifecycle/projection; they make no extra HTTP
requests, run no tools/devices and never replay an attempted frame.

| Helper | Purpose / result |
|---|---|
| `openai_realtime_connection_manager:new/2,open/1` and the matching Responses, Beta Responses, Live, forks, sideband and realtime translations manager modules | `{ok, Manager}` snapshots valid options without I/O; `{ok, Connection}` opens and flushes known never-attempted frames FIFO. The creator owns entry/reads. |
| Manager `send/2,send_raw/2,on/3,off/3,once/3` | Queue messages/register callbacks before entry; after entry use the same Connection actor. The deferred queue holds at most 8 frames, including the active flush frame; empty frames count. Count/byte overflow is `capacity_exceeded`; a rejected frame is not queued. |
| Manager `unsent_frames/1,close/1` | Inspect immutable pending frames without I/O; explicit close confirms owned transport cleanup, leaving Client open. |
| `openai_websocket_error:unsent_frames/1,unsent_messages/1` | Explicit recovery from Error maps. Frames retain text/binary kind; messages include text and decodable UTF-8 binary, omitting opaque binary. Attempted frames are separately `unknown_frames`, never replay instructions. |
| `openai_responses_ws_accumulator:new/0,add_event/2,reset/1` | Pure caller-threaded progress. `add_event/2` returns `{ok, NewState}` or `{error, Error, NewState}` so sticky terminal/protocol errors are retained without mutable objects. |
| Accumulator `snapshot/1,detailed_snapshot/1,get_final_response/1` | Immutable selected/rich projection and exact terminal Response. Failed/incomplete are final values; absence of a terminal is `response_not_completed`. No socket reads. |
| `openai_responses_ws_session:new/2,lane/1,2,close/1` | Claim one stable Responses Connection and route buffered events. `lane/1` returns the initial default lane; `lane/2` reserves a unique named lane. Session close owns physical cleanup. |
| `openai_responses_ws_lane:send/2,recv/1,2,get_final_response/1,2,close/1` | A routed pull consumer; final drains with one receive budget, in milliseconds/null. Lane close detaches only that lane. |
| `openai_realtime_translation:new/1,send/2,recv/1,2,close/1` | Wrap an open translation Connection. Send `session.close` once, then keep trailing output until a valid `session.closed`. Duplicate finish is harmless; later input fails. Uncertain writes close without replay. |
| `openai_transcript_grouper:new/0,1,push/2,on/3,off/3,once/3,close/1` | Session-local display segments from public Live transcript events; no lossless transcript, VAD or playback claim. Duplicate/empty/unrelated events do not reset inactivity. |

Pinned Python value classes map to immutable Erlang values, without constructors
or network handles of their own:

| Python value | Erlang representation |
|---|---|
| `TranscriptSegment` | Binary-key map: `id`, nullable `previous_id`, `speaker` (`<<"user">>` or `<<"assistant">>`), `text`, integer `start_ms` and `end_ms`. |
| `TranscriptSegmentCloseReason` | Binary `<<"speaker_change">>`, `<<"inactivity">>`, `<<"timestamp_reset">>`, `<<"session_closed">>` or `<<"manual">>`. |
| `TranscriptSegmentClosedEvent` | Binary-key map containing `segment` and `reason`. |
| `ResponsesWebSocketOutput` | Atom-key map: `output_index`, nullable `item_id`/`type`/`name`/`call_id`, binary `arguments`/`input`, and `text` as ordered `{ContentIndex, Text}` pairs. |
| `ResponsesWebSocketSnapshot` | Atom-key map: nullable `stream_id`/`response_id`/`terminal_type`, ordered `output` list, and computed binary `output_text`. |
| `ResponsesWebSocketLimits` | The five positive atom-key budgets below, plus nullable `max_response_bytes`; configuration creates no buffers in advance. |

```erlang
{ok, Session} = openai_responses_ws_session:new(Connection, #{
    limits => #{
        max_lanes => 4,
        max_events_per_lane => 32,
        max_events => 64,
        max_bytes_per_lane => 65536,
        max_bytes => 131072
    }
}),
{ok, Lane} = openai_responses_ws_session:lane(Session, <<"answer">>),
try
    ok = openai_responses_ws_lane:send(Lane, #{
        type => <<"response.create">>,
        model => <<"gpt-5.4-mini">>,
        store => false,
        input => <<"Reply briefly.">>
    }),
    openai_responses_ws_lane:get_final_response(Lane, 15000)
after
    ok = openai_responses_ws_session:close(Session)
end.
```

The five positive limits are required application budgets, not server defaults.
`max_response_bytes` defaults to `null`; `isolate_lane_overflow` defaults to
`false`. Byte accounting uses received complete-message bytes before parsing,
not VM overhead. Default overflow ends the session; opt-in isolation fails a
lane and relieves global pressure by the largest pre-existing backlog, ties in
registration order. Unknown stream IDs remain visible on the default lane without
changing its accumulator. IDs/capacity stay reserved after detach until recovery.
No state/command is restored on recovery; sends pin the physical socket across
serialization. Raw Connection reads/dispatch cannot compete with the session.
Use one active consumer per lane; a waiting competing pull returns `busy`.
Timeout/death removes its waiter without consuming later events.
Local send-admission rejection preserves a lane's cached final and does not
reserve a create; admitted writes keep the existing known/unknown recovery
boundary. See the [queue/admission contract](CONTRACTS.md#raw-realtime-websockets).
JSON-native default-lane values remain visible, including the explicit
[null adaptation](CONTRACTS.md#raw-realtime-websockets) from pinned Python.

Accumulator state binds lane/response identity, retires replaced item IDs, keeps
unknown fields, rich reasoning/code/shell progress and sparse indexed parts.
It never executes those projected commands. A full terminal output list replaces
progress, including `[]`; omitted/null output retains progress while the exact
server final remains independently available. Reset starts a new caller-owned
state. Session final accumulation instead reuses the existing compatible SSE
final-item mechanism, accepting failed/incomplete terminals. Previously returned
Response/snapshot values remain usable after helper close.

The transcript grouper defaults are 500ms turn separation, 2000ms assistant
silence, 1000ms maximum backchannel duration and 2000ms backchannel isolation;
`additional_acknowledgments` defaults to `[]`. Null timing options inherit the
pinned defaults; finite values from 0 through 2147483647ms are accepted. Set the
backchannel duration to zero to disable suppression. Events deduplicate by ID,
timestamps must be nonnegative safe integers, overlap batches wait up to 50ms,
and timestamp resets finalize existing segments. Callback names are
`'segment.updated'` and `'segment.closed'`; snapshots have binary JSON keys and
local IDs, unrelated to remote conversation items. Ordinary callbacks run in the
push/close caller; a timer callback runs in a bounded owned dispatcher. All are
serialized outside the state owner. Exceptions return `callback_failed`; timer
exceptions notify the creator as `{openai_transcript_error, Grouper, Error}`.
Close cancels timers and drains already-running/reentrant callbacks; creator
death cleans the owner/timer/owned dispatcher, without closing any transport.
These result/error/thread mappings are Erlang-specific; grouping and handler
ordering follow pinned sync/async behavior. Caller termination can interrupt
caller-executed callbacks; creator death closes the grouper rather than applying
Python's `asyncio.shield` to callback delivery. Local fixtures do not establish
service or device E2E coverage.

## Query and tool builders

These are local operations: no HTTP, retries, polling, processes or remote
resources are created.

```erlang
{ok, Query} = openai_query:stringify(
    #{
        <<"tags">> => [<<"first">>, <<"second">>],
        <<"filter">> => #{<<"active">> => true}
    },
    #{
        array_format => repeat,
        nested_format => brackets
    }
),
{ok, ParsedQuery} = openai_query:parse(Query).
```

`openai_query:stringify/1,2` returns `{ok, Binary}`;
`openai_query:stringify_items/1,2` returns `{ok, [{BinaryKey, BinaryValue}]}`.
Array formats are `repeat` (default), `comma`, `indices` and `brackets`; nested
formats are `brackets` (default) and `dots`. Maps are ordered by Erlang key order,
not Python insertion order. Null/undefined/omit values are omitted; false, zero
and empty strings are retained when encoding. Parsing returns lists of nonempty
values per decoded key, discarding blank values and bare flags like the pinned
query helper. Comma arrays accept scalar items; invalid UTF-8, unsupported formats
and unsupported values return `invalid_argument`. Existing resource methods keep
their own query encoding; these helpers do not change those defaults.

| API | Result / intentional mapping |
|---|---|
| `openai_tools:chat_function(Descriptor)` and `/2` with options | `{ok, ToolMap}` with a nested function definition; default `strict => true`. |
| `openai_tools:response_function(Descriptor)` and `/2` | `{ok, ToolMap}` with a flat function definition; optional boolean `defer_loading`. |
| `openai_tools:agent_function(Descriptor, Handler)` and `/3` | `{ok, AgentTool}` for explicit registration with existing Agents helpers. The parameters must resolve to an object schema; no strict-schema rewrite is performed. |
| `openai_tools:text_format(Descriptor)` | `{ok, Descriptor}` after validating the explicit descriptor. |

A descriptor contains a binary `name`, JSON `schema` map and application
`parse => fun(Bytes) -> {ok, ParsedValue} end`. Optional `description` is binary;
Chat/Responses builders also accept boolean `strict`. Agent builders accept
description/deferral, not `strict`. The application supplies schema and parser:
these are explicit Erlang interfaces, not Python model reflection. Building a
tool does not execute it. Ordinary Responses/Chat never run handlers automatically.
Local object-schema references decode JSON Pointer `~1` and `~0` segments;
missing, malformed and cyclic targets return `invalid_argument`.

## Application tool workflows

These helpers use the existing Client context and borrowed application
callbacks. They do not provide a browser, computer device, shell, OS process or
native backend. Constructor and local fixture checks are not external backend
or model live verification.

| API | Result / basic operations |
|---|---|
| `openai_decisions_runner:new(Client, Definition)` | `{ok, Runner}`; Definition requires zero-argument `observe` and one-argument `candidates`, with optional one-argument `verify`. No HTTP. |
| `openai_decisions_runner:run(Runner, #{model => <<"model-id">>, input => <<"Complete the task">>}, Options)` | `{ok, Result}` with `status`, immutable `decisions`, attempted/completed candidate IDs. Uses `openai_decisions:create/2,3` when an actual selection is needed. |
| `openai_decisions_runner:close(Runner)` | `{ok, #{status => closed \| draining}}`; local only. |
| `openai_computer_tools:new(Client, #{driver => Driver})` | `{ok, Toolset}`; Driver supplies click/double_click/drag/keypress/move/scroll/type/wait callbacks of arity one and a screenshot callback of arity zero. No backend is discovered or opened. |
| `openai_computer_tools:execute(Toolset, ComputerCall, Options)` | `{ok, FunctionOutputMap}` after explicit application approvals and callbacks; no HTTP. A selector `#{response => Response, call_id => <<"call-id">>}` selects the original call from an immutable Response. |
| `openai_computer_tools:run(Toolset, Params, Options)` | `{ok, FinalResponse}`; a foreground, nonstreaming Responses loop sending the complete accumulated history and explicit tool outputs. |
| `openai_computer_tools:close(Toolset)` | `{ok, #{status => closed \| draining}}`; never closes the borrowed driver. |

For a Decisions runner, each candidate contains binary `id` and `description`,
and either `done => true` or a zero-argument `execute` callback. Exactly one done
candidate is required. A sole done candidate needs no model request. Verification
uses a fresh observation; false verification of a sole done candidate fails.
Default `max_steps` is 20; exhaustion, cancellation, invalid callback data and
action failures stop the loop. `cancelled` is a zero-argument predicate;
`request_options` applies existing HTTP options, without raw/Body result modes.
`on_diagnostic/1` observes request, selection, action, verification and step-limit
stages. Token usage is projected to validated numeric counts; callback state and
private exception values are excluded.
The exported `openai_tool_diagnostics:event()` and
`openai_tool_diagnostics:observer()` types describe detached snapshots; they
introduce no HTTP endpoint or callback registry.

Computer execution validates call/action structure, invokes explicitly supplied
`approve_safety_checks` and `before_action` predicates where required, then obtains
a final screenshot after the action batch. Driver callbacks run synchronously in
the calling application process. A Response selector is resolved once; safety
approval receives the selected validated computer call, just as for a direct call.
A screenshot supplies a computer_screenshot JSON
map with a nonempty image URL or File ID; the SDK does not capture a device itself.
`max_steps` defaults to 20. `cancelled`, `before_action`, `approve_safety_checks`,
`on_diagnostic` and normal-mode `request_options` are explicit options. Diagnostic
events cover approval, action and final screenshot outcomes. Background, streaming, conversation
and previous_response_id workflows are not supported by this loop.

There is no workflow retry, hidden overall deadline or remote rollback. Each
underlying HTTP operation still uses its configured HTTP retry/timeout policy;
set `max_retries => 0` when no HTTP repeats are wanted. An effective caller
Idempotency-Key is rotated between logical steps, not between HTTP retries.
Failures retain attempted/completed/unknown IDs and partial immutable Responses,
without private callback exception data. Remote objects, if requested by the
payload, remain application-owned and require explicit resource deletion.

One operation is admitted per handle: concurrent run/execute returns `busy`.
Each helper accepts only its own opaque handle kind. Passing a Decisions Runner
to computer helpers, or a computer Toolset to Decisions helpers, returns
`invalid_argument` before admission or close, without callbacks, HTTP or changes
to the other handle's stored data, active operation or monitors.
Close prevents new operations, returning `draining` while admitted work completes;
it does not cancel that work or close a borrowed driver. Repeated close is
idempotent while the context exists. Closed idle records, completed draining
records and records whose active owner died are removed, together with their
monitor index entries; no closed-handle tombstones accumulate. A well-shaped
absent handle is treated as stale/closed: run/execute returns `closed`, and close
returns `{ok, #{status => closed}}`. A mismatched live handle is invalid. Once
the Client context itself is gone, handle operations return the safe `closed`
error rather than a new cleanup confirmation.

Client close terminates owned HTTP work but does not forcibly interrupt an
application callback already running. After that callback returns, Client status
gates the next action, observation, screenshot and HTTP request. Errors preserve
partial Responses and attempted/completed/unknown IDs. This differs from closing
the Toolset/Runner itself, whose admitted work still drains. The SDK cannot
certify cleanup of application-owned devices. Returned immutable results survive close.
Browser tools and the general Responses runner/pull cursor are still unfinished;
these helpers do not substitute for those contracts.

## Webhook unwrap

`openai_webhooks:unwrap(Client, OriginalBytes, Headers)` and `/4` with
`#{secret => Secret}` verify the original signed UTF-8 bytes **before** JSON
parsing. They return `{ok, Response}` or a safe error. No HTTP requests, callbacks,
polling, retries, additional processes or remote resources are involved.

```erlang
{ok, Event} = openai_webhooks:unwrap(Client, OriginalBytes, IncomingHeaders),
openai_response:to_map(Event).
```

The receiver supplies the untouched body and ordered header pairs. The only unwrap
option is `secret`; absent/null/undefined inherits the Client snapshot, and an
explicit binary overrides it. There is no tolerance override here; the existing
`openai_webhooks:verify_signature/4` separately supports tolerance in seconds.
Invalid signatures retain the verifier's safe errors and take precedence over
malformed JSON. Signed malformed JSON returns `invalid_response`, intentionally
mapping Python's JSON decoding exception to an SDK error tuple.

Response is immutable, needs no close, retains the original bytes via
`openai_response:body/1`, and remains usable after Client close. Its metadata has
undefined status/request_id and empty HTTP response headers: an inbound event is
not an outbound API response. Repeating unwrap does local verification/parsing,
not an HTTP request or a shared cache. Do not call the raw-response parser on this
already-parsed Response. The local helper also works after Client close.

The pinned event model union preserves extras, including passive events from
deprecated producers. Event support is independent of HTTP availability. Unknown
events and JSON values follow pinned construction behavior without strict Pydantic
validation or automatic tool execution. Webhook receiver hosting and persistent
event-ID deduplication are application responsibilities, not provided helpers.
For a signed non-object JSON value, `openai_response:to_map/1` returns that value
(including false, zero, empty or null). Python can return the bare scalar/list;
Erlang keeps it inside the agreed immutable Response, with its original bytes.

## Shared rules

Examples require a started `openai` application and an open `Client`
created as shown in [Client setup](API.md#openainew1). `Params` means a
caller-supplied valid parameter map for that method; IDs must name accessible
resources, paths must exist, and download directories must already exist.
Examples are independent, not one sequence to run against the same objects.
They can create chargeable remote resources; local cleanup never implies
remote deletion. Tools execute only when the application explicitly registers handlers.

Helpers return safe `{error, openai:error()}` tuples for SDK failures unless
otherwise stated. Application iteration callback exceptions propagate when
cleanup succeeds; Body cleanup failure has the exception behavior described
under [iteration and lifetime helpers](#iteration-and-lifetime-helpers).
Validators instead produce a safe `validator_failed`. HTTP
status/transport errors retain the shared [error contract](API.md#error-values).
Use the core metadata accessor for the returned Response/Page/Body/Stream;
polling returns metadata from the terminal retrieve, not the initial create.
Read Stream metadata before close and Body metadata before release. Immutable
models survive local cleanup; a repeated raw/Body parse follows the stored
wrapper's cache/cursor rules, not a new helper invocation.
Each underlying request uses Client retry/timeout policy unless the specific
helper accepts an override. Polling is additional HTTP, not a retry; no helper
restarts an entire failed workflow. Do not infer arbitrary normal/raw/Body mode
support from a direct method: the restrictions below are intentional.

The [mapping](PYTHON-ERLANG-API-MAPPING.md) lists public resource
workflows, iteration helpers and accumulators separately from direct operations
and common SDK primitives. The pinned Python SDK is an external
behavioral reference, not an Erlang runtime dependency. Implementation,
local/reference coverage and positive live coverage are distinct.

## Embedding billing

`openai_embedding_billing:new(Model)` creates a private owner-local pool.
Use `bind(Pool, Client, #{key_alias => Alias})` with a fixed API key, verified
organization and project, the standard OpenAI endpoint, redirects disabled
and no transport hooks or custom headers. Only supply `verified_funding_source`
and `verified_organization_name` after independent verification. Never use a
credential as an alias. Both constructors return `{ok, Handle}`.

Each worker holds its own borrowed Client. Matching bindings share billing state.
The pool retains neither workers nor pending issues. Keep the original worker
and issue together until confirmation. Repeated ambiguous denials with the
same worker, scope generation and code share an opaque confirmation token.
Changing a scope invalidates its outstanding confirmations. Replacing a
binding invalidates its previous workers and their confirmations.

`create(Worker, #{input => Input, timeout_ms => Timeout})` sends at most one
request. A `{paused, Issue}` result requires application handling. Confirm
an ambiguous denial with `confirm_issue(Worker, Issue)` only after checking
its scope. Read `{ok, States}` from `snapshot(Worker)` before verifying a
billing change, then use `confirm_change(Worker, Before)`. A current pause may
be supplied as `probe` for one unsent job. Reconcile uncertain outcomes before
resubmission. `close(Pool)` removes local state and leaves borrowed Clients open.

## Buffered structured parsing

Responses parsing and streaming apply developer `additional_tools` and
`configuration_update.tools` history to parser selection. A replacement
clears active tools while retaining definitions for later references, including
namespace members. Explicit `extra_body` input or tools take precedence.
A stream stops using a text parser after a different format replaces it.
The Computer and Responses runners do not execute dynamic tool updates.
The service may reject tool updates when the organization lacks access.
This also applies to input token counting.

| Public function | Counterpart / result |
|---|---|
| `openai_chat_completions:parse/2,3` | `chat.completions.parse`; normal immutable Response |
| `openai_beta_chat_completions:parse/2,3` | Beta alias of the same implementation |
| `openai_responses:parse/2,3` | `responses.parse`; normal immutable Response |

Each resource exports `parse(Client, Params)` and `parse(Client, Params, Options)`.
Client has type `openai:client()`; Params/Options use the module's exported
`parse_params()`/`parse_options()` types (beta reuses Chat's types). Both return
`{ok, openai_response:response() | openai_body:body()} | {error, openai:error()}`.
Chat Params reuse create fields except `stream`; Responses adds `text_format`
and local `output_parser`. Options reuse request extras, retry/timeout and Body
limits. Default modes are `parsed_chat_completion` and `parsed_responses`.
The core [parsed value accessor](API.md#response-values) reads the separate
derived values; it is not another create/validation workflow.

A descriptor is `#{name := binary(), schema := map(), parse := Validator}`.
Validator receives original text/arguments bytes and returns `{ok, Value}` or
`{error, Reason}`. The application owns validation; no schema validator, class
inference or hidden JSON-type conversion is installed.

```erlang
Schema = #{
    <<"type">> => <<"object">>,
    <<"properties">> => #{<<"ok">> => #{<<"type">> => <<"boolean">>}},
    <<"required">> => [<<"ok">>],
    <<"additionalProperties">> => false
},
Validate = fun(Bytes) ->
    case json:decode(Bytes) of
        #{<<"ok">> := true} = ParsedValue -> {ok, ParsedValue};
        _ -> {error, invalid}
    end
end,
TextFormat = #{
    name => <<"flag">>,
    schema => Schema,
    parse => Validate
},
{ok, Response} = openai_responses:parse(
    Client,
    #{
        model => <<"gpt-6-luna">>,
        input => <<"Return ok=true.">>,
        store => false,
        text_format => TextFormat
    }
),
{ok, #{values := Values}} = openai_response:parsed(Response).
%% Example Values: [{[<<"output">>,0,<<"content">>,0,<<"text">>],
%%                   #{<<"ok">> => true}}]. Indices follow actual wire order.
```

Chat uses `response_format => {typed, TextFormat}`. Responses `output_parser => Fun`
overrides only local parsing; `null` disables it, and `undefined` inherits the
descriptor's `parse` callback.
It is never sent. A plain JSON format map does not imply typed parsing.
Strict function tools may carry a root `parse => Validator`, stripped from the
wire; without it, matching strict arguments use JSON decoding. Tools never execute.

For example, using descriptor `TextFormat` above and valid Chat `messages`/`model`,
`openai_chat_completions:parse(Client, ChatParams#{response_format => {typed, TextFormat}})`
creates one completion. `openai_beta_chat_completions:parse(Client, ChatParams)`
is the same helper implementation under the beta facade; it does not add a
second operation unless the caller invokes both. Normal parsing uses one POST
(`/chat/completions` or `/responses`), then local validation. Explicit repeated
parse on parsed-raw never sends another POST.

Validator failures return safe `validator_failed`, without their private reason.
Successful validator strings and object keys must be valid UTF-8, recursively;
invalid or truncated sequences also return `validator_failed` and are not cached.
Paths use binary keys/zero-based array positions identifying original text or
arguments. Derived false/0/empty/null values are retained. `to_map`/`to_json`
retain original server extras, not injected parsed members.

**Parsed raw responses:** `{raw, parsed_responses}` or
`{raw, parsed_chat_completion}` returns Body with fully buffered bytes and lazy
validation. Chat also has `{body, parsed_chat_completion}` for lazy HTTP reading.
`openai_responses:parse/2,3` has no lazy HTTP Body mode. For typed SSE,
use `openai_responses:stream/2` with `text_format`. In the following example,
`Params` is the same map of model, input, storage and format options passed to
`openai_responses:parse/2` above.

```erlang
{ok, ParsedRawBody} = openai_responses:parse(
    Client,
    Params,
    #{response_mode => {raw, parsed_responses}}
),
try
    {ok, ParsedResponse} = openai_body:parse(ParsedRawBody),
    % cached success; no HTTP/validator repeat
    {ok, ParsedResponse} = openai_body:parse(ParsedRawBody),
    {ok, Bytes} = openai_body:content(ParsedRawBody),
    Metadata = openai_body:metadata(ParsedRawBody)
after
    ok = openai_body:release(ParsedRawBody)
end.
```

`openai_body:close/1` and `openai:close/1` preserve complete cache/success until release;
materialized Response values survive release. Failed validation is not cached;
explicit parse retries validation only. Partial reading never enables replay.
The `raw_bytes` and `decoded_bytes` keys in the request `body_limits` map apply both to explicit parsed-raw
and to parsed-raw selected by the exact `true` raw header, including gzip bodies.
Invalid limits return `invalid_argument` before credential callbacks or HTTP.
See [contracts](CONTRACTS.md#structured-parsing) and the
[runnable example](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/structured_parse.erl).

## Responses SSE streams

`openai_responses:stream(Client, Params)` and `stream(Client, Params, Options)`
return `{ok, openai_stream:stream()} | {error, openai:error()}`. This call opens
the request immediately; Python's manager defers opening until context entry.
No separate Erlang manager process is needed. The helper requires
`model` and `input` for a new response. Alternatively supply `response_id` to
retrieve a stored stream, with optional `include`, `include_obfuscation`,
`starting_after`, `tools` and `text_format`. Do not mix new-response parameters
with `response_id`. The helper filters its cursor locally after accumulation;
ordinary streaming `retrieve` sends `starting_after` to the server. Neither reconnects.

```erlang
{ok, Stream} = openai_responses:stream(
    Client,
    #{
        model => <<"gpt-6-luna">>,
        input => <<"Reply briefly.">>,
        store => false
    }
),
try
    case openai_responses_stream:get_final_response(Stream) of
        {ok, Response} -> openai_response:output_text(Response);
        {error, Error} -> maps:get(kind, Error)
    end
after
    ok = openai_stream:close(Stream)
end.
```

| Operation | Result |
|---|---|
| `openai_responses_stream:until_done(Stream)` | `ok \| {error, Error}`; drains the same cursor |
| `openai_responses_stream:get_final_response(Stream)` | `{ok, Response} \| {error, Error}`; requires completed |

`response.failed` and `response.incomplete` are delivered as events, followed
by `eos`; they are not completion. Without `response.completed`, the final
helper returns `response_not_completed`. Transport/decode errors remain
separate. Metadata belongs to the opening HTTP request; read it before close.
Draining never closes or deletes a stored Response automatically, so retain
the `try/after` below even after a successful final result.

Events use binary JSON keys. Text/function delta wrappers add `snapshot`, text
done adds `parsed`, and completed carries the parsed response map. Locally use
`openai_response:construct(EventMap, stream_event)` with existing `to_map/1,2`
and `to_json/1,2`; this maps event model helpers without an HTTP request.
Its metadata status is `undefined`, not an invented server status. Streaming
final values carry real opening metadata but `body/1` rejects them: an event
value is not a buffered copy of the original SSE HTTP body.

Optional `text_format` is `#{name => Name, schema => StrictSchema, parse => Validator}`.
The application supplies the supported strict schema and
`fun((UTF8Bytes) -> {ok, JSONValue} | {error, Reason})` implementing validation,
coercion and defaults. SDK does not validate arbitrary JSON Schema. Only schema
is sent; conflicts with the `<<"format">>` key in the `<<"text">>` object are rejected. Callback failures become safe
`validator_failed`, without reason/text. Final-answer/null/missing phase is
parsed; commentary is not. Strict function arguments use JSON decoding; a local
`parse` callback on a typed tool supplies application validation, independently
of its wire `strict` flag. Tools are never executed.

The high-level helper skips only the confirmed service keepalive; raw preserves
it. This is an explicit [difference from pinned Python](CONTRACTS.md#responses-completion-and-heartbeat),
not a generic unknown-event filter.

Options reuse phase timeout, optional total deadline, retries and extras;
`stream_limits` optionally sets nonnegative `line_bytes`, `event_bytes`,
`snapshot_bytes` or `null`, with no default byte cap. See
[stream contracts](CONTRACTS.md#event-streams) for limits, errors and lifecycle.
Python counterparts: [raw Stream](https://github.com/openai/openai-python/blob/81c165b9793f72bc6d5f1d55ba318b2adde8a27f/src/openai/_streaming.py),
[Responses stream/state](https://github.com/openai/openai-python/blob/81c165b9793f72bc6d5f1d55ba318b2adde8a27f/src/openai/lib/streaming/responses/_responses.py).

### Typed text format

The application validates the decoded value; supplying a schema alone does not
install a validator.

```erlang
Format = #{
    name => <<"Answer">>,
    schema => #{
        <<"type">> => <<"object">>,
        <<"properties">> => #{<<"value">> => #{<<"type">> => <<"string">>}},
        <<"required">> => [<<"value">>],
        <<"additionalProperties">> => false
    },
    parse => fun(Bytes) ->
        case json:decode(Bytes) of
            #{<<"value">> := Value} = Data when map_size(Data) =:= 1, is_binary(Value) ->
                {ok, Data};
            _ ->
                {error, invalid_answer}
        end
    end
},
{ok, Stream} = openai_responses:stream(
    Client,
    #{
        model => <<"gpt-6-luna">>,
        input => <<"Return value OK.">>,
        text_format => Format,
        store => false
    }
),
try
    openai_responses_stream:get_final_response(Stream)
after
    ok = openai_stream:close(Stream)
end.
```

### Streaming retrieve

Use the ID of a background response created with streaming and storage enabled.
This helper accumulates events before filtering them locally. It needs the
original lifecycle events. A successful connection does not guarantee a
complete response. Check both return values for errors, including
`response_not_completed`, before using the result.

```erlang
{ok, Stream} = openai_responses:stream(
    Client,
    #{
        response_id => StoredID,
        starting_after => 5
    }
),
try
    NextEvent = openai_stream:next(Stream),
    {NextEvent, openai_responses_stream:get_final_response(Stream)}
after
    ok = openai_stream:close(Stream)
end.
```

The [runnable local example](../examples/README.md#responses-sse) demonstrates
all three with fake credentials and saved captures.

## Chat streaming helpers

`openai_chat_completions:stream(Client, Params[, Options])` opens a high-level
Chat event cursor. Omit the `stream` parameter: this helper sets it itself.
`openai_stream:next/1` returns `{ok, EventMap}`, `eos`, or a safe error tuple.
`openai_chat_completions_stream:until_done/1` drains and returns `{ok, Cursor}`;
`get_final_completion/1` drains and returns `{ok, Response}` or an error.
`current_completion_snapshot/1` reads the current immutable snapshot without
draining. `close/1` aliases `openai_stream:close/1`. Close cursors in `try/after`.
Chat named top-level parameters accept atom/binary spellings; nested JSON
message/tool fields use binary keys, as in the resource examples.

Typed `response_format` is `{typed, #{name := binary(), schema := map(),
parse := fun((binary()) -> {ok, JSONValue} | {error, term()})}}`. The schema is
sent with `strict=true`; the application callback validates final content and
returns its parsed value. Partial JSON snapshots do not invoke this callback
and do not claim schema validity. No Pydantic or JSON Schema validator is built in.

```erlang
Format =
    {typed, #{
        name => <<"Flag">>,
        schema => #{
            <<"type">> => <<"object">>,
            <<"properties">> => #{<<"ok">> => #{<<"type">> => <<"boolean">>}},
            <<"required">> => [<<"ok">>],
            <<"additionalProperties">> => false
        },
        parse => fun(Bytes) ->
            case json:decode(Bytes) of
                #{<<"ok">> := Flag} = Value when is_boolean(Flag), map_size(Value) =:= 1 ->
                    {ok, Value};
                _ ->
                    {error, invalid_answer}
            end
        end
    }},
{ok, Stream} = openai_chat_completions:stream(Client, Params#{response_format => Format}),
try
    openai_chat_completions_stream:get_final_completion(Stream)
after
    ok = openai_stream:close(Stream)
end.
```

Strict function tools are parsed as JSON; an optional atom `parse` callback on
a binary-keyed strict function tool supplies application validation and is never
sent over HTTP. Tools are not executed. Invalid validators produce
`validator_failed`; typed `length`/`content_filter` finishes produce
`length_finish_reason`/`content_filter_finish_reason`, with an optional immutable
`completion` on the Error. EOF alone does not assert model completion.

For offline accumulation, `new(Format, Tools) -> {ok, State}`, then
`handle_chunk(State, Chunk) -> {ok, NewState, Events}` on
`openai_chat_completions_stream`; snapshot/final helpers also accept this state.
This pure API does not create HTTP metadata or establish transport completion.

## Polling comparison

All intervals and maximum waits below are milliseconds. Polling does not add an
HTTP deadline or delete remote objects. Inspect returned terminal data; a returned
failed resource is not a successful processing outcome.

| Helper | Interval / default | Maximum wait / zero | Terminal failure | Request overrides |
|---|---|---|---|---|
| `openai_files:wait_for_processing/2,3` | `poll_interval_ms`, 5000 | `max_wait_ms`, 1800000; zero still retrieves initially and can wait/retrieve again before checking elapsed time | `error`/`deleted` returned as Response | Poll settings only; HTTP uses Client policy. |
| `openai_vector_stores_files:poll/2,3` | Explicit interval, otherwise first server hint or 1000 | Optional `max_wait_ms`, unbounded by default; zero sends no poll GET | Non-`in_progress` status returned, including failed/cancelled | Poll settings only; create-and-poll HTTP overrides apply to creation only. |
| `openai_vector_stores_file_batches:poll/2,3` | Explicit interval, otherwise first server hint or 1000 | Optional `max_wait_ms`, unbounded by default (Erlang extension); zero sends no poll GET | Stops when the `<<"in_progress">>` value in the `<<"file_counts">>` object is zero; inspect failed counts/status | Poll settings only; create-and-poll HTTP overrides apply to creation only. |

Vector-store maximum waits bound the loop/sleep, not an in-flight HTTP request.
Only an explicitly supplied vector-store interval sets the custom poll
header. Client close interrupts waiting. Upload-and-poll workflows have their own
finite option sets; they do not forward arbitrary request overrides to every GET.
See the individual sections for ordering, errors and remote ownership.

## Files processing

`openai_files:wait_for_processing(Client, FileID[, PollOptions])` maps Python
`client.files.wait_for_processing`. It initially calls `openai_files:retrieve/2,3`,
then additional GETs while processing remains nonterminal. It returns
`{ok, Response}`, including terminal `error`/`deleted`; inspect status rather
than assuming indexing succeeded. It does not create or delete a File.

```erlang
{ok, File} = openai_files:wait_for_processing(
    Client,
    FileID,
    #{
        poll_interval_ms => 5000,
        max_wait_ms => 1800000
    }
),
Status = maps:get(<<"status">>, openai_response:to_map(File)).
```

Poll options: `poll_interval_ms => non_neg_integer()` (5000 default),
`max_wait_ms => non_neg_integer()` (1800000 default). The initial terminal result
returns immediately. Otherwise the helper waits, retrieves, then checks elapsed
time; this is not an added HTTP deadline. Exhaustion returns `timeout` with
`phase => file_processing`. Client close interrupts waiting. See
[polling and binary details](CONTRACTS.md#resource-specific-behavior).
Counterpart: pinned [Files](https://github.com/openai/openai-python/blob/81c165b9793f72bc6d5f1d55ba318b2adde8a27f/src/openai/resources/files.py).

Both options accept nonnegative integers only; this helper has no per-request
raw/Body or HTTP-extra options. After a nonterminal initial result it sleeps,
retrieves, checks retrieval errors, then elapsed time, then the new status.
Thus `max_wait_ms => 0` does not suppress the initial GET or guarantee only one
GET. Waiting does not cancel server processing; the caller retains ownership.

## Chunked uploads

`openai_uploads:upload_file_chunked(Client, Params[, Options])` maps Python's
same-named helper: POST Upload, sequential POST parts, POST complete. Params
are `file`, `mime_type`, `purpose`, with optional `filename`, `bytes`,
`part_size` and `md5`. Use a positive `part_size`; the default is 67108864 bytes.
It is a byte count, not an HTTP limit. The current finite contract also retains
reference edge cases: zero completes without parts; a negative value sends all
binary bytes in one part, while file sources support `-1` for read-all and give
`file_error` for other negatives. `null`/`undefined` select the default.
The finite source forms here are bytes, `{path, Path}` (eager snapshot), or
`{file, Path}` (SDK-owned lazy file), not producer callbacks.

```erlang
{ok, Upload} = openai_uploads:upload_file_chunked(
    Client,
    #{
        file => {file, UploadPath},
        mime_type => <<"text/plain">>,
        purpose => <<"assistants">>,
        part_size => 65536
    },
    #{max_retries => 0}
),
UploadData = openai_response:to_map(Upload).
```

Counterparts: `client.uploads.create/complete/cancel/upload_file_chunked` and
`client.uploads.parts.create`. The helper sends parts sequentially (default
67108864 bytes), closes local file I/O on error, and completes with ordered part IDs.
Binary source requires filename and bytes; `{file,Path}` infers basename/stat size,
explicit metadata wins. The helper does not retry the whole workflow or automatically
cancel a remote Upload. For explicit finally cleanup of IDs, use the low-level
methods as in [uploads_chunked.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/uploads_chunked.erl).
Completed Upload contains a File; delete that File separately when no longer needed.

Explicit `response_mode` is rejected by this helper. Request extras and
timeout/retry overrides apply to each request; a legacy raw header is parsed
for intermediate IDs and can select the final raw result. Use direct operations
for Body-mode workflows. Stop at the first create/part/complete error. A failed
workflow can leave a remote Upload or File; errors do not provide the vector
helper's `upload_summary`. Use direct operations when the application must
persist every intermediate ID and explicitly cancel an unfinished Upload.

## Vector-store workflows

`Client` is an open Client. `FileIDs = #{vector_store_id => VectorStoreID, file_id => FileID}`
and `BatchIDs = #{vector_store_id => VectorStoreID, batch_id => BatchID}` use accessible,
nonempty binary IDs. Sources must be readable. All results below are normal
`{ok, Response}` or safe errors, not selectable raw/Body result wrappers.

| Public signature (final Options may be omitted) | Base operations / Options |
|---|---|
| `openai_vector_stores_files:poll(Client, FileIDs, PollOptions)` | Retrieve attachment repeatedly; poll options only |
| `openai_vector_stores_files:create_and_poll(Client, FileIDs, Params, Options)` | Attach existing File once, then poll; attributes/chunking in Params; poll and create request overrides in Options |
| `openai_vector_stores_files:upload(Client, VectorStoreID, Params, Options)` | `openai_files:create/2,3` with purpose assistants, then attach; file/chunking in Params; Options must be `#{}` |
| `openai_vector_stores_files:upload_and_poll(Client, VectorStoreID, Params, PollOptions)` | Upload, attach, poll; file/attributes/chunking in Params |
| `openai_vector_stores_file_batches:poll(Client, BatchIDs, PollOptions)` | Retrieve batch repeatedly; poll options only |
| `openai_vector_stores_file_batches:create_and_poll(Client, VectorStoreID, Params, Options)` | Create file batch once, then poll; create Params and create request/poll Options |
| `openai_vector_stores_file_batches:upload_and_poll(Client, VectorStoreID, Params, Options)` | Concurrent `openai_files:create/2,3`, then one batch create, then poll; required files, optional file_ids/chunking; max_concurrency (default 5, positive integer) and poll options |

`openai_vector_stores_files:poll(Client, FileIDs, PollOptions)` and
`openai_vector_stores_file_batches:poll(Client, BatchIDs, PollOptions)` return terminal
Response values, including failed/cancelled status. `poll_interval_ms` is an
optional nonnegative integer; absent uses the first `openai-poll-after-ms` hint,
then 1000ms default. Only an explicit interval sends the custom poll header.
`max_wait_ms` is optional, defaults unbounded; zero performs no poll GET.
It limits the loop/sleep, not the HTTP request's own timeout/retry policy.
The batch maximum is an Erlang extension.

File helpers (each final Options may be omitted):

```erlang
{ok, Attached} = openai_vector_stores_files:create_and_poll(
    Client,
    FileIDs,
    #{attributes => #{<<"checked">> => true}},
    #{poll_interval_ms => 100}
),
{ok, Uploaded} = openai_vector_stores_files:upload(
    Client,
    <<"vs_example">>,
    #{file => {<<"notes.txt">>, {file, UploadPath}, <<"text/plain">>}}
),
{ok, Indexed} = openai_vector_stores_files:upload_and_poll(
    Client,
    <<"vs_example">>,
    #{file => {<<"notes.txt">>, <<"notes">>}},
    #{max_wait_ms => 5000}
),
{ok, Batch} = openai_vector_stores_file_batches:create_and_poll(
    Client,
    <<"vs_example">>,
    #{file_ids => [<<"file_example">>]},
    #{max_wait_ms => 5000}
),
Result = openai_vector_stores_file_batches:upload_and_poll(
    Client,
    <<"vs_example">>,
    #{
        files => [{<<"a.txt">>, <<"a">>}, {<<"b.txt">>, <<"b">>}],
        file_ids => [<<"already_uploaded">>]
    },
    #{
        max_concurrency => 5,
        max_wait_ms => 5000
    }
).
```

Uploads use purpose `assistants`; the caller owns every created remote File.
Invalid parent/path IDs fail before opening sources, credentials or HTTP; caller
mailbox messages and unrelated monitor notifications are preserved.
No automatic rollback occurs. Errors may contain `upload_summary` with original
error, acknowledged `uploaded_files` (input index/File ID/request ID),
`unknown_inputs`, `not_started_inputs` and `local_cleanup => confirmed | unconfirmed`.
Keep those IDs for manual cleanup. Ordinary upload failure drains the queue;
Client close/cancellation stops admission and cancels active work. No batch is
created when uploads fail. Unconfirmed local cleanup is an error, not success.
Poll time starts after creation/upload/attachment; no hidden helper HTTP deadline.

To poll existing attachments directly, use
`openai_vector_stores_files:poll(Client, FileIDs, #{max_wait_ms => 5000})` or
`openai_vector_stores_file_batches:poll(Client, BatchIDs, #{max_wait_ms => 5000})`.
These calls do not upload or create a batch, and do not cancel remote indexing
when the local maximum expires.

These map the same-named Python vector-store helpers. Python file polling's
`max_wait_seconds` maps to integer `max_wait_ms`; the batch maximum is an
explicit Erlang extension. Poll options accept nonnegative integers (omission
or `undefined` leaves the default); `null` is not accepted. File polling stops
when status is not `in_progress`, including failure/cancellation; batch polling
uses the `<<"in_progress">>` value in the `<<"file_counts">>` object, not just status. Inspect terminal data yourself.
Missing/malformed polling data gives `invalid_response`.

Create request overrides apply to creation only, not subsequent polling.
Poll requests use Client HTTP policy; no `response_mode` option is accepted.
The caller owns uploaded Files independently of their VectorStore attachment:
deleting an attachment/store is not File deletion. Retain acknowledged IDs and
unknown outcomes for manual reconciliation. Ordinary concurrent upload errors
finish the queued work (sync mapping); cancellation/Client close stops admission
and confirms active worker cleanup within the existing bounded budget.

## Iteration and lifetime helpers

These compose the common SDK primitives; they do not introduce endpoints or
instantiate foreign manager objects. Callback state belongs to the caller.
They never issue a second request to replay an already-open Body/Stream.

| Public function | Work, stopping and cleanup |
|---|---|
| `openai_stream:fold(Stream, Fun, Acc)` | Pull events, `Fun(Event, Acc)` returns next Acc or `{halt, Acc}`; returns `{ok, Acc}`/error and always closes Stream, including exceptions |
| `openai_stream:consume(Stream, Fun)` | Required arity-1 callback; `stop` halts, other values continue; returns `ok`/error and always closes; cleanup failure can replace normal result |
| `openai_page:fold(Page, Fun, Acc)` | Visit items, lazily fetch continuation pages as needed; returns `{ok, Acc}`/error |
| `openai_page:fold_pages(Page, Fun, Acc)` | Same, one callback per Page |
| `openai_body:fold(Reader, Fun, Acc)` | Pull chunks, Acc or `{halt, Acc}`; returns `{ok, Acc}`/error; always releases Body |
| `openai_body:with(Body, Fun)` | Return `Fun(Body)` result; finally release on return or exception |
| `openai_body:write_to_file(Body, Path)` | Same as stream_to_file with empty Options |
| `openai_body:stream_to_file(Body, Path, Options)` | iter_bytes then sequential file writes; `ok`/error; closes local file and releases Body |

Page callbacks also support `{cont, Acc}`. Early halt never requests the next
page. Exceptions propagate; Page owns no active cursor requiring release.
Each continuation can use the original Client's retry policy and preserves
request/query/options; repeated traversals can repeat HTTP. Loaded values
survive Client close, but continuation requires that Client context.
Continuation resets `response_mode` to `page` and removes the canonical
request raw marker; other request/query settings are retained. Client-default
raw markers still apply. Folds expect a Page from each continuation and return
`invalid_response` for a wrapper; use explicit `get_next_page` and parse/release
that wrapper when using those Client defaults.
For example, `openai_page:fold_pages(Page, fun(PageValue, ItemCount) -> ItemCount + length(openai_page:items(PageValue)) end, 0)`
counts loaded items across continuation pages. A Stream equivalent is
`openai_stream:fold(Stream, fun(_Event, EventCount) -> EventCount + 1 end, 0)`, which closes the
cursor when it stops. `openai_body:write_to_file(Body, DownloadPath)` is the
default-options form of the file example below.

Stream/Body folds treat `{cont, Acc}` as an ordinary accumulator, not a control
marker. They attempt close/release even on early halt or callback exception. Body
release frees the cache and closes related cursors; it is stronger than
`openai_body:close/1`, which retains cache/parser buffers. Cleanup never deletes remote
resources. File helpers truncate the destination, do not create parents and
retain any partial file on failure. Options are iter_bytes options (`chunk_size`
positive integer/null/undefined), not new HTTP parameters.

**Body cleanup failure:** `with/2` executes `ok = openai_body:release(Body)`
in `after`; `fold/3`, `write_to_file/2` and `stream_to_file/3` use this helper.
If release returns `{error, CleanupError}`, the helper raises
`error:{badmatch, {error, CleanupError}}`. This replaces a normal result,
including an error tuple, and can replace the original callback exception.
Only successful cleanup preserves the original result/exception. This is the
current implementation, not a guarantee that cleanup failures are returned as
error tuples. Changing that policy would require a separate runtime decision.

Stream folds differ: a cleanup error after normal return is returned as an
error tuple; after a callback exception they attempt close and re-raise the
original exception. Page folds have no cursor/cache owner to release.

```erlang
{ok, First} = openai_page:fold(
    Page,
    fun(Item, _Acc) -> {halt, Item} end,
    none
).
```

```erlang
ok = openai_stream:consume(
    Stream,
    fun(Event) -> io:format("~p~n", [Event]) end
).
```

```erlang
{ok, Reader} = openai_body:iter_bytes(Body, #{chunk_size => 65536}),
{ok, Count} = openai_body:fold(
    Reader,
    fun(Bytes, ByteCount) -> ByteCount + byte_size(Bytes) end,
    0
).
```

```erlang
{ok, Data} = openai_body:with(
    Body,
    fun(OpenBody) -> openai_body:json(OpenBody) end
).
```

```erlang
ok = openai_body:stream_to_file(Body, DownloadPath, #{chunk_size => 65536}).
```

Prerequisites: an unconsumed Body
or its complete cache, an owner-held Stream/Reader, an immutable Page, and a
writable DownloadPath, as applicable. Python counterparts are stream iteration,
auto-paging and response context/file helpers; these Erlang callback adapters
and explicit release are language/lifetime mappings, not Python method aliases.

## Pure accumulators

The public Chat accumulator uses `new(Format, Tools) -> {ok, State}` and
`handle_chunk(State, Chunk) -> {ok, NewState, Events} | {error, Error}`.
Chat snapshot/final functions also accept State. Input is decoded chunk
data, not arbitrary bytes. This exposes a pure Erlang state API inspired by
the pinned internal accumulator, not a direct public Python method. Responses
state transition exports marked `-doc false` are internal and are not part of
this usage reference. See [stream contracts](CONTRACTS.md#event-streams)
and [Chat helpers](#chat-streaming-helpers) for parser/validator behavior.

```erlang
{ok, State0} = openai_chat_completions_stream:new(#{}, []),
{ok, State1, Events} = openai_chat_completions_stream:handle_chunk(State0, Chunk),
Snapshot = openai_chat_completions_stream:current_completion_snapshot(State1).
```

Chunk must be a valid decoded Chat completion chunk. Pure state has no network
ownership or local cleanup and cannot prove transport EOF, metadata or live
completion. Preserve each returned state; do not use it as a second live cursor.

## Runnable examples

With an OpenAI API key, try [streaming a structured answer](../examples/README.md#responses_streaming), [returning a tool result](../examples/README.md#tool_result) or [continuing a conversation over WebSocket](../examples/README.md#responses_websocket).

The [local SDK recipes](../examples/README.md#local-example-catalogue) cover [structured parsing](../examples/README.md#buffered-structured-parsing), [Responses SSE](../examples/README.md#responses-sse), [Chat streams](../examples/README.md#chat-completions), [pagination](../examples/README.md#pagination), [lazy bodies](../examples/README.md#lazy-http-body), [chunked uploads](../examples/README.md#media-resources) and [vector stores](../examples/README.md#vector-stores). These fixtures run without cloud credentials.

## Agents workflows

These helpers use the resource methods in the
[API catalogue](API.md#agents-chatkit-and-beta-responses) and the existing
Client, HTTP, multipart, Page, Body and Stream mechanisms.

| Helper | Base operations and ownership |
|---|---|
| `openai_beta_agents_environments_files:prepare/2,3` | Destination-to-local-path map; one Files create per entry, sequentially. Returns `#{files := [...], uploaded_file_ids := [...]}`. Stops on the first error; successful uploads remain caller-owned. |
| `openai_beta_agents_environments_files:prepare_directory/2,3` | `#{root := Path, destination := <<"/workspace/input">>, include := [<<"*.txt">>]}`; `Path` accepts a string or binary filesystem path, including Unicode names. Explicit relative include patterns select regular files, then prepare; symlinks are rejected and source identity is checked before upload. No implicit recursive inclusion or new count cap. |
| `openai_beta_agents_environments_files:upload/3,4` | Environment ID and `#{file := Part, path := <<"/workspace/input.txt">>}`. Files create followed by environment files create; returns `#{uploaded_file_id := ID, file := Response}`. No automatic deletion. |
| `openai_beta_agents_sessions:stream/3,4` | Existing idle Session ID and `#{input := BinaryOrMessages}`. GET session, subscribe GET events, then POST input. Requires a single input writer. No polling or reconnect. |
| `openai_beta_agents_sessions_artifacts:for_result/2,3` | Local immutable selector from `#{turn := #{<<"id">> := TurnID, <<"session_id">> := SessionID}}`. No HTTP and no new process. |
| `openai_beta_agents_result_artifacts:content/2,3` | Selector plus exact path: scan all artifact list pages, require exactly one session/turn/path match, then one content GET. Binary/raw/Body follow content options. |
| `openai_beta_agents_result_artifacts:download/3,4` | Selector, exact path and explicit destination: same full-page lookup, then Body streaming to file. Returns the artifact Response. Destination remains caller-owned, including partial files on failure. |
| `openai_agent_stream:with_result_collection/1` | Enable collection before consuming events; no HTTP. Enabling after iteration started fails with `collection_started_late`. |
| `openai_agent_stream:get_final_result/1` | Drain the current turn, executing only explicitly registered callbacks; return immutable `#{turn, messages, output_text, parsed}`. Successful results are cached in the existing cursor; no HTTP/validation on a cache hit. |
| `openai_agent_stream:parse/2` | Parse an immutable result with an application descriptor. No HTTP or handle is needed; each explicit call runs the validator again, including after Stream close. Corresponds to the reference result object's `parse` method. |

Artifact download returns the selected artifact value from a Page, not the content
HTTP response. Its per-item HTTP metadata may be absent. Use explicit raw/Body
content when content-response metadata is needed; release a returned Body.

Preparation validates targets under `/workspace/`, reserved/conflicting paths,
regular files, symlinks and selected-file identity/size. It snapshots bytes for
upload and closes local files before returning. Multiple uploads cannot reuse one
effective Idempotency-Key. The Files purpose is `user_data`. Parent IDs and targets
are checked before opening sources, credentials or HTTP. A preparation error retains
the original safe error, `prepared`, and `upload_summary` with confirmed File IDs,
unknown outcomes and local cleanup status. A staging error preserves its uploaded
File ID. No helper performs remote rollback; use Files delete explicitly when safe.
Do not infer remote success from an unknown outcome.
An unreadable successful upload response or a server-side 5xx can leave the File ID
unknown; its destination remains in `unknown_outcomes` alongside the original error.
An explicit 4xx rejection is reported as failure rather than an unknown upload.
Erlang maps have no insertion-order contract: preparation uploads in sorted
destination order. Each file is snapshotted just before its upload, rather than
retaining the reference implementation's open file objects across the workflow.
Request overrides follow the underlying Files method's buffered-body rules;
these file preparation/upload workflows reject the `response_mode` option.

```erlang
{ok, Prepared} = openai_beta_agents_environments_files:prepare(
    Client, #{<<"/workspace/input.txt">> => <<"input.txt">>}
).
```

Session create accepts `text_format => #{name := Binary, schema := Map, parse := Fun}`
as the Erlang mapping for reference output types. It writes the nested `format` key
inside `text` inside `agent`
with a JSON schema and rejects an existing non-null format. It does not parse a
nonstream Session into a turn result. On an existing session, stream's text_format
only parses final output; it does not change remote configuration. Validators
return JSON-native values, including false/0/empty/null, with valid UTF-8 keys and
strings. Derived values occupy the result's `parsed` sidecar, separate from the
original turn/messages and their extras. Validation errors are safe and not cached;
a later success is cached without revalidation.

```erlang
{ok, Stream} = openai_beta_agents_sessions:stream(
    Client, <<"session_example">>, #{input => <<"Summarize the supplied document.">>}
),
try
    {ok, Result} = openai_agent_stream:get_final_result(Stream),
    Text = maps:get(output_text, Result),
    {Text, openai_stream:metadata(Stream)}
after
    ok = openai_stream:close(Stream)
end.
```

Only completed, non-commentary messages of the root turn are collected, ordered
by output index. Initial idle and subagent terminal events do not end the turn.
Failure, cancellation, unhandled required actions and premature EOF retain available
partial data in safe errors. Premature EOF gives `incomplete` for creation streams
and `observation_failed` for the existing-session helper; an observation failure
does not establish backend failure.
Local close does not cancel the backend turn. No hidden HTTP deadline is added.
Timeout overrides remain per HTTP request, rather than adding a turn-wide deadline.

Optional `tool_handlers` maps binary names to `fun(ArgumentsMap)`. Callbacks run
sequentially in the consumer process after yielding the call event and resuming
iteration. Closing before resumption does not execute the pending callback.
Unknown tools remain caller-owned. Outputs may be binary, JSON-native map, finite
content list or null. Maps become compact JSON strings using the Erlang serializer;
Unicode escaping, key order and float spelling need not be byte-identical to
Python json.dumps. No Python object framework or tool introspection is provided.
Callback argument/execution/output errors submit only `Tool handler failed.`.
Callbacks are application code in the consuming process; closing the Client
does not forcibly interrupt a running callback. The helper checks the cursor
again before submitting its result, and closed Clients reject new HTTP work.
The high-level stream's explicit `on_tool_error` observer may inspect the original
local failure; observer failures do not replace the result. HTTP errors propagate.

Tool-result registration has at most four POST attempts, with 100/300/600 ms delays
only for the exact matching `Unknown pending tool call: ID` HTTP400 race. One result
idempotency key is retained across those attempts and transport retries, distinct
from input and other calls. These are tool-result attempts, not HTTP max_retries;
max_retries=0 does not disable this pinned bounded rule. No other HTTP400 is retried.
Dispatcher subrequests inherit headers/timeouts and explicit Erlang transport
overrides; input extra_body/extra_query and raw-marker/idempotency headers are not
copied into tool results. No automatic backend cancellation is added.
Internal existing-session and tool-result requests also suppress an inherited
Client raw-marker header, so their acknowledgement parsing cannot change into a
raw wrapper. Outer session creation still honors its requested raw/Body mode.
Artifact helpers likewise force ordinary Page parsing for lookup; content retains
the caller's raw/Body selection, while download always owns and releases a Body.

Unlike the reference object's finalizer, `openai_agent_stream:get_final_result/1` releases I/O and request
admission but retains successful cache in the existing cursor until explicit
`openai_stream:close/1` (or owner/application termination). It remains readable after
Client close. The immutable returned map remains usable after Stream close.
Body-backed cursors additionally require `openai_body:release/1`; no new process
type or registry is introduced. Cleanup failures are errors, not confirmed success.
Artifact download reports release failure with the original result retained; the
older general Body helper exception contract is unchanged.

## Provider client copies

`openai_azure:copy/2`, `openai_bedrock:copy/2` and their `with_options/2` aliases
preserve the existing Client context. General `openai:copy/2` dispatches these
provider-specific overrides too. Construction/copy creates no remote object and
makes no HTTP request; profile region discovery can read local configuration.
Requests through the new view use the ordinary resource API and request retry
budget, not an extra adapter retry loop. Closing any view closes the shared context.
Used auth views follow the existing cache/refresh ownership rules; copy does not
transfer ownership of an application-supplied callback's external resources.

```erlang
{ok, DerivedClient} = openai:copy(AzureClient, #{
    azure_ad_token_provider => fun() -> GetAzureToken() end,
    default_headers => [{<<"x-purpose">>, <<"example">>}]
}),
{ok, Response} = openai_responses:create(DerivedClient, #{
    model => <<"OWNER-DEPLOYMENT">>,
    input => <<"Say exactly OK.">>
}).
```

Prerequisites: an existing Azure Client and a noninteractive `GetAzureToken/0`
application callback bound as `GetAzureToken`. The Response is an immutable value;
close the shared Client context after all its users finish, not after each copy.
This is pinned constructor/copy behavior mapped to immutable Erlang handles,
without mutable Python client properties or a separate async API. Azure rejects
non-null workload identity instead of silently ignoring it. See
[options and construction](API.md#azure-and-legacy-bedrock-clients).

MFA for native AWS AssumeRole is opt-in:
`mfa_token_provider => fun(DeviceARN) -> ApplicationTokenCallback(DeviceARN) end`
is accepted by `openai_providers:bedrock/1` and `openai_bedrock:new/1`. It takes the
binary device ARN and must return a nonempty UTF-8 token binary. Never print that
value. It runs in the existing owned auth job, not the request caller or a terminal.
The callback attempt is consumed before application code/STS; errors and
cancellation do not silently invoke it again on the same view. Cached credentials
can serve later requests; refresh after this attempt cannot reprompt. A new copy
has an independent auth view. Each source exchange still has its existing native
retry policy; those HTTP attempts are distinct from another MFA callback or an API
inference retry. No remote credential rollback/revocation is implied by local close.

## Browser callback toolsets

`openai_browser_tools:new/2` binds a borrowed `driver` map to a Client. It does
not start a browser or perform HTTP. The driver supplies `state/0` as a callback
and each selected action as a one-argument callback taking binary-key JSON data.
`openai_browser_tools:tools/1` returns strict Responses function definitions;
`openai_browser_tools:execute/3` returns `{ok, FunctionCallOutput}` or a safe
error. `openai_browser_tools:close/1` returns `{ok, #{status := closed | draining}}`.
The complete local callback example is described in the
[examples guide](../examples/README.md#browser-callbacks).

The default selection includes implemented non-explicit members. `members`
selects an exact list; `additional_members` extends defaults. These keys are
mutually exclusive. Duplicate, unknown or unimplemented names are rejected.
The following names describe callbacks, not additional HTTP endpoints:

| Members | Purpose |
|---|---|
| `navigate`, `new_tab`, `list_tabs`, `switch_tab`, `close_tab` | Navigation and tab state. |
| `read_page`, `get_page_text`, `find`, `read_page_scoped`, `read_diagnostics` | Projected page reports, scopes and diagnostics. |
| `click`, `type`, `key`, `scroll`, `select_option`, `hover`, `scroll_to`, `wait_for` | Semantic controls and bounded waits. |
| `screenshot`, `zoom`, `hover_at`, `click_at`, `drag_path`, `hold_keys`, `set_checked` | Explicit image, coordinate and control actions. |
| `run_script`, `upload_file`, `download_file` | Explicit opt-in callbacks for application-controlled effects. |

The ten explicit-only members are `click_at`, `download_file`, `drag_path`,
`hold_keys`, `hover_at`, `read_diagnostics`, `read_page_scoped`, `run_script`,
`set_checked` and `upload_file`. Selecting an action requires its callback;
`list_tabs` is derived from `state`. Changing actions require `confirm/1`;
navigation also requires `url_policy/2`. The confirmation context contains
`member`, `arguments`, `state` and `call_id`. Members listed in `confirm_reads`
require approval before any state/read callback, with `phase => before_read`
and `state => null`. Refusal and policy exceptions do not run the action.

All declared argument fields are required; nullable fields use JSON `null`.
Null selection/callback options retain defaults or disable optional callbacks;
unknown option names remain errors even when their value is null.
Extra fields, invalid Unicode, enum/range violations and malformed JSON do not
reach the driver. Wait timeouts are milliseconds, bounded to 1–30000; held-key
duration is 1–3000. A drag path contains 2–100 points; coordinates remain relative
to the full viewport after zoom. Grants are nonempty task-scoped opaque strings,
not paths: the application owns their authorization, transfer and revocation.
File outcomes distinguish completed/refused/unknown/interrupted effects and
not_started/pending/completed cleanup; local close does not undo an effect.

V1 state validates unique tabs, one active tab, observation sequence/history and
UTF-8 title bounds. URLs are reduced to origins and private report fields are
discarded. The driver must bind DOM/control/scope refs to the current tab and
version and refuse stale or cross-scope refs; the SDK does not invent a DOM cache.
The current V1 hostname validator accepts ASCII DNS labels/A-labels and canonical
IP literals; it does not perform the pinned backend's Unicode IDNA conversion.
Supply an ASCII A-label in driver state for internationalized hosts.

`cancelled/0` and `on_diagnostic/1` are local options. Cancellation is checked
around callbacks; arbitrary callback I/O cannot be preempted. Safe failures
retain `attempted_call_ids`, `completed_call_ids`, `unknown_call_ids` and
`partial_browser_state`, without private exception values. Browser, Computer and
Decisions handles cannot substitute for one another. There are no HTTP retries,
polling, automatic driver close or native-backend integration in this helper.

## Foreground Responses runner

`openai_responses_runner:registered_function/3` takes a binary-key Responses
function definition (or an explicit local parsing descriptor), an `Execute/1`
callback and `#{allow_output_override => false, independent => false}` options.
The callback receives a JSON argument map and returns UTF-8 text or allowed
`input_text`/`input_image`/`input_file` blocks. Arbitrary maps are not silently
serialized as tool output.

`openai_responses_runner:new/2` accepts optional borrowed `browser`, `computer`,
`functions` and `early_execution`. It returns `{ok, Runner}` without HTTP.
`openai_responses_runner:run/3` returns a final immutable Response or a partial
error. `openai_responses_runner:iterate/3` returns an owner-bound pull cursor;
`openai_responses_runner:next/1` returns `{ok, Turn, NextCursor}`, `eos` or an
error. Turn contains `response`, `pending`, `final` and an opaque cursor reference.
Advancing executes pending approved callbacks and makes the next Responses call.

```erlang
{ok, Echo} = openai_responses_runner:registered_function(
    #{
        <<"type">> => <<"function">>,
        <<"name">> => <<"echo">>,
        <<"parameters">> => #{<<"type">> => <<"object">>}
    },
    fun(Arguments) ->
        maps:get(<<"text">>, Arguments, <<>>)
    end,
    #{}
),
{ok, Runner} = openai_responses_runner:new(Client, #{functions => [Echo]}),
try
    openai_responses_runner:run(
        Runner,
        #{
            model => <<"gpt-5.4-mini">>,
            store => false,
            input => <<"Say OK.">>
        },
        #{}
    )
after
    {ok, #{status := closed}} = openai_responses_runner:close(Runner)
end.
```

Prerequisite: an open Client; this example makes real API requests. Ordinary
Responses/Chat resource calls still execute no tools. Only explicitly registered
handlers or borrowed Browser/Computer callbacks can run here.

The runner requires parsed Responses internally. It removes the raw-response
header from its requests, including a marker inherited from Client defaults;
ordinary resource API raw modes are unchanged. A successful scalar, null or list
JSON fallback is an `invalid_response` workflow error, and releases cursor
admission so the Runner can be reused or closed. Cancellation callbacks cannot
authorize work after closing Client: lifecycle is checked again after the callback
returns, before the next driver/tool callback.

Run options default to `max_steps => null` (20 new requests, or the checkpoint's
limit), `stream => false`, `eager => false`, `max_concurrent_calls => 2`.
Optional callbacks are `on_event`, `cancelled`, `approve_safety_checks`,
`before_action`, `on_diagnostic`, `approve_mcp` and `before_early_call`.
`request_options` uses existing HTTP override rules. With a ledger or MCP tool,
the runner forces HTTP `max_retries => 0`; otherwise Client/request retries apply.
Before a retry wait and again before resuming, the HTTP driver consults the
cursor owner. An exception from the cancellation predicate stops the run with
`cancelled` and preserves the runner's partial results. Predicate details
are private. The predicate does not interrupt a blocking socket operation.
Logical steps rotate an effective idempotency key; failed functions are never
automatically retried. No hidden callback deadline or WSS fallback is added.

The runner owns foreground explicit history: background, conversation,
previous-response continuation and conflicting `extra_body` fields are rejected.
Complete non-eager turns are preflighted before effects. SSE uses the existing
Responses accumulator. Eager mode requires streaming and explicit selected
`early_execution` functions/computer permission; `before_early_call` returns
`execute | defer`. A server-tool declaration defers early effects. An early
effect may precede a later malformed streamed item, so errors retain receipts.

`openai_responses_runner:supply_outputs/2` replaces the entire supplied set for
the current Turn, only for registered functions allowing overrides.
`openai_responses_runner:append_user_text/2` appends nonblank UTF-8 text at the
next boundary. Stale generations, foreign owners and duplicate/unknown output IDs
are rejected before state changes. `openai_responses_runner:cancel/1` signals
owned work; `openai_responses_runner:close_cursor/1` releases idle iteration.
`openai_responses_runner:close/1` denies new work and drains active iteration;
it never closes borrowed toolsets/drivers. Final Responses remain usable after close.

An optional `ledger` is `#{run_id := Binary, save := Save, resume_from => Checkpoint}`.
`Save/1` must durably acknowledge with `ok`; the SDK writes no file. Checkpoints
contain full history, revision, consumed requests and attempted/returned IDs.
MCP credentials are removed and server URLs fingerprinted. Only a validated
boundary checkpoint with a fresh user observation can resume. Pending/unknown
effects and final checkpoints require application reconciliation, never replay.
Save failure stops work and preserves partial receipts.
The consumed-request count is reserved and acknowledged before each HTTP call,
including a failed call. Pending checkpoints retain model items and returned tool
outputs separately from settled history; final checkpoints keep the final Response
separately. Cancellation targets the cursor's admitted requests and workers, rather
than unrelated Body/Stream handles owned by the same Erlang process.
Errors preserve the underlying safe API/helper error in `original_result` and known
tool receipts in `returned_outputs`, alongside attempted/completed/unknown IDs.

`context_budget` requires `max_input_bytes` and `max_input_images`; optional
`keep_recent_screenshots` defaults to 1. Its `compact/1` callback receives a
detached history/eligible-ID snapshot and returns `#{drop_call_ids := IDs,
summary => Text}`. Only eligible completed local call/output pairs may be removed;
recent screenshots, latest Browser/Computer calls and safety evidence are protected.
The projected next input must fit both limits. Full history/ledger is retained;
automatic server truncation/context management is rejected.

## Application audio capture and playback

Application audio callbacks perform no implicit SDK HTTP requests, retries,
discovery or remote cleanup. Capture returns a WAV tuple usable by the existing
transcription upload API; playback accepts bytes, buffered Response or a borrowed
Body returned by the existing speech API with `response_format => <<"pcm">>`.
Native microphone/playback integration is not supplied. See
[audio driver API](API.md#audio-application-drivers) and its
[resource contract](CONTRACTS.md#application-audio-drivers).

```erlang
PCM = #{
    data => <<-32768:16/little-signed, 32767:16/little-signed>>,
    dtype => int16,
    channels => 1,
    sample_rate => 24000
},
{ok, {<<"audio.wav">>, WavBytes, <<"audio/wav">>}} = openai_audio_input:to_wav(PCM),
byte_size(WavBytes).
```

`openai_audio_input:record/2` and `openai_audio_player:play/2,3` use an explicit borrowed application driver;
`openai_audio_input:close/1` and `openai_audio_player:close/1` do not close that driver. Errors retain safe frame-count partial results,
without session tokens or callback data. A cleanup failure is unconfirmed and
prevents handle reuse. Pull playback does not fetch another item while a write
is unacknowledged. It does not execute native programs or open devices itself.

The [synthetic callback example](../examples/README.md#application-audio-callbacks)
performs local capture/conversion/playback without a device or HTTP request.

For an already created Player and Client, the explicit speech→play path is:

```erlang
{ok, ResponseBody} = openai_audio_speech:create(
    Client,
    #{
        model => <<"gpt-4o-mini-tts">>,
        input => <<"Hello.">>,
        voice => <<"coral">>,
        response_format => <<"pcm">>
    },
    #{response_mode => {body, binary}}
),
try
    ok = openai_audio_player:play(Player, ResponseBody, #{timeout_ms => 5000})
after
    ok = openai_body:release(ResponseBody)
end.
```

Prerequisites: a Client, a Player with application callbacks and authorization
for the explicit speech request. WAV/MP3 response bytes are not PCM samples;
request PCM or decode the file format outside this helper. No native device
backend is bundled. The [local HTTP audio example](../examples/README.md#local-audio-http-roundtrip)
executes capture→transcription and speech normal/raw/Body→play with fake credentials.
