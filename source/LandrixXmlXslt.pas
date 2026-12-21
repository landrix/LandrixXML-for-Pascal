{ LandrixXml - dependency-free XML library for Delphi and Free Pascal.

  Copyright (c) 2026 Landrix Software
  Licensed under the MIT License. See the LICENSE file in the project root
  or https://opensource.org/licenses/MIT for the full license text.

  XSLT 2.0 transformations: the subset the KoSIT report and visualization
  stylesheets use, run as Saxon HE runs them (XPath in the Saxon profile
  of LandrixXmlXPathEval). Constructs outside the subset are rejected
  when the stylesheet is loaded (xecUnsupported).

  TLandrixXmlXsltStylesheet is the compiled stylesheet: loaded once,
  immutable afterwards, shareable between threads. A
  TLandrixXmlXsltTransformer runs it, one run at a time; its parameters
  stay set across runs. Names of parameters, modes and templates are
  written in Clark notation (the namespace URI in curly brackets, then
  the local name), or as an NCName for no
  namespace.

  Errors raise ELandrixXmlXsltError (an ELandrixXmlXPathError): the W3C
  code in XPathCode (XTSE.. for the stylesheet, XTDE.. for the run, or an
  XPath code such as FORG0001), the stylesheet module in ModuleUri and
  the position of the instruction in Line and Column. Code is xecXslt,
  xecXPath for an XPath expression that does not compile, and
  xecUnsupported for a construct outside the subset.

  Resources (imported modules, doc(), document(), unparsed-text()) come
  from a TLandrixXmlXsltResolver: by default files relative to the base
  URI, never the network. The default reads any file: URI a stylesheet
  names (also outside its folder); for a stylesheet that is not trusted,
  override Resolve. }

unit LandrixXmlXslt;

{$I LandrixXml.inc}

interface

uses
  SysUtils,
  Classes,
  Contnrs,
  LandrixXmlBase,
  LandrixXmlXsdTypes,
  LandrixXmlXPathTree,
  LandrixXmlXPath,
  LandrixXmlXPathEval;

type
  ELandrixXmlXsltError = class(ELandrixXmlXPathError)
  private
    FModuleUri: TLandrixXmlUtf8;
  public
    { ACode xecXslt, xecXPath or xecUnsupported; ALine 0 if unknown }
    constructor CreateXslt(ACode: TLandrixXmlErrorCode; const AXPathCode, Msg: string;
      const AModuleUri: TLandrixXmlUtf8; ALine, AColumn: Integer);
    property ModuleUri: TLandrixXmlUtf8 read FModuleUri;
  end;

  TLandrixXmlXsltResourceKind = (xrkStylesheet, xrkDocument, xrkText);

  { Where the resources of a stylesheet come from. Resolve gets the base
    URI of the referring module or node and the reference as written; it
    returns the absolute URI (the identity of the resource: one load per
    URI and run) and a stream the caller frees, or False if there is no
    such resource. The default resolves Href against BaseUri, then looks
    the URI up in the catalog (AddFile, AddUtf8), then reads a file: URI
    from disk (for unparsed-text() and the other text functions not one
    with a query); other schemes give False. Not owned by the stylesheet or
    the transformer; read-only while they use it. }
  TLandrixXmlXsltResolver = class
  private
    FUris: TLandrixXmlUtf8Array;
    FFiles: TStringList;
    FTexts: TLandrixXmlUtf8Array;
    FCount: Integer;
  public
    constructor Create;
    destructor Destroy; override;
    procedure AddFile(const Uri: TLandrixXmlUtf8; const FileName: string);
    procedure AddUtf8(const Uri, Text: TLandrixXmlUtf8);
    function Resolve(Kind: TLandrixXmlXsltResourceKind; const BaseUri, Href: TLandrixXmlUtf8;
      out Uri: TLandrixXmlUtf8; out Content: TStream): Boolean; virtual;
  end;

  { A message of xsl:message. }
  TLandrixXmlXsltMessage = class
  private
    FTextUtf8: TLandrixXmlUtf8;
    FTerminate: Boolean;
    FModuleUri: TLandrixXmlUtf8;
    FLine: Integer;
    FColumn: Integer;
  public
    constructor Create(const AText: TLandrixXmlUtf8; ATerminate: Boolean; const AModuleUri: TLandrixXmlUtf8;
      ALine, AColumn: Integer);
    { the string value of the message's content }
    property TextUtf8: TLandrixXmlUtf8 read FTextUtf8;
    property Terminate: Boolean read FTerminate;
    property ModuleUri: TLandrixXmlUtf8 read FModuleUri;
    property Line: Integer read FLine;
    property Column: Integer read FColumn;
  end;

  { A secondary result of xsl:result-document (one with an href other
    than the base output URI). Owned by the transformer; valid until its
    next run or its destruction. The library never writes it anywhere by
    itself. }
  TLandrixXmlXsltResultDocument = class
  private
    FUri: TLandrixXmlUtf8;
    FTree: TLandrixXmlXPathTree;
    FProperties: TObject;
  public
    { internal: made by the run, which hands over the tree and the
      output properties }
    constructor Create(const AUri: TLandrixXmlUtf8; ATree: TLandrixXmlXPathTree; AProperties: TObject);
    destructor Destroy; override;
    { the output property in effect (xsl:output, the format and the
      attributes of the instruction); '' if not set }
    function OutputProperty(const Name: TLandrixXmlUtf8): TLandrixXmlUtf8;
    { serialized as its output properties say, at the stream's position }
    procedure Serialize(Output: TStream);
    { serialized as UTF-8, whatever the encoding property says }
    function SerializeToUtf8: TLandrixXmlUtf8;
    procedure SaveToFile(const FileName: string);
    { the absolute URI: href resolved against the base output URI }
    property Uri: TLandrixXmlUtf8 read FUri;
    { the result as a tree with a document node (BaseUri is Uri); owned by
      this object. With the json and adaptive methods (XSLT 3.0) the
      document holds the serialization of the raw result as text (none
      if it is empty), which Serialize writes as it is }
    property Tree: TLandrixXmlXPathTree read FTree;
  end;

  TLandrixXmlXsltStylesheet = class
  private
    FCompiled: TObject;
    FStaticNames: TLandrixXmlUtf8Array;
    { 0 a string (xs:untypedAtomic), 2 an XPath expression }
    FStaticKinds: TLandrixXmlXPathIntArray;
    FStaticValues: TLandrixXmlUtf8Array;
    procedure CheckUnloaded;
    procedure SetStatic(const Name: TLandrixXmlUtf8; Kind: Integer; const Value: TLandrixXmlUtf8);
    function GetParameterCount: Integer;
    function GetParameterName(Index: Integer): TLandrixXmlUtf8;
    function GetParameterRequired(Index: Integer): Boolean;
  public
    destructor Destroy; override;
    { A stylesheet is loaded once (a second load raises xecInvalidOperation).
      The resolver is used while loading only; nil: the default. }
    procedure LoadFromFile(const FileName: string; Resolver: TLandrixXmlXsltResolver = nil);
    { the stream is read from its position, not freed }
    procedure LoadFromStream(Stream: TStream; const BaseUri: TLandrixXmlUtf8;
      Resolver: TLandrixXmlXsltResolver = nil);
    procedure LoadFromUtf8(const S, BaseUri: TLandrixXmlUtf8; Resolver: TLandrixXmlXsltResolver = nil);
    { Static parameters (xsl:param static="yes", XSLT 3.0 9.6), set before
      loading (afterwards xecInvalidOperation): their values are used
      when the stylesheet is loaded (use-when, shadow attributes, other
      static variables) and again at the start of each run; a
      transformer cannot set them (SetParameter raises
      xecInvalidArgument). Names in Clark notation; a name the
      stylesheet does not declare as a static parameter is ignored. A
      string parameter: an xs:untypedAtomic value (converted to the
      declared type as by SetParameter). }
    procedure SetStaticParameter(const Name, Value: TLandrixXmlUtf8);
    { the value of an XPath expression (Saxon profile, no focus, the
      namespaces xml, xs and fn), evaluated when the stylesheet is loaded
      and again at the start of each run }
    procedure SetStaticParameterXPath(const Name, Expression: TLandrixXmlUtf8);
    procedure ClearStaticParameters;
    { the global parameters (after import precedence, static ones too),
      Clark names }
    property ParameterCount: Integer read GetParameterCount;
    property ParameterNames[Index: Integer]: TLandrixXmlUtf8 read GetParameterName;
    property ParameterRequired[Index: Integer]: Boolean read GetParameterRequired;
    { internal: the compiled form (LandrixXmlXsltCompiler) }
    property Compiled: TObject read FCompiled;
  end;

  TLandrixXmlXsltTransformer = class
  private
    FStylesheet: TLandrixXmlXsltStylesheet;
    FParamNames: TLandrixXmlUtf8Array;
    { 0 a string (xs:untypedAtomic), 1 a tree, 2 an XPath expression }
    FParamKinds: array of Integer;
    FParamValues: TLandrixXmlUtf8Array;
    FParamTrees: array of TLandrixXmlXPathTree;
    FParamCount: Integer;
    FOutputNames: TLandrixXmlUtf8Array;
    FOutputValues: TLandrixXmlUtf8Array;
    FInitialMode: TLandrixXmlUtf8;
    FInitialTemplate: TLandrixXmlUtf8;
    FResolver: TLandrixXmlXsltResolver;
    FImplicitTimeZone: Integer;
    FClock: TLandrixXmlXsdDateTime;
    FHasClock: Boolean;
    FMaxDepth: Integer;
    FMaxTemplateDepth: Integer;
    FMaxStackBytes: Integer;
    FMessages: TObjectList;
    FBaseOutputUri: TLandrixXmlUtf8;
    FResultDocuments: TObjectList;
    FEnableAssertions: Boolean;
    procedure SetBaseOutputUri(const Value: TLandrixXmlUtf8);
    function GetResultDocumentCount: Integer;
    function GetResultDocument(Index: Integer): TLandrixXmlXsltResultDocument;
    procedure SetParam(const Name: TLandrixXmlUtf8; Kind: Integer; const Value: TLandrixXmlUtf8;
      Tree: TLandrixXmlXPathTree);
    procedure SetImplicitTimeZone(Value: Integer);
    function GetMessageCount: Integer;
    function GetMessage(Index: Integer): TLandrixXmlXsltMessage;
    procedure Run(Source, Target: TLandrixXmlXPathTree; out Output: TObject; Serialize: Boolean);
  public
    { the stylesheet is not owned and must stay loaded }
    constructor Create(Stylesheet: TLandrixXmlXsltStylesheet);
    destructor Destroy; override;
    { a string parameter: an xs:untypedAtomic value (converted to the
      declared type as Saxon's command line does) }
    procedure SetParameter(const Name, Value: TLandrixXmlUtf8);
    { a document: the tree's document node; the tree is not owned }
    procedure SetParameterTree(const Name: TLandrixXmlUtf8; Tree: TLandrixXmlXPathTree);
    { the value of an XPath expression (Saxon profile, no focus, the
      namespaces xml, xs and fn) evaluated at the start of each run }
    procedure SetParameterXPath(const Name, Expression: TLandrixXmlUtf8);
    procedure ClearParameters;
    { overrides of xsl:output (indent, method, omit-xml-declaration, ...;
      cdata-section-elements and suppress-indentation as Clark names, the
      namespace URI in braces before the local name, separated by spaces,
      as in JAXP; method json or adaptive serializes the raw result,
      item-separator only goes with them); raises for what xsl:output
      does not accept
      (xecUnsupported, and xecInvalidArgument for a name xsl:output does
      not define); a property that does not go with the method in effect
      (item-separator with a tree method) raises xecUnsupported when
      Transform or TransformToUtf8 runs }
    procedure SetOutputProperty(const Name, Value: TLandrixXmlUtf8);
    procedure ClearOutputProperties;
    { Runs the stylesheet on Source (its document node is the initial
      context, also of an InitialTemplate unless xsl:global-context-item
      says use="absent"; nil only with an InitialTemplate) and writes the principal
      result to Output at its position (UTF-8, US-ASCII or ISO-8859-1;
      another encoding raises xecUnsupported). A serialization error
      (for example a character the encoding lacks in a name) can come
      after part of the result was written: Output then holds an
      incomplete document, as with Saxon. With the json and adaptive
      methods (XSLT 3.0) the raw result (maps, arrays, atomic values,
      nodes) is serialized as fn:serialize does it. }
    procedure Transform(Source: TLandrixXmlXPathTree; Output: TStream);
    { the result serialized as UTF-8, whatever xsl:output says }
    function TransformToUtf8(Source: TLandrixXmlXPathTree): TLandrixXmlUtf8;
    { the principal result as a tree (with a document node); xsl:output
      does not matter: also with the json and adaptive methods the tree is
      built (a map or function item at its top is SENR0001) }
    procedure TransformToTree(Source, Target: TLandrixXmlXPathTree);
    { Clark names; '' = the stylesheet's default mode (the default-mode
      of the principal module, else the unnamed mode, as in Saxon) and
      applying templates to the source; '#default' names the default mode
      and '#unnamed' the unnamed mode (XSLT 3.0). An initial mode needs a
      source document unless an InitialTemplate is set (XTDE0044); in an
      xsl:package it must be the unnamed mode, the default mode or a
      public or final mode (with declared-modes="no" also a mode a
      template rule names that is not made private; XSLT 3.0 2.3.3;
      XTDE0045), and an InitialTemplate must be public or final
      (XTDE0040) }
    property InitialMode: TLandrixXmlUtf8 read FInitialMode write FInitialMode;
    property InitialTemplate: TLandrixXmlUtf8 read FInitialTemplate write FInitialTemplate;
    { doc(), document(), unparsed-text() and xsl:source-document; nil:
      the default }
    property Resolver: TLandrixXmlXsltResolver read FResolver write FResolver;
    { as TLandrixXmlXPathEvaluator }
    property ImplicitTimeZone: Integer read FImplicitTimeZone write SetImplicitTimeZone;
    procedure SetCurrentDateTime(const Value: TLandrixXmlXsdDateTime);
    procedure ClearCurrentDateTime;
    { nesting of stylesheet and XPath user functions (default 500) and of
      template calls (default 1000); deeper raises xecLimit }
    property MaxDepth: Integer read FMaxDepth write FMaxDepth;
    property MaxTemplateDepth: Integer read FMaxTemplateDepth write FMaxTemplateDepth;
    { the stack templates and functions may use, counted from the start of
      the run (default LandrixXmlDefaultMaxStackBytes: on Windows 3/4 of
      the program's stack size; 0 or less: no budget); more raises
      FOER0000 (xecLimit) instead of overflowing the stack. Set it for
      threads with a smaller stack. }
    property MaxStackBytes: Integer read FMaxStackBytes write FMaxStackBytes;
    { xsl:assert (XSLT 3.0) is evaluated (default False: it does nothing);
      a failed assertion raises XTMM9001 or its error-code }
    property EnableAssertions: Boolean read FEnableAssertions write FEnableAssertions;
    { the messages of the last run (also after XTMM9000) }
    property MessageCount: Integer read GetMessageCount;
    property Messages[Index: Integer]: TLandrixXmlXsltMessage read GetMessage;
    { what the href of xsl:result-document is resolved against: '' or an
      absolute URI (else xecInvalidArgument). With '' a relative href is a
      dynamic error (FOER0000). xsl:result-document without href, or with
      one that resolves to this URI, makes the principal result. }
    property BaseOutputUri: TLandrixXmlUtf8 read FBaseOutputUri write SetBaseOutputUri;
    { the secondary results of the last run, in the order their
      instructions were evaluated; empty after an error }
    property ResultDocumentCount: Integer read GetResultDocumentCount;
    property ResultDocuments[Index: Integer]: TLandrixXmlXsltResultDocument read GetResultDocument;
    { the result with this absolute URI, nil if there is none }
    function FindResultDocument(const Uri: TLandrixXmlUtf8): TLandrixXmlXsltResultDocument;
  end;

{ internal: a name as written (Clark notation, with an empty or no URI
  part, or an NCName) in the form
  the XSLT units keep (local for no namespace) }
function LandrixXmlXsltClark(const Name: TLandrixXmlUtf8): TLandrixXmlUtf8;
{ internal: the file name of a file: URI, '' for another URI }
function LandrixXmlXsltUriToFileName(const Uri: TLandrixXmlUtf8): string;

implementation

uses
  LandrixXmlReader,
  LandrixXmlXsltCompiler,
  LandrixXmlXsltRuntime,
  LandrixXmlXPathSerialize;

{ the byte index of Sub in S (0 if none), without a conversion to string }
function Pos8(const Sub, S: TLandrixXmlUtf8): Integer;
var
  I, J: Integer;
begin
  Result := 0;
  for I := 1 to Length(S) - Length(Sub) + 1 do
  begin
    J := 1;
    while (J <= Length(Sub)) and (S[I + J - 1] = Sub[J]) do
      Inc(J);
    if J > Length(Sub) then
    begin
      Result := I;
      Exit;
    end;
  end;
end;

{ --- ELandrixXmlXsltError ------------------------------------------------ }

constructor ELandrixXmlXsltError.CreateXslt(ACode: TLandrixXmlErrorCode; const AXPathCode, Msg: string;
  const AModuleUri: TLandrixXmlUtf8; ALine, AColumn: Integer);
var
  Where: string;
begin
  Where := '';
  if AModuleUri <> '' then
    Where := ' in ' + LandrixXmlUtf8ToString(AModuleUri);
  inherited CreateXPathAt(ACode, AXPathCode, Msg + Where, ALine, AColumn);
  FModuleUri := AModuleUri;
end;

{ --- names and URIs ------------------------------------------------------- }

function LandrixXmlXsltClark(const Name: TLandrixXmlUtf8): TLandrixXmlUtf8;
var
  I: Integer;
begin
  Result := Name;
  if (Name = '') or (Name[1] <> '{') then
    Exit;
  I := Pos8('}', Name);
  if I = 2 then
    Result := Copy(Name, 3, Length(Name) - 2);
end;

function HexValue(C: AnsiChar): Integer;
begin
  case C of
    '0'..'9': Result := Ord(C) - Ord('0');
    'a'..'f': Result := Ord(C) - Ord('a') + 10;
    'A'..'F': Result := Ord(C) - Ord('A') + 10;
  else
    Result := -1;
  end;
end;

function LandrixXmlXsltUriToFileName(const Uri: TLandrixXmlUtf8): string;
var
  Path, Decoded: TLandrixXmlUtf8;
  I, N: Integer;
begin
  Result := '';
  if LowerCase(Copy(LandrixXmlUtf8ToString(Uri), 1, 5)) <> 'file:' then
    Exit;
  Path := Copy(Uri, 6, Length(Uri) - 5);
  { file:///D:/x, file://localhost/x and file:/D:/x. Another host
    (file://server/share/x, RFC 8089: a file on that machine) is no file:
    dropping the host would open another local file, and a UNC path would
    let a URI taken from a document make Windows connect to that host. A
    resolver of the application can still map such URIs. }
  if Copy(Path, 1, 2) = '//' then
  begin
    Delete(Path, 1, 2);
    I := Pos8('/', Path);
    if I = 0 then
      Exit;
    if (I > 1) and (LowerCase(LandrixXmlUtf8ToString(Copy(Path, 1, I - 1))) <> 'localhost') then
      Exit;
    Delete(Path, 1, I - 1);
  end;
  I := Pos8('#', Path);
  if I > 0 then
    Path := Copy(Path, 1, I - 1);
  I := Pos8('?', Path);
  if I > 0 then
    Path := Copy(Path, 1, I - 1);
  Decoded := '';
  SetLength(Decoded, Length(Path));
  N := 0;
  I := 1;
  while I <= Length(Path) do
  begin
    Inc(N);
    if (Path[I] = '%') and (I + 2 <= Length(Path)) and (HexValue(Path[I + 1]) >= 0) and
      (HexValue(Path[I + 2]) >= 0) then
    begin
      Decoded[N] := AnsiChar(HexValue(Path[I + 1]) * 16 + HexValue(Path[I + 2]));
      Inc(I, 3);
    end
    else
    begin
      Decoded[N] := Path[I];
      Inc(I);
    end;
  end;
  SetLength(Decoded, N);
  {$IFDEF MSWINDOWS}
  { /D:/x is D:/x }
  if (Length(Decoded) >= 3) and (Decoded[1] = '/') and (Decoded[3] = ':') then
    Delete(Decoded, 1, 1);
  for I := 1 to Length(Decoded) do
    if Decoded[I] = '/' then
      Decoded[I] := '\';
  {$ENDIF}
  Result := LandrixXmlUtf8ToString(Decoded);
end;

{ --- TLandrixXmlXsltResolver ---------------------------------------------- }

constructor TLandrixXmlXsltResolver.Create;
begin
  inherited Create;
  FFiles := TXsltStringList.Create;
end;

destructor TLandrixXmlXsltResolver.Destroy;
begin
  FFiles.Free;
  inherited Destroy;
end;

procedure TLandrixXmlXsltResolver.AddFile(const Uri: TLandrixXmlUtf8; const FileName: string);
begin
  if FCount = Length(FUris) then
  begin
    SetLength(FUris, 2 * FCount + 4);
    SetLength(FTexts, 2 * FCount + 4);
  end;
  FUris[FCount] := Uri;
  FTexts[FCount] := '';
  FFiles.Add(FileName);
  Inc(FCount);
end;

procedure TLandrixXmlXsltResolver.AddUtf8(const Uri, Text: TLandrixXmlUtf8);
begin
  if FCount = Length(FUris) then
  begin
    SetLength(FUris, 2 * FCount + 4);
    SetLength(FTexts, 2 * FCount + 4);
  end;
  FUris[FCount] := Uri;
  FTexts[FCount] := Text;
  { no file: the text }
  FFiles.Add('');
  Inc(FCount);
end;

function TLandrixXmlXsltResolver.Resolve(Kind: TLandrixXmlXsltResourceKind; const BaseUri, Href: TLandrixXmlUtf8;
  out Uri: TLandrixXmlUtf8; out Content: TStream): Boolean;
var
  I: Integer;
  FileName: string;
  M: TMemoryStream;
begin
  Result := False;
  Content := nil;
  Uri := '';
  { an empty reference to a stylesheet module is the module itself }
  if (Kind = xrkStylesheet) and (Href = '') then
    Exit;
  if BaseUri <> '' then
    Uri := LandrixXmlXPathResolveUri(Href, BaseUri)
  else
    Uri := Href;
  for I := FCount - 1 downto 0 do
    if (FUris[I] = Uri) or (FUris[I] = Href) then
    begin
      if FFiles[I] = '' then
      begin
        M := TMemoryStream.Create;
        if FTexts[I] <> '' then
          M.WriteBuffer(PAnsiChar(FTexts[I])^, Length(FTexts[I]));
        M.Position := 0;
        Content := M;
      end
      else
        Content := TFileStream.Create(FFiles[I], fmOpenRead or fmShareDenyWrite);
      Result := True;
      Exit;
    end;
  { a query names no file of a text resource (the catalog may have one) }
  if (Kind = xrkText) and (Pos8('?', Uri) > 0) then
    Exit;
  FileName := LandrixXmlXsltUriToFileName(Uri);
  if (FileName = '') or not FileExists(FileName) then
    Exit;
  Content := TFileStream.Create(FileName, fmOpenRead or fmShareDenyWrite);
  Result := True;
end;

{ --- TLandrixXmlXsltMessage ------------------------------------------------ }

constructor TLandrixXmlXsltMessage.Create(const AText: TLandrixXmlUtf8; ATerminate: Boolean;
  const AModuleUri: TLandrixXmlUtf8; ALine, AColumn: Integer);
begin
  inherited Create;
  FTextUtf8 := AText;
  FTerminate := ATerminate;
  FModuleUri := AModuleUri;
  FLine := ALine;
  FColumn := AColumn;
end;

{ --- TLandrixXmlXsltStylesheet --------------------------------------------- }

destructor TLandrixXmlXsltStylesheet.Destroy;
begin
  FCompiled.Free;
  inherited Destroy;
end;

procedure TLandrixXmlXsltStylesheet.CheckUnloaded;
begin
  if FCompiled <> nil then
    raise ELandrixXmlError.CreateCode(xecInvalidOperation, 'XSLT: the stylesheet is already loaded');
end;

procedure TLandrixXmlXsltStylesheet.LoadFromFile(const FileName: string; Resolver: TLandrixXmlXsltResolver);
var
  Tree: TLandrixXmlXPathTree;
begin
  CheckUnloaded;
  Tree := TLandrixXmlXPathTree.Create;
  try
    Tree.LoadFromFile(FileName);
    FCompiled := XsltCompile(Tree, Tree.BaseUri, Resolver, FStaticNames, FStaticKinds, FStaticValues);
  finally
    Tree.Free;
  end;
end;

procedure TLandrixXmlXsltStylesheet.LoadFromStream(Stream: TStream; const BaseUri: TLandrixXmlUtf8;
  Resolver: TLandrixXmlXsltResolver);
var
  Tree: TLandrixXmlXPathTree;
  Reader: TLandrixXmlReader;
begin
  CheckUnloaded;
  Tree := TLandrixXmlXPathTree.Create;
  Reader := TLandrixXmlReader.Create;
  try
    Reader.LoadFromStream(Stream);
    Tree.LoadFromReader(Reader);
    Tree.BaseUri := BaseUri;
    FCompiled := XsltCompile(Tree, BaseUri, Resolver, FStaticNames, FStaticKinds, FStaticValues);
  finally
    Reader.Free;
    Tree.Free;
  end;
end;

procedure TLandrixXmlXsltStylesheet.LoadFromUtf8(const S, BaseUri: TLandrixXmlUtf8;
  Resolver: TLandrixXmlXsltResolver);
var
  Tree: TLandrixXmlXPathTree;
begin
  CheckUnloaded;
  Tree := TLandrixXmlXPathTree.Create;
  try
    Tree.LoadFromUtf8(S);
    Tree.BaseUri := BaseUri;
    FCompiled := XsltCompile(Tree, BaseUri, Resolver, FStaticNames, FStaticKinds, FStaticValues);
  finally
    Tree.Free;
  end;
end;

procedure TLandrixXmlXsltStylesheet.SetStatic(const Name: TLandrixXmlUtf8; Kind: Integer;
  const Value: TLandrixXmlUtf8);
var
  I: Integer;
  N: TLandrixXmlUtf8;
begin
  CheckUnloaded;
  N := LandrixXmlXsltClark(Name);
  if N = '' then
    raise ELandrixXmlError.CreateCode(xecInvalidArgument, 'XSLT: a parameter needs a name');
  I := 0;
  while (I < Integer(Length(FStaticNames))) and (FStaticNames[I] <> N) do
    Inc(I);
  if I = Integer(Length(FStaticNames)) then
  begin
    SetLength(FStaticNames, I + 1);
    SetLength(FStaticKinds, I + 1);
    SetLength(FStaticValues, I + 1);
  end;
  FStaticNames[I] := N;
  FStaticKinds[I] := Kind;
  FStaticValues[I] := Value;
end;

procedure TLandrixXmlXsltStylesheet.SetStaticParameter(const Name, Value: TLandrixXmlUtf8);
begin
  SetStatic(Name, 0, Value);
end;

procedure TLandrixXmlXsltStylesheet.SetStaticParameterXPath(const Name, Expression: TLandrixXmlUtf8);
begin
  SetStatic(Name, 2, Expression);
end;

procedure TLandrixXmlXsltStylesheet.ClearStaticParameters;
begin
  CheckUnloaded;
  FStaticNames := nil;
  FStaticKinds := nil;
  FStaticValues := nil;
end;

function TLandrixXmlXsltStylesheet.GetParameterCount: Integer;
begin
  Result := 0;
  if FCompiled <> nil then
    Result := XsltParameterCount(FCompiled);
end;

function TLandrixXmlXsltStylesheet.GetParameterName(Index: Integer): TLandrixXmlUtf8;
begin
  Result := XsltParameterName(FCompiled, Index);
end;

function TLandrixXmlXsltStylesheet.GetParameterRequired(Index: Integer): Boolean;
begin
  Result := XsltParameterRequired(FCompiled, Index);
end;

{ --- TLandrixXmlXsltResultDocument ----------------------------------------- }

constructor TLandrixXmlXsltResultDocument.Create(const AUri: TLandrixXmlUtf8; ATree: TLandrixXmlXPathTree;
  AProperties: TObject);
begin
  inherited Create;
  FUri := AUri;
  FTree := ATree;
  FProperties := AProperties;
end;

destructor TLandrixXmlXsltResultDocument.Destroy;
begin
  FProperties.Free;
  FTree.Free;
  inherited Destroy;
end;

function TLandrixXmlXsltResultDocument.OutputProperty(const Name: TLandrixXmlUtf8): TLandrixXmlUtf8;
begin
  Result := TXPathOutputProperties(FProperties).Value(Name, '');
end;

procedure TLandrixXmlXsltResultDocument.Serialize(Output: TStream);
begin
  XPathSerialize(FTree, TXPathOutputProperties(FProperties), Output, False);
end;

function TLandrixXmlXsltResultDocument.SerializeToUtf8: TLandrixXmlUtf8;
begin
  Result := XPathSerializeToBytes(FTree, TXPathOutputProperties(FProperties), True);
end;

procedure TLandrixXmlXsltResultDocument.SaveToFile(const FileName: string);
var
  F: TFileStream;
begin
  F := TFileStream.Create(FileName, fmCreate);
  try
    Serialize(F);
  finally
    F.Free;
  end;
end;

{ --- TLandrixXmlXsltTransformer -------------------------------------------- }

constructor TLandrixXmlXsltTransformer.Create(Stylesheet: TLandrixXmlXsltStylesheet);
begin
  inherited Create;
  if (Stylesheet = nil) or (Stylesheet.Compiled = nil) then
    raise ELandrixXmlError.CreateCode(xecInvalidArgument, 'XSLT: the transformer needs a loaded stylesheet');
  FStylesheet := Stylesheet;
  FMessages := TObjectList.Create;
  FResultDocuments := TObjectList.Create;
  FMaxDepth := 500;
  FMaxTemplateDepth := 1000;
  FMaxStackBytes := LandrixXmlDefaultMaxStackBytes;
end;

destructor TLandrixXmlXsltTransformer.Destroy;
begin
  FResultDocuments.Free;
  FMessages.Free;
  inherited Destroy;
end;

procedure TLandrixXmlXsltTransformer.SetBaseOutputUri(const Value: TLandrixXmlUtf8);
begin
  if (Value <> '') and not XsltHasUriScheme(Value) then
    raise ELandrixXmlError.CreateCode(xecInvalidArgument, 'XSLT: the base output URI must be absolute');
  FBaseOutputUri := Value;
end;

function TLandrixXmlXsltTransformer.GetResultDocumentCount: Integer;
begin
  Result := Integer(FResultDocuments.Count);
end;

function TLandrixXmlXsltTransformer.GetResultDocument(Index: Integer): TLandrixXmlXsltResultDocument;
begin
  Result := TLandrixXmlXsltResultDocument(FResultDocuments[Index]);
end;

function TLandrixXmlXsltTransformer.FindResultDocument(const Uri: TLandrixXmlUtf8): TLandrixXmlXsltResultDocument;
var
  I: Integer;
begin
  for I := 0 to Integer(FResultDocuments.Count) - 1 do
  begin
    Result := TLandrixXmlXsltResultDocument(FResultDocuments[I]);
    if Result.Uri = Uri then
      Exit;
  end;
  Result := nil;
end;

procedure TLandrixXmlXsltTransformer.SetParam(const Name: TLandrixXmlUtf8; Kind: Integer;
  const Value: TLandrixXmlUtf8; Tree: TLandrixXmlXPathTree);
var
  I: Integer;
  N: TLandrixXmlUtf8;
begin
  N := LandrixXmlXsltClark(Name);
  if N = '' then
    raise ELandrixXmlError.CreateCode(xecInvalidArgument, 'XSLT: a parameter needs a name');
  if (FStylesheet.Compiled <> nil) and XsltIsStaticParameter(FStylesheet.Compiled, N) then
    raise ELandrixXmlError.CreateCode(xecInvalidArgument, 'XSLT: ' + LandrixXmlUtf8ToString(N) +
      ' is a static parameter (TLandrixXmlXsltStylesheet.SetStaticParameter)');
  I := 0;
  while (I < FParamCount) and (FParamNames[I] <> N) do
    Inc(I);
  if I = FParamCount then
  begin
    if FParamCount = Length(FParamNames) then
    begin
      SetLength(FParamNames, 2 * FParamCount + 4);
      SetLength(FParamKinds, 2 * FParamCount + 4);
      SetLength(FParamValues, 2 * FParamCount + 4);
      SetLength(FParamTrees, 2 * FParamCount + 4);
    end;
    Inc(FParamCount);
  end;
  FParamNames[I] := N;
  FParamKinds[I] := Kind;
  FParamValues[I] := Value;
  FParamTrees[I] := Tree;
end;

procedure TLandrixXmlXsltTransformer.SetParameter(const Name, Value: TLandrixXmlUtf8);
begin
  SetParam(Name, 0, Value, nil);
end;

procedure TLandrixXmlXsltTransformer.SetParameterTree(const Name: TLandrixXmlUtf8; Tree: TLandrixXmlXPathTree);
begin
  if (Tree = nil) or (Tree.Kind[0] <> xnkDocument) then
    raise ELandrixXmlError.CreateCode(xecInvalidArgument, 'XSLT: a parameter tree needs a document node');
  SetParam(Name, 1, '', Tree);
end;

procedure TLandrixXmlXsltTransformer.SetParameterXPath(const Name, Expression: TLandrixXmlUtf8);
begin
  SetParam(Name, 2, Expression, nil);
end;

procedure TLandrixXmlXsltTransformer.ClearParameters;
begin
  FParamNames := nil;
  FParamKinds := nil;
  FParamValues := nil;
  FParamTrees := nil;
  FParamCount := 0;
end;

procedure TLandrixXmlXsltTransformer.SetOutputProperty(const Name, Value: TLandrixXmlUtf8);
var
  I: Integer;
begin
  { the element names as Clark names }
  if ((Name = 'cdata-section-elements') or (Name = 'suppress-indentation')) and not XPathClarkNamesOk(Value) then
    raise ELandrixXmlError.CreateCode(xecInvalidArgument, 'SetOutputProperty: ' + LandrixXmlUtf8ToString(Name) +
      '="' + LandrixXmlUtf8ToString(Value) + '" is not a list of Clark names');
  { the checks of xsl:output }
  case XsltOutputPropertyStatus(Name, Value) of
    xosUnsupported:
      raise ELandrixXmlXsltError.CreateXslt(xecUnsupported, 'FOER0000', 'the output property ' +
        LandrixXmlUtf8ToString(Name) + '="' + LandrixXmlUtf8ToString(Value) + '" is not supported', '', 0, 0);
    xosUnknown:
      raise ELandrixXmlError.CreateCode(xecInvalidArgument, 'SetOutputProperty: no output property ' +
        LandrixXmlUtf8ToString(Name));
    xosInvalid:
      raise ELandrixXmlError.CreateCode(xecInvalidArgument, 'SetOutputProperty: ' + LandrixXmlUtf8ToString(Name) +
        '="' + LandrixXmlUtf8ToString(Value) + '" is not a valid value');
  else
    { supported }
  end;
  for I := 0 to Integer(Length(FOutputNames)) - 1 do
    if FOutputNames[I] = Name then
    begin
      FOutputValues[I] := Value;
      Exit;
    end;
  I := Integer(Length(FOutputNames));
  SetLength(FOutputNames, I + 1);
  SetLength(FOutputValues, I + 1);
  FOutputNames[I] := Name;
  FOutputValues[I] := Value;
end;

procedure TLandrixXmlXsltTransformer.ClearOutputProperties;
begin
  FOutputNames := nil;
  FOutputValues := nil;
end;

procedure TLandrixXmlXsltTransformer.SetImplicitTimeZone(Value: Integer);
begin
  if (Value < -840) or (Value > 840) then
    raise ELandrixXmlError.CreateCode(xecInvalidArgument, 'ImplicitTimeZone must be between -840 and 840 minutes');
  FImplicitTimeZone := Value;
end;

procedure TLandrixXmlXsltTransformer.SetCurrentDateTime(const Value: TLandrixXmlXsdDateTime);
begin
  FClock := Value;
  FHasClock := True;
end;

procedure TLandrixXmlXsltTransformer.ClearCurrentDateTime;
begin
  FHasClock := False;
end;

function TLandrixXmlXsltTransformer.GetMessageCount: Integer;
begin
  Result := Integer(FMessages.Count);
end;

function TLandrixXmlXsltTransformer.GetMessage(Index: Integer): TLandrixXmlXsltMessage;
begin
  Result := TLandrixXmlXsltMessage(FMessages[Index]);
end;

{ XsltRun; an XPath error outside an instruction (the value of a
  parameter, a limit there) is an XSLT error with the same codes (a
  parameter that does not compile stays xecXPath, as before) }
procedure RunAsXslt(Compiled: TObject; Settings: TXsltRunSettings; Source, Target: TLandrixXmlXPathTree);
begin
  try
    XsltRun(Compiled, Settings, Source, Target);
  except
    on E: ELandrixXmlXPathError do
      if E is ELandrixXmlXsltError then
        raise
      else
        raise ELandrixXmlXsltError.CreateXslt(E.Code, E.XPathCode,
          Copy(E.Message, Length(E.XPathCode) + 3, MaxInt), '', 0, 0);
  end;
end;

{ One run into Target; Output: the output properties in effect (a
  TXPathOutputProperties the caller frees). Serialize: the caller
  serializes Target with them (the json and adaptive methods then give
  Target as the text of their serialization) }
procedure TLandrixXmlXsltTransformer.Run(Source, Target: TLandrixXmlXPathTree; out Output: TObject;
  Serialize: Boolean);
var
  Settings: TXsltRunSettings;
  I: Integer;
  Props, Given: TXPathOutputProperties;
begin
  Output := nil;
  FMessages.Clear;
  FResultDocuments.Clear;
  Given := nil;
  if Serialize then
  begin
    { the output properties of xsl:output with those of the transformer }
    Given := XsltOutputProperties(FStylesheet.Compiled);
    for I := 0 to Integer(Length(FOutputNames)) - 1 do
      Given.SetValue(FOutputNames[I], FOutputValues[I]);
  end;
  Settings := TXsltRunSettings.Create;
  try
    Settings.OutputProps := Given;
    Settings.OutputNames := FOutputNames;
    Settings.OutputValues := FOutputValues;
    for I := 0 to FParamCount - 1 do
      Settings.AddParameter(FParamNames[I], FParamKinds[I], FParamValues[I], FParamTrees[I]);
    Settings.InitialMode := LandrixXmlXsltClark(FInitialMode);
    Settings.InitialTemplate := LandrixXmlXsltClark(FInitialTemplate);
    Settings.Resolver := FResolver;
    Settings.ImplicitTimeZone := FImplicitTimeZone;
    Settings.HasClock := FHasClock;
    Settings.Clock := FClock;
    Settings.MaxDepth := FMaxDepth;
    Settings.MaxTemplateDepth := FMaxTemplateDepth;
    Settings.MaxStackBytes := FMaxStackBytes;
    Settings.EnableAssertions := FEnableAssertions;
    Settings.Messages := FMessages;
    Settings.BaseOutputUri := FBaseOutputUri;
    Settings.ResultDocuments := FResultDocuments;
    Settings.PrincipalRaw := TXPathOutputProperties.Create;
    RunAsXslt(FStylesheet.Compiled, Settings, Source, Target);
    { the properties of an xsl:result-document that made the principal
      result (with its raw parts), else those of xsl:output }
    Props := TXPathOutputProperties(Settings.PrincipalProperties);
    Settings.PrincipalProperties := nil;
    if Props = nil then
    begin
      if Given <> nil then
      begin
        Props := Given;
        Given := nil;
      end
      else
        Props := XsltOutputProperties(FStylesheet.Compiled);
      Props.TakeRaw(TXPathOutputProperties(Settings.PrincipalRaw));
    end;
  finally
    Given.Free;
    TXPathOutputProperties(Settings.PrincipalProperties).Free;
    Settings.PrincipalRaw.Free;
    Settings.Free;
  end;
  for I := 0 to Integer(Length(FOutputNames)) - 1 do
    Props.SetValue(FOutputNames[I], FOutputValues[I]);
  Output := Props;
end;

procedure TLandrixXmlXsltTransformer.TransformToTree(Source, Target: TLandrixXmlXPathTree);
var
  Props: TObject;
begin
  if Target = nil then
    raise ELandrixXmlError.CreateCode(xecInvalidArgument, 'XSLT: TransformToTree needs a target tree');
  Run(Source, Target, Props, False);
  Props.Free;
end;

procedure TLandrixXmlXsltTransformer.Transform(Source: TLandrixXmlXPathTree; Output: TStream);
var
  Target: TLandrixXmlXPathTree;
  Props: TObject;
begin
  Target := TLandrixXmlXPathTree.Create;
  Props := nil;
  try
    Run(Source, Target, Props, True);
    try
      XPathSerialize(Target, TXPathOutputProperties(Props), Output, False);
    except
      { no results after an error }
      FResultDocuments.Clear;
      raise;
    end;
  finally
    Props.Free;
    Target.Free;
  end;
end;

function TLandrixXmlXsltTransformer.TransformToUtf8(Source: TLandrixXmlXPathTree): TLandrixXmlUtf8;
var
  Target: TLandrixXmlXPathTree;
  Props: TObject;
begin
  Result := '';
  Target := TLandrixXmlXPathTree.Create;
  Props := nil;
  try
    Run(Source, Target, Props, True);
    try
      Result := XPathSerializeToBytes(Target, TXPathOutputProperties(Props), True);
    except
      { no results after an error }
      FResultDocuments.Clear;
      raise;
    end;
  finally
    Props.Free;
    Target.Free;
  end;
end;

end.
