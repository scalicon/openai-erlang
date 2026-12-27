# Decisions

Use a predicate question when your application needs to classify evidence rather than generate a free-form answer.

## Flag a possible duplicate payment

```erlang
check_charge(Client) ->
    {ok, Decision} = openai_decisions:create(Client, #{
        model => <<"gpt-6-luna">>,
        input => <<
            "The customer reports two charges for one order. "
            "The ledger shows two identical charges of 49."
        >>,
        questions => [
            #{
                <<"type">> => <<"predicate">>,
                <<"name">> => <<"duplicate_charge">>,
                <<"instructions">> => <<"Does the ledger support the duplicate charge report?">>
            }
        ]
    }),
    #{<<"answers">> := Answers} = openai_response:to_map(Decision),
    Answers.
```

## Use the answer

Associate the answer with the question name. Check that evaluation completed and route uncertain cases to a reviewer. A positive classification does not authorize a refund. Use the Decisions runner when you need a callback-driven sequence rather than one evaluation.

## Related guides

- [Computer use and browser tools](../tools/computer.md)
- [Live sessions](../live/overview.md)
- [API · Agents, ChatKit and Beta Responses](../API.md#agents-chatkit-and-beta-responses)
- [HELPERS · Application tool workflows](../HELPERS.md#application-tool-workflows)

## Official documentation

- [Decisions](https://developers.openai.com/api/docs/guides/decisions)
