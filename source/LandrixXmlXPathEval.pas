{ LandrixXml - dependency-free XML library for Delphi and Free Pascal.

  Copyright (c) 2026 Landrix Software
  Licensed under the MIT License. See the LICENSE file in the project root
  or https://opensource.org/licenses/MIT for the full license text.

  Evaluates compiled XPath expressions (LandrixXmlXPath) on a tree
  (LandrixXmlXPathTree) as Saxon HE does without a schema: the typed
  value of a node is xs:untypedAtomic (xs:string for comments,
  processing instructions and namespace nodes), which becomes xs:double in arithmetic
  and in comparisons with numbers (in xppXPath40 the primitive type of the
  number there) and xs:string in comparisons with
  strings; decimal division follows Saxon's scale rule
  (LandrixXmlDecimal); doubles are computed in software (LandrixXmlDouble)
  and written as Saxon writes them; strings are compared by code point;
  fn:upper-case and fn:lower-case map as Saxon does (U+00DF becomes SS;
  the table is generated from Saxon).

  Profiles (TLandrixXmlXPathStaticContext.Profile, kept by every
  compiled expression): xppXPath20 follows XPath 2.0 and XML Schema 1.0
  where Saxon applies XPath 3.1 rules; xppXPath31 behaves as Saxon HE 12
  does in the KoSIT validator (LandrixXmlSchematron uses it), but for the
  differences marked "Saxon difference" (see the README). The tested
  differences of the two are listed in tests/data/xpath/profiles.txt.
  xppXPath40 is experimental: xppXPath31 with the parts of XPath 4.0 that
  the README lists.

  Like Saxon the evaluator does not evaluate what it does not need: "and"
  and "or" decide on either operand (an error in one operand does not
  matter if the other decides), variables are evaluated when first used,
  "if" evaluates one branch, "some" and "every" stop at the first decisive
  item. Dynamic errors raise ELandrixXmlXPathError with the W3C code
  (FORG0001 invalid cast, XPTY0004 type error, FOAR0001 division by zero,
  FORX0003 regex matching the empty string, ...).

  Variables: the slots of the static context are bound before an
  expression is evaluated (BindValue, or BindLazy for an expression that
  is evaluated on first use); slots below GlobalCount are shared by all
  frames (global variables), the others belong to the current frame (the
  variables of a Schematron rule, or the parameters and local variables
  of a user function). for, some and every use slots of their own.

  Not supported (a dynamic error XPST0017 or FOER0000, never a wrong
  value): ranges ("to") of more than 10,000,000 items (FOAR0002;
  Saxon would stream them; not in "X = (A to B)" for integers, which
  compares with the bounds). Unlike Saxon the binding sequence of for,
  some and every is evaluated before the first item is used, so an error
  in a later item is raised even if an earlier one decides. Errors of the
  number units (an exponent out of range) are raised as FOAR0002 or
  FOCA0002. Dates follow XML Schema 1.0 as LandrixXmlXsdTypes reads them
  (time zones up to 14:00, any number of fraction digits), where Saxon
  accepts more and keeps nanoseconds; the Saxon profile has the year 0
  of XML Schema 1.1 besides.
  fn:round and fn:round-half-to-even round large integers exactly
  (Saxon goes through xs:double there).

  An evaluator keeps the value of every subexpression that depends
  neither on the focus (context item, position, size) nor on current()
  nor on a variable other than a global one, such as an absolute path or
  count(//x): it is computed once per evaluator, as the rule sets ask for
  the same totals on every line of an invoice. Binding a global variable
  or SetGlobalCount drops the kept values; ClearCache too, which is needed
  only when the tree is loaded again while the evaluator lives.
  In the same way MatchPattern keeps the nodes that a step with a
  positional predicate selects from a parent (see SelectsKept).
  A child step name[@attribute = value] whose value does not depend on
  the focus (the code lists of the rule sets) goes through an index of
  the parent's children by that attribute, built on first use; it
  depends only on the trees, ClearCache and AddDocument drop it.

  Further documents: AddDocument gives document(Uri) a tree (the XSLT
  function, with the URI as the only argument, as Schematron rules use it
  for code lists). The nodes of all trees are numbered in one space: the
  evaluator's tree first, then each added tree from its base on; "/" and
  root() give the root of the node's own tree. Kept values of rooted
  paths hold for the evaluator's tree; from a node of an added tree they
  are computed again. AddTree adds a tree without a URI (the temporary
  trees of XSLT): it only gets node numbers after those already given,
  nothing kept is forgotten, so it is cheap enough for every constructed
  value. fn:analyze-string, fn:parse-xml and fn:parse-xml-fragment make
  such a tree themselves for each call; the
  evaluator keeps it until it is freed (TreeOfNode finds the tree of a
  result node), so a result holding such a node must not outlive the
  evaluator, and the memory of an evaluator calling it again and again
  grows with every call.

  Namespace nodes (the axis namespace::) are in no tree: they have
  numbers above those of all trees, given when they are first met, and
  the evaluator keeps the parent, the prefix and the URI of each until
  ClearCache; TreeOfNode raises xecUnsupported for one. Document order is
  that of CompareNodes, not of the numbers.

  Text resources (not in xppXPath20): AddTextResource gives
  fn:unparsed-text, fn:unparsed-text-lines, fn:unparsed-text-available
  and fn:json-doc the bytes of a URI (relative: against the static base
  URI of the expression, if it has one); the
  evaluator never reads a file or the network. The decoding, the JSON
  tokenizer and parser (fn:parse-json, without recursion) are in
  LandrixXmlXPathJson.inc.

  EvaluatePattern evaluates a path as the nodes an XSLT match pattern
  matches: a dynamic error in a predicate of one of its steps means that
  the item does not match (XSLT 3.0, 5.5.4), so the other items are kept.
  Later predicates that may use the position count as in Saxon (see
  ApplyPredicates): a[p][1] and a[p][position() < 3] still match the
  items before the failing one, a[p][last()] matches nothing. In a union a node one branch failed on does
  not match a later branch; only a failure on the branch's last step
  counts for that, not one on a step above it (MatchesPattern, for the
  XSLT units, tries the later branches: tests/data/xslt,
  pattern-union-error).
  Errors inside such a predicate (in a nested path) are not caught below
  it. Not caught at all: a circular variable (XTDE0640) and what is not
  supported (FOER0000, XPST0017), which must stay visible. The path is
  evaluated as given: a Schematron context must already be written as
  the nodes it selects (//a for the pattern a). }

unit LandrixXmlXPathEval;

{$I LandrixXml.inc}

interface

uses
  SysUtils,
  Classes,
  LandrixXmlBase,
  LandrixXmlDecimal,
  LandrixXmlDouble,
  Contnrs,
  LandrixXmlRegex,
  LandrixXmlUnicode,
  LandrixXmlNormalize,
  LandrixXmlXsdTypes,
  LandrixXmlXPathTree,
  LandrixXmlXPath;

{$IFDEF FPC}
  { again below the uses clause: FPC 3.2.4 on aarch64-darwin reported note
    6058 for the Move calls below although LandrixXml.inc switches it off
    (seen in the Mac build of a program that uses this unit first) }
  {$WARN 6058 OFF}
{$ENDIF}

const
  { see TLandrixXmlXPathEvaluator.Sandboxed }
  LandrixXmlXPathSandbox = '#sandbox:';

type
  { The value an item refers to (the digits of an xs:decimal or of an
    xs:integer beyond Int64, a date). It never changes once made, so
    items, copies of sequences and threads share it. }
  ILandrixXmlXPathValue = interface
    function Instance: TObject;
  end;

  { An item: a node of the tree (Node) or an atomic value. Internal, public
    because the evaluator's records need it; read the values through the
    evaluator, the layout changes with the supported types. }
  TLandrixXmlXPathItem = record
    Kind: TLandrixXmlXPathItemKind;
    Node: Integer;
    { xs:double: the bit pattern; xs:boolean: 0 or 1; xs:integer: the
      value if it fits (Payload nil) }
    Bits: Int64;
    { strings, untypedAtomic, anyURI, and the lexical form of dates }
    Text: TLandrixXmlUtf8;
    { xs:decimal, a large xs:integer, dates, a function item }
    Payload: ILandrixXmlXPathValue;
  end;
  TLandrixXmlXPathItems = array of TLandrixXmlXPathItem;

  { internal, as the items }
  TLandrixXmlXPathSequence = record
    Items: TLandrixXmlXPathItems;
    Count: Integer;
  end;

  { The focus of an evaluation: a context node (Node, Item empty), an
    atomic context item (Node -1, Item one item) or none (Node -1, Item
    empty, Position and Size 0); Position from 1 to Size otherwise. }
  TLandrixXmlXPathFocus = record
    Node: Integer;
    Item: TLandrixXmlXPathSequence;
    Position: Integer;
    Size: Integer;
  end;

  TLandrixXmlXPathEvaluator = class;
  TLandrixXmlXPathFunctionDef = class;

  { The members of an array or the values of a map (for the unit-level
    routines on maps and arrays below) }
  TLandrixXmlXPathSequences = array of TLandrixXmlXPathSequence;

  { Internal to the XSLT units, not documented and subject to change:
    XPTY0004 of function coercion, a function item of another arity than
    the expected function type. A declaration with a type error code of
    its own (an XSLT variable or parameter) keeps XPTY0004 for it. So it
    does for an error of the integrity constraint or an initial value of
    a record type (XPath 4.0), raised as this class too. }
  ELandrixXmlXPathCoercionError = class(ELandrixXmlXPathError);

  { Internal as well: raised by fn:error, an error of the expression
    itself, also with the code FOER0000, which otherwise marks what is
    not supported }
  ELandrixXmlXPathRaised = class(ELandrixXmlXPathError);

  { A user function implemented by the caller (internal): the arguments are
    evaluated (not converted to the parameter types), Focus is the caller's,
    and current() keeps the caller's node (unlike in a user function with a
    body). It may evaluate other expressions with the evaluator (they share
    the current frame of variables); it raises ELandrixXmlXPathError for a
    dynamic error. The evaluator keeps the items of the result (a map or array
    made from it shares them), and those of Args may be kept elsewhere: the
    function changes neither afterwards. }
  TLandrixXmlXPathHostFunction = function(Evaluator: TLandrixXmlXPathEvaluator; Def: TLandrixXmlXPathFunctionDef;
    const Args: array of TLandrixXmlXPathSequence; const Focus: TLandrixXmlXPathFocus): TLandrixXmlXPathSequence of object;
  { what a function item of a volatile host function keeps of the dynamic
    context of the host (HostContext when it is called), nil for nothing }
  TLandrixXmlXPathHostCapture = function(Def: TLandrixXmlXPathFunctionDef): ILandrixXmlXPathValue of object;
  { the option strip-space of fn:doc and the XSLT function document() }
  TLandrixXmlXPathStripSpace = (xspConditional, xspAll, xspNone);
  { the bytes of the text resource Href, relative to Base; False if there
    is none }
  TLandrixXmlXPathHostText = function(const Href, Base: TLandrixXmlUtf8; out Bytes: TLandrixXmlUtf8): Boolean of object;
  { the document node of Href, relative to Base; if there is none, -1 with
    Available, else an error }
  TLandrixXmlXPathHostDocument = function(const Href, Base: TLandrixXmlUtf8; Strip: TLandrixXmlXPathStripSpace;
    Available: Boolean): Integer of object;
  { for a labeled record type of the host: the initial value of the field
    Field (from 0) of Def; whether Item, a map with the entries of a
    record, satisfies the integrity constraint of Def itself }
  TLandrixXmlXPathHostField = function(Def: TLandrixXmlXPathRecordDef;
    Field: Integer): TLandrixXmlXPathSequence of object;
  TLandrixXmlXPathHostWhere = function(Def: TLandrixXmlXPathRecordDef;
    const Item: TLandrixXmlXPathItem): Boolean of object;

  TLandrixXmlXPathSlotState = (xssUnbound, xssValue, xssLazy, xssEvaluating, xssError);

  TLandrixXmlXPathSlot = record
    State: TLandrixXmlXPathSlotState;
    Value: TLandrixXmlXPathSequence;
    Expression: TLandrixXmlXPathExpression;
    ContextNode: Integer;
    ErrorCode: string;
    ErrorMessage: string;
    { the library error code of the error (xecUnsupported stays so) }
    ErrorLibCode: TLandrixXmlErrorCode;
    { the error came from fn:error }
    ErrorRaised: Boolean;
    { the error was one of function coercion (ELandrixXmlXPathCoercionError) }
    ErrorCoercion: Boolean;
    { the declared type the value is converted to (xsl:variable as=) }
    DeclaredType: TLandrixXmlXPathSequenceType;
    { the error code when the value does not match DeclaredType ('': that
      of the conversion) }
    TypeErrorCode: string;
  end;
  TLandrixXmlXPathSlots = array of TLandrixXmlXPathSlot;

  { a let binding not evaluated yet (internal) }
  TLandrixXmlXPathLetBinding = record
    Node: Integer;
    Context: Integer;
    Position: Integer;
    Size: Integer;
    ContextItem: TLandrixXmlXPathSequence;
  end;

  { A user function: parameters and local variables are slots of the
    static context its expressions were compiled with (whose first
    GlobalCount variables are the globals); locals are evaluated lazily,
    the body gives the result. Owned by the caller. ParamTypes and
    ResultType (no "as": item()*) are also the signature of a reference
    to it (name#N), for a host function too, which they do not convert. }
  TLandrixXmlXPathFunctionDef = class
  private
    FSerial: Int64;
  public
    ParamSlots: array of Integer;
    ParamTypes: array of TLandrixXmlXPathSequenceType;
    LocalSlots: array of Integer;
    LocalExpressions: array of TLandrixXmlXPathExpression;
    LocalTypes: array of TLandrixXmlXPathSequenceType;
    Body: TLandrixXmlXPathExpression;
    ResultType: TLandrixXmlXPathSequenceType;
    { the number of variables of the function's static context }
    FrameSize: Integer;
    Name: string;
    { set: the function is the caller's, Body and the slots are not used
      (see TLandrixXmlXPathHostFunction); Tag is the caller's }
    Host: TLandrixXmlXPathHostFunction;
    Tag: Integer;
    constructor Create;
    { a number no other definition of the process has (a function item
      tells its definition from a later one at the same address) }
    property Serial: Int64 read FSerial;
  end;

  TLandrixXmlXPathTreeArray = array of TLandrixXmlXPathTree;

  { The namespace nodes that have a number so far: they are in no tree.
    The node with the number $40000000 + First + I has the
    parent Owners[I] (the number of an element, -1 for none), the
    prefix Prefixes[I] ('' for the default namespace) and the URI
    Uris[I]; only the first Count entries are in use. }
  TLandrixXmlXPathNamespaceNodes = record
    First: Integer;
    Count: Integer;
    Owners: TLandrixXmlXPathIntArray;
    Prefixes: TLandrixXmlUtf8Array;
    Uris: TLandrixXmlUtf8Array;
  end;

  { The result of Evaluate, and of TLandrixXmlXsltTransformer.TransformToRaw:
    the items of a sequence. Indexes are numbered from 0; an index out of
    range raises ELandrixXmlError (xecInvalidArgument). The caller frees
    the object, and every result MapKey, MapValue and ArrayMember return;
    each of these stays valid when the result it comes from is freed.
    Trees are not owned: a result with nodes (also in its maps and
    arrays) needs every tree the evaluator had (its own and the added
    ones), unchanged, and, for the nodes
    fn:parse-xml, fn:parse-xml-fragment, fn:json-to-xml and
    fn:analyze-string make, the evaluator. A result of TransformToRaw
    keeps alive what its run made (see there). One thread at a time uses
    a result and those made from it. }
  TLandrixXmlXPathResult = class
  private
    FItems: TLandrixXmlXPathSequence;
    FTree: TLandrixXmlXPathTree;
    { the trees AddDocument and AddTree gave the evaluator and their bases
      (the first FDocCount entries) }
    FDocTrees: TLandrixXmlXPathTreeArray;
    FDocBases: TLandrixXmlXPathIntArray;
    FDocCount: Integer;
    { the namespace nodes the evaluator had }
    FNamespaces: TLandrixXmlXPathNamespaceNodes;
    { the identities the evaluator had (FIdentity, FContextIdentity there):
      a map or array bound to others cannot be read }
    FIdentity: IInterface;
    FContextIdentity: IInterface;
    { what keeps the evaluator and the trees of an XSLT run alive (nil for
      Evaluate); shared by the results made from this one }
    FKeeper: IInterface;
    { per item the keys and values of a map MapKey or MapValue has read
      (nil: not read yet), so that the entries of a map are collected
      only once }
    FKeys: array of TLandrixXmlXPathItems;
    FValues: array of TLandrixXmlXPathSequences;
    procedure CheckIndex(Index: Integer);
    procedure CheckContainer(Index: Integer; AKind: TLandrixXmlXPathItemKind);
    function NamespaceEntry(Index: Integer): Integer;
    procedure ReadEntries(Index, Entry: Integer);
    function Part(const S: TLandrixXmlXPathSequence): TLandrixXmlXPathResult;
    function JNodeString(Index: Integer): TLandrixXmlUtf8;
    function GetCount: Integer;
    function GetKind(Index: Integer): TLandrixXmlXPathItemKind;
    function GetNode(Index: Integer): Integer;
  public
    property Count: Integer read GetCount;
    property Kind[Index: Integer]: TLandrixXmlXPathItemKind read GetKind;
    { the node of a node item (an index into the tree; from Tree.Count on a
      node of another tree the evaluator had, see NodeTree; for a
      namespace node a number that is in no tree, see IsNamespaceNode), -1
      for atomic values and function items }
    property Node[Index: Integer]: Integer read GetNode;
    { the tree of a node item and the index of the node in it; nil and -1
      for a namespace node, atomic value, function item, map or array. The
      result
      does not hand the tree over: do not free or change it, and use a
      tree the caller did not give no longer than the result lives (see
      above). }
    function NodeTree(Index: Integer; out LocalNode: Integer): TLandrixXmlXPathTree;
    { whether the item is a namespace node (Kind xikNode): the axis
      namespace:: gives them, and no tree holds them }
    function IsNamespaceNode(Index: Integer): Boolean;
    { The prefix of a namespace node ('' for the default namespace), its
      namespace URI (also its string value) and its parent: the tree of
      the element and the index of the element in it, nil and -1 for a
      namespace node without a parent. The tree is as for NodeTree. An
      item that is no namespace node raises ELandrixXmlError
      (xecInvalidArgument). }
    function NamespacePrefixUtf8(Index: Integer): TLandrixXmlUtf8;
    function NamespaceUriUtf8(Index: Integer): TLandrixXmlUtf8;
    function NamespaceParent(Index: Integer; out LocalNode: Integer): TLandrixXmlXPathTree;
    { The entries of a map (Kind xikMap) in the order they were put in:
      their number, the key (one atomic value) and the value (any
      sequence) of the entry Entry (from 0). The members of an array
      (Kind xikArray): their number and the member Member (from 0; any
      sequence). An item of another kind and an Entry or Member out of
      range raise ELandrixXmlError (xecInvalidArgument); a map or array
      with nodes or functions of another evaluator, or of a dynamic
      context the evaluator no longer had, raises FOER0000. }
    function MapSize(Index: Integer): Integer;
    function MapKey(Index, Entry: Integer): TLandrixXmlXPathResult;
    function MapValue(Index, Entry: Integer): TLandrixXmlXPathResult;
    function ArraySize(Index: Integer): Integer;
    function ArrayMember(Index, Member: Integer): TLandrixXmlXPathResult;
    { The key and the value of a JNode (Kind xikJNode, only in xppXPath40),
      a node in a tree of maps and arrays: the key of a map entry or the
      position (from 1) of an array member, one atomic value, no item for
      a JNode without a key (the root of a tree); the value is any
      sequence. An item of another kind raises ELandrixXmlError
      (xecInvalidArgument), a JNode of another evaluator, or with nodes
      or functions of a dynamic context the evaluator no longer had,
      FOER0000. }
    function JNodeKey(Index: Integer): TLandrixXmlXPathResult;
    function JNodeValue(Index: Integer): TLandrixXmlXPathResult;
    { the string value of the item (fn:string), of a JNode that of its
      value (empty if that is empty, XPTY0004 if it has several items); a
      function item, map or array (Kind xikFunction, xikMap, xikArray; not
      in xppXPath20) has none: FOTY0014 }
    function StringValueUtf8(Index: Integer): TLandrixXmlUtf8;
    { the XPath type name: xs:string, xs:decimal, ...; node() for nodes,
      function(*) for function items, map(*), array(*), jnode() }
    function TypeName(Index: Integer): string;
    { the effective boolean value of the whole result (FORG0006 for a
      function item, unless a node or JNode comes first) }
    function AsBoolean: Boolean;
  end;

{$IFDEF LANDRIXXML_CHECK_SIGNATURES}
  { A built-in function call being evaluated, for the signature check:
    the values of the arguments the function evaluated (Have) and the
    argument node being evaluated now (Busy, -1 for none). }
  TLandrixXmlXPathCheckedCall = record
    { the node of the call in the node array Nodes (of the expression
      being evaluated then) }
    Nodes: TLandrixXmlXPathAstNodes;
    Index: Integer;
    Busy: Integer;
    Args: array of TLandrixXmlXPathSequence;
    Have: array of Boolean;
  end;
{$ENDIF}

  TLandrixXmlXPathEvaluator = class
  private
    FTree: TLandrixXmlXPathTree;
    { the empty tree of Create(nil) }
    FNoTree: TLandrixXmlXPathTree;
{$IFDEF LANDRIXXML_CHECK_SIGNATURES}
    { the calls of built-in functions being evaluated, innermost last; the
      parsed declared types by function, arity and profile (objects of
      TCheckedTypes); the static context they are parsed with }
    FCheckCalls: array of TLandrixXmlXPathCheckedCall;
    FCheckCount: Integer;
    FCheckTypes: TStringList;
    FCheckContext: TLandrixXmlXPathStaticContext;
{$ENDIF}
    { the signatures of built-in forms as function items (objects of
      TBuiltinSignature by function, arity and profile) and the static
      context they are parsed with; nil until the first one }
    FSignatures: TStringList;
    FSignatureContext: TLandrixXmlXPathStaticContext;
    { the labeled record types of the library by their number (0 is none):
      the local names, nil until needed, and the fields, each read when it
      is needed. After them those of the host (FRecordDefs) }
    FRecordNames: TLandrixXmlUtf8Array;
    FRecordFields: array of TLandrixXmlXPathSequenceType;
    { AddDocument and AddTree: the URIs, trees and the first node number
      of each (the first FDocCount entries; the arrays grow by doubling);
      FDocNamed: added with AddDocument (fn:doc finds it) }
    FDocUris: TLandrixXmlUtf8Array;
    FDocTrees: TLandrixXmlXPathTreeArray;
    FDocBases: TLandrixXmlXPathIntArray;
    FDocNamed: array of Boolean;
    FDocCount: Integer;
    { the first node number after the added trees (only if there are any);
      the entry of a released tree (ReleaseTree) is nil and keeps its
      numbers }
    FDocEnd: Int64;
    { the namespace nodes numbered so far (NamespaceNumber) and the index
      of those with a parent by parent and prefix (open addressing: entry +
      1, 0 for a free slot; a power of two, at most half full); nil until
      the first one. ComputeBases starts them anew. }
    FNamespaces: TLandrixXmlXPathNamespaceNodes;
    FNamespaceSlots: TLandrixXmlXPathIntArray;
    { see HeldNodes }
    FHeldNodes: Int64;
    { the trees fn:jtree has made }
    FJTreeCount: Int64;
    { AddTextResource: the URIs, bytes and encodings (the first
      FTextCount entries, one per URI; the arrays grow by doubling) and
      their index by URI (open addressing: entry + 1, 0 for a free slot;
      a power of two, at most half full) }
    FTextUris: TLandrixXmlUtf8Array;
    FTextBytes: TLandrixXmlUtf8Array;
    FTextEncodings: TLandrixXmlUtf8Array;
    FTextCount: Integer;
    FTextSlots: array of Integer;
    FGlobalCount: Integer;
    FGlobals: TLandrixXmlXPathSlots;
    FFrame: TLandrixXmlXPathSlots;
    { PushFrame: the frames below the current one }
    FFrameStack: array of TLandrixXmlXPathSlots;
    FFrameTop: Integer;
    { slots of for, some and every: a stack, one block per expression being evaluated }
    FLocals: array of TLandrixXmlXPathSequence;
    { per local slot of a let not read yet (FLocals[K].Count -1): the
      binding and the focus it is evaluated in }
    FLetBindings: array of TLandrixXmlXPathLetBinding;
    FLocalTop: Integer;
    FFunctions: TList;
    FCurrentNode: Integer;
    FHostExpression: TLandrixXmlXPathExpression;
    FHostProperties: TLandrixXmlXPathSequence;
    FLazyDepth: Integer;
    { let bindings being evaluated (with FLazyDepth: MaxLazyDepth) }
    FLetDepth: Integer;
    FDepth: Integer;
    { nested calls of function items that are no user function (EnterInner) }
    FInnerDepth: Integer;
    FMaxDepth: Integer;
    FMaxStackBytes: Integer;
    { the maps and arrays (payloads) found to match a map, array or
      function type (its parts) within one outermost match of a sequence
      or of maps and arrays (FMatchLevel > 0, Inc(FMatchLevel)): an open
      addressing table, nil for a free slot, so a value shared by many
      members or items is read once per type }
    FMatchValues: array of Pointer;
    FMatchTypes: array of Pointer;
    FMatchCount: Integer;
    FMatchLevel: Integer;
    { the stack address at the outermost user function call }
    FStackBase: Pointer;
    { evaluations running within each other (host functions may start
      one), and the stack address where the outermost one started (nil:
      not checked) }
    FEvalNest: Integer;
    FEvalStackBase: PAnsiChar;
    { StackBase: the stack address the budget counts from (nil: where the
      outermost evaluation starts) }
    FFixedStackBase: PAnsiChar;
    { the implicit time zone and the current dateTime (FHasClock: read
      or set) }
    FImplicitTimeZone: Integer;
    FClock: TLandrixXmlXsdDateTime;
    FHasClock: Boolean;
    { compiled patterns: the dialect ("2" or "3"), flags, #0, the pattern (UTF-8) and the regex }
    FRegexKeys: TLandrixXmlUtf8Array;
    FRegexes: TObjectList;
    { the trees the evaluator made itself (fn:analyze-string), freed with
      it; nil until the first }
    FOwnTrees: TObjectList;
    { the compiled regular expressions by key hash (open addressing, -1 =
      free); at RegexCacheSize entries the cache starts over, as patterns
      can come from a document }
    FRegexSlots: array of Integer;
    { the expression being evaluated and the base of its local slots }
    FExpr: TLandrixXmlXPathCode;
    FNodes: TLandrixXmlXPathAstNodes;
    FLocalBase: Integer;
    { kept values of context-free subexpressions: one entry per expression
      (owned by FCaches, found by FCacheTable), FCache that of FExpr }
    FCaches: TObjectList;
    FCacheTable: array of TObject;
    FCache: TObject;
    { the node being computed for its entry, so that Eval does not look again }
    FBypass: Integer;
    { the "and" or "or" that some or every is evaluating as its condition
      (FLoopCache: the entry of its expression, FLoopBody: its node, -1 if
      none) and the values of its operands that are the same for every
      item of the loop, once they are known }
    FLoopCache: TObject;
    FLoopBody: Integer;
    FLoopHave: array[0..1] of Boolean;
    FLoopValue: array[0..1] of Boolean;
    { counts the events after which another evaluation may give another
      value: a tree AddDocument or AddTree numbered (parse-xml, a
      temporary tree of XSLT, a host function's tree) and a call of a
      user function flagged xffVolatile (also through a function item,
      which the static analysis cannot see). A value whose evaluation had
      one is not kept, a key value that had one counted by
      FUnstableEvents too is that of the first child only (see
      KeyedStep). Int64: it does not wrap around. }
    FVolatileEvents: Int64;
    { the events of FVolatileEvents without the calls of functions
      flagged xffStable: after one of these, the same expression
      evaluated again at the same place may give another value (see
      AttributePredicate) }
    FUnstableEvents: Int64;
    { counts the calls of ComputeBases: the names kept per step (see
      StepName) are those of the trees as they were then }
    FNameSerial: Int64;
    { fn:doc with the option strip-space (XPath 4.0): the trees copied
      without white space and the nodes of the copies, for FNameSerial }
    FStrippedFrom: array of Pointer;
    FStrippedTo: array of Integer;
    FStrippedSerial: Int64;
    { see SlotFailure, RaisedValue and RaisedMessage }
    FSlotFailure: string;
    FRaisedValue: TLandrixXmlXPathSequence;
    FRaisedMessage: string;
    FRaisedDescription: TLandrixXmlUtf8;
    FRaisedCodeUri: TLandrixXmlUtf8;
    FRaisedCodePrefix: TLandrixXmlUtf8;
    FRaisedCodeLocal: TLandrixXmlUtf8;
    { the indexes of the steps "name[@attribute = value]" (TKeyIndex, owned
      by FKeyIndexes, found by FKeyTable); forgotten with the node numbers }
    FKeyIndexes: TObjectList;
    FKeyTable: array of TObject;
    { MatchPattern: the nodes (ascending numbers) that the step or filter
      FKeptIndex[K] of the expression with the serial FKeptSerial[K]
      selects from the context node FKeptContext[K], for the next
      candidates with that context (see SelectsKept); index -1: the nodes
      EvaluatePattern gives for the whole pattern from the root
      FKeptContext[K]. A fixed number of entries (the patterns of the
      templates tried for the same nodes; with more such patterns than
      entries they replace each other and nothing is gained), FKeptNext the one replaced
      next; forgotten with the kept values and with the node numbers }
    FKeptValid: array[0..31] of Boolean;
    FKeptSerial: array[0..31] of Int64;
    FKeptIndex: array[0..31] of Integer;
    FKeptContext: array[0..31] of Integer;
    FKeptCount: array[0..31] of Integer;
    FKeptNodes: array[0..31] of array of Integer;
    FKeptNext: Integer;
    { the items that predicates were evaluated for so far: how much work
      an evaluation was (see KeepNodes) }
    FPredicateWork: Int64;
    { the last step or filter whose evaluation ended with an error that
      means "no match" (PatternMismatch): the next candidates with that
      context get the error without evaluating it again }
    FKeptFailed: Boolean;
    FKeptFailedSerial: Int64;
    FKeptFailedIndex: Integer;
    FKeptFailedContext: Integer;
    { the long operands of the last general comparisons with "="
      (TValueList; nil: free), FValueListNext the one replaced next if
      all were used again (see ListValues) }
    FValueLists: array[0..7] of TObject;
    FValueListNext: Integer;
    { the last long results of a sequence expression "E1, E2, ...", whose
      storage may be extended where it is (see EvalSequenceExpr), and the
      one replaced next }
    FGrown: array[0..3] of TLandrixXmlXPathSequence;
    FGrownNext: Integer;
    { EnterExpression calls not yet left }
    FNesting: Integer;
    { always empty: the item MatchesPattern gives MatchItem (this path is
      hot, no focus record is built) }
    FNoItem: TLandrixXmlXPathSequence;
    { EvaluatePattern: the predicates of the steps being evaluated drop the
      items they fail on; FFinal while the last step of a branch is
      evaluated, whose failed items FFailed lists (a later branch of a
      union must not match them) }
    FPattern: Boolean;
    { AxisAppend leaves out the predicates (for NamespaceAppend) }
    FBareStep: Boolean;
    FFinal: Boolean;
    FFailed: array of Integer;
    FFailedCount: Integer;
    { the first node from which a pattern's positions are still unknown
      after the predicates evaluated so far (MaxInt if none) }
    FMinFailed: Integer;
    { the identity of the evaluator in the function items that depend on
      it (an object of no other use) }
    FIdentity: IInterface;
    { the identity of the dynamic context (time, time zone, documents) and
      of the node numbers: renewed when they change, so a function item
      that took them (a context- or focus-dependent built-in, a host
      function) cannot be called afterwards }
    FContextIdentity: IInterface;
    { the host function is called through a function item (CallHost) }
    FDynamicHostCall: Boolean;
    FOnHostCapture: TLandrixXmlXPathHostCapture;
    FHostContext: ILandrixXmlXPathValue;
    FOnHostText: TLandrixXmlXPathHostText;
    FRecordDefs: TList;
    FOnHostField: TLandrixXmlXPathHostField;
    FOnHostWhere: TLandrixXmlXPathHostWhere;
    FOnHostDocument: TLandrixXmlXPathHostDocument;
    { the body of an inline function is being evaluated (up to a user or
      host function it calls); a host function called from there }
    FInlineBody: Boolean;
    FInlineHostCall: Boolean;
    { the trampolines of built-in function items by Ord(Id) *
      MaxCachedArity + arity: the reference and the object }
    FCallRefs: array of IInterface;
    FCallCodes: array of TLandrixXmlXPathCode;
    { the function items of fn:op made so far (OperatorFunction40), and the
      maps of fn:schema-type (SchemaType40) }
    FOperators: TLandrixXmlXPathSequence;
    FSchemaTypes: TLandrixXmlXPathSequence;
    { the call of fn:generate at node FDemandNode (-1: none) of
      FDemandCode, evaluated next, is to stop after FDemandLimit items;
      FDemandCut: it did, there may be more (EvalStart) }
    FDemandCode: TLandrixXmlXPathCode;
    FDemandNode, FDemandLimit: Integer;
    FDemandCut: Boolean;
    procedure SetImplicitTimeZone(Value: Integer);
    procedure SetCurrentDateTime(const Value: TLandrixXmlXsdDateTime);
    function GetCurrentDateTime: TLandrixXmlXsdDateTime;
    procedure ResetDynamicContext;
    procedure ForgetValues;
    function ClockItem(Kind: TLandrixXmlXPathItemKind): TLandrixXmlXPathItem;
    procedure CutAfterFailure(var S: TLandrixXmlXPathSequence; FailAt: Integer; All, Final: Boolean);
    procedure AddFailed(Node: Integer);
    function WithoutFailed(const S: TLandrixXmlXPathSequence; First, Last: Integer): TLandrixXmlXPathSequence;
    function FindCache(Expr: TLandrixXmlXPathCode): TObject;
    function CachedEval(Index: Integer; Context: Integer; Position, Size: Integer;
      const ContextItem: TLandrixXmlXPathSequence): TLandrixXmlXPathSequence;
    procedure DropCachedValues;
    procedure DropKeyIndexes;
    function FindKeyIndex(Parent, ChildName, AttributeName: Integer; Deep, Build: Boolean): TObject;
    function KeyedStep(Index, Node: Integer; Deep: Boolean; var Output: TLandrixXmlXPathSequence): Boolean;
    function StepName(Index: Integer; Tree: TLandrixXmlXPathTree; Base: Integer): Integer;
    function AttributePredicate(P: Integer; const Current: TLandrixXmlXPathSequence;
      var Kept: TLandrixXmlXPathSequence): Integer;
    procedure DropKeptNodes;
    function KeepsNodes(Index: Integer): Boolean;
    function FindKept(const Serial: Int64; Index, Context, Node: Integer; out Found: Boolean): Boolean;
    procedure KeepNodes(const Serial: Int64; Index, Context: Integer; const S: TLandrixXmlXPathSequence;
      const Work: Int64);
    function SelectsKept(Index, Context, Node: Integer): Boolean;
    { EvaluateSequence without the copy, for read-only use }
    function EvaluateShared(Expr: TLandrixXmlXPathExpression; ContextNode: Integer): TLandrixXmlXPathSequence;
    procedure EnterExpression(Expr: TLandrixXmlXPathCode; out SavedExpr: TLandrixXmlXPathCode;
      out SavedBase: Integer);
    procedure LeaveExpression(SavedExpr: TLandrixXmlXPathCode; SavedBase: Integer);
    procedure ComputeBases;
    procedure AppendTree(const Uri: TLandrixXmlUtf8; Tree: TLandrixXmlXPathTree; Named: Boolean);
    procedure VolatileEvent;
    procedure NoteHeld(const S: TLandrixXmlXPathSequence);
    function TreeOf(Node: Integer; out Base: Integer): TLandrixXmlXPathTree;
    function NewNamespaceNode(Owner: Integer; const Prefix, Uri: TLandrixXmlUtf8): Integer;
    function NamespaceNumber(Owner: Integer; const Prefix, Uri: TLandrixXmlUtf8): Integer;
    function NamespaceTest(Index: Integer): Boolean;
    function NamespaceMatches(Index, Node: Integer): Boolean;
    procedure NamespaceAppend(Index: Integer; Node: Integer; Axis: TLandrixXmlXPathAxis;
      var Output: TLandrixXmlXPathSequence);
    function NodePlace(Node: Integer): Integer;
    procedure SortNodes(var S: TLandrixXmlXPathSequence);
    function NodeMatches(Node: Integer; const T: TLandrixXmlXPathSequenceType): Boolean;
    function UnionMatches(Node: Integer; const T: TLandrixXmlXPathSequenceType): Boolean;
    function SequenceMatches(const S: TLandrixXmlXPathSequence; const T: TLandrixXmlXPathSequenceType): Boolean;
    { the table of FMatchValues (ContainerMatches) }
    function MatchFound(const Item: TLandrixXmlXPathItem; const T: TLandrixXmlXPathSequenceType): Boolean;
    procedure MatchAdd(const Item: TLandrixXmlXPathItem; const T: TLandrixXmlXPathSequenceType);
    procedure MatchClear;
    procedure MatchLeave;
    function RootOf(Node: Integer): Integer;
    { RootOf for "/": XPDY0050 if the root is no document node }
    function DocumentRootOf(Node: Integer): Integer;
    function SlotRef(Slot: Integer): Pointer;
    function VariableSlotOf(Context: TLandrixXmlXPathStaticContext; const Name: TLandrixXmlUtf8): Integer;
    function NodeNumberLimit(Node: Integer): Int64;
    function ReadVariable(Slot: Integer): TLandrixXmlXPathSequence;
    function ReadSlot(Slot: Integer): TLandrixXmlXPathSequence;
    procedure WriteLocal(Slot: Integer; const Value: TLandrixXmlXPathSequence);
    function ReadLetBinding(K: Integer): TLandrixXmlXPathSequence;
    function Eval(Index: Integer; Context: Integer; Position, Size: Integer;
      const ContextItem: TLandrixXmlXPathSequence): TLandrixXmlXPathSequence;
    procedure EvalInto(Index: Integer; Context: Integer; Position, Size: Integer;
      const ContextItem: TLandrixXmlXPathSequence; var Output: TLandrixXmlXPathSequence);
    procedure EvalLiteral(Index: Integer; var Output: TLandrixXmlXPathSequence);
    procedure ReadVariableInto(Slot: Integer; var Output: TLandrixXmlXPathSequence);
    procedure NodeItemInto(Node: Integer; var Output: TLandrixXmlXPathSequence);
    procedure StepInto(Index: Integer; Node: Integer; Axis: TLandrixXmlXPathAxis;
      var Output: TLandrixXmlXPathSequence);
    procedure CachedInto(Index: Integer; Context: Integer; Position, Size: Integer;
      const ContextItem: TLandrixXmlXPathSequence; var Output: TLandrixXmlXPathSequence);
    procedure PathInto(Index: Integer; Context: Integer; Position, Size: Integer;
      const ContextItem: TLandrixXmlXPathSequence; var Output: TLandrixXmlXPathSequence);
    procedure IntersectExceptInto(Index: Integer; Context: Integer; Position, Size: Integer;
      const ContextItem: TLandrixXmlXPathSequence; var Output: TLandrixXmlXPathSequence);
    procedure CallBooleanFunction(Index: Integer; Context: Integer; Position, Size: Integer;
      const ContextItem: TLandrixXmlXPathSequence; var Output: TLandrixXmlXPathSequence);
    procedure CallStringFunction(Index: Integer; Context: Integer; Position, Size: Integer;
      const ContextItem: TLandrixXmlXPathSequence; var Output: TLandrixXmlXPathSequence);
    procedure CallContextSeq(Id: TLandrixXmlXPathFunctionId; Context: Integer;
      const ContextItem: TLandrixXmlXPathSequence; var Output: TLandrixXmlXPathSequence);
    function CallStrArg(Index, K: Integer; Context, Position, Size: Integer;
      const ContextItem: TLandrixXmlXPathSequence): TLandrixXmlUtf8;
    function CallFormat(Index: Integer; Context, Position, Size: Integer;
      const ContextItem: TLandrixXmlXPathSequence): TLandrixXmlXPathSequence;
    procedure CallFunctionInto(Index: Integer; Context: Integer; Position, Size: Integer;
      const ContextItem: TLandrixXmlXPathSequence; var Output: TLandrixXmlXPathSequence);
{$IFDEF LANDRIXXML_CHECK_SIGNATURES}
    function CheckArgument(Index: Integer): Integer;
    procedure CheckSignature(const Output: TLandrixXmlXPathSequence);
    procedure CallFunctionChecked(Index: Integer; Context: Integer; Position, Size: Integer;
      const ContextItem: TLandrixXmlXPathSequence; var Output: TLandrixXmlXPathSequence);
{$ENDIF}
    procedure EvalSequenceExpr(Index: Integer; Context: Integer; Position, Size: Integer;
      const ContextItem: TLandrixXmlXPathSequence; var Output: TLandrixXmlXPathSequence);
    procedure EvalFilter(Index: Integer; Context: Integer; Position, Size: Integer;
      const ContextItem: TLandrixXmlXPathSequence; var Output: TLandrixXmlXPathSequence);
    procedure EvalSimpleMap(Index: Integer; Context: Integer; Position, Size: Integer;
      const ContextItem: TLandrixXmlXPathSequence; var Output: TLandrixXmlXPathSequence);
    procedure EvalLet(Index: Integer; Context: Integer; Position, Size: Integer;
      const ContextItem: TLandrixXmlXPathSequence; var Output: TLandrixXmlXPathSequence);
    procedure EvalForSomeEvery(Index: Integer; Context: Integer; Position, Size: Integer;
      const ContextItem: TLandrixXmlXPathSequence; var Output: TLandrixXmlXPathSequence);
    procedure EvalIf(Index: Integer; Context: Integer; Position, Size: Integer;
      const ContextItem: TLandrixXmlXPathSequence; var Output: TLandrixXmlXPathSequence);
    procedure EvalAndOr(Index: Integer; Context: Integer; Position, Size: Integer;
      const ContextItem: TLandrixXmlXPathSequence; var Output: TLandrixXmlXPathSequence);
    function LoopOperand(Index, Which: Integer; Context: Integer; Position, Size: Integer;
      const ContextItem: TLandrixXmlXPathSequence): Boolean;
    function RangeOperand(Index, Context: Integer): Integer;
    procedure CoerceBounds(var A, B: TLandrixXmlXPathSequence);
    procedure EvalRangeCompare(Index, Side: Integer; Context: Integer; Position, Size: Integer;
      const ContextItem: TLandrixXmlXPathSequence; var Output: TLandrixXmlXPathSequence);
    procedure EvalGeneralCompare(Index: Integer; Context: Integer; Position, Size: Integer;
      const ContextItem: TLandrixXmlXPathSequence; var Output: TLandrixXmlXPathSequence);
    function FindValueList(const S: TLandrixXmlXPathSequence): TObject;
    function ListValues(const S: TLandrixXmlXPathSequence): TLandrixXmlXPathSequence;
    function InValueList(const S, Values: TLandrixXmlXPathSequence; out Found: Boolean): Boolean;
    function CompareLists(const RawA, A, RawB, B: TLandrixXmlXPathSequence; Op: TLandrixXmlXPathCompare): Boolean;
    procedure EvalOperator(Index: Integer; Context: Integer; Position, Size: Integer;
      const ContextItem: TLandrixXmlXPathSequence; var Output: TLandrixXmlXPathSequence);
    procedure EvalOperator10(Index: Integer; Context: Integer; Position, Size: Integer;
      const ContextItem: TLandrixXmlXPathSequence; var Output: TLandrixXmlXPathSequence);
    procedure EvalUnion(Index: Integer; Context: Integer; Position, Size: Integer;
      const ContextItem: TLandrixXmlXPathSequence; var Output: TLandrixXmlXPathSequence);
    procedure EvalNodeCompare(Index: Integer; Context: Integer; Position, Size: Integer;
      const ContextItem: TLandrixXmlXPathSequence; var Output: TLandrixXmlXPathSequence);
    procedure EvalInstanceTreat(Index: Integer; Context: Integer; Position, Size: Integer;
      const ContextItem: TLandrixXmlXPathSequence; var Output: TLandrixXmlXPathSequence);
    procedure CallFunctions(Index: Integer; const Functions: TLandrixXmlXPathSequence;
      Context, Position, Size: Integer; const ContextItem: TLandrixXmlXPathSequence;
      var Output: TLandrixXmlXPathSequence);
    procedure ApplyPartially(Index: Integer; const Callee: TLandrixXmlXPathSequence;
      Context, Position, Size: Integer; const ContextItem: TLandrixXmlXPathSequence;
      var Output: TLandrixXmlXPathSequence);
    procedure EvalForEach(Index: Integer; Context: Integer; Position, Size: Integer;
      const ContextItem: TLandrixXmlXPathSequence; var Output: TLandrixXmlXPathSequence);
    procedure EvalPipeline(Index: Integer; Context: Integer; Position, Size: Integer;
      const ContextItem: TLandrixXmlXPathSequence; var Output: TLandrixXmlXPathSequence);
    { without a context node: "/" and a step }
    procedure ContextRoots(const ContextItem: TLandrixXmlXPathSequence; var Output: TLandrixXmlXPathSequence);
    procedure ContextSteps(Index: Integer; const ContextItem: TLandrixXmlXPathSequence;
      var Output: TLandrixXmlXPathSequence);
    procedure EvalCoerce(Index: Integer; Context: Integer; Position, Size: Integer;
      const ContextItem: TLandrixXmlXPathSequence; var Output: TLandrixXmlXPathSequence);
    procedure EvalCast(Index: Integer; Context: Integer; Position, Size: Integer;
      const ContextItem: TLandrixXmlXPathSequence; var Output: TLandrixXmlXPathSequence);
    function EvalStep(Index: Integer; Node: Integer; Axis: TLandrixXmlXPathAxis): TLandrixXmlXPathSequence;
    procedure StepAppend(Index: Integer; Node: Integer; Axis: TLandrixXmlXPathAxis;
      var Output: TLandrixXmlXPathSequence);
    procedure AttributeAppend(Index: Integer; Node: Integer; var Output: TLandrixXmlXPathSequence);
    procedure AxisAppend(Index: Integer; Node: Integer; Axis: TLandrixXmlXPathAxis;
      var Output: TLandrixXmlXPathSequence);
    function EvalIntersectExcept(Index: Integer; Context, Position, Size: Integer;
      const ContextItem: TLandrixXmlXPathSequence): TLandrixXmlXPathSequence;
    function CoveringAxis(Step: Integer; Axis: TLandrixXmlXPathAxis;
      const Current: TLandrixXmlXPathSequence): Boolean;
    function Covered(Axis: TLandrixXmlXPathAxis; const Current: TLandrixXmlXPathSequence;
      I: Integer; var LastEnd: Integer): Boolean;
    function EvalPath(Index: Integer; Context, Position, Size: Integer;
      const ContextItem: TLandrixXmlXPathSequence): TLandrixXmlXPathSequence;
    function ApplyPredicates(const Predicates: array of Integer;
      const Input: TLandrixXmlXPathSequence; InputFailedAt: Integer): TLandrixXmlXPathSequence;
    function EvalQuantified(Index, Binding: Integer; Context, Position, Size: Integer;
      const ContextItem: TLandrixXmlXPathSequence; Kind: TLandrixXmlXPathAstKind;
      var Output: TLandrixXmlXPathSequence): Boolean;
    function CallFunction(Index: Integer; Context, Position, Size: Integer;
      const ContextItem: TLandrixXmlXPathSequence): TLandrixXmlXPathSequence;
    procedure EnterUser(Local: Pointer);
    procedure EnterInner(Local: Pointer);
    procedure CheckCallStack(Local: Pointer);
    function MatchItem(Expr: TLandrixXmlXPathExpression; Node: Integer;
      const Item: TLandrixXmlXPathSequence; Relative: Boolean): Boolean;
    function MatchPattern(Expr: TLandrixXmlXPathExpression; Node: Integer;
      const Item: TLandrixXmlXPathSequence; Relative: Boolean): Boolean;
    function DotPattern(Index: Integer): Integer;
    function MatchesDot(Index, Node: Integer; const Item: TLandrixXmlXPathSequence): Boolean;
    function CallDefined(Index: Integer; Context, Position, Size: Integer;
      const ContextItem: TLandrixXmlXPathSequence): TLandrixXmlXPathSequence;
    { Compatible: the arguments are converted as in XPath 1.0
      compatibility mode first (a static call in that mode) }
    function CallUser(Def: TLandrixXmlXPathFunctionDef; const Args: array of TLandrixXmlXPathSequence;
      Compatible: Boolean): TLandrixXmlXPathSequence;
    { function items: a named function reference, a dynamic call, the
      trampoline of a built-in, a call of a function item }
    procedure EvalFunctionRef(Index: Integer; Context: Integer; Position, Size: Integer;
      const ContextItem: TLandrixXmlXPathSequence; var Output: TLandrixXmlXPathSequence);
    function FunctionRefItem(const Node: TLandrixXmlXPathAstNode; Context: Integer; Position, Size: Integer;
      const ContextItem: TLandrixXmlXPathSequence): TLandrixXmlXPathItem;
    { the higher-order functions (LandrixXmlXPathFunctions.inc) }
    function CallHigherOrder(Id: TLandrixXmlXPathFunctionId;
      const Input, Second, F: TLandrixXmlXPathSequence): TLandrixXmlXPathSequence;
    procedure CallSigArg(Index, K: Integer; Context: Integer; Position, Size: Integer;
      const ContextItem: TLandrixXmlXPathSequence; var Output: TLandrixXmlXPathSequence);
    procedure CallCallbackFunction(Index: Integer; Context: Integer; Position, Size: Integer;
      const ContextItem: TLandrixXmlXPathSequence; var Output: TLandrixXmlXPathSequence);
    procedure CallSort(const Args: array of TLandrixXmlXPathSequence; var Output: TLandrixXmlXPathSequence);
    procedure CallApply(const F, Members: TLandrixXmlXPathSequence; var Output: TLandrixXmlXPathSequence);
    function CompareSortKeys(const X, Y: TLandrixXmlXPathSequence): Integer;
    function Extreme40(const V: TLandrixXmlXPathSequence; Max: Boolean; Coll: TLandrixXmlXPathCollation;
      const Name: string): TLandrixXmlXPathSequence;
    function SortKey(const Value, Key: TLandrixXmlXPathSequence;
      Coll: TLandrixXmlXPathCollation): TLandrixXmlXPathSequence;
    function SortOrder(const Keys: TLandrixXmlXPathSequences): TLandrixXmlXPathIntArray;
    function SortSequence(const Input, Key: TLandrixXmlXPathSequence;
      Coll: TLandrixXmlXPathCollation): TLandrixXmlXPathSequence;
    function CollationOf(const Collation: TLandrixXmlUtf8; const FunctionName: string): TLandrixXmlXPathCollation;
    function SortCollation(const Collation: TLandrixXmlXPathSequence;
      const FunctionName: string): TLandrixXmlXPathCollation;
    function LookupFunctionItem(const Name, Arity: TLandrixXmlXPathItem; Context: Integer;
      Position, Size: Integer; const ContextItem: TLandrixXmlXPathSequence): TLandrixXmlXPathSequence;
    { the functions of XPath 4.0 only (LandrixXmlXPathFunctions40.inc) }
    procedure CallFunction40(Index: Integer; Context: Integer; Position, Size: Integer;
      const ContextItem: TLandrixXmlXPathSequence; var Output: TLandrixXmlXPathSequence);
    function CallPredicate40(const F: TLandrixXmlXPathSequence; const CallArgs: array of TLandrixXmlXPathSequence;
      Id: TLandrixXmlXPathFunctionId): Boolean;
    function ItemSatisfies40(const F: TLandrixXmlXPathSequence; const Item: TLandrixXmlXPathItem; I: Integer;
      Id: TLandrixXmlXPathFunctionId): Boolean;
    function DistinctForm40(const Item: TLandrixXmlXPathItem; Coll: TLandrixXmlXPathCollation): TLandrixXmlXPathItem;
    function CallDistinctFunction40(Id: TLandrixXmlXPathFunctionId; const V: TLandrixXmlXPathSequence;
      Coll: TLandrixXmlXPathCollation): TLandrixXmlXPathSequence;
    function SequencesEqual40(const A, B: TLandrixXmlXPathSequence; Coll: TLandrixXmlXPathCollation;
      var DeepEqual: TLandrixXmlXPathItem): Boolean;
    function CallValueFunction40(Id: TLandrixXmlXPathFunctionId;
      const Args: TLandrixXmlXPathSequences): TLandrixXmlXPathSequence;
    function HighestItems(const Input, Key: TLandrixXmlXPathSequence; Highest: Boolean; Coll: TLandrixXmlXPathCollation):
      TLandrixXmlXPathSequence;
    function PartitionItems(const Input, SplitWhen: TLandrixXmlXPathSequence): TLandrixXmlXPathSequence;
    function ScanItems(const Input, Init, Action: TLandrixXmlXPathSequence): TLandrixXmlXPathSequence;
    function RepeatAction(Id: TLandrixXmlXPathFunctionId;
      const Args: TLandrixXmlXPathSequences): TLandrixXmlXPathSequence;
    function HasSubsequence(Id: TLandrixXmlXPathFunctionId;
      const Input, Part, Compare: TLandrixXmlXPathSequence): Boolean;
    function CallCallbackFunction40(Id: TLandrixXmlXPathFunctionId;
      const Args: TLandrixXmlXPathSequences): TLandrixXmlXPathSequence;
    function PartialApply40(const Callee, Bound: TLandrixXmlXPathItem): TLandrixXmlXPathSequence;
    function CompiledFunction40(const Text: TLandrixXmlUtf8;
      Coll: TLandrixXmlXPathCollation): TLandrixXmlXPathItem;
    function OperatorFunction40(const Symbol: TLandrixXmlUtf8): TLandrixXmlXPathSequence;
    function SiblingsOf(Node: Integer): TLandrixXmlXPathSequence;
    function ReachableNodes(const Start, Step: TLandrixXmlXPathSequence): TLandrixXmlXPathSequence;
    function BuildMap(const Args: TLandrixXmlXPathSequences): TLandrixXmlXPathItem;
    function CallMapFunction40(Id: TLandrixXmlXPathFunctionId;
      const Args: TLandrixXmlXPathSequences): TLandrixXmlXPathSequence;
    function CallArrayMembers40(Id: TLandrixXmlXPathFunctionId;
      const Args: TLandrixXmlXPathSequences): TLandrixXmlXPathSequence;
    function CallArrayFunction40(Id: TLandrixXmlXPathFunctionId;
      const Args: TLandrixXmlXPathSequences): TLandrixXmlXPathSequence;
    { the second group (LandrixXmlXPathFunctions40b.inc) }
    procedure EvalDemand(Index: Integer; Context: Integer; Position, Size: Integer;
      const ContextItem: TLandrixXmlXPathSequence; var Output: TLandrixXmlXPathSequence);
    procedure EvalGenerated(Generate, Limit, Index: Integer; Context: Integer; Position, Size: Integer;
      const ContextItem: TLandrixXmlXPathSequence; var Output: TLandrixXmlXPathSequence);
    procedure EvalStart(Generate, Limit, Enough, Index: Integer; Context: Integer; Position, Size: Integer;
      const ContextItem: TLandrixXmlXPathSequence; var Output: TLandrixXmlXPathSequence);
    procedure GenerateItems(Index, Limit: Integer; const Predicate: TLandrixXmlXPathSequence; Context: Integer;
      Position, Size: Integer; const ContextItem: TLandrixXmlXPathSequence; var Output: TLandrixXmlXPathSequence);
    procedure CallGenerate(Index: Integer; Context: Integer; Position, Size: Integer;
      const ContextItem: TLandrixXmlXPathSequence; var Output: TLandrixXmlXPathSequence);
    procedure TakeGenerated(Index: Integer; Context: Integer; Position, Size: Integer;
      const ContextItem: TLandrixXmlXPathSequence; var Output: TLandrixXmlXPathSequence);
    procedure ReadRecord40(const Item: TLandrixXmlXPathItem; const Names: array of string; const Name: string;
      out Fields: TLandrixXmlXPathSequences);
    procedure RecordValues40(const Item: TLandrixXmlXPathItem; out Fields: TLandrixXmlXPathSequences);
    function Positions40(const Start, Length: TLandrixXmlXPathItem; HasLength: Boolean; Count: Integer;
      out First, Last: Integer): Boolean;
    function OptionText40(const Field: TLandrixXmlXPathSequence; const Allowed: array of string;
      const Option, Name: string): TLandrixXmlUtf8;
    function CallSort40(Id: TLandrixXmlXPathFunctionId; const Args: TLandrixXmlXPathSequences):
      TLandrixXmlXPathSequence;
    function CollationUri40(const Options: TLandrixXmlXPathItem): TLandrixXmlUtf8;
    function Regex40(const Pattern: TLandrixXmlUtf8; const FlagsArg: TLandrixXmlXPathSequence): TLandrixXmlXPathSequence;
    function MatchingSegments40(const S: TLandrixXmlUtf8; Re: TLandrixXmlRegex): TLandrixXmlXPathSequence;
    function CallStringFunction40(Id: TLandrixXmlXPathFunctionId;
      const Args: TLandrixXmlXPathSequences): TLandrixXmlXPathSequence;
    function BuildDateTime40(const Item: TLandrixXmlXPathItem): TLandrixXmlXPathItem;
    function CallDateFunction40(Id: TLandrixXmlXPathFunctionId;
      const Args: TLandrixXmlXPathSequences): TLandrixXmlXPathSequence;
    function TypeOf40(const S: TLandrixXmlXPathSequence): TLandrixXmlUtf8;
    { LandrixXmlXPathFunctions40c.inc }
    function DeepEqual40(const A, B, Options: TLandrixXmlXPathSequence): Boolean;
    function RoundItem40(const Item: TLandrixXmlXPathItem; Precision: Integer;
      const ModeName: TLandrixXmlUtf8): TLandrixXmlXPathItem;
    function Replace40(const S: TLandrixXmlUtf8; Re: TLandrixXmlRegex;
      const Replacement: TLandrixXmlXPathItem; Literal: Boolean): TLandrixXmlUtf8;
    function Path40(Node: Integer; const Options: TLandrixXmlXPathItem): TLandrixXmlUtf8;
    function Tokenize40(const S: TLandrixXmlUtf8; Re: TLandrixXmlRegex): TLandrixXmlXPathSequence;
    function SchemaType40(const LocalName: TLandrixXmlUtf8): TLandrixXmlXPathSequence;
    function SystemProperties40: TLandrixXmlXPathItem;
    function InScopeNamespaces40(Node: Integer): TLandrixXmlXPathItem;
    function CallTypeFunction40(Id: TLandrixXmlXPathFunctionId;
      const Args: TLandrixXmlXPathSequences): TLandrixXmlXPathSequence;
    { LandrixXmlXPathFunctions40d.inc }
    procedure ReadSerializationMap40(const Params: TLandrixXmlXPathItem; AProps: TObject);
    function SerializeJsonLines40(const Values: TLandrixXmlXPathSequence; AProps: TObject): TLandrixXmlUtf8;
    function SerializeNodeText40(Node: Integer; const Method: TLandrixXmlUtf8; AProps: TObject): TLandrixXmlUtf8;
    function OptionFlag40(const Field: TLandrixXmlXPathSequence; const Name: string): Boolean;
    procedure ReadParseOptions40(const Options: TLandrixXmlXPathSequence; Id: TLandrixXmlXPathFunctionId;
      const Name: string; out Base: TLandrixXmlUtf8; out Strip: TLandrixXmlXPathStripSpace;
      out Trust, XInclude: Boolean; out Failure: string);
    function StrippedDocument40(Node: Integer; const Uri: TLandrixXmlUtf8): Integer;
    function ParseXml40(const Value: TLandrixXmlXPathItem; const Options: TLandrixXmlXPathSequence;
      Id: TLandrixXmlXPathFunctionId; const Name: string): Integer;
    procedure TextOptions40(const Second: TLandrixXmlXPathSequence; Lines: Boolean; const Name: string;
      out Encoding: TLandrixXmlUtf8; out Given, Newlines, Fallback: Boolean);
    function CallText40(Id: TLandrixXmlXPathFunctionId; const Source, Second: TLandrixXmlXPathSequence;
      const Name: string): TLandrixXmlXPathSequence;
    function UnparsedBinary40(const Source: TLandrixXmlXPathSequence; const Name: string): TLandrixXmlXPathSequence;
    function GenerateId40(const Node: TLandrixXmlXPathSequence): TLandrixXmlUtf8;
    { LandrixXmlXPathFunctions40e.inc }
    function QueryParameters40(const S: TLandrixXmlUtf8): TLandrixXmlXPathItem;
    function ParseUri40(const Value: TLandrixXmlUtf8; const Options: TLandrixXmlXPathSequence;
      const Name: string): TLandrixXmlXPathItem;
    function BuildUri40(const Parts: TLandrixXmlXPathItem; const Options: TLandrixXmlXPathSequence;
      const Name: string): TLandrixXmlUtf8;
    function Hash40(const Value: TLandrixXmlXPathItem; const Algorithm, Options: TLandrixXmlXPathSequence;
      const Name: string): TLandrixXmlXPathItem;
    function CallUriFunction40(Id: TLandrixXmlXPathFunctionId;
      const Args: TLandrixXmlXPathSequences): TLandrixXmlXPathSequence;
    { LandrixXmlXPathFunctions40f.inc }
    procedure CsvCharacter40(const Field: TLandrixXmlXPathSequence; const Option, Name: string;
      var Value: TLandrixXmlUtf8);
    procedure ReadCsv40(const Text: TLandrixXmlUtf8; const Options: TLandrixXmlXPathSequence; const Name: string;
      out Columns: TLandrixXmlXPathSequence; out Rows: TLandrixXmlXPathSequences; out RowCount: Integer);
    function CallCsvGet40(F: TObject; const R, C: TLandrixXmlXPathSequence): TLandrixXmlXPathSequence;
    function ParseCsv40(const Text: TLandrixXmlUtf8; const Options: TLandrixXmlXPathSequence;
      const Name: string): TLandrixXmlXPathItem;
    function CsvToXml40(const Text: TLandrixXmlUtf8; const Options: TLandrixXmlXPathSequence;
      const Name: string): Integer;
    function CallCsvFunction40(Id: TLandrixXmlXPathFunctionId;
      const Args: TLandrixXmlXPathSequences): TLandrixXmlXPathSequence;
    function SerializeCsv40(const Values: TLandrixXmlXPathSequence; AProps: TObject): TLandrixXmlUtf8;
    { LandrixXmlXPathFunctions40g.inc }
    function CallElementMapFunction40(Id: TLandrixXmlXPathFunctionId;
      const Args: TLandrixXmlXPathSequences): TLandrixXmlXPathSequence;
    { LandrixXmlXPathFunctions40h.inc }
    function JoinedText40(const S: TLandrixXmlXPathSequence): TLandrixXmlUtf8;
    procedure EvalConstructor(Index: Integer; Context: Integer; Position, Size: Integer;
      const ContextItem: TLandrixXmlXPathSequence; var Output: TLandrixXmlXPathSequence);
    function CallUpdate40(const Args: TLandrixXmlXPathSequences): TLandrixXmlXPathSequence;
    { LandrixXmlXPathJNodes.inc }
    function JTree(const Value: TLandrixXmlXPathSequence): TLandrixXmlXPathItem;
    function JValues(const S: TLandrixXmlXPathSequence): TLandrixXmlXPathSequence;
    function CompareGNodes(const A, B: TLandrixXmlXPathItem): Integer;
    procedure SortGNodes(var S: TLandrixXmlXPathSequence);
    function JTypeTest(const Item: TLandrixXmlXPathItem; const T: TLandrixXmlXPathSequenceType): Boolean;
    function JTest(Index: Integer; const Item: TLandrixXmlXPathItem): Boolean;
    procedure JDescendants(Index: Integer; const Item: TLandrixXmlXPathItem; Limit: Integer;
      var Output: TLandrixXmlXPathSequence);
    procedure JStepAppend(Index: Integer; const Item: TLandrixXmlXPathItem; Axis: TLandrixXmlXPathAxis;
      var Output: TLandrixXmlXPathSequence);
    function OriginOf(const Item: TLandrixXmlXPathItem; const Where: string): TLandrixXmlXPathItem;
    procedure JFollowing(Index: Integer; const Item: TLandrixXmlXPathItem; After, Siblings: Boolean;
      Limit: Integer; var Output: TLandrixXmlXPathSequence);
    function JCovered(Step: Integer; Axis: TLandrixXmlXPathAxis; const Current: TLandrixXmlXPathSequence;
      Index: Integer): Boolean;
    procedure JPathStep(Step: Integer; Axis: TLandrixXmlXPathAxis; const Current: TLandrixXmlXPathSequence;
      Index: Integer; var HaveKeys: Boolean; var Keys, Output: TLandrixXmlXPathSequence);
    procedure DynamicAppend(Index: Integer; Node: Integer; Axis: TLandrixXmlXPathAxis;
      var Output: TLandrixXmlXPathSequence);
    function DynamicKeys(Index: Integer): TLandrixXmlXPathSequence;
    function JNodeMatches(const Item: TLandrixXmlXPathItem; const T: TLandrixXmlXPathSequenceType): Boolean;
    function JNodeString(const Item: TLandrixXmlXPathItem): TLandrixXmlUtf8;
    procedure AtomizeJNode(const Item: TLandrixXmlXPathItem; var Output: TLandrixXmlXPathSequence);
    procedure CoerceJNode(const Item: TLandrixXmlXPathItem; const T: TLandrixXmlXPathSequenceType;
      const Name: string; var Output: TLandrixXmlXPathSequence);
    function JNodePath(const Item, Options: TLandrixXmlXPathItem; HasOptions: Boolean): TLandrixXmlUtf8;
    function CallJNodeFunction40(Id: TLandrixXmlXPathFunctionId;
      const Args: TLandrixXmlXPathSequences): TLandrixXmlXPathSequence;
    procedure EvalDynamicCall(Index: Integer; Context: Integer; Position, Size: Integer;
      const ContextItem: TLandrixXmlXPathSequence; var Output: TLandrixXmlXPathSequence);
    procedure EvalInlineFunction(Index: Integer; Context: Integer; Position, Size: Integer;
      const ContextItem: TLandrixXmlXPathSequence; var Output: TLandrixXmlXPathSequence);
    procedure EvalPartialApply(Index: Integer; Context: Integer; Position, Size: Integer;
      const ContextItem: TLandrixXmlXPathSequence; var Output: TLandrixXmlXPathSequence);
    function CallCode(Id: TLandrixXmlXPathFunctionId; Arity: Integer; out Ref: IInterface): TLandrixXmlXPathCode;
    function CallFunctionItem(const Item: TLandrixXmlXPathItem;
      const Args: array of TLandrixXmlXPathSequence): TLandrixXmlXPathSequence;
    function CallInline(F: TObject; const Args: array of TLandrixXmlXPathSequence): TLandrixXmlXPathSequence;
    function CallHost(Def: TLandrixXmlXPathFunctionDef; const Args: array of TLandrixXmlXPathSequence;
      Context, Position, Size: Integer; const ContextItem: TLandrixXmlXPathSequence;
      Dynamic: Boolean): TLandrixXmlXPathSequence;
    function EvaluateFocusShared(Expr: TLandrixXmlXPathExpression; Context, Position, Size: Integer;
      const ContextItem: TLandrixXmlXPathSequence): TLandrixXmlXPathSequence;
    function EvaluateFocus(Expr: TLandrixXmlXPathExpression;
      const Focus: TLandrixXmlXPathFocus): TLandrixXmlXPathSequence;
    function Regex(const Pattern, Flags: TLandrixXmlUtf8): TLandrixXmlRegex;
    function RegexOf(const Pattern, Flags: TLandrixXmlUtf8; Mode: TLandrixXmlRegexMode): TLandrixXmlRegex;
    function AnalyzeString(const S: TLandrixXmlUtf8; Re: TLandrixXmlRegex): Integer;
    function ParseXml(const S: TLandrixXmlUtf8; Fragment: Boolean): Integer;
    function KeepTree(Tree: TLandrixXmlXPathTree): Integer;
    function SerializeItems(const Values, Params: TLandrixXmlXPathSequence): TLandrixXmlUtf8;
    function SerializeRaw(const Values: TLandrixXmlXPathSequence; AProps: TObject): TLandrixXmlUtf8;
    { fn:serialize (LandrixXmlXPathFunctions.inc, the json method in
      LandrixXmlXPathJson.inc); Props is a TXPathOutputProperties of the
      internal unit LandrixXmlXPathSerialize }
    procedure ReadSerializationMap(const Params: TLandrixXmlXPathItem; AProps: TObject);
    function SerializeTreeText(Tree: TLandrixXmlXPathTree; Props, Prepared: TObject): TLandrixXmlUtf8;
    procedure CopyNodeInto(Tree: TLandrixXmlXPathTree; Node: Integer);
    function SerializeNodeText(Node: Integer; const Method: TLandrixXmlUtf8): TLandrixXmlUtf8;
    function SerializeJson(const Values: TLandrixXmlXPathSequence; AProps: TObject): TLandrixXmlUtf8;
    function SerializeAdaptive(const Values: TLandrixXmlXPathSequence; AProps: TObject;
      FromMap: Boolean): TLandrixXmlUtf8;
    function StringOf(const Item: TLandrixXmlXPathItem): TLandrixXmlUtf8;
    { the expression being evaluated was compiled for XPath 2.0 (not the
      Saxon profile) }
    function Xp20: Boolean;
    { it was compiled in the profile xppXPath40 }
    function Xp40: Boolean;
    { the expression being evaluated was compiled in XPath 1.0
      compatibility mode }
    function Xp10: Boolean;
    { XPath 1.0 compatibility mode: fn:number of the first item of S
      (NaN for the empty sequence or a value that is no number), fn:string
      of it ('' for the empty sequence), an operand of arithmetic or unary
      plus (atomized: the first item, NaN for none; a boolean, string,
      untypedAtomic or number other than xs:double through fn:number, the
      rest such as dates, durations and xs:anyURI as it is, as in Saxon),
      a general comparison }
    function Number10(const S: TLandrixXmlXPathSequence): TLandrixXmlXPathItem;
    function String10(const S: TLandrixXmlXPathSequence): TLandrixXmlUtf8;
    function Operand10(const S: TLandrixXmlXPathSequence): TLandrixXmlXPathItem;
    function GeneralCompare10(const A0, B0: TLandrixXmlXPathSequence; Op: TLandrixXmlXPathCompare): Boolean;
    function CompareAtomized10(const A, B: TLandrixXmlXPathSequence; Op: TLandrixXmlXPathCompare): Boolean;
    function OrderCompare10(const A0, B0: TLandrixXmlXPathSequence; Op: TLandrixXmlXPathCompare): Boolean;
    function ConvertedPair10(const X0, Y0: TLandrixXmlXPathItem; Op: TLandrixXmlXPathCompare): Boolean;
    function NumbersOf10(const S: TLandrixXmlXPathSequence): TLandrixXmlXPathSequence;
    function ComparePair10(const X, Y: TLandrixXmlXPathItem; Op: TLandrixXmlXPathCompare): Boolean;
    { the conversion of a user function argument in XPath 1.0
      compatibility mode, before the function conversion rules: the first
      item for a single-item type, fn:number for xs:double (NaN for the
      empty sequence), the string value for xs:string ('' for the empty
      sequence) unless the value is a string already (as Saxon: no
      conversion for xs:float, xs:decimal and xs:integer) }
    function Argument10(const S: TLandrixXmlXPathSequence; const T: TLandrixXmlXPathSequenceType): TLandrixXmlXPathSequence;
    function Atomize(const S: TLandrixXmlXPathSequence): TLandrixXmlXPathSequence;
    { the typed value of an item that is no array appended to Output (a
      map or function item: FOTY0013) }
    procedure AtomizeItem(const Item: TLandrixXmlXPathItem; var Output: TLandrixXmlXPathSequence);
    { a map or array bound to another evaluator or to a dynamic context of
      this one that has changed: FOER0000 }
    procedure CheckContainer(const Item: TLandrixXmlXPathItem);
    { Item appended to Output (atomized if Atomized), an array as its
      members flattened; Memo
      (nil at first, released with FreeFlattenMemo) remembers the arrays
      flattened into Output during one call }
    procedure AppendFlattened(var Output: TLandrixXmlXPathSequence; const Item: TLandrixXmlXPathItem;
      var Memo: Pointer; Atomized: Boolean);
    { the sequence with every array replaced by its members, flattened
      (sequence normalization, simple content; at any depth, without
      recursion, an array shared within S read once); S itself if it has
      no array; FOER0000 for an array bound to another evaluator }
    function FlattenArrays(const S: TLandrixXmlXPathSequence): TLandrixXmlXPathSequence;
    { the call of a map (its value for the key) or an array (its member
      at the position) as a function item; Compatible: in XPath 1.0
      compatibility mode (the first item of the argument) }
    function CallContainer(const Item: TLandrixXmlXPathItem;
      const Args: array of TLandrixXmlXPathSequence; Compatible: Boolean): TLandrixXmlXPathSequence;
    { the constructors of maps and arrays and the lookup operator ?
      (XPath 3.1) }
    procedure EvalMapConstructor(Index: Integer; Context: Integer; Position, Size: Integer;
      const ContextItem: TLandrixXmlXPathSequence; var Output: TLandrixXmlXPathSequence);
    procedure EvalArrayConstructor(Index: Integer; Context: Integer; Position, Size: Integer;
      const ContextItem: TLandrixXmlXPathSequence; var Output: TLandrixXmlXPathSequence);
    procedure EvalLookup(Index: Integer; Context: Integer; Position, Size: Integer;
      const ContextItem: TLandrixXmlXPathSequence; var Output: TLandrixXmlXPathSequence);
    { the functions of the map namespace, the arguments converted to
      their declared types (LandrixXmlXPathMaps.inc) }
    function CallMapFunction(Id: TLandrixXmlXPathFunctionId;
      const Args: array of TLandrixXmlXPathSequence): TLandrixXmlXPathSequence;
    function MergeWith40(const Maps: TLandrixXmlXPathSequence; const Combine: TLandrixXmlXPathItem):
      TLandrixXmlXPathItem;
    function MergeMaps(const Maps, Options: TLandrixXmlXPathSequence): TLandrixXmlXPathItem;
    function FindInMaps(const Input: TLandrixXmlXPathSequence; const Key: TLandrixXmlXPathItem):
      TLandrixXmlXPathItem;
    { the functions of the array namespace, the arguments converted to
      their declared types (LandrixXmlXPathMaps.inc) }
    function CallArrayFunction(Id: TLandrixXmlXPathFunctionId;
      const Args: array of TLandrixXmlXPathSequence): TLandrixXmlXPathSequence;
    { text resources and JSON (LandrixXmlXPathJson.inc) }
    function TextResource(const Uri: TLandrixXmlUtf8): Integer;
    function ResourceBytes(const Source: TLandrixXmlUtf8; out Bytes, Encoding: TLandrixXmlUtf8): Boolean;
    function ReadText(const Source, Encoding: TLandrixXmlUtf8; HasEncoding, Json, CheckOnly: Boolean;
      out Text: TLandrixXmlUtf8; Fallback: Boolean = False): string;
    function CallTextFunction(Id: TLandrixXmlXPathFunctionId;
      const Args: array of TLandrixXmlXPathSequence): TLandrixXmlXPathSequence;
    function ParseJson(const Text: TLandrixXmlUtf8; const Options: TLandrixXmlXPathSequence;
      const Name: string; ToXml: Boolean): TLandrixXmlXPathSequence;
    function XmlToJson(Node: Integer; const Options: TLandrixXmlXPathSequence;
      const Name: string): TLandrixXmlXPathSequence;
    { a sequence type of the Saxon profile, parsed once per evaluator }
    function ParsedType(const Text: string): TLandrixXmlXPathSequenceType;
    { AsXPath20: the profile of the definition the type belongs to (the
      function, the variable), not that of the caller }
    function ConvertTo(const S: TLandrixXmlXPathSequence; const T: TLandrixXmlXPathSequenceType;
      const FunctionName: string; AsXPath20: Boolean): TLandrixXmlXPathSequence;
    { the coercion rules of XPath 4.0 and what they need, Name for
      messages (LandrixXmlXPathCoerce.inc) }
    function CoerceValue(const S: TLandrixXmlXPathSequence; const T: TLandrixXmlXPathSequenceType;
      const Name: string): TLandrixXmlXPathSequence;
    procedure CoerceItem(const Item: TLandrixXmlXPathItem; const T: TLandrixXmlXPathSequenceType;
      const Name: string; var Output: TLandrixXmlXPathSequence);
    procedure CoerceAtomic(const Item: TLandrixXmlXPathItem; const T: TLandrixXmlXPathSequenceType;
      const Name: string; out Output: TLandrixXmlXPathItem);
    procedure CoerceChoice(const Item: TLandrixXmlXPathItem; const T: TLandrixXmlXPathSequenceType;
      const Name: string; var Output: TLandrixXmlXPathSequence);
    function CoerceContainer(const Item: TLandrixXmlXPathItem; const T: TLandrixXmlXPathSequenceType;
      const Name: string; AsCast: Boolean): TLandrixXmlXPathItem;
    function CoerceRecord(const Item: TLandrixXmlXPathItem; const T: TLandrixXmlXPathSequenceType;
      const Name: string; AsCast: Boolean): TLandrixXmlXPathItem;
    function ChoiceMatches(const Item: TLandrixXmlXPathItem; const T: TLandrixXmlXPathSequenceType): Boolean;
    function RecordMatches(const Item: TLandrixXmlXPathItem; const T: TLandrixXmlXPathSequenceType): Boolean;
    { the labeled record types and their records }
    procedure ReadRecordTypes;
    function RecordNumber(const LocalName: TLandrixXmlUtf8): Integer;
    function RecordDef(Number: Integer): TLandrixXmlXPathRecordDef;
    function RecordTypeNumber(const T: TLandrixXmlXPathSequenceType): Integer;
    function LabelOf(const Item: TLandrixXmlXPathItem): Integer;
    function InitialValue(Def: TLandrixXmlXPathRecordDef; Field: Integer): TLandrixXmlXPathSequence;
    procedure CheckRecord(Def: TLandrixXmlXPathRecordDef; const Item: TLandrixXmlXPathItem; const Name: string);
    function RecordFields(Number: Integer): TLandrixXmlXPathSequenceType;
    function LabeledType(Number: Integer): TLandrixXmlXPathSequenceType;
    function MakeRecord40(Number: Integer; const Values: array of TLandrixXmlXPathSequence): TLandrixXmlXPathItem;
    function RecordKeyType(Number: Integer): TLandrixXmlXPathSequenceType;
    function RecordIsFunction(const Item: TLandrixXmlXPathItem; const T: TLandrixXmlXPathSequenceType): Boolean;
    procedure EvalButWith(Index: Integer; Context: Integer; Position, Size: Integer;
      const ContextItem: TLandrixXmlXPathSequence; var Output: TLandrixXmlXPathSequence);
    function CastToChoice(const Item: TLandrixXmlXPathItem; const T: TLandrixXmlXPathSequenceType;
      Literal: Boolean): TLandrixXmlXPathItem;
    function CastItem40(const Item: TLandrixXmlXPathItem; const T: TLandrixXmlXPathSequenceType):
      TLandrixXmlXPathItem;
    function CastToSequence40(const S: TLandrixXmlXPathSequence; const T: TLandrixXmlXPathSequenceType):
      TLandrixXmlXPathSequence;
    function CastValue40(Index: Integer; var S, Output: TLandrixXmlXPathSequence): Boolean;
  public
    { The tree is not owned. nil: no document (evaluate with the context
      node -1). }
    constructor Create(Tree: TLandrixXmlXPathTree);
    destructor Destroy; override;
    { Evaluates Expr with the node ContextNode as context item (position 1,
      size 1). The caller frees the result. }
    function Evaluate(Expr: TLandrixXmlXPathExpression; ContextNode: Integer): TLandrixXmlXPathResult;
    function EvaluateBoolean(Expr: TLandrixXmlXPathExpression; ContextNode: Integer): Boolean;
    { the string values of the items joined with spaces (xsl:value-of;
      a function item cannot be atomized: FOTY0013) }
    function EvaluateStringUtf8(Expr: TLandrixXmlXPathExpression; ContextNode: Integer): TLandrixXmlUtf8;
    function EvaluateStringW(Expr: TLandrixXmlXPathExpression; ContextNode: Integer): TLandrixXmlWide;
    function EvaluateString(Expr: TLandrixXmlXPathExpression; ContextNode: Integer): string;
    { The value of a variable for the evaluations from now on, by its name
      as given to Context.DeclareVariable. Context: the static context the
      expressions were compiled with (it must still live); an expression
      sees only the variables declared before it was compiled. A name
      that is not declared raises ELandrixXmlError (xecInvalidArgument); a
      variable without a value is XPDY0002 when it is read. The value
      stays until it is set again. Use one context for all variables of
      an evaluator: the values are kept by the number of the declaration,
      so an expression of another context would see them as its own. A
      string is an xs:string; for
      another type use the result of an expression such as
      xs:date('2027-01-01') with SetVariableResult. }
    procedure SetVariableUtf8(Context: TLandrixXmlXPathStaticContext; const Name, Value: TLandrixXmlUtf8);
    procedure SetVariableW(Context: TLandrixXmlXPathStaticContext; const Name: TLandrixXmlUtf8;
      const Value: TLandrixXmlWide);
    procedure SetVariable(Context: TLandrixXmlXPathStaticContext; const Name: TLandrixXmlUtf8; const Value: string);
    { a node of the tree (or of another one the evaluator has: the number
      TLandrixXmlXPathResult.Node gives) }
    procedure SetVariableNode(Context: TLandrixXmlXPathStaticContext; const Name: TLandrixXmlUtf8; Node: Integer);
    { all items of a result; it can be freed afterwards. One with other
      items than atomic values must come from this evaluator, with the
      same dynamic context: no document or text resource added,
      ImplicitTimeZone and CurrentDateTime not changed and ClearCache not
      called since (else xecInvalidArgument). }
    procedure SetVariableResult(Context: TLandrixXmlXPathStaticContext; const Name: TLandrixXmlUtf8;
      Value: TLandrixXmlXPathResult);
    function EvaluateSequence(Expr: TLandrixXmlXPathExpression; ContextNode: Integer): TLandrixXmlXPathSequence;
    { EvaluateSequence with any focus (see TLandrixXmlXPathFocus; internal);
      an invalid focus raises ELandrixXmlError (xecInvalidArgument) }
    function EvaluateInFocus(Expr: TLandrixXmlXPathExpression;
      const Focus: TLandrixXmlXPathFocus): TLandrixXmlXPathSequence;
    { EvaluateInFocus without the copy of the result: its items may be shared
      with a variable or a kept value and must never be changed (to be bound
      with BindOwnValue; internal) }
    function EvaluateInFocusShared(Expr: TLandrixXmlXPathExpression;
      const Focus: TLandrixXmlXPathFocus): TLandrixXmlXPathSequence;
    { EvaluateSequence as an XSLT match pattern (see the unit comment); Expr
      is the path of the matched nodes (//a for the pattern a) }
    function EvaluatePattern(Expr: TLandrixXmlXPathExpression; ContextNode: Integer): TLandrixXmlXPathSequence;
    { True if Node is one of the nodes EvaluatePattern(Expr, root of Node)
      returns (internal): decided from the node upwards when Expr is a path of
      child and attribute steps and "//" (the predicates of a step are
      evaluated on the node's siblings) or has other downward axes,
      parenthesized unions, intersect, except and filters without a position
      (in a tree without document node also with one, variables and
      functions); otherwise and after a dynamic error in a path of the first
      kind through EvaluatePattern (which has no intersect and except). A
      predicate that cannot read the position is evaluated for the node alone:
      a dynamic error in it means no match. Relative: Expr is "//" followed by
      a relative pattern (the caller gives patterns starting with "/" or
      document-node() as rooted paths); then a node without parent matches the
      first step, as in XSLT 3.0. In a tree without document node, after a
      dynamic error in a step with a positional predicate, that step alone is
      evaluated as by EvaluatePattern. current() is CurrentNode, as the caller
      sets it. }
    function MatchesPattern(Expr: TLandrixXmlXPathExpression; Node: Integer; Relative: Boolean): Boolean;
    { MatchesPattern for the context item of Focus, which may be any item:
      one that is no node matches only a predicate pattern of XSLT 3.0,
      "." or ".[...]", the predicates evaluated with the item as the
      context item (position 1 of 1; a dynamic error in one: no match). A
      node is matched against such a pattern in the same way, an
      attribute too. }
    function MatchesFocus(Expr: TLandrixXmlXPathExpression; const Focus: TLandrixXmlXPathFocus;
      Relative: Boolean): Boolean;
    { Helpers (internal): the string value of an item (as simple content: a
      function item or map cannot be atomized, FOTY0013; an array gives the
      string values of its atomized members joined with spaces), the effective
      boolean value of a sequence (FORG0006), the function conversion rules to
      a declared type (as in the Saxon profile; Name for messages), the tree
      of a node and the number its nodes start from. }
    function ItemString(const Item: TLandrixXmlXPathItem): TLandrixXmlUtf8;
    { fn:string of an item (FOTY0014 for a function item, map or array) }
    function ItemStringValue(const Item: TLandrixXmlXPathItem): TLandrixXmlUtf8;
    function EffectiveBoolean(const S: TLandrixXmlXPathSequence): Boolean;
    { Helpers of xsl:sort (internal): the atomized sequence (fn:data);
      fn:number of an item; the order of two sort key values (negative, 0,
      positive): NaN before the other numbers and equal to NaN, the rest as by
      "lt" (XPTY0004 for values without an order between them); CaseOrder 1
      upper-first, -1 lower-first for two strings: compared without case
      first, then at the first character that differs in case the upper
      (lower) case one first, equal if there is none, as Saxon does for ASCII
      letters; "without case" is the code point order of the lower-case
      strings, while Saxon puts a letter with a diacritic next to its base
      letter (Saxon difference: case-order-codepoints); 0 the codepoint order.
      }
    function DataOf(const S: TLandrixXmlXPathSequence): TLandrixXmlXPathSequence;
    { the first value of S as XSLT backwards compatible processing takes it
      (internal): the first item if it is no array, else the first atomized
      value of the first array that has one (each array atomized as a whole:
      FOTY0013 for a map or function item among its members); the arrays share
      one memo, so an array met again is not read again; Total: as fn:compare
      of XPath 4.0 orders them, any type }
    function FirstValue(const S: TLandrixXmlXPathSequence): TLandrixXmlXPathSequence;
    function NumberOf(const Item: TLandrixXmlXPathItem): TLandrixXmlXPathItem;
    function SortCompare(const A, B: TLandrixXmlXPathItem; CaseOrder: Integer;
      Total: Boolean = False): Integer;
    { the compiled regular expression of fn:matches (owned by the evaluator;
      FORX0001, FORX0002 and FOER0000 as there), in the dialect of XPath 2.0
      (AsXPath20) or of the Saxon profile; internal); valid until the next
      call (the cache starts over when it is full) }
    function CompiledRegex(const Pattern, Flags: TLandrixXmlUtf8; AsXPath20: Boolean): TLandrixXmlRegex;
    { for xsl:analyze-string of XSLT 4.0, internal: the same in the dialect of
      XPath 4.0; the names of its groups ('' without a name; empty if none has
      one), from group 0 on; an fn:captured-group-record of these values }
    function CompiledRegex40(const Pattern, Flags: TLandrixXmlUtf8): TLandrixXmlRegex;
    function CapturedGroup40(const Value: TLandrixXmlUtf8; Position, Number: Integer;
      const Name: TLandrixXmlUtf8): TLandrixXmlXPathItem;
    { S as one fn:compiled-regex-record (XPTY0004 otherwise): its pattern
      and flags }
    procedure RegexRecord40(const S: TLandrixXmlXPathSequence; out Pattern, Flags: TLandrixXmlUtf8);
    function ConvertSequence(const S: TLandrixXmlXPathSequence; const T: TLandrixXmlXPathSequenceType;
      const Name: string): TLandrixXmlXPathSequence;
    { map:merge of XPath 4.0 for xsl:map (internal): Duplicates is the value
      of the option duplicates }
    function MergeMapsAs(const Maps, Duplicates: TLandrixXmlXPathSequence): TLandrixXmlXPathItem;
    { the expression whose profile gives the rules of ConvertSequence outside
      every expression (nil: those of XPath 2.0); internal; not owned }
    property HostExpression: TLandrixXmlXPathExpression read FHostExpression write FHostExpression;
    { the properties of the host language in system-properties() of XPath
      4.0: an xs:QName and its value in turn; internal }
    property HostProperties: TLandrixXmlXPathSequence read FHostProperties write FHostProperties;
    { sets the options of format-number() of XPath 4.0 in the map Item in DF,
      a TXPathDecimalFormat (whose unit the interface does not use; nil: only
      checked), and returns the option format-name; internal }
    function NumberFormat40(const Item: TLandrixXmlXPathItem; DF: TObject; const Name: string):
      TLandrixXmlXPathSequence;
    { the conversion of a function argument to T in XPath 1.0 compatibility
      mode before ConvertSequence (the first item for a single-item type,
      fn:number for xs:double, the string value for xs:string), as for user
      functions; internal }
    function CompatibleArgument(const S: TLandrixXmlXPathSequence;
      const T: TLandrixXmlXPathSequenceType): TLandrixXmlXPathSequence;
    { the tree of Node; xecUnsupported for a namespace node, which is in no
      tree (see IsNamespaceNode) }
    function TreeOfNode(Node: Integer; out Base: Integer): TLandrixXmlXPathTree;
    { Namespace nodes, internal. Whether the node number Node is that of a
      namespace node; its parent (the number of the element, -1 for none), its
      prefix ('' for the default namespace) and its URI. A number from before
      ClearCache raises ELandrixXmlError (xecInvalidOperation). }
    function IsNamespaceNode(Node: Integer): Boolean;
    function NamespaceParent(Node: Integer): Integer;
    function NamespacePrefix(Node: Integer): TLandrixXmlUtf8;
    function NamespaceUri(Node: Integer): TLandrixXmlUtf8;
    { the place of a namespace node among those of its parent, from 0 on in
      document order (-1 without a parent) }
    function NamespacePosition(Node: Integer): Integer;
    { the namespace nodes of the element Element in document order; empty
      for another node }
    function NamespaceNodes(Element: Integer): TLandrixXmlXPathSequence;
    { a new namespace node without a parent, another node with every call;
      in document order after all other nodes }
    function AddNamespaceNode(const Prefix, Uri: TLandrixXmlUtf8): Integer;
    { the document order of two nodes (also of different trees): negative,
      0 (the same node) or positive. The numbers of two nodes that are no
      namespace nodes are in document order. }
    function CompareNodes(A, B: Integer): Integer;
    { the number of the tree of Node in the order the trees were added: 0
      for the evaluator's own tree }
    function TreeNumber(Node: Integer): Integer;
    { fn:generate-id of a JNode }
    function JNodeId(const Item: TLandrixXmlXPathItem): TLandrixXmlUtf8;
    { For XSLT 4.0, internal: a new JNode without a parent for Value, without
      a key or with that of the JNode Origin }
    function NewJNode(const Value: TLandrixXmlXPathSequence): TLandrixXmlXPathItem;
    function CopyJNode(const Origin: TLandrixXmlXPathItem; const Value: TLandrixXmlXPathSequence):
      TLandrixXmlXPathItem;
    { the value of the JNode Item, its children, and whether it has no
      parent }
    function JNodeValue(const Item: TLandrixXmlXPathItem): TLandrixXmlXPathSequence;
    function JNodeChildren(const Item: TLandrixXmlXPathItem): TLandrixXmlXPathSequence;
    function JNodeIsRoot(const Item: TLandrixXmlXPathItem): Boolean;
    { Items with every JNode replaced by its value, also JNodes in that }
    function WithoutJNodes(const Items: TLandrixXmlXPathSequence): TLandrixXmlXPathSequence;
    { Items, the new content of a map that is copied, with a map of one
      entry for each JNode that stands for an entry (the child of a map, a
      copy of one, or a new one with a key), the value for another one }
    function JNodeEntries(const Items: TLandrixXmlXPathSequence): TLandrixXmlXPathSequence;
    { Internal, all down to PopFrame (use SetVariable): the variables by
      their slots. Those below GlobalCount are global, the others belong to
      the current frame. Setting GlobalCount or FrameSize unbinds the slots
      concerned. }
    procedure SetGlobalCount(Count: Integer);
    procedure SetFrameSize(Size: Integer);
    { Value copied: the caller may change its items afterwards }
    procedure BindValue(Slot: Integer; const Value: TLandrixXmlXPathSequence);
    { BindValue without the copy: Value is bound as it is and its items must
      never be changed afterwards (a sequence of the evaluator's own;
      internal) }
    procedure BindOwnValue(Slot: Integer; const Value: TLandrixXmlXPathSequence);
    { Value as an xs:string; malformed UTF-8 raises ELandrixXmlError
      (xecInvalidUnicode, the byte offset) and binds nothing }
    procedure BindString(Slot: Integer; const Value: TLandrixXmlUtf8);
    { evaluated on first use with ContextNode as context item }
    procedure BindLazy(Slot: Integer; Expr: TLandrixXmlXPathExpression; ContextNode: Integer);
    { BindLazy, the value converted to T when it is evaluated (an XSLT
      variable with "as"; internal); TypeCode: the error code when it does not
      match ('': that of the conversion) }
    procedure BindLazyAs(Slot: Integer; Expr: TLandrixXmlXPathExpression; ContextNode: Integer;
      const T: TLandrixXmlXPathSequenceType; const TypeCode: string = '');
    procedure UnbindFrame;
    { A new frame of Size unbound slots for a call (an XSLT template or
      stylesheet function; internal); PopFrame returns to the frame before it.
      Globals and kept values are not touched. The caller pops in a finally
      block. }
    procedure PushFrame(Size: Integer);
    procedure PopFrame;
    { forgets the kept values of context-free subexpressions (see the unit
      comment); needed when the tree changes while the evaluator lives.
      Variables keep their values (their context nodes belong to the old
      tree): bind them again. }
    procedure ClearCache;
    { the tree doc(Uri) and document(Uri) return (the URI as written in the
      expression; doc and doc-available resolve a relative one against
      TLandrixXmlXPathStaticContext.BaseUri if that is set),
      which has a document node; not owned, it must live as long as the
      evaluator and its results }
    procedure AddDocument(const Uri: TLandrixXmlUtf8; Tree: TLandrixXmlXPathTree);
    { The text resource that fn:unparsed-text(Uri), fn:unparsed-text-lines,
      fn:unparsed-text-available and fn:json-doc read (not in xppXPath20):
      Bytes as they are stored (a byte string, not converted), Encoding
      its encoding from outside (as a charset of a media type; '' for
      none). The URI is compared as written in the expression, a
      relative one resolved against
      TLandrixXmlXPathStaticContext.BaseUri if that is set; adding one again replaces it (the last one counts). The bytes
      are decoded on each call as F&O 3.1 section 14.6.1 says: Encoding,
      else the encoding argument, else a byte order mark, else UTF-8
      (json-doc: UTF-16 and UTF-32 are told from the first bytes too).
      Encodings: UTF-8, UTF-16 (LE, BE), UTF-32 (LE, BE), ISO-8859-1,
      ISO-8859-15, Windows-1252 and US-ASCII, others are FOUT1190.
      Nothing else is read: no files, no network (a URI that was not
      added is FOUT1170). Kept values and evaluated
      variables are forgotten (they may have read the resource), and the
      dynamic context changes as with AddDocument (function items that
      took it fail with FOER0000). }
    procedure AddTextResource(const Uri, Bytes: TLandrixXmlUtf8; const Encoding: TLandrixXmlUtf8 = '');
    { A tree fn:doc does not find (a temporary tree of XSLT, with or without a
      document node, or a document the host read: DocumentUri is then its
      fn:document-uri; internal); returns the number of its node 0. The node
      numbers given so far and the kept values stay (until ClearCache, which
      numbers all trees again). Not owned: it must live as long as the
      evaluator and the values that hold its nodes. }
    function AddTree(Tree: TLandrixXmlXPathTree; const DocumentUri: TLandrixXmlUtf8 = ''): Integer;
    { A tree added with AddTree (Node0: the number AddTree gave) that no value
      holds a node of any more: the evaluator forgets it, the caller frees it
      (internal). Its node numbers and its tree number are not given again:
      kept values and indexes that still list them are never asked for them,
      and looking a node of a released tree up raises an error
      (xecInvalidOperation). }
    procedure ReleaseTree(Node0: Integer);
    { counts the values with nodes, maps, arrays or function items that the
      evaluator kept outside the expression being evaluated: a lazily bound
      variable evaluated, the third argument of fn:error (for the XSLT
      units: what they hold is not to be released) }
    property HeldNodes: Int64 read FHeldNodes;
    { user functions (TLandrixXmlXPathFunctionDef) by their index in the
      static context; not owned }
    property Functions: TList read FFunctions write FFunctions;
    { the node fn:current() returns (the context node of a Schematron rule) }
    property CurrentNode: Integer read FCurrentNode write FCurrentNode;
    { how many lazily bound variables are being evaluated (a caller tells
      a function call made for a global variable from one of its own) }
    property LazyDepth: Integer read FLazyDepth;
    { the message of the last error that came out of the evaluation of a
      lazily bound variable (or of its kept error), '' if none: xsl:try does
      not catch an error of a variable declared outside it (internal) }
    property SlotFailure: string read FSlotFailure write FSlotFailure;
    { the third argument of the last fn:error call, the message of the error
      it raised, its description and the namespace URI, prefix and local name
      of its code (err:value, err:description and err:code of xsl:catch; the
      description and the names here are UTF-8, a string of Delphi 6 and 7 may
      lose characters; internal). Written when a kept error is raised again. }
    property RaisedValue: TLandrixXmlXPathSequence read FRaisedValue write FRaisedValue;
    property RaisedMessage: string read FRaisedMessage write FRaisedMessage;
    property RaisedDescription: TLandrixXmlUtf8 read FRaisedDescription write FRaisedDescription;
    property RaisedCodeUri: TLandrixXmlUtf8 read FRaisedCodeUri write FRaisedCodeUri;
    property RaisedCodePrefix: TLandrixXmlUtf8 read FRaisedCodePrefix write FRaisedCodePrefix;
    property RaisedCodeLocal: TLandrixXmlUtf8 read FRaisedCodeLocal write FRaisedCodeLocal;
    { the compiled form of the expression being evaluated; in a host
      function the caller's (its LookupNamespace resolves a name given as
      a string) }
    property CallerExpression: TLandrixXmlXPathCode read FExpr;
    { in a host function: it is called through a function item (a
      dynamic call: no XPath 1.0 conversion of the arguments, no
      caller's focus beyond the one the item took) }
    property DynamicHostCall: Boolean read FDynamicHostCall;
    { in a host function: it is called from the body of an inline
      function (not from a host or user function called there); XSLT
      has no current item, group, grouping key or captured substrings
      there }
    property InlineHostCall: Boolean read FInlineHostCall;
    { internal: what function items of host functions keep of the host's
      context (not asked for in the body of an inline function), and in a
      dynamic call what the item called has kept }
    property OnHostCapture: TLandrixXmlXPathHostCapture read FOnHostCapture write FOnHostCapture;
    property HostContext: ILandrixXmlXPathValue read FHostContext write FHostContext;
    { also for the XSLT units: where fn:csv-doc, fn:unparsed-binary and
      fn:doc with options of XPath 4.0 find their resources instead of in
      AddTextResource and AddDocument }
    property OnHostText: TLandrixXmlXPathHostText read FOnHostText write FOnHostText;
    property OnHostDocument: TLandrixXmlXPathHostDocument read FOnHostDocument write FOnHostDocument;
    { also for the XSLT units: the labeled record types of the host
      (TLandrixXmlXPathRecordDef; not owned) and what it does for them }
    property RecordDefs: TList read FRecordDefs write FRecordDefs;
    property OnHostField: TLandrixXmlXPathHostField read FOnHostField write FOnHostField;
    property OnHostWhere: TLandrixXmlXPathHostWhere read FOnHostWhere write FOnHostWhere;
    { the expression that calls a host function (or made the function item
      called) is not trusted: its functions reach no external resource
      (the static context has LandrixXmlXPathSandbox as a namespace
      prefix) }
    function Sandboxed: Boolean;
    { the options of document() in XSLT 4.0, Options one map or empty: the
      base URI ('' if not given), strip-space and xinclude; an error for
      what the library does not have }
    procedure DocumentOptions40(const Options: TLandrixXmlXPathSequence; out Base: TLandrixXmlUtf8;
      out Strip: TLandrixXmlXPathStripSpace; out XInclude: Boolean);
    { Bytes as fn:unparsed-text (Lines: fn:unparsed-text-lines) of XPath 4.0
      decodes them with its second argument Second, an encoding or options:
      '' or the error code; CheckOnly: only that }
    function DecodeText40(const Bytes: TLandrixXmlUtf8; const Second: TLandrixXmlXPathSequence;
      Lines, CheckOnly: Boolean; const Name: string; out Text: TLandrixXmlUtf8): string;
    { FODC0013 if the document Node has an element xi:include }
    procedure CheckNoXInclude40(Node: Integer; const Name: string);
    { an fn:error-details-record of these values, in the order of its
      fields }
    function ErrorDetails40(const Values: array of TLandrixXmlXPathSequence): TLandrixXmlXPathItem;
    { the text two numbers share exactly if they are equal in XPath 4.0,
      by their exact values; for the XSLT units }
    function ExactNumberKey(const Item: TLandrixXmlXPathItem): TLandrixXmlUtf8;
    property Tree: TLandrixXmlXPathTree read FTree;
    { the maximum nesting of calls of user and inline functions (default
      500). A built-in function that calls a function item (for-each,
      sort) and a partial application are no level of their own; calls of
      such function items may be nested twice as deep }
    property MaxDepth: Integer read FMaxDepth write FMaxDepth;
    { the stack the nested user function calls of one evaluation may use,
      counted from the outermost call, and the stack a deeply nested
      expression (predicates, calls, a long chain such as 1+1+...) may
      use, counted from the start of the evaluation (default
      LandrixXmlDefaultMaxStackBytes; 0 or less: no budget). Deeper
      raises FOER0000 (xecLimit) instead of overflowing the stack: MaxDepth
      alone does not keep 500 levels within a 1 MB stack. Set it for
      threads with a smaller stack. The parser has a budget of its own:
      an expression nested more than 3000 levels, or deeper than 256 KB
      of stack allow (about 125 levels with Delphi 6), an expression tree
      deeper than 1000 levels (a chain such as 1+1+...), and a chain of
      more than 3000 variables evaluated within each other raise FOER0000
      (xecLimit) too. }
    property MaxStackBytes: Integer read FMaxStackBytes write FMaxStackBytes;
    { Where MaxStackBytes counts from (internal): nil (default), the start of
      the outermost evaluation or user function call; else an address of a
      frame further out, so that the budget covers the caller's stack too. }
    property StackBase: PAnsiChar read FFixedStackBase write FFixedStackBase;
    { The implicit time zone in minutes east of UTC (-840 to 840; default
      0, UTC): values without a time zone are compared with and
      subtracted from others in it, and current-dateTime() has it. }
    property ImplicitTimeZone: Integer read FImplicitTimeZone write SetImplicitTimeZone;
    { What current-dateTime(), current-date() and current-time() return
      (with the implicit time zone: a value with a time zone is adjusted
      to it, one without gets it); a value that is not a valid date and
      time (hour 0 to 23) raises ELandrixXmlError. If it is not set, SysUtils.Now is read
      at the first use and kept for the evaluator's lifetime; Now is the
      local clock, so that value is the right instant only if
      ImplicitTimeZone is the local offset. Reading the property before
      the first use reads the clock. }
    property CurrentDateTime: TLandrixXmlXsdDateTime read GetCurrentDateTime write SetCurrentDateTime;
    { forgets a CurrentDateTime set before: the clock is read again }
    procedure ClearCurrentDateTime;
  end;

{ The empty sequence and single items. }
function LandrixXmlXPathEmpty: TLandrixXmlXPathSequence;
function LandrixXmlXPathStringItem(const S: TLandrixXmlUtf8): TLandrixXmlXPathSequence;
function LandrixXmlXPathNodeItem(Node: Integer): TLandrixXmlXPathSequence;
{ S as Collation compares it: two strings compare as their forms do by
  code points }
function LandrixXmlXPathFoldCase(const S: TLandrixXmlUtf8; Collation: TLandrixXmlXPathCollation): TLandrixXmlUtf8;
{ an xs:QName (Prefix '' for none); internal }
function LandrixXmlXPathQNameItem(const Uri, Prefix, LocalName: TLandrixXmlUtf8): TLandrixXmlXPathSequence;
{ an xs:boolean; internal }
function LandrixXmlXPathBooleanItem(Value: Boolean): TLandrixXmlXPathSequence;
procedure LandrixXmlXPathAppend(var S: TLandrixXmlXPathSequence; const Item: TLandrixXmlXPathItem);
{ Relative resolved against Base (RFC 3986, as fn:resolve-uri; an absolute
  Relative stays as it is); internal. }
function LandrixXmlXPathResolveUri(const Relative, Base: TLandrixXmlUtf8): TLandrixXmlUtf8;
{ The base URI of node Node of Tree (as fn:base-uri: xml:base included), False
  for none; internal. }
function LandrixXmlXPathNodeBaseUri(Tree: TLandrixXmlXPathTree; Node: Integer; out Uri: TLandrixXmlUtf8): Boolean;
{ internal: whether A is a subtype of B }
function LandrixXmlXPathTypeWithin(const A, B: TLandrixXmlXPathSequenceType): Boolean;
{ internal: whether each of the two sequence types is a subtype of the other
  (XSLT 3.0 3.5.3.3: identical types) }
function LandrixXmlXPathTypesIdentical(const A, B: TLandrixXmlXPathSequenceType): Boolean;
{ The name the fn:function-lookup call at node Index of Expr looks up, if its
  first argument is a literal (xs:QName('...') or QName('...', '...') with
  string literals), resolved as the call resolves it (white space trimmed, the
  prefix in the static namespaces of Expr); False if it is no literal or no
  valid name. Internal. }
function LandrixXmlXPathLookupLiteral(Expr: TLandrixXmlXPathExpression; Index: Integer;
  out NamespaceUri, LocalName: TLandrixXmlUtf8): Boolean;
{ For the XSLT units: a copy of the document Source without its text nodes
  of white space only, but those in the scope of xml:space="preserve" }
function LandrixXmlXPathStripped(Source: TLandrixXmlXPathTree): TLandrixXmlXPathTree;
{ The name of the function item Item as messages give it (name#arity, or
  function#arity for an anonymous one; map(*) or array(*) for a map or an
  array); internal. }
function LandrixXmlXPathFunctionItemName(const Item: TLandrixXmlXPathItem): TLandrixXmlUtf8;
{ The bytes of a text resource decoded as fn:unparsed-text (Json False) or
  fn:json-doc (Json True) decode them; internal. Given: Encoding is the
  encoding (a name of UTF-8, UTF-16, UTF-16LE, UTF-16BE, UTF-32, UTF-32LE,
  UTF-32BE, ISO-8859-1, ISO-8859-15, Windows-1252 or US-ASCII or one of their
  aliases, case ignored; any other is FOUT1190; UTF-16 and UTF-32 take the
  order from a byte order mark, else big endian; a leading U+FEFF is dropped
  afterwards); otherwise a byte order mark of UTF-8 or UTF-16 (json-doc: of
  UTF-32 too, and the zero bytes of UTF-32 and UTF-16 without one) decides,
  else UTF-8. Returns '' with the text in Text, or the error code: FOUT1190
  for bytes that are not in an encoding given, FOUT1200 for bytes that are not
  in the encoding found, FOUT1190 for a character that is no XML character
  (json-doc: such characters stay in the text, for fn:parse-json, which
  rejects U+0000 to U+001F and handles U+FFFE and U+FFFF as their escapes).
  CheckOnly: only the error code, Text stays ''. A limit error (FOER0000) for
  2 GB of bytes or text or more. }
function LandrixXmlXPathDecodeText(const Bytes, Encoding: TLandrixXmlUtf8; Given, Json: Boolean;
  out Text: TLandrixXmlUtf8; CheckOnly: Boolean = False): string;
{ Whether Href can name a text resource (fn:unparsed-text and the others, F&O
  3.1 section 14.6.1; FOUT1170 otherwise): no fragment, no space or control
  character, a valid URI as fn:resolve-uri takes it (a query is part of it);
  internal. }
function LandrixXmlXPathTextUriOk(const Href: TLandrixXmlUtf8): Boolean;
{ Maps and arrays of XPath 3.1, for the XSLT and Schematron units, the QT3
  helper and the tests; internal. The sequence S with every array replaced by
  its members, flattened (sequence normalization, simple content; S itself if
  it has no array; FOER0000 for an array bound to another evaluator or to a
  dynamic context of Evaluator that has changed). }
function LandrixXmlXPathFlattenArrays(Evaluator: TLandrixXmlXPathEvaluator;
  const S: TLandrixXmlXPathSequence): TLandrixXmlXPathSequence;
{ The keys and values of the map Map in insertion order, read by
  Evaluator (FOER0000 for a map bound to another evaluator or to a
  dynamic context of Evaluator that has changed). }
procedure LandrixXmlXPathMapEntries(Evaluator: TLandrixXmlXPathEvaluator; const Map: TLandrixXmlXPathItem;
  out Keys: TLandrixXmlXPathItems; out Values: TLandrixXmlXPathSequences);
{ The members of the array AnArray, read by Evaluator (FOER0000 as for
  LandrixXmlXPathMapEntries). }
function LandrixXmlXPathArrayMembers(Evaluator: TLandrixXmlXPathEvaluator;
  const AnArray: TLandrixXmlXPathItem): TLandrixXmlXPathSequences;
{ A map of the keys (atomic values, XPTY0004 otherwise) and values in
  this order; XQDY0137 for two keys that are the same key. Evaluator:
  the evaluator of the nodes among the values (nil without nodes). }
function LandrixXmlXPathMakeMap(const Keys: array of TLandrixXmlXPathItem;
  const Values: array of TLandrixXmlXPathSequence; Evaluator: TLandrixXmlXPathEvaluator): TLandrixXmlXPathItem;
{ An array of the members; Evaluator as for LandrixXmlXPathMakeMap. }
function LandrixXmlXPathMakeArray(const Members: array of TLandrixXmlXPathSequence;
  Evaluator: TLandrixXmlXPathEvaluator): TLandrixXmlXPathItem;
{ For xsl:analyze-string of XSLT 4.0, internal: see
  TLandrixXmlXPathEvaluator.CompiledRegex40. }
function LandrixXmlXPathGroupNames(Re: TLandrixXmlRegex): TLandrixXmlUtf8Array;
{ For the XSLT units (the XSLT 3.0 json and adaptive output methods and csv),
  internal: the sequence Values (items of Evaluator) serialized as
  fn:serialize does it with the output properties Props (a
  TXPathOutputProperties of the internal unit LandrixXmlXPathSerialize, method
  json, csv or adaptive), as characters (UTF-8). }
function LandrixXmlXPathSerializeSequence(Evaluator: TLandrixXmlXPathEvaluator;
  const Values: TLandrixXmlXPathSequence; Props: TObject): TLandrixXmlUtf8;
{ For the XSLT units (TransformToRaw), internal: Values (items of Evaluator,
  never changed afterwards) as a result, which holds Keeper, as every result
  made from it does. }
function LandrixXmlXPathMakeResult(Evaluator: TLandrixXmlXPathEvaluator; const Values: TLandrixXmlXPathSequence;
  const Keeper: IInterface): TLandrixXmlXPathResult;
{ For the helper of the W3C XSLT suite, internal: the items of AResult; its
  nodes have the numbers of the evaluator that made it, so another evaluator
  can only read the items that are none. }
function LandrixXmlXPathResultItems(AResult: TLandrixXmlXPathResult): TLandrixXmlXPathSequence;
{ For the XSLT units (parameter-document of xsl:output and
  xsl:result-document), internal: the serialization parameters of the
  output:serialization-parameters element E of Tree read into Props (a
  TXPathOutputProperties) as fn:serialize reads them (SEPM0017, SEPM0018,
  SEPM0019, XPTY0004 for another element). }
procedure LandrixXmlXPathReadSerializationParameters(Tree: TLandrixXmlXPathTree; E: Integer; Props: TObject);
{ For the XSLT units (the output properties of XSLT 4.0), internal: the kind
  of a serialization parameter that Serialization 4.0 adds (1 a Boolean one, 2
  a string, 0 another name); and the values of Props (a
  TXPathOutputProperties) made what the serializer uses, with the rules of
  Serialization 4.0 (SEPM0016 for a value that is not allowed). }
function LandrixXmlXPathOutputKind40(const Name: TLandrixXmlUtf8): Integer;
procedure LandrixXmlXPathOutputRules40(Props: TObject);
{ Checks of the storage of maps and arrays for the tests, of what XPath
  cannot show: the form of maps and arrays (flat, trie, vector, view),
  colliding keys, the work of the functions of the map and array
  namespaces: '' if all pass, else the failures, one per line. }
function LandrixXmlXPathContainerSelfCheck: string;
{ The items, map entries and array members copied so far in this thread
  (also by BindValue), for the tests: a difference of two calls bounds
  the work of what ran between them. }
function LandrixXmlXPathCopiedCount: Int64;
{ The default of MaxStackBytes (TLandrixXmlXPathEvaluator and
  TLandrixXmlXsltTransformer): on Windows 3/4 of the stack size of the
  program (SizeOfStackReserve of its PE header, 1 MB unless set with
  $MAXSTACKSIZE or a linker option; also what threads get that do not
  ask for another size); 0 (no budget) on other platforms, whose 8 MB
  main stack holds MaxDepth and MaxTemplateDepth. }
function LandrixXmlDefaultMaxStackBytes: Integer;

const
  { the numbers from here on are those of namespace nodes, not of nodes in
    trees (for the XSLT units; see TLandrixXmlXPathEvaluator.IsNamespaceNode) }
  LandrixXmlXPathNamespaceBase = $40000000;

{ the namespace URI and the local name of Item, an xs:QName; internal }
procedure LandrixXmlXPathQNameParts(const Item: TLandrixXmlXPathItem; out NamespaceUri, LocalName: TLandrixXmlUtf8);

implementation

uses
  LandrixXmlEncoding,
  LandrixXmlReader,
  LandrixXmlSha256,
  LandrixXmlHash,
  LandrixXmlXPathFormat,
  LandrixXmlXPathSerialize;

{$IFDEF FPC}
  { again for the code below: FPC 3.2.4 on aarch64-darwin reported note
    6058 here although LandrixXml.inc switches it off (seen in the Mac
    build of the test runner) }
  {$WARN 6058 OFF}
{$ENDIF}

{$I LandrixXmlCaseData.inc}
{$I LandrixXmlTextData.inc}

type
  PSlot = ^TLandrixXmlXPathSlot;

  { The kept values of one expression: Flags marks the outermost
    context-free subexpressions worth keeping. }
  TExpressionCache = class
  public
    Expression: TLandrixXmlXPathCode;
    Serial: Int64;
    Flags: array of Boolean;
    Have: array of Boolean;
    Values: array of TLandrixXmlXPathSequence;
    { a child step whose predicates do not depend on the position: after
      descendant-or-self::node() ("//") it is evaluated as descendant }
    Fuse: array of Boolean;
    { the value is that of the evaluator's own tree (a rooted path): from a
      node of another tree it is computed without being kept }
    RootOnly: array of Boolean;
    { a child step whose first predicate is "@attribute = value" with a
      value that does not depend on the focus: the attribute step and the
      value (-1 if the step is not one) }
    KeyAttribute: array of Integer;
    KeyValue: array of Integer;
    { an "and" or "or" that is the condition of some or every: bit 0 if
      its left operand depends neither on a local variable or current()
      nor on a nondeterministic or dynamic call (the same value for every
      item of the loop),
      bit 1 for the right operand; 0 for every other node }
    LoopFree: array of Byte;
    { a step or filter of a pattern with a predicate that may read the
      position, or the root of a pattern: 1 if its nodes depend on the
      context node alone (no local variable or current(), no
      nondeterministic or dynamic call in it), 2 if not, 0 while not
      looked at (see KeepsNodes) }
    FocusOnly: array of Byte;
    { a step with a name test: the name's number in the tree it was last
      looked up in (NameTree: the number of the tree's first node; see
      StepName) }
    NameTree: array of Integer;
    NameSerial: array of Int64;
    NameId: array of Integer;
    { a general comparison of an attribute step ("@name", no predicates),
      name() or local-name() of the context item with a value that does
      not depend on the focus: the attribute step or the call, and the
      value (-1 if the node is not one; see AttributePredicate) }
    CompareAttribute: array of Integer;
    CompareValue: array of Integer;
  end;

  { The element children (Deep: descendants) of one parent with one name,
    by the value of one of their attributes (see KeyedStep). Those without
    the attribute are not in it. }
  TKeyIndex = class
  public
    { the parent (node number) and the expanded names in its tree }
    Parent: Integer;
    ChildName: Integer;
    AttributeName: Integer;
    Deep: Boolean;
    { False: not looked at yet (Deep: on the second use, as a scan is
      cheaper for a single one) }
    Built: Boolean;
    { False: too few children, the step is evaluated as usual }
    Indexed: Boolean;
    { the distinct values: the first and the last child with Values[K]
      (positions in Nodes); Marks for KeyedStep }
    Values: array of TLandrixXmlUtf8;
    FirstOf: array of Integer;
    LastOf: array of Integer;
    Marks: array of Boolean;
    ValueCount: Integer;
    { open addressing over Values: value index + 1, 0 = free }
    Table: array of Integer;
    { the children (node numbers) in document order; NextOf the position of
      the next child with the same value (-1 for none) }
    Nodes: array of Integer;
    NextOf: array of Integer;
    { the value's index (-1 if absent); Add: append it if absent }
    function Find(const Value: TLandrixXmlUtf8; Add: Boolean): Integer;
  end;

  { xdFocus: the focus; xdOther: the rest of the dynamic context (a local
    variable, current()), the same for every child of an indexed step;
    xdRoot: the root of the context node's tree ("/a"); xdVolatile:
    another evaluation may give another value (a nondeterministic
    built-in, which makes a new node at every call, a dynamic call, a
    built-in that calls function items, a user function flagged
    xffVolatile; a call through a function item is found when it is
    evaluated, see FVolatileEvents) }
  TDependency = (xdFocus, xdOther, xdRoot, xdVolatile);
  TDependencies = set of TDependency;

  { the payloads of items (ILandrixXmlXPathValue), never changed after
    construction }
  TDecimalValue = class(TInterfacedObject, ILandrixXmlXPathValue)
  public
    Value: TLandrixXmlDecimal;
    constructor Create(const AValue: TLandrixXmlDecimal);
    function Instance: TObject;
  end;

  TDateTimeValue = class(TInterfacedObject, ILandrixXmlXPathValue)
  public
    Value: TLandrixXmlXsdDateTime;
    constructor Create(const AValue: TLandrixXmlXsdDateTime);
    function Instance: TObject;
  end;

  { a duration: months and seconds with the same sign (the seconds with
    at most nine fraction digits) }
  TDurationValue = class(TInterfacedObject, ILandrixXmlXPathValue)
  public
    Months: Integer;
    Seconds: TLandrixXmlDecimal;
    constructor Create(AMonths: Integer; const ASeconds: TLandrixXmlDecimal);
    function Instance: TObject;
  end;

  { an xs:QName: namespace URI, prefix (may be empty) and local name; the
    item's text is the lexical form }
  TQNameValue = class(TInterfacedObject, ILandrixXmlXPathValue)
  public
    NamespaceUri: TLandrixXmlUtf8;
    Prefix: TLandrixXmlUtf8;
    LocalName: TLandrixXmlUtf8;
    constructor Create(const AUri, APrefix, ALocal: TLandrixXmlUtf8);
    function Instance: TObject;
  end;

  { The signature of a function item: the parameter types and the result
    type (no "as": item()*). }
  TFunctionSignature = record
    Params: array of TLandrixXmlXPathSequenceType;
    ResultType: TLandrixXmlXPathSequenceType;
  end;

  { The signature of a built-in form, kept per evaluator (FSignatures) }
  TBuiltinSignature = class
  public
    Signature: TFunctionSignature;
  end;

  { The kinds of function items: a named reference to a built-in function
    (run through a trampoline, the code of the call name($1, ..., $N)) or
    to a user function of the static context (one with a body or one the
    host implements), an inline function with the values it captured, or
    a function item coerced to a function type, or a partial application
    of a function item, or the function next or permute of a random
    number generator; only the call and the signature look at the kind. }
  TFunctionKind = (fkBuiltin, fkUser, fkInline, fkCoerced, fkPartial, fkRandom, fkCsvGet);

  { the state of a random number generator (xoshiro128**: four words, not
    all zero) }
  TRandomState = array[0..3] of Cardinal;

  TFunctionCaptures = array of TLandrixXmlXPathSequence;

  { The payload of a function item (never changed after construction).
    Function items have no identity: the payload's address means nothing. }
  TFunctionValue = class(TInterfacedObject, ILandrixXmlXPathValue)
  public
    Kind: TFunctionKind;
    Arity: Integer;
    { the name (namespace URI and local name, both empty for an anonymous
      function) and the prefix function-name gives it }
    NamespaceUri: TLandrixXmlUtf8;
    Prefix: TLandrixXmlUtf8;
    LocalName: TLandrixXmlUtf8;
    { fkBuiltin: the trampoline; fkUser: the expression the reference was
      in (a host function sees it as the caller's); fkInline: the
      expression of the inline function; CodeRef keeps it }
    Code: TLandrixXmlXPathCode;
    CodeRef: IInterface;
    { fkBuiltin: the function and the profile of the reference (Code is
      nil for a trampoline made at each call: a large arity) }
    Id: TLandrixXmlXPathFunctionId;
    Profile: TLandrixXmlXPathProfile;
    { fkUser: the index of the definition in Functions and its Serial
      (the definition is the caller's and may be gone: the call looks it
      up again and checks the serial) }
    DefIndex: Integer;
    DefSerial: Int64;
    { fkInline: the node of the inline function in Code and the values of
      the variables it captured (in the order of its children); fkPartial:
      the arguments of the target, those of the placeholders empty;
      fkCsvGet: the rows and the map from column names to numbers }
    Node: Integer;
    Captures: TFunctionCaptures;
    { fkPartial: the argument positions of the placeholders, in order }
    Placeholders: array of Integer;
    { fkUser: the declared types of the definition when the reference was
      made; fkPartial: the target's parameter types of the placeholders
      and its result type; fkRandom: next () as map(xs:string, item()),
      permute (item()*) as item()*; in XPath 4.0 next () as
      fn:random-number-generator-record and also
      take (xs:nonNegativeInteger) as xs:double*; fkCsvGet: the types of
      get of fn:parsed-csv-structure-record }
    Signature: TFunctionSignature;
    { fkCoerced and fkPartial: the function item coerced or applied;
      fkCoerced: the function type (its signature) }
    Target: TLandrixXmlXPathItem;
    CoercedType: TLandrixXmlXPathSequenceType;
    { the identity of the evaluator the item depends on (a user function,
      a context- or focus-dependent built-in); nil if it is valid in
      every evaluator }
    Owner: IInterface;
    { the identity of the evaluator's dynamic context the item took (see
      FContextIdentity); nil if it took none }
    ContextOwner: IInterface;
    { the focus taken when the reference was evaluated (a focus-dependent
      built-in, a host function) }
    HasFocus: Boolean;
    { fkUser: the reference was flagged xffVolatile (a call is a
      volatile event, see FVolatileEvents) }
    Volatile: Boolean;
    { fkUser: see TLandrixXmlXPathHostCapture }
    HostContext: ILandrixXmlXPathValue;
    FocusNode: Integer;
    FocusPosition: Integer;
    FocusSize: Integer;
    FocusItem: TLandrixXmlXPathSequence;
    { fkRandom: the state next (arity 0), permute (arity 1) or take
      (arity 1, Node 1) starts from }
    RandomState: TRandomState;
    destructor Destroy; override;
    function Instance: TObject;
  end;

const
  { the trampolines of arities below this are kept per evaluator }
  MaxCachedArity = 8;

procedure Fail(const Code, Msg: string);
begin
  raise ELandrixXmlXPathError.CreateXPath(Code, Msg);
end;

constructor TLandrixXmlXPathFunctionDef.Create;
begin
  inherited Create;
  FSerial := LandrixXmlXPathNextSerial;
end;

type
  { The errors of MaxDepth, MaxStackBytes and MaxLazyDepth (IsLimitStop):
    they depend on where the evaluation started, so a variable does not
    keep them and "and"/"or" do not let the other operand hide them. }
  ELandrixXmlXPathLimitStop = class(ELandrixXmlXPathError);

{ --- sequences ---------------------------------------------------------- }

function LandrixXmlXPathEmpty: TLandrixXmlXPathSequence;
begin
  Result.Items := nil;
  Result.Count := 0;
end;

procedure LandrixXmlXPathAppend(var S: TLandrixXmlXPathSequence; const Item: TLandrixXmlXPathItem);
begin
  if S.Count = Length(S.Items) then
    SetLength(S.Items, 2 * S.Count + 4);
  S.Items[S.Count] := Item;
  Inc(S.Count);
end;

procedure AppendAll(var S: TLandrixXmlXPathSequence; const T: TLandrixXmlXPathSequence);
var
  I: Integer;
begin
  for I := 0 to T.Count - 1 do
    LandrixXmlXPathAppend(S, T.Items[I]);
end;

{ Appends the node Node: the fields are written one by one, which takes
  less time than the copy of an item (the steps of a path append most
  items). }
procedure AppendNode(var S: TLandrixXmlXPathSequence; Node: Integer);
var
  P: ^TLandrixXmlXPathItem;
begin
  if S.Count = Length(S.Items) then
    SetLength(S.Items, 2 * S.Count + 4);
  P := @S.Items[S.Count];
  P^.Kind := xikNode;
  P^.Node := Node;
  P^.Bits := 0;
  P^.Text := '';
  P^.Payload := nil;
  Inc(S.Count);
end;

constructor TDecimalValue.Create(const AValue: TLandrixXmlDecimal);
begin
  inherited Create;
  Value := AValue;
end;

function TDecimalValue.Instance: TObject;
begin
  Result := Self;
end;

constructor TDateTimeValue.Create(const AValue: TLandrixXmlXsdDateTime);
begin
  inherited Create;
  Value := AValue;
end;

function TDateTimeValue.Instance: TObject;
begin
  Result := Self;
end;

constructor TDurationValue.Create(AMonths: Integer; const ASeconds: TLandrixXmlDecimal);
begin
  inherited Create;
  Months := AMonths;
  Seconds := ASeconds;
end;

function TDurationValue.Instance: TObject;
begin
  Result := Self;
end;

constructor TQNameValue.Create(const AUri, APrefix, ALocal: TLandrixXmlUtf8);
begin
  inherited Create;
  NamespaceUri := AUri;
  Prefix := APrefix;
  LocalName := ALocal;
end;

function TQNameValue.Instance: TObject;
begin
  Result := Self;
end;

function TFunctionValue.Instance: TObject;
begin
  Result := Self;
end;

type
  { The fields of a function value that may hold other values (the
    others hold compiled code and identity markers only), moved out
    of a value freed inside the release of another one (see
    TFunctionValue.Destroy) }
  TFunctionFields = class
  public
    Target: TLandrixXmlXPathItem;
    Captures: TFunctionCaptures;
    FocusItem: TLandrixXmlXPathSequence;
  end;

threadvar
  { True while a function value of this thread releases its fields }
  ReleaseBusy: Boolean;
  { the TList of the TFunctionFields still to free (nil if none); a
    plain pointer, as threadvars are not finalized }
  ReleaseQueue: Pointer;

{ Frees the queued fields, last first, until the queue is empty (freeing
  some may queue more); after an error the rest is freed too, in the
  same loop, then the first error goes on (later ones are dropped) }
procedure DrainReleaseQueue(Queue: TList);
var
  Fields: TObject;
  FirstError: Pointer;
begin
  FirstError := nil;
  while Queue.Count > 0 do
  begin
    Fields := TObject(Queue[Queue.Count - 1]);
    Queue.Delete(Queue.Count - 1);
    try
      Fields.Free;
    except
      if FirstError = nil then
        FirstError := AcquireExceptionObject;
    end;
  end;
  if FirstError <> nil then
    raise TObject(FirstError);
end;

{ Releasing a function value releases what it holds (its target,
  captured values, focus item), which may be function values holding
  others, and so on: a chain of any length and shape. So that this does
  not recurse, the release is a trampoline. The outermost destructor of
  a thread releases its own fields; every function value freed meanwhile
  only moves its fields into a TFunctionFields on the queue and returns,
  and the outermost one frees the queued fields one by one until none
  are left. The stack depth stays the same whatever the chain. }
destructor TFunctionValue.Destroy;
var
  Fields: TFunctionFields;
  Queue: TList;
begin
  { holds no other value (CodeRef holds compiled code, Owner and
    ContextOwner are identity markers): released as it is }
  if (Target.Payload = nil) and (Captures = nil) and (FocusItem.Items = nil) then
  begin
    inherited Destroy;
    Exit;
  end;
  if ReleaseBusy then
  begin
    Fields := TFunctionFields.Create;
    try
      if ReleaseQueue = nil then
        ReleaseQueue := TList.Create;
      TList(ReleaseQueue).Add(Fields);
    except
      Fields.Free;
      raise;
    end;
    { moved: the references go to Fields, none is released here }
    Fields.Target := Target;
    Target.Payload := nil;
    Fields.Captures := Captures;
    Captures := nil;
    Fields.FocusItem := FocusItem;
    FocusItem.Items := nil;
  end
  else
  begin
    ReleaseBusy := True;
    try
      try
        Target.Payload := nil;
        Captures := nil;
        FocusItem.Items := nil;
      finally
        if ReleaseQueue <> nil then
          DrainReleaseQueue(TList(ReleaseQueue));
      end;
    finally
      Queue := TList(ReleaseQueue);
      ReleaseQueue := nil;
      ReleaseBusy := False;
      Queue.Free;
    end;
  end;
  inherited Destroy;
end;

{ the payload of a function item }
function ItemFunction(const Item: TLandrixXmlXPathItem): TFunctionValue;
begin
  Result := TFunctionValue(Item.Payload.Instance);
end;

{ the name of a function item for messages: name#arity, or
  function#arity for an anonymous one }
function FunctionItemNameUtf8(F: TFunctionValue): TLandrixXmlUtf8;
var
  Arity: TLandrixXmlUtf8;
begin
  Arity := '#' + LandrixXmlStringToUtf8(IntToStr(F.Arity));
  if F.LocalName = '' then
    Result := 'function' + Arity
  else if F.Prefix <> '' then
    Result := F.Prefix + ':' + F.LocalName + Arity
  else if F.NamespaceUri <> '' then
    Result := 'Q{' + F.NamespaceUri + '}' + F.LocalName + Arity
  else
    Result := F.LocalName + Arity;
end;

function FunctionItemName(F: TFunctionValue): string;
begin
  Result := LandrixXmlUtf8ToString(FunctionItemNameUtf8(F));
end;

{ the arity of an item of LandrixXmlXPathFunctionItemKinds (maps and
  arrays take one argument) }
function ItemArity(const Item: TLandrixXmlXPathItem): Integer;
begin
  if Item.Kind = xikFunction then
    Result := ItemFunction(Item).Arity
  else
    Result := 1;
end;

{ the name of an item of LandrixXmlXPathFunctionItemKinds for messages }
function ItemFunctionNameUtf8(const Item: TLandrixXmlXPathItem): TLandrixXmlUtf8;
begin
  if Item.Kind = xikMap then
    Result := 'map(*)'
  else if Item.Kind = xikArray then
    Result := 'array(*)'
  else
    Result := FunctionItemNameUtf8(ItemFunction(Item));
end;

function ItemFunctionName(const Item: TLandrixXmlXPathItem): string;
begin
  Result := LandrixXmlUtf8ToString(ItemFunctionNameUtf8(Item));
end;

procedure InitItem(out Item: TLandrixXmlXPathItem; Kind: TLandrixXmlXPathItemKind);
begin
  Item.Kind := Kind;
  Item.Node := -1;
  Item.Bits := 0;
  Item.Text := '';
  Item.Payload := nil;
end;

{ the compiled form of Expr (nil for nil) }
function CodeOf(Expr: TLandrixXmlXPathExpression): TLandrixXmlXPathCode;
begin
  if Expr = nil then
    Result := nil
  else
    Result := Expr.Code;
end;

function SingleSeq(const Item: TLandrixXmlXPathItem): TLandrixXmlXPathSequence;
begin
  Result.Items := nil;
  SetLength(Result.Items, 1);
  Result.Items[0] := Item;
  Result.Count := 1;
end;

function LandrixXmlXPathNodeItem(Node: Integer): TLandrixXmlXPathSequence;
var
  Item: TLandrixXmlXPathItem;
begin
  InitItem(Item, xikNode);
  Item.Node := Node;
  Result := SingleSeq(Item);
end;

function StringItem(Kind: TLandrixXmlXPathItemKind; const S: TLandrixXmlUtf8): TLandrixXmlXPathItem;
begin
  InitItem(Result, Kind);
  Result.Text := S;
end;

function LandrixXmlXPathStringItem(const S: TLandrixXmlUtf8): TLandrixXmlXPathSequence;
begin
  Result := SingleSeq(StringItem(xikString, S));
end;

function BooleanItem(B: Boolean): TLandrixXmlXPathItem;
begin
  InitItem(Result, xikBoolean);
  Result.Bits := Ord(B);
end;

function BooleanSeq(B: Boolean): TLandrixXmlXPathSequence;
begin
  Result := SingleSeq(BooleanItem(B));
end;

function IntegerItem(const D: TLandrixXmlDecimal): TLandrixXmlXPathItem;
begin
  InitItem(Result, xikInteger);
  if not LandrixXmlDecimalTryToInt64(D, Result.Bits) then
  begin
    Result.Bits := 0;
    Result.Payload := TDecimalValue.Create(D);
  end;
end;

function IntegerItemOf(Value: Int64): TLandrixXmlXPathItem;
begin
  InitItem(Result, xikInteger);
  Result.Bits := Value;
end;

function DecimalItem(const D: TLandrixXmlDecimal): TLandrixXmlXPathItem;
begin
  InitItem(Result, xikDecimal);
  Result.Payload := TDecimalValue.Create(D);
end;

function DoubleItem(const D: TLandrixXmlDouble): TLandrixXmlXPathItem;
begin
  InitItem(Result, xikDouble);
  Result.Bits := D.Bits;
end;

{ An xs:QName from its parts. }
function QNameItem(const Uri, Prefix, LocalName: TLandrixXmlUtf8): TLandrixXmlXPathItem;
begin
  InitItem(Result, xikQName);
  Result.Payload := TQNameValue.Create(Uri, Prefix, LocalName);
  if Prefix = '' then
    Result.Text := LocalName
  else
    Result.Text := Prefix + ':' + LocalName;
end;

function LandrixXmlXPathQNameItem(const Uri, Prefix, LocalName: TLandrixXmlUtf8): TLandrixXmlXPathSequence;
begin
  Result := LandrixXmlXPathEmpty;
  LandrixXmlXPathAppend(Result, QNameItem(Uri, Prefix, LocalName));
end;

function LandrixXmlXPathBooleanItem(Value: Boolean): TLandrixXmlXPathSequence;
begin
  Result := BooleanSeq(Value);
end;

function ItemQName(const Item: TLandrixXmlXPathItem): TQNameValue;
begin
  Result := TQNameValue(Item.Payload.Instance);
end;

procedure LandrixXmlXPathQNameParts(const Item: TLandrixXmlXPathItem; out NamespaceUri, LocalName: TLandrixXmlUtf8);
begin
  NamespaceUri := ItemQName(Item).NamespaceUri;
  LocalName := ItemQName(Item).LocalName;
end;

{ An xs:float: D rounded to the nearest binary32 value, kept as a double. }
function FloatItem(const D: TLandrixXmlDouble): TLandrixXmlXPathItem;
begin
  InitItem(Result, xikFloat);
  Result.Bits := LandrixXmlDoubleRoundToFloat(D).Bits;
end;

{ An xs:integer (Kind xikInteger) or xs:decimal. }
function DecimalKindItem(Kind: TLandrixXmlXPathItemKind; const D: TLandrixXmlDecimal): TLandrixXmlXPathItem;
begin
  if Kind = xikInteger then
    Result := IntegerItem(D)
  else
    Result := DecimalItem(D);
end;

const
  { how many namespace nodes there can be }
  MaxNamespaceNodes = MaxInt - LandrixXmlXPathNamespaceBase;

{ An xs:date, xs:dateTime or xs:time with its lexical form. }
function DateItem(Kind: TLandrixXmlXPathItemKind; const D: TLandrixXmlXsdDateTime;
  const Text: TLandrixXmlUtf8): TLandrixXmlXPathItem;
begin
  InitItem(Result, Kind);
  Result.Payload := TDateTimeValue.Create(D);
  Result.Text := Text;
end;

{ An xs:duration, xs:yearMonthDuration or xs:dayTimeDuration with its
  lexical form (DurationText). }
function DurationValueItem(Kind: TLandrixXmlXPathItemKind; Months: Integer; const Seconds: TLandrixXmlDecimal;
  const Text: TLandrixXmlUtf8): TLandrixXmlXPathItem;
begin
  InitItem(Result, Kind);
  Result.Payload := TDurationValue.Create(Months, Seconds);
  Result.Text := Text;
end;

{ The values of items. Only InitItem, the constructors above and these
  functions use the value fields of an item. }

function ItemBoolean(const Item: TLandrixXmlXPathItem): Boolean;
begin
  Result := Item.Bits <> 0;
end;

{ the value of an xs:integer or xs:decimal }
function ItemDecimal(const Item: TLandrixXmlXPathItem): TLandrixXmlDecimal;
begin
  if Item.Payload = nil then
    Result := LandrixXmlDecimalFromInt64(Item.Bits)
  else
    Result := TDecimalValue(Item.Payload.Instance).Value;
end;

function ItemDouble(const Item: TLandrixXmlXPathItem): TLandrixXmlDouble;
begin
  Result.Bits := Item.Bits;
end;

{ the value of an xs:date, xs:dateTime or xs:time }
function ItemDateTime(const Item: TLandrixXmlXPathItem): TLandrixXmlXsdDateTime;
begin
  Result := TDateTimeValue(Item.Payload.Instance).Value;
end;

{ the months and seconds of a duration }
function ItemMonths(const Item: TLandrixXmlXPathItem): Integer;
begin
  Result := TDurationValue(Item.Payload.Instance).Months;
end;

function ItemSeconds(const Item: TLandrixXmlXPathItem): TLandrixXmlDecimal;
begin
  Result := TDurationValue(Item.Payload.Instance).Seconds;
end;

const
  { xs:integer and the types derived from it }
  IntegerKinds = [xikInteger, xikNonPositiveInteger .. xikPositiveInteger];
  { xs:string and the types derived from it }
  StringKinds = [xikString, xikNormalizedString .. xikENTITY];
  { xs:gYearMonth, xs:gYear, xs:gMonthDay, xs:gDay, xs:gMonth }
  GregorianKinds = [xikGYearMonth .. xikGMonth];
  BinaryKinds = [xikHexBinary, xikBase64Binary];
  DurationKinds = [xikDuration, xikYearMonthDuration, xikDayTimeDuration];

{ The kind an operation sees: xs:integer, xs:string and xs:dateTime for
  the types derived from them. }
function BasicKind(Kind: TLandrixXmlXPathItemKind): TLandrixXmlXPathItemKind;
begin
  if Kind in IntegerKinds then
    Result := xikInteger
  else if Kind in StringKinds then
    Result := xikString
  else if Kind = xikDateTimeStamp then
    Result := xikDateTime
  else
    Result := Kind;
end;

function IsNumeric(Kind: TLandrixXmlXPathItemKind): Boolean;
begin
  Result := Kind in IntegerKinds + [xikDecimal, xikDouble, xikFloat];
end;

function IsStringLike(Kind: TLandrixXmlXPathItemKind): Boolean;
begin
  Result := Kind in StringKinds + [xikUntypedAtomic, xikAnyUri];
end;

function KindName(Kind: TLandrixXmlXPathItemKind): string;
begin
  Result := LandrixXmlXPathAtomicTypeName(Kind);
end;

{ --- string helpers (code points) ----------------------------------------- }

function CodePointLength(const S: TLandrixXmlUtf8): Integer;
var
  I: Integer;
begin
  Result := 0;
  for I := 1 to Length(S) do
    if (Ord(S[I]) and $C0) <> $80 then
      Inc(Result);
end;

{ The byte position (1-based) of code point N (1-based) in S; Length + 1
  after the end. }
function BytePosition(const S: TLandrixXmlUtf8; N: Integer): Integer;
var
  K: Integer;
begin
  Result := 1;
  K := 1;
  while (Result <= Length(S)) and (K < N) do
  begin
    Inc(Result);
    while (Result <= Length(S)) and ((Ord(S[Result]) and $C0) = $80) do
      Inc(Result);
    Inc(K);
  end;
end;

function NormalizeSpace(const S: TLandrixXmlUtf8): TLandrixXmlUtf8;
var
  I, N: Integer;
  Space: Boolean;
begin
  Result := '';
  SetLength(Result, Length(S));
  N := 0;
  Space := False;
  for I := 1 to Length(S) do
    if S[I] in [' ', #9, #10, #13] then
      Space := N > 0
    else
    begin
      if Space then
      begin
        Inc(N);
        Result[N] := ' ';
        Space := False;
      end;
      Inc(N);
      Result[N] := S[I];
    end;
  SetLength(Result, N);
end;

function Trimmed(const S: TLandrixXmlUtf8): TLandrixXmlUtf8;
var
  A, B: Integer;
begin
  A := 1;
  B := Length(S);
  while (A <= B) and (S[A] in [' ', #9, #10, #13]) do
    Inc(A);
  while (B >= A) and (S[B] in [' ', #9, #10, #13]) do
    Dec(B);
  Result := Copy(S, A, B - A + 1);
end;

function MapCase(const S: TLandrixXmlUtf8; Upper: Boolean): TLandrixXmlUtf8;
var
  CPs: TLandrixXmlCodePoints;
  I, Lo, Hi, Mid, Key, Count, Start, Stop: Integer;
  Buf: TLandrixXmlUtf8;
  Ascii: Boolean;
begin
  CPs := nil;
  { ASCII only: no table }
  Ascii := True;
  for I := 1 to Length(S) do
    if Ord(S[I]) >= $80 then
    begin
      Ascii := False;
      Break;
    end;
  if Ascii then
  begin
    Result := S;
    for I := 1 to Length(Result) do
      if Upper and (Result[I] in ['a'..'z']) then
        Result[I] := AnsiChar(Ord(Result[I]) - 32)
      else if not Upper and (Result[I] in ['A'..'Z']) then
        Result[I] := AnsiChar(Ord(Result[I]) + 32);
    Exit;
  end;
  CPs := LandrixXmlUtf8ToCodePoints(S);
  Result := '';
  if Upper then
    Count := UpperCaseCount
  else
    Count := LowerCaseCount;
  for I := 0 to Integer(Length(CPs)) - 1 do
  begin
    Lo := 0;
    Hi := Count - 1;
    Mid := -1;
    while Lo <= Hi do
    begin
      Mid := (Lo + Hi) div 2;
      if Upper then
        Key := UpperCaseKeys[Mid]
      else
        Key := LowerCaseKeys[Mid];
      if Key = CPs[I] then
        Break;
      if Key < CPs[I] then
        Lo := Mid + 1
      else
        Hi := Mid - 1;
      Mid := -1;
    end;
    if Mid < 0 then
    begin
      Buf := '';
      SetLength(Buf, 4);
      SetLength(Buf, LandrixXmlEncodeUtf8(Cardinal(CPs[I]), PAnsiChar(Buf)));
      Result := Result + Buf;
    end
    else
    begin
      if Upper then
      begin
        Start := UpperCaseStarts[Mid];
        Stop := UpperCaseStarts[Mid + 1];
      end
      else
      begin
        Start := LowerCaseStarts[Mid];
        Stop := LowerCaseStarts[Mid + 1];
      end;
      Buf := '';
      SetLength(Buf, Stop - Start);
      for Key := Start to Stop - 1 do
        if Upper then
          Buf[Key - Start + 1] := AnsiChar(UpperCasePool[Key])
        else
          Buf[Key - Start + 1] := AnsiChar(LowerCasePool[Key]);
      Result := Result + Buf;
    end;
  end;
end;

{ Whether CodePoint is in one of the ranges from Lo to Hi (sorted); Index:
  which one }
function InRanges(CodePoint: Integer; const Lo, Hi: array of Integer; out Index: Integer): Boolean;
var
  First, Last: Integer;
begin
  Result := False;
  Index := -1;
  First := 0;
  Last := Integer(High(Lo));
  { both tables have the same length; FPC with range checks takes a table
    whose High is not used for an unused parameter }
  if High(Hi) <> Last then
    Exit;
  while First <= Last do
  begin
    Index := (First + Last) div 2;
    if CodePoint < Lo[Index] then
      Last := Index - 1
    else if CodePoint > Hi[Index] then
      First := Index + 1
    else
    begin
      Result := True;
      Exit;
    end;
  end;
end;

{ fn:lower-case of XPath 4.0: as Unicode maps it, a sigma at the end of a
  word to the final one (the condition Final_Sigma of the standard,
  section 3.13), which Saxon and the other profiles do not }
function LowerCase40(const S: TLandrixXmlUtf8): TLandrixXmlUtf8;
const
  Sigma = $3A3;
  FinalSigma = $3C2;
var
  CPs: TLandrixXmlCodePoints;
  I: Integer;

  { a cased letter is the next character from I in the direction Step that
    is not to be ignored; one that is both, such as U+0345, is ignored }
  function CasedBeside(I, Step: Integer): Boolean;
  var
    At: Integer;
  begin
    Inc(I, Step);
    while (I >= 0) and (I < Length(CPs)) and InRanges(CPs[I], CaseIgnorableLo, CaseIgnorableHi, At) do
      Inc(I, Step);
    Result := (I >= 0) and (I < Length(CPs)) and InRanges(CPs[I], CasedLo, CasedHi, At);
  end;

begin
  { a sigma is CE A3 in UTF-8 }
  I := 1;
  while (I < Length(S)) and ((Ord(S[I]) <> $CE) or (Ord(S[I + 1]) <> $A3)) do
    Inc(I);
  if I >= Length(S) then
  begin
    Result := MapCase(S, False);
    Exit;
  end;
  CPs := LandrixXmlUtf8ToCodePoints(S);
  { the final sigma is a cased letter too }
  for I := 0 to Integer(Length(CPs)) - 1 do
    if (CPs[I] = Sigma) and CasedBeside(I, -1) and not CasedBeside(I, 1) then
      CPs[I] := FinalSigma;
  Result := MapCase(LandrixXmlCodePointsToUtf8(CPs, 0, Integer(Length(CPs))), False);
end;

function LandrixXmlXPathFoldCase(const S: TLandrixXmlUtf8; Collation: TLandrixXmlXPathCollation): TLandrixXmlUtf8;
var
  I: Integer;
begin
  if Collation = xclUnicode then
  begin
    Result := LowerCase40(S);
    Exit;
  end;
  Result := S;
  if Collation = xclHtmlAscii then
    for I := 1 to Length(S) do
      if S[I] in ['a'..'z'] then
        Result[I] := AnsiChar(Ord(S[I]) - 32);
  if Collation = xclHtmlAsciiLower then
    for I := 1 to Length(S) do
      if S[I] in ['A'..'Z'] then
        Result[I] := AnsiChar(Ord(S[I]) + 32);
end;

{ First and Next, the place of a match in the folded form of S and the one
  after it (bytes, from 1), as places in S: a character of S the match
  has a part of belongs to it (F&O 4.0 section 5.2.5) }
procedure UnfoldRange(const S: TLandrixXmlUtf8; Coll: TLandrixXmlXPathCollation; var First, Next: Integer);
var
  At, After, Folded, FirstAt, FoldedFirst, FoldedNext: Integer;
begin
  { the other collations keep the lengths; so does a final sigma }
  if Coll <> xclUnicode then
    Exit;
  FoldedFirst := First;
  FoldedNext := Next;
  FirstAt := 0;
  At := 1;
  { the place of the character At in the folded form }
  Folded := 1;
  while (At <= Length(S)) and (Folded < FoldedNext) do
  begin
    After := At + 1;
    while (After <= Length(S)) and (Ord(S[After]) and $C0 = $80) do
      Inc(After);
    if Folded <= FoldedFirst then
      FirstAt := At;
    Inc(Folded, Length(MapCase(Copy(S, At, After - At), False)));
    At := After;
  end;
  First := FirstAt;
  Next := At;
end;

{ --- TLandrixXmlXPathResult ------------------------------------------------ }

{ xecInvalidArgument for an index that is none of Count (What: item,
  entry, member) }
procedure CheckResultIndex(Index, Count: Integer; const What: string);
begin
  if (Index < 0) or (Index >= Count) then
    raise ELandrixXmlError.CreateCode(xecInvalidArgument, 'XPath result: no ' + What + ' with the index ' +
      IntToStr(Index));
end;

procedure TLandrixXmlXPathResult.CheckIndex(Index: Integer);
begin
  CheckResultIndex(Index, FItems.Count, 'item');
end;

function TLandrixXmlXPathResult.GetCount: Integer;
begin
  Result := FItems.Count;
end;

function TLandrixXmlXPathResult.GetKind(Index: Integer): TLandrixXmlXPathItemKind;
begin
  CheckIndex(Index);
  Result := FItems.Items[Index].Kind;
end;

function TLandrixXmlXPathResult.GetNode(Index: Integer): Integer;
begin
  CheckIndex(Index);
  Result := FItems.Items[Index].Node;
end;

function TLandrixXmlXPathResult.TypeName(Index: Integer): string;
begin
  CheckIndex(Index);
  Result := KindName(FItems.Items[Index].Kind);
end;

{$I LandrixXmlXPathCast.inc}

{$I LandrixXmlXPathMath.inc}

function SingleAtomicType(Kind: TLandrixXmlXPathItemKind): TLandrixXmlXPathSequenceType; forward;

{$I LandrixXmlXPathMaps.inc}

{$I LandrixXmlXPathJson.inc}

{ The tree of Node in the numbering of TLandrixXmlXPathEvaluator.AddDocument
  and the number its nodes start from (the bases of the first Count trees
  ascend). A namespace node is in no tree: code that does not know them
  stops here. }
function TreeOfNumber(Main: TLandrixXmlXPathTree; const Trees: TLandrixXmlXPathTreeArray;
  const Bases: TLandrixXmlXPathIntArray; Count, Node: Integer; out Base: Integer): TLandrixXmlXPathTree;
var
  Lo, Hi, M: Integer;
begin
  Base := 0;
  Result := Main;
  if Node < Main.Count then
    Exit;
  if Node >= LandrixXmlXPathNamespaceBase then
    raise ELandrixXmlXPathError.CreateXPathAt(xecUnsupported, 'FOER0000', 'a namespace node is not supported here',
      0, 0);
  if Count = 0 then
    Exit;
  { the last tree whose base is at most Node }
  Lo := 0;
  Hi := Count - 1;
  while Lo < Hi do
  begin
    M := Lo + (Hi - Lo + 1) div 2;
    if Bases[M] <= Node then
      Lo := M
    else
      Hi := M - 1;
  end;
  Base := Bases[Lo];
  Result := Trees[Lo];
end;

{ The entry of the namespace node Node in Nodes }
function NamespaceIndex(const Nodes: TLandrixXmlXPathNamespaceNodes; Node: Integer): Integer;
begin
  Result := Node - LandrixXmlXPathNamespaceBase - Nodes.First;
  if (Result < 0) or (Result >= Nodes.Count) then
    raise ELandrixXmlError.CreateCode(xecInvalidOperation,
      'XPath: a namespace node of another evaluator or from before ClearCache');
end;

{ The order of the namespace nodes of one element (implementation-defined;
  as Saxon): by prefix in UTF-16 order, xml last }
function ComparePrefixes(const A, B: TLandrixXmlUtf8): Integer;
begin
  if A = B then
    Result := 0
  else if A = 'xml' then
    Result := 1
  else if B = 'xml' then
    Result := -1
  else
    Result := CompareUtf16Order(A, B);
end;

{ The namespaces in scope of the element I of Tree in this order }
procedure SortedNamespaces(Tree: TLandrixXmlXPathTree; I: Integer; out Prefixes, Uris: TLandrixXmlUtf8Array);
var
  J, K: Integer;
  P, U: TLandrixXmlUtf8;
begin
  Tree.InScopeNamespacesUtf8(I, Prefixes, Uris);
  for J := 1 to Integer(High(Prefixes)) do
  begin
    P := Prefixes[J];
    U := Uris[J];
    K := J;
    while (K > 0) and (ComparePrefixes(Prefixes[K - 1], P) > 0) do
    begin
      Prefixes[K] := Prefixes[K - 1];
      Uris[K] := Uris[K - 1];
      Dec(K);
    end;
    Prefixes[K] := P;
    Uris[K] := U;
  end;
end;

function TLandrixXmlXPathResult.NodeTree(Index: Integer; out LocalNode: Integer): TLandrixXmlXPathTree;
var
  Base: Integer;
begin
  LocalNode := -1;
  Result := nil;
  if (GetKind(Index) <> xikNode) or IsNamespaceNode(Index) then
    Exit;
  Result := TreeOfNumber(FTree, FDocTrees, FDocBases, FDocCount, FItems.Items[Index].Node, Base);
  LocalNode := FItems.Items[Index].Node - Base;
end;

function TLandrixXmlXPathResult.IsNamespaceNode(Index: Integer): Boolean;
begin
  CheckIndex(Index);
  Result := (FItems.Items[Index].Kind = xikNode) and (FItems.Items[Index].Node >= LandrixXmlXPathNamespaceBase);
end;

{ the entry of the item Index, a namespace node, in FNamespaces }
function TLandrixXmlXPathResult.NamespaceEntry(Index: Integer): Integer;
begin
  if not IsNamespaceNode(Index) then
    raise ELandrixXmlError.CreateCode(xecInvalidArgument, 'XPath result: the item ' + IntToStr(Index) +
      ' is no namespace node');
  Result := NamespaceIndex(FNamespaces, FItems.Items[Index].Node);
end;

function TLandrixXmlXPathResult.NamespacePrefixUtf8(Index: Integer): TLandrixXmlUtf8;
begin
  Result := FNamespaces.Prefixes[NamespaceEntry(Index)];
end;

function TLandrixXmlXPathResult.NamespaceUriUtf8(Index: Integer): TLandrixXmlUtf8;
begin
  Result := FNamespaces.Uris[NamespaceEntry(Index)];
end;

function TLandrixXmlXPathResult.NamespaceParent(Index: Integer; out LocalNode: Integer): TLandrixXmlXPathTree;
var
  Owner, Base: Integer;
begin
  LocalNode := -1;
  Result := nil;
  Owner := FNamespaces.Owners[NamespaceEntry(Index)];
  if Owner < 0 then
    Exit;
  Result := TreeOfNumber(FTree, FDocTrees, FDocBases, FDocCount, Owner, Base);
  LocalNode := Owner - Base;
end;

{ the item Index is a map, array or JNode (AKind) that can be read }
procedure TLandrixXmlXPathResult.CheckContainer(Index: Integer; AKind: TLandrixXmlXPathItemKind);
begin
  CheckIndex(Index);
  if FItems.Items[Index].Kind <> AKind then
    raise ELandrixXmlError.CreateCode(xecInvalidArgument, 'XPath result: the item ' + IntToStr(Index) + ' is ' +
      KindName(FItems.Items[Index].Kind) + ', not ' + KindName(AKind));
  CheckContainerOwner(FItems.Items[Index], FIdentity, FContextIdentity);
end;

{ S (of an entry or member) as a result of its own, for the caller }
function TLandrixXmlXPathResult.Part(const S: TLandrixXmlXPathSequence): TLandrixXmlXPathResult;
begin
  Result := TLandrixXmlXPathResult.Create;
  Result.FItems := S;
  Result.FTree := FTree;
  Result.FDocTrees := FDocTrees;
  Result.FDocBases := FDocBases;
  Result.FDocCount := FDocCount;
  Result.FNamespaces := FNamespaces;
  Result.FIdentity := FIdentity;
  Result.FContextIdentity := FContextIdentity;
  Result.FKeeper := FKeeper;
end;

{ FKeys[Index] and FValues[Index] are those of the map Index, which has
  the entry Entry }
procedure TLandrixXmlXPathResult.ReadEntries(Index, Entry: Integer);
var
  Keys: TLandrixXmlXPathItems;
  Values: TLandrixXmlXPathSequences;
begin
  CheckContainer(Index, xikMap);
  CheckResultIndex(Entry, ItemMap(FItems.Items[Index]).Count, 'map entry');
  if FKeys = nil then
  begin
    SetLength(FValues, FItems.Count);
    SetLength(FKeys, FItems.Count);
  end;
  if FKeys[Index] <> nil then
    Exit;
  ItemMap(FItems.Items[Index]).GetEntries(Keys, Values);
  FValues[Index] := Values;
  FKeys[Index] := Keys;
end;

function TLandrixXmlXPathResult.MapSize(Index: Integer): Integer;
begin
  CheckContainer(Index, xikMap);
  Result := ItemMap(FItems.Items[Index]).Count;
end;

function TLandrixXmlXPathResult.MapKey(Index, Entry: Integer): TLandrixXmlXPathResult;
begin
  ReadEntries(Index, Entry);
  Result := Part(SingleSeq(FKeys[Index][Entry]));
end;

function TLandrixXmlXPathResult.MapValue(Index, Entry: Integer): TLandrixXmlXPathResult;
begin
  ReadEntries(Index, Entry);
  Result := Part(FValues[Index][Entry]);
end;

function TLandrixXmlXPathResult.ArraySize(Index: Integer): Integer;
begin
  CheckContainer(Index, xikArray);
  Result := ItemArray(FItems.Items[Index]).Count;
end;

function TLandrixXmlXPathResult.ArrayMember(Index, Member: Integer): TLandrixXmlXPathResult;
begin
  CheckContainer(Index, xikArray);
  CheckResultIndex(Member, ItemArray(FItems.Items[Index]).Count, 'array member');
  Result := Part(ItemArray(FItems.Items[Index]).Get(Member));
end;

function TLandrixXmlXPathResult.JNodeKey(Index: Integer): TLandrixXmlXPathResult;
begin
  CheckContainer(Index, xikJNode);
  if ItemJNode(FItems.Items[Index]).FKey.Kind = xikNone then
    Result := Part(LandrixXmlXPathEmpty)
  else
    Result := Part(SingleSeq(ItemJNode(FItems.Items[Index]).FKey));
end;

function TLandrixXmlXPathResult.JNodeValue(Index: Integer): TLandrixXmlXPathResult;
begin
  CheckContainer(Index, xikJNode);
  Result := Part(ItemJNode(FItems.Items[Index]).Value);
end;

{ the string value of the JNode Index: that of its value }
function TLandrixXmlXPathResult.JNodeString(Index: Integer): TLandrixXmlUtf8;
var
  V: TLandrixXmlXPathResult;
  Item: TLandrixXmlXPathItem;
begin
  CheckContainer(Index, xikJNode);
  Item := FItems.Items[Index];
  { a JNode whose value is one JNode }
  while (Item.Kind = xikJNode) and (ItemJNode(Item).Value.Count = 1) do
    Item := ItemJNode(Item).Value.Items[0];
  Result := '';
  if Item.Kind = xikJNode then
  begin
    if ItemJNode(Item).Value.Count > 0 then
      FailJNodeString(ItemJNode(Item).Value.Count);
    Exit;
  end;
  V := Part(SingleSeq(Item));
  try
    Result := V.StringValueUtf8(0);
  finally
    V.Free;
  end;
end;

function TLandrixXmlXPathResult.StringValueUtf8(Index: Integer): TLandrixXmlUtf8;
var
  T: TLandrixXmlXPathTree;
  Local: Integer;
begin
  T := NodeTree(Index, Local);
  if T <> nil then
    Result := T.StringValueUtf8(Local)
  else if IsNamespaceNode(Index) then
    Result := NamespaceUriUtf8(Index)
  else if FItems.Items[Index].Kind = xikJNode then
    Result := JNodeString(Index)
  else
    Result := AtomicString(FItems.Items[Index]);
end;

function TLandrixXmlXPathResult.AsBoolean: Boolean;
begin
  Result := SequenceBoolean(FItems);
end;

{$IFDEF MSWINDOWS}
function GetModuleHandleA(ModuleName: PAnsiChar): Pointer; stdcall; external 'kernel32.dll';
{$ENDIF}

function LandrixXmlDefaultMaxStackBytes: Integer;
{$IFDEF MSWINDOWS}
var
  Base, Pe: PAnsiChar;
  Reserve: Int64;
begin
  Result := 0;
  Base := GetModuleHandleA(nil);
  if Base = nil then
    Exit;
  { the PE header of the program: SizeOfStackReserve at offset 72 of the
    optional header, 4 bytes in PE32, 8 in PE32+ }
  Pe := Base + PInteger(Base + $3C)^;
  if (Pe[0] <> 'P') or (Pe[1] <> 'E') then
    Exit;
  if PWord(Pe + 24)^ = $20B then
    Reserve := PInt64(Pe + 24 + 72)^
  else
    Reserve := PCardinal(Pe + 24 + 72)^;
  Reserve := Reserve div 4 * 3;
  if Reserve > MaxInt then
    Result := MaxInt
  else
    Result := Integer(Reserve);
end;
{$ELSE}
begin
  Result := 0;
end;
{$ENDIF}

{ --- TLandrixXmlXPathEvaluator ---------------------------------------------- }

{ Count nodes in trees are not more than there are numbers below those of
  the namespace nodes }
procedure CheckNodeCount(const Count: Int64);
begin
  if Count > LandrixXmlXPathNamespaceBase then
    raise ELandrixXmlError.CreateCode(xecLimit, 'XPath evaluator: too many nodes');
end;

constructor TLandrixXmlXPathEvaluator.Create(Tree: TLandrixXmlXPathTree);
begin
  inherited Create;
  if Tree = nil then
  begin
    FNoTree := TLandrixXmlXPathTree.Create;
    FTree := FNoTree;
  end
  else
  begin
    CheckNodeCount(Tree.Count);
    FTree := Tree;
  end;
  FMaxDepth := 500;
  FMaxStackBytes := LandrixXmlDefaultMaxStackBytes;
  FImplicitTimeZone := 0;
  FHasClock := False;
  FCurrentNode := -1;
  FRegexes := TObjectList.Create(True);
  FCaches := TObjectList.Create(True);
  FKeyIndexes := TObjectList.Create(True);
  { an entry of StepName never written has 0 }
  FNameSerial := 1;
  FBypass := -1;
  FLoopBody := -1;
  FIdentity := TInterfacedObject.Create;
  FContextIdentity := TInterfacedObject.Create;
  FDemandNode := -1;
end;

destructor TLandrixXmlXPathEvaluator.Destroy;
var
  I: Integer;
begin
  for I := 0 to High(FValueLists) do
    FValueLists[I].Free;
  if FSignatures <> nil then
    for I := 0 to FSignatures.Count - 1 do
      FSignatures.Objects[I].Free;
  FSignatures.Free;
  FSignatureContext.Free;
{$IFDEF LANDRIXXML_CHECK_SIGNATURES}
  if FCheckTypes <> nil then
    for I := 0 to FCheckTypes.Count - 1 do
      FCheckTypes.Objects[I].Free;
  FCheckTypes.Free;
  FCheckContext.Free;
{$ENDIF}
  FKeyIndexes.Free;
  FCaches.Free;
  FRegexes.Free;
  FOwnTrees.Free;
  FNoTree.Free;
  inherited Destroy;
end;

{ --- kept values of context-free subexpressions ------------------------- }

const
  { more expressions than that in one evaluator: start again }
  MaxCachedExpressions = 4096;

const
  ContextFunctions = [xfnString, xfnStringLength, xfnNormalizeSpace, xfnNumber, xfnName, xfnLocalName,
    xfnNamespaceUri, xfnRoot, xfnNodeName, xfnBaseUri, xfnHasChildren, xfnPath, xfnData, xfnNilled,
    xfnDocumentUri];
  { the built-ins that call function items (or make them from the static
    context): what they do is not known, as for a dynamic call }
  CallbackFunctions = [xfnForEach, xfnFilter, xfnFoldLeft, xfnFoldRight, xfnForEachPair, xfnSort,
    xfnFunctionLookup, xfnMapForEach, xfnArrayForEach, xfnArrayFilter, xfnArrayFoldLeft, xfnArrayFoldRight,
    xfnArrayForEachPair, xfnArraySort, xfnApply,
    { the option fallback }
    xfnParseJson, xfnJsonDoc, xfnJsonToXml];
  { the built-ins that use the static base URI }
  BaseFunctions = [xfnJsonToXml, xfnParseXml, xfnParseXmlFragment, xfnStaticBaseUri, xfnResolveUri,
    xfnDoc, xfnDocAvailable, xfnUnparsedText, xfnUnparsedTextLines, xfnUnparsedTextAvailable, xfnJsonDoc];

{ CallbackFunctions for those that XPath 4.0 adds: their ordinals are
  beyond the range of a set }
function CallsBack40(Id: TLandrixXmlXPathFunctionId): Boolean;
begin
  case Id of
    xfnIndexWhere .. xfnContainsSubsequence, xfnTransitiveClosure, xfnMapFilter, xfnMapBuild, xfnArrayBuild,
    xfnArrayIndexWhere, xfnGenerate .. xfnSortWith, xfnArraySortBy .. xfnArraySortWith: Result := True;
  else
    Result := False;
  end;
end;

{ Whether the node Index is a literal, true(), false() or a map made of
  them: no function item can come from it }
function PlainData(const Nodes: TLandrixXmlXPathAstNodes; Index: Integer): Boolean;
var
  I: Integer;
begin
  case Nodes[Index].Kind of
    xakString, xakInteger, xakDecimal, xakDouble:
      Result := True;
    xakFunction:
      Result := (Nodes[Index].Op = Ord(xfnTrue)) or (Nodes[Index].Op = Ord(xfnFalse));
    xakMapConstructor:
      begin
        Result := True;
        for I := 0 to Integer(High(Nodes[Index].Children)) do
          Result := Result and PlainData(Nodes, Nodes[Index].Children[I]);
      end;
  else
    Result := False;
  end;
end;

{ What the value of node Index depends on besides the tree and the global
  variables; Free receives the nodes that depend on nothing else but the
  root of the context's tree, Rooted those that depend on that root. A
  call that makes new nodes without being marked (a user function, a
  host function) is found when it is evaluated (see FVolatileEvents). }
function Dependencies(const Nodes: TLandrixXmlXPathAstNodes; Index, GlobalCount, FirstLocalSlot: Integer;
  var Free, Rooted: array of Boolean): TDependencies;
var
  I, First: Integer;
  Id: TLandrixXmlXPathFunctionId;
  Deps: TDependencies;

  { predicates and later steps have a focus (and a root) of their own }
  procedure Inner(Child: Integer);
  begin
    Deps := Deps + Dependencies(Nodes, Child, GlobalCount, FirstLocalSlot, Free, Rooted) * [xdOther, xdVolatile];
  end;

begin
  Deps := [];
  case Nodes[Index].Kind of
    xakContextItem, xakRoot:
      Deps := [xdFocus];
    xakStep:
      begin
        Deps := [xdFocus];
        { the names a node test in braces gives }
        if Nodes[Index].NodeTest = xptDynamic then
          Inner(Nodes[Index].Children[0]);
        for I := 0 to Integer(High(Nodes[Index].Predicates)) do
          Inner(Nodes[Index].Predicates[I]);
      end;
    xakSimpleMap, xakPipeline:
      begin
        { the operands after the first have the items as their focus }
        Deps := Dependencies(Nodes, Nodes[Index].Children[0], GlobalCount, FirstLocalSlot, Free, Rooted);
        for I := 1 to Integer(High(Nodes[Index].Children)) do
          Inner(Nodes[Index].Children[I]);
      end;
    xakPath:
      begin
        First := 0;
        if not Nodes[Index].RootStart then
        begin
          Deps := Dependencies(Nodes, Nodes[Index].Children[0], GlobalCount, FirstLocalSlot, Free, Rooted);
          First := 1;
        end
        else
          { "/" needs a node as context: the root of its tree }
          Deps := [xdRoot];
        for I := First to Integer(High(Nodes[Index].Children)) do
          Inner(Nodes[Index].Children[I]);
      end;
    xakFilter:
      begin
        Deps := Dependencies(Nodes, Nodes[Index].Children[0], GlobalCount, FirstLocalSlot, Free, Rooted);
        for I := 0 to Integer(High(Nodes[Index].Predicates)) do
          Inner(Nodes[Index].Predicates[I]);
      end;
    xakVariable:
      { global: a slot of the static context below GlobalCount; the slots
        from FirstLocalSlot on are those of for, some and every }
      if (Nodes[Index].Slot >= GlobalCount) or (Nodes[Index].Slot >= FirstLocalSlot) then
        Deps := [xdOther];
    xakInlineFunction:
      begin
        { making the item reads the captured variables; the body has no
          focus and variables of its own: its nodes are analysed for
          themselves, its dependencies are not the item's (a call of it
          that is volatile is found when it is evaluated, see
          FVolatileEvents) }
        for I := 0 to Integer(High(Nodes[Index].Children)) - 1 do
          Deps := Deps + Dependencies(Nodes, Nodes[Index].Children[I], GlobalCount, FirstLocalSlot, Free, Rooted);
        Dependencies(Nodes, Nodes[Index].Children[Integer(High(Nodes[Index].Children))], GlobalCount,
          FirstLocalSlot, Free, Rooted);
        { a body with user functions: the item depends on the evaluator }
        if xffVolatile in Nodes[Index].FunctionFlags then
          Include(Deps, xdOther);
      end;
  else
    for I := 0 to Integer(High(Nodes[Index].Children)) do
      Deps := Deps + Dependencies(Nodes, Nodes[Index].Children[I], GlobalCount, FirstLocalSlot, Free, Rooted);
    for I := 0 to Integer(High(Nodes[Index].Predicates)) do
      Inner(Nodes[Index].Predicates[I]);
    { a new node each time }
    if Nodes[Index].Kind = xakConstructor then
      Include(Deps, xdVolatile);
    { a user function the caller implements may read more; a built-in
      call is xffVolatile if it is nondeterministic (the parser marks it) }
    if Nodes[Index].Kind = xakFunction then
    begin
      if (Nodes[Index].Op < 0) and (xffFocus in Nodes[Index].FunctionFlags) then
        Include(Deps, xdFocus);
      { xffStable: the same value at every call while the expression is
        evaluated, as a local variable or the built-in current() }
      if xffVolatile in Nodes[Index].FunctionFlags then
        if xffStable in Nodes[Index].FunctionFlags then
          Include(Deps, xdOther)
        else
          Include(Deps, xdVolatile);
    end;
    if (Nodes[Index].Kind = xakFunction) and (Nodes[Index].Op >= 0) then
    begin
      Id := TLandrixXmlXPathFunctionId(Nodes[Index].Op);
      { lang(), id(), idref() and element-with-id() with one argument
        read the context node }
      if (Id = xfnPosition) or (Id = xfnLast) or ((Id in ContextFunctions) and (Length(Nodes[Index].Children) = 0)) or
        ((Id in [xfnLang, xfnId, xfnIdref, xfnElementWithId]) and (Length(Nodes[Index].Children) = 1)) then
        Include(Deps, xdFocus)
      else if Id = xfnCurrent then
        Include(Deps, xdOther);
      if (Id in CallbackFunctions) or CallsBack40(Id) then
        Include(Deps, xdVolatile);
      { those that take a function in XPath 4.0 only, where the argument
        is an xakCoerce; not one that is a string or a map of literals }
      if Id in [xfnReplace, xfnDeepEqual, xfnMapMerge] then
      begin
        I := 1;
        if Id <> xfnMapMerge then
          I := 2;
        if (Length(Nodes[Index].Children) > I) and (Nodes[Nodes[Index].Children[I]].Kind = xakCoerce) and
          not PlainData(Nodes, Nodes[Nodes[Index].Children[I]].Children[0]) then
          Include(Deps, xdVolatile);
      end;
      { function-lookup takes the focus for a focus-dependent function }
      if Id = xfnFunctionLookup then
        Include(Deps, xdFocus);
    end;
    { a function item: a reference takes the focus if the function
      depends on it; one of a user function depends on the evaluator and
      is never kept; what a dynamic call does is not known }
    if Nodes[Index].Kind = xakFunctionRef then
    begin
      if xffFocus in Nodes[Index].FunctionFlags then
        Include(Deps, xdFocus);
      if Nodes[Index].Op < 0 then
        Include(Deps, xdOther);
      if (Nodes[Index].Op < 0) and (xffVolatile in Nodes[Index].FunctionFlags) then
        Include(Deps, xdVolatile);
    end;
    if Nodes[Index].Kind = xakDynamicCall then
      Include(Deps, xdVolatile);
  end;
  Free[Index] := Deps - [xdRoot] = [];
  Rooted[Index] := xdRoot in Deps;
  Result := Deps;
end;

{ True if the predicate Index may depend on the position: it may be a
  number, or it calls position() or last(). }
function MayBePositional(const Nodes: TLandrixXmlXPathAstNodes; Index: Integer): Boolean;
const
  NotNumeric = [xfnNot, xfnTrue, xfnFalse, xfnBoolean, xfnExists, xfnEmpty, xfnContains, xfnStartsWith,
    xfnEndsWith, xfnMatches, xfnString, xfnNormalizeSpace, xfnConcat, xfnUpperCase, xfnLowerCase, xfnName,
    xfnLocalName, xfnContainsToken, xfnHasChildren, xfnPath, xfnInnermost, xfnOutermost, xfnAnalyzeString,
    xfnParseXml, xfnParseXmlFragment, xfnSerialize, xfnUnparsedText, xfnUnparsedTextLines,
    xfnUnparsedTextAvailable, xfnJsonToXml, xfnXmlToJson];

  function UsesPosition(I: Integer): Boolean;
  var
    J: Integer;
  begin
    { a call, or a reference (position#0 takes the position); the
      function function-lookup finds may be position#0 or last#0 }
    Result := (Nodes[I].Kind in [xakFunction, xakFunctionRef]) and ((Nodes[I].Op >= 0) and
      (TLandrixXmlXPathFunctionId(Nodes[I].Op) in [xfnPosition, xfnLast, xfnFunctionLookup]) or
      (Nodes[I].Op < 0) and (xffFocus in Nodes[I].FunctionFlags));
    { the body of an inline function has no focus }
    if Nodes[I].Kind = xakInlineFunction then
      Exit;
    J := 0;
    while not Result and (J < Length(Nodes[I].Children)) do
    begin
      Result := UsesPosition(Nodes[I].Children[J]);
      Inc(J);
    end;
    J := 0;
    while not Result and (J < Length(Nodes[I].Predicates)) do
    begin
      Result := UsesPosition(Nodes[I].Predicates[J]);
      Inc(J);
    end;
  end;

begin
  case Nodes[Index].Kind of
    xakGeneralCompare, xakValueCompare, xakAnd, xakOr, xakString, xakCastable, xakUnion, xakSome, xakEvery,
    xakStep, xakIntersectExcept, xakNodeCompare, xakInstanceOf:
      Result := False;
    xakTreat:
      Result := MayBePositional(Nodes, Nodes[Index].Children[0]);
    xakPath:
      Result := Nodes[Nodes[Index].Children[Integer(High(Nodes[Index].Children))]].Kind <> xakStep;
    xakFunction:
      Result := (Nodes[Index].Op < 0) or not (TLandrixXmlXPathFunctionId(Nodes[Index].Op) in NotNumeric);
  else
    Result := True;
  end;
  if not Result then
    Result := UsesPosition(Index);
end;

{ Marks the outermost free nodes that are worth keeping. }
procedure MarkOutermost(const Nodes: TLandrixXmlXPathAstNodes; Index: Integer; ParentFree: Boolean;
  const Free: array of Boolean; var Flags: array of Boolean);
var
  I: Integer;
begin
  Flags[Index] := Free[Index] and not ParentFree and not (Nodes[Index].Kind in [xakEmpty, xakString, xakInteger,
    xakDecimal, xakDouble, xakVariable, xakFunctionRef]);
  for I := 0 to Integer(High(Nodes[Index].Children)) do
    { the body of an inline function is evaluated apart from it }
    if (Nodes[Index].Kind = xakInlineFunction) and (I = Integer(High(Nodes[Index].Children))) then
      MarkOutermost(Nodes, Nodes[Index].Children[I], False, Free, Flags)
    else
      MarkOutermost(Nodes, Nodes[Index].Children[I], Free[Index], Free, Flags);
  for I := 0 to Integer(High(Nodes[Index].Predicates)) do
    MarkOutermost(Nodes, Nodes[Index].Predicates[I], Free[Index], Free, Flags);
end;

{ A step "name[@attribute = value][...]" on the child axis whose value
  depends neither on the focus nor on the root of its tree (a string
  literal, a variable, a path from document()): Attribute and Value
  receive the attribute step and the value, otherwise -1. A number
  literal compares as a number: never indexed. }
procedure FindKey(const Nodes: TLandrixXmlXPathAstNodes; Index, GlobalCount, FirstLocalSlot: Integer;
  var Free, Rooted: array of Boolean; out Attribute, Value: Integer);
var
  P, Side, A, B: Integer;
begin
  Attribute := -1;
  Value := -1;
  if (Nodes[Index].Kind <> xakStep) or (Nodes[Index].Axis <> xaxChild) or (Nodes[Index].NodeTest <> xptName) or
    (Length(Nodes[Index].Predicates) = 0) then
    Exit;
  P := Nodes[Index].Predicates[0];
  if (Nodes[P].Kind <> xakGeneralCompare) or (TLandrixXmlXPathCompare(Nodes[P].Op) <> xpcEq) or
    (Length(Nodes[P].Children) <> 2) then
    Exit;
  for Side := 0 to 1 do
  begin
    A := Nodes[P].Children[Side];
    B := Nodes[P].Children[1 - Side];
    if (Nodes[A].Kind = xakStep) and (Nodes[A].Axis = xaxAttribute) and (Nodes[A].NodeTest = xptName) and
      (Length(Nodes[A].Predicates) = 0) and not (Nodes[B].Kind in [xakInteger, xakDecimal, xakDouble]) and
      (Dependencies(Nodes, B, GlobalCount, FirstLocalSlot, Free, Rooted) * [xdFocus, xdRoot, xdVolatile] = []) then
    begin
      Attribute := A;
      Value := B;
      Exit;
    end;
  end;
end;

{ True if the node is name() or local-name() of the context item, without
  an argument or with "." }
function IsNameCall(const Nodes: TLandrixXmlXPathAstNodes; Index: Integer): Boolean;
begin
  Result := (Nodes[Index].Kind = xakFunction) and (Nodes[Index].Op >= 0) and
    (TLandrixXmlXPathFunctionId(Nodes[Index].Op) in [xfnName, xfnLocalName]) and
    ((Length(Nodes[Index].Children) = 0) or
    (Length(Nodes[Index].Children) = 1) and (Nodes[Nodes[Index].Children[0]].Kind = xakContextItem));
end;

{ A general comparison "@attribute op value" or "name() op value" (either
  order, also local-name()) whose value depends neither on the focus nor
  on the root of its tree: Attribute and Value receive the attribute step
  (the call) and the value, otherwise -1. }
procedure FindAttributeCompare(const Nodes: TLandrixXmlXPathAstNodes; Index, GlobalCount, FirstLocalSlot: Integer;
  var Free, Rooted: array of Boolean; out Attribute, Value: Integer);
var
  Side, A, B: Integer;
begin
  Attribute := -1;
  Value := -1;
  if (Nodes[Index].Kind <> xakGeneralCompare) or (Length(Nodes[Index].Children) <> 2) then
    Exit;
  for Side := 0 to 1 do
  begin
    A := Nodes[Index].Children[Side];
    B := Nodes[Index].Children[1 - Side];
    if ((Nodes[A].Kind = xakStep) and (Nodes[A].Axis = xaxAttribute) and (Nodes[A].NodeTest = xptName) and
      (Length(Nodes[A].Predicates) = 0) or IsNameCall(Nodes, A)) and
      (Dependencies(Nodes, B, GlobalCount, FirstLocalSlot, Free, Rooted) * [xdFocus, xdRoot, xdVolatile] = []) then
    begin
      Attribute := A;
      Value := B;
      Exit;
    end;
  end;
end;

function TLandrixXmlXPathEvaluator.FindCache(Expr: TLandrixXmlXPathCode): TObject;
var
  H, Mask, I, J, Count: Integer;
  C: TExpressionCache;
  Free, KeyFree, KeyRooted: array of Boolean;
begin
  Result := nil;
  Free := nil;
  KeyFree := nil;
  KeyRooted := nil;
  { the call of a function item (a trampoline, made anew for a large
    arity) has nothing worth keeping: no entry that could crowd out
    those of the expressions }
  if (Expr = nil) or (Expr.NodeCount = 0) or Expr.IsCall then
    Exit;
  if Length(FCacheTable) = 0 then
    SetLength(FCacheTable, 64);
  Mask := Integer(Length(FCacheTable)) - 1;
  H := Integer(Expr.Serial and Mask);
  while FCacheTable[H] <> nil do
  begin
    C := TExpressionCache(FCacheTable[H]);
    if (C.Expression = Expr) and (C.Serial = Expr.Serial) then
    begin
      Result := C;
      Exit;
    end;
    H := (H + 1) and Mask;
  end;
  if FCaches.Count >= MaxCachedExpressions then
  begin
    { inside an evaluation an entry may be in use: no new one }
    if FNesting > 1 then
      Exit;
    FCaches.Clear;
    FCacheTable := nil;
    SetLength(FCacheTable, 64);
    Mask := 63;
    H := Integer(Expr.Serial and Mask);
  end;
  C := TExpressionCache.Create;
  FCaches.Add(C);
  C.Expression := Expr;
  C.Serial := Expr.Serial;
  Count := Expr.NodeCount;
  SetLength(Free, Count);
  SetLength(C.Flags, Count);
  SetLength(C.RootOnly, Count);
  SetLength(C.Have, Count);
  SetLength(C.Values, Count);
  for I := 0 to Count - 1 do
  begin
    Free[I] := False;
    C.Flags[I] := False;
    C.Have[I] := False;
    C.RootOnly[I] := False;
  end;
  Dependencies(Expr.NodeArray, Expr.Root, FGlobalCount, Expr.FirstLocalSlot, Free, C.RootOnly);
  MarkOutermost(Expr.NodeArray, Expr.Root, False, Free, C.Flags);
  SetLength(C.Fuse, Count);
  for I := 0 to Count - 1 do
  begin
    C.Fuse[I] := (Expr.NodeArray[I].Kind = xakStep) and (Expr.NodeArray[I].Axis = xaxChild);
    J := 0;
    while C.Fuse[I] and (J < Length(Expr.NodeArray[I].Predicates)) do
    begin
      C.Fuse[I] := not MayBePositional(Expr.NodeArray, Expr.NodeArray[I].Predicates[J]);
      Inc(J);
    end;
  end;
  { Free and C.Flags are set; the key search only needs scratch arrays }
  SetLength(C.KeyAttribute, Count);
  SetLength(C.KeyValue, Count);
  SetLength(KeyFree, Count);
  SetLength(KeyRooted, Count);
  for I := 0 to Count - 1 do
  begin
    FindKey(Expr.NodeArray, I, FGlobalCount, Expr.FirstLocalSlot, KeyFree, KeyRooted, C.KeyAttribute[I],
      C.KeyValue[I]);
    { the index knows equal strings only }
    if Expr.Collation <> xclCodepoint then
      C.KeyAttribute[I] := -1;
  end;
  { new arrays: no tree, so no name is kept yet }
  SetLength(C.NameTree, Count);
  SetLength(C.NameSerial, Count);
  SetLength(C.NameId, Count);
  SetLength(C.CompareAttribute, Count);
  SetLength(C.CompareValue, Count);
  for I := 0 to Count - 1 do
    FindAttributeCompare(Expr.NodeArray, I, FGlobalCount, Expr.FirstLocalSlot, KeyFree, KeyRooted,
      C.CompareAttribute[I], C.CompareValue[I]);
  SetLength(C.LoopFree, Count);
  SetLength(C.FocusOnly, Count);
  for I := 0 to Count - 1 do
  begin
    C.LoopFree[I] := 0;
    C.FocusOnly[I] := 0;
  end;
  for I := 0 to Count - 1 do
    if (Expr.NodeArray[I].Kind in [xakSome, xakEvery]) and (Length(Expr.NodeArray[I].Children) > 0) then
    begin
      J := Expr.NodeArray[I].Children[Integer(High(Expr.NodeArray[I].Children))];
      if (Expr.NodeArray[J].Kind in [xakAnd, xakOr]) and (Length(Expr.NodeArray[J].Children) = 2) then
      begin
        if Dependencies(Expr.NodeArray, Expr.NodeArray[J].Children[0], FGlobalCount, Expr.FirstLocalSlot, KeyFree,
          KeyRooted) * [xdOther, xdVolatile] = [] then
          C.LoopFree[J] := 1;
        if Dependencies(Expr.NodeArray, Expr.NodeArray[J].Children[1], FGlobalCount, Expr.FirstLocalSlot, KeyFree,
          KeyRooted) * [xdOther, xdVolatile] = [] then
          C.LoopFree[J] := C.LoopFree[J] or 2;
      end;
    end;
  FCacheTable[H] := C;
  Result := C;
  { at most half full; the entries of a freed expression stay (an
    expression at the same address has another serial) }
  if 2 * FCaches.Count > Length(FCacheTable) then
  begin
    Count := 2 * Integer(Length(FCacheTable));
    FCacheTable := nil;
    SetLength(FCacheTable, Count);
    Mask := Count - 1;
    for I := 0 to Integer(FCaches.Count) - 1 do
    begin
      H := Integer(TExpressionCache(FCaches[I]).Serial and Mask);
      while FCacheTable[H] <> nil do
        H := (H + 1) and Mask;
      FCacheTable[H] := FCaches[I];
    end;
  end;
end;

procedure TLandrixXmlXPathEvaluator.DropCachedValues;
var
  I, J: Integer;
  C: TExpressionCache;
begin
  DropKeptNodes;
  for I := 0 to High(FValueLists) do
    FreeAndNil(FValueLists[I]);
  for I := 0 to High(FGrown) do
    FGrown[I] := LandrixXmlXPathEmpty;
  for I := 0 to Integer(FCaches.Count) - 1 do
  begin
    C := TExpressionCache(FCaches[I]);
    for J := 0 to Integer(Length(C.Have)) - 1 do
      if C.Have[J] then
      begin
        C.Have[J] := False;
        C.Values[J] := LandrixXmlXPathEmpty;
      end;
  end;
end;

procedure TLandrixXmlXPathEvaluator.ClearCache;
begin
  DropCachedValues;
  { the evaluator's tree may have another size now }
  ComputeBases;
  FContextIdentity := TInterfacedObject.Create;
end;

{ The kept values and the evaluated variables depend on the dynamic
  context: forget them (variables bound lazily are evaluated again). }
procedure TLandrixXmlXPathEvaluator.ResetDynamicContext;
begin
  FContextIdentity := TInterfacedObject.Create;
  ForgetValues;
end;

{ The kept values and the evaluated variables are forgotten (variables
  bound lazily are evaluated again); the dynamic context stays. }
procedure TLandrixXmlXPathEvaluator.ForgetValues;
var
  I, J: Integer;
begin
  DropCachedValues;
  for I := 0 to Integer(Length(FGlobals)) - 1 do
    if (FGlobals[I].Expression <> nil) and (FGlobals[I].State in [xssValue, xssError]) then
    begin
      FGlobals[I].State := xssLazy;
      FGlobals[I].Value := LandrixXmlXPathEmpty;
    end;
  for I := 0 to Integer(Length(FFrame)) - 1 do
    if (FFrame[I].Expression <> nil) and (FFrame[I].State in [xssValue, xssError]) then
    begin
      FFrame[I].State := xssLazy;
      FFrame[I].Value := LandrixXmlXPathEmpty;
    end;
  { and those of the frames below it (PushFrame) }
  for J := 0 to FFrameTop - 1 do
    for I := 0 to Integer(Length(FFrameStack[J])) - 1 do
      if (FFrameStack[J][I].Expression <> nil) and (FFrameStack[J][I].State in [xssValue, xssError]) then
      begin
        FFrameStack[J][I].State := xssLazy;
        FFrameStack[J][I].Value := LandrixXmlXPathEmpty;
      end;
end;

procedure TLandrixXmlXPathEvaluator.SetImplicitTimeZone(Value: Integer);
begin
  if (Value < -840) or (Value > 840) then
    raise ELandrixXmlError.CreateCode(xecInvalidArgument, 'ImplicitTimeZone must be between -840 and 840 minutes');
  if Value = FImplicitTimeZone then
    Exit;
  FImplicitTimeZone := Value;
  ResetDynamicContext;
end;

procedure TLandrixXmlXPathEvaluator.SetCurrentDateTime(const Value: TLandrixXmlXsdDateTime);
begin
  if (Value.Year = 0) or (Value.Year = Low(Integer)) or (Value.Month < 1) or (Value.Month > 12) or
    (Value.Day < 1) or (Value.Day > DaysInMonth(Value.Year, Value.Month)) or (Value.Hour < 0) or
    (Value.Hour > 23) or (Value.Minute < 0) or (Value.Minute > 59) or (LandrixXmlDecimalSign(Value.Second) < 0) or
    (LandrixXmlDecimalCompare(Value.Second, LandrixXmlDecimalFromInt64(60)) >= 0) or
    Value.HasTimeZone and ((Value.TimeZone < -840) or (Value.TimeZone > 840)) then
    raise ELandrixXmlError.CreateCode(xecInvalidArgument, 'CurrentDateTime: not a valid date and time');
  FClock := Value;
  FHasClock := True;
  ResetDynamicContext;
end;

procedure TLandrixXmlXPathEvaluator.ClearCurrentDateTime;
begin
  FHasClock := False;
  ResetDynamicContext;
end;

function TLandrixXmlXPathEvaluator.GetCurrentDateTime: TLandrixXmlXsdDateTime;
begin
  Result := ItemDateTime(ClockItem(xikDateTime));
end;

{ current-dateTime() and the others: the set value or the clock, in the
  implicit time zone }
function TLandrixXmlXPathEvaluator.ClockItem(Kind: TLandrixXmlXPathItemKind): TLandrixXmlXPathItem;
var
  T: TDateTime;
  Y, Mo, D, H, Mi, S, Ms: Word;
begin
  if not FHasClock then
  begin
    T := Now;
    DecodeDate(T, Y, Mo, D);
    DecodeTime(T, H, Mi, S, Ms);
    FClock.Year := Y;
    FClock.Month := Mo;
    FClock.Day := D;
    FClock.Hour := H;
    FClock.Minute := Mi;
    FClock.Second := LandrixXmlDecimalAdd(LandrixXmlDecimalFromInt64(S),
      LandrixXmlDecimalMultiplyPow10(LandrixXmlDecimalFromInt64(Ms), -3));
    FClock.HasTimeZone := False;
    FClock.TimeZone := 0;
    FHasClock := True;
  end;
  Result := AdjustToTimeZone(DateItem(xikDateTime, FClock, DateText(FClock, xikDateTime)), True, FImplicitTimeZone, Xp20);
  if Kind <> xikDateTime then
    Result := CastDateKind(Result, Kind);
end;

{ Appends Tree after the trees added so far, with the next free node
  numbers. }
procedure TLandrixXmlXPathEvaluator.AppendTree(const Uri: TLandrixXmlUtf8; Tree: TLandrixXmlXPathTree;
  Named: Boolean);
var
  Next: Int64;
  N: Integer;
begin
  if (Tree = nil) or (Tree = FTree) then
    raise ELandrixXmlError.CreateCode(xecInvalidArgument, 'XPath evaluator: another tree is needed');
  if FDocCount = 0 then
    Next := FTree.Count
  else
    Next := FDocEnd;
  CheckNodeCount(Next + Tree.Count);
  if FDocCount = Length(FDocTrees) then
  begin
    { every tree has a node: at most MaxInt trees }
    if FDocCount > (MaxInt - 4) div 2 then
      N := MaxInt
    else
      N := 2 * FDocCount + 4;
    SetLength(FDocUris, N);
    SetLength(FDocTrees, N);
    SetLength(FDocBases, N);
    SetLength(FDocNamed, N);
  end;
  FDocUris[FDocCount] := Uri;
  FDocTrees[FDocCount] := Tree;
  FDocBases[FDocCount] := Integer(Next);
  FDocNamed[FDocCount] := Named;
  FDocEnd := Next + Tree.Count;
  Inc(FDocCount);
  VolatileEvent;
end;

{ A tree numbered, a namespace node without a parent made or a volatile
  function called (see FVolatileEvents) }
procedure TLandrixXmlXPathEvaluator.VolatileEvent;
begin
  Inc(FVolatileEvents);
  Inc(FUnstableEvents);
end;

procedure TLandrixXmlXPathEvaluator.AddDocument(const Uri: TLandrixXmlUtf8; Tree: TLandrixXmlXPathTree);
begin
  if (Tree <> nil) and (Tree.Kind[0] <> xnkDocument) then
    raise ELandrixXmlError.CreateCode(xecInvalidArgument, 'AddDocument: the tree has no document node');
  AppendTree(Uri, Tree, True);
  { kept values and evaluated lazy variables may have read the documents
    (doc-available, doc) }
  ResetDynamicContext;
end;

function TLandrixXmlXPathEvaluator.AddTree(Tree: TLandrixXmlXPathTree;
  const DocumentUri: TLandrixXmlUtf8 = ''): Integer;
begin
  AppendTree(DocumentUri, Tree, False);
  Result := FDocBases[FDocCount - 1];
end;

{ The node numbers: the evaluator's tree, then the added trees in turn
  (again after ClearCache: the evaluator's tree may have another size). }
procedure TLandrixXmlXPathEvaluator.ComputeBases;
var
  K: Integer;
  Next, Old, OldNext: Int64;
begin
  { the node numbers change: the indexes hold them }
  DropKeyIndexes;
  { the evaluator's tree may have been loaded anew }
  Inc(FNameSerial);
  { the parents of the namespace nodes: these get other numbers from now
    on, so that a number from before is found out (NamespaceIndex); the
    arrays may be those of a result }
  Next := Int64(FNamespaces.First) + FNamespaces.Count;
  if Next > MaxNamespaceNodes div 2 then
    Next := 0;
  FNamespaces.First := Integer(Next);
  FNamespaces.Count := 0;
  FNamespaces.Owners := nil;
  FNamespaces.Prefixes := nil;
  FNamespaces.Uris := nil;
  FNamespaceSlots := nil;
  Next := FTree.Count;
  CheckNodeCount(Next);
  for K := 0 to FDocCount - 1 do
  begin
    { a released tree keeps as many numbers as it had }
    Old := FDocBases[K];
    OldNext := FDocEnd;
    if K < FDocCount - 1 then
      OldNext := FDocBases[K + 1];
    if FDocTrees[K] <> nil then
      OldNext := Old + FDocTrees[K].Count;
    CheckNodeCount(Next + (OldNext - Old));
    FDocBases[K] := Integer(Next);
    Next := Next + (OldNext - Old);
  end;
  FDocEnd := Next;
end;

procedure TLandrixXmlXPathEvaluator.ReleaseTree(Node0: Integer);
var
  K: Integer;
begin
  K := TreeNumber(Node0) - 1;
  if (K < 0) or (FDocBases[K] <> Node0) then
    raise ELandrixXmlError.CreateCode(xecInvalidArgument, 'ReleaseTree: not the first node of an added tree');
  FDocTrees[K] := nil;
end;

{ S is kept outside the expression being evaluated (see HeldNodes) }
procedure TLandrixXmlXPathEvaluator.NoteHeld(const S: TLandrixXmlXPathSequence);
var
  I: Integer;
begin
  for I := 0 to S.Count - 1 do
    if S.Items[I].Kind in LandrixXmlXPathNonAtomicKinds then
    begin
      Inc(FHeldNodes);
      Exit;
    end;
end;

function TLandrixXmlXPathEvaluator.TreeOf(Node: Integer; out Base: Integer): TLandrixXmlXPathTree;
begin
  Result := TreeOfNumber(FTree, FDocTrees, FDocBases, FDocCount, Node, Base);
  if Result = nil then
    raise ELandrixXmlError.CreateCode(xecInvalidOperation, 'XPath evaluator: a node of a released tree');
end;

{ A new entry of FNamespaces, its node number }
function TLandrixXmlXPathEvaluator.NewNamespaceNode(Owner: Integer; const Prefix, Uri: TLandrixXmlUtf8): Integer;
var
  K, N: Integer;
begin
  K := FNamespaces.Count;
  if K >= MaxNamespaceNodes - FNamespaces.First then
    raise ELandrixXmlError.CreateCode(xecLimit, 'XPath evaluator: too many namespace nodes');
  if K = Length(FNamespaces.Owners) then
  begin
    N := MaxNamespaceNodes;
    if K < MaxNamespaceNodes div 2 - 8 then
      N := 2 * K + 16;
    SetLength(FNamespaces.Owners, N);
    SetLength(FNamespaces.Prefixes, N);
    SetLength(FNamespaces.Uris, N);
  end;
  FNamespaces.Owners[K] := Owner;
  FNamespaces.Prefixes[K] := Prefix;
  FNamespaces.Uris[K] := Uri;
  Inc(FNamespaces.Count);
  Result := LandrixXmlXPathNamespaceBase + FNamespaces.First + K;
end;

{ The number of the namespace node of the element Owner with the prefix
  Prefix and the URI Uri: always the same one (node identity) }
function TLandrixXmlXPathEvaluator.NamespaceNumber(Owner: Integer; const Prefix, Uri: TLandrixXmlUtf8): Integer;
var
  Slot, Mask, K, I: Integer;

  function FirstSlot(AOwner: Integer; const APrefix: TLandrixXmlUtf8): Integer;
  begin
    Result := Integer(LandrixXmlHashFinish(LandrixXmlHashBytes(PAnsiChar(APrefix), Length(APrefix),
      LandrixXmlHashSalt xor Cardinal(AOwner))) and Cardinal(Mask));
  end;

begin
  if FNamespaceSlots = nil then
    SetLength(FNamespaceSlots, 64);
  Mask := Integer(Length(FNamespaceSlots)) - 1;
  Slot := FirstSlot(Owner, Prefix);
  while FNamespaceSlots[Slot] > 0 do
  begin
    K := FNamespaceSlots[Slot] - 1;
    if (FNamespaces.Owners[K] = Owner) and (FNamespaces.Prefixes[K] = Prefix) then
    begin
      Result := LandrixXmlXPathNamespaceBase + FNamespaces.First + K;
      Exit;
    end;
    Slot := (Slot + 1) and Mask;
  end;
  Result := NewNamespaceNode(Owner, Prefix, Uri);
  FNamespaceSlots[Slot] := FNamespaces.Count;
  if (FNamespaces.Count <= Length(FNamespaceSlots) div 2) or (Length(FNamespaceSlots) > MaxNamespaceNodes) then
    Exit;
  Mask := 2 * Mask + 1;
  FNamespaceSlots := nil;
  SetLength(FNamespaceSlots, Mask + 1);
  for I := 0 to FNamespaces.Count - 1 do
    if FNamespaces.Owners[I] >= 0 then
    begin
      Slot := FirstSlot(FNamespaces.Owners[I], FNamespaces.Prefixes[I]);
      while FNamespaceSlots[Slot] > 0 do
        Slot := (Slot + 1) and Mask;
      FNamespaceSlots[Slot] := I + 1;
    end;
end;

function TLandrixXmlXPathEvaluator.IsNamespaceNode(Node: Integer): Boolean;
begin
  Result := Node >= LandrixXmlXPathNamespaceBase;
  { raises for a number from before ClearCache }
  if Result then
    NamespaceIndex(FNamespaces, Node);
end;

function TLandrixXmlXPathEvaluator.NamespaceParent(Node: Integer): Integer;
begin
  Result := FNamespaces.Owners[NamespaceIndex(FNamespaces, Node)];
end;

function TLandrixXmlXPathEvaluator.NamespacePrefix(Node: Integer): TLandrixXmlUtf8;
begin
  Result := FNamespaces.Prefixes[NamespaceIndex(FNamespaces, Node)];
end;

function TLandrixXmlXPathEvaluator.NamespaceUri(Node: Integer): TLandrixXmlUtf8;
begin
  Result := FNamespaces.Uris[NamespaceIndex(FNamespaces, Node)];
end;

function TLandrixXmlXPathEvaluator.NamespacePosition(Node: Integer): Integer;
var
  Owner, Base: Integer;
  Prefixes, Uris: TLandrixXmlUtf8Array;
  T: TLandrixXmlXPathTree;
begin
  Result := -1;
  Owner := NamespaceParent(Node);
  if Owner < 0 then
    Exit;
  T := TreeOf(Owner, Base);
  SortedNamespaces(T, Owner - Base, Prefixes, Uris);
  Result := 0;
  while Prefixes[Result] <> NamespacePrefix(Node) do
    Inc(Result);
end;

function TLandrixXmlXPathEvaluator.NamespaceNodes(Element: Integer): TLandrixXmlXPathSequence;
var
  T: TLandrixXmlXPathTree;
  Base, I: Integer;
  Prefixes, Uris: TLandrixXmlUtf8Array;
begin
  Result := LandrixXmlXPathEmpty;
  if IsNamespaceNode(Element) then
    Exit;
  T := TreeOf(Element, Base);
  if T.Kind[Element - Base] <> xnkElement then
    Exit;
  SortedNamespaces(T, Element - Base, Prefixes, Uris);
  for I := 0 to Integer(High(Prefixes)) do
    AppendNode(Result, NamespaceNumber(Element, Prefixes[I], Uris[I]));
end;

function TLandrixXmlXPathEvaluator.AddNamespaceNode(const Prefix, Uri: TLandrixXmlUtf8): Integer;
begin
  { no value kept for a loop may hold it }
  VolatileEvent;
  Result := NewNamespaceNode(-1, Prefix, Uri);
end;

{ The number that says where Node is among the numbers of the trees: a
  namespace node is at its parent, one without a parent after all trees }
function TLandrixXmlXPathEvaluator.NodePlace(Node: Integer): Integer;
begin
  Result := Node;
  if Node >= LandrixXmlXPathNamespaceBase then
  begin
    Result := NamespaceParent(Node);
    if Result < 0 then
      Result := Node;
  end;
end;

{ The namespace nodes of an element are directly after it, before its
  attributes }
function TLandrixXmlXPathEvaluator.CompareNodes(A, B: Integer): Integer;
var
  P, Q: Integer;
begin
  P := NodePlace(A);
  Q := NodePlace(B);
  if A = B then
    Result := 0
  else if P < Q then
    Result := -1
  else if P > Q then
    Result := 1
  else if A = P then
    Result := -1
  else if B = Q then
    Result := 1
  else
    Result := ComparePrefixes(NamespacePrefix(A), NamespacePrefix(B));
end;

{ The name and type annotation of element(N, T) or attribute(N, T) on an
  untyped tree: elements are xs:untyped, attributes xs:untypedAtomic. }
function NameAndTypeMatch(Tree: TLandrixXmlXPathTree; I: Integer; const T: TLandrixXmlXPathSequenceType;
  Element: Boolean): Boolean;
begin
  { "*" for the local name or the namespace: any (XPath 4.0) }
  Result := (T.LocalName = '') or ((T.LocalName = '*') or (Tree.LocalNameUtf8(I) = T.LocalName)) and
    ((T.NamespaceUri = '*') or (Tree.NamespaceUriUtf8(I) = T.NamespaceUri));
  if Result and (T.ContentType <> '') then
    if Element then
      Result := (T.ContentType = 'anyType') or (T.ContentType = 'untyped')
    else
      Result := (T.ContentType = 'anyType') or (T.ContentType = 'anySimpleType') or
        (T.ContentType = 'anyAtomicType') or (T.ContentType = 'untypedAtomic');
end;

{ NodeMatches for a choice }
function TLandrixXmlXPathEvaluator.UnionMatches(Node: Integer; const T: TLandrixXmlXPathSequenceType): Boolean;
var
  I: Integer;
begin
  Result := False;
  I := 0;
  while not Result and (I < LandrixXmlXPathTypePartCount(T)) do
  begin
    Result := NodeMatches(Node, LandrixXmlXPathTypePart(T, I));
    Inc(I);
  end;
end;

{ True if the node matches the kind test of T (T.Kind = xtkNode), or one
  of a choice of them (a union of node tests, XPath 4.0). }
function TLandrixXmlXPathEvaluator.NodeMatches(Node: Integer; const T: TLandrixXmlXPathSequenceType): Boolean;
var
  Tree: TLandrixXmlXPathTree;
  Base, I, Child, Elements: Integer;
  K: TLandrixXmlXPathNodeKind;
begin
  if T.Kind <> xtkNode then
  begin
    { a choice, or jnode(...), which no XNode matches }
    Result := (T.Kind = xtkChoice) and UnionMatches(Node, T);
    Exit;
  end;
  if Node >= LandrixXmlXPathNamespaceBase then
  begin
    { the name of a namespace node is its prefix, in no namespace }
    Result := (T.KindTest in [xktAnyNode, xktXNode]) or (T.KindTest = xktNamespace) and ((T.LocalName = '') or
      ((T.LocalName = '*') or (NamespacePrefix(Node) = T.LocalName)) and
      ((T.NamespaceUri = '') or (T.NamespaceUri = '*')));
    Exit;
  end;
  Tree := TreeOf(Node, Base);
  I := Node - Base;
  K := Tree.Kind[I];
  case T.KindTest of
    xktAnyNode, xktXNode: Result := True;
    xktNamespace: Result := False;
    xktElement: Result := (K = xnkElement) and NameAndTypeMatch(Tree, I, T, True);
    xktAttribute: Result := (K = xnkAttribute) and NameAndTypeMatch(Tree, I, T, False);
    xktText: Result := K = xnkText;
    xktComment: Result := K = xnkComment;
    xktProcessingInstruction:
      Result := (K = xnkProcessingInstruction) and ((T.LocalName = '') or (Tree.LocalNameUtf8(I) = T.LocalName));
  else
    begin
      Result := K = xnkDocument;
      { document-node(element(...)): exactly one element, which matches,
        besides comments and processing instructions only }
      if Result and T.ElementTest then
      begin
        Elements := 0;
        Child := Tree.FirstChild(I);
        while Child >= 0 do
        begin
          case Tree.Kind[Child] of
            xnkElement:
              begin
                Inc(Elements);
                if not NameAndTypeMatch(Tree, Child, T, True) then
                  Result := False;
              end;
            xnkText:
              Result := False;
          else
            { comments, processing instructions }
          end;
          Child := Tree.NextSibling[Child];
        end;
        Result := Result and (Elements = 1);
      end;
    end;
  end;
end;

{ The type an atomic type is derived from by restriction; xikAnyAtomic
  for the primitive types (and xs:untypedAtomic). }
function BaseKind(Kind: TLandrixXmlXPathItemKind): TLandrixXmlXPathItemKind;
begin
  case Kind of
    xikInteger: Result := xikDecimal;
    xikNonPositiveInteger, xikLong, xikNonNegativeInteger: Result := xikInteger;
    xikNegativeInteger: Result := xikNonPositiveInteger;
    xikInt: Result := xikLong;
    xikShort: Result := xikInt;
    xikByte: Result := xikShort;
    xikUnsignedLong, xikPositiveInteger: Result := xikNonNegativeInteger;
    xikUnsignedInt: Result := xikUnsignedLong;
    xikUnsignedShort: Result := xikUnsignedInt;
    xikUnsignedByte: Result := xikUnsignedShort;
    xikNormalizedString: Result := xikString;
    xikToken: Result := xikNormalizedString;
    xikLanguage, xikNMTOKEN, xikName: Result := xikToken;
    xikNCName: Result := xikName;
    xikID, xikIDREF, xikENTITY: Result := xikNCName;
    xikYearMonthDuration, xikDayTimeDuration: Result := xikDuration;
    xikDateTimeStamp: Result := xikDateTime;
  else
    Result := xikAnyAtomic;
  end;
end;

{ True if an atomic value of Kind is an instance of the atomic type T:
  Kind is T or derived from it (no promotion, which belongs to the
  function conversion rules). }
function AtomicKindMatches(Kind, T: TLandrixXmlXPathItemKind): Boolean;
begin
  if T = xikNumeric then
  begin
    Result := IsNumeric(Kind);
    Exit;
  end;
  Result := True;
  while Kind <> xikAnyAtomic do
  begin
    if Kind = T then
      Exit;
    Kind := BaseKind(Kind);
  end;
  Result := T = xikAnyAtomic;
end;

{ item()* with "as" }
function AnySequenceType: TLandrixXmlXPathSequenceType;
begin
  Result.Kind := xtkAnyItem;
  Result.AtomicType := xikNone;
  Result.KindTest := xktAnyNode;
  Result.NamespaceUri := '';
  Result.LocalName := '';
  Result.ContentType := '';
  Result.Nilled := False;
  Result.ElementTest := False;
  Result.Occurrence := xocMany;
  Result.Declared := True;
  Result.Parts := nil;
end;

{ The atomic type A is B or derived from it; xs:numeric (a union) holds
  the numeric types, xs:anyAtomicType every atomic type. }
function AtomicSubtype(A, B: TLandrixXmlXPathItemKind): Boolean;
begin
  if (A = B) or (B = xikAnyAtomic) then
    Result := True
  else if A = xikNumeric then
    Result := False
  else if B = xikNumeric then
    Result := IsNumeric(A)
  else
    Result := AtomicKindMatches(A, B);
end;

{ The type annotation A of element(N, A) or attribute(N, A) is B or
  derived from it (local names in the xs namespace): xs:anyType above
  all, xs:anySimpleType above the simple types, xs:anyAtomicType above
  the atomic ones, the atomic types by derivation. }
function TypeNameSubtype(const A, B: TLandrixXmlUtf8): Boolean;
var
  KA, KB: TLandrixXmlXPathItemKind;
begin
  Result := True;
  if (A = B) or (B = 'anyType') then
    Exit;
  Result := False;
  if (A = 'anyType') or (A = 'untyped') then
    Exit;
  if B = 'anySimpleType' then
  begin
    Result := True;
    Exit;
  end;
  { xs:NOTATION: below xs:anyAtomicType, above nothing }
  if (A = 'NOTATION') or (B = 'NOTATION') then
  begin
    Result := (A = 'NOTATION') and (B = 'anyAtomicType');
    Exit;
  end;
  KA := LandrixXmlXPathAtomicTypeByName(A);
  if A = 'untypedAtomic' then
    KA := xikUntypedAtomic
  else if A = 'anyAtomicType' then
    KA := xikAnyAtomic;
  KB := LandrixXmlXPathAtomicTypeByName(B);
  if B = 'anyAtomicType' then
    KB := xikAnyAtomic
  else if B = 'untypedAtomic' then
    KB := xikUntypedAtomic;
  { xs:error is no atomic type; the list types neither }
  if (KA in [xikNone, xikError, xikNMTOKENS, xikIDREFS, xikENTITIES]) or
    (KB in [xikNone, xikError, xikNMTOKENS, xikIDREFS, xikENTITIES]) then
    Exit;
  Result := AtomicSubtype(KA, KB);
end;

{ element(NA, TA) within element(NB, TB) (also attribute() and the
  element of document-node()): the name of B is a wildcard or that of A,
  the type of B is none (xs:anyType, nillable) or a supertype of A's,
  and A may be nilled only if B may. }
function ElementSubtype(const A, B: TLandrixXmlXPathSequenceType; Element: Boolean): Boolean;
var
  TypeA, TypeB: TLandrixXmlUtf8;
begin
  Result := (B.LocalName = '') or (A.LocalName <> '') and ((A.LocalName = B.LocalName) or (B.LocalName = '*')) and
    ((A.NamespaceUri = B.NamespaceUri) or (B.NamespaceUri = '*'));
  if not Result then
    Exit;
  TypeB := B.ContentType;
  if (TypeB = '') and not Element then
    TypeB := 'anySimpleType';
  if TypeB = '' then
    Exit;
  TypeA := A.ContentType;
  if TypeA = '' then
  begin
    if Element then
      TypeA := 'anyType'
    else
      TypeA := 'anySimpleType';
  end;
  { an attribute test without a type is attribute(N, xs:anySimpleType);
    one with xs:anySimpleType is within another attribute test only if
    that has xs:anySimpleType too (XPath 3.1 section 2.5.6.2: no derived
    annotation is implied; checked with Saxon in
    tests/data/xpath/functiontypes) }
  if not Element and (TypeA = 'anySimpleType') and (TypeB <> 'anySimpleType') then
    Result := False
  else
    Result := TypeNameSubtype(TypeA, TypeB);
  { element(N) and element(N, T?) may be nilled }
  if Result and Element and not B.Nilled then
    Result := (A.ContentType <> '') and not A.Nilled;
end;

{ The kind test A within the kind test B. }
function NodeTestSubtype(const A, B: TLandrixXmlXPathSequenceType): Boolean;
begin
  if B.KindTest = xktAnyNode then
    Result := True
  else if B.KindTest = xktXNode then
    Result := A.KindTest <> xktAnyNode
  else if A.KindTest <> B.KindTest then
    Result := False
  else
    case B.KindTest of
      xktElement: Result := ElementSubtype(A, B, True);
      xktAttribute: Result := ElementSubtype(A, B, False);
      xktProcessingInstruction: Result := (B.LocalName = '') or (A.LocalName = B.LocalName);
      xktDocument: Result := not B.ElementTest or A.ElementTest and ElementSubtype(A, B, True);
    else
      { text(), comment() }
      Result := True;
    end;
end;

function SequenceSubtype(const A, B: TLandrixXmlXPathSequenceType): Boolean; forward;
function ItemTypeSubtype(const A, B: TLandrixXmlXPathSequenceType): Boolean; forward;

{ The function test A within the function test B: B is function(*), or
  both have the same number of parameters, each parameter type of B
  within A's (contravariant; the same in XPath 4.0, section 3.3.2.6) and
  A's result type within B's. }
function FunctionTestSubtype(const A, B: TLandrixXmlXPathSequenceType): Boolean;
var
  I, N: Integer;
begin
  Result := True;
  if B.Parts = nil then
    Exit;
  N := LandrixXmlXPathTypePartCount(B);
  Result := (A.Parts <> nil) and (LandrixXmlXPathTypePartCount(A) = N) and
    SequenceSubtype(LandrixXmlXPathTypePart(A, N - 1), LandrixXmlXPathTypePart(B, N - 1));
  I := 0;
  while Result and (I < N - 1) do
  begin
    Result := SequenceSubtype(LandrixXmlXPathTypePart(B, I), LandrixXmlXPathTypePart(A, I)) and
      (not LandrixXmlXPathTypeInvariant(B) or
      SequenceSubtype(LandrixXmlXPathTypePart(A, I), LandrixXmlXPathTypePart(B, I)));
    Inc(I);
  end;
end;

{ jnode(...) A within jnode(...) B (XPath 4.0 section 3.3.2.5.5) }
function JNodeSubtype(const A, B: TLandrixXmlXPathSequenceType): Boolean;
var
  KeyA, KeyB: TLandrixXmlXPathSequenceType;
begin
  Result := True;
  if B.Parts = nil then
    Exit;
  KeyB := LandrixXmlXPathTypePart(B, 0);
  if KeyB.Kind <> xtkAnyItem then
  begin
    Result := A.Parts <> nil;
    if not Result then
      Exit;
    KeyA := LandrixXmlXPathTypePart(A, 0);
    Result := (KeyA.Kind = KeyB.Kind) and (KeyA.AtomicType = KeyB.AtomicType) and
      (KeyA.NamespaceUri = KeyB.NamespaceUri) and (KeyA.LocalName = KeyB.LocalName);
  end;
  if not Result or (LandrixXmlXPathTypePartCount(B) < 2) then
    Exit;
  if LandrixXmlXPathTypePartCount(A) < 2 then
    Result := SequenceSubtype(AnySequenceType, LandrixXmlXPathTypePart(B, 1))
  else
    Result := SequenceSubtype(LandrixXmlXPathTypePart(A, 1), LandrixXmlXPathTypePart(B, 1));
end;

{ the atomic type Kind, exactly one }
function SingleAtomicType(Kind: TLandrixXmlXPathItemKind): TLandrixXmlXPathSequenceType;
begin
  Result := AnySequenceType;
  Result.Kind := xtkAtomic;
  Result.AtomicType := Kind;
  Result.Occurrence := xocOne;
end;

{ T? (T or the empty sequence) }
function OptionalType(const T: TLandrixXmlXPathSequenceType): TLandrixXmlXPathSequenceType;
begin
  Result := T;
  if not T.Declared or (T.Kind = xtkEmpty) then
    Exit;
  case T.Occurrence of
    xocOne: Result.Occurrence := xocOptional;
    xocOneOrMore: Result.Occurrence := xocMany;
  else
    { ? and * already take it }
  end;
end;

{ The value type of a map test, the member type of an array test:
  item()* for map(*) and array(*). }
function ContainerContentType(const T: TLandrixXmlXPathSequenceType): TLandrixXmlXPathSequenceType;
begin
  if T.Parts = nil then
    Result := AnySequenceType
  else
    Result := LandrixXmlXPathTypePart(T, LandrixXmlXPathTypePartCount(T) - 1);
end;

{ The key type of a map test: xs:anyAtomicType for map(*) }
function MapKeyType(const T: TLandrixXmlXPathSequenceType): TLandrixXmlXPathSequenceType;
begin
  if T.Parts = nil then
    Result := SingleAtomicType(xikAnyAtomic)
  else
    Result := LandrixXmlXPathTypePart(T, 0);
end;

{ item()* (any number of any items) }
function IsAnySequence(const T: TLandrixXmlXPathSequenceType): Boolean;
begin
  Result := not T.Declared or (T.Kind = xtkAnyItem) and (T.Occurrence = xocMany);
end;

{ The parameter type of the function test T (one parameter) takes the
  keys of a map (xs:anyAtomicType) or the positions of an array
  (xs:integer): a map of map(K, V) is a function(xs:anyAtomicType) as V?,
  an array of array(X) a function(xs:integer) as X (XPath 3.1 sections
  2.5.5.8, 2.5.5.9); in XPath 4.0 of no narrower parameter type. }
function ContainerParamWithin(ContainerKind: TLandrixXmlXPathTypeKind; const T: TLandrixXmlXPathSequenceType): Boolean;
var
  Param: TLandrixXmlXPathSequenceType;
begin
  if ContainerKind = xtkMap then
    Param := SingleAtomicType(xikAnyAtomic)
  else
    Param := SingleAtomicType(xikInteger);
  Result := SequenceSubtype(LandrixXmlXPathTypePart(T, 0), Param) and
    (not LandrixXmlXPathTypeInvariant(T) or SequenceSubtype(Param, LandrixXmlXPathTypePart(T, 0)));
end;

{ The map or array test A within the item type B (not item()): XPath 3.1
  section 2.5.6.2, map(*) taken as map(xs:anyAtomicType, item()*) and
  array(*) as array(item()*) (as Saxon: they match the same values).
  Within function tests through the function signatures
  function(xs:anyAtomicType) as V? and function(xs:integer) as X, the
  parameter rule included: array(X) is within function(xs:integer) as X.
  Saxon difference: array-function-subtype. }
function ContainerTestSubtype(const A, B: TLandrixXmlXPathSequenceType): Boolean;
begin
  Result := False;
  if B.Kind = xtkFunction then
  begin
    if B.Parts = nil then
      Result := True
    else if LandrixXmlXPathTypePartCount(B) = 2 then
    begin
      Result := ContainerParamWithin(A.Kind, B);
      if Result and (A.Kind = xtkMap) then
        Result := SequenceSubtype(OptionalType(ContainerContentType(A)), LandrixXmlXPathTypePart(B, 1))
      else if Result then
        Result := SequenceSubtype(ContainerContentType(A), LandrixXmlXPathTypePart(B, 1));
    end;
  end
  else if B.Kind = A.Kind then
  begin
    if B.Parts = nil then
      Result := True
    else if A.Kind = xtkMap then
      Result := ItemTypeSubtype(MapKeyType(A), LandrixXmlXPathTypePart(B, 0)) and
        SequenceSubtype(ContainerContentType(A), LandrixXmlXPathTypePart(B, 1))
    else
      Result := SequenceSubtype(ContainerContentType(A), LandrixXmlXPathTypePart(B, 0));
  end;
end;

{ A within B, one of them a choice or an enumeration of XPath 4.0
  (sections 3.3.2.2 to 3.3.2.4): a choice is within B if each of its
  alternatives is, another type within a choice if it is within one of
  them. An abstract type counts as the choice of the types below it:
  xs:anyAtomicType of the primitive types, xs:numeric of the numeric
  ones, item() of node(), xs:anyAtomicType and function(*). }
function ChoiceSubtype(const A, B: TLandrixXmlXPathSequenceType): Boolean;
const
  Primitive = [xikString, xikUntypedAtomic, xikBoolean, xikDecimal, xikDouble, xikFloat, xikDate, xikDateTime,
    xikTime, xikAnyUri, xikDuration, xikGYearMonth .. xikGMonth, xikHexBinary, xikBase64Binary, xikQName];
var
  I: Integer;
  K: TLandrixXmlXPathItemKind;
  Part: TLandrixXmlXPathSequenceType;
  Test: TLandrixXmlXPathKindTest;
begin
  Result := False;
  if A.Kind = xtkChoice then
  begin
    Result := True;
    I := 0;
    while Result and (I < LandrixXmlXPathTypePartCount(A)) do
    begin
      Result := ItemTypeSubtype(LandrixXmlXPathTypePart(A, I), B);
      Inc(I);
    end;
    Exit;
  end;
  if B.Kind <> xtkChoice then
  begin
    { a string of an enumeration }
    if (A.Kind = xtkEnum) and (B.Kind = xtkEnum) then
      Result := A.LocalName = B.LocalName
    else if (A.Kind = xtkEnum) and (B.Kind = xtkAtomic) then
      Result := AtomicSubtype(xikString, B.AtomicType);
    Exit;
  end;
  I := 0;
  while not Result and (I < LandrixXmlXPathTypePartCount(B)) do
  begin
    Result := ItemTypeSubtype(A, LandrixXmlXPathTypePart(B, I));
    Inc(I);
  end;
  if Result then
    Exit;
  if A.Kind = xtkAnyItem then
  begin
    Part := AnySequenceType;
    Part.Occurrence := xocOne;
    Part.Kind := xtkNode;
    Result := ChoiceSubtype(Part, B);
    Part.Kind := xtkFunction;
    Result := Result and ChoiceSubtype(Part, B) and ChoiceSubtype(SingleAtomicType(xikAnyAtomic), B);
  end
  { node(): xnode() and jnode() }
  else if (A.Kind = xtkNode) and (A.KindTest = xktAnyNode) then
  begin
    Part := A;
    Part.KindTest := xktXNode;
    Result := ChoiceSubtype(Part, B);
    Part := AnySequenceType;
    Part.Occurrence := xocOne;
    Part.Kind := xtkJNode;
    Result := Result and ChoiceSubtype(Part, B);
  end
  { xnode(): each kind of node }
  else if (A.Kind = xtkNode) and (A.KindTest = xktXNode) then
  begin
    Result := True;
    Part := A;
    for Test := xktDocument to xktNamespace do
      if Result then
      begin
        Part.KindTest := Test;
        Result := ChoiceSubtype(Part, B);
      end;
  end
  else if (A.Kind = xtkAtomic) and (A.AtomicType in [xikAnyAtomic, xikNumeric]) then
  begin
    Result := True;
    for K := Low(TLandrixXmlXPathItemKind) to High(TLandrixXmlXPathItemKind) do
      if Result and (K in Primitive) and ((A.AtomicType = xikAnyAtomic) or IsNumeric(K)) then
        Result := ChoiceSubtype(SingleAtomicType(K), B);
    { xs:NOTATION is a primitive type too }
    if Result and (A.AtomicType = xikAnyAtomic) then
      Result := ChoiceSubtype(SingleAtomicType(xikNone), B);
  end;
end;

{ The name of the field I (from 0) of the record type T, and its type }
function RecordFieldName(const T: TLandrixXmlXPathSequenceType; I: Integer): TLandrixXmlUtf8;
begin
  Result := LandrixXmlXPathTypePart(T, 2 * I).LocalName;
end;

function RecordFieldType(const T: TLandrixXmlXPathSequenceType; I: Integer): TLandrixXmlXPathSequenceType;
begin
  Result := LandrixXmlXPathTypePart(T, 2 * I + 1);
end;

{ The record type A within the item type B (not item(), a choice or an
  enumeration), XPath 4.0 sections 3.3.2.9 and 3.3.2.10: within another
  record type if both have the same fields and the type of each is within
  that of the other, within a map type if that has the keys (xs:string)
  and every field, within a function type as such a map type. record(*)
  is as map(xs:string, item()*), within it are the labeled types, each of
  them within the types it extends. }
function RecordSubtype(const A, B: TLandrixXmlXPathSequenceType): Boolean;
var
  ValueType: TLandrixXmlXPathSequenceType;
  I, J, N, Tried: Integer;
begin
  if (B.Kind = xtkRecord) and ((A.Parts = nil) or (B.Parts = nil)) then
  begin
    Result := (A.Parts = nil) and (B.Parts = nil) and ((B.LocalName = '') or
      (A.LocalName <> '') and LandrixXmlXPathRecordExtends(A, B));
    Exit;
  end;
  if B.Kind = xtkRecord then
  begin
    N := LandrixXmlXPathTypePartCount(A) div 2;
    Result := LandrixXmlXPathTypePartCount(B) = 2 * N;
    I := 0;
    while Result and (I < N) do
    begin
      { the field of this name in B, first at the same place }
      J := I;
      Tried := 0;
      while (Tried < N) and
        (LandrixXmlXPathTypePart(B, 2 * J).LocalName <> LandrixXmlXPathTypePart(A, 2 * I).LocalName) do
      begin
        J := (J + 1) mod N;
        Inc(Tried);
      end;
      Result := (Tried < N) and
        SequenceSubtype(LandrixXmlXPathTypePart(A, 2 * I + 1), LandrixXmlXPathTypePart(B, 2 * J + 1));
      Inc(I);
    end;
    Exit;
  end;
  Result := B.Kind in [xtkMap, xtkFunction];
  if not Result or (B.Parts = nil) then
    Exit;
  if B.Kind = xtkMap then
    Result := ItemTypeSubtype(SingleAtomicType(xikString), LandrixXmlXPathTypePart(B, 0))
  else
    Result := (LandrixXmlXPathTypePartCount(B) = 2) and ContainerParamWithin(xtkMap, B);
  if not Result then
    Exit;
  ValueType := LandrixXmlXPathTypePart(B, 1);
  { the value of a key that the map does not have }
  if B.Kind = xtkFunction then
    Result := not ValueType.Declared or (ValueType.Kind = xtkEmpty) or
      (ValueType.Occurrence in [xocOptional, xocMany]);
  if A.Parts = nil then
    Result := Result and SequenceSubtype(AnySequenceType, ValueType);
  I := 1;
  while Result and (I < LandrixXmlXPathTypePartCount(A)) do
  begin
    Result := SequenceSubtype(LandrixXmlXPathTypePart(A, I), ValueType);
    Inc(I, 2);
  end;
end;

{ The item type A within the item type B (the occurrences aside). }
function ItemTypeSubtype(const A, B: TLandrixXmlXPathSequenceType): Boolean;
begin
  Result := False;
  if B.Kind = xtkAnyItem then
    Result := True
  else if (A.Kind in [xtkChoice, xtkEnum]) or (B.Kind in [xtkChoice, xtkEnum]) then
    Result := ChoiceSubtype(A, B)
  else if A.Kind = xtkRecord then
    Result := RecordSubtype(A, B)
  else if A.Kind = xtkAnyItem then
    { item() is within no other item type }
  else if A.Kind = xtkJNode then
    Result := (B.Kind = xtkNode) and (B.KindTest = xktAnyNode) or (B.Kind = xtkJNode) and JNodeSubtype(A, B)
  else if A.Kind in [xtkMap, xtkArray] then
    Result := ContainerTestSubtype(A, B)
  else if B.Kind in [xtkMap, xtkArray] then
    { no function test, atomic type or kind test is within a map or
      array test }
  else if A.Kind <> B.Kind then
    { an atomic type, a kind test and a function test are disjoint }
  else
    case A.Kind of
      xtkAtomic: Result := AtomicSubtype(A.AtomicType, B.AtomicType);
      xtkNode: Result := NodeTestSubtype(A, B);
      xtkFunction: Result := FunctionTestSubtype(A, B);
    end;
end;

{ subtype(A, B) of two sequence types (no "as": item()*). }
function SequenceSubtype(const A, B: TLandrixXmlXPathSequenceType): Boolean;
const
  Within: array[TLandrixXmlXPathOccurrence, TLandrixXmlXPathOccurrence] of Boolean = (
    { xocOne in: One, Optional, Many, OneOrMore }
    (True, True, True, True),
    { xocOptional }
    (False, True, True, False),
    { xocMany }
    (False, False, True, False),
    { xocOneOrMore }
    (False, False, True, True));
begin
  if not B.Declared or (B.Kind = xtkAnyItem) and (B.Occurrence = xocMany) then
    Result := True
  else if not A.Declared then
    Result := False
  else if (A.Kind = xtkEmpty) or (A.Kind = xtkAtomic) and (A.AtomicType = xikError) and
    (A.Occurrence in [xocOptional, xocMany]) then
    { xs:error has no values: only the empty sequence is an xs:error? }
    Result := (B.Kind = xtkEmpty) or (B.Occurrence in [xocOptional, xocMany])
  else if (B.Kind = xtkEmpty) or not Within[A.Occurrence, B.Occurrence] then
    Result := False
  else
    Result := ItemTypeSubtype(A, B);
end;

function LandrixXmlXPathTypeWithin(const A, B: TLandrixXmlXPathSequenceType): Boolean;
begin
  { no value at all is an xs:error: it is within every type }
  Result := A.Declared and (A.Kind = xtkAtomic) and (A.AtomicType = xikError) and
    (A.Occurrence in [xocOne, xocOneOrMore]) or SequenceSubtype(A, B);
end;

function LandrixXmlXPathTypesIdentical(const A, B: TLandrixXmlXPathSequenceType): Boolean;
begin
  Result := SequenceSubtype(A, B) and SequenceSubtype(B, A);
end;

{ The signature S within the function test T (T.Parts set): the same
  number of parameters, each of T's within S's (in XPath 4.0 the same),
  S's result within T's. }
function SignatureSubtype(const S: TFunctionSignature; const T: TLandrixXmlXPathSequenceType): Boolean;
var
  I, N: Integer;
begin
  N := LandrixXmlXPathTypePartCount(T) - 1;
  { fn:error returns no value (XPath 4.0: xs:error), which is within every
    type }
  Result := (Integer(Length(S.Params)) = N) and (LandrixXmlXPathTypeInvariant(T) and
    (S.ResultType.Kind = xtkAtomic) and (S.ResultType.AtomicType = xikError) and (S.ResultType.Occurrence = xocOne) or
    SequenceSubtype(S.ResultType, LandrixXmlXPathTypePart(T, N)));
  I := 0;
  while Result and (I < N) do
  begin
    Result := SequenceSubtype(LandrixXmlXPathTypePart(T, I), S.Params[I]) and
      (not LandrixXmlXPathTypeInvariant(T) or SequenceSubtype(S.Params[I], LandrixXmlXPathTypePart(T, I)));
    Inc(I);
  end;
end;

type
  { where Saxon's signature of a built-in differs from that of F&O 3.1
    (each checked with Saxon in tests/data/xpath/functiontypes): the type
    of parameter Param (-1: the result) of the form of Arity (-1: every
    form); fn:error's result "none" is item()? there }
  TSignatureOverride = record
    Id: TLandrixXmlXPathFunctionId;
    Arity: Integer;
    Param: Integer;
    SequenceType: string;
  end;

const
  SignatureOverrides: array[0..8] of TSignatureOverride = (
    (Id: xfnSum; Arity: 1; Param: -1; SequenceType: 'xs:anyAtomicType?'),
    (Id: xfnAnalyzeString; Arity: -1; Param: -1; SequenceType: 'element()'),
    (Id: xfnMathPow; Arity: 2; Param: 1; SequenceType: 'xs:double'),
    (Id: xfnXsNumeric; Arity: 1; Param: -1; SequenceType: 'xs:anyAtomicType*'),
    (Id: xfnSubstring; Arity: -1; Param: 1; SequenceType: 'xs:numeric'),
    (Id: xfnSubstring; Arity: 3; Param: 2; SequenceType: 'xs:numeric?'),
    (Id: xfnSubsequence; Arity: -1; Param: 1; SequenceType: 'xs:numeric'),
    (Id: xfnSubsequence; Arity: 3; Param: 2; SequenceType: 'xs:numeric'),
    (Id: xfnDeepEqual; Arity: 3; Param: 2; SequenceType: 'xs:string?'));

{ The type of parameter Param (-1: the result) of Id#Arity in the Saxon
  profile: Text (that of F&O 3.1) or Saxon's where it differs }
function SaxonSignatureType(Id: TLandrixXmlXPathFunctionId; Arity, Param: Integer; const Text: string): string;
var
  I: Integer;
begin
  Result := Text;
  for I := Low(SignatureOverrides) to High(SignatureOverrides) do
    if (SignatureOverrides[I].Id = Id) and (SignatureOverrides[I].Param = Param) and
      ((SignatureOverrides[I].Arity < 0) or (SignatureOverrides[I].Arity = Arity)) then
      Result := SignatureOverrides[I].SequenceType;
end;

{ The signature of the built-in form Id#Arity in Profile, parsed once per
  evaluator: the declared types of F&O 3.1 (the last parameter of a
  variadic form repeated), with Saxon's where they differ; in XPath 4.0
  those of F&O 4.0. }
function BuiltinSignature(E: TLandrixXmlXPathEvaluator; Id: TLandrixXmlXPathFunctionId; Arity: Integer;
  Profile: TLandrixXmlXPathProfile): TFunctionSignature;
var
  Key, Text: string;
  I, P: Integer;
  Sig: TLandrixXmlXPathSignature;
  Holder: TBuiltinSignature;
begin
  Key := IntToStr(Ord(Id)) + '/' + IntToStr(Arity) + '/' + IntToStr(Ord(Profile));
  if E.FSignatures = nil then
  begin
    E.FSignatures := TStringList.Create;
    E.FSignatures.Sorted := True;
    E.FSignatureContext := TLandrixXmlXPathStaticContext.Create;
    E.FSignatureContext.Profile := xppXPath31;
  end;
  I := E.FSignatures.IndexOf(Key);
  if I >= 0 then
  begin
    Result := TBuiltinSignature(E.FSignatures.Objects[I]).Signature;
    Exit;
  end;
  E.FSignatureContext.Profile := xppXPath31;
  if Profile = xppXPath40 then
    E.FSignatureContext.Profile := xppXPath40;
  Holder := TBuiltinSignature.Create;
  try
    if LandrixXmlXPathFindSignature(Id, Arity, Profile, Sig) then
    begin
      SetLength(Holder.Signature.Params, Arity);
      for P := 0 to Arity - 1 do
      begin
        if P < Length(Sig.Params) then
          Text := Sig.Params[P].SequenceType
        else
          Text := Sig.Params[High(Sig.Params)].SequenceType;
        if Profile <> xppXPath40 then
          Text := SaxonSignatureType(Id, Arity, P, Text);
        Holder.Signature.Params[P] := LandrixXmlXPathParseSequenceType(LandrixXmlStringToUtf8(Text),
          E.FSignatureContext);
      end;
      Text := Sig.ResultType;
      if Text = 'none' then
        Text := 'item()?';
      if Profile <> xppXPath40 then
        Text := SaxonSignatureType(Id, Arity, -1, Text);
      Holder.Signature.ResultType := LandrixXmlXPathParseSequenceType(LandrixXmlStringToUtf8(Text),
        E.FSignatureContext);
    end
    else
    begin
      { a form without a signature row: item()* throughout }
      SetLength(Holder.Signature.Params, Arity);
      for P := 0 to Arity - 1 do
        Holder.Signature.Params[P] := AnySequenceType;
      Holder.Signature.ResultType := AnySequenceType;
    end;
  except
    Holder.Free;
    raise;
  end;
  E.FSignatures.AddObject(Key, Holder);
  Result := Holder.Signature;
end;

function TLandrixXmlXPathEvaluator.ParsedType(const Text: string): TLandrixXmlXPathSequenceType;
var
  Key: string;
  I: Integer;
  Holder: TBuiltinSignature;
begin
  Key := 'type ' + Text;
  if FSignatures = nil then
  begin
    FSignatures := TStringList.Create;
    FSignatures.Sorted := True;
    FSignatureContext := TLandrixXmlXPathStaticContext.Create;
    FSignatureContext.Profile := xppXPath31;
  end;
  I := FSignatures.IndexOf(Key);
  if I < 0 then
  begin
    FSignatureContext.Profile := xppXPath31;
    Holder := TBuiltinSignature.Create;
    try
      Holder.Signature.ResultType := LandrixXmlXPathParseSequenceType(LandrixXmlStringToUtf8(Text),
        FSignatureContext);
      I := FSignatures.AddObject(Key, Holder);
    except
      Holder.Free;
      raise;
    end;
  end;
  Result := TBuiltinSignature(FSignatures.Objects[I]).Signature.ResultType;
end;

{ The parameter and result types of a user function definition (item()*
  where it declares none) }
function DefinitionSignature(Def: TLandrixXmlXPathFunctionDef; Arity: Integer): TFunctionSignature;
var
  I: Integer;
begin
  Result.Params := nil;
  SetLength(Result.Params, Arity);
  for I := 0 to Arity - 1 do
    if (I < Length(Def.ParamTypes)) and Def.ParamTypes[I].Declared then
      Result.Params[I] := Def.ParamTypes[I]
    else
      Result.Params[I] := AnySequenceType;
  if Def.ResultType.Declared then
    Result.ResultType := Def.ResultType
  else
    Result.ResultType := AnySequenceType;
end;

{ The signature of a function item }
function ItemSignature(E: TLandrixXmlXPathEvaluator; F: TFunctionValue): TFunctionSignature;
var
  Nodes: TLandrixXmlXPathAstNodes;
  I: Integer;
begin
  { the warning of Delphi 6 for a dynamic array set in one branch }
  Nodes := nil;
  case F.Kind of
    fkBuiltin:
      Result := BuiltinSignature(E, F.Id, F.Arity, F.Profile);
    fkInline:
      begin
        Nodes := F.Code.NodeArray;
        Result.Params := nil;
        SetLength(Result.Params, F.Arity);
        for I := 0 to F.Arity - 1 do
          if Nodes[F.Node].ParamTypes[I].Declared then
            Result.Params[I] := Nodes[F.Node].ParamTypes[I]
          else
            Result.Params[I] := AnySequenceType;
        if Nodes[F.Node].SequenceType.Declared then
          Result.ResultType := Nodes[F.Node].SequenceType
        else
          Result.ResultType := AnySequenceType;
      end;
    fkCoerced:
      begin
        Result.Params := nil;
        SetLength(Result.Params, F.Arity);
        for I := 0 to F.Arity - 1 do
          Result.Params[I] := LandrixXmlXPathTypePart(F.CoercedType, I);
        Result.ResultType := LandrixXmlXPathTypePart(F.CoercedType, F.Arity);
      end;
  else
    { fkUser: taken when the reference was made }
    Result := F.Signature;
  end;
end;

{ --- the matches found within one outermost match of maps and arrays --- }

{ a hash of the pair (the low bytes of both addresses, read without a
  pointer cast) }
function MatchHash(V, T: Pointer; Mask: Integer): Integer;
var
  A, B: Cardinal;
begin
  A := 0;
  B := 0;
  Move(V, A, SizeOf(Cardinal));
  Move(T, B, SizeOf(Cardinal));
  Result := Integer(((A shr 4) xor (B shr 3) xor (A shr 13)) and Cardinal(Mask));
end;

function TLandrixXmlXPathEvaluator.MatchFound(const Item: TLandrixXmlXPathItem;
  const T: TLandrixXmlXPathSequenceType): Boolean;
var
  I, Mask: Integer;
  V, P: Pointer;
begin
  Result := False;
  if FMatchCount = 0 then
    Exit;
  V := Pointer(Item.Payload);
  P := Pointer(T.Parts);
  Mask := Integer(Length(FMatchValues) - 1);
  I := MatchHash(V, P, Mask);
  while FMatchValues[I] <> nil do
  begin
    if (FMatchValues[I] = V) and (FMatchTypes[I] = P) then
    begin
      Result := True;
      Exit;
    end;
    I := (I + 1) and Mask;
  end;
end;

procedure TLandrixXmlXPathEvaluator.MatchAdd(const Item: TLandrixXmlXPathItem;
  const T: TLandrixXmlXPathSequenceType);
var
  OldValues, OldTypes: array of Pointer;
  I, J, Mask: Integer;
begin
  if Int64(2) * (Int64(FMatchCount) + 1) > Length(FMatchValues) then
  begin
    if Length(FMatchValues) >= 1 shl 30 then
      MemoTooLarge;
    { grown to twice the size, the pairs put in again }
    { copied one by one: the fields have their own array types }
    OldValues := nil;
    OldTypes := nil;
    SetLength(OldValues, Length(FMatchValues));
    SetLength(OldTypes, Length(FMatchValues));
    for I := 0 to Integer(Length(FMatchValues) - 1) do
    begin
      OldValues[I] := FMatchValues[I];
      OldTypes[I] := FMatchTypes[I];
    end;
    FMatchValues := nil;
    FMatchTypes := nil;
    if Length(OldValues) = 0 then
      I := 64
    else
      I := 2 * Integer(Length(OldValues));
    try
      SetLength(FMatchValues, I);
      SetLength(FMatchTypes, I);
    except
      { both tables empty again, nothing remembered }
      MatchClear;
      raise;
    end;
    Mask := I - 1;
    for I := 0 to Integer(Length(OldValues) - 1) do
      if OldValues[I] <> nil then
      begin
        J := MatchHash(OldValues[I], OldTypes[I], Mask);
        while FMatchValues[J] <> nil do
          J := (J + 1) and Mask;
        FMatchValues[J] := OldValues[I];
        FMatchTypes[J] := OldTypes[I];
      end;
  end;
  Mask := Integer(Length(FMatchValues) - 1);
  J := MatchHash(Pointer(Item.Payload), Pointer(T.Parts), Mask);
  while FMatchValues[J] <> nil do
    J := (J + 1) and Mask;
  FMatchValues[J] := Pointer(Item.Payload);
  FMatchTypes[J] := Pointer(T.Parts);
  Inc(FMatchCount);
end;

procedure TLandrixXmlXPathEvaluator.MatchClear;
begin
  FMatchValues := nil;
  FMatchTypes := nil;
  FMatchCount := 0;
end;

{ the end of a match that began with Inc(FMatchLevel): the table
  emptied after the outermost one }
procedure TLandrixXmlXPathEvaluator.MatchLeave;
begin
  Dec(FMatchLevel);
  if FMatchLevel = 0 then
    MatchClear;
end;

{ the type kind of a map or array item }
function ContainerTypeKind(const Item: TLandrixXmlXPathItem): TLandrixXmlXPathTypeKind;
begin
  if Item.Kind = xikMap then
    Result := xtkMap
  else
    Result := xtkArray;
end;

{ The map or array Item matches the map or array test T, or the typed
  function test T of one parameter (XPath 3.1 sections 2.5.5.7 to
  2.5.5.9): map(K, V) every key of K, every value of V; array(X) every
  member of X; function(P) as R through the signature of Item,
  function(xs:anyAtomicType) as V? of a map, function(xs:integer) as X
  of an array (P within xs:anyAtomicType or xs:integer, and the empty
  sequence and every value of a map within R, every member of an array).
  Nothing is converted. The values are read to the depth of T only (one
  level per nested map or array test), each level counted as a call
  towards MaxDepth and MaxStackBytes, so a deeply nested type stops
  cleanly. }
function ContainerMatches(E: TLandrixXmlXPathEvaluator; const Item: TLandrixXmlXPathItem;
  const T: TLandrixXmlXPathSequenceType): Boolean;
var
  KeyKind: TLandrixXmlXPathItemKind;
  KeyType, ValueType: TLandrixXmlXPathSequenceType;
  Keys: TLandrixXmlXPathItems;
  Values: TArrayMembers;
  AnyKey, AnyValue, Nested: Boolean;
  I: Integer;
begin
  if T.Kind = xtkFunction then
  begin
    Result := Item.Kind in [xikMap, xikArray];
    if not Result or (T.Parts = nil) then
      Exit;
    Result := (LandrixXmlXPathTypePartCount(T) = 2) and ContainerParamWithin(ContainerTypeKind(Item), T);
    if not Result then
      Exit;
    ValueType := LandrixXmlXPathTypePart(T, 1);
    { the empty sequence of a key that the map does not have }
    if Item.Kind = xikMap then
      Result := E.SequenceMatches(LandrixXmlXPathEmpty, ValueType);
    KeyKind := xikAnyAtomic;
  end
  else
  begin
    if T.Kind = xtkMap then
      Result := Item.Kind = xikMap
    else
      Result := Item.Kind = xikArray;
    if not Result or (T.Parts = nil) then
      Exit;
    ValueType := ContainerContentType(T);
    KeyKind := xikAnyAtomic;
    if T.Kind = xtkMap then
    begin
      KeyType := LandrixXmlXPathTypePart(T, 0);
      { xikNode: a choice or an enumeration }
      KeyKind := xikNode;
      if KeyType.Kind = xtkAtomic then
        KeyKind := KeyType.AtomicType;
    end;
  end;
  AnyKey := KeyKind = xikAnyAtomic;
  AnyValue := IsAnySequence(ValueType);
  { Result is False here for a map whose missing keys do not match a
    function test's result type: decided without its content }
  if not Result or AnyKey and AnyValue then
    Exit;
  E.CheckContainer(Item);
  if E.MatchFound(Item, T) then
    Exit;
  { remembered only within an outer match (a sequence or a map or
    array): the outermost item alone is never looked up again }
  Nested := E.FMatchLevel > 0;
  Keys := nil;
  Values := nil;
  if Item.Kind = xikMap then
    ItemMap(Item).GetEntries(Keys, Values)
  else
    ArrayMembersOf(ItemArray(Item), Values);
  { each level a call towards MaxDepth (a limit, xecLimit, so that a
    declaration does not report it as its type error) and the stack
    budget }
  if E.FDepth >= E.FMaxDepth then
    raise ELandrixXmlXPathLimitStop.CreateXPathAt(xecLimit, 'FOER0000', 'maps and arrays matched against ' +
      'types nested deeper than ' + IntToStr(E.FMaxDepth), 0, 0);
  E.EnterUser(@Keys);
  Inc(E.FDepth);
  Inc(E.FMatchLevel);
  try
    I := 0;
    while Result and (I < Integer(Length(Values))) do
    begin
      if KeyKind = xikNode then
        Result := E.SequenceMatches(SingleSeq(Keys[I]), KeyType)
      else if not AnyKey then
        Result := AtomicKindMatches(Keys[I].Kind, KeyKind);
      if Result and not AnyValue then
        Result := E.SequenceMatches(Values[I], ValueType);
      Inc(I);
    end;
    if Result and Nested then
      E.MatchAdd(Item, T);
  finally
    Dec(E.FDepth);
    E.MatchLeave;
  end;
end;

{ A function item, map or array matches the function test T: function(*)
  every one, a typed test a function item of the same arity whose
  signature is within it, a map or array by ContainerMatches. }
function FunctionItemMatches(E: TLandrixXmlXPathEvaluator; const Item: TLandrixXmlXPathItem;
  const T: TLandrixXmlXPathSequenceType): Boolean;
var
  F: TFunctionValue;
begin
  Result := Item.Kind in LandrixXmlXPathFunctionItemKinds;
  if not Result or (T.Parts = nil) then
    Exit;
  if Item.Kind <> xikFunction then
  begin
    Result := ContainerMatches(E, Item, T);
    if not Result and (Item.Kind = xikMap) and (E.LabelOf(Item) <> 0) then
      Result := E.RecordIsFunction(Item, T);
    Exit;
  end;
  F := ItemFunction(Item);
  Result := (F.Arity = LandrixXmlXPathTypePartCount(T) - 1) and SignatureSubtype(ItemSignature(E, F), T);
end;

{ Function coercion (XPath 3.1 section 3.1.5.3): a function item, map or
  array of the arity of the typed function test T that does not match T
  becomes a coerced function (as Saxon, one that matches stays as it is,
  a map or array too: the specification wraps every one): T's signature,
  the name and arity of the original, which it calls with the arguments
  converted to T's parameter types, its result converted to T's result
  type (the errors at the call). A function item coerced to the same
  type again stays as it is. In XPath 4.0 (section 3.4.4) Item may have
  fewer parameters than T: it gets the first arguments only. }
function CoerceFunction(E: TLandrixXmlXPathEvaluator; const Item: TLandrixXmlXPathItem;
  const T: TLandrixXmlXPathSequenceType): TLandrixXmlXPathItem;
var
  F, W: TFunctionValue;
begin
  Result := Item;
  if FunctionItemMatches(E, Item, T) then
    Exit;
  W := TFunctionValue.Create;
  InitItem(Result, xikFunction);
  Result.Payload := W;
  W.Kind := fkCoerced;
  W.Target := Item;
  W.CoercedType := T;
  W.CoercedType.Occurrence := xocOne;
  W.FocusNode := -1;
  W.FocusItem := LandrixXmlXPathEmpty;
  W.Arity := LandrixXmlXPathTypePartCount(T) - 1;
  if Item.Kind = xikMap then
  begin
    { anonymous, bound as the map }
    W.Owner := ItemMap(Item).Owner;
    W.ContextOwner := ItemMap(Item).ContextOwner;
    Exit;
  end;
  if Item.Kind = xikArray then
  begin
    W.Owner := ItemArray(Item).Owner;
    W.ContextOwner := ItemArray(Item).ContextOwner;
    Exit;
  end;
  F := ItemFunction(Item);
  W.NamespaceUri := F.NamespaceUri;
  W.Prefix := F.Prefix;
  W.LocalName := F.LocalName;
  W.Owner := F.Owner;
  W.ContextOwner := F.ContextOwner;
end;

{ The call of a coerced function: the arguments converted to the
  parameter types of its function type, the original called with them,
  its result converted to the result type. A long chain of wrappers
  stops cleanly (EnterInner). }
function CallCoerced(E: TLandrixXmlXPathEvaluator; F: TFunctionValue;
  const Args: array of TLandrixXmlXPathSequence): TLandrixXmlXPathSequence;
var
  Values: array of TLandrixXmlXPathSequence;
  I: Integer;
begin
  Values := nil;
  E.EnterInner(@Values);
  Inc(E.FInnerDepth);
  try
    SetLength(Values, Length(Args));
    for I := 0 to Integer(Length(Args)) - 1 do
      Values[I] := E.ConvertTo(Args[I], LandrixXmlXPathTypePart(F.CoercedType, I), FunctionItemName(F), False);
    if ItemArity(F.Target) < Integer(Length(Values)) then
      SetLength(Values, ItemArity(F.Target));
    { a map or array called without the XPath 1.0 conversion: the key or
      position one atomic value }
    if F.Target.Kind <> xikFunction then
      Result := E.CallContainer(F.Target, Values, False)
    else
      Result := E.CallFunctionItem(F.Target, Values);
    Result := E.ConvertTo(Result, LandrixXmlXPathTypePart(F.CoercedType, F.Arity), FunctionItemName(F), False);
  finally
    Dec(E.FInnerDepth);
  end;
end;

{ The call of a partial application: the arguments in the places of the
  placeholders (converted to the parameter types of the partial
  application), the fixed ones in the others, the target called with
  them. A long chain stops cleanly (EnterInner). }
function CallPartial(E: TLandrixXmlXPathEvaluator; F: TFunctionValue;
  const Args: array of TLandrixXmlXPathSequence): TLandrixXmlXPathSequence;
var
  Values: array of TLandrixXmlXPathSequence;
  I: Integer;
  Direct: Boolean;
begin
  Values := nil;
  E.EnterInner(@Values);
  Inc(E.FInnerDepth);
  try
    SetLength(Values, Length(F.Captures));
    { the fixed arguments as copies: a host function may change the
      items of its arguments. An inline function and a built-in one read
      them like the value of a variable: no copy, so a long sequence
      bound to an argument costs nothing per call }
    Direct := (F.Target.Kind = xikFunction) and (ItemFunction(F.Target).Kind in [fkInline, fkBuiltin]);
    for I := 0 to Integer(Length(F.Captures)) - 1 do
      if Direct then
        Values[I] := F.Captures[I]
      else
      begin
        Values[I].Items := Copy(F.Captures[I].Items, 0, F.Captures[I].Count);
        Values[I].Count := F.Captures[I].Count;
      end;
    { the arguments converted to the parameter types of the partial
      application (a target may not look at an argument at all); for a
      map or array unchanged: its call converts the key itself, and in
      XPath 1.0 compatibility mode takes the first item }
    for I := 0 to Integer(Length(Args)) - 1 do
      if F.Target.Kind <> xikFunction then
        Values[F.Placeholders[I]] := Args[I]
      else
        Values[F.Placeholders[I]] := E.ConvertTo(Args[I], F.Signature.Params[I], FunctionItemName(F), False);
    Result := E.CallFunctionItem(F.Target, Values);
  finally
    Dec(E.FInnerDepth);
  end;
end;

{ SequenceType matching: instance of, treat as. }
function TLandrixXmlXPathEvaluator.SequenceMatches(const S: TLandrixXmlXPathSequence;
  const T: TLandrixXmlXPathSequenceType): Boolean;
var
  I: Integer;
begin
  if T.Kind = xtkEmpty then
  begin
    Result := S.Count = 0;
    Exit;
  end;
  if (S.Count > 1) and (FMatchLevel = 0) and (T.Kind in [xtkFunction, xtkMap, xtkArray, xtkChoice, xtkRecord,
    xtkJNode]) then
  begin
    { the items one match: a map or array that several items share is
      read once }
    Inc(FMatchLevel);
    try
      Result := SequenceMatches(S, T);
    finally
      MatchLeave;
    end;
    Exit;
  end;
  case T.Occurrence of
    xocOne: Result := S.Count = 1;
    xocOptional: Result := S.Count <= 1;
    xocOneOrMore: Result := S.Count >= 1;
  else
    Result := True;
  end;
  if T.Kind = xtkAnyItem then
    { every item is one }
    Exit;
  I := 0;
  while Result and (I < S.Count) do
  begin
    case T.Kind of
      { node() is a JNode as well }
      xtkNode: Result := (S.Items[I].Kind = xikNode) and NodeMatches(S.Items[I].Node, T) or
        (S.Items[I].Kind = xikJNode) and (T.KindTest = xktAnyNode);
      xtkJNode: Result := (S.Items[I].Kind = xikJNode) and JNodeMatches(S.Items[I], T);
      xtkAtomic: Result := not (S.Items[I].Kind in LandrixXmlXPathNonAtomicKinds) and
        AtomicKindMatches(S.Items[I].Kind, T.AtomicType);
      xtkFunction: Result := FunctionItemMatches(Self, S.Items[I], T);
      xtkMap, xtkArray: Result := ContainerMatches(Self, S.Items[I], T);
      xtkChoice: Result := ChoiceMatches(S.Items[I], T);
      xtkRecord: Result := RecordMatches(S.Items[I], T);
      { an xs:string or a type derived from it, compared by code points }
      xtkEnum: Result := (BasicKind(S.Items[I].Kind) = xikString) and (S.Items[I].Text = T.LocalName);
    end;
    Inc(I);
  end;
end;

{ the root of Node's tree: its document node, or the node at the top of a
  tree built without one (a namespace node without a parent itself) }
function TLandrixXmlXPathEvaluator.RootOf(Node: Integer): Integer;
begin
  Result := NodePlace(Node);
  if Result < LandrixXmlXPathNamespaceBase then
    TreeOf(Result, Result);
end;

function TLandrixXmlXPathEvaluator.DocumentRootOf(Node: Integer): Integer;
begin
  Result := NodePlace(Node);
  if (Result >= LandrixXmlXPathNamespaceBase) or (TreeOf(Result, Result).Kind[0] <> xnkDocument) then
    Fail('XPDY0050', 'the root of the context node is not a document node ("/")');
end;

function TLandrixXmlXPathEvaluator.CachedEval(Index: Integer; Context: Integer; Position, Size: Integer;
  const ContextItem: TLandrixXmlXPathSequence): TLandrixXmlXPathSequence;
var
  C: TExpressionCache;
  Events: Int64;
begin
  C := TExpressionCache(FCache);
  FBypass := Index;
  { the kept value of a rooted path is that of the evaluator's tree }
  if C.RootOnly[Index] and ((Context >= FTree.Count) or (Context < 0) and Xp40) then
  begin
    Result := Eval(Index, Context, Position, Size, ContextItem);
    Exit;
  end;
  if C.Have[Index] then
  begin
    FBypass := -1;
    Result := C.Values[Index];
    Exit;
  end;
  Events := FVolatileEvents;
  Result := Eval(Index, Context, Position, Size, ContextItem);
  { a value that made new nodes (a user function, a host function, a
    document loaded on first use) or called a volatile function is not
    kept: another evaluation may give another one }
  if FVolatileEvents <> Events then
    Exit;
  { no spare capacity: whoever appends to the value gets a copy }
  if Length(Result.Items) > Result.Count then
    SetLength(Result.Items, Result.Count);
  C.Values[Index] := Result;
  C.Have[Index] := True;
end;

procedure ClearSlot(var Slot: TLandrixXmlXPathSlot);
begin
  Slot.State := xssUnbound;
  Slot.Value := LandrixXmlXPathEmpty;
  Slot.Expression := nil;
  Slot.ContextNode := -1;
  Slot.ErrorCode := '';
  Slot.ErrorMessage := '';
  Slot.ErrorLibCode := xecXPath;
  Slot.ErrorRaised := False;
  Slot.ErrorCoercion := False;
  Slot.DeclaredType.Declared := False;
  Slot.TypeErrorCode := '';
end;

procedure TLandrixXmlXPathEvaluator.SetGlobalCount(Count: Integer);
var
  I: Integer;
begin
  { what is context-free depends on which slots are global }
  FGlobalCount := Count;
  DropKeptNodes;
  FCaches.Clear;
  FCacheTable := nil;
  FCache := FindCache(FExpr);
  SetLength(FGlobals, Count);
  for I := 0 to Count - 1 do
    ClearSlot(FGlobals[I]);
end;

procedure TLandrixXmlXPathEvaluator.SetFrameSize(Size: Integer);
var
  I: Integer;
begin
  SetLength(FFrame, Size);
  for I := 0 to Size - 1 do
    ClearSlot(FFrame[I]);
end;

procedure TLandrixXmlXPathEvaluator.PushFrame(Size: Integer);
var
  I: Integer;
  Frame: TLandrixXmlXPathSlots;
begin
  if Size < 0 then
    raise ELandrixXmlError.CreateCode(xecInvalidArgument, 'PushFrame: negative size');
  { everything that may fail first: the current frame stays if it does }
  if FFrameTop = Length(FFrameStack) then
    SetLength(FFrameStack, 2 * FFrameTop + 8);
  Frame := nil;
  SetLength(Frame, Size);
  for I := 0 to Size - 1 do
    ClearSlot(Frame[I]);
  { the old frame stays alive on the stack (a slot being read keeps a
    pointer into it) }
  FFrameStack[FFrameTop] := FFrame;
  Inc(FFrameTop);
  FFrame := Frame;
end;

procedure TLandrixXmlXPathEvaluator.PopFrame;
begin
  if FFrameTop = 0 then
    raise ELandrixXmlError.CreateCode(xecInvalidOperation, 'PopFrame: no frame was pushed');
  Dec(FFrameTop);
  FFrame := FFrameStack[FFrameTop];
  FFrameStack[FFrameTop] := nil;
end;

procedure TLandrixXmlXPathEvaluator.UnbindFrame;
var
  I: Integer;
begin
  for I := 0 to Integer(Length(FFrame)) - 1 do
    ClearSlot(FFrame[I]);
end;

const
  { the start of the message of MaxDepth and MaxStackBytes errors (raised
    as ELandrixXmlXPathLimitStop) }
  LimitStopText = 'user functions nested';
  { the start of the message of the MaxLazyDepth error }
  LazyStopText = 'variables evaluated within each other';
  { variables whose value is being evaluated when another one is read
    (let $b := $a, $c := $b, ...: one recursion per link; about 30,000
    overflow a 1 MB stack) }
  MaxLazyDepth = 3000;

{ An error from MaxDepth, MaxStackBytes or MaxLazyDepth; not one raised
  by fn:error. It depends on where the evaluation started, so it is not
  kept as the value of a variable. }
function IsLimitStop(E: ELandrixXmlXPathError): Boolean;
var
  Msg: string;

  function StartsWith(const Prefix: string): Boolean;
  begin
    Result := Copy(Msg, 1, Length(Prefix)) = Prefix;
  end;

begin
  Result := E is ELandrixXmlXPathLimitStop;
  if Result or (E is ELandrixXmlXPathRaised) or (E.XPathCode <> 'FOER0000') then
    Exit;
  { every other run-time limit raises FOER0000 with xecLimit (the XSLT
    runtime's MaxTemplateDepth and MaxStackBytes, the evaluator's own
    limits raised again by the XSLT runtime, which keeps xecLimit) }
  Result := E.Code = xecLimit;
  if Result then
    Exit;
  { one that reached here without xecLimit (a new exception, not of the
    class): the
    message still starts with the words of the limit; only the start
    counts, as a message may hold text of the input further on (a
    calendar name of format-date) }
  Msg := Copy(E.Message, Length(E.XPathCode) + 3, MaxInt);
  Result := StartsWith(LimitStopText) or StartsWith(LazyStopText) or
    StartsWith('expressions or ' + LimitStopText);
end;

function TLandrixXmlXPathEvaluator.SlotRef(Slot: Integer): Pointer;
begin
  { FindVariable gives -1 for an unknown name }
  if Slot < 0 then
    raise ELandrixXmlError.CreateCode(xecInvalidArgument, 'Invalid variable slot ' + IntToStr(Slot));
  if Slot < FGlobalCount then
    Result := @FGlobals[Slot]
  else
  begin
    if Slot >= Length(FFrame) then
      Fail('XPDY0002', 'variable slot ' + IntToStr(Slot) + ' is not bound');
    Result := @FFrame[Slot];
  end;
end;

procedure TLandrixXmlXPathEvaluator.BindValue(Slot: Integer; const Value: TLandrixXmlXPathSequence);
var
  P: PSlot;
begin
  P := SlotRef(Slot);
  ClearSlot(P^);
  P^.State := xssValue;
  { a copy: the caller may change the items of Value afterwards, while
    maps and arrays made from the variable share its items }
  P^.Value := OwnSequence(Value);
  if Slot < FGlobalCount then
    DropCachedValues;
end;

procedure TLandrixXmlXPathEvaluator.BindOwnValue(Slot: Integer; const Value: TLandrixXmlXPathSequence);
var
  P: PSlot;
begin
  P := SlotRef(Slot);
  ClearSlot(P^);
  P^.State := xssValue;
  P^.Value := Value;
  if Slot < FGlobalCount then
    DropCachedValues;
end;

procedure TLandrixXmlXPathEvaluator.BindString(Slot: Integer; const Value: TLandrixXmlUtf8);
var
  Bad: Integer;
begin
  if not LandrixXmlValidateUtf8(Value, Bad) then
    raise ELandrixXmlError.CreateAt(xecInvalidUnicode, 'BindString: invalid UTF-8 byte sequence', 0, 0, Bad);
  BindOwnValue(Slot, LandrixXmlXPathStringItem(Value));
end;

{ the slot of a declared variable as a global one: the globals grow to
  the variables of Context, those bound before keep their values }
function TLandrixXmlXPathEvaluator.VariableSlotOf(Context: TLandrixXmlXPathStaticContext;
  const Name: TLandrixXmlUtf8): Integer;
var
  I, Old: Integer;
begin
  Result := -1;
  if Context <> nil then
    Result := Context.VariableSlot(Name);
  if Result < 0 then
    raise ELandrixXmlError.CreateCode(xecInvalidArgument, 'the XPath variable $' + LandrixXmlUtf8ToString(Name) +
      ' is not declared');
  if FEvalNest > 0 then
    raise ELandrixXmlError.CreateCode(xecInvalidOperation, 'an XPath variable is set during an evaluation');
  Old := FGlobalCount;
  if Context.VariableCount <= Old then
    Exit;
  { what is context-free depends on which slots are global }
  FGlobalCount := Context.VariableCount;
  DropKeptNodes;
  FCaches.Clear;
  FCacheTable := nil;
  FCache := FindCache(FExpr);
  SetLength(FGlobals, FGlobalCount);
  for I := Old to FGlobalCount - 1 do
    ClearSlot(FGlobals[I]);
end;

procedure TLandrixXmlXPathEvaluator.SetVariableUtf8(Context: TLandrixXmlXPathStaticContext;
  const Name, Value: TLandrixXmlUtf8);
begin
  BindString(VariableSlotOf(Context, Name), Value);
end;

procedure TLandrixXmlXPathEvaluator.SetVariableW(Context: TLandrixXmlXPathStaticContext;
  const Name: TLandrixXmlUtf8; const Value: TLandrixXmlWide);
begin
  BindString(VariableSlotOf(Context, Name), LandrixXmlWideToUtf8(Value));
end;

procedure TLandrixXmlXPathEvaluator.SetVariable(Context: TLandrixXmlXPathStaticContext;
  const Name: TLandrixXmlUtf8; const Value: string);
begin
  BindString(VariableSlotOf(Context, Name), LandrixXmlStringToUtf8(Value));
end;

procedure TLandrixXmlXPathEvaluator.SetVariableNode(Context: TLandrixXmlXPathStaticContext;
  const Name: TLandrixXmlUtf8; Node: Integer);
var
  Slot: Integer;
begin
  Slot := VariableSlotOf(Context, Name);
  if (Node < 0) or (Node >= NodeNumberLimit(Node)) then
    raise ELandrixXmlError.CreateCode(xecInvalidArgument, 'SetVariableNode: no node of the evaluator');
  BindOwnValue(Slot, LandrixXmlXPathNodeItem(Node));
end;

procedure TLandrixXmlXPathEvaluator.SetVariableResult(Context: TLandrixXmlXPathStaticContext;
  const Name: TLandrixXmlUtf8; Value: TLandrixXmlXPathResult);
var
  I, Slot: Integer;
begin
  Slot := VariableSlotOf(Context, Name);
  if Value = nil then
    raise ELandrixXmlError.CreateCode(xecInvalidArgument, 'SetVariableResult: no result');
  if (Value.FIdentity <> FIdentity) or (Value.FContextIdentity <> FContextIdentity) then
    for I := 0 to Value.FItems.Count - 1 do
      if Value.FItems.Items[I].Kind in LandrixXmlXPathNonAtomicKinds then
        raise ELandrixXmlError.CreateCode(xecInvalidArgument, 'SetVariableResult: the result has nodes or ' +
          'functions of another evaluator or dynamic context');
  BindValue(Slot, Value.FItems);
end;

procedure TLandrixXmlXPathEvaluator.BindLazy(Slot: Integer; Expr: TLandrixXmlXPathExpression; ContextNode: Integer);
var
  P: PSlot;
begin
  P := SlotRef(Slot);
  ClearSlot(P^);
  P^.State := xssLazy;
  P^.Expression := Expr;
  P^.ContextNode := ContextNode;
  if Slot < FGlobalCount then
    DropCachedValues;
end;

procedure TLandrixXmlXPathEvaluator.BindLazyAs(Slot: Integer; Expr: TLandrixXmlXPathExpression;
  ContextNode: Integer; const T: TLandrixXmlXPathSequenceType; const TypeCode: string);
begin
  BindLazy(Slot, Expr, ContextNode);
  PSlot(SlotRef(Slot))^.DeclaredType := T;
  PSlot(SlotRef(Slot))^.TypeErrorCode := TypeCode;
end;

procedure TLandrixXmlXPathEvaluator.EnterExpression(Expr: TLandrixXmlXPathCode;
  out SavedExpr: TLandrixXmlXPathCode; out SavedBase: Integer);
var
  Need, I: Integer;
begin
  SavedExpr := FExpr;
  SavedBase := FLocalBase;
  FExpr := Expr;
  FNodes := Expr.NodeArray;
  Inc(FNesting);
  FCache := FindCache(Expr);
  FLocalBase := FLocalTop;
  Need := Expr.SlotCount - Expr.FirstLocalSlot;
  if Need > 0 then
  begin
    if FLocalTop + Need > Length(FLocals) then
    begin
      SetLength(FLocals, 2 * (FLocalTop + Need) + 8);
      SetLength(FLetBindings, Length(FLocals));
    end;
    for I := FLocalTop to FLocalTop + Need - 1 do
      FLocals[I] := LandrixXmlXPathEmpty;
    Inc(FLocalTop, Need);
  end;
end;

procedure TLandrixXmlXPathEvaluator.LeaveExpression(SavedExpr: TLandrixXmlXPathCode; SavedBase: Integer);
begin
  FLocalTop := FLocalBase;
  Dec(FNesting);
  FExpr := SavedExpr;
  FLocalBase := SavedBase;
  if FExpr <> nil then
    FNodes := FExpr.NodeArray
  else
    FNodes := nil;
  FCache := FindCache(FExpr);
end;

{ A variable: a local slot (for, some, every, let) or a slot of the
  frame or the globals. Small, as every variable read in a recursion goes
  through it: a lazy slot, an error and the rest are in ReadSlot. }
function TLandrixXmlXPathEvaluator.ReadVariable(Slot: Integer): TLandrixXmlXPathSequence;
var
  P: PSlot;
begin
  if Slot >= FExpr.FirstLocalSlot then
  begin
    Result := FLocals[FLocalBase + Slot - FExpr.FirstLocalSlot];
    if Result.Count < 0 then
      Result := ReadLetBinding(FLocalBase + Slot - FExpr.FirstLocalSlot);
    Exit;
  end;
  P := SlotRef(Slot);
  if P^.State = xssValue then
    Result := P^.Value
  else
    Result := ReadSlot(Slot);
end;

{ ReadVariable for a slot of the frame or the globals that has no value
  yet: evaluated (lazy), its kept error, a circular definition }
function TLandrixXmlXPathEvaluator.ReadSlot(Slot: Integer): TLandrixXmlXPathSequence;
var
  P: PSlot;
  SavedExpr: TLandrixXmlXPathCode;
  SavedBase, Node, SavedCurrent: Integer;
  Value: TLandrixXmlXPathSequence;
  Empty: TLandrixXmlXPathSequence;
  SavedPattern, SavedFinal: Boolean;
begin
  P := SlotRef(Slot);
  case P^.State of
    xssValue:
      Result := P^.Value;
    xssLazy:
      begin
        if FLazyDepth + FLetDepth >= MaxLazyDepth then
          raise ELandrixXmlXPathLimitStop.CreateXPathAt(xecLimit, 'FOER0000', LazyStopText + ' deeper than ' +
            IntToStr(MaxLazyDepth), 0, 0);
        P^.State := xssEvaluating;
        Node := P^.ContextNode;
        Empty := LandrixXmlXPathEmpty;
        { current() is the variable's own context item (the document for
          a global, the rule's node for a rule variable, none for -1) }
        SavedCurrent := FCurrentNode;
        FCurrentNode := Node;
        { a variable read in a pattern still has its value as an expression }
        SavedPattern := FPattern;
        SavedFinal := FFinal;
        FPattern := False;
        EnterExpression(CodeOf(P^.Expression), SavedExpr, SavedBase);
        Inc(FLazyDepth);
        try
          try
            if Node >= 0 then
              Value := Eval(FExpr.Root, Node, 1, 1, Empty)
            else
              Value := Eval(FExpr.Root, -1, 0, 0, Empty);
          finally
            Dec(FLazyDepth);
            LeaveExpression(SavedExpr, SavedBase);
            FCurrentNode := SavedCurrent;
            FPattern := SavedPattern;
            FFinal := SavedFinal;
          end;
        except
          on E: ELandrixXmlXPathError do
          begin
            { the slot may have moved if the frame grew: look it up again }
            P := SlotRef(Slot);
            if IsLimitStop(E) then
            begin
              { a limit of the call depth depends on where the variable is
                read first: evaluated again next time }
              P^.State := xssLazy;
              raise;
            end;
            P^.State := xssError;
            P^.ErrorCode := E.XPathCode;
            P^.ErrorMessage := E.Message;
            P^.ErrorLibCode := E.Code;
            P^.ErrorRaised := E is ELandrixXmlXPathRaised;
            P^.ErrorCoercion := E is ELandrixXmlXPathCoercionError;
            FSlotFailure := P^.ErrorMessage;
            raise;
          end;
          on Exception do
          begin
            { not an XPath error: evaluate again next time }
            P := SlotRef(Slot);
            P^.State := xssLazy;
            raise;
          end;
        end;
        P := SlotRef(Slot);
        if P^.DeclaredType.Declared then
        begin
          try
            Value := ConvertTo(Value, P^.DeclaredType, 'variable', (P^.Expression = nil) or
              (P^.Expression.Profile = xppXPath20));
          except
            on E: ELandrixXmlXPathError do
            begin
              P := SlotRef(Slot);
              if IsLimitStop(E) then
              begin
                { a limit of the type check (maps and arrays nested
                  deeper than MaxDepth): checked again next time }
                P^.State := xssLazy;
                raise;
              end;
              P^.State := xssError;
              P^.ErrorCode := E.XPathCode;
              P^.ErrorMessage := E.Message;
              P^.ErrorLibCode := E.Code;
              P^.ErrorRaised := E is ELandrixXmlXPathRaised;
              P^.ErrorCoercion := E is ELandrixXmlXPathCoercionError;
              FSlotFailure := P^.ErrorMessage;
              { the declared type's own code (XTTE0570 of XSLT), except
                for a coercion error and FOTY0013 of atomizing a map or
                function item, which keep theirs }
              if (P^.TypeErrorCode <> '') and not P^.ErrorRaised and (E.Code <> xecLimit) and
                not (E is ELandrixXmlXPathCoercionError) and (E.XPathCode <> 'FOTY0013') then
              begin
                P^.ErrorCode := P^.TypeErrorCode;
                P^.ErrorMessage := P^.TypeErrorCode + ': ' + Copy(E.Message, Length(E.XPathCode) + 3, MaxInt);
                FSlotFailure := P^.ErrorMessage;
                raise ELandrixXmlXPathError.CreateXPathAt(E.Code, P^.ErrorCode,
                  Copy(P^.ErrorMessage, Length(P^.ErrorCode) + 3, MaxInt), 0, 0);
              end;
              raise;
            end;
            on Exception do
            begin
              { not an XPath error: evaluate again next time }
              P := SlotRef(Slot);
              P^.State := xssLazy;
              raise;
            end;
          end;
          P := SlotRef(Slot);
        end;
        P^.State := xssValue;
        P^.Value := Value;
        NoteHeld(Value);
        Result := Value;
      end;
    xssEvaluating:
      begin
        FSlotFailure := 'XTDE0640: circular definition of variable slot ' + IntToStr(Slot);
        Fail('XTDE0640', 'circular definition of variable slot ' + IntToStr(Slot));
        Result := LandrixXmlXPathEmpty;
      end;
    xssError:
      begin
        FSlotFailure := P^.ErrorMessage;
        if P^.ErrorRaised then
          raise ELandrixXmlXPathRaised.CreateXPathAt(P^.ErrorLibCode, P^.ErrorCode,
            Copy(P^.ErrorMessage, Length(P^.ErrorCode) + 3, MaxInt), 0, 0)
        else if P^.ErrorCoercion then
          raise ELandrixXmlXPathCoercionError.CreateXPathAt(P^.ErrorLibCode, P^.ErrorCode,
            Copy(P^.ErrorMessage, Length(P^.ErrorCode) + 3, MaxInt), 0, 0)
        else
          raise ELandrixXmlXPathError.CreateXPathAt(P^.ErrorLibCode, P^.ErrorCode,
            Copy(P^.ErrorMessage, Length(P^.ErrorCode) + 3, MaxInt), 0, 0);
      end;
  else
    Fail('XPDY0002', 'variable slot ' + IntToStr(Slot) + ' is not bound');
    Result := LandrixXmlXPathEmpty;
  end;
end;

procedure TLandrixXmlXPathEvaluator.WriteLocal(Slot: Integer; const Value: TLandrixXmlXPathSequence);
begin
  FLocals[FLocalBase + Slot - FExpr.FirstLocalSlot] := Value;
end;

function TLandrixXmlXPathEvaluator.Xp20: Boolean;
begin
  Result := (FExpr = nil) or (FExpr.Profile = xppXPath20);
end;

function TLandrixXmlXPathEvaluator.Xp40: Boolean;
begin
  Result := (FExpr <> nil) and (FExpr.Profile = xppXPath40);
end;

function TLandrixXmlXPathEvaluator.Xp10: Boolean;
begin
  Result := (FExpr <> nil) and FExpr.XPath10Compatible;
end;

{ S itself if it has at most one item, else its first item }
function FirstOnly(const S: TLandrixXmlXPathSequence): TLandrixXmlXPathSequence;
begin
  if S.Count <= 1 then
    Result := S
  else
    Result := SingleSeq(S.Items[0]);
end;

function TLandrixXmlXPathEvaluator.Number10(const S: TLandrixXmlXPathSequence): TLandrixXmlXPathItem;
var
  A: TLandrixXmlXPathSequence;
begin
  { the first item, atomized: an array of more than one value is no
    single number (XPTY0004), an empty one none (NaN) }
  A := Atomize(FirstOnly(S));
  if A.Count > 1 then
    Fail('XPTY0004', 'a sequence of more than one item is not allowed as a number in XPath 1.0 compatibility ' +
      'mode (an array of ' + IntToStr(A.Count) + ' values)');
  if A.Count = 0 then
    Result := DoubleItem(LandrixXmlDoubleNaN)
  else if A.Items[0].Kind = xikDouble then
    Result := A.Items[0]
  else
    Result := NumberItem(A.Items[0], Xp20);
end;

function TLandrixXmlXPathEvaluator.String10(const S: TLandrixXmlXPathSequence): TLandrixXmlUtf8;
begin
  if S.Count = 0 then
    Result := ''
  else
    Result := StringOf(S.Items[0]);
end;

function TLandrixXmlXPathEvaluator.Operand10(const S: TLandrixXmlXPathSequence): TLandrixXmlXPathItem;
begin
  if S.Count = 0 then
    Result := DoubleItem(LandrixXmlDoubleNaN)
  else if S.Items[0].Kind in [xikArray, xikJNode] then
    { an array or JNode: its one value as a number (NaN for none, XPTY0004 for
      more than one) }
    Result := Number10(SingleSeq(S.Items[0]))
  else
  begin
    Result := S.Items[0];
    if (Result.Kind <> xikDouble) and (Result.Kind in StringKinds + [xikBoolean, xikUntypedAtomic] + IntegerKinds +
      [xikDecimal, xikFloat]) then
      Result := Number10(SingleSeq(Result));
  end;
end;

{ XPath 2.0 section 3.5.2, XPath 1.0 compatibility mode: a single boolean
  operand makes the other its effective boolean value; "<", "<=", ">"
  and ">=" compare every item as fn:number; in a pair a number makes both
  numbers, a string (or two untypedAtomic) both strings, the rest as in
  XPath 2.0, except that values that cannot be compared are unequal }
function TLandrixXmlXPathEvaluator.GeneralCompare10(const A0, B0: TLandrixXmlXPathSequence;
  Op: TLandrixXmlXPathCompare): Boolean;
var
  A, B: TLandrixXmlXPathSequence;
begin
  A := A0;
  B := B0;
  if (A.Count = 1) and (A.Items[0].Kind = xikBoolean) then
    B := BooleanSeq(SequenceBoolean(B))
  else if (B.Count = 1) and (B.Items[0].Kind = xikBoolean) then
    A := BooleanSeq(SequenceBoolean(A));
  A := Atomize(A);
  B := Atomize(B);
  Result := CompareAtomized10(A, B, Op);
end;

{ GeneralCompare10 for atomized operands, after a single boolean has made
  the other operand a boolean. Without temporaries of its own (they are
  in OrderCompare10 and ConvertedPair10): predicates call it once per
  item. }
function TLandrixXmlXPathEvaluator.CompareAtomized10(const A, B: TLandrixXmlXPathSequence;
  Op: TLandrixXmlXPathCompare): Boolean;
var
  I, J: Integer;
  Match: Boolean;
begin
  if Op in [xpcLt, xpcLe, xpcGt, xpcGe] then
  begin
    Result := OrderCompare10(A, B, Op);
    Exit;
  end;
  for I := 0 to A.Count - 1 do
    for J := 0 to B.Count - 1 do
    begin
      { two strings or untypedAtomic values (attribute and element values
        beside strings): ConvertedPair10 would make both strings and
        compare these; here without the copies }
      if (FExpr.Collation = xclCodepoint) and (A.Items[I].Kind in StringKinds + [xikUntypedAtomic]) and
        (B.Items[J].Kind in StringKinds + [xikUntypedAtomic]) then
        Match := Holds(CompareStrings(A.Items[I].Text, B.Items[J].Text), Op)
      else
        Match := ConvertedPair10(A.Items[I], B.Items[J], Op);
      if Match then
      begin
        Result := True;
        Exit;
      end;
    end;
  Result := False;
end;

{ "<", "<=", ">" and ">=" of CompareAtomized10: every item a number once,
  in new sequences (A0 or B0 may be the storage of a variable) }
function TLandrixXmlXPathEvaluator.OrderCompare10(const A0, B0: TLandrixXmlXPathSequence;
  Op: TLandrixXmlXPathCompare): Boolean;
var
  A, B: TLandrixXmlXPathSequence;
  I, J: Integer;
begin
  A := NumbersOf10(A0);
  B := NumbersOf10(B0);
  for I := 0 to A.Count - 1 do
    for J := 0 to B.Count - 1 do
      if ComparePair(A.Items[I], B.Items[J], Op, Xp20, FImplicitTimeZone, FExpr) then
      begin
        Result := True;
        Exit;
      end;
  Result := False;
end;

{ "=" or "!=" on one pair of CompareAtomized10, after its conversions }
function TLandrixXmlXPathEvaluator.ConvertedPair10(const X0, Y0: TLandrixXmlXPathItem;
  Op: TLandrixXmlXPathCompare): Boolean;
var
  X, Y: TLandrixXmlXPathItem;
  StringX, StringY: Boolean;
begin
  X := X0;
  Y := Y0;
  if IsNumeric(X.Kind) or IsNumeric(Y.Kind) then
  begin
    X := Number10(SingleSeq(X));
    Y := Number10(SingleSeq(Y));
  end
  else
  begin
    StringX := X.Kind in StringKinds;
    StringY := Y.Kind in StringKinds;
    if StringX or StringY or (X.Kind = xikUntypedAtomic) and (Y.Kind = xikUntypedAtomic) then
    begin
      if not StringX then
        X := StringItem(xikString, AtomicString(X));
      if not StringY then
        Y := StringItem(xikString, AtomicString(Y));
    end;
  end;
  if FExpr.Collation <> xclCodepoint then
    FoldPair(X, Y, FExpr.Collation);
  Result := ComparePair10(X, Y, Op);
end;

{ "=" or "!=" on one pair: values without an equality between them
  (xs:anyURI or a duration beside a boolean, xs:hexBinary beside
  xs:base64Binary) are unequal, as in Saxon; a date or time value beside
  another type stays a type error (XPTY0004, also as Saxon for two date
  and time types) }
function TLandrixXmlXPathEvaluator.ComparePair10(const X, Y: TLandrixXmlXPathItem;
  Op: TLandrixXmlXPathCompare): Boolean;
const
  Calendar = [xikDate, xikDateTime, xikDateTimeStamp, xikTime, xikGYearMonth .. xikGMonth];
begin
  if (X.Kind in Calendar) or (Y.Kind in Calendar) then
  begin
    Result := ComparePair(X, Y, Op, Xp20, FImplicitTimeZone, FExpr);
    Exit;
  end;
  try
    Result := ComparePair(X, Y, Op, Xp20, FImplicitTimeZone, FExpr);
  except
    on E: ELandrixXmlXPathError do
    begin
      if E.XPathCode <> 'XPTY0004' then
        raise;
      Result := Op = xpcNe;
    end;
  end;
end;

{ fn:number of every item of S, in a new sequence }
function TLandrixXmlXPathEvaluator.NumbersOf10(const S: TLandrixXmlXPathSequence): TLandrixXmlXPathSequence;
var
  I: Integer;
begin
  Result := LandrixXmlXPathEmpty;
  for I := 0 to S.Count - 1 do
    LandrixXmlXPathAppend(Result, Number10(SingleSeq(S.Items[I])));
end;

function TLandrixXmlXPathEvaluator.Argument10(const S: TLandrixXmlXPathSequence;
  const T: TLandrixXmlXPathSequenceType): TLandrixXmlXPathSequence;
begin
  Result := S;
  { a type that allows more than one item keeps them all, xs:numeric*
    too. Saxon difference: numeric-sequence-compatible }
  if not T.Declared or not (T.Occurrence in [xocOne, xocOptional]) then
    Exit;
  Result := FirstOnly(S);
  if T.Kind <> xtkAtomic then
    Exit;
  { XPath 4.0 section 3.4.1 names xs:double only: the string of
    substring('ab', '2') is no xs:numeric }
  if (T.AtomicType = xikDouble) or (T.AtomicType = xikNumeric) and not Xp40 then
    Result := SingleSeq(Number10(Result))
  else if (T.AtomicType = xikString) and ((Result.Count = 0) or not (Result.Items[0].Kind in StringKinds)) then
    Result := LandrixXmlXPathStringItem(String10(Result));
end;

function TLandrixXmlXPathEvaluator.StringOf(const Item: TLandrixXmlXPathItem): TLandrixXmlUtf8;
var
  T: TLandrixXmlXPathTree;
  Base: Integer;
begin
  if Item.Kind <> xikNode then
  begin
    if Item.Kind = xikJNode then
      Result := JNodeString(Item)
    else
      Result := AtomicString(Item);
  end
  else if Item.Node >= LandrixXmlXPathNamespaceBase then
    Result := NamespaceUri(Item.Node)
  else
  begin
    T := TreeOf(Item.Node, Base);
    Result := T.StringValueUtf8(Item.Node - Base);
  end;
end;

procedure TLandrixXmlXPathEvaluator.AtomizeItem(const Item: TLandrixXmlXPathItem;
  var Output: TLandrixXmlXPathSequence);
var
  Base: Integer;
  T: TLandrixXmlXPathTree;
  P: ^TLandrixXmlXPathItem;
begin
  if Item.Kind = xikMap then
    Fail('FOTY0013', 'a map cannot be atomized')
  else if Item.Kind in LandrixXmlXPathFunctionItemKinds then
    Fail('FOTY0013', 'a function item cannot be atomized')
  else if Item.Kind = xikJNode then
    AtomizeJNode(Item, Output)
  else if (Item.Kind = xikNode) and (Item.Node >= LandrixXmlXPathNamespaceBase) then
    LandrixXmlXPathAppend(Output, StringItem(xikString, NamespaceUri(Item.Node)))
  else if Item.Kind = xikNode then
  begin
    { the fields of StringItem written one by one (see AppendNode) }
    T := TreeOf(Item.Node, Base);
    Base := Item.Node - Base;
    if Output.Count = Length(Output.Items) then
      SetLength(Output.Items, 2 * Output.Count + 4);
    P := @Output.Items[Output.Count];
    if T.Kind[Base] in [xnkComment, xnkProcessingInstruction] then
      P^.Kind := xikString
    else
      P^.Kind := xikUntypedAtomic;
    P^.Node := -1;
    P^.Bits := 0;
    P^.Text := T.StringValueUtf8(Base);
    P^.Payload := nil;
    Inc(Output.Count);
  end
  else
    LandrixXmlXPathAppend(Output, Item);
end;

{ fn:data: nodes become their typed value (untypedAtomic, xs:string for
  comments, processing instructions and namespace nodes), arrays that of their members
  (flattened); a map or function item cannot be atomized (FOTY0013). }
function TLandrixXmlXPathEvaluator.Atomize(const S: TLandrixXmlXPathSequence): TLandrixXmlXPathSequence;
var
  I: Integer;
  HasNode: Boolean;
  Memo: Pointer;
begin
  HasNode := False;
  for I := 0 to S.Count - 1 do
    if S.Items[I].Kind in LandrixXmlXPathNonAtomicKinds then
    begin
      HasNode := True;
      Break;
    end;
  if not HasNode then
  begin
    Result := S;
    Exit;
  end;
  { the items in order, an array flattened and atomized item by item as
  they are reached (an array shared within S read once,
  AppendFlattened), so an item that cannot be atomized stops before what
  follows it is read. An array
  whose members are empty adds nothing, so (2, [()]) atomizes to one
  value, also as an operand of arithmetic, where Saxon gives the empty
  sequence when the operand is computed and the array comes after a
  number ((2, [()]) ! . * 2; ([()], 2) ! . * 2 is 4 there too). Saxon
  difference: arith-atomized-array }
  Result := LandrixXmlXPathEmpty;
  SetLength(Result.Items, S.Count);
  Memo := nil;
  try
    for I := 0 to S.Count - 1 do
      if S.Items[I].Kind = xikArray then
        AppendFlattened(Result, S.Items[I], Memo, True)
      else
        AtomizeItem(S.Items[I], Result);
  finally
    FreeFlattenMemo(Memo);
  end;
end;

function TLandrixXmlXPathEvaluator.Regex(const Pattern, Flags: TLandrixXmlUtf8): TLandrixXmlRegex;
begin
  if Xp40 then
    Result := RegexOf(Pattern, Flags, xrmXPath40)
  else
    Result := CompiledRegex(Pattern, Flags, Xp20);
end;

function TLandrixXmlXPathEvaluator.CompiledRegex(const Pattern, Flags: TLandrixXmlUtf8;
  AsXPath20: Boolean): TLandrixXmlRegex;
begin
  { the dialect of the profile: XML Schema 1.0 character classes in XPath 2.0 }
  if AsXPath20 then
    Result := RegexOf(Pattern, Flags, xrmXPath20)
  else
    Result := RegexOf(Pattern, Flags, xrmXPath31);
end;

function TLandrixXmlXPathEvaluator.CompiledRegex40(const Pattern, Flags: TLandrixXmlUtf8): TLandrixXmlRegex;
begin
  Result := RegexOf(Pattern, Flags, xrmXPath40);
end;

const
  { compiled regular expressions kept per evaluator (a power of two) }
  RegexCacheSize = 1024;

function TLandrixXmlXPathEvaluator.RegexOf(const Pattern, Flags: TLandrixXmlUtf8;
  Mode: TLandrixXmlRegexMode): TLandrixXmlRegex;
var
  Key: TLandrixXmlUtf8;
  I, Mask, Slot: Integer;
  Hash: Cardinal;
begin
  case Mode of
    xrmXPath20: Key := '2' + Flags + #0 + Pattern;
    xrmXPath40: Key := '4' + Flags + #0 + Pattern;
  else
    Key := '3' + Flags + #0 + Pattern;
  end;
  Hash := LandrixXmlHashFinish(LandrixXmlHashBytes(PAnsiChar(Key), Length(Key), LandrixXmlHashSalt));
  if Length(FRegexSlots) = 0 then
  begin
    SetLength(FRegexSlots, 2 * RegexCacheSize);
    for I := 0 to Integer(Length(FRegexSlots)) - 1 do
      FRegexSlots[I] := -1;
  end;
  Mask := Integer(Length(FRegexSlots)) - 1;
  Slot := Integer(Hash and Cardinal(Mask));
  while FRegexSlots[Slot] >= 0 do
  begin
    if FRegexKeys[FRegexSlots[Slot]] = Key then
    begin
      Result := TLandrixXmlRegex(FRegexes[FRegexSlots[Slot]]);
      Exit;
    end;
    Slot := (Slot + 1) and Mask;
  end;
  if not LandrixXmlRegexFlagsValid(Flags, Mode) then
    Fail('FORX0001', 'invalid regular expression flags ''' + LandrixXmlEscapeForMessage(Flags, 20) + '''');
  try
    Result := TLandrixXmlRegex.Create(Pattern, Mode, Flags);
  except
    on E: ELandrixXmlError do
    begin
      { a limit of this implementation is no invalid pattern }
      if E.Code = xecUnsupported then
        Fail('FOER0000', 'unsupported regular expression: ' + E.Message);
      if E.Code = xecLimit then
        Fail('FOER0000', 'regular expression beyond the limits: ' + E.Message);
      Fail('FORX0002', 'invalid regular expression: ' + E.Message);
      Result := nil;
      Exit;
    end;
  end;
  { full: start over (no caller keeps a regex across another call) }
  if FRegexes.Count >= RegexCacheSize then
  begin
    FRegexes.Clear;
    FRegexKeys := nil;
    for I := 0 to Integer(Length(FRegexSlots)) - 1 do
      FRegexSlots[I] := -1;
    Slot := Integer(Hash and Cardinal(Mask));
  end;
  if FRegexes.Count = Length(FRegexKeys) then
    SetLength(FRegexKeys, 2 * Integer(FRegexes.Count) + 8);
  FRegexKeys[FRegexes.Count] := Key;
  try
    FRegexes.Add(Result);
  except
    Result.Free;
    raise;
  end;
  { entered only once the list owns it }
  FRegexSlots[Slot] := Integer(FRegexes.Count) - 1;
end;

{ --- evaluation ---------------------------------------------------------------- }

function TLandrixXmlXPathEvaluator.EvaluateSequence(Expr: TLandrixXmlXPathExpression;
  ContextNode: Integer): TLandrixXmlXPathSequence;
begin
  Result := EvaluateShared(Expr, ContextNode);
  { the caller's own copy of the items (they may be kept values or a
    variable's); payloads never change and are shared }
  Result.Items := Copy(Result.Items, 0, Result.Count);
end;

function TLandrixXmlXPathEvaluator.EvaluatePattern(Expr: TLandrixXmlXPathExpression;
  ContextNode: Integer): TLandrixXmlXPathSequence;
var
  SavedPattern, SavedFinal: Boolean;
  SavedCount, SavedMin: Integer;
begin
  { a pattern may be matched while another one is evaluated (a function
    in a predicate that applies templates): the outer one's state and its
    failed nodes are kept (the inner one adds its own after them) }
  SavedPattern := FPattern;
  SavedFinal := FFinal;
  SavedCount := FFailedCount;
  SavedMin := FMinFailed;
  FPattern := True;
  FFinal := True;
  FMinFailed := MaxInt;
  try
    Result := EvaluateSequence(Expr, ContextNode);
  finally
    FPattern := SavedPattern;
    FFinal := SavedFinal;
    FFailedCount := SavedCount;
    FMinFailed := SavedMin;
  end;
end;

function TLandrixXmlXPathEvaluator.ItemString(const Item: TLandrixXmlXPathItem): TLandrixXmlUtf8;
var
  A: TLandrixXmlXPathSequence;
  I: Integer;
begin
  if Item.Kind in [xikArray, xikJNode] then
  begin
    A := Atomize(SingleSeq(Item));
    Result := '';
    for I := 0 to A.Count - 1 do
    begin
      if I > 0 then
        Result := Result + ' ';
      Result := Result + StringOf(A.Items[I]);
    end;
    Exit;
  end;
  if Item.Kind = xikMap then
    Fail('FOTY0013', 'a map cannot be atomized');
  if Item.Kind in LandrixXmlXPathFunctionItemKinds then
    Fail('FOTY0013', 'a function item cannot be atomized');
  Result := StringOf(Item);
end;

function TLandrixXmlXPathEvaluator.ItemStringValue(const Item: TLandrixXmlXPathItem): TLandrixXmlUtf8;
begin
  Result := StringOf(Item);
end;

function TLandrixXmlXPathEvaluator.EffectiveBoolean(const S: TLandrixXmlXPathSequence): Boolean;
begin
  Result := SequenceBoolean(S);
end;

function TLandrixXmlXPathEvaluator.DataOf(const S: TLandrixXmlXPathSequence): TLandrixXmlXPathSequence;
begin
  Result := Atomize(S);
end;

function TLandrixXmlXPathEvaluator.NumberOf(const Item: TLandrixXmlXPathItem): TLandrixXmlXPathItem;
begin
  try
    Result := CastTo(Item, xikDouble, False);
  except
    on E: ELandrixXmlXPathError do
    begin
      if (E.XPathCode <> 'FORG0001') and (E.XPathCode <> 'XPTY0004') then
        raise;
      Result := DoubleItem(LandrixXmlDoubleNaN);
    end;
  end;
end;

function TLandrixXmlXPathEvaluator.SortCompare(const A, B: TLandrixXmlXPathItem; CaseOrder: Integer;
  Total: Boolean): Integer;
var
  NanA, NanB: Boolean;
  X, Y: TLandrixXmlCodePoints;
  LX, LY: TLandrixXmlUtf8;
  I: Integer;
  UpperX, UpperY: Boolean;
begin
  X := nil;
  Y := nil;
  if Total and ((CaseOrder = 0) or not IsStringLike(A.Kind) or not IsStringLike(B.Kind)) then
  begin
    Result := CompareTotal40(A, B, FImplicitTimeZone);
    Exit;
  end;
  NanA := (A.Kind in [xikDouble, xikFloat]) and LandrixXmlDoubleIsNaN(ItemDouble(A));
  NanB := (B.Kind in [xikDouble, xikFloat]) and LandrixXmlDoubleIsNaN(ItemDouble(B));
  if NanA or NanB then
  begin
    if not IsNumeric(A.Kind) or not IsNumeric(B.Kind) then
      FailCompare(A.Kind, B.Kind);
    Result := Ord(NanB) - Ord(NanA);
    Exit;
  end;
  if (CaseOrder <> 0) and IsStringLike(A.Kind) and IsStringLike(B.Kind) and (A.Text <> B.Text) then
  begin
    LX := MapCase(A.Text, False);
    LY := MapCase(B.Text, False);
    if LX <> LY then
    begin
      Result := CompareStrings(LX, LY);
      Exit;
    end;
    X := LandrixXmlUtf8ToCodePoints(A.Text);
    Y := LandrixXmlUtf8ToCodePoints(B.Text);
    for I := 0 to Integer(Length(X)) - 1 do
      if (I < Integer(Length(Y))) and (X[I] <> Y[I]) then
      begin
        { the same character in another case: X's is upper case if
          lowering changes it }
        UpperX := MapCase(LandrixXmlCodePointsToUtf8(X, I, I + 1), False) <> LandrixXmlCodePointsToUtf8(X, I, I + 1);
        UpperY := MapCase(LandrixXmlCodePointsToUtf8(Y, I, I + 1), False) <> LandrixXmlCodePointsToUtf8(Y, I, I + 1);
        { two upper (or two lower) case forms of a letter, such as K and
          the Kelvin sign, do not decide (Saxon keeps them in order) }
        if UpperX <> UpperY then
        begin
          if UpperX = (CaseOrder > 0) then
            Result := -1
          else
            Result := 1;
          Exit;
        end;
      end;
    Result := 0;
    Exit;
  end;
  if CompareAtomic(A, B, xpcLt, False, FImplicitTimeZone) then
    Result := -1
  else if CompareAtomic(B, A, xpcLt, False, FImplicitTimeZone) then
    Result := 1
  else
    Result := 0;
end;

function TLandrixXmlXPathEvaluator.ConvertSequence(const S: TLandrixXmlXPathSequence;
  const T: TLandrixXmlXPathSequenceType; const Name: string): TLandrixXmlXPathSequence;
begin
  if (FExpr <> nil) or (FHostExpression = nil) then
  begin
    Result := ConvertTo(S, T, Name, False);
    Exit;
  end;
  FExpr := FHostExpression.Code;
  try
    Result := ConvertTo(S, T, Name, False);
  finally
    FExpr := nil;
  end;
end;

function TLandrixXmlXPathEvaluator.MergeMapsAs(const Maps, Duplicates: TLandrixXmlXPathSequence):
  TLandrixXmlXPathItem;
var
  SavedExpr: TLandrixXmlXPathCode;
  Options: TLandrixXmlXPathItem;
begin
  { map:merge takes the empty sequence and a function of fewer parameters }
  if (Duplicates.Count = 0) or (Duplicates.Items[0].Kind = xikFunction) and (ItemArity(Duplicates.Items[0]) <> 2) then
    Fail('XPTY0004', 'duplicates is neither a string nor a function with two parameters');
  Options := LandrixXmlXPathMakeMap([StringItem(xikString, 'duplicates')], [Duplicates], Self);
  SavedExpr := FExpr;
  if (FExpr = nil) and (FHostExpression <> nil) then
    FExpr := FHostExpression.Code;
  try
    Result := Unlabeled(MergeMaps(Maps, SingleSeq(Options)));
  finally
    FExpr := SavedExpr;
  end;
end;

function TLandrixXmlXPathEvaluator.CompatibleArgument(const S: TLandrixXmlXPathSequence;
  const T: TLandrixXmlXPathSequenceType): TLandrixXmlXPathSequence;
begin
  Result := Argument10(S, T);
end;

function TLandrixXmlXPathEvaluator.TreeOfNode(Node: Integer; out Base: Integer): TLandrixXmlXPathTree;
begin
  Result := TreeOf(Node, Base);
end;

function TLandrixXmlXPathEvaluator.TreeNumber(Node: Integer): Integer;
var
  Lo, Hi, M: Integer;
begin
  Result := 0;
  if Node < FTree.Count then
    Exit;
  { an error for a namespace node }
  if Node >= LandrixXmlXPathNamespaceBase then
    TreeOf(Node, Lo);
  if FDocCount = 0 then
    Exit;
  Lo := 0;
  Hi := FDocCount - 1;
  while Lo < Hi do
  begin
    M := Lo + (Hi - Lo + 1) div 2;
    if FDocBases[M] <= Node then
      Lo := M
    else
      Hi := M - 1;
  end;
  Result := Lo + 1;
end;

function PatternMismatch(E: ELandrixXmlError): Boolean; forward;

function TLandrixXmlXPathEvaluator.MatchesPattern(Expr: TLandrixXmlXPathExpression; Node: Integer;
  Relative: Boolean): Boolean;
begin
  Result := (Node >= 0) and MatchItem(Expr, Node, FNoItem, Relative);
end;

function TLandrixXmlXPathEvaluator.MatchesFocus(Expr: TLandrixXmlXPathExpression;
  const Focus: TLandrixXmlXPathFocus; Relative: Boolean): Boolean;
begin
  Result := MatchItem(Expr, Focus.Node, Focus.Item, Relative);
end;

{ MatchesFocus for the node Node or, if that is negative, the item Item }
function TLandrixXmlXPathEvaluator.MatchItem(Expr: TLandrixXmlXPathExpression; Node: Integer;
  const Item: TLandrixXmlXPathSequence; Relative: Boolean): Boolean;
var
  Base: Integer;
begin
  { a namespace node from before ClearCache is an error }
  if Node >= LandrixXmlXPathNamespaceBase then
    NamespaceIndex(FNamespaces, Node);
  { the stack budget of the steps and predicates, as for an evaluation
    (MatchPattern recurses once per step) }
  if FEvalNest = 0 then
    if FMaxStackBytes <= 0 then
      FEvalStackBase := nil
    else if FFixedStackBase <> nil then
      FEvalStackBase := FFixedStackBase
    else
      FEvalStackBase := PAnsiChar(@Base);
  Inc(FEvalNest);
  try
    Result := MatchPattern(Expr, Node, Item, Relative);
  finally
    Dec(FEvalNest);
    if FEvalNest = 0 then
      FEvalStackBase := nil;
  end;
end;

{ The node of "." or of the filter on it if the path Index is a predicate
  pattern ("//" and that node, as the XSLT compiler gives a relative
  pattern), else -1 }
function TLandrixXmlXPathEvaluator.DotPattern(Index: Integer): Integer;
var
  Step, X: Integer;
begin
  Result := -1;
  if (FNodes[Index].Kind <> xakPath) or not FNodes[Index].RootStart or (Length(FNodes[Index].Children) <> 2) then
    Exit;
  { most patterns end in a step }
  if FNodes[FNodes[Index].Children[1]].Kind = xakStep then
    Exit;
  Step := FNodes[Index].Children[0];
  if (FNodes[Step].Kind <> xakStep) or (FNodes[Step].Axis <> xaxDescendantOrSelf) or
    (FNodes[Step].NodeTest <> xptAnyNode) or (Length(FNodes[Step].Predicates) > 0) then
    Exit;
  X := FNodes[Index].Children[1];
  while FNodes[X].Kind = xakFilter do
    X := FNodes[X].Children[0];
  if FNodes[X].Kind = xakContextItem then
    Result := FNodes[Index].Children[1];
end;

{ whether Node (or Item, see MatchItem) matches the predicate pattern Index
  (see DotPattern) }
function TLandrixXmlXPathEvaluator.MatchesDot(Index, Node: Integer; const Item: TLandrixXmlXPathSequence): Boolean;
var
  One: TLandrixXmlXPathSequence;
begin
  Result := (Node >= 0) or (Item.Count = 1);
  if not Result or (FNodes[Index].Kind <> xakFilter) then
    Exit;
  Result := MatchesDot(FNodes[Index].Children[0], Node, Item);
  if not Result then
    Exit;
  if Node >= 0 then
    One := LandrixXmlXPathNodeItem(Node)
  else
    One := Item;
  Result := ApplyPredicates(FNodes[Index].Predicates, One, MaxInt).Count = 1;
end;

const
  { the nodes of a step or filter whose predicates were evaluated for
    fewer items are not kept: evaluating it again is cheap, and the nodes
    kept for a parent with many children stay while patterns are matched
    against the few children of other nodes or try the other ancestors
    as context }
  MinKeptWork = 16;

procedure TLandrixXmlXPathEvaluator.DropKeptNodes;
var
  K: Integer;
begin
  for K := 0 to High(FKeptValid) do
  begin
    FKeptValid[K] := False;
    FKeptNodes[K] := nil;
  end;
  FKeptFailed := False;
end;

{ May the nodes of the step or filter Index of the expression being
  evaluated (or of the whole pattern, Index its root) be kept? They
  depend on the context node alone: no local variable, no current(), no
  nondeterministic or dynamic call anywhere in it (the analysis of the
  kept values, Dependencies). Not inside EvaluatePattern (FPattern),
  where a failing predicate is no exception but recorded (AddFailed,
  FMinFailed): nothing is kept and nothing kept is used there. }
function TLandrixXmlXPathEvaluator.KeepsNodes(Index: Integer): Boolean;
var
  C: TExpressionCache;
  Free, Rooted: array of Boolean;
begin
  Free := nil;
  Rooted := nil;
  C := TExpressionCache(FCache);
  Result := not FPattern and (C <> nil);
  if not Result then
    Exit;
  if C.FocusOnly[Index] = 0 then
  begin
    SetLength(Free, Length(FNodes));
    SetLength(Rooted, Length(FNodes));
    if Dependencies(FNodes, Index, FGlobalCount, FExpr.FirstLocalSlot, Free, Rooted) * [xdOther, xdVolatile] = [] then
      C.FocusOnly[Index] := 1
    else
      C.FocusOnly[Index] := 2;
  end;
  Result := C.FocusOnly[Index] = 1;
end;

{ True if the nodes of Index from Context are kept; Found then says
  whether Node is one of them }
function TLandrixXmlXPathEvaluator.FindKept(const Serial: Int64; Index, Context, Node: Integer;
  out Found: Boolean): Boolean;
var
  K, Lo, Hi, M: Integer;
begin
  Result := False;
  Found := False;
  for K := 0 to High(FKeptValid) do
    if FKeptValid[K] and (FKeptContext[K] = Context) and (FKeptIndex[K] = Index) and (FKeptSerial[K] = Serial) then
    begin
      Result := True;
      Lo := 0;
      Hi := FKeptCount[K] - 1;
      while Lo <= Hi do
      begin
        M := Lo + (Hi - Lo) div 2;
        if FKeptNodes[K][M] = Node then
        begin
          Found := True;
          Exit;
        end;
        if FKeptNodes[K][M] < Node then
          Lo := M + 1
        else
          Hi := M - 1;
      end;
      Exit;
    end;
end;

{ Keeps the nodes S of Index from Context, if the evaluation was some
  work (Work: the items its predicates were evaluated for) and they are in
  document order (what a pattern gives but for the nodes of a variable) }
procedure TLandrixXmlXPathEvaluator.KeepNodes(const Serial: Int64; Index, Context: Integer;
  const S: TLandrixXmlXPathSequence; const Work: Int64);
var
  I, K, Slot: Integer;
begin
  if Work < MinKeptWork then
    Exit;
  for I := 0 to S.Count - 1 do
    if (S.Items[I].Kind <> xikNode) or (I > 0) and (S.Items[I].Node <= S.Items[I - 1].Node) then
      Exit;
  { the entry a pattern matched meanwhile made for the same nodes, else
    the next in turn }
  Slot := -1;
  for K := 0 to High(FKeptValid) do
    if FKeptValid[K] and (FKeptContext[K] = Context) and (FKeptIndex[K] = Index) and (FKeptSerial[K] = Serial) then
      Slot := K;
  if Slot < 0 then
  begin
    Slot := FKeptNext;
    FKeptNext := (FKeptNext + 1) mod Length(FKeptValid);
  end;
  { not valid while it is filled }
  FKeptValid[Slot] := False;
  if Length(FKeptNodes[Slot]) < S.Count then
  begin
    FKeptNodes[Slot] := nil;
    SetLength(FKeptNodes[Slot], S.Count);
  end;
  for I := 0 to S.Count - 1 do
    FKeptNodes[Slot][I] := S.Items[I].Node;
  FKeptCount[Slot] := S.Count;
  FKeptSerial[Slot] := Serial;
  FKeptIndex[Slot] := Index;
  FKeptContext[Slot] := Context;
  FKeptValid[Slot] := True;
end;

{ Is Node among the nodes the step or filter Index of the expression
  being evaluated selects from the context node Context? MatchPattern
  asks this for a step or filter with a predicate that may read the
  position, once per candidate node; without more, a template such as
  match="item[position() mod 2 = 0]" would evaluate the step from the
  parent for every item, quadratic in the number of siblings. The nodes
  of an evaluation are kept and answer the next candidates with the same
  expression, step and context node. They are kept only if another
  evaluation is sure to give the same nodes with the same effects:
  - KeepsNodes: the step depends on nothing but its context node. What
    else it may read (global variables, keys, documents, the dynamic
    context) is what the kept values depend on too, and the nodes are
    forgotten with them (DropCachedValues) and with the node numbers
    (DropKeyIndexes);
  - the evaluation ended without an exception and without a volatile
    event (a tree made, a volatile function called through a function
    item, see FVolatileEvents).
  An evaluation that ends with an error meaning "no match"
  (PatternMismatch; MatchPattern then asks EvaluatePattern or says no
  match) ends so again for the next candidate under the same conditions:
  the last such step and context are kept too, and the next candidate
  gets an error of that kind at once. MatchPattern only looks at the kind
  of the error, never at its code or text. Other errors (limits, a
  circular variable) are raised by a new evaluation every time.
  A pattern matched while the step is evaluated (a function in the
  predicate that applies templates) may replace kept nodes; they are
  only read before and written after the evaluation. The serial tells an
  expression from a later one at the same address; trees are only ever
  added, so a node number stays that of its node until ClearCache. }
function TLandrixXmlXPathEvaluator.SelectsKept(Index, Context, Node: Integer): Boolean;
var
  S, One: TLandrixXmlXPathSequence;
  Keep: Boolean;
  Events, Serial, Work: Int64;
  I: Integer;
begin
  Keep := KeepsNodes(Index);
  Serial := FExpr.Serial;
  Work := FPredicateWork;
  if Keep and FindKept(Serial, Index, Context, Node, Result) then
    Exit;
  if Keep and FKeptFailed and (FKeptFailedContext = Context) and (FKeptFailedIndex = Index) and
    (FKeptFailedSerial = Serial) then
    raise ELandrixXmlError.CreateCode(xecConversion, 'a predicate of the pattern failed on a node of this context');
  Events := FVolatileEvents;
  try
    if FNodes[Index].Kind = xakStep then
      S := EvalStep(Index, Context, FNodes[Index].Axis)
    else
    begin
      One := LandrixXmlXPathNodeItem(Context);
      S := Eval(Index, Context, 1, 1, One);
    end;
  except
    on E: ELandrixXmlError do
    begin
      if Keep and (FVolatileEvents = Events) and PatternMismatch(E) then
      begin
        FKeptFailedSerial := Serial;
        FKeptFailedIndex := Index;
        FKeptFailedContext := Context;
        FKeptFailed := True;
      end;
      raise;
    end;
  end;
  Result := False;
  for I := 0 to S.Count - 1 do
    if S.Items[I].Node = Node then
    begin
      Result := True;
      Break;
    end;
  if Keep and (FVolatileEvents = Events) then
    KeepNodes(Serial, Index, Context, S, FPredicateWork - Work);
end;

function TLandrixXmlXPathEvaluator.MatchPattern(Expr: TLandrixXmlXPathExpression; Node: Integer;
  const Item: TLandrixXmlXPathSequence; Relative: Boolean): Boolean;
var
  SavedExpr: TLandrixXmlXPathCode;
  SavedBase, PathIndex, Dot, I, Root: Integer;
  Slow, HasExcept, HasCalls, Keep: Boolean;
  { the right operands of "except" Selects is in }
  Excluding: Integer;
  Events, Serial: Int64;
  S: TLandrixXmlXPathSequence;

  function ParentOf(X: Integer): Integer;
  var
    T: TLandrixXmlXPathTree;
    B: Integer;
  begin
    if X >= LandrixXmlXPathNamespaceBase then
    begin
      Result := NamespaceParent(X);
      Exit;
    end;
    T := TreeOf(X, B);
    Result := T.Parent[X - B];
    if Result >= 0 then
      Inc(Result, B);
  end;

  { xnkAttribute for a namespace node too: both have a parent, but are no
    children of it }
  function KindOf(X: Integer): TLandrixXmlXPathNodeKind;
  var
    B: Integer;
  begin
    if X >= LandrixXmlXPathNamespaceBase then
      Result := xnkAttribute
    else
      Result := TreeOf(X, B).Kind[X - B];
  end;

  function Positional(Step: Integer): Boolean;
  var
    I: Integer;
  begin
    Result := False;
    for I := 0 to Integer(High(FNodes[Step].Predicates)) do
      if MayBePositional(FNodes, FNodes[Step].Predicates[I]) then
        Result := True;
  end;

  { The node test of Step on X, then its
    predicates on X alone (position 1 of 1); a dynamic error in them: no
    match (XSLT 3.0, 5.5.4, as EvaluatePattern keeps the other nodes).
    Below the right operand of "except" that would be a match: raised, so
    that the whole pattern does not match. }
  function Alone(Step, X: Integer): Boolean;
  var
    T: TLandrixXmlXPathTree;
    B, I, Expanded: Integer;
    K: TLandrixXmlXPathNodeKind;
    N: ^TLandrixXmlXPathAstNode;
    One: TLandrixXmlXPathSequence;
  begin
    N := @FNodes[Step];
    if X >= LandrixXmlXPathNamespaceBase then
      Result := NamespaceMatches(Step, X)
    else
    begin
      T := TreeOf(X, B);
      I := X - B;
      K := T.Kind[I];
      case N^.NodeTest of
        xptAnyNode: Result := True;
        xptText: Result := K = xnkText;
        xptComment: Result := K = xnkComment;
        xptProcessingInstruction:
          Result := (K = xnkProcessingInstruction) and ((N^.LocalName = '') or (T.LocalNameUtf8(I) = N^.LocalName));
        xptDocumentNode: Result := K = xnkDocument;
        xptAnyElement: Result := K = xnkElement;
        xptAnyAttribute: Result := K = xnkAttribute;
        xptKindTest: Result := NodeMatches(X, N^.SequenceType);
      else
        { name tests: the principal node kind of the axis }
        if N^.Axis = xaxAttribute then
          Result := K = xnkAttribute
        else
          Result := K = xnkElement;
        if Result then
          case N^.NodeTest of
            xptName:
              begin
                Expanded := T.FindExpandedName(N^.NamespaceUri, N^.LocalName);
                Result := (Expanded >= 0) and (T.ExpandedName[I] = Expanded);
              end;
            xptNamespaceWildcard: Result := T.NamespaceUriUtf8(I) = N^.NamespaceUri;
            xptLocalWildcard: Result := T.LocalNameUtf8(I) = N^.LocalName;
          else
            { * }
          end;
      end;
    end;
    if not Result or (Length(N^.Predicates) = 0) then
      Exit;
    One := LandrixXmlXPathNodeItem(X);
    try
      Result := ApplyPredicates(N^.Predicates, One, MaxInt).Count = 1;
    except
      { limits and circular variables stay errors, as in EvaluatePattern }
      on E: ELandrixXmlError do
        if (Excluding = 0) and PatternMismatch(E) then
          Result := False
        else
          raise;
    end;
  end;

  { SelectsKept. After an error EvaluatePattern decides which nodes still
    match, but it has no root to start from in a tree without document
    node: there the step or filter alone is evaluated as it does it, from
    its context node (kept under an index of its own). Not in the right
    operand of "except". }
  function Among(Index, C, X: Integer): Boolean;
  var
    S, One: TLandrixXmlXPathSequence;
    SavedPattern, SavedFinal, Keep, Failed: Boolean;
    SavedCount, SavedMin, I: Integer;
    Events: Int64;
  begin
    Result := False;
    Failed := False;
    try
      Result := SelectsKept(Index, C, X);
    except
      on E: ELandrixXmlError do
        if (Excluding = 0) and PatternMismatch(E) and (KindOf(RootOf(X)) <> xnkDocument) then
          Failed := True
        else
          raise;
    end;
    if not Failed then
      Exit;
    Keep := KeepsNodes(Index);
    if Keep and FindKept(FExpr.Serial, -2 - Index, C, X, Result) then
      Exit;
    Events := FVolatileEvents;
    SavedPattern := FPattern;
    SavedFinal := FFinal;
    SavedCount := FFailedCount;
    SavedMin := FMinFailed;
    FPattern := True;
    FFinal := True;
    FMinFailed := MaxInt;
    try
      if FNodes[Index].Kind = xakStep then
        S := EvalStep(Index, C, FNodes[Index].Axis)
      else
      begin
        One := LandrixXmlXPathNodeItem(C);
        S := Eval(Index, C, 1, 1, One);
      end;
    finally
      FPattern := SavedPattern;
      FFinal := SavedFinal;
      FFailedCount := SavedCount;
      FMinFailed := SavedMin;
    end;
    Result := False;
    for I := 0 to S.Count - 1 do
      if (S.Items[I].Kind = xikNode) and (S.Items[I].Node = X) then
        Result := True;
    if Keep and (FVolatileEvents = Events) then
      KeepNodes(FExpr.Serial, -2 - Index, C, S, MinKeptWork);
  end;

  { Does X belong to the nodes of the steps 0 to K (X = -1: no node, the
    context of a top node's step)? }
  function Match(K, X: Integer): Boolean;
  var
    Step, P, A: Integer;
    Ok: Boolean;
  begin
    Result := False;
    { one level per step (a/a/a/... with 100,000 steps) }
    if (FEvalStackBase <> nil) and (LandrixXmlStackUsed(FEvalStackBase, @Step) > FMaxStackBytes) then
      raise ELandrixXmlXPathLimitStop.CreateXPathAt(xecLimit, 'FOER0000', 'expressions or ' +
        LimitStopText + ' use more than ' + IntToStr(FMaxStackBytes) + ' bytes of stack', 0, 0);
    if K < 0 then
    begin
      { before the first step: "/" }
      Result := (X >= 0) and (RootOf(X) = X) and (KindOf(X) = xnkDocument);
      Exit;
    end;
    Step := FNodes[PathIndex].Children[K];
    if (FNodes[Step].Axis = xaxDescendantOrSelf) and (FNodes[Step].NodeTest = xptAnyNode) and
      (Length(FNodes[Step].Predicates) = 0) then
    begin
      { never an attribute or a namespace node (the context of a later step
        is a parent) unless it is itself the root of its tree
        (tests/data/xslt pattern-parentless-axes) }
      if (X >= 0) and (KindOf(X) = xnkAttribute) and not (Relative and (ParentOf(X) < 0)) then
        Exit;
      { "//": the leading one of a relative pattern takes any context }
      if Relative and (K = 0) then
      begin
        Result := True;
        Exit;
      end;
      A := X;
      while A >= 0 do
      begin
        if Match(K - 1, A) then
        begin
          Result := True;
          Exit;
        end;
        A := ParentOf(A);
      end;
      Exit;
    end;
    if X < 0 then
      Exit;
    P := ParentOf(X);
    case FNodes[Step].Axis of
      xaxChild:
        if KindOf(X) in [xnkAttribute, xnkDocument] then
          Exit;
      xaxAttribute:
        if (X >= LandrixXmlXPathNamespaceBase) or (KindOf(X) <> xnkAttribute) then
          Exit;
      xaxNamespace:
        if X < LandrixXmlXPathNamespaceBase then
          Exit;
    else
      Slow := True;
      Exit;
    end;
    if P < 0 then
    begin
      { a node without parent: the first step of a relative pattern
        (XSLT 3.0: child-or-top, attribute-or-top, namespace-or-top), the
        node alone as the step's sequence }
      if Relative and (K = 1) then
        Result := Alone(Step, X);
      Exit;
    end;
    { a predicate that may read the position needs the siblings }
    if Positional(Step) then
      Ok := Among(Step, P, X)
    else
      Ok := Alone(Step, X);
    Result := Ok and Match(K - 1, P);
  end;

  { the steps Match understands }
  function Simple(Path: Integer): Boolean;
  var
    I, Step: Integer;
  begin
    Result := (FNodes[Path].Kind = xakPath) and FNodes[Path].RootStart and (Length(FNodes[Path].Children) > 0);
    I := 0;
    while Result and (I < Length(FNodes[Path].Children)) do
    begin
      Step := FNodes[Path].Children[I];
      Result := (FNodes[Step].Kind = xakStep) and ((FNodes[Step].Axis in [xaxChild, xaxAttribute, xaxNamespace]) or
        (FNodes[Step].Axis = xaxDescendantOrSelf) and (FNodes[Step].NodeTest = xptAnyNode) and
        (Length(FNodes[Step].Predicates) = 0));
      Inc(I);
    end;
  end;

  { The patterns Selects understands besides those of Simple: the other
    downward axes, ".", filters, parenthesized unions, "intersect" and
    "except" (HasExcept), and in a pattern with one of these also
    variables, functions and filters with a position (HasCalls). }
  function Structural(Index: Integer): Boolean;
  var
    I: Integer;
  begin
    case FNodes[Index].Kind of
      xakStep:
        Result := FNodes[Index].Axis in [xaxChild, xaxAttribute, xaxNamespace, xaxSelf, xaxDescendant,
          xaxDescendantOrSelf];
      xakContextItem:
        Result := True;
      xakVariable, xakFunction:
        begin
          HasCalls := True;
          Result := True;
        end;
      xakPath, xakUnion, xakIntersectExcept, xakFilter:
        begin
          if FNodes[Index].Kind = xakIntersectExcept then
            HasExcept := True;
          Result := True;
          if FNodes[Index].Kind = xakFilter then
          begin
            if Positional(Index) then
              HasCalls := True;
            Result := Structural(FNodes[Index].Children[0]);
          end
          else
            for I := 0 to Integer(High(FNodes[Index].Children)) do
              if not Structural(FNodes[Index].Children[I]) then
                Result := False;
        end;
    else
      Result := False;
    end;
  end;

  { Do the nodes of the pattern part Index come from a variable or a
    function, whatever the context node? }
  function Called(Index: Integer): Boolean;
  var
    I: Integer;
  begin
    case FNodes[Index].Kind of
      xakVariable, xakFunction:
        Result := True;
      xakFilter:
        Result := Called(FNodes[Index].Children[0]);
      xakUnion, xakIntersectExcept:
        begin
          Result := False;
          for I := 0 to Integer(High(FNodes[Index].Children)) do
            if Called(FNodes[Index].Children[I]) then
              Result := True;
        end;
    else
      Result := False;
    end;
  end;

  { Is X among the nodes the pattern part Index selects from the context
    node C, X itself or an ancestor of it (XSLT 3.0 5.5.3)? Top: the first
    step of a relative path, whose child, attribute and namespace axes
    also select a context node without parent (child-or-top,
    attribute-or-top, namespace-or-top; a namespace node also with a
    position and in except. Saxon difference: namespace-own-pattern). }
  function Selects(Index, C, X: Integer; Top: Boolean): Boolean;

    { is X reached from C by the children First to K of the path? }
    function Reached(K, First: Integer; TopStep: Boolean): Boolean;
    var
      Target, Y: Integer;
    begin
      Target := X;
      if K < First then
      begin
        Result := Target = C;
        Exit;
      end;
      Result := False;
      Y := Target;
      while (Y >= 0) and not Result do
      begin
        if Selects(FNodes[Index].Children[K], Y, Target, TopStep and (K = First)) then
        begin
          X := Y;
          Result := Reached(K - 1, First, TopStep);
          X := Target;
        end;
        Y := ParentOf(Y);
      end;
    end;

  var
    One: TLandrixXmlXPathSequence;
    Alike, IsAttribute: Boolean;
    I: Integer;
  begin
    if (FEvalStackBase <> nil) and (LandrixXmlStackUsed(FEvalStackBase, @I) > FMaxStackBytes) then
      raise ELandrixXmlXPathLimitStop.CreateXPathAt(xecLimit, 'FOER0000', 'expressions or ' +
        LimitStopText + ' use more than ' + IntToStr(FMaxStackBytes) + ' bytes of stack', 0, 0);
    Result := False;
    case FNodes[Index].Kind of
      xakStep:
        begin
          IsAttribute := KindOf(X) = xnkAttribute;
          Alike := False;
          case FNodes[Index].Axis of
            xaxChild:
              begin
                Alike := Top and (C = X) and (ParentOf(X) < 0) and not (KindOf(X) in [xnkAttribute, xnkDocument]);
                if not Alike and (IsAttribute or (ParentOf(X) <> C)) then
                  Exit;
              end;
            xaxAttribute:
              begin
                Alike := Top and (C = X) and (ParentOf(X) < 0);
                if not IsAttribute or (X >= LandrixXmlXPathNamespaceBase) or not Alike and (ParentOf(X) <> C) then
                  Exit;
              end;
            xaxNamespace:
              begin
                Alike := Top and (C = X) and (ParentOf(X) < 0);
                if (X < LandrixXmlXPathNamespaceBase) or not Alike and (ParentOf(X) <> C) then
                  Exit;
              end;
            { an attribute or namespace node with a parent is no descendant,
              and a node is none of itself (Saxon difference:
              pattern-other-axes) }
            xaxDescendant:
              if IsAttribute or (C = X) then
                Exit;
            xaxDescendantOrSelf:
              if IsAttribute and (C <> X) then
                Exit;
          else
            { self }
            if C <> X then
              Exit;
          end;
          { from a namespace node itself (Selected) only a step that asks
            for namespace nodes }
          if Top and (C >= LandrixXmlXPathNamespaceBase) and (FNodes[Index].Axis <> xaxNamespace) and
            (ParentOf(C) >= 0) and not ((FNodes[Index].NodeTest = xptKindTest) and
            (FNodes[Index].SequenceType.KindTest = xktNamespace)) then
            Exit;
          if not Alike and Positional(Index) then
            Result := Among(Index, C, X)
          else
            Result := Alone(Index, X);
        end;
      xakPath:
        begin
          I := Integer(High(FNodes[Index].Children));
          if Relative and FNodes[Index].RootStart and (FNodes[Index].Position = 1) then
            { the "//" before a relative pattern: C is any node }
            Result := Reached(I, 1, Top)
          else if FNodes[Index].RootStart then
          begin
            C := RootOf(X);
            Result := (KindOf(C) = xnkDocument) and Reached(I, 0, False);
          end
          else
            Result := Reached(I, 0, Top);
        end;
      xakContextItem:
        Result := C = X;
      xakUnion:
        for I := 0 to Integer(High(FNodes[Index].Children)) do
          if not Result then
            Result := Selects(FNodes[Index].Children[I], C, X, Top);
      xakIntersectExcept:
        { Op 0 intersect, 1 except }
        if Selects(FNodes[Index].Children[0], C, X, Top) then
        begin
          { an error ends the match: Excluding is not used any more }
          if FNodes[Index].Op = 1 then
            Inc(Excluding);
          Result := Selects(FNodes[Index].Children[1], C, X, Top) = (FNodes[Index].Op = 0);
          if FNodes[Index].Op = 1 then
            Dec(Excluding);
        end;
      xakFilter:
        if Positional(Index) and (not (Top and (C = X) and (ParentOf(X) < 0) and (KindOf(X) <> xnkDocument)) or
          Called(FNodes[Index].Children[0])) then
        begin
          { the position is the one among all nodes selected from C (a node
            without parent, child-or-top, is the only one from itself, but
            not among the nodes of a variable or function) }
          Result := Among(Index, C, X);
        end
        else if Selects(FNodes[Index].Children[0], C, X, Top) then
        begin
          One := LandrixXmlXPathNodeItem(X);
          Result := ApplyPredicates(FNodes[Index].Predicates, One, MaxInt).Count = 1;
        end;
    else
      { a variable or a function }
      One := LandrixXmlXPathNodeItem(C);
      One := Eval(Index, C, 1, 1, One);
      for I := 0 to One.Count - 1 do
        if (One.Items[I].Kind = xikNode) and (One.Items[I].Node = X) then
          Result := True;
    end;
  end;

  { Selects from any node (no attribute but a parentless one; from a
    namespace node for self::namespace-node(), as Saxon: tests/data/xslt
    namespace-patterns) }
  function Selected: Boolean;
  var
    C: Integer;
  begin
    Result := False;
    C := Node;
    while (C >= 0) and not Result do
    begin
      if (KindOf(C) <> xnkAttribute) or (C >= LandrixXmlXPathNamespaceBase) or (ParentOf(C) < 0) then
        Result := Selects(PathIndex, C, Node, True);
      C := ParentOf(C);
    end;
  end;

begin
  Result := False;
  Slow := False;
  Excluding := 0;
  Keep := False;
  Serial := 0;
  EnterExpression(CodeOf(Expr), SavedExpr, SavedBase);
  try
    PathIndex := Expr.Root;
    Dot := -1;
    if Relative then
      Dot := DotPattern(PathIndex);
    if Dot >= 0 then
      try
        Result := MatchesDot(Dot, Node, Item);
      except
        on E: ELandrixXmlError do
          if PatternMismatch(E) then
            Result := False
          else
            raise;
      end
    else if Node < 0 then
      { an item that is no node }
    else if not Simple(PathIndex) then
    begin
      HasExcept := False;
      HasCalls := False;
      { a tree without document node: EvaluatePattern has no root to
        start from }
      if Structural(PathIndex) and (HasExcept or not HasCalls or (KindOf(RootOf(Node)) <> xnkDocument)) then
        try
          Result := Selected;
        except
          { a dynamic error: EvaluatePattern knows which nodes still
            match, as below, where it can decide }
          on E: ELandrixXmlError do
            if PatternMismatch(E) then
              Slow := not HasExcept and (KindOf(RootOf(Node)) = xnkDocument)
            else
              raise;
        end
      else
        Slow := True;
    end
    else
      try
        Result := Match(Integer(High(FNodes[PathIndex].Children)), Node);
      except
        { a dynamic error: EvaluatePattern knows which nodes still match
          (limits and circular variables stay errors) }
        on E: ELandrixXmlError do
          if PatternMismatch(E) then
            Slow := True
          else
            raise;
      end;
    { the nodes of the whole pattern, see below }
    if Slow then
    begin
      Keep := KeepsNodes(PathIndex);
      Serial := FExpr.Serial;
    end;
  finally
    LeaveExpression(SavedExpr, SavedBase);
  end;
  if not Slow then
    Exit;
  { EvaluatePattern from the root gives the same nodes for every
    candidate of the tree: they are kept under the conditions of
    SelectsKept (the whole pattern depends on nothing but the root, no
    exception, no volatile event), so that the pattern is evaluated once
    for the tree, not once per node }
  Root := RootOf(Node);
  if Keep and FindKept(Serial, -1, Root, Node, Result) then
    Exit;
  Result := False;
  Events := FVolatileEvents;
  S := LandrixXmlXPathEmpty;
  try
    S := EvaluatePattern(Expr, Root);
  except
    { an error outside the predicates, such as a document that is not
      there, or "/" and key() in a tree without document node: no match
      (XSLT 3.0, 5.5.4) }
    on E: ELandrixXmlError do
      if not PatternMismatch(E) then
        raise;
  end;
  { not always in document order (a variable's nodes) }
  for I := 0 to S.Count - 1 do
    if (S.Items[I].Kind = xikNode) and (S.Items[I].Node = Node) then
    begin
      Result := True;
      Break;
    end;
  if Keep and (FVolatileEvents = Events) then
    KeepNodes(Serial, -1, Root, S, MinKeptWork);
end;

procedure TLandrixXmlXPathEvaluator.AddFailed(Node: Integer);
begin
  if FFailedCount = Length(FFailed) then
    SetLength(FFailed, 2 * FFailedCount + 16);
  FFailed[FFailedCount] := Node;
  Inc(FFailedCount);
end;

function TLandrixXmlXPathEvaluator.EvaluateShared(Expr: TLandrixXmlXPathExpression;
  ContextNode: Integer): TLandrixXmlXPathSequence;
var
  Empty: TLandrixXmlXPathSequence;
begin
  Empty := LandrixXmlXPathEmpty;
  { a namespace node from before ClearCache is an error }
  if ContextNode >= LandrixXmlXPathNamespaceBase then
    NamespaceIndex(FNamespaces, ContextNode);
  if ContextNode >= 0 then
    Result := EvaluateFocusShared(Expr, ContextNode, 1, 1, Empty)
  else
    Result := EvaluateFocusShared(Expr, -1, 0, 0, Empty);
end;

function TLandrixXmlXPathEvaluator.EvaluateInFocus(Expr: TLandrixXmlXPathExpression;
  const Focus: TLandrixXmlXPathFocus): TLandrixXmlXPathSequence;
begin
  { the caller's own copy of the items (they may be kept values or a
    variable's), counted as the other copies are }
  Result := OwnSequence(EvaluateFocus(Expr, Focus));
end;

function TLandrixXmlXPathEvaluator.EvaluateInFocusShared(Expr: TLandrixXmlXPathExpression;
  const Focus: TLandrixXmlXPathFocus): TLandrixXmlXPathSequence;
var
  G: Integer;
begin
  Result := EvaluateFocus(Expr, Focus);
  { a list that may still grow (a parameter "$list, $x") as it is: a copy
    would be extended by another copy (see EvalSequenceExpr) }
  if Result.Count > 0 then
    for G := 0 to High(FGrown) do
      if (Pointer(FGrown[G].Items) = Pointer(Result.Items)) and (FGrown[G].Count = Result.Count) then
        Exit;
  { no spare room, so that an append to it makes a new array (see
    SharedSequence) }
  Result := SharedSequence(Result);
end;

{ the first number after those of all trees' nodes; for a number of a
  namespace node the first one after these }
function TLandrixXmlXPathEvaluator.NodeNumberLimit(Node: Integer): Int64;
begin
  if Node >= LandrixXmlXPathNamespaceBase + FNamespaces.First then
    Result := Int64(LandrixXmlXPathNamespaceBase) + FNamespaces.First + FNamespaces.Count
  else if FDocCount = 0 then
    Result := FTree.Count
  else
    Result := FDocEnd;
end;

{ EvaluateInFocus without the copy: the focus checked. In XPath 4.0 there
  may be a position without an item (merge-when of XSLT 4.0) and a context
  value of several items. }
function TLandrixXmlXPathEvaluator.EvaluateFocus(Expr: TLandrixXmlXPathExpression;
  const Focus: TLandrixXmlXPathFocus): TLandrixXmlXPathSequence;
var
  Has: Boolean;
  Item: TLandrixXmlXPathSequence;
begin
  Has := (Focus.Node >= 0) or (Focus.Item.Count > 0);
  if (Focus.Node < -1) or (Focus.Item.Count < 0) or (Focus.Item.Count > Length(Focus.Item.Items)) or
    (Focus.Item.Count = 1) and (Focus.Item.Items[0].Kind in [xikNone, xikAnyAtomic]) then
    raise ELandrixXmlError.CreateCode(xecInvalidArgument, 'EvaluateInFocus: not a valid focus');
  if (Focus.Item.Count > 1) and (Expr.Profile <> xppXPath40) or (Focus.Node >= 0) and (Focus.Item.Count > 0) or
    (Focus.Item.Count = 1) and (Focus.Item.Items[0].Kind = xikNode) or
    Has and ((Focus.Position < 1) or (Focus.Position > Focus.Size)) or
    not Has and ((Focus.Position <> 0) or (Focus.Size <> 0)) and ((Expr.Profile <> xppXPath40) or
    (Focus.Position < 1) or (Focus.Position > Focus.Size)) or (Focus.Node >= NodeNumberLimit(Focus.Node)) then
    raise ELandrixXmlError.CreateCode(xecInvalidArgument, 'EvaluateInFocus: not a valid focus');
  { the context item copied: the caller may change it afterwards, while
    a map or array made from "." shares its items }
  Item := OwnSequence(Focus.Item);
  { XPath 4.0: an empty context value, not an absent one (EvalPipeline) }
  if (Item.Count = 0) and (Focus.Item.Items <> nil) then
    SetLength(Item.Items, 1);
  Result := EvaluateFocusShared(Expr, Focus.Node, Focus.Position, Focus.Size, Item);
end;

function TLandrixXmlXPathEvaluator.EvaluateFocusShared(Expr: TLandrixXmlXPathExpression;
  Context, Position, Size: Integer; const ContextItem: TLandrixXmlXPathSequence): TLandrixXmlXPathSequence;
var
  SavedExpr: TLandrixXmlXPathCode;
  SavedBase: Integer;
begin
  { a deep expression tree (nested predicates and calls) recurses once
    per level: the stack budget counts from the outermost evaluation }
  if FEvalNest = 0 then
  begin
    if FMaxStackBytes <= 0 then
      FEvalStackBase := nil
    else if FFixedStackBase <> nil then
      FEvalStackBase := FFixedStackBase
    else
      FEvalStackBase := PAnsiChar(@SavedBase);
  end;
  Inc(FEvalNest);
  try
    EnterExpression(CodeOf(Expr), SavedExpr, SavedBase);
  except
    Dec(FEvalNest);
    if FEvalNest = 0 then
      FEvalStackBase := nil;
    raise;
  end;
  try
    try
      Result := Eval(Expr.Root, Context, Position, Size, ContextItem);
    except
      { errors of the number and string units become XPath errors }
      on E: ELandrixXmlXPathError do
        raise;
      on E: ELandrixXmlError do
        case E.Code of
          xecArithmetic: Fail('FOAR0002', E.Message);
          xecConversion: Fail('FOCA0002', E.Message);
          xecRegex: Fail('FORX0002', E.Message);
        else
          Fail('FOER0000', E.Message);
        end;
    end;
  finally
    Dec(FEvalNest);
    if FEvalNest = 0 then
      FEvalStackBase := nil;
    LeaveExpression(SavedExpr, SavedBase);
  end;
end;

function TLandrixXmlXPathEvaluator.Evaluate(Expr: TLandrixXmlXPathExpression;
  ContextNode: Integer): TLandrixXmlXPathResult;
begin
  { made after the evaluation, which may add trees (a host function
    calling AddTree) }
  Result := LandrixXmlXPathMakeResult(Self, EvaluateSequence(Expr, ContextNode), nil);
end;

function TLandrixXmlXPathEvaluator.EvaluateBoolean(Expr: TLandrixXmlXPathExpression; ContextNode: Integer): Boolean;
begin
  Result := SequenceBoolean(EvaluateShared(Expr, ContextNode));
end;

function TLandrixXmlXPathEvaluator.EvaluateStringW(Expr: TLandrixXmlXPathExpression;
  ContextNode: Integer): TLandrixXmlWide;
begin
  Result := LandrixXmlUtf8ToWide(EvaluateStringUtf8(Expr, ContextNode));
end;

function TLandrixXmlXPathEvaluator.EvaluateString(Expr: TLandrixXmlXPathExpression; ContextNode: Integer): string;
begin
  Result := LandrixXmlUtf8ToString(EvaluateStringUtf8(Expr, ContextNode));
end;

function TLandrixXmlXPathEvaluator.EvaluateStringUtf8(Expr: TLandrixXmlXPathExpression;
  ContextNode: Integer): TLandrixXmlUtf8;
var
  S: TLandrixXmlXPathSequence;
  I: Integer;
begin
  S := LandrixXmlXPathFlattenArrays(Self, EvaluateShared(Expr, ContextNode));
  Result := '';
  for I := 0 to S.Count - 1 do
  begin
    if I > 0 then
      Result := Result + ' ';
    Result := Result + ItemString(S.Items[I]);
  end;
end;

{ Node identity and document order: merges, sorts, removes duplicates.
  Without namespace nodes the numbers are compared. }
procedure TLandrixXmlXPathEvaluator.SortNodes(var S: TLandrixXmlXPathSequence);
var
  I, J, N: Integer;
  T: TLandrixXmlXPathItem;
  Sorted, Mixed: Boolean;
begin
  Sorted := True;
  for I := 1 to S.Count - 1 do
    if S.Items[I].Node <= S.Items[I - 1].Node then
    begin
      Sorted := False;
      Break;
    end;
  { ascending: the last one tells whether there are namespace nodes }
  if Sorted and ((S.Count <= 1) or (S.Items[S.Count - 1].Node < LandrixXmlXPathNamespaceBase)) then
    Exit;
  { the nodes of a reverse axis, nearest first: turned round }
  Sorted := True;
  for I := 1 to S.Count - 1 do
    if S.Items[I].Node >= S.Items[I - 1].Node then
    begin
      Sorted := False;
      Break;
    end;
  if Sorted and (S.Items[0].Node < LandrixXmlXPathNamespaceBase) then
  begin
    for I := 0 to S.Count div 2 - 1 do
    begin
      T := S.Items[I];
      S.Items[I] := S.Items[S.Count - 1 - I];
      S.Items[S.Count - 1 - I] := T;
    end;
    Exit;
  end;
  Mixed := False;
  for I := 0 to S.Count - 1 do
    if S.Items[I].Node >= LandrixXmlXPathNamespaceBase then
    begin
      Mixed := True;
      Break;
    end;
  if Mixed then
  begin
    Sorted := True;
    for I := 1 to S.Count - 1 do
      if CompareNodes(S.Items[I - 1].Node, S.Items[I].Node) >= 0 then
      begin
        Sorted := False;
        Break;
      end;
    if Sorted then
      Exit;
  end;
  { shell sort on the node index }
  N := 1;
  while N < S.Count div 3 do
    N := 3 * N + 1;
  while N >= 1 do
  begin
    for I := N to S.Count - 1 do
    begin
      T := S.Items[I];
      J := I;
      while (J >= N) and (Mixed and (CompareNodes(S.Items[J - N].Node, T.Node) > 0) or
        not Mixed and (S.Items[J - N].Node > T.Node)) do
      begin
        S.Items[J] := S.Items[J - N];
        Dec(J, N);
      end;
      S.Items[J] := T;
    end;
    N := N div 3;
  end;
  J := 0;
  for I := 0 to S.Count - 1 do
    if (J = 0) or (S.Items[I].Node <> S.Items[J - 1].Node) then
    begin
      S.Items[J] := S.Items[I];
      Inc(J);
    end;
  S.Count := J;
end;

{ The nodes of S without the nodes FFailed[First .. Last - 1], in document
  order; the failed nodes may be in any tree (document(), a parameter
  tree), so both lists are sorted and merged. }
function TLandrixXmlXPathEvaluator.WithoutFailed(const S: TLandrixXmlXPathSequence;
  First, Last: Integer): TLandrixXmlXPathSequence;
var
  Failed: array of Integer;
  I, J, K, N, Count, T: Integer;
begin
  { a copy: S may be the storage of a variable }
  Result := LandrixXmlXPathEmpty;
  AppendAll(Result, S);
  if Result.Count = 0 then
    Exit;
  SortNodes(Result);
  Count := Last - First;
  Failed := nil;
  SetLength(Failed, Count);
  for I := 0 to Count - 1 do
    Failed[I] := FFailed[First + I];
  { shell sort, as SortNodes }
  N := 1;
  while N < Count div 3 do
    N := 3 * N + 1;
  while N >= 1 do
  begin
    for I := N to Count - 1 do
    begin
      T := Failed[I];
      J := I;
      while (J >= N) and (CompareNodes(Failed[J - N], T) > 0) do
      begin
        Failed[J] := Failed[J - N];
        Dec(J, N);
      end;
      Failed[J] := T;
    end;
    N := N div 3;
  end;
  J := 0;
  K := 0;
  for I := 0 to Result.Count - 1 do
  begin
    while (K < Count) and (CompareNodes(Failed[K], Result.Items[I].Node) < 0) do
      Inc(K);
    if (K = Count) or (Failed[K] <> Result.Items[I].Node) then
    begin
      Result.Items[J] := Result.Items[I];
      Inc(J);
    end;
  end;
  Result.Count := J;
end;

{ An error in a pattern's predicate that means "no match": a dynamic
  error of the rules, fn:error included. Not what this implementation
  does not support (FOER0000, XPST0017, xecUnsupported and the like) and
  not a circular variable (XTDE0640): these are raised. }
function PatternMismatch(E: ELandrixXmlError): Boolean;
var
  Code: string;
begin
  if E is ELandrixXmlXPathRaised then
    Result := True
  else if E is ELandrixXmlXPathError then
  begin
    Code := ELandrixXmlXPathError(E).XPathCode;
    Result := (Code <> 'XTDE0640') and (Code <> 'FOER0000') and (Code <> 'XPST0017');
  end
  else
    Result := E.Code in [xecArithmetic, xecConversion, xecRegex];
end;

function MayBeNumeric(const Nodes: TLandrixXmlXPathAstNodes; Index: Integer): Boolean; forward;

{ The name of the fn:function-lookup call Index as a literal: see
  LandrixXmlXPathLookupLiteral }
function LookupLiteral(Code: TLandrixXmlXPathCode; const Nodes: TLandrixXmlXPathAstNodes; Index: Integer;
  out NamespaceUri, LocalName: TLandrixXmlUtf8): Boolean;
var
  N: Integer;
  Name: TLandrixXmlXPathItem;
begin
  Result := False;
  NamespaceUri := '';
  LocalName := '';
  if Length(Nodes[Index].Children) = 0 then
    Exit;
  N := Nodes[Index].Children[0];
  if Nodes[N].Kind <> xakFunction then
    Exit;
  try
    if (Nodes[N].Op = Ord(xfnXsQName)) and (Length(Nodes[N].Children) = 1) and
      (Nodes[Nodes[N].Children[0]].Kind = xakString) then
      Name := StringToQName(Nodes[Nodes[N].Children[0]].Text, Code)
    else if (Nodes[N].Op = Ord(xfnQName)) and (Length(Nodes[N].Children) = 2) and
      (Nodes[Nodes[N].Children[0]].Kind = xakString) and (Nodes[Nodes[N].Children[1]].Kind = xakString) then
      Name := MakeQName(Nodes[Nodes[N].Children[0]].Text, Nodes[Nodes[N].Children[1]].Text,
        Code.Profile = xppXPath20)
    else
      Exit;
  except
    on E: ELandrixXmlXPathError do
      Exit;
  end;
  NamespaceUri := ItemQName(Name).NamespaceUri;
  LocalName := ItemQName(Name).LocalName;
  Result := True;
end;

{ True if the value of Index may contain its context item: "." where the
  result is taken from (not in a comparison, an arithmetic operation or a
  path step) }
function MayReturnContext(const Nodes: TLandrixXmlXPathAstNodes; Index: Integer): Boolean;
const
  { the items of the first argument }
  PassOn = [xfnReverse, xfnDistinctValues, xfnSubsequence, xfnData, xfnExactlyOne, xfnZeroOrOne,
    xfnOneOrMore, xfnRemove, xfnUnordered, xfnTrace, xfnHead, xfnTail, xfnFilter, xfnSort];
var
  J, R: Integer;
begin
  Result := False;
  case Nodes[Index].Kind of
    xakContextItem:
      Result := True;
    { an array constructor holds its members, which atomize to their
      items: data([.]) }
    xakSequence, xakArrayConstructor:
      for J := 0 to Integer(High(Nodes[Index].Children)) do
        if MayReturnContext(Nodes, Nodes[Index].Children[J]) then
          Result := True;
    xakIf:
      Result := MayReturnContext(Nodes, Nodes[Index].Children[1]) or
        MayReturnContext(Nodes, Nodes[Index].Children[2]);
    xakFilter, xakTreat, xakCoerce:
      Result := MayReturnContext(Nodes, Nodes[Index].Children[0]);
    { an inner simple map passes on the outer "." if each operand passes
      on its own }
    xakSimpleMap, xakPipeline:
      begin
        Result := True;
        for J := 0 to Integer(High(Nodes[Index].Children)) do
          if not MayReturnContext(Nodes, Nodes[Index].Children[J]) then
            Result := False;
      end;
    xakFor, xakForEach:
      Result := MayReturnContext(Nodes, Nodes[Index].Children[Integer(High(Nodes[Index].Children))]);
    xakLet:
      begin
        { the return expression; a variable of this let: its binding (as
          in MayBeNumeric) }
        R := Nodes[Index].Children[Integer(High(Nodes[Index].Children))];
        J := Integer(High(Nodes[Index].Slots));
        while (J >= 0) and (Nodes[R].Kind = xakVariable) do
        begin
          if Nodes[Index].Slots[J] = Nodes[R].Slot then
            R := Nodes[Index].Children[J];
          Dec(J);
        end;
        Result := MayReturnContext(Nodes, R);
      end;
    xakFunction:
      if Nodes[Index].Op < 0 then
        Result := True
      else if TLandrixXmlXPathFunctionId(Nodes[Index].Op) in PassOn then
        Result := (Length(Nodes[Index].Children) > 0) and MayReturnContext(Nodes, Nodes[Index].Children[0])
      { insert-before: the items of the first and the third argument }
      else if TLandrixXmlXPathFunctionId(Nodes[Index].Op) = xfnInsertBefore then
        Result := (Length(Nodes[Index].Children) = 3) and (MayReturnContext(Nodes, Nodes[Index].Children[0]) or
          MayReturnContext(Nodes, Nodes[Index].Children[2]))
      { a value of a map, a member of an array, a result of a callback }
      else if TLandrixXmlXPathFunctionId(Nodes[Index].Op) in [xfnMapGet, xfnMapForEach, xfnArrayGet, xfnArrayHead,
        xfnArrayFlatten, xfnArrayFoldLeft, xfnArrayFoldRight, xfnApply] then
        Result := True
      { the functions of XPath 4.0 only: taken to be such }
      else if Nodes[Index].Op > Ord(xfnXsENTITIES) then
        Result := True;
    xakVariable:
      { a let binding of "." }
      Result := True;
    { a function item may have taken the focus; a map or array may hold
      it }
    xakDynamicCall, xakLookup, xakDemand:
      Result := True;
  else
    { comparisons, arithmetic, literals, steps, paths, casts, function
      references: no }
  end;
end;

{ MayBeNumeric of the simple map Index up to its operand Last: from the
  last operand back as long as each may pass on the items before }
function MapMayBeNumeric(const Nodes: TLandrixXmlXPathAstNodes; Index, Last: Integer): Boolean;
var
  K: Integer;
begin
  K := Last;
  Result := MayBeNumeric(Nodes, Nodes[Index].Children[K]);
  while not Result and (K > 0) and MayReturnContext(Nodes, Nodes[Index].Children[K]) do
  begin
    Dec(K);
    Result := MayBeNumeric(Nodes, Nodes[Index].Children[K]);
  end;
end;

{ True if the value of Index may be a number (a predicate then compares
  it with the position); only for the predicates of a pattern. }
function MayBeNumeric(const Nodes: TLandrixXmlXPathAstNodes; Index: Integer): Boolean;
const
  Numeric = [xfnCount, xfnSum, xfnAvg, xfnMin, xfnMax, xfnStringLength, xfnNumber, xfnAbs, xfnRound,
    xfnRoundHalfToEven, xfnFloor, xfnCeiling, xfnPosition, xfnLast, xfnIndexOf, xfnStringToCodepoints,
    xfnCompare, xfnXsDecimal, xfnXsInteger, xfnXsDouble, xfnXsFloat, xfnXsNonPositiveInteger .. xfnXsPositiveInteger,
    { the components of dates, times and durations (not the time zones) }
    xfnYearsFromDuration .. xfnSecondsFromDuration, xfnYearFromDateTime .. xfnSecondsFromDateTime,
    xfnYearFromDate .. xfnDayFromDate, xfnHoursFromTime .. xfnSecondsFromTime, xfnMathPi .. xfnMathAtan2,
    xfnXsNumeric, xfnFunctionArity,
    { the results of a callback; function-lookup as a dynamic call }
    xfnForEach, xfnFoldLeft, xfnFoldRight, xfnForEachPair, xfnFunctionLookup, xfnApply,
    { the size, the keys and values of a map; map:find gives an array,
      which atomizes to its members }
    xfnMapSize, xfnMapKeys, xfnMapGet, xfnMapFind, xfnMapForEach,
    { the size and members of an array, arrays (which atomize to their
      members), results of callbacks }
    xfnArraySize .. xfnArraySort,
    { a JSON number, an array of them }
    xfnParseJson, xfnJsonDoc];
  { the items of the first argument (distinct-values and data atomize
    them: untyped values, numbers only if the argument has numbers;
    filter and sort keep some of them) }
  PassOn = [xfnReverse, xfnDistinctValues, xfnSubsequence, xfnData, xfnExactlyOne, xfnZeroOrOne,
    xfnOneOrMore, xfnRemove, xfnUnordered, xfnTrace, xfnHead, xfnTail, xfnFilter, xfnSort];
var
  J, R: Integer;
begin
  case Nodes[Index].Kind of
    { "." too: a pattern's predicates are evaluated on nodes }
    xakGeneralCompare, xakValueCompare, xakAnd, xakOr, xakString, xakCastable, xakUnion, xakSome, xakEvery,
    xakStep, xakEmpty, xakRoot, xakContextItem, xakIntersectExcept, xakNodeCompare, xakInstanceOf,
    { a map raises FOTY0013 when atomized (arrays: below) }
    xakFunctionRef, xakInlineFunction, xakPartialApply, xakMapConstructor, xakConstructor:
      Result := False;
    xakTreat:
      Result := MayBeNumeric(Nodes, Nodes[Index].Children[0]);
    xakPath:
      Result := Nodes[Nodes[Index].Children[Integer(High(Nodes[Index].Children))]].Kind <> xakStep;
    xakIf:
      Result := MayBeNumeric(Nodes, Nodes[Index].Children[1]) or MayBeNumeric(Nodes, Nodes[Index].Children[2]);
    xakLet:
      begin
        { the return expression; a variable of this let: its binding (also
          through a chain of them, which only refers to earlier bindings) }
        R := Nodes[Index].Children[Integer(High(Nodes[Index].Children))];
        J := Integer(High(Nodes[Index].Slots));
        while (J >= 0) and (Nodes[R].Kind = xakVariable) do
        begin
          if Nodes[Index].Slots[J] = Nodes[R].Slot then
            R := Nodes[Index].Children[J];
          Dec(J);
        end;
        Result := MayBeNumeric(Nodes, R);
      end;
    { a filter keeps items of its input }
    xakFilter:
      Result := MayBeNumeric(Nodes, Nodes[Index].Children[0]);
    { a simple map: the items of its last operand, which may pass on
      those of the operands before as "." }
    xakSimpleMap:
      Result := MapMayBeNumeric(Nodes, Index, Integer(High(Nodes[Index].Children)));
    { an array atomizes to the items of its members: data([3]) is a
      number, data([true()]) is not }
    xakSequence, xakArrayConstructor:
      begin
        Result := False;
        for J := 0 to Integer(High(Nodes[Index].Children)) do
          if MayBeNumeric(Nodes, Nodes[Index].Children[J]) then
            Result := True;
      end;
    { xikNone: another type of XPath 4.0 (a choice, an array) }
    xakCast:
      Result := Nodes[Index].AtomicType in IntegerKinds + [xikNone, xikAnyAtomic, xikDecimal, xikDouble, xikFloat,
        xikNumeric];
    xakFunction:
      if Nodes[Index].Op < 0 then
        Result := True
      else if TLandrixXmlXPathFunctionId(Nodes[Index].Op) in PassOn then
        Result := (Length(Nodes[Index].Children) = 0) or MayBeNumeric(Nodes, Nodes[Index].Children[0])
      { insert-before: the items of the first and the third argument }
      else if TLandrixXmlXPathFunctionId(Nodes[Index].Op) = xfnInsertBefore then
        Result := (Length(Nodes[Index].Children) < 3) or MayBeNumeric(Nodes, Nodes[Index].Children[0]) or
          MayBeNumeric(Nodes, Nodes[Index].Children[2])
      { the functions of XPath 4.0 only: taken to be numeric }
      else if Nodes[Index].Op > Ord(xfnXsENTITIES) then
        Result := True
      else
        Result := TLandrixXmlXPathFunctionId(Nodes[Index].Op) in Numeric;
  else
    { numbers, arithmetic, ranges, for, variables and user functions (of
      unknown type): possibly numeric, as Saxon treats them }
    Result := True;
  end;
end;

{ True if Index calls position() or last() of its own focus: not inside
  a predicate or a later step of a path, where the focus is another.
  With Size only what needs the size of the focus: last(), and a function
  that is given the focus (it may call last()). }
function UsesOwnPosition(const Nodes: TLandrixXmlXPathAstNodes; Index: Integer; Size: Boolean): Boolean;
var
  J: Integer;
begin
  { a call, or a reference (position#0 takes the position) }
  Result := (Nodes[Index].Kind in [xakFunction, xakFunctionRef]) and ((Nodes[Index].Op >= 0) and
    ((TLandrixXmlXPathFunctionId(Nodes[Index].Op) = xfnLast) or
    not Size and (TLandrixXmlXPathFunctionId(Nodes[Index].Op) = xfnPosition)) or
    (Nodes[Index].Op < 0) and (xffFocus in Nodes[Index].FunctionFlags));
  { the body of an inline function has no focus, its captures are
    variables }
  if Result or (Nodes[Index].Kind = xakInlineFunction) then
    Exit;
  if Nodes[Index].Kind = xakPath then
  begin
    if not Nodes[Index].RootStart then
      Result := UsesOwnPosition(Nodes, Nodes[Index].Children[0], Size);
    Exit;
  end;
  if Nodes[Index].Kind in [xakSimpleMap, xakPipeline] then
  begin
    Result := UsesOwnPosition(Nodes, Nodes[Index].Children[0], Size);
    Exit;
  end;
  J := 0;
  while not Result and (J < Length(Nodes[Index].Children)) do
  begin
    Result := UsesOwnPosition(Nodes, Nodes[Index].Children[J], Size);
    Inc(J);
  end;
end;

{ True if Index or a node below it calls or refers to fn:function-lookup }
function CallsLookup(const Nodes: TLandrixXmlXPathAstNodes; Index: Integer): Boolean;
var
  J: Integer;
begin
  Result := (Nodes[Index].Kind in [xakFunction, xakFunctionRef]) and (Nodes[Index].Op = Ord(xfnFunctionLookup));
  J := 0;
  while not Result and (J < Length(Nodes[Index].Children)) do
  begin
    Result := CallsLookup(Nodes, Nodes[Index].Children[J]);
    Inc(J);
  end;
  J := 0;
  while not Result and (J < Length(Nodes[Index].Predicates)) do
  begin
    Result := CallsLookup(Nodes, Nodes[Index].Predicates[J]);
    Inc(J);
  end;
end;

{ XPath 4.0: whether a predicate's value V is several numbers (or a
  number and something else, FORG0006) }
function SeveralNumbers(const V: TLandrixXmlXPathSequence): Boolean;
var
  I: Integer;
begin
  Result := (V.Count > 1) and IsNumeric(V.Items[0].Kind);
  if Result then
    for I := 1 to V.Count - 1 do
      if not IsNumeric(V.Items[I].Kind) then
        Fail('FORG0006', 'a predicate gives a number and ' + KindName(V.Items[I].Kind));
end;

{ a predicate's value: a number is a position; Xp40: several numbers are
  positions too }
function PredicateTrue(const V: TLandrixXmlXPathSequence; Pos: Integer; Xp40: Boolean): Boolean;
var
  I: Integer;
begin
  if (V.Count = 1) and IsNumeric(V.Items[0].Kind) then
    Result := NumericEqualsInteger(V.Items[0], Pos)
  else if Xp40 and SeveralNumbers(V) then
  begin
    I := 0;
    while (I < V.Count) and not NumericEqualsInteger(V.Items[I], Pos) do
      Inc(I);
    Result := I < V.Count;
  end
  else
    Result := SequenceBoolean(V);
end;

function IsPositionCall(const Nodes: TLandrixXmlXPathAstNodes; Index: Integer;
  Id: TLandrixXmlXPathFunctionId): Boolean; forward;

{ Whether a predicate consists of variables, number literals and
  arithmetic on them only ($i, $i + 1), in XPath 4.0 also last(), lists
  and ranges of these: its value is the same for every item, and so are
  its errors. }
function FocusFreeNumber(const Nodes: TLandrixXmlXPathAstNodes; Index: Integer; Xp40: Boolean): Boolean;
var
  J: Integer;
begin
  Result := (Nodes[Index].Kind in [xakVariable, xakInteger, xakDecimal, xakDouble]) or
    (Xp40 and IsPositionCall(Nodes, Index, xfnLast));
  if Result or not ((Nodes[Index].Kind in [xakArithmetic, xakNegate, xakUnaryPlus]) or
    (Xp40 and (Nodes[Index].Kind in [xakSequence, xakRange]))) then
    Exit;
  Result := Length(Nodes[Index].Children) > 0;
  J := 0;
  while Result and (J < Length(Nodes[Index].Children)) do
  begin
    Result := FocusFreeNumber(Nodes, Nodes[Index].Children[J], Xp40);
    Inc(J);
  end;
end;

{ The position from 1 to Count a number is equal to; 0 if it is none
  (a fraction, NaN, out of range). }
function PositionOfNumber(const Item: TLandrixXmlXPathItem; Count: Integer): Integer;
var
  Lo, Hi, Mid: Integer;
  Below: Boolean;
begin
  Lo := 1;
  Hi := Count;
  while Lo < Hi do
  begin
    Mid := Lo + (Hi - Lo) div 2;
    if Item.Kind in [xikDouble, xikFloat] then
      Below := LandrixXmlDoubleCompare(LandrixXmlDoubleFromInt64(Mid), ItemDouble(Item)) < 0
    else
      Below := LandrixXmlDecimalCompare(LandrixXmlDecimalFromInt64(Mid), ItemDecimal(Item)) < 0;
    if Below then
      Lo := Mid + 1
    else
      Hi := Mid;
  end;
  if (Count > 0) and NumericEqualsInteger(Item, Lo) then
    Result := Lo
  else
    Result := 0;
end;

{ The position a predicate asks for as an integer literal ([2]); 0 if
  it is none. }
function LiteralPosition(const Nodes: TLandrixXmlXPathAstNodes; Index: Integer): Int64;
begin
  { treat as keeps the value (or raises XPDY0050) }
  while Nodes[Index].Kind = xakTreat do
    Index := Nodes[Index].Children[0];
  { xs:integer(1) too }
  if (Nodes[Index].Kind = xakFunction) and (Nodes[Index].Op >= 0) and
    (TLandrixXmlXPathFunctionId(Nodes[Index].Op) = xfnXsInteger) and (Length(Nodes[Index].Children) = 1) then
    Index := Nodes[Index].Children[0];
  if (Nodes[Index].Kind <> xakInteger) or not LandrixXmlDecimalTryToInt64(Nodes[Index].Decimal, Result) then
    Result := 0;
end;

function IsPositionCall(const Nodes: TLandrixXmlXPathAstNodes; Index: Integer; Id: TLandrixXmlXPathFunctionId): Boolean;
begin
  Result := (Nodes[Index].Kind = xakFunction) and (Nodes[Index].Op = Ord(Id)) and (Length(Nodes[Index].Children) = 0);
end;

{ How many items of an axis a first predicate can keep, as it keeps
  only the first ones and does not ask for their number (last()): [k],
  [position() = k], [position() < k], [position() <= k] (also with
  eq/lt/le and the operands swapped); 0 if it is none of these. }
function PositionLimit(const Nodes: TLandrixXmlXPathAstNodes; Index: Integer): Int64;
var
  L, R: Integer;
  Op: TLandrixXmlXPathCompare;
  K: Int64;
begin
  Result := LiteralPosition(Nodes, Index);
  if Result > 0 then
    Exit;
  Result := 0;
  if not (Nodes[Index].Kind in [xakGeneralCompare, xakValueCompare]) or (Length(Nodes[Index].Children) <> 2) then
    Exit;
  L := Nodes[Index].Children[0];
  R := Nodes[Index].Children[1];
  Op := TLandrixXmlXPathCompare(Nodes[Index].Op);
  if IsPositionCall(Nodes, R, xfnPosition) then
  begin
    { k = position(), k > position(), k >= position() }
    L := Nodes[Index].Children[1];
    R := Nodes[Index].Children[0];
    case Op of
      xpcGt: Op := xpcLt;
      xpcGe: Op := xpcLe;
      xpcLt, xpcLe: Exit;
    else
      { = stays =, != limits nothing (below) }
    end;
  end;
  if not IsPositionCall(Nodes, L, xfnPosition) then
    Exit;
  K := LiteralPosition(Nodes, R);
  if K <= 0 then
    Exit;
  case Op of
    xpcEq, xpcLe: Result := K;
    xpcLt: Result := K - 1;
  else
    { !=, > and >= keep later items }
  end;
end;

{ Whether a first predicate keeps only the last item: [last()],
  [position() = last()] (eq too, either order). }
function LastOnly(const Nodes: TLandrixXmlXPathAstNodes; Index: Integer): Boolean;
var
  L, R: Integer;
begin
  Result := IsPositionCall(Nodes, Index, xfnLast);
  if Result or not (Nodes[Index].Kind in [xakGeneralCompare, xakValueCompare]) or
    (Length(Nodes[Index].Children) <> 2) or (Nodes[Index].Op <> Ord(xpcEq)) then
    Exit;
  L := Nodes[Index].Children[0];
  R := Nodes[Index].Children[1];
  Result := IsPositionCall(Nodes, L, xfnPosition) and IsPositionCall(Nodes, R, xfnLast) or
    IsPositionCall(Nodes, L, xfnLast) and IsPositionCall(Nodes, R, xfnPosition);
end;

{ Removes the items of a pattern from the node FailAt on (patterns use
  forward axes, so node order is axis order), or all of them; on the
  last step of a branch they count as failed. }
procedure TLandrixXmlXPathEvaluator.CutAfterFailure(var S: TLandrixXmlXPathSequence; FailAt: Integer;
  All, Final: Boolean);
var
  I, J: Integer;
begin
  J := 0;
  for I := 0 to S.Count - 1 do
    if not All and (S.Items[I].Node < FailAt) then
    begin
      S.Items[J] := S.Items[I];
      Inc(J);
    end
    else if Final then
      AddFailed(S.Items[I].Node);
  S.Count := J;
end;

{ The items of S whose positions are among the numbers Positions, in the
  order of S }
function ItemsAt(const S, Positions: TLandrixXmlXPathSequence): TLandrixXmlXPathSequence;
var
  Wanted: array of Boolean;
  I, Pos: Integer;
begin
  Result := LandrixXmlXPathEmpty;
  Wanted := nil;
  SetLength(Wanted, S.Count);
  for I := 0 to S.Count - 1 do
    Wanted[I] := False;
  for I := 0 to Positions.Count - 1 do
  begin
    Pos := PositionOfNumber(Positions.Items[I], S.Count);
    if Pos > 0 then
      Wanted[Pos - 1] := True;
  end;
  for I := 0 to S.Count - 1 do
    if Wanted[I] then
      LandrixXmlXPathAppend(Result, S.Items[I]);
end;

{ In a pattern, a predicate failing on an item makes the positions of
  the items after it unknown (FailAt, the first such node; InputFailedAt
  for the input of a filter, MaxInt if none). A later predicate that may
  use the position then sees, as Saxon, which counts a candidate's
  position over the items before it: [k] the k-th item if it comes
  before FailAt (the positions are known again after it) and no item
  otherwise; a predicate calling last() no item (the size is unknown);
  one calling position(), or another number, only the items before
  FailAt (case pattern-position-after-failure). }
function TLandrixXmlXPathEvaluator.ApplyPredicates(const Predicates: array of Integer;
  const Input: TLandrixXmlXPathSequence; InputFailedAt: Integer): TLandrixXmlXPathSequence;
var
  P, I, Pos, Size, FailAt, Before: Integer;
  K: Int64;
  Current, Next, Value: TLandrixXmlXPathSequence;
  Keep, Pattern, Final, Own, OwnSize, Several: Boolean;
  Ctx: TLandrixXmlXPathSequence;
begin
  Current := Input;
  Several := Xp40;
  { a pattern's own predicates: what they contain is evaluated as usual }
  Pattern := FPattern;
  Final := FFinal;
  FPattern := False;
  FailAt := InputFailedAt;
  try
    for P := 0 to Integer(High(Predicates)) do
    begin
      Own := Pattern and (FailAt < MaxInt) and UsesOwnPosition(FNodes, Predicates[P], False);
      OwnSize := Own and UsesOwnPosition(FNodes, Predicates[P], True);
      { fn:function-lookup anywhere in it (whatever it looks up): only the
        items before FailAt, as Saxon }
      if Pattern and (FailAt < MaxInt) and (Own or MayBeNumeric(FNodes, Predicates[P]) or
        CallsLookup(FNodes, Predicates[P])) then
      begin
        { a new sequence: Current may be Input, the storage of a variable }
        Next := LandrixXmlXPathEmpty;
        AppendAll(Next, Current);
        Current := Next;
        K := LiteralPosition(FNodes, Predicates[P]);
        Before := 0;
        for I := 0 to Current.Count - 1 do
          if Current.Items[I].Node < FailAt then
            Inc(Before);
        if OwnSize or (K > Before) then
          CutAfterFailure(Current, FailAt, True, Final)
        else if K > 0 then
          FailAt := MaxInt
        else
          CutAfterFailure(Current, FailAt, False, Final);
      end;
      { [k] and [last()] outside a pattern: the item at that position,
        without evaluating the predicate for every item (a filter on a
        long sequence, such as $codes[last()]); not through treat as,
        which may raise XPDY0050 }
      if not Pattern and (FNodes[Predicates[P]].Kind <> xakTreat) then
      begin
        K := LiteralPosition(FNodes, Predicates[P]);
        if (K = 0) and IsPositionCall(FNodes, Predicates[P], xfnLast) then
          K := Current.Count;
        if K > 0 then
        begin
          Next := LandrixXmlXPathEmpty;
          if K <= Current.Count then
            LandrixXmlXPathAppend(Next, Current.Items[Integer(K - 1)]);
          Current := Next;
          Continue;
        end;
      end;
      { [$i], [$i + 1] outside a pattern: evaluated once, as its value
        does not depend on the item (a loop over a long sequence, such
        as $digits[$i + 1] for every $i, would take quadratic time) }
      if not Pattern and (Current.Count > 0) and FocusFreeNumber(FNodes, Predicates[P], Several) then
      begin
        Ctx := SingleSeq(Current.Items[0]);
        Value := Eval(Predicates[P], Current.Items[0].Node, 1, Current.Count, Ctx);
        if (Value.Count = 1) and IsNumeric(Value.Items[0].Kind) then
        begin
          Pos := PositionOfNumber(Value.Items[0], Current.Count);
          Next := LandrixXmlXPathEmpty;
          if Pos > 0 then
            LandrixXmlXPathAppend(Next, Current.Items[Pos - 1]);
          Current := Next;
        end
        else if Several and SeveralNumbers(Value) then
          Current := ItemsAt(Current, Value)
        else if not SequenceBoolean(Value) then
          Current := LandrixXmlXPathEmpty;
        Continue;
      end;
      Next := LandrixXmlXPathEmpty;
      Size := Current.Count;
      Inc(FPredicateWork, Size);
      { "@attribute op value" with a value that is the same for every
        item: the items from Before on are left to the loop below }
      Before := 0;
      if not Pattern and (FCache <> nil) and (TExpressionCache(FCache).CompareAttribute[Predicates[P]] >= 0) then
        Before := AttributePredicate(Predicates[P], Current, Next);
      for I := Before to Size - 1 do
      begin
        { the input is in axis order (nearest first on reverse axes) }
        Pos := I + 1;
        Ctx := SingleSeq(Current.Items[I]);
        if not Pattern then
          Keep := PredicateTrue(Eval(Predicates[P], Current.Items[I].Node, Pos, Size, Ctx), Pos, Several)
        else
        begin
          { an error: the item does not match the pattern }
          Keep := False;
          try
            if PredicateTrue(Eval(Predicates[P], Current.Items[I].Node, Pos, Size, Ctx), Pos, Several) then
              Keep := True;
          except
            on E: ELandrixXmlError do
              if PatternMismatch(E) then
              begin
                if Current.Items[I].Node < FailAt then
                  FailAt := Current.Items[I].Node;
                if Final then
                  AddFailed(Current.Items[I].Node);
              end
              else
                raise;
          end;
        end;
        if Keep then
          LandrixXmlXPathAppend(Next, Current.Items[I]);
      end;
      Current := Next;
    end;
    { what is still unknown after the last predicate, for a filter around }
    if Pattern and (FailAt < FMinFailed) then
      FMinFailed := FailAt;
  finally
    FPattern := Pattern;
    FFinal := Final;
  end;
  Result := Current;
end;

{ --- indexes of the steps "name[@attribute = value]" --------------------- }

const
  { fewer or more children of that name: the step is evaluated as usual
    (the upper limit keeps the table size below MaxInt) }
  MinKeyedChildren = 16;
  MaxKeyedChildren = 1 shl 28;
  { more indexes than that in one evaluator: start again }
  MaxKeyIndexes = 4096;

function TKeyIndex.Find(const Value: TLandrixXmlUtf8; Add: Boolean): Integer;
var
  H, Mask: Integer;
begin
  Mask := Integer(Length(Table)) - 1;
  if Value = '' then
    H := Integer(LandrixXmlHashSeed and Cardinal(Mask))
  else
    H := Integer(LandrixXmlHashBytes(PAnsiChar(Value), Length(Value), LandrixXmlHashSeed) and Cardinal(Mask));
  while Table[H] <> 0 do
  begin
    Result := Table[H] - 1;
    if Values[Result] = Value then
      Exit;
    H := (H + 1) and Mask;
  end;
  Result := -1;
  if not Add then
    Exit;
  { the table has more slots than children, Values one per child }
  Result := ValueCount;
  Inc(ValueCount);
  Values[Result] := Value;
  FirstOf[Result] := -1;
  LastOf[Result] := -1;
  Marks[Result] := False;
  Table[H] := Result + 1;
end;

procedure TLandrixXmlXPathEvaluator.DropKeyIndexes;
begin
  DropKeptNodes;
  if FKeyIndexes <> nil then
    FKeyIndexes.Clear;
  FKeyTable := nil;
end;

{ The index of the children (Deep: descendants) named ChildName of Parent
  by their attribute AttributeName, built on first use (Deep: on the
  second one, or with Build). }
function TLandrixXmlXPathEvaluator.FindKeyIndex(Parent, ChildName, AttributeName: Integer;
  Deep, Build: Boolean): TObject;
var
  H, Mask, I, Count, Local, Base: Integer;
  X: TKeyIndex;
  T: TLandrixXmlXPathTree;

  function Slot: Integer;
  begin
    Result := Integer((Cardinal(Parent) xor (Cardinal(ChildName) shl 11) xor (Cardinal(AttributeName) shl 21)) and
      Cardinal(Mask));
  end;

  { the first (I < 0) and the next element of that name }
  function Next(I: Integer): Integer;
  var
    Last: Integer;
  begin
    if Deep then
    begin
      Last := T.SubtreeEnd[Local];
      if I < 0 then
        I := Local;
      repeat
        Inc(I);
      until (I > Last) or (T.Kind[I] = xnkElement) and (T.ExpandedName[I] = ChildName);
      if I > Last then
        I := -1;
    end
    else
    begin
      if I < 0 then
        I := T.FirstChild(Local)
      else
        I := T.NextSibling[I];
      while (I >= 0) and not ((T.Kind[I] = xnkElement) and (T.ExpandedName[I] = ChildName)) do
        I := T.NextSibling[I];
    end;
    Result := I;
  end;

  { fills X }
  procedure Fill;
  var
    I, J, A, K, Count, Size: Integer;
  begin
    X.Built := True;
    T := TreeOf(Parent, Base);
    Local := Parent - Base;
    Count := 0;
    I := Next(-1);
    while I >= 0 do
    begin
      Inc(Count);
      I := Next(I);
    end;
    if (Count < MinKeyedChildren) or (Count > MaxKeyedChildren) then
      Exit;
    Size := 64;
    while Size < 2 * Count do
      Size := 2 * Size;
    SetLength(X.Table, Size);
    for I := 0 to Size - 1 do
      X.Table[I] := 0;
    SetLength(X.Values, Count);
    SetLength(X.FirstOf, Count);
    SetLength(X.LastOf, Count);
    SetLength(X.Marks, Count);
    SetLength(X.Nodes, Count);
    SetLength(X.NextOf, Count);
    J := 0;
    I := Next(-1);
    while I >= 0 do
    begin
      A := I + 1;
      while (A <= I + T.AttributeCount[I]) and
        not ((T.Kind[A] = xnkAttribute) and (T.ExpandedName[A] = AttributeName)) do
        Inc(A);
      if A <= I + T.AttributeCount[I] then
      begin
        K := X.Find(T.StringValueUtf8(A), True);
        X.Nodes[J] := I + Base;
        X.NextOf[J] := -1;
        if X.LastOf[K] >= 0 then
          X.NextOf[X.LastOf[K]] := J
        else
          X.FirstOf[K] := J;
        X.LastOf[K] := J;
        Inc(J);
      end;
      I := Next(I);
    end;
    X.Indexed := True;
  end;

begin
  if Length(FKeyTable) = 0 then
    SetLength(FKeyTable, 64);
  Mask := Integer(Length(FKeyTable)) - 1;
  H := Slot;
  while FKeyTable[H] <> nil do
  begin
    X := TKeyIndex(FKeyTable[H]);
    if (X.Parent = Parent) and (X.ChildName = ChildName) and (X.AttributeName = AttributeName) and
      (X.Deep = Deep) then
    begin
      if not X.Built then
        Fill;
      Result := X;
      Exit;
    end;
    H := (H + 1) and Mask;
  end;
  if FKeyIndexes.Count >= MaxKeyIndexes then
  begin
    DropKeyIndexes;
    SetLength(FKeyTable, 64);
    Mask := 63;
    H := Slot;
  end;
  X := TKeyIndex.Create;
  FKeyIndexes.Add(X);
  FKeyTable[H] := X;
  Result := X;
  X.Parent := Parent;
  X.ChildName := ChildName;
  X.AttributeName := AttributeName;
  X.Deep := Deep;
  X.Built := False;
  X.Indexed := False;
  X.ValueCount := 0;
  if Build or not Deep then
    Fill;
  { at most half full }
  if 2 * FKeyIndexes.Count > Length(FKeyTable) then
  begin
    Count := 2 * Integer(Length(FKeyTable));
    FKeyTable := nil;
    SetLength(FKeyTable, Count);
    Mask := Count - 1;
    for I := 0 to Integer(FKeyIndexes.Count) - 1 do
    begin
      X := TKeyIndex(FKeyIndexes[I]);
      Parent := X.Parent;
      ChildName := X.ChildName;
      AttributeName := X.AttributeName;
      H := Slot;
      while FKeyTable[H] <> nil do
        H := (H + 1) and Mask;
      FKeyTable[H] := X;
    end;
  end;
end;

{ The number of the name of step Index in Tree (-1: no node of the tree
  has it), looked up once per tree and kept while the step meets the same
  tree: a step in a predicate or after another step is evaluated once per
  node. A name the tree does not have is not kept (a tree being built may
  get it). }
function TLandrixXmlXPathEvaluator.StepName(Index: Integer; Tree: TLandrixXmlXPathTree; Base: Integer): Integer;
var
  C: TExpressionCache;
begin
  C := TExpressionCache(FCache);
  if (C <> nil) and (C.NameTree[Index] = Base) and (C.NameSerial[Index] = FNameSerial) then
  begin
    Result := C.NameId[Index];
    Exit;
  end;
  Result := Tree.FindExpandedName(FNodes[Index].NamespaceUri, FNodes[Index].LocalName);
  if (C <> nil) and (Result >= 0) then
  begin
    C.NameTree[Index] := Base;
    C.NameSerial[Index] := FNameSerial;
    C.NameId[Index] := Result;
  end;
end;

{ The predicate P, a general comparison of an attribute step, name() or
  local-name() with a value that does not depend on the focus (see TExpressionCache.CompareAttribute),
  on the items of Current: appends the items it keeps to Kept and returns
  how many items it has decided, from the first on (the others are left
  to the caller: an item that is no node, for which the step is an
  error, and what follows it). The value is evaluated once, for the first
  item, where the usual evaluation evaluates it too (so an error in it is
  raised as before), and the first item is decided as EvalGeneralCompare
  decides it. For the other items the attributes are read from the tree
  and compared with the same routines as there, in the same operand
  order, so the results and the errors of a comparison are the same. Only
  the first item is decided here if the evaluation of the value made a
  tree or called a volatile function not flagged xffStable (another
  evaluation may give another value) and, in XPath 1.0 compatibility mode, if the value is a
  single boolean (then the attributes are compared as a boolean, not by
  their values). For name() and local-name() the result for a name is
  kept in Known, so a name is compared once and not once per item. }
function TLandrixXmlXPathEvaluator.AttributePredicate(P: Integer; const Current: TLandrixXmlXPathSequence;
  var Kept: TLandrixXmlXPathSequence): Integer;
var
  C: TExpressionCache;
  A, I, J, L, Base, Name: Integer;
  Op: TLandrixXmlXPathCompare;
  AttributeFirst, Match, OfName, Local: Boolean;
  Events: Int64;
  Raw, Keys, Values, Ctx: TLandrixXmlXPathSequence;
  T, NameTree: TLandrixXmlXPathTree;
  { the name numbers of the tree NameTree plus 1 (0: none) whose result is
    known, and the results }
  Known: array [0..15] of Integer;
  KnownMatch: array [0..15] of Boolean;
begin
  Result := 0;
  for I := 0 to Integer(High(Known)) do
  begin
    Known[I] := 0;
    KnownMatch[I] := False;
  end;
  if (Current.Count = 0) or (Current.Items[0].Kind <> xikNode) then
    Exit;
  C := TExpressionCache(FCache);
  A := C.CompareAttribute[P];
  Op := TLandrixXmlXPathCompare(FNodes[P].Op);
  AttributeFirst := FNodes[P].Children[0] = A;
  Events := FUnstableEvents;
  Ctx := SingleSeq(Current.Items[0]);
  OfName := FNodes[A].Kind = xakFunction;
  Local := OfName and (FNodes[A].Op = Ord(xfnLocalName));
  { in the order of the operands, as the usual evaluation }
  if OfName then
    Values := Eval(A, Current.Items[0].Node, 1, Current.Count, Ctx)
  else if AttributeFirst then
    Values := EvalStep(A, Current.Items[0].Node, xaxAttribute);
  Raw := Eval(C.CompareValue[P], Current.Items[0].Node, 1, Current.Count, Ctx);
  if not AttributeFirst and not OfName then
    Values := EvalStep(A, Current.Items[0].Node, xaxAttribute);
  Keys := LandrixXmlXPathEmpty;
  if Xp10 then
  begin
    if AttributeFirst then
      Match := GeneralCompare10(Values, Raw, Op)
    else
      Match := GeneralCompare10(Raw, Values, Op);
  end
  else
  begin
    Keys := Atomize(Raw);
    Values := Atomize(Values);
    if AttributeFirst then
      Match := GeneralCompare(Values, Keys, Op, Xp20, FImplicitTimeZone, FExpr)
    else
      Match := GeneralCompare(Keys, Values, Op, Xp20, FImplicitTimeZone, FExpr);
  end;
  if Match then
    LandrixXmlXPathAppend(Kept, Current.Items[0]);
  Result := 1;
  if FUnstableEvents <> Events then
    Exit;
  if Xp10 then
  begin
    if (Raw.Count = 1) and (Raw.Items[0].Kind = xikBoolean) then
      Exit;
    Keys := Atomize(Raw);
  end;
  Raw := LandrixXmlXPathEmpty;
  { a long list of strings is looked up, not compared (CompareLists) }
  if (Op = xpcEq) and not Xp10 then
    Keys := ListValues(Keys);
  { the atomized attributes of one item: untypedAtomic items whose
    strings are replaced for every item; or its name, one string }
  Values := LandrixXmlXPathEmpty;
  if OfName then
    Values := LandrixXmlXPathStringItem('');
  NameTree := nil;
  Name := -1;
  for I := 1 to Current.Count - 1 do
  begin
    if (Current.Items[I].Kind <> xikNode) or (Current.Items[I].Node >= LandrixXmlXPathNamespaceBase) then
      Break;
    T := TreeOf(Current.Items[I].Node, Base);
    L := Current.Items[I].Node - Base;
    if T <> NameTree then
    begin
      NameTree := T;
      if OfName then
        for J := 0 to Integer(High(Known)) do
          Known[J] := 0
      else
        Name := StepName(A, T, Base);
    end;
    if OfName then
    begin
      Name := T.NameNumber[L];
      J := Name and 15;
      if (Name >= 0) and (Known[J] = Name + 1) then
      begin
        if KnownMatch[J] then
          LandrixXmlXPathAppend(Kept, Current.Items[I]);
        Result := I + 1;
        Continue;
      end;
      if Local then
        Values.Items[0].Text := T.LocalNameUtf8(L)
      else
        Values.Items[0].Text := T.NameUtf8(L);
    end
    else
      Values.Count := 0;
    if not OfName and (Name >= 0) and (T.Kind[L] = xnkElement) then
      for J := L + 1 to L + T.AttributeCount[L] do
        if (T.Kind[J] = xnkAttribute) and (T.ExpandedName[J] = Name) then
        begin
          if Values.Count = Length(Values.Items) then
          begin
            SetLength(Values.Items, Values.Count + 1);
            InitItem(Values.Items[Values.Count], xikUntypedAtomic);
          end;
          Values.Items[Values.Count].Text := T.StringValueUtf8(J);
          Inc(Values.Count);
        end;
    if Xp10 then
    begin
      if AttributeFirst then
        Match := CompareAtomized10(Values, Keys, Op)
      else
        Match := CompareAtomized10(Keys, Values, Op);
    end
    else if AttributeFirst then
      Match := CompareLists(Values, Values, Keys, Keys, Op)
    else
      Match := CompareLists(Keys, Keys, Values, Values, Op);
    if OfName and (Name >= 0) then
    begin
      Known[Name and 15] := Name + 1;
      KnownMatch[Name and 15] := Match;
    end;
    if Match then
      LandrixXmlXPathAppend(Kept, Current.Items[I]);
    Result := I + 1;
  end;
end;

{ The child step Index from Node through its index, if FindKey found the
  form "name[@attribute = value]" (see TExpressionCache.KeyAttribute).
  The predicate is true for a child exactly when the string of its
  attribute equals one of the values, if they are all strings or
  untypedAtomic (attributes are untypedAtomic; a general comparison of an
  untypedAtomic with a string compares the code points). Returns False
  (and the step is evaluated as usual) for unknown names and parents
  with few such children. The value does not depend on the focus, so it
  is evaluated once instead of once per child; it is only evaluated for
  a parent with at least MinKeyedChildren children of that name (the
  usual evaluation evaluates it for each of them), so an error in it is
  raised exactly when the usual evaluation raises it too. A value whose
  evaluation made a tree or called a volatile function not flagged
  xffStable (a function that makes nodes, or a variable or document that
  made one when it was first read), and a value the index cannot answer
  (not string-like, or xs:anyURI), is that of the first child only: the
  others go through ApplyPredicates; the next call tries the index
  again. Deep: the descendants (the step follows "//", see
  TExpressionCache.Fuse), only from a document node or its children, as
  an index per context node would take too much memory. }
function TLandrixXmlXPathEvaluator.KeyedStep(Index, Node: Integer; Deep: Boolean;
  var Output: TLandrixXmlXPathSequence): Boolean;
var
  C: TExpressionCache;
  T: TLandrixXmlXPathTree;
  X: TKeyIndex;
  Raw, Keys, Value, Others: TLandrixXmlXPathSequence;
  Item: TLandrixXmlXPathItem;
  Base, ChildName, AttributeName, I, J, K, Found, P: Integer;
  Events: Int64;
  Hit: array of Integer;
  Rest: array of Integer;
  Match, FirstOnly: Boolean;
begin
  Result := False;
  Hit := nil;
  Rest := nil;
  C := TExpressionCache(FCache);
  T := TreeOf(Node, Base);
  ChildName := T.FindExpandedName(FNodes[Index].NamespaceUri, FNodes[Index].LocalName);
  AttributeName := T.FindExpandedName(FNodes[C.KeyAttribute[Index]].NamespaceUri,
    FNodes[C.KeyAttribute[Index]].LocalName);
  if (ChildName < 0) or (AttributeName < 0) then
    Exit;
  if Deep and (Node <> Base) and ((T.Parent[Node - Base] <> 0) or (T.Kind[0] <> xnkDocument)) then
    Exit;
  if not TKeyIndex(FindKeyIndex(Node, ChildName, AttributeName, Deep, False)).Indexed then
    Exit;
  Events := FUnstableEvents;
  Raw := Eval(C.KeyValue[Index], Node, 1, 1, LandrixXmlXPathEmpty);
  FirstOnly := FUnstableEvents <> Events;
  { atomized once; XPath 1.0 compares the values themselves (a boolean
    or a number converts the other side) }
  if not FirstOnly or not Xp10 then
  begin
    Keys := Atomize(Raw);
    if not Xp10 then
      Raw := LandrixXmlXPathEmpty;
    { an xs:anyURI key casts the attribute value (white space
      collapsed), which the index of the raw values cannot answer;
      another type compares otherwise }
    if not FirstOnly then
      for I := 0 to Keys.Count - 1 do
        if not IsStringLike(Keys.Items[I].Kind) or (Keys.Items[I].Kind = xikAnyUri) then
        begin
          FirstOnly := True;
          Break;
        end;
  end;
  if FirstOnly then
  begin
    { a value that made new nodes or called a volatile function, or one
      the index cannot answer: it is the first child's (evaluated once,
      as without the index); the first predicate as EvalGeneralCompare
      evaluates it, then as usual for the other children with that
      name }
    P := FNodes[Index].Predicates[0];
    Output := LandrixXmlXPathEmpty;
    Others := LandrixXmlXPathEmpty;
    InitItem(Item, xikNode);
    K := -1;
    if Deep then
      I := Node - Base + 1
    else
      I := T.FirstChild(Node - Base);
    while I >= 0 do
    begin
      if (T.Kind[I] = xnkElement) and (T.ExpandedName[I] = ChildName) then
      begin
        Item.Node := I + Base;
        if K < 0 then
          K := Item.Node
        else
          LandrixXmlXPathAppend(Others, Item);
      end;
      if not Deep then
        I := T.NextSibling[I]
      else if I < T.SubtreeEnd[Node - Base] then
        Inc(I)
      else
        I := -1;
    end;
    Value := Eval(C.KeyAttribute[Index], K, 1, 1, LandrixXmlXPathEmpty);
    if Xp10 then
    begin
      { Raw is compared: the atomized copy is not kept meanwhile }
      Keys := LandrixXmlXPathEmpty;
      if FNodes[P].Children[0] = C.KeyAttribute[Index] then
        Match := GeneralCompare10(Value, Raw, xpcEq)
      else
        Match := GeneralCompare10(Raw, Value, xpcEq);
    end
    else if FNodes[P].Children[0] = C.KeyAttribute[Index] then
      Match := GeneralCompare(Atomize(Value), Keys, xpcEq, Xp20, FImplicitTimeZone, FExpr)
    else
      Match := GeneralCompare(Keys, Atomize(Value), xpcEq, Xp20, FImplicitTimeZone, FExpr);
    { the other children evaluate the value again: not kept meanwhile }
    Raw := LandrixXmlXPathEmpty;
    Keys := LandrixXmlXPathEmpty;
    Value := LandrixXmlXPathEmpty;
    if Match then
    begin
      Item.Node := K;
      LandrixXmlXPathAppend(Output, Item);
    end;
    if Others.Count > 0 then
    begin
      SetLength(Rest, 1);
      Rest[0] := P;
      Others := ApplyPredicates(Rest, Others, MaxInt);
      for I := 0 to Others.Count - 1 do
        LandrixXmlXPathAppend(Output, Others.Items[I]);
    end;
    if Length(FNodes[Index].Predicates) > 1 then
    begin
      SetLength(Rest, Length(FNodes[Index].Predicates) - 1);
      for I := 0 to Integer(High(Rest)) do
        Rest[I] := FNodes[Index].Predicates[I + 1];
      Output := ApplyPredicates(Rest, Output, MaxInt);
    end;
    Result := True;
    Exit;
  end;
  { the evaluation of the value may have started the indexes again }
  X := TKeyIndex(FindKeyIndex(Node, ChildName, AttributeName, Deep, True));
  SetLength(Hit, Keys.Count);
  Found := 0;
  for I := 0 to Keys.Count - 1 do
  begin
    K := X.Find(Keys.Items[I].Text, False);
    if (K >= 0) and not X.Marks[K] then
    begin
      X.Marks[K] := True;
      Hit[Found] := K;
      Inc(Found);
    end;
  end;
  Output := LandrixXmlXPathEmpty;
  InitItem(Item, xikNode);
  for I := 0 to Found - 1 do
  begin
    X.Marks[Hit[I]] := False;
    J := X.FirstOf[Hit[I]];
    while J >= 0 do
    begin
      Item.Node := X.Nodes[J];
      LandrixXmlXPathAppend(Output, Item);
      J := X.NextOf[J];
    end;
  end;
  if Found > 1 then
    SortNodes(Output);
  if Length(FNodes[Index].Predicates) > 1 then
  begin
    SetLength(Rest, Length(FNodes[Index].Predicates) - 1);
    for I := 0 to Integer(High(Rest)) do
      Rest[I] := FNodes[Index].Predicates[I + 1];
    Output := ApplyPredicates(Rest, Output, MaxInt);
  end;
  Result := True;
end;

{ The step Index from Node; Axis is the step's own axis, or descendant
  for a child step that follows "//" (see TExpressionCache.Fuse). }
function TLandrixXmlXPathEvaluator.EvalStep(Index: Integer; Node: Integer;
  Axis: TLandrixXmlXPathAxis): TLandrixXmlXPathSequence;
begin
  Result := LandrixXmlXPathEmpty;
  StepAppend(Index, Node, Axis, Result);
end;

{ Appends the nodes of the step Index from Node to Output, in document
  order (EvalPath appends the steps of every context node to one
  sequence). "@name" has a routine of its own: paths and predicates
  evaluate it once per node. }
procedure TLandrixXmlXPathEvaluator.StepAppend(Index: Integer; Node: Integer; Axis: TLandrixXmlXPathAxis;
  var Output: TLandrixXmlXPathSequence);
begin
  if (Axis = xaxAttribute) and (FNodes[Index].NodeTest = xptName) and (Length(FNodes[Index].Predicates) = 0) then
    AttributeAppend(Index, Node, Output)
  else if Axis = xaxItem then
    Fail('XPTY0004', 'the axis item:: is for JNodes only')
  else if (FNodes[Index].NodeTest = xptDynamic) and not FBareStep then
    DynamicAppend(Index, Node, Axis, Output)
  else if (Axis = xaxNamespace) or (Node >= LandrixXmlXPathNamespaceBase) then
    NamespaceAppend(Index, Node, Axis, Output)
  else
    AxisAppend(Index, Node, Axis, Output);
end;

{ Whether a namespace node passes the node test of the step Index on an
  axis whose principal node kind is not namespace }
function TLandrixXmlXPathEvaluator.NamespaceTest(Index: Integer): Boolean;
begin
  Result := (FNodes[Index].NodeTest = xptAnyNode) or (FNodes[Index].NodeTest = xptKindTest) and
    (FNodes[Index].SequenceType.Kind <> xtkJNode) and
    (FNodes[Index].SequenceType.KindTest in [xktAnyNode, xktXNode, xktNamespace]);
end;

{ Whether the namespace node Node passes the node test of the step Index }
function TLandrixXmlXPathEvaluator.NamespaceMatches(Index, Node: Integer): Boolean;
var
  N: ^TLandrixXmlXPathAstNode;
begin
  Result := NamespaceTest(Index);
  N := @FNodes[Index];
  { a union of node tests: until now its kinds only }
  if Result and (N^.NodeTest = xptKindTest) and (N^.SequenceType.Kind = xtkChoice) then
    Result := NodeMatches(Node, N^.SequenceType);
  if Result or (N^.Axis <> xaxNamespace) then
    Exit;
  case N^.NodeTest of
    xptName: Result := (N^.NamespaceUri = '') and (NamespacePrefix(Node) = N^.LocalName);
    xptNamespaceWildcard: Result := N^.NamespaceUri = '';
    xptLocalWildcard: Result := NamespacePrefix(Node) = N^.LocalName;
    xptAnyName, xptDynamic: Result := True;
  end;
end;

{ StepAppend for the namespace axis and for a step from a namespace node }
procedure TLandrixXmlXPathEvaluator.NamespaceAppend(Index: Integer; Node: Integer; Axis: TLandrixXmlXPathAxis;
  var Output: TLandrixXmlXPathSequence);
var
  T: TLandrixXmlXPathTree;
  N: ^TLandrixXmlXPathAstNode;
  Base, I, Owner: Integer;
  Out1, Others: TLandrixXmlXPathSequence;
  Prefixes, Uris: TLandrixXmlUtf8Array;
  Uri: TLandrixXmlUtf8;
  Bare: Boolean;
begin
  Out1 := LandrixXmlXPathEmpty;
  N := @FNodes[Index];
  Bare := FBareStep;
  if Node < LandrixXmlXPathNamespaceBase then
  begin
    { the namespace axis: the principal node kind is namespace, the name of
      a namespace node is its prefix, in no namespace }
    T := TreeOf(Node, Base);
    if T.Kind[Node - Base] <> xnkElement then
      Exit;
    if (N^.NodeTest = xptName) and (N^.NamespaceUri = '') or (N^.NodeTest = xptLocalWildcard) then
    begin
      if T.LookupNamespace(Node - Base, N^.LocalName, Uri) then
        AppendNode(Out1, NamespaceNumber(Node, N^.LocalName, Uri));
    end
    else if (N^.NodeTest in [xptAnyName, xptDynamic]) or
      (N^.NodeTest = xptNamespaceWildcard) and (N^.NamespaceUri = '') or NamespaceTest(Index) then
    begin
      SortedNamespaces(T, Node - Base, Prefixes, Uris);
      for I := 0 to Integer(High(Prefixes)) do
        AppendNode(Out1, NamespaceNumber(Node, Prefixes[I], Uris[I]));
    end;
  end
  else
  begin
    Owner := NamespaceParent(Node);
    case Axis of
      xaxSelf, xaxFollowingOrSelf, xaxFollowingSiblingOrSelf, xaxPrecedingOrSelf, xaxPrecedingSiblingOrSelf:
        if NamespaceTest(Index) then
          AppendNode(Out1, Node);
      xaxDescendantOrSelf:
        { in the Saxon profile node() gives nothing for a node with a parent,
          as in Saxon (tests/data/xslt/namespace-own) }
        if NamespaceTest(Index) and (Xp20 or (Owner < 0) or
          (N^.NodeTest = xptKindTest) and (N^.SequenceType.KindTest = xktNamespace)) then
          AppendNode(Out1, Node);
      xaxAncestorOrSelf:
        if not NamespaceTest(Index) then
          Axis := xaxAncestor
        else
        begin
          AppendNode(Out1, Node);
          if (Owner >= 0) and not ((N^.NodeTest = xptKindTest) and (N^.SequenceType.KindTest = xktNamespace)) then
          begin
            { node() }
            T := TreeOf(Owner, Base);
            I := Owner - Base;
            while I >= 0 do
            begin
              AppendNode(Out1, I + Base);
              I := T.Parent[I];
            end;
          end;
        end;
    end;
    { the other axes are those of the parent, which the axes parent and
      ancestor contain; the axes child, descendant, attribute, the sibling
      axes and the namespace axis are empty }
    if Owner >= 0 then
      case Axis of
        xaxParent: AxisAppend(Index, Owner, xaxSelf, Output);
        xaxAncestor: AxisAppend(Index, Owner, xaxAncestorOrSelf, Output);
        xaxPreceding: AxisAppend(Index, Owner, xaxPreceding, Output);
        xaxFollowing: AxisAppend(Index, Owner, xaxNamespace, Output);
        xaxFollowingOrSelf, xaxPrecedingOrSelf:
          begin
            { with the node itself in one list, the nearest first, for the
              predicates }
            Others := LandrixXmlXPathEmpty;
            FBareStep := True;
            try
              if Axis = xaxFollowingOrSelf then
                AxisAppend(Index, Owner, xaxNamespace, Others)
              else
                AxisAppend(Index, Owner, xaxPreceding, Others);
            finally
              FBareStep := Bare;
            end;
            for I := 0 to Others.Count - 1 do
              if Axis = xaxFollowingOrSelf then
                AppendNode(Out1, Others.Items[I].Node)
              else
                AppendNode(Out1, Others.Items[Others.Count - 1 - I].Node);
          end;
      end;
  end;
  { a union of node tests: until now its kinds only }
  if (N^.NodeTest = xptKindTest) and (N^.SequenceType.Kind = xtkChoice) then
  begin
    Base := 0;
    for I := 0 to Out1.Count - 1 do
      if NodeMatches(Out1.Items[I].Node, N^.SequenceType) then
      begin
        Out1.Items[Base] := Out1.Items[I];
        Inc(Base);
      end;
    Out1.Count := Base;
  end;
  if Out1.Count = 0 then
    Exit;
  if (Length(N^.Predicates) > 0) and not Bare then
    Out1 := ApplyPredicates(N^.Predicates, Out1, MaxInt);
  { nearest first until now }
  if Axis in [xaxAncestorOrSelf, xaxPrecedingOrSelf] then
    SortNodes(Out1);
  if Output.Count = 0 then
    Output := Out1
  else
    AppendAll(Output, Out1);
end;

{ StepAppend for an attribute step with a name and without predicates:
  what AxisAppend appends for it, without that routine's temporaries. }
procedure TLandrixXmlXPathEvaluator.AttributeAppend(Index: Integer; Node: Integer;
  var Output: TLandrixXmlXPathSequence);
var
  T: TLandrixXmlXPathTree;
  Base, Name, I: Integer;
begin
  if Node >= LandrixXmlXPathNamespaceBase then
    Exit;
  T := TreeOf(Node, Base);
  Node := Node - Base;
  if T.Kind[Node] <> xnkElement then
    Exit;
  Name := StepName(Index, T, Base);
  if Name < 0 then
    Exit;
  for I := Node + 1 to Node + T.AttributeCount[Node] do
    if (T.Kind[I] = xnkAttribute) and (T.ExpandedName[I] = Name) then
      AppendNode(Output, I + Base);
end;

{ StepAppend for every other step, from a node of a tree. A step without
  predicates appends its nodes as it finds them (Direct); one with
  predicates collects them first. The Axis xaxNamespace is that of
  NamespaceAppend for the axis following of a namespace node of Node. }
procedure TLandrixXmlXPathEvaluator.AxisAppend(Index: Integer; Node: Integer; Axis: TLandrixXmlXPathAxis;
  var Output: TLandrixXmlXPathSequence);
var
  N: ^TLandrixXmlXPathAstNode;
  Expanded, I, E, Start: Integer;
  Out1: TLandrixXmlXPathSequence;
  Reverse, Direct: Boolean;
  AttributeAxis: Boolean;
  { the node's tree, its numbers from Base on; the step runs in it }
  T: TLandrixXmlXPathTree;
  Base: Integer;
  { a first predicate [k] (a literal): the axis stops after its k-th node
    (Done), as only that one can pass it }
  Limit: Int64;
  Done, Last, Skip: Boolean;

  { the items from First on in the opposite order: they are the nodes
    this routine appended (AppendNode), which differ in the node only }
  procedure TurnRound(var S: TLandrixXmlXPathSequence; First: Integer);
  var
    I, K: Integer;
  begin
    for I := 0 to (S.Count - First) div 2 - 1 do
    begin
      K := S.Items[First + I].Node;
      S.Items[First + I].Node := S.Items[S.Count - 1 - I].Node;
      S.Items[S.Count - 1 - I].Node := K;
    end;
  end;

  function Test(I: Integer): Boolean;
  var
    K: TLandrixXmlXPathNodeKind;
  begin
    K := T.Kind[I];
    case N^.NodeTest of
      xptAnyNode: Result := True;
      xptText: Result := K = xnkText;
      xptComment: Result := K = xnkComment;
      xptProcessingInstruction:
        Result := (K = xnkProcessingInstruction) and ((N^.LocalName = '') or (T.LocalNameUtf8(I) = N^.LocalName));
      xptDocumentNode: Result := K = xnkDocument;
      xptAnyElement: Result := K = xnkElement;
      xptAnyAttribute: Result := K = xnkAttribute;
      xptKindTest: Result := NodeMatches(I + Base, N^.SequenceType);
    else
      { name tests: the principal node kind of the axis }
      if AttributeAxis then
        Result := K = xnkAttribute
      else
        Result := K = xnkElement;
      if Result then
        case N^.NodeTest of
          xptName: Result := (Expanded >= 0) and (T.ExpandedName[I] = Expanded);
          xptNamespaceWildcard: Result := T.NamespaceUriUtf8(I) = N^.NamespaceUri;
          xptLocalWildcard: Result := T.LocalNameUtf8(I) = N^.LocalName;
        else
          { * }
        end;
    end;
  end;

  procedure Add(I: Integer);
  begin
    if Test(I) then
    begin
      if Direct then
        AppendNode(Output, I + Base)
      else
      begin
        AppendNode(Out1, I + Base);
        if Out1.Count >= Limit then
          Done := True;
      end;
    end;
  end;

  procedure AddDescendants(From: Integer);
  var
    J: Integer;
  begin
    J := From + 1;
    while (J <= T.SubtreeEnd[From]) and not Done do
    begin
      if T.Kind[J] <> xnkAttribute then
        Add(J);
      Inc(J);
    end;
  end;

  { the last child of P (-1: none): the last node of its subtree, or the
    ancestor of that node below P; attributes are no children }
  function LastChild(P: Integer): Integer;
  begin
    Result := T.SubtreeEnd[P];
    if Result <= P then
    begin
      Result := -1;
      Exit;
    end;
    while T.Parent[Result] <> P do
      Result := T.Parent[Result];
    if T.Kind[Result] = xnkAttribute then
      Result := -1;
  end;

  { the sibling before I (-1: none): the node before it, or the ancestor
    of that node below the parent P }
  function PrevSibling(I, P: Integer): Integer;
  begin
    Result := I - 1;
    if Result <= P then
    begin
      Result := -1;
      Exit;
    end;
    while T.Parent[Result] <> P do
      Result := T.Parent[Result];
    if T.Kind[Result] = xnkAttribute then
      Result := -1;
  end;

begin
  Out1 := LandrixXmlXPathEmpty;
  if (Axis in [xaxChild, xaxDescendant]) and not FPattern and (FCache <> nil) and
    (TExpressionCache(FCache).KeyAttribute[Index] >= 0) and KeyedStep(Index, Node, Axis = xaxDescendant, Out1) then
  begin
    if Output.Count = 0 then
      Output := Out1
    else
      AppendAll(Output, Out1);
    Exit;
  end;
  T := TreeOf(Node, Base);
  Node := Node - Base;
  N := @FNodes[Index];
  Direct := (Length(N^.Predicates) = 0) or FBareStep;
  Start := Output.Count;
  Reverse := False;
  AttributeAxis := Axis = xaxAttribute;
  Expanded := -1;
  if N^.NodeTest = xptName then
    Expanded := StepName(Index, T, Base);
  { not in a pattern's own evaluation, which tracks failed items }
  Limit := MaxInt;
  Last := False;
  if not FPattern and not Direct then
  begin
    Limit := PositionLimit(FNodes, N^.Predicates[0]);
    if Limit <= 0 then
      Limit := MaxInt;
    { [last()] on a child or sibling axis: only the farthest node that
      passes the node test (the first of the parent for preceding-sibling) }
    Last := (Axis in [xaxChild, xaxFollowingSibling, xaxPrecedingSibling]) and
      LastOnly(FNodes, N^.Predicates[0]) and (T.Kind[Node] <> xnkAttribute);
  end;
  Done := False;
  if Last then
  begin
    Limit := 1;
    case Axis of
      xaxChild:
        if T.FirstChild(Node) >= 0 then
        begin
          I := LastChild(Node);
          while (I >= 0) and not Done do
          begin
            Add(I);
            I := PrevSibling(I, Node);
          end;
        end;
      xaxFollowingSibling:
        if (T.Parent[Node] >= 0) and (T.NextSibling[Node] >= 0) then
        begin
          I := LastChild(T.Parent[Node]);
          while (I > Node) and not Done do
          begin
            Add(I);
            I := PrevSibling(I, T.Parent[Node]);
          end;
        end;
    else
      { preceding-sibling: in axis order the last is the first child }
      if T.Parent[Node] >= 0 then
      begin
        I := T.FirstChild(T.Parent[Node]);
        while (I >= 0) and (I <> Node) and not Done do
        begin
          Add(I);
          I := T.NextSibling[I];
        end;
      end;
    end;
    Skip := True;
  end
  else
    Skip := False;
  if not Skip then
  case Axis of
    xaxChild:
      begin
        I := T.FirstChild(Node);
        while (I >= 0) and not Done do
        begin
          Add(I);
          I := T.NextSibling[I];
        end;
      end;
    xaxDescendant:
      if T.Kind[Node] <> xnkAttribute then
        AddDescendants(Node);
    xaxDescendantOrSelf:
      begin
        Add(Node);
        if T.Kind[Node] <> xnkAttribute then
          AddDescendants(Node);
      end;
    xaxAttribute:
      if T.Kind[Node] = xnkElement then
        for I := Node + 1 to Node + T.AttributeCount[Node] do
        begin
          Add(I);
          if Done then
            Break;
        end;
    xaxSelf:
      Add(Node);
    xaxParent:
      if T.Parent[Node] >= 0 then
        Add(T.Parent[Node]);
    xaxAncestor, xaxAncestorOrSelf:
      begin
        Reverse := True;
        if Axis = xaxAncestorOrSelf then
          Add(Node);
        I := T.Parent[Node];
        while (I >= 0) and not Done do
        begin
          Add(I);
          I := T.Parent[I];
        end;
      end;
    xaxFollowingSibling, xaxFollowingSiblingOrSelf:
      begin
        if Axis = xaxFollowingSiblingOrSelf then
          Add(Node);
        if T.Kind[Node] <> xnkAttribute then
        begin
          I := T.NextSibling[Node];
          while (I >= 0) and not Done do
          begin
            Add(I);
            I := T.NextSibling[I];
          end;
        end;
      end;
    xaxPrecedingSiblingOrSelf:
      begin
        { backwards from Node, nearest first }
        Reverse := True;
        Add(Node);
        if (T.Kind[Node] <> xnkAttribute) and (T.Parent[Node] >= 0) then
        begin
          I := PrevSibling(Node, T.Parent[Node]);
          while (I >= 0) and not Done do
          begin
            Add(I);
            I := PrevSibling(I, T.Parent[Node]);
          end;
        end;
      end;
    xaxPrecedingSibling:
      if (T.Kind[Node] <> xnkAttribute) and (T.Parent[Node] >= 0) and (Limit < MaxInt) then
      begin
        { [k]: backwards from Node, nearest first, up to the k-th }
        Reverse := True;
        I := PrevSibling(Node, T.Parent[Node]);
        while I >= 0 do
        begin
          Add(I);
          if Done then
            Break;
          I := PrevSibling(I, T.Parent[Node]);
        end;
      end
      else if (T.Kind[Node] <> xnkAttribute) and (T.Parent[Node] >= 0) then
      begin
        { found in document order }
        I := T.FirstChild(T.Parent[Node]);
        while (I >= 0) and (I <> Node) do
        begin
          Add(I);
          I := T.NextSibling[I];
        end;
        if not Direct then
        begin
          { nearest first for the predicates }
          Reverse := True;
          TurnRound(Out1, 0);
        end;
      end;
    xaxFollowing, xaxNamespace, xaxFollowingOrSelf:
      begin
        if Axis = xaxFollowingOrSelf then
          Add(Node);
        { nodes after Node in document order, without its descendants and
          without attributes (an attribute's and a namespace node's
          parent's children follow it) }
        if (T.Kind[Node] = xnkAttribute) or (Axis = xaxNamespace) then
          I := Node + 1
        else
          I := T.SubtreeEnd[Node] + 1;
        E := I;
        while (E < T.Count) and not Done do
        begin
          if T.Kind[E] <> xnkAttribute then
            Add(E);
          Inc(E);
        end;
      end;
    xaxPreceding, xaxPrecedingOrSelf:
      begin
        Reverse := True;
        if Axis = xaxPrecedingOrSelf then
          Add(Node);
        { nodes before Node in document order, without its ancestors and without attributes }
        I := Node;
        if T.Kind[I] = xnkAttribute then
          I := T.Parent[I];
        E := I - 1;
        while (E > 0) and not Done do
        begin
          if (T.Kind[E] <> xnkAttribute) and (T.SubtreeEnd[E] < I) then
            Add(E);
          Dec(E);
        end;
      end;
  end;
  if Direct then
  begin
    { a reverse axis: its nodes, nearest first, turned round }
    if Reverse then
      TurnRound(Output, Start);
    Exit;
  end;
  Out1 := ApplyPredicates(N^.Predicates, Out1, MaxInt);
  { the nodes the predicates kept, still nearest first }
  if Reverse then
    TurnRound(Out1, 0);
  if Output.Count = 0 then
    Output := Out1
  else
    AppendAll(Output, Out1);
end;

{ "intersect" (Op 0) and "except" (Op 1): the nodes of the left operand
  that are, or are not, in the right one, in document order. }
function TLandrixXmlXPathEvaluator.EvalIntersectExcept(Index: Integer; Context, Position, Size: Integer;
  const ContextItem: TLandrixXmlXPathSequence): TLandrixXmlXPathSequence;
var
  A, B, Other: TLandrixXmlXPathSequence;
  I, J, K: Integer;
begin
  { in a pattern a node an operand failed on would need its own rule (see
    EvaluatePattern): only those MatchesPattern decides by itself }
  if FPattern then
    Fail('FOER0000', 'intersect and except in a pattern are not supported');
  A := Eval(FNodes[Index].Children[0], Context, Position, Size, ContextItem);
  B := Eval(FNodes[Index].Children[1], Context, Position, Size, ContextItem);
  for I := 0 to A.Count - 1 do
    if not (A.Items[I].Kind in [xikNode, xikJNode]) then
      Fail('XPTY0004', 'the operands of "intersect" and "except" must be nodes');
  for I := 0 to B.Count - 1 do
    if not (B.Items[I].Kind in [xikNode, xikJNode]) then
      Fail('XPTY0004', 'the operands of "intersect" and "except" must be nodes');
  { new sequences: A and B may be the storage of variables }
  Result := LandrixXmlXPathEmpty;
  AppendAll(Result, A);
  SortGNodes(Result);
  Other := LandrixXmlXPathEmpty;
  AppendAll(Other, B);
  SortGNodes(Other);
  J := 0;
  K := 0;
  for I := 0 to Result.Count - 1 do
  begin
    while (J < Other.Count) and (CompareGNodes(Other.Items[J], Result.Items[I]) < 0) do
      Inc(J);
    if ((J < Other.Count) and (CompareGNodes(Other.Items[J], Result.Items[I]) = 0)) = (FNodes[Index].Op = 0) then
    begin
      Result.Items[K] := Result.Items[I];
      Inc(K);
    end;
  end;
  Result.Count := K;
end;

{ Whether a step without predicates on a sibling, descendant, following
  or preceding axis gets
  contexts in document order (nodes only, no duplicates): then the result
  of one context contains that of others (Covered), which are skipped;
  not in a pattern's own evaluation, which tracks every item. }
function TLandrixXmlXPathEvaluator.CoveringAxis(Step: Integer; Axis: TLandrixXmlXPathAxis;
  const Current: TLandrixXmlXPathSequence): Boolean;
var
  I: Integer;
begin
  Result := not FPattern and (FNodes[Step].Kind = xakStep) and (Length(FNodes[Step].Predicates) = 0) and
    (Axis in [xaxFollowingSibling, xaxPrecedingSibling, xaxDescendant, xaxDescendantOrSelf, xaxFollowing,
    xaxPreceding]) and
    (Current.Count > 1);
  if not Result then
    Exit;
  for I := 0 to Current.Count - 1 do
    if (Current.Items[I].Kind <> xikNode) or (I > 0) and (Current.Items[I].Node <= Current.Items[I - 1].Node) then
    begin
      Result := False;
      Exit;
    end;
  { the axes of a namespace node are not those of its place }
  if Current.Items[Current.Count - 1].Node >= LandrixXmlXPathNamespaceBase then
    Result := False;
end;

{ Whether the step's result for the context I is part of that of another
  one (CoveringAxis): following siblings of a later sibling, preceding
  ones of an earlier sibling, descendants of a descendant of the context
  last taken (LastEnd: the end of its subtree, set here), the following
  nodes of a context whose subtree ends no earlier than that of one
  taken (LastEnd: the smallest such end), the preceding nodes of any but
  the last context of a tree. }
function TLandrixXmlXPathEvaluator.Covered(Axis: TLandrixXmlXPathAxis; const Current: TLandrixXmlXPathSequence;
  I: Integer; var LastEnd: Integer): Boolean;
var
  T: TLandrixXmlXPathTree;
  Base, Other, X: Integer;

  { the parent of a sibling (-1 for an attribute, which has none: an
    attribute of the parent covers none of its children) }
  function ParentOf(Y: Integer): Integer;
  var
    B: Integer;
    U: TLandrixXmlXPathTree;
  begin
    U := TreeOf(Y, B);
    if U.Kind[Y - B] = xnkAttribute then
      Result := -1
    else
    begin
      Result := U.Parent[Y - B];
      if Result >= 0 then
        Inc(Result, B);
    end;
  end;

begin
  X := Current.Items[I].Node;
  case Axis of
    xaxFollowingSibling:
      Result := (I > 0) and (ParentOf(X) >= 0) and (ParentOf(Current.Items[I - 1].Node) = ParentOf(X));
    xaxPrecedingSibling:
      Result := (I < Current.Count - 1) and (ParentOf(X) >= 0) and
        (ParentOf(Current.Items[I + 1].Node) = ParentOf(X));
    { the nodes before an earlier context that are not its ancestors are
      before the last one and not its ancestors either }
    xaxPreceding:
      begin
        Result := I < Current.Count - 1;
        if Result then
        begin
          { in the same tree only }
          TreeOf(X, Base);
          TreeOf(Current.Items[I + 1].Node, Other);
          Result := Base = Other;
        end;
      end;
    xaxFollowing:
      begin
        { after the subtree (an attribute: after the attribute) of a
          context taken before in the same tree: its following nodes
          contain this one's }
        T := TreeOf(X, Base);
        if LastEnd < Base then
          LastEnd := -1;
        if T.Kind[X - Base] = xnkAttribute then
          Other := X
        else
          Other := T.SubtreeEnd[X - Base] + Base;
        { its following nodes are those after Other: covered when Other
          is not before the end of a context taken (a later context
          with the same subtree end too) }
        Result := (LastEnd >= 0) and (Other >= LastEnd);
        if not Result then
          LastEnd := Other;
      end;
  else
    begin
      { descendant(-or-self): inside the subtree of the context last
        taken; an attribute is its own descendant-or-self but not one
        of an element (taken, LastEnd kept) }
      T := TreeOf(X, Base);
      if T.Kind[X - Base] = xnkAttribute then
        Result := (Axis = xaxDescendant) and (X <= LastEnd)
      else
      begin
        Result := X <= LastEnd;
        if not Result then
          LastEnd := T.SubtreeEnd[X - Base] + Base;
      end;
    end;
  end;
end;

function TLandrixXmlXPathEvaluator.EvalPath(Index: Integer; Context, Position, Size: Integer;
  const ContextItem: TLandrixXmlXPathSequence): TLandrixXmlXPathSequence;
var
  N: ^TLandrixXmlXPathAstNode;
  K, I, J, Step, First, Sorted, Dedup, LastEnd: Integer;
  Current, Next, Part, Ctx: TLandrixXmlXPathSequence;
  AllNodes, AllAtomic, AnyJNode, HaveKeys, Final, Covering: Boolean;
  Axis: TLandrixXmlXPathAxis;
begin
  N := @FNodes[Index];
  Part := LandrixXmlXPathEmpty;
  { in a pattern, only the last step's items are candidates; not restored
    on an exception, which ends EvaluatePattern (code that catches one
    runs with FPattern off and does not use FFinal) }
  Final := FFinal;
  if FPattern then
    FFinal := False;
  if N^.RootStart then
  begin
    { an atomic context item is a type error, none at all a dynamic one }
    if Context >= 0 then
      Current := LandrixXmlXPathNodeItem(DocumentRootOf(Context))
    else
      ContextRoots(ContextItem, Current);
    First := 0;
  end
  else
  begin
    Current := Eval(N^.Children[0], Context, Position, Size, ContextItem);
    First := 1;
  end;
  K := First;
  while K <= Integer(High(N^.Children)) do
  begin
    Step := N^.Children[K];
    N := @FNodes[Index];
    Axis := FNodes[Step].Axis;
    { "//" and a child step: the descendants, as one step }
    if (FCache <> nil) and (FNodes[Step].Kind = xakStep) and (Axis = xaxDescendantOrSelf) and
      (FNodes[Step].NodeTest = xptAnyNode) and (Length(FNodes[Step].Predicates) = 0) and
      (K < Integer(High(N^.Children))) and TExpressionCache(FCache).Fuse[N^.Children[K + 1]] then
    begin
      Inc(K);
      Step := N^.Children[K];
      Axis := xaxDescendant;
    end;
    if FPattern then
      FFinal := Final and (K = Integer(High(N^.Children)));
    Next := LandrixXmlXPathEmpty;
    AllNodes := True;
    AllAtomic := True;
    AnyJNode := False;
    HaveKeys := False;
    Sorted := 0;
    Dedup := 4096;
    Covering := CoveringAxis(Step, Axis, Current);
    LastEnd := -1;
    for I := 0 to Current.Count - 1 do
    begin
      if Current.Items[I].Kind <> xikNode then
      begin
        if not Xp40 then
          Fail('XPTY0019', 'the left side of "/" contains an atomic value');
        JPathStep(Step, Axis, Current, I, HaveKeys, Part, Next);
      end
      else if Covering and Covered(Axis, Current, I, LastEnd) then
        Continue
      else if FNodes[Step].Kind = xakStep then
        StepAppend(Step, Current.Items[I].Node, Axis, Next)
      else
      begin
        Ctx := SingleSeq(Current.Items[I]);
        Part := Eval(Step, Current.Items[I].Node, I + 1, Current.Count, Ctx);
        HaveKeys := False;
        AppendAll(Next, Part);
      end;
      { overlapping parts (/r/item/following-sibling::item): duplicates
        removed on the way, so the peak stays near the result's size;
        only while every item is a node (the end sorts them anyway) }
      if Next.Count >= Dedup then
      begin
        J := Sorted;
        while (J < Next.Count) and (Next.Items[J].Kind in [xikNode, xikJNode]) do
          Inc(J);
        if J = Next.Count then
        begin
          SortGNodes(Next);
          Sorted := Next.Count;
          Dedup := 2 * Next.Count + 4096;
        end
        else
          Dedup := MaxInt;
      end;
    end;
    for I := 0 to Next.Count - 1 do
      if Next.Items[I].Kind = xikNode then
        AllAtomic := False
      else if Next.Items[I].Kind = xikJNode then
      begin
        AllAtomic := False;
        AnyJNode := True;
      end
      else
        AllNodes := False;
    if AllNodes and AnyJNode then
      SortGNodes(Next)
    else if AllNodes then
      SortNodes(Next)
    else if not AllAtomic then
      Fail('XPTY0018', 'the result of a path contains nodes and atomic values');
    Current := Next;
    Inc(K);
  end;
  if FPattern then
    FFinal := Final;
  Result := Current;
end;

{ for, some, every over bindings Binding .. Count - 2 (the last child is
  the return or satisfies expression). Returns True to stop (some found a
  true item, every a false one). }
function TLandrixXmlXPathEvaluator.EvalQuantified(Index, Binding: Integer; Context, Position, Size: Integer;
  const ContextItem: TLandrixXmlXPathSequence; Kind: TLandrixXmlXPathAstKind;
  var Output: TLandrixXmlXPathSequence): Boolean;
var
  Values, V: TLandrixXmlXPathSequence;
  I, Last, Slot: Integer;
  Body: Integer;
begin
  Result := False;
  Last := Integer(High(FNodes[Index].Children));
  if Binding = Last then
  begin
    Body := FNodes[Index].Children[Last];
    V := Eval(Body, Context, Position, Size, ContextItem);
    case Kind of
      xakFor:
        AppendAll(Output, V);
      xakSome:
        Result := SequenceBoolean(V);
      xakEvery:
        Result := not SequenceBoolean(V);
    else
      { not a quantifier }
    end;
    Exit;
  end;
  Values := Eval(FNodes[Index].Children[Binding], Context, Position, Size, ContextItem);
  Slot := FNodes[Index].Slots[Binding];
  try
    for I := 0 to Values.Count - 1 do
    begin
      WriteLocal(Slot, SingleSeq(Values.Items[I]));
      if EvalQuantified(Index, Binding + 1, Context, Position, Size, ContextItem, Kind, Output) then
      begin
        Result := True;
        Break;
      end;
    end;
  finally
    WriteLocal(Slot, LandrixXmlXPathEmpty);
  end;
end;

{ The value of node Index. Only the dispatch is here, in EvalInto: the
  kinds whose evaluation needs temporary sequences, items or strings have
  methods of their own that write the value into Output, so that a call
  does not initialise and finalise the temporaries of every other kind
  (most calls are steps, variables, literals and comparisons in
  predicates). }
function TLandrixXmlXPathEvaluator.Eval(Index: Integer; Context: Integer; Position, Size: Integer;
  const ContextItem: TLandrixXmlXPathSequence): TLandrixXmlXPathSequence;
begin
  { the result is initialised by the caller (a managed type); Count is
    set so that the compiler sees it written }
  Result.Count := 0;
  EvalInto(Index, Context, Position, Size, ContextItem, Result);
end;

procedure TLandrixXmlXPathEvaluator.EvalInto(Index: Integer; Context: Integer; Position, Size: Integer;
  const ContextItem: TLandrixXmlXPathSequence; var Output: TLandrixXmlXPathSequence);
var
  N: ^TLandrixXmlXPathAstNode;
{$IFDEF LANDRIXXML_CHECK_SIGNATURES}
  K, Top, Saved: Integer;
{$ENDIF}
begin
{$IFDEF LANDRIXXML_CHECK_SIGNATURES}
  { an argument of the innermost built-in call: keep its value }
  K := CheckArgument(Index);
  if K >= 0 then
  begin
    Top := FCheckCount - 1;
    Saved := FCheckCalls[Top].Busy;
    FCheckCalls[Top].Busy := Index;
    try
      EvalInto(Index, Context, Position, Size, ContextItem, Output);
    finally
      FCheckCalls[Top].Busy := Saved;
    end;
    FCheckCalls[Top].Args[K] := Output;
    FCheckCalls[Top].Have[K] := True;
    Exit;
  end;
{$ENDIF}
  { a pattern's steps (not their predicates) are not kept: their value is
    not that of the expression }
  if (FCache <> nil) and (Context >= 0) and (Index <> FBypass) and not FPattern and
    TExpressionCache(FCache).Flags[Index] then
  begin
    CachedInto(Index, Context, Position, Size, ContextItem, Output);
    Exit;
  end;
  FBypass := -1;
  if (FEvalStackBase <> nil) and (LandrixXmlStackUsed(FEvalStackBase, @N) > FMaxStackBytes) then
    raise ELandrixXmlXPathLimitStop.CreateXPathAt(xecLimit, 'FOER0000', 'expressions or ' +
      LimitStopText + ' use more than ' + IntToStr(FMaxStackBytes) + ' bytes of stack', 0, 0);
  N := @FNodes[Index];
  case N^.Kind of
    xakSequence:
      EvalSequenceExpr(Index, Context, Position, Size, ContextItem, Output);
    xakEmpty:
      begin
        Output.Items := nil;
        Output.Count := 0;
      end;
    xakString, xakInteger, xakDecimal, xakDouble:
      EvalLiteral(Index, Output);
    xakVariable:
      ReadVariableInto(N^.Slot, Output);
    xakContextItem:
      begin
        if ContextItem.Count > 0 then
          Output := ContextItem
        else if Context >= 0 then
          NodeItemInto(Context, Output)
        else
        begin
          if ContextItem.Items = nil then
            Fail('XPDY0002', 'the context item is absent');
          Output.Items := nil;
          Output.Count := 0;
        end;
      end;
    xakRoot:
      begin
        if Context >= 0 then
          NodeItemInto(DocumentRootOf(Context), Output)
        else
          ContextRoots(ContextItem, Output);
      end;
    xakStep:
      begin
        if Context >= 0 then
          StepInto(Index, Context, N^.Axis, Output)
        else
          ContextSteps(Index, ContextItem, Output);
      end;
    xakPath:
      PathInto(Index, Context, Position, Size, ContextItem, Output);
    xakFilter:
      EvalFilter(Index, Context, Position, Size, ContextItem, Output);
    xakSimpleMap:
      EvalSimpleMap(Index, Context, Position, Size, ContextItem, Output);
    xakFor, xakSome, xakEvery:
      EvalForSomeEvery(Index, Context, Position, Size, ContextItem, Output);
    xakLet:
      EvalLet(Index, Context, Position, Size, ContextItem, Output);
    xakForEach:
      EvalForEach(Index, Context, Position, Size, ContextItem, Output);
    xakPipeline:
      EvalPipeline(Index, Context, Position, Size, ContextItem, Output);
    xakIf:
      EvalIf(Index, Context, Position, Size, ContextItem, Output);
    xakAnd, xakOr:
      EvalAndOr(Index, Context, Position, Size, ContextItem, Output);
    xakGeneralCompare:
      EvalGeneralCompare(Index, Context, Position, Size, ContextItem, Output);
    xakValueCompare, xakRange, xakArithmetic, xakNegate, xakUnaryPlus:
      EvalOperator(Index, Context, Position, Size, ContextItem, Output);
    xakUnion:
      EvalUnion(Index, Context, Position, Size, ContextItem, Output);
    xakIntersectExcept:
      IntersectExceptInto(Index, Context, Position, Size, ContextItem, Output);
    xakNodeCompare:
      EvalNodeCompare(Index, Context, Position, Size, ContextItem, Output);
    xakInstanceOf, xakTreat:
      EvalInstanceTreat(Index, Context, Position, Size, ContextItem, Output);
    xakCoerce:
      EvalCoerce(Index, Context, Position, Size, ContextItem, Output);
    xakCast, xakCastable:
      EvalCast(Index, Context, Position, Size, ContextItem, Output);
    xakFunction:
      CallFunctionInto(Index, Context, Position, Size, ContextItem, Output);
    xakFunctionRef:
      EvalFunctionRef(Index, Context, Position, Size, ContextItem, Output);
    xakDynamicCall:
      EvalDynamicCall(Index, Context, Position, Size, ContextItem, Output);
    xakInlineFunction:
      EvalInlineFunction(Index, Context, Position, Size, ContextItem, Output);
    xakPartialApply:
      EvalPartialApply(Index, Context, Position, Size, ContextItem, Output);
    xakMapConstructor:
      EvalMapConstructor(Index, Context, Position, Size, ContextItem, Output);
    xakArrayConstructor:
      EvalArrayConstructor(Index, Context, Position, Size, ContextItem, Output);
    xakLookup:
      EvalLookup(Index, Context, Position, Size, ContextItem, Output);
    xakDemand:
      EvalDemand(Index, Context, Position, Size, ContextItem, Output);
    xakButWith:
      EvalButWith(Index, Context, Position, Size, ContextItem, Output);
    xakConstructor:
      EvalConstructor(Index, Context, Position, Size, ContextItem, Output);
  end;
end;

{ The calls of EvalInto that go through a function: each has its
  temporary result here, not in EvalInto. }
procedure TLandrixXmlXPathEvaluator.CachedInto(Index: Integer; Context: Integer; Position, Size: Integer;
  const ContextItem: TLandrixXmlXPathSequence; var Output: TLandrixXmlXPathSequence);
begin
  Output := CachedEval(Index, Context, Position, Size, ContextItem);
end;

procedure TLandrixXmlXPathEvaluator.ReadVariableInto(Slot: Integer; var Output: TLandrixXmlXPathSequence);
begin
  Output := ReadVariable(Slot);
end;

procedure TLandrixXmlXPathEvaluator.NodeItemInto(Node: Integer; var Output: TLandrixXmlXPathSequence);
begin
  Output := LandrixXmlXPathNodeItem(Node);
end;

procedure TLandrixXmlXPathEvaluator.StepInto(Index: Integer; Node: Integer; Axis: TLandrixXmlXPathAxis;
  var Output: TLandrixXmlXPathSequence);
begin
  Output := EvalStep(Index, Node, Axis);
end;

procedure TLandrixXmlXPathEvaluator.PathInto(Index: Integer; Context: Integer; Position, Size: Integer;
  const ContextItem: TLandrixXmlXPathSequence; var Output: TLandrixXmlXPathSequence);
begin
  Output := EvalPath(Index, Context, Position, Size, ContextItem);
end;

procedure TLandrixXmlXPathEvaluator.IntersectExceptInto(Index: Integer; Context: Integer; Position, Size: Integer;
  const ContextItem: TLandrixXmlXPathSequence; var Output: TLandrixXmlXPathSequence);
begin
  Output := EvalIntersectExcept(Index, Context, Position, Size, ContextItem);
end;

{ The most frequent functions of the rule sets (not, count, exists,
  normalize-space, string-length, ...), the functions that call others
  (for-each, sort, ...), those of maps and arrays and the user functions
  have methods of their own: the frame of CallFunction, with its many
  temporaries and the function name for messages, is only set up for the
  others (several KB on 64-bit targets: a recursive user function would
  need it once per level). }
procedure TLandrixXmlXPathEvaluator.CallFunctionInto(Index: Integer; Context: Integer; Position, Size: Integer;
  const ContextItem: TLandrixXmlXPathSequence; var Output: TLandrixXmlXPathSequence);
{$IFDEF LANDRIXXML_CHECK_SIGNATURES}
var
  Top: Integer;
begin
  if FNodes[Index].Op < 0 then
  begin
    CallFunctionChecked(Index, Context, Position, Size, ContextItem, Output);
    Exit;
  end;
  if FCheckCount = Length(FCheckCalls) then
    SetLength(FCheckCalls, FCheckCount * 2 + 8);
  Top := FCheckCount;
  FCheckCalls[Top].Nodes := FNodes;
  FCheckCalls[Top].Index := Index;
  FCheckCalls[Top].Busy := -1;
  FCheckCalls[Top].Args := nil;
  FCheckCalls[Top].Have := nil;
  SetLength(FCheckCalls[Top].Args, Length(FNodes[Index].Children));
  SetLength(FCheckCalls[Top].Have, Length(FNodes[Index].Children));
  Inc(FCheckCount);
  try
    CallFunctionChecked(Index, Context, Position, Size, ContextItem, Output);
    CheckSignature(Output);
  finally
    Dec(FCheckCount);
    FCheckCalls[Top].Nodes := nil;
    FCheckCalls[Top].Args := nil;
    FCheckCalls[Top].Have := nil;
  end;
end;

{ CallFunctionInto without the check }
procedure TLandrixXmlXPathEvaluator.CallFunctionChecked(Index: Integer; Context: Integer; Position, Size: Integer;
  const ContextItem: TLandrixXmlXPathSequence; var Output: TLandrixXmlXPathSequence);
{$ENDIF}
begin
  if FNodes[Index].Op < 0 then
  begin
    Output := CallDefined(Index, Context, Position, Size, ContextItem);
    Exit;
  end;
  case TLandrixXmlXPathFunctionId(FNodes[Index].Op) of
    xfnNot, xfnTrue, xfnFalse, xfnBoolean, xfnCount, xfnExists, xfnEmpty:
      begin
        CallBooleanFunction(Index, Context, Position, Size, ContextItem, Output);
        Exit;
      end;
    xfnString, xfnStringLength, xfnNormalizeSpace, xfnUpperCase, xfnLowerCase:
      begin
        CallStringFunction(Index, Context, Position, Size, ContextItem, Output);
        Exit;
      end;
    xfnForEach, xfnFilter, xfnFoldLeft, xfnFoldRight, xfnForEachPair, xfnSort, xfnApply,
    xfnMapMerge .. xfnMapForEach, xfnArraySize .. xfnArraySort:
      begin
        CallCallbackFunction(Index, Context, Position, Size, ContextItem, Output);
        Exit;
      end;
    xfnIdentity .. xfnGraphemes:
      begin
        CallFunction40(Index, Context, Position, Size, ContextItem, Output);
        Exit;
      end;
  else
    { the others below }
  end;
  Output := CallFunction(Index, Context, Position, Size, ContextItem);
end;

{ Before a user function call (Local: a variable of the caller's frame):
  the limits of MaxDepth and MaxStackBytes. The stack is measured from the
  outermost call; a distance below zero or beyond 1 GB means another stack
  (a fiber, a thread) and is not checked. }
procedure TLandrixXmlXPathEvaluator.EnterUser(Local: Pointer);
begin
  if FDepth >= FMaxDepth then
    raise ELandrixXmlXPathLimitStop.CreateXPathAt(xecLimit, 'FOER0000', LimitStopText + ' deeper than ' +
      IntToStr(FMaxDepth), 0, 0);
  CheckCallStack(Local);
end;

const
  { how many of the calls EnterInner counts may be nested per level of
    MaxDepth (sort() with a partial application as its key: two within
    one user function); a level needs up to 6 KB of stack, such a call up
    to 3 KB, so 500 levels stay within the 8 MB of the platforms without
    a budget }
  InnerPerLevel = 2;

{ Before the call of a function item that is no user function (a built-in
  one, a partial application, a coerced function, a random number
  generator): as EnterUser, but the call is no level of MaxDepth. It has
  a count of its own, InnerPerLevel times MaxDepth, which stops a long
  chain of such calls where MaxStackBytes is 0. }
procedure TLandrixXmlXPathEvaluator.EnterInner(Local: Pointer);
begin
  if FInnerDepth div InnerPerLevel >= FMaxDepth then
    raise ELandrixXmlXPathLimitStop.CreateXPathAt(xecLimit, 'FOER0000', 'calls of function items nested ' +
      'deeper than ' + IntToStr(FInnerDepth), 0, 0);
  CheckCallStack(Local);
end;

{ MaxStackBytes in EnterUser and EnterInner }
procedure TLandrixXmlXPathEvaluator.CheckCallStack(Local: Pointer);
var
  Used: Integer;
begin
  if (FDepth = 0) and (FInnerDepth = 0) then
  begin
    if FFixedStackBase <> nil then
      FStackBase := FFixedStackBase
    else
      FStackBase := Local;
  end;
  if FMaxStackBytes > 0 then
  begin
    Used := LandrixXmlStackUsed(FStackBase, Local);
    if Used > FMaxStackBytes then
      raise ELandrixXmlXPathLimitStop.CreateXPathAt(xecLimit, 'FOER0000', LimitStopText + ' ' +
        IntToStr(FDepth) + ' deep use more than ' + IntToStr(FMaxStackBytes) + ' bytes of stack', 0, 0);
  end;
end;

{ A user function (of the static context or implemented by the host) }
function TLandrixXmlXPathEvaluator.CallDefined(Index: Integer; Context, Position, Size: Integer;
  const ContextItem: TLandrixXmlXPathSequence): TLandrixXmlXPathSequence;
var
  N: ^TLandrixXmlXPathAstNode;
  Def: TLandrixXmlXPathFunctionDef;
  Args: array of TLandrixXmlXPathSequence;
  I: Integer;
begin
  N := @FNodes[Index];
  if (FFunctions = nil) or (-1 - N^.Op >= FFunctions.Count) then
    Fail('XPST0017', 'user function ' + IntToStr(-1 - N^.Op) + ' is not defined');
  Def := TLandrixXmlXPathFunctionDef(FFunctions[-1 - N^.Op]);
  if Def = nil then
    Fail('XPST0017', 'user function ' + IntToStr(-1 - N^.Op) + ' is not defined');
  Args := nil;
  SetLength(Args, Length(N^.Children));
  for I := 0 to Integer(Length(Args)) - 1 do
    Args[I] := Eval(FNodes[Index].Children[I], Context, Position, Size, ContextItem);
  { another call may give another value (see FVolatileEvents); one
    flagged xffStable only in another evaluation (FUnstableEvents stays) }
  if xffVolatile in FNodes[Index].FunctionFlags then
    if xffStable in FNodes[Index].FunctionFlags then
      Inc(FVolatileEvents)
    else
      VolatileEvent;
  if Assigned(Def.Host) then
    Result := CallHost(Def, Args, Context, Position, Size, ContextItem, False)
  else
    Result := CallUser(Def, Args, Xp10);
end;

{ The message of a failed call, outside the callers so that it is no
  temporary there }
procedure FailCall(Id: TLandrixXmlXPathFunctionId; const Code, Detail: string);
begin
  Fail(Code, LandrixXmlXPathFunctionName(Id) + '()' + Detail);
end;

{ not, true, false, boolean, count, exists, empty }
procedure TLandrixXmlXPathEvaluator.CallBooleanFunction(Index: Integer; Context: Integer; Position, Size: Integer;
  const ContextItem: TLandrixXmlXPathSequence; var Output: TLandrixXmlXPathSequence);
var
  Id: TLandrixXmlXPathFunctionId;
  A: TLandrixXmlXPathSequence;
begin
  Id := TLandrixXmlXPathFunctionId(FNodes[Index].Op);
  case Id of
    xfnTrue:
      Output := BooleanSeq(True);
    xfnFalse:
      Output := BooleanSeq(False);
  else
    A := Eval(FNodes[Index].Children[0], Context, Position, Size, ContextItem);
    case Id of
      xfnNot:
        Output := BooleanSeq(not SequenceBoolean(A));
      xfnBoolean:
        Output := BooleanSeq(SequenceBoolean(A));
      xfnCount:
        Output := SingleSeq(IntegerItemOf(A.Count));
      xfnExists:
        Output := BooleanSeq(A.Count > 0);
    else
      Output := BooleanSeq(A.Count = 0);
    end;
  end;
end;

{ The context item of a function without argument }
procedure TLandrixXmlXPathEvaluator.CallContextSeq(Id: TLandrixXmlXPathFunctionId; Context: Integer;
  const ContextItem: TLandrixXmlXPathSequence; var Output: TLandrixXmlXPathSequence);
begin
  if ContextItem.Count > 0 then
    Output := ContextItem
  else if Context >= 0 then
    NodeItemInto(Context, Output)
  else
  begin
    if ContextItem.Items = nil then
      FailCall(Id, 'XPDY0002', ': the context item is absent');
    Output.Items := nil;
    Output.Count := 0;
  end;
end;

{ An xs:string? argument: '' for the empty sequence }
function TLandrixXmlXPathEvaluator.CallStrArg(Index, K: Integer; Context, Position, Size: Integer;
  const ContextItem: TLandrixXmlXPathSequence): TLandrixXmlUtf8;
var
  Id: TLandrixXmlXPathFunctionId;
  V: TLandrixXmlXPathSequence;
begin
  Id := TLandrixXmlXPathFunctionId(FNodes[Index].Op);
  if Xp10 then
  begin
    Result := String10(Eval(FNodes[Index].Children[K], Context, Position, Size, ContextItem));
    Exit;
  end;
  V := Atomize(Eval(FNodes[Index].Children[K], Context, Position, Size, ContextItem));
  if V.Count > 1 then
    FailCall(Id, 'XPTY0004', ': argument ' + IntToStr(K + 1) + ' has more than one item');
  Result := '';
  if V.Count = 0 then
    Exit;
  if not IsStringLike(V.Items[0].Kind) then
  begin
    { any atomic value in XPath 4.0 }
    if Xp40 and (Id in [xfnStringLength, xfnNormalizeSpace]) then
    begin
      Result := AtomicString(V.Items[0]);
      Exit;
    end;
    FailCall(Id, 'XPTY0004', ': argument ' + IntToStr(K + 1) + ' is ' + KindName(V.Items[0].Kind) +
      ', not xs:string');
  end;
  Result := V.Items[0].Text;
end;

{ string, string-length, normalize-space, upper-case, lower-case }
procedure TLandrixXmlXPathEvaluator.CallStringFunction(Index: Integer; Context: Integer; Position, Size: Integer;
  const ContextItem: TLandrixXmlXPathSequence; var Output: TLandrixXmlXPathSequence);
var
  Id: TLandrixXmlXPathFunctionId;
  A: TLandrixXmlXPathSequence;
  S: TLandrixXmlUtf8;
  ArgCount: Integer;
begin
  Id := TLandrixXmlXPathFunctionId(FNodes[Index].Op);
  ArgCount := Integer(Length(FNodes[Index].Children));
  { written by CallContextSeq; the compiler is to see it set }
  A.Count := 0;
  case Id of
    xfnString:
      begin
        if ArgCount = 0 then
          CallContextSeq(Id, Context, ContextItem, A)
        else
          A := Eval(FNodes[Index].Children[0], Context, Position, Size, ContextItem);
        if Xp10 then
          A := FirstOnly(A);
        if A.Count > 1 then
          FailCall(Id, 'XPTY0004', ': more than one item');
        if A.Count = 0 then
          Output := LandrixXmlXPathStringItem('')
        else
          Output := LandrixXmlXPathStringItem(StringOf(A.Items[0]));
      end;
    xfnStringLength, xfnNormalizeSpace:
      begin
        if ArgCount = 0 then
        begin
          CallContextSeq(Id, Context, ContextItem, A);
          { a context value of several items or none (XPath 4.0) }
          if A.Count > 1 then
            FailCall(Id, 'XPTY0004', ': more than one item');
          S := '';
          if A.Count = 1 then
            S := StringOf(A.Items[0]);
        end
        else
          S := CallStrArg(Index, 0, Context, Position, Size, ContextItem);
        if Id = xfnStringLength then
          Output := SingleSeq(IntegerItemOf(CodePointLength(S)))
        else
          Output := LandrixXmlXPathStringItem(NormalizeSpace(S));
      end;
  else
    S := CallStrArg(Index, 0, Context, Position, Size, ContextItem);
    if Xp40 and (Id = xfnLowerCase) then
      Output := LandrixXmlXPathStringItem(LowerCase40(S))
    else
      Output := LandrixXmlXPathStringItem(MapCase(S, Id = xfnUpperCase));
  end;
end;

{ E1, E2, ...: a list that grows by one expression at a time ("$list, $x"
  in fn:fold-left, a recursive function or xsl:iterate) is not copied
  each time: if E1 is the whole result of an earlier sequence expression
  (the same storage and number of items, one of FGrown), the other items
  are written behind its last one. Whoever holds the shorter value still
  sees its own items, as nothing reads behind Count and nothing changes
  the items of a value. Only one value may continue the storage: its
  entry is taken out of FGrown before the others are evaluated and put
  back with the new number of items, so a second "$list, $y" from the
  same $list finds none and copies it. }
procedure TLandrixXmlXPathEvaluator.EvalSequenceExpr(Index: Integer; Context: Integer; Position, Size: Integer;
  const ContextItem: TLandrixXmlXPathSequence; var Output: TLandrixXmlXPathSequence);
const
  { shorter results are copied }
  MinGrown = 32;
var
  A: TLandrixXmlXPathSequence;
  I, G: Integer;
begin
  Output := LandrixXmlXPathEmpty;
  G := -1;
  for I := 0 to Integer(High(FNodes[Index].Children)) do
  begin
    A := Eval(FNodes[Index].Children[I], Context, Position, Size, ContextItem);
    if (I = 0) and (A.Count >= MinGrown) then
    begin
      G := Integer(High(FGrown));
      while (G >= 0) and ((Pointer(FGrown[G].Items) <> Pointer(A.Items)) or (FGrown[G].Count <> A.Count)) do
        Dec(G);
      if G >= 0 then
      begin
        FGrown[G] := LandrixXmlXPathEmpty;
        Output := A;
        Continue;
      end;
    end;
    AppendAll(Output, A);
  end;
  if Output.Count >= MinGrown then
  begin
    if G < 0 then
    begin
      G := FGrownNext;
      FGrownNext := (FGrownNext + 1) mod Length(FGrown);
    end;
    FGrown[G] := Output;
  end;
end;

procedure TLandrixXmlXPathEvaluator.EvalLiteral(Index: Integer; var Output: TLandrixXmlXPathSequence);
var
  N: ^TLandrixXmlXPathAstNode;
begin
  N := @FNodes[Index];
  case N^.Kind of
    xakString:
      Output := LandrixXmlXPathStringItem(N^.Text);
    xakInteger:
      Output := SingleSeq(IntegerItem(N^.Decimal));
    xakDecimal:
      Output := SingleSeq(DecimalItem(N^.Decimal));
  else
    Output := SingleSeq(DoubleItem(N^.DoubleValue));
  end;
end;

procedure TLandrixXmlXPathEvaluator.EvalFilter(Index: Integer; Context: Integer; Position, Size: Integer;
  const ContextItem: TLandrixXmlXPathSequence; var Output: TLandrixXmlXPathSequence);
var
  A: TLandrixXmlXPathSequence;
  Mark, Split: Integer;
begin
  { what the input leaves unknown goes to the predicates, which resolve
    it or pass it on }
  Mark := FMinFailed;
  FMinFailed := MaxInt;
  try
    A := Eval(FNodes[Index].Children[0], Context, Position, Size, ContextItem);
  finally
    Split := FMinFailed;
    FMinFailed := Mark;
  end;
  Output := ApplyPredicates(FNodes[Index].Predicates, A, Split);
end;

{ E1 ! E2 ! ...: each operand after the first is evaluated with every
  item of the value so far as the context item (position and size of
  that value); the results are concatenated in order, duplicates and
  all (no sorting into document order as with "/"). }
procedure TLandrixXmlXPathEvaluator.EvalSimpleMap(Index: Integer; Context: Integer; Position, Size: Integer;
  const ContextItem: TLandrixXmlXPathSequence; var Output: TLandrixXmlXPathSequence);
var
  K, I, Operand: Integer;
  Current, Next, Ctx: TLandrixXmlXPathSequence;
begin
  Current := Eval(FNodes[Index].Children[0], Context, Position, Size, ContextItem);
  for K := 1 to Integer(High(FNodes[Index].Children)) do
  begin
    Operand := FNodes[Index].Children[K];
    Next := LandrixXmlXPathEmpty;
    for I := 0 to Current.Count - 1 do
    begin
      Ctx := SingleSeq(Current.Items[I]);
      AppendAll(Next, Eval(Operand, Current.Items[I].Node, I + 1, Current.Count, Ctx));
    end;
    Current := Next;
  end;
  Output := Current;
end;

procedure TLandrixXmlXPathEvaluator.EvalForSomeEvery(Index: Integer; Context: Integer; Position, Size: Integer;
  const ContextItem: TLandrixXmlXPathSequence; var Output: TLandrixXmlXPathSequence);
var
  Left: Boolean;
  Body, SavedBody: Integer;
  SavedCache: TObject;
  SavedHave, SavedValue: array[0..1] of Boolean;
begin
  Output := LandrixXmlXPathEmpty;
  Body := FNodes[Index].Children[Integer(High(FNodes[Index].Children))];
  if (FNodes[Index].Kind in [xakSome, xakEvery]) and (FCache <> nil) and
    (TExpressionCache(FCache).LoopFree[Body] <> 0) then
  begin
    { the operands of the condition that do not depend on the items are
      evaluated once for the whole loop (see LoopOperand); a loop around
      this one keeps its own values }
    SavedCache := FLoopCache;
    SavedBody := FLoopBody;
    SavedHave[0] := FLoopHave[0];
    SavedHave[1] := FLoopHave[1];
    SavedValue[0] := FLoopValue[0];
    SavedValue[1] := FLoopValue[1];
    FLoopCache := FCache;
    FLoopBody := Body;
    FLoopHave[0] := False;
    FLoopHave[1] := False;
    try
      Left := EvalQuantified(Index, 0, Context, Position, Size, ContextItem, FNodes[Index].Kind, Output);
    finally
      FLoopCache := SavedCache;
      FLoopBody := SavedBody;
      FLoopHave[0] := SavedHave[0];
      FLoopHave[1] := SavedHave[1];
      FLoopValue[0] := SavedValue[0];
      FLoopValue[1] := SavedValue[1];
    end;
  end
  else
    Left := EvalQuantified(Index, 0, Context, Position, Size, ContextItem, FNodes[Index].Kind, Output);
  case FNodes[Index].Kind of
    xakSome:
      Output := BooleanSeq(Left);
    xakEvery:
      Output := BooleanSeq(not Left);
  else
    { for: the collected items }
  end;
end;

{ let: each binding in turn, then the return expression. A binding is
  evaluated when its variable is first read (ReadLetBinding), in the
  focus of the let, as Saxon: a binding the result does not use is never
  evaluated (no error, no xsl:message). The slots are emptied afterwards
  so that the values do not outlive the expression. }
procedure TLandrixXmlXPathEvaluator.EvalLet(Index: Integer; Context: Integer; Position, Size: Integer;
  const ContextItem: TLandrixXmlXPathSequence; var Output: TLandrixXmlXPathSequence);
var
  I, Last, K: Integer;
begin
  Last := Integer(High(FNodes[Index].Children));
  for I := 0 to Last - 1 do
  begin
    K := FLocalBase + FNodes[Index].Slots[I] - FExpr.FirstLocalSlot;
    FLetBindings[K].Node := FNodes[Index].Children[I];
    FLetBindings[K].Context := Context;
    FLetBindings[K].Position := Position;
    FLetBindings[K].Size := Size;
    FLetBindings[K].ContextItem := ContextItem;
    FLocals[K].Items := nil;
    FLocals[K].Count := -1;
  end;
  try
    { the typed variable of a for, some or every: converted in any case }
    if FNodes[Index].Op = 1 then
      for I := 0 to Last - 1 do
        ReadLetBinding(FLocalBase + FNodes[Index].Slots[I] - FExpr.FirstLocalSlot);
    Output := Eval(FNodes[Index].Children[Last], Context, Position, Size, ContextItem);
  finally
    for I := 0 to Last - 1 do
    begin
      K := FLocalBase + FNodes[Index].Slots[I] - FExpr.FirstLocalSlot;
      FLocals[K] := LandrixXmlXPathEmpty;
      FLetBindings[K].ContextItem := LandrixXmlXPathEmpty;
    end;
  end;
end;

{ the value of the let binding in local K (FLocals[K].Count is -1 until
  then): evaluated in the let's focus, then kept. An error leaves the
  binding unevaluated. }
function TLandrixXmlXPathEvaluator.ReadLetBinding(K: Integer): TLandrixXmlXPathSequence;
var
  Node, Context, Position, Size: Integer;
  ContextItem: TLandrixXmlXPathSequence;
  SavedPattern, SavedFinal: Boolean;
begin
  Node := FLetBindings[K].Node;
  Context := FLetBindings[K].Context;
  Position := FLetBindings[K].Position;
  Size := FLetBindings[K].Size;
  ContextItem := FLetBindings[K].ContextItem;
  if FLazyDepth + FLetDepth >= MaxLazyDepth then
    raise ELandrixXmlXPathLimitStop.CreateXPathAt(xecLimit, 'FOER0000', LazyStopText + ' deeper than ' +
      IntToStr(MaxLazyDepth), 0, 0);
  { a variable read in a pattern still has its value as an expression }
  SavedPattern := FPattern;
  SavedFinal := FFinal;
  FPattern := False;
  Inc(FLetDepth);
  try
    Result := Eval(Node, Context, Position, Size, ContextItem);
  finally
    Dec(FLetDepth);
    FPattern := SavedPattern;
    FFinal := SavedFinal;
  end;
  { FLocals may have grown during the evaluation }
  FLocals[K] := Result;
  FLetBindings[K].ContextItem := LandrixXmlXPathEmpty;
end;

{ for member/key/value and "at" (XPath 4.0, section 4.13.1): one binding,
  its variables written for each member, entry or item }
procedure TLandrixXmlXPathEvaluator.EvalForEach(Index: Integer; Context: Integer; Position, Size: Integer;
  const ContextItem: TLandrixXmlXPathSequence; var Output: TLandrixXmlXPathSequence);
var
  Input, Collected: TLandrixXmlXPathSequence;
  Keys: TLandrixXmlXPathItems;
  Values: TArrayMembers;
  I, J, Op, At, Last: Integer;
  Number: Int64;

  procedure Return;
  begin
    Inc(Number);
    if At >= 0 then
      WriteLocal(FNodes[Index].Slots[At], SingleSeq(IntegerItemOf(Number)));
    AppendAll(Collected, Eval(FNodes[Index].Children[1], Context, Position, Size, ContextItem));
  end;

begin
  Op := FNodes[Index].Op;
  Last := Integer(High(FNodes[Index].Slots));
  At := 1;
  if Op = 4 then
    At := 2;
  if At > Last then
    At := -1;
  Number := 0;
  Collected := LandrixXmlXPathEmpty;
  Input := Eval(FNodes[Index].Children[0], Context, Position, Size, ContextItem);
  { arrays and maps are needed: a JNode stands for its value }
  if Op > 0 then
    Input := JValues(Input);
  try
    for I := 0 to Input.Count - 1 do
      if Op = 0 then
      begin
        WriteLocal(FNodes[Index].Slots[0], SingleSeq(Input.Items[I]));
        Return;
      end
      else if Op = 1 then
      begin
        if Input.Items[I].Kind <> xikArray then
          Fail('XPTY0141', '"for member" needs arrays, not ' + KindName(Input.Items[I].Kind));
        CheckContainer(Input.Items[I]);
        ArrayMembersOf(ItemArray(Input.Items[I]), Values);
        for J := 0 to Integer(Length(Values)) - 1 do
        begin
          WriteLocal(FNodes[Index].Slots[0], OwnSequence(Values[J]));
          Return;
        end;
      end
      else
      begin
        if Input.Items[I].Kind <> xikMap then
          Fail('XPTY0141', '"for key" and "for value" need maps, not ' + KindName(Input.Items[I].Kind));
        CheckContainer(Input.Items[I]);
        ItemMap(Input.Items[I]).GetEntries(Keys, Values);
        for J := 0 to Integer(Length(Values)) - 1 do
        begin
          if Op = 3 then
            WriteLocal(FNodes[Index].Slots[0], OwnSequence(Values[J]))
          else
            WriteLocal(FNodes[Index].Slots[0], SingleSeq(Keys[J]));
          if Op = 4 then
            WriteLocal(FNodes[Index].Slots[1], OwnSequence(Values[J]));
          Return;
        end;
      end;
  finally
    for J := 0 to Last do
      WriteLocal(FNodes[Index].Slots[J], LandrixXmlXPathEmpty);
  end;
  Output := Collected;
end;

{ E1 -> E2, and the body of a focus function (XPath 4.0, sections 4.20
  and 4.6.6.1): E2 with the value of E1 as its context value, position and
  size 1. A single node is the context node as well; an empty value has
  Count 0 and an array that is not nil (an absent one has nil). }
procedure TLandrixXmlXPathEvaluator.EvalPipeline(Index: Integer; Context: Integer; Position, Size: Integer;
  const ContextItem: TLandrixXmlXPathSequence; var Output: TLandrixXmlXPathSequence);
var
  Value: TLandrixXmlXPathSequence;
  Node: Integer;
begin
  Value := Eval(FNodes[Index].Children[0], Context, Position, Size, ContextItem);
  Node := -1;
  if Value.Count = 1 then
  begin
    if Value.Items[0].Kind = xikNode then
      Node := Value.Items[0].Node;
  end
  else if Value.Count = 0 then
  begin
    Value.Items := nil;
    SetLength(Value.Items, 1);
    InitItem(Value.Items[0], xikNone);
  end;
  Output := Eval(FNodes[Index].Children[1], Node, 1, 1, Value);
end;

{ "/" without a context node: none is an error, a context value of
  several nodes (XPath 4.0) gives the root of each }
procedure TLandrixXmlXPathEvaluator.ContextRoots(const ContextItem: TLandrixXmlXPathSequence;
  var Output: TLandrixXmlXPathSequence);
var
  Roots: TLandrixXmlXPathSequence;
  Item: TLandrixXmlXPathItem;
  I: Integer;
begin
  if ContextItem.Items = nil then
    Fail('XPDY0002', 'the context item for "/" is absent');
  Roots := LandrixXmlXPathEmpty;
  for I := 0 to ContextItem.Count - 1 do
  begin
    if ContextItem.Items[I].Kind = xikNode then
      AppendAll(Roots, LandrixXmlXPathNodeItem(DocumentRootOf(ContextItem.Items[I].Node)))
    else
    begin
      if not Xp40 then
        Fail('XPTY0020', 'the context item for "/" is not a node');
      { the root of the tree of a JNode }
      Item := OriginOf(ContextItem.Items[I], 'the context item for "/"');
      while ItemJNode(Item).FParent <> nil do
        Item.Payload := ItemJNode(Item).FParent;
      LandrixXmlXPathAppend(Roots, Item);
    end;
  end;
  if Roots.Count > 1 then
    SortGNodes(Roots);
  Output := Roots;
end;

{ An axis step without a context node: as ContextRoots, the nodes the
  step gives for each in document order }
procedure TLandrixXmlXPathEvaluator.ContextSteps(Index: Integer; const ContextItem: TLandrixXmlXPathSequence;
  var Output: TLandrixXmlXPathSequence);
var
  Found: TLandrixXmlXPathSequence;
  I: Integer;
begin
  if ContextItem.Items = nil then
    Fail('XPDY0002', 'the context item for an axis step is absent');
  Found := LandrixXmlXPathEmpty;
  for I := 0 to ContextItem.Count - 1 do
  begin
    if ContextItem.Items[I].Kind = xikNode then
      StepAppend(Index, ContextItem.Items[I].Node, FNodes[Index].Axis, Found)
    else if Xp40 then
      JStepAppend(Index, OriginOf(ContextItem.Items[I], 'the context item for an axis step'), FNodes[Index].Axis,
        Found)
    else
      Fail('XPTY0020', 'the context item for an axis step is not a node');
  end;
  if ContextItem.Count > 1 then
    SortGNodes(Found);
  Output := Found;
end;

procedure TLandrixXmlXPathEvaluator.EvalIf(Index: Integer; Context: Integer; Position, Size: Integer;
  const ContextItem: TLandrixXmlXPathSequence; var Output: TLandrixXmlXPathSequence);
var
  A: TLandrixXmlXPathSequence;
begin
  A := Eval(FNodes[Index].Children[0], Context, Position, Size, ContextItem);
  if SequenceBoolean(A) then
    Output := Eval(FNodes[Index].Children[1], Context, Position, Size, ContextItem)
  else
    Output := Eval(FNodes[Index].Children[2], Context, Position, Size, ContextItem);
end;

{ The effective boolean value of operand Which (0 left, 1 right) of the
  condition of the some or every being evaluated. An operand that is the
  same for every item is evaluated when it is first needed and kept for
  the loop; one that raises an error is evaluated again, so the error
  comes where it came before. }
function TLandrixXmlXPathEvaluator.LoopOperand(Index, Which: Integer; Context: Integer; Position, Size: Integer;
  const ContextItem: TLandrixXmlXPathSequence): Boolean;
begin
  if (FCache <> FLoopCache) or (TExpressionCache(FLoopCache).LoopFree[Index] and (1 shl Which) = 0) then
  begin
    Result := SequenceBoolean(Eval(FNodes[Index].Children[Which], Context, Position, Size, ContextItem));
    Exit;
  end;
  if not FLoopHave[Which] then
  begin
    Result := SequenceBoolean(Eval(FNodes[Index].Children[Which], Context, Position, Size, ContextItem));
    { a loop inside the operand has restored these fields }
    FLoopValue[Which] := Result;
    FLoopHave[Which] := True;
  end;
  Result := FLoopValue[Which];
end;

procedure TLandrixXmlXPathEvaluator.EvalAndOr(Index: Integer; Context: Integer; Position, Size: Integer;
  const ContextItem: TLandrixXmlXPathSequence; var Output: TLandrixXmlXPathSequence);
var
  Left, Right: Boolean;
  LeftError: ELandrixXmlXPathError;
  LeftRaised, LeftCoercion: Boolean;
  ErrCode, ErrMsg: string;
  ErrLib: TLandrixXmlErrorCode;
begin
  { like Saxon: an error in one operand does not matter if the other one
    decides }
  LeftError := nil;
  LeftRaised := False;
  LeftCoercion := False;
  Left := False;
  ErrCode := '';
  ErrMsg := '';
  ErrLib := xecXPath;
  try
    if Index = FLoopBody then
      Left := LoopOperand(Index, 0, Context, Position, Size, ContextItem)
    else
      Left := SequenceBoolean(Eval(FNodes[Index].Children[0], Context, Position, Size, ContextItem));
  except
    on E: ELandrixXmlXPathError do
    begin
      { XPath 1.0 compatibility mode evaluates the left operand first and
        stops at its error (XPath 2.0, 3.6); Saxon (its profile) lets the
        right operand decide there too }
      if Xp10 and Xp20 then
        raise;
      { a limit stop depends on where the evaluation started: raised at
        once, so that no ordinary error of the other operand replaces it
        (a variable would keep that one as its value) }
      if IsLimitStop(E) then
        raise;
      LeftError := E;
      LeftRaised := E is ELandrixXmlXPathRaised;
      LeftCoercion := E is ELandrixXmlXPathCoercionError;
      ErrCode := E.XPathCode;
      ErrMsg := Copy(E.Message, Length(E.XPathCode) + 3, MaxInt);
      ErrLib := E.Code;
    end;
  end;
  if (LeftError = nil) and (Left = (FNodes[Index].Kind = xakOr)) then
  begin
    Output := BooleanSeq(Left);
    Exit;
  end;
  if Index = FLoopBody then
    Right := LoopOperand(Index, 1, Context, Position, Size, ContextItem)
  else
    Right := SequenceBoolean(Eval(FNodes[Index].Children[1], Context, Position, Size, ContextItem));
  if LeftError <> nil then
  begin
    if Right = (FNodes[Index].Kind = xakOr) then
    begin
      Output := BooleanSeq(Right);
      Exit;
    end;
    if LeftRaised then
      raise ELandrixXmlXPathRaised.CreateXPath(ErrCode, ErrMsg)
    else if LeftCoercion then
      raise ELandrixXmlXPathCoercionError.CreateXPathAt(ErrLib, ErrCode, ErrMsg, 0, 0)
    else
      { the library code too (xecUnsupported stays unsupported) }
      raise ELandrixXmlXPathError.CreateXPathAt(ErrLib, ErrCode, ErrMsg, 0, 0);
  end;
  Output := BooleanSeq(Right);
end;

{ "=", "!=", "<", ...: in a procedure of its own, as the most frequent
  operator in predicates }
const
  { the operands of a general comparison with fewer items are compared
    item by item }
  MinValueList = 32;

type
  { A long operand of a general comparison with "=", kept while the same
    sequence (the value of a variable, a list of literals) is compared
    again: atomized once, and from its second comparison on (or the first
    with several values) with a hash table of its strings }
  TValueList = class
  public
    { the sequence as evaluated: the reference keeps its array from being
      freed, so the same array is the same sequence }
    Raw: TLandrixXmlXPathSequence;
    Values: TLandrixXmlXPathSequence;
    Used: Integer;
    { Looked: whether all values are strings (or untyped) was looked at }
    Looked, Strings: Boolean;
    { open addressing over Values: index + 1, 0 = free }
    Slots: array of Integer;
    function Find(const Text: TLandrixXmlUtf8; out Slot: Integer): Boolean;
    procedure Look;
  end;

{ compared by its text with every other such value (xs:anyURI is not
  one: an untyped value beside it is cast, see ComparePairConverted) }
function IsPlainText(Kind: TLandrixXmlXPathItemKind): Boolean;
begin
  Result := IsStringLike(Kind) and (Kind <> xikAnyUri);
end;

{ The values come from documents: the salted hash. }
function TValueList.Find(const Text: TLandrixXmlUtf8; out Slot: Integer): Boolean;
var
  H: Cardinal;
  Mask: Integer;
begin
  Mask := Integer(Length(Slots)) - 1;
  H := LandrixXmlHashSalt;
  if Text <> '' then
    H := LandrixXmlHashBytes(PAnsiChar(Text), Length(Text), H);
  Slot := Integer(LandrixXmlHashFinish(H) and Cardinal(Mask));
  Result := True;
  while Slots[Slot] <> 0 do
  begin
    if Values.Items[Slots[Slot] - 1].Text = Text then
      Exit;
    Slot := (Slot + 1) and Mask;
  end;
  Result := False;
end;

procedure TValueList.Look;
var
  I, Size, Slot: Integer;
begin
  Looked := True;
  for I := 0 to Values.Count - 1 do
    if not IsPlainText(Values.Items[I].Kind) then
      Exit;
  Size := 64;
  while Size div 2 < Values.Count do
    Size := 2 * Size;
  SetLength(Slots, Size);
  for I := 0 to Size - 1 do
    Slots[I] := 0;
  for I := 0 to Values.Count - 1 do
    if not Find(Values.Items[I].Text, Slot) then
      Slots[Slot] := I + 1;
  Strings := True;
end;

function TLandrixXmlXPathEvaluator.FindValueList(const S: TLandrixXmlXPathSequence): TObject;
var
  I: Integer;
begin
  for I := 0 to High(FValueLists) do
    if (FValueLists[I] <> nil) and
      (Pointer(TValueList(FValueLists[I]).Raw.Items) = Pointer(S.Items)) and
      (TValueList(FValueLists[I]).Raw.Count = S.Count) then
    begin
      Result := FValueLists[I];
      Exit;
    end;
  Result := nil;
end;

{ S atomized; a long sequence is remembered with its values. One that was
  compared only once makes room for another first. }
function TLandrixXmlXPathEvaluator.ListValues(const S: TLandrixXmlXPathSequence): TLandrixXmlXPathSequence;
var
  L: TValueList;
  I, N, Free: Integer;
begin
  if S.Count < MinValueList then
  begin
    Result := Atomize(S);
    Exit;
  end;
  L := TValueList(FindValueList(S));
  if L <> nil then
  begin
    Result := L.Values;
    Exit;
  end;
  Result := Atomize(S);
  Free := -1;
  { round robin: the other operand, remembered just before, stays }
  for I := High(FValueLists) downto 0 do
  begin
    N := (FValueListNext + I) mod Length(FValueLists);
    if (FValueLists[N] = nil) or (TValueList(FValueLists[N]).Used < 2) then
      Free := N;
  end;
  if Free < 0 then
    Free := FValueListNext;
  FValueListNext := (Free + 1) mod Length(FValueLists);
  if FValueLists[Free] = nil then
    FValueLists[Free] := TValueList.Create;
  L := TValueList(FValueLists[Free]);
  L.Raw := S;
  L.Values := Result;
  L.Used := 0;
  L.Looked := False;
  L.Strings := False;
  L.Slots := nil;
end;

{ Found: whether one of Values is in the remembered sequence S. False if
  that is not decided here: S is not remembered or compared for the
  first time (with a few values a table costs more), or a value on
  either side is not compared by its text. }
function TLandrixXmlXPathEvaluator.InValueList(const S, Values: TLandrixXmlXPathSequence;
  out Found: Boolean): Boolean;
var
  L: TValueList;
  I, Slot: Integer;
begin
  Result := False;
  Found := False;
  L := TValueList(FindValueList(S));
  if L = nil then
    Exit;
  if L.Used < 2 then
    Inc(L.Used);
  if (L.Used < 2) and (Values.Count < 4) then
    Exit;
  if not L.Looked then
    L.Look;
  if not L.Strings then
    Exit;
  for I := 0 to Values.Count - 1 do
    if not IsPlainText(Values.Items[I].Kind) then
      Exit;
  Result := True;
  for I := 0 to Values.Count - 1 do
    if L.Find(Values.Items[I].Text, Slot) then
    begin
      Found := True;
      Exit;
    end;
end;

{ GeneralCompare of A and B (ListValues of RawA and RawB); strings are
  looked up in the longer operand instead of compared pair by pair. }
function TLandrixXmlXPathEvaluator.CompareLists(const RawA, A, RawB, B: TLandrixXmlXPathSequence;
  Op: TLandrixXmlXPathCompare): Boolean;
begin
  { the table has the strings as they are, not folded }
  if (Op = xpcEq) and (FExpr.Collation = xclCodepoint) then
    if (B.Count >= A.Count) and (RawB.Count >= MinValueList) then
    begin
      if InValueList(RawB, A, Result) then
        Exit;
    end
    else if RawA.Count >= MinValueList then
      if InValueList(RawA, B, Result) then
        Exit;
  Result := GeneralCompare(A, B, Op, Xp20, FImplicitTimeZone, FExpr);
end;

{ The operand (1 or 0) of the comparison Index that is a range "A to B"
  whose integers need not be made (see EvalRangeCompare), else -1. A
  range that is kept (its bounds do not depend on the focus) stays as it
  is unless its bounds are literals or variables: they would be
  evaluated each time. }
function TLandrixXmlXPathEvaluator.RangeOperand(Index, Context: Integer): Integer;
var
  I, N: Integer;

  function Simple(Bound: Integer): Boolean;
  begin
    if FNodes[Bound].Kind = xakNegate then
      Bound := FNodes[Bound].Children[0];
    Result := FNodes[Bound].Kind in [xakInteger, xakVariable];
  end;

begin
  Result := -1;
  for I := 1 downto 0 do
  begin
    N := FNodes[Index].Children[I];
    if (FNodes[N].Kind = xakRange) and ((FCache = nil) or (Context < 0) or
      not TExpressionCache(FCache).Flags[N] or
      Simple(FNodes[N].Children[0]) and Simple(FNodes[N].Children[1])) then
    begin
      Result := I;
      Exit;
    end;
  end;
end;

{ The operands of "to" in XPath 4.0, converted to xs:integer? by the
  coercion rules: the xs:decimal 3.0 (such as ceiling() gives) is 3 }
procedure TLandrixXmlXPathEvaluator.CoerceBounds(var A, B: TLandrixXmlXPathSequence);

  procedure Bound(var S: TLandrixXmlXPathSequence);
  begin
    if (S.Count = 1) and (BasicKind(S.Items[0].Kind) = xikDecimal) then
      S := ConvertTo(S, ParsedType('xs:integer?'), '"to"', False);
  end;

begin
  if not Xp40 then
    Exit;
  Bound(A);
  Bound(B);
end;

{ "X = (A to B)", the range in the operand Side: integers are compared
  with the bounds, so a long range (the characters of XML) costs
  nothing. Any other operand is compared with the integers of the range. }
procedure TLandrixXmlXPathEvaluator.EvalRangeCompare(Index, Side: Integer; Context: Integer; Position, Size: Integer;
  const ContextItem: TLandrixXmlXPathSequence; var Output: TLandrixXmlXPathSequence);
var
  X, Lo, Hi: TLandrixXmlXPathSequence;
  I: Integer;
  Bounds, Found: Boolean;

  procedure EvalBounds(N: Integer);
  begin
    Lo := Atomize(Eval(FNodes[N].Children[0], Context, Position, Size, ContextItem));
    Hi := Atomize(Eval(FNodes[N].Children[1], Context, Position, Size, ContextItem));
    CoerceBounds(Lo, Hi);
  end;

begin
  if Side = 0 then
    EvalBounds(FNodes[Index].Children[0]);
  X := Atomize(Eval(FNodes[Index].Children[1 - Side], Context, Position, Size, ContextItem));
  if Side = 1 then
    EvalBounds(FNodes[Index].Children[1]);
  Bounds := (Lo.Count = 1) and (Hi.Count = 1) and (BasicKind(Lo.Items[0].Kind) = xikInteger) and
    (BasicKind(Hi.Items[0].Kind) = xikInteger);
  I := 0;
  while Bounds and (I < X.Count) do
  begin
    Bounds := BasicKind(X.Items[I].Kind) = xikInteger;
    Inc(I);
  end;
  if Bounds then
  begin
    Found := False;
    I := 0;
    while not Found and (I < X.Count) do
    begin
      Found := (LandrixXmlDecimalCompare(ItemDecimal(X.Items[I]), ItemDecimal(Lo.Items[0])) >= 0) and
        (LandrixXmlDecimalCompare(ItemDecimal(X.Items[I]), ItemDecimal(Hi.Items[0])) <= 0);
      Inc(I);
    end;
  end
  else if Side = 0 then
    Found := GeneralCompare(RangeOf(Lo, Hi, Xp20), X, xpcEq, Xp20, FImplicitTimeZone, FExpr)
  else
    Found := GeneralCompare(X, RangeOf(Lo, Hi, Xp20), xpcEq, Xp20, FImplicitTimeZone, FExpr);
  Output := BooleanSeq(Found);
end;

procedure TLandrixXmlXPathEvaluator.EvalGeneralCompare(Index: Integer; Context: Integer; Position, Size: Integer;
  const ContextItem: TLandrixXmlXPathSequence; var Output: TLandrixXmlXPathSequence);
var
  A, B, RawA, RawB: TLandrixXmlXPathSequence;
  Side: Integer;
begin
  if Xp10 then
  begin
    A := Eval(FNodes[Index].Children[0], Context, Position, Size, ContextItem);
    B := Eval(FNodes[Index].Children[1], Context, Position, Size, ContextItem);
    Output := BooleanSeq(GeneralCompare10(A, B, TLandrixXmlXPathCompare(FNodes[Index].Op)));
    Exit;
  end;
  if TLandrixXmlXPathCompare(FNodes[Index].Op) = xpcEq then
  begin
    Side := RangeOperand(Index, Context);
    if Side >= 0 then
    begin
      EvalRangeCompare(Index, Side, Context, Position, Size, ContextItem, Output);
      Exit;
    end;
    RawA := Eval(FNodes[Index].Children[0], Context, Position, Size, ContextItem);
    A := ListValues(RawA);
    RawB := Eval(FNodes[Index].Children[1], Context, Position, Size, ContextItem);
    B := ListValues(RawB);
    Output := BooleanSeq(CompareLists(RawA, A, RawB, B, xpcEq));
    Exit;
  end;
  A := Atomize(Eval(FNodes[Index].Children[0], Context, Position, Size, ContextItem));
  B := Atomize(Eval(FNodes[Index].Children[1], Context, Position, Size, ContextItem));
  Output := BooleanSeq(GeneralCompare(A, B, TLandrixXmlXPathCompare(FNodes[Index].Op), Xp20, FImplicitTimeZone,
    FExpr));
end;

{ The value comparisons, the range and the arithmetic operators }
{ EvalOperator in XPath 1.0 compatibility mode (a method of its own:
  its temporaries do not enlarge the frame of EvalOperator, which deep
  recursion goes through): arithmetic on the first items as xs:double,
  NaN for an empty operand; unary minus makes any value a number (a date
  gives NaN), as Saxon; the range operands are xs:integer?, the first
  item of each }
procedure TLandrixXmlXPathEvaluator.EvalOperator10(Index: Integer; Context: Integer; Position, Size: Integer;
  const ContextItem: TLandrixXmlXPathSequence; var Output: TLandrixXmlXPathSequence);
var
  A, B: TLandrixXmlXPathSequence;
  X, Y: TLandrixXmlXPathItem;

  { the first item atomized: an array of more than one value is no
    single operand }
  function FirstAtomized(Child: Integer): TLandrixXmlXPathSequence;
  begin
    Result := Atomize(FirstOnly(Eval(Child, Context, Position, Size, ContextItem)));
    if Result.Count > 1 then
      Fail('XPTY0004', 'a sequence of more than one item is not allowed as an operand in XPath 1.0 ' +
        'compatibility mode (an array of ' + IntToStr(Result.Count) + ' values)');
  end;

begin
  if FNodes[Index].Kind = xakRange then
  begin
    A := FirstAtomized(FNodes[Index].Children[0]);
    B := FirstAtomized(FNodes[Index].Children[1]);
    Output := RangeOf(A, B, Xp20);
    Exit;
  end;
  if FNodes[Index].Kind = xakNegate then
  begin
    A := FirstOnly(Eval(FNodes[Index].Children[0], Context, Position, Size, ContextItem));
    Output := SingleSeq(UnaryOp(Number10(A), True, Xp20));
  end
  else if FNodes[Index].Kind = xakUnaryPlus then
    Output := SingleSeq(UnaryOp(Operand10(FirstAtomized(FNodes[Index].Children[0])), False, Xp20))
  else
  begin
    X := Operand10(FirstAtomized(FNodes[Index].Children[0]));
    Y := Operand10(FirstAtomized(FNodes[Index].Children[1]));
    Output := SingleSeq(Arithmetic(X, Y, TLandrixXmlXPathArithmetic(FNodes[Index].Op), Xp20,
      FImplicitTimeZone));
  end;
end;

procedure TLandrixXmlXPathEvaluator.EvalOperator(Index: Integer; Context: Integer; Position, Size: Integer;
  const ContextItem: TLandrixXmlXPathSequence; var Output: TLandrixXmlXPathSequence);
var
  A, B: TLandrixXmlXPathSequence;
begin
  if Xp10 and (FNodes[Index].Kind <> xakValueCompare) then
  begin
    EvalOperator10(Index, Context, Position, Size, ContextItem, Output);
    Exit;
  end;
  A := Atomize(Eval(FNodes[Index].Children[0], Context, Position, Size, ContextItem));
  if FNodes[Index].Kind in [xakNegate, xakUnaryPlus] then
  begin
    if A.Count = 0 then
      Output := LandrixXmlXPathEmpty
    else
    begin
      if A.Count > 1 then
        Fail('XPTY0004', 'a unary minus needs a single item');
      Output := SingleSeq(UnaryOp(A.Items[0], FNodes[Index].Kind = xakNegate, Xp20));
    end;
    Exit;
  end;
  B := Atomize(Eval(FNodes[Index].Children[1], Context, Position, Size, ContextItem));
  case FNodes[Index].Kind of
    xakValueCompare:
      if (A.Count = 0) or (B.Count = 0) then
        Output := LandrixXmlXPathEmpty
      else
      begin
        if (A.Count > 1) or (B.Count > 1) then
          Fail('XPTY0004', 'a value comparison needs single items');
        if FExpr.Collation <> xclCodepoint then
          Output := BooleanSeq(ValueCompareFolded(A.Items[0], B.Items[0],
            TLandrixXmlXPathCompare(FNodes[Index].Op), Xp20, FImplicitTimeZone, FExpr))
        else if Xp40 then
          Output := BooleanSeq(Holds(CompareOrder40(A.Items[0], B.Items[0], FImplicitTimeZone),
            TLandrixXmlXPathCompare(FNodes[Index].Op)))
        else
          Output := BooleanSeq(ValueCompare(A.Items[0], B.Items[0], TLandrixXmlXPathCompare(FNodes[Index].Op),
            Xp20, FImplicitTimeZone));
      end;
    xakRange:
      begin
        CoerceBounds(A, B);
        Output := RangeOf(A, B, Xp20);
      end;
  else
    if (A.Count = 0) or (B.Count = 0) then
      Output := LandrixXmlXPathEmpty
    else
    begin
      if (A.Count > 1) or (B.Count > 1) then
        Fail('XPTY0004', 'arithmetic needs single items');
      if not (Xp40 and ((A.Items[0].Kind in DurationKinds) or (B.Items[0].Kind in DurationKinds)) and
        ScaledDuration40(A.Items[0], B.Items[0], TLandrixXmlXPathArithmetic(FNodes[Index].Op), Output)) then
        Output := SingleSeq(Arithmetic(A.Items[0], B.Items[0], TLandrixXmlXPathArithmetic(FNodes[Index].Op), Xp20,
          FImplicitTimeZone));
    end;
  end;
end;

procedure TLandrixXmlXPathEvaluator.EvalUnion(Index: Integer; Context: Integer; Position, Size: Integer;
  const ContextItem: TLandrixXmlXPathSequence; var Output: TLandrixXmlXPathSequence);
var
  A, B: TLandrixXmlXPathSequence;
  I, Mark, Split: Integer;
begin
  Mark := FFailedCount;
  A := Eval(FNodes[Index].Children[0], Context, Position, Size, ContextItem);
  Split := FFailedCount;
  B := Eval(FNodes[Index].Children[1], Context, Position, Size, ContextItem);
  for I := 0 to A.Count - 1 do
    if not (A.Items[I].Kind in [xikNode, xikJNode]) then
      Fail('XPTY0004', 'the operands of "|" must be nodes');
  for I := 0 to B.Count - 1 do
    if not (B.Items[I].Kind in [xikNode, xikJNode]) then
      Fail('XPTY0004', 'the operands of "|" must be nodes');
  { a pattern: a node the left side failed on does not match, as Saxon
    tries the branches in order }
  if FPattern and (Split > Mark) then
    B := WithoutFailed(B, Mark, Split);
  { a new sequence: A may be the storage of a variable }
  Output := LandrixXmlXPathEmpty;
  AppendAll(Output, A);
  AppendAll(Output, B);
  SortGNodes(Output);
end;

procedure TLandrixXmlXPathEvaluator.EvalNodeCompare(Index: Integer; Context: Integer; Position, Size: Integer;
  const ContextItem: TLandrixXmlXPathSequence; var Output: TLandrixXmlXPathSequence);
var
  A, B: TLandrixXmlXPathSequence;
  Order: Integer;
begin
  A := Eval(FNodes[Index].Children[0], Context, Position, Size, ContextItem);
  B := Eval(FNodes[Index].Children[1], Context, Position, Size, ContextItem);
  if (A.Count = 0) or (B.Count = 0) then
    Output := LandrixXmlXPathEmpty
  else
  begin
    if (A.Count > 1) or (B.Count > 1) or not (A.Items[0].Kind in [xikNode, xikJNode]) or
      not (B.Items[0].Kind in [xikNode, xikJNode]) then
      Fail('XPTY0004', 'a node comparison needs single nodes');
    { document order, also across documents }
    Order := CompareGNodes(A.Items[0], B.Items[0]);
    case TLandrixXmlXPathCompare(FNodes[Index].Op) of
      xpcLt: Output := BooleanSeq(Order < 0);
      xpcGt: Output := BooleanSeq(Order > 0);
      xpcLe: Output := BooleanSeq(Order <= 0);
      xpcGe: Output := BooleanSeq(Order >= 0);
      xpcNe: Output := BooleanSeq(Order <> 0);
    else
      Output := BooleanSeq(Order = 0);
    end;
  end;
end;

procedure TLandrixXmlXPathEvaluator.EvalInstanceTreat(Index: Integer; Context: Integer; Position, Size: Integer;
  const ContextItem: TLandrixXmlXPathSequence; var Output: TLandrixXmlXPathSequence);
var
  A: TLandrixXmlXPathSequence;
  N: ^TLandrixXmlXPathAstNode;
begin
  if FNodes[Index].Kind = xakInstanceOf then
  begin
    A := Eval(FNodes[Index].Children[0], Context, Position, Size, ContextItem);
    N := @FNodes[Index];
    Output := BooleanSeq(SequenceMatches(A, N^.SequenceType));
  end
  else
  begin
    Output := Eval(FNodes[Index].Children[0], Context, Position, Size, ContextItem);
    N := @FNodes[Index];
    if not SequenceMatches(Output, N^.SequenceType) then
      Fail('XPDY0050', 'treat as ' + LandrixXmlXPathSequenceTypeName(N^.SequenceType) +
        ': the value does not match');
  end;
end;

procedure TLandrixXmlXPathEvaluator.EvalCast(Index: Integer; Context: Integer; Position, Size: Integer;
  const ContextItem: TLandrixXmlXPathSequence; var Output: TLandrixXmlXPathSequence);
var
  A: TLandrixXmlXPathSequence;
  N: ^TLandrixXmlXPathAstNode;
begin
  A := Eval(FNodes[Index].Children[0], Context, Position, Size, ContextItem);
  if Xp40 and CastValue40(Index, A, Output) then
    Exit;
  A := Atomize(A);
  N := @FNodes[Index];
  if N^.Kind = xakCastable then
  begin
    if A.Count = 0 then
      Output := BooleanSeq(N^.AllowEmpty)
    else if A.Count > 1 then
      Output := BooleanSeq(False)
    else if N^.AtomicType = xikQName then
      Output := BooleanSeq(CastableToQName(A.Items[0], FExpr, Xp20, FNodes[N^.Children[0]].Kind = xakString))
    else
      Output := BooleanSeq(Castable(A.Items[0], CastKind(A.Items[0], N^.AtomicType, Xp40), Xp20));
  end
  else if A.Count = 0 then
  begin
    if not N^.AllowEmpty then
      Fail('XPTY0004', 'an empty sequence cannot be cast to ' + LandrixXmlXPathAtomicTypeName(N^.AtomicType));
    Output := LandrixXmlXPathEmpty;
  end
  else
  begin
    if A.Count > 1 then
      Fail('XPTY0004', 'a sequence of several items cannot be cast');
    if N^.AtomicType = xikQName then
      Output := SingleSeq(CastToQName(A.Items[0], FExpr, Xp20, FNodes[N^.Children[0]].Kind = xakString))
    else
      Output := CastToSequence(A.Items[0], CastKind(A.Items[0], N^.AtomicType, Xp40), Xp20);
  end;
end;

{ Function conversion rules: the argument (or result) converted to the
  declared type: atomized, untypedAtomic cast to the atomic type,
  cardinality checked. }
function TLandrixXmlXPathEvaluator.CallUser(Def: TLandrixXmlXPathFunctionDef;
  const Args: array of TLandrixXmlXPathSequence; Compatible: Boolean): TLandrixXmlXPathSequence;
var
  SavedFrame: TLandrixXmlXPathSlots;
  SavedCurrent, I: Integer;
  SavedPattern, SavedInline: Boolean;
  SavedExpr: TLandrixXmlXPathCode;
  SavedBase: Integer;
  Empty, Value: TLandrixXmlXPathSequence;
begin
  EnterUser(@SavedBase);
  Inc(FDepth);
  SavedFrame := FFrame;
  SavedCurrent := FCurrentNode;
  SavedPattern := FPattern;
  SavedInline := FInlineBody;
  FInlineBody := False;
  { no current() inside a function, as in XSLT; its body is no pattern }
  FCurrentNode := -1;
  FPattern := False;
  FFrame := nil;
  try
    SetLength(FFrame, Def.FrameSize);
    for I := 0 to Def.FrameSize - 1 do
      ClearSlot(FFrame[I]);
    for I := 0 to Integer(High(Args)) do
    begin
      FFrame[Def.ParamSlots[I]].State := xssValue;
      Value := Args[I];
      if Compatible then
        Value := Argument10(Value, Def.ParamTypes[I]);
      FFrame[Def.ParamSlots[I]].Value := ConvertTo(Value, Def.ParamTypes[I], Def.Name,
        Def.Body.Profile = xppXPath20);
    end;
    for I := 0 to Integer(Length(Def.LocalSlots)) - 1 do
    begin
      FFrame[Def.LocalSlots[I]].State := xssLazy;
      FFrame[Def.LocalSlots[I]].Expression := Def.LocalExpressions[I];
      FFrame[Def.LocalSlots[I]].ContextNode := -1;
      if I < Length(Def.LocalTypes) then
        FFrame[Def.LocalSlots[I]].DeclaredType := Def.LocalTypes[I];
    end;
    Empty := LandrixXmlXPathEmpty;
    EnterExpression(CodeOf(Def.Body), SavedExpr, SavedBase);
    try
      Result := Eval(Def.Body.Root, -1, 0, 0, Empty);
    finally
      LeaveExpression(SavedExpr, SavedBase);
    end;
    Result := ConvertTo(Result, Def.ResultType, Def.Name, Def.Body.Profile = xppXPath20);
  finally
    FFrame := SavedFrame;
    FCurrentNode := SavedCurrent;
    FPattern := SavedPattern;
    FInlineBody := SavedInline;
    Dec(FDepth);
  end;
end;

{ A user function the caller implements; nested calls count towards
  MaxDepth as those of other user functions. }
function TLandrixXmlXPathEvaluator.CallHost(Def: TLandrixXmlXPathFunctionDef;
  const Args: array of TLandrixXmlXPathSequence; Context, Position, Size: Integer;
  const ContextItem: TLandrixXmlXPathSequence; Dynamic: Boolean): TLandrixXmlXPathSequence;
var
  Focus: TLandrixXmlXPathFocus;
  SavedPattern, SavedFinal, SavedDynamic, SavedInlineCall, SavedInlineBody: Boolean;
begin
  EnterUser(@Focus);
  { the focus as EvaluateInFocus takes it: a context node is never also
    the item (predicates and steps pass both) }
  Focus.Node := Context;
  Focus.Item := ContextItem;
  if (ContextItem.Count = 1) and (ContextItem.Items[0].Kind = xikNode) then
    Focus.Node := ContextItem.Items[0].Node;
  if Focus.Node >= 0 then
    Focus.Item := LandrixXmlXPathEmpty;
  Focus.Position := Position;
  Focus.Size := Size;
  { what the function evaluates is no pattern (as in CallUser) }
  SavedPattern := FPattern;
  SavedFinal := FFinal;
  FPattern := False;
  FFinal := False;
  SavedDynamic := FDynamicHostCall;
  FDynamicHostCall := Dynamic;
  SavedInlineCall := FInlineHostCall;
  SavedInlineBody := FInlineBody;
  FInlineHostCall := FInlineBody;
  FInlineBody := False;
  Inc(FDepth);
  try
    Result := Def.Host(Self, Def, Args, Focus);
  finally
    Dec(FDepth);
    FInlineBody := SavedInlineBody;
    FInlineHostCall := SavedInlineCall;
    FDynamicHostCall := SavedDynamic;
    FPattern := SavedPattern;
    FFinal := SavedFinal;
  end;
end;

{ --- function items ------------------------------------------------------ }

{ name#N: a function item; a focus-dependent built-in and a host function
  take the focus now, a context-dependent built-in the dynamic context,
  and a user function is that of this evaluator (so they depend on it) }
procedure TLandrixXmlXPathEvaluator.EvalFunctionRef(Index: Integer; Context: Integer; Position, Size: Integer;
  const ContextItem: TLandrixXmlXPathSequence; var Output: TLandrixXmlXPathSequence);
begin
  Output.Items := nil;
  Output.Count := 0;
  LandrixXmlXPathAppend(Output, FunctionRefItem(FNodes[Index], Context, Position, Size, ContextItem));
end;

{ The function item of the named function reference Node (also one
  fn:function-lookup made), in the focus given }
function TLandrixXmlXPathEvaluator.FunctionRefItem(const Node: TLandrixXmlXPathAstNode; Context: Integer;
  Position, Size: Integer; const ContextItem: TLandrixXmlXPathSequence): TLandrixXmlXPathItem;
var
  N: ^TLandrixXmlXPathAstNode;
  F: TFunctionValue;
  Item: TLandrixXmlXPathItem;
  Def: TLandrixXmlXPathFunctionDef;
begin
  N := @Node;
  F := TFunctionValue.Create;
  InitItem(Item, xikFunction);
  Item.Payload := F;
  F.Arity := N^.Arity;
  F.NamespaceUri := N^.NamespaceUri;
  F.Prefix := N^.Text;
  F.LocalName := N^.LocalName;
  if N^.Op < 0 then
  begin
    if (FFunctions = nil) or (-1 - N^.Op >= FFunctions.Count) then
      Fail('XPST0017', 'user function ' + IntToStr(-1 - N^.Op) + ' is not defined');
    F.Kind := fkUser;
    F.DefIndex := -1 - N^.Op;
    F.Volatile := xffVolatile in N^.FunctionFlags;
    Def := TLandrixXmlXPathFunctionDef(FFunctions[F.DefIndex]);
    { an entry the caller cleared: as a missing definition }
    if Def = nil then
      Fail('XPST0017', 'user function ' + IntToStr(F.DefIndex) + ' is not defined');
    F.DefSerial := Def.Serial;
    F.Signature := DefinitionSignature(Def, F.Arity);
    F.Code := FExpr;
    F.CodeRef := FExpr;
    F.Owner := FIdentity;
    { a host function gets the focus of the reference }
    F.HasFocus := Assigned(Def.Host);
    if F.HasFocus and F.Volatile and Assigned(FOnHostCapture) and not FInlineBody then
      F.HostContext := FOnHostCapture(Def);
  end
  else
  begin
    F.Kind := fkBuiltin;
    F.Id := TLandrixXmlXPathFunctionId(N^.Op);
    F.Profile := FExpr.Profile;
    { a trampoline of a large arity is made when the item is called }
    if (F.Id = xfnXsQName) or (N^.Arity < MaxCachedArity) then
      F.Code := CallCode(F.Id, N^.Arity, F.CodeRef);
    if xffFocus in N^.FunctionFlags then
      F.HasFocus := True;
    { a context-dependent one (the parser marks it xffVolatile): the
      dynamic context of this evaluator as it is now }
    if xffVolatile in N^.FunctionFlags then
    begin
      F.Owner := FIdentity;
      F.ContextOwner := FContextIdentity;
    end;
  end;
  if F.HasFocus then
  begin
    F.Owner := FIdentity;
    F.ContextOwner := FContextIdentity;
    F.FocusNode := Context;
    F.FocusPosition := Position;
    F.FocusSize := Size;
    { a copy: the item keeps no array another sequence may share }
    F.FocusItem.Count := ContextItem.Count;
    F.FocusItem.Items := Copy(ContextItem.Items, 0, ContextItem.Count);
    { an empty context value, not an absent one (EvalPipeline) }
    if (ContextItem.Count = 0) and (ContextItem.Items <> nil) then
      SetLength(F.FocusItem.Items, 1);
  end
  else
  begin
    F.FocusNode := -1;
    F.FocusItem := LandrixXmlXPathEmpty;
  end;
  Result := Item;
end;

{ E(args): E in the caller's focus must be one function item of that
  arity (XPTY0004 otherwise); the arguments are evaluated before the call }
procedure TLandrixXmlXPathEvaluator.EvalDynamicCall(Index: Integer; Context: Integer; Position, Size: Integer;
  const ContextItem: TLandrixXmlXPathSequence; var Output: TLandrixXmlXPathSequence);
var
  Callee: TLandrixXmlXPathSequence;
  Args: array of TLandrixXmlXPathSequence;
  I: Integer;
begin
  Callee := Eval(FNodes[Index].Children[0], Context, Position, Size, ContextItem);
  if Xp40 then
    Callee := JValues(Callee);
  if Xp40 and (Callee.Count <> 1) then
  begin
    CallFunctions(Index, Callee, Context, Position, Size, ContextItem, Output);
    Exit;
  end;
  if Callee.Count <> 1 then
    Fail('XPTY0004', 'a dynamic function call needs one function item, not ' + IntToStr(Callee.Count) + ' items');
  if not (Callee.Items[0].Kind in LandrixXmlXPathFunctionItemKinds) then
    Fail('XPTY0004', 'a dynamic function call needs a function item, not ' + KindName(Callee.Items[0].Kind));
  Args := nil;
  SetLength(Args, Length(FNodes[Index].Children) - 1);
  if Integer(Length(Args)) <> ItemArity(Callee.Items[0]) then
    Fail('XPTY0004', 'the function ' + ItemFunctionName(Callee.Items[0]) + ' is called with ' +
      IntToStr(Length(Args)) + ' arguments');
  for I := 0 to Integer(Length(Args)) - 1 do
    Args[I] := Eval(FNodes[Index].Children[I + 1], Context, Position, Size, ContextItem);
  Output := CallFunctionItem(Callee.Items[0], Args);
end;

{ F(args) in XPath 4.0 (section 4.6.2) for a sequence F of functions: the
  results of each in turn, none for the empty sequence }
procedure TLandrixXmlXPathEvaluator.CallFunctions(Index: Integer; const Functions: TLandrixXmlXPathSequence;
  Context, Position, Size: Integer; const ContextItem: TLandrixXmlXPathSequence;
  var Output: TLandrixXmlXPathSequence);
var
  Collected: TLandrixXmlXPathSequence;
  Args: array of TLandrixXmlXPathSequence;
  I: Integer;
begin
  Collected := LandrixXmlXPathEmpty;
  Args := nil;
  if Functions.Count > 0 then
  begin
    SetLength(Args, Length(FNodes[Index].Children) - 1);
    for I := 0 to Integer(Length(Args)) - 1 do
      Args[I] := Eval(FNodes[Index].Children[I + 1], Context, Position, Size, ContextItem);
  end;
  for I := 0 to Functions.Count - 1 do
  begin
    if not (Functions.Items[I].Kind in LandrixXmlXPathFunctionItemKinds) then
      Fail('XPTY0004', 'a dynamic function call needs function items, not ' + KindName(Functions.Items[I].Kind));
    if Integer(Length(Args)) <> ItemArity(Functions.Items[I]) then
      Fail('XPTY0004', 'the function ' + ItemFunctionName(Functions.Items[I]) + ' is called with ' +
        IntToStr(Length(Args)) + ' arguments');
    AppendAll(Collected, CallFunctionItem(Functions.Items[I], Args));
  end;
  Output := Collected;
end;

{ An inline function expression: a function item with the values of the
  variables it captures, read now (a lazy let is evaluated in its own
  focus; its error is raised here, as in Saxon). Captured nodes make it
  depend on this evaluator and its tree (a captured map, array or function
  item on what that one depends on), a body with user functions on
  this evaluator; otherwise it is valid in every evaluator. }
procedure TLandrixXmlXPathEvaluator.EvalInlineFunction(Index: Integer; Context: Integer; Position, Size: Integer;
  const ContextItem: TLandrixXmlXPathSequence; var Output: TLandrixXmlXPathSequence);
var
  F: TFunctionValue;
  Item: TLandrixXmlXPathItem;
  I, Count: Integer;
  Owner, ContextOwner: IInterface;
begin
  F := TFunctionValue.Create;
  InitItem(Item, xikFunction);
  Item.Payload := F;
  F.Kind := fkInline;
  F.Arity := FNodes[Index].Arity;
  F.Code := FExpr;
  F.CodeRef := FExpr;
  F.Node := Index;
  F.FocusNode := -1;
  F.FocusItem := LandrixXmlXPathEmpty;
  Owner := nil;
  ContextOwner := nil;
  Count := Integer(High(FNodes[Index].Children));
  SetLength(F.Captures, Count);
  for I := 0 to Count - 1 do
  begin
    F.Captures[I] := Eval(FNodes[Index].Children[I], Context, Position, Size, ContextItem);
    { a copy: the item keeps no array another sequence may share (a
      value the host bound and changes later) }
    F.Captures[I].Items := Copy(F.Captures[I].Items, 0, F.Captures[I].Count);
    { nodes bind it to this evaluator, a captured map or array or
      function item to the one that one is bound to }
    MergeOwners(F.Captures[I], Self, Owner, ContextOwner);
  end;
  { a body that depends on the dynamic context: this evaluator too (a
    capture bound to another one: FOER0000) }
  if xffVolatile in FNodes[Index].FunctionFlags then
    MergeOwner(Owner, ContextOwner, FIdentity, nil);
  F.Owner := Owner;
  F.ContextOwner := ContextOwner;
  Output.Items := nil;
  Output.Count := 0;
  LandrixXmlXPathAppend(Output, Item);
end;

{ A partial application f(1, ?) or E(?, 2): the function item (one, of
  the arity of the arguments: XPTY0004 otherwise), the fixed arguments
  evaluated now and converted to its parameter types (XPTY0004 here, as
  Saxon), the placeholders left open. The result has the parameter types
  of the placeholders and the result type of the target, no name, and
  belongs to the evaluator the target belongs to, or to this one if a
  fixed argument has nodes (a fixed map, array or function item: to the
  one that one belongs to; FOER0000 for two). }
procedure TLandrixXmlXPathEvaluator.EvalPartialApply(Index: Integer; Context: Integer; Position, Size: Integer;
  const ContextItem: TLandrixXmlXPathSequence; var Output: TLandrixXmlXPathSequence);
var
  Callee, Part, Collected: TLandrixXmlXPathSequence;
  I: Integer;
begin
  { for a static call the function: a reference that takes the focus
    here, as lang#1 does (F&O 3.1 section 1.7.4), not the focus of a
    later call. Saxon difference: partial-application-focus }
  Callee := Eval(FNodes[Index].Children[0], Context, Position, Size, ContextItem);
  if Xp40 then
    Callee := JValues(Callee);
  if Callee.Count = 1 then
  begin
    ApplyPartially(Index, Callee, Context, Position, Size, ContextItem, Output);
    Exit;
  end;
  if not Xp40 then
    Fail('XPTY0004', 'a partial function application needs one function item, not ' + IntToStr(Callee.Count) +
      ' items');
  { XPath 4.0: one for each function }
  Collected := LandrixXmlXPathEmpty;
  Part := LandrixXmlXPathEmpty;
  for I := 0 to Callee.Count - 1 do
  begin
    ApplyPartially(Index, SingleSeq(Callee.Items[I]), Context, Position, Size, ContextItem, Part);
    AppendAll(Collected, Part);
  end;
  Output := Collected;
end;

{ The function item, map or array Callee of a partial application: its
  signature, name (for messages) and what it is bound to }
procedure CalleeSignature(E: TLandrixXmlXPathEvaluator; const Callee: TLandrixXmlXPathItem;
  out Sig: TFunctionSignature; out Owner, ContextOwner: IInterface; out Name: string);
var
  T: TFunctionValue;
begin
  if Callee.Kind = xikFunction then
  begin
    T := ItemFunction(Callee);
    Name := FunctionItemName(T);
    Sig := ItemSignature(E, T);
    Owner := T.Owner;
    ContextOwner := T.ContextOwner;
    Exit;
  end;
  { a map: function(xs:anyAtomicType) as item()*, an array:
    function(xs:integer) as item()* (XPath 3.1 sections 3.11.1 and
    3.11.2); bound as the map or array is }
  E.CheckContainer(Callee);
  Sig.Params := nil;
  SetLength(Sig.Params, 1);
  Sig.Params[0] := AnySequenceType;
  Sig.Params[0].Kind := xtkAtomic;
  Sig.Params[0].Occurrence := xocOne;
  Sig.ResultType := AnySequenceType;
  if Callee.Kind = xikMap then
  begin
    Name := 'map(*)';
    Sig.Params[0].AtomicType := xikAnyAtomic;
    { a record: a name of its fields }
    if E.Xp40 and (E.LabelOf(Callee) <> 0) then
      Sig.Params[0] := E.RecordKeyType(E.LabelOf(Callee));
    Owner := ItemMap(Callee).Owner;
    ContextOwner := ItemMap(Callee).ContextOwner;
  end
  else
  begin
    Name := 'array(*)';
    Sig.Params[0].AtomicType := xikInteger;
    Owner := ItemArray(Callee).Owner;
    ContextOwner := ItemArray(Callee).ContextOwner;
  end;
end;

{ The partial application Index of the one function item Callee }
procedure TLandrixXmlXPathEvaluator.ApplyPartially(Index: Integer; const Callee: TLandrixXmlXPathSequence;
  Context, Position, Size: Integer; const ContextItem: TLandrixXmlXPathSequence;
  var Output: TLandrixXmlXPathSequence);
var
  V: TLandrixXmlXPathSequence;
  F: TFunctionValue;
  Sig: TFunctionSignature;
  Item: TLandrixXmlXPathItem;
  I, K, Count, Arity: Integer;
  Owner, ContextOwner: IInterface;
  Name: string;
begin
  if not (Callee.Items[0].Kind in LandrixXmlXPathFunctionItemKinds) then
    Fail('XPTY0004', 'a partial function application needs a function item, not ' +
      KindName(Callee.Items[0].Kind));
  CalleeSignature(Self, Callee.Items[0], Sig, Owner, ContextOwner, Name);
  Arity := Integer(Length(Sig.Params));
  Count := Integer(Length(FNodes[Index].Children)) - 1;
  if Count <> Arity then
    Fail('XPTY0004', 'the function ' + Name + ' is applied to ' + IntToStr(Count) + ' arguments');
  { XPath 4.0 (section 4.6.4): with a placeholder for every parameter a
    function like the one applied, its name too: that one (a map or array
    would stay one: not these) }
  if Xp40 and (Callee.Items[0].Kind = xikFunction) and (FNodes[Index].Arity = Count) then
  begin
    I := 0;
    while (I < Count) and (FNodes[FNodes[Index].Children[I + 1]].Op = I) do
      Inc(I);
    if I = Count then
    begin
      Output := Callee;
      Exit;
    end;
  end;
  F := TFunctionValue.Create;
  InitItem(Item, xikFunction);
  Item.Payload := F;
  F.Kind := fkPartial;
  F.Arity := FNodes[Index].Arity;
  F.Target := Callee.Items[0];
  F.FocusNode := -1;
  F.FocusItem := LandrixXmlXPathEmpty;
  SetLength(F.Captures, Count);
  SetLength(F.Placeholders, F.Arity);
  SetLength(F.Signature.Params, F.Arity);
  F.Signature.ResultType := Sig.ResultType;
  for I := 0 to Count - 1 do
    if FNodes[FNodes[Index].Children[I + 1]].Kind = xakPlaceholder then
    begin
      { its number as written: with keyword arguments (XPath 4.0) the
        order may be another than that of the parameters }
      K := FNodes[FNodes[Index].Children[I + 1]].Op;
      F.Placeholders[K] := I;
      F.Signature.Params[K] := Sig.Params[I];
      F.Captures[I] := LandrixXmlXPathEmpty;
    end
    else
    begin
      V := ConvertTo(Eval(FNodes[Index].Children[I + 1], Context, Position, Size, ContextItem), Sig.Params[I],
        Name, False);
      { a copy: the item keeps no array another sequence may share }
      { Count only once the copy is there }
      F.Captures[I].Items := Copy(V.Items, 0, V.Count);
      F.Captures[I].Count := V.Count;
      { nodes bind it to this evaluator, a fixed map, array or function
        item to the one that one is bound to }
      MergeOwners(F.Captures[I], Self, Owner, ContextOwner);
    end;
  F.Owner := Owner;
  F.ContextOwner := ContextOwner;
  Output.Items := nil;
  Output.Count := 0;
  LandrixXmlXPathAppend(Output, Item);
end;

{ The call of an inline function: the arguments converted to the
  parameter types, then the body in a block of locals of its own (its
  parameters, the captured values, its own variables), without a focus,
  current() or pattern state, counted as a user function call; the
  result converted to the declared type. }
function TLandrixXmlXPathEvaluator.CallInline(F: TObject; const Args: array of TLandrixXmlXPathSequence):
  TLandrixXmlXPathSequence;
var
  V: TFunctionValue;
  Nodes: TLandrixXmlXPathAstNodes;
  Values: array of TLandrixXmlXPathSequence;
  SavedExpr: TLandrixXmlXPathCode;
  SavedBase, SavedTop, SavedCurrent, First, Count, I, K, Node, Body: Integer;
  SavedPattern, SavedFinal, SavedInline: Boolean;
  Empty: TLandrixXmlXPathSequence;
begin
  V := TFunctionValue(F);
  Nodes := V.Code.NodeArray;
  Node := V.Node;
  Values := nil;
  SetLength(Values, Length(Args));
  for I := 0 to Integer(Length(Args)) - 1 do
    if Nodes[Node].ParamTypes[I].Declared then
      Values[I] := ConvertTo(Args[I], Nodes[Node].ParamTypes[I], 'function#' + IntToStr(V.Arity), False)
    else
      Values[I] := Args[I];
  EnterUser(@SavedBase);
  SavedExpr := FExpr;
  SavedBase := FLocalBase;
  SavedTop := FLocalTop;
  SavedCurrent := FCurrentNode;
  SavedPattern := FPattern;
  SavedFinal := FFinal;
  SavedInline := FInlineBody;
  Inc(FDepth);
  try
    FExpr := V.Code;
    FNodes := Nodes;
    Inc(FNesting);
    FCache := FindCache(FExpr);
    { the slots Op .. Slot - 1 in a block from FLocalTop on }
    First := FExpr.FirstLocalSlot;
    Count := Nodes[Node].Slot - Nodes[Node].Op;
    FLocalBase := FLocalTop - (Nodes[Node].Op - First);
    if FLocalTop + Count > Length(FLocals) then
    begin
      SetLength(FLocals, 2 * (FLocalTop + Count) + 8);
      SetLength(FLetBindings, Length(FLocals));
    end;
    for K := FLocalTop to FLocalTop + Count - 1 do
      FLocals[K] := LandrixXmlXPathEmpty;
    Inc(FLocalTop, Count);
    for I := 0 to V.Arity - 1 do
      FLocals[FLocalBase + Nodes[Node].Slots[I] - First] := Values[I];
    for I := 0 to Integer(Length(V.Captures)) - 1 do
      FLocals[FLocalBase + Nodes[Node].Slots[V.Arity + I] - First] := V.Captures[I];
    FCurrentNode := -1;
    FPattern := False;
    FFinal := False;
    FInlineBody := True;
    Body := Nodes[Node].Children[Integer(High(Nodes[Node].Children))];
    Empty := LandrixXmlXPathEmpty;
    Result := Eval(Body, -1, 0, 0, Empty);
    if Nodes[Node].SequenceType.Declared then
      Result := ConvertTo(Result, Nodes[Node].SequenceType, 'function#' + IntToStr(V.Arity), False);
  finally
    for K := SavedTop to FLocalTop - 1 do
      FLocals[K] := LandrixXmlXPathEmpty;
    FLocalTop := SavedTop;
    FLocalBase := SavedBase;
    FExpr := SavedExpr;
    if FExpr <> nil then
      FNodes := FExpr.NodeArray
    else
      FNodes := nil;
    Dec(FNesting);
    FCache := FindCache(FExpr);
    FCurrentNode := SavedCurrent;
    FPattern := SavedPattern;
    FFinal := SavedFinal;
    FInlineBody := SavedInline;
    Dec(FDepth);
  end;
end;

{ Whether the form Id#Arity has a collation argument (or sort keys with
  one) }
function CollationArgument(Id: TLandrixXmlXPathFunctionId; Arity: Integer): Boolean;
begin
  case Id of
    xfnContains, xfnStartsWith, xfnEndsWith, xfnSubstringBefore, xfnSubstringAfter, xfnIndexOf, xfnCompare,
    xfnDeepEqual, xfnContainsToken:
      Result := Arity >= 3;
    xfnSubstringBeforeLast, xfnSubstringAfterLast, xfnArrayIndexOf:
      Result := Arity >= 3;
    xfnDistinctValues, xfnMin, xfnMax, xfnSort, xfnArraySort, xfnCollationKey, xfnAllEqual, xfnAllDifferent,
    xfnDuplicateValues, xfnHighest, xfnLowest, xfnSortBy, xfnArraySortBy:
      Result := Arity >= 2;
    xfnCollationAvailable:
      Result := True;
  else
    Result := False;
  end;
end;

{ The trampoline of a built-in function item: the code of the call
  name($1, ..., $N), kept per evaluator (xs:QName#1 and parse-QName#1
  resolve a prefix with the namespaces of the expression that refers to it, and
  function-lookup#2 finds the user functions of its static context: not
  kept). A built-in that uses the static base URI gets the one of the
  expression that refers to it: the trampoline kept for the function has
  it, or a new one is made (and kept, one per function and arity).
  So does one that takes a collation (relative to that base URI) or uses
  the default collation. }
function TLandrixXmlXPathEvaluator.CallCode(Id: TLandrixXmlXPathFunctionId; Arity: Integer;
  out Ref: IInterface): TLandrixXmlXPathCode;
var
  K: Integer;
  Base: TLandrixXmlUtf8;
begin
  { the static context of the reference: its namespaces, its functions
    (function-lookup), its base URI, that it is not trusted, for a document
    of an XSLT host also its package (which strips white space) }
  if (Id = xfnXsQName) or (Id = xfnParseQName) or (Id = xfnElementFromMap) or (Id = xfnFunctionLookup) or
    (Arity >= MaxCachedArity) or
    Assigned(FOnHostDocument) and ((Id = xfnDoc) or (Id = xfnDocAvailable)) or Sandboxed then
  begin
    Result := TLandrixXmlXPathCode.CreateCall(Id, Arity, FExpr.Profile, FExpr, FExpr.BaseUri, FExpr.Collation, Ref);
    Exit;
  end;
  Base := '';
  if (Id in BaseFunctions) or (Id = xfnUnparsedBinary) or (Id = xfnCsvDoc) or (Id = xfnCsvToXml) or CollationArgument(Id, Arity) then
    Base := FExpr.BaseUri;
  K := Ord(Id) * MaxCachedArity + Arity;
  if Length(FCallRefs) = 0 then
  begin
    SetLength(FCallRefs, (Ord(High(TLandrixXmlXPathFunctionId)) + 1) * MaxCachedArity);
    SetLength(FCallCodes, Length(FCallRefs));
  end;
  { an item made before keeps the trampoline it has (its CodeRef); both
    entries are replaced once the new one is made }
  if (FCallRefs[K] = nil) or (FCallCodes[K].Profile <> FExpr.Profile) or (FCallCodes[K].BaseUri <> Base) or
    (FCallCodes[K].Collation <> FExpr.Collation) then
  begin
    Result := TLandrixXmlXPathCode.CreateCall(Id, Arity, FExpr.Profile, nil, Base, FExpr.Collation, Ref);
    FCallRefs[K] := Ref;
    FCallCodes[K] := Result;
    Exit;
  end;
  Ref := FCallRefs[K];
  Result := FCallCodes[K];
end;

{ --- fn:random-number-generator ------------------------------------------ }

{ X rotated left by K bits (1 to 31), without overflow (Q+ and R+ safe) }
function RotateLeft32(X: Cardinal; K: Integer): Cardinal;
begin
  Result := Cardinal(((Int64(X) shl K) and $FFFFFFFF) or Int64(X shr (32 - K)));
end;

{ The next output of the generator S, S moved on: xoshiro128** (Blackman
  and Vigna), integer operations only, so that every compiler and target
  gives the same numbers; the products are taken in Int64 and masked
  (Q+ and R+ safe). }
function RandomNext(var S: TRandomState): Cardinal;
var
  T: Cardinal;
begin
  Result := Cardinal((Int64(RotateLeft32(Cardinal((Int64(S[1]) * 5) and $FFFFFFFF), 7)) * 9) and $FFFFFFFF);
  T := Cardinal((Int64(S[1]) shl 9) and $FFFFFFFF);
  S[2] := S[2] xor S[0];
  S[3] := S[3] xor S[1];
  S[1] := S[1] xor S[2];
  S[0] := S[0] xor S[3];
  S[2] := S[2] xor T;
  S[3] := RotateLeft32(S[3], 11);
end;

{ The state for the seed Seed: two hashes of its exact type and of its
  value in the form of op:same-key (KeyForm: -0 as 0, one NaN, a QName by
  its expanded name, a date or time as its point on the time line, the
  canonical decimals and durations), a date or time without a time zone
  given ImplicitZone first, as eq compares it; so identical seeds (F&O
  3.1 section 1.7.4: the same type, equal by eq) give the same
  generator. Some distinct seeds share a form (KeyForm takes an xs:time
  modulo 24 hours, so 23:00:00-05:00 and 04:00:00Z are one seed): F&O
  does not ask distinct seeds for distinct generators. Spread over the
  four words (never all zero), and the first outputs dropped }
function RandomSeed(const Seed: TLandrixXmlXPathItem; ImplicitZone: Integer): TRandomState;
var
  H1, H2: Cardinal;
  I: Integer;
  KeyClass: AnsiChar;
  Form, TypeName, Text: TLandrixXmlUtf8;
  D: TLandrixXmlXsdDateTime;
  Value: TLandrixXmlXPathItem;
begin
  Value := PlainDateTime(Seed);
  if Value.Kind in [xikDate, xikDateTime, xikTime] + GregorianKinds then
  begin
    D := ItemDateTime(Value);
    if not D.HasTimeZone then
    begin
      D.HasTimeZone := True;
      D.TimeZone := ImplicitZone;
      Value := DateItem(Value.Kind, D, DateText(D, Value.Kind));
    end;
  end;
  KeyForm(Value, False, KeyClass, Form);
  TypeName := LandrixXmlStringToUtf8(KindName(Value.Kind));
  Text := ' ' + Form;
  Text[1] := KeyClass;
  H1 := LandrixXmlHashBytes(PAnsiChar(TypeName), Integer(Length(TypeName)), LandrixXmlHashSeed);
  H1 := LandrixXmlHashBytes(PAnsiChar(Text), Integer(Length(Text)), LandrixXmlHashFinish(H1));
  H2 := LandrixXmlHashBytes(PAnsiChar(TypeName), Integer(Length(TypeName)), Cardinal($5BD1E995));
  H2 := LandrixXmlHashBytes(PAnsiChar(Text), Integer(Length(Text)), LandrixXmlHashFinish(H2));
  Result[0] := LandrixXmlHashFinish(H1);
  Result[1] := LandrixXmlHashFinish(H2);
  Result[2] := LandrixXmlHashFinish(H1 xor Cardinal($9E3779B9));
  Result[3] := LandrixXmlHashFinish(H2 xor Cardinal($7F4A7C15));
  if (Result[0] or Result[1] or Result[2] or Result[3]) = 0 then
    Result[0] := 1;
  for I := 1 to 8 do
    RandomNext(Result);
end;

{ An xs:double in [0, 1) from 53 bits of two outputs, its bit pattern
  built from the integer (no floating point operation) }
function RandomDouble(var S: TRandomState): TLandrixXmlDouble;
var
  Hi, Lo: Cardinal;
  M: Int64;
  P: Integer;
begin
  Hi := RandomNext(S) shr 5;
  Lo := RandomNext(S) shr 6;
  { M / 2^53 with M below 2^53 }
  M := (Int64(Hi) shl 26) or Int64(Lo);
  if M = 0 then
  begin
    Result := LandrixXmlDoubleZero(False);
    Exit;
  end;
  { the highest bit P becomes the implicit one: exponent P - 53 }
  P := 52;
  while (M shr P) and 1 = 0 do
    Dec(P);
  Result := LandrixXmlDoubleFromBits(((Int64(P) + 970) shl 52) or
    ((M shl (52 - P)) and Int64($000FFFFFFFFFFFFF)));
end;

{ A number from 0 to N - 1 (N from 1 to MaxInt), each equally likely:
  outputs at or above the largest multiple of N below 2^32 are dropped }
function RandomBelow(var S: TRandomState; N: Integer): Integer;
var
  Limit, R: Int64;
begin
  Limit := (Int64(4294967296) div N) * N;
  repeat
    R := RandomNext(S);
  until R < Limit;
  Result := Integer(R mod N);
end;

{ The function next or permute of a generator, from state S }
function RandomFunction(E: TLandrixXmlXPathEvaluator; const S: TRandomState; Arity: Integer): TLandrixXmlXPathItem;
var
  F: TFunctionValue;
begin
  F := TFunctionValue.Create;
  InitItem(Result, xikFunction);
  Result.Payload := F;
  F.Kind := fkRandom;
  F.Arity := Arity;
  F.RandomState := S;
  F.FocusNode := -1;
  F.FocusItem := LandrixXmlXPathEmpty;
  F.Signature.Params := nil;
  SetLength(F.Signature.Params, Arity);
  if (Arity = 0) and E.Xp40 then
    F.Signature.ResultType := E.LabeledType(E.RecordNumber('random-number-generator-record'))
  else if Arity = 0 then
    F.Signature.ResultType := E.ParsedType('map(xs:string, item())')
  else
  begin
    F.Signature.Params[0] := AnySequenceType;
    F.Signature.ResultType := AnySequenceType;
  end;
end;

{ The generator of state State (F&O 3.1 section 4.9.1): the map with
  "number" (two outputs), "permute" (a state seeded from four more) and
  "next" (the state after them), in XPath 4.0 a record that also has
  "take" (State). The
  values are bound to no evaluator; a
  call of next or permute is a function of the state alone, so the same
  seed gives the same numbers and permutations everywhere. }
function RandomGenerator(E: TLandrixXmlXPathEvaluator; const State: TRandomState): TLandrixXmlXPathItem;
var
  S, P: TRandomState;
  B: TMapBuilder;
  Number: TLandrixXmlDouble;
  Take: TLandrixXmlXPathItem;
  I: Integer;
begin
  S := State;
  Number := RandomDouble(S);
  for I := 0 to 3 do
    P[I] := LandrixXmlHashFinish(RandomNext(S) xor Cardinal(I + 1));
  if (P[0] or P[1] or P[2] or P[3]) = 0 then
    P[0] := 1;
  if E.Xp40 then
  begin
    Take := RandomFunction(E, State, 1);
    TFunctionValue(ItemFunction(Take)).Node := 1;
    TFunctionValue(ItemFunction(Take)).Signature.Params[0] := E.ParsedType('xs:nonNegativeInteger');
    TFunctionValue(ItemFunction(Take)).Signature.ResultType := E.ParsedType('xs:double*');
  end;
  B := TMapBuilder.Create(E);
  try
    B.Add(StringItem(xikString, 'number'), SingleSeq(DoubleItem(Number)), False);
    B.Add(StringItem(xikString, 'next'), SingleSeq(RandomFunction(E, S, 0)), False);
    B.Add(StringItem(xikString, 'permute'), SingleSeq(RandomFunction(E, P, 1)), False);
    if E.Xp40 then
      B.Add(StringItem(xikString, 'take'), SingleSeq(Take), False);
    Result := B.Freeze;
    if E.Xp40 then
      ItemMap(Result).FLabel := E.RecordNumber('random-number-generator-record');
  finally
    B.Free;
  end;
end;

{ The function take of a generator in XPath 4.0: the numbers of as many
  generators, State and the ones next gives after it, as Count says }
function RandomNumbers(const State: TRandomState; const Count: TLandrixXmlXPathSequence): TLandrixXmlXPathSequence;
const
  MaxTaken = 1000000;
var
  S: TRandomState;
  N: Int64;
  I, J: Integer;
begin
  Result := LandrixXmlXPathEmpty;
  if LandrixXmlDecimalSign(ItemDecimal(Count.Items[0])) < 0 then
    Fail('XPTY0004', 'take(): the number of values is negative');
  if not LandrixXmlDecimalTryToInt64(ItemDecimal(Count.Items[0]), N) or (N > MaxTaken) then
    Fail('FOAR0002', 'take(): a sequence of more than ' + IntToStr(MaxTaken) + ' items is not supported');
  S := State;
  for I := 1 to Integer(N) do
  begin
    LandrixXmlXPathAppend(Result, DoubleItem(RandomDouble(S)));
    { the outputs permute would start from }
    for J := 0 to 3 do
      RandomNext(S);
  end;
end;

{ The function permute of a generator: Input shuffled (Fisher-Yates over a
  copy, linear; the items themselves, so nodes keep their identity) }
function RandomPermutation(const State: TRandomState; const Input: TLandrixXmlXPathSequence):
  TLandrixXmlXPathSequence;
var
  S: TRandomState;
  Swap: TLandrixXmlXPathItem;
  I, J: Integer;
begin
  S := State;
  Result.Items := Copy(Input.Items, 0, Input.Count);
  Result.Count := Input.Count;
  for I := Result.Count - 1 downto 1 do
  begin
    J := RandomBelow(S, I + 1);
    if J <> I then
    begin
      Swap := Result.Items[I];
      Result.Items[I] := Result.Items[J];
      Result.Items[J] := Swap;
    end;
  end;
end;

{ Calls a function item with arguments of the right number. One that
  depends on another evaluator raises FOER0000. The call of a user or an
  inline function counts towards MaxDepth, that of another one does not
  (EnterInner); MaxStackBytes counts for all. }
function TLandrixXmlXPathEvaluator.CallFunctionItem(const Item: TLandrixXmlXPathItem;
  const Args: array of TLandrixXmlXPathSequence): TLandrixXmlXPathSequence;
var
  F: TFunctionValue;
  SavedExpr, Code: TLandrixXmlXPathCode;
  CodeRef: IInterface;
  SavedBase, I: Integer;
  SavedPattern, SavedFinal: Boolean;
  Empty: TLandrixXmlXPathSequence;
  Def: TLandrixXmlXPathFunctionDef;
begin
  if Item.Kind <> xikFunction then
  begin
    Result := CallContainer(Item, Args, Xp10);
    Exit;
  end;
  F := ItemFunction(Item);
  if Integer(Length(Args)) <> F.Arity then
    Fail('XPTY0004', 'the function ' + FunctionItemName(F) + ' is called with ' + IntToStr(Length(Args)) +
      ' arguments');
  { current() through a function item has no current item, as the XSLT
    host's current#0 (XTDE1360, as in Saxon); the item is bound to
    nothing }
  if (F.Kind = fkBuiltin) and (F.Id = xfnCurrent) then
    Fail('XTDE1360', 'current() called through a function item has no current item');
  if (F.Owner <> nil) and (F.Owner <> FIdentity) then
    Fail('FOER0000', 'the function item ' + FunctionItemName(F) +
      ' depends on the evaluator that made it and cannot be called in another one');
  if (F.ContextOwner <> nil) and (F.ContextOwner <> FContextIdentity) then
    Fail('FOER0000', 'the function item ' + FunctionItemName(F) +
      ' took a dynamic context or tree of the evaluator that has changed since');
  if F.Kind = fkInline then
  begin
    Result := CallInline(F, Args);
    Exit;
  end;
  if F.Kind = fkCoerced then
  begin
    Result := CallCoerced(Self, F, Args);
    Exit;
  end;
  if F.Kind = fkPartial then
  begin
    Result := CallPartial(Self, F, Args);
    Exit;
  end;
  if F.Kind = fkRandom then
  begin
    EnterInner(@SavedBase);
    Inc(FInnerDepth);
    try
      if F.Arity = 0 then
        Result := SingleSeq(RandomGenerator(Self, F.RandomState))
      else if F.Node = 1 then
        Result := RandomNumbers(F.RandomState, ConvertTo(Args[0], ParsedType('xs:integer'), 'take()', False))
      else
        Result := RandomPermutation(F.RandomState, Args[0]);
    finally
      Dec(FInnerDepth);
    end;
    Exit;
  end;
  if F.Kind = fkCsvGet then
  begin
    Result := CallCsvGet40(F, Args[0], Args[1]);
    Exit;
  end;
  if F.Kind = fkUser then
  begin
    { the definition must still be the evaluator's (the caller owns the
      list and the definitions): the one at the index, with the serial
      the item took (a new definition at the same address has another),
      and with the parameters of the arity }
    Def := nil;
    if (FFunctions <> nil) and (F.DefIndex < FFunctions.Count) then
      Def := TLandrixXmlXPathFunctionDef(FFunctions[F.DefIndex]);
    if (Def = nil) or (Def.Serial <> F.DefSerial) then
      Fail('FOER0000', 'the function item ' + FunctionItemName(F) +
        ' refers to a user function the evaluator no longer has');
    if F.Volatile then
      VolatileEvent;
    if not Assigned(Def.Host) then
    begin
      if (Integer(Length(Def.ParamSlots)) <> F.Arity) or (Integer(Length(Def.ParamTypes)) <> F.Arity) then
        Fail('FOER0000', 'the function item ' + FunctionItemName(F) +
          ' does not match the parameters of its definition');
      { as a dynamic call: no XPath 1.0 conversion of the arguments }
      Result := CallUser(Def, Args, False);
      Exit;
    end;
    { the host sees the expression of the reference as the caller's }
    EnterExpression(F.Code, SavedExpr, SavedBase);
    FHostContext := F.HostContext;
    try
      Result := CallHost(Def, Args, F.FocusNode, F.FocusPosition, F.FocusSize, F.FocusItem, True);
    finally
      LeaveExpression(SavedExpr, SavedBase);
    end;
    Exit;
  end;
  { a built-in: the trampoline with the arguments in its local slots }
  Code := F.Code;
  if Code = nil then
    Code := TLandrixXmlXPathCode.CreateCall(F.Id, F.Arity, F.Profile, nil, '', xclCodepoint, CodeRef);
  EnterInner(@SavedBase);
  SavedPattern := FPattern;
  SavedFinal := FFinal;
  FPattern := False;
  FFinal := False;
  Inc(FInnerDepth);
  try
    EnterExpression(Code, SavedExpr, SavedBase);
    try
      for I := 0 to Integer(Length(Args)) - 1 do
        FLocals[FLocalBase + I] := Args[I];
      if F.HasFocus then
        Result := Eval(Code.Root, F.FocusNode, F.FocusPosition, F.FocusSize, F.FocusItem)
      else
      begin
        Empty := LandrixXmlXPathEmpty;
        Result := Eval(Code.Root, -1, 0, 0, Empty);
      end;
    finally
      for I := 0 to Integer(Length(Args)) - 1 do
        FLocals[FLocalBase + I] := LandrixXmlXPathEmpty;
      LeaveExpression(SavedExpr, SavedBase);
    end;
  finally
    Dec(FInnerDepth);
    FPattern := SavedPattern;
    FFinal := SavedFinal;
  end;
end;

{$I LandrixXmlXPathJNodes.inc}

{$I LandrixXmlXPathFunctions.inc}

{$I LandrixXmlXPathFunctions40.inc}

{$I LandrixXmlXPathFunctions40b.inc}

{$I LandrixXmlXPathFunctions40c.inc}

{$I LandrixXmlXPathFunctions40d.inc}

{$I LandrixXmlXPathFunctions40e.inc}

{$I LandrixXmlXPathCoerce.inc}

{$I LandrixXmlXPathFunctions40f.inc}

{$I LandrixXmlXPathFunctions40g.inc}

{$I LandrixXmlXPathFunctions40h.inc}

function LandrixXmlXPathStripped(Source: TLandrixXmlXPathTree): TLandrixXmlXPathTree;
begin
  Result := StrippedTree40(Source);
end;

function LandrixXmlXPathResolveUri(const Relative, Base: TLandrixXmlUtf8): TLandrixXmlUtf8;
begin
  Result := ResolveUriReference(Relative, Base);
end;

function LandrixXmlXPathFunctionItemName(const Item: TLandrixXmlXPathItem): TLandrixXmlUtf8;
begin
  if Item.Kind in LandrixXmlXPathFunctionItemKinds then
    Result := ItemFunctionNameUtf8(Item)
  else
    Result := '';
end;

function LandrixXmlXPathFlattenArrays(Evaluator: TLandrixXmlXPathEvaluator;
  const S: TLandrixXmlXPathSequence): TLandrixXmlXPathSequence;
begin
  Result := Evaluator.FlattenArrays(S);
  { the values of JNodes, which may be arrays again }
  while HasJNode(Result) do
    Result := Evaluator.FlattenArrays(Evaluator.JValues(Result));
end;

procedure LandrixXmlXPathMapEntries(Evaluator: TLandrixXmlXPathEvaluator; const Map: TLandrixXmlXPathItem;
  out Keys: TLandrixXmlXPathItems; out Values: TLandrixXmlXPathSequences);
var
  I: Integer;
begin
  if (Map.Kind <> xikMap) or (Evaluator = nil) then
    raise ELandrixXmlError.CreateCode(xecInvalidArgument, 'LandrixXmlXPathMapEntries: not a map or no evaluator');
  Evaluator.CheckContainer(Map);
  ItemMap(Map).GetEntries(Keys, Values);
  for I := 0 to Integer(Length(Values)) - 1 do
    Values[I] := OwnSequence(Values[I]);
end;

function LandrixXmlXPathArrayMembers(Evaluator: TLandrixXmlXPathEvaluator;
  const AnArray: TLandrixXmlXPathItem): TLandrixXmlXPathSequences;
var
  I: Integer;
begin
  if (AnArray.Kind <> xikArray) or (Evaluator = nil) then
    raise ELandrixXmlError.CreateCode(xecInvalidArgument, 'LandrixXmlXPathArrayMembers: not an array or no ' +
      'evaluator');
  Evaluator.CheckContainer(AnArray);
  ArrayMembersOf(ItemArray(AnArray), Result);
  for I := 0 to Integer(Length(Result)) - 1 do
    Result[I] := OwnSequence(Result[I]);
end;

function LandrixXmlXPathMakeMap(const Keys: array of TLandrixXmlXPathItem;
  const Values: array of TLandrixXmlXPathSequence; Evaluator: TLandrixXmlXPathEvaluator): TLandrixXmlXPathItem;
var
  B: TMapBuilder;
  I: Integer;
begin
  if Length(Keys) <> Length(Values) then
    raise ELandrixXmlError.CreateCode(xecInvalidArgument, 'LandrixXmlXPathMakeMap: as many keys as values needed');
  B := TMapBuilder.Create(Evaluator);
  try
    { each value copied: the caller may change its items afterwards, a map
      shares the items it is given (see MakeEntryOf) }
    for I := 0 to Integer(Length(Keys)) - 1 do
      if not B.Add(Keys[I], OwnSequence(Values[I]), False) then
        Fail('XQDY0137', 'two keys of a map are the same key');
    Result := B.Freeze;
  finally
    B.Free;
  end;
end;

function LandrixXmlXPathMakeResult(Evaluator: TLandrixXmlXPathEvaluator; const Values: TLandrixXmlXPathSequence;
  const Keeper: IInterface): TLandrixXmlXPathResult;
begin
  Result := TLandrixXmlXPathResult.Create;
  Result.FItems := Values;
  Result.FTree := Evaluator.FTree;
  { shared, not copied: trees added later only fill entries after
    FDocCount (or go into new arrays when the evaluator's grow) }
  Result.FDocTrees := Evaluator.FDocTrees;
  Result.FDocBases := Evaluator.FDocBases;
  Result.FDocCount := Evaluator.FDocCount;
  { shared in the same way }
  Result.FNamespaces := Evaluator.FNamespaces;
  Result.FIdentity := Evaluator.FIdentity;
  Result.FContextIdentity := Evaluator.FContextIdentity;
  Result.FKeeper := Keeper;
end;

function LandrixXmlXPathResultItems(AResult: TLandrixXmlXPathResult): TLandrixXmlXPathSequence;
begin
  Result := OwnSequence(AResult.FItems);
end;

function LandrixXmlXPathSerializeSequence(Evaluator: TLandrixXmlXPathEvaluator;
  const Values: TLandrixXmlXPathSequence; Props: TObject): TLandrixXmlUtf8;
begin
  if (Evaluator = nil) or not (Props is TXPathOutputProperties) then
    raise ELandrixXmlError.CreateCode(xecInvalidArgument, 'LandrixXmlXPathSerializeSequence: no evaluator or ' +
      'no output properties');
  Result := Evaluator.SerializeRaw(Values, Props);
end;

procedure LandrixXmlXPathReadSerializationParameters(Tree: TLandrixXmlXPathTree; E: Integer; Props: TObject);
begin
  if (Tree = nil) or not (Props is TXPathOutputProperties) then
    raise ELandrixXmlError.CreateCode(xecInvalidArgument, 'LandrixXmlXPathReadSerializationParameters: no tree or ' +
      'no output properties');
  ReadSerializationParams(Tree, E, TXPathOutputProperties(Props));
end;

function LandrixXmlXPathOutputKind40(const Name: TLandrixXmlUtf8): Integer;
begin
  Result := ParameterKind40(Name);
end;

procedure LandrixXmlXPathOutputRules40(Props: TObject);
begin
  if not (Props is TXPathOutputProperties) then
    raise ELandrixXmlError.CreateCode(xecInvalidArgument, 'LandrixXmlXPathOutputRules40: no output properties');
  OutputRules40(TXPathOutputProperties(Props));
end;

function LandrixXmlXPathMakeArray(const Members: array of TLandrixXmlXPathSequence;
  Evaluator: TLandrixXmlXPathEvaluator): TLandrixXmlXPathItem;
begin
  Result := TArrayValue.Make(Members, Evaluator);
end;

function LandrixXmlXPathLookupLiteral(Expr: TLandrixXmlXPathExpression; Index: Integer;
  out NamespaceUri, LocalName: TLandrixXmlUtf8): Boolean;
begin
  NamespaceUri := '';
  LocalName := '';
  Result := (Expr <> nil) and (Index >= 0) and (Index < Expr.Code.NodeCount) and
    (Expr.Code.Nodes[Index].Kind = xakFunction) and (Expr.Code.Nodes[Index].Op = Ord(xfnFunctionLookup)) and
    LookupLiteral(Expr.Code, Expr.Code.NodeArray, Index, NamespaceUri, LocalName);
end;

function LandrixXmlXPathNodeBaseUri(Tree: TLandrixXmlXPathTree; Node: Integer; out Uri: TLandrixXmlUtf8): Boolean;
begin
  Result := NodeBaseUri(Tree, Node, Uri);
end;

end.
