%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0
-module(openai_images).

-moduledoc "Pinned finite images resources over the existing Client/Response/multipart pipeline.".

-export([create_variation/2, create_variation/3, edit/2, edit/3, generate/2, generate/3]).

-export_type([params/0, options/0, result/0]).
-export_type([create_variation_params/0, edit_params/0, generate_params/0]).

-type object_value() ::
    openai_request:json_value() | #{atom() | binary() => object_value()} | [object_value()].
%% Finite named request contracts. All names also accept their binary spelling;
%% the builder rejects unknown names and atom/binary collisions before credentials.
%% omit/undefined omit a value; null is supplied JSON null, without server-policy
%% validation. Required groups below are checked independently of optional fields.
% create_variation: required image.
% edit: required image, prompt.
% generate: required prompt.
-type create_variation_params() :: #{
    image =>
        openai_upload:part() | [openai_upload:part()] | object_value() | null | omit | undefined,
    model => binary() | null | omit | undefined,
    n => integer() | null | omit | undefined,
    response_format => binary() | null | omit | undefined,
    size => binary() | null | omit | undefined,
    user => binary() | null | omit | undefined,
    binary() => object_value() | openai_upload:part() | [openai_upload:part()] | omit | undefined
}.
-type edit_params() :: #{
    image =>
        openai_upload:part() | [openai_upload:part()] | object_value() | null | omit | undefined,
    prompt => binary() | null | omit | undefined,
    background => binary() | null | omit | undefined,
    complexity => openai_request:json_value() | object_value() | null | omit | undefined,
    frame_count => openai_request:json_value() | object_value() | null | omit | undefined,
    frame_duration_ms => openai_request:json_value() | object_value() | null | omit | undefined,
    input_fidelity => binary() | null | omit | undefined,
    markup => openai_request:json_value() | object_value() | null | omit | undefined,
    mask =>
        openai_upload:part() | [openai_upload:part()] | object_value() | null | omit | undefined,
    model => binary() | null | omit | undefined,
    n => integer() | null | omit | undefined,
    output_compression => integer() | null | omit | undefined,
    output_format => binary() | null | omit | undefined,
    partial_images => integer() | null | omit | undefined,
    quality => binary() | null | omit | undefined,
    response_format => binary() | null | omit | undefined,
    safety_identifier => openai_request:json_value() | object_value() | null | omit | undefined,
    size => binary() | null | omit | undefined,
    stream => boolean() | null | omit | undefined,
    svg => openai_request:json_value() | object_value() | null | omit | undefined,
    user => binary() | null | omit | undefined,
    binary() => object_value() | openai_upload:part() | [openai_upload:part()] | omit | undefined
}.
-type generate_params() :: #{
    prompt => binary() | null | omit | undefined,
    background => binary() | null | omit | undefined,
    complexity => openai_request:json_value() | object_value() | null | omit | undefined,
    frame_count => openai_request:json_value() | object_value() | null | omit | undefined,
    frame_duration_ms => openai_request:json_value() | object_value() | null | omit | undefined,
    model => binary() | null | omit | undefined,
    moderation => binary() | null | omit | undefined,
    n => integer() | null | omit | undefined,
    output_compression => integer() | null | omit | undefined,
    output_format => binary() | null | omit | undefined,
    partial_images => integer() | null | omit | undefined,
    quality => binary() | null | omit | undefined,
    response_format => binary() | null | omit | undefined,
    safety_identifier => openai_request:json_value() | object_value() | null | omit | undefined,
    size => binary() | null | omit | undefined,
    stream => boolean() | null | omit | undefined,
    style => binary() | null | omit | undefined,
    svg => openai_request:json_value() | object_value() | null | omit | undefined,
    user => binary() | null | omit | undefined,
    binary() => object_value() | openai_upload:part() | [openai_upload:part()] | omit | undefined
}.
-type params() :: create_variation_params() | edit_params() | generate_params().
-type options() :: openai_request:resource_options().
-type result() :: openai:result() | openai_page:result().

-spec create_variation(openai:client(), create_variation_params()) -> result().
create_variation(C, P) ->
    create_variation(C, P, #{}).

-doc "Pinned images.create_variation; POST /images/variations. Named fields: image, model, n, response_format, size, user.".
-spec create_variation(openai:client(), create_variation_params(), options()) -> result().
create_variation(C, P, O) ->
    openai:request_resource(
        C,
        #{
            method => post,
            path => <<"/images/variations">>,
            resource_id => undefined,
            allowed_params => [image, model, n, response_format, size, user],
            required_param_sets => [[image]],
            response_kind => images_response,
            file_fields => [image],
            encoding => multipart,
            body_policy => always
        },
        P,
        O
    ).

-spec edit(openai:client(), edit_params()) -> result().
edit(C, P) ->
    edit(C, P, #{}).

-doc "Pinned images.edit; POST /images/edits. Named fields: image, prompt, background, complexity, frame_count, frame_duration_ms, input_fidelity, markup, mask, model, n, output_compression, output_format, partial_images, quality, response_format, safety_identifier, size, stream, svg, user.".
-spec edit(openai:client(), edit_params(), options()) -> result().
edit(C, P, O) ->
    openai:request_resource(
        C,
        #{
            method => post,
            path => <<"/images/edits">>,
            resource_id => undefined,
            allowed_params => [
                image,
                prompt,
                background,
                complexity,
                frame_count,
                frame_duration_ms,
                input_fidelity,
                markup,
                mask,
                model,
                n,
                output_compression,
                output_format,
                partial_images,
                quality,
                response_format,
                safety_identifier,
                size,
                stream,
                svg,
                user
            ],
            required_param_sets => [[image, prompt]],
            response_kind => image_edit,
            file_fields => [image, markup, mask],
            encoding => multipart,
            body_policy => always
        },
        P,
        O
    ).

-spec generate(openai:client(), generate_params()) -> result().
generate(C, P) ->
    generate(C, P, #{}).

-doc "Pinned images.generate; POST /images/generations. Named fields: prompt, background, complexity, frame_count, frame_duration_ms, model, moderation, n, output_compression, output_format, partial_images, quality, response_format, safety_identifier, size, stream, style, svg, user.".
-spec generate(openai:client(), generate_params(), options()) -> result().
generate(C, P, O) ->
    openai:request_resource(
        C,
        #{
            method => post,
            path => <<"/images/generations">>,
            resource_id => undefined,
            allowed_params => [
                prompt,
                background,
                complexity,
                frame_count,
                frame_duration_ms,
                model,
                moderation,
                n,
                output_compression,
                output_format,
                partial_images,
                quality,
                response_format,
                safety_identifier,
                size,
                stream,
                style,
                svg,
                user
            ],
            required_param_sets => [[prompt]],
            response_kind => images_response,
            file_fields => [],
            encoding => json,
            body_policy => always
        },
        P,
        O
    ).
