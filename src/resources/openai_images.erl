%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_images).

-moduledoc "Pinned finite images resources over the existing Client/Response/multipart pipeline.".

-export([edit/2, edit/3, generate/2, generate/3]).

-export_type([params/0, options/0, result/0]).
-export_type([edit_params/0, generate_params/0]).

-type object_value() ::
    openai_request:json_value() | #{atom() | binary() => object_value()} | [object_value()].
%% Finite named request contracts. All names also accept their binary spelling;
%% the builder rejects unknown names and atom/binary collisions before credentials.
%% omit/undefined omit a value; null is supplied JSON null, without server-policy
%% validation. Required groups below are checked independently of optional fields.
% edit: required prompt; input image selection is validated by the service.
% generate: required prompt.
-type edit_params() :: #{
    encrypted_edit_state => binary() | omit | undefined,
    images => [object_value()] | omit | undefined,
    moderation => binary() | null | omit | undefined,
    previous_request_id => binary() | omit | undefined,
    store => boolean() | omit | undefined,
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
-type params() :: edit_params() | generate_params().
-type options() :: openai_request:resource_options().
-type result() :: openai:result() | openai_page:result().

-spec edit(openai:client(), edit_params()) -> result().
edit(C, P) ->
    edit(C, P, #{}).

-doc "Edit images or continue a stored edit. File parts select multipart; URL/file-ID references and previous_request_id use JSON when no file part is supplied. The service validates input combinations.".
-spec edit(openai:client(), edit_params(), options()) -> result().
edit(C, P, O) ->
    openai:request_resource(
        C,
        #{
            method => post,
            path => <<"/images/edits">>,
            resource_id => undefined,
            allowed_params => [
                encrypted_edit_state,
                image,
                images,
                prompt,
                background,
                complexity,
                frame_count,
                frame_duration_ms,
                input_fidelity,
                markup,
                mask,
                model,
                moderation,
                n,
                output_compression,
                output_format,
                partial_images,
                previous_request_id,
                quality,
                response_format,
                safety_identifier,
                size,
                store,
                stream,
                svg,
                user
            ],
            required_param_sets => [[prompt]],
            response_kind => image_edit,
            file_fields => [image, markup, mask],
            encoding => multipart_if_files,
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
