{ LandrixXml - dependency-free XML library for Delphi and Free Pascal.

  Copyright (c) 2026 Landrix Software
  Licensed under the MIT License. See the LICENSE file in the project root
  or https://opensource.org/licenses/MIT for the full license text.

  Loads XML Schema 1.0 documents into a TLandrixXmlXsdSchemaSet: include,
  import and redefine (also of schema documents without a target
  namespace, which take the namespace of the including document), global
  and local declarations, named and anonymous types, model groups and
  attribute groups (expanded), simple and complex content derived by
  extension or restriction, wildcards and identity constraints.

  Schema locations are resolved by a TLandrixXmlXsdResolver: an explicit
  catalog first, then the location relative to the including document.
  No URI scheme is fetched (no network access through http: and the
  like) and there is no search by file name; an absolute or UNC file
  path named by a schema is read as a file (a resolver of its own can
  limit that for schemas from elsewhere). A resolver can hold schema
  documents in memory; those look for their own includes only there and in
  the catalog, never on the disk. An include,
  import or redefine whose document cannot be found is skipped (XML
  Schema 1.0 4.2.1; Xerces warns) and listed in the schema set's
  Warnings (an import only if it has a schemaLocation: one without, that
  the catalog does not resolve, is normal and skipped silently); a reference into it fails with a message naming it. A
  redefine with content other than annotations must resolve (4.2.2).
  Documents are identified by file name, compared case-insensitively on
  Windows and macOS.

  Each schema document is first checked against the rules of the schema
  for schemas (LandrixXmlXsdSchemaCheck.inc): allowed attributes and their
  value types, allowed children and their order, no character data
  outside annotations.

  Derived types are checked against their base as Xerces does: final,
  attribute uses and wildcards, simple and mixed content and the
  restriction of particles (rcase-*). Constructs the validator does not support raise
  ELandrixXmlError with xecUnsupported and the file and line, also when
  they are declared but not used: a selector with an attribute step
  before its last step. Other schema errors raise xecSchema; a name of
  the XML Schema namespace that is no built-in type is src-resolve.4.2
  (without an import of that namespace) or src-resolve, as in Xerces.
  An extension of xs:anyType has its content (any element, laxly
  assessed, mixed) and the union with its attribute wildcard.

  Notation declarations are checked as Xerces does (a public or a system
  identifier, PublicSystemOnNotation) and are not part of the schema
  set: they serve the enumeration of a NOTATION type, whose values must
  name declared notations (src-resolve). An element or attribute
  declaration whose type is atomic and derived from xs:NOTATION needs an
  enumeration on that type or a base (enumeration-required-notation).

  Substitution groups: the element particles of a content model get the
  members of the substitution group of their declaration as substitutes
  (TLandrixXmlXsdParticle.AddSubstitute), as Xerces' substitution group
  handler finds them: global elements whose chain of substitutionGroup
  attributes leads to the head, unless the head blocks substitution or
  the derivation of the member's type uses a method the head's block or
  the prohibited substitutions of a type on the way exclude. Members
  whose type is derived only from a member of a union type of the head,
  or that of an element on the way only from a member of a union type of
  its own head, match in documents, but do not count for Unique Particle
  Attribution, element consistency and restrictions (Xerces leaves them
  out there). }

unit LandrixXmlXsdSchemaLoader;

{$I LandrixXml.inc}

interface

uses
  SysUtils,
  Classes,
  Contnrs,
  LandrixXmlBase,
  LandrixXmlMemoryFiles,
  LandrixXmlDom,
  LandrixXmlXsdTypes,
  LandrixXmlXsdContent,
  LandrixXmlXsdSchema;

type
  { An invalid schema document or schema component (Code is xecSchema).
    ConstraintCode is the code Xerces reports for the same problem, e.g.
    's4s-att-not-allowed' ('' where there is none); SchemaFile is the
    schema document, Line and Column the position of the element (0 if
    unknown). }
  ELandrixXmlXsdSchemaError = class(ELandrixXmlError)
  private
    FConstraintCode: string;
    FSchemaFile: string;
  public
    constructor CreateSchema(const AConstraintCode, Msg, ASchemaFile: string; ALine, AColumn: Integer);
    property ConstraintCode: string read FConstraintCode;
    property SchemaFile: string read FSchemaFile;
  end;

  { Finds the schema documents: an explicit catalog, documents in memory and
    files. Loading only reads the resolver (but for
    LandrixXmlXsdLoadSchemaFromUtf8 and LandrixXmlXsdLoadSchemaFromStream,
    which add their document), so several threads can load with one that is
    complete. }
  TLandrixXmlXsdResolver = class
  private
    FMemory: TLandrixXmlMemoryFiles;
    FNamespaces: TLandrixXmlUtf8Array;
    FNamespaceFiles: TStringList;
    FLocations: TLandrixXmlUtf8Array;
    FLocationFiles: TStringList;
  public
    constructor Create;
    destructor Destroy; override;
    { A schema document in memory. Name is written like a file path, such as
      'common/types.xsd' ("\" is the same as "/"; "." and ".." are resolved
      in the text alone, the current directory does not matter; case is
      ignored on Windows and macOS). A document of the same name is
      replaced, and a file of that name is not read (what a file includes is
      looked up by its full path, or by the name the catalog gives). An
      include, import or redefine in a document from memory is resolved relative to its name
      and only among the documents in memory; a file is read for it only if
      the catalog (AddNamespace, AddLocation) or an override of Resolve names
      one. Text is UTF-8 whatever its XML declaration says (a string:
      LandrixXmlStringToUtf8). }
    procedure AddUtf8(const Name: string; const Text: TLandrixXmlUtf8);
    { The same with the bytes from the stream's position to its end, in the
      encoding their byte order mark or XML declaration names. They are
      copied; the stream stays the caller's. }
    procedure AddStream(const Name: string; Stream: TStream);
    { An import of NamespaceUri reads FileName (a file or the name of a
      document in memory), whatever its location. }
    procedure AddNamespace(const NamespaceUri: TLandrixXmlUtf8; const FileName: string);
    { A schemaLocation written exactly as Location reads FileName. }
    procedure AddLocation(const Location: TLandrixXmlUtf8; const FileName: string);
    { The file or the document in memory to read, or '' if there is none.
      BaseFile is the including schema document; NamespaceUri the namespace
      of an import (IsImport). The default: the catalog, then Location
      (percent-decoded) relative to BaseFile if there is such a document in
      memory or, for a BaseFile that is a file, such a file; locations with
      a URI scheme such as http: give ''. }
    function Resolve(const BaseFile: string; const Location, NamespaceUri: TLandrixXmlUtf8;
      IsImport: Boolean): string; virtual;
  end;

{ Loads the schema whose entry document is FileName: a document in the
  memory of Resolver with that name, else the file. Resolver may be nil
  (the default resolution). The caller owns the result. }
function LandrixXmlXsdLoadSchema(const FileName: string;
  Resolver: TLandrixXmlXsdResolver = nil): TLandrixXmlXsdSchemaSet;

{ Loads the schema whose entry document is Text, without touching the disk
  (see TLandrixXmlXsdResolver.AddUtf8). Name is its place among the
  documents in memory, to which its includes are relative, and its name in
  Files, EntryFile and messages. If a resolver is given, Text is added to it
  under Name. An include or import that is not found is skipped and listed
  in the Warnings of the result (but for an import without schemaLocation,
  which is skipped silently). The caller owns the result. }
function LandrixXmlXsdLoadSchemaFromUtf8(const Text: TLandrixXmlUtf8; const Name: string = 'schema.xsd';
  Resolver: TLandrixXmlXsdResolver = nil): TLandrixXmlXsdSchemaSet;
{ The same with a stream (see TLandrixXmlXsdResolver.AddStream). }
function LandrixXmlXsdLoadSchemaFromStream(Stream: TStream; const Name: string = 'schema.xsd';
  Resolver: TLandrixXmlXsdResolver = nil): TLandrixXmlXsdSchemaSet;

implementation

uses
  LandrixXmlDecimal;

const
  XsiNamespace = 'http://www.w3.org/2001/XMLSchema-instance';

type
  { the namespace declarations in scope at a node of a schema document }
  TNodeContext = class(TLandrixXmlXsdNamespaceContext)
  private
    FNode: TLandrixXmlNode;
  public
    constructor Create(Node: TLandrixXmlNode);
    function LookupNamespace(const Prefix: TLandrixXmlUtf8; out NamespaceUri: TLandrixXmlUtf8): Boolean;
      override;
  end;

constructor TNodeContext.Create(Node: TLandrixXmlNode);
begin
  inherited Create;
  FNode := Node;
end;

function TNodeContext.LookupNamespace(const Prefix: TLandrixXmlUtf8; out NamespaceUri: TLandrixXmlUtf8): Boolean;
begin
  Result := FNode.LookupNamespace(Prefix, NamespaceUri);
end;

{ Xerces' checkDefaultValid: the value and then its canonical form must
  be valid for the type; QName prefixes resolve at Node }
function ValidTwice(T: TLandrixXmlXsdSimpleType; const Text: TLandrixXmlUtf8; Node: TLandrixXmlNode;
  out Canonical: TLandrixXmlXsdValue; out Error: TLandrixXmlXsdError): Boolean;
var
  Value: TLandrixXmlXsdValue;
  Context: TNodeContext;
begin
  Context := TNodeContext.Create(Node);
  try
    Result := T.Validate(Text, Context, Value, Error) and
      T.Validate(LandrixXmlXsdValueText(Value), Context, Canonical, Error);
  finally
    Context.Free;
  end;
end;

{ ---------------------------------------------------------------------- }
{ ELandrixXmlXsdSchemaError                                              }
{ ---------------------------------------------------------------------- }

constructor ELandrixXmlXsdSchemaError.CreateSchema(const AConstraintCode, Msg, ASchemaFile: string;
  ALine, AColumn: Integer);
begin
  inherited CreateAt(xecSchema, Msg, ALine, AColumn, -1);
  FConstraintCode := AConstraintCode;
  FSchemaFile := ASchemaFile;
end;

{ ---------------------------------------------------------------------- }
{ TLandrixXmlXsdResolver                                                 }
{ ---------------------------------------------------------------------- }

constructor TLandrixXmlXsdResolver.Create;
begin
  inherited Create;
  FMemory := TLandrixXmlMemoryFiles.Create;
  FNamespaceFiles := TStringList.Create;
  FLocationFiles := TStringList.Create;
end;

destructor TLandrixXmlXsdResolver.Destroy;
begin
  FNamespaceFiles.Free;
  FLocationFiles.Free;
  FMemory.Free;
  inherited Destroy;
end;

procedure TLandrixXmlXsdResolver.AddUtf8(const Name: string; const Text: TLandrixXmlUtf8);
begin
  FMemory.Add(Name, Text, True);
end;

procedure TLandrixXmlXsdResolver.AddStream(const Name: string; Stream: TStream);
begin
  FMemory.AddStream(Name, Stream);
end;

procedure TLandrixXmlXsdResolver.AddNamespace(const NamespaceUri: TLandrixXmlUtf8; const FileName: string);
begin
  SetLength(FNamespaces, Length(FNamespaces) + 1);
  FNamespaces[High(FNamespaces)] := NamespaceUri;
  FNamespaceFiles.Add(FileName);
end;

procedure TLandrixXmlXsdResolver.AddLocation(const Location: TLandrixXmlUtf8; const FileName: string);
begin
  SetLength(FLocations, Length(FLocations) + 1);
  FLocations[High(FLocations)] := Location;
  FLocationFiles.Add(FileName);
end;

function HexDigit(C: AnsiChar): Integer;
begin
  case C of
    '0'..'9': Result := Ord(C) - Ord('0');
    'a'..'f': Result := Ord(C) - Ord('a') + 10;
    'A'..'F': Result := Ord(C) - Ord('A') + 10;
  else
    Result := -1;
  end;
end;

function PercentDecoded(const S: TLandrixXmlUtf8): TLandrixXmlUtf8;
var
  I, N, Hi, Lo: Integer;
begin
  Result := S;
  N := 0;
  I := 1;
  while I <= Length(S) do
  begin
    Inc(N);
    if (S[I] = '%') and (I + 2 <= Length(S)) then
    begin
      Hi := HexDigit(AnsiChar(S[I + 1]));
      Lo := HexDigit(AnsiChar(S[I + 2]));
      if (Hi >= 0) and (Lo >= 0) then
      begin
        Result[N] := AnsiChar(Hi * 16 + Lo);
        Inc(I, 3);
        Continue;
      end;
    end;
    Result[N] := S[I];
    Inc(I);
  end;
  SetLength(Result, N);
end;

function HasScheme(const S: TLandrixXmlUtf8): Boolean;
var
  I: Integer;
begin
  Result := False;
  for I := 1 to Length(S) do
    case S[I] of
      'a'..'z', 'A'..'Z', '0'..'9', '+', '-', '.':
        ;
      ':':
        begin
          { a drive letter is not a scheme }
          Result := I > 2;
          Exit;
        end;
    else
      Exit;
    end;
end;

{ whether Path starts with a drive and a delimiter (Windows) }
function DriveRooted(const Path: string): Boolean;
begin
  {$IFDEF MSWINDOWS}
  Result := (Length(Path) > 2) and (Path[2] = ':') and (Path[3] = '\') and
    ((Path[1] >= 'A') and (Path[1] <= 'Z') or (Path[1] >= 'a') and (Path[1] <= 'z'));
  {$ELSE}
  Result := (Path = '') and False;
  {$ENDIF}
end;

function TLandrixXmlXsdResolver.Resolve(const BaseFile: string;
  const Location, NamespaceUri: TLandrixXmlUtf8; IsImport: Boolean): string;
var
  I: Integer;
  Path: string;
  Base, Found: TLandrixXmlMemoryFile;
begin
  Result := '';
  if IsImport then
    for I := 0 to Integer(Length(FNamespaces)) - 1 do
      if FNamespaces[I] = NamespaceUri then
      begin
        Result := FNamespaceFiles[I];
        Exit;
      end;
  for I := 0 to Integer(Length(FLocations)) - 1 do
    if FLocations[I] = Location then
    begin
      Result := FLocationFiles[I];
      Exit;
    end;
  if (Location = '') or HasScheme(Location) then
    Exit;
  Path := LandrixXmlUtf8ToString(PercentDecoded(Location));
  Base := FMemory.Find(BaseFile);
  if Base <> nil then
  begin
    { a document from memory never looks on the disk by itself }
    Found := FMemory.Find(LandrixXmlMemoryFileCombine(Base.Name, Path));
    if Found <> nil then
      Result := Found.Name;
    Exit;
  end;
  for I := 1 to Length(Path) do
    if (Path[I] = '/') or (Path[I] = '\') then
      Path[I] := PathDelim;
  { an absolute path ("/x.xsd", "D:/x.xsd") is not relative to the including file }
  if (Path[1] = PathDelim) or DriveRooted(Path) then
    Path := ExpandFileName(Path)
  else
    Path := ExpandFileName(ExtractFilePath(BaseFile) + Path);
  Found := FMemory.Find(Path);
  if Found <> nil then
    Result := Found.Name
  else if FileExists(Path) then
    Result := Path;
end;

{ ---------------------------------------------------------------------- }
{ Loader                                                                 }
{ ---------------------------------------------------------------------- }

type
  TSchemaDoc = class
    FileName: string;
    Root: TLandrixXmlNode;
    TargetNamespace: TLandrixXmlUtf8;
    Chameleon: Boolean;
    ElementQualified: Boolean;
    AttributeQualified: Boolean;
    FinalDefault: TLandrixXmlXsdDerivations;
    BlockDefault: TLandrixXmlXsdDerivations;
    { the namespaces of the document's xs:import elements ('' for one
      without namespace), loaded or not }
    Imports: TLandrixXmlUtf8Array;
  end;

  TPendingKind = (pkElement, pkAttribute, pkComplexType, pkSimpleType, pkGroup, pkAttributeGroup,
    pkNotation);
  TPendingState = (psNew, psResolving, psDone);

  { A global declaration or definition found in a schema document, built
    on first use. Original is the component a redefinition replaces. }
  TPending = class
    Kind: TPendingKind;
    Node: TLandrixXmlNode;
    Doc: TSchemaDoc;
    NamespaceUri: TLandrixXmlUtf8;
    Name: TLandrixXmlUtf8;
    Original: TPending;
    Component: TObject;
    State: TPendingState;
    { a group being resolved: the element depth it started at }
    ResolveDepth: Integer;
  end;

  { An attribute use being collected, or a prohibition. }
  TAttributeItem = class
    Decl: TLandrixXmlXsdAttributeDecl;
    { the xs:attribute element of the use: an attribute group referenced
      twice gives the same use again }
    Source: TLandrixXmlNode;
    { the schema document of Source: a chameleon document included into
      two namespaces gives two uses of one node }
    SourceDoc: TSchemaDoc;
    Required: Boolean;
    Prohibited: Boolean;
    ValueConstraint: TLandrixXmlXsdValueConstraint;
    ConstraintValue: TLandrixXmlUtf8;
    ConstraintActual: TLandrixXmlXsdValue;
  end;

  { An attribute use the loader built, with the xs:attribute element it
    comes from. Xerces compares the uses of a type and its extension by
    identity: the uses of one attribute group are the same objects in every
    type that references it, so a base and its extension may both reference
    the group (not ct-props-correct.4). }
  TLoaderAttributeUse = class(TLandrixXmlXsdAttributeUse)
  public
    Source: TLandrixXmlNode;
    SourceDoc: TSchemaDoc;
  end;

  { an element declaration with a value constraint or a substitution
    group head, checked when every type is complete }
  TElementValueCheck = class
    Decl: TLandrixXmlXsdElementDecl;
    Doc: TSchemaDoc;
    Node: TLandrixXmlNode;
  end;

  { the substitution group of a head: Members as Xerces'
    getSubstitutionGroup lists them, Extra the further elements it
    accepts in documents (types derived from a member of a union) }
  TSubstitutionGroup = class
    Members: TList;
    Extra: TList;
    constructor Create;
    destructor Destroy; override;
  end;

  { a complex type whose content is checked when every type is complete,
    as in Xerces' fullSchemaChecking: the consistency of the element
    declarations and the Unique Particle Attribution of its model (if
    CheckModel), and between them, if BasePending is set, the restriction
    of the base type's particle }
  TTypeCheck = class
    T: TLandrixXmlXsdComplexType;
    Doc: TSchemaDoc;
    Node: TLandrixXmlNode;
    { the component being built when the type was }
    Current: TPending;
    CheckModel: Boolean;
    BasePending: TPending;
  end;

  { an element declaration whose type is built once the complex types
    being filled are complete }
  TDeferredElement = class
    Decl: TLandrixXmlXsdElementDecl;
    Doc: TSchemaDoc;
    Node: TLandrixXmlNode;
    { the component being built when the element was }
    Current: TPending;
    { an element of an all group with other bounds than 0 or 1: reported
      after the type, as Xerces does (cos-all-limited.2) }
    BoundsFile: string;
    BoundsNode: TLandrixXmlNode;
    { its type is built }
    Done: Boolean;
  end;

  TKeyRefFixup = class
    Constraint: TLandrixXmlXsdIdentityConstraint;
    NamespaceUri: TLandrixXmlUtf8;
    Name: TLandrixXmlUtf8;
    FileName: string;
    Line: Integer;
    Column: Integer;
  end;

  TLoader = class
  private
    FSet: TLandrixXmlXsdSchemaSet;
    FResolver: TLandrixXmlXsdResolver;
    FDomFiles: TStringList;
    FDocs: TObjectList;
    FDocMap: TLandrixXmlXsdNameMap;
    FPendings: TObjectList;
    FMaps: array[TPendingKind] of TLandrixXmlXsdNameMap;
    FLocalCache: TLandrixXmlXsdNameMap;
    FIdentity: TLandrixXmlXsdNameMap;
    FFixups: TObjectList;
    FValueChecks: TObjectList;
    FTypeChecks: TObjectList;
    { the global element declarations, in the order they were built }
    FGlobalElements: TList;
    { the elements resolving their substitution group head (circularity) }
    FHeadChain: TList;
    { the elements that take the type of their head once it is known }
    FHeadTyped: TList;
    { the content models with particles, to receive the substitutes }
    FModels: TList;
    { how many of them have their members as substitutes already }
    FMembersAdded: Integer;
    FSubGroups: TObjectList;
    FSubGroupMap: TLandrixXmlXsdNameMap;
    { the skipped documents: namespace, tab, description }
    FSkipped: TStringList;
    { the documents checked against the schema for schemas }
    FCheckedFiles: TStringList;
    { the simple types with an enumeration facet of their own }
    FEnumerated: TList;
    FCurrent: TPending;
    { the element declarations whose types are being built: a group
      reference is circular only within the same element }
    FElementDepth: Integer;
    { the complex types being filled; while there are any, the types of
      the element declarations met are built afterwards (Xerces traverses
      the elements of a global component's particles after it) }
    FTypeDepth: Integer;
    { True while the attributes of an attribute group are collected, false
      for those of a complex type (the code of a duplicate) }
    FInAttributeGroup: Boolean;
    FDeferred: TObjectList;
    FDraining: Boolean;
    { the named complex types filled while the deferred elements are
      built: only their elements are deferred then (Xerces has traversed
      the global components before, and builds the others at once) }
    FDrainNamed: Integer;
    procedure Fail(Doc: TSchemaDoc; Node: TLandrixXmlNode; const Msg: string);
    procedure Unsupported(Doc: TSchemaDoc; Node: TLandrixXmlNode; const What: string);
    function Existing(const FileName: string): string;
    function LoadDom(const FileName: string): TLandrixXmlDocument;
    procedure Skip(Doc: TSchemaDoc; Node: TLandrixXmlNode; const Kind: string;
      const NamespaceUri, Location: TLandrixXmlUtf8; Warn: Boolean);
    procedure CheckDirective(Doc: TSchemaDoc; Node: TLandrixXmlNode);
    procedure FailCheck(const FileName: string; Node: TLandrixXmlNode; const Code, Msg: string);
    function CheckSimpleTypeChild(const FileName: string; Node: TLandrixXmlNode;
      const Kind: TLandrixXmlUtf8): Boolean;
    procedure CheckSchemaNode(const FileName: string; Node: TLandrixXmlNode; const AKind: TLandrixXmlUtf8;
      Ids: TLandrixXmlXsdNameMap);
    procedure CheckSchemaText(const FileName: string; Node: TLandrixXmlNode);
    procedure CheckSchemaDocument(const FileName: string; Root: TLandrixXmlNode);
    function HasNamespaceDocument(const NamespaceUri: TLandrixXmlUtf8): Boolean;
    function LoadDocument(const FileName: string; Including: TSchemaDoc; IsImport: Boolean;
      const ImportNamespace: TLandrixXmlUtf8; Node: TLandrixXmlNode): TSchemaDoc;
    procedure Collect(Doc: TSchemaDoc; Node: TLandrixXmlNode; Kind: TPendingKind);
    procedure ApplyRedefine(Doc: TSchemaDoc; Redefine: TLandrixXmlNode; Redefined: TSchemaDoc);
    function CountSelfReferences(Doc: TSchemaDoc; Node: TLandrixXmlNode; const ElementName,
      Name: TLandrixXmlUtf8): Integer;
    procedure CheckRedefinition(Doc: TSchemaDoc; Node: TLandrixXmlNode; Kind: TPendingKind;
      const Name: TLandrixXmlUtf8);
    procedure CheckAttributeGroupRestriction(P: TPending; Items: TObjectList; Wildcard: TLandrixXmlXsdWildcard);
    procedure CheckGroupIds(P: TPending; Items: TObjectList);
    function ComplexPending(const NamespaceUri, LocalName: TLandrixXmlUtf8;
      SelfOwner: TLandrixXmlNode = nil): TPending;
    function GroupAsType(const Name: TLandrixXmlUtf8; Items: TObjectList;
      Wildcard: TLandrixXmlXsdWildcard): TLandrixXmlXsdComplexType;
    procedure CheckAllowedNamespace(Doc: TSchemaDoc; Node: TLandrixXmlNode; const Value,
      NamespaceUri: TLandrixXmlUtf8; XsdAllowed: Boolean);
    function ResolveQName(Doc: TSchemaDoc; Node: TLandrixXmlNode; const Value: TLandrixXmlUtf8;
      out NamespaceUri, LocalName: TLandrixXmlUtf8): Boolean;
    function QNameAttr(Doc: TSchemaDoc; Node: TLandrixXmlNode; const AttrName: TLandrixXmlUtf8;
      out NamespaceUri, LocalName: TLandrixXmlUtf8): Boolean;
    function FindPending(Kind: TPendingKind; const NamespaceUri, LocalName: TLandrixXmlUtf8;
      SelfOwner: TLandrixXmlNode = nil): TPending;
    function MissingText(const What: string; const NamespaceUri, LocalName: TLandrixXmlUtf8): string;
    function LocalKey(Doc: TSchemaDoc; Node: TLandrixXmlNode): TLandrixXmlUtf8;
    { components }
    function ResolveElement(P: TPending): TLandrixXmlXsdElementDecl;
    function ResolveAttribute(P: TPending): TLandrixXmlXsdAttributeDecl;
    function ResolveComplexType(P: TPending; NeedComplete: Boolean): TLandrixXmlXsdComplexType;
    function ResolveSimpleType(P: TPending): TLandrixXmlXsdSimpleType;
    procedure ResolveTypeRef(Doc: TSchemaDoc; Node: TLandrixXmlNode; const AttrName: TLandrixXmlUtf8;
      out Simple: TLandrixXmlXsdSimpleType; out Complex: TLandrixXmlXsdComplexType; out Pending: TPending);
    procedure SetFinal(Component: TObject; Doc: TSchemaDoc; Node: TLandrixXmlNode);
    procedure CheckSimpleBase(Doc: TSchemaDoc; Node, TypeNode: TLandrixXmlNode; const Name: TLandrixXmlUtf8;
      Base: TLandrixXmlXsdSimpleType; Kind: TLandrixXmlXsdDerivation);
    function SimpleTypeRef(Doc: TSchemaDoc; Node: TLandrixXmlNode; const NamespaceUri,
      LocalName: TLandrixXmlUtf8; SelfOwner: TLandrixXmlNode = nil): TLandrixXmlXsdSimpleType;
    function BuildElement(Doc: TSchemaDoc; Node: TLandrixXmlNode; Global: Boolean;
      P: TPending): TLandrixXmlXsdElementDecl;
    function LocalElement(Doc: TSchemaDoc; Node: TLandrixXmlNode): TLandrixXmlXsdElementDecl;
    function BuildAttribute(Doc: TSchemaDoc; Node: TLandrixXmlNode; Global: Boolean;
      P: TPending): TLandrixXmlXsdAttributeDecl;
    function BuildSimpleType(Doc: TSchemaDoc; Node: TLandrixXmlNode; const Name: TLandrixXmlUtf8;
      P: TPending): TLandrixXmlXsdSimpleType;
    procedure AddFacets(Doc: TSchemaDoc; Restriction: TLandrixXmlNode; T: TLandrixXmlXsdSimpleType);
    procedure ResolveNotation(P: TPending);
    procedure CheckNotationEnumeration(Doc: TSchemaDoc; Node: TLandrixXmlNode; const Value: TLandrixXmlUtf8;
      Context: TLandrixXmlXsdNamespaceContext);
    procedure CheckNotationType(Doc: TSchemaDoc; Node: TLandrixXmlNode; const What, Name: TLandrixXmlUtf8;
      T: TLandrixXmlXsdSimpleType);
    function CreateComplexType(Doc: TSchemaDoc; Node: TLandrixXmlNode; const Name: TLandrixXmlUtf8;
      P: TPending): TLandrixXmlXsdComplexType;
    procedure FillComplexType(T: TLandrixXmlXsdComplexType; Doc: TSchemaDoc; Node: TLandrixXmlNode;
      P: TPending);
    function BuildComplexType(Doc: TSchemaDoc; Node: TLandrixXmlNode): TLandrixXmlXsdComplexType;
    procedure FillTypeDeferring(T: TLandrixXmlXsdComplexType; Doc: TSchemaDoc; Node: TLandrixXmlNode;
      P: TPending);
    procedure FinishElement(D: TLandrixXmlXsdElementDecl; Doc: TSchemaDoc; Node: TLandrixXmlNode);
    procedure FinishDeferred(First: Integer);
    function Deferring: Boolean;
    function WildcardFor(Doc: TSchemaDoc; Node: TLandrixXmlNode): TLandrixXmlXsdWildcard;
    function CombineWildcards(A, B: TLandrixXmlXsdWildcard; Union: Boolean; Doc: TSchemaDoc;
      Node: TLandrixXmlNode): TLandrixXmlXsdWildcard;
    function BuildParticle(Doc: TSchemaDoc; Node: TLandrixXmlNode): TLandrixXmlXsdParticle;
    function BuildCompositor(Doc: TSchemaDoc; Node: TLandrixXmlNode; MinOccurs,
      MaxOccurs: Integer): TLandrixXmlXsdParticle;
    function ParticleOfChildren(Doc: TSchemaDoc; Parent: TLandrixXmlNode): TLandrixXmlXsdParticle;
    function EffectiveParticle(Doc: TSchemaDoc; TypeNode: TLandrixXmlNode): TLandrixXmlXsdParticle;
    function HasOwnParticle(Doc: TSchemaDoc; Parent: TLandrixXmlNode): Boolean;
    procedure CheckAttributeRestriction(Doc: TSchemaDoc; Node: TLandrixXmlNode; T,
      BaseType: TLandrixXmlXsdComplexType; Items: TObjectList; Wildcard: TLandrixXmlXsdWildcard);
    procedure CollectAttributes(Doc: TSchemaDoc; Parent: TLandrixXmlNode; Items: TObjectList;
      var Wildcard: TLandrixXmlXsdWildcard);
    procedure CollectOwnAttributes(Doc: TSchemaDoc; Parent: TLandrixXmlNode; Items: TObjectList;
      var Wildcard: TLandrixXmlXsdWildcard; InGroup: Boolean);
    procedure CheckNewAttribute(Doc: TSchemaDoc; Node: TLandrixXmlNode; Items: TObjectList;
      Item: TAttributeItem; Count: Integer);
    function BuildIdentity(Doc: TSchemaDoc; Node: TLandrixXmlNode): TLandrixXmlXsdIdentityConstraint;
    function ParsePaths(Doc: TSchemaDoc; Node: TLandrixXmlNode; const Expr: TLandrixXmlUtf8;
      IsField: Boolean): TLandrixXmlXsdPaths;
    procedure ResolveAll;
    procedure CheckElementValue(Check: TElementValueCheck);
    procedure CheckSubstitution(Check: TElementValueCheck);
    procedure ApplyHeadType(D: TLandrixXmlXsdElementDecl);
    function SubstitutableType(DS: TLandrixXmlXsdSimpleType; DC: TLandrixXmlXsdComplexType;
      BS: TLandrixXmlXsdSimpleType; BC: TLandrixXmlXsdComplexType; Blocking: TLandrixXmlXsdDerivations;
      out ViaUnion: Boolean): Boolean;
    procedure BuildSubstitutionGroups;
    function GroupOf(Head: TLandrixXmlXsdElementDecl): TSubstitutionGroup;
    procedure AddSubstitutes(Extra: Boolean);
    function CheckAttributeValue(Doc: TSchemaDoc; Node: TLandrixXmlNode; Decl: TLandrixXmlXsdAttributeDecl;
      const Value: TLandrixXmlUtf8): TLandrixXmlXsdValue;
    procedure CheckElementsConsistent(Doc: TSchemaDoc; Node: TLandrixXmlNode; Particle: TLandrixXmlXsdParticle;
      Seen: TLandrixXmlXsdNameMap);
    function OwnParticle(Doc: TSchemaDoc; Parent: TLandrixXmlNode; Mixed: Boolean): TLandrixXmlXsdParticle;
    function TypeParticle(Doc: TSchemaDoc; TypeNode: TLandrixXmlNode): TLandrixXmlXsdParticle;
    function ElementTypeDerivationOk(D, B: TLandrixXmlXsdElementDecl): Boolean;
    function NameAndTypeOk(D, B: TLandrixXmlXsdParticle; out Code: string): Boolean;
    function ParticleRestricts(D, B: TLandrixXmlXsdParticle; CheckWildcardOccurs: Boolean;
      out Code: string): Boolean;
    function ParticleRestrictsSub(D, B: TLandrixXmlXsdParticle; CheckWildcardOccurs, DSub, BSub: Boolean;
      out Code: string; out BExpanded: Boolean): Boolean;
    function ExpandedChildren(P: TLandrixXmlXsdParticle; Sub: Boolean): TList;
    function RecurseOk(DChildren, BChildren: TList; DMin, DMax, BMin, BMax: Int64; DSub, BSub: Boolean;
      out Code: string): Boolean;
    function RecurseLaxOk(DChildren, BChildren: TList; DMin, DMax, BMin, BMax: Int64; DSub, BSub: Boolean;
      out Code: string): Boolean;
    function RecurseUnorderedOk(DChildren, BChildren: TList; DMin, DMax, BMin, BMax: Int64;
      DSub, BSub: Boolean; out Code: string): Boolean;
    function OwnIsAll(Doc: TSchemaDoc; Parent: TLandrixXmlNode): Boolean;
    function MapAndSumOk(DChildren, BChildren: TList; DMin, DMax, BMin, BMax: Int64; DSub, BSub: Boolean;
      out Code: string): Boolean;
    function NSRecurseCheckCardinalityOk(DChildren: TList; DMin, DMax: Int64; W: TLandrixXmlXsdParticle;
      CheckWildcardOccurs, DSub: Boolean; out Code: string): Boolean;
    procedure CheckType(Check: TTypeCheck);
    procedure CheckGroupRestriction(P: TPending);
  public
    constructor Create(Resolver: TLandrixXmlXsdResolver);
    destructor Destroy; override;
    function Load(const FileName: string): TLandrixXmlXsdSchemaSet;
  end;

{ --- helpers ----------------------------------------------------------- }

function IsXs(Node: TLandrixXmlNode; const LocalName: TLandrixXmlUtf8): Boolean;
begin
  Result := (Node <> nil) and Node.IsElement and (Node.LocalNameUtf8 = LocalName) and
    (Node.NamespaceUriUtf8 = LandrixXmlXsdNamespace);
end;

function IsSpace(C: AnsiChar): Boolean;
begin
  Result := (C = ' ') or (C = #9) or (C = #10) or (C = #13);
end;

function Trimmed(const S: TLandrixXmlUtf8): TLandrixXmlUtf8;
var
  First, Last: Integer;
begin
  First := 1;
  Last := Length(S);
  while (First <= Last) and IsSpace(AnsiChar(S[First])) do
    Inc(First);
  while (Last >= First) and IsSpace(AnsiChar(S[Last])) do
    Dec(Last);
  Result := Copy(S, First, Last - First + 1);
end;

function Attr(Node: TLandrixXmlNode; const Name: TLandrixXmlUtf8; out Value: TLandrixXmlUtf8): Boolean;
begin
  Result := Node.TryAttributeValueUtf8('', Name, Value);
end;

function AttrTrimmed(Node: TLandrixXmlNode; const Name: TLandrixXmlUtf8; out Value: TLandrixXmlUtf8): Boolean;
begin
  Result := Node.TryAttributeValueUtf8('', Name, Value);
  if Result then
    Value := Trimmed(Value);
end;

function BoolAttr(Node: TLandrixXmlNode; const Name: TLandrixXmlUtf8): Boolean;
var
  Value: TLandrixXmlUtf8;
begin
  Result := AttrTrimmed(Node, Name, Value) and ((Value = 'true') or (Value = '1'));
end;

function Esc(const S: TLandrixXmlUtf8): string;
begin
  Result := LandrixXmlEscapeForMessage(S, 200);
end;

function QualifiedText(const NamespaceUri, LocalName: TLandrixXmlUtf8): string;
begin
  if NamespaceUri = '' then
    Result := Esc(LocalName)
  else
    Result := '{' + Esc(NamespaceUri) + '}' + Esc(LocalName);
end;

{ Xerces' name for an anonymous type: #AnonType_ followed by the name
  attributes of the enclosing elements up to the schema element. }
function AnonymousTypeName(Node: TLandrixXmlNode): TLandrixXmlUtf8;
var
  Parent: TLandrixXmlNode;
  Value: TLandrixXmlUtf8;
begin
  Result := '#AnonType_';
  Parent := Node.Parent;
  while (Parent <> nil) and Parent.IsElement and not IsXs(Parent, 'schema') do
  begin
    if Attr(Parent, 'name', Value) then
      Result := Result + Value;
    Parent := Parent.Parent;
  end;
end;

function PointerKey(P: Pointer): TLandrixXmlUtf8;
begin
  Result := LandrixXmlStringToUtf8(Format('%p', [P]));
end;

{ the final of a simple or complex type; empty for nil }
function FinalOf(Component: TObject): TLandrixXmlXsdDerivations;
begin
  if Component is TLandrixXmlXsdSimpleType then
    Result := TLandrixXmlXsdSimpleType(Component).Final
  else if Component is TLandrixXmlXsdComplexType then
    Result := TLandrixXmlXsdComplexType(Component).Final
  else
    Result := [];
end;

{ The value of a final or finalDefault attribute; #all stands for every
  derivation.
  Xerces deviation, not in the test suite: the final of a simple type
  keeps extension (from #all or from finalDefault), so it forbids simple
  content extending the type; XML Schema 1.0 drops it }
function ParseDerivations(const Value: TLandrixXmlUtf8): TLandrixXmlXsdDerivations;
var
  I, Start: Integer;
  Token: TLandrixXmlUtf8;
begin
  Result := [];
  I := 1;
  while I <= Integer(Length(Value)) do
  begin
    while (I <= Integer(Length(Value))) and IsSpace(AnsiChar(Value[I])) do
      Inc(I);
    Start := I;
    while (I <= Integer(Length(Value))) and not IsSpace(AnsiChar(Value[I])) do
      Inc(I);
    Token := Copy(Value, Start, I - Start);
    if Token = '#all' then
      Result := [xdExtension, xdRestriction, xdList, xdUnion]
    else if Token = 'extension' then
      Include(Result, xdExtension)
    else if Token = 'restriction' then
      Include(Result, xdRestriction)
    else if Token = 'list' then
      Include(Result, xdList)
    else if Token = 'union' then
      Include(Result, xdUnion)
    else if Token = 'substitution' then
      Include(Result, xdSubstitution);
  end;
end;

{ The value of a block or blockDefault attribute; #all stands for
  extension, restriction and substitution (Xerces) }
function ParseBlock(const Value: TLandrixXmlUtf8): TLandrixXmlXsdDerivations;
begin
  if Trimmed(Value) = '#all' then
    Result := [xdExtension, xdRestriction, xdSubstitution]
  else
    Result := ParseDerivations(Value) * [xdExtension, xdRestriction, xdSubstitution];
end;

{ --- TSubstitutionGroup -------------------------------------------------- }

constructor TSubstitutionGroup.Create;
begin
  inherited Create;
  Members := TList.Create;
  Extra := TList.Create;
end;

destructor TSubstitutionGroup.Destroy;
begin
  Members.Free;
  Extra.Free;
  inherited Destroy;
end;

{ --- TLoader ------------------------------------------------------------ }

constructor TLoader.Create(Resolver: TLandrixXmlXsdResolver);
var
  K: TPendingKind;
begin
  inherited Create;
  FResolver := Resolver;
  FDomFiles := TStringList.Create;
  FDomFiles.CaseSensitive := True;
  FDocs := TObjectList.Create(True);
  FDocMap := TLandrixXmlXsdNameMap.Create;
  FPendings := TObjectList.Create(True);
  for K := Low(TPendingKind) to High(TPendingKind) do
    FMaps[K] := TLandrixXmlXsdNameMap.Create;
  FLocalCache := TLandrixXmlXsdNameMap.Create;
  FIdentity := TLandrixXmlXsdNameMap.Create;
  FFixups := TObjectList.Create(True);
  FValueChecks := TObjectList.Create(True);
  FDeferred := TObjectList.Create(True);
  FTypeChecks := TObjectList.Create(True);
  FGlobalElements := TList.Create;
  FHeadChain := TList.Create;
  FHeadTyped := TList.Create;
  FModels := TList.Create;
  FSubGroups := TObjectList.Create(True);
  FSubGroupMap := TLandrixXmlXsdNameMap.Create;
  FSkipped := TStringList.Create;
  FCheckedFiles := TStringList.Create;
  FCheckedFiles.CaseSensitive := True;
  FEnumerated := TList.Create;
end;

destructor TLoader.Destroy;
var
  I: Integer;
  K: TPendingKind;
begin
  for I := 0 to Integer(FDomFiles.Count) - 1 do
    FDomFiles.Objects[I].Free;
  FDomFiles.Free;
  FDocs.Free;
  FDocMap.Free;
  FPendings.Free;
  for K := Low(TPendingKind) to High(TPendingKind) do
    FMaps[K].Free;
  FLocalCache.Free;
  FIdentity.Free;
  FFixups.Free;
  FValueChecks.Free;
  FDeferred.Free;
  FTypeChecks.Free;
  FGlobalElements.Free;
  FHeadChain.Free;
  FHeadTyped.Free;
  FModels.Free;
  FSubGroupMap.Free;
  FSubGroups.Free;
  FSkipped.Free;
  FCheckedFiles.Free;
  FEnumerated.Free;
  FSet.Free;
  inherited Destroy;
end;

procedure TLoader.Fail(Doc: TSchemaDoc; Node: TLandrixXmlNode; const Msg: string);
var
  FileName, Where: string;
  Line, Column: Integer;
begin
  FileName := '';
  Where := '';
  if Doc <> nil then
  begin
    FileName := Doc.FileName;
    Where := ' in ' + FileName;
  end;
  Line := 0;
  Column := 0;
  if (Doc <> nil) and (Node <> nil) then
  begin
    Line := Node.Line;
    Column := Node.Column;
  end;
  raise ELandrixXmlXsdSchemaError.CreateSchema('', 'XML Schema: ' + Msg + Where, FileName, Line, Column);
end;

procedure TLoader.Unsupported(Doc: TSchemaDoc; Node: TLandrixXmlNode; const What: string);
var
  Where: string;
begin
  Where := Doc.FileName;
  if (Node <> nil) and (Node.Line > 0) then
    Where := Where + ':' + IntToStr(Node.Line);
  raise ELandrixXmlError.CreateCode(xecUnsupported, 'XML Schema: not supported: ' + What + ' in ' + Where);
end;

{ the document in memory or the file a resolver returned, or '' when there
  is none (a catalog entry may name a missing file). The full path: one
  file is one document, whatever names it }
function TLoader.Existing(const FileName: string): string;
var
  Memory: TLandrixXmlMemoryFile;
begin
  Result := FileName;
  if Result = '' then
    Exit;
  Memory := FResolver.FMemory.Find(FileName);
  if Memory <> nil then
    Result := Memory.Name
  else if FileExists(Result) then
    Result := ExpandFileName(Result)
  else
    Result := '';
end;

{ a redefine that redefines something: it must resolve (4.2.2) }
function HasRedefinitions(Redefine: TLandrixXmlNode): Boolean;
var
  Child: TLandrixXmlNode;
begin
  Result := False;
  Child := Redefine.FirstChildElement;
  while Child <> nil do
  begin
    if not IsXs(Child, 'annotation') then
    begin
      Result := True;
      Exit;
    end;
    Child := Child.NextSiblingElement;
  end;
end;

procedure TLoader.Skip(Doc: TSchemaDoc; Node: TLandrixXmlNode; const Kind: string;
  const NamespaceUri, Location: TLandrixXmlUtf8; Warn: Boolean);
var
  Text: string;
begin
  if Kind = 'import' then
    Text := 'the import of ' + Esc(NamespaceUri) + ' (' + Esc(Location) + ', '
  else
    Text := 'the ' + Kind + ' of "' + Esc(Location) + '" (';
  Text := Text + Doc.FileName + ':' + IntToStr(Node.Line) + ')';
  FSkipped.Add(Esc(NamespaceUri) + #9 + Text);
  if Warn then
    FSet.Warnings.Add(Text + ' could not be resolved and was skipped');
end;

{ xs:include and xs:import contain at most one xs:annotation }
procedure TLoader.CheckDirective(Doc: TSchemaDoc; Node: TLandrixXmlNode);
var
  Child: TLandrixXmlNode;
  Seen: Boolean;
begin
  Seen := False;
  Child := Node.FirstChildElement;
  while Child <> nil do
  begin
    if not IsXs(Child, 'annotation') or Seen then
      Fail(Doc, Child, 'unexpected element "' + Esc(Child.NameUtf8) + '" in xs:' + Esc(Node.LocalNameUtf8));
    Seen := True;
    Child := Child.NextSiblingElement;
  end;
end;

function TLoader.LoadDom(const FileName: string): TLandrixXmlDocument;
var
  I: Integer;
  Memory: TLandrixXmlMemoryFile;
begin
  I := FDomFiles.IndexOf(LandrixXmlFileIdentity(FileName));
  if I >= 0 then
  begin
    Result := TLandrixXmlDocument(FDomFiles.Objects[I]);
    Exit;
  end;
  Result := TLandrixXmlDocument.Create;
  try
    Memory := FResolver.FMemory.Find(FileName);
    if Memory = nil then
      Result.LoadFromFile(FileName)
    else if Memory.IsUtf8 or (Memory.Bytes = '') then
      Result.LoadFromUtf8(Memory.Bytes)
    else
      Result.LoadFromBuffer(PAnsiChar(Memory.Bytes)^, Length(Memory.Bytes));
  except
    on E: ELandrixXmlError do
    begin
      Result.Free;
      { its position stays }
      E.Message := 'XML Schema document ' + FileName + ': ' + E.Message;
      raise;
    end;
    on E: Exception do
    begin
      Result.Free;
      raise;
    end;
  end;
  FDomFiles.AddObject(LandrixXmlFileIdentity(FileName), Result);
end;

{$I LandrixXmlXsdSchemaCheck.inc}

function TLoader.Load(const FileName: string): TLandrixXmlXsdSchemaSet;
var
  Path: string;
begin
  FSet := TLandrixXmlXsdSchemaSet.Create;
  if FResolver.FMemory.Find(FileName) <> nil then
    Path := Existing(FileName)
  else
  begin
    Path := ExpandFileName(FileName);
    if Existing(Path) = '' then
      raise ELandrixXmlXsdSchemaError.CreateSchema('', 'XML Schema document not found: ' + FileName, Path, 0, 0);
    Path := Existing(Path);
  end;
  FSet.EntryFile := Path;
  LoadDocument(Path, nil, False, '', nil);
  ResolveAll;
  Result := FSet;
  FSet := nil;
end;

{ True if a document loaded or being loaded has the target namespace
  NamespaceUri (Xerces: a grammar for it exists or is being built) }
function TLoader.HasNamespaceDocument(const NamespaceUri: TLandrixXmlUtf8): Boolean;
var
  I: Integer;
begin
  Result := False;
  for I := 0 to Integer(FDocs.Count) - 1 do
    if TSchemaDoc(FDocs[I]).TargetNamespace = NamespaceUri then
    begin
      Result := True;
      Exit;
    end;
end;

function TLoader.LoadDocument(const FileName: string; Including: TSchemaDoc; IsImport: Boolean;
  const ImportNamespace: TLandrixXmlUtf8; Node: TLandrixXmlNode): TSchemaDoc;
var
  Dom: TLandrixXmlDocument;
  Root, Child: TLandrixXmlNode;
  Tns, Effective, Value, Location, Ns: TLandrixXmlUtf8;
  HasTns, HasNs, HasLocation, Again, Found: Boolean;
  Key: TLandrixXmlUtf8;
  Name: TLandrixXmlUtf8;
  Target, Identity: string;
  Redefined: TSchemaDoc;
  I: Integer;
begin
  Dom := LoadDom(FileName);
  Root := Dom.Root;
  if not IsXs(Root, 'schema') then
  begin
    { the position in the document that is wrong; the message names the one
      that refers to it }
    Target := 'XML Schema: ' + FileName + ' is not an XML Schema document';
    if Including <> nil then
      Target := Target + ' (referred to by ' + Including.FileName + ' line ' + IntToStr(Node.Line) + ')';
    raise ELandrixXmlXsdSchemaError.CreateSchema('', Target, FileName, Root.Line, Root.Column);
  end;
  CheckSchemaDocument(FileName, Root);
  HasTns := AttrTrimmed(Root, 'targetNamespace', Tns);
  { Xerces deviation, not in the test suite. targetNamespace="" (also
    only white space) counts as absent, so an included document with it
    is a chameleon }
  if HasTns and (Tns = '') then
    HasTns := False;
  if not HasTns then
    Tns := '';
  if Including = nil then
    Effective := Tns
  else if IsImport then
  begin
    if Tns <> ImportNamespace then
      Fail(Including, Node, 'the imported document ' + FileName + ' has the target namespace "' +
        Esc(Tns) + '", not "' + Esc(ImportNamespace) + '"');
    Effective := Tns;
  end
  else
  begin
    if HasTns and (Tns <> Including.TargetNamespace) then
      Fail(Including, Node, 'the included document ' + FileName + ' has another target namespace');
    Effective := Including.TargetNamespace;
  end;
  Key := Effective + #9 + LandrixXmlStringToUtf8(LandrixXmlFileIdentity(FileName));
  Result := TSchemaDoc(FDocMap.Find('', Key));
  if Result <> nil then
    Exit;
  Result := TSchemaDoc.Create;
  FDocs.Add(Result);
  FDocMap.Add('', Key, Result);
  { one entry per file (a chameleon included into two namespaces is one
    file); compared by LandrixXmlFileIdentity, as TStringList.IndexOf ignores case
    also where the file system does not }
  Found := False;
  Identity := LandrixXmlFileIdentity(FileName);
  for I := 0 to FSet.Files.Count - 1 do
    if LandrixXmlFileIdentity(FSet.Files[I]) = Identity then
    begin
      Found := True;
      Break;
    end;
  if not Found then
    FSet.Files.Add(FileName);
  Result.FileName := FileName;
  Result.Root := Root;
  Result.TargetNamespace := Effective;
  Result.Chameleon := not HasTns and (Effective <> '');
  Result.ElementQualified := AttrTrimmed(Root, 'elementFormDefault', Value) and (Value = 'qualified');
  Result.AttributeQualified := AttrTrimmed(Root, 'attributeFormDefault', Value) and (Value = 'qualified');
  if Attr(Root, 'finalDefault', Value) then
    Result.FinalDefault := ParseDerivations(Value);
  if Attr(Root, 'blockDefault', Value) then
    Result.BlockDefault := ParseBlock(Value);
  Child := Root.FirstChildElement;
  while Child <> nil do
  begin
    if Child.NamespaceUriUtf8 <> LandrixXmlXsdNamespace then
      Fail(Result, Child, 'unexpected element "' + Esc(Child.NameUtf8) + '"');
    Name := Child.LocalNameUtf8;
    if Name = 'include' then
    begin
      CheckDirective(Result, Child);
      if not AttrTrimmed(Child, 'schemaLocation', Location) then
        Fail(Result, Child, 'include without schemaLocation');
      Target := Existing(FResolver.Resolve(Result.FileName, Location, '', False));
      if Target = '' then
        Skip(Result, Child, 'include', Result.TargetNamespace, Location, True)
      else
        LoadDocument(Target, Result, False, '', Child);
    end
    else if Name = 'import' then
    begin
      CheckDirective(Result, Child);
      HasNs := AttrTrimmed(Child, 'namespace', Ns);
      if not HasNs then
        Ns := '';
      { a document cannot import its own namespace (Xerces compares the
        namespace attribute with the target namespace, both maybe absent) }
      if not HasNs and (Result.TargetNamespace = '') then
        FailCheck(Result.FileName, Child, 'src-import.1.2', 'an import without namespace needs a target ' +
          'namespace in the importing document');
      if HasNs and (Ns <> '') and (Ns = Result.TargetNamespace) then
        FailCheck(Result.FileName, Child, 'src-import.1.1', 'the namespace "' + Esc(Ns) +
          '" of the import is the target namespace of the importing document');
      { Xerces deviation: schZ014_a, schZ014_b. namespace="" is accepted
        and stands for no namespace }
      Again := False;
      for I := 0 to Integer(Length(Result.Imports)) - 1 do
        if Result.Imports[I] = Ns then
          Again := True;
      SetLength(Result.Imports, Length(Result.Imports) + 1);
      Result.Imports[High(Result.Imports)] := Ns;
      HasLocation := AttrTrimmed(Child, 'schemaLocation', Location);
      if not HasLocation then
        Location := '';
      { Xerces deviation: schG3, schG12. As Xerces without
        honour-all-schemaLocations: a namespace that this document
        imported before (even if that import loaded nothing) or that a
        document loaded or being loaded already has is not imported again,
        whatever the location (also a document without target namespace
        that a chameleon include brought into another namespace) }
      if not Again and not HasNamespaceDocument(Ns) then
      begin
        Target := Existing(FResolver.Resolve(Result.FileName, Location, Ns, True));
        if Target = '' then
          Skip(Result, Child, 'import', Ns, Location, HasLocation)
        else
          LoadDocument(Target, Result, True, Ns, Child);
      end;
    end
    else if Name = 'redefine' then
    begin
      if not AttrTrimmed(Child, 'schemaLocation', Location) then
        Fail(Result, Child, 'redefine without schemaLocation');
      Target := Existing(FResolver.Resolve(Result.FileName, Location, '', False));
      if Target <> '' then
      begin
        Redefined := LoadDocument(Target, Result, False, '', Child);
        if Redefined <> nil then
          ApplyRedefine(Result, Child, Redefined);
      end
      else if HasRedefinitions(Child) then
        Fail(Result, Child, 'cannot resolve the redefine of "' + Esc(Location) + '"')
      else
        Skip(Result, Child, 'redefine', Result.TargetNamespace, Location, True);
    end
    else if Name = 'annotation' then
      { ignored }
    else if Name = 'element' then
      Collect(Result, Child, pkElement)
    else if Name = 'attribute' then
      Collect(Result, Child, pkAttribute)
    else if Name = 'complexType' then
      Collect(Result, Child, pkComplexType)
    else if Name = 'simpleType' then
      Collect(Result, Child, pkSimpleType)
    else if Name = 'group' then
      Collect(Result, Child, pkGroup)
    else if Name = 'attributeGroup' then
      Collect(Result, Child, pkAttributeGroup)
    else if Name = 'notation' then
      Collect(Result, Child, pkNotation)
    else
      Fail(Result, Child, 'unexpected element "' + Esc(Child.NameUtf8) + '"');
    Child := Child.NextSiblingElement;
  end;
end;

procedure TLoader.Collect(Doc: TSchemaDoc; Node: TLandrixXmlNode; Kind: TPendingKind);
var
  P: TPending;
  Name: TLandrixXmlUtf8;
  Clash: Boolean;
begin
  if not AttrTrimmed(Node, 'name', Name) or (Name = '') then
    Fail(Doc, Node, 'a global declaration without a name');
  { simple and complex types share their symbol space }
  Clash := False;
  if Kind = pkComplexType then
    Clash := FMaps[pkSimpleType].Find(Doc.TargetNamespace, Name) <> nil
  else if Kind = pkSimpleType then
    Clash := FMaps[pkComplexType].Find(Doc.TargetNamespace, Name) <> nil;
  P := TPending.Create;
  FPendings.Add(P);
  P.Kind := Kind;
  P.Node := Node;
  P.Doc := Doc;
  P.NamespaceUri := Doc.TargetNamespace;
  P.Name := Name;
  if Clash or not FMaps[Kind].Add(Doc.TargetNamespace, Name, P) then
    FailCheck(Doc.FileName, Node, 'sch-props-correct.2', 'duplicate global declaration of ' +
      QualifiedText(Doc.TargetNamespace, Name));
end;

{ The first child element that is not an annotation. }
function FirstContentChild(Node: TLandrixXmlNode): TLandrixXmlNode;
begin
  Result := Node.FirstChildElement;
  while IsXs(Result, 'annotation') do
    Result := Result.NextSiblingElement;
end;

{ True if the ref value Value at Node names the component Name of the
  document's namespace, as Xerces' findQName: no import is needed and an
  undeclared prefix stands for no namespace. }
function RefersTo(Doc: TSchemaDoc; Node: TLandrixXmlNode; const Value, Name: TLandrixXmlUtf8): Boolean;
var
  I: Integer;
  Prefix, LocalName, Ns: TLandrixXmlUtf8;
begin
  Prefix := '';
  LocalName := Value;
  for I := 1 to Length(Value) do
    if Value[I] = ':' then
    begin
      Prefix := Copy(Value, 1, I - 1);
      LocalName := Copy(Value, I + 1, MaxInt);
      Break;
    end;
  if not Node.LookupNamespace(Prefix, Ns) then
  begin
    Ns := '';
    if (Prefix = '') and Doc.Chameleon then
      Ns := Doc.TargetNamespace;
  end;
  Result := (Ns = Doc.TargetNamespace) and (LocalName = Name);
end;

{ Xerces' changeRedefineGroup: the references to the component Name of
  the document's namespace in the elements named ElementName (of any
  namespace, also inside annotations) below Node; a group that refers to
  itself must occur once (src-redefine.6.1.2). }
function TLoader.CountSelfReferences(Doc: TSchemaDoc; Node: TLandrixXmlNode; const ElementName,
  Name: TLandrixXmlUtf8): Integer;
var
  Child: TLandrixXmlNode;
  Value, Occurs: TLandrixXmlUtf8;
begin
  Result := 0;
  Child := Node.FirstChildElement;
  while Child <> nil do
  begin
    if Child.LocalNameUtf8 <> ElementName then
      Inc(Result, CountSelfReferences(Doc, Child, ElementName, Name))
    else if Attr(Child, 'ref', Value) and (Value <> '') and RefersTo(Doc, Child, Value, Name) then
    begin
      Inc(Result);
      if (ElementName = 'group') and ((Attr(Child, 'minOccurs', Occurs) and (Occurs <> '1')) or
        (Attr(Child, 'maxOccurs', Occurs) and (Occurs <> '1'))) then
        FailCheck(Doc.FileName, Child, 'src-redefine.6.1.2', 'the reference of the redefined group ' +
          QualifiedText(Doc.TargetNamespace, Name) + ' to itself must occur exactly once');
    end;
    Child := Child.NextSiblingElement;
  end;
end;

{ Xerces' renameRedefiningComponents: a redefined simple type restricts
  itself, a redefined complex type extends or restricts itself, and a
  redefined group or attribute group refers to itself at most once. }
procedure TLoader.CheckRedefinition(Doc: TSchemaDoc; Node: TLandrixXmlNode; Kind: TPendingKind;
  const Name: TLandrixXmlUtf8);
var
  Sub, Derivation: TLandrixXmlNode;
  Ns, LocalName: TLandrixXmlUtf8;
  Target: string;
begin
  Target := QualifiedText(Doc.TargetNamespace, Name);
  case Kind of
    pkSimpleType:
      begin
        Sub := FirstContentChild(Node);
        if Sub = nil then
          FailCheck(Doc.FileName, Node, 'src-redefine.5.a.a', 'the redefinition of ' + Target +
            ' must have a restriction');
        if not IsXs(Sub, 'restriction') then
          FailCheck(Doc.FileName, Node, 'src-redefine.5.a.b', 'the redefinition of ' + Target +
            ' must be a restriction, not xs:' + Esc(Sub.LocalNameUtf8));
        if not QNameAttr(Doc, Sub, 'base', Ns, LocalName) or (Ns <> Doc.TargetNamespace) or (LocalName <> Name) then
          FailCheck(Doc.FileName, Node, 'src-redefine.5.a.c', 'the restriction in the redefinition of ' + Target +
            ' must have the redefined type as its base');
      end;
    pkComplexType:
      begin
        Sub := FirstContentChild(Node);
        if Sub = nil then
          FailCheck(Doc.FileName, Node, 'src-redefine.5.b.a', 'the redefinition of ' + Target +
            ' must have simple or complex content');
        Derivation := FirstContentChild(Sub);
        if Derivation = nil then
          FailCheck(Doc.FileName, Sub, 'src-redefine.5.b.b', 'the redefinition of ' + Target +
            ' must have an extension or restriction');
        if not (IsXs(Derivation, 'restriction') or IsXs(Derivation, 'extension')) then
          FailCheck(Doc.FileName, Derivation, 'src-redefine.5.b.c', 'the redefinition of ' + Target +
            ' must have an extension or restriction, not xs:' + Esc(Derivation.LocalNameUtf8));
        if not QNameAttr(Doc, Derivation, 'base', Ns, LocalName) or (Ns <> Doc.TargetNamespace) or
          (LocalName <> Name) then
          FailCheck(Doc.FileName, Derivation, 'src-redefine.5.b.d', 'the ' + Esc(Derivation.LocalNameUtf8) +
            ' in the redefinition of ' + Target + ' must have the redefined type as its base');
      end;
    pkGroup:
      if CountSelfReferences(Doc, Node, 'group', Name) > 1 then
        FailCheck(Doc.FileName, Node, 'src-redefine.6.1.1', 'the redefinition of ' + Target +
          ' refers to itself more than once');
    pkAttributeGroup:
      if CountSelfReferences(Doc, Node, 'attributeGroup', Name) > 1 then
        FailCheck(Doc.FileName, Node, 'src-redefine.7.1', 'the redefinition of ' + Target +
          ' refers to itself more than once');
  else
    { elements, attributes and notations cannot be redefined }
  end;
end;

{ ag-props-correct.3: at most one attribute use of an attribute group
  has a type derived from ID (checked for every group, also an unused
  one, as Xerces does) }
procedure TLoader.CheckGroupIds(P: TPending; Items: TObjectList);
var
  I: Integer;
  Item: TAttributeItem;
  IdName: TLandrixXmlUtf8;
begin
  IdName := '';
  for I := 0 to Integer(Items.Count) - 1 do
  begin
    Item := TAttributeItem(Items[I]);
    if not Item.Prohibited and (Item.Decl.SimpleType <> nil) and Item.Decl.SimpleType.IsIdType then
    begin
      if IdName <> '' then
        FailCheck(P.Doc.FileName, P.Node, 'ag-props-correct.3', 'the attributes ' + Esc(IdName) + ' and ' +
          Esc(Item.Decl.Name) + ' of the attribute group ' + Esc(P.Name) + ' both have an ID type');
      IdName := Item.Decl.Name;
    end;
  end;
end;

{ Xerces' check of an attribute group redefinition without a reference
  to itself: it must restrict the original (src-redefine.7.2.2, reported
  with the code of the failed rule of validRestrictionOf). }
procedure TLoader.CheckAttributeGroupRestriction(P: TPending; Items: TObjectList; Wildcard: TLandrixXmlXsdWildcard);
var
  BaseItems: TObjectList;
  BaseWildcard: TLandrixXmlXsdWildcard;
  Derived, Base: TLandrixXmlXsdComplexType;
  Saved: TPending;
begin
  Derived := nil;
  Base := nil;
  BaseItems := TObjectList.Create(True);
  try
    Saved := FCurrent;
    FCurrent := P.Original;
    try
      BaseWildcard := nil;
      CollectOwnAttributes(P.Original.Doc, P.Original.Node, BaseItems, BaseWildcard, True);
    finally
      FCurrent := Saved;
    end;
    Derived := GroupAsType(P.Name, Items, Wildcard);
    Base := GroupAsType(P.Name, BaseItems, BaseWildcard);
    CheckAttributeRestriction(P.Doc, P.Node, Derived, Base, Items, Wildcard);
  finally
    Derived.Free;
    Base.Free;
    BaseItems.Free;
  end;
end;

{ An attribute group as the attribute uses of a complex type (not owned
  by the schema set); prohibited uses are left out, as in Xerces. }
function NewUse(Source: TLandrixXmlNode; SourceDoc: TSchemaDoc): TLandrixXmlXsdAttributeUse;
var
  U: TLoaderAttributeUse;
begin
  U := TLoaderAttributeUse.Create;
  U.Source := Source;
  U.SourceDoc := SourceDoc;
  Result := U;
end;

{ a new use with the origin of Use (an inherited or kept use of the base) }
function CopyUse(Use: TLandrixXmlXsdAttributeUse): TLandrixXmlXsdAttributeUse;
begin
  if Use is TLoaderAttributeUse then
    Result := NewUse(TLoaderAttributeUse(Use).Source, TLoaderAttributeUse(Use).SourceDoc)
  else
    Result := NewUse(nil, nil);
end;

{ Use and Item come from the same xs:attribute element of one document }
function IsSameUse(Use: TLandrixXmlXsdAttributeUse; Item: TAttributeItem): Boolean;
begin
  Result := (Use is TLoaderAttributeUse) and (Item.Source <> nil) and
    (TLoaderAttributeUse(Use).Source = Item.Source) and (TLoaderAttributeUse(Use).SourceDoc = Item.SourceDoc);
end;

function TLoader.GroupAsType(const Name: TLandrixXmlUtf8; Items: TObjectList;
  Wildcard: TLandrixXmlXsdWildcard): TLandrixXmlXsdComplexType;
var
  I: Integer;
  Item: TAttributeItem;
  Use: TLandrixXmlXsdAttributeUse;
begin
  Result := TLandrixXmlXsdComplexType.Create;
  Result.Name := Name;
  Result.DisplayName := Name;
  for I := 0 to Integer(Items.Count) - 1 do
  begin
    Item := TAttributeItem(Items[I]);
    if Item.Prohibited then
      Continue;
    Use := NewUse(Item.Source, Item.SourceDoc);
    Use.Decl := Item.Decl;
    Use.Required := Item.Required;
    Use.ValueConstraint := Item.ValueConstraint;
    Use.ConstraintValue := Item.ConstraintValue;
    Use.ConstraintActual := Item.ConstraintActual;
    Result.AddAttribute(Use);
  end;
  Result.AttributeWildcard := Wildcard;
end;

procedure TLoader.ApplyRedefine(Doc: TSchemaDoc; Redefine: TLandrixXmlNode; Redefined: TSchemaDoc);
var
  Child: TLandrixXmlNode;
  Kind, OtherKind: TPendingKind;
  Name: TLandrixXmlUtf8;
  Original, P: TPending;
begin
  Child := Redefine.FirstChildElement;
  while Child <> nil do
  begin
    if IsXs(Child, 'annotation') then
    begin
      Child := Child.NextSiblingElement;
      Continue;
    end;
    if IsXs(Child, 'simpleType') then
      Kind := pkSimpleType
    else if IsXs(Child, 'complexType') then
      Kind := pkComplexType
    else if IsXs(Child, 'group') then
      Kind := pkGroup
    else if IsXs(Child, 'attributeGroup') then
      Kind := pkAttributeGroup
    else
    begin
      Fail(Doc, Child, 'unexpected element "' + Esc(Child.NameUtf8) + '" in xs:redefine');
      Kind := pkGroup;
    end;
    if not AttrTrimmed(Child, 'name', Name) then
      Fail(Doc, Child, 'a redefinition without a name');
    Original := TPending(FMaps[Kind].Find(Doc.TargetNamespace, Name));
    { a simple type may redefine a complex one and the other way round
      (types share one symbol space); as Xerces renames the original,
      it leaves the map of its kind, and the derivation fails or holds
      as for any base of that kind }
    if (Original = nil) and (Kind in [pkSimpleType, pkComplexType]) then
    begin
      if Kind = pkSimpleType then
        OtherKind := pkComplexType
      else
        OtherKind := pkSimpleType;
      Original := TPending(FMaps[OtherKind].Find(Doc.TargetNamespace, Name));
      if Original <> nil then
        FMaps[OtherKind].Remove(Doc.TargetNamespace, Name);
    end;
    if Original = nil then
      Fail(Doc, Child, 'the redefined component ' + QualifiedText(Doc.TargetNamespace, Name) +
        ' does not exist');
    { the component is redefined already, other than by the redefined
      document itself (a chain of redefinitions): twice in this document
      or by another redefine of the same document.
      Xerces deviation: schU3, schU4, schU5 }
    if (Original.Original <> nil) and (Original.Doc <> Redefined) then
      FailCheck(Doc.FileName, Child, 'sch-props-correct.2', 'duplicate global declaration of ' +
        QualifiedText(Doc.TargetNamespace, Name));
    CheckRedefinition(Doc, Child, Kind, Name);
    P := TPending.Create;
    FPendings.Add(P);
    P.Kind := Kind;
    P.Node := Child;
    P.Doc := Doc;
    P.NamespaceUri := Doc.TargetNamespace;
    P.Name := Name;
    P.Original := Original;
    FMaps[Kind].Put(Doc.TargetNamespace, Name, P);
    Child := Child.NextSiblingElement;
  end;
end;

function InSet(const S: TLandrixXmlUtf8; const List: TLandrixXmlUtf8Array): Boolean;
var
  I: Integer;
begin
  for I := 0 to Integer(Length(List)) - 1 do
    if List[I] = S then
    begin
      Result := True;
      Exit;
    end;
  Result := False;
end;

function TLoader.ResolveQName(Doc: TSchemaDoc; Node: TLandrixXmlNode; const Value: TLandrixXmlUtf8;
  out NamespaceUri, LocalName: TLandrixXmlUtf8): Boolean;
var
  I: Integer;
  Prefix, S: TLandrixXmlUtf8;
begin
  S := Trimmed(Value);
  Prefix := '';
  LocalName := S;
  for I := 1 to Length(S) do
    if S[I] = ':' then
    begin
      Prefix := Copy(S, 1, I - 1);
      LocalName := Copy(S, I + 1, MaxInt);
      Break;
    end;
  if not Node.LookupNamespace(Prefix, NamespaceUri) then
  begin
    if Prefix <> '' then
      Fail(Doc, Node, 'the prefix "' + Esc(Prefix) + '" is not declared');
    NamespaceUri := '';
  end;
  { references inside a document without target namespace that was
    included into a namespace point into that namespace }
  if (NamespaceUri = '') and Doc.Chameleon then
    NamespaceUri := Doc.TargetNamespace;
  Result := LocalName <> '';
  if Result then
    CheckAllowedNamespace(Doc, Node, S, NamespaceUri, True);
end;

{ src-resolve.4: a document refers to its own target namespace, to the
  namespaces it imports itself and, if XsdAllowed, to the built-in types }
procedure TLoader.CheckAllowedNamespace(Doc: TSchemaDoc; Node: TLandrixXmlNode; const Value,
  NamespaceUri: TLandrixXmlUtf8; XsdAllowed: Boolean);
begin
  if (NamespaceUri <> Doc.TargetNamespace) and (not XsdAllowed or (NamespaceUri <> LandrixXmlXsdNamespace)) and
    not InSet(NamespaceUri, Doc.Imports) then
  begin
    if NamespaceUri = '' then
      FailCheck(Doc.FileName, Node, 'src-resolve.4.1', 'the reference ' + Esc(Value) + ' has no namespace, but ' +
        'the document has a target namespace and does not import the absent namespace')
    else
      FailCheck(Doc.FileName, Node, 'src-resolve.4.2', 'the reference ' + Esc(Value) + ' is in the namespace "' +
        Esc(NamespaceUri) + '", which the document does not import');
  end;
end;

function TLoader.QNameAttr(Doc: TSchemaDoc; Node: TLandrixXmlNode; const AttrName: TLandrixXmlUtf8;
  out NamespaceUri, LocalName: TLandrixXmlUtf8): Boolean;
var
  Value: TLandrixXmlUtf8;
begin
  NamespaceUri := '';
  LocalName := '';
  Result := Attr(Node, AttrName, Value);
  if Result and not ResolveQName(Doc, Node, Value, NamespaceUri, LocalName) then
    Fail(Doc, Node, 'empty name in "' + Esc(AttrName) + '"');
end;

{ Inside a redefinition its own name means the original component, as
  Xerces renames it, only where SelfOwner is the redefinition's node:
  the base of a redefined type, a group or attribute group reference
  anywhere in a redefined group. Everywhere else the name is the new
  component. }
function TLoader.FindPending(Kind: TPendingKind; const NamespaceUri,
  LocalName: TLandrixXmlUtf8; SelfOwner: TLandrixXmlNode): TPending;
var
  SameSpace: Boolean;
begin
  if (SelfOwner <> nil) and (FCurrent <> nil) and (FCurrent.Original <> nil) and (FCurrent.Node = SelfOwner) and
    (FCurrent.Name = LocalName) and (FCurrent.NamespaceUri = NamespaceUri) then
  begin
    SameSpace := (FCurrent.Kind = Kind) or
      ((FCurrent.Kind in [pkComplexType, pkSimpleType]) and (Kind in [pkComplexType, pkSimpleType]));
    if SameSpace then
    begin
      Result := FCurrent.Original;
      if Result.Kind <> Kind then
        Result := nil;
      Exit;
    end;
  end;
  Result := TPending(FMaps[Kind].Find(NamespaceUri, LocalName));
end;

function TLoader.MissingText(const What: string; const NamespaceUri, LocalName: TLandrixXmlUtf8): string;
var
  I: Integer;
begin
  Result := 'cannot find the ' + What + ' ' + QualifiedText(NamespaceUri, LocalName);
  for I := 0 to Integer(FSkipped.Count) - 1 do
    if Pos(Esc(NamespaceUri) + #9, FSkipped[I]) = 1 then
    begin
      Result := Result + ' (' + Copy(FSkipped[I], Length(Esc(NamespaceUri)) + 2, MaxInt) +
        ' could not be resolved; add it to the resolver)';
      Break;
    end;
end;

function TLoader.LocalKey(Doc: TSchemaDoc; Node: TLandrixXmlNode): TLandrixXmlUtf8;
begin
  Result := PointerKey(Doc) + PointerKey(Node);
end;

{ --- elements ------------------------------------------------------------ }

function TLoader.ResolveElement(P: TPending): TLandrixXmlXsdElementDecl;
var
  Saved: TPending;
begin
  if P.Component <> nil then
  begin
    Result := TLandrixXmlXsdElementDecl(P.Component);
    Exit;
  end;
  Saved := FCurrent;
  FCurrent := P;
  try
    Result := BuildElement(P.Doc, P.Node, True, P);
  finally
    FCurrent := Saved;
  end;
end;

function TLoader.LocalElement(Doc: TSchemaDoc; Node: TLandrixXmlNode): TLandrixXmlXsdElementDecl;
var
  Key: TLandrixXmlUtf8;
begin
  Key := LocalKey(Doc, Node);
  Result := TLandrixXmlXsdElementDecl(FLocalCache.Find('', Key));
  if Result = nil then
    Result := BuildElement(Doc, Node, False, nil);
end;

function TLoader.BuildElement(Doc: TSchemaDoc; Node: TLandrixXmlNode; Global: Boolean;
  P: TPending): TLandrixXmlXsdElementDecl;
var
  D: TLandrixXmlXsdElementDecl;
  Name, Value, Form: TLandrixXmlUtf8;
  Qualified: Boolean;
  HeadNs, HeadName: TLandrixXmlUtf8;
  HeadPending: TPending;
  Deferred: TDeferredElement;
begin
  if not AttrTrimmed(Node, 'name', Name) or (Name = '') then
    Fail(Doc, Node, 'an element declaration without a name');
  D := TLandrixXmlXsdElementDecl.Create;
  FSet.Own(D);
  D.Name := Name;
  D.Global := Global;
  D.Nillable := BoolAttr(Node, 'nillable');
  D.Abstract := BoolAttr(Node, 'abstract');
  if Attr(Node, 'final', Value) then
    D.Final := ParseDerivations(Value) * [xdExtension, xdRestriction]
  else
    D.Final := Doc.FinalDefault * [xdExtension, xdRestriction];
  if Attr(Node, 'block', Value) then
    D.Block := ParseBlock(Value)
  else
    D.Block := Doc.BlockDefault;
  D.SchemaFile := Doc.FileName;
  D.SchemaLine := Node.Line;
  if Global then
    D.NamespaceUri := Doc.TargetNamespace
  else
  begin
    if AttrTrimmed(Node, 'form', Form) then
      Qualified := Form = 'qualified'
    else
      Qualified := Doc.ElementQualified;
    if Qualified then
      D.NamespaceUri := Doc.TargetNamespace
    else
      D.NamespaceUri := '';
    FLocalCache.Add('', LocalKey(Doc, Node), D);
  end;
  if P <> nil then
  begin
    P.Component := D;
    P.State := psResolving;
    if FMaps[pkElement].Find(P.NamespaceUri, P.Name) = P then
    begin
      FSet.Elements.Put(D.NamespaceUri, D.Name, D);
      FGlobalElements.Add(D);
    end;
  end;
  { the head of the substitution group, before the type (Xerces); a head
    met again while the heads are being resolved is circular }
  if Global and (P <> nil) and QNameAttr(Doc, Node, 'substitutionGroup', HeadNs, HeadName) then
  begin
    HeadPending := FindPending(pkElement, HeadNs, HeadName);
    { Xerces deviation: missing002, missing003. A missing head is an error
      when the schema is loaded, also if nothing uses the element }
    if HeadPending = nil then
      FailCheck(Doc.FileName, Node, 'src-resolve', MissingText('element', HeadNs, HeadName));
    if (HeadPending = P) or (FHeadChain.IndexOf(HeadPending) >= 0) then
      FailCheck(Doc.FileName, Node, 'e-props-correct.6', 'the substitution group of element ' + Esc(Name) +
        ' is circular');
    FHeadChain.Add(P);
    try
      D.SubstitutionGroup := ResolveElement(HeadPending);
    finally
      { P is the last entry: the chain is a stack }
      FHeadChain.Delete(Integer(FHeadChain.Count) - 1);
    end;
  end;
  if Deferring then
  begin
    Deferred := TDeferredElement.Create;
    FDeferred.Add(Deferred);
    Deferred.Decl := D;
    Deferred.Doc := Doc;
    Deferred.Node := Node;
    Deferred.Current := FCurrent;
  end
  else
    FinishElement(D, Doc, Node);
  if P <> nil then
    P.State := psDone;
  Result := D;
end;

{ The type of an element declaration, its identity constraints and its
  value constraint }
procedure TLoader.FinishElement(D: TLandrixXmlXsdElementDecl; Doc: TSchemaDoc; Node: TLandrixXmlNode);
var
  Name, Value: TLandrixXmlUtf8;
  Child: TLandrixXmlNode;
  Simple: TLandrixXmlXsdSimpleType;
  Complex: TLandrixXmlXsdComplexType;
  TypePending: TPending;
  HasDefault, HasFixed: Boolean;
  DefaultValue, FixedValue: TLandrixXmlUtf8;
  Check: TElementValueCheck;
  SavedChain: TList;
begin
  Name := D.Name;
  { the type: a group referenced again inside it is not circular (the
    element ends the recursion, it is declared already); heads met in it
    start a chain of their own }
  Inc(FElementDepth);
  SavedChain := FHeadChain;
  FHeadChain := TList.Create;
  try
    if Attr(Node, 'type', Value) then
    begin
      ResolveTypeRef(Doc, Node, 'type', Simple, Complex, TypePending);
      D.SimpleType := Simple;
      D.ComplexType := Complex;
    end;
    Child := Node.FirstChildElement;
    while Child <> nil do
    begin
      if IsXs(Child, 'complexType') or IsXs(Child, 'simpleType') then
      begin
        if (D.SimpleType <> nil) or (D.ComplexType <> nil) then
          Fail(Doc, Child, 'element ' + Esc(Name) + ' has both a type attribute and a local type');
        if IsXs(Child, 'complexType') then
          D.ComplexType := BuildComplexType(Doc, Child)
        else
          D.SimpleType := BuildSimpleType(Doc, Child, '', nil);
      end
      else if IsXs(Child, 'unique') or IsXs(Child, 'key') or IsXs(Child, 'keyref') then
        D.AddConstraint(BuildIdentity(Doc, Child))
      else if not IsXs(Child, 'annotation') then
        Fail(Doc, Child, 'unexpected element "' + Esc(Child.NameUtf8) + '" in element ' + Esc(Name));
      Child := Child.NextSiblingElement;
    end;
  finally
    FHeadChain.Free;
    FHeadChain := SavedChain;
    Dec(FElementDepth);
  end;
  { without a type: that of the head (once the head has one), else
    anyType }
  if (D.SimpleType = nil) and (D.ComplexType = nil) then
  begin
    if D.SubstitutionGroup = nil then
      D.ComplexType := FSet.AnyType
    else if (D.SubstitutionGroup.SimpleType <> nil) or (D.SubstitutionGroup.ComplexType <> nil) then
    begin
      D.SimpleType := D.SubstitutionGroup.SimpleType;
      D.ComplexType := D.SubstitutionGroup.ComplexType;
    end
    else
      FHeadTyped.Add(D);
  end;
  HasDefault := Attr(Node, 'default', DefaultValue);
  HasFixed := Attr(Node, 'fixed', FixedValue);
  if HasDefault and HasFixed then
    Fail(Doc, Node, 'element ' + Esc(Name) + ' has both default and fixed');
  if HasDefault then
  begin
    D.ValueConstraint := xvcDefault;
    D.ConstraintValue := DefaultValue;
  end
  else if HasFixed then
  begin
    D.ValueConstraint := xvcFixed;
    D.ConstraintValue := FixedValue;
  end;
  if D.ComplexType = nil then
    CheckNotationType(Doc, Node, 'element', Name, D.SimpleType);
  if (D.ValueConstraint <> xvcNone) or (D.SubstitutionGroup <> nil) then
  begin
    Check := TElementValueCheck.Create;
    FValueChecks.Add(Check);
    Check.Decl := D;
    Check.Doc := Doc;
    Check.Node := Node;
  end;
end;

{ --- attributes ---------------------------------------------------------- }

function TLoader.ResolveAttribute(P: TPending): TLandrixXmlXsdAttributeDecl;
var
  Saved: TPending;
begin
  if P.Component <> nil then
  begin
    Result := TLandrixXmlXsdAttributeDecl(P.Component);
    Exit;
  end;
  Saved := FCurrent;
  FCurrent := P;
  try
    Result := BuildAttribute(P.Doc, P.Node, True, P);
  finally
    FCurrent := Saved;
  end;
end;

function TLoader.BuildAttribute(Doc: TSchemaDoc; Node: TLandrixXmlNode; Global: Boolean;
  P: TPending): TLandrixXmlXsdAttributeDecl;
var
  D: TLandrixXmlXsdAttributeDecl;
  Name, Value, Form: TLandrixXmlUtf8;
  Child: TLandrixXmlNode;
  Simple: TLandrixXmlXsdSimpleType;
  Complex: TLandrixXmlXsdComplexType;
  TypePending: TPending;
  Qualified: Boolean;
begin
  if not AttrTrimmed(Node, 'name', Name) or (Name = '') then
    Fail(Doc, Node, 'an attribute declaration without a name');
  D := TLandrixXmlXsdAttributeDecl.Create;
  FSet.Own(D);
  D.Name := Name;
  D.Global := Global;
  D.SchemaFile := Doc.FileName;
  D.SchemaLine := Node.Line;
  if Global then
    D.NamespaceUri := Doc.TargetNamespace
  else
  begin
    if AttrTrimmed(Node, 'form', Form) then
      Qualified := Form = 'qualified'
    else
      Qualified := Doc.AttributeQualified;
    if Qualified then
      D.NamespaceUri := Doc.TargetNamespace
    else
      D.NamespaceUri := '';
  end;
  if P <> nil then
  begin
    P.Component := D;
    P.State := psResolving;
    if FMaps[pkAttribute].Find(P.NamespaceUri, P.Name) = P then
      FSet.Attributes.Put(D.NamespaceUri, D.Name, D);
  end;
  if Attr(Node, 'type', Value) then
  begin
    ResolveTypeRef(Doc, Node, 'type', Simple, Complex, TypePending);
    { as Xerces: no simple type of that name }
    if Complex <> nil then
      FailCheck(Doc.FileName, Node, 'src-resolve', 'attribute ' + Esc(Name) + ' has a complex type');
    D.SimpleType := Simple;
  end;
  Child := Node.FirstChildElement;
  while Child <> nil do
  begin
    if IsXs(Child, 'simpleType') then
    begin
      if D.SimpleType <> nil then
        Fail(Doc, Child, 'attribute ' + Esc(Name) + ' has both a type attribute and a local type');
      D.SimpleType := BuildSimpleType(Doc, Child, '', nil);
    end
    else if not IsXs(Child, 'annotation') then
      Fail(Doc, Child, 'unexpected element "' + Esc(Child.NameUtf8) + '" in attribute ' + Esc(Name));
    Child := Child.NextSiblingElement;
  end;
  if D.SimpleType = nil then
    D.SimpleType := LandrixXmlXsdBuiltinType('anySimpleType');
  if Attr(Node, 'default', Value) and Attr(Node, 'fixed', Value) then
    FailCheck(Doc.FileName, Node, 'src-attribute.1', 'attribute ' + Esc(Name) + ' has both default and fixed');
  CheckNotationType(Doc, Node, 'attribute', Name, D.SimpleType);
  if Name = 'xmlns' then
    FailCheck(Doc.FileName, Node, 'no-xmlns', 'an attribute declaration cannot be named xmlns');
  if D.NamespaceUri = XsiNamespace then
    FailCheck(Doc.FileName, Node, 'no-xsi', 'an attribute declaration cannot be in the namespace ' +
      Esc(XsiNamespace));
  { the value constraint of a local declaration belongs to its use, as in
    Xerces (cvc-complex-type.3.1 rather than cvc-attribute.4) }
  if not Global then
  begin
    if P <> nil then
      P.State := psDone;
    Result := D;
    Exit;
  end;
  if Attr(Node, 'default', Value) then
  begin
    D.ValueConstraint := xvcDefault;
    D.ConstraintValue := Value;
  end;
  if Attr(Node, 'fixed', Value) then
  begin
    if D.ValueConstraint <> xvcNone then
      FailCheck(Doc.FileName, Node, 'src-attribute.1', 'attribute ' + Esc(Name) + ' has both default and fixed');
    D.ValueConstraint := xvcFixed;
    D.ConstraintValue := Value;
  end;
  if D.ValueConstraint <> xvcNone then
    D.ConstraintActual := CheckAttributeValue(Doc, Node, D, D.ConstraintValue);
  if P <> nil then
    P.State := psDone;
  Result := D;
end;

{ --- types --------------------------------------------------------------- }

{ The final of a type defined at Node: its final attribute or the
  finalDefault of the document (also for an anonymous type, as Xerces) }
procedure TLoader.SetFinal(Component: TObject; Doc: TSchemaDoc; Node: TLandrixXmlNode);
var
  Value: TLandrixXmlUtf8;
  Final: TLandrixXmlXsdDerivations;
begin
  if Attr(Node, 'final', Value) then
    Final := ParseDerivations(Value)
  else
    Final := Doc.FinalDefault;
  if Final = [] then
    Exit;
  if Component is TLandrixXmlXsdSimpleType then
    TLandrixXmlXsdSimpleType(Component).Final := Final
  else
    { as Xerces: list and union mean nothing for a complex type }
    TLandrixXmlXsdComplexType(Component).Final := Final * [xdExtension, xdRestriction];
end;



{ D is validly derived from a member of the union U; a member that is a
  union counts by its own members (Xerces expands them) }

{ Xerces' findDTValidator: the base of a restriction, the item type of a
  list or a member of a union, given by name, must allow the use; Name
  and TypeNode are those of the type being built }
procedure TLoader.CheckSimpleBase(Doc: TSchemaDoc; Node, TypeNode: TLandrixXmlNode; const Name: TLandrixXmlUtf8;
  Base: TLandrixXmlXsdSimpleType; Kind: TLandrixXmlXsdDerivation);
var
  TypeName: string;
begin
  if Name <> '' then
    TypeName := Esc(Name)
  else
    TypeName := Esc(AnonymousTypeName(TypeNode));
  if (Kind = xdRestriction) and (Base = LandrixXmlXsdBuiltinType('anySimpleType')) and
    ((Doc.TargetNamespace <> LandrixXmlXsdNamespace) or (LandrixXmlXsdBuiltinType(Name) = nil)) then
    FailCheck(Doc.FileName, Node, 'cos-st-restricts.1.1', 'the type ' + TypeName +
      ' is atomic, so its base cannot be xs:anySimpleType');
  if Kind in FinalOf(Base) then
    case Kind of
      xdRestriction:
        FailCheck(Doc.FileName, Node, 'st-props-correct.3', 'the final of ' + Base.DisplayName +
          ' forbids the restriction ' + TypeName);
      xdList:
        FailCheck(Doc.FileName, Node, 'cos-st-restricts.2.3.1.1', 'the final of ' + Base.DisplayName +
          ' forbids its use as the item type of the list ' + TypeName);
    else
      FailCheck(Doc.FileName, Node, 'cos-st-restricts.3.3.1.1', 'the final of ' + Base.DisplayName +
        ' forbids its use as a member type of the union ' + TypeName);
    end;
end;

function TLoader.SimpleTypeRef(Doc: TSchemaDoc; Node: TLandrixXmlNode; const NamespaceUri,
  LocalName: TLandrixXmlUtf8; SelfOwner: TLandrixXmlNode): TLandrixXmlXsdSimpleType;
var
  P: TPending;
begin
  if NamespaceUri = LandrixXmlXsdNamespace then
  begin
    Result := LandrixXmlXsdBuiltinType(LocalName);
    { a type of a schema whose target namespace is the XML Schema
      namespace (the built-in types come first, as in Xerces) }
    if Result = nil then
    begin
      { as Xerces for a restriction base or a list item type }
      if LocalName = 'anyType' then
        FailCheck(Doc.FileName, Node, 'cos-st-restricts.1.1', 'xs:anyType is not a simple type');
      { Xerces deviation: vc014. Only the built-in types are taken from the
        XML Schema namespace without an import (versioning attributes such
        as vc:typeAvailable are not read); a type of a loaded schema
        document of that namespace needs one, as any other namespace }
      CheckAllowedNamespace(Doc, Node, 'xs:' + LocalName, NamespaceUri, False);
      P := FindPending(pkSimpleType, NamespaceUri, LocalName, SelfOwner);
      if P <> nil then
      begin
        Result := ResolveSimpleType(P);
        Exit;
      end;
      if FindPending(pkComplexType, NamespaceUri, LocalName, SelfOwner) <> nil then
        FailCheck(Doc.FileName, Node, 'cos-st-restricts.1.1', QualifiedText(NamespaceUri, LocalName) +
          ' is not a simple type');
    end;
    if Result = nil then
      FailCheck(Doc.FileName, Node, 'src-resolve', MissingText('type', NamespaceUri, LocalName));
    Exit;
  end;
  P := FindPending(pkSimpleType, NamespaceUri, LocalName, SelfOwner);
  if P = nil then
  begin
    { as Xerces for a restriction base, a list item type or a union member }
    if FindPending(pkComplexType, NamespaceUri, LocalName, SelfOwner) <> nil then
      FailCheck(Doc.FileName, Node, 'cos-st-restricts.1.1', QualifiedText(NamespaceUri, LocalName) +
        ' is not a simple type');
    { Xerces deviation: missing001, missing006. A missing type is an error
      when the schema is loaded, also if nothing uses it }
    FailCheck(Doc.FileName, Node, 'src-resolve', MissingText('type', NamespaceUri, LocalName));
  end;
  Result := ResolveSimpleType(P);
end;

{ The complex type of that name, nil for a built-in type name of the XML
  Schema namespace (a built-in type comes first, as in Xerces, also when a
  loaded document of that namespace declares the name) }
function TLoader.ComplexPending(const NamespaceUri, LocalName: TLandrixXmlUtf8;
  SelfOwner: TLandrixXmlNode): TPending;
begin
  if (NamespaceUri = LandrixXmlXsdNamespace) and
    ((LocalName = 'anyType') or (LandrixXmlXsdBuiltinType(LocalName) <> nil)) then
    Result := nil
  else
    Result := FindPending(pkComplexType, NamespaceUri, LocalName, SelfOwner);
end;

procedure TLoader.ResolveTypeRef(Doc: TSchemaDoc; Node: TLandrixXmlNode; const AttrName: TLandrixXmlUtf8;
  out Simple: TLandrixXmlXsdSimpleType; out Complex: TLandrixXmlXsdComplexType; out Pending: TPending);
var
  Ns, LocalName: TLandrixXmlUtf8;
begin
  Simple := nil;
  Complex := nil;
  Pending := nil;
  QNameAttr(Doc, Node, AttrName, Ns, LocalName);
  if (Ns = LandrixXmlXsdNamespace) and (LocalName = 'anyType') then
  begin
    Complex := FSet.AnyType;
    Exit;
  end;
  if (Ns = LandrixXmlXsdNamespace) and (LandrixXmlXsdBuiltinType(LocalName) <> nil) then
  begin
    Simple := LandrixXmlXsdBuiltinType(LocalName);
    Exit;
  end;
  { another name of the XML Schema namespace needs an import }
  if Ns = LandrixXmlXsdNamespace then
    CheckAllowedNamespace(Doc, Node, 'xs:' + LocalName, Ns, False);
  Pending := FindPending(pkComplexType, Ns, LocalName);
  if Pending <> nil then
  begin
    Complex := ResolveComplexType(Pending, False);
    Exit;
  end;
  Simple := SimpleTypeRef(Doc, Node, Ns, LocalName);
end;

function TLoader.ResolveSimpleType(P: TPending): TLandrixXmlXsdSimpleType;
var
  Saved: TPending;
begin
  if P.State = psResolving then
    FailCheck(P.Doc.FileName, P.Node, 'st-props-correct.2', 'circular definition of the type ' +
      QualifiedText(P.NamespaceUri, P.Name));
  if P.Component <> nil then
  begin
    Result := TLandrixXmlXsdSimpleType(P.Component);
    Exit;
  end;
  Saved := FCurrent;
  FCurrent := P;
  try
    Result := BuildSimpleType(P.Doc, P.Node, P.Name, P);
  finally
    FCurrent := Saved;
  end;
end;

{ Appends a member type to a union; a union stands for its own member
  types, as in Xerces.
  Xerces deviation, not in the test suite: the facets of a restricted
  union used as a member are dropped with it }
procedure AddUnionMember(var Members: TLandrixXmlXsdSimpleTypeArray; Member: TLandrixXmlXsdSimpleType);
var
  I: Integer;
begin
  if Member.Variety = xsvUnion then
  begin
    for I := 0 to Member.MemberCount - 1 do
      AddUnionMember(Members, Member.Members[I]);
    Exit;
  end;
  SetLength(Members, Length(Members) + 1);
  Members[High(Members)] := Member;
end;

function TLoader.BuildSimpleType(Doc: TSchemaDoc; Node: TLandrixXmlNode; const Name: TLandrixXmlUtf8;
  P: TPending): TLandrixXmlXsdSimpleType;
var
  Child, Sub: TLandrixXmlNode;
  Base, ItemType, Member: TLandrixXmlXsdSimpleType;
  Members: TLandrixXmlXsdSimpleTypeArray;
  Ns, LocalName, Value, Item: TLandrixXmlUtf8;
  I, Start: Integer;
  Ns2: TLandrixXmlUtf8;
begin
  Result := nil;
  Members := nil;
  if P <> nil then
    P.State := psResolving;
  Child := Node.FirstChildElement;
  while IsXs(Child, 'annotation') do
    Child := Child.NextSiblingElement;
  if IsXs(Child, 'restriction') then
  begin
    Base := nil;
    if QNameAttr(Doc, Child, 'base', Ns, LocalName) then
    begin
      Base := SimpleTypeRef(Doc, Child, Ns, LocalName, Node);
      CheckSimpleBase(Doc, Child, Node, Name, Base, xdRestriction);
    end;
    Sub := Child.FirstChildElement;
    while IsXs(Sub, 'annotation') do
      Sub := Sub.NextSiblingElement;
    if IsXs(Sub, 'simpleType') then
    begin
      if Base <> nil then
        FailCheck(Doc.FileName, Sub, 'src-simple-type.2.a', 'a restriction with both a base attribute and a ' +
          'local simple type');
      Base := BuildSimpleType(Doc, Sub, '', nil);
    end;
    if Base = nil then
      FailCheck(Doc.FileName, Child, 'src-simple-type.2.b', 'a restriction without a base type');
    if Name <> '' then
      Ns2 := Doc.TargetNamespace
    else
      Ns2 := '';
    Result := TLandrixXmlXsdSimpleType.CreateRestriction(Base, Ns2, Name);
    FSet.Own(Result);
    if Name = '' then
      Result.AnonymousName := AnonymousTypeName(Node);
    AddFacets(Doc, Child, Result);
  end
  else if IsXs(Child, 'union') then
  begin
    if Attr(Child, 'memberTypes', Value) then
    begin
      I := 1;
      while I <= Length(Value) do
      begin
        while (I <= Length(Value)) and IsSpace(AnsiChar(Value[I])) do
          Inc(I);
        Start := I;
        while (I <= Length(Value)) and not IsSpace(AnsiChar(Value[I])) do
          Inc(I);
        if I > Start then
        begin
          Item := Copy(Value, Start, I - Start);
          ResolveQName(Doc, Child, Item, Ns, LocalName);
          Member := SimpleTypeRef(Doc, Child, Ns, LocalName);
          CheckSimpleBase(Doc, Child, Node, Name, Member, xdUnion);
          AddUnionMember(Members, Member);
        end;
      end;
    end;
    Sub := Child.FirstChildElement;
    while Sub <> nil do
    begin
      if IsXs(Sub, 'simpleType') then
      begin
        AddUnionMember(Members, BuildSimpleType(Doc, Sub, '', nil));
      end
      else if not IsXs(Sub, 'annotation') then
        FailCheck(Doc.FileName, Sub, 's4s-elt-must-match.1', 'unexpected element "' + Esc(Sub.NameUtf8) +
          '" in xs:union');
      Sub := Sub.NextSiblingElement;
    end;
    if Length(Members) = 0 then
      FailCheck(Doc.FileName, Child, 'src-union-memberTypes-or-simpleTypes', 'a union without member types');
    if Name <> '' then
      Ns2 := Doc.TargetNamespace
    else
      Ns2 := '';
    Result := TLandrixXmlXsdSimpleType.CreateUnion(Members, Ns2, Name);
    FSet.Own(Result);
    if Name = '' then
      Result.AnonymousName := AnonymousTypeName(Node);
  end
  else if IsXs(Child, 'list') then
  begin
    ItemType := nil;
    if QNameAttr(Doc, Child, 'itemType', Ns, LocalName) then
    begin
      ItemType := SimpleTypeRef(Doc, Child, Ns, LocalName);
      CheckSimpleBase(Doc, Child, Node, Name, ItemType, xdList);
    end;
    Sub := Child.FirstChildElement;
    while IsXs(Sub, 'annotation') do
      Sub := Sub.NextSiblingElement;
    if IsXs(Sub, 'simpleType') then
    begin
      if ItemType <> nil then
        FailCheck(Doc.FileName, Sub, 'src-simple-type.3.a', 'a list with both an itemType attribute and a ' +
          'local simple type');
      ItemType := BuildSimpleType(Doc, Sub, '', nil);
      Sub := Sub.NextSiblingElement;
    end;
    if Sub <> nil then
      FailCheck(Doc.FileName, Sub, 's4s-elt-must-match.1', 'unexpected element "' + Esc(Sub.NameUtf8) +
        '" in xs:list');
    if ItemType = nil then
      FailCheck(Doc.FileName, Child, 'src-simple-type.3.b', 'a list without an item type');
    if Name <> '' then
      Ns2 := Doc.TargetNamespace
    else
      Ns2 := '';
    try
      Result := TLandrixXmlXsdSimpleType.CreateList(Ns2, Name, ItemType);
    except
      on E: ELandrixXmlError do
        Fail(Doc, Child, E.Message);
    end;
    FSet.Own(Result);
    if Name = '' then
      Result.AnonymousName := AnonymousTypeName(Node);
  end
  else
    Fail(Doc, Node, 'a simple type needs a restriction or a union');
  SetFinal(Result, Doc, Node);
  if P <> nil then
  begin
    P.Component := Result;
    P.State := psDone;
    if FMaps[pkSimpleType].Find(P.NamespaceUri, P.Name) = P then
      FSet.SimpleTypes.Put(P.NamespaceUri, P.Name, Result);
  end;
end;

{ The Xerces code at the end of a message of the type unit ("... (code)"),
  '' if there is none. }
function ConstraintCodeOf(const Msg: string): string;
var
  I: Integer;
begin
  Result := '';
  I := Integer(Length(Msg));
  if (I = 0) or (Msg[I] <> ')') then
    Exit;
  Dec(I);
  while (I > 0) and (Msg[I] <> '(') and (Msg[I] <> ' ') do
    Dec(I);
  if (I > 0) and (Msg[I] = '(') then
    Result := Copy(Msg, I + 1, Integer(Length(Msg)) - I - 1);
end;

procedure TLoader.AddFacets(Doc: TSchemaDoc; Restriction: TLandrixXmlNode; T: TLandrixXmlXsdSimpleType);
var
  Child: TLandrixXmlNode;
  LocalName, Value: TLandrixXmlUtf8;
  Facet: TLandrixXmlXsdFacet;
  Context: TNodeContext;
  Seen: TStringList;
begin
  { the enumeration of a NOTATION type names notations; Xerces resolves
    them before it checks any facet, in document order with its check of
    facets given twice, and stops at the first element that is no facet
    (traverseFacets; the attributes of a simple content restriction) }
  if (T.Base <> nil) and (T.Base.Variety = xsvAtomic) and (T.Base.Primitive = xspNotation) then
  begin
    Seen := TStringList.Create;
    Seen.CaseSensitive := True;
    try
      Child := Restriction.FirstChildElement;
      while Child <> nil do
      begin
        LocalName := Child.LocalNameUtf8;
        if IsXs(Child, 'enumeration') then
        begin
          if Attr(Child, 'value', Value) then
          begin
            Context := TNodeContext.Create(Child);
            try
              CheckNotationEnumeration(Doc, Child, Value, Context);
            finally
              Context.Free;
            end;
          end;
        end
        else if IsXs(Child, 'length') or IsXs(Child, 'minLength') or IsXs(Child, 'maxLength') or
          IsXs(Child, 'whiteSpace') or IsXs(Child, 'maxInclusive') or IsXs(Child, 'maxExclusive') or
          IsXs(Child, 'minInclusive') or IsXs(Child, 'minExclusive') or IsXs(Child, 'totalDigits') or
          IsXs(Child, 'fractionDigits') then
        begin
          if Seen.IndexOf(LandrixXmlUtf8ToString(LocalName)) >= 0 then
            FailCheck(Doc.FileName, Child, 'src-single-facet-value', 'the facet ' + Esc(LocalName) +
              ' is given twice');
          Seen.Add(LandrixXmlUtf8ToString(LocalName));
        end
        else if not IsXs(Child, 'pattern') and not IsXs(Child, 'annotation') and
          not IsXs(Child, 'simpleType') then
          Break;
        Child := Child.NextSiblingElement;
      end;
    finally
      Seen.Free;
    end;
  end;
  Child := Restriction.FirstChildElement;
  while Child <> nil do
  begin
    if IsXs(Child, 'annotation') or IsXs(Child, 'simpleType') then
    begin
      Child := Child.NextSiblingElement;
      Continue;
    end;
    if Child.NamespaceUriUtf8 <> LandrixXmlXsdNamespace then
      Fail(Doc, Child, 'unexpected element "' + Esc(Child.NameUtf8) + '" in a restriction');
    LocalName := Child.LocalNameUtf8;
    Facet := xsfLength;
    if LocalName = 'length' then Facet := xsfLength
    else if LocalName = 'minLength' then Facet := xsfMinLength
    else if LocalName = 'maxLength' then Facet := xsfMaxLength
    else if LocalName = 'pattern' then Facet := xsfPattern
    else if LocalName = 'enumeration' then Facet := xsfEnumeration
    else if LocalName = 'whiteSpace' then Facet := xsfWhiteSpace
    else if LocalName = 'maxInclusive' then Facet := xsfMaxInclusive
    else if LocalName = 'maxExclusive' then Facet := xsfMaxExclusive
    else if LocalName = 'minInclusive' then Facet := xsfMinInclusive
    else if LocalName = 'minExclusive' then Facet := xsfMinExclusive
    else if LocalName = 'totalDigits' then Facet := xsfTotalDigits
    else if LocalName = 'fractionDigits' then Facet := xsfFractionDigits
    else if (LocalName = 'attribute') or (LocalName = 'attributeGroup') or (LocalName = 'anyAttribute') then
    begin
      { attributes of a simple content restriction, handled by the caller }
      Child := Child.NextSiblingElement;
      Continue;
    end
    else
    begin
      Fail(Doc, Child, 'unexpected element "' + Esc(Child.NameUtf8) + '" in a restriction');
    end;
    if not Attr(Child, 'value', Value) then
      Fail(Doc, Child, 'facet ' + Esc(LocalName) + ' without a value');
    try
      Context := TNodeContext.Create(Child);
      try
        T.AddFacet(Facet, Value, Context, BoolAttr(Child, 'fixed'));
      finally
        Context.Free;
      end;
      if (Facet = xsfEnumeration) and ((FEnumerated.Count = 0) or
        (FEnumerated[Integer(FEnumerated.Count) - 1] <> Pointer(T))) then
        FEnumerated.Add(T);
    except
      on E: ELandrixXmlError do
      begin
        if E.Code = xecUnsupported then
          Unsupported(Doc, Child, E.Message)
        else if E.Code = xecInvalidArgument then
          FailCheck(Doc.FileName, Child, ConstraintCodeOf(E.Message), E.Message)
        else
          FailCheck(Doc.FileName, Child, '', E.Message);
      end;
    end;
    Child := Child.NextSiblingElement;
  end;
end;

{ A notation declaration, checked once (Xerces' XSDNotationTraverser) }
procedure TLoader.ResolveNotation(P: TPending);
var
  Value: TLandrixXmlUtf8;
begin
  if P.State = psDone then
    Exit;
  P.State := psDone;
  if not Attr(P.Node, 'public', Value) and not Attr(P.Node, 'system', Value) then
    FailCheck(P.Doc.FileName, P.Node, 'PublicSystemOnNotation', 'the notation ' +
      QualifiedText(P.NamespaceUri, P.Name) + ' needs a public or a system attribute');
end;

{ An enumeration value of a type derived from xs:NOTATION names a notation
  declaration (Xerces' traverseFacets): the QName is resolved in the
  facet's namespace context, an invalid one reported as QName errors }
procedure TLoader.CheckNotationEnumeration(Doc: TSchemaDoc; Node: TLandrixXmlNode; const Value: TLandrixXmlUtf8;
  Context: TLandrixXmlXsdNamespaceContext);
var
  Name: TLandrixXmlXsdValue;
  Error: TLandrixXmlXsdError;
  P: TPending;
begin
  if not LandrixXmlXsdBuiltinType('QName').Validate(Value, Context, Name, Error) then
    FailCheck(Doc.FileName, Node, Error.Code, Error.Message);
  CheckAllowedNamespace(Doc, Node, Name.Text, Name.NamespaceUri, False);
  P := FindPending(pkNotation, Name.NamespaceUri, Name.LocalName);
  if P = nil then
    FailCheck(Doc.FileName, Node, 'src-resolve', MissingText('notation', Name.NamespaceUri, Name.LocalName));
  ResolveNotation(P);
end;

{ Xerces' checkNotationType: a declaration whose type is atomic and
  derived from xs:NOTATION needs an enumeration on the type or a base }
procedure TLoader.CheckNotationType(Doc: TSchemaDoc; Node: TLandrixXmlNode; const What, Name: TLandrixXmlUtf8;
  T: TLandrixXmlXsdSimpleType);
var
  B: TLandrixXmlXsdSimpleType;
begin
  if (T = nil) or (T.Variety <> xsvAtomic) or (T.Primitive <> xspNotation) then
    Exit;
  B := T;
  while B <> nil do
  begin
    if FEnumerated.IndexOf(B) >= 0 then
      Exit;
    B := B.Base;
  end;
  FailCheck(Doc.FileName, Node, 'enumeration-required-notation', 'the type ' + T.DisplayName + ' of ' +
    Esc(What) + ' ' + Esc(Name) + ' is derived from NOTATION and needs an enumeration');
end;

{ A named complex type. A reference (an element's type) only needs the
  object, which is filled later; a derivation needs the base complete. }
function TLoader.ResolveComplexType(P: TPending; NeedComplete: Boolean): TLandrixXmlXsdComplexType;
var
  Saved: TPending;
begin
  if P.Component = nil then
    CreateComplexType(P.Doc, P.Node, P.Name, P);
  Result := TLandrixXmlXsdComplexType(P.Component);
  if not NeedComplete or (P.State = psDone) then
    Exit;
  if P.State = psResolving then
    FailCheck(P.Doc.FileName, P.Node, 'ct-props-correct.3', 'circular derivation of the type ' +
      QualifiedText(P.NamespaceUri, P.Name));
  Saved := FCurrent;
  FCurrent := P;
  try
    FillTypeDeferring(Result, P.Doc, P.Node, P);
  finally
    FCurrent := Saved;
  end;
end;

{ An anonymous complex type, complete. }
function TLoader.BuildComplexType(Doc: TSchemaDoc; Node: TLandrixXmlNode): TLandrixXmlXsdComplexType;
begin
  Result := CreateComplexType(Doc, Node, '', nil);
  FillTypeDeferring(Result, Doc, Node, nil);
end;

{ Fills a complex type; the element declarations met meanwhile get their
  types when the outermost complex type is complete, so that a type
  derived from one being filled (through an element of its content) is
  not circular, as in Xerces }
procedure TLoader.FillTypeDeferring(T: TLandrixXmlXsdComplexType; Doc: TSchemaDoc; Node: TLandrixXmlNode;
  P: TPending);
var
  Saved: TPending;
begin
  Inc(FTypeDepth);
  if FDraining and (P <> nil) then
    Inc(FDrainNamed);
  try
    FillComplexType(T, Doc, Node, P);
  finally
    if FDraining and (P <> nil) then
      Dec(FDrainNamed);
    Dec(FTypeDepth);
  end;
  if (FTypeDepth > 0) or FDraining then
    Exit;
  FDraining := True;
  Saved := FCurrent;
  try
    FinishDeferred(0);
    FDeferred.Clear;
  finally
    FCurrent := Saved;
    FDraining := False;
  end;
end;

{ Whether the types of the element declarations met now are built later }
function TLoader.Deferring: Boolean;
begin
  Result := (FTypeDepth > 0) and (not FDraining or (FDrainNamed > 0));
end;

{ Builds the types of the deferred elements from First on. The elements
  that the type of one defers come right after it, before the bounds of
  that element and the elements after it, as Xerces stops deferring while
  it traverses the local elements. }
procedure TLoader.FinishDeferred(First: Integer);
var
  I, Last: Integer;
  Deferred: TDeferredElement;
begin
  Last := Integer(FDeferred.Count);
  for I := First to Last - 1 do
  begin
    Deferred := TDeferredElement(FDeferred[I]);
    FCurrent := Deferred.Current;
    { an entry without a declaration only holds the bounds of a later
      reference to a deferred element }
    if Deferred.Decl <> nil then
      FinishElement(Deferred.Decl, Deferred.Doc, Deferred.Node);
    Deferred.Done := True;
    if Integer(FDeferred.Count) > Last then
    begin
      FinishDeferred(Last);
      while Integer(FDeferred.Count) > Last do
        FDeferred.Delete(Integer(FDeferred.Count) - 1);
    end;
    if Deferred.BoundsNode <> nil then
      FailCheck(Deferred.BoundsFile, Deferred.BoundsNode, 'cos-all-limited.2', 'an element of an all group ' +
        'has maxOccurs other than 0 or 1');
  end;
end;

function TLoader.WildcardFor(Doc: TSchemaDoc; Node: TLandrixXmlNode): TLandrixXmlXsdWildcard;
var
  Key, Value, Item: TLandrixXmlUtf8;
  Namespaces: TLandrixXmlUtf8Array;
  Constraint: TLandrixXmlXsdNamespaceConstraint;
  I, Start: Integer;
begin
  Key := LocalKey(Doc, Node);
  Result := TLandrixXmlXsdWildcard(FLocalCache.Find('', Key));
  if Result <> nil then
    Exit;
  Namespaces := nil;
  Constraint := xncAny;
  if AttrTrimmed(Node, 'namespace', Value) and (Value <> '##any') then
  begin
    if Value = '##other' then
    begin
      Constraint := xncNot;
      SetLength(Namespaces, 1);
      Namespaces[0] := Doc.TargetNamespace;
    end
    else
    begin
      Constraint := xncList;
      I := 1;
      while I <= Length(Value) do
      begin
        while (I <= Length(Value)) and IsSpace(AnsiChar(Value[I])) do
          Inc(I);
        Start := I;
        while (I <= Length(Value)) and not IsSpace(AnsiChar(Value[I])) do
          Inc(I);
        if I > Start then
        begin
          Item := Copy(Value, Start, I - Start);
          if Item = '##targetNamespace' then
            Item := Doc.TargetNamespace
          else if Item = '##local' then
            Item := '';
          { a set: a repeated namespace is kept once }
          if not InSet(Item, Namespaces) then
          begin
            SetLength(Namespaces, Length(Namespaces) + 1);
            Namespaces[High(Namespaces)] := Item;
          end;
        end;
      end;
    end;
  end;
  Result := TLandrixXmlXsdWildcard.Create;
  FSet.Own(Result);
  Result.SetNamespaces(Constraint, Namespaces);
  Result.SchemaFile := Doc.FileName;
  Result.SchemaLine := Node.Line;
  Result.ProcessContents := xpcStrict;
  if AttrTrimmed(Node, 'processContents', Value) then
  begin
    if Value = 'lax' then
      Result.ProcessContents := xpcLax
    else if Value = 'skip' then
      Result.ProcessContents := xpcSkip
    else if Value <> 'strict' then
      Fail(Doc, Node, 'invalid processContents "' + Esc(Value) + '"');
  end;
  FLocalCache.Add('', Key, Result);
end;

{ Xerces' isSubsetOf of the namespace constraints }
function WildcardSubset(Sub, Super: TLandrixXmlXsdWildcard): Boolean;
var
  I: Integer;
begin
  Result := True;
  if Super.Constraint = xncAny then
    Exit;
  Result := False;
  case Sub.Constraint of
    xncNot:
      Result := (Super.Constraint = xncNot) and (Sub.Namespaces[0] = Super.Namespaces[0]);
    xncList:
      if Super.Constraint = xncList then
      begin
        for I := 0 to Integer(Length(Sub.Namespaces)) - 1 do
          if not InSet(Sub.Namespaces[I], Super.Namespaces) then
            Exit;
        Result := True;
      end
      else
        Result := not InSet(Super.Namespaces[0], Sub.Namespaces) and not InSet('', Sub.Namespaces);
  else
    { xncAny: only a subset of another any, handled above }
  end;
end;

{ Xerces' weakerProcessContents }
function WeakerProcessContents(Sub, Super: TLandrixXmlXsdWildcard): Boolean;
begin
  Result := ((Sub.ProcessContents = xpcLax) and (Super.ProcessContents = xpcStrict)) or
    ((Sub.ProcessContents = xpcSkip) and (Super.ProcessContents <> xpcSkip));
end;

function SameWildcard(A, B: TLandrixXmlXsdWildcard): Boolean;
var
  I: Integer;
begin
  Result := A.Constraint = B.Constraint;
  if not Result then
    Exit;
  case A.Constraint of
    xncNot:
      Result := A.Namespaces[0] = B.Namespaces[0];
    xncList:
      begin
        Result := Length(A.Namespaces) = Length(B.Namespaces);
        if Result then
          for I := 0 to Integer(Length(A.Namespaces)) - 1 do
            if not InSet(A.Namespaces[I], B.Namespaces) then
              Result := False;
      end;
  else
    { any }
  end;
end;

{ The union (for an extension) or intersection (for attribute groups and
  the own wildcard) of two attribute wildcards, as Xerces forms them; the
  result has the process contents of A. A missing namespace is '' (a
  "not" wildcard excludes it as well). }
function TLoader.CombineWildcards(A, B: TLandrixXmlXsdWildcard; Union: Boolean; Doc: TSchemaDoc;
  Node: TLandrixXmlNode): TLandrixXmlXsdWildcard;
var
  C: TLandrixXmlXsdNamespaceConstraint;
  L, List: TLandrixXmlUtf8Array;
  Other: TLandrixXmlUtf8;
  I: Integer;
  FoundNs, FoundAbsent, Expressible: Boolean;
begin
  L := nil;
  List := nil;
  Expressible := True;
  C := xncAny;
  if SameWildcard(A, B) then
  begin
    C := A.Constraint;
    L := A.Namespaces;
  end
  else if Union then
  begin
    if (A.Constraint = xncAny) or (B.Constraint = xncAny) then
      C := xncAny
    else if (A.Constraint = xncList) and (B.Constraint = xncList) then
    begin
      C := xncList;
      L := Copy(A.Namespaces, 0, Length(A.Namespaces));
      for I := 0 to Integer(Length(B.Namespaces)) - 1 do
        if not InSet(B.Namespaces[I], L) then
        begin
          SetLength(L, Length(L) + 1);
          L[High(L)] := B.Namespaces[I];
        end;
    end
    else if (A.Constraint = xncNot) and (B.Constraint = xncNot) then
    begin
      C := xncNot;
      SetLength(L, 1);
      L[0] := '';
    end
    else
    begin
      if A.Constraint = xncNot then
      begin
        Other := A.Namespaces[0];
        List := B.Namespaces;
      end
      else
      begin
        Other := B.Namespaces[0];
        List := A.Namespaces;
      end;
      FoundAbsent := InSet('', List);
      FoundNs := (Other <> '') and InSet(Other, List);
      C := xncNot;
      SetLength(L, 1);
      L[0] := Other;
      if Other = '' then
      begin
        if FoundAbsent then
          C := xncAny;
      end
      else if FoundNs and FoundAbsent then
        C := xncAny
      else if FoundNs then
        L[0] := ''
      else if FoundAbsent then
        Expressible := False;
    end;
  end
  else
  begin
    if A.Constraint = xncAny then
    begin
      C := B.Constraint;
      L := B.Namespaces;
    end
    else if B.Constraint = xncAny then
    begin
      C := A.Constraint;
      L := A.Namespaces;
    end
    else if (A.Constraint = xncNot) and (B.Constraint = xncNot) then
    begin
      if (A.Namespaces[0] <> '') and (B.Namespaces[0] <> '') then
        Expressible := False
      else if A.Namespaces[0] = '' then
      begin
        C := B.Constraint;
        L := B.Namespaces;
      end
      else
      begin
        C := A.Constraint;
        L := A.Namespaces;
      end;
    end
    else
    begin
      C := xncList;
      if A.Constraint = xncList then
        List := A.Namespaces
      else
        List := B.Namespaces;
      for I := 0 to Integer(Length(List)) - 1 do
        if ((A.Constraint = xncList) and (B.Constraint = xncList) and InSet(List[I], B.Namespaces)) or
          ((A.Constraint = xncNot) and (List[I] <> A.Namespaces[0]) and (List[I] <> '')) or
          ((B.Constraint = xncNot) and (List[I] <> B.Namespaces[0]) and (List[I] <> '')) then
        begin
          SetLength(L, Length(L) + 1);
          L[High(L)] := List[I];
        end;
    end;
  end;
  if not Expressible then
    Fail(Doc, Node, 'the attribute wildcards cannot be combined');
  if C = xncAny then
    L := nil;
  Result := TLandrixXmlXsdWildcard.Create;
  FSet.Own(Result);
  Result.SetNamespaces(C, L);
  Result.SchemaFile := A.SchemaFile;
  Result.SchemaLine := A.SchemaLine;
  Result.ProcessContents := A.ProcessContents;
end;

{ An xs:nonNegativeInteger of any size (an optional sign, digits; "-0" is
  0): Digits are its digits without leading zeros ('' for 0). False if
  the text is no such number. }
function ParseNonNegative(const Value: TLandrixXmlUtf8; out Digits: TLandrixXmlUtf8): Boolean;
var
  I, First: Integer;
  Negative: Boolean;
begin
  Digits := '';
  Result := False;
  First := 1;
  Negative := False;
  if (Value <> '') and ((Value[1] = '+') or (Value[1] = '-')) then
  begin
    Negative := Value[1] = '-';
    First := 2;
  end;
  if First > Length(Value) then
    Exit;
  for I := First to Length(Value) do
    if (Value[I] < '0') or (Value[I] > '9') then
      Exit;
  while (First <= Length(Value)) and (Value[First] = '0') do
    Inc(First);
  Digits := Copy(Value, First, Length(Value) - First + 1);
  Result := not Negative or (Digits = '');
end;

{ -1, 0 or 1 as the number with the digits A is below, equal to or above B
  (both without leading zeros) }
function CompareDigits(const A, B: TLandrixXmlUtf8): Integer;
begin
  if Length(A) <> Length(B) then
  begin
    if Length(A) < Length(B) then
      Result := -1
    else
      Result := 1;
  end
  else if A < B then
    Result := -1
  else if A > B then
    Result := 1
  else
    Result := 0;
end;

{ the number with these digits; beyond High(Integer) High(Integer), as
  more occurrences cannot be met in a document and such a bound stays out
  of reach }
function DigitsToOccurs(const Digits: TLandrixXmlUtf8): Integer;
var
  I: Integer;
  N: Int64;
begin
  N := 0;
  if Length(Digits) > 10 then
    N := High(Integer)
  else
    for I := 1 to Length(Digits) do
      N := N * 10 + Ord(Digits[I]) - Ord('0');
  if N > High(Integer) then
    N := High(Integer);
  Result := Integer(N);
end;

procedure ParseOccurs(Loader: TLoader; Doc: TSchemaDoc; Node: TLandrixXmlNode;
  out MinOccurs, MaxOccurs: Integer);
var
  Value, MinDigits, MaxDigits: TLandrixXmlUtf8;
  Valid, Unbounded: Boolean;
begin
  MinDigits := '1';
  MaxDigits := '1';
  Unbounded := False;
  Valid := True;
  if AttrTrimmed(Node, 'minOccurs', Value) then
    Valid := ParseNonNegative(Value, MinDigits);
  if AttrTrimmed(Node, 'maxOccurs', Value) then
  begin
    if Value = 'unbounded' then
      Unbounded := True
    else
      Valid := ParseNonNegative(Value, MaxDigits) and Valid;
  end;
  if not Valid or (not Unbounded and (CompareDigits(MaxDigits, MinDigits) < 0)) then
    Loader.Fail(Doc, Node, 'invalid minOccurs or maxOccurs');
  MinOccurs := DigitsToOccurs(MinDigits);
  if Unbounded then
    MaxOccurs := LandrixXmlXsdUnbounded
  else
    MaxOccurs := DigitsToOccurs(MaxDigits);
end;

function TLoader.BuildCompositor(Doc: TSchemaDoc; Node: TLandrixXmlNode; MinOccurs,
  MaxOccurs: Integer): TLandrixXmlXsdParticle;
var
  Child: TLandrixXmlNode;
  Sub: TLandrixXmlXsdParticle;
  SubMin, SubMax, I, Found, Before: Integer;
  Entry: TDeferredElement;
begin
  if IsXs(Node, 'all') then
    Result := TLandrixXmlXsdParticle.CreateGroup(xpkAll, MinOccurs, MaxOccurs)
  else if IsXs(Node, 'sequence') then
    Result := TLandrixXmlXsdParticle.CreateGroup(xpkSequence, MinOccurs, MaxOccurs)
  else if IsXs(Node, 'choice') then
    Result := TLandrixXmlXsdParticle.CreateGroup(xpkChoice, MinOccurs, MaxOccurs)
  else
  begin
    Fail(Doc, Node, 'a sequence or choice was expected');
    Result := nil;
  end;
  try
    Child := Node.FirstChildElement;
    while Child <> nil do
    begin
      if not IsXs(Child, 'annotation') then
      begin
        Before := Integer(FDeferred.Count);
        Sub := BuildParticle(Doc, Child);
        { cos-all-limited.2, after the element (Xerces checks the bounds
          once it is traversed, so after a type built later): an element
          of an all group occurs at most once (maxOccurs 0 drops it) }
        if Result.Kind = xpkAll then
        begin
          ParseOccurs(Self, Doc, Child, SubMin, SubMax);
          if (SubMax <> 1) and (SubMax <> 0) then
          begin
            { while elements are deferred, the bounds are reported at the
              place of this particle in the queue: after the type of an
              element it deferred itself, else in an entry of their own }
            Found := -1;
            for I := Before to Integer(FDeferred.Count) - 1 do
              if (Sub.Decl <> nil) and (TDeferredElement(FDeferred[I]).Decl = Sub.Decl) then
                Found := I;
            Sub.Free;
            Sub := nil;
            if not Deferring then
              FailCheck(Doc.FileName, Child, 'cos-all-limited.2', 'an element of an all group has maxOccurs ' +
                'other than 0 or 1');
            if Found >= 0 then
              Entry := TDeferredElement(FDeferred[Found])
            else
            begin
              Entry := TDeferredElement.Create;
              FDeferred.Add(Entry);
              Entry.Current := FCurrent;
            end;
            Entry.BoundsFile := Doc.FileName;
            Entry.BoundsNode := Child;
          end;
        end;
        { cos-all-limited.1.2: a reference to an all group inside a
          sequence or choice }
        if (Sub <> nil) and (Sub.Kind = xpkAll) then
        begin
          Sub.Free;
          FailCheck(Doc.FileName, Child, 'cos-all-limited.1.2', 'an all group must be the whole content ' +
            'model of a type');
        end;
        if Sub <> nil then
          Result.Add(Sub);
      end;
      Child := Child.NextSiblingElement;
    end;
  except
    Result.Free;
    raise;
  end;
end;

{ A particle as written: nil for maxOccurs="0" (Xerces drops it). }
function TLoader.BuildParticle(Doc: TSchemaDoc; Node: TLandrixXmlNode): TLandrixXmlXsdParticle;
var
  MinOccurs, MaxOccurs: Integer;
  Ns, LocalName: TLandrixXmlUtf8;
  P, Saved: TPending;
  D: TLandrixXmlXsdElementDecl;
  W: TLandrixXmlXsdWildcard;
  Inner: TLandrixXmlNode;
  OldState: TPendingState;
  OldDepth: Integer;
begin
  Result := nil;
  ParseOccurs(Self, Doc, Node, MinOccurs, MaxOccurs);
  if IsXs(Node, 'element') then
  begin
    if QNameAttr(Doc, Node, 'ref', Ns, LocalName) then
    begin
      P := FindPending(pkElement, Ns, LocalName);
      if P = nil then
        FailCheck(Doc.FileName, Node, 'src-resolve', MissingText('element', Ns, LocalName));
      D := ResolveElement(P);
    end
    else
      D := LocalElement(Doc, Node);
    if MaxOccurs = 0 then
      Exit;
    Result := TLandrixXmlXsdParticle.CreateElement(D.NamespaceUri, D.Name, D, MinOccurs, MaxOccurs);
  end
  else if IsXs(Node, 'any') then
  begin
    W := WildcardFor(Doc, Node);
    if MaxOccurs = 0 then
      Exit;
    Result := TLandrixXmlXsdParticle.CreateWildcard(W.Constraint, W.Namespaces, W, MinOccurs, MaxOccurs);
  end
  else if IsXs(Node, 'group') then
  begin
    if not QNameAttr(Doc, Node, 'ref', Ns, LocalName) then
      Fail(Doc, Node, 'a group reference without ref');
    if FCurrent <> nil then
      P := FindPending(pkGroup, Ns, LocalName, FCurrent.Node)
    else
      P := FindPending(pkGroup, Ns, LocalName);
    if P = nil then
      FailCheck(Doc.FileName, Node, 'src-resolve', MissingText('group', Ns, LocalName));
    if (P.State = psResolving) and (P.ResolveDepth = FElementDepth) then
      Fail(Doc, Node, 'circular group reference ' + QualifiedText(Ns, LocalName));
    Inner := P.Node.FirstChildElement;
    while IsXs(Inner, 'annotation') do
      Inner := Inner.NextSiblingElement;
    if Inner = nil then
      Fail(P.Doc, P.Node, 'an empty group definition');
    Saved := FCurrent;
    FCurrent := P;
    OldState := P.State;
    OldDepth := P.ResolveDepth;
    P.State := psResolving;
    P.ResolveDepth := FElementDepth;
    try
      Result := BuildCompositor(P.Doc, Inner, MinOccurs, MaxOccurs);
      { cos-all-limited.1.2: a reference to an all group occurs at most
        once }
      if (Result.Kind = xpkAll) and (MaxOccurs <> 1) and (MaxOccurs <> 0) then
      begin
        Result.Free;
        Result := nil;
        FailCheck(Doc.FileName, Node, 'cos-all-limited.1.2', 'a reference to an all group has maxOccurs ' +
          'other than 0 or 1');
      end;
    finally
      { a reference inside an element of the group: the outer one goes on }
      if OldState = psResolving then
        P.State := psResolving
      else
        P.State := psDone;
      P.ResolveDepth := OldDepth;
      FCurrent := Saved;
    end;
    if MaxOccurs = 0 then
    begin
      Result.Free;
      Result := nil;
    end;
  end
  else if IsXs(Node, 'sequence') or IsXs(Node, 'choice') or IsXs(Node, 'all') then
  begin
    Result := BuildCompositor(Doc, Node, MinOccurs, MaxOccurs);
    if MaxOccurs = 0 then
    begin
      Result.Free;
      Result := nil;
    end;
  end
  else
    Fail(Doc, Node, 'unexpected element "' + Esc(Node.NameUtf8) + '" in a model group');
end;

{ The particle of a type definition's model group child, nil if none. }
function TLoader.ParticleOfChildren(Doc: TSchemaDoc; Parent: TLandrixXmlNode): TLandrixXmlXsdParticle;
var
  Child: TLandrixXmlNode;
begin
  Result := nil;
  Child := Parent.FirstChildElement;
  while Child <> nil do
  begin
    if IsXs(Child, 'group') or IsXs(Child, 'sequence') or IsXs(Child, 'choice') or IsXs(Child, 'all') then
    begin
      Result := BuildParticle(Doc, Child);
      Exit;
    end;
    Child := Child.NextSiblingElement;
  end;
end;

{ Xerces makes the content empty only for a sequence or all (or a choice
  with minOccurs 0) directly below Parent that has no children except
  annotations; other particles that admit nothing give element-only
  content with a model that rejects every child. }
function IsEmptyCompositor(Parent: TLandrixXmlNode): Boolean;
var
  Child, Sub: TLandrixXmlNode;
  Value, Digits: TLandrixXmlUtf8;
begin
  Result := False;
  Child := Parent.FirstChildElement;
  while IsXs(Child, 'annotation') do
    Child := Child.NextSiblingElement;
  { a choice counts with minOccurs 0 (also written "00" or "+0") }
  if (Child = nil) or not (IsXs(Child, 'sequence') or IsXs(Child, 'all') or
    (IsXs(Child, 'choice') and AttrTrimmed(Child, 'minOccurs', Value) and ParseNonNegative(Value, Digits) and
    (Digits = ''))) then
    Exit;
  Sub := Child.FirstChildElement;
  while IsXs(Sub, 'annotation') do
    Sub := Sub.NextSiblingElement;
  Result := Sub = nil;
end;

{ True if Parent (a complexType or a derivation) has a particle of its
  own as it is built; an empty compositor and one with maxOccurs="0" do
  not count (Xerces) }
function TLoader.HasOwnParticle(Doc: TSchemaDoc; Parent: TLandrixXmlNode): Boolean;
var
  Own: TLandrixXmlXsdParticle;
begin
  Own := ParticleOfChildren(Doc, Parent);
  Result := (Own <> nil) and not IsEmptyCompositor(Parent);
  Own.Free;
end;

{ The particle of xs:anyType, built afresh: a sequence of any element,
  laxly assessed }
function AnyTypeParticle(AnyType: TLandrixXmlXsdComplexType): TLandrixXmlXsdParticle;
begin
  Result := TLandrixXmlXsdParticle.CreateGroup(xpkSequence, 1, 1);
  Result.Add(TLandrixXmlXsdParticle.CreateWildcard(xncAny, nil, AnyType.AttributeWildcard, 0,
    LandrixXmlXsdUnbounded));
end;

{ The content particle of a complex type, built afresh (also the base
  type's for an extension), nil for empty content. }
function TLoader.EffectiveParticle(Doc: TSchemaDoc; TypeNode: TLandrixXmlNode): TLandrixXmlXsdParticle;
var
  Child, Derivation: TLandrixXmlNode;
  Own, BaseParticle: TLandrixXmlXsdParticle;
  Ns, LocalName: TLandrixXmlUtf8;
  BasePending, Saved: TPending;
begin
  Result := nil;
  Child := TypeNode.FirstChildElement;
  while IsXs(Child, 'annotation') do
    Child := Child.NextSiblingElement;
  if IsXs(Child, 'simpleContent') then
    Exit;
  if not IsXs(Child, 'complexContent') then
  begin
    Result := ParticleOfChildren(Doc, TypeNode);
    if (Result <> nil) and IsEmptyCompositor(TypeNode) then
    begin
      Result.Free;
      Result := nil;
    end;
    Exit;
  end;
  Derivation := Child.FirstChildElement;
  while IsXs(Derivation, 'annotation') do
    Derivation := Derivation.NextSiblingElement;
  { the base first: these raise for a bad name before Own exists }
  BasePending := nil;
  if not IsXs(Derivation, 'restriction') then
  begin
    QNameAttr(Doc, Derivation, 'base', Ns, LocalName);
    BasePending := ComplexPending(Ns, LocalName, TypeNode);
  end;
  Own := ParticleOfChildren(Doc, Derivation);
  if (Own <> nil) and IsEmptyCompositor(Derivation) then
  begin
    Own.Free;
    Own := nil;
  end;
  if IsXs(Derivation, 'restriction') then
  begin
    Result := Own;
    Exit;
  end;
  { extension: the base type's content, then the own one; that of
    xs:anyType is a sequence of any element, laxly assessed }
  BaseParticle := nil;
  if (Ns = LandrixXmlXsdNamespace) and (LocalName = 'anyType') then
    BaseParticle := AnyTypeParticle(FSet.AnyType)
  else if BasePending <> nil then
  begin
    Saved := FCurrent;
    FCurrent := BasePending;
    try
      try
        BaseParticle := EffectiveParticle(BasePending.Doc, BasePending.Node);
      except
        Own.Free;
        raise;
      end;
    finally
      FCurrent := Saved;
    end;
  end;
  if BaseParticle = nil then
    Result := Own
  else if Own = nil then
    Result := BaseParticle
  else
  begin
    Result := TLandrixXmlXsdParticle.CreateGroup(xpkSequence, 1, 1);
    Result.Add(BaseParticle);
    Result.Add(Own);
  end;
end;

{ A date or time value as the dateTime Xerces keeps for it: the missing
  parts get its placeholders (year 2000, month 1, day 1, or 15 for
  xs:time) }
function AsXercesDateTime(const Value: TLandrixXmlXsdValue): TLandrixXmlXsdValue;
begin
  Result := Value;
  if not (Value.Primitive in [xspDateTime, xspDate, xspGYearMonth, xspGYear]) then
    Result.DateTime.Year := 2000;
  if Result.DateTime.Month = 0 then
    Result.DateTime.Month := 1;
  if Result.DateTime.Day = 0 then
  begin
    if Value.Primitive = xspTime then
      Result.DateTime.Day := 15
    else
      Result.DateTime.Day := 1;
  end;
  Result.Primitive := xspDateTime;
  Result.MemberType := nil;
end;

{ Xerces' DateTimeData.equals of two date or time values of different
  types: the time zone marks must agree, then compareOrder compares the
  fields from the year on, but from the month on if A is a gMonth or
  gMonthDay and from the day on if A is a gDay or a time (Xerces'
  position of A).
  The values are those of the canonical forms, so a time zone is UTC
  already. }
function SameDateFields(const A, B: TLandrixXmlXsdValue): Boolean;
var
  L, R: TLandrixXmlXsdValue;
begin
  Result := False;
  L := AsXercesDateTime(A);
  R := AsXercesDateTime(B);
  if (L.DateTime.HasTimeZone <> R.DateTime.HasTimeZone) or (L.DateTime.TimeZone <> R.DateTime.TimeZone) then
    Exit;
  if not (A.Primitive in [xspGMonth, xspGMonthDay, xspGDay, xspTime]) and (L.DateTime.Year <> R.DateTime.Year) then
    Exit;
  if not (A.Primitive in [xspGDay, xspTime]) and (L.DateTime.Month <> R.DateTime.Month) then
    Exit;
  Result := (L.DateTime.Day = R.DateTime.Day) and (L.DateTime.Hour = R.DateTime.Hour) and
    (L.DateTime.Minute = R.DateTime.Minute) and
    (LandrixXmlDecimalCompare(L.DateTime.Second, R.DateTime.Second) = 0);
end;

{ Java's equals of two atomic actual values of Xerces, A.equals(B):
  string, anyURI and anySimpleType values are all strings there, QName
  and NOTATION values are both QName objects, date and time values of
  two of the eight types compare by their fields (SameDateFields), the
  others compare as values.
  Xerces deviation, not in the test suite: so a fixed value 2026-11-04
  of a union of xs:date and xs:dateTime may be restricted to
  2026-11-04T00:00:00, though values of different primitive types are
  never equal in XML Schema 1.0. }
function SameAtomic(const A, B: TLandrixXmlXsdValue): Boolean;
const
  StringLike = [xspAnySimpleType, xspString, xspAnyURI];
  QNameLike = [xspQName, xspNotation];
  DateLike = [xspDateTime, xspTime, xspDate, xspGYearMonth, xspGYear, xspGMonthDay, xspGDay, xspGMonth];
begin
  if (A.Primitive in StringLike) and (B.Primitive in StringLike) then
    Result := A.Text = B.Text
  else if (A.Primitive in QNameLike) and (B.Primitive in QNameLike) then
    Result := (A.NamespaceUri = B.NamespaceUri) and (A.LocalName = B.LocalName)
  else if (A.Primitive <> B.Primitive) and (A.Primitive in DateLike) and (B.Primitive in DateLike) then
    Result := SameDateFields(A, B)
  else
    Result := LandrixXmlXsdCompareValues(A, B) = 0;
end;

function ItemValue(const Item: TLandrixXmlXsdAtomicValue): TLandrixXmlXsdValue;
begin
  Result.Primitive := Item.Primitive;
  Result.Text := Item.Text;
  Result.RawText := Item.RawText;
  Result.MemberType := Item.MemberType;
  Result.Length := Item.Length;
  Result.DecimalValue := Item.DecimalValue;
  Result.DoubleValue := Item.DoubleValue;
  Result.BooleanValue := Item.BooleanValue;
  Result.DateTime := Item.DateTime;
  Result.Variety := xsvAtomic;
  Result.Items := nil;
  Result.NamespaceUri := Item.NamespaceUri;
  Result.LocalName := Item.LocalName;
end;

{ Java's equals of two actual values, A.equals(B) (A is the value of the
  declaration or the base, as Xerces compares); lists (ListData.equals)
  item by item, whatever the item types }
function SameActualValue(const A, B: TLandrixXmlXsdValue): Boolean;
var
  I: Integer;
begin
  Result := False;
  if (A.Variety = xsvList) <> (B.Variety = xsvList) then
    Exit;
  if A.Variety <> xsvList then
  begin
    Result := SameAtomic(A, B);
    Exit;
  end;
  if Length(A.Items) <> Length(B.Items) then
    Exit;
  for I := 0 to Integer(Length(A.Items)) - 1 do
    if not SameAtomic(ItemValue(A.Items[I]), ItemValue(B.Items[I])) then
      Exit;
  Result := True;
end;

{ CollectAttributes for the attributes of a complex type or (InGroup) of
  an attribute group: a duplicate is ct-props-correct.4 or
  ag-props-correct.2, as Xerces reports it for the component being
  built, also when it comes from a referenced attribute group }
procedure TLoader.CollectOwnAttributes(Doc: TSchemaDoc; Parent: TLandrixXmlNode; Items: TObjectList;
  var Wildcard: TLandrixXmlXsdWildcard; InGroup: Boolean);
var
  Saved: Boolean;
begin
  Saved := FInAttributeGroup;
  FInAttributeGroup := InGroup;
  try
    CollectAttributes(Doc, Parent, Items, Wildcard);
  finally
    FInAttributeGroup := Saved;
  end;
end;

{ Item, an attribute use at Node, against the first Count of
  Items: a duplicate is ag-props-correct.2 in an attribute group,
  ct-props-correct.4 in a complex type. As in Xerces, a prohibited use
  is never a duplicate, nor has one (it is kept apart from the others). }
procedure TLoader.CheckNewAttribute(Doc: TSchemaDoc; Node: TLandrixXmlNode; Items: TObjectList;
  Item: TAttributeItem; Count: Integer);
var
  I: Integer;
  Other: TAttributeItem;
begin
  for I := 0 to Count - 1 do
  begin
    Other := TAttributeItem(Items[I]);
    if (Other.Decl.Name = Item.Decl.Name) and (Other.Decl.NamespaceUri = Item.Decl.NamespaceUri) and
      not Item.Prohibited and not Other.Prohibited then
    begin
      if FInAttributeGroup then
        FailCheck(Doc.FileName, Node, 'ag-props-correct.2', 'duplicate attribute ' +
          QualifiedText(Item.Decl.NamespaceUri, Item.Decl.Name))
      else
        FailCheck(Doc.FileName, Node, 'ct-props-correct.4', 'duplicate attribute ' +
          QualifiedText(Item.Decl.NamespaceUri, Item.Decl.Name));
    end;
  end;
end;

{ True if Items holds the same attribute use as Item (one attribute group
  referenced twice, directly or through other groups: the union of the
  uses has it once, XML Schema 1.0 3.4.2; Xerces compares the uses). }
function SameUse(Items: TObjectList; Item: TAttributeItem): Boolean;
var
  I: Integer;
begin
  Result := False;
  for I := 0 to Integer(Items.Count) - 1 do
    if (TAttributeItem(Items[I]).Source = Item.Source) and (TAttributeItem(Items[I]).SourceDoc = Item.SourceDoc) then
    begin
      Result := True;
      Exit;
    end;
end;

{ Attribute uses, prohibitions and the wildcard below Parent, attribute
  groups expanded: a referenced group is collected (and checked) on its
  own first, as Xerces builds it as a component of its own. }
procedure TLoader.CollectAttributes(Doc: TSchemaDoc; Parent: TLandrixXmlNode; Items: TObjectList;
  var Wildcard: TLandrixXmlXsdWildcard);
var
  Child: TLandrixXmlNode;
  Item: TAttributeItem;
  Ns, LocalName, Value: TLandrixXmlUtf8;
  P, Saved: TPending;
  W, GroupWildcard: TLandrixXmlXsdWildcard;
  GroupItems: TObjectList;
  I: Integer;
begin
  Child := Parent.FirstChildElement;
  while Child <> nil do
  begin
    if IsXs(Child, 'attribute') then
    begin
      Item := TAttributeItem.Create;
      Item.Source := Child;
      Item.SourceDoc := Doc;
      Items.Add(Item);
      if QNameAttr(Doc, Child, 'ref', Ns, LocalName) then
      begin
        P := FindPending(pkAttribute, Ns, LocalName);
        if P = nil then
        begin
          if Ns = LandrixXmlNamespaceXml then
            FailCheck(Doc.FileName, Child, 'src-resolve', MissingText('attribute', Ns, LocalName) +
              ' (import xml.xsd for the xml: attributes)')
          else
            FailCheck(Doc.FileName, Child, 'src-resolve', MissingText('attribute', Ns, LocalName));
        end;
        Item.Decl := ResolveAttribute(P);
        if Attr(Child, 'default', Value) then
        begin
          Item.ValueConstraint := xvcDefault;
          Item.ConstraintValue := Value;
        end;
        if Attr(Child, 'fixed', Value) then
        begin
          if Item.ValueConstraint <> xvcNone then
            FailCheck(Doc.FileName, Child, 'src-attribute.1', 'attribute ' + Esc(Item.Decl.Name) +
              ' has both default and fixed');
          Item.ValueConstraint := xvcFixed;
          Item.ConstraintValue := Value;
        end;
      end
      else
      begin
        Item.Decl := TLandrixXmlXsdAttributeDecl(FLocalCache.Find('', LocalKey(Doc, Child)));
        if Item.Decl = nil then
        begin
          Item.Decl := BuildAttribute(Doc, Child, False, nil);
          FLocalCache.Add('', LocalKey(Doc, Child), Item.Decl);
        end;
        if Attr(Child, 'default', Value) then
        begin
          Item.ValueConstraint := xvcDefault;
          Item.ConstraintValue := Value;
        end;
        if Attr(Child, 'fixed', Value) then
        begin
          if Item.ValueConstraint <> xvcNone then
            FailCheck(Doc.FileName, Child, 'src-attribute.1', 'attribute ' + Esc(Item.Decl.Name) +
              ' has both default and fixed');
          Item.ValueConstraint := xvcFixed;
          Item.ConstraintValue := Value;
        end;
      end;
      if AttrTrimmed(Child, 'use', Value) then
      begin
        if Value = 'required' then
          Item.Required := True
        else if Value = 'prohibited' then
          Item.Prohibited := True
        else if Value <> 'optional' then
          Fail(Doc, Child, 'invalid use "' + Esc(Value) + '"');
      end;
      { the value constraint of the use, in the order of Xerces }
      if (Item.ValueConstraint = xvcDefault) and (Item.Required or Item.Prohibited) then
        FailCheck(Doc.FileName, Child, 'src-attribute.2', 'attribute ' + Esc(Item.Decl.Name) +
          ' has a default, so its use must be optional');
      if Item.ValueConstraint <> xvcNone then
      begin
        { as Xerces: the values after the second validation (of the
          canonical forms) are compared with Java's equals }
        Item.ConstraintActual := CheckAttributeValue(Doc, Child, Item.Decl, Item.ConstraintValue);
        if (Item.Decl.ValueConstraint = xvcFixed) and ((Item.ValueConstraint <> xvcFixed) or
          not SameActualValue(Item.Decl.ConstraintActual, Item.ConstraintActual)) then
          FailCheck(Doc.FileName, Child, 'au-props-correct.2', 'the use of attribute ' + Esc(Item.Decl.Name) +
            ' must have the fixed value ' + Esc(Item.Decl.ConstraintValue) + ' of its declaration');
      end;
      CheckNewAttribute(Doc, Child, Items, Item, Integer(Items.Count) - 1);
    end
    else if IsXs(Child, 'attributeGroup') then
    begin
      if not QNameAttr(Doc, Child, 'ref', Ns, LocalName) then
        Fail(Doc, Child, 'an attribute group reference without ref');
      if FCurrent <> nil then
        P := FindPending(pkAttributeGroup, Ns, LocalName, FCurrent.Node)
      else
        P := FindPending(pkAttributeGroup, Ns, LocalName);
      if P = nil then
        FailCheck(Doc.FileName, Child, 'src-resolve', MissingText('attribute group', Ns, LocalName));
      if P.State = psResolving then
        Fail(Doc, Child, 'circular attribute group reference ' + QualifiedText(Ns, LocalName));
      Saved := FCurrent;
      FCurrent := P;
      P.State := psResolving;
      GroupWildcard := nil;
      { the items move to Items one by one; the rest is freed below }
      GroupItems := TObjectList.Create(False);
      try
        try
          CollectOwnAttributes(P.Doc, P.Node, GroupItems, GroupWildcard, True);
        finally
          P.State := psDone;
          FCurrent := Saved;
        end;
        { an attribute group has no prohibited attribute uses (XML Schema
          1.0, 3.6.2; Xerces drops them too): they neither remove an
          attribute of the base type nor stand for one }
        for I := 0 to Integer(GroupItems.Count) - 1 do
        begin
          Item := TAttributeItem(GroupItems[I]);
          GroupItems[I] := nil;
          if Item.Prohibited or SameUse(Items, Item) then
            Item.Free
          else
          begin
            Items.Add(Item);
            CheckNewAttribute(Doc, Child, Items, Item, Integer(Items.Count) - 1);
          end;
        end;
      finally
        for I := 0 to Integer(GroupItems.Count) - 1 do
          GroupItems[I].Free;
        GroupItems.Free;
      end;
      { the wildcards of the groups and the own one are intersected }
      if Wildcard = nil then
        Wildcard := GroupWildcard
      else if GroupWildcard <> nil then
        Wildcard := CombineWildcards(Wildcard, GroupWildcard, False, Doc, Child);
    end
    else if IsXs(Child, 'anyAttribute') then
    begin
      W := WildcardFor(Doc, Child);
      if Wildcard = nil then
        Wildcard := W
      else
        Wildcard := CombineWildcards(W, Wildcard, False, Doc, Child);
    end;
    Child := Child.NextSiblingElement;
  end;
end;

{ Xerces' validRestrictionOf for the attributes of a restriction (XML
  Schema 1.0, derivation-ok-restriction 2 to 4): Items are the own uses,
  prohibited ones included, Wildcard the own wildcard }
procedure TLoader.CheckAttributeRestriction(Doc: TSchemaDoc; Node: TLandrixXmlNode; T,
  BaseType: TLandrixXmlXsdComplexType; Items: TObjectList; Wildcard: TLandrixXmlXsdWildcard);
var
  I: Integer;
  Item: TAttributeItem;
  BaseUse: TLandrixXmlXsdAttributeUse;
  BaseConstraint, OwnConstraint: TLandrixXmlXsdValueConstraint;
  BaseValue: TLandrixXmlUtf8;
  BaseActual, OwnActual: TLandrixXmlXsdValue;
  Prefix: string;
begin
  Prefix := 'the restriction ' + Esc(T.DisplayName) + ' of ' + Esc(BaseType.DisplayName) + ': ';
  for I := 0 to Integer(Items.Count) - 1 do
  begin
    Item := TAttributeItem(Items[I]);
    if Item.Prohibited then
      Continue;
    BaseUse := BaseType.FindAttribute(Item.Decl.NamespaceUri, Item.Decl.Name);
    if BaseUse = nil then
    begin
      if BaseType.AttributeWildcard = nil then
        FailCheck(Doc.FileName, Node, 'derivation-ok-restriction.2.2.a', Prefix + 'the base has no attribute ' +
          Esc(Item.Decl.Name) + ' and no attribute wildcard');
      if not BaseType.AttributeWildcard.Allows(Item.Decl.NamespaceUri) then
        FailCheck(Doc.FileName, Node, 'derivation-ok-restriction.2.2.b', Prefix + 'the base has no attribute ' +
          Esc(Item.Decl.Name) + ' and its attribute wildcard does not allow it');
      Continue;
    end;
    if BaseUse.Required and not Item.Required then
      FailCheck(Doc.FileName, Node, 'derivation-ok-restriction.2.1.1', Prefix + 'the attribute ' +
        Esc(Item.Decl.Name) + ' is required in the base');
    if not Item.Decl.SimpleType.DerivationOk(BaseUse.Decl.SimpleType, BaseUse.Decl.SimpleType.Final) then
      FailCheck(Doc.FileName, Node, 'derivation-ok-restriction.2.1.2', Prefix + 'the type ' +
        Item.Decl.SimpleType.DisplayName + ' of attribute ' + Esc(Item.Decl.Name) +
        ' is not validly derived from ' + BaseUse.Decl.SimpleType.DisplayName);
    { the effective value constraints: of the use, else of the declaration }
    BaseConstraint := BaseUse.ValueConstraint;
    BaseValue := BaseUse.ConstraintValue;
    BaseActual := BaseUse.ConstraintActual;
    if BaseConstraint = xvcNone then
    begin
      BaseConstraint := BaseUse.Decl.ValueConstraint;
      BaseValue := BaseUse.Decl.ConstraintValue;
      BaseActual := BaseUse.Decl.ConstraintActual;
    end;
    OwnConstraint := Item.ValueConstraint;
    OwnActual := Item.ConstraintActual;
    if OwnConstraint = xvcNone then
    begin
      OwnConstraint := Item.Decl.ValueConstraint;
      OwnActual := Item.Decl.ConstraintActual;
    end;
    if BaseConstraint = xvcFixed then
    begin
      if OwnConstraint <> xvcFixed then
        FailCheck(Doc.FileName, Node, 'derivation-ok-restriction.2.1.3.a', Prefix + 'the attribute ' +
          Esc(Item.Decl.Name) + ' must be fixed as in the base');
      { as Xerces: the values after the second validation, each with its
        own type, by Java's equals }
      if not SameActualValue(BaseActual, OwnActual) then
        FailCheck(Doc.FileName, Node, 'derivation-ok-restriction.2.1.3.b', Prefix + 'the attribute ' +
          Esc(Item.Decl.Name) + ' must have the fixed value ' + Esc(BaseValue) + ' of the base');
    end;
  end;
  for I := 0 to BaseType.AttributeCount - 1 do
    if BaseType.Attributes[I].Required and
      (T.FindAttribute(BaseType.Attributes[I].Decl.NamespaceUri, BaseType.Attributes[I].Decl.Name) = nil) then
      FailCheck(Doc.FileName, Node, 'derivation-ok-restriction.3', Prefix + 'the attribute ' +
        Esc(BaseType.Attributes[I].Decl.Name) + ' is required in the base');
  if Wildcard <> nil then
  begin
    if BaseType.AttributeWildcard = nil then
      FailCheck(Doc.FileName, Node, 'derivation-ok-restriction.4.1', Prefix +
        'there is an attribute wildcard, but the base has none');
    if not WildcardSubset(Wildcard, BaseType.AttributeWildcard) then
      FailCheck(Doc.FileName, Node, 'derivation-ok-restriction.4.2', Prefix +
        'the attribute wildcard is not a subset of that of the base');
    if WeakerProcessContents(Wildcard, BaseType.AttributeWildcard) then
      FailCheck(Doc.FileName, Node, 'derivation-ok-restriction.4.3', Prefix +
        'the processContents of the attribute wildcard is weaker than that of the base');
  end;
end;

function TLoader.CreateComplexType(Doc: TSchemaDoc; Node: TLandrixXmlNode; const Name: TLandrixXmlUtf8;
  P: TPending): TLandrixXmlXsdComplexType;
var
  T: TLandrixXmlXsdComplexType;
  Value: TLandrixXmlUtf8;
begin
  T := TLandrixXmlXsdComplexType.Create;
  FSet.Own(T);
  T.Name := Name;
  if Name <> '' then
  begin
    T.NamespaceUri := Doc.TargetNamespace;
    T.DisplayName := Name;
  end
  else
    T.DisplayName := AnonymousTypeName(Node);
  T.SchemaFile := Doc.FileName;
  T.SchemaLine := Node.Line;
  T.Abstract := BoolAttr(Node, 'abstract');
  SetFinal(T, Doc, Node);
  if Attr(Node, 'block', Value) then
    T.Block := ParseBlock(Value) * [xdExtension, xdRestriction]
  else
    T.Block := Doc.BlockDefault * [xdExtension, xdRestriction];
  if P <> nil then
  begin
    P.Component := T;
    if FMaps[pkComplexType].Find(P.NamespaceUri, P.Name) = P then
      FSet.ComplexTypes.Put(P.NamespaceUri, P.Name, T);
  end;
  Result := T;
end;

{ True if the particle admits no children at all, as Xerces' isEmptiable. }
function Emptiable(P: TLandrixXmlXsdParticle): Boolean;
var
  I: Integer;
begin
  Result := True;
  if (P = nil) or (P.MinOccurs = 0) then
    Exit;
  case P.Kind of
    xpkSequence, xpkAll:
      for I := 0 to P.ChildCount - 1 do
        if not Emptiable(P.Children[I]) then
        begin
          Result := False;
          Exit;
        end;
    xpkChoice:
      begin
        Result := P.ChildCount = 0;
        for I := 0 to P.ChildCount - 1 do
          if Emptiable(P.Children[I]) then
            Result := True;
      end;
  else
    Result := False;
  end;
end;

function HasLocalSimpleType(Derivation: TLandrixXmlNode): Boolean;
var
  Sub: TLandrixXmlNode;
begin
  Sub := Derivation.FirstChildElement;
  while IsXs(Sub, 'annotation') do
    Sub := Sub.NextSiblingElement;
  Result := IsXs(Sub, 'simpleType');
end;

procedure TLoader.FillComplexType(T: TLandrixXmlXsdComplexType; Doc: TSchemaDoc; Node: TLandrixXmlNode;
  P: TPending);
var
  BaseType: TLandrixXmlXsdComplexType;
  Child, Derivation, Sub: TLandrixXmlNode;
  Mixed, IsExtension, IsSimpleContent: Boolean;
  Ns, LocalName, Value: TLandrixXmlUtf8;
  BasePending: TPending;
  BaseSimple, Simple: TLandrixXmlXsdSimpleType;
  Items: TObjectList;
  Wildcard: TLandrixXmlXsdWildcard;
  Particle: TLandrixXmlXsdParticle;
  I, J: Integer;
  Item: TAttributeItem;
  Use: TLandrixXmlXsdAttributeUse;
  Found, CheckModel, OwnAll: Boolean;
  Final: TLandrixXmlXsdDerivations;
  Local: TLandrixXmlXsdSimpleType;
  IdName: TLandrixXmlUtf8;
  Check: TTypeCheck;
begin
  if P <> nil then
    P.State := psResolving;
  CheckModel := False;
  BasePending := nil;
  Mixed := BoolAttr(Node, 'mixed');
  Child := Node.FirstChildElement;
  while IsXs(Child, 'annotation') do
    Child := Child.NextSiblingElement;
  IsSimpleContent := IsXs(Child, 'simpleContent');
  BaseType := FSet.AnyType;
  BaseSimple := nil;
  IsExtension := False;
  Derivation := Node;
  if IsSimpleContent or IsXs(Child, 'complexContent') then
  begin
    if IsXs(Child, 'complexContent') and Attr(Child, 'mixed', Value) then
      Mixed := BoolAttr(Child, 'mixed');
    Derivation := Child.FirstChildElement;
    while IsXs(Derivation, 'annotation') do
      Derivation := Derivation.NextSiblingElement;
    if IsXs(Derivation, 'extension') then
      IsExtension := True
    else if not IsXs(Derivation, 'restriction') then
      Fail(Doc, Child, 'an extension or restriction was expected');
    if not QNameAttr(Doc, Derivation, 'base', Ns, LocalName) then
      Fail(Doc, Derivation, 'a derivation without a base type');
    BaseType := nil;
    if (Ns = LandrixXmlXsdNamespace) and (LocalName = 'anyType') then
      BaseType := FSet.AnyType
    else
    begin
      if (Ns = LandrixXmlXsdNamespace) and (LandrixXmlXsdBuiltinType(LocalName) = nil) then
        CheckAllowedNamespace(Doc, Derivation, 'xs:' + LocalName, Ns, False);
      BasePending := ComplexPending(Ns, LocalName, Node);
      if BasePending <> nil then
        BaseType := ResolveComplexType(BasePending, True)
      else if IsSimpleContent then
        BaseSimple := SimpleTypeRef(Doc, Derivation, Ns, LocalName, Node)
      else if ((Ns = LandrixXmlXsdNamespace) and (LandrixXmlXsdBuiltinType(LocalName) <> nil)) or
        (FindPending(pkSimpleType, Ns, LocalName, Node) <> nil) then
        FailCheck(Doc.FileName, Derivation, 'src-ct.1', 'the base ' + QualifiedText(Ns, LocalName) +
          ' of complex content is a simple type')
      else
        FailCheck(Doc.FileName, Derivation, 'src-resolve', MissingText('complex type', Ns, LocalName));
    end;
    if IsSimpleContent then
    begin
      { src-ct.2.1: simple content extends a simple type or a complex type
        with simple content, or restricts a complex type with simple
        content or with mixed, emptiable content }
      if BaseSimple <> nil then
        Found := IsExtension
      else
        Found := (BaseType.ContentType = xctSimple) or (not IsExtension and (BaseType.ContentType = xctMixed) and
          ((BaseType.Model = nil) or Emptiable(BaseType.Model.Root)));
      if not Found then
        FailCheck(Doc.FileName, Child, 'src-ct.2.1', 'the simple content of ' + Esc(T.DisplayName) +
          ' must restrict a complex type with simple or mixed, emptiable content or extend a simple type ' +
          'or a complex type with simple content');
    end;
    if BaseSimple <> nil then
      Final := FinalOf(BaseSimple)
    else
      Final := FinalOf(BaseType);
    if IsExtension and (xdExtension in Final) then
      FailCheck(Doc.FileName, Child, 'cos-ct-extends.1.1', 'the final of ' + Esc(LocalName) +
        ' forbids the extension ' + Esc(T.DisplayName))
    else if not IsExtension and (xdRestriction in Final) then
      FailCheck(Doc.FileName, Child, 'derivation-ok-restriction.1', 'the final of ' + Esc(LocalName) +
        ' forbids the restriction ' + Esc(T.DisplayName));
  end;
  T.BaseComplex := BaseType;
  T.BaseSimple := BaseSimple;
  if IsExtension then
    T.Derivation := xdExtension
  else
    T.Derivation := xdRestriction;
  { content }
  if IsSimpleContent then
  begin
    T.ContentType := xctSimple;
    Simple := nil;
    if BaseSimple <> nil then
      Simple := BaseSimple
    else if (BaseType <> nil) and (BaseType.ContentType = xctSimple) then
      Simple := BaseType.SimpleType
    else if not HasLocalSimpleType(Derivation) then
      { a mixed base with emptiable content (src-ct.2.1 above) is
        restricted to the local simple type of the restriction }
      FailCheck(Doc.FileName, Derivation, 'src-ct.2.2', 'the restriction of the mixed content of ' +
        Esc(LocalName) + ' to simple content needs a simple type');
    if not IsExtension then
    begin
      { a restriction of simple content: an anonymous restriction of the
        base's simple type (or of a local one) with the facets }
      Sub := Derivation.FirstChildElement;
      while IsXs(Sub, 'annotation') do
        Sub := Sub.NextSiblingElement;
      if IsXs(Sub, 'simpleType') then
      begin
        Local := BuildSimpleType(Doc, Sub, '', nil);
        if (Simple <> nil) and not Local.DerivationOk(Simple, Simple.Final) then
          FailCheck(Doc.FileName, Sub, 'derivation-ok-restriction.5.2.2.1', 'the simple type of ' +
            Esc(T.DisplayName) + ' is not validly derived from ' + Simple.DisplayName +
            ', the simple content of the base');
        Simple := Local;
      end;
      { always a type of its own, with an empty final (Xerces), also
        without facets }
      Simple := TLandrixXmlXsdSimpleType.CreateRestriction(Simple, '', '');
      FSet.Own(Simple);
      Simple.AnonymousName := AnonymousTypeName(Child);
      AddFacets(Doc, Derivation, Simple);
    end;
    T.SimpleType := Simple;
  end
  else
  begin
    { an extension with a particle of its own (a mixed one always has
      one, as Xerces) keeps the content type of a base that is not empty;
      a mixed restriction needs a mixed base }
    if IsExtension and (BaseType.ContentType <> xctEmpty) and (Mixed or HasOwnParticle(Doc, Derivation)) then
    begin
      if not Mixed and (BaseType.ContentType <> xctElementOnly) then
        FailCheck(Doc.FileName, Derivation, 'cos-ct-extends.1.4.3.2.2.1.a', 'the content of ' +
          Esc(T.DisplayName) + ' is element-only, but that of its base ' + Esc(LocalName) + ' is not');
      if Mixed and (BaseType.ContentType <> xctMixed) then
        FailCheck(Doc.FileName, Derivation, 'cos-ct-extends.1.4.3.2.2.1.b', 'the content of ' +
          Esc(T.DisplayName) + ' is mixed, but that of its base ' + Esc(LocalName) + ' is not');
    end
    else if not IsExtension and Mixed and (BaseType.ContentType <> xctMixed) then
      FailCheck(Doc.FileName, Derivation, 'derivation-ok-restriction.5.4.1.2', 'the content of ' +
        Esc(T.DisplayName) + ' is mixed, but that of its base ' + Esc(LocalName) + ' is not');
    { cos-all-limited.1.2: an extension that adds particles to particles
      of its base, where either is an all group; the own particle is
      built first, so that its errors (src-resolve) come first, as in
      Xerces }
    OwnAll := IsExtension and OwnIsAll(Doc, Derivation);
    if IsExtension and (BaseType.ContentType <> xctEmpty) and (Mixed or HasOwnParticle(Doc, Derivation)) and
      (((BaseType.Model <> nil) and (BaseType.Model.Root <> nil) and (BaseType.Model.Root.Kind = xpkAll)) or
      OwnAll) then
      FailCheck(Doc.FileName, Derivation, 'cos-all-limited.1.2', 'the extension ' + Esc(T.DisplayName) +
        ' adds particles to its base ' + Esc(LocalName) + ', and one of them is an all group');
    Particle := EffectiveParticle(Doc, Node);
    if (Particle = nil) and IsExtension and (BaseType.ContentType = xctSimple) then
    begin
      { an extension without particles keeps the base's simple content
        (Xerces) }
      T.ContentType := xctSimple;
      T.SimpleType := BaseType.SimpleType;
    end
    else if Particle = nil then
    begin
      { an extension without particles keeps the mixed content of its base }
      if Mixed or (IsExtension and (BaseType.ContentType = xctMixed)) then
      begin
        { text only: an empty model rejects every child (2.4.d) }
        T.ContentType := xctMixed;
        T.Model := TLandrixXmlXsdContentModel.Create(nil);
      end
      else
        T.ContentType := xctEmpty;
    end
    else
    begin
      if Mixed then
        T.ContentType := xctMixed
      else if IsExtension and (BaseType <> nil) and (BaseType.ContentType = xctMixed) then
        T.ContentType := xctMixed
      else
        T.ContentType := xctElementOnly;
      if Particle.IsLeaf then
      begin
        { cannot happen: a type's particle is a model group }
        Particle.Free;
        Fail(Doc, Node, 'a content model must be a model group');
      end;
      T.Model := TLandrixXmlXsdContentModel.Create(Particle);
      FModels.Add(T.Model);
      CheckModel := True;
    end;
  end;
  { attributes }
  Items := TObjectList.Create(True);
  try
    Wildcard := nil;
    CollectOwnAttributes(Doc, Derivation, Items, Wildcard, False);
    if (BaseType <> nil) and (BaseType <> FSet.AnyType) then
    begin
      if IsExtension then
      begin
        for I := 0 to BaseType.AttributeCount - 1 do
        begin
          Use := CopyUse(BaseType.Attributes[I]);
          Use.Decl := BaseType.Attributes[I].Decl;
          Use.Required := BaseType.Attributes[I].Required;
          Use.ValueConstraint := BaseType.Attributes[I].ValueConstraint;
          Use.ConstraintValue := BaseType.Attributes[I].ConstraintValue;
          Use.ConstraintActual := BaseType.Attributes[I].ConstraintActual;
          T.AddAttribute(Use);
        end;
        { an extension has the union of the wildcards }
        if Wildcard = nil then
          Wildcard := BaseType.AttributeWildcard
        else if BaseType.AttributeWildcard <> nil then
          Wildcard := CombineWildcards(Wildcard, BaseType.AttributeWildcard, True, Doc, Derivation);
      end
      else
      begin
        { a restriction keeps the base's attributes it does not change }
        for I := 0 to BaseType.AttributeCount - 1 do
        begin
          Found := False;
          for J := 0 to Integer(Items.Count) - 1 do
          begin
            Item := TAttributeItem(Items[J]);
            if (Item.Decl.Name = BaseType.Attributes[I].Decl.Name) and
              (Item.Decl.NamespaceUri = BaseType.Attributes[I].Decl.NamespaceUri) then
              Found := True;
          end;
          if not Found then
          begin
            Use := CopyUse(BaseType.Attributes[I]);
            Use.Decl := BaseType.Attributes[I].Decl;
            Use.Required := BaseType.Attributes[I].Required;
            Use.ValueConstraint := BaseType.Attributes[I].ValueConstraint;
            Use.ConstraintValue := BaseType.Attributes[I].ConstraintValue;
            Use.ConstraintActual := BaseType.Attributes[I].ConstraintActual;
            T.AddAttribute(Use);
          end;
        end;
      end;
    end
    else if IsExtension and (BaseType = FSet.AnyType) then
    begin
      { an extension of xs:anyType: the union with its wildcard }
      if Wildcard = nil then
        Wildcard := BaseType.AttributeWildcard
      else
        Wildcard := CombineWildcards(Wildcard, BaseType.AttributeWildcard, True, Doc, Derivation);
    end;
    for I := 0 to Integer(Items.Count) - 1 do
    begin
      Item := TAttributeItem(Items[I]);
      { Xerces deviation: attP031. A prohibited use is dropped with its
        fixed value, so only a wildcard can allow the attribute }
      if Item.Prohibited then
        Continue;
      if IsExtension then
      begin
        Use := T.FindAttribute(Item.Decl.NamespaceUri, Item.Decl.Name);
        { the same use again (one attribute group in the base and here) }
        if (Use <> nil) and IsSameUse(Use, Item) then
          Continue;
        if Use <> nil then
          FailCheck(Doc.FileName, Derivation, 'ct-props-correct.4', 'the extension redeclares the attribute ' +
            QualifiedText(Item.Decl.NamespaceUri, Item.Decl.Name));
      end;
      Use := NewUse(Item.Source, Item.SourceDoc);
      Use.Decl := Item.Decl;
      Use.Required := Item.Required;
      Use.ValueConstraint := Item.ValueConstraint;
      Use.ConstraintValue := Item.ConstraintValue;
      Use.ConstraintActual := Item.ConstraintActual;
      T.AddAttribute(Use);
    end;
    T.AttributeWildcard := Wildcard;
    { ct-props-correct.5: at most one attribute of an ID type }
    IdName := '';
    for I := 0 to T.AttributeCount - 1 do
      if T.Attributes[I].Decl.SimpleType.IsIdType then
      begin
        if IdName <> '' then
          FailCheck(Doc.FileName, Derivation, 'ct-props-correct.5', 'the attributes ' + Esc(IdName) + ' and ' +
            Esc(T.Attributes[I].Decl.Name) + ' of ' + Esc(T.DisplayName) + ' both have an ID type');
        IdName := T.Attributes[I].Decl.Name;
      end;
    if not IsExtension and (BaseType <> nil) and (IsSimpleContent or (BaseType <> FSet.AnyType)) then
      CheckAttributeRestriction(Doc, Derivation, T, BaseType, Items, Wildcard);
  finally
    Items.Free;
  end;
  { the content model, when every type is complete (Xerces checks it
    after the attributes, in fullSchemaChecking) }
  if CheckModel or (not IsSimpleContent and not IsExtension and (BasePending <> nil)) then
  begin
    Check := TTypeCheck.Create;
    FTypeChecks.Add(Check);
    Check.T := T;
    Check.Doc := Doc;
    Check.Node := Node;
    Check.Current := FCurrent;
    Check.CheckModel := CheckModel;
    if not IsSimpleContent and not IsExtension then
      Check.BasePending := BasePending;
  end;
  if P <> nil then
    P.State := psDone;
end;

{ --- identity constraints ------------------------------------------------- }

type
  { the tokens of Xerces' XPath scanner that the XPath subset of identity
    constraints allows; every other token is c-general-xpath }
  TIdcTokenKind = (itAt, itAttributeAxis, itChildAxis, itDoubleColon, itName, itAny, itNamespace, itSlash,
    itDoubleSlash, itUnion, itPeriod);
  TIdcToken = record
    Kind: TIdcTokenKind;
    Prefix: TLandrixXmlUtf8;
    LocalName: TLandrixXmlUtf8;
  end;
  TIdcTokens = array of TIdcToken;

function IsIdcSpace(C: AnsiChar): Boolean;
begin
  Result := (C = ' ') or (C = #9) or (C = #10) or (C = #13);
end;

function IsIdcNameStart(C: AnsiChar): Boolean;
begin
  Result := ((C >= 'a') and (C <= 'z')) or ((C >= 'A') and (C <= 'Z')) or (C = '_') or (Ord(C) >= $80);
end;

function IsIdcNameChar(C: AnsiChar): Boolean;
begin
  Result := IsIdcNameStart(C) or ((C >= '0') and (C <= '9')) or (C = '.') or (C = '-');
end;

{ Xerces' Selector.XPath.normalize (Field: fixupXPath): "./" before every
  branch that does not begin with '.' or '/' (a field's empty branch
  stays empty) }
function NormalizeIdcPath(const Expr: TLandrixXmlUtf8; IsField: Boolean): TLandrixXmlUtf8;
var
  I, Start: Integer;
  Branch, Trim: TLandrixXmlUtf8;
begin
  Result := '';
  Start := 1;
  for I := 1 to Integer(Length(Expr)) + 1 do
    if (I > Integer(Length(Expr))) or (Expr[I] = '|') then
    begin
      Branch := Copy(Expr, Start, I - Start);
      Trim := Trimmed(Branch);
      if not ((Trim <> '') and ((Trim[1] = '.') or (Trim[1] = '/'))) and (not IsField or (Trim <> '')) then
        Result := Result + './';
      Result := Result + Branch;
      if I <= Integer(Length(Expr)) then
        Result := Result + '|';
      Start := I + 1;
    end;
end;

{ the end of the name run at I: name characters, non-ASCII bytes
  included; the run is checked as an NCName by the caller }
function IdcNameEnd(const S: TLandrixXmlUtf8; I: Integer): Integer;
begin
  Result := I;
  if (Result <= Integer(Length(S))) and IsIdcNameStart(AnsiChar(S[Result])) then
    while (Result <= Integer(Length(S))) and IsIdcNameChar(AnsiChar(S[Result])) do
      Inc(Result);
end;

function IsIdcNCName(const S: TLandrixXmlUtf8): Boolean;
var
  Value: TLandrixXmlXsdValue;
  Error: TLandrixXmlXsdError;
begin
  Result := (S <> '') and LandrixXmlXsdBuiltinType('NCName').Validate(S, Value, Error) and (Value.Text = S);
end;

{ Xerces' XPath.Scanner.scanExpr restricted to the tokens of the subset:
  False for anything else }
function ScanIdcPath(const S: TLandrixXmlUtf8; out Tokens: TIdcTokens): Boolean;
var
  I, N, Start: Integer;
  StarIsOperator, IsNamespace, IsAxis: Boolean;
  Name, Prefix: TLandrixXmlUtf8;

  procedure Add(Kind: TIdcTokenKind; const APrefix, ALocalName: TLandrixXmlUtf8);
  begin
    SetLength(Tokens, Length(Tokens) + 1);
    Tokens[High(Tokens)].Kind := Kind;
    Tokens[High(Tokens)].Prefix := APrefix;
    Tokens[High(Tokens)].LocalName := ALocalName;
  end;

begin
  Result := False;
  Tokens := nil;
  N := Integer(Length(S));
  I := 1;
  StarIsOperator := False;
  while True do
  begin
    while (I <= N) and IsIdcSpace(AnsiChar(S[I])) do
      Inc(I);
    if I > N then
      Break;
    case S[I] of
      '.':
        begin
          { '.' alone, before '/' or '|', or before white space that ends
            the expression or precedes '/' or '|' }
          if I = N then
            Inc(I)
          else if (S[I + 1] = '/') or (S[I + 1] = '|') then
            Inc(I)
          else if IsIdcSpace(AnsiChar(S[I + 1])) then
          begin
            Inc(I);
            while (I <= N) and IsIdcSpace(AnsiChar(S[I])) do
              Inc(I);
            if (I <= N) and (S[I] <> '|') and (S[I] <> '/') then
              Exit;
          end
          else
            Exit;
          Add(itPeriod, '', '');
          StarIsOperator := True;
        end;
      '@':
        begin
          Add(itAt, '', '');
          StarIsOperator := False;
          Inc(I);
        end;
      ':':
        begin
          if (I = N) or (S[I + 1] <> ':') then
            Exit;
          Add(itDoubleColon, '', '');
          StarIsOperator := False;
          Inc(I, 2);
        end;
      '/':
        begin
          if (I < N) and (S[I + 1] = '/') then
          begin
            Add(itDoubleSlash, '', '');
            Inc(I, 2);
          end
          else
          begin
            Add(itSlash, '', '');
            Inc(I);
          end;
          StarIsOperator := False;
        end;
      '|':
        begin
          Add(itUnion, '', '');
          StarIsOperator := False;
          Inc(I);
        end;
      '*':
        begin
          { after a name test it is the multiplication operator }
          if StarIsOperator then
            Exit;
          Add(itAny, '', '');
          StarIsOperator := True;
          Inc(I);
        end;
    else
      begin
        if not IsIdcNameStart(AnsiChar(S[I])) then
          Exit;
        Start := I;
        I := IdcNameEnd(S, I);
        Name := Copy(S, Start, I - Start);
        if not IsIdcNCName(Name) then
          Exit;
        Prefix := '';
        IsNamespace := False;
        IsAxis := False;
        if (I <= N) and (S[I] = ':') then
        begin
          Inc(I);
          if I > N then
            Exit;
          if S[I] = '*' then
          begin
            Inc(I);
            IsNamespace := True;
          end
          else if S[I] = ':' then
          begin
            Inc(I);
            IsAxis := True;
          end
          else
          begin
            Prefix := Name;
            Start := I;
            I := IdcNameEnd(S, I);
            Name := Copy(S, Start, I - Start);
            if not IsIdcNCName(Name) then
              Exit;
          end;
        end;
        while (I <= N) and IsIdcSpace(AnsiChar(S[I])) do
          Inc(I);
        { an operator name (and, or, mod, div), a function or node type
          are not in the subset }
        if StarIsOperator or ((I <= N) and (S[I] = '(') and not IsNamespace and not IsAxis) then
          Exit;
        if IsAxis or ((I < N) and (S[I] = ':') and (S[I + 1] = ':')) then
        begin
          if IsNamespace then
            Exit;
          if Name = 'attribute' then
            Add(itAttributeAxis, '', '')
          else if Name = 'child' then
            Add(itChildAxis, '', '')
          else
            Exit;
          Add(itDoubleColon, '', '');
          StarIsOperator := False;
          if not IsAxis then
            Inc(I, 2);
        end
        else if IsNamespace then
        begin
          Add(itNamespace, Name, '');
          StarIsOperator := True;
        end
        else
        begin
          Add(itName, Prefix, Name);
          StarIsOperator := True;
        end;
      end;
    end;
  end;
  Result := True;
end;

{ An XPath expression of a selector or field, parsed as Xerces does
  (XPath.parseExpression with Selector.XPath and Field.XPath): the subset
  of XML Schema 1.0 section 3.11.6, white space between tokens allowed;
  c-general-xpath for anything else, c-general-xpath-ns for an undeclared
  prefix, c-selector-xpath for a selector that ends at an attribute and
  c-fields-xpaths for a field with an attribute step before its end. }
function TLoader.ParsePaths(Doc: TSchemaDoc; Node: TLandrixXmlNode; const Expr: TLandrixXmlUtf8;
  IsField: Boolean): TLandrixXmlXsdPaths;
var
  Tokens: TIdcTokens;
  T, J, StepCount: Integer;
  Expecting, Attribute: Boolean;
  Path: TLandrixXmlXsdPath;
  Step: TLandrixXmlXsdPathStep;

  procedure Bad;
  begin
    FailCheck(Doc.FileName, Node, 'c-general-xpath', 'the expression ' + Esc(Expr) +
      ' is not valid with respect to the XPath subset supported by XML Schema');
  end;

  procedure Check(B: Boolean);
  begin
    if not B then
      Bad;
  end;

  function Next: TIdcToken;
  begin
    if T > High(Tokens) then
      Bad;
    Result := Tokens[T];
    Inc(T);
  end;

  procedure AddPath;
  begin
    Check(StepCount <> 0);
    SetLength(Result, Length(Result) + 1);
    Result[High(Result)] := Path;
    Path.Descendant := False;
    Path.Steps := nil;
    StepCount := 0;
  end;

  procedure NodeTest(const Token: TIdcToken; IsAttribute: Boolean);
  begin
    Step.AnyName := False;
    Step.AnyLocalName := False;
    Step.NamespaceUri := '';
    Step.LocalName := '';
    Step.IsAttribute := IsAttribute;
    case Token.Kind of
      itAny:
        begin
          Step.AnyName := True;
          Step.Text := '*';
        end;
      itNamespace, itName:
        begin
          if (Token.Prefix <> '') and not Node.LookupNamespace(Token.Prefix, Step.NamespaceUri) then
            FailCheck(Doc.FileName, Node, 'c-general-xpath-ns', 'a namespace prefix in the expression ' +
              Esc(Expr) + ' is not declared');
          if Token.Kind = itNamespace then
          begin
            Step.AnyLocalName := True;
            Step.Text := Token.Prefix + ':*';
          end
          else
          begin
            { XML Schema 1.0: an unprefixed name has no namespace }
            Step.LocalName := Token.LocalName;
            if Token.Prefix <> '' then
              Step.Text := Token.Prefix + ':' + Token.LocalName
            else
              Step.Text := Token.LocalName;
          end;
        end;
    else
      Bad;
    end;
    SetLength(Path.Steps, Length(Path.Steps) + 1);
    Path.Steps[High(Path.Steps)] := Step;
    Inc(StepCount);
  end;

begin
  Result := nil;
  if not ScanIdcPath(NormalizeIdcPath(Expr, IsField), Tokens) then
    Bad;
  Path.Descendant := False;
  Path.Steps := nil;
  StepCount := 0;
  Expecting := True;
  T := 0;
  while T <= High(Tokens) do
  begin
    case Next.Kind of
      itUnion:
        begin
          Check(not Expecting);
          AddPath;
          Expecting := True;
        end;
      itAt:
        begin
          Check(Expecting);
          NodeTest(Next, True);
          Expecting := False;
        end;
      itAttributeAxis, itChildAxis:
        begin
          Check(Expecting);
          Attribute := Tokens[T - 1].Kind = itAttributeAxis;
          Check(Next.Kind = itDoubleColon);
          NodeTest(Next, Attribute);
          Expecting := False;
        end;
      itAny, itNamespace, itName:
        begin
          Check(Expecting);
          NodeTest(Tokens[T - 1], False);
          Expecting := False;
        end;
      itPeriod:
        begin
          Check(Expecting);
          Expecting := False;
          { only the first '.' of a path is a step, and '//' may follow it }
          if StepCount = 0 then
          begin
            Inc(StepCount);
            if (T <= High(Tokens)) and (Tokens[T].Kind = itDoubleSlash) then
            begin
              Inc(T);
              Path.Descendant := True;
              Inc(StepCount);
              Expecting := True;
            end;
          end;
        end;
      itSlash:
        begin
          Check(not Expecting);
          Expecting := True;
        end;
    else
      { '//' elsewhere, '::' without an axis }
      Bad;
    end;
  end;
  Check(not Expecting);
  AddPath;
  for T := 0 to Integer(Length(Result)) - 1 do
    for J := 0 to Integer(Length(Result[T].Steps)) - 1 do
      if Result[T].Steps[J].IsAttribute then
      begin
        if not IsField and (J = High(Result[T].Steps)) then
          FailCheck(Doc.FileName, Node, 'c-selector-xpath', 'the selector ' + Esc(Expr) +
            ' is not valid; selector xpaths cannot contain attributes')
        else if IsField and (J < High(Result[T].Steps)) then
          FailCheck(Doc.FileName, Node, 'c-fields-xpaths', 'the field ' + Esc(Expr) + ' is not valid');
      end;
  { a selector step on the attribute axis before the last one: Xerces
    accepts it (it never matches); not supported here }
  if not IsField then
    for T := 0 to Integer(Length(Result)) - 1 do
      for J := 0 to Integer(Length(Result[T].Steps)) - 2 do
        if Result[T].Steps[J].IsAttribute then
          Unsupported(Doc, Node, 'the XPath expression "' + Esc(Expr) + '"');
end;

function TLoader.BuildIdentity(Doc: TSchemaDoc; Node: TLandrixXmlNode): TLandrixXmlXsdIdentityConstraint;
var
  C: TLandrixXmlXsdIdentityConstraint;
  Name, Value, Ns, LocalName: TLandrixXmlUtf8;
  Child: TLandrixXmlNode;
  Fields: TLandrixXmlXsdPathsArray;
  HasSelector: Boolean;
  Fixup: TKeyRefFixup;
begin
  if not AttrTrimmed(Node, 'name', Name) or (Name = '') then
    Fail(Doc, Node, 'an identity constraint without a name');
  C := TLandrixXmlXsdIdentityConstraint.Create;
  FSet.Own(C);
  C.Name := Name;
  C.NamespaceUri := Doc.TargetNamespace;
  C.SchemaFile := Doc.FileName;
  C.SchemaLine := Node.Line;
  if IsXs(Node, 'unique') then
    C.Kind := xikUnique
  else if IsXs(Node, 'key') then
    C.Kind := xikKey
  else
    C.Kind := xikKeyRef;
  if not FIdentity.Add(C.NamespaceUri, C.Name, C) then
    FailCheck(Doc.FileName, Node, 'sch-props-correct.2', 'duplicate identity constraint ' +
      QualifiedText(C.NamespaceUri, C.Name));
  Fields := nil;
  HasSelector := False;
  Child := Node.FirstChildElement;
  while Child <> nil do
  begin
    if IsXs(Child, 'selector') then
    begin
      if not Attr(Child, 'xpath', Value) then
        Fail(Doc, Child, 'a selector without xpath');
      C.Selector := ParsePaths(Doc, Child, Trimmed(Value), False);
      HasSelector := True;
    end
    else if IsXs(Child, 'field') then
    begin
      if not Attr(Child, 'xpath', Value) then
        Fail(Doc, Child, 'a field without xpath');
      SetLength(Fields, Length(Fields) + 1);
      Fields[High(Fields)] := ParsePaths(Doc, Child, Trimmed(Value), True);
    end
    else if not IsXs(Child, 'annotation') then
      Fail(Doc, Child, 'unexpected element "' + Esc(Child.NameUtf8) + '" in an identity constraint');
    Child := Child.NextSiblingElement;
  end;
  if not HasSelector or (Length(Fields) = 0) then
    Fail(Doc, Node, 'an identity constraint needs a selector and fields');
  C.Fields := Fields;
  if C.Kind = xikKeyRef then
  begin
    if not QNameAttr(Doc, Node, 'refer', Ns, LocalName) then
      Fail(Doc, Node, 'a keyref without refer');
    Fixup := TKeyRefFixup.Create;
    FFixups.Add(Fixup);
    Fixup.Constraint := C;
    Fixup.NamespaceUri := Ns;
    Fixup.Name := LocalName;
    Fixup.FileName := Doc.FileName;
    Fixup.Line := Node.Line;
    Fixup.Column := Node.Column;
  end;
  Result := C;
end;

{ --- everything ------------------------------------------------------------ }

{ a-props-correct.2 (reported with the code of the failed check, as
  Xerces reports it first) and a-props-correct.3 }
function TLoader.CheckAttributeValue(Doc: TSchemaDoc; Node: TLandrixXmlNode; Decl: TLandrixXmlXsdAttributeDecl;
  const Value: TLandrixXmlUtf8): TLandrixXmlXsdValue;
var
  Error: TLandrixXmlXsdError;
begin
  if not ValidTwice(Decl.SimpleType, Value, Node, Result, Error) then
    FailCheck(Doc.FileName, Node, Error.Code, 'the value ' + Esc(Value) + ' of attribute ' + Esc(Decl.Name) +
      ' is not valid for its type: ' + Error.Message);
  if Decl.SimpleType.IsIdType then
    FailCheck(Doc.FileName, Node, 'a-props-correct.3', 'attribute ' + Esc(Decl.Name) +
      ' has the type ID, so it cannot have a default or fixed value');
end;

{ the type of an element whose substitutionGroup head had no type yet
  when it was built (a head being built further up): that of the head }
procedure TLoader.ApplyHeadType(D: TLandrixXmlXsdElementDecl);
var
  H: TLandrixXmlXsdElementDecl;
begin
  if (D.SimpleType <> nil) or (D.ComplexType <> nil) then
    Exit;
  H := D.SubstitutionGroup;
  if H = nil then
  begin
    D.ComplexType := FSet.AnyType;
    Exit;
  end;
  ApplyHeadType(H);
  D.SimpleType := H.SimpleType;
  D.ComplexType := H.ComplexType;
end;

{ Xerces' typeDerivationOK of its substitution group handler: the type DS
  or DC is the type BS or BC or derived from it, and none of the methods
  of the derivation is in Blocking or the prohibited substitutions of a
  complex type on the way (the base included); otherwise, if the base is
  a union, derived so from one of its members (ViaUnion) }
function TLoader.SubstitutableType(DS: TLandrixXmlXsdSimpleType; DC: TLandrixXmlXsdComplexType;
  BS: TLandrixXmlXsdSimpleType; BC: TLandrixXmlXsdComplexType; Blocking: TLandrixXmlXsdDerivations;
  out ViaUnion: Boolean): Boolean;
var
  S, NS: TLandrixXmlXsdSimpleType;
  C, NC: TLandrixXmlXsdComplexType;
  Methods, Blocks: TLandrixXmlXsdDerivations;
  I: Integer;
  Inner: Boolean;
begin
  ViaUnion := False;
  S := DS;
  C := DC;
  Methods := [];
  Blocks := Blocking;
  while not ((S = BS) and (C = BC)) and (C <> FSet.AnyType) do
  begin
    NS := nil;
    NC := nil;
    if C <> nil then
    begin
      Include(Methods, C.Derivation);
      if C.BaseComplex <> nil then
        NC := C.BaseComplex
      else
        NS := C.BaseSimple;
    end
    else
    begin
      Include(Methods, xdRestriction);
      NS := S.Base;
    end;
    if (NS = nil) and (NC = nil) then
      NC := FSet.AnyType;
    S := NS;
    C := NC;
    if C <> nil then
      Blocks := Blocks + C.Block;
  end;
  if (S = BS) and (C = BC) then
    Result := Methods * Blocks = []
  else
  begin
    Result := False;
    if (BS <> nil) and (BS.Variety = xsvUnion) then
      for I := 0 to BS.MemberCount - 1 do
        if not Result and SubstitutableType(DS, DC, BS.Members[I], nil, Blocking, Inner) then
        begin
          Result := True;
          ViaUnion := True;
        end;
  end;
end;

function TLoader.GroupOf(Head: TLandrixXmlXsdElementDecl): TSubstitutionGroup;
begin
  Result := TSubstitutionGroup(FSubGroupMap.Find(Head.NamespaceUri, Head.Name));
end;

{ the substitution groups of all heads: every global element joins the
  group of each head on its chain it can substitute in documents (Xerces'
  substitutionGroupOK); it is a member (Xerces' getSubstitutionGroup) only
  if, in addition, the type of every element on the way derives from that
  of its own head without a union and without a blocked method
  (getDBMethods for each step), else an extra element }
procedure TLoader.BuildSubstitutionGroups;
var
  I, Steps: Integer;
  E, X, H: TLandrixXmlXsdElementDecl;
  Group: TSubstitutionGroup;
  ViaUnion, Direct: Boolean;
begin
  for I := 0 to Integer(FHeadTyped.Count) - 1 do
    ApplyHeadType(TLandrixXmlXsdElementDecl(FHeadTyped[I]));
  for I := 0 to Integer(FGlobalElements.Count) - 1 do
  begin
    E := TLandrixXmlXsdElementDecl(FGlobalElements[I]);
    X := E;
    H := E.SubstitutionGroup;
    Direct := True;
    Steps := 0;
    while (H <> nil) and (Steps <= Integer(FGlobalElements.Count)) do
    begin
      { the step from X to its head H }
      if Direct then
        Direct := SubstitutableType(X.SimpleType, X.ComplexType, H.SimpleType, H.ComplexType, [], ViaUnion) and
          not ViaUnion;
      if not (xdSubstitution in H.Block) and SubstitutableType(E.SimpleType, E.ComplexType, H.SimpleType,
        H.ComplexType, H.Block, ViaUnion) then
      begin
        Group := GroupOf(H);
        if Group = nil then
        begin
          Group := TSubstitutionGroup.Create;
          FSubGroups.Add(Group);
          FSubGroupMap.Add(H.NamespaceUri, H.Name, Group);
        end;
        if ViaUnion or not Direct then
          Group.Extra.Add(E)
        else
          Group.Members.Add(E);
      end;
      X := H;
      H := H.SubstitutionGroup;
      Inc(Steps);
    end;
  end;
end;

{ gives the element particles of global declarations in the content
  models their substitutes: the members (for Unique Particle Attribution
  and documents; only to the models that do not have them yet, as the
  checks can build further types) or the extra elements (for documents
  only, at the end) }
procedure TLoader.AddSubstitutes(Extra: Boolean);
var
  I, J, K, First: Integer;
  Model: TLandrixXmlXsdContentModel;
  Leaf: TLandrixXmlXsdParticle;
  Group: TSubstitutionGroup;
  List: TList;
  M: TLandrixXmlXsdElementDecl;
begin
  First := 0;
  if not Extra then
  begin
    First := FMembersAdded;
    FMembersAdded := Integer(FModels.Count);
  end;
  if FSubGroups.Count = 0 then
    Exit;
  for I := First to Integer(FModels.Count) - 1 do
  begin
    Model := TLandrixXmlXsdContentModel(FModels[I]);
    for J := 0 to Model.LeafCount - 1 do
    begin
      Leaf := Model.Leaves[J];
      if (Leaf.Kind = xpkElement) and TLandrixXmlXsdElementDecl(Leaf.Decl).Global then
      begin
        Group := GroupOf(TLandrixXmlXsdElementDecl(Leaf.Decl));
        if Group <> nil then
        begin
          if Extra then
            List := Group.Extra
          else
            List := Group.Members;
          for K := 0 to Integer(List.Count) - 1 do
          begin
            M := TLandrixXmlXsdElementDecl(List[K]);
            Leaf.AddSubstitute(M.NamespaceUri, M.Name, M);
          end;
        end;
      end;
    end;
  end;
end;

{ e-props-correct.4: the type of a substitution group member is derived
  from that of its head, without the derivations the head's final
  excludes }
procedure TLoader.CheckSubstitution(Check: TElementValueCheck);
var
  D, H: TLandrixXmlXsdElementDecl;
begin
  D := Check.Decl;
  H := D.SubstitutionGroup;
  if (H <> nil) and not FSet.TypeDerivationOk(D.SimpleType, D.ComplexType, H.SimpleType, H.ComplexType,
    H.Final) then
    FailCheck(Check.Doc.FileName, Check.Node, 'e-props-correct.4', 'the type of element ' + Esc(D.Name) +
      ' is not validly derived from the type of its substitution group head ' +
      QualifiedText(H.NamespaceUri, H.Name));
end;

{ e-props-correct.2, .4 and .5 in Xerces' order; Xerces never marks a
  complex type as having an ID content (containsTypeID is never set), so
  only simple types count }
procedure TLoader.CheckElementValue(Check: TElementValueCheck);
var
  D: TLandrixXmlXsdElementDecl;
  T: TLandrixXmlXsdSimpleType;
  Valid: Boolean;
  Canonical: TLandrixXmlXsdValue;
  Error: TLandrixXmlXsdError;
begin
  D := Check.Decl;
  if D.ValueConstraint = xvcNone then
  begin
    CheckSubstitution(Check);
    Exit;
  end;
  T := D.SimpleType;
  Valid := True;
  if T = nil then
  begin
    case D.ComplexType.ContentType of
      xctSimple:
        T := D.ComplexType.SimpleType;
      xctMixed:
        begin
          { the particle must be emptiable (structurally, as Xerces); the
            value is a string }
          if D.ComplexType.Model <> nil then
            Valid := Emptiable(D.ComplexType.Model.Root);
          T := LandrixXmlXsdBuiltinType('string');
        end;
    else
      Valid := False;
    end;
  end;
  if Valid then
    Valid := ValidTwice(T, D.ConstraintValue, Check.Node, Canonical, Error);
  if Valid then
    D.ConstraintActual := Canonical;
  if not Valid then
    FailCheck(Check.Doc.FileName, Check.Node, 'e-props-correct.2', 'the value ' + Esc(D.ConstraintValue) +
      ' of element ' + Esc(D.Name) + ' is not valid for its type');
  CheckSubstitution(Check);
  { Xerces deviation: stE072. A union with an ID member counts as ID }
  if (D.SimpleType <> nil) and D.SimpleType.IsIdType then
    FailCheck(Check.Doc.FileName, Check.Node, 'e-props-correct.5', 'element ' + Esc(D.Name) +
      ' has the type ID, so it cannot have a default or fixed value');
end;

{ cos-element-consistent: elements of the same name in one content model
  have the same type (the declarations of a type's particle, groups
  included, and the substitution groups of global ones; not the content
  of the elements) }
procedure TLoader.CheckElementsConsistent(Doc: TSchemaDoc; Node: TLandrixXmlNode; Particle: TLandrixXmlXsdParticle;
  Seen: TLandrixXmlXsdNameMap);
var
  I, J: Integer;
  D, Other: TLandrixXmlXsdElementDecl;
  Group: TSubstitutionGroup;
begin
  if Particle = nil then
    Exit;
  if Particle.Kind = xpkElement then
  begin
    Group := nil;
    if TLandrixXmlXsdElementDecl(Particle.Decl).Global then
      Group := GroupOf(TLandrixXmlXsdElementDecl(Particle.Decl));
    J := -1;
    while (J < 0) or ((Group <> nil) and (J < Integer(Group.Members.Count))) do
    begin
      if J < 0 then
        D := TLandrixXmlXsdElementDecl(Particle.Decl)
      else
        D := TLandrixXmlXsdElementDecl(Group.Members[J]);
      Other := TLandrixXmlXsdElementDecl(Seen.Find(D.NamespaceUri, D.Name));
      if Other = nil then
        Seen.Add(D.NamespaceUri, D.Name, D)
      else if (Other <> D) and ((Other.SimpleType <> D.SimpleType) or (Other.ComplexType <> D.ComplexType)) then
        FailCheck(Doc.FileName, Node, 'cos-element-consistent', 'the content model has elements ' +
          QualifiedText(D.NamespaceUri, D.Name) + ' with different types');
      Inc(J);
    end;
    Exit;
  end;
  for I := 0 to Particle.ChildCount - 1 do
    CheckElementsConsistent(Doc, Node, Particle.Children[I], Seen);
end;

{ --- particle restriction (Xerces' particleValidRestriction) ----------- }

{ True if the bounds Min1..Max1 lie within Min2..Max2 (unbounded:
  LandrixXmlXsdUnbounded) }
function OccursWithin(Min1, Max1, Min2, Max2: Int64): Boolean;
begin
  Result := (Min1 >= Min2) and ((Max2 = LandrixXmlXsdUnbounded) or
    ((Max1 <> LandrixXmlXsdUnbounded) and (Max1 <= Max2)));
end;

{ Xerces' isEmpty: a model group whose particles contain no element and
  no wildcard }
function IsEmptyParticle(P: TLandrixXmlXsdParticle): Boolean;
var
  I: Integer;
begin
  Result := False;
  if P.IsLeaf then
    Exit;
  for I := 0 to P.ChildCount - 1 do
    if not IsEmptyParticle(P.Children[I]) then
      Exit;
  Result := True;
end;

const
  { ranges are limited to it: above any bound a schema can give, and the
    product of two such values stays within Int64 }
  RangeCap = Int64(High(Integer)) + 1;

function CapRange(Value: Int64): Int64;
begin
  if Value > RangeCap then
    Result := RangeCap
  else
    Result := Value;
end;

{ Xerces' minEffectiveTotalRange }
function MinRange(P: TLandrixXmlXsdParticle): Int64;
var
  I: Integer;
  One: Int64;
begin
  if P.IsLeaf then
  begin
    Result := P.MinOccurs;
    Exit;
  end;
  Result := 0;
  for I := 0 to P.ChildCount - 1 do
  begin
    One := MinRange(P.Children[I]);
    if P.Kind = xpkChoice then
    begin
      if (I = 0) or (One < Result) then
        Result := One;
    end
    else
      Result := CapRange(Result + One);
  end;
  Result := CapRange(Result * P.MinOccurs);
end;

{ Xerces' maxEffectiveTotalRange (LandrixXmlXsdUnbounded for no upper
  bound) }
function MaxRange(P: TLandrixXmlXsdParticle): Int64;
var
  I: Integer;
  One, Group: Int64;
begin
  if P.IsLeaf then
  begin
    Result := P.MaxOccurs;
    Exit;
  end;
  Result := LandrixXmlXsdUnbounded;
  Group := 0;
  for I := 0 to P.ChildCount - 1 do
  begin
    One := MaxRange(P.Children[I]);
    if One = LandrixXmlXsdUnbounded then
      Exit;
    if P.Kind = xpkChoice then
    begin
      if One > Group then
        Group := One;
    end
    else
      Group := CapRange(Group + One);
  end;
  if P.MaxOccurs <> LandrixXmlXsdUnbounded then
    Result := CapRange(Group * P.MaxOccurs)
  else if Group = 0 then
    Result := 0;
end;

{ Xerces' getNonUnaryGroup: a group occurring once with one particle
  stands for that particle }
function NonUnaryGroup(P: TLandrixXmlXsdParticle): TLandrixXmlXsdParticle;
begin
  Result := P;
  while not Result.IsLeaf and (Result.MinOccurs = 1) and (Result.MaxOccurs = 1) and (Result.ChildCount = 1) do
    Result := Result.Children[0];
end;

{ Xerces' gatherChildren: a group occurring once of the same kind as its
  parent is replaced by its particles, an empty one occurring once is
  dropped }
procedure GatherChildren(ParentKind: TLandrixXmlXsdParticleKind; P: TLandrixXmlXsdParticle; List: TList);
var
  I: Integer;
begin
  if P.IsLeaf or (P.MinOccurs <> 1) or (P.MaxOccurs <> 1) then
    List.Add(P)
  else if P.Kind = ParentKind then
  begin
    for I := 0 to P.ChildCount - 1 do
      GatherChildren(P.Kind, P.Children[I], List);
  end
  else if not IsEmptyParticle(P) then
    List.Add(P);
end;

{ Xerces' removePointlessChildren: the particles of the group P (not
  owned) }
function PointlessChildrenRemoved(P: TLandrixXmlXsdParticle): TList;
var
  I: Integer;
begin
  Result := TList.Create;
  for I := 0 to P.ChildCount - 1 do
    GatherChildren(P.Kind, P.Children[I], Result);
end;

{ the simple type of an element's value: its simple type or the simple
  content of its complex type; nil for other content }
function ElementValueType(E: TLandrixXmlXsdElementDecl): TLandrixXmlXsdSimpleType;
begin
  Result := E.SimpleType;
  if (Result = nil) and (E.ComplexType <> nil) and (E.ComplexType.ContentType = xctSimple) then
    Result := E.ComplexType.SimpleType;
end;

{ as Xerces: the actual values (each with its own type) if the derived
  element has a simple value, the strings otherwise; a base with mixed
  content has string values }
function SameElementValue(D, B: TLandrixXmlXsdElementDecl): Boolean;
begin
  if ElementValueType(D) = nil then
  begin
    Result := D.ConstraintValue = B.ConstraintValue;
    Exit;
  end;
  { the actual values the loader stored, each validated with its own
    type (string for mixed content) }
  Result := SameActualValue(B.ConstraintActual, D.ConstraintActual);
end;

{ the particle of Parent's model group child, an empty one as nil, and
  for mixed content without a particle an empty sequence (Xerces) }
function TLoader.OwnParticle(Doc: TSchemaDoc; Parent: TLandrixXmlNode; Mixed: Boolean): TLandrixXmlXsdParticle;
begin
  Result := ParticleOfChildren(Doc, Parent);
  if (Result <> nil) and IsEmptyCompositor(Parent) then
  begin
    Result.Free;
    Result := nil;
  end;
  if (Result = nil) and Mixed then
    Result := TLandrixXmlXsdParticle.CreateGroup(xpkSequence, 1, 1);
end;

{ True if the model group child of Parent is an all group (also through
  a group reference); an empty one does not count (Xerces drops it) }
function TLoader.OwnIsAll(Doc: TSchemaDoc; Parent: TLandrixXmlNode): Boolean;
var
  Own: TLandrixXmlXsdParticle;
begin
  Own := ParticleOfChildren(Doc, Parent);
  Result := (Own <> nil) and (Own.Kind = xpkAll) and not IsEmptyCompositor(Parent);
  Own.Free;
end;

{ Xerces' particle of a complex type, built afresh: as EffectiveParticle,
  but mixed content without a particle has an empty sequence, which an
  extension also puts in front of its own particle }
function TLoader.TypeParticle(Doc: TSchemaDoc; TypeNode: TLandrixXmlNode): TLandrixXmlXsdParticle;
var
  Child, Derivation: TLandrixXmlNode;
  Own, BaseParticle: TLandrixXmlXsdParticle;
  Ns, LocalName, Value: TLandrixXmlUtf8;
  BasePending, Saved: TPending;
  Mixed: Boolean;
begin
  Result := nil;
  Child := TypeNode.FirstChildElement;
  while IsXs(Child, 'annotation') do
    Child := Child.NextSiblingElement;
  if IsXs(Child, 'simpleContent') then
    Exit;
  Mixed := BoolAttr(TypeNode, 'mixed');
  if not IsXs(Child, 'complexContent') then
  begin
    Result := OwnParticle(Doc, TypeNode, Mixed);
    Exit;
  end;
  if Attr(Child, 'mixed', Value) then
    Mixed := BoolAttr(Child, 'mixed');
  Derivation := Child.FirstChildElement;
  while IsXs(Derivation, 'annotation') do
    Derivation := Derivation.NextSiblingElement;
  BasePending := nil;
  if IsXs(Derivation, 'extension') then
  begin
    QNameAttr(Doc, Derivation, 'base', Ns, LocalName);
    BasePending := ComplexPending(Ns, LocalName, TypeNode);
  end;
  if IsXs(Derivation, 'extension') and (Ns = LandrixXmlXsdNamespace) and (LocalName = 'anyType') then
    BaseParticle := AnyTypeParticle(FSet.AnyType)
  else if BasePending = nil then
  begin
    Result := OwnParticle(Doc, Derivation, Mixed);
    Exit;
  end
  else
  begin
    Saved := FCurrent;
    FCurrent := BasePending;
    try
      BaseParticle := TypeParticle(BasePending.Doc, BasePending.Node);
    finally
      FCurrent := Saved;
    end;
  end;
  try
    Own := OwnParticle(Doc, Derivation, Mixed);
  except
    BaseParticle.Free;
    raise;
  end;
  if Own = nil then
    Result := BaseParticle
  else if BaseParticle = nil then
    Result := Own
  else
  begin
    Result := TLandrixXmlXsdParticle.CreateGroup(xpkSequence, 1, 1);
    Result.Add(BaseParticle);
    Result.Add(Own);
  end;
end;


{ Xerces' checkTypeDerivationOk for the types of two element
  declarations, without extension, list and union }
function TLoader.ElementTypeDerivationOk(D, B: TLandrixXmlXsdElementDecl): Boolean;
begin
  Result := FSet.TypeDerivationOk(D.SimpleType, D.ComplexType, B.SimpleType, B.ComplexType,
    [xdExtension, xdList, xdUnion]);
end;

{ Xerces' checkNameAndTypeOK for two element particles.
  Xerces deviation, not in the test suite: the identity constraints of
  the derived element are not checked to be a subset of the base
  element's (rcase-NameAndTypeOK.5), as in Xerces }
function TLoader.NameAndTypeOk(D, B: TLandrixXmlXsdParticle; out Code: string): Boolean;
var
  DE, BE: TLandrixXmlXsdElementDecl;
begin
  Result := False;
  DE := TLandrixXmlXsdElementDecl(D.Decl);
  BE := TLandrixXmlXsdElementDecl(B.Decl);
  if (DE.Name <> BE.Name) or (DE.NamespaceUri <> BE.NamespaceUri) then
    Code := 'rcase-NameAndTypeOK.1'
  else if DE.Nillable and not BE.Nillable then
    Code := 'rcase-NameAndTypeOK.2'
  else if not OccursWithin(D.MinOccurs, D.MaxOccurs, B.MinOccurs, B.MaxOccurs) then
    Code := 'rcase-NameAndTypeOK.3'
  else if (BE.ValueConstraint = xvcFixed) and (DE.ValueConstraint <> xvcFixed) then
    Code := 'rcase-NameAndTypeOK.4.a'
  else if (BE.ValueConstraint = xvcFixed) and not SameElementValue(DE, BE) then
    Code := 'rcase-NameAndTypeOK.4.b'
  else if not (BE.Block <= DE.Block) then
    Code := 'rcase-NameAndTypeOK.6'
  else if not ElementTypeDerivationOk(DE, BE) then
    Code := 'rcase-NameAndTypeOK.7'
  else
    Result := True;
end;

{ Xerces' checkRecurse: the particles in order, each restricting the
  next particle of the base it can; the base particles skipped and left
  over must be emptiable }
function TLoader.RecurseOk(DChildren, BChildren: TList; DMin, DMax, BMin, BMax: Int64; DSub, BSub: Boolean;
  out Code: string): Boolean;
var
  I, J, Current: Integer;
  Sub: string;
  B: TLandrixXmlXsdParticle;
  Expanded: Boolean;
begin
  Result := False;
  if not OccursWithin(DMin, DMax, BMin, BMax) then
  begin
    Code := 'rcase-Recurse.1';
    Exit;
  end;
  Code := 'rcase-Recurse.2';
  Current := 0;
  for I := 0 to Integer(DChildren.Count) - 1 do
  begin
    J := Current;
    while J < Integer(BChildren.Count) do
    begin
      B := TLandrixXmlXsdParticle(BChildren[J]);
      Inc(Current);
      if ParticleRestrictsSub(TLandrixXmlXsdParticle(DChildren[I]), B, True, DSub, BSub, Sub, Expanded) then
        Break;
      if not Emptiable(B) then
        Exit;
      Inc(J);
    end;
    if J >= Integer(BChildren.Count) then
      Exit;
  end;
  for J := Current to Integer(BChildren.Count) - 1 do
    if not Emptiable(TLandrixXmlXsdParticle(BChildren[J])) then
      Exit;
  Code := '';
  Result := True;
end;

{ Xerces' checkRecurseLax: the particles in order, each restricting one
  of the next particles of the base; a base particle that was expanded
  into its substitution group can take the next particle too }
function TLoader.RecurseLaxOk(DChildren, BChildren: TList; DMin, DMax, BMin, BMax: Int64; DSub, BSub: Boolean;
  out Code: string): Boolean;
var
  I, J, Current: Integer;
  Sub: string;
  Expanded: Boolean;
begin
  Result := False;
  if not OccursWithin(DMin, DMax, BMin, BMax) then
  begin
    Code := 'rcase-RecurseLax.1';
    Exit;
  end;
  Code := 'rcase-RecurseLax.2';
  Current := 0;
  for I := 0 to Integer(DChildren.Count) - 1 do
  begin
    J := Current;
    while J < Integer(BChildren.Count) do
    begin
      Inc(Current);
      if ParticleRestrictsSub(TLandrixXmlXsdParticle(DChildren[I]), TLandrixXmlXsdParticle(BChildren[J]), True,
        DSub, BSub, Sub, Expanded) then
      begin
        if Expanded then
          Dec(Current);
        Break;
      end;
      Inc(J);
    end;
    if J >= Integer(BChildren.Count) then
      Exit;
  end;
  Code := '';
  Result := True;
end;

{ Xerces' checkMapAndSum: a sequence restricting a choice, each particle
  restricting one of the choice }
function TLoader.MapAndSumOk(DChildren, BChildren: TList; DMin, DMax, BMin, BMax: Int64; DSub, BSub: Boolean;
  out Code: string): Boolean;
var
  I, J: Integer;
  Sub: string;
  Found, Expanded: Boolean;
begin
  Result := False;
  if not OccursWithin(DMin, DMax, BMin, BMax) then
  begin
    Code := 'rcase-MapAndSum.2';
    Exit;
  end;
  for I := 0 to Integer(DChildren.Count) - 1 do
  begin
    Found := False;
    for J := 0 to Integer(BChildren.Count) - 1 do
      if not Found and ParticleRestrictsSub(TLandrixXmlXsdParticle(DChildren[I]),
        TLandrixXmlXsdParticle(BChildren[J]), True, DSub, BSub, Sub, Expanded) then
        Found := True;
    if not Found then
    begin
      Code := 'rcase-MapAndSum.1';
      Exit;
    end;
  end;
  Code := '';
  Result := True;
end;

{ Xerces' checkNSRecurseCheckCardinality: a model group restricting the
  wildcard particle W; the particles are checked without the occurrence
  ranges of the wildcard }
function TLoader.NSRecurseCheckCardinalityOk(DChildren: TList; DMin, DMax: Int64; W: TLandrixXmlXsdParticle;
  CheckWildcardOccurs, DSub: Boolean; out Code: string): Boolean;
var
  I: Integer;
  Sub: string;
  Expanded: Boolean;
begin
  Result := False;
  if CheckWildcardOccurs and not OccursWithin(DMin, DMax, W.MinOccurs, W.MaxOccurs) then
  begin
    Code := 'rcase-NSRecurseCheckCardinality.2';
    Exit;
  end;
  for I := 0 to Integer(DChildren.Count) - 1 do
    if not ParticleRestrictsSub(TLandrixXmlXsdParticle(DChildren[I]), W, False, DSub, False, Sub, Expanded) then
    begin
      Code := 'rcase-NSRecurseCheckCardinality.1';
      Exit;
    end;
  Code := '';
  Result := True;
end;

{ Xerces' checkRecurseUnordered: a sequence restricting an all group,
  each particle restricting a base particle that no earlier one took
  (one already taken is skipped, as Xerces swallows that error); the
  base particles left over must be emptiable }
function TLoader.RecurseUnorderedOk(DChildren, BChildren: TList; DMin, DMax, BMin, BMax: Int64;
  DSub, BSub: Boolean; out Code: string): Boolean;
var
  I, J: Integer;
  Sub: string;
  Found: array of Boolean;
  Matched, Expanded: Boolean;
begin
  Result := False;
  if not OccursWithin(DMin, DMax, BMin, BMax) then
  begin
    Code := 'rcase-RecurseUnordered.1';
    Exit;
  end;
  Code := 'rcase-RecurseUnordered.2';
  Found := nil;
  SetLength(Found, Integer(BChildren.Count));
  for J := 0 to Integer(BChildren.Count) - 1 do
    Found[J] := False;
  for I := 0 to Integer(DChildren.Count) - 1 do
  begin
    Matched := False;
    J := 0;
    while not Matched and (J < Integer(BChildren.Count)) do
    begin
      if ParticleRestrictsSub(TLandrixXmlXsdParticle(DChildren[I]), TLandrixXmlXsdParticle(BChildren[J]), True,
        DSub, BSub, Sub, Expanded) then
      begin
        if not Found[J] then
        begin
          Found[J] := True;
          Matched := True;
        end;
      end;
      Inc(J);
    end;
    if not Matched then
      Exit;
  end;
  for J := 0 to Integer(BChildren.Count) - 1 do
    if not Found[J] and not Emptiable(TLandrixXmlXsdParticle(BChildren[J])) then
      Exit;
  Code := '';
  Result := True;
end;

{ Xerces' particleValidRestriction: True if D is a valid restriction of
  B, else Code is the constraint Xerces reports }
function TLoader.ParticleRestricts(D, B: TLandrixXmlXsdParticle; CheckWildcardOccurs: Boolean;
  out Code: string): Boolean;
var
  Expanded: Boolean;
begin
  Result := ParticleRestrictsSub(D, B, CheckWildcardOccurs, True, True, Code, Expanded);
end;

{ the UTF-16 code units of the character at Index of the UTF-8 string S,
  the first in the upper half, as one number (a character above U+FFFF
  as its surrogate pair) }
function Utf16Key(const S: TLandrixXmlUtf8; Index: Integer): Int64;
var
  B, Count, K: Integer;
  Cp: Int64;
begin
  B := Ord(S[Index]);
  if B < $80 then
  begin
    Cp := B;
    Count := 0;
  end
  else if B < $E0 then
  begin
    Cp := B and $1F;
    Count := 1;
  end
  else if B < $F0 then
  begin
    Cp := B and $0F;
    Count := 2;
  end
  else
  begin
    Cp := B and $07;
    Count := 3;
  end;
  for K := 1 to Count do
    if Index + K <= Integer(Length(S)) then
      Cp := (Cp shl 6) or (Ord(S[Index + K]) and $3F);
  if Cp < $10000 then
    Result := Cp shl 16
  else
    Result := (($D800 + ((Cp - $10000) shr 10)) shl 16) or ($DC00 + ((Cp - $10000) and $3FF));
end;

{ A before B in the order of Java's String.compareTo (UTF-16 code units),
  which differs from the order of the UTF-8 bytes between characters
  above U+FFFF and those from U+E000 to U+FFFF }
function Utf16Before(const A, B: TLandrixXmlUtf8): Boolean;
var
  I, N: Integer;
begin
  N := Integer(Length(A));
  if Integer(Length(B)) < N then
    N := Integer(Length(B));
  I := 1;
  while (I <= N) and (A[I] = B[I]) do
    Inc(I);
  if I > N then
    Result := Integer(Length(A)) < Integer(Length(B))
  else
  begin
    { back to the first byte of the character that differs }
    while (I > 1) and ((Ord(A[I]) and $C0) = $80) do
      Dec(I);
    Result := Utf16Key(A, I) < Utf16Key(B, I);
  end;
end;

{ ascending by namespace, then by local name (Xerces'
  ELEMENT_PARTICLE_COMPARATOR) }
function ElementDeclBefore(A, B: TLandrixXmlXsdElementDecl): Boolean;
begin
  if A.NamespaceUri <> B.NamespaceUri then
    Result := Utf16Before(A.NamespaceUri, B.NamespaceUri)
  else
    Result := Utf16Before(A.Name, B.Name);
end;

{ Xerces treats an element particle of a global declaration with a
  non-empty substitution group as a choice of the members and the head,
  each once, sorted by name: the particles of that choice (owned by the
  list), nil if P is not expanded (Sub is False once the particle was
  expanded at this level, as Xerces drops its handler) }
function TLoader.ExpandedChildren(P: TLandrixXmlXsdParticle; Sub: Boolean): TList;
var
  Head, E: TLandrixXmlXsdElementDecl;
  Group: TSubstitutionGroup;
  Decls: TList;
  I, J: Integer;
begin
  Result := nil;
  if not Sub or (P.Kind <> xpkElement) then
    Exit;
  Head := TLandrixXmlXsdElementDecl(P.Decl);
  if not Head.Global then
    Exit;
  Group := GroupOf(Head);
  if (Group = nil) or (Group.Members.Count = 0) then
    Exit;
  Decls := TList.Create;
  try
    { the members, then the head, sorted (insertion sort, stable) }
    for I := 0 to Integer(Group.Members.Count) do
    begin
      if I < Integer(Group.Members.Count) then
        E := TLandrixXmlXsdElementDecl(Group.Members[I])
      else
        E := Head;
      J := Integer(Decls.Count);
      Decls.Add(E);
      while (J > 0) and ElementDeclBefore(E, TLandrixXmlXsdElementDecl(Decls[J - 1])) do
      begin
        Decls[J] := Decls[J - 1];
        Decls[J - 1] := E;
        Dec(J);
      end;
    end;
    Result := TObjectList.Create(True);
    for I := 0 to Integer(Decls.Count) - 1 do
    begin
      E := TLandrixXmlXsdElementDecl(Decls[I]);
      Result.Add(TLandrixXmlXsdParticle.CreateElement(E.NamespaceUri, E.Name, E, 1, 1));
    end;
  finally
    Decls.Free;
  end;
end;

{ particleValidRestriction with Xerces' substitution group handlers: DSub
  and BSub are False once a particle on that side was expanded into its
  substitution group; BExpanded tells whether B was }
function TLoader.ParticleRestrictsSub(D, B: TLandrixXmlXsdParticle; CheckWildcardOccurs, DSub, BSub: Boolean;
  out Code: string; out BExpanded: Boolean): Boolean;
var
  DChildren, BChildren, Single: TList;
  DW, BW: TLandrixXmlXsdWildcard;
  Count, DMin, DMax, BMin, BMax, DMinRange, DMaxRange: Int64;
  DKind, BKind: TLandrixXmlXsdParticleKind;
begin
  Result := False;
  Code := '';
  BExpanded := False;
  if IsEmptyParticle(D) and not Emptiable(B) then
  begin
    Code := 'cos-particle-restrict.a';
    Exit;
  end;
  if not IsEmptyParticle(D) and IsEmptyParticle(B) then
  begin
    Code := 'cos-particle-restrict.b';
    Exit;
  end;
  D := NonUnaryGroup(D);
  B := NonUnaryGroup(B);
  DChildren := nil;
  BChildren := nil;
  Single := nil;
  try
    DKind := D.Kind;
    BKind := B.Kind;
    DMin := D.MinOccurs;
    DMax := D.MaxOccurs;
    BMin := B.MinOccurs;
    BMax := B.MaxOccurs;
    if not D.IsLeaf then
    begin
      DChildren := PointlessChildrenRemoved(D);
      DMinRange := MinRange(D);
      DMaxRange := MaxRange(D);
    end
    else
    begin
      DChildren := ExpandedChildren(D, DSub);
      DMinRange := DMin;
      DMaxRange := DMax;
      if DChildren <> nil then
      begin
        DKind := xpkChoice;
        DSub := False;
      end;
    end;
    if not B.IsLeaf then
      BChildren := PointlessChildrenRemoved(B)
    else
    begin
      BChildren := ExpandedChildren(B, BSub);
      if BChildren <> nil then
      begin
        BKind := xpkChoice;
        BSub := False;
        BExpanded := True;
      end;
    end;
    case DKind of
      xpkElement:
        case BKind of
          xpkElement:
            Result := NameAndTypeOk(D, B, Code);
          xpkWildcard:
            begin
              if CheckWildcardOccurs and not OccursWithin(DMin, DMax, BMin, BMax) then
                Code := 'rcase-NSCompat.2'
              else if not TLandrixXmlXsdWildcard(B.Decl).Allows(D.NamespaceUri) then
                Code := 'rcase-NSCompat.1'
              else
                Result := True;
            end;
        else
          { the element as if it were in a group of the base's kind.
            Xerces deviation: particlesZ001. An element repeated without
            bound does not restrict a repeated choice whose element
            occurs once (XML Schema 1.1 allows it) }
          Single := TList.Create;
          Single.Add(D);
          if BKind = xpkChoice then
            Result := RecurseLaxOk(Single, BChildren, 1, 1, BMin, BMax, DSub, BSub, Code)
          else
            Result := RecurseOk(Single, BChildren, 1, 1, BMin, BMax, DSub, BSub, Code);
        end;
      xpkWildcard:
        if BKind <> xpkWildcard then
          Code := 'cos-particle-restrict.2'
        else
        begin
          DW := TLandrixXmlXsdWildcard(D.Decl);
          BW := TLandrixXmlXsdWildcard(B.Decl);
          { Xerces deviation: particlesHa080, particlesHa084. The
            occurrence range is compared also for a wildcard in a group
            restricting a wildcard, where the group's range counts }
          if not OccursWithin(DMin, DMax, BMin, BMax) then
            Code := 'rcase-NSSubset.2'
          else if not WildcardSubset(DW, BW) then
            Code := 'rcase-NSSubset.1'
          else if WeakerProcessContents(DW, BW) then
            Code := 'rcase-NSSubset.3'
          else
            Result := True;
        end;
      xpkChoice:
        case BKind of
          xpkWildcard:
            Result := NSRecurseCheckCardinalityOk(DChildren, DMinRange, DMaxRange, B, CheckWildcardOccurs, DSub,
              Code);
          xpkChoice:
            Result := RecurseLaxOk(DChildren, BChildren, DMin, DMax, BMin, BMax, DSub, BSub, Code);
        else
          Code := 'cos-particle-restrict.2';
        end;
      { Xerces deviation: mgE014. A sequence whose particles all have
        maxOccurs 0 stays an empty sequence, which cannot restrict an
        element }
      xpkSequence:
        case BKind of
          xpkWildcard:
            Result := NSRecurseCheckCardinalityOk(DChildren, DMinRange, DMaxRange, B, CheckWildcardOccurs, DSub,
              Code);
          xpkSequence:
            Result := RecurseOk(DChildren, BChildren, DMin, DMax, BMin, BMax, DSub, BSub, Code);
          xpkAll:
            Result := RecurseUnorderedOk(DChildren, BChildren, DMin, DMax, BMin, BMax, DSub, BSub, Code);
          xpkChoice:
            begin
              Count := DChildren.Count;
              if DMax = LandrixXmlXsdUnbounded then
                Result := MapAndSumOk(DChildren, BChildren, DMin * Count, LandrixXmlXsdUnbounded, BMin, BMax,
                  DSub, BSub, Code)
              else
                Result := MapAndSumOk(DChildren, BChildren, DMin * Count, DMax * Count, BMin, BMax, DSub, BSub,
                  Code);
            end;
        else
          Code := 'cos-particle-restrict.2';
        end;
      xpkAll:
        case BKind of
          xpkWildcard:
            Result := NSRecurseCheckCardinalityOk(DChildren, DMinRange, DMaxRange, B, CheckWildcardOccurs, DSub,
              Code);
          xpkAll:
            Result := RecurseOk(DChildren, BChildren, DMin, DMax, BMin, BMax, DSub, BSub, Code);
        else
          Code := 'cos-particle-restrict.2';
        end;
    end;
  finally
    Single.Free;
    DChildren.Free;
    BChildren.Free;
  end;
end;

{ the checks of a complex type's content in the order of Xerces'
  fullSchemaChecking }
procedure TLoader.CheckType(Check: TTypeCheck);
var
  Saved: TPending;
  Seen: TLandrixXmlXsdNameMap;
  First, Second, Derived, Base: TLandrixXmlXsdParticle;
  Code: string;
begin
  AddSubstitutes(False);
  Saved := FCurrent;
  FCurrent := Check.Current;
  Derived := nil;
  Base := nil;
  try
    if Check.CheckModel then
    begin
      Seen := TLandrixXmlXsdNameMap.Create;
      try
        CheckElementsConsistent(Check.Doc, Check.Node, Check.T.Model.Root, Seen);
      finally
        Seen.Free;
      end;
    end;
    if Check.BasePending <> nil then
    begin
      Derived := TypeParticle(Check.Doc, Check.Node);
      FCurrent := Check.BasePending;
      Base := TypeParticle(Check.BasePending.Doc, Check.BasePending.Node);
      FCurrent := Check.Current;
      { Xerces deviation: particlesZ039. Empty content compares only the
        particles, so it also restricts a base with simple content }
      if Derived = nil then
      begin
        if not Emptiable(Base) then
          FailCheck(Check.Doc.FileName, Check.Node, 'derivation-ok-restriction.5.3.2', 'the content of ' +
            Esc(Check.T.DisplayName) + ' is empty, but that of its base ' + Esc(Check.BasePending.Name) +
            ' is not emptiable');
      end
      else if Base = nil then
        FailCheck(Check.Doc.FileName, Check.Node, 'derivation-ok-restriction.5.4.2', 'the content of ' +
          Esc(Check.T.DisplayName) + ' has particles, but that of its base ' + Esc(Check.BasePending.Name) +
          ' is empty')
      else if not ParticleRestricts(Derived, Base, True, Code) then
        FailCheck(Check.Doc.FileName, Check.Node, Code, 'the content of ' + Esc(Check.T.DisplayName) +
          ' is not a valid restriction of the content of its base ' + Esc(Check.BasePending.Name));
    end;
    if Check.CheckModel and Check.T.Model.FindAmbiguity(First, Second) then
      FailCheck(Check.Doc.FileName, Check.Node, 'cos-nonambig', Esc(First.Display) + ' and ' +
        Esc(Second.Display) + ' make the content model ambiguous (Unique Particle ' +
        'Attribution)');
  finally
    Derived.Free;
    Base.Free;
    FCurrent := Saved;
  end;
end;

{ src-redefine.6.2.2: a group redefined without a reference to itself
  must restrict the original (Xerces reports the code of the failed
  restriction rule first) }
procedure TLoader.CheckGroupRestriction(P: TPending);
var
  Saved: TPending;
  Derived, Base: TLandrixXmlXsdParticle;
  Code: string;
begin
  Saved := FCurrent;
  Derived := nil;
  Base := nil;
  try
    FCurrent := P;
    Derived := ParticleOfChildren(P.Doc, P.Node);
    FCurrent := P.Original;
    Base := ParticleOfChildren(P.Original.Doc, P.Original.Node);
    FCurrent := Saved;
    Code := '';
    if Base = nil then
    begin
      if Derived <> nil then
        Code := 'src-redefine.6.2.2';
    end
    else if Derived = nil then
    begin
      if not Emptiable(Base) then
        Code := 'src-redefine.6.2.2';
    end
    else
      ParticleRestricts(Derived, Base, True, Code);
    if Code <> '' then
      FailCheck(P.Doc.FileName, P.Node, Code, 'the redefinition of the group ' +
        QualifiedText(P.NamespaceUri, P.Name) + ' is not a valid restriction of the original');
  finally
    Derived.Free;
    Base.Free;
    FCurrent := Saved;
  end;
end;

procedure TLoader.ResolveAll;
var
  I: Integer;
  P, Saved: TPending;
  Particle: TLandrixXmlXsdParticle;
  Items: TObjectList;
  Wildcard: TLandrixXmlXsdWildcard;
  Fixup: TKeyRefFixup;
  Refer: TLandrixXmlXsdIdentityConstraint;
begin
  { build every declaration, also unused ones, so that unsupported
    constructs are reported wherever they are }
  I := 0;
  while I < FPendings.Count do
  begin
    P := TPending(FPendings[I]);
    case P.Kind of
      pkElement:
        ResolveElement(P);
      pkAttribute:
        ResolveAttribute(P);
      pkComplexType:
        ResolveComplexType(P, True);
      pkSimpleType:
        ResolveSimpleType(P);
      pkGroup:
        begin
          Saved := FCurrent;
          FCurrent := P;
          try
            Particle := EffectiveParticle(P.Doc, P.Node);
            Particle.Free;
          finally
            FCurrent := Saved;
          end;
        end;
      pkAttributeGroup:
        begin
          Items := TObjectList.Create(True);
          Saved := FCurrent;
          FCurrent := P;
          try
            Wildcard := nil;
            CollectOwnAttributes(P.Doc, P.Node, Items, Wildcard, True);
            CheckGroupIds(P, Items);
            if (P.Original <> nil) and
              (CountSelfReferences(P.Doc, P.Node, 'attributeGroup', P.Name) = 0) then
              CheckAttributeGroupRestriction(P, Items, Wildcard);
          finally
            FCurrent := Saved;
            Items.Free;
          end;
        end;
      pkNotation:
        ResolveNotation(P);
    end;
    Inc(I);
  end;
  BuildSubstitutionGroups;
  AddSubstitutes(False);
  for I := 0 to Integer(FValueChecks.Count) - 1 do
    CheckElementValue(TElementValueCheck(FValueChecks[I]));
  for I := 0 to Integer(FFixups.Count) - 1 do
  begin
    Fixup := TKeyRefFixup(FFixups[I]);
    Refer := TLandrixXmlXsdIdentityConstraint(FIdentity.Find(Fixup.NamespaceUri, Fixup.Name));
    if (Refer = nil) or (Refer.Kind = xikKeyRef) then
      raise ELandrixXmlXsdSchemaError.CreateSchema('src-resolve', 'XML Schema: the keyref ' +
        QualifiedText(Fixup.Constraint.NamespaceUri, Fixup.Constraint.Name) + ' refers to no key ' +
        QualifiedText(Fixup.NamespaceUri, Fixup.Name) + ' in ' + Fixup.FileName, Fixup.FileName, Fixup.Line, Fixup.Column);
    if Length(Refer.Fields) <> Length(Fixup.Constraint.Fields) then
      raise ELandrixXmlXsdSchemaError.CreateSchema('c-props-correct.2', 'XML Schema: the keyref ' +
        QualifiedText(Fixup.Constraint.NamespaceUri, Fixup.Constraint.Name) +
        ' has another number of fields than its key in ' + Fixup.FileName, Fixup.FileName, Fixup.Line, Fixup.Column);
    Fixup.Constraint.Refer := Refer;
  end;
  { as Xerces' fullSchemaChecking: groups redefined without a reference
    to themselves restrict the original, then the content models }
  for I := 0 to Integer(FPendings.Count) - 1 do
  begin
    P := TPending(FPendings[I]);
    if (P.Kind = pkGroup) and (P.Original <> nil) and
      (CountSelfReferences(P.Doc, P.Node, 'group', P.Name) = 0) then
      CheckGroupRestriction(P);
  end;
  I := 0;
  while I < FTypeChecks.Count do
  begin
    CheckType(TTypeCheck(FTypeChecks[I]));
    Inc(I);
  end;
  AddSubstitutes(False);
  AddSubstitutes(True);
end;

{ ---------------------------------------------------------------------- }

function LandrixXmlXsdLoadSchema(const FileName: string;
  Resolver: TLandrixXmlXsdResolver): TLandrixXmlXsdSchemaSet;
var
  Loader: TLoader;
  Own: TLandrixXmlXsdResolver;
begin
  Own := nil;
  if Resolver = nil then
  begin
    Own := TLandrixXmlXsdResolver.Create;
    Resolver := Own;
  end;
  Loader := TLoader.Create(Resolver);
  try
    Result := Loader.Load(FileName);
  finally
    Loader.Free;
    Own.Free;
  end;
end;

function LandrixXmlXsdLoadSchemaFromUtf8(const Text: TLandrixXmlUtf8; const Name: string;
  Resolver: TLandrixXmlXsdResolver): TLandrixXmlXsdSchemaSet;
var
  Own: TLandrixXmlXsdResolver;
begin
  Own := nil;
  if Resolver = nil then
  begin
    Own := TLandrixXmlXsdResolver.Create;
    Resolver := Own;
  end;
  try
    Resolver.AddUtf8(Name, Text);
    Result := LandrixXmlXsdLoadSchema(Name, Resolver);
  finally
    Own.Free;
  end;
end;

function LandrixXmlXsdLoadSchemaFromStream(Stream: TStream; const Name: string;
  Resolver: TLandrixXmlXsdResolver): TLandrixXmlXsdSchemaSet;
var
  Own: TLandrixXmlXsdResolver;
begin
  Own := nil;
  if Resolver = nil then
  begin
    Own := TLandrixXmlXsdResolver.Create;
    Resolver := Own;
  end;
  try
    Resolver.AddStream(Name, Stream);
    Result := LandrixXmlXsdLoadSchema(Name, Resolver);
  finally
    Own.Free;
  end;
end;

end.
