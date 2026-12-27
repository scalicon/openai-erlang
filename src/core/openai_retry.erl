%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_retry).

-moduledoc "Internal buffered retry policy. Clock and jitter inputs are explicit; no waiting or I/O.".

-export([valid/1, eligible/2, delay_ms/4, numeric/2, date_delay/2]).
-export([retry_after/2]).

-type hint() :: absent | nonfinite | excessive | number().
-type result() :: openai_http:result().

-doc "Validate the retry count before starting an attempt.".
-spec valid(term()) -> boolean().
valid(Count) ->
    is_integer(Count) andalso Count >= 0.

-doc "Classify a transport result using explicit retry headers before default status rules.".
-spec eligible(result(), integer()) -> boolean().
eligible({ok, #{status := Status, headers := Headers}}, Now) when Status >= 300 ->
    case retry_after(Headers, Now) of
        excessive ->
            false;
        RetryDelayMs when is_number(RetryDelayMs), RetryDelayMs > 120000 -> false;
        _ ->
            case header(<<"x-should-retry">>, Headers) of
                <<"true">> -> true;
                <<"false">> -> false;
                _ -> lists:member(Status, [408, 409, 429]) orelse Status >= 500
            end
    end;
eligible({error, #{kind := timeout, phase := Phase}}, _) ->
    lists:member(Phase, [connect, read, write]);
eligible({error, #{kind := Kind}}, _) ->
    Kind =:= connection_error orelse Kind =:= too_many_redirects;
eligible(_, _) ->
    false.

-doc "RetryIndex starts at zero. UnitRandom is in [0,1]; round the final delay upwards to milliseconds.".
-spec delay_ms(non_neg_integer(), openai_http:headers(), integer(), float()) -> non_neg_integer().
delay_ms(RetryIndex, Headers, Now, UnitRandom) ->
    case retry_after(Headers, Now) of
        RetryDelayMs when is_number(RetryDelayMs), RetryDelayMs > 0, RetryDelayMs =< 120000 ->
            ceil(RetryDelayMs);
        _ ->
            ceil(
                erlang:min(500 * (1 bsl erlang:min(RetryIndex, 4)), 8000) * (1 - 0.25 * UnitRandom)
            )
    end.

-doc "Resolve the server delay from millisecond, numeric seconds or date headers.".
-spec retry_after(openai_http:headers(), integer()) -> hint().
retry_after(Headers, Now) ->
    case numeric(header(<<"retry-after-ms">>, Headers), 1) of
        absent ->
            Seconds = header(<<"retry-after">>, Headers),
            case numeric(Seconds, 1000) of
                absent -> date_delay(Seconds, Now);
                Value -> Value
            end;
        Value ->
            Value
    end.

%% Look up a retry directive case-insensitively.
-spec header(binary(), openai_http:headers()) -> undefined | binary().
header(Name, Headers) ->
    case [Value || {Key, Value} <- Headers, string:lowercase(Key) =:= Name] of
        [] -> undefined;
        Values -> iolist_to_binary(lists:join(<<", ">>, Values))
    end.

-doc "Convert a numeric header to a bounded delay in the selected unit.".
-spec numeric(binary() | undefined, pos_integer()) -> hint().
numeric(undefined, _) ->
    absent;
numeric(Value, Scale) ->
    try
        numeric_text(Value, Scale)
    catch
        _:_ -> absent
    end.

%% Reject malformed delay text before numeric conversion.
-spec numeric_text(binary(), pos_integer()) -> absent | excessive | nonfinite | number().
numeric_text(Value, Scale) ->
    Text = string:lowercase(string:trim(Value)),
    case
        lists:member(Text, [
            <<"nan">>,
            <<"+nan">>,
            <<"-nan">>,
            <<"inf">>,
            <<"+inf">>,
            <<"-inf">>,
            <<"infinity">>,
            <<"+infinity">>,
            <<"-infinity">>
        ])
    of
        true -> nonfinite;
        false -> decimal(Text, Scale)
    end.

%% Scale a fractional delay to milliseconds.
-spec decimal(binary(), pos_integer()) -> absent | excessive | nonfinite | number().
decimal(Text, Scale) ->
    %% Python float accepts underscores between digits, but not at their edges.
    Pattern =
        <<"^[+-]?(?:[0-9](?:_?[0-9])*(?:\\.(?:[0-9](?:_?[0-9])*)?)?|\\.[0-9](?:_?[0-9])*)(?:e[+-]?[0-9](?:_?[0-9])*)?$">>,
    case re:run(Text, Pattern, [{capture, none}]) of
        nomatch ->
            absent;
        match ->
            Clean = binary:replace(Text, <<"_">>, <<>>, [global]),
            {Sign, Unsigned} =
                case Clean of
                    <<"-", Rest/binary>> -> {-1, Rest};
                    <<"+", Rest/binary>> -> {1, Rest};
                    _ -> {1, Clean}
                end,
            [Mantissa | Exponents] = binary:split(Unsigned, <<"e">>),
            Exponent =
                case Exponents of
                    [] -> 0;
                    [ExponentDigits] -> binary_to_integer(ExponentDigits)
                end,
            [Whole | Fractions] = binary:split(Mantissa, <<".">>),
            Fraction =
                case Fractions of
                    [] -> <<>>;
                    [FractionDigits] -> FractionDigits
                end,
            Digits = string:trim(<<Whole/binary, Fraction/binary>>, leading, "0"),
            number(Sign, Digits, Exponent - byte_size(Fraction), Scale)
    end.

%% Accumulate decimal digits without overflowing the supported delay range.
-spec number(-1 | 1, binary(), integer(), pos_integer()) -> excessive | nonfinite | number().
number(_, <<>>, _, _) ->
    0;
number(Sign, Digits, Exponent, Scale) ->
    Order = Exponent + byte_size(Digits) - 1,
    case Order of
        ExponentValue when ExponentValue > 308 -> overflow(Sign);
        ExponentValue when ExponentValue < -324 -> 0;
        _ ->
            <<First, Rest/binary>> = Digits,
            Fraction =
                case Rest of
                    <<>> -> <<"0">>;
                    _ -> Rest
                end,
            try
                binary_to_float(
                    <<First, ".", Fraction/binary, "e", (integer_to_binary(Order))/binary>>
                )
            of
                Float -> Sign * Float * Scale
            catch
                error:badarg -> overflow(Sign);
                error:badarith -> overflow(Sign)
            end
    end.

%% Handle an out-of-range numeric delay without scheduling an unsafe timer.
-spec overflow(-1 | 1) -> excessive | nonfinite.
overflow(1) ->
    excessive;
overflow(-1) ->
    nonfinite.

-doc "Measure a server date relative to the supplied wall clock.".
-spec date_delay(binary() | undefined, integer()) -> absent | number().
date_delay(undefined, _) ->
    absent;
date_delay(Text, Now) ->
    try
        Parts0 = string:lexemes(binary_to_list(Text), " \t\r\n"),
        Parts = date_parts(Parts0),
        [Day0, Month0, Year0, Time0, Zone | _] = Parts,
        {Day1, Month} =
            case month(Month0) of
                0 -> {Month0, month(Day0)};
                MonthName -> {Day0, MonthName}
            end,
        true = Month > 0,
        {Year1, Time1} =
            case string:find(Year0, ":") of
                nomatch -> {Year0, Time0};
                _ -> {Time0, Year0}
            end,
        {Year2, Zone1} =
            case hd(Year1) of
                Digit when Digit >= $0, Digit =< $9 -> {Year1, Zone};
                _ -> {Zone, Year1}
            end,
        Year3 = list_to_integer(string:trim(Year2, trailing, ",")),
        Year =
            case Year3 of
                YearValue when YearValue < 69 -> YearValue + 2000;
                YearValue when YearValue < 100 -> YearValue + 1900;
                YearValue -> YearValue
            end,
        true = Year >= 1 andalso Year =< 9999,
        Day = list_to_integer(string:trim(Day1, trailing, ",")),
        Times = [
            list_to_integer(Component)
         || Component <- string:lexemes(string:trim(Time1, trailing, ","), ":.")
        ],
        {Hour, Min, Second} =
            case Times of
                [HourValue, MinuteValue] -> {HourValue, MinuteValue, 0};
                [HourValue, MinuteValue, SecondValue] -> {HourValue, MinuteValue, SecondValue}
            end,
        Epoch = calendar:datetime_to_gregorian_seconds({{1970, 1, 1}, {0, 0, 0}}),
        Seconds =
            calendar:datetime_to_gregorian_seconds({{Year, Month, 1}, {0, 0, 0}}) +
                (Day - 1) * 86400 + Hour * 3600 + Min * 60 + Second - zone(Zone1) - Epoch,
        Seconds * 1000 - Now
    catch
        _:_ -> absent
    end.

%% Extract calendar fields from an HTTP retry date.
-spec date_parts([string()]) -> [string()].
date_parts([]) ->
    [];
date_parts([First | Rest]) ->
    Initial =
        case
            lists:member(string:lowercase(First), ["mon", "tue", "wed", "thu", "fri", "sat", "sun"]) orelse
                lists:last(First) =:= $,
        of
            true -> Rest;
            false -> [lists:last(string:split(First, ",", all)) | Rest]
        end,
    Expanded =
        case Initial of
            [Date, Time, Zone] -> string:split(Date, "-", all) ++ [Time, Zone];
            _ -> Initial
        end,
    case Expanded of
        [Day, Month, Year, TimeWithZone] ->
            case re:split(TimeWithZone, "(?=[+-])", [{return, list}]) of
                [TimePart, ZonePart] -> [Day, Month, Year, TimePart, ZonePart];
                _ -> [Day, Month, Year, TimeWithZone, ""]
            end;
        _ ->
            Expanded
    end.

%% Convert abbreviated month names to calendar indices.
-spec month(string()) -> integer().
month(Text) ->
    Months = [
        "jan",
        "feb",
        "mar",
        "apr",
        "may",
        "jun",
        "jul",
        "aug",
        "sep",
        "oct",
        "nov",
        "dec",
        "january",
        "february",
        "march",
        "april",
        "may",
        "june",
        "july",
        "august",
        "september",
        "october",
        "november",
        "december"
    ],
    case
        [
            ((Index - 1) rem 12) + 1
         || {Name, Index} <- lists:zip(Months, lists:seq(1, 24)), Name =:= string:lowercase(Text)
        ]
    of
        [MonthNumber | _] -> MonthNumber;
        [] -> 0
    end.

%% Interpret the time-zone offset on a retry date.
-spec zone(string()) -> integer().
zone(Text) ->
    Zones = #{
        "UT" => 0,
        "UTC" => 0,
        "GMT" => 0,
        "Z" => 0,
        "AST" => -400,
        "ADT" => -300,
        "EST" => -500,
        "EDT" => -400,
        "CST" => -600,
        "CDT" => -500,
        "MST" => -700,
        "MDT" => -600,
        "PST" => -800,
        "PDT" => -700
    },
    Offset =
        case maps:find(string:uppercase(Text), Zones) of
            {ok, OffsetSeconds} ->
                OffsetSeconds;
            error ->
                try
                    list_to_integer(Text)
                catch
                    error:badarg -> 0
                end
        end,
    Sign =
        case Offset < 0 of
            true -> -1;
            false -> 1
        end,
    Sign * ((abs(Offset) div 100) * 3600 + (abs(Offset) rem 100) * 60).
