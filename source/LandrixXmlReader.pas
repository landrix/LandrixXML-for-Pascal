{ LandrixXml - dependency-free XML library for Delphi and Free Pascal.

  Copyright (c) 2026 Landrix Software
  Licensed under the MIT License. See the LICENSE file in the project root
  or https://opensource.org/licenses/MIT for the full license text.

  Pull reader for well-formed XML 1.0 with namespaces.

  Usage:
    Reader := TLandrixXmlReader.Create;
    try
      Reader.LoadFromFile('invoice.xml');
      while Reader.Read do
        case Reader.TokenType of
          xttStartElement: ... Reader.LocalNameUtf8, Reader.NamespaceUriUtf8,
                               Reader.AttributeCount, Reader.AttributeValueUtf8(I)
          xttText:         ... Reader.ValueUtf8
          xttEndElement:   ...
        end;
    finally
      Reader.Free;
    end;

  Rules (see PLAN.md decision log):
  - Every element yields xttStartElement and xttEndElement, also <x/>
    (IsEmptyElement is informative). The root element has depth 0.
  - Text is coalesced across entity and character references. CDATA
    sections are separate tokens. Whitespace-only text is reported with
    IsWhitespace = True (a run containing a reference never counts as
    whitespace). Whitespace outside the root element is not reported.
  - Line ends are normalized to LF everywhere. Attribute values are
    normalized (TAB, CR, LF become a space; character references are kept).
  - Namespaces are always processed. xmlns attributes are reported as
    attributes in the namespace http://www.w3.org/2000/xmlns/.
  - A DOCTYPE is skipped and reported as xttDocumentType; entities declared
    in it are NOT expanded, references to them are errors.
  - Spans (TLandrixXmlSpan) point into internal memory and are valid until
    the next Read, Skip or load. Use the ...Utf8, ...W or native accessors
    for copies.
  - After an error the reader is dead: Read raises xecInvalidOperation.
    Exceptions: API misuse (xecInvalidOperation) and xecUnexpectedElement
    from ReadElementText; the document is not at fault there.
    Stopping early leaves the rest of the document unchecked. }

unit LandrixXmlReader;

{$I LandrixXml.inc}

interface

uses
  SysUtils,
  Classes,
  LandrixXmlBase,
  LandrixXmlEncoding;

{$IFDEF FPC}
  { again below the uses clause: FPC 3.2.4 on aarch64-darwin reported note
    6058 for the Move calls below although LandrixXml.inc switches it off
    (seen in the Mac build of a program that uses this unit first) }
  {$WARN 6058 OFF}
{$ENDIF}

const
  LandrixXmlDefaultMaxDepth = 256;

type
  { Append-only: never reorder or remove values. }
  TLandrixXmlTokenType = (
    xttNone,
    xttStartElement,
    xttEndElement,
    xttText,
    xttCData,
    xttComment,
    xttProcessingInstruction,
    xttDocumentType,
    xttEndOfDocument
  );

  { Zero-copy view of UTF-8 bytes. Not #0-terminated. }
  TLandrixXmlSpan = record
    P: PAnsiChar;
    Len: Integer;
  end;

  TLandrixXmlReader = class;

  { Push adapter: override the methods you need and pass the handler to
    TLandrixXmlReader.Run. The reader is positioned on the token. }
  TLandrixXmlHandler = class
  public
    procedure StartElement(Reader: TLandrixXmlReader); virtual;
    procedure EndElement(Reader: TLandrixXmlReader); virtual;
    procedure Text(Reader: TLandrixXmlReader); virtual;
    procedure CData(Reader: TLandrixXmlReader); virtual;
    procedure Comment(Reader: TLandrixXmlReader); virtual;
    procedure ProcessingInstruction(Reader: TLandrixXmlReader); virtual;
    procedure DocumentType(Reader: TLandrixXmlReader); virtual;
    procedure EndDocument(Reader: TLandrixXmlReader); virtual;
  end;

  { Internal bookkeeping records (public only because class fields need
    them). }
  TLandrixXmlReaderAttr = record
    NameP: PAnsiChar;
    NameLen: Integer;
    ColonPos: Integer;
    ValueP: PAnsiChar;
    ValueLen: Integer;
    ValueOfs: Integer; { offset in the scratch buffer, -1 = in the input }
    NsP: PAnsiChar;
    NsLen: Integer;
    { the salted hash of the namespace URI (prefixed attributes) }
    NsHash: Cardinal;
    { the hash of the name in the duplicate check }
    Hash: Cardinal;
    { the binding NsP belongs to (-1: none, or the fixed xmlns namespace) }
    NsBinding: Integer;
    IsNsDecl: Boolean;
  end;

  TLandrixXmlReaderElement = record
    NameP: PAnsiChar;
    NameLen: Integer;
    ColonPos: Integer;
    NsP: PAnsiChar;
    NsLen: Integer;
    NsBinding: Integer;
    BindingTop: Integer;
  end;

  TLandrixXmlReaderBinding = record
    PrefixP: PAnsiChar;
    PrefixLen: Integer;
    Uri: TLandrixXmlUtf8;
    { salted hashes of the prefix and the URI; the next older binding in
      the same bucket of the prefix table (-1 = none) }
    Hash: Cardinal;
    UriHash: Cardinal;
    Next: Integer;
  end;

  { The namespaces given with AddFallbackNamespace: internal, shared by
    the reader and the DOM document (public only because class fields need
    it). }
  TLandrixXmlFallbackNamespaces = class
  private
    FPrefixes: array of TLandrixXmlUtf8;
    FUris: array of TLandrixXmlUtf8;
  public
    procedure Add(const Prefix, NamespaceUri: TLandrixXmlUtf8);
    procedure Clear;
    function Count: Integer;
    function Prefix(Index: Integer): TLandrixXmlUtf8;
    function NamespaceUri(Index: Integer): TLandrixXmlUtf8;
  end;

  TLandrixXmlReader = class
  private
    FInput: TLandrixXmlInput;
    FScratch: TLandrixXmlBuffer;
    FBase: PAnsiChar;
    FEnd: PAnsiChar;
    FCur: PAnsiChar;
    FState: Integer;
    FMaxDepth: Integer;
    FToken: TLandrixXmlTokenType;
    FTokenStart: PAnsiChar;
    FDepth: Integer;
    FIsEmpty: Boolean;
    FIsWhitespace: Boolean;
    FNameP: PAnsiChar;
    FNameLen: Integer;
    FColonPos: Integer;
    FNsP: PAnsiChar;
    FNsLen: Integer;
    FNsBinding: Integer;
    FValueP: PAnsiChar;
    FValueLen: Integer;
    FValueOfs: Integer;
    FAttrs: array of TLandrixXmlReaderAttr;
    FAttrCount: Integer;
    FElems: array of TLandrixXmlReaderElement;
    FElemCount: Integer;
    FBindings: array of TLandrixXmlReaderBinding;
    FBindingCount: Integer;
    { the newest binding per bucket of prefix hashes (-1 = none); a bucket
      chains its bindings from the newest, so the first match is the
      innermost binding and popping restores the outer one }
    FPrefixHeads: array of Integer;
    { given with AddFallbackNamespace }
    FFallbacks: TLandrixXmlFallbackNamespaces;
    { those of the loaded document are the bindings 1 .. Length(FFallbackUsed)
      below the root element; the prefixes are kept here for PrefixP }
    FFallbackPrefixes: array of TLandrixXmlUtf8;
    FFallbackUsed: array of Boolean;
    FAutoDeclare: Boolean;
    { the names of the declarations AutoDeclareNamespaces added to the
      current start tag (FAttrs points to them) }
    FAutoNames: array of TLandrixXmlUtf8;
    FAutoCount: Integer;
    { every namespace URI of the document once (salted hash, open
      addressing, -1 = free): bindings with the same URI share one
      string, so consumers can tell a URI by its pointer }
    FUris: array of TLandrixXmlUtf8;
    FUriHashes: array of Cardinal;
    FUriCount: Integer;
    FUriSlots: array of Integer;
    FHashTable: array of Integer;
    FPendingEnd: Boolean;
    FPendingPop: Boolean;
    FHasDocType: Boolean;
    FVersion: TLandrixXmlUtf8;
    FStandalone: TLandrixXmlUtf8;
    { lazy line/column checkpoint }
    FPosOfs: Integer;
    FPosLine: Integer;
    FPosColumn: Integer;
    FPosAfterCR: Boolean;
    { the checkpoint before the last step forward: the end token of <x/>
      asks for its start again after TokenEndLine moved past the tag }
    FPrevOfs: Integer;
    FPrevLine: Integer;
    FPrevColumn: Integer;
    FPrevAfterCR: Boolean;
    procedure SetMaxDepth(Value: Integer);
    procedure Restart;
    procedure Fail(Code: TLandrixXmlErrorCode; const Msg: string; At: PAnsiChar);
    procedure CheckLiveState;
    procedure LineColumnAt(Ofs: Integer; out Line, Column: Integer);
    procedure ReadXmlDeclaration;
    function ReadNext: Boolean;
    procedure PopElement;
    procedure SetEndToken;
    function ScanName(var P: PAnsiChar): Integer;
    function CheckQName(Start: PAnsiChar; Len: Integer): Integer;
    procedure CheckSpecialChar(P: PAnsiChar);
    procedure DecodeInto(Start, Stop: PAnsiChar; Mode: Integer);
    function ParseReference(P: PAnsiChar; Stop: PAnsiChar): PAnsiChar;
    procedure ReadStartTag;
    procedure ReadEndTag;
    procedure ReadText;
    procedure ReadComment;
    procedure ReadCData;
    procedure ReadProcessingInstruction;
    procedure ReadDocType;
    function AutoDeclare(NameP: PAnsiChar; PrefixLen: Integer): Integer;
    procedure ProcessNamespaces;
    procedure CheckDuplicates(Expanded: Boolean);
    function FindBinding(PrefixP: PAnsiChar; PrefixLen: Integer): Integer;
    procedure PushBinding(PrefixP: PAnsiChar; PrefixLen: Integer; const Uri: TLandrixXmlUtf8);
    procedure RebuildPrefixHeads(Size: Integer);
    procedure NoteBinding(Binding: Integer);
    function SharedUri(const Uri: TLandrixXmlUtf8; out Hash: Cardinal): TLandrixXmlUtf8;
    function GetValueSpan: TLandrixXmlSpan;
    function GetNameSpan: TLandrixXmlSpan;
    function GetPrefixSpan: TLandrixXmlSpan;
    function GetLocalNameSpan: TLandrixXmlSpan;
    function GetNamespaceUriSpan: TLandrixXmlSpan;
    procedure CheckAttrIndex(Index: Integer);
  public
    constructor Create;
    destructor Destroy; override;

    procedure LoadFromFile(const FileName: string);
    procedure LoadFromStream(Stream: TStream);
    procedure LoadFromBuffer(const Data; Size: Integer);
    procedure LoadFromUtf8(const S: TLandrixXmlUtf8);
    procedure LoadFromString(const S: string);

    { Advances to the next token. Returns False at the end of the document
      (TokenType = xttEndOfDocument). }
    function Read: Boolean;
    { On xttStartElement: reads (and checks) the whole subtree and stops on
      the matching xttEndElement. Otherwise does nothing. }
    procedure Skip;
    { On xttStartElement: reads to the matching xttEndElement and stops
      there (like Skip). Returns the text and CDATA content joined, without
      trimming; comments and processing instructions are ignored; <a/>
      gives ''. A child element raises xecUnexpectedElement at the child's
      position; the reader stays usable and stands on the child's start
      tag (Skip it to continue). Other tokens raise xecInvalidOperation. }
    function ReadElementTextUtf8: TLandrixXmlUtf8;
    function ReadElementTextW: TLandrixXmlWide;
    function ReadElementText: string;
    { Path of the current element (start or end tag) or of the enclosing
      element (other tokens), for messages: '/Invoice/cac:InvoiceLine/cbc:ID'.
      Qualified names as written, no sibling indices; '' outside the root
      element. Also available after an error: then the path of the element
      in which the error occurred. }
    function ElementPathUtf8: TLandrixXmlUtf8;
    function ElementPathW: TLandrixXmlWide;
    function ElementPath: string;
    { Reads all remaining tokens (from the current position) and passes them
      to Handler, then calls Handler.EndDocument. }
    procedure Run(Handler: TLandrixXmlHandler);

    property TokenType: TLandrixXmlTokenType read FToken;
    { Element depth (root = 0) for element tokens; for other tokens the
      depth of their parent element plus one (0 outside the root). }
    property Depth: Integer read FDepth;
    { True on both the start and the end token of an empty element <x/>. }
    property IsEmptyElement: Boolean read FIsEmpty;
    property IsWhitespace: Boolean read FIsWhitespace;

    { Element name (elements), target (processing instruction) or root
      name (document type). }
    property NameSpan: TLandrixXmlSpan read GetNameSpan;
    property PrefixSpan: TLandrixXmlSpan read GetPrefixSpan;
    property LocalNameSpan: TLandrixXmlSpan read GetLocalNameSpan;
    property NamespaceUriSpan: TLandrixXmlSpan read GetNamespaceUriSpan;
    { Text, CDATA, comment, processing instruction data, raw DOCTYPE
      content. }
    property ValueSpan: TLandrixXmlSpan read GetValueSpan;

    function NameUtf8: TLandrixXmlUtf8;
    function PrefixUtf8: TLandrixXmlUtf8;
    function LocalNameUtf8: TLandrixXmlUtf8;
    function NamespaceUriUtf8: TLandrixXmlUtf8;
    function ValueUtf8: TLandrixXmlUtf8;
    function LocalNameW: TLandrixXmlWide;
    function NamespaceUriW: TLandrixXmlWide;
    function ValueW: TLandrixXmlWide;
    function Name: string;
    function LocalName: string;
    function NamespaceUri: string;
    function Value: string;

    { Attributes of the current start element, zero-based, source order. }
    property AttributeCount: Integer read FAttrCount;
    function AttributeNameSpan(Index: Integer): TLandrixXmlSpan;
    function AttributePrefixSpan(Index: Integer): TLandrixXmlSpan;
    function AttributeLocalNameSpan(Index: Integer): TLandrixXmlSpan;
    function AttributeNamespaceUriSpan(Index: Integer): TLandrixXmlSpan;
    function AttributeValueSpan(Index: Integer): TLandrixXmlSpan;
    function AttributeNameUtf8(Index: Integer): TLandrixXmlUtf8;
    function AttributeLocalNameUtf8(Index: Integer): TLandrixXmlUtf8;
    function AttributeNamespaceUriUtf8(Index: Integer): TLandrixXmlUtf8;
    function AttributeValueUtf8(Index: Integer): TLandrixXmlUtf8;
    function AttributeValueW(Index: Integer): TLandrixXmlWide;
    function AttributeValue(Index: Integer): string;
    function IsNamespaceDeclaration(Index: Integer): Boolean;
    { Index of the attribute with this expanded name, -1 if absent. Use ''
      as NamespaceUri for unprefixed attributes. }
    function AttributeIndex(const NamespaceUri, LocalName: TLandrixXmlUtf8): Integer;
    { Namespace URI bound to Prefix ('' = default namespace) in the current
      scope. False if the prefix is not bound. }
    function LookupNamespace(const Prefix: TLandrixXmlUtf8;
      out Uri: TLandrixXmlUtf8): Boolean;

    { For documents with missing namespace declarations: where Prefix is
      used and the document has no declaration for it in scope, it is bound
      to NamespaceUri instead of raising an error. Declarations in the
      document always win; a prefix not given here is an error as before.
      The attributes show no declaration for it. Set before loading; kept
      for all later documents until ClearFallbackNamespaces. The same
      prefix again replaces the URI. }
    procedure AddFallbackNamespace(const Prefix, NamespaceUri: TLandrixXmlUtf8);
    procedure ClearFallbackNamespaces;
    { True if the fallback namespace of Prefix was used since loading: for
      a name of the document, or by a call of LookupNamespace. }
    function FallbackNamespaceUsed(const Prefix: TLandrixXmlUtf8): Boolean;
    { True: an element or attribute name with a prefix that neither the
      document nor AddFallbackNamespace declares is no error; the element
      gets a declaration, seen as an attribute after its own ones, that
      binds the prefix to LandrixXmlUndeclaredPrefixNamespace and the
      prefix. Set before loading; False unless set. }
    property AutoDeclareNamespaces: Boolean read FAutoDeclare write FAutoDeclare;

    { From the XML declaration; '' if absent. }
    property Version: TLandrixXmlUtf8 read FVersion;
    property Standalone: TLandrixXmlUtf8 read FStandalone;
    property HasDocumentType: Boolean read FHasDocType;

    { Position of the current token's first character. Line/Column are
      computed on demand (cheap for ascending use). }
    function Line: Integer;
    function Column: Integer;
    function Offset: Int64;
    { Position right after the current token: after the closing '>' of a
      tag (also for both tokens of <x/>), after '-->', ']]>' or '?>', after
      the last character of text. This is where an XML Schema validator
      such as Xerces reports the errors it finds in a tag. Query Line and
      Column first: the position cache only runs forward cheaply. }
    function TokenEndLine: Integer;
    function TokenEndColumn: Integer;

    { The decoder: set its options (FallbackEncoding, Latin1AsWindows1252)
      before loading and read the detected encoding afterwards. Load
      documents through the reader's Load* methods, not through Input. }
    property Input: TLandrixXmlInput read FInput;
    property MaxDepth: Integer read FMaxDepth write SetMaxDepth;
  end;

function LandrixXmlSpanToUtf8(const Span: TLandrixXmlSpan): TLandrixXmlUtf8;
function LandrixXmlSpanEquals(const Span: TLandrixXmlSpan;
  const S: TLandrixXmlUtf8): Boolean;

implementation

const
  { reader states }
  rsInitial = 0;
  rsProlog = 1;
  rsContent = 2;
  rsEpilog = 3;
  rsEnd = 4;
  rsError = 5;

  { DecodeInto modes }
  dmText = 0;      { references, CR LF / CR -> LF }
  dmAttribute = 1; { references, TAB/LF/CR -> space, CR LF -> one space }
  dmRaw = 2;       { CR LF / CR -> LF only (comments, PIs, CDATA) }

  { duplicate check: below this count a quadratic check is cheaper }
  HashThreshold = 12;

type
  TAnsiCharSet = set of AnsiChar;

const
  NameStartAscii: TAnsiCharSet = ['A'..'Z', 'a'..'z', '_', ':'];
  NameAscii: TAnsiCharSet = ['A'..'Z', 'a'..'z', '_', ':', '0'..'9', '-', '.'];
  SpaceChars: TAnsiCharSet = [' ', #9, #10, #13];

{ --- spans -------------------------------------------------------------- }

function MakeSpan(P: PAnsiChar; Len: Integer): TLandrixXmlSpan;
begin
  Result.P := P;
  Result.Len := Len;
end;

function LandrixXmlSpanToUtf8(const Span: TLandrixXmlSpan): TLandrixXmlUtf8;
begin
  Result := '';
  if Span.Len > 0 then
  begin
    SetLength(Result, Span.Len);
    Move(Span.P^, PAnsiChar(Result)^, Span.Len);
  end;
end;

function SameBytes(P1: PAnsiChar; Len1: Integer; P2: PAnsiChar; Len2: Integer): Boolean;
var
  I: Integer;
begin
  Result := Len1 = Len2;
  I := 0;
  while Result and (I < Len1) do
  begin
    Result := P1[I] = P2[I];
    Inc(I);
  end;
end;

function LandrixXmlSpanEquals(const Span: TLandrixXmlSpan;
  const S: TLandrixXmlUtf8): Boolean;
begin
  Result := SameBytes(Span.P, Span.Len, PAnsiChar(S), Length(S));
end;

function SpanEqualsAscii(P: PAnsiChar; Len: Integer; const S: AnsiString): Boolean;
begin
  Result := SameBytes(P, Len, PAnsiChar(S), Length(S));
end;

{ --- TLandrixXmlHandler --------------------------------------------------- }

{ the default implementations ignore their parameter }
{$IFDEF FPC}
  {$PUSH}
  {$WARN 5024 OFF}
{$ENDIF}

procedure TLandrixXmlHandler.StartElement(Reader: TLandrixXmlReader);
begin
end;

procedure TLandrixXmlHandler.EndElement(Reader: TLandrixXmlReader);
begin
end;

procedure TLandrixXmlHandler.Text(Reader: TLandrixXmlReader);
begin
end;

procedure TLandrixXmlHandler.CData(Reader: TLandrixXmlReader);
begin
end;

procedure TLandrixXmlHandler.Comment(Reader: TLandrixXmlReader);
begin
end;

procedure TLandrixXmlHandler.ProcessingInstruction(Reader: TLandrixXmlReader);
begin
end;

procedure TLandrixXmlHandler.DocumentType(Reader: TLandrixXmlReader);
begin
end;

procedure TLandrixXmlHandler.EndDocument(Reader: TLandrixXmlReader);
begin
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

{ --- TLandrixXmlFallbackNamespaces ------------------------------------------ }

procedure TLandrixXmlFallbackNamespaces.Add(const Prefix, NamespaceUri: TLandrixXmlUtf8);
var
  I, N, Bad: Integer;
begin
  if (LandrixXmlCheckName(PAnsiChar(Prefix), Length(Prefix)) >= 0) or
    (Pos(TLandrixXmlUtf8(':'), Prefix) > 0) then
    raise ELandrixXmlError.CreateCode(xecInvalidArgument, 'Invalid namespace prefix "' +
      LandrixXmlEscapeForMessage(Prefix, 60) + '"');
  if (Prefix = 'xml') or (Prefix = 'xmlns') then
    raise ELandrixXmlError.CreateCode(xecInvalidArgument,
      'The prefixes "xml" and "xmlns" must not have a fallback namespace');
  if NamespaceUri = '' then
    raise ELandrixXmlError.CreateCode(xecInvalidArgument,
      'A prefix must not be bound to an empty namespace name');
  if (NamespaceUri = LandrixXmlNamespaceXml) or (NamespaceUri = LandrixXmlNamespaceXmlns) then
    raise ELandrixXmlError.CreateCode(xecInvalidArgument, 'Reserved namespace name must not be declared');
  if not LandrixXmlValidateUtf8(NamespaceUri, Bad) then
    raise ELandrixXmlError.CreateAt(xecInvalidUnicode, 'Invalid UTF-8 byte sequence', 0, 0, Bad);
  N := Count;
  I := 0;
  while (I < N) and (FPrefixes[I] <> Prefix) do
    Inc(I);
  if I = N then
  begin
    SetLength(FUris, N + 1);
    SetLength(FPrefixes, N + 1);
    FPrefixes[N] := Prefix;
  end;
  FUris[I] := NamespaceUri;
end;

procedure TLandrixXmlFallbackNamespaces.Clear;
begin
  FPrefixes := nil;
  FUris := nil;
end;

function TLandrixXmlFallbackNamespaces.Count: Integer;
begin
  Result := Integer(Length(FPrefixes));
end;

function TLandrixXmlFallbackNamespaces.Prefix(Index: Integer): TLandrixXmlUtf8;
begin
  Result := FPrefixes[Index];
end;

function TLandrixXmlFallbackNamespaces.NamespaceUri(Index: Integer): TLandrixXmlUtf8;
begin
  Result := FUris[Index];
end;

{ --- TLandrixXmlReader: setup ---------------------------------------------- }

constructor TLandrixXmlReader.Create;
begin
  inherited Create;
  FInput := TLandrixXmlInput.Create;
  FScratch := TLandrixXmlBuffer.Create;
  FFallbacks := TLandrixXmlFallbackNamespaces.Create;
  FMaxDepth := LandrixXmlDefaultMaxDepth;
  Restart;
end;

destructor TLandrixXmlReader.Destroy;
begin
  FFallbacks.Free;
  FScratch.Free;
  FInput.Free;
  inherited Destroy;
end;

procedure TLandrixXmlReader.SetMaxDepth(Value: Integer);
begin
  if Value < 1 then
    raise ELandrixXmlError.CreateCode(xecInvalidArgument, 'MaxDepth must be at least 1');
  FMaxDepth := Value;
end;

procedure TLandrixXmlReader.AddFallbackNamespace(const Prefix, NamespaceUri: TLandrixXmlUtf8);
begin
  FFallbacks.Add(Prefix, NamespaceUri);
end;

procedure TLandrixXmlReader.ClearFallbackNamespaces;
begin
  FFallbacks.Clear;
end;

function TLandrixXmlReader.FallbackNamespaceUsed(const Prefix: TLandrixXmlUtf8): Boolean;
var
  I: Integer;
begin
  Result := False;
  for I := 0 to Integer(Length(FFallbackUsed)) - 1 do
    if FFallbackUsed[I] and (FFallbackPrefixes[I] = Prefix) then
      Result := True;
end;

procedure TLandrixXmlReader.Restart;
var
  I, N: Integer;
begin
  for I := 1 to FBindingCount - 1 do
    FBindings[I].Uri := '';
  FBase := FInput.Data;
  FEnd := FBase + FInput.Size;
  FCur := FBase;
  FState := rsInitial;
  FToken := xttNone;
  FTokenStart := FBase;
  FDepth := 0;
  FIsEmpty := False;
  FIsWhitespace := False;
  FNameP := nil;
  FNameLen := 0;
  FColonPos := -1;
  FNsP := nil;
  FNsLen := 0;
  FNsBinding := -1;
  FValueP := nil;
  FValueLen := 0;
  FValueOfs := -1;
  FAttrCount := 0;
  FElemCount := 0;
  { binding 0: the fixed xml prefix }
  FBindingCount := 0;
  if Length(FBindings) = 0 then
    SetLength(FBindings, 16);
  RebuildPrefixHeads(64);
  FUris := nil;
  FUriHashes := nil;
  FUriCount := 0;
  SetLength(FUriSlots, 16);
  for I := 0 to 15 do
    FUriSlots[I] := -1;
  PushBinding('xml', 3, LandrixXmlNamespaceXml);
  { then the fallback namespaces: outside the root element, so that every
    declaration of the document hides them }
  N := FFallbacks.Count;
  SetLength(FFallbackPrefixes, N);
  SetLength(FFallbackUsed, N);
  for I := 0 to N - 1 do
  begin
    FFallbackPrefixes[I] := FFallbacks.Prefix(I);
    FFallbackUsed[I] := False;
    PushBinding(PAnsiChar(FFallbackPrefixes[I]), Length(FFallbackPrefixes[I]), FFallbacks.NamespaceUri(I));
  end;
  FPendingEnd := False;
  FPendingPop := False;
  FHasDocType := False;
  FVersion := '';
  FStandalone := '';
  FPosOfs := 0;
  FPosLine := 1;
  FPosColumn := 1;
  FPosAfterCR := False;
  FPrevOfs := 0;
  FPrevLine := 1;
  FPrevColumn := 1;
  FPrevAfterCR := False;
  FScratch.Clear;
end;

procedure TLandrixXmlReader.LoadFromFile(const FileName: string);
begin
  try
    FInput.LoadFromFile(FileName);
  finally
    Restart;
  end;
end;

procedure TLandrixXmlReader.LoadFromStream(Stream: TStream);
begin
  try
    FInput.LoadFromStream(Stream);
  finally
    Restart;
  end;
end;

procedure TLandrixXmlReader.LoadFromBuffer(const Data; Size: Integer);
var
  Src: PAnsiChar;
begin
  Src := PAnsiChar(@Data);
  try
    FInput.LoadFromBuffer(Src^, Size);
  finally
    Restart;
  end;
end;

procedure TLandrixXmlReader.LoadFromUtf8(const S: TLandrixXmlUtf8);
begin
  try
    FInput.LoadFromUtf8(S);
  finally
    Restart;
  end;
end;

procedure TLandrixXmlReader.LoadFromString(const S: string);
begin
  LoadFromUtf8(LandrixXmlStringToUtf8(S));
end;

{ --- errors and positions --------------------------------------------------- }

procedure TLandrixXmlReader.LineColumnAt(Ofs: Integer; out Line, Column: Integer);
var
  I: Integer;
  C: AnsiChar;
begin
  if Ofs < FPosOfs then
  begin
    if Ofs >= FPrevOfs then
    begin
      FPosOfs := FPrevOfs;
      FPosLine := FPrevLine;
      FPosColumn := FPrevColumn;
      FPosAfterCR := FPrevAfterCR;
    end
    else
    begin
      FPosOfs := 0;
      FPosLine := 1;
      FPosColumn := 1;
      FPosAfterCR := False;
    end;
  end;
  if Ofs > FPosOfs then
  begin
    FPrevOfs := FPosOfs;
    FPrevLine := FPosLine;
    FPrevColumn := FPosColumn;
    FPrevAfterCR := FPosAfterCR;
  end;
  for I := FPosOfs to Ofs - 1 do
  begin
    C := FBase[I];
    if C = #13 then
    begin
      Inc(FPosLine);
      FPosColumn := 1;
      FPosAfterCR := True;
    end
    else
    begin
      if C = #10 then
      begin
        if not FPosAfterCR then
        begin
          Inc(FPosLine);
          FPosColumn := 1;
        end;
      end
      else if (Ord(C) and $C0) <> $80 then
        Inc(FPosColumn);
      FPosAfterCR := False;
    end;
  end;
  FPosOfs := Ofs;
  Line := FPosLine;
  Column := FPosColumn;
end;

procedure TLandrixXmlReader.Fail(Code: TLandrixXmlErrorCode; const Msg: string;
  At: PAnsiChar);
var
  Ofs, Line, Column: Integer;
begin
  FState := rsError;
  if At < FBase then
    At := FBase;
  if At > FEnd then
    At := FEnd;
  Ofs := Integer(At - FBase);
  LineColumnAt(Ofs, Line, Column);
  raise ELandrixXmlError.CreateAt(Code, Msg, Line, Column,
    FInput.OriginalOffset(Ofs));
end;

procedure TLandrixXmlReader.CheckLiveState;
begin
  if FState = rsError then
    raise ELandrixXmlError.CreateCode(xecInvalidOperation,
      'The reader stopped after an error');
end;

function TLandrixXmlReader.Line: Integer;
var
  Column: Integer;
begin
  LineColumnAt(Integer(FTokenStart - FBase), Result, Column);
end;

function TLandrixXmlReader.Column: Integer;
var
  Line: Integer;
begin
  LineColumnAt(Integer(FTokenStart - FBase), Line, Result);
end;

function TLandrixXmlReader.TokenEndLine: Integer;
var
  Column: Integer;
begin
  LineColumnAt(Integer(FCur - FBase), Result, Column);
end;

function TLandrixXmlReader.TokenEndColumn: Integer;
var
  Line: Integer;
begin
  LineColumnAt(Integer(FCur - FBase), Line, Result);
end;

function TLandrixXmlReader.Offset: Int64;
begin
  Result := FInput.OriginalOffset(Integer(FTokenStart - FBase));
end;

{ --- low-level scanning ---------------------------------------------------- }

{ Characters >= $80 are valid UTF-8 (checked by the input layer), so only
  U+FFFE and U+FFFF (EF BF BE / EF BF BF) can be invalid XML characters. }
procedure TLandrixXmlReader.CheckSpecialChar(P: PAnsiChar);
begin
  if Ord(P^) < $20 then
  begin
    if not ((P^ = #9) or (P^ = #10) or (P^ = #13)) then
      Fail(xecInvalidChar, 'Character U+' + IntToHex(Ord(P^), 4) +
        ' is not allowed in XML', P);
  end
  else if (P^ = #$EF) and (P[1] = #$BF) and (P[2] = #$BE) then
    Fail(xecInvalidChar, 'Character U+FFFE is not allowed in XML', P)
  else if (P^ = #$EF) and (P[1] = #$BF) and (P[2] = #$BF) then
    Fail(xecInvalidChar, 'Character U+FFFF is not allowed in XML', P);
end;

function TLandrixXmlReader.ScanName(var P: PAnsiChar): Integer;
var
  Start: PAnsiChar;
  N: Integer;
  CodePoint: Cardinal;
begin
  Start := P;
  if Ord(P^) < $80 then
  begin
    if not (P^ in NameStartAscii) then
      Fail(xecSyntax, 'Name expected', P);
    Inc(P);
  end
  else
  begin
    N := LandrixXmlDecodeUtf8(P, Integer(FEnd - P), CodePoint);
    if (N = 0) or not LandrixXmlIsNameStartChar(CodePoint) then
      Fail(xecSyntax, 'Name expected', P);
    Inc(P, N);
  end;
  while True do
  begin
    if Ord(P^) < $80 then
    begin
      if P^ in NameAscii then
        Inc(P)
      else
        Break;
    end
    else
    begin
      N := LandrixXmlDecodeUtf8(P, Integer(FEnd - P), CodePoint);
      if (N > 0) and LandrixXmlIsNameChar(CodePoint) then
        Inc(P, N)
      else
        Break;
    end;
  end;
  Result := Integer(P - Start);
end;

{ Namespaces: a QName has at most one colon, not at either end, and the
  local part starts with a name start character. Returns the colon
  position or -1. }
function TLandrixXmlReader.CheckQName(Start: PAnsiChar; Len: Integer): Integer;
var
  I, N: Integer;
  CodePoint: Cardinal;
begin
  Result := -1;
  for I := 0 to Len - 1 do
    if Start[I] = ':' then
    begin
      if Result >= 0 then
        Fail(xecNamespace, 'Qualified name with more than one colon', Start + I);
      Result := I;
    end;
  if Result < 0 then
    Exit;
  if (Result = 0) or (Result = Len - 1) then
    Fail(xecNamespace, 'Qualified name with empty prefix or local part', Start + Result);
  N := LandrixXmlDecodeUtf8(Start + Result + 1, Len - Result - 1, CodePoint);
  if (N = 0) or (CodePoint = Ord(':')) or not LandrixXmlIsNameStartChar(CodePoint) then
    Fail(xecNamespace, 'Invalid local name in qualified name', Start + Result + 1);
end;

{ Value of a decimal or (Hex) hexadecimal digit, -1 if C is none. }
function DigitValue(C: AnsiChar; Hex: Boolean): Integer;
begin
  if (C >= '0') and (C <= '9') then
    Result := Ord(C) - Ord('0')
  else if Hex and (C >= 'a') and (C <= 'f') then
    Result := Ord(C) - Ord('a') + 10
  else if Hex and (C >= 'A') and (C <= 'F') then
    Result := Ord(C) - Ord('A') + 10
  else
    Result := -1;
end;

{ Parses the reference at P ('&'), appends its value to the scratch buffer
  and returns the position after ';'. }
function TLandrixXmlReader.ParseReference(P: PAnsiChar; Stop: PAnsiChar): PAnsiChar;
var
  Q, NameStart: PAnsiChar;
  CodePoint: Cardinal;
  Digit: Integer;
  Overflow, Hex: Boolean;
  NameLen: Integer;
begin
  Q := P + 1;
  if Q^ = '#' then
  begin
    Inc(Q);
    Hex := Q^ = 'x';
    if Hex then
      Inc(Q);
    CodePoint := 0;
    Overflow := False;
    NameStart := Q;
    while Q < Stop do
    begin
      Digit := DigitValue(Q^, Hex);
      if Digit < 0 then
        Break;
      if not Overflow then
      begin
        if Hex then
          CodePoint := CodePoint * 16 + Cardinal(Digit)
        else
          CodePoint := CodePoint * 10 + Cardinal(Digit);
        if CodePoint > LandrixXmlMaxCodePoint then
          Overflow := True;
      end;
      Inc(Q);
    end;
    if (Q = NameStart) or (Q >= Stop) or (Q^ <> ';') then
      Fail(xecSyntax, 'Malformed character reference', P);
    if Overflow or not LandrixXmlIsXmlChar(CodePoint) then
      Fail(xecInvalidChar, 'Character reference to a character that is not allowed in XML', P);
    FScratch.AppendCodePoint(CodePoint);
    Result := Q + 1;
    Exit;
  end;
  NameStart := Q;
  NameLen := ScanName(Q);
  if (Q >= Stop) or (Q^ <> ';') then
    Fail(xecSyntax, 'Malformed entity reference', P);
  if SpanEqualsAscii(NameStart, NameLen, 'lt') then
    FScratch.AppendByte(Ord('<'))
  else if SpanEqualsAscii(NameStart, NameLen, 'gt') then
    FScratch.AppendByte(Ord('>'))
  else if SpanEqualsAscii(NameStart, NameLen, 'amp') then
    FScratch.AppendByte(Ord('&'))
  else if SpanEqualsAscii(NameStart, NameLen, 'apos') then
    FScratch.AppendByte(Ord(''''))
  else if SpanEqualsAscii(NameStart, NameLen, 'quot') then
    FScratch.AppendByte(Ord('"'))
  else if FHasDocType then
    Fail(xecSyntax, 'Entity &' + LandrixXmlEscapeForMessage(
      LandrixXmlSpanToUtf8(MakeSpan(NameStart, NameLen)), 40) +
      '; is not expanded: DTD entities are not supported', P)
  else
    Fail(xecSyntax, 'Undeclared entity &' + LandrixXmlEscapeForMessage(
      LandrixXmlSpanToUtf8(MakeSpan(NameStart, NameLen)), 40) + ';', P);
  Result := Q + 1;
end;

{ Appends [Start, Stop) to the scratch buffer with normalization. The
  characters were already checked by the caller. }
procedure TLandrixXmlReader.DecodeInto(Start, Stop: PAnsiChar; Mode: Integer);
var
  P, Run: PAnsiChar;
begin
  P := Start;
  Run := Start;
  while P < Stop do
  begin
    case P^ of
      #13:
        begin
          FScratch.Append(Run^, Integer(P - Run));
          if Mode = dmAttribute then
            FScratch.AppendByte(Ord(' '))
          else
            FScratch.AppendByte(10);
          Inc(P);
          if (P < Stop) and (P^ = #10) then
            Inc(P);
          Run := P;
        end;
      #9, #10:
        if Mode = dmAttribute then
        begin
          FScratch.Append(Run^, Integer(P - Run));
          FScratch.AppendByte(Ord(' '));
          Inc(P);
          Run := P;
        end
        else
          Inc(P);
      '&':
        if Mode <> dmRaw then
        begin
          FScratch.Append(Run^, Integer(P - Run));
          P := ParseReference(P, Stop);
          Run := P;
        end
        else
          Inc(P);
    else
      Inc(P);
    end;
  end;
  FScratch.Append(Run^, Integer(Stop - Run));
end;

{ --- declaration ------------------------------------------------------------ }

procedure TLandrixXmlReader.ReadXmlDeclaration;
var
  Decl: TLandrixXmlDeclaration;
  ErrorOffset: Integer;
begin
  if not LandrixXmlScanDeclaration(FBase, Integer(FEnd - FBase), Decl, ErrorOffset) then
    Fail(xecSyntax, 'Malformed XML declaration', FBase + ErrorOffset);
  if Decl.Present then
  begin
    FVersion := LandrixXmlSpanToUtf8(MakeSpan(FBase + Decl.VersionStart, Decl.VersionLength));
    FStandalone := LandrixXmlSpanToUtf8(MakeSpan(FBase + Decl.StandaloneStart, Decl.StandaloneLength));
    FCur := FBase + Decl.EndOffset;
  end;
end;

{ --- token readers ---------------------------------------------------------- }

procedure TLandrixXmlReader.ReadText;
var
  P: PAnsiChar;
  NeedsDecode, IsSpace: Boolean;
begin
  P := FCur;
  NeedsDecode := False;
  IsSpace := True;
  while True do
  begin
    case P^ of
      '<':
        Break;
      #0:
        if P >= FEnd then
          Break
        else
          CheckSpecialChar(P);
      ' ', #9, #10:
        ;
      #13:
        NeedsDecode := True;
      '&':
        begin
          NeedsDecode := True;
          IsSpace := False;
        end;
      ']':
        begin
          if (P[1] = ']') and (P[2] = '>') then
            Fail(xecSyntax, '"]]>" is not allowed in text', P);
          IsSpace := False;
        end;
    else
      IsSpace := False;
      if (Ord(P^) < $20) or (P^ = #$EF) then
        CheckSpecialChar(P);
    end;
    Inc(P);
  end;
  FToken := xttText;
  FIsWhitespace := IsSpace;
  if NeedsDecode then
  begin
    FValueOfs := FScratch.Size;
    DecodeInto(FCur, P, dmText);
    FValueLen := FScratch.Size - FValueOfs;
  end
  else
  begin
    FValueP := FCur;
    FValueLen := Integer(P - FCur);
  end;
  FCur := P;
end;

procedure TLandrixXmlReader.ReadComment;
var
  P, Start: PAnsiChar;
  NeedsDecode: Boolean;
begin
  P := FCur + 4;
  Start := P;
  NeedsDecode := False;
  while True do
  begin
    if P >= FEnd then
      Fail(xecSyntax, 'Unterminated comment', FCur);
    if (P^ = '-') and (P[1] = '-') then
    begin
      if P[2] = '>' then
        Break;
      Fail(xecSyntax, '"--" is not allowed in comments', P);
    end;
    if P^ = #13 then
      NeedsDecode := True
    else if (Ord(P^) < $20) or (P^ = #$EF) then
      CheckSpecialChar(P);
    Inc(P);
  end;
  FToken := xttComment;
  if NeedsDecode then
  begin
    FValueOfs := FScratch.Size;
    DecodeInto(Start, P, dmRaw);
    FValueLen := FScratch.Size - FValueOfs;
  end
  else
  begin
    FValueP := Start;
    FValueLen := Integer(P - Start);
  end;
  FCur := P + 3;
end;

procedure TLandrixXmlReader.ReadCData;
var
  P, Start: PAnsiChar;
  NeedsDecode: Boolean;
begin
  P := FCur + 9;
  Start := P;
  NeedsDecode := False;
  while True do
  begin
    if P >= FEnd then
      Fail(xecSyntax, 'Unterminated CDATA section', FCur);
    if (P^ = ']') and (P[1] = ']') and (P[2] = '>') then
      Break;
    if P^ = #13 then
      NeedsDecode := True
    else if (Ord(P^) < $20) or (P^ = #$EF) then
      CheckSpecialChar(P);
    Inc(P);
  end;
  FToken := xttCData;
  if NeedsDecode then
  begin
    FValueOfs := FScratch.Size;
    DecodeInto(Start, P, dmRaw);
    FValueLen := FScratch.Size - FValueOfs;
  end
  else
  begin
    FValueP := Start;
    FValueLen := Integer(P - Start);
  end;
  FCur := P + 3;
end;

procedure TLandrixXmlReader.ReadProcessingInstruction;
var
  P, Start: PAnsiChar;
  NeedsDecode: Boolean;
  I: Integer;
begin
  P := FCur + 2;
  FNameP := P;
  FNameLen := ScanName(P);
  for I := 0 to FNameLen - 1 do
    if FNameP[I] = ':' then
      Fail(xecNamespace, 'Processing instruction target must not contain a colon',
        FNameP + I);
  FColonPos := -1;
  if (FNameLen = 3) and (FNameP[0] in ['x', 'X']) and (FNameP[1] in ['m', 'M']) and
    (FNameP[2] in ['l', 'L']) then
  begin
    if (FCur = FBase) and (FState = rsProlog) then
      Fail(xecSyntax, 'Malformed XML declaration', FCur)
    else
      Fail(xecSyntax, 'The XML declaration is only allowed at the very start of the document; ' +
        'processing instruction targets "xml" are reserved', FCur);
  end;
  NeedsDecode := False;
  if (P^ = '?') and (P[1] = '>') then
    Start := P
  else
  begin
    if not (P^ in SpaceChars) then
      Fail(xecSyntax, 'White space expected after processing instruction target', P);
    while P^ in SpaceChars do
      Inc(P);
    Start := P;
    while True do
    begin
      if P >= FEnd then
        Fail(xecSyntax, 'Unterminated processing instruction', FCur);
      if (P^ = '?') and (P[1] = '>') then
        Break;
      if P^ = #13 then
        NeedsDecode := True
      else if (Ord(P^) < $20) or (P^ = #$EF) then
        CheckSpecialChar(P);
      Inc(P);
    end;
  end;
  FToken := xttProcessingInstruction;
  if NeedsDecode then
  begin
    FValueOfs := FScratch.Size;
    DecodeInto(Start, P, dmRaw);
    FValueLen := FScratch.Size - FValueOfs;
  end
  else
  begin
    FValueP := Start;
    FValueLen := Integer(P - Start);
  end;
  FCur := P + 2;
end;

procedure TLandrixXmlReader.ReadDocType;
var
  P, Start: PAnsiChar;
  Quote: AnsiChar;
  InSubset, NeedsDecode: Boolean;
begin
  P := FCur + 9;
  if not (P^ in SpaceChars) then
    Fail(xecSyntax, 'White space expected after <!DOCTYPE', P);
  while P^ in SpaceChars do
    Inc(P);
  FNameP := P;
  FNameLen := ScanName(P);
  FColonPos := -1;
  Start := P;
  InSubset := False;
  NeedsDecode := False;
  while True do
  begin
    if P >= FEnd then
      Fail(xecSyntax, 'Unterminated document type declaration', FCur);
    case P^ of
      '"', '''':
        begin
          Quote := P^;
          Inc(P);
          while P^ <> Quote do
          begin
            if P >= FEnd then
              Fail(xecSyntax, 'Unterminated literal in document type declaration', FCur);
            if P^ = #13 then
              NeedsDecode := True
            else if (Ord(P^) < $20) or (P^ = #$EF) then
              CheckSpecialChar(P);
            Inc(P);
          end;
        end;
      '[':
        if InSubset then
          Fail(xecSyntax, 'Unexpected "[" in document type declaration', P)
        else
          InSubset := True;
      ']':
        if InSubset then
          InSubset := False
        else
          Fail(xecSyntax, 'Unexpected "]" in document type declaration', P);
      '<':
        if InSubset and (P[1] = '!') and (P[2] = '-') and (P[3] = '-') then
        begin
          Inc(P, 4);
          while not ((P^ = '-') and (P[1] = '-') and (P[2] = '>')) do
          begin
            if P >= FEnd then
              Fail(xecSyntax, 'Unterminated comment', P);
            if P^ = #13 then
              NeedsDecode := True
            else if (Ord(P^) < $20) or (P^ = #$EF) then
              CheckSpecialChar(P);
            Inc(P);
          end;
          Inc(P, 2);
        end
        else if InSubset and (P[1] = '?') then
        begin
          Inc(P, 2);
          while not ((P^ = '?') and (P[1] = '>')) do
          begin
            if P >= FEnd then
              Fail(xecSyntax, 'Unterminated processing instruction', P);
            if P^ = #13 then
              NeedsDecode := True
            else if (Ord(P^) < $20) or (P^ = #$EF) then
              CheckSpecialChar(P);
            Inc(P);
          end;
          Inc(P);
        end
        else if not InSubset then
          Fail(xecSyntax, 'Unexpected "<" in document type declaration', P);
      '>':
        if not InSubset then
          Break;
      #13:
        NeedsDecode := True;
    else
      if (Ord(P^) < $20) or (P^ = #$EF) then
        CheckSpecialChar(P);
    end;
    Inc(P);
  end;
  FHasDocType := True;
  FToken := xttDocumentType;
  if NeedsDecode then
  begin
    FValueOfs := FScratch.Size;
    DecodeInto(Start, P, dmRaw);
    FValueLen := FScratch.Size - FValueOfs;
  end
  else
  begin
    FValueP := Start;
    FValueLen := Integer(P - Start);
  end;
  FCur := P + 1;
end;

function PrefixHash(P: PAnsiChar; Len: Integer): Cardinal;
begin
  Result := LandrixXmlHashFinish(LandrixXmlHashBytes(P, Len, LandrixXmlHashSalt));
end;

{ The innermost binding of the prefix, or -1. A few bindings are searched
  linearly; many go through the prefix table, so thousands of declarations
  in scope do not make every element slow. }
function TLandrixXmlReader.FindBinding(PrefixP: PAnsiChar; PrefixLen: Integer): Integer;
var
  H: Cardinal;
begin
  if FBindingCount <= 8 then
  begin
    Result := FBindingCount - 1;
    while Result >= 0 do
    begin
      if SameBytes(FBindings[Result].PrefixP, FBindings[Result].PrefixLen, PrefixP, PrefixLen) then
        Exit;
      Dec(Result);
    end;
    Exit;
  end;
  H := PrefixHash(PrefixP, PrefixLen);
  Result := FPrefixHeads[Integer(H and Cardinal(Length(FPrefixHeads) - 1))];
  while Result >= 0 do
  begin
    if (FBindings[Result].Hash = H) and
      SameBytes(FBindings[Result].PrefixP, FBindings[Result].PrefixLen, PrefixP, PrefixLen) then
      Exit;
    Result := FBindings[Result].Next;
  end;
end;

{ Chains the bindings 0..FBindingCount-1 into Size buckets (a power of
  two), oldest first, so each bucket starts with its newest binding. }
procedure TLandrixXmlReader.RebuildPrefixHeads(Size: Integer);
var
  I, B: Integer;
begin
  SetLength(FPrefixHeads, Size);
  for I := 0 to Size - 1 do
    FPrefixHeads[I] := -1;
  for I := 0 to FBindingCount - 1 do
  begin
    B := Integer(FBindings[I].Hash and Cardinal(Size - 1));
    FBindings[I].Next := FPrefixHeads[B];
    FPrefixHeads[B] := I;
  end;
end;

{ A binding a name or LookupNamespace uses. }
procedure TLandrixXmlReader.NoteBinding(Binding: Integer);
begin
  if (Binding >= 1) and (Binding <= Length(FFallbackUsed)) then
    FFallbackUsed[Binding - 1] := True;
end;

{ The document's one string for this URI (each declaration hashes and
  compares its URI once). }
function TLandrixXmlReader.SharedUri(const Uri: TLandrixXmlUtf8; out Hash: Cardinal): TLandrixXmlUtf8;
var
  Slot, Mask, I: Integer;
begin
  Hash := LandrixXmlHashBytes(PAnsiChar(Uri), Length(Uri), LandrixXmlHashSalt);
  Mask := Integer(Length(FUriSlots)) - 1;
  Slot := Integer(LandrixXmlHashFinish(Hash) and Cardinal(Mask));
  while FUriSlots[Slot] >= 0 do
  begin
    I := FUriSlots[Slot];
    if (FUriHashes[I] = Hash) and (FUris[I] = Uri) then
    begin
      Result := FUris[I];
      Exit;
    end;
    Slot := (Slot + 1) and Mask;
  end;
  if FUriCount = Length(FUris) then
  begin
    SetLength(FUris, 2 * FUriCount + 8);
    SetLength(FUriHashes, 2 * FUriCount + 8);
  end;
  FUris[FUriCount] := Uri;
  FUriHashes[FUriCount] := Hash;
  FUriSlots[Slot] := FUriCount;
  Inc(FUriCount);
  if 2 * FUriCount > Length(FUriSlots) then
  begin
    SetLength(FUriSlots, 2 * Length(FUriSlots));
    Mask := Integer(Length(FUriSlots)) - 1;
    for I := 0 to Mask do
      FUriSlots[I] := -1;
    for I := 0 to FUriCount - 1 do
    begin
      Slot := Integer(LandrixXmlHashFinish(FUriHashes[I]) and Cardinal(Mask));
      while FUriSlots[Slot] >= 0 do
        Slot := (Slot + 1) and Mask;
      FUriSlots[Slot] := I;
    end;
  end;
  Result := Uri;
end;

procedure TLandrixXmlReader.PushBinding(PrefixP: PAnsiChar; PrefixLen: Integer; const Uri: TLandrixXmlUtf8);
var
  B: Integer;
  H: Cardinal;
begin
  if FBindingCount = Length(FBindings) then
    SetLength(FBindings, 2 * FBindingCount);
  FBindings[FBindingCount].PrefixP := PrefixP;
  FBindings[FBindingCount].PrefixLen := PrefixLen;
  FBindings[FBindingCount].Uri := SharedUri(Uri, H);
  FBindings[FBindingCount].Hash := PrefixHash(PrefixP, PrefixLen);
  FBindings[FBindingCount].UriHash := H;
  B := Integer(FBindings[FBindingCount].Hash and Cardinal(Length(FPrefixHeads) - 1));
  FBindings[FBindingCount].Next := FPrefixHeads[B];
  FPrefixHeads[B] := FBindingCount;
  Inc(FBindingCount);
  if FBindingCount > 2 * Length(FPrefixHeads) then
    RebuildPrefixHeads(4 * Integer(Length(FPrefixHeads)));
end;

procedure TLandrixXmlReader.CheckDuplicates(Expanded: Boolean);
var
  I, J, Size, Slot: Integer;
  H: Cardinal;

  function Same(A, B: Integer): Boolean;
  begin
    { the local names first; URIs of the same binding share their bytes }
    if Expanded then
      Result := SameBytes(FAttrs[A].NameP + FAttrs[A].ColonPos + 1, FAttrs[A].NameLen - FAttrs[A].ColonPos - 1,
          FAttrs[B].NameP + FAttrs[B].ColonPos + 1, FAttrs[B].NameLen - FAttrs[B].ColonPos - 1) and
        ((FAttrs[A].NsP = FAttrs[B].NsP) and (FAttrs[A].NsLen = FAttrs[B].NsLen) or
        (FAttrs[A].NsHash = FAttrs[B].NsHash) and
        SameBytes(FAttrs[A].NsP, FAttrs[A].NsLen, FAttrs[B].NsP, FAttrs[B].NsLen))
    else
      Result := SameBytes(FAttrs[A].NameP, FAttrs[A].NameLen, FAttrs[B].NameP, FAttrs[B].NameLen);
  end;

  function Relevant(A: Integer): Boolean;
  begin
    { expanded check: only prefixed, non-xmlns attributes can collide in a
      way the lexical check did not catch }
    Result := not Expanded or ((FAttrs[A].ColonPos >= 0) and not FAttrs[A].IsNsDecl);
  end;

  procedure Duplicate(A: Integer);
  begin
    if Expanded then
      Fail(xecNamespace, 'Duplicate attribute (same namespace and local name)', FAttrs[A].NameP)
    else
      Fail(xecSyntax, 'Duplicate attribute', FAttrs[A].NameP);
  end;

begin
  if FAttrCount < 2 then
    Exit;
  if FAttrCount < HashThreshold then
  begin
    for I := 1 to FAttrCount - 1 do
      if Relevant(I) then
        for J := 0 to I - 1 do
          if Relevant(J) and Same(I, J) then
            Duplicate(I);
    Exit;
  end;
  Size := 32;
  while Size < 2 * FAttrCount do
    Size := Size * 2;
  if Length(FHashTable) < Size then
    SetLength(FHashTable, Size);
  for I := 0 to Size - 1 do
    FHashTable[I] := -1;
  for I := 0 to FAttrCount - 1 do
  begin
    if not Relevant(I) then
      Continue;
    { salted (hash flooding); the URI hash is kept per binding, so a long
      URI is not hashed again for every attribute }
    if Expanded then
      H := LandrixXmlHashBytes(FAttrs[I].NameP + FAttrs[I].ColonPos + 1,
        FAttrs[I].NameLen - FAttrs[I].ColonPos - 1, FAttrs[I].NsHash)
    else
      H := LandrixXmlHashBytes(FAttrs[I].NameP, FAttrs[I].NameLen, LandrixXmlHashSalt);
    H := LandrixXmlHashFinish(H);
    FAttrs[I].Hash := H;
    Slot := Integer(H and Cardinal(Size - 1));
    while FHashTable[Slot] >= 0 do
    begin
      if (FAttrs[FHashTable[Slot]].Hash = H) and Same(I, FHashTable[Slot]) then
        Duplicate(I);
      Slot := (Slot + 1) and (Size - 1);
    end;
    FHashTable[Slot] := I;
  end;
end;

{ True if the attribute is a namespace declaration; returns the declared
  prefix (length 0 for the default namespace). }
function DeclaredPrefix(const Attr: TLandrixXmlReaderAttr; out PrefixP: PAnsiChar;
  out PrefixLen: Integer): Boolean;
begin
  PrefixP := Attr.NameP;
  PrefixLen := 0;
  Result := SpanEqualsAscii(Attr.NameP, Attr.NameLen, 'xmlns');
  if not Result and (Attr.ColonPos = 5) and SpanEqualsAscii(Attr.NameP, 5, 'xmlns') then
  begin
    PrefixP := Attr.NameP + 6;
    PrefixLen := Attr.NameLen - 6;
    Result := True;
  end;
end;

{ Declares the undeclared prefix of the name at NameP on the current
  element: a binding, and an attribute xmlns:PREFIX like one of the
  document. Returns the binding. }
function TLandrixXmlReader.AutoDeclare(NameP: PAnsiChar; PrefixLen: Integer): Integer;
var
  Prefix: TLandrixXmlUtf8;
begin
  Prefix := LandrixXmlSpanToUtf8(MakeSpan(NameP, PrefixLen));
  Result := FBindingCount;
  PushBinding(NameP, PrefixLen, LandrixXmlUndeclaredPrefixNamespace + Prefix);
  if FAutoCount = Length(FAutoNames) then
    SetLength(FAutoNames, 2 * FAutoCount + 4);
  FAutoNames[FAutoCount] := 'xmlns:' + Prefix;
  if FAttrCount = Length(FAttrs) then
    SetLength(FAttrs, 2 * FAttrCount + 4);
  FAttrs[FAttrCount].NameP := PAnsiChar(FAutoNames[FAutoCount]);
  FAttrs[FAttrCount].NameLen := PrefixLen + 6;
  FAttrs[FAttrCount].ColonPos := 5;
  FAttrs[FAttrCount].ValueP := PAnsiChar(FBindings[Result].Uri);
  FAttrs[FAttrCount].ValueLen := Length(FBindings[Result].Uri);
  FAttrs[FAttrCount].ValueOfs := -1;
  FAttrs[FAttrCount].NsP := LandrixXmlNamespaceXmlns;
  FAttrs[FAttrCount].NsLen := Length(LandrixXmlNamespaceXmlns);
  FAttrs[FAttrCount].NsBinding := -1;
  FAttrs[FAttrCount].IsNsDecl := True;
  Inc(FAutoCount);
  Inc(FAttrCount);
end;

procedure TLandrixXmlReader.ProcessNamespaces;
var
  I, B: Integer;
  Uri: TLandrixXmlUtf8;
  PrefixP: PAnsiChar;
  PrefixLen: Integer;
  E: ^TLandrixXmlReaderElement;
begin
  E := @FElems[FElemCount - 1];
  { 1. declarations }
  for I := 0 to FAttrCount - 1 do
  begin
    if not DeclaredPrefix(FAttrs[I], PrefixP, PrefixLen) then
      Continue;
    FAttrs[I].IsNsDecl := True;
    Uri := LandrixXmlSpanToUtf8(MakeSpan(FAttrs[I].ValueP, FAttrs[I].ValueLen));
    if SpanEqualsAscii(PrefixP, PrefixLen, 'xmlns') then
      Fail(xecNamespace, 'The prefix "xmlns" must not be declared', FAttrs[I].NameP);
    if SpanEqualsAscii(PrefixP, PrefixLen, 'xml') then
    begin
      if Uri <> LandrixXmlNamespaceXml then
        Fail(xecNamespace, 'The prefix "xml" must not be bound to another namespace', FAttrs[I].NameP);
    end
    else
    begin
      if (Uri = LandrixXmlNamespaceXml) or (Uri = LandrixXmlNamespaceXmlns) then
        Fail(xecNamespace, 'Reserved namespace name must not be declared', FAttrs[I].NameP);
      if (PrefixLen > 0) and (Uri = '') then
        Fail(xecNamespace, 'A prefix must not be bound to an empty namespace name', FAttrs[I].NameP);
    end;
    PushBinding(PrefixP, PrefixLen, Uri);
  end;
  { 2. element name }
  if E^.ColonPos >= 0 then
  begin
    if SpanEqualsAscii(E^.NameP, E^.ColonPos, 'xmlns') then
      Fail(xecNamespace, 'Element names must not have the prefix "xmlns"', E^.NameP);
    B := FindBinding(E^.NameP, E^.ColonPos);
    if (B < 0) and FAutoDeclare then
      B := AutoDeclare(E^.NameP, E^.ColonPos);
    if B < 0 then
      Fail(xecNamespace, 'Undeclared namespace prefix "' + LandrixXmlEscapeForMessage(
        LandrixXmlSpanToUtf8(MakeSpan(E^.NameP, E^.ColonPos)), 40) + '"', E^.NameP);
    NoteBinding(B);
  end
  else
    B := FindBinding(E^.NameP, 0);
  if B >= 0 then
  begin
    E^.NsP := PAnsiChar(FBindings[B].Uri);
    E^.NsLen := Length(FBindings[B].Uri);
    E^.NsBinding := B;
  end
  else
  begin
    E^.NsP := nil;
    E^.NsLen := 0;
    E^.NsBinding := -1;
  end;
  { 3. attribute names (those AutoDeclare adds are complete: the bound is
    that of the start) }
  for I := 0 to FAttrCount - 1 do
  begin
    if FAttrs[I].IsNsDecl then
    begin
      FAttrs[I].NsP := LandrixXmlNamespaceXmlns;
      FAttrs[I].NsLen := Length(LandrixXmlNamespaceXmlns);
      FAttrs[I].NsBinding := -1;
    end
    else if FAttrs[I].ColonPos >= 0 then
    begin
      B := FindBinding(FAttrs[I].NameP, FAttrs[I].ColonPos);
      if (B < 0) and FAutoDeclare then
        B := AutoDeclare(FAttrs[I].NameP, FAttrs[I].ColonPos);
      if B < 0 then
        Fail(xecNamespace, 'Undeclared namespace prefix "' + LandrixXmlEscapeForMessage(
          LandrixXmlSpanToUtf8(MakeSpan(FAttrs[I].NameP, FAttrs[I].ColonPos)), 40) + '"',
          FAttrs[I].NameP);
      NoteBinding(B);
      FAttrs[I].NsP := PAnsiChar(FBindings[B].Uri);
      FAttrs[I].NsLen := Length(FBindings[B].Uri);
      FAttrs[I].NsHash := FBindings[B].UriHash;
      FAttrs[I].NsBinding := B;
    end
    else
    begin
      FAttrs[I].NsP := nil;
      FAttrs[I].NsLen := 0;
      FAttrs[I].NsBinding := -1;
    end;
  end;
  CheckDuplicates(True);
end;

procedure TLandrixXmlReader.ReadStartTag;
var
  P, NameP, ValueStart: PAnsiChar;
  NameLen, I: Integer;
  HadSpace, NeedsDecode: Boolean;
  Quote: AnsiChar;
  E: ^TLandrixXmlReaderElement;
begin
  P := FCur + 1;
  NameP := P;
  NameLen := ScanName(P);
  if FElemCount >= FMaxDepth then
    Fail(xecLimit, 'Maximum nesting depth of ' + IntToStr(FMaxDepth) + ' exceeded', FCur);
  if FElemCount = Length(FElems) then
  begin
    if FElemCount = 0 then
      SetLength(FElems, 32)
    else
      SetLength(FElems, 2 * FElemCount);
  end;
  E := @FElems[FElemCount];
  E^.NameP := NameP;
  E^.NameLen := NameLen;
  E^.ColonPos := CheckQName(NameP, NameLen);
  E^.BindingTop := FBindingCount;
  FAttrCount := 0;
  FAutoCount := 0;
  while True do
  begin
    HadSpace := False;
    while P^ in SpaceChars do
    begin
      Inc(P);
      HadSpace := True;
    end;
    if P^ = '>' then
    begin
      Inc(P);
      Break;
    end;
    if (P^ = '/') and (P[1] = '>') then
    begin
      Inc(P, 2);
      FIsEmpty := True;
      Break;
    end;
    if P >= FEnd then
      Fail(xecSyntax, 'Unexpected end of input in start tag', P);
    if not HadSpace then
      Fail(xecSyntax, 'White space or end of tag expected', P);
    { attribute }
    if FAttrCount = Length(FAttrs) then
    begin
      if FAttrCount = 0 then
        SetLength(FAttrs, 16)
      else
        SetLength(FAttrs, 2 * FAttrCount);
    end;
    FAttrs[FAttrCount].NameP := P;
    FAttrs[FAttrCount].NameLen := ScanName(P);
    FAttrs[FAttrCount].ColonPos := CheckQName(FAttrs[FAttrCount].NameP, FAttrs[FAttrCount].NameLen);
    FAttrs[FAttrCount].IsNsDecl := False;
    while P^ in SpaceChars do
      Inc(P);
    if P^ <> '=' then
      Fail(xecSyntax, '"=" expected after attribute name', P);
    Inc(P);
    while P^ in SpaceChars do
      Inc(P);
    if (P^ <> '"') and (P^ <> '''') then
      Fail(xecSyntax, 'Quoted attribute value expected', P);
    Quote := P^;
    Inc(P);
    ValueStart := P;
    NeedsDecode := False;
    while P^ <> Quote do
    begin
      case P^ of
        '<':
          Fail(xecSyntax, '"<" is not allowed in attribute values', P);
        '&', #9, #10, #13:
          NeedsDecode := True;
        #0:
          if P >= FEnd then
            Fail(xecSyntax, 'Unterminated attribute value', ValueStart - 1)
          else
            CheckSpecialChar(P);
      else
        if (Ord(P^) < $20) or (P^ = #$EF) then
          CheckSpecialChar(P);
      end;
      Inc(P);
    end;
    if NeedsDecode then
    begin
      FAttrs[FAttrCount].ValueOfs := FScratch.Size;
      DecodeInto(ValueStart, P, dmAttribute);
      FAttrs[FAttrCount].ValueLen := FScratch.Size - FAttrs[FAttrCount].ValueOfs;
    end
    else
    begin
      FAttrs[FAttrCount].ValueOfs := -1;
      FAttrs[FAttrCount].ValueP := ValueStart;
      FAttrs[FAttrCount].ValueLen := Integer(P - ValueStart);
    end;
    Inc(P); { closing quote }
    { resolved once the start tag is complete; until then (an error in
      between) the attribute has no namespace, not the one of a slot reused
      from an earlier element }
    FAttrs[FAttrCount].NsP := nil;
    FAttrs[FAttrCount].NsLen := 0;
    FAttrs[FAttrCount].NsBinding := -1;
    Inc(FAttrCount);
  end;
  FCur := P;
  { the scratch buffer is complete: materialize decoded value pointers }
  for I := 0 to FAttrCount - 1 do
    if FAttrs[I].ValueOfs >= 0 then
      FAttrs[I].ValueP := FScratch.Data + FAttrs[I].ValueOfs;
  { pushed first: the element path of an error in a complete start tag
    (duplicate attribute, namespace error) ends with the element itself }
  Inc(FElemCount);
  CheckDuplicates(False);
  ProcessNamespaces;
  E := @FElems[FElemCount - 1];
  FToken := xttStartElement;
  FDepth := FElemCount - 1;
  FNameP := E^.NameP;
  FNameLen := E^.NameLen;
  FColonPos := E^.ColonPos;
  FNsP := E^.NsP;
  FNsLen := E^.NsLen;
  FNsBinding := E^.NsBinding;
  if FIsEmpty then
    FPendingEnd := True;
end;

procedure TLandrixXmlReader.SetEndToken;
var
  E: ^TLandrixXmlReaderElement;
begin
  E := @FElems[FElemCount - 1];
  FToken := xttEndElement;
  FDepth := FElemCount - 1;
  FNameP := E^.NameP;
  FNameLen := E^.NameLen;
  FColonPos := E^.ColonPos;
  FNsP := E^.NsP;
  FNsLen := E^.NsLen;
  FNsBinding := E^.NsBinding;
  FPendingPop := True;
end;

procedure TLandrixXmlReader.ReadEndTag;
var
  P, NameP: PAnsiChar;
  NameLen: Integer;
  E: ^TLandrixXmlReaderElement;
begin
  P := FCur + 2;
  NameP := P;
  NameLen := ScanName(P);
  while P^ in SpaceChars do
    Inc(P);
  if P^ <> '>' then
    Fail(xecSyntax, '">" expected at end of end tag', P);
  E := @FElems[FElemCount - 1];
  if not SameBytes(NameP, NameLen, E^.NameP, E^.NameLen) then
    Fail(xecSyntax, 'End tag "' + LandrixXmlEscapeForMessage(
      LandrixXmlSpanToUtf8(MakeSpan(NameP, NameLen)), 60) + '" does not match start tag "' +
      LandrixXmlEscapeForMessage(LandrixXmlSpanToUtf8(MakeSpan(E^.NameP, E^.NameLen)), 60) +
      '"', NameP);
  FCur := P + 1;
  SetEndToken;
end;

procedure TLandrixXmlReader.PopElement;
var
  I: Integer;
begin
  Dec(FElemCount);
  { newest first: each binding is the head of its bucket when it goes }
  for I := FBindingCount - 1 downto FElems[FElemCount].BindingTop do
  begin
    FPrefixHeads[Integer(FBindings[I].Hash and Cardinal(Length(FPrefixHeads) - 1))] := FBindings[I].Next;
    FBindings[I].Uri := '';
  end;
  FBindingCount := FElems[FElemCount].BindingTop;
  if FElemCount = 0 then
    FState := rsEpilog;
end;

function TLandrixXmlReader.ReadNext: Boolean;
var
  P: PAnsiChar;
begin
  Result := True;
  if FState in [rsProlog, rsEpilog] then
  begin
    P := FCur;
    while P^ in SpaceChars do
      Inc(P);
    FCur := P;
    FTokenStart := P;
    FDepth := 0;
    if P >= FEnd then
    begin
      if FState = rsProlog then
        Fail(xecSyntax, 'The document has no root element', P);
      FState := rsEnd;
      FToken := xttEndOfDocument;
      Result := False;
      Exit;
    end;
    if P^ <> '<' then
    begin
      if FState = rsProlog then
        Fail(xecSyntax, 'Text is not allowed before the root element', P)
      else
        Fail(xecSyntax, 'Text is not allowed after the root element', P);
    end;
    case P[1] of
      '?':
        ReadProcessingInstruction;
      '!':
        if (P[2] = '-') and (P[3] = '-') then
          ReadComment
        else if (FState = rsProlog) and not FHasDocType and
          SpanEqualsAscii(P, 9, '<!DOCTYPE') then
          ReadDocType
        else
          Fail(xecSyntax, 'Unexpected markup outside the root element', P);
      '/':
        Fail(xecSyntax, 'End tag without start tag', P);
    else
      if FState = rsEpilog then
        Fail(xecSyntax, 'Only one root element is allowed', P);
      FState := rsContent;
      ReadStartTag;
    end;
    Exit;
  end;

  { content }
  P := FCur;
  FTokenStart := P;
  FDepth := FElemCount;
  if P >= FEnd then
    Fail(xecSyntax, 'Unexpected end of input: element "' + LandrixXmlEscapeForMessage(
      LandrixXmlSpanToUtf8(MakeSpan(FElems[FElemCount - 1].NameP,
      FElems[FElemCount - 1].NameLen)), 60) + '" is not closed', P);
  if P^ <> '<' then
  begin
    ReadText;
    Exit;
  end;
  case P[1] of
    '/':
      ReadEndTag;
    '?':
      ReadProcessingInstruction;
    '!':
      if (P[2] = '-') and (P[3] = '-') then
        ReadComment
      else if SpanEqualsAscii(P, 9, '<![CDATA[') then
        ReadCData
      else
        Fail(xecSyntax, 'Unexpected markup in content', P);
  else
    ReadStartTag;
  end;
end;

function TLandrixXmlReader.Read: Boolean;
begin
  CheckLiveState;
  if FState = rsEnd then
  begin
    FToken := xttEndOfDocument;
    Result := False;
    Exit;
  end;
  { reset per-token data }
  FScratch.Clear;
  FAttrCount := 0;
  FIsEmpty := False;
  FIsWhitespace := False;
  FNameP := nil;
  FNameLen := 0;
  FColonPos := -1;
  FNsP := nil;
  FNsLen := 0;
  FNsBinding := -1;
  FValueP := nil;
  FValueLen := 0;
  FValueOfs := -1;
  try
    if FPendingPop then
    begin
      FPendingPop := False;
      PopElement;
    end;
    if FPendingEnd then
    begin
      FPendingEnd := False;
      FIsEmpty := True; { also on the end token of <x/> }
      SetEndToken;
      Result := True;
      Exit;
    end;
    if FState = rsInitial then
    begin
      FState := rsProlog;
      ReadXmlDeclaration;
    end;
    Result := ReadNext;
    if FValueOfs >= 0 then
      FValueP := FScratch.Data + FValueOfs;
  except
    FState := rsError;
    raise;
  end;
end;

procedure TLandrixXmlReader.Skip;
var
  D: Integer;
begin
  if (FToken <> xttStartElement) then
    Exit;
  D := FDepth;
  while Read do
    if (FToken = xttEndElement) and (FDepth = D) then
      Exit;
end;

function TLandrixXmlReader.ReadElementTextUtf8: TLandrixXmlUtf8;
var
  D, Len, Cap: Integer;
  S: TLandrixXmlSpan;
begin
  CheckLiveState;
  if FToken <> xttStartElement then
    raise ELandrixXmlError.CreateCode(xecInvalidOperation,
      'ReadElementText needs a start element');
  Result := '';
  D := FDepth;
  { the pieces (split by comments, PIs and CDATA sections) go into a
    buffer that doubles, so many pieces stay linear }
  Len := 0;
  while Read do
    case FToken of
      xttText, xttCData:
        begin
          S := GetValueSpan;
          if S.Len > 0 then
          begin
            if Int64(Len) + S.Len > MaxInt - 1 then
              raise ELandrixXmlError.CreateCode(xecLimit, 'Element text exceeds the buffer size limit');
            Cap := Length(Result);
            if Len + S.Len > Cap then
            begin
              if Cap < 64 then
                Cap := 64;
              while Cap < Len + S.Len do
              begin
                { beyond 1 GiB a quarter more, still geometric }
                if Cap <= MaxInt div 2 then
                  Cap := Cap * 2
                else if Cap <= MaxInt - 1 - Cap div 4 then
                  Inc(Cap, Cap div 4)
                else
                  Cap := MaxInt - 1;
              end;
              SetLength(Result, Cap);
            end;
            Move(S.P^, PAnsiChar(Result)[Len], S.Len);
            Inc(Len, S.Len);
          end;
        end;
      xttStartElement:
        raise ELandrixXmlError.CreateAt(xecUnexpectedElement, 'Element "' +
          LandrixXmlEscapeForMessage(NameUtf8, 60) + '" inside the text of "' +
          LandrixXmlEscapeForMessage(LandrixXmlSpanToUtf8(MakeSpan(
          FElems[D].NameP, FElems[D].NameLen)), 60) + '"', Line, Column, Offset);
      xttEndElement:
        if FDepth = D then
        begin
          SetLength(Result, Len);
          Exit;
        end;
    else
      ; { comments and processing instructions }
    end;
  SetLength(Result, Len);
end;

function TLandrixXmlReader.ReadElementTextW: TLandrixXmlWide;
begin
  Result := LandrixXmlUtf8ToWide(ReadElementTextUtf8);
end;

function TLandrixXmlReader.ReadElementText: string;
begin
  Result := LandrixXmlUtf8ToString(ReadElementTextUtf8);
end;

function TLandrixXmlReader.ElementPathUtf8: TLandrixXmlUtf8;
var
  I, J, Len: Integer;
  P, Q: PAnsiChar;
begin
  { no CheckLiveState: after an error the stack still describes where it
    happened }
  Len := 0;
  for I := 0 to FElemCount - 1 do
    Inc(Len, FElems[I].NameLen + 1);
  Result := '';
  if Len = 0 then
    Exit;
  SetLength(Result, Len);
  P := PAnsiChar(Result);
  for I := 0 to FElemCount - 1 do
  begin
    P^ := '/';
    Inc(P);
    { a plain loop: with Move, FPC 3.2.4 on aarch64-darwin reported note
      6058 (Move not inlined) here in some builds despite LandrixXml.inc }
    Q := FElems[I].NameP;
    for J := 0 to FElems[I].NameLen - 1 do
      P[J] := Q[J];
    Inc(P, FElems[I].NameLen);
  end;
end;

function TLandrixXmlReader.ElementPathW: TLandrixXmlWide;
begin
  Result := LandrixXmlUtf8ToWide(ElementPathUtf8);
end;

function TLandrixXmlReader.ElementPath: string;
begin
  Result := LandrixXmlUtf8ToString(ElementPathUtf8);
end;

procedure TLandrixXmlReader.Run(Handler: TLandrixXmlHandler);
begin
  while Read do
    case FToken of
      xttStartElement: Handler.StartElement(Self);
      xttEndElement: Handler.EndElement(Self);
      xttText: Handler.Text(Self);
      xttCData: Handler.CData(Self);
      xttComment: Handler.Comment(Self);
      xttProcessingInstruction: Handler.ProcessingInstruction(Self);
      xttDocumentType: Handler.DocumentType(Self);
    else
      { xttNone and xttEndOfDocument do not occur inside the loop }
    end;
  Handler.EndDocument(Self);
end;

{ --- accessors --------------------------------------------------------------- }

function TLandrixXmlReader.GetValueSpan: TLandrixXmlSpan;
begin
  Result := MakeSpan(FValueP, FValueLen);
end;

function TLandrixXmlReader.GetNameSpan: TLandrixXmlSpan;
begin
  Result := MakeSpan(FNameP, FNameLen);
end;

function TLandrixXmlReader.GetPrefixSpan: TLandrixXmlSpan;
begin
  if FColonPos >= 0 then
    Result := MakeSpan(FNameP, FColonPos)
  else
    Result := MakeSpan(FNameP, 0);
end;

function TLandrixXmlReader.GetLocalNameSpan: TLandrixXmlSpan;
begin
  Result := MakeSpan(FNameP + FColonPos + 1, FNameLen - FColonPos - 1);
end;

function TLandrixXmlReader.GetNamespaceUriSpan: TLandrixXmlSpan;
begin
  Result := MakeSpan(FNsP, FNsLen);
end;

function TLandrixXmlReader.NameUtf8: TLandrixXmlUtf8;
begin
  Result := LandrixXmlSpanToUtf8(GetNameSpan);
end;

function TLandrixXmlReader.PrefixUtf8: TLandrixXmlUtf8;
begin
  Result := LandrixXmlSpanToUtf8(GetPrefixSpan);
end;

function TLandrixXmlReader.LocalNameUtf8: TLandrixXmlUtf8;
begin
  Result := LandrixXmlSpanToUtf8(GetLocalNameSpan);
end;

{ The binding's string itself where there is one: no copy, and callers
  that keep it can tell the same URI by its pointer. }
function TLandrixXmlReader.NamespaceUriUtf8: TLandrixXmlUtf8;
begin
  if FNsBinding >= 0 then
    Result := FBindings[FNsBinding].Uri
  else
    Result := LandrixXmlSpanToUtf8(GetNamespaceUriSpan);
end;

function TLandrixXmlReader.ValueUtf8: TLandrixXmlUtf8;
begin
  Result := LandrixXmlSpanToUtf8(GetValueSpan);
end;

function TLandrixXmlReader.LocalNameW: TLandrixXmlWide;
begin
  Result := LandrixXmlUtf8ToWide(LocalNameUtf8);
end;

function TLandrixXmlReader.NamespaceUriW: TLandrixXmlWide;
begin
  Result := LandrixXmlUtf8ToWide(NamespaceUriUtf8);
end;

function TLandrixXmlReader.ValueW: TLandrixXmlWide;
begin
  Result := LandrixXmlUtf8ToWide(ValueUtf8);
end;

function TLandrixXmlReader.Name: string;
begin
  Result := LandrixXmlUtf8ToString(NameUtf8);
end;

function TLandrixXmlReader.LocalName: string;
begin
  Result := LandrixXmlUtf8ToString(LocalNameUtf8);
end;

function TLandrixXmlReader.NamespaceUri: string;
begin
  Result := LandrixXmlUtf8ToString(NamespaceUriUtf8);
end;

function TLandrixXmlReader.Value: string;
begin
  Result := LandrixXmlUtf8ToString(ValueUtf8);
end;

procedure TLandrixXmlReader.CheckAttrIndex(Index: Integer);
begin
  if (Index < 0) or (Index >= FAttrCount) then
    raise ELandrixXmlError.CreateCode(xecInvalidArgument,
      'Attribute index out of range: ' + IntToStr(Index));
end;

function TLandrixXmlReader.AttributeNameSpan(Index: Integer): TLandrixXmlSpan;
begin
  CheckAttrIndex(Index);
  Result := MakeSpan(FAttrs[Index].NameP, FAttrs[Index].NameLen);
end;

function TLandrixXmlReader.AttributePrefixSpan(Index: Integer): TLandrixXmlSpan;
begin
  CheckAttrIndex(Index);
  if FAttrs[Index].ColonPos >= 0 then
    Result := MakeSpan(FAttrs[Index].NameP, FAttrs[Index].ColonPos)
  else
    Result := MakeSpan(FAttrs[Index].NameP, 0);
end;

function TLandrixXmlReader.AttributeLocalNameSpan(Index: Integer): TLandrixXmlSpan;
begin
  CheckAttrIndex(Index);
  Result := MakeSpan(FAttrs[Index].NameP + FAttrs[Index].ColonPos + 1,
    FAttrs[Index].NameLen - FAttrs[Index].ColonPos - 1);
end;

function TLandrixXmlReader.AttributeNamespaceUriSpan(Index: Integer): TLandrixXmlSpan;
begin
  CheckAttrIndex(Index);
  Result := MakeSpan(FAttrs[Index].NsP, FAttrs[Index].NsLen);
end;

function TLandrixXmlReader.AttributeValueSpan(Index: Integer): TLandrixXmlSpan;
begin
  CheckAttrIndex(Index);
  Result := MakeSpan(FAttrs[Index].ValueP, FAttrs[Index].ValueLen);
end;

function TLandrixXmlReader.AttributeNameUtf8(Index: Integer): TLandrixXmlUtf8;
begin
  Result := LandrixXmlSpanToUtf8(AttributeNameSpan(Index));
end;

function TLandrixXmlReader.AttributeLocalNameUtf8(Index: Integer): TLandrixXmlUtf8;
begin
  Result := LandrixXmlSpanToUtf8(AttributeLocalNameSpan(Index));
end;

function TLandrixXmlReader.AttributeNamespaceUriUtf8(Index: Integer): TLandrixXmlUtf8;
begin
  CheckAttrIndex(Index);
  if FAttrs[Index].NsBinding >= 0 then
    Result := FBindings[FAttrs[Index].NsBinding].Uri
  else
    Result := LandrixXmlSpanToUtf8(AttributeNamespaceUriSpan(Index));
end;

function TLandrixXmlReader.AttributeValueUtf8(Index: Integer): TLandrixXmlUtf8;
begin
  Result := LandrixXmlSpanToUtf8(AttributeValueSpan(Index));
end;

function TLandrixXmlReader.AttributeValueW(Index: Integer): TLandrixXmlWide;
begin
  Result := LandrixXmlUtf8ToWide(AttributeValueUtf8(Index));
end;

function TLandrixXmlReader.AttributeValue(Index: Integer): string;
begin
  Result := LandrixXmlUtf8ToString(AttributeValueUtf8(Index));
end;

function TLandrixXmlReader.IsNamespaceDeclaration(Index: Integer): Boolean;
begin
  CheckAttrIndex(Index);
  Result := FAttrs[Index].IsNsDecl;
end;

function TLandrixXmlReader.AttributeIndex(const NamespaceUri,
  LocalName: TLandrixXmlUtf8): Integer;
var
  I: Integer;
begin
  for I := 0 to FAttrCount - 1 do
    if SameBytes(FAttrs[I].NsP, FAttrs[I].NsLen, PAnsiChar(NamespaceUri), Length(NamespaceUri)) and
      SameBytes(FAttrs[I].NameP + FAttrs[I].ColonPos + 1, FAttrs[I].NameLen - FAttrs[I].ColonPos - 1,
        PAnsiChar(LocalName), Length(LocalName)) then
    begin
      Result := I;
      Exit;
    end;
  Result := -1;
end;

function TLandrixXmlReader.LookupNamespace(const Prefix: TLandrixXmlUtf8;
  out Uri: TLandrixXmlUtf8): Boolean;
var
  B: Integer;
begin
  if Prefix = 'xmlns' then
  begin
    { bound by definition (Namespaces in XML 1.0, section 3) }
    Uri := LandrixXmlNamespaceXmlns;
    Result := True;
    Exit;
  end;
  B := FindBinding(PAnsiChar(Prefix), Length(Prefix));
  Result := B >= 0;
  if Result then
  begin
    NoteBinding(B);
    Uri := FBindings[B].Uri;
  end
  else
    Uri := '';
  { an empty default namespace means "no default namespace" }
  if Result and (Length(Prefix) = 0) and (Uri = '') then
    Result := False;
end;

end.
