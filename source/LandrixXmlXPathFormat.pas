{ LandrixXml - dependency-free XML library for Delphi and Free Pascal.

  Copyright (c) 2026 Landrix Software
  Licensed under the MIT License. See the LICENSE file in the project root
  or https://opensource.org/licenses/MIT for the full license text.

  Internal unit of the XPath evaluator and the XSLT processor, not part
  of the documented API: format-number() (XSLT 2.0 16.4, XPath functions
  3.0 4.7) and format-date(), format-time() and format-dateTime() (XSLT
  2.0 16.5, XPath functions 3.0 9.8) as Saxon HE formats them, in
  English (another language is named as Saxon names it: "[Language: en]"
  before the result).

  Components Y M D d F W H h P m s f Z z C E with decimal presentations
  (a format token of ASCII digits, its digits the minimum width; a year
  with two or more digits in it is cut to as many), roman numerals (I,
  i), letters (a, A), English words (W, w, Ww), ordinals (o) and width
  modifiers. The week in the month (w) and other format tokens raise
  xecUnsupported; a malformed picture FOFD1340, a component the value
  does not have FOFD1350 (the codes Saxon gives). With the rules of XPath
  4.0 (Rules40) a picture may have the digit patterns of format-integer(),
  the week in the month and military time zones; what is not supported is
  written in the default form of the component.

  The English words and ordinals are also those of xsl:number: Saxon HE
  numbers in English whatever the language. }

unit LandrixXmlXPathFormat;

{$I LandrixXml.inc}

interface

uses
  SysUtils,
  LandrixXmlBase;

type
  TXPathDateKind = (xdkDate, xdkTime, xdkDateTime);

  { an xsl:decimal-format: its characters and strings (UTF-8);
    ExponentSeparator is of XPath functions 3.1 }
  TXPathDecimalFormat = class
  public
    DecimalSeparator, GroupingSeparator, Infinity, MinusSign, NaN, Percent, PerMille, ZeroDigit, Digit,
      PatternSeparator, ExponentSeparator: TLandrixXmlUtf8;
    { per property (PropertyIndex) the value and the import precedence of
      the declaration that set it (-1: the default), and a declaration of
      the same precedence that gives another value (XTSE1290 unless one of
      a higher precedence gives the property too); LastDecl: the last
      declaration of the format. The declarations belong to the compiler
      of the stylesheet and are nil afterwards. }
    Values: array[0..10] of TLandrixXmlUtf8;
    Precedences: array[0..10] of Integer;
    Conflicts: array[0..10] of TObject;
    LastDecl: TObject;
    { XPath 4.0: what the result has in place of the character that stands
      for the property (its PropertyIndex) in the picture }
    HasRenditions: Boolean;
    Rendered: array[0..10] of Boolean;
    Renditions: array[0..10] of TLandrixXmlUtf8;
    { the sign of a negative exponent: the hyphen whatever the minus sign
      of an xsl:decimal-format (as Saxon), but the option minus-sign of
      XPath 4.0 }
    ExponentMinus: TLandrixXmlUtf8;
    { the defaults of XSLT 3.0 }
    constructor Create;
    { the characters and strings of Source }
    procedure Assign(Source: TXPathDecimalFormat);
    function PropertyIndex(const Name: TLandrixXmlUtf8): Integer;
    { XPath 4.0: sets the property Name from an option of format-number();
      False if the value is not valid for it }
    function SetOption(const Name, Value: TLandrixXmlUtf8): Boolean;
    { no character stands for two things in a picture }
    function Distinct: Boolean;
  end;

{ Value: the canonical lexical form of an xs:date, xs:time or
  xs:dateTime (Kind); HasLanguage, HasCalendar: a language or calendar
  was given (an empty language Saxon names too, an empty calendar is
  FOFD1340). Rules40: the pictures of XPath 4.0. }
function XPathFormatDateTime(const Value: TLandrixXmlUtf8; Kind: TXPathDateKind;
  const Picture, Language, Calendar: TLandrixXmlUtf8; HasLanguage, HasCalendar: Boolean;
  Rules40: Boolean = False): TLandrixXmlUtf8;

{ format-number() (XSLT 2.0 16.4) as Saxon HE formats: Value is 'NaN',
  'INF', '-INF' or the lexical form of an xs:decimal, xs:integer or
  xs:double (its shortest decimal form, so a double is rounded as Saxon
  rounds it: half to even on those digits). Picture errors are FODF1310 (as Saxon). }
function XPathFormatNumber(const Value: TLandrixXmlUtf8; const Picture: TLandrixXmlUtf8;
  DF: TXPathDecimalFormat; Scaled: Boolean): TLandrixXmlUtf8;
{ 100 or 1000 if the sub-picture for the sign (Negative) has a percent or
  per-mille sign, else 1: a double is multiplied as a double before it is
  formatted (Scaled), as Saxon does. Checks the picture (FODF1310). }
function XPathPictureScale(const Picture: TLandrixXmlUtf8; DF: TXPathDecimalFormat; Negative: Boolean): Integer;

{ format-integer() of XPath 3.0 as Saxon HE formats, in English whatever
  the language: Value is the lexical form of an xs:integer (any size).
  Picture errors are FODF1310. A decimal digit pattern takes the digits
  of any decimal digit family of the Unicode tables (Unicode 6.2; the
  ordinal suffix only when the first digit is an ASCII 0 or 1, as Saxon);
  the other format tokens are a and A (letters), i and I (roman
  numerals up to 9999), w, W and Ww (words), any other ASCII letter (the
  letters from it to z or Z; also i and I with the modifier a; zero in
  digits), the Greek alpha, small and capital (the 25 code points from it
  to omega), and any other character (digits, at least as many as the
  token has characters). Words, letters and roman numerals beyond the
  Int64 range are written as digits. The other letters below U+1100
  (Cyrillic, Hebrew, ...), kana and kanji numerals and circled
  and parenthesized numbers, for which Saxon has sequences of its own,
  are not supported. }
function XPathFormatInteger(const Value, Picture: TLandrixXmlUtf8; Rules40: Boolean = False): TLandrixXmlUtf8;

{ One number of xsl:number in a format token (letters and digits) as Saxon
  HE formats it: Digits is an integer of any size (no sign), and the first
  character of the token says how it is written (format "ii" is "i"). A
  decimal digit of any family: its digits, at least as many as the token
  has characters, with the grouping separator (GroupSize 0: none) and,
  for 0 and 1 within the Int64 range, the ordinal suffix; any other token
  as in XPathFormatInteger. Alphabetic: letter-value="alphabetic", i and I
  are letters from i to z. }
function XPathFormatNumberToken(const Digits, Token, GroupSep: TLandrixXmlUtf8; GroupSize: Integer;
  Ordinal, Alphabetic: Boolean): TLandrixXmlUtf8;
{ the digits of the integral, not negative number Value: the lexical form
  of an xs:integer, xs:decimal or xs:double (3.0E9) }
function XPathIntegralDigits(const Value: TLandrixXmlUtf8): TLandrixXmlUtf8;

{ N (0 or more) in English words as Saxon writes them: title case with
  "and" in lower case ("One Hundred and Twenty One"); Ordinal: the
  ordinal ("One Hundred and Twenty-First"). Thousands of billions are
  written as such ("One Thousand Billion"). }
function XPathNumberWords(N: Int64; Ordinal: Boolean): TLandrixXmlUtf8;
{ Words of XPathNumberWords in the case of the format token W (upper
  case), w (lower case) or Ww (as they are) }
function XPathWordsCase(const Words, Token: TLandrixXmlUtf8): TLandrixXmlUtf8;
{ the English ordinal suffix of N: st, nd, rd or th }
function XPathOrdinalSuffix(N: Integer): TLandrixXmlUtf8;
{ N (1 or more) in the letters from First to z (Z when First is upper
  case) as a bijective numeral: a, b, ..., z, aa, ab, ...; 0 or less as
  digits, and for z and Z (N times the letter) also beyond 9999 }
function XPathLetters(N: Int64; First: AnsiChar): TLandrixXmlUtf8;
{ S is an xs:language: 1 to 8 ASCII letters, then any number of
  subtags of "-" and 1 to 8 ASCII letters or digits }
function XPathIsLanguage(const S: TLandrixXmlUtf8): Boolean;

implementation

uses
  LandrixXmlUnicode, LandrixXmlXPath;

const
  MonthNames: array[1..12] of string = ('January', 'February', 'March', 'April', 'May', 'June', 'July',
    'August', 'September', 'October', 'November', 'December');
  DayNames: array[1..7] of string = ('Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday',
    'Sunday');
  { the forms of the day names Saxon chooses from, shortest first }
  DayForms: array[1..7] of string = ('M|Mo|Mon|Monday', 'Tu|Tue|Tues|Tuesday', 'W|We|Wed|Weds|Wednesday',
    'Th|Thu|Thur|Thurs|Thursday', 'F|Fr|Fri|Friday', 'Sa|Sat|Saturday', 'Su|Sun|Sunday');

type
  TDateParts = record
    HasDate, HasTime, HasZone: Boolean;
    Year, Month, Day, Hour, Minute, Second: Integer;
    { the digits after the decimal point, '' for none }
    Fraction: TLandrixXmlUtf8;
    { the offset in minutes }
    Zone: Integer;
  end;

procedure Fail(const Code, Msg: string);
begin
  raise ELandrixXmlXPathError.CreateXPath(Code, Msg);
end;

{ an XPath error that keeps xecUnsupported (the evaluator would make a
  plain ELandrixXmlError FOER0000 of code xecXPath) }
procedure Unsupported(const Msg: string);
begin
  raise ELandrixXmlXPathError.CreateXPathAt(xecUnsupported, 'FOER0000', Msg + ' is not supported', 0, 0);
end;

function Digits(const S: TLandrixXmlUtf8; var I: Integer; N: Integer): Integer;
var
  K: Integer;
begin
  Result := 0;
  for K := 1 to N do
  begin
    if (I > Length(S)) or not (S[I] in ['0'..'9']) then
      Fail('FORG0001', 'not a valid date or time: "' + LandrixXmlUtf8ToString(S) + '"');
    Result := Result * 10 + Ord(S[I]) - Ord('0');
    Inc(I);
  end;
end;

{ the parts of a canonical lexical form }
function ParseValue(const S: TLandrixXmlUtf8; Kind: TXPathDateKind): TDateParts;
var
  I, Start: Integer;
  Negative: Boolean;
begin
  Result.HasDate := Kind <> xdkTime;
  Result.HasTime := Kind <> xdkDate;
  Result.HasZone := False;
  Result.Year := 0;
  Result.Month := 1;
  Result.Day := 1;
  Result.Hour := 0;
  Result.Minute := 0;
  Result.Second := 0;
  Result.Fraction := '';
  Result.Zone := 0;
  I := 1;
  if Result.HasDate then
  begin
    Negative := (I <= Length(S)) and (S[I] = '-');
    if Negative then
      Inc(I);
    Start := I;
    while (I <= Length(S)) and (S[I] in ['0'..'9']) do
      Inc(I);
    if I - Start < 4 then
      Fail('FORG0001', 'not a valid date: "' + LandrixXmlUtf8ToString(S) + '"');
    { the year must fit an Integer }
    if (I - Start > 10) or (I - Start = 10) and (Copy(S, Start, 10) > '2147483647') then
      Fail('FODT0001', 'the year of "' + LandrixXmlUtf8ToString(S) + '" is too large to format');
    Result.Year := StrToInt(LandrixXmlUtf8ToString(Copy(S, Start, I - Start)));
    if Negative then
      Result.Year := -Result.Year;
    Inc(I);
    Result.Month := Digits(S, I, 2);
    Inc(I);
    Result.Day := Digits(S, I, 2);
    if Result.HasTime then
      Inc(I);
  end;
  if Result.HasTime then
  begin
    Result.Hour := Digits(S, I, 2);
    Inc(I);
    Result.Minute := Digits(S, I, 2);
    Inc(I);
    Result.Second := Digits(S, I, 2);
    if (I <= Length(S)) and (S[I] = '.') then
    begin
      Inc(I);
      Start := I;
      while (I <= Length(S)) and (S[I] in ['0'..'9']) do
        Inc(I);
      Result.Fraction := Copy(S, Start, I - Start);
    end;
  end;
  if I <= Length(S) then
  begin
    Result.HasZone := True;
    if S[I] <> 'Z' then
    begin
      Negative := S[I] = '-';
      Inc(I);
      Result.Zone := Digits(S, I, 2) * 60;
      Inc(I);
      Result.Zone := Result.Zone + Digits(S, I, 2);
      if Negative then
        Result.Zone := -Result.Zone;
    end;
  end;
end;

{ days since 1970-01-01 of a proleptic Gregorian date }
function DaysFromCivil(Y, M, D: Integer): Integer;
var
  Era, Yoe, Doy, Doe: Integer;
begin
  if M <= 2 then
    Dec(Y);
  if Y >= 0 then
    Era := Y div 400
  else
    Era := (Y - 399) div 400;
  Yoe := Y - Era * 400;
  if M > 2 then
    Doy := (153 * (M - 3) + 2) div 5 + D - 1
  else
    Doy := (153 * (M + 9) + 2) div 5 + D - 1;
  Doe := Yoe * 365 + Yoe div 4 - Yoe div 100 + Doy;
  Result := Era * 146097 + Doe - 719468;
end;

{ a year with the same calendar (the Gregorian calendar repeats every 400
  years), small enough for DaysFromCivil; the year is astronomical, as
  Saxon formats negative years (tests/data/xslt/format-ampm) }
function Cycle400(Y: Integer): Integer;
begin
  Result := (Y mod 400 + 400) mod 400 + 2000;
end;

{ 1 = Monday ... 7 = Sunday }
function DayOfWeek(Y, M, D: Integer): Integer;
var
  Z: Integer;
begin
  Y := Cycle400(Y);
  Z := DaysFromCivil(Y, M, D);
  Result := ((Z + 3) mod 7 + 7) mod 7 + 1;
end;

function DayOfYear(Y, M, D: Integer): Integer;
begin
  Y := Cycle400(Y);
  Result := DaysFromCivil(Y, M, D) - DaysFromCivil(Y, 1, 1) + 1;
end;

function WeeksInYear(Y: Integer): Integer;

  { floor division (also for years before 1) }
  function FloorDiv(A, B: Integer): Integer;
  begin
    Result := A div B;
    if (A mod B <> 0) and (A < 0) then
      Dec(Result);
  end;

  function P(X: Integer): Integer;
  begin
    Result := ((X + FloorDiv(X, 4) - FloorDiv(X, 100) + FloorDiv(X, 400)) mod 7 + 7) mod 7;
  end;

begin
  Y := Cycle400(Y);
  if (P(Y) = 4) or (P(Y - 1) = 3) then
    Result := 53
  else
    Result := 52;
end;

{ the ISO 8601 week number }
function IsoWeek(Y, M, D: Integer): Integer;
begin
  Result := (DayOfYear(Y, M, D) - DayOfWeek(Y, M, D) + 10) div 7;
  if Result < 1 then
    Result := WeeksInYear(Y - 1)
  else if Result > WeeksInYear(Y) then
    Result := 1;
end;

function Roman(N: Integer): TLandrixXmlUtf8;
const
  Values: array[0..12] of Integer = (1000, 900, 500, 400, 100, 90, 50, 40, 10, 9, 5, 4, 1);
  Symbols: array[0..12] of string = ('M', 'CM', 'D', 'CD', 'C', 'XC', 'L', 'XL', 'X', 'IX', 'V', 'IV', 'I');
var
  I: Integer;
begin
  Result := '';
  if (N <= 0) or (N > 9999) then
  begin
    Result := LandrixXmlStringToUtf8(IntToStr(N));
    Exit;
  end;
  for I := 0 to 12 do
    while N >= Values[I] do
    begin
      Result := Result + LandrixXmlStringToUtf8(Symbols[I]);
      Dec(N, Values[I]);
    end;
end;

function Upper8(const S: TLandrixXmlUtf8): TLandrixXmlUtf8;
var
  I: Integer;
begin
  Result := S;
  for I := 1 to Length(Result) do
    if Result[I] in ['a'..'z'] then
      Result[I] := AnsiChar(Ord(Result[I]) - 32);
end;

function Lower8(const S: TLandrixXmlUtf8): TLandrixXmlUtf8;
var
  I: Integer;
begin
  Result := S;
  for I := 1 to Length(Result) do
    if Result[I] in ['A'..'Z'] then
      Result[I] := AnsiChar(Ord(Result[I]) + 32);
end;

const
  UnitWords: array[0..19] of string = ('Zero', 'One', 'Two', 'Three', 'Four', 'Five', 'Six', 'Seven', 'Eight',
    'Nine', 'Ten', 'Eleven', 'Twelve', 'Thirteen', 'Fourteen', 'Fifteen', 'Sixteen', 'Seventeen', 'Eighteen',
    'Nineteen');
  OrdinalUnitWords: array[0..19] of string = ('Zeroth', 'First', 'Second', 'Third', 'Fourth', 'Fifth', 'Sixth',
    'Seventh', 'Eighth', 'Ninth', 'Tenth', 'Eleventh', 'Twelfth', 'Thirteenth', 'Fourteenth', 'Fifteenth',
    'Sixteenth', 'Seventeenth', 'Eighteenth', 'Nineteenth');
  TenWords: array[2..9] of string = ('Twenty', 'Thirty', 'Forty', 'Fifty', 'Sixty', 'Seventy', 'Eighty',
    'Ninety');
  OrdinalTenWords: array[2..9] of string = ('Twentieth', 'Thirtieth', 'Fortieth', 'Fiftieth', 'Sixtieth',
    'Seventieth', 'Eightieth', 'Ninetieth');

{ the words of N below a thousand, a million or a billion (Scale) and
  the rest: "and" before a rest below 100 (as Saxon) }
function ScaleWords(N, Scale: Int64; const Name: string; Ordinal: Boolean): TLandrixXmlUtf8; forward;

function XPathNumberWords(N: Int64; Ordinal: Boolean): TLandrixXmlUtf8;
begin
  if N >= 1000000000 then
    Result := ScaleWords(N, 1000000000, 'Billion', Ordinal)
  else if N >= 1000000 then
    Result := ScaleWords(N, 1000000, 'Million', Ordinal)
  else if N >= 1000 then
    Result := ScaleWords(N, 1000, 'Thousand', Ordinal)
  else if N >= 100 then
  begin
    Result := XPathNumberWords(N div 100, False) + ' Hundred';
    if N mod 100 = 0 then
    begin
      if Ordinal then
        Result := Result + 'th';
    end
    else
      Result := Result + ' and ' + XPathNumberWords(N mod 100, Ordinal);
  end
  else if N < 20 then
  begin
    if N < 0 then
      N := 0;
    if Ordinal then
      Result := LandrixXmlStringToUtf8(OrdinalUnitWords[Integer(N)])
    else
      Result := LandrixXmlStringToUtf8(UnitWords[Integer(N)]);
  end
  else if N mod 10 = 0 then
  begin
    if Ordinal then
      Result := LandrixXmlStringToUtf8(OrdinalTenWords[Integer(N div 10)])
    else
      Result := LandrixXmlStringToUtf8(TenWords[Integer(N div 10)]);
  end
  else if Ordinal then
    Result := LandrixXmlStringToUtf8(TenWords[Integer(N div 10)] + '-' + OrdinalUnitWords[Integer(N mod 10)])
  else
    Result := LandrixXmlStringToUtf8(TenWords[Integer(N div 10)] + ' ' + UnitWords[Integer(N mod 10)]);
end;

function ScaleWords(N, Scale: Int64; const Name: string; Ordinal: Boolean): TLandrixXmlUtf8;
var
  Rest: Int64;
begin
  Result := XPathNumberWords(N div Scale, False) + ' ' + LandrixXmlStringToUtf8(Name);
  Rest := N mod Scale;
  if Rest = 0 then
  begin
    if Ordinal then
      Result := Result + 'th';
  end
  else if Rest < 100 then
    Result := Result + ' and ' + XPathNumberWords(Rest, Ordinal)
  else
    Result := Result + ' ' + XPathNumberWords(Rest, Ordinal);
end;

function XPathWordsCase(const Words, Token: TLandrixXmlUtf8): TLandrixXmlUtf8;
begin
  if Token = 'W' then
    Result := Upper8(Words)
  else if Token = 'w' then
    Result := Lower8(Words)
  else
    Result := Words;
end;

function XPathOrdinalSuffix(N: Integer): TLandrixXmlUtf8;
begin
  N := Abs(N);
  if (N mod 100 >= 11) and (N mod 100 <= 13) then
    Result := 'th'
  else
    case N mod 10 of
      1: Result := 'st';
      2: Result := 'nd';
      3: Result := 'rd';
    else
      Result := 'th';
    end;
end;

function XPathLetters(N: Int64; First: AnsiChar): TLandrixXmlUtf8;
var
  Base: Integer;
  Last: AnsiChar;
  Digit: TLandrixXmlUtf8;
begin
  Result := '';
  if N <= 0 then
  begin
    Result := LandrixXmlStringToUtf8(IntToStr(N));
    Exit;
  end;
  if First in ['A'..'Z'] then
    Last := 'Z'
  else
    Last := 'z';
  Base := Ord(Last) - Ord(First) + 1;
  { a single letter (z, Z) repeats N times: digits beyond 9999, as roman
    numerals }
  if (Base = 1) and (N > 9999) then
  begin
    Result := LandrixXmlStringToUtf8(IntToStr(N));
    Exit;
  end;
  while N > 0 do
  begin
    Dec(N);
    Digit := 'a';
    Digit[1] := AnsiChar(Ord(First) + Integer(N mod Base));
    Result := Digit + Result;
    N := N div Base;
  end;
end;

function XPathIsLanguage(const S: TLandrixXmlUtf8): Boolean;
var
  I, Run: Integer;
  First: Boolean;
begin
  Result := False;
  Run := 0;
  First := True;
  for I := 1 to Length(S) do
    if S[I] = '-' then
    begin
      if Run = 0 then
        Exit;
      Run := 0;
      First := False;
    end
    else if (S[I] in ['a'..'z', 'A'..'Z']) or not First and (S[I] in ['0'..'9']) then
    begin
      Inc(Run);
      if Run > 8 then
        Exit;
    end
    else
      Exit;
  Result := Run > 0;
end;

function Pad(const S: TLandrixXmlUtf8; Width: Integer; C: AnsiChar; Left: Boolean): TLandrixXmlUtf8;
var
  Fill: TLandrixXmlUtf8;
  I: Integer;
begin
  Result := S;
  if Length(Result) >= Width then
    Exit;
  Fill := '';
  SetLength(Fill, Width - Length(Result));
  for I := 1 to Length(Fill) do
    Fill[I] := C;
  if Left then
    Result := Fill + Result
  else
    Result := Result + Fill;
end;

{ --- format-integer ----------------------------------------------------- }

{ N (1 or more) in the 25 code points from First on (the Greek alphabet
  with the final sigma; the capital there is the unassigned U+03A2, as
  Saxon writes it: case number-greek) as a bijective numeral }
function GreekLetters(N: Int64; First: Integer): TLandrixXmlUtf8;
var
  Point: TLandrixXmlCodePoints;
begin
  Result := '';
  Point := nil;
  SetLength(Point, 1);
  while N > 0 do
  begin
    Dec(N);
    Point[0] := First + Integer(N mod 25);
    Result := LandrixXmlCodePointsToUtf8(Point, 0, 1) + Result;
    N := N div 25;
  end;
end;

{ the integer of the digits D (no sign, no leading zero); False beyond
  the Int64 range }
function DigitsToInt64(const D: TLandrixXmlUtf8; out V: Int64): Boolean;
var
  I: Integer;
  Digit: Int64;
begin
  V := 0;
  Result := (Length(D) < 19) or ((Length(D) = 19) and (D <= TLandrixXmlUtf8('9223372036854775807')));
  if not Result then
    Exit;
  for I := 1 to Length(D) do
  begin
    Digit := Ord(D[I]);
    Dec(Digit, Ord('0'));
    V := V * 10 + Digit;
  end;
end;

{ the zero of the decimal digit C: digit families come in runs of ten
  code points, so the offset from the start of the run of Nd characters
  (several families may follow each other) gives the digit value }
function DigitZero(C: Integer): Integer;
var
  Start: Integer;
begin
  Start := C;
  while (Start > 0) and (C - Start < 1000) and (LandrixXmlUnicodeCategory(Start - 1) = xucNd) do
    Dec(Start);
  Result := C - (C - Start) mod 10;
end;

{ the English ordinal suffix of the digits D }
function DigitsSuffix(const D: TLandrixXmlUtf8): TLandrixXmlUtf8;
var
  N: Integer;
begin
  N := Ord(D[Length(D)]) - Ord('0');
  if Length(D) > 1 then
    Inc(N, 10 * (Ord(D[Length(D) - 1]) - Ord('0')));
  Result := XPathOrdinalSuffix(N);
end;

function XPathFormatInteger(const Value, Picture: TLandrixXmlUtf8; Rules40: Boolean): TLandrixXmlUtf8;
var
  P, Output: TLandrixXmlCodePoints;
  SepBefore, SepChar: array of Integer;
  Len, TokenEnd, Semi, I, J, C, Zero, Mandatory, Signs, SepCount, Interval, Count, FirstDigit, Radix: Integer;
  Cat: TLandrixXmlUnicodeCategory;
  Ordinal, Alphabetic, Negative, Fits, HasDigit, PrevSep, Regular: Boolean;
  D, S, Style: TLandrixXmlUtf8;
  N: Int64;

  procedure Bad(const Msg: string);
  begin
    Fail('FODF1310', 'format-integer(): ' + Msg + ' in the picture "' + LandrixXmlUtf8ToString(Picture) + '"');
  end;

  { the format modifier from P[First] on: ([co](\(.*\))?)?[at]?, as
    Saxon checks it (the parentheses may be empty, no CR or LF inside) }
  procedure CheckModifier(First: Integer);
  var
    K, Close, Q: Integer;
  begin
    K := First;
    if (K < Len) and ((P[K] = Ord('c')) or (P[K] = Ord('o'))) then
    begin
      Ordinal := P[K] = Ord('o');
      Inc(K);
      if (K < Len) and (P[K] = Ord('(')) then
      begin
        { the closing parenthesis ends the modifier or comes before a or t }
        Close := -1;
        if P[Len - 1] = Ord(')') then
          Close := Len - 1
        else if (Len - 2 > K) and ((P[Len - 1] = Ord('a')) or (P[Len - 1] = Ord('t'))) and
          (P[Len - 2] = Ord(')')) then
          Close := Len - 2;
        if Close < K + 1 then
          Bad('a format modifier with an unclosed parenthesis');
        for Q := K + 1 to Close - 1 do
          if (P[Q] = 10) or (P[Q] = 13) then
            Bad('a line break in the format modifier');
        K := Close + 1;
      end;
    end;
    if (K < Len) and ((P[K] = Ord('a')) or (P[K] = Ord('t'))) then
    begin
      Alphabetic := P[K] = Ord('a');
      Inc(K);
    end;
    if K < Len then
      Bad('an invalid format modifier');
  end;

  { XPath 4.0: the radix before a "^", 0 without one: an integer from 2 to
    36 without leading zeros, and an x or X in the token after it. It is
    taken off P }
  function PictureRadix: Integer;
  var
    K, First: Integer;
    HasX: Boolean;
  begin
    Result := 0;
    First := 0;
    while (First < TokenEnd) and (First < 2) and (P[First] >= Ord('0')) and (P[First] <= Ord('9')) do
    begin
      Result := Result * 10 + P[First] - Ord('0');
      Inc(First);
    end;
    HasX := False;
    if (First < TokenEnd) and (P[First] = Ord('^')) and (P[0] <> Ord('0')) and (Result >= 2) and
      (Result <= 36) then
      for K := First + 1 to TokenEnd - 1 do
        if (P[K] = Ord('x')) or (P[K] = Ord('X')) then
          HasX := True;
    if not HasX then
    begin
      Result := 0;
      Exit;
    end;
    Inc(First);
    for K := First to TokenEnd - 1 do
      P[K - First] := P[K];
    Dec(TokenEnd, First);
  end;

  { the digits D in the radix Radix; Upper: with upper-case letters }
  function InRadix(Upper: Boolean): TLandrixXmlUtf8;
  var
    Rest: TLandrixXmlUtf8;
    K, Digit, Lead: Integer;
  begin
    Result := '';
    Rest := D;
    repeat
      { divided by the radix, digit by digit }
      Digit := 0;
      for K := 1 to Length(Rest) do
      begin
        Digit := Digit * 10 + Ord(Rest[K]) - Ord('0');
        Rest[K] := AnsiChar(Ord('0') + Digit div Radix);
        Digit := Digit mod Radix;
      end;
      Lead := 1;
      while (Lead <= Length(Rest)) and (Rest[Lead] = '0') do
        Inc(Lead);
      Delete(Rest, 1, Lead - 1);
      if Digit < 10 then
        Inc(Digit, Ord('0'))
      else if Upper then
        Inc(Digit, Ord('A') - 10)
      else
        Inc(Digit, Ord('a') - 10);
      Insert('0', Result, 1);
      Result[1] := AnsiChar(Digit);
    until Rest = '';
  end;

  { a token without a sequence of its own: the value in ASCII digits, at
    least as many as the token has characters, with the ordinal suffix
    (as Saxon) }
  function Plain: TLandrixXmlUtf8;
  begin
    Result := Pad(D, TokenEnd, '0', True);
    if Ordinal then
      Result := Result + DigitsSuffix(D);
  end;

begin
  P := LandrixXmlUtf8ToCodePoints(Picture);
  Output := nil;
  SepBefore := nil;
  SepChar := nil;
  Len := Integer(Length(P));
  Ordinal := False;
  Alphabetic := False;
  Semi := -1;
  for I := Len - 1 downto 0 do
    if P[I] = Ord(';') then
    begin
      Semi := I;
      Break;
    end;
  TokenEnd := Len;
  if Semi >= 0 then
  begin
    TokenEnd := Semi;
    CheckModifier(Semi + 1);
  end;
  if TokenEnd = 0 then
    Bad('an empty format token');
  Negative := (Value <> '') and (Value[1] = '-');
  if Negative then
    D := Copy(Value, 2, MaxInt)
  else
    D := Value;
  Fits := DigitsToInt64(D, N);
  if Rules40 then
    Radix := PictureRadix
  else
    Radix := 0;
  HasDigit := Radix > 0;
  for I := 0 to TokenEnd - 1 do
    if LandrixXmlUnicodeCategory(P[I]) = xucNd then
      HasDigit := True;
  if HasDigit then
  begin
    { a decimal digit pattern: digits of one family, # before them,
      grouping separators (no letter or number) between signs }
    Zero := -1;
    FirstDigit := 0;
    Mandatory := 0;
    Signs := 0;
    SepCount := 0;
    PrevSep := False;
    for I := 0 to TokenEnd - 1 do
    begin
      C := P[I];
      Cat := LandrixXmlUnicodeCategory(C);
      if (Radix > 0) and ((C = Ord('x')) or (C = Ord('X'))) then
      begin
        if (FirstDigit <> 0) and (FirstDigit <> C) then
          Bad('both x and X');
        FirstDigit := C;
        Zero := Ord('0');
        Inc(Mandatory);
        Inc(Signs);
        PrevSep := False;
      end
      else if (Cat = xucNd) and (Radix = 0) then
      begin
        if Zero < 0 then
        begin
          Zero := DigitZero(C);
          FirstDigit := C;
        end
        else if DigitZero(C) <> Zero then
          Bad('digits of different families');
        Inc(Mandatory);
        Inc(Signs);
        PrevSep := False;
      end
      else if C = Ord('#') then
      begin
        if Mandatory > 0 then
          Bad('# after a digit');
        Inc(Signs);
        PrevSep := False;
      end
      else if Cat in LandrixXmlCategoriesL + LandrixXmlCategoriesN then
        Bad('a letter or a number other than a digit in a decimal digit pattern')
      else
      begin
        if (I = 0) or (I = TokenEnd - 1) or PrevSep then
          Bad('a grouping separator at the start, at the end or after another');
        SetLength(SepBefore, SepCount + 1);
        SetLength(SepChar, SepCount + 1);
        SepBefore[SepCount] := Signs;
        SepChar[SepCount] := C;
        Inc(SepCount);
        PrevSep := True;
      end;
    end;
    { regular grouping: one separator at N, 2N, 3N ... signs from the
      right and no more than N signs before the first; then repeated to
      the left }
    Interval := 0;
    Regular := SepCount > 0;
    if Regular then
    begin
      Interval := Signs - SepBefore[SepCount - 1];
      for I := 0 to SepCount - 1 do
        if SepChar[I] <> SepChar[0] then
          Regular := False;
      for I := 0 to SepCount - 2 do
        if SepBefore[I + 1] - SepBefore[I] <> Interval then
          Regular := False;
      if SepBefore[0] > Interval then
        Regular := False;
    end;
    if Radix > 0 then
      S := Pad(InRadix(FirstDigit = Ord('X')), Mandatory, '0', True)
    else
      S := Pad(D, Mandatory, '0', True);
    SetLength(Output, 2 * Length(S));
    Count := 0;
    J := 0;
    { irregular: the separators from the right, SepCount - 1 down to 0 }
    C := SepCount - 1;
    for I := Length(S) downto 1 do
    begin
      { the separator after this digit (J digits are to its right) }
      if J > 0 then
      begin
        if Regular then
        begin
          if J mod Interval = 0 then
          begin
            Output[Count] := SepChar[0];
            Inc(Count);
          end;
        end
        else if (C >= 0) and (Signs - SepBefore[C] = J) then
        begin
          Output[Count] := SepChar[C];
          Inc(Count);
          Dec(C);
        end;
      end;
      Output[Count] := Zero + Ord(S[I]) - Ord('0');
      Inc(Count);
      Inc(J);
    end;
    { the code points were written from the right }
    for I := 0 to Count div 2 - 1 do
    begin
      C := Output[I];
      Output[I] := Output[Count - 1 - I];
      Output[Count - 1 - I] := C;
    end;
    Result := LandrixXmlCodePointsToUtf8(Output, 0, Count);
    { Saxon adds the suffix only when the first digit is an ASCII 0 or 1,
      XPath 4.0 always }
    if Ordinal and ((FirstDigit = Ord('0')) or (FirstDigit = Ord('1')) or Rules40) then
      Result := Result + DigitsSuffix(D);
  end
  else
  begin
    C := P[0];
    if Rules40 and (TokenEnd > 1) and (C < 128) and not ((TokenEnd = 2) and (C = Ord('W')) and (P[1] = Ord('w'))) then
      { no numbering sequence: as the token 1 }
    begin
      Result := D;
      if Ordinal then
        Result := Result + DigitsSuffix(D);
    end
    else if (C = Ord('w')) or (C = Ord('W')) then
    begin
      if Fits then
      begin
        { w and W alone; any longer token is Ww (as Saxon) }
        Style := 'Ww';
        if (TokenEnd = 1) and (C = Ord('W')) then
          Style := 'W'
        else if TokenEnd = 1 then
          Style := 'w';
        Result := XPathWordsCase(XPathNumberWords(N, Ordinal), Style);
      end
      else
        Result := Plain;
    end
    else if ((C = Ord('i')) or (C = Ord('I'))) and not Alphabetic then
    begin
      if Fits and (N <= 9999) then
      begin
        Result := Roman(Integer(N));
        if C = Ord('i') then
          Result := Lower8(Result);
      end
      else
        Result := D;
    end
    else if (C = Ord('x')) or (C = Ord('X')) then
      { Saxon writes digits }
      Result := Plain
    else if (C < 128) and (AnsiChar(C) in ['A'..'Z', 'a'..'z']) then
    begin
      if not Fits then
        Result := D
      else if (N = 0) and (C <> Ord('a')) and (C <> Ord('A')) and (C <> Ord('i')) and (C <> Ord('I')) then
        { zero: digits, except for a, A, i and I (as Saxon) }
        Result := Plain
      else
        Result := XPathLetters(N, AnsiChar(C));
    end
    else if (C = $0391) or (C = $03B1) then
    begin
      if not Fits or (N = 0) then
        Result := D
      else
        Result := GreekLetters(N, C);
    end
    else if ((C < $1100) and (LandrixXmlUnicodeCategory(C) in LandrixXmlCategoriesL)) or
      (C = $2460) or (C = $2474) or (C = $2488) or (C = $24F5) or (C = $2776) or (C = $2780) or
      (C = $278A) or (C = $3220) or (C = $3280) or (C = $3042) or (C = $3044) or (C = $30A2) or
      (C = $30A4) or (C = $4E00) or (C = $10107) or (C = $10E60) or (C = $1F102) then
      Unsupported('the number format token "' +
        LandrixXmlUtf8ToString(LandrixXmlCodePointsToUtf8(P, 0, TokenEnd)) + '"')
    else
      Result := Plain;
  end;
  if Negative then
    Result := '-' + Result;
end;

function XPathFormatNumberToken(const Digits, Token, GroupSep: TLandrixXmlUtf8; GroupSize: Integer;
  Ordinal, Alphabetic: Boolean): TLandrixXmlUtf8;
var
  P: TLandrixXmlCodePoints;
  S, Digit, Modifier: TLandrixXmlUtf8;
  First, Zero, Width, I, K: Integer;
  N: Int64;
begin
  P := LandrixXmlUtf8ToCodePoints(Token);
  First := P[0];
  Width := Integer(Length(P));
  Zero := -1;
  if (First < $80) and (AnsiChar(First) in ['0'..'9', 'x', 'X']) then
    { x and X are digits too (Saxon) }
    Zero := Ord('0')
  else if (First >= $80) and (LandrixXmlUnicodeCategory(First) = xucNd) then
    Zero := DigitZero(First);
  if Zero < 0 then
  begin
    Modifier := '';
    if Ordinal and DigitsToInt64(Digits, N) then
      Modifier := 'o';
    if Alphabetic then
      Modifier := Modifier + 'a';
    { without the other characters, which count for words only (W and w are
      words in upper and lower case, a longer token in title case) }
    S := Token;
    if First >= $80 then
      S := LandrixXmlCodePointsToUtf8(P, 0, 1)
    else if (First <> Ord('W')) and (First <> Ord('w')) then
      S := Copy(Token, 1, 1)
    else if Width > 1 then
      S := 'Ww';
    if Modifier <> '' then
      S := S + ';' + Modifier;
    Result := XPathFormatInteger(Digits, S);
    Exit;
  end;
  Result := Pad(Digits, Width, '0', True);
  if (Zero <> Ord('0')) or (GroupSep <> '') and (GroupSize > 0) then
  begin
    S := '';
    SetLength(P, 1);
    K := 0;
    for I := Length(Result) downto 1 do
    begin
      if (K > 0) and (GroupSize > 0) and (K mod GroupSize = 0) then
        S := GroupSep + S;
      if Zero = Ord('0') then
        Digit := Copy(Result, I, 1)
      else
      begin
        P[0] := Zero + Ord(Result[I]) - Ord('0');
        Digit := LandrixXmlCodePointsToUtf8(P, 0, 1);
      end;
      S := Digit + S;
      Inc(K);
    end;
    Result := S;
  end;
  if Ordinal and (First < $80) and (AnsiChar(First) in ['0', '1', 'x', 'X']) and DigitsToInt64(Digits, N) then
    Result := Result + DigitsSuffix(Digits);
end;

{ the presentation of a name: N upper case, n lower case, Nn title case;
  the maximum width cuts, the minimum pads with spaces }
function NameValue(const Name, Token: TLandrixXmlUtf8; MinW, MaxW: Integer): TLandrixXmlUtf8;
begin
  if Token = 'N' then
    Result := Upper8(Name)
  else if Token = 'n' then
    Result := Lower8(Name)
  else
    Result := Name;
  if (MaxW > 0) and (Length(Result) > MaxW) then
    Result := Copy(Result, 1, MaxW);
  Result := Pad(Result, MinW, ' ', False);
end;

{ the name of day N within the maximum width as Saxon shortens it: the
  longest of its forms that fits, else the shortest. With a maximum of 2
  and a smaller minimum Saxon writes one letter for Monday, Wednesday
  and Friday; here they are Mo, We, Fr like the other days
  (Saxon difference: dayname-max-width) }
function DayName(N, MaxW: Integer): TLandrixXmlUtf8;
var
  Forms, F: string;
  K: Integer;
begin
  Result := LandrixXmlStringToUtf8(DayNames[N]);
  if (MaxW <= 0) or (Length(Result) <= MaxW) then
    Exit;
  Forms := DayForms[N] + '|';
  Result := '';
  while Forms <> '' do
  begin
    K := Pos('|', Forms);
    F := Copy(Forms, 1, K - 1);
    Delete(Forms, 1, K);
    if (Result = '') or (Length(F) <= MaxW) then
      Result := LandrixXmlStringToUtf8(F);
  end;
end;

{ the name of month N within the maximum width: cut, but to three
  letters at least (as Saxon) }
function MonthName(N, MaxW: Integer): TLandrixXmlUtf8;
begin
  Result := LandrixXmlStringToUtf8(MonthNames[N]);
  if MaxW <= 0 then
    Exit;
  if MaxW < 3 then
    MaxW := 3;
  Result := Copy(Result, 1, MaxW);
end;

{ a number (0 or more) in a decimal format token (its digits the minimum
  width), as a roman numeral, in letters or in words; Ordinal: an
  ordinal (not for roman numerals and letters, as Saxon) }
function NumberValue(N: Integer; const Token: TLandrixXmlUtf8; MinW, MaxW: Integer; IsYear,
  Ordinal: Boolean): TLandrixXmlUtf8;
var
  I, Width, Pads, Limit: Integer;
  Words, IsRoman: Boolean;
begin
  IsRoman := (Token = 'I') or (Token = 'i');
  Words := (Token = 'W') or (Token = 'w') or (Token = 'Ww');
  Width := 0;
  Pads := 0;
  if not Words and not IsRoman and (Token <> 'a') and (Token <> 'A') then
  begin
    for I := 1 to Length(Token) do
      if Token[I] in ['0'..'9'] then
        Inc(Width)
      else if (I > 1) and (Token[I] in ['A'..'Z', 'a'..'z']) then
        { a letter after a digit says nothing, but counts for the width of
          the number (as Saxon) }
        Inc(Pads)
      else
        Unsupported('the format token "' + LandrixXmlUtf8ToString(Token) + '"');
    if Width = 0 then
      Unsupported('the format token "' + LandrixXmlUtf8ToString(Token) + '"');
  end;
  { a year is cut to the width of a token with two digits or more, or to
    the maximum width: its last digits as a number (Saxon) }
  if IsYear and (MaxW < 0) and (Width >= 2) then
    MaxW := Width;
  if IsYear and (MaxW > 0) and (MaxW <= 9) then
  begin
    Limit := 1;
    for I := 1 to MaxW do
      Limit := Limit * 10;
    N := N mod Limit;
  end;
  if IsRoman then
  begin
    Result := Roman(N);
    if Token = 'i' then
      Result := Lower8(Result);
    { spaces after it up to the minimum width }
    Result := Pad(Result, MinW, ' ', False);
    Exit;
  end;
  Inc(Width, Pads);
  if Words or (Width = 0) then
  begin
    if Words then
      Result := XPathWordsCase(XPathNumberWords(N, Ordinal), Token)
    else
      Result := XPathLetters(N, Token[1]);
    { Saxon pads words and letters to a minimum width with U+FFFF }
    if Length(Result) < MinW then
      Unsupported('a minimum width longer than words or letters');
    Exit;
  end;
  Result := LandrixXmlStringToUtf8(IntToStr(N));
  if MinW > Width then
    Width := MinW;
  Result := Pad(Result, Width, '0', True);
  if Ordinal then
    Result := Result + XPathOrdinalSuffix(N);
end;

{ a time zone: tokens "01:01" (the default), "00:00", "0000", "01", "0",
  also another separator than the colon ("00.00"): one or two digits are
  the hours, of more the last two the minutes. More than two hour digits
  are two (as Saxon) }
function ZoneValue(Minutes: Integer; const Token: TLandrixXmlUtf8): TLandrixXmlUtf8;
var
  H, M, I, Colon, HourDigits: Integer;
  Sign: TLandrixXmlUtf8;
begin
  if Minutes < 0 then
    Sign := '-'
  else
    Sign := '+';
  H := Abs(Minutes) div 60;
  M := Abs(Minutes) mod 60;
  Colon := 0;
  for I := Length(Token) downto 1 do
    if not (Token[I] in ['0'..'9']) then
      Colon := I;
  if Colon > 0 then
    HourDigits := Colon - 1
  else if Length(Token) >= 3 then
    { hours and minutes: H(H)MM }
    HourDigits := Length(Token) - 2
  else
    HourDigits := Length(Token);
  if HourDigits > 2 then
    HourDigits := 2;
  Result := Sign + Pad(LandrixXmlStringToUtf8(IntToStr(H)), HourDigits, '0', True);
  if Colon > 0 then
    Result := Result + Copy(Token, Colon, 1) + Pad(LandrixXmlStringToUtf8(IntToStr(M)), 2, '0', True)
  else if Length(Token) >= 3 then
    Result := Result + Pad(LandrixXmlStringToUtf8(IntToStr(M)), 2, '0', True)
  else if M <> 0 then
    Result := Result + ':' + Pad(LandrixXmlStringToUtf8(IntToStr(M)), 2, '0', True);
end;

{ S as a decimal number of up to 6 digits, -1 if it is none }
function DecimalOf(const S: TLandrixXmlUtf8): Integer;
var
  I: Integer;
begin
  Result := -1;
  if (S = '') or (Length(S) > 6) then
    Exit;
  for I := 1 to Length(S) do
    if not (S[I] in ['0'..'9']) then
      Exit;
  Result := StrToInt(LandrixXmlUtf8ToString(S));
end;

{ The parts of a variable marker after the component: the format token with
  its modifiers and the width. MaxW: -1 without a width modifier, 0 for
  "*"; MinW: 0 for none. Checks that the value has the component. }
procedure SplitMarker(const Spec: TLandrixXmlUtf8; const D: TDateParts; out Token: TLandrixXmlUtf8;
  out MinW, MaxW: Integer);
var
  C: AnsiChar;
  Width, MinS, MaxS: TLandrixXmlUtf8;
  K: Integer;
begin
  C := Spec[1];
  Token := Copy(Spec, 2, MaxInt);
  Width := '';
  { the width after the last comma (the token may hold commas); bytes,
    not characters }
  K := Length(Token);
  while (K > 0) and (Token[K] <> ',') do
    Dec(K);
  if K > 0 then
  begin
    Width := Copy(Token, K + 1, MaxInt);
    Token := Copy(Token, 1, K - 1);
    { "[D1,,2]": a token that ends with a comma }
    if (Token <> '') and (Token[Length(Token)] = ',') then
      Fail('FOFD1340', 'a bad width modifier in a picture');
  end;
  MinW := 0;
  MaxW := -1;
  if K > 0 then
  begin
    K := 1;
    while (K <= Length(Width)) and (Width[K] <> '-') do
      Inc(K);
    if K > Length(Width) then
      K := 0;
    if K > 0 then
    begin
      MinS := Copy(Width, 1, K - 1);
      MaxS := Copy(Width, K + 1, MaxInt);
    end
    else
    begin
      MinS := Width;
      MaxS := '*';
    end;
    MaxW := 0;
    if MinS <> '*' then
      MinW := DecimalOf(MinS);
    if MaxS <> '*' then
      MaxW := DecimalOf(MaxS);
    if (MinW < 0) or (MaxW < 0) or (MinS <> '*') and (MinW = 0) or (MaxS <> '*') and (MaxW = 0) or
      (MaxW > 0) and (MaxW < MinW) then
      Fail('FOFD1340', 'a bad width modifier "' + LandrixXmlUtf8ToString(Width) + '" in a picture');
  end;
  if (C in ['Y', 'M', 'D', 'd', 'F', 'W', 'w', 'C', 'E']) and not D.HasDate or
    (C in ['H', 'h', 'P', 'm', 's', 'f']) and not D.HasTime then
    Fail('FOFD1350', 'the component "' + LandrixXmlUtf8ToString(Copy(Spec, 1, 1)) + '" is not available');
end;

{ one variable marker (without brackets and white space) }
function Marker(const Spec: TLandrixXmlUtf8; const D: TDateParts): TLandrixXmlUtf8;
var
  C: AnsiChar;
  Token: TLandrixXmlUtf8;
  K, MinW, MaxW, N: Integer;
  Ordinal, Traditional: Boolean;
begin
  Result := '';
  Ordinal := False;
  Traditional := False;
  if Spec = '' then
    Fail('FOFD1340', 'an empty variable marker in a picture');
  C := Spec[1];
  SplitMarker(Spec, D, Token, MinW, MaxW);
  if (Token <> '') and (Token[Length(Token)] in ['o', 't', 'c']) and (Length(Token) > 1) then
  begin
    Ordinal := Token[Length(Token)] = 'o';
    { "traditional" matters for a time zone only: Z for UTC }
    Traditional := Token[Length(Token)] = 't';
    { Saxon writes words with "c" in title case whatever the token }
    if (Token[Length(Token)] = 'c') and (Token[1] in ['W', 'w']) then
      Unsupported('words with the modifier "c" in a picture');
    Token := Copy(Token, 1, Length(Token) - 1);
  end
  { a modifier or x alone is no format token: decimal digits (as Saxon;
    for a time zone and am/pm the default) }
  else if (Token = 'o') or (Token = 't') or ((Token = 'x') or (Token = 'X')) and not (C in ['P', 'Z', 'z']) then
  begin
    Traditional := Token = 't';
    if C in ['P', 'Z', 'z', 'C', 'E'] then
      Token := ''
    else
      Token := '1';
  end;
  case C of
    'Y', 'M', 'D', 'd', 'W', 'H', 'h', 'm', 's':
      begin
        case C of
          'Y': N := Abs(D.Year);
          'M': N := D.Month;
          'D': N := D.Day;
          'd': N := DayOfYear(D.Year, D.Month, D.Day);
          'W': N := IsoWeek(D.Year, D.Month, D.Day);
          'H': N := D.Hour;
          'h':
            begin
              N := D.Hour mod 12;
              if N = 0 then
                N := 12;
            end;
          'm': N := D.Minute;
        else
          N := D.Second;
        end;
        if (C = 'M') and ((Token = 'N') or (Token = 'n') or (Token = 'Nn')) then
          Result := NameValue(MonthName(N, MaxW), Token, MinW, -1)
        else
        begin
          if Token = '' then
          begin
            if C in ['m', 's'] then
              Token := '01'
            else
              Token := '1';
          end;
          Result := NumberValue(N, Token, MinW, MaxW, C = 'Y', Ordinal);
        end;
      end;
    'F':
      begin
        N := DayOfWeek(D.Year, D.Month, D.Day);
        if Token = '' then
          Token := 'Nn';
        if (Token = 'N') or (Token = 'n') or (Token = 'Nn') then
          Result := NameValue(DayName(N, MaxW), Token, MinW, -1)
        else
          Result := NumberValue(N, Token, MinW, MaxW, False, Ordinal);
      end;
    'P':
      begin
        { a.m./p.m., upper case for N and Nn; a maximum width of 2 or 3
          gives the two letters without the dots (Nn: Am, Pm), a maximum
          of 1 the first letter, and the minimum width never pads: as
          Saxon writes them (case format-ampm-width) }
        if Token = '' then
          Token := 'n'
        else if (Token <> 'n') and (Token <> 'N') and (Token <> 'Nn') then
          Unsupported('the format token "' + LandrixXmlUtf8ToString(Token) + '" for am/pm');
        if D.Hour < 12 then
          Result := 'a'
        else
          Result := 'p';
        if (MaxW >= 1) and (MaxW <= 3) then
        begin
          if MaxW > 1 then
            Result := Result + 'm';
          if Token = 'Nn' then
            Result := Upper8(Copy(Result, 1, 1)) + Copy(Result, 2, MaxInt)
          else
            Result := NameValue(Result, Token, 0, -1);
        end
        else
        begin
          if Token = 'Nn' then
            Token := 'N';
          Result := NameValue(Result + '.m.', Token, 0, -1);
        end;
      end;
    'f':
      begin
        { the value's digits (microseconds, as Saxon keeps them) without
          trailing zeros, padded with zeros to the token's digits and the
          minimum width, cut to the maximum }
        Result := Copy(D.Fraction, 1, 6);
        while (Length(Result) > 1) and (Result[Length(Result)] = '0') do
          Delete(Result, Length(Result), 1);
        if Result = '' then
          Result := '0';
        N := 0;
        if (Token <> '') and (Token <> '1') then
          for K := 1 to Length(Token) do
            if (Token[K] = '0') or (Token[K] = '1') and (K = Length(Token)) then
              Inc(N)
            else
              Unsupported('the format token "' + LandrixXmlUtf8ToString(Token) + '" for fractional seconds');
        { at least the token's digits and the minimum width; at most the
          maximum width (not below the token's digits), without one the
          token's digits when it has two or more (as Saxon formats) }
        if MinW > N then
          Result := Pad(Result, MinW, '0', False)
        else
          Result := Pad(Result, N, '0', False);
        if (MaxW > 0) and (MaxW < N) then
          MaxW := N
        else if (MaxW < 0) and (N >= 2) then
          MaxW := N;
        if (MaxW > 0) and (Length(Result) > MaxW) then
          Result := Copy(Result, 1, MaxW);
      end;
    'Z', 'z':
      begin
        Result := '';
        if not D.HasZone then
          Exit;
        { the modifier "t": Z for UTC, without "GMT" }
        if Traditional and (D.Zone = 0) then
        begin
          Result := 'Z';
          Exit;
        end;
        { the offset as a name ("N", "n", "Nn"): the default form without
          "GMT", Z (z for "n") for UTC, whatever the width. A width
          modifier counts without a format token only: one hour digit
          for a minimum of 1 or "*", two otherwise; minutes of zero are
          left out when the maximum is at most the hour digits plus 2.
          All of it as Saxon writes them (case format-zone-name) }
        if (Token = 'N') or (Token = 'n') or (Token = 'Nn') then
        begin
          if D.Zone <> 0 then
            Result := ZoneValue(D.Zone, '01:01')
          else if Token = 'n' then
            Result := 'z'
          else
            Result := 'Z';
          Exit;
        end;
        if Token = '' then
        begin
          if MaxW < 0 then
            Token := '01:01'
          else
          begin
            if MinW >= 2 then
              Token := '01'
            else
              Token := '0';
            if (MaxW = 0) or (MaxW > Length(Token) + 2) then
              Token := Token + ':01';
          end;
        end;
        { digits and the separator, a colon or another punctuation character }
        for K := 1 to Length(Token) do
          if not (Token[K] in ['0'..'9', ':']) and ((K = 1) or
            not (Token[K] in ['!'..'@', '['..'`', '{'..'~'])) then
            Unsupported('the time zone format "' + LandrixXmlUtf8ToString(Token) + '"');
        Result := ZoneValue(D.Zone, Token);
        if C = 'z' then
          Result := 'GMT' + Result;
      end;
    'C':
      { whatever the format token and the width (as Saxon) }
      Result := 'Gregorian';
    'E':
      { the year 0 of XML Schema 1.1 is 1 BC }
      if D.Year <= 0 then
        Result := 'BC'
      else
        Result := 'AD';
  else
    if C = 'w' then
      Unsupported('the week in the month in a picture');
    Fail('FOFD1340', 'an unknown component "' + LandrixXmlUtf8ToString(Copy(Spec, 1, 1)) + '" in a picture');
  end;
end;

{ --- the pictures of XPath 4.0 (F&O 4.0 section 9.9.4) --------------------- }

{ the week of its month a day falls in: the weeks run from Monday to Sunday
  and belong to the month of their Thursday }
function WeekInMonth(Y, M, D: Integer): Integer;
begin
  Inc(D, 4 - DayOfWeek(Y, M, D));
  if D < 1 then
  begin
    { the Thursday is in the month before }
    if M = 1 then
      Inc(D, 31)
    else
      Inc(D, DaysFromCivil(Y, M, 1) - DaysFromCivil(Y, M - 1, 1));
  end
  else if (D > 28) and (M < 12) and (D > DaysFromCivil(Y, M + 1, 1) - DaysFromCivil(Y, M, 1)) or (D > 31) then
    D := 1;
  Result := (D - 1) div 7 + 1;
end;

{ Token has a decimal digit of any family }
function HasDigit40(const Token: TLandrixXmlCodePoints): Boolean;
var
  I: Integer;
begin
  Result := False;
  for I := 0 to Integer(Length(Token)) - 1 do
    if LandrixXmlUnicodeCategory(Token[I]) = xucNd then
      Result := True;
end;

{ Token, a decimal digit pattern, with at least MinW mandatory digits: the
  optional ones ("#") become such, those nearest to the digits first, then
  zeros of the family are added. FromLeft: the pattern of fractional
  seconds, whose optional digits follow the others. A pattern with a
  grouping separator (or a radix) stays as it is. Signs: the digit signs }
procedure WidenPattern40(var Token: TLandrixXmlCodePoints; MinW: Integer; FromLeft: Boolean; out Signs: Integer);
var
  I, K, Zero, Mandatory, Len: Integer;
  Plain: Boolean;
begin
  Signs := 0;
  Mandatory := 0;
  Zero := Ord('0');
  Plain := True;
  Len := Integer(Length(Token));
  for I := 0 to Len - 1 do
    if LandrixXmlUnicodeCategory(Token[I]) = xucNd then
    begin
      Zero := DigitZero(Token[I]);
      Inc(Mandatory);
      Inc(Signs);
    end
    else if Token[I] = Ord('#') then
      Inc(Signs)
    else
      Plain := False;
  if not Plain or (Mandatory >= MinW) then
    Exit;
  for K := 0 to Len - 1 do
  begin
    I := K;
    if not FromLeft then
      I := Len - 1 - K;
    if (Token[I] = Ord('#')) and (Mandatory < MinW) then
    begin
      Token[I] := Zero;
      Inc(Mandatory);
    end;
  end;
  if Mandatory >= MinW then
    Exit;
  { every sign is a digit now }
  K := MinW - Mandatory;
  SetLength(Token, Len + K);
  if not FromLeft then
    for I := Len - 1 downto 0 do
      Token[I + K] := Token[I];
  for I := 0 to K - 1 do
    if FromLeft then
      Token[Len + I] := Zero
    else
      Token[I] := Zero;
  Signs := MinW;
end;

{ format-integer() for a component; an invalid token is FOFD1340 here,
  one that is not supported the token 1 }
function Integer40(const Digits: TLandrixXmlUtf8; const Token: TLandrixXmlCodePoints;
  const Modifier: TLandrixXmlUtf8): TLandrixXmlUtf8;
begin
  try
    Result := XPathFormatInteger(Digits, LandrixXmlCodePointsToUtf8(Token, 0, Integer(Length(Token))) + ';' +
      Modifier, True);
  except
    on E: ELandrixXmlXPathError do
      if E.Code = xecUnsupported then
        Result := XPathFormatInteger(Digits, '1;' + Modifier, True)
      else
        raise ELandrixXmlXPathError.CreateXPath('FOFD1340', E.Message);
  end;
end;

{ A component that is an integer (Y M D d F W w H h m s): Token '' or one
  that is no format token stands for Default. }
function IntegerComponent40(N: Integer; const Token, Default, Modifier: TLandrixXmlUtf8; MinW, MaxW: Integer;
  IsYear: Boolean): TLandrixXmlUtf8;
var
  P: TLandrixXmlCodePoints;
  Signs, Keep, I, Limit: Integer;
begin
  P := LandrixXmlUtf8ToCodePoints(Token);
  if (Token = '') or not HasDigit40(P) and (P[0] < 128) and (Token <> 'A') and (Token <> 'a') and
    (Token <> 'I') and (Token <> 'i') and (Token <> 'W') and (Token <> 'w') and (Token <> 'Ww') then
    P := LandrixXmlUtf8ToCodePoints(Default);
  Signs := 0;
  if HasDigit40(P) then
    WidenPattern40(P, 0, False, Signs);
  if Pos('^', LandrixXmlUtf8ToString(Token)) > 0 then
    { a radix, not digits }
    Signs := 0;
  { a year is cut to the maximum width or to the digits of a pattern with
    two or more }
  Keep := 0;
  if IsYear and (MaxW > 0) then
    Keep := MaxW
  else if IsYear and (Signs >= 2) then
    Keep := Signs;
  if (Keep > 0) and (Keep <= 9) then
  begin
    Limit := 1;
    for I := 1 to Keep do
      Limit := Limit * 10;
    N := N mod Limit;
  end;
  if HasDigit40(P) then
    WidenPattern40(P, MinW, False, Signs);
  Result := Integer40(LandrixXmlStringToUtf8(IntToStr(N)), P, Modifier);
  { words, letters and roman numerals: spaces after them }
  if not HasDigit40(P) then
    Result := Pad(Result, MinW, ' ', False);
end;

{ the code points of P from the last to the first }
function Reversed40(const P: TLandrixXmlCodePoints): TLandrixXmlCodePoints;
var
  I, Len: Integer;
begin
  Result := nil;
  Len := Integer(Length(P));
  SetLength(Result, Len);
  for I := 0 to Len - 1 do
    Result[I] := P[Len - 1 - I];
end;

{ The fractional seconds with the digits Fraction: the reversed digits in
  the reversed pattern, the result reversed again }
function Fraction40(const Fraction, Token: TLandrixXmlUtf8; MinW, MaxW: Integer): TLandrixXmlUtf8;
var
  P: TLandrixXmlCodePoints;
  D, Back: TLandrixXmlUtf8;
  I, Signs, Need, Len: Integer;
begin
  P := LandrixXmlUtf8ToCodePoints(Token);
  if not HasDigit40(P) then
    P := LandrixXmlUtf8ToCodePoints('1');
  D := Fraction;
  WidenPattern40(P, MinW, True, Signs);
  Need := 0;
  if (MaxW < 0) and (Length(P) = 1) then
    { a single digit: every digit there is }
    Need := Integer(Length(D))
  else if MaxW > 0 then
    Need := MaxW
  else if MaxW = 0 then
    { a minimum only: no digit is cut }
    Need := Integer(Length(D));
  if Need > Signs then
  begin
    Len := Integer(Length(P));
    SetLength(P, Len + Need - Signs);
    for I := Len to Integer(High(P)) do
      P[I] := Ord('#');
    Signs := Need;
  end;
  D := Copy(D, 1, Signs);
  Back := '';
  for I := Length(D) downto 1 do
    if (Back <> '') or (D[I] <> '0') then
      Back := Back + Copy(D, I, 1);
  if Back = '' then
    Back := '0';
  P := Reversed40(LandrixXmlUtf8ToCodePoints(Integer40(Back, Reversed40(P), '')));
  Result := LandrixXmlCodePointsToUtf8(P, 0, Integer(Length(P)));
end;

{ A time zone in the numeric form of Token: one or two digits the hours
  (the minutes only if there are any), three or four hours and minutes,
  or both with a separator between them; digits of one family. False for
  another token. }
function NumericZone40(Minutes: Integer; const Token: TLandrixXmlUtf8; out Text: TLandrixXmlUtf8): Boolean;
var
  P, R: TLandrixXmlCodePoints;
  I, Zero, Before, After, Separator, Count, H, M: Integer;
  Digit: Boolean;

  procedure Put(C: Integer);
  begin
    R[Count] := C;
    Inc(Count);
  end;

begin
  Result := False;
  Text := '';
  P := LandrixXmlUtf8ToCodePoints(Token);
  R := nil;
  Zero := -1;
  Before := 0;
  After := 0;
  Separator := -1;
  for I := 0 to Integer(Length(P)) - 1 do
  begin
    Digit := LandrixXmlUnicodeCategory(P[I]) = xucNd;
    if Digit then
    begin
      if Zero < 0 then
        Zero := DigitZero(P[I])
      else if Zero <> DigitZero(P[I]) then
        Exit;
      if Separator < 0 then
        Inc(Before)
      else
        Inc(After);
    end
    else if (Separator >= 0) or (Before = 0) or (P[I] = Ord('#')) or
      (LandrixXmlUnicodeCategory(P[I]) in LandrixXmlCategoriesL + LandrixXmlCategoriesN) then
      Exit
    else
      Separator := P[I];
  end;
  if (Before = 0) or (Separator >= 0) and (After = 0) or (Separator < 0) and (Before > 4) then
    Exit;
  Result := True;
  H := Abs(Minutes) div 60;
  M := Abs(Minutes) mod 60;
  if (Separator < 0) and (Before > 2) then
  begin
    Dec(Before, 2);
    After := 2;
  end
  else if (Separator < 0) and (M <> 0) then
  begin
    Separator := Ord(':');
    After := 2;
  end;
  SetLength(R, 6);
  Count := 0;
  if Minutes < 0 then
    Put(Ord('-'))
  else
    Put(Ord('+'));
  if (Before > 1) or (H > 9) then
    Put(Zero + H div 10);
  Put(Zero + H mod 10);
  if Separator >= 0 then
    Put(Separator);
  if After > 0 then
  begin
    Put(Zero + M div 10);
    Put(Zero + M mod 10);
  end;
  Text := LandrixXmlCodePointsToUtf8(R, 0, Count);
end;

{ The time zone (Z and z): Token Z is the military letter, N the default
  form, as there are no names here, but Z for UTC }
function Zone40(const D: TDateParts; C: AnsiChar; const Token, Modifier: TLandrixXmlUtf8;
  MinW: Integer): TLandrixXmlUtf8;
var
  H: Integer;
  Name: Boolean;
begin
  Result := '';
  if not D.HasZone then
  begin
    if Token = 'Z' then
      Result := 'J';
    Exit;
  end;
  H := D.Zone div 60;
  Name := (Token = 'N') or (Token = 'n') or (Token = 'Nn');
  if (Token = 'Z') and (D.Zone mod 60 = 0) and (Abs(H) <= 12) then
  begin
    { A to M without J for the zones east of UTC, N to Y for those west }
    if H = 0 then
      Result := 'Z'
    else if H < 0 then
      Result := LandrixXmlStringToUtf8(Copy('NOPQRSTUVWXY', -H, 1))
    else
      Result := LandrixXmlStringToUtf8(Copy('ABCDEFGHIKLM', H, 1));
  end
  else if (D.Zone = 0) and (Name or (Modifier = 't')) then
  begin
    Result := 'Z';
    if Token = 'n' then
      Result := 'z';
  end
  else
  begin
    if not NumericZone40(D.Zone, Token, Result) then
      Result := ZoneValue(D.Zone, '01:01');
    if (C = 'z') and not Name then
      Result := 'GMT' + Result;
  end;
  if Length(LandrixXmlUtf8ToCodePoints(Result)) < MinW then
    Result := Result + Pad('', MinW - Integer(Length(LandrixXmlUtf8ToCodePoints(Result))), ' ', False);
end;

{ one variable marker (without brackets and white space); Iso: the calendar
  is ISO }
function Marker40(const Spec: TLandrixXmlUtf8; const D: TDateParts; Iso: Boolean): TLandrixXmlUtf8;
var
  C: AnsiChar;
  Token, Modifier, Default: TLandrixXmlUtf8;
  MinW, MaxW, N, K: Integer;
  Named: Boolean;
begin
  if Spec = '' then
    Fail('FOFD1340', 'an empty variable marker in a picture');
  C := Spec[1];
  SplitMarker(Spec, D, Token, MinW, MaxW);
  Modifier := '';
  K := Length(Token);
  if (K > 1) and (Token[K] in ['a', 't', 'c', 'o']) then
  begin
    Modifier := Copy(Token, K, 1);
    Token := Copy(Token, 1, K - 1);
  end;
  Named := (Token = 'N') or (Token = 'n') or (Token = 'Nn');
  case C of
    'Z', 'z':
      Result := Zone40(D, C, Token, Modifier, MinW);
    'f':
      Result := Fraction40(D.Fraction, Token, MinW, MaxW);
    'E':
      if Iso then
      begin
        { a minus sign or nothing }
        Result := '';
        if D.Year < 0 then
          Result := '-';
      end
      else
        Result := Marker(C, D);
    'P':
      begin
        { without a token that is not supported }
        Default := Copy(Spec, 2, MaxInt);
        if not Named then
        begin
          K := Pos(',', LandrixXmlUtf8ToString(Default));
          if K = 0 then
            Default := ''
          else
            Default := Copy(Default, K, MaxInt);
        end;
        Result := Marker(Copy(Spec, 1, 1) + Default, D);
      end;
    'Y', 'M', 'D', 'd', 'F', 'W', 'w', 'H', 'h', 'm', 's':
      begin
        Default := '1';
        case C of
          'Y':
            begin
              N := Abs(D.Year);
              { there is no year 0 but in the ISO calendar }
              if not Iso and (D.Year <= 0) then
                Inc(N);
            end;
          'M': N := D.Month;
          'D': N := D.Day;
          'd': N := DayOfYear(D.Year, D.Month, D.Day);
          'F': N := DayOfWeek(D.Year, D.Month, D.Day);
          'W': N := IsoWeek(D.Year, D.Month, D.Day);
          'w': N := WeekInMonth(D.Year, D.Month, D.Day);
          'H': N := D.Hour;
          'h': N := (D.Hour + 11) mod 12 + 1;
        else
          begin
            N := D.Minute;
            if C = 's' then
              N := D.Second;
            Default := '01';
          end;
        end;
        if (C = 'F') and (Token = '') then
        begin
          Token := 'n';
          Named := True;
        end;
        if Named and (C = 'M') then
          Result := NameValue(MonthName(N, MaxW), Token, MinW, MaxW)
        else if Named and (C = 'F') then
          Result := NameValue(DayName(N, MaxW), Token, MinW, MaxW)
        else
          Result := IntegerComponent40(N, Token, Default, Modifier, MinW, MaxW, C = 'Y');
      end;
  else
    { C, and an unknown component }
    Result := Marker(C, D);
  end;
end;

{ What a calendar puts before the output: nothing for AD and ISO, for
  another one of the specification or one in a namespace the name of the
  calendar used; FOFD1340 for anything else. A prefix was resolved. }
function CalendarPrefix40(const Calendar: TLandrixXmlUtf8): TLandrixXmlUtf8;
const
  Known = ' AH AME AM AP AS BE CB CE CL CS EE FE JE KE KY ME MS NS OS RS SE SH SS TE VE VS ';
var
  Name: TLandrixXmlUtf8;
  K: Integer;
begin
  Result := '';
  Name := Calendar;
  if Copy(Name, 1, 2) = 'Q{' then
  begin
    K := 1;
    while (K <= Length(Name)) and (Name[K] <> '}') do
      Inc(K);
    Name := Copy(Name, K + 1, MaxInt);
    if K > 3 then
    begin
      if (Name = '') or (Pos(':', LandrixXmlUtf8ToString(Name)) > 0) or
        (LandrixXmlCheckName(PAnsiChar(Name), Integer(Length(Name))) <> -1) then
        Fail('FOFD1340', 'the calendar "' + LandrixXmlUtf8ToString(Calendar) + '" is not a valid name');
      Result := '[Calendar: AD]';
      Exit;
    end;
  end;
  if (Name = 'AD') or (Name = 'ISO') then
    Exit;
  if (Name = '') or (Pos(' ', LandrixXmlUtf8ToString(Name)) > 0) or
    (Pos(' ' + LandrixXmlUtf8ToString(Name) + ' ', Known) = 0) then
    Fail('FOFD1340', 'there is no calendar "' + LandrixXmlUtf8ToString(Calendar) + '"');
  Result := '[Calendar: AD]';
end;

function XPathFormatDateTime(const Value: TLandrixXmlUtf8; Kind: TXPathDateKind;
  const Picture, Language, Calendar: TLandrixXmlUtf8; HasLanguage, HasCalendar,
  Rules40: Boolean): TLandrixXmlUtf8;
var
  D: TDateParts;
  I, K, Close: Integer;
  Spec: TLandrixXmlUtf8;
begin
  D := ParseValue(Value, Kind);
  Result := '';
  if HasCalendar and (Calendar = '') then
    Fail('FOFD1340', 'an empty calendar name');
  if Rules40 and HasCalendar then
    Result := CalendarPrefix40(Calendar)
  else if HasCalendar and (Calendar <> 'AD') and (Calendar <> 'ISO') then
    Unsupported('the calendar "' + LandrixXmlUtf8ToString(Calendar) + '"');
  { Saxon HE has English only and says so }
  if HasLanguage and (Language <> 'en') and (Copy(Language, 1, 3) <> 'en-') then
    Result := Result + '[Language: en]';
  I := 1;
  while I <= Length(Picture) do
  begin
    if Picture[I] = '[' then
    begin
      if (I < Length(Picture)) and (Picture[I + 1] = '[') then
      begin
        Result := Result + '[';
        Inc(I, 2);
        Continue;
      end;
      Close := I + 1;
      while (Close <= Length(Picture)) and (Picture[Close] <> ']') do
        Inc(Close);
      if Close > Length(Picture) then
        Fail('FOFD1340', 'a "[" without "]" in a picture');
      Spec := '';
      for K := I + 1 to Close - 1 do
        if not (Picture[K] in [#9, #10, #13, ' ']) then
          Spec := Spec + Copy(Picture, K, 1);
      if Rules40 then
        Result := Result + Marker40(Spec, D, HasCalendar and ((Calendar = 'ISO') or (Calendar = 'Q{}ISO')))
      else
        Result := Result + Marker(Spec, D);
      I := Close + 1;
    end
    else if Picture[I] = ']' then
    begin
      if (I < Length(Picture)) and (Picture[I + 1] = ']') then
      begin
        Result := Result + ']';
        Inc(I, 2);
        Continue;
      end;
      Fail('FOFD1340', 'a "]" without "[" in a picture');
    end
    else
    begin
      Result := Result + Copy(Picture, I, 1);
      Inc(I);
    end;
  end;
end;

{ --- format-number --------------------------------------------------------- }

constructor TXPathDecimalFormat.Create;
var
  I: Integer;
begin
  inherited Create;
  DecimalSeparator := '.';
  GroupingSeparator := ',';
  Infinity := 'Infinity';
  MinusSign := '-';
  NaN := 'NaN';
  Percent := '%';
  { U+2030 in UTF-8 }
  PerMille := '';
  SetLength(PerMille, 3);
  PerMille[1] := AnsiChar($E2);
  PerMille[2] := AnsiChar($80);
  PerMille[3] := AnsiChar($B0);
  ZeroDigit := '0';
  Digit := '#';
  PatternSeparator := ';';
  ExponentSeparator := 'e';
  ExponentMinus := '-';
  for I := 0 to 10 do
    Precedences[I] := -1;
end;

procedure TXPathDecimalFormat.Assign(Source: TXPathDecimalFormat);
var
  I: Integer;
begin
  DecimalSeparator := Source.DecimalSeparator;
  GroupingSeparator := Source.GroupingSeparator;
  Infinity := Source.Infinity;
  MinusSign := Source.MinusSign;
  NaN := Source.NaN;
  Percent := Source.Percent;
  PerMille := Source.PerMille;
  ZeroDigit := Source.ZeroDigit;
  Digit := Source.Digit;
  PatternSeparator := Source.PatternSeparator;
  ExponentSeparator := Source.ExponentSeparator;
  ExponentMinus := Source.ExponentMinus;
  HasRenditions := Source.HasRenditions;
  for I := 0 to 10 do
  begin
    Rendered[I] := Source.Rendered[I];
    Renditions[I] := Source.Renditions[I];
  end;
end;

function TXPathDecimalFormat.PropertyIndex(const Name: TLandrixXmlUtf8): Integer;
begin
  if Name = 'decimal-separator' then
    Result := 0
  else if Name = 'grouping-separator' then
    Result := 1
  else if Name = 'infinity' then
    Result := 2
  else if Name = 'minus-sign' then
    Result := 3
  else if Name = 'NaN' then
    Result := 4
  else if Name = 'percent' then
    Result := 5
  else if Name = 'per-mille' then
    Result := 6
  else if Name = 'zero-digit' then
    Result := 7
  else if Name = 'digit' then
    Result := 8
  else if Name = 'pattern-separator' then
    Result := 9
  else
    Result := 10;
end;

function TXPathDecimalFormat.SetOption(const Name, Value: TLandrixXmlUtf8): Boolean;
var
  Points: TLandrixXmlCodePoints;
  Marker: TLandrixXmlUtf8;
  Index, Count: Integer;
begin
  Points := nil;
  Result := True;
  if Name = 'infinity' then
    Infinity := Value
  else if Name = 'minus-sign' then
  begin
    MinusSign := Value;
    ExponentMinus := Value;
  end
  else if Name = 'NaN' then
    NaN := Value
  else
  begin
    { one character, for some properties with ":" and its rendition }
    Index := PropertyIndex(Name);
    Points := LandrixXmlUtf8ToCodePoints(Value);
    Count := Integer(Length(Points));
    Result := (Count = 1) or ((Count > 1) and (Points[1] = Ord(':')) and (Index in [0, 1, 5, 6, 10]));
    if not Result then
      Exit;
    Marker := LandrixXmlCodePointsToUtf8(Points, 0, 1);
    Rendered[Index] := Count > 1;
    if Count > 1 then
    begin
      HasRenditions := True;
      Renditions[Index] := LandrixXmlCodePointsToUtf8(Points, 2, Count);
    end;
    case Index of
      0: DecimalSeparator := Marker;
      1: GroupingSeparator := Marker;
      5: Percent := Marker;
      6: PerMille := Marker;
      7:
        begin
          Result := (LandrixXmlUnicodeCategory(Points[0]) = xucNd) and (DigitZero(Points[0]) = Points[0]);
          ZeroDigit := Marker;
        end;
      8: Digit := Marker;
      9: PatternSeparator := Marker;
    else
      ExponentSeparator := Marker;
    end;
  end;
end;

function TXPathDecimalFormat.Distinct: Boolean;
var
  Markers: array[0..6] of TLandrixXmlUtf8;
  Points: TLandrixXmlCodePoints;
  I, J, Zero: Integer;
begin
  Markers[0] := DecimalSeparator;
  Markers[1] := GroupingSeparator;
  Markers[2] := Percent;
  Markers[3] := PerMille;
  Markers[4] := Digit;
  Markers[5] := PatternSeparator;
  Markers[6] := ExponentSeparator;
  Points := LandrixXmlUtf8ToCodePoints(ZeroDigit);
  Zero := Points[0];
  Result := False;
  for I := 0 to 6 do
  begin
    Points := LandrixXmlUtf8ToCodePoints(Markers[I]);
    if (Points[0] >= Zero) and (Points[0] <= Zero + 9) then
      Exit;
    for J := 0 to I - 1 do
      if Markers[I] = Markers[J] then
        Exit;
  end;
  Result := True;
end;

{ the characters of S (UTF-8 sequences) }
function Chars(const S: TLandrixXmlUtf8): TLandrixXmlUtf8Array;
var
  I, N, K: Integer;
begin
  Result := nil;
  I := 1;
  while I <= Length(S) do
  begin
    N := 1;
    if Ord(S[I]) >= $F0 then
      N := 4
    else if Ord(S[I]) >= $E0 then
      N := 3
    else if Ord(S[I]) >= $C0 then
      N := 2;
    K := Integer(Length(Result));
    SetLength(Result, K + 1);
    Result[K] := Copy(S, I, N);
    Inc(I, N);
  end;
end;

{ Value as a sign and decimal digits: Value is the lexical form of an
  xs:decimal, an xs:integer or an xs:double (also with an exponent, as
  XPath writes doubles). }
procedure SplitNumber(const Value: TLandrixXmlUtf8; out Negative: Boolean; out IntPart, FracPart: TLandrixXmlUtf8);
var
  I, E, Exp: Integer;
  Mantissa, Digits: TLandrixXmlUtf8;
  Point: Integer;
begin
  Negative := (Value <> '') and (Value[1] = '-');
  I := 1;
  if Negative or (Value <> '') and (Value[1] = '+') then
    I := 2;
  E := Pos('E', LandrixXmlUtf8ToString(Value));
  if E = 0 then
    E := Pos('e', LandrixXmlUtf8ToString(Value));
  Exp := 0;
  if E > 0 then
  begin
    Mantissa := Copy(Value, I, E - I);
    Exp := StrToInt(LandrixXmlUtf8ToString(Copy(Value, E + 1, MaxInt)));
  end
  else
    Mantissa := Copy(Value, I, MaxInt);
  Point := Pos('.', LandrixXmlUtf8ToString(Mantissa));
  if Point = 0 then
  begin
    Digits := Mantissa;
    Point := Length(Mantissa) + 1;
  end
  else
    Digits := Copy(Mantissa, 1, Point - 1) + Copy(Mantissa, Point + 1, MaxInt);
  { the decimal point after Point - 1 + Exp digits }
  Point := Point - 1 + Exp;
  while Point < 0 do
  begin
    Digits := '0' + Digits;
    Inc(Point);
  end;
  while Point > Length(Digits) do
    Digits := Digits + '0';
  IntPart := Copy(Digits, 1, Point);
  FracPart := Copy(Digits, Point + 1, MaxInt);
  while (Length(IntPart) > 0) and (IntPart[1] = '0') do
    Delete(IntPart, 1, 1);
  while (Length(FracPart) > 0) and (FracPart[Length(FracPart)] = '0') do
    Delete(FracPart, Length(FracPart), 1);
end;

function XPathIntegralDigits(const Value: TLandrixXmlUtf8): TLandrixXmlUtf8;
var
  Negative: Boolean;
  Frac: TLandrixXmlUtf8;
begin
  SplitNumber(Value, Negative, Result, Frac);
  if Result = '' then
    Result := '0';
end;

{ Rounds IntPart.FracPart to Places fraction digits, half to even }
procedure RoundHalfEven(var IntPart, FracPart: TLandrixXmlUtf8; Places: Integer);
var
  Digits: TLandrixXmlUtf8;
  N, I: Integer;
  Up: Boolean;
  Rest: TLandrixXmlUtf8;
begin
  if Length(FracPart) <= Places then
    Exit;
  Rest := Copy(FracPart, Places + 1, MaxInt);
  Digits := IntPart + Copy(FracPart, 1, Places);
  if Rest[1] > '5' then
    Up := True
  else if Rest[1] < '5' then
    Up := False
  else
  begin
    Up := False;
    for I := 2 to Length(Rest) do
      if Rest[I] <> '0' then
        Up := True;
    if not Up then
      Up := (Digits <> '') and (Odd(Ord(Digits[Length(Digits)]) - Ord('0')));
  end;
  if Up then
  begin
    I := Length(Digits);
    while (I >= 1) and (Digits[I] = '9') do
    begin
      Digits[I] := '0';
      Dec(I);
    end;
    if I >= 1 then
      Digits[I] := AnsiChar(Ord(Digits[I]) + 1)
    else
      Digits := '1' + Digits;
  end;
  N := Length(Digits) - Places;
  IntPart := Copy(Digits, 1, N);
  FracPart := Copy(Digits, N + 1, MaxInt);
  while (Length(IntPart) > 0) and (IntPart[1] = '0') do
    Delete(IntPart, 1, 1);
  while (Length(FracPart) > 0) and (FracPart[Length(FracPart)] = '0') do
    Delete(FracPart, Length(FracPart), 1);
end;

type
  TSubPicture = record
    Prefix, Suffix: TLandrixXmlUtf8;
    { IntSigns: the digit signs of the integer part; MinExp: the digits of
      the exponent, 0 without one; Scaling: the integer digits of the
      mantissa of a number with an exponent }
    MinInt, MinFrac, MaxFrac, IntSigns, MinExp, Scaling: Integer;
    { grouping positions of the integer part (digits to their right) and
      of the fraction part (digits to their left) }
    IntGroups, FracGroups: array of Integer;
    Percent, PerMille: Boolean;
  end;

procedure PictureError(const Picture: TLandrixXmlUtf8; const Why: string);
begin
  raise ELandrixXmlXPathError.CreateXPath('FODF1310', 'format-number(): the picture "' +
    LandrixXmlUtf8ToString(Picture) + '" ' + Why);
end;

{ what the result has for the property Index, whose character in the
  picture is Marker }
function Shown(DF: TXPathDecimalFormat; Index: Integer; const Marker: TLandrixXmlUtf8): TLandrixXmlUtf8;
begin
  if DF.Rendered[Index] then
    Result := DF.Renditions[Index]
  else
    Result := Marker;
end;

{ the ASCII digits S as digits of the family of the zero digit }
function OwnDigits(DF: TXPathDecimalFormat; const S: TLandrixXmlUtf8): TLandrixXmlUtf8;
var
  Points: TLandrixXmlCodePoints;
  I, Zero: Integer;
begin
  Points := nil;
  if DF.ZeroDigit = '0' then
  begin
    Result := S;
    Exit;
  end;
  Points := LandrixXmlUtf8ToCodePoints(DF.ZeroDigit);
  Zero := Points[0];
  Points := nil;
  SetLength(Points, Length(S));
  for I := 1 to Length(S) do
    Points[I - 1] := Zero + Ord(S[I]) - Ord('0');
  Result := LandrixXmlCodePointsToUtf8(Points, 0, Length(S));
end;

function ParseSubPicture(const P: TLandrixXmlUtf8Array; First, Last: Integer; DF: TXPathDecimalFormat;
  const Picture: TLandrixXmlUtf8): TSubPicture;
var
  I, A, Z, Point, Digits, ExpAt: Integer;
  C: TLandrixXmlUtf8;
  AfterZero: Boolean;
  Zero: Integer;

  { a digit of the family of the zero digit }
  function IsDigit(const X: TLandrixXmlUtf8): Boolean;
  var
    Points: TLandrixXmlCodePoints;
  begin
    Points := nil;
    if Zero = Ord('0') then
      Result := (Length(X) = 1) and (X[1] in ['0'..'9'])
    else
    begin
      Points := LandrixXmlUtf8ToCodePoints(X);
      Result := (Points[0] >= Zero) and (Points[0] <= Zero + 9);
    end;
  end;

  function Active(const X: TLandrixXmlUtf8): Boolean;
  begin
    Result := (X = DF.DecimalSeparator) or (X = DF.GroupingSeparator) or (X = DF.Digit) or IsDigit(X);
  end;

  { a character of the prefix or suffix as the result has it }
  function Passive(const X: TLandrixXmlUtf8): TLandrixXmlUtf8;
  begin
    Result := X;
    if DF.HasRenditions then
      if X = DF.Percent then
        Result := Shown(DF, 5, X)
      else if X = DF.PerMille then
        Result := Shown(DF, 6, X);
  end;

begin
  Result.Prefix := '';
  Result.Suffix := '';
  Result.MinInt := 0;
  Result.MinFrac := 0;
  Result.MaxFrac := 0;
  Result.MinExp := 0;
  Result.IntGroups := nil;
  Result.FracGroups := nil;
  Result.Percent := False;
  Result.PerMille := False;
  Zero := Ord('0');
  if DF.ZeroDigit <> '0' then
    Zero := LandrixXmlUtf8ToCodePoints(DF.ZeroDigit)[0];
  A := First;
  while (A <= Last) and not Active(P[A]) do
    Inc(A);
  Z := Last;
  while (Z >= A) and not Active(P[Z]) do
    Dec(Z);
  if A > Z then
    PictureError(Picture, 'has no digit');
  for I := First to A - 1 do
    Result.Prefix := Result.Prefix + Passive(P[I]);
  for I := Z + 1 to Last do
    Result.Suffix := Result.Suffix + Passive(P[I]);
  for I := First to Last do
  begin
    if (P[I] = DF.Percent) or (P[I] = DF.PerMille) then
    begin
      if Result.Percent or Result.PerMille then
        PictureError(Picture, 'has more than one percent or per-mille sign');
      if (I >= A) and (I <= Z) then
        PictureError(Picture, 'has a percent or per-mille sign among the digits');
      Result.Percent := P[I] = DF.Percent;
      Result.PerMille := P[I] = DF.PerMille;
    end;
  end;
  { the exponent separator between two active characters; elsewhere it is a
    passive character like any other. Only digits follow it }
  ExpAt := -1;
  for I := A + 1 to Z - 1 do
    if (ExpAt < 0) and (P[I] = DF.ExponentSeparator) and Active(P[I - 1]) and Active(P[I + 1]) then
      ExpAt := I;
  if ExpAt >= 0 then
  begin
    for I := ExpAt + 1 to Z do
      if not IsDigit(P[I]) then
        PictureError(Picture, 'has another character than a digit in the exponent');
    { Saxon takes a percent sign before the digits, not after them }
    for I := Z + 1 to Last do
      if (P[I] = DF.Percent) or (P[I] = DF.PerMille) then
        PictureError(Picture, 'has an exponent and a percent or per-mille sign');
    Result.MinExp := Z - ExpAt;
    Z := ExpAt - 1;
  end;
  Point := -1;
  for I := A to Z do
  begin
    if not Active(P[I]) then
      PictureError(Picture, 'has a passive character among the digits');
    if P[I] = DF.DecimalSeparator then
    begin
      if Point >= 0 then
        PictureError(Picture, 'has two decimal separators');
      Point := I;
    end;
  end;
  if Point < 0 then
    Point := Z + 1;
  Digits := 0;
  for I := A to Z do
    if (P[I] = DF.Digit) or IsDigit(P[I]) then
      Inc(Digits);
  if Digits = 0 then
    PictureError(Picture, 'has no digit');
  if (Point + 1 <= Z) and (P[Point + 1] = DF.GroupingSeparator) then
    PictureError(Picture, 'has a grouping separator next to the decimal separator');
  if (Point - 1 >= A) and (P[Point - 1] = DF.GroupingSeparator) then
    PictureError(Picture, 'has a grouping separator at the end of the integer part');
  for I := A to Z - 1 do
    if (P[I] = DF.GroupingSeparator) and (P[I + 1] = DF.GroupingSeparator) then
      PictureError(Picture, 'has two grouping separators in a row');
  { the integer part }
  AfterZero := False;
  Digits := 0;
  for I := Point - 1 downto A do
  begin
    C := P[I];
    if C = DF.GroupingSeparator then
    begin
      if (I = Point - 1) and (Point <= Z) then
        PictureError(Picture, 'has a grouping separator next to the decimal separator');
      SetLength(Result.IntGroups, Length(Result.IntGroups) + 1);
      Result.IntGroups[High(Result.IntGroups)] := Digits;
    end
    else
    begin
      Inc(Digits);
      if C = DF.Digit then
      begin
        AfterZero := True;
        Continue;
      end;
      if AfterZero then
        PictureError(Picture, 'has a "0" before a "#" in the integer part');
      Inc(Result.MinInt);
    end;
  end;
  Result.IntSigns := Digits;
  Result.Scaling := Result.MinInt;
  { the fraction part }
  Digits := 0;
  AfterZero := False;
  for I := Point + 1 to Z do
  begin
    C := P[I];
    if C = DF.GroupingSeparator then
    begin
      SetLength(Result.FracGroups, Length(Result.FracGroups) + 1);
      Result.FracGroups[High(Result.FracGroups)] := Digits;
    end
    else
    begin
      Inc(Digits);
      Inc(Result.MaxFrac);
      if C = DF.Digit then
        AfterZero := True
      else
      begin
        if AfterZero then
          PictureError(Picture, 'has a "0" after a "#" in the fraction part');
        Inc(Result.MinFrac);
      end;
    end;
  end;
  if Result.MinExp > 0 then
  begin
    if (Result.MinInt = 0) and (Result.MaxFrac = 0) then
    begin
      Result.MinFrac := 1;
      Result.MaxFrac := 1;
    end;
    if (Result.MinInt = 0) and (Result.IntSigns > 0) then
      Result.MinInt := 1;
    if (Result.MinInt = 0) and (Result.MinFrac = 0) then
      Result.MinFrac := 1;
  end
  else if (Result.MinInt = 0) and (Result.MaxFrac = 0) then
    Result.MinInt := 1
  else if (Result.MinInt = 0) and (Result.MinFrac = 0) then
    Result.MinFrac := 1;
end;

{ the integer digits with grouping separators; Signs: the digit signs of
  the integer part of the picture }
function Group(const Digits: TLandrixXmlUtf8; const Positions: array of Integer; Signs: Integer;
  DF: TXPathDecimalFormat): TLandrixXmlUtf8;
var
  Sep: TLandrixXmlUtf8;
  I, K, N, Every: Integer;
  Regular, Insert: Boolean;
begin
  Result := OwnDigits(DF, Digits);
  N := Integer(Length(Positions));
  if N = 0 then
    Exit;
  Sep := Shown(DF, 1, DF.GroupingSeparator);
  { regular: the positions are n, 2n, 3n, ... with none of them missing in
    the picture ('0000,000' is not regular; F&O 3.1 4.7.4), then repeated }
  Every := Positions[0];
  for I := 1 to N - 1 do
    if Positions[I] < Every then
      Every := Positions[I];
  Regular := Every > 0;
  if Regular then
    for I := 0 to N - 1 do
      if Positions[I] mod Every <> 0 then
        Regular := False;
  if Regular then
    for K := 1 to (Signs - 1) div Every do
    begin
      Insert := False;
      for I := 0 to N - 1 do
        if Positions[I] = K * Every then
          Insert := True;
      if not Insert then
        Regular := False;
    end;
  Result := '';
  for I := Length(Digits) downto 1 do
  begin
    K := Length(Digits) - I;
    Insert := False;
    if K > 0 then
    begin
      if Regular then
        Insert := K mod Every = 0
      else
        for N := 0 to Integer(High(Positions)) do
          if Positions[N] = K then
            Insert := True;
    end;
    if Insert then
      Result := Sep + Result;
    Result := OwnDigits(DF, Copy(Digits, I, 1)) + Result;
  end;
end;

{ the sub-picture for the sign: both are checked }
function ChooseSubPicture(const Picture: TLandrixXmlUtf8; DF: TXPathDecimalFormat; Negative: Boolean;
  out HasNegative: Boolean): TSubPicture;
var
  P: TLandrixXmlUtf8Array;
  I, Sep: Integer;
  Other: TSubPicture;
begin
  P := Chars(Picture);
  Sep := -1;
  for I := 0 to Integer(Length(P)) - 1 do
    if P[I] = DF.PatternSeparator then
    begin
      if Sep >= 0 then
        PictureError(Picture, 'has two pattern separators');
      Sep := I;
    end;
  HasNegative := Sep >= 0;
  if Sep < 0 then
    Result := ParseSubPicture(P, 0, Integer(Length(P)) - 1, DF, Picture)
  else
  begin
    Result := ParseSubPicture(P, 0, Sep - 1, DF, Picture);
    Other := ParseSubPicture(P, Sep + 1, Integer(Length(P)) - 1, DF, Picture);
    if Negative then
      Result := Other;
  end;
end;

function XPathPictureScale(const Picture: TLandrixXmlUtf8; DF: TXPathDecimalFormat; Negative: Boolean): Integer;
var
  Sub: TSubPicture;
  HasNegative: Boolean;
begin
  Sub := ChooseSubPicture(Picture, DF, Negative, HasNegative);
  Result := 1;
  if Sub.Percent then
    Result := 100
  else if Sub.PerMille then
    Result := 1000;
end;

function XPathFormatNumber(const Value: TLandrixXmlUtf8; const Picture: TLandrixXmlUtf8;
  DF: TXPathDecimalFormat; Scaled: Boolean): TLandrixXmlUtf8;
var
  I, Sep: Integer;
  Sub: TSubPicture;
  Negative, HasNegative: Boolean;
  Exponent: Integer;
  IntPart, FracPart, Frac, ExpDigits: TLandrixXmlUtf8;
begin
  Negative := (Value <> '') and (Value[1] = '-');
  { the picture is checked also for NaN }
  Sub := ChooseSubPicture(Picture, DF, Negative, HasNegative);
  if Value = 'NaN' then
  begin
    Result := DF.NaN;
    Exit;
  end;
  if (Value = 'INF') or (Value = '-INF') then
  begin
    Result := Sub.Prefix + DF.Infinity + Sub.Suffix;
    if Negative and not HasNegative then
      Result := DF.MinusSign + Result;
    Exit;
  end;
  SplitNumber(Value, Negative, IntPart, FracPart);
  { percent and per mille: the decimal point moved (a double the caller
  multiplied already) }
  if (Sub.Percent or Sub.PerMille) and not Scaled then
  begin
    if Sub.Percent then
      I := 2
    else
      I := 3;
    while I > 0 do
    begin
      if FracPart <> '' then
      begin
        IntPart := IntPart + Copy(FracPart, 1, 1);
        Delete(FracPart, 1, 1);
      end
      else
        IntPart := IntPart + '0';
      Dec(I);
    end;
    while (Length(IntPart) > 0) and (IntPart[1] = '0') do
      Delete(IntPart, 1, 1);
  end;
  { the mantissa has Scaling digits (none of them a leading zero) before
    the decimal point, 0 the exponent 0 }
  Exponent := 0;
  if (Sub.MinExp > 0) and (IntPart + FracPart <> '') then
  begin
    Exponent := Length(IntPart);
    Frac := IntPart + FracPart;
    while Frac[1] = '0' do
    begin
      Delete(Frac, 1, 1);
      Dec(Exponent);
    end;
    Dec(Exponent, Sub.Scaling);
    IntPart := Pad(Copy(Frac, 1, Sub.Scaling), Sub.Scaling, '0', False);
    FracPart := Copy(Frac, Sub.Scaling + 1, MaxInt);
    while (FracPart <> '') and (FracPart[Length(FracPart)] = '0') do
      Delete(FracPart, Length(FracPart), 1);
  end;
  RoundHalfEven(IntPart, FracPart, Sub.MaxFrac);
  while Length(IntPart) < Sub.MinInt do
    IntPart := '0' + IntPart;
  while Length(FracPart) < Sub.MinFrac do
    FracPart := FracPart + '0';
  IntPart := Group(IntPart, Sub.IntGroups, Sub.IntSigns, DF);
  Frac := OwnDigits(DF, FracPart);
  { Saxon difference: fraction-grouping. The positions count from the
    decimal separator (F&O 3.1, 4.7), whatever the integer part has }
  if Length(Sub.FracGroups) > 0 then
  begin
    Frac := '';
    for I := 1 to Length(FracPart) do
    begin
      for Sep := 0 to Integer(High(Sub.FracGroups)) do
        if (Sub.FracGroups[Sep] = I - 1) and (I > 1) then
          Frac := Frac + Shown(DF, 1, DF.GroupingSeparator);
      Frac := Frac + OwnDigits(DF, Copy(FracPart, I, 1));
    end;
  end;
  Result := Sub.Prefix + IntPart;
  if Frac <> '' then
    Result := Result + Shown(DF, 0, DF.DecimalSeparator) + Frac;
  if Sub.MinExp > 0 then
  begin
    ExpDigits := OwnDigits(DF, Pad(LandrixXmlStringToUtf8(IntToStr(Abs(Exponent))), Sub.MinExp, '0', True));
    if Exponent < 0 then
      ExpDigits := DF.ExponentMinus + ExpDigits;
    Result := Result + Shown(DF, 10, DF.ExponentSeparator) + ExpDigits;
  end;
  Result := Result + Sub.Suffix;
  if Negative and not HasNegative then
    Result := DF.MinusSign + Result;
end;

end.
