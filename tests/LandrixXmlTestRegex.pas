{ LandrixXml - dependency-free XML library for Delphi and Free Pascal.

  Copyright (c) 2026 Landrix Software
  Licensed under the MIT License. See the LICENSE file in the project root
  or https://opensource.org/licenses/MIT for the full license text.

  Tests for LandrixXmlRegex: generated cases (tests/data/regex, results
  from Saxon HE 12), the XSD dialect, unsupported constructs, error codes
  and linear running time. }

unit LandrixXmlTestRegex;

{$I LandrixXml.inc}

interface

procedure Register;

implementation

uses
  SysUtils,
  Classes,
  LandrixXmlBase,
  LandrixXmlUnicode,
  LandrixXmlRegex,
  LandrixXmlTestFramework;

type
  TFields = array of string;

function U(const S: string): TLandrixXmlUtf8;
begin
  Result := LandrixXmlStringToUtf8(S);
end;

function N(const S: TLandrixXmlUtf8): string;
begin
  Result := LandrixXmlUtf8ToString(S);
end;

function DataFile(const Name: string): string;
begin
  Result := IncludeTrailingPathDelimiter(RepositoryRoot) + 'tests' + PathDelim + 'data' +
    PathDelim + 'regex' + PathDelim + Name;
end;

{ TAB separated fields, empty fields kept. }
function SplitTabs(const Line: string): TFields;
var
  P, N: Integer;
  Rest: string;
begin
  Result := nil;
  N := 0;
  Rest := Line;
  repeat
    P := Pos(#9, Rest);
    SetLength(Result, N + 1);
    if P = 0 then
      Result[N] := Rest
    else
    begin
      Result[N] := Copy(Rest, 1, P - 1);
      Rest := Copy(Rest, P + 1, MaxInt);
    end;
    Inc(N);
  until P = 0;
end;

function HexValue(C: Char): Integer;
begin
  case C of
    '0'..'9': Result := Ord(C) - Ord('0');
    'A'..'F': Result := Ord(C) - Ord('A') + 10;
  else
    Result := 0;
    Fail('bad hex digit');
  end;
end;

{ A field of the data file: printable ASCII, or "hex:" and UTF-8 bytes. }
function Decode(const F: string): TLandrixXmlUtf8;
var
  I: Integer;
begin
  if Copy(F, 1, 4) <> 'hex:' then
  begin
    Result := U(F);
    Exit;
  end;
  Result := '';
  SetLength(Result, (Length(F) - 4) div 2);
  for I := 1 to Length(Result) do
    Result[I] := AnsiChar(HexValue(F[3 + 2 * I]) * 16 + HexValue(F[4 + 2 * I]));
end;

function Evaluate(const Fields: TFields): TLandrixXmlUtf8;
var
  R: TLandrixXmlRegex;
  Mode: TLandrixXmlRegexMode;
  Tokens: TLandrixXmlUtf8Array;
  I: Integer;
begin
  Tokens := nil;
  if Fields[0] = 'xsd' then
    Mode := xrmXsd
  else
    Mode := xrmXPath31;
  R := nil;
  try
    try
      R := TLandrixXmlRegex.Create(Decode(Fields[1]), Mode);
      if (Fields[0] = 'xsd') or (Fields[0] = 'matches') then
      begin
        if R.Matches(Decode(Fields[2])) then
          Result := 'true'
        else
          Result := 'false';
      end
      else if Fields[0] = 'replace' then
        Result := R.Replace(Decode(Fields[2]), Decode(Fields[3]))
      else if Fields[0] = 'tokenize' then
      begin
        Tokens := R.Tokenize(Decode(Fields[2]));
        Result := U(IntToStr(Length(Tokens)));
        for I := 0 to Integer(Length(Tokens)) - 1 do
          Result := Result + #9 + Tokens[I];
      end
      else
        Result := U('unknown kind ' + Fields[0]);
    except
      on E: ELandrixXmlError do
      begin
        if E.Code = xecRegex then
          Result := 'error'
        else if E.Code = xecUnsupported then
          Result := 'unsupported'
        else
          Result := U('unexpected error: ' + E.Message);
      end;
    end;
  finally
    R.Free;
  end;
end;

{ The expected result of a line, decoded. }
function Expected(const Fields: TFields): TLandrixXmlUtf8;
var
  First, I: Integer;
begin
  if Fields[0] = 'replace' then
    First := 4
  else
    First := 3;
  if (Fields[0] = 'tokenize') and (Fields[First] <> 'error') and (Fields[First] <> 'unsupported') then
  begin
    Result := U(Fields[First]);
    for I := First + 1 to Integer(Length(Fields)) - 1 do
      Result := Result + #9 + Decode(Fields[I]);
  end
  else if Fields[0] = 'replace' then
  begin
    if (Fields[First] = 'error') or (Fields[First] = 'unsupported') then
      Result := U(Fields[First])
    else
      Result := Decode(Fields[First]);
  end
  else
    Result := U(Fields[First]);
end;

procedure TestGeneratedData;
var
  L: TStringList;
  K: Integer;
  Fields: TFields;
begin
  Fields := nil;
  L := TStringList.Create;
  try
    L.LoadFromFile(DataFile('cases.txt'));
    Check(L.Count > 4000, 'regex cases present');
    for K := 0 to L.Count - 1 do
    begin
      Fields := SplitTabs(L[K]);
      CheckEqualsUtf8(Expected(Fields), Evaluate(Fields),
        'line ' + IntToStr(K + 1) + ': ' + L[K]);
    end;
  finally
    L.Free;
  end;
end;

function XsdMatches(const Pattern, S: string): Boolean;
var
  R: TLandrixXmlRegex;
begin
  R := TLandrixXmlRegex.Create(U(Pattern), xrmXsd);
  try
    Result := R.Matches(U(S));
  finally
    R.Free;
  end;
end;

function XPathMatches(const Pattern, S: string): Boolean;
var
  R: TLandrixXmlRegex;
begin
  R := TLandrixXmlRegex.Create(U(Pattern), xrmXPath31);
  try
    Result := R.Matches(U(S));
  finally
    R.Free;
  end;
end;

procedure CheckError(const Pattern: string; Mode: TLandrixXmlRegexMode;
  Code: TLandrixXmlErrorCode; const Name: string);
var
  R: TLandrixXmlRegex;
begin
  R := nil;
  try
    try
      R := TLandrixXmlRegex.Create(U(Pattern), Mode);
      FailNotRaised('ELandrixXmlError for ' + Name);
    except
      on E: ELandrixXmlError do
        CheckEquals(Ord(Code), Ord(E.Code), Name + ': ' + E.Message);
    end;
  finally
    R.Free;
  end;
end;

procedure TestXsdDialect;
begin
  Check(XsdMatches('^a$', '^a$'), '^ and $ are characters in XSD');
  Check(not XsdMatches('^a$', 'a'), '^ and $ do not anchor in XSD');
  Check(XsdMatches('abc', 'abc'), 'whole string');
  Check(not XsdMatches('abc', 'xabc'), 'implicitly anchored at the start');
  Check(not XsdMatches('abc', 'abcx'), 'implicitly anchored at the end');
  Check(not XsdMatches('a|ab', 'abx'), 'alternatives anchored too');
  Check(XsdMatches('a|ab', 'ab'), 'second alternative');
  CheckError('a\$', xrmXsd, xecRegex, '\$ in XSD');
  CheckError('(?:a)', xrmXsd, xecRegex, '(?: in XSD');
  CheckError('a\1', xrmXsd, xecRegex, 'back-reference in XSD');
  Check(XPathMatches('a\$', 'a$'), '\$ in XPath');
  Check(not XPathMatches('^b', 'ab'), '^ anchors in XPath');
  Check(XPathMatches('b', 'ab'), 'XPath searches');
end;

function XPath20Matches(const Pattern, S: string): Boolean;
var
  R: TLandrixXmlRegex;
begin
  R := TLandrixXmlRegex.Create(U(Pattern), xrmXPath20);
  try
    Result := R.Matches(U(S));
  finally
    R.Free;
  end;
end;

{ XPath 2.0: the syntax of XPath (anchors, searching, \$) with the
  character classes of XML Schema 1.0 and no (?:...) groups. }
procedure TestXPath20Dialect;
begin
  Check(XPath20Matches('b', 'ab'), 'XPath 2.0 searches');
  Check(not XPath20Matches('^b', 'ab'), '^ anchors in XPath 2.0');
  Check(XPath20Matches('a\$', 'a$'), '\$ in XPath 2.0');
  Check(XPath20Matches('[a-]', '-'), 'a hyphen at the end of a class');
  Check(XPath20Matches('[-a]', '-'), 'a hyphen at the start of a class');
  Check(XPath20Matches('[a-z-[aeiou]]', 'b'), 'a subtraction');
  Check(XPath20Matches('[a-z--[x]]', '-'), 'a hyphen at the end of the positive group, before a subtraction');
  Check(XPath20Matches('[a--[x]]', '-'), 'a hyphen after a character, before a subtraction');
  Check(not XPath20Matches('[a-z--[x]]', 'x'), 'the subtraction still applies');
  CheckError('[0-9-.]', xrmXPath20, xecRegex, 'a hyphen after a range (XML Schema 1.0)');
  Check(XPathMatches('[0-9-.]', '-'), 'the same in the Saxon dialect');
  CheckError('(?:a)', xrmXPath20, xecRegex, '(?: in XPath 2.0');
  Check(XPath20Matches('^(a)\1$', 'aa'), 'a back-reference in XPath 2.0');
  Check(XPath20Matches('^a+?$', 'aa'), 'a reluctant quantifier in XPath 2.0');
end;

{ Matches and Replace with flags. }
function FlagMatches(const Pattern, Flags, S: string; Mode: TLandrixXmlRegexMode): Boolean;
var
  R: TLandrixXmlRegex;
begin
  R := TLandrixXmlRegex.Create(U(Pattern), Mode, U(Flags));
  try
    Result := R.Matches(U(S));
  finally
    R.Free;
  end;
end;

function FlagReplace(const Pattern, Flags, S, Replacement: string): string;
var
  R: TLandrixXmlRegex;
begin
  R := TLandrixXmlRegex.Create(U(Pattern), xrmXPath31, U(Flags));
  try
    Result := N(R.Replace(U(S), U(Replacement)));
  finally
    R.Free;
  end;
end;

procedure CheckFlagError(const Flags: string; Mode: TLandrixXmlRegexMode; const Msg: string);
var
  R: TLandrixXmlRegex;
begin
  Check(not LandrixXmlRegexFlagsValid(U(Flags), Mode), Msg + ' (check)');
  R := nil;
  try
    try
      R := TLandrixXmlRegex.Create(U('a'), Mode, U(Flags));
      FailNotRaised('ELandrixXmlError for ' + Msg);
    except
      on E: ELandrixXmlError do
        CheckEquals(Ord(xecRegex), Ord(E.Code), Msg);
    end;
  finally
    R.Free;
  end;
end;

{ A loop iteration that consumes nothing ends the loop with its captures,
  in the Pike VM as in the backtracking matcher (forced here by a
  back-reference to an empty group) and Saxon; "(?:a*?)+?b" and
  "(b*?)*?c" on "abc" are the known differences from Saxon, which matches
  at the "b" and the "c" only. }
procedure TestEmptyIterations;
const
  Cases: array[0..12, 0..3] of string = (
    ('b(?:x*?)*', 'bxx', '[$0]', '[b]xx'),
    ('(a*)+b', 'aaab', '[$1]', '[]'),
    ('(x*)*y', 'xxy', '[$0|$1]', '[xxy|]'),
    ('(a{0,2})*b', 'aaab', '[$0|$1]', '[aaab|]'),
    ('((a)|b*)*c', 'abbc', '[$0|$1|$2]', '[abbc||a]'),
    ('(b*?)*?c', 'bbc', '[$0|$1]', '[bbc|b]'),
    ('(?:a*?)+?b', 'ab', '[$0]', '[ab]'),
    ('(b*?)*?c', 'abc', '[$0|$1]', 'a[bc|b]'),
    { nested loops: the outermost iteration that started here counts }
    ('(?:(a*)*)*b', 'aaab', '[$0|$1]', '[aaab|]'),
    ('((a*)+)*c', 'aac', '[$0|$1|$2]', '[aac||]'),
    ('(?:(?:a?)*b?)*c', 'abc', '[$0]', '[abc]'),
    ('(?:(a?)*(b?))*c', 'abc', '[$0|$1|$2]', '[abc||]'),
    ('(?:a*b*)*c', 'abac', '[$0]', '[abac]'));
var
  I, J: Integer;
  R: TLandrixXmlRegex;
  P: string;
begin
  for I := 0 to High(Cases) do
    for J := 0 to 1 do
    begin
      P := Cases[I, 0];
      if J = 1 then
      begin
        R := TLandrixXmlRegex.Create(U(P), xrmXPath31);
        try
          P := '(?:' + P + ')()\' + IntToStr(R.GroupCount + 1);
        finally
          R.Free;
        end;
      end;
      R := TLandrixXmlRegex.Create(U(P), xrmXPath31);
      try
        CheckEqualsUtf8(U(Cases[I, 3]), R.Replace(U(Cases[I, 1]), U(Cases[I, 2])), P);
      finally
        R.Free;
      end;
    end;
end;

{ The flags s, m, x, q and the reluctant quantifiers (results as Saxon). }
procedure TestFlags;
begin
  CheckFlagError('s', xrmXsd, 'flags in XSD');
  CheckFlagError('q', xrmXPath20, 'q in XPath 2.0');
  CheckFlagError(' ', xrmXPath31, 'a space');
  CheckFlagError('X', xrmXPath31, 'an upper-case letter');
  Check(LandrixXmlRegexFlagsValid(U('ssmx'), xrmXPath20), 'repeated flags');
  { s }
  Check(not FlagMatches('a.b', '', 'a'#10'b', xrmXPath31), '. without s');
  Check(FlagMatches('a.b', 's', 'a'#10'b', xrmXPath31), '. with s and LF');
  Check(FlagMatches('a.b', 's', 'a'#13'b', xrmXPath31), '. with s and CR');
  { m }
  Check(not FlagMatches('^b', '', 'a'#10'b', xrmXPath31), '^ without m');
  Check(FlagMatches('^b', 'm', 'a'#10'b', xrmXPath31), '^ after an LF');
  Check(FlagMatches('a$', 'm', 'a'#10'b', xrmXPath31), '$ before an LF');
  Check(not FlagMatches('^$', 'm', 'a'#10, xrmXPath31), 'no line start after the last LF');
  Check(FlagMatches('^$', 'm', #10, xrmXPath31), 'an empty first line');
  Check(FlagMatches('\n$', 'm', 'a'#10, xrmXPath31), '$ at the end after an LF');
  Check(not FlagMatches('^b', 'm', 'a'#13'b', xrmXPath31), 'CR is no line end');
  { x }
  Check(FlagMatches('hello world', 'x', 'helloworld', xrmXPath31), 'x removes spaces');
  Check(not FlagMatches('hello[ ]world', 'x', 'helloworld', xrmXPath31), 'x keeps spaces in a class');
  Check(FlagMatches('hello\ sworld', 'x', 'hello world', xrmXPath31), 'x between a backslash and its letter');
  Check(FlagMatches('a\ [b', 'x', 'a[b', xrmXPath31), 'an escaped bracket after x');
  Check(FlagMatches('\p{ L u }', 'x', 'A', xrmXPath31), 'x in a category name');
  Check(FlagMatches('a{ 2 , 3 }', 'x', 'aa', xrmXPath31), 'x in a quantifier');
  { q }
  Check(FlagMatches('a.b(', 'q', 'xa.b(', xrmXPath31), 'q: literal');
  Check(not FlagMatches('a.b', 'q', 'axb', xrmXPath31), 'q: . is a dot');
  CheckEqualsStr('x$1y', FlagReplace('.', 'q', 'x.y', '$1'), 'q: the replacement is literal');
  { reluctant }
  CheckEqualsStr('xa', FlagReplace('a{2,3}?', '', 'aaa', 'x'), '{2,3}?');
  CheckEqualsStr('xxa', FlagReplace('a{2,3}?', '', 'aaaaa', 'x'), '{2,3}? twice');
  CheckEqualsStr('*c*bra', FlagReplace('a.*?a', '', 'abracadabra', '*'), '*?');
  CheckEqualsStr('carted', FlagReplace('^(.*?)d(.*)$', '', 'darted', '$1c$2'), 'groups with *?');
  CheckEqualsStr('bbbb', FlagReplace('A+?', '', 'AAAA', 'b'), '+?');
  CheckError('a*?', xrmXsd, xecRegex, 'no reluctant quantifier in XSD');
  { i (a sample of the table is checked against Saxon in tests/data/xpath/regexcase) }
  Check(FlagMatches('^ABC$', 'i', 'abc', xrmXPath31), 'i: characters');
  Check(FlagMatches('^[A-Z-[OI]]$', 'i', 'x', xrmXPath31), 'i: a range before a subtraction');
  Check(not FlagMatches('^[A-Z-[OI]]$', 'i', 'o', xrmXPath31), 'i: the subtraction with its variants');
  Check(not FlagMatches('^[^Q]$', 'i', 'q', xrmXPath31), 'i: a negated group');
  Check(not FlagMatches('^\p{Lu}$', 'i', 'm', xrmXPath31), 'i: categories unchanged');
  Check(FlagMatches('A.B', 'iq', 'xa.bx', xrmXPath31), 'i with q');
  Check(FlagMatches('^A{2}$', 'i', 'aA', xrmXPath20), 'i in XPath 2.0');
  { back-references (more cases against Saxon in tests/data/xpath/regexbackref) }
  Check(FlagMatches('^(a)\1$', '', 'aa', xrmXPath31), 'a back-reference');
  Check(not FlagMatches('^(a)\1$', '', 'aA', xrmXPath31), 'a back-reference is case-sensitive');
  Check(FlagMatches('^(a)\1$', 'i', 'aA', xrmXPath31), 'case-blind with i');
  Check(FlagMatches('^(#)abc\11$', '', '#abc#1', xrmXPath31), '\11 with one group is \1 and 1');
  Check(FlagMatches('^(a)?b\1$', '', 'b', xrmXPath31), 'an unset group matches empty');
  Check(FlagMatches('^(a*)*\1b$', '', 'aab', xrmXPath31), 'an empty iteration ends the loop');
  CheckError('(a)\2', xrmXPath31, xecRegex, 'a group that does not exist');
  CheckError('(a\1)', xrmXPath31, xecRegex, 'a group that is not closed');
  CheckError('(a)[\1]', xrmXPath31, xecRegex, 'a back-reference in a class');
  CheckError('(?:a)\1', xrmXPath31, xecRegex, 'a non-capturing group does not count');
  CheckEqualsStr('[a][b]x', FlagReplace('(.)\1', '', 'aabbx', '[$1]'), 'replace with a back-reference');
end;

procedure TestProperties;
var
  R: TLandrixXmlRegex;
begin
  R := TLandrixXmlRegex.Create(U('(a)(?:b)(c(d))?'), xrmXPath31);
  try
    CheckEquals(3, R.GroupCount, 'group count');
    Check(not R.MatchesEmptyString, 'does not match empty');
  finally
    R.Free;
  end;
  R := TLandrixXmlRegex.Create(U('x|'), xrmXPath31);
  try
    Check(R.MatchesEmptyString, 'x| matches empty');
  finally
    R.Free;
  end;
end;

{ Patterns that make backtracking engines run for ages. }
procedure TestLinearTime;
var
  R: TLandrixXmlRegex;
  S: string;
  Started: TDateTime;
begin
  S := StringOfChar('a', 20000);
  Started := Now;
  R := TLandrixXmlRegex.Create(U('(a*)*b'), xrmXPath31);
  try
    Check(not R.Matches(U(S)), '(a*)*b on a...a');
  finally
    R.Free;
  end;
  { three nested loops: a few states per position and loop }
  R := TLandrixXmlRegex.Create(U('(?:(?:(a*)*)*)*b'), xrmXPath31);
  try
    Check(not R.Matches(U(S)), '(?:(?:(a*)*)*)*b on a...a');
  finally
    R.Free;
  end;
  { the XRechnung telephone pattern on digits without a match at the end }
  R := TLandrixXmlRegex.Create(U('^.*([0-9].*){3,}x$'), xrmXPath31);
  try
    Check(not R.Matches(U(StringOfChar('1', 3000))), 'telephone-like pattern');
  finally
    R.Free;
  end;
  Check(Now - Started < 20 / (24 * 3600), 'well below 20 seconds');
end;

{ S as raw UTF-8: a native string would lose these characters on Delphi 6. }
function XsdMatchesUtf8(const Pattern: string; const S: TLandrixXmlUtf8): Boolean;
var
  R: TLandrixXmlRegex;
begin
  R := TLandrixXmlRegex.Create(U(Pattern), xrmXsd);
  try
    Result := R.Matches(S);
  finally
    R.Free;
  end;
end;

procedure TestUnicode;
begin
  { U+0663 ARABIC-INDIC DIGIT THREE is \d, U+00BD VULGAR FRACTION ONE HALF is not }
  Check(XsdMatchesUtf8('\d', Utf8Bytes([$D9, $A3])), 'Nd digit');
  Check(not XsdMatchesUtf8('\d', Utf8Bytes([$C2, $BD])), 'No is not \d');
  Check(XsdMatchesUtf8('.', Utf8Bytes([$F0, $9F, $98, $80])), '. matches one supplementary character');
  Check(not XsdMatchesUtf8('..', Utf8Bytes([$F0, $9F, $98, $80])),
    'a supplementary character is one character');
end;

{ XSD mode follows XML Schema 1.0 as Xerces (results checked with the JDK
  validator); the XPath rules come from Saxon through the generated data. }
procedure TestXsdHyphens;
const
  Valid: array[0..9] of string = ('[--]', '[-]', '[-a-z]', '[a-z-]', '[a-z-[x]]', '[\--z]',
    '[--[a]]', '[^-a]', '[\d-]', '[^--]');
  Invalid: array[0..11] of string = ('[a-z-0-9]', '[\d-z]', '[--z]', '[a-z--[x]]', '[a-k-z]',
    '[A-Za-z0-9-_]', '[\w-.]', '[a--]', '[\d--z]', '[!--]', '[a--[x]]', '[a-z---[x]]');
var
  I: Integer;
begin
  { the valid patterns must compile; what they match is checked below }
  for I := 0 to High(Valid) do
    XsdMatches(Valid[I], '-');
  for I := 0 to High(Invalid) do
    CheckError(Invalid[I], xrmXsd, xecRegex, 'XSD ' + Invalid[I]);
  Check(XsdMatches('[--]+', '--'), '[--] is a hyphen');
  Check(not XsdMatches('[--]', 'a'), '[--] is only a hyphen');
  Check(XsdMatches('[\--z]+', '-az'), 'escaped hyphen starts a range');
  Check(not XsdMatches('[a-z-[x]]', 'x'), 'subtraction after a range');
  Check(XsdMatches('[--[a]]', '-'), 'hyphen minus a');
  Check(not XsdMatches('[^--]', '-'), 'negated hyphen');
  Check(XPathMatches('[a-z-0-9]', '-'), 'XPath: hyphen after a range is literal');
  Check(XPathMatches('^[\w-.]+$', 'a-b.c'), 'XPath: hyphen after a class escape is literal');
end;

procedure CheckLimit(const Pattern: string; const Name: string);
var
  Started: TDateTime;
begin
  Started := Now;
  CheckError(Pattern, xrmXPath31, xecLimit, Name);
  Check(Now - Started < 2 / (24 * 3600), Name + ': fails fast');
end;

{ Oversized programs fail before they are built; large ones compile in
  linear time and run without recursion. }
{ A back-reference pattern with exponential backtracking stops at the
  step budget with xecLimit, never with a silent mismatch. }
procedure CheckBacktrackBudget;
var
  R: TLandrixXmlRegex;
  Raised: Boolean;
  Started: TDateTime;
begin
  Started := Now;
  Raised := False;
  R := TLandrixXmlRegex.Create(U('^(a|a)*\1$'), xrmXPath31);
  try
    try
      R.Matches(U(StringOfChar('a', 40) + 'b'));
    except
      on E: ELandrixXmlError do
        Raised := E.Code = xecLimit;
    end;
  finally
    R.Free;
  end;
  Check(Raised, 'the backtracking budget');
  { the characters a back-reference compares count too }
  Raised := False;
  R := TLandrixXmlRegex.Create(U('^(a+)\1b$'), xrmXPath31);
  try
    try
      R.Matches(U(StringOfChar('a', 100000) + 'c'));
    except
      on E: ELandrixXmlError do
        Raised := E.Code = xecLimit;
    end;
  finally
    R.Free;
  end;
  Check(Raised, 'the budget counts compared characters');
  Check(Now - Started < 30 / (24 * 3600), 'the budget ends the search in time');
end;

procedure TestLimits;
var
  Raised: Boolean;
  R: TLandrixXmlRegex;
  Started: TDateTime;
  S: string;
  I: Integer;
begin
  CheckLimit('x{100001}', 'repetition above the limit');
  CheckLimit('x{99999}y{2}', 'repetitions above the limit together');
  CheckLimit('(x{1000}){200}', 'nested repetition above the limit');
  CheckLimit('(xy){2147483647}', 'a group MaxInt times');
  CheckBacktrackBudget;
  Check(XPathMatches('^a{0000000001}$', 'a'), 'leading zeros in a quantifier');
  Check(XPathMatches('^a{0000000000001,00000000000000002}$', 'aa'), 'leading zeros in both bounds');
  CheckError('a{99999999999,9999999999}', xrmXPath31, xecRegex, 'm < n beyond MaxInt');
  CheckLimit('a{1000000000}', 'a character 10^9 times');
  Check(not XPathMatches('a{99999999999999999999}', 'aaa'), 'a character more often than any string is long');
  Check(not XsdMatches('a{2147483647}', 'a'), 'the same in XSD');
  { an upper limit too large for the program (CIUS-PT has the first one) }
  Check(XPathMatches('^(.{1,6826666})$', 'abc'), 'up to 6826666 characters');
  Check(XPathMatches('^.{1,50000}$', 'abc'), 'up to 50,000 characters, just too large with the anchors');
  Check(not XPathMatches('^(.{1,6826666})$', ''), 'up to 6826666 characters: at least one');
  Check(not XPathMatches('^(.{4,6826666})$', 'abc'), 'up to 6826666 characters: at least four');
  Check(XsdMatches('[a-c]{0,99999999999}', 'abc'), 'an upper limit above MaxInt');
  Check(XPathMatches('^.{1,100000}$', StringOfChar('a', 100000)), 'a string as long as the limit');
  Raised := False;
  try
    XPathMatches('^.{1,100000}$', StringOfChar('a', 100001));
  except
    on E: ELandrixXmlError do
      Raised := E.Code = xecLimit;
  end;
  Check(Raised, 'a string longer than the limit');
  CheckLimit(StringOfChar('(', 1001) + 'a' + StringOfChar(')', 1001), 'nested groups');
  Check(XPathMatches(StringOfChar('(', 50) + 'a' + StringOfChar(')', 50), 'a'), '50 nested groups within the parser''s stack');
{$IFDEF MSWINDOWS}
  { 64 KB of parser stack on Windows: fewer than 300 group levels with every
    compiler there }
  CheckLimit(StringOfChar('(', 400) + 'a' + StringOfChar(')', 400), 'nested groups beyond the parser''s stack');
{$ENDIF}
  S := '[a';
  for I := 1 to 1001 do
    S := S + '-[a';
  CheckLimit(S + StringOfChar(']', 1002), 'nested subtractions');
  Started := Now;
  { (a?) is four instructions: 80000 in all, every split nested in the
    previous copy; a recursive thread walk overflowed the stack here }
  R := TLandrixXmlRegex.Create(U('(a?){20000}'), xrmXsd);
  try
    Check(R.Matches(U('aaa')), '(a?){20000} on aaa');
    Check(not R.Matches(U('aab')), '(a?){20000} on aab');
  finally
    R.Free;
  end;
  R := TLandrixXmlRegex.Create(U('x{0,49000}'), xrmXsd);
  try
    Check(R.Matches(U(StringOfChar('x', 100))), 'x{0,49000}');
  finally
    R.Free;
  end;
  Check(Now - Started < 20 / (24 * 3600), 'large programs well below 20 seconds');
end;

procedure TestInvalidUtf8;
var
  R: TLandrixXmlRegex;
begin
  R := nil;
  try
    try
      R := TLandrixXmlRegex.Create(Utf8Bytes([Ord('a'), $FF]), xrmXsd);
      FailNotRaised('ELandrixXmlError for a malformed pattern');
    except
      on E: ELandrixXmlError do
        CheckEquals(Ord(xecInvalidUnicode), Ord(E.Code), 'malformed pattern');
    end;
  finally
    R.Free;
  end;
  R := TLandrixXmlRegex.Create(U('a'), xrmXPath31);
  try
    try
      R.Matches(Utf8Bytes([Ord('a'), $C3]));
      FailNotRaised('ELandrixXmlError for malformed input');
    except
      on E: ELandrixXmlError do
        CheckEquals(Ord(xecInvalidUnicode), Ord(E.Code), 'malformed input');
    end;
  finally
    R.Free;
  end;
end;

procedure TestCategories;
begin
  Check(XsdMatchesUtf8('\p{C}', Utf8Bytes([1])), 'Cc is in C');
  { U+0378 is unassigned in Unicode 6.2.0 }
  Check(XsdMatchesUtf8('\p{Cn}', Utf8Bytes([$CD, $B8])), 'unassigned is Cn');
  Check(not XsdMatchesUtf8('\p{Cn}', U('a')), 'a is not Cn');
  Check(XsdMatches('\P{Nd}', 'a'), 'a is not Nd');
  Check(not XsdMatches('\P{Nd}', '5'), '5 is Nd');
end;

{ The class escapes and categories of the XML Schema mode against Xerces
  (tests/data/regex/xsd-classes.txt, from tools/gen-regex-xsd-classes.py):
  the first and last code point of every range match, the neighbours do
  not, and the other way round for the complement (\P, \D, \W, \S, \I,
  \C). Surrogates are skipped (UTF-8 has none). }
procedure TestXsdClasses;
var
  L: TStringList;
  K, P, Q, Lo, Hi, Prev: Integer;
  Fields: TFields;
  Line, Negated: string;
  R, Neg: TLandrixXmlRegex;

  procedure Probe(CP: Integer; Inside: Boolean);
  var
    Cps: TLandrixXmlCodePoints;
    S: TLandrixXmlUtf8;
  begin
    if (CP < 0) or (CP > $10FFFF) or ((CP >= $D800) and (CP <= $DFFF)) then
      Exit;
    Cps := nil;
    SetLength(Cps, 1);
    Cps[0] := CP;
    S := LandrixXmlCodePointsToUtf8(Cps, 0, 1);
    if R.Matches(S) <> Inside then
      Check(False, Fields[0] + ' U+' + IntToHex(CP, 4) + ' as Xerces');
    if (Neg <> nil) and (Neg.Matches(S) = Inside) then
      Check(False, Negated + ' U+' + IntToHex(CP, 4) + ' as Xerces');
  end;

begin
  Fields := nil;
  R := nil;
  Neg := nil;
  L := TStringList.Create;
  try
    L.LoadFromFile(DataFile('xsd-classes.txt'));
    CheckEquals(43, L.Count, 'the classes of the data file');
    for K := 0 to L.Count - 1 do
    begin
      Fields := SplitTabs(L[K]);
      Negated := '';
      if Copy(Fields[0], 1, 2) = '\p' then
        Negated := '\P' + Copy(Fields[0], 3, MaxInt)
      else if Length(Fields[0]) = 2 then
        Negated := '\' + UpperCase(Fields[0][2]);
      R := TLandrixXmlRegex.Create(U(Fields[0]), xrmXsd);
      if Negated <> '' then
        Neg := TLandrixXmlRegex.Create(U(Negated), xrmXsd);
      Line := Fields[1] + ' ';
      Prev := -2;
      P := 1;
      while P < Length(Line) do
      begin
        Q := P;
        while (Q < Length(Line)) and (Line[Q] <> '-') do
          Inc(Q);
        if Line[Q] <> '-' then
        begin
          Check(False, 'a range lo-hi in line ' + IntToStr(K + 1));
          Break;
        end;
        Lo := StrToInt('$' + Copy(Line, P, Q - P));
        P := Q + 1;
        Q := P;
        while (Q < Length(Line)) and (Line[Q] <> ' ') do
          Inc(Q);
        Hi := StrToInt('$' + Copy(Line, P, Q - P));
        P := Q + 1;
        Check(Lo > Prev + 1, 'ranges sorted and apart: ' + Fields[0]);
        Probe(Lo, True);
        Probe(Hi, True);
        Probe(Lo - 1, False);
        Probe(Hi + 1, False);
        Prev := Hi;
      end;
      FreeAndNil(R);
      FreeAndNil(Neg);
    end;
  finally
    R.Free;
    Neg.Free;
    L.Free;
  end;
end;

{ Block escapes: Saxon's blocks in the XPath modes, Xerces' in XSD (more
  cases against Saxon in tests/data/xpath/regexblocks). }
procedure TestBlocks;
var
  Ext: AnsiString;
  R: TLandrixXmlRegex;
begin
  Check(XPathMatches('^\p{IsBasicLatin}+$', 'abc'), 'IsBasicLatin');
  Check(not XPathMatches('\P{IsBasicLatin}', 'abc'), 'not IsBasicLatin');
  Check(XsdMatches('\p{IsBasicLatin}+', 'abc'), 'IsBasicLatin in XSD');
  Check(XPath20Matches('^\p{IsGreek}$', 'x') = False, 'IsGreek (old name) in XPath 2.0');
  CheckError('\p{IsFoo}', xrmXPath31, xecRegex, 'an unknown block');
  CheckError('\P{IsFoo}', xrmXPath31, xecRegex, 'an unknown block, negated');
  CheckError('\p{IsHighSurrogates}', xrmXsd, xecRegex, 'Xerces knows no surrogate blocks');
  CheckError('\p{IsArabicSupplement}', xrmXsd, xecRegex, 'Xerces knows Unicode 3.1 only');
  Check(XsdMatches('\p{Basic Latin}+', 'abc'), 'a plain block name in XSD (Xerces)');
  Check(not XsdMatches('\P{Basic Latin}+', 'abc'), 'a plain block name negated');
  CheckError('\p{BasicLatin}', xrmXsd, xecRegex, 'Xerces: a plain name keeps its spaces');
  CheckError('\p{IsBasic Latin}', xrmXsd, xecRegex, 'Xerces: no spaces after Is');
  CheckError('\p{Basic Latin}', xrmXPath31, xecRegex, 'Saxon: no plain block names');
  Check(XPathMatches('\p{IsBasic_Latin}', 'a'), 'Saxon ignores underscores after Is');
  Check(FlagMatches('^\p{ I s B a s i c L a t i n }+$', 'x', 'hello world', xrmXPath31),
    'spaces removed by x; the space of the input is Basic Latin');
  Check(FlagMatches('^\p{ IsBasicLatin}+$', 'x', 'helloworld', xrmXPath31), 'x inside the braces');
  { U+2A6DF: in CJK Unified Ideographs Extension B since Unicode 4.1 (Saxon),
    not in Xerces' Unicode 3.1 block }
  Ext := AnsiChar($F0) + AnsiChar($AA) + AnsiChar($9B) + AnsiChar($9F);
  Check(not XsdMatchesUtf8('\p{IsCJKUnifiedIdeographsExtensionB}', LandrixXmlBufToUtf8(PAnsiChar(Ext), 4)),
    'the block in Xerces');
  R := TLandrixXmlRegex.Create(U('\p{IsCJKUnifiedIdeographsExtensionB}'), xrmXPath31);
  try
    Check(R.Matches(LandrixXmlBufToUtf8(PAnsiChar(Ext), 4)), 'the block in Saxon');
  finally
    R.Free;
  end;
end;

{ The matches of Pattern in S in the mode of XPath 4.0: per match the
  positions (from 0) of its start and end and of those of its groups, "-"
  for a group that took no part; matches apart by ";". }
function Found40(const Pattern, Flags, S: string): string;
var
  R: TLandrixXmlRegex;
  Text, Found: TLandrixXmlCodePoints;
  I: Integer;
begin
  Result := '';
  Text := nil;
  Found := nil;
  R := nil;
  try
    try
      R := TLandrixXmlRegex.Create(U(Pattern), xrmXPath40, U(Flags));
      Found := R.Analyze(U(S), Text);
      for I := 0 to Integer(Length(Found)) div 2 - 1 do
      begin
        if I > 0 then
          if I mod (R.GroupCount + 1) = 0 then
            Result := Result + '; '
          else
            Result := Result + ' ';
        if Found[2 * I] < 0 then
          Result := Result + '-'
        else
          Result := Result + IntToStr(Found[2 * I]) + ',' + IntToStr(Found[2 * I + 1]);
      end;
    except
      on E: ELandrixXmlError do
        if E.Code = xecRegex then
          Result := 'invalid'
        else if E.Code = xecLimit then
          Result := 'limit'
        else
          Result := E.Message;
    end;
  finally
    R.Free;
  end;
end;

{ Pattern, flags, text and what Found40 gives }
procedure CheckFound(const Cases: array of string);
var
  I: Integer;
begin
  I := 0;
  while I < High(Cases) do
  begin
    CheckEqualsStr(Cases[I + 3], Found40(Cases[I], Cases[I + 1], Cases[I + 2]),
      Cases[I] + ' (' + Cases[I + 1] + ') in "' + Cases[I + 2] + '"');
    Inc(I, 4);
  end;
end;

{ The syntax the draft of XPath 4.0 adds (section 6.1). }
procedure TestXPath40Syntax;
const
  { only in XPath 4.0, and what is no longer allowed there }
  New: array[0..12] of string = ('a(?=b)', 'a(?!b)', '(?<=a)b', '(?<!a)b', '(*positive_lookahead:a)',
    '(*negative_lookahead:a)', '(*positive_lookbehind:a)', '(*negative_lookbehind:a)', '(?<n>a)', '\bab', '\Bb', '\#',
    '\p{Script=Latin}');
  Old: array[0..4] of string = ('^*a', 'b$?', '(^)*a|^{2}', '\p{IsBasic_Latin}', '\p{IsBasic Latin}');
  Invalid: array[0..41] of string = ('(?=a)*', '(?!a)+', '(?<=a)?', '(?<!a){2}', '\b*', '\B?', '^??', '(?=a', '(?=a))',
    '(?a)', '(?', '(?<=', '(*', '(*a)', '(*positive_lookahead)', '(* positive_lookahead:a)', '(*Positive_lookahead:a)',
    '(?<>a)', '(?<1a>a)', '(?<a-b>a)', '(?<a_b>a)', '(?<a', '(?<a>x)(?<a>y)', '\k<a>', '(?<a>x)\k<b>', '(?<a>x)\ka',
    '(?<a>x\k<a>)', '(?<a>x)\k<a', '(?<a>x)[\k<a>]', '[\b]', '[\B]', '(?<=(a))', '(?<=a*)', '(?<=a{2})', '(?<=^a)',
    '(?<=a$)', '(?<=\bb)', '(a)(?<=\1)', '(?<n>a)(?<=\k<n>)', '(?<=(?=a))', '\p{Script=latin}', '\p{script=Latin}');
var
  I: Integer;
begin
  for I := 0 to High(New) do
  begin
    CheckError(New[I], xrmXPath31, xecRegex, New[I] + ' in XPath 3.1');
    CheckError(New[I], xrmXPath20, xecRegex, New[I] + ' in XPath 2.0');
    CheckError(New[I], xrmXsd, xecRegex, New[I] + ' in XSD');
    FlagMatches(New[I], '', 'ab', xrmXPath40);
  end;
  for I := 0 to High(Old) do
  begin
    CheckError(Old[I], xrmXPath40, xecRegex, Old[I] + ' in XPath 4.0');
    FlagMatches(Old[I], '', 'ab', xrmXPath31);
  end;
  for I := 0 to High(Invalid) do
    CheckError(Invalid[I], xrmXPath40, xecRegex, Invalid[I]);
  { a parenthesis is no assertion, and what follows an old construct stays }
  CheckFound(['(?:^)*a', '', 'aa', '0,1; 1,2',
    '(\b)?a', '', 'aa', '0,1 0,0; 1,2 -',
    '(?:a|b){2}?c', '', 'abc', '0,3',
    '[a-c-[b]-]', '', 'a', 'invalid',
    '[\w-.]+', '', 'a-b.c', '0,5',
    '[\#a]+\#', '', 'a##', '0,3']);
  { lookahead: nothing is consumed, the first way to match decides }
  CheckFound(['a(?=b)', '', 'acab', '2,3',
    'a(?!b)', '', 'abac', '2,3',
    'a(*positive_lookahead:b)', '', 'acab', '2,3',
    'a(*negative_lookahead:b)', '', 'abac', '2,3',
    '(?=)a(?!)', '', 'a', '',
    'a*(?=x)', '', 'aaax', '0,3; 3,3',
    '(?=(a|ab))(?:\1c|abd)', '', 'abc', '',
    '(?=(a|ab))abc', '', 'abc', '0,3 0,1',
    '(?=(a+))a*b\1', '', 'baaabac', '3,6 3,4',
    '(?!(a)b)a(c)', '', 'abac', '2,4 - 3,4',
    '(?=(?!(a)b)(a))a', '', 'abac', '2,3 - 2,3',
    '(?!(?!(a)b))a', '', 'abac', '0,1 -',
    '(?:(?=(a)|(b))[ab])+', '', 'abc', '0,2 0,1 1,2',
    '(?:(?=(a))a|(?=(b))b)*?c', '', 'abc', '0,3 0,1 1,2',
    '(?=(a)b)ac|ab', '', 'ab', '0,2 -',
    '(?=(?=(a))(ab))a', '', 'ab', '0,1 0,1 0,2']);
  { a reference to a group in a lookahead matches behind it only }
  CheckFound(['(?=a*(b))a\1', '', 'ab', '',
    '(?=a*(b))ab\1', '', 'abb', '0,3 1,2',
    '(?=(?<x>a))a\k<x>', '', 'aa', '0,2 0,1',
    '(?=(a)|b)[ab]\1', '', 'bxaa', '0,1 -; 2,4 2,3',
    '(?=(a)\1)a', '', 'baa', '1,2 1,2']);
  { lookbehind }
  CheckFound(['(?<=a)b', '', 'babb', '2,3',
    '(?<!a)b', '', 'babb', '0,1; 3,4',
    '(*positive_lookbehind:a)b', '', 'babb', '2,3',
    '(*negative_lookbehind:a)b', '', 'babb', '0,1; 3,4',
    '(?<=ab|c|)x', '', 'x', '0,1',
    '(?<=ab|c)x', '', 'xaxabxcx', '5,6; 7,8',
    '(?<!ab|c)x', '', 'xaxabxcx', '0,1; 2,3',
    '(?<=[^a-c].\s)x', '', 'da xaa x', '3,4',
    '(?<=,)', '', 'a,b,', '2,2; 4,4',
    '(?<=A)b', 'i', 'ab', '1,2',
    '(?=b)(?<=a)b', '', 'bab', '2,3',
    '(?=.(?<=a)(b))', '', 'cbab', '2,2 3,4']);
  { word boundaries: "_" is no character of \w, "+" is }
  CheckFound(['\b', '', 'ab c', '0,0; 2,2; 3,3; 4,4',
    '\B', '', 'ab c', '1,1',
    '\b', '', '', '',
    '\B', '', '', '0,0',
    '\B', '', ' ', '0,0; 1,1',
    '\b.', '', 'a_+-', '0,1; 1,2; 2,3; 3,4',
    '(a)\b\1?', '', 'aa a', '1,2 1,2; 3,4 3,4']);
  { named groups keep their numbers }
  CheckFound(['(?<y>\d+)-(\d+)-(?<D2>\d+)\2', '', '1-2-32', '0,6 0,1 2,3 4,5',
    '(?<q>[xy]).*\k<q>', '', 'axbyxc', '1,5 1,2',
    '(?<q>[xy]).*\k<q>', 'i', 'axbyXc', '1,5 1,2']);
  { $ with the flag m: no line after a final newline }
  CheckFound(['$', 'm', 'a'#10'b', '1,1; 3,3',
    '$', 'm', 'a'#10, '1,1',
    '\n$', 'm', 'a'#10, '',
    '$', 'm', '', '0,0',
    '^$', 'm', 'a'#10, '',
    '$', '', 'a'#10, '2,2']);
end;

{ The flag c and the scripts and case variants of XPath 4.0. }
procedure TestXPath40Flags;
var
  R: TLandrixXmlRegex;

  { whether Pattern (flag i) matches the UTF-8 characters A and then B }
  function Folds(const Pattern: TLandrixXmlUtf8; const A, B: array of Byte): Boolean;
  var
    F: TLandrixXmlRegex;
  begin
    F := TLandrixXmlRegex.Create(U('^') + Pattern + U('$'), xrmXPath40, U('i'));
    try
      Result := F.Matches(Utf8Bytes(A) + Utf8Bytes(B));
    finally
      F.Free;
    end;
  end;

  { whether the character C is in the class of the category escape Name }
  function Has(const Name: string; const C: array of Byte): Boolean;
  begin
    FreeAndNil(R);
    R := TLandrixXmlRegex.Create(U('^' + Name + '$'), xrmXPath40);
    Result := R.Matches(Utf8Bytes(C));
  end;

begin
  CheckFlagError('c', xrmXPath31, 'c in XPath 3.1');
  CheckFlagError('c', xrmXPath20, 'c in XPath 2.0');
  Check(LandrixXmlRegexFlagsValid(U('smixqcc'), xrmXPath40), 'the flags of XPath 4.0');
  CheckFlagError('C', xrmXPath40, 'an upper-case letter');
  CheckFound(['(a#one#)(b#two#)', 'c', 'ab', '0,2 0,1 1,2',
    'a#to the end (', 'c', 'ab', '0,1',
    'a\#b#(#', 'c', 'a#b', '0,3',
    'a[#b]#[#c', 'c', 'a#c', '0,3',
    'a#\#b', 'c', 'ab', '0,2',
    'a # b # c', 'cx', 'ac', '0,2',
    'a#b#c', '', 'a#b#c', '0,5',
    'a#b#', 'cq', 'ab a#b#', '3,7']);
  Check(FlagMatches('a#', '', 'a#', xrmXPath31), 'a # in XPath 3.1');
  R := nil;
  try
    { U+1F00 is Greek, but in the block Greek Extended; U+3001 is Common
      with script extensions; U+0342 is Inherited, with the extension Greek;
      U+0378 is unassigned }
    Check(Has('\p{Script=Greek}', [$E1, $BC, $80]), 'Greek');
    Check(Has('\p{Script=Grek}', [$E1, $BC, $80]), 'the alias Grek');
    Check(not Has('\P{Script=Grek}', [$E1, $BC, $80]), 'not Greek');
    Check(not Has('\p{IsGreek}', [$E1, $BC, $80]), 'the block');
    Check(Has('\p{Script_Extensions=Hani}', [$E3, $80, $81]), 'the extension Han');
    Check(not Has('\p{Script=Hani}', [$E3, $80, $81]), 'the script Han');
    Check(Has('\p{Script=Common}', [$E3, $80, $81]), 'Common');
    Check(not Has('\p{Script_Extensions=Common}', [$E3, $80, $81]), 'no longer Common');
    Check(Has('[\P{Script_Extensions=Zyyy}]', [$E3, $80, $81]), 'negated, in a class');
    Check(Has('\p{Script=Inherited}', [$CD, $82]), 'Inherited');
    Check(Has('\p{Script_Extensions=Grek}', [$CD, $82]), 'the extension Greek');
    Check(not Has('\p{Script=Grek}', [$CD, $82]), 'not the script Greek');
    Check(Has('\p{Script=Unknown}', [$CD, $B8]), 'an unassigned character');
    Check(Has('\p{Script_Extensions=Zzzz}', [$CD, $B8]), 'also by the extensions');
    Check(not Has('\p{Script=Zzzz}', [Ord('a')]), 'a is assigned');
    Check(Has('\P{Script=Katakana_Or_Hiragana}', [Ord('a')]), 'a script without characters');
  finally
    R.Free;
  end;
  { the characters with one lower-case or upper-case form: U+1E9E and
    U+00DF, U+FB05 and U+FB06, U+212A and k; not U+0130 and i }
  Check(Folds(U('(.)\1'), [$C3, $9F], [$E1, $BA, $9E]), 'the sharp s in a reference');
  Check(Folds(Utf8Bytes([$C3, $9F, Ord('+')]), [$C3, $9F], [$E1, $BA, $9E]), 'the sharp s');
  Check(Folds(U('(.)\1'), [$EF, $AC, $85], [$EF, $AC, $86]), 'the ligatures st');
  Check(Folds(U('k+'), [$E2, $84, $AA], [Ord('K')]), 'the kelvin sign');
  Check(not Folds(U('i+'), [$C4, $B0], [Ord('i')]), 'the I with a dot');
  Check(not Folds(U('(.)\1'), [$C4, $B0], [Ord('i')]), 'the I with a dot in a reference');
  Check(not Folds(U('[a-z]+'), [$C4, $B0], [Ord('i')]), 'the I with a dot in a range');
end;

{ The limits hold for the new constructs: an answer or xecLimit, on the
  default stack of the main thread. }
procedure TestXPath40Limits;
var
  S: string;
  I: Integer;
  Started: TDateTime;

  function Repeat40(const Part: string; Count: Integer): string;
  var
    K: Integer;
  begin
    Result := '';
    for K := 1 to Count do
      Result := Result + Part;
  end;

begin
  Started := Now;
  { exponential, in a lookahead and around one }
  CheckEqualsStr('limit', Found40('^(?=(a+)+b)', '', StringOfChar('a', 40)), 'nested quantifiers in a lookahead');
  CheckEqualsStr('limit', Found40('^(?:(?=a)a+)+b', '', StringOfChar('a', 40)), 'nested quantifiers around one');
  CheckEqualsStr('limit', Found40('^(?!(a|a)*b)', '', StringOfChar('a', 40)), 'in a negative lookahead');
  { quadratic: an answer for a short text }
  CheckEqualsStr('', Found40('(?=.*x)', '', StringOfChar('a', 1000)), 'a search to the end from every place');
  CheckEqualsStr('limit', Found40('(?=.*x)', '', StringOfChar('a', 20000)), 'the same in a long text');
  { linear: a long text needs few steps }
  CheckEqualsStr('100000,100001', Found40('a(?=b)', '', StringOfChar('a', 100001) + 'b'), 'a long text');
  CheckEqualsStr('0,200000 0,100000', Found40('^(?=(a+)b)(?:a|b)*$', '',
    StringOfChar('a', 100000) + StringOfChar('b', 100000)), 'a long lookahead');
  { no lookahead: linear for every text, as ever }
  CheckEqualsStr('', Found40('(?:(?<=a)a+\b)+c', '', StringOfChar('a', 100000)), 'without a lookahead');
  { empty iterations end }
  CheckFound(['(?:(?=a))*a', '', 'a', '0,1',
    '(?:(?!b)|(?=a))+', '', 'a', '0,0; 1,1',
    '(?=(a*)*)b', '', 'b', '0,1 0,0',
    '(?:\b|(?<=a))*', '', 'a', '0,0; 1,1']);
  { nesting: 50 levels everywhere, more only as the stack of the parser
    allows, as for other groups }
  S := Repeat40('(?=', 50) + 'a' + StringOfChar(')', 50);
  CheckEqualsStr('0,1', Found40(S + 'a', '', 'ab'), '50 lookaheads in each other');
  S := Repeat40('(?!', 50) + 'a' + StringOfChar(')', 50);
  CheckEqualsStr('0,1', Found40(S + 'a', '', 'ab'), '50 negative ones');
  S := Repeat40('(?=', 1001) + 'a' + StringOfChar(')', 1001);
  CheckError(S, xrmXPath40, xecLimit, '1001 lookaheads in each other');
  { the size of the program }
  CheckError('(?:(?=a)a){30000}', xrmXPath40, xecLimit, 'many copies of a lookahead');
  CheckError('(?:(?<=' + StringOfChar('a', 200) + ')a){1000}', xrmXPath40, xecLimit, 'many copies of a lookbehind');
  CheckEqualsStr('0,3; 3,3; 4,4', Found40('(?:(?=a)a){0,15000}', '', 'aaab'), '15,000 lookaheads');
  { names }
  S := '';
  for I := 1 to 1000 do
    S := S + '(?<n' + IntToStr(I) + '>)';
  FlagMatches(S, '', 'a', xrmXPath40);
  CheckError(S + '(?<n0>)', xrmXPath40, xecLimit, 'more than 1000 names');
  Check(Now - Started < 60 / (24 * 3600), 'the limits end a search in time');
end;

procedure Register;
begin
  RegisterTest('Regex.GeneratedData', TestGeneratedData);
  RegisterTest('Regex.XPath40Syntax', TestXPath40Syntax);
  RegisterTest('Regex.XPath40Flags', TestXPath40Flags);
  RegisterTest('Regex.XPath40Limits', TestXPath40Limits);
  RegisterTest('Regex.XsdDialect', TestXsdDialect);
  RegisterTest('Regex.XPath20Dialect', TestXPath20Dialect);
  RegisterTest('Regex.Blocks', TestBlocks);
  RegisterTest('Regex.EmptyIterations', TestEmptyIterations);
  RegisterTest('Regex.Flags', TestFlags);
  RegisterTest('Regex.Properties', TestProperties);
  RegisterTest('Regex.LinearTime', TestLinearTime);
  RegisterTest('Regex.Unicode', TestUnicode);
  RegisterTest('Regex.XsdHyphens', TestXsdHyphens);
  RegisterTest('Regex.Limits', TestLimits);
  RegisterTest('Regex.InvalidUtf8', TestInvalidUtf8);
  RegisterTest('Regex.Categories', TestCategories);
  RegisterTest('Regex.XsdClasses', TestXsdClasses);
end;

end.
