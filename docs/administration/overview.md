# Organizations and projects

List active projects and review their users with an authorized organization administrator client. Keep administrative credentials separate from the keys used for inference.

## Look up project membership

Pass a client configured with `admin_api_key`. Obtain the project ID from the project list rather than a display name.

```erlang
projects(AdminClient) ->
    {ok, Page} = openai_admin_organization_projects:list(AdminClient, #{
        include_archived => false
    }),
    openai_page:items(Page).

members(AdminClient, ProjectId) ->
    {ok, Page} = openai_admin_organization_projects_users:list(
        AdminClient, ProjectId, #{}
    ),
    openai_page:items(Page).
```

## Account for groups

These queries return the first page. Continue through all pages before reporting membership. Group assignments and project roles can affect access independently of direct membership. Keep personal data out of ordinary application logs. Neither query changes permissions.

## Related guides

- [Governance and usage](governance.md)
- [Authentication](../first-steps/credentials.md)
- [API · Organization administration](../API.md#organization-administration)
- [CONTRACTS · Authentication](../CONTRACTS.md#authentication)
- [admin_organization.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/admin_organization.erl)

## Official documentation

- [Admin APIs](https://developers.openai.com/api/docs/guides/admin-apis)
- [Manage permissions in the OpenAI platform](https://developers.openai.com/api/docs/guides/rbac)
