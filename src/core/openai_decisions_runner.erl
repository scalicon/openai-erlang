%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_decisions_runner).

-moduledoc "Explicit application actions selected by Decisions; borrowed callbacks are never closed.".

-export([new/2, run/3, close/1]).

-export_type([runner/0, definition/0, candidate/0, params/0, options/0, result/0]).

-doc "Client-bound runner that permits one active run at a time.".
-opaque runner() :: openai_tool_lifecycle:handle().
-doc "One action candidate considered by the Decisions runner.".
-type candidate() :: #{
    id := binary(), description := binary(), done => boolean(), execute => fun(() -> term())
}.
-type observation() :: binary() | [map()].
-doc "Observation, selection and action callbacks for one runner.".
-type definition() :: #{
    observe := fun(() -> observation()),
    candidates := fun((observation()) -> [candidate()]),
    verify => fun((observation()) -> boolean())
}.
-doc "Model and initial input for the decision loop.".
-type params() :: #{model := binary(), input := binary(), safety_identifier => binary() | null}.
-doc "Limits and callbacks used during the decision loop.".
-type options() :: #{
    max_steps => pos_integer(),
    cancelled => fun(() -> boolean()),
    on_diagnostic => fun((map()) -> term()),
    request_options => openai_decisions:options()
}.
-doc "Terminal verification status and available run results.".
-type result() :: #{
    status := verified | unverified | refused,
    decisions := [openai_response:response()],
    attempted_candidate_ids := [binary()],
    completed_candidate_ids := [binary()]
}.
-type state() :: #{
    client := openai:client(),
    definition := definition(),
    params := params(),
    options := options(),
    step := non_neg_integer(),
    max_steps := pos_integer(),
    decisions := [openai_response:response()],
    attempted := [binary()],
    completed := [binary()],
    request_started => integer()
}.
-type failure() :: {error, openai:error()}.

-doc "Register a client-bound Decisions runner with the caller's borrowed callbacks.".
-spec new(openai:client(), definition()) -> {ok, runner()} | failure().
new(Client, #{observe := Observe, candidates := Candidates} = Definition) ->
    case
        is_function(Observe, 0) andalso is_function(Candidates, 1) andalso
            lists:all(
                fun(Key) ->
                    lists:member(Key, [observe, candidates, verify])
                end,
                maps:keys(Definition)
            ) andalso
            (not maps:is_key(verify, Definition) orelse
                is_function(maps:get(verify, Definition), 1))
    of
        true ->
            openai_tool_lifecycle:new(Client, decisions_runner, #{
                client => Client, definition => Definition
            });
        false ->
            invalid()
    end;
new(_, _) ->
    invalid().

-doc """
Reject new work and report draining while an operation is active. The client remains
caller-owned.
""".
-spec close(runner()) -> {ok, #{status := closed | draining}} | failure().
close(Runner) ->
    openai_tool_lifecycle:close(Runner, decisions_runner).

-doc """
Run the observation and action loop with exclusive admission and return progress on failure.
""".
-spec run(runner(), params(), options()) -> {ok, result()} | failure().
run(Runner, Params, Options) when is_map(Params), is_map(Options) ->
    case valid(Params, Options) of
        false ->
            invalid();
        true ->
            case openai_tool_lifecycle:enter(Runner, decisions_runner) of
                {ok, Token, Data} ->
                    try
                        loop(Data#{
                            params => Params,
                            options => Options,
                            step => 0,
                            max_steps => maps:get(max_steps, Options, 20),
                            decisions => [],
                            attempted => [],
                            completed => []
                        })
                    after
                        _ = openai_tool_lifecycle:finish(Runner, Token, Data)
                    end;
                Error ->
                    Error
            end
    end;
run(_, _, _) ->
    invalid().

%% Check run parameters and callback options before admission.
-spec valid(map(), map()) -> boolean().
valid(#{model := Model, input := Input} = Params, Options) ->
    Steps = maps:get(max_steps, Options, 20),
    text(Model) andalso text(Input) andalso is_integer(Steps) andalso Steps > 0 andalso
        lists:all(
            fun(Key) ->
                lists:member(Key, [model, input, safety_identifier])
            end,
            maps:keys(Params)
        ) andalso
        lists:all(
            fun(Key) ->
                lists:member(Key, [max_steps, cancelled, on_diagnostic, request_options])
            end,
            maps:keys(Options)
        ) andalso
        (not maps:is_key(cancelled, Options) orelse is_function(maps:get(cancelled, Options), 0)) andalso
        (not maps:is_key(on_diagnostic, Options) orelse
            is_function(maps:get(on_diagnostic, Options), 1)) andalso
        request_options(maps:get(request_options, Options, #{})) andalso
        case maps:get(safety_identifier, Params, null) of
            null -> true;
            Identifier -> text(Identifier)
        end;
valid(_, _) ->
    false.

%% Extract transport options for requests made by the runner.
-spec request_options(term()) -> boolean().
request_options(Options) when is_map(Options) ->
    not maps:is_key(response_mode, Options) andalso
        case openai_request:resource_options(#{}, Options, decision) of
            {ok, _} -> true;
            _ -> false
        end;
request_options(_) ->
    false.

%% Observe, choose and act until a terminal decision or the step limit.
-spec loop(state()) -> {ok, result()} | failure().
loop(State) ->
    case observe(State) of
        {ok, Observation} ->
            #{candidates := Provider} = maps:get(definition, State),
            case
                invoke(
                    fun() ->
                        Provider(Observation)
                    end,
                    State
                )
            of
                {ok, Candidates} ->
                    case candidates(Candidates) of
                        true -> select(Observation, Candidates, State);
                        false -> failure(invalid_candidates, State)
                    end;
                Error ->
                    Error
            end;
        Error ->
            Error
    end.

%% Obtain a fresh observation through the registered callback.
-spec observe(state()) -> {ok, observation()} | failure().
observe(#{definition := #{observe := Observe}} = State) ->
    case invoke(Observe, State) of
        {ok, Observation} ->
            case observation(Observation) of
                true -> {ok, Observation};
                false -> failure(invalid_observation, State)
            end;
        Error ->
            Error
    end.

%% Select the next decision from the service result.
-spec select(observation(), [candidate()], state()) -> {ok, result()} | failure().
select(_, [#{done := true} = Done], State) ->
    event(selection, completed, #{call_id => maps:get(id, Done)}, State),
    apply_choice(Done, true, State);
select(Observation, Candidates, #{client := Client, params := Params, options := Options} = State) ->
    Request0 = #{
        model => maps:get(model, Params),
        input => [
            #{<<"role">> => <<"user">>, <<"content">> => maps:get(input, Params)},
            #{<<"role">> => <<"user">>, <<"content">> => Observation}
        ],
        questions => [
            #{
                <<"type">> => <<"choice">>,
                <<"name">> => <<"next_action">>,
                <<"instructions">> =>
                    <<"Select the supplied action that best advances the task, or done if the task is complete.">>,
                <<"choices">> => [
                    #{
                        <<"value">> => maps:get(id, Candidate),
                        <<"description">> => maps:get(description, Candidate)
                    }
                 || Candidate <- Candidates
                ]
            }
        ]
    },
    Request = maps:merge(Request0, maps:with([safety_identifier], Params)),
    case
        {
            checked(State),
            openai_tool_lifecycle:request_options(
                Client, maps:get(request_options, Options, #{}), maps:get(step, State)
            )
        }
    of
        {ok, {ok, RequestOptions}} ->
            Started = erlang:monotonic_time(microsecond),
            case openai_decisions:create(Client, Request, RequestOptions) of
                {ok, Value} ->
                    case openai_response:model(Value) of
                        {ok, Response} ->
                            Next = State#{
                                decisions := maps:get(decisions, State) ++ [Response],
                                request_started => Started
                            },
                            choose(Response, Candidates, Next);
                        {error, _} ->
                            event(request, api_failed, #{started => Started}, State),
                            failure(invalid_answer, State)
                    end;
                {error, Error} ->
                    event(request, api_failed, #{started => Started}, State),
                    failure({request_failed, Error}, State)
            end;
        {{error, _} = Error, _} ->
            Error;
        {_, {error, Error}} ->
            failure({request_failed, Error}, State)
    end.

%% Apply the configured selection rule to the candidates.
-spec choose(openai_response:response(), [candidate()], state()) -> {ok, result()} | failure().
choose(Response, Candidates, State) ->
    Value = openai_response:to_map(Response),
    case valid_decision(Value) of
        false ->
            event(request, api_failed, #{}, State),
            failure(invalid_answer, State);
        true ->
            [Answer] = maps:get(<<"answers">>, Value),
            case maps:get(<<"type">>, Answer) of
                <<"refusal">> ->
                    event(
                        request, completed, #{usage => maps:get(<<"usage">>, Value, null)}, State
                    ),
                    event(selection, refused, #{}, State),
                    result(refused, State);
                <<"choice">> ->
                    ID = maps:get(<<"choice">>, Answer),
                    case
                        [
                            Candidate
                         || #{id := CandidateID} = Candidate <- Candidates, CandidateID =:= ID
                        ]
                    of
                        [Candidate] ->
                            event(
                                request,
                                completed,
                                #{usage => maps:get(<<"usage">>, Value, null)},
                                State
                            ),
                            event(selection, completed, #{call_id => ID}, State),
                            apply_choice(Candidate, false, State);
                        _ ->
                            event(request, api_failed, #{}, State),
                            failure(invalid_answer, State)
                    end
            end
    end.

%% Require a supported decision before performing an action.
-spec valid_decision(openai_partial_json:value() | failure()) -> boolean().
valid_decision(#{
    <<"model">> := Model,
    <<"usage">> := #{
        <<"input_tokens">> := Input,
        <<"output_tokens">> := Output,
        <<"total_tokens">> := Total,
        <<"input_tokens_details">> := #{
            <<"cache_write_tokens">> := Write, <<"cached_tokens">> := Cached
        },
        <<"output_tokens_details">> := #{<<"reasoning_tokens">> := Reasoning}
    },
    <<"answers">> := [#{<<"name">> := <<"next_action">>} = Answer]
}) ->
    is_binary(Model) andalso
        lists:all(fun is_integer/1, [Input, Output, Total, Write, Cached, Reasoning]) andalso
        case Answer of
            #{<<"type">> := <<"refusal">>} ->
                true;
            #{
                <<"type">> := <<"choice">>,
                <<"choice">> := Choice,
                <<"confidence">> := Confidence,
                <<"probabilities">> := Probabilities
            } when is_binary(Choice), is_number(Confidence), is_list(Probabilities) ->
                lists:all(
                    fun
                        (#{<<"value">> := Value, <<"probability">> := Probability}) ->
                            (is_binary(Value) orelse is_boolean(Value)) andalso
                                is_number(Probability);
                        (_) ->
                            false
                    end,
                    Probabilities
                );
            _ ->
                false
        end;
valid_decision(_) ->
    false.

%% Apply the selected action and record its outcome.
-spec apply_choice(candidate(), boolean(), state()) -> {ok, result()} | failure().
apply_choice(#{done := true, id := ID}, OnlyDone, #{definition := Definition} = State) ->
    case maps:find(verify, Definition) of
        error ->
            result(unverified, State);
        {ok, Verify} ->
            case observe(State) of
                {ok, Fresh} ->
                    Started = erlang:monotonic_time(microsecond),
                    case
                        invoke(
                            fun() ->
                                Verify(Fresh)
                            end,
                            State
                        )
                    of
                        {ok, true} ->
                            event(
                                verification, completed, #{call_id => ID, started => Started}, State
                            ),
                            result(verified, State);
                        {ok, Value} when Value =/= false ->
                            event(
                                verification, refused, #{call_id => ID, started => Started}, State
                            ),
                            failure(invalid_verification, State);
                        {ok, _} when OnlyDone ->
                            event(
                                verification, refused, #{call_id => ID, started => Started}, State
                            ),
                            failure(verification_failed, State);
                        {ok, _} ->
                            event(
                                verification, refused, #{call_id => ID, started => Started}, State
                            ),
                            advance(State);
                        Error ->
                            Error
                    end;
                Error ->
                    Error
            end
    end;
apply_choice(#{id := ID, execute := Execute}, _, #{step := Step, max_steps := Max} = State) ->
    case Step + 1 < Max of
        false ->
            failure(step_limit, State);
        true ->
            Next = State#{attempted := maps:get(attempted, State) ++ [ID]},
            Started = erlang:monotonic_time(microsecond),
            case action(Execute, Next) of
                {ok, _} ->
                    event(action, completed, #{call_id => ID, started => Started}, State),
                    advance(Next#{completed := maps:get(completed, Next) ++ [ID]});
                Error ->
                    event(action, driver_failed, #{call_id => ID, started => Started}, State),
                    Error
            end
    end.

%% Dispatch one validated action to application code.
-spec action(fun(() -> term()), state()) -> {ok, term()} | failure().
action(Execute, State) ->
    case checked(State) of
        ok ->
            try
                {ok, Execute()}
            catch
                _:_ -> failure(callback_failed, State)
            end;
        Error ->
            Error
    end.

%% Advance to the next step with the latest observation and decision.
-spec advance(state()) -> {ok, result()} | failure().
advance(#{step := Step, max_steps := Max} = State) ->
    case Step + 1 < Max of
        true -> loop(State#{step := Step + 1});
        false -> failure(step_limit, State)
    end.

%% Check runner admission before continuing.
-spec checked(state()) -> ok | failure().
checked(#{client := Client} = State) ->
    case openai:is_closed(Client) of
        false -> checked_cancel(State);
        _ -> failure(closed, State)
    end.

%% Honor cancellation before invoking another application callback.
-spec checked_cancel(state()) -> ok | failure().
checked_cancel(#{options := Options} = State) ->
    case maps:find(cancelled, Options) of
        error ->
            ok;
        {ok, Cancelled} ->
            try Cancelled() of
                false ->
                    case openai:is_closed(maps:get(client, State)) of
                        false -> ok;
                        _ -> failure(closed, State)
                    end;
                true ->
                    failure(cancelled, State);
                _ ->
                    failure(invalid_callback, State)
            catch
                _:_ -> failure(callback_failed, State)
            end
    end.

%% Run a registered callback and map errors to the public failure.
-spec invoke(fun(() -> term()), state()) -> {ok, term()} | failure().
invoke(Callback, State) ->
    case checked(State) of
        ok ->
            try Callback() of
                Value ->
                    case checked(State) of
                        ok -> {ok, Value};
                        Error -> Error
                    end
            catch
                _:_ -> failure(callback_failed, State)
            end;
        Error ->
            Error
    end.

%% Extract candidate decisions from a service response.
-spec candidates(term()) -> boolean().
candidates(Candidates) when
    is_list(Candidates), length(Candidates) >= 1, length(Candidates) =< 255
->
    lists:all(fun candidate/1, Candidates) andalso
        length(lists:usort([maps:get(id, Candidate) || Candidate <- Candidates])) =:=
            length(Candidates) andalso
        length([Candidate || #{done := true} = Candidate <- Candidates]) =:= 1;
candidates(_) ->
    false.

%% Validate one candidate before selection.
-spec candidate(term()) -> boolean().
candidate(#{id := ID, description := Description} = Candidate) ->
    text(ID) andalso byte_size(string:trim(ID)) > 0 andalso text(Description) andalso
        byte_size(string:trim(Description)) > 0 andalso
        lists:all(
            fun(Key) ->
                lists:member(Key, [id, description, done, execute])
            end,
            maps:keys(Candidate)
        ) andalso
        case maps:get(done, Candidate, false) of
            true -> not maps:is_key(execute, Candidate);
            false -> is_function(maps:get(execute, Candidate, undefined), 0);
            _ -> false
        end;
candidate(_) ->
    false.

%% Check the shape of the supplied observation.
-spec observation(term()) -> boolean().
observation(Text) when is_binary(Text) ->
    text(Text);
observation(Parts) when is_list(Parts) ->
    lists:all(
        fun
            (#{<<"type">> := <<"input_text">>, <<"text">> := Text} = Part) ->
                text(Text) andalso openai_parsing:validate_json_value(Part);
            (#{<<"type">> := <<"input_image">>, <<"image_url">> := URL} = Part) ->
                text(URL) andalso
                    lists:member(maps:get(<<"detail">>, Part, null), [
                        null, <<"low">>, <<"high">>, <<"auto">>, <<"original">>
                    ]) andalso openai_parsing:validate_json_value(Part);
            (_) ->
                false
        end,
        Parts
    );
observation(_) ->
    false.

%% Require valid text from the driver.
-spec text(term()) -> boolean().
text(Value) when is_binary(Value) ->
    unicode:characters_to_binary(Value) =:= Value;
text(_) ->
    false.

%% Return the decision outcome with completed step data.
-spec result(verified | unverified | refused, state()) -> {ok, result()} | failure().
result(Status, State) ->
    case checked(State) of
        ok ->
            {ok, #{
                status => Status,
                decisions => maps:get(decisions, State),
                attempted_candidate_ids => maps:get(attempted, State),
                completed_candidate_ids => maps:get(completed, State)
            }};
        Error ->
            Error
    end.

%% Preserve attempted and completed work on failure.
-spec failure(atom() | {request_failed, openai:error()}, state()) -> failure().
failure(Reason, State) ->
    case Reason of
        step_limit -> event(run, step_limit, #{}, State);
        _ -> ok
    end,
    Base =
        case Reason of
            {request_failed, Error} ->
                Error;
            _ ->
                #{
                    kind =>
                        case Reason of
                            cancelled -> cancelled;
                            closed -> closed;
                            _ -> tool_error
                        end,
                    code => atom_to_binary(Reason)
                }
        end,
    {error, Base#{
        message => <<"Decisions runner did not complete">>,
        attempted_ids => maps:get(attempted, State),
        completed_ids => maps:get(completed, State),
        unknown_ids => maps:get(attempted, State) -- maps:get(completed, State),
        partial_results => maps:get(decisions, State)
    }}.

%% Emit an observation or action diagnostic without private data.
-spec event(atom(), atom(), map(), state()) -> ok.
event(Stage, Reason, Details, #{options := Options} = State) ->
    Now = erlang:monotonic_time(microsecond),
    Started = maps:get(
        started,
        Details,
        case Stage of
            request -> maps:get(request_started, State, Now);
            _ -> Now
        end
    ),
    openai_tool_diagnostics:emit(
        maps:get(on_diagnostic, Options, undefined),
        (maps:remove(started, Details))#{api => decisions, stage => Stage, reason => Reason},
        Started
    ).

%% Reject invalid runner configuration or input.
-spec invalid() -> failure().
invalid() ->
    {error, #{kind => invalid_argument, message => <<"Invalid Decisions runner parameters">>}}.
