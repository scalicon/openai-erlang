%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0
-module(openai_media_SUITE).

-include_lib("stdlib/include/assert.hrl").

-export([all/0, suite/0, init_per_testcase/2, end_per_testcase/2]).
-export([
    methods/1,
    errors/1,
    formats/1,
    streaming/1,
    model_vectors/1,
    parameters/1,
    limits/1,
    pages/1,
    chunked/1,
    chunk_failure/1,
    video_poll/1,
    poll_close/1,
    invalid/1,
    retries/1,
    stream_errors/1,
    large_gzip/1,
    replay/1,
    path_chunks/1,
    create_poll/1,
    lifecycle/1,
    nonreplay/1,
    wire_vectors/1,
    audio_text_limits/1,
    voice_groups/1,
    poll_headers/1,
    scoped_media_casts/1
]).

all() ->
    [
        methods,
        errors,
        formats,
        streaming,
        model_vectors,
        parameters,
        limits,
        pages,
        chunked,
        chunk_failure,
        video_poll,
        poll_close,
        invalid,
        retries,
        stream_errors,
        large_gzip,
        replay,
        path_chunks,
        create_poll,
        lifecycle,
        nonreplay,
        wire_vectors,
        audio_text_limits,
        voice_groups,
        poll_headers,
        scoped_media_casts
    ].

suite() ->
    [{timetrap, {seconds, 180}}].

init_per_testcase(_, C) ->
    {ok, _} = application:ensure_all_started(openai),
    {ok, _} = application:ensure_all_started(cowboy),
    C.

end_per_testcase(_, _) ->
    ok = application:stop(openai).

read(C, N) ->
    {ok, B} = file:read_file(filename:join(proplists:get_value(data_dir, C), N)),
    B.

j(C, N) ->
    json:decode(read(C, N)).

obj() ->
    #{
        <<"id">> => <<"fixture">>,
        <<"object">> => <<"fixture">>,
        <<"status">> => <<"completed">>,
        <<"unknown">> => false
    }.

step(B, Type, Verb, Status) ->
    #{
        expect => #{method => Verb, headers => #{<<"authorization">> => <<"Bearer fake">>}},
        response => #{
            status => Status,
            headers => #{<<"content-type">> => Type, <<"x-request-id">> => <<"req_media">>},
            body => B
        }
    }.

step(B, Verb) ->
    step(B, <<"application/json">>, Verb, 200).

encoded(V) ->
    iolist_to_binary(json:encode(V)).

with(Routes, Fun) ->
    F = openai_https_fixture:start(#{observer => self(), routes => Routes}),
    {ok, C} = openai:new(#{
        api_key => <<"fake">>,
        base_url => <<(maps:get(url, F))/binary, "v1">>,
        tls => #{cacerts => maps:get(cacerts, F)},
        trust_env => false,
        max_retries => 0
    }),
    try
        Fun(C),
        ok = openai_https_fixture:assert_complete(F)
    after
        try
            cleanup(C)
        after
            ok = openai_https_fixture:stop(F)
        end,
        flush()
    end.

cleanup(C) ->
    case openai_client:http_target(C) of
        {ok, P, _, _} ->
            M = monitor(process, P),
            ok = openai:close(C),
            receive
                {'DOWN', M, process, P, _} -> ok
            after 2500 -> error(context_cleanup_unconfirmed)
            end;
        {error, _} ->
            ok
    end.

flush() ->
    receive
        {fixture_request, _, _} -> flush()
    after 0 -> ok
    end.

observed() ->
    receive
        {fixture_request, _, Info} -> Info
    after 3000 -> error(no_request)
    end.

options(normal, _) ->
    #{};
options(raw, M) ->
    #{response_mode => {raw, M}};
options(body, M) ->
    #{response_mode => {body, M}}.

cases(C) ->
    B = encoded(obj()),
    Speech = read(C, "speech.wav"),
    Audio = #{file => {<<"test.wav">>, <<"audio">>, <<"audio/wav">>}, model => <<"fixture">>},
    [
        {openai_audio_speech, create,
            [#{input => <<"Hello">>, model => <<"fixture">>, voice => <<"coral">>}], binary,
            <<"/v1/audio/speech">>, <<"POST">>, Speech, <<"audio/wav">>},
        {openai_audio_transcriptions, create, [Audio], transcription,
            <<"/v1/audio/transcriptions">>, <<"POST">>, read(C, "03-transcription.json"),
            <<"application/json">>},
        {openai_audio_translations, create, [Audio], translation, <<"/v1/audio/translations">>,
            <<"POST">>, <<"{\"text\":\"Hello\"}">>, <<"application/json">>},
        {openai_audio_voice_consents, create,
            [#{language => <<"en">>, name => <<"fixture">>, recording => <<"audio">>}],
            voice_consent, <<"/v1/audio/voice_consents">>, <<"POST">>, B, <<"application/json">>},
        {openai_audio_voice_consents, retrieve, [<<"fixture">>], voice_consent,
            <<"/v1/audio/voice_consents/fixture">>, <<"GET">>, B, <<"application/json">>},
        {openai_audio_voice_consents, update, [<<"fixture">>, #{name => <<"new">>}], voice_consent,
            <<"/v1/audio/voice_consents/fixture">>, <<"POST">>, B, <<"application/json">>},
        {openai_audio_voice_consents, delete, [<<"fixture">>], voice_consent_deleted,
            <<"/v1/audio/voice_consents/fixture">>, <<"DELETE">>, B, <<"application/json">>},
        {openai_audio_voice_consents, list, [#{}], page, <<"/v1/audio/voice_consents">>, <<"GET">>,
            encoded(#{data => [obj()], has_more => false}), <<"application/json">>},
        {openai_audio_voices, create,
            [#{name => <<"fixture">>, type => <<"prompt">>, prompt => <<"A soft voice">>}], voice,
            <<"/v1/audio/voices">>, <<"POST">>, B, <<"application/json">>},
        {openai_audio_voices, delete, [<<"fixture">>], voice_deleted,
            <<"/v1/audio/voices/fixture">>, <<"DELETE">>, B, <<"application/json">>},
        {openai_images, create_variation, [#{image => <<"image">>}], images_response,
            <<"/v1/images/variations">>, <<"POST">>, read(C, "06-image.json"),
            <<"application/json">>},
        {openai_images, generate, [#{prompt => <<"blue">>}], images_response,
            <<"/v1/images/generations">>, <<"POST">>, read(C, "06-image.json"),
            <<"application/json">>},
        {openai_images, edit, [#{prompt => <<"green">>, image => <<"image">>}], images_response,
            <<"/v1/images/edits">>, <<"POST">>, read(C, "08-image-edit.json"),
            <<"application/json">>},
        {openai_uploads, create,
            [
                #{
                    bytes => 3,
                    filename => <<"fixture">>,
                    mime_type => <<"text/plain">>,
                    purpose => <<"batch">>
                }
            ],
            upload, <<"/v1/uploads">>, <<"POST">>, read(C, "10-upload.json"),
            <<"application/json">>},
        {openai_uploads, complete, [<<"fixture">>, #{part_ids => [<<"part">>]}], upload,
            <<"/v1/uploads/fixture/complete">>, <<"POST">>, B, <<"application/json">>},
        {openai_uploads, cancel, [<<"fixture">>], upload, <<"/v1/uploads/fixture/cancel">>,
            <<"POST">>, B, <<"application/json">>},
        {openai_uploads_parts, create, [<<"fixture">>, #{data => <<"bytes">>}], upload_part,
            <<"/v1/uploads/fixture/parts">>, <<"POST">>, read(C, "11-part.json"),
            <<"application/json">>},
        {openai_videos, create, [#{prompt => <<"blue">>}], video, <<"/v1/videos">>, <<"POST">>, B,
            <<"application/json">>},
        {openai_videos, retrieve, [<<"fixture">>], video, <<"/v1/videos/fixture">>, <<"GET">>, B,
            <<"application/json">>},
        {openai_videos, delete, [<<"fixture">>], video_delete_response, <<"/v1/videos/fixture">>,
            <<"DELETE">>, B, <<"application/json">>},
        {openai_videos, list, [#{}], page, <<"/v1/videos">>, <<"GET">>,
            encoded(#{data => [obj()], has_more => false}), <<"application/json">>},
        {openai_videos, download_content, [<<"fixture">>], binary, <<"/v1/videos/fixture/content">>,
            <<"GET">>, <<"movie">>, <<"video/mp4">>},
        {openai_videos, create_character, [#{name => <<"fixture">>, video => <<"movie">>}],
            video_create_character_response, <<"/v1/videos/characters">>, <<"POST">>, B,
            <<"application/json">>},
        {openai_videos, get_character, [<<"fixture">>], video_get_character_response,
            <<"/v1/videos/characters/fixture">>, <<"GET">>, B, <<"application/json">>},
        {openai_videos, remix, [<<"fixture">>, #{prompt => <<"blue">>}], video,
            <<"/v1/videos/fixture/remix">>, <<"POST">>, B, <<"application/json">>},
        {openai_videos, edit, [#{prompt => <<"blue">>, video => #{id => <<"fixture">>}}], video,
            <<"/v1/videos/edits">>, <<"POST">>, B, <<"application/json">>},
        {openai_videos, extend,
            [#{prompt => <<"blue">>, seconds => <<"4">>, video => #{id => <<"fixture">>}}], video,
            <<"/v1/videos/extensions">>, <<"POST">>, B, <<"application/json">>}
    ].

value(R, page) ->
    openai_page:to_map(R);
value(B, binary) ->
    B;
value(R, _) ->
    openai_response:to_map(R).

unwrap(R, normal, _) ->
    R;
unwrap(R, raw, _) ->
    {ok, V} = openai_response:parse(R),
    ?assertEqual({ok, V}, openai_response:parse(R)),
    ?assertEqual(<<"req_media">>, openai_response:request_id(R)),
    V;
unwrap(R, body, _) ->
    {ok, V} = openai_body:parse(R),
    ?assertEqual({ok, V}, openai_body:parse(R)),
    ok = openai_body:close(R),
    ok = openai_body:release(R),
    V.

methods(Cfg) ->
    lists:foreach(
        fun({M, F, A, Mode, Path, Verb, B, Type}) ->
            lists:foreach(
                fun(Kind) ->
                    with(#{Path => [step(B, Type, Verb, 200)]}, fun(C) ->
                        {ok, R} = apply(M, F, [C | A] ++ [options(Kind, Mode)]),
                        V = unwrap(R, Kind, Mode),
                        _ = observed(),
                        Before = value(V, Mode),
                        cleanup(C),
                        ?assertEqual(Before, value(V, Mode)),
                        case Kind of
                            raw ->
                                {ok, After} = openai_response:parse(R),
                                ?assertEqual(Before, value(After, Mode)),
                                ?assertEqual(B, openai_response:body(R));
                            _ ->
                                ok
                        end
                    end)
                end,
                [normal, raw, body]
            )
        end,
        cases(Cfg)
    ).

errors(Cfg) ->
    lists:foreach(
        fun({M, F, A, Mode, Path, Verb, _, _}) ->
            lists:foreach(
                fun(Kind) ->
                    B = <<"{\"error\":{\"message\":\"denied\",\"code\":{\"nested\":false}}}">>,
                    with(#{Path => [step(B, <<"application/json">>, Verb, 401)]}, fun(C) ->
                        ?assertMatch(
                            {error, #{kind := authentication_error, status := 401, raw_body := B}},
                            apply(M, F, [C | A] ++ [options(Kind, Mode)])
                        ),
                        _ = observed()
                    end)
                end,
                [normal, raw, body]
            )
        end,
        cases(Cfg)
    ).

formats(_) ->
    lists:foreach(
        fun({M, Format, Mode, B, Type}) ->
            with(#{<<"/v1/audio/transcriptions">> => [step(B, Type, <<"POST">>, 200)]}, fun(C) ->
                P = #{file => <<"audio">>, model => <<"fixture">>, response_format => Format},
                {ok, R} = M:create(C, P, options(raw, Mode)),
                {ok, V} = openai_response:parse(R),
                _ = observed(),
                case Mode of
                    text -> ?assertEqual(<<"hello">>, V);
                    _ -> ?assertMatch(#{}, openai_response:to_map(V))
                end
            end)
        end,
        [
            {openai_audio_transcriptions, F, Mode, B, T}
         || {F, Mode, B, T} <- [
                {<<"text">>, text, <<"hello">>, <<"text/plain">>},
                {<<"srt">>, text, <<"hello">>, <<"text/plain">>},
                {<<"vtt">>, text, <<"hello">>, <<"text/plain">>},
                {<<"verbose_json">>, transcription_verbose, <<"{\"text\":\"hello\"}">>,
                    <<"application/json">>},
                {<<"diarized_json">>, transcription_diarized, <<"{\"text\":\"hello\"}">>,
                    <<"application/json">>},
                {<<"future">>, transcription, <<"{\"text\":\"hello\"}">>, <<"application/json">>}
            ]
        ]
    ).

sse(Events) ->
    iolist_to_binary([[<<"data: ">>, encoded(E), <<"\n\n">>] || E <- Events]).

streaming(Cfg) ->
    lists:foreach(
        fun({M, F, P, Mode, Path, Fixture}) ->
            Events = j(Cfg, Fixture),
            Bytes = sse(Events),
            lists:foreach(
                fun(Kind) ->
                    with(#{Path => [step(Bytes, <<"text/event-stream">>, <<"POST">>, 200)]}, fun(C) ->
                        {ok, R} = apply(M, F, [C, P, options(Kind, Mode)]),
                        S =
                            case Kind of
                                normal ->
                                    R;
                                raw ->
                                    {ok, V} = openai_response:parse(R),
                                    ?assertEqual({ok, V}, openai_response:parse(R)),
                                    V;
                                body ->
                                    {ok, V} = openai_body:parse(R),
                                    ?assertEqual({ok, V}, openai_body:parse(R)),
                                    V
                            end,
                        try
                            lists:foreach(
                                fun(E) ->
                                    {ok, V0} = openai_stream:next(S),
                                    ?assertEqual(E, openai_response:to_map(V0))
                                end,
                                Events
                            ),
                            ?assertEqual(eos, openai_stream:next(S))
                        after
                            ok = openai_stream:close(S),
                            case Kind of
                                body -> ok = openai_body:release(R);
                                _ -> ok
                            end
                        end,
                        _ = observed()
                    end)
                end,
                [normal, raw, body]
            )
        end,
        [
            {openai_audio_transcriptions, create,
                #{file => <<"audio">>, model => <<"fixture">>, stream => true}, transcription_event,
                <<"/v1/audio/transcriptions">>, "04-transcription-sse.json"},
            {openai_images, generate, #{prompt => <<"blue">>, stream => true}, image_gen_event,
                <<"/v1/images/generations">>, "07-image-sse.json"},
            {openai_images, edit, #{prompt => <<"green">>, image => <<"image">>, stream => true},
                image_edit_event, <<"/v1/images/edits">>, "09-image-edit-sse.json"}
        ]
    ).

model_vectors(Cfg) ->
    lists:foreach(
        fun(
            #{
                <<"mode">> := Mode,
                <<"input">> := D,
                <<"options">> := Options,
                <<"expected">> := Expected
            } = Vector
        ) ->
            M = binary_to_existing_atom(Mode),
            O = #{
                mode => binary_to_existing_atom(maps:get(<<"mode">>, Options)),
                exclude_unset => maps:get(<<"exclude_unset">>, Options)
            },
            {ok, R} = openai_response:construct(D, M),
            ?assertEqual({Vector, Expected}, {Vector, openai_response:to_map(R, O)}),
            Bytes = openai_response:to_json(R, maps:remove(mode, O)),
            ?assertEqual(Expected, json:decode(Bytes))
        end,
        j(Cfg, "models.json") ++ j(Cfg, "nested-models.json")
    ).

parameters(_) ->
    with(#{<<"/v1/images/edits">> => [step(encoded(obj()), <<"POST">>)]}, fun(C) ->
        {ok, _} = openai_images:edit(
            C,
            #{prompt => <<"old">>, image => [<<"one">>, <<"two">>], svg => #{model => <<"auto">>}},
            #{
                extra_body => #{prompt => <<"new">>},
                extra_query => #{<<"q">> => 1},
                extra_headers => [{<<"X-Test">>, <<"yes">>}]
            }
        ),
        #{body := B, query := Q, headers := H} = observed(),
        ?assertNotEqual(nomatch, binary:match(B, <<"image[]">>)),
        ?assertNotEqual(nomatch, binary:match(B, <<"new">>)),
        ?assertEqual(<<"q=1">>, Q),
        ?assertEqual(<<"yes">>, maps:get(<<"x-test">>, H))
    end),
    with(#{<<"/v1/videos/a%2Fb">> => [step(encoded(obj()), <<"GET">>)]}, fun(C) ->
        {ok, _} = openai_videos:retrieve(C, <<"a/b">>),
        _ = observed()
    end),
    with(#{<<"/v1/audio/transcriptions">> => [step(<<"{}">>, <<"POST">>)]}, fun(C) ->
        {ok, _} = openai_audio_transcriptions:create(C, #{
            file => <<"a">>,
            model => <<"m">>,
            chunking_strategy => #{
                type => <<"server_vad">>, threshold => omit, prefix_padding_ms => null
            }
        }),
        #{body := B} = observed(),
        ?assertEqual(nomatch, binary:match(B, <<"chunking_strategy[threshold]">>)),
        ?assertNotEqual(nomatch, binary:match(B, <<"chunking_strategy[type]">>))
    end).

limits(Cfg) ->
    lists:foreach(
        fun({M, F, A, Mode, _, _, _, _}) ->
            lists:foreach(
                fun(Kind) ->
                    with(#{}, fun(C) ->
                        Count = atomics:new(1, []),
                        {ok, Derived} = openai:copy(C, #{
                            api_key => fun() ->
                                atomics:add(Count, 1, 1),
                                <<"private">>
                            end
                        }),
                        lists:foreach(
                            fun(L) ->
                                ?assertMatch(
                                    {error, #{kind := invalid_argument}},
                                    apply(
                                        M,
                                        F,
                                        [Derived | A] ++ [(options(Kind, Mode))#{body_limits => L}]
                                    )
                                )
                            end,
                            [#{decoded_bytes => -1}, #{unknown => 0}, #{raw_bytes => <<"0">>}]
                        ),
                        ?assertEqual(0, atomics:get(Count, 1))
                    end)
                end,
                [normal, raw, body]
            )
        end,
        cases(Cfg)
    ).

pages(_) ->
    lists:foreach(
        fun({M, Path}) ->
            First = encoded(#{data => [#{id => <<"one">>}], has_more => true, last_id => <<"one">>}),
            Last = encoded(#{data => [#{id => <<"two">>}], has_more => false, last_id => <<"two">>}),
            with(#{Path => [step(First, <<"GET">>), step(Last, <<"GET">>)]}, fun(C) ->
                {ok, P} = M:list(C, #{limit => 1}, #{extra_query => #{<<"custom">> => <<"yes">>}}),
                _ = observed(),
                ?assert(openai_page:has_next_page(P)),
                [V] = openai_page:items(P),
                ?assertEqual(<<"one">>, maps:get(<<"id">>, openai_response:to_map(V))),
                receive
                    {fixture_request, _, _} -> error(prefetched)
                after 0 -> ok
                end,
                {ok, Next} = openai_page:get_next_page(P),
                #{query := Q} = observed(),
                ?assertNotEqual(nomatch, binary:match(Q, <<"after=one">>)),
                ?assertNotEqual(nomatch, binary:match(Q, <<"custom=yes">>)),
                ?assertNot(openai_page:has_next_page(Next))
            end)
        end,
        [
            {openai_audio_voice_consents, <<"/v1/audio/voice_consents">>},
            {openai_videos, <<"/v1/videos">>}
        ]
    ).

chunked(_) ->
    lists:foreach(
        fun(Size) ->
            Parts =
                case Size of
                    0 -> [];
                    2 -> [<<"ab">>, <<"c">>];
                    _ -> [<<"abc">>]
                end,
            Steps = [step(encoded(#{id => <<"fixture">>}), <<"POST">>) || _ <- Parts],
            with(
                #{
                    <<"/v1/uploads">> => [step(encoded(#{id => <<"fixture">>}), <<"POST">>)],
                    <<"/v1/uploads/fixture/parts">> => Steps,
                    <<"/v1/uploads/fixture/complete">> => [
                        step(encoded(#{id => <<"fixture">>, status => <<"completed">>}), <<"POST">>)
                    ]
                },
                fun(C) ->
                    {ok, R} = openai_uploads:upload_file_chunked(C, #{
                        file => <<"abc">>,
                        filename => <<"fixture">>,
                        bytes => 3,
                        mime_type => <<"text/plain">>,
                        purpose => <<"batch">>,
                        part_size => Size
                    }),
                    ?assertEqual(
                        <<"completed">>, maps:get(<<"status">>, openai_response:to_map(R))
                    ),
                    _ = observed(),
                    lists:foreach(
                        fun(B) ->
                            #{body := Wire} = observed(),
                            ?assertNotEqual(nomatch, binary:match(Wire, B))
                        end,
                        Parts
                    ),
                    #{body := Complete} = observed(),
                    ?assertEqual(
                        length(Parts), length(maps:get(<<"part_ids">>, json:decode(Complete)))
                    )
                end
            )
        end,
        [0, -1, -2, 2, 67108864]
    ).

chunk_failure(_) ->
    with(
        #{
            <<"/v1/uploads">> => [step(encoded(#{id => <<"fixture">>}), <<"POST">>)],
            <<"/v1/uploads/fixture/parts">> => [
                step(
                    <<"{\"error\":{\"message\":\"failed\"}}">>,
                    <<"application/json">>,
                    <<"POST">>,
                    400
                )
            ]
        },
        fun(C) ->
            ?assertMatch(
                {error, #{status := 400}},
                openai_uploads:upload_file_chunked(
                    C,
                    #{
                        file => <<"abc">>,
                        filename => <<"fixture">>,
                        bytes => 3,
                        mime_type => <<"text/plain">>,
                        purpose => <<"batch">>
                    }
                )
            ),
            _ = observed(),
            _ = observed(),
            receive
                {fixture_request, _, _} -> error(unexpected_complete_or_cancel)
            after 0 -> ok
            end
        end
    ).

video_poll(_) ->
    First = (step(encoded(#{id => <<"fixture">>, status => <<"queued">>}), <<"GET">>))#{
        response => #{
            status => 200,
            headers => #{
                <<"content-type">> => <<"application/json">>, <<"openai-poll-after-ms">> => <<"0">>
            },
            body => encoded(#{id => <<"fixture">>, status => <<"queued">>})
        }
    },
    with(
        #{
            <<"/v1/videos/fixture">> => [
                First, step(encoded(#{id => <<"fixture">>, status => <<"failed">>}), <<"GET">>)
            ]
        },
        fun(C) ->
            {ok, R} = openai_videos:poll(C, <<"fixture">>),
            ?assertEqual(<<"failed">>, maps:get(<<"status">>, openai_response:to_map(R))),
            _ = observed(),
            #{headers := H} = observed(),
            ?assertEqual(false, maps:is_key(<<"x-stainless-custom-poll-interval">>, H))
        end
    ).

poll_close(_) ->
    with(
        #{
            <<"/v1/videos/fixture">> => [
                step(encoded(#{id => <<"fixture">>, status => <<"queued">>}), <<"GET">>)
            ]
        },
        fun(C) ->
            Parent = self(),
            {P, M} = spawn_monitor(fun() ->
                Parent !
                    {result, openai_videos:poll(C, <<"fixture">>, #{poll_interval_ms => 120000})}
            end),
            _ = observed(),
            cleanup(C),
            receive
                {result, {error, #{kind := closed}}} -> ok
            after 3000 -> error(poll_not_interrupted)
            end,
            receive
                {'DOWN', M, process, P, normal} -> ok
            after 1000 -> error(poll_not_down)
            end
        end
    ).

invalid(_) ->
    with(#{}, fun(C) ->
        lists:foreach(
            fun(Mode) ->
                ?assertMatch(
                    {error, #{kind := invalid_argument}},
                    openai_uploads:upload_file_chunked(
                        C,
                        #{
                            file => <<"x">>,
                            filename => <<"x.txt">>,
                            bytes => 1,
                            mime_type => <<"text/plain">>,
                            purpose => <<"batch">>
                        },
                        #{response_mode => Mode}
                    )
                ),
                ?assertMatch(
                    {error, #{kind := invalid_argument}},
                    openai_videos:create_and_poll(C, #{prompt => <<"x">>}, #{response_mode => Mode})
                )
            end,
            [{raw, upload}, {body, upload}]
        ),
        ?assertMatch({error, #{kind := invalid_argument}}, openai_audio_speech:create(C, #{})),
        ?assertMatch({error, #{kind := invalid_argument}}, openai_videos:retrieve(C, <<>>)),
        ?assertMatch(
            {error, #{kind := invalid_argument}},
            openai_images:generate(C, #{prompt => <<"x">>, <<"prompt">> => <<"y">>})
        ),
        ?assertMatch(
            {error, #{kind := invalid_argument}},
            openai_uploads:upload_file_chunked(C, #{
                file => <<"x">>, mime_type => <<"text/plain">>, purpose => <<"batch">>
            })
        )
    end).

retries(_) ->
    B = encoded(obj()),
    with(
        #{
            <<"/v1/images/generations">> => [
                step(<<"{}">>, <<"application/json">>, <<"POST">>, 500), step(B, <<"POST">>)
            ]
        },
        fun(C) ->
            {ok, _} = openai_images:generate(C, #{prompt => <<"x">>}, #{max_retries => 1}),
            _ = observed(),
            _ = observed()
        end
    ).

stream_errors(_) ->
    lists:foreach(
        fun(B) ->
            with(
                #{
                    <<"/v1/images/generations">> => [
                        step(B, <<"text/event-stream">>, <<"POST">>, 200),
                        step(encoded(obj()), <<"POST">>)
                    ]
                },
                fun(C) ->
                    {ok, S} = openai_images:generate(C, #{prompt => <<"x">>, stream => true}),
                    ?assertMatch({error, _}, openai_stream:next(S)),
                    ok = openai_stream:close(S),
                    _ = observed(),
                    {ok, _} = openai_images:generate(C, #{prompt => <<"neighbor">>}),
                    _ = observed()
                end
            )
        end,
        [<<"data: {bad}\n\n">>, <<"data: ", 255>>]
    ),
    lists:foreach(
        fun(V) ->
            with(
                #{
                    <<"/v1/images/generations">> => [
                        step(sse([V]), <<"text/event-stream">>, <<"POST">>, 200)
                    ]
                },
                fun(C) ->
                    {ok, S} = openai_images:generate(C, #{prompt => <<"scalar">>, stream => true}),
                    ?assertEqual({ok, V}, openai_stream:next(S)),
                    ?assertEqual(eos, openai_stream:next(S)),
                    ok = openai_stream:close(S)
                end
            )
        end,
        [null, 1, <<"future">>]
    ).

large_gzip(_) ->
    Data = #{
        <<"created">> => 0, <<"data">> => [#{<<"b64_json">> => binary:copy(<<"a">>, 2097152)}]
    },
    Bytes = encoded(Data),
    Gzip = zlib:gzip(Bytes),
    lists:foreach(
        fun(Kind) ->
            Step = #{
                response => #{
                    status => 200,
                    headers => #{
                        <<"content-type">> => <<"application/json">>,
                        <<"content-encoding">> => <<"gzip">>,
                        <<"x-request-id">> => <<"req_media">>
                    },
                    body => Gzip
                }
            },
            with(#{<<"/v1/images/generations">> => [Step, step(encoded(obj()), <<"POST">>)]}, fun(
                C
            ) ->
                O =
                    case Kind of
                        header ->
                            #{extra_headers => [{<<"X-Stainless-Raw-Response">>, <<"true">>}]};
                        _ ->
                            options(Kind, images_response)
                    end,
                {ok, R} = openai_images:generate(C, #{prompt => <<"large">>}, O),
                V =
                    case Kind of
                        header ->
                            {ok, V0} = openai_response:parse(R),
                            ?assertEqual(Gzip, openai_response:body(R)),
                            V0;
                        _ ->
                            unwrap(R, Kind, images_response)
                    end,
                ?assertEqual(Data, openai_response:to_map(V)),
                _ = observed(),
                {ok, _} = openai_images:generate(C, #{prompt => <<"neighbor">>}),
                _ = observed()
            end)
        end,
        [normal, raw, body, header]
    ),
    lists:foreach(
        fun(Kind) ->
            with(
                #{
                    <<"/v1/images/generations">> => [
                        #{
                            response => #{
                                status => 200,
                                headers => #{
                                    <<"content-type">> => <<"application/json">>,
                                    <<"content-encoding">> => <<"gzip">>
                                },
                                body => Gzip
                            }
                        }
                    ]
                },
                fun(C) ->
                    O = (options(Kind, images_response))#{body_limits => #{decoded_bytes => 0}},
                    case openai_images:generate(C, #{prompt => <<"bounded">>}, O) of
                        {ok, B} ->
                            ?assertMatch({error, #{kind := body_too_large}}, openai_body:parse(B)),
                            ok = openai_body:release(B);
                        E ->
                            ?assertMatch({error, #{kind := body_too_large}}, E)
                    end,
                    _ = observed()
                end
            )
        end,
        [normal, raw, body]
    ).

replay(_) ->
    Redirect = #{
        response => #{
            status => 307, headers => #{<<"location">> => <<"/v1/images/target">>}, body => <<>>
        }
    },
    lists:foreach(
        fun(Source) ->
            with(
                #{
                    <<"/v1/images/edits">> => [Redirect],
                    <<"/v1/images/target">> => [step(encoded(obj()), <<"POST">>)]
                },
                fun(C) ->
                    {ok, _} = openai_images:edit(C, #{prompt => <<"replay">>, image => Source}),
                    #{body := B1} = observed(),
                    #{body := B2} = observed(),
                    ?assertEqual(B1, B2)
                end
            )
        end,
        [<<"image">>]
    ).

path_chunks(Cfg) ->
    Path = filename:join(proplists:get_value(priv_dir, Cfg), "parts.bin"),
    ok = file:write_file(Path, <<"abc">>),
    try
        with(
            #{
                <<"/v1/uploads">> => [step(encoded(#{id => <<"fixture">>}), <<"POST">>)],
                <<"/v1/uploads/fixture/parts">> => [
                    step(encoded(#{id => <<"one">>}), <<"POST">>),
                    step(encoded(#{id => <<"two">>}), <<"POST">>)
                ],
                <<"/v1/uploads/fixture/complete">> => [
                    step(encoded(#{id => <<"fixture">>, status => <<"completed">>}), <<"POST">>)
                ]
            },
            fun(C) ->
                {ok, _} = openai_uploads:upload_file_chunked(C, #{
                    file => {file, Path},
                    mime_type => <<"text/plain">>,
                    purpose => <<"batch">>,
                    part_size => 2
                }),
                #{body := Meta} = observed(),
                #{<<"bytes">> := 3, <<"filename">> := <<"parts.bin">>} = json:decode(Meta),
                _ = observed(),
                _ = observed(),
                #{body := Complete} = observed(),
                ?assertEqual(
                    [<<"one">>, <<"two">>], maps:get(<<"part_ids">>, json:decode(Complete))
                ),
                {ok, F} = file:open(Path, [append, binary]),
                ok = file:close(F)
            end
        )
    after
        ok = file:delete(Path)
    end.

create_poll(_) ->
    with(
        #{
            <<"/v1/videos">> => [step(encoded(#{id => <<"fixture">>}), <<"POST">>)],
            <<"/v1/videos/fixture">> => [
                step(encoded(#{id => <<"fixture">>, status => <<"completed">>}), <<"GET">>)
            ]
        },
        fun(C) ->
            {ok, _} = openai_videos:create_and_poll(
                C, #{prompt => <<"fixture">>, poll_interval_ms => 0}, #{
                    extra_headers => [{<<"X-Create-Only">>, <<"yes">>}]
                }
            ),
            #{headers := H1} = observed(),
            #{headers := H2} = observed(),
            ?assert(maps:is_key(<<"x-create-only">>, H1)),
            ?assertNot(maps:is_key(<<"x-create-only">>, H2))
        end
    ).

nonreplay(_) ->
    Parent = self(),
    P = #{
        open => fun() ->
            {ok, 0}
        end,
        next => fun
            (0, _) ->
                {ok, <<"image">>, 1};
            (1, _) ->
                {eof, 1}
        end,
        close => fun(_) ->
            Parent ! producer_closed,
            ok
        end,
        length => 5
    },
    Redirect = #{
        response => #{
            status => 307, headers => #{<<"location">> => <<"/v1/images/target">>}, body => <<>>
        }
    },
    with(#{<<"/v1/images/edits">> => [Redirect]}, fun(C) ->
        ?assertMatch(
            {error, _}, openai_images:edit(C, #{prompt => <<"x">>, image => {producer, P}})
        ),
        _ = observed(),
        receive
            producer_closed -> ok
        after 2000 -> error(source_not_closed)
        end,
        receive
            {fixture_request, _, _} -> error(replayed_nonrepeatable)
        after 0 -> ok
        end
    end).

lifecycle(_) ->
    lists:foreach(
        fun(Action) ->
            F = openai_https_fixture:start(#{controlled_media => true, observer => self()}),
            {ok, C} = openai:new(#{
                api_key => <<"fake">>,
                base_url => <<(maps:get(url, F))/binary, "v1">>,
                tls => #{cacerts => maps:get(cacerts, F)},
                trust_env => false,
                timeout => null,
                total_timeout_ms => null
            }),
            Parent = self(),
            {Owner, OM} = spawn_monitor(fun() ->
                {ok, B} = openai_audio_speech:create(
                    C, #{input => <<"x">>, model => <<"fixture">>, voice => <<"coral">>}, #{
                        response_mode => {body, binary}
                    }
                ),
                Parent ! opened,
                Parent ! {reading, self()},
                R = openai_body:read(B),
                _ = openai_body:release(B),
                Parent ! {read_result, R}
            end),
            try
                H =
                    receive
                        {fixture_stream, H0} -> H0
                    after 3000 -> error(no_stream)
                    end,
                receive
                    opened -> ok
                after 3000 -> error(no_headers)
                end,
                Ref = make_ref(),
                H ! {barrier, Ref, self()},
                receive
                    {fixture_waiting, H, Ref} -> ok
                after 2000 -> error(no_barrier)
                end,
                Ps = media_resources(),
                Ms = [{P, monitor(process, P)} || P <- Ps],
                case Action of
                    owner ->
                        exit(Owner, kill);
                    client ->
                        {ok, CP, _, _} = openai_client:http_target(C),
                        CM = monitor(process, CP),
                        case openai:close(C) of
                            ok ->
                                ok;
                            {error, #{
                                kind := timeout, phase := termination, close_state := closing
                            }} ->
                                ok
                        end,
                        receive
                            {'DOWN', CM, process, CP, _} -> ok
                        after 3000 -> error(client_cleanup_unconfirmed)
                        end;
                    application ->
                        ok = application:stop(openai)
                end,
                receive
                    {'DOWN', OM, process, Owner, _} -> ok
                after 4000 -> error(owner_not_done)
                end,
                lists:foreach(
                    fun({P, M}) ->
                        receive
                            {'DOWN', M, process, P, _} -> ok
                        after 4000 -> error(resource_not_done)
                        end
                    end,
                    Ms
                ),
                case Action of
                    owner -> {ok, _} = openai:get(C, <<"/echo">>, #{response_mode => json});
                    application -> {ok, _} = application:ensure_all_started(openai);
                    _ -> ok
                end
            after
                exit(Owner, kill),
                _ = openai:close(C),
                ok = openai_https_fixture:stop(F),
                flush(),
                flush_lifecycle()
            end
        end,
        [owner, client, application]
    ).

media_resources() ->
    [
        P
     || P <- processes(),
        lists:member(initial(P), [
            openai_body, openai_body_cursor, openai_http, openai_connection_worker, gun
        ])
    ].

initial(P) ->
    try proc_lib:initial_call(P) of
        {M, _, _} -> M;
        _ -> undefined
    catch
        _:_ -> undefined
    end.

flush_lifecycle() ->
    receive
        opened -> flush_lifecycle();
        {reading, _} -> flush_lifecycle();
        {read_result, _} -> flush_lifecycle();
        {fixture_stream, _} -> flush_lifecycle()
    after 0 -> ok
    end.

wire_vectors(Cfg) ->
    lists:foreach(
        fun(
            #{
                <<"module">> := Module,
                <<"method">> := Method,
                <<"params">> := P0,
                <<"args">> := A0,
                <<"wire">> := Expected
            } = Vector
        ) ->
            M = binary_to_existing_atom(Module),
            F = binary_to_existing_atom(Method),
            P1 = wire_values(P0),
            A1 = wire_values(A0),
            {IDs, P} =
                case A1 of
                    [] ->
                        case
                            [
                                {K, V}
                             || {K, V} <- maps:to_list(P1),
                                lists:member(K, [
                                    <<"consent_id">>,
                                    <<"voice_id">>,
                                    <<"video_id">>,
                                    <<"character_id">>,
                                    <<"upload_id">>
                                ])
                            ]
                        of
                            [{K, V}] -> {[V], maps:remove(K, P1)};
                            [] -> {[], P1}
                        end;
                    _ ->
                        {A1, P1}
                end,
            Args =
                case {IDs, map_size(P)} of
                    {[], _} -> [P];
                    {_, 0} -> IDs;
                    _ -> IDs ++ [P]
                end,
            Mode = wire_mode(M, F, P),
            Path = maps:get(<<"path">>, Expected),
            Verb = maps:get(<<"method">>, Expected),
            with(#{Path => [step(<<"{}">>, <<"application/json">>, Verb, 200)]}, fun(C) ->
                CallArgs =
                    case {M, F} of
                        {openai_videos, download_content} ->
                            [C | IDs] ++
                                [
                                    #{
                                        variant => maps:get(<<"variant">>, P, omit),
                                        response_mode => {raw, Mode}
                                    }
                                ];
                        _ ->
                            [C | Args] ++ [#{response_mode => {raw, Mode}}]
                    end,
                {ok, R} = apply(M, F, CallArgs),
                case lists:member(Mode, [transcription_event, image_gen_event, image_edit_event]) of
                    true -> ok = openai_response:close_stream_cursor(R);
                    false -> ok
                end,
                #{body := Body, headers := H, query := Query} = observed(),
                Actual =
                    case maps:get(<<"multipart">>, Expected) of
                        true ->
                            {_, _, Params} = cow_http_hd:parse_content_type(
                                maps:get(<<"content-type">>, H)
                            ),
                            wire_parts(Body, proplists:get_value(<<"boundary">>, Params), []);
                        false ->
                            case Body of
                                <<>> -> <<>>;
                                _ -> json:decode(Body)
                            end
                    end,
                EB = maps:get(<<"body">>, Expected),
                ExpectedBody =
                    case maps:get(<<"multipart">>, Expected) of
                        true -> lists:sort(EB);
                        false -> EB
                    end,
                ?assertEqual({Vector, ExpectedBody}, {Vector, Actual}),
                ?assertEqual(maps:get(<<"query">>, Expected), Query),
                ?assertEqual(maps:get(<<"accept">>, Expected), maps:get(<<"accept">>, H))
            end)
        end,
        j(Cfg, "wire.json")
    ).

wire_values(#{<<"$file_hex">> := H}) ->
    binary:decode_hex(string:uppercase(H));
wire_values(M) when is_map(M) ->
    maps:map(
        fun(_, V) ->
            wire_values(V)
        end,
        M
    );
wire_values(L) when is_list(L) ->
    [wire_values(V) || V <- L];
wire_values(V) ->
    V.

wire_parts(B, Boundary, Acc) ->
    case cow_multipart:parse_headers(B, Boundary) of
        {done, _} ->
            lists:sort(Acc);
        {ok, H, Rest} ->
            {done, Content, Next} = cow_multipart:parse_body(Rest, Boundary),
            {_, Params} = cow_multipart:parse_content_disposition(
                proplists:get_value(<<"content-disposition">>, H)
            ),
            Part = #{
                <<"name">> => proplists:get_value(<<"name">>, Params),
                <<"filename">> => proplists:get_value(<<"filename">>, Params, null),
                <<"content_type">> => proplists:get_value(<<"content-type">>, H, null),
                <<"hex">> => string:lowercase(binary:encode_hex(Content))
            },
            wire_parts(Next, Boundary, [Part | Acc])
    end.

scoped_media_casts(_) ->
    Text = binary:copy(<<"x">>, 1048577),
    %% Resource casts stay finite: materialization must not add generic JSON
    %% casts that were not accepted by this resource's format-specific contract.
    with(#{}, fun(C) ->
        Parent = self(),
        {ok, Derived} = openai:with_options(C, #{
            api_key => fun() ->
                Parent ! unexpected_callback,
                <<"fake">>
            end
        }),
        lists:foreach(
            fun(Kind) ->
                O =
                    case Kind of
                        normal ->
                            #{response_mode => json};
                        header ->
                            #{
                                response_mode => json,
                                extra_headers => [{<<"X-Stainless-Raw-Response">>, <<"true">>}]
                            };
                        _ ->
                            options(Kind, json)
                    end,
                ?assertMatch(
                    {error, #{kind := invalid_argument}},
                    openai_audio_transcriptions:create(
                        Derived,
                        #{
                            file => <<"audio">>,
                            model => <<"fixture">>,
                            response_format => <<"text">>
                        },
                        O
                    )
                )
            end,
            [normal, raw, header, body]
        ),
        receive
            unexpected_callback -> error(unexpected_credential_callback)
        after 0 -> ok
        end,
        receive
            {fixture_request, _, _} -> error(unexpected_http)
        after 0 -> ok
        end,
        cleanup(Derived)
    end),
    %% Media dispatch must not silently remove the existing generic buffered cap.
    with(
        #{
            <<"/v1/generic">> => [
                step(Text, <<"text/plain">>, <<"GET">>, 200),
                step(<<"ok">>, <<"text/plain">>, <<"GET">>, 200)
            ]
        },
        fun(C) ->
            ?assertMatch(
                {error, #{kind := body_too_large}},
                openai:get(C, <<"/generic">>, #{response_mode => text})
            ),
            _ = observed(),
            ?assertEqual({ok, <<"ok">>}, openai:get(C, <<"/generic">>, #{response_mode => text})),
            _ = observed(),
            cleanup(C)
        end
    ).

audio_text_limits(_) ->
    lists:foreach(
        fun({Module, Format, Kind, Encoding}) ->
            Path =
                case Module of
                    openai_audio_transcriptions -> <<"/v1/audio/transcriptions">>;
                    openai_audio_translations -> <<"/v1/audio/translations">>
                end,
            Text = binary:copy(<<"x">>, 1048577),
            Entity =
                case Encoding of
                    gzip -> zlib:gzip(Text);
                    plain -> Text
                end,
            Headers = #{
                <<"content-type">> => <<"text/plain;charset=utf-8">>,
                <<"x-request-id">> => <<"req_text">>
            },
            WireHeaders =
                case Encoding of
                    gzip -> Headers#{<<"content-encoding">> => <<"gzip">>};
                    plain -> Headers
                end,
            Response = #{response => #{status => 200, headers => WireHeaders, body => Entity}},
            BaseOptions =
                case Kind of
                    header -> #{extra_headers => [{<<"X-Stainless-Raw-Response">>, <<"true">>}]};
                    _ -> options(Kind, text)
                end,
            Params = #{file => <<"audio">>, model => <<"fixture">>, response_format => Format},
            lists:foreach(
                fun(Limits) ->
                    with(
                        #{
                            Path => [
                                Response, step(<<"neighbor">>, <<"text/plain">>, <<"POST">>, 200)
                            ]
                        },
                        fun(C) ->
                            Result = Module:create(C, Params, BaseOptions#{body_limits => Limits}),
                            ExpectedSuccess =
                                Limits =:= #{} orelse
                                    Limits =:=
                                        #{
                                            raw_bytes => byte_size(Entity),
                                            decoded_bytes => byte_size(Text)
                                        },
                            case {ExpectedSuccess, Kind, Result} of
                                {true, normal, {ok, Text}} ->
                                    ok;
                                {true, body, {ok, Body}} ->
                                    try
                                        ?assertEqual({ok, Text}, openai_body:parse(Body)),
                                        ?assertEqual({ok, Text}, openai_body:parse(Body)),
                                        ?assertMatch(
                                            #{request_id := <<"req_text">>},
                                            openai_body:metadata(Body)
                                        )
                                    after
                                        ok = openai_body:release(Body)
                                    end;
                                {true, _, {ok, Raw}} ->
                                    ?assertEqual({ok, Text}, openai_response:parse(Raw)),
                                    ?assertEqual({ok, Text}, openai_response:parse(Raw)),
                                    ?assertEqual(Entity, openai_response:body(Raw)),
                                    ?assertMatch(
                                        #{request_id := <<"req_text">>},
                                        openai_response:metadata(Raw)
                                    );
                                {false, body, {ok, Body}} ->
                                    try
                                        ?assertMatch(
                                            {error, #{kind := body_too_large}},
                                            openai_body:parse(Body)
                                        )
                                    after
                                        ok = openai_body:release(Body)
                                    end;
                                {false, _, Error} ->
                                    ?assertMatch({error, #{kind := body_too_large}}, Error)
                            end,
                            _ = observed(),
                            ?assertEqual({ok, <<"neighbor">>}, Module:create(C, Params)),
                            _ = observed(),
                            cleanup(C)
                        end
                    )
                end,
                [
                    #{},
                    #{raw_bytes => 0},
                    #{decoded_bytes => 0},
                    #{raw_bytes => byte_size(Entity), decoded_bytes => byte_size(Text)}
                ]
            )
        end,
        [
            {M, F, K, E}
         || M <- [openai_audio_transcriptions, openai_audio_translations],
            F <- [<<"text">>, <<"srt">>, <<"vtt">>],
            K <- [normal, raw, header, body],
            E <- [plain, gzip]
        ]
    ).

voice_groups(_) ->
    with(#{<<"/v1/audio/voices">> => lists:duplicate(8, step(encoded(obj()), <<"POST">>))}, fun(C) ->
        Parent = self(),
        {ok, Derived} = openai:with_options(C, #{
            api_key => fun() ->
                Parent ! credential_called,
                <<"fake">>
            end
        }),
        lists:foreach(
            fun(Kind) ->
                lists:foreach(
                    fun(P) ->
                        ?assertMatch(
                            {error, #{kind := invalid_argument}},
                            openai_audio_voices:create(Derived, P, options(Kind, voice))
                        )
                    end,
                    [
                        #{name => <<"v">>},
                        #{name => <<"v">>, prompt => <<"p">>},
                        #{name => <<"v">>, audio_sample => <<"audio">>},
                        #{name => <<"v">>, consent => <<"c">>},
                        #{name => <<"v">>, prompt => <<"p">>, type => undefined}
                    ]
                ),
                receive
                    credential_called -> error(unexpected_callback)
                after 0 -> ok
                end,
                receive
                    {fixture_request, _, _} -> error(unexpected_http)
                after 0 -> ok
                end,
                lists:foreach(
                    fun(P) ->
                        {ok, Value} = openai_audio_voices:create(Derived, P, options(Kind, voice)),
                        _ = unwrap(Value, Kind, voice),
                        _ = observed(),
                        receive
                            credential_called -> ok
                        after 1000 -> error(missing_callback)
                        end
                    end,
                    [
                        #{name => <<"v">>, audio_sample => <<"audio">>, consent => <<"c">>},
                        #{
                            <<"name">> => <<"v">>,
                            <<"prompt">> => <<"p">>,
                            <<"type">> => <<"future">>
                        }
                    ]
                )
            end,
            [normal, raw, body, normal]
        ),
        cleanup(Derived)
    end).

poll_headers(_) ->
    lists:foreach(
        fun({Options, Hint}) ->
            First = #{
                response => #{
                    status => 200,
                    headers => maps:merge(#{<<"content-type">> => <<"application/json">>}, Hint),
                    body => encoded(#{id => <<"fixture">>, status => <<"queued">>})
                }
            },
            Second = First#{
                response := #{
                    status => 200,
                    headers => #{
                        <<"content-type">> => <<"application/json">>,
                        <<"openai-poll-after-ms">> => <<"90000">>
                    },
                    body => encoded(#{id => <<"fixture">>, status => <<"in_progress">>})
                }
            },
            with(
                #{
                    <<"/v1/videos/fixture">> => [
                        First,
                        Second,
                        step(encoded(#{id => <<"fixture">>, status => <<"completed">>}), <<"GET">>)
                    ]
                },
                fun(C) ->
                    {ok, _} = openai_videos:poll(C, <<"fixture">>, Options),
                    lists:foreach(
                        fun(_) ->
                            #{headers := H} = observed(),
                            case maps:find(poll_interval_ms, Options) of
                                error ->
                                    ?assertNot(
                                        maps:is_key(<<"x-stainless-custom-poll-interval">>, H)
                                    );
                                {ok, I} ->
                                    ?assertEqual(
                                        integer_to_binary(I),
                                        maps:get(<<"x-stainless-custom-poll-interval">>, H)
                                    )
                            end
                        end,
                        [1, 2, 3]
                    ),
                    cleanup(C)
                end
            )
        end,
        [
            {#{}, #{<<"openai-poll-after-ms">> => <<"0">>}},
            {#{}, #{}},
            {#{poll_interval_ms => 0}, #{}},
            {#{poll_interval_ms => 1}, #{}}
        ]
    ).

wire_mode(openai_audio_speech, _, _) ->
    binary;
wire_mode(openai_audio_transcriptions, _, P) ->
    case maps:get(<<"stream">>, P, false) of
        true -> transcription_event;
        _ -> wire_audio(transcription, P)
    end;
wire_mode(openai_audio_translations, _, P) ->
    wire_audio(translation, P);
wire_mode(openai_audio_voice_consents, delete, _) ->
    voice_consent_deleted;
wire_mode(openai_audio_voice_consents, list, _) ->
    page;
wire_mode(openai_audio_voice_consents, _, _) ->
    voice_consent;
wire_mode(openai_audio_voices, delete, _) ->
    voice_deleted;
wire_mode(openai_audio_voices, _, _) ->
    voice;
wire_mode(openai_images, F, P) ->
    case {F, maps:get(<<"stream">>, P, false)} of
        {edit, true} -> image_edit_event;
        {_, true} -> image_gen_event;
        _ -> images_response
    end;
wire_mode(openai_uploads, _, _) ->
    upload;
wire_mode(openai_uploads_parts, _, _) ->
    upload_part;
wire_mode(openai_videos, list, _) ->
    page;
wire_mode(openai_videos, download_content, _) ->
    binary;
wire_mode(openai_videos, delete, _) ->
    video_delete_response;
wire_mode(openai_videos, create_character, _) ->
    video_create_character_response;
wire_mode(openai_videos, get_character, _) ->
    video_get_character_response;
wire_mode(openai_videos, _, _) ->
    video.

wire_audio(Base, P) ->
    case maps:get(<<"response_format">>, P, undefined) of
        V when V =:= <<"text">>; V =:= <<"srt">>; V =:= <<"vtt">> -> text;
        <<"verbose_json">> when Base =:= transcription -> transcription_verbose;
        <<"verbose_json">> -> translation_verbose;
        <<"diarized_json">> when Base =:= transcription -> transcription_diarized;
        _ -> Base
    end.
