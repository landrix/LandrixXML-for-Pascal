{ LandrixXml - dependency-free XML library for Delphi and Free Pascal.

  Copyright (c) 2026 Landrix Software
  Licensed under the MIT License. See the LICENSE file in the project root
  or https://opensource.org/licenses/MIT for the full license text.

  Internal unit of the XSLT processor (LandrixXmlXslt), not part of the
  documented API: one run of a compiled stylesheet
  (LandrixXmlXsltCompiler).

  Instructions write to a receiver. A tree receiver builds a tree
  (element content: atomic values become text, separated by a space when
  adjacent; nodes are copied; attributes go to the element just started,
  where a later one replaces an earlier one with the same name), fixing
  the namespaces when an element's start is complete. A sequence
  receiver collects the items of a sequence constructor (xsl:variable
  with "as", template results with "as"): nodes it constructs become
  trees without document node, added to the evaluator with AddTree.

  The principal result is built as a tree; LandrixXmlXPathSerialize
  serializes it. With the json and adaptive methods (XSLT 3.0) a sequence
  receiver collects the raw result, which the run serializes itself (maps
  and arrays need the evaluator) into a tree of one text node.
  TransformToRaw takes that raw result itself (XsltRunRaw): what the run
  made and its items may refer to lives on in a TRunKeeper, the rest of
  the run and the compiled stylesheet are not needed any more. Templates
  and stylesheet functions run in frames of their own (PushFrame). XPath errors escaping an instruction get its
  module and line. }

unit LandrixXmlXsltRuntime;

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
  LandrixXmlXPathEval,
  LandrixXmlXslt,
  LandrixXmlXsltCompiler,
  LandrixXmlXPathFormat;

type
  TXsltRunSettings = class
  public
    { the stylesheet parameters }
    Params: TXsltSuppliedValues;
    InitialMode: TLandrixXmlUtf8;
    InitialTemplate: TLandrixXmlUtf8;
    { XSLT 3.0 2.3: the initial function ('' none) with its arguments,
      the parameters of the initial template or mode, the initial match
      selection (an XPath expression, HasSelection) }
    InitialFunction: TLandrixXmlUtf8;
    FunctionArgs: TXsltSuppliedValues;
    TemplateParams: TXsltSuppliedValues;
    HasSelection: Boolean;
    Selection: TXsltSuppliedValue;
    Resolver: TLandrixXmlXsltResolver;
    ImplicitTimeZone: Integer;
    HasClock: Boolean;
    Clock: TLandrixXmlXsdDateTime;
    MaxDepth: Integer;
    MaxTemplateDepth: Integer;
    MaxStackBytes: Integer;
    { TLandrixXmlXsltMessage, owned by the transformer }
    Messages: TObjectList;
    { xsl:result-document: the base output URI, the list the secondary
      results (TLandrixXmlXsltResultDocument) go to after a successful
      run (owned by the transformer), and the output properties of an
      xsl:result-document that made the principal result
      (TXPathOutputProperties for the caller to free; nil if none) }
    BaseOutputUri: TLandrixXmlUtf8;
    ResultDocuments: TObjectList;
    PrincipalProperties: TObject;
    { disable-output-escaping: the raw parts of the principal result are
      added to this TXPathOutputProperties (owned by the caller; nil: they
      are ignored) }
    PrincipalRaw: TObject;
    { the output properties of the principal result when the caller
      serializes it (TXPathOutputProperties, owned by the caller; nil when
      it wants the tree): with the json or adaptive method the run
      collects the raw result and puts its serialization into the target
      as text }
    OutputProps: TObject;
    { the caller serializes the principal result as UTF-8 whatever its
      encoding property says: the json and adaptive text is made so }
    ForceUtf8: Boolean;
    { TransformToRaw: the run collects the raw principal result and no
      output property applies to it (OutputProps, PrincipalRaw and
      PrincipalProperties are nil) }
    RawResult: Boolean;
    { the output properties the caller set (SetOutputProperty): applied
      to the principal result also when xsl:result-document makes it }
    OutputNames: TLandrixXmlUtf8Array;
    OutputValues: TLandrixXmlUtf8Array;
    { xsl:assert is evaluated (XSLT 3.0; else it does nothing) }
    EnableAssertions: Boolean;
    { xsl:evaluate compiles and evaluates its target expression (XSLT
      3.0 10.4; else it runs its xsl:fallback or raises XTDE3175) }
    AllowEvaluate: Boolean;
  end;

{ Whether S has a URI scheme (RFC 3986: a letter, then letters, digits,
  + - .; at least two characters, so that C:\x is no URI). }
function XsltHasUriScheme(const S: TLandrixXmlUtf8): Boolean;

{ Runs Compiled on Source (nil: an empty document) into Target. }
procedure XsltRun(Compiled: TObject; Settings: TXsltRunSettings; Source, Target: TLandrixXmlXPathTree);
{ Runs Compiled on Source (as XsltRun) for the raw principal result, for
  the caller to free. It keeps the evaluator and the trees of the run,
  nothing of Compiled or Settings; Source and the trees of the supplied
  values are borrowed. }
function XsltRunRaw(Compiled: TObject; Settings: TXsltRunSettings; Source: TLandrixXmlXPathTree): TLandrixXmlXPathResult;

implementation

uses
  LandrixXmlDecimal,
  LandrixXmlReader,
  LandrixXmlUnicode,
  LandrixXmlRegex,
  LandrixXmlXPathSerialize,
  LandrixXmlCollation;

type
  { xsl:number: the number an instruction gave last among the children of
    one parent (Parent, an index in Tree; NumberAnyLevel for level="any":
    in the whole tree): Last is the node it was computed for, Value its
    number, Used the count of kept numbers when it was written last (see
    TRun.DoNumber) }
  TNumberKept = record
    Instr: TXsltInstr;
    Tree: TLandrixXmlXPathTree;
    Parent, Last, Value: Integer;
    Used: Int64;
  end;

  { xsl:number level="any" of nodes that do not come in document order:
    the elements of Tree that the instruction counts (those of the name
    Name for one without count, else -1), ascending }
  TNumberIndex = record
    Instr: TXsltInstr;
    Tree: TLandrixXmlXPathTree;
    Name: Integer;
    Nodes: array of Integer;
    Count: Integer;
  end;

  { disable-output-escaping below a document node that xsl:document,
    xsl:copy or on-no-match="shallow-copy" makes: its number (as the
    evaluator counts nodes) and the raw parts of its tree (AddRaw). They
    are raw again where the node is added to a final result tree }
  TRawDocument = class
    Node: Integer;
    Parts: TXPathOutputProperties;
    constructor Create;
    destructor Destroy; override;
  end;

  TRun = class;

  TReceiver = class
  protected
    FRun: TRun;
  public
    constructor Create(ARun: TRun);
    procedure StartElement(const Uri, Prefix, Local: TLandrixXmlUtf8); virtual; abstract;
    procedure NamespaceNode(const Prefix, Uri: TLandrixXmlUtf8); virtual; abstract;
    procedure Attribute(const Uri, Prefix, Local, Value: TLandrixXmlUtf8); virtual; abstract;
    procedure Characters(const S: TLandrixXmlUtf8); virtual; abstract;
    { text with disable-output-escaping: as Characters but in a final
      result tree }
    procedure RawCharacters(const S: TLandrixXmlUtf8); virtual;
    { text with cdata="yes" (XSLT 4.0): as Characters but in a final result
      tree }
    procedure CDataCharacters(const S: TLandrixXmlUtf8); virtual;
    procedure Comment(const S: TLandrixXmlUtf8); virtual; abstract;
    procedure ProcessingInstruction(const Target, S: TLandrixXmlUtf8); virtual; abstract;
    procedure EndElement; virtual; abstract;
    { an item of a sequence (xsl:sequence, xsl:copy-of: Copy) }
    procedure Item(const It: TLandrixXmlXPathItem; Copy: Boolean);
    procedure AddItem(const It: TLandrixXmlXPathItem); virtual; abstract;
    { a copy of a node (in a tree any node is copied: AddItem) }
    procedure CopyItem(const It: TLandrixXmlXPathItem); virtual;
    { the namespaces a node added now would inherit (the default one with
      the prefix '', an empty URI for none) }
    procedure InheritedNamespaces(var Prefixes, Uris: TLandrixXmlUtf8Array); virtual;
    { a namespace node declared even where the scope has it already }
    procedure ForceNamespace(const Prefix, Uri: TLandrixXmlUtf8); virtual;
    { the base URI of the next node made at the top of a sequence and, if
      that is an element that gets an xml:base attribute, the one to
      resolve it against (AttributeBase); and the static base URI of the
      xsl:copy-of whose items are copied (see TSequenceReceiver; ignored
      by the others) }
    procedure SetNextBase(const Uri, AttributeBase: TLandrixXmlUtf8); virtual;
    procedure SetCopyBase(const Uri: TLandrixXmlUtf8); virtual;
    { the items end up in a sequence (a TSequenceReceiver), not in a tree }
    function KeepsItems: Boolean; virtual;
    { disable-output-escaping has no effect in what goes here (the
      principal result of TransformToRaw) }
    function IgnoresRaw: Boolean; virtual;
  end;

  { builds Tree (BeginBuild called by the creator) }
  TTreeReceiver = class(TReceiver)
  private
    FTree: TLandrixXmlXPathTree;
    FPending: Boolean;
    FUri, FPrefix, FLocal: TLandrixXmlUtf8;
    FNsPrefixes, FNsUris: TLandrixXmlUtf8Array;
    FAttrUris, FAttrPrefixes, FAttrLocals, FAttrValues: TLandrixXmlUtf8Array;
    FAttrCount: Integer;
    { an element with many attributes: a hash table of the expanded names
      for the duplicate check (open addressing, -1 = free); FAttrHashed =
      the attributes entered, 0 = no table yet }
    FAttrSlots: array of Integer;
    FAttrHashed: Integer;
    { the salted hash of the last attribute URI, by its string: the
      attributes of a copied element share one string per URI }
    FHashedUri: TLandrixXmlUtf8;
    FHashedUriHash: Cardinal;
    { the namespaces in scope: bindings and the count per open element }
    FScopePrefixes, FScopeUris: TLandrixXmlUtf8Array;
    FScopeCount: Integer;
    FMarks: array of Integer;
    FDepth: Integer;
    FLastAtomic: Boolean;
    { something was written (a node or an atomic value, also an empty
      string): a principal result besides xsl:result-document is XTDE1490 }
    FWritten: Boolean;
    FDocument: Boolean;
    { an attribute at the top is its value as text, a function item its
      name (xsl:message) }
    FAttributesAsText: Boolean;
    { a final result tree (the principal result, xsl:result-document): a
      function item or an attribute at its top cannot be serialized
      (SENR0001) }
    FFinalTree: Boolean;
    { a final result tree, or a document node that goes into a tree (see
      TRawDocument): where its raw text parts go (nil for another
      temporary tree: disable-output-escaping is ignored) }
    FRawProps: TXPathOutputProperties;
    { a document node in a sequence: raw text is not supported;
      xsl:message: a raw text item is plain text (only the string counts) }
    FRawFails: Boolean;
    FRawIgnored: Boolean;
    { the pending element's declarations kept although the scope has them
      (ForceNamespace) }
    FForced: TLandrixXmlUtf8Array;
    function IsForced(const Prefix: TLandrixXmlUtf8): Boolean;
    procedure MarkedCharacters(const S: TLandrixXmlUtf8; CData: Boolean);
    procedure Flush;
    function FreePrefix(const Prefix, Uri: TLandrixXmlUtf8; First: Integer): TLandrixXmlUtf8;
    function Taken(const Prefix, Uri: TLandrixXmlUtf8): Boolean;
    function AttrPrefixFree(const Prefix, Uri: TLandrixXmlUtf8; Index: Integer): Boolean;
    function Bound(const Prefix: TLandrixXmlUtf8; out Uri: TLandrixXmlUtf8): Boolean;
    function InScope(const Prefix: TLandrixXmlUtf8; out Uri: TLandrixXmlUtf8): Boolean;
    procedure Declare(const Prefix, Uri: TLandrixXmlUtf8);
    procedure Content;
    function AttrHash(const Uri, Local: TLandrixXmlUtf8): Cardinal;
    function FindAttr(const Uri, Local: TLandrixXmlUtf8): Integer;
    procedure IndexAttrs;
  public
    constructor Create(ARun: TRun; Tree: TLandrixXmlXPathTree; Document: Boolean);
    procedure StartElement(const Uri, Prefix, Local: TLandrixXmlUtf8); override;
    procedure NamespaceNode(const Prefix, Uri: TLandrixXmlUtf8); override;
    procedure Attribute(const Uri, Prefix, Local, Value: TLandrixXmlUtf8); override;
    procedure Characters(const S: TLandrixXmlUtf8); override;
    procedure RawCharacters(const S: TLandrixXmlUtf8); override;
    procedure CDataCharacters(const S: TLandrixXmlUtf8); override;
    procedure Comment(const S: TLandrixXmlUtf8); override;
    procedure ProcessingInstruction(const Target, S: TLandrixXmlUtf8); override;
    procedure EndElement; override;
    procedure AddItem(const It: TLandrixXmlXPathItem); override;
    procedure CopyItem(const It: TLandrixXmlXPathItem); override;
    procedure InheritedNamespaces(var Prefixes, Uris: TLandrixXmlUtf8Array); override;
    procedure ForceNamespace(const Prefix, Uri: TLandrixXmlUtf8); override;
    { something was written, or is being written }
    function Started: Boolean;
    { completes the tree (EndBuild) }
    procedure Finish;
    property Depth: Integer read FDepth;
  end;

  TSequenceReceiver = class(TReceiver)
  private
    FItems: TLandrixXmlXPathSequence;
    { the base URI of the next node of its own (xsl:copy: the original's;
      FHasNextBase), else BaseUri }
    FNextBase, FNextAttributeBase: TLandrixXmlUtf8;
    FHasNextBase: Boolean;
    FTreeBase, FTreeAttributeBase: TLandrixXmlUtf8;
    { the static base URI of the xsl:copy-of whose items are copied }
    CopyBase: TLandrixXmlUtf8;
    { the base URI of the trees of the nodes made at the top (the static
      base URI of the instruction that makes the sequence; set by TRun) }
    BaseUri: TLandrixXmlUtf8;
    { the principal result of TransformToRaw: disable-output-escaping has
      no effect, as nothing is serialized (as with TransformToTree) }
    IgnoreRaw: Boolean;
    FInner: TTreeReceiver;
    FInnerTree: TLandrixXmlXPathTree;
    procedure StartNode;
    procedure EndNode;
  public
    constructor Create(ARun: TRun);
    destructor Destroy; override;
    procedure StartElement(const Uri, Prefix, Local: TLandrixXmlUtf8); override;
    procedure NamespaceNode(const Prefix, Uri: TLandrixXmlUtf8); override;
    procedure Attribute(const Uri, Prefix, Local, Value: TLandrixXmlUtf8); override;
    procedure Characters(const S: TLandrixXmlUtf8); override;
    procedure RawCharacters(const S: TLandrixXmlUtf8); override;
    procedure Comment(const S: TLandrixXmlUtf8); override;
    procedure ProcessingInstruction(const Target, S: TLandrixXmlUtf8); override;
    procedure EndElement; override;
    procedure AddItem(const It: TLandrixXmlXPathItem); override;
    procedure CopyItem(const It: TLandrixXmlXPathItem); override;
    procedure InheritedNamespaces(var Prefixes, Uris: TLandrixXmlUtf8Array); override;
    procedure ForceNamespace(const Prefix, Uri: TLandrixXmlUtf8); override;
    procedure SetNextBase(const Uri, AttributeBase: TLandrixXmlUtf8); override;
    procedure SetCopyBase(const Uri: TLandrixXmlUtf8); override;
    function KeepsItems: Boolean; override;
    function IgnoresRaw: Boolean; override;
    property Items: TLandrixXmlXPathSequence read FItems;
  end;

  { the events a TBufferReceiver keeps }
  TBufferEventKind = (bekStartElement, bekNamespaceNode, bekForceNamespace, bekAttribute, bekCharacters,
    bekRawCharacters, bekCDataCharacters, bekComment, bekProcessingInstruction, bekEndElement, bekAddItem, bekCopyItem,
    bekNextBase, bekCopyBase, bekCall);

  TBufferEvent = record
    Kind: TBufferEventKind;
    { the strings of the event, in the order of its parameters }
    A, B, C, D: TLandrixXmlUtf8;
    Item: TLandrixXmlXPathItem;
    { AddItem, CopyItem: copy-namespaces="no" of the instruction that gave
      the item (TRun.FNoNamespaces), restored when it is passed on; the
      same for copy-accumulators="yes" (TRun.FCopyAccumulators) }
    NoNamespaces: Boolean;
    CopyAccumulators: Boolean;
    { bekCall: the index of an instruction (see TRun.DoConditional) }
    Index: Integer;
  end;

  { Keeps the events of a receiver to pass them on to Target later
    (Commit) or to drop them (Discard); while Passing, every event goes to
    Target at once. The base of the receivers of xsl:on-empty and
    xsl:on-non-empty (TConditionalReceiver), xsl:where-populated
    (TPopulatedReceiver) and xsl:try (TTryReceiver); a sequence
    constructor without these instructions runs without one. }
  TBufferReceiver = class(TReceiver)
  private
    FTarget: TReceiver;
    FEvents: array of TBufferEvent;
    FCount: Integer;
    FPassing: Boolean;
    { the elements open in the events so far (kept or passed on) }
    FDepth: Integer;
    function Add(Kind: TBufferEventKind): Integer;
  public
    constructor Create(ARun: TRun; ATarget: TReceiver);
    procedure StartElement(const Uri, Prefix, Local: TLandrixXmlUtf8); override;
    procedure NamespaceNode(const Prefix, Uri: TLandrixXmlUtf8); override;
    procedure Attribute(const Uri, Prefix, Local, Value: TLandrixXmlUtf8); override;
    procedure Characters(const S: TLandrixXmlUtf8); override;
    procedure RawCharacters(const S: TLandrixXmlUtf8); override;
    procedure CDataCharacters(const S: TLandrixXmlUtf8); override;
    procedure Comment(const S: TLandrixXmlUtf8); override;
    procedure ProcessingInstruction(const Target, S: TLandrixXmlUtf8); override;
    procedure EndElement; override;
    procedure AddItem(const It: TLandrixXmlXPathItem); override;
    procedure CopyItem(const It: TLandrixXmlXPathItem); override;
    procedure InheritedNamespaces(var Prefixes, Uris: TLandrixXmlUtf8Array); override;
    procedure ForceNamespace(const Prefix, Uri: TLandrixXmlUtf8); override;
    procedure SetNextBase(const Uri, AttributeBase: TLandrixXmlUtf8); override;
    procedure SetCopyBase(const Uri: TLandrixXmlUtf8); override;
    function KeepsItems: Boolean; override;
    function IgnoresRaw: Boolean; override;
    { a place for the instruction with this index (kept, never passed on;
      see IsCall) }
    procedure AddCall(Index: Integer);
    function IsCall(I: Integer): Boolean;
    function CallIndex(I: Integer): Integer;
    { passes the event I kept on to Target (not a call) }
    procedure Replay(I: Integer);
    { passes the events kept on to Target (calls are skipped) and drops
      them }
    procedure Commit;
    procedure Discard;
    property Count: Integer read FCount;
  end;

  { A result to be serialized by the default method of XSLT 4.0 (26.1.2):
    its events go to the tree receiver of the creator, but if it starts
    with a map or an array, to a sequence receiver (Items) }
  TMethodReceiver = class(TBufferReceiver)
  private
    FTree: TTreeReceiver;
    FItems: TSequenceReceiver;
    FBaseUri: TLandrixXmlUtf8;
    procedure Choose(const It: TLandrixXmlXPathItem);
  public
    constructor Create(ARun: TRun; ATree: TTreeReceiver; const ABaseUri: TLandrixXmlUtf8);
    destructor Destroy; override;
    procedure AddItem(const It: TLandrixXmlXPathItem); override;
    procedure CopyItem(const It: TLandrixXmlXPathItem); override;
    { nil for a tree }
    property Items: TSequenceReceiver read FItems;
  end;

  { The ordinary instructions of a sequence constructor with xsl:on-empty
    or xsl:on-non-empty (XSLT 3.0 8.4.2, 8.4.3): their events are kept
    until a non-vacuous item comes at the top (Found), then passed on to
    Target as they come; with a call of xsl:on-non-empty kept before it
    (Calls), all of them are kept to the end (TRun.DoConditional). }
  TConditionalReceiver = class(TBufferReceiver)
  private
    FFound: Boolean;
    FCalls: Integer;
    procedure Top(NonVacuous: Boolean);
  public
    procedure StartElement(const Uri, Prefix, Local: TLandrixXmlUtf8); override;
    procedure NamespaceNode(const Prefix, Uri: TLandrixXmlUtf8); override;
    procedure Attribute(const Uri, Prefix, Local, Value: TLandrixXmlUtf8); override;
    procedure Characters(const S: TLandrixXmlUtf8); override;
    procedure RawCharacters(const S: TLandrixXmlUtf8); override;
    procedure CDataCharacters(const S: TLandrixXmlUtf8); override;
    procedure Comment(const S: TLandrixXmlUtf8); override;
    procedure ProcessingInstruction(const Target, S: TLandrixXmlUtf8); override;
    procedure AddItem(const It: TLandrixXmlXPathItem); override;
    procedure CopyItem(const It: TLandrixXmlXPathItem); override;
    procedure ForceNamespace(const Prefix, Uri: TLandrixXmlUtf8); override;
  end;

  { xsl:where-populated (XSLT 3.0 8.4.1): an item at the top that is
    deemed empty is dropped; an element at the top is kept until its first
    child comes (then passed on) or it ends without one (then dropped) }
  TPopulatedReceiver = class(TBufferReceiver)
  private
    { the element kept: its last content was an atomic value (the next
      one is separated by a space, which is a child) }
    FLastAtomic: Boolean;
    procedure Promote;
    function IsChild(const It: TLandrixXmlXPathItem): Boolean;
  public
    procedure StartElement(const Uri, Prefix, Local: TLandrixXmlUtf8); override;
    procedure NamespaceNode(const Prefix, Uri: TLandrixXmlUtf8); override;
    procedure Attribute(const Uri, Prefix, Local, Value: TLandrixXmlUtf8); override;
    procedure Characters(const S: TLandrixXmlUtf8); override;
    procedure RawCharacters(const S: TLandrixXmlUtf8); override;
    procedure CDataCharacters(const S: TLandrixXmlUtf8); override;
    procedure Comment(const S: TLandrixXmlUtf8); override;
    procedure ProcessingInstruction(const Target, S: TLandrixXmlUtf8); override;
    procedure EndElement; override;
    procedure AddItem(const It: TLandrixXmlXPathItem); override;
    procedure CopyItem(const It: TLandrixXmlXPathItem); override;
    procedure InheritedNamespaces(var Prefixes, Uris: TLandrixXmlUtf8Array); override;
    procedure ForceNamespace(const Prefix, Uri: TLandrixXmlUtf8); override;
    procedure SetCopyBase(const Uri: TLandrixXmlUtf8); override;
  end;

  { xsl:try (XSLT 3.0 8.3): an error in the content of an element that is
    built in it belongs to it, so it is raised as the event comes, not
    when it is passed on (the errors TTreeReceiver raises: an attribute
    or namespace node after content, two bindings of a prefix, a default
    namespace for an element in no namespace, a function item). At the
    top nothing is checked: where the result goes to decides. }
  TTryReceiver = class(TBufferReceiver)
  private
    { the innermost open element has no content yet: it is in no namespace,
      its namespace nodes (Count), whether its last content was an atomic
      value }
    FEmpty: Boolean;
    FNoNamespace: Boolean;
    FNsPrefixes, FNsUris: TLandrixXmlUtf8Array;
    FNsCount: Integer;
    FLastAtomic: Boolean;
    procedure CheckItem(const It: TLandrixXmlXPathItem);
    procedure CheckNamespace(const Prefix, Uri: TLandrixXmlUtf8);
  public
    procedure StartElement(const Uri, Prefix, Local: TLandrixXmlUtf8); override;
    procedure NamespaceNode(const Prefix, Uri: TLandrixXmlUtf8); override;
    procedure Attribute(const Uri, Prefix, Local, Value: TLandrixXmlUtf8); override;
    procedure Characters(const S: TLandrixXmlUtf8); override;
    procedure RawCharacters(const S: TLandrixXmlUtf8); override;
    procedure CDataCharacters(const S: TLandrixXmlUtf8); override;
    procedure Comment(const S: TLandrixXmlUtf8); override;
    procedure ProcessingInstruction(const Target, S: TLandrixXmlUtf8); override;
    procedure EndElement; override;
    procedure AddItem(const It: TLandrixXmlXPathItem); override;
    procedure CopyItem(const It: TLandrixXmlXPathItem); override;
    procedure ForceNamespace(const Prefix, Uri: TLandrixXmlUtf8); override;
  end;

  { a parameter value supplied to a template }
  TSupplied = record
    Name: TLandrixXmlUtf8;
    Value: TLandrixXmlXPathSequence;
  end;
  TSuppliedArray = array of TSupplied;
  TSequenceArray = array of TLandrixXmlXPathSequence;
  { the order of sorted items: their indexes }
  TSortOrder = array of Integer;

  { a cached result of doc(), document() or a text function: one per
    exact call and one per URI the resolver gave (see CallKey) }
  TCachedResource = class
  public
    { documents: the node number, -1 if there is none }
    Node: Integer;
    { text resources: whether there is one, and its bytes }
    Found: Boolean;
    Raw: TLandrixXmlUtf8;
    { documents: why it could not be parsed ('' if it was or was not found) }
    Error: string;
  end;

  { a result TRun.CallFunction remembers for a function with cache="yes" }
  TMemoEntry = class
  public
    Value: TLandrixXmlXPathSequence;
  end;

  { xsl:evaluate: one static context of target expressions (an
    instruction with its namespaces, variable names and static base URI)
    and the expressions compiled with it so far: their texts, sorted,
    with the TLandrixXmlXPathExpression as object (owned) }
  TEvalContext = class
  public
    Context: TLandrixXmlXPathStaticContext;
    Exprs: TStringList;
    constructor Create;
    destructor Destroy; override;
  end;

  { the last target expression of an xsl:evaluate instruction: the key
    of its static context, its text and the compiled expression (of the
    cache; nil: none) }
  TEvalLast = record
    Key: TLandrixXmlUtf8;
    Text: TLandrixXmlUtf8;
    Expr: TLandrixXmlXPathExpression;
  end;

  { What the raw result of a run (TransformToRaw) and the results made
    from it share: the evaluator of the run (which owns the trees of
    parse-xml and the like), the trees the run made or read, and the
    empty or stripped source document. Freed with the last result. }
  TRunKeeper = class(TInterfacedObject)
  public
    Evaluator: TLandrixXmlXPathEvaluator;
    Trees: TObjectList;
    Empty: TLandrixXmlXPathTree;
    Stripped: TLandrixXmlXPathTree;
    destructor Destroy; override;
  end;

  { XSLT 4.0: the parts of the dynamic context XSLT adds that a function
    item keeps (see the fields of TRun) }
  TXsltContext = class(TInterfacedObject, ILandrixXmlXPathValue)
  public
    CurrentNode: Integer;
    Current, Group, GroupKey, MergeKey: TLandrixXmlXPathSequence;
    InFunction, GroupActive, GroupHasKey, RegexActive, MergeActive: Boolean;
    RegexText, RegexGroups: TLandrixXmlCodePoints;
    MergeInstr: TXsltInstr;
    MergeGroups: TSequenceArray;
    MergeKeyEnds: TSortOrder;
    RegexNames: TLandrixXmlUtf8Array;
    Mode: TXsltMode;
    OutputUri: TLandrixXmlUtf8;
    function Instance: TObject;
  end;

  TRun = class
  private
    FC: TXsltCompiled;
    FSettings: TXsltRunSettings;
    FEvaluator: TLandrixXmlXPathEvaluator;
    FSource: TLandrixXmlXPathTree;
    FEmpty: TLandrixXmlXPathTree;
    { the source without the white space xsl:strip-space removes (owned),
      and the source as given (a parameter may be that tree) }
    FStripped: TLandrixXmlXPathTree;
    FGivenSource: TLandrixXmlXPathTree;
    { the trees the run made or read that may still be used, in the order
      they were added, and the evaluator's number of their first nodes;
      the first FTreesHeld stay until the end of the run (see
      ReleaseTrees), FHeldNodes the evaluator's HeldNodes when that was
      last looked at }
    FTrees: TObjectList;
    FTreeNodes: TLandrixXmlXPathIntArray;
    FTreesHeld: Integer;
    FHeldNodes: Int64;
    { FTrees.Count and ReceivedItems when the template at each depth (two
      entries from 2 * FTemplateDepth on) began: here and not in the stack
      frame of InvokeIn, which deep recursion goes through }
    FTemplateMarks: TLandrixXmlXPathIntArray;
    FFunctions: TList;
    FDefs: TObjectList;
    FTemplateDepth: Integer;
    { the stack address at the start of the run (MaxStackBytes) }
    FStackBase: Pointer;
    FParamExprs: TObjectList;
    { the trees supplied as values (TXsltSuppliedValue) and their
      document nodes in the evaluator: one tree given twice, the same
      nodes }
    FAdded: array of TLandrixXmlXPathTree;
    FAddedNodes: array of Integer;
    FAddedCount: Integer;
    { current(): an atomic item of the instruction (a node: CurrentNode) }
    FCurrent: TLandrixXmlXPathSequence;
    FResolver: TLandrixXmlXsltResolver;
    FOwnResolver: Boolean;
    { documents read by doc() and document(), and text resources read by
      unparsed-text() and the other text functions: sorted keys (see
      CallKey), the objects are entries of FCached }
    FDocUris: TStringList;
    FTextUris: TStringList;
    FCached: TObjectList;
    { the results of functions with cache="yes": sorted keys (see
      MemoKey), the objects are entries of FMemoEntries (TMemoEntry);
      both nil until the first such call }
    FMemoKeys: TStringList;
    FMemoEntries: TObjectList;
    FTrue, FFalse: TLandrixXmlXPathExpression;
    { json-doc(): parse-json(.) and parse-json(?1, ?2), compiled at the
      first call }
    FJsonExprs: array[0..1] of TLandrixXmlXPathExpression;
    { xsl:number value: the number rounded (an integer or decimal exactly),
      -1 for NaN, a negative number and infinity }
    FRoundExpr: TLandrixXmlXPathExpression;
    { number(.), to compare numeric keys }
    FNumberExpr: TLandrixXmlXPathExpression;
    { the calls of key() that looked a value up }
    FKeyCalls: Int64;
    { xs:double(.): a function argument of type xs:double }
    FDoubleExpr: TLandrixXmlXPathExpression;
    { . * 100 and . * 1000 for a double in a percent or per-mille picture }
    FTimes100Expr, FTimes1000Expr: TLandrixXmlXPathExpression;
    { xsl:number of a JNode (made when needed): its ancestors and itself, the
      siblings before it, all nodes up to it }
    FJNodeAncestors, FJNodeSiblings, FJNodeBefore: TLandrixXmlXPathExpression;
    { the current group and its key (xsl:for-each-group); FGroupActive
      False where there is none (XTDE1061) }
    FGroup: TLandrixXmlXPathSequence;
    FGroupKey: TLandrixXmlXPathSequence;
    FGroupActive: Boolean;
    FGroupLazyDepth: Integer;
    { group-by or group-adjacent: there is a grouping key }
    FGroupHasKey: Boolean;
    { the current merge group and key (xsl:merge, XSLT 3.0 15.6): the
      instruction, the items of the group per merge source and the merge
      key of its first item; FMergeActive False where there is none
      (XTDE3480, XTDE3510), and none either at another template depth
      or lazy depth than those of the xsl:merge-action }
    FMergeInstr: TXsltInstr;
    FMergeGroups: TSequenceArray;
    FMergeKey: TLandrixXmlXPathSequence;
    { XSLT 4.0: where the value of each merge key ends in FMergeKey }
    FMergeKeyEnds: TSortOrder;
    FMergeActive: Boolean;
    FMergeLazyDepth: Integer;
    FMergeDepth: Integer;
    { regex-group(): the string being analyzed and the positions of the
      current match and its groups (code points; see
      TLandrixXmlRegex.Analyze), FRegexActive False where there is none }
    FRegexText: TLandrixXmlCodePoints;
    FRegexGroups: TLandrixXmlCodePoints;
    FRegexActive: Boolean;
    { XSLT 4.0: the names of the groups (LandrixXmlXPathGroupNames) }
    FRegexNames: TLandrixXmlUtf8Array;
    { the current mode, for mode "#current" of apply-templates(): nil for
      the unnamed one }
    FCurrentMode: TXsltMode;
    { the lazy depth of the evaluator at which FCurrentMode and FTunnel
      hold for apply-templates(): a global variable evaluated lazily has
      neither }
    FModeLazyDepth: Integer;
    { a function item that kept its context is being called }
    FContextKept: Boolean;
    { the current template rule (xsl:next-match, xsl:apply-imports); nil
      where there is none (XTDE0560): in xsl:for-each,
      xsl:for-each-group, xsl:analyze-string, xsl:iterate, xsl:merge,
      xsl:source-document, xsl:copy with select, sort keys, keys,
      functions and global variables (XSLT 3.0 6.8) }
    FRule: TXsltRule;
    { XSLT 4.0: the parameters (no tunnel parameters) FRule was invoked
      with }
    FRuleParams: TSuppliedArray;
    { the lazy depth of the evaluator in the match: a global variable
      evaluated lazily inside it sees no captured substrings }
    FRegexLazyDepth: Integer;
    { generate-id(): per tree number the tree and the numbers of its nodes }
    FIdTrees: array of TLandrixXmlXPathTree;
    FIdNumbers: array of TSortOrder;
    { the canonical form of a QName, xs:dateTime or xs:time key }
    FKeyNormExpr: TLandrixXmlXPathExpression;
    { XSLT 4.0: the conversions of the run by the rules of XPath 4.0 }
    FRules40: TLandrixXmlXPathExpression;
    { xs:float(.), made by the first xs:float grouping key }
    FBase64Expr: TLandrixXmlXPathExpression;
    FFloatExpr: TLandrixXmlXPathExpression;
    { key(): the cast of an untyped value to a type, made on first use }
    FKeyCastExprs: array[TLandrixXmlXPathItemKind] of TLandrixXmlXPathExpression;
    { the indexes of xsl:key built so far (TKeyIndex) }
    FKeyIndexes: TObjectList;
    { SnapshotNode for a capturing accumulator rule: no accumulator
      values for the copy }
    FPlainSnapshot: Boolean;
    { xsl:number: the last numbers (see TNumberKept), FNumberClock the
      count of the numbers kept so far }
    FNumberKept: array[0..31] of TNumberKept;
    FNumberClock: Int64;
    FNumberIndexes: array[0..3] of TNumberIndex;
    FNumberIndexNext: Integer;
    { xsl:result-document: in a temporary output state (XTDE1480: inside
      variables, parameters, functions, keys, sort and merge keys and
      accumulator rules, XSLT 3.0 25.2); the
      secondary results so far (owned until the run succeeds) and their
      URIs; the principal result an xsl:result-document made (owned) and
      its properties; the tree and receiver of the implicit principal
      result }
    FTemporary: Boolean;
    { in the body of a stylesheet function (not in a global variable it
      reads): current() without a current item is XTDE1360 there, as Saxon,
      XPDY0002 elsewhere }
    FInFunction: Boolean;
    { the current output URI (XSLT 3.0 5.3.4: the base output URI, the URI
      of the xsl:result-document being evaluated; '' when absent: in
      stylesheet functions, inline functions, global variables and
      parameters and patterns) and the lazy depth it was set at (a global
      evaluated lazily has none) }
    FOutputUri: TLandrixXmlUtf8;
    FOutputLazyDepth: Integer;
    FAnyUriExpr: TLandrixXmlXPathExpression;
    { set by HostCompatible and HostConverted for the Host call they make
      with the converted arguments }
    FArgumentsConverted: Boolean;
    { disable-output-escaping: the text nodes made at the top of a sequence
      (xsl:function, a template with as) from raw text, in the order made;
      written raw when they are added to a final result tree (as Saxon;
      not when copied with xsl:copy-of) }
    FRawTexts: array of Integer;
    FRawTextCount: Integer;
    { the document nodes with raw text below them, in the order made, and
      the parts of the one CopyNode is to copy with them }
    FRawDocuments: TObjectList;
    FCopyRaw: TXPathOutputProperties;
    { xsl:copy-of copy-namespaces="no": CopyNode copies no namespace nodes
      (the receiver declares those the names need) }
    FNoNamespaces: Boolean;
    { the tunnel parameters the current template received (passed on by
      xsl:apply-templates, xsl:call-template, xsl:next-match,
      xsl:apply-imports and the built-in rules; none in functions and
      global variables) }
    FTunnel: TSuppliedArray;
    { xsl:break ran in the current iteration of xsl:iterate }
    FBreak: Boolean;
    { the xsl:next-iteration that ended the iteration running (nil: none)
      and the values of its parameters }
    FNext: TXsltInstr;
    FNextValues: TSequenceArray;
    FResults: TObjectList;
    FResultUris: TStringList;
    { the documents LoadDocument has read so far (XTDE1500) }
    FReadUris: TStringList;
    FPrincipal: TLandrixXmlXPathTree;
    FPrincipalProps: TXPathOutputProperties;
    FImplicit: TLandrixXmlXPathTree;
    FImplicitReceiver: TTreeReceiver;
    { the implicit principal result of the json or adaptive method (its
      raw items; nil otherwise) }
    FImplicitSeq: TSequenceReceiver;
    { around FImplicitReceiver where the result decides about the method }
    FImplicitMethod: TMethodReceiver;
    { TransformToRaw: the raw result; FPrincipalMade: an
      xsl:result-document made it }
    FRawItems: TLandrixXmlXPathSequence;
    FPrincipalMade: Boolean;
    { xsl:message terminate="yes": the message (err:value of xsl:catch)
      and the message of the error it raised, also without its code and
      place (err:description) }
    FMessageValue: TLandrixXmlXPathSequence;
    FMessageError: string;
    FMessageDescription: TLandrixXmlUtf8;
    FMessageCodeUri: TLandrixXmlUtf8;
    FMessageCodeLocal: TLandrixXmlUtf8;
    { xs:dateTime?, xs:date?, xs:time? (the first argument of the format
      functions) }
    FDateTypes: array[TXPathDateKind] of TLandrixXmlXPathSequenceType;
    FStringType, FOptionalStringType, FIntegerType: TLandrixXmlXPathSequenceType;
    { xs:string* (for-each-source of xsl:merge-source) }
    FStringsType: TLandrixXmlXPathSequenceType;
    { accumulators (XSLT 3.0 18.2): what the run knows about a tree, by
      the number of the tree (TAccumulatorTree, owned; nil: nothing, all
      accumulators are applicable and none has values yet); the number
      of accumulators of all packages; xsl:copy-of
      copy-accumulators="yes", copy-of() and snapshot(): a node copied at
      the top of a sequence keeps the values of its original (only set
      when the stylesheet has accumulators) }
    FAccumulatorTrees: array of TObject;
    FAccumulatorCount: Integer;
    FCopyAccumulators: Boolean;
    { xsl:evaluate: the static contexts made so far (the key of each,
      sorted, with its TEvalContext as object, owned; nil until the
      first one) and the number of expressions they hold, both bounded
      (MaxEvalContexts, MaxEvalExpressions: see EvalTarget); the last
      expression of each instruction (by TXsltEvaluate.Index); the
      number of target expressions being evaluated }
    FEvalContexts: TStringList;
    FEvalExprCount: Integer;
    FEvalLast: array of TEvalLast;
    FEvalDepth: Integer;
    procedure ClearEvalCache;
    function NewEvalContext(Instr: TXsltInstr; const Base, DefaultNamespace: TLandrixXmlUtf8;
      const Prefixes, Uris, Names: TLandrixXmlUtf8Array;
      Trusted: Boolean): TLandrixXmlXPathStaticContext;
    function EvalTarget(Instr: TXsltInstr; const Key, Text, Base, DefaultNamespace: TLandrixXmlUtf8;
      const Prefixes, Uris, Names: TLandrixXmlUtf8Array;
      Trusted: Boolean; out Temporary: Boolean): TLandrixXmlXPathExpression;
    procedure DoEvaluate(Instr: TXsltInstr; const Focus: TLandrixXmlXPathFocus; Mode: TXsltMode; R: TReceiver);
    function AccumulatorTree(Number: Integer): TObject;
    procedure RestrictAccumulators(Node: Integer; Allowed: TList);
    procedure NoteCopyRange(Copy, Count, Original: Integer);
    procedure NoteCopy(Copy, Original: Integer);
    function AccumulatorValues(A: TXsltAccumulator; Root: Integer): TObject;
    function AccumulatorFunction(After: Boolean; const NameArg: TLandrixXmlXPathSequence;
      const Focus: TLandrixXmlXPathFocus): TLandrixXmlXPathSequence;
    function FormatDate(Kind: TXPathDateKind; const Args: array of TLandrixXmlXPathSequence): TLandrixXmlXPathSequence;
    function StringKey(const It: TLandrixXmlXPathItem; Coll: TLandrixXmlXPathCollation): TLandrixXmlUtf8;
    function FloatKey(const It: TLandrixXmlXPathItem): TLandrixXmlUtf8;
    function AtomKey(const It: TLandrixXmlXPathItem; Coll: TLandrixXmlXPathCollation): TLandrixXmlUtf8;
    function KeyAtom(const It: TLandrixXmlXPathItem; Coll: TLandrixXmlXPathCollation): TLandrixXmlUtf8;
    function ExactNumber(const It: TLandrixXmlXPathItem): TLandrixXmlUtf8;
    function CompositeKey(const Values: TLandrixXmlXPathSequence; Exact: Boolean; Coll: TLandrixXmlXPathCollation;
      out HasNaN: Boolean): TLandrixXmlUtf8;
    { a declaration of K in backwards compatible mode: all values of K
      are compared as strings (XSLT 2.0 section 16.3.1) }
    function KeyStrings(K: TXsltKey): Boolean;
    function KeyFunction(const Args: array of TLandrixXmlXPathSequence;
      const Focus: TLandrixXmlXPathFocus): TLandrixXmlXPathSequence;
    function KeyIndex(K: TXsltKey; Root: Integer): TObject;
    function GenerateId(Node: Integer): TLandrixXmlUtf8;
    function Availability(Evaluator: TLandrixXmlXPathEvaluator; Kind: Integer;
      const NameArg, ArityArg: TLandrixXmlXPathSequence): TLandrixXmlXPathSequence;
    function CallerBase: TLandrixXmlUtf8;
    function CopyOf(const Input: TLandrixXmlXPathSequence; Snapshot: Boolean;
      const Base: TLandrixXmlUtf8): TLandrixXmlXPathSequence;
    function TreeNode(Node: Integer): Integer;
    function SnapshotNode(Node: Integer; const Base: TLandrixXmlUtf8): Integer;
    function StreamAvailable(Evaluator: TLandrixXmlXPathEvaluator;
      const Arg: TLandrixXmlXPathSequence): TLandrixXmlXPathSequence;
    function UnparsedEntity(Kind: Integer; const Args: array of TLandrixXmlXPathSequence;
      const Focus: TLandrixXmlXPathFocus): TLandrixXmlXPathSequence;
    function FormatNumber(const Args: array of TLandrixXmlXPathSequence): TLandrixXmlXPathSequence;
    function UnparsedText(Kind: Integer; const Base: TLandrixXmlUtf8;
      const HrefArg, OtherArg: TLandrixXmlXPathSequence): TLandrixXmlXPathSequence;
    function StrippedCopy(Tree: TLandrixXmlXPathTree; Part: TXsltCompiled): TLandrixXmlXPathTree;
    function CallerPart(Evaluator: TLandrixXmlXPathEvaluator): TXsltCompiled;
    function ModulePart(Module: Integer): TXsltCompiled;
    function InstrPart(Instr: TXsltInstr): TXsltCompiled;
    function BodyMode(Body: TObjectList): TXsltMode;
    function GlobalMode(G: TXsltGlobal): TXsltMode;
    procedure DoForEachGroup(Instr: TXsltInstr; const Focus: TLandrixXmlXPathFocus; Mode: TXsltMode;
      R: TReceiver);
    function SortLanguage(Key: TXsltSortKey; const Value: TLandrixXmlUtf8): TLandrixXmlUtf8;
    function SortOrder(Instr: TXsltInstr; const Focus: TLandrixXmlXPathFocus; Mode: TXsltMode;
      const Items: TLandrixXmlXPathSequence; const Groups, GroupKeys: TSequenceArray;
      HasKey: Boolean): TSortOrder;
    function Sorted(Instr: TXsltInstr; const Focus: TLandrixXmlXPathFocus; Mode: TXsltMode;
      const S: TLandrixXmlXPathSequence): TLandrixXmlXPathSequence;
    procedure DoPerformSort(Instr: TXsltInstr; const Focus: TLandrixXmlXPathFocus; Mode: TXsltMode;
      R: TReceiver);
    function MergeDocument(Src: TXsltMergeSource; const Href: TLandrixXmlUtf8): Integer;
    procedure DoMerge(Instr: TXsltInstr; const Focus: TLandrixXmlXPathFocus; Mode: TXsltMode; R: TReceiver);
    function MergeGroup(Evaluator: TLandrixXmlXPathEvaluator; Named: Boolean;
      const Name: TLandrixXmlXPathSequence): TLandrixXmlXPathSequence;
    procedure DoAnalyzeString(Instr: TXsltInstr; const Focus: TLandrixXmlXPathFocus; Mode: TXsltMode;
      R: TReceiver);
    function ItemClark(const It: TLandrixXmlXPathItem): TLandrixXmlUtf8;
    function MergeKeyArray: TLandrixXmlXPathSequence;
    function ApplyTemplatesFunction(const Select, Options: TLandrixXmlXPathSequence): TLandrixXmlXPathSequence;
    function MapForKey(const NameArg, TopArg: TLandrixXmlXPathSequence;
      const Focus: TLandrixXmlXPathFocus): TLandrixXmlXPathSequence;
    function RegexGroupMap(Cleared: Boolean): TLandrixXmlXPathSequence;
    function CharacterMapFunction(const NameArg: TLandrixXmlXPathSequence): TLandrixXmlXPathSequence;
    function RegexGroup(const Arg: TLandrixXmlXPathSequence): TLandrixXmlXPathSequence;
    function PatternMatches(Expr: TLandrixXmlXPathExpression; Node: Integer; Relative: Boolean): Boolean;
    function SequencePatternMatches(P: TXsltSequencePattern; const V: TLandrixXmlXPathSequence): Boolean;
    function ValuesMatch(P: TXsltItemPattern; const Focus: TLandrixXmlXPathFocus): Boolean;
    function FocusMatches(Expr: TLandrixXmlXPathExpression; const Focus: TLandrixXmlXPathFocus;
      Relative: Boolean): Boolean;
    function OpenResource(Kind: TLandrixXmlXsltResourceKind; const Base, Href: TLandrixXmlUtf8;
      out Uri: TLandrixXmlUtf8; out Content: TStream): Boolean;
    function IsWritten(const Uri: TLandrixXmlUtf8; Available: Boolean): Boolean;
    function LoadDocument(const Href, Base: TLandrixXmlUtf8; Available: Boolean; Part: TXsltCompiled;
      const KeyPrefix: string = ''; Strip: TLandrixXmlXPathStripSpace = xspConditional): Integer;
    function HostDocument(const Href, Base: TLandrixXmlUtf8; Strip: TLandrixXmlXPathStripSpace;
      Available: Boolean): Integer;
    function FieldValue(Def: TLandrixXmlXPathRecordDef; Field: Integer): TLandrixXmlXPathSequence;
    function RecordAllowed(Def: TLandrixXmlXPathRecordDef; const Item: TLandrixXmlXPathItem): Boolean;
    function TextResource(const Href, Base: TLandrixXmlUtf8; out Raw: TLandrixXmlUtf8): Boolean;
    function Cached(List: TStringList; const Key: string): TCachedResource;
    function Cache(List: TStringList; const Key: string; Entry: TCachedResource): TCachedResource;
    function DocFunction(Kind, Module: Integer; const Args: array of TLandrixXmlXPathSequence): TLandrixXmlXPathSequence;
    function Host(Evaluator: TLandrixXmlXPathEvaluator; Def: TLandrixXmlXPathFunctionDef;
      const Args: array of TLandrixXmlXPathSequence; const Focus: TLandrixXmlXPathFocus): TLandrixXmlXPathSequence;
    function ContextCleared(Evaluator: TLandrixXmlXPathEvaluator): Boolean;
    function Capture(Def: TLandrixXmlXPathFunctionDef): ILandrixXmlXPathValue;
    function HostInContext(Evaluator: TLandrixXmlXPathEvaluator; Def: TLandrixXmlXPathFunctionDef;
      const Args: array of TLandrixXmlXPathSequence; const Focus: TLandrixXmlXPathFocus): TLandrixXmlXPathSequence;
    function FixedFunction(Evaluator: TLandrixXmlXPathEvaluator; Def: TLandrixXmlXPathFunctionDef;
      const Args: array of TLandrixXmlXPathSequence; const Focus: TLandrixXmlXPathFocus): TLandrixXmlXPathSequence;
    procedure SetSignature(Def: TLandrixXmlXPathFunctionDef; Tag: Integer);
    { Host for a caller in XPath 1.0 compatibility mode: the arguments
      converted, then Host; FirstStringSeq and FirstNumberSeq: fn:string
      and fn:number of the first item }
    function FirstStringSeq(const S: TLandrixXmlXPathSequence): TLandrixXmlXPathSequence;
    function FirstNumberSeq(const S: TLandrixXmlXPathSequence): TLandrixXmlXPathSequence;
    function HostCompatible(Evaluator: TLandrixXmlXPathEvaluator; Def: TLandrixXmlXPathFunctionDef;
      const Args: array of TLandrixXmlXPathSequence; const Focus: TLandrixXmlXPathFocus): TLandrixXmlXPathSequence;
    { Host for the other callers: the arguments of an XSLT function
      converted to its signature, then Host }
    function HostConverted(Evaluator: TLandrixXmlXPathEvaluator; Def: TLandrixXmlXPathFunctionDef;
      const Args: array of TLandrixXmlXPathSequence; const Focus: TLandrixXmlXPathFocus): TLandrixXmlXPathSequence;
    procedure Fail(Instr: TXsltInstr; const Code, Msg: string);
    function CheckCollation(Instr: TXsltInstr; const Uri: TLandrixXmlUtf8; const Code: string):
  TLandrixXmlXPathCollation;
    function Eval(Instr: TXsltInstr; Expr: TLandrixXmlXPathExpression;
      const Focus: TLandrixXmlXPathFocus): TLandrixXmlXPathSequence;
    function EvalAs(Instr: TXsltInstr; Expr: TLandrixXmlXPathExpression;
      const Focus: TLandrixXmlXPathFocus; Shared: Boolean): TLandrixXmlXPathSequence;
    function SimpleContent(const Values: TLandrixXmlXPathSequence; const Separator: TLandrixXmlUtf8):
      TLandrixXmlUtf8;
    function EvalString(Instr: TXsltInstr; Expr: TLandrixXmlXPathExpression;
      const Focus: TLandrixXmlXPathFocus; const Separator: TLandrixXmlUtf8): TLandrixXmlUtf8;
    { the string value of the first item of Expr's value ('' for none):
      xsl:value-of and attribute value templates in backwards compatible
      mode }
    function FirstString(Instr: TXsltInstr; Expr: TLandrixXmlXPathExpression;
      const Focus: TLandrixXmlXPathFocus): TLandrixXmlUtf8;
    function EvalAvt(Instr: TXsltInstr; Avt: TXsltAvt; const Focus: TLandrixXmlXPathFocus): TLandrixXmlUtf8;
    function BodyString(Body: TObjectList; const Focus: TLandrixXmlXPathFocus;
      const Mode: TXsltMode; const Separator: TLandrixXmlUtf8): TLandrixXmlUtf8;
    function TemporarySequence(Body: TObjectList; const Focus: TLandrixXmlXPathFocus;
      const Mode: TXsltMode): TLandrixXmlXPathSequence;
    function BodySequence(Body: TObjectList; const BaseUri: TLandrixXmlUtf8; const Focus: TLandrixXmlXPathFocus;
      const Mode: TXsltMode): TLandrixXmlXPathSequence;
    function ContentDocument(Instr: TXsltInstr; const Focus: TLandrixXmlXPathFocus;
      const Mode: TXsltMode): TLandrixXmlXPathSequence;
    function BodyDocument(Body: TObjectList; const BaseUri: TLandrixXmlUtf8; const Focus: TLandrixXmlXPathFocus;
      const Mode: TXsltMode; Into: TReceiver): TLandrixXmlXPathSequence;
    function VariableValue(Instr: TXsltInstr; const BaseUri: TLandrixXmlUtf8; Select: TLandrixXmlXPathExpression;
      Body: TObjectList;
      HasAs: Boolean; const AsType: TLandrixXmlXPathSequenceType; const Name: TLandrixXmlUtf8;
      const Focus: TLandrixXmlXPathFocus; const Mode: TXsltMode): TLandrixXmlXPathSequence;
    procedure Exec(Body: TObjectList; const Focus: TLandrixXmlXPathFocus; Mode: TXsltMode; R: TReceiver);
    procedure ExecInstr(Instr: TXsltInstr; const Focus: TLandrixXmlXPathFocus; Mode: TXsltMode; R: TReceiver);
    procedure LiteralElement(Instr: TXsltInstr; const Focus: TLandrixXmlXPathFocus; Mode: TXsltMode;
      R: TReceiver);
    procedure ComputedName(Instr: TXsltInstr; const Focus: TLandrixXmlXPathFocus; Element: Boolean;
      out Uri, Prefix, Local: TLandrixXmlUtf8);
    procedure CopyInstr(Instr: TXsltInstr; const Focus: TLandrixXmlXPathFocus; Mode: TXsltMode; R: TReceiver);
    procedure CopyFocus(Instr: TXsltInstr; const Focus: TLandrixXmlXPathFocus; Mode: TXsltMode; R: TReceiver);
    procedure ExecCore(Instr: TXsltInstr; const Focus: TLandrixXmlXPathFocus; Mode: TXsltMode; R: TReceiver);
    procedure DoText(Instr: TXsltInstr; const Focus: TLandrixXmlXPathFocus; R: TReceiver);
    procedure DoValueOf(Instr: TXsltInstr; const Focus: TLandrixXmlXPathFocus; Mode: TXsltMode; R: TReceiver);
    procedure DoVariable(Instr: TXsltInstr; const Focus: TLandrixXmlXPathFocus; Mode: TXsltMode);
    function Test(Instr: TXsltInstr; const Focus: TLandrixXmlXPathFocus): Boolean;
    function ChosenBody(Instr: TXsltInstr; const Focus: TLandrixXmlXPathFocus): TObjectList;
    procedure DoForEach(Instr: TXsltInstr; const Focus: TLandrixXmlXPathFocus; Mode: TXsltMode; R: TReceiver);
    procedure DoIterate(Instr: TXsltInstr; const Focus: TLandrixXmlXPathFocus; Mode: TXsltMode; R: TReceiver);
    procedure DoBreak(Instr: TXsltInstr; const Focus: TLandrixXmlXPathFocus; Mode: TXsltMode; R: TReceiver);
    procedure DoNextIteration(Instr: TXsltInstr; const Focus: TLandrixXmlXPathFocus; Mode: TXsltMode);
    procedure DoSequence(Instr: TXsltInstr; const Focus: TLandrixXmlXPathFocus; R: TReceiver);
    procedure DoTypedSequence(Instr: TXsltInstr; const Focus: TLandrixXmlXPathFocus; Mode: TXsltMode; R: TReceiver);
    function ImplicitWritten: Boolean;
    procedure ReadParameterDocument(Instr: TXsltInstr; const Href: TLandrixXmlUtf8; Props: TXPathOutputProperties);
    procedure SeparatedTree(const Items: TLandrixXmlXPathSequence; const Separator: TLandrixXmlUtf8;
      Tree: TLandrixXmlXPathTree; RawProps: TXPathOutputProperties);
    procedure DoMap(Instr: TXsltInstr; const Focus: TLandrixXmlXPathFocus; Mode: TXsltMode; R: TReceiver);
    function SelectOrBody(Instr: TXsltInstr; const Focus: TLandrixXmlXPathFocus;
      Mode: TXsltMode): TLandrixXmlXPathSequence;
    procedure DoMap40(Instr: TXsltInstr; const Focus: TLandrixXmlXPathFocus; Mode: TXsltMode; R: TReceiver);
    procedure DoArray(Instr: TXsltInstr; const Focus: TLandrixXmlXPathFocus; Mode: TXsltMode; R: TReceiver);
    procedure DoArrayMember(Instr: TXsltInstr; const Focus: TLandrixXmlXPathFocus; Mode: TXsltMode; R: TReceiver);
    procedure DoMapEntry(Instr: TXsltInstr; const Focus: TLandrixXmlXPathFocus; Mode: TXsltMode; R: TReceiver);
    function Vacuous(const It: TLandrixXmlXPathItem): Boolean;
    function DeemedEmpty(const It: TLandrixXmlXPathItem): Boolean;
    procedure DoConditional(Instr: TXsltInstr; const Focus: TLandrixXmlXPathFocus; Mode: TXsltMode;
      R: TReceiver);
    function CatchOf(Instr: TXsltInstr; E: ELandrixXmlXPathError; out Uri, Prefix, Local, Description: TLandrixXmlUtf8;
      out Value: TLandrixXmlXPathSequence): TXsltInstr;
    procedure DoTry(Instr: TXsltInstr; const Focus: TLandrixXmlXPathFocus; Mode: TXsltMode; R: TReceiver);
    procedure DoWherePopulated(Instr: TXsltInstr; const Focus: TLandrixXmlXPathFocus; Mode: TXsltMode;
      R: TReceiver);
    procedure DoElement(Instr: TXsltInstr; const Focus: TLandrixXmlXPathFocus; Mode: TXsltMode; R: TReceiver);
    procedure DoAttribute(Instr: TXsltInstr; const Focus: TLandrixXmlXPathFocus; Mode: TXsltMode; R: TReceiver);
    function InstrText(Instr: TXsltInstr; const Focus: TLandrixXmlXPathFocus; Mode: TXsltMode): TLandrixXmlUtf8;
    procedure DoProcessingInstruction(Instr: TXsltInstr; const Focus: TLandrixXmlXPathFocus; Mode: TXsltMode;
      R: TReceiver);
    function MessageDocument(Instr: TXsltInstr; const Focus: TLandrixXmlXPathFocus;
      Mode: TXsltMode): TLandrixXmlXPathSequence;
    procedure DoMessage(Instr: TXsltInstr; const Focus: TLandrixXmlXPathFocus; Mode: TXsltMode);
    procedure DoAssert(Instr: TXsltInstr; const Focus: TLandrixXmlXPathFocus; Mode: TXsltMode);
    procedure DoSourceDocument(Instr: TXsltInstr; const Focus: TLandrixXmlXPathFocus; Mode: TXsltMode;
      R: TReceiver);
    function ContextChecked(T: TXsltTemplate; const Focus: TLandrixXmlXPathFocus): TLandrixXmlXPathFocus;
    procedure DoDocument(Instr: TXsltInstr; const Focus: TLandrixXmlXPathFocus; Mode: TXsltMode; R: TReceiver);
    procedure DoApplyTemplates(Instr: TXsltInstr; const Focus: TLandrixXmlXPathFocus; Mode: TXsltMode;
      R: TReceiver);
    procedure DoUseAttributeSets(Instr: TXsltInstr; const Focus: TLandrixXmlXPathFocus; Mode: TXsltMode;
      R: TReceiver);
    procedure DoNamespace(Instr: TXsltInstr; const Focus: TLandrixXmlXPathFocus; Mode: TXsltMode;
      R: TReceiver);
    procedure DoCallTemplate(Instr: TXsltInstr; const Focus: TLandrixXmlXPathFocus; Mode: TXsltMode;
      R: TReceiver);
    function NumberMatches(Instr: TXsltInstr; Count: Boolean; Node, Model: Integer): Boolean;
    procedure DoNumber(Instr: TXsltInstr; const Focus: TLandrixXmlXPathFocus; R: TReceiver);
    procedure Located(Instr: TXsltInstr; E: ELandrixXmlXPathError);
    function AttributeParam(Instr: TXsltInstr; P: TXsltWithParam;
      const Focus: TLandrixXmlXPathFocus): TLandrixXmlXPathSequence;
    function Supplied(Instr: TXsltInstr; const Focus: TLandrixXmlXPathFocus; Mode: TXsltMode): TSuppliedArray;
    function Tunnelled(Instr: TXsltInstr; const Focus: TLandrixXmlXPathFocus; Mode: TXsltMode): TSuppliedArray;
    procedure ApplyTemplates(Instr: TXsltInstr; const Nodes: TLandrixXmlXPathSequence; Mode: TXsltMode;
      const Params: TSuppliedArray; R: TReceiver; Separated: Boolean = False;
      const Separator: TLandrixXmlUtf8 = '');
    procedure CheckStack(Local: Pointer; const Module: TLandrixXmlUtf8; Line, Column: Integer);
    procedure CheckCopy(Local: Pointer; Depth: Integer);
    procedure RunRule(Instr: TXsltInstr; Rule: TXsltRule; const Focus: TLandrixXmlXPathFocus; Mode: TXsltMode;
      const Params: TSuppliedArray; R: TReceiver);
    procedure Invoke(T: TXsltTemplate; const Focus: TLandrixXmlXPathFocus; Mode: TXsltMode;
      const Params: TSuppliedArray; R: TReceiver);
    procedure InvokeIn(T: TXsltTemplate; const Focus: TLandrixXmlXPathFocus; Mode: TXsltMode;
      const Params: TSuppliedArray; R: TReceiver);
    procedure BindParams(T: TXsltTemplate; const Focus: TLandrixXmlXPathFocus; Mode: TXsltMode;
      const Params: TSuppliedArray);
    procedure TypedBody(T: TXsltTemplate; const Focus: TLandrixXmlXPathFocus; Mode: TXsltMode; R: TReceiver);
    function FindRule(Mode: TXsltMode; const Focus: TLandrixXmlXPathFocus; After: TXsltRule;
      Lowest, Highest: Integer; Same: TXsltRule = nil): TXsltRule;
    procedure PassParams(Instr: TXsltInstr; var Params: TSuppliedArray);
    procedure DoNextMatch(Instr: TXsltInstr; const Focus: TLandrixXmlXPathFocus; Mode: TXsltMode; R: TReceiver);
    procedure DoResultDocument(Instr: TXsltInstr; const Focus: TLandrixXmlXPathFocus; Mode: TXsltMode);
    function CallFunction(T: TXsltTemplate; const Args: array of TLandrixXmlXPathSequence): TLandrixXmlXPathSequence;
    function CallForm(F: TXsltTemplate; const Args: array of TLandrixXmlXPathSequence;
      const Focus: TLandrixXmlXPathFocus): TLandrixXmlXPathSequence;
    function DefaultArgument(T: TXsltTemplate; Index: Integer;
      const Focus: TLandrixXmlXPathFocus): TLandrixXmlXPathSequence;
    function MemoKey(T: TXsltTemplate; const Args: array of TLandrixXmlXPathSequence; out Key: string): Boolean;
    procedure FunctionArgument(P: TXsltInstr; var V: TLandrixXmlXPathSequence);
    procedure FunctionResult(T: TXsltTemplate; var V: TLandrixXmlXPathSequence);
    procedure Remember(const Key: string; var V: TLandrixXmlXPathSequence);
    procedure BuiltIn(Instr: TXsltInstr; const Focus: TLandrixXmlXPathFocus; Mode: TXsltMode;
      const Params: TSuppliedArray; R: TReceiver);
    procedure BuiltInApply(Instr: TXsltInstr; Node: Integer; Attributes: Boolean; Mode: TXsltMode;
      const Params: TSuppliedArray; R: TReceiver);
    procedure BuiltInMembers(Instr: TXsltInstr; const AnArray: TLandrixXmlXPathItem; Mode: TXsltMode;
      const Params: TSuppliedArray; R: TReceiver);
    procedure ApplyDeeper(Instr: TXsltInstr; const Items: TLandrixXmlXPathSequence; Mode: TXsltMode;
      const Params: TSuppliedArray; R: TReceiver);
    procedure BuiltInJNode(Instr: TXsltInstr; const Item: TLandrixXmlXPathItem; Mode: TXsltMode;
      const Params: TSuppliedArray; R: TReceiver);
    function CopiesContent(const Item: TLandrixXmlXPathItem): Boolean;
    function CopiedItems(Instr: TXsltInstr; const Items: TLandrixXmlXPathSequence;
      Mode: TXsltMode): TLandrixXmlXPathSequence;
    function CopiedJNode(Instr: TXsltInstr; const Item: TLandrixXmlXPathItem;
      const Content: TLandrixXmlXPathSequence): TLandrixXmlXPathItem;
    function MergedMap(Instr: TXsltInstr; const Maps, Duplicates: TLandrixXmlXPathSequence;
      Reject: Boolean): TLandrixXmlXPathItem;
    function ArrayOfItems(const Items: TLandrixXmlXPathSequence): TLandrixXmlXPathItem;
    procedure BuiltInItem(Instr: TXsltInstr; const Item: TLandrixXmlXPathItem; Mode: TXsltMode;
      const Params: TSuppliedArray; R: TReceiver);
    procedure ShallowCopy(Instr: TXsltInstr; Node: Integer; Mode: TXsltMode; const Params: TSuppliedArray;
      R: TReceiver);
    procedure CheckAmbiguous(Instr: TXsltInstr; Mode: TXsltMode; const Focus: TLandrixXmlXPathFocus;
      Rule: TXsltRule);
    function CheckInitialMode: TXsltMode;
    procedure DeclareDocumentFunctions(Ctx: TLandrixXmlXPathStaticContext);
    function SuppliedSequence(const V: TXsltSuppliedValue; const Focus: TLandrixXmlXPathFocus;
      Selection: Boolean = False): TLandrixXmlXPathSequence;
    function SuppliedParams(Tunnel: Boolean): TSuppliedArray;
    procedure StartFunction(R: TReceiver);
    procedure BindGlobals;
  public
    constructor Create(Compiled: TXsltCompiled; Settings: TXsltRunSettings; Source: TLandrixXmlXPathTree);
    destructor Destroy; override;
    { a finished tree: owned by the run, added to the evaluator }
    function AddTree(Tree: TLandrixXmlXPathTree; const DocumentUri: TLandrixXmlUtf8 = ''): Integer;
    { all trees so far stay until the end of the run (a node of one of
      them is kept somewhere ReleaseTrees does not look) }
    procedure HoldTrees;
    procedure ReleaseTrees(Start: Integer; const S: TLandrixXmlXPathSequence; First: Integer;
      const More: TSequenceArray);
    function ReceivedItems(R: TReceiver): Integer;
    procedure ReleaseUnused(Start: Integer; R: TReceiver; First: Integer; const More: TSequenceArray);
    procedure MarkTemplate(R: TReceiver);
    procedure ReleaseTemplate(R: TReceiver);
    procedure CopyNode(Node: Integer; R: TReceiver; Ancestors: Integer = -1);
    function AddDocument(T: TLandrixXmlXPathTree; var Raw: TRawDocument): TLandrixXmlXPathSequence;
    function RawParts(Node: Integer): TXPathOutputProperties;
    procedure AddRawText(Node: Integer);
    function IsRawText(Node: Integer): Boolean;
    procedure Start(Target: TLandrixXmlXPathTree);
    function TakeRaw: TLandrixXmlXPathResult;
    property Evaluator: TLandrixXmlXPathEvaluator read FEvaluator;
  end;

function CharacterText(CodePoint: Cardinal): TLandrixXmlUtf8;
var
  One: TLandrixXmlCodePoints;
begin
  One := nil;
  SetLength(One, 1);
  One[0] := Integer(CodePoint);
  Result := LandrixXmlCodePointsToUtf8(One, 0, 1);
end;

function IntegerItem(Value: Integer): TLandrixXmlXPathItem;
begin
  Result.Kind := xikInteger;
  Result.Node := -1;
  Result.Text := '';
  Result.Payload := nil;
  Result.Bits := Value;
end;

function NoFocus: TLandrixXmlXPathFocus;
begin
  Result.Node := -1;
  Result.Item := LandrixXmlXPathEmpty;
  Result.Position := 0;
  Result.Size := 0;
end;

function NodeFocus(Node, Position, Size: Integer): TLandrixXmlXPathFocus;
begin
  Result.Node := Node;
  Result.Item := LandrixXmlXPathEmpty;
  Result.Position := Position;
  Result.Size := Size;
end;

function ItemFocus(const It: TLandrixXmlXPathItem; Position, Size: Integer): TLandrixXmlXPathFocus;
begin
  if It.Kind = xikNode then
    Result := NodeFocus(It.Node, Position, Size)
  else
  begin
    Result.Node := -1;
    Result.Item := LandrixXmlXPathEmpty;
    LandrixXmlXPathAppend(Result.Item, It);
    Result.Position := Position;
    Result.Size := Size;
  end;
end;

{ a sequence of the item It }
function SingleItem(const It: TLandrixXmlXPathItem): TLandrixXmlXPathSequence;
begin
  Result := LandrixXmlXPathEmpty;
  LandrixXmlXPathAppend(Result, It);
end;

{ S itself if it has at most one item, else a sequence of its first item }
function FirstOf(const S: TLandrixXmlXPathSequence): TLandrixXmlXPathSequence;
begin
  if S.Count <= 1 then
    Result := S
  else
  begin
    Result := LandrixXmlXPathEmpty;
    LandrixXmlXPathAppend(Result, S.Items[0]);
  end;
end;

{ S without white space around it }
function Trim8(const S: TLandrixXmlUtf8): TLandrixXmlUtf8;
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

{ A comment's text as XSLT 2.0 (11.6) repairs it: a space after a "-"
  followed by "-" or at the end. }
function CommentText(const S: TLandrixXmlUtf8): TLandrixXmlUtf8;
var
  I: Integer;
begin
  Result := '';
  for I := 1 to Length(S) do
  begin
    Result := Result + Copy(S, I, 1);
    if (S[I] = '-') and ((I = Length(S)) or (S[I + 1] = '-')) then
      Result := Result + ' ';
  end;
end;

{ A processing instruction's text (11.7): "?>" becomes "? >", leading
  white space goes. }
function PIText(const S: TLandrixXmlUtf8): TLandrixXmlUtf8;
var
  I: Integer;
begin
  I := 1;
  while (I <= Length(S)) and (S[I] in [#9, #10, #13, ' ']) do
    Inc(I);
  Result := '';
  while I <= Length(S) do
  begin
    Result := Result + Copy(S, I, 1);
    if (S[I] = '?') and (I < Length(S)) and (S[I + 1] = '>') then
      Result := Result + ' ';
    Inc(I);
  end;
end;

{ --- receivers ------------------------------------------------------------------ }

constructor TReceiver.Create(ARun: TRun);
begin
  inherited Create;
  FRun := ARun;
end;

procedure TReceiver.Item(const It: TLandrixXmlXPathItem; Copy: Boolean);
begin
  if Copy and (It.Kind = xikNode) then
    CopyItem(It)
  else
    AddItem(It);
end;

constructor TRawDocument.Create;
begin
  inherited Create;
  Parts := TXPathOutputProperties.Create;
end;

destructor TRawDocument.Destroy;
begin
  Parts.Free;
  inherited Destroy;
end;

{ disable-output-escaping where Saxon keeps it and this processor cannot
  (FOER0000, located by the instruction that runs) }
procedure RawUnsupported;
begin
  raise ELandrixXmlXPathError.CreateXPathAt(xecUnsupported, 'FOER0000', 'disable-output-escaping for text that ' +
    'is put into a temporary tree or a node built in a sequence is not supported', 0, 0);
end;

procedure TReceiver.RawCharacters(const S: TLandrixXmlUtf8);
begin
  Characters(S);
end;

procedure TReceiver.CDataCharacters(const S: TLandrixXmlUtf8);
begin
  Characters(S);
end;

procedure TReceiver.InheritedNamespaces(var Prefixes, Uris: TLandrixXmlUtf8Array);
begin
  Prefixes := nil;
  Uris := nil;
end;

procedure TReceiver.ForceNamespace(const Prefix, Uri: TLandrixXmlUtf8);
begin
  NamespaceNode(Prefix, Uri);
end;

{ the default implementations ignore their parameter }
{$IFDEF FPC}
  {$PUSH}
  {$WARN 5024 OFF}
{$ENDIF}

procedure TReceiver.SetNextBase(const Uri, AttributeBase: TLandrixXmlUtf8);
begin
end;

procedure TReceiver.SetCopyBase(const Uri: TLandrixXmlUtf8);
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

function TReceiver.KeepsItems: Boolean;
begin
  Result := False;
end;

function TReceiver.IgnoresRaw: Boolean;
begin
  Result := False;
end;

{ the scope; a pending element is completed first (its namespace fixup:
  only called when content follows) }
procedure TTreeReceiver.InheritedNamespaces(var Prefixes, Uris: TLandrixXmlUtf8Array);

  procedure Add(const P, U: TLandrixXmlUtf8);
  var
    K, N: Integer;
  begin
    for K := 0 to Integer(Length(Prefixes)) - 1 do
      if Prefixes[K] = P then
      begin
        Uris[K] := U;
        Exit;
      end;
    N := Integer(Length(Prefixes));
    SetLength(Prefixes, N + 1);
    SetLength(Uris, N + 1);
    Prefixes[N] := P;
    Uris[N] := U;
  end;

var
  I: Integer;
begin
  Prefixes := nil;
  Uris := nil;
  Flush;
  for I := 0 to FScopeCount - 1 do
    Add(FScopePrefixes[I], FScopeUris[I]);
end;

procedure TTreeReceiver.ForceNamespace(const Prefix, Uri: TLandrixXmlUtf8);
var
  N: Integer;
begin
  NamespaceNode(Prefix, Uri);
  N := Integer(Length(FForced));
  SetLength(FForced, N + 1);
  FForced[N] := Prefix;
end;

function TTreeReceiver.IsForced(const Prefix: TLandrixXmlUtf8): Boolean;
var
  I: Integer;
begin
  Result := True;
  for I := 0 to Integer(Length(FForced)) - 1 do
    if FForced[I] = Prefix then
      Exit;
  Result := False;
end;

procedure TSequenceReceiver.InheritedNamespaces(var Prefixes, Uris: TLandrixXmlUtf8Array);
begin
  if FInner <> nil then
    FInner.InheritedNamespaces(Prefixes, Uris)
  else
  begin
    Prefixes := nil;
    Uris := nil;
  end;
end;

procedure TSequenceReceiver.ForceNamespace(const Prefix, Uri: TLandrixXmlUtf8);
begin
  if FInner <> nil then
    FInner.ForceNamespace(Prefix, Uri)
  else
    NamespaceNode(Prefix, Uri);
end;

procedure TReceiver.CopyItem(const It: TLandrixXmlXPathItem);
begin
  AddItem(It);
end;

constructor TTreeReceiver.Create(ARun: TRun; Tree: TLandrixXmlXPathTree; Document: Boolean);
begin
  inherited Create(ARun);
  FTree := Tree;
  FDocument := Document;
  SetLength(FMarks, 16);
end;

function TTreeReceiver.InScope(const Prefix: TLandrixXmlUtf8; out Uri: TLandrixXmlUtf8): Boolean;
var
  I: Integer;
begin
  if Prefix = 'xml' then
  begin
    Uri := LandrixXmlNamespaceXml;
    Result := True;
    Exit;
  end;
  for I := FScopeCount - 1 downto 0 do
    if FScopePrefixes[I] = Prefix then
    begin
      Uri := FScopeUris[I];
      Result := (Uri <> '') or (Prefix = '');
      Exit;
    end;
  Uri := '';
  Result := Prefix = '';
end;

{ the binding of Prefix for the pending element: its declarations, then
  the scope }
function TTreeReceiver.Bound(const Prefix: TLandrixXmlUtf8; out Uri: TLandrixXmlUtf8): Boolean;
var
  I: Integer;
begin
  for I := 0 to Integer(Length(FNsPrefixes)) - 1 do
    if FNsPrefixes[I] = Prefix then
    begin
      Uri := FNsUris[I];
      Result := True;
      Exit;
    end;
  Result := InScope(Prefix, Uri);
end;

procedure TTreeReceiver.Declare(const Prefix, Uri: TLandrixXmlUtf8);
var
  I: Integer;
begin
  for I := 0 to Integer(Length(FNsPrefixes)) - 1 do
    if FNsPrefixes[I] = Prefix then
    begin
      FNsUris[I] := Uri;
      Exit;
    end;
  I := Integer(Length(FNsPrefixes));
  SetLength(FNsPrefixes, I + 1);
  SetLength(FNsUris, I + 1);
  FNsPrefixes[I] := Prefix;
  FNsUris[I] := Uri;
end;

{ whether attribute Index may keep Prefix for Uri: no declaration of the
  element, the element's name or an attribute before it binds the prefix
  to another URI }
function TTreeReceiver.AttrPrefixFree(const Prefix, Uri: TLandrixXmlUtf8; Index: Integer): Boolean;
var
  I: Integer;
begin
  Result := False;
  if (Prefix = 'xml') or (Prefix = 'xmlns') then
    Exit;
  for I := 0 to Integer(Length(FNsPrefixes)) - 1 do
    if (FNsPrefixes[I] = Prefix) and (FNsUris[I] <> Uri) then
      Exit;
  if (Prefix = FPrefix) and (FUri <> Uri) then
    Exit;
  for I := 0 to Index - 1 do
    if (FAttrUris[I] <> '') and (FAttrPrefixes[I] = Prefix) and (FAttrUris[I] <> Uri) then
      Exit;
  Result := True;
end;

{ Whether the pending element cannot bind Prefix to Uri: xml, its own
  declarations, the prefix of its name or of one of its attributes give
  the prefix another URI (an ancestor's binding can be redeclared, as
  Saxon does). }
function TTreeReceiver.Taken(const Prefix, Uri: TLandrixXmlUtf8): Boolean;
var
  I: Integer;
begin
  Result := True;
  if Prefix = 'xml' then
    Exit;
  for I := 0 to Integer(Length(FNsPrefixes)) - 1 do
    if (FNsPrefixes[I] = Prefix) and (FNsUris[I] <> Uri) then
      Exit;
  if (Prefix = FPrefix) and (FUri <> Uri) then
    Exit;
  for I := 0 to FAttrCount - 1 do
    if (FAttrUris[I] <> '') and (FAttrPrefixes[I] = Prefix) and (FAttrUris[I] <> Uri) then
      Exit;
  Result := False;
end;

{ a prefix for Uri the pending element can declare, as Saxon makes one:
  the prefix, "_" and a number from First on (for an attribute without a
  prefix "ns0" itself first) }
function TTreeReceiver.FreePrefix(const Prefix, Uri: TLandrixXmlUtf8; First: Integer): TLandrixXmlUtf8;
var
  N: Integer;
  Base: TLandrixXmlUtf8;
begin
  Base := Prefix;
  { an element without a prefix: _0 on (Saxon) }
  if (Base = '') and (First > 0) then
  begin
    Base := 'ns0';
    Result := Base;
    if not Taken(Result, Uri) then
      Exit;
  end;
  N := First;
  repeat
    Result := Base + '_' + LandrixXmlStringToUtf8(IntToStr(N));
    Inc(N);
  until not Taken(Result, Uri);
end;

procedure TTreeReceiver.Flush;
var
  I, J, N: Integer;
  Uri, P: TLandrixXmlUtf8;
  Prefixes, Uris: TLandrixXmlUtf8Array;
begin
  if not FPending then
    Exit;
  FPending := False;
  { the element's name }
  if FUri = '' then
  begin
    FPrefix := '';
    Bound('', Uri);
    if Uri <> '' then
    begin
      { the undeclaration first, as Saxon writes it (a declaration of the
        default namespace the element was given is replaced) }
      N := 0;
      while (N < Length(FNsPrefixes)) and (FNsPrefixes[N] <> '') do
        Inc(N);
      if N = Length(FNsPrefixes) then
      begin
        SetLength(FNsPrefixes, N + 1);
        SetLength(FNsUris, N + 1);
      end;
      for I := N downto 1 do
      begin
        FNsPrefixes[I] := FNsPrefixes[I - 1];
        FNsUris[I] := FNsUris[I - 1];
      end;
      FNsPrefixes[0] := '';
      FNsUris[0] := '';
    end;
  end
  else if FUri = LandrixXmlNamespaceXml then
    FPrefix := 'xml'
  else if not Bound(FPrefix, Uri) or (Uri <> FUri) then
  begin
    { a prefix the declarations already give another URI: another prefix }
    if FPrefix = 'xml' then
    begin
      FPrefix := 'xml_0';
      if Bound(FPrefix, Uri) and (Uri <> FUri) then
        FPrefix := FreePrefix('xml', FUri, 1);
    end
    else
      for I := 0 to Integer(Length(FNsPrefixes)) - 1 do
        if (FNsPrefixes[I] = FPrefix) and (FNsUris[I] <> FUri) then
        begin
          { an element from _0 on, an attribute from _1 (Saxon) }
          FPrefix := FreePrefix(FPrefix, FUri, 0);
          Break;
        end;
    Declare(FPrefix, FUri);
  end;
  { attributes in a namespace need a prefix bound to it }
  for I := 0 to FAttrCount - 1 do
    if FAttrUris[I] <> '' then
    begin
      if (FAttrPrefixes[I] <> '') and Bound(FAttrPrefixes[I], Uri) and (Uri = FAttrUris[I]) then
        Continue;
      { the attribute's own prefix where nothing binds it otherwise (Saxon),
        else one bound to its URI, else a new one }
      if (FAttrPrefixes[I] <> '') and AttrPrefixFree(FAttrPrefixes[I], FAttrUris[I], I) then
      begin
        Declare(FAttrPrefixes[I], FAttrUris[I]);
        Continue;
      end;
      P := '';
      for J := 0 to Integer(Length(FNsPrefixes)) - 1 do
        if (FNsPrefixes[J] <> '') and (FNsUris[J] = FAttrUris[I]) then
          P := FNsPrefixes[J];
      if P = '' then
        for J := FScopeCount - 1 downto 0 do
          if (FScopePrefixes[J] <> '') and (FScopeUris[J] = FAttrUris[I]) and Bound(FScopePrefixes[J], Uri) and
            (Uri = FAttrUris[I]) then
          begin
            P := FScopePrefixes[J];
            Break;
          end;
      if P = '' then
      begin
        P := FAttrPrefixes[I];
        if (P = '') or Taken(P, FAttrUris[I]) then
          { from the position of the attribute on (Saxon) }
          P := FreePrefix(P, FAttrUris[I], I + 1);
        Declare(P, FAttrUris[I]);
      end;
      FAttrPrefixes[I] := P;
    end
    else
      FAttrPrefixes[I] := '';
  { declarations the scope already has are not repeated }
  Prefixes := nil;
  Uris := nil;
  for I := 0 to Integer(Length(FNsPrefixes)) - 1 do
  begin
    if InScope(FNsPrefixes[I], Uri) and (Uri = FNsUris[I]) and not IsForced(FNsPrefixes[I]) then
      Continue;
    if (FNsPrefixes[I] = '') and (FNsUris[I] = '') and not InScope('', Uri) then
      Continue;
    if (FNsPrefixes[I] = '') and (FNsUris[I] = '') and (Uri = '') then
      Continue;
    N := Integer(Length(Prefixes));
    SetLength(Prefixes, N + 1);
    SetLength(Uris, N + 1);
    Prefixes[N] := FNsPrefixes[I];
    Uris[N] := FNsUris[I];
  end;
  FTree.BuildStartElement(FUri, FPrefix, FLocal);
  for I := 0 to Integer(Length(Prefixes)) - 1 do
    FTree.BuildNamespace(Prefixes[I], Uris[I]);
  for I := 0 to FAttrCount - 1 do
    FTree.BuildAttribute(FAttrUris[I], FAttrPrefixes[I], FAttrLocals[I], FAttrValues[I]);
  { the scope of the element's content }
  if FDepth >= Length(FMarks) then
    SetLength(FMarks, 2 * FDepth + 16);
  FMarks[FDepth - 1] := FScopeCount;
  for I := 0 to Integer(Length(Prefixes)) - 1 do
  begin
    if FScopeCount = Length(FScopePrefixes) then
    begin
      SetLength(FScopePrefixes, 2 * FScopeCount + 8);
      SetLength(FScopeUris, 2 * FScopeCount + 8);
    end;
    FScopePrefixes[FScopeCount] := Prefixes[I];
    FScopeUris[FScopeCount] := Uris[I];
    Inc(FScopeCount);
  end;
  FNsPrefixes := nil;
  FNsUris := nil;
  FForced := nil;
  FAttrCount := 0;
  FAttrHashed := 0;
end;

procedure TTreeReceiver.Content;
begin
  Flush;
  FLastAtomic := False;
  FWritten := True;
end;

procedure TTreeReceiver.StartElement(const Uri, Prefix, Local: TLandrixXmlUtf8);
begin
  Content;
  FPending := True;
  FUri := Uri;
  FPrefix := Prefix;
  FLocal := Local;
  FNsPrefixes := nil;
  FNsUris := nil;
  FAttrCount := 0;
  FAttrHashed := 0;
  Inc(FDepth);
end;

procedure TTreeReceiver.NamespaceNode(const Prefix, Uri: TLandrixXmlUtf8);
var
  Existing: TLandrixXmlUtf8;
  I: Integer;
begin
  if not FPending then
  begin
    { as Attribute }
    if (FDepth = 0) and FAttributesAsText then
    begin
      Characters(Uri);
      Exit;
    end;
    if (FDepth = 0) and FFinalTree then
      raise ELandrixXmlXPathError.CreateXPath('SENR0001', 'a namespace node without an element cannot be serialized');
    if FDepth = 0 then
      raise ELandrixXmlXPathError.CreateXPath('XTDE0420', 'a namespace node without an element');
    raise ELandrixXmlXPathError.CreateXPath('XTDE0410', 'a namespace node after the content of an element');
  end;
  FLastAtomic := False;
  if Prefix = 'xml' then
    Exit;
  if (Prefix = '') and (Uri <> '') and (FUri = '') then
    raise ELandrixXmlXPathError.CreateXPath('XTDE0440', 'a default namespace for an element in no namespace');
  { the element's own declarations decide a clash (the element's name).
    Another URI for the prefix is an error, whatever made the two nodes
    (Saxon difference: namespace-conflict) }
  for I := 0 to Integer(Length(FNsPrefixes)) - 1 do
    if FNsPrefixes[I] = Prefix then
    begin
      Existing := FNsUris[I];
      if Existing <> Uri then
        raise ELandrixXmlXPathError.CreateXPath('XTDE0430', 'two namespace nodes with the prefix "' +
          LandrixXmlUtf8ToString(Prefix) + '"');
      Exit;
    end;
  Declare(Prefix, Uri);
end;

const
  { below this many attributes a linear duplicate check is cheaper }
  AttrHashFrom = 16;

function TTreeReceiver.AttrHash(const Uri, Local: TLandrixXmlUtf8): Cardinal;
begin
  { no namespace: nothing to cache, the cached URI stays }
  if Uri = '' then
  begin
    Result := LandrixXmlHashFinish(LandrixXmlHashBytes(PAnsiChar(Local), Length(Local),
      LandrixXmlHashSalt));
    Exit;
  end;
  if Pointer(Uri) <> Pointer(FHashedUri) then
  begin
    FHashedUri := Uri;
    FHashedUriHash := LandrixXmlHashBytes(PAnsiChar(Uri), Length(Uri), LandrixXmlHashSalt);
  end;
  Result := LandrixXmlHashFinish(LandrixXmlHashBytes(PAnsiChar(Local), Length(Local),
    FHashedUriHash));
end;

function TTreeReceiver.FindAttr(const Uri, Local: TLandrixXmlUtf8): Integer;
var
  Mask, Slot, I: Integer;
begin
  if FAttrHashed = 0 then
  begin
    for I := 0 to FAttrCount - 1 do
      if (FAttrUris[I] = Uri) and (FAttrLocals[I] = Local) then
      begin
        Result := I;
        Exit;
      end;
    Result := -1;
    Exit;
  end;
  Mask := Integer(Length(FAttrSlots)) - 1;
  Slot := Integer(AttrHash(Uri, Local) and Cardinal(Mask));
  while FAttrSlots[Slot] >= 0 do
  begin
    Result := FAttrSlots[Slot];
    if (FAttrLocals[Result] = Local) and (FAttrUris[Result] = Uri) then
      Exit;
    Slot := (Slot + 1) and Mask;
  end;
  Result := -1;
end;

{ enters the attributes not yet in the table, rebuilding it when it is
  half full }
procedure TTreeReceiver.IndexAttrs;
var
  Size, Mask, Slot, I, First: Integer;
begin
  if FAttrCount < AttrHashFrom then
    Exit;
  First := FAttrHashed;
  if (FAttrHashed = 0) or (2 * FAttrCount > Length(FAttrSlots)) then
  begin
    Size := 64;
    while Size < 4 * FAttrCount do
      Size := Size * 2;
    SetLength(FAttrSlots, Size);
    for I := 0 to Size - 1 do
      FAttrSlots[I] := -1;
    First := 0;
  end;
  Mask := Integer(Length(FAttrSlots)) - 1;
  for I := First to FAttrCount - 1 do
  begin
    Slot := Integer(AttrHash(FAttrUris[I], FAttrLocals[I]) and Cardinal(Mask));
    while FAttrSlots[Slot] >= 0 do
      Slot := (Slot + 1) and Mask;
    FAttrSlots[Slot] := I;
  end;
  FAttrHashed := FAttrCount;
end;

procedure TTreeReceiver.Attribute(const Uri, Prefix, Local, Value: TLandrixXmlUtf8);
var
  I: Integer;
begin
  if not FPending then
  begin
    if (FDepth = 0) and FAttributesAsText then
    begin
      Characters(Value);
      Exit;
    end;
    if FDepth = 0 then
    begin
      { as for a function item in a final result tree (Saxon difference:
        result-document-attribute) }
      if FFinalTree then
        raise ELandrixXmlXPathError.CreateXPath('SENR0001', 'an attribute without an element cannot be serialized');
      raise ELandrixXmlXPathError.CreateXPath('XTDE0420', 'an attribute without an element');
    end
    else
      raise ELandrixXmlXPathError.CreateXPath('XTDE0410', 'an attribute after the content of an element');
  end;
  FLastAtomic := False;
  I := FindAttr(Uri, Local);
  if I >= 0 then
  begin
    FAttrPrefixes[I] := Prefix;
    FAttrValues[I] := Value;
    Exit;
  end;
  if FAttrCount = Length(FAttrUris) then
  begin
    SetLength(FAttrUris, 2 * FAttrCount + 8);
    SetLength(FAttrPrefixes, 2 * FAttrCount + 8);
    SetLength(FAttrLocals, 2 * FAttrCount + 8);
    SetLength(FAttrValues, 2 * FAttrCount + 8);
  end;
  FAttrUris[FAttrCount] := Uri;
  FAttrPrefixes[FAttrCount] := Prefix;
  FAttrLocals[FAttrCount] := Local;
  FAttrValues[FAttrCount] := Value;
  Inc(FAttrCount);
  IndexAttrs;
end;

procedure TTreeReceiver.Characters(const S: TLandrixXmlUtf8);
begin
  { an empty text node still separates atomic values (and is written) }
  if S = '' then
  begin
    FLastAtomic := False;
    FWritten := True;
    Exit;
  end;
  Content;
  FTree.BuildText(S);
end;

{ the raw part is recorded with the text node it ends up in (adjacent
  text is merged) }
procedure TTreeReceiver.RawCharacters(const S: TLandrixXmlUtf8);
begin
  if FRawFails and (S <> '') then
    RawUnsupported;
  MarkedCharacters(S, False);
end;

procedure TTreeReceiver.CDataCharacters(const S: TLandrixXmlUtf8);
begin
  MarkedCharacters(S, True);
end;

procedure TTreeReceiver.MarkedCharacters(const S: TLandrixXmlUtf8; CData: Boolean);
var
  N: Integer;
begin
  if (FRawProps = nil) or (S = '') then
  begin
    Characters(S);
    Exit;
  end;
  Content;
  N := FTree.Count;
  FTree.BuildText(S);
  if FTree.Count > N then
    FRawProps.AddRaw(N, 1, Length(S), CData)
  else
    FRawProps.AddRaw(N - 1, FTree.ValueLength(N - 1) - Length(S) + 1, Length(S), CData);
end;

procedure TTreeReceiver.Comment(const S: TLandrixXmlUtf8);
begin
  Content;
  FTree.BuildComment(S);
end;

procedure TTreeReceiver.ProcessingInstruction(const Target, S: TLandrixXmlUtf8);
begin
  Content;
  FTree.BuildProcessingInstruction(Target, S);
end;

procedure TTreeReceiver.EndElement;
begin
  Content;
  FTree.BuildEndElement;
  Dec(FDepth);
  FScopeCount := FMarks[FDepth];
end;

procedure TTreeReceiver.AddItem(const It: TLandrixXmlXPathItem);
var
  S: TLandrixXmlUtf8;
  Members: TLandrixXmlXPathSequence;
  I: Integer;
begin
  { an array: its members, flattened (sequence normalization); a JNode
    of XPath 4.0: its value }
  if It.Kind in [xikArray, xikJNode] then
  begin
    Members := LandrixXmlXPathEmpty;
    LandrixXmlXPathAppend(Members, It);
    Members := LandrixXmlXPathFlattenArrays(FRun.Evaluator, Members);
    for I := 0 to Members.Count - 1 do
      AddItem(Members.Items[I]);
    Exit;
  end;
  if It.Kind in LandrixXmlXPathFunctionItemKinds then
  begin
    { xsl:message: its name as text (the content is implementation-
      dependent; the transformation goes on) }
    if (FDepth = 0) and FAttributesAsText then
    begin
      S := LandrixXmlXPathFunctionItemName(It);
      if FLastAtomic then
        S := ' ' + S;
      FWritten := True;
      Flush;
      FTree.BuildText(S);
      FLastAtomic := True;
      Exit;
    end;
    { the top of a final result is serialized: SENR0001 (as Saxon) }
    if FFinalTree and (FDepth = 0) then
      raise ELandrixXmlXPathError.CreateXPath('SENR0001', 'a function item or map cannot be serialized');
    { XSLT 3.0 5.7.1: no function item (or map) in the content of a node }
    raise ELandrixXmlXPathError.CreateXPath('XTDE0450', 'a function item or map cannot be added to a tree');
  end;
  if It.Kind <> xikNode then
  begin
    S := FRun.Evaluator.ItemString(It);
    FWritten := True;
    if FLastAtomic then
      S := ' ' + S;
    if S <> '' then
    begin
      Flush;
      FTree.BuildText(S);
    end;
    FLastAtomic := True;
    Exit;
  end;
  { a node keeps the atomic values around it apart, also an empty document
    node (Saxon) }
  FLastAtomic := False;
  if FRun.IsRawText(It.Node) and not FRawIgnored then
  begin
    { Saxon keeps it raw in a temporary tree too (implementation-defined) }
    if FRawProps = nil then
      RawUnsupported;
    RawCharacters(FRun.Evaluator.ItemString(It));
  end
  else
  begin
    { the raw text below a document node made for this tree; ignored in a
      temporary one }
    if FRawProps <> nil then
      FRun.FCopyRaw := FRun.RawParts(It.Node);
    FRun.CopyNode(It.Node, Self);
  end;
end;

{ xsl:copy-of: a copy is never raw (Saxon) }
procedure TTreeReceiver.CopyItem(const It: TLandrixXmlXPathItem);
begin
  { an empty document node too, as in AddItem }
  FLastAtomic := False;
  FRun.CopyNode(It.Node, Self);
end;

function TTreeReceiver.Started: Boolean;
begin
  Result := (FTree.Count > 1) or FPending or FWritten;
end;

procedure TTreeReceiver.Finish;
begin
  Flush;
  FTree.EndBuild;
end;

{ whether S starts with a URI scheme (RFC 3986: a letter, then letters,
  digits, "+", "-" or ".", then ":") }
function HasScheme(const S: TLandrixXmlUtf8): Boolean;
var
  I: Integer;
begin
  Result := False;
  if (S = '') or not (S[1] in ['A'..'Z', 'a'..'z']) then
    Exit;
  I := 2;
  while (I <= Length(S)) and (S[I] in ['A'..'Z', 'a'..'z', '0'..'9', '+', '-', '.']) do
    Inc(I);
  Result := (I <= Length(S)) and (S[I] = ':');
end;

{ the xml:base attribute of element N of T (False if it has none) }
function XmlBaseOf(T: TLandrixXmlXPathTree; N: Integer; out Value: TLandrixXmlUtf8): Boolean;
var
  A: Integer;
begin
  Result := True;
  for A := N + 1 to N + T.AttributeCount[N] do
    if (T.LocalNameUtf8(A) = 'base') and (T.NamespaceUriUtf8(A) = LandrixXmlNamespaceXml) then
    begin
      Value := T.ValueUtf8(A);
      Exit;
    end;
  Value := '';
  Result := False;
end;

{ the base URI of the parent of node N of T, else that of T: what the
  xml:base of a node the built-in rules copy is resolved against (no
  instruction gives a static one) }
function ParentBaseUri(T: TLandrixXmlXPathTree; N: Integer): TLandrixXmlUtf8;
begin
  if T.Parent[N] < 0 then
    Result := T.BaseUri
  else if not LandrixXmlXPathNodeBaseUri(T, T.Parent[N], Result) then
    Result := '';
end;

constructor TSequenceReceiver.Create(ARun: TRun);
begin
  inherited Create(ARun);
  FItems := LandrixXmlXPathEmpty;
end;

destructor TSequenceReceiver.Destroy;
begin
  FInner.Free;
  FInnerTree.Free;
  inherited Destroy;
end;

{ a node at the top: a tree of its own }
procedure TSequenceReceiver.SetNextBase(const Uri, AttributeBase: TLandrixXmlUtf8);
begin
  if FInner <> nil then
    Exit;
  FNextBase := Uri;
  FNextAttributeBase := AttributeBase;
  FHasNextBase := True;
end;

procedure TSequenceReceiver.SetCopyBase(const Uri: TLandrixXmlUtf8);
begin
  CopyBase := Uri;
end;

function TSequenceReceiver.KeepsItems: Boolean;
begin
  Result := True;
end;

function TSequenceReceiver.IgnoresRaw: Boolean;
begin
  Result := IgnoreRaw;
end;

procedure TSequenceReceiver.StartNode;
begin
  FTreeBase := BaseUri;
  FTreeAttributeBase := BaseUri;
  if FHasNextBase then
  begin
    FTreeBase := FNextBase;
    FTreeAttributeBase := FNextAttributeBase;
  end;
  FHasNextBase := False;
  FInnerTree := TLandrixXmlXPathTree.Create;
  FInnerTree.BeginBuild(False);
  FInner := TTreeReceiver.Create(FRun, FInnerTree, False);
  FInner.FRawIgnored := IgnoreRaw;
end;

procedure TSequenceReceiver.EndNode;
var
  Base: Integer;
  U: TLandrixXmlUtf8;
  T: TLandrixXmlXPathTree;
begin
  FInner.Finish;
  FInner.Free;
  FInner := nil;
  T := FInnerTree;
  FInnerTree := nil;
  { a parentless attribute, text, comment or processing instruction has
    no base URI }
  if (T.Count > 0) and (T.Kind[0] in [xnkElement, xnkDocument]) then
    { an element of xsl:copy with an xml:base attribute: that value resolved
      against the static base URI of the xsl:copy (XSLT 3.0 11.9.1), not
      against the base URI of the original; base-uri() does it (Saxon
      difference: copy-relative-base) }
    if (T.Kind[0] = xnkElement) and (FTreeAttributeBase <> FTreeBase) and XmlBaseOf(T, 0, U) then
      T.BaseUri := FTreeAttributeBase
    else
      T.BaseUri := FTreeBase;
  Base := FRun.AddTree(T);
  LandrixXmlXPathAppend(FItems, LandrixXmlXPathNodeItem(Base).Items[0]);
end;

procedure TSequenceReceiver.StartElement(const Uri, Prefix, Local: TLandrixXmlUtf8);
begin
  if FInner = nil then
    StartNode;
  FInner.StartElement(Uri, Prefix, Local);
end;

procedure TSequenceReceiver.NamespaceNode(const Prefix, Uri: TLandrixXmlUtf8);
begin
  if FInner <> nil then
    FInner.NamespaceNode(Prefix, Uri)
  else
    { a node of its own, without a parent }
    LandrixXmlXPathAppend(FItems, LandrixXmlXPathNodeItem(FRun.Evaluator.AddNamespaceNode(Prefix, Uri)).Items[0]);
end;

procedure TSequenceReceiver.Attribute(const Uri, Prefix, Local, Value: TLandrixXmlUtf8);
begin
  if FInner <> nil then
  begin
    FInner.Attribute(Uri, Prefix, Local, Value);
    Exit;
  end;
  StartNode;
  FInnerTree.BuildAttribute(Uri, Prefix, Local, Value);
  EndNode;
end;

procedure TSequenceReceiver.Characters(const S: TLandrixXmlUtf8);
begin
  if FInner <> nil then
  begin
    FInner.Characters(S);
    Exit;
  end;
  StartNode;
  FInnerTree.BuildText(S);
  EndNode;
end;

{ a raw text node at the top of the sequence is remembered (inside a node
  being built the text is not raw) }
procedure TSequenceReceiver.RawCharacters(const S: TLandrixXmlUtf8);
begin
  { Saxon keeps it raw in a node built in a sequence (implementation-defined) }
  if (FInner <> nil) and (S <> '') and not IgnoreRaw then
    RawUnsupported;
  Characters(S);
  if (FInner = nil) and (S <> '') and (FItems.Count > 0) and (FItems.Items[FItems.Count - 1].Kind = xikNode) then
    FRun.AddRawText(FItems.Items[FItems.Count - 1].Node);
end;

procedure TSequenceReceiver.Comment(const S: TLandrixXmlUtf8);
begin
  if FInner <> nil then
  begin
    FInner.Comment(S);
    Exit;
  end;
  StartNode;
  FInnerTree.BuildComment(S);
  EndNode;
end;

procedure TSequenceReceiver.ProcessingInstruction(const Target, S: TLandrixXmlUtf8);
begin
  if FInner <> nil then
  begin
    FInner.ProcessingInstruction(Target, S);
    Exit;
  end;
  StartNode;
  FInnerTree.BuildProcessingInstruction(Target, S);
  EndNode;
end;

procedure TSequenceReceiver.EndElement;
begin
  FInner.EndElement;
  if FInner.Depth = 0 then
    EndNode;
end;

procedure TSequenceReceiver.AddItem(const It: TLandrixXmlXPathItem);
begin
  if FInner <> nil then
    FInner.AddItem(It)
  else
    LandrixXmlXPathAppend(FItems, It);
end;

procedure TSequenceReceiver.CopyItem(const It: TLandrixXmlXPathItem);
var
  U: TLandrixXmlUtf8;
  T: TLandrixXmlXPathTree;
  Builder: TTreeReceiver;
  B: Integer;
  Tree: TLandrixXmlXPathTree;
begin
  if FInner <> nil then
  begin
    FInner.CopyItem(It);
    Exit;
  end;
  if It.Node >= LandrixXmlXPathNamespaceBase then
  begin
    FRun.CopyNode(It.Node, Self);
    Exit;
  end;
  Tree := FRun.Evaluator.TreeOfNode(It.Node, B);
  { an attribute, text, comment or processing instruction: a tree of its
    own through this receiver }
  if not (Tree.Kind[It.Node - B] in [xnkDocument, xnkElement]) then
  begin
    B := FItems.Count;
    FRun.CopyNode(It.Node, Self);
    if FRun.FCopyAccumulators and (FItems.Count = B + 1) and (FItems.Items[B].Kind = xikNode) then
      FRun.NoteCopy(FItems.Items[B].Node, It.Node);
    Exit;
  end;
  { a copy: a new tree (a document stays a document) }
  T := TLandrixXmlXPathTree.Create;
  try
    T.BeginBuild(Tree.Kind[It.Node - B] = xnkDocument);
    Builder := TTreeReceiver.Create(FRun, T, Tree.Kind[It.Node - B] = xnkDocument);
    try
      FRun.CopyNode(It.Node, Builder);
      Builder.Finish;
    finally
      Builder.Free;
    end;
    { the original's base URI; with a copied xml:base, that value resolved
      against the static base of the xsl:copy-of (XSLT 3.0 11.9.2), once:
      the tree has the static base and base-uri() applies the copied
      attribute to it (Saxon resolves it and applies the attribute once
      more. Saxon difference: copy-relative-base) }
    if (Tree.Kind[It.Node - B] = xnkElement) and XmlBaseOf(Tree, It.Node - B, U) then
      T.BaseUri := CopyBase
    else if LandrixXmlXPathNodeBaseUri(Tree, It.Node - B, U) then
      T.BaseUri := U;
  except
    T.Free;
    raise;
  end;
  B := FRun.AddTree(T);
  if FRun.FCopyAccumulators then
    FRun.NoteCopy(B, It.Node);
  LandrixXmlXPathAppend(FItems, LandrixXmlXPathNodeItem(B).Items[0]);
end;

{ --- buffers: xsl:on-empty, xsl:on-non-empty, xsl:where-populated ------------------- }

constructor TBufferReceiver.Create(ARun: TRun; ATarget: TReceiver);
begin
  inherited Create(ARun);
  FTarget := ATarget;
end;

function TBufferReceiver.Add(Kind: TBufferEventKind): Integer;
begin
  if FCount >= Length(FEvents) then
    SetLength(FEvents, 2 * FCount + 8);
  Result := FCount;
  FEvents[Result].Kind := Kind;
  Inc(FCount);
end;

procedure TBufferReceiver.StartElement(const Uri, Prefix, Local: TLandrixXmlUtf8);
var
  N: Integer;
begin
  Inc(FDepth);
  if FPassing then
    FTarget.StartElement(Uri, Prefix, Local)
  else
  begin
    N := Add(bekStartElement);
    FEvents[N].A := Uri;
    FEvents[N].B := Prefix;
    FEvents[N].C := Local;
  end;
end;

procedure TBufferReceiver.NamespaceNode(const Prefix, Uri: TLandrixXmlUtf8);
var
  N: Integer;
begin
  if FPassing then
    FTarget.NamespaceNode(Prefix, Uri)
  else
  begin
    N := Add(bekNamespaceNode);
    FEvents[N].A := Prefix;
    FEvents[N].B := Uri;
  end;
end;

procedure TBufferReceiver.ForceNamespace(const Prefix, Uri: TLandrixXmlUtf8);
var
  N: Integer;
begin
  if FPassing then
    FTarget.ForceNamespace(Prefix, Uri)
  else
  begin
    N := Add(bekForceNamespace);
    FEvents[N].A := Prefix;
    FEvents[N].B := Uri;
  end;
end;

procedure TBufferReceiver.Attribute(const Uri, Prefix, Local, Value: TLandrixXmlUtf8);
var
  N: Integer;
begin
  if FPassing then
    FTarget.Attribute(Uri, Prefix, Local, Value)
  else
  begin
    N := Add(bekAttribute);
    FEvents[N].A := Uri;
    FEvents[N].B := Prefix;
    FEvents[N].C := Local;
    FEvents[N].D := Value;
  end;
end;

procedure TBufferReceiver.Characters(const S: TLandrixXmlUtf8);
var
  N: Integer;
begin
  if FPassing then
    FTarget.Characters(S)
  else
  begin
    N := Add(bekCharacters);
    FEvents[N].A := S;
  end;
end;

procedure TBufferReceiver.RawCharacters(const S: TLandrixXmlUtf8);
var
  N: Integer;
begin
  if FPassing then
    FTarget.RawCharacters(S)
  else
  begin
    N := Add(bekRawCharacters);
    FEvents[N].A := S;
  end;
end;

procedure TBufferReceiver.CDataCharacters(const S: TLandrixXmlUtf8);
var
  N: Integer;
begin
  if FPassing then
    FTarget.CDataCharacters(S)
  else
  begin
    N := Add(bekCDataCharacters);
    FEvents[N].A := S;
  end;
end;

procedure TBufferReceiver.Comment(const S: TLandrixXmlUtf8);
var
  N: Integer;
begin
  if FPassing then
    FTarget.Comment(S)
  else
  begin
    N := Add(bekComment);
    FEvents[N].A := S;
  end;
end;

procedure TBufferReceiver.ProcessingInstruction(const Target, S: TLandrixXmlUtf8);
var
  N: Integer;
begin
  if FPassing then
    FTarget.ProcessingInstruction(Target, S)
  else
  begin
    N := Add(bekProcessingInstruction);
    FEvents[N].A := Target;
    FEvents[N].B := S;
  end;
end;

procedure TBufferReceiver.EndElement;
begin
  Dec(FDepth);
  if FPassing then
    FTarget.EndElement
  else
    Add(bekEndElement);
end;

procedure TBufferReceiver.AddItem(const It: TLandrixXmlXPathItem);
var
  N: Integer;
begin
  if FPassing then
    FTarget.AddItem(It)
  else
  begin
    N := Add(bekAddItem);
    FEvents[N].Item := It;
    FEvents[N].NoNamespaces := FRun.FNoNamespaces;
    FEvents[N].CopyAccumulators := FRun.FCopyAccumulators;
  end;
end;

procedure TBufferReceiver.CopyItem(const It: TLandrixXmlXPathItem);
var
  N: Integer;
begin
  if FPassing then
    FTarget.CopyItem(It)
  else
  begin
    N := Add(bekCopyItem);
    FEvents[N].Item := It;
    FEvents[N].NoNamespaces := FRun.FNoNamespaces;
    FEvents[N].CopyAccumulators := FRun.FCopyAccumulators;
  end;
end;

procedure TBufferReceiver.SetNextBase(const Uri, AttributeBase: TLandrixXmlUtf8);
var
  N: Integer;
begin
  if FPassing then
    FTarget.SetNextBase(Uri, AttributeBase)
  else
  begin
    N := Add(bekNextBase);
    FEvents[N].A := Uri;
    FEvents[N].B := AttributeBase;
  end;
end;

procedure TBufferReceiver.SetCopyBase(const Uri: TLandrixXmlUtf8);
var
  N: Integer;
begin
  if FPassing then
    FTarget.SetCopyBase(Uri)
  else
  begin
    N := Add(bekCopyBase);
    FEvents[N].A := Uri;
  end;
end;

function TBufferReceiver.KeepsItems: Boolean;
begin
  Result := FTarget.KeepsItems;
end;

function TBufferReceiver.IgnoresRaw: Boolean;
begin
  Result := FTarget.IgnoresRaw;
end;

{ Target's namespaces and those of the elements kept that are still open
  (their names, namespace nodes and attribute prefixes; the namespace
  fixup of Target may still give one of them another prefix) }
procedure TBufferReceiver.InheritedNamespaces(var Prefixes, Uris: TLandrixXmlUtf8Array);
var
  Levels: array of Integer;
  NsPrefixes, NsUris: TLandrixXmlUtf8Array;
  I, J, K, N, Level: Integer;

  procedure Put(const P, U: TLandrixXmlUtf8);
  begin
    if N >= Length(Levels) then
    begin
      SetLength(Levels, 2 * N + 4);
      SetLength(NsPrefixes, 2 * N + 4);
      SetLength(NsUris, 2 * N + 4);
    end;
    Levels[N] := Level;
    NsPrefixes[N] := P;
    NsUris[N] := U;
    Inc(N);
  end;

begin
  FTarget.InheritedNamespaces(Prefixes, Uris);
  if FPassing or (FDepth = 0) then
    Exit;
  Levels := nil;
  NsPrefixes := nil;
  NsUris := nil;
  N := 0;
  Level := 0;
  for I := 0 to FCount - 1 do
    case FEvents[I].Kind of
      bekStartElement:
        begin
          Inc(Level);
          Put(FEvents[I].B, FEvents[I].A);
        end;
      bekNamespaceNode, bekForceNamespace:
        if Level > 0 then
          Put(FEvents[I].A, FEvents[I].B);
      bekAttribute:
        if (Level > 0) and (FEvents[I].B <> '') then
          Put(FEvents[I].B, FEvents[I].A);
      bekEndElement:
        begin
          while (N > 0) and (Levels[N - 1] = Level) do
            Dec(N);
          Dec(Level);
        end;
    else
      { the other events declare no namespace }
    end;
  for I := 0 to N - 1 do
  begin
    K := -1;
    for J := 0 to Integer(Length(Prefixes)) - 1 do
      if Prefixes[J] = NsPrefixes[I] then
        K := J;
    if K < 0 then
    begin
      K := Integer(Length(Prefixes));
      SetLength(Prefixes, K + 1);
      SetLength(Uris, K + 1);
      Prefixes[K] := NsPrefixes[I];
    end;
    Uris[K] := NsUris[I];
  end;
end;

{ --- TMethodReceiver ------------------------------------------------------- }

constructor TMethodReceiver.Create(ARun: TRun; ATree: TTreeReceiver; const ABaseUri: TLandrixXmlUtf8);
begin
  inherited Create(ARun, ATree);
  FPassing := True;
  FTree := ATree;
  FBaseUri := ABaseUri;
end;

destructor TMethodReceiver.Destroy;
begin
  FItems.Free;
  inherited Destroy;
end;

procedure TMethodReceiver.Choose(const It: TLandrixXmlXPathItem);
begin
  if (FItems <> nil) or not (It.Kind in [xikMap, xikArray, xikJNode]) or FTree.Started then
    Exit;
  FItems := TSequenceReceiver.Create(FRun);
  FItems.BaseUri := FBaseUri;
  FTarget := FItems;
end;

procedure TMethodReceiver.AddItem(const It: TLandrixXmlXPathItem);
begin
  Choose(It);
  inherited AddItem(It);
end;

procedure TMethodReceiver.CopyItem(const It: TLandrixXmlXPathItem);
begin
  Choose(It);
  inherited CopyItem(It);
end;

procedure TBufferReceiver.AddCall(Index: Integer);
var
  N: Integer;
begin
  N := Add(bekCall);
  FEvents[N].Index := Index;
end;

function TBufferReceiver.IsCall(I: Integer): Boolean;
begin
  Result := FEvents[I].Kind = bekCall;
end;

function TBufferReceiver.CallIndex(I: Integer): Integer;
begin
  Result := FEvents[I].Index;
end;

procedure TBufferReceiver.Replay(I: Integer);
var
  Saved, SavedAccumulators: Boolean;
begin
  case FEvents[I].Kind of
    bekStartElement:
      FTarget.StartElement(FEvents[I].A, FEvents[I].B, FEvents[I].C);
    bekNamespaceNode:
      FTarget.NamespaceNode(FEvents[I].A, FEvents[I].B);
    bekForceNamespace:
      FTarget.ForceNamespace(FEvents[I].A, FEvents[I].B);
    bekAttribute:
      FTarget.Attribute(FEvents[I].A, FEvents[I].B, FEvents[I].C, FEvents[I].D);
    bekCharacters:
      FTarget.Characters(FEvents[I].A);
    bekRawCharacters:
      FTarget.RawCharacters(FEvents[I].A);
    bekCDataCharacters:
      FTarget.CDataCharacters(FEvents[I].A);
    bekComment:
      FTarget.Comment(FEvents[I].A);
    bekProcessingInstruction:
      FTarget.ProcessingInstruction(FEvents[I].A, FEvents[I].B);
    bekEndElement:
      FTarget.EndElement;
    bekAddItem, bekCopyItem:
      begin
        Saved := FRun.FNoNamespaces;
        SavedAccumulators := FRun.FCopyAccumulators;
        FRun.FNoNamespaces := FEvents[I].NoNamespaces;
        FRun.FCopyAccumulators := FEvents[I].CopyAccumulators;
        try
          if FEvents[I].Kind = bekAddItem then
            FTarget.AddItem(FEvents[I].Item)
          else
            FTarget.CopyItem(FEvents[I].Item);
        finally
          FRun.FNoNamespaces := Saved;
          FRun.FCopyAccumulators := SavedAccumulators;
        end;
      end;
    bekNextBase:
      FTarget.SetNextBase(FEvents[I].A, FEvents[I].B);
    bekCopyBase:
      FTarget.SetCopyBase(FEvents[I].A);
  else
    { bekCall: run by the owner }
  end;
end;

procedure TBufferReceiver.Commit;
var
  I: Integer;
begin
  for I := 0 to FCount - 1 do
    Replay(I);
  Discard;
end;

procedure TBufferReceiver.Discard;
begin
  FEvents := nil;
  FCount := 0;
end;

{ --- xsl:try -------------------------------------------------------------------- }

procedure AttributeAfterContent;
begin
  raise ELandrixXmlXPathError.CreateXPath('XTDE0410', 'an attribute after the content of an element');
end;

{ the checks of TTreeReceiver.NamespaceNode }
procedure TTryReceiver.CheckNamespace(const Prefix, Uri: TLandrixXmlUtf8);
var
  I: Integer;
begin
  if not FEmpty then
    raise ELandrixXmlXPathError.CreateXPath('XTDE0410', 'a namespace node after the content of an element');
  if Prefix = 'xml' then
    Exit;
  if (Prefix = '') and (Uri <> '') and FNoNamespace then
    raise ELandrixXmlXPathError.CreateXPath('XTDE0440', 'a default namespace for an element in no namespace');
  for I := 0 to FNsCount - 1 do
    if FNsPrefixes[I] = Prefix then
    begin
      if FNsUris[I] <> Uri then
        raise ELandrixXmlXPathError.CreateXPath('XTDE0430', 'two namespace nodes with the prefix "' +
          LandrixXmlUtf8ToString(Prefix) + '"');
      Exit;
    end;
  if FNsCount = Length(FNsPrefixes) then
  begin
    SetLength(FNsPrefixes, 2 * FNsCount + 8);
    SetLength(FNsUris, 2 * FNsCount + 8);
  end;
  FNsPrefixes[FNsCount] := Prefix;
  FNsUris[FNsCount] := Uri;
  Inc(FNsCount);
end;

{ the checks of TTreeReceiver.AddItem, and whether the item is content }
procedure TTryReceiver.CheckItem(const It: TLandrixXmlXPathItem);
var
  T: TLandrixXmlXPathTree;
  Members: TLandrixXmlXPathSequence;
  B, I: Integer;
begin
  if It.Kind in [xikArray, xikJNode] then
  begin
    Members := LandrixXmlXPathEmpty;
    LandrixXmlXPathAppend(Members, It);
    Members := LandrixXmlXPathFlattenArrays(FRun.Evaluator, Members);
    for I := 0 to Members.Count - 1 do
      CheckItem(Members.Items[I]);
  end
  else if It.Kind in LandrixXmlXPathFunctionItemKinds then
    raise ELandrixXmlXPathError.CreateXPath('XTDE0450', 'a function item or map cannot be added to a tree')
  else if (It.Kind = xikNode) and (It.Node >= LandrixXmlXPathNamespaceBase) then
  begin
    FLastAtomic := False;
    CheckNamespace(FRun.Evaluator.NamespacePrefix(It.Node), FRun.Evaluator.NamespaceUri(It.Node));
  end
  else if It.Kind = xikNode then
  begin
    T := FRun.Evaluator.TreeOfNode(It.Node, B);
    FLastAtomic := False;
    case T.Kind[It.Node - B] of
      xnkAttribute:
        if not FEmpty then
          AttributeAfterContent;
      xnkDocument:
        if T.FirstChild(It.Node - B) >= 0 then
          FEmpty := False;
      { a zero-length text node adds nothing }
      xnkText:
        if T.ValueUtf8(It.Node - B) <> '' then
          FEmpty := False;
    else
      FEmpty := False;
    end;
  end
  else if FEmpty then
  begin
    { two atomic values are separated by a space }
    if FLastAtomic or (FRun.Evaluator.ItemString(It) <> '') then
      FEmpty := False;
    FLastAtomic := True;
  end;
end;

procedure TTryReceiver.StartElement(const Uri, Prefix, Local: TLandrixXmlUtf8);
begin
  inherited StartElement(Uri, Prefix, Local);
  FEmpty := True;
  FNoNamespace := Uri = '';
  FNsCount := 0;
  FLastAtomic := False;
end;

procedure TTryReceiver.NamespaceNode(const Prefix, Uri: TLandrixXmlUtf8);
begin
  if FDepth > 0 then
    CheckNamespace(Prefix, Uri);
  FLastAtomic := False;
  inherited NamespaceNode(Prefix, Uri);
end;

procedure TTryReceiver.ForceNamespace(const Prefix, Uri: TLandrixXmlUtf8);
begin
  if FDepth > 0 then
    CheckNamespace(Prefix, Uri);
  inherited ForceNamespace(Prefix, Uri);
end;

procedure TTryReceiver.Attribute(const Uri, Prefix, Local, Value: TLandrixXmlUtf8);
begin
  if (FDepth > 0) and not FEmpty then
    AttributeAfterContent;
  FLastAtomic := False;
  inherited Attribute(Uri, Prefix, Local, Value);
end;

procedure TTryReceiver.Characters(const S: TLandrixXmlUtf8);
begin
  FLastAtomic := False;
  if S <> '' then
    FEmpty := False;
  inherited Characters(S);
end;

procedure TTryReceiver.RawCharacters(const S: TLandrixXmlUtf8);
begin
  FLastAtomic := False;
  if S <> '' then
    FEmpty := False;
  inherited RawCharacters(S);
end;

procedure TTryReceiver.CDataCharacters(const S: TLandrixXmlUtf8);
begin
  FLastAtomic := False;
  if S <> '' then
    FEmpty := False;
  inherited CDataCharacters(S);
end;

procedure TTryReceiver.Comment(const S: TLandrixXmlUtf8);
begin
  FEmpty := False;
  inherited Comment(S);
end;

procedure TTryReceiver.ProcessingInstruction(const Target, S: TLandrixXmlUtf8);
begin
  FEmpty := False;
  inherited ProcessingInstruction(Target, S);
end;

procedure TTryReceiver.EndElement;
begin
  { the element is content of its parent }
  FEmpty := False;
  inherited EndElement;
end;

procedure TTryReceiver.AddItem(const It: TLandrixXmlXPathItem);
begin
  if FDepth > 0 then
    CheckItem(It);
  inherited AddItem(It);
end;

procedure TTryReceiver.CopyItem(const It: TLandrixXmlXPathItem);
begin
  if FDepth > 0 then
    CheckItem(It);
  inherited CopyItem(It);
end;

{ the first non-vacuous item at the top: the events kept so far (vacuous
  items) are passed on, the others pass at once; not with a call kept }
procedure TConditionalReceiver.Top(NonVacuous: Boolean);
begin
  if NonVacuous and not FFound then
  begin
    FFound := True;
    if FCalls = 0 then
    begin
      Commit;
      FPassing := True;
    end;
  end;
end;

procedure TConditionalReceiver.StartElement(const Uri, Prefix, Local: TLandrixXmlUtf8);
begin
  if FDepth = 0 then
    Top(True);
  inherited StartElement(Uri, Prefix, Local);
end;

procedure TConditionalReceiver.NamespaceNode(const Prefix, Uri: TLandrixXmlUtf8);
begin
  if FDepth = 0 then
    Top(True);
  inherited NamespaceNode(Prefix, Uri);
end;

procedure TConditionalReceiver.ForceNamespace(const Prefix, Uri: TLandrixXmlUtf8);
begin
  if FDepth = 0 then
    Top(True);
  inherited ForceNamespace(Prefix, Uri);
end;

procedure TConditionalReceiver.Attribute(const Uri, Prefix, Local, Value: TLandrixXmlUtf8);
begin
  if FDepth = 0 then
    Top(True);
  inherited Attribute(Uri, Prefix, Local, Value);
end;

{ a zero-length text node is vacuous }
procedure TConditionalReceiver.Characters(const S: TLandrixXmlUtf8);
begin
  if FDepth = 0 then
    Top(S <> '');
  inherited Characters(S);
end;

procedure TConditionalReceiver.RawCharacters(const S: TLandrixXmlUtf8);
begin
  if FDepth = 0 then
    Top(S <> '');
  inherited RawCharacters(S);
end;

procedure TConditionalReceiver.CDataCharacters(const S: TLandrixXmlUtf8);
begin
  if FDepth = 0 then
    Top(S <> '');
  inherited CDataCharacters(S);
end;

procedure TConditionalReceiver.Comment(const S: TLandrixXmlUtf8);
begin
  if FDepth = 0 then
    Top(True);
  inherited Comment(S);
end;

procedure TConditionalReceiver.ProcessingInstruction(const Target, S: TLandrixXmlUtf8);
begin
  if FDepth = 0 then
    Top(True);
  inherited ProcessingInstruction(Target, S);
end;

procedure TConditionalReceiver.AddItem(const It: TLandrixXmlXPathItem);
begin
  if (FDepth = 0) and not FFound then
    Top(not FRun.Vacuous(It));
  inherited AddItem(It);
end;

procedure TConditionalReceiver.CopyItem(const It: TLandrixXmlXPathItem);
begin
  if (FDepth = 0) and not FFound then
    Top(not FRun.Vacuous(It));
  inherited CopyItem(It);
end;

{ the element kept has a child: it is passed on, and its content passes }
procedure TPopulatedReceiver.Promote;
begin
  if not FPassing then
  begin
    Commit;
    FPassing := True;
  end;
end;

{ whether It (in the element kept) makes a child of it (as TTreeReceiver
  adds it: an array flattened, an atomic value after another one
  separated by a space, a document by its children) }
function TPopulatedReceiver.IsChild(const It: TLandrixXmlXPathItem): Boolean;
var
  Members: TLandrixXmlXPathSequence;
  T: TLandrixXmlXPathTree;
  I, Base: Integer;
begin
  Result := True;
  if It.Kind in [xikArray, xikJNode] then
  begin
    { a child only from a member (none from [], [()] or ['']; a
      zero-length string after another atomic value still makes the space
      between them). Saxon difference: where-populated-array }
    Members := LandrixXmlXPathEmpty;
    LandrixXmlXPathAppend(Members, It);
    Members := LandrixXmlXPathFlattenArrays(FRun.Evaluator, Members);
    for I := 0 to Members.Count - 1 do
      if IsChild(Members.Items[I]) then
        Exit;
    Result := False;
  end
  else if It.Kind in LandrixXmlXPathFunctionItemKinds then
    { not allowed in a tree: Target raises the error }
    Exit
  else if It.Kind = xikNode then
  begin
    FLastAtomic := False;
    if It.Node >= LandrixXmlXPathNamespaceBase then
    begin
      Result := False;
      Exit;
    end;
    T := FRun.Evaluator.TreeOfNode(It.Node, Base);
    I := It.Node - Base;
    case T.Kind[I] of
      xnkDocument:
        Result := T.FirstChild(I) >= 0;
      xnkAttribute:
        Result := False;
      xnkText:
        Result := T.ValueUtf8(I) <> '';
    else
      { any other node is a child }
    end;
  end
  else
  begin
    { a zero-length string makes a zero-length text node, which is no
      child, unless a space separates it from an atomic value before it.
      Saxon difference: where-populated-atomic }
    Result := FLastAtomic or (FRun.Evaluator.ItemString(It) <> '');
    FLastAtomic := True;
  end;
end;

procedure TPopulatedReceiver.StartElement(const Uri, Prefix, Local: TLandrixXmlUtf8);
begin
  if FDepth = 0 then
    FLastAtomic := False
  else
    Promote;
  inherited StartElement(Uri, Prefix, Local);
end;

{ at the top: an item, kept with the events before it (base URIs) or
  dropped with them }
procedure TPopulatedReceiver.NamespaceNode(const Prefix, Uri: TLandrixXmlUtf8);
begin
  inherited NamespaceNode(Prefix, Uri);
  if FDepth = 0 then
  begin
    if Uri = '' then
      Discard
    else
      Commit;
  end;
end;

procedure TPopulatedReceiver.ForceNamespace(const Prefix, Uri: TLandrixXmlUtf8);
begin
  inherited ForceNamespace(Prefix, Uri);
  if FDepth = 0 then
  begin
    if Uri = '' then
      Discard
    else
      Commit;
  end;
end;

procedure TPopulatedReceiver.Attribute(const Uri, Prefix, Local, Value: TLandrixXmlUtf8);
begin
  inherited Attribute(Uri, Prefix, Local, Value);
  if FDepth = 0 then
  begin
    if Value = '' then
      Discard
    else
      Commit;
  end;
end;

procedure TPopulatedReceiver.Characters(const S: TLandrixXmlUtf8);
begin
  if (FDepth > 0) and not FPassing then
  begin
    if S <> '' then
      Promote
    else
      FLastAtomic := False;
  end;
  inherited Characters(S);
  if FDepth = 0 then
  begin
    if S = '' then
      Discard
    else
      Commit;
  end;
end;

procedure TPopulatedReceiver.RawCharacters(const S: TLandrixXmlUtf8);
begin
  if (FDepth > 0) and not FPassing then
  begin
    if S <> '' then
      Promote
    else
      FLastAtomic := False;
  end;
  inherited RawCharacters(S);
  if FDepth = 0 then
  begin
    if S = '' then
      Discard
    else
      Commit;
  end;
end;

procedure TPopulatedReceiver.CDataCharacters(const S: TLandrixXmlUtf8);
begin
  if (FDepth > 0) and not FPassing then
  begin
    if S <> '' then
      Promote
    else
      FLastAtomic := False;
  end;
  inherited CDataCharacters(S);
  if FDepth = 0 then
  begin
    if S = '' then
      Discard
    else
      Commit;
  end;
end;

{ in the element kept, a comment or processing instruction is a child,
  also an empty one (only an element or document node without children
  is deemed empty for that element). Saxon difference:
  where-populated-empty-node }
procedure TPopulatedReceiver.Comment(const S: TLandrixXmlUtf8);
begin
  if FDepth > 0 then
    Promote;
  inherited Comment(S);
  if FDepth = 0 then
  begin
    if S = '' then
      Discard
    else
      Commit;
  end;
end;

procedure TPopulatedReceiver.ProcessingInstruction(const Target, S: TLandrixXmlUtf8);
begin
  if FDepth > 0 then
    Promote;
  inherited ProcessingInstruction(Target, S);
  if FDepth = 0 then
  begin
    if S = '' then
      Discard
    else
      Commit;
  end;
end;

{ the element at the top ends: dropped without a child }
procedure TPopulatedReceiver.EndElement;
begin
  if (FDepth = 1) and not FPassing then
  begin
    Discard;
    FDepth := 0;
    Exit;
  end;
  inherited EndElement;
  if FDepth = 0 then
    FPassing := False;
end;

procedure TPopulatedReceiver.AddItem(const It: TLandrixXmlXPathItem);
begin
  if (FDepth > 0) and not FPassing and IsChild(It) then
    Promote;
  inherited AddItem(It);
  if FDepth = 0 then
  begin
    if FRun.DeemedEmpty(It) then
      Discard
    else
      Commit;
  end;
end;

procedure TPopulatedReceiver.CopyItem(const It: TLandrixXmlXPathItem);
begin
  if (FDepth > 0) and not FPassing and IsChild(It) then
    Promote;
  inherited CopyItem(It);
  if FDepth = 0 then
  begin
    if FRun.DeemedEmpty(It) then
      Discard
    else
      Commit;
  end;
end;

{ the base for all copies that follow, not of the next item alone: at the
  top it is not dropped with an item deemed empty }
procedure TPopulatedReceiver.SetCopyBase(const Uri: TLandrixXmlUtf8);
begin
  if FDepth = 0 then
    FTarget.SetCopyBase(Uri)
  else
    inherited SetCopyBase(Uri);
end;

{ asked where content follows (a copy without its namespaces): the element
  kept has a child }
procedure TPopulatedReceiver.InheritedNamespaces(var Prefixes, Uris: TLandrixXmlUtf8Array);
begin
  if FDepth > 0 then
    Promote;
  inherited InheritedNamespaces(Prefixes, Uris);
end;

{ --- the run ------------------------------------------------------------------------ }


type
  { The sort keys of the items of one sort (xsl:sort, XSLT 2.0 13.1) or
    one merge (xsl:merge-key, XSLT 3.0 15.5): what the attributes of the
    keys say (evaluated when it is created, not per item, or Given by
    xsl:merge, which has evaluated them to compare its merge sources:
    five values per key, see TRun.DoMerge), the key values of each item
    (Evaluate) and their comparison. An empty key comes first,
    then NaN. }
  TSortKeyValues = array of TLandrixXmlUtf8;

  TSortKeys = class
  private
    FGiven: TSortKeyValues;
    FRun: TRun;
    FList: TObjectList;
    FKeyCount: Integer;
    FKeys: array of TLandrixXmlXPathItems;
    FEmpty: array of array of Boolean;
    FDescending: array of Boolean;
    FCaseOrder, FDataType: array of Integer;
    { the collations }
    FColl: array of TLandrixXmlXPathCollation;
    { the order of lang (nil: none): FKeys has the sort keys of the
      strings then, FTexts with a case-order the strings themselves }
    FCollators: array of TLandrixXmlCollator;
    FTexts: array of TSortKeyValues;
    { XSLT 4.0: the values of a key after the first one, and their FTexts
      (nil: no item has more than one) }
    FMore, FMoreTexts: array of TSequenceArray;
    FTemp: TSortOrder;
    procedure Settings(const Focus: TLandrixXmlXPathFocus);
    procedure Prepare(K: Integer; var It: TLandrixXmlXPathItem; out Text: TLandrixXmlUtf8);
    function CompareItems(J: Integer; const A, B: TLandrixXmlXPathItem;
      const TextA, TextB: TLandrixXmlUtf8): Integer;
    function CompareMore(J, A, B: Integer): Integer;
  public
    { the items in their order: as they came (SetCount), then as Sort
      leaves them }
    Idx: TSortOrder;
    { KeepRaw: the atomized key values of each item, xs:untypedAtomic
      ones as xs:string (the values of all its keys in one sequence) }
    KeepRaw: Boolean;
    Raw: TSequenceArray;
    { and where the values of each key end in Raw }
    RawEnds: array of TSortOrder;
    { what key values that cannot be compared raise, and where (nil: at
      the key) }
    ErrorCode: string;
    Where: TXsltInstr;
    constructor Create(Run: TRun; List: TObjectList; const Focus: TLandrixXmlXPathFocus;
      const Given: TSortKeyValues);
    destructor Destroy; override;
    procedure SetCount(N: Integer);
    procedure Evaluate(I: Integer; List: TObjectList; const F: TLandrixXmlXPathFocus; Mode: TXsltMode);
    function Compare(A, B: Integer): Integer;
    procedure Sort(Lo, Hi: Integer);
  end;

  { the node numbers of one key value }
  TKeyNodes = class
  public
    Nodes: array of Integer;
    Count: Integer;
    { the nodes as a sequence in document order, each once (made by the
      first key() call that returns just them; Items is exactly as long
      as the sequence, so appending to a copy of the record never writes
      into the items kept here) }
    Sequence: TLandrixXmlXPathSequence;
    HasSequence: Boolean;
    { XSLT 4.0: the first value, xs:untypedAtomic as xs:string }
    Sample: TLandrixXmlXPathItem;
    { the last key() call that found the value }
    FoundBy: Int64;
    procedure Add(Node: Integer);
  end;

  { the index of a key in one tree: key value -> TKeyNodes. The key value
    is AtomKey (a composite key: CompositeKey), but numbers are equal as
    eq has it: two integers or decimals exactly, else as xs:double. So a
    node has its number D (xs:double) as nD (an integer or decimal D
    gives exactly), as dD (xs:double or xs:float) or, for an integer or
    decimal with more digits than an xs:double is sure to keep, as eX (X
    exactly) and as xD. Saxon difference: key-long-number }
  TKeyIndex = class
  public
    Key: TXsltKey;
    Root: Integer;
    { being built (a use expression that needs the same key: XTDE0640) }
    Building: Boolean;
    Map: TXsltStringList;
    { it has a dD, an eX }
    HasDouble, HasLong: Boolean;
    { it may have namespace nodes }
    Namespaces: Boolean;
    { the types an untyped value of key() is cast to: one for every
      kind of typed value in the index (KeyCastKind) }
    Casts: set of TLandrixXmlXPathItemKind;
    constructor Create;
    destructor Destroy; override;
  end;

type
  { the values of an accumulator for the nodes of one tree (XSLT 3.0
    18.2.4), by the number of the node in the tree (none for an
    attribute): after the first visit (Pre) and after the second (Post).
    Building: being computed (a rule that asks for a value of the same
    accumulator in the tree: XTDE3400). Failed: the initial value or a
    rule raised the error ErrorCode, ErrorXPath, ErrorText, and the
    traversal ended there: at the second (FailPost) or first visit of
    the node FailNode, -1 for the initial value and for XTDE3400, which
    is an error of the accumulator as a whole. The values of the visits
    before stay, a call for a later one raises the error (XSLT 3.0
    18.2.5; see TRun.AccumulatorValues and Depends) }
  TAccumulatorValues = class
  public
    Accumulator: TXsltAccumulator;
    Building: Boolean;
    Failed: Boolean;
    FailNode: Integer;
    FailPost: Boolean;
    ErrorCode: TLandrixXmlErrorCode;
    ErrorXPath: string;
    ErrorText: string;
    { the error has a place in the stylesheet (ELandrixXmlXsltError) }
    ErrorPlaced: Boolean;
    ErrorModule: TLandrixXmlUtf8;
    ErrorLine, ErrorColumn: Integer;
    { it came from fn:error or from xsl:message terminate="yes": what
      xsl:catch needs (RaisedMessage and so on of the evaluator, and
      FMessageError and so on of the run) }
    ErrorRaised, ErrorOfMessage: Boolean;
    RaisedMessage: string;
    RaisedDescription: TLandrixXmlUtf8;
    RaisedCodeUri, RaisedCodePrefix, RaisedCodeLocal: TLandrixXmlUtf8;
    RaisedValue: TLandrixXmlXPathSequence;
    Pre, Post: array of TLandrixXmlXPathSequence;
    { the value of a visit of Node (a node of the tree T) comes from the
      failed computation }
    function Depends(T: TLandrixXmlXPathTree; Node: Integer; APost: Boolean): Boolean;
  end;

  { the accumulators of one tree: the values computed so far
    (TAccumulatorValues, owned); Restricted: only the accumulators in
    Allowed are applicable (XSLT 3.0 18.2.2; else all are); the nodes
    copied from another tree with their accumulator values (18.2.10):
    Counts[I] nodes from Firsts[I] on (numbers in the tree) stand for the
    nodes from Origins[I] on (a node number of the evaluator) }
  TAccumulatorTree = class
  public
    Values: TObjectList;
    Restricted: Boolean;
    Allowed: TList;
    Firsts, Counts, Origins: array of Integer;
    RangeCount: Integer;
    constructor Create;
    destructor Destroy; override;
  end;

constructor TAccumulatorTree.Create;
begin
  inherited Create;
  Values := TObjectList.Create;
  Allowed := TList.Create;
end;

destructor TAccumulatorTree.Destroy;
begin
  Values.Free;
  Allowed.Free;
  inherited Destroy;
end;

procedure TKeyNodes.Add(Node: Integer);
begin
  if (Count > 0) and (Nodes[Count - 1] = Node) then
    Exit;
  if Count = Length(Nodes) then
    SetLength(Nodes, 2 * Count + 4);
  Nodes[Count] := Node;
  Inc(Count);
end;

constructor TKeyIndex.Create;
begin
  inherited Create;
  Map := TXsltStringList.Create;
  Map.CaseSensitive := True;
  Map.Sorted := True;
end;

destructor TKeyIndex.Destroy;
var
  I: Integer;
begin
  for I := 0 to Integer(Map.Count) - 1 do
    Map.Objects[I].Free;
  Map.Free;
  inherited Destroy;
end;

{ the code of an XSLT error made from the XPath error E: a limit stays a
  limit (xecLimit), the rest is xecXslt }
function XsltCodeOf(E: ELandrixXmlError): TLandrixXmlErrorCode;
begin
  if E.Code = xecLimit then
    Result := xecLimit
  else
    Result := xecXslt;
end;

{ the error code of a declaration whose type does not match (Code: its
  XTTE code): XPTY0004 for a function item of another arity (function
  coercion, as Saxon reports it) }
function DeclarationCode(E: ELandrixXmlXPathError; const Code: string): string;
begin
  { a coercion error, and FOTY0013 of atomizing a map or function item
    (also inside an array), keep their code, as in Saxon; so does
    fn:error() in the integrity constraint of a record type }
  if (E is ELandrixXmlXPathCoercionError) or (E is ELandrixXmlXPathRaised) or (E.XPathCode = 'FOTY0013') then
    Result := E.XPathCode
  else
    Result := Code;
end;

const
  { the signatures of the XSLT functions as function items (XSLT 3.0 and
    F&O 3.1; checked with Saxon in tests/data/xslt/function-types), by
    tag; '' for the internal one }
  XsltSignatures: array[0..XfnFixedCount - 1] of string = (
    '',
    'function() as item()',
    'function(xs:dateTime?, xs:string) as xs:string?',
    'function(xs:dateTime?, xs:string, xs:string?, xs:string?, xs:string?) as xs:string?',
    'function(xs:date?, xs:string) as xs:string?',
    'function(xs:date?, xs:string, xs:string?, xs:string?, xs:string?) as xs:string?',
    'function(xs:time?, xs:string) as xs:string?',
    'function(xs:time?, xs:string, xs:string?, xs:string?, xs:string?) as xs:string?',
    'function() as item()*',
    'function() as xs:anyAtomicType*',
    'function() as xs:string',
    'function(node()?) as xs:string',
    'function(xs:string, xs:anyAtomicType*) as node()*',
    'function(xs:string, xs:anyAtomicType*, node()) as node()*',
    'function(xs:numeric?, xs:string) as xs:string',
    'function(xs:numeric?, xs:string, xs:string?) as xs:string',
    'function(xs:string) as xs:string',
    'function(xs:string) as xs:boolean',
    'function(xs:string, xs:integer) as xs:boolean',
    'function(xs:string) as xs:boolean',
    'function(xs:integer) as xs:string',
    'function() as item()',
    'function(item()*) as item()*',
    'function() as item()',
    'function(item()*) as item()*',
    'function() as xs:anyURI?',
    'function() as xs:QName*',
    'function(xs:string?) as xs:boolean',
    'function(xs:string) as xs:boolean',
    'function(xs:string) as xs:anyURI',
    'function(xs:string, node()) as xs:anyURI',
    'function(xs:string) as xs:string',
    'function(xs:string, node()) as xs:string',
    'function(xs:string) as item()*',
    'function(xs:string) as item()*',
    'function() as item()*',
    'function(xs:string) as item()*',
    'function() as xs:anyAtomicType*',
    'function(item()*) as item()*',
    'function(item()*) as item()*',
    { those of XSLT 4.0: XsltSignatures40 }
    '', '', '', '', '', '', '');
  { the same for the functions of each module (doc, document and the
    others resolve against its base URI) }
  XsltModuleSignatures: array[0..XfnPerModule - 1] of string = (
    'function(xs:string?) as document-node()?',
    'function(xs:string?) as xs:boolean',
    'function(item()*) as node()*',
    'function(item()*, node()) as node()*',
    'function(xs:string?) as xs:string?',
    'function(xs:string?, xs:string) as xs:string?',
    'function(xs:string?) as xs:boolean',
    'function(xs:string?, xs:string) as xs:boolean',
    'function(xs:string?) as xs:string*',
    'function(xs:string?, xs:string) as xs:string*',
    'function(xs:string?) as item()?',
    'function(xs:string?, map(*)) as item()?');

type
  TXsltSignature40 = record
    Tag: Integer;
    Text: string;
  end;

const
  { the signatures of XSLT 4.0 that differ }
  XsltSignatures40: array[0..23] of TXsltSignature40 = (
    (Tag: XfnKey2; Text: 'function((xs:string | xs:QName), xs:anyAtomicType*) as node()*'),
    (Tag: XfnKey3; Text: 'function((xs:string | xs:QName), xs:anyAtomicType*, node()) as node()*'),
    (Tag: XfnFormatNumber3; Text: 'function(xs:numeric?, xs:string, (xs:string | map(*))?) as xs:string'),
    (Tag: XfnSystemProperty; Text: 'function((xs:string | xs:QName)) as xs:string'),
    (Tag: XfnFunctionAvailable1; Text: 'function((xs:string | xs:QName)) as xs:boolean'),
    (Tag: XfnFunctionAvailable2; Text: 'function((xs:string | xs:QName), xs:integer?) as xs:boolean'),
    (Tag: XfnElementAvailable; Text: 'function((xs:string | xs:QName)) as xs:boolean'),
    (Tag: XfnTypeAvailable; Text: 'function((xs:string | xs:QName)) as xs:boolean'),
    (Tag: XfnAccumulatorBefore; Text: 'function((xs:string | xs:QName)) as item()*'),
    (Tag: XfnAccumulatorAfter; Text: 'function((xs:string | xs:QName)) as item()*'),
    (Tag: XfnCurrentMergeGroup1; Text: 'function(xs:string?) as item()*'),
    (Tag: XfnRegexGroup; Text: 'function((xs:integer | xs:string)) as xs:string'),
    (Tag: XfnApplyTemplates1; Text: 'function(item()*) as item()*'),
    (Tag: XfnApplyTemplates2; Text: 'function(item()*, map(*)?) as item()*'),
    (Tag: XfnMapForKey1; Text: 'function((xs:string | xs:QName)) as map(xs:anyAtomicType, node()*)'),
    (Tag: XfnMapForKey2; Text: 'function((xs:string | xs:QName), (document-node() | element())?) as ' +
      'map(xs:anyAtomicType, node()*)'),
    (Tag: XfnRegexGroups; Text: 'function() as map((xs:integer | xs:string), fn:captured-group-record)'),
    (Tag: XfnCharacterMap; Text: 'function(xs:QName) as map(xs:string, xs:string)?'),
    (Tag: XfnCurrentMergeKeyArray; Text: 'function() as array(xs:anyAtomicType*)'),
    { of every module }
    (Tag: XfnFixedCount + XfnDocument2; Text: 'function(item()*, (map(*) | node())?) as node()*'),
    (Tag: XfnFixedCount + XfnUnparsedText2; Text: 'function(xs:string?, (xs:string | map(*))?) as xs:string?'),
    (Tag: XfnFixedCount + XfnUnparsedTextAvailable2; Text: 'function(xs:string?, (xs:string | map(*))?) as xs:boolean'),
    (Tag: XfnFixedCount + XfnUnparsedTextLines2; Text: 'function(xs:string?, (xs:string | map(*))?) as xs:string*'),
    (Tag: XfnFixedCount + XfnJsonDoc2; Text: 'function(xs:string?, map(*)?) as item()?'));

var
  XsltSignatureTypes40: array[Low(XsltSignatures40)..High(XsltSignatures40)] of TLandrixXmlXPathSequenceType;
  { the two tables parsed once, when the unit is initialized (read only
    afterwards, so the transformations of several threads share them);
    the fixed functions first, Declared False for '' }
  XsltSignatureTypes: array[0..XfnFixedCount + XfnPerModule - 1] of TLandrixXmlXPathSequenceType;

{ into a local table first: an error leaves the global one empty (the
  local one is freed with the frame) }
procedure ParseXsltSignatures;
var
  Ctx: TLandrixXmlXPathStaticContext;
  I: Integer;
  Text: string;
  Types: array[0..XfnFixedCount + XfnPerModule - 1] of TLandrixXmlXPathSequenceType;
begin
  Ctx := TLandrixXmlXPathStaticContext.Create;
  try
    Ctx.Profile := xppXPath31;
    for I := Low(XsltSignatureTypes) to High(XsltSignatureTypes) do
    begin
      if I < XfnFixedCount then
        Text := XsltSignatures[I]
      else
        Text := XsltModuleSignatures[I - XfnFixedCount];
      if Text = '' then
        Types[I].Declared := False
      else
        Types[I] := LandrixXmlXPathParseSequenceType(LandrixXmlStringToUtf8(Text), Ctx);
    end;
    Ctx.Profile := xppXPath40;
    for I := Low(XsltSignatures40) to High(XsltSignatures40) do
      XsltSignatureTypes40[I] := LandrixXmlXPathParseSequenceType(LandrixXmlStringToUtf8(XsltSignatures40[I].Text),
        Ctx);
  finally
    Ctx.Free;
  end;
  for I := Low(Types) to High(Types) do
    XsltSignatureTypes[I] := Types[I];
end;

{ The signature of the function of Tag as function item: the declared
  types of a stylesheet function (no "as": item()*), the table above for
  the others. }
procedure TRun.SetSignature(Def: TLandrixXmlXPathFunctionDef; Tag: Integer);
var
  T: TXsltTemplate;
  P: TXsltInstr;
  F: TLandrixXmlXPathSequenceType;
  I, N: Integer;
begin
  if Tag >= FC.UserFunctionBase then
  begin
    T := TXsltTemplate(FC.UserFunctions[Tag - FC.UserFunctionBase]);
    N := Integer(T.Params.Count);
    if T.MainFunction <> nil then
    begin
      N := T.FormArity;
      T := T.MainFunction;
    end;
    SetLength(Def.ParamTypes, N);
    for I := 0 to N - 1 do
    begin
      P := TXsltInstr(T.Params[I]);
      if P.HasAs then
        Def.ParamTypes[I] := P.AsType
      else
        Def.ParamTypes[I].Declared := False;
    end;
    if T.HasAs then
      Def.ResultType := T.AsType;
    Exit;
  end;
  if Tag >= XfnFixedCount then
    Tag := XfnFixedCount + (Tag - XfnFixedCount) mod XfnPerModule;
  F := XsltSignatureTypes[Tag];
  if FC.Xslt40 then
    for I := Low(XsltSignatures40) to High(XsltSignatures40) do
      if XsltSignatures40[I].Tag = Tag then
        F := XsltSignatureTypes40[I];
  if not F.Declared then
    Exit;
  N := LandrixXmlXPathTypePartCount(F) - 1;
  SetLength(Def.ParamTypes, N);
  for I := 0 to N - 1 do
    Def.ParamTypes[I] := LandrixXmlXPathTypePart(F, I);
  Def.ResultType := LandrixXmlXPathTypePart(F, N);
end;

constructor TRun.Create(Compiled: TXsltCompiled; Settings: TXsltRunSettings; Source: TLandrixXmlXPathTree);
var
  I: Integer;
  Def: TLandrixXmlXPathFunctionDef;
  Ctx: TLandrixXmlXPathStaticContext;
begin
  inherited Create;
  { CheckStack while stripping the source (Start sets it again) }
  FStackBase := @I;
  FC := Compiled;
  FSettings := Settings;
  FTrees := TObjectList.Create;
  FResults := TObjectList.Create;
  { URIs are compared as written (ordinal, case matters) }
  FResultUris := TXsltStringList.Create;
  FResultUris.CaseSensitive := True;
  FResultUris.Sorted := True;
  FReadUris := TXsltStringList.Create;
  FReadUris.CaseSensitive := True;
  FReadUris.Sorted := True;
  FReadUris.Duplicates := dupIgnore;
  FDefs := TObjectList.Create;
  FFunctions := TList.Create;
  FParamExprs := TObjectList.Create;
  FDocUris := TXsltStringList.Create;
  FDocUris.CaseSensitive := True;
  FDocUris.Sorted := True;
  FTextUris := TXsltStringList.Create;
  FTextUris.CaseSensitive := True;
  FTextUris.Sorted := True;
  FCached := TObjectList.Create;
  FResolver := Settings.Resolver;
  if FResolver = nil then
  begin
    FResolver := TLandrixXmlXsltResolver.Create;
    FOwnResolver := True;
  end;
  FSource := Source;
  FGivenSource := Source;
  if FSource = nil then
  begin
    FEmpty := TLandrixXmlXPathTree.Create;
    FSource := FEmpty;
  end
  else if FC.HasStrip then
  begin
    FStripped := StrippedCopy(Source, FC);
    FSource := FStripped;
  end;
  FEvaluator := TLandrixXmlXPathEvaluator.Create(FSource);
  if FC.Xslt40 then
  begin
    FEvaluator.OnHostCapture := Capture;
    FEvaluator.OnHostText := TextResource;
    FEvaluator.OnHostDocument := HostDocument;
    FEvaluator.RecordDefs := FC.Records;
    FEvaluator.OnHostField := FieldValue;
    FEvaluator.OnHostWhere := RecordAllowed;
  end;
  FTrue := TLandrixXmlXPathExpression.Create('true()', nil);
  FAnyUriExpr := TLandrixXmlXPathExpression.Create('xs:anyURI(.)', nil);
  FNumberExpr := TLandrixXmlXPathExpression.Create('number(.)', nil);
  FDoubleExpr := TLandrixXmlXPathExpression.Create('xs:double(.)', nil);
  FTimes100Expr := TLandrixXmlXPathExpression.Create('. * 100', nil);
  FTimes1000Expr := TLandrixXmlXPathExpression.Create('. * 1000', nil);
  { the Saxon profile: it has the year 0 }
  Ctx := TLandrixXmlXPathStaticContext.Create;
  try
    if FC.Xslt40 then
    begin
      Ctx.Profile := xppXPath40;
      FRules40 := TLandrixXmlXPathExpression.Create('()', Ctx);
      FEvaluator.HostExpression := FRules40;
      FEvaluator.HostProperties := XsltSystemPropertyItems(FSettings.AllowEvaluate);
    end;
    Ctx.Profile := xppXPath31;
    FKeyNormExpr := TLandrixXmlXPathExpression.Create(
      'if (. instance of xs:QName) then concat(''{'', namespace-uri-from-QName(.), ''}'', local-name-from-QName(.)) ' +
      { a value without a time zone has the implicit one, as in eq; a time
        is compared as a dateTime of one day (23:00:00-05:00 is not 04:00:00Z) }
      'else if (. instance of xs:dateTime) ' +
      'then string(adjust-dateTime-to-timezone(adjust-dateTime-to-timezone(.), xs:dayTimeDuration(''PT0S''))) ' +
      'else if (. instance of xs:date) ' +
      'then string(adjust-dateTime-to-timezone(adjust-dateTime-to-timezone(xs:dateTime(.)), ' +
      'xs:dayTimeDuration(''PT0S''))) ' +
      'else if (. instance of xs:time) ' +
      'then string(adjust-dateTime-to-timezone(adjust-dateTime-to-timezone(dateTime(xs:date(''1972-12-31''), .)), ' +
      'xs:dayTimeDuration(''PT0S''))) ' +
      { a Gregorian value: the dateTime it starts at (F&O 3.1 9.4: the year
        1972, its December for a day) }
      'else string(adjust-dateTime-to-timezone(adjust-dateTime-to-timezone(xs:dateTime(' +
      'if (. instance of xs:gYear) then replace(string(.), ''^(-?[0-9]+)(.*)$'', ''$1-01-01T00:00:00$2'') ' +
      'else if (. instance of xs:gYearMonth) ' +
      'then replace(string(.), ''^(-?[0-9]+-[0-9][0-9])(.*)$'', ''$1-01T00:00:00$2'') ' +
      'else if (. instance of xs:gMonthDay) ' +
      'then replace(string(.), ''^--([0-9][0-9]-[0-9][0-9])(.*)$'', ''1972-$1T00:00:00$2'') ' +
      'else if (. instance of xs:gDay) then replace(string(.), ''^---([0-9][0-9])(.*)$'', ''1972-12-$1T00:00:00$2'') ' +
      'else replace(string(.), ''^--([0-9][0-9])(.*)$'', ''1972-$1-01T00:00:00$2''))), ' +
      'xs:dayTimeDuration(''PT0S'')))', Ctx);
  finally
    Ctx.Free;
  end;
  FKeyIndexes := TObjectList.Create;
  FRoundExpr := TLandrixXmlXPathExpression.Create(
    { an integer or decimal of any size exactly, not as a double }
    'if (. instance of xs:decimal) then (if (round(.) lt 0) then -1 else round(.)) ' +
    'else if (not(round(number(.)) ge 0) or number(.) eq xs:double(''INF'')) then -1 ' +
    'else round(number(.))', nil);
  FDateTypes[xdkDateTime] := LandrixXmlXPathParseSequenceType('xs:dateTime?', nil);
  FDateTypes[xdkDate] := LandrixXmlXPathParseSequenceType('xs:date?', nil);
  FDateTypes[xdkTime] := LandrixXmlXPathParseSequenceType('xs:time?', nil);
  FStringType := LandrixXmlXPathParseSequenceType('xs:string', nil);
  FIntegerType := LandrixXmlXPathParseSequenceType('xs:integer', nil);
  FOptionalStringType := LandrixXmlXPathParseSequenceType('xs:string?', nil);
  FStringsType := LandrixXmlXPathParseSequenceType('xs:string*', nil);
  FFalse := TLandrixXmlXPathExpression.Create('false()', nil);
  { one definition per function of the static contexts, in their order }
  for I := 0 to Integer(Length(FC.FunctionNames)) - 1 do
  begin
    Def := TLandrixXmlXPathFunctionDef.Create;
    Def.Name := LandrixXmlUtf8ToString(XsltClarkOf(FC.FunctionUris[I], FC.FunctionNames[I]));
    Def.Host := Host;
    Def.Tag := I;
    SetSignature(Def, I);
    FDefs.Add(Def);
    FFunctions.Add(Def);
  end;
  FEvaluator.Functions := FFunctions;
  FEvaluator.MaxDepth := Settings.MaxDepth;
  { one budget for the run: the evaluator counts from where the run
    started (FStackBase, set again in Start), as CheckStack does in Host
    and at template and function calls }
  FEvaluator.MaxStackBytes := Settings.MaxStackBytes;
  FEvaluator.StackBase := PAnsiChar(FStackBase);
  FEvaluator.ImplicitTimeZone := Settings.ImplicitTimeZone;
  if Settings.HasClock then
    FEvaluator.CurrentDateTime := Settings.Clock;
  FAccumulatorCount := Integer(FC.Accumulators.Count);
  for I := 0 to Integer(FC.Parts.Count) - 1 do
    Inc(FAccumulatorCount, Integer(TXsltCompiled(FC.Parts[I]).Accumulators.Count));
end;

destructor TRun.Destroy;
var
  I: Integer;
  Kind: TLandrixXmlXPathItemKind;
begin
  for I := 0 to Integer(Length(FAccumulatorTrees)) - 1 do
    FAccumulatorTrees[I].Free;
  if FOwnResolver then
    FResolver.Free;
  FDocUris.Free;
  FTextUris.Free;
  FCached.Free;
  FMemoKeys.Free;
  FMemoEntries.Free;
  FRawDocuments.Free;
  ClearEvalCache;
  FEvalContexts.Free;
  FEvaluator.Free;
  FTrue.Free;
  FAnyUriExpr.Free;
  FRoundExpr.Free;
  FNumberExpr.Free;
  FDoubleExpr.Free;
  FKeyNormExpr.Free;
  FRules40.Free;
  FFloatExpr.Free;
  FBase64Expr.Free;
  for Kind := Low(TLandrixXmlXPathItemKind) to High(TLandrixXmlXPathItemKind) do
    FKeyCastExprs[Kind].Free;
  FTimes100Expr.Free;
  FTimes1000Expr.Free;
  FJNodeAncestors.Free;
  FJNodeSiblings.Free;
  FJNodeBefore.Free;
  FKeyIndexes.Free;
  FFalse.Free;
  FJsonExprs[0].Free;
  FJsonExprs[1].Free;
  FParamExprs.Free;
  FFunctions.Free;
  FDefs.Free;
  FTrees.Free;
  FPrincipal.Free;
  FPrincipalProps.Free;
  FResultUris.Free;
  FReadUris.Free;
  FResults.Free;
  FEmpty.Free;
  FStripped.Free;
  inherited Destroy;
end;

{ The resolver's answer; a resource it finds but cannot open (a locked
  file, no read permission) is not available either }
function TRun.OpenResource(Kind: TLandrixXmlXsltResourceKind; const Base, Href: TLandrixXmlUtf8;
  out Uri: TLandrixXmlUtf8; out Content: TStream): Boolean;
begin
  Uri := '';
  Content := nil;
  try
    Result := FResolver.Resolve(Kind, Base, Href, Uri, Content);
  except
    on EStreamError do
    begin
      Content := nil;
      Result := False;
    end;
    on EInOutError do
    begin
      Content := nil;
      Result := False;
    end;
  end;
end;

{ The keys of the caches of documents and text resources. One result
  per exact call: the key of a call (CallKey: Base and Href as given)
  holds its outcome, also a failure, so that a repeated call gives the
  same answer without asking the resolver again. Any other call asks the
  resolver; a resource it finds under a non-empty URI is read once and
  shared by every call the resolver answers with that URI (UriKey,
  successes only). A failure (none found, a stream or parse error) and a
  resource under an empty URI stand for their call only. The prefixes
  keep the two kinds apart (and xsl:source-document with a
  use-accumulators list that is not all accumulators has a prefix of
  its own, see DoSourceDocument: its document is read again). }
function CallKey(const Href, Base: TLandrixXmlUtf8): string;
begin
  Result := 'c' + IntToStr(Length(Base)) + ':' + LandrixXmlUtf8ToKey(Base) + LandrixXmlUtf8ToKey(Href);
end;

function UriKey(const Uri: TLandrixXmlUtf8): string;
begin
  Result := 'u' + LandrixXmlUtf8ToKey(Uri);
end;

{ the entry kept under Key in List (sorted), nil if there is none }
function TRun.Cached(List: TStringList; const Key: string): TCachedResource;
var
  I: Integer;
begin
  if List.Find(Key, I) then
    Result := TCachedResource(List.Objects[I])
  else
    Result := nil;
end;

{ keeps Entry (owned by FCached) under Key in List; Entry }
function TRun.Cache(List: TStringList; const Key: string; Entry: TCachedResource): TCachedResource;
begin
  List.AddObject(Key, Entry);
  Result := Entry;
end;

{ Whether an xsl:result-document has written the document Uri in this
  run (or is writing it): XSLT 3.0 25.2 forbids to read it with doc(),
  document(), xsl:source-document or xsl:merge, XTDE1500; for
  doc-available() (Available) it is not available. Text resources
  (unparsed-text(), json-doc()), parameter documents, the source document
  and the stylesheet modules are not checked.
  Saxon difference: read-after-write-code }
function TRun.IsWritten(const Uri: TLandrixXmlUtf8; Available: Boolean): Boolean;
begin
  Result := (Uri <> '') and (FResultUris.IndexOf(LandrixXmlUtf8ToKey(Uri)) >= 0);
  if Result and not Available then
    raise ELandrixXmlXPathError.CreateXPath('XTDE1500', 'the document ' + LandrixXmlUtf8ToString(Uri) +
      ' has been written in this run');
end;

{ The node number of the document Href (relative to Base), read once per
  call and per URI (see CallKey); -1 if it is not available (Available)
  or else FODC0002. KeyPrefix: a prefix of the keys, for documents that
  are trees of their own (xsl:source-document with its accumulators).
  Strip: the option strip-space of XSLT 4.0, another tree than that of the
  xsl:strip-space declarations. }
function TRun.LoadDocument(const Href, Base: TLandrixXmlUtf8; Available: Boolean; Part: TXsltCompiled;
  const KeyPrefix: string = ''; Strip: TLandrixXmlXPathStripSpace = xspConditional): Integer;
var
  Uri: TLandrixXmlUtf8;
  Call, Prefix: string;
  Content: TStream;
  Tree, Stripped: TLandrixXmlXPathTree;
  Reader: TLandrixXmlReader;
  Entry: TCachedResource;
  Parsed: Boolean;
  I: Integer;
begin
  Content := nil;
  { before the cache: an earlier call may have found nothing }
  if FResultUris.Count > 0 then
  begin
    I := Pos(AnsiChar('#'), Href);
    if I = 0 then
      I := Length(Href) + 1;
    if IsWritten(LandrixXmlXPathResolveUri(Copy(Href, 1, I - 1), Base), Available) then
    begin
      Result := -1;
      Exit;
    end;
  end;
  { a library package strips with its own xsl:strip-space (XSLT 3.0
    4.3): its documents are other trees when either side strips }
  Prefix := KeyPrefix;
  if (Strip = xspNone) and not Part.HasStrip and not FC.HasStrip then
    Strip := xspConditional;
  if Strip = xspAll then
    Prefix := Prefix + 'all|'
  else if Strip = xspNone then
    Prefix := Prefix + 'none|'
  else if (Part <> FC) and (Part.HasStrip or FC.HasStrip) then
    Prefix := Prefix + IntToStr(Part.PartIndex) + '|';
  Call := Prefix + CallKey(Href, Base);
  Entry := Cached(FDocUris, Call);
  if Entry = nil then
  begin
    if not OpenResource(xrkDocument, Base, Href, Uri, Content) then
      Content := nil
    else if Uri <> '' then
    begin
      { the URI the resolver gives }
      if FResultUris.IndexOf(LandrixXmlUtf8ToKey(Uri)) >= 0 then
      begin
        Content.Free;
        Content := nil;
        IsWritten(Uri, Available);
        Result := -1;
        Exit;
      end;
      Entry := Cached(FDocUris, Prefix + UriKey(Uri));
    end;
    if Entry <> nil then
    begin
      Content.Free;
      Content := nil;
    end
    else
    begin
      Entry := TCachedResource.Create;
      Entry.Node := -1;
      FCached.Add(Entry);
      if Content <> nil then
      begin
        Parsed := False;
        Tree := TLandrixXmlXPathTree.Create;
        Reader := TLandrixXmlReader.Create;
        try
          try
            Reader.LoadFromStream(Content);
            Tree.LoadFromReader(Reader);
            Tree.BaseUri := Uri;
            Parsed := True;
            if (Strip = xspAll) or (Strip = xspConditional) and Part.HasStrip then
            begin
              if Strip = xspAll then
                Stripped := LandrixXmlXPathStripped(Tree)
              else
                Stripped := StrippedCopy(Tree, Part);
              Tree.Free;
              Tree := Stripped;
            end;
            Entry.Node := AddTree(Tree, Uri);
            Tree := nil;
            HoldTrees;
            if Uri <> '' then
              FReadUris.Add(LandrixXmlUtf8ToKey(Uri));
          except
            on E: ELandrixXmlError do
            begin
              { an error while stripping (the stack) is no reading error; a
                resource limit of the reader stays one (not FODC0002, not
                caught by xsl:catch) }
              if Parsed or (E.Code = xecLimit) then
                raise;
              Entry.Error := 'the document ' + LandrixXmlUtf8ToString(Uri) + ' is not well-formed: ' + E.Message;
            end;
          end;
        finally
          Reader.Free;
          Tree.Free;
          Content.Free;
          Content := nil;
        end;
        if (Entry.Node >= 0) and (Uri <> '') then
          Cache(FDocUris, Prefix + UriKey(Uri), Entry);
      end;
    end;
    Cache(FDocUris, Call, Entry);
  end;
  Result := Entry.Node;
  if (Result < 0) and not Available then
  begin
    if Entry.Error <> '' then
      raise ELandrixXmlXPathError.CreateXPath('FODC0002', Entry.Error);
    raise ELandrixXmlXPathError.CreateXPath('FODC0002', 'the document ' + LandrixXmlUtf8ToString(Href) +
      ' is not available');
  end;
end;

{ LoadDocument for the functions of the XPath evaluator (doc() with
  options) }
function TRun.HostDocument(const Href, Base: TLandrixXmlUtf8; Strip: TLandrixXmlXPathStripSpace;
  Available: Boolean): Integer;
begin
  Result := LoadDocument(Href, Base, Available, CallerPart(FEvaluator), '', Strip);
end;

{ the initial value of the field Field of a record type }
function TRun.FieldValue(Def: TLandrixXmlXPathRecordDef; Field: Integer): TLandrixXmlXPathSequence;
begin
  Result := FEvaluator.EvaluateInFocus(TXsltRecordDef(Def).Values[Field], NoFocus);
end;

{ whether Item satisfies the where attribute of the record type Def (XSLT
  4.0 5.4.2.1): evaluated as in a stylesheet function, Item the context
  item and current() }
function TRun.RecordAllowed(Def: TLandrixXmlXPathRecordDef; const Item: TLandrixXmlXPathItem): Boolean;
var
  SavedNode: Integer;
  SavedCurrent: TLandrixXmlXPathSequence;
  SavedGroup, SavedRegex, SavedMerge: Boolean;
begin
  SavedNode := FEvaluator.CurrentNode;
  SavedCurrent := FCurrent;
  SavedGroup := FGroupActive;
  FGroupActive := False;
  SavedRegex := FRegexActive;
  FRegexActive := False;
  SavedMerge := FMergeActive;
  FMergeActive := False;
  try
    FEvaluator.CurrentNode := -1;
    FCurrent := LandrixXmlXPathEmpty;
    LandrixXmlXPathAppend(FCurrent, Item);
    Result := FEvaluator.EffectiveBoolean(FEvaluator.EvaluateInFocus(TXsltRecordDef(Def).Where,
      ItemFocus(Item, 1, 1)));
  finally
    FEvaluator.CurrentNode := SavedNode;
    FCurrent := SavedCurrent;
    FGroupActive := SavedGroup;
    FRegexActive := SavedRegex;
    FMergeActive := SavedMerge;
  end;
end;

{ Sorts the first Count numbers of A in ascending order (a bottom-up merge
  sort: key() and document() get many numbers in any order) and drops
  the repeated ones; the new count. Evaluator nil, or for node numbers
  with namespace nodes among them the evaluator, for its document order }
function SortUniqueIntegers(var A: array of Integer; Count: Integer; Evaluator: TLandrixXmlXPathEvaluator): Integer;
var
  Tmp: array of Integer;
  Width, Lo, Mid, Hi, I, J, K: Integer;
  Sorted: Boolean;
begin
  Tmp := nil;
  Sorted := True;
  for I := 1 to Count - 1 do
    if (A[I] < A[I - 1]) or (Evaluator <> nil) then
    begin
      Sorted := False;
      Break;
    end;
  if not Sorted then
  begin
    SetLength(Tmp, Count);
    Width := 1;
    while Width < Count do
    begin
      Lo := 0;
      while Lo < Count do
      begin
        if Width >= Count - Lo then
          Mid := Count
        else
          Mid := Lo + Width;
        if Width >= Count - Mid then
          Hi := Count
        else
          Hi := Mid + Width;
        I := Lo;
        J := Mid;
        K := Lo;
        while (I < Mid) and (J < Hi) do
        begin
          if (Evaluator = nil) and (A[J] < A[I]) or
            (Evaluator <> nil) and (Evaluator.CompareNodes(A[J], A[I]) < 0) then
          begin
            Tmp[K] := A[J];
            Inc(J);
          end
          else
          begin
            Tmp[K] := A[I];
            Inc(I);
          end;
          Inc(K);
        end;
        while I < Mid do
        begin
          Tmp[K] := A[I];
          Inc(I);
          Inc(K);
        end;
        while J < Hi do
        begin
          Tmp[K] := A[J];
          Inc(J);
          Inc(K);
        end;
        Lo := Hi;
      end;
      for I := 0 to Count - 1 do
        A[I] := Tmp[I];
      if Width >= Count - Width then
        Break;
      Width := 2 * Width;
    end;
  end;
  J := 0;
  for I := 0 to Count - 1 do
    if (J = 0) or (A[I] <> A[J - 1]) then
    begin
      A[J] := A[I];
      Inc(J);
    end;
  Result := J;
end;

{ doc(), doc-available(), document() of a module: relative URIs against
  the module's base URI (document(): a node's own base URI) }
function TRun.DocFunction(Kind, Module: Integer; const Args: array of TLandrixXmlXPathSequence): TLandrixXmlXPathSequence;
var
  Base, Href, NodeBase: TLandrixXmlUtf8;
  I, N, B, Count: Integer;
  T: TLandrixXmlXPathTree;
  Found: array of Integer;
  Uris, One: TLandrixXmlXPathSequence;
  Part: TXsltCompiled;
  Leaf, OwnBase, XInclude: Boolean;
  Strip: TLandrixXmlXPathStripSpace;
begin
  Result := LandrixXmlXPathEmpty;
  if High(Args) < 0 then
    Exit;
  if FC.Xslt40 and (Args[0].Count > 0) and FEvaluator.Sandboxed then
  begin
    { called from the target expression of an xsl:evaluate that is not
      trusted, also through a function item made there }
    if (Kind = XfnDocAvailable) or (Kind = XfnUnparsedTextAvailable1) or (Kind = XfnUnparsedTextAvailable2) then
      Result := FEvaluator.EvaluateInFocus(FFalse, NoFocus)
    else if Kind >= XfnUnparsedText1 then
      raise ELandrixXmlXPathError.CreateXPath('FOUT1170', LandrixXmlUtf8ToString(FC.FunctionNames[XfnFixedCount +
        Kind]) + '(): no resource is available to an expression that is not trusted')
    else
      raise ELandrixXmlXPathError.CreateXPath('FODC0016', LandrixXmlUtf8ToString(FC.FunctionNames[XfnFixedCount +
        Kind]) + '(): no document is available to an expression that is not trusted');
    Exit;
  end;
  Base := FC.ModuleUris[Module];
  Part := ModulePart(Module);
  if Module = FC.EvaluateBlock then
  begin
    { the target expression of an xsl:evaluate: its static base URI (the
      base-uri attribute or that of the instruction) and its package }
    Base := '';
    if FEvaluator.CallerExpression <> nil then
      Base := FEvaluator.CallerExpression.BaseUri;
    Part := CallerPart(FEvaluator);
  end;
  if Kind >= XfnUnparsedText1 then
  begin
    { the arguments one by one: with an open array FPC 3.2.2 -Cr hints
      that it is assigned but never used }
    if (Kind = XfnUnparsedText2) or (Kind = XfnUnparsedTextAvailable2) or (Kind = XfnUnparsedTextLines2) or
      (Kind = XfnJsonDoc2) then
      Result := UnparsedText(Kind, Base, Args[0], Args[1])
    else
      Result := UnparsedText(Kind, Base, Args[0], Args[0]);
    Exit;
  end;
  if (Kind = XfnDocument) or (Kind = XfnDocument2) then
  begin
    { document(uris, node): the base URI of node for every relative URI;
      in XSLT 4.0 the second argument may be a map of options }
    OwnBase := Kind = XfnDocument2;
    Strip := xspConditional;
    XInclude := False;
    if OwnBase and FC.Xslt40 and ((Args[1].Count = 0) or (Args[1].Items[0].Kind <> xikNode)) then
    begin
      FEvaluator.DocumentOptions40(Args[1], NodeBase, Strip, XInclude);
      OwnBase := NodeBase <> '';
      if OwnBase then
        Base := NodeBase;
    end
    else if OwnBase then
    begin
      if (Args[1].Count <> 1) or (Args[1].Items[0].Kind <> xikNode) then
        raise ELandrixXmlXPathError.CreateXPath('XPTY0004', 'document(): the second argument must be one node');
      { a namespace node has none }
      if Args[1].Items[0].Node >= LandrixXmlXPathNamespaceBase then
        Base := ''
      else
      begin
        T := FEvaluator.TreeOfNode(Args[1].Items[0].Node, B);
        if not LandrixXmlXPathNodeBaseUri(T, Args[1].Items[0].Node - B, Base) then
          Base := '';
      end;
    end;
    Found := nil;
    Count := 0;
    Uris := Args[0];
    if FC.Xslt40 then
    begin
      { a JNode of an array has a URI in each member }
      Uris := LandrixXmlXPathEmpty;
      for I := 0 to Args[0].Count - 1 do
        if Args[0].Items[I].Kind = xikJNode then
        begin
          One := LandrixXmlXPathEmpty;
          LandrixXmlXPathAppend(One, Args[0].Items[I]);
          One := FEvaluator.DataOf(One);
          for N := 0 to One.Count - 1 do
            LandrixXmlXPathAppend(Uris, One.Items[N]);
        end
        else
          LandrixXmlXPathAppend(Uris, Args[0].Items[I]);
    end;
    for I := 0 to Uris.Count - 1 do
    begin
      if (Uris.Items[I].Kind = xikNode) and not OwnBase then
      begin
        { relative to the base URI of the node (its xml:base included) }
        Href := FEvaluator.ItemString(Uris.Items[I]);
        { a node without one: XTDE1162 for a namespace node and for a
          parentless text, attribute or other leaf node, else (a document
          loaded without a URI) the module's }
        Leaf := Uris.Items[I].Node >= LandrixXmlXPathNamespaceBase;
        NodeBase := '';
        if not Leaf then
        begin
          T := FEvaluator.TreeOfNode(Uris.Items[I].Node, B);
          if not LandrixXmlXPathNodeBaseUri(T, Uris.Items[I].Node - B, NodeBase) then
            NodeBase := '';
          Leaf := (T.Parent[Uris.Items[I].Node - B] < 0) and
            not (T.Kind[Uris.Items[I].Node - B] in [xnkDocument, xnkElement]);
        end;
        if NodeBase = '' then
        begin
          if Leaf and not HasScheme(Href) then
            raise ELandrixXmlXPathError.CreateXPath('XTDE1162', 'document(): the node has no base URI to resolve "' +
              LandrixXmlUtf8ToString(Href) + '" against');
          NodeBase := Base;
        end;
        N := LoadDocument(Href, NodeBase, False, Part, '', Strip);
      end
      else
      begin
        { an item that is no node: its string value. A map, an array or
          another function item raises FOTY0014 when it is reached, as
          Saxon does (XSLT 3.0 20.1 would make it XPTY0004; the XSLT
          units follow Saxon: tests/data/xslt err-array-document,
          err-map-document, err-function-item-document) }
        if Uris.Items[I].Kind in LandrixXmlXPathFunctionItemKinds then
          raise ELandrixXmlXPathError.CreateXPath('FOTY0014', 'document(): ' +
            LandrixXmlXPathAtomicTypeName(Uris.Items[I].Kind) + ' has no string value');
        Href := FEvaluator.ItemString(Uris.Items[I]);
        { document#2: a relative URI needs the base URI of the node
          (XTDE1162); document#1 leaves an empty base to the resolver. An
          absolute URI needs none (Saxon: XTDE1162 also then. Saxon
          difference: document-base) }
        if OwnBase and (Base = '') and not HasScheme(Href) then
          raise ELandrixXmlXPathError.CreateXPath('XTDE1162', 'document(): no base URI to resolve "' +
            LandrixXmlUtf8ToString(Href) + '" against');
        N := LoadDocument(Href, Base, False, Part, '', Strip);
      end;
      if XInclude then
        FEvaluator.CheckNoXInclude40(N, 'document()');
      if Count = Length(Found) then
        SetLength(Found, 2 * Count + 8);
      Found[Count] := N;
      Inc(Count);
    end;
    { a union: document order (the order the documents were read in),
      each document once }
    Count := SortUniqueIntegers(Found, Count, nil);
    for I := 0 to Count - 1 do
      LandrixXmlXPathAppend(Result, LandrixXmlXPathNodeItem(Found[I]).Items[0]);
    Exit;
  end;
  if Args[0].Count = 0 then
  begin
    if Kind = XfnDocAvailable then
      Result := FEvaluator.EvaluateInFocus(FFalse, NoFocus);
    Exit;
  end;
  if Args[0].Count > 1 then
    raise ELandrixXmlXPathError.CreateXPath('XPTY0004', 'doc(): one URI was expected');
  Href := FEvaluator.ItemString(Args[0].Items[0]);
  if Kind = XfnDoc then
    Result := LandrixXmlXPathNodeItem(LoadDocument(Href, Base, False, Part))
  else if LoadDocument(Href, Base, True, Part) >= 0 then
    Result := FEvaluator.EvaluateInFocus(FTrue, NoFocus)
  else
    Result := FEvaluator.EvaluateInFocus(FFalse, NoFocus);
end;

function TRun.AddTree(Tree: TLandrixXmlXPathTree; const DocumentUri: TLandrixXmlUtf8 = ''): Integer;
begin
  FTrees.Add(Tree);
  if FTrees.Count > Length(FTreeNodes) then
    SetLength(FTreeNodes, 2 * FTrees.Count + 16);
  Result := FEvaluator.AddTree(Tree, DocumentUri);
  FTreeNodes[FTrees.Count - 1] := Result;
end;

procedure TRun.HoldTrees;
begin
  FTreesHeld := Integer(FTrees.Count);
end;

{ Frees temporary trees no value holds a node of any more. Called where a
  stylesheet function, a template or an iteration ends that began with
  Start trees in FTrees: what it made can only be held by
  - what it gives: the items of S from First on and those of More (all
    trees stay if one of them is a map, an array or a function item,
    which may hold nodes inside);
  - what outlives it: a global variable evaluated first in it and the
    value of fn:error (the evaluator counts them: HeldNodes), documents
    read, accumulator values and copies with accumulators, the value of
    a terminating xsl:message, the raw result of xsl:result-document
    (these call HoldTrees).
  Its variables and parameters end with it, results built in a tree are
  copies, the results of functions with cache="yes" have no nodes, and
  the values of variables, groups and tunnel parameters around it were
  made before it. An index of xsl:key holds nodes of its own tree only
  and goes with it, as do the kept numbers of xsl:number and
  generate-id(). After an error nothing is freed here; the next end of a
  call around it does it. Node and tree numbers are not given again, so
  the document order and generate-id() do not change. }
procedure TRun.ReleaseTrees(Start: Integer; const S: TLandrixXmlXPathSequence; First: Integer;
  const More: TSequenceArray);
var
  Keep: array of Boolean;
  I, J, N, Low0, Total, Kept, B: Integer;

  { False: an item that may hold nodes inside }
  function Mark(const V: TLandrixXmlXPathSequence; From: Integer): Boolean;
  var
    K, Lo, Hi, M, Node: Integer;
  begin
    Result := True;
    for K := From to V.Count - 1 do
      if V.Items[K].Kind = xikNode then
      begin
        Node := V.Items[K].Node;
        { a namespace node holds the tree of its parent (-1: none) }
        if Node >= LandrixXmlXPathNamespaceBase then
          Node := FEvaluator.NamespaceParent(Node);
        if Node < Low0 then
          Continue;
        { the last tree whose first node is not after it }
        Lo := Start;
        Hi := Total - 1;
        while Lo < Hi do
        begin
          M := Lo + (Hi - Lo + 1) div 2;
          if FTreeNodes[M] <= Node then
            Lo := M
          else
            Hi := M - 1;
        end;
        if not Keep[Lo - Start] then
        begin
          Keep[Lo - Start] := True;
          Inc(Kept);
          if Kept = Total - Start then
            Exit;
        end;
      end
      else if V.Items[K].Kind in LandrixXmlXPathNonAtomicKinds then
      begin
        Result := False;
        Exit;
      end;
  end;

  { the node belongs to a tree released now (a node from Low0 on of a
    tree of the evaluator's own is taken for one of the tree before it) }
  function Released(Node: Integer): Boolean;
  var
    Lo, Hi, M: Integer;
  begin
    Result := False;
    if Node < Low0 then
      Exit;
    Lo := Start;
    Hi := Total - 1;
    while Lo < Hi do
    begin
      M := Lo + (Hi - Lo + 1) div 2;
      if FTreeNodes[M] <= Node then
        Lo := M
      else
        Hi := M - 1;
    end;
    Result := not Keep[Lo - Start] and
      (Node < FTreeNodes[Lo] + TLandrixXmlXPathTree(FTrees[Lo]).Count);
  end;

begin
  if FEvaluator.HeldNodes <> FHeldNodes then
  begin
    FHeldNodes := FEvaluator.HeldNodes;
    HoldTrees;
  end;
  if Start < FTreesHeld then
    Start := FTreesHeld;
  Total := Integer(FTrees.Count);
  if Start >= Total then
    Exit;
  Low0 := FTreeNodes[Start];
  Keep := nil;
  SetLength(Keep, Total - Start);
  Kept := 0;
  if not Mark(S, First) then
    Exit;
  for I := 0 to Integer(Length(More)) - 1 do
    if not Mark(More[I], 0) then
      Exit;
  if Kept = Total - Start then
    Exit;
  { what the run keeps for the nodes of a tree }
  for I := Integer(FKeyIndexes.Count) - 1 downto 0 do
    if Released(TKeyIndex(FKeyIndexes[I]).Root) then
      FKeyIndexes.Delete(I);
  if FNumberClock > 0 then
    for I := 0 to High(FNumberKept) do
      if FNumberKept[I].Instr <> nil then
        for J := Start to Total - 1 do
          if not Keep[J - Start] and (FTrees[J] = FNumberKept[I].Tree) then
          begin
            FNumberKept[I].Instr := nil;
            FNumberKept[I].Tree := nil;
            Break;
          end;
  for I := 0 to High(FNumberIndexes) do
    if FNumberIndexes[I].Instr <> nil then
      for J := Start to Total - 1 do
        if not Keep[J - Start] and (FTrees[J] = FNumberIndexes[I].Tree) then
        begin
          FNumberIndexes[I].Instr := nil;
          FNumberIndexes[I].Tree := nil;
          FNumberIndexes[I].Nodes := nil;
          Break;
        end;
  N := FRawTextCount;
  while (N > 0) and (FRawTexts[N - 1] >= Low0) do
    Dec(N);
  J := N;
  for I := N to FRawTextCount - 1 do
    if not Released(FRawTexts[I]) then
    begin
      FRawTexts[J] := FRawTexts[I];
      Inc(J);
    end;
  FRawTextCount := J;
  if FRawDocuments <> nil then
  begin
    I := Integer(FRawDocuments.Count) - 1;
    while (I >= 0) and (TRawDocument(FRawDocuments[I]).Node >= Low0) do
    begin
      if Released(TRawDocument(FRawDocuments[I]).Node) then
        FRawDocuments.Delete(I);
      Dec(I);
    end;
  end;
  FTrees.OwnsObjects := False;
  try
    N := Start;
    for I := Start to Total - 1 do
      if Keep[I - Start] then
      begin
        FTrees[N] := FTrees[I];
        FTreeNodes[N] := FTreeNodes[I];
        Inc(N);
      end
      else
      begin
        B := FEvaluator.TreeNumber(FTreeNodes[I]);
        if B < Length(FIdTrees) then
        begin
          FIdTrees[B] := nil;
          FIdNumbers[B] := nil;
        end;
        if B < Length(FAccumulatorTrees) then
        begin
          FAccumulatorTrees[B].Free;
          FAccumulatorTrees[B] := nil;
        end;
        FEvaluator.ReleaseTree(FTreeNodes[I]);
        TObject(FTrees[I]).Free;
      end;
    FTrees.Count := N;
  finally
    FTrees.OwnsObjects := True;
  end;
end;

{ the items a sequence receiver has so far, 0 for one that builds a tree,
  -1 for one that keeps events (ReleaseUnused does nothing then) }
function TRun.ReceivedItems(R: TReceiver): Integer;
begin
  if R is TTreeReceiver then
    Result := 0
  else if R is TSequenceReceiver then
    Result := TSequenceReceiver(R).FItems.Count
  else if R is TMethodReceiver then
    Result := ReceivedItems(TMethodReceiver(R).FTarget)
  { with xsl:on-empty or xsl:on-non-empty, once there was content: nothing
    is kept any more }
  else if (R is TConditionalReceiver) and TConditionalReceiver(R).FPassing then
    Result := ReceivedItems(TConditionalReceiver(R).FTarget)
  else
    Result := -1;
end;

{ ReleaseTrees after instructions that wrote to R, which had First items
  (ReceivedItems) and the run Start trees when they began }
procedure TRun.ReleaseUnused(Start: Integer; R: TReceiver; First: Integer; const More: TSequenceArray);
begin
  if (First < 0) or (FTrees.Count <= Start) then
    Exit;
  while (R is TMethodReceiver) or (R is TConditionalReceiver) do
    R := TBufferReceiver(R).FTarget;
  if R is TSequenceReceiver then
    ReleaseTrees(Start, TSequenceReceiver(R).FItems, First, More)
  else
    ReleaseTrees(Start, LandrixXmlXPathEmpty, 0, More);
end;

procedure TRun.Fail(Instr: TXsltInstr; const Code, Msg: string);
begin
  if Instr <> nil then
    raise ELandrixXmlXsltError.CreateXslt(xecXslt, Code, Msg, Instr.Module, Instr.Line, Instr.Column)
  else
    raise ELandrixXmlXsltError.CreateXslt(xecXslt, Code, Msg, '', 0, 0);
end;

{ the value of a collation attribute value template (resolved against the
  static base URI): Code if it is not known as a collation }
function TRun.CheckCollation(Instr: TXsltInstr; const Uri: TLandrixXmlUtf8; const Code: string):
  TLandrixXmlXPathCollation;
begin
  case XsltCollationKind(LandrixXmlXPathResolveUri(Uri, Instr.BaseUri), FC.Xslt40, Result) of
    1:
      raise ELandrixXmlXsltError.CreateXslt(xecUnsupported, 'FOER0000',
        'the collation "' + LandrixXmlUtf8ToString(Uri) + '" is not supported', Instr.Module, Instr.Line,
        Instr.Column);
    2:
      Fail(Instr, Code, 'the collation "' + LandrixXmlUtf8ToString(Uri) + '" is not known');
  end;
end;

{ fn:string of the first item ('' for none), fn:number of it (NaN for
  none) }
function TRun.FirstStringSeq(const S: TLandrixXmlXPathSequence): TLandrixXmlXPathSequence;
begin
  if S.Count = 0 then
    Result := LandrixXmlXPathStringItem('')
  else
    { fn:string of the first item (FOTY0014 for a function item, as in
      Saxon) }
    Result := LandrixXmlXPathStringItem(FEvaluator.ItemStringValue(S.Items[0]));
end;

function TRun.FirstNumberSeq(const S: TLandrixXmlXPathSequence): TLandrixXmlXPathSequence;
var
  A: TLandrixXmlXPathSequence;
begin
  A := FEvaluator.DataOf(FirstOf(S));
  { an array of more than one value is no single number }
  if A.Count > 1 then
    raise ELandrixXmlXPathError.CreateXPath('XPTY0004', 'a sequence of more than one item is not allowed as a ' +
      'number in XPath 1.0 compatibility mode (an array of ' + IntToStr(A.Count) + ' values)');
  Result := LandrixXmlXPathEmpty;
  if A.Count = 0 then
    LandrixXmlXPathAppend(Result, FEvaluator.NumberOf(LandrixXmlXPathStringItem('NaN').Items[0]))
  else
    LandrixXmlXPathAppend(Result, FEvaluator.NumberOf(A.Items[0]));
end;

{ XSLT 2.0 section 3.8 for the functions of XSLT: the first item of a
  single-item argument (all but the values of key() and the URIs of
  document()), fn:string of a string argument and fn:number of a numeric
  one; user functions as XPath converts them (see CompatibleArgument).
  key() compares strings by its declarations, not by the caller. }
function TRun.HostCompatible(Evaluator: TLandrixXmlXPathEvaluator; Def: TLandrixXmlXPathFunctionDef;
  const Args: array of TLandrixXmlXPathSequence; const Focus: TLandrixXmlXPathFocus): TLandrixXmlXPathSequence;
var
  A: array of TLandrixXmlXPathSequence;
  I: Integer;
  F, T: TXsltTemplate;
  P: TXsltInstr;
begin
  A := nil;
  SetLength(A, Length(Args));
  for I := 0 to Integer(High(Args)) do
    A[I] := Args[I];
  if Def.Tag >= FC.UserFunctionBase then
  begin
    F := TXsltTemplate(FC.UserFunctions[Def.Tag - FC.UserFunctionBase]);
    T := F;
    if F.MainFunction <> nil then
      T := F.MainFunction;
    for I := 0 to Integer(T.Params.Count) - 1 do
    begin
      P := TXsltInstr(T.Params[I]);
      if (I <= High(A)) and P.HasAs then
        A[I] := FEvaluator.CompatibleArgument(A[I], P.AsType);
    end;
    if F <> T then
      Result := CallForm(F, A, Focus)
    else
      Result := CallFunction(T, A);
    Exit;
  end;
  if Def.Tag >= XfnFixedCount then
  begin
    { doc, doc-available, unparsed-text and the others: string
      arguments, except the sequence of document() and the options of
      json-doc(); the URI of the text functions stays empty if it is }
    case (Def.Tag - XfnFixedCount) mod XfnPerModule of
      XfnDocument, XfnDocument2:
        { the URIs stay a sequence; the base node: the first }
        for I := 1 to Integer(High(A)) do
          A[I] := FirstOf(A[I]);
      XfnUnparsedText1 .. XfnJsonDoc2:
        for I := 0 to Integer(High(A)) do
          if (I = 1) and ((Def.Tag - XfnFixedCount) mod XfnPerModule = XfnJsonDoc2) then
          begin
            { the first item, a map (checked also when the URI is empty) }
            A[1] := FirstOf(A[1]);
            if (A[1].Count = 0) or (A[1].Items[0].Kind <> xikMap) then
              raise ELandrixXmlXPathError.CreateXPath('XPTY0004', 'json-doc(): the options must be a map');
          end
          else if (I > 0) or (A[0].Count > 0) then
            A[I] := FirstStringSeq(A[I]);
    else
      for I := 0 to Integer(High(A)) do
        A[I] := FirstStringSeq(A[I]);
    end;
    Result := DocFunction((Def.Tag - XfnFixedCount) mod XfnPerModule, (Def.Tag - XfnFixedCount) div XfnPerModule,
      A);
    Exit;
  end;
  { every argument a single item, except the values of key() and the
    sequence of copy-of() and snapshot() }
  for I := 0 to Integer(High(A)) do
    if not (((Def.Tag = XfnKey2) or (Def.Tag = XfnKey3)) and (I = 1)) and (Def.Tag <> XfnCopyOf1) and
      (Def.Tag <> XfnSnapshot1) and (Def.Tag < XfnExslNodeSet) then
      A[I] := FirstOf(A[I]);
  case Def.Tag of
    XfnKey2, XfnKey3:
      A[0] := FirstStringSeq(A[0]);
    XfnFormatNumber2, XfnFormatNumber3:
      begin
        A[0] := FirstNumberSeq(A[0]);
        { the name stays empty if it is (the unnamed format) }
        for I := 1 to Integer(High(A)) do
          if (I = 1) or (A[I].Count > 0) then
            A[I] := FirstStringSeq(A[I]);
      end;
    XfnSystemProperty, XfnFunctionAvailable1, XfnElementAvailable, XfnFunctionAvailable2, XfnTypeAvailable,
    XfnUnparsedEntityUri1, XfnUnparsedEntityUri2, XfnUnparsedEntityPublicId1, XfnUnparsedEntityPublicId2,
    XfnAccumulatorBefore, XfnAccumulatorAfter, XfnCurrentMergeGroup1:
      A[0] := FirstStringSeq(A[0]);
    XfnStreamAvailable:
      { the URI stays empty if it is }
      if A[0].Count > 0 then
        A[0] := FirstStringSeq(A[0]);
    XfnFormatDateTime2, XfnFormatDateTime5, XfnFormatDate2, XfnFormatDate5, XfnFormatTime2, XfnFormatTime5:
      { the picture a string; language, calendar and place too, but they
        stay empty if they are }
      for I := 1 to Integer(High(A)) do
        if (I = 1) or (A[I].Count > 0) then
          A[I] := FirstStringSeq(A[I]);
  else
    { the others take no argument, or one XPath 1.0 does not have }
  end;
  FArgumentsConverted := True;
  Result := Host(Evaluator, Def, A, Focus);
end;

{ the function conversion rules of XPath 2.0 for the arguments of an
  XSLT function, by its signature (SetSignature), for a static call, a
  function item and a partial application alike: XPTY0004 for doc(42) or
  doc(xs:QName(...)), untyped values cast (as Saxon) }
function TRun.HostConverted(Evaluator: TLandrixXmlXPathEvaluator; Def: TLandrixXmlXPathFunctionDef;
  const Args: array of TLandrixXmlXPathSequence; const Focus: TLandrixXmlXPathFocus): TLandrixXmlXPathSequence;
var
  A: array of TLandrixXmlXPathSequence;
  I: Integer;
  Name: string;
begin
  A := nil;
  SetLength(A, Length(Args));
  Name := LandrixXmlUtf8ToString(FC.FunctionNames[Def.Tag]) + '()';
  for I := 0 to Integer(High(Args)) do
    if I < Length(Def.ParamTypes) then
      A[I] := Evaluator.ConvertSequence(Args[I], Def.ParamTypes[I], Name)
    else
      A[I] := Args[I];
  FArgumentsConverted := True;
  Result := Host(Evaluator, Def, A, Focus);
end;

const
  NoCurrentCode: array[Boolean] of string = ('XPDY0002', 'XTDE1360');
  { a global variable or parameter whose value does not match its type
    (as Saxon) }
  GlobalTypeCode: array[Boolean] of string = ('XTTE0570', 'XTTE0590');
  { an xsl:iterate parameter: its content or its select default }
  IterateTypeCode: array[Boolean] of string = ('XTTE0570', 'XTTE0600');

{ In a host function: the call is a dynamic one, through a function item
  (name#N, function-lookup(), a partial application) or in the body of an
  inline function. A function item keeps the XPath context but not the
  additions of XSLT, which every dynamic call sees cleared (XSLT 3.0
  5.3.4): no current group, grouping key, merge group and merge key (an
  error), no current output URI (the empty sequence), no captured
  substrings (regex-group() is '') and no current item (20.4.1). The
  reference itself is no error. Saxon difference:
  context-function-items. In XSLT 4.0 a function item keeps them (see
  Capture). }
function TRun.ContextCleared(Evaluator: TLandrixXmlXPathEvaluator): Boolean;
begin
  Result := (Evaluator.DynamicHostCall or Evaluator.InlineHostCall) and not FContextKept;
end;

function TXsltContext.Instance: TObject;
begin
  Result := Self;
end;

{ XSLT 4.0 5.3.4: what a function item of Def keeps of the dynamic context
  XSLT adds, as it is where the item is made }
function TRun.Capture(Def: TLandrixXmlXPathFunctionDef): ILandrixXmlXPathValue;
var
  C: TXsltContext;
begin
  Result := nil;
  if (Def.Tag < 0) or (Def.Tag >= XfnFixedCount) or not (Def.Tag in [XfnCurrent, XfnCurrentGroup,
    XfnCurrentGroupingKey, XfnCurrentOutputUri, XfnRegexGroup, XfnCurrentMergeGroup0, XfnCurrentMergeGroup1,
    XfnCurrentMergeKey, XfnApplyTemplates1, XfnApplyTemplates2, XfnRegexGroups, XfnCurrentMergeKeyArray]) then
    Exit;
  C := TXsltContext.Create;
  Result := C;
  C.CurrentNode := FEvaluator.CurrentNode;
  C.Current := FCurrent;
  C.InFunction := FInFunction;
  C.GroupActive := FGroupActive and (FEvaluator.LazyDepth = FGroupLazyDepth);
  C.GroupHasKey := FGroupHasKey;
  C.Group := FGroup;
  C.GroupKey := FGroupKey;
  C.RegexActive := FRegexActive and (FEvaluator.LazyDepth = FRegexLazyDepth);
  C.RegexText := FRegexText;
  C.RegexGroups := FRegexGroups;
  C.MergeActive := FMergeActive and (FTemplateDepth = FMergeDepth) and (FEvaluator.LazyDepth = FMergeLazyDepth);
  C.MergeInstr := FMergeInstr;
  C.MergeGroups := FMergeGroups;
  C.MergeKey := FMergeKey;
  C.MergeKeyEnds := FMergeKeyEnds;
  C.RegexNames := FRegexNames;
  C.Mode := FCurrentMode;
  if FEvaluator.LazyDepth = FOutputLazyDepth then
    C.OutputUri := FOutputUri;
end;

{ a dynamic call of Def through a function item that kept
  a context (Evaluator.HostContext) }
function TRun.HostInContext(Evaluator: TLandrixXmlXPathEvaluator; Def: TLandrixXmlXPathFunctionDef;
  const Args: array of TLandrixXmlXPathSequence; const Focus: TLandrixXmlXPathFocus): TLandrixXmlXPathSequence;
var
  Saved: TXsltContext;
  Kept, Keep: ILandrixXmlXPathValue;
  SavedKept: Boolean;
  GroupDepth, RegexDepth, OutputDepth, MergeLazy, MergeDepth: Integer;

  { C, whose values belong to the current depths, becomes the context }
  procedure Enter(C: TXsltContext);
  begin
    FEvaluator.CurrentNode := C.CurrentNode;
    FCurrent := C.Current;
    FInFunction := C.InFunction;
    FGroupActive := C.GroupActive;
    FGroupHasKey := C.GroupHasKey;
    FGroup := C.Group;
    FGroupKey := C.GroupKey;
    FRegexActive := C.RegexActive;
    FRegexText := C.RegexText;
    FRegexGroups := C.RegexGroups;
    FMergeActive := C.MergeActive;
    FMergeInstr := C.MergeInstr;
    FMergeGroups := C.MergeGroups;
    FMergeKey := C.MergeKey;
    FMergeKeyEnds := C.MergeKeyEnds;
    FRegexNames := C.RegexNames;
    FCurrentMode := C.Mode;
    FOutputUri := C.OutputUri;
  end;

begin
  Kept := Evaluator.HostContext;
  Evaluator.HostContext := nil;
  GroupDepth := FGroupLazyDepth;
  RegexDepth := FRegexLazyDepth;
  OutputDepth := FOutputLazyDepth;
  MergeLazy := FMergeLazyDepth;
  MergeDepth := FMergeDepth;
  Keep := TXsltContext.Create;
  Saved := TXsltContext(Keep.Instance);
  Saved.CurrentNode := FEvaluator.CurrentNode;
  Saved.Current := FCurrent;
  Saved.InFunction := FInFunction;
  Saved.GroupActive := FGroupActive;
  Saved.GroupHasKey := FGroupHasKey;
  Saved.Group := FGroup;
  Saved.GroupKey := FGroupKey;
  Saved.RegexActive := FRegexActive;
  Saved.RegexText := FRegexText;
  Saved.RegexGroups := FRegexGroups;
  Saved.MergeActive := FMergeActive;
  Saved.MergeInstr := FMergeInstr;
  Saved.MergeGroups := FMergeGroups;
  Saved.MergeKey := FMergeKey;
  Saved.MergeKeyEnds := FMergeKeyEnds;
  Saved.RegexNames := FRegexNames;
  Saved.Mode := FCurrentMode;
  Saved.OutputUri := FOutputUri;
  SavedKept := FContextKept;
  FContextKept := True;
  Enter(TXsltContext(Kept.Instance));
  FGroupLazyDepth := Evaluator.LazyDepth;
  FRegexLazyDepth := Evaluator.LazyDepth;
  FOutputLazyDepth := Evaluator.LazyDepth;
  FMergeLazyDepth := Evaluator.LazyDepth;
  FMergeDepth := FTemplateDepth;
  try
    Result := Host(Evaluator, Def, Args, Focus);
  finally
    Enter(Saved);
    FContextKept := SavedKept;
    FGroupLazyDepth := GroupDepth;
    FRegexLazyDepth := RegexDepth;
    FOutputLazyDepth := OutputDepth;
    FMergeLazyDepth := MergeLazy;
    FMergeDepth := MergeDepth;
  end;
end;

{ Host for the functions with a fixed tag }
function TRun.FixedFunction(Evaluator: TLandrixXmlXPathEvaluator; Def: TLandrixXmlXPathFunctionDef;
  const Args: array of TLandrixXmlXPathSequence; const Focus: TLandrixXmlXPathFocus): TLandrixXmlXPathSequence;
var
  SavedMode: TXsltMode;
  G: TXsltGlobal;
  Slot, SavedNode, SavedDepth: Integer;
  Arg, SavedCurrent: TLandrixXmlXPathSequence;
  SavedRegex, SavedInFunction, SavedMerge: Boolean;
  SavedRule: TXsltRule;
  SavedTunnel: TSuppliedArray;
  SavedOutputUri: TLandrixXmlUtf8;
begin
  SavedTunnel := nil;
  Result := LandrixXmlXPathEmpty;
  case Def.Tag of
    XfnCurrentGroup:
      begin
        if not FGroupActive or (Evaluator.LazyDepth <> FGroupLazyDepth) or ContextCleared(Evaluator) then
          raise ELandrixXmlXPathError.CreateXPath('XTDE1061', 'there is no current group');
        Result := FGroup;
      end;
    XfnCurrentGroupingKey:
      begin
        if not FGroupActive or not FGroupHasKey or (Evaluator.LazyDepth <> FGroupLazyDepth) or
          ContextCleared(Evaluator) then
          raise ELandrixXmlXPathError.CreateXPath('XTDE1071', 'there is no current grouping key');
        Result := FGroupKey;
      end;
    XfnGenerateId0:
      begin
        if Focus.Node < 0 then
        begin
          if Focus.Item.Count = 0 then
            raise ELandrixXmlXPathError.CreateXPath('XPDY0002', 'generate-id(): there is no context item');
          if (Focus.Item.Count = 1) and (Focus.Item.Items[0].Kind = xikJNode) then
          begin
            Result := LandrixXmlXPathStringItem(Evaluator.JNodeId(Focus.Item.Items[0]));
            Exit;
          end;
          raise ELandrixXmlXPathError.CreateXPath('XPTY0004', 'generate-id(): the context item is no node');
        end;
        Result := LandrixXmlXPathStringItem(GenerateId(Focus.Node));
      end;
    XfnGenerateId1:
      begin
        if (High(Args) < 0) or (Args[0].Count = 0) then
          Result := LandrixXmlXPathStringItem('')
        else if (Args[0].Count = 1) and (Args[0].Items[0].Kind = xikJNode) then
          Result := LandrixXmlXPathStringItem(Evaluator.JNodeId(Args[0].Items[0]))
        else if (Args[0].Count > 1) or (Args[0].Items[0].Kind <> xikNode) then
          raise ELandrixXmlXPathError.CreateXPath('XPTY0004', 'generate-id(): the argument must be one node')
        else
          Result := LandrixXmlXPathStringItem(GenerateId(Args[0].Items[0].Node));
      end;
    XfnKey2, XfnKey3:
      Result := KeyFunction(Args, Focus);
    XfnCopyOf0, XfnSnapshot0:
      begin
        { the context item }
        if Focus.Node >= 0 then
          Arg := LandrixXmlXPathNodeItem(Focus.Node)
        else if Focus.Item.Count > 0 then
          Arg := Focus.Item
        else if Def.Tag = XfnCopyOf0 then
          raise ELandrixXmlXPathError.CreateXPath('XPDY0002', 'copy-of(): there is no context item')
        else
          raise ELandrixXmlXPathError.CreateXPath('XPDY0002', 'snapshot(): there is no context item');
        Result := CopyOf(Arg, Def.Tag = XfnSnapshot0, CallerBase);
      end;
    XfnCopyOf1, XfnSnapshot1:
      if High(Args) >= 0 then
        Result := CopyOf(Args[0], Def.Tag = XfnSnapshot1, CallerBase);
    XfnCurrentOutputUri:
      { absent in a dynamic call and in a global variable evaluated
        lazily (stylesheet functions, global variables with a sequence
        constructor and patterns clear FOutputUri) }
      if (FOutputUri <> '') and not ContextCleared(Evaluator) and (Evaluator.LazyDepth = FOutputLazyDepth) then
        Result := FEvaluator.EvaluateInFocus(FAnyUriExpr,
          ItemFocus(LandrixXmlXPathStringItem(FOutputUri).Items[0], 1, 1));
    XfnAvailableSystemProperties:
      Result := XsltAvailableSystemProperties(FC.Xslt40);
    XfnStreamAvailable:
      if High(Args) >= 0 then
        Result := StreamAvailable(Evaluator, Args[0]);
    XfnUnparsedEntityUri1, XfnUnparsedEntityUri2, XfnUnparsedEntityPublicId1, XfnUnparsedEntityPublicId2:
      Result := UnparsedEntity(Def.Tag, Args, Focus);
    XfnAccumulatorBefore, XfnAccumulatorAfter:
      Result := AccumulatorFunction(Def.Tag = XfnAccumulatorAfter, Args[0], Focus);
    XfnExslNodeSet, XfnMsxslNodeSet:
      if High(Args) >= 0 then
        Result := Args[0];
    XfnCurrentMergeGroup0:
      Result := MergeGroup(Evaluator, False, LandrixXmlXPathEmpty);
    XfnCurrentMergeGroup1:
      if High(Args) >= 0 then
        Result := MergeGroup(Evaluator, Args[0].Count > 0, Args[0]);
    XfnCurrentMergeKey:
      begin
        { as the current merge group (see MergeGroup) }
        if not FMergeActive or (FTemplateDepth <> FMergeDepth) or (Evaluator.LazyDepth <> FMergeLazyDepth) or
          ContextCleared(Evaluator) then
          raise ELandrixXmlXPathError.CreateXPath('XTDE3510', 'there is no current merge key');
        Result := FMergeKey;
      end;
    XfnCurrentMergeKeyArray:
      begin
        if not FMergeActive or (FTemplateDepth <> FMergeDepth) or (Evaluator.LazyDepth <> FMergeLazyDepth) or
          ContextCleared(Evaluator) then
          raise ELandrixXmlXPathError.CreateXPath('XTDE3510', 'there is no current merge key');
        Result := MergeKeyArray;
      end;
    XfnApplyTemplates1:
      Result := ApplyTemplatesFunction(Args[0], LandrixXmlXPathEmpty);
    XfnApplyTemplates2:
      Result := ApplyTemplatesFunction(Args[0], Args[1]);
    XfnMapForKey1:
      Result := MapForKey(Args[0], LandrixXmlXPathEmpty, Focus);
    XfnMapForKey2:
      Result := MapForKey(Args[0], Args[1], Focus);
    XfnRegexGroups:
      Result := RegexGroupMap(ContextCleared(Evaluator));
    XfnCharacterMap:
      Result := CharacterMapFunction(Args[0]);
    XfnTypeAvailable:
      if High(Args) >= 0 then
      begin
        if XsltTypeAvailable(Evaluator, Args[0], FC.Xslt40) then
          Result := Evaluator.EvaluateInFocus(FTrue, NoFocus)
        else
          Result := Evaluator.EvaluateInFocus(FFalse, NoFocus);
      end;
    { the arguments one by one (see UnparsedText) }
    XfnFunctionAvailable2:
      Result := Availability(Evaluator, Def.Tag, Args[0], Args[1]);
    XfnSystemProperty, XfnFunctionAvailable1, XfnElementAvailable:
      Result := Availability(Evaluator, Def.Tag, Args[0], Args[0]);
    XfnFormatNumber2, XfnFormatNumber3:
      Result := FormatNumber(Args);
    XfnRegexGroup:
      { in a dynamic call: the argument converted, but no captured
        groups, so the empty string }
      if ContextCleared(Evaluator) then
      begin
        if not FC.Xslt40 then
          FEvaluator.ConvertSequence(Args[0], FIntegerType, 'regex-group()');
        Result := LandrixXmlXPathStringItem('');
      end
      else
        Result := RegexGroup(Args[0]);
    XfnFormatDateTime2, XfnFormatDateTime5:
      Result := FormatDate(xdkDateTime, Args);
    XfnFormatDate2, XfnFormatDate5:
      Result := FormatDate(xdkDate, Args);
    XfnFormatTime2, XfnFormatTime5:
      Result := FormatDate(xdkTime, Args);
    XfnCurrent:
      begin
        { called through a function item: no current item (as in Saxon) }
        if Evaluator.DynamicHostCall and not FContextKept then
          raise ELandrixXmlXPathError.CreateXPath('XTDE1360', 'current() called through a function item ' +
            'has no current item');
        if Evaluator.InlineHostCall and not FContextKept then
          raise ELandrixXmlXPathError.CreateXPath('XTDE1360', 'current() in the body of an inline function ' +
            'has no current item');
        { the node the evaluator has (also that of a global variable
          being evaluated), else an atomic item of the instruction; an
          absent focus is that of a global without a source (an
          instruction's own focus is never absent when it has an item) }
        if Evaluator.CurrentNode >= 0 then
          Result := LandrixXmlXPathNodeItem(Evaluator.CurrentNode)
        else if (Focus.Node < 0) and (Focus.Item.Count = 0) then
          raise ELandrixXmlXPathError.CreateXPath(NoCurrentCode[FInFunction], 'current(): there is no current item')
        else if FCurrent.Count > 0 then
          Result := FCurrent
        else
          raise ELandrixXmlXPathError.CreateXPath(NoCurrentCode[FInFunction], 'current(): there is no current item');
      end;
    XfnGlobal:
      begin
        { the value of a global variable with a sequence constructor, in a
          frame of its own (its local variables) }
        Arg := LandrixXmlXPathEmpty;
        if High(Args) >= 0 then
          Arg := Args[0];
        Slot := StrToInt(LandrixXmlUtf8ToString(Evaluator.ItemString(Arg.Items[0])));
        G := TXsltGlobal(FC.Globals[Slot]);
        SavedNode := FEvaluator.CurrentNode;
        SavedCurrent := FCurrent;
        { nor the captured substrings of the instruction that needs it }
        SavedRegex := FRegexActive;
        FRegexActive := False;
        SavedMode := FCurrentMode;
        FCurrentMode := nil;
        SavedInFunction := FInFunction;
        FInFunction := False;
        SavedOutputUri := FOutputUri;
        FOutputUri := '';
        SavedRule := FRule;
        FRule := nil;
        SavedTunnel := FTunnel;
        FTunnel := nil;
        SavedMerge := FMergeActive;
        FMergeActive := False;
        SavedDepth := FModeLazyDepth;
        FModeLazyDepth := FEvaluator.LazyDepth;
        FEvaluator.PushFrame(G.FrameSize);
        try
          { XTTE0570 also for a parameter with content (as Saxon) }
          Result := VariableValue(nil, G.BaseUri, nil, G.Body, G.HasAs, G.AsType, G.Name, Focus, GlobalMode(G));
        finally
          FEvaluator.PopFrame;
          FEvaluator.CurrentNode := SavedNode;
          FCurrent := SavedCurrent;
          FRegexActive := SavedRegex;
          FCurrentMode := SavedMode;
          FInFunction := SavedInFunction;
          FOutputUri := SavedOutputUri;
          FRule := SavedRule;
          FTunnel := SavedTunnel;
          FMergeActive := SavedMerge;
          FModeLazyDepth := SavedDepth;
        end;
      end;
  end;
end;

{ A call of the function Def of an expression: a stylesheet function, a
  function per module or one with a fixed tag. Every call of a stylesheet
  function passes here, so this routine keeps its frame small: what needs
  local variables is in FixedFunction. }
function TRun.Host(Evaluator: TLandrixXmlXPathEvaluator; Def: TLandrixXmlXPathFunctionDef;
  const Args: array of TLandrixXmlXPathSequence; const Focus: TLandrixXmlXPathFocus): TLandrixXmlXPathSequence;
var
  Local: Integer;
  T: TXsltTemplate;
begin
  Result := LandrixXmlXPathEmpty;
  { every host function, also what nests without a function or template
    (global variables, keys) }
  CheckStack(@Local, '', 0, 0);
  if (Evaluator.HostContext <> nil) and Evaluator.DynamicHostCall then
  begin
    Result := HostInContext(Evaluator, Def, Args, Focus);
    Exit;
  end;
  { a caller in XPath 1.0 compatibility mode: HostCompatible converts the
    arguments and comes back here (FArgumentsConverted); not in a dynamic
    call (a function item), which converts as XPath 2.0 does }
  if not FArgumentsConverted and not Evaluator.DynamicHostCall and (Evaluator.CallerExpression <> nil) and
    Evaluator.CallerExpression.XPath10Compatible then
  begin
    Result := HostCompatible(Evaluator, Def, Args, Focus);
    Exit;
  end;
  { the other callers: the arguments of an XSLT function converted to
    its signature (the global() of the processor has none) }
  if not FArgumentsConverted and (Def.Tag < FC.UserFunctionBase) and (Length(Def.ParamTypes) > 0) then
  begin
    Result := HostConverted(Evaluator, Def, Args, Focus);
    Exit;
  end;
  FArgumentsConverted := False;
  if Def.Tag >= FC.UserFunctionBase then
  begin
    T := TXsltTemplate(FC.UserFunctions[Def.Tag - FC.UserFunctionBase]);
    if T.MainFunction = nil then
      Result := CallFunction(T, Args)
    else
      Result := CallForm(T, Args, Focus);
    Exit;
  end;
  if Def.Tag >= XfnFixedCount then
  begin
    Result := DocFunction((Def.Tag - XfnFixedCount) mod XfnPerModule, (Def.Tag - XfnFixedCount) div XfnPerModule,
      Args);
    Exit;
  end;
  Result := FixedFunction(Evaluator, Def, Args, Focus);
end;

{ format-dateTime(), format-date(), format-time(): the value converted as
  a function argument, the picture, language and calendar as strings }
function TRun.FormatDate(Kind: TXPathDateKind; const Args: array of TLandrixXmlXPathSequence): TLandrixXmlXPathSequence;
const
  Names: array[TXPathDateKind] of string = ('format-date', 'format-time', 'format-dateTime');
var
  V: TLandrixXmlXPathSequence;
  Picture, Language, Calendar: TLandrixXmlUtf8;

  { argument I as xs:string (One) or xs:string? }
  function Str(I: Integer; One: Boolean): TLandrixXmlUtf8;
  var
    S: TLandrixXmlXPathSequence;
  begin
    Result := '';
    if I > High(Args) then
      Exit;
    if One then
      S := FEvaluator.ConvertSequence(Args[I], FStringType, Names[Kind] + '()')
    else
      S := FEvaluator.ConvertSequence(Args[I], FOptionalStringType, Names[Kind] + '()');
    if S.Count > 0 then
      Result := FEvaluator.ItemString(S.Items[0]);
  end;

begin
  Result := LandrixXmlXPathEmpty;
  if High(Args) < 1 then
    Exit;
  V := FEvaluator.ConvertSequence(Args[0], FDateTypes[Kind], Names[Kind] + '()');
  Picture := Str(1, True);
  Language := Str(2, False);
  Calendar := Str(3, False);
  Str(4, False);
  if V.Count = 0 then
    Exit;
  Result := LandrixXmlXPathStringItem(XPathFormatDateTime(FEvaluator.ItemString(V.Items[0]), Kind, Picture,
    Language, Calendar, (High(Args) >= 2) and (Args[2].Count > 0), (High(Args) >= 3) and (Args[3].Count > 0)));
end;

{ XPath errors get the instruction's position }
function TRun.Eval(Instr: TXsltInstr; Expr: TLandrixXmlXPathExpression;
  const Focus: TLandrixXmlXPathFocus): TLandrixXmlXPathSequence;
begin
  Result := EvalAs(Instr, Expr, Focus, False);
end;

{ Eval; Shared: the evaluator's own items, not copied (to be bound with
  BindOwnValue, never changed: see VariableValue) }
function TRun.EvalAs(Instr: TXsltInstr; Expr: TLandrixXmlXPathExpression;
  const Focus: TLandrixXmlXPathFocus; Shared: Boolean): TLandrixXmlXPathSequence;
var
  Saved: TLandrixXmlXPathSequence;
begin
  Saved := FCurrent;
  FCurrent := Focus.Item;
  FEvaluator.CurrentNode := Focus.Node;
  try
    try
      if Shared then
        Result := FEvaluator.EvaluateInFocusShared(Expr, Focus)
      else
        Result := FEvaluator.EvaluateInFocus(Expr, Focus);
    finally
      FCurrent := Saved;
    end;
  except
    on E: ELandrixXmlXsltError do
      raise;
    on E: ELandrixXmlXPathError do
      if Instr <> nil then
        Located(Instr, E)
      else
        raise;
  end;
end;

{ Simple content (XSLT 2.0 5.7.2): zero-length text nodes dropped,
  adjacent text nodes merged, the rest atomized (an array gives its
  members, flattened, each a value of its own: text nodes in it are not
  merged) and joined with the separator. }
function TRun.SimpleContent(const Values: TLandrixXmlXPathSequence; const Separator: TLandrixXmlUtf8):
  TLandrixXmlUtf8;
var
  I, B: Integer;
  T: TLandrixXmlXPathTree;
  Text: TLandrixXmlUtf8;
  First, PrevText, IsText: Boolean;
  S, Members: TLandrixXmlXPathSequence;
  J: Integer;
begin
  S := Values;
  Result := '';
  First := True;
  PrevText := False;
  for I := 0 to Integer(S.Count) - 1 do
  begin
    if S.Items[I].Kind in [xikArray, xikJNode] then
    begin
      Members := LandrixXmlXPathEmpty;
      LandrixXmlXPathAppend(Members, S.Items[I]);
      Members := LandrixXmlXPathFlattenArrays(FEvaluator, Members);
      for J := 0 to Members.Count - 1 do
      begin
        if not First then
          Result := Result + Separator;
        Result := Result + FEvaluator.ItemString(Members.Items[J]);
        First := False;
      end;
      PrevText := False;
      Continue;
    end;
    IsText := False;
    if (S.Items[I].Kind = xikNode) and (S.Items[I].Node < LandrixXmlXPathNamespaceBase) then
    begin
      T := FEvaluator.TreeOfNode(S.Items[I].Node, B);
      IsText := T.Kind[S.Items[I].Node - B] = xnkText;
    end;
    Text := FEvaluator.ItemString(S.Items[I]);
    if IsText and (Text = '') then
      Continue;
    if not First and not (IsText and PrevText) then
      Result := Result + Separator;
    Result := Result + Text;
    First := False;
    PrevText := IsText;
  end;
end;

function TRun.EvalString(Instr: TXsltInstr; Expr: TLandrixXmlXPathExpression;
  const Focus: TLandrixXmlXPathFocus; const Separator: TLandrixXmlUtf8): TLandrixXmlUtf8;
begin
  Result := SimpleContent(Eval(Instr, Expr, Focus), Separator);
end;

function TRun.FirstString(Instr: TXsltInstr; Expr: TLandrixXmlXPathExpression;
  const Focus: TLandrixXmlXPathFocus): TLandrixXmlUtf8;
begin
  { the first value, not the first item: an array is atomized as a whole
    (a map or function item among its members is FOTY0013, as in Saxon),
    the next item if it has no members (FirstValue) }
  Result := SimpleContent(FEvaluator.FirstValue(Eval(Instr, Expr, Focus)), '');
end;

function TRun.EvalAvt(Instr: TXsltInstr; Avt: TXsltAvt; const Focus: TLandrixXmlXPathFocus): TLandrixXmlUtf8;
var
  I: Integer;
begin
  Result := '';
  for I := 0 to Integer(Length(Avt.Parts)) - 1 do
    if Avt.Exprs[I] = nil then
      Result := Result + Avt.Parts[I]
    else if Avt.Exprs[I].XPath10Compatible then
      { backwards compatible mode: the first item }
      Result := Result + FirstString(Instr, Avt.Exprs[I], Focus)
    else
      Result := Result + EvalString(Instr, Avt.Exprs[I], Focus, ' ');
end;

{ BodySequence in a temporary output state (sort keys) }
function TRun.TemporarySequence(Body: TObjectList; const Focus: TLandrixXmlXPathFocus;
  const Mode: TXsltMode): TLandrixXmlXPathSequence;
var
  Saved: Boolean;
begin
  Saved := FTemporary;
  FTemporary := True;
  try
    Result := BodySequence(Body, '', Focus, Mode);
  finally
    FTemporary := Saved;
  end;
end;

function TRun.BodySequence(Body: TObjectList; const BaseUri: TLandrixXmlUtf8; const Focus: TLandrixXmlXPathFocus;
  const Mode: TXsltMode): TLandrixXmlXPathSequence;
var
  R: TSequenceReceiver;
begin
  R := TSequenceReceiver.Create(Self);
  R.BaseUri := BaseUri;
  try
    Exec(Body, Focus, Mode, R);
    Result := R.Items;
  finally
    R.Free;
  end;
end;

{ a temporary tree: the document node of the result of Instr's select
  (if any) followed by its body (xsl:message) }
function TRun.ContentDocument(Instr: TXsltInstr; const Focus: TLandrixXmlXPathFocus;
  const Mode: TXsltMode): TLandrixXmlXPathSequence;
var
  T: TLandrixXmlXPathTree;
  R: TTreeReceiver;
  S: TLandrixXmlXPathSequence;
  I: Integer;
begin
  T := TLandrixXmlXPathTree.Create;
  try
    T.BeginBuild(True);
    R := TTreeReceiver.Create(Self, T, True);
    try
      { as Saxon: an attribute in a message is its value }
      R.FAttributesAsText := True;
      R.FRawIgnored := True;
      if Instr.Select <> nil then
      begin
        S := Eval(Instr, Instr.Select, Focus);
        for I := 0 to Integer(S.Count) - 1 do
          R.Item(S.Items[I], True);
      end;
      Exec(Instr.Body, Focus, Mode, R);
      R.Finish;
    finally
      R.Free;
    end;
  except
    T.Free;
    raise;
  end;
  Result := LandrixXmlXPathNodeItem(AddTree(T));
end;

{ a temporary tree: the document node of the body's result, with the
  static base URI of the instruction that makes it. Into: where the node
  goes at once (xsl:document, xsl:copy; nil: the value of a variable):
  raw text is kept with the node for a tree, ignored in the principal
  result of TransformToRaw, not supported in another sequence
  (Saxon writes it raw or not, by what becomes of the sequence) }
function TRun.BodyDocument(Body: TObjectList; const BaseUri: TLandrixXmlUtf8; const Focus: TLandrixXmlXPathFocus;
  const Mode: TXsltMode; Into: TReceiver): TLandrixXmlXPathSequence;
var
  T: TLandrixXmlXPathTree;
  R: TTreeReceiver;
  Raw: TRawDocument;
begin
  Raw := nil;
  T := TLandrixXmlXPathTree.Create;
  try
    T.BeginBuild(True);
    R := TTreeReceiver.Create(Self, T, True);
    try
      if Into <> nil then
      begin
        R.FRawIgnored := Into.IgnoresRaw;
        R.FRawFails := Into.KeepsItems and not R.FRawIgnored;
        if not Into.KeepsItems then
        begin
          Raw := TRawDocument.Create;
          R.FRawProps := Raw.Parts;
        end;
      end;
      Exec(Body, Focus, Mode, R);
      R.Finish;
    finally
      R.Free;
    end;
    { after the build (BeginBuild clears it) }
    T.BaseUri := BaseUri;
  except
    T.Free;
    Raw.Free;
    raise;
  end;
  try
    Result := AddDocument(T, Raw);
  finally
    Raw.Free;
  end;
end;

{ the simple content of the body's result }
function TRun.BodyString(Body: TObjectList; const Focus: TLandrixXmlXPathFocus;
  const Mode: TXsltMode; const Separator: TLandrixXmlUtf8): TLandrixXmlUtf8;
var
  Start: Integer;
begin
  Start := Integer(FTrees.Count);
  Result := SimpleContent(BodySequence(Body, '', Focus, Mode), Separator);
  ReleaseTrees(Start, LandrixXmlXPathEmpty, 0, nil);
end;

function TRun.VariableValue(Instr: TXsltInstr; const BaseUri: TLandrixXmlUtf8; Select: TLandrixXmlXPathExpression;
  Body: TObjectList;
  HasAs: Boolean; const AsType: TLandrixXmlXPathSequenceType; const Name: TLandrixXmlUtf8;
  const Focus: TLandrixXmlXPathFocus; const Mode: TXsltMode): TLandrixXmlXPathSequence;
var
  Saved: Boolean;
  Code: string;
begin
  { variables and parameters: a temporary output state }
  Saved := FTemporary;
  FTemporary := True;
  try
    { the value is bound (BindOwnValue) and never changed: the items of
      the evaluator's result are not copied, so that a large sequence
      passed on from parameter to parameter costs no copy }
    if Select <> nil then
      Result := EvalAs(Instr, Select, Focus, True)
    else if HasAs then
      Result := BodySequence(Body, BaseUri, Focus, Mode)
    else if Body.Count = 0 then
      Result := LandrixXmlXPathStringItem('')
    else
      Result := BodyDocument(Body, BaseUri, Focus, Mode, nil);
  finally
    FTemporary := Saved;
  end;
  if HasAs then
    try
      Result := FEvaluator.ConvertSequence(Result, AsType, '$' + LandrixXmlUtf8ToString(Name));
    except
      on E: ELandrixXmlXPathError do
      begin
        { the code of the declaration (as Saxon): XTTE0570 for a variable
          (also a global one with content, Instr nil) and for a parameter
          whose default is content, XTTE0600 for a select default of a
          parameter, XTDE0700 for a parameter without a default whose type
          does not allow the empty sequence (a required one), XTTE0590 for
          xsl:with-param with select }
        Code := E.XPathCode;
        if E.Code <> xecLimit then
        begin
          if Instr = nil then
            Code := 'XTTE0570'
          else if Instr.Kind = xskVariable then
          begin
            if not Instr.IsParam or (Body.Count > 0) then
              Code := 'XTTE0570'
            else if Select = nil then
              Code := 'XTDE0700'
            else
              Code := 'XTTE0600';
          end
          else if Select <> nil then
            { xsl:with-param with its own as (Instr: the call or
              xsl:next-iteration); XTTE0570 for content }
            Code := 'XTTE0590'
          else
            Code := 'XTTE0570';
          Code := DeclarationCode(E, Code);
        end;
        if (Instr = nil) and (Code = E.XPathCode) then
          raise
        else if Instr <> nil then
          raise ELandrixXmlXsltError.CreateXslt(XsltCodeOf(E), Code,
            System.Copy(E.Message, Length(E.XPathCode) + 3, MaxInt), Instr.Module, Instr.Line, Instr.Column)
        else
          raise ELandrixXmlXPathError.CreateXPathAt(E.Code, Code,
            System.Copy(E.Message, Length(E.XPathCode) + 3, MaxInt), 0, 0);
      end;
    end;
end;

procedure TRun.Exec(Body: TObjectList; const Focus: TLandrixXmlXPathFocus; Mode: TXsltMode; R: TReceiver);
var
  I: Integer;
begin
  for I := 0 to Integer(Body.Count) - 1 do
    ExecInstr(TXsltInstr(Body[I]), Focus, Mode, R);
end;

{ The value of a constructed attribute: xml:id with its white space
  collapsed (XSLT 2.0 11.3, as Saxon does; a copy keeps its value) }
function ConstructedValue(const Uri, Local, Value: TLandrixXmlUtf8): TLandrixXmlUtf8;
begin
  if (Local = 'id') and (Uri = LandrixXmlNamespaceXml) then
    Result := LandrixXmlXsdNormalizeWhiteSpace(Value, xwsCollapse)
  else
    Result := Value;
end;

procedure TRun.LiteralElement(Instr: TXsltInstr; const Focus: TLandrixXmlXPathFocus; Mode: TXsltMode;
  R: TReceiver);
var
  I: Integer;
  A: TXsltAttributeTemplate;
begin
  { an element at the top of a sequence: the instruction's static base }
  R.SetNextBase(Instr.BaseUri, Instr.BaseUri);
  R.StartElement(Instr.NamespaceUri, Instr.Prefix, Instr.LocalName);
  for I := 0 to Integer(Length(Instr.NsPrefixes)) - 1 do
    R.NamespaceNode(Instr.NsPrefixes[I], Instr.NsUris[I]);
  { the attributes of the attribute sets first: the literal ones replace
    them }
  if Instr.UseSets <> nil then
    DoUseAttributeSets(Instr.UseSets, Focus, Mode, R);
  for I := 0 to Integer(Instr.Attributes.Count) - 1 do
  begin
    A := TXsltAttributeTemplate(Instr.Attributes[I]);
    R.Attribute(A.NamespaceUri, A.Prefix, A.LocalName,
      ConstructedValue(A.NamespaceUri, A.LocalName, EvalAvt(Instr, A.Value, Focus)));
  end;
  Exec(Instr.Body, Focus, Mode, R);
  R.EndElement;
end;

{ an NCName (XML 1.0 fifth edition name characters, no colon) }
function IsNCName8(const S: TLandrixXmlUtf8): Boolean;
var
  I: Integer;
begin
  Result := False;
  if (S = '') or (LandrixXmlCheckName(PAnsiChar(S), Length(S)) >= 0) then
    Exit;
  for I := 1 to Length(S) do
    if S[I] = ':' then
      Exit;
  Result := True;
end;

{ system-property(), function-available() and element-available() (see
  XsltSystemProperty and the functions beside it) }
function TRun.Availability(Evaluator: TLandrixXmlXPathEvaluator; Kind: Integer;
  const NameArg, ArityArg: TLandrixXmlXPathSequence): TLandrixXmlXPathSequence;
var
  Uri, Local: TLandrixXmlUtf8;
  Found, AllowEvaluate: Boolean;
  Arity: Integer;
begin
  AllowEvaluate := FSettings.AllowEvaluate or XsltStaticCaller(Evaluator);
  if Kind = XfnSystemProperty then
  begin
    XsltNameArgument(Evaluator, NameArg, 'XTDE1390', 'system-property()', '', Uri, Local);
    Result := LandrixXmlXPathStringItem(XsltSystemProperty(Uri, Local, AllowEvaluate, FC.Xslt40));
    Exit;
  end;
  if Kind = XfnElementAvailable then
  begin
    XsltNameArgument(Evaluator, NameArg, 'XTDE1440', 'element-available()', '#', Uri, Local);
    Found := (Uri = XsltNamespace) and XsltElementAvailable(Local, AllowEvaluate, FC.Xslt40);
  end
  else
  begin
    XsltNameArgument(Evaluator, NameArg, 'XTDE1400', 'function-available()', LandrixXmlXPathFunctionNamespace,
      Uri, Local);
    if Kind = XfnFunctionAvailable2 then
      Arity := XsltArityArgument(Evaluator, ArityArg)
    else
      Arity := -1;
    Found := XsltFunctionAvailable(Evaluator, CallerPart(Evaluator), Uri, Local, Arity);
  end;
  if Found then
    Result := Evaluator.EvaluateInFocus(FTrue, NoFocus)
  else
    Result := Evaluator.EvaluateInFocus(FFalse, NoFocus);
end;

{ the static base URI of the expression that calls a function of the
  host (copy-of(), snapshot()) }
function TRun.CallerBase: TLandrixXmlUtf8;
begin
  Result := '';
  if FEvaluator.CallerExpression <> nil then
    Result := FEvaluator.CallerExpression.BaseUri;
end;

{ copy-of() and snapshot() (XSLT 3.0 18.3, 18.4, without streaming): a
  node copied as xsl:copy-of copies it (copy-namespaces="yes"; a new tree
  per node, also for two copies of one node), for snapshot() with its
  ancestors (SnapshotNode); any other item as it is (an array with the
  nodes it holds, as xsl:copy-of). The copies have the accumulator values
  of their originals (XSLT 3.0 18.2.10; NoteCopy). Base: the static base
  URI of the call, for a copied xml:base as for xsl:copy-of (see
  TSequenceReceiver.CopyItem). }
function TRun.CopyOf(const Input: TLandrixXmlXPathSequence; Snapshot: Boolean;
  const Base: TLandrixXmlUtf8): TLandrixXmlXPathSequence;
var
  Seq: TSequenceReceiver;
  I: Integer;
  SavedNoNamespaces, SavedAccumulators: Boolean;
begin
  Result := LandrixXmlXPathEmpty;
  SavedNoNamespaces := FNoNamespaces;
  FNoNamespaces := False;
  SavedAccumulators := FCopyAccumulators;
  FCopyAccumulators := FC.HasAccumulators and not FPlainSnapshot;
  Seq := TSequenceReceiver.Create(Self);
  try
    Seq.SetCopyBase(Base);
    for I := 0 to Input.Count - 1 do
      if Snapshot and (Input.Items[I].Kind = xikNode) then
        Seq.AddItem(LandrixXmlXPathNodeItem(SnapshotNode(Input.Items[I].Node, Base)).Items[0])
      else
        Seq.Item(Input.Items[I], True);
    Result := Seq.Items;
  finally
    Seq.Free;
    FNoNamespaces := SavedNoNamespaces;
    FCopyAccumulators := SavedAccumulators;
  end;
end;

{ Node, or the parent of a namespace node (-1: none), which is in the
  tree }
function TRun.TreeNode(Node: Integer): Integer;
begin
  Result := Node;
  if Node >= LandrixXmlXPathNamespaceBase then
    Result := FEvaluator.NamespaceParent(Node);
end;

{ snapshot() of one node (XSLT 3.0 18.4): a new tree with a copy of each
  ancestor (its name, namespaces and attributes, no other children) and a
  deep copy of the node below its parent's copy; the copy of the node
  returned (of an attribute or a namespace node: that of the parent's
  copy). A node without a parent: a deep copy. The base URIs are those of the
  originals (the tree's, with the xml:base attributes of the copied
  ancestors), the accumulator values too (of the node and its
  descendants and of the ancestors), and the accumulators applicable to
  the original's tree (18.2.10; Saxon gives a value where none is
  applicable to it. Saxon difference:
  snapshot-accumulator-applicability). }
function TRun.SnapshotNode(Node: Integer; const Base: TLandrixXmlUtf8): Integer;
var
  Tree, T: TLandrixXmlXPathTree;
  R: TTreeReceiver;
  B, L, P, I, A, Cur, Levels, Original, HasDefault, InDefault: Integer;
  Chain: array of Integer;
  IsDoc: Boolean;
  Prefixes, Uris: TLandrixXmlUtf8Array;
  Copied: TLandrixXmlXPathSequence;
  IsNamespace, IsChild: Boolean;
begin
  IsNamespace := Node >= LandrixXmlXPathNamespaceBase;
  P := -1;
  Tree := nil;
  B := 0;
  L := TreeNode(Node);
  if L >= 0 then
  begin
    Tree := FEvaluator.TreeOfNode(L, B);
    L := L - B;
    { the parent: of a namespace node the node L itself }
    P := L;
    if not IsNamespace then
      P := Tree.Parent[L];
  end;
  if P < 0 then
  begin
    Copied := CopyOf(LandrixXmlXPathNodeItem(Node), False, Base);
    Result := Copied.Items[0].Node;
    Exit;
  end;
  Chain := nil;
  while P >= 0 do
  begin
    SetLength(Chain, Length(Chain) + 1);
    Chain[High(Chain)] := P;
    P := Tree.Parent[P];
  end;
  IsDoc := Tree.Kind[Chain[High(Chain)]] = xnkDocument;
  IsChild := not IsNamespace and (Tree.Kind[L] <> xnkAttribute);
  T := TLandrixXmlXPathTree.Create;
  try
    T.BeginBuild(IsDoc);
    R := TTreeReceiver.Create(Self, T, IsDoc);
    try
      Levels := 0;
      InDefault := 0;
      for I := Integer(Length(Chain)) - 1 downto 0 do
      begin
        A := Chain[I];
        if Tree.Kind[A] <> xnkElement then
          Continue;
        R.StartElement(Tree.NamespaceUriUtf8(A), Tree.PrefixUtf8(A), Tree.LocalNameUtf8(A));
        Inc(Levels);
        Tree.InScopeNamespacesUtf8(A, Prefixes, Uris);
        HasDefault := 0;
        for P := 0 to Integer(Length(Prefixes)) - 1 do
        begin
          if Prefixes[P] = '' then
            HasDefault := 1;
          if Prefixes[P] <> 'xml' then
            R.NamespaceNode(Prefixes[P], Uris[P]);
        end;
        { xmlns="" (see CopyNode) }
        if HasDefault < InDefault then
          R.NamespaceNode('', '');
        InDefault := HasDefault;
        for P := A + 1 to A + Tree.AttributeCount[A] do
          R.Attribute(Tree.NamespaceUriUtf8(P), Tree.PrefixUtf8(P), Tree.LocalNameUtf8(P), Tree.ValueUtf8(P));
      end;
      if IsChild then
        CopyNode(Node, R, InDefault);
      for I := 1 to Levels do
        R.EndElement;
      R.Finish;
    finally
      R.Free;
    end;
    { the base URIs of the originals (XSLT 3.0 18.4). Saxon difference:
      snapshot-relative-base }
    T.BaseUri := Tree.BaseUri;
  except
    T.Free;
    raise;
  end;
  Original := B;
  B := AddTree(T);
  { down the copied ancestors (one child each) to the parent's copy }
  Cur := 0;
  if not IsDoc then
    Dec(Levels);
  for I := 1 to Levels do
    Cur := T.FirstChild(Cur);
  if FC.HasAccumulators and not FPlainSnapshot then
  begin
    { each copied ancestor (the topmost is node 0) stands for its
      original, the copy of the node for the node }
    A := 0;
    for I := Integer(Length(Chain)) - 1 downto 0 do
    begin
      if I < Integer(Length(Chain)) - 1 then
        A := T.FirstChild(A);
      NoteCopyRange(B + A, 1, Original + Chain[I]);
    end;
    if IsChild then
      NoteCopy(B + T.FirstChild(Cur), Node);
  end;
  if IsNamespace then
  begin
    { the node its parent has (the copy of a namespace node is identical to
      the one found through its parent. Saxon difference:
      namespace-snapshot-identity) }
    Copied := FEvaluator.NamespaceNodes(B + Cur);
    for I := 0 to Copied.Count - 1 do
      if FEvaluator.NamespacePrefix(Copied.Items[I].Node) = FEvaluator.NamespacePrefix(Node) then
      begin
        Result := Copied.Items[I].Node;
        Exit;
      end;
    raise ELandrixXmlError.CreateCode(xecGeneral, 'snapshot(): the copied namespace node was not found');
  end;
  if Tree.Kind[L] = xnkAttribute then
  begin
    for A := Cur + 1 to Cur + T.AttributeCount[Cur] do
      if (T.LocalNameUtf8(A) = Tree.LocalNameUtf8(L)) and (T.NamespaceUriUtf8(A) = Tree.NamespaceUriUtf8(L)) then
      begin
        Result := B + A;
        Exit;
      end;
    raise ELandrixXmlError.CreateCode(xecGeneral, 'snapshot(): the copied attribute was not found');
  end;
  Result := B + T.FirstChild(Cur);
end;

{ unparsed-entity-uri() and unparsed-entity-public-id() (XSLT 3.0
  20.4.2, 20.4.3): the document is the root of the context node or of
  the second argument (XTDE1370, XTDE1380 if it is no document node or
  there is no context node); no DTD is read, so no document has an
  unparsed entity: the zero-length xs:anyURI or string }
function TRun.UnparsedEntity(Kind: Integer; const Args: array of TLandrixXmlXPathSequence;
  const Focus: TLandrixXmlXPathFocus): TLandrixXmlXPathSequence;
var
  Node, B: Integer;
  Code, Name: string;
  Tree: TLandrixXmlXPathTree;
begin
  if (Kind = XfnUnparsedEntityUri1) or (Kind = XfnUnparsedEntityUri2) then
  begin
    Code := 'XTDE1370';
    Name := 'unparsed-entity-uri()';
  end
  else
  begin
    Code := 'XTDE1380';
    Name := 'unparsed-entity-public-id()';
  end;
  Node := -1;
  if (Kind = XfnUnparsedEntityUri2) or (Kind = XfnUnparsedEntityPublicId2) then
  begin
    if (High(Args) >= 1) and (Args[1].Count = 1) and (Args[1].Items[0].Kind = xikNode) then
      Node := Args[1].Items[0].Node;
  end
  else
    Node := Focus.Node;
  if Node < 0 then
    raise ELandrixXmlXPathError.CreateXPath(Code, Name + ': there is no context node');
  Tree := nil;
  Node := TreeNode(Node);
  if Node >= 0 then
    Tree := FEvaluator.TreeOfNode(Node, B);
  if (Tree = nil) or (Tree.Kind[0] <> xnkDocument) then
    raise ELandrixXmlXPathError.CreateXPath(Code, Name + ': the root of the node is no document node');
  if Code = 'XTDE1370' then
    Result := FEvaluator.EvaluateInFocus(FAnyUriExpr, ItemFocus(LandrixXmlXPathStringItem('').Items[0], 1, 1))
  else
    Result := LandrixXmlXPathStringItem('');
end;

{ stream-available() (XSLT 3.0 18.1.3): True if the resource can be read
  as XML up to the start tag of its first element (a later error in it
  does not count; as Saxon: tests/data/xslt stream-available), the URI
  resolved against the static base URI of the call; False for the empty
  sequence }
function TRun.StreamAvailable(Evaluator: TLandrixXmlXPathEvaluator;
  const Arg: TLandrixXmlXPathSequence): TLandrixXmlXPathSequence;
var
  Href, Base, Uri: TLandrixXmlUtf8;
  Content: TStream;
  Reader: TLandrixXmlReader;
  Found: Boolean;
begin
  Found := False;
  if (Arg.Count > 0) and not Evaluator.Sandboxed then
  begin
    Href := Evaluator.ItemString(Arg.Items[0]);
    Base := '';
    if Evaluator.CallerExpression <> nil then
      Base := Evaluator.CallerExpression.BaseUri;
    if OpenResource(xrkDocument, Base, Href, Uri, Content) then
      try
        Reader := TLandrixXmlReader.Create;
        try
          try
            Reader.LoadFromStream(Content);
            while not Found and Reader.Read do
              Found := Reader.TokenType = xttStartElement;
          except
            on E: ELandrixXmlError do
              if E.Code = xecLimit then
                raise;
          end;
        finally
          Reader.Free;
        end;
      finally
        Content.Free;
      end;
  end;
  if Found then
    Result := Evaluator.EvaluateInFocus(FTrue, NoFocus)
  else
    Result := Evaluator.EvaluateInFocus(FFalse, NoFocus);
end;

procedure TRun.ComputedName(Instr: TXsltInstr; const Focus: TLandrixXmlXPathFocus; Element: Boolean;
  out Uri, Prefix, Local: TLandrixXmlUtf8);
var
  Name: TLandrixXmlUtf8;
  I: Integer;
  Found: Boolean;
begin
  { a lexical QName: white space around it is allowed (XSLT 2.0 erratum E2;
    Saxon reports XTDE0820/XTDE0850. Saxon difference: computed-name-trim) }
  Name := Trim8(EvalAvt(Instr, Instr.NameAvt, Focus));
  I := Pos8(':', Name);
  if I > 0 then
  begin
    Prefix := System.Copy(Name, 1, I - 1);
    Local := System.Copy(Name, I + 1, Length(Name) - I);
  end
  else
  begin
    Prefix := '';
    Local := Name;
  end;
  if not IsNCName8(Local) or ((I > 0) and not IsNCName8(Prefix)) then
  begin
    if Element then
      Fail(Instr, 'XTDE0820', 'not a valid element name: "' + LandrixXmlUtf8ToString(Name) + '"')
    else
      Fail(Instr, 'XTDE0850', 'not a valid attribute name: "' + LandrixXmlUtf8ToString(Name) + '"');
  end;
  if not Element and (Name = 'xmlns') then
    Fail(Instr, 'XTDE0855', 'an attribute cannot be named xmlns');
  if Instr.NamespaceAvt <> nil then
  begin
    Uri := EvalAvt(Instr, Instr.NamespaceAvt, Focus);
    if (Uri = '') then
      Prefix := ''
    else if Uri = LandrixXmlNamespaceXml then
      Prefix := 'xml'
    else if not Element and (Prefix = 'xmlns') then
      { never a declaration (XSLT 3.0 11.3.2): the prefix is generated }
      Prefix := '';
    Exit;
  end;
  { the namespaces in scope at the instruction; the default namespace for
    an element only }
  Uri := '';
  if (Prefix = '') and not Element then
    Exit;
  Found := False;
  for I := 0 to Integer(Length(Instr.ScopePrefixes)) - 1 do
    if Instr.ScopePrefixes[I] = Prefix then
    begin
      Uri := Instr.ScopeUris[I];
      Found := True;
    end;
  if Prefix = 'xml' then
  begin
    Uri := LandrixXmlNamespaceXml;
    Found := True;
  end;
  if not Found and (Prefix <> '') then
  begin
    if Element then
      Fail(Instr, 'XTDE0830', 'the prefix "' + LandrixXmlUtf8ToString(Prefix) + '" is not declared')
    else
      Fail(Instr, 'XTDE0860', 'the prefix "' + LandrixXmlUtf8ToString(Prefix) + '" is not declared');
  end;
end;

{ The compiled stylesheet whose names (keys, decimal formats, functions)
  an expression evaluated by Evaluator sees: the part of its library
  package (the namespace #pkg: of its static context names it), else the
  stylesheet }
function TRun.CallerPart(Evaluator: TLandrixXmlXPathEvaluator): TXsltCompiled;
var
  S: TLandrixXmlUtf8;
begin
  Result := FC;
  if (FC.Parts.Count > 0) and (Evaluator.CallerExpression <> nil) and
    Evaluator.CallerExpression.LookupNamespace('#pkg:', S) then
    Result := TXsltCompiled(FC.Parts[StrToInt(LandrixXmlUtf8ToString(S))]);
end;

{ the part of the module (index of FC.ModuleUris) }
function TRun.ModulePart(Module: Integer): TXsltCompiled;
begin
  Result := FC;
  if (Module >= 0) and (Module < Length(FC.ModuleParts)) and (FC.ModuleParts[Module] >= 0) then
    Result := TXsltCompiled(FC.Parts[FC.ModuleParts[Module]]);
end;

{ the part of the instruction }
function TRun.InstrPart(Instr: TXsltInstr): TXsltCompiled;
begin
  Result := FC;
  if Instr.Part <> nil then
    Result := TXsltCompiled(Instr.Part);
end;

{ the unnamed mode of the package of a body (a function, a key) }
function TRun.BodyMode(Body: TObjectList): TXsltMode;
begin
  if (Body <> nil) and (Body.Count > 0) then
    Result := InstrPart(TXsltInstr(Body[0])).FindMode('')
  else
    Result := FC.FindMode('');
end;

{ the unnamed mode of the package of a global variable or parameter }
function TRun.GlobalMode(G: TXsltGlobal): TXsltMode;
begin
  if G.Part <> nil then
    Result := TXsltCompiled(G.Part).FindMode('')
  else
    Result := FC.FindMode('');
end;

{ A copy of Tree (a document or a tree without document node) without
  the white space text nodes xsl:strip-space removes: those whose parent
  element XsltStripsSpace names, unless the nearest xml:space attribute
  of the parent or an ancestor is "preserve". Positions in the source
  are not kept. }
function TRun.StrippedCopy(Tree: TLandrixXmlXPathTree; Part: TXsltCompiled): TLandrixXmlXPathTree;
var
  T: TLandrixXmlXPathTree;

  function IsWhite(const S: TLandrixXmlUtf8): Boolean;
  var
    I: Integer;
  begin
    Result := False;
    for I := 1 to Length(S) do
      if not (S[I] in [#9, #10, #13, ' ']) then
        Exit;
    Result := True;
  end;

  { Preserve: an xml:space="preserve" is in force at the parent }
  procedure Walk(I: Integer; Preserve: Boolean; Depth: Integer);
  var
    C, A, K: Integer;
    Prefixes, Uris: TLandrixXmlUtf8Array;
    Strip: Boolean;
  begin
    { a tree built through the API has no depth limit }
    CheckCopy(@C, Depth);
    Prefixes := nil;
    Uris := nil;
    case Tree.Kind[I] of
      xnkDocument:
        begin
          C := Tree.FirstChild(I);
          while C >= 0 do
          begin
            Walk(C, False, Depth + 1);
            C := Tree.NextSibling[C];
          end;
        end;
      xnkElement:
        begin
          T.BuildStartElement(Tree.NamespaceUriUtf8(I), Tree.PrefixUtf8(I), Tree.LocalNameUtf8(I));
          Tree.GetDeclarations(I, Prefixes, Uris);
          for K := 0 to Integer(Length(Prefixes)) - 1 do
            T.BuildNamespace(Prefixes[K], Uris[K]);
          for A := I + 1 to I + Tree.AttributeCount[I] do
          begin
            T.BuildAttribute(Tree.NamespaceUriUtf8(A), Tree.PrefixUtf8(A), Tree.LocalNameUtf8(A), Tree.ValueUtf8(A));
            { a value other than "preserve" counts as "default", as in
              Saxon }
            if (Tree.LocalNameUtf8(A) = 'space') and
              (Tree.NamespaceUriUtf8(A) = 'http://www.w3.org/XML/1998/namespace') then
              Preserve := Tree.ValueUtf8(A) = 'preserve';
          end;
          Strip := not Preserve and XsltStripsSpace(Part, Tree.NamespaceUriUtf8(I), Tree.LocalNameUtf8(I));
          C := Tree.FirstChild(I);
          while C >= 0 do
          begin
            if not (Strip and (Tree.Kind[C] = xnkText) and IsWhite(Tree.ValueUtf8(C))) then
              Walk(C, Preserve, Depth + 1);
            C := Tree.NextSibling[C];
          end;
          T.BuildEndElement;
        end;
      xnkText:
        T.BuildText(Tree.ValueUtf8(I));
      xnkComment:
        T.BuildComment(Tree.ValueUtf8(I));
      xnkProcessingInstruction:
        T.BuildProcessingInstruction(Tree.LocalNameUtf8(I), Tree.ValueUtf8(I));
      xnkAttribute:
        { only an attribute at the top (those of an element are copied with
          it) }
        T.BuildAttribute(Tree.NamespaceUriUtf8(I), Tree.PrefixUtf8(I), Tree.LocalNameUtf8(I), Tree.ValueUtf8(I));
    end;
  end;

var
  I: Integer;
begin
  T := TLandrixXmlXPathTree.Create;
  try
    T.BeginBuild((Tree.Count > 0) and (Tree.Kind[0] = xnkDocument));
    if (Tree.Count > 0) and (Tree.Kind[0] = xnkDocument) then
      Walk(0, False, 0)
    else
    begin
      I := 0;
      while (I >= 0) and (I < Tree.Count) do
      begin
        Walk(I, False, 0);
        I := Tree.NextSibling[I];
      end;
    end;
    T.EndBuild;
    T.BaseUri := Tree.BaseUri;
  except
    T.Free;
    raise;
  end;
  Result := T;
end;

{ a document node item of the new tree T, with the raw text parts Raw of
  its tree (freed or kept) }
function TRun.AddDocument(T: TLandrixXmlXPathTree; var Raw: TRawDocument): TLandrixXmlXPathSequence;
begin
  Result := LandrixXmlXPathNodeItem(AddTree(T));
  if (Raw <> nil) and (Length(Raw.Parts.RawNodes) > 0) then
  begin
    Raw.Node := Result.Items[0].Node;
    if FRawDocuments = nil then
      FRawDocuments := TObjectList.Create;
    FRawDocuments.Add(Raw);
    Raw := nil;
  end;
end;

{ the raw text parts of the tree of the document node Node (AddDocument),
  nil for none }
function TRun.RawParts(Node: Integer): TXPathOutputProperties;
var
  I: Integer;
begin
  Result := nil;
  if FRawDocuments = nil then
    Exit;
  for I := Integer(FRawDocuments.Count) - 1 downto 0 do
    if TRawDocument(FRawDocuments[I]).Node <= Node then
    begin
      if TRawDocument(FRawDocuments[I]).Node = Node then
        Result := TRawDocument(FRawDocuments[I]).Parts;
      Exit;
    end;
end;

procedure TRun.AddRawText(Node: Integer);
begin
  if FRawTextCount = Length(FRawTexts) then
    SetLength(FRawTexts, 2 * FRawTextCount + 16);
  FRawTexts[FRawTextCount] := Node;
  Inc(FRawTextCount);
end;

{ the nodes are numbered in the order their trees are added: the list is
  sorted }
function TRun.IsRawText(Node: Integer): Boolean;
var
  Lo, Hi, Mid: Integer;
begin
  Result := False;
  Lo := 0;
  Hi := FRawTextCount - 1;
  while Lo <= Hi do
  begin
    Mid := (Lo + Hi) div 2;
    if FRawTexts[Mid] = Node then
    begin
      Result := True;
      Exit;
    end;
    if FRawTexts[Mid] < Node then
      Lo := Mid + 1
    else
      Hi := Mid - 1;
  end;
end;

{ copy-namespaces="no" (FNoNamespaces) as Saxon does it: below the top of
  the copy an element has the namespaces its names need and those of the
  place the copy goes to (InsPrefixes, InsUris; its own names win), not
  those of its copied parent; one its names need that the copied parent
  does not have is declared again. Ancestors: -1, or for snapshot(), which
  has copied the ancestors already, 1 if the parent has a default
  namespace, else 0 }
procedure TRun.CopyNode(Node: Integer; R: TReceiver; Ancestors: Integer);
var
  T: TLandrixXmlXPathTree;
  Base, Root: Integer;
  InsPrefixes, InsUris: TLandrixXmlUtf8Array;
  { FCopyRaw and the next of its parts }
  Raw: TXPathOutputProperties;
  RawNext: Integer;

  { the binding of Prefix the place of the copy gives }
  function Inserted(const Prefix: TLandrixXmlUtf8; out Uri: TLandrixXmlUtf8): Boolean;
  var
    K: Integer;
  begin
    for K := 0 to Integer(Length(InsPrefixes)) - 1 do
      if InsPrefixes[K] = Prefix then
      begin
        Uri := InsUris[K];
        Result := True;
        Exit;
      end;
    Uri := '';
    Result := False;
  end;

  { whether the names of element I (its own or an attribute's) use Prefix,
    with the URI }
  function NameUses(I: Integer; const Prefix: TLandrixXmlUtf8; out Uri: TLandrixXmlUtf8): Boolean;
  var
    A: Integer;
  begin
    Result := True;
    if (T.PrefixUtf8(I) = Prefix) and ((Prefix <> '') or (T.NamespaceUriUtf8(I) <> '')) then
    begin
      Uri := T.NamespaceUriUtf8(I);
      Exit;
    end;
    if Prefix <> '' then
      for A := I + 1 to I + T.AttributeCount[I] do
        if T.PrefixUtf8(A) = Prefix then
        begin
          Uri := T.NamespaceUriUtf8(A);
          Exit;
        end;
    Uri := '';
    Result := False;
  end;

  { whether the copy of the parent of I has the binding }
  function ParentHas(I: Integer; const Prefix, Uri: TLandrixXmlUtf8): Boolean;
  var
    P: Integer;
    U: TLandrixXmlUtf8;
  begin
    P := T.Parent[I];
    if (P >= 0) and (T.Kind[P] = xnkElement) and NameUses(P, Prefix, U) then
      Result := U = Uri
    else
      Result := Inserted(Prefix, U) and (U = Uri);
  end;

  { whether a copied ancestor of I has a name in no namespace (Saxon: its
    xmlns="" holds for the elements below, not the place's default) }
  function BelowNoNamespace(I: Integer): Boolean;
  var
    P: Integer;
  begin
    Result := True;
    P := I;
    while P <> Root do
    begin
      P := T.Parent[P];
      if (T.Kind[P] = xnkElement) and (T.PrefixUtf8(P) = '') and (T.NamespaceUriUtf8(P) = '') then
        Exit;
    end;
    Result := False;
  end;

  procedure NoNamespaces(I: Integer);
  var
    K, A: Integer;
    U: TLandrixXmlUtf8;
  begin
    { the place's namespaces the names do not override; the default one
      for a prefixed name only }
    for K := 0 to Integer(Length(InsPrefixes)) - 1 do
      if (InsPrefixes[K] <> '') and not NameUses(I, InsPrefixes[K], U) then
        R.NamespaceNode(InsPrefixes[K], InsUris[K]);
    if T.PrefixUtf8(I) <> '' then
    begin
      if BelowNoNamespace(I) or not Inserted('', U) then
        U := '';
      R.NamespaceNode('', U);
    end;
    { what the names need and the copied parent does not have }
    if (T.PrefixUtf8(I) <> '') and not ParentHas(I, T.PrefixUtf8(I), T.NamespaceUriUtf8(I)) then
      R.ForceNamespace(T.PrefixUtf8(I), T.NamespaceUriUtf8(I));
    for A := I + 1 to I + T.AttributeCount[I] do
      if (T.PrefixUtf8(A) <> '') and (T.PrefixUtf8(A) <> 'xml') and (T.PrefixUtf8(A) <> T.PrefixUtf8(I)) and
        not ParentHas(I, T.PrefixUtf8(A), T.NamespaceUriUtf8(A)) then
        R.ForceNamespace(T.PrefixUtf8(A), T.NamespaceUriUtf8(A));
  end;

  { a text node with raw parts }
  procedure RawText(I: Integer);
  var
    S, Part: TLandrixXmlUtf8;
    Done: Integer;
  begin
    S := T.ValueUtf8(I);
    Done := 0;
    while (RawNext < Integer(Length(Raw.RawNodes))) and (Raw.RawNodes[RawNext] = I) do
    begin
      if Raw.RawStarts[RawNext] > Done + 1 then
        R.Characters(Copy(S, Done + 1, Raw.RawStarts[RawNext] - Done - 1));
      Part := Copy(S, Raw.RawStarts[RawNext], Raw.RawLengths[RawNext]);
      if Raw.RawCData[RawNext] <> 0 then
        R.CDataCharacters(Part)
      else
        R.RawCharacters(Part);
      Done := Raw.RawStarts[RawNext] + Raw.RawLengths[RawNext] - 1;
      Inc(RawNext);
    end;
    if Done < Integer(Length(S)) then
      R.Characters(Copy(S, Done + 1, MaxInt));
  end;

  { InDefault: the parent in the tree has a default namespace }
  procedure Walk(I, Depth: Integer; InDefault: Boolean);
  var
    C, A, K: Integer;
    Prefixes, Uris: TLandrixXmlUtf8Array;
    HasDefault: Boolean;
    Uri: TLandrixXmlUtf8;
  begin
    { a tree built through the API has no depth limit }
    CheckCopy(@C, Depth);
    Prefixes := nil;
    Uris := nil;
    case T.Kind[I] of
      xnkDocument:
        begin
          C := T.FirstChild(I);
          while C >= 0 do
          begin
            Walk(C, Depth + 1, False);
            C := T.NextSibling[C];
          end;
        end;
      xnkElement:
        begin
          HasDefault := False;
          R.StartElement(T.NamespaceUriUtf8(I), T.PrefixUtf8(I), T.LocalNameUtf8(I));
          if not FNoNamespaces then
          begin
            T.InScopeNamespacesUtf8(I, Prefixes, Uris);
            for K := 0 to Integer(Length(Prefixes)) - 1 do
            begin
              if Prefixes[K] = '' then
                HasDefault := True;
              if Prefixes[K] <> 'xml' then
                R.NamespaceNode(Prefixes[K], Uris[K]);
            end;
            { xmlns="" on an element with a prefix: it has the default
              namespace of the place of the copy, if any, not that of its
              copied parent }
            if InDefault and not HasDefault and (T.PrefixUtf8(I) <> '') then
            begin
              if not Inserted('', Uri) then
                Uri := '';
              R.NamespaceNode('', Uri);
            end;
          end
          else if I <> Root then
            NoNamespaces(I);
          for A := I + 1 to I + T.AttributeCount[I] do
            R.Attribute(T.NamespaceUriUtf8(A), T.PrefixUtf8(A), T.LocalNameUtf8(A), T.ValueUtf8(A));
          C := T.FirstChild(I);
          while C >= 0 do
          begin
            Walk(C, Depth + 1, HasDefault);
            C := T.NextSibling[C];
          end;
          R.EndElement;
        end;
      xnkAttribute:
        R.Attribute(T.NamespaceUriUtf8(I), T.PrefixUtf8(I), T.LocalNameUtf8(I), T.ValueUtf8(I));
      xnkText:
        if (Raw <> nil) and (RawNext < Integer(Length(Raw.RawNodes))) and (Raw.RawNodes[RawNext] = I) then
          RawText(I)
        else
          R.Characters(T.ValueUtf8(I));
      xnkComment:
        R.Comment(T.ValueUtf8(I));
      xnkProcessingInstruction:
        R.ProcessingInstruction(T.LocalNameUtf8(I), T.ValueUtf8(I));
    end;
  end;

begin
  Raw := FCopyRaw;
  FCopyRaw := nil;
  RawNext := 0;
  if Node >= LandrixXmlXPathNamespaceBase then
  begin
    R.NamespaceNode(FEvaluator.NamespacePrefix(Node), FEvaluator.NamespaceUri(Node));
    Exit;
  end;
  T := FEvaluator.TreeOfNode(Node, Base);
  Root := Node - Base;
  InsPrefixes := nil;
  InsUris := nil;
  { only where content follows: an element, a document with children;
    with the namespaces only for an element with more than one text }
  if FNoNamespaces and ((T.Kind[Root] = xnkElement) or (T.Kind[Root] = xnkDocument) and
    (T.FirstChild(Root) >= 0)) or not FNoNamespaces and (Ancestors < 0) and (T.Kind[Root] in [xnkElement, xnkDocument]) and
    (T.SubtreeEnd[Root] > Root + T.AttributeCount[Root] + 1) then
    R.InheritedNamespaces(InsPrefixes, InsUris);
  Walk(Root, 0, Ancestors = 1);
end;

{ xsl:copy: a shallow copy of the context item, or of the item select
  gives (XSLT 3.0; nothing for none, XTTE3180 for more than one), which
  is the focus of the body then, without a current template rule (as in
  xsl:for-each: xsl:next-match and xsl:apply-imports are XTDE0560) }
procedure TRun.CopyInstr(Instr: TXsltInstr; const Focus: TLandrixXmlXPathFocus; Mode: TXsltMode; R: TReceiver);
var
  S: TLandrixXmlXPathSequence;
  SavedRule: TXsltRule;
begin
  if Instr.Select = nil then
  begin
    CopyFocus(Instr, Focus, Mode, R);
    Exit;
  end;
  S := Eval(Instr, Instr.Select, Focus);
  if S.Count = 0 then
    Exit;
  if S.Count > 1 then
    Fail(Instr, 'XTTE3180', 'the select of xsl:copy gives more than one item');
  SavedRule := FRule;
  FRule := nil;
  try
    CopyFocus(Instr, ItemFocus(S.Items[0], 1, 1), Mode, R);
  finally
    FRule := SavedRule;
  end;
end;

{ whether xsl:copy of the JNode Item takes the result of its body: the
  value is one map or one array }
function TRun.CopiesContent(const Item: TLandrixXmlXPathItem): Boolean;
var
  Value: TLandrixXmlXPathSequence;
begin
  Value := FEvaluator.JNodeValue(Item);
  Result := (Value.Count = 1) and (Value.Items[0].Kind in [xikMap, xikArray]);
end;

{ xsl:copy for each item of Items (as in xsl:for-each without a current
  template rule) }
function TRun.CopiedItems(Instr: TXsltInstr; const Items: TLandrixXmlXPathSequence;
  Mode: TXsltMode): TLandrixXmlXPathSequence;
var
  S: TSequenceReceiver;
  SavedRule: TXsltRule;
  I: Integer;
begin
  S := TSequenceReceiver.Create(Self);
  SavedRule := FRule;
  FRule := nil;
  try
    S.BaseUri := Instr.BaseUri;
    for I := 0 to Integer(Items.Count) - 1 do
      CopyFocus(Instr, ItemFocus(Items.Items[I], I + 1, Items.Count), Mode, S);
    Result := S.Items;
  finally
    FRule := SavedRule;
    S.Free;
  end;
end;

{ xsl:copy of a JNode (XSLT 4.0 11.9.1.2): a new one without a parent that
  has the same key. That of an array has an array with a member for each
  item of Content, that of a map a map made of Content, that of several
  items Content, the copies of the items; any other one the value of the
  original. }
function TRun.CopiedJNode(Instr: TXsltInstr; const Item: TLandrixXmlXPathItem;
  const Content: TLandrixXmlXPathSequence): TLandrixXmlXPathItem;
var
  Value: TLandrixXmlXPathSequence;
begin
  Value := FEvaluator.JNodeValue(Item);
  if Value.Count > 1 then
    Value := Content
  else if CopiesContent(Item) then
    if Value.Items[0].Kind = xikArray then
      Value := SingleItem(ArrayOfItems(Content))
    else
      Value := SingleItem(MergedMap(Instr, FEvaluator.JNodeEntries(Content),
        LandrixXmlXPathStringItem('use-last'), False));
  Result := FEvaluator.CopyJNode(Item, Value);
end;

{ xsl:copy of the item of Focus }
procedure TRun.CopyFocus(Instr: TXsltInstr; const Focus: TLandrixXmlXPathFocus; Mode: TXsltMode; R: TReceiver);
var
  T: TLandrixXmlXPathTree;
  Base, I, K: Integer;
  Prefixes, Uris: TLandrixXmlUtf8Array;
  Uri: TLandrixXmlUtf8;
  F: TLandrixXmlXPathFocus;
begin
  Prefixes := nil;
  Uris := nil;
  F := Focus;
  if F.Node < 0 then
  begin
    if F.Item.Count = 0 then
      Fail(Instr, 'XTTE0945', 'xsl:copy without a context item');
    if (F.Item.Items[0].Kind = xikJNode) and FC.Xslt40 then
    begin
      if CopiesContent(F.Item.Items[0]) then
        R.Item(CopiedJNode(Instr, F.Item.Items[0], BodySequence(Instr.Body, Instr.BaseUri, F, Mode)), False)
      else if FEvaluator.JNodeValue(F.Item.Items[0]).Count > 1 then
        R.Item(CopiedJNode(Instr, F.Item.Items[0], CopiedItems(Instr, FEvaluator.JNodeValue(F.Item.Items[0]), Mode)),
          False)
      else
        R.Item(CopiedJNode(Instr, F.Item.Items[0], LandrixXmlXPathEmpty), False);
    end
    else
      R.Item(F.Item.Items[0], False);
    Exit;
  end;
  if F.Node >= LandrixXmlXPathNamespaceBase then
  begin
    CopyNode(F.Node, R);
    Exit;
  end;
  T := FEvaluator.TreeOfNode(F.Node, Base);
  I := F.Node - Base;
  case T.Kind[I] of
    xnkDocument:
      { a document node of its own (an attribute in it is XTDE0420; in a
        tree, its content stays apart from adjacent atomic values) }
      R.Item(BodyDocument(Instr.Body, T.BaseUri, F, Mode, R).Items[0], False);
    xnkElement:
      begin
        { a copy at the top of a sequence has the original's base URI (none
          if it has none), one with an xml:base attribute the static base
          URI of the xsl:copy for it }
        if R.KeepsItems then
        begin
          if not LandrixXmlXPathNodeBaseUri(T, I, Uri) then
            Uri := '';
          R.SetNextBase(Uri, Instr.BaseUri);
        end;
        R.StartElement(T.NamespaceUriUtf8(I), T.PrefixUtf8(I), T.LocalNameUtf8(I));
        { copy-namespaces="no": only the namespaces the names need }
        if not Instr.NoNamespaces then
        begin
          T.InScopeNamespacesUtf8(I, Prefixes, Uris);
          for K := 0 to Integer(Length(Prefixes)) - 1 do
            if Prefixes[K] <> 'xml' then
              R.NamespaceNode(Prefixes[K], Uris[K]);
        end;
        { use-attribute-sets applies to an element only }
        if Instr.UseSets <> nil then
          DoUseAttributeSets(Instr.UseSets, F, Mode, R);
        Exec(Instr.Body, F, Mode, R);
        R.EndElement;
      end;
  else
    CopyNode(F.Node, R);
  end;
end;

{ the value of an attribute that is a parameter with an atomic type
  (TXsltWithParam.Avt): an xs:untypedAtomic, which the called template
  casts }
function TRun.AttributeParam(Instr: TXsltInstr; P: TXsltWithParam;
  const Focus: TLandrixXmlXPathFocus): TLandrixXmlXPathSequence;
var
  It: TLandrixXmlXPathItem;
  V: TLandrixXmlUtf8;
begin
  V := EvalAvt(Instr, P.Avt, Focus);
  if P.AvtBoolean then
  begin
    V := Trim8(V);
    if not XsltIsYesNo(V) then
      Fail(Instr, 'XTDE0030', LandrixXmlUtf8ToString(P.Name) + '="' + LandrixXmlUtf8ToString(V) +
        '" is neither yes nor no');
    if V = 'yes' then
      V := 'true'
    else if V = 'no' then
      V := 'false';
  end;
  It.Kind := xikUntypedAtomic;
  It.Node := -1;
  It.Bits := 0;
  It.Text := V;
  It.Payload := nil;
  Result := LandrixXmlXPathEmpty;
  LandrixXmlXPathAppend(Result, It);
  if P.AvtQName <> nil then
    Result := Eval(Instr, P.AvtQName, ItemFocus(It, 1, 1));
end;

function TRun.Supplied(Instr: TXsltInstr; const Focus: TLandrixXmlXPathFocus; Mode: TXsltMode): TSuppliedArray;
var
  I, N: Integer;
  P: TXsltWithParam;
begin
  Result := nil;
  N := 0;
  for I := 0 to Integer(Instr.Params.Count) - 1 do
  begin
    P := TXsltWithParam(Instr.Params[I]);
    if P.Tunnel then
      Continue;
    SetLength(Result, N + 1);
    Result[N].Name := P.Name;
    if P.Avt <> nil then
      Result[N].Value := AttributeParam(Instr, P, Focus)
    else
      Result[N].Value := VariableValue(Instr, P.BaseUri, P.Select, P.Body, P.HasAs, P.AsType, P.Name, Focus, Mode);
    Inc(N);
  end;
end;

{ the tunnel parameters for the templates Instr invokes: those received,
  with the tunnel xsl:with-param of Instr added (replacing one of the
  same name) }
function TRun.Tunnelled(Instr: TXsltInstr; const Focus: TLandrixXmlXPathFocus; Mode: TXsltMode): TSuppliedArray;
var
  I, J, N: Integer;
  P: TXsltWithParam;
begin
  Result := Copy(FTunnel, 0, Length(FTunnel));
  for I := 0 to Integer(Instr.Params.Count) - 1 do
  begin
    P := TXsltWithParam(Instr.Params[I]);
    if not P.Tunnel then
      Continue;
    N := Integer(Length(Result));
    for J := 0 to Integer(Length(Result)) - 1 do
      if Result[J].Name = P.Name then
        N := J;
    if N = Length(Result) then
      SetLength(Result, N + 1);
    Result[N].Name := P.Name;
    Result[N].Value := VariableValue(Instr, P.BaseUri, P.Select, P.Body, P.HasAs, P.AsType, P.Name, Focus, Mode);
  end;
end;

{ The first rule of Mode that matches the context item of Focus, in the
  order rules are tried; only those after After (if not nil) and with a
  precedence from Lowest to Highest. An item that is no node matches only
  "." and ".[...]", which are among Mode.Others. }
function TRun.FindRule(Mode: TXsltMode; const Focus: TLandrixXmlXPathFocus; After: TXsltRule;
  Lowest, Highest: Integer; Same: TXsltRule): TXsltRule;
var
  T: TLandrixXmlXPathTree;
  Base, I, A, B: Integer;
  Key: string;
  Named: TList;
  Cand: TXsltRule;
  UseNamed, Passed: Boolean;

  function Better(X, Y: TXsltRule): Boolean;
  begin
    { X is tried before Y (a rule of a using package first, XSLT 3.0
      3.5.4) }
    if X.Layer <> Y.Layer then
      Result := X.Layer > Y.Layer
    else if X.Precedence <> Y.Precedence then
      Result := X.Precedence > Y.Precedence
    else if X.Priority <> Y.Priority then
      Result := X.Priority > Y.Priority
    else
      Result := X.Order > Y.Order;
  end;

begin
  Result := nil;
  Named := nil;
  Key := '';
  { (the rules for namespace nodes are among Mode.Others) }
  if (Focus.Node >= 0) and (Focus.Node < LandrixXmlXPathNamespaceBase) then
  begin
    T := FEvaluator.TreeOfNode(Focus.Node, Base);
    I := Focus.Node - Base;
    if T.Kind[I] = xnkElement then
      Key := 'e' + LandrixXmlUtf8ToKey(XsltClarkOf(T.NamespaceUriUtf8(I), T.LocalNameUtf8(I)))
    else if T.Kind[I] = xnkAttribute then
      Key := 'a' + LandrixXmlUtf8ToKey(XsltClarkOf(T.NamespaceUriUtf8(I), T.LocalNameUtf8(I)));
  end;
  if (Key <> '') and Mode.Named.Find(Key, A) then
    Named := TList(Mode.Named.Objects[A]);
  { both lists in the order they are tried: merged }
  A := 0;
  B := 0;
  Passed := After = nil;
  { current() in the pattern is the item matched, also in ".[...]". Saxon
    difference: dot-pattern-current }
  FEvaluator.CurrentNode := Focus.Node;
  if Focus.Node >= 0 then
    FCurrent := LandrixXmlXPathEmpty
  else
    FCurrent := Focus.Item;
  while True do
  begin
    UseNamed := (Named <> nil) and (A < Named.Count) and
      ((B >= Mode.Others.Count) or Better(TXsltRule(Named[A]), TXsltRule(Mode.Others[B])));
    if not UseNamed and (B >= Mode.Others.Count) then
      Exit;
    if UseNamed then
    begin
      Cand := TXsltRule(Named[A]);
      Inc(A);
    end
    else
    begin
      Cand := TXsltRule(Mode.Others[B]);
      Inc(B);
    end;
    { the merged order is the same on every call: the rules after After
      are those that follow it here }
    if not Passed then
    begin
      if Cand = After then
      begin
        Passed := True;
        Continue;
      end;
      if not Better(After, Cand) then
        Continue;
      { After is not among the rules tried for this item: the rules
        that come after it are those it is better than }
      Passed := True;
    end;
    { the rules are tried by package, precedence, then priority: none
      after a lower one has those of Same }
    if (Same <> nil) and ((Cand.Layer <> Same.Layer) or (Cand.Precedence <> Same.Precedence) or
      (Cand.Priority <> Same.Priority)) then
      Exit;
    if (Cand.Precedence < Lowest) or (Cand.Precedence > Highest) then
      Continue;
    if (After <> nil) and After.OneRule and (Cand.Template = After.Template) then
      Continue;
    if FocusMatches(Cand.Pattern, Focus, Cand.Relative) then
    begin
      Result := Cand;
      Exit;
    end;
  end;
end;

{ the parameters of T in the new frame: supplied (converted) or their
  defaults }
procedure TRun.BindParams(T: TXsltTemplate; const Focus: TLandrixXmlXPathFocus; Mode: TXsltMode;
  const Params: TSuppliedArray);
var
  I, J: Integer;
  P: TXsltInstr;
  Found: Boolean;
  V: TLandrixXmlXPathSequence;
  Given: TSuppliedArray;
begin
  Given := nil;
  for I := 0 to Integer(T.Params.Count) - 1 do
  begin
    P := TXsltInstr(T.Params[I]);
    Found := False;
    if P.Tunnel then
      Given := FTunnel
    else
      Given := Params;
    for J := 0 to Integer(Length(Given)) - 1 do
      if Given[J].Name = P.VarName then
      begin
        V := Given[J].Value;
        if P.HasAs then
          try
            V := FEvaluator.ConvertSequence(V, P.AsType, '$' + LandrixXmlUtf8ToString(P.VarName));
          except
            on E: ELandrixXmlXPathError do
              if E.Code = xecLimit then
                raise
              else
                raise ELandrixXmlXsltError.CreateXslt(xecXslt, DeclarationCode(E, 'XTTE0590'),
                  System.Copy(E.Message, Length(E.XPathCode) + 3, MaxInt), P.Module, P.Line, P.Column);
          end;
        FEvaluator.BindOwnValue(P.Slot, V);
        Found := True;
      end;
    if Found then
      Continue;
    if P.Required then
      raise ELandrixXmlXsltError.CreateXslt(xecXslt, 'XTDE0700', 'the required parameter ' +
        LandrixXmlUtf8ToString(P.VarName) + ' is not supplied', P.Module, P.Line, P.Column);
    FEvaluator.BindOwnValue(P.Slot, VariableValue(P, P.BaseUri, P.Select, P.Body, P.HasAs, P.AsType, P.VarName, Focus, Mode));
  end;
end;

{ the body of a template with "as": its result converted }
procedure TRun.TypedBody(T: TXsltTemplate; const Focus: TLandrixXmlXPathFocus; Mode: TXsltMode; R: TReceiver);
var
  I: Integer;
  V: TLandrixXmlXPathSequence;
  S: TSequenceReceiver;
begin
  S := TSequenceReceiver.Create(Self);
  try
    Exec(T.Body, Focus, Mode, S);
    try
      V := FEvaluator.ConvertSequence(S.Items, T.AsType, 'template ' + LandrixXmlUtf8ToString(T.Name));
    except
      { XTTE0505, as Saxon }
      on E: ELandrixXmlXPathError do
        if E.Code = xecLimit then
          raise
        else
          raise ELandrixXmlXsltError.CreateXslt(xecXslt, DeclarationCode(E, 'XTTE0505'),
          System.Copy(E.Message, Length(E.XPathCode) + 3, MaxInt), T.Module, T.Line, T.Column);
    end;
  finally
    S.Free;
  end;
  for I := 0 to Integer(V.Count) - 1 do
    R.Item(V.Items[I], False);
end;

const
  { the most results a run remembers for the functions with cache="yes"
    together; later results are not remembered }
  MaxMemoEntries = 100000;

{ The key of a call of T (cache="yes") with the converted arguments Args
  under which CallFunction remembers its result: False if an argument
  holds a node or a function item (a call is then not remembered). Two
  calls have the same key if T is the same and the arguments have the
  same number of items, each of the same type with the same value: an
  xs:double or xs:float by its bits (two doubles can share their string
  value), the others by their string value (a QName also by its
  namespace URI), as values of one type with one string value cannot be
  told apart (XSLT 3.0 section 10.3.8). }
function TRun.MemoKey(T: TXsltTemplate; const Args: array of TLandrixXmlXPathSequence; out Key: string): Boolean;
var
  I, J: Integer;
  It: TLandrixXmlXPathItem;
  K, Part: TLandrixXmlUtf8;
begin
  Result := False;
  Key := '';
  { not the name: two packages can have a function of one name and arity,
    and so have an override and its xsl:original }
  K := LandrixXmlStringToUtf8(IntToStr(T.FunctionIndex) + '#' + IntToStr(Length(Args)));
  for I := 0 to Integer(Length(Args)) - 1 do
  begin
    K := K + ';' + LandrixXmlStringToUtf8(IntToStr(Args[I].Count));
    for J := 0 to Args[I].Count - 1 do
    begin
      It := Args[I].Items[J];
      if It.Kind in LandrixXmlXPathNonAtomicKinds then
        Exit;
      if It.Kind in [xikDouble, xikFloat] then
        Part := LandrixXmlStringToUtf8(IntToHex(It.Bits, 16))
      else
        Part := FEvaluator.ItemString(It);
      if It.Kind = xikQName then
        Part := Part + ' ' + FEvaluator.ItemString(FEvaluator.EvaluateInFocus(FKeyNormExpr,
          ItemFocus(It, 1, 1)).Items[0]);
      K := K + ',' + LandrixXmlStringToUtf8(IntToStr(Ord(It.Kind))) + ':' +
        LandrixXmlStringToUtf8(IntToStr(Length(Part))) + ':' + Part;
    end;
  end;
  Key := LandrixXmlUtf8ToKey(K);
  Result := True;
end;

{ V, the argument for the parameter P of a stylesheet function, converted
  to its type (XPTY0004). This routine, FunctionResult and Remember are
  apart from CallFunction to keep its frame small. }
procedure TRun.FunctionArgument(P: TXsltInstr; var V: TLandrixXmlXPathSequence);
begin
  try
    V := FEvaluator.ConvertSequence(V, P.AsType, '$' + LandrixXmlUtf8ToString(P.VarName));
  except
    on E: ELandrixXmlXPathError do
      raise ELandrixXmlXsltError.CreateXslt(XsltCodeOf(E), E.XPathCode,
        System.Copy(E.Message, Length(E.XPathCode) + 3, MaxInt), P.Module, P.Line, P.Column);
  end;
end;

{ V, the result of the stylesheet function T, converted to its type
  (XTTE0780) }
procedure TRun.FunctionResult(T: TXsltTemplate; var V: TLandrixXmlXPathSequence);
begin
  try
    V := FEvaluator.ConvertSequence(V, T.AsType, 'function ' + LandrixXmlUtf8ToString(T.Name));
  except
    on E: ELandrixXmlXPathError do
      if E.Code = xecLimit then
        raise
      else
        raise ELandrixXmlXsltError.CreateXslt(xecXslt, DeclarationCode(E, 'XTTE0780'),
          System.Copy(E.Message, Length(E.XPathCode) + 3, MaxInt), T.Module, T.Line, T.Column);
  end;
end;

{ V, the result of a function with cache="yes", kept under Key (MemoKey)
  unless it holds a node or a function item or MaxMemoEntries are kept }
procedure TRun.Remember(const Key: string; var V: TLandrixXmlXPathSequence);
var
  I: Integer;
  Entry: TMemoEntry;
begin
  for I := 0 to V.Count - 1 do
    if V.Items[I].Kind in LandrixXmlXPathNonAtomicKinds then
      Exit;
  if (FMemoKeys <> nil) and (FMemoKeys.Count >= MaxMemoEntries) then
    Exit;
  if FMemoKeys = nil then
  begin
    FMemoKeys := TXsltStringList.Create;
    FMemoKeys.CaseSensitive := True;
    FMemoKeys.Sorted := True;
    FMemoEntries := TObjectList.Create;
  end;
  { a copy without spare room, shared by every later call }
  Entry := TMemoEntry.Create;
  FMemoEntries.Add(Entry);
  Entry.Value.Count := V.Count;
  SetLength(Entry.Value.Items, V.Count);
  for I := 0 to V.Count - 1 do
    Entry.Value.Items[I] := V.Items[I];
  FMemoKeys.AddObject(Key, Entry);
  V := Entry.Value;
end;

{ A stylesheet function: its arguments converted to the parameter types
  (XPTY0004, as Saxon reports it), its body run without focus in a frame of its own, the
  result converted to its type (XTTE0780). With cache="yes" a result
  without nodes and function items is remembered for the run under the
  arguments (MemoKey) and given again for the same arguments without
  running the body (its xsl:message instructions then do not run again);
  an error is not remembered. A result is remembered also when the body
  made nodes (generate-id of a node made inside is then the same for
  the same arguments, as in Saxon). }
function TRun.CallFunction(T: TXsltTemplate; const Args: array of TLandrixXmlXPathSequence): TLandrixXmlXPathSequence;
var
  I, K, SavedNode, SavedDepth, Start: Integer;
  P: TXsltInstr;
  V, SavedCurrent: TLandrixXmlXPathSequence;
  Converted: TSequenceArray;
  S: TSequenceReceiver;
  SavedGroupActive, SavedRegexActive, SavedTemporary, SavedInFunction, SavedMerge, Memo: Boolean;
  SavedRule: TXsltRule;
  SavedTunnel: TSuppliedArray;
  SavedMode: TXsltMode;
  Key: string;
  SavedOutputUri: TLandrixXmlUtf8;
begin
  if FTemplateDepth >= FSettings.MaxTemplateDepth then
    raise ELandrixXmlXsltError.CreateXslt(xecLimit, 'FOER0000', 'templates and functions nested deeper than ' +
      IntToStr(FSettings.MaxTemplateDepth), T.Module, T.Line, T.Column);
  CheckStack(@I, T.Module, T.Line, T.Column);
  Inc(FTemplateDepth);
  { the caller's current() is still needed after the call; there is no
    current group inside a function }
  SavedNode := FEvaluator.CurrentNode;
  SavedCurrent := FCurrent;
  SavedGroupActive := FGroupActive;
  FGroupActive := False;
  { nor a current merge group }
  SavedMerge := FMergeActive;
  FMergeActive := False;
  { nor captured substrings of xsl:analyze-string }
  SavedRegexActive := FRegexActive;
  FRegexActive := False;
  { nor a current template rule; a temporary output state }
  SavedRule := FRule;
  FRule := nil;
  SavedTemporary := FTemporary;
  FTemporary := True;
  SavedInFunction := FInFunction;
  FInFunction := True;
  SavedOutputUri := FOutputUri;
  FOutputUri := '';
  SavedTunnel := FTunnel;
  FTunnel := nil;
  SavedMode := FCurrentMode;
  FCurrentMode := nil;
  SavedDepth := FModeLazyDepth;
  FModeLazyDepth := FEvaluator.LazyDepth;
  Start := Integer(FTrees.Count);
  FEvaluator.PushFrame(T.FrameSize);
  Converted := nil;
  Memo := False;
  Key := '';
  try
    if T.Cache then
      SetLength(Converted, T.Params.Count);
    for I := 0 to Integer(T.Params.Count) - 1 do
    begin
      P := TXsltInstr(T.Params[I]);
      V := LandrixXmlXPathEmpty;
      if I <= High(Args) then
        V := Args[I];
      if P.HasAs then
        FunctionArgument(P, V);
      if T.Cache then
        Converted[I] := V;
      FEvaluator.BindOwnValue(P.Slot, V);
    end;
    if T.Cache then
    begin
      Memo := MemoKey(T, Converted, Key);
      Converted := nil;
      if Memo and (FMemoKeys <> nil) and FMemoKeys.Find(Key, K) then
      begin
        Result := TMemoEntry(FMemoKeys.Objects[K]).Value;
        Exit;
      end;
    end;
    S := TSequenceReceiver.Create(Self);
    try
      Exec(T.Body, NoFocus, BodyMode(T.Body), S);
      Result := S.Items;
    finally
      S.Free;
    end;
    if T.HasAs then
      FunctionResult(T, Result);
    if Memo then
      Remember(Key, Result);
    ReleaseTrees(Start, Result, 0, nil);
  finally
    FEvaluator.PopFrame;
    FEvaluator.CurrentNode := SavedNode;
    FCurrent := SavedCurrent;
    FGroupActive := SavedGroupActive;
    FMergeActive := SavedMerge;
    FRegexActive := SavedRegexActive;
    FRule := SavedRule;
    FTemporary := SavedTemporary;
    FInFunction := SavedInFunction;
    FOutputUri := SavedOutputUri;
    FTunnel := SavedTunnel;
    FCurrentMode := SavedMode;
    FModeLazyDepth := SavedDepth;
    Dec(FTemplateDepth);
  end;
end;

{ XSLT 4.0 10.3.2: a form of a stylesheet function (TXsltTemplate
  .MainFunction): the function with the defaults of the parameters left
  out, or the default of a parameter; Focus is that of the caller }
function TRun.CallForm(F: TXsltTemplate; const Args: array of TLandrixXmlXPathSequence;
  const Focus: TLandrixXmlXPathFocus): TLandrixXmlXPathSequence;
var
  All: TSequenceArray;
  I: Integer;
begin
  if F.DefaultParam >= 0 then
  begin
    Result := DefaultArgument(F.MainFunction, F.DefaultParam, Focus);
    Exit;
  end;
  All := nil;
  SetLength(All, F.MainFunction.Params.Count);
  for I := 0 to Integer(Length(All)) - 1 do
    if I <= High(Args) then
      All[I] := Args[I]
    else
      All[I] := DefaultArgument(F.MainFunction, I, Focus);
  Result := CallFunction(F.MainFunction, All);
end;

{ the default value of the optional parameter Index of the function T,
  evaluated as a global variable is, but with the focus of the caller; the
  empty sequence if it has neither select nor content }
function TRun.DefaultArgument(T: TXsltTemplate; Index: Integer;
  const Focus: TLandrixXmlXPathFocus): TLandrixXmlXPathSequence;
var
  SavedMode: TXsltMode;
  P: TXsltInstr;
  SavedNode, SavedDepth: Integer;
  SavedCurrent: TLandrixXmlXPathSequence;
  SavedGroupActive, SavedRegexActive, SavedInFunction, SavedMerge: Boolean;
  SavedRule: TXsltRule;
  SavedTunnel: TSuppliedArray;
  SavedOutputUri: TLandrixXmlUtf8;
begin
  Result := LandrixXmlXPathEmpty;
  P := TXsltInstr(T.Params[Index]);
  SavedTunnel := nil;
  if (P.Select = nil) and (P.Body.Count = 0) then
    Exit;
  if FTemplateDepth >= FSettings.MaxTemplateDepth then
    raise ELandrixXmlXsltError.CreateXslt(xecLimit, 'FOER0000', 'templates and functions nested deeper than ' +
      IntToStr(FSettings.MaxTemplateDepth), P.Module, P.Line, P.Column);
  Inc(FTemplateDepth);
  SavedNode := FEvaluator.CurrentNode;
  SavedCurrent := FCurrent;
  SavedGroupActive := FGroupActive;
  FGroupActive := False;
  SavedMerge := FMergeActive;
  FMergeActive := False;
  SavedRegexActive := FRegexActive;
  FRegexActive := False;
  SavedMode := FCurrentMode;
  FCurrentMode := nil;
  SavedDepth := FModeLazyDepth;
  FModeLazyDepth := FEvaluator.LazyDepth;
  SavedRule := FRule;
  FRule := nil;
  SavedInFunction := FInFunction;
  FInFunction := False;
  SavedOutputUri := FOutputUri;
  FOutputUri := '';
  SavedTunnel := FTunnel;
  FTunnel := nil;
  FEvaluator.PushFrame(T.DefaultFrameSize);
  try
    Result := VariableValue(P, P.BaseUri, P.Select, P.Body, P.HasAs, P.AsType, P.VarName, Focus, BodyMode(P.Body));
  finally
    FEvaluator.PopFrame;
    FEvaluator.CurrentNode := SavedNode;
    FCurrent := SavedCurrent;
    FGroupActive := SavedGroupActive;
    FMergeActive := SavedMerge;
    FRegexActive := SavedRegexActive;
    FCurrentMode := SavedMode;
    FModeLazyDepth := SavedDepth;
    FRule := SavedRule;
    FInFunction := SavedInFunction;
    FOutputUri := SavedOutputUri;
    FTunnel := SavedTunnel;
    Dec(FTemplateDepth);
  end;
end;

{ Before a template or function call (Local: a variable of the caller's
  frame): the stack used since the start of the run against
  MaxStackBytes; a distance below zero or beyond 1 GB means another stack
  and is not checked. }
procedure TRun.CheckStack(Local: Pointer; const Module: TLandrixXmlUtf8; Line, Column: Integer);
var
  Used: Integer;
begin
  if FSettings.MaxStackBytes <= 0 then
    Exit;
  Used := LandrixXmlStackUsed(FStackBase, Local);
  if Used > FSettings.MaxStackBytes then
    raise ELandrixXmlXsltError.CreateXslt(xecLimit, 'FOER0000', 'templates and functions nested ' +
      IntToStr(FTemplateDepth) + ' deep use more than ' + IntToStr(FSettings.MaxStackBytes) + ' bytes of stack',
      Module, Line, Column);
end;

const
  { The depth of a tree that stripping and copying go down without a
    stack budget (MaxStackBytes 0, the default outside Windows, whose
    8 MB stack holds it): a tree built through the API has no limit. }
  MaxCopyDepth = 10000;

{ Before going down one level of a tree in StrippedCopy and CopyNode
  (Local: a variable of the caller's frame, Depth: its level). }
procedure TRun.CheckCopy(Local: Pointer; Depth: Integer);
var
  Used: Integer;
begin
  if FSettings.MaxStackBytes > 0 then
  begin
    Used := LandrixXmlStackUsed(FStackBase, Local);
    if Used > FSettings.MaxStackBytes then
      raise ELandrixXmlXsltError.CreateXslt(xecLimit, 'FOER0000', 'a tree ' + IntToStr(Depth) +
        ' levels deep is copied with more than ' + IntToStr(FSettings.MaxStackBytes) + ' bytes of stack', '', 0, 0);
  end
  else if Depth > MaxCopyDepth then
    raise ELandrixXmlXsltError.CreateXslt(xecLimit, 'FOER0000', 'a tree deeper than ' + IntToStr(MaxCopyDepth) +
      ' levels is copied', '', 0, 0);
end;

procedure TRun.Invoke(T: TXsltTemplate; const Focus: TLandrixXmlXPathFocus; Mode: TXsltMode;
  const Params: TSuppliedArray; R: TReceiver);
begin
  if FTemplateDepth >= FSettings.MaxTemplateDepth then
    raise ELandrixXmlXsltError.CreateXslt(xecLimit, 'FOER0000', 'templates nested deeper than ' +
      IntToStr(FSettings.MaxTemplateDepth), T.Module, T.Line, T.Column);
  CheckStack(@T, T.Module, T.Line, T.Column);
  { an abstract template that no package overrides (MakeAbsent): XTDE3052
    before its context item and parameters are looked at }
  if (T.Body.Count = 1) and (TXsltInstr(T.Body[0]).Kind = xskAbsent) then
    Exec(T.Body, Focus, Mode, R);
  { xsl:context-item: the focus the body sees }
  if (T.ContextUse <> ContextOptional) or (T.ContextTest <> nil) then
    InvokeIn(T, ContextChecked(T, Focus), Mode, Params, R)
  else
    InvokeIn(T, Focus, Mode, Params, R);
end;

{ ReleaseUnused around a template }
procedure TRun.MarkTemplate(R: TReceiver);
begin
  if 2 * FTemplateDepth + 1 >= Length(FTemplateMarks) then
    SetLength(FTemplateMarks, 4 * FTemplateDepth + 32);
  FTemplateMarks[2 * FTemplateDepth] := Integer(FTrees.Count);
  FTemplateMarks[2 * FTemplateDepth + 1] := ReceivedItems(R);
end;

procedure TRun.ReleaseTemplate(R: TReceiver);
begin
  ReleaseUnused(FTemplateMarks[2 * FTemplateDepth], R, FTemplateMarks[2 * FTemplateDepth + 1], nil);
end;

{ Invoke after the checks of xsl:context-item }
procedure TRun.InvokeIn(T: TXsltTemplate; const Focus: TLandrixXmlXPathFocus; Mode: TXsltMode;
  const Params: TSuppliedArray; R: TReceiver);
begin
  { a template (also an attribute set) has no current merge group (XSLT
    3.0 15.6): FMergeDepth is another depth than this one }
  Inc(FTemplateDepth);
  MarkTemplate(R);
  FEvaluator.PushFrame(T.FrameSize);
  try
    BindParams(T, Focus, Mode, Params);
    if T.HasAs then
      TypedBody(T, Focus, Mode, R)
    else
      Exec(T.Body, Focus, Mode, R);
    ReleaseTemplate(R);
  finally
    FEvaluator.PopFrame;
    Dec(FTemplateDepth);
  end;
end;

{ The focus of T's body and parameters as its xsl:context-item says
  (XSLT 3.0 10.1.1): absent with use="absent"; XTTE3090 if the context
  item is absent and required; XTTE0590 if it does not match the type
  (instance of, no conversion). }
function TRun.ContextChecked(T: TXsltTemplate; const Focus: TLandrixXmlXPathFocus): TLandrixXmlXPathFocus;
var
  Ok: Boolean;
begin
  Result := Focus;
  if T.ContextUse = ContextAbsent then
  begin
    Result := NoFocus;
    Exit;
  end;
  if (Focus.Node < 0) and (Focus.Item.Count = 0) then
  begin
    if T.ContextUse = ContextRequired then
      raise ELandrixXmlXsltError.CreateXslt(xecXslt, 'XTTE3090', 'the template needs a context item ' +
        '(xsl:context-item use="required")', T.Module, T.ContextLine, T.ContextColumn);
    Exit;
  end;
  if T.ContextTest = nil then
    Exit;
  try
    Ok := FEvaluator.EffectiveBoolean(FEvaluator.EvaluateInFocus(T.ContextTest, Focus));
  except
    on E: ELandrixXmlXsltError do
      raise;
    on E: ELandrixXmlXPathError do
      raise ELandrixXmlXsltError.CreateXslt(XsltCodeOf(E), E.XPathCode,
        System.Copy(E.Message, Length(E.XPathCode) + 3, MaxInt), T.Module, T.ContextLine, T.ContextColumn);
  end;
  if not Ok then
    raise ELandrixXmlXsltError.CreateXslt(xecXslt, 'XTTE0590', 'the context item does not match the type of ' +
      'xsl:context-item', T.Module, T.ContextLine, T.ContextColumn);
end;

{ The implicit xsl:apply-templates of a built-in rule (mode #current, the
  parameters passed on): to the attributes (Attributes) or the children
  of Node, counted as a template (the depth of a tree is not limited). }
procedure TRun.BuiltInApply(Instr: TXsltInstr; Node: Integer; Attributes: Boolean; Mode: TXsltMode;
  const Params: TSuppliedArray; R: TReceiver);
var
  T: TLandrixXmlXPathTree;
  Base, C: Integer;
  Nodes: TLandrixXmlXPathSequence;
begin
  T := FEvaluator.TreeOfNode(Node, Base);
  Nodes := LandrixXmlXPathEmpty;
  if Attributes then
  begin
    for C := Node - Base + 1 to Node - Base + T.AttributeCount[Node - Base] do
      LandrixXmlXPathAppend(Nodes, LandrixXmlXPathNodeItem(C + Base).Items[0]);
  end
  else
  begin
    C := T.FirstChild(Node - Base);
    while C >= 0 do
    begin
      LandrixXmlXPathAppend(Nodes, LandrixXmlXPathNodeItem(C + Base).Items[0]);
      C := T.NextSibling[C];
    end;
  end;
  ApplyDeeper(Instr, Nodes, Mode, Params, R);
end;

{ BuiltInApply to the items of the members of an array (AnArray?*) }
procedure TRun.BuiltInMembers(Instr: TXsltInstr; const AnArray: TLandrixXmlXPathItem; Mode: TXsltMode;
  const Params: TSuppliedArray; R: TReceiver);
var
  Members: TLandrixXmlXPathSequences;
  Items: TLandrixXmlXPathSequence;
  I, J: Integer;
begin
  Members := LandrixXmlXPathArrayMembers(FEvaluator, AnArray);
  Items := LandrixXmlXPathEmpty;
  for I := 0 to Integer(Length(Members)) - 1 do
    for J := 0 to Integer(Members[I].Count) - 1 do
      LandrixXmlXPathAppend(Items, Members[I].Items[J]);
  ApplyDeeper(Instr, Items, Mode, Params, R);
end;

{ ApplyTemplates counted as a template }
procedure TRun.ApplyDeeper(Instr: TXsltInstr; const Items: TLandrixXmlXPathSequence; Mode: TXsltMode;
  const Params: TSuppliedArray; R: TReceiver);
var
  Local: Integer;
begin
  if Items.Count = 0 then
    Exit;
  if FTemplateDepth >= FSettings.MaxTemplateDepth then
  begin
    if Instr = nil then
      raise ELandrixXmlXsltError.CreateXslt(xecLimit, 'FOER0000', 'templates nested deeper than ' +
        IntToStr(FSettings.MaxTemplateDepth), '', 0, 0);
    raise ELandrixXmlXsltError.CreateXslt(xecLimit, 'FOER0000', 'templates nested deeper than ' +
      IntToStr(FSettings.MaxTemplateDepth), Instr.Module, Instr.Line, Instr.Column);
  end;
  if Instr = nil then
    CheckStack(@Local, '', 0, 0)
  else
    CheckStack(@Local, Instr.Module, Instr.Line, Instr.Column);
  Inc(FTemplateDepth);
  try
    ApplyTemplates(Instr, Items, Mode, Params, R);
  finally
    Dec(FTemplateDepth);
  end;
end;

{ on-no-match="shallow-copy": the node copied without its attributes and
  children (a document node, an element with its namespaces), templates
  applied to them in the mode, attributes first }
procedure TRun.ShallowCopy(Instr: TXsltInstr; Node: Integer; Mode: TXsltMode; const Params: TSuppliedArray;
  R: TReceiver);
var
  T, Doc: TLandrixXmlXPathTree;
  Base, I, K: Integer;
  Prefixes, Uris: TLandrixXmlUtf8Array;
  Uri: TLandrixXmlUtf8;
  D: TTreeReceiver;
  Raw: TRawDocument;
begin
  Prefixes := nil;
  Uris := nil;
  if Node >= LandrixXmlXPathNamespaceBase then
  begin
    CopyNode(Node, R);
    Exit;
  end;
  T := FEvaluator.TreeOfNode(Node, Base);
  I := Node - Base;
  case T.Kind[I] of
    xnkDocument:
      begin
        { a document node of its own, as xsl:copy makes it (an attribute
          at its top is XTDE0420, adjacent atomic values stay apart); raw
          text is ignored in a sequence, else kept with the node }
        Raw := nil;
        Doc := TLandrixXmlXPathTree.Create;
        try
          Doc.BeginBuild(True);
          D := TTreeReceiver.Create(Self, Doc, True);
          try
            D.FRawIgnored := R.IgnoresRaw;
            if not R.KeepsItems then
            begin
              Raw := TRawDocument.Create;
              D.FRawProps := Raw.Parts;
            end;
            BuiltInApply(Instr, Node, False, Mode, Params, D);
            D.Finish;
          finally
            D.Free;
          end;
          Doc.BaseUri := T.BaseUri;
        except
          Doc.Free;
          Raw.Free;
          raise;
        end;
        try
          R.Item(AddDocument(Doc, Raw).Items[0], False);
        finally
          Raw.Free;
        end;
      end;
    xnkElement:
      begin
        if R.KeepsItems then
        begin
          if not LandrixXmlXPathNodeBaseUri(T, I, Uri) then
            Uri := '';
          R.SetNextBase(Uri, ParentBaseUri(T, I));
        end;
        R.StartElement(T.NamespaceUriUtf8(I), T.PrefixUtf8(I), T.LocalNameUtf8(I));
        if not Mode.NoNamespaces then
        begin
          T.InScopeNamespacesUtf8(I, Prefixes, Uris);
          for K := 0 to Integer(Length(Prefixes)) - 1 do
            if Prefixes[K] <> 'xml' then
              R.NamespaceNode(Prefixes[K], Uris[K]);
        end;
        BuiltInApply(Instr, Node, True, Mode, Params, R);
        BuiltInApply(Instr, Node, False, Mode, Params, R);
        R.EndElement;
      end;
  else
    CopyNode(Node, R);
  end;
end;

{ the built-in template rules for a JNode (XSLT 4.0 6.9): text-only-copy
  goes to the children, so does deep-skip without a parent; shallow-copy is
  xsl:copy with templates applied to the children; shallow-skip is nothing }
procedure TRun.BuiltInJNode(Instr: TXsltInstr; const Item: TLandrixXmlXPathItem; Mode: TXsltMode;
  const Params: TSuppliedArray; R: TReceiver);
var
  S: TSequenceReceiver;
  Value: TLandrixXmlXPathSequence;
  I: Integer;
begin
  case Mode.OnNoMatch of
    xnmFail:
      Fail(Instr, 'XTDE0555', 'no template rule of the mode matches the JNode (on-no-match="fail")');
    xnmDeepCopy:
      R.Item(Item, False);
    xnmShallowCopy:
      begin
        S := TSequenceReceiver.Create(Self);
        try
          if CopiesContent(Item) then
            ApplyDeeper(Instr, FEvaluator.JNodeChildren(Item), Mode, Params, S)
          else
          begin
            Value := FEvaluator.JNodeValue(Item);
            if Value.Count > 1 then
              for I := 0 to Integer(Value.Count) - 1 do
                BuiltIn(Instr, ItemFocus(Value.Items[I], I + 1, Value.Count), Mode, Params, S);
          end;
          R.Item(CopiedJNode(Instr, Item, S.Items), False);
        finally
          S.Free;
        end;
      end;
    xnmShallowSkip:
      { nothing };
    xnmDeepSkip:
      if FEvaluator.JNodeIsRoot(Item) then
        ApplyDeeper(Instr, FEvaluator.JNodeChildren(Item), Mode, Params, R);
  else
    ApplyDeeper(Instr, FEvaluator.JNodeChildren(Item), Mode, Params, R);
  end;
end;

{ the built-in template rules for an item that is no node (XSLT 3.0 6.7):
  text-only-copy: the string value of an atomic value as a text node, the
  members of an array, nothing for another function item or a map;
  deep-copy and shallow-copy: the item; the skipping ones: nothing, but
  shallow-skip goes into an array }
procedure TRun.BuiltInItem(Instr: TXsltInstr; const Item: TLandrixXmlXPathItem; Mode: TXsltMode;
  const Params: TSuppliedArray; R: TReceiver);
begin
  if Item.Kind = xikJNode then
  begin
    BuiltInJNode(Instr, Item, Mode, Params, R);
    Exit;
  end;
  case Mode.OnNoMatch of
    xnmFail:
      Fail(Instr, 'XTDE0555', 'no template rule of the mode matches the item (on-no-match="fail")');
    xnmDeepCopy, xnmShallowCopy:
      R.Item(Item, False);
    xnmDeepSkip:
      { nothing }
  else
    if Item.Kind = xikArray then
      BuiltInMembers(Instr, Item, Mode, Params, R)
    else if (Mode.OnNoMatch <> xnmShallowSkip) and not (Item.Kind in LandrixXmlXPathFunctionItemKinds) then
      R.Characters(FEvaluator.ItemString(Item));
  end;
end;

{ the built-in template rules of the mode's on-no-match (XSLT 3.0;
  text-only-copy those of XSLT 2.0) }
procedure TRun.BuiltIn(Instr: TXsltInstr; const Focus: TLandrixXmlXPathFocus; Mode: TXsltMode;
  const Params: TSuppliedArray; R: TReceiver);
var
  T: TLandrixXmlXPathTree;
  Base: Integer;
  Kind: TLandrixXmlXPathNodeKind;
  SavedNo: Boolean;
begin
  if Focus.Node < 0 then
  begin
    BuiltInItem(Instr, Focus.Item.Items[0], Mode, Params, R);
    Exit;
  end;
  if Focus.Node >= LandrixXmlXPathNamespaceBase then
  begin
    { a copy, or nothing as for a comment }
    case Mode.OnNoMatch of
      xnmFail:
        Fail(Instr, 'XTDE0555', 'no template rule of the mode matches the namespace node (on-no-match="fail")');
      xnmDeepCopy, xnmShallowCopy:
        CopyNode(Focus.Node, R);
    else
      { nothing }
    end;
    Exit;
  end;
  T := FEvaluator.TreeOfNode(Focus.Node, Base);
  Kind := T.Kind[Focus.Node - Base];
  case Mode.OnNoMatch of
    xnmFail:
      Fail(Instr, 'XTDE0555', 'no template rule of the mode matches the node (on-no-match="fail")');
    xnmDeepCopy:
      begin
        { as xsl:copy-of; a copied xml:base resolved against the base URI of
          the original's parent (no instruction gives a static one): the
          copy has the base URI of the original }
        if R.KeepsItems then
          R.SetCopyBase(ParentBaseUri(T, Focus.Node - Base));
        SavedNo := FNoNamespaces;
        FNoNamespaces := Mode.NoNamespaces;
        try
          R.Item(LandrixXmlXPathNodeItem(Focus.Node).Items[0], True);
        finally
          FNoNamespaces := SavedNo;
        end;
      end;
    xnmShallowCopy:
      ShallowCopy(Instr, Focus.Node, Mode, Params, R);
    xnmDeepSkip:
      { a document node as with shallow-skip }
      if Kind = xnkDocument then
        BuiltInApply(Instr, Focus.Node, False, Mode, Params, R);
    xnmShallowSkip:
      if Kind in [xnkDocument, xnkElement] then
      begin
        BuiltInApply(Instr, Focus.Node, True, Mode, Params, R);
        BuiltInApply(Instr, Focus.Node, False, Mode, Params, R);
      end;
  else
    case Kind of
      xnkDocument, xnkElement:
        BuiltInApply(Instr, Focus.Node, False, Mode, Params, R);
      xnkText, xnkAttribute:
        R.Characters(T.ValueUtf8(Focus.Node - Base));
    else
      { comments and processing instructions: nothing }
    end;
  end;
end;

{ The template rule Rule, nil for the built-in one. The value of a rule
  without a type of its own has that of the mode (XSLT 4.0 6.8.4). }
procedure TRun.RunRule(Instr: TXsltInstr; Rule: TXsltRule; const Focus: TLandrixXmlXPathFocus; Mode: TXsltMode;
  const Params: TSuppliedArray; R: TReceiver);
var
  S: TSequenceReceiver;
  V: TLandrixXmlXPathSequence;
  I: Integer;
begin
  if not Mode.HasAs or (Rule <> nil) and Rule.Template.HasAs then
  begin
    if Rule = nil then
      BuiltIn(Instr, Focus, Mode, Params, R)
    else
      Invoke(Rule.Template, Focus, Mode, Params, R);
    Exit;
  end;
  S := TSequenceReceiver.Create(Self);
  try
    if Rule = nil then
      BuiltIn(Instr, Focus, Mode, Params, S)
    else
      Invoke(Rule.Template, Focus, Mode, Params, S);
    try
      V := FEvaluator.ConvertSequence(S.Items, Mode.AsType, 'mode "' + LandrixXmlUtf8ToString(Mode.Name) + '"');
    except
      on E: ELandrixXmlXPathError do
        if (E.Code = xecLimit) or (E is ELandrixXmlXsltError) then
          raise
        else
          Fail(Instr, DeclarationCode(E, 'XTTE0505'), System.Copy(E.Message, Length(E.XPathCode) + 3, MaxInt));
    end;
  finally
    S.Free;
  end;
  for I := 0 to Integer(V.Count) - 1 do
    R.Item(V.Items[I], False);
end;

{ on-multiple-match="fail": XTDE0540 if a rule of another template with
  the precedence and priority of Rule matches too }
procedure TRun.CheckAmbiguous(Instr: TXsltInstr; Mode: TXsltMode; const Focus: TLandrixXmlXPathFocus;
  Rule: TXsltRule);
var
  Prev, Other: TXsltRule;
begin
  Prev := Rule;
  while True do
  begin
    Other := FindRule(Mode, Focus, Prev, Rule.Precedence, Rule.Precedence, Rule);
    if Other = nil then
      Exit;
    if Other.Template <> Rule.Template then
      Fail(Instr, 'XTDE0540', 'two template rules of the same precedence and priority match the item ' +
        '(on-multiple-match="fail")');
    Prev := Other;
  end;
end;

{ The initial mode the settings name (#default: the default mode,
  #unnamed: the unnamed mode), XTDE0045 unless eligible: the stylesheet
  has it, and unless it is the default mode or the unnamed mode, a mode
  accepted from a used package is accepted as public or final or, with
  declared-modes="no", named by a template rule of xsl:override
  (FC.InitialModes, XSLT 3.0 2.3.3), else in a package (xsl:package) it is eligible as 2.3.3 says
  (TXsltMode.Eligible), in a stylesheet as in Saxon not private
  (visibility="private" given) and with a template rule or an
  on-no-match (Saxon: "contains no template rules"). }
function TRun.CheckInitialMode: TXsltMode;
var
  Name: string;
  Clark: TLandrixXmlUtf8;
  I: Integer;
begin
  Clark := FSettings.InitialMode;
  if Clark = '#default' then
    Clark := FC.DefaultMode
  else if Clark = '#unnamed' then
    Clark := '';
  Name := LandrixXmlUtf8ToString(FSettings.InitialMode);
  Result := FC.FindMode(Clark);
  if Result = nil then
    Fail(nil, 'XTDE0045', 'the stylesheet has no mode ' + Name);
  if (Clark = FC.DefaultMode) or (Clark = '') then
    Exit;
  if not FC.Modes.Find(LandrixXmlUtf8ToKey(Clark), I) then
  begin
    if not FC.InitialModes.Find(LandrixXmlUtf8ToKey(Clark), I) then
      Fail(nil, 'XTDE0045', 'the mode ' + Name + ' of a used package is not eligible as initial mode (not ' +
        'accepted as public or final)');
    Exit;
  end;
  if FC.IsPackage then
  begin
    if not Result.Eligible then
      Fail(nil, 'XTDE0045', 'the mode ' + Name + ' is not eligible as initial mode (neither public nor final)');
    Exit;
  end;
  if Result.IsPrivate then
    Fail(nil, 'XTDE0045', 'the mode ' + Name + ' is private');
  if (Result.Named.Count = 0) and (Result.Others.Count = 0) and not Result.NoMatchGiven then
    Fail(nil, 'XTDE0045', 'the mode ' + Name + ' has no template rule');
end;

procedure TRun.ApplyTemplates(Instr: TXsltInstr; const Nodes: TLandrixXmlXPathSequence; Mode: TXsltMode;
  const Params: TSuppliedArray; R: TReceiver; Separated: Boolean; const Separator: TLandrixXmlUtf8);
var
  I, Base: Integer;
  Rule, SavedRule: TXsltRule;
  F: TLandrixXmlXPathFocus;
  T: TLandrixXmlXPathTree;
  SavedParams: TSuppliedArray;
  SavedMode: TXsltMode;
begin
  Rule := nil;
  SavedRule := FRule;
  SavedParams := FRuleParams;
  SavedMode := FCurrentMode;
  FCurrentMode := Mode;
  try
    for I := 0 to Integer(Nodes.Count) - 1 do
    begin
      F := ItemFocus(Nodes.Items[I], I + 1, Nodes.Count);

      { typed: no element or attribute of a tree is typed (a document node
        is no error, as in Saxon, nor is a namespace node) }
      if Mode.Typed and (F.Node >= 0) and (F.Node < LandrixXmlXPathNamespaceBase) then
      begin
        T := FEvaluator.TreeOfNode(F.Node, Base);
        if T.Kind[F.Node - Base] in [xnkElement, xnkAttribute] then
          Fail(Instr, 'XTTE3100', 'the mode (typed) selects an untyped node');
      end;
      try
        Rule := FindRule(Mode, F, nil, 0, MaxInt);
        if (Rule <> nil) and Mode.FailOnMultiple then
          CheckAmbiguous(Instr, Mode, F, Rule);
      except
        on E: ELandrixXmlXsltError do
          raise;
        on E: ELandrixXmlXPathError do
          Located(Instr, E);
      end;
      FRule := Rule;
      FRuleParams := Params;
      RunRule(Instr, Rule, F, Mode, Params, R);
      if Separated and (I < Nodes.Count - 1) then
        R.Characters(Separator);
    end;
  finally
    FRule := SavedRule;
    FCurrentMode := SavedMode;
    FRuleParams := SavedParams;
  end;
end;

function XsltHasUriScheme(const S: TLandrixXmlUtf8): Boolean;
var
  I: Integer;
begin
  Result := False;
  if (S = '') or not (S[1] in ['A'..'Z', 'a'..'z']) then
    Exit;
  { from 2: a single letter is a drive (C:\out), not a scheme }
  for I := 2 to Length(S) do
    if S[I] = ':' then
    begin
      Result := I > 2;
      Exit;
    end
    else if not (S[I] in ['A'..'Z', 'a'..'z', '0'..'9', '+', '-', '.']) then
      Exit;
end;

{ xsl:result-document: the body becomes a tree of its own, with the
  output properties of the format (else xsl:output) and the attributes;
  without href (or one that resolves to the base output URI) it is the
  principal result }
{ the output method serializes the raw result: json or adaptive (XSLT
  3.0), csv (4.0) }
function IsRawMethod(Props: TXPathOutputProperties): Boolean;
begin
  Result := (Props.Value('method', '') = 'json') or (Props.Value('method', '') = 'adaptive') or
    (Props.Value('method', '') = 'csv');
end;

{ the raw result Items starts with a map, an array or a JNode: the default method
  is json (XSLT 4.0 26.1.2) }
function StartsAsJson(const Items: TLandrixXmlXPathSequence): Boolean;
begin
  Result := (Items.Count > 0) and (Items.Items[0].Kind in [xikMap, xikArray, xikJNode]);
end;

{ Tree (new) made a document of the text S (none if S is empty) }
{ whether the encoding property of Props is UTF-8 }
function IsUtf8Output(Props: TXPathOutputProperties): Boolean;
var
  V: string;
begin
  V := LowerCase(LandrixXmlUtf8ToString(Trim8(Props.Value('encoding', 'UTF-8'))));
  Result := (V = 'utf-8') or (V = 'utf8');
end;

{ the raw result Items serialized by the json or adaptive method of Props;
  AsUtf8: for a result written as UTF-8 whatever the encoding is (which
  the declaration of a node of the adaptive method names, and whose
  missing characters are escaped or an error); the byte order mark is
  that of the encoding asked for }
function RawOutput(Evaluator: TLandrixXmlXPathEvaluator; const Items: TLandrixXmlXPathSequence;
  Props: TXPathOutputProperties; AsUtf8: Boolean): TLandrixXmlUtf8;
var
  Copied: TXPathOutputProperties;
begin
  if not AsUtf8 or IsUtf8Output(Props) then
  begin
    Result := LandrixXmlXPathSerializeSequence(Evaluator, Items, Props);
    Exit;
  end;
  Copied := Props.Clone;
  try
    Copied.SetValue('encoding', 'UTF-8');
    Copied.SetValue('byte-order-mark', 'no');
    Result := LandrixXmlXPathSerializeSequence(Evaluator, Items, Copied);
  finally
    Copied.Free;
  end;
end;

procedure TextTree(Tree: TLandrixXmlXPathTree; const S: TLandrixXmlUtf8);
begin
  Tree.BeginBuild(True);
  if S <> '' then
    Tree.BuildText(S);
  Tree.EndBuild;
end;

{ parameter-document of xsl:result-document (XSLT 3.0 25.1): the
  parameters of the document Href (resolved against the instruction's
  static base URI) replace those of Props (XsltReadParameters; a document
  that cannot be read or is not well-formed FODC0002, as the compiler
  for xsl:output) }
procedure TRun.ReadParameterDocument(Instr: TXsltInstr; const Href: TLandrixXmlUtf8; Props: TXPathOutputProperties);
var
  Uri: TLandrixXmlUtf8;
  Content: TStream;
  Reader: TLandrixXmlReader;
  Tree: TLandrixXmlXPathTree;
  Doc: TXPathOutputProperties;
begin
  if not OpenResource(xrkDocument, Instr.BaseUri, Href, Uri, Content) then
    Fail(Instr, 'FODC0002', 'the parameter document ' + LandrixXmlUtf8ToString(Href) + ' cannot be read');
  Doc := nil;
  Tree := TLandrixXmlXPathTree.Create;
  try
    Reader := TLandrixXmlReader.Create;
    try
      try
        Reader.LoadFromStream(Content);
        Tree.LoadFromReader(Reader);
      except
        on X: ELandrixXmlXPathError do
          raise;
        on X: ELandrixXmlError do
        begin
          if X.Code = xecLimit then
            raise;
          Fail(Instr, 'FODC0002', 'the parameter document ' + LandrixXmlUtf8ToString(Uri) +
            ' is not well-formed: ' + X.Message);
        end;
      end;
    finally
      Reader.Free;
    end;
    Doc := TXPathOutputProperties.Create;
    try
      XsltReadParameters(Tree, Doc, FC.Xslt40);
    except
      on X: ELandrixXmlXsltError do
        raise;
      on X: ELandrixXmlXPathError do
        Located(Instr, X);
    end;
    Props.TakeValues(Doc);
  finally
    Doc.Free;
    Tree.Free;
    Content.Free;
  end;
end;

{ Tree (new) made a final result tree of Items by sequence normalization
  with the item-separator Separator (Serialization 3.1 section 2): arrays
  flattened, the separator between every two items; RawProps: where the
  raw text parts go }
procedure TRun.SeparatedTree(const Items: TLandrixXmlXPathSequence; const Separator: TLandrixXmlUtf8;
  Tree: TLandrixXmlXPathTree; RawProps: TXPathOutputProperties);
var
  R: TTreeReceiver;
  Flat: TLandrixXmlXPathSequence;
  I, Base: Integer;
  T: TLandrixXmlXPathTree;
begin
  Flat := LandrixXmlXPathFlattenArrays(FEvaluator, Items);
  { an attribute or namespace node cannot be serialized (SENR0001, also
    Saxon); a function item or map is XTDE0450 as in a tree (Saxon) }
  for I := 0 to Flat.Count - 1 do
    if Flat.Items[I].Kind = xikNode then
    begin
      if Flat.Items[I].Node >= LandrixXmlXPathNamespaceBase then
        raise ELandrixXmlXPathError.CreateXPath('SENR0001', 'a namespace node cannot be serialized');
      T := FEvaluator.TreeOfNode(Flat.Items[I].Node, Base);
      if T.Kind[Flat.Items[I].Node - Base] = xnkAttribute then
        raise ELandrixXmlXPathError.CreateXPath('SENR0001', 'an attribute node cannot be serialized');
    end;
  Tree.BeginBuild(True);
  R := TTreeReceiver.Create(Self, Tree, True);
  try
    R.FRawProps := RawProps;
    for I := 0 to Flat.Count - 1 do
    begin
      if I > 0 then
        R.Characters(Separator);
      R.AddItem(Flat.Items[I]);
    end;
    R.Finish;
  finally
    R.Free;
  end;
end;

{ something was written to the implicit principal result (a node or an
  atomic value, also an empty string; a node being built) }
function TRun.ImplicitWritten: Boolean;
begin
  if FImplicitSeq <> nil then
    Result := (FImplicitSeq.Items.Count > 0) or (FImplicitSeq.FInner <> nil)
  else
    Result := FImplicitReceiver.Started;
  if (FImplicitMethod <> nil) and (FImplicitMethod.Items <> nil) then
    Result := True;
end;

procedure TRun.DoResultDocument(Instr: TXsltInstr; const Focus: TLandrixXmlXPathFocus; Mode: TXsltMode);
var
  Href, Uri, Name, V, Names, Bad: TLandrixXmlUtf8;
  Props, Named: TXPathOutputProperties;
  T: TLandrixXmlXPathTree;
  R: TTreeReceiver;
  Seq: TSequenceReceiver;
  I, Index: Integer;
  Principal, Added, HasUtf8, Serialized, Json: Boolean;
  SavedOutputUri, DocHref, Utf8Text: TLandrixXmlUtf8;
  Document: TLandrixXmlXsltResultDocument;
  ByResult: TMethodReceiver;

  { the raw result Items serialized now (maps and arrays need the
    evaluator): the tree T holds the text }
  procedure RawText(const Items: TLandrixXmlXPathSequence);
  begin
    { a serialization error at the xsl:result-document }
    try
      { a secondary document can be asked for as UTF-8 later }
      HasUtf8 := not Principal and not IsUtf8Output(Props);
      if HasUtf8 then
        Utf8Text := RawOutput(FEvaluator, Items, Props, True);
      V := RawOutput(FEvaluator, Items, Props, Principal and FSettings.ForceUtf8);
    except
      on E: ELandrixXmlXsltError do
        raise;
      on E: ELandrixXmlXPathError do
        Located(Instr, E);
    end;
    TextTree(T, V);
  end;

begin
  DocHref := '';
  Utf8Text := '';
  HasUtf8 := False;
  if FTemporary then
    Fail(Instr, 'XTDE1480', 'xsl:result-document in a temporary output state');
  Href := '';
  if Instr.HrefAvt <> nil then
    Href := Trim8(EvalAvt(Instr, Instr.HrefAvt, Focus));
  Props := nil;
  T := nil;
  Added := False;
  try
    if Instr.FormatAvt <> nil then
    begin
      { a QName with the namespaces of the instruction (no default) or an
        EQName }
      Name := Trim8(EvalAvt(Instr, Instr.FormatAvt, Focus));
      { Named belongs to the compiled stylesheet: only its copy goes into
        Props, which the handler below frees }
      Named := InstrPart(Instr).FindOutput(XsltFormatClark(Name, Instr.ScopePrefixes, Instr.ScopeUris, FC.Xslt40));
      if Named = nil then
        Fail(Instr, 'XTDE1460', 'no xsl:output named ' + LandrixXmlUtf8ToString(Name));
      { the format's parameter document was applied to Named when it was
        compiled: the attributes below take precedence over it (XSLT 3.0
        25.1); Saxon lets that document win over them (Saxon difference:
        parameter-document-precedence) }
      Props := Named.Clone;
    end
    else
      Props := InstrPart(Instr).Output.Clone;
    { use-character-maps: added to the maps of the output definition }
    if Instr.MapProps <> nil then
      Props.AddMappings(TXPathOutputProperties(Instr.MapProps));
    { cdata-section-elements: added to the output definition's }
    if Instr.CDataAvt <> nil then
    begin
      V := EvalAvt(Instr, Instr.CDataAvt, Focus);
      { XTDE0030 when the instruction runs, also for an expression whose
        value is constant, such as the string '1bad' in braces (Saxon:
        XTSE0020 when compiling; a literal value is XTSE0020 here too).
        Saxon difference: constant-avt }
      if not XsltCDataNames(V, Instr.ScopePrefixes, Instr.ScopeUris, FC.Xslt40, Names, Bad) then
        Fail(Instr, 'XTDE0030', 'not a QName (or its prefix is not declared) in cdata-section-elements: "' +
          LandrixXmlUtf8ToString(Bad) + '"');
      Props.AddCDataElements(Names);
    end;
    { suppress-indentation: the same }
    if Instr.SuppressAvt <> nil then
    begin
      V := EvalAvt(Instr, Instr.SuppressAvt, Focus);
      if not XsltCDataNames(V, Instr.ScopePrefixes, Instr.ScopeUris, FC.Xslt40, Names, Bad) then
        Fail(Instr, 'XTDE0030', 'not a QName (or its prefix is not declared) in suppress-indentation: "' +
          LandrixXmlUtf8ToString(Bad) + '"');
      Props.AddElementNames('suppress-indentation', Names);
    end;
    for I := 0 to Integer(Length(Instr.OutputNames)) - 1 do
    begin
      { item-separator as it is (white space counts) }
      V := EvalAvt(Instr, Instr.OutputAvts[I], Focus);
      if Instr.OutputNames[I] = 'parameter-document' then
      begin
        { read after the attributes: its parameters take precedence }
        DocHref := Trim8(V);
        Continue;
      end;
      if Instr.OutputNames[I] <> 'item-separator' then
        V := XsltOutputValue(Instr.OutputNames[I], V)
      else if V = '#absent' then
      begin
        { no item-separator, also not the output definition's (XSLT 3.0
          section 25.1) }
        Props.Remove('item-separator');
        Continue;
      end;
      case XsltOutputPropertyStatus(Instr.OutputNames[I], V, FC.Xslt40) of
        xosUnsupported:
          raise ELandrixXmlXsltError.CreateXslt(xecUnsupported, 'FOER0000', 'xsl:result-document ' +
            LandrixXmlUtf8ToString(Instr.OutputNames[I]) + '="' + LandrixXmlUtf8ToString(V) + '" is not supported',
            Instr.Module, Instr.Line, Instr.Column);
        xosInvalid, xosUnknown:
          { Saxon difference: constant-avt }
          Fail(Instr, 'XTDE0030', 'xsl:result-document ' + LandrixXmlUtf8ToString(Instr.OutputNames[I]) + '="' +
            LandrixXmlUtf8ToString(V) + '" is not a valid value');
      else
        { supported }
      end;
      Props.SetValue(Instr.OutputNames[I], V);
    end;
    if DocHref <> '' then
      ReadParameterDocument(Instr, DocHref, Props);
    { the URI: href resolved against the base output URI }
    Principal := Href = '';
    if Principal then
      Uri := FSettings.BaseOutputUri
    else
    begin
      if (FSettings.BaseOutputUri = '') and not XsltHasUriScheme(Href) then
        Fail(Instr, 'FOER0000', 'the relative href "' + LandrixXmlUtf8ToString(Href) +
          '" needs a base output URI');
      Uri := LandrixXmlXPathResolveUri(Href, FSettings.BaseOutputUri);
      Principal := Uri = FSettings.BaseOutputUri;
    end;
    { the principal result: with the output properties the caller set
      (before a json or adaptive result is serialized here); for
      TransformToTree only its item-separator, which shapes the tree; for
      TransformToRaw none }
    if Principal and FSettings.RawResult then
      { the properties are not used }
    else if Principal and (FSettings.OutputProps <> nil) then
      for I := 0 to Integer(Length(FSettings.OutputNames)) - 1 do
        Props.SetValue(FSettings.OutputNames[I], FSettings.OutputValues[I])
    else if Principal then
      for I := 0 to Integer(Length(FSettings.OutputNames)) - 1 do
        if FSettings.OutputNames[I] = 'item-separator' then
          Props.SetValue(FSettings.OutputNames[I], FSettings.OutputValues[I]);
    V := '';
    if not (Principal and FSettings.RawResult) then
      V := LandrixXmlStringToUtf8(XsltOutputConflict(Props));
    if V <> '' then
      raise ELandrixXmlXsltError.CreateXslt(xecUnsupported, 'FOER0000', 'xsl:result-document ' +
        LandrixXmlUtf8ToString(V) + ' is not supported', Instr.Module, Instr.Line, Instr.Column);
    { the principal result of TransformToTree and TransformToRaw is not
      serialized }
    Serialized := not Principal or (FSettings.OutputProps <> nil);
    if FC.Xslt40 and Serialized then
      try
        LandrixXmlXPathOutputRules40(Props);
      except
        on E: ELandrixXmlXPathError do
          Located(Instr, E);
      end;
    if Principal and ImplicitWritten then
      Fail(Instr, 'XTDE1490', 'the principal result has been written already');
    if FResultUris.IndexOf(LandrixXmlUtf8ToKey(Uri)) >= 0 then
      Fail(Instr, 'XTDE1490', 'a second result document with the URI ' + LandrixXmlUtf8ToString(Uri));
    { read by LoadDocument (see IsWritten for the other order) }
    if FReadUris.IndexOf(LandrixXmlUtf8ToKey(Uri)) >= 0 then
      Fail(Instr, 'XTDE1500', 'the document ' + LandrixXmlUtf8ToString(Uri) + ' has been read already');
    FResultUris.Add(LandrixXmlUtf8ToKey(Uri));
    Added := True;
    { XSLT 4.0: json if the result starts with a map or an array }
    Json := FC.Xslt40 and Serialized and not Props.Has('method');
    { in the order the instructions start (a nested one comes after) }
    Index := Integer(FResults.Count);
    if not (Principal and FSettings.RawResult) then
      T := TLandrixXmlXPathTree.Create;
    { the current output URI of the body (XSLT 3.0 5.3.4) }
    SavedOutputUri := FOutputUri;
    FOutputUri := Uri;
    try
      if T = nil then
      begin
        { TransformToRaw: the raw result }
        Seq := TSequenceReceiver.Create(Self);
        try
          Seq.BaseUri := Instr.BaseUri;
          Seq.IgnoreRaw := True;
          Exec(Instr.Body, Focus, Mode, Seq);
          FRawItems := Seq.Items;
          HoldTrees;
          FPrincipalMade := True;
        finally
          Seq.Free;
        end;
      end
      else if IsRawMethod(Props) and Serialized then
      begin
        { the json, csv and adaptive methods (not for the principal result
          of TransformToTree, a tree as the implicit one) }
        Seq := TSequenceReceiver.Create(Self);
        try
          Seq.BaseUri := Instr.BaseUri;
          Exec(Instr.Body, Focus, Mode, Seq);
          RawText(Seq.Items);
        finally
          Seq.Free;
        end;
      end
      else if Props.Has('item-separator') then
      begin
        { a tree method with item-separator: the raw result, then the tree
          by sequence normalization with the separator }
        Seq := TSequenceReceiver.Create(Self);
        try
          Seq.BaseUri := Instr.BaseUri;
          Exec(Instr.Body, Focus, Mode, Seq);
          if Json and StartsAsJson(Seq.Items) then
          begin
            Props.SetValue('method', 'json');
            RawText(Seq.Items);
          end
          else
            SeparatedTree(Seq.Items, Props.Value('item-separator', ''), T, Props);
        finally
          Seq.Free;
        end;
      end
      else
      begin
        T.BeginBuild(True);
        ByResult := nil;
        R := TTreeReceiver.Create(Self, T, True);
        try
          R.FRawProps := Props;
          R.FFinalTree := True;
          if Json then
          begin
            ByResult := TMethodReceiver.Create(Self, R, Instr.BaseUri);
            Exec(Instr.Body, Focus, Mode, ByResult);
          end
          else
            Exec(Instr.Body, Focus, Mode, R);
          R.Finish;
          if Json and (ByResult.Items <> nil) then
          begin
            Props.SetValue('method', 'json');
            RawText(ByResult.Items.Items);
          end;
        finally
          ByResult.Free;
          R.Free;
        end;
      end;
    finally
      FOutputUri := SavedOutputUri;
    end;
    if T = nil then
      Props.Free
    else if Principal then
    begin
      T.BaseUri := Uri;
      FPrincipal := T;
      FPrincipalProps := Props;
    end
    else
    begin
      T.BaseUri := Uri;
      Document := TLandrixXmlXsltResultDocument.Create(Uri, T, Props);
      if HasUtf8 then
        Document.SetUtf8Text(Utf8Text);
      FResults.Insert(Index, Document);
    end;
  except
    { not written: the URI is free again (an xsl:catch may write it) }
    if Added then
      FResultUris.Delete(FResultUris.IndexOf(LandrixXmlUtf8ToKey(Uri)));
    T.Free;
    Props.Free;
    raise;
  end;
end;

{ XSLT 4.0 6.10: the parameters the current template rule was invoked with
  added to Params, but those of a name Instr has an xsl:with-param for }
procedure TRun.PassParams(Instr: TXsltInstr; var Params: TSuppliedArray);
var
  I, J, N: Integer;
  Given: Boolean;
begin
  for I := 0 to Integer(Length(FRuleParams)) - 1 do
  begin
    Given := False;
    for J := 0 to Integer(Instr.Params.Count) - 1 do
      if TXsltWithParam(Instr.Params[J]).Name = FRuleParams[I].Name then
        Given := True;
    if Given then
      Continue;
    N := Integer(Length(Params));
    SetLength(Params, N + 1);
    Params[N] := FRuleParams[I];
  end;
end;

{ xsl:next-match: the next rule after the current one that matches the
  context item; xsl:apply-imports: the first matching rule of the
  modules imported into the stylesheet level of the current one; both
  in the current mode, else the built-in rule }
procedure TRun.DoNextMatch(Instr: TXsltInstr; const Focus: TLandrixXmlXPathFocus; Mode: TXsltMode; R: TReceiver);
var
  Params, Tunnel, SavedTunnel, SavedParams: TSuppliedArray;
  Rule, SavedRule: TXsltRule;
begin
  { the context item of a current template rule is the item it matched:
    what changes the focus clears the rule (XSLT 3.0 6.8) }
  if (FRule = nil) or (Focus.Node < 0) and (Focus.Item.Count = 0) then
    Fail(Instr, 'XTDE0560', 'there is no current template rule');
  Params := Supplied(Instr, Focus, Mode);
  if Instr.PassParams then
    PassParams(Instr, Params);
  Tunnel := Tunnelled(Instr, Focus, Mode);
  Rule := nil;
  try
    if Instr.Kind = xskNextMatch then
      Rule := FindRule(Mode, Focus, FRule, 0, MaxInt)
    else
      Rule := FindRule(Mode, Focus, nil, FC.ImportLow[FRule.Precedence], FRule.Precedence - 1);
    if (Rule <> nil) and Mode.FailOnMultiple then
      CheckAmbiguous(Instr, Mode, Focus, Rule);
  except
    on E: ELandrixXmlXsltError do
      raise;
    on E: ELandrixXmlXPathError do
      Located(Instr, E);
  end;
  SavedRule := FRule;
  FRule := Rule;
  SavedParams := FRuleParams;
  FRuleParams := Params;
  SavedTunnel := FTunnel;
  FTunnel := Tunnel;
  try
    RunRule(Instr, Rule, Focus, Mode, Params, R);
  finally
    FRule := SavedRule;
    FRuleParams := SavedParams;
    FTunnel := SavedTunnel;
  end;
end;

{ raises E again with the instruction's position (if any) }
procedure TRun.Located(Instr: TXsltInstr; E: ELandrixXmlXPathError);
var
  Code: TLandrixXmlErrorCode;
begin
  { an unsupported feature met at run time stays unsupported, a limit a
    limit }
  if (E.Code = xecUnsupported) or (E.Code = xecLimit) then
    Code := E.Code
  else
    Code := xecXslt;
  if Instr = nil then
    raise ELandrixXmlXsltError.CreateXslt(Code, E.XPathCode,
      System.Copy(E.Message, Length(E.XPathCode) + 3, MaxInt), '', 0, 0);
  raise ELandrixXmlXsltError.CreateXslt(Code, E.XPathCode,
    System.Copy(E.Message, Length(E.XPathCode) + 3, MaxInt), Instr.Module, Instr.Line, Instr.Column);
end;

procedure TRun.ExecInstr(Instr: TXsltInstr; const Focus: TLandrixXmlXPathFocus; Mode: TXsltMode; R: TReceiver);
begin
  try
    ExecCore(Instr, Focus, Mode, R);
  except
    on E: ELandrixXmlXsltError do
      raise;
    on E: ELandrixXmlXPathError do
      Located(Instr, E);
  end;
end;

{ One method per instruction: the dispatcher keeps no managed variables
  in its frame, so that deep template recursion needs little stack. }
procedure TRun.DoValueOf(Instr: TXsltInstr; const Focus: TLandrixXmlXPathFocus; Mode: TXsltMode; R: TReceiver);
var
  Text, Sep: TLandrixXmlUtf8;
  CData: Boolean;
begin
  if Instr.Select <> nil then
    Sep := ' '
  else
    Sep := '';
  if Instr.Separator <> nil then
    Sep := EvalAvt(Instr, Instr.Separator, Focus);
  if (Instr.Select <> nil) and (Instr.Separator = nil) and Instr.Select.XPath10Compatible then
    { backwards compatible mode without a separator: the first item }
    Text := FirstString(Instr, Instr.Select, Focus)
  else if Instr.Select <> nil then
    Text := EvalString(Instr, Instr.Select, Focus, Sep)
  else
    Text := BodyString(Instr.Body, Focus, Mode, Sep);
  CData := False;
  if Instr.CData <> nil then
  begin
    Sep := Trim8(EvalAvt(Instr, Instr.CData, Focus));
    if not XsltIsYesNo(Sep) then
      Fail(Instr, 'XTDE0030', 'cdata is yes or no');
    CData := (Sep = 'yes') or (Sep = 'true') or (Sep = '1');
  end;
  if CData then
    R.CDataCharacters(Text)
  else if Instr.NoEscape then
    R.RawCharacters(Text)
  else
    R.Characters(Text);
end;

{ xsl:text and text of a sequence constructor (a text value template:
  TextAvt) }
procedure TRun.DoText(Instr: TXsltInstr; const Focus: TLandrixXmlXPathFocus; R: TReceiver);
var
  S: TLandrixXmlUtf8;
begin
  if Instr.TextAvt <> nil then
    S := EvalAvt(Instr, Instr.TextAvt, Focus)
  else
    S := Instr.Text;
  if Instr.NoEscape then
    R.RawCharacters(S)
  else
    R.Characters(S);
end;

procedure TRun.DoVariable(Instr: TXsltInstr; const Focus: TLandrixXmlXPathFocus; Mode: TXsltMode);
begin
  FEvaluator.BindOwnValue(Instr.Slot, VariableValue(Instr, Instr.BaseUri, Instr.Select, Instr.Body, Instr.HasAs, Instr.AsType,
    Instr.VarName, Focus, Mode));
end;

function TRun.Test(Instr: TXsltInstr; const Focus: TLandrixXmlXPathFocus): Boolean;
begin
  Result := FEvaluator.EffectiveBoolean(Eval(Instr, Instr.Test, Focus));
end;

{ the branch of xsl:choose to run: its body (Instr.Body for otherwise) }
function TRun.ChosenBody(Instr: TXsltInstr; const Focus: TLandrixXmlXPathFocus): TObjectList;
var
  I: Integer;
  W: TXsltInstr;
  Chosen: Boolean;
  S: TLandrixXmlXPathSequence;
begin
  if Instr.Select <> nil then
  begin
    { xsl:switch: the selector, one atomic item }
    S := Eval(Instr, Instr.Select, Focus);
    try
      S := FEvaluator.ConvertSequence(S, Instr.AsType, 'select of xsl:switch');
    except
      on E: ELandrixXmlXPathError do
        Located(Instr, E);
    end;
    FEvaluator.BindValue(Instr.Slot, S);
  end;
  for I := 0 to Integer(Instr.Branches.Count) - 1 do
  begin
    W := TXsltInstr(Instr.Branches[I]);
    if Instr.Select <> nil then
    begin
      FEvaluator.BindValue(Instr.Slot + 1, Eval(W, W.Test, Focus));
      Chosen := Test(Instr, Focus);
    end
    else
      Chosen := Test(W, Focus);
    if Chosen then
    begin
      Result := W.Body;
      Exit;
    end;
  end;
  Result := Instr.Body;
end;

{ The attributes of the keys of List (xsl:sort or xsl:merge-key elements),
  evaluated with Focus. }
constructor TSortKeys.Create(Run: TRun; List: TObjectList; const Focus: TLandrixXmlXPathFocus;
  const Given: TSortKeyValues);
begin
  inherited Create;
  FRun := Run;
  FList := List;
  FGiven := Given;
  FKeyCount := Integer(List.Count);
  ErrorCode := 'XTDE1030';
  Settings(Focus);
end;

destructor TSortKeys.Destroy;
var
  K: Integer;
begin
  for K := 0 to Integer(Length(FCollators)) - 1 do
    FCollators[K].Free;
  inherited Destroy;
end;

procedure TSortKeys.Settings(const Focus: TLandrixXmlXPathFocus);
var
  K: Integer;
  Key: TXsltSortKey;
  Instr: TXsltInstr;
  S: TLandrixXmlUtf8;
  Elem: string;
  Language: Integer;
  CaseOrder: TLandrixXmlCaseOrder;

  { the value of the attribute Index of the key Key (0 order, 1 collation,
    2 case-order, 3 data-type), without the white space around it }
  function Value(Key, Index: Integer; Avt: TXsltAvt; Where: TXsltInstr): TLandrixXmlUtf8;
  begin
    if FGiven <> nil then
      Result := FGiven[5 * Key + Index]
    else
      Result := Trim8(FRun.EvalAvt(Where, Avt, Focus));
  end;

begin
  SetLength(FKeys, FKeyCount);
  SetLength(FEmpty, FKeyCount);
  SetLength(FDescending, FKeyCount);
  SetLength(FCaseOrder, FKeyCount);
  SetLength(FDataType, FKeyCount);
  SetLength(FColl, FKeyCount);
  SetLength(FCollators, FKeyCount);
  SetLength(FTexts, FKeyCount);
  for K := 0 to FKeyCount - 1 do
  begin
    Key := TXsltSortKey(FList[K]);
    Instr := Key.Where;
    if Key.MergeKey then
      Elem := 'xsl:merge-key'
    else
      Elem := 'xsl:sort';
    FDescending[K] := False;
    if Key.Order <> nil then
    begin
      S := Value(K, 0, Key.Order, Instr);
      if S = 'descending' then
        FDescending[K] := True
      else if S <> 'ascending' then
        FRun.Fail(Instr, 'XTDE0030', Elem + ' order is ascending or descending');
    end;
    FCaseOrder[K] := 0;
    if Key.CaseOrder <> nil then
    begin
      S := Value(K, 2, Key.CaseOrder, Instr);
      if S = 'upper-first' then
        FCaseOrder[K] := 1
      else if S = 'lower-first' then
        FCaseOrder[K] := -1
      else
        FRun.Fail(Instr, 'XTDE0030', Elem + ' case-order is upper-first or lower-first');
    end;
    FDataType[K] := 0;
    if Key.DataType <> nil then
    begin
      S := Value(K, 3, Key.DataType, Instr);
      if S = 'text' then
        FDataType[K] := 1
      else if S = 'number' then
        FDataType[K] := 2
      else if Pos8(':', S) > 0 then
        raise ELandrixXmlXsltError.CreateXslt(xecUnsupported, 'FOER0000',
          'a data-type of ' + Elem + ' with a prefix is not supported', Instr.Module, Instr.Line, Instr.Column)
      else
        FRun.Fail(Instr, 'XTDE0030', Elem + ' data-type is text, number or a prefixed name');
    end;
    if Key.Stable <> nil then
    begin
      { the sort is stable either way }
      S := Trim8(FRun.EvalAvt(Instr, Key.Stable, Focus));
      if not XsltIsYesNo(S) then
        FRun.Fail(Instr, 'XTDE0030', 'xsl:sort stable is yes or no');
    end;
    { the default collation: only without a case-order }
    FColl[K] := xclCodepoint;
    if Key.CaseOrder = nil then
      FColl[K] := Key.DefaultCollation;
    if Key.Collation <> nil then
    begin
      FColl[K] := FRun.CheckCollation(Instr, Value(K, 1, Key.Collation, Instr), 'XTDE1035');
      { a collation given: case-order does not apply }
      FCaseOrder[K] := 0;
    end;
    { a collation given: lang does not apply, and a computed one is not
      even looked at, as in Saxon (tests/data/xslt sort-lang-keys) }
    if (Key.Lang <> nil) and (Key.Collation = nil) then
    begin
      if FGiven <> nil then
        S := FRun.SortLanguage(Key, FGiven[5 * K + 4])
      else
        S := FRun.SortLanguage(Key, FRun.EvalAvt(Instr, Key.Lang, Focus));
      { numbers: lang does not apply }
      if FDataType[K] <> 2 then
      begin
        Language := LandrixXmlCollationLanguage(S);
        if Language < 0 then
          raise ELandrixXmlXsltError.CreateXslt(xecUnsupported, 'FOER0000',
            'sorting with lang="' + LandrixXmlUtf8ToString(S) + '" is not supported', Instr.Module, Instr.Line,
            Instr.Column);
        CaseOrder := xcoLanguage;
        if FCaseOrder[K] > 0 then
          CaseOrder := xcoUpperFirst
        else if FCaseOrder[K] < 0 then
          CaseOrder := xcoLowerFirst;
        FCollators[K] := TLandrixXmlCollator.Create(Language, CaseOrder);
        FCaseOrder[K] := 0;
        FColl[K] := xclCodepoint;
      end;
    end;
  end;
end;

{ N items, in the order they came }
procedure TSortKeys.SetCount(N: Integer);
var
  K, I: Integer;
begin
  for K := 0 to FKeyCount - 1 do
  begin
    SetLength(FKeys[K], N);
    SetLength(FEmpty[K], N);
    if (FCollators[K] <> nil) and (FCollators[K].CaseOrder <> xcoLanguage) then
      SetLength(FTexts[K], N);
  end;
  SetLength(Idx, N);
  for I := 0 to N - 1 do
    Idx[I] := I;
  SetLength(FTemp, N);
  if KeepRaw then
  begin
    SetLength(Raw, N);
    for I := 0 to N - 1 do
      Raw[I] := LandrixXmlXPathEmpty;
    if FRun.FC.Xslt40 then
    begin
      SetLength(RawEnds, N);
      for I := 0 to N - 1 do
        SetLength(RawEnds[I], FKeyCount);
    end;
  end;
end;

{ one value of the key K as it is compared: converted by data-type,
  xs:untypedAtomic as xs:string, a string folded or as its collation key
  (Text: the string itself, see FTexts) }
procedure TSortKeys.Prepare(K: Integer; var It: TLandrixXmlXPathItem; out Text: TLandrixXmlUtf8);
const
  Strings = [xikString, xikAnyUri, xikNormalizedString .. xikENTITY];
begin
  Text := '';
  if FDataType[K] = 2 then
    It := FRun.FEvaluator.NumberOf(It)
  else
  begin
    if (FDataType[K] = 1) or (It.Kind = xikUntypedAtomic) then
      It := LandrixXmlXPathStringItem(FRun.FEvaluator.ItemString(It)).Items[0];
    if (FColl[K] <> xclCodepoint) and (It.Kind in Strings) then
      It := LandrixXmlXPathStringItem(LandrixXmlXPathFoldCase(FRun.FEvaluator.ItemString(It), FColl[K])).Items[0];
  end;
  if (FCollators[K] <> nil) and (It.Kind in Strings) then
  begin
    Text := FRun.FEvaluator.ItemString(It);
    It := LandrixXmlXPathStringItem(FCollators[K].Key(Text)).Items[0];
  end;
end;

{ The key values of the item I: the keys of List (those the object was
  created with, or keys with the same attributes: another xsl:merge-source)
  evaluated with the focus F. }
procedure TSortKeys.Evaluate(I: Integer; List: TObjectList; const F: TLandrixXmlXPathFocus; Mode: TXsltMode);
var
  SavedMode: TXsltMode;
  K, J: Integer;
  Key: TXsltSortKey;
  V: TLandrixXmlXPathSequence;
  S: TLandrixXmlUtf8;
  It: TLandrixXmlXPathItem;
begin
  for K := 0 to FKeyCount - 1 do
  begin
    Key := TXsltSortKey(List[K]);
    if Key.Select <> nil then
      V := FRun.Eval(Key.Where, Key.Select, F)
    else
    begin
      SavedMode := FRun.FCurrentMode;
      FRun.FCurrentMode := Mode;
      try
        V := FRun.TemporarySequence(Key.Body, F, Mode);
      finally
        FRun.FCurrentMode := SavedMode;
      end;
    end;
    V := FRun.FEvaluator.DataOf(V);
    { backwards compatible mode: the first value }
    if (V.Count > 1) and Key.Where.Backwards then
      V := FirstOf(V);
    if (V.Count > 1) and not FRun.FC.Xslt40 then
    begin
      if Key.MergeKey then
        FRun.Fail(Key.Where, 'XTTE1020', 'a merge key is more than one value');
      FRun.Fail(Key.Where, 'XTTE1020', 'a sort key is more than one value');
    end;
    { what current-merge-key() gives: the value after atomization and
      casting of xs:untypedAtomic to xs:string (XSLT 3.0 15.6.2), whatever
      data-type says. Saxon difference: merge-key-string }
    if KeepRaw then
    begin
      for J := 0 to Integer(V.Count) - 1 do
        if V.Items[J].Kind = xikUntypedAtomic then
          LandrixXmlXPathAppend(Raw[I],
            LandrixXmlXPathStringItem(FRun.FEvaluator.ItemString(V.Items[J])).Items[0])
        else
          LandrixXmlXPathAppend(Raw[I], V.Items[J]);
      if RawEnds <> nil then
        RawEnds[I][K] := Raw[I].Count;
    end;
    if (V.Count = 0) and (FDataType[K] <> 0) then
      { number(): NaN for none; string(): the empty string }
      V := LandrixXmlXPathStringItem('');
    FEmpty[K][I] := V.Count = 0;
    if FEmpty[K][I] then
      Continue;
    FKeys[K][I] := V.Items[0];
    Prepare(K, FKeys[K][I], S);
    if FTexts[K] <> nil then
      FTexts[K][I] := S;
    if V.Count > 1 then
    begin
      { XSLT 4.0 13.1.2: compared value by value }
      if FMore = nil then
      begin
        SetLength(FMore, FKeyCount);
        SetLength(FMoreTexts, FKeyCount);
      end;
      if FMore[K] = nil then
      begin
        SetLength(FMore[K], Length(FEmpty[K]));
        SetLength(FMoreTexts[K], Length(FEmpty[K]));
      end;
      for J := 1 to Integer(V.Count) - 1 do
      begin
        It := V.Items[J];
        Prepare(K, It, S);
        LandrixXmlXPathAppend(FMore[K][I], It);
        LandrixXmlXPathAppend(FMoreTexts[K][I], LandrixXmlXPathStringItem(S).Items[0]);
      end;
    end;
  end;
end;

{ two values of the key J, as Prepare leaves them }
function TSortKeys.CompareItems(J: Integer; const A, B: TLandrixXmlXPathItem;
  const TextA, TextB: TLandrixXmlUtf8): Integer;
var
  Instr: TXsltInstr;
begin
  Result := 0;
  if (FCollators[J] <> nil) and (A.Kind = xikString) and (B.Kind = xikString) then
  begin
    Result := LandrixXmlCompareCollationKeys(A.Text, B.Text);
    if (Result = 0) and (FTexts[J] <> nil) then
      Result := FCollators[J].CompareCase(TextA, TextB);
  end
  else
    try
      Result := FRun.FEvaluator.SortCompare(A, B, FCaseOrder[J], FRun.FC.Xslt40);
    except
      on E: ELandrixXmlXPathError do
      begin
        Instr := Where;
        if Instr = nil then
          Instr := TXsltSortKey(FList[J]).Where;
        if (E.XPathCode = 'XPTY0004') and (ErrorCode = 'XTTE2230') then
          FRun.Fail(Instr, ErrorCode, 'merge keys that cannot be compared: ' +
            System.Copy(E.Message, Length(E.XPathCode) + 3, MaxInt))
        else if E.XPathCode = 'XPTY0004' then
          FRun.Fail(Instr, ErrorCode, 'sort keys that cannot be compared: ' +
            System.Copy(E.Message, Length(E.XPathCode) + 3, MaxInt))
        else
          FRun.Located(Instr, E);
      end;
    end;
end;

{ the values of the key J after the first ones, which are equal: the
  sequence that ends first is less }
function TSortKeys.CompareMore(J, A, B: Integer): Integer;
var
  I: Integer;
begin
  Result := 0;
  I := 0;
  while (Result = 0) and (I < FMore[J][A].Count) and (I < FMore[J][B].Count) do
  begin
    Result := CompareItems(J, FMore[J][A].Items[I], FMore[J][B].Items[I], FMoreTexts[J][A].Items[I].Text,
      FMoreTexts[J][B].Items[I].Text);
    Inc(I);
  end;
  if Result = 0 then
    Result := FMore[J][A].Count - FMore[J][B].Count;
end;

{ the items A and B by their keys: below zero, zero (all keys equal) or
  above }
function TSortKeys.Compare(A, B: Integer): Integer;
var
  J: Integer;
begin
  Result := 0;
  for J := 0 to FKeyCount - 1 do
  begin
    if FEmpty[J][A] and FEmpty[J][B] then
      Result := 0
    else if FEmpty[J][A] then
      Result := -1
    else if FEmpty[J][B] then
      Result := 1
    else
    begin
      if FTexts[J] <> nil then
        Result := CompareItems(J, FKeys[J][A], FKeys[J][B], FTexts[J][A], FTexts[J][B])
      else
        Result := CompareItems(J, FKeys[J][A], FKeys[J][B], '', '');
      if (Result = 0) and (FMore <> nil) and (FMore[J] <> nil) then
        Result := CompareMore(J, A, B);
    end;
    if FDescending[J] then
      Result := -Result;
    if Result <> 0 then
      Exit;
  end;
end;

{ Idx[Lo..Hi] in the order of the keys; items with equal keys keep their
  order (a stable merge sort) }
procedure TSortKeys.Sort(Lo, Hi: Integer);
var
  Mid, L, R2, T: Integer;
begin
  if Hi - Lo < 1 then
    Exit;
  Mid := (Lo + Hi) div 2;
  Sort(Lo, Mid);
  Sort(Mid + 1, Hi);
  L := Lo;
  R2 := Mid + 1;
  T := Lo;
  while (L <= Mid) and (R2 <= Hi) do
  begin
    if Compare(Idx[L], Idx[R2]) <= 0 then
    begin
      FTemp[T] := Idx[L];
      Inc(L);
    end
    else
    begin
      FTemp[T] := Idx[R2];
      Inc(R2);
    end;
    Inc(T);
  end;
  while L <= Mid do
  begin
    FTemp[T] := Idx[L];
    Inc(L);
    Inc(T);
  end;
  while R2 <= Hi do
  begin
    FTemp[T] := Idx[R2];
    Inc(R2);
    Inc(T);
  end;
  for T := Lo to Hi do
    Idx[T] := FTemp[T];
end;

{ The Value of the lang of Key, without the white space around it (Saxon
  takes the space for a part of the language and sorts in the root order.
  Saxon difference: sort-lang-space); XTDE0030 for one that is no
  language code. Empty is one: the root order, as in Saxon
  (tests/data/xslt sort-lang-avt). }
function TRun.SortLanguage(Key: TXsltSortKey; const Value: TLandrixXmlUtf8): TLandrixXmlUtf8;
begin
  Result := Trim8(Value);
  if Value = '' then
    Exit;
  if XPathIsLanguage(Result) then
    Exit;
  if Key.MergeKey then
    Fail(Key.Where, 'XTDE0030', 'xsl:merge-key lang must be a language code');
  Fail(Key.Where, 'XTDE0030', 'xsl:sort lang must be a language code');
end;

{ The order of Items by the sort keys of Instr (XSLT 2.0 13.1): the keys
  are evaluated per item with the item, its position and the size as the
  focus (and with Groups the current group and key of the item, as
  xsl:for-each-group sorts its groups), the attributes once with Focus.
  An empty key comes first, then NaN; equal keys keep the order of Items
  (the sort is stable). }
function TRun.SortOrder(Instr: TXsltInstr; const Focus: TLandrixXmlXPathFocus; Mode: TXsltMode;
  const Items: TLandrixXmlXPathSequence; const Groups, GroupKeys: TSequenceArray;
  HasKey: Boolean): TSortOrder;
var
  N, I: Integer;
  Keys: TSortKeys;
  SavedGroup, SavedKey: TLandrixXmlXPathSequence;
  SavedActive, SavedHasKey: Boolean;
  SavedLazy: Integer;
begin
  Result := nil;
  N := Items.Count;
  { the current mode in the body of xsl:sort is the unnamed mode of the
    package (XSLT 3.0 6.6). Saxon difference: sort-current-mode }
  Mode := InstrPart(Instr).FindMode('');
  Keys := TSortKeys.Create(Self, Instr.SortKeys, Focus, nil);
  try
    Keys.SetCount(N);
    SavedGroup := FGroup;
    SavedKey := FGroupKey;
    SavedActive := FGroupActive;
    SavedLazy := FGroupLazyDepth;
    SavedHasKey := FGroupHasKey;
    try
      for I := 0 to N - 1 do
      begin
        if Groups <> nil then
        begin
          FGroup := Groups[I];
          FGroupKey := GroupKeys[I];
          FGroupActive := True;
          FGroupHasKey := HasKey;
          FGroupLazyDepth := FEvaluator.LazyDepth;
        end;
        Keys.Evaluate(I, Instr.SortKeys, ItemFocus(Items.Items[I], I + 1, N), Mode);
      end;
    finally
      FGroup := SavedGroup;
      FGroupKey := SavedKey;
      FGroupActive := SavedActive;
      FGroupLazyDepth := SavedLazy;
      FGroupHasKey := SavedHasKey;
    end;
    Keys.Sort(0, N - 1);
    Result := Keys.Idx;
  finally
    Keys.Free;
  end;
end;

{ S in the order of the sort keys of Instr (S itself without keys) }
function TRun.Sorted(Instr: TXsltInstr; const Focus: TLandrixXmlXPathFocus; Mode: TXsltMode;
  const S: TLandrixXmlXPathSequence): TLandrixXmlXPathSequence;
var
  Order: TSortOrder;
  I: Integer;
  SavedRule: TXsltRule;
begin
  Order := nil;
  if Instr.SortKeys = nil then
  begin
    Result := S;
    Exit;
  end;
  { no current template rule in the sort keys }
  SavedRule := FRule;
  FRule := nil;
  try
    Order := SortOrder(Instr, Focus, Mode, S, nil, nil, False);
  finally
    FRule := SavedRule;
  end;
  Result := LandrixXmlXPathEmpty;
  for I := 0 to Integer(Length(Order)) - 1 do
    LandrixXmlXPathAppend(Result, S.Items[Order[I]]);
end;

procedure TRun.DoPerformSort(Instr: TXsltInstr; const Focus: TLandrixXmlXPathFocus; Mode: TXsltMode;
  R: TReceiver);
var
  S: TLandrixXmlXPathSequence;
  I: Integer;
begin
  if Instr.Select <> nil then
    S := Eval(Instr, Instr.Select, Focus)
  else
    S := BodySequence(Instr.Body, Instr.BaseUri, Focus, Mode);
  S := Sorted(Instr, Focus, Mode, S);
  for I := 0 to Integer(S.Count) - 1 do
    R.Item(S.Items[I], False);
end;

{ The document node of a URI of for-each-source (xsl:merge-source, XSLT
  3.0 15.3): read as doc() reads it, relative to the base URI of the
  xsl:merge-source. The accumulators of use-accumulators are applicable
  to it (none without the attribute, as in Saxon: tests/data/xslt
  merge-accumulators): unless these are all, a tree of its own, as for
  xsl:source-document (see DoSourceDocument; Saxon gives the node of
  doc(). Saxon difference: source-document-accumulator-node). }
function TRun.MergeDocument(Src: TXsltMergeSource; const Href: TLandrixXmlUtf8): Integer;
var
  Restricted: Boolean;
  KeyPrefix: string;
begin
  Result := -1;
  Restricted := FC.HasAccumulators and (Src.Sets.Count < FAccumulatorCount);
  KeyPrefix := '';
  if Restricted then
    KeyPrefix := 'a' + IntToStr(InstrPart(Src.Where).PartIndex) + ':' + LandrixXmlUtf8ToKey(Src.Accumulators) + '|';
  try
    Result := LoadDocument(Href, Src.Where.BaseUri, False, InstrPart(Src.Where), KeyPrefix);
  except
    on E: ELandrixXmlXsltError do
      raise;
    on E: ELandrixXmlXPathError do
      Located(Src.Where, E);
  end;
  if Restricted then
    RestrictAccumulators(Result, Src.Sets);
end;

{ xsl:merge (XSLT 3.0 15), without streaming. The input sequences in the
  order of the xsl:merge-source elements and of their anchor items
  (for-each-item, or the documents of for-each-source; select with an
  anchor item as the focus; snapshots of the items with
  streamable="yes"), all read before the first group is
  processed. The merge keys of each item are evaluated with the item as
  a singleton focus; those of an xsl:merge in an xsl:merge-action see
  the current merge group and key of the outer one (XSLT 3.0 15.6). An
  input sequence is sorted by its keys (sort-before-merge, XTDE1030 for keys
  that cannot be compared) or must be in their order (XTDE2220; XTTE2230
  for keys that cannot be compared, also between input sequences). Items
  with equal keys are one group, in the order of the input sequences;
  the xsl:merge-action runs once per group, in the order of the keys,
  with the first item of the group as the context item, the number of
  the group as the position and the number of groups as the size, and
  without a current template rule (XSLT 3.0 6.8; see ExecCore).
  The attributes of merge keys in the same position have the same
  effective values (XTDE2210; see TCompiler.CompileMerge). }
procedure TRun.DoMerge(Instr: TXsltInstr; const Focus: TLandrixXmlXPathFocus; Mode: TXsltMode; R: TReceiver);
var
  Sources: TObjectList;
  Src: TXsltMergeSource;
  Keys: TSortKeys;
  Items, Anchors, Uris, SavedKey: TLandrixXmlXPathSequence;
  { the merge source of each item; the first item of each input
    sequence and of each group (one more: the number of items) }
  SourceOf, Starts, GroupStarts, SavedEnds: TSortOrder;
  { per input sequence: sort-before-merge }
  Sorts: array of Boolean;
  Groups, SavedGroups: TSequenceArray;
  Given: TSortKeyValues;
  S, A, I, J, G, N, First, SeqCount, GroupCount: Integer;
  SavedInstr: TXsltInstr;
  SavedActive: Boolean;
  SavedLazy, SavedDepth: Integer;

  { an attribute of a merge key: 0 order, 1 collation, 2 case-order, 3
    data-type, 4 lang }
  function AvtOf(Key: TXsltSortKey; Attribute: Integer): TXsltAvt;
  begin
    case Attribute of
      0: Result := Key.Order;
      1: Result := Key.Collation;
      2: Result := Key.CaseOrder;
      3: Result := Key.DataType;
    else
      Result := Key.Lang;
    end;
  end;

  { its value as written, without the white space around it (lang: with
    it, for SortLanguage; empty without the attribute); each attribute is
    evaluated once per merge }
  function Written(Key: TXsltSortKey; Attribute: Integer): TLandrixXmlUtf8;
  var
    Avt: TXsltAvt;
  begin
    Result := '';
    Avt := AvtOf(Key, Attribute);
    if (Avt <> nil) and (Attribute = 4) then
      Result := EvalAvt(Key.Where, Avt, Focus)
    else if Avt <> nil then
      Result := Trim8(EvalAvt(Key.Where, Avt, Focus));
  end;

  { its effective value, from the written one }
  function Effective(Key: TXsltSortKey; Attribute: Integer; const Value: TLandrixXmlUtf8): TLandrixXmlUtf8;
  begin
    Result := Value;
    if AvtOf(Key, Attribute) = nil then
    begin
      Result := '';
      if Attribute = 0 then
        Result := 'ascending'
      else if (Attribute = 1) and ((Key.Lang <> nil) or (Key.CaseOrder <> nil)) then
        { the default collation does not apply }
      else if Attribute = 1 then
        Result := LandrixXmlStringToUtf8(LandrixXmlXPathCollationUris[Key.DefaultCollation]);
    end
    else if Attribute = 1 then
      Result := LandrixXmlXPathResolveUri(Result, Key.Where.BaseUri)
    else if Attribute = 4 then
      { an empty one is not the same as none }
      Result := ':' + Trim8(Result);
  end;

  function KeyOf(Source, Key: Integer): TXsltSortKey;
  begin
    Result := TXsltSortKey(TXsltMergeSource(Sources[Source]).Keys[Key]);
  end;

  { what the select of a merge source gives; with streamable="yes" the
    snapshots of its items, also without streaming (XSLT 3.0 15.4): the
    merge keys and the xsl:merge-action see a node with its ancestors
    and their attributes but nothing else of its document, and the
    accumulator values of the originals (18.2.10). Saxon HE gives the
    nodes themselves (tests/data/xslt merge-streamable).
    Saxon difference: merge-streamable-snapshot }
  function Selected(Source: TXsltMergeSource; const F: TLandrixXmlXPathFocus): TLandrixXmlXPathSequence;
  begin
    Result := Eval(Source.Where, Source.Select, F);
    if Source.Streamable then
      Result := CopyOf(Result, True, Source.Where.BaseUri);
  end;

  { one input sequence of the merge source Source }
  procedure AddSequence(Source: Integer; const Seq: TLandrixXmlXPathSequence);
  var
    K, Need: Integer;
  begin
    if Seq.Count = 0 then
      Exit;
    if SeqCount + 1 >= Integer(Length(Starts)) then
    begin
      SetLength(Starts, 2 * SeqCount + 8);
      SetLength(Sorts, 2 * SeqCount + 8);
    end;
    Starts[SeqCount] := Items.Count;
    Sorts[SeqCount] := TXsltMergeSource(Sources[Source]).SortBefore;
    Inc(SeqCount);
    Need := Items.Count;
    Inc(Need, Seq.Count);
    if Need > Integer(Length(SourceOf)) then
      SetLength(SourceOf, 2 * Need);
    for K := 0 to Integer(Seq.Count) - 1 do
    begin
      SourceOf[Items.Count] := Source;
      LandrixXmlXPathAppend(Items, Seq.Items[K]);
    end;
  end;

begin
  SavedInstr := FMergeInstr;
  SavedGroups := FMergeGroups;
  SavedKey := FMergeKey;
  SavedEnds := FMergeKeyEnds;
  SavedActive := FMergeActive;
  SavedLazy := FMergeLazyDepth;
  SavedDepth := FMergeDepth;
  Sources := Instr.MergeSources;
  SourceOf := nil;
  Starts := nil;
  GroupStarts := nil;
  Sorts := nil;
  Groups := nil;
  { the attributes of the keys of the first merge source, for the
    comparison with the others and for the sort (with one merge source
    TSortKeys evaluates them, and only if there are items) }
  Given := nil;
  if Sources.Count > 1 then
  begin
    SetLength(Given, 5 * Integer(TXsltMergeSource(Sources[0]).Keys.Count));
    for J := 0 to Integer(TXsltMergeSource(Sources[0]).Keys.Count) - 1 do
      for A := 0 to 4 do
        Given[5 * J + A] := Written(KeyOf(0, J), A);
  end;
  for S := 1 to Integer(Sources.Count) - 1 do
    for J := 0 to Integer(TXsltMergeSource(Sources[0]).Keys.Count) - 1 do
      for A := 0 to 4 do
        if Effective(KeyOf(0, J), A, Given[5 * J + A]) <>
          Effective(KeyOf(S, J), A, Written(KeyOf(S, J), A)) then
          Fail(Instr, 'XTDE2210', 'the merge keys ' + IntToStr(J + 1) + ' of two xsl:merge-source elements ' +
            'differ in order, collation, case-order, data-type or lang');
  Items := LandrixXmlXPathEmpty;
  SeqCount := 0;
  for S := 0 to Integer(Sources.Count) - 1 do
  begin
    Src := TXsltMergeSource(Sources[S]);
    Anchors := LandrixXmlXPathEmpty;
    if Src.ForEachSource <> nil then
    begin
      { xs:string* by the function conversion rules }
      Uris := Eval(Src.Where, Src.ForEachSource, Focus);
      try
        Uris := FEvaluator.ConvertSequence(Uris, FStringsType, 'for-each-source');
      except
        on E: ELandrixXmlXsltError do
          raise;
        on E: ELandrixXmlXPathError do
          Located(Src.Where, E);
      end;
      for A := 0 to Integer(Uris.Count) - 1 do
        LandrixXmlXPathAppend(Anchors,
          LandrixXmlXPathNodeItem(MergeDocument(Src, FEvaluator.ItemString(Uris.Items[A]))).Items[0]);
    end
    else if Src.ForEachItem <> nil then
      Anchors := Eval(Src.Where, Src.ForEachItem, Focus);
    if (Src.ForEachSource = nil) and (Src.ForEachItem = nil) then
      AddSequence(S, Selected(Src, Focus))
    else
      for A := 0 to Integer(Anchors.Count) - 1 do
        AddSequence(S, Selected(Src, ItemFocus(Anchors.Items[A], A + 1, Anchors.Count)));
  end;
  N := Items.Count;
  if N = 0 then
    Exit;
  Starts[SeqCount] := N;
  Keys := TSortKeys.Create(Self, TXsltMergeSource(Sources[0]).Keys, Focus, Given);
  try
    Keys.Where := Instr;
    Keys.KeepRaw := True;
    Keys.SetCount(N);
    { a merge key is evaluated with a singleton focus, so last() is 1
      there (XSLT 3.0 15.5; tests/data/xslt merge-key-last).
      Saxon difference: merge-key-last
      It sees the current merge group and key of the xsl:merge-action
      this xsl:merge is written in, as the select of its xsl:merge-source
      does (XSLT 3.0 15.6; tests/data/xslt merge-key-outer-group).
      Saxon difference: merge-key-outer-group }
    for I := 0 to N - 1 do
      Keys.Evaluate(I, TXsltMergeSource(Sources[SourceOf[I]]).Keys, ItemFocus(Items.Items[I], 1, 1), Mode);
    for S := 0 to SeqCount - 1 do
      if Sorts[S] then
      begin
        Keys.ErrorCode := 'XTDE1030';
        Keys.Sort(Starts[S], Starts[S + 1] - 1);
      end
      else
      begin
        Keys.ErrorCode := 'XTTE2230';
        for I := Starts[S] + 1 to Starts[S + 1] - 1 do
          if Keys.Compare(I - 1, I) > 0 then
            Fail(TXsltMergeSource(Sources[SourceOf[I]]).Where, 'XTDE2220', 'the item ' +
              IntToStr(I - Starts[S] + 1) + ' of an input sequence of xsl:merge-source is not in the order ' +
              'of the merge keys');
      end;
    { the input sequences merged: each is in order, and a stable sort
      keeps the items with equal keys in the order of the sequences }
    Keys.ErrorCode := 'XTTE2230';
    Keys.Sort(0, N - 1);
    SetLength(GroupStarts, N + 1);
    GroupCount := 0;
    for I := 0 to N - 1 do
      if (I = 0) or (Keys.Compare(Keys.Idx[I - 1], Keys.Idx[I]) <> 0) then
      begin
        GroupStarts[GroupCount] := I;
        Inc(GroupCount);
      end;
    GroupStarts[GroupCount] := N;
    try
      for G := 0 to GroupCount - 1 do
      begin
        Groups := nil;
        SetLength(Groups, Sources.Count);
        for S := 0 to Integer(Sources.Count) - 1 do
          Groups[S] := LandrixXmlXPathEmpty;
        for I := GroupStarts[G] to GroupStarts[G + 1] - 1 do
          LandrixXmlXPathAppend(Groups[SourceOf[Keys.Idx[I]]], Items.Items[Keys.Idx[I]]);
        First := Keys.Idx[GroupStarts[G]];
        FMergeInstr := Instr;
        FMergeGroups := Groups;
        FMergeKey := Keys.Raw[First];
        if FC.Xslt40 then
          FMergeKeyEnds := Keys.RawEnds[First];
        FMergeActive := True;
        FMergeLazyDepth := FEvaluator.LazyDepth;
        FMergeDepth := FTemplateDepth;
        Exec(Instr.Body, ItemFocus(Items.Items[First], G + 1, GroupCount), Mode, R);
      end;
    finally
      FMergeInstr := SavedInstr;
      FMergeGroups := SavedGroups;
      FMergeKey := SavedKey;
      FMergeKeyEnds := SavedEnds;
      FMergeActive := SavedActive;
      FMergeLazyDepth := SavedLazy;
      FMergeDepth := SavedDepth;
    end;
  finally
    Keys.Free;
  end;
end;

{ current-merge-group() and current-merge-group(name) (XSLT 3.0 15.6.1):
  the items of the current merge group, those of all merge sources in
  their order or those of the source Name (XTDE3490 for a name no
  xsl:merge-source of the instruction has). XTDE3480 where there is no
  current merge group: outside an xsl:merge-action, in a template or
  function it calls and in a dynamic call (see ContextCleared). }
function TRun.MergeGroup(Evaluator: TLandrixXmlXPathEvaluator; Named: Boolean;
  const Name: TLandrixXmlXPathSequence): TLandrixXmlXPathSequence;
var
  S, I: Integer;
  Text: TLandrixXmlUtf8;
begin
  Result := LandrixXmlXPathEmpty;
  if not FMergeActive or (FTemplateDepth <> FMergeDepth) or (Evaluator.LazyDepth <> FMergeLazyDepth) or
    ContextCleared(Evaluator) then
    raise ELandrixXmlXPathError.CreateXPath('XTDE3480', 'there is no current merge group');
  if Named then
  begin
    Text := '';
    if Name.Count > 0 then
      Text := Evaluator.ItemString(Name.Items[0]);
    for S := 0 to Integer(FMergeInstr.MergeSources.Count) - 1 do
      if (Text <> '') and (TXsltMergeSource(FMergeInstr.MergeSources[S]).Name = Text) then
      begin
        Result := FMergeGroups[S];
        Exit;
      end;
    raise ELandrixXmlXPathError.CreateXPath('XTDE3490', 'current-merge-group(): no xsl:merge-source of the ' +
      'xsl:merge has the name "' + LandrixXmlUtf8ToString(Text) + '"');
  end;
  for S := 0 to Integer(Length(FMergeGroups)) - 1 do
    for I := 0 to Integer(FMergeGroups[S].Count) - 1 do
      LandrixXmlXPathAppend(Result, FMergeGroups[S].Items[I]);
end;

{ xsl:analyze-string (XSLT 2.0 15.1): the string split into the matches
  and the substrings between them (empty ones dropped); each runs its
  body with the substring as the context item, its position among all of
  them and their number, and for a match the groups regex-group() gives }
procedure TRun.DoAnalyzeString(Instr: TXsltInstr; const Focus: TLandrixXmlXPathFocus; Mode: TXsltMode;
  R: TReceiver);
var
  S, Pattern, Flags: TLandrixXmlUtf8;
  V: TLandrixXmlXPathSequence;
  Regex: TLandrixXmlRegex;
  Text, Found, Groups: TLandrixXmlCodePoints;
  Slots, Count, Position, I, J, Last, SavedLazy: Integer;
  SavedText, SavedGroups: TLandrixXmlCodePoints;
  Names, SavedNames: TLandrixXmlUtf8Array;
  SavedActive: Boolean;
  Msg: string;

  procedure Piece(Lo, Hi: Integer; Match: Boolean);
  var
    Body: TObjectList;
  begin
    Inc(Position);
    if Match then
      Body := Instr.Body
    else
      Body := Instr.NonMatching;
    FRegexActive := Match;
    FRegexLazyDepth := FEvaluator.LazyDepth;
    if Body <> nil then
      Exec(Body, ItemFocus(LandrixXmlXPathStringItem(LandrixXmlCodePointsToUtf8(Text, Lo, Hi)).Items[0],
        Position, Count), Mode, R);
  end;

begin
  Text := nil;
  Found := nil;
  Groups := nil;
  { xs:string? by the function conversion rules (an empty sequence as the
    empty string, as in Saxon; XSLT 2.0 makes it XPTY0004) }
  V := FEvaluator.ConvertSequence(Eval(Instr, Instr.Select, Focus), FOptionalStringType,
    'xsl:analyze-string select');
  S := '';
  if V.Count = 1 then
    S := FEvaluator.ItemString(V.Items[0]);
  Flags := '';
  if Instr.RegexAvt <> nil then
    Pattern := EvalAvt(Instr, Instr.RegexAvt, Focus)
  else
    try
      FEvaluator.RegexRecord40(Eval(Instr, Instr.Test, Focus), Pattern, Flags);
    except
      on E: ELandrixXmlXsltError do
        raise;
      on E: ELandrixXmlXPathError do
        Located(Instr, E);
    end;
  if Instr.FlagsAvt <> nil then
    Flags := EvalAvt(Instr, Instr.FlagsAvt, Focus);
  { a computed regex or flags that are invalid: XTDE1140 and XTDE1145 as
    for literal ones (XSLT 3.0 17.1). Saxon difference:
    computed-attribute-codes }
  Regex := nil;
  try
    if FC.Xslt40 then
      Regex := FEvaluator.CompiledRegex40(Pattern, Flags)
    else
      Regex := FEvaluator.CompiledRegex(Pattern, Flags, False);
  except
    on E: ELandrixXmlXPathError do
    begin
      Msg := System.Copy(E.Message, Length(E.XPathCode) + 3, MaxInt);
      if E.XPathCode = 'FORX0002' then
        Fail(Instr, 'XTDE1140', Msg)
      else if E.XPathCode = 'FORX0001' then
        Fail(Instr, 'XTDE1145', Msg);
      Located(Instr, E);
    end;
  end;

  Found := Regex.Analyze(S, Text);
  Slots := 2 * (Regex.GroupCount + 1);
  Names := nil;
  if FC.Xslt40 then
    Names := LandrixXmlXPathGroupNames(Regex);
  { the number of pieces: the matches and the substrings before, between
    and after them that are not empty }
  Count := 0;
  Last := 0;
  I := 0;
  while I < Length(Found) do
  begin
    if Found[I] > Last then
      Inc(Count);
    Inc(Count);
    Last := Found[I + 1];
    Inc(I, Slots);
  end;
  if Length(Text) > Last then
    Inc(Count);
  SavedText := FRegexText;
  SavedGroups := FRegexGroups;
  SavedNames := FRegexNames;
  SavedActive := FRegexActive;
  SavedLazy := FRegexLazyDepth;
  try
    FRegexText := Text;
    FRegexNames := Names;
    SetLength(Groups, Slots);
    Position := 0;
    Last := 0;
    I := 0;
    while I < Length(Found) do
    begin
      if Found[I] > Last then
        Piece(Last, Found[I], False);
      for J := 0 to Slots - 1 do
        Groups[J] := Found[I + J];
      FRegexGroups := Groups;
      Piece(Found[I], Found[I + 1], True);
      { a copy per match: a body may have kept nothing of it, but
        nested instructions replace the fields }
      Groups := nil;
      SetLength(Groups, Slots);
      Last := Found[I + 1];
      Inc(I, Slots);
    end;
    if Length(Text) > Last then
      Piece(Last, Integer(Length(Text)), False);
  finally
    FRegexText := SavedText;
    FRegexGroups := SavedGroups;
    FRegexNames := SavedNames;
    FRegexActive := SavedActive;
    FRegexLazyDepth := SavedLazy;
  end;
end;

{ whether the sequence V matches P (XSLT 4.0 6.3.5) }
function TRun.SequencePatternMatches(P: TXsltSequencePattern; const V: TLandrixXmlXPathSequence): Boolean;
var
  I, K: Integer;
  F: TLandrixXmlXPathFocus;
begin
  Result := False;
  if P.Empty then
  begin
    Result := V.Count = 0;
    Exit;
  end;
  if (V.Count = 0) and (P.Occurrence in [xocOne, xocOneOrMore]) or
    (V.Count > 1) and (P.Occurrence in [xocOne, xocOptional]) then
    Exit;
  for I := 0 to Integer(V.Count) - 1 do
  begin
    F := ItemFocus(V.Items[I], 1, 1);
    K := 0;
    while (K < Integer(Length(P.Patterns))) and not FocusMatches(P.Patterns[K], F, P.Relative[K]) do
      Inc(K);
    if K >= Integer(Length(P.Patterns)) then
      Exit;
  end;
  Result := True;
end;

{ whether the item of Focus, no node, is of the kind of P and the values in
  it match those of P; the rest is in the expression of the pattern }
function TRun.ValuesMatch(P: TXsltItemPattern; const Focus: TLandrixXmlXPathFocus): Boolean;
var
  Members: TLandrixXmlXPathSequences;
  Item: TLandrixXmlXPathItem;
  I: Integer;
begin
  Members := nil;
  Result := P.Kind in [xipAtomic, xipRecord];
  if Result or (Focus.Item.Count <> 1) then
    Exit;
  Item := Focus.Item.Items[0];
  case P.Kind of
    xipMap:
      begin
        if Item.Kind <> xikMap then
          Exit;
        for I := 0 to Integer(P.Sequences.Count) - 1 do
          if not SequencePatternMatches(TXsltSequencePattern(P.Sequences[I]),
            FEvaluator.EvaluateInFocus(P.Access[I], Focus)) then
            Exit;
      end;
    xipArray:
      begin
        if Item.Kind <> xikArray then
          Exit;
        Members := LandrixXmlXPathArrayMembers(FEvaluator, Item);
        for I := 0 to Integer(Length(Members)) - 1 do
          if not SequencePatternMatches(TXsltSequencePattern(P.Sequences[0]), Members[I]) then
            Exit;
      end;
    xipJNode:
      if (Item.Kind <> xikJNode) or
        not SequencePatternMatches(TXsltSequencePattern(P.Sequences[0]), FEvaluator.JNodeValue(Item)) then
        Exit;
  end;
  Result := True;
end;

{ MatchesFocus without the captured substrings of xsl:analyze-string:
  regex-group() is empty in a pattern }
function TRun.FocusMatches(Expr: TLandrixXmlXPathExpression; const Focus: TLandrixXmlXPathFocus;
  Relative: Boolean): Boolean;
var
  Saved: Boolean;
  SavedOutputUri: TLandrixXmlUtf8;
begin
  if Focus.Node >= 0 then
  begin
    Result := PatternMatches(Expr, Focus.Node, Relative);
    Exit;
  end;
  if (Expr.HostObject <> nil) and not ValuesMatch(TXsltItemPattern(Expr.HostObject), Focus) then
  begin
    Result := False;
    Exit;
  end;
  Saved := FRegexActive;
  FRegexActive := False;
  SavedOutputUri := FOutputUri;
  FOutputUri := '';
  try
    Result := FEvaluator.MatchesFocus(Expr, Focus, Relative);
  finally
    FRegexActive := Saved;
    FOutputUri := SavedOutputUri;
  end;
end;

{ FocusMatches for a node }
function TRun.PatternMatches(Expr: TLandrixXmlXPathExpression; Node: Integer; Relative: Boolean): Boolean;
var
  Saved: Boolean;
  SavedOutputUri: TLandrixXmlUtf8;
begin
  Saved := FRegexActive;
  FRegexActive := False;
  { no current output URI in a pattern (XSLT 3.0 5.3.4) }
  SavedOutputUri := FOutputUri;
  FOutputUri := '';
  try
    Result := FEvaluator.MatchesPattern(Expr, Node, Relative);
  finally
    FRegexActive := Saved;
    FOutputUri := SavedOutputUri;
  end;
end;

{ regex-group(N): group N of the current match ('' if there is none, N
  is out of range or the group did not take part) }
function TRun.RegexGroup(const Arg: TLandrixXmlXPathSequence): TLandrixXmlXPathSequence;
var
  V, Name: TLandrixXmlXPathSequence;
  D: TLandrixXmlDecimal;
  N: Int64;
  G: Integer;
begin
  Result := LandrixXmlXPathStringItem('');
  Name := Arg;
  { XSLT 4.0 17.2.2, (xs:integer | xs:string)?: an untyped value is a
    number if it can be cast to one; also the types derived from xs:string }
  if FC.Xslt40 and (Arg.Count = 1) and (Arg.Items[0].Kind in [xikNode, xikUntypedAtomic, xikAnyUri,
    xikNormalizedString .. xikENTITY]) then
  begin
    Name := LandrixXmlXPathStringItem(FEvaluator.ItemString(Arg.Items[0]));
    if (Arg.Items[0].Kind in [xikNode, xikUntypedAtomic]) and LandrixXmlTryParseDecimalInteger(Name.Items[0].Text, D) then
      Name := Arg;
  end;
  if FC.Xslt40 and (Name.Count = 1) and (Name.Items[0].Kind = xikString) then
  begin
    { the name of a group }
    if FRegexActive and (FEvaluator.LazyDepth = FRegexLazyDepth) and (Name.Items[0].Text <> '') then
      for G := 1 to Integer(High(FRegexNames)) do
        if (FRegexNames[G] = Name.Items[0].Text) and (FRegexGroups[2 * G] >= 0) then
          Result := LandrixXmlXPathStringItem(LandrixXmlCodePointsToUtf8(FRegexText, FRegexGroups[2 * G],
            FRegexGroups[2 * G + 1]));
    Exit;
  end;
  V := FEvaluator.ConvertSequence(Arg, FIntegerType, 'regex-group()');
  if not FRegexActive or (FEvaluator.LazyDepth <> FRegexLazyDepth) or (V.Count = 0) then
    Exit;
  N := V.Items[0].Bits;
  { N checked before it is doubled (no overflow) }
  if (V.Items[0].Payload <> nil) or (N < 0) or (N >= Length(FRegexGroups) div 2) or
    (FRegexGroups[2 * N] < 0) or (FRegexGroups[2 * N + 1] < 0) then
    Exit;
  { a named group has no number (XSLT 4.0 17.2.2) }
  if (FRegexNames <> nil) and (FRegexNames[N] <> '') then
    Exit;
  Result := LandrixXmlXPathStringItem(LandrixXmlCodePointsToUtf8(FRegexText, FRegexGroups[2 * N],
    FRegexGroups[2 * N + 1]));
end;

{ the Clark name of an xs:QName }
function TRun.ItemClark(const It: TLandrixXmlXPathItem): TLandrixXmlUtf8;
begin
  Result := FEvaluator.ItemString(FEvaluator.EvaluateInFocus(FKeyNormExpr, ItemFocus(It, 1, 1)).Items[0]);
  if Copy(Result, 1, 2) = '{}' then
    Delete(Result, 1, 2);
end;

{ regex-groups() (XSLT 4.0 17.2.1): the group number, or its name if it has
  one, -> an fn:captured-group-record, for the groups that took part }
function TRun.RegexGroupMap(Cleared: Boolean): TLandrixXmlXPathSequence;
var
  Keys: TLandrixXmlXPathItems;
  Values: TSequenceArray;
  G, N: Integer;
  Name: TLandrixXmlUtf8;
begin
  Keys := nil;
  Values := nil;
  N := 0;
  if FRegexActive and not Cleared and (FEvaluator.LazyDepth = FRegexLazyDepth) then
    for G := 0 to Integer(Length(FRegexGroups)) div 2 - 1 do
      if FRegexGroups[2 * G] >= 0 then
      begin
        Name := '';
        if FRegexNames <> nil then
          Name := FRegexNames[G];
        SetLength(Keys, N + 1);
        SetLength(Values, N + 1);
        if Name <> '' then
          Keys[N] := LandrixXmlXPathStringItem(Name).Items[0]
        else
          Keys[N] := IntegerItem(G);
        Values[N] := LandrixXmlXPathEmpty;
        LandrixXmlXPathAppend(Values[N], FEvaluator.CapturedGroup40(LandrixXmlCodePointsToUtf8(FRegexText,
          FRegexGroups[2 * G], FRegexGroups[2 * G + 1]), FRegexGroups[2 * G] + 1, G, Name));
        Inc(N);
      end;
  Result := LandrixXmlXPathEmpty;
  LandrixXmlXPathAppend(Result, LandrixXmlXPathMakeMap(Keys, Values, FEvaluator));
end;

{ character-map(name) (XSLT 4.0 26.1.7.1) }
function TRun.CharacterMapFunction(const NameArg: TLandrixXmlXPathSequence): TLandrixXmlXPathSequence;
var
  Maps: TXsltStringList;
  Props: TXPathOutputProperties;
  Keys: TLandrixXmlXPathItems;
  Values: TSequenceArray;
  I: Integer;
begin
  Result := LandrixXmlXPathEmpty;
  Keys := nil;
  Values := nil;
  Maps := CallerPart(FEvaluator).CharacterMaps;
  I := Maps.IndexOf(LandrixXmlUtf8ToKey(ItemClark(NameArg.Items[0])));
  if I < 0 then
    Exit;
  Props := TXPathOutputProperties(Maps.Objects[I]);
  SetLength(Keys, Length(Props.MapChars));
  SetLength(Values, Length(Props.MapChars));
  for I := 0 to Integer(Length(Keys)) - 1 do
  begin
    Keys[I] := LandrixXmlXPathStringItem(CharacterText(Props.MapChars[I])).Items[0];
    Values[I] := LandrixXmlXPathStringItem(Props.MapStrings[I]);
  end;
  LandrixXmlXPathAppend(Result, LandrixXmlXPathMakeMap(Keys, Values, FEvaluator));
end;

{ the current merge key as an array (XSLT 4.0 15.5.2), a member for each
  xsl:merge-key }
function TRun.MergeKeyArray: TLandrixXmlXPathSequence;
var
  Members: TSequenceArray;
  I, K: Integer;
begin
  Members := nil;
  SetLength(Members, Length(FMergeKeyEnds));
  K := 0;
  for I := 0 to Integer(Length(Members)) - 1 do
  begin
    Members[I] := LandrixXmlXPathEmpty;
    while K < FMergeKeyEnds[I] do
    begin
      LandrixXmlXPathAppend(Members[I], FMergeKey.Items[K]);
      Inc(K);
    end;
  end;
  Result := LandrixXmlXPathEmpty;
  LandrixXmlXPathAppend(Result, LandrixXmlXPathMakeArray(Members, FEvaluator));
end;

{ apply-templates(select, options) (XSLT 4.0 6.6.4.1): what the instruction
  gives with these params, tunnel-params and mode }
function TRun.ApplyTemplatesFunction(const Select, Options: TLandrixXmlXPathSequence): TLandrixXmlXPathSequence;
var
  Mode: TXsltMode;
  Part: TXsltCompiled;
  Keys: TLandrixXmlXPathItems;
  Values: TLandrixXmlXPathSequences;
  Params, Tunnel, Saved: TSuppliedArray;
  SavedCurrent: TLandrixXmlXPathSequence;
  SavedNode: Integer;
  SavedTemporary: Boolean;
  S: TSequenceReceiver;
  I, At, SavedDepth: Integer;
  Text: TLandrixXmlUtf8;
  InGlobal: Boolean;

  procedure Bad(const Why: string);
  begin
    raise ELandrixXmlXPathError.CreateXPath('XPTY0004', 'apply-templates(): ' + Why);
  end;

  { adds the entries of the map in V to Into, replacing those of the same
    name }
  procedure AddParams(const V: TLandrixXmlXPathSequence; var Into: TSuppliedArray; const Name: string);
  var
    Names: TLandrixXmlXPathItems;
    Given: TLandrixXmlXPathSequences;
    K, J, At: Integer;
    Clark: TLandrixXmlUtf8;
  begin
    if (V.Count <> 1) or (V.Items[0].Kind <> xikMap) then
      Bad(Name + ' is a map');
    LandrixXmlXPathMapEntries(FEvaluator, V.Items[0], Names, Given);
    for K := 0 to Integer(Length(Names)) - 1 do
    begin
      if Names[K].Kind <> xikQName then
        Bad('the keys of ' + Name + ' are xs:QName values');
      Clark := ItemClark(Names[K]);
      At := Integer(Length(Into));
      for J := 0 to Integer(Length(Into)) - 1 do
        if Into[J].Name = Clark then
          At := J;
      if At = Length(Into) then
        SetLength(Into, At + 1);
      Into[At].Name := Clark;
      Into[At].Value := Given[K];
    end;
  end;

begin
  Part := CallerPart(FEvaluator);
  Mode := Part.FindMode('');
  Params := nil;
  InGlobal := FEvaluator.LazyDepth <> FModeLazyDepth;
  Tunnel := nil;
  if not InGlobal then
    Tunnel := Copy(FTunnel, 0, Length(FTunnel));
  if Options.Count > 0 then
  begin
    LandrixXmlXPathMapEntries(FEvaluator, Options.Items[0], Keys, Values);
    for I := 0 to Integer(Length(Keys)) - 1 do
    begin
      { an option in a namespace is ignored }
      if Keys[I].Kind = xikQName then
        Continue;
      Text := FEvaluator.ItemString(Keys[I]);
      if Text = 'params' then
        AddParams(Values[I], Params, 'params')
      else if Text = 'tunnel-params' then
        AddParams(Values[I], Tunnel, 'tunnel-params')
      else if Text <> 'mode' then
        Bad('there is no option "' + LandrixXmlUtf8ToString(Text) + '"')
      else if Values[I].Count <> 1 then
        Bad('mode is one value')
      else if Values[I].Items[0].Kind = xikQName then
      begin
        Text := ItemClark(Values[I].Items[0]);
        Mode := Part.FindMode(Text);
        { a mode of the stylesheet or package itself is declared and, in an
          xsl:package, public or final; any other is accepted from a used
          package as public or final }
        if (Mode <> nil) and Part.Modes.Find(LandrixXmlUtf8ToKey(Text), At) then
        begin
          if not Mode.IsDeclared or Mode.IsPrivate or (Part.IsPackage and not Mode.IsPublic) then
            Mode := nil;
        end
        else if not Part.InitialModes.Find(LandrixXmlUtf8ToKey(Text), At) then
          Mode := nil;
        if Mode = nil then
          raise ELandrixXmlXPathError.CreateXPath('XTDE0565', 'apply-templates(): the mode ' +
            LandrixXmlUtf8ToString(Text) + ' is not declared or private');
      end
      else
      begin
        Text := FEvaluator.ItemString(Values[I].Items[0]);
        if Text = '#current' then
        begin
          if (FCurrentMode <> nil) and not InGlobal then
            Mode := FCurrentMode;
        end
        else if Text <> '#unnamed' then
          Bad('mode is an xs:QName, "#current" or "#unnamed"');
      end;
    end;
  end;
  Saved := FTunnel;
  FTunnel := Tunnel;
  { the rest of the calling expression still needs its current(); the
    result goes to the expression, not to the final output }
  SavedNode := FEvaluator.CurrentNode;
  SavedCurrent := FCurrent;
  SavedTemporary := FTemporary;
  FTemporary := True;
  SavedDepth := FModeLazyDepth;
  FModeLazyDepth := FEvaluator.LazyDepth;
  S := TSequenceReceiver.Create(Self);
  try
    ApplyTemplates(nil, Select, Mode, Params, S);
    Result := S.Items;
  finally
    S.Free;
    FModeLazyDepth := SavedDepth;
    FTunnel := Saved;
    FEvaluator.CurrentNode := SavedNode;
    FCurrent := SavedCurrent;
    FTemporary := SavedTemporary;
  end;
end;

{ map-for-key(name, top) (XSLT 4.0 20.2.3): the values of the key with their
  nodes in the document of the context node or inside top }
function TRun.MapForKey(const NameArg, TopArg: TLandrixXmlXPathSequence;
  const Focus: TLandrixXmlXPathFocus): TLandrixXmlXPathSequence;
var
  Uri, Local: TLandrixXmlUtf8;
  K: TXsltKey;
  Index: TKeyIndex;
  Top: TLandrixXmlXPathSequence;
  Keys: TLandrixXmlXPathItems;
  Values: TSequenceArray;
  Nodes: TLandrixXmlXPathSequence;
  I, N, B, Root: Integer;
  T: TLandrixXmlXPathTree;
begin
  XsltNameArgument(FEvaluator, NameArg, 'XTDE1260', 'map-for-key()', '', Uri, Local);
  K := CallerPart(FEvaluator).FindKey(XsltClarkOf(Uri, Local));
  if K = nil then
    raise ELandrixXmlXPathError.CreateXPath('XTDE1260', 'map-for-key(): there is no key ' +
      LandrixXmlUtf8ToString(XsltClarkOf(Uri, Local)));
  if K.Composite or (K.Collation <> xclCodepoint) then
    raise ELandrixXmlXPathError.CreateXPath('XTDE1262', 'map-for-key(): the key is composite or has a collation');
  { key() finds the document and builds the index }
  Top := TopArg;
  if Top.Count = 0 then
  begin
    if Focus.Node < 0 then
      raise ELandrixXmlXPathError.CreateXPath('XTDE1270', 'map-for-key(): the context item is no node');
    KeyFunction([NameArg, LandrixXmlXPathStringItem('')], Focus);
    Top := LandrixXmlXPathNodeItem(Focus.Node);
  end
  else
    KeyFunction([NameArg, LandrixXmlXPathStringItem(''), Top], Focus);
  Root := TreeNode(Top.Items[0].Node);
  T := FEvaluator.TreeOfNode(Root, B);
  Root := Root - B;
  while T.Parent[Root] >= 0 do
    Root := T.Parent[Root];
  Root := Root + B;
  if TopArg.Count = 0 then
    Top := LandrixXmlXPathNodeItem(Root);
  Index := TKeyIndex(KeyIndex(K, Root));
  Keys := nil;
  Values := nil;
  SetLength(Keys, Index.Map.Count);
  SetLength(Values, Index.Map.Count);
  N := 0;
  for I := 0 to Integer(Index.Map.Count) - 1 do
  begin
    Keys[N] := TKeyNodes(Index.Map.Objects[I]).Sample;
    Nodes := LandrixXmlXPathEmpty;
    LandrixXmlXPathAppend(Nodes, Keys[N]);
    Values[N] := KeyFunction([NameArg, Nodes, Top], Focus);
    if Values[N].Count > 0 then
      Inc(N);
  end;
  SetLength(Keys, N);
  SetLength(Values, N);
  Result := LandrixXmlXPathEmpty;
  LandrixXmlXPathAppend(Result, LandrixXmlXPathMakeMap(Keys, Values, FEvaluator));
end;

procedure TRun.DoForEach(Instr: TXsltInstr; const Focus: TLandrixXmlXPathFocus; Mode: TXsltMode; R: TReceiver);
var
  S: TLandrixXmlXPathSequence;
  I, Start, First: Integer;
  Separator: TLandrixXmlUtf8;
begin
  S := Sorted(Instr, Focus, Mode, Eval(Instr, Instr.Select, Focus));
  if Instr.Separator <> nil then
    Separator := EvalAvt(Instr, Instr.Separator, Focus);
  Start := Integer(FTrees.Count);
  for I := 0 to Integer(S.Count) - 1 do
  begin
    First := ReceivedItems(R);
    Exec(Instr.Body, ItemFocus(S.Items[I], I + 1, S.Count), Mode, R);
    if (Instr.Separator <> nil) and (I < S.Count - 1) then
      R.Characters(Separator);
    ReleaseUnused(Start, R, First, nil);
    Start := Integer(FTrees.Count);
  end;
end;

{ xsl:iterate: the parameters get their initial values with the focus of
  the instruction, the body runs for each item (no current template rule)
  until an xsl:break; xsl:next-iteration sets the parameters for the next
  item (a parameter it does not set keeps its value). Without a break,
  xsl:on-completion runs without a focus. xsl:break and
  xsl:next-iteration are in a tail position (checked when compiled):
  nothing of the iteration runs after them but an xsl:on-non-empty kept
  back until there was content: the parameters change when the iteration
  is over. }
procedure TRun.DoIterate(Instr: TXsltInstr; const Focus: TLandrixXmlXPathFocus; Mode: TXsltMode; R: TReceiver);
var
  S: TLandrixXmlXPathSequence;
  I, J, Start, First: Integer;
  SavedRule: TXsltRule;
  P: TXsltInstr;
  V: TLandrixXmlXPathSequence;
  AnyType: TLandrixXmlXPathSequenceType;
  Broken: Boolean;
  SavedNext: TXsltInstr;
  SavedValues: TSequenceArray;
begin
  S := Eval(Instr, Instr.Select, Focus);
  for I := 0 to Integer(Instr.Branches.Count) - 1 do
  begin
    P := TXsltInstr(Instr.Branches[I]);
    if P.Required then
      raise ELandrixXmlXsltError.CreateXslt(xecXslt, 'XTDE0700', 'the required parameter ' +
        LandrixXmlUtf8ToString(P.VarName) + ' has no value', P.Module, P.Line, P.Column);
    if not P.HasAs then
      DoVariable(P, Focus, Mode)
    else
    begin
      { the initial value converted to the type: XTTE0600, as Saxon
        reports it }
      AnyType := P.AsType;
      AnyType.Declared := False;
      V := VariableValue(P, P.BaseUri, P.Select, P.Body, True, AnyType, P.VarName, Focus, Mode);
      try
        V := FEvaluator.ConvertSequence(V, P.AsType, '$' + LandrixXmlUtf8ToString(P.VarName));
      except
        { XTTE0570 for content, as for a template parameter }
        on E: ELandrixXmlXPathError do
          if E.Code = xecLimit then
            raise
          else
            raise ELandrixXmlXsltError.CreateXslt(xecXslt, DeclarationCode(E, IterateTypeCode[P.Select <> nil]),
              System.Copy(E.Message, Length(E.XPathCode) + 3, MaxInt), P.Module, P.Line, P.Column);
      end;
      FEvaluator.BindOwnValue(P.Slot, V);
    end;
  end;
  SavedRule := FRule;
  FRule := nil;
  Broken := False;
  SavedNext := FNext;
  SavedValues := FNextValues;
  try
    for I := 0 to Integer(S.Count) - 1 do
    begin
      FBreak := False;
      FNext := nil;
      Start := Integer(FTrees.Count);
      First := ReceivedItems(R);
      Exec(Instr.Body, ItemFocus(S.Items[I], I + 1, S.Count), Mode, R);
      { the parameters of the next iteration may have nodes }
      if FNext <> nil then
        ReleaseUnused(Start, R, First, FNextValues)
      else
        ReleaseUnused(Start, R, First, nil);
      if FBreak then
      begin
        Broken := True;
        Break;
      end;
      if FNext <> nil then
        for J := 0 to Integer(FNext.Params.Count) - 1 do
          FEvaluator.BindOwnValue(TXsltWithParam(FNext.Params[J]).Target.Slot, FNextValues[J]);
    end;
    FBreak := False;
    if not Broken and (Instr.Completion <> nil) then
    begin
      if Instr.Completion.Select <> nil then
        DoSequence(Instr.Completion, NoFocus, R)
      else
        Exec(Instr.Completion.Body, NoFocus, Mode, R);
    end;
  finally
    FBreak := False;
    FNext := SavedNext;
    FNextValues := SavedValues;
    FRule := SavedRule;
  end;
end;

procedure TRun.DoBreak(Instr: TXsltInstr; const Focus: TLandrixXmlXPathFocus; Mode: TXsltMode; R: TReceiver);
begin
  if Instr.Select <> nil then
    DoSequence(Instr, Focus, R)
  else
    Exec(Instr.Body, Focus, Mode, R);
  FBreak := True;
end;

{ the values of all xsl:with-param (with the parameters as they are),
  converted to the types of the parameters (XTTE0590), for DoIterate: an
  error an xsl:try catches changes no parameter }
procedure TRun.DoNextIteration(Instr: TXsltInstr; const Focus: TLandrixXmlXPathFocus; Mode: TXsltMode);
var
  I: Integer;
  P: TXsltWithParam;
  Values: TSequenceArray;
begin
  Values := nil;
  SetLength(Values, Instr.Params.Count);
  for I := 0 to Integer(Instr.Params.Count) - 1 do
  begin
    P := TXsltWithParam(Instr.Params[I]);
    Values[I] := VariableValue(Instr, P.BaseUri, P.Select, P.Body, P.HasAs, P.AsType, P.Name, Focus, Mode);
  end;
  for I := 0 to Integer(Instr.Params.Count) - 1 do
  begin
    P := TXsltWithParam(Instr.Params[I]);
    if P.Target.HasAs then
      try
        Values[I] := FEvaluator.ConvertSequence(Values[I], P.Target.AsType, '$' + LandrixXmlUtf8ToString(P.Name));
      except
        on E: ELandrixXmlXPathError do
          if E.Code = xecLimit then
            raise
          else
            raise ELandrixXmlXsltError.CreateXslt(xecXslt, DeclarationCode(E, 'XTTE0590'),
              System.Copy(E.Message, Length(E.XPathCode) + 3, MaxInt), Instr.Module, Instr.Line, Instr.Column);
      end;
  end;
  FNext := Instr;
  FNextValues := Values;
end;

procedure TRun.DoSequence(Instr: TXsltInstr; const Focus: TLandrixXmlXPathFocus; R: TReceiver);
var
  S: TLandrixXmlXPathSequence;
  I: Integer;
  Saved, SavedAccumulators: Boolean;
begin
  S := Eval(Instr, Instr.Select, Focus);
  R.SetCopyBase(Instr.BaseUri);
  Saved := FNoNamespaces;
  FNoNamespaces := Instr.NoNamespaces;
  SavedAccumulators := FCopyAccumulators;
  FCopyAccumulators := Instr.CopyAccumulators and FC.HasAccumulators;
  try
    for I := 0 to Integer(S.Count) - 1 do
    begin
      { copy-namespaces="no" is for the nodes copied: an array is passed
        on as it is, the nodes among its members keep their namespaces
        when it is flattened (as in Saxon) }
      FNoNamespaces := Instr.NoNamespaces and (S.Items[I].Kind <> xikArray);
      R.Item(S.Items[I], Instr.Kind = xskCopyOf);
    end;
  finally
    FNoNamespaces := Saved;
    FCopyAccumulators := SavedAccumulators;
  end;
end;

{ xsl:sequence with as (XSLT 4.0 10.4.1): its value converted to the type }
procedure TRun.DoTypedSequence(Instr: TXsltInstr; const Focus: TLandrixXmlXPathFocus; Mode: TXsltMode; R: TReceiver);
var
  S: TLandrixXmlXPathSequence;
  I: Integer;
begin
  if Instr.Select <> nil then
    S := Eval(Instr, Instr.Select, Focus)
  else
    S := BodySequence(Instr.Body, Instr.BaseUri, Focus, Mode);
  try
    S := FEvaluator.ConvertSequence(S, Instr.AsType, 'xsl:sequence');
  except
    on E: ELandrixXmlXPathError do
      Located(Instr, E);
  end;
  R.SetCopyBase(Instr.BaseUri);
  for I := 0 to S.Count - 1 do
    R.Item(S.Items[I], False);
end;

{ xsl:map (XSLT 3.0): the maps the sequence constructor gives merged into
  one; an item that is no map is XTTE3375, a key in two of them XTDE3365 }
procedure TRun.DoMap(Instr: TXsltInstr; const Focus: TLandrixXmlXPathFocus; Mode: TXsltMode; R: TReceiver);
var
  S, Values: TLandrixXmlXPathSequences;
  Items: TLandrixXmlXPathSequence;
  Keys, AllKeys: TLandrixXmlXPathItems;
  I, J, N: Integer;
  Map: TLandrixXmlXPathItem;
begin
  Items := BodySequence(Instr.Body, Instr.BaseUri, Focus, Mode);
  for I := 0 to Integer(Items.Count) - 1 do
    if Items.Items[I].Kind <> xikMap then
      Fail(Instr, 'XTTE3375', 'xsl:map: the sequence constructor gives an item that is no map');
  if Items.Count = 1 then
    { one map: that map }
    Map := Items.Items[0]
  else
  begin
    AllKeys := nil;
    S := nil;
    N := 0;
    for I := 0 to Integer(Items.Count) - 1 do
    begin
      LandrixXmlXPathMapEntries(FEvaluator, Items.Items[I], Keys, Values);
      SetLength(AllKeys, N + Length(Keys));
      SetLength(S, N + Length(Keys));
      for J := 0 to Integer(Length(Keys)) - 1 do
      begin
        AllKeys[N] := Keys[J];
        S[N] := Values[J];
        Inc(N);
      end;
    end;
    try
      Map := LandrixXmlXPathMakeMap(AllKeys, S, FEvaluator);
    except
      on E: ELandrixXmlXPathError do
        if E.XPathCode = 'XQDY0137' then
          Fail(Instr, 'XTDE3365', 'xsl:map: two of the maps have the same key')
        else
          raise;
    end;
  end;
  R.Item(Map, False);
end;

{ the value of select or of the sequence constructor }
function TRun.SelectOrBody(Instr: TXsltInstr; const Focus: TLandrixXmlXPathFocus;
  Mode: TXsltMode): TLandrixXmlXPathSequence;
begin
  if Instr.Select <> nil then
    Result := Eval(Instr, Instr.Select, Focus)
  else
    Result := BodySequence(Instr.Body, Instr.BaseUri, Focus, Mode);
end;

{ Maps merged as map:merge does with the value Duplicates (Reject: a key
  in two of them is XTDE3365); XTTE3375 for an item that is no map }
function TRun.MergedMap(Instr: TXsltInstr; const Maps, Duplicates: TLandrixXmlXPathSequence;
  Reject: Boolean): TLandrixXmlXPathItem;
var
  I: Integer;
begin
  for I := 0 to Integer(Maps.Count) - 1 do
    if Maps.Items[I].Kind <> xikMap then
      Fail(Instr, 'XTTE3375', 'the content of a map has an item that is no map');
  try
    Result := FEvaluator.MergeMapsAs(Maps, Duplicates);
  except
    on E: ELandrixXmlXPathError do
    begin
      if Reject and (E.XPathCode = 'FOJS0003') then
        Fail(Instr, 'XTDE3365', 'xsl:map: two of the maps have the same key');
      Located(Instr, E);
    end;
  end;
end;

{ An array with a member for each item of Items: the value of a JNode, any
  other item itself }
function TRun.ArrayOfItems(const Items: TLandrixXmlXPathSequence): TLandrixXmlXPathItem;
var
  Members: TLandrixXmlXPathSequences;
  I: Integer;
begin
  Members := nil;
  SetLength(Members, Items.Count);
  for I := 0 to Integer(Items.Count) - 1 do
    if Items.Items[I].Kind = xikJNode then
      Members[I] := FEvaluator.JNodeValue(Items.Items[I])
    else
      Members[I] := SingleItem(Items.Items[I]);
  Result := LandrixXmlXPathMakeArray(Members, FEvaluator);
end;

{ xsl:map of XSLT 4.0 (21.1): the maps merged as map:merge does with the
  value of duplicates; without that attribute a key in two of them is
  XTDE3365. xsl:record (21.3): the map converted to the record type }
procedure TRun.DoMap40(Instr: TXsltInstr; const Focus: TLandrixXmlXPathFocus; Mode: TXsltMode; R: TReceiver);
var
  Items, Duplicates: TLandrixXmlXPathSequence;
begin
  Items := FEvaluator.WithoutJNodes(SelectOrBody(Instr, Focus, Mode));
  if Instr.Test <> nil then
    Duplicates := Eval(Instr, Instr.Test, Focus)
  else
    Duplicates := LandrixXmlXPathStringItem('reject');
  Items := SingleItem(MergedMap(Instr, Items, Duplicates, Instr.Test = nil));
  if Instr.HasAs then
    try
      Items := FEvaluator.ConvertSequence(Items, Instr.AsType, 'xsl:record');
    except
      on E: ELandrixXmlXPathError do
        Located(Instr, E);
    end;
  R.Item(Items.Items[0], False);
end;

{ xsl:array (XSLT 4.0 22.1): a member for each item of its value, or with
  for-each (Test) for each item of that the value it gives with the item as
  the focus (and without a current template rule). A JNode, such as the
  result of xsl:array-member, is its value; XTTE4060 for one among other
  items with for-each }
procedure TRun.DoArray(Instr: TXsltInstr; const Focus: TLandrixXmlXPathFocus; Mode: TXsltMode; R: TReceiver);
var
  Members: TLandrixXmlXPathSequences;
  S, V: TLandrixXmlXPathSequence;
  I, J, Start: Integer;
begin
  if Instr.Test = nil then
  begin
    R.Item(ArrayOfItems(SelectOrBody(Instr, Focus, Mode)), False);
    Exit;
  end;
  Members := nil;
  S := Eval(Instr, Instr.Test, Focus);
  SetLength(Members, S.Count);
  Start := Integer(FTrees.Count);
  for I := 0 to Integer(S.Count) - 1 do
  begin
    V := SelectOrBody(Instr, ItemFocus(S.Items[I], I + 1, S.Count), Mode);
    Members[I] := V;
    for J := 0 to Integer(V.Count) - 1 do
      if V.Items[J].Kind = xikJNode then
      begin
        if V.Count > 1 then
          Fail(Instr, 'XTTE4060', 'xsl:array: a member has a JNode among other items');
        Members[I] := FEvaluator.JNodeValue(V.Items[J]);
      end;
    { the temporary trees the member does not need }
    ReleaseTrees(Start, V, 0, nil);
    Start := Integer(FTrees.Count);
  end;
  R.Item(LandrixXmlXPathMakeArray(Members, FEvaluator), False);
end;

{ xsl:array-member (XSLT 4.0 22.1): a JNode for its value, a JNode in that
  replaced by the value it has }
procedure TRun.DoArrayMember(Instr: TXsltInstr; const Focus: TLandrixXmlXPathFocus; Mode: TXsltMode; R: TReceiver);
begin
  R.Item(FEvaluator.NewJNode(FEvaluator.WithoutJNodes(SelectOrBody(Instr, Focus, Mode))), False);
end;

{ xsl:map-entry (XSLT 3.0): a map of one entry, the key atomized (one
  atomic value, else XPTY0004), the value of select or of the sequence
  constructor }
procedure TRun.DoMapEntry(Instr: TXsltInstr; const Focus: TLandrixXmlXPathFocus; Mode: TXsltMode;
  R: TReceiver);
var
  Key, Value: TLandrixXmlXPathSequence;
begin
  Key := FEvaluator.DataOf(Eval(Instr, Instr.Test, Focus));
  if Key.Count <> 1 then
    Fail(Instr, 'XPTY0004', 'xsl:map-entry: the key is not one atomic value');
  { XSLT 4.0: a string }
  if FC.Xslt40 and (Key.Items[0].Kind = xikUntypedAtomic) then
    Key := LandrixXmlXPathStringItem(Key.Items[0].Text);
  Value := SelectOrBody(Instr, Focus, Mode);
  R.Item(LandrixXmlXPathMakeMap([Key.Items[0]], [Value], FEvaluator), False);
end;

{ XSLT 3.0 8.4.2: a zero-length text node, a document node without
  children, an atomic value whose string is empty, an array whose
  flattened members are vacuous. Two zero-length strings are vacuous
  items: the space between them is added only where a tree is built, so
  it does not count before xsl:on-empty. Saxon difference:
  on-empty-separator }
function TRun.Vacuous(const It: TLandrixXmlXPathItem): Boolean;
var
  T: TLandrixXmlXPathTree;
  Members: TLandrixXmlXPathSequence;
  Parts: TLandrixXmlXPathSequences;
  I, J, K, Base: Integer;
begin
  Result := False;
  Parts := nil;
  if It.Kind = xikNode then
  begin
    if It.Node >= LandrixXmlXPathNamespaceBase then
      Exit;
    T := FEvaluator.TreeOfNode(It.Node, Base);
    I := It.Node - Base;
    if T.Kind[I] = xnkText then
      Result := T.ValueUtf8(I) = ''
    else if T.Kind[I] = xnkDocument then
      Result := T.FirstChild(I) < 0;
  end
  else if It.Kind = xikArray then
  begin
    Members := LandrixXmlXPathEmpty;
    LandrixXmlXPathAppend(Members, It);
    { flattened here: a JNode in it stays one }
    I := 0;
    while I < Members.Count do
    begin
      if Members.Items[I].Kind = xikArray then
      begin
        Parts := LandrixXmlXPathArrayMembers(FEvaluator, Members.Items[I]);
        for J := 0 to Integer(Length(Parts)) - 1 do
          for K := 0 to Parts[J].Count - 1 do
            LandrixXmlXPathAppend(Members, Parts[J].Items[K]);
      end
      else if not Vacuous(Members.Items[I]) then
        Exit;
      Inc(I);
    end;
    Result := True;
  end
  { a JNode is not vacuous whatever its value is (XSLT 4.0 8.5.2) }
  else if (It.Kind <> xikJNode) and not (It.Kind in LandrixXmlXPathFunctionItemKinds) then
    Result := FEvaluator.ItemString(It) = '';
end;

{ XSLT 3.0 8.4.1: a document or element node without children, another
  node whose string value is empty, an atomic value whose string is
  empty, an empty map, an array whose flattened members are deemed empty }
function TRun.DeemedEmpty(const It: TLandrixXmlXPathItem): Boolean;
var
  T: TLandrixXmlXPathTree;
  Members: TLandrixXmlXPathSequence;
  Keys: TLandrixXmlXPathItems;
  Values: TLandrixXmlXPathSequences;
  I, Base: Integer;
begin
  Result := False;
  if It.Kind = xikNode then
  begin
    { the URI of a namespace node is never empty }
    if It.Node >= LandrixXmlXPathNamespaceBase then
      Exit;
    T := FEvaluator.TreeOfNode(It.Node, Base);
    I := It.Node - Base;
    if T.Kind[I] in [xnkDocument, xnkElement] then
      Result := T.FirstChild(I) < 0
    else
      Result := T.ValueUtf8(I) = '';
  end
  else if It.Kind in [xikArray, xikJNode] then
  begin
    Members := LandrixXmlXPathEmpty;
    LandrixXmlXPathAppend(Members, It);
    Members := LandrixXmlXPathFlattenArrays(FEvaluator, Members);
    for I := 0 to Members.Count - 1 do
      if not DeemedEmpty(Members.Items[I]) then
        Exit;
    Result := True;
  end
  else if It.Kind = xikMap then
  begin
    LandrixXmlXPathMapEntries(FEvaluator, It, Keys, Values);
    Result := Length(Keys) = 0;
  end
  else if It.Kind <> xikFunction then
    Result := FEvaluator.ItemString(It) = '';
end;

{ a sequence constructor with xsl:on-empty or xsl:on-non-empty (XSLT 3.0
  8.4.4): the ordinary instructions in order, their events kept by a
  TConditionalReceiver until a non-vacuous item comes (to the end when an
  xsl:on-non-empty came before that item); an xsl:on-non-empty before it
  is kept as a call and run when the events are passed on, one after it
  runs where it is; without a non-vacuous item the events are
  passed on (no xsl:on-empty) or dropped for xsl:on-empty }
procedure TRun.DoConditional(Instr: TXsltInstr; const Focus: TLandrixXmlXPathFocus; Mode: TXsltMode;
  R: TReceiver);
var
  B: TConditionalReceiver;
  C, Empty: TXsltInstr;
  I: Integer;
begin
  Empty := nil;
  B := TConditionalReceiver.Create(Self, R);
  try
    for I := 0 to Integer(Instr.Body.Count) - 1 do
    begin
      C := TXsltInstr(Instr.Body[I]);
      if C.Kind = xskOnEmpty then
        Empty := C
      else if C.Kind = xskOnNonEmpty then
      begin
        if B.FPassing then
          ExecInstr(C, Focus, Mode, R)
        else if B.FFound then
          ExecInstr(C, Focus, Mode, B)
        else
        begin
          B.AddCall(I);
          Inc(B.FCalls);
        end;
      end
      else
        ExecInstr(C, Focus, Mode, B);
    end;
    if B.FFound then
    begin
      for I := 0 to B.Count - 1 do
        if B.IsCall(I) then
          ExecInstr(TXsltInstr(Instr.Body[B.CallIndex(I)]), Focus, Mode, R)
        else
          B.Replay(I);
    end
    else if Empty <> nil then
    begin
      { the value of xsl:on-empty replaces the vacuous items, also in a
        typed variable or function result. Saxon difference:
        on-empty-typed-result }
      B.Discard;
      ExecInstr(Empty, Focus, Mode, R);
    end
    else
      B.Commit;
  finally
    B.Free;
  end;
end;

{ the message of E without the code and the module and position }
function MessageText(E: ELandrixXmlXPathError): string;
var
  Where: string;
  I: Integer;
begin
  Result := Copy(E.Message, Length(E.XPathCode) + 3, MaxInt);
  { the module and the position (ELandrixXmlXsltError.CreateXslt): from
    the last ' in MODULE' on }
  if (E is ELandrixXmlXsltError) and (ELandrixXmlXsltError(E).ModuleUri <> '') then
  begin
    Where := ' in ' + LandrixXmlUtf8ToString(ELandrixXmlXsltError(E).ModuleUri);
    for I := Length(Result) - Length(Where) + 1 downto 1 do
      if Copy(Result, I, Length(Where)) = Where then
      begin
        Result := Copy(Result, 1, I - 1);
        Break;
      end;
  end
  else if (E is ELandrixXmlXsltError) and (E.Line > 0) then
  begin
    { no module URI: only the position at the end (ELandrixXmlError.CreateAt) }
    Where := ' (line ' + IntToStr(E.Line);
    if E.Column > 0 then
      Where := Where + ', column ' + IntToStr(E.Column);
    Where := Where + ')';
    if (Length(Result) >= Length(Where)) and (Copy(Result, Length(Result) - Length(Where) + 1, Length(Where)) = Where) then
      Result := Copy(Result, 1, Length(Result) - Length(Where));
  end;
end;

{ The xsl:catch of xsl:try Instr that takes error E (nil if none): the
  first whose errors attribute matches its code. Not caught (nil): a
  limit (xecLimit: depth, stack, size), what is not supported
  (xecUnsupported, and FOER0000 other than from fn:error), and an error
  of a global variable read in the xsl:try (the evaluator's SlotFailure:
  the error belongs to the variable, XSLT 3.0 8.3; local variables are
  evaluated where they are declared). Uri and Local: the error code (of
  fn:error and of xsl:message error-code as given there, as the string
  of the exception may lose characters on Delphi 6 and 7, else the
  properties of the exception), Prefix: that of the xs:QName given to
  fn:error, else 'err' in the W3C error namespace; Description: the message
  without the code and the module (as given to fn:error or xsl:message,
  for the same reason); Value: the third argument of fn:error or the
  message of xsl:message. }
function TRun.CatchOf(Instr: TXsltInstr; E: ELandrixXmlXPathError; out Uri, Prefix, Local, Description: TLandrixXmlUtf8;
  out Value: TLandrixXmlXPathSequence): TXsltInstr;
var
  Msg: string;
  I, J: Integer;
  C: TXsltInstr;
  Raised: Boolean;
begin
  Result := nil;
  Uri := LandrixXmlStringToUtf8(E.XPathCodeNamespace);
  Prefix := '';
  Local := LandrixXmlStringToUtf8(E.XPathCodeLocalName);
  Description := '';
  Value := LandrixXmlXPathEmpty;
  if (E.Code = xecLimit) or (E.Code = xecUnsupported) or (E.XPathCode = '') then
    Exit;
  Msg := E.Message;
  if (FEvaluator.SlotFailure <> '') and (Copy(Msg, 1, Length(FEvaluator.SlotFailure)) = FEvaluator.SlotFailure) then
    Exit;
  Raised := (FEvaluator.RaisedMessage <> '') and
    (Copy(Msg, 1, Length(FEvaluator.RaisedMessage)) = FEvaluator.RaisedMessage);
  if (E.XPathCode = 'FOER0000') and not Raised then
    Exit;
  if Raised then
  begin
    Description := FEvaluator.RaisedDescription;
    Uri := FEvaluator.RaisedCodeUri;
    Prefix := FEvaluator.RaisedCodePrefix;
    Local := FEvaluator.RaisedCodeLocal;
    Value := FEvaluator.RaisedValue;
  end
  else if (FMessageError <> '') and (Copy(Msg, 1, Length(FMessageError)) = FMessageError) then
  begin
    Description := FMessageDescription;
    Uri := FMessageCodeUri;
    Local := FMessageCodeLocal;
    Value := FMessageValue;
  end
  else
    Description := LandrixXmlStringToUtf8(MessageText(E));
  if not Raised and (Uri = XsltErrorNamespace) then
    Prefix := 'err';
  for I := 0 to Integer(Instr.Branches.Count) - 1 do
  begin
    C := TXsltInstr(Instr.Branches[I]);
    for J := 0 to Integer(Length(C.ErrorLocals)) - 1 do
      if (C.ErrorAnyUri[J] or (C.ErrorUris[J] = Uri)) and ((C.ErrorLocals[J] = '*') or (C.ErrorLocals[J] = Local))
      then
      begin
        Result := C;
        Exit;
      end;
  end;
end;

{ xsl:try (XSLT 3.0 8.3): the value of select or of the sequence
  constructor goes through a TTryReceiver and is passed on when it is
  complete; an error the first matching xsl:catch takes (CatchOf) drops
  it, and that xsl:catch runs instead with the err:* variables bound.
  rollback-output="no" is the same (the output can always be dropped).
  The secondary result documents completed before the error are kept;
  the messages too. An error of the receiver the result goes to (an
  attribute after a child) comes when it is passed on, after the
  xsl:try. }
procedure TRun.DoTry(Instr: TXsltInstr; const Focus: TLandrixXmlXPathFocus; Mode: TXsltMode; R: TReceiver);
var
  B: TTryReceiver;
  Catch: TXsltInstr;
  Uri, Prefix, Local, Description, Module: TLandrixXmlUtf8;
  Value, SavedCurrent, ModuleSeq, Details: TLandrixXmlXPathSequence;
  Numbers: array[0..1] of TLandrixXmlXPathSequence;
  Line, Column, SavedDepth, SavedNode, K: Integer;
  SavedRule: TXsltRule;
  SavedNext: TXsltInstr;
  SavedTemporary, SavedInFunction, SavedNoNamespaces, SavedBreak: Boolean;
  It: TLandrixXmlXPathItem;
begin
  Catch := nil;
  Line := 0;
  Column := 0;
  Module := '';
  SavedRule := FRule;
  SavedCurrent := FCurrent;
  SavedTemporary := FTemporary;
  SavedInFunction := FInFunction;
  SavedNoNamespaces := FNoNamespaces;
  SavedBreak := FBreak;
  SavedNext := FNext;
  SavedDepth := FTemplateDepth;
  SavedNode := FEvaluator.CurrentNode;
  FEvaluator.SlotFailure := '';
  B := TTryReceiver.Create(Self, R);
  try
    try
      if Instr.Select <> nil then
      begin
        try
          DoSequence(Instr, Focus, B);
        except
          on E: ELandrixXmlXsltError do
            raise;
          on E: ELandrixXmlXPathError do
            Located(Instr, E);
        end;
      end
      else
        Exec(Instr.Body, Focus, Mode, B);
    except
      on E: ELandrixXmlXPathError do
      begin
        Catch := CatchOf(Instr, E, Uri, Prefix, Local, Description, Value);
        if Catch = nil then
          raise;
        Line := E.Line;
        Column := E.Column;
        if E is ELandrixXmlXsltError then
          Module := ELandrixXmlXsltError(E).ModuleUri;
      end;
    end;
    if Catch = nil then
    begin
      B.Commit;
      Exit;
    end;
    { the state the body left behind (the instructions restore theirs
      when an error passes, these are restored once more) }
    B.Discard;
    FRule := SavedRule;
    FCurrent := SavedCurrent;
    FTemporary := SavedTemporary;
    FInFunction := SavedInFunction;
    FNoNamespaces := SavedNoNamespaces;
    FBreak := SavedBreak;
    { an error after an xsl:next-iteration: as if it had not run }
    FNext := SavedNext;
    FTemplateDepth := SavedDepth;
    FEvaluator.CurrentNode := SavedNode;
    FArgumentsConverted := False;
    FCopyRaw := nil;
    { err:code, err:description, err:value, err:module, err:line-number,
      err:column-number, err:additional }
    FEvaluator.BindOwnValue(Catch.Slot, LandrixXmlXPathQNameItem(Uri, Prefix, Local));
    FEvaluator.BindOwnValue(Catch.Slot + 1, LandrixXmlXPathStringItem(Description));
    FEvaluator.BindOwnValue(Catch.Slot + 2, Value);
    ModuleSeq := LandrixXmlXPathEmpty;
    if Module <> '' then
      ModuleSeq := LandrixXmlXPathStringItem(Module);
    FEvaluator.BindOwnValue(Catch.Slot + 3, ModuleSeq);
    for K := 0 to 1 do
    begin
      Numbers[K] := LandrixXmlXPathEmpty;
      if (K = 0) and (Line > 0) or (K = 1) and (Column > 0) then
      begin
        It.Kind := xikInteger;
        It.Node := -1;
        It.Text := '';
        It.Payload := nil;
        if K = 0 then
          It.Bits := Line
        else
          It.Bits := Column;
        LandrixXmlXPathAppend(Numbers[K], It);
      end;
      FEvaluator.BindOwnValue(Catch.Slot + 4 + K, Numbers[K]);
    end;
    FEvaluator.BindOwnValue(Catch.Slot + 6, LandrixXmlXPathEmpty);
    if FC.Xslt40 then
    begin
      { err:stack-trace (there is none) and err:map with the values of the
        others }
      FEvaluator.BindOwnValue(Catch.Slot + 7, LandrixXmlXPathEmpty);
      Details := LandrixXmlXPathEmpty;
      LandrixXmlXPathAppend(Details, FEvaluator.ErrorDetails40([LandrixXmlXPathQNameItem(Uri, Prefix, Local),
        LandrixXmlXPathStringItem(Description), Value, ModuleSeq, Numbers[0], Numbers[1], LandrixXmlXPathEmpty,
        LandrixXmlXPathEmpty]));
      FEvaluator.BindOwnValue(Catch.Slot + 8, Details);
    end;
  finally
    B.Free;
  end;
  if Catch.Select <> nil then
    DoSequence(Catch, Focus, R)
  else
    Exec(Catch.Body, Focus, Mode, R);
end;

{ xsl:where-populated (XSLT 3.0 8.4.1): the body through a
  TPopulatedReceiver }
procedure TRun.DoWherePopulated(Instr: TXsltInstr; const Focus: TLandrixXmlXPathFocus; Mode: TXsltMode;
  R: TReceiver);
var
  B: TPopulatedReceiver;
begin
  B := TPopulatedReceiver.Create(Self, R);
  try
    Exec(Instr.Body, Focus, Mode, B);
  finally
    B.Free;
  end;
end;

procedure TRun.DoElement(Instr: TXsltInstr; const Focus: TLandrixXmlXPathFocus; Mode: TXsltMode; R: TReceiver);
var
  Uri, Prefix, Local: TLandrixXmlUtf8;
begin
  ComputedName(Instr, Focus, True, Uri, Prefix, Local);
  R.SetNextBase(Instr.BaseUri, Instr.BaseUri);
  R.StartElement(Uri, Prefix, Local);
  if Instr.UseSets <> nil then
    DoUseAttributeSets(Instr.UseSets, Focus, Mode, R);
  Exec(Instr.Body, Focus, Mode, R);
  R.EndElement;
end;

procedure TRun.DoAttribute(Instr: TXsltInstr; const Focus: TLandrixXmlXPathFocus; Mode: TXsltMode; R: TReceiver);
var
  Uri, Prefix, Local, Text, Sep: TLandrixXmlUtf8;
begin
  ComputedName(Instr, Focus, False, Uri, Prefix, Local);
  if Instr.Select <> nil then
    Sep := ' '
  else
    Sep := '';
  if Instr.Separator <> nil then
    Sep := EvalAvt(Instr, Instr.Separator, Focus);
  if Instr.Select <> nil then
    Text := EvalString(Instr, Instr.Select, Focus, Sep)
  else
    Text := BodyString(Instr.Body, Focus, Mode, Sep);
  R.Attribute(Uri, Prefix, Local, ConstructedValue(Uri, Local, Text));
end;

{ the text of xsl:comment and xsl:processing-instruction (the separator
  is a space for select and body alike) }
function TRun.InstrText(Instr: TXsltInstr; const Focus: TLandrixXmlXPathFocus; Mode: TXsltMode): TLandrixXmlUtf8;
begin
  if Instr.Select <> nil then
    Result := EvalString(Instr, Instr.Select, Focus, ' ')
  else
    Result := BodyString(Instr.Body, Focus, Mode, ' ');
end;

procedure TRun.DoProcessingInstruction(Instr: TXsltInstr; const Focus: TLandrixXmlXPathFocus; Mode: TXsltMode;
  R: TReceiver);
var
  Local: TLandrixXmlUtf8;
begin
  Local := EvalAvt(Instr, Instr.NameAvt, Focus);
  if not IsNCName8(Local) or (LowerCase(LandrixXmlUtf8ToString(Local)) = 'xml') then
    Fail(Instr, 'XTDE0890', 'not a valid processing instruction name: "' + LandrixXmlUtf8ToString(Local) + '"');
  R.ProcessingInstruction(Local, PIText(InstrText(Instr, Focus, Mode)));
end;

{ The content of xsl:message. A dynamic error in it does not make the
  transformation fail (XSLT 3.0 23.1): its message is the content then.
  Passed on, as in DoAssert: a limit, what is not supported, and the
  termination by another xsl:message or xsl:assert. }
function TRun.MessageDocument(Instr: TXsltInstr; const Focus: TLandrixXmlXPathFocus;
  Mode: TXsltMode): TLandrixXmlXPathSequence;
var
  SavedCurrent: TLandrixXmlXPathSequence;
  SavedDepth, SavedNode: Integer;
  SavedRule: TXsltRule;
  SavedNext: TXsltInstr;
  SavedTemporary, SavedInFunction, SavedNoNamespaces, SavedBreak: Boolean;
  SavedFailure, Text: string;
  T: TLandrixXmlXPathTree;
  R: TTreeReceiver;
begin
  SavedRule := FRule;
  SavedCurrent := FCurrent;
  SavedTemporary := FTemporary;
  SavedInFunction := FInFunction;
  SavedNoNamespaces := FNoNamespaces;
  SavedBreak := FBreak;
  SavedNext := FNext;
  SavedDepth := FTemplateDepth;
  SavedNode := FEvaluator.CurrentNode;
  SavedFailure := FEvaluator.SlotFailure;
  FMessageError := '';
  try
    Result := ContentDocument(Instr, Focus, Mode);
    Exit;
  except
    on E: ELandrixXmlError do
    begin
      if (E.Code = xecLimit) or (E.Code = xecUnsupported) or
        (FMessageError <> '') and (Copy(E.Message, 1, Length(FMessageError)) = FMessageError) then
        raise;
      { a map or function in the content of an element: an error of the
        stylesheet (Saxon reports it when it compiles) }
      if (E is ELandrixXmlXPathError) and (ELandrixXmlXPathError(E).XPathCode = 'XTDE0450') then
        raise;
      Text := E.Message;
    end;
  end;
  { the state the content left behind, as in DoTry }
  FRule := SavedRule;
  FCurrent := SavedCurrent;
  FTemporary := SavedTemporary;
  FInFunction := SavedInFunction;
  FNoNamespaces := SavedNoNamespaces;
  FBreak := SavedBreak;
  FNext := SavedNext;
  FTemplateDepth := SavedDepth;
  FEvaluator.CurrentNode := SavedNode;
  FEvaluator.SlotFailure := SavedFailure;
  FArgumentsConverted := False;
  FCopyRaw := nil;
  T := TLandrixXmlXPathTree.Create;
  try
    T.BeginBuild(True);
    R := TTreeReceiver.Create(Self, T, True);
    try
      R.Characters(LandrixXmlStringToUtf8('the content of xsl:message failed: ' + Text));
      R.Finish;
    finally
      R.Free;
    end;
  except
    T.Free;
    raise;
  end;
  Result := LandrixXmlXPathNodeItem(AddTree(T));
end;

procedure TRun.DoMessage(Instr: TXsltInstr; const Focus: TLandrixXmlXPathFocus; Mode: TXsltMode);
var
  Text, Terminate, Name, Code, Uri: TLandrixXmlUtf8;
  Doc: TLandrixXmlXPathSequence;
  X: ELandrixXmlXsltError;
  K: Integer;
begin
  Terminate := 'no';
  { a failed xsl:assert: terminate="yes" }
  if Instr.Kind = xskAssert then
    Terminate := 'yes';
  { checked before the content runs (Saxon) }
  if Instr.NameAvt <> nil then
  begin
    { yes or no, white space trimmed (true, false, 1 and 0 as Saxon) }
    Terminate := Trim8(EvalAvt(Instr, Instr.NameAvt, Focus));
    if (Terminate = 'true') or (Terminate = '1') then
      Terminate := 'yes'
    else if (Terminate = 'false') or (Terminate = '0') then
      Terminate := 'no';
    if (Terminate <> 'yes') and (Terminate <> 'no') then
      Fail(Instr, 'XTDE0030', 'xsl:message: terminate must be yes or no');
  end;
  Doc := MessageDocument(Instr, Focus, Mode);
  Text := FEvaluator.ItemString(Doc.Items[0]);
  FSettings.Messages.Add(TLandrixXmlXsltMessage.Create(Text, Terminate = 'yes', Instr.Module, Instr.Line,
    Instr.Column));
  if Terminate <> 'yes' then
    Exit;
  { XSLT 3.0 error-code: an EQName or a QName (no default namespace); a
    value that is neither, or whose prefix is not declared, leaves
    XTMM9000; a code in the namespace of the W3C codes is accepted
    (XTSE0080 of XSLT 3.0 5.1.3 is about names of declarations and
    variables, not about this attribute). xsl:assert: XTMM9001.
    Saxon difference: message-error-code-namespace }
  Code := 'XTMM9000';
  if Instr.Kind = xskAssert then
    Code := 'XTMM9001';
  Uri := XsltErrorNamespace;
  if Instr.NamespaceAvt <> nil then
  begin
    Name := XsltFormatClark(Trim8(EvalAvt(Instr, Instr.NamespaceAvt, Focus)), Instr.ScopePrefixes,
      Instr.ScopeUris, FC.Xslt40);
    if Name <> '' then
    begin
      Uri := '';
      Code := Name;
      if Name[1] = '{' then
      begin
        K := Pos8('}', Name);
        Uri := Copy(Name, 2, K - 2);
        Code := Copy(Name, K + 1, MaxInt);
      end;
    end;
  end;
  if Instr.Kind = xskAssert then
    Name := 'an assertion failed (xsl:assert): '
  else
    Name := 'terminated by xsl:message: ';
  X := ELandrixXmlXsltError.CreateXslt(xecXslt, LandrixXmlXPathErrorCodeName(LandrixXmlUtf8ToString(Uri),
    LandrixXmlUtf8ToString(Code)), LandrixXmlUtf8ToString(Name) + LandrixXmlUtf8ToString(Text), Instr.Module,
    Instr.Line, Instr.Column);
  FMessageCodeUri := Uri;
  FMessageCodeLocal := Code;
  FMessageValue := Doc;
  HoldTrees;
  FMessageError := X.Message;
  FMessageDescription := Name + Text;
  raise X;
end;

{ xsl:assert (XSLT 3.0 23.2) when assertions are enabled: the test is
  false or fails with a dynamic error: xsl:message with terminate="yes"
  and the default error code XTMM9001. Not a failure of this assertion
  but passed on: a limit, what is not supported, and the termination by
  xsl:message or xsl:assert in a stylesheet function the test calls
  (recognized by its message, as xsl:catch recognizes it) }
procedure TRun.DoAssert(Instr: TXsltInstr; const Focus: TLandrixXmlXPathFocus; Mode: TXsltMode);
var
  Ok: Boolean;
begin
  if not FSettings.EnableAssertions then
    Exit;
  FMessageError := '';
  try
    Ok := Test(Instr, Focus);
  except
    on E: ELandrixXmlError do
    begin
      if (E.Code = xecLimit) or (E.Code = xecUnsupported) or
        (FMessageError <> '') and (Copy(E.Message, 1, Length(FMessageError)) = FMessageError) then
        raise;
      Ok := False;
    end;
  end;
  if not Ok then
    DoMessage(Instr, Focus, Mode);
end;

{ --- xsl:evaluate (XSLT 3.0 10.4) ---------------------------------------------- }

const
  { the static contexts and the compiled target expressions a run keeps
    for its xsl:evaluate instructions }
  MaxEvalContexts = 256;
  MaxEvalExpressions = 4096;

constructor TEvalContext.Create;
begin
  inherited Create;
  Exprs := TXsltStringList.Create;
  Exprs.CaseSensitive := True;
  Exprs.Sorted := True;
end;

destructor TEvalContext.Destroy;
var
  I: Integer;
begin
  for I := 0 to Integer(Exprs.Count) - 1 do
    Exprs.Objects[I].Free;
  Exprs.Free;
  Context.Free;
  inherited Destroy;
end;

{ S with its length before it: the parts of a key cannot run into each
  other }
function KeyPart(const S: TLandrixXmlUtf8): TLandrixXmlUtf8;
begin
  Result := LandrixXmlStringToUtf8(IntToStr(Length(S))) + ':' + S;
end;

procedure TRun.ClearEvalCache;
var
  I: Integer;
begin
  if FEvalContexts <> nil then
  begin
    for I := 0 to Integer(FEvalContexts.Count) - 1 do
      FEvalContexts.Objects[I].Free;
    FEvalContexts.Clear;
  end;
  FEvalExprCount := 0;
  for I := 0 to Integer(Length(FEvalLast)) - 1 do
  begin
    FEvalLast[I].Key := '';
    FEvalLast[I].Text := '';
    FEvalLast[I].Expr := nil;
  end;
end;

{ The static context of a target expression of the xsl:evaluate Instr
  (XSLT 3.0 10.4.1): no XPath 1.0 compatibility mode; the namespaces
  given (those of the instruction or of the namespace-context node; as
  in the stylesheet's own expressions neither xs nor fn unless they are
  among them); the variables Names (as the lexer reads them: a local
  name, or Q, the URI in braces and the local name) in the slots after
  those of the global variables, which have no name here; the functions
  as the compiler prepared them (TCompiler.CompileEvaluate), a
  stylesheet function that is private in the package for
  fn:function-lookup only. Not Trusted: its functions reach no external
  resource (XSLT 4.0 10.5.1; see TLandrixXmlXPathEvaluator.Sandboxed). }
function TRun.NewEvalContext(Instr: TXsltInstr; const Base, DefaultNamespace: TLandrixXmlUtf8;
  const Prefixes, Uris, Names: TLandrixXmlUtf8Array; Trusted: Boolean): TLandrixXmlXPathStaticContext;
var
  Ev: TXsltEvaluate;
  Part: TXsltCompiled;
  I, K: Integer;
  Flags: TLandrixXmlXPathFunctionFlags;
begin
  Ev := Instr.Evaluate;
  Part := InstrPart(Instr);
  Result := TLandrixXmlXPathStaticContext.Create;
  try
    Result.Profile := XsltProfile[FC.Xslt40];
    Result.XPath10Compatible := False;
    Result.DefaultElementNamespace := DefaultNamespace;
    Result.NamedTypes := Part.Types;
    Result.BaseUri := Base;
    Result.DefaultCollation := LandrixXmlStringToUtf8(LandrixXmlXPathCollationUris[Ev.DefaultCollation]);
    Result.AddNamespace('xs', '');
    Result.AddNamespace('fn', '');
    for I := 0 to Integer(Length(Prefixes)) - 1 do
    begin
      Result.AddNamespace(Prefixes[I], Uris[I]);
      { for the functions that take a name as a string (see
        TCompiler.NewContext) }
      Result.AddNamespace('#ns:' + Prefixes[I], Uris[I]);
    end;
    { the namespace of an element that an XPath 4.0 constructor makes: the
      instruction gives none (XSLT 4.0 10.5.1) }
    if FC.Xslt40 then
      if Ev.NamespaceContext <> nil then
        Result.AddNamespace('', DefaultNamespace)
      else
        Result.AddNamespace('', '');
    if not Trusted then
      Result.AddNamespace(LandrixXmlXPathSandbox, 'yes');
    if Instr.Part <> nil then
      Result.AddNamespace('#pkg:', LandrixXmlStringToUtf8(IntToStr(Part.PartIndex)));
    for I := 0 to FC.GlobalCount - 1 do
      Result.DeclareVariable('#' + LandrixXmlStringToUtf8(IntToStr(I)));
    for I := 0 to Integer(Length(Names)) - 1 do
      Result.DeclareVariable(Names[I]);
    for I := 0 to Integer(Length(FC.FunctionNames)) - 1 do
    begin
      Flags := Ev.FunctionFlags[I];
      if (I >= FC.UserFunctionBase) and (Ev.FunctionUris[I] <> XsltInternalNamespace) and
        not ((I < Length(Part.EvaluateFunctions)) and Part.EvaluateFunctions[FC.FunctionMain[I]]) then
        Flags := Flags + [xffLookupOnly];
      K := Result.DeclareFunction(Ev.FunctionUris[I], Ev.FunctionNames[I], FC.FunctionArities[I]);
      Result.SetFunctionFlags(K, Flags);
      if FC.FunctionParams[I] <> nil then
        Result.SetFunctionParams(K, FC.FunctionParams[I]);
    end;
  except
    Result.Free;
    raise;
  end;
end;

{ The target expression Text of the xsl:evaluate Instr, compiled with
  the static context of Key (made from the other arguments if the run
  has none of that key). The run keeps the contexts and the expressions
  (XSLT 3.0 10.4.3 recommends it: an instruction in a loop compiles its
  expression once), up to MaxEvalContexts and MaxEvalExpressions; when
  one of them is reached, everything kept is dropped before the next
  expression is compiled, unless a target expression is being evaluated
  (it may be one of those kept): then the new one is not kept and the
  caller frees it after the evaluation (Temporary). A function item
  keeps its code alive by itself. An expression that does not compile
  is not kept. }
function TRun.EvalTarget(Instr: TXsltInstr; const Key, Text, Base, DefaultNamespace: TLandrixXmlUtf8;
  const Prefixes, Uris, Names: TLandrixXmlUtf8Array; Trusted: Boolean;
  out Temporary: Boolean): TLandrixXmlXPathExpression;
var
  N, I: Integer;
  Entry: TEvalContext;
  Context, Own: TLandrixXmlXPathStaticContext;
  TextKey: string;
begin
  Result := nil;
  Temporary := False;
  N := Instr.Evaluate.Index;
  if Length(FEvalLast) = 0 then
  begin
    SetLength(FEvalLast, FC.EvaluateCount);
    for I := 0 to Integer(Length(FEvalLast)) - 1 do
      FEvalLast[I].Expr := nil;
  end;
  if (FEvalLast[N].Expr <> nil) and (FEvalLast[N].Text = Text) and (FEvalLast[N].Key = Key) then
  begin
    Result := FEvalLast[N].Expr;
    Exit;
  end;
  if FEvalContexts = nil then
  begin
    FEvalContexts := TXsltStringList.Create;
    FEvalContexts.CaseSensitive := True;
    FEvalContexts.Sorted := True;
  end;
  if (FEvalDepth = 0) and ((FEvalExprCount >= MaxEvalExpressions) or (FEvalContexts.Count >= MaxEvalContexts)) then
    ClearEvalCache;
  Entry := nil;
  Own := nil;
  try
    if FEvalContexts.Find(LandrixXmlUtf8ToKey(Key), I) then
      Entry := TEvalContext(FEvalContexts.Objects[I])
    else if FEvalContexts.Count < MaxEvalContexts then
    begin
      Entry := TEvalContext.Create;
      try
        Entry.Context := NewEvalContext(Instr, Base, DefaultNamespace, Prefixes, Uris, Names, Trusted);
        FEvalContexts.AddObject(LandrixXmlUtf8ToKey(Key), Entry);
      except
        Entry.Free;
        raise;
      end;
    end
    else
      Own := NewEvalContext(Instr, Base, DefaultNamespace, Prefixes, Uris, Names, Trusted);
    TextKey := '';
    if Entry <> nil then
    begin
      Context := Entry.Context;
      TextKey := LandrixXmlUtf8ToKey(Text);
      if Entry.Exprs.Find(TextKey, I) then
        Result := TLandrixXmlXPathExpression(Entry.Exprs.Objects[I]);
    end
    else
      Context := Own;
    if Result = nil then
    begin
      try
        Result := TLandrixXmlXPathExpression.Create(Text, Context);
      except
        on E: ELandrixXmlXPathError do
        begin
          { a limit stays a limit, an unsupported feature unsupported;
            a static error is XTDE3160 (XSLT 3.0 10.4), also a variable
            that has no value now where an earlier evaluation of the
            same string had it (Saxon HE 12.9 raises XPST0008 then, which
            W3C evaluate-042 expects. Saxon difference:
            evaluate-undeclared-variable); any other error keeps its
            code }
          if (E.Code = xecLimit) or (E.Code = xecUnsupported) or
            (Copy(E.XPathCode, 1, 4) <> 'XPST') and (Copy(E.XPathCode, 1, 4) <> 'XQST') then
            Located(Instr, E);
          Fail(Instr, 'XTDE3160', 'xsl:evaluate: the target expression is not valid: ' +
            System.Copy(E.Message, Length(E.XPathCode) + 3, MaxInt) + ' (' + E.XPathCode + ')');
        end;
      end;
      if (Entry <> nil) and (FEvalExprCount < MaxEvalExpressions) then
      begin
        try
          Entry.Exprs.AddObject(TextKey, Result);
        except
          Result.Free;
          raise;
        end;
        Inc(FEvalExprCount);
      end
      else
        Temporary := True;
    end;
  finally
    Own.Free;
  end;
  if not Temporary then
  begin
    FEvalLast[N].Key := Key;
    FEvalLast[N].Text := Text;
    FEvalLast[N].Expr := Result;
  end;
end;

{ xsl:evaluate (XSLT 3.0 10.4): the string its xpath attribute gives is
  compiled and evaluated as an XPath expression. Without the run's
  AllowEvaluate the instruction runs its xsl:fallback children, or
  raises XTDE3175 if it has none (10.4.4). Its static context: see
  NewEvalContext. Its dynamic context (10.4.2): the focus is the item of
  context-item (none: absent); the variables are the xsl:with-param
  children and the entries of the with-params map, which win over a
  child of the same name; no current group, merge group, captured
  substrings or current output URI. A dynamic error keeps its code (10.4.3). The result is
  converted to the as type by the function conversion rules. }
procedure TRun.DoEvaluate(Instr: TXsltInstr; const Focus: TLandrixXmlXPathFocus; Mode: TXsltMode; R: TReceiver);
var
  Ev: TXsltEvaluate;
  S, Res: TLandrixXmlXPathSequence;
  Text, Base, DefNs, Key, Name, Uri: TLandrixXmlUtf8;
  Target: TLandrixXmlXPathFocus;
  Sup: TSuppliedArray;
  Names, Prefixes, Uris, Scope: TLandrixXmlUtf8Array;
  Values: TSequenceArray;
  Keys: TLandrixXmlXPathItems;
  Vals: TLandrixXmlXPathSequences;
  T: TLandrixXmlXPathTree;
  I, J, K, N, B, E: Integer;
  Expr: TLandrixXmlXPathExpression;
  Trusted, Temporary, SavedGroup, SavedMerge, SavedRegex: Boolean;
  SavedOutputUri: TLandrixXmlUtf8;

  { the attribute Name, a boolean }
  function YesNoAvt(Avt: TXsltAvt; const Name: string): Boolean;
  var
    V: TLandrixXmlUtf8;
  begin
    V := Trim8(EvalAvt(Instr, Avt, Focus));
    Result := (V = 'yes') or (V = 'true') or (V = '1');
    if not Result and (V <> 'no') and (V <> 'false') and (V <> '0') then
      Fail(Instr, 'XTDE0030', 'xsl:evaluate: ' + Name + ' is yes or no, not "' + LandrixXmlUtf8ToString(V) + '"');
  end;

begin
  Ev := Instr.Evaluate;
  Sup := nil;
  Names := nil;
  Values := nil;
  Prefixes := nil;
  Uris := nil;
  Scope := nil;
  Keys := nil;
  Vals := nil;
  if not FSettings.AllowEvaluate then
  begin
    if Instr.HasFallback then
      Exec(Instr.Body, Focus, Mode, R)
    else
      Fail(Instr, 'XTDE3175', 'xsl:evaluate: dynamic evaluation is not allowed');
    Exit;
  end;
  CheckStack(@I, Instr.Module, Instr.Line, Instr.Column);
  { the target expression: one xs:string by the function conversion
    rules }
  S := FEvaluator.ConvertSequence(Eval(Instr, Ev.XPath, Focus), FStringType, 'the xpath attribute of xsl:evaluate');
  Text := FEvaluator.ItemString(S.Items[0]);
  Target := NoFocus;
  if Ev.ContextItem <> nil then
  begin
    S := Eval(Instr, Ev.ContextItem, Focus);
    if S.Count = 1 then
      Target := ItemFocus(S.Items[0], 1, 1)
    else if FC.Xslt40 then
    begin
      { any sequence is the context value (XSLT 4.0 10.5.2); an empty one is
        told from an absent one by its array }
      Target.Item := S;
      if S.Count = 0 then
      begin
        Target.Item := LandrixXmlXPathEmpty;
        SetLength(Target.Item.Items, 1);
      end;
      Target.Position := 1;
      Target.Size := 1;
    end
    else if S.Count > 1 then
      Fail(Instr, 'XTTE3210', 'xsl:evaluate: context-item gives ' + IntToStr(S.Count) + ' items');
  end;
  { the variables: the xsl:with-param children (Clark names), then the
    entries of the with-params map }
  Sup := Supplied(Instr, Focus, Mode);
  N := Integer(Length(Sup));
  SetLength(Names, N);
  SetLength(Values, N);
  for I := 0 to N - 1 do
  begin
    Name := Sup[I].Name;
    if Copy(Name, 1, 1) = '{' then
      Name := 'Q' + Name;
    Names[I] := Name;
    Values[I] := Sup[I].Value;
  end;
  if Ev.WithParams <> nil then
  begin
    S := Eval(Instr, Ev.WithParams, Focus);
    { XSLT 3.0 10.4: anything but one map with xs:QName keys is XTTE3165
      (Saxon HE 12.9 raises XTTE3170 for a value that is not one map.
      Saxon difference: evaluate-with-params-type) }
    if (S.Count <> 1) or (S.Items[0].Kind <> xikMap) then
      Fail(Instr, 'XTTE3165', 'xsl:evaluate: with-params must give one map');
    LandrixXmlXPathMapEntries(FEvaluator, S.Items[0], Keys, Vals);
    for I := 0 to Integer(Length(Keys)) - 1 do
    begin
      if Keys[I].Kind <> xikQName then
        Fail(Instr, 'XTTE3165', 'xsl:evaluate: a key of the with-params map is ' +
          LandrixXmlXPathAtomicTypeName(Keys[I].Kind) + ', not an xs:QName');
      { the Clark form, with empty braces for no namespace }
      Name := FEvaluator.ItemString(FEvaluator.EvaluateInFocus(FKeyNormExpr, ItemFocus(Keys[I], 1, 1)).Items[0]);
      if Copy(Name, 1, 2) = '{}' then
        Name := Copy(Name, 3, MaxInt)
      else
        Name := 'Q' + Name;
      K := -1;
      for J := 0 to N - 1 do
        if Names[J] = Name then
          K := J;
      if K < 0 then
      begin
        K := N;
        Inc(N);
        SetLength(Names, N);
        SetLength(Values, N);
        Names[K] := Name;
      end;
      Values[K] := Vals[I];
    end;
  end;
  { the namespaces: those in scope for the namespace-context node (of an
    attribute, namespace or text node: for its parent element, as Saxon HE 12.9,
    tests/data/xslt evaluate-namespace-context; none without an element),
    the unprefixed one for elements and types; else those of the
    instruction }
  DefNs := Ev.DefaultNamespace;
  if Ev.NamespaceContext = nil then
  begin
    Prefixes := Ev.Prefixes;
    Uris := Ev.Uris;
  end
  else
  begin
    S := Eval(Instr, Ev.NamespaceContext, Focus);
    if (S.Count <> 1) or (S.Items[0].Kind <> xikNode) then
      Fail(Instr, 'XTTE3170', 'xsl:evaluate: namespace-context must give one node');
    DefNs := '';
    T := nil;
    E := TreeNode(S.Items[0].Node);
    if E >= 0 then
    begin
      T := FEvaluator.TreeOfNode(E, B);
      E := E - B;
    end;
    while (E >= 0) and (T.Kind[E] <> xnkElement) do
      E := T.Parent[E];
    if E >= 0 then
    begin
      Scope := T.InScopePrefixesUtf8(E);
      K := 0;
      SetLength(Prefixes, Length(Scope));
      SetLength(Uris, Length(Scope));
      for I := 0 to Integer(Length(Scope)) - 1 do
        if (Scope[I] <> 'xml') and T.LookupNamespace(E, Scope[I], Uri) and (Uri <> '') then
        begin
          if Scope[I] = '' then
            DefNs := Uri
          else
          begin
            Prefixes[K] := Scope[I];
            Uris[K] := Uri;
            Inc(K);
          end;
        end;
      SetLength(Prefixes, K);
      SetLength(Uris, K);
    end
    else
    begin
      { not even the prefix xml }
      SetLength(Prefixes, 1);
      SetLength(Uris, 1);
      Prefixes[0] := 'xml';
      Uris[0] := '';
    end;
  end;
  Base := Instr.BaseUri;
  if Ev.BaseUri <> nil then
    Base := Trim8(EvalAvt(Instr, Ev.BaseUri, Focus));
  { schema-aware: there are no schema components but the built-in ones
    either way; only its value is checked }
  if (Ev.SchemaAware <> nil) and not Ev.SchemaAware.IsLiteral then
    YesNoAvt(Ev.SchemaAware, 'schema-aware');
  Trusted := not FC.Xslt40 or (Ev.Trusted <> nil) and YesNoAvt(Ev.Trusted, 'trusted');
  Key := LandrixXmlStringToUtf8(IntToStr(Ev.Index)) + ' ' + KeyPart(Base);
  if Ev.NamespaceContext <> nil then
  begin
    Key := Key + 'n' + KeyPart(DefNs);
    for I := 0 to Integer(Length(Prefixes)) - 1 do
      Key := Key + KeyPart(Prefixes[I]) + KeyPart(Uris[I]);
  end;
  if Trusted then
    Key := Key + 't';
  Key := Key + 'v';
  for I := 0 to N - 1 do
    Key := Key + KeyPart(Names[I]);
  Expr := EvalTarget(Instr, Key, Text, Base, DefNs, Prefixes, Uris, Names, Trusted, Temporary);
  SavedGroup := FGroupActive;
  SavedMerge := FMergeActive;
  SavedRegex := FRegexActive;
  SavedOutputUri := FOutputUri;
  FGroupActive := False;
  FMergeActive := False;
  FRegexActive := False;
  { no current output URI either (XSLT 3.0 10.4.2), also for
    current-output-uri#0 found by fn:function-lookup. Saxon difference:
    evaluate-output-uri }
  FOutputUri := '';
  Inc(FEvalDepth);
  try
    FEvaluator.PushFrame(FC.GlobalCount + N);
    try
      for I := 0 to N - 1 do
        FEvaluator.BindValue(FC.GlobalCount + I, Values[I]);
      Res := EvalAs(Instr, Expr, Target, False);
    finally
      FEvaluator.PopFrame;
    end;
  finally
    Dec(FEvalDepth);
    FGroupActive := SavedGroup;
    FMergeActive := SavedMerge;
    FRegexActive := SavedRegex;
    FOutputUri := SavedOutputUri;
    if Temporary then
      Expr.Free;
  end;
  if Instr.HasAs then
    Res := FEvaluator.ConvertSequence(Res, Instr.AsType, 'the result of xsl:evaluate');
  R.SetCopyBase(Instr.BaseUri);
  for I := 0 to Integer(Res.Count) - 1 do
    R.Item(Res.Items[I], False);
end;

{ xsl:source-document (XSLT 3.0 18.1), without streaming: the document
  of href (resolved against the static base URI, read as doc() reads it;
  a fragment identifier selects nothing, the resolver reads the
  document) is the focus of the body }
procedure TRun.DoSourceDocument(Instr: TXsltInstr; const Focus: TLandrixXmlXPathFocus; Mode: TXsltMode;
  R: TReceiver);
var
  Href: TLandrixXmlUtf8;
  N: Integer;
  Restricted: Boolean;
  KeyPrefix: string;
begin
  Href := EvalAvt(Instr, Instr.HrefAvt, Focus);
  N := -1;
  { the accumulators of use-accumulators are applicable to the document
    (XSLT 3.0 18.2.2): unless these are all, a tree of its own (per
    package and list), not the one doc() and document() share (18.1: a
    different node where use-accumulators differ; Saxon gives the node
    of doc(). Saxon difference: source-document-accumulator-node) }
  Restricted := FC.HasAccumulators and (Instr.Sets <> nil) and (Instr.Sets.Count < FAccumulatorCount);
  KeyPrefix := '';
  if Restricted then
    KeyPrefix := 'a' + IntToStr(InstrPart(Instr).PartIndex) + ':' + LandrixXmlUtf8ToKey(Instr.Text) + '|';
  try
    N := LoadDocument(Href, Instr.BaseUri, False, InstrPart(Instr), KeyPrefix);
  except
    on E: ELandrixXmlXsltError do
      raise;
    on E: ELandrixXmlXPathError do
      Located(Instr, E);
  end;
  if Restricted then
    RestrictAccumulators(N, Instr.Sets);
  Exec(Instr.Body, NodeFocus(N, 1, 1), Mode, R);
end;

procedure TRun.DoDocument(Instr: TXsltInstr; const Focus: TLandrixXmlXPathFocus; Mode: TXsltMode; R: TReceiver);
var
  Doc: TLandrixXmlXPathSequence;
begin
  Doc := BodyDocument(Instr.Body, Instr.BaseUri, Focus, Mode, R);
  R.Item(Doc.Items[0], False);
end;

procedure TRun.DoApplyTemplates(Instr: TXsltInstr; const Focus: TLandrixXmlXPathFocus; Mode: TXsltMode;
  R: TReceiver);
var
  M: TXsltMode;
  S: TLandrixXmlXPathSequence;
  Params, Tunnel, Saved: TSuppliedArray;
begin
  M := TXsltMode(Instr.Mode);
  if Instr.CurrentMode then
    M := Mode;
  { no select: the children of the context item, which must be a node; of
    a map or an array in XSLT 4.0 those of the JNode for it }
  if Instr.ImplicitSelect and (Focus.Node < 0) and (Focus.Item.Count > 0) then
  begin
    if not FC.Xslt40 or not (Focus.Item.Items[0].Kind in [xikJNode, xikMap, xikArray]) then
      raise ELandrixXmlXsltError.CreateXslt(xecXslt, 'XTTE0510', 'xsl:apply-templates without select needs a ' +
        'node as the context item', Instr.Module, Instr.Line, Instr.Column);
    if Focus.Item.Items[0].Kind = xikJNode then
      S := FEvaluator.JNodeChildren(Focus.Item.Items[0])
    else
      S := FEvaluator.JNodeChildren(FEvaluator.NewJNode(Focus.Item));
  end
  else
    S := Eval(Instr, Instr.Select, Focus);
  S := Sorted(Instr, Focus, Mode, S);
  Params := Supplied(Instr, Focus, Mode);
  Tunnel := Tunnelled(Instr, Focus, Mode);
  Saved := FTunnel;
  FTunnel := Tunnel;
  try
    if Instr.Separator <> nil then
      ApplyTemplates(Instr, S, M, Params, R, True, EvalAvt(Instr, Instr.Separator, Focus))
    else
      ApplyTemplates(Instr, S, M, Params, R);
  finally
    FTunnel := Saved;
  end;
end;

{ the attributes of the attribute sets: each declaration with the focus,
  the mode and the current template rule of the instruction that uses it
  (its own attribute sets first, then its xsl:attribute instructions) }
procedure TRun.DoUseAttributeSets(Instr: TXsltInstr; const Focus: TLandrixXmlXPathFocus; Mode: TXsltMode;
  R: TReceiver);
var
  I: Integer;
  Saved: TSuppliedArray;
begin
  { a call in an attribute set inherits no tunnel parameters (XSLT 3.0
    10.1.3). Saxon difference: attribute-set-tunnel }
  Saved := FTunnel;
  FTunnel := nil;
  try
    for I := 0 to Integer(Instr.Sets.Count) - 1 do
      Invoke(TXsltTemplate(Instr.Sets[I]), Focus, Mode, nil, R);
  finally
    FTunnel := Saved;
  end;
end;

{ whether the value of Instr is written in the stylesheet: select is a
  string literal, or the body only text }
function LiteralText(Instr: TXsltInstr): Boolean;
var
  I: Integer;
begin
  if Instr.Select <> nil then
    Result := Instr.Select.Nodes[Instr.Select.Root].Kind = xakString
  else
  begin
    Result := True;
    for I := 0 to Integer(Instr.Body.Count) - 1 do
      if (TXsltInstr(Instr.Body[I]).Kind <> xskText) or (TXsltInstr(Instr.Body[I]).TextAvt <> nil) then
        Result := False;
  end;
end;

{ xsl:namespace: a namespace node of the element being built, in a
  sequence one without a parent; the prefix and the URI without
  surrounding white space (Saxon) }
procedure TRun.DoNamespace(Instr: TXsltInstr; const Focus: TLandrixXmlXPathFocus; Mode: TXsltMode;
  R: TReceiver);
var
  Prefix, Uri: TLandrixXmlUtf8;
  Computed: Boolean;
begin
  Prefix := Trim8(EvalAvt(Instr, Instr.NameAvt, Focus));
  if (Prefix <> '') and (not IsNCName8(Prefix) or (Prefix = 'xmlns')) then
    Fail(Instr, 'XTDE0920', 'not a valid namespace prefix: "' + LandrixXmlUtf8ToString(Prefix) + '"');
  if Instr.Select <> nil then
    Uri := EvalString(Instr, Instr.Select, Focus, ' ')
  else
    Uri := BodyString(Instr.Body, Focus, Mode, ' ');
  { XTDE0930: a zero-length string; a computed value of white space only
    writes no namespace node (as Saxon, which rejects it as a literal) }
  Computed := Uri <> '';
  Uri := Trim8(Uri);
  if Uri = '' then
  begin
    if not Computed or LiteralText(Instr) then
      Fail(Instr, 'XTDE0930', 'the namespace URI of xsl:namespace is empty');
    if Prefix <> 'xml' then
      Exit;
  end;
  if (Prefix = 'xml') <> (Uri = LandrixXmlNamespaceXml) then
    Fail(Instr, 'XTDE0925', 'the prefix xml and the namespace ' + LandrixXmlUtf8ToString(LandrixXmlNamespaceXml) +
      ' belong together');
  if Uri = 'http://www.w3.org/2000/xmlns/' then
    Fail(Instr, 'XTDE0905', 'the namespace http://www.w3.org/2000/xmlns/ cannot be bound');
  try
    R.NamespaceNode(Prefix, Uri);
  except
    on E: ELandrixXmlXsltError do
      raise;
    on E: ELandrixXmlXPathError do
      Located(Instr, E);
  end;
end;

procedure TRun.DoCallTemplate(Instr: TXsltInstr; const Focus: TLandrixXmlXPathFocus; Mode: TXsltMode;
  R: TReceiver);
var
  Params, Tunnel, Saved: TSuppliedArray;
begin
  Params := Supplied(Instr, Focus, Mode);
  Tunnel := Tunnelled(Instr, Focus, Mode);
  Saved := FTunnel;
  FTunnel := Tunnel;
  try
    Invoke(TXsltTemplate(Instr.Template), Focus, Mode, Params, R);
  finally
    FTunnel := Saved;
  end;
end;

{ Whether Node matches the count pattern (Count) or the from pattern of
  xsl:number; without a count pattern: a node of the kind and name of
  Model. }
function TRun.NumberMatches(Instr: TXsltInstr; Count: Boolean; Node, Model: Integer): Boolean;
var
  I, B, BM: Integer;
  T, TM: TLandrixXmlXPathTree;
begin
  Result := False;
  if Count and (Length(Instr.CountPatterns) = 0) and
    ((Node >= LandrixXmlXPathNamespaceBase) or (Model >= LandrixXmlXPathNamespaceBase)) then
  begin
    { of the kind and name of a namespace node: only that node is met }
    Result := Node = Model;
    Exit;
  end;
  if Count and (Length(Instr.CountPatterns) = 0) then
  begin
    T := FEvaluator.TreeOfNode(Node, B);
    TM := FEvaluator.TreeOfNode(Model, BM);
    Result := (T.Kind[Node - B] = TM.Kind[Model - BM]) and
      (T.LocalNameUtf8(Node - B) = TM.LocalNameUtf8(Model - BM)) and
      (T.NamespaceUriUtf8(Node - B) = TM.NamespaceUriUtf8(Model - BM));
    Exit;
  end;
  if Count and Instr.CountPlain then
  begin
    { element names: no pattern to evaluate (a parentless node is left to
      the pattern) }
    if Node >= LandrixXmlXPathNamespaceBase then
      Exit;
    T := FEvaluator.TreeOfNode(Node, B);
    if T.Parent[Node - B] >= 0 then
    begin
      if T.Kind[Node - B] = xnkElement then
        for I := 0 to Integer(Length(Instr.CountLocals)) - 1 do
          if (T.LocalNameUtf8(Node - B) = Instr.CountLocals[I]) and
            (T.NamespaceUriUtf8(Node - B) = Instr.CountUris[I]) then
          begin
            Result := True;
            Exit;
          end;
      Exit;
    end;
  end;
  FEvaluator.CurrentNode := Node;
  FCurrent := LandrixXmlXPathEmpty;
  if Count then
  begin
    for I := 0 to Integer(Length(Instr.CountPatterns)) - 1 do
      if PatternMatches(Instr.CountPatterns[I], Node, Instr.CountRelative[I]) then
      begin
        Result := True;
        Exit;
      end;
  end
  else
    for I := 0 to Integer(Length(Instr.FromPatterns)) - 1 do
      if PatternMatches(Instr.FromPatterns[I], Node, Instr.FromRelative[I]) then
      begin
        Result := True;
        Exit;
      end;
end;

const
  { TNumberKept.Parent of a number of level="any" }
  NumberAnyLevel = -2;

{ Numbers (integers of any size, or NaN) formatted as XSLT 2.0 12.3 says:
  the alphanumeric tokens of the format and the separators between them
  (prefix and suffix kept; the last token and separator for further
  numbers). }
function FormatNumbers(const Numbers: TLandrixXmlUtf8Array; const Format, GroupSep: TLandrixXmlUtf8;
  GroupSize: Integer; Ordinal, Alphabetic: Boolean): TLandrixXmlUtf8;
var
  Tokens, Seps: TLandrixXmlUtf8Array;
  Prefix, Suffix, Sep, Token: TLandrixXmlUtf8;
  I, Start, K, Len: Integer;
  Points: TLandrixXmlCodePoints;

  { a letter or digit is (part of) a format token (XSLT 3.0 12.4: the
    categories Nd, Nl, No, Lu, Ll, Lt, Lm, Lo), another character is
    punctuation }
  function Alnum(C: Integer): Boolean;
  begin
    if C < $80 then
      Result := AnsiChar(C) in ['0'..'9', 'A'..'Z', 'a'..'z']
    else
      Result := LandrixXmlUnicodeCategory(C) in LandrixXmlCategoriesL + LandrixXmlCategoriesN;
  end;

  { the characters from Lo up to Hi - 1 (an ASCII format, the usual one,
    is copied: this runs for every number) }
  function Part(Lo, Hi: Integer): TLandrixXmlUtf8;
  begin
    if Len = Length(Format) then
      Result := Copy(Format, Lo + 1, Hi - Lo)
    else
      Result := LandrixXmlCodePointsToUtf8(Points, Lo, Hi);
  end;

begin
  Tokens := nil;
  Seps := nil;
  Suffix := '';
  Points := LandrixXmlUtf8ToCodePoints(Format);
  Len := Integer(Length(Points));
  I := 0;
  while (I < Len) and not Alnum(Points[I]) do
    Inc(I);
  Prefix := Part(0, I);
  while I < Len do
  begin
    Start := I;
    while (I < Len) and Alnum(Points[I]) do
      Inc(I);
    K := Integer(Length(Tokens));
    SetLength(Tokens, K + 1);
    Tokens[K] := Part(Start, I);
    Start := I;
    while (I < Len) and not Alnum(Points[I]) do
      Inc(I);
    if I = Len then
      Suffix := Part(Start, I)
    else
    begin
      SetLength(Seps, K + 1);
      Seps[K] := Part(Start, I);
    end;
  end;
  if Length(Tokens) = 0 then
  begin
    { no token: "1", the format before and after it }
    SetLength(Tokens, 1);
    Tokens[0] := '1';
    Suffix := Prefix;
  end;
  Result := Prefix;
  for I := 0 to Integer(High(Numbers)) do
  begin
    if I > 0 then
    begin
      if I - 1 < Length(Seps) then
        Sep := Seps[I - 1]
      else if Length(Seps) > 0 then
        Sep := Seps[High(Seps)]
      else
        Sep := '.';
      Result := Result + Sep;
    end;
    if I < Length(Tokens) then
      Token := Tokens[I]
    else
      Token := Tokens[High(Tokens)];
    { a number start-at moved below 0: the plain integer, whatever the
      token (as Saxon: tests/data/xslt number-start-at) }
    if (Numbers[I] = 'NaN') or (Numbers[I][1] = '-') then
      Result := Result + Numbers[I]
    else
      Result := Result + XPathFormatNumberToken(Numbers[I], Token, GroupSep, GroupSize, Ordinal, Alphabetic);
  end;
  Result := Result + Suffix;
end;

procedure TRun.DoNumber(Instr: TXsltInstr; const Focus: TLandrixXmlXPathFocus; R: TReceiver);
var
  Numbers: TLandrixXmlUtf8Array;
  S: TLandrixXmlXPathSequence;
  T: TLandrixXmlXPathTree;
  Node, Top, B, I, A, C, K, Name: Integer;
  GroupSep, V: TLandrixXmlUtf8;
  GroupSize: Integer;
  Big: Int64;
  Chain: array of Integer;
  Starts: TLandrixXmlXPathIntArray;
  Ordinal, Alphabetic, FromFound, IsNamespace, Keep, NameMatches: Boolean;

  procedure AddText(const N: TLandrixXmlUtf8);
  begin
    SetLength(Numbers, Length(Numbers) + 1);
    Numbers[High(Numbers)] := N;
  end;

  procedure Add(N: Integer);
  begin
    AddText(LandrixXmlStringToUtf8(IntToStr(N)));
  end;

  { Numbering the children of one parent one after the other (the usual
    case: a template per item) would count the preceding siblings anew
    for each: the last number of the instruction under a parent is kept
    and counted on from. Only where the count depends on nothing but the
    nodes: without count (the nodes with the name and kind of the node)
    and with element names (CountPlain); a pattern may read variables
    or current(). Without count the nodes of each kind and name have a
    number of their own, so an entry each. Is the entry I the one of the
    node X of the tree (an index) under Parent? }
  function IsKept(I, Parent, X: Integer): Boolean;
  var
    Last: Integer;
  begin
    Result := (FNumberKept[I].Instr = Instr) and (FNumberKept[I].Tree = T) and (FNumberKept[I].Parent = Parent);
    if Result and (Length(Instr.CountPatterns) = 0) then
    begin
      Last := FNumberKept[I].Last;
      Result := (T.Kind[Last] = T.Kind[X]) and (T.LocalNameUtf8(Last) = T.LocalNameUtf8(X)) and
        (T.NamespaceUriUtf8(Last) = T.NamespaceUriUtf8(X));
    end;
  end;

  { the entry the number of X under Parent can be counted on from (its
    node is not after X), -1 if there is none }
  function KeptNumber(Parent, X: Integer): Integer;
  var
    I: Integer;
  begin
    Result := -1;
    if (Length(Instr.CountPatterns) > 0) and not Instr.CountPlain then
      Exit;
    for I := 0 to High(FNumberKept) do
      if IsKept(I, Parent, X) then
      begin
        if FNumberKept[I].Last <= X then
          Result := I;
        Exit;
      end;
  end;

  { An entry that makes room for another is the one with the smallest sum
    of Used and Value: a high number, which costs most to count again,
    stays as many numbers longer as it is high (the cells of a table
    numbered with level="multiple" take an entry per row and must not
    push out the number of the rows) }
  procedure KeepNumber(Parent, X, Value: Integer);
  var
    I, Slot: Integer;
  begin
    if (Length(Instr.CountPatterns) > 0) and not Instr.CountPlain then
      Exit;
    Slot := -1;
    for I := 0 to High(FNumberKept) do
      if IsKept(I, Parent, X) then
        Slot := I;
    if Slot < 0 then
    begin
      Slot := 0;
      for I := 1 to High(FNumberKept) do
        if FNumberKept[I].Used + FNumberKept[I].Value < FNumberKept[Slot].Used + FNumberKept[Slot].Value then
          Slot := I;
    end;
    Inc(FNumberClock);
    FNumberKept[Slot].Used := FNumberClock;
    FNumberKept[Slot].Instr := Instr;
    FNumberKept[Slot].Tree := T;
    FNumberKept[Slot].Parent := Parent;
    FNumberKept[Slot].Last := X;
    FNumberKept[Slot].Value := Value;
  end;

  { whether the instruction counts nothing but elements by their names
    (see IsKept) for the node X }
  function CountsNames(X: Integer): Boolean;
  begin
    Result := Instr.CountPlain or (Length(Instr.CountPatterns) = 0) and (T.Kind[X] = xnkElement);
  end;

  { whether the node K is counted where CountsNames; LastName and
    LastMatches: the name looked at last (-1 for none) and its result }
  function CountedName(K: Integer; var LastName: Integer; var LastMatches: Boolean): Boolean;
  begin
    if T.Kind[K] <> xnkElement then
      Result := False
    else if T.Parent[K] < 0 then
      Result := NumberMatches(Instr, True, K + B, Node)
    else
    begin
      if T.ExpandedName[K] <> LastName then
      begin
        LastMatches := NumberMatches(Instr, True, K + B, Node);
        LastName := T.ExpandedName[K];
      end;
      Result := LastMatches;
    end;
  end;

  { level="any" for the node X (CountsNames) from the index of the
    instruction, -1 without one. It is made when a node comes that is
    before the last one: counting from the start each time would take
    quadratic time for a sorted list }
  function IndexedNumber(X: Integer): Integer;
  var
    I, K, Name, LastName, Lo, Hi, Mid: Integer;
    LastMatches, Before: Boolean;
  begin
    Result := -1;
    Name := -1;
    if not Instr.CountPlain then
      Name := T.ExpandedName[X];
    K := -1;
    for I := 0 to High(FNumberIndexes) do
      if (FNumberIndexes[I].Instr = Instr) and (FNumberIndexes[I].Tree = T) and (FNumberIndexes[I].Name = Name) then
        K := I;
    if K < 0 then
    begin
      Before := False;
      for I := 0 to High(FNumberKept) do
        if IsKept(I, NumberAnyLevel, X) and (FNumberKept[I].Last > X) then
          Before := True;
      if not Before then
        Exit;
      K := FNumberIndexNext;
      FNumberIndexNext := (K + 1) mod Length(FNumberIndexes);
      FNumberIndexes[K].Instr := nil;
      FNumberIndexes[K].Tree := T;
      FNumberIndexes[K].Name := Name;
      FNumberIndexes[K].Nodes := nil;
      FNumberIndexes[K].Count := 0;
      LastName := -1;
      LastMatches := False;
      for I := 0 to T.Count - 1 do
        if CountedName(I, LastName, LastMatches) then
        begin
          if FNumberIndexes[K].Count = Length(FNumberIndexes[K].Nodes) then
            SetLength(FNumberIndexes[K].Nodes, 2 * FNumberIndexes[K].Count + 16);
          FNumberIndexes[K].Nodes[FNumberIndexes[K].Count] := I;
          Inc(FNumberIndexes[K].Count);
        end;
      FNumberIndexes[K].Instr := Instr;
    end;
    { how many of them are not after X }
    Lo := 0;
    Hi := FNumberIndexes[K].Count;
    while Lo < Hi do
    begin
      Mid := (Lo + Hi) div 2;
      if FNumberIndexes[K].Nodes[Mid] <= X then
        Lo := Mid + 1
      else
        Hi := Mid;
    end;
    Result := Lo;
  end;

  { the parent of the node X, -1 if it has none }
  function ParentNumber(X: Integer): Integer;
  begin
    if IsNamespace and (X = Node) then
      Result := FEvaluator.NamespaceParent(X)
    else
    begin
      Result := T.Parent[X - B];
      if Result >= 0 then
        Inc(Result, B);
    end;
  end;

  { 1 + the preceding siblings of N that match the count pattern }
  function SiblingNumber(N: Integer): Integer;
  var
    P, X, Kept, Name, LastName: Integer;
    ByName, LastMatches: Boolean;
  begin
    Result := 1;
    if IsNamespace and (N = Node) then
      Exit;
    if T.Kind[N - B] = xnkAttribute then
      Exit;
    P := T.Parent[N - B];
    if P < 0 then
      Exit;
    X := T.FirstChild(P);
    Kept := KeptNumber(P, N - B);
    if Kept >= 0 then
    begin
      Result := FNumberKept[Kept].Value;
      X := FNumberKept[Kept].Last;
    end;
    { where only the kind and the name of a node count (see IsKept),
      elements with the name of the one before are not looked at again }
    ByName := (Length(Instr.CountPatterns) = 0) or Instr.CountPlain;
    LastName := -1;
    LastMatches := False;
    while (X >= 0) and (X <> N - B) do
    begin
      if ByName and (T.Kind[X] = xnkElement) then
      begin
        Name := T.ExpandedName[X];
        if Name <> LastName then
        begin
          LastMatches := NumberMatches(Instr, True, X + B, Node);
          LastName := Name;
        end;
        if LastMatches then
          Inc(Result);
      end
      else if NumberMatches(Instr, True, X + B, Node) then
        Inc(Result);
      X := T.NextSibling[X];
    end;
    KeepNumber(P, N - B, Result);
  end;

  { XSLT 4.0: whether the selected node is a JNode; S: what select gives, or
    the context item if that is no node }
  function JNodeSelected: Boolean;
  begin
    if Instr.Select <> nil then
      S := Eval(Instr, Instr.Select, Focus)
    else
      S := Focus.Item;
    Result := (S.Count = 1) and (S.Items[0].Kind = xikJNode);
  end;

  function Selected(var Expr: TLandrixXmlXPathExpression; const Text: string;
    const It: TLandrixXmlXPathItem): TLandrixXmlXPathSequence;
  var
    Context: TLandrixXmlXPathStaticContext;
  begin
    if Expr = nil then
    begin
      Context := TLandrixXmlXPathStaticContext.Create;
      try
        Context.Profile := xppXPath40;
        Expr := TLandrixXmlXPathExpression.Create(LandrixXmlStringToUtf8(Text), Context);
      finally
        Context.Free;
      end;
    end;
    Result := FEvaluator.EvaluateInFocus(Expr, ItemFocus(It, 1, 1));
  end;

  { whether the JNode It matches count or from; without count every JNode
    does, as they are of one kind and have no name }
  function JNodeMatches(Count: Boolean; const It: TLandrixXmlXPathItem): Boolean;
  var
    K: Integer;
  begin
    Result := Count and (Length(Instr.CountPatterns) = 0);
    FEvaluator.CurrentNode := -1;
    FCurrent := SingleItem(It);
    if Count then
    begin
      for K := 0 to Integer(Length(Instr.CountPatterns)) - 1 do
        Result := Result or FocusMatches(Instr.CountPatterns[K], ItemFocus(It, 1, 1),
          Instr.CountRelative[K]);
    end
    else
      for K := 0 to Integer(Length(Instr.FromPatterns)) - 1 do
        Result := Result or FocusMatches(Instr.FromPatterns[K], ItemFocus(It, 1, 1),
          Instr.FromRelative[K]);
  end;

  { the numbers of the JNode S (XSLT 4.0 12.3) }
  procedure NumberJNode;
  var
    Nodes, Before: TLandrixXmlXPathSequence;
    Found: array of Integer;
    L, M, Value: Integer;
  begin
    Found := nil;
    if Instr.NumberLevel <= 1 then
    begin
      Nodes := Selected(FJNodeAncestors, 'ancestor-or-self::node()', S.Items[0]);
      for L := Nodes.Count - 1 downto 0 do
      begin
        if JNodeMatches(True, Nodes.Items[L]) then
        begin
          Before := Selected(FJNodeSiblings, 'preceding-sibling::node()', Nodes.Items[L]);
          Value := 1;
          for M := 0 to Before.Count - 1 do
            if JNodeMatches(True, Before.Items[M]) then
              Inc(Value);
          SetLength(Found, Length(Found) + 1);
          Found[High(Found)] := Value;
          if Instr.NumberLevel = 0 then
            Break;
        end;
        if JNodeMatches(False, Nodes.Items[L]) then
          Break;
      end;
      for L := Integer(High(Found)) downto 0 do
        Add(Found[L]);
      Exit;
    end;
    Nodes := Selected(FJNodeBefore, 'preceding::node() | ancestor-or-self::node()', S.Items[0]);
    Value := 0;
    for L := 0 to Nodes.Count - 1 do
    begin
      if JNodeMatches(False, Nodes.Items[L]) then
        Value := 0;
      if JNodeMatches(True, Nodes.Items[L]) then
        Inc(Value);
    end;
    if Value > 0 then
      Add(Value);
  end;

begin
  Numbers := nil;
  Chain := nil;
  Starts := nil;
  { lang, ordinal and letter-value first (Saxon: a bad lang before an
    empty select). Saxon HE numbers in English whatever the language;
    any ordinal value but the empty string is an ordinal. }
  if (Instr.NumberLang <> nil) and not XPathIsLanguage(Trim8(EvalAvt(Instr, Instr.NumberLang, Focus))) then
    Fail(Instr, 'XTDE0030', 'xsl:number: lang must be a language code');
  Ordinal := False;
  if Instr.NumberOrdinal <> nil then
  begin
    V := EvalAvt(Instr, Instr.NumberOrdinal, Focus);
    { XSLT 4.0 12.4: no, false and 0 are cardinal numbers }
    if FC.Xslt40 then
      V := Trim8(V);
    Ordinal := (V <> '') and not (FC.Xslt40 and ((V = 'no') or (V = 'false') or (V = '0')));
  end;
  Alphabetic := False;
  if Instr.LetterValue <> nil then
  begin
    V := EvalAvt(Instr, Instr.LetterValue, Focus);
    if (V <> 'alphabetic') and (V <> 'traditional') then
      Fail(Instr, 'XTDE0030', 'xsl:number: letter-value must be alphabetic or traditional');
    Alphabetic := V = 'alphabetic';
  end;
  if FC.Xslt40 and (Instr.NumberValue = nil) and JNodeSelected then
    NumberJNode
  else if Instr.NumberValue <> nil then
  begin
    { atomized first: an array gives its members }
    S := FEvaluator.DataOf(Eval(Instr, Instr.NumberValue, Focus));
    { backwards compatible mode: the first item, NaN for none }
    if Instr.Backwards then
    begin
      S := FirstOf(S);
      if S.Count = 0 then
        S := LandrixXmlXPathStringItem('NaN');
    end;
    for I := 0 to Integer(S.Count) - 1 do
    begin
      { the number rounded, -1 for NaN, a negative number and infinity:
        formatted as NaN in backwards compatible mode, as Saxon }
      V := FEvaluator.ItemString(FEvaluator.EvaluateInFocus(FRoundExpr, ItemFocus(S.Items[I], 1, 1)).Items[0]);
      if V <> '-1' then
        AddText(XPathIntegralDigits(V))
      else if Instr.Backwards then
        AddText('NaN')
      else
        Fail(Instr, 'XTDE0980', 'xsl:number: ' + LandrixXmlUtf8ToString(FEvaluator.ItemString(S.Items[I])) +
          ' is no number from 0 on');
    end;
  end
  else
  begin
    if Instr.Select <> nil then
    begin
      { XSLT 4.0: evaluated by JNodeSelected }
      if not FC.Xslt40 then
        S := Eval(Instr, Instr.Select, Focus);
      if (S.Count <> 1) or (S.Items[0].Kind <> xikNode) then
        Fail(Instr, 'XTTE1000', 'xsl:number: select must give one node');
      Node := S.Items[0].Node;
    end
    else
    begin
      if Focus.Node < 0 then
        Fail(Instr, 'XTTE0990', 'xsl:number: the context item is no node');
      Node := Focus.Node;
    end;
    { T: the tree of the node (of the parent of a namespace node) }
    IsNamespace := Node >= LandrixXmlXPathNamespaceBase;
    T := nil;
    B := 0;
    Top := TreeNode(Node);
    if Top >= 0 then
      T := FEvaluator.TreeOfNode(Top, B);
    case Instr.NumberLevel of
      0, 1:
        begin
          { the ancestors-or-self that match count, up to one that matches from }
          A := Node;
          while A >= 0 do
          begin
            if NumberMatches(Instr, True, A, Node) then
            begin
              SetLength(Chain, Length(Chain) + 1);
              Chain[High(Chain)] := A;
              if Instr.NumberLevel = 0 then
                Break;
            end;
            if (Length(Instr.FromPatterns) > 0) and NumberMatches(Instr, False, A, Node) then
              Break;
            A := ParentNumber(A);
          end;
          { level="single" with count and from (Saxon): the counted node
            needs an ancestor-or-self that matches from, the root is no
            fallback (without count it is, as in the specification) }
          if (Instr.NumberLevel = 0) and (Length(Instr.FromPatterns) > 0) and
            (Length(Instr.CountPatterns) > 0) and (Length(Chain) > 0) then
          begin
            FromFound := False;
            A := Chain[0];
            while (A >= 0) and not FromFound do
            begin
              FromFound := NumberMatches(Instr, False, A, Node);
              A := ParentNumber(A);
            end;
            if not FromFound then
              Chain := nil;
          end;
          for I := Integer(High(Chain)) downto 0 do
            Add(SiblingNumber(Chain[I]));
        end;
    else
      begin
        { the nodes before Node (not attributes or namespace nodes) and its
          ancestors-or-self that match count, after the last one that
          matches from }
        C := 0;
        A := 0;
        { counted on from the last node of this instruction, as for the
          siblings above: without from, and not for an attribute or
          namespace node (the only one that is counted is the node itself) }
        I := -1;
        Keep := (Length(Instr.FromPatterns) = 0) and not IsNamespace;
        if Keep and (T.Kind[Node - B] = xnkAttribute) then
          Keep := False;
        if Keep then
          I := KeptNumber(NumberAnyLevel, Node - B);
        if I >= 0 then
        begin
          C := FNumberKept[I].Value;
          A := FNumberKept[I].Last + 1;
        end;
        if Keep and CountsNames(Node - B) then
        begin
          I := IndexedNumber(Node - B);
          if I >= 0 then
            C := I
          else
          begin
            Name := -1;
            NameMatches := False;
            for K := A to Top - B do
              if CountedName(K, Name, NameMatches) then
                Inc(C);
          end;
          A := Top - B + 1;
        end;
        for K := A to Top - B do
        begin
          if (T.Kind[K] = xnkAttribute) and (K <> Top - B) then
            Continue;
          if (Length(Instr.FromPatterns) > 0) and NumberMatches(Instr, False, K + B, Node) then
            C := 0;
          if NumberMatches(Instr, True, K + B, Node) then
            Inc(C);
        end;
        if IsNamespace then
        begin
          if (Length(Instr.FromPatterns) > 0) and NumberMatches(Instr, False, Node, Node) then
            C := 0;
          if NumberMatches(Instr, True, Node, Node) then
            Inc(C);
        end;
        if Keep then
          KeepNumber(NumberAnyLevel, Node - B, C);
        if C > 0 then
          Add(C);
      end;
    end;
  end;
  { start-at (XSLT 3.0 12.1): the numbers, those of value too, start at
    its integers instead of 1, the last one for the further numbers; NaN
    stays }
  if Instr.StartAt <> nil then
  begin
    V := EvalAvt(Instr, Instr.StartAt, Focus);
    case XsltParseStartAt(V, Starts) of
      1: Fail(Instr, 'XTDE0030', 'xsl:number: start-at must be integers separated by white space: "' +
        LandrixXmlUtf8ToString(V) + '"');
      2: raise ELandrixXmlXsltError.CreateXslt(xecUnsupported, 'FOER0000', 'xsl:number: a start-at integer ' +
        'beyond 32 bits is not supported', Instr.Module, Instr.Line, Instr.Column);
    end;
    for I := 0 to Integer(High(Numbers)) do
      if Numbers[I] <> 'NaN' then
      begin
        if I < Length(Starts) then
          Big := Starts[I]
        else
          Big := Starts[High(Starts)];
        if Big <> 1 then
          Numbers[I] := LandrixXmlFormatDecimal(LandrixXmlDecimalAdd(LandrixXmlParseDecimalInteger(Numbers[I]),
            LandrixXmlDecimalFromInt64(Big - 1)));
      end;
  end;
  GroupSep := '';
  GroupSize := 0;
  if (Instr.GroupingSeparator <> nil) and (Instr.GroupingSize <> nil) then
  begin
    GroupSep := EvalAvt(Instr, Instr.GroupingSeparator, Focus);
    { an integer, a sign allowed; 0 or less: no grouping (as Saxon) }
    V := EvalAvt(Instr, Instr.GroupingSize, Focus);
    A := 1;
    if (V <> '') and ((V[1] = '-') or (V[1] = '+')) then
      A := 2;
    if A > Length(V) then
      Fail(Instr, 'XTDE0030', 'xsl:number: grouping-size must be an integer');
    { in the range of a 32-bit integer (Saxon: XTDE0030 beyond it) }
    Big := 0;
    for I := A to Length(V) do
      if not (V[I] in ['0'..'9']) then
        Fail(Instr, 'XTDE0030', 'xsl:number: grouping-size must be an integer')
      else if Big <= 2147483648 then
        Big := Big * 10 + Ord(V[I]) - Ord('0');
    if (Big > 2147483648) or ((Big = 2147483648) and (V[1] <> '-')) then
      Fail(Instr, 'XTDE0030', 'xsl:number: grouping-size must be an integer');
    GroupSize := 0;
    if (A = 1) or (V[1] = '+') then
      GroupSize := Integer(Big);
  end;
  R.Characters(FormatNumbers(Numbers, EvalAvt(Instr, Instr.FormatAvt, Focus), GroupSep, GroupSize, Ordinal,
    Alphabetic));
end;

{ The rest of Content, then Content freed. Read in blocks until Read
  gives 0, without Size or Seek (a resolver stream may read forward
  only); a negative Read is an error; more than MaxInt bytes raise
  xecLimit instead of being cut. }
function ReadAndFree(Content: TStream): TLandrixXmlUtf8;
var
  Len, N, Size: Integer;
begin
  Result := '';
  try
    Size := 65536;
    SetLength(Result, Size);
    Len := 0;
    repeat
      if Len = Size then
      begin
        if Size = MaxInt then
          raise ELandrixXmlXsltError.CreateXslt(xecLimit, 'FOER0000', 'unparsed-text(): the resource is too large',
            '', 0, 0);
        if Size > MaxInt div 2 then
          Size := MaxInt
        else
          Size := 2 * Size;
        SetLength(Result, Size);
      end;
      N := Integer(Content.Read(PAnsiChar(Result)[Len], Size - Len));
      if N < 0 then
        raise EReadError.Create('unparsed-text(): the resource cannot be read');
      Inc(Len, N);
    until N = 0;
    SetLength(Result, Len);
  finally
    Content.Free;
  end;
end;

{ the lines of Text (separated by CR LF, CR or LF; a separator at the
  end ends the last line), as unparsed-text-lines() gives them }
function TextLines(const Text: TLandrixXmlUtf8): TLandrixXmlXPathSequence;
var
  I, Start, Len: Integer;
  L: Int64;
begin
  Result := LandrixXmlXPathEmpty;
  { byte indexes plus one must not overflow }
  L := Length(Text);
  if L >= MaxInt then
    raise ELandrixXmlXsltError.CreateXslt(xecLimit, 'FOER0000', 'unparsed-text-lines(): a text of 2 GB or more', '',
      0, 0);
  Len := Integer(L);
  I := 1;
  Start := 1;
  while I <= Len do
    if (Text[I] = #13) or (Text[I] = #10) then
    begin
      LandrixXmlXPathAppend(Result, LandrixXmlXPathStringItem(Copy(Text, Start, I - Start)).Items[0]);
      if (Text[I] = #13) and (I < Len) and (Text[I + 1] = #10) then
        Inc(I);
      Inc(I);
      Start := I;
    end
    else
      Inc(I);
  if Start <= Len then
    LandrixXmlXPathAppend(Result, LandrixXmlXPathStringItem(Copy(Text, Start, Len - Start + 1)).Items[0]);
end;

{ The bytes of the text resource Href (relative to Base), read once per
  call and per URI as documents are (see CallKey), so that the text
  functions are stable; False if there is none or its stream fails
  (limit errors pass). The bytes are kept for the run, not the decoded
  text, as the decoding depends on the encoding of the call and on
  json-doc(). }
function TRun.TextResource(const Href, Base: TLandrixXmlUtf8; out Raw: TLandrixXmlUtf8): Boolean;
var
  Uri: TLandrixXmlUtf8;
  Call: string;
  Content: TStream;
  Entry: TCachedResource;
begin
  Raw := '';
  Call := CallKey(Href, Base);
  Entry := Cached(FTextUris, Call);
  if Entry = nil then
  begin
    if not OpenResource(xrkText, Base, Href, Uri, Content) then
      Content := nil
    else if Uri <> '' then
      Entry := Cached(FTextUris, UriKey(Uri));
    if Entry <> nil then
      Content.Free
    else
    begin
      Entry := TCachedResource.Create;
      FCached.Add(Entry);
      if Content <> nil then
      begin
        try
          Entry.Raw := ReadAndFree(Content);
          Entry.Found := True;
        except
          on EStreamError do
            Entry.Raw := '';
          on EInOutError do
            Entry.Raw := '';
        end;
        if Entry.Found and (Uri <> '') then
          Cache(FTextUris, UriKey(Uri), Entry);
      end;
    end;
    Cache(FTextUris, Call, Entry);
  end;
  Raw := Entry.Raw;
  Result := Entry.Found;
end;

{ unparsed-text(), unparsed-text-lines(), unparsed-text-available() and
  json-doc(): a text resource through the resolver (xrkText), relative to
  the module, decoded as the XPath evaluator decodes its text resources
  (LandrixXmlXPathDecodeText); json-doc() then parses it as parse-json()
  does }
function TRun.UnparsedText(Kind: Integer; const Base: TLandrixXmlUtf8;
  const HrefArg, OtherArg: TLandrixXmlXPathSequence): TLandrixXmlXPathSequence;
var
  Href, Encoding, Raw, Text: TLandrixXmlUtf8;
  Available, Given, Json: Boolean;
  Error, Name: string;
  Ctx: TLandrixXmlXPathStaticContext;
  Pair: TLandrixXmlXPathItem;
begin
  Result := LandrixXmlXPathEmpty;
  Available := (Kind = XfnUnparsedTextAvailable1) or (Kind = XfnUnparsedTextAvailable2);
  Json := (Kind = XfnJsonDoc1) or (Kind = XfnJsonDoc2);
  if Json then
    Name := 'json-doc()'
  else if (Kind = XfnUnparsedTextLines1) or (Kind = XfnUnparsedTextLines2) then
    Name := 'unparsed-text-lines()'
  else if Available then
    Name := 'unparsed-text-available()'
  else
    Name := 'unparsed-text()';
  { the encoding is one string (also when the URI is empty) }
  Given := (Kind = XfnUnparsedText2) or (Kind = XfnUnparsedTextAvailable2) or (Kind = XfnUnparsedTextLines2);
  Encoding := '';
  if Given and not FC.Xslt40 then
    Encoding := FEvaluator.ItemString(FEvaluator.ConvertSequence(OtherArg, FStringType, Name).Items[0]);
  if HrefArg.Count = 0 then
  begin
    if Available then
      Result := FEvaluator.EvaluateInFocus(FFalse, NoFocus);
    Exit;
  end;
  Href := FEvaluator.ItemString(FEvaluator.ConvertSequence(HrefArg, FStringType, Name).Items[0]);
  Error := '';
  Raw := '';
  { a fragment or a character not allowed in a URI: no resource; nor one
    whose stream fails (limit errors pass); read once per URI and run }
  if not LandrixXmlXPathTextUriOk(Href) or not TextResource(Href, Base, Raw) then
    Error := 'FOUT1170';
  Text := '';
  if (Error = '') and Given and FC.Xslt40 then
    Error := FEvaluator.DecodeText40(Raw, OtherArg, Kind = XfnUnparsedTextLines2, Available, Name, Text)
  else if Error = '' then
    Error := LandrixXmlXPathDecodeText(Raw, Encoding, Given, Json, Text, Available);
  Raw := '';
  if Available then
  begin
    if Error <> '' then
      Result := FEvaluator.EvaluateInFocus(FFalse, NoFocus)
    else
      Result := FEvaluator.EvaluateInFocus(FTrue, NoFocus);
  end
  else if Error = 'FOUT1170' then
    raise ELandrixXmlXPathError.CreateXPath('FOUT1170', Name + ': ' + LandrixXmlUtf8ToString(Href) +
      ' is not available')
  else if Error = 'FOUT1200' then
    raise ELandrixXmlXPathError.CreateXPath(Error, Name + ': ' + LandrixXmlUtf8ToString(Href) +
      ' is not text in the encoding found')
  else if Error <> '' then
    raise ELandrixXmlXPathError.CreateXPath(Error, Name + ': ' + LandrixXmlUtf8ToString(Href) +
      ' is not text of XML characters in its encoding')
  else if Json then
  begin
    { parse-json() of the Saxon profile on the text (and the options) }
    if FJsonExprs[0] = nil then
    begin
      Ctx := TLandrixXmlXPathStaticContext.Create;
      try
        Ctx.Profile := XsltProfile[FC.Xslt40];
        FJsonExprs[0] := TLandrixXmlXPathExpression.Create('parse-json(.)', Ctx);
        FJsonExprs[1] := TLandrixXmlXPathExpression.Create('parse-json(?1, ?2)', Ctx);
      finally
        Ctx.Free;
      end;
    end;
    if Kind = XfnJsonDoc1 then
      Result := FEvaluator.EvaluateInFocus(FJsonExprs[0], ItemFocus(LandrixXmlXPathStringItem(Text).Items[0], 1, 1))
    else
    begin
      Pair := LandrixXmlXPathMakeArray([LandrixXmlXPathStringItem(Text), OtherArg], FEvaluator);
      Result := FEvaluator.EvaluateInFocus(FJsonExprs[1], ItemFocus(Pair, 1, 1));
    end;
  end
  else if (Kind = XfnUnparsedTextLines1) or (Kind = XfnUnparsedTextLines2) then
    Result := TextLines(Text)
  else
    Result := LandrixXmlXPathStringItem(Text);
end;

{ format-number(value, picture[, name or options]): the value as a function argument
  of type xs:numeric? (an untyped value or node as xs:double, the empty
  sequence as NaN), the decimal format by name (FODF1280) }
function TRun.FormatNumber(const Args: array of TLandrixXmlXPathSequence): TLandrixXmlXPathSequence;
var
  Value, Picture, Name, Uri, Local: TLandrixXmlUtf8;
  It: TLandrixXmlXPathItem;
  S: TLandrixXmlXPathSequence;
  Scale: Integer;
  Scaled: Boolean;
  DecFormat, Own: TXPathDecimalFormat;
  Options: TLandrixXmlXPathSequence;
begin
  Options := LandrixXmlXPathEmpty;
  Own := nil;
  Picture := FEvaluator.ItemString(FEvaluator.ConvertSequence(Args[1], FStringType, 'format-number()').Items[0]);
  { the name xs:string?: the empty sequence is the unnamed format, an
    empty name is no name (FODF1280; both as Saxon) }
  Name := '';
  if High(Args) >= 2 then
  begin
    S := Args[2];
    { XSLT 4.0: a map with options, an xs:QName }
    if FC.Xslt40 and (S.Count = 1) and (S.Items[0].Kind = xikMap) then
    begin
      Options := S;
      S := FEvaluator.NumberFormat40(Options.Items[0], nil, 'format-number()');
    end;
    if not FC.Xslt40 or (S.Count <> 1) or (S.Items[0].Kind <> xikQName) then
      S := FEvaluator.ConvertSequence(S, FOptionalStringType, 'format-number()');
    if S.Count > 0 then
    begin
      { a QName, its prefix bound by the calling expression, or an EQName }
      XsltNameArgument(FEvaluator, S, 'FODF1280', 'format-number()', '', Uri, Local);
      Name := XsltClarkOf(Uri, Local);
    end;
  end;
  DecFormat := CallerPart(FEvaluator).FindDecimalFormat(Name);
  if DecFormat = nil then
    raise ELandrixXmlXPathError.CreateXPath('FODF1280', 'format-number(): there is no decimal format ' +
      LandrixXmlUtf8ToString(Name));
  if Args[0].Count = 0 then
    Value := 'NaN'
  else
  begin
    if Args[0].Count > 1 then
      raise ELandrixXmlXPathError.CreateXPath('XPTY0004', 'format-number(): the value must be one number');
    It := Args[0].Items[0];
    case It.Kind of
      xikInteger, xikDecimal, xikDouble, xikNonPositiveInteger, xikNegativeInteger, xikLong, xikInt,
      xikShort, xikByte, xikNonNegativeInteger, xikUnsignedLong, xikUnsignedInt, xikUnsignedShort,
      xikUnsignedByte, xikPositiveInteger:
        Value := FEvaluator.ItemString(It);
      xikFloat, xikUntypedAtomic, xikNode:
        { a float widened to xs:double, an untyped value cast }
        begin
          It := FEvaluator.EvaluateInFocus(FDoubleExpr, ItemFocus(It, 1, 1)).Items[0];
          Value := FEvaluator.ItemString(It);
        end;
    else
      raise ELandrixXmlXPathError.CreateXPath('XPTY0004', 'format-number(): the value must be a number');
    end;
  end;
  try
    if Options.Count > 0 then
    begin
      Own := TXPathDecimalFormat.Create;
      Own.Assign(DecFormat);
      DecFormat := Own;
      FEvaluator.NumberFormat40(Options.Items[0], Own, 'format-number()');
    end;
    { a double in a picture with percent or per mille: multiplied as a
      double (Saxon: 0.545 is 55%), a float as a float (0.165 is 16%) }
    Scaled := False;
    if (Args[0].Count > 0) and (Args[0].Items[0].Kind = xikFloat) then
      It := Args[0].Items[0];
    if (Args[0].Count > 0) and (It.Kind in [xikDouble, xikFloat]) then
    begin
      Scale := XPathPictureScale(Picture, DecFormat,
        (Value <> '') and (Value[1] = '-'));
      if Scale > 1 then
      begin
        if Scale = 100 then
          It := FEvaluator.EvaluateInFocus(FTimes100Expr, ItemFocus(It, 1, 1)).Items[0]
        else
          It := FEvaluator.EvaluateInFocus(FTimes1000Expr, ItemFocus(It, 1, 1)).Items[0];
        if It.Kind = xikFloat then
          It := FEvaluator.EvaluateInFocus(FDoubleExpr, ItemFocus(It, 1, 1)).Items[0];
        Value := FEvaluator.ItemString(It);
        Scaled := True;
      end;
    end;
    Result := LandrixXmlXPathStringItem(XPathFormatNumber(Value, Picture, DecFormat, Scaled));
  finally
    Own.Free;
  end;
end;

{ 's' and the string value of It as Coll compares it }
function TRun.StringKey(const It: TLandrixXmlXPathItem; Coll: TLandrixXmlXPathCollation): TLandrixXmlUtf8;
begin
  Result := 's' + LandrixXmlXPathFoldCase(FEvaluator.ItemString(It), Coll);
end;

{ The value an atomic item (or a node: its string value) is compared by
  in grouping and key(): strings and untyped values as strings, numbers
  as xs:double (NaN equal to NaN; grouping tells integers and decimals
  apart by ExactNumber), durations of all three types alike, other types
  by their type and value. Coll: the strings as
  the collation compares them. }
function TRun.AtomKey(const It: TLandrixXmlXPathItem; Coll: TLandrixXmlXPathCollation): TLandrixXmlUtf8;
var
  Kind: TLandrixXmlXPathItemKind;
begin
  case It.Kind of
    xikNode, xikUntypedAtomic, xikString, xikAnyUri, xikNormalizedString, xikToken, xikLanguage, xikNMTOKEN,
    xikName, xikNCName, xikID, xikIDREF, xikENTITY:
      Result := StringKey(It, Coll);
    xikInteger, xikDecimal, xikDouble, xikFloat, xikNonPositiveInteger, xikNegativeInteger, xikLong, xikInt,
    xikShort, xikByte, xikNonNegativeInteger, xikUnsignedLong, xikUnsignedInt, xikUnsignedShort,
    xikUnsignedByte, xikPositiveInteger:
      begin
        { XSLT 4.0: by the exact value, also with an xs:double }
        if FC.Xslt40 then
        begin
          Result := 'n' + FEvaluator.ExactNumberKey(It);
          Exit;
        end;
        Result := 'n' + FEvaluator.ItemString(FEvaluator.EvaluateInFocus(FNumberExpr, ItemFocus(It, 1, 1)).Items[0]);
        if Result = 'n-0' then
          Result := 'n0';
      end;
    xikDuration, xikYearMonthDuration, xikDayTimeDuration:
      begin
        { equal across the types (P12M and P1Y, PT24H and P1D, the zero
          durations) }
        Result := 'u' + FEvaluator.ItemString(It);
        if Result = 'uP0M' then
          Result := 'uPT0S';
      end;
    xikBoolean:
      Result := 'b' + FEvaluator.ItemString(It);
    xikQName, xikDate, xikDateTime, xikDateTimeStamp, xikTime, xikGYearMonth .. xikGMonth:
      begin
        Kind := It.Kind;
        if Kind = xikDateTimeStamp then
          Kind := xikDateTime;
        Result := 'o' + LandrixXmlStringToUtf8(IntToStr(Ord(Kind))) + ':' +
          FEvaluator.ItemString(FEvaluator.EvaluateInFocus(FKeyNormExpr, ItemFocus(It, 1, 1)).Items[0]);
      end;
  else
    if FC.Xslt40 and (It.Kind = xikHexBinary) then
    begin
      { XSLT 4.0: equal to the xs:base64Binary of the same bytes }
      if FBase64Expr = nil then
        FBase64Expr := TLandrixXmlXPathExpression.Create('xs:base64Binary(.)', nil);
      Result := 'o' + LandrixXmlStringToUtf8(IntToStr(Ord(xikBase64Binary))) + ':' +
        FEvaluator.ItemString(FEvaluator.EvaluateInFocus(FBase64Expr, ItemFocus(It, 1, 1)).Items[0]);
    end
    else
      Result := 'o' + LandrixXmlStringToUtf8(IntToStr(Ord(It.Kind))) + ':' + FEvaluator.ItemString(It);
  end;
end;

{ AtomKey for xsl:key and key(): in XSLT 4.0 (atomic-equal) a date or time
  with a time zone is equal to none without one }
function TRun.KeyAtom(const It: TLandrixXmlXPathItem; Coll: TLandrixXmlXPathCollation): TLandrixXmlUtf8;
var
  N: Integer;
  Text: TLandrixXmlUtf8;
begin
  Result := AtomKey(It, Coll);
  if FC.Xslt40 and (It.Kind in [xikDate, xikDateTime, xikDateTimeStamp, xikTime, xikGYearMonth .. xikGMonth]) then
  begin
    Text := FEvaluator.ItemString(It);
    N := Length(Text);
    if (Text[N] = 'Z') or ((N > 6) and (Text[N - 2] = ':') and (Text[N - 5] in ['+', '-'])) then
      Result := Result + ' zone';
  end;
end;

{ the number It as an xs:float, '' for another type }
function TRun.FloatKey(const It: TLandrixXmlXPathItem): TLandrixXmlUtf8;
begin
  Result := '';
  if not (It.Kind in [xikInteger, xikDecimal, xikDouble, xikFloat, xikNonPositiveInteger .. xikPositiveInteger]) then
    Exit;
  if FFloatExpr = nil then
    FFloatExpr := TLandrixXmlXPathExpression.Create('xs:float(.)', nil);
  Result := 'n' + FEvaluator.ItemString(FEvaluator.EvaluateInFocus(FFloatExpr, ItemFocus(It, 1, 1)).Items[0]);
  if Result = 'n-0' then
    Result := 'n0';
end;

{ Whether the exact value S (ExactNumber) of an integer or decimal has
  more significant digits than an xs:double is sure to keep }
function LongNumber(const S: TLandrixXmlUtf8): Boolean;
var
  I, Digits, Zeros: Integer;
begin
  Digits := 0;
  Zeros := 0;
  for I := 1 to Length(S) do
    case S[I] of
      '0':
        if Digits > 0 then
          Inc(Zeros);
      '1'..'9':
        begin
          Digits := Digits + Zeros + 1;
          Zeros := 0;
        end;
    else
      { sign, decimal point }
    end;
  Result := Digits > 15;
end;

{ The type an untyped value of key() is cast to when the index of the key
  holds a value of this kind: xs:decimal for the integers and decimals,
  xs:duration for the durations, the type itself for the other numbers,
  xs:boolean, the dates and times, the binary types and xs:anyURI; xikNone
  for the strings (compared as they are) and xs:QName (no cast) }
function KeyCastKind(Kind: TLandrixXmlXPathItemKind): TLandrixXmlXPathItemKind;
begin
  case Kind of
    xikInteger, xikDecimal, xikNonPositiveInteger, xikNegativeInteger, xikLong, xikInt, xikShort, xikByte,
    xikNonNegativeInteger, xikUnsignedLong, xikUnsignedInt, xikUnsignedShort, xikUnsignedByte,
    xikPositiveInteger:
      Result := xikDecimal;
    xikDuration, xikYearMonthDuration, xikDayTimeDuration:
      Result := xikDuration;
    xikDouble, xikFloat, xikBoolean, xikAnyUri, xikDate, xikDateTime, xikTime, xikGYearMonth .. xikGMonth,
    xikHexBinary, xikBase64Binary:
      Result := Kind;
    xikDateTimeStamp:
      Result := xikDateTime;
  else
    Result := xikNone;
  end;
end;

{ The value a composite key (xsl:key and xsl:for-each-group with
  composite="yes", XSLT 3.0) is compared by: the AtomKey of every item
  of the atomized sequence Values, each with its length before it, so
  that two sequences have the same value only item by item. A composite
  key is not processed in backwards compatible mode (XSLT 3.0 section
  20.2.2). HasNaN: one of the items is NaN. Exact: a long integer or
  decimal (LongNumber) by its exact value (xsl:key; grouping compares
  the exact values itself). }
function TRun.CompositeKey(const Values: TLandrixXmlXPathSequence; Exact: Boolean; Coll: TLandrixXmlXPathCollation;
  out HasNaN: Boolean): TLandrixXmlUtf8;
var
  I: Integer;
  Part: TLandrixXmlUtf8;
begin
  Result := 'c';
  HasNaN := False;
  for I := 0 to Integer(Values.Count) - 1 do
  begin
    if Exact then
      Part := KeyAtom(Values.Items[I], Coll)
    else
      Part := AtomKey(Values.Items[I], Coll);
    if Part = 'nNaN' then
      HasNaN := True;
    if Exact and (Part[1] = 'n') and LongNumber(ExactNumber(Values.Items[I])) then
      Part := 'e' + ExactNumber(Values.Items[I]);
    Result := Result + LandrixXmlStringToUtf8(IntToStr(Length(Part))) + ':' + Part;
  end;
end;

{ Grouping as Saxon: items with the same AtomKey are compared with eq
  against the key that made the group, so two integers or decimals are
  equal only when they are (an xs:double or xs:float, '' here, is equal
  to each of the same double); the canonical value of an integer or
  decimal, else '' }
function TRun.ExactNumber(const It: TLandrixXmlXPathItem): TLandrixXmlUtf8;
begin
  Result := '';
  { XSLT 4.0: AtomKey has the exact value }
  if not FC.Xslt40 then
  case It.Kind of
    xikInteger, xikDecimal, xikNonPositiveInteger, xikNegativeInteger, xikLong, xikInt, xikShort, xikByte,
    xikNonNegativeInteger, xikUnsignedLong, xikUnsignedInt, xikUnsignedShort, xikUnsignedByte,
    xikPositiveInteger:
      Result := FEvaluator.ItemString(It);
  else
    Result := '';
  end;
end;

{ An id as Saxon makes them: "d", the number of the tree, then a letter
  for the kind (e element, t text, c comment, p processing instruction)
  and the number of the node among the nodes that are no attributes; an
  attribute: its element's id, "a" and its position; a namespace node:
  its element's id, "n" and its place (tests/data/xslt/namespace-axis). }
function TRun.GenerateId(Node: Integer): TLandrixXmlUtf8;
var
  T: TLandrixXmlXPathTree;
  B, I, J, K, N, Owner: Integer;
begin
  if Node >= LandrixXmlXPathNamespaceBase then
  begin
    { without a parent: its number }
    Result := '';
    K := Node;
    if FEvaluator.NamespaceParent(Node) >= 0 then
    begin
      Result := GenerateId(FEvaluator.NamespaceParent(Node));
      K := FEvaluator.NamespacePosition(Node);
    end;
    Result := Result + 'n' + LandrixXmlStringToUtf8(IntToStr(K));
    Exit;
  end;
  T := FEvaluator.TreeOfNode(Node, B);
  N := FEvaluator.TreeNumber(Node);
  Result := 'd' + LandrixXmlStringToUtf8(IntToStr(N + 1));
  I := Node - B;
  Owner := I;
  if T.Kind[I] = xnkAttribute then
    Owner := T.Parent[I];
  { a parentless attribute is the only node of its tree, as a document }
  if (Owner < 0) or (T.Kind[Owner] = xnkDocument) then
    Exit;
  { the numbers of the nodes that are no attributes, counted once per tree }
  if N >= Length(FIdTrees) then
  begin
    SetLength(FIdTrees, 2 * N + 8);
    SetLength(FIdNumbers, 2 * N + 8);
  end;
  if (FIdTrees[N] <> T) or (Length(FIdNumbers[N]) <> T.Count) then
  begin
    FIdTrees[N] := T;
    SetLength(FIdNumbers[N], T.Count);
    K := 0;
    for J := 0 to T.Count - 1 do
    begin
      FIdNumbers[N][J] := K;
      if T.Kind[J] <> xnkAttribute then
        Inc(K);
    end;
  end;
  K := FIdNumbers[N][Owner];
  case T.Kind[Owner] of
    xnkElement: Result := Result + 'e';
    xnkText: Result := Result + 't';
    xnkComment: Result := Result + 'c';
  else
    Result := Result + 'p';
  end;
  Result := Result + LandrixXmlStringToUtf8(IntToStr(K));
  if Owner <> I then
    Result := Result + 'a' + LandrixXmlStringToUtf8(IntToStr(I - Owner));
end;

{ The index of key K in the tree whose root is Root, built on first use:
  every node that matches a declaration's pattern under each value of its
  use expression (the namespace nodes only for a declaration with a
  pattern that may match them). }
function TRun.KeyIndex(K: TXsltKey; Root: Integer): TObject;
var
  SavedMode: TXsltMode;
  Index: TKeyIndex;
  T: TLandrixXmlXPathTree;
  { the node looked at }
  Node: Integer;
  B, I, J, D, P, N, NameCount: Integer;
  Decl: TXsltKeyDecl;
  V, Names: TLandrixXmlXPathSequence;
  Value: string;
  Exact: TLandrixXmlUtf8;
  Nodes: TKeyNodes;
  SavedNode: Integer;
  SavedCurrent: TLandrixXmlXPathSequence;
  Matched, SavedRegex, SavedGroupActive, SavedMerge, Strings, HasNaN, Namespaces: Boolean;
  SavedRule: TXsltRule;
  SavedTunnel: TSuppliedArray;

  { Node under Value }
  procedure AddNode;
  var
    P: Integer;
  begin
    P := Index.Map.IndexOf(Value);
    if P >= 0 then
      Nodes := TKeyNodes(Index.Map.Objects[P])
    else
    begin
      Nodes := TKeyNodes.Create;
      Index.Map.AddObject(Value, Nodes);
      if FC.Xslt40 and not K.Composite then
        if Strings or (V.Items[J].Kind = xikUntypedAtomic) then
          Nodes.Sample := LandrixXmlXPathStringItem(FEvaluator.ItemString(V.Items[J])).Items[0]
        else
          Nodes.Sample := V.Items[J];
    end;
    Nodes.Add(Node);
  end;

begin
  SavedTunnel := nil;
  Strings := KeyStrings(K);
  for I := 0 to Integer(FKeyIndexes.Count) - 1 do
  begin
    Index := TKeyIndex(FKeyIndexes[I]);
    if (Index.Key = K) and (Index.Root = Root) then
    begin
      if Index.Building then
        raise ELandrixXmlXPathError.CreateXPath('XTDE0640', 'the key ' + LandrixXmlUtf8ToString(K.Name) +
          ' is used to build itself');
      Result := Index;
      Exit;
    end;
  end;
  Namespaces := False;
  for I := 0 to Integer(K.Decls.Count) - 1 do
    if TXsltKeyDecl(K.Decls[I]).Namespaces then
      Namespaces := True;
  Index := TKeyIndex.Create;
  Index.Namespaces := Namespaces;
  FKeyIndexes.Add(Index);
  Index.Key := K;
  Index.Root := Root;
  Index.Building := True;
  Result := Index;
  T := FEvaluator.TreeOfNode(Root, B);
  SavedNode := FEvaluator.CurrentNode;
  SavedCurrent := FCurrent;
  { the use expressions see no captured substrings of xsl:analyze-string }
  SavedRegex := FRegexActive;
  FRegexActive := False;
  SavedMode := FCurrentMode;
  FCurrentMode := nil;
  { nor a current template rule: xsl:next-match in the body of xsl:key is
    XTDE0560 (Saxon runs it. Saxon difference: key-rule) }
  SavedRule := FRule;
  FRule := nil;
  { and no current group (XTDE1061), merge group or tunnel parameters
    (XSLT 3.0 10.1.3; Saxon difference: attribute-set-tunnel): the index
    does not depend on its first caller }
  SavedGroupActive := FGroupActive;
  FGroupActive := False;
  SavedMerge := FMergeActive;
  FMergeActive := False;
  SavedTunnel := FTunnel;
  FTunnel := nil;
  try
    for I := 0 to T.Count - 1 do
    begin
      { the node, then the namespace nodes of an element: document order,
        also for a pattern that is a variable (Saxon difference:
        namespace-key-order) }
      Node := I + B;
      N := 0;
      NameCount := 0;
      repeat
        for D := 0 to Integer(K.Decls.Count) - 1 do
        begin
          Decl := TXsltKeyDecl(K.Decls[D]);
          if (Node >= LandrixXmlXPathNamespaceBase) and not Decl.Namespaces then
            Continue;
          { current() in the pattern and the use expression is the node }
          FEvaluator.CurrentNode := Node;
          FCurrent := LandrixXmlXPathEmpty;
          Matched := False;
          for P := 0 to Integer(Length(Decl.Patterns)) - 1 do
            if PatternMatches(Decl.Patterns[P], Node, Decl.Relative[P]) then
            begin
              Matched := True;
              Break;
            end;
          if not Matched then
            Continue;
          if Decl.Use <> nil then
            V := FEvaluator.EvaluateInFocus(Decl.Use, NodeFocus(Node, 1, 1))
          else
          begin
            { the sequence constructor, in a frame of its own }
            FEvaluator.PushFrame(Decl.FrameSize);
            try
              V := TemporarySequence(Decl.Body, NodeFocus(Node, 1, 1), BodyMode(Decl.Body));
            finally
              FEvaluator.PopFrame;
            end;
          end;
          { atomized first: an array gives its members }
          V := FEvaluator.DataOf(V);
          if K.Composite then
          begin
            { the whole value is one key value, the empty sequence too; one
              with NaN is found by no value (as in Saxon: tests/data/xslt
              key-composite) }
            Value := LandrixXmlUtf8ToKey(CompositeKey(V, True, K.Collation, HasNaN));
            if FC.Xslt40 or not HasNaN then
              AddNode;
            Continue;
          end;
          for J := 0 to Integer(V.Count) - 1 do
          begin
            { a declaration of the key in backwards compatible mode: all
              values as strings }
            if Strings then
              Value := LandrixXmlUtf8ToKey(StringKey(V.Items[J], K.Collation))
            else
              Value := LandrixXmlUtf8ToKey(KeyAtom(V.Items[J], K.Collation));
            { NaN is equal to no value; in XSLT 4.0 to NaN (atomic-equal) }
            if (Value = 'nNaN') and not FC.Xslt40 then
              Continue;
            if not Strings and (KeyCastKind(V.Items[J].Kind) <> xikNone) then
              Include(Index.Casts, KeyCastKind(V.Items[J].Kind));
            if not Strings and (Value[1] = 'n') then
            begin
              Exact := ExactNumber(V.Items[J]);
              if Exact = '' then
              begin
                Value[1] := 'd';
                Index.HasDouble := True;
              end
              else if LongNumber(Exact) then
              begin
                Value[1] := 'x';
                AddNode;
                Value := 'e' + LandrixXmlUtf8ToKey(Exact);
                Index.HasLong := True;
              end;
            end;
            AddNode;
          end;
        end;
        if Namespaces and (N = 0) and (T.Kind[I] = xnkElement) then
        begin
          Names := FEvaluator.NamespaceNodes(Node);
          NameCount := Names.Count;
        end;
        if N < NameCount then
          Node := Names.Items[N].Node;
        Inc(N);
      until N > NameCount;
    end;
    Index.Building := False;
  except
    { not kept half built }
    FKeyIndexes.Delete(Integer(FKeyIndexes.IndexOf(Index)));
    FEvaluator.CurrentNode := SavedNode;
    FCurrent := SavedCurrent;
    FRegexActive := SavedRegex;
    FCurrentMode := SavedMode;
    FRule := SavedRule;
    FGroupActive := SavedGroupActive;
    FMergeActive := SavedMerge;
    FTunnel := SavedTunnel;
    raise;
  end;
  FEvaluator.CurrentNode := SavedNode;
  FCurrent := SavedCurrent;
  FRegexActive := SavedRegex;
  FCurrentMode := SavedMode;
  FRule := SavedRule;
  FGroupActive := SavedGroupActive;
  FMergeActive := SavedMerge;
  FTunnel := SavedTunnel;
end;

function TRun.KeyStrings(K: TXsltKey): Boolean;
var
  I: Integer;
begin
  Result := False;
  for I := 0 to Integer(K.Decls.Count) - 1 do
    if TXsltKeyDecl(K.Decls[I]).Backwards then
      Result := True;
end;

{ key(name, values[, top]): the nodes of the tree of top (the context
  node) that have one of the values under the key (a composite key: the
  values as one value), inside top, in document order }
function TRun.KeyFunction(const Args: array of TLandrixXmlXPathSequence;
  const Focus: TLandrixXmlXPathFocus): TLandrixXmlXPathSequence;
var
  Name, Uri, Local: TLandrixXmlUtf8;
  I, J, Top, Root, B, Lookups: Integer;
  K: TXsltKey;
  Strings, HasNaN: Boolean;
  Index: TKeyIndex;
  T: TLandrixXmlXPathTree;
  Found, Hits: array of Integer;
  Count, HitCount: Integer;
  Nodes: TKeyNodes;
  Inside: Boolean;
  Values: TLandrixXmlXPathSequence;
  Kind: TLandrixXmlXPathItemKind;
  Ctx: TLandrixXmlXPathStaticContext;
  { the evaluator if the index has namespace nodes, see SortUniqueIntegers }
  Order: TLandrixXmlXPathEvaluator;

  { the key value number J of the index was found (not found: J < 0), each
    one counts once }
  procedure AddFound(J: Integer);
  begin
    if J < 0 then
      Exit;
    Nodes := TKeyNodes(Index.Map.Objects[J]);
    if Nodes.FoundBy = FKeyCalls then
      Exit;
    Nodes.FoundBy := FKeyCalls;
    if HitCount = Length(Hits) then
      SetLength(Hits, 2 * HitCount + 4);
    Hits[HitCount] := J;
    Inc(HitCount);
  end;

  { the key values equal to It (see TKeyIndex) }
  procedure Find(const It: TLandrixXmlXPathItem);
  var
    Value: string;
    Exact: TLandrixXmlUtf8;
  begin
    Value := LandrixXmlUtf8ToKey(KeyAtom(It, K.Collation));
    if Value[1] <> 'n' then
    begin
      AddFound(Index.Map.IndexOf(Value));
      Exit;
    end;
    Exact := ExactNumber(It);
    if (Exact <> '') and LongNumber(Exact) then
    begin
      if Index.HasLong then
        AddFound(Index.Map.IndexOf('e' + LandrixXmlUtf8ToKey(Exact)));
    end
    else
      AddFound(Index.Map.IndexOf(Value));
    if Index.HasDouble then
    begin
      Value[1] := 'd';
      AddFound(Index.Map.IndexOf(Value));
    end;
    if Index.HasLong and (Exact = '') then
    begin
      Value[1] := 'x';
      AddFound(Index.Map.IndexOf(Value));
    end;
  end;

  { the nodes under the key value number J of the index that lie in Top }
  procedure AddNodes(J: Integer);
  var
    N, X: Integer;
  begin
    Nodes := TKeyNodes(Index.Map.Objects[J]);
    for N := 0 to Nodes.Count - 1 do
    begin
      { inside Top (its descendants or itself) }
      Inside := (Top = Root + B) or (Top = Nodes.Nodes[N]);
      X := -1;
      if not Inside then
        X := TreeNode(Nodes.Nodes[N]) - B;
      while not Inside and (X >= 0) do
      begin
        Inside := X + B = Top;
        X := T.Parent[X];
      end;
      if not Inside then
        Continue;
      if Count = Length(Found) then
        SetLength(Found, 2 * Count + 8);
      Found[Count] := Nodes.Nodes[N];
      Inc(Count);
    end;
  end;

begin
  Result := LandrixXmlXPathEmpty;
  Found := nil;
  Hits := nil;
  HitCount := 0;
  if (Args[0].Count <> 1) then
    raise ELandrixXmlXPathError.CreateXPath('XPTY0004', 'key(): the name must be one string');
  { a lexical QName, its prefix bound by the calling expression }
  XsltNameArgument(FEvaluator, Args[0], 'XTDE1260', 'key()', '', Uri, Local);
  Name := XsltClarkOf(Uri, Local);
  K := CallerPart(FEvaluator).FindKey(Name);
  if K = nil then
    raise ELandrixXmlXPathError.CreateXPath('XTDE1260', 'key(): there is no key ' + LandrixXmlUtf8ToString(Name));
  Strings := KeyStrings(K);
  if High(Args) >= 2 then
  begin
    if (Args[2].Count <> 1) or (Args[2].Items[0].Kind <> xikNode) then
      raise ELandrixXmlXPathError.CreateXPath('XPTY0004', 'key(): the third argument must be one node');
    Top := Args[2].Items[0].Node;
  end
  else
  begin
    if Focus.Node < 0 then
      raise ELandrixXmlXPathError.CreateXPath('XTDE1270', 'key(): the context item is no node');
    Top := Focus.Node;
  end;
  { the document of a namespace node is that of its parent }
  Root := TreeNode(Top);
  if Root < 0 then
    raise ELandrixXmlXPathError.CreateXPath('XTDE1270', 'key(): the node is not in a document');
  T := FEvaluator.TreeOfNode(Root, B);
  Root := Root - B;
  while T.Parent[Root] >= 0 do
    Root := T.Parent[Root];
  { two arguments: the whole document of the context node }
  if High(Args) < 2 then
    Top := Root + B;
  if T.Kind[Root] <> xnkDocument then
    raise ELandrixXmlXPathError.CreateXPath('XTDE1270', 'key(): the node is not in a document');
  Index := TKeyIndex(KeyIndex(K, Root + B));
  Order := nil;
  if Index.Namespaces then
    Order := FEvaluator;
  Count := 0;
  { an array gives its members (also in XPath 1.0 compatibility mode) }
  Values := LandrixXmlXPathFlattenArrays(FEvaluator, Args[1]);
  Lookups := Values.Count;
  if K.Composite then
    Lookups := 1;
  Inc(FKeyCalls);
  for I := 0 to Lookups - 1 do
  begin
    if K.Composite then
    begin
      J := Index.Map.IndexOf(LandrixXmlUtf8ToKey(CompositeKey(Values, True, K.Collation, HasNaN)));
      if FC.Xslt40 or not HasNaN then
        AddFound(J);
    end
    else if Strings then
      AddFound(Index.Map.IndexOf(LandrixXmlUtf8ToKey(StringKey(Values.Items[I], K.Collation))))
    else
    begin
      Find(Values.Items[I]);
      { an untyped value (a node, xs:untypedAtomic) is a string and, as
        in Saxon, also cast to the type of every kind of typed value
        the index holds; a cast that fails is FORG0001 (case
        key-untyped-value). XSLT 3.0 section 20.2 compares it as a string
        only, and so does XSLT 4.0 here }
      if not FC.Xslt40 and (Values.Items[I].Kind in [xikNode, xikUntypedAtomic]) then
        for Kind := Low(TLandrixXmlXPathItemKind) to High(TLandrixXmlXPathItemKind) do
          if Kind in Index.Casts then
          begin
            { the casts of the Saxon profile, as the stylesheet's own }
            if FKeyCastExprs[Kind] = nil then
            begin
              Ctx := TLandrixXmlXPathStaticContext.Create;
              try
                Ctx.Profile := XsltProfile[FC.Xslt40];
                FKeyCastExprs[Kind] := TLandrixXmlXPathExpression.Create(
                  LandrixXmlStringToUtf8(LandrixXmlXPathAtomicTypeName(Kind)) + '(.)', Ctx);
              finally
                Ctx.Free;
              end;
            end;
            Find(FEvaluator.EvaluateInFocus(FKeyCastExprs[Kind], ItemFocus(Values.Items[I], 1, 1)).Items[0]);
          end;
    end;
  end;
  { One key value in the whole document, the usual call (and once per
    node in the grouping idiom key(...)[1] of XSLT 1.0): its nodes are
    put in order once and that sequence is returned every time, not
    copied and sorted per call }
  if (HitCount = 1) and (Top = Root + B) then
  begin
    Nodes := TKeyNodes(Index.Map.Objects[Hits[0]]);
    if not Nodes.HasSequence then
    begin
      SetLength(Found, Nodes.Count);
      for I := 0 to Nodes.Count - 1 do
        Found[I] := Nodes.Nodes[I];
      Count := SortUniqueIntegers(Found, Nodes.Count, Order);
      SetLength(Nodes.Sequence.Items, Count);
      for I := 0 to Count - 1 do
        Nodes.Sequence.Items[I] := LandrixXmlXPathNodeItem(Found[I]).Items[0];
      Nodes.Sequence.Count := Count;
      Nodes.HasSequence := True;
    end;
    Result := Nodes.Sequence;
    Exit;
  end;
  for I := 0 to HitCount - 1 do
    AddNodes(Hits[I]);
  { document order, each node once }
  Count := SortUniqueIntegers(Found, Count, Order);
  for I := 0 to Count - 1 do
    LandrixXmlXPathAppend(Result, LandrixXmlXPathNodeItem(Found[I]).Items[0]);
end;

{ what the run keeps about the accumulators of the tree with this number
  (made on first use) }
function TRun.AccumulatorTree(Number: Integer): TObject;
begin
  if Number >= Length(FAccumulatorTrees) then
    SetLength(FAccumulatorTrees, 2 * Number + 8);
  if FAccumulatorTrees[Number] = nil then
    FAccumulatorTrees[Number] := TAccumulatorTree.Create;
  Result := FAccumulatorTrees[Number];
end;

{ only the accumulators in Allowed are applicable to the tree of Node
  (XSLT 3.0 18.2.2) }
procedure TRun.RestrictAccumulators(Node: Integer; Allowed: TList);
var
  T: TAccumulatorTree;
  I: Integer;
begin
  T := TAccumulatorTree(AccumulatorTree(FEvaluator.TreeNumber(Node)));
  T.Restricted := True;
  T.Allowed.Clear;
  for I := 0 to Integer(Allowed.Count) - 1 do
    T.Allowed.Add(Allowed[I]);
end;

{ Count nodes from the node Copy on are copies of the nodes from
  Original on (in document order, attributes included) and have their
  accumulator values (XSLT 3.0 18.2.10) }
procedure TRun.NoteCopyRange(Copy, Count, Original: Integer);
var
  T: TAccumulatorTree;
  B: Integer;
begin
  FEvaluator.TreeOfNode(Copy, B);
  T := TAccumulatorTree(AccumulatorTree(FEvaluator.TreeNumber(Copy)));
  if T.RangeCount = Length(T.Firsts) then
  begin
    SetLength(T.Firsts, 2 * T.RangeCount + 2);
    SetLength(T.Counts, 2 * T.RangeCount + 2);
    SetLength(T.Origins, 2 * T.RangeCount + 2);
  end;
  T.Firsts[T.RangeCount] := Copy - B;
  T.Counts[T.RangeCount] := Count;
  T.Origins[T.RangeCount] := Original;
  Inc(T.RangeCount);
  HoldTrees;
end;

{ the node Copy is a deep copy of the node Original: node by node, if
  both subtrees have the same number of nodes (a copy never has another
  one; if it had, its values would be computed in its own tree). Every
  node xsl:copy-of copy-accumulators="yes" copies is noted, also when
  its select gives several (XSLT 3.0 18.2.10; for a select such as
  "a, b" Saxon computes the values in the copies. Saxon difference:
  copy-accumulators-sequence) }
procedure TRun.NoteCopy(Copy, Original: Integer);
var
  T, O: TLandrixXmlXPathTree;
  B, OB, N: Integer;
begin
  T := FEvaluator.TreeOfNode(Copy, B);
  O := FEvaluator.TreeOfNode(Original, OB);
  N := T.SubtreeEnd[Copy - B] - (Copy - B) + 1;
  if N = O.SubtreeEnd[Original - OB] - (Original - OB) + 1 then
    NoteCopyRange(Copy, N, Original);
end;

{ The visits in the order of the traversal: the first visit of a node
  before those of the nodes after it, the second after the visits of
  its descendants. }
function TAccumulatorValues.Depends(T: TLandrixXmlXPathTree; Node: Integer; APost: Boolean): Boolean;
var
  E, F: Integer;
begin
  Result := True;
  if FailNode < 0 then
    Exit;
  E := T.SubtreeEnd[Node];
  F := T.SubtreeEnd[FailNode];
  if APost and FailPost then
    Result := (E > F) or (E = F) and (Node <= FailNode)
  else if APost then
    Result := E >= FailNode
  else if FailPost then
    Result := Node > F
  else
    Result := Node >= FailNode;
end;

{ The values of accumulator A in the tree whose first node is Root
  (XSLT 3.0 18.2.4), computed on first use in one traversal: the initial
  value with the root as the focus, then every node that is no attribute
  or namespace node twice in document order, before and after its descendants; at each
  visit the last rule of the phase whose pattern matches the node gives
  the new value (the node as the focus and as current(), $value the
  value so far), converted to the type of the accumulator. An error of
  the initial value or of a rule ends the traversal and is kept for the
  values that depend on it (18.2.5): each value comes from the one
  before it, so these are the value of that visit and of all visits
  after it (also where a later rule would not read $value: the W3C case
  accumulator-056 expects the error of the initial value after such a
  rule); the values before stay. A call of accumulator-before() or
  accumulator-after() for such a visit raises the error
  (AccumulatorFunction). Saxon raises it for every node of the tree
  (tests/data/xslt accumulator-error-dependency).
  Saxon difference: accumulator-error-dependency
  XTDE3400 for an accumulator that needs its own values: an error of
  the accumulator as a whole (18.2.6), raised by every call for the
  tree. }
function TRun.AccumulatorValues(A: TXsltAccumulator; Root: Integer): TObject;
var
  SavedMode: TXsltMode;
  AT: TAccumulatorTree;
  V: TAccumulatorValues;
  T: TLandrixXmlXPathTree;
  B, I, Depth: Integer;
  Stack: array of Integer;
  Value: TLandrixXmlXPathSequence;
  SavedNode: Integer;
  SavedCurrent: TLandrixXmlXPathSequence;
  SavedRegex, SavedGroupActive, SavedMerge: Boolean;
  SavedRule: TXsltRule;
  SavedTunnel: TSuppliedArray;
  Name, SavedFailure: string;
  { the visit that is being computed (-1: the initial value) }
  AtNode: Integer;
  AtPost: Boolean;

  { takes the unfinished values out of the tree's list (and frees them) }
  procedure Drop;
  var
    K: Integer;
  begin
    K := Integer(AT.Values.Count) - 1;
    while (K >= 0) and (AT.Values[K] <> V) do
      Dec(K);
    if K >= 0 then
      AT.Values.Delete(K);
  end;

  procedure Convert;
  begin
    if A.HasAs then
      Value := FEvaluator.ConvertSequence(Value, A.AsType, 'the accumulator ' + Name);
  end;

  procedure Visit(Node: Integer; Post: Boolean);
  var
    R, P, Seen: Integer;
    Rule: TXsltAccumulatorRule;
    Matched: Boolean;
  begin
    AtNode := Node;
    AtPost := Post;
    if (Post and A.HasPost) or (not Post and A.HasPre) then
      for R := Integer(A.Rules.Count) - 1 downto 0 do
      begin
        Rule := TXsltAccumulatorRule(A.Rules[R]);
        if Rule.Post <> Post then
          Continue;
        { current() in the pattern and the new value is the node }
        FEvaluator.CurrentNode := Node + B;
        FCurrent := LandrixXmlXPathEmpty;
        Matched := False;
        for P := 0 to Integer(Length(Rule.Patterns)) - 1 do
          if PatternMatches(Rule.Patterns[P], Node + B, Rule.Relative[P]) then
          begin
            Matched := True;
            Break;
          end;
        if not Matched then
          Continue;
        Seen := Node + B;
        if Rule.Capture and (T.Kind[Node] = xnkElement) then
        begin
          { a snapshot without the accumulator values (XSLT 4.0 19.9) }
          FPlainSnapshot := True;
          try
            Seen := SnapshotNode(Seen, '');
          finally
            FPlainSnapshot := False;
          end;
          FEvaluator.CurrentNode := Seen;
        end;
        FEvaluator.PushFrame(A.FrameSize);
        try
          FEvaluator.BindOwnValue(A.ValueSlot, Value);
          if Rule.Select <> nil then
            Value := FEvaluator.EvaluateInFocus(Rule.Select, NodeFocus(Seen, 1, 1))
          else if Rule.Body.Count > 0 then
            Value := TemporarySequence(Rule.Body, NodeFocus(Seen, 1, 1), BodyMode(Rule.Body))
          else
            Value := LandrixXmlXPathEmpty;
        finally
          FEvaluator.PopFrame;
        end;
        Convert;
        Break;
      end;
    if Post then
      V.Post[Node] := Value
    else
      V.Pre[Node] := Value;
  end;

begin
  Stack := nil;
  SavedTunnel := nil;
  Name := LandrixXmlUtf8ToString(A.Name);
  AT := TAccumulatorTree(AccumulatorTree(FEvaluator.TreeNumber(Root)));
  for I := 0 to Integer(AT.Values.Count) - 1 do
  begin
    V := TAccumulatorValues(AT.Values[I]);
    if V.Accumulator = A then
    begin
      if V.Building then
        raise ELandrixXmlXPathError.CreateXPath('XTDE3400', 'the accumulator ' + Name +
          ' needs its own values');
      Result := V;
      Exit;
    end;
  end;
  V := TAccumulatorValues.Create;
  AT.Values.Add(V);
  V.Accumulator := A;
  V.Building := True;
  Result := V;
  T := FEvaluator.TreeOfNode(Root, B);
  SetLength(V.Pre, T.Count);
  SetLength(V.Post, T.Count);
  SavedNode := FEvaluator.CurrentNode;
  SavedCurrent := FCurrent;
  { as for a key: no captured substrings, no current template rule, no
    current group or merge group and no tunnel parameters in the rules }
  SavedRegex := FRegexActive;
  FRegexActive := False;
  SavedMode := FCurrentMode;
  FCurrentMode := nil;
  SavedRule := FRule;
  FRule := nil;
  SavedGroupActive := FGroupActive;
  FGroupActive := False;
  SavedMerge := FMergeActive;
  FMergeActive := False;
  SavedTunnel := FTunnel;
  FTunnel := nil;
  { the error of a rule is raised by the calls (AccumulatorFunction),
    also when a global variable failed in the rule: an xsl:try around a
    call catches it, the evaluator's SlotFailure stays what it was }
  SavedFailure := FEvaluator.SlotFailure;
  AtNode := -1;
  AtPost := False;
  try
    try
      FEvaluator.CurrentNode := B;
      FCurrent := LandrixXmlXPathEmpty;
      Value := FEvaluator.EvaluateInFocus(A.Initial, NodeFocus(B, 1, 1));
      Convert;
      Depth := 0;
      for I := 0 to T.Count - 1 do
      begin
        if T.Kind[I] = xnkAttribute then
          Continue;
        { the second visit of the nodes that end before this one }
        while (Depth > 0) and (T.SubtreeEnd[Stack[Depth - 1]] < I) do
        begin
          Dec(Depth);
          Visit(Stack[Depth], True);
        end;
        Visit(I, False);
        if Depth = Length(Stack) then
          SetLength(Stack, 2 * Depth + 16);
        Stack[Depth] := I;
        Inc(Depth);
      end;
      while Depth > 0 do
      begin
        Dec(Depth);
        Visit(Stack[Depth], True);
      end;
      V.Building := False;
    except
      on E: ELandrixXmlXPathError do
      begin
        { a resource limit is no error of the accumulator: not kept }
        if E.Code = xecLimit then
        begin
          Drop;
          raise;
        end;
        V.Building := False;
        V.Failed := True;
        V.FailNode := AtNode;
        V.FailPost := AtPost;
        if E.XPathCode = 'XTDE3400' then
          V.FailNode := -1;
        V.ErrorCode := E.Code;
        V.ErrorXPath := E.XPathCode;
        V.ErrorText := MessageText(E);
        V.ErrorPlaced := E is ELandrixXmlXsltError;
        if V.ErrorPlaced then
        begin
          V.ErrorModule := ELandrixXmlXsltError(E).ModuleUri;
          V.ErrorLine := E.Line;
          V.ErrorColumn := E.Column;
        end;
        V.ErrorRaised := (FEvaluator.RaisedMessage <> '') and
          (System.Copy(E.Message, 1, Length(FEvaluator.RaisedMessage)) = FEvaluator.RaisedMessage);
        V.ErrorOfMessage := not V.ErrorRaised and (FMessageError <> '') and
          (System.Copy(E.Message, 1, Length(FMessageError)) = FMessageError);
        if V.ErrorRaised then
        begin
          V.RaisedMessage := FEvaluator.RaisedMessage;
          V.RaisedDescription := FEvaluator.RaisedDescription;
          V.RaisedCodeUri := FEvaluator.RaisedCodeUri;
          V.RaisedCodePrefix := FEvaluator.RaisedCodePrefix;
          V.RaisedCodeLocal := FEvaluator.RaisedCodeLocal;
          V.RaisedValue := FEvaluator.RaisedValue;
        end
        else if V.ErrorOfMessage then
        begin
          V.RaisedMessage := FMessageError;
          V.RaisedDescription := FMessageDescription;
          V.RaisedCodeUri := FMessageCodeUri;
          V.RaisedCodeLocal := FMessageCodeLocal;
          V.RaisedValue := FMessageValue;
        end;
      end;
      else
      begin
        Drop;
        raise;
      end;
    end;
  finally
    { the values may have nodes }
    HoldTrees;
    FEvaluator.SlotFailure := SavedFailure;
    FEvaluator.CurrentNode := SavedNode;
    FCurrent := SavedCurrent;
    FRegexActive := SavedRegex;
    FCurrentMode := SavedMode;
    FRule := SavedRule;
    FGroupActive := SavedGroupActive;
    FMergeActive := SavedMerge;
    FTunnel := SavedTunnel;
  end;
end;

{ accumulator-before(name) and accumulator-after(name) (XSLT 3.0 18.2.6,
  18.2.7): the value of the accumulator of the calling package at the
  context node after its first or second visit. XTDE3340 for a name that
  is none or names no accumulator, XTDE3350 without a context item,
  XTTE3360 for one that is no node, an attribute or a namespace node, XTDE3362 for an
  accumulator that is not applicable to the tree of the node. A node
  copied with its accumulator values (NoteCopy) has those of its
  original, and the accumulators applicable to the original's tree. }
function TRun.AccumulatorFunction(After: Boolean; const NameArg: TLandrixXmlXPathSequence;
  const Focus: TLandrixXmlXPathFocus): TLandrixXmlXPathSequence;
var
  Uri, Local, Clark: TLandrixXmlUtf8;
  A: TXsltAccumulator;
  T: TLandrixXmlXPathTree;
  AT: TAccumulatorTree;
  V: TAccumulatorValues;
  Node, B, L, N, I: Integer;
  Name: string;
  Found: Boolean;
begin
  if After then
    Name := 'accumulator-after()'
  else
    Name := 'accumulator-before()';
  XsltNameArgument(FEvaluator, NameArg, 'XTDE3340', Name, '', Uri, Local);
  Clark := XsltClarkOf(Uri, Local);
  A := CallerPart(FEvaluator).FindAccumulator(Clark);
  if A = nil then
    raise ELandrixXmlXPathError.CreateXPath('XTDE3340', Name + ': there is no accumulator ' +
      LandrixXmlUtf8ToString(Clark));
  if Focus.Node < 0 then
  begin
    if Focus.Item.Count = 0 then
      raise ELandrixXmlXPathError.CreateXPath('XTDE3350', Name + ': there is no context item');
    raise ELandrixXmlXPathError.CreateXPath('XTTE3360', Name + ': the context item is no node');
  end;
  Node := Focus.Node;
  if Node >= LandrixXmlXPathNamespaceBase then
    raise ELandrixXmlXPathError.CreateXPath('XTTE3360', Name + ': the context item is a namespace node');
  T := FEvaluator.TreeOfNode(Node, B);
  L := Node - B;
  if T.Kind[L] = xnkAttribute then
    raise ELandrixXmlXPathError.CreateXPath('XTTE3360', Name + ': the context item is an attribute node');
  repeat
    N := FEvaluator.TreeNumber(Node);
    AT := nil;
    if N < Length(FAccumulatorTrees) then
      AT := TAccumulatorTree(FAccumulatorTrees[N]);
    Found := False;
    if AT <> nil then
      for I := 0 to AT.RangeCount - 1 do
        if (L >= AT.Firsts[I]) and (L < AT.Firsts[I] + AT.Counts[I]) then
        begin
          { a copy: on with its original }
          Node := AT.Origins[I] + (L - AT.Firsts[I]);
          FEvaluator.TreeOfNode(Node, B);
          L := Node - B;
          Found := True;
          Break;
        end;
  until not Found;
  if (AT <> nil) and AT.Restricted and (AT.Allowed.IndexOf(A) < 0) then
    raise ELandrixXmlXPathError.CreateXPath('XTDE3362', Name + ': the accumulator ' +
      LandrixXmlUtf8ToString(Clark) + ' is not applicable to the document of the context node');
  V := TAccumulatorValues(AccumulatorValues(A, B));
  if V.Failed then
  begin
    { the tree of the node whose values these are (the original of a
      copy) }
    T := FEvaluator.TreeOfNode(Node, B);
    if V.Depends(T, L, After) then
    begin
      { another error may have come in between }
      if V.ErrorRaised then
      begin
        FEvaluator.RaisedMessage := V.RaisedMessage;
        FEvaluator.RaisedDescription := V.RaisedDescription;
        FEvaluator.RaisedCodeUri := V.RaisedCodeUri;
        FEvaluator.RaisedCodePrefix := V.RaisedCodePrefix;
        FEvaluator.RaisedCodeLocal := V.RaisedCodeLocal;
        FEvaluator.RaisedValue := V.RaisedValue;
      end
      else if V.ErrorOfMessage then
      begin
        FMessageError := V.RaisedMessage;
        FMessageDescription := V.RaisedDescription;
        FMessageCodeUri := V.RaisedCodeUri;
        FMessageCodeLocal := V.RaisedCodeLocal;
        FMessageValue := V.RaisedValue;
      end;
      if V.ErrorPlaced then
        raise ELandrixXmlXsltError.CreateXslt(V.ErrorCode, V.ErrorXPath, V.ErrorText, V.ErrorModule,
          V.ErrorLine, V.ErrorColumn);
      raise ELandrixXmlXPathError.CreateXPathAt(V.ErrorCode, V.ErrorXPath, V.ErrorText, 0, 0);
    end;
  end;
  if After then
    Result := V.Post[L]
  else
    Result := V.Pre[L];
end;

{ xsl:for-each-group: the groups in the order of their first item, the
  body once per group with its first item as context item }
procedure TRun.DoForEachGroup(Instr: TXsltInstr; const Focus: TLandrixXmlXPathFocus; Mode: TXsltMode;
  R: TReceiver);
var
  Population, Keys, Firsts: TLandrixXmlXPathSequence;
  Groups, GroupKeys: TSequenceArray;
  Order, LastItem: TSortOrder;
  GroupExact: TLandrixXmlUtf8Array;
  { composite keys: the exact numbers of the parts of each group's key,
    and the next group whose key has the same AtomKeys (-1: none) }
  GroupParts: array of TLandrixXmlUtf8Array;
  GroupNext: TSortOrder;
  Parts: TLandrixXmlUtf8Array;
  Map: TXsltStringList;
  I, J, G, P, Count, Start, Received: Integer;
  Key, Previous, Exact: TLandrixXmlUtf8;
  Starts, Matched, HasNaN: Boolean;
  { an xs:float is among the keys }
  HasFloat: Boolean;
  { of the keys }
  Coll: TLandrixXmlXPathCollation;
  SavedGroup, SavedKey: TLandrixXmlXPathSequence;
  SavedActive, SavedHasKey: Boolean;
  SavedLazy: Integer;
  One: TLandrixXmlXPathFocus;

  { what current-grouping-key() gives for the atomic key It: an
    xs:untypedAtomic value as xs:string (XSLT 3.0 14.2.2). Saxon
    difference: grouping-key-string }
  function KeyValue(const It: TLandrixXmlXPathItem): TLandrixXmlXPathItem;
  begin
    if It.Kind = xikUntypedAtomic then
      Result := LandrixXmlXPathStringItem(FEvaluator.ItemString(It)).Items[0]
    else
      Result := It;
  end;

  { the group remembered under K (the first), -1 if none }
  function GroupOf(const K: TLandrixXmlUtf8): Integer;
  var
    X: Integer;
  begin
    Result := -1;
    if Map.Find(LandrixXmlUtf8ToKey(K), X) then
      Result := TKeyNodes(Map.Objects[X]).Nodes[0];
  end;

  { group G under K unless one is there (in a TKeyNodes, freed with the
    map) }
  procedure Remember(const K: TLandrixXmlUtf8; G: Integer);
  var
    Box: TKeyNodes;
  begin
    if GroupOf(K) >= 0 then
      Exit;
    Box := TKeyNodes.Create;
    Box.Add(G);
    Map.AddObject(LandrixXmlUtf8ToKey(K), Box);
  end;

  { whether a key with the exact number E is equal to group G's }
  function SameNumber(G: Integer; const E: TLandrixXmlUtf8): Boolean;
  begin
    Result := (E = '') or (GroupExact[G] = '') or (GroupExact[G] = E);
  end;

  { whether two keys are equal, with xs:float among them: an xs:float
    and an xs:decimal are compared as xs:float (0.1 is the key of
    xs:float('0.1')), otherwise as without one }
  function SameKeys(const A, B: TLandrixXmlXPathSequence): Boolean;
  var
    X: Integer;
    EA, EB: TLandrixXmlUtf8;
  begin
    Result := A.Count = B.Count;
    X := 0;
    while Result and (X < A.Count) do
    begin
      if (A.Items[X].Kind = xikFloat) and (B.Items[X].Kind = xikDecimal) or
        (A.Items[X].Kind = xikDecimal) and (B.Items[X].Kind = xikFloat) then
        Result := FloatKey(A.Items[X]) = FloatKey(B.Items[X])
      else
      begin
        EA := ExactNumber(A.Items[X]);
        EB := ExactNumber(B.Items[X]);
        Result := (AtomKey(A.Items[X], Coll) = AtomKey(B.Items[X], Coll)) and
          ((EA = '') or (EB = '') or (EA = EB));
      end;
      Inc(X);
    end;
  end;

  { the entry of the map for the groups whose keys may equal K, with
    xs:float among the keys: equal numbers are equal as xs:float }
  function FloatForm(const K: TLandrixXmlXPathSequence): TLandrixXmlUtf8;
  var
    X: Integer;
    Part: TLandrixXmlUtf8;
  begin
    Result := '4';
    for X := 0 to Integer(K.Count) - 1 do
    begin
      Part := FloatKey(K.Items[X]);
      if Part = '' then
        Part := AtomKey(K.Items[X], Coll);
      Result := Result + LandrixXmlStringToUtf8(IntToStr(Length(Part))) + ':' + Part;
    end;
  end;

  { group G for FloatGroup }
  procedure AddFloat(G: Integer);
  var
    Form: string;
    X: Integer;
    Box: TKeyNodes;
  begin
    Form := LandrixXmlUtf8ToKey(FloatForm(GroupKeys[G]));
    if Map.Find(Form, X) then
      Box := TKeyNodes(Map.Objects[X])
    else
    begin
      Box := TKeyNodes.Create;
      Map.AddObject(Form, Box);
    end;
    Box.Add(G);
  end;

  { the first group whose key equals K (SameKeys), -1 if none }
  function FloatGroup(const K: TLandrixXmlXPathSequence): Integer;
  var
    X, N: Integer;
    Box: TKeyNodes;
  begin
    Result := -1;
    if not Map.Find(LandrixXmlUtf8ToKey(FloatForm(K)), X) then
      Exit;
    Box := TKeyNodes(Map.Objects[X]);
    for N := 0 to Box.Count - 1 do
      if SameKeys(GroupKeys[Box.Nodes[N]], K) then
      begin
        Result := Box.Nodes[N];
        Exit;
      end;
  end;

  { with the first xs:float in Keys: the groups so far for FloatGroup }
  procedure CheckFloats;
  var
    X, G: Integer;
  begin
    X := 0;
    while not FC.Xslt40 and not HasFloat and (X < Keys.Count) do
    begin
      HasFloat := Keys.Items[X].Kind = xikFloat;
      Inc(X);
    end;
    if (X > 0) and HasFloat then
      for G := 0 to Count - 1 do
        AddFloat(G);
  end;

  { composite keys: the exact numbers of the parts of the key in Keys }
  procedure ExactParts;
  var
    X: Integer;
  begin
    SetLength(Parts, Keys.Count);
    for X := 0 to Integer(Keys.Count) - 1 do
      Parts[X] := ExactNumber(Keys.Items[X]);
  end;

  { whether the key with the exact numbers Parts is equal to group G's
    (both have the same AtomKeys) }
  function SameParts(G: Integer): Boolean;
  var
    X: Integer;
  begin
    Result := True;
    for X := 0 to Integer(High(Parts)) do
      if (Parts[X] <> '') and (GroupParts[G][X] <> '') and (GroupParts[G][X] <> Parts[X]) then
        Result := False;
  end;

  { a group for the composite key in Keys with the item It }
  procedure NewCompositeGroup(const It: TLandrixXmlXPathItem);
  var
    X: Integer;
  begin
    SetLength(Groups, Count + 1);
    SetLength(GroupKeys, Count + 1);
    SetLength(GroupParts, Count + 1);
    SetLength(GroupNext, Count + 1);
    SetLength(LastItem, Count + 1);
    Groups[Count] := LandrixXmlXPathEmpty;
    LandrixXmlXPathAppend(Groups[Count], It);
    GroupKeys[Count] := LandrixXmlXPathEmpty;
    for X := 0 to Integer(Keys.Count) - 1 do
      LandrixXmlXPathAppend(GroupKeys[Count], KeyValue(Keys.Items[X]));
    GroupParts[Count] := Copy(Parts, 0, Length(Parts));
    GroupNext[Count] := -1;
    LastItem[Count] := -1;
    Inc(Count);
  end;

  procedure NewGroup(const It: TLandrixXmlXPathItem; const K: TLandrixXmlXPathSequence);
  begin
    SetLength(Groups, Count + 1);
    SetLength(GroupKeys, Count + 1);
    SetLength(GroupExact, Count + 1);
    SetLength(LastItem, Count + 1);
    GroupExact[Count] := '';
    LastItem[Count] := -1;
    Groups[Count] := LandrixXmlXPathEmpty;
    LandrixXmlXPathAppend(Groups[Count], It);
    GroupKeys[Count] := K;
    Inc(Count);
  end;

  { merge-when (XSLT 4.0 14.1): the pairs of groups in order, from the
    first again after each merge. A pair is not evaluated again while its
    groups are the same, unless the expression may use their number. }
  procedure MergeGroups;
  var
    A, B, X, Y, Z, Clock: Integer;
    { the positions of the items of each group in the population, when the
      group changed, and when it was compared with all after it }
    Places: array of TSortOrder;
    Merged: TSortOrder;
    Changed, Compared: array of Integer;
    Found: Boolean;
    Context: TLandrixXmlXPathFocus;
  begin
    Places := nil;
    Changed := nil;
    Compared := nil;
    SetLength(Places, Count);
    SetLength(Changed, Count);
    SetLength(Compared, Count);
    for X := 0 to Count - 1 do
    begin
      SetLength(Places[X], 1);
      Places[X][0] := X;
      Changed[X] := 1;
      Compared[X] := 0;
    end;
    Clock := 1;
    A := 0;
    while A < Count - 1 do
    begin
      Found := False;
      B := A + 1;
      while not Found and (B < Count) do
      begin
        if Instr.GroupPosition or (Compared[A] < Changed[A]) or (Compared[A] < Changed[B]) then
        begin
          { not copied: a group only grows at its end }
          FEvaluator.BindOwnValue(Instr.Slot, Groups[A]);
          FEvaluator.BindOwnValue(Instr.Slot + 1, Groups[B]);
          Context := NoFocus;
          Context.Position := A + 1;
          Context.Size := Count;
          Found := Test(Instr, Context);
        end;
        if not Found then
          Inc(B);
      end;
      Inc(Clock);
      Compared[A] := Clock;
      if not Found then
      begin
        Inc(A);
        Continue;
      end;
      Merged := nil;
      SetLength(Merged, Length(Places[A]) + Length(Places[B]));
      Groups[A] := LandrixXmlXPathEmpty;
      X := 0;
      Y := 0;
      for Z := 0 to Integer(Length(Merged)) - 1 do
      begin
        if (Y >= Length(Places[B])) or (X < Length(Places[A])) and (Places[A][X] < Places[B][Y]) then
        begin
          Merged[Z] := Places[A][X];
          Inc(X);
        end
        else
        begin
          Merged[Z] := Places[B][Y];
          Inc(Y);
        end;
        LandrixXmlXPathAppend(Groups[A], Population.Items[Merged[Z]]);
      end;
      Places[A] := Merged;
      Inc(Clock);
      Changed[A] := Clock;
      for Z := B to Count - 2 do
      begin
        Groups[Z] := Groups[Z + 1];
        Places[Z] := Places[Z + 1];
        Changed[Z] := Changed[Z + 1];
        Compared[Z] := Compared[Z + 1];
      end;
      Dec(Count);
      A := 0;
    end;
    { the grouping key: the positions in the population }
    for X := 0 to Count - 1 do
      for Z := 0 to Integer(Length(Places[X])) - 1 do
        LandrixXmlXPathAppend(GroupKeys[X], IntegerItem(Places[X][Z] + 1));
  end;

begin
  Groups := nil;
  GroupKeys := nil;
  GroupExact := nil;
  GroupParts := nil;
  GroupNext := nil;
  Parts := nil;
  LastItem := nil;
  Count := 0;
  { a computed unknown collation: XTDE1110 as for a literal one (XSLT 3.0
    14.1). Saxon difference: computed-attribute-codes }
  if Instr.CollationAvt <> nil then
    Coll := CheckCollation(Instr, Trim8(EvalAvt(Instr, Instr.CollationAvt, Focus)), 'XTDE1110')
  else
    Coll := Instr.DefaultCollation;
  HasFloat := False;
  Population := Eval(Instr, Instr.Select, Focus);
  Map := TXsltStringList.Create;
  try
    Map.CaseSensitive := True;
    Map.Sorted := True;
    Previous := '';
    for I := 0 to Integer(Population.Count) - 1 do
      case Instr.GroupKind of
        0:
          begin
            { atomized first: an array gives its members }
            Keys := FEvaluator.DataOf(Eval(Instr, Instr.Test, ItemFocus(Population.Items[I], I + 1,
              Population.Count)));
            CheckFloats;
            if Instr.GroupComposite then
            begin
              { one key, the whole sequence (the empty one too), equal as
                deep-equal has it: item by item, NaN equal to NaN; the
                first group whose key is equal }
              if HasFloat then
              begin
                G := FloatGroup(Keys);
                if G >= 0 then
                  LandrixXmlXPathAppend(Groups[G], Population.Items[I])
                else
                begin
                  ExactParts;
                  NewCompositeGroup(Population.Items[I]);
                  AddFloat(Count - 1);
                end;
                Continue;
              end;
              Key := '1' + CompositeKey(Keys, False, Coll, HasNaN);
              ExactParts;
              G := GroupOf(Key);
              P := -1;
              while (G >= 0) and not SameParts(G) do
              begin
                P := G;
                G := GroupNext[G];
              end;
              if G >= 0 then
                LandrixXmlXPathAppend(Groups[G], Population.Items[I])
              else
              begin
                NewCompositeGroup(Population.Items[I]);
                if P >= 0 then
                  GroupNext[P] := Count - 1
                else
                  Remember(Key, Count - 1);
              end;
              Continue;
            end;
            for J := 0 to Integer(Keys.Count) - 1 do
            begin
              Key := AtomKey(Keys.Items[J], Coll);
              Exact := ExactNumber(Keys.Items[J]);
              { the first group whose key is equal: any of the same key
                for a double (or a value that is no number), else one
                of the same exact number or one a double made }
              if HasFloat then
              begin
                One.Item := LandrixXmlXPathEmpty;
                LandrixXmlXPathAppend(One.Item, Keys.Items[J]);
                G := FloatGroup(One.Item);
              end
              else if Exact = '' then
                G := GroupOf('1' + Key)
              else
              begin
                G := GroupOf('3' + Exact);
                P := GroupOf('2' + Key);
                if (P >= 0) and ((G < 0) or (P < G)) then
                  G := P;
              end;
              if G >= 0 then
              begin
                { an item in a group once, even with two equal keys }
                if LastItem[G] <> I then
                  LandrixXmlXPathAppend(Groups[G], Population.Items[I]);
              end
              else
              begin
                NewGroup(Population.Items[I], LandrixXmlXPathEmpty);
                G := Count - 1;
                GroupExact[G] := Exact;
                LandrixXmlXPathAppend(GroupKeys[G], KeyValue(Keys.Items[J]));
                if HasFloat then
                  AddFloat(G);
                Remember('1' + Key, G);
                { the doubles of a number key, for the exact ones }
                if Exact <> '' then
                  Remember('3' + Exact, G)
                else if Key[1] = 'n' then
                  Remember('2' + Key, G);
              end;
              LastItem[G] := I;
            end;
          end;
        1:
          begin
            Keys := FEvaluator.DataOf(Eval(Instr, Instr.Test, ItemFocus(Population.Items[I], I + 1,
              Population.Count)));
            CheckFloats;
            if Instr.GroupComposite then
            begin
              { any number of values, compared as with group-by }
              Key := CompositeKey(Keys, False, Coll, HasNaN);
              ExactParts;
              if HasFloat then
                Starts := (Count = 0) or not SameKeys(GroupKeys[Count - 1], Keys)
              else
                Starts := (Count = 0) or (Key <> Previous) or not SameParts(Count - 1);
              if not Starts then
                LandrixXmlXPathAppend(Groups[Count - 1], Population.Items[I])
              else
                NewCompositeGroup(Population.Items[I]);
              Previous := Key;
              Continue;
            end;
            if Keys.Count <> 1 then
              Fail(Instr, 'XTTE1100', 'xsl:for-each-group: group-adjacent must give one value');
            Key := AtomKey(Keys.Items[0], Coll);
            Exact := ExactNumber(Keys.Items[0]);
            if HasFloat then
              Starts := (Count = 0) or not SameKeys(GroupKeys[Count - 1], Keys)
            else
              Starts := (Count = 0) or (Key <> Previous) or not SameNumber(Count - 1, Exact);
            if not Starts then
              LandrixXmlXPathAppend(Groups[Count - 1], Population.Items[I])
            else
            begin
              NewGroup(Population.Items[I], LandrixXmlXPathEmpty);
              GroupExact[Count - 1] := Exact;
              LandrixXmlXPathAppend(GroupKeys[Count - 1], KeyValue(Keys.Items[0]));
            end;
            Previous := Key;
          end;
        4:
          begin
            { split-when: $group so far and $next (XSLT 4.0 14.1) }
            Starts := Count = 0;
            if not Starts then
            begin
              { not copied: a group only grows at its end }
              FEvaluator.BindOwnValue(Instr.Slot, Groups[Count - 1]);
              One := ItemFocus(Population.Items[I], I + 1, Population.Count);
              Keys := LandrixXmlXPathEmpty;
              LandrixXmlXPathAppend(Keys, Population.Items[I]);
              FEvaluator.BindOwnValue(Instr.Slot + 1, Keys);
              Starts := Test(Instr, One);
            end;
            if Starts then
              NewGroup(Population.Items[I], LandrixXmlXPathEmpty)
            else
              LandrixXmlXPathAppend(Groups[Count - 1], Population.Items[I]);
          end;
        5:
          NewGroup(Population.Items[I], LandrixXmlXPathEmpty);
      else
        begin
          { XSLT 3.0: any items, not only nodes }
          One := ItemFocus(Population.Items[I], I + 1, Population.Count);
          FEvaluator.CurrentNode := One.Node;
          FCurrent := One.Item;
          Matched := False;
          for P := 0 to Integer(Length(Instr.CountPatterns)) - 1 do
            if FocusMatches(Instr.CountPatterns[P], One, Instr.CountRelative[P]) then
            begin
              Matched := True;
              Break;
            end;
          if Instr.GroupKind = 2 then
            Starts := (Count = 0) or Matched
          else
            Starts := (Count = 0) or (Previous = 'end');
          if Starts then
            NewGroup(Population.Items[I], LandrixXmlXPathEmpty)
          else
            LandrixXmlXPathAppend(Groups[Count - 1], Population.Items[I]);
          if Matched then
            Previous := 'end'
          else
            Previous := '';
        end;
      end;
  finally
    for G := 0 to Integer(Map.Count) - 1 do
      Map.Objects[G].Free;
    Map.Free;
  end;
  if Instr.GroupKind = 5 then
    MergeGroups;
  SavedGroup := FGroup;
  SavedKey := FGroupKey;
  SavedActive := FGroupActive;
  SavedLazy := FGroupLazyDepth;
  SavedHasKey := FGroupHasKey;
  Order := nil;
  SetLength(Order, Count);
  for G := 0 to Count - 1 do
    Order[G] := G;
  if Instr.SortKeys <> nil then
  begin
    { the groups in the order of their sort keys }
    Firsts := LandrixXmlXPathEmpty;
    for G := 0 to Count - 1 do
      LandrixXmlXPathAppend(Firsts, Groups[G].Items[0]);
    Order := SortOrder(Instr, Focus, Mode, Firsts, Groups, GroupKeys,
      Instr.GroupKind in [0, 1, 5]);
  end;
  try
    for J := 0 to Count - 1 do
    begin
      G := Order[J];
      FGroup := Groups[G];
      FGroupKey := GroupKeys[G];
      FGroupActive := True;
      FGroupHasKey := Instr.GroupKind in [0, 1, 5];
      FGroupLazyDepth := FEvaluator.LazyDepth;
      Start := Integer(FTrees.Count);
      Received := ReceivedItems(R);
      Exec(Instr.Body, ItemFocus(Groups[G].Items[0], J + 1, Count), Mode, R);
      ReleaseUnused(Start, R, Received, nil);
    end;
  finally
    FGroup := SavedGroup;
    FGroupKey := SavedKey;
    FGroupActive := SavedActive;
    FGroupLazyDepth := SavedLazy;
    FGroupHasKey := SavedHasKey;
  end;
end;

procedure TRun.ExecCore(Instr: TXsltInstr; const Focus: TLandrixXmlXPathFocus; Mode: TXsltMode; R: TReceiver);
var
  SavedRule: TXsltRule;
begin
  case Instr.Kind of
    xskText:
      DoText(Instr, Focus, R);
    xskLiteralElement:
      LiteralElement(Instr, Focus, Mode, R);
    xskValueOf:
      DoValueOf(Instr, Focus, Mode, R);
    xskVariable:
      DoVariable(Instr, Focus, Mode);
    xskIf:
      if Test(Instr, Focus) then
        Exec(Instr.Body, Focus, Mode, R)
      else if Instr.NonMatching <> nil then
        Exec(Instr.NonMatching, Focus, Mode, R);
    xskChoose:
      Exec(ChosenBody(Instr, Focus), Focus, Mode, R);
    xskForEach:
      begin
        SavedRule := FRule;
        FRule := nil;
        try
          DoForEach(Instr, Focus, Mode, R);
        finally
          FRule := SavedRule;
        end;
      end;
    xskSequence, xskCopyOf, xskOnEmpty, xskOnNonEmpty:
      { with select or a sequence constructor (xsl:on-empty and
        xsl:on-non-empty: run by DoConditional) }
      if Instr.HasAs then
        DoTypedSequence(Instr, Focus, Mode, R)
      else if Instr.Select <> nil then
        DoSequence(Instr, Focus, R)
      else
        Exec(Instr.Body, Focus, Mode, R);
    xskConditional:
      DoConditional(Instr, Focus, Mode, R);
    xskWherePopulated:
      DoWherePopulated(Instr, Focus, Mode, R);
    xskTry:
      DoTry(Instr, Focus, Mode, R);
    xskCopy:
      CopyInstr(Instr, Focus, Mode, R);
    xskElement:
      DoElement(Instr, Focus, Mode, R);
    xskAttribute:
      DoAttribute(Instr, Focus, Mode, R);
    xskComment:
      R.Comment(CommentText(InstrText(Instr, Focus, Mode)));
    xskProcessingInstruction:
      DoProcessingInstruction(Instr, Focus, Mode, R);
    xskMessage:
      DoMessage(Instr, Focus, Mode);
    xskAssert:
      DoAssert(Instr, Focus, Mode);
    xskSourceDocument:
      begin
        { no current template rule inside (XSLT 3.0 6.8) }
        SavedRule := FRule;
        FRule := nil;
        try
          DoSourceDocument(Instr, Focus, Mode, R);
        finally
          FRule := SavedRule;
        end;
      end;
    xskAbsent:
      { the body of an abstract component that no package overrides
        (XSLT 3.0 3.5.3.2) }
      Fail(Instr, 'XTDE3052', 'the abstract component ' + LandrixXmlUtf8ToString(Instr.Text) +
        ' is invoked and has no implementation');
    xskDocument:
      DoDocument(Instr, Focus, Mode, R);
    xskApplyTemplates:
      DoApplyTemplates(Instr, Focus, Mode, R);
    xskCallTemplate:
      DoCallTemplate(Instr, Focus, Mode, R);
    xskNumber:
      DoNumber(Instr, Focus, R);
    xskForEachGroup, xskAnalyzeString:
      begin
        { no current template rule inside either (XSLT 3.0 6.8; Saxon keeps it
          in xsl:analyze-string. Saxon difference: analyze-string-rule) }
        SavedRule := FRule;
        FRule := nil;
        try
          if Instr.Kind = xskForEachGroup then
            DoForEachGroup(Instr, Focus, Mode, R)
          else
            DoAnalyzeString(Instr, Focus, Mode, R);
        finally
          FRule := SavedRule;
        end;
      end;
    xskPerformSort:
      DoPerformSort(Instr, Focus, Mode, R);
    xskMerge:
      begin
        { no current template rule inside (XSLT 3.0 6.8: xsl:next-match
          and xsl:apply-imports are XTDE0560; Saxon keeps the rule in
          xsl:merge-action. Saxon difference: merge-rule) }
        SavedRule := FRule;
        FRule := nil;
        try
          DoMerge(Instr, Focus, Mode, R);
        finally
          FRule := SavedRule;
        end;
      end;
    xskEvaluate:
      DoEvaluate(Instr, Focus, Mode, R);
    xskNextMatch, xskApplyImports:
      DoNextMatch(Instr, Focus, Mode, R);
    xskResultDocument:
      DoResultDocument(Instr, Focus, Mode);
    xskUseAttributeSets:
      DoUseAttributeSets(Instr, Focus, Mode, R);
    xskNamespace:
      DoNamespace(Instr, Focus, Mode, R);
    xskIterate:
      DoIterate(Instr, Focus, Mode, R);
    xskBreak:
      DoBreak(Instr, Focus, Mode, R);
    xskNextIteration:
      DoNextIteration(Instr, Focus, Mode);
    xskMap:
      if FC.Xslt40 then
        DoMap40(Instr, Focus, Mode, R)
      else
        DoMap(Instr, Focus, Mode, R);
    xskArray:
      begin
        SavedRule := FRule;
        { with for-each the focus changes }
        if Instr.Test <> nil then
          FRule := nil;
        try
          DoArray(Instr, Focus, Mode, R);
        finally
          FRule := SavedRule;
        end;
      end;
    xskArrayMember:
      DoArrayMember(Instr, Focus, Mode, R);
    xskMapEntry:
      DoMapEntry(Instr, Focus, Mode, R);
    xskExtension:
      if Instr.HasFallback then
        Exec(Instr.Body, Focus, Mode, R)
      else
        Fail(Instr, 'XTDE1450', 'unknown extension instruction <' + LandrixXmlUtf8ToString(Instr.Text) + '>');
  else
    { xsl:when is not compiled as an instruction of its own }
  end;
end;

{ Ctx: the static base URI of the principal module and its doc(),
  doc-available(), unparsed-text() and so on, which read documents as the
  run does (its resolver, the xsl:strip-space of the stylesheet, one tree
  per URI). The other functions of the table (document(), those of the
  other modules and of the stylesheet) under names no expression can
  write, as the index in the table is the one the call has }
procedure TRun.DeclareDocumentFunctions(Ctx: TLandrixXmlXPathStaticContext);
var
  I, K: Integer;
begin
  Ctx.BaseUri := FC.ModuleUris[0];
  for I := 0 to XfnFixedCount + XfnPerModule - 1 do
  begin
    K := I - XfnFixedCount;
    if (K < 0) or (K = XfnDocument) or (K = XfnDocument2) then
      Ctx.DeclareFunction(XsltInternalNamespace, '#m' + LandrixXmlStringToUtf8(IntToStr(I)), 0)
    else
      Ctx.SetFunctionFlags(Ctx.DeclareFunction(FC.FunctionUris[I], FC.FunctionNames[I], FC.FunctionArities[I]),
        FC.FunctionFlags[I]);
  end;
end;

{ the value of a supplied parameter, argument or selection: a string
  as xs:untypedAtomic, a tree's document node (the source's own one if
  it is the source), an XPath expression (Saxon profile, the namespaces
  xml, xs and fn; Selection: with DeclareDocumentFunctions) evaluated
  with Focus }
function TRun.SuppliedSequence(const V: TXsltSuppliedValue; const Focus: TLandrixXmlXPathFocus;
  Selection: Boolean): TLandrixXmlXPathSequence;
var
  It: TLandrixXmlXPathItem;
  X: TLandrixXmlXPathExpression;
  Ctx: TLandrixXmlXPathStaticContext;
  K: Integer;
begin
  case V.Kind of
    0:
      begin
        It.Kind := xikUntypedAtomic;
        It.Node := -1;
        It.Bits := 0;
        It.Text := V.Text;
        It.Payload := nil;
        Result := LandrixXmlXPathEmpty;
        LandrixXmlXPathAppend(Result, It);
      end;
    1:
      if (V.Tree = FSource) or (V.Tree = FGivenSource) then
        Result := LandrixXmlXPathNodeItem(0)
      else
      begin
        { one tree given twice: the same nodes }
        K := 0;
        while (K < FAddedCount) and (FAdded[K] <> V.Tree) do
          Inc(K);
        if K = FAddedCount then
        begin
          if FAddedCount = Length(FAdded) then
          begin
            SetLength(FAdded, 2 * FAddedCount + 4);
            SetLength(FAddedNodes, 2 * FAddedCount + 4);
          end;
          FAdded[K] := V.Tree;
          FAddedNodes[K] := FEvaluator.AddTree(V.Tree);
          Inc(FAddedCount);
        end;
        Result := LandrixXmlXPathNodeItem(FAddedNodes[K]);
      end;
  else
    begin
      Ctx := TLandrixXmlXPathStaticContext.Create;
      try
        Ctx.Profile := XsltProfile[FC.Xslt40];
        if Selection then
          DeclareDocumentFunctions(Ctx);
        X := TLandrixXmlXPathExpression.Create(V.Text, Ctx);
      finally
        Ctx.Free;
      end;
      FParamExprs.Add(X);
      Result := FEvaluator.EvaluateInFocus(X, Focus);
    end;
  end;
end;

{ the initial template or mode parameters of the run, the tunnel ones or
  the others, evaluated (no focus) }
function TRun.SuppliedParams(Tunnel: Boolean): TSuppliedArray;
var
  I, N: Integer;
begin
  Result := nil;
  N := 0;
  for I := 0 to Integer(Length(FSettings.TemplateParams)) - 1 do
    if FSettings.TemplateParams[I].Tunnel = Tunnel then
    begin
      SetLength(Result, N + 1);
      Result[N].Name := FSettings.TemplateParams[I].Name;
      Result[N].Value := SuppliedSequence(FSettings.TemplateParams[I], NoFocus);
      Inc(N);
    end;
end;

{ The initial function (XSLT 3.0 2.3.5): a public or final stylesheet
  function of the name and arity (XTDE0041 if there is none), called with
  the arguments supplied; its result goes to R as the principal result. }
procedure TRun.StartFunction(R: TReceiver);
var
  I, N: Integer;
  T: TXsltTemplate;
  Args: TSequenceArray;
  Items: TLandrixXmlXPathSequence;
begin
  N := Integer(Length(FSettings.FunctionArgs));
  if not FC.InitialFunctions.Find(LandrixXmlUtf8ToKey(FSettings.InitialFunction + '#' +
    LandrixXmlStringToUtf8(IntToStr(N))), I) then
    Fail(nil, 'XTDE0041', 'no public or final stylesheet function ' +
      LandrixXmlUtf8ToString(FSettings.InitialFunction) + ' with ' + IntToStr(N) + ' parameters');
  T := TXsltTemplate(FC.InitialFunctions.Objects[I]);
  Args := nil;
  SetLength(Args, N);
  for I := 0 to N - 1 do
    Args[I] := SuppliedSequence(FSettings.FunctionArgs[I], NoFocus);
  if T.MainFunction = nil then
    Items := CallFunction(T, Args)
  else
    Items := CallForm(T, Args, NoFocus);
  for I := 0 to Integer(Items.Count) - 1 do
    R.Item(Items.Items[I], False);
end;

{ T is a record type of the stylesheet or has one in it }
function HasRecordType(const T: TLandrixXmlXPathSequenceType): Boolean;
var
  I: Integer;
begin
  Result := (T.Kind = xtkRecord) and (T.ContentType <> '');
  I := 0;
  while not Result and (I < LandrixXmlXPathTypePartCount(T)) do
  begin
    Result := HasRecordType(LandrixXmlXPathTypePart(T, I));
    Inc(I);
  end;
end;

procedure TRun.BindGlobals;
var
  I, J, K: Integer;
  G: TXsltGlobal;
  Found: Boolean;
  V: TLandrixXmlXPathSequence;
  Root, GRoot, Late: Integer;
  Supplied: TXsltSuppliedValue;
begin
  FEvaluator.SetGlobalCount(FC.GlobalCount);
  { the context item of the globals: the source's document node, none
    without a source (a use of the context is XPDY0002) or with
    xsl:global-context-item use="absent" (XSLT 3.0) }
  Root := 0;
  if FEmpty <> nil then
  begin
    Root := -1;
    if FC.GlobalContextUse = ContextRequired then
      raise ELandrixXmlXsltError.CreateXslt(xecXslt, 'XTDE3086', 'the stylesheet needs a global context item ' +
        '(xsl:global-context-item use="required")', FC.GlobalContextModule, FC.GlobalContextLine,
        FC.GlobalContextColumn);
  end
  else if FC.GlobalContextUse = ContextAbsent then
    Root := -1
  else if FC.GlobalContextHasAs then
  begin
    try
      V := FEvaluator.ConvertSequence(LandrixXmlXPathNodeItem(0), FC.GlobalContextType, 'the global context item');
    except
      on E: ELandrixXmlXPathError do
        if E.Code = xecLimit then
          raise
        else
          raise ELandrixXmlXsltError.CreateXslt(xecXslt, 'XTTE0590', System.Copy(E.Message,
            Length(E.XPathCode) + 3, MaxInt), FC.GlobalContextModule, FC.GlobalContextLine, FC.GlobalContextColumn);
    end;
    { converted to another item (an atomized document node) }
    if (V.Count <> 1) or (V.Items[0].Kind <> xikNode) or (V.Items[0].Node <> 0) then
      raise ELandrixXmlXsltError.CreateXslt(xecUnsupported, 'FOER0000', 'a global context item converted to ' +
        'another item is not supported', FC.GlobalContextModule, FC.GlobalContextLine, FC.GlobalContextColumn);
  end;
  { with record types (XSLT 4.0) the supplied values for one come after
    all others: an initial value or an integrity constraint may read any
    global variable }
  Late := 0;
  if FC.Records.Count > 0 then
    Late := Integer(FC.Globals.Count);
  for K := 0 to Integer(FC.Globals.Count) + Late - 1 do
  begin
    I := K;
    if K >= Integer(FC.Globals.Count) then
      I := K - Late;
    G := TXsltGlobal(FC.Globals[I]);
    if G.HasStaticItems then
    begin
      if K <> I then
        Continue;
      FEvaluator.BindOwnValue(G.Slot, G.StaticItems);
      Continue;
    end;
    { the value supplied: for a static parameter before loading (the
      run-time parameters do not set it), else for the run }
    Found := False;
    Supplied.Name := G.Name;
    Supplied.Kind := 0;
    Supplied.Text := '';
    Supplied.Tree := nil;
    Supplied.Tunnel := False;
    if G.IsParam and G.IsStatic then
    begin
      if G.StaticKind >= 0 then
      begin
        Found := True;
        Supplied.Kind := G.StaticKind;
        Supplied.Text := G.StaticValue;
      end;
    end
    else if G.IsParam and not G.IsGiven then
      for J := 0 to Integer(Length(FSettings.Params)) - 1 do
        if FSettings.Params[J].Name = G.Name then
        begin
          Found := True;
          Supplied := FSettings.Params[J];
        end;
    if (Late > 0) and ((K = I) = (Found and G.HasAs and HasRecordType(G.AsType))) then
      Continue;
    if Found then
    begin
      V := SuppliedSequence(Supplied, NoFocus);
      if G.HasAs then
        try
          V := FEvaluator.ConvertSequence(V, G.AsType, '$' + LandrixXmlUtf8ToString(G.Name));
        except
          on E: ELandrixXmlXPathError do
            if E.Code = xecLimit then
              raise
            else
              raise ELandrixXmlXsltError.CreateXslt(xecXslt, DeclarationCode(E, 'XTTE0590'),
                System.Copy(E.Message, Length(E.XPathCode) + 3, MaxInt), G.Module, G.Line, G.Column);
        end;
      FEvaluator.BindOwnValue(G.Slot, V);
    end;
    if Found then
      Continue;
    if G.Required and not G.Overridden and not G.IsGiven then
      raise ELandrixXmlXsltError.CreateXslt(xecXslt, 'XTDE0050', 'the required parameter ' +
        LandrixXmlUtf8ToString(G.Name) + ' is not supplied', G.Module, G.Line, G.Column);
    { replaced by an xsl:override and without a value of its own: read
      through xsl:original only, as the empty sequence }
    if G.Overridden and (G.Select = nil) and (G.Call = nil) then
    begin
      FEvaluator.BindOwnValue(G.Slot, LandrixXmlXPathEmpty);
      Continue;
    end;
    { the globals of a library package have no focus (XSLT 3.0 2.3.2) }
    GRoot := Root;
    if (G.Part <> nil) or G.IsField then
      GRoot := -1;
    if G.Select <> nil then
    begin
      if G.HasAs then
        FEvaluator.BindLazyAs(G.Slot, G.Select, GRoot, G.AsType, GlobalTypeCode[G.IsParam])
      else
        FEvaluator.BindLazy(G.Slot, G.Select, GRoot);
    end
    else if G.Call <> nil then
      FEvaluator.BindLazy(G.Slot, G.Call, GRoot)
    else if G.HasAs then
      try
        FEvaluator.BindOwnValue(G.Slot, FEvaluator.ConvertSequence(LandrixXmlXPathEmpty, G.AsType,
          '$' + LandrixXmlUtf8ToString(G.Name)));
      except
        { a parameter without a default whose type needs a value is
          implicitly mandatory (XSLT 3.0 9.2.2): XTDE0050 as with
          required="yes" (Saxon difference: implicitly-mandatory); a
          variable without a value XTTE0570 }
        on E: ELandrixXmlXPathError do
          if G.IsParam then
            raise ELandrixXmlXsltError.CreateXslt(XsltCodeOf(E), 'XTDE0050', 'the parameter ' +
              LandrixXmlUtf8ToString(G.Name) + ' needs a value: ' + System.Copy(E.Message, Length(E.XPathCode) + 3,
              MaxInt), G.Module, G.Line, G.Column)
          else
            raise ELandrixXmlXsltError.CreateXslt(XsltCodeOf(E), 'XTTE0570', System.Copy(E.Message,
              Length(E.XPathCode) + 3, MaxInt), G.Module, G.Line, G.Column);
      end
    else
      FEvaluator.BindOwnValue(G.Slot, LandrixXmlXPathStringItem(''));
  end;
end;

procedure TRun.Start(Target: TLandrixXmlXPathTree);
var
  R: TTreeReceiver;
  Seq: TSequenceReceiver;
  ByResult: TMethodReceiver;
  Into: TReceiver;
  T2: TLandrixXmlXPathTree;
  Mode: TXsltMode;
  T: TXsltTemplate;
  I: Integer;
  Params: TSuppliedArray;
  Written, Accepted, Raw, Separated, Json: Boolean;
  Items, Selection: TLandrixXmlXPathSequence;
  Msg: string;
  SepProps: TXPathOutputProperties;
  Separator: TLandrixXmlUtf8;
begin
  FStackBase := @R;
  FEvaluator.StackBase := PAnsiChar(FStackBase);
  FOutputUri := FSettings.BaseOutputUri;
  FOutputLazyDepth := FEvaluator.LazyDepth;
  { the source document as the initial match selection: the accumulators
    of the initial mode are applicable to it (XSLT 3.0 18.2.2; before a
    global variable asks; a mode that does not exist fails below) }
  if FC.HasAccumulators and (FEmpty = nil) and (FSettings.InitialFunction = '') and
    (FSettings.InitialTemplate = '') and not FSettings.HasSelection then
  begin
    if (FSettings.InitialMode = '') or (FSettings.InitialMode = '#default') then
      Mode := FC.FindMode(FC.DefaultMode)
    else if FSettings.InitialMode = '#unnamed' then
      Mode := FC.FindMode('')
    else
      Mode := FC.FindMode(FSettings.InitialMode);
    if Mode <> nil then
      RestrictAccumulators(0, Mode.Accumulators);
  end;
  BindGlobals;
  Params := nil;
  R := nil;
  Seq := nil;
  ByResult := nil;
  Items := LandrixXmlXPathEmpty;
  { the output definition of the result tree: the one the caller
    serializes with, else xsl:output (TransformToTree: the tree is made
    with its item-separator, XSLT 3.0 2.3.6.1) }
  SepProps := TXPathOutputProperties(FSettings.OutputProps);
  if SepProps = nil then
    SepProps := FC.Output;
  Raw := FSettings.RawResult or
    (FSettings.OutputProps <> nil) and IsRawMethod(TXPathOutputProperties(FSettings.OutputProps));
  { XSLT 4.0: json if the result starts with a map or an array }
  Json := FC.Xslt40 and (FSettings.OutputProps <> nil) and not SepProps.Has('method');
  Separated := not Raw and SepProps.Has('item-separator');
  Separator := SepProps.Value('item-separator', '');
  { TransformToTree: the caller's item-separator (SetOutputProperty) too }
  if (FSettings.OutputProps = nil) and not Raw then
    for I := 0 to Integer(Length(FSettings.OutputNames)) - 1 do
      if FSettings.OutputNames[I] = 'item-separator' then
      begin
        Separated := True;
        Separator := FSettings.OutputValues[I];
      end;
  if Raw or Separated then
  begin
    { TransformToRaw: the raw result; the json and adaptive methods: the
      same, serialized below; a tree method with item-separator: the raw result, made a tree
      below }
    Seq := TSequenceReceiver.Create(Self);
    Seq.BaseUri := FSettings.BaseOutputUri;
    Seq.IgnoreRaw := FSettings.RawResult;
    Into := Seq;
  end
  else
  begin
    Target.BeginBuild(True);
    R := TTreeReceiver.Create(Self, Target, True);
    R.FRawProps := TXPathOutputProperties(FSettings.PrincipalRaw);
    R.FFinalTree := True;
    Into := R;
    if Json then
    begin
      ByResult := TMethodReceiver.Create(Self, R, FSettings.BaseOutputUri);
      Into := ByResult;
    end;
  end;
  FImplicit := Target;
  FImplicitReceiver := R;
  FImplicitSeq := Seq;
  FImplicitMethod := ByResult;
  try
    if FSettings.InitialFunction <> '' then
      StartFunction(Into)
    else if FSettings.InitialTemplate <> '' then
    begin
      { the initial mode first (Saxon) }
      if FSettings.InitialMode <> '' then
        CheckInitialMode;
      T := FC.FindNamedTemplate(FSettings.InitialTemplate);
      { one the package accepts from a package it uses as public or final }
      Accepted := (T = nil) and FC.AcceptedTemplates.Find(LandrixXmlUtf8ToKey(FSettings.InitialTemplate), I);
      if Accepted then
        T := TXsltTemplate(FC.AcceptedTemplates.Objects[I]);
      if T = nil then
        Fail(nil, 'XTDE0040', 'no template named ' + LandrixXmlUtf8ToString(FSettings.InitialTemplate));
      { a named template of a package that is neither public nor final }
      if not T.IsPublic and not Accepted then
        Fail(nil, 'XTDE0040', 'the template ' + LandrixXmlUtf8ToString(FSettings.InitialTemplate) +
          ' is neither public nor final');
      { bound as by xsl:call-template (XTDE0700 for a required one not
        supplied, in every version) }
      Params := SuppliedParams(False);
      FTunnel := SuppliedParams(True);
      { the current mode of the initial template: the unnamed mode, also
        with an initial mode (checked above), as in Saxon }
      Mode := FC.FindMode('');
      { the global context item (absent with xsl:global-context-item
        use="absent") }
      if (FEmpty = nil) and (FC.GlobalContextUse <> ContextAbsent) then
        Invoke(T, NodeFocus(0, 1, 1), Mode, Params, Into)
      else
        Invoke(T, NoFocus, Mode, Params, Into);
    end
    else
    begin
      if FSettings.HasSelection then
      begin
        { the initial match selection, with the source's document node
          as the focus }
        if FEmpty = nil then
          Selection := SuppliedSequence(FSettings.Selection, NodeFocus(0, 1, 1), True)
        else
          Selection := SuppliedSequence(FSettings.Selection, NoFocus, True);
      end
      else
      begin
        if (FEmpty <> nil) and (FSettings.InitialMode <> '') then
          Fail(nil, 'XTDE0044', 'an initial mode without a source document');
        if FEmpty <> nil then
          Fail(nil, 'XTDE0040', 'neither a source document nor an initial template');
        Selection := LandrixXmlXPathNodeItem(0);
      end;
      { none given: the default mode, else an eligible one }
      if FSettings.InitialMode = '' then
        Mode := FC.FindMode(FC.DefaultMode)
      else
        Mode := CheckInitialMode;
      Params := SuppliedParams(False);
      FTunnel := SuppliedParams(True);
      { the documents of an initial match selection that was supplied:
        the accumulators of the initial mode (XSLT 3.0 18.2.2) }
      if FC.HasAccumulators and FSettings.HasSelection then
        for I := 0 to Integer(Selection.Count) - 1 do
          if (Selection.Items[I].Kind = xikNode) and (TreeNode(Selection.Items[I].Node) >= 0) then
            RestrictAccumulators(TreeNode(Selection.Items[I].Node), Mode.Accumulators);
      ApplyTemplates(nil, Selection, Mode, Params, Into);
    end;
    if R <> nil then
    begin
      R.Finish;
      Written := R.FWritten;
      if (ByResult <> nil) and (ByResult.Items <> nil) then
      begin
        Items := ByResult.Items.Items;
        Written := True;
        Raw := True;
      end;
    end
    else
    begin
      Items := Seq.Items;
      Written := Items.Count > 0;
      if Json and StartsAsJson(Items) then
      begin
        Raw := True;
        Separated := False;
      end;
    end;
    Json := Json and Raw;
  finally
    FImplicitReceiver := nil;
    FImplicitSeq := nil;
    FImplicitMethod := nil;
    ByResult.Free;
    R.Free;
    Seq.Free;
  end;
  { an xsl:result-document made the principal result: it is the result
    (an implicit one besides it is XTDE1490, also an empty string) }
  if FSettings.RawResult then
  begin
    if FPrincipalMade and Written then
      Fail(nil, 'XTDE1490', 'the principal result is written by xsl:result-document and by the templates');
    if not FPrincipalMade then
      FRawItems := Items;
  end
  else if FPrincipal <> nil then
  begin
    { Target holds the implicit result only when it was built into it
      (not with a raw or separated result, which leaves Target as the
      caller gave it) }
    if (not (Raw or Separated) and (Target.Count > 1)) or Written then
      Fail(nil, 'XTDE1490', 'the principal result is written by xsl:result-document and by the templates');
    T2 := FPrincipal;
    FPrincipal := nil;
    I := AddTree(T2);
    Target.BeginBuild(True);
    R := TTreeReceiver.Create(Self, Target, True);
    try
      CopyNode(I, R);
      R.Finish;
    finally
      R.Free;
    end;
    Target.BaseUri := T2.BaseUri;
    FSettings.PrincipalProperties := FPrincipalProps;
    FPrincipalProps := nil;
  end
  else
  begin
    { the implicit result with properties that do not go with its method
      (the caller's build-tree="yes" with json or adaptive) }
    if FSettings.OutputProps <> nil then
    begin
      Msg := XsltOutputConflict(TXPathOutputProperties(FSettings.OutputProps));
      if Msg <> '' then
        raise ELandrixXmlXsltError.CreateXslt(xecUnsupported, 'FOER0000', 'the output property ' + Msg +
          ' is not supported', '', 0, 0);
    end;
    if Json then
      TXPathOutputProperties(FSettings.OutputProps).SetValue('method', 'json');
    if FC.Xslt40 and (FSettings.OutputProps <> nil) then
      LandrixXmlXPathOutputRules40(FSettings.OutputProps);
    if Separated then
      SeparatedTree(Items, Separator, Target,
        TXPathOutputProperties(FSettings.PrincipalRaw))
    else if Raw then
      TextTree(Target, RawOutput(FEvaluator, Items, TXPathOutputProperties(FSettings.OutputProps),
        FSettings.ForceUtf8));
    { the implicit result is one with an empty href: the base output URI }
    Target.BaseUri := FSettings.BaseOutputUri;
  end;
  { the run succeeded: the secondary results go to the transformer }
  FResults.OwnsObjects := False;
  for I := 0 to Integer(FResults.Count) - 1 do
    FSettings.ResultDocuments.Add(FResults[I]);
  FResults.Clear;
  FResults.OwnsObjects := True;
end;

{ --- TRunKeeper ------------------------------------------------------------ }

destructor TRunKeeper.Destroy;
begin
  Evaluator.Free;
  Trees.Free;
  Empty.Free;
  Stripped.Free;
  inherited Destroy;
end;

{ The raw result of the run (after Start). The evaluator and the trees go
  to a TRunKeeper; the evaluator drops first what refers to the run and
  the stylesheet (the functions, the global variables and kept values
  with their expressions): the items need none of it, a function item
  holds its compiled code itself. }
function TRun.TakeRaw: TLandrixXmlXPathResult;
var
  Keeper: TRunKeeper;
  Ref: IInterface;
begin
  FEvaluator.SetGlobalCount(0);
  FEvaluator.Functions := nil;
  FEvaluator.StackBase := nil;
  Keeper := TRunKeeper.Create;
  Ref := Keeper;
  Result := LandrixXmlXPathMakeResult(FEvaluator, FRawItems, Ref);
  Keeper.Evaluator := FEvaluator;
  FEvaluator := nil;
  Keeper.Trees := FTrees;
  FTrees := nil;
  Keeper.Empty := FEmpty;
  FEmpty := nil;
  Keeper.Stripped := FStripped;
  FStripped := nil;
end;

procedure XsltRun(Compiled: TObject; Settings: TXsltRunSettings; Source, Target: TLandrixXmlXPathTree);
var
  Run: TRun;
begin
  Run := TRun.Create(TXsltCompiled(Compiled), Settings, Source);
  try
    Run.Start(Target);
  finally
    Run.Free;
  end;
end;

function XsltRunRaw(Compiled: TObject; Settings: TXsltRunSettings; Source: TLandrixXmlXPathTree): TLandrixXmlXPathResult;
var
  Run: TRun;
begin
  Settings.RawResult := True;
  Run := TRun.Create(TXsltCompiled(Compiled), Settings, Source);
  try
    Run.Start(nil);
    Result := Run.TakeRaw;
  finally
    Run.Free;
  end;
end;

initialization
  ParseXsltSignatures;
end.
