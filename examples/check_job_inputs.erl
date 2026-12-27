%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(check_job_inputs).

-moduledoc """
Check sampling settings, image URLs and a strict schema before submission.

Offline. This checks the illustrated gpt-5.1 settings, remote image URLs and the root schema only.

From the project root:

```text
$ rebar3 shell
1> {ok, _} = application:ensure_all_started(openai).
2> c("examples/check_job_inputs.erl").
3> check_job_inputs:run().
```

Copy the Erlang commands into the shell:

```erlang
{ok, _} = application:ensure_all_started(openai).
c("examples/check_job_inputs.erl").
check_job_inputs:run().
```

Example output:

````text
temperature_requires_none
invalid_image_url
missing_required
schema_additional_properties
````
""".

-export([run/0]).

-doc "Check sampling settings, image URLs and a strict schema before submission.".
-spec run() -> ok.
run() ->
    % The gpt-5.1 profile allows temperature only with reasoning effort none.
    Settings = #{model => <<"gpt-5.1">>, reasoning_effort => <<"high">>, temperature => 0.3},
    Images = [<<"https://example.test/image.png">>, <<"file:///synthetic.png">>],
    Schema = #{type => object, properties => #{example => #{type => string}}},
    Issues =
        settings(Settings) ++
            [invalid_image_url || URL <- Images, not remote_image(uri_string:parse(URL))] ++
            schema(Schema),
    [temperature_requires_none, invalid_image_url, missing_required, schema_additional_properties] =
        Issues,
    lists:foreach(fun(Issue) -> io:format("~p~n", [Issue]) end, Issues).

-doc "Check the example's reasoning and sampling combination.".
-spec settings(map()) -> [atom()].
settings(#{model := <<"gpt-5.1">>, reasoning_effort := Effort, temperature := _}) when
    Effort =/= <<"none">>
->
    [temperature_requires_none];
settings(_) ->
    [].

-doc "This profile accepts remote images without embedded credentials.".
-spec remote_image(term()) -> boolean().
remote_image(#{scheme := Scheme, host := Host} = URL) when Host =/= <<>> ->
    lists:member(Scheme, [<<"http">>, <<"https">>]) andalso not maps:is_key(userinfo, URL);
remote_image(_) ->
    false.

-doc "Check the root of a strict object schema without submitting it.".
-spec schema(map()) -> [atom()].
schema(#{type := object, properties := Properties} = Schema) ->
    [
        missing_required
     || lists:sort(maps:keys(Properties)) =/= lists:sort(maps:get(required, Schema, []))
    ] ++
        [schema_additional_properties || maps:get(additionalProperties, Schema, true) =/= false].
