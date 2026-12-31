{ LandrixXml - dependency-free XML library for Delphi and Free Pascal.

  Copyright (c) 2026 Landrix Software
  Licensed under the MIT License. See the LICENSE file in the project root
  or https://opensource.org/licenses/MIT for the full license text.

  Tests for the XSLT processor: the cases in tests/data/xslt (expected
  output or error code from Saxon HE, tools/gen-xslt-testdata.py), byte by
  byte, plus the API. }

unit LandrixXmlTestXslt;

{$I LandrixXml.inc}

{$IFDEF LANDRIXXML_UNICODE}
  { DeleteFile: see LandrixXmlTestWriter }
  {$INLINE OFF}
{$ENDIF}

interface

procedure Register;

implementation

uses
  SysUtils,
  Classes,
  LandrixXmlBase,
  LandrixXmlXPathTree,
  LandrixXmlXPath,
  LandrixXmlXPathEval,
  LandrixXmlXslt,
  LandrixXmlXsltCompiler,
  LandrixXmlXPathSerialize,
  LandrixXmlTestFramework;

function U(const S: string): TLandrixXmlUtf8;
begin
  Result := LandrixXmlStringToUtf8(S);
end;

function DataFolder: string;
begin
  Result := IncludeTrailingPathDelimiter(RepositoryRoot) + 'tests' + PathDelim + 'data' + PathDelim + 'xslt' +
    PathDelim;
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

{ the parameters of a case (NAME.params, see tools/gen-xslt-testdata.py):
  one per line, NAME=VALUE (a string) or ?NAME=EXPR (an XPath
  expression), "static " before a static parameter; the static ones
  (Static) are set on Sheet, the others on T; the line "noevaluate"
  disables xsl:evaluate (AllowEvaluate False) }
procedure SetCaseParameters(const Name: string; Sheet: TLandrixXmlXsltStylesheet; T: TLandrixXmlXsltTransformer;
  Static: Boolean);
var
  Text, Line, Key: TLandrixXmlUtf8;
  I, J: Integer;
  IsStatic: Boolean;
begin
  if not FileExists(DataFolder + Name + '.params') then
    Exit;
  Text := FileBytes(DataFolder + Name + '.params') + #10;
  Line := '';
  for I := 1 to Length(Text) do
  begin
    if Text[I] = #13 then
      Continue;
    if Text[I] <> #10 then
    begin
      Line := Line + Copy(Text, I, 1);
      Continue;
    end;
    if (Line = 'noevaluate') and not Static then
      T.AllowEvaluate := False;
    IsStatic := Copy(Line, 1, 7) = 'static ';
    if IsStatic then
      Line := Copy(Line, 8, MaxInt);
    J := 1;
    while (J <= Length(Line)) and (Line[J] <> '=') do
      Inc(J);
    if J > Length(Line) then
      J := 0;
    if (Line <> '') and (J > 0) and (IsStatic = Static) then
    begin
      Key := Copy(Line, 1, J - 1);
      if Copy(Key, 1, 1) = '?' then
      begin
        if Static then
          Sheet.SetStaticParameterXPath(Copy(Key, 2, MaxInt), Copy(Line, J + 1, MaxInt))
        else
          T.SetParameterXPath(Copy(Key, 2, MaxInt), Copy(Line, J + 1, MaxInt));
      end
      else if Static then
        Sheet.SetStaticParameter(Key, Copy(Line, J + 1, MaxInt))
      else
        T.SetParameter(Key, Copy(Line, J + 1, MaxInt));
    end;
    Line := '';
  end;
end;

{ the library packages of a case (NAME.packages, see
  tools/gen-xslt-testdata.py: one file of the folder per line), nil
  without them }
function CasePackages(const Name: string): TLandrixXmlXsltPackageLibrary;
var
  Text, Line: TLandrixXmlUtf8;
  I: Integer;
begin
  Result := nil;
  if not FileExists(DataFolder + Name + '.packages') then
    Exit;
  Result := TLandrixXmlXsltPackageLibrary.Create;
  try
    Text := FileBytes(DataFolder + Name + '.packages') + #10;
    Line := '';
    for I := 1 to Length(Text) do
      if Text[I] = #10 then
      begin
        if Line <> '' then
          Result.AddPackageFile(DataFolder + LandrixXmlUtf8ToString(Line));
        Line := '';
      end
      else if Text[I] <> #13 then
        Line := Line + Copy(Text, I, 1);
  except
    Result.Free;
    raise;
  end;
end;

{ a name of NAME.invoke (an EQName with Q and the URI in braces, or a name in no namespace)
  in Clark notation }
function InvokeName(const S: TLandrixXmlUtf8): TLandrixXmlUtf8;
begin
  Result := S;
  if Copy(Result, 1, 2) = 'Q{' then
    Delete(Result, 1, 1);
end;

{ how a case starts (NAME.invoke, see tools/gen-xslt-testdata.py and
  tools/XsltInvokeOracle.java): set on T; whether the case runs without
  its source (nosource) }
function SetCaseInvocation(const Name: string; T: TLandrixXmlXsltTransformer): Boolean;
var
  Text, Line, Head, Rest, PName: TLandrixXmlUtf8;
  I: Integer;

  { the text before the first space of S (Head) and after it }
  function Split(const S: TLandrixXmlUtf8; out Head: TLandrixXmlUtf8): TLandrixXmlUtf8;
  var
    P: Integer;
  begin
    P := 1;
    while (P <= Length(S)) and (S[P] <> ' ') do
      Inc(P);
    Head := Copy(S, 1, P - 1);
    Result := Copy(S, P + 1, MaxInt);
  end;

begin
  Result := False;
  if not FileExists(DataFolder + Name + '.invoke') then
    Exit;
  Text := FileBytes(DataFolder + Name + '.invoke') + #10;
  Line := '';
  for I := 1 to Length(Text) do
  begin
    if Text[I] = #13 then
      Continue;
    if Text[I] <> #10 then
    begin
      Line := Line + Copy(Text, I, 1);
      Continue;
    end;
    Rest := Split(Line, Head);
    if Head = 'function' then
      T.InitialFunction := InvokeName(Rest)
    else if Head = 'arg' then
      T.AddFunctionArgumentXPath(Rest)
    else if Head = 'template' then
      T.InitialTemplate := InvokeName(Rest)
    else if Head = 'mode' then
      T.InitialMode := InvokeName(Rest)
    else if (Head = 'param') or (Head = 'tunnel') then
    begin
      Rest := Split(Rest, PName);
      T.SetInitialTemplateParameterXPath(InvokeName(PName), Rest, Head = 'tunnel');
    end
    else if Head = 'select' then
      T.SetInitialMatchSelectionXPath(Rest)
    else if Head = 'nosource' then
      Result := True
    else if Line <> '' then
      raise Exception.Create(Name + '.invoke: unknown directive ' + LandrixXmlUtf8ToString(Head));
    Line := '';
  end;
end;

{ the output of a case, or "error CODE" }
function RunCase(const Name: string): TLandrixXmlUtf8;
var
  Packages: TLandrixXmlXsltPackageLibrary;
  Sheet: TLandrixXmlXsltStylesheet;
  T: TLandrixXmlXsltTransformer;
  Source: TLandrixXmlXPathTree;
  Output: TMemoryStream;
  NoSource: Boolean;
begin
  Result := '';
  Packages := CasePackages(Name);
  Sheet := TLandrixXmlXsltStylesheet.Create;
  T := nil;
  Source := TLandrixXmlXPathTree.Create;
  Output := TMemoryStream.Create;
  try
    try
      SetCaseParameters(Name, Sheet, nil, True);
      Sheet.Packages := Packages;
      Sheet.LoadFromFile(DataFolder + Name + '.xsl');
      if FileExists(DataFolder + Name + '.xml') then
        Source.LoadFromFile(DataFolder + Name + '.xml')
      else
        Source.LoadFromUtf8(U('<doc/>'));
      T := TLandrixXmlXsltTransformer.Create(Sheet);
      { as Saxon writes the output to a file NAME.out (current-output-uri) }
      T.BaseOutputUri := U('file:///out/' + Name + '.out');
      { xsl:evaluate is allowed unless NAME.params says noevaluate }
      T.AllowEvaluate := True;
      SetCaseParameters(Name, Sheet, T, False);
      NoSource := SetCaseInvocation(Name, T);
      if NoSource then
        T.Transform(nil, Output)
      else
        T.Transform(Source, Output);
      SetLength(Result, Output.Size);
      if Output.Size > 0 then
        Move(Output.Memory^, Result[1], Integer(Output.Size));
    except
      on E: ELandrixXmlXPathError do
        Result := U('error ' + E.XPathCode);
    end;
  finally
    Output.Free;
    Source.Free;
    T.Free;
    Sheet.Free;
    Packages.Free;
  end;
end;

{ The cases of tests/data/xslt: NAME.xsl on NAME.xml (or <doc/>) with the
  parameters of NAME.params and the library packages of NAME.packages
  (base output URI file:///out/NAME.out), the
  result as Saxon gives it in NAME.out (or NAME.err, the error code); a
  case where this library deliberately differs from Saxon (a Saxon
  difference of the README) has its own result in NAME.ours ("error
  CODE" or the output), which must differ from Saxon's (as bytes and
  after the same trimming of an error); a NAME.ours without NAME.xsl is
  an error. }
procedure TestCases;
var
  SR: TSearchRec;
  Name: string;
  Expected, Ours, SaxonRaw: TLandrixXmlUtf8;
  Count: Integer;
begin
  Count := 0;
  if FindFirst(DataFolder + '*.ours', faAnyFile, SR) = 0 then
    try
      repeat
        Check((Copy(SR.Name, 1, 1) <> '_') and FileExists(DataFolder + ChangeFileExt(SR.Name, '.xsl')),
          SR.Name + ' belongs to a case');
      until FindNext(SR) <> 0;
    finally
      FindClose(SR);
    end;
  if FindFirst(DataFolder + '*.xsl', faAnyFile, SR) = 0 then
    try
      repeat
        if Copy(SR.Name, 1, 1) = '_' then
          Continue;
        Name := ChangeFileExt(SR.Name, '');
        { the expected output as bytes (a string would lose what the
          platform's code page has not) }
        if FileExists(DataFolder + Name + '.err') then
        begin
          SaxonRaw := FileBytes(DataFolder + Name + '.err');
          Expected := U('error ' + Trim(LandrixXmlUtf8ToString(SaxonRaw)));
        end
        else
        begin
          SaxonRaw := FileBytes(DataFolder + Name + '.out');
          Expected := SaxonRaw;
        end;
        if FileExists(DataFolder + Name + '.ours') then
        begin
          Ours := FileBytes(DataFolder + Name + '.ours');
          Check(Ours <> SaxonRaw, 'case ' + Name + ': NAME.ours differs from Saxon');
          if Copy(Ours, 1, 6) = 'error ' then
            Ours := U(Trim(LandrixXmlUtf8ToString(Ours)));
          if Copy(Expected, 1, 6) = 'error ' then
            Expected := U(Trim(LandrixXmlUtf8ToString(Expected)));
          Check(Ours <> Expected, 'case ' + Name + ': NAME.ours differs from Saxon after trimming');
          Expected := Ours;
        end;
        CheckEqualsUtf8(Expected, RunCase(Name), 'case ' + Name);
        Inc(Count);
      until FindNext(SR) <> 0;
    finally
      FindClose(SR);
    end;
  Check(Count > 0, 'cases found');
end;

{ Parameters of the three kinds, the initial template, TransformToTree,
  messages, errors with their position. }
procedure TestApi;
var
  Sheet: TLandrixXmlXsltStylesheet;
  T: TLandrixXmlXsltTransformer;
  Source, Param, Target: TLandrixXmlXPathTree;
  Raised: string;
  I: Integer;
begin
  Sheet := TLandrixXmlXsltStylesheet.Create;
  T := nil;
  Source := TLandrixXmlXPathTree.Create;
  Param := TLandrixXmlXPathTree.Create;
  Target := TLandrixXmlXPathTree.Create;
  try
    Sheet.LoadFromUtf8(U(
      '<xsl:stylesheet version="2.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"' +
      ' xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:n="urn:n" exclude-result-prefixes="xs n">' +
      '<xsl:param name="s"/><xsl:param name="i" as="xs:integer" select="0"/>' +
      '<xsl:param name="n:doc" required="yes"/><xsl:param name="x" select="()"/>' +
      '<xsl:output omit-xml-declaration="yes"/>' +
      '<xsl:template match="/"><r s="{$s}" i="{$i + 1}" d="{$n:doc/*/@v}" x="{$x}"/>' +
      '<xsl:message>m1</xsl:message></xsl:template>' +
      '<xsl:template name="start"><start/></xsl:template>' +
      '</xsl:stylesheet>'), U('urn:test'));
    CheckEquals(4, Sheet.ParameterCount, 'parameter count');
    CheckEqualsUtf8(U('{urn:n}doc'), Sheet.ParameterNames[2], 'a parameter name in Clark notation');
    Check(Sheet.ParameterRequired[2] and not Sheet.ParameterRequired[0], 'required');
    Raised := '';
    try
      Sheet.LoadFromUtf8(U('<x/>'), U(''));
    except
      on E: ELandrixXmlError do
        Raised := IntToStr(Ord(E.Code));
    end;
    CheckEqualsStr(IntToStr(Ord(xecInvalidOperation)), Raised, 'a second load');
    Source.LoadFromUtf8(U('<doc/>'));
    Param.LoadFromUtf8(U('<p v="tree"/>'));
    T := TLandrixXmlXsltTransformer.Create(Sheet);
    Raised := '';
    try
      T.TransformToUtf8(Source);
    except
      on E: ELandrixXmlXsltError do
        Raised := E.XPathCode;
    end;
    CheckEqualsStr('XTDE0050', Raised, 'a required parameter missing');
    T.SetParameter(U('s'), U('str'));
    T.SetParameter(U('i'), U('41'));
    T.SetParameterTree(U('{urn:n}doc'), Param);
    T.SetParameterXPath(U('x'), U('(1, 2) +'));
    Raised := '';
    try
      T.TransformToUtf8(Source);
    except
      on E: ELandrixXmlXPathError do
        Raised := E.XPathCode;
    end;
    CheckEqualsStr('XPST0003', Raised, 'a syntax error in an XPath parameter');
    T.SetParameterXPath(U('x'), U('(1, 2)'));
    CheckEqualsUtf8(U('<r s="str" i="42" d="tree" x="1 2"/>'), T.TransformToUtf8(Source), 'the parameters');
    CheckEquals(1, T.MessageCount, 'a message');
    CheckEqualsUtf8(U('m1'), T.Messages[0].TextUtf8, 'its text');
    T.TransformToTree(Source, Target);
    CheckEqualsUtf8(U('r'), Target.LocalNameUtf8(Target.DocumentElement), 'TransformToTree');
    Raised := '';
    try
      T.TransformToTree(Source, Source);
    except
      on E: ELandrixXmlError do
        Raised := E.Message;
    end;
    Check((Raised <> '') and (Source.DocumentElement > 0), 'the source as target: rejected, the source kept');
    T.InitialTemplate := U('start');
    CheckEqualsUtf8(U('<start/>'), T.TransformToUtf8(nil), 'an initial template without source');
    T.InitialTemplate := U('none');
    Raised := '';
    try
      T.TransformToUtf8(Source);
    except
      on E: ELandrixXmlXPathError do
        Raised := E.XPathCode;
    end;
    CheckEqualsStr('XTDE0040', Raised, 'an unknown initial template');
    T.InitialTemplate := '';
    T.SetOutputProperty(U('omit-xml-declaration'), U('no'));
    CheckEqualsUtf8(U('<?xml version="1.0" encoding="UTF-8"?><r s="str" i="42" d="tree" x="1 2"/>'),
      T.TransformToUtf8(Source), 'an output property set by the caller');
    Raised := '';
    try
      T.SetOutputProperty(U('parameter-document'), U('p.xml'));
    except
      on E: ELandrixXmlError do
        Raised := IntToStr(Ord(E.Code));
    end;
    CheckEqualsStr(IntToStr(Ord(xecUnsupported)), Raised, 'an output property the serializer does not do');
    Raised := '';
    try
      T.SetOutputProperty(U('colour'), U('red'));
    except
      on E: ELandrixXmlError do
        Raised := IntToStr(Ord(E.Code));
    end;
    CheckEqualsStr(IntToStr(Ord(xecInvalidArgument)), Raised, 'an output property XSLT does not define');
    { element names as Clark names, as the serializer reads them (separated
      by spaces; a namespace URI may hold spaces) }
    T.SetOutputProperty(U('suppress-indentation'), U(' {urn:a}x  y {urn:x a b}z '));
    T.SetOutputProperty(U('cdata-section-elements'), U(''));
    for I := 0 to 7 do
    begin
      Raised := '';
      try
        case I of
          0: T.SetOutputProperty(U('suppress-indentation'), U('1bad'));
          1: T.SetOutputProperty(U('suppress-indentation'), U('{urn:test'));
          2: T.SetOutputProperty(U('cdata-section-elements'), U('a p:x'));
          3: T.SetOutputProperty(U('cdata-section-elements'), U('Q{urn:a}x'));
          4: T.SetOutputProperty(U('cdata-section-elements'), U('{urn:a}'));
          5: T.SetOutputProperty(U('cdata-section-elements'), U('a'#9'b'));
          6: T.SetOutputProperty(U('cdata-section-elements'), U('{}z'));
        else
          T.SetOutputProperty(U('suppress-indentation'), U('{urn:{a}x'));
        end;
      except
        on E: ELandrixXmlError do
          Raised := IntToStr(Ord(E.Code));
      end;
      CheckEqualsStr(IntToStr(Ord(xecInvalidArgument)), Raised, 'not a Clark name (' + IntToStr(I) + ')');
    end;
  finally
    T.Free;
    Target.Free;
    Param.Free;
    Source.Free;
    Sheet.Free;
  end;
end;

{ The text of an xsl:message for a function item at its top: the name
  with its prefix as written or bound (fn:abs#1, f:x#1), function#N for
  an inline function, a space between adjacent items; a name outside the
  code page stays UTF-8. }
procedure TestFunctionItemMessages;
var
  Sheet: TLandrixXmlXsltStylesheet;
  T: TLandrixXmlXsltTransformer;
  Source: TLandrixXmlXPathTree;
  A: TLandrixXmlUtf8;
begin
  { U+6771 U+4EAC }
  A := Utf8Bytes([$E6, $9D, $B1, $E4, $BA, $AC]);
  Sheet := TLandrixXmlXsltStylesheet.Create;
  Source := TLandrixXmlXPathTree.Create;
  T := nil;
  try
    Sheet.LoadFromUtf8(U('<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"' +
      ' xmlns:f="urn:f" exclude-result-prefixes="f"><xsl:output omit-xml-declaration="yes"/>' +
      '<xsl:function name="f:x"><xsl:param name="a"/><xsl:sequence select="$a"/></xsl:function>' +
      '<xsl:function name="f:') + A + U('"><xsl:param name="a"/><xsl:sequence select="$a"/></xsl:function>' +
      '<xsl:template match="/"><xsl:message select="abs#1"/><xsl:message select="function($a, $b) { $a }"/>' +
      '<xsl:message select="f:x#1"/><xsl:message select="abs#1, f:x#1"/>' +
      '<xsl:message>a<xsl:sequence select="1, abs#1"/>b</xsl:message>' +
      '<xsl:message select="f:') + A + U('#1"/><r/></xsl:template></xsl:stylesheet>'), U(''));
    Source.LoadFromUtf8(U('<doc/>'));
    T := TLandrixXmlXsltTransformer.Create(Sheet);
    CheckEqualsUtf8(U('<r/>'), T.TransformToUtf8(Source), 'the result');
    CheckEquals(6, T.MessageCount, 'six messages');
    if T.MessageCount = 6 then
    begin
      CheckEqualsUtf8(U('fn:abs#1'), T.Messages[0].TextUtf8, 'a built-in function');
      CheckEqualsUtf8(U('function#2'), T.Messages[1].TextUtf8, 'an inline function');
      CheckEqualsUtf8(U('f:x#1'), T.Messages[2].TextUtf8, 'a stylesheet function');
      CheckEqualsUtf8(U('fn:abs#1 f:x#1'), T.Messages[3].TextUtf8, 'two adjacent items');
      CheckEqualsUtf8(U('a1 fn:abs#1b'), T.Messages[4].TextUtf8, 'among text and an atomic value');
      CheckEqualsUtf8(U('f:') + A + U('#1'), T.Messages[5].TextUtf8, 'a name outside the code page');
    end;
  finally
    T.Free;
    Source.Free;
    Sheet.Free;
  end;
end;

{ Maps and arrays through the API: an xsl:message writes an array as its
  members (flattened, as atomized), a map as map(*) (its type, as for a
  function item its name; the content of such a message is
  implementation-dependent); stylesheet parameters given as XPath
  expressions may be maps and arrays, checked against the declared type
  (XTTE0590). }
procedure TestMapArrayMessagesAndParameters;
const
  Sheet1 = '<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"' +
    ' xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:map="http://www.w3.org/2005/xpath-functions/map"' +
    ' xmlns:array="http://www.w3.org/2005/xpath-functions/array" exclude-result-prefixes="xs map array">' +
    '<xsl:output omit-xml-declaration="yes"/>' +
    '<xsl:param name="p" as="map(xs:string, xs:integer)" select="map{}"/>' +
    '<xsl:param name="q" as="array(*)" select="[]"/>' +
    '<xsl:template match="/"><xsl:message select="map{1: 2}"/><xsl:message select="[1, [2, 3]]"/>' +
    '<xsl:message select="''a'', [1, 2], map{}, [map{}]"/>' +
    '<r><xsl:value-of select="map:size($p), array:size($q), $p?a"/></r></xsl:template></xsl:stylesheet>';
var
  Sheet: TLandrixXmlXsltStylesheet;
  T: TLandrixXmlXsltTransformer;
  Source: TLandrixXmlXPathTree;
begin
  Sheet := TLandrixXmlXsltStylesheet.Create;
  Source := TLandrixXmlXPathTree.Create;
  T := nil;
  try
    Sheet.LoadFromUtf8(U(Sheet1), U('urn:test'));
    Source.LoadFromUtf8(U('<doc/>'));
    T := TLandrixXmlXsltTransformer.Create(Sheet);
    CheckEqualsUtf8(U('<r>0 0</r>'), T.TransformToUtf8(Source), 'the defaults');
    CheckEquals(3, T.MessageCount, 'three messages');
    if T.MessageCount = 3 then
    begin
      CheckEqualsUtf8(U('map(*)'), T.Messages[0].TextUtf8, 'a map');
      CheckEqualsUtf8(U('1 2 3'), T.Messages[1].TextUtf8, 'an array');
      CheckEqualsUtf8(U('a 1 2 map(*) map(*)'), T.Messages[2].TextUtf8, 'among other items');
    end;
    T.SetParameterXPath(U('p'), U('map{''a'': 3, ''b'': 4}'));
    T.SetParameterXPath(U('q'), U('[1, [2, 3]]'));
    CheckEqualsUtf8(U('<r>2 2 3</r>'), T.TransformToUtf8(Source), 'a map and an array as parameters');
    T.SetParameterXPath(U('p'), U('map{''a'': ''x''}'));
    try
      T.TransformToUtf8(Source);
      FailNotRaised('a map of another type');
    except
      on E: ELandrixXmlXPathError do
        CheckEqualsStr('XTTE0590', E.XPathCode, 'a map of another type');
    end;
    T.SetParameterXPath(U('p'), U('map{''a'': 1}'));
    T.SetParameterXPath(U('q'), U('map{}'));
    try
      T.TransformToUtf8(Source);
      FailNotRaised('a map for an array parameter');
    except
      on E: ELandrixXmlXPathError do
        CheckEqualsStr('XTTE0590', E.XPathCode, 'a map for an array parameter');
    end;
  finally
    T.Free;
    Source.Free;
    Sheet.Free;
  end;
end;

{ Function items do not outlive a run: the API hands out trees, text and
  messages only, so a function item reaches the host as text (a message)
  or not at all. Parameters given as XPath expressions may be function
  items (closures too); they are evaluated anew in each run, and two
  transformers of one stylesheet keep their own. A function item in a
  global variable is made again in each run, over that run's parameter. }
procedure TestFunctionItemLifetime;
const
  Sheet1 = '<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"' +
    ' xmlns:xs="http://www.w3.org/2001/XMLSchema" exclude-result-prefixes="xs">' +
    '<xsl:output omit-xml-declaration="yes"/>' +
    '<xsl:param name="f" as="function(xs:integer) as xs:integer" select="function($x) { $x }"/>' +
    '<xsl:param name="n" as="xs:integer" select="1"/>' +
    '<xsl:variable name="g" select="function($x) { $f($x) + $n }"/>' +
    '<xsl:template match="/"><xsl:message select="$g"/><r><xsl:value-of select="$g(10)"/></r></xsl:template>' +
    '</xsl:stylesheet>';
var
  Sheet: TLandrixXmlXsltStylesheet;
  T1, T2: TLandrixXmlXsltTransformer;
  Source: TLandrixXmlXPathTree;
begin
  Sheet := TLandrixXmlXsltStylesheet.Create;
  Source := TLandrixXmlXPathTree.Create;
  T1 := nil;
  T2 := nil;
  try
    Sheet.LoadFromUtf8(U(Sheet1), U('urn:test'));
    Source.LoadFromUtf8(U('<doc/>'));
    T1 := TLandrixXmlXsltTransformer.Create(Sheet);
    T2 := TLandrixXmlXsltTransformer.Create(Sheet);
    CheckEqualsUtf8(U('<r>11</r>'), T1.TransformToUtf8(Source), 'the defaults');
    CheckEquals(1, T1.MessageCount, 'a message');
    CheckEqualsUtf8(U('function#1'), T1.Messages[0].TextUtf8, 'a function item in a message');
    T1.SetParameterXPath(U('f'), U('let $k := 5 return function($x) { $x * $k }'));
    T2.SetParameterXPath(U('f'), U('abs#1'));
    T2.SetParameter(U('n'), U('3'));
    CheckEqualsUtf8(U('<r>51</r>'), T1.TransformToUtf8(Source), 'a closure as a parameter');
    CheckEqualsUtf8(U('<r>13</r>'), T2.TransformToUtf8(Source), 'a function reference as a parameter');
    CheckEqualsUtf8(U('<r>51</r>'), T1.TransformToUtf8(Source), 'the closure again in a second run');
    T1.SetParameter(U('n'), U('2'));
    CheckEqualsUtf8(U('<r>52</r>'), T1.TransformToUtf8(Source), 'the global closure over the new parameter');
    T2.Free;
    T2 := nil;
    CheckEqualsUtf8(U('<r>52</r>'), T1.TransformToUtf8(Source), 'after the other transformer is gone');
    T1.SetParameterXPath(U('f'), U('function($x) { $x }, 1'));
    try
      T1.TransformToUtf8(Source);
      FailNotRaised('a sequence for a function parameter');
    except
      on E: ELandrixXmlXPathError do
        CheckEqualsStr('XTTE0590', E.XPathCode, 'a sequence for a function parameter');
    end;
    T1.SetParameterXPath(U('f'), U('concat#2'));
    try
      T1.TransformToUtf8(Source);
      FailNotRaised('a function of another arity');
    except
      on E: ELandrixXmlXPathError do
        { function coercion: the arity is checked as in XPath }
        CheckEqualsStr('XPTY0004', E.XPathCode, 'a function of another arity');
    end;
  finally
    T2.Free;
    T1.Free;
    Source.Free;
    Sheet.Free;
  end;
end;

{ Without a source the globals have no context item; the text of a
  message is that of the document its content builds. }
procedure TestNoSource;
var
  Sheet: TLandrixXmlXsltStylesheet;
  T: TLandrixXmlXsltTransformer;
  Raised: string;
begin
  Sheet := TLandrixXmlXsltStylesheet.Create;
  T := nil;
  try
    Sheet.LoadFromUtf8(U(
      '<xsl:stylesheet version="2.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">' +
      '<xsl:output omit-xml-declaration="yes"/>' +
      '<xsl:variable name="g" select="name(/*)"/>' +
      '<xsl:template name="start"><xsl:message><xsl:sequence select="(1, 2)"/></xsl:message>' +
      '<r><xsl:value-of select="$g"/></r></xsl:template>' +
      '<xsl:template name="quiet"><r/></xsl:template>' +
      '<xsl:variable name="c" select="current()"/>' +
      '<xsl:template name="cur"><xsl:for-each select="1"><xsl:value-of select="$c"/></xsl:for-each></xsl:template>' +
      '</xsl:stylesheet>'), U('urn:test'));
    T := TLandrixXmlXsltTransformer.Create(Sheet);
    T.InitialTemplate := U('quiet');
    CheckEqualsUtf8(U('<r/>'), T.TransformToUtf8(nil), 'a global that is not used');
    T.InitialTemplate := U('start');
    Raised := '';
    try
      T.TransformToUtf8(nil);
    except
      on E: ELandrixXmlXPathError do
        Raised := E.XPathCode;
    end;
    CheckEqualsStr('XPDY0002', Raised, 'a global that uses the context without a source');
    CheckEquals(1, T.MessageCount, 'the message before');
    CheckEqualsUtf8(U('1 2'), T.Messages[0].TextUtf8, 'atomic values in a message');
    T.InitialTemplate := U('cur');
    Raised := '';
    try
      T.TransformToUtf8(nil);
    except
      on E: ELandrixXmlXPathError do
        Raised := E.XPathCode;
    end;
    CheckEqualsStr('XPDY0002', Raised, 'current() in a global without a source');
  finally
    T.Free;
    Sheet.Free;
  end;
end;

{ system-property(): the values that are this processor's, not Saxon's }
procedure TestSystemProperty;
var
  Sheet: TLandrixXmlXsltStylesheet;
  T: TLandrixXmlXsltTransformer;
begin
  Sheet := TLandrixXmlXsltStylesheet.Create;
  T := nil;
  try
    Sheet.LoadFromUtf8(U(
      '<xsl:stylesheet version="2.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"' +
      ' xmlns:x="http://www.w3.org/1999/XSL/Transform">' +
      '<xsl:output method="text"/>' +
      '<xsl:template name="main"><xsl:value-of separator="|" select="system-property(''xsl:version''),' +
      ' system-property(''x:vendor''), system-property(''xsl:vendor-url''),' +
      ' system-property(''xsl:product-name''), system-property(''xsl:product-version''),' +
      ' system-property(''xsl:supports-backwards-compatibility''), system-property(''xsl:is-schema-aware''),' +
      ' system-property(''xsl:supports-streaming''), system-property(''xsl:supports-namespace-axis''),' +
      ' system-property(''xsl:supports-higher-order-functions''), system-property(''xsl:xpath-version''),' +
      ' system-property(''xsl:xsd-version'')"/></xsl:template>' +
      '</xsl:stylesheet>'), U('urn:test'));
    T := TLandrixXmlXsltTransformer.Create(Sheet);
    T.InitialTemplate := U('main');
    CheckEqualsUtf8(U('3.0|Landrix Software|https://github.com/landrix/LandrixXML-for-Pascal|LandrixXML|' +
      LandrixXmlVersion + '|yes|no|no|yes|yes|3.1|1.1'), T.TransformToUtf8(nil), 'system-property()');
  finally
    T.Free;
    Sheet.Free;
  end;
end;

{ The functions of XSLT 3.0 (copy-of, snapshot, current-output-uri,
  available-system-properties, stream-available, the two-argument
  unparsed-entity functions) are reported by function-available();
  copy-of() is no function of a static expression (XSLT 3.0 9.7);
  available-system-properties() names the properties system-property()
  answers; current-output-uri() is the base output URI
  (absent without one) or the URI of xsl:result-document; copy-of() keeps
  its sequence in backwards compatible processing. }
procedure TestXslt30Functions;
const
  Text = '<xsl:stylesheet version="2.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">' +
    '<xsl:output method="text"/>' +
    '<xsl:template name="main"><xsl:value-of separator="|" select="function-available(''copy-of''),' +
    ' function-available(''snapshot'', 1), function-available(''current-output-uri''),' +
    ' function-available(''available-system-properties''), function-available(''stream-available''),' +
    ' function-available(''unparsed-entity-uri'', 2), function-available(''unparsed-entity-uri'', 1),' +
    ' function-available(''type-available''), count(available-system-properties()),' +
    ' string(current-output-uri())"/>' +
    '<xsl:text use-when="function-available(''copy-of'')">|static</xsl:text>' +
    '<xsl:result-document href="r.xml" method="text"><xsl:value-of select="current-output-uri()"/>' +
    '</xsl:result-document></xsl:template>' +
    '<xsl:template name="compat" version="1.0"><xsl:variable name="v"><a/><b/></xsl:variable>' +
    '<xsl:value-of select="count(copy-of($v/*))"/></xsl:template>' +
    '</xsl:stylesheet>';
var
  Sheet: TLandrixXmlXsltStylesheet;
  T: TLandrixXmlXsltTransformer;
  Doc: TLandrixXmlXsltResultDocument;
begin
  Sheet := TLandrixXmlXsltStylesheet.Create;
  T := nil;
  try
    Sheet.LoadFromUtf8(U(Text), U('urn:test'));
    T := TLandrixXmlXsltTransformer.Create(Sheet);
    T.InitialTemplate := U('main');
    T.BaseOutputUri := U('file:///out/main.txt');
    CheckEqualsUtf8(U('true|true|true|true|true|true|true|true|14|file:///out/main.txt'),
      T.TransformToUtf8(nil), 'function-available() and current-output-uri()');
    Doc := T.FindResultDocument(U('file:///out/r.xml'));
    Check(Doc <> nil, 'the result document');
    if Doc <> nil then
      CheckEqualsUtf8(U('file:///out/r.xml'), Doc.SerializeToUtf8, 'current-output-uri() in xsl:result-document');
    T.InitialTemplate := U('compat');
    CheckEqualsUtf8(U('2'), T.TransformToUtf8(nil), 'copy-of() in backwards compatible processing');
  finally
    T.Free;
    Sheet.Free;
  end;
  Sheet := TLandrixXmlXsltStylesheet.Create;
  T := nil;
  try
    Sheet.LoadFromUtf8(U('<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">' +
      '<xsl:output method="text"/><xsl:template name="main">' +
      '<xsl:value-of select="empty(current-output-uri()), copy-of#0 instance of function() as item(),' +
      ' snapshot#0 instance of function() as item(), copy-of#1 instance of function(item()*) as item()"/>' +
      '</xsl:template></xsl:stylesheet>'), U('urn:test'));
    T := TLandrixXmlXsltTransformer.Create(Sheet);
    T.InitialTemplate := U('main');
    CheckEqualsUtf8(U('true true true false'), T.TransformToUtf8(nil),
      'no base output URI: no current output URI; the signatures of copy-of() and snapshot()');
  finally
    T.Free;
    Sheet.Free;
  end;
end;

{ Static parameters: set on the stylesheet before loading, used when it
  is loaded (use-when, shadow attributes) and again in each run (a
  function item too); not settable on a transformer. }
procedure TestStaticParameters;
var
  Sheet: TLandrixXmlXsltStylesheet;
  T: TLandrixXmlXsltTransformer;
  Source: TLandrixXmlXPathTree;
  Raised: string;
const
  Text = '<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform" ' +
    'xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:n="urn:n" exclude-result-prefixes="xs n">' +
    '<xsl:output omit-xml-declaration="yes"/><xsl:param name="n:p" static="yes" select="''default''"/>' +
    '<xsl:param name="f" static="yes" select="function($x) { $x }"/>' +
    '<xsl:param name="i" static="yes" as="xs:integer" select="0"/>' +
    '<xsl:param name="r" select="''run''"/>' +
    '<xsl:template match="/"><r p="{$n:p}" f="{$f(1)}" i="{$i}" r="{$r}" _t="{$n:p}">' +
    '<xsl:value-of _select="''{$n:p}''"/><two xsl:use-when="$f(1) = 2"/></r></xsl:template>' +
    '</xsl:stylesheet>';
begin
  Sheet := TLandrixXmlXsltStylesheet.Create;
  Source := TLandrixXmlXPathTree.Create;
  T := nil;
  try
    Source.LoadFromUtf8(U('<doc/>'));
    Sheet.SetStaticParameter(U('{urn:n}p'), U('first'));
    Sheet.ClearStaticParameters;
    Sheet.SetStaticParameter(U('{urn:n}p'), U('given'));
    Sheet.SetStaticParameterXPath(U('f'), U('function($x) { $x * 2 }'));
    Sheet.SetStaticParameter(U('i'), U('7'));
    Sheet.SetStaticParameter(U('undeclared'), U('ignored'));
    Sheet.LoadFromUtf8(U(Text), U('urn:test'));
    CheckEquals(4, Sheet.ParameterCount, 'static parameters are parameters');
    Raised := '';
    try
      Sheet.SetStaticParameter(U('i'), U('8'));
    except
      on E: ELandrixXmlError do
        Raised := IntToStr(Ord(E.Code));
    end;
    CheckEqualsStr(IntToStr(Ord(xecInvalidOperation)), Raised, 'SetStaticParameter after loading');
    Raised := '';
    try
      Sheet.ClearStaticParameters;
    except
      on E: ELandrixXmlError do
        Raised := IntToStr(Ord(E.Code));
    end;
    CheckEqualsStr(IntToStr(Ord(xecInvalidOperation)), Raised, 'ClearStaticParameters after loading');
    T := TLandrixXmlXsltTransformer.Create(Sheet);
    Raised := '';
    try
      T.SetParameter(U('{urn:n}p'), U('x'));
    except
      on E: ELandrixXmlError do
        Raised := IntToStr(Ord(E.Code));
    end;
    CheckEqualsStr(IntToStr(Ord(xecInvalidArgument)), Raised, 'SetParameter on a static parameter');
    Raised := '';
    try
      T.SetParameterXPath(U('i'), U('1'));
    except
      on E: ELandrixXmlError do
        Raised := IntToStr(Ord(E.Code));
    end;
    CheckEqualsStr(IntToStr(Ord(xecInvalidArgument)), Raised, 'SetParameterXPath on a static parameter');
    Raised := '';
    try
      T.SetParameterTree(U('f'), Source);
    except
      on E: ELandrixXmlError do
        Raised := IntToStr(Ord(E.Code));
    end;
    CheckEqualsStr(IntToStr(Ord(xecInvalidArgument)), Raised, 'SetParameterTree on a static parameter');
    T.SetParameter(U('r'), U('set'));
    CheckEqualsUtf8(U('<r p="given" f="2" i="7" r="set" _t="given">given<two/></r>'), T.TransformToUtf8(Source),
      'the static parameters at load time and in the run');
    CheckEqualsUtf8(U('<r p="given" f="2" i="7" r="set" _t="given">given<two/></r>'), T.TransformToUtf8(Source),
      'a second run');
  finally
    T.Free;
    Sheet.Free;
    Source.Free;
  end;
  { a required static parameter without a value: XTDE0050 when loading }
  Sheet := TLandrixXmlXsltStylesheet.Create;
  try
    Raised := '';
    try
      Sheet.LoadFromUtf8(U('<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">' +
        '<xsl:param name="p" static="yes" required="yes"/></xsl:stylesheet>'), U(''));
    except
      on E: ELandrixXmlXsltError do
        Raised := E.XPathCode;
    end;
    CheckEqualsStr('XTDE0050', Raised, 'a required static parameter missing');
  finally
    Sheet.Free;
  end;
  { a static parameter overridden by a non-static one keeps a slot of its
    own for the static selects but is no parameter of the stylesheet }
  Sheet := TLandrixXmlXsltStylesheet.Create;
  try
    Sheet.LoadFromFile(DataFolder + 'static-shadowed.xsl');
    CheckEquals(2, Sheet.ParameterCount, 'a shadowed static parameter is not listed');
  finally
    Sheet.Free;
  end;
end;

{ The table of XSLT elements is in order (binary search), and
  element-available() reads it. }
procedure TestElementTable;
const
  Names: array[0..27] of string = ('accept', 'accumulator', 'accumulator-rule', 'analyze-string', 'assert', 'catch',
    'context-item', 'expose', 'fork', 'global-context-item', 'iterate', 'map', 'map-entry', 'matching-substring',
    'merge', 'merge-action', 'merge-key', 'merge-source', 'on-empty', 'on-non-empty', 'override', 'package',
    'source-document', 'try', 'use-package', 'where-populated', 'sequence', 'with-param');
var
  I: Integer;
begin
  CheckEqualsStr('', XsltElementTableError, 'element table');
  for I := Low(Names) to High(Names) do
    Check(XsltElementAvailable(U(Names[I]), False, False), Names[I]);
  Check(XsltElementAvailable(U('evaluate'), True, False), 'evaluate, allowed');
  Check(not XsltElementAvailable(U('evaluate'), False, False), 'evaluate, not allowed');
  Check(not XsltElementAvailable(U('import-schema'), True, False), 'import-schema');
  Check(not XsltElementAvailable(U('array'), True, False), 'array');
  Check(not XsltElementAvailable(U('no-such-element'), True, False), 'no-such-element');
  Check(not XsltElementAvailable(U(''), True, False), 'empty name');
end;

{ system-property('xsl:supports-dynamic-evaluation') and
  element-available('xsl:evaluate') follow AllowEvaluate when the
  stylesheet runs; in a static expression, evaluated before there is a
  transformer, they are yes and true (XSLT 3.0 10.4). }
procedure TestDynamicEvaluationProperty;
var
  Sheet: TLandrixXmlXsltStylesheet;
  T: TLandrixXmlXsltTransformer;
  Source: TLandrixXmlXPathTree;
begin
  Sheet := TLandrixXmlXsltStylesheet.Create;
  Source := TLandrixXmlXPathTree.Create;
  T := nil;
  try
    Sheet.LoadFromUtf8(U(
      '<xsl:stylesheet version="2.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">' +
      '<xsl:output omit-xml-declaration="yes"/>' +
      '<xsl:variable name="s" static="yes" select="system-property(''xsl:supports-dynamic-evaluation''), ' +
      'element-available(''xsl:evaluate''), function-available(''copy-of'')"/>' +
      '<xsl:template match="/"><r v="{system-property(''xsl:version'')}" s="{$s}" ' +
      'd="{system-property(''xsl:supports-dynamic-evaluation''), element-available(''xsl:evaluate'')}">' +
      '<u xsl:use-when="element-available(''xsl:evaluate'')"/></r></xsl:template>' +
      '</xsl:stylesheet>'), U('urn:test'));
    Source.LoadFromUtf8(U('<d/>'));
    T := TLandrixXmlXsltTransformer.Create(Sheet);
    CheckEqualsUtf8(U('<r v="3.0" s="yes true false" d="no false"><u/></r>'), T.TransformToUtf8(Source), 'not allowed');
    T.AllowEvaluate := True;
    CheckEqualsUtf8(U('<r v="3.0" s="yes true false" d="yes true"><u/></r>'), T.TransformToUtf8(Source), 'allowed');
  finally
    T.Free;
    Source.Free;
    Sheet.Free;
  end;
end;

{ An attribute in a message is its value (as Saxon prints it). }
procedure TestMessages;
var
  Sheet: TLandrixXmlXsltStylesheet;
  T: TLandrixXmlXsltTransformer;
  Source: TLandrixXmlXPathTree;
  Code: string;
begin
  Sheet := TLandrixXmlXsltStylesheet.Create;
  Source := TLandrixXmlXPathTree.Create;
  T := nil;
  try
    Sheet.LoadFromUtf8(U(
      '<xsl:stylesheet version="2.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">' +
      '<xsl:output omit-xml-declaration="yes"/>' +
      '<xsl:template match="/"><xsl:message select="/r/@id"/><xsl:message select="/r/@id, ''x''"/>' +
      '<xsl:message><xsl:attribute name="q">v</xsl:attribute></xsl:message>' +
      '<xsl:message select="number(''1''), error((), ''no value'')"/><ok/></xsl:template>' +
      '<xsl:template name="stop"><xsl:message terminate="yes" select="error((), ''no value'')"/></xsl:template>' +
      '</xsl:stylesheet>'), U('urn:test'));
    Source.LoadFromUtf8(U('<r id="7"/>'));
    T := TLandrixXmlXsltTransformer.Create(Sheet);
    CheckEqualsUtf8(U('<ok/>'), T.TransformToUtf8(Source), 'the result');
    CheckEquals(4, T.MessageCount, 'the messages');
    { an error in the content is the message (XSLT 3.0 23.1) }
    CheckEqualsUtf8(U('the content of xsl:message failed: FOER0000: no value'),
      Copy(T.Messages[3].TextUtf8, 1, 53), 'an error in the content');
    T.InitialTemplate := 'stop';
    Code := '';
    try
      T.TransformToUtf8(Source);
    except
      on E: ELandrixXmlXsltError do
        Code := E.XPathCode;
    end;
    CheckEqualsStr('XTMM9000', Code, 'an error in the content, terminate="yes"');
    T.InitialTemplate := '';
    T.TransformToUtf8(Source);
    CheckEqualsUtf8(U('7'), T.Messages[0].TextUtf8, 'an attribute');
    CheckEqualsUtf8(U('7x'), T.Messages[1].TextUtf8, 'an attribute and a string');
    CheckEqualsUtf8(U('v'), T.Messages[2].TextUtf8, 'an attribute made in the message');
  finally
    T.Free;
    Source.Free;
    Sheet.Free;
  end;
end;

{ xsl:try around xsl:result-document: a result document completed before
  the error is kept, the one that failed is dropped and its URI is free
  for the xsl:catch; the output of the failed xsl:try is dropped. }
procedure TestTryResultDocuments;
const
  Sheet1 = '<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">' +
    '<xsl:output omit-xml-declaration="yes"/><xsl:param name="zero" select="0"/>' +
    '<xsl:template match="/"><main><xsl:try><dropped/>' +
    '<xsl:result-document href="a.xml"><a/></xsl:result-document>' +
    '<xsl:result-document href="b.xml"><b><xsl:value-of select="1 div $zero"/></b></xsl:result-document>' +
    '<xsl:catch><caught/><xsl:result-document href="b.xml"><c/></xsl:result-document></xsl:catch>' +
    '</xsl:try></main></xsl:template></xsl:stylesheet>';
var
  Sheet: TLandrixXmlXsltStylesheet;
  T: TLandrixXmlXsltTransformer;
  Source: TLandrixXmlXPathTree;
  Doc: TLandrixXmlXsltResultDocument;
begin
  Sheet := TLandrixXmlXsltStylesheet.Create;
  Source := TLandrixXmlXPathTree.Create;
  T := nil;
  try
    Sheet.LoadFromUtf8(U(Sheet1), U('urn:test'));
    Source.LoadFromUtf8(U('<doc/>'));
    T := TLandrixXmlXsltTransformer.Create(Sheet);
    T.BaseOutputUri := U('file:///out/main.xml');
    CheckEqualsUtf8(U('<main><caught/></main>'), T.TransformToUtf8(Source), 'the principal result');
    CheckEquals(2, T.ResultDocumentCount, 'two result documents');
    Doc := T.FindResultDocument(U('file:///out/a.xml'));
    Check(Doc <> nil, 'the one completed before the error');
    Doc := T.FindResultDocument(U('file:///out/b.xml'));
    Check(Doc <> nil, 'the one of xsl:catch');
    if Doc <> nil then
      CheckEqualsUtf8(U('<c/>'), Doc.SerializeToUtf8, 'written by xsl:catch');
  finally
    T.Free;
    Source.Free;
    Sheet.Free;
  end;
end;

{ xsl:assert: nothing by default, XTMM9001 (or its error-code) with
  EnableAssertions, also when the test raises (but xsl:message
  terminate="yes" in a function the test calls keeps its own code); the
  message is recorded; a true test writes nothing. }
procedure TestAssertions;
const
  Sheet1 = '<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"' +
    ' xmlns:my="urn:my" exclude-result-prefixes="my">' +
    '<xsl:output omit-xml-declaration="yes"/><xsl:param name="p" select="1"/>' +
    '<xsl:function name="my:stop"><xsl:param name="v"/>' +
    '<xsl:if test="$v = 5"><xsl:message terminate="yes">five</xsl:message></xsl:if>' +
    '<xsl:sequence select="true()"/></xsl:function>' +
    '<xsl:template match="/"><r><xsl:assert test="my:stop($p)">stopped</xsl:assert>' +
    '<xsl:assert test="$p lt 4">one</xsl:assert>' +
    '<xsl:assert test="$p != 2" error-code="my:two" select="''two''"/>' +
    '<xsl:assert test="1 div ($p - 3) ne 0">three</xsl:assert></r></xsl:template></xsl:stylesheet>';
var
  Sheet: TLandrixXmlXsltStylesheet;
  T: TLandrixXmlXsltTransformer;
  Source: TLandrixXmlXPathTree;

  function Run(const P: string): string;
  begin
    Result := '';
    T.SetParameterXPath(U('p'), U(P));
    try
      Result := LandrixXmlUtf8ToString(T.TransformToUtf8(Source));
    except
      on E: ELandrixXmlXsltError do
        Result := E.XPathCode;
    end;
  end;

begin
  Sheet := TLandrixXmlXsltStylesheet.Create;
  Source := TLandrixXmlXPathTree.Create;
  T := nil;
  try
    Sheet.LoadFromUtf8(U(Sheet1), U('urn:test'));
    Source.LoadFromUtf8(U('<doc/>'));
    T := TLandrixXmlXsltTransformer.Create(Sheet);
    Check(not T.EnableAssertions, 'assertions are disabled by default');
    CheckEqualsStr('<r/>', Run('2'), 'disabled: nothing happens');
    CheckEquals(0, T.MessageCount, 'disabled: no message');
    T.EnableAssertions := True;
    CheckEqualsStr('XTMM9001', Run('4'), 'a false test');
    CheckEquals(1, T.MessageCount, 'the message of the failed assertion');
    if T.MessageCount = 1 then
    begin
      CheckEqualsUtf8(U('one'), T.Messages[0].TextUtf8, 'its text');
      Check(T.Messages[0].Terminate, 'it terminates');
    end;
    CheckEqualsStr('Q{urn:my}two', Run('2'), 'the error code of error-code (its EQName)');
    CheckEqualsStr('XTMM9001', Run('3'), 'a dynamic error in the test');
    CheckEqualsStr('XTMM9000', Run('5'), 'xsl:message terminate="yes" in a function the test calls');
    CheckEqualsStr('<r/>', Run('1'), 'every test true');
  finally
    T.Free;
    Source.Free;
    Sheet.Free;
  end;
end;

{ xsl:global-context-item: XTTE0590 for a source document of another
  type, XTDE3086 for use="required" without a source (an initial
  template); the initial template sees no context item with
  use="absent". }
procedure TestGlobalContextItem;
const
  Typed = '<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">' +
    '<xsl:output omit-xml-declaration="yes"/>' +
    '<xsl:global-context-item as="document-node(element(other))"/>' +
    '<xsl:template match="/"><r/></xsl:template></xsl:stylesheet>';
  Required = '<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">' +
    '<xsl:output omit-xml-declaration="yes"/>' +
    '<xsl:global-context-item use="required"/>' +
    '<xsl:template name="main"><r/></xsl:template></xsl:stylesheet>';
  Absent = '<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">' +
    '<xsl:output omit-xml-declaration="yes"/>' +
    '<xsl:global-context-item use="absent"/>' +
    '<xsl:template name="main"><xsl:try><r><xsl:value-of select="name(*)"/></r>' +
    '<xsl:catch errors="*:XPDY0002"><none/></xsl:catch></xsl:try></xsl:template></xsl:stylesheet>';
var
  Source: TLandrixXmlXPathTree;

  function Run(const Text: string; WithSource: Boolean; const Template: string): string;
  var
    Sheet: TLandrixXmlXsltStylesheet;
    T: TLandrixXmlXsltTransformer;
  begin
    Result := '';
    Sheet := TLandrixXmlXsltStylesheet.Create;
    T := nil;
    try
      Sheet.LoadFromUtf8(U(Text), U('urn:test'));
      T := TLandrixXmlXsltTransformer.Create(Sheet);
      T.InitialTemplate := U(Template);
      try
        if WithSource then
          Result := LandrixXmlUtf8ToString(T.TransformToUtf8(Source))
        else
          Result := LandrixXmlUtf8ToString(T.TransformToUtf8(nil));
      except
        on E: ELandrixXmlXsltError do
          Result := E.XPathCode;
      end;
    finally
      T.Free;
      Sheet.Free;
    end;
  end;

begin
  Source := TLandrixXmlXPathTree.Create;
  try
    Source.LoadFromUtf8(U('<doc/>'));
    CheckEqualsStr('XTTE0590', Run(Typed, True, ''), 'a source document of another type');
    CheckEqualsStr('XTDE3086', Run(Required, False, 'main'), 'required, no source');
    CheckEqualsStr('<r/>', Run(Required, True, 'main'), 'required, a source');
    CheckEqualsStr('<none/>', Run(Absent, True, 'main'), 'absent: the initial template has no focus');
  finally
    Source.Free;
  end;
end;

{ xsl:result-document: secondary results collected by the transformer
  (URIs resolved against BaseOutputUri), empty after an error; a relative
  href needs a base output URI. }
procedure TestResultDocuments;
const
  Sheet1 = '<xsl:stylesheet version="2.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">' +
    '<xsl:output omit-xml-declaration="yes"/><xsl:output name="t" method="text"/>' +
    '<xsl:param name="twice" select="false()"/>' +
    '<xsl:template match="/"><main/>' +
    '<xsl:result-document href="a.txt" format="t"><a>text</a></xsl:result-document>' +
    '<xsl:result-document href="sub/../b.xml" omit-xml-declaration="{''yes''}"><b/></xsl:result-document>' +
    '<xsl:if test="$twice"><xsl:result-document href="b.xml"><c/></xsl:result-document></xsl:if>' +
    '</xsl:template></xsl:stylesheet>';
var
  Sheet: TLandrixXmlXsltStylesheet;
  T: TLandrixXmlXsltTransformer;
  Source: TLandrixXmlXPathTree;
  Doc: TLandrixXmlXsltResultDocument;
  Code: string;
begin
  Sheet := TLandrixXmlXsltStylesheet.Create;
  Source := TLandrixXmlXPathTree.Create;
  T := nil;
  try
    Sheet.LoadFromUtf8(U(Sheet1), U('urn:test'));
    Source.LoadFromUtf8(U('<doc/>'));
    T := TLandrixXmlXsltTransformer.Create(Sheet);
    { no base output URI: a relative href is an error }
    Code := 'none';
    try
      T.TransformToUtf8(Source);
    except
      on E: ELandrixXmlXsltError do
        Code := E.XPathCode;
    end;
    CheckEqualsStr('FOER0000', Code, 'a relative href without a base output URI');
    CheckEquals(0, T.ResultDocumentCount, 'no results after an error');
    Code := 'none';
    try
      T.BaseOutputUri := U('out/main.xml');
    except
      on E: ELandrixXmlError do
        Code := IntToStr(Ord(E.Code));
    end;
    CheckEqualsStr(IntToStr(Ord(xecInvalidArgument)), Code, 'a relative base output URI');
    Code := 'none';
    try
      T.BaseOutputUri := U('C:\out\main.xml');
    except
      on E: ELandrixXmlError do
        Code := IntToStr(Ord(E.Code));
    end;
    CheckEqualsStr(IntToStr(Ord(xecInvalidArgument)), Code, 'a file name as the base output URI');
    T.BaseOutputUri := U('file:///out/main.xml');
    CheckEqualsUtf8(U('<main/>'), T.TransformToUtf8(Source), 'the principal result');
    CheckEquals(2, T.ResultDocumentCount, 'two result documents');
    CheckEqualsUtf8(U('file:///out/a.txt'), T.ResultDocuments[0].Uri, 'the first URI');
    CheckEqualsUtf8(U('text'), T.ResultDocuments[0].SerializeToUtf8, 'the named format');
    CheckEqualsUtf8(U('text'), T.ResultDocuments[0].OutputProperty(U('method')), 'its method');
    Doc := T.FindResultDocument(U('file:///out/b.xml'));
    Check(Doc <> nil, 'found by its URI');
    if Doc <> nil then
    begin
      CheckEqualsUtf8(U('<b/>'), Doc.SerializeToUtf8, 'a computed attribute');
      CheckEqualsUtf8(U('file:///out/b.xml'), Doc.Tree.BaseUri, 'the base URI of the tree');
    end;
    Check(T.FindResultDocument(U('file:///out/c.xml')) = nil, 'no such result');
    { two results with the same URI }
    T.SetParameterXPath(U('twice'), U('true()'));
    Code := 'none';
    try
      T.TransformToUtf8(Source);
    except
      on E: ELandrixXmlXsltError do
        Code := E.XPathCode;
    end;
    CheckEqualsStr('XTDE1490', Code, 'the same URI twice');
    CheckEquals(0, T.ResultDocumentCount, 'none kept after the error');
  finally
    T.Free;
    Source.Free;
    Sheet.Free;
  end;
end;

function Utf8Bytes(const Codes: array of Byte): TLandrixXmlUtf8; forward;

{ TransformToUtf8 and SerializeToUtf8 with the json or adaptive method and
  another encoding: UTF-8, nothing escaped or missing for the encoding;
  the stream has the encoding. }
procedure TestRawOutputEncoding;
const
  Head = '<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"><xsl:output method="';
  Body = '"/><xsl:template match="/"><xsl:sequence select="*"/>' +
    '<xsl:result-document href="b.txt" method="adaptive" encoding="US-ASCII"><xsl:sequence select="*"/>' +
    '</xsl:result-document></xsl:template></xsl:stylesheet>';
var
  Euro, Expected: TLandrixXmlUtf8;

  procedure Run(const Output, Source: string; const Principal, Document: TLandrixXmlUtf8);
  var
    Sheet: TLandrixXmlXsltStylesheet;
    T: TLandrixXmlXsltTransformer;
    Tree: TLandrixXmlXPathTree;
    Doc: TLandrixXmlXsltResultDocument;
    S: TMemoryStream;
    Bytes: TLandrixXmlUtf8;
  begin
    Sheet := TLandrixXmlXsltStylesheet.Create;
    Tree := TLandrixXmlXPathTree.Create;
    S := TMemoryStream.Create;
    T := nil;
    try
      Sheet.LoadFromUtf8(U(Head + Output + Body), U('urn:test'));
      Tree.LoadFromUtf8(U(Source));
      T := TLandrixXmlXsltTransformer.Create(Sheet);
      T.BaseOutputUri := U('file:///out/main.txt');
      CheckEqualsUtf8(Principal, T.TransformToUtf8(Tree), Output);
      Doc := T.FindResultDocument(U('file:///out/b.txt'));
      Check(Doc <> nil, 'the result document');
      if Doc <> nil then
      begin
        CheckEqualsUtf8(Document, Doc.SerializeToUtf8, 'the result document as UTF-8');
        Doc.Serialize(S);
        Bytes := '';
        SetLength(Bytes, Integer(S.Size));
        Move(S.Memory^, Bytes[1], Length(Bytes));
        CheckEqualsUtf8(U('<?xml version="1.0" encoding="US-ASCII"?><d>&#x20ac;</d>'), Bytes,
          'the result document in its encoding');
      end;
    finally
      T.Free;
      S.Free;
      Tree.Free;
      Sheet.Free;
    end;
  end;

begin
  Euro := Utf8Bytes([$E2, $82, $AC]);
  Expected := U('<?xml version="1.0" encoding="UTF-8"?><d>') + Euro + U('</d>');
  Run('adaptive" encoding="UTF-16', '<d>&#x20AC;</d>', Expected, Expected);
  Run('adaptive" encoding="US-ASCII', '<d>&#x20AC;</d>', Expected, Expected);
  Run('json" encoding="US-ASCII', '<d>&#x20AC;</d>', U('"<d>') + Euro + U('<\/d>"'), Expected);
end;

{ The json and adaptive output methods (XSLT 3.0) through the API: the
  serialization of the raw result by TransformToUtf8 (also with the method
  set by SetOutputProperty), the tree of TransformToTree, a secondary
  result document holding its serialization as text, item-separator with
  a method that builds a tree, build-tree="yes" with json rejected. }
procedure TestRawOutput;
const
  Json = '<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">' +
    '<xsl:output method="json"/>' +
    '<xsl:template match="/"><r/></xsl:template>' +
    '<xsl:template name="map"><xsl:map-entry key="''a''" select="1"/>' +
    '<xsl:result-document href="b.json" method="adaptive"><xsl:map-entry key="''b''" select="2"/>' +
    '<xsl:sequence select="''s''"/></xsl:result-document></xsl:template>' +
    '</xsl:stylesheet>';
  Xml = '<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">' +
    '<xsl:template match="/"><r/></xsl:template>' +
    '<xsl:template name="dupes"><xsl:result-document method="json"><xsl:map>' +
    '<xsl:map-entry key="1" select="1"/><xsl:map-entry key="''1''" select="2"/>' +
    '</xsl:map></xsl:result-document></xsl:template></xsl:stylesheet>';
  Items = '<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">' +
    '<xsl:template match="/"><xsl:sequence select="1 to 3"/></xsl:template>' +
    '<xsl:template name="rd"><xsl:result-document><xsl:sequence select="1 to 3"/>' +
    '</xsl:result-document></xsl:template></xsl:stylesheet>';
var
  Sheet, Sheet2, Sheet3: TLandrixXmlXsltStylesheet;
  T, T2, T3: TLandrixXmlXsltTransformer;
  Source, Target: TLandrixXmlXPathTree;
  Doc: TLandrixXmlXsltResultDocument;
  Code: string;
begin
  Sheet := TLandrixXmlXsltStylesheet.Create;
  Sheet2 := TLandrixXmlXsltStylesheet.Create;
  Sheet3 := TLandrixXmlXsltStylesheet.Create;
  Source := TLandrixXmlXPathTree.Create;
  Target := TLandrixXmlXPathTree.Create;
  T := nil;
  T2 := nil;
  T3 := nil;
  try
    Sheet.LoadFromUtf8(U(Json), U('urn:test'));
    Source.LoadFromUtf8(U('<doc/>'));
    T := TLandrixXmlXsltTransformer.Create(Sheet);
    { a node: a JSON string of its XML serialization }
    CheckEqualsUtf8(U('"<r\/>"'), T.TransformToUtf8(Source), 'json: a node');
    T.TransformToTree(Source, Target);
    CheckEqualsUtf8(U('r'), Target.LocalNameUtf8(Target.DocumentElement), 'json: TransformToTree builds the tree');
    T.BaseOutputUri := U('file:///out/main.json');
    T.InitialTemplate := U('map');
    CheckEqualsUtf8(U('{"a":1}'), T.TransformToUtf8(nil), 'json: a map of xsl:map-entry');
    Doc := T.FindResultDocument(U('file:///out/b.json'));
    Check(Doc <> nil, 'the adaptive result document');
    if Doc <> nil then
    begin
      CheckEqualsUtf8(U('map{"b":2}' + #10 + '"s"'), Doc.SerializeToUtf8, 'adaptive: its serialization');
      CheckEqualsUtf8(U('adaptive'), Doc.OutputProperty(U('method')), 'adaptive: its method');
      Check(Doc.Tree.Kind[Doc.Tree.FirstChild(0)] = xnkText, 'adaptive: the tree holds the text');
    end;
    Sheet2.LoadFromUtf8(U(Xml), U('urn:test2'));
    T2 := TLandrixXmlXsltTransformer.Create(Sheet2);
    T2.SetOutputProperty(U('method'), U('json'));
    CheckEqualsUtf8(U('"<r\/>"'), T2.TransformToUtf8(Source), 'json set by SetOutputProperty');
    T2.SetOutputProperty(U('method'), U('xml'));
    T2.SetOutputProperty(U('item-separator'), U('|'));
    CheckEqualsUtf8(U('<?xml version="1.0" encoding="UTF-8"?><r/>'), T2.TransformToUtf8(Source),
      'item-separator with the xml method');
    T2.SetOutputProperty(U('build-tree'), U('yes'));
    T2.SetOutputProperty(U('method'), U('json'));
    Code := 'none';
    try
      T2.TransformToUtf8(Source);
    except
      on E: ELandrixXmlError do
        Code := IntToStr(Ord(E.Code));
    end;
    CheckEqualsStr(IntToStr(Ord(xecUnsupported)), Code, 'build-tree="yes" with the json method');
    T2.ClearOutputProperties;
    T2.InitialTemplate := U('dupes');
    Code := 'none';
    try
      T2.TransformToUtf8(nil);
    except
      on E: ELandrixXmlXPathError do
        Code := E.XPathCode;
    end;
    CheckEqualsStr('SERE0022', Code, 'json result document: duplicate names');
    T2.SetOutputProperty(U('allow-duplicate-names'), U('yes'));
    CheckEqualsUtf8(U('{"1":1,"1":2}'), T2.TransformToUtf8(nil),
      'json result document: an output property set by the caller');
    { TransformToTree takes the caller's item-separator, for the implicit
      principal result and for one of xsl:result-document }
    Sheet3.LoadFromUtf8(U(Items), U('urn:test3'));
    T3 := TLandrixXmlXsltTransformer.Create(Sheet3);
    T3.SetOutputProperty(U('item-separator'), U('-'));
    T3.TransformToTree(Source, Target);
    CheckEqualsUtf8(U('1-2-3'), Target.StringValueUtf8(0), 'TransformToTree: item-separator set by the caller');
    T3.InitialTemplate := U('rd');
    T3.TransformToTree(Source, Target);
    CheckEqualsUtf8(U('1-2-3'), Target.StringValueUtf8(0),
      'TransformToTree: item-separator set by the caller, xsl:result-document');
  finally
    T3.Free;
    T2.Free;
    T.Free;
    Target.Free;
    Source.Free;
    Sheet3.Free;
    Sheet2.Free;
    Sheet.Free;
  end;
end;

{ xsl:analyze-string clears the current template rule (XSLT 2.0, 5.4.4;
  Saxon keeps it and applies the built-in rule to the string). }
procedure TestNextMatchInAnalyzeString;
var
  Sheet: TLandrixXmlXsltStylesheet;
  T: TLandrixXmlXsltTransformer;
  Source: TLandrixXmlXPathTree;
  Code: string;
begin
  Sheet := TLandrixXmlXsltStylesheet.Create;
  Source := TLandrixXmlXPathTree.Create;
  T := nil;
  try
    Sheet.LoadFromUtf8(U(
      '<xsl:stylesheet version="2.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">' +
      '<xsl:template match="/"><xsl:analyze-string select="''q''" regex="q">' +
      '<xsl:matching-substring><xsl:next-match/></xsl:matching-substring></xsl:analyze-string></xsl:template>' +
      '</xsl:stylesheet>'), U('urn:test'));
    Source.LoadFromUtf8(U('<r/>'));
    T := TLandrixXmlXsltTransformer.Create(Sheet);
    Code := 'none';
    try
      T.TransformToUtf8(Source);
    except
      on E: ELandrixXmlXsltError do
        Code := E.XPathCode;
    end;
    CheckEqualsStr('XTDE0560', Code, 'xsl:next-match in xsl:analyze-string');
  finally
    T.Free;
    Source.Free;
    Sheet.Free;
  end;
end;

{ A stylesheet without a base URI reads documents the resolver has under
  a relative or a single-letter scheme name, with document#1 (the empty
  base is left to the resolver) and doc(); a.txt and ../a.txt are two
  resources then (also when one of them is missing). }
procedure TestDocumentWithoutBase;
var
  Sheet: TLandrixXmlXsltStylesheet;
  T: TLandrixXmlXsltTransformer;
  Source: TLandrixXmlXPathTree;
  Resolver: TLandrixXmlXsltResolver;
begin
  Sheet := TLandrixXmlXsltStylesheet.Create;
  Source := TLandrixXmlXPathTree.Create;
  Resolver := TLandrixXmlXsltResolver.Create;
  T := nil;
  try
    Sheet.LoadFromUtf8(U(
      '<xsl:stylesheet version="2.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">' +
      '<xsl:output omit-xml-declaration="yes"/>' +
      '<xsl:template match="/"><r><xsl:value-of select="document(''codes.xml'')/c, document(''x:d'')/d, ' +
      'doc(''codes.xml'')/c, document(''../codes.xml'')/c, unparsed-text(''a.txt''), ' +
      'unparsed-text(''../a.txt''), unparsed-text-available(''../b.txt''), unparsed-text(''b.txt'')"/></r>' +
      '</xsl:template></xsl:stylesheet>'), U(''));
    Resolver.AddUtf8(U('codes.xml'), U('<c>1</c>'));
    Resolver.AddUtf8(U('../codes.xml'), U('<c>3</c>'));
    Resolver.AddUtf8(U('x:d'), U('<d>2</d>'));
    Resolver.AddUtf8(U('a.txt'), U('a'));
    Resolver.AddUtf8(U('../a.txt'), U('up'));
    Resolver.AddUtf8(U('b.txt'), U('b'));
    Source.LoadFromUtf8(U('<s/>'));
    T := TLandrixXmlXsltTransformer.Create(Sheet);
    T.Resolver := Resolver;
    CheckEqualsUtf8(U('<r>1 2 1 3 a up false b</r>'), T.TransformToUtf8(Source),
      'resolver documents without a base URI');
  finally
    T.Free;
    Resolver.Free;
    Source.Free;
    Sheet.Free;
  end;
end;

function Utf8Bytes(const Codes: array of Byte): TLandrixXmlUtf8;
var
  I: Integer;
begin
  Result := '';
  SetLength(Result, Length(Codes));
  for I := 0 to Integer(High(Codes)) do
    Result[I + 1] := AnsiChar(Codes[I]);
end;

{ xsl:key and for-each-group keep keys apart that the system code page
  cannot represent (Delphi 6-2007 and FPC on Windows converted them to
  '?' before): Cyrillic ab and vg. }
procedure TestKeysOutsideCodePage;
var
  Sheet: TLandrixXmlXsltStylesheet;
  T: TLandrixXmlXsltTransformer;
  Source: TLandrixXmlXPathTree;
begin
  Sheet := TLandrixXmlXsltStylesheet.Create;
  Source := TLandrixXmlXPathTree.Create;
  T := nil;
  try
    Sheet.LoadFromUtf8(U(
      '<xsl:stylesheet version="2.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">' +
      '<xsl:output omit-xml-declaration="yes"/><xsl:key name="k" match="i" use="@k"/>' +
      '<xsl:template match="/"><r><xsl:value-of select="key(''k'', string(r/i[1]/@k))"/>' +
      '<xsl:for-each-group select="r/i" group-by="@k"><g><xsl:value-of select="current-group()"/></g>' +
      '</xsl:for-each-group></r></xsl:template></xsl:stylesheet>'), U(''));
    Source.LoadFromUtf8(U('<r><i k="') + Utf8Bytes([$D0, $B0, $D0, $B1]) + U('">A</i><i k="') +
      Utf8Bytes([$D0, $B2, $D0, $B3]) + U('">B</i></r>'));
    T := TLandrixXmlXsltTransformer.Create(Sheet);
    CheckEqualsUtf8(U('<r>A<g>A</g><g>B</g></r>'), T.TransformToUtf8(Source), 'two keys, two groups');
  finally
    T.Free;
    Source.Free;
    Sheet.Free;
  end;
end;

{ names of templates, modes, global variables and decimal formats that the system code
  page cannot represent stay apart (Delphi 6-2007 made both '?' and
  reported XTSE0630 for the variables): Cyrillic ab and vg }
procedure TestNamesOutsideCodePage;
var
  Sheet: TLandrixXmlXsltStylesheet;
  T: TLandrixXmlXsltTransformer;
  Source: TLandrixXmlXPathTree;
  A, B: TLandrixXmlUtf8;
begin
  A := Utf8Bytes([$D0, $B0, $D0, $B1]);
  B := Utf8Bytes([$D0, $B2, $D0, $B3]);
  Sheet := TLandrixXmlXsltStylesheet.Create;
  Source := TLandrixXmlXPathTree.Create;
  T := nil;
  try
    Sheet.LoadFromUtf8(U('<xsl:stylesheet version="2.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">' +
      '<xsl:output omit-xml-declaration="yes"/><xsl:variable name="v') + A + U('" select="1"/>' +
      '<xsl:variable name="v') + B + U('" select="2"/><xsl:decimal-format name="f') + A +
      U('" decimal-separator="," grouping-separator="."/><xsl:decimal-format name="f') + B +
      U('" decimal-separator=";" pattern-separator="|"/>' +
      '<xsl:template match="/"><r>' +
      '<xsl:call-template name="t') + A + U('"/><xsl:call-template name="t') + B + U('"/>' +
      '<xsl:value-of select="$v') + A + U(', $v') + B + U('"/>' +
      '<xsl:value-of select="format-number(1.5, ''0,0'', ''f') + A + U(''')"/>' +
      '<xsl:value-of select="format-number(1.5, ''0;0'', ''f') + B + U(''')"/>' +
      '<xsl:apply-templates select="." mode="m') + A + U('"/><xsl:apply-templates select="." mode="m') + B +
      U('"/></r></xsl:template><xsl:template name="t') + A + U('">a</xsl:template>' +
      '<xsl:template name="t') + B + U('">b</xsl:template><xsl:template match="/" mode="m') + A +
      U('">c</xsl:template><xsl:template match="/" mode="m') + B + U('">d</xsl:template>' +
      '</xsl:stylesheet>'), U(''));
    Source.LoadFromUtf8(U('<doc/>'));
    T := TLandrixXmlXsltTransformer.Create(Sheet);
    CheckEqualsUtf8(U('<r>ab1 21,51;5cd</r>'), T.TransformToUtf8(Source), 'two names each');
  finally
    T.Free;
    Source.Free;
    Sheet.Free;
  end;
end;

function CompileCode(const Main, Imp: string): string; forward;

{ the code of compiling S, 'ok' if it compiles }
function CompileUtf8(const S: TLandrixXmlUtf8): string;
var
  Sheet: TLandrixXmlXsltStylesheet;
begin
  Sheet := TLandrixXmlXsltStylesheet.Create;
  try
    Result := 'ok';
    try
      Sheet.LoadFromUtf8(S, U(''));
    except
      on E: ELandrixXmlXPathError do
        Result := E.XPathCode;
    end;
  finally
    Sheet.Free;
  end;
end;

{ a name with a character that is no name character (NBSP) is a static
  error, as with Saxon (non-ASCII letters stay allowed) }
procedure TestNonNameCharacter;
var
  Sheet: TLandrixXmlXsltStylesheet;
  Code: string;
begin
  CheckEqualsStr('XTSE0020', CompileUtf8(U('<xsl:stylesheet version="2.0" ' +
    'xmlns:xsl="http://www.w3.org/1999/XSL/Transform"><xsl:decimal-format name="a') + Utf8Bytes([$C2, $A0]) +
    U('b"/></xsl:stylesheet>')), 'NBSP in a decimal format name');
  Sheet := TLandrixXmlXsltStylesheet.Create;
  try
    Code := 'ok';
    try
      Sheet.LoadFromUtf8(U('<xsl:stylesheet version="2.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">' +
        '<xsl:template name="a') + Utf8Bytes([$C2, $A0]) + U('b"/></xsl:stylesheet>'), U(''));
    except
      on E: ELandrixXmlXPathError do
        Code := E.XPathCode;
    end;
    CheckEqualsStr('XTSE0020', Code, 'NBSP in a template name');
    CheckEqualsStr('XTSE0020', CompileCode('<xsl:stylesheet version="2.0" ' +
      'xmlns:xsl="http://www.w3.org/1999/XSL/Transform"><xsl:template name="1p:t"/></xsl:stylesheet>', ''),
      'a malformed prefix before its lookup');
    CheckEqualsStr('XTSE0280', CompileCode('<xsl:stylesheet version="2.0" ' +
      'xmlns:xsl="http://www.w3.org/1999/XSL/Transform"><xsl:template name="p:t"/></xsl:stylesheet>', ''),
      'an undeclared prefix');
    CheckEqualsStr('ok', CompileCode('<xsl:stylesheet version="2.0" ' +
      'xmlns:xsl="http://www.w3.org/1999/XSL/Transform"><xsl:template match="/">' +
      '<xsl:apply-templates mode="#unnamed"/></xsl:template></xsl:stylesheet>', ''),
      'mode #unnamed in apply-templates');
  finally
    Sheet.Free;
  end;
end;

{ byte-order-mark: written for UTF-8 only, also by TransformToUtf8 (not
  when another encoding is asked for) }
procedure TestByteOrderMark;
const
  Sheet1 = '<xsl:stylesheet version="2.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">' +
    '<xsl:output omit-xml-declaration="yes" byte-order-mark="yes" encoding="%s"/>' +
    '<xsl:template name="main"><a/></xsl:template></xsl:stylesheet>';
  Encodings: array[0..2] of string = ('UTF-8', 'utf8', 'ISO-8859-1');
var
  Sheet: TLandrixXmlXsltStylesheet;
  T: TLandrixXmlXsltTransformer;
  I: Integer;
  Bom, Expected: TLandrixXmlUtf8;
  Stream: TMemoryStream;
  Code: string;
begin
  Bom := '';
  SetLength(Bom, 3);
  Bom[1] := AnsiChar($EF);
  Bom[2] := AnsiChar($BB);
  Bom[3] := AnsiChar($BF);
  for I := 0 to High(Encodings) do
  begin
    Expected := U('<a/>');
    if I < 2 then
      Expected := Bom + Expected;
    Sheet := TLandrixXmlXsltStylesheet.Create;
    T := nil;
    try
      Sheet.LoadFromUtf8(U(StringReplace(Sheet1, '%s', Encodings[I], [])), U('urn:case'));
      T := TLandrixXmlXsltTransformer.Create(Sheet);
      T.InitialTemplate := U('main');
      CheckEqualsUtf8(Expected, T.TransformToUtf8(nil), 'byte-order-mark: ' + Encodings[I]);
    finally
      T.Free;
      Sheet.Free;
    end;
  end;
  { an unsupported setting is rejected before the byte order mark }
  Sheet := TLandrixXmlXsltStylesheet.Create;
  T := nil;
  Stream := TMemoryStream.Create;
  try
    Sheet.LoadFromUtf8(U('<xsl:stylesheet version="2.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">' +
      '<xsl:output method="xml" version="1.1" byte-order-mark="yes"/>' +
      '<xsl:template name="main"><html/></xsl:template></xsl:stylesheet>'), U('urn:case'));
    T := TLandrixXmlXsltTransformer.Create(Sheet);
    T.InitialTemplate := U('main');
    Code := 'none';
    try
      T.Transform(nil, Stream);
    except
      on E: ELandrixXmlError do
        Code := IntToStr(Ord(E.Code));
    end;
    CheckEqualsStr(IntToStr(Ord(xecUnsupported)), Code, 'byte-order-mark: xml version 1.1');
    CheckEquals(0, Integer(Stream.Size), 'byte-order-mark: nothing written before the error');
    { HTML 4 asked for by the transformer }
    T.SetOutputProperty(U('method'), U('html'));
    T.SetOutputProperty(U('version'), U('4.0'));
    T.SetOutputProperty(U('byte-order-mark'), U('no'));
    CheckEqualsUtf8(U('<html></html>'), T.TransformToUtf8(nil), 'SetOutputProperty: HTML 4');
  finally
    Stream.Free;
    T.Free;
    Sheet.Free;
  end;
end;

{ disable-output-escaping where Saxon keeps it but this processor cannot
  (raw text in a node built in a sequence, also in a document node, a raw
  text item put into a temporary tree), and a
  computed lang of xsl:sort or xsl:merge-key without a table:
  xecUnsupported at run time, with the line }
procedure TestRawUnsupported;
const
  Head = '<xsl:stylesheet version="2.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform" xmlns:f="urn:f">' +
    '<xsl:function name="f:raw"><xsl:text disable-output-escaping="yes">&lt;c&gt;</xsl:text></xsl:function>' +
    '<xsl:function name="f:e" as="element()"><e><xsl:text disable-output-escaping="yes">&lt;e&gt;</xsl:text>' +
    '</e></xsl:function>'#10;
  Cases: array[0..5] of string = (
    { a computed lang whose order is not supported }
    '<xsl:param name="l" select="''fr''"/><xsl:template name="main"><xsl:for-each select="1 to 2">' +
      '<xsl:sort select="string(.)" lang="{$l}"/></xsl:for-each></xsl:template>',
    '<xsl:param name="l" select="''nb-NO''"/><xsl:template name="main"><xsl:merge><xsl:merge-source select="1">' +
      '<xsl:merge-key select="string(.)" lang="{$l}"/></xsl:merge-source><xsl:merge-action/></xsl:merge></xsl:template>',
    '<xsl:template name="main"><out><xsl:sequence select="f:e()"/></out></xsl:template>',
    '<xsl:function name="f:d"><xsl:document><xsl:text disable-output-escaping="yes">&lt;d&gt;</xsl:text>' +
      '</xsl:document></xsl:function><xsl:template name="main"><out><xsl:sequence select="f:d()"/></out></xsl:template>',
    '<xsl:function name="f:d"><xsl:for-each select="$d"><xsl:copy><xsl:text disable-output-escaping="yes">' +
      '&lt;d&gt;</xsl:text></xsl:copy></xsl:for-each></xsl:function>' +
      '<xsl:template name="main"><xsl:sequence select="f:d()"/></xsl:template>' +
      '<xsl:variable name="d"><r/></xsl:variable>',
    '<xsl:template name="main"><xsl:variable name="w"><xsl:sequence select="f:raw()"/></xsl:variable>' +
      '<out><xsl:sequence select="$w"/></out></xsl:template>');
var
  Sheet: TLandrixXmlXsltStylesheet;
  T: TLandrixXmlXsltTransformer;
  I: Integer;
  Code: string;
begin
  for I := 0 to High(Cases) do
  begin
    Sheet := TLandrixXmlXsltStylesheet.Create;
    T := nil;
    try
      Sheet.LoadFromUtf8(U(Head + Cases[I] + '</xsl:stylesheet>'), U('urn:case'));
      T := TLandrixXmlXsltTransformer.Create(Sheet);
      T.InitialTemplate := U('main');
      Code := 'none';
      try
        T.TransformToUtf8(nil);
      except
        on E: ELandrixXmlXsltError do
        begin
          Code := IntToStr(Ord(E.Code)) + ' ' + E.XPathCode;
          Check(E.Line > 0, 'the line: ' + Cases[I]);
        end;
      end;
      CheckEqualsStr(IntToStr(Ord(xecUnsupported)) + ' FOER0000', Code, 'unsupported: ' + Cases[I]);
    finally
      T.Free;
      Sheet.Free;
    end;
  end;
end;

{ Namespace nodes in a raw result: one of the source, one of a temporary
  tree the function leaves, one without a parent and a copy, also after the
  transformer and the stylesheet are freed }
procedure TestNamespaceNodesRaw;
const
  Xsl = '<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform" xmlns:f="urn:f">'#10 +
    '<xsl:function name="f:tree" as="node()*"><xsl:param name="n"/>' +
    '<xsl:variable name="t"><e><xsl:namespace name="t" select="concat(''urn:t'', $n)"/></e></xsl:variable>' +
    '<xsl:sequence select="$t/e/namespace::t"/></xsl:function>'#10 +
    '<xsl:function name="f:own" as="namespace-node()"><xsl:param name="n"/>' +
    '<xsl:variable name="t"><unused/></xsl:variable>' +
    '<xsl:namespace name="o" select="concat(''urn:o'', $n, count($t/*))"/></xsl:function>'#10 +
    '<xsl:template match="/"><xsl:sequence select="/*/namespace::p, f:tree(1), f:own(2), f:tree(3)"/>' +
    '<xsl:copy-of select="/*/namespace::p"/></xsl:template></xsl:stylesheet>';
  Want = 'p=urn:p<r>;t=urn:t1<e>;o=urn:o21;t=urn:t3<e>;p=urn:p;';
var
  Sheet: TLandrixXmlXsltStylesheet;
  T: TLandrixXmlXsltTransformer;
  Source: TLandrixXmlXPathTree;
  First, Second: TLandrixXmlXPathResult;

  function Text(R: TLandrixXmlXPathResult): string;
  var
    I, Local: Integer;
    Tree: TLandrixXmlXPathTree;
  begin
    Result := '';
    for I := 0 to R.Count - 1 do
    begin
      Check(R.IsNamespaceNode(I) and (R.NodeTree(I, Local) = nil), 'a namespace node');
      Result := Result + LandrixXmlUtf8ToString(R.NamespacePrefixUtf8(I)) + '=' +
        LandrixXmlUtf8ToString(R.NamespaceUriUtf8(I));
      Tree := R.NamespaceParent(I, Local);
      if Tree <> nil then
        Result := Result + '<' + LandrixXmlUtf8ToString(Tree.LocalNameUtf8(Local)) + '>';
      Result := Result + ';';
    end;
  end;

begin
  Sheet := TLandrixXmlXsltStylesheet.Create;
  Source := TLandrixXmlXPathTree.Create;
  T := nil;
  First := nil;
  Second := nil;
  try
    Sheet.LoadFromUtf8(U(Xsl), U('urn:test'));
    Source.LoadFromUtf8(U('<r xmlns:p="urn:p"/>'));
    T := TLandrixXmlXsltTransformer.Create(Sheet);
    First := T.TransformToRaw(Source);
    Second := T.TransformToRaw(Source);
    CheckEqualsStr(Want, Text(First), 'the first result');
    T.Free;
    T := nil;
    Sheet.Free;
    Sheet := nil;
    CheckEqualsStr(Want, Text(First), 'the first result, the transformer freed');
    First.Free;
    First := nil;
    CheckEqualsStr(Want, Text(Second), 'the second result, the first one freed');
  finally
    Second.Free;
    First.Free;
    T.Free;
    Source.Free;
    Sheet.Free;
  end;
end;

{ Number formats Saxon writes in a way this library does not follow:
  xecUnsupported when they run }
procedure TestNumberFormatUnsupported;
const
  Head = '<xsl:stylesheet version="2.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform" ' +
    'xmlns:xs="http://www.w3.org/2001/XMLSchema"><xsl:template name="main"><out>';
  Cases: array[0..4] of string = (
    '<xsl:value-of select="format-date(xs:date(''2013-09-23''), ''[Da,3]'')"/>',
    '<xsl:value-of select="format-date(xs:date(''2013-09-23''), ''[Da,3]'') = ''w'' and true()"/>',
    '<xsl:value-of select="format-date(xs:date(''2013-09-23''), ''[Dw,15]'')"/>',
    '<xsl:value-of select="format-date(xs:date(''2013-09-23''), ''[DWc]'')"/>',
    '<xsl:number value="3" format="&#x430;"/>');
var
  Sheet: TLandrixXmlXsltStylesheet;
  T: TLandrixXmlXsltTransformer;
  I: Integer;
  Code: string;
begin
  for I := 0 to High(Cases) do
  begin
    Sheet := TLandrixXmlXsltStylesheet.Create;
    T := nil;
    try
      Sheet.LoadFromUtf8(U(Head + Cases[I] + '</out></xsl:template></xsl:stylesheet>'), U('urn:case'));
      T := TLandrixXmlXsltTransformer.Create(Sheet);
      T.InitialTemplate := U('main');
      Code := 'none';
      try
        T.TransformToUtf8(nil);
      except
        on E: ELandrixXmlError do
          Code := IntToStr(Ord(E.Code));
      end;
      CheckEqualsStr(IntToStr(Ord(xecUnsupported)), Code, 'unsupported: ' + Cases[I]);
    finally
      T.Free;
      Sheet.Free;
    end;
  end;
end;

{ What the subset does not support is rejected when the stylesheet is
  loaded (xecUnsupported); errors name module and line. }
procedure TestRejected;
const
  Head = '<xsl:stylesheet version="2.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">';
  Cases: array[0..14] of string = (
    '<xsl:template match="/"><xsl:result-document method="json" build-tree="yes"/></xsl:template>',
    '<xsl:template match="/"><xsl:for-each select="1"><xsl:sort lang="fr"/></xsl:for-each></xsl:template>',
    '<xsl:key name="k" match="a" use="." collation="http://www.w3.org/2013/collation/UCA"/><xsl:template match="/"/>',
    '<xsl:template match="/"><xsl:merge><xsl:merge-source select="1"><xsl:merge-key select="." lang="fr"/>' +
    '</xsl:merge-source><xsl:merge-action/></xsl:merge></xsl:template>',
    '<xsl:import-schema namespace="urn:x"/><xsl:template match="/"/>',
    '<xsl:template match="/"><xsl:result-document validation="strict"/></xsl:template>',
    '<xsl:template match="/"><xsl:for-each select="1"><!--c--><xsl:sort lang="ru-RU" data-type="text"/></xsl:for-each></xsl:template>',
    '<xsl:output method="adaptive" build-tree="yes"/><xsl:template match="/"/>',
    '<xsl:template match="/"><r xsl:type="x"/></xsl:template>',
    { inherit-namespaces="no" in each spelling, on xsl:copy, xsl:element
      and a literal result element }
    '<xsl:template match="/"><xsl:copy select="/*" inherit-namespaces="no"/></xsl:template>',
    '<xsl:template match="/"><xsl:copy select="/*" inherit-namespaces="false"/></xsl:template>',
    '<xsl:template match="/"><xsl:copy inherit-namespaces=" 0 "/></xsl:template>',
    '<xsl:template match="/"><xsl:element name="e" inherit-namespaces="false"/></xsl:template>',
    '<xsl:template match="/"><r xsl:inherit-namespaces="0"/></xsl:template>',
    '<xsl:template match="/"><r xsl:inherit-namespaces="false"/></xsl:template>');
var
  Sheet: TLandrixXmlXsltStylesheet;
  I: Integer;
  Code: string;
begin
  for I := 0 to High(Cases) do
  begin
    Sheet := TLandrixXmlXsltStylesheet.Create;
    try
      Code := 'none';
      try
        Sheet.LoadFromUtf8(U(Head + Cases[I] + '</xsl:stylesheet>'), U('urn:case'));
      except
        on E: ELandrixXmlError do
          Code := IntToStr(Ord(E.Code));
      end;
      CheckEqualsStr(IntToStr(Ord(xecUnsupported)), Code, 'rejected: ' + Cases[I]);
    finally
      Sheet.Free;
    end;
  end;
  { the position of an error }
  Sheet := TLandrixXmlXsltStylesheet.Create;
  try
    Code := '';
    try
      Sheet.LoadFromUtf8(U(Head + #10 + '<xsl:template match="/">' + #10 + '  <xsl:value-of select="1 +"/>' + #10 +
        '</xsl:template></xsl:stylesheet>'), U('urn:module'));
    except
      on E: ELandrixXmlXsltError do
      begin
        Code := E.XPathCode;
        CheckEquals(3, E.Line, 'the line of the instruction');
        CheckEqualsUtf8(U('urn:module'), E.ModuleUri, 'the module');
        CheckEquals(Ord(xecXPath), Ord(E.Code), 'an XPath expression that does not compile');
      end;
    end;
    CheckEqualsStr('XPST0003', Code, 'a syntax error');
  finally
    Sheet.Free;
  end;
  { an output property the method does not go with: at the xsl:output
    that gave it }
  Sheet := TLandrixXmlXsltStylesheet.Create;
  try
    Code := '';
    try
      Sheet.LoadFromUtf8(U(Head + #10 + '<xsl:output method="json"/>' + #10 + '<xsl:output build-tree="yes"/>' +
        '<xsl:template match="/"/></xsl:stylesheet>'), U('urn:module'));
    except
      on E: ELandrixXmlXsltError do
      begin
        Code := IntToStr(Ord(E.Code));
        CheckEquals(3, E.Line, 'the line of the xsl:output');
        CheckEquals(1, E.Column, 'the column of the xsl:output');
        CheckEqualsUtf8(U('urn:module'), E.ModuleUri, 'the module of the xsl:output');
      end;
    end;
    CheckEqualsStr(IntToStr(Ord(xecUnsupported)), Code, 'build-tree="yes" with the json method');
  finally
    Sheet.Free;
  end;
end;

{ a tree built through the API has no depth limit: stripping and copying
  it (MaxStackBytes, or 10000 levels without a budget) and serializing a
  result (the default stack budget) raise FOER0000 (xecLimit) instead of
  overflowing the stack }
procedure TestDeepApiTree;
const
  Strip = '<xsl:stylesheet version="2.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">' +
    '<xsl:strip-space elements="*"/><xsl:template match="/"><r/></xsl:template></xsl:stylesheet>';
  CopyOf = '<xsl:stylesheet version="2.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">' +
    '<xsl:template match="/"><xsl:copy-of select="."/></xsl:template></xsl:stylesheet>';
var
  Source: TLandrixXmlXPathTree;
  I: Integer;

  function Outcome(E: ELandrixXmlError): string;
  begin
    if (E.Code = xecLimit) and (E is ELandrixXmlXPathError) and
      (ELandrixXmlXPathError(E).XPathCode = 'FOER0000') then
      Result := 'limit'
    else
      Result := E.Message;
  end;

  { the run into a tree (no serializer) }
  function Run(const Text: string; Budget: Integer): string;
  var
    Sheet: TLandrixXmlXsltStylesheet;
    T: TLandrixXmlXsltTransformer;
    Target: TLandrixXmlXPathTree;
  begin
    Sheet := TLandrixXmlXsltStylesheet.Create;
    T := nil;
    Target := TLandrixXmlXPathTree.Create;
    try
      Sheet.LoadFromUtf8(U(Text), U('urn:test'));
      T := TLandrixXmlXsltTransformer.Create(Sheet);
      T.MaxStackBytes := Budget;
      try
        T.TransformToTree(Source, Target);
        Result := 'ok';
      except
        on E: ELandrixXmlError do
          Result := Outcome(E);
      end;
    finally
      Target.Free;
      T.Free;
      Sheet.Free;
    end;
  end;

  function Serialize(const Method: string): string;
  var
    Props: TXPathOutputProperties;
    M: TMemoryStream;
  begin
    Props := TXPathOutputProperties.Create;
    M := TMemoryStream.Create;
    try
      Props.SetValue('method', U(Method));
      { no indentation: its spaces grow with the square of the depth }
      Props.SetValue('indent', 'no');
      try
        XPathSerialize(Source, Props, M, False);
        Result := 'ok';
      except
        on E: ELandrixXmlError do
          Result := Outcome(E);
      end;
    finally
      M.Free;
      Props.Free;
    end;
  end;

begin
  Source := TLandrixXmlXPathTree.Create;
  try
    Source.BeginBuild(True);
    for I := 1 to 100000 do
      Source.BuildStartElement('', '', 'e');
    for I := 1 to 100000 do
      Source.BuildEndElement;
    Source.EndBuild;
    CheckEqualsStr('limit', Run(Strip, 262144), 'stripping white space');
    CheckEqualsStr('limit', Run(CopyOf, 262144), 'copy-of');
{$IFNDEF MSWINDOWS}
    { without a budget only the 8 MB stack of the other platforms holds
      the 10000 levels }
    CheckEqualsStr('limit', Run(CopyOf, 0), 'copy-of without a budget');
{$ENDIF}
    CheckEqualsStr('limit', Serialize('xml'), 'serializing as XML');
    CheckEqualsStr('limit', Serialize('html'), 'serializing as HTML');
  finally
    Source.Free;
  end;
end;

{ MaxStackBytes of the transformer: recursive templates and functions
  against the stack budget (FOER0000, xecLimit); 0 turns it off. }
procedure TestStackBudget;
const
  Sheet1 = '<xsl:stylesheet version="2.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"' +
    ' xmlns:f="urn:f" xmlns:xs="http://www.w3.org/2001/XMLSchema" exclude-result-prefixes="f xs">' +
    '<xsl:output omit-xml-declaration="yes"/><xsl:param name="n" select="50" as="xs:integer"/>' +
    '<xsl:function name="f:down" as="xs:integer"><xsl:param name="k" as="xs:integer"/>' +
    '<xsl:sequence select="if ($k le 0) then 0 else f:down($k - 1) + 1"/></xsl:function>' +
    '<xsl:template match="/"><r><xsl:value-of select="f:down($n)"/>' +
    '<xsl:call-template name="t"><xsl:with-param name="k" select="$n"/></xsl:call-template></r></xsl:template>' +
    '<xsl:template name="t"><xsl:param name="k" as="xs:integer"/>' +
    '<xsl:if test="$k gt 0"><xsl:call-template name="t"><xsl:with-param name="k" select="$k - 1"/>' +
    '</xsl:call-template></xsl:if></xsl:template></xsl:stylesheet>';
var
  Sheet: TLandrixXmlXsltStylesheet;
  T: TLandrixXmlXsltTransformer;
  Source: TLandrixXmlXPathTree;
  Text: string;
  I: Integer;

  function Run: string;
  begin
    try
      Result := LandrixXmlUtf8ToString(T.TransformToUtf8(Source));
    except
      on E: ELandrixXmlXsltError do
        Result := E.XPathCode + ' ' + IntToStr(Ord(E.Code));
    end;
  end;

begin
  Sheet := TLandrixXmlXsltStylesheet.Create;
  Source := TLandrixXmlXPathTree.Create;
  T := nil;
  try
    Sheet.LoadFromUtf8(U(Sheet1), U('urn:test'));
    Source.LoadFromUtf8(U('<doc/>'));
    T := TLandrixXmlXsltTransformer.Create(Sheet);
    CheckEquals(LandrixXmlDefaultMaxStackBytes, T.MaxStackBytes, 'the default budget');
    T.SetParameterXPath(U('n'), U('50'));
    CheckEqualsStr('<r>50</r>', Run, '50 levels');
    T.MaxDepth := 100000;
    T.MaxTemplateDepth := 100000;
    T.MaxStackBytes := 16384;
    T.SetParameterXPath(U('n'), U('100000'));
    CheckEqualsStr('FOER0000 ' + IntToStr(Ord(xecLimit)), Run, 'functions beyond 16 KB of stack');
    T.MaxStackBytes := 1;
    T.SetParameterXPath(U('n'), U('2'));
    CheckEqualsStr('FOER0000 ' + IntToStr(Ord(xecLimit)), Run, 'a budget of one byte');
    T.MaxStackBytes := 0;
    CheckEqualsStr('<r>2</r>', Run, 'no budget');
    { global variables with a sequence constructor that need each other
      nest without a template or function call }
    T.Free;
    T := nil;
    Sheet.Free;
    Sheet := nil;
    Text := '<xsl:stylesheet version="2.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"' +
      ' xmlns:xs="http://www.w3.org/2001/XMLSchema" exclude-result-prefixes="xs">' +
      '<xsl:output omit-xml-declaration="yes"/><xsl:variable name="v100" select="1"/>';
    for I := 99 downto 0 do
      Text := Text + '<xsl:variable name="v' + IntToStr(I) + '" as="xs:integer"><xsl:sequence select="$v' +
        IntToStr(I + 1) + ' + 1"/></xsl:variable>';
    Text := Text + '<xsl:template match="/"><r><xsl:value-of select="$v0"/></r></xsl:template></xsl:stylesheet>';
    Sheet := TLandrixXmlXsltStylesheet.Create;
    Sheet.LoadFromUtf8(U(Text), U('urn:test'));
    T := TLandrixXmlXsltTransformer.Create(Sheet);
    CheckEqualsStr('<r>101</r>', Run, 'nested global variables');
    T.MaxStackBytes := 4096;
    CheckEqualsStr('FOER0000 ' + IntToStr(Ord(xecLimit)), Run, 'nested global variables beyond 4 KB of stack');
    { MaxDepth met in a stylesheet function, raised again with the
      instruction's position: still a limit, which "or" does not hide }
    T.Free;
    T := nil;
    Sheet.Free;
    Sheet := nil;
    Sheet := TLandrixXmlXsltStylesheet.Create;
    Sheet.LoadFromUtf8(U('<xsl:stylesheet version="2.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"' +
      ' xmlns:f="urn:f" exclude-result-prefixes="f"><xsl:output omit-xml-declaration="yes"/>' +
      '<xsl:function name="f:inner"><xsl:sequence select="1"/></xsl:function>' +
      '<xsl:function name="f:outer"><xsl:sequence select="f:inner()"/></xsl:function>' +
      '<xsl:template match="/"><r><xsl:value-of select="f:outer() or true()"/></r></xsl:template>' +
      '</xsl:stylesheet>'), U('urn:test'));
    T := TLandrixXmlXsltTransformer.Create(Sheet);
    CheckEqualsStr('<r>true</r>', Run, 'or: functions within MaxDepth');
    T.MaxDepth := 1;
    Text := Run;
    CheckEqualsStr('FOER0000', Copy(Text, 1, 8), 'or: MaxDepth in a stylesheet function (' + Text + ')');
    { the runtime's own MaxTemplateDepth (xecLimit): a limit too }
    T.MaxDepth := 500;
    T.MaxTemplateDepth := 1;
    CheckEqualsStr('FOER0000 ' + IntToStr(Ord(xecLimit)), Run, 'or: MaxTemplateDepth in a stylesheet function');
  finally
    T.Free;
    Source.Free;
    Sheet.Free;
  end;
end;

{ MaxDepth met while a value is matched against a nested map or array
  type of a declaration: the limit (FOER0000, xecLimit), not the type
  error of the declaration }
procedure TestMatchLimit;
const
  Head = '<xsl:stylesheet version="2.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"' +
    ' xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:f="urn:f" exclude-result-prefixes="xs f">' +
    '<xsl:output omit-xml-declaration="yes"/>';
  Typed = 'array(array(xs:integer))';
  Sheets: array[0..4] of string = (
    { a template parameter }
    '<xsl:template match="/"><r><xsl:call-template name="t"><xsl:with-param name="p" select="[[1]]"/>' +
    '</xsl:call-template></r></xsl:template><xsl:template name="t"><xsl:param name="p" as="' + Typed +
    '"/><xsl:value-of select="$p(1)(1)"/></xsl:template>',
    { a local variable }
    '<xsl:template match="/"><xsl:variable name="v" as="' + Typed + '" select="[[1]]"/>' +
    '<r><xsl:value-of select="$v(1)(1)"/></r></xsl:template>',
    { a global parameter }
    '<xsl:param name="g" as="' + Typed + '" select="[[1]]"/>' +
    '<xsl:template match="/"><r><xsl:value-of select="$g(1)(1)"/></r></xsl:template>',
    { a function result }
    '<xsl:function name="f:r" as="' + Typed + '"><xsl:sequence select="[[1]]"/></xsl:function>' +
    '<xsl:template match="/"><r><xsl:value-of select="f:r()(1)(1)"/></r></xsl:template>',
    { a template result }
    '<xsl:template match="/"><xsl:variable name="v"><xsl:call-template name="t"/></xsl:variable>' +
    '<r><xsl:value-of select="$v"/></r></xsl:template><xsl:template name="t" as="' + Typed + '">' +
    '<xsl:sequence select="[[1]]"/></xsl:template>');
var
  Sheet: TLandrixXmlXsltStylesheet;
  T: TLandrixXmlXsltTransformer;
  Source: TLandrixXmlXPathTree;
  I: Integer;

  function Run: string;
  begin
    try
      Result := LandrixXmlUtf8ToString(T.TransformToUtf8(Source));
    except
      on E: ELandrixXmlXPathError do
        Result := IntToStr(Ord(E.Code)) + ' ' + E.XPathCode;
    end;
  end;

begin
  Source := TLandrixXmlXPathTree.Create;
  try
    Source.LoadFromUtf8(U('<doc/>'));
    for I := Low(Sheets) to High(Sheets) do
    begin
      Sheet := TLandrixXmlXsltStylesheet.Create;
      T := nil;
      try
        Sheet.LoadFromUtf8(U(Head + Sheets[I] + '</xsl:stylesheet>'), U('urn:test'));
        T := TLandrixXmlXsltTransformer.Create(Sheet);
        CheckEqualsStr('<r>1</r>', Run, 'sheet ' + IntToStr(I) + ' within MaxDepth');
        T.MaxDepth := 1;
        CheckEqualsStr(IntToStr(Ord(xecLimit)) + ' FOER0000', Run,
          'sheet ' + IntToStr(I) + ': MaxDepth while matching');
      finally
        T.Free;
        Sheet.Free;
      end;
    end;
  finally
    Source.Free;
  end;
end;

{ The default stack budget (3/4 of the program's stack on Windows) against
  every kind of recursion, with MaxDepth and MaxTemplateDepth out of the
  way: each stops with FOER0000 (xecLimit) instead of overflowing the
  stack. And the budget of a 1 MB stack holds 200 function levels and 400
  template levels with a literal result element on every toolchain
  (Delphi Win64, where a level takes the most: about 240 and 550). Elsewhere there is no
  default budget, only the depth limits. }
procedure TestStackDefault;
const
  Head = '<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"' +
    ' xmlns:f="urn:f" xmlns:xs="http://www.w3.org/2001/XMLSchema" exclude-result-prefixes="f xs">' +
    '<xsl:output omit-xml-declaration="yes"/>';
  Down = '<xsl:function name="f:down" as="xs:integer"><xsl:param name="k" as="xs:integer"/>' +
    '<xsl:sequence select="if ($k le 0) then 0 else f:down($k - 1) + 1"/></xsl:function>';
  Tail = '<xsl:function name="f:tail" as="xs:integer"><xsl:param name="k" as="xs:integer"/>' +
    '<xsl:sequence select="if ($k le 0) then 0 else f:tail($k - 1)"/></xsl:function>';
  CallT = '<xsl:template name="t"><xsl:param name="k" as="xs:integer"/><xsl:if test="$k gt 0"><x>' +
    '<xsl:call-template name="t"><xsl:with-param name="k" select="$k - 1"/></xsl:call-template>' +
    '</x></xsl:if></xsl:template>';
  ApplyT = '<xsl:template match="/" mode="m"><xsl:param name="k" as="xs:integer"/><xsl:if test="$k gt 0">' +
    '<xsl:apply-templates select="." mode="m"><xsl:with-param name="k" select="$k - 1"/>' +
    '</xsl:apply-templates></xsl:if></xsl:template>';
  Mixed = '<xsl:function name="f:a"><xsl:param name="k" as="xs:integer"/><xsl:variable name="v">' +
    '<xsl:call-template name="b"><xsl:with-param name="k" select="$k"/></xsl:call-template></xsl:variable>' +
    '<xsl:sequence select="string($v)"/></xsl:function><xsl:template name="b">' +
    '<xsl:param name="k" as="xs:integer"/><xsl:value-of select="if ($k le 0) then 0 else f:a($k - 1)"/>' +
    '</xsl:template>';
  Pred = '<xsl:function name="f:p" as="xs:integer"><xsl:param name="k" as="xs:integer"/>' +
    '<xsl:sequence select="if ($k le 0) then 0 else count((1, 2)[f:p($k - 1) ge 0])"/></xsl:function>';
  SortKey = '<xsl:function name="f:s"><xsl:param name="k" as="xs:integer"/><xsl:choose>' +
    '<xsl:when test="$k le 0"><xsl:sequence select="0"/></xsl:when><xsl:otherwise>' +
    '<xsl:perform-sort select="(1, 2)"><xsl:sort select="f:s($k - 1)"/></xsl:perform-sort>' +
    '</xsl:otherwise></xsl:choose></xsl:function>';
  Group = '<xsl:function name="f:g"><xsl:param name="k" as="xs:integer"/><xsl:choose>' +
    '<xsl:when test="$k le 0"><xsl:sequence select="0"/></xsl:when><xsl:otherwise>' +
    '<xsl:for-each-group select="(1, 2)" group-by="f:g($k - 1)">' +
    '<xsl:sequence select="current-grouping-key()"/></xsl:for-each-group></xsl:otherwise></xsl:choose>' +
    '</xsl:function>';
  Avt = '<xsl:function name="f:v"><xsl:param name="k" as="xs:integer"/><xsl:variable name="e">' +
    '<x a="{if ($k le 0) then 0 else f:v($k - 1)}"/></xsl:variable><xsl:sequence select="string($e/x/@a)"/>' +
    '</xsl:function>';
  Build = '<xsl:function name="f:e"><xsl:param name="k" as="xs:integer"/><e><xsl:if test="$k gt 0">' +
    '<xsl:sequence select="f:e($k - 1)"/></xsl:if></e></xsl:function>';
  Analyze = '<xsl:function name="f:r"><xsl:param name="k" as="xs:integer"/><xsl:choose>' +
    '<xsl:when test="$k le 0"><xsl:sequence select="0"/></xsl:when><xsl:otherwise>' +
    '<xsl:analyze-string select="''a''" regex="a"><xsl:matching-substring>' +
    '<xsl:sequence select="f:r($k - 1)"/></xsl:matching-substring></xsl:analyze-string>' +
    '</xsl:otherwise></xsl:choose></xsl:function>';
  { a stylesheet function that recurses through function items: a
    function reference passed to a higher-order function and one called
    through a variable of a function type }
  HofDown = '<xsl:function name="f:h" as="xs:integer"><xsl:param name="k" as="xs:integer"/>' +
    '<xsl:variable name="g" as="function(xs:integer) as xs:integer" select="f:h#1"/>' +
    '<xsl:sequence select="if ($k le 0) then 0 else sum(for-each($k - 1, $g)) + 1"/></xsl:function>';
  Deep = '100000000';
  SelfApply = 'let $f := function($f, $k) { if ($k le 0) then 0 else $f($f, $k - 1) + 1 } return $f($f, ';
var
  Source: TLandrixXmlXPathTree;

  function Run(const Decl, Start: string; Unlimited: Boolean): string;
  var
    Sheet: TLandrixXmlXsltStylesheet;
    T: TLandrixXmlXsltTransformer;
  begin
    Sheet := TLandrixXmlXsltStylesheet.Create;
    T := nil;
    try
      Sheet.LoadFromUtf8(U(Head + Decl + '<xsl:template match="/"><r>' + Start + '</r></xsl:template>' +
        '</xsl:stylesheet>'), U('urn:test'));
      T := TLandrixXmlXsltTransformer.Create(Sheet);
      if Unlimited then
      begin
        T.MaxDepth := MaxInt;
        T.MaxTemplateDepth := MaxInt;
      end;
      try
        Result := LandrixXmlUtf8ToString(T.TransformToUtf8(Source));
      except
        on E: ELandrixXmlError do
          { the stack budget, not another limit }
          if (E.Code = xecLimit) and (E is ELandrixXmlXPathError) and
            (ELandrixXmlXPathError(E).XPathCode = 'FOER0000') and (Pos('bytes of stack', E.Message) > 0) then
            Result := 'limit'
          else
            Result := E.Message;
      end;
    finally
      T.Free;
      Sheet.Free;
    end;
  end;

  procedure Limit(const Decl, Start, What: string);
  begin
    CheckEqualsStr('limit', Run(Decl, Start, True), What);
  end;

begin
  Source := TLandrixXmlXPathTree.Create;
  try
    Source.LoadFromUtf8(U('<doc/>'));
    CheckEqualsStr('<r>200</r>', Run(Down, '<xsl:value-of select="f:down(200)"/>', False),
      '200 function levels with the defaults');
    CheckEqualsStr('<r>400</r>', Run(CallT, '<xsl:variable name="v"><xsl:call-template name="t">' +
      '<xsl:with-param name="k" select="400"/></xsl:call-template></xsl:variable>' +
      '<xsl:value-of select="count($v//x)"/>', False), '400 template levels with the defaults');
    CheckEqualsStr('<r>200</r>', Run('', '<xsl:value-of select="' + SelfApply + '200)"/>', False),
      '200 levels of an inline function with the defaults');
    { each level is a stylesheet function, for-each and a dynamic call:
      the built-in function call takes much more stack per level in a
      Delphi build (about 45 levels in 1 MB on Delphi 13 Win64) }
    CheckEqualsStr('<r>30</r>', Run(HofDown, '<xsl:value-of select="f:h(30)"/>', False),
      '30 levels of a function through function items with the defaults');
    if LandrixXmlDefaultMaxStackBytes > 0 then
    begin
      Limit(Down, '<xsl:value-of select="f:down(' + Deep + ')"/>', 'a function');
      Limit(Tail, '<xsl:value-of select="f:tail(' + Deep + ')"/>', 'a tail call');
      Limit(CallT, '<xsl:call-template name="t"><xsl:with-param name="k" select="' + Deep + '"/>' +
        '</xsl:call-template>', 'call-template');
      Limit(ApplyT, '<xsl:apply-templates select="." mode="m"><xsl:with-param name="k" select="' + Deep + '"/>' +
        '</xsl:apply-templates>', 'apply-templates');
      Limit(Mixed, '<xsl:value-of select="f:a(' + Deep + ')"/>', 'a function through a template');
      Limit(Pred, '<xsl:value-of select="f:p(' + Deep + ')"/>', 'a function in a predicate');
      Limit(SortKey, '<xsl:value-of select="f:s(' + Deep + ')"/>', 'a sort key');
      Limit(Group, '<xsl:value-of select="f:g(' + Deep + ')"/>', 'a grouping key');
      Limit(Avt, '<xsl:value-of select="f:v(' + Deep + ')"/>', 'an attribute value template');
      Limit(Build, '<xsl:value-of select="count(f:e(' + Deep + ')//*)"/>', 'a growing result tree');
      Limit(Analyze, '<xsl:value-of select="f:r(' + Deep + ')"/>', 'analyze-string');
      Limit('', '<xsl:value-of select="' + SelfApply + '100000)"/>', 'an inline function applied to itself');
      Limit(Down, '<xsl:value-of select="let $f := function($f, $k) { if ($k le 0) then 0 else f:down(1) + ' +
        '$f($f, $k - 1) } return $f($f, ' + Deep + ')"/>', 'an inline function and a stylesheet function');
      Limit(HofDown, '<xsl:value-of select="f:h(' + Deep + ')"/>', 'a function through function items');
    end;
  finally
    Source.Free;
  end;
end;

{ file: URIs of the default resolver: an empty host and localhost are the
  local machine; another host is no file (neither the local path without
  the host nor a UNC path), also when the host stands in the path: on
  Windows only a path on a drive is a file. }
procedure TestFileUris;
begin
  CheckEqualsStr('', LandrixXmlXsltUriToFileName('http://x/a.xsl'), 'not a file URI');
  {$IFDEF MSWINDOWS}
  CheckEqualsStr('D:\x\a b.xsl', LandrixXmlXsltUriToFileName('file:///D:/x/a%20b.xsl'), 'empty host');
  CheckEqualsStr('D:\x\a.xsl', LandrixXmlXsltUriToFileName('file://localhost/D:/x/a.xsl'), 'localhost');
  CheckEqualsStr('D:\x\a.xsl', LandrixXmlXsltUriToFileName('file:/D:/x/a.xsl'), 'no authority');
  CheckEqualsStr('', LandrixXmlXsltUriToFileName('file://server/share/rules.xsl'), 'other host');
  CheckEqualsStr('', LandrixXmlXsltUriToFileName('file:////server/share/rules.xsl'), 'host in the path');
  CheckEqualsStr('', LandrixXmlXsltUriToFileName('file://///server/share/rules.xsl'), 'host after five slashes');
  CheckEqualsStr('', LandrixXmlXsltUriToFileName('file:%5C%5Cserver%5Cshare%5Crules.xsl'), 'encoded backslashes');
  CheckEqualsStr('', LandrixXmlXsltUriToFileName('file:///%5C%5Cserver/share/rules.xsl'), 'backslashes after the root');
  CheckEqualsStr('', LandrixXmlXsltUriToFileName('file:/%2F%2Fserver/share/rules.xsl'), 'encoded slashes');
  CheckEqualsStr('', LandrixXmlXsltUriToFileName('file://localhost//server/share/rules.xsl'), 'host after localhost');
  CheckEqualsStr('', LandrixXmlXsltUriToFileName('file:////./pipe/x'), 'no drive, two separators');
  CheckEqualsStr('', LandrixXmlXsltUriToFileName('file:///%3F%3F/UNC/server/share/rules.xsl'), 'no drive, encoded');
  CheckEqualsStr('', LandrixXmlXsltUriToFileName('file:///x/a.xsl'), 'no drive');
  CheckEqualsStr('', LandrixXmlXsltUriToFileName('file:///D:a.xsl'), 'drive without a root');
  {$ELSE}
  CheckEqualsStr('/x/a.xsl', LandrixXmlXsltUriToFileName('file:///x/a.xsl'), 'empty host');
  CheckEqualsStr('/x/a.xsl', LandrixXmlXsltUriToFileName('file://LocalHost/x/a.xsl'), 'localhost');
  CheckEqualsStr('', LandrixXmlXsltUriToFileName('file://server/share/rules.xsl'), 'other host');
  {$ENDIF}
end;

{ Copying an element with many attributes (the duplicate check by hash)
  and many namespace declarations (sorted for the output). }
procedure TestManyAttributesCopy;
var
  Sheet: TLandrixXmlXsltStylesheet;
  T: TLandrixXmlXsltTransformer;
  Source: TLandrixXmlXPathTree;
  Xml, Expected, Output, Rest: TLandrixXmlUtf8;
  I: Integer;
begin
  Sheet := TLandrixXmlXsltStylesheet.Create;
  T := nil;
  Source := TLandrixXmlXPathTree.Create;
  try
    Sheet.LoadFromUtf8(U(
      '<xsl:stylesheet version="2.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">' +
      '<xsl:output omit-xml-declaration="yes"/>' +
      '<xsl:template match="/"><out><xsl:copy-of select="r/@*"/>' +
      '<xsl:attribute name="a5">x</xsl:attribute><xsl:attribute name="a39">y</xsl:attribute>' +
      '</out><xsl:copy-of select="r"/>' +
      '<dup><xsl:copy-of select="r/@*"/><xsl:attribute name="q:a5" namespace="urn:q">z</xsl:attribute></dup>' +
      '</xsl:template>' +
      '</xsl:stylesheet>'), U('urn:test'));
    Xml := U('<r');
    Expected := U('<out');
    for I := 0 to 39 do
    begin
      Xml := Xml + U(' a' + IntToStr(I) + '="' + IntToStr(I) + '"');
      if I = 5 then
        Expected := Expected + U(' a5="x"')
      else if I = 39 then
        Expected := Expected + U(' a39="y"')
      else
        Expected := Expected + U(' a' + IntToStr(I) + '="' + IntToStr(I) + '"');
    end;
    for I := 0 to 39 do
      Xml := Xml + U(' xmlns:p' + IntToStr(I) + '="u' + IntToStr(I) + '"');
    Xml := Xml + U('/>');
    Source.LoadFromUtf8(Xml);
    T := TLandrixXmlXsltTransformer.Create(Sheet);
    Output := T.TransformToUtf8(Source);
    CheckEqualsUtf8(Expected + U('/>'), Copy(Output, 1, Length(Expected) + 2),
      'replaced attributes keep their place');
    { the copy of r: every declaration (sorted) and every attribute }
    Rest := Copy(Output, Length(Expected) + 3, MaxInt);
    Rest := Copy(Rest, 1, Pos(U('<dup'), Rest) - 1);
    for I := 0 to 39 do
    begin
      Check(Pos(U(' xmlns:p' + IntToStr(I) + '="u' + IntToStr(I) + '"'), Rest) > 0,
        'declaration p' + IntToStr(I) + ' on the copy of r');
      Check(Pos(U(' a' + IntToStr(I) + '="' + IntToStr(I) + '"'), Rest) > 0,
        'attribute a' + IntToStr(I) + ' on the copy of r');
    end;
    Check(Pos(U('xmlns:p1="u1"'), Rest) < Pos(U('xmlns:p10="u10"'), Rest), 'p1 before p10');
    Check(Pos(U('xmlns:p10="u10"'), Rest) < Pos(U('xmlns:p2="u2"'), Rest), 'p10 before p2');
    Check(Pos(U('xmlns:p39="u39"'), Rest) < Pos(U('xmlns:p4="u4"'), Rest), 'p39 before p4');
    { the same local name in another namespace is another attribute }
    Rest := Copy(Output, Pos(U('<dup'), Output), MaxInt);
    Check(Pos(U(' a5="5"'), Rest) > 0, 'a5 kept next to q:a5');
    Check(Pos(U(' q:a5="z"'), Rest) > 0, 'q:a5 added');
  finally
    T.Free;
    Source.Free;
    Sheet.Free;
  end;
end;

const
  ReviewHead = '<xsl:stylesheet version="2.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"' +
    ' xmlns:xs="http://www.w3.org/2001/XMLSchema" exclude-result-prefixes="xs">' +
    '<xsl:output omit-xml-declaration="yes"/>' +
    '<xsl:key name="g" match="s" use="count(current-group())"/>' +
    '<xsl:key name="d" match="s" use="(xs:dayTimeDuration(''P1D''), xs:dayTimeDuration(''P2D''))"/>' +
    '<xsl:key name="i" match="s" use="xs:integer(''9007199254740993'')"/>';

{ The output of the template body Body on <s/> (a stylesheet at
  file:///s/t.xsl, documents a.xml and b.xml beside it, gone.xml an alias
  of a file that is not there), or the error code. }
type
  { a stream whose Read fails (-1, it is empty) }
  TFailingReadStream = class(TMemoryStream)
  public
    function Read(var Buffer; Count: Longint): Longint; override;
  end;

  { the resolver of the review cases: broken.txt is a stream that fails
    (./broken.txt the same URI with "ok"), counter.txt and ./counter.txt
    the number of times either was resolved (one URI), flaky.txt is there
    the first time only; twin.txt and ./twin.txt are two URIs, p.xml is
    not well-formed (./p.xml the same URI, well-formed), anon1 and anon2
    (.txt, .xml) come with an empty URI }
  TReviewResolver = class(TLandrixXmlXsltResolver)
  private
    FCounter, FFlaky: Integer;
  public
    function Resolve(Kind: TLandrixXmlXsltResourceKind; const BaseUri, Href: TLandrixXmlUtf8;
      out Uri: TLandrixXmlUtf8; out Content: TStream): Boolean; override;
  end;

function TFailingReadStream.Read(var Buffer; Count: Longint): Longint;
begin
  { empty: -1 instead of 0 }
  Result := inherited Read(Buffer, Count);
  if Result = 0 then
    Result := -1;
end;

function TReviewResolver.Resolve(Kind: TLandrixXmlXsltResourceKind; const BaseUri, Href: TLandrixXmlUtf8;
  out Uri: TLandrixXmlUtf8; out Content: TStream): Boolean;

  function Fixed(const AUri, AText: string): Boolean;
  var
    T: TLandrixXmlUtf8;
  begin
    Uri := U(AUri);
    T := U(AText);
    Content := TMemoryStream.Create;
    Content.Write(PAnsiChar(T)^, Length(T));
    Content.Position := 0;
    Result := True;
  end;

var
  S: TLandrixXmlUtf8;
  H: string;
begin
  H := LandrixXmlUtf8ToString(Href);
  if H = 'broken.txt' then
  begin
    Uri := Href;
    Content := TFailingReadStream.Create;
    Result := True;
  end
  else if H = './broken.txt' then
    Result := Fixed('broken.txt', 'ok')
  else if H = 'twin.txt' then
    Result := Fixed('file:///s/twin-1.txt', 'one')
  else if H = './twin.txt' then
    Result := Fixed('file:///s/twin-2.txt', 'two')
  else if H = 'p.xml' then
    Result := Fixed('file:///s/p.xml', '<p')
  else if H = './p.xml' then
    Result := Fixed('file:///s/p.xml', '<p/>')
  else if H = 'anon1.txt' then
    Result := Fixed('', 'A')
  else if H = 'anon2.txt' then
    Result := Fixed('', 'B')
  else if H = 'anon1.xml' then
    Result := Fixed('', '<a1/>')
  else if H = 'anon2.xml' then
    Result := Fixed('', '<a2/>')
  else if (H = 'counter.txt') or (H = './counter.txt') or (H = 'flaky.txt') and (FFlaky = 0) then
  begin
    if H = './counter.txt' then
      Uri := U('file:///s/counter.txt')
    else
      Uri := U('file:///s/') + Href;
    if H = 'flaky.txt' then
    begin
      Inc(FFlaky);
      S := U('f');
    end
    else
    begin
      Inc(FCounter);
      S := U(IntToStr(FCounter));
    end;
    Content := TMemoryStream.Create;
    Content.Write(PAnsiChar(S)^, Length(S));
    Content.Position := 0;
    Result := True;
  end
  else if LandrixXmlUtf8ToString(Href) = 'flaky.txt' then
  begin
    Uri := U('file:///s/flaky.txt');
    Content := nil;
    Result := False;
  end
  else
    Result := inherited Resolve(Kind, BaseUri, Href, Uri, Content);
end;

function RunReviewSheet(const Body: string): string;
var
  Sheet: TLandrixXmlXsltStylesheet;
  T: TLandrixXmlXsltTransformer;
  Source: TLandrixXmlXPathTree;
  Resolver: TLandrixXmlXsltResolver;
begin
  Sheet := TLandrixXmlXsltStylesheet.Create;
  Source := TLandrixXmlXPathTree.Create;
  Resolver := TReviewResolver.Create;
  T := nil;
  try
    try
      Sheet.LoadFromUtf8(U(ReviewHead + '<xsl:template match="/"><r>' + Body +
        '</r></xsl:template></xsl:stylesheet>'), U('file:///s/t.xsl'));
      Resolver.AddUtf8(U('file:///s/a.xml'), U('<a/>'));
      Resolver.AddUtf8(U('file:///s/b.xml'), U('<b/>'));
      Resolver.AddFile(U('file:///s/gone.xml'), DataFolder + 'no-such-file.xml');
      Resolver.AddUtf8(U('file:///s/q.txt?v=2'), U('query'));
      Resolver.AddUtf8(U('file:///s/%gg'), U('x'));
      Resolver.AddUtf8(U('r.txt'), U('raw'));
      Resolver.AddUtf8(U('r.xml'), U('<raw/>'));
      Source.LoadFromUtf8(U('<s/>'));
      T := TLandrixXmlXsltTransformer.Create(Sheet);
      T.Resolver := Resolver;
      Result := LandrixXmlUtf8ToString(T.TransformToUtf8(Source));
    except
      on E: ELandrixXmlXPathError do
        Result := E.XPathCode;
    end;
  finally
    T.Free;
    Resolver.Free;
    Source.Free;
    Sheet.Free;
  end;
end;

{ xsl:try (XSLT 3.0 8.3): an error in the content of an element built in
  it is caught, one of adding its result to the element around it comes
  after it; xsl:next-iteration in it changes all parameters or none. }
procedure TestTryContent;
const
  Fallback = '<xsl:catch><fallback/></xsl:catch></xsl:try>';
  Name = '<xsl:attribute name="a">1</xsl:attribute>';

  function Tried(const Body: string): string;
  begin
    Result := RunReviewSheet('<xsl:try>' + Body + Fallback);
  end;

begin
  CheckEqualsStr('<r><fallback/></r>', Tried('<x>text' + Name + '</x>'), 'an attribute after text');
  CheckEqualsStr('<r><fallback/></r>', Tried('<x><y/>' + Name + '</x>'), 'an attribute after an element');
  CheckEqualsStr('<r><fallback/></r>', Tried('<x><xsl:sequence select="1, /"/>' + Name + '</x>'),
    'an attribute after an atomic value');
  CheckEqualsStr('<r><fallback/></r>', Tried('<xsl:variable name="v"><b c="1"/></xsl:variable>' +
    '<x>text<xsl:copy-of select="$v/b/@c"/></x>'), 'a copied attribute after text');
  CheckEqualsStr('<r><fallback/></r>', Tried('<x><xsl:sequence select="map{}"/></x>'), 'a map in an element');
  CheckEqualsStr('<r><fallback/></r>', Tried('<x><xsl:sequence select="[1, map{}]"/></x>'),
    'a map in an array in an element');
  CheckEqualsStr('<r><fallback/></r>', Tried('<x><xsl:namespace name="p" select="''urn:1''"/>' +
    '<xsl:namespace name="p" select="''urn:2''"/></x>'), 'two namespaces for a prefix');
  CheckEqualsStr('<r><fallback/></r>', Tried('<x><xsl:namespace name="" select="''urn:1''"/></x>'),
    'a default namespace for an element in no namespace');
  CheckEqualsStr('<r><fallback/></r>', Tried('<z/><xsl:try><x>text' + Name +
    '</x><xsl:catch errors="*:XTDE0450"/></xsl:try>'), 'the outer xsl:try');
  { no error: vacuous content before an attribute }
  CheckEqualsStr('<r><x a="1"><y a="1">t</y>u</x></r>', Tried('<x><xsl:sequence select="''''"/><xsl:text/>' +
    Name + '<y>' + Name + 't</y>u</x>'), 'attributes in place');
  { the result of the xsl:try in the element around it }
  CheckEqualsStr('XTDE0410', RunReviewSheet('text<xsl:try>' + Name + Fallback), 'an attribute after the text outside');
  CheckEqualsStr('<r a="1"/>', Tried(Name), 'an attribute of the element around it');
  CheckEqualsStr('<r><fallback/></r>', Tried('<x>text<xsl:try>' + Name + '<xsl:catch><no/></xsl:catch></xsl:try></x>'),
    'the element is built in the outer xsl:try');
  CheckEqualsStr('<r>(1 1)[2 3]</r>', RunReviewSheet('<xsl:iterate select="(''1'', ''x'', ''3'')">' +
    '<xsl:param name="n" select="0"/><xsl:param name="last" as="xs:decimal" select="0"/>' +
    '<xsl:on-completion>[<xsl:value-of select="$n, $last"/>]</xsl:on-completion>' +
    '<xsl:try><xsl:next-iteration><xsl:with-param name="n" select="$n + 1"/>' +
    '<xsl:with-param name="last" select="xs:untypedAtomic(.)"/></xsl:next-iteration>' +
    '<xsl:catch>(<xsl:value-of select="$n, $last"/>)</xsl:catch></xsl:try></xsl:iterate>'),
    'xsl:next-iteration that fails');
end;

{ The serialized result of a stylesheet with Output (an xsl:output
  element) and a template for / with Body; Param is bound to $p. The
  error code on a dynamic or serialization error. }
function RunOutputSheet(const Output, Body: string; const Param: TLandrixXmlUtf8): string;
var
  Sheet: TLandrixXmlXsltStylesheet;
  T: TLandrixXmlXsltTransformer;
  Source: TLandrixXmlXPathTree;
  Stream: TMemoryStream;
  S: TLandrixXmlUtf8;
begin
  Sheet := TLandrixXmlXsltStylesheet.Create;
  Source := TLandrixXmlXPathTree.Create;
  Stream := TMemoryStream.Create;
  T := nil;
  try
    try
      Sheet.LoadFromUtf8(U('<xsl:stylesheet version="2.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">' +
        Output + '<xsl:param name="p" select="''''"/><xsl:template match="/">' + Body +
        '</xsl:template></xsl:stylesheet>'), U('file:///s/t.xsl'));
      Source.LoadFromUtf8(U('<s/>'));
      T := TLandrixXmlXsltTransformer.Create(Sheet);
      T.SetParameter(U('p'), Param);
      T.Transform(Source, Stream);
      S := '';
      SetLength(S, Integer(Stream.Size));
      if Length(S) > 0 then
        Move(Stream.Memory^, S[1], Length(S));
      Result := LandrixXmlUtf8ToString(S);
    except
      on E: ELandrixXmlXPathError do
        Result := E.XPathCode;
    end;
  finally
    T.Free;
    Stream.Free;
    Source.Free;
    Sheet.Free;
  end;
end;

{ The error code of compiling Main (file:///s/main.xsl) with the module
  Imp at file:///s/imp.xsl, 'ok' if it compiles. }
function CompileCode(const Main, Imp: string): string;
var
  Sheet: TLandrixXmlXsltStylesheet;
  Resolver: TLandrixXmlXsltResolver;
begin
  Sheet := TLandrixXmlXsltStylesheet.Create;
  Resolver := TLandrixXmlXsltResolver.Create;
  try
    try
      Resolver.AddUtf8(U('file:///s/imp.xsl'), U(Imp));
      Sheet.LoadFromUtf8(U(Main), U('file:///s/main.xsl'), Resolver);
      Result := 'ok';
    except
      on E: ELandrixXmlXPathError do
        Result := E.XPathCode;
    end;
  finally
    Resolver.Free;
    Sheet.Free;
  end;
end;

{ Static errors Saxon reports: unknown attributes (XTSE0090, XTSE0805),
  undeclared prefixes in exclude-result-prefixes (XTSE0808, XTSE0809)
  and the current group in a pattern (XTSE1060, XTSE1070). }
procedure TestStaticErrors;
const
  Head = '<xsl:stylesheet version="2.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">';
  Tail = '</xsl:stylesheet>';
begin
  CheckEqualsStr('XTSE0090', CompileCode(Head + '<xsl:template match="/"><xsl:value-of selct="1"/>' +
    '</xsl:template>' + Tail, ''), 'an unknown attribute of xsl:value-of');
  CheckEqualsStr('ok', CompileCode(Head + '<xsl:template match="/"><xsl:value-of select="1" ' +
    'use-when="true()" xpath-default-namespace="urn:x"/></xsl:template>' + Tail, ''), 'standard attributes');
  CheckEqualsStr('ok', CompileCode('<xsl:stylesheet version="4.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">' +
    '<xsl:template match="/"><xsl:value-of select="1" new-attribute="x"/></xsl:template>' + Tail, ''),
    'forwards compatible processing ignores it');
  CheckEqualsStr('XTSE0805', CompileCode(Head + '<xsl:template match="/"><r xsl:foo="1"/></xsl:template>' + Tail,
    ''), 'an unknown xsl:attribute of a literal result element');
  CheckEqualsStr('ok', CompileCode(Head + '<xsl:template match="/"><r xsl:use-attribute-sets="" ' +
    'xsl:exclude-result-prefixes="#all"/></xsl:template>' + Tail, ''), 'xsl:attributes of a literal result element');
  CheckEqualsStr('XTSE0808', CompileCode('<xsl:stylesheet version="2.0" ' +
    'xmlns:xsl="http://www.w3.org/1999/XSL/Transform" exclude-result-prefixes="p"/>', ''), 'an undeclared prefix');
  CheckEqualsStr('XTSE0809', CompileCode('<xsl:stylesheet version="2.0" ' +
    'xmlns:xsl="http://www.w3.org/1999/XSL/Transform" exclude-result-prefixes="#default"/>', ''),
    '#default without a default namespace');
  CheckEqualsStr('ok', CompileCode('<xsl:stylesheet version="2.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform" ' +
    'xmlns:p="urn:p" exclude-result-prefixes="p"/>', ''), 'a declared prefix');
  CheckEqualsStr('XTSE0020', CompileCode('<xsl:stylesheet version="2.0" ' +
    'xmlns:xsl="http://www.w3.org/1999/XSL/Transform" xmlns:p="urn:p" exclude-result-prefixes="p #all"/>', ''),
    '#all with another prefix');
  CheckEqualsStr('XTSE0808', CompileCode(Head + '<xsl:template name="t" version="4.0" ' +
    'exclude-result-prefixes="missing"/>' + Tail, ''), 'an undeclared prefix in forwards compatible processing');
  CheckEqualsStr('ok', CompileCode('<xsl:stylesheet version="2.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform" ' +
    'xmlns:p="urn:p"><p:data xsl:unknown="1" xsl:exclude-result-prefixes="missing"/>' + Tail, ''),
    'xsl: attributes of a data element');
  CheckEqualsStr('XTSE1060', CompileCode(Head + '<xsl:template match="a[current-group()]"/>' + Tail, ''),
    'current-group() in a pattern');
  CheckEqualsStr('XTSE1070', CompileCode(Head + '<xsl:key name="k" match="a[fn:current-grouping-key()]" ' +
    'use="." xmlns:fn="http://www.w3.org/2005/xpath-functions"/>' + Tail, ''), 'current-grouping-key() in a pattern');
  CheckEqualsStr('ok', CompileCode(Head + '<xsl:template match="a[. = ''current-group()'']"/>' + Tail, ''),
    'the name in a string literal');
  CheckEqualsStr('ok', CompileCode(Head + '<xsl:template match="a[(: current-group() :) true()]"/>' + Tail, ''),
    'the name in a comment');
  CheckEqualsStr('ok', CompileCode('<xsl:stylesheet version="2.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform" ' +
    'xmlns:my="urn:my"><xsl:function name="my:current-group"><xsl:sequence select="1"/></xsl:function>' +
    '<xsl:template match="a[my:current-group()]"/>' + Tail, ''), 'a function of another namespace');
  CheckEqualsStr('XTSE0170', CompileCode(Head + '<xsl:template match="/"><xsl:include href="imp.xsl"/>' +
    '</xsl:template>' + Tail, Head + Tail), 'xsl:include in a template');
  CheckEqualsStr('XTSE0190', CompileCode(Head + '<xsl:template match="/"><r><xsl:import href="imp.xsl"/></r>' +
    '</xsl:template>' + Tail, Head + Tail), 'xsl:import in a template');
end;

{ Static checks from the review of the compiler (Saxon HE 12.9). }
procedure TestCompilerReviewEdges;
const
  Head = '<xsl:stylesheet version="2.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">';
  Tail = '</xsl:stylesheet>';
begin
  CheckEqualsStr('XTSE0550', CompileCode(Head + '<xsl:template match="a" mode="#all #default"/>' + Tail, ''),
    'mode #all with another');
  CheckEqualsStr('XTSE0550', CompileCode(Head + '<xsl:template match="a" mode="m m"/>' + Tail, ''),
    'a mode twice');
  CheckEqualsStr('XTSE0550', CompileCode(Head + '<xsl:template match="a" mode="#current"/>' + Tail, ''),
    'mode #current');
  CheckEqualsStr('ok', CompileCode(Head + '<xsl:template match="a" mode="m #default"/>' + Tail, ''),
    'two modes');
  CheckEqualsStr('XTSE0550', CompileCode(Head + '<xsl:template match="a" mode="name!1223"/>' + Tail, ''),
    'a mode that is no QName');
  CheckEqualsStr('ok', CompileCode(Head + '<xsl:template match="a" mode="#unnamed"/>' + Tail, ''),
    'mode #unnamed (Saxon)');
  CheckEqualsStr('XTSE0340', CompileCode(Head + '<xsl:template match=""/>' + Tail, ''), 'an empty match');
  { pattern steps as Saxon checks them (XSLT 3.0 rules) }
  CheckEqualsStr('XTSE0340', CompileCode(Head + '<xsl:template match="name/1223"/>' + Tail, ''),
    'a number as a step');
  CheckEqualsStr('XTSE0340', CompileCode(Head + '<xsl:template match="a/string()"/>' + Tail, ''),
    'a function as a step');
  CheckEqualsStr('XTSE0340', CompileCode(Head + '<xsl:template match="a/.."/>' + Tail, ''), 'the parent axis');
  CheckEqualsStr('XTSE0340', CompileCode(Head + '<xsl:variable name="v" select="/"/>' +
    '<xsl:template match="a/$v"/>' + Tail, ''), 'a variable after the start');
  CheckEqualsStr('XTSE0340', CompileCode(Head + '<xsl:template match="//id(''x'')"/>' + Tail, ''),
    'id() after //');
  CheckEqualsStr('XTSE0340', CompileCode(Head + '<xsl:key name="k" match="a/(b, c)" use="."/>' +
    '<xsl:template match="/"/>' + Tail, ''), 'a sequence in a key pattern');
  CheckEqualsStr('ok', CompileCode(Head + '<xsl:variable name="v" select="/"/>' +
    '<xsl:template match="$v[1]//b | a/(b|c)/self::c | a/. | root()/a | id(''x'')//b | $v intersect b | ' +
    'root() except b | key(''k'', $v) | id($v)"/><xsl:key name="k" match="b" use="."/>' + Tail, ''),
    'patterns Saxon accepts');
  CheckEqualsStr('ok', CompileCode(Head + '<xsl:template match=".[1]"/>' + Tail, ''), '. as the pattern');
  CheckEqualsStr('ok', CompileCode(Head + '<xsl:template match="(.)/b"/>' + Tail, ''), '(.) as the first step');
  CheckEqualsStr('XTSE0340', CompileCode(Head + '<xsl:template match="a | ."/>' + Tail, ''), '. as a branch');
  CheckEqualsStr('XTSE0340', CompileCode(Head + '<xsl:template match="./b"/>' + Tail, ''), '. as the first step');
  CheckEqualsStr('XTSE0340', CompileCode(Head + '<xsl:template match="a/(/b)"/>' + Tail, ''), '/ after a step');
  CheckEqualsStr('XTSE0340', CompileCode(Head + '<xsl:template match="id(@id)"/>' + Tail, ''),
    'a path as the argument of id()');
  { XSLT predeclares neither xs nor fn (Saxon: namespace-6202) }
  CheckEqualsStr('XPST0081', CompileCode(Head + '<xsl:template match="/"><xsl:value-of select="xs:integer(1)"/>' +
    '</xsl:template>' + Tail, ''), 'xs without a declaration');
  CheckEqualsStr('XPST0081', CompileCode(Head + '<xsl:variable name="v" as="xs:integer" select="1"/>' +
    '<xsl:template match="/"/>' + Tail, ''), 'xs in a type without a declaration');
  CheckEqualsStr('XPST0081', CompileCode(Head + '<xsl:template match="/" use-when="fn:true()"/>' + Tail, ''),
    'fn in use-when without a declaration');
  CheckEqualsStr('ok', CompileCode(Head + '<xsl:template match="/"><xsl:value-of xmlns:xs="' +
    'http://www.w3.org/2001/XMLSchema" xmlns:fn="http://www.w3.org/2005/xpath-functions" ' +
    'select="fn:string(xs:integer(1))"/></xsl:template>' + Tail, ''), 'xs and fn declared');
  { a priority of more than 255 characters (FPC's Val refused it) }
  CheckEqualsStr('ok', CompileCode(Head + '<xsl:template match="a" priority="0.' + StringOfChar('0', 300) +
    '1"/>' + Tail, ''), 'a long priority');
  CheckEqualsStr('XTSE0010', CompileCode(Head + '<xsl:include href="imp.xsl"/>' + Tail,
    '<xsl:stylesheet xmlns:xsl="http://www.w3.org/1999/XSL/Transform"/>'), 'an included module without version');
  CheckEqualsStr('ok', CompileCode(Head + '<m:data xmlns:m="urn:m"><xsl:element name="x" type="any"/></m:data>' +
    '<xsl:template match="/"/>' + Tail, ''), 'a user-defined data element');
  { two of the same precedence, overridden by the importing module }
  CheckEqualsStr('ok', CompileCode(Head + '<xsl:import href="imp.xsl"/><xsl:variable name="x" select="3"/>' +
    '<xsl:template name="t"/>' + Tail, Head + '<xsl:variable name="x" select="1"/>' +
    '<xsl:variable name="x" select="2"/><xsl:template name="t"/><xsl:template name="t"/>' + Tail),
    'duplicates overridden');
  CheckEqualsStr('XTSE0630', CompileCode(Head + '<xsl:import href="imp.xsl"/>' + Tail, Head +
    '<xsl:variable name="x" select="1"/><xsl:variable name="x" select="2"/>' + Tail), 'duplicate variables');
  CheckEqualsStr('XTSE0660', CompileCode(Head + '<xsl:import href="imp.xsl"/>' + Tail, Head +
    '<xsl:template name="t"/><xsl:template name="t"/>' + Tail), 'duplicate templates');
  { a comment does not change the default priority of a name test (0):
    the rule with priority 0.25 wins }
  CheckEqualsStr('<r>b</r>', RunOutputSheet('<xsl:output method="xml" omit-xml-declaration="yes"/>' +
    '<xsl:template match="s (: a comment :)"><r>a</r></xsl:template>' +
    '<xsl:template match="s" priority="0.25"><r>b</r></xsl:template>', '<xsl:apply-templates/>', ''),
    'a comment in a pattern');
  CheckEqualsStr('<r>b</r>', RunOutputSheet('<xsl:output method="xml" omit-xml-declaration="yes"/>' +
    '<xsl:template match="x (: don''t :) | s"><r>a</r></xsl:template>' +
    '<xsl:template match="s" priority="0.25"><r>b</r></xsl:template>', '<xsl:apply-templates/>', ''),
    'a quote in a comment of a pattern');
end;

{ Serialization edges from the review (Saxon HE 12.9). }
procedure TestOutputReviewEdges;
var
  Long: string;
  I: Integer;
  R: string;
begin
  { script and style: a character the encoding lacks is a reference }
  R := RunOutputSheet('<xsl:output method="html" encoding="US-ASCII"/>',
    '<html><script>let x="&#233;"</script></html>', '');
  Check(Pos('<script>let x="&#xe9;"</script>', R) > 0, 'script in US-ASCII: ' + R);
  CheckEqualsStr('SEPM0010', RunOutputSheet('<xsl:output method="xml" undeclare-prefixes="yes" ' +
    'omit-xml-declaration="yes" standalone="yes"/>', '<r/>', ''), 'SEPM0010 first');
  CheckEqualsStr('SEPM0010', RunOutputSheet('<xsl:output method="xml" undeclare-prefixes="yes"/>', '<r/>', ''),
    'undeclare-prefixes with XML 1.0');
  CheckEqualsStr('SEPM0009', RunOutputSheet('<xsl:output method="xml" omit-xml-declaration="yes" ' +
    'standalone="no"/>', '<r/>', ''), 'standalone without declaration');
  R := RunOutputSheet('<xsl:output method="xml" encoding="utf8"/>', '<r/>', '');
  CheckEqualsStr('<?xml version="1.0" encoding="UTF-8"?>', Copy(R, 1, 38), 'utf8 named UTF-8');
  { many character references in one text node (linear time) }
  Long := '';
  for I := 1 to 20000 do
    Long := Long + '&#233;';
  R := RunOutputSheet('<xsl:output method="xml" encoding="US-ASCII" omit-xml-declaration="yes"/>',
    '<r>' + Long + '</r>', '');
  CheckEquals(7 + 20000 * 6, Length(R), 'references in US-ASCII');
end;

{ Edge cases from the review of the XSLT runtime (expected values as
  Saxon HE 12). }
procedure TestRuntimeReviewEdges;
var
  Sheet: TLandrixXmlXsltStylesheet;
  T: TLandrixXmlXsltTransformer;
  Source, Param, Target: TLandrixXmlXPathTree;
  Code: string;
begin
  { a constructed xml:id has its white space collapsed (literal, AVT,
    xsl:attribute, also without an element), the AVT of the stylesheet is
    evaluated as written (Saxon) }
  CheckEqualsStr('<r>[p q][g h][i j]<x xml:id="id4"/></r>', RunReviewSheet('<xsl:variable name="t">' +
    '<x xml:id="  p  q  "/></xsl:variable>[<xsl:value-of select="$t/x/@xml:id"/>]' +
    '<xsl:variable name="a" as="attribute()"><xsl:attribute name="xml:id">&#9;g&#9;&#9;h&#10;' +
    '</xsl:attribute></xsl:variable>[<xsl:value-of select="$a"/>]' +
    '<xsl:variable name="u"><y xml:id="{''i&#9;&#9;j''}"/></xsl:variable>[<xsl:value-of select="$u/y/@xml:id"/>]' +
    '<x xml:id="id{string-length(''a  b'')}"/>'), 'xml:id');
  { a resource that cannot be opened is not available }
  CheckEqualsStr('<r>false</r>', RunReviewSheet('<xsl:value-of select="doc-available(''gone.xml'')"/>'),
    'doc-available() of a file that cannot be opened');
  CheckEqualsStr('FODC0002', RunReviewSheet('<xsl:value-of select="doc(''gone.xml'')"/>'),
    'doc() of a file that cannot be opened');
  CheckEqualsStr('<r>false</r>', RunReviewSheet(
    '<xsl:value-of select="unparsed-text-available(''gone.xml'')"/>'),
    'unparsed-text-available() of a file that cannot be opened');
  { a stream that fails: not available; a query is part of the URI; an
    invalid percent escape is no URI }
  CheckEqualsStr('<r>false</r>', RunReviewSheet('<xsl:value-of select="unparsed-text-available(''broken.txt'')"/>'),
    'unparsed-text-available() of a stream that fails');
  CheckEqualsStr('FOUT1170', RunReviewSheet('<xsl:value-of select="unparsed-text(''broken.txt'')"/>'),
    'unparsed-text() of a stream that fails');
  CheckEqualsStr('<r>query true</r>', RunReviewSheet('<xsl:value-of select="unparsed-text(''q.txt?v=2''), ' +
    'unparsed-text-available(''q.txt?v=2'')"/>'), 'a URI with a query from the catalog');
  CheckEqualsStr('FOUT1170', RunReviewSheet('<xsl:value-of select="unparsed-text(''%gg'')"/>'),
    'an invalid percent escape');
  { a text resource is read once per call and per URI: the text functions
    are stable even if the resolver gives other content the next time;
    ./counter.txt is resolved to the same URI and gets the same text }
  CheckEqualsStr('<r>1 1 1 1</r>', RunReviewSheet('<xsl:value-of select="unparsed-text(''counter.txt''), ' +
    'unparsed-text-lines(''counter.txt''), json-doc(''counter.txt''), unparsed-text(''./counter.txt'')"/>'),
    'a text resource read once per run');
  { two spellings the resolver gives two URIs: two resources }
  CheckEqualsStr('<r>one two one</r>', RunReviewSheet('<xsl:value-of select="unparsed-text(''twin.txt''), ' +
    'unparsed-text(''./twin.txt''), unparsed-text(''twin.txt'')"/>'), 'two spellings, two URIs');
  { a failure under one spelling does not hide the resource another call
    reaches under the same URI, and stays for its own call }
  CheckEqualsStr('<r>false p false</r>', RunReviewSheet('<xsl:value-of select="doc-available(''p.xml''), ' +
    'name(doc(''./p.xml'')/*), doc-available(''p.xml'')"/>'), 'a parse failure under one spelling');
  CheckEqualsStr('<r>p p</r>', RunReviewSheet('<xsl:value-of select="name(doc(''./p.xml'')/*), ' +
    'name(doc(''p.xml'')/*)"/>'), 'the document read before under the URI answers another spelling');
  CheckEqualsStr('<r>false ok false</r>', RunReviewSheet('<xsl:value-of select="' +
    'unparsed-text-available(''broken.txt''), unparsed-text(''./broken.txt''), ' +
    'unparsed-text-available(''broken.txt'')"/>'), 'a stream failure under one spelling');
  { an empty URI from the resolver: the resource stands for its call }
  CheckEqualsStr('<r>A B A a1 a2 a1</r>', RunReviewSheet('<xsl:value-of select="unparsed-text(''anon1.txt''), ' +
    'unparsed-text(''anon2.txt''), unparsed-text(''anon1.txt''), name(doc(''anon1.xml'')/*), ' +
    'name(doc(''anon2.xml'')/*), name(doc(''anon1.xml'')/*)"/>'), 'an empty URI from the resolver');
  CheckEqualsStr('<r>true f f</r>', RunReviewSheet('<xsl:value-of select="unparsed-text-available(''flaky.txt''), ' +
    'unparsed-text(''flaky.txt''), unparsed-text(''flaky.txt'', ''utf-8'')"/>'),
    'unparsed-text() after unparsed-text-available()');
  { the resolver finds r.txt and r.xml under the reference as written
    only: a call it answers with none does not stand for another call
    with the same absolute URI, and a resource read does not answer a
    call the resolver refuses }
  CheckEqualsStr('<r>false raw false</r>', RunReviewSheet('<xsl:value-of select="' +
    'unparsed-text-available(''./r.txt''), unparsed-text(''r.txt''), unparsed-text-available(''/s/r.txt'')"/>'),
    'unparsed-text() after a call the resolver did not answer');
  CheckEqualsStr('FOUT1170', RunReviewSheet('<xsl:value-of select="unparsed-text(''r.txt''), ' +
    'unparsed-text(''/s/r.txt'')"/>'), 'unparsed-text() of a call the resolver refuses');
  CheckEqualsStr('<r>false raw false</r>', RunReviewSheet('<xsl:value-of select="' +
    'doc-available(''./r.xml''), name(doc(''r.xml'')/*), doc-available(''/s/r.xml'')"/>'),
    'doc() after a call the resolver did not answer');
  CheckEqualsStr('<r>a</r>', RunReviewSheet('<xsl:variable name="t"><xsl:text>a.xml</xsl:text>' +
    '</xsl:variable><xsl:value-of select="name(document($t/text())/*)"/>'),
    'document() of a text node in a temporary tree');
  { document(): document order (the order the documents were read in) }
  CheckEqualsStr('<r>b ba true</r>', RunReviewSheet('<xsl:value-of select="name(doc(''b.xml'')/*), ' +
    'string-join(for $d in document((''a.xml'', ''b.xml'', ''a.xml'')) return name($d/*), ''''), ' +
    'document((''a.xml'', ''b.xml''))[1] is document((''b.xml'', ''a.xml''))[1]"/>'),
    'document() in document order');
  { white space around computed names and yes/no values }
  CheckEqualsStr('<r><e a="1"/></r>', RunReviewSheet('<xsl:element name=" {''e''} "><xsl:attribute name="a ">1' +
    '</xsl:attribute></xsl:element>'), 'white space around a computed name');
  CheckEqualsStr('XTMM9000', RunReviewSheet('<xsl:message terminate="{'' yes ''}">m</xsl:message>'),
    'terminate with white space');
  CheckEqualsStr('XTDE0030', RunReviewSheet('<xsl:message terminate="{''maybe''}"><xsl:message' +
    ' terminate="yes">inner</xsl:message></xsl:message>'), 'terminate neither yes nor no, before the content');
  CheckEqualsStr('XTSE0020', RunReviewSheet('<xsl:if test="false()"><xsl:message terminate="maybe">m' +
    '</xsl:message></xsl:if>'), 'a fixed terminate neither yes nor no');
  CheckEqualsStr('<r>12,345</r>', RunReviewSheet('<xsl:number value="12345" grouping-separator=","' +
    ' grouping-size="+3"/>'), 'a grouping size with a plus sign');
  CheckEqualsStr('XTDE0030', RunReviewSheet('<xsl:number value="12345" grouping-separator=","' +
    ' grouping-size="+2147483648"/>'), 'a grouping size beyond 32 bits');
  { level="single" with from: an ancestor-or-self of the counted node must
    match from (Saxon; no root fallback) }
  CheckEqualsStr('<r>[][1][1]</r>', RunReviewSheet('<xsl:for-each select="/s"><xsl:text>[</xsl:text>' +
    '<xsl:number count="s" from="p"/><xsl:text>][</xsl:text><xsl:number count="s" from="s"/>' +
    '<xsl:text>][</xsl:text><xsl:number from="p"/><xsl:text>]</xsl:text></xsl:for-each>'),
    'xsl:number level="single" with from');
  CheckEqualsStr('<r>3000 1</r>', RunReviewSheet('<xsl:variable name="g">' +
    '<xsl:for-each-group select="for $i in 1 to 3000 return xs:integer(''1000000000000000000000000'') + $i"' +
    ' group-by=".">g</xsl:for-each-group></xsl:variable><xsl:value-of select="string-length($g), ' +
    'count(distinct-values(for $i in 1 to 3 return xs:integer(''1000000000000000000000000'') + $i))' +
    ' - 2"/>'), 'many integers with one double');
  { grouping: integers and decimals exactly unless they are the same as
    their double; durations equal across their types }
  CheckEqualsStr('<r>gg|gg|g|g|gg|gg|ggg</r>', RunReviewSheet(
    '<xsl:for-each-group select="(xs:integer(''9007199254740993''), xs:integer(''9007199254740992''))"' +
    ' group-by=".">g</xsl:for-each-group>|' +
    '<xsl:for-each-group select="(xs:decimal(''0.1000000000000000000001''), xs:decimal(''0.1''))"' +
    ' group-by=".">g</xsl:for-each-group>|' +
    '<xsl:for-each-group select="(1, 1e0)" group-by=".">g</xsl:for-each-group>|' +
    '<xsl:for-each-group select="(0.1, 0.1e0)" group-by=".">g</xsl:for-each-group>|' +
    '<xsl:for-each-group select="(0.1000000000000000000001, 0.1e0, 0.1)" group-by=".">g</xsl:for-each-group>|' +
    '<xsl:for-each-group select="(1, 1, 1e0, 2)" group-adjacent=".">g</xsl:for-each-group>|' +
    '<xsl:for-each-group select="(xs:duration(''P1D''), xs:dayTimeDuration(''PT24H''),' +
    ' xs:yearMonthDuration(''P12M''), xs:duration(''P1Y''), xs:yearMonthDuration(''P0M''),' +
    ' xs:dayTimeDuration(''PT0S''))" group-by=".">g</xsl:for-each-group>'), 'grouping keys');
  { integers are compared exactly (eq): 2^53 does not find 2^53 + 1 }
  CheckEqualsStr('<r>1 0 1</r>', RunReviewSheet('<xsl:value-of select="count(key(''d'', xs:duration(''P1D''))), ' +
    'count(key(''i'', xs:integer(''9007199254740992''))), count(key(''i'', xs:integer(''9007199254740993'')))"/>'),
    'key values');
  CheckEqualsStr('XTDE1061', RunReviewSheet('<xsl:for-each-group select="/*" group-by="1">' +
    '<xsl:value-of select="count(key(''g'', 1))"/></xsl:for-each-group>'), 'current-group() in a key');
  { generate-id(): a parentless attribute; ids kept across trees }
  CheckEqualsStr('<r>true 2</r>', RunReviewSheet('<xsl:variable name="a" as="attribute()">' +
    '<xsl:attribute name="x">1</xsl:attribute></xsl:variable>' +
    '<xsl:value-of select="string-length(generate-id($a)) gt 0, count(distinct-values(' +
    'for $i in 1 to 3 return (generate-id(/s), generate-id(doc(''a.xml'')/a))))"/>'), 'generate-id()');
  Sheet := TLandrixXmlXsltStylesheet.Create;
  Source := TLandrixXmlXPathTree.Create;
  Param := TLandrixXmlXPathTree.Create;
  Target := TLandrixXmlXPathTree.Create;
  T := nil;
  try
    Sheet.LoadFromUtf8(U(ReviewHead + '<xsl:param name="p"/><xsl:param name="q"/>' +
      '<xsl:template match="/"><r><xsl:value-of select="$p is $q, count($p | $q)"/></r></xsl:template>' +
      '<xsl:template name="main"><xsl:result-document><ok/></xsl:result-document>' +
      '<xsl:sequence select="''''"/></xsl:template>' +
      '<xsl:template name="text"><xsl:value-of select="''''"/><xsl:result-document><ok/></xsl:result-document>' +
      '</xsl:template></xsl:stylesheet>'), U('file:///s/t.xsl'));
    Source.LoadFromUtf8(U('<s/>'));
    Param.LoadFromUtf8(U('<p/>'));
    T := TLandrixXmlXsltTransformer.Create(Sheet);
    { one tree given for two parameters: the same nodes }
    T.SetParameterTree(U('p'), Param);
    T.SetParameterTree(U('q'), Param);
    CheckEqualsUtf8(U('<r>true 1</r>'), T.TransformToUtf8(Source), 'one tree for two parameters');
    { the implicit principal result has the base output URI }
    T.BaseOutputUri := U('file:///out/main.xml');
    T.TransformToTree(Source, Target);
    CheckEqualsUtf8(U('file:///out/main.xml'), Target.BaseUri, 'the base URI of the implicit result');
    { an empty string besides xsl:result-document is a principal result too }
    T.InitialTemplate := U('main');
    Code := 'none';
    try
      T.TransformToUtf8(nil);
    except
      on E: ELandrixXmlXsltError do
        Code := E.XPathCode;
    end;
    CheckEqualsStr('XTDE1490', Code, 'an empty string besides xsl:result-document');
    T.InitialTemplate := U('text');
    Code := 'none';
    try
      T.TransformToUtf8(nil);
    except
      on E: ELandrixXmlXsltError do
        Code := E.XPathCode;
    end;
    CheckEqualsStr('XTDE1490', Code, 'an empty text node before xsl:result-document');
  finally
    T.Free;
    Target.Free;
    Param.Free;
    Source.Free;
    Sheet.Free;
  end;
end;

{ the initial mode: without one the default-mode of the stylesheet;
  XTDE0045 for an unknown mode, one an xsl:mode says is private and one
  without template rules or on-no-match (as in Saxon; the default
  visibility does not count); an initial template starts in the unnamed
  mode, also with an initial mode (as in Saxon) }
{ the result of Sheet (in the namespace m = urn:m) on <doc/> with the
  initial mode Mode }
function InitialModeResult(const Sheet, Mode: string): string;
var
  S: TLandrixXmlXsltStylesheet;
  T: TLandrixXmlXsltTransformer;
  Source: TLandrixXmlXPathTree;
begin
  S := TLandrixXmlXsltStylesheet.Create;
  T := nil;
  Source := TLandrixXmlXPathTree.Create;
  try
    S.LoadFromUtf8(U('<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"' +
      ' xmlns:m="urn:m" ' + Sheet + '<xsl:output omit-xml-declaration="yes"/></xsl:stylesheet>'), U('urn:test'));
    Source.LoadFromUtf8(U('<doc>t</doc>'));
    T := TLandrixXmlXsltTransformer.Create(S);
    T.InitialMode := U(Mode);
    try
      Result := LandrixXmlUtf8ToString(T.TransformToUtf8(Source));
    except
      on E: ELandrixXmlXsltError do
        Result := E.XPathCode;
    end;
  finally
    Source.Free;
    T.Free;
    S.Free;
  end;
end;

{ the result of the pattern stylesheet below with FunctionBody as the
  sequence constructor of f:t that sets $r (a string) }
function RunPatternSheet(const FunctionBody, Pattern: string): string;
var
  Sheet: TLandrixXmlXsltStylesheet;
  T: TLandrixXmlXsltTransformer;
  Source: TLandrixXmlXPathTree;
begin
  Sheet := TLandrixXmlXsltStylesheet.Create;
  Source := TLandrixXmlXPathTree.Create;
  T := nil;
  try
    Sheet.LoadFromUtf8(U(
      '<xsl:stylesheet version="2.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform" xmlns:f="urn:f"' +
      ' xmlns:xs="http://www.w3.org/2001/XMLSchema" exclude-result-prefixes="f xs">' +
      '<xsl:output omit-xml-declaration="yes"/>' +
      '<xsl:function name="f:t" as="xs:boolean"><xsl:param name="n" as="node()"/>' +
      '<xsl:variable name="r">' + FunctionBody + '</xsl:variable>' +
      '<xsl:sequence select="string($r) != ''never''"/></xsl:function>' +
      '<xsl:template match="r/(a | zz)" mode="m">x</xsl:template>' +
      '<xsl:template match="/"><out><xsl:apply-templates select="r/a"/></out></xsl:template>' +
      '<xsl:template match="' + Pattern + '"><hit v="{@v}"/></xsl:template>' +
      '<xsl:template match="a" priority="-9"><miss v="{@v}"/></xsl:template>' +
      '</xsl:stylesheet>'), U('urn:test'));
    Source.LoadFromUtf8(U('<r><a v="x" w="1"/><a v="1"/></r>'));
    T := TLandrixXmlXsltTransformer.Create(Sheet);
    Result := LandrixXmlUtf8ToString(T.TransformToUtf8(Source));
  finally
    T.Free;
    Source.Free;
    Sheet.Free;
  end;
end;

{ A pattern matched while another one is evaluated (the function in a
  predicate applies templates) leaves the outer one's state alone: the
  result is that of the same function without apply-templates. The first
  pattern is decided from the node upwards (an error in the first branch
  does not keep the second from matching), the second through
  EvaluatePattern. }
procedure TestNestedPattern;
const
  Patterns: array[0..1] of string = ('r/(a[f:t(.) and xs:integer(@v) = 1] | a[@w])',
    'r/(a[f:t(.) and @v = ''1''])[position() ge 1]');
  Results: array[0..1] of string = ('<out><hit v="x"/><hit v="1"/></out>',
    '<out><miss v="x"/><hit v="1"/></out>');
var
  I: Integer;
begin
  for I := 0 to 1 do
  begin
    CheckEqualsStr(Results[I], RunPatternSheet('k', Patterns[I]), 'the pattern without nesting');
    CheckEqualsStr(Results[I], RunPatternSheet('<xsl:apply-templates select="$n" mode="m"/>', Patterns[I]),
      'a pattern matched inside a predicate of another');
  end;
end;

{ the result of a stylesheet with the declarations Body (and a template
  for list that applies templates to its children) on a list of Count
  items }
function RunItemSheet(const Body: string; Count: Integer): string;
var
  Sheet: TLandrixXmlXsltStylesheet;
  T: TLandrixXmlXsltTransformer;
  Source: TLandrixXmlXPathTree;
  Text: string;
  I: Integer;
begin
  Sheet := TLandrixXmlXsltStylesheet.Create;
  Source := TLandrixXmlXPathTree.Create;
  T := nil;
  try
    Sheet.LoadFromUtf8(U(
      '<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">' +
      '<xsl:output method="text"/>' +
      '<xsl:template match="list"><xsl:apply-templates select="item"/></xsl:template>' + Body +
      '</xsl:stylesheet>'), U('urn:test'));
    Text := '<list>';
    for I := 1 to Count do
      Text := Text + '<item/>';
    Source.LoadFromUtf8(U(Text + '</list>'));
    T := TLandrixXmlXsltTransformer.Create(Sheet);
    Result := LandrixXmlUtf8ToString(T.TransformToUtf8(Source));
  finally
    T.Free;
    Source.Free;
    Sheet.Free;
  end;
end;

{ Match patterns with a predicate that reads the position, on enough
  siblings for the nodes of the step to be kept for the next candidate
  (several such templates tried for every node): the same result as for
  each node alone, and nothing kept where the predicate reads current()
  or a local variable. }
procedure TestPatternPositions;
const
  Count = 40;
var
  Expected: string;
  I: Integer;
begin
  { even rows, all but the first, all but the last }
  Expected := '';
  for I := 1 to Count do
    if I = Count then
      Expected := Expected + 'L'
    else if I mod 2 = 0 then
      Expected := Expected + 'E'
    else if I > 1 then
      Expected := Expected + 'O'
    else
      Expected := Expected + 'F';
  CheckEqualsStr(Expected, RunItemSheet(
    '<xsl:template match="item[position() = last()]" priority="3">L</xsl:template>' +
    '<xsl:template match="item[position() mod 2 = 0]" priority="2">E</xsl:template>' +
    '<xsl:template match="item[position() &gt; 1]" priority="1">O</xsl:template>' +
    '<xsl:template match="item">F</xsl:template>', Count), 'even rows, all but the first, the last');
  Expected := '';
  for I := 1 to Count do
    if I mod 2 = 0 then
      Expected := Expected + 'E'
    else
      Expected := Expected + 'O';
  CheckEqualsStr(Expected, RunItemSheet(
    '<xsl:template match="list/(item)[position() mod 2 = 0]">E</xsl:template>' +
    '<xsl:template match="item" priority="-1">O</xsl:template>', Count), 'a parenthesized step');
  CheckEqualsStr(Expected, RunItemSheet(
    '<xsl:template match="(item)[position() mod 2 = 0]">E</xsl:template>' +
    '<xsl:template match="item" priority="-1">O</xsl:template>', Count), 'a parenthesized step at the start');
  Expected := '';
  for I := 1 to Count do
    if I > Count - 3 then
      Expected := Expected + 'T'
    else
      Expected := Expected + 'O';
  CheckEqualsStr(Expected, RunItemSheet(
    '<xsl:template match="item[position() &gt; last() - 3]">T</xsl:template>' +
    '<xsl:template match="item" priority="-1">O</xsl:template>', Count), 'the last three');
  { current() is the node being matched: every item is at its own
    position }
  Expected := '';
  for I := 1 to Count do
    Expected := Expected + 'Y';
  CheckEqualsStr(Expected, RunItemSheet(
    '<xsl:template match="item[position() = count(current()/preceding-sibling::item) + 1]">Y</xsl:template>' +
    '<xsl:template match="item" priority="-1">N</xsl:template>', Count), 'current() in the predicate');
  { a local variable in the count pattern of xsl:number: the items at
    positions of the same parity as the item itself }
  Expected := '';
  for I := 1 to Count do
    Expected := Expected + IntToStr((I + 1) div 2) + ',';
  CheckEqualsStr(Expected, RunItemSheet(
    '<xsl:template match="item"><xsl:variable name="m" select="(count(preceding-sibling::item) + 1) mod 2"/>' +
    '<xsl:number count="item[position() mod 2 = $m]"/>,</xsl:template>', Count), 'a local variable in the predicate');
end;

procedure TestInitialMode;
const
  Bad: array[0..3] of string = ('{urn:m}none', '{urn:m}hidden', '{urn:m}empty', '{urn:m}used');
var
  Sheet: TLandrixXmlXsltStylesheet;
  T: TLandrixXmlXsltTransformer;
  Source: TLandrixXmlXPathTree;
  Raised: string;
  I: Integer;
begin
  Sheet := TLandrixXmlXsltStylesheet.Create;
  T := nil;
  Source := TLandrixXmlXPathTree.Create;
  try
    Sheet.LoadFromUtf8(U(
      '<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform" xmlns:m="urn:m"' +
      ' default-mode="m:d">' +
      '<xsl:mode name="m:pub" visibility="public"/><xsl:mode name="m:priv"/>' +
      '<xsl:mode name="m:hidden" visibility="private"/><xsl:mode name="m:empty" visibility="public"/>' +
      '<xsl:mode name="m:copy" on-no-match="shallow-copy"/>' +
      '<xsl:template match="/" mode="m:hidden">hidden</xsl:template>' +
      '<xsl:template match="x"><xsl:apply-templates mode="m:used"/></xsl:template>' +
      '<xsl:output omit-xml-declaration="yes"/>' +
      '<xsl:template match="/">d</xsl:template>' +
      '<xsl:template match="/" mode="m:pub">pub</xsl:template>' +
      '<xsl:template match="/" mode="m:priv">priv</xsl:template>' +
      '<xsl:template match="/" mode="m:other">other</xsl:template>' +
      '<xsl:template match="/" mode="#unnamed">unnamed</xsl:template>' +
      '<xsl:template name="main"><xsl:apply-templates select="." mode="#current"/></xsl:template>' +
      '</xsl:stylesheet>'), U('urn:test'));
    Source.LoadFromUtf8(U('<doc/>'));
    T := TLandrixXmlXsltTransformer.Create(Sheet);
    CheckEqualsUtf8(U('d'), T.TransformToUtf8(Source), 'the default mode');
    T.InitialMode := U('{urn:m}pub');
    CheckEqualsUtf8(U('pub'), T.TransformToUtf8(Source), 'a public mode');
    T.InitialMode := U('{urn:m}other');
    CheckEqualsUtf8(U('other'), T.TransformToUtf8(Source), 'a mode no xsl:mode declares');
    T.InitialMode := U('{urn:m}priv');
    CheckEqualsUtf8(U('priv'), T.TransformToUtf8(Source), 'a mode of the default visibility');
    T.InitialMode := U('{urn:m}copy');
    CheckEqualsUtf8(U('<doc/>'), T.TransformToUtf8(Source), 'a mode with on-no-match only');
    for I := 0 to High(Bad) do
    begin
      T.InitialMode := U(Bad[I]);
      Raised := '';
      try
        T.TransformToUtf8(Source);
      except
        on E: ELandrixXmlXsltError do
          Raised := E.XPathCode;
      end;
      CheckEqualsStr('XTDE0045', Raised, 'not eligible: ' + Bad[I]);
    end;
    T.InitialMode := '';
    T.InitialTemplate := U('main');
    CheckEqualsUtf8(U('unnamed'), T.TransformToUtf8(Source), 'an initial template');
    T.InitialMode := U('{urn:m}pub');
    CheckEqualsUtf8(U('unnamed'), T.TransformToUtf8(Source), 'an initial template and mode');
    T.InitialMode := U('{urn:m}none');
    Raised := '';
    try
      T.TransformToUtf8(Source);
    except
      on E: ELandrixXmlXsltError do
        Raised := E.XPathCode;
    end;
    CheckEqualsStr('XTDE0045', Raised, 'an initial template and an unknown mode');
    { the default mode without rules, chosen explicitly; a mode only a
      default-mode names, with the mode="#all" rules (as in Saxon) }
    CheckEqualsStr('t', InitialModeResult('default-mode="m:z"><xsl:mode name="m:z"/>', '{urn:m}z'),
      'the empty default mode');
    CheckEqualsStr('ALL', InitialModeResult('><xsl:template name="u" default-mode="m:y"/>' +
      '<xsl:template match="/" mode="#all">ALL</xsl:template>', '{urn:m}y'), 'a mode default-mode names');
  finally
    Source.Free;
    T.Free;
    Sheet.Free;
  end;
end;

{ the code of running Sheet with the initial mode Mode and the initial
  template Template ('' for none), on <doc/> or without a source
  document; the result if there is no error }
function PackageRun(Sheet: TLandrixXmlXsltStylesheet; const Mode, Template: string;
  WithSource: Boolean): string;
var
  T: TLandrixXmlXsltTransformer;
  Source: TLandrixXmlXPathTree;
begin
  Source := nil;
  T := TLandrixXmlXsltTransformer.Create(Sheet);
  try
    if WithSource then
    begin
      Source := TLandrixXmlXPathTree.Create;
      Source.LoadFromUtf8(U('<doc/>'));
    end;
    T.InitialMode := U(Mode);
    T.InitialTemplate := U(Template);
    try
      Result := LandrixXmlUtf8ToString(T.TransformToUtf8(Source));
    except
      on E: ELandrixXmlXsltError do
        Result := E.XPathCode;
    end;
  finally
    T.Free;
    Source.Free;
  end;
end;

{ an xsl:package as the stylesheet: a mode or named template is an
  initial one only if it is public or final (XTDE0045, XTDE0040), with
  declared-modes="no" also a mode a template rule names unless it is
  made private; the unnamed mode and the default mode always are, also
  as '#unnamed' and '#default'; an initial mode without a source
  document and without an initial template is XTDE0044 }
procedure TestPackageInitial;
var
  Sheet: TLandrixXmlXsltStylesheet;
begin
  Sheet := TLandrixXmlXsltStylesheet.Create;
  try
    Sheet.LoadFromUtf8(U(
      '<xsl:package version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform" xmlns:m="urn:m"' +
      ' name="urn:p" package-version="1.0" default-mode="m:d">' +
      '<xsl:output omit-xml-declaration="yes"/>' +
      '<xsl:mode/><xsl:mode name="m:d"/><xsl:mode name="m:pub" visibility="public"/><xsl:mode name="m:priv"/>' +
      '<xsl:template match="/" mode="m:d">d</xsl:template>' +
      '<xsl:template match="/" mode="#unnamed">u</xsl:template>' +
      '<xsl:template match="/" mode="m:pub">pub</xsl:template>' +
      '<xsl:template match="/" mode="m:priv">priv</xsl:template>' +
      '<xsl:template name="main" visibility="public">main</xsl:template>' +
      '<xsl:template name="hidden">hidden</xsl:template>' +
      '</xsl:package>'), U('urn:test'));
    CheckEqualsStr('d', PackageRun(Sheet, '', '', True), 'the default mode');
    CheckEqualsStr('d', PackageRun(Sheet, '#default', '', True), '#default');
    CheckEqualsStr('u', PackageRun(Sheet, '#unnamed', '', True), '#unnamed');
    CheckEqualsStr('pub', PackageRun(Sheet, '{urn:m}pub', '', True), 'a public mode');
    CheckEqualsStr('XTDE0045', PackageRun(Sheet, '{urn:m}priv', '', True), 'a private mode');
    CheckEqualsStr('XTDE0044', PackageRun(Sheet, '{urn:m}pub', '', False), 'a mode without source');
    CheckEqualsStr('main', PackageRun(Sheet, '', 'main', False), 'a public template');
    CheckEqualsStr('XTDE0040', PackageRun(Sheet, '', 'hidden', False), 'a private template');
    { declared-modes="no": a mode a template rule names is an initial
      mode unless xsl:mode or xsl:expose makes it private (W3C
      package-001j, package-001n; Saxon HE 12.9 too) }
    FreeAndNil(Sheet);
    Sheet := TLandrixXmlXsltStylesheet.Create;
    Sheet.LoadFromUtf8(U(
      '<xsl:package version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform" xmlns:m="urn:m"' +
      ' declared-modes="no">' +
      '<xsl:output omit-xml-declaration="yes"/>' +
      '<xsl:mode name="m:priv" visibility="private"/>' +
      '<xsl:expose component="mode" names="m:hid" visibility="private"/>' +
      '<xsl:template match="/" mode="m:rule">rule</xsl:template>' +
      '<xsl:template match="/" mode="m:priv">priv</xsl:template>' +
      '<xsl:template match="/" mode="m:hid">hid</xsl:template>' +
      '</xsl:package>'), U('urn:test'));
    CheckEqualsStr('rule', PackageRun(Sheet, '{urn:m}rule', '', True), 'a mode of a template rule');
    CheckEqualsStr('XTDE0045', PackageRun(Sheet, '{urn:m}priv', '', True), 'a mode xsl:mode makes private');
    CheckEqualsStr('XTDE0045', PackageRun(Sheet, '{urn:m}hid', '', True), 'a mode xsl:expose makes private');
  finally
    Sheet.Free;
  end;
end;

{ A parameter or variable is bound without a copy of its items: a
  sequence of 10,000 items passed on 10,000 times (xsl:next-iteration,
  apply-templates with xsl:with-param over 10,000 nodes, a recursive
  named template) copies far fewer than the 10^8 items a copy per binding
  would (LandrixXmlXPathCopiedCount). The whole flow counts: the binding
  and the evaluation of the select expression (EvaluateInFocus copies
  its result and counts it). }
procedure TestBindWithoutCopy;
var
  Sheet: TLandrixXmlXsltStylesheet;
  T: TLandrixXmlXsltTransformer;
  Source: TLandrixXmlXPathTree;
  Copied: Int64;
  Got: string;
begin
  Sheet := TLandrixXmlXsltStylesheet.Create;
  Source := TLandrixXmlXPathTree.Create;
  T := nil;
  try
    Sheet.LoadFromUtf8(U('<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">' +
      '<xsl:output omit-xml-declaration="yes"/>' +
      '<xsl:variable name="all" select="1 to 10000"/>' +
      '<xsl:template match="/"><r><xsl:iterate select="1 to 10000"><xsl:param name="p" select="$all"/>' +
      '<xsl:on-completion><xsl:value-of select="count($p)"/></xsl:on-completion>' +
      '<xsl:next-iteration><xsl:with-param name="p" select="$p"/></xsl:next-iteration></xsl:iterate>' +
      '<xsl:variable name="t"><xsl:for-each select="1 to 10000"><e/></xsl:for-each></xsl:variable>' +
      '<xsl:variable name="n"><xsl:apply-templates select="$t/e" mode="m"><xsl:with-param name="q"' +
      ' select="$all"/></xsl:apply-templates></xsl:variable>' +
      '<xsl:value-of select="concat('' '', string-length($n), '' '')"/>' +
      '<xsl:call-template name="down"><xsl:with-param name="k" select="200"/>' +
      '<xsl:with-param name="q" select="$all"/></xsl:call-template></r></xsl:template>' +
      '<xsl:template match="e" mode="m"><xsl:param name="q"/><xsl:if test="count($q) = 10000">x</xsl:if>' +
      '</xsl:template>' +
      '<xsl:template name="down"><xsl:param name="k"/><xsl:param name="q"/><xsl:choose>' +
      '<xsl:when test="$k = 0"><xsl:value-of select="count($q)"/></xsl:when><xsl:otherwise>' +
      '<xsl:call-template name="down"><xsl:with-param name="k" select="$k - 1"/>' +
      '<xsl:with-param name="q" select="$q"/></xsl:call-template></xsl:otherwise></xsl:choose>' +
      '</xsl:template></xsl:stylesheet>'), U('urn:test'));
    Source.LoadFromUtf8(U('<s/>'));
    T := TLandrixXmlXsltTransformer.Create(Sheet);
    Copied := LandrixXmlXPathCopiedCount;
    Got := LandrixXmlUtf8ToString(T.TransformToUtf8(Source));
    Copied := LandrixXmlXPathCopiedCount - Copied;
    CheckEqualsStr('<r>10000 10000 10000</r>', Got, 'a large parameter passed on');
    Check(Copied <= 1000000, 'a large parameter passed on copies ' + IntToStr(Copied) + ' items');
  finally
    T.Free;
    Source.Free;
    Sheet.Free;
  end;
end;

type
  { a stream that only reads forward, a few bytes at a time: Size and
    Position (Seek) fail }
  TForwardStream = class(TStream)
  private
    FSource: TMemoryStream;
  public
    constructor Create(const Content: TLandrixXmlUtf8);
    destructor Destroy; override;
    function Read(var Buffer; Count: Longint): Longint; override;
    function Write(const Buffer; Count: Longint): Longint; override;
    function Seek(Offset: Longint; Origin: Word): Longint; override;
  end;

constructor TForwardStream.Create(const Content: TLandrixXmlUtf8);
begin
  inherited Create;
  FSource := TMemoryStream.Create;
  FSource.WriteBuffer(PAnsiChar(Content)^, Length(Content));
  FSource.Position := 0;
end;

destructor TForwardStream.Destroy;
begin
  FSource.Free;
  inherited Destroy;
end;

function TForwardStream.Read(var Buffer; Count: Longint): Longint;
begin
  if Count > 7 then
    Count := 7;
  Result := FSource.Read(Buffer, Count);
end;

function TForwardStream.Write(const Buffer; Count: Longint): Longint;
begin
  Result := FSource.Write(Buffer, Count);
end;

function TForwardStream.Seek(Offset: Longint; Origin: Word): Longint;
begin
  Result := -1;
  if Offset + Origin >= 0 then
    raise EStreamError.Create('no seek');
end;

{ AddStream reads a stream without Size and Position, AddUtf8 takes its
  argument as UTF-8 whatever its XML declaration says (as the stylesheet's
  LoadFromUtf8 does); ParameterRequired also for a parameter that is
  implicitly mandatory (XSLT 3.0 9.2.2), of a library package too }
procedure TestPackageSources;
const
  Package = '<xsl:package name="urn:p" version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform" ' +
    'xmlns:p="urn:p" xmlns:xs="http://www.w3.org/2001/XMLSchema"><xsl:param name="p:need" as="xs:string"/>' +
    '<xsl:function name="p:f" visibility="public"><xsl:sequence select="''';
  Tail = '''"/></xsl:function></xsl:package>';
  Main = '<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform" ' +
    'xmlns:p="urn:p" xmlns:xs="http://www.w3.org/2001/XMLSchema"><xsl:output method="text"/>' +
    '<xsl:use-package name="urn:p"/>' +
    '<xsl:param name="one" as="xs:string"/><xsl:param name="many" as="xs:string+"/>' +
    '<xsl:param name="none" as="xs:string?"/><xsl:param name="default" as="xs:string" select="''d''"/>' +
    '<xsl:param name="content" as="xs:string"><xsl:sequence select="''c''"/></xsl:param>' +
    '<xsl:param name="any"/>' +
    '<xsl:template name="main"><xsl:value-of select="p:f()"/></xsl:template></xsl:stylesheet>';
var
  Lib: TLandrixXmlXsltPackageLibrary;
  Sheet: TLandrixXmlXsltStylesheet;
  T: TLandrixXmlXsltTransformer;
  Stream: TForwardStream;
  Letter, Text: TLandrixXmlUtf8;
  Required: string;
  I, K: Integer;
begin
  { U+00FC }
  Letter := '';
  SetLength(Letter, 2);
  Letter[1] := AnsiChar($C3);
  Letter[2] := AnsiChar($BC);
  for K := 0 to 1 do
  begin
    Lib := TLandrixXmlXsltPackageLibrary.Create;
    Sheet := TLandrixXmlXsltStylesheet.Create;
    T := nil;
    try
      if K = 0 then
      begin
        Stream := TForwardStream.Create(U(Package) + Letter + U(Tail));
        try
          Lib.AddPackageStream(Stream, U('urn:p'));
        finally
          Stream.Free;
        end;
      end
      else
        Lib.AddPackageUtf8(U('<?xml version="1.0" encoding="ISO-8859-1"?>' + Package) + Letter + U(Tail), U('urn:p'));
      Sheet.Packages := Lib;
      Sheet.LoadFromUtf8(U(Main), U('urn:main'));
      T := TLandrixXmlXsltTransformer.Create(Sheet);
      T.InitialTemplate := U('main');
      T.SetParameter(U('one'), U('1'));
      T.SetParameter(U('many'), U('1'));
      T.SetParameter(U('{urn:p}need'), U('1'));
      Text := T.TransformToUtf8(nil);
      CheckEqualsUtf8(Letter, Text, 'the text of the package, ' + IntToStr(K));
      Required := '';
      for I := 0 to Sheet.ParameterCount - 1 do
        if Sheet.ParameterRequired[I] then
          Required := Required + ' ' + LandrixXmlUtf8ToString(Sheet.ParameterNames[I]);
      CheckEqualsStr(' one many {urn:p}need', Required, 'ParameterRequired');
    finally
      T.Free;
      Sheet.Free;
      Lib.Free;
    end;
  end;
end;

{ The package library (xsl:use-package): the highest matching version,
  static parameters per package and version, a library parameter set by
  SetParameter, package-local keys, the library freed after loading,
  Packages after loading, a duplicate version, no library }
procedure TestPackages;
const
  One = '<xsl:package name="urn:p" package-version="1.0" version="3.0" ' +
    'xmlns:xsl="http://www.w3.org/1999/XSL/Transform" xmlns:p="urn:p">' +
    '<xsl:function name="p:f" visibility="public"><xsl:sequence select="''one''"/></xsl:function>' +
    '</xsl:package>';
  Two = '<xsl:package name="urn:p" package-version="2.0" version="3.0" ' +
    'xmlns:xsl="http://www.w3.org/1999/XSL/Transform" xmlns:p="urn:p">' +
    '<xsl:param name="p:s" static="yes" select="''default''"/>' +
    '<xsl:param name="p:x" select="''dx''"/>' +
    '<xsl:key name="k" match="item" use="@id"/>' +
    '<xsl:variable name="doc"><item id="a" v="pkg"/></xsl:variable>' +
    '<xsl:function name="p:f" visibility="public">' +
    '<xsl:sequence select="string-join((''two'', $p:s, $p:x, key(''k'', ''a'', $doc)/@v), '' '')"/>' +
    '</xsl:function></xsl:package>';
  Three = '<xsl:package name="urn:p" package-version="3.0" version="3.0" ' +
    'xmlns:xsl="http://www.w3.org/1999/XSL/Transform" xmlns:p="urn:p">' +
    '<xsl:function name="p:f" visibility="public"><xsl:sequence select="''three''"/></xsl:function>' +
    '</xsl:package>';
  Main = '<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform" ' +
    'xmlns:p="urn:p" exclude-result-prefixes="p"><xsl:output method="text"/>' +
    '<xsl:use-package name="urn:p" package-version="1.0 to 2.5"/>' +
    '<xsl:key name="k" match="item" use="@v"/>' +
    '<xsl:variable name="doc"><item id="b" v="a"/></xsl:variable>' +
    '<xsl:template name="main"><xsl:value-of select="p:f(), key(''k'', ''a'', $doc)/@id"/></xsl:template>' +
    '</xsl:stylesheet>';

  function Code(const Text: string; WithLibrary: Boolean): string;
  var
    S: TLandrixXmlXsltStylesheet;
    L: TLandrixXmlXsltPackageLibrary;
  begin
    Result := '';
    S := TLandrixXmlXsltStylesheet.Create;
    L := TLandrixXmlXsltPackageLibrary.Create;
    try
      L.AddPackageUtf8(U(Two), U('urn:two'));
      if WithLibrary then
        S.Packages := L;
      try
        S.LoadFromUtf8(U(Text), U('urn:main'));
      except
        on E: ELandrixXmlXsltError do
          Result := E.XPathCode;
      end;
    finally
      L.Free;
      S.Free;
    end;
  end;

  function InvalidArgument(Lib: TLandrixXmlXsltPackageLibrary; const Text, Version: string): Boolean;
  begin
    Result := False;
    try
      if Text <> '' then
        Lib.AddPackageUtf8(U(Text), U('urn:x'))
      else
        Lib.SetStaticParameter(U('urn:p'), U(Version), U('{urn:p}s'), U('x'));
    except
      on E: ELandrixXmlError do
        Result := E.Code = xecInvalidArgument;
    end;
  end;

var
  Lib: TLandrixXmlXsltPackageLibrary;
  Sheet: TLandrixXmlXsltStylesheet;
  T: TLandrixXmlXsltTransformer;
  Raised: string;
begin
  Lib := TLandrixXmlXsltPackageLibrary.Create;
  Sheet := TLandrixXmlXsltStylesheet.Create;
  T := nil;
  try
    Lib.AddPackageUtf8(U(One), U('urn:one'));
    Lib.AddPackageUtf8(U(Three), U('urn:three'));
    Lib.AddPackageUtf8(U(Two), U('urn:two'));
    CheckEquals(3, Lib.Count, 'Count');
    CheckEqualsUtf8(U('urn:p'), Lib.Names[2], 'Names');
    CheckEqualsUtf8(U('2.0'), Lib.Versions[2], 'Versions');
    Check(InvalidArgument(Lib, StringReplace(Two, '"2.0"', '"2"', []), ''), 'the same name and an equal version');
    CheckEquals(3, Lib.Count, 'Count after the duplicate');
    Check(InvalidArgument(Lib, '<xsl:package version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"/>', ''),
      'a package without a name');
    Check(InvalidArgument(Lib, '', '4.0'), 'a static parameter of an unknown version');
    Lib.SetStaticParameter(U('urn:p'), U('1.0'), U('{urn:p}s'), U('other version'));
    Lib.SetStaticParameter(U('urn:p'), U('2'), U('{urn:p}s'), U('first'));
    Lib.ClearStaticParameters(U('urn:p'), U('2.0'));
    Lib.SetStaticParameter(U('urn:p'), U('2.0'), U('{urn:p}s'), U('lib'));
    { the stylesheet's own static parameters do not reach its packages }
    Sheet.SetStaticParameter(U('{urn:p}s'), U('top'));
    Sheet.Packages := Lib;
    Sheet.LoadFromUtf8(U(Main), U('urn:main'));
    Check(Sheet.Packages = nil, 'Packages after loading');
    Raised := '';
    try
      Sheet.Packages := Lib;
    except
      on E: ELandrixXmlError do
        Raised := IntToStr(Ord(E.Code));
    end;
    CheckEqualsStr(IntToStr(Ord(xecInvalidOperation)), Raised, 'Packages set after loading');
    { the stylesheet keeps nothing of the library }
    FreeAndNil(Lib);
    CheckEquals(1, Sheet.ParameterCount, 'the library parameter, not its static one');
    CheckEqualsUtf8(U('{urn:p}x'), Sheet.ParameterNames[0], 'the name of the library parameter');
    T := TLandrixXmlXsltTransformer.Create(Sheet);
    T.InitialTemplate := U('main');
    CheckEqualsUtf8(U('two lib dx pkg b'), T.TransformToUtf8(nil), 'the highest version in the range');
    T.SetParameter(U('{urn:p}x'), U('run'));
    CheckEqualsUtf8(U('two lib run pkg b'), T.TransformToUtf8(nil), 'a library parameter set by SetParameter');
  finally
    T.Free;
    Sheet.Free;
    Lib.Free;
  end;
  CheckEqualsStr('XTSE3000', Code(Main, False), 'no library');
  CheckEqualsStr('XTSE3000', Code(StringReplace(Main, '1.0 to 2.5', '3', []), True), 'no version in the range');
  CheckEqualsStr('XTSE0020', Code(StringReplace(Main, '1.0 to 2.5', '1.0 to', []), True), 'no version range');
  CheckEqualsStr('', Code(StringReplace(Main, '1.0 to 2.5', '1.*, 2.0+', []), True), 'a list of ranges');
  CheckEqualsStr('', Code(StringReplace(Main, '1.0 to 2.5', '1 to 2.*', []), True), 'a prefix as the upper bound');
  CheckEqualsStr('XTSE3000', Code(StringReplace(Main, '1.0 to 2.5', 'to 1.*', []), True), 'below a prefix');
  CheckEqualsStr('', Code(StringReplace(Main, '1.0 to 2.5', 'to 2.0.*', []), True), 'up to a prefix');
end;

{ xsl:accept (XSLT 3.0 3.5.3.2): the default acceptance, a name and
  wildcards, hidden components, re-exported ones, an accepted initial
  template, abstract components (XTDE3052 when invoked, XTSE3080 in the
  top-level package) and the static errors }
procedure TestAccept;
const
  Q = '<xsl:package name="urn:q" version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform" ' +
    'xmlns:q="urn:q">' +
    '<xsl:function name="q:f" visibility="public"><xsl:sequence select="''qf''"/></xsl:function>' +
    '<xsl:function name="q:g" visibility="public"><xsl:sequence select="''qg''"/></xsl:function>' +
    '<xsl:function name="q:abs" visibility="abstract"/>' +
    '<xsl:function name="q:callabs" visibility="public"><xsl:sequence select="q:abs()"/></xsl:function>' +
    '<xsl:variable name="q:v" visibility="final" select="''qv''"/>' +
    '<xsl:template name="q:t" visibility="public">qt</xsl:template>' +
    '<xsl:template name="q:p" visibility="private">qp</xsl:template>' +
    '</xsl:package>';
  Q2 = '<xsl:package name="urn:q2" version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform" ' +
    'xmlns:q="urn:q"><xsl:function name="q:f" visibility="public"><xsl:sequence select="''q2f''"/>' +
    '</xsl:function></xsl:package>';
  R = '<xsl:package name="urn:r" version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform" ' +
    'xmlns:q="urn:q"><xsl:use-package name="urn:q">' +
    '<xsl:accept component="function" names="q:f#0" visibility="public"/></xsl:use-package></xsl:package>';
  Head = '<xsl:package name="urn:top" version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform" ' +
    'xmlns:q="urn:q"><xsl:output method="text"/>';
  Tail = '</xsl:package>';
  UseQ = '<xsl:use-package name="urn:q"/>';
  CallF = '<xsl:value-of select="q:f()"/>';

  { the result of the initial template Initial, or the error code raised
    while loading or running }
  function Run(const Decls, Body, Initial: string): string;
  var
    L: TLandrixXmlXsltPackageLibrary;
    S: TLandrixXmlXsltStylesheet;
    T: TLandrixXmlXsltTransformer;
  begin
    L := TLandrixXmlXsltPackageLibrary.Create;
    S := TLandrixXmlXsltStylesheet.Create;
    T := nil;
    try
      L.AddPackageUtf8(U(Q), U('urn:q.xsl'));
      L.AddPackageUtf8(U(Q2), U('urn:q2.xsl'));
      L.AddPackageUtf8(U(R), U('urn:r.xsl'));
      S.Packages := L;
      try
        S.LoadFromUtf8(U(Head + Decls + '<xsl:template name="main" visibility="public">' + Body +
          '</xsl:template>' + Tail), U('urn:top.xsl'));
        T := TLandrixXmlXsltTransformer.Create(S);
        T.InitialTemplate := U(Initial);
        Result := LandrixXmlUtf8ToString(T.TransformToUtf8(nil));
      except
        on E: ELandrixXmlXsltError do
          Result := E.XPathCode;
      end;
    finally
      T.Free;
      S.Free;
      L.Free;
    end;
  end;

  function Accept(const Attributes: string): string;
  begin
    Result := '<xsl:use-package name="urn:q"><xsl:accept ' + Attributes + '/></xsl:use-package>';
  end;

begin
  CheckEqualsStr('qf qv', Run(UseQ, '<xsl:value-of select="q:f(), $q:v"/>', 'main'),
    'public and final become private');
  CheckEqualsStr('XTSE0650', Run(UseQ, '<xsl:call-template name="q:p"/>', 'main'), 'a private template is hidden');
  CheckEqualsStr('XPST0017', Run(Accept('component="function" names="q:f#0" visibility="hidden"'), CallF, 'main'),
    'a function accepted as hidden');
  CheckEqualsStr('qg', Run('<xsl:use-package name="urn:q"><xsl:accept component="function" names="*" ' +
    'visibility="hidden"/><xsl:accept component="function" names="q:g#0" visibility="private"/></xsl:use-package>',
    '<xsl:value-of select="q:g()"/>', 'main'), 'a name before a wildcard');
  CheckEqualsStr('qv', Run(Accept('component="*" names="*" visibility="public"'), '<xsl:value-of select="$q:v"/>',
    'main'), 'a wildcard the visibility does not allow does not match');
  CheckEqualsStr('XTSE3030', Run(Accept('component="function" names="q:f" visibility="private"'), CallF, 'main'),
    'a function name without its arity matches nothing');
  CheckEqualsStr('XTSE3040', Run(Accept('component="variable" names="q:v" visibility="public"'), CallF, 'main'),
    'a final variable accepted as public');
  CheckEqualsStr('XTSE3040', Run(Accept('component="template" names="q:p" visibility="hidden"'), CallF, 'main'),
    'a private template accepted by name');
  CheckEqualsStr('XTSE3032', Run(Accept('component="*" names="q:f#0" visibility="private"'), CallF, 'main'),
    'component="*" with a name');
  CheckEqualsStr('XTSE0020', Run(Accept('component="function" names="*" visibility="absent"'), CallF, 'main'),
    'an unknown visibility');
  CheckEqualsStr('XTSE0090', Run(Accept('component="function" names="*" visibility="private" other="x"'), CallF,
    'main'), 'an unknown attribute');
  CheckEqualsStr('XTSE3050', Run(UseQ + '<xsl:use-package name="urn:q2"/>', CallF, 'main'), 'two functions q:f#0');
  CheckEqualsStr('q2f', Run(Accept('component="function" names="q:f#0" visibility="hidden"') +
    '<xsl:use-package name="urn:q2"/>', CallF, 'main'), 'one of them hidden');
  CheckEqualsStr('qf', Run('<xsl:use-package name="urn:r"/>', CallF, 'main'), 'accepted as public by the used package');
  CheckEqualsStr('XPST0017', Run('<xsl:use-package name="urn:r"/>', '<xsl:value-of select="q:g()"/>', 'main'),
    'not passed on by the used package');
  CheckEqualsStr('XTDE3052', Run(UseQ, '<xsl:value-of select="q:callabs()"/>', 'main'), 'an abstract function invoked');
  CheckEqualsStr('', Run(UseQ, '', 'main'), 'an abstract function not invoked');
  CheckEqualsStr('XTSE3080', Run(Accept('component="function" names="q:abs#0" visibility="abstract"'), '', 'main'),
    'an abstract function accepted by the top-level package');
  CheckEqualsStr('qt', Run(Accept('component="template" names="q:t" visibility="final"'), '', '{urn:q}t'),
    'an accepted initial template');
  CheckEqualsStr('XTDE0040', Run(UseQ, '', '{urn:q}t'), 'an initial template accepted as private');
  CheckEqualsStr('XTSE3051', Run('<xsl:use-package name="urn:q"><xsl:accept component="function" names="q:f#0" ' +
    'visibility="private"/><xsl:override><xsl:function name="q:f"><xsl:sequence select="1"/></xsl:function>' +
    '</xsl:override></xsl:use-package>', CallF, 'main'), 'an accepted name in xsl:override');
end;

{ xsl:override (XSLT 3.0 3.5.3.3): a function, named template, variable,
  parameter and attribute set replaced, the references of the used
  package going to the override (also through a package between them),
  xsl:original, fn:function-lookup finding the replaced function, an
  abstract component implemented, a second instance of the package
  without the overrides, and the static errors }
procedure TestOverride;
const
  B = '<xsl:package name="urn:b" version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform" ' +
    'xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:b="urn:b">' +
    '<xsl:function name="b:f" visibility="public"><xsl:sequence select="''bf''"/></xsl:function>' +
    '<xsl:function name="b:g" visibility="public">' +
    '<xsl:sequence select="b:f() || ''/'' || function-lookup(xs:QName(''b:f''), 0)()"/></xsl:function>' +
    '<xsl:function name="b:abs" visibility="abstract" as="xs:string"/>' +
    '<xsl:function name="b:callabs" visibility="public"><xsl:sequence select="b:abs()"/></xsl:function>' +
    '<xsl:function name="b:fin" visibility="final"><xsl:sequence select="1"/></xsl:function>' +
    '<xsl:function name="b:priv" visibility="private"><xsl:sequence select="1"/></xsl:function>' +
    '<xsl:template name="b:t" visibility="public">bt</xsl:template>' +
    '<xsl:template name="b:callt" visibility="public"><xsl:call-template name="b:t"/></xsl:template>' +
    '<xsl:variable name="b:v" visibility="public" select="''bv''"/>' +
    '<xsl:function name="b:show" visibility="public"><xsl:sequence select="$b:v"/></xsl:function>' +
    '<xsl:attribute-set name="b:as" visibility="public"><xsl:attribute name="a" select="''b''"/>' +
    '</xsl:attribute-set>' +
    '<xsl:template name="b:elem" visibility="public"><e xsl:use-attribute-sets="b:as"/></xsl:template>' +
    '</xsl:package>';
  { the abstract function of urn:b accepted as abstract }
  D = '<xsl:package name="urn:d" version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform" ' +
    'xmlns:b="urn:b" xmlns:d="urn:d"><xsl:use-package name="urn:b">' +
    '<xsl:accept component="function" names="b:abs#0" visibility="abstract"/></xsl:use-package>' +
    '<xsl:function name="d:call" visibility="public"><xsl:sequence select="b:callabs()"/></xsl:function>' +
    '</xsl:package>';
  { urn:b once more, with an override of the abstract function only }
  C = '<xsl:package name="urn:c" version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform" ' +
    'xmlns:b="urn:b" xmlns:c="urn:c"><xsl:use-package name="urn:b"><xsl:override>' +
    '<xsl:function name="b:abs" as="xs:string" ' +
    'xmlns:xs="http://www.w3.org/2001/XMLSchema"><xsl:sequence select="''c''"/></xsl:function>' +
    '</xsl:override></xsl:use-package>' +
    '<xsl:function name="c:g" visibility="public"><xsl:sequence select="b:g()"/></xsl:function>' +
    '</xsl:package>';
  { a required parameter of a type that needs a value }
  E = '<xsl:package name="urn:e" version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform" ' +
    'xmlns:e="urn:e" xmlns:xs="http://www.w3.org/2001/XMLSchema"><xsl:param name="e:p" required="yes" ' +
    'as="xs:string"/>' +
    '<xsl:function name="e:show" visibility="public"><xsl:sequence select="$e:p"/></xsl:function></xsl:package>';
  Head = '<xsl:package name="urn:top" version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform" ' +
    'xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:b="urn:b" xmlns:c="urn:c" xmlns:d="urn:d" xmlns:e="urn:e" ' +
    'exclude-result-prefixes="#all"><xsl:output method="text"/>';
  Tail = '</xsl:package>';
  Abs = '<xsl:function name="b:abs" as="xs:string"><xsl:sequence select="''impl''"/></xsl:function>';

  function Run(const Decls, Body: string): string;
  var
    L: TLandrixXmlXsltPackageLibrary;
    S: TLandrixXmlXsltStylesheet;
    T: TLandrixXmlXsltTransformer;
  begin
    L := TLandrixXmlXsltPackageLibrary.Create;
    S := TLandrixXmlXsltStylesheet.Create;
    T := nil;
    try
      L.AddPackageUtf8(U(B), U('urn:b.xsl'));
      L.AddPackageUtf8(U(C), U('urn:c.xsl'));
      L.AddPackageUtf8(U(D), U('urn:d.xsl'));
      L.AddPackageUtf8(U(E), U('urn:e.xsl'));
      S.Packages := L;
      try
        S.LoadFromUtf8(U(Head + Decls + '<xsl:template name="main" visibility="public">' + Body +
          '</xsl:template>' + Tail), U('urn:top.xsl'));
        T := TLandrixXmlXsltTransformer.Create(S);
        T.InitialTemplate := U('main');
        Result := LandrixXmlUtf8ToString(T.TransformToUtf8(nil));
      except
        on E: ELandrixXmlXsltError do
          Result := E.XPathCode;
      end;
    finally
      T.Free;
      S.Free;
      L.Free;
    end;
  end;

  function Over(const Decls: string): string;
  begin
    Result := '<xsl:use-package name="urn:b"><xsl:override>' + Abs + Decls + '</xsl:override></xsl:use-package>';
  end;

begin
  CheckEqualsStr('bf/bf', Run(Over(''), '<xsl:value-of select="b:g()"/>'), 'nothing of b:f replaced');
  CheckEqualsStr('top+bf/bf', Run(Over('<xsl:function name="b:f"><xsl:sequence select="''top+'' || ' +
    'xsl:original()"/></xsl:function>'), '<xsl:value-of select="b:g()"/>'),
    'a function replaced: xsl:original, fn:function-lookup finds the replaced one');
  CheckEqualsStr('ref+bf/bf', Run(Over('<xsl:function name="b:f"><xsl:sequence select="''ref+'' || ' +
    'xsl:original#0()"/></xsl:function>'), '<xsl:value-of select="b:g()"/>'), 'a reference xsl:original#0');
  CheckEqualsStr('b:f {urn:b}f/bf', Run(Over('<xsl:function name="b:f"><xsl:variable name="o" ' +
    'select="function-name(xsl:original#0)"/><xsl:sequence select="string($o) || '' {'' || ' +
    'namespace-uri-from-QName($o) || ''}'' || local-name-from-QName($o)"/></xsl:function>'),
    '<xsl:value-of select="b:g()"/>'), 'the name of xsl:original#0 is that of the function replaced');
  CheckEqualsStr('impl', Run(Over(''), '<xsl:value-of select="b:callabs()"/>'), 'an abstract function implemented');
  CheckEqualsStr('tt-bt', Run(Over('<xsl:template name="b:t">tt-<xsl:call-template name="xsl:original"/>' +
    '</xsl:template>'), '<xsl:call-template name="b:callt"/>'), 'a named template replaced');
  CheckEqualsStr('tv+bv', Run(Over('<xsl:variable name="b:v" select="''tv+'' || $xsl:original"/>'),
    '<xsl:value-of select="b:show()"/>'), 'a variable replaced');
  CheckEqualsStr('ep', Run('<xsl:use-package name="urn:e"><xsl:override><xsl:param name="e:p" as="xs:string" select="''ep''"/>' +
    '</xsl:override></xsl:use-package>', '<xsl:value-of select="e:show()"/>'), 'a required parameter replaced');
  CheckEqualsStr('a=b c=t', Run(Over('<xsl:attribute-set name="b:as" use-attribute-sets="xsl:original">' +
    '<xsl:attribute name="c" select="''t''"/></xsl:attribute-set>'), '<xsl:variable name="x">' +
    '<xsl:call-template name="b:elem"/></xsl:variable><xsl:value-of select="$x/e/@*/(name() || ''='' || .)"/>'),
    'an attribute set replaced');
  CheckEqualsStr('top+bf/bf bf/bf', Run(Over('<xsl:function name="b:f"><xsl:sequence select="''top+'' || ' +
    'xsl:original()"/></xsl:function>') + '<xsl:use-package name="urn:c"/>', '<xsl:value-of select="b:g(), c:g()"/>'),
    'another instance of the package without the override');
  CheckEqualsStr('impl', Run('<xsl:use-package name="urn:d"><xsl:override>' + Abs +
    '</xsl:override></xsl:use-package>', '<xsl:value-of select="d:call()"/>'),
    'a component accepted by the used package replaced in the package it comes from');
  CheckEqualsStr('XTDE0050', Run('<xsl:use-package name="urn:e"/>', '<xsl:value-of select="e:show()"/>'),
    'the required parameter not replaced');
  CheckEqualsStr('XTSE3058', Run(Over('<xsl:function name="b:none"><xsl:sequence select="1"/></xsl:function>'), ''),
    'no such component');
  CheckEqualsStr('XTSE3058', Run(Over('<xsl:function name="b:f" xmlns:xs="http://www.w3.org/2001/XMLSchema">' +
    '<xsl:param name="x"/><xsl:sequence select="1"/></xsl:function>'), ''), 'another arity');
  CheckEqualsStr('XTSE3060', Run(Over('<xsl:function name="b:priv"><xsl:sequence select="1"/></xsl:function>'), ''),
    'a private component');
  CheckEqualsStr('XTSE3060', Run(Over('<xsl:function name="b:fin"><xsl:sequence select="1"/></xsl:function>'), ''),
    'a final component');
  CheckEqualsStr('XTSE3070', Run(Over('<xsl:function name="b:f" as="xs:string"><xsl:sequence select="''x''"/>' +
    '</xsl:function>'), ''), 'another result type');
  CheckEqualsStr('XTSE3070', Run(Over('<xsl:template name="b:t"><xsl:param name="q" required="yes"/></xsl:template>'),
    ''), 'a required parameter the replaced template does not have');
  CheckEqualsStr('XTSE3055', Run(Over('<xsl:template name="b:t">x</xsl:template>') +
    '<xsl:template name="b:t">y</xsl:template>', ''), 'another declaration of the name');
  CheckEqualsStr('XTSE0010', Run(Over('<xsl:key name="k" match="x" use="."/>'), ''), 'xsl:key in xsl:override');
  CheckEqualsStr('XTSE3075', Run('<xsl:use-package name="urn:b"><xsl:override>' +
    '<xsl:function name="b:abs" as="xs:string"><xsl:sequence select="xsl:original()"/></xsl:function>' +
    '</xsl:override></xsl:use-package>', ''), 'xsl:original of an abstract function');
end;

{ Modes across packages (XSLT 3.0 3.5.4): a public mode of a used package
  applied, template rules in xsl:override tried before the used
  package's rules whatever their priority, xsl:next-match into those
  rules, rules added through a package between (the outer package
  first), a second instance of the package without the rules, an
  accepted mode as initial mode, and the static errors }
procedure TestModeOverride;
const
  { mode m public, f final, p private; the unnamed mode }
  M = '<xsl:package name="urn:m" version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform" ' +
    'xmlns:m="urn:m"><xsl:mode name="m:m" visibility="public"/><xsl:mode name="m:f" visibility="final"/>' +
    '<xsl:mode name="m:p" visibility="private"/><xsl:mode/>' +
    '<xsl:template match="a" mode="m:m m:f m:p" priority="10">[ma:<xsl:apply-templates mode="#current"/>]' +
    '</xsl:template><xsl:template match="b" mode="m:m">[mb]</xsl:template>' +
    '<xsl:template match="a">[unnamed]</xsl:template>' +
    '<xsl:function name="m:run" visibility="public"><xsl:param name="n"/>' +
    '<xsl:apply-templates select="$n" mode="m:m"/></xsl:function></xsl:package>';
  { urn:m with mode m:m accepted as public and a rule of its own for it }
  N = '<xsl:package name="urn:n" version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform" ' +
    'xmlns:m="urn:m" xmlns:n="urn:n"><xsl:use-package name="urn:m">' +
    '<xsl:accept component="mode" names="m:m" visibility="public"/>' +
    '<xsl:accept component="function" names="*" visibility="hidden"/><xsl:override>' +
    '<xsl:template match="b" mode="m:m">[nb:<xsl:next-match/>]</xsl:template></xsl:override></xsl:use-package>' +
    '</xsl:package>';
  { urn:m without overrides, its function passed on }
  P = '<xsl:package name="urn:p" version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform" ' +
    'xmlns:m="urn:m" xmlns:p="urn:p"><xsl:use-package name="urn:m">' +
    '<xsl:accept component="mode" names="*" visibility="hidden"/></xsl:use-package>' +
    '<xsl:function name="p:run" visibility="public"><xsl:param name="n"/><xsl:sequence select="m:run($n)"/>' +
    '</xsl:function></xsl:package>';
  Head = '<xsl:package name="urn:top" ';
  Head2 = 'version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform" ' +
    'xmlns:m="urn:m" xmlns:p="urn:p" exclude-result-prefixes="#all"><xsl:output method="text"/>' +
    '<xsl:variable name="in"><r><a><b/></a></r></xsl:variable>';
  Tail = '</xsl:package>';

var
  Extra: string;

  function Run(const Decls, Body, Mode: string): string;
  var
    L: TLandrixXmlXsltPackageLibrary;
    S: TLandrixXmlXsltStylesheet;
    T: TLandrixXmlXsltTransformer;
    Source: TLandrixXmlXPathTree;
  begin
    L := TLandrixXmlXsltPackageLibrary.Create;
    S := TLandrixXmlXsltStylesheet.Create;
    Source := TLandrixXmlXPathTree.Create;
    T := nil;
    try
      L.AddPackageUtf8(U(M), U('urn:m.xsl'));
      L.AddPackageUtf8(U(N), U('urn:n.xsl'));
      L.AddPackageUtf8(U(P), U('urn:p.xsl'));
      S.Packages := L;
      try
        S.LoadFromUtf8(U(Head + Extra + Head2 + Decls + '<xsl:template name="main" visibility="public">' + Body +
          '</xsl:template>' + Tail), U('urn:top.xsl'));
        T := TLandrixXmlXsltTransformer.Create(S);
        if Mode = '' then
        begin
          T.InitialTemplate := U('main');
          Result := LandrixXmlUtf8ToString(T.TransformToUtf8(nil));
        end
        else
        begin
          Source.LoadFromUtf8(U('<a><b/></a>'));
          T.InitialMode := U(Mode);
          Result := LandrixXmlUtf8ToString(T.TransformToUtf8(Source));
        end;
      except
        on E: ELandrixXmlXsltError do
          Result := E.XPathCode;
      end;
    finally
      T.Free;
      Source.Free;
      S.Free;
      L.Free;
    end;
  end;

  function Over(const Rules: string): string;
  begin
    Result := '<xsl:use-package name="urn:m"><xsl:override>' + Rules + '</xsl:override></xsl:use-package>';
  end;

const
  Apply = '<xsl:apply-templates select="$in" mode="m:m"/>';
begin
  Extra := '';
  CheckEqualsStr('[ma:[mb]]', Run('<xsl:use-package name="urn:m"/>', Apply, ''), 'a public mode of a used package');
  CheckEqualsStr('[ta:[mb]]', Run(Over('<xsl:template match="a" mode="m:m" priority="-1">[ta:' +
    '<xsl:apply-templates mode="#current"/>]</xsl:template>'), Apply, ''),
    'a rule in xsl:override before a rule of higher priority');
  CheckEqualsStr('[t2:[t1:[ma:[mb]]]]', Run(Over('<xsl:template match="a" mode="m:m">[t1:<xsl:next-match/>]' +
    '</xsl:template><xsl:template match="a" mode="m:m">[t2:<xsl:next-match/>]</xsl:template>'), Apply, ''),
    'the last rule of equal priority first, xsl:next-match into the used package');
  CheckEqualsStr('[ma:[tb:[nb:[mb]]]]', Run('<xsl:use-package name="urn:n"><xsl:override>' +
    '<xsl:template match="b" mode="m:m">[tb:<xsl:next-match/>]</xsl:template></xsl:override></xsl:use-package>',
    Apply, ''), 'rules through a package between');
  CheckEqualsStr('[ta:[mb]] [ma:[mb]]', Run(Over('<xsl:template match="a" mode="m:m">[ta:' +
    '<xsl:apply-templates mode="#current"/>]</xsl:template>') + '<xsl:use-package name="urn:p"/>', Apply +
    '<xsl:text> </xsl:text><xsl:sequence select="p:run($in)"/>', ''), 'another instance of the package without the rules');
  CheckEqualsStr('[ma:[mb]]', Run('<xsl:use-package name="urn:m"><xsl:accept component="mode" names="m:m" ' +
    'visibility="final"/></xsl:use-package>', '', '{urn:m}m'), 'an initial mode accepted as final');
  CheckEqualsStr('XTDE0045', Run('<xsl:use-package name="urn:m"/>', '', '{urn:m}m'),
    'an initial mode accepted as private');
  CheckEqualsStr('XTSE3440', Run(Over('<xsl:template match="a" mode="#all"/>'), '', ''), 'mode="#all"');
  CheckEqualsStr('XTSE3440', Run(Over('<xsl:template match="a"/>'), '', ''), 'the unnamed mode by default');
  CheckEqualsStr('XTSE3460', Run(Over('<xsl:template match="a" mode="m:m"><xsl:apply-imports/></xsl:template>'),
    '', ''), 'xsl:apply-imports');
  CheckEqualsStr('XTSE3060', Run(Over('<xsl:template match="a" mode="m:f"/>'), '', ''), 'a final mode');
  CheckEqualsStr('XTSE3060', Run(Over('<xsl:template match="a" mode="m:p"/>'), '', ''), 'a private mode');
  CheckEqualsStr('XTSE3058', Run(Over('<xsl:template match="a" mode="m:none"/>'), '', ''), 'no such mode');
  CheckEqualsStr('XTSE0010', Run(Over('<xsl:mode name="m:m"/>'), '', ''), 'xsl:mode in xsl:override');
  CheckEqualsStr('XTSE3050', Run('<xsl:use-package name="urn:m"/><xsl:mode name="m:m"/>', '', ''),
    'a mode declared again');
  CheckEqualsStr('XTSE3050', Run('<xsl:use-package name="urn:m"/><xsl:template match="a" mode="m:m"/>', '', ''),
    'a template rule outside xsl:override');
  CheckEqualsStr('XTSE3050', Run('<xsl:use-package name="urn:m"/><xsl:use-package name="urn:n"/>', '', ''),
    'the mode accepted twice');
  CheckEqualsStr('XTDE0045', Run(Over('<xsl:template match="b" mode="m:m">[ob]</xsl:template>'), '', '{urn:m}m'),
    'an initial mode named by a rule in xsl:override');
  Extra := 'declared-modes="no" ';
  CheckEqualsStr('[ma:[ob]]', Run(Over('<xsl:template match="b" mode="m:m">[ob]</xsl:template>'), '', '{urn:m}m'),
    'an initial mode named by a rule in xsl:override, declared-modes="no"');
  CheckEqualsStr('XTDE0045', Run('<xsl:use-package name="urn:m"/>', '', '{urn:m}m'),
    'an initial mode accepted as private, declared-modes="no"');
end;

{ The invocation API of XSLT 3.0 2.3: the initial function with its
  arguments (string, tree, XPath), the initial template and mode
  parameters (tunnel too), the initial match selection, conflicting entry
  points, values of another entry point ignored, XTDE0060 for a version
  2.0 template without parameters. }
{ accumulators through the API: the values belong to the trees of one run
  (a transformer used for several sources, a tree given as a parameter),
  and which accumulators apply to the source depends on how the run
  starts }
procedure TestAccumulators;
var
  Sheet: TLandrixXmlXsltStylesheet;
  T: TLandrixXmlXsltTransformer;
  Two, Three: TLandrixXmlXPathTree;

  function Run(Src: TLandrixXmlXPathTree): string;
  begin
    try
      Result := LandrixXmlUtf8ToString(T.TransformToUtf8(Src));
    except
      on E: ELandrixXmlXPathError do
        Result := 'error ' + E.XPathCode;
    end;
  end;

begin
  Sheet := TLandrixXmlXsltStylesheet.Create;
  T := nil;
  Two := TLandrixXmlXPathTree.Create;
  Three := TLandrixXmlXPathTree.Create;
  try
    Sheet.LoadFromUtf8(U(
      '<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"' +
      ' xmlns:xs="http://www.w3.org/2001/XMLSchema" exclude-result-prefixes="xs">' +
      '<xsl:output omit-xml-declaration="yes"/>' +
      '<xsl:param name="p" select="()"/>' +
      '<xsl:accumulator name="n" as="xs:integer" initial-value="0">' +
      '<xsl:accumulator-rule match="item" select="$value + 1"/>' +
      '<xsl:accumulator-rule match="items" phase="end" select="$value * 10"/>' +
      '</xsl:accumulator>' +
      '<xsl:accumulator name="m" initial-value="0">' +
      '<xsl:accumulator-rule match="item" select="$value - 1"/>' +
      '</xsl:accumulator>' +
      '<xsl:mode use-accumulators="n"/>' +
      '<xsl:mode name="none"/>' +
      '<xsl:template match="/" mode="#all" name="main">' +
      '<r n="{accumulator-after(''n'')}" last="{(//item)[last()]/accumulator-before(''n'')}"' +
      ' p="{$p/accumulator-after(''n'')}" pm="{$p/accumulator-after(''m'')}"/>' +
      '</xsl:template>' +
      '<xsl:template match="item" mode="#all"><i m="{accumulator-after(''m'')}"/></xsl:template>' +
      '</xsl:stylesheet>'), U('urn:test'));
    Two.LoadFromUtf8(U('<items><item/><item/></items>'));
    Three.LoadFromUtf8(U('<items><item/><item/><item/></items>'));
    T := TLandrixXmlXsltTransformer.Create(Sheet);
    CheckEqualsStr('<r n="20" last="2" p="" pm=""/>', Run(Two), 'the source document');
    CheckEqualsStr('<r n="30" last="3" p="" pm=""/>', Run(Three), 'another source, the same transformer');
    CheckEqualsStr('<r n="20" last="2" p="" pm=""/>', Run(Two), 'the first source again');
    { every accumulator applies to a tree given as a parameter }
    T.SetParameterTree(U('p'), Three);
    CheckEqualsStr('<r n="20" last="2" p="30" pm="-3"/>', Run(Two), 'a parameter tree');
    T.ClearParameters;
    { an initial mode without use-accumulators: none applies }
    T.InitialMode := U('none');
    CheckEqualsStr('error XTDE3362', Run(Two), 'a mode without use-accumulators');
    T.InitialMode := U('');
    { an initial template: the source is the global context item only,
      every accumulator applies }
    T.InitialTemplate := U('main');
    T.SetParameterTree(U('p'), Two);
    CheckEqualsStr('<r n="20" last="2" p="20" pm="-2"/>', Run(Two), 'an initial template');
    T.ClearParameters;
    CheckEqualsStr('error XTDE3350', Run(nil), 'no context item');
    T.InitialTemplate := U('');
    { an initial match selection: the accumulators of the initial mode for
      the tree of each selected node }
    T.SetInitialMatchSelectionXPath(U('//item[2]'));
    CheckEqualsStr('error XTDE3362', Run(Two), 'a selected node');

  finally
    T.Free;
    Three.Free;
    Two.Free;
    Sheet.Free;
  end;
end;

{ xsl:merge through the API: trees given as parameters and documents of
  the resolver (for-each-source, relative to the base URI of the
  stylesheet) as inputs, one transformer for several runs (a run after a
  failed one starts without a current merge group), the position of a
  merge error, and what element-available() and function-available()
  report before version 3.0. }
procedure TestMerge;
var
  Sheet: TLandrixXmlXsltStylesheet;
  T: TLandrixXmlXsltTransformer;
  Resolver: TLandrixXmlXsltResolver;
  Source, Sorted, Unsorted, Empty: TLandrixXmlXPathTree;
  Line: Integer;

  function Run(Src: TLandrixXmlXPathTree): string;
  begin
    Line := 0;
    try
      Result := LandrixXmlUtf8ToString(T.TransformToUtf8(Src));
    except
      on E: ELandrixXmlXPathError do
      begin
        Result := 'error ' + E.XPathCode;
        Line := E.Line;
      end;
    end;
  end;

begin
  Sheet := TLandrixXmlXsltStylesheet.Create;
  Resolver := TLandrixXmlXsltResolver.Create;
  T := nil;
  Source := TLandrixXmlXPathTree.Create;
  Sorted := TLandrixXmlXPathTree.Create;
  Unsorted := TLandrixXmlXPathTree.Create;
  Empty := TLandrixXmlXPathTree.Create;
  try
    Sheet.LoadFromUtf8(U(
      '<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"' + #10 +
      ' xmlns:xs="http://www.w3.org/2001/XMLSchema" exclude-result-prefixes="xs">' + #10 +
      '<xsl:output omit-xml-declaration="yes"/>' + #10 +
      '<xsl:param name="p" select="()"/>' + #10 +
      '<xsl:param name="files" select="()"/>' + #10 +
      '<xsl:template match="/"><r>' + #10 +
      '<xsl:merge>' + #10 +
      '<xsl:merge-source name="source" select="log/e"><xsl:merge-key select="xs:integer(@k)"/></xsl:merge-source>' +
      #10 +
      '<xsl:merge-source name="param" select="$p/log/e"><xsl:merge-key select="xs:integer(@k)"/>' +
      '</xsl:merge-source>' + #10 +
      '<xsl:merge-source name="files" for-each-source="$files" select="log/e">' +
      '<xsl:merge-key select="xs:integer(@k)"/></xsl:merge-source>' + #10 +
      '<xsl:merge-action><g k="{current-merge-key()}" s="{count(current-merge-group(''source''))}"' +
      ' p="{count(current-merge-group(''param''))}" f="{count(current-merge-group(''files''))}"/>' +
      '</xsl:merge-action>' + #10 +
      '</xsl:merge>' + #10 +
      '<xsl:if test="empty(log/e)"><x><xsl:value-of select="count(current-merge-group())"/></x></xsl:if>' + #10 +
      '<a m="{element-available(''xsl:merge'')}" s="{element-available(''xsl:merge-source'')}"' +
      ' g="{function-available(''current-merge-group'')}" k="{function-available(''current-merge-key'', 0)}"/>' +
      '</r></xsl:template>' + #10 +
      '</xsl:stylesheet>'), U('file:///s/t.xsl'));
    Resolver.AddUtf8(U('file:///s/a.xml'), U('<log><e k="1"/><e k="3"/></log>'));
    Resolver.AddUtf8(U('file:///s/sub/b.xml'), U('<log><e k="3"/><e k="4"/></log>'));
    Resolver.AddUtf8(U('file:///s/bad.xml'), U('<log><e k="3"/><e k="1"/></log>'));
    Source.LoadFromUtf8(U('<log><e k="2"/><e k="3"/></log>'));
    Sorted.LoadFromUtf8(U('<log><e k="1"/><e k="2"/><e k="2"/></log>'));
    Unsorted.LoadFromUtf8(U('<log><e k="2"/><e k="1"/></log>'));
    Empty.LoadFromUtf8(U('<log/>'));
    T := TLandrixXmlXsltTransformer.Create(Sheet);
    T.Resolver := Resolver;
    CheckEqualsStr('<r><g k="2" s="1" p="0" f="0"/><g k="3" s="1" p="0" f="0"/>' +
      '<a m="true" s="true" g="true" k="true"/></r>', Run(Source), 'the source alone');
    T.SetParameterTree(U('p'), Sorted);
    CheckEqualsStr('<r><g k="1" s="0" p="1" f="0"/><g k="2" s="1" p="2" f="0"/><g k="3" s="1" p="0" f="0"/>' +
      '<a m="true" s="true" g="true" k="true"/></r>', Run(Source), 'a parameter tree');
    T.SetParameterXPath(U('files'), U('''a.xml'', ''sub/b.xml'''));
    CheckEqualsStr('<r><g k="1" s="0" p="1" f="1"/><g k="2" s="1" p="2" f="0"/><g k="3" s="1" p="0" f="2"/>' +
      '<g k="4" s="0" p="0" f="1"/><a m="true" s="true" g="true" k="true"/></r>', Run(Source),
      'documents of the resolver');
    { an input that is not in order: at its xsl:merge-source }
    T.SetParameterTree(U('p'), Unsorted);
    CheckEqualsStr('error XTDE2220', Run(Source), 'a parameter tree that is not sorted');
    CheckEquals(9, Line, 'the line of its xsl:merge-source');
    T.SetParameterTree(U('p'), Sorted);
    T.SetParameterXPath(U('files'), U('''bad.xml'''));
    CheckEqualsStr('error XTDE2220', Run(Source), 'a document that is not sorted');
    CheckEquals(10, Line, 'the line of its xsl:merge-source');
    T.SetParameterXPath(U('files'), U('''none.xml'''));
    CheckEqualsStr('error FODC0002', Run(Source), 'a document the resolver does not have');
    CheckEquals(10, Line, 'the line of its xsl:merge-source');
    { the next run has no current merge group left over }
    T.ClearParameters;
    CheckEqualsStr('error XTDE3480', Run(Empty), 'no current merge group after a run');
  finally
    T.Free;
    Empty.Free;
    Unsorted.Free;
    Sorted.Free;
    Source.Free;
    Resolver.Free;
    Sheet.Free;
  end;
end;

procedure TestInvocation;
var
  Sheet, Old: TLandrixXmlXsltStylesheet;
  T, T2: TLandrixXmlXsltTransformer;
  Source, Doc, Target: TLandrixXmlXPathTree;

  function Run(Tr: TLandrixXmlXsltTransformer; Src: TLandrixXmlXPathTree): string;
  begin
    try
      Result := LandrixXmlUtf8ToString(Tr.TransformToUtf8(Src));
    except
      on E: ELandrixXmlXPathError do
        Result := 'error ' + E.XPathCode;
      on E: ELandrixXmlError do
        if E.Code = xecInvalidArgument then
          Result := 'invalid'
        else
          raise;
    end;
  end;

begin
  Sheet := TLandrixXmlXsltStylesheet.Create;
  Old := TLandrixXmlXsltStylesheet.Create;
  T := nil;
  T2 := nil;
  Source := TLandrixXmlXPathTree.Create;
  Doc := TLandrixXmlXPathTree.Create;
  Target := TLandrixXmlXPathTree.Create;
  try
    Sheet.LoadFromUtf8(U(
      '<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"' +
      ' xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:f="urn:f" exclude-result-prefixes="xs f">' +
      '<xsl:output omit-xml-declaration="yes"/>' +
      '<xsl:function name="f:f" visibility="public"><xsl:param name="s"/><xsl:param name="d"/>' +
      '<xsl:param name="n" as="xs:integer"/>' +
      '<r s="{$s}" type="{$s instance of xs:untypedAtomic}" d="{$d/*/@v}" n="{$n + 1}"/>' +
      '</xsl:function>' +
      '<xsl:function name="f:p"><xsl:sequence select="1"/></xsl:function>' +
      '<xsl:variable name="g" select="name(/*)"/>' +
      '<xsl:function name="f:g" visibility="public"><xsl:sequence select="$g"/></xsl:function>' +
      '<xsl:function name="f:seq" visibility="final" as="xs:integer*"><xsl:sequence select="1, 2"/></xsl:function>' +
      '<xsl:template name="main"><xsl:param name="a" required="yes"/><xsl:param name="t" tunnel="yes"/>' +
      '<m a="{$a}" t="{$t}"/></xsl:template>' +
      '<xsl:template match="/"><root/></xsl:template>' +
      '<xsl:template match="item" mode="m"><xsl:param name="a" select="0"/>' +
      '<i n="{@n}" a="{$a}"/></xsl:template>' +
      '</xsl:stylesheet>'), U('urn:test'));
    Source.LoadFromUtf8(U('<items><item n="1"/><item n="2"/></items>'));
    Doc.LoadFromUtf8(U('<d v="tree"/>'));
    T := TLandrixXmlXsltTransformer.Create(Sheet);
    { the initial function: three kinds of arguments, the source as the
      global context item }
    T.InitialFunction := U('{urn:f}f');
    T.AddFunctionArgument(U('str'));
    T.AddFunctionArgumentTree(Doc);
    T.AddFunctionArgumentXPath(U('41'));
    CheckEqualsStr('<r s="str" type="true" d="tree" n="42"/>', Run(T, Source), 'an initial function');
    CheckEqualsStr('<r s="str" type="true" d="tree" n="42"/>', Run(T, nil), 'without a source');
    { TransformToTree builds the tree of the result }
    T.TransformToTree(Source, Target);
    CheckEqualsUtf8(U('r'), Target.LocalNameUtf8(Target.DocumentElement), 'TransformToTree');
    { values of another entry point are ignored }
    T.SetInitialTemplateParameter(U('a'), U('x'));
    CheckEqualsStr('<r s="str" type="true" d="tree" n="42"/>', Run(T, Source),
      'initial template parameters ignored');
    { conflicting entry points }
    T.InitialTemplate := U('main');
    CheckEqualsStr('invalid', Run(T, Source), 'a function and a template');
    T.InitialTemplate := '';
    T.InitialMode := U('m');
    CheckEqualsStr('invalid', Run(T, Source), 'a function and a mode');
    T.InitialMode := '';
    T.SetInitialMatchSelectionXPath(U('//item'));
    CheckEqualsStr('invalid', Run(T, Source), 'a function and a selection');
    T.ClearInitialMatchSelection;
    { the arity is the number of arguments }
    T.ClearFunctionArguments;
    CheckEqualsStr('error XTDE0041', Run(T, Source), 'another arity');
    { a private function, a function in no namespace, a final one }
    T.InitialFunction := U('{urn:f}p');
    CheckEqualsStr('error XTDE0041', Run(T, Source), 'a private function');
    T.InitialFunction := U('f');
    CheckEqualsStr('error XTDE0041', Run(T, Source), 'no namespace');
    T.InitialFunction := U('{urn:f}g');
    CheckEqualsStr('items', Run(T, Source), 'the source as the global context item');
    CheckEqualsStr('error XPDY0002', Run(T, nil), 'no global context item');
    T.InitialFunction := U('{urn:f}seq');
    CheckEqualsStr('1 2', Run(T, Source), 'a final function, atomic values');
    T.InitialFunction := '';
    { the initial template with a required and a tunnel parameter; the
      function arguments are ignored }
    T.AddFunctionArgument(U('ignored'));
    T.InitialTemplate := U('main');
    T.ClearInitialTemplateParameters;
    T.SetInitialTemplateParameter(U('a'), U('tunnel'), True);
    CheckEqualsStr('error XTDE0700', Run(T, Source), 'a required parameter set for the template only as tunnel');
    T.SetInitialTemplateParameter(U('a'), U('1'));
    T.SetInitialTemplateParameterXPath(U('t'), U('1 + 1'), True);
    CheckEqualsStr('<m a="1" t="2"/>', Run(T, nil), 'template parameters');
    T.SetInitialTemplateParameterTree(U('a'), Doc);
    CheckEqualsStr('<m a="" t="2"/>', Run(T, nil), 'a tree replaces the string');
    T.SetInitialMatchSelectionXPath(U('//item'));
    CheckEqualsStr('invalid', Run(T, Source), 'a template and a selection');
    T.ClearInitialMatchSelection;
    T.InitialTemplate := '';
    { the initial mode with a selection and a parameter }
    T.InitialMode := U('m');
    T.ClearInitialTemplateParameters;
    T.SetInitialTemplateParameter(U('a'), U('A'));
    T.SetInitialMatchSelectionXPath(U('//item[@n = 2], //item[@n = 1]'));
    CheckEqualsStr('<i n="2" a="A"/><i n="1" a="A"/>', Run(T, Source), 'a selection');
    T.SetInitialMatchSelectionXPath(U('()'));
    CheckEqualsStr('', Run(T, nil), 'an empty selection without a source');
    T.SetInitialMatchSelectionXPath(U('1'));
    CheckEqualsStr('1', Run(T, Source), 'an atomic value');
    T.SetInitialMatchSelectionXPath(U('1, ''x'', [2, //item[1]]'));
    CheckEqualsStr('1x2<i n="1" a="A"/>', Run(T, Source), 'atomic values and an array');
    T.ClearInitialMatchSelection;
    CheckEqualsStr('<i n="1" a="A"/><i n="2" a="A"/>', Run(T, Source), 'the mode on the source');
    { a required parameter of the initial template, in version 2.0 too }
    Old.LoadFromUtf8(U(
      '<xsl:stylesheet version="2.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">' +
      '<xsl:output omit-xml-declaration="yes"/>' +
      '<xsl:template name="main"><xsl:param name="a" required="yes"/><o a="{$a}"/></xsl:template>' +
      '</xsl:stylesheet>'), U('urn:old'));
    T2 := TLandrixXmlXsltTransformer.Create(Old);
    T2.InitialTemplate := U('main');
    CheckEqualsStr('error XTDE0700', Run(T2, nil), 'version 2.0 without parameters');
    T2.SetInitialTemplateParameter(U('b'), U('1'));
    CheckEqualsStr('error XTDE0700', Run(T2, nil), 'version 2.0 with another parameter');
    T2.SetInitialTemplateParameter(U('a'), U('1'));
    CheckEqualsStr('<o a="1"/>', Run(T2, nil), 'version 2.0 with the parameter');
  finally
    T2.Free;
    T.Free;
    Target.Free;
    Doc.Free;
    Source.Free;
    Old.Free;
    Sheet.Free;
  end;
end;

{ xsl:evaluate through the API: AllowEvaluate is False by default (the
  dynamic error XTDE3175, or the xsl:fallback children), and the compiled
  target expressions a run keeps are bounded: more different strings,
  static contexts and nested evaluations than it keeps give the same
  results. }
procedure TestEvaluate;
var
  Sheet: TLandrixXmlXsltStylesheet;
  T: TLandrixXmlXsltTransformer;
  Source: TLandrixXmlXPathTree;

  function Run(const Mode: string): string;
  begin
    T.SetParameterXPath(U('mode'), U('''' + Mode + ''''));
    try
      Result := LandrixXmlUtf8ToString(T.TransformToUtf8(Source));
    except
      on E: ELandrixXmlXPathError do
        Result := 'error ' + E.XPathCode;
    end;
  end;

begin
  Sheet := TLandrixXmlXsltStylesheet.Create;
  T := nil;
  Source := TLandrixXmlXPathTree.Create;
  try
    Sheet.LoadFromUtf8(U(
      '<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"' + #10 +
      ' xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:f="urn:f" exclude-result-prefixes="xs f">' + #10 +
      '<xsl:output omit-xml-declaration="yes"/>' + #10 +
      '<xsl:param name="mode" select="''plain''"/>' + #10 +
      '<xsl:function name="f:ev" visibility="public"><xsl:param name="s"/>' +
      '<xsl:evaluate xpath="$s"/></xsl:function>' + #10 +
      '<xsl:function name="f:base" visibility="public"><xsl:param name="b"/>' +
      '<xsl:evaluate xpath="''static-base-uri()''" base-uri="{$b}"/></xsl:function>' + #10 +
      '<xsl:template match="/"><r>' + #10 +
      '<xsl:choose>' + #10 +
      '<xsl:when test="$mode = ''plain''"><xsl:evaluate xpath="''count(e) + $n''" context-item="doc">' +
      '<xsl:with-param name="n" select="10"/></xsl:evaluate></xsl:when>' + #10 +
      '<xsl:when test="$mode = ''fallback''"><xsl:evaluate xpath="''1 + 1''">' +
      '<xsl:fallback>fallback</xsl:fallback></xsl:evaluate></xsl:when>' + #10 +
      { more strings than the run keeps }
      '<xsl:when test="$mode = ''strings''"><xsl:variable name="v" as="xs:integer*">' +
      '<xsl:for-each select="1 to 6000, 1 to 6000"><xsl:evaluate xpath="concat(., '' + $k'')">' +
      '<xsl:with-param name="k" select="1"/></xsl:evaluate></xsl:for-each></xsl:variable>' +
      '<xsl:value-of select="sum($v)"/></xsl:when>' + #10 +
      { more static contexts than the run keeps }
      '<xsl:when test="$mode = ''contexts''"><xsl:variable name="v" as="xs:string*">' +
      '<xsl:for-each select="1 to 600, 1 to 600"><xsl:evaluate xpath="''static-base-uri()''"' +
      ' base-uri="http://example.com/{.}"/></xsl:for-each></xsl:variable>' +
      '<xsl:value-of select="count($v), count(distinct-values($v)), $v[600], $v[1200]"/></xsl:when>' + #10 +
      { nested: the inner evaluations while the outer expression runs }
      '<xsl:when test="$mode = ''nested''">' +
      '<xsl:evaluate xpath="''sum(for $i in 1 to 6000 return f:ev(concat($i, '''' + 1'''')))''"/>' +
      '<xsl:text> </xsl:text><xsl:evaluate xpath="''f:ev(''''f:ev(''''''''f:ev(&quot;1 + 2&quot;)'''''''')'''')''"/>' +
      '</xsl:when>' + #10 +
      { no current output URI in the target expression }
      '<xsl:when test="$mode = ''output-uri''"><xsl:value-of select="current-output-uri()"/><xsl:text> </xsl:text>' +
      '<xsl:evaluate xpath="''count(function-lookup(QName(&quot;http://www.w3.org/2005/xpath-functions&quot;,' +
      ' &quot;current-output-uri&quot;), 0)())''"/><xsl:text> </xsl:text>' +
      '<xsl:value-of select="current-output-uri()"/></xsl:when>' + #10 +
      '<xsl:when test="$mode = ''nested-contexts''">' +
      '<xsl:evaluate xpath="''count(distinct-values(for $i in (1 to 600, 1 to 600) return' +
      ' f:base(concat(&quot;http://example.com/&quot;, $i))))''"/>' +
      '</xsl:when>' + #10 +
      '</xsl:choose>' + #10 +
      '</r></xsl:template>' + #10 +
      '</xsl:stylesheet>'), U('file:///s/t.xsl'));
    Source.LoadFromUtf8(U('<doc><e/><e/></doc>'));
    T := TLandrixXmlXsltTransformer.Create(Sheet);
    Check(not T.AllowEvaluate, 'AllowEvaluate is False by default');
    CheckEqualsStr('error XTDE3175', Run('plain'), 'not allowed: XTDE3175');
    CheckEqualsStr('<r>fallback</r>', Run('fallback'), 'not allowed: xsl:fallback');
    T.AllowEvaluate := True;
    CheckEqualsStr('<r>12</r>', Run('plain'), 'allowed');
    CheckEqualsStr('<r>2</r>', Run('fallback'), 'allowed: xsl:fallback ignored');
    CheckEqualsStr('<r>36018000</r>', Run('strings'), 'more strings than a run keeps');
    CheckEqualsStr('<r>1200 600 http://example.com/600 http://example.com/600</r>', Run('contexts'),
      'more static contexts than a run keeps');
    CheckEqualsStr('<r>18009000 3</r>', Run('nested'), 'nested evaluations');
    CheckEqualsStr('<r>600</r>', Run('nested-contexts'), 'nested evaluations with more static contexts');
    T.BaseOutputUri := U('file:///out/r.xml');
    CheckEqualsStr('<r>file:///out/r.xml 0 file:///out/r.xml</r>', Run('output-uri'),
      'no current output URI in the target expression');
    CheckEqualsStr('<r>12</r>', Run('plain'), 'the transformer again');
    T.AllowEvaluate := False;
    CheckEqualsStr('error XTDE3175', Run('nested'), 'not allowed again');
  finally
    T.Free;
    Source.Free;
    Sheet.Free;
  end;
end;

{ the codes of fn:error, xsl:message and xsl:assert in ELandrixXmlXsltError }
procedure TestErrorCodes;
const
  Sheet1 = '<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform" xmlns:my="urn:my">' +
    '<xsl:param name="p"/><xsl:template match="/"><r>' +
    '<xsl:if test="$p = 1"><xsl:value-of select="error(QName(''urn:my'', ''my:one''), ''text'')"/></xsl:if>' +
    '<xsl:if test="$p = 2"><xsl:message terminate="yes" error-code="my:two">text</xsl:message></xsl:if>' +
    '<xsl:if test="$p = 3"><xsl:message terminate="yes" error-code="three">text</xsl:message></xsl:if>' +
    '<xsl:if test="$p = 4"><xsl:message terminate="yes">text</xsl:message></xsl:if>' +
    '</r></xsl:template></xsl:stylesheet>';
var
  Sheet: TLandrixXmlXsltStylesheet;
  T: TLandrixXmlXsltTransformer;
  Source: TLandrixXmlXPathTree;

  procedure CheckRun(const P, Uri, Local, Text: string);
  var
    Raised: Boolean;
  begin
    Raised := False;
    T.SetParameterXPath(U('p'), U(P));
    try
      T.TransformToUtf8(Source);
    except
      on E: ELandrixXmlXsltError do
      begin
        Raised := True;
        CheckEqualsStr(LandrixXmlXPathErrorCodeName(Uri, Local), E.XPathCode, P + ': XPathCode');
        CheckEqualsStr(Uri, E.XPathCodeNamespace, P + ': XPathCodeNamespace');
        CheckEqualsStr(Local, E.XPathCodeLocalName, P + ': XPathCodeLocalName');
        CheckEqualsStr(E.XPathCode + ': ' + Text, Copy(E.Message, 1, Length(E.XPathCode) + 2 + Length(Text)),
          P + ': Message');
      end;
    end;
    Check(Raised, P + ': an error');
  end;

begin
  Sheet := TLandrixXmlXsltStylesheet.Create;
  Source := TLandrixXmlXPathTree.Create;
  T := nil;
  try
    Sheet.LoadFromUtf8(U(Sheet1), U('urn:test'));
    Source.LoadFromUtf8(U('<doc/>'));
    T := TLandrixXmlXsltTransformer.Create(Sheet);
    CheckRun('1', 'urn:my', 'one', 'text');
    CheckRun('2', 'urn:my', 'two', 'terminated by xsl:message: text');
    CheckRun('3', '', 'three', 'terminated by xsl:message: text');
    CheckRun('4', LandrixXmlXPathErrorNamespace, 'XTMM9000', 'terminated by xsl:message: text');
  finally
    T.Free;
    Source.Free;
    Sheet.Free;
  end;
end;

{ XTDE1500: xsl:result-document writes a document the transformation has
  read, or one read after it was written (also when the resolver has
  it); not after an xsl:result-document that failed; another document is
  no error }
procedure TestResultDocumentRead;
const
  Sheet1 = '<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">' +
    '<xsl:output omit-xml-declaration="yes"/><xsl:param name="href"/>' +
    '<xsl:template match="/"><r><xsl:value-of select="doc(''in.xml'')/*/@v"/></r>' +
    '<xsl:result-document href="{$href}"><x/></xsl:result-document></xsl:template>' +
    '<xsl:template name="written"><xsl:result-document href="in.xml"><x/></xsl:result-document>' +
    '<r a="{doc-available(''in.xml'')}"><xsl:value-of select="doc(''in.xml'')/*/@v"/></r></xsl:template>' +
    '<xsl:template name="available"><xsl:result-document href="in.xml"><x/></xsl:result-document>' +
    '<r a="{doc-available(''in.xml'')}"/></xsl:template>' +
    '<xsl:template name="failed"><r a="{doc-available(''none.xml'')}"><xsl:try><xsl:result-document ' +
    'href="in.xml"><xsl:value-of select="1 idiv 0"/></xsl:result-document><xsl:catch/></xsl:try>' +
    '<xsl:value-of select="doc(''in.xml'')/*/@v"/></r></xsl:template></xsl:stylesheet>';
var
  Sheet: TLandrixXmlXsltStylesheet;
  T: TLandrixXmlXsltTransformer;
  Source: TLandrixXmlXPathTree;
  Resolver: TLandrixXmlXsltResolver;

  function Run(const Href: string): string;
  begin
    T.SetParameter(U('href'), U(Href));
    try
      Result := LandrixXmlUtf8ToString(T.TransformToUtf8(Source));
    except
      on E: ELandrixXmlXsltError do
        Result := E.XPathCode;
    end;
  end;

begin
  Sheet := TLandrixXmlXsltStylesheet.Create;
  Source := TLandrixXmlXPathTree.Create;
  Resolver := TLandrixXmlXsltResolver.Create;
  T := nil;
  try
    Resolver.AddUtf8(U('file:///s/in.xml'), U('<d v="1"/>'));
    Sheet.LoadFromUtf8(U(Sheet1), U('file:///s/main.xsl'), Resolver);
    Source.LoadFromUtf8(U('<doc/>'));
    T := TLandrixXmlXsltTransformer.Create(Sheet);
    T.Resolver := Resolver;
    T.BaseOutputUri := U('file:///s/out.xml');
    CheckEqualsStr('<r>1</r>', Run('other.xml'), 'another document');
    CheckEqualsStr('XTDE1500', Run('in.xml'), 'the document read');
    CheckEqualsStr('<r>1</r>', Run('other.xml'), 'the next run');
    T.InitialTemplate := U('written');
    CheckEqualsStr('XTDE1500', Run(''), 'read after it is written');
    T.InitialTemplate := U('available');
    CheckEqualsStr('<r a="false"/>', Run(''), 'doc-available() after it is written');
    T.InitialTemplate := U('failed');
    CheckEqualsStr('<r a="false">1</r>', Run(''), 'read after an xsl:result-document that failed');
  finally
    T.Free;
    Resolver.Free;
    Source.Free;
    Sheet.Free;
  end;
end;

{ an item of a raw result as text: atomic values as TYPE VALUE, an
  element with its name and string value, other nodes with their kind, a
  map or array with its content, a function as such }
function RawText(R: TLandrixXmlXPathResult): string;
var
  I, K, N: Integer;
  Tree: TLandrixXmlXPathTree;

  function Part(P: TLandrixXmlXPathResult): string;
  begin
    try
      Result := RawText(P);
    finally
      P.Free;
    end;
  end;

begin
  Result := '';
  for I := 0 to R.Count - 1 do
  begin
    if I > 0 then
      Result := Result + ', ';
    case R.Kind[I] of
      xikNode:
        begin
          Tree := R.NodeTree(I, N);
          case Tree.Kind[N] of
            xnkDocument: Result := Result + 'document(';
            xnkElement: Result := Result + '<' + LandrixXmlUtf8ToString(Tree.LocalNameUtf8(N)) + '>(';
            xnkAttribute: Result := Result + '@' + LandrixXmlUtf8ToString(Tree.LocalNameUtf8(N)) + '(';
            xnkText: Result := Result + 'text(';
          else
            Result := Result + 'node(';
          end;
          Result := Result + LandrixXmlUtf8ToString(R.StringValueUtf8(I)) + ')';
        end;
      xikMap:
        begin
          Result := Result + '{';
          for K := 0 to R.MapSize(I) - 1 do
            Result := Result + Part(R.MapKey(I, K)) + ': (' + Part(R.MapValue(I, K)) + ')';
          Result := Result + '}';
        end;
      xikArray:
        begin
          Result := Result + '[';
          for K := 0 to R.ArraySize(I) - 1 do
            Result := Result + '(' + Part(R.ArrayMember(I, K)) + ')';
          Result := Result + ']';
        end;
      xikFunction:
        Result := Result + R.TypeName(I);
    else
      Result := Result + R.TypeName(I) + ' ' + LandrixXmlUtf8ToString(R.StringValueUtf8(I));
    end;
  end;
end;

{ TransformToRaw: the raw result of every entry point, no output
  property applied, xsl:result-document, errors }
procedure TestTransformToRaw;
const
  Sheet1 = '<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform" ' +
    'xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:f="urn:f">' +
    '<xsl:output method="json" indent="yes" item-separator="|"/>' +
    '<xsl:template match="/"><xsl:sequence select="doc/@v, 1.5, xs:date(''2026-12-23''), ' +
    'map { ''a'': (1, 2), ''n'': [doc/x, map { 3: ''z'' }] }"/><e><xsl:value-of select="doc/x"/></e>text' +
    '<xsl:sequence select="abs#1, f:add#2"/></xsl:template>' +
    '<xsl:template match="." mode="m"><xsl:param name="p" as="xs:integer" select="0"/>' +
    '<xsl:sequence select="$p, ."/></xsl:template>' +
    '<xsl:template name="t"><xsl:param name="p" as="xs:string"/><xsl:sequence select="$p, count(//x)"/></xsl:template>' +
    '<xsl:template name="empty"/>' +
    '<xsl:template name="raw"><out><xsl:text disable-output-escaping="yes">&lt;b/&gt;</xsl:text></out></xsl:template>' +
    '<xsl:template name="rawdoc"><xsl:document><xsl:text disable-output-escaping="yes">&lt;c/&gt;</xsl:text>' +
    '</xsl:document><xsl:for-each select="/"><xsl:copy><p><xsl:text disable-output-escaping="yes">&lt;d/&gt;' +
    '</xsl:text></p></xsl:copy></xsl:for-each></xsl:template>' +
    '<xsl:template name="secondary"><xsl:result-document href="two.xml" method="xml" indent="no"><two xsl:exclude-result-prefixes="#all"/></xsl:result-document>' +
    '<xsl:sequence select="1"/></xsl:template>' +
    '<xsl:template name="principal"><xsl:result-document method="adaptive" build-tree="{''yes''}" item-separator="-">' +
    '<xsl:sequence select="1, map { ''k'': 2 }"/><p><xsl:text disable-output-escaping="yes">&lt;b/&gt;</xsl:text></p>' +
    '</xsl:result-document></xsl:template>' +
    '<xsl:template name="both"><xsl:sequence select="1"/><xsl:result-document><p/></xsl:result-document></xsl:template>' +
    '<xsl:template name="both2"><xsl:result-document><p/></xsl:result-document><xsl:sequence select="1"/></xsl:template>' +
    '<xsl:template name="fail"><e><xsl:sequence select="1"/></e><xsl:sequence select="map { ''a'': 1 }"/>' +
    '<xsl:result-document href="two.xml"><two/></xsl:result-document>' +
    '<xsl:message>before</xsl:message><xsl:sequence select="error(QName(''urn:f'', ''f:stop''), ''stop'')"/>' +
    '</xsl:template>' +
    '<xsl:function name="f:add" visibility="public"><xsl:param name="a" as="xs:integer"/>' +
    '<xsl:param name="b" as="xs:integer*"/><xsl:sequence select="$a + sum($b), [$b]"/></xsl:function>' +
    '<xsl:function name="f:doc" visibility="public" as="xs:integer"><xsl:sequence select="''1''"/></xsl:function>' +
    '<xsl:function name="f:rd" visibility="public"><xsl:result-document href="x.xml"><x/></xsl:result-document>' +
    '</xsl:function></xsl:stylesheet>';
var
  Sheet: TLandrixXmlXsltStylesheet;
  T: TLandrixXmlXsltTransformer;
  Source: TLandrixXmlXPathTree;
  R: TLandrixXmlXPathResult;
  Local: Integer;

  function Run(ASource: TLandrixXmlXPathTree): string;
  var
    Res: TLandrixXmlXPathResult;
  begin
    try
      Res := T.TransformToRaw(ASource);
      try
        Result := RawText(Res);
      finally
        Res.Free;
      end;
    except
      on E: ELandrixXmlXsltError do
        Result := 'error ' + E.XPathCode;
      on E: ELandrixXmlError do
        if E.Code = xecInvalidArgument then
          Result := 'invalid argument'
        else
          Result := 'other';
    end;
  end;

  function RunTemplate(const Name: string): string;
  begin
    T.InitialTemplate := U(Name);
    Result := Run(Source);
    T.InitialTemplate := '';
  end;

const
  Whole = '@v(7), xs:decimal 1.5, xs:date 2026-12-23, {xs:string a: (xs:integer 1, xs:integer 2)' +
    'xs:string n: ([(<x>(q))({xs:integer 3: (xs:string z)})])}, <e>(q), text(text), function(*), function(*)';
begin
  Sheet := TLandrixXmlXsltStylesheet.Create;
  Source := TLandrixXmlXPathTree.Create;
  T := nil;
  R := nil;
  try
    Sheet.LoadFromUtf8(U(Sheet1), U('urn:test'));
    Source.LoadFromUtf8(U('<doc v="7"><x>q</x></doc>'));
    T := TLandrixXmlXsltTransformer.Create(Sheet);
    T.BaseOutputUri := U('file:///out/one.xml');
    { the source document }
    CheckEqualsStr(Whole, Run(Source), 'the source document');
    { output properties the serialization would reject or use }
    T.SetOutputProperty(U('build-tree'), U('yes'));
    T.SetOutputProperty(U('item-separator'), U('#'));
    CheckEqualsStr(Whole, Run(Source), 'output properties have no effect');
    T.ClearOutputProperties;
    { a node of the source is the source's own }
    R := T.TransformToRaw(Source);
    Check(R.NodeTree(0, Local) = Source, 'a node of the source document');
    CheckEqualsUtf8(U('v'), Source.LocalNameUtf8(Local), 'its index');
    Check(R.NodeTree(4, Local) <> Source, 'a constructed node');
    R.Free;
    R := nil;
    { an initial template }
    T.SetInitialTemplateParameter(U('p'), U('v'));
    CheckEqualsStr('xs:string v, xs:integer 1', RunTemplate('t'), 'an initial template');
    CheckEqualsStr('', RunTemplate('empty'), 'the empty sequence');
    T.InitialTemplate := U('empty');
    R := T.TransformToRaw(nil);
    CheckEquals(0, R.Count, 'the empty sequence: Count');
    R.Free;
    R := nil;
    T.InitialTemplate := '';
    T.ClearInitialTemplateParameters;
    { an initial mode and match selection }
    T.InitialMode := U('m');
    CheckEqualsStr('xs:integer 0, document(q)', Run(Source), 'an initial mode');
    T.SetInitialMatchSelectionXPath(U('doc/x, ''s'', map { 1: 2 }, [3]'));
    T.SetInitialTemplateParameterXPath(U('p'), U('5'));
    CheckEqualsStr('xs:integer 5, <x>(q), xs:integer 5, xs:string s, xs:integer 5, {xs:integer 1: (xs:integer 2)}, ' +
      'xs:integer 5, [(xs:integer 3)]', Run(Source), 'an initial match selection');
    T.SetInitialMatchSelectionXPath(U('()'));
    CheckEqualsStr('', Run(nil), 'an empty selection without a source');
    { an initial function }
    T.InitialFunction := U('{urn:f}add');
    CheckEqualsStr('invalid argument', Run(nil), 'two entry points');
    T.InitialMode := '';
    T.ClearInitialMatchSelection;
    T.AddFunctionArgument(U('3'));
    T.AddFunctionArgumentXPath(U('4, 5'));
    CheckEqualsStr('xs:integer 12, [(xs:integer 4, xs:integer 5)]', Run(nil), 'an initial function');
    T.ClearFunctionArguments;
    CheckEqualsStr('error XTDE0041', Run(nil), 'no function of this arity');
    T.InitialFunction := U('{urn:f}doc');
    CheckEqualsStr('error XTTE0780', Run(nil), 'the declared type of the result');
    T.InitialFunction := U('{urn:f}rd');
    CheckEqualsStr('error XTDE1480', Run(nil), 'xsl:result-document in an initial function');
    T.InitialFunction := '';
    { disable-output-escaping: nothing is serialized }
    CheckEqualsStr('<out>(<b/>)', RunTemplate('raw'), 'disable-output-escaping');
    CheckEqualsStr('document(<c/>), document(<d/>)', RunTemplate('rawdoc'), 'disable-output-escaping below a document node');
    { result documents }
    CheckEqualsStr('xs:integer 1', RunTemplate('secondary'), 'a secondary result document');
    CheckEquals(1, T.ResultDocumentCount, 'it is in ResultDocuments');
    CheckEqualsUtf8(U('<?xml version="1.0" encoding="UTF-8"?><two/>'), T.ResultDocuments[0].SerializeToUtf8,
      'with its output properties');
    CheckEqualsStr('xs:integer 1, {xs:string k: (xs:integer 2)}, <p>(<b/>)', RunTemplate('principal'),
      'the principal result of xsl:result-document');
    CheckEquals(0, T.ResultDocumentCount, 'it is no secondary one');
    CheckEqualsStr('error XTDE1490', RunTemplate('both'), 'templates, then xsl:result-document');
    CheckEqualsStr('error XTDE1490', RunTemplate('both2'), 'xsl:result-document, then templates');
    { an error in the middle of the run }
    CheckEqualsStr('error Q{urn:f}stop', RunTemplate('fail'), 'an error');
    CheckEquals(1, T.MessageCount, 'its messages');
    CheckEquals(0, T.ResultDocumentCount, 'no result documents after an error');
    CheckEqualsStr('error XTDE0040', RunTemplate('none'), 'no such template');
    CheckEqualsStr('error XTDE0040', Run(nil), 'no entry point');
    { the other forms of the result again }
    T.SetOutputProperty(U('method'), U('adaptive'));
    T.InitialTemplate := U('secondary');
    CheckEqualsUtf8(U('1'), T.TransformToUtf8(Source), 'TransformToUtf8 afterwards');
  finally
    R.Free;
    T.Free;
    Source.Free;
    Sheet.Free;
  end;
end;

{ The lifetime of raw results: after other runs, also failed ones, after
  the transformer, the stylesheet and the resolver are freed, in any
  order of freeing; what the run cached (documents, keys, accumulators,
  global variables, parsed XML, a stripped source) }
procedure TestRawLifetime;
const
  Sheet1 = '<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform" ' +
    'xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:f="urn:f">' +
    '<xsl:strip-space elements="*"/><xsl:param name="p" select="1"/><xsl:param name="tree"/>' +
    '<xsl:mode use-accumulators="#all"/><xsl:key name="k" match="x" use="@id"/>' +
    '<xsl:accumulator name="n" initial-value="0"><xsl:accumulator-rule match="x" select="$value + 1"/></xsl:accumulator>' +
    '<xsl:variable name="g" as="element()*"><g><xsl:value-of select="$p"/></g></xsl:variable>' +
    '<xsl:function name="f:add" as="xs:integer"><xsl:param name="a"/><xsl:sequence select="$a + $p"/></xsl:function>' +
    '<xsl:template match="/"><xsl:if test="$p = 3"><xsl:sequence select="$g, doc(''in.xml''), 1 idiv 0"/></xsl:if>' +
    '<xsl:variable name="c" select="$g"/>' +
    '<xsl:sequence select="map { ''source'': key(''k'', ''2''), ''doc'': doc(''in.xml'')/d/i, ''global'': $g, ' +
    '''parsed'': parse-xml(''&lt;q>r&lt;/q>'')/q, ''count'': accumulator-after(''n''), ''tree'': $tree/*, ' +
    '''functions'': [f:add#1, function($a) { $a + count($c) + f:add(1) }, abs#1, f:add(?), key(''k'', ?)] }, $g, *"/>' +
    '</xsl:template></xsl:stylesheet>';
  Spaced = '<doc>'#10'  <x id="1">a</x>'#10'  <x id="2">b</x>'#10'</doc>';

  function Want(const P: string): string;
  begin
    Result := '{xs:string source: (<x>(b))xs:string doc: (<i>(D))xs:string global: (<g>(' + P + '))' +
      'xs:string parsed: (<q>(r))xs:string count: (xs:integer 2)xs:string tree: (<given>(G))' +
      'xs:string functions: ([(function(*))(function(*))(function(*))(function(*))(function(*))])}, ' +
      '<g>(' + P + '), <doc>(ab)';
  end;

var
  Sheet: TLandrixXmlXsltStylesheet;
  T: TLandrixXmlXsltTransformer;
  Resolver: TLandrixXmlXsltResolver;
  Source, Given: TLandrixXmlXPathTree;
  First, Second, Value, Member: TLandrixXmlXPathResult;
  Local, Order: Integer;
begin
  for Order := 0 to 2 do
  begin
    Sheet := TLandrixXmlXsltStylesheet.Create;
    Resolver := TLandrixXmlXsltResolver.Create;
    Source := TLandrixXmlXPathTree.Create;
    Given := TLandrixXmlXPathTree.Create;
    T := nil;
    First := nil;
    Second := nil;
    Value := nil;
    Member := nil;
    try
      Resolver.AddUtf8(U('file:///s/in.xml'), U('<d><i>D</i></d>'));
      Sheet.LoadFromUtf8(U(Sheet1), U('file:///s/main.xsl'), Resolver);
      Source.LoadFromUtf8(U(Spaced));
      Given.LoadFromUtf8(U('<given>G</given>'));
      T := TLandrixXmlXsltTransformer.Create(Sheet);
      T.Resolver := Resolver;
      T.SetParameterTree(U('tree'), Given);
      First := T.TransformToRaw(Source);
      T.SetParameterXPath(U('p'), U('2'));
      Second := T.TransformToRaw(Source);
      { a run that fails after it has made trees, one of another kind }
      T.SetParameterXPath(U('p'), U('3'));
      try
        T.TransformToRaw(Source).Free;
        FailNotRaised('a division by zero');
      except
        on E: ELandrixXmlXsltError do
          CheckEqualsStr('FOAR0001', E.XPathCode, 'a run that fails');
      end;
      CheckEqualsStr(Want('1'), RawText(First), 'the first result after other runs');
      if Order = 0 then
      begin
        { the results before the transformer }
        First.Free;
        First := nil;
        CheckEqualsStr(Want('2'), RawText(Second), 'the second result, the first one freed');
        Second.Free;
        Second := nil;
        T.SetParameterXPath(U('p'), U('4'));
        First := T.TransformToRaw(Source);
        CheckEqualsStr(Want('4'), RawText(First), 'another run, all results freed');
        Continue;
      end;
      T.Free;
      T := nil;
      Sheet.Free;
      Sheet := nil;
      Resolver.Free;
      Resolver := nil;
      CheckEqualsStr(Want('1'), RawText(First), 'the first result, the transformer and stylesheet freed');
      CheckEqualsStr(Want('2'), RawText(Second), 'the second result, the transformer and stylesheet freed');
      { xsl:strip-space: the nodes are those of the run's copy }
      Check((First.NodeTree(2, Local) <> Source) and (First.NodeTree(2, Local) <> nil), 'the stripped source');
      Check(First.NodeTree(2, Local) <> Second.NodeTree(2, Local), 'each run has its own');
      if Order = 1 then
      begin
        { a part keeps the run alive }
        Value := First.MapValue(0, 6);
        First.Free;
        First := nil;
        Member := Value.ArrayMember(0, 1);
        Value.Free;
        Value := nil;
        CheckEqualsStr('function(*)', RawText(Member), 'a member of a value of a freed result');
        Member.Free;
        Member := nil;
        Value := Second.MapValue(0, 2);
        Second.Free;
        Second := nil;
        CheckEqualsStr('<g>(2)', RawText(Value), 'a value of a freed result');
      end
      else
      begin
        { the parts first }
        Value := First.MapValue(0, 3);
        Value.Free;
        Value := nil;
        Second.Free;
        Second := nil;
        CheckEqualsStr(Want('1'), RawText(First), 'the first result, the second one and a part freed');
        { the caller's trees are not touched when a result is freed }
        Source.Free;
        Source := nil;
        Given.Free;
        Given := nil;
      end;
    finally
      Member.Free;
      Value.Free;
      Second.Free;
      First.Free;
      T.Free;
      Given.Free;
      Source.Free;
      Resolver.Free;
      Sheet.Free;
    end;
  end;
end;

{ the example of the README (Transforming with XSLT, the raw result) }
procedure TestRawExample;
const
  TotalsXsl = '<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform" ' +
    'xmlns:t="urn:totals"><xsl:function name="t:totals" visibility="public"><xsl:param name="order"/>' +
    '<xsl:sequence select="map { ''count'': count($order//Item), ''sum'': sum($order//Qty/xs:decimal(.)) }" ' +
    'xmlns:xs="http://www.w3.org/2001/XMLSchema"/></xsl:function></xsl:stylesheet>';
var
  Sheet: TLandrixXmlXsltStylesheet;
  T: TLandrixXmlXsltTransformer;
  Source: TLandrixXmlXPathTree;
  Raw, Key, Value: TLandrixXmlXPathResult;
  I: Integer;
  Lines: string;
begin
  Lines := '';
  Sheet := TLandrixXmlXsltStylesheet.Create;
  Source := TLandrixXmlXPathTree.Create;
  T := nil;
  Raw := nil;
  try
    Sheet.LoadFromUtf8(LandrixXmlStringToUtf8(TotalsXsl), '');
    Source.LoadFromUtf8(U('<Order><Item><Qty>2</Qty></Item><Item><Qty>1.5</Qty></Item></Order>'));
    T := TLandrixXmlXsltTransformer.Create(Sheet);
    T.InitialFunction := '{urn:totals}totals';
    T.AddFunctionArgumentTree(Source);
    Raw := T.TransformToRaw(nil);
    for I := 0 to Raw.MapSize(0) - 1 do
    begin
      Key := Raw.MapKey(0, I);
      Value := Raw.MapValue(0, I);
      try
        Lines := Lines + LandrixXmlUtf8ToString(Key.StringValueUtf8(0)) + ': ' +
          LandrixXmlUtf8ToString(Value.StringValueUtf8(0)) + ' ' + Value.TypeName(0) + ';';
      finally
        Value.Free;
        Key.Free;
      end;
    end;
  finally
    Raw.Free;
    T.Free;
    Source.Free;
    Sheet.Free;
  end;
  CheckEqualsStr('count: 2 xs:integer;sum: 3.5 xs:decimal;', Lines, 'the entries of the map');
end;

{ The strings a caller supplies: invalid UTF-8 and characters XML does
  not allow are rejected; TransformToTree leaves no half of a result }
procedure TestSuppliedText;
var
  Sheet, Unloaded: TLandrixXmlXsltStylesheet;
  T: TLandrixXmlXsltTransformer;
  Source, Target: TLandrixXmlXPathTree;
  Raised: string;

  function Code(Kind: Integer; const Value: TLandrixXmlUtf8): string;
  begin
    Result := '';
    try
      case Kind of
        0: T.SetParameter(U('p'), Value);
        1: T.SetInitialTemplateParameter(U('p'), Value, False);
        2: T.AddFunctionArgument(Value);
        3: Unloaded.SetStaticParameter(U('p'), Value);
      else
        T.SetParameterXPath(U('p'), Value);
      end;
    except
      on E: ELandrixXmlError do
        Result := IntToStr(Ord(E.Code));
    end;
  end;

var
  K: Integer;
begin
  Sheet := TLandrixXmlXsltStylesheet.Create;
  Source := TLandrixXmlXPathTree.Create;
  Target := TLandrixXmlXPathTree.Create;
  Unloaded := TLandrixXmlXsltStylesheet.Create;
  T := nil;
  try
    Sheet.LoadFromUtf8(U(ReviewHead + '<xsl:param name="p"/><xsl:template match="/"><r><xsl:value-of select="$p"/>' +
      '<xsl:value-of select="error()"/></r></xsl:template></xsl:stylesheet>'), '');
    T := TLandrixXmlXsltTransformer.Create(Sheet);
    for K := 0 to 3 do
    begin
      CheckEqualsStr(IntToStr(Ord(xecInvalidArgument)), Code(K, U('a'#12'b')), 'a form feed');
      CheckEqualsStr(IntToStr(Ord(xecInvalidArgument)), Code(K, Utf8Bytes([97, $EF, $BF, $BF])), 'U+FFFF');
      CheckEqualsStr(IntToStr(Ord(xecInvalidUnicode)), Code(K, Utf8Bytes([97, $E4])), 'invalid UTF-8');
      CheckEqualsStr('', Code(K, Utf8Bytes([9, 10, 13, $C3, $A4, $EF, $BF, $BD])), 'allowed characters');
    end;
    T.ClearInitialTemplateParameters;
    T.ClearFunctionArguments;
    Source.LoadFromUtf8(U('<s/>'));
    Raised := '';
    try
      T.TransformToTree(Source, Target);
    except
      on E: ELandrixXmlXPathError do
        Raised := E.XPathCode;
    end;
    CheckEqualsStr('FOER0000', Raised, 'the error of the stylesheet');
    CheckEquals(1, Target.Count, 'the target after an error');
  finally
    T.Free;
    Unloaded.Free;
    Target.Free;
    Source.Free;
    Sheet.Free;
  end;
end;

{ msxsl:node-set(), use-when, a function item and a stylesheet function of
  the name (exsl:node-set: tests/data/xslt exsl-node-set) }
procedure TestNodeSet;
const
  Ns = ' xmlns:msxsl="urn:schemas-microsoft-com:xslt" xmlns:exsl="http://exslt.org/common"';
begin
  CheckEqualsStr('<r>2 true</r>', RunReviewSheet('<xsl:variable name="v"><a/><a/></xsl:variable>' +
    '<xsl:value-of' + Ns + ' select="count(msxsl:node-set($v)/a), function-available(''msxsl:node-set'')"/>'),
    'msxsl:node-set');
  CheckEqualsStr('<r>1</r>', RunReviewSheet('<xsl:if' + Ns + ' use-when="function-available(''exsl:node-set'', 1) and ' +
    'function-available(''msxsl:node-set'') and not(function-available(''node-set'')) and' +
    ' count(exsl:node-set((1, 2))) + count(msxsl:node-set#1(3)) = 3" test="true()">1</xsl:if>'), 'use-when');
  CheckEqualsStr('<r>1 2</r>', RunReviewSheet('<xsl:value-of' + Ns +
    ' select="let $f := exsl:node-set#1 return $f((1, 2))"/>'), 'a function item');
  CheckEqualsStr('<r><b/>own</r>', RunReviewSheet('<b/><xsl:value-of' + Ns + ' select="exsl:node-set(1)"/>' +
    '</r></xsl:template><xsl:function name="exsl:node-set"' + Ns + '><xsl:param name="x"/>own</xsl:function>' +
    '<xsl:template name="n"><r>'), 'a stylesheet function');
end;

{ doc() of a file whose name has a space: the URI has %20 }
procedure TestSpaceInFileName;
const
  FileName = 'landrix xml test.xml';
var
  Folder: string;
  Sheet: TLandrixXmlXsltStylesheet;
  T: TLandrixXmlXsltTransformer;
  Source: TLandrixXmlXPathTree;
  F: TFileStream;
  S: TLandrixXmlUtf8;
begin
  Sheet := TLandrixXmlXsltStylesheet.Create;
  Source := TLandrixXmlXPathTree.Create;
  T := nil;
  { the folder of the program: other test programs run at the same time }
  Folder := ExtractFilePath(ExpandFileName(ParamStr(0)));
  try
    F := TFileStream.Create(Folder + FileName, fmCreate);
    try
      S := U('<d/>');
      F.WriteBuffer(PAnsiChar(S)^, Length(S));
    finally
      F.Free;
    end;
    Sheet.LoadFromUtf8(U(ReviewHead + '<xsl:template match="/"><r><xsl:value-of select="' +
      'for $d in doc(''' + FileName + ''') return (name($d/*), tokenize(document-uri($d), ''/'')[last()], ' +
      'tokenize(base-uri($d), ''/'')[last()])"/></r></xsl:template></xsl:stylesheet>'),
      LandrixXmlFileUri(Folder + 't.xsl'));
    Source.LoadFromUtf8(U('<s/>'));
    T := TLandrixXmlXsltTransformer.Create(Sheet);
    CheckEqualsUtf8(U('<r>d landrix%20xml%20test.xml landrix%20xml%20test.xml</r>'), T.TransformToUtf8(Source), 'the URIs');
  finally
    T.Free;
    Source.Free;
    Sheet.Free;
    DeleteFile(Folder + FileName);
  end;
end;

procedure Register;
begin
  RegisterTest('Xslt.Invocation', TestInvocation);
  RegisterTest('Xslt.FileUris', TestFileUris);
  RegisterTest('Xslt.MatchLimit', TestMatchLimit);
  RegisterTest('Xslt.InitialMode', TestInitialMode);
  RegisterTest('Xslt.PackageInitial', TestPackageInitial);
  RegisterTest('Xslt.NestedPattern', TestNestedPattern);
  RegisterTest('Xslt.PatternPositions', TestPatternPositions);
  RegisterTest('Xslt.KeysOutsideCodePage', TestKeysOutsideCodePage);
  RegisterTest('Xslt.Cases', TestCases);
  RegisterTest('Xslt.Api', TestApi);
  RegisterTest('Xslt.StaticParameters', TestStaticParameters);
  RegisterTest('Xslt.NoSource', TestNoSource);
  RegisterTest('Xslt.FunctionItemLifetime', TestFunctionItemLifetime);
  RegisterTest('Xslt.FunctionItemMessages', TestFunctionItemMessages);
  RegisterTest('Xslt.MapArrayMessagesAndParameters', TestMapArrayMessagesAndParameters);
  RegisterTest('Xslt.Messages', TestMessages);
  RegisterTest('Xslt.SystemProperty', TestSystemProperty);
  RegisterTest('Xslt.DynamicEvaluationProperty', TestDynamicEvaluationProperty);
  RegisterTest('Xslt.Xslt30Functions', TestXslt30Functions);
  RegisterTest('Xslt.ElementTable', TestElementTable);
  RegisterTest('Xslt.NextMatchInAnalyzeString', TestNextMatchInAnalyzeString);
  RegisterTest('Xslt.ResultDocuments', TestResultDocuments);
  RegisterTest('Xslt.RawOutputEncoding', TestRawOutputEncoding);
  RegisterTest('Xslt.TryResultDocuments', TestTryResultDocuments);
  RegisterTest('Xslt.TryContent', TestTryContent);
  RegisterTest('Xslt.Assertions', TestAssertions);
  RegisterTest('Xslt.GlobalContextItem', TestGlobalContextItem);
  RegisterTest('Xslt.RawOutput', TestRawOutput);
  RegisterTest('Xslt.TransformToRaw', TestTransformToRaw);
  RegisterTest('Xslt.RawLifetime', TestRawLifetime);
  RegisterTest('Xslt.RawExample', TestRawExample);
  RegisterTest('Xslt.Rejected', TestRejected);
  RegisterTest('Xslt.RawUnsupported', TestRawUnsupported);
  RegisterTest('Xslt.NamespaceNodesRaw', TestNamespaceNodesRaw);
  RegisterTest('Xslt.NumberFormatUnsupported', TestNumberFormatUnsupported);
  RegisterTest('Xslt.ByteOrderMark', TestByteOrderMark);
  RegisterTest('Xslt.NamesOutsideCodePage', TestNamesOutsideCodePage);
  RegisterTest('Xslt.NonNameCharacter', TestNonNameCharacter);
  RegisterTest('Xslt.DocumentWithoutBase', TestDocumentWithoutBase);
  RegisterTest('Xslt.StackBudget', TestStackBudget);
  RegisterTest('Xslt.DeepApiTree', TestDeepApiTree);
  RegisterTest('Xslt.StackDefault', TestStackDefault);
  RegisterTest('Xslt.ManyAttributesCopy', TestManyAttributesCopy);
  RegisterTest('Xslt.RuntimeReviewEdges', TestRuntimeReviewEdges);
  RegisterTest('Xslt.OutputReviewEdges', TestOutputReviewEdges);
  RegisterTest('Xslt.CompilerReviewEdges', TestCompilerReviewEdges);
  RegisterTest('Xslt.StaticErrors', TestStaticErrors);
  RegisterTest('Xslt.BindWithoutCopy', TestBindWithoutCopy);
  RegisterTest('Xslt.Packages', TestPackages);
  RegisterTest('Xslt.PackageSources', TestPackageSources);
  RegisterTest('Xslt.Accept', TestAccept);
  RegisterTest('Xslt.Override', TestOverride);
  RegisterTest('Xslt.ModeOverride', TestModeOverride);
  RegisterTest('Xslt.Accumulators', TestAccumulators);
  RegisterTest('Xslt.Merge', TestMerge);
  RegisterTest('Xslt.Evaluate', TestEvaluate);
  RegisterTest('Xslt.ErrorCodes', TestErrorCodes);
  RegisterTest('Xslt.ResultDocumentRead', TestResultDocumentRead);
  RegisterTest('Xslt.SuppliedText', TestSuppliedText);
  RegisterTest('Xslt.NodeSet', TestNodeSet);
  RegisterTest('Xslt.SpaceInFileName', TestSpaceInFileName);
end;

end.
