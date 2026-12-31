{ LandrixXml - dependency-free XML library for Delphi and Free Pascal.

  Copyright (c) 2026 Landrix Software
  Licensed under the MIT License. See the LICENSE file in the project root
  or https://opensource.org/licenses/MIT for the full license text.

  Compiles an ISO Schematron file (queryBinding xslt2 or xslt3, as the
  EN16931, XRechnung and Peppol rules are written) into the rule file
  LandrixXmlSchematron loads (namespace urn:landrix:schematron-rules,
  format 1); tools/sch-compile.py does the same and is the reference.

  Handled: sch:include (replaced by the included element where it stands,
  relative to the including file; cycles are rejected), sch:ns, sch:let in
  the schema and in patterns (global) and in rules (per rule), sch:pattern,
  sch:rule, sch:assert and sch:report (id, flag, role, test, the message
  with sch:name and sch:value-of; sch:emph, sch:dir and sch:span add their
  content; text that is only white space is left out, as XSLT strips it
  from the stylesheet SchXslt generates), sch:phase (a default phase must activate every pattern with a
  rule; without one all patterns run, as in SchXslt), and the XSLT
  functions the XRechnung and Peppol rules use: xsl:function with
  xsl:param, xsl:variable (select, text content, or one xsl:sequence child
  with "as") and one result, xsl:sequence or xsl:choose around it.
  Variables inside a choose branch become function variables (they are
  evaluated lazily, so the result is the same); their names must be
  unique in the function, and every function expression is compiled with
  only the variables visible where it stands, so that a lifted variable
  is not seen outside its branch. Elements of other namespaces (documentation)
  are ignored.

  Rejected with file and line, never dropped: abstract patterns and rules,
  sch:extends, sch:diagnostics, sch:properties, sch:param, the elements of
  Schematron 2025 (group, library, rules), the attributes diagnostics,
  properties and subject of checks, documents of patterns, "as" of lets,
  other phases, other XSLT elements, elements without a namespace, and
  every attribute (without namespace) of a Schematron or XSLT element
  that is not in the list of AllowedAttributes, such as severity,
  visit-each and schematronEdition, and xml:space="preserve" and
  xml:base. queryBinding xslt3 compiles the same
  subset; what goes beyond it is rejected when the rules are loaded.

  document('file') (the XSLT function, as Factur-X reads its code lists):
  the file, relative to the Schematron file the expression stands in, is
  embedded in the rule file (format 2) as text with its SHA-256; the
  rules load it as a tree for document(). Only a string literal as the
  only argument; one literal must name one file in the whole schema and
  one file one literal; the file must be well-formed UTF-8. The expressions are copied with white space outside string
  literals collapsed; the XPath parser checks them when the rules are
  loaded. AddOverride replaces the test of one check (for a rule set
  whose source and the XSLT a validator runs differ); the rule file then
  keeps the source's test as "original". }

unit LandrixXmlSchematronCompiler;

{$I LandrixXml.inc}

interface

uses
  SysUtils,
  Classes,
  Contnrs,
  LandrixXmlBase,
  LandrixXmlMemoryFiles,
  LandrixXmlDom;

type
  TLandrixXmlSchematronCompiler = class
  private
    FUrl: TLandrixXmlUtf8;
    FMemory: TLandrixXmlMemoryFiles;
    FOverrideIds: TLandrixXmlUtf8Array;
    FOverrideTests: TLandrixXmlUtf8Array;
    FOverrideOriginals: TLandrixXmlUtf8Array;
    { the state of one compilation }
    FDocuments: TObjectList;
    FDocumentFiles: TStringList;
    FIncluding: TStringList;
    FNsPrefixes: TLandrixXmlUtf8Array;
    FNsUris: TLandrixXmlUtf8Array;
    FGlobals: TObjectList;
    FFunctions: TObjectList;
    FPatterns: TObjectList;
    { the function expressions with the names visible where they stand }
    FScopeChecks: TObjectList;
    { document(): the literal, the file, its text and SHA-256 }
    FDocHrefs: TLandrixXmlUtf8Array;
    FDocPaths: TStringList;
    FDocTexts: TLandrixXmlUtf8Array;
    FDocShas: TLandrixXmlUtf8Array;
    { the calls of a function named document: resolved by ResolveDocumentCalls
      when the namespaces are known }
    FDocCalls: TObjectList;
    procedure Reset;
    procedure ScanDocumentCalls(Node: TLandrixXmlNode; const Expr: TLandrixXmlUtf8);
    procedure ResolveDocumentCalls;
    procedure AddDocumentFile(Node: TLandrixXmlNode; const Href: TLandrixXmlUtf8);
    function Where(Node: TLandrixXmlNode): string;
    procedure Fail(Node: TLandrixXmlNode; const Msg: string);
    procedure Unsupported(Node: TLandrixXmlNode; const Msg: string);
    function Located(const FileName: string): string;
    function BaseFile(Node: TLandrixXmlNode): string;
    function InMemory(Node: TLandrixXmlNode): Boolean;
    function Target(Node: TLandrixXmlNode; const Href: string): string;
    function Content(const FileName: string; out IsUtf8: Boolean): TLandrixXmlUtf8;
    function LoadDocument(const FileName: string; const Bytes: TLandrixXmlUtf8;
      IsUtf8: Boolean): TLandrixXmlDocument;
    procedure CheckAttributes(Node: TLandrixXmlNode);
    function Include(Node: TLandrixXmlNode): TLandrixXmlNode;
    procedure Walk(Node: TLandrixXmlNode);
    procedure AddNamespace(Node: TLandrixXmlNode);
    procedure AddGlobal(Node: TLandrixXmlNode);
    procedure AddPattern(Node: TLandrixXmlNode);
    function CompileRule(Node: TLandrixXmlNode): TObject;
    function CompileCheck(Node: TLandrixXmlNode): TObject;
    procedure AddFunction(Node: TLandrixXmlNode);
    procedure CheckPhases(Main: TLandrixXmlNode);
    procedure CheckScopes;
    procedure ApplyOverrides;
    function Write(Main: TLandrixXmlNode; const Sha256, FileName: string): TLandrixXmlDocument;
  public
    constructor Create;
    destructor Destroy; override;
    { Replaces the test of the check with this id (exactly one must have
      it) by Test; ExpectedOriginal must be the check's test as written
      (white space outside strings does not matter), so that a changed
      source does not keep a stale replacement. }
    procedure AddOverride(const Id, Test, ExpectedOriginal: TLandrixXmlUtf8);
    procedure ClearOverrides;
    { A document in memory for sch:include and document('file'). Name is
      written like a file path, such as 'common/codes.xml' ("\" is the same
      as "/"; "." and ".." are resolved in the text alone, the current
      directory does not matter; case is ignored on Windows and macOS). A
      document of the same name is replaced, and a file of that name is not
      read (what a file includes is looked up by its full path). The names
      in a document from memory are relative to its name and found only
      among the documents in memory, never on the disk. Text is UTF-8
      whatever its XML declaration says (a string: LandrixXmlStringToUtf8). }
    procedure AddUtf8(const Name: string; const Text: TLandrixXmlUtf8);
    { The same with the bytes from the stream's position to its end, in the
      encoding their byte order mark or XML declaration names (a document()
      must be UTF-8). They are copied; the stream stays the caller's. }
    procedure AddStream(const Name: string; Stream: TStream);
    { The rule file of the Schematron file FileName (a document in memory of
      that name, else the file); the caller frees it.
      Raises ELandrixXmlError: xecSchema for invalid Schematron (and the
      reader's errors for malformed XML), xecUnsupported for constructs
      outside the supported subset; the message names file and line. }
    function CompileFile(const FileName: string): TLandrixXmlDocument;
    { The rule file of the Schematron schema Text, without touching the
      disk; Text is added to the documents in memory under Name (see
      AddUtf8). }
    function CompileUtf8(const Text: TLandrixXmlUtf8; const Name: string = 'schema.sch'): TLandrixXmlDocument;
    { The same with a stream (see AddStream). }
    function CompileStream(Stream: TStream; const Name: string = 'schema.sch'): TLandrixXmlDocument;
    { written to the rule file as url (where the rule set comes from) }
    property Url: TLandrixXmlUtf8 read FUrl write FUrl;
  end;

{ White space runs (space, tab, CR, LF) outside XPath string literals
  and comments become one space; the result is trimmed. }
function LandrixXmlSchematronCollapse(const S: TLandrixXmlUtf8): TLandrixXmlUtf8;

implementation

uses
  LandrixXmlXPathTree,
  LandrixXmlXPath,
  LandrixXmlSha256;

const
  SchNs = 'http://purl.oclc.org/dsdl/schematron';
  XslNs = 'http://www.w3.org/1999/XSL/Transform';
  XmlNs = 'http://www.w3.org/XML/1998/namespace';
  RulesNs = 'urn:landrix:schematron-rules';

type
  TGlobal = class
  public
    Name, Value, Line: TLandrixXmlUtf8;
  end;

  TPart = class
  public
    Kind: TLandrixXmlUtf8; { text, value-of, name }
    Value: TLandrixXmlUtf8;
  end;

  TCheck = class
  public
    Kind, Id, Flag, Role, Test, Line, Original: TLandrixXmlUtf8;
    HasOriginal: Boolean;
    Parts: TObjectList;
    { the sch:assert or sch:report }
    Node: TLandrixXmlNode;
    constructor Create;
    destructor Destroy; override;
  end;

  TRule = class
  public
    { Flag and Role only for SVRL (svrl:fired-rule) }
    Context, Id, Flag, Role, Line: TLandrixXmlUtf8;
    LetNames, LetValues: TLandrixXmlUtf8Array;
    Checks: TObjectList;
    constructor Create;
    destructor Destroy; override;
  end;

  TPattern = class
  public
    Id: TLandrixXmlUtf8;
    Rules: TObjectList;
    constructor Create;
    destructor Destroy; override;
  end;

  TFunctionVariable = class
  public
    Name, AsType, Value: TLandrixXmlUtf8;
  end;

  TFunction = class
  public
    Name, AsType, Line, Result: TLandrixXmlUtf8;
    ParamNames, ParamTypes: TLandrixXmlUtf8Array;
    Variables: TObjectList;
    { every parameter and variable name, to find duplicates }
    Names: TLandrixXmlUtf8Array;
    { the names visible where an expression stands (the first
      VisibleCount): the parameters, the variables declared before it at
      its level and in the branches around it; variables lifted out of a
      branch must not be seen outside it }
    Visible: TLandrixXmlUtf8Array;
    VisibleCount: Integer;
    constructor Create;
    destructor Destroy; override;
  end;

  TDocumentCall = class
  public
    Node: TLandrixXmlNode;
    Prefix: TLandrixXmlUtf8;
    Literal: TLandrixXmlUtf8;
    IsLiteral: Boolean;
  end;

  TScopeCheck = class
  public
    Node: TLandrixXmlNode;
    Expression: TLandrixXmlUtf8;
    FunctionName: TLandrixXmlUtf8;
    Names: TLandrixXmlUtf8Array;
  end;

constructor TCheck.Create;
begin
  inherited Create;
  Parts := TObjectList.Create(True);
end;

destructor TCheck.Destroy;
begin
  Parts.Free;
  inherited Destroy;
end;

constructor TRule.Create;
begin
  inherited Create;
  Checks := TObjectList.Create(True);
end;

destructor TRule.Destroy;
begin
  Checks.Free;
  inherited Destroy;
end;

constructor TPattern.Create;
begin
  inherited Create;
  Rules := TObjectList.Create(True);
end;

destructor TPattern.Destroy;
begin
  Rules.Free;
  inherited Destroy;
end;

constructor TFunction.Create;
begin
  inherited Create;
  Variables := TObjectList.Create(True);
end;

destructor TFunction.Destroy;
begin
  Variables.Free;
  inherited Destroy;
end;

{ --- helpers ------------------------------------------------------------- }

function U(const S: string): TLandrixXmlUtf8;
begin
  Result := LandrixXmlStringToUtf8(S);
end;

function S8(const S: TLandrixXmlUtf8): string;
begin
  Result := LandrixXmlUtf8ToString(S);
end;

function IsSpace(C: AnsiChar): Boolean;
begin
  Result := (C = ' ') or (C = #9) or (C = #10) or (C = #13);
end;

function LandrixXmlSchematronCollapse(const S: TLandrixXmlUtf8): TLandrixXmlUtf8;
var
  I, J, N, Count, Depth: Integer;
  Quote: AnsiChar;
begin
  Result := '';
  SetLength(Result, Length(S));
  N := 0;
  I := 1;
  Count := Integer(Length(S));
  while I <= Count do
  begin
    if (S[I] = '(') and (I < Count) and (S[I + 1] = ':') then
    begin
      { a comment, nested ones too, as it is (quotes inside are no strings) }
      Depth := 0;
      J := I;
      while J <= Count do
      begin
        if (S[J] = '(') and (J < Count) and (S[J + 1] = ':') then
        begin
          Inc(Depth);
          Inc(J, 2);
        end
        else if (S[J] = ':') and (J < Count) and (S[J + 1] = ')') then
        begin
          Dec(Depth);
          Inc(J, 2);
          if Depth = 0 then
            Break;
        end
        else
          Inc(J);
      end;
      if J > Count + 1 then
        J := Count + 1;
      while I < J do
      begin
        Inc(N);
        Result[N] := S[I];
        Inc(I);
      end;
    end
    else if (S[I] = 'Q') and (I < Count) and (S[I + 1] = '{') then
    begin
      { the URI of an EQName, up to the closing brace, as it is: a quote
        in it starts no literal }
      J := I + 2;
      while (J <= Count) and (S[J] <> '}') do
        Inc(J);
      if J > Count then
        J := Count;
      while I <= J do
      begin
        Inc(N);
        Result[N] := S[I];
        Inc(I);
      end;
    end
    else if (S[I] = '''') or (S[I] = '"') then
    begin
      { a literal up to its closing quote; a doubled quote stays inside }
      Quote := AnsiChar(S[I]);
      J := I + 1;
      while J <= Count do
      begin
        if AnsiChar(S[J]) = Quote then
        begin
          if (J < Count) and (AnsiChar(S[J + 1]) = Quote) then
          begin
            Inc(J, 2);
            Continue;
          end;
          Break;
        end;
        Inc(J);
      end;
      if J > Count then
        J := Count;
      while I <= J do
      begin
        Inc(N);
        Result[N] := S[I];
        Inc(I);
      end;
    end
    else if IsSpace(AnsiChar(S[I])) then
    begin
      while (I <= Count) and IsSpace(AnsiChar(S[I])) do
        Inc(I);
      Inc(N);
      Result[N] := ' ';
    end
    else
    begin
      Inc(N);
      Result[N] := S[I];
      Inc(I);
    end;
  end;
  SetLength(Result, N);
  { trim }
  I := 1;
  while (I <= N) and IsSpace(AnsiChar(Result[I])) do
    Inc(I);
  J := N;
  while (J >= I) and IsSpace(AnsiChar(Result[J])) do
    Dec(J);
  Result := Copy(Result, I, J - I + 1);
end;

{ the whole text below Node (text and CDATA, in document order) }
function TextBelow(Node: TLandrixXmlNode): TLandrixXmlUtf8;
var
  C: TLandrixXmlNode;
begin
  Result := '';
  C := Node.FirstChild;
  while C <> nil do
  begin
    case C.NodeType of
      xntText, xntCData:
        Result := Result + C.ValueUtf8;
      xntElement:
        Result := Result + TextBelow(C);
    else
      { comments and processing instructions are no text }
    end;
    C := C.NextSibling;
  end;
end;

{ only white space (space, tab, CR, LF) or empty }
function IsBlank(const S: TLandrixXmlUtf8): Boolean;
var
  I: Integer;
begin
  Result := True;
  for I := 1 to Length(S) do
    if not IsSpace(AnsiChar(S[I])) then
    begin
      Result := False;
      Exit;
    end;
end;

{ The attributes (without namespace) a Schematron or XSLT element may
  have here, between spaces; '' if it is not checked (an element that is
  rejected or ignored as a whole). Some are allowed only to reject them
  with a better message where the element is compiled (abstract,
  subject, ...); icon, see and fpi are documentation. }
function AllowedAttributes(Node: TLandrixXmlNode): string;
const
  Doc = 'icon see fpi ';
var
  L: string;
begin
  Result := '';
  L := LandrixXmlUtf8ToString(Node.LocalNameUtf8);
  if Node.NamespaceUriUtf8 = SchNs then
  begin
    if L = 'schema' then
      Result := ' queryBinding schemaVersion defaultPhase id ' + Doc
    else if L = 'ns' then
      Result := ' prefix uri '
    else if L = 'let' then
      Result := ' name value as '
    else if L = 'pattern' then
      Result := ' id abstract is-a documents ' + Doc
    else if L = 'rule' then
      Result := ' context id flag role abstract subject ' + Doc
    else if (L = 'assert') or (L = 'report') then
      Result := ' test id flag role diagnostics properties subject ' + Doc
    else if L = 'name' then
      Result := ' path '
    else if L = 'value-of' then
      Result := ' select '
    else if L = 'emph' then
      Result := ' '
    else if L = 'dir' then
      Result := ' value '
    else if L = 'span' then
      Result := ' class '
    else if L = 'phase' then
      Result := ' id ' + Doc
    else if L = 'active' then
      Result := ' pattern '
    else if L = 'include' then
      Result := ' href ';
  end
  else if Node.NamespaceUriUtf8 = XslNs then
  begin
    if L = 'function' then
      Result := ' name as '
    else if L = 'param' then
      Result := ' name as select '
    else if L = 'variable' then
      Result := ' name as select '
    else if L = 'sequence' then
      Result := ' select '
    else if (L = 'choose') or (L = 'otherwise') then
      Result := ' '
    else if L = 'when' then
      Result := ' test ';
  end;
end;

{ True if the attribute Name of Node holds an XPath expression. }
function IsExpressionAttribute(Node: TLandrixXmlNode; const Name: string): Boolean;
var
  L: string;
begin
  L := LandrixXmlUtf8ToString(Node.LocalNameUtf8);
  if Node.NamespaceUriUtf8 = SchNs then
    Result := ((L = 'let') and (Name = 'value')) or ((L = 'rule') and (Name = 'context')) or
      (((L = 'assert') or (L = 'report')) and (Name = 'test')) or ((L = 'value-of') and (Name = 'select')) or
      ((L = 'name') and (Name = 'path'))
  else
    Result := (Name = 'select') or ((L = 'when') and (Name = 'test'));
end;

function IsSch(Node: TLandrixXmlNode; const LocalName: string): Boolean;
begin
  Result := (Node <> nil) and (Node.NodeType = xntElement) and (Node.NamespaceUriUtf8 = SchNs) and
    (Node.LocalNameUtf8 = U(LocalName));
end;

function IsXsl(Node: TLandrixXmlNode; const LocalName: string): Boolean;
begin
  Result := (Node <> nil) and (Node.NodeType = xntElement) and (Node.NamespaceUriUtf8 = XslNs) and
    (Node.LocalNameUtf8 = U(LocalName));
end;

function Attr(Node: TLandrixXmlNode; const Name: string): TLandrixXmlUtf8;
begin
  Result := Node.AttributeValueUtf8(U(''), U(Name));
end;

function HasAttr(Node: TLandrixXmlNode; const Name: string): Boolean;
begin
  Result := Node.HasAttribute(U(''), U(Name));
end;

function StringLiteral(const S: TLandrixXmlUtf8): TLandrixXmlUtf8;
var
  I: Integer;
begin
  Result := '''';
  for I := 1 to Length(S) do
    if S[I] = '''' then
      Result := Result + ''''''
    else
      Result := Result + Copy(S, I, 1);
  Result := Result + '''';
end;

function IndexOfUtf8(const List: TLandrixXmlUtf8Array; const S: TLandrixXmlUtf8): Integer;
var
  I: Integer;
begin
  for I := 0 to Integer(Length(List)) - 1 do
    if List[I] = S then
    begin
      Result := I;
      Exit;
    end;
  Result := -1;
end;

procedure AppendUtf8(var List: TLandrixXmlUtf8Array; const S: TLandrixXmlUtf8);
var
  N: Integer;
begin
  N := Integer(Length(List));
  SetLength(List, N + 1);
  List[N] := S;
end;

{ The whole file; as the reader's input, a file that does not fit is
  refused before anything is allocated. ReadBuffer reports a file that
  ends early (a read error). }
function FileBytes(const FileName: string): TLandrixXmlUtf8;
var
  Stream: TFileStream;
  Size: Int64;
begin
  Result := '';
  Stream := TFileStream.Create(FileName, fmOpenRead or fmShareDenyWrite);
  try
    Size := Stream.Size;
    if Size > MaxInt - 1 then
      raise ELandrixXmlError.CreateCode(xecLimit, 'Input too large: ' + FileName);
    SetLength(Result, Integer(Size));
    if Size > 0 then
      Stream.ReadBuffer(Result[1], Integer(Size));
  finally
    Stream.Free;
  end;
end;

{ the name without its folder, also of a document in memory }
function NameOnly(const FileName: string): string;
var
  I: Integer;
begin
  I := Length(FileName);
  while (I > 0) and (FileName[I] <> '/') do
    Dec(I);
  Result := ExtractFileName(Copy(FileName, I + 1, MaxInt));
end;

{ --- TLandrixXmlSchematronCompiler ------------------------------------------ }

constructor TLandrixXmlSchematronCompiler.Create;
begin
  inherited Create;
  FMemory := TLandrixXmlMemoryFiles.Create;
  FDocuments := TObjectList.Create(True);
  FDocumentFiles := TStringList.Create;
  FIncluding := TStringList.Create;
  FGlobals := TObjectList.Create(True);
  FFunctions := TObjectList.Create(True);
  FPatterns := TObjectList.Create(True);
  FScopeChecks := TObjectList.Create(True);
  FDocPaths := TStringList.Create;
  FDocCalls := TObjectList.Create(True);
end;

destructor TLandrixXmlSchematronCompiler.Destroy;
begin
  Reset;
  FDocCalls.Free;
  FDocPaths.Free;
  FScopeChecks.Free;
  FPatterns.Free;
  FFunctions.Free;
  FGlobals.Free;
  FIncluding.Free;
  FDocumentFiles.Free;
  FDocuments.Free;
  FMemory.Free;
  inherited Destroy;
end;

procedure TLandrixXmlSchematronCompiler.AddUtf8(const Name: string; const Text: TLandrixXmlUtf8);
begin
  FMemory.Add(Name, Text, True);
end;

procedure TLandrixXmlSchematronCompiler.AddStream(const Name: string; Stream: TStream);
begin
  FMemory.AddStream(Name, Stream);
end;

procedure TLandrixXmlSchematronCompiler.AddOverride(const Id, Test, ExpectedOriginal: TLandrixXmlUtf8);
var
  I: Integer;
begin
  if (Id = '') or (LandrixXmlSchematronCollapse(Test) = '') then
    raise ELandrixXmlError.CreateCode(xecInvalidArgument, 'Schematron override: id and test are needed');
  for I := 0 to Integer(Length(FOverrideIds)) - 1 do
    if FOverrideIds[I] = Id then
      raise ELandrixXmlError.CreateCode(xecInvalidArgument, 'Schematron override: ' + S8(Id) + ' is given twice');
  AppendUtf8(FOverrideIds, Id);
  AppendUtf8(FOverrideTests, Test);
  AppendUtf8(FOverrideOriginals, ExpectedOriginal);
end;

procedure TLandrixXmlSchematronCompiler.ClearOverrides;
begin
  FOverrideIds := nil;
  FOverrideTests := nil;
  FOverrideOriginals := nil;
end;

procedure TLandrixXmlSchematronCompiler.Reset;
begin
  FDocHrefs := nil;
  FDocPaths.Clear;
  FDocTexts := nil;
  FDocShas := nil;
  FDocCalls.Clear;
  FScopeChecks.Clear;
  FPatterns.Clear;
  FFunctions.Clear;
  FGlobals.Clear;
  FNsPrefixes := nil;
  FNsUris := nil;
  FIncluding.Clear;
  FDocumentFiles.Clear;
  FDocuments.Clear;
end;

function TLandrixXmlSchematronCompiler.Where(Node: TLandrixXmlNode): string;
var
  I: Integer;
begin
  Result := '?';
  for I := 0 to Integer(FDocuments.Count) - 1 do
    if Node.Document = FDocuments[I] then
      Result := NameOnly(FDocumentFiles[I]);
  Result := Result + ':' + IntToStr(Node.Line);
end;

procedure TLandrixXmlSchematronCompiler.Fail(Node: TLandrixXmlNode; const Msg: string);
begin
  if Node <> nil then
    raise ELandrixXmlError.CreateCode(xecSchema, 'Schematron: ' + Where(Node) + ': ' + Msg);
  raise ELandrixXmlError.CreateCode(xecSchema, 'Schematron: ' + Msg);
end;

procedure TLandrixXmlSchematronCompiler.Unsupported(Node: TLandrixXmlNode; const Msg: string);
begin
  raise ELandrixXmlError.CreateCode(xecUnsupported, 'Schematron: ' + Where(Node) + ': ' + Msg);
end;

{ the document in memory of this name, else the full path of the file }
function TLandrixXmlSchematronCompiler.Located(const FileName: string): string;
var
  Memory: TLandrixXmlMemoryFile;
begin
  Result := FileName;
  Memory := FMemory.Find(Result);
  if Memory = nil then
  begin
    Result := ExpandFileName(FileName);
    Memory := FMemory.Find(Result);
  end;
  if Memory <> nil then
    Result := Memory.Name;
end;

{ the document Node stands in }
function TLandrixXmlSchematronCompiler.BaseFile(Node: TLandrixXmlNode): string;
var
  I: Integer;
begin
  Result := '';
  for I := 0 to Integer(FDocuments.Count) - 1 do
    if Node.Document = FDocuments[I] then
      Result := FDocumentFiles[I];
end;

function TLandrixXmlSchematronCompiler.InMemory(Node: TLandrixXmlNode): Boolean;
begin
  Result := FMemory.Find(BaseFile(Node)) <> nil;
end;

{ What Href (not empty) in the document of Node names: a file or a document
  in memory, for a document from memory only the latter (it may not exist). }
function TLandrixXmlSchematronCompiler.Target(Node: TLandrixXmlNode; const Href: string): string;
var
  Base, H: string;
begin
  Base := BaseFile(Node);
  if InMemory(Node) then
  begin
    Result := LandrixXmlMemoryFileCombine(Base, Href);
    Exit;
  end;
  H := StringReplace(Href, '/', PathDelim, [rfReplaceAll]);
  { a rooted name (/x, \x, C:x) as it is, a relative one from the file it
    stands in; a drive letter only on Windows }
  if (H[1] <> PathDelim) {$IFDEF MSWINDOWS}and (Copy(H, 2, 1) <> ':'){$ENDIF} then
    H := ExtractFilePath(Base) + H;
  Result := Located(ExpandFileName(H));
end;

{ the bytes of what Located or Target named; IsUtf8: they are UTF-8 text
  whatever the declaration says }
function TLandrixXmlSchematronCompiler.Content(const FileName: string; out IsUtf8: Boolean): TLandrixXmlUtf8;
var
  Memory: TLandrixXmlMemoryFile;
begin
  Memory := FMemory.Find(FileName);
  IsUtf8 := (Memory <> nil) and Memory.IsUtf8;
  if Memory <> nil then
    Result := Memory.Bytes
  else
    Result := FileBytes(FileName);
end;

{ Bytes is the content of FileName, read once (the hash of the main schema
  is taken from the same bytes) }
function TLandrixXmlSchematronCompiler.LoadDocument(const FileName: string; const Bytes: TLandrixXmlUtf8;
  IsUtf8: Boolean): TLandrixXmlDocument;
begin
  Result := TLandrixXmlDocument.Create;
  FDocuments.Add(Result);
  FDocumentFiles.Add(FileName);
  Result.KeepComments := False;
  Result.KeepProcessingInstructions := False;
  Result.WhitespaceMode := xwmPreserve;
  try
    if IsUtf8 or (Bytes = '') then
      Result.LoadFromUtf8(Bytes)
    else
      Result.LoadFromBuffer(Bytes[1], Length(Bytes));
  except
    { which of the documents it is; code and position stay }
    on E: ELandrixXmlError do
    begin
      E.Message := 'Schematron: ' + NameOnly(FileName) + ': ' + E.Message;
      raise;
    end;
  end;
  CheckAttributes(Result.Root);
end;

{ Every attribute without namespace that Node and the Schematron and XSLT
  elements below it may not have is rejected (attributes of other
  namespaces are allowed, as Schematron allows them). Documentation
  (sch:title, sch:p, elements of other namespaces) is not looked into.
  xml:space="preserve" (white space text content in XSLT, also through
  sch:include) and xml:base (other include paths) are not supported. }
procedure TLandrixXmlSchematronCompiler.CheckAttributes(Node: TLandrixXmlNode);
var
  Allowed, Name, Element: string;
  I: Integer;
  C: TLandrixXmlNode;
begin
  if ((Node.NamespaceUriUtf8 <> SchNs) and (Node.NamespaceUriUtf8 <> XslNs)) or IsSch(Node, 'title') or
    IsSch(Node, 'p') then
    Exit;
  if Node.AttributeValueUtf8(U(XmlNs), U('space')) = 'preserve' then
    Unsupported(Node, 'xml:space="preserve" is not supported');
  if Node.HasAttribute(U(XmlNs), U('base')) then
    Unsupported(Node, 'xml:base is not supported');
  Allowed := AllowedAttributes(Node);
  if Allowed <> '' then
    for I := 0 to Node.AttributeCount - 1 do
      if Node.AttributeNamespaceUriUtf8(I) = '' then
      begin
        Name := S8(Node.AttributeLocalNameUtf8(I));
        if Pos(' ' + Name + ' ', Allowed) = 0 then
        begin
          if Node.NamespaceUriUtf8 = SchNs then
            Element := 'sch:' + S8(Node.LocalNameUtf8)
          else
            Element := 'xsl:' + S8(Node.LocalNameUtf8);
          Unsupported(Node, 'the attribute ' + Name + ' of ' + Element + ' is not supported');
        end;
        if IsExpressionAttribute(Node, Name) then
          ScanDocumentCalls(Node, Node.AttributeValueUtf8(I));
      end;
  C := Node.FirstChildElement;
  while C <> nil do
  begin
    CheckAttributes(C);
    C := C.NextSiblingElement;
  end;
end;

{ The calls of a function named document (no prefix or any prefix) in
  Expr, outside string literals and comments; with or without one string
  literal as argument. ResolveDocumentCalls decides which are fn:document. }
procedure TLandrixXmlSchematronCompiler.ScanDocumentCalls(Node: TLandrixXmlNode; const Expr: TLandrixXmlUtf8);
var
  I, J, K, Count: Integer;
  Quote: AnsiChar;
  Name, Prefix, Literal: TLandrixXmlUtf8;
  Variable, IsLiteral: Boolean;
  Call: TDocumentCall;

  function NameChar(C: AnsiChar): Boolean;
  begin
    Result := (C in ['A'..'Z', 'a'..'z', '0'..'9', '_', '-', '.', ':']) or (Ord(C) >= $80);
  end;

  { the end of the comment that starts at K, nested ones too }
  function CommentEnd(K: Integer): Integer;
  var
    Depth: Integer;
  begin
    Depth := 0;
    while K <= Count do
    begin
      if (Expr[K] = '(') and (K < Count) and (Expr[K + 1] = ':') then
      begin
        Inc(Depth);
        Inc(K, 2);
      end
      else if (Expr[K] = ':') and (K < Count) and (Expr[K + 1] = ')') then
      begin
        Dec(Depth);
        Inc(K, 2);
        if Depth = 0 then
          Break;
      end
      else
        Inc(K);
    end;
    Result := K;
  end;

  { white space and comments }
  procedure Skip;
  begin
    while J <= Count do
      if AnsiChar(Expr[J]) in [' ', #9, #10, #13] then
        Inc(J)
      else if (Expr[J] = '(') and (J < Count) and (Expr[J + 1] = ':') then
        J := CommentEnd(J)
      else
        Break;
  end;

  { the end of the string literal at K (after its closing quote) }
  function LiteralEnd(K: Integer): Integer;
  var
    Q: AnsiChar;
  begin
    Q := AnsiChar(Expr[K]);
    Inc(K);
    while K <= Count do
    begin
      if AnsiChar(Expr[K]) = Q then
      begin
        if (K < Count) and (AnsiChar(Expr[K + 1]) = Q) then
          Inc(K)
        else
          Break;
      end;
      Inc(K);
    end;
    Result := K + 1;
  end;

begin
  Count := Length(Expr);
  I := 1;
  while I <= Count do
  begin
    if (Expr[I] = '''') or (Expr[I] = '"') then
      I := LiteralEnd(I)
    else if (Expr[I] = '(') and (I < Count) and (Expr[I + 1] = ':') then
      I := CommentEnd(I)
    else if (Expr[I] = 'Q') and (I < Count) and (Expr[I + 1] = '{') then
    begin
      { an EQName: its URI is any text; in the function namespace its
        local name is read as an unprefixed name next (document() is the
        built-in one), in another one it is skipped }
      J := I + 2;
      Inc(I, 2);
      while (I <= Count) and (Expr[I] <> '}') do
        Inc(I);
      { the URI without the white space at its ends (the namespace
        has none inside) }
      while (J < I) and (AnsiChar(Expr[J]) in [' ', #9, #10, #13]) do
        Inc(J);
      K := I;
      while (K > J) and (AnsiChar(Expr[K - 1]) in [' ', #9, #10, #13]) do
        Dec(K);
      Name := Copy(Expr, J, K - J);
      Inc(I);
      if Name <> 'http://www.w3.org/2005/xpath-functions' then
        while (I <= Count) and NameChar(AnsiChar(Expr[I])) do
          Inc(I);
    end
    else if NameChar(AnsiChar(Expr[I])) and not (AnsiChar(Expr[I]) in ['0'..'9', '-', '.', ':']) then
    begin
      Variable := (I > 1) and (Expr[I - 1] = '$');
      J := I;
      while (J <= Count) and NameChar(AnsiChar(Expr[J])) do
        Inc(J);
      Name := Copy(Expr, I, J - I);
      I := J;
      if (I <= Count) and (Expr[I] = '{') and (Name[Length(Name)] = 'Q') then
      begin
        { an EQName after an axis (child::Q, the URI in braces): from the Q on }
        Dec(I);
        Continue;
      end;
      Prefix := '';
      if (Length(Name) > 9) and (Copy(Name, Length(Name) - 8, 9) = ':document') then
      begin
        Prefix := Copy(Name, 1, Length(Name) - 9);
        Name := 'document';
      end;
      if not Variable and (Name = 'document') and (Pos(':', S8(Prefix)) = 0) then
      begin
        Skip;
        if (J <= Count) and (Expr[J] = '(') then
        begin
          Inc(J);
          Skip;
          IsLiteral := False;
          Literal := '';
          if (J <= Count) and ((Expr[J] = '''') or (Expr[J] = '"')) then
          begin
            Quote := AnsiChar(Expr[J]);
            I := LiteralEnd(J);
            { the content, a doubled quote as one }
            J := J + 1;
            while J < I - 1 do
            begin
              Literal := Literal + Copy(Expr, J, 1);
              if (AnsiChar(Expr[J]) = Quote) and (J + 1 < I - 1) then
                Inc(J);
              Inc(J);
            end;
            J := I;
            Skip;
            IsLiteral := (J <= Count) and (Expr[J] = ')');
          end;
          Call := TDocumentCall.Create;
          FDocCalls.Add(Call);
          Call.Node := Node;
          Call.Prefix := Prefix;
          Call.Literal := Literal;
          Call.IsLiteral := IsLiteral;
          I := J;
        end;
      end;
    end
    else
      Inc(I);
  end;
end;

{ The calls of fn:document (no prefix, fn, or a prefix of that namespace):
  each needs one string literal; its file is embedded. A prefix of
  another namespace names another function. }
procedure TLandrixXmlSchematronCompiler.ResolveDocumentCalls;
const
  FnNs = 'http://www.w3.org/2005/xpath-functions';
var
  I, K: Integer;
  Call: TDocumentCall;
  Uri: TLandrixXmlUtf8;
  Bound: Boolean;
begin
  for I := 0 to Integer(FDocCalls.Count) - 1 do
  begin
    Call := TDocumentCall(FDocCalls[I]);
    Uri := '';
    Bound := Call.Prefix = '';
    if Bound then
      Uri := FnNs;
    for K := 0 to Integer(Length(FNsPrefixes)) - 1 do
      if FNsPrefixes[K] = Call.Prefix then
      begin
        Uri := FNsUris[K];
        Bound := True;
      end;
    if not Bound and (Call.Prefix = 'fn') then
      Uri := FnNs;
    if Uri <> FnNs then
      Continue;
    if not Call.IsLiteral then
      Unsupported(Call.Node, 'document() is only supported with a string literal');
    AddDocumentFile(Call.Node, Call.Literal);
  end;
end;

{ The encoding of the XML declaration at the start of S, lower case; ''
  without a declaration or encoding. }
function DeclaredEncoding(const S: TLandrixXmlUtf8): string;
var
  I, J, Last: Integer;
  Q: AnsiChar;
begin
  Result := '';
  if (Copy(S, 1, 5) <> '<?xml') or (Length(S) < 6) or not (AnsiChar(S[6]) in [' ', #9, #10, #13]) then
    Exit;
  Last := 0;
  for I := 6 to Length(S) - 1 do
    if (S[I] = '?') and (S[I + 1] = '>') then
    begin
      Last := I;
      Break;
    end;
  I := 6;
  while (I + 7 < Last) and (Copy(S, I, 8) <> 'encoding') do
    Inc(I);
  if I + 7 >= Last then
    Exit;
  I := I + 8;
  while (I < Last) and (AnsiChar(S[I]) in [' ', #9, #10, #13, '=']) do
    Inc(I);
  if (I >= Last) or not (AnsiChar(S[I]) in ['''', '"']) then
    Exit;
  Q := AnsiChar(S[I]);
  J := I + 1;
  while (J < Last) and (AnsiChar(S[J]) <> Q) do
  begin
    if AnsiChar(S[J]) in ['A'..'Z'] then
      Result := Result + Chr(Ord(S[J]) + 32)
    else
      Result := Result + Chr(Ord(S[J]));
    Inc(J);
  end;
end;

{ True if the prolog of the document S (before the root element, after
  the declaration, processing instructions, comments and white space) has
  a document type declaration. }
function HasDoctype(const S: TLandrixXmlUtf8): Boolean;
var
  I, N: Integer;

  function At(const T: TLandrixXmlUtf8): Boolean;
  begin
    At := Copy(S, I, Length(T)) = T;
  end;

  { I after the next T (or after the end) }
  procedure SkipPast(const T: TLandrixXmlUtf8);
  begin
    while (I <= N) and not At(T) do
      Inc(I);
    I := I + Length(T);
  end;

begin
  Result := False;
  N := Length(S);
  I := 1;
  while I <= N do
    if AnsiChar(S[I]) in [' ', #9, #10, #13] then
      Inc(I)
    else if At('<?') then
      SkipPast('?>')
    else if At('<!--') then
      SkipPast('-->')
    else
    begin
      Result := At('<!DOCTYPE');
      Exit;
    end;
end;

{ CR LF and CR become LF, as an XML parser reads line ends. }
function WithLineFeeds(const S: TLandrixXmlUtf8): TLandrixXmlUtf8;
var
  I, N: Integer;
begin
  Result := S;
  N := 0;
  I := 1;
  while I <= Length(S) do
  begin
    Inc(N);
    if S[I] = #13 then
    begin
      Result[N] := #10;
      if (I < Length(S)) and (S[I + 1] = #10) then
        Inc(I);
    end
    else
      Result[N] := S[I];
    Inc(I);
  end;
  SetLength(Result, N);
end;

{ The document that document(Href) names, relative to the one Node stands in. }
procedure TLandrixXmlSchematronCompiler.AddDocumentFile(Node: TLandrixXmlNode; const Href: TLandrixXmlUtf8);
var
  H, Path: string;
  I, N: Integer;
  IsUtf8: Boolean;
  Bytes: TLandrixXmlUtf8;
  Decl: string;
  Check: TLandrixXmlXPathTree;
begin
  H := S8(Href);
  if (H = '') or (Pos('#', H) > 0) or (Pos(':/', H) > 2) then
    Unsupported(Node, 'document(''' + H + ''') needs a plain relative file name');
  Path := Target(Node, H);
  for I := 0 to Integer(Length(FDocHrefs)) - 1 do
  begin
    if (FDocHrefs[I] = Href) and SameFileName(FDocPaths[I], Path) then
      Exit;
    if FDocHrefs[I] = Href then
      Unsupported(Node, 'document(''' + S8(Href) + ''') names two files');
    if SameFileName(FDocPaths[I], Path) then
      Unsupported(Node, 'two names for the document ' + Path);
  end;
  if (FMemory.Find(Path) = nil) and (InMemory(Node) or not FileExists(Path)) then
    Fail(Node, 'the document ' + Path + ' does not exist');
  Bytes := Content(Path, IsUtf8);
  N := Integer(Length(FDocHrefs));
  SetLength(FDocHrefs, N + 1);
  SetLength(FDocTexts, N + 1);
  SetLength(FDocShas, N + 1);
  FDocHrefs[N] := Href;
  FDocPaths.Add(Path);
  if Bytes = '' then
    FDocShas[N] := U(LandrixXmlSha256Hex(Pointer(nil)^, 0))
  else
    FDocShas[N] := U(LandrixXmlSha256Hex(Bytes[1], Length(Bytes)));
  { UTF-8 only; the line ends as an XML parser reads them }
  { compared byte by byte (a literal would be converted on Delphi 2009+) }
  if (Length(Bytes) >= 3) and (Bytes[1] = #$EF) and (Bytes[2] = #$BB) and (Bytes[3] = #$BF) then
    Delete(Bytes, 1, 3);
  Decl := DeclaredEncoding(Bytes);
  if not IsUtf8 and (Decl <> '') and (Decl <> 'utf-8') then
    Unsupported(Node, 'the document ' + Path + ' is not UTF-8');
  FDocTexts[N] := WithLineFeeds(Bytes);
  { no DTD: the reader of the rules does not read entity declarations }
  if HasDoctype(FDocTexts[N]) then
    Unsupported(Node, 'the document ' + Path + ' has a DOCTYPE, which is not supported');
  Check := TLandrixXmlXPathTree.Create;
  try
    try
      Check.LoadFromUtf8(FDocTexts[N]);
    except
      on E: ELandrixXmlError do
        Fail(Node, 'the document ' + Path + ': ' + E.Message);
    end;
  finally
    Check.Free;
  end;
end;

{ The root element of the file an sch:include names. }
function TLandrixXmlSchematronCompiler.Include(Node: TLandrixXmlNode): TLandrixXmlNode;
var
  Href, Path: string;
  I: Integer;
  Bytes: TLandrixXmlUtf8;
  IsUtf8: Boolean;
begin
  Href := S8(Attr(Node, 'href'));
  if (Href = '') or (Pos('#', Href) > 0) then
    Unsupported(Node, 'sch:include needs a plain href');
  Path := Target(Node, Href);
  for I := 0 to Integer(FIncluding.Count) - 1 do
    if SameFileName(FIncluding[I], Path) then
      Fail(Node, 'sch:include of ' + Href + ' is circular');
  if InMemory(Node) and (FMemory.Find(Path) = nil) then
    Fail(Node, 'sch:include: there is no document ' + Path + ' in memory');
  FIncluding.Add(Path);
  Bytes := Content(Path, IsUtf8);
  Result := LoadDocument(Path, Bytes, IsUtf8).Root;
end;

procedure TLandrixXmlSchematronCompiler.Walk(Node: TLandrixXmlNode);
var
  C, Inc: TLandrixXmlNode;
  L: string;
begin
  if Node.NamespaceUriUtf8 = SchNs then
  begin
    L := S8(Node.LocalNameUtf8);
    if L = 'schema' then
    begin
      C := Node.FirstChildElement;
      while C <> nil do
      begin
        Walk(C);
        C := C.NextSiblingElement;
      end;
    end
    else if L = 'include' then
    begin
      Inc := Include(Node);
      if IsSch(Inc, 'schema') then
        Unsupported(Node, 'sch:include of a whole schema is not supported');
      Walk(Inc);
      FIncluding.Delete(FIncluding.Count - 1);
    end
    else if (L = 'title') or (L = 'p') or (L = 'phase') or (L = 'active') then
      { documentation; phases are checked by CheckPhases }
    else if L = 'ns' then
      AddNamespace(Node)
    else if L = 'let' then
      AddGlobal(Node)
    else if L = 'pattern' then
      AddPattern(Node)
    else if (L = 'diagnostics') or (L = 'properties') or (L = 'extends') or (L = 'param') then
      Unsupported(Node, 'sch:' + L + ' is not supported')
    else if (L = 'group') or (L = 'library') or (L = 'rules') then
      Unsupported(Node, 'sch:' + L + ' (Schematron 2025) is not supported')
    else
      Fail(Node, 'unexpected sch:' + L);
  end
  else if Node.NamespaceUriUtf8 = XslNs then
  begin
    if IsXsl(Node, 'function') then
      AddFunction(Node)
    else
      Unsupported(Node, 'xsl:' + S8(Node.LocalNameUtf8) + ' outside a function is not supported');
  end
  else if Node.NamespaceUriUtf8 = '' then
    Fail(Node, 'element ' + S8(Node.LocalNameUtf8) + ' without namespace');
  { elements of other namespaces are documentation }
end;

procedure TLandrixXmlSchematronCompiler.AddNamespace(Node: TLandrixXmlNode);
var
  Prefix, Uri: TLandrixXmlUtf8;
  I: Integer;
begin
  Prefix := Attr(Node, 'prefix');
  Uri := Attr(Node, 'uri');
  if (Prefix = '') or not HasAttr(Node, 'uri') then
    Fail(Node, 'sch:ns needs prefix and uri');
  for I := 0 to Integer(Length(FNsPrefixes)) - 1 do
    if FNsPrefixes[I] = Prefix then
    begin
      if FNsUris[I] <> Uri then
        Fail(Node, 'the prefix ' + S8(Prefix) + ' is bound to two namespaces');
      Exit;
    end;
  AppendUtf8(FNsPrefixes, Prefix);
  AppendUtf8(FNsUris, Uri);
end;

procedure TLandrixXmlSchematronCompiler.AddGlobal(Node: TLandrixXmlNode);
var
  G: TGlobal;
  Name: TLandrixXmlUtf8;
  I: Integer;
begin
  Name := Attr(Node, 'name');
  if Name = '' then
    Fail(Node, 'a let needs a name');
  for I := 0 to Integer(FGlobals.Count) - 1 do
    if TGlobal(FGlobals[I]).Name = Name then
      Fail(Node, 'global variable $' + S8(Name) + ' is defined twice');
  if not HasAttr(Node, 'value') then
    Unsupported(Node, 'a let without value is not supported');
  if HasAttr(Node, 'as') then
    Unsupported(Node, 'a let with "as" is not supported');
  G := TGlobal.Create;
  FGlobals.Add(G);
  G.Name := Name;
  G.Value := LandrixXmlSchematronCollapse(Attr(Node, 'value'));
  G.Line := U(Where(Node));
end;

procedure TLandrixXmlSchematronCompiler.AddPattern(Node: TLandrixXmlNode);
var
  P: TPattern;

  procedure Member(C: TLandrixXmlNode);
  var
    Inc: TLandrixXmlNode;
    L: string;
  begin
    L := S8(C.LocalNameUtf8);
    if C.NamespaceUriUtf8 = SchNs then
    begin
      if L = 'let' then
        AddGlobal(C)
      else if L = 'rule' then
        P.Rules.Add(CompileRule(C))
      else if L = 'include' then
      begin
        Inc := Include(C);
        Member(Inc);
        FIncluding.Delete(FIncluding.Count - 1);
      end
      else if (L = 'title') or (L = 'p') then
        { documentation }
      else
        Fail(C, 'unexpected sch:' + L + ' in a pattern');
    end
    else if C.NamespaceUriUtf8 = XslNs then
      Unsupported(C, 'xsl:' + L + ' in a pattern is not supported')
    else if C.NamespaceUriUtf8 = '' then
      Fail(C, 'element ' + L + ' without namespace');
  end;

var
  C: TLandrixXmlNode;
begin
  if (Attr(Node, 'abstract') = 'true') or HasAttr(Node, 'is-a') then
    Unsupported(Node, 'abstract patterns are not supported (compile the preprocessed file)');
  if HasAttr(Node, 'documents') then
    Unsupported(Node, 'patterns on other documents are not supported');
  P := TPattern.Create;
  FPatterns.Add(P);
  P.Id := Attr(Node, 'id');
  C := Node.FirstChildElement;
  while C <> nil do
  begin
    Member(C);
    C := C.NextSiblingElement;
  end;
end;

function TLandrixXmlSchematronCompiler.CompileRule(Node: TLandrixXmlNode): TObject;
var
  R: TRule;

  { a child of the rule; an sch:include stands for the element it names }
  procedure Member(C: TLandrixXmlNode);
  var
    Inc: TLandrixXmlNode;
    Name: TLandrixXmlUtf8;
    I: Integer;
    L: string;
  begin
    L := S8(C.LocalNameUtf8);
    if C.NamespaceUriUtf8 = SchNs then
    begin
      if L = 'let' then
      begin
        if Attr(C, 'name') = '' then
          Fail(C, 'a let needs a name');
        if not HasAttr(C, 'value') then
          Unsupported(C, 'a let without value is not supported');
        if HasAttr(C, 'as') then
          Unsupported(C, 'a let with "as" is not supported');
        Name := Attr(C, 'name');
        for I := 0 to Integer(Length(R.LetNames)) - 1 do
          if R.LetNames[I] = Name then
            Fail(C, 'rule variable $' + S8(Name) + ' is defined twice');
        AppendUtf8(R.LetNames, Name);
        AppendUtf8(R.LetValues, LandrixXmlSchematronCollapse(Attr(C, 'value')));
      end
      else if (L = 'assert') or (L = 'report') then
        R.Checks.Add(CompileCheck(C))
      else if L = 'include' then
      begin
        Inc := Include(C);
        Member(Inc);
        FIncluding.Delete(FIncluding.Count - 1);
      end
      else if L = 'extends' then
        Unsupported(C, 'sch:extends is not supported')
      else if L <> 'p' then
        { sch:p is documentation }
        Fail(C, 'unexpected sch:' + L + ' in a rule');
    end
    else if C.NamespaceUriUtf8 = XslNs then
      Unsupported(C, 'xsl:' + L + ' in a rule is not supported')
    else if C.NamespaceUriUtf8 = '' then
      Fail(C, 'element ' + L + ' without namespace');
  end;

var
  C: TLandrixXmlNode;
begin
  if Attr(Node, 'abstract') = 'true' then
    Unsupported(Node, 'abstract rules are not supported');
  if not HasAttr(Node, 'context') then
    Fail(Node, 'a rule without context');
  if HasAttr(Node, 'subject') then
    Unsupported(Node, 'the subject of a rule is not supported');
  R := TRule.Create;
  try
    R.Context := LandrixXmlSchematronCollapse(Attr(Node, 'context'));
    R.Id := Attr(Node, 'id');
    R.Flag := Attr(Node, 'flag');
    R.Role := Attr(Node, 'role');
    R.Line := U(Where(Node));
    C := Node.FirstChildElement;
    while C <> nil do
    begin
      Member(C);
      C := C.NextSiblingElement;
    end;
  except
    R.Free;
    raise;
  end;
  Result := R;
end;

function TLandrixXmlSchematronCompiler.CompileCheck(Node: TLandrixXmlNode): TObject;
var
  Check: TCheck;
  Kind: string;
  { the static text since the last value (across emph, dir and span) }
  Text: TLandrixXmlUtf8;

  procedure AddPart(const PartKind, Value: TLandrixXmlUtf8);
  var
    P: TPart;
  begin
    P := TPart.Create;
    Check.Parts.Add(P);
    P.Kind := PartKind;
    P.Value := Value;
  end;

  { the text before a value or at the end; left out when it is only white
    space, as the XSLT processor strips it from the stylesheet SchXslt
    generates (svrl:text) }
  procedure FlushText;
  begin
    if not IsBlank(Text) then
      AddPart('text', Text);
    Text := '';
  end;

  { text, sch:name and sch:value-of; emph, dir and span add their content }
  procedure Content(E: TLandrixXmlNode);
  var
    C: TLandrixXmlNode;
    L: string;
  begin
    C := E.FirstChild;
    while C <> nil do
    begin
      if C.NodeType in [xntText, xntCData] then
        Text := Text + C.ValueUtf8
      else if C.NodeType = xntElement then
      begin
        L := S8(C.LocalNameUtf8);
        if IsSch(C, 'name') then
        begin
          FlushText;
          AddPart('name', Attr(C, 'path'));
        end
        else if IsSch(C, 'value-of') then
        begin
          FlushText;
          AddPart('value-of', LandrixXmlSchematronCollapse(Attr(C, 'select')));
        end
        else if IsSch(C, 'emph') or IsSch(C, 'dir') or IsSch(C, 'span') then
          Content(C)
        else
          Unsupported(C, L + ' inside sch:' + Kind + ' is not supported');
      end;
      C := C.NextSibling;
    end;
  end;

begin
  Kind := S8(Node.LocalNameUtf8);
  if not HasAttr(Node, 'test') then
    Fail(Node, 'sch:' + Kind + ' without test');
  if HasAttr(Node, 'diagnostics') then
    Unsupported(Node, 'diagnostics are not supported');
  if HasAttr(Node, 'properties') then
    Unsupported(Node, 'properties are not supported');
  if HasAttr(Node, 'subject') then
    Unsupported(Node, 'the subject of a check is not supported');
  Check := TCheck.Create;
  try
    Check.Kind := U(Kind);
    Check.Id := Attr(Node, 'id');
    Check.Flag := Attr(Node, 'flag');
    Check.Role := Attr(Node, 'role');
    Check.Test := LandrixXmlSchematronCollapse(Attr(Node, 'test'));
    Check.Node := Node;
    Check.Line := U(Where(Node));
    Text := '';
    Content(Node);
    FlushText;
  except
    Check.Free;
    raise;
  end;
  Result := Check;
end;

procedure TLandrixXmlSchematronCompiler.AddFunction(Node: TLandrixXmlNode);
var
  F: TFunction;
  C: TLandrixXmlNode;
  SeenOther: Boolean;
  I: Integer;
  Name: TLandrixXmlUtf8;

  { checked by CheckScopes with the names visible here }
  procedure CheckScope(Node: TLandrixXmlNode; const Expr: TLandrixXmlUtf8);
  var
    Check: TScopeCheck;
  begin
    Check := TScopeCheck.Create;
    FScopeChecks.Add(Check);
    Check.Node := Node;
    Check.Expression := Expr;
    Check.FunctionName := F.Name;
    Check.Names := Copy(F.Visible, 0, F.VisibleCount);
  end;

  procedure MakeVisible(const VName: TLandrixXmlUtf8);
  begin
    if F.VisibleCount = Length(F.Visible) then
      SetLength(F.Visible, 2 * F.VisibleCount + 4);
    F.Visible[F.VisibleCount] := VName;
    Inc(F.VisibleCount);
  end;

  { no text where XSLT would put it into the result }
  procedure CheckNoText(Owner: TLandrixXmlNode);
  var
    T: TLandrixXmlNode;
  begin
    T := Owner.FirstChild;
    while T <> nil do
    begin
      if (T.NodeType in [xntText, xntCData]) and not IsBlank(T.ValueUtf8) then
        Unsupported(Owner, 'text in ' + S8(Owner.NameUtf8) + ' is not supported');
      T := T.NextSibling;
    end;
  end;

  procedure Variable(V: TLandrixXmlNode);
  var
    FV: TFunctionVariable;
    Child: TLandrixXmlNode;
    VName, Value: TLandrixXmlUtf8;
  begin
    VName := Attr(V, 'name');
    if IndexOfUtf8(F.Names, VName) >= 0 then
      { also in two branches of an xsl:choose, where XSLT allows it }
      Unsupported(V, 'a second variable $' + S8(VName) + ' in ' + S8(F.Name) + ' is not supported');
    AppendUtf8(F.Names, VName);
    Child := V.FirstChildElement;
    if HasAttr(V, 'select') then
    begin
      if (Child <> nil) or not IsBlank(TextBelow(V)) then
        Unsupported(V, 'xsl:variable with select and content');
      Value := LandrixXmlSchematronCollapse(Attr(V, 'select'));
    end
    else if (Child <> nil) and (Child.NextSiblingElement = nil) and IsXsl(Child, 'sequence') and
      HasAttr(Child, 'select') then
    begin
      { without "as" the content would build a document node }
      if Attr(V, 'as') = '' then
        Unsupported(V, 'xsl:variable with an xsl:sequence child needs as');
      if (Child.FirstChildElement <> nil) or not IsBlank(TextBelow(Child)) then
        Unsupported(Child, 'xsl:sequence needs select and no content');
      if not IsBlank(TextBelow(V)) then
        Unsupported(V, 'xsl:variable with text around xsl:sequence');
      Value := LandrixXmlSchematronCollapse(Attr(Child, 'select'));
    end
    else if Child = nil then
    begin
      { text content: a document node with that text; atomized it is untypedAtomic }
      if IsBlank(TextBelow(V)) then
        Unsupported(V, 'xsl:variable without select and content is not supported');
      if Attr(V, 'as') <> '' then
        Unsupported(V, 'xsl:variable with text content and as is not supported');
      Value := 'xs:untypedAtomic(' + StringLiteral(TextBelow(V)) + ')';
    end
    else
    begin
      Unsupported(V, 'this form of xsl:variable is not supported');
      Value := '';
    end;
    CheckScope(V, Value);
    MakeVisible(VName);
    FV := TFunctionVariable.Create;
    F.Variables.Add(FV);
    FV.Name := VName;
    FV.AsType := Attr(V, 'as');
    FV.Value := Value;
  end;

  function Body(First: TLandrixXmlNode; Owner: TLandrixXmlNode; const What: string): TLandrixXmlUtf8; forward;

  function Choose(Ch: TLandrixXmlNode): TLandrixXmlUtf8;
  var
    W, Last: TLandrixXmlNode;
    Whens: TList;
    K: Integer;
    Test: TLandrixXmlUtf8;
  begin
    CheckNoText(Ch);
    Last := nil;
    Whens := TList.Create;
    try
      W := Ch.FirstChildElement;
      while W <> nil do
      begin
        if IsXsl(W, 'when') and (Last = nil) then
          Whens.Add(W)
        else if IsXsl(W, 'otherwise') and (Last = nil) then
          Last := W
        else
          Unsupported(Ch, 'unsupported xsl:choose');
        W := W.NextSiblingElement;
      end;
      if Whens.Count = 0 then
        Unsupported(Ch, 'unsupported xsl:choose');
      if Last <> nil then
        Result := Body(Last.FirstChildElement, Last, 'xsl:otherwise')
      else
        Result := '()';
      for K := Integer(Whens.Count) - 1 downto 0 do
      begin
        W := TLandrixXmlNode(Whens[K]);
        Test := LandrixXmlSchematronCollapse(Attr(W, 'test'));
        CheckScope(W, Test);
        Result := '(if (' + Test + ') then ' + Body(W.FirstChildElement, W, 'xsl:when') + ' else ' + Result + ')';
      end;
    finally
      Whens.Free;
    end;
  end;

  { the result expression of variables followed by one result instruction }
  function Body(First: TLandrixXmlNode; Owner: TLandrixXmlNode; const What: string): TLandrixXmlUtf8;
  var
    E: TLandrixXmlNode;
    Done: Boolean;
    Level: Integer;
  begin
    Result := '';
    Done := False;
    CheckNoText(Owner);
    { the variables of this level are visible only in it }
    Level := F.VisibleCount;
    E := First;
    while E <> nil do
    begin
      if IsXsl(E, 'variable') then
      begin
        if Done then
          Unsupported(E, 'xsl:variable after the result');
        Variable(E);
      end
      else if IsXsl(E, 'sequence') then
      begin
        if Done then
          Unsupported(E, 'more than one result instruction');
        if not HasAttr(E, 'select') or (E.FirstChildElement <> nil) or not IsBlank(TextBelow(E)) then
          Unsupported(E, 'xsl:sequence needs select and no content');
        CheckScope(E, LandrixXmlSchematronCollapse(Attr(E, 'select')));
        Result := '(' + LandrixXmlSchematronCollapse(Attr(E, 'select')) + ')';
        Done := True;
      end
      else if IsXsl(E, 'choose') then
      begin
        if Done then
          Unsupported(E, 'more than one result instruction');
        Result := Choose(E);
        Done := True;
      end
      else
        Unsupported(E, S8(E.NameUtf8) + ' is not supported in a function');
      E := E.NextSiblingElement;
    end;
    if not Done then
      Unsupported(Owner, 'no result in ' + What);
    F.VisibleCount := Level;
  end;

begin
  F := TFunction.Create;
  try
    F.Name := Attr(Node, 'name');
    F.AsType := Attr(Node, 'as');
    F.Line := U(Where(Node));
    SeenOther := False;
    C := Node.FirstChildElement;
    while (C <> nil) and IsXsl(C, 'param') do
    begin
      if HasAttr(C, 'select') or (C.FirstChildElement <> nil) or not IsBlank(TextBelow(C)) then
        Unsupported(C, 'default values of parameters are not supported');
      Name := Attr(C, 'name');
      if IndexOfUtf8(F.Names, Name) >= 0 then
        Fail(C, 'parameter $' + S8(Name) + ' is defined twice');
      AppendUtf8(F.Names, Name);
      MakeVisible(Name);
      AppendUtf8(F.ParamNames, Name);
      AppendUtf8(F.ParamTypes, Attr(C, 'as'));
      C := C.NextSiblingElement;
    end;
    { no parameter after other instructions }
    while C <> nil do
    begin
      if IsXsl(C, 'param') and SeenOther then
        Unsupported(C, 'xsl:param after other instructions');
      SeenOther := True;
      C := C.NextSiblingElement;
    end;
    C := Node.FirstChildElement;
    while (C <> nil) and IsXsl(C, 'param') do
      C := C.NextSiblingElement;
    F.Result := Body(C, Node, 'function ' + S8(F.Name));
    for I := 0 to Integer(FFunctions.Count) - 1 do
      if (TFunction(FFunctions[I]).Name = F.Name) and
        (Length(TFunction(FFunctions[I]).ParamNames) = Length(F.ParamNames)) then
        Fail(Node, 'function ' + S8(F.Name) + '#' + IntToStr(Integer(Length(F.ParamNames))) + ' is defined twice');
  except
    F.Free;
    raise;
  end;
  FFunctions.Add(F);
end;

{ SchXslt runs all patterns unless the schema names a default phase; such
  a phase must activate every pattern with a rule. A pattern without rules
  that it does not activate is dropped (no svrl:active-pattern), a let in
  it (also through sch:include) is not supported. }
procedure TLandrixXmlSchematronCompiler.CheckPhases(Main: TLandrixXmlNode);
var
  Default: TLandrixXmlUtf8;
  Active: TLandrixXmlUtf8Array;
  D, I: Integer;
  Found, C: TLandrixXmlNode;

  function FindPhase(Node: TLandrixXmlNode): TLandrixXmlNode;
  var
    C: TLandrixXmlNode;
  begin
    Result := nil;
    if IsSch(Node, 'phase') and (Attr(Node, 'id') = Default) then
    begin
      Result := Node;
      Exit;
    end;
    C := Node.FirstChildElement;
    while (C <> nil) and (Result = nil) do
    begin
      Result := FindPhase(C);
      C := C.NextSiblingElement;
    end;
  end;

  { a member of the phase (an sch:include stands for the element it names;
    documentation is not looked into) }
  procedure CheckMember(Node: TLandrixXmlNode);
  var
    Included: TLandrixXmlNode;
  begin
    { an active without pattern names none (as the reference compiler) }
    if IsSch(Node, 'active') then
    begin
      if HasAttr(Node, 'pattern') then
        AppendUtf8(Active, Attr(Node, 'pattern'));
    end
    else if IsSch(Node, 'let') then
      Unsupported(Node, 'a let in the default phase is not supported')
    else if IsSch(Node, 'include') then
    begin
      Included := Include(Node);
      CheckMember(Included);
      FIncluding.Delete(FIncluding.Count - 1);
    end;
  end;

  function IsActive(const Id: TLandrixXmlUtf8): Boolean;
  var
    K: Integer;
  begin
    Result := False;
    for K := 0 to Integer(Length(Active)) - 1 do
      if Active[K] = Id then
      begin
        Result := True;
        Exit;
      end;
  end;

begin
  Default := Attr(Main, 'defaultPhase');
  if (Default = '') or (Default = '#ALL') then
    Exit;
  Found := nil;
  D := 0;
  while (Found = nil) and (D < FDocuments.Count) do
  begin
    Found := FindPhase(TLandrixXmlDocument(FDocuments[D]).Root);
    Inc(D);
  end;
  if Found = nil then
    Fail(Main, 'the default phase ' + S8(Default) + ' is not defined');
  Active := nil;
  C := Found.FirstChildElement;
  while C <> nil do
  begin
    CheckMember(C);
    C := C.NextSiblingElement;
  end;
  for I := 0 to Integer(FPatterns.Count) - 1 do
    if (TPattern(FPatterns[I]).Rules.Count > 0) and not IsActive(TPattern(FPatterns[I]).Id) then
      Unsupported(Found, 'the default phase ' + S8(Default) + ' does not activate pattern ' +
        S8(TPattern(FPatterns[I]).Id) + '; phases are not supported');
  for I := Integer(FPatterns.Count) - 1 downto 0 do
    if not IsActive(TPattern(FPatterns[I]).Id) then
      FPatterns.Delete(I);
end;

{ Every function expression compiles with only the names visible where
  it stands (and the globals and functions): the variables lifted out of
  a choose branch are not seen outside it, as in XSLT. }
procedure TLandrixXmlSchematronCompiler.CheckScopes;
var
  I, J, K: Integer;
  Check: TScopeCheck;
  Context: TLandrixXmlXPathStaticContext;
  F: TFunction;
  Prefix, Local, Uri: TLandrixXmlUtf8;
begin
  for I := 0 to Integer(FScopeChecks.Count) - 1 do
  begin
    Check := TScopeCheck(FScopeChecks[I]);
    Context := TLandrixXmlXPathStaticContext.Create;
    Context.Profile := xppXPath31;
    try
      for J := 0 to Integer(Length(FNsPrefixes)) - 1 do
        Context.AddNamespace(FNsPrefixes[J], FNsUris[J]);
      for J := 0 to Integer(FGlobals.Count) - 1 do
        Context.DeclareVariable(TGlobal(FGlobals[J]).Name);
      for J := 0 to Integer(Length(Check.Names)) - 1 do
        Context.DeclareVariable(Check.Names[J]);
      for J := 0 to Integer(FFunctions.Count) - 1 do
      begin
        F := TFunction(FFunctions[J]);
        Prefix := '';
        Local := F.Name;
        for K := 1 to Length(F.Name) do
          if F.Name[K] = ':' then
          begin
            Prefix := Copy(F.Name, 1, K - 1);
            Local := Copy(F.Name, K + 1, MaxInt);
            Break;
          end;
        { a prefix that is not declared: the loader reports it }
        if Context.LookupNamespace(Prefix, Uri) then
          Context.DeclareFunction(Uri, Local, Integer(Length(F.ParamNames)));
      end;
      try
        TLandrixXmlXPathExpression.Create(Check.Expression, Context).Free;
      except
        on E: ELandrixXmlXPathError do
          if E.XPathCode = 'XPST0008' then
            Unsupported(Check.Node, Copy(E.Message, Length(E.XPathCode) + 3, MaxInt) + ' here in ' +
              S8(Check.FunctionName) + ' (out of its scope)')
          else
            raise ELandrixXmlXPathError.CreateXPath(E.XPathCode, 'Schematron: ' + Where(Check.Node) + ': ' +
              Copy(E.Message, Length(E.XPathCode) + 3, MaxInt));
      end;
    finally
      Context.Free;
    end;
  end;
end;

procedure TLandrixXmlSchematronCompiler.ApplyOverrides;
var
  I, P, R, K, Count: Integer;
  Check, Hit: TCheck;
  Rule: TRule;
begin
  for I := 0 to Integer(Length(FOverrideIds)) - 1 do
  begin
    Count := 0;
    Hit := nil;
    for P := 0 to Integer(FPatterns.Count) - 1 do
      for R := 0 to Integer(TPattern(FPatterns[P]).Rules.Count) - 1 do
      begin
        Rule := TRule(TPattern(FPatterns[P]).Rules[R]);
        for K := 0 to Integer(Rule.Checks.Count) - 1 do
        begin
          Check := TCheck(Rule.Checks[K]);
          if Check.Id = FOverrideIds[I] then
          begin
            Inc(Count);
            Hit := Check;
          end;
        end;
      end;
    if Count <> 1 then
      Fail(nil, 'override ' + S8(FOverrideIds[I]) + ': ' + IntToStr(Count) + ' checks have this id');
    if Hit.Test <> LandrixXmlSchematronCollapse(FOverrideOriginals[I]) then
      Fail(nil, 'override ' + S8(FOverrideIds[I]) + ': the test of the source is "' + S8(Hit.Test) +
        '", not the expected one');
    Hit.Original := Hit.Test;
    Hit.HasOriginal := True;
    Hit.Test := LandrixXmlSchematronCollapse(FOverrideTests[I]);
    { the document() calls of the replaced test are gone (those of the
      check's node come from its test), those of the new one count }
    for K := Integer(FDocCalls.Count) - 1 downto 0 do
      if TDocumentCall(FDocCalls[K]).Node = Hit.Node then
        FDocCalls.Delete(K);
    ScanDocumentCalls(Hit.Node, Hit.Test);
  end;
end;

function TLandrixXmlSchematronCompiler.Write(Main: TLandrixXmlNode; const Sha256, FileName: string):
  TLandrixXmlDocument;
var
  Doc: TLandrixXmlDocument;
  Root, E, X, T: TLandrixXmlNode;
  I, J, K, Q: Integer;
  P: TPattern;
  R: TRule;
  Check: TCheck;
  F: TFunction;
  Part: TPart;
  Title: TLandrixXmlUtf8;
begin
  Doc := TLandrixXmlDocument.Create;
  try
    Root := Doc.AddElement(RulesNs, '', 'rules');
    { format 2: with embedded documents }
    if Length(FDocHrefs) > 0 then
      Root.SetAttributeUtf8('format', '2')
    else
      Root.SetAttributeUtf8('format', '1');
    Root.SetAttributeUtf8('source', U(NameOnly(FileName)));
    Root.SetAttributeUtf8('sha256', U(Sha256));
    Title := '';
    T := Main.FirstChildElement;
    while T <> nil do
    begin
      if IsSch(T, 'title') then
      begin
        Title := LandrixXmlSchematronCollapse(TextBelow(T));
        Break;
      end;
      T := T.NextSiblingElement;
    end;
    Root.SetAttributeUtf8('title', Title);
    if FUrl <> '' then
      Root.SetAttributeUtf8('url', FUrl);
    if Attr(Main, 'schemaVersion') <> '' then
      Root.SetAttributeUtf8('schemaVersion', Attr(Main, 'schemaVersion'));
    for I := 0 to Integer(Length(FNsPrefixes)) - 1 do
    begin
      E := Root.AddElement(RulesNs, '', 'ns');
      E.SetAttributeUtf8('prefix', FNsPrefixes[I]);
      E.SetAttributeUtf8('uri', FNsUris[I]);
    end;
    for I := 0 to Integer(Length(FDocHrefs)) - 1 do
    begin
      E := Root.AddElement(RulesNs, '', 'document');
      E.SetAttributeUtf8('href', FDocHrefs[I]);
      E.SetAttributeUtf8('sha256', FDocShas[I]);
      E.AddTextUtf8(FDocTexts[I]);
    end;
    for I := 0 to Integer(FGlobals.Count) - 1 do
    begin
      E := Root.AddElement(RulesNs, '', 'let');
      E.SetAttributeUtf8('name', TGlobal(FGlobals[I]).Name);
      E.SetAttributeUtf8('value', TGlobal(FGlobals[I]).Value);
      E.SetAttributeUtf8('line', TGlobal(FGlobals[I]).Line);
    end;
    for I := 0 to Integer(FFunctions.Count) - 1 do
    begin
      F := TFunction(FFunctions[I]);
      E := Root.AddElement(RulesNs, '', 'function');
      E.SetAttributeUtf8('name', F.Name);
      E.SetAttributeUtf8('as', F.AsType);
      E.SetAttributeUtf8('line', F.Line);
      for J := 0 to Integer(Length(F.ParamNames)) - 1 do
      begin
        X := E.AddElement(RulesNs, '', 'param');
        X.SetAttributeUtf8('name', F.ParamNames[J]);
        X.SetAttributeUtf8('as', F.ParamTypes[J]);
      end;
      for J := 0 to Integer(F.Variables.Count) - 1 do
      begin
        X := E.AddElement(RulesNs, '', 'variable');
        X.SetAttributeUtf8('name', TFunctionVariable(F.Variables[J]).Name);
        X.SetAttributeUtf8('as', TFunctionVariable(F.Variables[J]).AsType);
        X.SetAttributeUtf8('value', TFunctionVariable(F.Variables[J]).Value);
      end;
      X := E.AddElement(RulesNs, '', 'result');
      X.SetAttributeUtf8('value', F.Result);
    end;
    for I := 0 to Integer(FPatterns.Count) - 1 do
    begin
      P := TPattern(FPatterns[I]);
      { a pattern without rules too: SVRL reports it as active }
      E := Root.AddElement(RulesNs, '', 'pattern');
      E.SetAttributeUtf8('id', P.Id);
      for J := 0 to Integer(P.Rules.Count) - 1 do
      begin
        R := TRule(P.Rules[J]);
        X := E.AddElement(RulesNs, '', 'rule');
        X.SetAttributeUtf8('context', R.Context);
        X.SetAttributeUtf8('id', R.Id);
        if R.Flag <> '' then
          X.SetAttributeUtf8('flag', R.Flag);
        if R.Role <> '' then
          X.SetAttributeUtf8('role', R.Role);
        X.SetAttributeUtf8('line', R.Line);
        for K := 0 to Integer(Length(R.LetNames)) - 1 do
        begin
          T := X.AddElement(RulesNs, '', 'let');
          T.SetAttributeUtf8('name', R.LetNames[K]);
          T.SetAttributeUtf8('value', R.LetValues[K]);
        end;
        for K := 0 to Integer(R.Checks.Count) - 1 do
        begin
          Check := TCheck(R.Checks[K]);
          T := X.AddElement(RulesNs, '', Check.Kind);
          T.SetAttributeUtf8('id', Check.Id);
          T.SetAttributeUtf8('flag', Check.Flag);
          T.SetAttributeUtf8('role', Check.Role);
          T.SetAttributeUtf8('test', Check.Test);
          T.SetAttributeUtf8('line', Check.Line);
          if Check.HasOriginal then
            T.SetAttributeUtf8('original', Check.Original);
          for Q := 0 to Integer(Check.Parts.Count) - 1 do
          begin
            Part := TPart(Check.Parts[Q]);
            if Part.Kind = 'text' then
              T.AddElement(RulesNs, '', 'text').AddTextUtf8(Part.Value)
            else if Part.Kind = 'name' then
              T.AddElement(RulesNs, '', 'name').SetAttributeUtf8('path', Part.Value)
            else
              T.AddElement(RulesNs, '', 'value-of').SetAttributeUtf8('select', Part.Value);
          end;
        end;
      end;
    end;
  except
    Doc.Free;
    raise;
  end;
  Result := Doc;
end;

function TLandrixXmlSchematronCompiler.CompileFile(const FileName: string): TLandrixXmlDocument;
var
  Path, QueryBinding: string;
  Main: TLandrixXmlNode;
  Bytes: TLandrixXmlUtf8;
  Sha: string;
  IsUtf8: Boolean;
begin
  Reset;
  try
    Path := Located(FileName);
    Bytes := Content(Path, IsUtf8);
    if Bytes = '' then
      Sha := LandrixXmlSha256Hex(Pointer(nil)^, 0)
    else
      Sha := LandrixXmlSha256Hex(Bytes[1], Length(Bytes));
    FIncluding.Add(Path);
    Main := LoadDocument(Path, Bytes, IsUtf8).Root;
    if not IsSch(Main, 'schema') then
      Fail(nil, 'not a Schematron schema: ' + FileName);
    QueryBinding := S8(Attr(Main, 'queryBinding'));
    if QueryBinding = '' then
      QueryBinding := 'xslt';
    if (QueryBinding <> 'xslt2') and (QueryBinding <> 'xslt3') then
      Unsupported(Main, 'queryBinding "' + QueryBinding + '" is not supported');
    Walk(Main);
    CheckScopes;
    CheckPhases(Main);
    ApplyOverrides;
    ResolveDocumentCalls;
    Result := Write(Main, Sha, Path);
  finally
    Reset;
  end;
end;

function TLandrixXmlSchematronCompiler.CompileUtf8(const Text: TLandrixXmlUtf8;
  const Name: string): TLandrixXmlDocument;
begin
  AddUtf8(Name, Text);
  Result := CompileFile(Name);
end;

function TLandrixXmlSchematronCompiler.CompileStream(Stream: TStream; const Name: string): TLandrixXmlDocument;
begin
  AddStream(Name, Stream);
  Result := CompileFile(Name);
end;

end.
