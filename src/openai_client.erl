%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0
%%
%% Licensed under the Apache License, Version 2.0.
%% See LICENSE.md in the project root for the full license text.

-module(openai_client).
-moduledoc "Internal client configuration and local lifecycle; no network operations.".
-behaviour(gen_server).

-export([new/1, with_options/2, close/1, config/1, start_link/2]).
-export([init/1, handle_call/3, handle_cast/2, handle_info/2, handle_continue/2,
    terminate/2, format_status/1]).
-export_type([client/0, options/0, config/0, error/0]).

-type options() :: #{api_key => binary() | undefined, base_url => binary() | undefined}.
-type normalized_options() :: #{api_key => binary(), base_url => binary()}.
-type config() :: #{api_key := binary(), base_url := binary()}.
-type overrides() :: #{api_key => binary(), base_url => binary()}.
-opaque client() :: #{coordinator := pid(), context := reference(), overrides := overrides()}.
%% State has no derived handles/credentials. Closed means the process is gone.
-type state() :: #{context := reference(), config := config(), status := running | closing}.
-type operation() :: new | with_options | close | config.
-type error_kind() :: invalid_argument | unsupported_option | missing_credentials |
    application_not_started | client_start_failed | closed | timeout | internal_error.
-type fault_tag() :: badarg | badmatch | badarith | case_clause | function_clause |
    undef | bad_return_value | killed | unexpected_exit.
-type diagnostic() :: #{tag := fault_tag(), stack := [mfa()]}.
-type error() :: #{kind := error_kind(), message := binary(), operation => operation(),
    phase => startup | acceptance | termination, close_state => unconfirmed | closing,
    cause => diagnostic()}.
-type failure() :: {error, error()}.
-type request() :: {check, reference()} | {config, reference(), overrides()} | {close, reference()}.
-type reply() :: ok | closing | config() | failure().

-doc "Validate options and synchronously start a temporary context under the running application.".
-spec new(options()) -> {ok, client()} | failure().
new(Options) ->
    case options(Options) of
        {ok, Normalized} -> new_config(credentials(Normalized));
        Error -> Error
    end.

-doc "Derive immutable overrides without registering them in the coordinator.".
-spec with_options(client(), options()) -> {ok, client()} | failure().
with_options(Client, Options) ->
    case options(Options) of
        {ok, Normalized} -> derive(Client, Normalized);
        Error -> Error
    end.

-doc "Internal effective configuration accessor; its result contains the plaintext API key.".
-spec config(client()) -> {ok, config()} | failure().
config(#{context := Context, overrides := Overrides} = Client) ->
    case call(Client, {config, Context, Overrides}, config) of
        #{api_key := _, base_url := _} = Config -> {ok, Config};
        Error -> Error
    end;
config(_) -> invalid_handle().

-doc "Close acknowledgement establishes closing; only confirmed termination completes close.".
-spec close(client()) -> ok | failure().
close(#{coordinator := Pid, context := Context, overrides := Overrides} = Client)
        when is_pid(Pid), node(Pid) =:= node(), is_reference(Context), is_map(Overrides) ->
    Monitor = monitor(process, Pid),
    try close_result(call(Client, {close, Context}, close), Pid, Monitor)
    after demonitor(Monitor, [flush]) end;
close(_) -> invalid_handle().

-doc """
Internal startup linked to the calling supervisor. Context is a reference
created by make_ref() for matching requests to this client context; Config
contains validated client settings. Context is passed separately because it
is runtime identity, not part of the user's configurable settings.

init/1 receives {Context, Config} and only stores context, base config and
status=running in state. The init timeout does not bound supervisor queue
waiting or guarantee an overall new/1 deadline.
""".
-spec start_link(reference(), config()) -> gen_server:start_ret().
start_link(Context, Config) ->
    gen_server:start_link(openai_client, {Context, Config}, [{timeout, call_timeout()}]).

-doc false.
-spec init({reference(), config()}) -> {ok, state()}.
init({Context, Config}) ->
    {ok, #{context => Context, config => Config, status => running}}.

-doc false.
-spec handle_call(request(), gen_server:from(), state()) ->
    {reply, reply(), state()} | {reply, closing, state(), {continue, close}}.
handle_call({close, Context}, _, #{context := Context} = State) ->
    {reply, closing, State#{status => closing}, {continue, close}};
handle_call(_, _, #{status := closing} = State) ->
    {reply, closed(), State};
handle_call({check, Context}, _, #{context := Context} = State) ->
    {reply, ok, State};
handle_call({config, Context, Overrides}, _, #{context := Context, config := Base} = State) ->
    {reply, maps:merge(Base, Overrides), State};
handle_call(_, _, State) ->
    {reply, invalid_handle(), State}.

-doc false.
-spec handle_continue(close, state()) -> {stop, normal, state()}.
handle_continue(close, State) ->
    {stop, normal, State}.

-doc false.
-spec handle_cast(term(), state()) -> {noreply, state()}.
handle_cast(_, State) ->
    {noreply, State}.

-doc false.
-spec handle_info(term(), state()) -> {noreply, state()}.
handle_info(_, State) ->
    {noreply, State}.

-doc false.
-spec terminate(term(), state()) -> ok.
terminate(_, _) ->
    ok.

-doc "Redact sensitive status data while preserving a safe failure category and stack MFAs.".
-spec format_status(gen_server:format_status()) -> gen_server:format_status().
format_status(Status) ->
    maps:map(fun
        (state, #{context := Context, status := Phase}) -> #{context => Context, status => Phase};
        (state, _) -> redacted;
        (message, _) -> redacted;
        (log, _) -> [];
        (reason, Reason) -> diagnostic(Reason);
        (_, Value) -> Value
    end, Status).

call_timeout() -> 1000.

-spec new_config({ok, config()} | failure()) -> {ok, client()} | failure().
new_config({ok, Config}) ->
    case {whereis(openai_sup), lists:keymember(openai, 1, application:which_applications())} of
        {Supervisor, true} when is_pid(Supervisor) ->
            start_context(Supervisor, Config);
        _ -> unavailable(new)
    end;
new_config(Error) -> Error.

-spec start_context(pid(), config()) -> {ok, client()} | failure().
start_context(Supervisor, Config) ->
    Context = make_ref(),
    %% Init's timeout does not bound supervisor queue waiting. A suspended or
    %% stuck supervisor can delay new; there is no hard overall startup deadline.
    try openai_sup:start_client(Supervisor, Context, Config) of
        {ok, Pid} when is_pid(Pid) ->
            {ok, #{coordinator => Pid, context => Context, overrides => #{}}};
        {error, Reason} -> call_error(new, Reason);
        _ -> internal_error(new, unexpected_exit)
    catch exit:Reason -> call_error(new, Reason) end.

-spec derive(client(), normalized_options()) -> {ok, client()} | failure().
derive(#{context := Context, overrides := Parent} = Client, Options) when is_map(Parent) ->
    case call(Client, {check, Context}, with_options) of
        ok -> {ok, Client#{overrides := maps:merge(Parent, Options)}};
        Error -> Error
    end;
derive(_, _) -> invalid_handle().

-spec call(client(), request(), operation()) -> reply().
call(#{coordinator := Pid, context := Context, overrides := Overrides}, Request, Operation)
        when is_pid(Pid), node(Pid) =:= node(), is_reference(Context), is_map(Overrides) ->
    try gen_server:call(Pid, Request, call_timeout())
    catch exit:Reason -> call_error(Operation, Reason) end;
call(_, _, _) -> invalid_handle().

-spec close_result(reply(), pid(), reference()) -> ok | failure().
close_result(closing, Pid, Monitor) -> await_closed(Pid, Monitor, closing);
close_result({error, #{kind := closed}}, Pid, Monitor) -> await_closed(Pid, Monitor, unconfirmed);
close_result({error, #{kind := timeout}}, Pid, Monitor) ->
    receive
        {'DOWN', Monitor, process, Pid, Reason} -> down_result(Reason)
    after 0 -> close_timeout(acceptance, unconfirmed)
    end;
close_result({error, _} = Error, _, _) -> Error.

-spec await_closed(pid(), reference(), unconfirmed | closing) -> ok | failure().
await_closed(Pid, Monitor, State) ->
    receive
        {'DOWN', Monitor, process, Pid, Reason} -> down_result(Reason)
    after call_timeout() -> close_timeout(termination, State)
    end.

down_result(normal) -> ok;
down_result(shutdown) -> ok;
down_result(noproc) -> ok;
down_result({shutdown, _}) -> ok;
down_result(Reason) -> internal_error(close, Reason).

close_timeout(Phase, State) ->
    {error, #{kind => timeout, message => <<"Client termination has not been confirmed">>,
        operation => close, phase => Phase, close_state => State}}.

%% Match expected OTP failure shapes explicitly; never turn every exit into closed.
-spec call_error(operation(), term()) -> failure().
call_error(Operation, {Reason, {gen_server, call, _}}) -> call_error(Operation, Reason);
call_error(Operation, noproc) -> unavailable(Operation);
call_error(Operation, normal) -> unavailable(Operation);
call_error(Operation, shutdown) -> unavailable(Operation);
call_error(Operation, {shutdown, _}) -> unavailable(Operation);
call_error(new, timeout) ->
    {error, #{kind => timeout, message => <<"Client initialization timed out">>,
        operation => new, phase => startup}};
call_error(Operation, timeout) ->
    {error, #{kind => timeout, message => <<"Client operation was not confirmed">>,
        operation => Operation}};
call_error(Operation, Reason) -> internal_error(Operation, Reason).

unavailable(new) -> failure(application_not_started, <<"The openai application is not running">>);
unavailable(_) -> closed().

internal_error(new, Reason) ->
    {error, #{kind => client_start_failed, message => <<"Client initialization failed">>,
        operation => new, cause => diagnostic(Reason)}};
internal_error(Operation, Reason) ->
    {error, #{kind => internal_error, message => <<"Unexpected coordinator failure">>,
        operation => Operation, cause => diagnostic(Reason)}}.

-spec diagnostic(term()) -> diagnostic().
diagnostic({Reason, Stack}) when is_list(Stack) ->
    #{tag => fault_tag(Reason), stack => [frame(F) || F <- Stack, is_frame(F)]};
diagnostic(Reason) -> #{tag => fault_tag(Reason), stack => []}.

is_frame({M, F, A, _}) when is_atom(M), is_atom(F), is_integer(A) -> A >= 0 andalso A =< 255;
is_frame({M, F, A, _}) when is_atom(M), is_atom(F), is_list(A) -> true;
is_frame(_) -> false.

frame({M, F, A, _}) when is_integer(A) -> {M, F, A};
frame({M, F, A, _}) -> {M, F, length(A)}.

-spec fault_tag(term()) -> fault_tag().
fault_tag({Tag, _}) -> fault_tag(Tag);
fault_tag(Tag) ->
    case lists:member(Tag, [badarg, badmatch, badarith, case_clause, function_clause,
            undef, bad_return_value, killed]) of
        true -> Tag;
        false -> unexpected_exit
    end.

-spec options(options()) -> {ok, normalized_options()} | failure().
options(Options) when is_map(Options) ->
    case maps:fold(fun option/3, {ok, #{}}, Options) of
        {ok, Normalized} -> {ok, maps:filter(fun(_, Value) -> Value =/= undefined end, Normalized)};
        Error -> Error
    end;
options(_) -> failure(invalid_argument, <<"Options must be a map">>).

option(_, _, {error, _} = Error) -> Error;
option(Key, Value, {ok, Acc}) when Key =:= api_key; Key =:= base_url ->
    case valid_option(Key, Value) of
        true -> {ok, Acc#{Key => Value}};
        false -> failure(invalid_argument, <<"Invalid api_key or base_url option">>)
    end;
option(_, _, _) ->
    failure(unsupported_option, <<"Only api_key and base_url atom keys are supported">>).

valid_option(_, undefined) -> true;
valid_option(api_key, Value) ->
    utf8(Value) andalso byte_size(Value) > 0 andalso
        binary:match(Value, [<<0>>, <<"\r">>, <<"\n">>]) =:= nomatch;
valid_option(base_url, Value) -> utf8(Value) andalso valid_url(Value).

utf8(Value) when is_binary(Value) -> unicode:characters_to_binary(Value, utf8, utf8) =:= Value;
utf8(_) -> false.

valid_url(Value) ->
    try uri_string:parse(Value) of
        #{scheme := Scheme, host := Host} = Uri ->
            Port = maps:get(port, Uri, 443),
            string:lowercase(Scheme) =:= <<"https">> andalso byte_size(Host) > 0 andalso
                is_integer(Port) andalso Port > 0 andalso Port =< 65535 andalso
                not lists:any(fun(Key) -> maps:is_key(Key, Uri) end, [userinfo, query, fragment]);
        _ -> false
    catch error:_ -> false end.

-spec credentials(normalized_options()) -> {ok, config()} | failure().
credentials(#{api_key := _} = Options) ->
    {ok, maps:merge(#{base_url => <<"https://api.openai.com/v1">>}, Options)};
credentials(Options) -> environment_credentials(os:getenv("OPENAI_API_KEY"), Options).

environment_credentials(false, _) ->
    failure(missing_credentials, <<"Set api_key or OPENAI_API_KEY">>);
environment_credentials(Env, Options) ->
    Key = unicode:characters_to_binary(Env),
    case valid_option(api_key, Key) of
        true -> credentials(Options#{api_key => Key});
        false -> failure(invalid_argument, <<"Invalid OPENAI_API_KEY value">>)
    end.

failure(Kind, Message) -> {error, #{kind => Kind, message => Message}}.
closed() -> failure(closed, <<"The client context is closed or unavailable">>).
invalid_handle() -> failure(invalid_argument, <<"Invalid client handle">>).
