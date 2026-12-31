{ LandrixXml - dependency-free XML library for Delphi and Free Pascal.

  Copyright (c) 2026 Landrix Software
  Licensed under the MIT License. See the LICENSE file in the project root
  or https://opensource.org/licenses/MIT for the full license text.

  Tests for the Schematron validator: the rule sets of
  tests/data/schematron/rules on the documents of ubl/ and cii/, compared
  with the SVRL of the KoSIT validator's XSLT under Saxon
  (tools/gen-schematron-testdata.py): the fired rules in order and every
  failed assert with id, flag, location and message; a document Saxon
  stops on must give a dynamic error. Plus small rule files for matching,
  results and load errors, and validators in several threads sharing one
  rule set. }

unit LandrixXmlTestSchematron;

{$I LandrixXml.inc}

interface

procedure Register;

implementation

uses
  SysUtils,
  Classes,
  LandrixXmlBase,
  LandrixXmlDecimal,
  LandrixXmlXsdTypes,
  LandrixXmlDom,
  LandrixXmlXPathTree,
  LandrixXmlXPath,
  LandrixXmlWriter,
  LandrixXmlSchematron,
  LandrixXmlSchematronCompiler,
  LandrixXmlTestFramework;

function U(const S: string): TLandrixXmlUtf8;
begin
  Result := LandrixXmlStringToUtf8(S);
end;

{ the bytes of A as UTF-8 text, without conversion }
function Raw(const A: AnsiString): TLandrixXmlUtf8;
begin
  Result := '';
  SetLength(Result, Length(A));
  if Length(A) > 0 then
    Move(A[1], Result[1], Length(A));
end;

function DataPath(const Name: string): string;
begin
  Result := IncludeTrailingPathDelimiter(RepositoryRoot) + 'tests' + PathDelim + 'data' + PathDelim + 'schematron' +
    PathDelim + Name;
end;

function FileBytes(const FileName: string): TLandrixXmlUtf8;
var
  Stream: TFileStream;
begin
  Result := '';
  Stream := TFileStream.Create(FileName, fmOpenRead or fmShareDenyWrite);
  try
    SetLength(Result, Integer(Stream.Size));
    if Length(Result) > 0 then
      Stream.ReadBuffer(Result[1], Length(Result));
  finally
    Stream.Free;
  end;
end;

function Lines(const FileName: string): TLandrixXmlUtf8Array;
var
  S: TLandrixXmlUtf8;
  I, Start, N: Integer;
begin
  Result := nil;
  S := FileBytes(FileName);
  N := 0;
  Start := 1;
  for I := 1 to Length(S) + 1 do
    if (I > Length(S)) or (S[I] = #10) then
    begin
      if I > Start then
      begin
        if N = Length(Result) then
          SetLength(Result, 2 * N + 64);
        Result[N] := Copy(S, Start, I - Start);
        if Result[N][Length(Result[N])] = #13 then
          SetLength(Result[N], Length(Result[N]) - 1);
        Inc(N);
      end;
      Start := I + 1;
    end;
  SetLength(Result, N);
end;

const
  KindText: array[TLandrixXmlSchematronResultKind] of string = ('failed-assert', 'successful-report',
    'dynamic-error');

{ The results of the last validation in the format of expected-*.txt. }
function ActualLines(V: TLandrixXmlSchematronValidator; out DynamicErrors: Integer): TLandrixXmlUtf8;
var
  I, P: Integer;
  R: TLandrixXmlSchematronResult;
  S: TLandrixXmlUtf8;
begin
  Result := '';
  DynamicErrors := 0;
  for I := 0 to V.FiredRules.Count - 1 do
  begin
    S := U(V.FiredRules[I]);
    { pattern TAB context TAB location: the context }
    P := Pos(#9, LandrixXmlUtf8ToString(S));
    S := Copy(S, P + 1, MaxInt);
    P := Pos(#9, LandrixXmlUtf8ToString(S));
    Result := Result + U('fired ') + Copy(S, 1, P - 1) + #10;
  end;
  for I := 0 to V.ResultCount - 1 do
  begin
    R := V.Results[I];
    if R.Kind = xsrDynamicError then
      Inc(DynamicErrors)
    else
      Result := Result + U(KindText[R.Kind] + ' ') + R.IdUtf8 + ' ' + R.FlagUtf8 + ' ' + R.LocationUtf8 + ' | ' + R.MessageUtf8 + #10;
  end;
end;

procedure RunSet(const Name, Syntax: string);
var
  Expected: TLandrixXmlUtf8Array;
  Rules: TLandrixXmlSchematronRules;
  V: TLandrixXmlSchematronValidator;
  I, Documents, Mismatches, Dynamic: Integer;
  Doc: string;
  Want, Got: TLandrixXmlUtf8;
  SaxonError: Boolean;
  SaxonCode: string;
  Report: string;

  { a dynamic error of the last validation with the code Saxon stopped
    with (Saxon stops at the first one; here every one is recorded) }
  function HasSaxonCode: Boolean;
  var
    K: Integer;
  begin
    Result := False;
    for K := 0 to V.ResultCount - 1 do
      if (V.Results[K].Kind = xsrDynamicError) and (V.Results[K].ErrorCode = SaxonCode) then
      begin
        Result := True;
        Exit;
      end;
  end;

  procedure Compare;
  begin
    if Doc = '' then
      Exit;
    Inc(Documents);
    V.ValidateFile(DataPath(Syntax + PathDelim + Doc));
    Got := ActualLines(V, Dynamic);
    if SaxonError then
    begin
      if not V.Incomplete or (Dynamic = 0) then
      begin
        Inc(Mismatches);
        Report := Report + #10 + '  ' + Doc + ': Saxon stops with a dynamic error, here none';
      end
      else if not HasSaxonCode then
      begin
        Inc(Mismatches);
        Report := Report + #10 + '  ' + Doc + ': Saxon stops with ' + SaxonCode + ', here no such error';
      end;
    end
    else if (Got <> Want) or (Dynamic > 0) then
    begin
      Inc(Mismatches);
      if Mismatches <= 5 then
        Report := Report + #10 + '  ' + Doc + ' (' + IntToStr(Dynamic) + ' dynamic errors)' + #10 + '  saxon:' + #10 +
          LandrixXmlUtf8ToString(Want) + '  got:' + #10 + LandrixXmlUtf8ToString(Got);
    end;
    Doc := '';
  end;

begin
  Expected := Lines(DataPath('expected-' + Name + '.txt'));
  Rules := TLandrixXmlSchematronRules.Create;
  V := nil;
  Documents := 0;
  Mismatches := 0;
  Report := '';
  Doc := '';
  Want := '';
  SaxonError := False;
  try
    Rules.LoadFromFile(DataPath('rules' + PathDelim + Name + '.xml'));
    V := TLandrixXmlSchematronValidator.Create(Rules);
    V.RecordFiredRules := True;
    for I := 0 to Integer(Length(Expected)) - 1 do
      if Copy(Expected[I], 1, 3) = '## ' then
      begin
        Compare;
        Doc := LandrixXmlUtf8ToString(Copy(Expected[I], 4, MaxInt));
        Want := '';
        SaxonError := False;
      end
      else if Copy(Expected[I], 1, 12) = 'saxon-error ' then
      begin
        SaxonError := True;
        SaxonCode := LandrixXmlUtf8ToString(Copy(Expected[I], 13, MaxInt));
      end
      else
        Want := Want + Expected[I] + #10;
    Compare;
    Check(Documents >= 20, Name + ': documents present');
    Check(Mismatches = 0, Name + ': ' + IntToStr(Mismatches) + ' of ' + IntToStr(Documents) +
      ' documents differ from SchXslt:' + Report);
  finally
    V.Free;
    Rules.Free;
  end;
end;

procedure TestEn16931Ubl;
begin
  RunSet('en16931-ubl', 'ubl');
end;

procedure TestEn16931Cii;
begin
  RunSet('en16931-cii', 'cii');
end;

procedure TestXRechnungUbl;
begin
  RunSet('xrechnung-ubl', 'ubl');
end;

procedure TestXRechnungCii;
begin
  RunSet('xrechnung-cii', 'cii');
end;

{ DOM mode: the same results, with the DOM nodes. }
procedure TestDocument;
var
  Rules: TLandrixXmlSchematronRules;
  V: TLandrixXmlSchematronValidator;
  Doc: TLandrixXmlDocument;
  FromFile, FromDom: TLandrixXmlUtf8;
  I, D1, D2: Integer;
begin
  Rules := TLandrixXmlSchematronRules.Create;
  Doc := TLandrixXmlDocument.Create;
  V := nil;
  try
    Rules.LoadFromFile(DataPath('rules' + PathDelim + 'xrechnung-ubl.xml'));
    V := TLandrixXmlSchematronValidator.Create(Rules);
    Check(not V.ValidateFile(DataPath('ubl' + PathDelim + 'guide-example1.xml')), 'not a valid XRechnung');
    FromFile := ActualLines(V, D1);
    Check(V.ResultCount > 0, 'failed asserts');
    Doc.LoadFromFile(DataPath('ubl' + PathDelim + 'guide-example1.xml'));
    V.ValidateDocument(Doc);
    FromDom := ActualLines(V, D2);
    CheckEqualsUtf8(FromFile, FromDom, 'same results from the DOM');
    for I := 0 to V.ResultCount - 1 do
      Check(V.Results[I].Node <> nil, 'a DOM node for result ' + IntToStr(I));
    Check(V.Results[0].Line > 0, 'a line');
  finally
    V.Free;
    Doc.Free;
    Rules.Free;
  end;
end;

const
  Head = '<rules xmlns="urn:landrix:schematron-rules" format="1" source="t.sch" sha256="0" title="t">' +
    '<ns prefix="p" uri="urn:p"/>';

{ the position of Sub in S from From on, 0 if not there }
function PosFrom(const Sub, S: TLandrixXmlUtf8; From: Integer): Integer;
var
  I: Integer;
begin
  for I := From to Length(S) - Length(Sub) + 1 do
    if Copy(S, I, Length(Sub)) = Sub then
    begin
      Result := I;
      Exit;
    end;
  Result := 0;
end;

function SmallRules(const Body: string): TLandrixXmlSchematronRules;
begin
  Result := TLandrixXmlSchematronRules.Create;
  try
    Result.LoadFromUtf8(U(Head + Body + '</rules>'));
  except
    Result.Free;
    raise;
  end;
end;

{ The text and JSON functions in a rule: no text resources (FOUT1170,
  not available), JSON parsed from a string, its XML representation. }
procedure TestTextFunctions;
var
  Rules: TLandrixXmlSchematronRules;
  V: TLandrixXmlSchematronValidator;
  Tree: TLandrixXmlXPathTree;
  S: string;
  I: Integer;
begin
  Rules := SmallRules('<pattern id="A"><rule context="/p:r" id="" line="1">' +
    '<assert id="A1" flag="fatal" role="" test="unparsed-text-available(''x.txt'')" line="2"><text>a</text></assert>' +
    '<report id="A2" flag="fatal" role="" test="parse-json(''{&quot;a&quot;:[1,2]}'')?a?2 = 2" line="3">' +
    '<text>j</text></report>' +
    '<assert id="A3" flag="fatal" role="" test="unparsed-text(''x.txt'')" line="4"><text>u</text></assert>' +
    '<report id="A4" flag="fatal" role="" test="xml-to-json(json-to-xml(''{&quot;a&quot;:[1]}'')//*[@key = ' +
    '''a'']) = ''[1]''" line="5"><text>x</text></report>' +
    '</rule></pattern>');
  V := TLandrixXmlSchematronValidator.Create(Rules);
  Tree := TLandrixXmlXPathTree.Create;
  try
    Tree.LoadFromUtf8(U('<p:r xmlns:p="urn:p"/>'));
    Check(not V.ValidateTree(Tree), 'not valid');
    S := '';
    for I := 0 to V.ResultCount - 1 do
      S := S + LandrixXmlUtf8ToString(V.Results[I].IdUtf8) + ' ' + V.Results[I].ErrorCode + ' / ';
    CheckEqualsStr('A1  / A2  / A3 FOUT1170 / A4  / ', S, 'results');
  finally
    Tree.Free;
    V.Free;
    Rules.Free;
  end;
end;

{ The texts of the results are bounded too: a location names every
  ancestor with its namespace URI, so a document with a long URI and deep
  nesting makes each one large. More than 64 KB per allowed result
  together truncates as too many results do. }
procedure TestResultBytes;
var
  Rules, QuietRules: TLandrixXmlSchematronRules;
  V, Quiet: TLandrixXmlSchematronValidator;
  Tree: TLandrixXmlXPathTree;
  Xml, Uri: string;
  I: Integer;
begin
  Rules := SmallRules('<pattern id="A"><rule context="*[not(*)]" id="" line="1">' +
    '<assert id="A1" flag="warning" role="" test="false()" line="2"><text>w</text></assert></rule></pattern>');
  QuietRules := SmallRules('<pattern id="A"><rule context="*[not(*)]" id="" line="1">' +
    '<assert id="A1" flag="warning" role="" test="true()" line="2"><text>w</text></assert></rule></pattern>');
  Quiet := TLandrixXmlSchematronValidator.Create(QuietRules);
  V := TLandrixXmlSchematronValidator.Create(Rules);
  Tree := TLandrixXmlXPathTree.Create;
  try
    Uri := 'urn:' + StringOfChar('a', 4000);
    Xml := '';
    for I := 1 to 20 do
      Xml := Xml + '<q:e xmlns:q="' + Uri + '">';
    for I := 1 to 12 do
      Xml := Xml + '<q:a/>';
    for I := 1 to 20 do
      Xml := Xml + '</q:e>';
    Tree.LoadFromUtf8(U('<r xmlns:q="urn:q" a="1" q:b="2">t<!--c--><?p d?><q:e/>t<q:e/></r>'));
    for I := 0 to Tree.Count - 1 do
      CheckEquals(Integer(Length(Tree.LocationPathUtf8(I))), Integer(Tree.LocationPathLength(I)),
        'the length of the location of node ' + IntToStr(I));
    Tree.LoadFromUtf8(U(Xml));
    { each location is about 84 KB: 21 steps with the URI }
    V.MaxResults := 10;
    Check(not V.ValidateTree(Tree), 'truncated: not valid');
    Check(V.Truncated, 'Truncated by the size of the texts');
    Check((V.ResultCount >= 6) and (V.ResultCount < 10), 'fewer results than MaxResults');
    { the fired rules have a bound of their own: rules that fire without
      a result }
    Quiet.RecordFiredRules := True;
    Quiet.MaxResults := 10;
    Check(not Quiet.ValidateTree(Tree), 'fired rules only: truncated, not valid');
    Check(Quiet.Truncated, 'Truncated by the size of the fired rules');
    CheckEquals(0, Quiet.ResultCount, 'no result');
    Check((Quiet.FiredRules.Count > 0) and (Quiet.FiredRules.Count < 12), 'not every fired rule');
    Quiet.MaxResults := 0;
    Check(Quiet.ValidateTree(Tree), 'fired rules only, no limit: valid');
    CheckEquals(12, Quiet.FiredRules.Count, 'every fired rule');
    V.RecordFiredRules := True;
    V.MaxResults := 1000;
    Check(V.ValidateTree(Tree), 'the default holds the fired rules too');
    CheckEquals(12, V.FiredRules.Count, 'every fired rule with the default');
    V.RecordFiredRules := False;
    V.MaxResults := 0;
    Check(V.ValidateTree(Tree), 'no limit: warnings only, valid');
    CheckEquals(12, V.ResultCount, 'every result');
    Check(not V.Truncated, 'Truncated reset');
    V.MaxResults := 1000;
    Check(V.ValidateTree(Tree), 'the default holds these twelve');
    CheckEquals(12, V.ResultCount, 'every result with the default');
  finally
    Tree.Free;
    Quiet.Free;
    QuietRules.Free;
    V.Free;
    Rules.Free;
  end;
end;

{ MaxResults: at most this many results, then the validation stops,
  Truncated is set and the document counts as invalid; 0 = no limit. }
procedure TestMaxResults;
var
  Rules: TLandrixXmlSchematronRules;
  V: TLandrixXmlSchematronValidator;
  Tree: TLandrixXmlXPathTree;
  Xml: string;
  Svrl: TStringStream;
  I: Integer;
begin
  Rules := SmallRules('<pattern id="A"><rule context="p:a" id="" line="1">' +
    '<assert id="A1" flag="warning" role="" test="false()" line="2"><text>w</text></assert></rule></pattern>');
  V := TLandrixXmlSchematronValidator.Create(Rules);
  Tree := TLandrixXmlXPathTree.Create;
  Svrl := TStringStream.Create('');
  try
    Xml := '<p:r xmlns:p="urn:p">';
    for I := 1 to 1500 do
      Xml := Xml + '<p:a/>';
    Tree.LoadFromUtf8(U(Xml + '</p:r>'));
    CheckEquals(1000, V.MaxResults, 'default');
    Check(not V.ValidateTree(Tree), 'truncated: not valid, even with warnings only');
    CheckEquals(1000, V.ResultCount, 'at most MaxResults');
    Check(V.Truncated, 'Truncated');
    V.SaveSvrlToStream(Svrl);
    Check(Pos('truncated', Svrl.DataString) > 0, 'SVRL says so');
    V.MaxResults := 0;
    Check(V.ValidateTree(Tree), 'no limit: warnings only, valid');
    CheckEquals(1500, V.ResultCount, 'every result');
    Check(not V.Truncated, 'Truncated reset');
    V.MaxResults := 1500;
    Check(V.ValidateTree(Tree), 'exactly at the limit: complete');
    Check(not V.Truncated, 'exactly at the limit: not truncated');
  finally
    Svrl.Free;
    Tree.Free;
    V.Free;
    Rules.Free;
  end;
end;

{ First rule per pattern, unions with "|" in predicates, rooted contexts,
  flags, lets, functions, reports, abort on a dynamic error. }
procedure TestSmallRules;
var
  Rules: TLandrixXmlSchematronRules;
  V: TLandrixXmlSchematronValidator;
  Tree: TLandrixXmlXPathTree;
  S: string;
  I: Integer;
begin
  Rules := SmallRules(
    '<let name="g" value="count(//p:a)" line="1"/>' +
    '<function name="p:twice" as="xs:integer" line="2"><param name="x" as="xs:integer"/>' +
    '<variable name="y" as="" value="$x * 2"/><result value="$y"/></function>' +
    '<pattern id="A">' +
    '<rule context="p:a[(@k | @j) = ''x|y'']" id="" line="3">' +
    '<assert id="A1" flag="fatal" role="" test="false()" line="4"><text>first </text><name path=""/></assert></rule>' +
    '<rule context="p:a | /p:r" id="" line="5"><let name="n" value="local-name()"/>' +
    '<assert id="A2" flag="warning" role="" test="$n = ''none''" line="6"><text>name </text>' +
    '<value-of select="$n"/><text> of </text><value-of select="$g"/></assert>' +
    '<report id="A3" flag="information" role="" test="p:twice(1) = 2" line="7"><text>report</text></report></rule>' +
    '</pattern>' +
    '<pattern id="B"><rule context="p:a[2]" id="" line="8">' +
    '<assert id="B1" flag="fatal" role="" test="xs:integer(@k) = 2" line="9"><text>cast</text></assert>' +
    '<assert id="B2" flag="fatal" role="" test="false()" line="10"><text>after</text></assert></rule></pattern>');
  V := TLandrixXmlSchematronValidator.Create(Rules);
  Tree := TLandrixXmlXPathTree.Create;
  try
    Tree.LoadFromUtf8(U('<p:r xmlns:p="urn:p"><p:a k="x|y"/><p:a k="z"/><p:a k="3"/></p:r>'));
    Check(not V.ValidateTree(Tree), 'not valid');
    S := '';
    for I := 0 to V.ResultCount - 1 do
      S := S + LandrixXmlUtf8ToString(V.Results[I].IdUtf8 + ' ' + V.Results[I].FlagUtf8 + ' ' + V.Results[I].LocationUtf8 + ' ' +
        V.Results[I].MessageUtf8) + ' / ';
    CheckEqualsStr(
      'A2 warning /Q{urn:p}r[1] name r of 3 / A3 information /Q{urn:p}r[1] report / ' +
      'A1 fatal /Q{urn:p}r[1]/Q{urn:p}a[1] first p:a / ' +
      'A2 warning /Q{urn:p}r[1]/Q{urn:p}a[2] name a of 3 / A3 information /Q{urn:p}r[1]/Q{urn:p}a[2] report / ' +
      'A2 warning /Q{urn:p}r[1]/Q{urn:p}a[3] name a of 3 / A3 information /Q{urn:p}r[1]/Q{urn:p}a[3] report / ' +
      'B1 fatal /Q{urn:p}r[1]/Q{urn:p}a[2] FORG0001: cannot convert ''z'' to xs:integer / ' +
      'B2 fatal /Q{urn:p}r[1]/Q{urn:p}a[2] after / ', S, 'results in order');
    CheckEquals(Ord(xsrDynamicError), Ord(V.Results[7].Kind), 'the cast is a dynamic error');
    CheckEqualsStr('FORG0001', V.Results[7].ErrorCode, 'its code');
    Check(V.Incomplete, 'incomplete');
    { as Saxon: stop at the first dynamic error }
    V.AbortOnDynamicError := True;
    V.ValidateTree(Tree);
    CheckEquals(8, V.ResultCount, 'stopped after the dynamic error');
    { warnings and information do not make a document invalid }
    Tree.LoadFromUtf8(U('<p:r xmlns:p="urn:p"/>'));
    V.AbortOnDynamicError := False;
    Check(V.ValidateTree(Tree), 'only a warning and a report: valid');
    CheckEquals(2, V.ResultCount, 'warning and report');
    { a tree without document node is no document to validate }
    Tree.BeginBuild(False);
    Tree.BuildStartElement(U('urn:p'), U('p'), U('a'));
    Tree.BuildEndElement;
    Tree.EndBuild;
    try
      V.ValidateTree(Tree);
      FailNotRaised('a tree without document node');
    except
      on E: ELandrixXmlError do
        CheckEquals(Ord(xecInvalidArgument), Ord(E.Code), 'no document node');
    end;
  finally
    Tree.Free;
    V.Free;
    Rules.Free;
  end;
end;

{ The implicit time zone and the clock reach the rules' evaluation. }
procedure TestDateContext;
var
  Rules: TLandrixXmlSchematronRules;
  V: TLandrixXmlSchematronValidator;
  Tree: TLandrixXmlXPathTree;
  D: TLandrixXmlXsdDateTime;
begin
  Rules := SmallRules(
    '<let name="z" value="implicit-timezone()" line="1"/>' +
    '<pattern id="A"><rule context="/p:r" id="" line="2">' +
    '<report id="R" flag="information" role="" test="true()" line="3"><value-of select="$z"/><text> </text>' +
    '<value-of select="current-date()"/></report></rule></pattern>');
  V := TLandrixXmlSchematronValidator.Create(Rules);
  Tree := TLandrixXmlXPathTree.Create;
  try
    Tree.LoadFromUtf8(U('<p:r xmlns:p="urn:p"/>'));
    D.Year := 2024;
    D.Month := 6;
    D.Day := 30;
    D.Hour := 23;
    D.Minute := 0;
    D.Second := LandrixXmlDecimalZero;
    D.HasTimeZone := True;
    D.TimeZone := 0;
    V.CurrentDateTime := D;
    V.ValidateTree(Tree);
    CheckEqualsStr('PT0S 2024-06-30Z', LandrixXmlUtf8ToString(V.Results[0].MessageUtf8), 'defaults and the set clock');
    V.ImplicitTimeZone := 120;
    V.ValidateTree(Tree);
    CheckEqualsStr('PT2H 2024-07-01+02:00', LandrixXmlUtf8ToString(V.Results[0].MessageUtf8), 'in +02:00');
    V.ClearCurrentDateTime;
    V.ValidateTree(Tree);
    Check(Copy(LandrixXmlUtf8ToString(V.Results[0].MessageUtf8), 1, 5) = 'PT2H ', 'the system clock');
  finally
    Tree.Free;
    V.Free;
    Rules.Free;
  end;
end;

{ SVRL as SchXslt writes it: every pattern, fired and suppressed rules,
  the results in between, a dynamic error as a comment. }
procedure TestSvrl;
var
  Rules: TLandrixXmlSchematronRules;
  V: TLandrixXmlSchematronValidator;
  Tree: TLandrixXmlXPathTree;
  Stream: TMemoryStream;
  S: TLandrixXmlUtf8;
  I, At: Integer;
const
  Expected: array[0..13] of string = (
    '<svrl:schematron-output xmlns:svrl="http://purl.oclc.org/dsdl/svrl" title="t">',
    '<svrl:ns-prefix-in-attribute-values prefix="p" uri="urn:p"/>',
    '<svrl:active-pattern name="E" id="E" documents="urn:test"/>',
    '<svrl:active-pattern name="A" id="A" documents="urn:test"/>',
    '<svrl:fired-rule context="p:a[@k]"/>',
    '<svrl:failed-assert location="/Q{urn:p}r[1]/Q{urn:p}a[1]" flag="fatal" id="A1" role="r" test="@k = ''1''">',
    '<svrl:text>k is x</svrl:text>',
    '<!--WARNING: Rule R2 for context "p:a" shadowed by preceding rule-->',
    '<svrl:suppressed-rule context="p:a" id="R2" role="audit" flag="warning"/>',
    '<svrl:successful-report location="/Q{urn:p}r[1]/Q{urn:p}a[2]" id="A2" test="true()">',
    '<svrl:active-pattern name="B" id="B" documents="urn:test"/>',
    '<!-- dynamic error FORG0001 /Q{urn:p}r[1]/Q{urn:p}a[1]: FORG0001: cannot convert ''x'' to xs:integer -->',
    '<svrl:failed-assert location="/Q{urn:p}r[1]/Q{urn:p}a[2]" flag="fatal" id="B1" test="xs:integer(@k) &gt; 0">',
    '</svrl:schematron-output>');
begin
  Rules := SmallRules(
    '<pattern id="E"/>' +
    '<pattern id="A">' +
    '<rule context="p:a[@k]" id="" line="1">' +
    '<assert id="A1" flag="fatal" role="r" test="@k = ''1''" line="2"><text>k is </text><value-of select="@k"/></assert>' +
    '</rule>' +
    '<rule context="p:a" id="R2" role="audit" flag="warning" line="3">' +
    '<report id="A2" flag="" role="" test="true()" line="4"><text>any a</text></report></rule>' +
    '</pattern>' +
    '<pattern id="B"><rule context="p:a" id="" line="5">' +
    '<assert id="B1" flag="fatal" role="" test="xs:integer(@k) &gt; 0" line="6"><text>number</text></assert>' +
    '</rule></pattern>');
  V := TLandrixXmlSchematronValidator.Create(Rules);
  Tree := TLandrixXmlXPathTree.Create;
  Stream := TMemoryStream.Create;
  try
    Tree.LoadFromUtf8(U('<p:r xmlns:p="urn:p"><p:a k="x"/><p:a/></p:r>'));
    V.DocumentUri := U('urn:test');
    V.ValidateTree(Tree);
    V.SaveSvrlToStream(Stream);
    S := '';
    SetLength(S, Integer(Stream.Size));
    if Length(S) > 0 then
      Move(Stream.Memory^, S[1], Length(S));
    { the parts in this order }
    At := 1;
    for I := 0 to High(Expected) do
    begin
      At := PosFrom(U(Expected[I]), S, At);
      Check(At > 0, 'SVRL part ' + IntToStr(I) + ': ' + Expected[I] + ' in ' + LandrixXmlUtf8ToString(S));
      if At = 0 then
        Break;
    end;
    CheckEquals(0, PosFrom(U('any a</svrl:text>' + #10 + '   </svrl:successful-report>' + #10 +
      '   <svrl:fired'), S, 1), 'no second fired rule in A for a[2]');
  finally
    Stream.Free;
    Tree.Free;
    V.Free;
    Rules.Free;
  end;
end;

{ DocumentUri after a file is that of the file, for the next document
  without one empty again; one that was set stays. The texts of a result
  in every form. }
procedure TestDocumentUri;
var
  Rules: TLandrixXmlSchematronRules;
  V: TLandrixXmlSchematronValidator;
  Doc: TLandrixXmlDocument;
begin
  Rules := SmallRules('<pattern id="A"><rule context="a" id="" line="1"><assert id="A1" flag="fatal" role="" ' +
    'test="@k" line="2"><text>no k</text></assert></rule></pattern>');
  V := TLandrixXmlSchematronValidator.Create(Rules);
  Doc := TLandrixXmlDocument.Create;
  try
    Doc.LoadFromUtf8(U('<a/>'));
    V.ValidateFile(DataPath('compiler' + PathDelim + 'doc.xml'));
    Check(PosFrom(U('doc.xml'), V.DocumentUri, 1) > 0, 'the URI of the file');
    Check(not V.ValidateDocument(Doc), 'a document');
    CheckEqualsUtf8(U(''), V.DocumentUri, 'no longer that of the file');
    CheckEqualsStr('A1 fatal no k /Q{}a[1]', V.Results[0].Id + ' ' + V.Results[0].Flag + ' ' + V.Results[0].Message + ' ' +
      V.Results[0].Location, 'native strings');
    Check(V.Results[0].MessageW = LandrixXmlUtf8ToWide(V.Results[0].MessageUtf8), 'UTF-16');
    Check((V.Results[0].IdW = LandrixXmlUtf8ToWide(V.Results[0].IdUtf8)) and
      (V.Results[0].FlagW = LandrixXmlUtf8ToWide(V.Results[0].FlagUtf8)) and
      (V.Results[0].RoleW = LandrixXmlUtf8ToWide(V.Results[0].RoleUtf8)) and
      (V.Results[0].TestW = LandrixXmlUtf8ToWide(V.Results[0].TestUtf8)) and (V.Results[0].TestW <> '') and
      (V.Results[0].PatternW = LandrixXmlUtf8ToWide(V.Results[0].PatternUtf8)) and
      (V.Results[0].RuleContextW = LandrixXmlUtf8ToWide(V.Results[0].RuleContextUtf8)) and
      (V.Results[0].RuleContextW <> ''), 'the other texts in UTF-16');
    V.DocumentUri := U('urn:own');
    V.ValidateDocument(Doc);
    CheckEqualsUtf8(U('urn:own'), V.DocumentUri, 'one that was set stays');
  finally
    Doc.Free;
    V.Free;
    Rules.Free;
  end;
end;

{ SaveSvrlToWriter into a report of one's own, RawMessage and
  SvrlPreserveWhitespace. }
procedure TestSvrlToWriter;
const
  SvrlNs = 'http://purl.oclc.org/dsdl/svrl';
var
  Rules: TLandrixXmlSchematronRules;
  V: TLandrixXmlSchematronValidator;
  Tree: TLandrixXmlXPathTree;
  Stream: TMemoryStream;
  W: TLandrixXmlWriter;
  Raw: TLandrixXmlUtf8;

  function Text: TLandrixXmlUtf8;
  begin
    Result := '';
    SetLength(Result, Integer(Stream.Size));
    if Length(Result) > 0 then
      Move(Stream.Memory^, Result[1], Length(Result));
    Stream.Clear;
  end;

begin
  Rules := SmallRules(
    '<pattern id="A"><rule context="p:a" id="" line="1">' +
    '<assert id="A1" flag="fatal" role="" test="@k = ''1''" line="2"><text>' + #10 + '    k  is </text>' +
    '<value-of select="@k"/><text>' + #10 + '  </text></assert>' +
    '<assert id="A2" flag="" role="" test="false()" line="3"><text>plain</text></assert>' +
    '</rule></pattern>');
  V := TLandrixXmlSchematronValidator.Create(Rules);
  Tree := TLandrixXmlXPathTree.Create;
  Stream := TMemoryStream.Create;
  W := nil;
  try
    Tree.LoadFromUtf8(U('<p:r xmlns:p="urn:p"><p:a k="x"/></p:r>'));
    V.ValidateTree(Tree);
    CheckEquals(2, V.ResultCount, 'two failed asserts');
    Raw := U(#10 + '    k  is x' + #10 + '  ');
    CheckEqualsUtf8(U('k is x'), V.Results[0].MessageUtf8, 'Message normalized');
    CheckEqualsUtf8(Raw, V.Results[0].RawMessageUtf8, 'RawMessage as the rule file has it');
    CheckEqualsUtf8(U('plain'), V.Results[1].RawMessageUtf8, 'nothing to normalize');
    Check(not V.SvrlPreserveWhitespace, 'normalized by default');
    V.SaveSvrlToStream(Stream);
    Check(PosFrom(U('<svrl:text>k is x</svrl:text>'), Text, 1) > 0, 'svrl:text normalized');
    V.SvrlPreserveWhitespace := True;
    V.SaveSvrlToStream(Stream);
    Check(PosFrom(U('<svrl:text>') + Raw + U('</svrl:text>'), Text, 1) > 0, 'svrl:text with its white space');
    { into an open writer that has svrl in scope already, not indented }
    W := TLandrixXmlWriter.Create;
    W.WriteDeclaration := False;
    W.StartElementNs(U('urn:in'), U('in'), U('results'));
    W.DeclareNamespace(U('svrl'), U(SvrlNs));
    V.SaveSvrlToWriter(W);
    W.EndElement;
    W.EndDocument;
    CheckEqualsUtf8(U('<in:results xmlns:in="urn:in" xmlns:svrl="' + SvrlNs + '">' +
      '<svrl:schematron-output xmlns:svrl="' + SvrlNs + '" title="t">' +
      '<svrl:ns-prefix-in-attribute-values prefix="p" uri="urn:p"/>' +
      '<svrl:active-pattern name="A" id="A"/><svrl:fired-rule context="p:a"/>' +
      '<svrl:failed-assert location="/Q{urn:p}r[1]/Q{urn:p}a[1]" flag="fatal" id="A1" test="@k = ''1''">' +
      '<svrl:text>') + Raw + U('</svrl:text></svrl:failed-assert>' +
      '<svrl:failed-assert location="/Q{urn:p}r[1]/Q{urn:p}a[1]" id="A2" test="false()">' +
      '<svrl:text>plain</svrl:text></svrl:failed-assert></svrl:schematron-output></in:results>'), W.AsUtf8,
      'the element in the writer');
    W.Free;
    { the prefix svrl bound to another namespace outside }
    W := TLandrixXmlWriter.Create;
    W.WriteDeclaration := False;
    W.StartElementNs(U('urn:other'), U('svrl'), U('results'));
    V.SaveSvrlToWriter(W);
    W.EndElement;
    W.EndDocument;
    Check(PosFrom(U('<svrl:results xmlns:svrl="urn:other"><svrl:schematron-output xmlns:svrl="' + SvrlNs + '"'),
      W.AsUtf8, 1) = 1, 'declared again on the element');
  finally
    W.Free;
    Stream.Free;
    Tree.Free;
    V.Free;
    Rules.Free;
  end;
end;

{ An error in a predicate of a rule context: the node does not match that
  rule (as in XSLT) and goes on to the next rule of the pattern. }
procedure TestContextErrors;
var
  Rules: TLandrixXmlSchematronRules;
  V: TLandrixXmlSchematronValidator;
  Tree: TLandrixXmlXPathTree;
  S: string;
  I: Integer;
begin
  Rules := SmallRules(
    '<pattern id="C">' +
    '<rule context="p:a[xs:integer(@k) > 0]" id="" line="1">' +
    '<assert id="C1" flag="fatal" role="" test="false()" line="2"><text>number</text></assert></rule>' +
    '<rule context="p:a" id="" line="3">' +
    '<assert id="C2" flag="fatal" role="" test="false()" line="4"><text>other</text></assert></rule>' +
    '</pattern>');
  V := TLandrixXmlSchematronValidator.Create(Rules);
  Tree := TLandrixXmlXPathTree.Create;
  try
    Tree.LoadFromUtf8(U('<p:r xmlns:p="urn:p"><p:a k="x"/><p:a k="3"/><p:a/></p:r>'));
    V.ValidateTree(Tree);
    S := '';
    for I := 0 to V.ResultCount - 1 do
      S := S + LandrixXmlUtf8ToString(V.Results[I].IdUtf8 + ' ' + V.Results[I].LocationUtf8) + ' / ';
    CheckEqualsStr('C2 /Q{urn:p}r[1]/Q{urn:p}a[1] / C1 /Q{urn:p}r[1]/Q{urn:p}a[2] / ' +
      'C2 /Q{urn:p}r[1]/Q{urn:p}a[3] / ', S, 'the cast fails on the first a');
    Check(not V.Incomplete, 'no dynamic error');
  finally
    Tree.Free;
    V.Free;
    Rules.Free;
  end;
end;

{ Variable names with prefixes and differing only in case, current() in a
  global and in a rule variable read from somewhere else, a document-node()
  context. }
procedure TestVariablesAndContexts;
var
  Rules: TLandrixXmlSchematronRules;
  V: TLandrixXmlSchematronValidator;
  Tree: TLandrixXmlXPathTree;
  S: string;
  I: Integer;
begin
  Rules := SmallRules(
    '<let name="g" value="1" line="1"/><let name="G" value="5" line="2"/>' +
    '<let name="p:g" value="2" line="3"/><let name="d" value="count(current()/p:r)" line="4"/>' +
    '<pattern id="A"><rule context="document-node()" id="" line="5">' +
    '<assert id="D" flag="fatal" role="" test="false()" line="6"><text>doc</text></assert></rule></pattern>' +
    '<pattern id="B"><rule context="p:a" id="" line="7">' +
    '<let name="p:n" value="string(@k)"/><let name="m" value="current()/@k"/>' +
    '<assert id="V" flag="fatal" role="" test="$g = 1 and $G = 5 and $p:g = 2 and $p:n = ''x'' and ' +
    'count(//p:a[@k = $m]) = 1 and $d = 1" line="8"><text>vars</text></assert></rule></pattern>');
  V := TLandrixXmlSchematronValidator.Create(Rules);
  Tree := TLandrixXmlXPathTree.Create;
  try
    Tree.LoadFromUtf8(U('<p:r xmlns:p="urn:p"><p:a k="x"/><p:a k="y"/></p:r>'));
    V.ValidateTree(Tree);
    S := '';
    for I := 0 to V.ResultCount - 1 do
      S := S + LandrixXmlUtf8ToString(V.Results[I].IdUtf8 + ' ' + V.Results[I].LocationUtf8 + ' ' +
        V.Results[I].MessageUtf8) + ' / ';
    CheckEqualsStr('D / doc / V /Q{urn:p}r[1]/Q{urn:p}a[2] vars / ', S, 'results');
  finally
    Tree.Free;
    V.Free;
    Rules.Free;
  end;
  { document-node() with predicates and spaces; prefixes bound to one URI
    name one variable; a non-ASCII function prefix; "current(" in a string }
  Rules := TLandrixXmlSchematronRules.Create;
  Rules.LoadFromUtf8(U(Head + '<ns prefix="q" uri="urn:p"/>') + Raw('<ns prefix="'#$C3#$A4'" uri="urn:u"/>' +
    '<function name="'#$C3#$A4':f" as="" line="1"><result value="7"/></function>') + U(
    '<pattern id="A"><rule context="document-node ( ) [p:r]" id="" line="2">' +
    '<assert id="D" flag="fatal" role="" test="false()" line="3"><text>doc</text></assert></rule></pattern>' +
    '<pattern id="B"><rule context="p:a" id="" line="4"><let name="p:n" value="string(@k)"/>' +
    '<assert id="N" flag="fatal" role="" test="$q:n = ''x''" line="5"><text>n</text></assert></rule></pattern>' +
    '<pattern id="C"><rule context="p:a[@k != ''current(''][1]" id="" line="6"><let name="q:n" value="1"/>' +
    '<assert id="F" flag="fatal" role="" test="$p:n = 2" line="7"><text>f</text></assert></rule></pattern>' +
    '</rules>'));
  V := TLandrixXmlSchematronValidator.Create(Rules);
  Tree := TLandrixXmlXPathTree.Create;
  try
    Tree.LoadFromUtf8(U('<p:r xmlns:p="urn:p"><p:a k="x"/><p:a k="y"/></p:r>'));
    V.ValidateTree(Tree);
    S := '';
    for I := 0 to V.ResultCount - 1 do
      S := S + LandrixXmlUtf8ToString(V.Results[I].IdUtf8 + ' ' + V.Results[I].LocationUtf8) + ' / ';
    CheckEqualsStr('D / / N /Q{urn:p}r[1]/Q{urn:p}a[2] / F /Q{urn:p}r[1]/Q{urn:p}a[1] / ', S, 'results');
  finally
    Tree.Free;
    V.Free;
    Rules.Free;
  end;
  { without rules the validator refuses to run }
  Rules := TLandrixXmlSchematronRules.Create;
  V := TLandrixXmlSchematronValidator.Create(Rules);
  Tree := TLandrixXmlXPathTree.Create;
  try
    Tree.LoadFromUtf8(U('<r/>'));
    try
      V.ValidateTree(Tree);
      FailNotRaised('no rules');
    except
      on E: ELandrixXmlError do
        CheckEquals(Ord(xecInvalidOperation), Ord(E.Code), 'no rules: ' + E.Message);
    end;
  finally
    Tree.Free;
    V.Free;
    Rules.Free;
  end;
end;

procedure CheckLoadError(const Body: string; Code: TLandrixXmlErrorCode; const What: string);
var
  Rules: TLandrixXmlSchematronRules;
begin
  Rules := nil;
  try
    try
      Rules := SmallRules(Body);
      FailNotRaised(What);
    except
      on E: ELandrixXmlError do
        CheckEquals(Ord(Code), Ord(E.Code), What + ': ' + E.Message);
    end;
  finally
    Rules.Free;
  end;
end;

{ Edges from the review: value-of merges adjacent text nodes (Saxon:
  "foobar"), the keyword union in a rule context is rejected. }
procedure TestReviewEdges;
var
  Rules: TLandrixXmlSchematronRules;
  V: TLandrixXmlSchematronValidator;
  Tree: TLandrixXmlXPathTree;
begin
  Rules := SmallRules(
    '<pattern id="M"><rule context="p:r" id="" line="1">' +
    '<report id="M1" flag="" role="" test="true()" line="2"><value-of select="*/text()"/>' +
    '<text>|</text><value-of select="*/@k"/></report></rule></pattern>');
  V := TLandrixXmlSchematronValidator.Create(Rules);
  Tree := TLandrixXmlXPathTree.Create;
  try
    Tree.LoadFromUtf8(U('<p:r xmlns:p="urn:p"><p:a k="1">foo</p:a><p:b k="2">bar</p:b></p:r>'));
    V.ValidateTree(Tree);
    CheckEquals(1, V.ResultCount, 'one report');
    if V.ResultCount = 1 then
      CheckEqualsUtf8(U('foobar|1 2'), V.Results[0].RawMessageUtf8, 'adjacent text nodes merged');
  finally
    Tree.Free;
    V.Free;
    Rules.Free;
  end;
  CheckLoadError('<pattern id="A"><rule context="p:a union p:b" id="" line="1"/></pattern>', xecUnsupported,
    'union in a rule context');
  CheckLoadError('<pattern id="A"><rule context="p:a[1]union p:b" id="" line="1"/></pattern>', xecUnsupported,
    'union after a predicate');
  { no pattern: the rule would never fire }
  CheckLoadError('<pattern id="A"><rule context="p:a or p:b" id="" line="1"/></pattern>', xecXPath,
    'or in a rule context');
  CheckLoadError('<pattern id="A"><rule context="p:a/.." id="" line="1"/></pattern>', xecXPath,
    'the parent axis in a rule context');
  { "." with a predicate: tested on attributes too }
  Rules := SmallRules('<pattern id="A"><rule context=".[local-name() = (''k'', ''b'')]" id="" line="1">' +
    '<report id="R" flag="" role="" test="true()" line="2"><value-of select="."/></report></rule></pattern>');
  V := TLandrixXmlSchematronValidator.Create(Rules);
  Tree := TLandrixXmlXPathTree.Create;
  try
    Tree.LoadFromUtf8(U('<p:r xmlns:p="urn:p"><p:a k="1">foo</p:a><p:b k="2">bar</p:b></p:r>'));
    V.ValidateTree(Tree);
    CheckEquals(3, V.ResultCount, 'a context "." with a predicate');
    if V.ResultCount = 3 then
      CheckEqualsUtf8(U('1bar2'), V.Results[0].RawMessageUtf8 + V.Results[1].RawMessageUtf8 + V.Results[2].RawMessageUtf8,
        'its nodes');
  finally
    Tree.Free;
    V.Free;
    Rules.Free;
  end;
  { union as the name of a step }
  Rules := SmallRules('<pattern id="A"><rule context="p:r / union / p:b" id="" line="1"/></pattern>');
  Rules.Free;
end;

{ Function items in rules: a global and a rule variable bound to inline
  functions (a closure over a rule variable), a function reference to a
  rule function, calls in assert and report tests and in a message; a
  function item as a test (no effective boolean value) and as the value
  of value-of (no atomization) are dynamic errors of that check only. }
procedure TestFunctionItems;
var
  Rules: TLandrixXmlSchematronRules;
  V: TLandrixXmlSchematronValidator;
  Tree: TLandrixXmlXPathTree;
  S: string;
  I: Integer;
begin
  Rules := SmallRules(
    '<let name="inc" value="function($x) { $x + 1 }" line="1"/>' +
    '<function name="p:twice" as="xs:integer" line="2"><param name="x" as="xs:integer"/>' +
    '<result value="$x * 2"/></function>' +
    '<pattern id="A"><rule context="p:a" id="" line="3">' +
    '<let name="k" value="xs:integer(@k)"/><let name="add" value="function($x) { $x + $k }"/>' +
    '<let name="tw" value="p:twice#1"/>' +
    '<assert id="A1" flag="fatal" role="" test="$inc($k) = 2 and $tw($add(1)) = 4" line="4">' +
    '<text>k=</text><value-of select="$k"/><text> sum=</text>' +
    '<value-of select="sum(for-each((1, 2), $add))"/></assert>' +
    '<report id="A2" flag="" role="" test="fold-left((1, 2, 3), 0, function($a, $b) { $a + $b }) = 6" line="5">' +
    '<text>fold </text><value-of select="$tw(3)"/></report>' +
    '<assert id="A3" flag="fatal" role="" test="$add" line="6"><text>ebv</text></assert>' +
    '<report id="A4" flag="" role="" test="true()" line="7"><text>v=</text><value-of select="$add"/></report>' +
    '</rule></pattern>');
  V := TLandrixXmlSchematronValidator.Create(Rules);
  Tree := TLandrixXmlXPathTree.Create;
  try
    Tree.LoadFromUtf8(U('<p:r xmlns:p="urn:p"><p:a k="1"/><p:a k="2"/></p:r>'));
    V.ValidateTree(Tree);
    S := '';
    for I := 0 to V.ResultCount - 1 do
      S := S + LandrixXmlUtf8ToString(V.Results[I].IdUtf8) + ' ' + V.Results[I].ErrorCode + ' ' +
        LandrixXmlUtf8ToString(V.Results[I].LocationUtf8 + ' ' + V.Results[I].MessageUtf8) + ' / ';
    CheckEqualsStr('A2  /Q{urn:p}r[1]/Q{urn:p}a[1] fold 6 / ' +
      'A3 FORG0006 /Q{urn:p}r[1]/Q{urn:p}a[1] FORG0006: no effective boolean value for function(*) / ' +
      'A4 FOTY0013 /Q{urn:p}r[1]/Q{urn:p}a[1] FOTY0013: a function item cannot be atomized / ' +
      'A1  /Q{urn:p}r[1]/Q{urn:p}a[2] k=2 sum=7 / A2  /Q{urn:p}r[1]/Q{urn:p}a[2] fold 6 / ' +
      'A3 FORG0006 /Q{urn:p}r[1]/Q{urn:p}a[2] FORG0006: no effective boolean value for function(*) / ' +
      'A4 FOTY0013 /Q{urn:p}r[1]/Q{urn:p}a[2] FOTY0013: a function item cannot be atomized / ', S, 'results');
    Check(V.Incomplete, 'the dynamic errors make the run incomplete');
  finally
    Tree.Free;
    V.Free;
    Rules.Free;
  end;
end;

{ The namespace axis in a test, a let and a message; namespace nodes as
  the context of a rule are not supported }
procedure TestNamespaceAxis;
var
  Rules: TLandrixXmlSchematronRules;
  V: TLandrixXmlSchematronValidator;
  Tree: TLandrixXmlXPathTree;
  S: string;
  I: Integer;
begin
  Tree := TLandrixXmlXPathTree.Create;
  Rules := nil;
  V := nil;
  try
    Tree.LoadFromUtf8(U('<p:r xmlns:p="urn:p" xmlns:q="urn:q"/>'));
    Rules := SmallRules('<pattern id="A"><rule context="p:r" id="" line="1"><let name="n" value="namespace::q"/>' +
      '<assert id="A1" flag="fatal" role="" test="namespace::*[. = ''urn:q'']" line="2"><text>a</text></assert>' +
      '<report id="A2" flag="fatal" role="" test="$n = ''urn:q''" line="3"><value-of select="$n/name()"/>' +
      '<text>: </text><value-of select="namespace::*"/></report></rule></pattern>');
    V := TLandrixXmlSchematronValidator.Create(Rules);
    V.ValidateTree(Tree);
    S := '';
    for I := 0 to V.ResultCount - 1 do
      S := S + LandrixXmlUtf8ToString(V.Results[I].IdUtf8) + ' ' + V.Results[I].ErrorCode + ' ' +
        LandrixXmlUtf8ToString(V.Results[I].MessageUtf8) + ' / ';
    CheckEqualsStr('A2  q: urn:p urn:q http://www.w3.org/XML/1998/namespace / ', S, 'results');
    FreeAndNil(V);
    FreeAndNil(Rules);
    Rules := SmallRules('<let name="n" value="/*/namespace::q" line="1"/><pattern id="A">' +
      '<rule context="$n" id="" line="2"><report id="A1" flag="fatal" role="" test="true()" line="3"/>' +
      '</rule></pattern>');
    V := TLandrixXmlSchematronValidator.Create(Rules);
    S := 'none';
    try
      V.ValidateTree(Tree);
    except
      on E: ELandrixXmlError do
        if E.Code = xecUnsupported then
          S := 'unsupported'
        else
          S := E.Message;
    end;
    CheckEqualsStr('unsupported', S, 'a namespace node as the context of a rule');
    CheckLoadError('<pattern id="A"><rule context="namespace::q" id="" line="2"/></pattern>', xecUnsupported,
      'a rule context on the namespace axis');
    CheckLoadError('<pattern id="A"><rule context="self::namespace-node()" id="" line="2"/></pattern>', xecUnsupported,
      'a rule context for namespace nodes');
  finally
    V.Free;
    Rules.Free;
    Tree.Free;
  end;
end;

{ Maps, arrays and the JSON functions in rules: a rule context with a
  lookup in parsed JSON, a global let holding a map, a rule function
  with an array parameter and a map result, lets, tests and messages; an
  array in value-of is its members, a map in value-of (no atomization)
  and an array as a test (no effective boolean value) are dynamic errors
  of that check only. }
procedure TestMapsArrays;
var
  Rules: TLandrixXmlSchematronRules;
  V: TLandrixXmlSchematronValidator;
  Tree: TLandrixXmlXPathTree;
  S: string;
  I: Integer;
begin
  Rules := SmallRules(
    '<ns prefix="map" uri="http://www.w3.org/2005/xpath-functions/map"/>' +
    '<ns prefix="array" uri="http://www.w3.org/2005/xpath-functions/array"/>' +
    '<let name="idx" value="map:merge(for $i in 1 to 3 return map{$i: ''v'' || $i})" line="1"/>' +
    '<function name="p:conf" as="map(xs:string, xs:integer)" line="2"><param name="m" as="array(xs:integer)"/>' +
    '<result value="map{''n'': array:size($m)}"/></function>' +
    '<pattern id="A"><rule context="p:a[parse-json(@j)?ok]" id="" line="3">' +
    '<let name="j" value="parse-json(@j)"/>' +
    '<assert id="A1" flag="fatal" role="" test="$j?n = 3" line="4">' +
    '<text>list=</text><value-of select="$j?list"/><text> json=</text>' +
    '<value-of select="serialize($j, map{''method'': ''json''})"/></assert>' +
    '<report id="A2" flag="" role="" test="map:contains($idx, xs:integer($j?n))" line="5">' +
    '<text>idx=</text><value-of select="$idx(xs:integer($j?n))"/><text> n=</text>' +
    '<value-of select="p:conf([1, 2, 3])?n"/></report>' +
    '<report id="A3" flag="" role="" test="true()" line="6"><text>v=</text><value-of select="$j"/></report>' +
    '<assert id="A4" flag="fatal" role="" test="[]" line="7"><text>ebv</text></assert>' +
    '<report id="A5" flag="" role="" test="exists(json-to-xml(@j)//*[@key = ''n''])" line="8">' +
    '<value-of select="xml-to-json(json-to-xml(@j)/*/*[@key = ''list''])"/></report>' +
    '</rule></pattern>');
  V := TLandrixXmlSchematronValidator.Create(Rules);
  Tree := TLandrixXmlXPathTree.Create;
  try
    Tree.LoadFromUtf8(U('<p:r xmlns:p="urn:p"><p:a j=''{"ok":true,"n":2,"list":[1,2]}''/>' +
      '<p:a j=''{"ok":false}''/></p:r>'));
    V.ValidateTree(Tree);
    S := '';
    for I := 0 to V.ResultCount - 1 do
      S := S + LandrixXmlUtf8ToString(V.Results[I].IdUtf8) + ' ' + V.Results[I].ErrorCode + ' ' +
        LandrixXmlUtf8ToString(V.Results[I].MessageUtf8) + ' / ';
    CheckEqualsStr('A1  list=1 2 json={"ok":true,"n":2,"list":[1,2]} / A2  idx=v2 n=3 / ' +
      'A3 FOTY0013 FOTY0013: a map cannot be atomized / ' +
      'A4 FORG0006 FORG0006: no effective boolean value for array(*) / A5  [1,2] / ', S, 'results');
    Check(V.Incomplete, 'the dynamic errors make the run incomplete');
  finally
    Tree.Free;
    V.Free;
    Rules.Free;
  end;
end;

procedure TestLoadErrors;
var
  Rules: TLandrixXmlSchematronRules;
begin
  CheckLoadError('<pattern id="A"><rule context="p:a[" id="" line="r.sch:12"/></pattern>', xecXPath, 'bad context');
  CheckLoadError('<pattern id="A"><rule context="p:a" id="" line="1"><assert id="X" flag="" role="" ' +
    'test="unknown(1)" line="r.sch:20"/></rule></pattern>', xecXPath, 'unknown function');
  CheckLoadError('<let name="g" value="1" line="1"/><let name="g" value="2" line="2"/>', xecSchema, 'duplicate global');
  CheckLoadError('<let name="g" value="1" line="1"/><pattern id="A"><rule context="p:a" id="" line="1">' +
    '<let name="g" value="2"/></rule></pattern>', xecUnsupported, 'rule variable hides a global');
  CheckLoadError('<function name="p:f" as="xs:IDREFS" line="1"><result value="1"/></function>', xecXPath,
    'unsupported type');
  CheckLoadError('<function name="p:f" as="q:a" line="1"><result value="1"/></function>', xecXPath,
    'undeclared prefix in a type');
  CheckLoadError('<function name="p:f" as="" line="1"><param name="a" as=""/><result value="1"/></function>' +
    '<function name="p:f" as="" line="2"><param name="b" as=""/><result value="2"/></function>', xecSchema,
    'duplicate function');
  CheckLoadError('<function name="p:f" as="" line="r.sch:7"><variable name="a" value="1"/><variable name="a" ' +
    'value="2"/><result value="1"/></function>', xecUnsupported, 'two variables of a name in a function');
  CheckLoadError('<pattern id="A"><rule context="p:a[@k = current ()/@k]" id="" line="1"/></pattern>',
    xecUnsupported, 'current() in a context');
  { a reference current#0 is no use of current() (its call fails) }
  Rules := SmallRules('<pattern id="A"><rule context="p:a[function-arity(current#0) = 0]" id="" line="1"/>' +
    '</pattern>');
  Rules.Free;
  CheckLoadError('<pattern id="A"><rule context="document-node(element(p:r))" id="" line="1"/></pattern>',
    xecUnsupported, 'document-node() with an argument');
  CheckLoadError('<pattern id="A"><rule context="p:a intersect p:a" id="" line="1"/></pattern>',
    xecUnsupported, 'intersect in a context');
  CheckLoadError('<pattern id="A"><rule context="p:a | (p:b except p:c)" id="" line="1"/></pattern>',
    xecUnsupported, 'except in a branch of a context');
  CheckLoadError('<pattern id="A"><rule context="p:a ! ." id="" line="1"/></pattern>', xecXPath,
    'a simple map in a context');
  { "!" in a predicate of a context }
  Rules := SmallRules('<pattern id="A"><rule context="p:a[@k ! (. = 1)]" id="" line="1"/></pattern>');
  Rules.Free;
  CheckLoadError('<ns prefix="q" uri="urn:p"/><let name="p:g" value="1" line="1"/>' +
    '<function name="p:f" as="" line="2"><param name="q:g" as=""/><result value="$q:g"/></function>',
    xecUnsupported, 'a parameter hides a global through another prefix');
  CheckLoadError('<ns prefix="q" uri="urn:p"/><let name="p:g" value="1" line="1"/><let name="q:g" value="2" line="2"/>',
    xecSchema, 'one global through two prefixes');
  CheckLoadError('<ns prefix="q" uri="urn:p"/><pattern id="A">' +
    '<rule context="p:a" id="" line="1"><let name="p:n" value="0"/></rule>' +
    '<rule context="p:b" id="" line="2"><let name="p:n" value="1"/><let name="q:n" value="2"/></rule></pattern>',
    xecSchema, 'one rule variable twice, its slot allocated by an earlier rule');
  CheckLoadError('<pattern id="A"><rule context="(:c:) document-node()" id="" line="1"/></pattern>',
    xecUnsupported, 'a comment in a context');
  { function-lookup might reach document() past the check of its
    argument: only with a literal QName of a rule function or of a
    built-in other than document() and function-lookup(), resolved as
    the call resolves it }
  CheckLoadError('<pattern id="A"><rule context="p:a" id="" line="1"><assert id="A1" flag="fatal" role="" ' +
    'test="exists(function-lookup(xs:QName(''  fn:document ''), 1))" line="2"><text>t</text></assert>' +
    '</rule></pattern>', xecUnsupported, 'function-lookup of a padded fn:document');
  CheckLoadError('<pattern id="A"><rule context="p:a" id="" line="1"><assert id="A1" flag="fatal" role="" ' +
    'test="exists(function-lookup(xs:QName(''fn:function-lookup''), 2))" line="2"><text>t</text></assert>' +
    '</rule></pattern>', xecUnsupported, 'function-lookup of function-lookup');
  CheckLoadError('<pattern id="A"><rule context="p:a" id="" line="1"><assert id="A1" flag="fatal" role="" ' +
    'test="exists(function-lookup(xs:QName(''p:other''), 0))" line="2"><text>t</text></assert>' +
    '</rule></pattern>', xecUnsupported, 'function-lookup of a name that is no rule function');
  Rules := SmallRules('<function name="p:document" as="" line="1"><result value="1"/></function>' +
    '<pattern id="A"><rule context="p:a" id="" line="2"><assert id="A1" flag="fatal" ' +
    'role="" test="function-lookup(xs:QName(''p:document''), 0)() = 1" line="3"><text>t</text></assert>' +
    '</rule></pattern>');
  Rules.Free;
  CheckLoadError('<pattern id="A"><rule context="p:a" id="" line="1"><assert id="A1" flag="fatal" role="" ' +
    'test="exists(function-lookup(xs:QName(''fn:document''), 1)(''x.xml''))" line="2"><text>t</text></assert>' +
    '</rule></pattern>', xecUnsupported, 'function-lookup of document()');
  CheckLoadError('<pattern id="A"><rule context="p:a" id="" line="1"><assert id="A1" flag="fatal" role="" ' +
    'test="exists(function-lookup(QName(''http://www.w3.org/2005/xpath-functions'', ''document''), 1))" ' +
    'line="2"><text>t</text></assert></rule></pattern>', xecUnsupported, 'function-lookup of document() by QName');
  CheckLoadError('<pattern id="A"><rule context="p:a" id="" line="1"><assert id="A1" flag="fatal" role="" ' +
    'test="exists(function-lookup(xs:QName(@k), 1))" line="2"><text>t</text></assert></rule></pattern>',
    xecUnsupported, 'function-lookup of a computed name');
  CheckLoadError('<pattern id="A"><rule context="p:a" id="" line="1"><assert id="A1" flag="fatal" role="" ' +
    'test="exists(function-lookup#2)" line="2"><text>t</text></assert></rule></pattern>',
    xecUnsupported, 'a reference function-lookup#2');
  Rules := SmallRules('<pattern id="A"><rule context="p:a" id="" line="1"><assert id="A1" flag="fatal" ' +
    'role="" test="function-lookup(QName(''http://www.w3.org/2005/xpath-functions'', ''abs''), 1)(-1) = 1" ' +
    'line="2"><text>t</text></assert>' +
    '</rule></pattern>');
  Rules.Free;
  { a built-in of the array namespace }
  Rules := SmallRules('<pattern id="A"><rule context="p:a" id="" line="1"><assert id="A1" flag="fatal" ' +
    'role="" test="exists(function-lookup(QName(''http://www.w3.org/2005/xpath-functions/array'', ''size''), 1))" ' +
    'line="2"><text>t</text></assert>' +
    '</rule></pattern>');
  Rules.Free;
  { the message of an XPath error names the line of the rule set }
  Rules := nil;
  try
    try
      Rules := SmallRules('<pattern id="A"><rule context="p:a[" id="" line="r.sch:12"/></pattern>');
      FailNotRaised('a bad context');
    except
      on E: ELandrixXmlXPathError do
        Check(Pos('r.sch:12', E.Message) > 0, 'the line in the message: ' + E.Message);
    end;
  finally
    Rules.Free;
  end;
  Rules := TLandrixXmlSchematronRules.Create;
  try
    try
      Rules.LoadFromUtf8(U('<rules xmlns="urn:x" format="1"/>'));
      FailNotRaised('wrong root');
    except
      on E: ELandrixXmlError do
        CheckEquals(Ord(xecSchema), Ord(E.Code), 'wrong root: ' + E.Message);
    end;
    CheckEquals(0, Rules.PatternCount, 'empty after a failed load');
    { a failed load also drops rules loaded before }
    Rules.LoadFromUtf8(U(Head + '<pattern id="A"/></rules>'));
    CheckEquals(1, Rules.PatternCount, 'loaded');
    try
      Rules.LoadFromUtf8(U('<rules'));
      FailNotRaised('malformed');
    except
      on ELandrixXmlError do
        CheckEquals(0, Rules.PatternCount, 'empty after a malformed file');
    end;
  finally
    Rules.Free;
  end;
end;

{ Nothing in a rule file is skipped: an element, an attribute or text the
  format does not have at that place is xecSchema, with the line of the rule
  file and the source line of the rule or check around it, if any. Every committed
  rule file still loads. }
procedure TestStrictLoader;
const
  Rule = '<pattern id="A"><rule context="p:a" id="" line="r.sch:5">';
  Assert1 = '<assert id="X" flag="" role="" test="1" line="r.sch:6">';
  Files: array[0..6] of string = ('rules/en16931-ubl.xml', 'rules/en16931-cii.xml', 'rules/xrechnung-ubl.xml',
    'rules/xrechnung-cii.xml', 'compiler/ok.rules.xml', 'compiler/codes.rules.xml',
    'compiler/doc-alias.rules.xml');
var
  Rules: TLandrixXmlSchematronRules;
  I: Integer;
begin
  CheckLoadError(Rule + '<asert id="X" flag="" role="" test="0" line="r.sch:6"/></rule></pattern>', xecSchema,
    'a misspelt assert');
  CheckLoadError('<pattern id="A"><let name="g" value="1" line="1"/></pattern>', xecSchema, 'a let in a pattern');
  CheckLoadError('<pattern id="A"><rulle context="p:a" id="" line="1"/></pattern>', xecSchema, 'a misspelt rule');
  CheckLoadError(Rule + '<rule context="p:b" id="" line="2"/></rule></pattern>', xecSchema, 'a rule in a rule');
  CheckLoadError('<pattern id="A"><rule context="p:a" id="" line="1" contxt="p:b"/></pattern>', xecSchema,
    'an unknown attribute of a rule');
  CheckLoadError('<pattern id="A" abstract="true"/>', xecSchema, 'an unknown attribute of a pattern');
  CheckLoadError(Rule + '<let name="v" value="1" line="1"/></rule></pattern>', xecSchema,
    'line of a rule variable');
  CheckLoadError(Rule + Assert1 + '<value-of select="1" as="xs:string"/></assert></rule></pattern>', xecSchema,
    'an unknown attribute in a message');
  CheckLoadError(Rule + Assert1 + '<text>a<name/></text></assert></rule></pattern>', xecSchema,
    'an element in a text');
  CheckLoadError(Rule + Assert1 + 'failed</assert></rule></pattern>', xecSchema, 'text in an assert');
  CheckLoadError('<pattern id="A">x</pattern>', xecSchema, 'text in a pattern');
  CheckLoadError('<pattern id="A"><![CDATA[x]]></pattern>', xecSchema, 'a CDATA section in a pattern');
  CheckLoadError('<ns prefix="q" uri="urn:q"><ns prefix="r" uri="urn:r"/></ns>', xecSchema, 'a child of ns');
  CheckLoadError('<ns prefix="q" uri="urn:q" id="n"/>', xecSchema, 'an unknown attribute of ns');
  CheckLoadError('<ns prefix="q" uri="urn:q"/><ns prefix="q" uri="urn:r"/>', xecSchema,
    'a prefix bound to two namespaces');
  CheckLoadError('<document href="a.xml" sha256="">&lt;a/></document>', xecSchema,
    'an embedded document in format 1');
  CheckLoadError('<let name="g" value="1" line="1" as="xs:integer"/>', xecSchema, 'an unknown attribute of a let');
  CheckLoadError('<let name="g" value="1" line="1"><let name="h" value="2" line="2"/></let>', xecSchema,
    'a child of a let');
  CheckLoadError('<function name="p:f" as="" line="1"><let name="a" value="1"/><result value="1"/></function>',
    xecSchema, 'a let in a function');
  CheckLoadError('<function name="p:f" as="" line="1"><param name="a" as="" value="1"/><result value="1"/>' +
    '</function>', xecSchema, 'value of a parameter');
  CheckLoadError('<function name="p:f" as="" line="1"><result value="1"/><result value="2"/></function>', xecSchema,
    'two results');
  CheckLoadError('<let value="1" line="1"/>', xecSchema, 'a let without a name');
  CheckLoadError('<let name="g" value="" line="1"/>', xecSchema, 'a let with an empty value');
  CheckLoadError('<ns prefix="q"/>', xecSchema, 'an ns without a uri');
  CheckLoadError('<pattern id="A"><rule id="" line="1"/></pattern>', xecSchema, 'a rule without a context');
  CheckLoadError(Rule + '<assert id="X" flag="" role="" line="r.sch:6"/></rule></pattern>', xecSchema,
    'an assert without a test');
  CheckLoadError('<function name="p:f" as="" line="1"><result value="1">1</result></function>', xecSchema,
    'text in a result');
  CheckLoadError('<function name="p:f" as="" line="1"><variable name="a" as="" value="1"><x/></variable>' +
    '<result value="1"/></function>', xecSchema, 'a child of a variable');
  { elements and attributes of another namespace are no extension point }
  CheckLoadError(Rule + '<assert xmlns="urn:other" id="X" flag="" role="" test="0" line="2"/></rule></pattern>',
    xecSchema, 'an assert of another namespace');
  CheckLoadError('<pattern id="A"><x:doc xmlns:x="urn:x"/></pattern>', xecSchema,
    'an element of another namespace in a pattern');
  CheckLoadError('<x:doc xmlns:x="urn:x"/>', xecSchema, 'an element of another namespace in rules');
  CheckLoadError('<pattern id="A" x:note="n" xmlns:x="urn:x"/>', xecSchema, 'an attribute of another namespace');
  CheckLoadError('<pattern id="A" xml:space="preserve"/>', xecSchema, 'xml:space');
  { the message names the source line and the line of the rule file }
  Rules := nil;
  try
    try
      Rules := SmallRules(Rule + '<asert id="X" flag="" role="" test="0" line="r.sch:6"/></rule></pattern>');
      FailNotRaised('a misspelt assert');
    except
      on E: ELandrixXmlError do
      begin
        Check(Pos('r.sch:5: unexpected element asert in rule', E.Message) > 0, 'the place: ' + E.Message);
        Check(Pos('line 1 of the rule file', E.Message) > 0, 'the line of the rule file: ' + E.Message);
      end;
    end;
  finally
    Rules.Free;
  end;
  Rules := TLandrixXmlSchematronRules.Create;
  try
    try
      Rules.LoadFromUtf8(U('<rules xmlns="urn:landrix:schematron-rules" format="1" source="t.sch" sha256="0" ' +
        'title="t" version="3"/>'));
      FailNotRaised('an unknown attribute of rules');
    except
      on E: ELandrixXmlError do
        CheckEquals(Ord(xecSchema), Ord(E.Code), 'an unknown attribute of rules: ' + E.Message);
    end;
    { namespace declarations, comments, processing instructions and white
      space are allowed everywhere; text belongs to text and document }
    Rules.LoadFromUtf8(U('<r:rules xmlns:r="urn:landrix:schematron-rules" xmlns:x="urn:x" format="2" ' +
      'source="t.sch" sha256="0" title="t" url="urn:u"><!-- c --><?pi x?> <r:ns prefix="p" uri="urn:p"/>' +
      '<r:document href="d.xml" sha256="0">&lt;d/&gt;</r:document>' +
      '<r:pattern id="A" xmlns:y="urn:y"> <r:rule context="p:a" id="" flag="f" role="r" line="1"><!-- c -->' +
      '<r:let name="v" value="1"/><r:report id="X" flag="" role="" test="1" line="2" original="0">' +
      '<r:text> a </r:text><!-- c --><r:value-of select="1"/> <r:name path=""/></r:report></r:rule>' +
      '</r:pattern></r:rules>'));
    CheckEquals(1, Rules.PatternCount, 'a rule file with everything the format has');
    for I := Low(Files) to High(Files) do
    begin
      Rules.LoadFromFile(DataPath(StringReplace(Files[I], '/', PathDelim, [rfReplaceAll])));
      Check(Rules.PatternCount > 0, Files[I]);
    end;
  finally
    Rules.Free;
  end;
end;

{ --- the compiler ------------------------------------------------------- }

{ An element as text: name, attributes sorted, children; white space text
  only inside text elements (the rest is indentation). }
function Dump(Node: TLandrixXmlNode): string;
var
  Attrs: TStringList;
  C: TLandrixXmlNode;
  I: Integer;
begin
  Result := '<' + LandrixXmlUtf8ToString(Node.LocalNameUtf8);
  Attrs := TStringList.Create;
  try
    for I := 0 to Node.AttributeCount - 1 do
      if Node.AttributeNamespaceUriUtf8(I) <> 'http://www.w3.org/2000/xmlns/' then
        Attrs.Add(LandrixXmlUtf8ToString(Node.AttributeLocalNameUtf8(I) + '=' + Node.AttributeValueUtf8(I)));
    Attrs.Sort;
    for I := 0 to Attrs.Count - 1 do
      Result := Result + ' ' + Attrs[I];
  finally
    Attrs.Free;
  end;
  Result := Result + '>';
  C := Node.FirstChild;
  while C <> nil do
  begin
    if C.NodeType = LandrixXmlDom.xntElement then
      Result := Result + Dump(C)
    else if (C.NodeType in [LandrixXmlDom.xntText, LandrixXmlDom.xntCData]) and
      ((Node.LocalNameUtf8 = 'text') or (Node.LocalNameUtf8 = 'document')) then
      Result := Result + LandrixXmlUtf8ToString(C.ValueUtf8);
    C := C.NextSibling;
  end;
  Result := Result + '</>';
end;

function RuleFile(const FileName: string): TLandrixXmlDocument;
begin
  Result := TLandrixXmlDocument.Create;
  try
    Result.LoadFromFile(FileName);
  except
    Result.Free;
    raise;
  end;
end;

{ The checks with an original test of a rule file, as overrides. }
procedure AddOverrides(Compiler: TLandrixXmlSchematronCompiler; Node: TLandrixXmlNode);
var
  C: TLandrixXmlNode;
begin
  if Node.HasAttribute(U(''), U('original')) then
    Compiler.AddOverride(Node.AttributeValueUtf8(U(''), U('id')), Node.AttributeValueUtf8(U(''), U('test')),
      Node.AttributeValueUtf8(U(''), U('original')));
  C := Node.FirstChildElement;
  while C <> nil do
  begin
    AddOverrides(Compiler, C);
    C := C.NextSiblingElement;
  end;
end;

{ The compiled source equals the committed rule file (compiled by
  tools/sch-compile.py), with the url and the overrides it has. }
procedure CheckCompiled(const Source, Rules: string);
var
  Compiler: TLandrixXmlSchematronCompiler;
  Mine, Reference: TLandrixXmlDocument;
begin
  Compiler := TLandrixXmlSchematronCompiler.Create;
  Mine := nil;
  Reference := RuleFile(Rules);
  try
    Compiler.Url := Reference.Root.AttributeValueUtf8(U(''), U('url'));
    AddOverrides(Compiler, Reference.Root);
    Mine := Compiler.CompileFile(Source);
    CheckEqualsStr(Dump(Reference.Root), Dump(Mine.Root), ExtractFileName(Source));
  finally
    Mine.Free;
    Reference.Free;
    Compiler.Free;
  end;
end;

function SourcePath(const A, B: string): string;
begin
  Result := DataPath('sources' + PathDelim + A + PathDelim + B);
end;

procedure TestCompilerSources;
begin
  CheckCompiled(SourcePath('en16931', 'EN16931-UBL-validation-preprocessed.sch'),
    DataPath('rules' + PathDelim + 'en16931-ubl.xml'));
  CheckCompiled(SourcePath('en16931', 'EN16931-CII-validation-preprocessed.sch'),
    DataPath('rules' + PathDelim + 'en16931-cii.xml'));
  CheckCompiled(SourcePath('xrechnung', 'ubl' + PathDelim + 'XRechnung-UBL-validation.sch'),
    DataPath('rules' + PathDelim + 'xrechnung-ubl.xml'));
  CheckCompiled(SourcePath('xrechnung', 'cii' + PathDelim + 'XRechnung-CII-validation.sch'),
    DataPath('rules' + PathDelim + 'xrechnung-cii.xml'));
  CheckCompiled(DataPath('compiler' + PathDelim + 'ok.sch'), DataPath('compiler' + PathDelim + 'ok.rules.xml'));
  CheckCompiled(DataPath('compiler' + PathDelim + 'codes.sch'), DataPath('compiler' + PathDelim + 'codes.rules.xml'));
  CheckCompiled(DataPath('compiler' + PathDelim + 'doc-alias.sch'),
    DataPath('compiler' + PathDelim + 'doc-alias.rules.xml'));
end;

{ A small schema with includes (a pattern, a report in a rule), a function, a text variable, emph and
  name in messages, loaded straight from the .sch and run. }
procedure TestCompilerRun;
var
  Rules: TLandrixXmlSchematronRules;
  V: TLandrixXmlSchematronValidator;
  S: string;
  I: Integer;
begin
  Rules := TLandrixXmlSchematronRules.Create;
  V := TLandrixXmlSchematronValidator.Create(Rules);
  try
    { documentation (other namespaces, sch:p) is not looked into }
    Rules.LoadFromSchematronFile(DataPath('compiler' + PathDelim + 'documentation.sch'));
    CheckEquals(1, Rules.PatternCount, 'documentation.sch: one pattern');
    Rules.LoadFromSchematronFile(DataPath('compiler' + PathDelim + 'phase-empty.sch'));
    CheckEquals(1, Rules.PatternCount, 'phase-empty.sch: the inactive pattern without rules is dropped');
    CheckEqualsStr('A', LandrixXmlUtf8ToString(Rules.Patterns[0].Id), 'phase-empty.sch: the active pattern stays');
    Rules.LoadFromSchematronFile(DataPath('compiler' + PathDelim + 'ok.sch'));
    CheckEqualsStr('Small test rules', LandrixXmlUtf8ToString(Rules.TitleUtf8), 'title');
    CheckEqualsStr('ok.sch', LandrixXmlUtf8ToString(Rules.SourceUtf8), 'source');
    Check(not V.ValidateFile(DataPath('compiler' + PathDelim + 'doc.xml')), 'not valid');
    S := LandrixXmlUtf8ToString(V.DocumentUri);
    Check((Copy(S, 1, 6) = 'file:/') and (Copy(S, Length(S) - 16, 17) = '/compiler/doc.xml') and
      (Pos(' ', S) = 0), 'the file URI: ' + S);
    S := '';
    for I := 0 to V.ResultCount - 1 do
      S := S + LandrixXmlUtf8ToString(V.Results[I].IdUtf8 + ' ' + V.Results[I].FlagUtf8 + ' ' + V.Results[I].RoleUtf8 + ' ' +
        V.Results[I].LocationUtf8 + ' ' + V.Results[I].MessageUtf8) + ' / ';
    CheckEqualsStr('A1 fatal  /Q{urn:p}r[1]/Q{urn:p}a[3] a with n = ''11'' is big / ' +
      'R1 information info /Q{urn:p}r[1] total 24, half of 12 in p:r / ' +
      'R2 information  /Q{urn:p}r[1] 2412 / R3 information  /Q{urn:p}r[1] A B 1 / ' +
      'R4 information  /Q{urn:p}r[1] half is 12 / ', S, 'results');
  finally
    V.Free;
    Rules.Free;
  end;
end;

procedure CheckCompileError(const Name: string; Code: TLandrixXmlErrorCode; const Where: string);
var
  Rules: TLandrixXmlSchematronRules;
begin
  Rules := TLandrixXmlSchematronRules.Create;
  try
    try
      Rules.LoadFromSchematronFile(DataPath('compiler' + PathDelim + Name));
      FailNotRaised(Name);
    except
      on E: ELandrixXmlError do
      begin
        CheckEquals(Ord(Code), Ord(E.Code), Name + ': ' + E.Message);
        Check(Pos(Where, E.Message) > 0, Name + ' names ' + Where + ': ' + E.Message);
      end;
    end;
    CheckEquals(0, Rules.PatternCount, Name + ': nothing loaded');
  finally
    Rules.Free;
  end;
end;

{ document(): a code list next to the pattern that reads it, embedded in
  the rule file; the same results from the compiled .sch and from the rule
  file tools/sch-compile.py wrote. }
procedure TestCompilerDocuments;
var
  Rules: TLandrixXmlSchematronRules;
  V: TLandrixXmlSchematronValidator;
  Pass: Integer;
  S: string;
  I: Integer;
begin
  Rules := TLandrixXmlSchematronRules.Create;
  V := TLandrixXmlSchematronValidator.Create(Rules);
  try
    for Pass := 1 to 2 do
    begin
      if Pass = 1 then
        Rules.LoadFromSchematronFile(DataPath('compiler' + PathDelim + 'codes.sch'))
      else
        Rules.LoadFromFile(DataPath('compiler' + PathDelim + 'codes.rules.xml'));
      Check(not V.ValidateFile(DataPath('compiler' + PathDelim + 'codes-doc.xml')), 'not valid');
      S := '';
      for I := 0 to V.ResultCount - 1 do
        S := S + LandrixXmlUtf8ToString(V.Results[I].IdUtf8 + ' ' + V.Results[I].LocationUtf8 + ' ' +
          V.Results[I].MessageUtf8) + ' / ';
      CheckEqualsStr('C2 /Q{urn:p}r[1]/Q{urn:p}a[1] three codes / ' +
        'C1 /Q{urn:p}r[1]/Q{urn:p}a[2] code X is not allowed / C2 /Q{urn:p}r[1]/Q{urn:p}a[2] three codes / ' +
        'C2 /Q{urn:p}r[1]/Q{urn:p}a[3] three codes / ', S, 'results, pass ' + IntToStr(Pass));
      Check(not V.Incomplete, 'no dynamic error, pass ' + IntToStr(Pass));
    end;
  finally
    V.Free;
    Rules.Free;
  end;
end;

{ contexts with rooted branches in parentheses }
procedure TestRootedContexts;

  function Found(const Context: string): string;
  var
    Rules: TLandrixXmlSchematronRules;
    V: TLandrixXmlSchematronValidator;
    Tree: TLandrixXmlXPathTree;
    I: Integer;
  begin
    Result := '';
    Rules := SmallRules('<pattern id="A"><rule context="' + Context + '" id="" line="1"><report id="A1" flag="" ' +
      'role="" test="true()" line="2"><value-of select="@n"/></report></rule></pattern>');
    V := TLandrixXmlSchematronValidator.Create(Rules);
    Tree := TLandrixXmlXPathTree.Create;
    try
      Tree.LoadFromUtf8(U('<p:r xmlns:p="urn:p" n="r"><p:a n="1"><p:c n="2"/></p:a><p:a n="3"><p:b n="4">' +
        '<p:c n="5"/><p:a n="6"/></p:b></p:a></p:r>'));
      V.ValidateTree(Tree);
      for I := 0 to V.ResultCount - 1 do
        Result := Result + V.Results[I].Message + ' ';
    finally
      Tree.Free;
      V.Free;
      Rules.Free;
    end;
  end;

begin
  CheckEqualsStr('1 3 ', Found('(/p:r | /p:x)/p:a'), 'two rooted branches');
  CheckEqualsStr('1 ', Found('(/p:r/p:a)[1]'), 'one, with a predicate');
  CheckEqualsStr('r ', Found('( ( /p:x | /p:r ) | /p:y )[@n = ''r'']'), 'parentheses in parentheses');
  CheckEqualsStr('2 5 ', Found('(/p:r/p:a[p:c = '')''] | p:b | //p:a)/p:c'), 'a relative branch');
  CheckEqualsStr('2 ', Found('(/p:r/p:a | p:x)/p:c'), 'a relative branch that is not there');
  CheckEqualsStr('1 3 6 ', Found('(//p:a)'), 'any depth');
end;

procedure TestCompilerErrors;
begin
  CheckCompileError('phase-unknown.sch', xecSchema, 'phase-unknown.sch:3');
  CheckCompileError('cycle.sch', xecSchema, 'cycle-pattern.sch:3');
  CheckCompileError('cycle-rule.sch', xecSchema, 'cycle-rule-part.sch:2');
  CheckCompileError('xslt1.sch', xecUnsupported, 'xslt1.sch:2');
  CheckCompileError('abstract.sch', xecUnsupported, 'abstract.sch:3');
  CheckCompileError('properties.sch', xecUnsupported, 'properties.sch:3');
  CheckCompileError('xsl-in-rule.sch', xecUnsupported, 'xsl-in-rule.sch:3');
  CheckCompileError('two-ns.sch', xecSchema, 'two-ns.sch:4');
  CheckCompileError('phase.sch', xecUnsupported, 'phase.sch:3');
  CheckCompileError('phase-let.sch', xecUnsupported, 'phase-let.sch:4');
  CheckCompileError('phase-let-include.sch', xecUnsupported, 'phase-let.sch:2');
  CheckCompileError('function-text.sch', xecUnsupported, 'function-text.sch:4');
  CheckCompileError('function-scope.sch', xecUnsupported, 'function-scope.sch:7');
  CheckCompileError('function-as.sch', xecUnsupported, 'function-as.sch:5');
  CheckCompileError('function-scope-comment.sch', xecUnsupported, 'function-scope-comment.sch:6');
  CheckCompileError('function-sequence.sch', xecUnsupported, 'function-sequence.sch:6');
  CheckCompileError('attr-severity.sch', xecUnsupported, 'attr-severity.sch:4');
  CheckCompileError('attr-edition.sch', xecUnsupported, 'attr-edition.sch:2');
  CheckCompileError('attr-xsl.sch', xecUnsupported, 'attr-xsl.sch:4');
  CheckCompileError('group.sch', xecUnsupported, 'group.sch:4');
  CheckCompileError('xml-space.sch', xecUnsupported, 'xml-space.sch:2');
  CheckCompileError('xml-base.sch', xecUnsupported, 'xml-base.sch:3');
  CheckCompileError('doc-variable.sch', xecUnsupported, 'doc-variable.sch:4');
  CheckCompileError('doc-missing.sch', xecSchema, 'doc-missing.sch:4');
  CheckCompileError('doc-dtd.sch', xecUnsupported, 'doc-dtd.sch:4');
end;

{ White space outside strings and comments collapses; quotes in comments
  open no string. }
procedure TestCollapse;

  procedure Expect(const Input, Output: string);
  begin
    CheckEqualsStr(Output, LandrixXmlUtf8ToString(LandrixXmlSchematronCollapse(U(Input))), Input);
  end;

begin
  Expect('  a   =' + #10#9 + ' b  ', 'a = b');
  Expect('''a  b''  =  "c   d"', '''a  b'' = "c   d"');
  Expect('''it''''s  so''   x', '''it''''s  so'' x');
  Expect('string-length((: '' :) ''a  b'')   = 4', 'string-length((: '' :) ''a  b'') = 4');
  Expect('a (: x (: '' :)  y :)   ''p  q''', 'a (: x (: '' :)  y :) ''p  q''');
  Expect('(:  ' + #9, '(:');
end;

procedure TestCompilerOverride;
var
  Compiler: TLandrixXmlSchematronCompiler;
  Doc: TLandrixXmlDocument;
  Source: string;
begin
  Source := DataPath('compiler' + PathDelim + 'ok.sch');
  Compiler := TLandrixXmlSchematronCompiler.Create;
  Doc := nil;
  try
    Compiler.AddOverride(U('A1'), U('true()'), U('f:size($v) = ''big'''));
    try
      Compiler.CompileFile(Source).Free;
      FailNotRaised('a stale override');
    except
      on E: ELandrixXmlError do
        CheckEquals(Ord(xecSchema), Ord(E.Code), 'stale override: ' + E.Message);
    end;
    Compiler.ClearOverrides;
    Compiler.AddOverride(U('A1'), U('true()'), U('f:size($v)   = ''small'''));
    try
      Compiler.AddOverride(U('A1'), U('false()'), U('x'));
      FailNotRaised('the same id twice');
    except
      on E: ELandrixXmlError do
        CheckEquals(Ord(xecInvalidArgument), Ord(E.Code), 'twice: ' + E.Message);
    end;
    Doc := Compiler.CompileFile(Source);
    Check(Pos('original=f:size($v) = ''small'' role= test=true()', Dump(Doc.Root)) > 0,
      'the override and the original: ' + Dump(Doc.Root));
    { the document() of the replaced test does not count, that of the new one does }
    Doc.Free;
    Doc := nil;
    Compiler.ClearOverrides;
    Compiler.AddOverride(U('D1'), U('document(''parts/codes.xml'')/codes'), U('document($f)/codes'));
    Doc := Compiler.CompileFile(DataPath('compiler' + PathDelim + 'doc-override.sch'));
    Check(Pos('<document href=parts/codes.xml', Dump(Doc.Root)) > 0, 'the document of the override');
  finally
    Doc.Free;
    Compiler.Free;
  end;
end;

{ The SVRL of the last validation. }
function SvrlOf(V: TLandrixXmlSchematronValidator): TLandrixXmlUtf8;
var
  Stream: TMemoryStream;
begin
  Result := '';
  Stream := TMemoryStream.Create;
  try
    V.SaveSvrlToStream(Stream);
    SetLength(Result, Integer(Stream.Size));
    if Length(Result) > 0 then
      Move(Stream.Memory^, Result[1], Length(Result));
  finally
    Stream.Free;
  end;
end;

type
  { Validates every file with its own validator on shared rules, starting
    at file Start; keeps the SVRL per file. }
  TValidatorThread = class(TThread)
  public
    Rules: TLandrixXmlSchematronRules;
    Files: TStrings;
    Start: Integer;
    Svrl: TLandrixXmlUtf8Array;
    Error: string;
    constructor Create(ARules: TLandrixXmlSchematronRules; AFiles: TStrings; AStart: Integer);
  protected
    procedure Execute; override;
  end;

constructor TValidatorThread.Create(ARules: TLandrixXmlSchematronRules; AFiles: TStrings; AStart: Integer);
begin
  { before inherited Create: the thread may start running in it }
  Rules := ARules;
  Files := AFiles;
  Start := AStart;
  SetLength(Svrl, Files.Count);
  inherited Create(False);
end;

procedure TValidatorThread.Execute;
var
  V: TLandrixXmlSchematronValidator;
  Lap, I, F: Integer;
begin
  try
    V := TLandrixXmlSchematronValidator.Create(Rules);
    try
      for Lap := 1 to 3 do
        for I := 0 to Files.Count - 1 do
        begin
          F := (Start + I) mod Files.Count;
          V.ValidateFile(Files[F]);
          Svrl[F] := SvrlOf(V);
        end;
    finally
      V.Free;
    end;
  except
    on E: Exception do
      Error := E.ClassName + ': ' + E.Message;
  end;
end;

{ Four threads with a validator each on one rule set: the same SVRL as
  one validator alone. threads.sch reads string values of elements with
  several text nodes in an embedded document (shared by the threads). }
procedure TestThreads;
const
  ThreadCount = 4;
var
  Rules: TLandrixXmlSchematronRules;
  Files: TStringList;
  V: TLandrixXmlSchematronValidator;
  Threads: array[0..ThreadCount - 1] of TValidatorThread;
  Expected: TLandrixXmlUtf8Array;
  Pass, I, T: Integer;
  Search: TSearchRec;
begin
  Expected := nil;
  Rules := TLandrixXmlSchematronRules.Create;
  Files := TStringList.Create;
  for T := 0 to ThreadCount - 1 do
    Threads[T] := nil;
  try
    for Pass := 1 to 2 do
    begin
      Files.Clear;
      if Pass = 1 then
      begin
        Rules.LoadFromFile(DataPath('rules' + PathDelim + 'xrechnung-ubl.xml'));
        if FindFirst(DataPath('ubl' + PathDelim + '*.xml'), faAnyFile, Search) = 0 then
        try
          repeat
            if Files.Count < 8 then
              Files.Add(DataPath('ubl' + PathDelim + Search.Name));
          until FindNext(Search) <> 0;
        finally
          FindClose(Search);
        end;
        Files.Sort;
      end
      else
      begin
        Rules.LoadFromSchematronFile(DataPath('compiler' + PathDelim + 'threads.sch'));
        for I := 1 to 8 do
          Files.Add(DataPath('compiler' + PathDelim + 'threads-doc.xml'));
      end;
      Check(Files.Count = 8, 'files, pass ' + IntToStr(Pass));
      SetLength(Expected, Files.Count);
      V := TLandrixXmlSchematronValidator.Create(Rules);
      try
        for I := 0 to Files.Count - 1 do
        begin
          V.ValidateFile(Files[I]);
          Expected[I] := SvrlOf(V);
        end;
        if Pass = 2 then
        begin
          { the a elements with k="2" (every second of 200) }
          Check(V.ResultCount = 100, 'threads.sch: ' + IntToStr(V.ResultCount) + ' results');
          CheckEqualsUtf8('value DEFG at /Q{}r[1]/Q{}v[2]', V.Results[0].MessageUtf8, 'threads.sch: message');
        end;
      finally
        V.Free;
      end;
      { loaded again: what the validator above computed is not there }
      if Pass = 2 then
        Rules.LoadFromSchematronFile(DataPath('compiler' + PathDelim + 'threads.sch'));
      for T := 0 to ThreadCount - 1 do
        Threads[T] := TValidatorThread.Create(Rules, Files, 2 * T);
      for T := 0 to ThreadCount - 1 do
      begin
        Threads[T].WaitFor;
        CheckEqualsStr('', Threads[T].Error, 'no exception, thread ' + IntToStr(T) + ', pass ' + IntToStr(Pass));
        for I := 0 to Files.Count - 1 do
          Check(Threads[T].Svrl[I] = Expected[I], 'same SVRL, thread ' + IntToStr(T) + ', file ' + IntToStr(I) +
            ', pass ' + IntToStr(Pass));
        Threads[T].Free;
        Threads[T] := nil;
      end;
    end;
  finally
    for T := 0 to ThreadCount - 1 do
      if Threads[T] <> nil then
      begin
        Threads[T].WaitFor;
        Threads[T].Free;
      end;
    Files.Free;
    Rules.Free;
  end;
end;

{ Node identity: a rule function that makes a document (json-to-xml,
  directly or through another function) makes a new one at every call,
  also at the same place in a test; a variable keeps its value. }
procedure TestNodeIdentity;
var
  Rules: TLandrixXmlSchematronRules;
  V: TLandrixXmlSchematronValidator;
  Tree: TLandrixXmlXPathTree;
  S: string;
  I: Integer;
begin
  Rules := SmallRules(
    '<function name="p:j" as="" line="1"><result value="json-to-xml(''1'')"/></function>' +
    '<function name="p:k" as="" line="2"><variable name="d" as="" value="p:j()"/><result value="$d"/></function>' +
    '<let name="g" value="p:k()" line="3"/>' +
    '<pattern id="A"><rule context="p:a" id="" line="4">' +
    '<report id="A1" flag="" role="" test="p:j() is p:j() or p:k() is p:k()" line="5"><text>j</text></report>' +
    '<report id="A2" flag="" role="" test="let $d := (., .) ! p:j() return $d[1] is $d[2]" line="6">' +
    '<text>j twice</text></report>' +
    '<report id="A3" flag="" role="" test="let $d := (., .) ! p:k() return $d[1] is $d[2]" line="7">' +
    '<text>k twice</text></report>' +
    '<assert id="A4" flag="" role="" test="$g is $g and (let $d := p:k() return $d is $d)" line="8">' +
    '<text>variables</text></assert>' +
    '</rule></pattern>');
  V := TLandrixXmlSchematronValidator.Create(Rules);
  Tree := TLandrixXmlXPathTree.Create;
  try
    Tree.LoadFromUtf8(U('<p:r xmlns:p="urn:p"><p:a/><p:a/></p:r>'));
    Check(V.ValidateTree(Tree), 'valid');
    S := '';
    for I := 0 to V.ResultCount - 1 do
      S := S + LandrixXmlUtf8ToString(V.Results[I].IdUtf8) + ' ' + V.Results[I].ErrorCode + ' / ';
    CheckEqualsStr('', S, 'no results');
  finally
    Tree.Free;
    V.Free;
    Rules.Free;
  end;
end;

{ ErrorCode of a dynamic error with a code outside the namespace of the
  W3C codes: the EQName, as ELandrixXmlXPathError.XPathCode }
procedure TestOwnErrorCode;
var
  Rules: TLandrixXmlSchematronRules;
  V: TLandrixXmlSchematronValidator;
  Tree: TLandrixXmlXPathTree;
begin
  Rules := SmallRules('<pattern id="A"><rule context="p:r" id="" line="1">' +
    '<assert id="A1" flag="fatal" role="" test="error(QName(''urn:my'', ''my:E1''), ''text'')" line="2">' +
    '<text>x</text></assert></rule></pattern>');
  V := TLandrixXmlSchematronValidator.Create(Rules);
  Tree := TLandrixXmlXPathTree.Create;
  try
    Tree.LoadFromUtf8(U('<p:r xmlns:p="urn:p"/>'));
    Check(not V.ValidateTree(Tree), 'not valid');
    CheckEquals(1, V.ResultCount, 'one result');
    if V.ResultCount = 1 then
    begin
      CheckEqualsStr('Q{urn:my}E1', V.Results[0].ErrorCode, 'its code');
      CheckEqualsUtf8(U('Q{urn:my}E1: text'), V.Results[0].MessageUtf8, 'its message');
    end;
  finally
    Tree.Free;
    V.Free;
    Rules.Free;
  end;
end;

{ Schematron from memory: with an include and a document() the same rule
  file as from the files; names in a document from memory are looked up
  only there. }
procedure TestMemory;
const
  Sch = '<schema xmlns="http://purl.oclc.org/dsdl/schematron" queryBinding="xslt2">';
var
  Compiler: TLandrixXmlSchematronCompiler;
  Rules: TLandrixXmlSchematronRules;
  FromFiles, FromMemory: TLandrixXmlDocument;
  Folder: string;
  Stream: TMemoryStream;
  Bytes: TLandrixXmlUtf8;

  procedure ExpectError(const Text, Name, Where: string);
  begin
    try
      Compiler.CompileUtf8(U(Text), Name).Free;
      FailNotRaised(Where);
    except
      on E: ELandrixXmlError do
      begin
        CheckEquals(Ord(xecSchema), Ord(E.Code), E.Message);
        Check(Pos(Where, E.Message) > 0, Where + ' in ' + E.Message);
      end;
    end;
  end;

begin
  Folder := DataPath('compiler' + PathDelim);
  Compiler := TLandrixXmlSchematronCompiler.Create;
  Rules := TLandrixXmlSchematronRules.Create;
  Stream := TMemoryStream.Create;
  FromFiles := nil;
  FromMemory := nil;
  try
    FromFiles := Compiler.CompileFile(Folder + 'codes.sch');
    Compiler.AddUtf8('rules\parts\codes-pattern.sch', FileBytes(Folder + 'parts' + PathDelim + 'codes-pattern.sch'));
    Stream.LoadFromFile(Folder + 'parts' + PathDelim + 'codes.xml');
    Stream.Position := 0;
    Compiler.AddStream('rules/parts/codes.xml', Stream);
    FromMemory := Compiler.CompileUtf8(FileBytes(Folder + 'codes.sch'), 'rules/codes.sch');
    CheckEqualsStr(Dump(FromFiles.Root), Dump(FromMemory.Root), 'the same rule file');
    FromMemory.Free;
    FromMemory := nil;
    Stream.LoadFromFile(Folder + 'codes.sch');
    Stream.Position := 0;
    FromMemory := Compiler.CompileStream(Stream, 'rules/codes.sch');
    CheckEqualsStr(Dump(FromFiles.Root), Dump(FromMemory.Root), 'the same from a stream');
    { the files are there, but not asked for }
    ExpectError(Sch + #10 + '<include href="parts/codes-pattern.sch"/></schema>', Folder + 'mem.sch', 'mem.sch:2');
    ExpectError(Sch + '<pattern><rule context="/">' + #10 + '<assert test="document(''doc.xml'')">m</assert>' +
      '</rule></pattern></schema>', Folder + 'mem.sch', 'mem.sch:2');
    ExpectError(Sch + #10 + '<include href="mem.sch"/></schema>', 'x/mem.sch', 'circular');

    { malformed XML in an included document: which one, code and line }
    Compiler.AddUtf8('x/bad.sch', U('<a>' + #10 + '</b>'));
    try
      Compiler.CompileUtf8(U(Sch + '<include href="bad.sch"/></schema>'), 'x/main.sch').Free;
      FailNotRaised('malformed XML');
    except
      on E: ELandrixXmlError do
      begin
        CheckEquals(Ord(xecSyntax), Ord(E.Code), E.Message);
        CheckEquals(2, E.Line, 'the line: ' + E.Message);
        Check(Pos('bad.sch', E.Message) > 0, 'the document: ' + E.Message);
      end;
    end;
    { a document() declared as ISO-8859-1: text is UTF-8 all the same, bytes
      are refused }
    Bytes := U('<?xml version="1.0" encoding="ISO-8859-1"?><c/>');
    Compiler.AddUtf8('x/c.xml', Bytes);
    Compiler.CompileUtf8(U(Sch + '<pattern><rule context="/"><assert test="document(''c.xml'')">m</assert>' +
      '</rule></pattern></schema>'), 'x/main.sch').Free;
    Stream.Clear;
    Stream.WriteBuffer(Bytes[1], Length(Bytes));
    Stream.Position := 0;
    Compiler.AddStream('x/c.xml', Stream);
    try
      Compiler.CompileFile('x/main.sch').Free;
      FailNotRaised('a document() that is not UTF-8');
    except
      on E: ELandrixXmlError do
        CheckEquals(Ord(xecUnsupported), Ord(E.Code), E.Message);
    end;

    Rules.LoadFromSchematronUtf8(U(Sch + '<title>T</title><pattern><rule context="/a"><assert id="B" test="b">' +
      'no b</assert></rule></pattern></schema>'));
    CheckEqualsUtf8(U('schema.sch'), Rules.SourceUtf8, 'the default name');
    CheckEqualsUtf8(U('T'), Rules.TitleUtf8, 'the title');
    { bytes in the declared encoding }
    Bytes := U('<?xml version="1.0" encoding="ISO-8859-1"?>' + Sch + '<title>') + Utf8Bytes([$FC]) +
      U('</title></schema>');
    Stream.Clear;
    Stream.WriteBuffer(Bytes[1], Length(Bytes));
    Stream.Position := 0;
    Rules.LoadFromSchematronStream(Stream, 'x/s.sch');
    CheckEqualsUtf8(Utf8Bytes([$C3, $BC]), Rules.TitleUtf8, 'the title from bytes');
    CheckEqualsUtf8(U('s.sch'), Rules.SourceUtf8, 'the name without its folder');
    { a Schematron source is no rule file; the message says what to call }
    try
      Rules.LoadFromUtf8(U(Sch + '</schema>'));
      FailNotRaised('a Schematron source');
    except
      on E: ELandrixXmlError do
      begin
        CheckEquals(Ord(xecSchema), Ord(E.Code), E.Message);
        Check(Pos('LoadFromSchematronUtf8', E.Message) > 0, E.Message);
      end;
    end;
  finally
    FromMemory.Free;
    FromFiles.Free;
    Stream.Free;
    Rules.Free;
    Compiler.Free;
  end;
end;

type
  { Assigns the rules of the validator that writes into it. }
  TAssigningStream = class(TStream)
  public
    Validator: TLandrixXmlSchematronValidator;
    Refused: Boolean;
    Target: TMemoryStream;
    function Read(var Buffer; Count: Longint): Longint; override;
    function Seek(Offset: Longint; Origin: Word): Longint; override;
    function Write(const Buffer; Count: Longint): Longint; override;
  end;

function TAssigningStream.Read(var Buffer; Count: Longint): Longint;
begin
  Result := Target.Read(Buffer, Count);
end;

function TAssigningStream.Seek(Offset: Longint; Origin: Word): Longint;
begin
  Result := Target.Seek(Offset, Origin);
end;

function TAssigningStream.Write(const Buffer; Count: Longint): Longint;
begin
  try
    Validator.Rules := nil;
  except
    on E: ELandrixXmlError do
      Refused := E.Code = xecInvalidOperation;
  end;
  Result := Target.Write(Buffer, Count);
end;

{ The rules of a validator can be assigned later and changed. }
procedure TestRulesProperty;
var
  V: TLandrixXmlSchematronValidator;
  A, B: TLandrixXmlSchematronRules;
  Doc: TLandrixXmlDocument;
  Stream: TAssigningStream;

  procedure CheckNoRules(const Msg: string);
  var
    Step: Integer;
  begin
    for Step := 1 to 4 do
      try
        case Step of
          1: V.ValidateFile('no-such-file.xml');
          2: V.ValidateDocument(Doc);
          3: V.ValidateTree(nil);
        else
          V.SaveSvrlToStream(Stream);
        end;
        FailNotRaised(Msg + ', step ' + IntToStr(Step));
      except
        on E: ELandrixXmlError do
          CheckEquals(Ord(xecInvalidOperation), Ord(E.Code), Msg + ', step ' + IntToStr(Step) + ': ' + E.Message);
      end;
    CheckEquals(0, V.ResultCount, Msg + ': no results');
    CheckEquals(0, Integer(Stream.Target.Size), Msg + ': nothing written');
  end;

begin
  Doc := TLandrixXmlDocument.Create;
  Stream := TAssigningStream.Create;
  Stream.Target := TMemoryStream.Create;
  V := TLandrixXmlSchematronValidator.Create;
  A := nil;
  B := nil;
  try
    Doc.LoadFromUtf8(U('<r/>'));
    Stream.Validator := V;
    V.RecordFiredRules := True;
    CheckNoRules('without rules');
    A := SmallRules('<pattern><rule context="/r"><assert id="A" test="a"/></rule></pattern>' +
      '<pattern><rule context="/r"><assert id="A2" test="a"/></rule></pattern>');
    B := SmallRules('<pattern><rule context="/r"><assert id="B" test="b"/></rule></pattern>');
    V.Rules := A;
    Check(not V.ValidateDocument(Doc), 'A');
    CheckEquals(2, V.ResultCount, 'the results of A');
    V.SaveSvrlToStream(Stream);
    Check(Stream.Refused and (V.Rules = A), 'no other rules while the SVRL is written');
    V.Rules := B;
    CheckEquals(0, V.ResultCount, 'the results are gone');
    CheckEquals(0, V.FiredRules.Count, 'the fired rules are gone');
    Check(Pos('fired-rule', LandrixXmlUtf8ToString(SvrlOf(V))) = 0, 'the SVRL has no rule of before');
    Check(not V.ValidateDocument(Doc) and (V.ResultCount = 1), 'B');
    CheckEqualsUtf8(U('B'), V.Results[0].IdUtf8, 'the result of B');
    Check(V.RecordFiredRules and (V.FiredRules.Count = 1), 'a setting is kept');
    { the same object again clears too }
    V.Rules := B;
    CheckEquals(0, V.ResultCount, 'the same rules again');
    V.Rules := nil;
    Stream.Target.Clear;
    CheckNoRules('the rules taken away');
  finally
    V.Free;
    B.Free;
    A.Free;
    Stream.Target.Free;
    Stream.Free;
    Doc.Free;
  end;
end;

procedure Register;
begin
  RegisterTest('Schematron.EN16931Ubl', TestEn16931Ubl);
  RegisterTest('Schematron.EN16931Cii', TestEn16931Cii);
  RegisterTest('Schematron.XRechnungUbl', TestXRechnungUbl);
  RegisterTest('Schematron.XRechnungCii', TestXRechnungCii);
  RegisterTest('Schematron.Document', TestDocument);
  RegisterTest('Schematron.SmallRules', TestSmallRules);
  RegisterTest('Schematron.TextFunctions', TestTextFunctions);
  RegisterTest('Schematron.DateContext', TestDateContext);
  RegisterTest('Schematron.ReviewEdges', TestReviewEdges);
  RegisterTest('Schematron.FunctionItems', TestFunctionItems);
  RegisterTest('Schematron.MapsArrays', TestMapsArrays);
  RegisterTest('Schematron.NamespaceAxis', TestNamespaceAxis);
  RegisterTest('Schematron.ContextErrors', TestContextErrors);
  RegisterTest('Schematron.CompilerDocuments', TestCompilerDocuments);
  RegisterTest('Schematron.Svrl', TestSvrl);
  RegisterTest('Schematron.SvrlToWriter', TestSvrlToWriter);
  RegisterTest('Schematron.VariablesAndContexts', TestVariablesAndContexts);
  RegisterTest('Schematron.LoadErrors', TestLoadErrors);
  RegisterTest('Schematron.StrictLoader', TestStrictLoader);
  RegisterTest('Schematron.CompilerSources', TestCompilerSources);
  RegisterTest('Schematron.CompilerRun', TestCompilerRun);
  RegisterTest('Schematron.RootedContexts', TestRootedContexts);
  RegisterTest('Schematron.CompilerErrors', TestCompilerErrors);
  RegisterTest('Schematron.CompilerOverride', TestCompilerOverride);
  RegisterTest('Schematron.Collapse', TestCollapse);
  RegisterTest('Schematron.Threads', TestThreads);
  RegisterTest('Schematron.MaxResults', TestMaxResults);
  RegisterTest('Schematron.ResultBytes', TestResultBytes);
  RegisterTest('Schematron.NodeIdentity', TestNodeIdentity);
  RegisterTest('Schematron.OwnErrorCode', TestOwnErrorCode);
  RegisterTest('Schematron.DocumentUri', TestDocumentUri);
  RegisterTest('Schematron.Memory', TestMemory);
  RegisterTest('Schematron.RulesProperty', TestRulesProperty);
end;

end.
