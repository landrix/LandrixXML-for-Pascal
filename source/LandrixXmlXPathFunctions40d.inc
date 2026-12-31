{ LandrixXml - dependency-free XML library for Delphi and Free Pascal.

  Copyright (c) 2026 Landrix Software
  Licensed under the MIT License. See the LICENSE file in the project root
  or https://opensource.org/licenses/MIT for the full license text.

  Part of LandrixXmlXPathEval: the options that XPath 4.0 adds to the
  functions of XPath 3.1 that read and write documents and text (profile
  xppXPath40 only; F&O 4.0 and Serialization 4.0, drafts of 16 December
  2026): the parameters of fn:serialize, the options of fn:doc,
  fn:doc-available, fn:parse-xml, fn:parse-xml-fragment and the
  fn:unparsed-text functions; fn:unparsed-binary and fn:generate-id. }

{ --- fn:serialize ------------------------------------------------------------ }

{ the value of indent-unit: tabs (also written as \t) or spaces; False for
  another one }
function IndentUnitOf(const S: TLandrixXmlUtf8; out Text: TLandrixXmlUtf8): Boolean;
var
  I: Integer;
begin
  Text := '';
  I := 1;
  while I <= Length(S) do
  begin
    if (S[I] = '\') and (I < Length(S)) and (S[I + 1] = 't') then
    begin
      Text := Text + #9;
      Inc(I);
    end
    else
      Text := Text + Copy(S, I, 1);
    Inc(I);
  end;
  Result := True;
  for I := 1 to Length(Text) do
    if not (Text[I] in [#9, ' ']) or (Text[I] <> Text[1]) then
      Result := False;
end;

{ the value of line-ending: CR LF, CR or LF (also written as \r and \n);
  False for another one }
function LineEndingOf(const S: TLandrixXmlUtf8; out Text: TLandrixXmlUtf8): Boolean;
var
  I: Integer;
begin
  Text := '';
  I := 1;
  while I <= Length(S) do
  begin
    if (S[I] = '\') and (I < Length(S)) and (S[I + 1] in ['r', 'n']) then
    begin
      if S[I + 1] = 'r' then
        Text := Text + #13
      else
        Text := Text + #10;
      Inc(I);
    end
    else
      Text := Text + Copy(S, I, 1);
    Inc(I);
  end;
  Result := (Text = #13#10) or (Text = #13) or (Text = #10);
end;

{ the parameters that Serialization 4.0 adds, as they are given to the
  serializer: Name (one of these) with the value V, a Boolean one yes or
  no; False for a value it does not allow. Each is also kept as a value
  (TXPathOutputProperties.TakeValues) }
function SetParameter40(Props: TXPathOutputProperties; const Name, V: TLandrixXmlUtf8): Boolean;
var
  Text: TLandrixXmlUtf8;
begin
  Result := True;
  Props.SetValue(Name, V);
  if Name = 'canonical' then
    Props.Canonical := V = 'yes'
  else if Name = 'indent-attributes' then
    Props.WrapAttributes := V = 'yes'
  else if Name = 'indent-unit' then
  begin
    Result := IndentUnitOf(V, Props.IndentUnit);
    Props.HasUnit := True;
  end
  else if Name = 'line-ending' then
  begin
    Result := LineEndingOf(V, Text);
    Props.SetValue(Name, Text);
  end;
end;

{ the parameters that Serialization 4.0 adds: 1 a Boolean one, 2 a string,
  0 another name }
function ParameterKind40(const Name: TLandrixXmlUtf8): Integer;
begin
  if (Name = 'canonical') or (Name = 'escape-solidus') or (Name = 'indent-attributes') or (Name = 'json-lines') or
    (Name = 'csv-header') then
    Result := 1
  else if (Name = 'indent-unit') or (Name = 'line-ending') or (Name = 'csv-separator') or
    (Name = 'csv-quote-character') then
    Result := 2
  else
    Result := 0;
end;

{ the output properties of XSLT 4.0 (their values, as xsl:output and
  xsl:result-document give them) made what the serializer uses }
procedure OutputRules40(Props: TXPathOutputProperties);
const
  Names: array[0..3] of string = ('canonical', 'indent-attributes', 'indent-unit', 'line-ending');
var
  I: Integer;
  Name, V: TLandrixXmlUtf8;
begin
  Props.Rules40 := True;
  for I := Low(Names) to High(Names) do
  begin
    Name := LandrixXmlStringToUtf8(Names[I]);
    if Props.Has(Name) then
    begin
      V := Props.Value(Name, '');
      if not SetParameter40(Props, Name, V) then
        FailParams('SEPM0016', Names[I] + ' "' + LandrixXmlEscapeForMessage(V, 60) + '" is not a valid value');
    end;
  end;
end;

{ The parameters of fn:serialize given as a map that Serialization 4.0
  adds; an entry with another name is XPTY0004 (the option parameter
  conventions of XPath 4.0). Those of the csv method, checked by
  SerializeCsv40, have no effect on the others. }
procedure TLandrixXmlXPathEvaluator.ReadSerializationMap40(const Params: TLandrixXmlXPathItem; AProps: TObject);
const
  Booleans = 5;
  Strings = 9;
  Names: array[0..30] of string = ('canonical', 'escape-solidus', 'indent-attributes', 'json-lines', 'csv-header',
    'indent-unit', 'line-ending', 'csv-separator', 'csv-quote-character',
    'method', 'allow-duplicate-names', 'byte-order-mark', 'cdata-section-elements', 'doctype-public',
    'doctype-system', 'encoding', 'escape-uri-attributes', 'html-version', 'include-content-type', 'indent',
    'item-separator', 'json-node-output-method', 'media-type', 'normalization-form', 'omit-xml-declaration',
    'standalone', 'suppress-indentation', 'undeclare-prefixes', 'use-character-maps', 'version', 'build-tree');
var
  Fields: TLandrixXmlXPathSequences;
  V: TLandrixXmlXPathSequence;
  I: Integer;
  S: TLandrixXmlUtf8;
begin
  ReadRecord40(Params, Names, 'serialize()', Fields);
  for I := 0 to Strings - 1 do
    if Fields[I].Count > 0 then
    begin
      if I < Booleans then
      begin
        S := 'no';
        if OptionFlag40(Fields[I], 'serialize()') then
          S := 'yes';
      end
      else
      begin
        V := ConvertTo(Fields[I], ParsedType('xs:string?'), 'serialize()', False);
        if V.Count = 0 then
          Continue;
        S := V.Items[0].Text;
      end;
      if not SetParameter40(TXPathOutputProperties(AProps), LandrixXmlStringToUtf8(Names[I]), S) then
        FailParams('SEPM0016', Names[I] + ' "' + LandrixXmlEscapeForMessage(S, 60) + '" is not a valid value');
    end;
end;

{ A parameter element with the local name L and the value V that
  Serialization 4.0 adds; False for another name }
function ReadParameter40(const L, V: TLandrixXmlUtf8; Props: TXPathOutputProperties): Boolean;
var
  T: TLandrixXmlUtf8;
begin
  Result := ParameterKind40(L) > 0;
  if not Result then
  begin
    T := Trimmed(V);
    Result := (L = 'method') and ((T = 'csv') or (T = 'Q{}csv'));
    if Result then
      Props.SetValue(L, 'csv');
    Exit;
  end;
  T := V;
  if ParameterKind40(L) = 1 then
  begin
    T := Trimmed(V);
    if (T = 'true') or (T = '1') then
      T := 'yes'
    else if (T = 'false') or (T = '0') then
      T := 'no';
    if (T <> 'yes') and (T <> 'no') then
      FailParams('SEPM0017', LandrixXmlUtf8ToString(L) + '="' + LandrixXmlEscapeForMessage(V, 60) +
        '" is not a valid value');
  end;
  if not SetParameter40(Props, L, T) then
    FailParams('SEPM0016', LandrixXmlUtf8ToString(L) + '="' + LandrixXmlEscapeForMessage(V, 60) +
      '" is not a valid value');
end;

{ What the parameters of fn:serialize are where none is given: indent no;
  html-version 5 (the html method: unless the parameter version is given,
  xhtml: always). SEPM0009 comes before the check of the XML version. }
procedure DefaultParameters40(Props: TXPathOutputProperties);
var
  Method: TLandrixXmlUtf8;
begin
  Method := Props.Value('method', '');
  if not Props.Has('indent') then
    Props.SetValue('indent', 'no');
  if not Props.Has('html-version') and ((Method <> 'html') or not Props.Has('version')) then
    Props.SetValue('html-version', '5');
  if ((Method = 'xml') or (Method = 'xhtml')) and not Props.Canonical and
    (Props.Value('omit-xml-declaration', 'no') = 'yes') and Props.Has('doctype-system') and
    IsVersionNum(Trimmed(Props.Value('version', '1.0'))) and (Trimmed(Props.Value('version', '1.0')) <> '1.0') then
    Fail('SEPM0009', 'serialize(): omit-xml-declaration conflicts with doctype-system and the version');
end;

{ S, the whole output, with the parameter line-ending: each line feed in it
  replaced (not with json-lines, whose lines end with a line feed) }
function LineEndings40(const S: TLandrixXmlUtf8; Props: TXPathOutputProperties): TLandrixXmlUtf8;
var
  Ending: TLandrixXmlUtf8;
  B: TTextBuffer;
  I, Start: Integer;
begin
  Result := S;
  Ending := Props.Value('line-ending', #10);
  if (Ending = #10) or Props.Canonical and (Props.Value('method', '') <> 'html') and
    (Props.Value('method', '') <> 'text') and (Props.Value('method', '') <> 'csv') or
    (Props.Value('method', '') = 'json') and (Props.Value('json-lines', 'no') = 'yes') then
    Exit;
  BufInit(B, MaxBufOutput);
  Start := 1;
  for I := 1 to TextLen(S) do
    if S[I] = #10 then
    begin
      BufAdd(B, PAnsiChar(S) + Start - 1, I - Start);
      BufAdd(B, PAnsiChar(Ending), Integer(Length(Ending)));
      Start := I + 1;
    end;
  BufAdd(B, PAnsiChar(S) + Start - 1, TextLen(S) + 1 - Start);
  Result := BufText(B);
end;

{ the parameter json-lines: each item of Values as a JSON text of its own,
  separated by line feeds }
function TLandrixXmlXPathEvaluator.SerializeJsonLines40(const Values: TLandrixXmlXPathSequence;
  AProps: TObject): TLandrixXmlUtf8;
var
  B: TTextBuffer;
  I: Integer;
  S: TLandrixXmlUtf8;
begin
  BufInit(B, MaxBufOutput);
  for I := 0 to Values.Count - 1 do
  begin
    if I > 0 then
      BufChar(B, #10);
    S := SerializeJson(SingleSeq(Values.Items[I]), AProps);
    BufAdd(B, PAnsiChar(S), TextLen(S));
  end;
  Result := BufText(B);
end;

{ A node in the json method of Serialization 4.0: serialized with the
  method Method and omit-xml-declaration yes; with canonical all the
  other parameters are those of Props, else none }
function TLandrixXmlXPathEvaluator.SerializeNodeText40(Node: Integer; const Method: TLandrixXmlUtf8;
  AProps: TObject): TLandrixXmlUtf8;
var
  Props: TXPathOutputProperties;
  Tree: TLandrixXmlXPathTree;
begin
  Tree := nil;
  Props := TXPathOutputProperties(AProps);
  if Props.Canonical then
    Props := Props.Clone
  else
  begin
    Props := TXPathOutputProperties.Create;
    Props.Rules40 := True;
    Props.SetValue('html-version', '5');
    Props.SetValue('indent', 'no');
  end;
  try
    Props.SetValue('method', Method);
    Props.SetValue('omit-xml-declaration', 'yes');
    try
      CheckOutputSettings(Props, Method, False);
      Tree := TLandrixXmlXPathTree.Create;
      Tree.BeginBuild(True);
      CopyNodeInto(Tree, Node);
      Tree.EndBuild;
      Result := SerializeTreeText(Tree, Props, nil);
    except
      on E: ELandrixXmlError do
      begin
        SerializeError(E);
        raise;
      end;
    end;
  finally
    Tree.Free;
    Props.Free;
  end;
end;

{ The number D as canonical JSON writes it (RFC 8785 section 3.2.2.3, the
  form of ECMAScript): the fewest digits that read back as D, plain from
  1e-6 to below 1e21, else with an exponent and its sign; 0 also for -0 }
function CanonicalNumber(const D: TLandrixXmlDouble): TLandrixXmlUtf8;
var
  S, Digits, Sign: TLandrixXmlUtf8;
  E, Exp, Point: Integer;
begin
  if LandrixXmlDoubleIsZero(D) then
  begin
    Result := '0';
    Exit;
  end;
  { "-D.DDDe-7" }
  S := AdaptiveDouble(D, 1);
  Sign := '';
  if S[1] = '-' then
  begin
    Sign := '-';
    Delete(S, 1, 1);
  end;
  E := 1;
  while S[E] <> 'e' do
    Inc(E);
  Digits := Copy(S, 1, 1) + Copy(S, 3, E - 3);
  while (Length(Digits) > 1) and (Digits[Length(Digits)] = '0') do
    SetLength(Digits, Length(Digits) - 1);
  Exp := StrToInt(LandrixXmlUtf8ToString(Copy(S, E + 1, MaxInt)));
  Point := Exp + 1;
  if (Point > 21) or (Point < -5) then
  begin
    Result := Sign + Copy(Digits, 1, 1);
    if Length(Digits) > 1 then
      Result := Result + '.' + Copy(Digits, 2, MaxInt);
    if Exp > 0 then
      Result := Result + 'e+'
    else
      Result := Result + 'e';
    Result := Result + LandrixXmlStringToUtf8(IntToStr(Exp));
  end
  else if Point <= 0 then
    Result := Sign + '0.' + JsonZeros(-Point) + Digits
  else if Point >= Length(Digits) then
    Result := Sign + Digits + JsonZeros(Point - Integer(Length(Digits)))
  else
    Result := Sign + Copy(Digits, 1, Point) + '.' + Copy(Digits, Point + 1, MaxInt);
end;

{ < 0, 0 or > 0 for the string A before, the same as or after B by UTF-16
  code units: as the bytes of UTF-8, but the characters of U+E000 to
  U+FFFF (lead bytes $EE and $EF) after those beyond U+FFFF ($F0 to $F4) }
function CompareUtf16Units(const A, B: TLandrixXmlUtf8): Integer;
var
  I, N, X, Y: Integer;
begin
  N := Length(A);
  if Length(B) < N then
    N := Length(B);
  for I := 1 to N do
    if A[I] <> B[I] then
    begin
      X := Ord(A[I]);
      Y := Ord(B[I]);
      if X in [$EE, $EF] then
        Inc(X, $10);
      if Y in [$EE, $EF] then
        Inc(Y, $10);
      Result := X - Y;
      Exit;
    end;
  Result := Length(A) - Length(B);
end;

{ the entries of a map in the order of canonical JSON: by the UTF-16 code
  units of Names, their keys as strings (a merge sort of positions) }
procedure SortEntries40(const Names: TLandrixXmlUtf8Array; var Keys: TLandrixXmlXPathItems;
  var Values: TArrayMembers);
var
  Order, Spare: TLandrixXmlXPathIntArray;
  OldKeys: TLandrixXmlXPathItems;
  OldValues: TArrayMembers;
  N, I: Integer;

  { Order[Lo .. Hi] sorted }
  procedure Sort(Lo, Hi: Integer);
  var
    Mid, A, B, K: Integer;
  begin
    if Lo >= Hi then
      Exit;
    Mid := Lo + (Hi - Lo) div 2;
    Sort(Lo, Mid);
    Sort(Mid + 1, Hi);
    A := Lo;
    B := Mid + 1;
    for K := Lo to Hi do
      if (B > Hi) or (A <= Mid) and (CompareUtf16Units(Names[Order[A]], Names[Order[B]]) <= 0) then
      begin
        Spare[K] := Order[A];
        Inc(A);
      end
      else
      begin
        Spare[K] := Order[B];
        Inc(B);
      end;
    for K := Lo to Hi do
      Order[K] := Spare[K];
  end;

begin
  Order := nil;
  Spare := nil;
  OldKeys := nil;
  OldValues := nil;
  N := Integer(Length(Keys));
  if N < 2 then
    Exit;
  SetLength(Order, N);
  SetLength(Spare, N);
  for I := 0 to N - 1 do
    Order[I] := I;
  Sort(0, N - 1);
  OldKeys := Keys;
  OldValues := Values;
  Keys := nil;
  Values := nil;
  SetLength(Keys, N);
  SetLength(Values, N);
  for I := 0 to N - 1 do
  begin
    Keys[I] := OldKeys[Order[I]];
    Values[I] := OldValues[Order[I]];
  end;
end;

{ --- the options of fn:doc and fn:parse-xml ---------------------------------- }

{ an option of type xs:boolean; False for none }
function TLandrixXmlXPathEvaluator.OptionFlag40(const Field: TLandrixXmlXPathSequence; const Name: string): Boolean;
var
  V: TLandrixXmlXPathSequence;
begin
  Result := False;
  if Field.Count = 0 then
    Exit;
  V := ConvertTo(Field, ParsedType('xs:boolean?'), Name, False);
  Result := (V.Count > 0) and ItemBoolean(V.Items[0]);
end;

const
  XIncludeNamespace = 'http://www.w3.org/2001/XInclude';

{ whether S names a type as the option xsd-validation has it: "type" and
  an EQName with a URI in braces }
function IsTypeOption(const S: TLandrixXmlUtf8): Boolean;
begin
  Result := (Copy(S, 1, 7) = 'type Q{') and ((Copy(S, 8, 1) = '}') and XPathClarkNamesOk(Copy(S, 9, MaxInt)) or
    XPathClarkNamesOk(Copy(S, 7, MaxInt)));
end;

{ The options of fn:doc and fn:doc-available (Id), fn:parse-xml and
  fn:parse-xml-fragment. Failure: '' or the code of an option asking for
  what the library does not have (validation by a DTD, an XML Schema);
  use-xsi-schema-location matters with a validation only; retain-location
  is a request that may be ignored; stable: the same document is given in
  any case. }
procedure TLandrixXmlXPathEvaluator.ReadParseOptions40(const Options: TLandrixXmlXPathSequence;
  Id: TLandrixXmlXPathFunctionId; const Name: string; out Base: TLandrixXmlUtf8;
  out Strip: TLandrixXmlXPathStripSpace; out Trust, XInclude: Boolean; out Failure: string);
const
  Parse: array[0..7] of string = ('!strip-space', '!retain-location', '!base-uri', '!trust-external',
    '!dtd-validation', '!xinclude', '!xsd-validation', '!use-xsi-schema-location');
  Fragment: array[0..2] of string = ('!strip-space', '!retain-location', '!base-uri');
  Doc: array[0..7] of string = ('!strip-space', '!retain-location', '!stable', '!trust-external',
    '!dtd-validation', '!xinclude', '!xsd-validation', '!use-xsi-schema-location');
  { document() of XSLT }
  Document: array[0..9] of string = ('!strip-space', '!retain-location', '!stable', '!trust-external',
    '!dtd-validation', '!xinclude', '!xsd-validation', '!use-xsi-schema-location', '!base-uri', '!schema');
var
  Fields: TLandrixXmlXPathSequences;
  S: TLandrixXmlUtf8;
begin
  Base := FExpr.BaseUri;
  if Id = xfnDocument then
    Base := '';
  Strip := xspConditional;
  Trust := False;
  XInclude := False;
  Failure := '';
  if Options.Count = 0 then
    Exit;
  if Id = xfnParseXmlFragment then
    ReadRecord40(Options.Items[0], Fragment, Name, Fields)
  else if Id = xfnParseXml then
    ReadRecord40(Options.Items[0], Parse, Name, Fields)
  else if Id = xfnDocument then
    ReadRecord40(Options.Items[0], Document, Name, Fields)
  else
    ReadRecord40(Options.Items[0], Doc, Name, Fields);
  S := OptionText40(Fields[0], ['conditional', 'all', 'none'], 'strip-space', Name);
  if S = 'all' then
    Strip := xspAll
  else if S = 'none' then
    Strip := xspNone;
  OptionFlag40(Fields[1], Name);
  if (Id = xfnDocument) and (Fields[8].Count > 0) then
    Base := HrefAgainst(ConvertTo(Fields[8], ParsedType('xs:anyURI'), Name, False).Items[0].Text, FExpr.BaseUri);
  if (Id = xfnDoc) or (Id = xfnDocAvailable) or (Id = xfnDocument) then
    OptionFlag40(Fields[2], Name)
  else if Fields[2].Count > 0 then
    Base := HrefAgainst(ConvertTo(Fields[2], ParsedType('xs:anyURI'), Name, False).Items[0].Text, Base);
  if Id = xfnParseXmlFragment then
    Exit;
  Trust := OptionFlag40(Fields[3], Name);
  XInclude := OptionFlag40(Fields[5], Name);
  OptionFlag40(Fields[7], Name);
  if Fields[6].Count > 0 then
  begin
    S := ConvertTo(Fields[6], ParsedType('xs:string'), Name, False).Items[0].Text;
    if (S = 'strict') or (S = 'lax') or IsTypeOption(S) then
      Failure := 'FODC0009'
    else if S <> 'skip' then
      Failure := 'FODC0008';
  end;
  if OptionFlag40(Fields[4], Name) then
    Failure := 'FODC0013';
end;

procedure FailOption40(const Code, Name: string);
begin
  if Code = 'FODC0008' then
    Fail(Code, Name + ': the option xsd-validation has none of its values')
  else if Code = 'FODC0009' then
    Fail(Code, Name + ': there is no validation by an XML Schema')
  else
    Fail(Code, Name + ': there is no validation by a DTD');
end;

{ FODC0013 for a tree with an element xi:include, where the option xinclude
  asks to process it }
function HasXInclude(Tree: TLandrixXmlXPathTree): Boolean;
var
  I: Integer;
begin
  Result := True;
  for I := 0 to Tree.Count - 1 do
    if (Tree.Kind[I] = xnkElement) and (Tree.LocalNameUtf8(I) = 'include') and
      (Tree.NamespaceUriUtf8(I) = XIncludeNamespace) then
      Exit;
  Result := False;
end;

{ A copy of the document Source without its text nodes of white space only,
  but those in the scope of xml:space="preserve" }
function StrippedTree40(Source: TLandrixXmlXPathTree): TLandrixXmlXPathTree;
var
  Prefixes, Uris: TLandrixXmlUtf8Array;
  Ends: array of Integer;
  Keep: array of Boolean;
  I, K, Depth: Integer;
  Kept: Boolean;
  S: TLandrixXmlUtf8;
begin
  Ends := nil;
  Keep := nil;
  Depth := 0;
  Result := TLandrixXmlXPathTree.Create;
  try
    Result.BeginBuild(True);
    I := 1;
    while I < Source.Count do
    begin
      while (Depth > 0) and (I > Ends[Depth - 1]) do
      begin
        Result.BuildEndElement;
        Dec(Depth);
      end;
      Kept := (Depth > 0) and Keep[Depth - 1];
      case Source.Kind[I] of
        xnkElement:
          begin
            Result.BuildStartElement(Source.NamespaceUriUtf8(I), Source.PrefixUtf8(I), Source.LocalNameUtf8(I));
            Source.GetDeclarations(I, Prefixes, Uris);
            for K := 0 to Integer(Length(Prefixes)) - 1 do
              if (Prefixes[K] <> '') or (Uris[K] <> '') or (Depth > 0) then
                Result.BuildNamespace(Prefixes[K], Uris[K]);
            for K := I + 1 to I + Source.AttributeCount[I] do
            begin
              S := Source.ValueUtf8(K);
              Result.BuildAttribute(Source.NamespaceUriUtf8(K), Source.PrefixUtf8(K), Source.LocalNameUtf8(K), S);
              if (Source.LocalNameUtf8(K) = 'space') and (Source.NamespaceUriUtf8(K) = LandrixXmlNamespaceXml) then
              begin
                if S = 'preserve' then
                  Kept := True
                else if S = 'default' then
                  Kept := False;
              end;
            end;
            if Depth = Length(Ends) then
            begin
              SetLength(Ends, 2 * Depth + 8);
              SetLength(Keep, 2 * Depth + 8);
            end;
            Ends[Depth] := Source.SubtreeEnd[I];
            Keep[Depth] := Kept;
            Inc(Depth);
            Inc(I, Source.AttributeCount[I]);
          end;
        xnkText:
          begin
            S := Source.ValueUtf8(I);
            if Kept or (Trimmed(S) <> '') then
              Result.BuildText(S);
          end;
        xnkComment:
          Result.BuildComment(Source.ValueUtf8(I));
        xnkProcessingInstruction:
          Result.BuildProcessingInstruction(Source.LocalNameUtf8(I), Source.ValueUtf8(I));
      end;
      Inc(I);
    end;
    while Depth > 0 do
    begin
      Result.BuildEndElement;
      Dec(Depth);
    end;
    Result.EndBuild;
    Result.BaseUri := Source.BaseUri;
  except
    Result.Free;
    raise;
  end;
end;

procedure TLandrixXmlXPathEvaluator.DocumentOptions40(const Options: TLandrixXmlXPathSequence;
  out Base: TLandrixXmlUtf8; out Strip: TLandrixXmlXPathStripSpace; out XInclude: Boolean);
var
  Trust: Boolean;
  Code: string;
begin
  ReadParseOptions40(Options, xfnDocument, 'document()', Base, Strip, Trust, XInclude, Code);
  if Code <> '' then
    FailOption40(Code, 'document()');
end;

procedure TLandrixXmlXPathEvaluator.CheckNoXInclude40(Node: Integer; const Name: string);
var
  Base: Integer;
begin
  if HasXInclude(TreeOf(Node, Base)) then
    Fail('FODC0013', Name + ': there is no XInclude processing');
end;

{ The document node of StrippedTree40 of the document Node, whose URI is
  Uri; the same one in each call }
function TLandrixXmlXPathEvaluator.StrippedDocument40(Node: Integer; const Uri: TLandrixXmlUtf8): Integer;
var
  Source: TLandrixXmlXPathTree;
  Base, I: Integer;
begin
  Source := TreeOf(Node, Base);
  { the trees may have been loaded anew }
  if FStrippedSerial <> FNameSerial then
  begin
    FStrippedFrom := nil;
    FStrippedTo := nil;
    FStrippedSerial := FNameSerial;
  end;
  for I := 0 to Integer(Length(FStrippedFrom)) - 1 do
    if FStrippedFrom[I] = Pointer(Source) then
    begin
      Result := FStrippedTo[I];
      Exit;
    end;
  Result := KeepTree(StrippedTree40(Source));
  FDocUris[FDocCount - 1] := Uri;
  I := Integer(Length(FStrippedFrom));
  SetLength(FStrippedFrom, I + 1);
  SetLength(FStrippedTo, I + 1);
  FStrippedFrom[I] := Pointer(Source);
  FStrippedTo[I] := Result;
end;

{ the document type declaration (after the name) of the document S, bytes
  or UTF-8, '' for none }
function DocTypeText(const S: TLandrixXmlUtf8; Bytes: Boolean): TLandrixXmlUtf8;
var
  Reader: TLandrixXmlReader;
begin
  Result := '';
  Reader := TLandrixXmlReader.Create;
  try
    try
      if Bytes then
        Reader.LoadFromBuffer(PAnsiChar(S)^, TextLen(S))
      else
        Reader.LoadFromUtf8(S);
      while Reader.Read do
        if Reader.TokenType = xttDocumentType then
        begin
          Result := Reader.ValueUtf8;
          Exit;
        end
        else if Reader.TokenType = xttStartElement then
          Exit;
    except
      on ELandrixXmlError do
        Result := '';
    end;
  finally
    Reader.Free;
  end;
end;

{ whether Part (not empty) occurs in S }
function HasBytes(const Part, S: TLandrixXmlUtf8): Boolean;
var
  I: Integer;
begin
  Result := True;
  for I := 1 to Integer(Length(S)) - Integer(Length(Part)) + 1 do
    if (S[I] = Part[1]) and (Copy(S, I, Length(Part)) = Part) then
      Exit;
  Result := False;
end;

{ Whether a document with the document type declaration D refers to an
  external resource: Subset an external subset or parameter entity, else
  a general entity that S refers to }
function NeedsExternal(const D, S: TLandrixXmlUtf8; Subset: Boolean): Boolean;
var
  I: Integer;
  Quote: AnsiChar;
  Name, Word: TLandrixXmlUtf8;
  Parameter: Boolean;

  procedure Skip;
  begin
    while (I <= Length(D)) and (D[I] in [' ', #9, #10, #13]) do
      Inc(I);
  end;

  { the next characters up to white space, a quote or a bracket }
  function NextWord: TLandrixXmlUtf8;
  var
    Start: Integer;
  begin
    Skip;
    Start := I;
    while (I <= Length(D)) and not (D[I] in [' ', #9, #10, #13, '"', '''', '[', ']', '>']) do
      Inc(I);
    Result := Copy(D, Start, I - Start);
  end;

begin
  I := 1;
  Word := NextWord;
  Result := Subset and ((Word = 'SYSTEM') or (Word = 'PUBLIC'));
  while not Result and (I <= Length(D)) do
    if D[I] in ['"', ''''] then
    begin
      Quote := D[I];
      Inc(I);
      while (I <= Length(D)) and (D[I] <> Quote) do
        Inc(I);
      Inc(I);
    end
    else if Copy(D, I, 4) = '<!--' then
    begin
      Inc(I, 4);
      while (I <= Length(D)) and (Copy(D, I, 3) <> '-->') do
        Inc(I);
    end
    else if Copy(D, I, 8) = '<!ENTITY' then
    begin
      Inc(I, 8);
      Name := NextWord;
      Parameter := Name = '%';
      if Parameter then
        Name := NextWord;
      Word := NextWord;
      if ((Word = 'SYSTEM') or (Word = 'PUBLIC')) and (Parameter = Subset) and (Name <> '') then
        if Parameter then
          Result := HasBytes('%' + Name + ';', D)
        else
          Result := HasBytes('&' + Name + ';', S);
    end
    else
      Inc(I);
end;

{ Loads the document S, bytes (Bytes) or UTF-8, for fn:parse-xml in XPath
  4.0. An external subset or entity is never read: without Trust (the
  option trust-external) a document that refers to one is FODC0016; with it
  an external subset is passed over, as in XPath 3.1, and an external
  entity that the text refers to is FODC0013. }
procedure LoadDocument40(Parsed: TLandrixXmlXPathTree; const S: TLandrixXmlUtf8; Bytes, Trust: Boolean);
var
  Reader: TLandrixXmlReader;
  D, Text: TLandrixXmlUtf8;
  I, N: Integer;
begin
  Reader := TLandrixXmlReader.Create;
  try
    try
      if Bytes then
        Reader.LoadFromBuffer(PAnsiChar(S)^, TextLen(S))
      else
        Reader.LoadFromUtf8(S);
      Parsed.LoadFromReader(Reader);
    except
      on E: ELandrixXmlError do
      begin
        if E is ELandrixXmlXPathError then
          raise;
        if E.Code = xecLimit then
          raise ELandrixXmlXPathError.CreateXPathAt(xecLimit, 'FOER0000', E.Message, 0, 0);
        if E.Code = xecSyntax then
        begin
          D := DocTypeText(S, Bytes);
          { an entity may be declared in the external subset }
          if not Trust and NeedsExternal(D, S, True) then
            Fail('FODC0016', 'parse-xml(): the document has an external document type definition');
          { UTF-16 without its zero bytes: enough to find a reference }
          Text := S;
          if Bytes then
          begin
            N := 0;
            for I := 1 to TextLen(S) do
              if S[I] <> #0 then
              begin
                Inc(N);
                Text[N] := S[I];
              end;
            SetLength(Text, N);
          end;
          if NeedsExternal(D, Text, False) then
          begin
            if Trust then
              Fail('FODC0013', 'parse-xml(): external entities are not read')
            else
              Fail('FODC0016', 'parse-xml(): the document refers to an external entity');
          end;
        end;
        Fail('FODC0006', 'parse-xml(): ' + E.Message);
      end;
    end;
    if not Trust and Reader.HasDocumentType and NeedsExternal(DocTypeText(S, Bytes), S, True) then
      Fail('FODC0016', 'parse-xml(): the document has an external document type definition');
  finally
    Reader.Free;
  end;
end;

{ the octets of canonical hexBinary }
function HexOctets(const Hex: TLandrixXmlUtf8): TLandrixXmlUtf8;
var
  I: Integer;
begin
  Result := '';
  SetLength(Result, Length(Hex) div 2);
  for I := 1 to Length(Result) do
    Result[I] := AnsiChar(HexDigitValue(AnsiChar(Hex[2 * I - 1])) shl 4 or HexDigitValue(AnsiChar(Hex[2 * I])));
end;

{ The text of a fragment given as the bytes S: the encoding of a byte order
  mark, else of the text declaration, else UTF-8 }
function FragmentText40(const S: TLandrixXmlUtf8): TLandrixXmlUtf8;
var
  Decl: TLandrixXmlDeclaration;
  Offset: Integer;
  Encoding: TLandrixXmlUtf8;
begin
  Encoding := '';
  if LandrixXmlScanDeclaration(PAnsiChar(S), TextLen(S), Decl, Offset) and Decl.Present then
    Encoding := Copy(S, Decl.EncodingStart + 1, Decl.EncodingLength);
  if LandrixXmlXPathDecodeText(S, Encoding, Encoding <> '', False, Result) <> '' then
    Fail('FODC0006', 'parse-xml-fragment(): the value is no text in its encoding');
end;

{ fn:parse-xml and fn:parse-xml-fragment (Id) in XPath 4.0: Value a string
  or a binary value }
function TLandrixXmlXPathEvaluator.ParseXml40(const Value: TLandrixXmlXPathItem;
  const Options: TLandrixXmlXPathSequence; Id: TLandrixXmlXPathFunctionId; const Name: string): Integer;
var
  S, Base: TLandrixXmlUtf8;
  Trust, XInclude, Bytes: Boolean;
  Strip: TLandrixXmlXPathStripSpace;
  Code: string;
  Parsed, Tree: TLandrixXmlXPathTree;
begin
  ReadParseOptions40(Options, Id, Name, Base, Strip, Trust, XInclude, Code);
  if Code <> '' then
    FailOption40(Code, Name);
  if Trust and Sandboxed then
    Fail('FODC0016', Name + ': the option trust-external in an expression that is not trusted');
  Bytes := Value.Kind in [xikHexBinary, xikBase64Binary];
  if Bytes then
    S := HexOctets(BinaryHex(Value))
  else
    S := Value.Text;
  Parsed := TLandrixXmlXPathTree.Create;
  try
    if Id = xfnParseXmlFragment then
    begin
      if Bytes then
        S := FragmentText40(S);
      LoadParsed(Parsed, S, True);
      Tree := FragmentTree(Parsed);
    end
    else
    begin
      LoadDocument40(Parsed, S, Bytes, Trust);
      if XInclude and HasXInclude(Parsed) then
        Fail('FODC0013', Name + ': there is no XInclude processing');
      Tree := Parsed;
      Parsed := nil;
    end;
  finally
    Parsed.Free;
  end;
  if Strip = xspAll then
  begin
    Parsed := Tree;
    try
      Tree := StrippedTree40(Parsed);
    finally
      Parsed.Free;
    end;
  end;
  Tree.BaseUri := Base;
  Result := KeepTree(Tree);
end;

{ --- text and binary resources ------------------------------------------------ }

{ S with a line feed for each CR LF and CR }
function UnixLines(const S: TLandrixXmlUtf8): TLandrixXmlUtf8;
var
  I, W: Integer;
begin
  Result := S;
  W := 0;
  for I := 1 to TextLen(S) do
    if (S[I] <> #10) or (I = 1) or (S[I - 1] <> #13) then
    begin
      Inc(W);
      if S[I] = #13 then
        Result[W] := #10
      else
        Result[W] := S[I];
    end;
  SetLength(Result, W);
end;

{ The second argument of the fn:unparsed-text functions of XPath 4.0, an
  encoding or a map of options: encoding (Given if there is one),
  normalize-newlines (not of fn:unparsed-text-lines: Lines) and fallback
  (what cannot be decoded or is no XML character is U+FFFD) }
procedure TLandrixXmlXPathEvaluator.TextOptions40(const Second: TLandrixXmlXPathSequence; Lines: Boolean;
  const Name: string; out Encoding: TLandrixXmlUtf8; out Given, Newlines, Fallback: Boolean);
var
  Fields: TLandrixXmlXPathSequences;
  V: TLandrixXmlXPathSequence;
begin
  Newlines := False;
  Fallback := False;
  if (Second.Count = 1) and (Second.Items[0].Kind = xikMap) then
  begin
    if Lines then
      ReadRecord40(Second.Items[0], ['encoding', '!fallback'], Name, Fields)
    else
    begin
      ReadRecord40(Second.Items[0], ['encoding', '!fallback', '!normalize-newlines'], Name, Fields);
      Newlines := OptionFlag40(Fields[2], Name);
    end;
    Fallback := OptionFlag40(Fields[1], Name);
    V := ConvertTo(Fields[0], ParsedType('xs:string?'), Name, False);
  end
  else
    V := Second;
  Given := V.Count > 0;
  Encoding := '';
  if Given then
    Encoding := V.Items[0].Text;
end;

function TLandrixXmlXPathEvaluator.DecodeText40(const Bytes: TLandrixXmlUtf8;
  const Second: TLandrixXmlXPathSequence; Lines, CheckOnly: Boolean; const Name: string;
  out Text: TLandrixXmlUtf8): string;
var
  Encoding: TLandrixXmlUtf8;
  Given, Newlines, Fallback: Boolean;
begin
  TextOptions40(Second, Lines, Name, Encoding, Given, Newlines, Fallback);
  Result := DecodeText(Bytes, Encoding, Given, False, Fallback, Text, CheckOnly);
  if Newlines and (Result = '') and not CheckOnly then
    Text := UnixLines(Text);
end;

{ The fn:unparsed-text functions of XPath 4.0: Href as in XPath 3.1, Second
  as TextOptions40 reads it }
function TLandrixXmlXPathEvaluator.CallText40(Id: TLandrixXmlXPathFunctionId;
  const Source, Second: TLandrixXmlXPathSequence; const Name: string): TLandrixXmlXPathSequence;
var
  Href, Text, Encoding: TLandrixXmlUtf8;
  Newlines, Fallback, Given: Boolean;
  Code: string;
begin
  Result := LandrixXmlXPathEmpty;
  TextOptions40(Second, Id = xfnUnparsedTextLines, Name, Encoding, Given, Newlines, Fallback);
  if Source.Count = 0 then
  begin
    if Id = xfnUnparsedTextAvailable then
      Result := BooleanSeq(False);
    Exit;
  end;
  Href := HrefAgainst(Source.Items[0].Text, FExpr.BaseUri);
  Code := ReadText(Source.Items[0].Text, Encoding, Given, False, Id = xfnUnparsedTextAvailable, Text, Fallback);
  if Id = xfnUnparsedTextAvailable then
    Result := BooleanSeq(Code = '')
  else if Code <> '' then
    FailText(Code, Name, Href)
  else if Id = xfnUnparsedTextLines then
    Result := TextLines(Text)
  else
  begin
    if Newlines then
      Text := UnixLines(Text);
    Result := LandrixXmlXPathStringItem(Text);
  end;
end;

{ fn:unparsed-binary: the bytes of a text resource (AddTextResource) }
function TLandrixXmlXPathEvaluator.UnparsedBinary40(const Source: TLandrixXmlXPathSequence;
  const Name: string): TLandrixXmlXPathSequence;
var
  Bytes, Encoding, Hex: TLandrixXmlUtf8;
  K: Integer;
begin
  Result := LandrixXmlXPathEmpty;
  if Source.Count = 0 then
    Exit;
  if not ResourceBytes(Source.Items[0].Text, Bytes, Encoding) then
    Fail('FOUT1170', Name + ': the resource ''' + LandrixXmlEscapeForMessage(HrefAgainst(Source.Items[0].Text,
      FExpr.BaseUri), 60) + ''' is not available');
  if Length(Bytes) > MaxInt div 2 then
    raise ELandrixXmlXPathError.CreateXPathAt(xecLimit, 'FOER0000', Name + ': the resource is larger than 1 GB', 0, 0);
  Hex := '';
  SetLength(Hex, 2 * Length(Bytes));
  for K := 1 to Length(Bytes) do
  begin
    Hex[2 * K - 1] := HexDigitChars[Ord(Bytes[K]) shr 4 + 1];
    Hex[2 * K] := HexDigitChars[Ord(Bytes[K]) and 15 + 1];
  end;
  Result := SingleSeq(StringItem(xikBase64Binary, HexToBase64(Hex)));
end;

{ fn:generate-id: "d" and the number of the tree, "n" and the number of the
  node in it; a namespace node: the id of its element, "s" and its place;
  '' for the empty sequence }
function TLandrixXmlXPathEvaluator.GenerateId40(const Node: TLandrixXmlXPathSequence): TLandrixXmlUtf8;
var
  N, K, Base: Integer;
begin
  Result := '';
  if Node.Count = 0 then
    Exit;
  if Node.Items[0].Kind = xikJNode then
  begin
    Result := JNodeId(Node.Items[0]);
    Exit;
  end;
  N := Node.Items[0].Node;
  K := -1;
  if IsNamespaceNode(N) then
  begin
    K := N;
    if NamespaceParent(N) >= 0 then
    begin
      K := NamespacePosition(N);
      N := NamespaceParent(N);
    end
    else
    begin
      Result := 's' + LandrixXmlStringToUtf8(IntToStr(K));
      Exit;
    end;
  end;
  TreeOf(N, Base);
  Result := 'd' + LandrixXmlStringToUtf8(IntToStr(TreeNumber(N) + 1)) + 'n' +
    LandrixXmlStringToUtf8(IntToStr(N - Base));
  if K >= 0 then
    Result := Result + 's' + LandrixXmlStringToUtf8(IntToStr(K));
end;
