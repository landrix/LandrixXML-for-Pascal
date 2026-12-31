{ LandrixXml - dependency-free XML library for Delphi and Free Pascal.

  Copyright (c) 2026 Landrix Software
  Licensed under the MIT License. See the LICENSE file in the project root
  or https://opensource.org/licenses/MIT for the full license text.

  Internal unit, not part of the documented API, shared by the XSLT
  processor (LandrixXmlXslt) and the XPath evaluator (fn:serialize): the
  output properties (of xsl:output, or the serialization parameters) and
  the serialization of a tree as Saxon HE writes it.

  Methods xml, html, xhtml and text. xml escapes as Saxon does (& < > in text,
  also " and white space other than the space in attributes, carriage
  returns everywhere as character references) and writes the namespace
  declarations each element holds, ordered by prefix; indent="yes"
  indents as Saxon's indenter does, byte for byte (see
  TSerializer.Element). html writes HTML5, and HTML 4 for the version 4.0
  or 4.01, as Saxon's HTML emitters and HTML indenter do (see
  THtmlSerializer); xhtml as its XHTML
  serializer does (XML syntax, the HTML indentation), XHTML5 with
  html-version 5. Encodings UTF-8, US-ASCII,
  ISO-8859-1, ISO-8859-15 and windows-1252: a character the encoding does not have is a hexadecimal
  character reference in text and attribute values and SERE0008 elsewhere,
  as in Saxon; UTF-16, UTF-16BE and UTF-16LE for the stream and byte
  forms (XPathSerialize, XPathSerializeToBytes; written as UTF-8 into
  memory, then converted) and in XPathSerializeToString (the declaration
  names UTF-16, the result is UTF-8); another encoding raises
  xecUnsupported. The json and
  adaptive methods of XSLT 3.0 write the text of a tree the XSLT run made
  (it serialized its raw result with the evaluator) as it is. }

unit LandrixXmlXPathSerialize;

{$I LandrixXml.inc}

interface

uses
  SysUtils,
  Classes,
  LandrixXmlBase,
  LandrixXmlXPathTree;

{$IFDEF FPC}
  { again below the uses clause: FPC 3.2.4 on aarch64-darwin reported note
    6058 for the Move calls below although LandrixXml.inc switches it off
    (seen in the Mac build of a program that uses this unit first) }
  {$WARN 6058 OFF}
{$ENDIF}

type
  TXPathCardinalArray = array of Cardinal;
  TXPathIntegerArray = array of Integer;

  TXPathOutputProperties = class
  private
    FNames: TLandrixXmlUtf8Array;
    FValues: TLandrixXmlUtf8Array;
  public
    { the character map (xsl:character-map, use-character-maps): the
      characters and the strings written for them in text and attribute
      values, in the order added }
    MapChars: TXPathCardinalArray;
    MapStrings: TLandrixXmlUtf8Array;
    { a parameter document has output:use-character-maps, which may be
      empty: its map replaces another one all the same (TakeValues) }
    MapGiven: Boolean;
    { the default method (no method given) of an html root element in the
      XHTML namespace is xml, not xhtml: the implicit result of a
      stylesheet whose principal module has a version below 2.0 (XSLT
      3.0 section 26.2, as Saxon). Not copied by Clone }
    XhtmlAsXml: Boolean;
    { the rules of Serialization 4.0 (fn:serialize in the profile
      xppXPath40 and XSLT 4.0 only): HTML5 writes a processing instruction
      as a comment and the content type as meta charset, xhtml without
      html-version is XHTML5; Canonical: the parameter
      canonical (the xml and xhtml methods); HasUnit, IndentUnit: the
      parameter indent-unit (tabs and spaces); WrapAttributes: the
      parameter indent-attributes (the xml method) }
    Rules40: Boolean;
    Canonical: Boolean;
    HasUnit: Boolean;
    IndentUnit: TLandrixXmlUtf8;
    WrapAttributes: Boolean;
    { disable-output-escaping: the parts of text nodes of the result tree
      written without escaping (the node, the first byte and the length;
      in the order of the nodes; not copied by Clone) }
    RawNodes: TXPathIntegerArray;
    RawStarts: TXPathIntegerArray;
    RawLengths: TXPathIntegerArray;
    { 1 for a part that is no raw one but goes into a CDATA section
      (cdata="yes" of XSLT 4.0) }
    RawCData: TXPathIntegerArray;
    procedure AddRaw(Node, Start, Count: Integer; CData: Boolean = False);
    { the raw parts of Source (replacing these) }
    procedure TakeRaw(Source: TXPathOutputProperties);
    procedure SetValue(const Name, AValue: TLandrixXmlUtf8);
    { the property Name made absent }
    procedure Remove(const Name: TLandrixXmlUtf8);
    { maps Code to S (replacing an earlier mapping of Code) }
    procedure AddMapping(Code: Cardinal; const S: TLandrixXmlUtf8);
    procedure AddMappings(Source: TXPathOutputProperties);
    { the properties of Source replacing these (cdata-section-elements
      and suppress-indentation: the union) and its character map
      replacing this one if it has one (parameter-document, as Saxon) }
    procedure TakeValues(Source: TXPathOutputProperties);
    { adds Clark names (separated by spaces) to cdata-section-elements (the
      union of every definition) }
    procedure AddCDataElements(const Names: TLandrixXmlUtf8);
    { adds Clark names (separated by spaces) to the property Name
      (cdata-section-elements or suppress-indentation: the union of every
      definition) }
    procedure AddElementNames(const Name, Names: TLandrixXmlUtf8);
    function Value(const Name, Default: TLandrixXmlUtf8): TLandrixXmlUtf8;
    function Has(const Name: TLandrixXmlUtf8): Boolean;
    function Clone: TXPathOutputProperties;
  end;

  { The parts of output properties a serializer looks up, made once for
    many serializations with the same properties (the nodes of the
    adaptive method; the properties must not change meanwhile): the
    character map sorted by code point (MapIndex; MapFlags and
    MapJavaLength tell about its strings, each computed when first asked
    for); the names of suppress-indentation sorted, all of them as Clark
    names (SupExact) and the local names (ASCII letters in lower case) of
    those in no namespace (SupNoNs) and in the XHTML namespace
    (SupXhtml); the names of cdata-section-elements sorted (CData, Clark
    names). }
  TXPathOutputPrepared = class
  private
    FMapFlags: TXPathIntegerArray;
    FMapJava: TXPathIntegerArray;
  public
    MapChars: TXPathCardinalArray;
    MapStrings: TLandrixXmlUtf8Array;
    MapAscii: array[0..127] of Integer;
    MapMin, MapMax: Cardinal;
    HasMap: Boolean;
    SupExact: TLandrixXmlUtf8Array;
    SupNoNs: TLandrixXmlUtf8Array;
    SupXhtml: TLandrixXmlUtf8Array;
    HasSuppress: Boolean;
    CData: TLandrixXmlUtf8Array;
    constructor Create(Props: TXPathOutputProperties);
    { the index of C in MapChars, -1 for none (a binary search) }
    function MapIndex(C: Cardinal): Integer;
    { MapStrings[K]: 1 it has a quotation mark, 2 an apostrophe, 4 it is
      white space only (or empty) }
    function MapFlags(K: Integer): Integer;
    { the length of MapStrings[K] in UTF-16 code units }
    function MapJavaLength(K: Integer): Integer;
  end;

  TXPathOutputStatus = (xosSupported, xosUnsupported, xosUnknown, xosInvalid);

{ Whether an output property (an attribute of xsl:output, no namespace;
  AValue; true, 1, false, 0 and surrounding white space allowed for yes
  and no as in Saxon) is one this serializer does:
  unknown for a name XSLT 2.0 does not define, unsupported for one it does
  not do (other methods and encodings, the XSLT 3.0 properties of the
  json and adaptive methods and of xsl:output itself; html-version is
  checked as an xs:decimal here and by value when serializing;
  use-character-maps as a value: the
  compiler composes the maps into MapChars and MapStrings). The values of
  cdata-section-elements and suppress-indentation are Clark names
  separated by spaces (not checked here: XPathClarkNamesOk). }
function XPathOutputPropertyStatus(const Name, AValue: TLandrixXmlUtf8): TXPathOutputStatus;

{ Whether V is a value of cdata-section-elements or suppress-indentation
  the serializer can use, as it reads it: names separated by spaces, each
  an NCName, after a namespace URI in braces or not (a URI that is not
  empty and has no brace, as in an EQName; it may hold spaces) }
function XPathClarkNamesOk(const V: TLandrixXmlUtf8): Boolean;

{ Writes Tree (a document) to Stream; ForceUtf8: UTF-8 whatever the
  encoding property says (the declaration then names UTF-8). }
procedure XPathSerialize(Tree: TLandrixXmlXPathTree; Props: TXPathOutputProperties; Stream: TStream;
  ForceUtf8: Boolean);

{ The bytes XPathSerialize writes, as a string; more than 1 GB of
  output raises xecLimit (counted while writing) }
function XPathSerializeToBytes(Tree: TLandrixXmlXPathTree; Props: TXPathOutputProperties;
  ForceUtf8: Boolean): TLandrixXmlUtf8;

{ Tree (a document) serialized as a string (fn:serialize): written in the
  encoding Props names (characters it lacks as character references) and
  read back as characters, so the result is UTF-8 in any case.
  StackBudget: the stack the serializer may use (0: its default);
  Prepared: made from Props (nil: made here). More than 1 GB of output
  raises xecLimit. }
function XPathSerializeToString(Tree: TLandrixXmlXPathTree; Props: TXPathOutputProperties;
  StackBudget: Integer; Prepared: TXPathOutputPrepared = nil): TLandrixXmlUtf8;

{ An attribute (its name as written, the qualified name, and its value)
  as the xml method writes it in a start tag, name="value": the value
  escaped, normalized (normalization-form) and with the character map of
  Props, a character the encoding does not have as a character reference;
  read back as characters as XPathSerializeToString does (the adaptive
  method of fn:serialize), after the checks the xml method makes of
  Props (SEPM0009, SEPM0010). An encoding other than UTF-8, UTF-16,
  US-ASCII, ISO-8859-1, ISO-8859-15 and windows-1252 raises
  xecUnsupported, an unknown normalization form
  SESU0011, more than 1 GB of output xecLimit. Prepared: made from Props
  (nil: made here). }
function XPathSerializeAttribute(const Name, Value: TLandrixXmlUtf8; Props: TXPathOutputProperties;
  Prepared: TXPathOutputPrepared = nil): TLandrixXmlUtf8;

implementation

uses
  LandrixXmlEncoding,
  LandrixXmlXPath,
  LandrixXmlXPathEval,
  LandrixXmlNormalize;

{$IFDEF FPC}
  { again below the uses clause: FPC 3.2.4 on aarch64-darwin reported note
    6058 for the Move calls below although LandrixXml.inc switches it off
    (seen in the Mac build of a program that uses this unit first) }
  {$WARN 6058 OFF}
{$ENDIF}

{ the value of a yes/no output property (and standalone) as Saxon reads
  it: white space trimmed, true and 1 for yes, false and 0 for no }

function YesNoValue(const Name, Value: TLandrixXmlUtf8): TLandrixXmlUtf8;
var
  A, B: Integer;
begin
  Result := Value;
  if (Name <> 'indent') and (Name <> 'omit-xml-declaration') and (Name <> 'byte-order-mark') and
    (Name <> 'escape-uri-attributes') and (Name <> 'include-content-type') and
    (Name <> 'undeclare-prefixes') and (Name <> 'standalone') and (Name <> 'allow-duplicate-names') and
    (Name <> 'build-tree') and (Name <> 'canonical') and (Name <> 'escape-solidus') and
    (Name <> 'indent-attributes') and (Name <> 'json-lines') and (Name <> 'csv-header') then
    Exit;
  A := 1;
  B := Length(Value);
  while (A <= B) and (Value[A] in [#9, #10, #13, ' ']) do
    Inc(A);
  while (B >= A) and (Value[B] in [#9, #10, #13, ' ']) do
    Dec(B);
  Result := Copy(Value, A, B - A + 1);
  if (Result = 'true') or (Result = '1') then
    Result := 'yes'
  else if (Result = 'false') or (Result = '0') then
    Result := 'no';
end;

{ the characters Saxon accepts in doctype-public: the PubidChar of XML
  and the tab }
function IsPublicId(const S: TLandrixXmlUtf8): Boolean;
var
  I: Integer;
begin
  Result := False;
  for I := 1 to Length(S) do
    if not (S[I] in [#9, #10, #13, ' ', 'a'..'z', 'A'..'Z', '0'..'9', '-', '''', '(', ')', '+', ',', '.', '/',
      ':', '=', '?', ';', '!', '*', '#', '@', '$', '_', '%']) then
      Exit;
  Result := True;
end;

{ whether S has both an apostrophe and a quotation mark (no system
  literal can hold it) }
function HasBothQuotes(const S: TLandrixXmlUtf8): Boolean;
var
  I: Integer;
  A, Q: Boolean;
begin
  A := False;
  Q := False;
  for I := 1 to Length(S) do
    if S[I] = '''' then
      A := True
    else if S[I] = '"' then
      Q := True;
  Result := A and Q;
end;

{ whether S is a lexical xs:decimal (an optional sign, digits with an
  optional fraction, at least one digit) }
function IsDecimalLexical(const S: TLandrixXmlUtf8): Boolean;
var
  I, Digits: Integer;
  Dot: Boolean;
begin
  Result := False;
  I := 1;
  if (I <= Length(S)) and (S[I] in ['+', '-']) then
    Inc(I);
  Digits := 0;
  Dot := False;
  while I <= Length(S) do
  begin
    if S[I] in ['0'..'9'] then
      Inc(Digits)
    else if (S[I] = '.') and not Dot then
      Dot := True
    else
      Exit;
    Inc(I);
  end;
  Result := Digits > 0;
end;

function XPathOutputPropertyStatus(const Name, AValue: TLandrixXmlUtf8): TXPathOutputStatus;
var
  Value: TLandrixXmlUtf8;
begin
  Value := YesNoValue(Name, AValue);
  Result := xosSupported;
  if (Name = 'method') or (Name = 'version') or (Name = 'encoding') or (Name = 'omit-xml-declaration') or
    (Name = 'standalone') or (Name = 'doctype-public') or (Name = 'doctype-system') or
    (Name = 'cdata-section-elements') or (Name = 'indent') or (Name = 'media-type') or
    (Name = 'byte-order-mark') or (Name = 'escape-uri-attributes') or (Name = 'include-content-type') or
    (Name = 'normalization-form') or (Name = 'undeclare-prefixes') or (Name = 'use-character-maps') or
    (Name = 'name') or (Name = 'suppress-indentation') then
  begin
    if ((Name = 'indent') or (Name = 'omit-xml-declaration') or (Name = 'byte-order-mark') or
      (Name = 'escape-uri-attributes') or (Name = 'include-content-type') or (Name = 'undeclare-prefixes')) and
      (Value <> 'yes') and (Value <> 'no') or (Name = 'standalone') and (Value <> 'yes') and (Value <> 'no') and
      (Value <> 'omit') or (Name = 'doctype-public') and not IsPublicId(Value) or
      (Name = 'doctype-system') and HasBothQuotes(Value) then
      Result := xosInvalid
    else if (Name = 'name') or (Name = 'use-character-maps') or (Name = 'method') and (Value <> 'xml') and
      (Value <> 'text') and (Value <> 'html') and (Value <> 'xhtml') or (Name = 'encoding') and
      (LandrixXmlOutputEncodingByName(Value) = xoeNone) then
      Result := xosUnsupported;
  end
  else if Name = 'html-version' then
  begin
    { an xs:decimal; which versions a method writes is decided when
      serializing }
    if not IsDecimalLexical(Value) then
      Result := xosInvalid;
  end
  else if (Name = 'item-separator') or
    (Name = 'build-tree') or (Name = 'parameter-document') or (Name = 'json-node-output-method') or
    (Name = 'allow-duplicate-names') then
    Result := xosUnsupported
  else
    Result := xosUnknown;
end;

{ --- TXPathOutputProperties ------------------------------------------------- }

procedure TXPathOutputProperties.AddRaw(Node, Start, Count: Integer; CData: Boolean);
var
  N: Integer;
begin
  N := Integer(Length(RawNodes));
  SetLength(RawNodes, N + 1);
  SetLength(RawStarts, N + 1);
  SetLength(RawLengths, N + 1);
  SetLength(RawCData, N + 1);
  RawNodes[N] := Node;
  RawStarts[N] := Start;
  RawLengths[N] := Count;
  RawCData[N] := Ord(CData);
end;

procedure TXPathOutputProperties.TakeRaw(Source: TXPathOutputProperties);
begin
  RawNodes := Copy(Source.RawNodes, 0, Length(Source.RawNodes));
  RawStarts := Copy(Source.RawStarts, 0, Length(Source.RawStarts));
  RawLengths := Copy(Source.RawLengths, 0, Length(Source.RawLengths));
  RawCData := Copy(Source.RawCData, 0, Length(Source.RawCData));
end;

procedure TXPathOutputProperties.SetValue(const Name, AValue: TLandrixXmlUtf8);
var
  I: Integer;
  V: TLandrixXmlUtf8;
begin
  V := YesNoValue(Name, AValue);
  for I := 0 to Integer(Length(FNames)) - 1 do
    if FNames[I] = Name then
    begin
      FValues[I] := V;
      Exit;
    end;
  I := Integer(Length(FNames));
  SetLength(FNames, I + 1);
  SetLength(FValues, I + 1);
  FNames[I] := Name;
  FValues[I] := V;
end;

procedure TXPathOutputProperties.Remove(const Name: TLandrixXmlUtf8);
var
  I, K: Integer;
begin
  K := 0;
  for I := 0 to Integer(Length(FNames)) - 1 do
    if FNames[I] <> Name then
    begin
      FNames[K] := FNames[I];
      FValues[K] := FValues[I];
      Inc(K);
    end;
  SetLength(FNames, K);
  SetLength(FValues, K);
end;

function TXPathOutputProperties.Value(const Name, Default: TLandrixXmlUtf8): TLandrixXmlUtf8;
var
  I: Integer;
begin
  for I := 0 to Integer(Length(FNames)) - 1 do
    if FNames[I] = Name then
    begin
      Result := FValues[I];
      Exit;
    end;
  Result := Default;
end;

function TXPathOutputProperties.Has(const Name: TLandrixXmlUtf8): Boolean;
var
  I: Integer;
begin
  Result := True;
  for I := 0 to Integer(Length(FNames)) - 1 do
    if FNames[I] = Name then
      Exit;
  Result := False;
end;

function TXPathOutputProperties.Clone: TXPathOutputProperties;
begin
  Result := TXPathOutputProperties.Create;
  Result.FNames := Copy(FNames, 0, Length(FNames));
  Result.FValues := Copy(FValues, 0, Length(FValues));
  Result.MapChars := Copy(MapChars, 0, Length(MapChars));
  Result.MapStrings := Copy(MapStrings, 0, Length(MapStrings));
  Result.MapGiven := MapGiven;
  Result.Rules40 := Rules40;
  Result.Canonical := Canonical;
  Result.HasUnit := HasUnit;
  Result.IndentUnit := IndentUnit;
  Result.WrapAttributes := WrapAttributes;
end;

procedure TXPathOutputProperties.AddMapping(Code: Cardinal; const S: TLandrixXmlUtf8);
var
  I: Integer;
begin
  for I := 0 to Integer(Length(MapChars)) - 1 do
    if MapChars[I] = Code then
    begin
      MapStrings[I] := S;
      Exit;
    end;
  I := Integer(Length(MapChars));
  SetLength(MapChars, I + 1);
  SetLength(MapStrings, I + 1);
  MapChars[I] := Code;
  MapStrings[I] := S;
end;

procedure TXPathOutputProperties.AddMappings(Source: TXPathOutputProperties);
var
  I: Integer;
begin
  for I := 0 to Integer(Length(Source.MapChars)) - 1 do
    AddMapping(Source.MapChars[I], Source.MapStrings[I]);
end;

procedure TXPathOutputProperties.TakeValues(Source: TXPathOutputProperties);
var
  I: Integer;
begin
  for I := 0 to Integer(Length(Source.FNames)) - 1 do
    if (Source.FNames[I] = 'cdata-section-elements') or (Source.FNames[I] = 'suppress-indentation') then
      AddElementNames(Source.FNames[I], Source.FValues[I])
    else
      SetValue(Source.FNames[I], Source.FValues[I]);
  if Source.MapGiven or (Length(Source.MapChars) > 0) then
  begin
    MapChars := Copy(Source.MapChars, 0, Length(Source.MapChars));
    MapStrings := Copy(Source.MapStrings, 0, Length(Source.MapStrings));
  end;
end;

procedure TXPathOutputProperties.AddCDataElements(const Names: TLandrixXmlUtf8);
begin
  AddElementNames('cdata-section-elements', Names);
end;

procedure TXPathOutputProperties.AddElementNames(const Name, Names: TLandrixXmlUtf8);
var
  Old: TLandrixXmlUtf8;
begin
  if Names = '' then
    Exit;
  Old := Value(Name, '');
  if Old = '' then
    SetValue(Name, Names)
  else
    SetValue(Name, Old + ' ' + Names);
end;

{ --- serializer ------------------------------------------------------------ }

{ S without leading and trailing XML white space }
function Trim8Ws(const S: TLandrixXmlUtf8): TLandrixXmlUtf8;
var
  A, B: Integer;
begin
  A := 1;
  B := Length(S);
  while (A <= B) and (S[A] in [#9, #10, #13, ' ']) do
    Inc(A);
  while (B >= A) and (S[B] in [#9, #10, #13, ' ']) do
    Dec(B);
  Result := Copy(S, A, B - A + 1);
end;

{ whether S contains the byte C }
function Pos8Byte(C: AnsiChar; const S: TLandrixXmlUtf8): Boolean;
var
  I: Integer;
begin
  Result := True;
  for I := 1 to Length(S) do
    if S[I] = C then
      Exit;
  Result := False;
end;

type
  TSerializer = class
  private
    FTree: TLandrixXmlXPathTree;
    FStream: TStream;
    FBuffer: TLandrixXmlUtf8;
    FLength: Integer;
    FIndent: Boolean;
    { the state of the indentation, as Saxon keeps it: the last thing
      written was a start tag, an end tag (or the XML declaration); no
      line break since the last start tag }
    FAfterStart: Boolean;
    FAfterEnd: Boolean;
    FSameLine: Boolean;
    FLevel: Integer;
    { the stack address when the serializer was made and the stack the
      recursion over the elements may use from there (CheckStack) }
    FStackBase: PAnsiChar;
    FStackBudget: Integer;
    { the level of the element with xml:space="preserve" that stops the
      indentation, -1 for none }
    FSuppressedAt: Integer;
    { white space text held back: dropped where a line break is written }
    FPending: TLandrixXmlUtf8;
    FHasPending: Boolean;
    { the pending white space is a raw part (disable-output-escaping) }
    FPendingRaw: Boolean;
    { the encoding, and whether a character it does not have is written as a character reference (text and attribute values)
      or an error }
    FOutput: TLandrixXmlOutputEncoding;
    FEscape: Boolean;
    { the character map and suppress-indentation, prepared (not owned);
      FHasMap: there is a character map; FInMap while a text is mapped;
      FPlain: the text method (nothing escaped) }
    FPrep: TXPathOutputPrepared;
    FHasMap: Boolean;
    FInMap: Boolean;
    { the strings of a character map write a character the encoding
      lacks as a character reference (HTML), not SERE0008 }
    FMapRefs: Boolean;
    FPlain: Boolean;
    { cdata-section-elements (the names in FPrep) apply (not html) }
    FUseCData: Boolean;
    { method html: 1 HTML5, 2 HTML 4; else 0. See InCData }
    FHtmlCData: Integer;
    { suppress-indentation (SetSuppress): there are names and the output
      is indented; FSupMode: the matching rules of the method (0 xml, 1
      xhtml, 2 html) }
    FHasSuppress: Boolean;
    FSupMode: Integer;
    { the most bytes to write (0: no limit; xecLimit beyond it) and the
      bytes written so far }
    FLimit: Int64;
    FWritten: Int64;
    { normalization-form (FNormalize: not none): applied to text, CDATA
      and attribute values, but not to what a character map writes }
    FNormalize: Boolean;
    FNormForm: TLandrixXmlNormalizationForm;
    { disable-output-escaping: the raw parts (TXPathOutputProperties); FRaw
      while one is written }
    FRawNodes: TXPathIntegerArray;
    FRawStarts: TXPathIntegerArray;
    FRawLengths: TXPathIntegerArray;
    FRawCData: TXPathIntegerArray;
    FRaw: Boolean;
    { while a part with cdata="yes" is written }
    FPartCData: Boolean;
    { doctype-system and doctype-public ('' for none); FDocNewline: a line
      break before the declaration (indent not "yes"); FWellFormed: one
      element and no text but white space at the top (doctype-system or
      standalone given; SEPM0004), FTopCount the elements there }
    FDocSystem: TLandrixXmlUtf8;
    FDocPublic: TLandrixXmlUtf8;
    FDocNewline: Boolean;
    FWellFormed: Boolean;
    FTopCount: Integer;
    { indent-unit and indent-attributes (TXPathOutputProperties) }
    FHasUnit: Boolean;
    FUnit: TLandrixXmlUtf8;
    FWrapAll, FWrapNone: Boolean;
    function Norm(const S: TLandrixXmlUtf8): TLandrixXmlUtf8;
    procedure SetDocType(Props: TXPathOutputProperties; Xml: Boolean);
    procedure PutDocType(const Name: TLandrixXmlUtf8);
    procedure TopElement(I: Integer);
    procedure TopText(I: Integer; const V: TLandrixXmlUtf8);
    procedure SetMap(Prep: TXPathOutputPrepared);
    function InCData(I: Integer): Boolean;
    procedure SetSuppress(Mode: Integer);
    function Suppressed(I: Integer): Boolean;
    procedure PutCData(const S: TLandrixXmlUtf8);
    function MappedAt(const S: TLandrixXmlUtf8; I: Integer; out N: Integer): Integer;
    procedure PutMapped(const S: TLandrixXmlUtf8; Attribute: Boolean);
    procedure PutUnmapped(const S: TLandrixXmlUtf8);
    procedure PutAttr(const Name, Value: TLandrixXmlUtf8);
    function MappedWhiteSpace(const S: TLandrixXmlUtf8): Boolean;
    function MappedQuotes(const S: TLandrixXmlUtf8): Integer;
    function MappedJavaLength(const S: TLandrixXmlUtf8): Int64;
    function HasMapped(const S: TLandrixXmlUtf8): Boolean;
    function InMapRange(const S: TLandrixXmlUtf8): Boolean;
    procedure Escape(const S: TLandrixXmlUtf8; Attribute: Boolean); virtual;
    procedure PutBytes(const S: TLandrixXmlUtf8);
    procedure PutEncoded(const S: TLandrixXmlUtf8);
    procedure Put(const S: TLandrixXmlUtf8);
    procedure Flush;
    procedure Spaces(N: Integer);
    procedure Units(Level: Integer);
    procedure Indent;
    procedure FlushPending;
    procedure PutEscaped(const AText: TLandrixXmlUtf8; Attribute: Boolean);
    procedure PutText(const S: TLandrixXmlUtf8);
    procedure SetRaw(Props: TXPathOutputProperties);
    function RawIndex(I: Integer): Integer;
    procedure WriteTextNode(I: Integer; const V: TLandrixXmlUtf8);
    procedure TextNode(I: Integer; const V: TLandrixXmlUtf8); virtual;
    procedure Node(I: Integer);
    procedure Element(I: Integer);
    procedure CheckStack(Local: Pointer);
  public
    constructor Create(Tree: TLandrixXmlXPathTree; Stream: TStream; Indent: Boolean);
  end;

constructor TSerializer.Create(Tree: TLandrixXmlXPathTree; Stream: TStream; Indent: Boolean);
var
  Base: Integer;
begin
  inherited Create;
  Base := 0;
  FStackBase := PAnsiChar(@Base);
  { on Windows 3/4 of the program's stack; elsewhere (8 MB) 4 MB }
  FStackBudget := LandrixXmlDefaultMaxStackBytes;
  if FStackBudget <= 0 then
    FStackBudget := 4 * 1024 * 1024;
  FTree := Tree;
  FStream := Stream;
  FIndent := Indent;
  FSuppressedAt := -1;
  FOutput := xoeUtf8;
  SetLength(FBuffer, 65536);
end;

procedure TSerializer.SetMap(Prep: TXPathOutputPrepared);
begin
  FPrep := Prep;
  FHasMap := Prep.HasMap;
end;

const
  XhtmlNamespace = 'http://www.w3.org/1999/xhtml';
  { the namespaces of prefix normalization (HTML5, XHTML5) }
  SvgNamespace = 'http://www.w3.org/2000/svg';
  MathMLNamespace = 'http://www.w3.org/1998/Math/MathML';

function IsWhiteSpace(const S: TLandrixXmlUtf8): Boolean; forward;
function CompareBytes8(const A, B: TLandrixXmlUtf8): Integer; forward;
procedure SortDeclarations(var Prefixes, Uris: TLandrixXmlUtf8Array); forward;
function Lower8(const S: TLandrixXmlUtf8): TLandrixXmlUtf8; forward;
function JavaLength(const S: TLandrixXmlUtf8): Integer; forward;
procedure OutputTooLarge; forward;

procedure TSerializer.SetDocType(Props: TXPathOutputProperties; Xml: Boolean);
begin
  FDocSystem := Props.Value('doctype-system', '');
  FDocPublic := Props.Value('doctype-public', '');
  FDocNewline := Props.Value('indent', '') <> 'yes';
  FWellFormed := Xml and ((FDocSystem <> '') or Props.Has('standalone') and
    (Props.Value('standalone', '') <> 'omit'));
end;

{ the document type declaration as Saxon writes it: the system literal in
  single quotes if it has a double quote, the public one always in double
  quotes }
procedure TSerializer.PutDocType(const Name: TLandrixXmlUtf8);
var
  S, Sys: TLandrixXmlUtf8;
  I, N: Integer;
  Code: Cardinal;
  B: Byte;
begin
  { a character the encoding lacks is a question mark (as Saxon's writer
    replaces it) }
  Sys := '';
  I := 1;
  while I <= Length(FDocSystem) do
  begin
    N := 1;
    Code := Ord(FDocSystem[I]);
    if Code >= $80 then
    begin
      N := LandrixXmlDecodeUtf8(PAnsiChar(FDocSystem) + I - 1, Length(FDocSystem) - I + 1, Code);
      if N = 0 then
      begin
        N := 1;
        Code := $FFFD;
      end;
    end;
    if not LandrixXmlOutputEncodingHas(FOutput, Code, B) then
      Sys := Sys + '?'
    else
      Sys := Sys + Copy(FDocSystem, I, N);
    Inc(I, N);
  end;
  if Pos8Byte('"', Sys) then
    S := '''' + Sys + ''''
  else
    S := '"' + Sys + '"';
  Put('<!DOCTYPE ' + Name + #10);
  if FDocPublic = '' then
    Put('  SYSTEM ' + S + '>' + #10)
  else if FDocSystem = '' then
    Put('  PUBLIC "' + FDocPublic + '">' + #10)
  else
    Put('  PUBLIC "' + FDocPublic + '" ' + S + '>' + #10);
end;

{ an element at the top: the second one is an error where the document
  must be well-formed }
procedure TSerializer.TopElement(I: Integer);
begin
  if (FTree.Parent[I] < 0) or (FTree.Kind[FTree.Parent[I]] <> xnkDocument) then
    Exit;
  Inc(FTopCount);
  if FWellFormed and (FTopCount > 1) then
    raise ELandrixXmlXPathError.CreateXPath('SEPM0004', 'with standalone or doctype-system the document ' +
      'must have one element at the top');
end;

procedure TSerializer.TopText(I: Integer; const V: TLandrixXmlUtf8);
begin
  { white space a character map makes text counts (Saxon) }
  if FWellFormed and (FTree.Parent[I] >= 0) and (FTree.Kind[FTree.Parent[I]] = xnkDocument) and
    (not IsWhiteSpace(V) or FHasMap and not MappedWhiteSpace(V)) then
    raise ELandrixXmlXPathError.CreateXPath('SEPM0004', 'with standalone or doctype-system the document ' +
      'must not have text at the top');
end;

function TSerializer.Norm(const S: TLandrixXmlUtf8): TLandrixXmlUtf8;
var
  I: Integer;
begin
  Result := S;
  if not FNormalize then
    Exit;
  for I := 1 to Length(S) do
    if Ord(S[I]) >= $80 then
    begin
      Result := LandrixXmlNormalizeUtf8(S, FNormForm);
      Exit;
    end;
end;

{ the Clark names of a property value (separated by spaces) }
function SplitClarkNames(const V: TLandrixXmlUtf8): TLandrixXmlUtf8Array;
var
  I, Start, N: Integer;
begin
  Result := nil;
  N := 0;
  I := 1;
  while I <= Length(V) do
  begin
    while (I <= Length(V)) and (V[I] = ' ') do
      Inc(I);
    Start := I;
    { a namespace URI in braces may hold spaces: the name goes on after
      the closing brace }
    if (I <= Length(V)) and (V[I] = '{') then
      while (I <= Length(V)) and (V[I] <> '}') do
        Inc(I);
    while (I <= Length(V)) and (V[I] <> ' ') do
      Inc(I);
    if I > Start then
    begin
      { grown by doubling, cut to N at the end }
      if N = Integer(Length(Result)) then
        SetLength(Result, 2 * N + 4);
      Result[N] := Copy(V, Start, I - Start);
      Inc(N);
    end;
  end;
  SetLength(Result, N);
end;

function XPathClarkNamesOk(const V: TLandrixXmlUtf8): Boolean;
var
  Names: TLandrixXmlUtf8Array;
  I, B: Integer;
  Local: TLandrixXmlUtf8;
begin
  Result := False;
  Names := SplitClarkNames(V);
  for I := 0 to Integer(Length(Names)) - 1 do
  begin
    Local := Names[I];
    if Local[1] = '{' then
    begin
      B := 2;
      while (B <= Length(Local)) and (Local[B] <> '}') do
        Inc(B);
      { no closing brace, no URI between the braces, or an opening one in
        it }
      if (B > Length(Local)) or (B = 2) or Pos8Byte('{', Copy(Local, 2, B - 2)) then
        Exit;
      Local := Copy(Local, B + 1, MaxInt);
    end;
    if (Local = '') or Pos8Byte(':', Local) or (LandrixXmlCheckName(PAnsiChar(Local), Length(Local)) <> -1) then
      Exit;
  end;
  Result := True;
end;

{ whether the sorted List holds S (a binary search) }
function FindName(const List: TLandrixXmlUtf8Array; const S: TLandrixXmlUtf8): Boolean;
var
  Lo, Hi, Mid, C: Integer;
begin
  Result := True;
  Lo := 0;
  Hi := Integer(Length(List)) - 1;
  while Lo <= Hi do
  begin
    Mid := Lo + (Hi - Lo) div 2;
    C := CompareBytes8(List[Mid], S);
    if C = 0 then
      Exit;
    if C < 0 then
      Lo := Mid + 1
    else
      Hi := Mid - 1;
  end;
  Result := False;
end;

{ suppress-indentation (Serialization 3.1 sections 5.1.4, 6.1.4 and
  7.4.3; the names prepared in FPrep): Mode 0 (xml) an element matches a
  name of the list if their expanded names are equal; 1 (xhtml) also if
  both are in no namespace and their local names equal without regard to
  case (of the ASCII letters); 2 (html, HTML 4 too as in Saxon) also if
  one is in no namespace, the other in the XHTML namespace and their
  local names equal without regard to case. Only with indent: it changes
  nothing else. }
procedure TSerializer.SetSuppress(Mode: Integer);
begin
  FSupMode := Mode;
  FHasSuppress := FIndent and FPrep.HasSuppress;
end;

{ whether the element I is one of suppress-indentation (SetSuppress) }
function TSerializer.Suppressed(I: Integer): Boolean;
var
  Uri, Local: TLandrixXmlUtf8;
begin
  Result := False;
  if not FHasSuppress then
    Exit;
  Uri := FTree.NamespaceUriUtf8(I);
  Local := FTree.LocalNameUtf8(I);
  if Uri = '' then
    Result := FindName(FPrep.SupExact, Local)
  else
    Result := FindName(FPrep.SupExact, '{' + Uri + '}' + Local);
  if Result or (FSupMode = 0) then
    Exit;
  { without regard to case: an element in no namespace and a name in no
    namespace (xhtml and html), or one of them in the XHTML namespace
    (html). An element and a name both in the XHTML namespace
    match by their expanded names only, as for xml (the three cases of
    Serialization 3.1 section 7.4.3 name no other) }
  Local := Lower8(Local);
  if Uri = '' then
    Result := FindName(FPrep.SupNoNs, Local) or (FSupMode = 2) and FindName(FPrep.SupXhtml, Local)
  else if (Uri = XhtmlNamespace) and (FSupMode = 2) then
    Result := FindName(FPrep.SupNoNs, Local);
end;

{ whether the text node I (or its part with cdata="yes") goes into a CDATA
  section: a child of a cdata-section-elements element }
function TSerializer.InCData(I: Integer): Boolean;
var
  P: Integer;
  Name: TLandrixXmlUtf8;
begin
  Result := FUseCData and FPartCData and (FHtmlCData = 0);
  if Result or not FUseCData or (Length(FPrep.CData) = 0) then
    Exit;
  P := FTree.Parent[I];
  if (P < 0) or (FTree.Kind[P] <> xnkElement) then
    Exit;
  Name := FTree.NamespaceUriUtf8(P);
  { not for an HTML element, where a CDATA section is no text; Saxon
    writes one in an element of the XHTML namespace in HTML5 too (Saxon
    difference: html-cdata-xhtml) }
  if (FHtmlCData > 0) and ((Name = '') or (FHtmlCData = 1) and (Name = XhtmlNamespace)) then
    Exit;
  if Name = '' then
    Name := FTree.LocalNameUtf8(P)
  else
    Name := '{' + Name + '}' + FTree.LocalNameUtf8(P);
  Result := FindName(FPrep.CData, Name);
end;

{ a text in CDATA sections, as Saxon writes it: nothing escaped or mapped;
  "]]>" split between two sections; a character the encoding lacks as a
  character reference between sections (no empty section) }
procedure TSerializer.PutCData(const S: TLandrixXmlUtf8);
var
  I, N, Start: Integer;
  Code: Cardinal;
  B: Byte;
  Open: Boolean;
begin
  Open := False;
  Start := 1;
  I := 1;
  while I <= Length(S) do
  begin
    N := 1;
    Code := Ord(S[I]);
    if Code >= $80 then
    begin
      N := LandrixXmlDecodeUtf8(PAnsiChar(S) + I - 1, Length(S) - I + 1, Code);
      if N = 0 then
      begin
        N := 1;
        Code := $FFFD;
      end;
    end;
    if not LandrixXmlOutputEncodingHas(FOutput, Code, B) then
    begin
      if Open then
      begin
        Put(Copy(S, Start, I - Start));
        Put(']]>');
        Open := False;
      end;
      Put('&#x' + LandrixXmlStringToUtf8(LowerCase(IntToHex(Code, 1))) + ';');
      Inc(I, N);
      Continue;
    end;
    if not Open then
    begin
      Put('<![CDATA[');
      Open := True;
      Start := I;
    end;
    if (S[I] = ']') and (I + 2 <= Length(S)) and (S[I + 1] = ']') and (S[I + 2] = '>') then
    begin
      Put(Copy(S, Start, I + 2 - Start));
      Put(']]><![CDATA[');
      Start := I + 2;
      Inc(I, 2);
    end
    else
      Inc(I, N);
  end;
  if Open then
  begin
    Put(Copy(S, Start, Length(S) - Start + 1));
    Put(']]>');
  end;
end;

{ the index of the mapped character at S[I] (-1: none); N its length in
  bytes }
function TSerializer.MappedAt(const S: TLandrixXmlUtf8; I: Integer; out N: Integer): Integer;
var
  Code: Cardinal;
begin
  Result := -1;
  N := 1;
  if Ord(S[I]) < $80 then
  begin
    Result := FPrep.MapAscii[Ord(S[I])];
    Exit;
  end;
  N := LandrixXmlDecodeUtf8(PAnsiChar(S) + I - 1, Length(S) - I + 1, Code);
  if N = 0 then
  begin
    N := 1;
    Exit;
  end;
  Result := FPrep.MapIndex(Code);
end;

{ text or an attribute value with the character map: the parts between
  mapped characters escaped, the strings of the mapped characters as they
  are (SERE0008 for a character of them the encoding does not have) }
procedure TSerializer.PutMapped(const S: TLandrixXmlUtf8; Attribute: Boolean);
var
  I, N, K, Start: Integer;
  Saved: Boolean;
begin
  FInMap := True;
  try
    Start := 1;
    I := 1;
    while I <= Length(S) do
    begin
      K := MappedAt(S, I, N);
      if K >= 0 then
      begin
        Escape(Norm(Copy(S, Start, I - Start)), Attribute);
        { not escaped; a character the encoding lacks is SERE0008, in
          HTML a character reference (Saxon) }
        Saved := FEscape;
        FEscape := FMapRefs;
        try
          Put(FPrep.MapStrings[K]);
        finally
          FEscape := Saved;
        end;
        Start := I + N;
      end;
      Inc(I, N);
    end;
    Escape(Norm(Copy(S, Start, Length(S) - Start + 1)), Attribute);
  finally
    FInMap := False;
  end;
end;

{ whether S has a character of the character map }
function TSerializer.HasMapped(const S: TLandrixXmlUtf8): Boolean;
var
  I, N: Integer;
begin
  Result := True;
  I := 1;
  while I <= Length(S) do
  begin
    if MappedAt(S, I, N) >= 0 then
      Exit;
    Inc(I, N);
  end;
  Result := False;
end;

{ whether S has a character from the lowest to the highest mapped one
  (code points), mapped or not }
function TSerializer.InMapRange(const S: TLandrixXmlUtf8): Boolean;
var
  I, N: Integer;
  Code: Cardinal;
begin
  Result := True;
  I := 1;
  while I <= Length(S) do
  begin
    N := 1;
    Code := Ord(S[I]);
    if Code >= $80 then
    begin
      N := LandrixXmlDecodeUtf8(PAnsiChar(S) + I - 1, Length(S) - I + 1, Code);
      if N = 0 then
      begin
        N := 1;
        Code := 0;
      end;
    end;
    if (Code >= FPrep.MapMin) and (Code <= FPrep.MapMax) then
      Exit;
    Inc(I, N);
  end;
  Result := False;
end;

{ Name="Value", the value escaped and mapped; in apostrophes for a value
  that has a quotation mark and no apostrophe once mapped, if it has a
  character from the lowest to the highest mapped one, mapped or not (as
  Saxon, which looks at that range first) }
procedure TSerializer.PutAttr(const Name, Value: TLandrixXmlUtf8);
var
  Delimiter: TLandrixXmlUtf8;
begin
  Delimiter := '"';
  if FHasMap and InMapRange(Value) and (MappedQuotes(Value) = 1) then
    Delimiter := #39;
  Put(Name + '=' + Delimiter);
  Escape(Value, True);
  Put(Delimiter);
end;

{ the most bytes a serialization to a string writes (1 GB) }
const
  MaxSerialOutput = MaxInt div 2;

procedure OutputTooLarge;
begin
  raise ELandrixXmlError.CreateCode(xecLimit, 'serialization: the result is larger than 1 GB');
end;

{ whether S with the strings of its mapped characters (the text between
  them normalized) is white space only, without making it }
function TSerializer.MappedWhiteSpace(const S: TLandrixXmlUtf8): Boolean;
var
  I, N, K, Start: Integer;
begin
  Result := False;
  Start := 1;
  I := 1;
  while I <= Length(S) do
  begin
    K := MappedAt(S, I, N);
    if K >= 0 then
    begin
      if not IsWhiteSpace(Norm(Copy(S, Start, I - Start))) or (FPrep.MapFlags(K) and 4 = 0) then
        Exit;
      Start := I + N;
    end;
    Inc(I, N);
  end;
  Result := IsWhiteSpace(Norm(Copy(S, Start, Length(S) - Start + 1)));
end;

{ whether S with the strings of its mapped characters (the text between
  them normalized) has a quotation mark (1) and an apostrophe (2), without
  making it }
function TSerializer.MappedQuotes(const S: TLandrixXmlUtf8): Integer;
var
  I, N, K, Start: Integer;

  procedure Part(const X: TLandrixXmlUtf8);
  begin
    if Pos8Byte('"', X) then
      Result := Result or 1;
    if Pos8Byte(#39, X) then
      Result := Result or 2;
  end;

begin
  Result := 0;
  Start := 1;
  I := 1;
  while I <= Length(S) do
  begin
    K := MappedAt(S, I, N);
    if K >= 0 then
    begin
      Part(Norm(Copy(S, Start, I - Start)));
      Result := Result or (FPrep.MapFlags(K) and 3);
      Start := I + N;
    end;
    Inc(I, N);
  end;
  Part(Norm(Copy(S, Start, Length(S) - Start + 1)));
end;

{ the length of S with the strings of its mapped characters (the text
  between them normalized) in UTF-16 code units plus two for each
  mapped character (Saxon counts the markers around its strings), without
  making it }
function TSerializer.MappedJavaLength(const S: TLandrixXmlUtf8): Int64;
var
  I, N, K, Start: Integer;
begin
  if not FHasMap then
  begin
    Result := JavaLength(Norm(S));
    Exit;
  end;
  Result := 0;
  Start := 1;
  I := 1;
  while I <= Length(S) do
  begin
    K := MappedAt(S, I, N);
    if K >= 0 then
    begin
      Inc(Result, Int64(JavaLength(Norm(Copy(S, Start, I - Start)))) + FPrep.MapJavaLength(K) + 2);
      Start := I + N;
    end;
    Inc(I, N);
  end;
  Inc(Result, JavaLength(Norm(Copy(S, Start, Length(S) - Start + 1))));
end;

{ an attribute value without the character map (a namespace URI, an
  escaped URI) }
procedure TSerializer.PutUnmapped(const S: TLandrixXmlUtf8);
var
  Saved: Boolean;
begin
  Saved := FInMap;
  FInMap := True;
  try
    Escape(S, True);
  finally
    FInMap := Saved;
  end;
end;

procedure TSerializer.Escape(const S: TLandrixXmlUtf8; Attribute: Boolean);
begin
  if FPlain then
    Put(S)
  else
    PutEscaped(S, Attribute);
end;

procedure TSerializer.Flush;
begin
  if FLength > 0 then
    FStream.WriteBuffer(PAnsiChar(FBuffer)^, FLength);
  FLength := 0;
end;

procedure TSerializer.Put(const S: TLandrixXmlUtf8);
var
  I: Integer;
begin
  if FOutput <> xoeUtf8 then
    for I := 1 to Length(S) do
      if Ord(S[I]) >= $80 then
      begin
        PutEncoded(S);
        Exit;
      end;
  PutBytes(S);
end;

{ S (UTF-8, with a byte above 7F) in an encoding other than UTF-8 }
procedure TSerializer.PutEncoded(const S: TLandrixXmlUtf8);
var
  I, N, Count: Integer;
  Code: Cardinal;
  B: Byte;
  R: TLandrixXmlUtf8;
begin
  R := '';
  SetLength(R, Length(S));
  Count := 0;
  I := 1;
  while I <= Length(S) do
  begin
    if Ord(S[I]) < $80 then
    begin
      Inc(Count);
      R[Count] := S[I];
      Inc(I);
      Continue;
    end;
    N := LandrixXmlDecodeUtf8(PAnsiChar(S) + I - 1, Length(S) - I + 1, Code);
    if N = 0 then
    begin
      N := 1;
      Code := $FFFD;
    end;
    if LandrixXmlOutputEncodingHas(FOutput, Code, B) then
    begin
      Inc(Count);
      R[Count] := AnsiChar(B);
    end
    else if FEscape then
    begin
      { the part so far and the reference written out (linear time) }
      PutBytes(Copy(R, 1, Count));
      Count := 0;
      PutBytes('&#x' + LandrixXmlStringToUtf8(LowerCase(IntToHex(Code, 1))) + ';');
    end
    else
      raise ELandrixXmlXPathError.CreateXPath('SERE0008', 'output character not available in this encoding (x' +
        LowerCase(IntToHex(Code, 1)) + ')');
    Inc(I, N);
  end;
  SetLength(R, Count);
  PutBytes(R);
end;

procedure TSerializer.PutBytes(const S: TLandrixXmlUtf8);
var
  N: Integer;
begin
  N := Length(S);
  if N = 0 then
    Exit;
  if FLimit > 0 then
  begin
    Inc(FWritten, N);
    if FWritten > FLimit then
      OutputTooLarge;
  end;
  if N > Length(FBuffer) - FLength then
  begin
    Flush;
    if N > Length(FBuffer) then
    begin
      FStream.WriteBuffer(PAnsiChar(S)^, N);
      Exit;
    end;
  end;
  Move(PAnsiChar(S)^, FBuffer[FLength + 1], N);
  Inc(FLength, N);
end;

{ a line break and N spaces }
procedure TSerializer.Spaces(N: Integer);
var
  S: TLandrixXmlUtf8;
  I: Integer;
begin
  S := '';
  SetLength(S, 1 + N);
  S[1] := #10;
  for I := 2 to Length(S) do
    S[I] := ' ';
  Put(S);
end;

{ a line break and Level times the string of indent-unit }
procedure TSerializer.Units(Level: Integer);
var
  S: TLandrixXmlUtf8;
  I, N: Integer;
begin
  N := Integer(Length(FUnit));
  if (N > 0) and (Level > (MaxInt - 1) div N) then
    OutputTooLarge;
  S := '';
  SetLength(S, 1 + Level * N);
  S[1] := #10;
  for I := 2 to Length(S) do
    S[I] := FUnit[(I - 2) mod N + 1];
  Put(S);
end;

{ a line break and the indentation of the level (instead of the white
  space held back), none where xml:space keeps the white space }
procedure TSerializer.Indent;
begin
  if FSuppressedAt >= 0 then
  begin
    FlushPending;
    Exit;
  end;
  FHasPending := False;
  FPending := '';
  if FHasUnit then
    Units(FLevel)
  else
    Spaces(3 * FLevel);
  FSameLine := False;
end;

procedure TSerializer.FlushPending;
var
  Saved: Boolean;
begin
  if not FHasPending then
    Exit;
  FHasPending := False;
  Saved := FRaw;
  FRaw := FPendingRaw;
  try
    PutText(FPending);
  finally
    FRaw := Saved;
  end;
  FPending := '';
end;

{ text (Attribute False) or an attribute value escaped as Saxon's XML
  emitter does: < > & and carriage returns (in attributes also " and the
  other white space), U+007F to U+009F and U+2028 as character references
  in every encoding }
procedure TSerializer.PutEscaped(const AText: TLandrixXmlUtf8; Attribute: Boolean);
var
  I, Start, N: Integer;
  R, S: TLandrixXmlUtf8;
  Saved: Boolean;
begin
  if FHasMap and not FInMap then
  begin
    PutMapped(AText, Attribute);
    Exit;
  end;
  { mapped text is normalized by PutMapped (and a namespace URI not) }
  if FInMap then
    S := AText
  else
    S := Norm(AText);
  Saved := FEscape;
  FEscape := True;
  { disable-output-escaping: nothing escaped but the characters the
    encoding does not have }
  if FRaw and not Attribute then
  begin
    Put(S);
    FEscape := Saved;
    Exit;
  end;
  Start := 1;
  I := 1;
  while I <= Length(S) do
  begin
    R := '';
    N := 1;
    case S[I] of
      '<': R := '&lt;';
      '>': R := '&gt;';
      '&': R := '&amp;';
      #13: R := '&#xD;';
      #127: R := '&#x7f;';
      { not allowed as characters in XML 1.0 (they may come from a
        parameter): a character reference, as Saxon writes them }
      #1..#8, #11, #12, #14..#31:
        R := '&#x' + LandrixXmlStringToUtf8(LowerCase(IntToHex(Ord(S[I]), 1))) + ';';
      '"':
        if Attribute then
          R := '&#34;';
      #9:
        if Attribute then
          R := '&#x9;';
      #10:
        if Attribute then
          R := '&#xA;';
      #$C2:
        if (I < Length(S)) and (Ord(S[I + 1]) >= $80) and (Ord(S[I + 1]) <= $9F) then
        begin
          R := '&#x' + LandrixXmlStringToUtf8(LowerCase(IntToHex(Ord(S[I + 1]), 2))) + ';';
          N := 2;
        end;
      #$E2:
        if (I + 2 <= Length(S)) and (S[I + 1] = #$80) and (S[I + 2] = #$A8) then
        begin
          R := '&#x2028;';
          N := 3;
        end;
    end;
    if R <> '' then
    begin
      Put(Copy(S, Start, I - Start));
      Put(R);
      Start := I + N;
    end;
    Inc(I, N);
  end;
  Put(Copy(S, Start, Length(S) - Start + 1));
  FEscape := Saved;
end;

procedure TSerializer.PutText(const S: TLandrixXmlUtf8);
begin
  PutEscaped(S, False);
end;

function IsWhiteSpace(const S: TLandrixXmlUtf8): Boolean;
var
  I: Integer;
begin
  Result := False;
  for I := 1 to Length(S) do
    if not (S[I] in [#9, #10, #13, ' ']) then
      Exit;
  Result := True;
end;

{ <0, 0 or >0 as A sorts before, with or after B in the order of their
  UTF-16 code units (Saxon), whatever the code page: the UTF-8 bytes,
  with the lead bytes EE and EF (U+E000..U+FFFF) after F0..F4 (the
  characters beyond U+FFFF, surrogates in UTF-16) }
function CompareBytes8(const A, B: TLandrixXmlUtf8): Integer;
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
      if (X = $EE) or (X = $EF) then
        Inc(X, $10);
      if (Y = $EE) or (Y = $EF) then
        Inc(Y, $10);
      Result := X - Y;
      Exit;
    end;
  Result := Length(A) - Length(B);
end;

{ the declarations in the order of their prefixes (as Saxon writes them;
  the default namespace first): the UTF-8 bytes compared, stable,
  a merge sort of positions over keys converted once, so an
  element with very many declarations stays O(n log n). }
procedure SortDeclarations(var Prefixes, Uris: TLandrixXmlUtf8Array);
var
  Keys: TLandrixXmlUtf8Array;
  Order, Tmp: array of Integer;
  NewPrefixes, NewUris: TLandrixXmlUtf8Array;
  N, Width, Lo, Mid, Hi, A, B, K: Integer;
begin
  N := Integer(Length(Prefixes));
  if N < 2 then
    Exit;
  Keys := nil;
  Order := nil;
  Tmp := nil;
  NewPrefixes := nil;
  NewUris := nil;
  SetLength(Keys, N);
  SetLength(Order, N);
  SetLength(Tmp, N);
  for K := 0 to N - 1 do
  begin
    Keys[K] := Prefixes[K];
    Order[K] := K;
  end;
  Width := 1;
  while Width < N do
  begin
    Lo := 0;
    while Lo < N do
    begin
      { clamped before the sum could pass MaxInt }
      if Width >= N - Lo then
        Mid := N
      else
        Mid := Lo + Width;
      if Width >= N - Mid then
        Hi := N
      else
        Hi := Mid + Width;
      A := Lo;
      B := Mid;
      K := Lo;
      while K < Hi do
      begin
        { the left element first on equal keys: stable }
        if (B >= Hi) or ((A < Mid) and (CompareBytes8(Keys[Order[A]], Keys[Order[B]]) <= 0)) then
        begin
          Tmp[K] := Order[A];
          Inc(A);
        end
        else
        begin
          Tmp[K] := Order[B];
          Inc(B);
        end;
        Inc(K);
      end;
      Lo := Hi;
    end;
    for K := 0 to N - 1 do
      Order[K] := Tmp[K];
    if Width > N div 2 then
      Width := N
    else
      Width := Width * 2;
  end;
  SetLength(NewPrefixes, N);
  SetLength(NewUris, N);
  for K := 0 to N - 1 do
  begin
    NewPrefixes[K] := Prefixes[Order[K]];
    NewUris[K] := Uris[Order[K]];
  end;
  Prefixes := NewPrefixes;
  Uris := NewUris;
end;

{ the length of S as Java counts it (UTF-16 code units) }
function JavaLength(const S: TLandrixXmlUtf8): Integer;
var
  I: Integer;
begin
  Result := 0;
  for I := 1 to Length(S) do
    if Ord(S[I]) and $C0 <> $80 then
    begin
      Inc(Result);
      if Ord(S[I]) >= $F0 then
        Inc(Result);
    end;
end;

{ An element, indented as Saxon does: a line break before a start tag
  that follows a start or end tag, before an end tag, a comment or a
  processing instruction that follows an end tag; white space text where
  a line break goes is dropped; nothing of it inside an element with
  xml:space="preserve". The declarations and attributes of a start tag
  whose names and values are longer than 80 characters (counted as Saxon
  does) go on lines of their own, under the first one. }
{ Before an element: a tree built through the API has no depth limit (a
  parsed document has the reader's MaxDepth). }
procedure TSerializer.CheckStack(Local: Pointer);
var
  Used: Integer;
begin
  Used := LandrixXmlStackUsed(FStackBase, Local);
  if Used > FStackBudget then
    raise ELandrixXmlXPathError.CreateXPathAt(xecLimit, 'FOER0000', 'result tree too deep to serialize (more than ' +
      IntToStr(FStackBudget) + ' bytes of stack)', 0, 0);
end;

procedure TSerializer.Element(I: Integer);
var
  Prefixes, Uris: TLandrixXmlUtf8Array;
  K, C, AttrIndent: Integer;
  Len: Int64;
  Wrap, First: Boolean;
  Name: TLandrixXmlUtf8;

  procedure Separator;
  begin
    if First or not Wrap then
      Put(' ')
    else if FHasUnit then
      Units(FLevel)
    else
      Spaces(AttrIndent);
    First := False;
  end;

begin
  CheckStack(@K);
  if FIndent then
  begin
    if FAfterStart or FAfterEnd then
      Indent
    else
      FlushPending;
  end;
  TopElement(I);
  if (FTopCount = 1) and (FLevel = 0) and (FDocSystem <> '') then
  begin
    if FDocNewline then
      Put(#10);
    PutDocType(FTree.NameUtf8(I));
  end;
  Inc(FLevel);
  Name := FTree.NameUtf8(I);
  FTree.GetDeclarations(I, Prefixes, Uris);
  Wrap := False;
  AttrIndent := 0;
  if FIndent then
  begin
    if FSuppressedAt < 0 then
      for K := I + 1 to I + FTree.AttributeCount[I] do
        if (FTree.NamespaceUriUtf8(K) = LandrixXmlNamespaceXml) and (FTree.LocalNameUtf8(K) = 'space') and
          (Trim8Ws(Norm(FTree.ValueUtf8(K))) = 'preserve') then
          FSuppressedAt := FLevel;
    { an element of suppress-indentation: its content as with
      xml:space="preserve" (also its own attributes on one line) }
    if (FSuppressedAt < 0) and Suppressed(I) then
      FSuppressedAt := FLevel;
    FSameLine := True;
    FAfterStart := True;
    FAfterEnd := False;
    if FSuppressedAt < 0 then
    begin
      Len := 0;
      for K := 0 to Integer(Length(Prefixes)) - 1 do
        if Prefixes[K] = '' then
          Inc(Len, Int64(9) + JavaLength(Uris[K]))
        else
          Inc(Len, Int64(JavaLength(Prefixes[K])) + 10 + JavaLength(Uris[K]));
      for K := I + 1 to I + FTree.AttributeCount[I] do
      begin
        { the mapped value, and two for each mapped character (Saxon counts
          the markers around its strings) }
        Inc(Len, Int64(JavaLength(FTree.LocalNameUtf8(K))) + MappedJavaLength(FTree.ValueUtf8(K)) + 4);
        if FTree.PrefixUtf8(K) = '' then
          Inc(Len, 4)
        else
          Inc(Len, Int64(JavaLength(FTree.PrefixUtf8(K))) + 5);
      end;
      Wrap := (Len > 80) and not FWrapNone or FWrapAll;
      AttrIndent := 3 * (FLevel - 1) + 2 + JavaLength(Name);
    end;
  end;
  Put('<' + Name);
  SortDeclarations(Prefixes, Uris);
  First := True;
  for K := 0 to Integer(Length(Prefixes)) - 1 do
  begin
    Separator;
    if Prefixes[K] = '' then
      Put('xmlns="')
    else
      Put('xmlns:' + Prefixes[K] + '="');
    PutUnmapped(Uris[K]);
    Put('"');
  end;
  for K := I + 1 to I + FTree.AttributeCount[I] do
  begin
    Separator;
    PutAttr(FTree.NameUtf8(K), FTree.ValueUtf8(K));
  end;
  C := FTree.FirstChild(I);
  if C >= 0 then
  begin
    Put('>');
    while C >= 0 do
    begin
      Node(C);
      C := FTree.NextSibling[C];
    end;
  end;
  Dec(FLevel);
  if FIndent then
  begin
    if FAfterEnd and not FSameLine then
      Indent
    else
      FlushPending;
  end;
  if FTree.FirstChild(I) < 0 then
    Put('/>')
  else
    Put('</' + Name + '>');
  if FIndent then
  begin
    FSameLine := False;
    FAfterEnd := True;
    FAfterStart := False;
    if FLevel = FSuppressedAt - 1 then
      FSuppressedAt := -1;
  end;
end;

procedure TSerializer.SetRaw(Props: TXPathOutputProperties);
begin
  FRawNodes := Props.RawNodes;
  FRawStarts := Props.RawStarts;
  FRawLengths := Props.RawLengths;
  FRawCData := Props.RawCData;
end;

{ the first raw part of text node I, -1 if it has none }
function TSerializer.RawIndex(I: Integer): Integer;
var
  Lo, Hi, Mid: Integer;
begin
  Result := -1;
  Lo := 0;
  Hi := Integer(Length(FRawNodes)) - 1;
  while Lo <= Hi do
  begin
    Mid := (Lo + Hi) div 2;
    if FRawNodes[Mid] < I then
      Lo := Mid + 1
    else
    begin
      if FRawNodes[Mid] = I then
        Result := Mid;
      Hi := Mid - 1;
    end;
  end;
end;

{ a text node; one with raw parts (disable-output-escaping) is written
  part by part as Saxon receives them, the raw ones without escaping }
procedure TSerializer.WriteTextNode(I: Integer; const V: TLandrixXmlUtf8);
var
  K, P: Integer;
  Whole: Boolean;
begin
  K := RawIndex(I);
  if K < 0 then
  begin
    TextNode(I, V);
    Exit;
  end;
  P := 1;
  { in a cdata-section-elements element the whole text is one section }
  Whole := InCData(I);
  while (K < Integer(Length(FRawNodes))) and (FRawNodes[K] = I) do
  begin
    if Whole and (FRawCData[K] <> 0) then
    begin
      Inc(K);
      Continue;
    end;
    if FRawStarts[K] > P then
      TextNode(I, Copy(V, P, FRawStarts[K] - P));
    if FRawCData[K] <> 0 then
      FPartCData := True
    else
      FRaw := True;
    try
      TextNode(I, Copy(V, FRawStarts[K], FRawLengths[K]));
    finally
      FRaw := False;
      FPartCData := False;
    end;
    P := FRawStarts[K] + FRawLengths[K];
    Inc(K);
  end;
  if P <= Length(V) then
    TextNode(I, Copy(V, P, Length(V) - P + 1));
end;

{ text (of node I) in the XML output; a raw part is not put into a CDATA
  section (Saxon) }
procedure TSerializer.TextNode(I: Integer; const V: TLandrixXmlUtf8);
var
  Cdata: Boolean;
begin
  Cdata := InCData(I) and not FRaw;
  if FIndent then
  begin
    { white space with a mapped character, or in a CDATA section, is
      text (Saxon) }
    if (FSuppressedAt < 0) and IsWhiteSpace(V) and not (FHasMap and HasMapped(V)) and not Cdata then
    begin
      FlushPending;
      FPending := V;
      FPendingRaw := FRaw;
      FHasPending := True;
      Exit;
    end;
    FlushPending;
    if Pos8Byte(#10, V) then
      FSameLine := False;
    FAfterStart := False;
    FAfterEnd := False;
  end;
  if Cdata then
    PutCData(Norm(V))
  else
    PutText(V);
end;

procedure TSerializer.Node(I: Integer);
var
  C: Integer;
  V: TLandrixXmlUtf8;
begin
  case FTree.Kind[I] of
    xnkDocument:
      begin
        C := FTree.FirstChild(I);
        while C >= 0 do
        begin
          Node(C);
          C := FTree.NextSibling[C];
        end;
      end;
    xnkElement:
      Element(I);
    xnkText:
      begin
        V := FTree.ValueUtf8(I);
        TopText(I, V);
        WriteTextNode(I, V);
      end;
    xnkComment, xnkProcessingInstruction:
      begin
        if FIndent then
        begin
          if FAfterEnd then
            Indent
          else
            FlushPending;
        end;
        if FTree.Kind[I] = xnkComment then
          Put('<!--' + FTree.ValueUtf8(I) + '-->')
        else if FTree.ValueUtf8(I) = '' then
          Put('<?' + FTree.LocalNameUtf8(I) + '?>')
        else
          Put('<?' + FTree.LocalNameUtf8(I) + ' ' + FTree.ValueUtf8(I) + '?>');
      end;
  else
    { attributes belong to their element }
  end;
end;

{ --- method html ------------------------------------------------------------ }

const
  { the element classes of Saxon's HTML indenter: inline elements (no line
    break around them) and formatted ones (nothing changed inside) }
  HtmlInline = ' a abbr acronym applet area audio b basefont bdi bdo big br button canvas cite code data ' +
    'datalist del dfn em embed font i iframe img input ins kbd label map mark math meter noscript object ' +
    'output picture progress q ruby s samp script select small span strike strong sub sup svg template ' +
    'textarea time tt u var video wbr ';
  HtmlFormatted = ' pre script style textarea title xmp ';
  { the other elements of HTML. In Serialization 4.0 (7.1) an element of
    another name (a custom one) is as inline as span; Saxon and so the
    other profiles break the line around it }
  HtmlOther = ' address article aside base bgsound blockquote body caption center col colgroup command dd ' +
    'details dialog dir div dl dt fieldset figcaption figure footer form frame frameset h1 h2 h3 h4 h5 h6 ' +
    'head header hgroup hr html isindex keygen legend li link listing main menu menuitem meta nav noframes ' +
    'ol optgroup option p param picture plaintext portal rb rp rt rtc search section source summary table ' +
    'tbody td tfoot th thead tr track ul ';
  { the void elements of HTML5: no end tag }
  HtmlEmpty = ' area base basefont br col embed frame hr img input isindex keygen link meta param source ' +
    'track wbr ';
  { the elements without an end tag of HTML 4 (html-version 4.0 or 4.01,
    as Saxon). Saxon difference: html4-after-html5, Saxon takes those of
    HTML5 once it has written HTML5 in the same process }
  Html4Empty = ' area base basefont br col embed frame hr img input isindex link meta param ';
  { element+attribute written as the name alone when its value is the name
    (* any element) }
  HtmlBoolean = ' *+hidden area+nohref audio+autoplay audio+controls audio+loop audio+muted button+disabled ' +
    'button+autofocus button+formnovalidate details+open dialog+open dir+compact dl+compact ' +
    'fieldset+disabled form+novalidate frame+noresize hr+noshade img+ismap input+checked input+disabled ' +
    'input+multiple input+readonly input+required input+autofocus input+formnovalidate iframe+seamless ' +
    'keygen+autofocus keygen+disabled menu+compact object+declare object+typemustmatch ol+compact ' +
    'ol+reversed optgroup+disabled option+selected option+disabled script+defer script+async ' +
    'select+multiple select+disabled select+autofocus select+required style+scoped td+nowrap ' +
    'textarea+disabled textarea+readonly textarea+autofocus textarea+required th+nowrap track+default ' +
    'ul+compact video+autoplay video+controls video+loop video+muted ';
  { element+attribute holding a URI (escape-uri-attributes) }
  HtmlUri = ' form+action object+archive body+background q+cite blockquote+cite del+cite ins+cite ' +
    'object+classid object+codebase applet+codebase object+data button+datasrc div+datasrc input+datasrc ' +
    'object+datasrc select+datasrc span+datasrc table+datasrc textarea+datasrc script+for a+href a+name ' +
    'area+href link+href base+href img+longdesc frame+longdesc iframe+longdesc head+profile script+src ' +
    'input+src frame+src iframe+src img+src img+usemap input+usemap object+usemap ';
  { the elements of XHTML 1.0 with empty content: <br /> (method xhtml;
    the list of Serialization 3.1 section 6, as Saxon) }
  XhtmlEmpty = ' area base basefont br col embed frame hr img input isindex link meta param ';
  { the void elements of HTML5: <br/> (method xhtml with html-version 5) }
  Xhtml5Void = ' area base br col embed hr img input keygen link meta param source track wbr ';

type
  { Writes a tree as Saxon HE's HTML5 serializer and HTML indenter do;
    with FHtml4 as its HTML 4 serializer (no DOCTYPE unless one is asked
    for, only elements in no namespace are HTML ones, the others keep
    their prefixes and declarations and are <p/> when empty, SERE0014
    for a C1 control);
    with FXhtml as its XHTML serializer (XML names, namespaces and
    escaping, <br /> for the empty XHTML elements, the HTML indentation);
    with FXhtml5 too as its XHTML5 serializer (html-version 5: prefix
    normalization, <!DOCTYPE html>, <br/> for the void elements) }
  THtmlSerializer = class(TSerializer)
  private
    FHtml4: Boolean;
    FXhtml: Boolean;
    FXhtml5: Boolean;
    FHtmlLevel: Integer;
    FSameLine: Boolean;
    FAfterInline: Boolean;
    FAfterEndElement: Boolean;
    FInFormatted: Boolean;
    { per open element: 1 inline, 2 formatted }
    FFlags: array of Integer;
    { inside script or style (Saxon: greater than zero) }
    FInScript: Integer;
    FStarted: Boolean;
    { a start tag not yet closed with ">" }
    FOpenTag: Boolean;
    FEscapeUris: Boolean;
    FContentType: Boolean;
    { TXPathOutputProperties.Rules40 }
    FRules40: Boolean;
    FMediaType: TLandrixXmlUtf8;
    FEncoding: TLandrixXmlUtf8;
    { the default namespace of the output per open element }
    FDefaults: TLandrixXmlUtf8Array;
    { per output element: the prefixes of its attributes in the namespaces
      of prefix normalization }
    FXhtmlPrefixes: TLandrixXmlUtf8Array;
    FNsDepth: Integer;
    procedure CloseTag;
    procedure HtmlIndent;
    procedure HtmlText(const AText: TLandrixXmlUtf8; Attribute: Boolean);
    procedure Escape(const S: TLandrixXmlUtf8; Attribute: Boolean); override;
    procedure IndentedText(const AText: TLandrixXmlUtf8);
    procedure TextNode(I: Integer; const V: TLandrixXmlUtf8); override;
    procedure StartTag(const Name, Local: TLandrixXmlUtf8; IsHtml: Boolean; I: Integer);
    procedure EndTag(const Name, Local: TLandrixXmlUtf8; IsHtml: Boolean);
    procedure ContentTypeMeta(const Prefix: TLandrixXmlUtf8; IsHtml: Boolean);
    procedure XhtmlStartTag(const Name, Local: TLandrixXmlUtf8; I: Integer);
    procedure XhtmlEndTag(const Name, Local: TLandrixXmlUtf8; XhtmlElement: Boolean);
    procedure PushDefault;
    procedure NormalizedDeclarations(I: Integer; out Prefixes, Uris: TLandrixXmlUtf8Array);
    procedure CommentedPI(I: Integer);
    procedure HtmlNode(I: Integer);
  end;

{ the lower case of the ASCII letters of S }
function Lower8(const S: TLandrixXmlUtf8): TLandrixXmlUtf8;
var
  I: Integer;
begin
  Result := S;
  for I := 1 to Length(Result) do
    if Result[I] in ['A'..'Z'] then
      Result[I] := AnsiChar(Ord(Result[I]) + 32);
end;

function InList(const List: string; const Name: TLandrixXmlUtf8): Boolean;
begin
  Result := Pos(' ' + LandrixXmlUtf8ToString(Name) + ' ', List) > 0;
end;

{ escape-html-uri: the characters outside 32..126 as %HH of their UTF-8 bytes }
function EscapeHtmlUri(const S: TLandrixXmlUtf8): TLandrixXmlUtf8;
const
  Hex: array[0..15] of AnsiChar = ('0', '1', '2', '3', '4', '5', '6', '7', '8', '9', 'A', 'B', 'C', 'D',
    'E', 'F');
var
  I, W: Integer;
  V: TLandrixXmlUtf8;
begin
  Result := '';
  { in NFC first (Saxon) }
  V := LandrixXmlNormalizeUtf8(S, xnfNfc);
  SetLength(Result, 3 * Length(V));
  W := 0;
  for I := 1 to Length(V) do
    if (Ord(V[I]) < 32) or (Ord(V[I]) > 126) then
    begin
      Result[W + 1] := '%';
      Result[W + 2] := Hex[Ord(V[I]) div 16];
      Result[W + 3] := Hex[Ord(V[I]) mod 16];
      Inc(W, 3);
    end
    else
    begin
      Inc(W);
      Result[W] := V[I];
    end;
  SetLength(Result, W);
end;

procedure THtmlSerializer.CloseTag;
begin
  if FOpenTag then
  begin
    Put('>');
    FOpenTag := False;
  end;
end;

procedure THtmlSerializer.HtmlIndent;
begin
  CloseTag;
  if FHasUnit then
    Units(FHtmlLevel)
  else
    Spaces(3 * FHtmlLevel);
  FSameLine := False;
end;

{ Text as Saxon's HTML emitter escapes it: in text < > &, in attributes
  > & (not before "{") " and line breaks; U+00A0 as &nbsp;, the C1
  controls as character references (HTML 4: SERE0014); nothing inside
  script and style }
procedure THtmlSerializer.HtmlText(const AText: TLandrixXmlUtf8; Attribute: Boolean);
var
  I, Start, N: Integer;
  Code: Cardinal;
  R, S: TLandrixXmlUtf8;
  Drop, Saved: Boolean;
begin
  if FHasMap and not FInMap then
  begin
    PutMapped(AText, Attribute);
    Exit;
  end;
  if FXhtml then
  begin
    PutEscaped(AText, Attribute);
    Exit;
  end;
  { mapped text is normalized by PutMapped }
  if FInMap then
    S := AText
  else
    S := Norm(AText);
  Saved := FEscape;
  { disable-output-escaping (also in script and style): character
    references for what the encoding lacks, but see below }
  if FRaw and not Attribute then
  begin
    FEscape := not (FRules40 and (FInScript > 0));
    Put(S);
    FEscape := Saved;
    Exit;
  end;
  { script and style: nothing escaped, but character references for
    what the encoding lacks (Saxon); in Serialization 4.0 (7.5.2)
    SERE0008, as a script does not read them }
  if FInScript > 0 then
  begin
    FEscape := not FRules40;
    Put(S);
    FEscape := Saved;
    Exit;
  end;
  FEscape := True;
  Start := 1;
  I := 1;
  while I <= Length(S) do
  begin
    R := '';
    Drop := False;
    N := 1;
    case S[I] of
      '<':
        if not Attribute then
          R := '&lt;';
      '>':
        R := '&gt;';
      '&':
        if not Attribute or (I = Length(S)) or (S[I + 1] <> '{') then
          R := '&amp;';
      '"':
        if Attribute then
          R := '&#34;';
      #10:
        if Attribute then
          R := '&#xA;';
      #9:
        if Attribute then
          R := '&#x9;';
      #13:
        R := '&#xD;';
      #$C2:
        begin
          N := LandrixXmlDecodeUtf8(PAnsiChar(S) + I - 1, Length(S) - I + 1, Code);
          if N = 0 then
            N := 1
          else if Code = 160 then
            R := '&nbsp;'
          else if (Code >= 127) and (Code < 160) then
          begin
            if FHtml4 then
              raise ELandrixXmlXPathError.CreateXPath('SERE0014', 'the character x' +
                LowerCase(IntToHex(Code, 1)) + ' is not allowed in HTML 4');
            R := '&#x' + Lower8(LandrixXmlStringToUtf8(IntToHex(Code, 1))) + ';';
          end;
        end;
      #127:
        { Saxon writes nothing for DEL }
        Drop := True;
    end;
    if (R <> '') or Drop then
    begin
      Put(Copy(S, Start, I - Start));
      Put(R);
      Start := I + N;
    end;
    Inc(I, N);
  end;
  Put(Copy(S, Start, Length(S) - Start + 1));
  FEscape := Saved;
end;

procedure THtmlSerializer.Escape(const S: TLandrixXmlUtf8; Attribute: Boolean);
begin
  HtmlText(S, Attribute);
end;

{ text of node I in the HTML and XHTML output }
procedure THtmlSerializer.TextNode(I: Integer; const V: TLandrixXmlUtf8);
begin
  { xhtml: a CDATA section (not indented; not for a raw part) }
  if InCData(I) and not FRaw then
  begin
    CloseTag;
    PutCData(Norm(V));
  end
  { a text with a mapped character, or a raw part, is not indented
    (Saxon) }
  else if not FIndent or FInFormatted or (FSuppressedAt >= 0) or FRaw or FHasMap and HasMapped(V) then
  begin
    CloseTag;
    HtmlText(V, False);
  end
  else
    IndentedText(V);
  if FIndent then
  begin
    FAfterInline := False;
    FAfterEndElement := False;
  end;
end;

{ text outside formatted elements: a line break, or a space after more than
  80 characters of the text, becomes a line break with the indentation of
  the level (the spaces after it dropped), as Saxon's HTML indenter does }
procedure THtmlSerializer.IndentedText(const AText: TLandrixXmlUtf8);
var
  I, Start, Count, StartCount: Integer;
  S: TLandrixXmlUtf8;
  SavedInMap: Boolean;
begin
  { the characters counted after normalization (Saxon; text with mapped
    characters does not come here). The parts go out as mapped text: the
    character map comes before normalization (Serialization 3.1 section
    11, as in Saxon), so a character that only the normalization makes
    is not mapped, and S is not normalized again }
  S := Norm(AText);
  SavedInMap := FInMap;
  FInMap := True;
  try
    Start := 1;
    Count := 0;
    StartCount := 0;
    I := 1;
    while I <= Length(S) do
    begin
      if (S[I] = #10) or (S[I] = ' ') and (Count - StartCount > 80) then
      begin
        FSameLine := False;
        CloseTag;
        HtmlText(Copy(S, Start, I - Start), False);
        HtmlIndent;
        Inc(I);
        Inc(Count);
        while (I <= Length(S)) and (S[I] = ' ') do
        begin
          Inc(I);
          Inc(Count);
        end;
        Start := I;
        StartCount := Count;
        Continue;
      end;
      { characters, not bytes }
      if Ord(S[I]) and $C0 <> $80 then
        Inc(Count);
      Inc(I);
    end;
    if Start <= Length(S) then
    begin
      CloseTag;
      HtmlText(Copy(S, Start, Length(S) - Start + 1), False);
    end;
  finally
    FInMap := SavedInMap;
  end;
end;

{ whether List (words between spaces, a space first and last) holds W }
function HasWord(const List, W: TLandrixXmlUtf8): Boolean;
var
  I, J: Integer;
begin
  Result := True;
  for I := 1 to Length(List) - Length(W) - 1 do
    if List[I] = ' ' then
    begin
      J := 1;
      while (J <= Length(W)) and (List[I + J] = W[J]) do
        Inc(J);
      if (J > Length(W)) and (List[I + J] = ' ') then
        Exit;
    end;
  Result := False;
end;

{ one more open element for the namespaces of the output (see
  NormalizedDeclarations): the default namespace of its parent }
procedure THtmlSerializer.PushDefault;
begin
  if FNsDepth >= Length(FDefaults) then
  begin
    SetLength(FDefaults, 2 * FNsDepth + 8);
    SetLength(FXhtmlPrefixes, 2 * FNsDepth + 8);
  end;
  if FNsDepth > 0 then
    FDefaults[FNsDepth] := FDefaults[FNsDepth - 1]
  else
    FDefaults[FNsDepth] := '';
  FXhtmlPrefixes[FNsDepth] := ' ';
  Inc(FNsDepth);
end;

procedure THtmlSerializer.StartTag(const Name, Local: TLandrixXmlUtf8; IsHtml: Boolean; I: Integer);
var
  Prefixes, Uris: TLandrixXmlUtf8Array;
  K: Integer;
  AName, ALocal, V: TLandrixXmlUtf8;
begin
  CloseTag;
  Put('<' + Name);
  PushDefault;
  if I >= 0 then
  begin
    { HTML 4: the declarations of the tree, as xml }
    if FHtml4 then
      FTree.GetDeclarations(I, Prefixes, Uris)
    else
      NormalizedDeclarations(I, Prefixes, Uris);
    SortDeclarations(Prefixes, Uris);
    for K := 0 to Integer(Length(Prefixes)) - 1 do
    begin
      if Prefixes[K] = '' then
        Put(' xmlns="')
      else
        Put(' xmlns:' + Prefixes[K] + '="');
      PutUnmapped(Uris[K]);
      Put('"');
    end;
    for K := I + 1 to I + FTree.AttributeCount[I] do
    begin
      AName := FTree.NameUtf8(K);
      ALocal := Lower8(FTree.LocalNameUtf8(K));
      V := FTree.ValueUtf8(K);
      { minimized unless a character of it is mapped (Saxon) }
      if IsHtml and (FTree.NamespaceUriUtf8(K) = '') and (Lower8(V) = ALocal) and
        (InList(HtmlBoolean, Local + '+' + ALocal) or InList(HtmlBoolean, '*+' + ALocal)) and
        not (FHasMap and HasMapped(V)) then
      begin
        Put(' ' + AName);
        Continue;
      end;
      { by the names of an element without a prefix, in any namespace
        (Saxon) }
      if FEscapeUris and (FTree.NamespaceUriUtf8(K) = '') and InList(HtmlUri, Local + '+' + ALocal) and
        not Pos8Byte(':', FTree.NameUtf8(I)) then
      begin
        { an escaped URI gets no character map (Saxon) }
        V := EscapeHtmlUri(V);
        Put(' ' + AName + '="');
        PutUnmapped(V);
        Put('"');
        Continue;
      end;
      Put(' ');
      PutAttr(AName, V);
    end;
  end;
  FOpenTag := True;
  if IsHtml and ((Local = 'script') or (Local = 'style')) then
    FInScript := 0;
  Inc(FInScript);
end;

procedure THtmlSerializer.EndTag(const Name, Local: TLandrixXmlUtf8; IsHtml: Boolean);
begin
  Dec(FNsDepth);
  Dec(FInScript);
  if FInScript = 0 then
    FInScript := -1000000;
  if IsHtml and (FHtml4 and InList(Html4Empty, Local) or not FHtml4 and InList(HtmlEmpty, Local)) then
  begin
    CloseTag;
    Exit;
  end;
  if FOpenTag then
  begin
    FOpenTag := False;
    if IsHtml then
      Put('></' + Name + '>')
    else
      Put('/>');
  end
  else
    Put('</' + Name + '>');
end;

{ method xhtml: the start tag as the XML serializer writes it (the
  element's own namespace declarations, ordered by prefix); a URI
  attribute escaped as in HTML }
procedure THtmlSerializer.XhtmlStartTag(const Name, Local: TLandrixXmlUtf8; I: Integer);
var
  Prefixes, Uris: TLandrixXmlUtf8Array;
  K: Integer;
  V: TLandrixXmlUtf8;
begin
  CloseTag;
  Put('<' + Name);
  if FXhtml5 then
    PushDefault;
  if I >= 0 then
  begin
    if FXhtml5 then
      NormalizedDeclarations(I, Prefixes, Uris)
    else
      FTree.GetDeclarations(I, Prefixes, Uris);
    SortDeclarations(Prefixes, Uris);
    for K := 0 to Integer(Length(Prefixes)) - 1 do
    begin
      if Prefixes[K] = '' then
        Put(' xmlns="')
      else
        Put(' xmlns:' + Prefixes[K] + '="');
      PutUnmapped(Uris[K]);
      Put('"');
    end;
    for K := I + 1 to I + FTree.AttributeCount[I] do
    begin
      V := FTree.ValueUtf8(K);
      { by the names in lower case, in any namespace; an element with a
        prefix in the tree is not escaped, also when XHTML5 drops the
        prefix (Saxon) }
      if FEscapeUris and (FTree.NamespaceUriUtf8(K) = '') and
        InList(HtmlUri, Lower8(Local) + '+' + Lower8(FTree.LocalNameUtf8(K))) and
        not Pos8Byte(':', FTree.NameUtf8(I)) then
      begin
        { an escaped URI gets no character map (Saxon) }
        V := EscapeHtmlUri(V);
        Put(' ' + FTree.NameUtf8(K) + '="');
        PutUnmapped(V);
        Put('"');
        Continue;
      end;
      Put(' ');
      PutAttr(FTree.NameUtf8(K), V);
    end;
  end;
  FOpenTag := True;
end;

{ method xhtml: an empty XHTML element of XHTML 1.0 as <br />, any other
  empty element with an end tag }
procedure THtmlSerializer.XhtmlEndTag(const Name, Local: TLandrixXmlUtf8; XhtmlElement: Boolean);
begin
  if FXhtml5 then
    Dec(FNsDepth);
  if FOpenTag then
  begin
    FOpenTag := False;
    { XHTML5: a void element (by its name as written, in the XHTML
      namespace or in no namespace, as Saxon) as <br/> }
    if FXhtml5 and XhtmlElement and InList(Xhtml5Void, Local) then
      Put('/>')
    else if not FXhtml5 and XhtmlElement and InList(XhtmlEmpty, Local) then
      Put(' />')
    else
      Put('></' + Name + '>');
  end
  else
    Put('</' + Name + '>');
end;

{ whether Uri is one of the namespaces of prefix normalization (XHTML,
  SVG, MathML) }
function IsNormalizedNamespace(const Uri: TLandrixXmlUtf8): Boolean;
begin
  Result := (Uri = XhtmlNamespace) or (Uri = SvgNamespace) or (Uri = MathMLNamespace);
end;

{ XHTML5 (Serialization 3.1 section 6, prefix normalization) and HTML5
  (the same, as Saxon): the namespace declarations of the start tag of the
  element I, which PushDefault put on the stack of the output's
  namespaces. An
  element in the XHTML, SVG or MathML namespace is written without
  prefix (HtmlNode) in its namespace as the default one; another keeps
  the default namespace it has in the tree unless that is one of these
  three. The declarations of prefixes for these namespaces are dropped;
  an attribute in one of them keeps its prefix, declared unless the
  parent has an attribute with that prefix too (as Saxon); the default
  namespace is declared where the output's differs. }
procedure THtmlSerializer.NormalizedDeclarations(I: Integer; out Prefixes, Uris: TLandrixXmlUtf8Array);
var
  K, J: Integer;
  AName, V, Default, Target, Parent, Mine: TLandrixXmlUtf8;
begin
  FTree.GetDeclarations(I, Prefixes, Uris);
  K := 0;
  for J := 0 to Integer(Length(Prefixes)) - 1 do
    if (Prefixes[J] <> '') and not IsNormalizedNamespace(Uris[J]) then
    begin
      Prefixes[K] := Prefixes[J];
      Uris[K] := Uris[J];
      Inc(K);
    end;
  SetLength(Prefixes, K);
  SetLength(Uris, K);
  if FNsDepth > 1 then
  begin
    Parent := FXhtmlPrefixes[FNsDepth - 2];
    Default := FDefaults[FNsDepth - 2];
  end
  else
  begin
    Parent := '';
    Default := '';
  end;
  Mine := ' ';
  for J := I + 1 to I + FTree.AttributeCount[I] do
    if IsNormalizedNamespace(FTree.NamespaceUriUtf8(J)) then
    begin
      AName := FTree.PrefixUtf8(J);
      V := '';
      for K := 0 to Integer(Length(Prefixes)) - 1 do
        if Prefixes[K] = AName then
          V := AName;
      if (AName <> '') and not HasWord(Mine, AName) then
        Mine := Mine + AName + ' ';
      if (AName <> '') and (V = '') and not HasWord(Parent, AName) then
      begin
        K := Integer(Length(Prefixes));
        SetLength(Prefixes, K + 1);
        SetLength(Uris, K + 1);
        Prefixes[K] := AName;
        Uris[K] := FTree.NamespaceUriUtf8(J);
      end;
    end;
  if IsNormalizedNamespace(FTree.NamespaceUriUtf8(I)) then
    Target := FTree.NamespaceUriUtf8(I)
  else if FRules40 then
  begin
    { Serialization 4.0 section 6: another element keeps its default
      namespace; one with a prefix and no default namespace does not
      undeclare that of its parent }
    if not FTree.LookupNamespace(I, '', Target) then
      Target := '';
    if (Target = '') and (FTree.NamespaceUriUtf8(I) <> '') then
      Target := Default;
  end
  else if not FTree.LookupNamespace(I, '', Target) or IsNormalizedNamespace(Target) then
    Target := '';
  if Target <> Default then
  begin
    K := Integer(Length(Prefixes));
    SetLength(Prefixes, K + 1);
    SetLength(Uris, K + 1);
    Prefixes[K] := '';
    Uris[K] := Target;
  end;
  FDefaults[FNsDepth - 1] := Target;
  FXhtmlPrefixes[FNsDepth - 1] := Mine;
end;

{ include-content-type: <meta http-equiv="Content-Type" ...> as the first
  child of head }
procedure THtmlSerializer.ContentTypeMeta(const Prefix: TLandrixXmlUtf8; IsHtml: Boolean);
var
  Name: TLandrixXmlUtf8;
begin
  Name := 'meta';
  if Prefix <> '' then
    Name := Prefix + ':meta';
  if FIndent and not FInFormatted and (FSuppressedAt < 0) and not FAfterInline and (FHtmlLevel <> 0) then
    HtmlIndent;
  if FXhtml then
    XhtmlStartTag(Name, 'meta', -1)
  else
    StartTag(Name, 'meta', IsHtml, -1);
  Put(' ');
  if FRules40 and (FXhtml5 or not FXhtml and not FHtml4) then
    PutAttr('charset', FEncoding)
  else
  begin
    PutAttr('http-equiv', 'Content-Type');
    Put(' ');
    PutAttr('content', FMediaType + '; charset=' + FEncoding);
  end;
  if FXhtml then
    XhtmlEndTag(Name, 'meta', True)
  else
    EndTag(Name, 'meta', IsHtml);
  FSameLine := False;
  FAfterEndElement := True;
  FAfterInline := False;
end;

{ a processing instruction as HTML5 has it (Serialization 4.0): the
  comment <!--?target data?-->, two hyphens separated by a space }
procedure THtmlSerializer.CommentedPI(I: Integer);
var
  S, T: TLandrixXmlUtf8;
  J, W: Integer;
begin
  S := FTree.LocalNameUtf8(I);
  if FTree.ValueUtf8(I) <> '' then
    S := S + ' ' + FTree.ValueUtf8(I);
  T := '';
  SetLength(T, 2 * Length(S));
  W := 0;
  for J := 1 to Length(S) do
  begin
    if (J > 1) and (S[J] = '-') and (S[J - 1] = '-') then
    begin
      Inc(W);
      T[W] := ' ';
    end;
    Inc(W);
    T[W] := S[J];
  end;
  SetLength(T, W);
  Put('<!--?' + T + '?-->');
end;

procedure THtmlSerializer.HtmlNode(I: Integer);
var
  C, K, Flags: Integer;
  Name, Local, Exact, V: TLandrixXmlUtf8;
  IsHtml, IsInline, Formatted, Skip, Meta: Boolean;
begin
  CheckStack(@C);
  case FTree.Kind[I] of
    xnkDocument:
      begin
        C := FTree.FirstChild(I);
        while C >= 0 do
        begin
          HtmlNode(C);
          C := FTree.NextSibling[C];
        end;
      end;
    xnkElement:
      begin
        Name := FTree.NameUtf8(I);
        { HTML5 and XHTML5: prefix normalization }
        if (FXhtml5 or not FXhtml and not FHtml4) and IsNormalizedNamespace(FTree.NamespaceUriUtf8(I)) then
          Name := FTree.LocalNameUtf8(I);
        Local := Lower8(FTree.LocalNameUtf8(I));
        IsHtml := (FTree.NamespaceUriUtf8(I) = '') or
          not FHtml4 and (FTree.NamespaceUriUtf8(I) = XhtmlNamespace);
        { xhtml: the content type only in an XHTML head (XHTML5: also in
          a head in no namespace) }
        Meta := FContentType and (not FXhtml or (FTree.NamespaceUriUtf8(I) = XhtmlNamespace) or
          FXhtml5 and (FTree.NamespaceUriUtf8(I) = ''));
        { xhtml: names as they are (Saxon: HEAD is no head, BR no br); the
          indentation still by the lower case names }
        Exact := Local;
        if FXhtml then
          Exact := FTree.LocalNameUtf8(I);
        { the meta elements of head the content type replaces (xhtml: of a
          head in the XHTML namespace) }
        if Meta and (Exact = 'meta') and (FTree.Parent[I] >= 0) and
          (not FXhtml and (Lower8(FTree.LocalNameUtf8(FTree.Parent[I])) = 'head') and
          (FTree.Parent[FTree.Parent[I]] >= 0) and
          ((FTree.Parent[FTree.Parent[FTree.Parent[I]]] < 0) or
          (FTree.Kind[FTree.Parent[FTree.Parent[FTree.Parent[I]]]] = xnkDocument)) or
          { xhtml: a head in the XHTML namespace at any depth (Saxon);
            XHTML5: also in no namespace }
          FXhtml and (FTree.LocalNameUtf8(FTree.Parent[I]) = 'head') and
          ((FTree.NamespaceUriUtf8(FTree.Parent[I]) = XhtmlNamespace) or
          FXhtml5 and (FTree.NamespaceUriUtf8(FTree.Parent[I]) = ''))) then
        begin
          Skip := False;
          for K := I + 1 to I + FTree.AttributeCount[I] do
          begin
            V := FTree.LocalNameUtf8(K);
            if not FXhtml then
              V := Lower8(V);
            if (FTree.NamespaceUriUtf8(K) = '') and ((V = 'charset') or (V = 'http-equiv') and
              (Lower8(Trim8Ws(FTree.ValueUtf8(K))) = 'content-type')) then
              Skip := True;
          end;
          if Skip then
            Exit;
        end;
        TopElement(I);
        if not FStarted then
        begin
          FStarted := True;
          if FXhtml then
          begin
            { as xml: only with a system identifier }
            if FDocSystem <> '' then
            begin
              if FDocNewline then
                Put(#10);
              PutDocType(Name);
            end
            { XHTML5 (Serialization 3.1 section 6.1.7): <!DOCTYPE html>
              before a first element html (without regard to case) in no
              namespace or the XHTML namespace, the name as written; as
              Saxon also after text that is not white space (the
              specification: only after white space) }
            else if FXhtml5 and IsHtml and (Local = 'html') and (FTree.Parent[I] >= 0) and
              (FTree.Kind[FTree.Parent[I]] = xnkDocument) then
              Put('<!DOCTYPE ' + FTree.LocalNameUtf8(I) + '>');
          end
          else if (FDocSystem <> '') or (FDocPublic <> '') then
            PutDocType('html')
          else if (Local = 'html') and not FHtml4 then
          begin
            Put('<!DOCTYPE HTML>');
            if FIndent then
              Put(#10);
          end;
        end;
        Flags := 0;
        if InList(HtmlInline, Local) then
          Flags := 1;
        if InList(HtmlFormatted, Local) then
          Flags := Flags or 2;
        if FRules40 and IsHtml and (Flags = 0) and not InList(HtmlOther, Local) then
          Flags := 1;
        { an element of suppress-indentation: no white space added in it
          (FSuppressedAt, the level of the outermost one, as in a formatted
          element) }
        if FIndent and (FSuppressedAt < 0) and Suppressed(I) then
          FSuppressedAt := FHtmlLevel;
        IsInline := Flags and 1 <> 0;
        if FIndent and not IsInline and not FInFormatted and ((FSuppressedAt < 0) or (FSuppressedAt = FHtmlLevel)) and
          not FAfterInline and (FHtmlLevel <> 0) then
          HtmlIndent;
        if FXhtml then
          XhtmlStartTag(Name, Exact, I)
        else
          StartTag(Name, Local, IsHtml, I);
        if FIndent then
        begin
          FInFormatted := FInFormatted or (Flags and 2 <> 0);
          if FHtmlLevel >= Length(FFlags) then
            SetLength(FFlags, 2 * FHtmlLevel + 8);
          FFlags[FHtmlLevel] := Flags;
          Inc(FHtmlLevel);
          FSameLine := True;
          FAfterInline := False;
          FAfterEndElement := False;
        end;
        if Meta and (Exact = 'head') and (FTree.Parent[I] >= 0) and (FXhtml or
          (FTree.Parent[FTree.Parent[I]] < 0) or (FTree.Kind[FTree.Parent[FTree.Parent[I]]] = xnkDocument)) then
        begin
          if FXhtml5 then
            ContentTypeMeta('', True)
          else if FXhtml then
            ContentTypeMeta(FTree.PrefixUtf8(I), True)
          else if not FHtml4 and (FTree.NamespaceUriUtf8(I) = XhtmlNamespace) then
            ContentTypeMeta('', True)
          else
            ContentTypeMeta(FTree.PrefixUtf8(I), IsHtml);
        end;
        C := FTree.FirstChild(I);
        while C >= 0 do
        begin
          HtmlNode(C);
          C := FTree.NextSibling[C];
        end;
        if FIndent then
        begin
          Dec(FHtmlLevel);
          Flags := FFlags[FHtmlLevel];
          IsInline := Flags and 1 <> 0;
          Formatted := Flags and 2 <> 0;
          if FAfterEndElement and not IsInline and not FAfterInline and not FSameLine and not FInFormatted and
            (FSuppressedAt < 0) then
          begin
            HtmlIndent;
            FAfterInline := False;
          end
          else
            FAfterInline := IsInline;
        end
        else
          Formatted := False;
        if FXhtml then
          XhtmlEndTag(Name, Exact, (FTree.NamespaceUriUtf8(I) = XhtmlNamespace) or
            FXhtml5 and (FTree.NamespaceUriUtf8(I) = ''))
        else
          EndTag(Name, Local, IsHtml);
        if FIndent then
        begin
          FInFormatted := FInFormatted and not Formatted;
          if FHtmlLevel = FSuppressedAt then
            FSuppressedAt := -1;
          FSameLine := False;
          FAfterEndElement := True;
        end;
      end;
    xnkText:
      begin
        V := FTree.ValueUtf8(I);
        { XHTML5: white space before the first element is dropped (as
          Saxon) }
        if FXhtml5 and not FStarted and IsWhiteSpace(V) then
          Exit;
        TopText(I, V);
        WriteTextNode(I, V);
      end;
    xnkComment, xnkProcessingInstruction:
      begin
        { Saxon difference: suppress-indentation-comment, Saxon still
          indents a comment or processing instruction after an element
          inside a suppressed element }
        if FIndent and FAfterEndElement and (FHtmlLevel > 0) and (FFlags[FHtmlLevel - 1] and 1 = 0) and
          (FSuppressedAt < 0) then
          HtmlIndent;
        CloseTag;
        if FTree.Kind[I] = xnkComment then
          Put('<!--' + FTree.ValueUtf8(I) + '-->')
        else if FRules40 and not FXhtml and not FHtml4 then
          CommentedPI(I)
        else
        begin
          V := FTree.ValueUtf8(I);
          if FXhtml then
          begin
            if V = '' then
              Put('<?' + FTree.LocalNameUtf8(I) + '?>')
            else
              Put('<?' + FTree.LocalNameUtf8(I) + ' ' + V + '?>');
          end
          else
          begin
            if Pos('>', LandrixXmlUtf8ToString(V)) > 0 then
              raise ELandrixXmlXPathError.CreateXPath('SERE0015',
                'a processing instruction in HTML must not contain ">"');
            Put('<?' + FTree.LocalNameUtf8(I) + ' ' + V + '>');
          end;
        end;
        if FIndent then
          FAfterEndElement := False;
      end;
  else
    { attributes belong to their element }
  end;
end;

{ ASCII letters compared without case, on the bytes (no code page) }
function SameText8(const A, B: TLandrixXmlUtf8): Boolean;
begin
  Result := Lower8(A) = Lower8(B);
end;

{ The text of all text nodes (method text), a character the encoding does
  not have SERE0008. }
procedure WriteText(Tree: TLandrixXmlXPathTree; Prep: TXPathOutputPrepared; Stream: TStream;
  Output: TLandrixXmlOutputEncoding; Normalize: Boolean; Form: TLandrixXmlNormalizationForm; Limit: Int64);
var
  I: Integer;
  S: TSerializer;
begin
  S := TSerializer.Create(Tree, Stream, False);
  try
    S.FLimit := Limit;
    S.FOutput := Output;
    S.FPlain := True;
    S.FNormalize := Normalize;
    S.FNormForm := Form;
    S.SetMap(Prep);
    for I := 0 to Tree.Count - 1 do
      if Tree.Kind[I] = xnkText then
      begin
        if S.FHasMap then
          S.PutMapped(Tree.ValueUtf8(I), False)
        else
          S.Put(S.Norm(Tree.ValueUtf8(I)));
      end;
    S.Flush;
  finally
    S.Free;
  end;
end;

{ the byte order mark of UTF-8 }
procedure WriteUtf8Bom(Stream: TStream);
var
  B: array[0..2] of Byte;
begin
  B[0] := $EF;
  B[1] := $BB;
  B[2] := $BF;
  Stream.WriteBuffer(PAnsiChar(@B[0])^, 3);
end;

{ normalization-form: NFC, NFD, NFKC, NFKD or none (Saxon: SESU0011
  for another one, fully-normalized too) }
procedure ReadNormalization(Props: TXPathOutputProperties; out Normalize: Boolean;
  out Form: TLandrixXmlNormalizationForm);
var
  NF: TLandrixXmlUtf8;
begin
  NF := Trim8Ws(Props.Value('normalization-form', 'none'));
  Normalize := NF <> 'none';
  Form := xnfNfc;
  if NF = 'NFD' then
    Form := xnfNfd
  else if NF = 'NFKC' then
    Form := xnfNfkc
  else if NF = 'NFKD' then
    Form := xnfNfkd
  else if Normalize and (NF <> 'NFC') then
    raise ELandrixXmlXPathError.CreateXPath('SESU0011', 'unknown normalization form ' + LandrixXmlUtf8ToString(NF));
end;

{ the parameters of the xml and xhtml methods that conflict: SEPM0010
  before SEPM0009 (Saxon) }
procedure CheckXmlParameters(Props: TXPathOutputProperties);
begin
  if (Props.Value('undeclare-prefixes', 'no') = 'yes') and (Props.Value('version', '1.0') = '1.0') then
    raise ELandrixXmlXPathError.CreateXPath('SEPM0010', 'undeclare-prefixes needs XML 1.1');
  { SEPM0009: no XML declaration, but standalone, or a version other than
    1.0 with doctype-system }
  if (Props.Value('omit-xml-declaration', 'no') = 'yes') and
    (Props.Has('standalone') and (Props.Value('standalone', '') <> 'omit') or
    (Props.Value('version', '1.0') <> '1.0') and Props.Has('doctype-system')) then
    raise ELandrixXmlXPathError.CreateXPath('SEPM0009', 'omit-xml-declaration conflicts with standalone or ' +
      'the version');
end;

{ --- TXPathOutputPrepared ---------------------------------------------------- }

constructor TXPathOutputPrepared.Create(Props: TXPathOutputProperties);
var
  J, L, Width, Lo, Mid, Hi, A, B, NoNs, Xhtml: Integer;
  Order, Spare, Swap: array of Integer;
  Names, Dummy: TLandrixXmlUtf8Array;
  Uri, Local: TLandrixXmlUtf8;
begin
  inherited Create;
  { the character map: a bottom-up merge sort of the indexes (O(n log n);
    the code points differ) }
  for J := 0 to 127 do
    MapAscii[J] := -1;
  L := Integer(Length(Props.MapChars));
  HasMap := L > 0;
  MapMin := $FFFFFFFF;
  MapMax := 0;
  Order := nil;
  Spare := nil;
  Swap := nil;
  SetLength(Order, L);
  SetLength(Spare, L);
  for J := 0 to L - 1 do
    Order[J] := J;
  Width := 1;
  while Width < L do
  begin
    Lo := 0;
    while Lo < L do
    begin
      { clamped before the sum could pass MaxInt }
      if Width >= L - Lo then
        Mid := L
      else
        Mid := Lo + Width;
      if Width >= L - Mid then
        Hi := L
      else
        Hi := Mid + Width;
      A := Lo;
      B := Mid;
      for J := Lo to Hi - 1 do
        if (A < Mid) and ((B >= Hi) or (Props.MapChars[Order[A]] <= Props.MapChars[Order[B]])) then
        begin
          Spare[J] := Order[A];
          Inc(A);
        end
        else
        begin
          Spare[J] := Order[B];
          Inc(B);
        end;
      Lo := Hi;
    end;
    Swap := Order;
    Order := Spare;
    Spare := Swap;
    if Width > L div 2 then
      Width := L
    else
      Width := Width * 2;
  end;
  SetLength(MapChars, L);
  SetLength(MapStrings, L);
  SetLength(FMapFlags, L);
  SetLength(FMapJava, L);
  for J := 0 to L - 1 do
  begin
    MapChars[J] := Props.MapChars[Order[J]];
    MapStrings[J] := Props.MapStrings[Order[J]];
    { computed when first asked for (MapFlags, MapJavaLength) }
    FMapFlags[J] := -1;
    FMapJava[J] := -1;
    if MapChars[J] < 128 then
      MapAscii[MapChars[J]] := J;
    if MapChars[J] < MapMin then
      MapMin := MapChars[J];
    if MapChars[J] > MapMax then
      MapMax := MapChars[J];
  end;
  { suppress-indentation }
  Names := SplitClarkNames(Props.Value('suppress-indentation', ''));
  HasSuppress := Length(Names) > 0;
  SupExact := Names;
  SetLength(SupNoNs, Length(Names));
  SetLength(SupXhtml, Length(Names));
  NoNs := 0;
  Xhtml := 0;
  for J := 0 to Integer(Length(Names)) - 1 do
  begin
    Uri := '';
    Local := Names[J];
    if (Local <> '') and (Local[1] = '{') then
    begin
      B := 2;
      while (B <= Length(Local)) and (Local[B] <> '}') do
        Inc(B);
      Uri := Copy(Local, 2, B - 2);
      Local := Copy(Local, B + 1, MaxInt);
    end;
    if Uri = '' then
    begin
      SupNoNs[NoNs] := Lower8(Local);
      Inc(NoNs);
    end
    else if Uri = XhtmlNamespace then
    begin
      SupXhtml[Xhtml] := Lower8(Local);
      Inc(Xhtml);
    end;
  end;
  SetLength(SupNoNs, NoNs);
  SetLength(SupXhtml, Xhtml);
  { sorted for FindName (SortDeclarations sorts a second array along) }
  Dummy := nil;
  SetLength(Dummy, Length(SupExact));
  SortDeclarations(SupExact, Dummy);
  SetLength(Dummy, Length(SupNoNs));
  SortDeclarations(SupNoNs, Dummy);
  SetLength(Dummy, Length(SupXhtml));
  SortDeclarations(SupXhtml, Dummy);
  { cdata-section-elements }
  CData := SplitClarkNames(Props.Value('cdata-section-elements', ''));
  SetLength(Dummy, Length(CData));
  SortDeclarations(CData, Dummy);
end;

function TXPathOutputPrepared.MapFlags(K: Integer): Integer;
begin
  if FMapFlags[K] < 0 then
  begin
    Result := 0;
    if Pos8Byte('"', MapStrings[K]) then
      Result := 1;
    if Pos8Byte(#39, MapStrings[K]) then
      Result := Result or 2;
    if IsWhiteSpace(MapStrings[K]) then
      Result := Result or 4;
    FMapFlags[K] := Result;
  end;
  Result := FMapFlags[K];
end;

function TXPathOutputPrepared.MapJavaLength(K: Integer): Integer;
begin
  if FMapJava[K] < 0 then
    FMapJava[K] := JavaLength(MapStrings[K]);
  Result := FMapJava[K];
end;

function TXPathOutputPrepared.MapIndex(C: Cardinal): Integer;
var
  Lo, Hi, Mid: Integer;
begin
  if C < 128 then
  begin
    Result := MapAscii[C];
    Exit;
  end;
  Lo := 0;
  Hi := Integer(Length(MapChars)) - 1;
  while Lo <= Hi do
  begin
    Mid := Lo + (Hi - Lo) div 2;
    if MapChars[Mid] = C then
    begin
      Result := Mid;
      Exit;
    end;
    if MapChars[Mid] < C then
      Lo := Mid + 1
    else
      Hi := Mid - 1;
  end;
  Result := -1;
end;

{ whether S is an xs:decimal (optional sign, digits with an optional
  fraction) whose value is 5 }
function DecimalIsFive(const S: TLandrixXmlUtf8): Boolean;
var
  I, Digits: Integer;
  Five: Boolean;
begin
  Result := False;
  I := 1;
  if (I <= Length(S)) and (S[I] = '+') then
    Inc(I);
  { the significant digits of the integer part: exactly one, a 5 }
  Digits := 0;
  Five := False;
  while (I <= Length(S)) and (S[I] in ['0'..'9']) do
  begin
    if (Digits > 0) or (S[I] <> '0') then
    begin
      Inc(Digits);
      Five := S[I] = '5';
    end;
    Inc(I);
  end;
  if (Digits <> 1) or not Five then
    Exit;
  if (I <= Length(S)) and (S[I] = '.') then
  begin
    Inc(I);
    while (I <= Length(S)) and (S[I] = '0') do
      Inc(I);
  end;
  Result := I > Length(S);
end;

{ the form of UTF-16 the encoding Name names (case ignored, white space
  around it allowed): 1 UTF-16 (big endian, with a byte order mark unless
  byte-order-mark is no, as Saxon), 2 UTF-16BE, 3 UTF-16LE (a byte order
  mark only with byte-order-mark yes); 0 another encoding }
function Utf16Kind(const Name: TLandrixXmlUtf8): Integer;
var
  S: TLandrixXmlUtf8;
begin
  S := Lower8(Trim8Ws(Name));
  if (S = 'utf-16') or (S = 'utf16') then
    Result := 1
  else if (S = 'utf-16be') or (S = 'utf16be') then
    Result := 2
  else if (S = 'utf-16le') or (S = 'utf16le') then
    Result := 3
  else
    Result := 0;
end;

{ the method of the output of Tree with Props: the parameter method, by
  default html for an html root element without namespace (xhtml for one in
  the XHTML namespace, as Saxon, but see XhtmlAsXml) and only white space
  text before it, else xml }
function MethodOf(Tree: TLandrixXmlXPathTree; Props: TXPathOutputProperties): TLandrixXmlUtf8;
var
  E, C: Integer;
begin
  Result := Props.Value('method', '');
  if Result <> '' then
    Exit;
  Result := 'xml';
  E := Tree.DocumentElement;
  if (E < 0) or not ((Tree.NamespaceUriUtf8(E) = '') and SameText8(Tree.LocalNameUtf8(E), 'html') or
    (Tree.NamespaceUriUtf8(E) = XhtmlNamespace) and (Tree.LocalNameUtf8(E) = 'html')) then
    Exit;
  if Tree.NamespaceUriUtf8(E) = '' then
    Result := 'html'
  else if not Props.XhtmlAsXml then
    Result := 'xhtml';
  C := Tree.FirstChild(0);
  while (C >= 0) and (C <> E) do
  begin
    if (Tree.Kind[C] = xnkText) and not IsWhiteSpace(Tree.ValueUtf8(C)) then
      Result := 'xml';
    C := Tree.NextSibling[C];
  end;
end;

{ XPathSerialize with a stack budget (0: the serializer's default) }
procedure SerializeTreeWith(Tree: TLandrixXmlXPathTree; Props: TXPathOutputProperties; Stream: TStream;
  ForceUtf8: Boolean; StackBudget: Integer; Prep: TXPathOutputPrepared; Limit: Int64; Utf16: Boolean);
var
  Method, Encoding, DeclEncoding, HtmlVersion: TLandrixXmlUtf8;
  S: TSerializer;
  H: THtmlSerializer;
  Output: TLandrixXmlOutputEncoding;
  Normalize, Bom, Html4: Boolean;
  Form: TLandrixXmlNormalizationForm;
  Empty: TXPathOutputProperties;
  NoMap: TXPathOutputPrepared;
begin
  ReadNormalization(Props, Normalize, Form);
  Method := MethodOf(Tree, Props);
  Encoding := Trim8Ws(Props.Value('encoding', 'UTF-8'));
  if ForceUtf8 then
    Encoding := 'UTF-8';
  Output := LandrixXmlOutputEncodingByName(Encoding);
  { UTF-16: written as UTF-8 here, the caller (SerializeTree) converts it }
  if Utf16 then
    Output := xoeUtf8;
  { the XML declaration names utf8 UTF-8 (Saxon) }
  DeclEncoding := Encoding;
  if Lower8(Encoding) = 'utf8' then
    DeclEncoding := 'UTF-8';
  if (Method = 'xml') or (Method = 'xhtml') then
    CheckXmlParameters(Props);
  if Output = xoeNone then
    raise ELandrixXmlError.CreateCode(xecUnsupported, 'serialization: the encoding ' +
      LandrixXmlUtf8ToString(Encoding) + ' is not supported (UTF-8, UTF-16, US-ASCII, ISO-8859-1, ' +
        'ISO-8859-15 and windows-1252 only)');
  { byte-order-mark: as Saxon only for UTF-8 (the encoding asked for, also
    when the result is returned as UTF-8 anyway), with the html method
    only if encoding="UTF-8" is given (in any case; not without encoding,
    not with utf8); written once the settings are checked }
  Bom := (Props.Value('byte-order-mark', 'no') = 'yes') and
    (LandrixXmlOutputEncodingByName(Props.Value('encoding', 'UTF-8')) = xoeUtf8) and (Method <> 'json') and
    (Method <> 'adaptive') and ((Method <> 'html') or (Lower8(Trim8Ws(Props.Value('encoding', ''))) = 'utf-8'));
  { the byte order mark goes to the stream directly: counted here }
  if Bom and (Limit > 0) then
    Dec(Limit, 3);
  if Method = 'text' then
  begin
    if Bom then
      WriteUtf8Bom(Stream);
    WriteText(Tree, Prep, Stream, Output, Normalize, Form, Limit);
    Exit;
  end;
  if (Method = 'json') or (Method = 'adaptive') or (Method = 'csv') then
  begin
    { the XSLT 3.0 json and adaptive methods and csv: the run serialized its raw
      result into the text of Tree (with the character map and the
      normalization; json escaped the characters the encoding does not
      have); written as it is in the encoding. The byte order mark: none
      with json, as fn:serialize; adaptive put it into the text }
    if Bom then
      WriteUtf8Bom(Stream);
    Empty := TXPathOutputProperties.Create;
    NoMap := nil;
    try
      NoMap := TXPathOutputPrepared.Create(Empty);
      WriteText(Tree, NoMap, Stream, Output, False, Form, Limit);
    finally
      NoMap.Free;
      Empty.Free;
    end;
    Exit;
  end;
  if (Method = 'html') or (Method = 'xhtml') then
  begin
    { html: html-version decides over version, as in Saxon; 5 in any
      decimal form is HTML5, 4.0 and 4.01 (written so) HTML 4, another
      version SESU0013 (as Saxon, also for 4) }
    Html4 := False;
    if Method = 'html' then
    begin
      if Props.Has('html-version') then
        HtmlVersion := Trim8Ws(Props.Value('html-version', ''))
      else
        HtmlVersion := Trim8Ws(Props.Value('version', '5'));
      Html4 := (HtmlVersion = '4.0') or (HtmlVersion = '4.01');
      if not Html4 and not DecimalIsFive(HtmlVersion) then
        raise ELandrixXmlXPathError.CreateXPath('SESU0013', 'serialization: HTML version ' +
          LandrixXmlUtf8ToString(HtmlVersion) + ' is not supported');
    end;
    if (Method = 'xhtml') and (Props.Has('version') and (Props.Value('version', '') <> '1.0') or
      (Props.Value('undeclare-prefixes', 'no') = 'yes')) then
      raise ELandrixXmlError.CreateCode(xecUnsupported, 'serialization: xhtml with a version other than 1.0 or ' +
        'undeclare-prefixes is not supported');
    if Bom then
      WriteUtf8Bom(Stream);
    H := THtmlSerializer.Create(Tree, Stream, Props.Value('indent', 'yes') = 'yes');
    try
      if StackBudget > 0 then
        H.FStackBudget := StackBudget;
      H.FLimit := Limit;
      H.FXhtml := Method = 'xhtml';
      H.FHtml4 := Html4;
      { xhtml: html-version 5 (in any decimal form) is XHTML5, another
        one (or none, but see Rules40) XHTML 1.0, as Saxon }
      if Props.Has('html-version') then
        H.FXhtml5 := H.FXhtml and DecimalIsFive(Trim8Ws(Props.Value('html-version', '')))
      else
        H.FXhtml5 := H.FXhtml and Props.Rules40;
      H.FMapRefs := not H.FXhtml;
      H.FInScript := -1000000;
      H.FEscapeUris := Props.Value('escape-uri-attributes', 'yes') = 'yes';
      H.FContentType := Props.Value('include-content-type', 'yes') = 'yes';
      H.FMediaType := Props.Value('media-type', 'text/html');
      H.FEncoding := Encoding;
      H.FRules40 := Props.Rules40;
      H.FHasUnit := Props.HasUnit;
      H.FUnit := Props.IndentUnit;
      H.FOutput := Output;
      H.SetMap(Prep);
      { cdata-section-elements: with html in elements of a namespace only,
        such as SVG (Serialization 3.1 section 7.4.13) }
      H.FUseCData := True;
      if Html4 then
        H.FHtmlCData := 2
      else if not H.FXhtml then
        H.FHtmlCData := 1;
      { xhtml without html-version 5: the rules of a requested version
        other than 5.0 (Saxon difference: suppress-indentation-xhtml,
        Saxon also lets a name in no namespace match an element in the
        XHTML namespace); XHTML5 as html }
      if H.FXhtml and not H.FXhtml5 then
        H.SetSuppress(1)
      else
        H.SetSuppress(2);
      H.SetDocType(Props, H.FXhtml);
      H.FNormalize := Normalize;
      H.FNormForm := Form;
      H.SetRaw(Props);
      if H.FXhtml and (Props.Value('omit-xml-declaration', 'no') <> 'yes') then
      begin
        H.Put('<?xml version="1.0" encoding="' + DeclEncoding + '"');
        if Props.Has('standalone') and (Props.Value('standalone', '') <> 'omit') then
          H.Put(' standalone="' + Props.Value('standalone', '') + '"');
        H.Put('?>');
      end;
      H.HtmlNode(0);
      H.Flush;
    finally
      H.Free;
    end;
    Exit;
  end;
  if Method <> 'xml' then
    raise ELandrixXmlError.CreateCode(xecUnsupported, 'serialization: the method ' +
      LandrixXmlUtf8ToString(Method) + ' is not supported yet');
  if Props.Has('version') and (Props.Value('version', '') <> '1.0') or
    (Props.Value('undeclare-prefixes', 'no') = 'yes') then
    raise ELandrixXmlError.CreateCode(xecUnsupported, 'serialization: XML 1.1 (version, undeclare-prefixes) ' +
      'is not supported');
  if Bom then
    WriteUtf8Bom(Stream);
  S := TSerializer.Create(Tree, Stream, Props.Value('indent', 'no') = 'yes');
  try
    if StackBudget > 0 then
      S.FStackBudget := StackBudget;
    S.FLimit := Limit;
    S.FOutput := Output;
    S.FHasUnit := Props.HasUnit;
    S.FUnit := Props.IndentUnit;
    S.FWrapAll := Props.WrapAttributes;
    S.FWrapNone := Props.Rules40 and not Props.WrapAttributes;
    S.SetMap(Prep);
    S.FUseCData := True;
    S.SetSuppress(0);
    S.SetDocType(Props, True);
    S.FNormalize := Normalize;
    S.FNormForm := Form;
    S.SetRaw(Props);
    if Props.Value('omit-xml-declaration', 'no') <> 'yes' then
    begin
      S.Put('<?xml version="1.0" encoding="' + DeclEncoding + '"');
      if Props.Has('standalone') and (Props.Value('standalone', '') <> 'omit') then
        S.Put(' standalone="' + Props.Value('standalone', '') + '"');
      S.Put('?>');
      S.FAfterEnd := True;
    end;
    { Saxon's indenter starts as after an end tag also when doctype-system
      is given (even empty) }
    if Props.Has('doctype-system') then
      S.FAfterEnd := True;
    S.Node(0);
    if S.FIndent and S.FAfterEnd then
      S.Put(#10);
    S.Flush;
  finally
    S.Free;
  end;
end;

{ The UTF-8 bytes of M written to Stream in UTF-16 (Kind: Utf16Kind),
  with a byte order mark if Bom; Ending: what a line feed is replaced by
  (ASCII, '' for nothing) }
procedure WriteUtf16(M: TMemoryStream; Stream: TStream; Kind: Integer; Bom: Boolean; const Ending: TLandrixXmlUtf8);
const
  { bytes of UTF-16 written at a time }
  Chunk = 65536;
var
  P: PAnsiChar;
  Rest: Int64;
  N, W, I: Integer;
  Code: Cardinal;
  Buf: TLandrixXmlUtf8;

  procedure Unit16(U: Cardinal);
  begin
    if Kind = 3 then
    begin
      Buf[W + 1] := AnsiChar(U and $FF);
      Buf[W + 2] := AnsiChar(U shr 8);
    end
    else
    begin
      Buf[W + 1] := AnsiChar(U shr 8);
      Buf[W + 2] := AnsiChar(U and $FF);
    end;
    Inc(W, 2);
  end;

begin
  P := PAnsiChar(M.Memory);
  Rest := M.Size;
  Buf := '';
  SetLength(Buf, Chunk + 8);
  W := 0;
  if Bom then
    Unit16($FEFF);
  while Rest > 0 do
  begin
    Code := Ord(P^);
    N := 1;
    if Code >= $80 then
    begin
      if Rest < 4 then
        N := LandrixXmlDecodeUtf8(P, Integer(Rest), Code)
      else
        N := LandrixXmlDecodeUtf8(P, 4, Code);
      if N = 0 then
      begin
        N := 1;
        Code := $FFFD;
      end;
    end;
    if Code >= $10000 then
    begin
      Unit16($D800 + ((Code - $10000) shr 10));
      Unit16($DC00 + ((Code - $10000) and $3FF));
    end
    else if (Code = 10) and (Ending <> '') then
      for I := 1 to Length(Ending) do
        Unit16(Ord(Ending[I]))
    else
      Unit16(Code);
    Inc(P, N);
    Dec(Rest, N);
    if W >= Chunk then
    begin
      Stream.WriteBuffer(Buf[1], W);
      W := 0;
    end;
  end;
  if W > 0 then
    Stream.WriteBuffer(Buf[1], W);
end;

type
  { passes what is written to it on to Target, each line feed replaced by
    Ending (the parameter line-ending; the bytes are of an encoding where
    a line feed is one byte) }
  TLineEndingStream = class(TStream)
  private
    FTarget: TStream;
    FEnding: TLandrixXmlUtf8;
  public
    function Read(var Buffer; Count: Longint): Longint; override;
    function Write(const Buffer; Count: Longint): Longint; override;
    function Seek(Offset: Longint; Origin: Word): Longint; override;
  end;

{$IFDEF FPC}
  {$PUSH}
  { only written to: the other methods do not use their parameters }
  {$WARN 5024 OFF}
{$ENDIF}

function TLineEndingStream.Read(var Buffer; Count: Longint): Longint;
begin
  Result := 0;
end;

function TLineEndingStream.Seek(Offset: Longint; Origin: Word): Longint;
begin
  Result := 0;
end;

{$IFDEF FPC}
  {$POP}
  { FPC 3.3.1 loses this setting of LandrixXml.inc at $POP }
  {$IFNDEF VER3_2_2}
    {$IFNDEF VER3_2_3}
      {$WARN 6060 OFF}
    {$ENDIF}
  {$ENDIF}
{$ENDIF}

function TLineEndingStream.Write(const Buffer; Count: Longint): Longint;
var
  P: PAnsiChar;
  I, Start: Longint;
begin
  P := PAnsiChar(@Buffer);
  Start := 0;
  for I := 0 to Count - 1 do
    if P[I] = #10 then
    begin
      if I > Start then
        FTarget.WriteBuffer(P[Start], I - Start);
      FTarget.WriteBuffer(FEnding[1], Longint(Length(FEnding)));
      Start := I + 1;
    end;
  if Count > Start then
    FTarget.WriteBuffer(P[Start], Count - Start);
  Result := Count;
end;

{ SerializeTreeWith with Prep made from Props if nil; Utf16: whether the
  encoding may be a form of UTF-16: 0 no, 1 written in UTF-16 (the XSLT
  output), 2 written in UTF-8 with the declaration of UTF-16 (a result
  read back as characters, a node of the adaptive method) }
procedure SerializeTree(Tree: TLandrixXmlXPathTree; Props: TXPathOutputProperties; Stream: TStream;
  ForceUtf8: Boolean; StackBudget: Integer; Prep: TXPathOutputPrepared; Limit: Int64; Utf16: Integer);
var
  Own: TXPathOutputPrepared;
  Kind: Integer;
  M: TMemoryStream;
  Bom: Boolean;
  Ending: TLandrixXmlUtf8;
  Target: TStream;
begin
  Own := nil;
  M := nil;
  try
    if Prep = nil then
    begin
      Own := TXPathOutputPrepared.Create(Props);
      Prep := Own;
    end;
    Kind := 0;
    if (Utf16 > 0) and not ForceUtf8 then
      Kind := Utf16Kind(Props.Value('encoding', 'UTF-8'));
    if Kind = 0 then
      SerializeTreeWith(Tree, Props, Stream, ForceUtf8, StackBudget, Prep, Limit, False)
    else if Utf16 = 2 then
      { read back as characters: UTF-8 with the declaration of UTF-16 }
      SerializeTreeWith(Tree, Props, Stream, False, StackBudget, Prep, Limit, True)
    else
    begin
      M := TMemoryStream.Create;
      SerializeTreeWith(Tree, Props, M, False, StackBudget, Prep, Limit, True);
      { line-ending: not in the units of UTF-16 but as they are made }
      Ending := '';
      Target := Stream;
      if Stream is TLineEndingStream then
      begin
        Ending := TLineEndingStream(Stream).FEnding;
        Target := TLineEndingStream(Stream).FTarget;
      end;
      { UTF-16: big endian with a byte order mark unless no (as Saxon);
        UTF-16BE and UTF-16LE: one only with yes, for every method; with
        the html, json and adaptive methods Saxon writes none
        (Saxon difference: html-utf16-bom) }
      if Kind = 1 then
        Bom := Props.Value('byte-order-mark', 'yes') = 'yes'
      else
        Bom := Props.Value('byte-order-mark', 'no') = 'yes';
      WriteUtf16(M, Target, Kind, Bom, Ending);
    end;
  finally
    M.Free;
    Own.Free;
  end;
end;

{ the output Bytes, written in the encoding of Props, as characters (UTF-8) }
function OutputText(const Bytes: TLandrixXmlUtf8; Props: TXPathOutputProperties): TLandrixXmlUtf8; forward;

{ --- canonical XML (Serialization 4.0, parameter canonical) ------------------ }

{ < 0, 0 or > 0 for A before, the same as or after B by code points (the
  bytes of UTF-8) }
function CompareCodePoints(const A, B: TLandrixXmlUtf8): Integer;
var
  I, N: Integer;
begin
  N := Length(A);
  if Length(B) < N then
    N := Length(B);
  for I := 1 to N do
    if A[I] <> B[I] then
    begin
      Result := Ord(A[I]) - Ord(B[I]);
      Exit;
    end;
  Result := Length(A) - Length(B);
end;

{ whether the namespace URI Uri is relative: no scheme and colon at its
  start }
function IsRelativeUri(const Uri: TLandrixXmlUtf8): Boolean;
var
  I: Integer;
begin
  Result := True;
  if (Uri = '') or not (Uri[1] in ['a'..'z', 'A'..'Z']) then
    Exit;
  I := 2;
  while (I <= Length(Uri)) and (Uri[I] in ['a'..'z', 'A'..'Z', '0'..'9', '+', '-', '.']) do
    Inc(I);
  Result := (I > Length(Uri)) or (Uri[I] <> ':');
end;

{ S as Canonical XML writes it: in text & < > and the carriage return, in
  attribute values & < " and tab, line feed and carriage return }
function CanonicalText(const S: TLandrixXmlUtf8; Attribute: Boolean): TLandrixXmlUtf8;
var
  I, W: Integer;

  procedure Add(const T: TLandrixXmlUtf8);
  var
    J: Integer;
  begin
    for J := 1 to Length(T) do
      Result[W + J] := T[J];
    Inc(W, Integer(Length(T)));
  end;

begin
  if Length(S) > MaxInt div 6 then
    OutputTooLarge;
  Result := '';
  SetLength(Result, 6 * Length(S));
  W := 0;
  for I := 1 to Length(S) do
    if S[I] = '&' then
      Add('&amp;')
    else if S[I] = '<' then
      Add('&lt;')
    else if S[I] = #13 then
      Add('&#xD;')
    else if (S[I] = '>') and not Attribute then
      Add('&gt;')
    else if (S[I] = '"') and Attribute then
      Add('&quot;')
    else if (S[I] = #9) and Attribute then
      Add('&#x9;')
    else if (S[I] = #10) and Attribute then
      Add('&#xA;')
    else
    begin
      Inc(W);
      Result[W] := S[I];
    end;
  SetLength(Result, W);
end;

{ The document Tree (parsed, so well-formed) to S by the rules of
  Canonical XML 1.1 with comments: no declarations, an empty element with
  an end tag, the namespace declarations an ancestor does not make by
  prefix, then the attributes by namespace URI and local name, a line feed
  between the document element and the comments and processing
  instructions beside it; a relative namespace URI SERE0024. }
procedure WriteCanonical(Tree: TLandrixXmlXPathTree; S: TSerializer);
var
  Ends: array of Integer;
  Depth, I, J, K, Root, Parent, Count: Integer;
  Prefixes, Uris: TLandrixXmlUtf8Array;
  Attrs: array of Integer;
  Uri: TLandrixXmlUtf8;

  { whether the attribute A comes after B }
  function After(A, B: Integer): Boolean;
  var
    C: Integer;
  begin
    C := CompareCodePoints(Tree.NamespaceUriUtf8(A), Tree.NamespaceUriUtf8(B));
    if C = 0 then
      C := CompareCodePoints(Tree.LocalNameUtf8(A), Tree.LocalNameUtf8(B));
    Result := C > 0;
  end;

  { Attrs[0 .. Count - 1] sorted (heap sort) }
  procedure SortAttrs;
  var
    Start, Stop, T: Integer;

    procedure Sift(Top: Integer);
    var
      Child: Integer;
    begin
      while Top <= (Stop - 1) div 2 do
      begin
        Child := 2 * Top + 1;
        if Child > Stop then
          Exit;
        if (Child < Stop) and After(Attrs[Child + 1], Attrs[Child]) then
          Inc(Child);
        if not After(Attrs[Child], Attrs[Top]) then
          Exit;
        T := Attrs[Top];
        Attrs[Top] := Attrs[Child];
        Attrs[Child] := T;
        Top := Child;
      end;
    end;

  begin
    Stop := Count - 1;
    for Start := (Count - 2) div 2 downto 0 do
      Sift(Start);
    while Stop > 0 do
    begin
      T := Attrs[0];
      Attrs[0] := Attrs[Stop];
      Attrs[Stop] := T;
      Dec(Stop);
      Sift(0);
    end;
  end;

  procedure CloseTo(Node: Integer);
  begin
    while (Depth > 0) and (Tree.SubtreeEnd[Ends[Depth - 1]] < Node) do
    begin
      Dec(Depth);
      S.Put('</' + Tree.NameUtf8(Ends[Depth]) + '>');
    end;
  end;

begin
  Ends := nil;
  Attrs := nil;
  Depth := 0;
  Root := Tree.DocumentElement;
  I := 1;
  while I < Tree.Count do
  begin
    CloseTo(I);
    case Tree.Kind[I] of
      xnkElement:
        begin
          Parent := -1;
          if Depth > 0 then
            Parent := Ends[Depth - 1];
          S.Put('<' + Tree.NameUtf8(I));
          Tree.GetDeclarations(I, Prefixes, Uris);
          SortDeclarations(Prefixes, Uris);
          for K := 0 to Integer(Length(Prefixes)) - 1 do
          begin
            if (Uris[K] <> '') and IsRelativeUri(Uris[K]) then
              raise ELandrixXmlXPathError.CreateXPath('SERE0024', 'canonical XML allows no relative ' +
                'namespace URI ("' + LandrixXmlEscapeForMessage(Uris[K], 60) + '")');
            { none where the parent has the same binding (the default
              namespace also when neither has one) }
            if (Parent < 0) or not Tree.LookupNamespace(Parent, Prefixes[K], Uri) then
              Uri := '';
            if (Uri = Uris[K]) or (Prefixes[K] = 'xml') then
              Continue;
            if Prefixes[K] = '' then
              S.Put(' xmlns="')
            else
              S.Put(' xmlns:' + Prefixes[K] + '="');
            S.Put(CanonicalText(Uris[K], True) + '"');
          end;
          Count := Tree.AttributeCount[I];
          SetLength(Attrs, Count);
          for J := 0 to Count - 1 do
            Attrs[J] := I + 1 + J;
          SortAttrs;
          for J := 0 to Count - 1 do
            S.Put(' ' + Tree.NameUtf8(Attrs[J]) + '="' + CanonicalText(Tree.ValueUtf8(Attrs[J]), True) + '"');
          S.Put('>');
          if Depth = Length(Ends) then
            SetLength(Ends, 2 * Depth + 8);
          Ends[Depth] := I;
          Inc(Depth);
          Inc(I, Count);
        end;
      xnkText:
        if Depth > 0 then
          S.Put(CanonicalText(Tree.ValueUtf8(I), False));
      xnkComment, xnkProcessingInstruction:
        begin
          if (Depth = 0) and (I > Root) then
            S.Put(#10);
          if Tree.Kind[I] = xnkComment then
            S.Put('<!--' + Tree.ValueUtf8(I) + '-->')
          else if Tree.ValueUtf8(I) = '' then
            S.Put('<?' + Tree.LocalNameUtf8(I) + '?>')
          else
            S.Put('<?' + Tree.LocalNameUtf8(I) + ' ' + Tree.ValueUtf8(I) + '?>');
          if (Depth = 0) and (I < Root) then
            S.Put(#10);
        end;
    end;
    Inc(I);
  end;
  CloseTo(MaxInt);
end;

{ the parameter canonical of the xml and xhtml methods (Serialization 4.0
  sections 5.1.1 and 6.1.1): Tree serialized by the method with
  normalization-form (xhtml: also html-version, media-type and
  include-content-type) and no other parameter, this text parsed and
  written as Canonical XML; no well-formed document SERE0024 }
function SerializeCanonical(Tree: TLandrixXmlXPathTree; Props: TXPathOutputProperties;
  StackBudget: Integer): TLandrixXmlUtf8;
const
  Kept: array[0..4] of string = ('method', 'normalization-form', 'html-version', 'media-type',
    'include-content-type');
var
  Plain: TXPathOutputProperties;
  Parsed: TLandrixXmlXPathTree;
  M: TMemoryStream;
  S: TSerializer;
  I: Integer;
  Name: TLandrixXmlUtf8;
begin
  Result := '';
  Parsed := nil;
  M := nil;
  Plain := TXPathOutputProperties.Create;
  try
    for I := Low(Kept) to High(Kept) do
    begin
      Name := LandrixXmlStringToUtf8(Kept[I]);
      if Props.Has(Name) then
        Plain.SetValue(Name, Props.Value(Name, ''));
    end;
    Plain.SetValue('omit-xml-declaration', 'yes');
    Plain.SetValue('indent', 'no');
    Plain.Rules40 := True;
    Parsed := TLandrixXmlXPathTree.Create;
    try
      Parsed.LoadFromUtf8(XPathSerializeToString(Tree, Plain, StackBudget));
    except
      on E: ELandrixXmlError do
      begin
        if (E is ELandrixXmlXPathError) or (E.Code = xecLimit) then
          raise;
        raise ELandrixXmlXPathError.CreateXPath('SERE0024', 'canonical XML needs a well-formed document: ' +
          E.Message);
      end;
    end;
    M := TMemoryStream.Create;
    S := TSerializer.Create(Parsed, M, False);
    try
      S.FLimit := MaxSerialOutput;
      WriteCanonical(Parsed, S);
      S.Flush;
    finally
      S.Free;
    end;
    SetLength(Result, Integer(M.Size));
    if Length(Result) > 0 then
      Move(M.Memory^, Result[1], Length(Result));
  finally
    M.Free;
    Parsed.Free;
    Plain.Free;
  end;
end;

{ XPathSerialize with the parameters of Serialization 4.0 (Props.Rules40):
  canonical XML and JSON (always UTF-8), line-ending (the json, csv and
  adaptive methods: replaced in their text already) }
procedure SerializeTree40(Tree: TLandrixXmlXPathTree; Props: TXPathOutputProperties; Stream: TStream;
  ForceUtf8: Boolean; Limit: Int64);
var
  Method, S: TLandrixXmlUtf8;
  Lines: TLineEndingStream;
  Used: TXPathOutputProperties;
begin
  Method := MethodOf(Tree, Props);
  if Props.Canonical and ((Method = 'xml') or (Method = 'xhtml')) then
  begin
    Used := Props.Clone;
    try
      Used.SetValue('method', Method);
      S := SerializeCanonical(Tree, Used, 0);
    finally
      Used.Free;
    end;
    if S <> '' then
      Stream.WriteBuffer(S[1], Length(S));
    Exit;
  end;
  if Props.Canonical and (Method = 'json') then
  begin
    { the encoding is ignored }
    Used := Props.Clone;
    try
      Used.SetValue('encoding', 'UTF-8');
      Used.SetValue('byte-order-mark', 'no');
      SerializeTree(Tree, Used, Stream, True, 0, nil, Limit, 1);
    finally
      Used.Free;
    end;
    Exit;
  end;
  S := Props.Value('line-ending', #10);
  if (S = #10) or (Method = 'json') or (Method = 'csv') or (Method = 'adaptive') then
  begin
    SerializeTree(Tree, Props, Stream, ForceUtf8, 0, nil, Limit, 1);
    Exit;
  end;
  Lines := TLineEndingStream.Create;
  try
    Lines.FTarget := Stream;
    Lines.FEnding := S;
    SerializeTree(Tree, Props, Lines, ForceUtf8, 0, nil, Limit, 1);
  finally
    Lines.Free;
  end;
end;

procedure XPathSerialize(Tree: TLandrixXmlXPathTree; Props: TXPathOutputProperties; Stream: TStream;
  ForceUtf8: Boolean);
begin
  if Props.Rules40 then
    SerializeTree40(Tree, Props, Stream, ForceUtf8, 0)
  else
    SerializeTree(Tree, Props, Stream, ForceUtf8, 0, nil, 0, 1);
end;

function XPathSerializeToBytes(Tree: TLandrixXmlXPathTree; Props: TXPathOutputProperties;
  ForceUtf8: Boolean): TLandrixXmlUtf8;
var
  M: TMemoryStream;
begin
  Result := '';
  M := TMemoryStream.Create;
  try
    if Props.Rules40 then
      SerializeTree40(Tree, Props, M, ForceUtf8, MaxSerialOutput)
    else
      SerializeTree(Tree, Props, M, ForceUtf8, 0, nil, MaxSerialOutput, 1);
    if M.Size > MaxSerialOutput then
      OutputTooLarge;
    SetLength(Result, Integer(M.Size));
    if Length(Result) > 0 then
      Move(M.Memory^, Result[1], Length(Result));
  finally
    M.Free;
  end;
end;

function XPathSerializeToString(Tree: TLandrixXmlXPathTree; Props: TXPathOutputProperties;
  StackBudget: Integer; Prepared: TXPathOutputPrepared): TLandrixXmlUtf8;
var
  M: TMemoryStream;
  Bytes: TLandrixXmlUtf8;
begin
  if Props.Canonical and ((Props.Value('method', '') = 'xml') or (Props.Value('method', '') = 'xhtml')) then
  begin
    Result := SerializeCanonical(Tree, Props, StackBudget);
    Exit;
  end;
  Bytes := '';
  M := TMemoryStream.Create;
  try
    SerializeTree(Tree, Props, M, False, StackBudget, Prepared, MaxSerialOutput, 2);
    if M.Size > MaxSerialOutput then
      OutputTooLarge;
    SetLength(Bytes, Integer(M.Size));
    if Length(Bytes) > 0 then
      Move(M.Memory^, Bytes[1], Length(Bytes));
  finally
    M.Free;
  end;
  Result := OutputText(Bytes, Props);
end;

function XPathSerializeAttribute(const Name, Value: TLandrixXmlUtf8; Props: TXPathOutputProperties;
  Prepared: TXPathOutputPrepared): TLandrixXmlUtf8;
var
  M: TMemoryStream;
  S: TSerializer;
  Own: TXPathOutputPrepared;
  Bytes, Encoding: TLandrixXmlUtf8;
  Normalize: Boolean;
  Form: TLandrixXmlNormalizationForm;
begin
  Bytes := '';
  { the checks a containing element would get from the xml method, in the
    order of SerializeTreeWith }
  ReadNormalization(Props, Normalize, Form);
  CheckXmlParameters(Props);
  Encoding := Trim8Ws(Props.Value('encoding', 'UTF-8'));
  if (LandrixXmlOutputEncodingByName(Encoding) = xoeNone) and (Utf16Kind(Encoding) = 0) then
    raise ELandrixXmlError.CreateCode(xecUnsupported, 'serialization: the encoding ' +
      LandrixXmlUtf8ToString(Encoding) + ' is not supported (UTF-8, UTF-16, US-ASCII, ISO-8859-1, ' +
        'ISO-8859-15 and windows-1252 only)');
  Own := nil;
  M := TMemoryStream.Create;
  try
    if Prepared = nil then
    begin
      Own := TXPathOutputPrepared.Create(Props);
      Prepared := Own;
    end;
    S := TSerializer.Create(nil, M, False);
    try
      S.FLimit := MaxSerialOutput;
      S.FNormalize := Normalize;
      S.FNormForm := Form;
      if Utf16Kind(Encoding) > 0 then
        S.FOutput := xoeUtf8
      else
        S.FOutput := LandrixXmlOutputEncodingByName(Encoding);
      S.SetMap(Prepared);
      S.PutAttr(Name, Value);
      S.Flush;
    finally
      S.Free;
    end;
    if M.Size > MaxSerialOutput then
      OutputTooLarge;
    SetLength(Bytes, Integer(M.Size));
    if Length(Bytes) > 0 then
      Move(M.Memory^, Bytes[1], Length(Bytes));
  finally
    M.Free;
    Own.Free;
  end;
  Result := OutputText(Bytes, Props);
end;

function OutputText(const Bytes: TLandrixXmlUtf8; Props: TXPathOutputProperties): TLandrixXmlUtf8;
var
  I, J, N: Integer;
  Encoding: TLandrixXmlEncoding;
  Chars: array[$80..$FF] of TLandrixXmlUtf8;
  C: Cardinal;
begin
  case LandrixXmlOutputEncodingByName(Props.Value('encoding', 'UTF-8')) of
    xoeIso88591: Encoding := xenIso88591;
    xoeWindows1252: Encoding := xenWindows1252;
    xoeIso885915: Encoding := xenIso885915;
  else
    { UTF-8, or US-ASCII (a subset of it) }
    Result := Bytes;
    Exit;
  end;
  { each byte is a character: two or three bytes in UTF-8 above 7F }
  for I := $80 to $FF do
  begin
    C := LandrixXmlSingleByteCodePoint(Encoding, Byte(I));
    if C < $800 then
    begin
      SetLength(Chars[I], 2);
      Chars[I][1] := AnsiChar($C0 or (C shr 6));
    end
    else
    begin
      SetLength(Chars[I], 3);
      Chars[I][1] := AnsiChar($E0 or (C shr 12));
      Chars[I][2] := AnsiChar($80 or ((C shr 6) and $3F));
    end;
    Chars[I][Length(Chars[I])] := AnsiChar($80 or (C and $3F));
  end;
  N := 0;
  for I := 1 to Length(Bytes) do
    if Byte(Bytes[I]) >= $80 then
      Inc(N, Length(Chars[Byte(Bytes[I])]) - 1);
  { the same limit as the output }
  if Int64(Length(Bytes)) + N > MaxSerialOutput then
    OutputTooLarge;
  SetLength(Result, Length(Bytes) + N);
  N := 0;
  for I := 1 to Length(Bytes) do
    if Byte(Bytes[I]) < $80 then
    begin
      Inc(N);
      Result[N] := Bytes[I];
    end
    else
      for J := 1 to Length(Chars[Byte(Bytes[I])]) do
      begin
        Inc(N);
        Result[N] := Chars[Byte(Bytes[I])][J];
      end;
end;

end.
