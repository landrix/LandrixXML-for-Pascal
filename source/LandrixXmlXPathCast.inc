{ LandrixXml - dependency-free XML library for Delphi and Free Pascal.

  Copyright (c) 2026 Landrix Software
  Licensed under the MIT License. See the LICENSE file in the project root
  or https://opensource.org/licenses/MIT for the full license text.

  Part of LandrixXmlXPathEval: operations on atomic values (string value,
  effective boolean value, comparisons, arithmetic, casts). Included in
  the implementation section. }

function AtomicString(const Item: TLandrixXmlXPathItem): TLandrixXmlUtf8;
begin
  case BasicKind(Item.Kind) of
    xikBoolean:
      if ItemBoolean(Item) then
        Result := 'true'
      else
        Result := 'false';
    xikInteger, xikDecimal:
      Result := LandrixXmlFormatDecimal(ItemDecimal(Item));
    xikDouble:
      Result := LandrixXmlDoubleFormat(ItemDouble(Item));
    xikFloat:
      Result := LandrixXmlDoubleFormatFloat(ItemDouble(Item));
    xikFunction, xikMap, xikArray:
      begin
        if Item.Kind = xikMap then
          Fail('FOTY0014', 'a map has no string value')
        else if Item.Kind = xikArray then
          Fail('FOTY0014', 'an array has no string value')
        else
          Fail('FOTY0014', 'a function item has no string value');
        Result := '';
      end;
  else
    Result := Item.Text;
  end;
end;

{ fn:boolean, the effective boolean value. }
function SequenceBoolean(const S: TLandrixXmlXPathSequence): Boolean;
begin
  Result := False;
  if S.Count = 0 then
    Exit;
  if S.Items[0].Kind in [xikNode, xikJNode] then
  begin
    Result := True;
    Exit;
  end;
  if S.Count > 1 then
    Fail('FORG0006', 'the effective boolean value of a sequence of several items that starts with no node');
  case BasicKind(S.Items[0].Kind) of
    xikBoolean:
      Result := ItemBoolean(S.Items[0]);
    xikString, xikUntypedAtomic, xikAnyUri:
      Result := S.Items[0].Text <> '';
    xikInteger, xikDecimal:
      Result := not LandrixXmlDecimalIsZero(ItemDecimal(S.Items[0]));
    xikDouble, xikFloat:
      Result := not LandrixXmlDoubleIsZero(ItemDouble(S.Items[0])) and
        not LandrixXmlDoubleIsNaN(ItemDouble(S.Items[0]));
  else
    Fail('FORG0006', 'no effective boolean value for ' + KindName(S.Items[0].Kind));
  end;
end;

{ A number as xs:double (a float is promoted exactly). }
function ToDouble(const Item: TLandrixXmlXPathItem): TLandrixXmlDouble;
begin
  if Item.Kind in [xikDouble, xikFloat] then
    Result := ItemDouble(Item)
  else
    Result := LandrixXmlDoubleFromDecimal(ItemDecimal(Item));
end;

function NumericEqualsInteger(const Item: TLandrixXmlXPathItem; Value: Integer): Boolean;
begin
  if Item.Kind in [xikDouble, xikFloat] then
    Result := LandrixXmlDoubleCompare(ItemDouble(Item), LandrixXmlDoubleFromInt64(Value)) = 0
  else
    Result := LandrixXmlDecimalCompare(ItemDecimal(Item), LandrixXmlDecimalFromInt64(Value)) = 0;
end;

{ untypedAtomic or a string as xs:double, as Saxon parses it; XPath 2.0
  uses the lexical forms of XML Schema 1.0, which has no "+INF". }
function TryParseDouble(const S: TLandrixXmlUtf8; Xp20: Boolean; out Value: TLandrixXmlDouble): Boolean;
begin
  { the parser skips the white space around the number itself }
  Result := LandrixXmlDoubleTryParse(S, Value) and
    not (Xp20 and LandrixXmlDoubleIsInfinite(Value) and (Trimmed(S) = '+INF'));
end;

function ParseDouble(const S: TLandrixXmlUtf8; Xp20: Boolean): TLandrixXmlDouble;
begin
  if not TryParseDouble(S, Xp20, Result) then
    Fail('FORG0001', 'cannot convert ''' + LandrixXmlEscapeForMessage(S, 60) + ''' to xs:double');
end;

{ A number other than xs:double as xs:float (casts and the promotion of
  a decimal next to a float): the nearest float, rounded once and not
  through the nearest double. Saxon difference: float-rounding }
function ToFloat(const Item: TLandrixXmlXPathItem): TLandrixXmlDouble;
begin
  if Item.Kind in [xikDouble, xikFloat] then
    Result := LandrixXmlDoubleRoundToFloat(ItemDouble(Item))
  else
    Result := LandrixXmlDoubleFloatFromDecimal(ItemDecimal(Item));
end;

{ untypedAtomic or a string as xs:float: the float nearest to the number
  written, rounded once (Saxon difference: float-rounding); XPath 2.0
  has no "+INF". }
function ParseFloat(const S: TLandrixXmlUtf8; Xp20: Boolean): TLandrixXmlDouble;
begin
  if not LandrixXmlDoubleTryParseFloat(Trimmed(S), Result) or (Xp20 and (Trimmed(S) = '+INF')) then
    Fail('FORG0001', 'cannot convert ''' + LandrixXmlEscapeForMessage(S, 60) + ''' to xs:float');
end;

{ fn:round and its relatives on an xs:float: the exact value rounded to
  Precision fraction digits, then the nearest float, not through the
  nearest double (F&O 3.1 section 4.4.4: the xs:decimal is cast back to
  xs:float; Saxon difference: float-rounding); a zero keeps the sign of
  A. }
function RoundFloat(const A: TLandrixXmlDouble; Precision: Integer;
  Mode: TLandrixXmlDecimalRounding): TLandrixXmlDouble;
var
  R: TLandrixXmlDecimal;
begin
  { a float has at most 149 fraction digits }
  if (Precision > 160) or LandrixXmlDoubleIsNaN(A) or LandrixXmlDoubleIsInfinite(A) or
    LandrixXmlDoubleIsZero(A) then
  begin
    Result := LandrixXmlDoubleRoundToFloat(LandrixXmlDoubleRound(A, Precision, Mode));
    Exit;
  end;
  R := LandrixXmlDecimalRound(LandrixXmlDoubleToDecimal(A), Precision, Mode);
  if LandrixXmlDecimalIsZero(R) then
    Result := LandrixXmlDoubleZero(LandrixXmlDoubleSignBit(A))
  else
    Result := LandrixXmlDoubleFloatFromDecimal(R);
end;

function Pad(Value, Digits: Integer): TLandrixXmlUtf8;
begin
  Result := LandrixXmlStringToUtf8(IntToStr(Value));
  while Length(Result) < Digits do
    Result := '0' + Result;
end;

{ The canonical lexical form XPath writes: fraction digits without
  trailing zeros, time zone Z for +00:00. }
function DateText(const D: TLandrixXmlXsdDateTime; Kind: TLandrixXmlXPathItemKind): TLandrixXmlUtf8;
var
  Seconds: TLandrixXmlUtf8;
  Tz: Integer;
begin
  Result := '';
  if Kind in [xikDate, xikDateTime, xikGYearMonth, xikGYear] then
  begin
    if D.Year < 0 then
      Result := '-' + Pad(-D.Year, 4)
    else
      Result := Pad(D.Year, 4);
    if Kind <> xikGYear then
      Result := Result + '-' + Pad(D.Month, 2);
    if Kind in [xikDate, xikDateTime] then
      Result := Result + '-' + Pad(D.Day, 2);
  end
  else if Kind in [xikGMonthDay, xikGMonth] then
  begin
    Result := '--' + Pad(D.Month, 2);
    if Kind = xikGMonthDay then
      Result := Result + '-' + Pad(D.Day, 2);
  end
  else if Kind = xikGDay then
    Result := '---' + Pad(D.Day, 2);
  if Kind = xikDateTime then
    Result := Result + 'T';
  if Kind in [xikDateTime, xikTime] then
  begin
    Seconds := LandrixXmlFormatDecimal(D.Second);
    if (Length(Seconds) = 1) or ((Length(Seconds) > 1) and (Seconds[2] = '.')) then
      Seconds := '0' + Seconds;
    Result := Result + Pad(D.Hour, 2) + ':' + Pad(D.Minute, 2) + ':' + Seconds;
  end;
  if D.HasTimeZone then
  begin
    Tz := D.TimeZone;
    if Tz = 0 then
      Result := Result + 'Z'
    else
    begin
      if Tz < 0 then
      begin
        Result := Result + '-';
        Tz := -Tz;
      end
      else
        Result := Result + '+';
      Result := Result + Pad(Tz div 60, 2) + ':' + Pad(Tz mod 60, 2);
    end;
  end;
end;

{ 24:00:00 is 00:00:00 (of the next day for xs:dateTime). }
procedure NormalizeMidnight(var D: TLandrixXmlXsdDateTime; Kind: TLandrixXmlXPathItemKind; Xp20: Boolean);
var
  Days: Integer;
begin
  if D.Hour <> 24 then
    Exit;
  D.Hour := 0;
  if Kind <> xikDateTime then
    Exit;
  Inc(D.Day);
  case D.Month of
    4, 6, 9, 11: Days := 30;
    2:
      if (D.Year mod 4 = 0) and ((D.Year mod 100 <> 0) or (D.Year mod 400 = 0)) then
        Days := 29
      else
        Days := 28;
  else
    Days := 31;
  end;
  if D.Day > Days then
  begin
    D.Day := 1;
    Inc(D.Month);
    if D.Month > 12 then
    begin
      D.Month := 1;
      { no year 0 in XML Schema 1.0 }
      if Xp20 and (D.Year = -1) then
        D.Year := 1
      else if D.Year = High(Integer) then
        Fail('FODT0001', 'the year of the date is out of range')
      else
        Inc(D.Year);
    end;
  end;
end;

{ True if S starts with a year beyond 2^31 - 1, an implementation limit
  (FODT0001), and (XPath 2.0, Xp20) the rest is valid for T (xs:date or
  xs:dateTime): the year is replaced by one with the same leap year rule
  to check it. Saxon reports the year whatever follows. }
function TooLargeYear(T: TLandrixXmlXsdSimpleType; const S: TLandrixXmlUtf8; Xp20: Boolean): Boolean;
var
  Text, Digits: TLandrixXmlUtf8;
  I, Start: Integer;
  V: TLandrixXmlXsdValue;
  E: TLandrixXmlXsdError;
  Y: Integer;
begin
  Result := False;
  Text := Trimmed(S);
  Start := 1;
  if (Text <> '') and (Text[1] = '-') then
    Start := 2;
  I := Start;
  while (I <= Length(Text)) and (Text[I] in ['0'..'9']) do
    Inc(I);
  Digits := Copy(Text, Start, I - Start);
  { a year of more than four digits has no leading zero }
  if (Length(Digits) > 4) and (Digits[1] = '0') then
    Exit;
  if (Length(Digits) < 10) or (Length(Digits) = 10) and (Digits <= '2147483647') then
    Exit;
  if not Xp20 then
  begin
    Result := True;
    Exit;
  end;
  { the year modulo 400 keeps February 29 valid or invalid (the rule
    applies to the signed year, so the sign does not matter) }
  Y := StrToInt(LandrixXmlUtf8ToString(Copy(Digits, Length(Digits) - 3, 4))) mod 400 + 2000;
  Result := T.Validate(LandrixXmlStringToUtf8(IntToStr(Y)) + Copy(Text, I, MaxInt), V, E);
end;

{ An xs:date, xs:dateTime, xs:time or Gregorian type from its lexical
  form. The schema type is that of XML Schema 1.0, which has no year
  0000: outside XPath 2.0 its place is taken by the year 2000, a leap
  year too. }
function ParseDateKind(const S: TLandrixXmlUtf8; Kind: TLandrixXmlXPathItemKind; Xp20: Boolean): TLandrixXmlXPathItem;
var
  T: TLandrixXmlXsdSimpleType;
  V: TLandrixXmlXsdValue;
  E: TLandrixXmlXsdError;
  Name, Text, Lexical: TLandrixXmlUtf8;
  D: TLandrixXmlXsdDateTime;
  YearZero: Boolean;
begin
  Name := LandrixXmlStringToUtf8(LandrixXmlXPathAtomicTypeName(Kind));
  { the local name after "xs:" }
  Name := Copy(Name, 4, MaxInt);
  T := LandrixXmlXsdBuiltinType(Name);
  { Xerces also reads --MM--, the gMonth of XML Schema 1.0 before its
    errata; XPath (and Saxon) do not }
  Text := Trimmed(S);
  if (Kind = xikGMonth) and (Length(Text) >= 6) and (Copy(Text, 5, 2) = '--') then
    Fail('FORG0001', 'cannot convert ''' + LandrixXmlEscapeForMessage(S, 60) + ''' to xs:gMonth');
  Lexical := S;
  YearZero := False;
  if not Xp20 and (Kind in [xikDate, xikDateTime, xikGYearMonth, xikGYear]) then
  begin
    if Copy(Text, 1, 1) = '-' then
      Delete(Text, 1, 1);
    YearZero := (Copy(Text, 1, 4) = '0000') and not ((Length(Text) > 4) and (Text[5] in ['0'..'9']));
    if YearZero then
    begin
      Text[1] := '2';
      Lexical := Text;
    end;
  end;
  if not T.Validate(Lexical, V, E) then
  begin
    if (Kind in [xikDate, xikDateTime, xikGYearMonth, xikGYear]) and TooLargeYear(T, S, Xp20) then
      Fail('FODT0001', 'the year of ''' + LandrixXmlEscapeForMessage(S, 60) + ''' is out of range');
    Fail('FORG0001', 'cannot convert ''' + LandrixXmlEscapeForMessage(S, 60) + ''' to xs:' +
      LandrixXmlUtf8ToString(Name));
  end;
  D := V.DateTime;
  { -2^31 is no year of the arithmetic (it has no positive counterpart) }
  if D.Year = Low(Integer) then
    Fail('FODT0001', 'the year of ''' + LandrixXmlEscapeForMessage(S, 60) + ''' is out of range');
  if YearZero then
    D.Year := 0;
  NormalizeMidnight(D, Kind, Xp20);
  Result := DateItem(Kind, D, DateText(D, Kind));
end;

{ The result of a comparison from an ordering (-1, 0, 1; 2 = unordered). }
function Holds(Order: Integer; Op: TLandrixXmlXPathCompare): Boolean;
begin
  if Order = 2 then
  begin
    Result := Op = xpcNe;
    Exit;
  end;
  case Op of
    xpcEq: Result := Order = 0;
    xpcNe: Result := Order <> 0;
    xpcLt: Result := Order < 0;
    xpcLe: Result := Order <= 0;
    xpcGt: Result := Order > 0;
  else
    Result := Order >= 0;
  end;
end;

{ the order of two xs:integer values of 64 bits }
function CompareInt64(const A, B: Int64): Integer;
begin
  if A < B then
    Result := -1
  else if A > B then
    Result := 1
  else
    Result := 0;
end;

{ Numbers compared in their common type: xs:double, else xs:float, else
  xs:decimal. }
function CompareNumbers(const A, B: TLandrixXmlXPathItem): Integer;
begin
  if (A.Kind = xikDouble) or (B.Kind = xikDouble) then
    Result := LandrixXmlDoubleCompare(ToDouble(A), ToDouble(B))
  else if (A.Kind = xikFloat) or (B.Kind = xikFloat) then
    Result := LandrixXmlDoubleCompare(ToFloat(A), ToFloat(B))
  else if (A.Payload = nil) and (B.Payload = nil) then
    Result := CompareInt64(A.Bits, B.Bits)
  else
    Result := LandrixXmlDecimalCompare(ItemDecimal(A), ItemDecimal(B));
  if Result = LandrixXmlDoubleUnordered then
    Result := 2;
end;

{ Numbers compared by their exact values, whatever their types (XPath
  4.0: transitive, so 0.1 and 0.1e0 differ); 2 with a NaN. }
function CompareNumbersExact(const A, B: TLandrixXmlXPathItem): Integer;
var
  D: TLandrixXmlDouble;
begin
  if (A.Kind in [xikDouble, xikFloat]) = (B.Kind in [xikDouble, xikFloat]) then
  begin
    { an xs:float is held as the xs:double of the same value }
    if A.Kind in [xikDouble, xikFloat] then
      Result := LandrixXmlDoubleCompare(ItemDouble(A), ItemDouble(B))
    else if (A.Payload = nil) and (B.Payload = nil) then
      Result := CompareInt64(A.Bits, B.Bits)
    else
      Result := LandrixXmlDecimalCompare(ItemDecimal(A), ItemDecimal(B));
  end
  else if A.Kind in [xikDouble, xikFloat] then
  begin
    { the double nearest to the decimal B is on the same side of A as B,
      or it is A: only then the digits decide }
    D := ItemDouble(A);
    Result := LandrixXmlDoubleCompare(D, ToDouble(B));
    if LandrixXmlDoubleIsInfinite(D) then
    begin
      if LandrixXmlDoubleSignBit(D) then
        Result := -1
      else
        Result := 1;
    end
    else if Result = 0 then
      Result := LandrixXmlDecimalCompare(LandrixXmlDoubleToDecimal(D), ItemDecimal(B));
  end
  else
  begin
    Result := CompareNumbersExact(B, A);
    if (Result = -1) or (Result = 1) then
      Result := -Result;
  end;
  if Result = LandrixXmlDoubleUnordered then
    Result := 2;
end;

{ UTF-16 order (Java's String.compareTo, which Saxon sorts with): code
  point order but for the characters beyond U+FFFF, whose surrogates sort
  between U+D7FF and U+E000. }
function CompareUtf16Order(const A, B: TLandrixXmlUtf8): Integer;
var
  CA, CB: TLandrixXmlCodePoints;
  I, KA, KB: Integer;

  function Key(C: Integer): Integer;
  begin
    if C >= $10000 then
      Result := C - $10000 + $D800
    else if C >= $E000 then
      Result := C + $100000
    else
      Result := C;
  end;

begin
  CA := LandrixXmlUtf8ToCodePoints(A);
  CB := LandrixXmlUtf8ToCodePoints(B);
  I := 0;
  while (I < Integer(Length(CA))) and (I < Integer(Length(CB))) do
  begin
    KA := Key(CA[I]);
    KB := Key(CB[I]);
    if KA <> KB then
    begin
      if KA < KB then
        Result := -1
      else
        Result := 1;
      Exit;
    end;
    Inc(I);
  end;
  if Integer(Length(CA)) < Integer(Length(CB)) then
    Result := -1
  else if Integer(Length(CA)) > Integer(Length(CB)) then
    Result := 1
  else
    Result := 0;
end;

function CompareStrings(const A, B: TLandrixXmlUtf8): Integer;
begin
  { UTF-8 byte order is code point order }
  if A = B then
    Result := 0
  else if A < B then
    Result := -1
  else
    Result := 1;
end;

{ --- durations ------------------------------------------------------------ }

{ The limits are Saxon's: every number of the lexical form fits into 31
  bits, the months too, the seconds into 63 bits, at most nine fraction
  digits (ten are read, the tenth dropped). }

function Int64Text(V: Int64): TLandrixXmlUtf8;
begin
  { not IntToStr: Delphi 7 computes it on the x87 }
  Result := LandrixXmlFormatDecimal(LandrixXmlDecimalFromInt64(V));
end;

{ A / B (B not zero) rounded to Digits fraction digits; Mode is xdrDown,
  xdrHalfCeiling or xdrHalfEven. }
function DivideRounded(const A, B: TLandrixXmlDecimal; Digits: Integer;
  Mode: TLandrixXmlDecimalRounding): TLandrixXmlDecimal;
var
  X, Q, R: TLandrixXmlDecimal;
  C, Sign: Integer;
  Away: Boolean;
begin
  X := LandrixXmlDecimalMultiplyPow10(A, Digits);
  Q := LandrixXmlDecimalIntegerQuotient(X, B);
  R := LandrixXmlDecimalSubtract(X, LandrixXmlDecimalMultiply(Q, B));
  if not LandrixXmlDecimalIsZero(R) and (Mode <> xdrDown) then
  begin
    Sign := LandrixXmlDecimalSign(X) * LandrixXmlDecimalSign(B);
    C := LandrixXmlDecimalCompare(LandrixXmlDecimalAbs(LandrixXmlDecimalAdd(R, R)), LandrixXmlDecimalAbs(B));
    if C <> 0 then
      Away := C > 0
    else if Mode = xdrHalfCeiling then
      Away := Sign > 0
    else
      Away := not LandrixXmlDecimalIsZero(LandrixXmlDecimalModulo(Q, LandrixXmlDecimalFromInt64(2)));
    if Away then
      Q := LandrixXmlDecimalAdd(Q, LandrixXmlDecimalFromInt64(Sign));
  end;
  Result := LandrixXmlDecimalMultiplyPow10(Q, -Digits);
end;

{ The canonical lexical form: P, then years, months, days, T, hours,
  minutes and seconds where not zero; PT0S (P0M for
  xs:yearMonthDuration) for zero. }
function DurationText(Kind: TLandrixXmlXPathItemKind; Months: Integer;
  const Seconds: TLandrixXmlDecimal): TLandrixXmlUtf8;
var
  M, Whole: Int64;
  Abs, Fraction: TLandrixXmlDecimal;
  Time: TLandrixXmlUtf8;
begin
  M := Months;
  if M < 0 then
    M := -M;
  Abs := LandrixXmlDecimalAbs(Seconds);
  if not LandrixXmlDecimalTryToInt64(LandrixXmlDecimalRound(Abs, 0, xdrDown), Whole) then
    Whole := 0;
  Fraction := LandrixXmlDecimalSubtract(Abs, LandrixXmlDecimalFromInt64(Whole));
  if (M = 0) and LandrixXmlDecimalIsZero(Abs) then
  begin
    if Kind = xikYearMonthDuration then
      Result := 'P0M'
    else
      Result := 'PT0S';
    Exit;
  end;
  Result := 'P';
  if M div 12 > 0 then
    Result := Result + Int64Text(M div 12) + 'Y';
  if M mod 12 > 0 then
    Result := Result + Int64Text(M mod 12) + 'M';
  if Whole div 86400 > 0 then
    Result := Result + Int64Text(Whole div 86400) + 'D';
  Time := '';
  if Whole mod 86400 div 3600 > 0 then
    Time := Time + Int64Text(Whole mod 86400 div 3600) + 'H';
  if Whole mod 3600 div 60 > 0 then
    Time := Time + Int64Text(Whole mod 3600 div 60) + 'M';
  if (Whole mod 60 > 0) or not LandrixXmlDecimalIsZero(Fraction) then
    Time := Time + LandrixXmlFormatDecimal(LandrixXmlDecimalAdd(LandrixXmlDecimalFromInt64(Whole mod 60),
      Fraction)) + 'S';
  if Time <> '' then
    Result := Result + 'T' + Time;
  if (Months < 0) or (LandrixXmlDecimalSign(Seconds) < 0) then
    Result := '-' + Result;
end;

{ A duration of Kind (xs:yearMonthDuration keeps only the months,
  xs:dayTimeDuration only the seconds); FODT0002 beyond the limits. }
function DurationItem(Kind: TLandrixXmlXPathItemKind; const Months, Seconds: TLandrixXmlDecimal): TLandrixXmlXPathItem;
var
  M64, Whole: Int64;
  M: Integer;
  S: TLandrixXmlDecimal;
begin
  M := 0;
  S := LandrixXmlDecimalZero;
  if Kind <> xikDayTimeDuration then
  begin
    if not LandrixXmlDecimalTryToInt64(Months, M64) or (M64 > High(Integer)) or (M64 < -High(Integer)) then
      Fail('FODT0002', 'the duration is too large');
    M := Integer(M64);
  end;
  if Kind <> xikYearMonthDuration then
  begin
    S := LandrixXmlDecimalRound(Seconds, 9, xdrDown);
    if not LandrixXmlDecimalTryToInt64(LandrixXmlDecimalRound(S, 0, xdrDown), Whole) or (Whole = Low(Int64)) then
      Fail('FODT0002', 'the duration is too large');
  end;
  Result := DurationValueItem(Kind, M, S, DurationText(Kind, M, S));
end;

function ParseDuration(const Text: TLandrixXmlUtf8; Kind: TLandrixXmlXPathItemKind; Xp20: Boolean): TLandrixXmlXPathItem;
var
  S, Digits, Fraction: TLandrixXmlUtf8;
  I, Start, Order: Integer;
  Negative, InTime, TooLarge, Valid, YearMonth: Boolean;
  Value, Months, Whole: Int64;
  Seconds: TLandrixXmlDecimal;
begin
  S := Trimmed(Text);
  Valid := True;
  TooLarge := False;
  Negative := False;
  InTime := False;
  YearMonth := False;
  Months := 0;
  Whole := 0;
  Fraction := '';
  { 0 none yet, then 1 Y, 2 M, 3 D, 4 T, 5 H, 6 M, 7 S }
  Order := 0;
  I := 1;
  if (I <= Length(S)) and (S[I] = '-') then
  begin
    Negative := True;
    Inc(I);
  end;
  if (I > Length(S)) or (S[I] <> 'P') then
    Valid := False;
  Inc(I);
  if I > Length(S) then
    Valid := False;
  while Valid and (I <= Length(S)) do
  begin
    if S[I] = 'T' then
    begin
      Valid := not InTime and (I < Length(S));
      InTime := True;
      Order := 4;
      Inc(I);
      Continue;
    end;
    Start := I;
    while (I <= Length(S)) and (S[I] in ['0'..'9']) do
      Inc(I);
    Digits := Copy(S, Start, I - Start);
    if Digits = '' then
    begin
      Valid := False;
      Break;
    end;
    while (Length(Digits) > 1) and (Digits[1] = '0') do
      Delete(Digits, 1, 1);
    Value := 0;
    if Length(Digits) > 10 then
      TooLarge := True
    else
    begin
      Value := StrToInt64(LandrixXmlUtf8ToString(Digits));
      if Value > High(Integer) then
        TooLarge := True;
    end;
    if TooLarge then
      Value := 0;
    if (I <= Length(S)) and (S[I] = '.') then
    begin
      Inc(I);
      Start := I;
      while (I <= Length(S)) and (S[I] in ['0'..'9']) do
        Inc(I);
      Fraction := Copy(S, Start, I - Start);
      Valid := (Fraction <> '') and InTime and (I <= Length(S)) and (S[I] = 'S');
      if not Valid then
        Break;
    end;
    if I > Length(S) then
    begin
      Valid := False;
      Break;
    end;
    case S[I] of
      'Y':
        begin
          Valid := not InTime and (Order < 1);
          Order := 1;
          YearMonth := True;
          Months := Months + 12 * Value;
        end;
      'M':
        if InTime then
        begin
          Valid := Order < 6;
          Order := 6;
          Whole := Whole + 60 * Value;
        end
        else
        begin
          Valid := Order < 2;
          Order := 2;
          YearMonth := True;
          Months := Months + Value;
        end;
      'D':
        begin
          Valid := not InTime and (Order < 3);
          Order := 3;
          Whole := Whole + 86400 * Value;
        end;
      'H':
        begin
          Valid := InTime and (Order < 5);
          Order := 5;
          Whole := Whole + 3600 * Value;
        end;
      'S':
        begin
          Valid := InTime and (Order < 7);
          Order := 7;
          Whole := Whole + Value;
        end;
    else
      Valid := False;
    end;
    Inc(I);
  end;
  if Valid and (Kind = xikYearMonthDuration) then
    Valid := Order in [1, 2]
  else if Valid and (Kind = xikDayTimeDuration) then
    Valid := Order >= 3;
  if Valid and (Kind = xikDayTimeDuration) then
    Valid := not YearMonth;
  if not Valid then
    Fail('FORG0001', 'cannot convert ''' + LandrixXmlEscapeForMessage(Text, 60) + ''' to ' +
      LandrixXmlXPathAtomicTypeName(Kind));
  if TooLarge or (Length(Fraction) > 10) then
    Fail('FODT0002', 'the duration ''' + LandrixXmlEscapeForMessage(Text, 60) + ''' is too large');
  { Saxon reports FORG0001 }
  if (Months > High(Integer)) and Xp20 then
    Fail('FODT0002', 'the duration ''' + LandrixXmlEscapeForMessage(Text, 60) + ''' has too many months')
  else if Months > High(Integer) then
    Fail('FORG0001', 'the duration ''' + LandrixXmlEscapeForMessage(Text, 60) + ''' has too many months');
  Seconds := LandrixXmlDecimalFromInt64(Whole);
  if Fraction <> '' then
    Seconds := LandrixXmlDecimalAdd(Seconds, LandrixXmlDecimalMultiplyPow10(
      LandrixXmlParseDecimal(Copy(Fraction, 1, 9)), -Integer(Length(Copy(Fraction, 1, 9)))));
  if Negative then
  begin
    Months := -Months;
    Seconds := LandrixXmlDecimalNegate(Seconds);
  end;
  Result := DurationItem(Kind, LandrixXmlDecimalFromInt64(Months), Seconds);
end;

{ The order of two durations for Op: eq and ne on any durations, the
  others on two xs:yearMonthDuration or two xs:dayTimeDuration values. }
function CompareDurations(const A, B: TLandrixXmlXPathItem; Op: TLandrixXmlXPathCompare): Integer;
begin
  if Op in [xpcEq, xpcNe] then
  begin
    if (ItemMonths(A) = ItemMonths(B)) and (LandrixXmlDecimalCompare(ItemSeconds(A), ItemSeconds(B)) = 0) then
      Result := 0
    else
      Result := 1;
  end
  else if (A.Kind = xikYearMonthDuration) and (B.Kind = xikYearMonthDuration) then
  begin
    if ItemMonths(A) < ItemMonths(B) then
      Result := -1
    else if ItemMonths(A) > ItemMonths(B) then
      Result := 1
    else
      Result := 0;
  end
  else if (A.Kind = xikDayTimeDuration) and (B.Kind = xikDayTimeDuration) then
    Result := LandrixXmlDecimalCompare(ItemSeconds(A), ItemSeconds(B))
  else
  begin
    Fail('XPTY0004', 'cannot compare ' + KindName(A.Kind) + ' with ' + KindName(B.Kind) + ' by order');
    Result := 0;
  end;
end;

{$I LandrixXmlXPathDate.inc}

{ --- binary types ---------------------------------------------------------- }

{ Values are kept as their canonical lexical form: hexBinary in upper
  case, base64Binary without spaces. }

const
  HexDigitChars: AnsiString = '0123456789ABCDEF';
  Base64Chars: AnsiString = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/';

function HexDigitValue(C: AnsiChar): Integer;
begin
  if C <= '9' then
    Result := Ord(C) - Ord('0')
  else
    Result := Ord(C) - Ord('A') + 10;
end;

function Base64Value(C: AnsiChar): Integer;
begin
  case C of
    'A'..'Z': Result := Ord(C) - Ord('A');
    'a'..'z': Result := Ord(C) - Ord('a') + 26;
    '0'..'9': Result := Ord(C) - Ord('0') + 52;
    '+': Result := 62;
  else
    Result := 63;
  end;
end;

{ The octets of a canonical hexBinary as canonical base64Binary. }
function HexToBase64(const Hex: TLandrixXmlUtf8): TLandrixXmlUtf8;
var
  Count, I, J, K, Group: Integer;
begin
  Count := Length(Hex) div 2;
  Result := '';
  SetLength(Result, ((Count + 2) div 3) * 4);
  I := 0;
  K := 0;
  while I < Count do
  begin
    { three octets (missing ones zero) as 24 bits }
    Group := 0;
    for J := 0 to 2 do
    begin
      Group := Group shl 8;
      if I + J < Count then
        Group := Group or (HexDigitValue(AnsiChar(Hex[2 * (I + J) + 1])) shl 4) or
          HexDigitValue(AnsiChar(Hex[2 * (I + J) + 2]));
    end;
    for J := 0 to 3 do
      { r octets of the group fill r + 1 characters, the rest is padding }
      if I + J <= Count then
        Result[K + J + 1] := Base64Chars[((Group shr (18 - 6 * J)) and 63) + 1]
      else
        Result[K + J + 1] := '=';
    Inc(I, 3);
    Inc(K, 4);
  end;
end;

{ The octets of a canonical base64Binary as canonical hexBinary. }
function Base64ToHex(const B64: TLandrixXmlUtf8): TLandrixXmlUtf8;
var
  I, N, Acc, Bits, Octet: Integer;
begin
  Result := '';
  SetLength(Result, (Length(B64) div 4) * 6);
  N := 0;
  Acc := 0;
  Bits := 0;
  for I := 1 to Length(B64) do
  begin
    if B64[I] = '=' then
      Break;
    Acc := ((Acc shl 6) or Base64Value(AnsiChar(B64[I]))) and $FFFF;
    Inc(Bits, 6);
    if Bits >= 8 then
    begin
      Dec(Bits, 8);
      Octet := (Acc shr Bits) and 255;
      Result[N + 1] := HexDigitChars[Octet shr 4 + 1];
      Result[N + 2] := HexDigitChars[Octet and 15 + 1];
      Inc(N, 2);
    end;
  end;
  SetLength(Result, N);
end;

{ An xs:hexBinary or xs:base64Binary from its lexical form (XML Schema
  1.0). }
function ParseBinary(const S: TLandrixXmlUtf8; Kind: TLandrixXmlXPathItemKind): TLandrixXmlXPathItem;
var
  T: TLandrixXmlXsdSimpleType;
  V: TLandrixXmlXsdValue;
  E: TLandrixXmlXsdError;
  Name: TLandrixXmlUtf8;
begin
  if Kind = xikHexBinary then
    Name := 'hexBinary'
  else
    Name := 'base64Binary';
  T := LandrixXmlXsdBuiltinType(Name);
  if not T.Validate(S, V, E) then
    Fail('FORG0001', 'cannot convert ''' + LandrixXmlEscapeForMessage(S, 60) + ''' to xs:' +
      LandrixXmlUtf8ToString(Name));
  Result := StringItem(Kind, LandrixXmlXsdValueText(V));
end;

{ The octets of a binary value of either type as canonical hexBinary }
function BinaryHex(const Item: TLandrixXmlXPathItem): TLandrixXmlUtf8;
begin
  if Item.Kind = xikHexBinary then
    Result := Item.Text
  else
    Result := Base64ToHex(Item.Text);
end;

{ Two values of the same binary type: equal if they have the same
  octets. XPath 2.0 has eq and ne only; Saxon (XPath 3.1) also orders
  them octet by octet, a prefix first. }
function CompareBinary(const A, B: TLandrixXmlXPathItem; Op: TLandrixXmlXPathCompare; Xp20: Boolean): Integer;
begin
  if Xp20 and not (Op in [xpcEq, xpcNe]) then
    Fail('XPTY0004', KindName(A.Kind) + ' values have no order in XPath 2.0');
  { two hex digits per octet, digits before letters: the string order }
  Result := CompareStrings(BinaryHex(A), BinaryHex(B));
end;

{ eq and ne of two values of the same Gregorian type: their starting
  instants as dateTimes (F&O 2.0 10.4.13 to 10.4.17), the missing parts
  from the reference date 1972-12-31 (a leap year, so --02-29 exists);
  the other comparisons are type errors. }
function GregorianInstant(const Item: TLandrixXmlXPathItem; Tz: Integer; Xp20: Boolean): TLandrixXmlDecimal;
var
  D: TLandrixXmlXsdDateTime;
begin
  D := ItemDateTime(Item);
  if Item.Kind in [xikGMonthDay, xikGDay, xikGMonth] then
    D.Year := 1972;
  if Item.Kind = xikGDay then
    D.Month := 12;
  if Item.Kind in [xikGYearMonth, xikGYear, xikGMonth] then
    D.Day := 1;
  if Item.Kind = xikGYear then
    D.Month := 1;
  D.Hour := 0;
  D.Minute := 0;
  D.Second := LandrixXmlDecimalZero;
  Result := UtcSeconds(D, xikDateTime, Tz, Xp20);
end;

function CompareGregorian(const A, B: TLandrixXmlXPathItem; Op: TLandrixXmlXPathCompare; Tz: Integer;
  Xp20: Boolean): Integer;
begin
  if not (Op in [xpcEq, xpcNe]) then
    Fail('XPTY0004', KindName(A.Kind) + ' values have no order');
  Result := LandrixXmlDecimalCompare(GregorianInstant(A, Tz, Xp20), GregorianInstant(B, Tz, Xp20));
end;

function CastTo(const Item: TLandrixXmlXPathItem; T: TLandrixXmlXPathItemKind;
  Xp20: Boolean): TLandrixXmlXPathItem; forward;
function CastToQName(const Item: TLandrixXmlXPathItem; Expr: TLandrixXmlXPathCode;
  Xp20, Literal: Boolean): TLandrixXmlXPathItem; forward;

{ eq and ne of two xs:QName values: the same namespace URI and local name
  (the prefix does not count); they have no order. }
function CompareQNames(const A, B: TLandrixXmlXPathItem; Op: TLandrixXmlXPathCompare): Integer;
begin
  if not (Op in [xpcEq, xpcNe]) then
    Fail('XPTY0004', 'xs:QName values have no order');
  if (ItemQName(A).NamespaceUri = ItemQName(B).NamespaceUri) and (ItemQName(A).LocalName = ItemQName(B).LocalName) then
    Result := 0
  else
    Result := 1;
end;
function DoubleToInteger(const D: TLandrixXmlDouble): TLandrixXmlDecimal; forward;

{ An xs:dateTimeStamp as the xs:dateTime it is derived from; any other
  item as it is. }
function PlainDateTime(const Item: TLandrixXmlXPathItem): TLandrixXmlXPathItem;
begin
  Result := Item;
  if Result.Kind = xikDateTimeStamp then
    Result.Kind := xikDateTime;
end;

function CompareAtomic(const A, B: TLandrixXmlXPathItem; Op: TLandrixXmlXPathCompare; Xp20: Boolean;
  Tz: Integer): Boolean; forward;

{ CompareAtomic for an xs:dateTimeStamp; outside it, without temporaries
  there }
function CompareStamp(const A, B: TLandrixXmlXPathItem; Op: TLandrixXmlXPathCompare; Xp20: Boolean;
  Tz: Integer): Boolean;
begin
  Result := CompareAtomic(PlainDateTime(A), PlainDateTime(B), Op, Xp20, Tz);
end;

{ Outside CompareAtomic, so that its message is no temporary there }
procedure FailCompare(AKind, BKind: TLandrixXmlXPathItemKind);
begin
  Fail('XPTY0004', 'cannot compare ' + KindName(AKind) + ' with ' + KindName(BKind));
end;

{ Compares two atomic values of comparable types (after the conversions of
  general or value comparisons); Tz is the implicit time zone. }
function CompareAtomic(const A, B: TLandrixXmlXPathItem; Op: TLandrixXmlXPathCompare; Xp20: Boolean;
  Tz: Integer): Boolean;
var
  Order: Integer;
begin
  if IsNumeric(A.Kind) and IsNumeric(B.Kind) then
    Order := CompareNumbers(A, B)
  else if IsStringLike(A.Kind) and IsStringLike(B.Kind) then
    Order := CompareStrings(A.Text, B.Text)
  else if (A.Kind = xikBoolean) and (B.Kind = xikBoolean) then
    Order := Ord(ItemBoolean(A)) - Ord(ItemBoolean(B))
  else if (A.Kind in [xikDate, xikDateTime, xikTime]) and (A.Kind = B.Kind) then
    Order := CompareDates(A, B, Tz, Xp20)
  else if (A.Kind in DurationKinds) and (B.Kind in DurationKinds) then
    Order := CompareDurations(A, B, Op)
  else if (A.Kind in GregorianKinds) and (A.Kind = B.Kind) then
    Order := CompareGregorian(A, B, Op, Tz, Xp20)
  else if (A.Kind in BinaryKinds) and (A.Kind = B.Kind) then
    Order := CompareBinary(A, B, Op, Xp20)
  else if (A.Kind = xikQName) and (B.Kind = xikQName) then
    Order := CompareQNames(A, B, Op)
  else if (A.Kind = xikDateTimeStamp) or (B.Kind = xikDateTimeStamp) then
  begin
    Result := CompareStamp(A, B, Op, Xp20, Tz);
    Exit;
  end
  else
  begin
    FailCompare(A.Kind, B.Kind);
    Order := 0;
  end;
  Result := Holds(Order, Op);
end;

{ The order (-1, 0, 1) of two values by fn:compare of XPath 4.0, strings
  by their code points; 2 for two numbers with a NaN. Every type has an
  order: durations by their months, then their seconds, binary values of
  both types by their octets, names by namespace URI, then local name.
  Values of different families are a type error. }
function CompareOrder40(const A, B: TLandrixXmlXPathItem; Tz: Integer): Integer;
begin
  Result := 0;
  if IsNumeric(A.Kind) and IsNumeric(B.Kind) then
    Result := CompareNumbersExact(A, B)
  else if IsStringLike(A.Kind) and IsStringLike(B.Kind) then
    Result := CompareStrings(A.Text, B.Text)
  else if (A.Kind = xikBoolean) and (B.Kind = xikBoolean) then
    Result := Ord(ItemBoolean(A)) - Ord(ItemBoolean(B))
  else if (A.Kind = xikDateTimeStamp) or (B.Kind = xikDateTimeStamp) then
  begin
    if not (A.Kind in [xikDateTime, xikDateTimeStamp]) or not (B.Kind in [xikDateTime, xikDateTimeStamp]) then
      FailCompare(A.Kind, B.Kind);
    Result := CompareDates(PlainDateTime(A), PlainDateTime(B), Tz, False);
  end
  else if (A.Kind in [xikDate, xikDateTime, xikTime]) and (A.Kind = B.Kind) then
    Result := CompareDates(A, B, Tz, False)
  else if (A.Kind in DurationKinds) and (B.Kind in DurationKinds) then
  begin
    if ItemMonths(A) < ItemMonths(B) then
      Result := -1
    else if ItemMonths(A) > ItemMonths(B) then
      Result := 1
    else
      Result := LandrixXmlDecimalCompare(ItemSeconds(A), ItemSeconds(B));
  end
  else if (A.Kind in GregorianKinds) and (A.Kind = B.Kind) then
    Result := LandrixXmlDecimalCompare(GregorianInstant(A, Tz, False), GregorianInstant(B, Tz, False))
  else if (A.Kind in BinaryKinds) and (B.Kind in BinaryKinds) then
    Result := CompareStrings(BinaryHex(A), BinaryHex(B))
  else if (A.Kind = xikQName) and (B.Kind = xikQName) then
  begin
    Result := CompareStrings(ItemQName(A).NamespaceUri, ItemQName(B).NamespaceUri);
    if Result = 0 then
      Result := CompareStrings(ItemQName(A).LocalName, ItemQName(B).LocalName);
  end
  else
    FailCompare(A.Kind, B.Kind);
end;

{ CompareOrder40 with a place for NaN: equal to itself and before any
  other number (fn:compare, sorting) }
function CompareTotal40(const A, B: TLandrixXmlXPathItem; Tz: Integer): Integer;
begin
  Result := CompareOrder40(A, B, Tz);
  if Result = 2 then
    Result := Ord((B.Kind in [xikDouble, xikFloat]) and LandrixXmlDoubleIsNaN(ItemDouble(B))) -
      Ord((A.Kind in [xikDouble, xikFloat]) and LandrixXmlDoubleIsNaN(ItemDouble(A)));
end;

{ The xs:untypedAtomic X beside a value of the type Kind in a general
  comparison of XPath 4.0: cast to the primitive type of Kind, beside an
  xs:decimal (xs:integer) that takes no such text to xs:double }
procedure ConvertUntyped40(var X: TLandrixXmlXPathItem; Kind: TLandrixXmlXPathItemKind; Expr: TLandrixXmlXPathCode);
var
  D: TLandrixXmlDecimal;
begin
  if IsNumeric(Kind) then
  begin
    if Kind = xikFloat then
      X := CastTo(X, xikFloat, False)
    else if (Kind <> xikDouble) and LandrixXmlTryParseDecimal(X.Text, D) then
      X := DecimalItem(D)
    else
      X := DoubleItem(ParseDouble(X.Text, False));
  end
  else if Kind = xikDateTimeStamp then
    X := CastTo(X, xikDateTime, False)
  else if Kind in DurationKinds then
    X := CastTo(X, xikDuration, False)
  else if Kind = xikQName then
    X := CastToQName(X, Expr, False, False)
  else if (Kind = xikAnyUri) or not IsStringLike(Kind) then
    X := CastTo(X, Kind, False);
end;

{ One pair of a general comparison of XPath 4.0 }
function ComparePair40(const A, B: TLandrixXmlXPathItem; Op: TLandrixXmlXPathCompare; Tz: Integer;
  Expr: TLandrixXmlXPathCode): Boolean;
var
  X: TLandrixXmlXPathItem;
begin
  if (A.Kind = xikUntypedAtomic) and (not IsStringLike(B.Kind) or (B.Kind = xikAnyUri)) then
  begin
    X := A;
    ConvertUntyped40(X, B.Kind, Expr);
    Result := Holds(CompareOrder40(X, B, Tz), Op);
  end
  else if (B.Kind = xikUntypedAtomic) and (not IsStringLike(A.Kind) or (A.Kind = xikAnyUri)) then
  begin
    X := B;
    ConvertUntyped40(X, A.Kind, Expr);
    Result := Holds(CompareOrder40(A, X, Tz), Op);
  end
  else
    Result := Holds(CompareOrder40(A, B, Tz), Op);
end;

{ "eq", "lt", ...: untypedAtomic is compared as a string. }
function ValueCompare(const A, B: TLandrixXmlXPathItem; Op: TLandrixXmlXPathCompare; Xp20: Boolean;
  Tz: Integer): Boolean;
begin
  Result := CompareAtomic(A, B, Op, Xp20, Tz);
end;

{ The conversions of a general comparison for one pair, where an
  untypedAtomic meets a value that is not a string. }
{ Expr: the expression being evaluated, whose namespaces a cast of an
  untypedAtomic to xs:QName uses (Saxon profile). }
function ComparePairConverted(const A, B: TLandrixXmlXPathItem; Op: TLandrixXmlXPathCompare; Xp20: Boolean;
  Tz: Integer; Expr: TLandrixXmlXPathCode): Boolean;
var
  X, Y: TLandrixXmlXPathItem;
begin
  X := A;
  Y := B;
  if X.Kind = xikUntypedAtomic then
  begin
    if IsNumeric(Y.Kind) then
      X := DoubleItem(ParseDouble(X.Text, Xp20))
    else if Y.Kind = xikAnyUri then
      X := CastTo(X, xikAnyUri, Xp20)
    else if not IsStringLike(Y.Kind) then
      case Y.Kind of
        xikBoolean: X := CastTo(X, xikBoolean, Xp20);
        xikDate: X := CastTo(X, xikDate, Xp20);
        xikDateTime, xikDateTimeStamp: X := CastTo(X, xikDateTime, Xp20);
        xikTime: X := CastTo(X, xikTime, Xp20);
        xikDuration, xikYearMonthDuration, xikDayTimeDuration, xikGYearMonth .. xikGMonth, xikHexBinary,
        xikBase64Binary:
          X := CastTo(X, Y.Kind, Xp20);
        { XPath 2.0 does not cast untypedAtomic to xs:QName: a type error }
        xikQName:
          if not Xp20 then
            X := CastToQName(X, Expr, False, False);
      else
        { compared as they are: a type error }
      end;
  end;
  if Y.Kind = xikUntypedAtomic then
  begin
    if IsNumeric(X.Kind) then
      Y := DoubleItem(ParseDouble(Y.Text, Xp20))
    else if X.Kind = xikAnyUri then
      Y := CastTo(Y, xikAnyUri, Xp20)
    else if not IsStringLike(X.Kind) then
      case X.Kind of
        xikBoolean: Y := CastTo(Y, xikBoolean, Xp20);
        xikDate: Y := CastTo(Y, xikDate, Xp20);
        xikDateTime, xikDateTimeStamp: Y := CastTo(Y, xikDateTime, Xp20);
        xikTime: Y := CastTo(Y, xikTime, Xp20);
        xikDuration, xikYearMonthDuration, xikDayTimeDuration, xikGYearMonth .. xikGMonth, xikHexBinary,
        xikBase64Binary:
          Y := CastTo(Y, X.Kind, Xp20);
        xikQName:
          if not Xp20 then
            Y := CastToQName(Y, Expr, False, False);
      else
        { compared as they are: a type error }
      end;
  end;
  Result := CompareAtomic(X, Y, Op, Xp20, Tz);
end;

{ One pair of a general comparison: an untypedAtomic beside a string (or
  another untypedAtomic) is compared as it is, without the copies and
  conversions of ComparePairConverted (the common case of attribute and
  element values compared with strings). Beside an xs:anyURI it is cast
  to xs:anyURI, which collapses its white space, as the specification
  says and Saxon does for a value or variable (Saxon compares an
  attribute or element in the comparison itself as written). }
function ComparePair(const A, B: TLandrixXmlXPathItem; Op: TLandrixXmlXPathCompare; Xp20: Boolean;
  Tz: Integer; Expr: TLandrixXmlXPathCode): Boolean;
begin
  if (Expr <> nil) and (Expr.Profile = xppXPath40) then
    Result := ComparePair40(A, B, Op, Tz, Expr)
  else if ((A.Kind = xikUntypedAtomic) and (not IsStringLike(B.Kind) or (B.Kind = xikAnyUri))) or
    ((B.Kind = xikUntypedAtomic) and (not IsStringLike(A.Kind) or (A.Kind = xikAnyUri))) then
    Result := ComparePairConverted(A, B, Op, Xp20, Tz, Expr)
  else
    Result := CompareAtomic(A, B, Op, Xp20, Tz);
end;

{ Two strings (or untypedAtomic or anyURI values) as the collation
  Coll compares them; other pairs stay }
procedure FoldPair(var A, B: TLandrixXmlXPathItem; Coll: TLandrixXmlXPathCollation);
begin
  if IsStringLike(A.Kind) and IsStringLike(B.Kind) then
  begin
    A.Text := LandrixXmlXPathFoldCase(A.Text, Coll);
    B.Text := LandrixXmlXPathFoldCase(B.Text, Coll);
  end;
end;

{ ValueCompare where the default collation ignores the case (on copies:
  the items may belong to a variable) }
function ValueCompareFolded(const A, B: TLandrixXmlXPathItem; Op: TLandrixXmlXPathCompare; Xp20: Boolean;
  Tz: Integer; Expr: TLandrixXmlXPathCode): Boolean;
var
  X, Y: TLandrixXmlXPathItem;
begin
  X := A;
  Y := B;
  FoldPair(X, Y, Expr.Collation);
  if Expr.Profile = xppXPath40 then
    Result := Holds(CompareOrder40(X, Y, Tz), Op)
  else
    Result := ValueCompare(X, Y, Op, Xp20, Tz);
end;

{ GeneralCompare where the default collation ignores the case }
function GeneralCompareFolded(const A, B: TLandrixXmlXPathSequence; Op: TLandrixXmlXPathCompare;
  Xp20: Boolean; Tz: Integer; Expr: TLandrixXmlXPathCode): Boolean;
var
  I, J: Integer;
  X, Y: TLandrixXmlXPathItem;
begin
  Result := True;
  for I := 0 to A.Count - 1 do
    for J := 0 to B.Count - 1 do
    begin
      X := A.Items[I];
      Y := B.Items[J];
      FoldPair(X, Y, Expr.Collation);
      if ComparePair(X, Y, Op, Xp20, Tz, Expr) then
        Exit;
    end;
  Result := False;
end;

{ GeneralCompare of XPath 4.0 }
function GeneralCompare40(const A, B: TLandrixXmlXPathSequence; Op: TLandrixXmlXPathCompare; Tz: Integer;
  Expr: TLandrixXmlXPathCode): Boolean;
var
  I, J: Integer;
begin
  Result := True;
  for I := 0 to A.Count - 1 do
    for J := 0 to B.Count - 1 do
      if ComparePair40(A.Items[I], B.Items[J], Op, Tz, Expr) then
        Exit;
  Result := False;
end;

function GeneralCompare(const A, B: TLandrixXmlXPathSequence; Op: TLandrixXmlXPathCompare;
  Xp20: Boolean; Tz: Integer; Expr: TLandrixXmlXPathCode): Boolean;
var
  I, J: Integer;

  { an untyped value and a list of numbers: every pair would convert it }
  function UntypedBesideNumbers(const One, Many: TLandrixXmlXPathSequence): Boolean;
  var
    K: Integer;
  begin
    Result := (One.Count = 1) and (Many.Count > 1) and (One.Items[0].Kind = xikUntypedAtomic);
    K := 0;
    while Result and (K < Many.Count) do
    begin
      Result := IsNumeric(Many.Items[K].Kind);
      Inc(K);
    end;
  end;

begin
  if (Expr <> nil) and (Expr.Collation <> xclCodepoint) then
  begin
    Result := GeneralCompareFolded(A, B, Op, Xp20, Tz, Expr);
    Exit;
  end;
  if (Expr <> nil) and (Expr.Profile = xppXPath40) then
  begin
    Result := GeneralCompare40(A, B, Op, Tz, Expr);
    Exit;
  end;
  if UntypedBesideNumbers(A, B) then
  begin
    Result := GeneralCompare(SingleSeq(DoubleItem(ParseDouble(A.Items[0].Text, Xp20))), B, Op, Xp20, Tz, Expr);
    Exit;
  end;
  if UntypedBesideNumbers(B, A) then
  begin
    Result := GeneralCompare(A, SingleSeq(DoubleItem(ParseDouble(B.Items[0].Text, Xp20))), Op, Xp20, Tz, Expr);
    Exit;
  end;
  for I := 0 to A.Count - 1 do
    for J := 0 to B.Count - 1 do
      if ComparePair(A.Items[I], B.Items[J], Op, Xp20, Tz, Expr) then
      begin
        Result := True;
        Exit;
      end;
  Result := False;
end;

{ Arithmetic operands: untypedAtomic becomes xs:double. }
function NumericOperand(const Item: TLandrixXmlXPathItem; Xp20: Boolean): TLandrixXmlXPathItem;
begin
  if Item.Kind = xikUntypedAtomic then
    Result := DoubleItem(ParseDouble(Item.Text, Xp20))
  else if IsNumeric(Item.Kind) then
  begin
    { the operators of the types derived from xs:integer are xs:integer's }
    Result := Item;
    Result.Kind := BasicKind(Item.Kind);
  end
  else
  begin
    Fail('XPTY0004', 'arithmetic on ' + KindName(Item.Kind));
    Result := Item;
  end;
end;

{ The decimal value of the shortest digits of a finite double (Java's
  BigDecimal.valueOf). }
function ShortestDecimal(const D: TLandrixXmlDouble): TLandrixXmlDecimal;
var
  S: TLandrixXmlUtf8;
  I: Integer;
begin
  S := LandrixXmlDoubleFormat(D);
  I := Pos('E', LandrixXmlUtf8ToString(S));
  if I = 0 then
    Result := LandrixXmlParseDecimal(S)
  else
    Result := LandrixXmlDecimalMultiplyPow10(LandrixXmlParseDecimal(Copy(S, 1, I - 1)),
      StrToInt(LandrixXmlUtf8ToString(Copy(S, I + 1, MaxInt))));
end;

{ A duration times a number, or divided by one (Divide): the months
  rounded as fn:round, the seconds truncated to nanoseconds. An
  xs:double counts as the decimal of its shortest digits, and the
  product or quotient is exact. Saxon divides through xs:double: the
  months as a double quotient, the seconds times 1 div the number; it
  multiplies months by an xs:double as a double too. }
function ScaleDuration(const D, Number: TLandrixXmlXPathItem; Divide, Xp20: Boolean): TLandrixXmlXPathItem;
var
  N: TLandrixXmlXPathItem;
  Factor: TLandrixXmlDecimal;
  F, P: TLandrixXmlDouble;
begin
  N := NumericOperand(Number, Xp20);
  { an xs:float is promoted to xs:double }
  if N.Kind = xikFloat then
    N := DoubleItem(ItemDouble(N));
  if not Xp20 and (Divide or ((N.Kind = xikDouble) and (D.Kind = xikYearMonthDuration))) then
  begin
    F := ToDouble(N);
    if LandrixXmlDoubleIsNaN(F) then
      Fail('FOCA0005', 'NaN as the factor or divisor of a duration');
    if Divide and LandrixXmlDoubleIsZero(F) then
      Fail('FODT0002', 'division of a duration by zero');
    if D.Kind = xikYearMonthDuration then
    begin
      if Divide then
        P := LandrixXmlDoubleDivide(LandrixXmlDoubleFromInt64(ItemMonths(D)), F)
      else
        P := LandrixXmlDoubleMultiply(LandrixXmlDoubleFromInt64(ItemMonths(D)), F);
      if LandrixXmlDoubleIsNaN(P) or LandrixXmlDoubleIsInfinite(P) then
        Fail('FODT0002', 'the duration is too large');
      Result := DurationItem(D.Kind, LandrixXmlDoubleToDecimal(LandrixXmlDoubleRound(P, 0, xdrHalfCeiling)),
        LandrixXmlDecimalZero);
      Exit;
    end;
    N := DoubleItem(LandrixXmlDoubleDivide(LandrixXmlDoubleFromInt64(1), F));
    Divide := False;
  end;
  if N.Kind = xikDouble then
  begin
    if LandrixXmlDoubleIsNaN(ItemDouble(N)) then
      Fail('FOCA0005', 'NaN as the factor or divisor of a duration');
    if LandrixXmlDoubleIsInfinite(ItemDouble(N)) then
    begin
      if not Divide then
        Fail('FODT0002', 'the duration is too large');
      Result := DurationItem(D.Kind, LandrixXmlDecimalZero, LandrixXmlDecimalZero);
      Exit;
    end;
    Factor := ShortestDecimal(ItemDouble(N));
  end
  else
    Factor := ItemDecimal(N);
  if Divide and LandrixXmlDecimalIsZero(Factor) then
    Fail('FODT0002', 'division of a duration by zero');
  if D.Kind = xikYearMonthDuration then
  begin
    if Divide then
      Result := DurationItem(D.Kind, DivideRounded(LandrixXmlDecimalFromInt64(ItemMonths(D)), Factor, 0,
        xdrHalfCeiling), LandrixXmlDecimalZero)
    else
      Result := DurationItem(D.Kind, LandrixXmlDecimalRound(LandrixXmlDecimalMultiply(
        LandrixXmlDecimalFromInt64(ItemMonths(D)), Factor), 0, xdrHalfCeiling), LandrixXmlDecimalZero);
  end
  else if Divide then
    Result := DurationItem(D.Kind, LandrixXmlDecimalZero, DivideRounded(ItemSeconds(D), Factor, 9, xdrDown))
  else
    Result := DurationItem(D.Kind, LandrixXmlDecimalZero,
      LandrixXmlDecimalRound(LandrixXmlDecimalMultiply(ItemSeconds(D), Factor), 9, xdrDown));
end;

{ XPath 4.0: a duration times or divided by a number, the number as
  xs:decimal (FOCA0002 for NaN and infinity); the seconds to the nearest
  value with 9 fraction digits (to even between two) }
function ScaleDuration40(const D, Number: TLandrixXmlXPathItem; Divide: Boolean): TLandrixXmlXPathItem;
var
  N: TLandrixXmlXPathItem;
  Factor, Months, Seconds: TLandrixXmlDecimal;
begin
  N := NumericOperand(Number, False);
  if N.Kind in [xikDouble, xikFloat] then
    N := CastTo(N, xikDecimal, False);
  Factor := ItemDecimal(N);
  Months := LandrixXmlDecimalFromInt64(ItemMonths(D));
  if Divide then
  begin
    if LandrixXmlDecimalIsZero(Factor) then
      Fail('FODT0002', 'division of a duration by zero');
    Months := DivideRounded(Months, Factor, 0, xdrHalfCeiling);
    Seconds := DivideRounded(ItemSeconds(D), Factor, 9, xdrHalfEven);
  end
  else
  begin
    Months := LandrixXmlDecimalRound(LandrixXmlDecimalMultiply(Months, Factor), 0, xdrHalfCeiling);
    Seconds := LandrixXmlDecimalRound(LandrixXmlDecimalMultiply(ItemSeconds(D), Factor), 9, xdrHalfEven);
  end;
  Result := DurationItem(D.Kind, Months, Seconds);
end;

{ XPath 4.0: A Op B in Value if it is a duration (also xs:duration) times
  or divided by a number }
function ScaledDuration40(const A, B: TLandrixXmlXPathItem; Op: TLandrixXmlXPathArithmetic;
  var Value: TLandrixXmlXPathSequence): Boolean;
begin
  if (Op in [xpaMultiply, xpaDivide]) and (A.Kind in DurationKinds) then
  begin
    Result := IsNumeric(B.Kind) or (B.Kind = xikUntypedAtomic);
    if Result then
      Value := SingleSeq(ScaleDuration40(A, B, Op = xpaDivide));
  end
  else
  begin
    Result := (Op = xpaMultiply) and (B.Kind in DurationKinds) and
      (IsNumeric(A.Kind) or (A.Kind = xikUntypedAtomic));
    if Result then
      Value := SingleSeq(ScaleDuration40(B, A, False));
  end;
end;

{ Arithmetic with a duration operand: the sum and difference of two
  durations of the same subtype, their quotient (xs:decimal), a duration
  times or divided by a number. xs:duration itself has no operators. }
function DurationArithmetic(const A, B: TLandrixXmlXPathItem; Op: TLandrixXmlXPathArithmetic;
  Xp20: Boolean): TLandrixXmlXPathItem;
var
  YearMonth: Boolean;

  { the operators of F&O 2.0 10.6 on dates and times with durations }
  function DateOperator: Boolean;
  begin
    if (A.Kind in [xikDate, xikDateTime]) and (B.Kind in [xikYearMonthDuration, xikDayTimeDuration]) or
      (A.Kind = xikTime) and (B.Kind = xikDayTimeDuration) then
      Result := Op in [xpaAdd, xpaSubtract]
    else
      Result := (Op = xpaAdd) and ((A.Kind in [xikYearMonthDuration, xikDayTimeDuration]) and
        (B.Kind in [xikDate, xikDateTime]) or (A.Kind = xikDayTimeDuration) and (B.Kind = xikTime));
  end;

  procedure NotAllowed;
  begin
    Fail('XPTY0004', 'no arithmetic operator for ' + KindName(A.Kind) + ' and ' + KindName(B.Kind));
  end;

begin
  InitItem(Result, xikDayTimeDuration);
  if DateOperator then
  begin
    Result := DateArithmetic(A, B, Op, Xp20);
    Exit;
  end;
  if (A.Kind in DurationKinds) and (B.Kind in DurationKinds) then
  begin
    if (A.Kind <> B.Kind) or (A.Kind = xikDuration) then
      NotAllowed;
    YearMonth := A.Kind = xikYearMonthDuration;
    case Op of
      xpaAdd:
        Result := DurationItem(A.Kind, LandrixXmlDecimalAdd(LandrixXmlDecimalFromInt64(ItemMonths(A)),
          LandrixXmlDecimalFromInt64(ItemMonths(B))), LandrixXmlDecimalAdd(ItemSeconds(A), ItemSeconds(B)));
      xpaSubtract:
        Result := DurationItem(A.Kind, LandrixXmlDecimalSubtract(LandrixXmlDecimalFromInt64(ItemMonths(A)),
          LandrixXmlDecimalFromInt64(ItemMonths(B))), LandrixXmlDecimalSubtract(ItemSeconds(A), ItemSeconds(B)));
      xpaDivide:
        if YearMonth then
        begin
          if ItemMonths(B) = 0 then
            Fail('FOAR0001', 'division by a zero duration');
          Result := DecimalItem(DivideRounded(LandrixXmlDecimalFromInt64(ItemMonths(A)),
            LandrixXmlDecimalFromInt64(ItemMonths(B)), 20, xdrHalfEven));
        end
        else
        begin
          if LandrixXmlDecimalIsZero(ItemSeconds(B)) then
            Fail('FOAR0001', 'division by a zero duration');
          Result := DecimalItem(DivideRounded(ItemSeconds(A), ItemSeconds(B), 20, xdrHalfEven));
        end;
    else
      NotAllowed;
    end;
  end
  else if A.Kind in DurationKinds then
  begin
    if (A.Kind = xikDuration) or not (Op in [xpaMultiply, xpaDivide]) or
      not (IsNumeric(B.Kind) or (B.Kind = xikUntypedAtomic)) then
      NotAllowed;
    Result := ScaleDuration(A, B, Op = xpaDivide, Xp20);
  end
  else
  begin
    if (B.Kind = xikDuration) or (Op <> xpaMultiply) or not (IsNumeric(A.Kind) or (A.Kind = xikUntypedAtomic)) then
      NotAllowed;
    Result := ScaleDuration(B, A, False, Xp20);
  end;
end;

function DecimalScaleOf(const Item: TLandrixXmlXPathItem): Integer;
begin
  if BasicKind(Item.Kind) = xikInteger then
    Result := 0
  else
    Result := LandrixXmlDecimalScale(ItemDecimal(Item));
end;

function Arithmetic(const A0, B0: TLandrixXmlXPathItem; Op: TLandrixXmlXPathArithmetic;
  Xp20: Boolean; Tz: Integer): TLandrixXmlXPathItem;
var
  A, B: TLandrixXmlXPathItem;
  DA, DB, Q: TLandrixXmlDouble;
  IsInt, Float: Boolean;
begin
  if (A0.Kind = xikDateTimeStamp) or (B0.Kind = xikDateTimeStamp) then
  begin
    Result := Arithmetic(PlainDateTime(A0), PlainDateTime(B0), Op, Xp20, Tz);
    Exit;
  end;
  if (A0.Kind in DurationKinds) or (B0.Kind in DurationKinds) then
  begin
    Result := DurationArithmetic(A0, B0, Op, Xp20);
    Exit;
  end;
  if (A0.Kind in [xikDate, xikDateTime, xikTime]) and (B0.Kind = A0.Kind) and (Op = xpaSubtract) then
  begin
    Result := DateDifference(A0, B0, Tz, Xp20);
    Exit;
  end;
  A := NumericOperand(A0, Xp20);
  B := NumericOperand(B0, Xp20);
  if (A.Kind in [xikDouble, xikFloat]) or (B.Kind in [xikDouble, xikFloat]) then
  begin
    { xs:float if no xs:double is involved: the double operation on the
      floats, rounded to float, is the float operation }
    Float := (A.Kind <> xikDouble) and (B.Kind <> xikDouble);
    if Float then
    begin
      DA := ToFloat(A);
      DB := ToFloat(B);
    end
    else
    begin
      DA := ToDouble(A);
      DB := ToDouble(B);
    end;
    case Op of
      xpaAdd: Q := LandrixXmlDoubleAdd(DA, DB);
      xpaSubtract: Q := LandrixXmlDoubleSubtract(DA, DB);
      xpaMultiply: Q := LandrixXmlDoubleMultiply(DA, DB);
      xpaDivide: Q := LandrixXmlDoubleDivide(DA, DB);
      xpaModulo: Q := LandrixXmlDoubleModulo(DA, DB);
    else
      begin
        if LandrixXmlDoubleIsZero(DB) then
          Fail('FOAR0001', 'integer division by zero');
        { (A div B) cast as xs:integer: the quotient in the operands' type }
        Q := LandrixXmlDoubleDivide(DA, DB);
        if Float then
          Q := LandrixXmlDoubleRoundToFloat(Q);
        if LandrixXmlDoubleIsNaN(DA) or LandrixXmlDoubleIsNaN(DB) or LandrixXmlDoubleIsInfinite(DA) then
          Fail('FOAR0002', 'idiv of NaN or infinity');
        if LandrixXmlDoubleIsNaN(Q) or LandrixXmlDoubleIsInfinite(Q) then
          Fail('FOCA0002', 'the quotient of idiv is too large');
        Result := IntegerItem(DoubleToInteger(Q));
        Exit;
      end;
    end;
    if Float then
      Result := FloatItem(Q)
    else
      Result := DoubleItem(Q);
    Exit;
  end;
  if (Op in [xpaDivide, xpaIntegerDivide, xpaModulo]) and LandrixXmlDecimalIsZero(ItemDecimal(B)) then
    Fail('FOAR0001', 'division by zero');
  if (A.Kind = xikInteger) and (B.Kind = xikInteger) then
  begin
    case Op of
      xpaAdd: Result := IntegerItem(LandrixXmlDecimalAdd(ItemDecimal(A), ItemDecimal(B)));
      xpaSubtract: Result := IntegerItem(LandrixXmlDecimalSubtract(ItemDecimal(A), ItemDecimal(B)));
      xpaMultiply: Result := IntegerItem(LandrixXmlDecimalMultiply(ItemDecimal(A), ItemDecimal(B)));
      xpaDivide:
        begin
          Result := DecimalItem(LandrixXmlDecimalDivideIntegers(ItemDecimal(A), ItemDecimal(B), IsInt));
          if IsInt then
            Result := IntegerItem(ItemDecimal(Result));
        end;
      xpaIntegerDivide: Result := IntegerItem(LandrixXmlDecimalIntegerQuotient(ItemDecimal(A), ItemDecimal(B)));
    else
      Result := IntegerItem(LandrixXmlDecimalModulo(ItemDecimal(A), ItemDecimal(B)));
    end;
    Exit;
  end;
  case Op of
    xpaAdd: Result := DecimalItem(LandrixXmlDecimalAdd(ItemDecimal(A), ItemDecimal(B)));
    xpaSubtract: Result := DecimalItem(LandrixXmlDecimalSubtract(ItemDecimal(A), ItemDecimal(B)));
    xpaMultiply: Result := DecimalItem(LandrixXmlDecimalMultiply(ItemDecimal(A), ItemDecimal(B)));
    xpaDivide:
      Result := DecimalItem(LandrixXmlDecimalDivideScaled(ItemDecimal(A), ItemDecimal(B), DecimalScaleOf(A),
        DecimalScaleOf(B)));
    xpaIntegerDivide: Result := IntegerItem(LandrixXmlDecimalIntegerQuotient(ItemDecimal(A), ItemDecimal(B)));
  else
    Result := DecimalItem(LandrixXmlDecimalModulo(ItemDecimal(A), ItemDecimal(B)));
  end;
end;

function UnaryOp(const Item: TLandrixXmlXPathItem; Negate, Xp20: Boolean): TLandrixXmlXPathItem;
begin
  Result := NumericOperand(Item, Xp20);
  if not Negate then
    Exit;
  if Result.Kind = xikDouble then
    Result := DoubleItem(LandrixXmlDoubleNegate(ItemDouble(Result)))
  else if Result.Kind = xikFloat then
    Result := FloatItem(LandrixXmlDoubleNegate(ItemDouble(Result)))
  else
    Result := DecimalKindItem(Result.Kind, LandrixXmlDecimalNegate(ItemDecimal(Result)));
end;

function RangeOf(const A, B: TLandrixXmlXPathSequence; Xp20: Boolean): TLandrixXmlXPathSequence;
var
  X, Y: TLandrixXmlXPathItem;
  Lo, Hi: Int64;
  I, Count: Integer;
begin
  Result := LandrixXmlXPathEmpty;
  if (A.Count = 0) or (B.Count = 0) then
    Exit;
  if (A.Count > 1) or (B.Count > 1) then
    Fail('XPTY0004', '"to" needs single items');
  X := A.Items[0];
  Y := B.Items[0];
  if X.Kind = xikUntypedAtomic then
    X := CastTo(X, xikInteger, Xp20);
  if Y.Kind = xikUntypedAtomic then
    Y := CastTo(Y, xikInteger, Xp20);
  if (BasicKind(X.Kind) <> xikInteger) or (BasicKind(Y.Kind) <> xikInteger) then
    Fail('XPTY0004', 'the operands of "to" must be integers');
  if LandrixXmlDecimalCompare(ItemDecimal(X), ItemDecimal(Y)) > 0 then
    Exit;
  if LandrixXmlDecimalCompare(LandrixXmlDecimalSubtract(ItemDecimal(Y), ItemDecimal(X)),
    LandrixXmlDecimalFromInt64(10000000)) >= 0 then
    Fail('FOAR0002', 'a range of more than 10000000 integers is not supported');
  if not LandrixXmlDecimalTryToInt64(ItemDecimal(X), Lo) or not LandrixXmlDecimalTryToInt64(ItemDecimal(Y), Hi) then
    Fail('FOAR0002', 'range bounds out of range');
  { at most 10000000 items, checked above }
  Count := Integer(Hi - Lo);
  for I := 0 to Count do
    LandrixXmlXPathAppend(Result, IntegerItemOf(Lo + I));
end;

{ A double or float as xs:integer: the exact value truncated (F&O 3.1
  section 19.1.2.4), also from 2^63 on. Saxon difference:
  double-to-integer }
function DoubleToInteger(const D: TLandrixXmlDouble): TLandrixXmlDecimal;
begin
  Result := LandrixXmlDecimalRound(LandrixXmlDoubleToDecimal(D), 0, xdrDown);
end;

{ An xs:anyURI as XML Schema 1.0 allows it: every "%" starts an escape of
  two hexadecimal digits, and a ":" before the first "/", "?" or "#" ends
  a scheme (a letter, then letters, digits, "+", "-" and "."). }
function AnyUriValid(const S: TLandrixXmlUtf8): Boolean;
var
  I, Colon: Integer;
begin
  Result := False;
  Colon := 0;
  for I := 1 to Length(S) do
    if S[I] in ['/', '?', '#'] then
      Break
    else if S[I] = ':' then
    begin
      Colon := I;
      Break;
    end;
  if Colon > 0 then
  begin
    if (Colon = 1) or not (S[1] in ['A'..'Z', 'a'..'z']) then
      Exit;
    for I := 2 to Colon - 1 do
      if not (S[I] in ['A'..'Z', 'a'..'z', '0'..'9', '+', '-', '.']) then
        Exit;
  end;
  I := 1;
  while I <= Length(S) do
  begin
    if S[I] = '%' then
    begin
      if (I + 2 > Length(S)) or not (S[I + 1] in ['0'..'9', 'A'..'F', 'a'..'f']) or
        not (S[I + 2] in ['0'..'9', 'A'..'F', 'a'..'f']) then
        Exit;
      Inc(I, 2);
    end;
    Inc(I);
  end;
  Result := True;
end;

function BooleanFromText(const S: TLandrixXmlUtf8): TLandrixXmlXPathItem;
var
  T: TLandrixXmlUtf8;
begin
  T := Trimmed(S);
  if (T = 'true') or (T = '1') then
    Result := BooleanItem(True)
  else if (T = 'false') or (T = '0') then
    Result := BooleanItem(False)
  else
  begin
    Fail('FORG0001', 'cannot convert ''' + LandrixXmlEscapeForMessage(S, 60) + ''' to xs:boolean');
    Result := BooleanItem(False);
  end;
end;

{ True if the integer V is in the value space of the type T derived from
  xs:integer. }
function InIntegerRange(const V: TLandrixXmlDecimal; T: TLandrixXmlXPathItemKind): Boolean;

  function AtLeast(const Bound: TLandrixXmlUtf8): Boolean;
  begin
    Result := LandrixXmlDecimalCompare(V, LandrixXmlParseDecimal(Bound)) >= 0;
  end;

  function AtMost(const Bound: TLandrixXmlUtf8): Boolean;
  begin
    Result := LandrixXmlDecimalCompare(V, LandrixXmlParseDecimal(Bound)) <= 0;
  end;

begin
  case T of
    xikNonPositiveInteger: Result := AtMost('0');
    xikNegativeInteger: Result := AtMost('-1');
    xikLong: Result := AtLeast('-9223372036854775808') and AtMost('9223372036854775807');
    xikInt: Result := AtLeast('-2147483648') and AtMost('2147483647');
    xikShort: Result := AtLeast('-32768') and AtMost('32767');
    xikByte: Result := AtLeast('-128') and AtMost('127');
    xikNonNegativeInteger: Result := AtLeast('0');
    xikUnsignedLong: Result := AtLeast('0') and AtMost('18446744073709551615');
    xikUnsignedInt: Result := AtLeast('0') and AtMost('4294967295');
    xikUnsignedShort: Result := AtLeast('0') and AtMost('65535');
    xikUnsignedByte: Result := AtLeast('0') and AtMost('255');
    xikPositiveInteger: Result := AtLeast('1');
  else
    Result := True;
  end;
end;

{ True if the ASCII character C occurs in S (compared as bytes: no
  conversion, which could map other characters to C). }
function ContainsByte(const S: TLandrixXmlUtf8; C: AnsiChar): Boolean;
var
  I: Integer;
begin
  Result := False;
  for I := 1 to Integer(Length(S)) do
    if S[I] = C then
    begin
      Result := True;
      Exit;
    end;
end;

{ True if every character of S is an XML name character (fifth edition,
  as the reader); Name: the first one may start a name. }
function NameCharacters(const S: TLandrixXmlUtf8; Name: Boolean): Boolean;
var
  P, N: Integer;
  CP: Cardinal;
begin
  Result := S <> '';
  P := 1;
  while Result and (P <= Integer(Length(S))) do
  begin
    N := LandrixXmlDecodeUtf8(PAnsiChar(@S[P]), Integer(Length(S)) - P + 1, CP);
    if N = 0 then
      Result := False
    else if Name and (P = 1) then
      Result := LandrixXmlIsNameStartChar(CP)
    else
      Result := LandrixXmlIsNameChar(CP);
    Inc(P, N);
  end;
end;

{ xs:language: 1 to 8 letters, then any number of "-" and 1 to 8 letters
  or digits }
function IsLanguage(const S: TLandrixXmlUtf8): Boolean;
var
  I, Run: Integer;
  First: Boolean;
begin
  Result := S <> '';
  Run := 0;
  First := True;
  I := 1;
  while Result and (I <= Length(S)) do
  begin
    if S[I] = '-' then
    begin
      Result := Run > 0;
      Run := 0;
      First := False;
    end
    else
    begin
      Inc(Run);
      Result := (Run <= 8) and ((S[I] in ['a'..'z', 'A'..'Z']) or
        (not First and (S[I] in ['0'..'9'])));
    end;
    Inc(I);
  end;
  Result := Result and (Run > 0);
end;

{ The value of a type derived from xs:string: S with the white space of
  the type (normalizedString replaces TAB, CR and LF by spaces, the
  others also collapse spaces) if it is in the lexical space. }
function DerivedStringValue(var S: TLandrixXmlUtf8; T: TLandrixXmlXPathItemKind): Boolean;
var
  I: Integer;
begin
  if T = xikNormalizedString then
  begin
    for I := 1 to Length(S) do
      if S[I] in [#9, #10, #13] then
        S[I] := ' ';
    Result := True;
    Exit;
  end;
  S := NormalizeSpace(S);
  case T of
    xikToken: Result := True;
    xikLanguage: Result := IsLanguage(S);
    xikNMTOKEN: Result := NameCharacters(S, False);
    xikName: Result := NameCharacters(S, True);
  else
    { NCName, ID, IDREF, ENTITY }
    Result := NameCharacters(S, True) and (not ContainsByte(S, ':'));
  end;
end;

{ --- xs:QName ---------------------------------------------------------------- }

{ Splits a lexical QName (prefix:local or local); False if T is none. }
function SplitQName(const T: TLandrixXmlUtf8; out Prefix, Local: TLandrixXmlUtf8): Boolean;
var
  I, P: Integer;
begin
  P := 0;
  for I := 1 to Length(T) do
    if T[I] = ':' then
    begin
      P := I;
      Break;
    end;
  if P = 0 then
  begin
    Prefix := '';
    Local := T;
  end
  else
  begin
    Prefix := Copy(T, 1, P - 1);
    Local := Copy(T, P + 1, MaxInt);
  end;
  Result := (Local <> '') and NameCharacters(Local, True) and not ContainsByte(Local, ':') and
    ((P = 0) or (Prefix <> '') and NameCharacters(Prefix, True));
end;

{ A lexical QName (white space trimmed) with its prefix resolved by the
  static namespaces of Expr: FORG0001 for an invalid name, FONS0004 for
  an unbound prefix. Without a prefix the name is in no namespace (also
  with a default element/type namespace, as in Saxon), but in XPath 4.0
  in the default namespace for elements and types (F&O 4.0 section 22.2;
  none if that is "##any"). }
function StringToQName(const S: TLandrixXmlUtf8; Expr: TLandrixXmlXPathCode): TLandrixXmlXPathItem;
var
  T, Prefix, Local, Uri: TLandrixXmlUtf8;
begin
  T := Trimmed(S);
  if not SplitQName(T, Prefix, Local) then
    Fail('FORG0001', 'cannot convert ''' + LandrixXmlEscapeForMessage(S, 60) + ''' to xs:QName');
  Uri := '';
  if Prefix = '' then
  begin
    if (Expr <> nil) and (Expr.Profile = xppXPath40) and (Expr.DefaultElementNamespace <> '##any') then
      Uri := Expr.DefaultElementNamespace;
  end
  else if (Expr = nil) or not Expr.LookupNamespace(Prefix, Uri) then
    Fail('FONS0004', 'the prefix "' + LandrixXmlUtf8ToString(Prefix) + '" is not bound');
  Result := QNameItem(Uri, Prefix, Local);
end;

{ cast as xs:QName and xs:QName(): an xs:QName stays; XPath 2.0 casts
  only a string literal (Literal: the operand is one), Saxon (XPath 3.1)
  any string or untypedAtomic; prefixes are those of Expr. }
function CastToQName(const Item: TLandrixXmlXPathItem; Expr: TLandrixXmlXPathCode;
  Xp20, Literal: Boolean): TLandrixXmlXPathItem;
begin
  if Item.Kind = xikQName then
  begin
    Result := Item;
    Exit;
  end;
  if Xp20 and not (Literal and (Item.Kind = xikString)) then
    Fail('XPTY0004', 'XPath 2.0 casts only a string literal to xs:QName');
  if not (BasicKind(Item.Kind) in [xikString, xikUntypedAtomic]) then
    Fail('XPTY0004', 'cannot cast ' + KindName(Item.Kind) + ' to xs:QName');
  Result := StringToQName(Item.Text, Expr);
end;

{ castable as xs:QName: false where the cast fails (in XPath 2.0 also for
  an operand that is no string literal, as QT3 expects). }
function CastableToQName(const Item: TLandrixXmlXPathItem; Expr: TLandrixXmlXPathCode;
  Xp20, Literal: Boolean): Boolean;
begin
  try
    CastToQName(Item, Expr, Xp20, Literal);
    Result := True;
  except
    on E: ELandrixXmlXPathError do
    begin
      if E.XPathCode = 'FOER0000' then
        raise;
      Result := False;
    end;
  end;
end;

{ fn:QName: a namespace URI (empty: none) and a lexical QName; FOCA0002
  for an invalid name or a prefix without a URI. Saxon collapses the
  white space of the URI, as of an xs:anyURI. }
function MakeQName(const AUri, Lexical: TLandrixXmlUtf8; Xp20: Boolean): TLandrixXmlXPathItem;
var
  Prefix, Local, Uri: TLandrixXmlUtf8;
begin
  Uri := AUri;
  if not Xp20 then
    Uri := NormalizeSpace(Uri);
  if not SplitQName(Lexical, Prefix, Local) then
    Fail('FOCA0002', '''' + LandrixXmlEscapeForMessage(Lexical, 60) + ''' is no lexical xs:QName');
  if (Prefix <> '') and (Uri = '') then
    Fail('FOCA0002', 'the prefix "' + LandrixXmlUtf8ToString(Prefix) + '" needs a namespace URI');
  Result := QNameItem(Uri, Prefix, Local);
end;

{ The type to cast Item to for T: xs:double for a string and xs:numeric
  in XPath 4.0, where "+INF" is a number of that type too (F&O 4.0
  section 22.4) }
function CastKind(const Item: TLandrixXmlXPathItem; T: TLandrixXmlXPathItemKind;
  Xp40: Boolean): TLandrixXmlXPathItemKind;
begin
  Result := T;
  if (T = xikNumeric) and Xp40 and (BasicKind(Item.Kind) in [xikString, xikUntypedAtomic]) then
    Result := xikDouble;
end;

function CastTo(const Item: TLandrixXmlXPathItem; T: TLandrixXmlXPathItemKind;
  Xp20: Boolean): TLandrixXmlXPathItem;
var
  D: TLandrixXmlDecimal;
  Str: TLandrixXmlUtf8;
  F: TLandrixXmlDouble;
  StringSource: Boolean;

  procedure NotAllowed;
  begin
    Fail('XPTY0004', 'cannot cast ' + KindName(Item.Kind) + ' to ' + LandrixXmlXPathAtomicTypeName(T));
  end;

begin
  InitItem(Result, xikString);
  if T = xikNumeric then
  begin
    { the union type xs:numeric: a number stays as it is, anything else
      is cast to the first member type, xs:double; FORG0001 if that is
      not possible. "+INF" is not taken here (tests/data/xpath/numeric),
      for XPath 4.0 see CastKind. }
    if IsNumeric(Item.Kind) then
      Result := Item
    else if (BasicKind(Item.Kind) in [xikString, xikUntypedAtomic]) and (Trimmed(Item.Text) = '+INF') then
      Fail('FORG0001', 'cannot cast ''+INF'' to xs:numeric')
    else
      try
        Result := CastTo(Item, xikDouble, Xp20);
      except
        on E: ELandrixXmlXPathError do
        begin
          if E.XPathCode = 'FOER0000' then
            raise;
          Fail('FORG0001', 'cannot cast ' + KindName(Item.Kind) + ' to xs:numeric');
        end;
      end;
    Exit;
  end;
  if (Item.Kind = xikDateTimeStamp) and not (T in [xikDateTimeStamp, xikAnyAtomic]) then
  begin
    Result := CastTo(PlainDateTime(Item), T, Xp20);
    Exit;
  end;
  { xs:anyURI casts only to strings (and anyURI) }
  StringSource := BasicKind(Item.Kind) in [xikString, xikUntypedAtomic];
  case T of
    xikString:
      Result := StringItem(xikString, AtomicString(Item));
    xikUntypedAtomic, xikAnyAtomic:
      if T = xikAnyAtomic then
        Result := Item
      else
        Result := StringItem(xikUntypedAtomic, AtomicString(Item));
    xikAnyUri:
      if StringSource or (Item.Kind = xikAnyUri) then
      begin
        Result := StringItem(xikAnyUri, NormalizeSpace(Item.Text));
        { an xs:anyURI stays as it is (a cast to its own type) }
        if Xp20 and StringSource and not AnyUriValid(Result.Text) then
          Fail('FORG0001', 'invalid xs:anyURI ''' + LandrixXmlEscapeForMessage(Item.Text, 60) + '''');
      end
      else
        NotAllowed;
    xikBoolean:
      case BasicKind(Item.Kind) of
        xikBoolean:
          Result := Item;
        xikInteger, xikDecimal:
          Result := BooleanItem(not LandrixXmlDecimalIsZero(ItemDecimal(Item)));
        xikDouble, xikFloat:
          Result := BooleanItem(not LandrixXmlDoubleIsZero(ItemDouble(Item)) and
            not LandrixXmlDoubleIsNaN(ItemDouble(Item)));
      else
        if StringSource then
          Result := BooleanFromText(Item.Text)
        else
          NotAllowed;
      end;
    xikDecimal:
      case BasicKind(Item.Kind) of
        xikInteger, xikDecimal:
          Result := DecimalItem(ItemDecimal(Item));
        xikDouble, xikFloat:
          begin
            if LandrixXmlDoubleIsNaN(ItemDouble(Item)) or LandrixXmlDoubleIsInfinite(ItemDouble(Item)) then
              Fail('FOCA0002', 'cannot convert NaN or infinity to xs:decimal');
            Result := DecimalItem(LandrixXmlDoubleToDecimal(ItemDouble(Item)));
          end;
        xikBoolean:
          Result := DecimalItem(LandrixXmlDecimalFromInt64(Ord(ItemBoolean(Item))));
      else
        if StringSource then
        begin
          if not LandrixXmlTryParseDecimal(Item.Text, D) then
            Fail('FORG0001', 'cannot convert ''' + LandrixXmlEscapeForMessage(Item.Text, 60) + ''' to xs:decimal');
          Result := DecimalItem(D);
        end
        else
          NotAllowed;
      end;
    xikInteger:
      case BasicKind(Item.Kind) of
        xikInteger:
          begin
            Result := Item;
            Result.Kind := xikInteger;
          end;
        xikDecimal:
          Result := IntegerItem(LandrixXmlDecimalRound(ItemDecimal(Item), 0, xdrDown));
        xikDouble, xikFloat:
          begin
            if LandrixXmlDoubleIsNaN(ItemDouble(Item)) or LandrixXmlDoubleIsInfinite(ItemDouble(Item)) then
              Fail('FOCA0002', 'cannot convert NaN or infinity to xs:integer');
            Result := IntegerItem(DoubleToInteger(ItemDouble(Item)));
          end;
        xikBoolean:
          Result := IntegerItemOf(Ord(ItemBoolean(Item)));
      else
        if StringSource then
        begin
          if not LandrixXmlTryParseDecimalInteger(Item.Text, D) then
            Fail('FORG0001', 'cannot convert ''' + LandrixXmlEscapeForMessage(Item.Text, 60) + ''' to xs:integer');
          Result := IntegerItem(D);
        end
        else
          NotAllowed;
      end;
    xikDouble:
      case BasicKind(Item.Kind) of
        xikDouble:
          Result := Item;
        xikFloat:
          Result := DoubleItem(ItemDouble(Item));
        xikInteger, xikDecimal:
          Result := DoubleItem(LandrixXmlDoubleFromDecimal(ItemDecimal(Item)));
        xikBoolean:
          Result := DoubleItem(LandrixXmlDoubleFromInt64(Ord(ItemBoolean(Item))));
      else
        if StringSource then
        begin
          F := ParseDouble(Item.Text, Xp20);
          Result := DoubleItem(F);
        end
        else
          NotAllowed;
      end;
    xikFloat:
      case BasicKind(Item.Kind) of
        xikFloat:
          Result := Item;
        xikDouble:
          Result := FloatItem(ItemDouble(Item));
        xikInteger, xikDecimal:
          Result := FloatItem(LandrixXmlDoubleFloatFromDecimal(ItemDecimal(Item)));
        xikBoolean:
          Result := FloatItem(LandrixXmlDoubleFromInt64(Ord(ItemBoolean(Item))));
      else
        if StringSource then
          Result := FloatItem(ParseFloat(Item.Text, Xp20))
        else
          NotAllowed;
      end;
    xikDate, xikDateTime, xikTime:
      begin
        if StringSource then
        begin
          case T of
            xikDate: Result := ParseDateKind(Item.Text, xikDate, Xp20);
            xikDateTime: Result := ParseDateKind(Item.Text, xikDateTime, Xp20);
          else
            Result := ParseDateKind(Item.Text, xikTime, Xp20);
          end;
        end
        else if (Item.Kind = xikDate) and (T = xikDate) or (Item.Kind = xikDateTime) and (T = xikDateTime) or
          (Item.Kind = xikTime) and (T = xikTime) then
          Result := Item
        else if Item.Kind in [xikDate, xikDateTime, xikTime] then
          Result := CastDateKind(Item, T)
        else
          NotAllowed;
      end;
    xikDateTimeStamp:
      if Item.Kind = xikDateTimeStamp then
        Result := Item
      else
      begin
        { an xs:dateTime with a time zone }
        Result := CastTo(Item, xikDateTime, Xp20);
        if not ItemDateTime(Result).HasTimeZone then
          Fail('FORG0001', 'the xs:dateTime ' + LandrixXmlUtf8ToString(Result.Text) +
            ' has no time zone: no xs:dateTimeStamp');
        Result.Kind := xikDateTimeStamp;
      end;
    { a type without values }
    xikError:
      Fail('FORG0001', 'no value can be cast to xs:error');
    xikGYearMonth .. xikGMonth:
      if StringSource then
        Result := ParseDateKind(Item.Text, T, Xp20)
      else if Item.Kind = T then
        Result := Item
      else if Item.Kind in [xikDate, xikDateTime] then
        { the parts of the type, the time zone kept }
        Result := DateItem(T, ItemDateTime(Item), DateText(ItemDateTime(Item), T))
      else
        NotAllowed;
    xikHexBinary, xikBase64Binary:
      if StringSource then
        Result := ParseBinary(Item.Text, T)
      else if Item.Kind = T then
        Result := Item
      else if Item.Kind = xikHexBinary then
        Result := StringItem(T, HexToBase64(Item.Text))
      else if Item.Kind = xikBase64Binary then
        Result := StringItem(T, Base64ToHex(Item.Text))
      else
        NotAllowed;
    { a string needs the static namespaces: CastToQName }
    xikQName:
      if Item.Kind = xikQName then
        Result := Item
      else
        NotAllowed;
    xikNonPositiveInteger .. xikPositiveInteger:
      begin
        { the messages name the target type }
        if not (StringSource or IsNumeric(Item.Kind) or (Item.Kind = xikBoolean)) then
          NotAllowed;
        if StringSource and not LandrixXmlTryParseDecimalInteger(Item.Text, D) then
          Fail('FORG0001', 'cannot convert ''' + LandrixXmlEscapeForMessage(Item.Text, 60) + ''' to ' +
            LandrixXmlXPathAtomicTypeName(T));
        Result := CastTo(Item, xikInteger, Xp20);
        if not InIntegerRange(ItemDecimal(Result), T) then
          Fail('FORG0001', LandrixXmlUtf8ToString(AtomicString(Result)) + ' is out of the range of ' +
            LandrixXmlXPathAtomicTypeName(T));
        Result.Kind := T;
      end;
    xikDuration, xikYearMonthDuration, xikDayTimeDuration:
      if StringSource then
        Result := ParseDuration(Item.Text, T, Xp20)
      else if Item.Kind in DurationKinds then
        Result := DurationItem(T, LandrixXmlDecimalFromInt64(ItemMonths(Item)), ItemSeconds(Item))
      else
        NotAllowed;
    xikNormalizedString .. xikENTITY:
      begin
        { through xs:string, then the white space and the lexical check }
        Str := AtomicString(CastTo(Item, xikString, Xp20));
        if not DerivedStringValue(Str, T) then
          Fail('FORG0001', 'cannot convert ''' + LandrixXmlEscapeForMessage(Str, 60) + ''' to ' +
            LandrixXmlXPathAtomicTypeName(T));
        Result := StringItem(T, Str);
      end;
  else
    Fail('FOER0000', 'casts to ' + LandrixXmlXPathAtomicTypeName(T) + ' are not supported');
  end;
end;

{ cast as and the constructor functions of xs:NMTOKENS, xs:IDREFS and
  xs:ENTITIES (F&O 3.1 sections 18.3 and 19.3.6: from a string or untypedAtomic):
  the items between the white space, at least one, each cast to the
  member type; any other type T as CastTo has it. }
function CastToSequence(const Item: TLandrixXmlXPathItem; T: TLandrixXmlXPathItemKind;
  Xp20: Boolean): TLandrixXmlXPathSequence;
var
  Member: TLandrixXmlXPathItemKind;
  S: TLandrixXmlUtf8;
  I, Start: Integer;
begin
  case T of
    xikNMTOKENS: Member := xikNMTOKEN;
    xikIDREFS: Member := xikIDREF;
    xikENTITIES: Member := xikENTITY;
  else
    Result := SingleSeq(CastTo(Item, T, Xp20));
    Exit;
  end;
  if not (BasicKind(Item.Kind) in [xikString, xikUntypedAtomic]) then
    Fail('XPTY0004', 'cannot cast ' + KindName(Item.Kind) + ' to ' + LandrixXmlXPathAtomicTypeName(T));
  S := NormalizeSpace(Item.Text);
  if S = '' then
    Fail('FORG0001', LandrixXmlXPathAtomicTypeName(T) + ' has at least one item');
  Result := LandrixXmlXPathEmpty;
  Start := 1;
  for I := 1 to Length(S) + 1 do
    if (I > Length(S)) or (S[I] = ' ') then
    begin
      LandrixXmlXPathAppend(Result, CastTo(StringItem(xikString, Copy(S, Start, I - Start)), Member, Xp20));
      Start := I + 1;
    end;
end;

{ fn:number of one atomic value: NaN for what is no number. A string is
  tested without raising an exception (a list may have many that are no
  numbers). }
function NumberItem(const Item: TLandrixXmlXPathItem; Xp20: Boolean): TLandrixXmlXPathItem;
var
  D: TLandrixXmlDouble;
begin
  if BasicKind(Item.Kind) in [xikString, xikUntypedAtomic] then
  begin
    if not TryParseDouble(Item.Text, Xp20, D) then
      D := LandrixXmlDoubleNaN;
    Result := DoubleItem(D);
    Exit;
  end;
  try
    Result := CastTo(Item, xikDouble, Xp20);
  except
    on E: ELandrixXmlXPathError do
    begin
      if (E.XPathCode <> 'FORG0001') and (E.XPathCode <> 'XPTY0004') then
        raise;
      Result := DoubleItem(LandrixXmlDoubleNaN);
    end;
  end;
end;

function Castable(const Item: TLandrixXmlXPathItem; T: TLandrixXmlXPathItemKind; Xp20: Boolean): Boolean;
var
  D: TLandrixXmlDouble;
  M: TLandrixXmlDecimal;
begin
  { the tests of a string for a number, as CastTo makes them, without an
    exception }
  if (T in [xikDouble, xikDecimal, xikInteger]) and (BasicKind(Item.Kind) in [xikString, xikUntypedAtomic]) then
  begin
    case T of
      xikDouble: Result := TryParseDouble(Item.Text, Xp20, D);
      xikDecimal: Result := LandrixXmlTryParseDecimal(Item.Text, M);
    else
      Result := LandrixXmlTryParseDecimalInteger(Item.Text, M);
    end;
    Exit;
  end;
  try
    CastToSequence(Item, T, Xp20);
    Result := True;
  except
    on E: ELandrixXmlXPathError do
    begin
      if E.XPathCode = 'FOER0000' then
        raise;
      Result := False;
    end;
  end;
end;
