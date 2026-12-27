# Skills

Inspect reusable instructions before selecting a version for an agent. Upload a new skill or inspect an existing ID to distinguish the configured default from other available revisions.

## Upload a skill and pin its version

Prepare a ZIP with a skill directory containing `SKILL.md` (including the name and description in its YAML front matter) and any supporting files. Review scripts before upload. This example uses a skill that checks a release note for missing migration instructions.

```erlang
upload_skill(Client, Path) ->
    {ok, Created} = openai_skills:create(
        Client,
        #{
            files => {<<"review.zip">>, {file, Path}, <<"application/zip">>}
        },
        #{max_retries => 0}
    ),
    #{<<"id">> := Id, <<"default_version">> := Version} =
        openai_response:to_map(Created),
    {Id, Version}.

check_note(Client, Model, Id, Version, Note) ->
    Skill = #{
        type => <<"skill_reference">>,
        skill_id => Id,
        version => Version
    },
    {ok, Stream} = openai_beta_agents_sessions:create(
        Client,
        #{
            agent => #{
                model => Model,
                instructions => <<"Review the note using the release skill.">>
            },
            environment => #{
                type => <<"openai_hosted">>,
                skills => [Skill]
            },
            input => Note,
            stream => true
        },
        #{max_retries => 0}
    ),
    try
        {ok, #{turn := Turn, output_text := Text}} = openai_agent_stream:get_final_result(Stream),
        {maps:get(<<"session_id">>, Turn), Text}
    after
        ok = openai_stream:close(Stream)
    end.

remove_skill(Client, Id) ->
    openai_skills:delete(Client, Id).
```

Check your skills before repeating an upload whose response was lost. A second upload can create a separate skill. Save the upload result before starting work. Pass the reviewed version string to `check_note/5` so a change of default cannot silently change the review. This requires hosted Agents access. Delete the disposable session with `openai_beta_agents_sessions:delete/2` before removing your skill. Keep the ID for cleanup if a later step fails.

## Review versions

```erlang
inspect_skill(Client, SkillId) ->
    {ok, Skill} = openai_skills:retrieve(Client, SkillId),
    {ok, Versions} = openai_skills_versions:list(Client, SkillId, #{limit => 10}),
    {openai_response:to_map(Skill), openai_page:items(Versions)}.
```

## Choose a revision

Compare the default version in the skill metadata with the versions returned. An empty first page does not prove the upload failed. Keep the ID and version returned by the upload and inspect the skill before retrying. Follow pagination if the revision you need is older. Review the contents before giving a runtime access to files or tools. Listing versions neither executes a skill nor grants access to a sandbox.

## Related guides

- [Code interpreter and containers](containers.md)
- [Agents API overview](../agents/overview.md)
- [API · Platform resources](../API.md#platform-resources)
- [CONTRACTS · Values, presence and serialization](../CONTRACTS.md#values-presence-and-serialization)

- [agents.erl · collect a session turn](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/agents.erl)

## Official documentation

- [Skills](https://developers.openai.com/api/docs/guides/tools-skills)
