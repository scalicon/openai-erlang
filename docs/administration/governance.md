# Governance and usage

To investigate a change in usage, compare a bounded time window with audit events from the same period. Use an authorized administrator client and UTC Unix timestamps in seconds.

## Read usage and audit entries

```erlang
activity(AdminClient, Start, End) when Start < End ->
    {ok, Usage} = openai_admin_organization_usage:completions(AdminClient, #{
        start_time => Start,
        end_time => End
    }),
    {ok, Audit} = openai_admin_organization_audit_logs:list(AdminClient, #{
        effective_at => #{
            gte => Start,
            lt => End
        }
    }),
    {openai_response:to_map(Usage), openai_page:items(Audit)}.
```

## Narrow the investigation

Usage is grouped into time buckets. Audit entries describe actions by actors. Follow the pagination of each endpoint independently before correlating a change with a deployment. A health alert can be retrieved by ID. Alert notifications do not themselves enforce a spend limit.

## Related guides

- [Organizations and projects](overview.md)
- [Workload identity](../providers/workload.md)
- [API · Organization administration](../API.md#organization-administration)
- [CONTRACTS · Authentication](../CONTRACTS.md#authentication)
- [admin_organization.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/admin_organization.erl)

## Official documentation

- [Administration Overview](https://developers.openai.com/api/reference/administration/overview)
- [Health alerts](https://developers.openai.com/api/docs/guides/health-alerts)
- [Spend limits](https://developers.openai.com/api/docs/guides/spend-limits)
