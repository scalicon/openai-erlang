%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_tls).

-moduledoc "Internal typed TLS configuration. Load local credentials before coordinator init.".

-include_lib("public_key/include/public_key.hrl").

-export([valid/1, resolve/2, options/2]).

-export_type([settings/0]).

-doc "Trust roots and client identity for a verified TLS connection.".
-type settings() :: #{
    cacerts => [binary()],
    cacertfile => binary(),
    capath => binary(),
    certfile => binary(),
    keyfile => binary(),
    password => binary()
}.

-doc "Validate the shape of TLS configuration before opening sockets.".
-spec valid(term()) -> boolean().
valid(Map) when is_map(Map) ->
    Keys = maps:keys(Map),
    lists:all(
        fun(Key) ->
            lists:member(
                Key,
                [cacerts, cacertfile, capath, certfile, keyfile, password]
            )
        end,
        Keys
    ) andalso
        length([Key || Key <- [cacerts, cacertfile, capath], maps:is_key(Key, Map)]) =< 1 andalso
        maps:is_key(certfile, Map) =:= maps:is_key(keyfile, Map) andalso
        (not maps:is_key(password, Map) orelse maps:is_key(keyfile, Map)) andalso
        maps:fold(
            fun
                (cacerts, CAs, Acc) ->
                    Acc andalso is_list(CAs) andalso CAs =/= [] andalso
                        lists:all(fun is_binary/1, CAs);
                (password, Value, Acc) ->
                    Acc andalso is_binary(Value);
                (_, Value, Acc) ->
                    Acc andalso text(Value)
            end,
            true,
            Map
        );
valid(_) ->
    false.

-doc """
Load explicit trust roots and client identity before connecting. System trust is resolved
lazily.
""".
-spec resolve(settings(), boolean()) -> {ok, [ssl:tls_client_option()]} | {error, invalid_tls}.
resolve(Settings, TrustEnv) ->
    try
        true = valid(Settings),
        CAs = certificates(Settings, TrustEnv),
        true = CAs =/= [],
        %% Explicit CA bytes are validated now; system trust is loaded lazily.
        CAOptions =
            case CAs of
                system ->
                    [];
                _ ->
                    lists:foreach(
                        fun(DER) ->
                            _ = public_key:pkix_decode_cert(DER, otp)
                        end,
                        CAs
                    ),
                    [{cacerts, lists:usort(CAs)}]
            end,
        Client =
            case Settings of
                #{certfile := CertFile, keyfile := KeyFile} ->
                    Certs = pem_certificates(CertFile),
                    true = Certs =/= [],
                    {ok, KeyBytes} = file:read_file(KeyFile),
                    [Entry | _] = [
                        PemEntry
                     || {Type, _, _} = PemEntry <- public_key:pem_decode(KeyBytes),
                        Type =:= 'RSAPrivateKey' orelse Type =:= 'ECPrivateKey' orelse
                            Type =:= 'PrivateKeyInfo'
                    ],
                    Decoded = public_key:pem_entry_decode(
                        Entry,
                        binary_to_list(maps:get(password, Settings, <<>>))
                    ),
                    %% PKCS#8 decodes to the underlying RSA/EC private-key record.
                    KeyType = element(1, Decoded),
                    [
                        {certs_keys, [
                            #{
                                cert => Certs,
                                key => {KeyType, public_key:der_encode(KeyType, Decoded)}
                            }
                        ]}
                    ];
                _ ->
                    []
            end,
        {ok, CAOptions ++ Client}
    catch
        _:_ -> {error, invalid_tls}
    end.

%% Resolve explicitly supplied trust roots or system certificates.
-spec certificates(settings(), boolean()) -> system | [binary()].
certificates(#{cacerts := CAs}, _) ->
    CAs;
certificates(#{cacertfile := File}, _) ->
    pem_certificates(File);
certificates(#{capath := Directory}, _) ->
    {ok, Names} = file:list_dir(Directory),
    lists:append([
        case file:read_file(filename:join(Directory, Name)) of
            {ok, Bytes} ->
                [
                    DER
                 || {'Certificate', DER, _} <- public_key:pem_decode(Bytes),
                    matching_hash(Name, DER)
                ];
            {error, _} ->
                []
        end
     || Name <- lists:sort(Names),
        re:run(Name, "^[0-9a-fA-F]{8}\\.[0-9]+$", [{capture, none}]) =:= match
    ]);
certificates(Settings, true) ->
    case os:getenv("SSL_CERT_FILE") of
        false ->
            case os:getenv("SSL_CERT_DIR") of
                false -> certificates(Settings, false);
                Dir -> certificates(#{capath => unicode:characters_to_binary(Dir)}, false)
            end;
        File ->
            pem_certificates(unicode:characters_to_binary(File))
    end;
certificates(_, false) ->
    system.

%% Extract certificate entries from a PEM bundle.
-spec pem_certificates(file:filename_all()) -> [binary()].
pem_certificates(File) ->
    {ok, Bytes} = file:read_file(File),
    [DER || {'Certificate', DER, _} <- public_key:pem_decode(Bytes)].

%% Match the first eight filename characters against the certificate subject hash.
-spec matching_hash(string(), binary()) -> boolean().
matching_hash(Name, DER) ->
    #'OTPCertificate'{tbsCertificate = #'OTPTBSCertificate'{subject = Subject}} =
        public_key:pkix_decode_cert(DER, otp),
    string:lowercase(lists:sublist(Name, 8)) =:= public_key:short_name_hash(Subject).

-doc "Add mandatory peer/hostname verification and SNI for this particular destination.".
-spec options(binary(), [ssl:tls_client_option()]) -> [ssl:tls_client_option()].
options(Host, Options) ->
    Trust =
        case lists:keymember(cacerts, 1, Options) of
            true -> Options;
            false -> [{cacerts, public_key:cacerts_get()} | Options]
        end,
    [
        {verify, verify_peer},
        {server_name_indication, binary_to_list(Host)},
        {customize_hostname_check, [{match_fun, public_key:pkix_verify_hostname_match_fun(https)}]}
        | Trust
    ].

%% Require a nonempty UTF-8 binary without embedded NUL bytes.
-spec text(binary()) -> boolean().
text(Value) when is_binary(Value), byte_size(Value) > 0 ->
    unicode:characters_to_binary(Value, utf8, utf8) =:= Value andalso
        binary:match(Value, [<<0>>, <<"\r">>, <<"\n">>]) =:= nomatch;
text(_) ->
    false.
