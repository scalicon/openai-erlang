%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_body_cursor).

-moduledoc false.

-behaviour(gen_server).

-export([
    start/3, start/4,
    release/1,
    init/1,
    handle_call/3,
    handle_cast/2,
    handle_info/2,
    terminate/2,
    format_status/1
]).

-spec release(pid()) -> ok | {error, openai:error()}.
release(Pid) ->
    M = monitor(process, Pid),
    try gen_server:call(Pid, release, 2000) of
        ok ->
            receive
                {'DOWN', M, process, Pid, normal} -> ok
            after 2000 -> failure(cleanup_timeout)
            end
    catch
        exit:{noproc, _} -> ok;
        exit:_ -> failure(cleanup_timeout)
    after
        demonitor(M, [flush])
    end.

-spec start(pid(), pid(), openai_response:metadata()) ->
    {ok, openai_stream:stream(), pid()} | {error, openai:error()}.
start(Body, Owner, Metadata) ->
    start(Body, Owner, Metadata, #{}).

-spec start(pid(), pid(), openai_response:metadata(), openai_sse:limits()) ->
    {ok, openai_stream:stream(), pid()} | {error, openai:error()}.
start(Body, Owner, Metadata, Limits) ->
    Ref = make_ref(),
    case
        gen_server:start(
            ?MODULE,
            #{body => Body, owner => Owner, ref => Ref, limits => Limits, metadata => Metadata},
            []
        )
    of
        {ok, Pid} -> {ok, openai_stream:cursor(Pid, Ref, Metadata), Pid};
        _ -> failure(internal_error)
    end.

-doc false.
init(#{body := Body, owner := Owner, ref := Ref, limits := Limits, metadata := Metadata}) ->
    {ok, #{
        body => Body,
        owner => Owner,
        ref => Ref,
        body_monitor => monitor(process, Body),
        owner_monitor => monitor(process, Owner),
        parser => openai_sse:new(Limits),
        metadata => Metadata,
        tail => <<>>,
        protocol => #{},
        waiter => undefined,
        pending => undefined,
        ended => false
    }}.

-doc false.
handle_call(release, _, S) ->
    reply_waiter(failure(closed), S),
    reply_closers(ok, S),
    {stop, normal, ok, S#{waiter := undefined}};
handle_call({sse, Ref, close}, From, #{ref := Ref, close_action := {stop, Waiters}} = S) ->
    {noreply, S#{close_action := {stop, [From | Waiters]}}};
handle_call({sse, Ref, close}, From, #{ref := Ref} = S) ->
    {noreply, begin_close({stop, [From]}, S)};
handle_call({sse, Ref, _}, _, #{ref := Ref, close_action := {stop, _}} = S) ->
    {reply, failure(closed), S};
handle_call({sse, Ref, Action}, {Owner, _} = From, #{ref := Ref, owner := Owner} = S) ->
    case {Action, maps:get(waiter, S)} of
        {{next, agent_events}, undefined} ->
            Protocol = maps:get(protocol, S),
            {noreply, progress(S#{waiter := From, protocol := Protocol#{error_values => true}})};
        {{next, agent_events}, _} ->
            {reply, failure(concurrent_read), S};
        {next, undefined} ->
            {noreply, progress(S#{waiter := From})};
        {next, _} ->
            {reply, failure(concurrent_read), S};
        {state, _} ->
            {reply, {ok, maps:get(protocol, S)}, S};
        {metadata, _} ->
            {reply, maps:get(metadata, S), S};
        {{state, State}, _} when is_map(State) -> {reply, ok, S#{protocol := State}};
        {{fail, _}, _} ->
            {noreply, begin_close({ack, From}, S)};
        {finish_io, _} ->
            {noreply, begin_close({ack, From}, S)};
        _ ->
            {reply, failure(invalid_argument), S}
    end;
handle_call({sse, _, _}, _, S) ->
    {reply, failure(not_owner), S};
handle_call(_, _, S) ->
    {reply, failure(invalid_argument), S}.

progress(#{ended := true} = S) ->
    deliver(eos, S);
progress(#{tail := Tail, parser := Parser} = S) ->
    case openai_sse:next(Tail, Parser) of
        {event, #{data := <<"[DONE]", _/binary>>}, _, _} ->
            begin_close({deliver, eos}, S);
        {event, #{data := Data, event := Name}, Rest, NewParser} ->
            try json:decode(Data) of
                Event ->
                    case
                        not maps:get(error_values, maps:get(protocol, S), false) andalso
                            is_map(Event) andalso truthy(maps:get(<<"error">>, Event, null))
                    of
                        true ->
                            {error, E} = failure(api_error),
                            terminal({error, E#{body => maps:get(<<"error">>, Event)}}, S);
                        false ->
                            deliver({ok, Event}, S#{
                                started => true,
                                tail := Rest,
                                parser := NewParser,
                                protocol := (maps:get(protocol, S))#{sse_event => Name}
                            })
                    end
            catch
                _:_ -> terminal(failure(invalid_response), S)
            end;
        {more, NewParser} ->
            Pending = gen_server:send_request(maps:get(body, S), {cursor_next, self()}),
            S#{pending := Pending, tail := <<>>, parser := NewParser};
        Error ->
            terminal(Error, S)
    end.

deliver(Reply, S) ->
    reply_waiter(Reply, S),
    S#{waiter := undefined}.

reply_waiter(Reply, #{waiter := From}) when From =/= undefined ->
    gen_server:reply(From, Reply);
reply_waiter(_, _) ->
    ok.

-doc false.
handle_info({body_close_budget, Token}, #{close_token := Token} = S) ->
    close_finished(failure(cleanup_timeout), S);
handle_info({'DOWN', M, process, _, _}, #{body_monitor := M} = S) ->
    reply_waiter(failure(closed), S),
    reply_closers(failure(closed), S),
    {stop, normal, S};
handle_info({'DOWN', M, process, _, _}, #{owner_monitor := M} = S) ->
    {stop, normal, S};
handle_info(Message, #{pending := Pending, close_action := _} = S) ->
    case gen_server:check_response(Message, Pending) of
        {reply, Result} -> close_finished(Result, S);
        {error, _} -> close_finished(failure(cleanup_timeout), S);
        no_reply -> {noreply, S}
    end;
handle_info(Message, #{pending := Pending} = S) when Pending =/= undefined ->
    case gen_server:check_response(Message, Pending) of
        {reply, {ok, Bytes, _}} ->
            {noreply, progress(S#{pending := undefined, tail := Bytes})};
        {reply, eos} ->
            Reply =
                case openai_sse:finish(maps:get(parser, S)) of
                    ok -> eos;
                    E -> E
                end,
            {noreply, deliver(Reply, S#{pending := undefined, ended := true})};
        {reply, {error, #{kind := closed}}} when is_map_key(started, S) ->
            {noreply, deliver(failure(connection_error), S#{pending := undefined, ended := true})};
        {reply, Error} ->
            {noreply, deliver(Error, S#{pending := undefined, ended := true})};
        {error, _} ->
            {noreply, deliver(failure(closed), S#{pending := undefined, ended := true})};
        no_reply ->
            {noreply, S}
    end;
handle_info(_, S) ->
    {noreply, S}.

-doc false.
handle_cast(_, S) ->
    {noreply, S}.

-doc false.
terminate(_, S) ->
    cancel_close_timer(S),
    ok.

-doc false.
format_status(_) ->
    #{state => redacted}.

failure(Kind) ->
    {error, #{kind => Kind, message => <<"HTTP body cursor operation failed">>}}.

begin_close(Action, #{close_action := _} = S) ->
    S#{close_action := Action};
begin_close(Action, S) ->
    %% Never synchronously call the cache owner: release may already await
    %% this cursor. Keep servicing its release while I/O cleanup is pending.
    Token = make_ref(),
    Pending = gen_server:send_request(maps:get(body, S), {cursor_close, self()}),
    Timer = erlang:send_after(2000, self(), {body_close_budget, Token}),
    S#{
        pending := Pending,
        close_action => Action,
        close_token => Token,
        close_timer => Timer,
        ended := true,
        tail := <<>>
    }.

close_finished(Result, S) ->
    cancel_close_timer(S),
    case maps:get(close_action, S) of
        {stop, _} ->
            reply_waiter(failure(closed), S),
            reply_closers(Result, S),
            {stop, normal, S#{waiter := undefined}};
        {ack, From} ->
            gen_server:reply(From, Result),
            {noreply,
                maps:without([close_action, close_token, close_timer], S#{pending := undefined})};
        {deliver, Value} ->
            Reply =
                case Result of
                    ok -> Value;
                    _ -> Result
                end,
            {noreply,
                deliver(
                    Reply,
                    maps:without([close_action, close_token, close_timer], S#{pending := undefined})
                )}
    end.

reply_closers(Result, #{close_action := {stop, Waiters}}) ->
    lists:foreach(
        fun(From) ->
            gen_server:reply(From, Result)
        end,
        Waiters
    );
reply_closers(Result, #{close_action := {ack, From}}) ->
    gen_server:reply(From, Result);
reply_closers(_, _) ->
    ok.

cancel_close_timer(#{close_timer := Timer}) ->
    _ = erlang:cancel_timer(Timer),
    ok;
cancel_close_timer(_) ->
    ok.

terminal(Error, S) ->
    begin_close({deliver, Error}, S).

truthy(Value) when
    Value =:= null; Value =:= false; Value == 0; Value =:= <<>>; Value =:= []
->
    false;
truthy(Value) when is_map(Value), map_size(Value) =:= 0 ->
    false;
truthy(_) ->
    true.
