# Client examples

## Organization administration

[admin_organization.erl](admin_organization.erl) uses fake credentials and controlled
local Cowboy: own Group create/rename/readback/delete/404, next-cursor Pages,
preexisting read-only composite binding and a usage Body parsed after Client.close
and finally released. It reads no admin key and makes no real grants/org changes.

```sh
./rebar3 as test compile
mkdir -p _checkout/tmp/admin-example
erlc -Werror -o _checkout/tmp/admin-example examples/admin_organization.erl
erl -noshell -pa _build/test/lib/*/ebin _build/test/lib/openai/test \
  _checkout/tmp/admin-example -eval 'ok=admin_organization:run_local(),halt().'
```

## Platform resources

[platform_resources.erl](platform_resources.erl) uses public Conversation/Page,
repeated raw parse and Container binary Body APIs against local trusted Cowboy.
It creates no remote objects. Run it with fake credentials:

```sh
./rebar3 as test compile
mkdir -p _checkout/tmp/platform-example
erlc -Werror -o _checkout/tmp/platform-example examples/platform_resources.erl
erl -noshell -pa _build/test/lib/*/ebin _build/test/lib/openai/test \
  _checkout/tmp/platform-example -eval '
{ok,_}=application:ensure_all_started(cowboy),
S=fun(B)->#{response=>#{status=>200,headers=>#{<<"content-type">>=><<"application/json">>,<<"x-request-id">>=><<"req_example">>},body=>B}} end,
F=openai_https_fixture:start(#{routes=>#{
 <<"/v1/conversations/conv-local">>=>[S(<<"{\"id\":\"conv-local\",\"metadata\":{}}">>)],
 <<"/v1/conversations/conv-local/items">>=>[S(<<"{\"data\":[],\"has_more\":false}">>)],
 <<"/v1/containers/cntr-local/files/file-local/content">>=>[S(<<"downloaded bytes">>)]}}),
CA="_checkout/tmp/platform-example/ca.pem",
ok=file:write_file(CA,public_key:pem_encode([{list_to_existing_atom("Certificate"),B,not_encrypted}||B<-maps:get(cacerts,F)])),
try ok=platform_resources:run(<<(maps:get(url,F))/binary,"v1">>,CA),ok=openai_https_fixture:assert_complete(F)
after ok=openai_https_fixture:stop(F) end,halt().'
```

## Vector stores

[vector_stores.erl](vector_stores.erl) demonstrates a Page, repeated raw parse,
metadata and a search Body retained after Client.close and released in `after`.
Upload helpers validate parent IDs before opening the source and preserve the
calling process's application messages/monitors. Keep acknowledged File IDs from
upload_summary for manual cleanup after a post-upload error; no rollback is implied.
Run against local Cowboy with fake credentials; it does not create remote objects:

```sh
./rebar3 as test compile
mkdir -p _checkout/tmp/vector-example
erlc -Werror -o _checkout/tmp/vector-example examples/vector_stores.erl
erl -noshell -pa _build/test/lib/*/ebin _build/test/lib/openai/test \
  _checkout/tmp/vector-example -eval '
{ok,_}=application:ensure_all_started(cowboy),
S=fun(B)->#{response=>#{status=>200,headers=>#{<<"content-type">>=><<"application/json">>},body=>B}} end,
F=openai_https_fixture:start(#{routes=>#{
 <<"/v1/vector_stores">>=>[S(<<"{\"data\":[],\"has_more\":false}">>)],
 <<"/v1/vector_stores/vs-fixture">>=>[S(<<"{\"id\":\"vs-fixture\"}">>)],
 <<"/v1/vector_stores/vs-fixture/search">>=>[S(<<"{\"data\":[{\"file_id\":\"file-fixture\",\"score\":1.0,\"content\":[{\"type\":\"text\",\"text\":\"violet-17\"}]}]}">>)]}}),
CA="_checkout/tmp/vector-example/ca.pem",
ok=file:write_file(CA,public_key:pem_encode([{list_to_existing_atom("Certificate"),B,not_encrypted}||B<-maps:get(cacerts,F)])),
try ok=vector_stores:run(<<(maps:get(url,F))/binary,"v1">>,CA),ok=openai_https_fixture:assert_complete(F)
after ok=openai_https_fixture:stop(F) end,halt().'
```

## Media resources

[audio_media.erl](audio_media.erl), [images_stream.erl](images_stream.erl),
[uploads_chunked.erl](uploads_chunked.erl) and [videos.erl](videos.erl) use only
public resources, a fake key and a local trusted Cowboy fixture. The video
example exercises the retired service's pinned contract locally; it is not live
availability evidence. Audio records and voice consent are not fabricated for
real service use. Raw binary parse is repeatable; SSE raw parse shares one cursor;
Body is always released, streams closed, and Client closed after operations.

Run all four locally (no real API requests):

```sh
./rebar3 as test compile
mkdir -p _checkout/tmp/media-examples
erlc -Werror -o _checkout/tmp/media-examples examples/audio_media.erl examples/images_stream.erl examples/uploads_chunked.erl examples/videos.erl
erl -noshell -pa _build/test/lib/*/ebin _build/test/lib/openai/test \
  _checkout/tmp/media-examples -eval '
{ok,_}=application:ensure_all_started(cowboy),
Read=fun(N)->{ok,B}=file:read_file(filename:join("test/openai_media_SUITE_data",N)),B end,
JSON=fun(V)->iolist_to_binary(json:encode(V)) end,
Step=fun(Method,B,Type)->#{expect=>#{method=>Method},response=>#{status=>200,headers=>#{<<"content-type">>=>Type},body=>B}} end,
J=fun(Method,V)->Step(Method,JSON(V),<<"application/json">>) end,
Events=json:decode(Read("07-image-sse.json")),
SSE=iolist_to_binary([[<<"data: ">>,JSON(E),<<"\n\n">>]||E<-Events]),
F=openai_https_fixture:start(#{routes=>#{
  <<"/v1/audio/speech">>=>[Step(<<"POST">>,Read("speech.wav"),<<"audio/wav">>)],
  <<"/v1/audio/transcriptions">>=>[Step(<<"POST">>,Read("03-transcription.json"),<<"application/json">>)],
  <<"/v1/images/generations">>=>[Step(<<"POST">>,SSE,<<"text/event-stream">>)],
  <<"/v1/uploads">>=>[J(<<"POST">>,#{id=><<"upload_local">>})],
  <<"/v1/uploads/upload_local/parts">>=>[J(<<"POST">>,#{id=><<"part_local">>})],
  <<"/v1/uploads/upload_local/complete">>=>[J(<<"POST">>,#{id=><<"upload_local">>,file=>#{id=><<"file_local">>}})],
  <<"/v1/files/file_local">>=>[J(<<"DELETE">>,#{id=><<"file_local">>,deleted=>true})],
  <<"/v1/videos">>=>[J(<<"POST">>,#{id=><<"video_local">>})],
  <<"/v1/videos/video_local">>=>[J(<<"GET">>,#{id=><<"video_local">>,status=><<"completed">>}),J(<<"DELETE">>,#{id=><<"video_local">>,deleted=>true})],
  <<"/v1/videos/video_local/content">>=>[Step(<<"GET">>,<<"thumbnail">>,<<"image/jpeg">>)]}}),
CA="_checkout/tmp/media-examples/fixture-ca.pem",
try
  ok=file:write_file(CA,public_key:pem_encode([{list_to_atom("Certificate"),D,not_encrypted}||D<-maps:get(cacerts,F)])),
  Base= <<(maps:get(url,F))/binary,"v1">>,
  ok=audio_media:run(Base,CA),ok=images_stream:run(Base,CA),
  ok=uploads_chunked:run(Base,CA),ok=videos:run(Base,CA),
  ok=openai_https_fixture:assert_complete(F)
after ok=openai_https_fixture:stop(F),file:delete(CA) end,
halt().'
```

See [API](../docs/API.md#media-resources) and
[contract/mapping](../docs/CONTRACTS.md#media-resource-contracts). The convenience
chunked helper is covered by public CT; it has no automatic remote cancel on
failure. The low-level example retains IDs for explicit cleanup attempts.

## Buffered structured parsing

[structured_parse.erl](structured_parse.erl) shows normal Chat, beta lazy Body
and Responses parsed-raw with explicit schema/application validation, separate
derived values and repeated cached parse. New parsed-raw returns Body: release
it in try/after. It never executes tools. Run this local fake-key example:

```sh
./rebar3 as test compile
mkdir -p _checkout/tmp/client-examples
erlc -Werror -o _checkout/tmp/client-examples examples/structured_parse.erl
erl -noshell -pa _build/test/lib/*/ebin _build/test/lib/openai/test \
  _checkout/tmp/client-examples -eval '
{ok,_}=application:ensure_all_started(cowboy),
Read=fun(N)->{ok,B}=file:read_file(filename:join("test/openai_parsing_SUITE_data",N)),B end,
Step=fun(B)->#{response=>#{status=>200,headers=>#{<<"content-type">>=><<"application/json">>},body=>B}} end,
F=openai_https_fixture:start(#{routes=>#{
  <<"/v1/chat/completions">>=>[Step(Read("chat-text.json")),Step(Read("chat-text.json"))],
  <<"/v1/responses">>=>[Step(Read("responses-tool.json"))]}}),
CA= <<"_checkout/tmp/structured-example-ca.pem">>,
try
  ok=file:write_file(CA,public_key:pem_encode([{list_to_atom("Certificate"),D,not_encrypted}||D<-maps:get(cacerts,F)])),
  ok=structured_parse:run(<<(maps:get(url,F))/binary,"v1">>,CA),
  ok=openai_https_fixture:assert_complete(F)
after ok=openai_https_fixture:stop(F),file:delete(CA) end,
halt().'
```

See [API](../docs/API.md#buffered-structured-parsing) and
[cache/validation contracts](../docs/CONTRACTS.md#buffered-structured-parsing).

## Basic resources

[basic_resources.erl](basic_resources.erl) runs read-only Models, a tiny embedding,
harmless moderation and an owned Files lifecycle using public resource methods.
It shows explicit native map serialization, repeatable raw parse and a Body file
download. The recipe below uses a fake key and controlled Cowboy only; it is not
a cloud smoke and never deletes a model or submits a batch.

```sh
./rebar3 as test compile
mkdir -p _checkout/tmp/client-examples
erlc -Werror -o _checkout/tmp/client-examples examples/basic_resources.erl
OPENAI_CUSTOM_HEADERS='' ERL_CRASH_DUMP_SECONDS=0 erl -noshell -pa _build/test/lib/*/ebin \
  -pa _build/test/lib/openai/test _checkout/tmp/client-examples -eval '
{ok,_} = application:ensure_all_started(cowboy),
Read = fun(Name) -> {ok,B}=file:read_file(filename:join("test/openai_basic_resources_SUITE_data",Name)),B end,
Step = fun(Status,Body) -> #{response=>#{status=>Status,
    headers=>#{<<"content-type">>=><<"application/json">>,<<"x-request-id">>=><<"req_example">>},body=>iolist_to_binary(Body)}} end,
FileID = <<"file_fixture">>,
Input = <<"{\"custom_id\":\"sdk-smoke\",\"method\":\"POST\",\"url\":\"/v1/embeddings\",\"body\":{\"model\":\"text-embedding-3-small\",\"input\":\"SDK smoke\"}}\n">>,
F = openai_https_fixture:start(#{routes=>#{
    <<"/v1/models">>=>[Step(200,Read("models.json"))],
    <<"/v1/models/text-embedding-3-small">>=>[Step(200,Read("model.json"))],
    <<"/v1/embeddings">>=>[Step(200,Read("embedding.json"))],
    <<"/v1/moderations">>=>[Step(200,Read("moderation.json"))],
    <<"/v1/files">>=>[Step(200,Read("file.json"))],
    <<"/v1/files/",FileID/binary>>=>[Step(200,Read("file.json")),
        Step(200,json:encode(#{id=>FileID,object=><<"file">>,deleted=>true})),Step(404,<<"{\"error\":{\"message\":\"missing\"}}">>)],
    <<"/v1/files/",FileID/binary,"/content">>=>[Step(200,Input)]}}),
CA = <<"_checkout/tmp/basic-example-ca.pem">>,Path = <<"_checkout/tmp/basic-example.jsonl">>,
try
    ok=file:write_file(CA,public_key:pem_encode([{list_to_atom("Certificate"),D,not_encrypted}||D<-maps:get(cacerts,F)])),
    ok=file:write_file(Path,Input),
    ok=basic_resources:run(<<(maps:get(url,F))/binary,"v1">>,CA,Path),
    ok=openai_https_fixture:assert_complete(F)
after ok=openai_https_fixture:stop(F),file:delete(CA),file:delete(Path),file:delete("_checkout/tmp/basic-download.bin") end,
halt().'
```

## Multipart upload

[multipart_upload.erl](multipart_upload.erl) sends an SDK-owned file through
`openai:post/3`, parses the raw JSON twice, then confirms DELETE and GET404.
It also provides `producer/1`, an explicit callback/reset/close alternative.
The example uses a fake key and the local fixture through the generic Client;
it does not assume that an upload purpose permits content downloads.

Run from the repository root on OTP27+:

```sh
./rebar3 as test compile
mkdir -p _checkout/tmp/client-examples
erlc -Werror -o _checkout/tmp/client-examples examples/multipart_upload.erl
OPENAI_CUSTOM_HEADERS='' erl -noshell -pa _build/test/lib/*/ebin \
  -pa _build/test/lib/openai/test _checkout/tmp/client-examples -eval '
{ok,_} = application:ensure_all_started(cowboy),
Step = fun(Status,Body) -> #{response => #{status => Status,
    headers => #{<<"content-type">> => <<"application/json">>,
        <<"x-request-id">> => <<"req_example">>},body => Body}} end,
F = openai_https_fixture:start(#{routes => #{
    <<"/v1/files">> => [Step(200,<<"{\"id\":\"file_fixture\",\"bytes\":20}">>)],
    <<"/v1/files/file_fixture">> => [Step(200,<<"{\"id\":\"file_fixture\",\"deleted\":true}">>),
        Step(404,<<"{\"error\":{\"message\":\"missing\"}}">>)]}}),
CA = <<"_checkout/tmp/multipart-example-ca.pem">>,
Input = <<"_checkout/tmp/multipart-example.txt">>,
try
    ok = file:write_file(CA,public_key:pem_encode([
        {list_to_atom("Certificate"),D,not_encrypted} || D <- maps:get(cacerts,F)])),
    ok = file:write_file(Input,<<"SDK multipart smoke\n">>),
    ok = multipart_upload:run(<<(maps:get(url,F))/binary,"v1">>,CA,Input),
    ok = openai_https_fixture:assert_complete(F)
after
    ok = openai_https_fixture:stop(F),
    file:delete(CA), file:delete(Input)
end,
halt().'
```

## Pagination

[pagination.erl](pagination.erl) uses public Chat list/next Page calls, an early
item fold and repeated raw parse without HTTP replay. This local example uses
two synthetic pages and a fake key; it does not create or modify stored objects.
Its metadata and items remain ordinary immutable values. No tool/framework is required.

Run from the repository root on OTP 27+:

```sh
./rebar3 as test compile
mkdir -p _checkout/tmp/client-examples
erlc -Werror -o _checkout/tmp/client-examples examples/pagination.erl test/openai_https_fixture.erl
OPENAI_CUSTOM_HEADERS='' erl -noshell -pa _build/test/lib/*/ebin \
  -pa _checkout/tmp/client-examples -eval '
{ok, _} = application:ensure_all_started(cowboy),
Step = fun(ID, More) -> #{response => #{status => 200,
    headers => #{<<"content-type">> => <<"application/json">>},
    body => iolist_to_binary(json:encode(#{<<"object">> => <<"list">>,
        <<"data">> => [#{<<"id">> => ID}], <<"has_more">> => More}))}} end,
F = openai_https_fixture:start(#{routes => #{
    <<"/v1/chat/completions">> => [Step(<<"first">>, true), Step(<<"last">>, false)]}}),
CA = <<"_checkout/tmp/page-example-ca.pem">>,
try
    ok = file:write_file(CA, public_key:pem_encode([
        {list_to_existing_atom("Certificate"), DER, not_encrypted} || DER <- maps:get(cacerts, F)])),
    ok = pagination:run(<<(maps:get(url, F))/binary, "v1">>, CA),
    ok = openai_https_fixture:assert_complete(F)
after
    ok = openai_https_fixture:stop(F),
    _ = application:stop(openai),
    ok = file:delete(CA)
end,
halt().'
```

See [Page API](../docs/API.md#pagination-and-list-resources) and
[pagination rules](../docs/CONTRACTS.md#pagination).

## Lazy HTTP body

`http_body:run/3` shows cached read/parse, line iteration, decoded file writing,
Page values after release and an early byte fold. Only public API, fake key,
local synthetic JSON; no OpenAI calls. Run from the repository root:

```sh
./rebar3 as test compile
mkdir -p _checkout/tmp/client-examples
erlc -Werror -o _checkout/tmp/client-examples examples/http_body.erl test/openai_https_fixture.erl
OPENAI_CUSTOM_HEADERS='' erl -noshell -pa _build/test/lib/*/ebin \
  -pa _checkout/tmp/client-examples -eval '
{ok, _} = application:ensure_all_started(cowboy),
Step = fun(Bytes) -> #{response => #{status => 200,
    headers => #{<<"content-type">> => <<"application/json">>}, body => Bytes}} end,
F = openai_https_fixture:start(#{routes => #{
    <<"/v1/models">> => [Step(<<"{\"data\":[]}">>), Step(<<"{\"data\":[]}">>)],
    <<"/v1/chat/completions">> => [Step(<<"{\"data\":[],\"has_more\":false}">>)]}}),
CA = "_checkout/tmp/client-examples/body-ca.pem",
ok = file:write_file(CA, public_key:pem_encode(
    [{list_to_existing_atom("Certificate"), D, not_encrypted} || D <- maps:get(cacerts,F)])),
try
    ok = http_body:run(<<(maps:get(url,F))/binary,"v1">>, list_to_binary(CA),
        "_checkout/tmp/client-examples/body-output.json"),
    ok = openai_https_fixture:assert_complete(F)
after
    ok = openai_https_fixture:stop(F),
    _ = application:stop(openai),
    ok = file:delete(CA)
end,
halt().'
```

See [Body API](../docs/API.md#lazy-http-bodies) and
[ownership/cache rules](../docs/CONTRACTS.md#lazy-http-body-lifecycle).

## Chat Completions

`chat_completions:run/2` demonstrates public create/retrieve/update/delete against
a controlled local stored object. This fixture is not evidence that a real
account stores Chat Completions. `chat_completions_stream:run/2` demonstrates
raw cursor identity, typed response_format and strict function arguments;
callbacks validate values but no function is executed. The SSE fixtures are
sanitized captures. Both examples use fake keys and close clients/cursors.
The streaming example prints content deltas, partial/final parsed content,
tool arguments with their parsed values, and the final completion map. It maps
the pinned `examples/parsing_stream.py` and `examples/parsing_tools_stream.py`
flow to explicit Erlang schemas and application validators.

Run from the repository root on OTP 27+; no external requests or paid generation:

```sh
./rebar3 as test compile
mkdir -p _checkout/tmp/client-examples
erlc -Werror -o _checkout/tmp/client-examples examples/chat_completions.erl examples/chat_completions_stream.erl
erlc -Werror -o _checkout/tmp/client-examples test/openai_https_fixture.erl
erl -noshell -pa _build/test/lib/*/ebin -pa _build/test/lib/openai/test \
  -pa _checkout/tmp/client-examples -eval '
{ok, _} = application:ensure_all_started(cowboy),
Read = fun(Name) ->
    {ok, Bytes} = file:read_file(filename:join("test/openai_chat_SUITE_data", Name)),
    Bytes
end,
Buffered = Read("buffered.json"),
ID = maps:get(<<"id">>, json:decode(Buffered)),
JSON = fun(Body) -> #{response => #{status => 200, body => iolist_to_binary(Body),
    headers => #{<<"content-type">> => <<"application/json">>}}} end,
SSE = fun(Body) -> #{response => #{status => 200, body => Body,
    headers => #{<<"content-type">> => <<"text/event-stream">>}}} end,
Deleted = json:encode(#{<<"id">> => ID, <<"object">> => <<"chat.completion.deleted">>, <<"deleted">> => true}),
F = openai_https_fixture:start(#{routes => #{
    <<"/v1/chat/completions">> => [JSON(Buffered), SSE(Read("text.sse")),
        SSE(Read("structured.sse")), SSE(Read("function.sse"))],
    <<"/v1/chat/completions/", ID/binary>> => [JSON(Buffered), JSON(Buffered), JSON(Deleted)]}}),
CA = <<"_checkout/tmp/chat-example-ca.pem">>,
try
    ok = file:write_file(CA, public_key:pem_encode([
        {list_to_existing_atom("Certificate"), DER, not_encrypted} || DER <- maps:get(cacerts, F)])),
    URL = <<(maps:get(url, F))/binary, "v1">>,
    ok = chat_completions:run(URL, CA),
    ok = chat_completions_stream:run(URL, CA),
    ok = openai_https_fixture:assert_complete(F)
after
    ok = openai_https_fixture:stop(F),
    _ = application:stop(openai),
    ok = file:delete(CA)
end,
halt().'
```

See [Chat API](../docs/API.md#chat-completions) for signatures and result handling,
and [CONTRACTS](../docs/CONTRACTS.md#chat-completions-and-streaming-helpers) for
partial JSON, validation and EOF distinctions.

## Responses SSE

`responses_stream:run/2` makes four local public API requests: ordinary helper,
raw stream with repeated parse of the same cursor, typed text_format with an
application validator, and high-level retrieve with starting_after=5. The
fixture supplies a pre-existing stored response and a keepalive preamble; no
stored cloud resource is created. See [API examples](../docs/API.md#raw-streaming).
This command uses a fake key, with no external requests or paid generations:

```sh
./rebar3 as test compile
mkdir -p _checkout/tmp/client-examples
erlc -Werror -o _checkout/tmp/client-examples examples/responses_stream.erl
erl -noshell -pa _build/test/lib/*/ebin -pa _build/test/lib/openai/test \
  -pa _checkout/tmp/client-examples -eval '
{ok, _} = application:ensure_all_started(cowboy),
{ok, Bytes} = file:read_file("test/openai_sse_SUITE_data/text.sse"),
{ok, Typed} = file:read_file("test/openai_sse_SUITE_data/structured.sse"),
{ok, Keepalive} = file:read_file("test/openai_sse_SUITE_data/keepalive.sse"),
Step = fun(Body) ->
    #{expect => #{method => <<"POST">>},
      response => #{status => 200, body => Body,
        headers => #{<<"content-type">> => <<"text/event-stream">>}}}
end,
F = openai_https_fixture:start(#{routes => #{
    <<"/v1/responses">> => [Step(Bytes), Step(Bytes), Step(Typed)],
    <<"/v1/responses/fixture-response">> => [
        #{expect => #{method => <<"GET">>, query => <<"stream=true">>},
          response => #{status => 200, body => <<Keepalive/binary, Bytes/binary>>,
            headers => #{<<"content-type">> => <<"text/event-stream">>}}}]}}),
CA = <<"_checkout/tmp/sse-example-ca.pem">>,
try
    ok = file:write_file(CA, public_key:pem_encode([
        {list_to_existing_atom("Certificate"), DER, not_encrypted} || DER <- maps:get(cacerts, F)])),
    ok = responses_stream:run(<<(maps:get(url, F))/binary, "v1">>, CA),
    ok = openai_https_fixture:assert_complete(F)
after
    ok = openai_https_fixture:stop(F),
    _ = application:stop(openai),
    ok = file:delete(CA)
end,
halt().'
```

Run from the repository root with Erlang/OTP 27+ and rebar3. These examples use
fake keys and only public Client functions. Lifecycle examples make no network
requests; the public request and Responses examples below contact only a local Cowboy fixture.
No environment key is required. Each example closes its Client in `try/after`.

## Local webhook verification

This example signs synthetic bytes and verifies them through the public API,
including an override, tampering and verification after Client close. It makes
no network request and is not evidence of an authentic OpenAI webhook delivery.
In an HTTP receiver, pass the original body bytes and received signature headers.
No JSON parse/re-encode is needed. See [API](../docs/API.md#webhooks).

```sh
./rebar3 compile
mkdir -p _checkout/tmp/client-examples
erlc -Werror -o _checkout/tmp/client-examples examples/webhook_signature.erl
erl -noshell -pa _build/default/lib/*/ebin -pa _checkout/tmp/client-examples -s webhook_signature run -s init stop
```

## Local raw Realtime WSS

This uses the existing Cowboy HTTPS/WSS fixture, a fake model/key and its local
CA. It performs raw text/binary echo, including after HTTP Client close, then
closes the Connection. It does not contact OpenAI, parse typed events or generate
content. [Public API](../docs/API.md#realtime-raw-wss),
[example](realtime_raw.erl).

```sh
./rebar3 as test compile
mkdir -p _checkout/tmp/client-examples
erlc -Werror -o _checkout/tmp/client-examples examples/realtime_raw.erl
erl -noshell -pa _build/test/lib/*/ebin -pa _build/test/lib/openai/test \
  -pa _checkout/tmp/client-examples -eval '
{ok, _} = application:ensure_all_started(cowboy),
Fixture = openai_https_fixture:start(),
CAFile = <<"_checkout/tmp/realtime-example-ca.pem">>,
try
    PEM = public_key:pem_encode([
        {list_to_existing_atom("Certificate"), DER, not_encrypted}
        || DER <- maps:get(cacerts, Fixture)
    ]),
    ok = file:write_file(CAFile, PEM),
    ok = realtime_raw:run(<<(maps:get(url, Fixture))/binary, "v1">>, CAFile)
after
    ok = openai_https_fixture:stop(Fixture),
    _ = application:stop(openai),
    ok = file:delete(CAFile)
end,
halt().'
```

## Local provider and subject authentication

[providers.erl](providers.erl) uses supplied Vertex/Bedrock bearer and Bedrock
SigV4 credentials. [workload_identity.erl](workload_identity.erl) demonstrates
deferred subject evaluation, explicit shared Auth, cached use, invalidation and
independent Auth/Client close. All credentials, IDs, token responses and API data
below are synthetic. This runs six local GETs and two local token-exchange POSTs;
it does not invoke cloud discovery or contact OpenAI. X.509/native discovery
coverage is not demonstrated by these examples.

```sh
./rebar3 as test compile
mkdir -p _checkout/tmp/client-examples
erlc -Werror -o _checkout/tmp/client-examples examples/providers.erl examples/workload_identity.erl
OPENAI_CUSTOM_HEADERS='' erl -noshell -pa _build/test/lib/*/ebin \
  -pa _checkout/tmp/client-examples -pa _build/test/lib/openai/test -eval '
{ok, _} = application:ensure_all_started(openai),
{ok, _} = application:ensure_all_started(cowboy),
Step = #{response => #{status => 200,
    headers => #{<<"content-type">> => <<"application/json">>}, body => <<"{\"data\":[]}">>}},
Token = #{response => #{status => 200,
    headers => #{<<"content-type">> => <<"application/json">>},
    body => <<"{\"access_token\":\"fake-openai-token\",\"expires_in\":3600}">>}},
Fixture = openai_https_fixture:start(#{routes => #{
    <<"/v1/models">> => lists:duplicate(6, Step),
    <<"/oauth/token">> => lists:duplicate(2, Token)}}),
CAFile = <<"_checkout/tmp/client-examples/auth-example-ca.pem">>,
try
    PEM = public_key:pem_encode([
        {list_to_existing_atom("Certificate"), DER, not_encrypted}
        || DER <- maps:get(cacerts, Fixture)]),
    ok = file:write_file(CAFile, PEM),
    Base = <<(maps:get(url, Fixture))/binary, "v1">>,
    Exchange = <<(maps:get(url, Fixture))/binary, "oauth/token">>,
    ok = providers:run(Base, CAFile),
    ok = workload_identity:run(Base, Exchange, CAFile),
    ok = openai_https_fixture:assert_complete(Fixture)
after
    ok = openai_https_fixture:stop(Fixture),
    _ = application:stop(openai),
    ok = file:delete(CAFile)
end,
halt().'
```

## Local protected X.509 and Google file flow

This command uses the same Cowboy fixture and controlled CONNECT relay. Eight
HTTP requests stay on loopback: X.509 exchange/API, Google service-account
exchange/API, a shared Google Auth exchange with two independent HTTP clients
and a signed GET from a controlled fake AWS profile.
Certificates and the RSA key are newly generated fake material.
The relay preserves the fixed X.509 auth authority/SNI while routing its TCP
connection locally; peer/hostname and client-certificate verification stay on.
The metadata helper example constructs descriptors only and sends no metadata
request. These are local examples, not authentic cloud evidence.

```sh
./rebar3 as test compile
mkdir -p _checkout/tmp/client-examples
erlc -Werror -o _checkout/tmp/client-examples examples/providers.erl examples/workload_identity.erl
OPENAI_CUSTOM_HEADERS='' erl -noshell -pa _build/test/lib/*/ebin \
  -pa _checkout/tmp/client-examples -pa _build/test/lib/openai/test -eval '
{ok, _} = application:ensure_all_started(openai),
{ok, _} = application:ensure_all_started(cowboy),
Dir = filename:join("_checkout/tmp/client-examples", "auth-" ++ integer_to_list(erlang:system_time(microsecond))),
ok = filelib:ensure_dir(filename:join(Dir, "placeholder")),
Step = fun(Body) -> #{response => #{status => 200, body => Body,
    headers => #{<<"content-type">> => <<"application/json">>}}} end,
Token = Step(<<"{\"access_token\":\"fake-access\",\"expires_in\":3600}">>),
X = openai_https_fixture:start(#{client_auth => true,
    dns_names => ["localhost", "mtls.auth.openai.com"], routes => #{
    <<"/oauth/token">> => [Token], <<"/v1/models">> => [Step(<<"{}">>)]}}),
try
    G = openai_https_fixture:start(#{routes => #{
        <<"/google/token">> => [Token, Token],
        <<"/v1/models">> => lists:duplicate(4, Step(<<"{}">>))}}),
    try
        #{port := XP} = uri_string:parse(maps:get(url, X)),
        Proxy = openai_https_fixture:start(#{proxy => #{target => maps:get(url, X),
            authorities => [<<"mtls.auth.openai.com:443">>, <<"localhost:", (integer_to_binary(XP))/binary>>]}}),
        try
            TLS = maps:get(tls, X), {KeyType, KeyDER} = proplists:get_value(key, TLS),
            Cert = filename:join(Dir, "client.pem"), Key = filename:join(Dir, "client-key.pem"),
            ok = file:write_file(Cert, public_key:pem_encode([
                {list_to_existing_atom("Certificate"), proplists:get_value(cert, TLS), not_encrypted}])),
            ok = file:write_file(Key, public_key:pem_encode([{KeyType, KeyDER, not_encrypted}])),
            ok = workload_identity:run_x509(<<(maps:get(url, X))/binary, "v1">>,
                #{cacerts => maps:get(cacerts, X), certfile => list_to_binary(Cert), keyfile => list_to_binary(Key)},
                #{url => maps:get(url, Proxy), tls => #{cacerts => maps:get(cacerts, Proxy)}}),
            CA = filename:join(Dir, "google-ca.pem"),
            ok = file:write_file(CA, public_key:pem_encode([
                {list_to_existing_atom("Certificate"), D, not_encrypted} || D <- maps:get(cacerts, G)])),
            RSA = public_key:generate_key({rsa, 2048, 65537}),
            PEM = public_key:pem_encode([public_key:pem_entry_encode(element(1, RSA), RSA)]),
            Info = #{<<"type">> => <<"service_account">>, <<"client_email">> => <<"fake@example.invalid">>,
                <<"private_key">> => PEM, <<"token_uri">> => <<(maps:get(url, G))/binary, "google/token">>},
            ok = providers:run_google(<<(maps:get(url, G))/binary, "v1">>, list_to_binary(CA), Info),
            ok = providers:run_shared_google(<<(maps:get(url, G))/binary, "v1">>, list_to_binary(CA), Info),
            Previous = [{N, os:getenv(N)} || N <- ["AWS_CONFIG_FILE", "AWS_SHARED_CREDENTIALS_FILE"]],
            try
                ConfigFile = filename:join(Dir, "aws-config"),
                SharedFile = filename:join(Dir, "aws-credentials"),
                ok = file:write_file(ConfigFile, <<>>),
                ok = file:write_file(SharedFile, <<"[example]\naws_access_key_id=FAKEACCESS\naws_secret_access_key=fake-secret\n">>),
                true = os:putenv("AWS_CONFIG_FILE", ConfigFile),
                true = os:putenv("AWS_SHARED_CREDENTIALS_FILE", SharedFile),
                ok = providers:run_native_aws(<<(maps:get(url, G))/binary, "v1">>, list_to_binary(CA), <<"example">>)
            after
                lists:foreach(fun
                    ({N, false}) -> true = os:unsetenv(N);
                    ({N, V}) -> true = os:putenv(N, V)
                end, Previous)
            end,
            ok = workload_identity:metadata_descriptors(),
            ok = openai_https_fixture:assert_complete(X),
            ok = openai_https_fixture:assert_complete(G)
        after ok = openai_https_fixture:stop(Proxy) end
    after ok = openai_https_fixture:stop(G) end
after
    ok = openai_https_fixture:stop(X),
    _ = application:stop(openai),
    ok = file:del_dir_r(Dir)
end,
halt().'
```

## Client lifecycle

See also [local provider and subject authentication](#local-provider-and-subject-authentication).

```sh
rebar3 compile
mkdir -p _checkout/tmp/client-examples
erlc -Werror -o _checkout/tmp/client-examples examples/api_key.erl examples/api_key_provider.erl
erl -noshell -pa _build/default/lib/*/ebin -pa _checkout/tmp/client-examples -s api_key run -s init stop
erl -noshell -pa _build/default/lib/*/ebin -pa _checkout/tmp/client-examples -s api_key_provider run -s init stop
```

If rebar3 is available only as a local executable, use `./rebar3 compile`.
Compiled examples stay in the ignored directory; dependencies come from the
existing rebar3 build.

- [api_key.erl](api_key.erl): supply a ready binary key, derive immutable options, and close
  the shared context through the derived Client; repeated close is safe.
  It also sets a fake admin key and derives a replacement; these are values only,
  without credential evaluation or administration requests.
  Explicit `base_url` overrides environment; the derived URL changes only that
  handle's options, without opening a connection or re-reading URL environment.
  The same example merges `default_headers` and replaces them with
  `set_default_headers`; custom-header environment is read at creation/copy.
  It also supplies `default_query`, merges an override and resets it with
  `set_default_query`; query defaults have no environment variable. The example
  creates/closes handles only; query transmission awaits a public resource API.
  It also configures redirect defaults, certificate-environment selection and a
  fake HTTPS proxy using public options. No proxy listener is needed to run it:
  creation/derivation do not connect. See [TLS settings](../docs/API.md#tls-proxy-and-redirects)
  for local CA and client-certificate PEM configuration.
  It also sets a complete phase `timeout` map, then disables phases in a derived
  handle with an explicit `total_timeout_ms`. These are independent settings;
  the example makes no request and does not demonstrate expiry.
  It also sets `max_retries` and disables retries on the derived handle; actual
  attempt/replay behavior will be demonstrated with a public resource method.
- [api_key_provider.erl](api_key_provider.erl): supply a user callback. Creating
  the Client does not evaluate it; this lifecycle-only example makes no request.

## Sequential and concurrent public requests

[public_requests.erl](public_requests.erl) makes five GETs against the existing
local models fixture: sequential JSON, same-origin absolute generic/raw plus parse, a fake-key 401,
and two concurrent successful GETs. It prints safe result summaries, waits for
worker termination, and closes the shared Client afterwards, including on error.
There are no real credentials or OpenAI calls. The fixture is test-only.

Run from the project root:

```sh
./rebar3 as test compile
mkdir -p _checkout/tmp/client-examples
erlc -Werror -o _checkout/tmp/client-examples examples/public_requests.erl
OPENAI_CUSTOM_HEADERS='' erl -noshell -pa _build/test/lib/*/ebin \
  -pa _checkout/tmp/client-examples -pa _build/test/lib/openai/test -eval '
{ok, _} = application:ensure_all_started(openai),
{ok, _} = application:ensure_all_started(cowboy),
Fixture = openai_https_fixture:start(),
CAFile = <<"_checkout/tmp/public-example-ca.pem">>,
try
    PEM = public_key:pem_encode([
        {list_to_existing_atom("Certificate"), DER, not_encrypted} || DER <- maps:get(cacerts, Fixture)
    ]),
    ok = file:write_file(CAFile, PEM),
    ok = public_requests:run(<<(maps:get(url, Fixture))/binary, "v1">>, CAFile)
after
    ok = openai_https_fixture:stop(Fixture),
    _ = application:stop(openai),
    ok = file:delete(CAFile)
end,
halt().'
```

See the [API reference](../docs/API.md) and [contracts](../docs/CONTRACTS.md).

## Stored Responses lifecycle

[responses_create.erl](responses_create.erl) makes a local create, parsed/raw
retrieve and raw delete/parse. Deletion is attempted in after even if retrieval
fails, then Client is closed. A fake key/local CA and sanitized captured bodies
are used; replay is not a new OpenAI generation. The stored ID is never printed.
The example handles a non-JSON successful text result separately: it reports the
fallback without inventing a stored ID. A real create with no usable ID has an
unknown resource outcome; do not automatically repeat it or claim deletion.
`response_operations` similarly requires a model before reading model fields.

```sh
./rebar3 as test compile
mkdir -p _checkout/tmp/client-examples
erlc -Werror -o _checkout/tmp/client-examples examples/responses_create.erl
OPENAI_CUSTOM_HEADERS='' erl -noshell -pa _build/test/lib/*/ebin \
  -pa _checkout/tmp/client-examples -pa _build/test/lib/openai/test -eval '
{ok, _} = application:ensure_all_started(openai),
{ok, _} = application:ensure_all_started(cowboy),
{ok, Body} = file:read_file("test/openai_responses_SUITE_data/retrieve.body.json"),
{ok, Ack} = file:read_file("test/openai_responses_SUITE_data/delete.body.json"),
Step = #{response => #{status => 200, body => Body,
    headers => #{<<"content-type">> => <<"application/json">>,
                 <<"x-request-id">> => <<"local-example-id">>}}},
Deleted = #{response => #{status => 200, body => Ack,
    headers => #{<<"content-type">> => <<"application/json">>}}},
Fixture = openai_https_fixture:start(#{routes => #{
    <<"/v1/responses">> => [Step],
    <<"/v1/responses/resp_fixture">> => [Step, Step, Deleted]}}),
CAFile = <<"_checkout/tmp/responses-example-ca.pem">>,
try
    PEM = public_key:pem_encode([
        {list_to_existing_atom("Certificate"), DER, not_encrypted} || DER <- maps:get(cacerts, Fixture)
    ]),
    ok = file:write_file(CAFile, PEM),
    ok = responses_create:run(<<(maps:get(url, Fixture))/binary, "v1">>, CAFile),
    ok = openai_https_fixture:assert_complete(Fixture)
after
    ok = openai_https_fixture:stop(Fixture),
    _ = application:stop(openai),
    ok = file:delete(CAFile)
end,
halt().'
```

This command sends nothing to OpenAI. A real store=true POST can be billed and
persists a response: HTTP Client close does not delete it. Streaming and other
resource methods are not demonstrated.

To exercise the same public TLS options with your existing local PEM files, set
`LOCAL_CA_FILE`, `LOCAL_CLIENT_CERT` and `LOCAL_CLIENT_KEY` to their paths, then run:

```sh
erl -noshell -pa _build/default/lib/*/ebin -pa _checkout/tmp/client-examples -eval '
ok = api_key:run_tls(list_to_binary(os:getenv("LOCAL_CA_FILE")),
                     list_to_binary(os:getenv("LOCAL_CLIENT_CERT")),
                     list_to_binary(os:getenv("LOCAL_CLIENT_KEY"))), halt().'
```

This loads and validates material and closes the Client. It makes no request;
client-certificate acceptance by a server is covered by the local HTTPS tests.

## Local admin security

The existing [public_requests.erl](public_requests.erl) also exports `run_admin/2`:
one generic public GET with explicit admin-only security. Both credentials are
fake; the strict Cowboy scenario verifies the selected Authorization without
printing it. This is not a live admin call, dedicated admin resource or Page API.

```sh
./rebar3 as test compile
mkdir -p _checkout/tmp/client-examples
erlc -Werror -o _checkout/tmp/client-examples examples/public_requests.erl examples/api_key.erl
OPENAI_CUSTOM_HEADERS='' erl -noshell -pa _build/test/lib/*/ebin \
  -pa _checkout/tmp/client-examples -pa _build/test/lib/openai/test -eval '
{ok, _} = application:ensure_all_started(openai),
{ok, _} = application:ensure_all_started(cowboy),
Fixture = openai_https_fixture:start(#{routes => #{
    <<"/v1/organization/projects">> => [#{
        expect => #{method => <<"GET">>, query => <<"limit=1">>,
            headers => #{<<"authorization">> => <<"Bearer fake-admin-key">>}},
        response => #{status => 200,headers => #{<<"content-type">> => <<"application/json">>},
            body => <<"{\"ok\":true}">>}}]}}),
CAFile = <<"_checkout/tmp/admin-example-ca.pem">>,
try
    PEM = public_key:pem_encode([
        {list_to_existing_atom("Certificate"), DER, not_encrypted} || DER <- maps:get(cacerts, Fixture)
    ]),
    ok = file:write_file(CAFile, PEM),
    ok = api_key:run(),
    ok = public_requests:run_admin(<<(maps:get(url, Fixture))/binary, "v1">>, CAFile),
    ok = openai_https_fixture:assert_complete(Fixture)
after
    ok = openai_https_fixture:stop(Fixture),
    _ = application:stop(openai),
    ok = file:delete(CAFile)
end,
halt().'
```

## Count, compaction and background cancellation

[response_operations.erl](response_operations.erl) uses public methods with a fake
key/local CA. It counts, parses raw CompactedResponse, creates a local background
Response and requests server cancellation. It prints the actual state, then
attempts deletion in `after` and closes Client. IDs/encrypted content are not
printed. This replay makes no OpenAI calls.

```sh
./rebar3 as test compile
mkdir -p _checkout/tmp/client-examples
erlc -Werror -o _checkout/tmp/client-examples examples/response_operations.erl
OPENAI_CUSTOM_HEADERS='' erl -noshell -pa _build/test/lib/*/ebin \
  -pa _checkout/tmp/client-examples -pa _build/test/lib/openai/test -eval '
{ok, _} = application:ensure_all_started(openai),
{ok, _} = application:ensure_all_started(cowboy),
{ok, Count} = file:read_file("test/openai_response_operations_SUITE_data/count.body.json"),
{ok, Compact} = file:read_file("test/openai_response_operations_SUITE_data/compact.body.json"),
{ok, Cancel} = file:read_file("test/openai_response_operations_SUITE_data/cancel.body.json"),
Step = fun(Body) ->
    #{response => #{status => 200, body => Body,
        headers => #{<<"content-type">> => <<"application/json">>}}}
end,
Fixture = openai_https_fixture:start(#{routes => #{
    <<"/v1/responses/input_tokens">> => [Step(Count)],
    <<"/v1/responses/compact">> => [Step(Compact)],
    <<"/v1/responses">> => [Step(Cancel)],
    <<"/v1/responses/resp_fixture/cancel">> => [Step(Cancel)],
    <<"/v1/responses/resp_fixture">> => [Step(<<"ack">>)]}}),
CAFile = <<"_checkout/tmp/operations-example-ca.pem">>,
try
    PEM = public_key:pem_encode([
        {list_to_existing_atom("Certificate"), DER, not_encrypted} || DER <- maps:get(cacerts, Fixture)
    ]),
    ok = file:write_file(CAFile, PEM),
    ok = response_operations:run(<<(maps:get(url, Fixture))/binary, "v1">>, CAFile),
    ok = openai_https_fixture:assert_complete(Fixture)
after
    ok = openai_https_fixture:stop(Fixture),
    _ = application:stop(openai),
    ok = file:delete(CAFile)
end,
halt().'
```
