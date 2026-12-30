{ LandrixXml - dependency-free XML library for Delphi and Free Pascal.

  Copyright (c) 2026 Landrix Software
  Licensed under the MIT License. See the LICENSE file in the project root
  or https://opensource.org/licenses/MIT for the full license text.

  A read-only tree of a document for XPath: the nodes of the XPath data
  model in flat arrays, numbered in document order. It is built once,
  from the pull reader or from a loaded DOM, and does not change; a DOM
  changed afterwards needs a new tree. Every accessor but LocationPathUtf8,
  PathUtf8 and LocationPathLength only reads, so threads may share a tree
  they do not ask for location paths (these compute sibling positions when
  first needed; so does fn:path in an evaluator), or any tree after
  PreparePaths.

  Node 0 is the document node, except in a tree built with BeginBuild
  without one: there node 0 is the only node without a parent (an
  element, attribute, text, comment or processing instruction, as XSLT
  constructs them in a variable). An element is followed by its attributes,
  then its children, as XPath orders them; SubtreeEnd is the last node
  below it, so every axis is a loop over index ranges. Namespace
  declarations are not attributes (the tree keeps them for
  LookupNamespace and InScopePrefixesUtf8); adjacent text and CDATA form one text
  node; white space is kept (as Saxon keeps it), except around the value
  of xml:id, which Saxon trims (it does not collapse the spaces inside
  as XDM does); comments and processing
  instructions are nodes; text outside the root element and the document
  type are not. Names are numbered: nodes with the same namespace URI and
  local name have the same ExpandedName, so a name test compares
  integers.

  Built from a DOM, every node keeps its DOM node (an attribute the
  element and the attribute index, a merged text node the first part);
  the tree then shows what the DOM holds (but xml:id trimmed; comments
  only if it kept them,
  white space as its WhitespaceMode left it): a tree as Saxon builds it
  needs a DOM loaded with the defaults (comments and processing
  instructions kept, xwmPreserve).

  The strings are UTF-8 (the accessors end in Utf8, as in the reader and
  the DOM). After a load that fails the tree is empty (only the document
  node). }

unit LandrixXmlXPathTree;

{$I LandrixXml.inc}

interface

uses
  SysUtils,
  Classes,
  LandrixXmlBase,
  LandrixXmlReader,
  LandrixXmlDom;

{$IFDEF FPC}
  { again below the uses clause: FPC 3.2.4 on aarch64-darwin reported note
    6058 for the Move calls below although LandrixXml.inc switches it off
    (seen in the Mac build of a program that uses this unit first) }
  {$WARN 6058 OFF}
{$ENDIF}

type
  TLandrixXmlXPathNodeKind = (xnkDocument, xnkElement, xnkAttribute, xnkText, xnkComment,
    xnkProcessingInstruction);

  { Internal, public only because Delphi 6 has no nested types. }
  TLandrixXmlXPathIntArray = array of Integer;
  TLandrixXmlXPathKindArray = array of TLandrixXmlXPathNodeKind;
  TLandrixXmlXPathDomArray = array of TLandrixXmlNode;

  TLandrixXmlXPathTree = class
  private
    FCount: Integer;
    FKinds: TLandrixXmlXPathKindArray;
    FParents: TLandrixXmlXPathIntArray;
    FNexts: TLandrixXmlXPathIntArray;
    FEnds: TLandrixXmlXPathIntArray;
    FAttrCounts: TLandrixXmlXPathIntArray;
    FNameIds: TLandrixXmlXPathIntArray;
    FValues: TLandrixXmlUtf8Array;
    FLines: TLandrixXmlXPathIntArray;
    FColumns: TLandrixXmlXPathIntArray;
    FDomNodes: TLandrixXmlXPathDomArray;
    FDomAttrs: TLandrixXmlXPathIntArray;
    FBaseUri: TLandrixXmlUtf8;
    FAutoDeclare: Boolean;
    { the first namespace declaration of an element, -1 if none; the
      declarations of an element are consecutive (FDeclOwners) }
    FDeclFirsts: TLandrixXmlXPathIntArray;
    FDeclCount: Integer;
    FDeclOwners: TLandrixXmlXPathIntArray;
    FDeclPrefixes: TLandrixXmlUtf8Array;
    FDeclUris: TLandrixXmlUtf8Array;
    { the position among the siblings of the same kind and name, computed
      for all children of a parent when first needed; 0 = not yet }
    FPositions: TLandrixXmlXPathIntArray;
    { counters per expanded name for ComputePositions, all 0 between calls
      (only the entries a call used are reset, so a call costs the number
      of children, not the number of names) }
    FPositionElements: TLandrixXmlXPathIntArray;
    FPositionInstructions: TLandrixXmlXPathIntArray;
    { names: local name, namespace URI and prefix per name id; the
      expanded name id shared by names that differ only in the prefix }
    FNameCount: Integer;
    FNameLocals: TLandrixXmlUtf8Array;
    FNameUris: TLandrixXmlUtf8Array;
    FNamePrefixes: TLandrixXmlUtf8Array;
    FNameExpanded: TLandrixXmlXPathIntArray;
    FExpandedCount: Integer;
    FNameKeys: TLandrixXmlUtf8Array;
    FNameSlots: TLandrixXmlXPathIntArray;
    FExpandedKeys: TLandrixXmlUtf8Array;
    { each namespace URI once: the name tables key on its id (UriKey), so
      many names in one long URI do not each keep and hash a copy }
    FUris: TLandrixXmlUtf8Array;
    FUriSlots: TLandrixXmlXPathIntArray;
    { the same URIs by the address of their string (id + 1, 0 = free): a
      reader hands out one string per URI, so a long URI is not hashed
      again for every element }
    FUriPtrSlots: TLandrixXmlXPathIntArray;
    FUriCount: Integer;
    FExpandedSlots: TLandrixXmlXPathIntArray;
    { building }
    FStack: TLandrixXmlXPathIntArray;
    FLastChild: TLandrixXmlXPathIntArray;
    FDepth: Integer;
    { BeginBuild was called, EndBuild not yet; FBuildDocument: with a
      document node }
    FBuilding: Boolean;
    FBuildDocument: Boolean;
    { the text node that adjacent text is still appended to (-1 = none):
      its value grows by doubling and holds FTextLen bytes; FlushText cuts
      it to that length before anything else is added or read }
    FTextNode: Integer;
    FTextLen: Integer;
    procedure FlushText;
    procedure CheckBuild(Top: Boolean);
    function NameId(const NamespaceUri, Prefix, LocalName: TLandrixXmlUtf8): Integer;
    function LookupExpanded(const Key: TLandrixXmlUtf8; Add: Boolean): Integer;
    function UriId(const NamespaceUri: TLandrixXmlUtf8; Add: Boolean): Integer;
    procedure AddUriPointer(Id: Integer);
    function NewNode(Kind: TLandrixXmlXPathNodeKind; Line, Column: Integer): Integer;
    procedure AddChild(Kind: TLandrixXmlXPathNodeKind; Line, Column: Integer; out Index: Integer);
    procedure AddText(const Value: TLandrixXmlUtf8; Line, Column: Integer; DomNode: TLandrixXmlNode);
    procedure StartElement(const NamespaceUri, Prefix, LocalName: TLandrixXmlUtf8; Line, Column: Integer;
      DomNode: TLandrixXmlNode);
    procedure AddAttribute(const NamespaceUri, Prefix, LocalName, Value: TLandrixXmlUtf8;
      DomNode: TLandrixXmlNode; DomIndex: Integer);
    procedure AddDeclaration(const Prefix, NamespaceUri: TLandrixXmlUtf8);
    procedure EndElement;
    procedure Finish;
    function DeclarationIndex(Element: Integer; const Prefix: TLandrixXmlUtf8): Integer;
    function NamedPrefixUri(Element: Integer; const Prefix: TLandrixXmlUtf8;
      out NamespaceUri: TLandrixXmlUtf8): Boolean;
    function ElementOf(Index: Integer): Integer;
    procedure ComputePositions(Parent: Integer);
    function GetKind(Index: Integer): TLandrixXmlXPathNodeKind;
    function GetParent(Index: Integer): Integer;
    function GetNextSibling(Index: Integer): Integer;
    function GetSubtreeEnd(Index: Integer): Integer;
    function GetAttributeCount(Index: Integer): Integer;
    function GetExpandedName(Index: Integer): Integer;
    function GetNameNumber(Index: Integer): Integer;
    function GetLine(Index: Integer): Integer;
    function GetColumn(Index: Integer): Integer;
    function GetDomNode(Index: Integer): TLandrixXmlNode;
    function GetDomAttributeIndex(Index: Integer): Integer;
    { one step of a path, without the leading slash }
    function PathSegment(Index: Integer; FnPath: Boolean): TLandrixXmlUtf8;
    { LocationPathUtf8, or with FnPath PathUtf8 }
    function BuildPath(Index: Integer; FnPath: Boolean): TLandrixXmlUtf8;
  public
    constructor Create;
    { a tree with nothing but the document node, as after Create }
    procedure Clear;
    { Reads the document (positions: start of each node; an attribute has
      the position of its element). Malformed XML raises ELandrixXmlError
      and leaves the tree empty. }
    procedure LoadFromReader(Reader: TLandrixXmlReader);
    procedure LoadFromFile(const FileName: string);
    procedure LoadFromUtf8(const S: TLandrixXmlUtf8);
    { For LoadFromFile and LoadFromUtf8 as TLandrixXmlReader.
      AutoDeclareNamespaces: an undeclared prefix is no error but gets a
      declaration (a reader or a document given to the other loads has an
      option of its own). False unless set. }
    property AutoDeclareNamespaces: Boolean read FAutoDeclare write FAutoDeclare;
    { The tree of a loaded document, with its DOM nodes (see the unit
      header for the DOM options that change it). }
    procedure LoadFromDocument(Document: TLandrixXmlDocument);
    { The base URI of the document node (fn:base-uri), '' for none.
      LoadFromFile sets it to the file URI as Saxon gives it
      (file:/D:/x/y.xml, file:/home/x/y.xml), every other load resets
      it; set it after loading for a document of a known origin, and not
      while an evaluator uses the tree. For the evaluator's own tree it is
      also the document URI (fn:document-uri), and doc() with this URI
      returns the tree's document node (unless a document was added with
      the same URI: that one wins). The URI a document is added with
      (TLandrixXmlXPathEvaluator.AddDocument) is only the name document()
      finds it by, not its base URI. }
    property BaseUri: TLandrixXmlUtf8 read FBaseUri write FBaseUri;
    { the number of nodes, at least 1 (the document node) }
    property Count: Integer read FCount;
    property Kind[Index: Integer]: TLandrixXmlXPathNodeKind read GetKind;
    { -1 for the document node }
    property Parent[Index: Integer]: Integer read GetParent;
    { the next child of the same parent; -1 if none and for attributes }
    property NextSibling[Index: Integer]: Integer read GetNextSibling;
    { the last node of the subtree (attributes included), Index if none }
    property SubtreeEnd[Index: Integer]: Integer read GetSubtreeEnd;
    property AttributeCount[Index: Integer]: Integer read GetAttributeCount;
    { the first child that is not an attribute; -1 if none }
    function FirstChild(Index: Integer): Integer;
    { the root element; -1 for an empty tree and a tree without document
      node }
    function DocumentElement: Integer;
    { an integer for namespace URI plus local name, -1 for unnamed nodes;
      the name of a processing instruction is its target }
    property ExpandedName[Index: Integer]: Integer read GetExpandedName;
    { an integer for prefix, namespace URI and local name together, -1 for
      unnamed nodes: nodes of one tree with the same one have the same
      name() and local-name() }
    property NameNumber[Index: Integer]: Integer read GetNameNumber;
    { the id of the expanded name, -1 if no node of the tree has it }
    function FindExpandedName(const NamespaceUri, LocalName: TLandrixXmlUtf8): Integer;
    function LocalNameUtf8(Index: Integer): TLandrixXmlUtf8;
    function NamespaceUriUtf8(Index: Integer): TLandrixXmlUtf8;
    function PrefixUtf8(Index: Integer): TLandrixXmlUtf8;
    { the name as written in the document (prefix:local) }
    function NameUtf8(Index: Integer): TLandrixXmlUtf8;
    { the value of an attribute, text, comment or processing instruction;
      '' for elements and the document }
    function ValueUtf8(Index: Integer): TLandrixXmlUtf8;
    { Length(ValueUtf8(Index)) in bytes, also while a text node is being
      built (without cutting its spare capacity) }
    function ValueLength(Index: Integer): Integer;
    { XPath's string value: for elements and the document the text of
      all descendant text nodes }
    function StringValueUtf8(Index: Integer): TLandrixXmlUtf8;
    { The location as SchXslt writes it: per step Q, the namespace URI in
      curly brackets, the local name and [n] for an element, the same with
      a leading @ and no [n] for an attribute, text()[n], comment()[n] and
      processing-instruction("name")[n]; n counts the preceding siblings
      of the same kind (and name), starting at 1. }
    function LocationPathUtf8(Index: Integer): TLandrixXmlUtf8;
    { The length of LocationPathUtf8 in bytes, without building the path:
      it grows with the depth times the length of the names and namespace
      URIs, which a document chooses. }
    function LocationPathLength(Index: Integer): Int64;
    { fn:path of XPath 3.0: as LocationPathUtf8, but an attribute in no
      namespace is @ and its local name, and a processing instruction
      processing-instruction(name)[n] without quotes. }
    function PathUtf8(Index: Integer): TLandrixXmlUtf8;
    property Line[Index: Integer]: Integer read GetLine;
    property Column[Index: Integer]: Integer read GetColumn;
    { nil when the tree was read from a reader }
    property DomNode[Index: Integer]: TLandrixXmlNode read GetDomNode;
    { the attribute's index in DomNode, -1 for other nodes }
    property DomAttributeIndex[Index: Integer]: Integer read GetDomAttributeIndex;
    { The namespace bound to Prefix ('' = default namespace) in the scope
      of an element (an attribute: of its element): the nearest
      declaration; "xml" is always bound, "xmlns" never (unlike the
      reader and the DOM); xmlns="" undeclares the default namespace.
      Without a declaration the prefix of the name of the element or of
      one of its attributes counts, here or at an ancestor (a DOM may
      have lost an xmlns attribute; a name in no namespace does not
      undeclare the default namespace). False for other nodes and an
      unbound prefix (NamespaceUri ''). }
    function LookupNamespace(Index: Integer; const Prefix: TLandrixXmlUtf8;
      out NamespaceUri: TLandrixXmlUtf8): Boolean;
    { The prefixes LookupNamespace binds for this node, each once, '' for
      a default namespace, "xml" included; the order is stable but not
      part of the contract. Empty for nodes that are no element or
      attribute. }
    function InScopePrefixesUtf8(Index: Integer): TLandrixXmlUtf8Array;
    { The same prefixes with the URIs LookupNamespace returns for them
      (Uris[I] for Prefixes[I]), in one pass: linear in the declarations
      in scope. }
    procedure InScopeNamespacesUtf8(Index: Integer; out Prefixes, Uris: TLandrixXmlUtf8Array);
    { Building a tree from constructed nodes (for the XSLT units; not part
      of the documented API yet). BeginBuild empties the tree; with
      DocumentNode node 0 is a document node and the nodes added at the
      top are its children (text included), without it the first node
      added is node 0 and no other node may be added at the top. The
      calls follow document order: an element's namespaces and
      attributes come before its children. Built nodes have line and
      column 0. A call out of order raises ELandrixXmlError
      (xecInvalidOperation) and leaves the tree unusable until the next
      BeginBuild or load. }
    procedure BeginBuild(DocumentNode: Boolean);
    { the namespace declarations of an element itself, in the order they
      were added ('' = default namespace, an empty URI undeclares it) }
    procedure GetDeclarations(Index: Integer; out Prefixes, Uris: TLandrixXmlUtf8Array);
    procedure BuildStartElement(const NamespaceUri, Prefix, LocalName: TLandrixXmlUtf8);
    { a namespace declaration of the element just started }
    procedure BuildNamespace(const Prefix, NamespaceUri: TLandrixXmlUtf8);
    { an attribute of the element just started, or the node at the top }
    procedure BuildAttribute(const NamespaceUri, Prefix, LocalName, Value: TLandrixXmlUtf8);
    { adjacent text is merged; empty text adds nothing, except as the node
      at the top of a tree without document node }
    procedure BuildText(const Value: TLandrixXmlUtf8);
    procedure BuildComment(const Value: TLandrixXmlUtf8);
    procedure BuildProcessingInstruction(const Target, Value: TLandrixXmlUtf8);
    procedure BuildEndElement;
    procedure EndBuild;
    { frees the space kept for more nodes: for many small trees }
    procedure TrimSpace;
    { computes what LocationPathUtf8, PathUtf8 and LocationPathLength need,
      so that threads that share the tree may call them }
    procedure PreparePaths;
  end;

{ A file name as LoadFromFile sets BaseUri (file:/D:/x/y.xml); for the
  XSLT units, not part of the documented API yet. }
function LandrixXmlFileUri(const FileName: string): TLandrixXmlUtf8;

{ The number of bytes of the C1 control character (U+0080..U+009F) or
  Unicode space separator (U+00A0, U+1680, U+2000..U+200A, U+2028, U+2029,
  U+202F, U+205F, U+3000) at S[Index], 0 for another character; for the
  XPath units, not part of the documented API. }
function LandrixXmlUnicodeSpaceAt(const S: TLandrixXmlUtf8; Index: Integer): Integer;

implementation

const
  { the top of a tree without document node in a path }
  PathRootCall = 'Q{http://www.w3.org/2005/xpath-functions}root()';

{ --- name tables: open addressing over string keys ---------------------- }

{ Salted: the keys come from documents (hash flooding). }
function KeyHash(const Key: TLandrixXmlUtf8): Cardinal;
begin
  Result := LandrixXmlHashFinish(LandrixXmlHashBytes(PAnsiChar(Key), Length(Key), LandrixXmlHashSalt));
end;

{ The id of a URI as the four bytes that start a name key. }
function UriKey(Id: Integer): TLandrixXmlUtf8;
begin
  Result := '';
  SetLength(Result, 4);
  Move(Pointer(@Id)^, PAnsiChar(Result)^, 4);
end;

{ Finds Key in Keys/Slots (slot value = id + 1, 0 = free); returns the
  slot index. }
function FindSlot(const Keys: TLandrixXmlUtf8Array; const Slots: TLandrixXmlXPathIntArray;
  const Key: TLandrixXmlUtf8): Integer;
var
  Mask: Integer;
begin
  Mask := Integer(Length(Slots)) - 1;
  Result := Integer(KeyHash(Key) and Cardinal(Mask));
  while (Slots[Result] <> 0) and (Keys[Slots[Result] - 1] <> Key) do
    Result := (Result + 1) and Mask;
end;

procedure Rehash(var Keys: TLandrixXmlUtf8Array; var Slots: TLandrixXmlXPathIntArray; Count: Integer);
var
  I, S: Integer;
begin
  SetLength(Slots, 2 * Length(Slots));
  for I := 0 to Integer(Length(Slots)) - 1 do
    Slots[I] := 0;
  for I := 0 to Count - 1 do
  begin
    S := FindSlot(Keys, Slots, Keys[I]);
    Slots[S] := I + 1;
  end;
end;

{ --- TLandrixXmlXPathTree ---------------------------------------------- }

constructor TLandrixXmlXPathTree.Create;
begin
  inherited Create;
  Clear;
end;

procedure TLandrixXmlXPathTree.Clear;
var
  I: Integer;
begin
  FCount := 0;
  FBaseUri := '';
  FKinds := nil;
  FParents := nil;
  FNexts := nil;
  FEnds := nil;
  FAttrCounts := nil;
  FNameIds := nil;
  FValues := nil;
  FLines := nil;
  FColumns := nil;
  FDomNodes := nil;
  FDomAttrs := nil;
  FDeclFirsts := nil;
  FDeclCount := 0;
  FDeclOwners := nil;
  FDeclPrefixes := nil;
  FDeclUris := nil;
  FNameCount := 0;
  FNameLocals := nil;
  FNameUris := nil;
  FNamePrefixes := nil;
  FNameExpanded := nil;
  FExpandedCount := 0;
  FNameKeys := nil;
  FExpandedKeys := nil;
  FUris := nil;
  FUriCount := 0;
  SetLength(FUriPtrSlots, 64);
  for I := 0 to 63 do
    FUriPtrSlots[I] := 0;
  SetLength(FUriSlots, 64);
  for I := 0 to 63 do
    FUriSlots[I] := 0;
  SetLength(FNameSlots, 64);
  SetLength(FExpandedSlots, 64);
  for I := 0 to 63 do
  begin
    FNameSlots[I] := 0;
    FExpandedSlots[I] := 0;
  end;
  FStack := nil;
  FLastChild := nil;
  FDepth := 0;
  FBuilding := False;
  FBuildDocument := False;
  FPositions := nil;
  FPositionElements := nil;
  FPositionInstructions := nil;
  FTextNode := -1;
  FTextLen := 0;
  NewNode(xnkDocument, 1, 1);
end;

function TLandrixXmlXPathTree.LookupExpanded(const Key: TLandrixXmlUtf8; Add: Boolean): Integer;
var
  S: Integer;
begin
  S := FindSlot(FExpandedKeys, FExpandedSlots, Key);
  if FExpandedSlots[S] <> 0 then
  begin
    Result := FExpandedSlots[S] - 1;
    Exit;
  end;
  if not Add then
  begin
    Result := -1;
    Exit;
  end;
  if FExpandedCount = Length(FExpandedKeys) then
    SetLength(FExpandedKeys, 2 * FExpandedCount + 16);
  FExpandedKeys[FExpandedCount] := Key;
  Result := FExpandedCount;
  Inc(FExpandedCount);
  FExpandedSlots[S] := FExpandedCount;
  if 2 * FExpandedCount > Length(FExpandedSlots) then
    Rehash(FExpandedKeys, FExpandedSlots, FExpandedCount);
end;

{ A slot for the address P (the low 32 bits are enough). }
function PointerSlot(P: Pointer; Mask: Integer): Integer;
var
  Low: Cardinal;
begin
  Low := 0;
  Move(Pointer(@P)^, Low, 4);
  Result := Integer(LandrixXmlHashFinish(Low) and Cardinal(Mask));
end;

procedure TLandrixXmlXPathTree.AddUriPointer(Id: Integer);
var
  S, Mask: Integer;
begin
  Mask := Integer(Length(FUriPtrSlots)) - 1;
  S := PointerSlot(Pointer(FUris[Id]), Mask);
  while FUriPtrSlots[S] <> 0 do
    S := (S + 1) and Mask;
  FUriPtrSlots[S] := Id + 1;
end;

function TLandrixXmlXPathTree.UriId(const NamespaceUri: TLandrixXmlUtf8; Add: Boolean): Integer;
var
  S, Mask, I: Integer;
begin
  if NamespaceUri <> '' then
  begin
    Mask := Integer(Length(FUriPtrSlots)) - 1;
    S := PointerSlot(Pointer(NamespaceUri), Mask);
    while FUriPtrSlots[S] <> 0 do
    begin
      if Pointer(FUris[FUriPtrSlots[S] - 1]) = Pointer(NamespaceUri) then
      begin
        Result := FUriPtrSlots[S] - 1;
        Exit;
      end;
      S := (S + 1) and Mask;
    end;
  end;
  S := FindSlot(FUris, FUriSlots, NamespaceUri);
  if FUriSlots[S] <> 0 then
  begin
    Result := FUriSlots[S] - 1;
    Exit;
  end;
  Result := -1;
  if not Add then
    Exit;
  if FUriCount = Length(FUris) then
    SetLength(FUris, 2 * FUriCount + 8);
  FUris[FUriCount] := NamespaceUri;
  Result := FUriCount;
  Inc(FUriCount);
  FUriSlots[S] := FUriCount;
  if 2 * FUriCount > Length(FUriSlots) then
  begin
    Rehash(FUris, FUriSlots, FUriCount);
    SetLength(FUriPtrSlots, Length(FUriSlots));
    for I := 0 to Integer(Length(FUriPtrSlots)) - 1 do
      FUriPtrSlots[I] := 0;
    for I := 0 to FUriCount - 1 do
      if FUris[I] <> '' then
        AddUriPointer(I);
  end
  else if NamespaceUri <> '' then
    AddUriPointer(Result);
end;

function TLandrixXmlXPathTree.NameId(const NamespaceUri, Prefix, LocalName: TLandrixXmlUtf8): Integer;
var
  Key, Uri: TLandrixXmlUtf8;
  S, U: Integer;
begin
  U := UriId(NamespaceUri, True);
  Uri := UriKey(U);
  Key := Uri + Prefix + #0 + LocalName;
  S := FindSlot(FNameKeys, FNameSlots, Key);
  if FNameSlots[S] <> 0 then
  begin
    Result := FNameSlots[S] - 1;
    Exit;
  end;
  if FNameCount = Length(FNameKeys) then
  begin
    SetLength(FNameKeys, 2 * FNameCount + 16);
    SetLength(FNameLocals, 2 * FNameCount + 16);
    SetLength(FNameUris, 2 * FNameCount + 16);
    SetLength(FNamePrefixes, 2 * FNameCount + 16);
    SetLength(FNameExpanded, 2 * FNameCount + 16);
  end;
  Result := FNameCount;
  FNameKeys[Result] := Key;
  FNameLocals[Result] := LocalName;
  FNameUris[Result] := FUris[U];
  FNamePrefixes[Result] := Prefix;
  FNameExpanded[Result] := LookupExpanded(Uri + LocalName, True);
  Inc(FNameCount);
  FNameSlots[S] := FNameCount;
  if 2 * FNameCount > Length(FNameSlots) then
    Rehash(FNameKeys, FNameSlots, FNameCount);
end;

function TLandrixXmlXPathTree.NewNode(Kind: TLandrixXmlXPathNodeKind; Line, Column: Integer): Integer;
var
  N: Integer;
begin
  FlushText;
  if FCount = Length(FKinds) then
  begin
    N := 2 * FCount + 64;
    SetLength(FKinds, N);
    SetLength(FParents, N);
    SetLength(FNexts, N);
    SetLength(FEnds, N);
    SetLength(FAttrCounts, N);
    SetLength(FNameIds, N);
    SetLength(FValues, N);
    SetLength(FLines, N);
    SetLength(FColumns, N);
    SetLength(FDomNodes, N);
    SetLength(FDomAttrs, N);
    SetLength(FDeclFirsts, N);
  end;
  Result := FCount;
  FKinds[Result] := Kind;
  FParents[Result] := -1;
  FNexts[Result] := -1;
  FEnds[Result] := Result;
  FAttrCounts[Result] := 0;
  FNameIds[Result] := -1;
  FValues[Result] := '';
  FLines[Result] := Line;
  FColumns[Result] := Column;
  FDomNodes[Result] := nil;
  FDomAttrs[Result] := -1;
  FDeclFirsts[Result] := -1;
  Inc(FCount);
end;

{ A child of the node on top of the stack. }
procedure TLandrixXmlXPathTree.AddChild(Kind: TLandrixXmlXPathNodeKind; Line, Column: Integer;
  out Index: Integer);
var
  P: Integer;
begin
  Index := NewNode(Kind, Line, Column);
  { the node at the top of a tree built without a document node }
  if FDepth = 0 then
    Exit;
  P := FStack[FDepth - 1];
  FParents[Index] := P;
  if FLastChild[FDepth - 1] >= 0 then
    FNexts[FLastChild[FDepth - 1]] := Index;
  FLastChild[FDepth - 1] := Index;
end;

procedure TLandrixXmlXPathTree.AddText(const Value: TLandrixXmlUtf8; Line, Column: Integer;
  DomNode: TLandrixXmlNode);
var
  I: Integer;
begin
  { no text nodes in a loaded document node, none empty (except a built
  one at the top of a tree without document node: XSLT keeps such a text
  node of a sequence) }
  if (Value = '') and ((FDepth > 0) or not FBuilding) or (FDepth <= 1) and not FBuilding then
    Exit;
  if FDepth > 0 then
  begin
    I := FLastChild[FDepth - 1];
    if (I >= 0) and (FKinds[I] = xnkText) then
    begin
      { adjacent text and CDATA sections: append with doubling capacity,
        so many small pieces stay linear }
      if FTextNode <> I then
      begin
        FlushText;
        FTextNode := I;
        FTextLen := Length(FValues[I]);
      end;
      if Length(Value) > MaxInt - FTextLen then
        raise ELandrixXmlError.CreateCode(xecLimit, 'XPath tree: text node larger than 2 GB');
      if Length(Value) > Length(FValues[I]) - FTextLen then
      begin
        { doubled, but without Integer overflow near 1 GB }
        if FTextLen + Length(Value) < MaxInt div 2 then
          SetLength(FValues[I], 2 * (FTextLen + Length(Value)))
        else
          SetLength(FValues[I], FTextLen + Length(Value));
      end;
      { the indexed var argument makes the string unique first (it may
        still be shared with the first piece the caller passed) }
      Move(PAnsiChar(Value)^, FValues[I][FTextLen + 1], Length(Value));
      Inc(FTextLen, Length(Value));
      Exit;
    end;
  end;
  AddChild(xnkText, Line, Column, I);
  FValues[I] := Value;
  FDomNodes[I] := DomNode;
end;

procedure TLandrixXmlXPathTree.FlushText;
begin
  if FTextNode < 0 then
    Exit;
  SetLength(FValues[FTextNode], FTextLen);
  FTextNode := -1;
end;

procedure TLandrixXmlXPathTree.StartElement(const NamespaceUri, Prefix, LocalName: TLandrixXmlUtf8;
  Line, Column: Integer; DomNode: TLandrixXmlNode);
var
  I: Integer;
begin
  AddChild(xnkElement, Line, Column, I);
  FNameIds[I] := NameId(NamespaceUri, Prefix, LocalName);
  FDomNodes[I] := DomNode;
  if FDepth = Length(FStack) then
  begin
    SetLength(FStack, 2 * FDepth + 16);
    SetLength(FLastChild, 2 * FDepth + 16);
  end;
  FStack[FDepth] := I;
  FLastChild[FDepth] := -1;
  Inc(FDepth);
end;

{ Value without the white space around it }
function TrimXmlSpace(const Value: TLandrixXmlUtf8): TLandrixXmlUtf8;
var
  First, Last: Integer;
begin
  First := 1;
  Last := Length(Value);
  while (First <= Last) and (Value[First] in [#9, #10, #13, ' ']) do
    Inc(First);
  while (Last >= First) and (Value[Last] in [#9, #10, #13, ' ']) do
    Dec(Last);
  if (First = 1) and (Last = Length(Value)) then
    Result := Value
  else
    Result := Copy(Value, First, Last - First + 1);
end;

{ An attribute of the element just started (before its children). }
procedure TLandrixXmlXPathTree.AddAttribute(const NamespaceUri, Prefix, LocalName, Value: TLandrixXmlUtf8;
  DomNode: TLandrixXmlNode; DomIndex: Integer);
var
  E, I: Integer;
begin
  E := FStack[FDepth - 1];
  I := NewNode(xnkAttribute, FLines[E], FColumns[E]);
  FParents[I] := E;
  FNameIds[I] := NameId(NamespaceUri, Prefix, LocalName);
  { xml:id trimmed as Saxon does when it builds a tree (the XSLT
    runtime collapses a constructed one before) }
  if (LocalName = 'id') and (NamespaceUri = LandrixXmlNamespaceXml) then
    FValues[I] := TrimXmlSpace(Value)
  else
    FValues[I] := Value;
  FDomNodes[I] := DomNode;
  FDomAttrs[I] := DomIndex;
  Inc(FAttrCounts[E]);
end;

{ A namespace declaration of the element just started; xmlns:xml is
  not kept ("xml" is always bound). }
procedure TLandrixXmlXPathTree.AddDeclaration(const Prefix, NamespaceUri: TLandrixXmlUtf8);
var
  E: Integer;
begin
  if Prefix = 'xml' then
    Exit;
  E := FStack[FDepth - 1];
  if FDeclCount = Length(FDeclOwners) then
  begin
    SetLength(FDeclOwners, 2 * FDeclCount + 16);
    SetLength(FDeclPrefixes, 2 * FDeclCount + 16);
    SetLength(FDeclUris, 2 * FDeclCount + 16);
  end;
  if FDeclFirsts[E] < 0 then
    FDeclFirsts[E] := FDeclCount;
  FDeclOwners[FDeclCount] := E;
  FDeclPrefixes[FDeclCount] := Prefix;
  FDeclUris[FDeclCount] := NamespaceUri;
  Inc(FDeclCount);
end;

procedure TLandrixXmlXPathTree.EndElement;
begin
  FlushText;
  Dec(FDepth);
  FEnds[FStack[FDepth]] := FCount - 1;
end;

procedure TLandrixXmlXPathTree.Finish;
begin
  FlushText;
  FEnds[0] := FCount - 1;
  FStack := nil;
  FLastChild := nil;
  FDepth := 0;
end;

{ --- building from constructed nodes ---------------------------------- }

procedure TLandrixXmlXPathTree.GetDeclarations(Index: Integer; out Prefixes, Uris: TLandrixXmlUtf8Array);
var
  D, N, K: Integer;
begin
  Prefixes := nil;
  Uris := nil;
  if FKinds[Index] <> xnkElement then
    Exit;
  D := FDeclFirsts[Index];
  if D < 0 then
    Exit;
  N := 0;
  while (D + N < FDeclCount) and (FDeclOwners[D + N] = Index) do
    Inc(N);
  SetLength(Prefixes, N);
  SetLength(Uris, N);
  for K := 0 to N - 1 do
  begin
    Prefixes[K] := FDeclPrefixes[D + K];
    Uris[K] := FDeclUris[D + K];
  end;
end;

procedure TLandrixXmlXPathTree.BeginBuild(DocumentNode: Boolean);
begin
  Clear;
  SetLength(FStack, 16);
  SetLength(FLastChild, 16);
  FBuilding := True;
  FBuildDocument := DocumentNode;
  if DocumentNode then
  begin
    FStack[0] := 0;
    FLastChild[0] := -1;
    FDepth := 1;
  end
  else
  begin
    { the first node added becomes node 0 }
    FCount := 0;
    FDepth := 0;
  end;
end;

{ Top: the call adds a node at the current level (not an attribute or a
  namespace of the element just started). }
procedure TLandrixXmlXPathTree.CheckBuild(Top: Boolean);
begin
  if not FBuilding then
    raise ELandrixXmlError.CreateCode(xecInvalidOperation, 'XPath tree: BeginBuild was not called');
  if Top and (FDepth = 0) and (FCount > 0) then
    raise ELandrixXmlError.CreateCode(xecInvalidOperation,
      'XPath tree: a tree without a document node has one node at the top');
end;

procedure TLandrixXmlXPathTree.BuildStartElement(const NamespaceUri, Prefix, LocalName: TLandrixXmlUtf8);
begin
  CheckBuild(True);
  StartElement(NamespaceUri, Prefix, LocalName, 0, 0, nil);
end;

{ The element just started, which has no children yet (its namespaces and
  attributes come first); -1 at the top of a tree without document node. }
function OpenElement(Depth: Integer; const Stack, LastChild: TLandrixXmlXPathIntArray;
  const Kinds: TLandrixXmlXPathKindArray): Integer;
begin
  Result := -1;
  if Depth = 0 then
    Exit;
  Result := Stack[Depth - 1];
  if (Kinds[Result] <> xnkElement) or (LastChild[Depth - 1] >= 0) then
    raise ELandrixXmlError.CreateCode(xecInvalidOperation,
      'XPath tree: attributes and namespaces belong to an element before its children');
end;

procedure TLandrixXmlXPathTree.BuildNamespace(const Prefix, NamespaceUri: TLandrixXmlUtf8);
begin
  CheckBuild(False);
  if OpenElement(FDepth, FStack, FLastChild, FKinds) < 0 then
    raise ELandrixXmlError.CreateCode(xecInvalidOperation, 'XPath tree: a namespace needs an element');
  AddDeclaration(Prefix, NamespaceUri);
end;

procedure TLandrixXmlXPathTree.BuildAttribute(const NamespaceUri, Prefix, LocalName, Value: TLandrixXmlUtf8);
var
  I: Integer;
begin
  CheckBuild(False);
  if OpenElement(FDepth, FStack, FLastChild, FKinds) >= 0 then
  begin
    AddAttribute(NamespaceUri, Prefix, LocalName, Value, nil, -1);
    Exit;
  end;
  CheckBuild(True);
  I := NewNode(xnkAttribute, 0, 0);
  FNameIds[I] := NameId(NamespaceUri, Prefix, LocalName);
  FValues[I] := Value;
end;

procedure TLandrixXmlXPathTree.BuildText(const Value: TLandrixXmlUtf8);
begin
  CheckBuild((Value <> '') or (FDepth = 0));
  AddText(Value, 0, 0, nil);
end;

procedure TLandrixXmlXPathTree.BuildComment(const Value: TLandrixXmlUtf8);
var
  N: Integer;
begin
  CheckBuild(True);
  AddChild(xnkComment, 0, 0, N);
  FValues[N] := Value;
end;

procedure TLandrixXmlXPathTree.BuildProcessingInstruction(const Target, Value: TLandrixXmlUtf8);
var
  N: Integer;
begin
  CheckBuild(True);
  AddChild(xnkProcessingInstruction, 0, 0, N);
  FNameIds[N] := NameId('', '', Target);
  FValues[N] := Value;
end;

procedure TLandrixXmlXPathTree.BuildEndElement;
begin
  CheckBuild(False);
  if (FDepth = 0) or FBuildDocument and (FDepth = 1) then
    raise ELandrixXmlError.CreateCode(xecInvalidOperation, 'XPath tree: no element to end');
  EndElement;
end;

procedure TLandrixXmlXPathTree.EndBuild;
begin
  CheckBuild(False);
  if FDepth <> Ord(FBuildDocument) then
    raise ELandrixXmlError.CreateCode(xecInvalidOperation, 'XPath tree: an element is not ended');
  if FCount = 0 then
    raise ELandrixXmlError.CreateCode(xecInvalidOperation, 'XPath tree: no node was added');
  FBuilding := False;
  Finish;
end;

procedure TLandrixXmlXPathTree.TrimSpace;
begin
  if FBuilding or (FCount = Length(FKinds)) then
    Exit;
  { new arrays, so that the space of the old ones is given back }
  FKinds := Copy(FKinds, 0, FCount);
  FParents := Copy(FParents, 0, FCount);
  FNexts := Copy(FNexts, 0, FCount);
  FEnds := Copy(FEnds, 0, FCount);
  FAttrCounts := Copy(FAttrCounts, 0, FCount);
  FNameIds := Copy(FNameIds, 0, FCount);
  FValues := Copy(FValues, 0, FCount);
  FLines := Copy(FLines, 0, FCount);
  FColumns := Copy(FColumns, 0, FCount);
  FDomNodes := Copy(FDomNodes, 0, FCount);
  FDomAttrs := Copy(FDomAttrs, 0, FCount);
  FDeclFirsts := Copy(FDeclFirsts, 0, FCount);
  FDeclOwners := Copy(FDeclOwners, 0, FDeclCount);
  FDeclPrefixes := Copy(FDeclPrefixes, 0, FDeclCount);
  FDeclUris := Copy(FDeclUris, 0, FDeclCount);
  FNameKeys := Copy(FNameKeys, 0, FNameCount);
  FNameLocals := Copy(FNameLocals, 0, FNameCount);
  FNameUris := Copy(FNameUris, 0, FNameCount);
  FNamePrefixes := Copy(FNamePrefixes, 0, FNameCount);
  FNameExpanded := Copy(FNameExpanded, 0, FNameCount);
  FExpandedKeys := Copy(FExpandedKeys, 0, FExpandedCount);
  FUris := Copy(FUris, 0, FUriCount);
end;

procedure TLandrixXmlXPathTree.LoadFromReader(Reader: TLandrixXmlReader);
var
  I, N: Integer;
begin
  Clear;
  SetLength(FStack, 16);
  SetLength(FLastChild, 16);
  FStack[0] := 0;
  FLastChild[0] := -1;
  FDepth := 1;
  try
    while Reader.Read do
      case Reader.TokenType of
        xttStartElement:
          begin
            StartElement(Reader.NamespaceUriUtf8, Reader.PrefixUtf8, Reader.LocalNameUtf8, Reader.Line,
              Reader.Column, nil);
            { xmlns declares the default namespace, xmlns:p the prefix p }
            for I := 0 to Reader.AttributeCount - 1 do
              if Reader.IsNamespaceDeclaration(I) then
              begin
                if Reader.AttributePrefixSpan(I).Len = 0 then
                  AddDeclaration('', Reader.AttributeValueUtf8(I))
                else
                  AddDeclaration(Reader.AttributeLocalNameUtf8(I), Reader.AttributeValueUtf8(I));
              end;
            for I := 0 to Reader.AttributeCount - 1 do
              if not Reader.IsNamespaceDeclaration(I) then
                AddAttribute(Reader.AttributeNamespaceUriUtf8(I), LandrixXmlSpanToUtf8(Reader.AttributePrefixSpan(I)),
                  Reader.AttributeLocalNameUtf8(I), Reader.AttributeValueUtf8(I), nil, -1);
          end;
        xttEndElement:
          EndElement;
        xttText, xttCData:
          AddText(Reader.ValueUtf8, Reader.Line, Reader.Column, nil);
        xttComment:
          begin
            AddChild(xnkComment, Reader.Line, Reader.Column, N);
            FValues[N] := Reader.ValueUtf8;
          end;
        xttProcessingInstruction:
          begin
            AddChild(xnkProcessingInstruction, Reader.Line, Reader.Column, N);
            FNameIds[N] := NameId('', '', Reader.NameUtf8);
            FValues[N] := Reader.ValueUtf8;
          end;
      else
        { the document type }
      end;
  except
    Clear;
    raise;
  end;
  Finish;
end;

{ A file name as a file URI (file:/D:/x.xml, file:/home/x.xml): every
  ASCII character but those a URI path may contain as they are is
  percent-encoded (spaces, '#', '?', '%', ...), and so are the spaces
  outside ASCII (a no-break space), which cannot be resolved against; the
  other characters stay as they are, so a name with umlauts can be read
  in base-uri(). }
function LandrixXmlUnicodeSpaceAt(const S: TLandrixXmlUtf8; Index: Integer): Integer;
var
  B1, B2, B3: Byte;
begin
  Result := 0;
  if (Index >= Length(S)) or (Ord(S[Index]) < $C2) then
    Exit;
  B1 := Ord(S[Index]);
  B2 := Ord(S[Index + 1]);
  if B1 = $C2 then
  begin
    if (B2 >= $80) and (B2 <= $A0) then
      Result := 2;
    Exit;
  end;
  if Index + 2 > Length(S) then
    Exit;
  B3 := Ord(S[Index + 2]);
  if (B1 = $E1) and (B2 = $9A) and (B3 = $80) or
    (B1 = $E2) and (B2 = $80) and ((B3 <= $8A) or (B3 = $A8) or (B3 = $A9) or (B3 = $AF)) or
    (B1 = $E2) and (B2 = $81) and (B3 = $9F) or
    (B1 = $E3) and (B2 = $80) and (B3 = $80) then
    Result := 3;
end;

function FileUri(const FileName: string): TLandrixXmlUtf8;
var
  Path, Name, Hex: TLandrixXmlUtf8;
  I, Encoded: Integer;
  B: Byte;
begin
  Hex := '0123456789ABCDEF';
  Name := LandrixXmlStringToUtf8(ExpandFileName(FileName));
  Path := '';
  { the bytes left of a space character outside ASCII, which a URI has
    no place for }
  Encoded := 0;
  for I := 1 to Length(Name) do
  begin
    B := Ord(Name[I]);
    if Encoded > 0 then
      Dec(Encoded);
    if Encoded = 0 then
      Encoded := LandrixXmlUnicodeSpaceAt(Name, I);
    {$IFDEF MSWINDOWS}
    if Name[I] = '\' then
      Path := Path + '/'
    else
    {$ENDIF}
    if (B >= $80) and (Encoded = 0) or (AnsiChar(B) in ['A'..'Z', 'a'..'z', '0'..'9', '-', '.', '_', '~', '/', ':', '!', '$', '&', '''',
      '(', ')', '*', '+', ',', ';', '=', '@']) then
      Path := Path + Copy(Name, I, 1)
    else
      Path := Path + '%' + Copy(Hex, B shr 4 + 1, 1) + Copy(Hex, B and 15 + 1, 1);
  end;
  if Copy(Path, 1, 1) = '/' then
    Result := 'file:' + Path
  else
    Result := 'file:/' + Path;
end;

function LandrixXmlFileUri(const FileName: string): TLandrixXmlUtf8;
begin
  Result := FileUri(FileName);
end;

procedure TLandrixXmlXPathTree.LoadFromFile(const FileName: string);
var
  Reader: TLandrixXmlReader;
  Name: string;
begin
  { a reference of its own (FileName may come from this tree); a file
    that cannot be read leaves an empty tree, not the old one }
  Name := FileName;
  Clear;
  Reader := TLandrixXmlReader.Create;
  try
    Reader.AutoDeclareNamespaces := FAutoDeclare;
    Reader.LoadFromFile(Name);
    LoadFromReader(Reader);
    FBaseUri := FileUri(Name);
  finally
    Reader.Free;
  end;
end;

procedure TLandrixXmlXPathTree.LoadFromUtf8(const S: TLandrixXmlUtf8);
var
  Reader: TLandrixXmlReader;
  Input: TLandrixXmlUtf8;
begin
  { a reference of its own: S may be a value of this tree }
  Input := S;
  Clear;
  Reader := TLandrixXmlReader.Create;
  try
    Reader.AutoDeclareNamespaces := FAutoDeclare;
    Reader.LoadFromUtf8(Input);
    LoadFromReader(Reader);
  finally
    Reader.Free;
  end;
end;

procedure TLandrixXmlXPathTree.LoadFromDocument(Document: TLandrixXmlDocument);
var
  Node, Next: TLandrixXmlNode;
  I, N: Integer;
begin
  Clear;
  FDomNodes[0] := Document;
  SetLength(FStack, 16);
  SetLength(FLastChild, 16);
  FStack[0] := 0;
  FLastChild[0] := -1;
  FDepth := 1;
  try
    Node := Document.FirstChild;
    while Node <> nil do
    begin
      case Node.NodeType of
        xntElement:
          begin
            StartElement(Node.NamespaceUriUtf8, Node.PrefixUtf8, Node.LocalNameUtf8, Node.Line, Node.Column, Node);
            for I := 0 to Node.AttributeCount - 1 do
              if Node.IsNamespaceDeclaration(I) then
              begin
                if Node.AttributePrefixUtf8(I) = '' then
                  AddDeclaration('', Node.AttributeValueUtf8(I))
                else
                  AddDeclaration(Node.AttributeLocalNameUtf8(I), Node.AttributeValueUtf8(I));
              end;
            for I := 0 to Node.AttributeCount - 1 do
              if not Node.IsNamespaceDeclaration(I) then
                AddAttribute(Node.AttributeNamespaceUriUtf8(I), Node.AttributePrefixUtf8(I),
                  Node.AttributeLocalNameUtf8(I), Node.AttributeValueUtf8(I), Node, I);
            if Node.FirstChild <> nil then
            begin
              Node := Node.FirstChild;
              Continue;
            end;
            EndElement;
          end;
        xntText, xntCData:
          AddText(Node.ValueUtf8, Node.Line, Node.Column, Node);
        xntComment:
          begin
            AddChild(xnkComment, Node.Line, Node.Column, N);
            FValues[N] := Node.ValueUtf8;
            FDomNodes[N] := Node;
          end;
        xntProcessingInstruction:
          begin
            AddChild(xnkProcessingInstruction, Node.Line, Node.Column, N);
            FNameIds[N] := NameId('', '', Node.NameUtf8);
            FValues[N] := Node.ValueUtf8;
            FDomNodes[N] := Node;
          end;
      else
        { the document type }
      end;
      { the next node in document order, closing finished elements }
      Next := Node.NextSibling;
      while (Next = nil) and (Node.Parent <> nil) and (Node.Parent <> Document) do
      begin
        Node := Node.Parent;
        EndElement;
        Next := Node.NextSibling;
      end;
      Node := Next;
    end;
  except
    Clear;
    raise;
  end;
  Finish;
end;

{ --- namespaces ---------------------------------------------------------- }

{ The element of an element or attribute, -1 for other nodes. }
function TLandrixXmlXPathTree.ElementOf(Index: Integer): Integer;
begin
  Result := Index;
  if FKinds[Result] = xnkAttribute then
    Result := FParents[Result];
  if (Result >= 0) and (FKinds[Result] <> xnkElement) then
    Result := -1;
end;

{ The declaration of Prefix on Element, -1 if none. }
function TLandrixXmlXPathTree.DeclarationIndex(Element: Integer; const Prefix: TLandrixXmlUtf8): Integer;
begin
  Result := FDeclFirsts[Element];
  if Result < 0 then
    Exit;
  while (Result < FDeclCount) and (FDeclOwners[Result] = Element) do
  begin
    if FDeclPrefixes[Result] = Prefix then
      Exit;
    Inc(Result);
  end;
  Result := -1;
end;

{ Prefix in the name of Element or of one of its attributes, with a
  namespace URI (unprefixed attributes have none). }
function TLandrixXmlXPathTree.NamedPrefixUri(Element: Integer; const Prefix: TLandrixXmlUtf8;
  out NamespaceUri: TLandrixXmlUtf8): Boolean;
var
  I: Integer;
begin
  Result := True;
  NamespaceUri := NamespaceUriUtf8(Element);
  if (PrefixUtf8(Element) = Prefix) and (NamespaceUri <> '') then
    Exit;
  if Prefix <> '' then
    for I := Element + 1 to Element + FAttrCounts[Element] do
      if PrefixUtf8(I) = Prefix then
      begin
        NamespaceUri := NamespaceUriUtf8(I);
        Exit;
      end;
  NamespaceUri := '';
  Result := False;
end;

function TLandrixXmlXPathTree.LookupNamespace(Index: Integer; const Prefix: TLandrixXmlUtf8;
  out NamespaceUri: TLandrixXmlUtf8): Boolean;
var
  E, N, D: Integer;
begin
  NamespaceUri := '';
  Result := False;
  E := ElementOf(Index);
  if (E < 0) or (Prefix = 'xmlns') then
    Exit;
  if Prefix = 'xml' then
  begin
    NamespaceUri := LandrixXmlNamespaceXml;
    Result := True;
    Exit;
  end;
  { up to the document node (no declarations, no name) or the node at
    the top of a tree without one }
  N := E;
  while N >= 0 do
  begin
    D := DeclarationIndex(N, Prefix);
    if D >= 0 then
    begin
      NamespaceUri := FDeclUris[D];
      Result := NamespaceUri <> '';
      Exit;
    end;
    N := FParents[N];
  end;
  N := E;
  while N >= 0 do
  begin
    if NamedPrefixUri(N, Prefix, NamespaceUri) then
    begin
      { a prefixed attribute without a URI (a constructed tree) ends the
        search, but binds nothing (as InScopeNamespacesUtf8) }
      Result := NamespaceUri <> '';
      Exit;
    end;
    N := FParents[N];
  end;
end;

procedure AddPrefix(var List: TLandrixXmlUtf8Array; var Count: Integer; const S: TLandrixXmlUtf8);
begin
  if Count = Length(List) then
    SetLength(List, 2 * Count + 8);
  List[Count] := S;
  Inc(Count);
end;

function TLandrixXmlXPathTree.InScopePrefixesUtf8(Index: Integer): TLandrixXmlUtf8Array;
var
  Uris: TLandrixXmlUtf8Array;
begin
  InScopeNamespacesUtf8(Index, Result, Uris);
end;

procedure TLandrixXmlXPathTree.InScopeNamespacesUtf8(Index: Integer;
  out Prefixes, Uris: TLandrixXmlUtf8Array);
var
  Seen: TLandrixXmlUtf8Array;
  { the prefixes seen, by hash (open addressing, -1 = free): thousands of
    declarations in scope stay linear }
  Slots: array of Integer;
  E, N, D, I, Count, UriCount, SeenCount: Integer;
  P: TLandrixXmlUtf8;

  { True if S was not seen before; it is seen from now on }
  function Fresh(const S: TLandrixXmlUtf8): Boolean;
  var
    Mask, Slot, K: Integer;
  begin
    Mask := Integer(Length(Slots)) - 1;
    Slot := Integer(LandrixXmlHashFinish(LandrixXmlHashBytes(PAnsiChar(S), Length(S),
      LandrixXmlHashSalt)) and Cardinal(Mask));
    while Slots[Slot] >= 0 do
    begin
      if Seen[Slots[Slot]] = S then
      begin
        Result := False;
        Exit;
      end;
      Slot := (Slot + 1) and Mask;
    end;
    Slots[Slot] := SeenCount;
    AddPrefix(Seen, SeenCount, S);
    Result := True;
    if 2 * SeenCount > Length(Slots) then
    begin
      SetLength(Slots, 2 * Length(Slots));
      Mask := Integer(Length(Slots)) - 1;
      for K := 0 to Mask do
        Slots[K] := -1;
      for K := 0 to SeenCount - 1 do
      begin
        Slot := Integer(LandrixXmlHashFinish(LandrixXmlHashBytes(PAnsiChar(Seen[K]),
          Length(Seen[K]), LandrixXmlHashSalt)) and Cardinal(Mask));
        while Slots[Slot] >= 0 do
          Slot := (Slot + 1) and Mask;
        Slots[Slot] := K;
      end;
    end;
  end;

begin
  Prefixes := nil;
  Uris := nil;
  E := ElementOf(Index);
  if E < 0 then
    Exit;
  Seen := nil;
  Count := 0;
  UriCount := 0;
  SeenCount := 0;
  SetLength(Slots, 16);
  for I := 0 to 15 do
    Slots[I] := -1;
  { the nearest declaration of a prefix counts, xmlns="" included }
  N := E;
  while N >= 0 do
  begin
    D := FDeclFirsts[N];
    if D >= 0 then
      while (D < FDeclCount) and (FDeclOwners[D] = N) do
      begin
        { xmlns is never bound (LookupNamespace), not even when a
          constructed tree declares it }
        if Fresh(FDeclPrefixes[D]) and (FDeclUris[D] <> '') and (FDeclPrefixes[D] <> 'xmlns') then
        begin
          AddPrefix(Prefixes, Count, FDeclPrefixes[D]);
          AddPrefix(Uris, UriCount, FDeclUris[D]);
        end;
        Inc(D);
      end;
    N := FParents[N];
  end;
  { then the prefixes of names without a declaration, as LookupNamespace }
  N := E;
  while N >= 0 do
  begin
    for I := N to N + FAttrCounts[N] do
    begin
      P := PrefixUtf8(I);
      if ((I = N) or (P <> '')) and (P <> 'xml') and (P <> 'xmlns') then
      begin
        if NamespaceUriUtf8(I) <> '' then
        begin
          if Fresh(P) then
          begin
            AddPrefix(Prefixes, Count, P);
            AddPrefix(Uris, UriCount, NamespaceUriUtf8(I));
          end;
        end
        else if I > N then
          { a prefixed attribute without a URI (a constructed tree) ends the
            search for its prefix as in LookupNamespace, but binds nothing }
          Fresh(P);
      end;
    end;
    N := FParents[N];
  end;
  AddPrefix(Prefixes, Count, 'xml');
  AddPrefix(Uris, UriCount, LandrixXmlNamespaceXml);
  SetLength(Prefixes, Count);
  SetLength(Uris, UriCount);
end;

function TLandrixXmlXPathTree.GetKind(Index: Integer): TLandrixXmlXPathNodeKind;
begin
  Result := FKinds[Index];
end;

function TLandrixXmlXPathTree.GetParent(Index: Integer): Integer;
begin
  Result := FParents[Index];
end;

function TLandrixXmlXPathTree.GetNextSibling(Index: Integer): Integer;
begin
  Result := FNexts[Index];
end;

function TLandrixXmlXPathTree.GetSubtreeEnd(Index: Integer): Integer;
begin
  Result := FEnds[Index];
end;

function TLandrixXmlXPathTree.GetAttributeCount(Index: Integer): Integer;
begin
  Result := FAttrCounts[Index];
end;

function TLandrixXmlXPathTree.FirstChild(Index: Integer): Integer;
begin
  Result := Index + FAttrCounts[Index] + 1;
  if (FKinds[Index] in [xnkAttribute, xnkText, xnkComment, xnkProcessingInstruction]) or
    (Result > FEnds[Index]) then
    Result := -1;
end;

function TLandrixXmlXPathTree.DocumentElement: Integer;
begin
  Result := -1;
  if FKinds[0] <> xnkDocument then
    Exit;
  Result := FirstChild(0);
  while (Result >= 0) and (FKinds[Result] <> xnkElement) do
    Result := FNexts[Result];
end;

function TLandrixXmlXPathTree.GetNameNumber(Index: Integer): Integer;
begin
  Result := FNameIds[Index];
end;

function TLandrixXmlXPathTree.GetExpandedName(Index: Integer): Integer;
begin
  if FNameIds[Index] < 0 then
    Result := -1
  else
    Result := FNameExpanded[FNameIds[Index]];
end;

function TLandrixXmlXPathTree.FindExpandedName(const NamespaceUri, LocalName: TLandrixXmlUtf8): Integer;
var
  U: Integer;
begin
  U := UriId(NamespaceUri, False);
  if U < 0 then
    Result := -1
  else
    Result := LookupExpanded(UriKey(U) + LocalName, False);
end;

function TLandrixXmlXPathTree.LocalNameUtf8(Index: Integer): TLandrixXmlUtf8;
begin
  if FNameIds[Index] < 0 then
    Result := ''
  else
    Result := FNameLocals[FNameIds[Index]];
end;

function TLandrixXmlXPathTree.NamespaceUriUtf8(Index: Integer): TLandrixXmlUtf8;
begin
  if FNameIds[Index] < 0 then
    Result := ''
  else
    Result := FNameUris[FNameIds[Index]];
end;

function TLandrixXmlXPathTree.PrefixUtf8(Index: Integer): TLandrixXmlUtf8;
begin
  if FNameIds[Index] < 0 then
    Result := ''
  else
    Result := FNamePrefixes[FNameIds[Index]];
end;

function TLandrixXmlXPathTree.NameUtf8(Index: Integer): TLandrixXmlUtf8;
begin
  Result := PrefixUtf8(Index);
  if Result <> '' then
    Result := Result + ':' + LocalNameUtf8(Index)
  else
    Result := LocalNameUtf8(Index);
end;

function TLandrixXmlXPathTree.ValueUtf8(Index: Integer): TLandrixXmlUtf8;
begin
  FlushText;
  Result := FValues[Index];
end;

function TLandrixXmlXPathTree.ValueLength(Index: Integer): Integer;
begin
  if Index = FTextNode then
    Result := FTextLen
  else
    Result := Length(FValues[Index]);
end;

function TLandrixXmlXPathTree.StringValueUtf8(Index: Integer): TLandrixXmlUtf8;
var
  I, N, Len: Integer;
begin
  FlushText;
  if not (FKinds[Index] in [xnkDocument, xnkElement]) then
  begin
    Result := FValues[Index];
    Exit;
  end;
  { one text node is common: no copy }
  N := -1;
  Len := 0;
  for I := Index + 1 to FEnds[Index] do
    if FKinds[I] = xnkText then
    begin
      if N = -1 then
        N := I
      else
        N := -2;
      { the string value must fit a string (no wrap of the sum) }
      if Length(FValues[I]) > MaxInt - Len then
        raise ELandrixXmlError.CreateCode(xecLimit, 'XPath tree: the string value is too long');
      Inc(Len, Length(FValues[I]));
    end;
  if N >= 0 then
  begin
    Result := FValues[N];
    Exit;
  end;
  Result := '';
  if Len = 0 then
    Exit;
  SetLength(Result, Len);
  Len := 0;
  for I := Index + 1 to FEnds[Index] do
    if (FKinds[I] = xnkText) and (FValues[I] <> '') then
    begin
      { PAnsiChar, not FValues[I][1]: that would make the string unique, a
        write to a tree other threads may read }
      Move(PAnsiChar(FValues[I])^, Result[Len + 1], Length(FValues[I]));
      Inc(Len, Length(FValues[I]));
    end;
end;

{ The positions of all children of Parent: per kind (and expanded name
  for elements and processing instructions) counted from 1. }
procedure TLandrixXmlXPathTree.ComputePositions(Parent: Integer);
var
  P, E, Texts, Comments: Integer;
begin
  if Length(FPositions) < FCount then
  begin
    E := Integer(Length(FPositions));
    SetLength(FPositions, FCount);
    for P := E to FCount - 1 do
      FPositions[P] := 0;
  end;
  { each array on its own: a failed SetLength of the second must not
    leave it short }
  if Length(FPositionElements) < FExpandedCount then
  begin
    E := Integer(Length(FPositionElements));
    SetLength(FPositionElements, FExpandedCount);
    for P := E to FExpandedCount - 1 do
      FPositionElements[P] := 0;
  end;
  if Length(FPositionInstructions) < FExpandedCount then
  begin
    E := Integer(Length(FPositionInstructions));
    SetLength(FPositionInstructions, FExpandedCount);
    for P := E to FExpandedCount - 1 do
      FPositionInstructions[P] := 0;
  end;
  Texts := 0;
  Comments := 0;
  P := FirstChild(Parent);
  while P >= 0 do
  begin
    case FKinds[P] of
      xnkElement:
        begin
          E := FNameExpanded[FNameIds[P]];
          Inc(FPositionElements[E]);
          FPositions[P] := FPositionElements[E];
        end;
      xnkProcessingInstruction:
        begin
          E := FNameExpanded[FNameIds[P]];
          Inc(FPositionInstructions[E]);
          FPositions[P] := FPositionInstructions[E];
        end;
      xnkText:
        begin
          Inc(Texts);
          FPositions[P] := Texts;
        end;
      xnkComment:
        begin
          Inc(Comments);
          FPositions[P] := Comments;
        end;
    else
      { attributes are not children }
    end;
    P := FNexts[P];
  end;
  P := FirstChild(Parent);
  while P >= 0 do
  begin
    if FKinds[P] = xnkElement then
      FPositionElements[FNameExpanded[FNameIds[P]]] := 0
    else if FKinds[P] = xnkProcessingInstruction then
      FPositionInstructions[FNameExpanded[FNameIds[P]]] := 0;
    P := FNexts[P];
  end;
end;

procedure TLandrixXmlXPathTree.PreparePaths;
var
  I: Integer;
begin
  for I := 0 to FCount - 1 do
    if (FKinds[I] in [xnkDocument, xnkElement]) and (FirstChild(I) >= 0) then
      ComputePositions(I);
end;

function TLandrixXmlXPathTree.LocationPathUtf8(Index: Integer): TLandrixXmlUtf8;
begin
  Result := BuildPath(Index, False);
end;

function TLandrixXmlXPathTree.PathUtf8(Index: Integer): TLandrixXmlUtf8;
begin
  Result := BuildPath(Index, True);
end;

function TLandrixXmlXPathTree.PathSegment(Index: Integer; FnPath: Boolean): TLandrixXmlUtf8;
begin
  if (FKinds[Index] = xnkAttribute) and FnPath and (NamespaceUriUtf8(Index) = '') then
    Result := '@' + LocalNameUtf8(Index)
  else if FKinds[Index] = xnkAttribute then
    Result := '@Q{' + NamespaceUriUtf8(Index) + '}' + LocalNameUtf8(Index)
  else
  begin
    { the position among the preceding siblings of the same kind (and
      name), as xsl:number level="single" counts }
    if (Index >= Length(FPositions)) or (FPositions[Index] = 0) then
      ComputePositions(FParents[Index]);
    case FKinds[Index] of
      xnkElement:
        Result := 'Q{' + NamespaceUriUtf8(Index) + '}' + LocalNameUtf8(Index);
      xnkText:
        Result := 'text()';
      xnkComment:
        Result := 'comment()';
    else
      if FnPath then
        Result := 'processing-instruction(' + LocalNameUtf8(Index) + ')'
      else
        Result := 'processing-instruction("' + LocalNameUtf8(Index) + '")';
    end;
    Result := Result + '[' + LandrixXmlStringToUtf8(IntToStr(FPositions[Index])) + ']';
  end;
end;

function TLandrixXmlXPathTree.BuildPath(Index: Integer; FnPath: Boolean): TLandrixXmlUtf8;
var
  I, N: Integer;
  Steps: array of Integer;
begin
  { the steps from the node up, then written from the top down: adding
    in front would copy the path once per level }
  Steps := nil;
  N := 0;
  I := Index;
  while (FKinds[I] <> xnkDocument) and (FParents[I] >= 0) do
  begin
    if N >= Length(Steps) then
      SetLength(Steps, N * 2 + 16);
    Steps[N] := I;
    Inc(N);
    I := FParents[I];
  end;
  { the top of a tree without document node, as fn:path writes it }
  if FKinds[I] <> xnkDocument then
    Result := PathRootCall
  else
    Result := '';
  for I := N - 1 downto 0 do
    Result := Result + '/' + PathSegment(Steps[I], FnPath);
  if Result = '' then
    Result := '/';
end;

function TLandrixXmlXPathTree.LocationPathLength(Index: Integer): Int64;
var
  I: Integer;
begin
  Result := 0;
  I := Index;
  while (FKinds[I] <> xnkDocument) and (FParents[I] >= 0) do
  begin
    Result := Result + 1 + Length(PathSegment(I, False));
    I := FParents[I];
  end;
  if FKinds[I] <> xnkDocument then
    Result := Result + Length(PathRootCall);
  if Result = 0 then
    Result := 1;
end;

function TLandrixXmlXPathTree.GetLine(Index: Integer): Integer;
begin
  Result := FLines[Index];
end;

function TLandrixXmlXPathTree.GetColumn(Index: Integer): Integer;
begin
  Result := FColumns[Index];
end;

function TLandrixXmlXPathTree.GetDomNode(Index: Integer): TLandrixXmlNode;
begin
  Result := FDomNodes[Index];
end;

function TLandrixXmlXPathTree.GetDomAttributeIndex(Index: Integer): Integer;
begin
  Result := FDomAttrs[Index];
end;

end.
