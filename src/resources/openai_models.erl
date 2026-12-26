%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_models).

-moduledoc "Read model metadata and explicitly delete owned fine-tuned models; no training.".

-export([list/1, list/2, retrieve/2, retrieve/3, delete/2, delete/3]).

-export_type([options/0]).

%% Finite Models endpoint selection; IDs and Client options retain existing
%% validation/escaping and error classifications.
-type model_endpoint() :: #{method := get | delete, response_mode := model | model_deleted}.

-doc """
Request overrides including response mode, timeouts and extra headers. Omitted settings inherit
client defaults where applicable.
""".
-type options() :: openai_request:resource_options().

-doc "Equivalent to `list(C, #{})`.".
-spec list(openai:client()) -> openai_page:result().
list(C) ->
    list(C, #{}).

-doc "Single Page<Model>, without cursor pagination or prefetch.".
-spec list(openai:client(), options()) -> openai_page:result().
list(C, Options) ->
    case openai_request:resource_options(#{}, Options, page) of
        {ok, O} ->
            openai_page:request(C, <<"/models">>, O#{
                page_kind => single, item_mode => model, security => #{bearer_auth => true}
            });
        Error ->
            Error
    end.

-doc "Equivalent to `retrieve(C, ID, #{})`.".
-spec retrieve(openai:client(), binary()) -> openai:result().
retrieve(C, ID) ->
    retrieve(C, ID, #{}).

-doc "GET an unescaped nonempty model ID; default model, raw/model or Body/model.".
-spec retrieve(openai:client(), binary(), options()) -> openai:result().
retrieve(C, ID, O) ->
    existing(C, ID, O, #{method => get, response_mode => model}).

-doc "Equivalent to `delete(C, ID, #{})`.".
-spec delete(openai:client(), binary()) -> openai:result().
delete(C, ID) ->
    delete(C, ID, #{}).

-doc "DELETE a fine-tuned model; returns ModelDeleted, not NoneType.".
-spec delete(openai:client(), binary(), options()) -> openai:result().
delete(C, ID, O) ->
    existing(C, ID, O, #{method => delete, response_mode => model_deleted}).

%% Escape a single model ID for metadata retrieval or explicit deletion.
-spec existing(openai:client(), binary(), options(), model_endpoint()) -> openai:result().
existing(C, ID, Options, #{method := Method, response_mode := Mode}) when
    is_binary(ID), byte_size(ID) > 0
->
    case
        {
            openai_request:escape_path_segment(ID),
            openai_request:resource_options(#{}, Options, Mode)
        }
    of
        {{ok, Segment}, {ok, O}} ->
            openai:request(
                C,
                #{
                    method => Method,
                    path => <<"/models/", Segment/binary>>,
                    json => maps:get(json, O),
                    headers => maps:get(headers, O),
                    query => maps:get(query, O)
                },
                (maps:without([json, headers, query], O))#{security => #{bearer_auth => true}}
            );
        {{error, _} = Error, _} ->
            Error;
        {_, Error} ->
            Error
    end;
existing(_, _, _, #{method := _, response_mode := _}) ->
    {error, #{kind => invalid_argument, message => <<"Invalid model ID">>}}.
