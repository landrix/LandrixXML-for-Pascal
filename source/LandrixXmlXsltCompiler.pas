{ LandrixXml - dependency-free XML library for Delphi and Free Pascal.

  Copyright (c) 2026 Landrix Software
  Licensed under the MIT License. See the LICENSE file in the project root
  or https://opensource.org/licenses/MIT for the full license text.

  Internal unit of the XSLT processor (LandrixXmlXslt), not part of the
  documented API: the compiled form of a stylesheet (instructions,
  templates, modes, global variables) and the compiler that reads the
  stylesheet modules into it.

  Every XPath expression is compiled with a static context of its own:
  the namespaces in scope at its element, and the variables visible there
  in slot order (the globals in slots 0 to GlobalCount - 1, the
  parameters and local variables of the template or function after them,
  each binding in a slot of its own; a name shadowed by a later binding is
  replaced by a placeholder that no reference can match). The functions
  are declared in the same order in every context, so that their index
  is that of the definitions the runtime builds (Functions).

  A global variable whose value is a sequence constructor is bound as the
  call xsl-internal-f:global(N) (a function the runtime implements), so
  that it is evaluated on first use like the others. current() is a
  function of the runtime too (the context item of the instruction, also
  an atomic one). doc(), doc-available() and document() resolve relative
  URIs against the module they are written in: each module has its own
  definitions, declared under the fn names in the contexts of that module
  only. }

unit LandrixXmlXsltCompiler;

{$I LandrixXml.inc}

interface

uses
  SysUtils,
  Classes,
  Contnrs,
  LandrixXmlBase,
  LandrixXmlXPathTree,
  LandrixXmlXPath,
  LandrixXmlXPathEval,
  LandrixXmlXslt,
  LandrixXmlXPathSerialize,
  LandrixXmlXPathFormat;

const
  XsltNamespace = 'http://www.w3.org/1999/XSL/Transform';
  { the namespace of the W3C error codes (err:code of xsl:catch) }
  XsltErrorNamespace = LandrixXmlXPathErrorNamespace;
  { the namespace of the functions the runtime adds (global) }
  XsltInternalNamespace = 'urn:landrix:xslt-internal';
  { the namespaces of node-set() }
  ExslCommonNamespace = 'http://exslt.org/common';
  MsxslNamespace = 'urn:schemas-microsoft-com:xslt';

  { the fixed functions, in this order in every static context }
  XfnGlobal = 0;
  XfnCurrent = 1;
  { format-dateTime, format-date, format-time with 2 and 5 arguments }
  XfnFormatDateTime2 = 2;
  XfnFormatDateTime5 = 3;
  XfnFormatDate2 = 4;
  XfnFormatDate5 = 5;
  XfnFormatTime2 = 6;
  XfnFormatTime5 = 7;
  { current-group(), current-grouping-key(), generate-id() with 0 and 1,
    key() with 2 and 3 arguments }
  XfnCurrentGroup = 8;
  XfnCurrentGroupingKey = 9;
  XfnGenerateId0 = 10;
  XfnGenerateId1 = 11;
  XfnKey2 = 12;
  XfnKey3 = 13;
  { format-number() with 2 and 3 arguments }
  XfnFormatNumber2 = 14;
  XfnFormatNumber3 = 15;
  { system-property#1, function-available#1/#2, element-available#1 }
  XfnSystemProperty = 16;
  XfnFunctionAvailable1 = 17;
  XfnFunctionAvailable2 = 18;
  XfnElementAvailable = 19;
  { regex-group#1 }
  XfnRegexGroup = 20;
  { the XSLT 3.0 functions: copy-of#0/#1, snapshot#0/#1 (18.3, 18.4),
    current-output-uri#0 (25.3.1), available-system-properties#0
    (20.4.5), stream-available#1 (18.1.3); and type-available#1 (XSLT 2.0,
    XSLT 3.0 24.1.4) }
  XfnCopyOf0 = 21;
  XfnCopyOf1 = 22;
  XfnSnapshot0 = 23;
  XfnSnapshot1 = 24;
  XfnCurrentOutputUri = 25;
  XfnAvailableSystemProperties = 26;
  XfnStreamAvailable = 27;
  XfnTypeAvailable = 28;
  { unparsed-entity-uri#1/#2, unparsed-entity-public-id#1/#2 (XSLT 3.0
    20.4.2, 20.4.3; no DTD is read, so there is no unparsed entity) }
  XfnUnparsedEntityUri1 = 29;
  XfnUnparsedEntityUri2 = 30;
  XfnUnparsedEntityPublicId1 = 31;
  XfnUnparsedEntityPublicId2 = 32;
  { accumulator-before#1, accumulator-after#1 (XSLT 3.0 18.2.6, 18.2.7) }
  XfnAccumulatorBefore = 33;
  XfnAccumulatorAfter = 34;
  { current-merge-group#0/#1, current-merge-key#0 (XSLT 3.0 15.6) }
  XfnCurrentMergeGroup0 = 35;
  XfnCurrentMergeGroup1 = 36;
  XfnCurrentMergeKey = 37;
  { exsl:node-set#1 and msxsl:node-set#1, which stylesheets for XSLT 1.0
    call on a temporary tree: their argument (Saxon: its first item.
    Saxon difference: exsl-node-set-several) }
  XfnExslNodeSet = 38;
  XfnMsxslNodeSet = 39;
  { XSLT 4.0 only (see XsltFixedFunctionUri): apply-templates#1/#2,
    map-for-key#1/#2, regex-groups#0, character-map#1,
    current-merge-key-array#0 }
  XfnApplyTemplates1 = 40;
  XfnApplyTemplates2 = 41;
  XfnMapForKey1 = 42;
  XfnMapForKey2 = 43;
  XfnRegexGroups = 44;
  XfnCharacterMap = 45;
  XfnCurrentMergeKeyArray = 46;
  XfnFixedCount = 47;
  { then per static base URI (each module's URI, then those xml:base
    gives elements of the modules): doc#1, doc-available#1, document#1,
    document#2, unparsed-text#1/#2, unparsed-text-available#1/#2,
    unparsed-text-lines#1/#2, json-doc#1/#2 }
  XfnPerModule = 12;
  XfnDoc = 0;
  XfnDocAvailable = 1;
  XfnDocument = 2;
  XfnDocument2 = 3;
  XfnUnparsedText1 = 4;
  XfnUnparsedText2 = 5;
  XfnUnparsedTextAvailable1 = 6;
  XfnUnparsedTextAvailable2 = 7;
  XfnUnparsedTextLines1 = 8;
  XfnUnparsedTextLines2 = 9;
  XfnJsonDoc1 = 10;
  XfnJsonDoc2 = 11;

{ What element-available() answers for the XSLT element with this local
  name: true for the elements the compiler translates (every element of
  XSLT 3.0 but xsl:import-schema); for xsl:evaluate it is AllowEvaluate
  (the property AllowEvaluate of the transformer; True in a static
  expression, which is evaluated before there is a transformer) }
function XsltElementAvailable(const Local: TLandrixXmlUtf8; AllowEvaluate, Xslt40: Boolean): Boolean;
{ for the tests: '' if the table of XSLT elements is in order and every
  name of it is found, else what is wrong }
function XsltElementTableError: string;

{ The Clark name of the format of xsl:result-document: a QName with the
  given namespaces (no default namespace) or an EQName (Q, the URI in braces, the local name; as
  Saxon accepts it; Prefixed: in XSLT 4.0 with a prefix after the URI, too);
  '' if it is neither or the prefix is not declared. }
function XsltFormatClark(const Name: TLandrixXmlUtf8; const Prefixes, Uris: TLandrixXmlUtf8Array;
  Prefixed: Boolean = False): TLandrixXmlUtf8;

{ The Clark names (separated by spaces) of a cdata-section-elements value:
  QNames separated by white space (an unprefixed one in the default
  namespace of Prefixes and Uris) or EQNames. False, with Bad the first
  one, if a name is neither or its prefix is not declared. Prefixed: see
  XsltFormatClark }
function XsltCDataNames(const Value: TLandrixXmlUtf8; const Prefixes, Uris: TLandrixXmlUtf8Array;
  Prefixed: Boolean; out Names, Bad: TLandrixXmlUtf8): Boolean;

{ XPathOutputPropertyStatus for the output definitions of XSLT
  (xsl:output, xsl:result-document): also the XSLT 3.0 methods json and
  adaptive, allow-duplicate-names and build-tree (yes or no, also true,
  false, 1, 0), json-node-output-method (xml, xhtml, html or text),
  item-separator (any value, not trimmed), parameter-document (a URI)
  and any encoding (checked when serializing); Xslt40: also the method csv
  and the parameters of Serialization 4.0 }
function XsltOutputPropertyStatus(const Name, Value: TLandrixXmlUtf8; Xslt40: Boolean): TXPathOutputStatus;

{ the value of the attribute Name as xsl:output uses it: white space around
  it dropped, but not from the values of item-separator, indent-unit,
  line-ending, csv-separator and csv-quote-character }
function XsltOutputValue(const Name, Value: TLandrixXmlUtf8): TLandrixXmlUtf8;

{ '' if the properties of an output definition go together, else the one
  that is not supported with the method: build-tree="yes" with the json,
  csv and adaptive methods (they serialize the raw result) }
function XsltOutputConflict(Props: TXPathOutputProperties): string;

{ The serialization parameters of a parameter document (Tree, its
  document element output:serialization-parameters, else SEPM0017) read
  into Props (fn:serialize's checks: SEPM0017, SEPM0018, SEPM0019), those
  of Serialization 4.0 too with Xslt40 }
procedure XsltReadParameters(Tree: TLandrixXmlXPathTree; Props: TXPathOutputProperties; Xslt40: Boolean);

{ How a collation URI is treated: 0 a supported one (Collation), 1 a
  collation Saxon recognizes (UCA, Saxon's own): not supported, 2 a URI
  that is not recognized as a collation (the error of the instruction).
  Xslt40: the collations of XPath 4.0 are supported }
function XsltCollationKind(const Uri: TLandrixXmlUtf8; Xslt40: Boolean;
  out Collation: TLandrixXmlXPathCollation): Integer;

const
  { the XPath profile of a stylesheet, by TXsltCompiled.Xslt40 }
  XsltProfile: array[Boolean] of TLandrixXmlXPathProfile = (xppXPath31, xppXPath40);

type
  { a string list that compares byte by byte (TStringList compares by the
    locale: AnsiCompareStr) }
  TXsltStringList = class(TStringList)
  protected
{$IFDEF FPC}
    function DoCompareText(const S1, S2: string): PtrInt; override;
{$ELSE}
    function CompareStrings(const S1, S2: string): Integer; override;
{$ENDIF}
  end;

  TXsltInstrKind = (xskLiteralElement, xskText, xskValueOf, xskApplyTemplates, xskCallTemplate,
    xskVariable, xskIf, xskChoose, xskWhen, xskForEach, xskSequence, xskCopyOf, xskCopy,
    xskElement, xskAttribute, xskComment, xskProcessingInstruction, xskMessage, xskDocument,
    xskNumber, xskNamespace, xskForEachGroup, xskPerformSort, xskAnalyzeString, xskNextMatch,
    xskApplyImports, xskResultDocument, xskUseAttributeSets, xskExtension, xskIterate, xskBreak,
    xskNextIteration, xskMap, xskMapEntry, xskArray, xskArrayMember, xskOnEmpty, xskOnNonEmpty,
    xskWherePopulated, xskConditional, xskTry, xskCatch, xskAssert, xskSourceDocument, xskMerge, xskEvaluate, xskAbsent);

  { a value with literal parts and expressions in curly brackets: Exprs[I] nil for a
    literal part }
  TXsltAvt = class
  public
    Parts: TLandrixXmlUtf8Array;
    Exprs: array of TLandrixXmlXPathExpression;
    function IsLiteral: Boolean;
  end;

  TXsltInstr = class;

  { one xsl:sort or xsl:merge-key (MergeKey; it has no stable): the key
    (Select, or the sequence constructor in Body) and its attribute value
    templates (nil where the attribute is absent) }
  TXsltSortKey = class
  public
    MergeKey: Boolean;
    Select: TLandrixXmlXPathExpression;
    Body: TObjectList;
    Order: TXsltAvt;
    DataType: TXsltAvt;
    CaseOrder: TXsltAvt;
    Collation: TXsltAvt;
    { nil for an empty literal value too }
    Lang: TXsltAvt;
    { the default collation }
    DefaultCollation: TLandrixXmlXPathCollation;
    Stable: TXsltAvt;
    { the xsl:sort element, for the position of its errors (owned) }
    Where: TXsltInstr;
    constructor Create;
    destructor Destroy; override;
  end;

  { one xsl:merge-source of an xsl:merge (XSLT 3.0 15.3): its name ('' for
    none), the anchor items (ForEachItem) or the URIs of the documents
    that are the anchor items (ForEachSource; both nil: one input
    sequence, selected with the focus of the xsl:merge), the items of an
    input sequence (Select), sort-before-merge, the merge keys
    (TXsltSortKey with MergeKey, owned), and for the documents of
    for-each-source the accumulators of use-accumulators
    (TXsltAccumulator each, not owned) and their names (see
    TCompiler.UseAccumulators) }
  TXsltMergeSource = class
  public
    Name: TLandrixXmlUtf8;
    ForEachItem: TLandrixXmlXPathExpression;
    ForEachSource: TLandrixXmlXPathExpression;
    Select: TLandrixXmlXPathExpression;
    SortBefore: Boolean;
    { streamable="yes": the items select gives are snapshots (XSLT 3.0
      15.4) }
    Streamable: Boolean;
    Keys: TObjectList;
    Sets: TList;
    Accumulators: TLandrixXmlUtf8;
    { the xsl:merge-source element, for the position of its errors and
      its static base URI (owned) }
    Where: TXsltInstr;
    constructor Create;
    destructor Destroy; override;
  end;

  TXsltAttributeTemplate = class
  public
    NamespaceUri: TLandrixXmlUtf8;
    Prefix: TLandrixXmlUtf8;
    LocalName: TLandrixXmlUtf8;
    Value: TXsltAvt;
  end;

  { xsl:with-param, or a parameter supplied to a template }
  TXsltWithParam = class
  public
    Name: TLandrixXmlUtf8;
    { the static base URI (of a temporary tree its body makes) }
    BaseUri: TLandrixXmlUtf8;
    { tunnel="yes": passed on to the templates the called one invokes }
    Tunnel: Boolean;
    Select: TLandrixXmlXPathExpression;
    { an attribute of an element that calls a named template (XSLT 4.0
      10.1.3) for a parameter with an atomic type: its value as an
      xs:untypedAtomic, with AvtBoolean one of yes, true, 1, no, false
      and 0, AvtQName the cast to xs:QName with the namespaces of the
      element (nil for another type); nil for the others }
    Avt: TXsltAvt;
    AvtBoolean: Boolean;
    AvtQName: TLandrixXmlXPathExpression;
    Body: TObjectList;
    HasAs: Boolean;
    AsType: TLandrixXmlXPathSequenceType;
    { xsl:with-param of xsl:next-iteration: the parameter of the
      xsl:iterate it sets (not owned) }
    Target: TXsltInstr;
    constructor Create;
    destructor Destroy; override;
  end;

  { xsl:evaluate (XSLT 3.0 10.4): its number among the xsl:evaluate
    instructions of the stylesheet (the run keeps the compiled target
    expressions per instruction), the expressions of its attributes (nil
    where the attribute is absent; base-uri and schema-aware are
    attribute value templates) and what the static context of the target
    expression takes from the stylesheet: the default namespace for
    elements and types (xpath-default-namespace), the namespaces in scope
    without the default one (both for an instruction without
    namespace-context) and the functions, by index of the function table,
    under the names they have for the target expression (see
    TCompiler.CompileEvaluate; the stylesheet functions also need
    TXsltCompiled.EvaluateFunctions). The required type is HasAs and
    AsType of the instruction, the xsl:with-param children are its
    Params, the content of its xsl:fallback children its Body. }
  TXsltEvaluate = class
  public
    Index: Integer;
    XPath: TLandrixXmlXPathExpression;
    ContextItem: TLandrixXmlXPathExpression;
    WithParams: TLandrixXmlXPathExpression;
    NamespaceContext: TLandrixXmlXPathExpression;
    BaseUri: TXsltAvt;
    SchemaAware: TXsltAvt;
    { XSLT 4.0; nil: no }
    Trusted: TXsltAvt;
    DefaultNamespace: TLandrixXmlUtf8;
    { the default collation }
    DefaultCollation: TLandrixXmlXPathCollation;
    Prefixes: TLandrixXmlUtf8Array;
    Uris: TLandrixXmlUtf8Array;
    FunctionUris: TLandrixXmlUtf8Array;
    FunctionNames: TLandrixXmlUtf8Array;
    FunctionFlags: array of TLandrixXmlXPathFunctionFlags;
  end;

  TXsltInstr = class
  public
    Kind: TXsltInstrKind;
    Module: TLandrixXmlUtf8;
    { the static base URI (xml:base applied): the base URI of a temporary
      tree it makes }
    BaseUri: TLandrixXmlUtf8;
    Line: Integer;
    Column: Integer;
    { processed in backwards compatible mode (a version below 2.0) }
    Backwards: Boolean;
    { the TXsltCompiled of the library package the instruction belongs to
      (its output definitions and strip rules); nil: the top-level
      package }
    Part: TObject;
    { the sequence constructor (TXsltInstr, owned) }
    Body: TObjectList;
    Select: TLandrixXmlXPathExpression;
    { xsl:if, xsl:when: the test; xsl:map-entry: the key; xsl:map and
      xsl:record: duplicates; xsl:array: for-each }
    Test: TLandrixXmlXPathExpression;
    Text: TLandrixXmlUtf8;
    { a literal result element and its namespaces and attributes }
    NamespaceUri: TLandrixXmlUtf8;
    Prefix: TLandrixXmlUtf8;
    LocalName: TLandrixXmlUtf8;
    NsPrefixes: TLandrixXmlUtf8Array;
    NsUris: TLandrixXmlUtf8Array;
    Attributes: TObjectList;
    { xsl:element, xsl:attribute, xsl:processing-instruction: the name and
      namespace; xsl:value-of: the separator; xsl:message: terminate }
    NameAvt: TXsltAvt;
    NamespaceAvt: TXsltAvt; { also the error-code of xsl:message }
    { xsl:value-of, xsl:attribute: the separator }
    Separator: TXsltAvt;
    { cdata of xsl:text and xsl:value-of (XSLT 4.0) }
    CData: TXsltAvt;
    { the namespaces to resolve a computed name with (xsl:element,
      xsl:attribute) }
    ScopePrefixes: TLandrixXmlUtf8Array;
    ScopeUris: TLandrixXmlUtf8Array;
    { apply-templates: the mode (TXsltMode), CurrentMode for #current;
      call-template: the template (TXsltTemplate) }
    Mode: TObject;
    CurrentMode: Boolean;
    { apply-templates without select (child::node(): XTTE0510 for an
      atomic context item) }
    ImplicitSelect: Boolean;
    Template: TObject;
    { with-param (TXsltWithParam, owned) }
    Params: TObjectList;
    { xsl:variable, xsl:param of a template: the slot and name (Clark);
      Tunnel: a tunnel parameter }
    Slot: Integer;
    VarName: TLandrixXmlUtf8;
    IsParam: Boolean;
    Tunnel: Boolean;
    Required: Boolean;
    HasAs: Boolean;
    AsType: TLandrixXmlXPathSequenceType;
    { an extension instruction (no extension is known): whether it has
      xsl:fallback (Body: the content of each, in order; none:
      XTDE1450 when it is evaluated), Text its name }
    HasFallback: Boolean;
    { xsl:next-match and xsl:apply-imports of XSLT 4.0 (version 4.0 or
      above): the parameters of the current template rule are passed on }
    PassParams: Boolean;
    { xsl:choose: the xsl:when branches (owned); Body is xsl:otherwise }
    Branches: TObjectList;
    { xsl:number: the level (0 single, 1 multiple, 2 any), the branches of
      the count and from patterns (none: the default count pattern), the
      value, the format and the grouping (nil if not given) }
    NumberLevel: Integer;
    { xsl:for-each-group: 0 group-by, 1 group-adjacent (the key in Test),
      2 group-starting-with, 3 group-ending-with (the pattern in
      CountPatterns) }
    GroupKind: Integer;
    { merge-when may use the position or the number of the groups }
    GroupPosition: Boolean;
    { xsl:for-each-group composite="yes" (XSLT 3.0 14.1): the whole key
      of an item is one grouping key }
    GroupComposite: Boolean;
    CountPatterns: array of TLandrixXmlXPathExpression;
    CountRelative: array of Boolean;
    { xsl:number: every branch of count is an element name (namespace URI
      and local name per branch): a node with a parent is matched by its
      name alone, without the evaluator }
    CountPlain: Boolean;
    CountUris: array of TLandrixXmlUtf8;
    CountLocals: array of TLandrixXmlUtf8;
    FromPatterns: array of TLandrixXmlXPathExpression;
    FromRelative: array of Boolean;
    NumberValue: TLandrixXmlXPathExpression;
    FormatAvt: TXsltAvt;
    { xsl:number lang, ordinal and letter-value (nil if absent; a
      literal empty lang counts as absent, as Saxon) }
    NumberLang, NumberOrdinal, LetterValue: TXsltAvt;
    GroupingSeparator: TXsltAvt;
    GroupingSize: TXsltAvt;
    { xsl:number start-at (XSLT 3.0 12.1; nil if absent) }
    StartAt: TXsltAvt;
    { xsl:for-each-group: the collation (nil if absent), and the
      default collation }
    CollationAvt: TXsltAvt;
    DefaultCollation: TLandrixXmlXPathCollation;
    { xsl:text, xsl:value-of: disable-output-escaping="yes" }
    NoEscape: Boolean;
    { xsl:copy, xsl:copy-of: copy-namespaces="no" }
    NoNamespaces: Boolean;
    { xsl:copy-of: copy-accumulators="yes" (XSLT 3.0 18.2.10) }
    CopyAccumulators: Boolean;
    { xskText: a text value template (expand-text="yes"; nil for literal
      text, which is Text) }
    TextAvt: TXsltAvt;
    { xsl:for-each, xsl:apply-templates, xsl:for-each-group,
      xsl:perform-sort: the sort keys (TXsltSortKey, owned; nil if none) }
    SortKeys: TObjectList;
    { xsl:merge: its xsl:merge-source elements (TXsltMergeSource, owned;
      nil for another instruction); Body is the xsl:merge-action }
    MergeSources: TObjectList;
    { xsl:evaluate: what it needs besides Params, Body, HasFallback, HasAs
      and AsType (owned; nil for another instruction) }
    Evaluate: TXsltEvaluate;
    { xsl:analyze-string: regex and flags (nil if absent); Body is
      xsl:matching-substring, NonMatching xsl:non-matching-substring
      (owned; xskExtension: its other children, compiled for their static
      errors only) }
    RegexAvt: TXsltAvt;
    FlagsAvt: TXsltAvt;
    NonMatching: TObjectList;
    { xsl:result-document: href (nil if absent), the format in FormatAvt
      (nil if absent; a literal one is checked when compiled) and the
      serialization attributes: the output property names (output-version
      as version) and their attribute value templates }
    HrefAvt: TXsltAvt;
    OutputNames: TLandrixXmlUtf8Array;
    OutputAvts: array of TXsltAvt;
    { cdata-section-elements and suppress-indentation (nil if absent):
      added to the output definition's }
    CDataAvt, SuppressAvt: TXsltAvt;
    { a literal result element, xsl:element, xsl:copy: the attribute sets
      it uses (an xskUseAttributeSets, owned; nil if none);
      xskUseAttributeSets: the names (Clark) and, resolved, the
      xsl:attribute-set declarations they expand to in order (TXsltTemplate
      each, not owned); xskSourceDocument: Sets holds the accumulators of
      its use-accumulators (TXsltAccumulator each, not owned), Text their
      names (see TCompiler.UseAccumulators) }
    { a literal result element: the namespaces exclude-result-prefixes
      left out (an aliased one is copied all the same) }
    ExPrefixes: TLandrixXmlUtf8Array;
    ExUris: TLandrixXmlUtf8Array;
    UseSets: TXsltInstr;
    SetNames: TLandrixXmlUtf8Array;
    Sets: TList;
    { xsl:result-document: the character map of its use-character-maps
      (a TXPathOutputProperties with the mappings only, owned; nil if
      none), added to that of the output definition }
    MapProps: TObject;
    { xsl:iterate: its xsl:on-completion (an xskSequence with Select or
      Body, owned; nil if none); the parameters are in Branches
      (xskVariable with IsParam, owned) }
    Completion: TXsltInstr;
    { xsl:catch: the name tests of its errors attribute, one per index:
      the namespace URI (ErrorAnyUri: any namespace) and the local name
      ('*': any); the first of its seven slots (err:code ...) is Slot.
      xsl:try: the xsl:catch elements are in Branches (owned) }
    ErrorUris: TLandrixXmlUtf8Array;
    ErrorLocals: TLandrixXmlUtf8Array;
    ErrorAnyUri: array of Boolean;
    constructor Create(AKind: TXsltInstrKind);
    destructor Destroy; override;
  end;

  TXsltTemplate = class
  public
    Name: TLandrixXmlUtf8;
    Module: TLandrixXmlUtf8;
    Line: Integer;
    Column: Integer;
    { the parameters (xskVariable with IsParam, owned) }
    Params: TObjectList;
    Body: TObjectList;
    FrameSize: Integer;
    Precedence: Integer;
    HasAs: Boolean;
    AsType: TLandrixXmlXPathSequenceType;
    { a stylesheet function with cache="yes" or new-each-time="no" (XSLT
      3.0 section 10.3.8: a hint; the run remembers results, see
      TRun.CallFunction; Saxon remembers them for both) }
    Cache: Boolean;
    { a stylesheet function: its index in FC.UserFunctions }
    FunctionIndex: Integer;
    { XSLT 4.0 10.3: optional parameters. MainFunction: this is a form of
      that function without parameters and body of its own (nil for all
      others): with FormArity arguments, the rest by their defaults
      (DefaultParam -1), or without arguments the default of the
      parameter DefaultParam (for a call by keywords that leaves it out);
      FormFocus: a default it evaluates is an expression or a sequence
      constructor, which may depend on the focus of the caller.
      The function itself: the names of its parameters and the index of
      the form that gives the default of each (-1: required), and the
      frame size of the defaults }
    MainFunction: TXsltTemplate;
    FormArity: Integer;
    DefaultParam: Integer;
    FormFocus: Boolean;
    ParamNames: TLandrixXmlUtf8Array;
    ParamDefaults: array of Integer;
    DefaultFrameSize: Integer;
    { xsl:context-item (XSLT 3.0): its use (ContextOptional, also without
      one; ContextRequired: XTTE3090 if the context item is absent;
      ContextAbsent: the body and parameters run with an absent focus),
      the test ". instance of TYPE" of its as attribute (nil if none: in
      FC.Expressions; XTTE0590 if it is false) and its position }
    ContextUse: Integer;
    ContextTest: TLandrixXmlXPathExpression;
    ContextLine: Integer;
    ContextColumn: Integer;
    { a named template whose visibility is public or final (XTDE0040 for
      an initial template that is not; every named template of an
      xsl:stylesheet, as XSLT 3.0 3.5 makes them public) }
    IsPublic: Boolean;

    constructor Create;
    destructor Destroy; override;
  end;

  { what a pattern for maps, arrays and JNodes of XSLT 4.0 (6.3.5) asks of a
    sequence: empty-sequence(), or items that each match one of the
    branches of a pattern }
  TXsltSequencePattern = class
  public
    Empty: Boolean;
    Occurrence: TLandrixXmlXPathOccurrence;
    Patterns: array of TLandrixXmlXPathExpression;
    Relative: array of Boolean;
    { the default priority of the pattern }
    Priority: Double;
  end;

  { the patterns of XSLT 4.0 for items that are no nodes (6.3.4 to 6.3.9)
    but ".", the HostObject of their expression. That is a pattern of the
    form .[...] for the kind of the item, the keys of a map, the key of a
    JNode and the predicates; the values are left to Sequences: those of
    the entries of a map (Access gives the value), of each member of an
    array or of a JNode. }
  TXsltItemPatternKind = (xipAtomic, xipRecord, xipMap, xipArray, xipJNode);
  TXsltItemPattern = class
  public
    Kind: TXsltItemPatternKind;
    { TXsltSequencePattern, owned }
    Sequences: TObjectList;
    Access: array of TLandrixXmlXPathExpression;
    { the default priority (6.4.2 to 6.4.7) }
    Priority: Double;
    constructor Create;
    destructor Destroy; override;
  end;

  TXsltRule = class
  public
    Template: TXsltTemplate;
    Pattern: TLandrixXmlXPathExpression;
    Relative: Boolean;
    Priority: Double;
    Precedence: Integer;
    Order: Integer;
    { the branches of a union pattern are one rule (xsl:next-match does not
      choose the template again): the template has a priority attribute (as
      in Saxon), or XSLT 4.0 }
    OneRule: Boolean;
    { the package instance that declares the rule, as minus its depth in
      the uses (0 the top-level package): a rule a using package adds
      to a mode of a used one in xsl:override is tried before the rules
      of the used package, whatever their import precedence and priority
      (XSLT 3.0 3.5.4) }
    Layer: Integer;
  end;

const
  { the use attribute of xsl:context-item and xsl:global-context-item }
  ContextOptional = 0;
  ContextRequired = 1;
  ContextAbsent = 2;

type
  { on-no-match of xsl:mode: the built-in template rules }
  TXsltOnNoMatch = (xnmTextOnlyCopy, xnmDeepCopy, xnmShallowCopy, xnmDeepSkip, xnmShallowSkip, xnmFail);

  TXsltMode = class
  public
    Name: TLandrixXmlUtf8;
    { the properties xsl:mode declarations give (XSLT 3.0): the built-in
      rules, on-multiple-match="fail" (XTDE0540), typed yes, lax or strict
      (XTTE3100 for an element or attribute node xsl:apply-templates
      selects; no node is typed); for the initial mode (Saxon): an xsl:mode
      says visibility="private" (no default visibility: Saxon starts
      such a mode), an xsl:mode gives on-no-match }
    OnNoMatch: TXsltOnNoMatch;
    FailOnMultiple: Boolean;
    Typed: Boolean;
    IsPrivate: Boolean;
    NoMatchGiven: Boolean;
    { an initial mode of a package (xsl:package) must be eligible (XSLT
      3.0 2.3.3; XTDE0045 if not): the unnamed mode, the default mode, a
      mode an xsl:mode declares with public or final visibility, or with
      declared-modes="no" a mode a template rule names that neither its
      xsl:mode nor an xsl:expose makes private }
    Eligible: Boolean;
    { public or final in its package (xsl:package) }
    IsPublic: Boolean;
    { while compiling: an xsl:mode declares the mode, and the visibility
      attribute of the declaration in force ('' none) }
    IsDeclared: Boolean;
    DeclaredVisibility: TLandrixXmlUtf8;
    { XSLT 4.0: as, the type of the result of its rules, and
      copy-namespaces="no" for the built-in ones }
    HasAs: Boolean;
    AsType: TLandrixXmlXPathSequenceType;
    NoNamespaces: Boolean;
    { use-accumulators of its xsl:mode (XSLT 3.0 18.2.2): the
      accumulators applicable to the documents of the initial match
      selection when it is the initial mode (TXsltAccumulator each, not
      owned; none without the attribute) }
    Accumulators: TList;
    { the rules whose pattern names an element or attribute (by kind and
      Clark name: "e" or "a" before the Clark name), each a TList of TXsltRule
      in the order they are tried; the others in Others }
    Named: TStringList;
    Others: TList;
    constructor Create;
    destructor Destroy; override;
  end;

  { a labeled record type of xsl:record-type (XSLT 4.0 5.4.2) }
  TXsltRecordDef = class(TLandrixXmlXPathRecordDef)
  public
    { by field: the hidden global variable with the initial value (Clark
      name, '' none), and while the package is compiled the reference to
      it; the integrity constraint }
    ValueNames: TLandrixXmlUtf8Array;
    Values: array of TLandrixXmlXPathExpression;
    Where: TLandrixXmlXPathExpression;
    { while compiling: the declaration (TDecl), and whether the fields are
      known }
    Decl: TObject;
    Ready: Boolean;
  end;

  { a named type of a package: of xsl:item-type or xsl:record-type (Def),
    or that of a field of a record type (for its constructor function) }
  TXsltNamedType = class
  public
    Clark: TLandrixXmlUtf8;
    Resolved: TLandrixXmlXPathSequenceType;
    IsRecord: Boolean;
    Def: TXsltRecordDef;
    { public or private; '' for that of a field }
    Visibility: TLandrixXmlUtf8;
    { while compiling: the declaration (TDecl; nil for a type accepted
      from a used package), another one of the same name and import
      precedence, 0 declared, 1 being resolved, 2 resolved }
    Decl: TObject;
    Duplicate: TObject;
    State: Integer;
  end;

  TXsltTypeResolver = procedure(T: TXsltNamedType) of object;

  { the named types of a package by Clark name (owned) }
  TXsltTypes = class(TLandrixXmlXPathTypeLookup)
  private
    FNames: TStringList;
    function GetCount: Integer;
    function GetItem(I: Integer): TXsltNamedType;
  public
    { while compiling: resolves a type when it is first referred to }
    OnResolve: TXsltTypeResolver;
    constructor Create;
    destructor Destroy; override;
    function Add(const Clark: TLandrixXmlUtf8): TXsltNamedType;
    function Find(const Clark: TLandrixXmlUtf8): TXsltNamedType;
    function FindType(const NamespaceUri, LocalName: TLandrixXmlUtf8;
      out T: TLandrixXmlXPathSequenceType): Boolean; override;
    property Count: Integer read GetCount;
    property Items[I: Integer]: TXsltNamedType read GetItem;
  end;

  TXsltGlobal = class
  public
    Name: TLandrixXmlUtf8;
    Lexical: TLandrixXmlUtf8;
    Module: TLandrixXmlUtf8;
    { the static base URI (of a temporary tree its body makes) }
    BaseUri: TLandrixXmlUtf8;
    Line: Integer;
    Column: Integer;
    Slot: Integer;
    IsParam: Boolean;
    Required: Boolean;
    Select: TLandrixXmlXPathExpression;
    Body: TObjectList;
    { xsl-internal-f:global(Slot) for a body }
    Call: TLandrixXmlXPathExpression;
    FrameSize: Integer;
    Precedence: Integer;
    HasAs: Boolean;
    AsType: TLandrixXmlXPathSequenceType;
    { static="yes" (XSLT 3.0 9.6: evaluated at load time too); a static
      parameter whose value was supplied before loading: the kind (0 a
      string, 2 an XPath expression; -1 none) and the text of that value,
      which each run uses instead of the select }
    IsStatic: Boolean;
    StaticKind: Integer;
    StaticValue: TLandrixXmlUtf8;
    { a static declaration whose value at load time has only atomic
      values (HasStaticItems): each run binds that value; one with nodes
      or function items, which belong to the evaluator that made them, is
      evaluated again }
    HasStaticItems: Boolean;
    StaticItems: TLandrixXmlXPathSequence;
    { a static declaration overridden by a non-static one of higher
      import precedence: kept in a slot of its own (after the other
      globals) for the selects of the static declarations, which see only
      static variables (XSLT 3.0 9.6); FindGlobal and the parameter list
      leave it out }
    Shadowed: Boolean;
    { the TXsltCompiled of the library package that declares it (its
      value has an absent focus, XSLT 3.0 2.3.2); nil: the top-level
      package }
    Part: TObject;
    { an xsl:override of a package that uses this one replaces it: a
      required parameter needs no value (XTDE0050) }
    Overridden: Boolean;
    { the initial value of a field of a record type (XSLT 4.0 5.4.2.1): its
      value has an absent focus, every package may refer to it }
    IsField: Boolean;
    { an xsl:with-param of xsl:use-package (XSLT 4.0 3.4.4): a variable
      of the using package no expression can name but the select of the
      parameter it is for, which has IsGiven (a value supplied for the
      run is not for it, nor XTDE0050) }
    IsGivenValue: Boolean;
    IsGiven: Boolean;
    constructor Create;
    destructor Destroy; override;
  end;

  { one xsl:key declaration: its match pattern branches and use }
  TXsltKeyDecl = class
  public
    Patterns: array of TLandrixXmlXPathExpression;
    Relative: array of Boolean;
    { the use expression, or nil and the sequence constructor in Body
      (TXsltInstr, owned) with its frame size }
    Use: TLandrixXmlXPathExpression;
    Body: TObjectList;
    FrameSize: Integer;
    { backwards compatible mode: the values are indexed as strings }
    Backwards: Boolean;
    { a pattern may match namespace nodes (GivesNamespaces): these are
      looked at too when the index is built }
    Namespaces: Boolean;
    { a pattern gives the nodes of key(): Namespaces if any key of the
      package has it }
    CallsKey: Boolean;
    constructor Create;
    destructor Destroy; override;
  end;

  { the declarations of a key name (TXsltKeyDecl, owned) }
  TXsltKey = class
  public
    Name: TLandrixXmlUtf8;
    Index: Integer;
    { composite="yes" (XSLT 3.0 20.2.1): the whole value of the key
      specifier is one key value; the same in every declaration of the
      name (XTSE1222) }
    Composite: Boolean;
    { its collation; the same in every
      declaration of the name (XTSE1220) }
    Collation: TLandrixXmlXPathCollation;
    Decls: TObjectList;
    constructor Create;
    destructor Destroy; override;
  end;

  { one xsl:accumulator-rule (XSLT 3.0 18.2): the branches of its match
    pattern, its phase (Post: "end", the second visit of a node) and the
    new value: Select, or the sequence constructor in Body (TXsltInstr,
    owned); neither: the empty sequence }
  TXsltAccumulatorRule = class
  public
    Patterns: array of TLandrixXmlXPathExpression;
    Relative: array of Boolean;
    Post: Boolean;
    { XSLT 4.0: for an element the rule sees a snapshot of it }
    Capture: Boolean;
    Select: TLandrixXmlXPathExpression;
    Body: TObjectList;
    constructor Create;
    destructor Destroy; override;
  end;

  { an xsl:accumulator declaration (XSLT 3.0 18.2): its initial value,
    its type (HasAs) and its rules in declaration order (the last one
    that matches a node in a phase gives the new value); the rules run
    in a frame of FrameSize slots with the value so far ($value) in
    ValueSlot }
  TXsltAccumulator = class
  public
    Name: TLandrixXmlUtf8;
    Precedence: Integer;
    Initial: TLandrixXmlXPathExpression;
    HasAs: Boolean;
    AsType: TLandrixXmlXPathSequenceType;
    Rules: TObjectList;
    ValueSlot: Integer;
    FrameSize: Integer;
    { a rule with phase "start" or "end" (HasPost): without one no
      pattern is tried in that phase }
    HasPre, HasPost: Boolean;
    constructor Create;
    destructor Destroy; override;
  end;

  TXsltCompiled = class
  public
    { compiled by the rules of XSLT 4.0, with XPath 4.0
      (TLandrixXmlXsltStylesheet.Xslt40; the same for all packages) }
    Xslt40: Boolean;
    Globals: TObjectList;
    GlobalCount: Integer;
    Templates: TObjectList;
    Rules: TObjectList;
    { mode name ('' the default) -> TXsltMode }
    Modes: TStringList;
    { template name -> TXsltTemplate }
    NamedTemplates: TStringList;
    { the named templates the package accepts from a package it uses
      with visibility public or final (xsl:accept): Clark name ->
      TXsltTemplate (of the used package's part); an initial template
      may be one of them }
    AcceptedTemplates: TStringList;
    { the modes the package accepts from a package it uses with a
      visibility other than hidden (XSLT 3.0 3.5.4): Clark name ->
      TXsltMode (of the used package's part, not owned); FindMode finds
      them after the package's own. InitialModes: those accepted as
      public or final and, with declared-modes="no", those a template
      rule of xsl:override names (eligible as initial modes, XSLT 3.0
      2.3.3) }
    AcceptedModes: TStringList;
    InitialModes: TStringList;
    { the stylesheet functions eligible as the initial function (XSLT
      3.0 2.3.5): those of the top-level package whose visibility is
      public or final, and those it accepts from a package it uses as
      public or final; Clark name, '#' and the arity -> TXsltTemplate }
    InitialFunctions: TStringList;
    { attribute set name (Clark) -> TList of its xsl:attribute-set
      declarations (TXsltTemplate each, owned by Templates) in order of
      import precedence, then declaration order; the list is owned }
    AttributeSets: TStringList;
    Expressions: TObjectList;
    { TXsltItemPattern }
    ItemPatterns: TObjectList;
    Output: TXPathOutputProperties;
    { the named output definitions (xsl:output with name): Clark name ->
      TXPathOutputProperties, owned }
    NamedOutputs: TStringList;
    { the functions of every static context (see the unit comment) }
    FunctionUris: TLandrixXmlUtf8Array;
    FunctionNames: TLandrixXmlUtf8Array;
    FunctionArities: array of Integer;
    FunctionFlags: array of TLandrixXmlXPathFunctionFlags;
    { the module a function belongs to (-1: all), and the modules' URIs }
    FunctionModules: array of Integer;
    { their parameters, for keyword arguments (nil without Xslt40), and
      the function whose visibility a form of a stylesheet function has
      (TXsltTemplate.MainFunction; else its own index) }
    FunctionParams: array of TLandrixXmlXPathUserParams;
    FunctionMain: array of Integer;
    ModuleUris: TLandrixXmlUtf8Array;
    { the stylesheet functions (xsl:function, a TXsltTemplate each, owned
      by Templates): function UserFunctionBase + I is UserFunctions[I] }
    UserFunctions: TList;
    UserFunctionBase: Integer;
    { key name (Clark) -> TXsltKey, owned }
    Keys: TStringList;
    { the accumulators of the package (XSLT 3.0 18.2; they belong to the
      package that declares them): name (Clark) -> TXsltAccumulator, the
      declaration of the highest import precedence; AccumulatorList holds
      every declaration (owned). HasAccumulators (the top-level one
      only): a package of the stylesheet declares an accumulator }
    Accumulators: TStringList;
    AccumulatorList: TObjectList;
    HasAccumulators: Boolean;
    { decimal format name ('' the default) -> TXPathDecimalFormat, owned }
    DecimalFormats: TStringList;
    { the name tests of xsl:strip-space and xsl:preserve-space: kind 0 a
      name (URI and local name), 1 "prefix:*" (URI), 2 "*", 3 "*:name"
      (local name); strip or
      preserve; import precedence and declaration order. HasStrip: there
      is an xsl:strip-space (else no source is changed). }
    SpaceKinds: array of Integer;
    SpaceUris: TLandrixXmlUtf8Array;
    SpaceLocals: TLandrixXmlUtf8Array;
    SpaceStrip: array of Boolean;
    SpacePrecedences: array of Integer;
    SpaceOrders: array of Integer;
    HasStrip: Boolean;
    { for each import precedence (a stylesheet level): the lowest
      precedence of the modules imported into it (xsl:apply-imports
      considers the rules from there to the precedence below its own) }
    ImportLow: array of Integer;
    { the mode of the transformation when no initial mode is given: the
      [xsl:]default-mode of the principal module's root element ('' the
      unnamed mode) }
    DefaultMode: TLandrixXmlUtf8;
    { xsl:global-context-item (XSLT 3.0): its use (ContextOptional also
      without one; ContextRequired: XTDE3086 without a source document;
      ContextAbsent: the global variables and the initial named template
      run with an absent focus), its required type (GlobalContextHasAs;
      XTTE0590 for a source document that does not match it) and its
      position }
    GlobalContextUse: Integer;
    GlobalContextHasAs: Boolean;
    GlobalContextType: TLandrixXmlXPathSequenceType;
    GlobalContextModule: TLandrixXmlUtf8;
    GlobalContextLine: Integer;
    GlobalContextColumn: Integer;
    { the principal module is an xsl:package (XSLT 3.0 3.5): an initial
      mode must be eligible (TXsltMode.Eligible) }
    IsPackage: Boolean;
    { XSLT 4.0: the character maps for character-map(), Clark name ->
      TXPathOutputProperties (owned) with the composed mappings }
    CharacterMaps: TXsltStringList;
    { XSLT 4.0: the named types of the package; the record types of all
      packages (the top-level one only; TXsltRecordDef, owned) }
    Types: TXsltTypes;
    Records: TObjectList;
    { Library packages (xsl:use-package): the compiled stylesheet is the
      top-level package and holds what all packages share (Globals,
      Templates, Rules, Expressions, the function table, ImportLow); each
      instance of a library package (one per package and override set,
      TCompiler.Instantiate) has a TXsltCompiled
      of its own in Parts (owned, PartIndex its index there, Root the
      top-level one) for the declarations local to it: modes, named
      templates, attribute sets, keys, decimal formats, output
      definitions, strip rules. The top-level one: Root is itself,
      PartIndex -1. }
    Root: TXsltCompiled;
    Parts: TObjectList;
    PartIndex: Integer;
    { the user functions of the function table the package's expressions
      see (by function index; empty: all) }
    FunctionVisible: array of Boolean;
    { by base index (the per-module functions): the index in Parts of
      the package instance the module belongs to (-1 the top-level one) }
    ModuleParts: array of Integer;
    { xsl:evaluate (XSLT 3.0 10.4). The top-level one only: the number
      of xsl:evaluate instructions of all packages, and the base index
      of the per-module functions the target expressions call (doc(),
      unparsed-text() ...: they resolve a relative URI against the
      static base URI of the calling expression, which the base-uri
      attribute gives at run time; -1 if the stylesheet has no
      xsl:evaluate). Per package: the stylesheet functions a target
      expression of the package may call, by function index (those whose
      visibility in the package is not private, XSLT 3.0 10.4.1; empty
      if the package has no xsl:evaluate) }
    EvaluateCount: Integer;
    EvaluateBlock: Integer;
    EvaluateFunctions: array of Boolean;
    constructor Create;
    destructor Destroy; override;
    { the lookup of each kind of named component, one routine per kind
      (by expanded name, Clark; nil or -1: none) }
    function FindMode(const Name: TLandrixXmlUtf8): TXsltMode;
    function FindGlobal(const Name: TLandrixXmlUtf8): TXsltGlobal;
    function FindNamedTemplate(const Name: TLandrixXmlUtf8): TXsltTemplate;
    { the declarations of the attribute set (see AttributeSets) }
    function FindAttributeSet(const Name: TLandrixXmlUtf8): TList;
    function FindKey(const Name: TLandrixXmlUtf8): TXsltKey;
    function FindAccumulator(const Name: TLandrixXmlUtf8): TXsltAccumulator;
    { '' the default decimal format }
    function FindDecimalFormat(const Name: TLandrixXmlUtf8): TXPathDecimalFormat;
    { a named output definition }
    function FindOutput(const Name: TLandrixXmlUtf8): TXPathOutputProperties;
    { the index in the function table of a function the stylesheet's
      expressions can call (not the internal global()); Arity -1: any }
    function FindFunction(const Uri, Local: TLandrixXmlUtf8; Arity: Integer): Integer;
  end;

{ Whether white space text children of an element with this name are
  stripped from a source document (xsl:strip-space and
  xsl:preserve-space: the test of the highest import precedence, then of
  the highest priority, a name before "prefix:*" before "*", then the last
  one; none: preserved). }
function XsltStripsSpace(C: TXsltCompiled; const NamespaceUri, LocalName: TLandrixXmlUtf8): Boolean;

{ The functions system-property(), function-available() and
  element-available() share (at run time and in use-when), also key(): the
  lexical QName or EQName in Arg (one string, white space around it
  allowed) as a URI and a
  local name, the prefix by the stylesheet's namespaces at the calling
  expression ('#ns:' keys of the static context), no prefix: DefaultUri,
  or the default namespace if DefaultUri is '#'; Code for a name that is
  none or has an unbound prefix. }
procedure XsltNameArgument(Evaluator: TLandrixXmlXPathEvaluator; const Arg: TLandrixXmlXPathSequence;
  const Code, FunctionName: string; const DefaultUri: TLandrixXmlUtf8; out Uri, Local: TLandrixXmlUtf8);
{ a value of a yes-or-no attribute (white space removed): yes, no and
  the XSLT 3.0 synonyms true, false, 1, 0 }
function XsltIsYesNo(const V: TLandrixXmlUtf8): Boolean;
{ The integers of an xsl:number start-at value (XSLT 3.0 12.1: integers,
  each with an optional minus sign, separated by white space, none
  around them). 0: Starts has them; 1: the value has another form; 2: an
  integer beyond 32 bits. }
function XsltParseStartAt(const Value: TLandrixXmlUtf8; out Starts: TLandrixXmlXPathIntArray): Integer;
{ Binds the empty prefix to the default namespace of the stylesheet element
  ('#ns:'), or to none: the namespace of an element that an XPath 4.0
  constructor makes, not xpath-default-namespace }
procedure BindEmptyPrefix(Context: TLandrixXmlXPathStaticContext);
{ the value of system-property() for a name; supports-dynamic-evaluation
  is AllowEvaluate (see XsltElementAvailable) }
function XsltSystemProperty(const Uri, Local: TLandrixXmlUtf8; AllowEvaluate, Xslt40: Boolean): TLandrixXmlUtf8;
{ whether the calling expression is the select of a static variable }
function XsltStaticCaller(Evaluator: TLandrixXmlXPathEvaluator): Boolean;
{ the second argument of function-available(): the arity, -1 for a
  negative one (any, as Saxon), MaxInt for one beyond Integer }
function XsltArityArgument(Evaluator: TLandrixXmlXPathEvaluator; const Arg: TLandrixXmlXPathSequence): Integer;
{ function-available(): an XPath function of the calling expression's
  profile or a function of the stylesheet's table (not the internal
  global()); in a static expression (the table is still empty, or
  XsltStaticCaller) the XSLT functions of this processor whose UseWhen
  is set, else an XPath function; Arity -1: any }
function XsltFunctionAvailable(Evaluator: TLandrixXmlXPathEvaluator; FC: TXsltCompiled;
  const Uri, Local: TLandrixXmlUtf8; Arity: Integer): Boolean;
{ type-available() (XSLT 3.0 24.1.4): whether the type of the name in Arg
  (a lexical QName with the namespaces of the calling expression, no
  prefix: no namespace; or an EQName) is a built-in type the XPath units
  know (those element(*, T) accepts, and xs:numeric). A string that is no
  EQName and a prefix that is not declared raise XTDE1428. Saxon
  difference: type-available-name }
function XsltTypeAvailable(Evaluator: TLandrixXmlXPathEvaluator; const Arg: TLandrixXmlXPathSequence;
  Xslt40: Boolean): Boolean;
{ available-system-properties() (XSLT 3.0 20.4.5): the names of the
  system properties in the XSLT namespace (prefix xsl) }
function XsltAvailableSystemProperties(Xslt40: Boolean): TLandrixXmlXPathSequence;
{ all of them for system-properties() of XPath 4.0 (HostProperties): names
  and values in turn, yes and no as xs:boolean }
function XsltSystemPropertyItems(AllowEvaluate: Boolean): TLandrixXmlXPathSequence;

{ Compiles the stylesheet whose principal module is Tree (BaseUri its
  URI) with the static parameters supplied (Clark names; kind 0 a string,
  2 an XPath expression); Xslt40: see TXsltCompiled. Raises
  ELandrixXmlXsltError. }
function XsltCompile(Tree: TLandrixXmlXPathTree; const BaseUri: TLandrixXmlUtf8;
  Resolver: TLandrixXmlXsltResolver; const StaticNames: TLandrixXmlUtf8Array;
  const StaticKinds: TLandrixXmlXPathIntArray; const StaticValues: TLandrixXmlUtf8Array;
  Packages: TLandrixXmlXsltPackageLibrary; Xslt40: Boolean): TObject;
{ The name and package version of the library package whose principal
  module is Tree (BaseUri its URI): the name and package-version
  attributes of its xsl:package element or their shadow attributes
  (Version '1' when absent). Raises ELandrixXmlXsltError: XTSE0150 if the
  document element is no xsl:package, XTSE0020 for a package-version that
  is no version (XSLT 3.0 3.5.1); ELandrixXmlError xecInvalidArgument
  without a name. }
procedure XsltPackageIdentity(Tree: TLandrixXmlXPathTree; const BaseUri: TLandrixXmlUtf8;
  out Name, Version: TLandrixXmlUtf8);
{ the order of two package versions (XSLT 3.0 3.5.1; both valid): -1, 0
  or 1. Trailing zero portions do not count (1 = 1.0 = 1.0.0), integers
  compare as numbers, a version with a name part comes before the same
  numbers without one (2.0-beta < 2.0), name parts compare by codepoints }
function XsltComparePackageVersions(const A, B: TLandrixXmlUtf8): Integer;
{ whether Value is a package version (XSLT 3.0 3.5.1; white space around
  it allowed) }
function XsltIsPackageVersion(const Value: TLandrixXmlUtf8): Boolean;
function XsltParameterCount(Compiled: TObject): Integer;
{ whether Name (Clark) is a static parameter of the stylesheet (the
  declaration in force) }
function XsltIsStaticParameter(Compiled: TObject; const Name: TLandrixXmlUtf8): Boolean;
function XsltParameterName(Compiled: TObject; Index: Integer): TLandrixXmlUtf8;
function XsltParameterRequired(Compiled: TObject; Index: Integer): Boolean;
{ a copy of the stylesheet's output properties, those of the implicit
  result (XhtmlAsXml); the caller frees it }
function XsltOutputProperties(Compiled: TObject): TXPathOutputProperties;
{ the Clark name of an expanded name }
function XsltClarkOf(const NamespaceUri, LocalName: TLandrixXmlUtf8): TLandrixXmlUtf8;

implementation

uses
  LandrixXmlReader,
  LandrixXmlConvert,
  LandrixXmlRegex,
  LandrixXmlCollation;

{$IFDEF FPC}
function TXsltStringList.DoCompareText(const S1, S2: string): PtrInt;
{$ELSE}
function TXsltStringList.CompareStrings(const S1, S2: string): Integer;
{$ENDIF}
begin
  Result := CompareStr(S1, S2);
end;

constructor TXsltKeyDecl.Create;
begin
  inherited Create;
  Body := TObjectList.Create;
end;

destructor TXsltKeyDecl.Destroy;
begin
  Body.Free;
  inherited Destroy;
end;

constructor TXsltKey.Create;
begin
  inherited Create;
  Decls := TObjectList.Create;
end;

constructor TXsltAccumulatorRule.Create;
begin
  inherited Create;
  Body := TObjectList.Create;
end;

destructor TXsltAccumulatorRule.Destroy;
begin
  Body.Free;
  inherited Destroy;
end;

constructor TXsltAccumulator.Create;
begin
  inherited Create;
  Rules := TObjectList.Create;
end;

destructor TXsltAccumulator.Destroy;
begin
  Rules.Free;
  inherited Destroy;
end;

destructor TXsltKey.Destroy;
begin
  Decls.Free;
  inherited Destroy;
end;

{ the priority of a name test kind as a rank: a name 0, "prefix:*" and
  "*:name" 1, "*" 2 }
function SpaceRank(Kind: Integer): Integer;
begin
  if Kind = 3 then
    Result := 1
  else
    Result := Kind;
end;

function XsltStripsSpace(C: TXsltCompiled; const NamespaceUri, LocalName: TLandrixXmlUtf8): Boolean;
var
  I, Best: Integer;
  Matches: Boolean;
begin
  Best := -1;
  for I := 0 to Integer(Length(C.SpaceKinds)) - 1 do
  begin
    case C.SpaceKinds[I] of
      0: Matches := (C.SpaceUris[I] = NamespaceUri) and (C.SpaceLocals[I] = LocalName);
      1: Matches := C.SpaceUris[I] = NamespaceUri;
      3: Matches := C.SpaceLocals[I] = LocalName;
    else
      Matches := True;
    end;
    if Matches and ((Best < 0) or (C.SpacePrecedences[I] > C.SpacePrecedences[Best]) or
      (C.SpacePrecedences[I] = C.SpacePrecedences[Best]) and
      ((SpaceRank(C.SpaceKinds[I]) < SpaceRank(C.SpaceKinds[Best])) or
      (SpaceRank(C.SpaceKinds[I]) = SpaceRank(C.SpaceKinds[Best])) and (C.SpaceOrders[I] > C.SpaceOrders[Best]))) then
      Best := I;
  end;
  Result := (Best >= 0) and C.SpaceStrip[Best];
end;

function XsltClarkOf(const NamespaceUri, LocalName: TLandrixXmlUtf8): TLandrixXmlUtf8;
begin
  if NamespaceUri = '' then
    Result := LocalName
  else
    Result := '{' + NamespaceUri + '}' + LocalName;
end;

{ --- capabilities ----------------------------------------------------------- }

{ What the processor claims about itself, in one place: the system
  properties, the XSLT version whose declarations are known, the XSLT
  functions of every stylesheet (the function table and
  function-available() in use-when); element-available() reads the
  element table below. }

type
  TXsltPropertyInfo = record
    Name: string;
    Value: string;
  end;

  TXsltFunctionInfo = record
    Name: string;
    Arity: Integer;
    Flags: TLandrixXmlXPathFunctionFlags;
    { function-available() answers True in use-when (while the function
      table is still empty; the functions a static expression cannot
      call, as Saxon answers: tests/data/xslt
      function-available-use-when) }
    UseWhen: Boolean;
  end;

const
  { system-property('xsl:version') ('4.0' with Xslt40) }
  XsltClaimedVersion = '3.0';
  { the XSLT version (as in XsltElements) up to which declarations are
    known: in forwards compatible processing a top-level XSLT element that
    is no known declaration is ignored; by TXsltCompiled.Xslt40 }
  XsltLanguageLevel: array[Boolean] of Integer = (30, 40);
  XsltDynamicEvaluation = 'supports-dynamic-evaluation';
  { the system properties in the XSLT namespace (any other: ''), those of
    XSLT 3.0 20.4.4. The XML Schema version is that of the types a
    stylesheet can use, with xs:dateTimeStamp and xs:error. }
  XsltSystemProperties: array[0..13] of TXsltPropertyInfo = (
    (Name: 'version'; Value: XsltClaimedVersion),
    (Name: 'vendor'; Value: 'Landrix Software'),
    (Name: 'vendor-url'; Value: 'https://github.com/landrix/LandrixXML-for-Pascal'),
    (Name: 'product-name'; Value: 'LandrixXML'),
    (Name: 'product-version'; Value: LandrixXmlVersion),
    (Name: 'is-schema-aware'; Value: 'no'),
    (Name: 'supports-serialization'; Value: 'yes'),
    (Name: 'supports-backwards-compatibility'; Value: 'yes'),
    (Name: 'supports-namespace-axis'; Value: 'yes'),
    (Name: 'supports-streaming'; Value: 'no'),
    { no with AllowEvaluate False: XsltSystemProperty }
    (Name: XsltDynamicEvaluation; Value: 'yes'),
    (Name: 'supports-higher-order-functions'; Value: 'yes'),
    (Name: 'xpath-version'; Value: '3.1'),
    (Name: 'xsd-version'; Value: '1.1'));
  { further ones of XSLT 4.0: optional features the library does not have }
  XsltMissingLibraries40: array[0..2] of string = ('supports-binary-library', 'supports-file-library',
    'supports-arithmetic-mode-decimal');
  { the XSLT functions of the fixed part of the function table, by index
    (XfnCurrent ...; index XfnGlobal is the internal global()) }
  XsltFixedFunctions: array[XfnCurrent..XfnFixedCount - 1] of TXsltFunctionInfo = (
    (Name: 'current'; Arity: 0; Flags: [xffVolatile, xffStable]; UseWhen: False),
    (Name: 'format-dateTime'; Arity: 2; Flags: []; UseWhen: True),
    (Name: 'format-dateTime'; Arity: 5; Flags: []; UseWhen: True),
    (Name: 'format-date'; Arity: 2; Flags: []; UseWhen: True),
    (Name: 'format-date'; Arity: 5; Flags: []; UseWhen: True),
    (Name: 'format-time'; Arity: 2; Flags: []; UseWhen: True),
    (Name: 'format-time'; Arity: 5; Flags: []; UseWhen: True),
    (Name: 'current-group'; Arity: 0; Flags: [xffVolatile]; UseWhen: False),
    (Name: 'current-grouping-key'; Arity: 0; Flags: [xffVolatile]; UseWhen: False),
    (Name: 'generate-id'; Arity: 0; Flags: [xffFocus]; UseWhen: True),
    (Name: 'generate-id'; Arity: 1; Flags: []; UseWhen: True),
    (Name: 'key'; Arity: 2; Flags: [xffFocus]; UseWhen: False),
    (Name: 'key'; Arity: 3; Flags: []; UseWhen: False),
    (Name: 'format-number'; Arity: 2; Flags: []; UseWhen: True),
    (Name: 'format-number'; Arity: 3; Flags: []; UseWhen: True),
    (Name: 'system-property'; Arity: 1; Flags: []; UseWhen: True),
    (Name: 'function-available'; Arity: 1; Flags: []; UseWhen: True),
    (Name: 'function-available'; Arity: 2; Flags: []; UseWhen: True),
    (Name: 'element-available'; Arity: 1; Flags: []; UseWhen: True),
    (Name: 'regex-group'; Arity: 1; Flags: [xffVolatile]; UseWhen: False),
    { every call makes new nodes: no value kept; no functions of a static
      expression (XSLT 3.0 9.7). Saxon difference: static-copy-of }
    (Name: 'copy-of'; Arity: 0; Flags: [xffFocus, xffVolatile]; UseWhen: False),
    (Name: 'copy-of'; Arity: 1; Flags: [xffVolatile]; UseWhen: False),
    (Name: 'snapshot'; Arity: 0; Flags: [xffFocus, xffVolatile]; UseWhen: False),
    (Name: 'snapshot'; Arity: 1; Flags: [xffVolatile]; UseWhen: False),
    (Name: 'current-output-uri'; Arity: 0; Flags: [xffVolatile]; UseWhen: False),
    (Name: 'available-system-properties'; Arity: 0; Flags: []; UseWhen: True),
    (Name: 'stream-available'; Arity: 1; Flags: []; UseWhen: False),
    (Name: 'type-available'; Arity: 1; Flags: []; UseWhen: True),
    (Name: 'unparsed-entity-uri'; Arity: 1; Flags: [xffFocus]; UseWhen: False),
    (Name: 'unparsed-entity-uri'; Arity: 2; Flags: []; UseWhen: False),
    (Name: 'unparsed-entity-public-id'; Arity: 1; Flags: [xffFocus]; UseWhen: False),
    (Name: 'unparsed-entity-public-id'; Arity: 2; Flags: []; UseWhen: False),
    (Name: 'accumulator-before'; Arity: 1; Flags: [xffFocus]; UseWhen: False),
    (Name: 'accumulator-after'; Arity: 1; Flags: [xffFocus]; UseWhen: False),
    (Name: 'current-merge-group'; Arity: 0; Flags: [xffVolatile]; UseWhen: False),
    (Name: 'current-merge-group'; Arity: 1; Flags: [xffVolatile]; UseWhen: False),
    (Name: 'current-merge-key'; Arity: 0; Flags: [xffVolatile]; UseWhen: False),
    (Name: 'node-set'; Arity: 1; Flags: []; UseWhen: True),
    (Name: 'node-set'; Arity: 1; Flags: []; UseWhen: True),
    (Name: 'apply-templates'; Arity: 1; Flags: [xffVolatile]; UseWhen: False),
    (Name: 'apply-templates'; Arity: 2; Flags: [xffVolatile]; UseWhen: False),
    (Name: 'map-for-key'; Arity: 1; Flags: [xffFocus]; UseWhen: False),
    (Name: 'map-for-key'; Arity: 2; Flags: [xffFocus]; UseWhen: False),
    (Name: 'regex-groups'; Arity: 0; Flags: [xffVolatile]; UseWhen: False),
    (Name: 'character-map'; Arity: 1; Flags: []; UseWhen: False),
    (Name: 'current-merge-key-array'; Arity: 0; Flags: [xffVolatile]; UseWhen: False));
  { the XSLT functions of the part per static base URI, by index (XfnDoc
    ...) }
  XsltModuleFunctions: array[0..XfnPerModule - 1] of TXsltFunctionInfo = (
    (Name: 'doc'; Arity: 1; Flags: []; UseWhen: True),
    (Name: 'doc-available'; Arity: 1; Flags: []; UseWhen: True),
    (Name: 'document'; Arity: 1; Flags: []; UseWhen: False),
    (Name: 'document'; Arity: 2; Flags: []; UseWhen: False),
    (Name: 'unparsed-text'; Arity: 1; Flags: []; UseWhen: True),
    (Name: 'unparsed-text'; Arity: 2; Flags: []; UseWhen: True),
    (Name: 'unparsed-text-available'; Arity: 1; Flags: []; UseWhen: True),
    (Name: 'unparsed-text-available'; Arity: 2; Flags: []; UseWhen: True),
    (Name: 'unparsed-text-lines'; Arity: 1; Flags: []; UseWhen: True),
    (Name: 'unparsed-text-lines'; Arity: 2; Flags: []; UseWhen: True),
    (Name: 'json-doc'; Arity: 1; Flags: []; UseWhen: True),
    { the options may hold a fallback function, which may give another
      value at every call: as the built-in json-doc, no value kept and no
      key index (a fallback that makes nodes is found anyway) }
    (Name: 'json-doc'; Arity: 2; Flags: [xffVolatile]; UseWhen: True));

{ the namespace of the fixed function I }
{ the namespace of the fixed function I; those of XSLT 4.0 have an internal
  one without it }
function XsltFixedFunctionUri(I: Integer; Xslt40: Boolean): TLandrixXmlUtf8;
begin
  if (I >= XfnApplyTemplates1) and not Xslt40 then
    Result := XsltInternalNamespace
  else if I = XfnExslNodeSet then
    Result := ExslCommonNamespace
  else if I = XfnMsxslNodeSet then
    Result := MsxslNamespace
  else
    Result := LandrixXmlXPathFunctionNamespace;
end;

{ --- the XSLT elements ------------------------------------------------------- }

type
  { what an XSLT element is: the document element of a stylesheet module, a
    declaration (a child of it), an instruction (in a sequence
    constructor); none of them: an element only allowed in a certain parent
    (xsl:when, xsl:sort, xsl:with-param, ...) }
  TXsltElementKind = (xekRoot, xekDeclaration, xekInstruction);
  TXsltElementKinds = set of TXsltElementKind;

  { the XSLT elements the compiler knows, in order of their local names
    (CompareStr, for the binary search in XsltElementOf) }
  TXsltElementId = (xelNone,
    xelAccept, xelAccumulator, xelAccumulatorRule, xelAnalyzeString, xelApplyImports, xelApplyTemplates, xelArray, xelArrayMember, xelAssert, xelAttribute,
    xelAttributeSet, xelBreak, xelCallTemplate, xelCatch, xelCharacterMap, xelChoose, xelComment,
    xelContextItem, xelCopy, xelCopyOf, xelDecimalFormat, xelDocument, xelElement, xelEvaluate, xelExpose, xelFallback,
    xelField, xelForEach, xelForEachGroup, xelFork, xelFunction, xelGlobalContextItem, xelIf, xelImport,
    xelImportSchema, xelInclude, xelItemType, xelIterate, xelKey, xelMap, xelMapEntry, xelMatchingSubstring, xelMerge, xelMergeAction,
    xelMergeKey, xelMergeSource, xelMessage,
    xelMode, xelNamespace, xelNamespaceAlias, xelNextIteration, xelNextMatch, xelNonMatchingSubstring,
    xelNote, xelNumber, xelOnCompletion, xelOnEmpty, xelOnNonEmpty, xelOtherwise, xelOutput, xelOutputCharacter,
    xelOverride, xelPackage, xelPackageLocation, xelParam, xelPerformSort, xelPreserveSpace, xelProcessingInstruction, xelRecord,
    xelRecordType, xelResultDocument, xelSelect, xelSequence,
    xelSort, xelSourceDocument, xelStripSpace, xelStylesheet, xelSwitch, xelTemplate, xelText, xelTransform, xelTry,
    xelUsePackage, xelValueOf, xelVariable, xelWhen, xelWherePopulated, xelWithParam);

  { one XSLT element: its local name and kind; the XSLT versions it
    belongs to (10, 20, 30, 40; Last 0: still in the newest); Implemented:
    compiled (else rejected as not supported), what element-available()
    answers; Attributes: the attributes without
    namespace it may have besides the standard ones, between spaces ('' if
    they are not checked by CheckStandard: xsl:output, xsl:result-document
    and most elements not implemented) }
  TXsltElementInfo = record
    Name: string;
    Kinds: TXsltElementKinds;
    Since: Integer;
    Last: Integer;
    Implemented: Boolean;
    Attributes: string;
  end;

const
  { The XSLT elements. The attribute lists follow XSLT 3.0 (as Saxon runs
    XSLT 2.0 stylesheets). }
  XsltElements: array[TXsltElementId] of TXsltElementInfo = (
    (Name: ''; Kinds: []; Since: 0; Last: 0; Implemented: False; Attributes: ''),
    (Name: 'accept'; Kinds: []; Since: 30; Last: 0; Implemented: True;
      Attributes: ' component names visibility '),
    (Name: 'accumulator'; Kinds: [xekDeclaration]; Since: 30; Last: 0; Implemented: True;
      Attributes: ' name initial-value as streamable '),
    (Name: 'accumulator-rule'; Kinds: []; Since: 30; Last: 0; Implemented: True;
      Attributes: ' match phase select '),
    (Name: 'analyze-string'; Kinds: [xekInstruction]; Since: 20; Last: 0; Implemented: True;
      Attributes: ' select regex flags '),
    (Name: 'apply-imports'; Kinds: [xekInstruction]; Since: 10; Last: 0; Implemented: True;
      Attributes: ' '),
    (Name: 'apply-templates'; Kinds: [xekInstruction]; Since: 10; Last: 0; Implemented: True;
      Attributes: ' select mode '),
    (Name: 'array'; Kinds: [xekInstruction]; Since: 40; Last: 0; Implemented: True;
      Attributes: ' for-each select '),
    (Name: 'array-member'; Kinds: [xekInstruction]; Since: 40; Last: 0; Implemented: True;
      Attributes: ' select '),
    (Name: 'assert'; Kinds: [xekInstruction]; Since: 30; Last: 0; Implemented: True;
      Attributes: ' test select error-code '),
    (Name: 'attribute'; Kinds: [xekInstruction]; Since: 10; Last: 0; Implemented: True;
      Attributes: ' name namespace select separator type validation '),
    (Name: 'attribute-set'; Kinds: [xekDeclaration]; Since: 10; Last: 0; Implemented: True;
      Attributes: ' name use-attribute-sets visibility streamable '),
    (Name: 'break'; Kinds: [xekInstruction]; Since: 30; Last: 0; Implemented: True;
      Attributes: ' select '),
    (Name: 'call-template'; Kinds: [xekInstruction]; Since: 10; Last: 0; Implemented: True;
      Attributes: ' name '),
    (Name: 'catch'; Kinds: []; Since: 30; Last: 0; Implemented: True;
      Attributes: ' select errors '),
    (Name: 'character-map'; Kinds: [xekDeclaration]; Since: 20; Last: 0; Implemented: True;
      Attributes: ' name use-character-maps '),
    (Name: 'choose'; Kinds: [xekInstruction]; Since: 10; Last: 0; Implemented: True;
      Attributes: ' '),
    (Name: 'comment'; Kinds: [xekInstruction]; Since: 10; Last: 0; Implemented: True;
      Attributes: ' select '),
    (Name: 'context-item'; Kinds: []; Since: 30; Last: 0; Implemented: True;
      Attributes: ' as use '),
    (Name: 'copy'; Kinds: [xekInstruction]; Since: 10; Last: 0; Implemented: True;
      Attributes: ' select copy-namespaces inherit-namespaces ' +
      'use-attribute-sets type validation '),
    (Name: 'copy-of'; Kinds: [xekInstruction]; Since: 10; Last: 0; Implemented: True;
      Attributes: ' select copy-accumulators copy-namespaces type validation '),
    (Name: 'decimal-format'; Kinds: [xekDeclaration]; Since: 10; Last: 0; Implemented: True;
      Attributes: ' name decimal-separator grouping-separator infinity minus-sign exponent-separator ' +
      'NaN percent per-mille zero-digit digit pattern-separator '),
    (Name: 'document'; Kinds: [xekInstruction]; Since: 20; Last: 0; Implemented: True;
      Attributes: ' validation type '),
    (Name: 'element'; Kinds: [xekInstruction]; Since: 10; Last: 0; Implemented: True;
      Attributes: ' name namespace inherit-namespaces ' +
      'use-attribute-sets type validation '),
    (Name: 'evaluate'; Kinds: [xekInstruction]; Since: 30; Last: 0; Implemented: True;
      Attributes: ' xpath as base-uri with-params context-item namespace-context schema-aware '),
    (Name: 'expose'; Kinds: [xekDeclaration]; Since: 30; Last: 0; Implemented: True;
      Attributes: ' component names visibility '),
    (Name: 'fallback'; Kinds: [xekInstruction]; Since: 10; Last: 0; Implemented: True;
      Attributes: ' '),
    (Name: 'field'; Kinds: []; Since: 40; Last: 0; Implemented: True;
      Attributes: ' name as fixed select '),
    (Name: 'for-each'; Kinds: [xekInstruction]; Since: 10; Last: 0; Implemented: True;
      Attributes: ' select '),
    (Name: 'for-each-group'; Kinds: [xekInstruction]; Since: 20; Last: 0; Implemented: True;
      Attributes: ' select group-by group-adjacent ' +
      'group-starting-with group-ending-with composite collation '),
    (Name: 'fork'; Kinds: [xekInstruction]; Since: 30; Last: 0; Implemented: True;
      Attributes: ' '),
    (Name: 'function'; Kinds: [xekDeclaration]; Since: 20; Last: 0; Implemented: True;
      Attributes: ' name as visibility streamability ' +
      'override-extension-function override new-each-time cache '),
    (Name: 'global-context-item'; Kinds: [xekDeclaration]; Since: 30; Last: 0; Implemented: True;
      Attributes: ' as use '),
    (Name: 'if'; Kinds: [xekInstruction]; Since: 10; Last: 0; Implemented: True;
      Attributes: ' test '),
    (Name: 'import'; Kinds: [xekDeclaration]; Since: 10; Last: 0; Implemented: True;
      Attributes: ' href '),
    (Name: 'import-schema'; Kinds: [xekDeclaration]; Since: 20; Last: 0; Implemented: False;
      Attributes: ' namespace schema-location '),
    (Name: 'include'; Kinds: [xekDeclaration]; Since: 10; Last: 0; Implemented: True;
      Attributes: ' href '),
    (Name: 'item-type'; Kinds: [xekDeclaration]; Since: 40; Last: 0; Implemented: True;
      Attributes: ' name as visibility '),
    (Name: 'iterate'; Kinds: [xekInstruction]; Since: 30; Last: 0; Implemented: True;
      Attributes: ' select '),
    (Name: 'key'; Kinds: [xekDeclaration]; Since: 10; Last: 0; Implemented: True;
      Attributes: ' name match use composite collation '),
    (Name: 'map'; Kinds: [xekInstruction]; Since: 30; Last: 0; Implemented: True;
      Attributes: ' '),
    (Name: 'map-entry'; Kinds: [xekInstruction]; Since: 30; Last: 0; Implemented: True;
      Attributes: ' key select '),
    (Name: 'matching-substring'; Kinds: []; Since: 20; Last: 0; Implemented: True;
      Attributes: ' '),
    (Name: 'merge'; Kinds: [xekInstruction]; Since: 30; Last: 0; Implemented: True;
      Attributes: ' '),
    (Name: 'merge-action'; Kinds: []; Since: 30; Last: 0; Implemented: True;
      Attributes: ' '),
    (Name: 'merge-key'; Kinds: []; Since: 30; Last: 0; Implemented: True;
      Attributes: ' select lang order collation case-order data-type '),
    (Name: 'merge-source'; Kinds: []; Since: 30; Last: 0; Implemented: True;
      Attributes: ' name for-each-item for-each-source select streamable use-accumulators sort-before-merge ' +
        'validation type '),
    (Name: 'message'; Kinds: [xekInstruction]; Since: 10; Last: 0; Implemented: True;
      Attributes: ' select terminate error-code '),
    (Name: 'mode'; Kinds: [xekDeclaration]; Since: 30; Last: 0; Implemented: True;
      Attributes: ' name streamable use-accumulators on-no-match ' +
      'on-multiple-match warning-on-no-match warning-on-multiple-match typed visibility '),
    (Name: 'namespace'; Kinds: [xekInstruction]; Since: 20; Last: 0; Implemented: True;
      Attributes: ' name select '),
    (Name: 'namespace-alias'; Kinds: [xekDeclaration]; Since: 10; Last: 0; Implemented: True;
      Attributes: ' stylesheet-prefix result-prefix '),
    (Name: 'next-iteration'; Kinds: [xekInstruction]; Since: 30; Last: 0; Implemented: True;
      Attributes: ' '),
    (Name: 'next-match'; Kinds: [xekInstruction]; Since: 20; Last: 0; Implemented: True;
      Attributes: ' '),
    (Name: 'non-matching-substring'; Kinds: []; Since: 20; Last: 0; Implemented: True;
      Attributes: ' '),
    (Name: 'note'; Kinds: []; Since: 40; Last: 0; Implemented: True;
      Attributes: ''),
    (Name: 'number'; Kinds: [xekInstruction]; Since: 10; Last: 0; Implemented: True;
      Attributes: ' value select level count from format ' +
      'lang letter-value ordinal start-at grouping-separator grouping-size '),
    (Name: 'on-completion'; Kinds: []; Since: 30; Last: 0; Implemented: True;
      Attributes: ' select '),
    (Name: 'on-empty'; Kinds: [xekInstruction]; Since: 30; Last: 0; Implemented: True;
      Attributes: ' select '),
    (Name: 'on-non-empty'; Kinds: [xekInstruction]; Since: 30; Last: 0; Implemented: True;
      Attributes: ' select '),
    (Name: 'otherwise'; Kinds: []; Since: 10; Last: 0; Implemented: True;
      Attributes: ' '),
    (Name: 'output'; Kinds: [xekDeclaration]; Since: 10; Last: 0; Implemented: True;
      Attributes: ''),
    (Name: 'output-character'; Kinds: []; Since: 20; Last: 0; Implemented: True;
      Attributes: ' character string '),
    (Name: 'override'; Kinds: []; Since: 30; Last: 0; Implemented: True;
      Attributes: ' '),
    (Name: 'package'; Kinds: [xekRoot]; Since: 30; Last: 0; Implemented: True;
      Attributes: ' id name package-version input-type-annotations declared-modes '),
    (Name: 'package-location'; Kinds: []; Since: 40; Last: 0; Implemented: True;
      Attributes: ' href path-in-archive archive-type is-priority format '),
    (Name: 'param'; Kinds: [xekDeclaration]; Since: 10; Last: 0; Implemented: True;
      Attributes: ' name select as required tunnel static '),
    (Name: 'perform-sort'; Kinds: [xekInstruction]; Since: 20; Last: 0; Implemented: True;
      Attributes: ' select '),
    (Name: 'preserve-space'; Kinds: [xekDeclaration]; Since: 10; Last: 0; Implemented: True;
      Attributes: ' elements '),
    (Name: 'processing-instruction'; Kinds: [xekInstruction]; Since: 10; Last: 0; Implemented: True;
      Attributes: ' name select '),
    (Name: 'record'; Kinds: [xekInstruction]; Since: 40; Last: 0; Implemented: True;
      Attributes: ' name select duplicates '),
    (Name: 'record-type'; Kinds: [xekDeclaration]; Since: 40; Last: 0; Implemented: True;
      Attributes: ' name extends constructor visibility where '),
    (Name: 'result-document'; Kinds: [xekInstruction]; Since: 20; Last: 0; Implemented: True;
      Attributes: ''),
    (Name: 'select'; Kinds: [xekInstruction]; Since: 40; Last: 0; Implemented: True;
      Attributes: ' as '),
    (Name: 'sequence'; Kinds: [xekInstruction]; Since: 20; Last: 0; Implemented: True;
      Attributes: ' select '),
    (Name: 'sort'; Kinds: []; Since: 10; Last: 0; Implemented: True;
      Attributes: ' select lang order collation stable case-order data-type '),
    (Name: 'source-document'; Kinds: [xekInstruction]; Since: 30; Last: 0; Implemented: True;
      Attributes: ' href streamable use-accumulators validation type '),
    (Name: 'strip-space'; Kinds: [xekDeclaration]; Since: 10; Last: 0; Implemented: True;
      Attributes: ' elements '),
    (Name: 'stylesheet'; Kinds: [xekRoot]; Since: 10; Last: 0; Implemented: True;
      Attributes: ' id input-type-annotations '),
    (Name: 'switch'; Kinds: [xekInstruction]; Since: 40; Last: 0; Implemented: True;
      Attributes: ' select '),
    (Name: 'template'; Kinds: [xekDeclaration]; Since: 10; Last: 0; Implemented: True;
      Attributes: ' match name priority mode as visibility '),
    (Name: 'text'; Kinds: [xekInstruction]; Since: 10; Last: 0; Implemented: True;
      Attributes: ' disable-output-escaping '),
    (Name: 'transform'; Kinds: [xekRoot]; Since: 10; Last: 0; Implemented: True;
      Attributes: ' id input-type-annotations '),
    (Name: 'try'; Kinds: [xekInstruction]; Since: 30; Last: 0; Implemented: True;
      Attributes: ' select rollback-output '),
    (Name: 'use-package'; Kinds: [xekDeclaration]; Since: 30; Last: 0; Implemented: True;
      Attributes: ' name package-version '),
    (Name: 'value-of'; Kinds: [xekInstruction]; Since: 10; Last: 0; Implemented: True;
      Attributes: ' select separator disable-output-escaping '),
    (Name: 'variable'; Kinds: [xekDeclaration, xekInstruction]; Since: 10; Last: 0; Implemented: True;
      Attributes: ' name select as static visibility '),
    (Name: 'when'; Kinds: []; Since: 10; Last: 0; Implemented: True;
      Attributes: ' test '),
    (Name: 'where-populated'; Kinds: [xekInstruction]; Since: 30; Last: 0; Implemented: True;
      Attributes: ' '),
    (Name: 'with-param'; Kinds: []; Since: 10; Last: 0; Implemented: True;
      Attributes: ' name select as tunnel '));

type
  TXsltAttributes40 = record
    Element: TXsltElementId;
    Attributes: string;
  end;

const
  { the attributes XSLT 4.0 adds to the elements of XSLT 3.0 }
  XsltAttributes40: array[0..19] of TXsltAttributes40 = (
    (Element: xelAccumulatorRule; Attributes: 'capture '),
    (Element: xelAnalyzeString; Attributes: 'compiled-regex '),
    (Element: xelApplyTemplates; Attributes: 'separator '),
    (Element: xelEvaluate; Attributes: 'trusted '),
    (Element: xelForEach; Attributes: 'separator '),
    (Element: xelForEachGroup; Attributes: 'split-when merge-when '),
    (Element: xelIf; Attributes: 'then else '),
    (Element: xelMap; Attributes: 'select duplicates '),
    (Element: xelMatchingSubstring; Attributes: 'select '),
    (Element: xelMode; Attributes: 'as copy-namespaces '),
    (Element: xelNonMatchingSubstring; Attributes: 'select '),
    (Element: xelOtherwise; Attributes: 'select '),
    (Element: xelPackage; Attributes: 'fixed-namespaces '),
    (Element: xelResultDocument; Attributes: 'select '),
    (Element: xelSequence; Attributes: 'as '),
    (Element: xelStylesheet; Attributes: 'fixed-namespaces main-module '),
    (Element: xelText; Attributes: 'select separator cdata '),
    (Element: xelTransform; Attributes: 'fixed-namespaces main-module '),
    (Element: xelValueOf; Attributes: 'cdata '),
    (Element: xelWhen; Attributes: 'select '));

{ the element of the table with this local name (xelNone if none; one of
  XSLT 4.0 only with Xslt40) }
function XsltElementOf(const Local: TLandrixXmlUtf8; Xslt40: Boolean): TXsltElementId;
var
  Lo, Hi, Mid, C: Integer;
  S: string;
begin
  Result := xelNone;
  S := LandrixXmlUtf8ToString(Local);
  Lo := Ord(Succ(xelNone));
  Hi := Ord(High(TXsltElementId));
  while Lo <= Hi do
  begin
    Mid := (Lo + Hi) div 2;
    C := CompareStr(S, XsltElements[TXsltElementId(Mid)].Name);
    if C = 0 then
    begin
      if Xslt40 or (XsltElements[TXsltElementId(Mid)].Since < 40) then
        Result := TXsltElementId(Mid);
      Exit;
    end;
    if C < 0 then
      Hi := Mid - 1
    else
      Lo := Mid + 1;
  end;
end;

function XsltElementTableError: string;
var
  E, Prev: TXsltElementId;
begin
  Result := '';
  Prev := xelNone;
  for E := Succ(xelNone) to High(TXsltElementId) do
  begin
    { Prev, not Pred(E): Delphi 13 Win64 with range checks warns W1072 }
    if (Prev <> xelNone) and (CompareStr(XsltElements[Prev].Name, XsltElements[E].Name) >= 0) then
      Result := Result + XsltElements[E].Name + ' is out of order; ';
    if XsltElementOf(LandrixXmlStringToUtf8(XsltElements[E].Name), True) <> E then
      Result := Result + XsltElements[E].Name + ' is not found; ';
    Prev := E;
  end;
end;

function XsltElementAvailable(const Local: TLandrixXmlUtf8; AllowEvaluate, Xslt40: Boolean): Boolean;
var
  Elem: TXsltElementId;
begin
  Elem := XsltElementOf(Local, Xslt40);
  Result := XsltElements[Elem].Implemented and ((Elem <> xelEvaluate) or AllowEvaluate);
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

{ the namespace URI and the local name of an expanded name (XsltClarkOf) }
procedure SplitClark(const Clark: TLandrixXmlUtf8; out Uri, Local: TLandrixXmlUtf8);
var
  I: Integer;
begin
  I := 0;
  if Copy(Clark, 1, 1) = '{' then
    I := Pos8('}', Clark);
  Uri := Copy(Clark, 2, I - 2);
  Local := Copy(Clark, I + 1, Length(Clark) - I);
end;

{ --- the compiled form ------------------------------------------------------ }

function TXsltAvt.IsLiteral: Boolean;
var
  I: Integer;
begin
  Result := False;
  for I := 0 to Integer(Length(Exprs)) - 1 do
    if Exprs[I] <> nil then
      Exit;
  Result := True;
end;

constructor TXsltWithParam.Create;
begin
  inherited Create;
  Body := TObjectList.Create;
end;

destructor TXsltWithParam.Destroy;
begin
  Body.Free;
  inherited Destroy;
end;

constructor TXsltInstr.Create(AKind: TXsltInstrKind);
begin
  inherited Create;
  Kind := AKind;
  Body := TObjectList.Create;
  Attributes := TObjectList.Create;
  Params := TObjectList.Create;
  Branches := TObjectList.Create;
  Slot := -1;
end;

destructor TXsltInstr.Destroy;
begin
  Completion.Free;
  MapProps.Free;
  Sets.Free;
  UseSets.Free;
  NonMatching.Free;
  MergeSources.Free;
  Evaluate.Free;
  SortKeys.Free;
  Branches.Free;
  Params.Free;
  Attributes.Free;
  Body.Free;
  inherited Destroy;
end;

constructor TXsltSortKey.Create;
begin
  inherited Create;
  Body := TObjectList.Create;
end;

destructor TXsltSortKey.Destroy;
begin
  Where.Free;
  Body.Free;
  inherited Destroy;
end;

constructor TXsltMergeSource.Create;
begin
  inherited Create;
  Keys := TObjectList.Create;
  Sets := TList.Create;
end;

destructor TXsltMergeSource.Destroy;
begin
  Where.Free;
  Sets.Free;
  Keys.Free;
  inherited Destroy;
end;

constructor TXsltItemPattern.Create;
begin
  inherited Create;
  Sequences := TObjectList.Create;
end;

destructor TXsltItemPattern.Destroy;
begin
  Sequences.Free;
  inherited Destroy;
end;

constructor TXsltTemplate.Create;
begin
  inherited Create;
  Params := TObjectList.Create;
  Body := TObjectList.Create;
  IsPublic := True;
end;

destructor TXsltTemplate.Destroy;
begin
  Body.Free;
  Params.Free;
  inherited Destroy;
end;

constructor TXsltMode.Create;
begin
  inherited Create;
  Named := TXsltStringList.Create;
  Named.CaseSensitive := True;
  Named.Sorted := True;
  Named.Duplicates := dupError;
  Others := TList.Create;
  Accumulators := TList.Create;
end;

destructor TXsltMode.Destroy;
var
  I: Integer;
begin
  for I := 0 to Integer(Named.Count) - 1 do
    Named.Objects[I].Free;
  Named.Free;
  Others.Free;
  Accumulators.Free;
  inherited Destroy;
end;

constructor TXsltTypes.Create;
begin
  inherited Create;
  FNames := TXsltStringList.Create;
  FNames.CaseSensitive := True;
  FNames.Sorted := True;
end;

destructor TXsltTypes.Destroy;
var
  I: Integer;
begin
  for I := 0 to Integer(FNames.Count) - 1 do
    FNames.Objects[I].Free;
  FNames.Free;
  inherited Destroy;
end;

function TXsltTypes.GetCount: Integer;
begin
  Result := Integer(FNames.Count);
end;

function TXsltTypes.GetItem(I: Integer): TXsltNamedType;
begin
  Result := TXsltNamedType(FNames.Objects[I]);
end;

function TXsltTypes.Add(const Clark: TLandrixXmlUtf8): TXsltNamedType;
begin
  Result := TXsltNamedType.Create;
  Result.Clark := Clark;
  FNames.AddObject(LandrixXmlUtf8ToKey(Clark), Result);
end;

function TXsltTypes.Find(const Clark: TLandrixXmlUtf8): TXsltNamedType;
var
  I: Integer;
begin
  Result := nil;
  if FNames.Find(LandrixXmlUtf8ToKey(Clark), I) then
    Result := TXsltNamedType(FNames.Objects[I]);
end;

function TXsltTypes.FindType(const NamespaceUri, LocalName: TLandrixXmlUtf8;
  out T: TLandrixXmlXPathSequenceType): Boolean;
var
  N: TXsltNamedType;
begin
  N := Find(XsltClarkOf(NamespaceUri, LocalName));
  Result := N <> nil;
  if not Result then
    Exit;
  if N.State <> 2 then
    OnResolve(N);
  T := N.Resolved;
end;

constructor TXsltGlobal.Create;
begin
  inherited Create;
  Body := TObjectList.Create;
  StaticKind := -1;
end;

destructor TXsltGlobal.Destroy;
begin
  Body.Free;
  inherited Destroy;
end;

constructor TXsltCompiled.Create;
begin
  inherited Create;
  Globals := TObjectList.Create;
  Templates := TObjectList.Create;
  Rules := TObjectList.Create;
  Modes := TXsltStringList.Create;
  Modes.CaseSensitive := True;
  Modes.Sorted := True;
  NamedTemplates := TXsltStringList.Create;
  NamedTemplates.CaseSensitive := True;
  NamedTemplates.Sorted := True;
  AcceptedTemplates := TXsltStringList.Create;
  AcceptedTemplates.CaseSensitive := True;
  AcceptedTemplates.Sorted := True;
  InitialFunctions := TXsltStringList.Create;
  InitialFunctions.CaseSensitive := True;
  InitialFunctions.Sorted := True;
  AcceptedModes := TXsltStringList.Create;
  AcceptedModes.CaseSensitive := True;
  AcceptedModes.Sorted := True;
  InitialModes := TXsltStringList.Create;
  InitialModes.CaseSensitive := True;
  InitialModes.Sorted := True;
  AttributeSets := TXsltStringList.Create;
  AttributeSets.CaseSensitive := True;
  AttributeSets.Sorted := True;
  Expressions := TObjectList.Create;
  ItemPatterns := TObjectList.Create;
  Types := TXsltTypes.Create;
  Records := TObjectList.Create;
  Output := TXPathOutputProperties.Create;
  NamedOutputs := TXsltStringList.Create;
  NamedOutputs.CaseSensitive := True;
  NamedOutputs.Sorted := True;
  UserFunctions := TList.Create;
  EvaluateBlock := -1;
  Keys := TXsltStringList.Create;
  Keys.CaseSensitive := True;
  Accumulators := TXsltStringList.Create;
  Accumulators.CaseSensitive := True;
  AccumulatorList := TObjectList.Create;
  DecimalFormats := TXsltStringList.Create;
  DecimalFormats.CaseSensitive := True;
  DecimalFormats.AddObject('', TXPathDecimalFormat.Create);
  CharacterMaps := TXsltStringList.Create;
  CharacterMaps.CaseSensitive := True;
  Root := Self;
  Parts := TObjectList.Create;
  PartIndex := -1;
end;

destructor TXsltCompiled.Destroy;
var
  I: Integer;
begin
  for I := 0 to Integer(Modes.Count) - 1 do
    Modes.Objects[I].Free;
  Modes.Free;
  NamedTemplates.Free;
  AcceptedTemplates.Free;
  InitialFunctions.Free;
  AcceptedModes.Free;
  InitialModes.Free;
  for I := 0 to Integer(AttributeSets.Count) - 1 do
    AttributeSets.Objects[I].Free;
  AttributeSets.Free;
  Rules.Free;
  Templates.Free;
  Globals.Free;
  Output.Free;
  for I := 0 to Integer(NamedOutputs.Count) - 1 do
    NamedOutputs.Objects[I].Free;
  NamedOutputs.Free;
  Expressions.Free;
  ItemPatterns.Free;
  UserFunctions.Free;
  for I := 0 to Integer(Keys.Count) - 1 do
    Keys.Objects[I].Free;
  Keys.Free;
  Accumulators.Free;
  AccumulatorList.Free;
  for I := 0 to Integer(DecimalFormats.Count) - 1 do
    DecimalFormats.Objects[I].Free;
  DecimalFormats.Free;
  for I := 0 to Integer(CharacterMaps.Count) - 1 do
    CharacterMaps.Objects[I].Free;
  CharacterMaps.Free;
  Parts.Free;
  Types.Free;
  Records.Free;
  inherited Destroy;
end;

function TXsltCompiled.FindMode(const Name: TLandrixXmlUtf8): TXsltMode;
var
  I: Integer;
begin
  Result := nil;
  if Modes.Find(LandrixXmlUtf8ToKey(Name), I) then
    Result := TXsltMode(Modes.Objects[I])
  else if AcceptedModes.Find(LandrixXmlUtf8ToKey(Name), I) then
    Result := TXsltMode(AcceptedModes.Objects[I]);
end;

function TXsltCompiled.FindGlobal(const Name: TLandrixXmlUtf8): TXsltGlobal;
var
  I: Integer;
  Own: TObject;
begin
  { the globals of this package (all are in the top-level one's list) }
  Own := Self;
  if Root = Self then
    Own := nil;
  for I := 0 to Integer(Root.Globals.Count) - 1 do
    if (TXsltGlobal(Root.Globals[I]).Name = Name) and not TXsltGlobal(Root.Globals[I]).Shadowed and
      (TXsltGlobal(Root.Globals[I]).Part = Own) then
    begin
      Result := TXsltGlobal(Root.Globals[I]);
      Exit;
    end;
  Result := nil;
end;

function TXsltCompiled.FindNamedTemplate(const Name: TLandrixXmlUtf8): TXsltTemplate;
var
  I: Integer;
begin
  Result := nil;
  if NamedTemplates.Find(LandrixXmlUtf8ToKey(Name), I) then
    Result := TXsltTemplate(NamedTemplates.Objects[I]);
end;

function TXsltCompiled.FindAttributeSet(const Name: TLandrixXmlUtf8): TList;
var
  I: Integer;
begin
  Result := nil;
  if AttributeSets.Find(LandrixXmlUtf8ToKey(Name), I) then
    Result := TList(AttributeSets.Objects[I]);
end;

function TXsltCompiled.FindKey(const Name: TLandrixXmlUtf8): TXsltKey;
var
  I: Integer;
begin
  Result := nil;
  I := Keys.IndexOf(LandrixXmlUtf8ToKey(Name));
  if I >= 0 then
    Result := TXsltKey(Keys.Objects[I]);
end;

function TXsltCompiled.FindAccumulator(const Name: TLandrixXmlUtf8): TXsltAccumulator;
var
  I: Integer;
begin
  Result := nil;
  I := Accumulators.IndexOf(LandrixXmlUtf8ToKey(Name));
  if I >= 0 then
    Result := TXsltAccumulator(Accumulators.Objects[I]);
end;

function TXsltCompiled.FindDecimalFormat(const Name: TLandrixXmlUtf8): TXPathDecimalFormat;
var
  I: Integer;
begin
  Result := nil;
  I := DecimalFormats.IndexOf(LandrixXmlUtf8ToKey(Name));
  if I >= 0 then
    Result := TXPathDecimalFormat(DecimalFormats.Objects[I]);
end;

function TXsltCompiled.FindOutput(const Name: TLandrixXmlUtf8): TXPathOutputProperties;
var
  I: Integer;
begin
  Result := nil;
  if NamedOutputs.Find(LandrixXmlUtf8ToKey(Name), I) then
    Result := TXPathOutputProperties(NamedOutputs.Objects[I]);
end;

function TXsltCompiled.FindFunction(const Uri, Local: TLandrixXmlUtf8; Arity: Integer): Integer;
var
  I: Integer;
begin
  for I := 0 to Integer(Length(Root.FunctionNames)) - 1 do
    if (Root.FunctionNames[I] = Local) and (Root.FunctionUris[I] = Uri) and
      ((Arity < 0) or (Root.FunctionArities[I] = Arity)) and (I <> XfnGlobal) and
      ((Length(FunctionVisible) = 0) or FunctionVisible[Root.FunctionMain[I]]) then
    begin
      Result := I;
      Exit;
    end;
  Result := -1;
end;

{ whether the global I is a parameter a transformer can be asked to set:
  not shadowed, no static parameter of a library package or one the using
  package gives a value, and the
  first parameter of its name (library packages may declare it too) }
function SettableParameter(G: TXsltGlobal): Boolean;
begin
  Result := G.IsParam and not G.Shadowed and not G.IsGiven and not ((G.Part <> nil) and G.IsStatic);
end;

function ListedParameter(C: TXsltCompiled; I: Integer): Boolean;
var
  G: TXsltGlobal;
  J: Integer;
begin
  G := TXsltGlobal(C.Globals[I]);
  Result := SettableParameter(G);
  if not Result then
    Exit;
  for J := 0 to I - 1 do
    if SettableParameter(TXsltGlobal(C.Globals[J])) and (TXsltGlobal(C.Globals[J]).Name = G.Name) then
    begin
      Result := False;
      Exit;
    end;
end;

function XsltParameterCount(Compiled: TObject): Integer;
var
  I: Integer;
  C: TXsltCompiled;
begin
  C := TXsltCompiled(Compiled);
  Result := 0;
  for I := 0 to Integer(C.Globals.Count) - 1 do
    if ListedParameter(C, I) then
      Inc(Result);
end;

function ParameterAt(Compiled: TObject; Index: Integer): TXsltGlobal;
var
  I: Integer;
  C: TXsltCompiled;
begin
  C := TXsltCompiled(Compiled);
  { nil: no stylesheet is loaded }
  if C <> nil then
  for I := 0 to Integer(C.Globals.Count) - 1 do
    if ListedParameter(C, I) then
    begin
      if Index = 0 then
      begin
        Result := TXsltGlobal(C.Globals[I]);
        Exit;
      end;
      Dec(Index);
    end;
  raise ELandrixXmlError.CreateCode(xecInvalidArgument, 'XSLT: no parameter with this index');
end;

function XsltIsStaticParameter(Compiled: TObject; const Name: TLandrixXmlUtf8): Boolean;
var
  G: TXsltGlobal;
begin
  G := TXsltCompiled(Compiled).FindGlobal(Name);
  Result := (G <> nil) and G.IsParam and G.IsStatic;
end;

function XsltParameterName(Compiled: TObject; Index: Integer): TLandrixXmlUtf8;
begin
  Result := ParameterAt(Compiled, Index).Name;
end;

{ required if any parameter of the name (in any package) is }
function XsltParameterRequired(Compiled: TObject; Index: Integer): Boolean;

  { required="yes", or implicitly mandatory: no default and a type that
    does not take the empty sequence (XSLT 3.0 9.2.2) }
  function NeedsValue(G: TXsltGlobal): Boolean;
  begin
    Result := not G.Overridden and not G.IsGiven and (G.Required or
      (G.Select = nil) and (G.Call = nil) and G.HasAs and (G.AsType.Kind <> xtkEmpty) and
      (G.AsType.Occurrence in [xocOne, xocOneOrMore]));
  end;

var
  G: TXsltGlobal;
  C: TXsltCompiled;
  I: Integer;
begin
  G := ParameterAt(Compiled, Index);
  Result := NeedsValue(G);
  C := TXsltCompiled(Compiled);
  for I := 0 to Integer(C.Globals.Count) - 1 do
    if (TXsltGlobal(C.Globals[I]).Name = G.Name) and TXsltGlobal(C.Globals[I]).IsParam and
      not TXsltGlobal(C.Globals[I]).Shadowed and not TXsltGlobal(C.Globals[I]).IsStatic and
      NeedsValue(TXsltGlobal(C.Globals[I])) then
      Result := True;
end;

function XsltOutputProperties(Compiled: TObject): TXPathOutputProperties;
begin
  Result := TXsltCompiled(Compiled).Output.Clone;
  Result.XhtmlAsXml := TXsltCompiled(Compiled).Output.XhtmlAsXml;
end;

{ --- compiler ---------------------------------------------------------------- }

type
  TModule = class
  public
    Tree: TLandrixXmlXPathTree;
    Uri: TLandrixXmlUtf8;
    Owned: Boolean;
    { its number (the functions doc(), document() of the module) }
    Index: Integer;
    { the modules its xsl:include elements read, by element }
    IncludeElements: array of Integer;
    IncludeModules: array of TModule;
    { the positions of the nodes in the module's text when Tree is the copy
      use-when made (empty otherwise) }
    Lines: array of Integer;
    Columns: array of Integer;
    { a simplified stylesheet module: a literal result element with
      xsl:version, a template rule for "/" }
    Simplified: Boolean;
    { TXsltCompiled.Xslt40 }
    Xslt40: Boolean;
    { the modules its top-level xsl:include and xsl:import elements read
      when use-when and the shadow attributes were evaluated (in
      stylesheet tree order), by element }
    LoadedElements: array of Integer;
    LoadedModules: array of TModule;
    { while use-when and the shadow attributes are evaluated: the values
      of the shadow attributes so far (XSLT 3.0 3.13.2), by element and
      the name of the attribute they stand for (Attr reads them first) }
    ShadowElements: array of Integer;
    ShadowNames: TLandrixXmlUtf8Array;
    ShadowValues: TLandrixXmlUtf8Array;
    { fixed-namespaces (XSLT 4.0 3.6.1): its bindings in place of the
      namespaces in scope, but for the default one }
    HasFixed: Boolean;
    FixedPrefixes: TLandrixXmlUtf8Array;
    FixedUris: TLandrixXmlUtf8Array;
    { XSLT 4.0: the named types of its package (not owned) }
    Types: TXsltTypes;
    { XSLT 4.0: for each top-level xsl:use-package, in document order, the
      static variables declared before it (TStringList as
      TCompiler.FStaticInForce; nil if there is none) }
    UseStatics: TObjectList;
    destructor Destroy; override;
    { the applicable static namespaces of E (XSLT 4.0 3.1): the URI of a
      prefix, and the prefixes }
    function LookupNamespace(E: Integer; const Prefix: TLandrixXmlUtf8; out Uri: TLandrixXmlUtf8): Boolean;
    function InScopePrefixes(E: Integer): TLandrixXmlUtf8Array;
    procedure BindFixed(const Prefix, Uri: TLandrixXmlUtf8);
    function IncludedAt(E: Integer): TModule;
    function LoadedAt(E: Integer): TModule;
    { the index of the shadow value of attribute Local of E, -1 if none }
    function ShadowAt(E: Integer; const Local: TLandrixXmlUtf8): Integer;
    function LineOf(E: Integer): Integer;
    function ColumnOf(E: Integer): Integer;
  end;

  { a top-level declaration found in pass 1 }
  TDecl = class
  public
    Module: TModule;
    Element: Integer;
    Precedence: Integer;
    Order: Integer;
    { the literal result element of a simplified stylesheet module }
    Simplified: Boolean;
    { a declaration in an xsl:override: the xsl:use-package (nil for the
      others) }
    InOverride: TDecl;
    { a template rule in an enclosing mode (XSLT 4.0 6.8.5): the xsl:mode }
    InMode: TDecl;
    { a stylesheet function another one of a higher import precedence
      replaces (XSLT 4.0 10.3.4.1; without Xslt40 found by its key) }
    Eclipsed: Boolean;
    { the constructor function of this record type (DeclareConstructor) }
    RecordType: TXsltNamedType;
  end;

  { an output property set by xsl:output (Key: the Clark name of the
    output definition, a space and the attribute): the declaration of the
    highest import precedence so far, its value, and another one of the
    same precedence with a different value (XTSE1560 unless a higher one
    follows) }
  TOutputSeen = class
  public
    Key: TLandrixXmlUtf8;
    Decl: TDecl;
    Value: TLandrixXmlUtf8;
    Conflict: TDecl;
  end;

  { an xsl:character-map: its maps (use-character-maps, Clark names) and
    its characters with their strings }
  TCharMap = class
  public
    Module: TModule;
    Element: Integer;
    Precedence: Integer;
    { another map of the name and precedence (XTSE1580 unless one of a
      higher precedence replaces both) }
    Duplicate: Boolean;
    UseNames: TLandrixXmlUtf8Array;
    Chars: TXPathCardinalArray;
    Strings: TLandrixXmlUtf8Array;
  end;

  { an xsl:namespace-alias: the result namespace (prefix and URI) for
    the namespace of the stylesheet that the key names }
  TNamespaceAlias = class
  public
    Prefix: TLandrixXmlUtf8;
    Uri: TLandrixXmlUtf8;
    Precedence: Integer;
    { another alias of the precedence with another result (XTSE0810 unless
      one of a higher precedence replaces both) }
    Conflict: Boolean;
    Module: TModule;
    Element: Integer;
  end;

  { a use-character-maps (of xsl:output or xsl:result-document): the
    output properties that get the maps, composed by Finish (nil: the
    names of a replaced xsl:character-map, only checked) }
  TMapRef = class
  public
    Props: TXPathOutputProperties;
    Module: TModule;
    Element: Integer;
    Names: TLandrixXmlUtf8Array;
  end;

  { the variables visible at a point of a template or function body }
  TScope = class
  public
    Names: TLandrixXmlUtf8Array;
    Clarks: TLandrixXmlUtf8Array;
    Slots: array of Integer;
    { the entry before of the same name, -1 for none }
    Previous: array of Integer;
    Count: Integer;
    NextSlot: Integer;
    MaxSlot: Integer;
    procedure Add(const Lexical, Clark: TLandrixXmlUtf8; Slot: Integer);
  end;

  { a static variable or parameter (XSLT 3.0 9.6) met in stylesheet tree
    order: its value at load time, the stylesheet level it belongs to
    (see TCompiler.FLevelOpen) and whether its value was supplied }
  TStaticVar = class
  public
    Name: TLandrixXmlUtf8;
    IsParam: Boolean;
    Supplied: Boolean;
    Level: Integer;
    Value: TLandrixXmlXPathSequence;
  end;

  { a reference to a mode in a package (a mode attribute of xsl:template
    or xsl:apply-templates, also a defaulted one, or an [xsl:]default-mode
    attribute): XTSE3085 unless an xsl:mode declares the mode (with
    declared-modes="yes") }
  TModeRef = class
  public
    Module: TModule;
    Element: Integer;
    Name: TLandrixXmlUtf8;
  end;

  { a named component of the top-level package (XSLT 3.0 3.5.3): kind T
    a named template, F a function, V a global variable, P a global
    parameter, A an attribute set, M a mode; its expanded name (and
    arity), its declaration (nil for a mode), the value of its visibility
    attribute ('' none) and its visibility as xsl:expose and the defaults
    make it (with the xsl:expose that gave it, nil if none; Defaulted when
    neither an attribute nor an xsl:expose gave it). A component accepted
    from a used package (TCompiler.FAccepted) has no declaration; Target
    is what it is (TXsltTemplate of a named template or function, TList
    of the declarations of an attribute set, TXsltGlobal, TXsltMode), nil
    for one of the package's own (found by name in its compiler) }
  TPackageComponent = class
  public
    Kind: TLandrixXmlUtf8;
    Uri: TLandrixXmlUtf8;
    Local: TLandrixXmlUtf8;
    Arity: Integer;
    Decl: TDecl;
    Mode: TXsltMode;
    Declared: TLandrixXmlUtf8;
    Explicit: TLandrixXmlUtf8;
    ExplicitBy: TDecl;
    Visibility: TLandrixXmlUtf8;
    VisibilityBy: TDecl;
    Defaulted: Boolean;
    { a declaration with a higher import precedence replaces it }
    Replaced: Boolean;
    Target: TObject;
    { an accepted component: the declaration in the package that has it
      (nil for a mode) }
    OrigDecl: TDecl;
  end;

  { one token of the names attribute of an xsl:expose or xsl:accept: the kinds of
    component it applies to (letters as in TPackageComponent), the name
    test (0 an expanded name, 1 "prefix:*" or an EQName URI and "*", 2 "*", 3
    "*:local"), the arity of a function (-1 none), the visibility it
    gives, and whether a component matched it (XTSE3020 if a name does
    not) }
  TExposeToken = class
  public
    Decl: TDecl;
    Kinds: TLandrixXmlUtf8;
    Test: Integer;
    Uri: TLandrixXmlUtf8;
    Local: TLandrixXmlUtf8;
    Arity: Integer;
    Text: TLandrixXmlUtf8;
    Visibility: TLandrixXmlUtf8;
    Matched: Boolean;
  end;

  { a named template, function, global variable or parameter or
    attribute set in an xsl:override (XSLT 3.0 3.5.3.3): its kind (T, F, V
    also for a parameter, A), expanded name, arity (functions; else -1),
    declaration, the compiler of the package that declares it (Provider)
    and the index of its xsl:use-package there. Set by the package
    instance it overrides a component of (Link): Matched, the component
    (Original: the TXsltTemplate of a function or of an accepted named
    template, the TList of an accepted attribute set, the TXsltGlobal;
    OriginalOwner: the compiler that has the instance's own named
    template or attribute set of the name), its declaration, the
    accepted component (nil for one of the instance's own) and whether
    it is abstract. OriginalName: the name xsl:original gets in
    xsl:call-template and use-attribute-sets of the provider. }
  TOverride = class
  public
    Kind: TLandrixXmlUtf8;
    Clark: TLandrixXmlUtf8;
    Arity: Integer;
    Decl: TDecl;
    Provider: TObject;
    UseIndex: Integer;
    Matched: Boolean;
    Original: TObject;
    OriginalOwner: TObject;
    OriginalDecl: TDecl;
    OriginalAccepted: TPackageComponent;
    OriginalAbstract: Boolean;
    OriginalName: TLandrixXmlUtf8;
  end;

  { an xsl:with-param of an xsl:use-package (XSLT 4.0 3.4.4): the
    parameter's Clark name, the element (owned), the package that uses the
    other one (TCompiler), and the local (in XsltInternalNamespace) and the
    Clark name of the global variable that has the value }
  TGivenParam = class
  public
    Name: TLandrixXmlUtf8;
    Decl: TDecl;
    User: TObject;
    LocalName: TLandrixXmlUtf8;
    GlobalName: TLandrixXmlUtf8;
    { TModule.UseStatics of the xsl:use-package }
    Statics: TStringList;
    { it is the value of a static parameter }
    IsStatic: Boolean;
    constructor Create;
    destructor Destroy; override;
  end;

  TCompiler = class
  private
    { XSLT 4.0 (TXsltCompiled.Xslt40), and the XPath profile that goes
      with it }
    FXslt40: Boolean;
    FProfile: TLandrixXmlXPathProfile;
    FResolver: TLandrixXmlXsltResolver;
    FOwnResolver: Boolean;
    FModules: TObjectList;
    FDecls: TObjectList;
    { the xsl:function declarations in force, in the order of
      FC.UserFunctions }
    FFunctionDecls: TList;
    FNextPrecedence: Integer;
    FNextOrder: Integer;
    FC: TXsltCompiled;
    FAllModeTemplates: TList;
    { named templates with a name of the same precedence: XTSE0660 only
      if no template of higher precedence overrides them }
    FDupTemplates, FDupTemplateDecls: TList;
    { the evaluation of use-when: an empty tree, the definitions of the
      functions it answers, true() and false() (made on first use, by
      FTop; the other packages have its evaluator only) }
    FUseWhenTree: TLandrixXmlXPathTree;
    FUseWhenEvaluator: TLandrixXmlXPathEvaluator;
    { XSLT 4.0: its HostExpression }
    FUseWhenRules: TLandrixXmlXPathExpression;
    FUseWhenDefs: TObjectList;
    FUseWhenFunctions: TList;
    FUseWhenTrue, FUseWhenFalse: TLandrixXmlXPathExpression;
    { the URIs of the modules being included or imported (a cycle) }
    FChain: TStringList;
    { the namespace URIs of variable names, with the prefix the static
      contexts bind them to }
    FVarUris: TStringList;
    FInternalCall: Boolean;
    { the slot of the global variable whose declaration is compiled (-1:
      none): out of scope in its own declaration (XPST0008, as the W3C
      XSLT tests variable-0118 and higher-order-functions-070 expect), in
      XSLT 4.0 in scope (9.5): an inline function reads it when it is
      called, any other reference is circular (XTDE0640) }
    FOwnGlobal: Integer;
    { the select of a static global is compiled: a name with a shadowed
      static declaration (TXsltGlobal.Shadowed) refers to that one }
    FStaticSelect: Boolean;
    { IsPatternNode: the branch was compiled with "//" before it }
    FRelativeBranch: Boolean;
    { the pattern has one branch (SplitPattern), and this branch is
      "." alone (IsPatternNode) }
    FSingleBranch: Boolean;
    FDotPattern: Boolean;

    { the xsl:result-document instructions with a literal format, checked
      when every xsl:output is known (Finish) }
    FFormatChecks: TList;
    { the xsl:result-document instructions whose format and output
      properties are all literal: their properties checked together
      (XsltOutputConflict) when every xsl:output is known (Finish) }
    FResultChecks: TList;
    { the static base URIs xml:base gives (other than the modules' URIs):
      base index FModules.Count + I is FBaseUris[I] }
    FBaseUris: TStringList;
    { the names of SlotName made so far }
    FSlotNames: TLandrixXmlUtf8Array;
    { the character maps (Clark name -> TCharMap, owned; the one of the
      highest import precedence) and the uses of them (TMapRef, owned) in
      declaration order }
    FCharMaps: TStringList;
    FMapRefs: TObjectList;
    { xsl:namespace-alias: stylesheet namespace URI -> TNamespaceAlias
      (owned; the one of the highest import precedence) }
    FAliases: TStringList;
    { the xsl:iterate instructions being compiled, innermost last (the
      parameters xsl:next-iteration sets) }
    FIterates: TList;
    { the xsl:mode declarations (TDecl, not owned) }
    FModeDecls: TList;
    { XSLT 4.0: the names of the enclosing modes, in key form }
    FEnclosingModes: TXsltStringList;
    FOutputSeen: TObjectList;
    { parameter-document of xsl:output: the parameters read (owned) and
      the output definitions they go to, applied by Finish after the
      character maps }
    FParamDocs: TObjectList;
    FParamTargets: TList;
    { the static parameters supplied before loading (Clark names; kind 0
      a string, 2 an XPath expression, as for the run-time parameters) }
    FSuppliedNames: TLandrixXmlUtf8Array;
    FSuppliedKinds: TLandrixXmlXPathIntArray;
    FSuppliedValues: TLandrixXmlUtf8Array;
    { the static variables and parameters met so far (TStaticVar, owned),
      the one in force for each name (Clark name -> TStaticVar, in the
      order of the names' first declarations) and the expressions their
      values came from (owned: a function item in a value refers to its
      expression) }
    FStatics: TObjectList;
    FStaticInForce: TStringList;
    FStaticExprs: TObjectList;
    { the stylesheet levels (a module and the modules it includes; an
      xsl:import starts a new one) met in tree order: open while their
      modules are read. A level that is no longer open has a lower import
      precedence than every open one, and an open level a lower one than
      the open levels before it. FLevel: the level being read. }
    FLevelOpen: array of Boolean;
    FLevel: Integer;
    { XSLT 4.0 3.10.2: the modules read (their URIs) and their levels; a
      second xsl:include of one in its level is ignored }
    FReadUris: TLandrixXmlUtf8Array;
    FReadLevels: TLandrixXmlXPathIntArray;
    { the first xsl:global-context-item (nil if none) and the modules
      that have one (XTSE3087 for a second one in a module) }
    FGlobalContextDecl: TDecl;
    FGlobalContextModules: TList;
    { the principal module is an xsl:package (XSLT 3.0 3.5), with
      declared-modes="yes" (FDeclaredModes; an xsl:stylesheet: no); the
      mode references met (TModeRef, owned; XTSE3085) and the modes a
      template rule names in its mode attribute (eligible as initial
      modes with declared-modes="no") }
    FPackage: Boolean;
    FDeclaredModes: Boolean;
    FModeRefs: TObjectList;
    FRuleModes: TXsltStringList;
    { Packages (XSLT 3.0 3.5.2): each instance of a library package (one
      per package and override set; without xsl:override one per package)
      is compiled by a compiler of its own into the one compiled
      stylesheet. FAll: that stylesheet (the top-level package's); FC: the
      TXsltCompiled of the package this compiler compiles (FAll itself or
      one of its Parts), FPart nil or FC; FTop: the compiler of the
      top-level package; FMain: the package's principal module. The
      phases: ReadPackage (modules, use-when, static variables, the used
      packages), CollectFunctions, AddModuleFunctions (top only, for all),
      DeclareGlobals, then per package (those it uses first) Link and
      CompileBodies. }
    FAll: TXsltCompiled;
    FTop: TCompiler;
    FPart: TXsltCompiled;
    FMain: TModule;
    { top only: the library, the compilers of the package instances
      (owned) in the order they were read (a package after the ones it
      uses), those being read (XTSE3005) and their declarations so far
      (the limit) }
    FLibrary: TLandrixXmlXsltPackageLibrary;
    { the packages xsl:package-location elements have led to; their index
      as a library package follows those of the library }
    FLocatedNames, FLocatedVersions, FLocatedUris, FLocatedContents: TLandrixXmlUtf8Array;
    FInstances: TObjectList;
    FReading: TList;
    FComponentCount: Integer;
    { the library package this compiler compiles (-1: the top-level one)
      and the key of its overrides ('' none, else one of its own: an
      instance with overrides is never shared), which with it identifies
      the instance }
    FLibIndex: Integer;
    FOverrideKey: TLandrixXmlUtf8;
    { xsl:override (XSLT 3.0 3.5.3.3): the declarations in the package's
      own xsl:override elements (TOverride, owned); those of the package
      that uses this instance for it (FEnvDirect) and those that package
      passes on because they override a component it accepted from this
      one (FEnvForwarded; not owned); the named templates and attribute
      sets an override replaces here (Clark name -> TOverride); the
      globals replaced (by slot), the functions replaced that
      fn:function-lookup still finds (FLookupOnly) and the overriding
      functions it does not find (FNoLookup), by function index; the
      override whose declaration is compiled (xsl:original); top only:
      the number of override keys given }
    FOverrides: TObjectList;
    FEnvDirect: TList;
    FEnvForwarded: TList;
    FReboundTemplates: TStringList;
    FReboundSets: TStringList;
    FGlobalHidden: array of Boolean;
    FLookupOnly: array of Boolean;
    FNoLookup: array of Boolean;
    { the package has an xsl:evaluate (NoteEvaluateFunctions) }
    FHasEvaluate: Boolean;
    FOriginal: TOverride;
    FOverrideCount: Integer;
    { the depth of the instance in the uses (0 the top-level package;
      TXsltRule.Layer) and whether a template rule in xsl:override is
      compiled (XTSE3460) }
    FDepth: Integer;
    FOverrideRule: Boolean;
    { the package that made the instance and the index of its
      xsl:use-package there (its only one if the instance has overrides) }
    FUser: TCompiler;
    FUserIndex: Integer;
    { the modes [xsl:]default-mode attributes name, made by CompileBodies }
    FDefaultModeNames: TLandrixXmlUtf8Array;
    { the package instances it uses (TCompiler) and the xsl:use-package
      declarations (TDecl) that name them }
    FUses: TList;
    FUseDecls: TList;
    { the import precedence of the principal module's stylesheet level
      (XTSE3008 for an xsl:use-package of another one) }
    FMainPrecedence: Integer;
    { the first base index of the package's modules (BaseIndex) }
    FModuleBase: Integer;
    { the package's stylesheet functions (TXsltTemplate, in the order of
      FFunctionDecls), every TXsltTemplate it made (Finish) and its
      global variables (TXsltGlobal) with their declarations (TDecl) }
    FUserFunctions: TList;
    FOwnTemplates: TList;
    FGlobals: TList;
    FGlobalDecls: TList;
    { the components accepted from the packages it uses (XSLT 3.0
      3.5.3.2, public and final ones become private): named templates
      (Clark name -> TXsltTemplate) and attribute sets (Clark name -> TList
      of declarations), global variables by slot; functions in
      FC.FunctionVisible }
    FAcceptedTemplates: TStringList;
    FAcceptedSets: TStringList;
    FGlobalAccepted: array of Boolean;
    { the package's named components with their visibility
      (TPackageComponent, owned; made by CheckVisibility): what a package
      that uses it accepts }
    FExports: TObjectList;
    { the components accepted from the packages it uses with a visibility
      other than hidden (TPackageComponent with Target, owned; made by
      Link): what a package that uses this one accepts besides FExports }
    FAccepted: TObjectList;
    { per entry of FUses: the tokens of the names attributes of its
      xsl:accept children (TObjectList of TExposeToken, owned), and the
      TDecl made for each xsl:accept (owned) }
    FAcceptTokens: TObjectList;
    FAcceptDecls: TObjectList;
    { the xsl:accumulator declarations of the package (TDecl) and the
      accumulator of each (TXsltAccumulator, owned by
      FC.AccumulatorList), made by DeclareAccumulators }
    FAccumulatorDecls: TList;
    FAccumulators: TList;
    { XSLT 4.0 5.4, the package's own named types (TXsltNamedType) in the
      order of the declarations; the xsl:field elements with an initial
      value (TDecl, owned) and the names of their globals; the modules the
      constructor functions are in (owned); top only: the number of
      fields so far }
    FOwnTypes: TList;
    FFieldDecls: TObjectList;
    FFieldNames: TLandrixXmlUtf8Array;
    { XSLT 4.0 3.4.4: the xsl:with-param children of the package's
      xsl:use-package declarations (TGivenParam, owned), and those for
      this package instance; top only: their number so far }
    FGiven: TObjectList;
    FEnvGiven: TList;
    FGivenCount: Integer;
    FConstructorModules: TObjectList;
    FFieldCount: Integer;
    function GivenFor(const Name: TLandrixXmlUtf8): TObject;
    procedure ReadGiven(D: TDecl; E: Integer; ForUse: TList);
    function GivenStatic(Given: TObject): TLandrixXmlXPathSequence;
    function TypeName(M: TModule; E: Integer; const Name: TLandrixXmlUtf8): TLandrixXmlUtf8;
    procedure ResolveType(T: TXsltNamedType);
    procedure DeclareFields(Def: TXsltRecordDef);
    procedure DeclareConstructor(T: TXsltNamedType);
    procedure AcceptTypes;
    procedure DeclareTypes;
    procedure CompileRecords;
    procedure ReadPackage(Tree: TLandrixXmlXPathTree; const BaseUri: TLandrixXmlUtf8);
    procedure ReadUses;
    function FindLibraryPackage(D: TDecl; const Name, Range: TLandrixXmlUtf8): Integer;
    procedure CheckPackageLocation(M: TModule; E: Integer);
    function LocatePackage(D: TDecl; E: Integer; const Name, Range: TLandrixXmlUtf8): Integer;
    function LibraryCount: Integer;
    function PackageName(LibIndex: Integer): TLandrixXmlUtf8;
    function Instantiate(LibIndex: Integer; const OverrideKey: TLandrixXmlUtf8; D: TDecl;
      Direct, Forwarded, Given: TList): TCompiler;
    procedure CheckOverrideContent(M: TModule; E: Integer);
    function DeclNameOf(D: TDecl; out Kind, Clark: TLandrixXmlUtf8; out Arity: Integer): Boolean;
    function DeclKey(D: TDecl): TLandrixXmlUtf8;
    function OwnDecl(const Key: TLandrixXmlUtf8): TDecl;
    function OverrideOf(D: TDecl): TOverride;
    function OverriddenAt(UseIndex: Integer; const Key: TLandrixXmlUtf8): Boolean;
    function RuleModeNames(M: TModule; E: Integer): TLandrixXmlUtf8Array;
    function OverrideMode(D: TDecl; U: TCompiler; const Name: TLandrixXmlUtf8): TXsltMode;
    function IsAcceptedMode(Mode: TXsltMode): Boolean;
    procedure CheckOverrideHomonyms;
    procedure Link;
    procedure AcceptComponents;
    procedure ApplyOverrides;
    procedure CheckOverrides;
    procedure CheckSignature(O: TOverride);
    procedure OriginalRef(M: TModule; E: Integer; const Kind: TLandrixXmlUtf8; var Name: TLandrixXmlUtf8);
    procedure BindOriginalRefs(M: TModule; E: Integer; X: TLandrixXmlXPathExpression);
    procedure CheckSetCycles;
    procedure DeclareGlobals;
    procedure CompileBodies;
    procedure AddTemplate(T: TXsltTemplate);
    function GlobalVisible(G: TXsltGlobal): Boolean;
    function VisibleGlobal(const Name: TLandrixXmlUtf8): TXsltGlobal;
    function FindTemplate(const Name: TLandrixXmlUtf8): TXsltTemplate;
    function FindSet(const Name: TLandrixXmlUtf8): TList;
    function ModeRef(M: TModule; E: Integer; const Name: TLandrixXmlUtf8): TXsltMode;
    procedure DefaultModeRef(M: TModule; E: Integer; const Name: TLandrixXmlUtf8);
    procedure CheckPackageRoot(M: TModule);
    procedure CheckDeclaredModes;
    procedure ParseExpose(D: TDecl; Tokens: TObjectList);
    procedure SetVisibility(P: TPackageComponent; Tokens: TObjectList);
    procedure CheckAbstract(M: TModule; E: Integer; Variable: Boolean);
    procedure CheckVisibility;
    function OverrideApplies(O: TOverride): Boolean;
    function SameType(MA: TModule; A: Integer; MB: TModule; B: Integer; const Default: TLandrixXmlUtf8): Boolean;
    function SameTypeOr(MA: TModule; A: Integer; MB: TModule; B: Integer;
      const DefaultA, DefaultB: TLandrixXmlUtf8): Boolean;
    function SameVariableType(MA: TModule; A: Integer; MB: TModule; B: Integer): Boolean;
    procedure NoteEvaluateFunctions;
    function VarName(const Clark: TLandrixXmlUtf8): TLandrixXmlUtf8;
    function ModeName(M: TModule; E: Integer; const Value: TLandrixXmlUtf8): TLandrixXmlUtf8;
    function DefaultModeOf(M: TModule; E: Integer): TLandrixXmlUtf8;
    function SameTypeText(A: TDecl; const TextA: TLandrixXmlUtf8; B: TDecl;
      const TextB: TLandrixXmlUtf8): Boolean;
    function ModeDeclValue(D: TDecl; const Local: TLandrixXmlUtf8; out Value: TLandrixXmlUtf8): Boolean;
    procedure CheckModeType(Mode: TXsltMode; Rule: TXsltRule);
    procedure CompileModes;
    procedure CheckEnclosingModes;
    function UseAccumulators(M: TModule; E: Integer; const Value: TLandrixXmlUtf8): TLandrixXmlUtf8;
    procedure AccumulatorsOf(const Names: TLandrixXmlUtf8; List: TList);
    procedure DeclareAccumulators;
    procedure CompileAccumulator(D: TDecl);
    function ContextUseOf(M: TModule; E: Integer): Integer;
    procedure CompileContextItem(M: TModule; E: Integer; Scope: TScope; T: TXsltTemplate);
    procedure CompileGlobalContextItem(D: TDecl);
    procedure CompileFork(M: TModule; E: Integer; Scope: TScope; Instr: TXsltInstr);
    procedure CheckStandard(M: TModule; E: Integer; Data: Boolean);
    procedure CheckExcludedPrefixes(M: TModule; E: Integer; const V: TLandrixXmlUtf8);
    procedure CheckModule(M: TModule);
    procedure LoadFixed(M: TModule);
    procedure PruneUseWhen(M: TModule);
    function HasXmlBase(M: TModule; E: Integer): Boolean;
    function StaticBase(M: TModule; E: Integer): TLandrixXmlUtf8;
    function BaseIndex(M: TModule; E: Integer): Integer;
    function XPathDefaultNamespace(M: TModule; E: Integer): TLandrixXmlUtf8;
    function PlainNameTest(M: TModule; E: Integer; const Branch: TLandrixXmlUtf8;
      out Uri, Local: TLandrixXmlUtf8): Boolean;
    function UseWhen(M: TModule; E: Integer; const Text: TLandrixXmlUtf8): Boolean;
    procedure StartUseWhen;
    function StaticEvaluate(M: TModule; E: Integer; const Text: TLandrixXmlUtf8;
      Keep: Boolean): TLandrixXmlXPathSequence;
    function StaticAvt(M: TModule; E: Integer; const Text: TLandrixXmlUtf8): TLandrixXmlUtf8;
    function SuppliedStatic(M: TModule; E: Integer; K: Integer): TLandrixXmlXPathSequence;
    function StaticConsistent(A, B: TStaticVar): Boolean;
    procedure DeclareStatic(M: TModule; E: Integer; Content: Integer);
    procedure LoadAt(M: TModule; E: Integer);
    function SuppliedIndex(const Name: TLandrixXmlUtf8): Integer;
    function ParseTypeText(M: TModule; E: Integer; const V: TLandrixXmlUtf8; Scope: TScope;
      out T: TLandrixXmlXPathSequenceType): Boolean;
    function UseWhenHost(Evaluator: TLandrixXmlXPathEvaluator; Def: TLandrixXmlXPathFunctionDef;
      const Args: array of TLandrixXmlXPathSequence; const Focus: TLandrixXmlXPathFocus): TLandrixXmlXPathSequence;
    procedure LoadIncludes(M: TModule);
    procedure ProcessImports(M: TModule);
    procedure CollectDecls(M: TModule; Precedence: Integer);
    procedure AddModuleFunctions;
    procedure Fail(M: TModule; E: Integer; const Code, Msg: string);
    procedure Unsupported(M: TModule; E: Integer; const Msg: string);
    procedure CheckDefaultCollation(M: TModule; E: Integer; const V: TLandrixXmlUtf8);
    function DefaultCollationOf(M: TModule; E: Integer): TLandrixXmlXPathCollation;
    function ExpandText(M: TModule; E: Integer): Boolean;
    procedure CompileText(M: TModule; E: Integer; Instr: TXsltInstr; Scope: TScope);
    function NoEscape(M: TModule; E: Integer): Boolean;
    procedure XPathFailed(M: TModule; E: Integer; X: ELandrixXmlXPathError);
    function IsXsl(M: TModule; E: Integer; const Local: TLandrixXmlUtf8): Boolean;
    function Attr(M: TModule; E: Integer; const Local: TLandrixXmlUtf8; out Value: TLandrixXmlUtf8): Boolean;
    function ReqAttr(M: TModule; E: Integer; const Local: TLandrixXmlUtf8): TLandrixXmlUtf8;
    function QNameToClark(M: TModule; E: Integer; const QName: TLandrixXmlUtf8; UseDefault: Boolean): TLandrixXmlUtf8;
    function DeclName(M: TModule; E: Integer; const QName: TLandrixXmlUtf8): TLandrixXmlUtf8;
    function LoadModule(M: TModule; E: Integer; const Href: TLandrixXmlUtf8): TModule;
    function ReadBefore(const Uri: TLandrixXmlUtf8; Include: Boolean): Boolean;
    procedure Collect(M: TModule);
    function SlotName(I: Integer): TLandrixXmlUtf8;
    procedure FunctionDecl(I, Base, Original: Integer; out Uri, Name: TLandrixXmlUtf8;
      out Flags: TLandrixXmlXPathFunctionFlags);
    function NewContext(M: TModule; E: Integer; Scope: TScope): TLandrixXmlXPathStaticContext;
    function Compile(M: TModule; E: Integer; const Text: TLandrixXmlUtf8; Scope: TScope): TLandrixXmlXPathExpression;
    function CompileAttr(M: TModule; E: Integer; const Local: TLandrixXmlUtf8; Scope: TScope): TLandrixXmlXPathExpression;
    function CompileAvt(M: TModule; E: Integer; const Text: TLandrixXmlUtf8; Scope: TScope): TXsltAvt;
    function ParseType(M: TModule; E: Integer; Scope: TScope; out T: TLandrixXmlXPathSequenceType): Boolean;
    function BindingType(M: TModule; E: Integer; Scope: TScope; out T: TLandrixXmlXPathSequenceType): Boolean;
    function NewInstr(Kind: TXsltInstrKind; M: TModule; E: Integer): TXsltInstr;
    function MakeAbsent(M: TModule; E: Integer; Body: TObjectList): Boolean;
    procedure CompileBody(M: TModule; Parent: Integer; Scope: TScope; Body: TObjectList; First: Integer;
      Stop: Integer = -1);
    procedure CompileTry(M: TModule; E: Integer; Scope: TScope; Instr: TXsltInstr);
    procedure CompileErrorTests(M: TModule; E: Integer; Instr: TXsltInstr);
    function CompileInstr(M: TModule; E: Integer; Scope: TScope): TXsltInstr;
    function CompileLiteral(M: TModule; E: Integer; Scope: TScope): TXsltInstr;
    function CompileExtension(M: TModule; E: Integer; Scope: TScope; CheckOthers: Boolean): TXsltInstr;
    function CompileTemplateCall(M: TModule; E: Integer; Scope: TScope): TXsltInstr;
    function ParamType(D: TDecl; T: TXsltTemplate; const Name: TLandrixXmlUtf8;
      out AsType: TLandrixXmlXPathSequenceType): Boolean;
    function YesNoAttr(M: TModule; E: Integer; const Local: TLandrixXmlUtf8): Boolean;
    procedure CompileWithParams(M: TModule; E: Integer; Scope: TScope; Instr: TXsltInstr);
    function CompileResultDocument(M: TModule; E: Integer; Scope: TScope): TXsltInstr;
    procedure CompileSortKey(M: TModule; E: Integer; Scope: TScope; Instr: TXsltInstr);
    procedure CheckSortLanguage(M: TModule; E: Integer; K: TXsltSortKey);
    procedure CompileSortOrMergeKey(M: TModule; E: Integer; Scope: TScope; Keys: TObjectList; Merge: Boolean);
    procedure CompileMerge(M: TModule; E: Integer; Scope: TScope; Instr: TXsltInstr);
    procedure CompileSpace(D: TDecl; Strip: Boolean);
    procedure CompileAnalyzeString(M: TModule; E: Integer; Scope: TScope; Instr: TXsltInstr);
    function CompileSorts(M: TModule; E: Integer; Scope: TScope; Instr: TXsltInstr): Integer;
    function SortFollows(M: TModule; C: Integer): Boolean;
    procedure CheckRequired(M: TModule; E: Integer);
    function CompileVariable(M: TModule; E: Integer; Scope: TScope; Param: Boolean): TXsltInstr;
    procedure CompileSelected(M: TModule; E: Integer; const Local: TLandrixXmlUtf8; const Code: string;
      Scope: TScope; Body: TObjectList);
    function CompileSwitch(M: TModule; E: Integer; Scope: TScope): TXsltInstr;
    procedure CheckSelectOnly(M: TModule; E: Integer; const Code: string);
    procedure CompileSelectOrBody(M: TModule; E: Integer; Scope: TScope; Instr: TXsltInstr);
    procedure CompileMap(M: TModule; E: Integer; Scope: TScope; Instr: TXsltInstr);
    procedure ParseRecordName(M: TModule; E: Integer; const Name: TLandrixXmlUtf8;
      out T: TLandrixXmlXPathSequenceType);
    procedure CompileIterate(M: TModule; E: Integer; Scope: TScope; Instr: TXsltInstr);
    procedure CheckTail(M: TModule; E: Integer);
    procedure CompileNextIteration(M: TModule; E: Integer; Scope: TScope; Instr: TXsltInstr);
    procedure CompileEvaluate(M: TModule; E: Integer; Scope: TScope; Instr: TXsltInstr);
    procedure KeepStaticItems(G: TXsltGlobal);
    procedure CompileGlobalBodies;
    procedure CompileTemplate(D: TDecl);
    function IsPatternNode(X: TLandrixXmlXPathExpression; Index: Integer; First: Boolean): Boolean;
    function PatternBranch(M: TModule; E: Integer; const Branch: TLandrixXmlUtf8; Scope: TScope;
      out Relative: Boolean): TLandrixXmlXPathExpression;
    function ItemPattern(M: TModule; E: Integer; const Branch: TLandrixXmlUtf8; Scope: TScope;
      out Relative: Boolean): TLandrixXmlXPathExpression;
    function SequencePattern(M: TModule; E: Integer; const Text: TLandrixXmlUtf8;
      Scope: TScope): TXsltSequencePattern;
    procedure CompileNumber(M: TModule; E: Integer; Scope: TScope; Instr: TXsltInstr);
    procedure CompileGroup(M: TModule; E: Integer; Scope: TScope; Instr: TXsltInstr);
    procedure CompileKey(D: TDecl);
    procedure CompileDecimalFormat(D: TDecl);
    procedure CheckDecimalFormat(F: TXPathDecimalFormat; const Name: TLandrixXmlUtf8);
    procedure CollectFunctions;
    function OptionalParam(M: TModule; E: Integer): Boolean;
    function MinimumArity(M: TModule; E: Integer): Integer;
    procedure EclipseFunctions;
    procedure AddFunctionForms(T: TXsltTemplate; M: TModule; E: Integer);
    procedure AddInitialFunction(const Clark: TLandrixXmlUtf8; T: TXsltTemplate);
    procedure CompileFunction(T: TXsltTemplate; D: TDecl);
    procedure AddRules(D: TDecl; T: TXsltTemplate; const Match: TLandrixXmlUtf8; const Modes: TLandrixXmlUtf8;
      HasModes: Boolean);
    function ModeOf(const Name: TLandrixXmlUtf8): TXsltMode;
    procedure CompileOutput(D: TDecl);
    function ReadParameterDocument(M: TModule; E: Integer; const Href: TLandrixXmlUtf8;
      out Uri: TLandrixXmlUtf8): TXPathOutputProperties;
    procedure OutputSeen(D: TDecl; const Key, Value: TLandrixXmlUtf8);
    procedure CheckRoot(M: TModule);
    procedure CompileSimplified(D: TDecl);
    function UseAttributeSets(M: TModule; E: Integer; const Names: TLandrixXmlUtf8): TXsltInstr;
    procedure CompileAttributeSet(D: TDecl);
    function MapNames(M: TModule; E: Integer; const Names: TLandrixXmlUtf8): TLandrixXmlUtf8Array;
    procedure AddMapRef(Props: TXPathOutputProperties; M: TModule; E: Integer; const Names: TLandrixXmlUtf8);
    procedure CompileCharacterMap(D: TDecl);
    procedure KeepMapNames(Map: TCharMap);
    procedure ComposeMap(Map: TCharMap; Props: TXPathOutputProperties);
    { the character map with this name (Clark), nil if none }
    function FindCharacterMap(const Name: TLandrixXmlUtf8): TCharMap;
    procedure FinishCharacterMaps;
    procedure CompileNamespaceAlias(D: TDecl);
    procedure ApplyAlias(Instr: TXsltInstr);
    procedure Finish;
  public
    constructor Create(Resolver: TLandrixXmlXsltResolver; Xslt40: Boolean);
    destructor Destroy; override;
    function Run(Tree: TLandrixXmlXPathTree; const BaseUri: TLandrixXmlUtf8): TXsltCompiled;
  end;

{ the position after the string template of XPath 4.0 that starts at I
  (`...`, a backtick doubled in it, expressions in braces, which may hold
  string literals, comments and templates), beyond the end of Text if it
  has none }
function AfterStringTemplate(const Text: TLandrixXmlUtf8; I: Integer): Integer;
var
  Depth, Comment: Integer;
  Quote: AnsiChar;
begin
  Inc(I);
  Depth := 0;
  while I <= Length(Text) do
  begin
    if Depth = 0 then
    begin
      if Text[I] = '`' then
      begin
        Inc(I);
        if (I > Length(Text)) or (Text[I] <> '`') then
          Break;
      end
      else if (Text[I] = '{') and (I < Length(Text)) and (Text[I + 1] = '{') then
        Inc(I)
      else if Text[I] = '{' then
        Depth := 1;
    end
    else if Text[I] = '`' then
    begin
      I := AfterStringTemplate(Text, I);
      Continue;
    end
    else if Text[I] in ['''', '"'] then
    begin
      Quote := Text[I];
      Inc(I);
      while (I <= Length(Text)) and (Text[I] <> Quote) do
        Inc(I);
    end
    else if (Text[I] = 'Q') and (I < Length(Text)) and (Text[I + 1] = '{') then
      while (I <= Length(Text)) and (Text[I] <> '}') do
        Inc(I)
    else if (Text[I] = '(') and (I < Length(Text)) and (Text[I + 1] = ':') then
    begin
      Comment := 1;
      Inc(I, 2);
      while (I <= Length(Text)) and (Comment > 0) do
      begin
        if (Text[I] = '(') and (I < Length(Text)) and (Text[I + 1] = ':') then
        begin
          Inc(Comment);
          Inc(I);
        end
        else if (Text[I] = ':') and (I < Length(Text)) and (Text[I + 1] = ')') then
        begin
          Dec(Comment);
          Inc(I);
        end;
        Inc(I);
      end;
      Continue;
    end
    else if Text[I] = '{' then
      Inc(Depth)
    else if Text[I] = '}' then
      Dec(Depth);
    Inc(I);
  end;
  Result := I;
end;

{ the separation of a value template (XSLT 3.0 5.6) into its fixed parts
  (braces doubled in the text written once) and the texts of its
  variable parts: Kinds[I] 0 a fixed part, 1 a variable part; Error:
  '' or the code (XTSE0350, XTSE0370) }
procedure SplitValueTemplate(const Text: TLandrixXmlUtf8; Xslt40: Boolean; out Parts: TLandrixXmlUtf8Array;
  out Kinds: TLandrixXmlXPathIntArray; out Error: string);
var
  I, Start, Depth, N, Comment: Integer;
  Lit: TLandrixXmlUtf8;
  Quote: AnsiChar;

  procedure AddPart(const S: TLandrixXmlUtf8; Kind: Integer);
  begin
    N := Integer(Length(Parts));
    SetLength(Parts, N + 1);
    SetLength(Kinds, N + 1);
    Parts[N] := S;
    Kinds[N] := Kind;
  end;

begin
  Parts := nil;
  Kinds := nil;
  Error := '';
  Lit := '';
  I := 1;
  while I <= Length(Text) do
  begin
    if Text[I] = '{' then
    begin
      if (I < Length(Text)) and (Text[I + 1] = '{') then
      begin
        Lit := Lit + '{';
        Inc(I, 2);
        Continue;
      end;
      if Lit <> '' then
        AddPart(Lit, 0);
      Lit := '';
      Start := I + 1;
      Depth := 0;
      Quote := #0;
      Inc(I);
      while (I <= Length(Text)) and ((Text[I] <> '}') or (Quote <> #0) or (Depth > 0)) do
      begin
        if Quote <> #0 then
        begin
          if Text[I] = Quote then
            Quote := #0;
        end
        else if Xslt40 and (Text[I] = '`') then
        begin
          I := AfterStringTemplate(Text, I);
          Continue;
        end
        else if Text[I] in ['''', '"'] then
          Quote := Text[I]
        else if (Text[I] = 'Q') and (I < Length(Text)) and (Text[I + 1] = '{') then
        begin
          { the URI of an EQName: any text up to the closing brace, quotes too }
          Inc(I, 2);
          while (I <= Length(Text)) and (Text[I] <> '}') do
            Inc(I);
        end
        else if (Text[I] = '(') and (I < Length(Text)) and (Text[I + 1] = ':') then
        begin
          { an XPath comment (nested ones too): its braces do not count }
          Comment := 1;
          Inc(I, 2);
          while (I <= Length(Text)) and (Comment > 0) do
            if (Text[I] = '(') and (I < Length(Text)) and (Text[I + 1] = ':') then
            begin
              Inc(Comment);
              Inc(I, 2);
            end
            else if (Text[I] = ':') and (I < Length(Text)) and (Text[I + 1] = ')') then
            begin
              Dec(Comment);
              Inc(I, 2);
            end
            else
              Inc(I);
          Continue;
        end
        else if Text[I] = '{' then
          Inc(Depth)
        else if Text[I] = '}' then
          Dec(Depth);
        Inc(I);
      end;
      if I > Length(Text) then
      begin
        Error := 'XTSE0350';
        Exit;
      end;
      AddPart(Copy(Text, Start, I - Start), 1);
      Inc(I);
    end
    else if Text[I] = '}' then
    begin
      if (I < Length(Text)) and (Text[I + 1] = '}') then
      begin
        Lit := Lit + '}';
        Inc(I, 2);
        Continue;
      end;
      Error := 'XTSE0370';
      Exit;
    end
    else
    begin
      Lit := Lit + Copy(Text, I, 1);
      Inc(I);
    end;
  end;
  if Lit <> '' then
    AddPart(Lit, 0);
end;

destructor TModule.Destroy;
begin
  UseStatics.Free;
  if Owned then
    Tree.Free;
  inherited Destroy;
end;

function TModule.LineOf(E: Integer): Integer;
begin
  if (E >= 0) and (E < Length(Lines)) then
    Result := Lines[E]
  else
    Result := Tree.Line[E];
end;

function TModule.ColumnOf(E: Integer): Integer;
begin
  if (E >= 0) and (E < Length(Columns)) then
    Result := Columns[E]
  else
    Result := Tree.Column[E];
end;

function TModule.LookupNamespace(E: Integer; const Prefix: TLandrixXmlUtf8; out Uri: TLandrixXmlUtf8): Boolean;
var
  I: Integer;
begin
  if not HasFixed or (Prefix = '') or (Prefix = 'xml') then
  begin
    Result := Tree.LookupNamespace(E, Prefix, Uri);
    Exit;
  end;
  Result := False;
  Uri := '';
  for I := 0 to Integer(Length(FixedPrefixes)) - 1 do
    if FixedPrefixes[I] = Prefix then
    begin
      Uri := FixedUris[I];
      Result := True;
      Exit;
    end;
end;

function TModule.InScopePrefixes(E: Integer): TLandrixXmlUtf8Array;
var
  N: Integer;
  Uri: TLandrixXmlUtf8;
begin
  if not HasFixed then
  begin
    Result := Tree.InScopePrefixesUtf8(E);
    Exit;
  end;
  Result := Copy(FixedPrefixes, 0, Length(FixedPrefixes));
  if Tree.LookupNamespace(E, '', Uri) then
  begin
    N := Integer(Length(Result));
    SetLength(Result, N + 1);
    Result[N] := '';
  end;
end;

procedure TModule.BindFixed(const Prefix, Uri: TLandrixXmlUtf8);
var
  I: Integer;
begin
  I := 0;
  while (I < Integer(Length(FixedPrefixes))) and (FixedPrefixes[I] <> Prefix) do
    Inc(I);
  if I = Integer(Length(FixedPrefixes)) then
  begin
    SetLength(FixedPrefixes, I + 1);
    SetLength(FixedUris, I + 1);
  end;
  FixedPrefixes[I] := Prefix;
  FixedUris[I] := Uri;
end;

function TModule.IncludedAt(E: Integer): TModule;
var
  I: Integer;
begin
  for I := 0 to Integer(Length(IncludeElements)) - 1 do
    if IncludeElements[I] = E then
    begin
      Result := IncludeModules[I];
      Exit;
    end;
  Result := nil;
end;

function TModule.LoadedAt(E: Integer): TModule;
var
  I: Integer;
begin
  for I := 0 to Integer(Length(LoadedElements)) - 1 do
    if LoadedElements[I] = E then
    begin
      Result := LoadedModules[I];
      Exit;
    end;
  Result := nil;
end;

function TModule.ShadowAt(E: Integer; const Local: TLandrixXmlUtf8): Integer;
var
  I: Integer;
begin
  for I := 0 to Integer(Length(ShadowElements)) - 1 do
    if (ShadowElements[I] = E) and (ShadowNames[I] = Local) then
    begin
      Result := I;
      Exit;
    end;
  Result := -1;
end;

procedure TScope.Add(const Lexical, Clark: TLandrixXmlUtf8; Slot: Integer);
var
  I: Integer;
begin
  if Count = Length(Names) then
  begin
    SetLength(Names, 2 * Count + 8);
    SetLength(Clarks, 2 * Count + 8);
    SetLength(Slots, 2 * Count + 8);
    SetLength(Previous, 2 * Count + 8);
  end;
  I := Count - 1;
  while (I >= 0) and (Clarks[I] <> Clark) do
    Dec(I);
  Previous[Count] := I;
  Names[Count] := Lexical;
  Clarks[Count] := Clark;
  Slots[Count] := Slot;
  Inc(Count);
end;

constructor TCompiler.Create(Resolver: TLandrixXmlXsltResolver; Xslt40: Boolean);
begin
  inherited Create;
  FXslt40 := Xslt40;
  FProfile := XsltProfile[Xslt40];
  FResolver := Resolver;
  FOwnGlobal := -1;
  if FResolver = nil then
  begin
    FResolver := TLandrixXmlXsltResolver.Create;
    FOwnResolver := True;
  end;
  FModules := TObjectList.Create;
  FDecls := TObjectList.Create;
  FFunctionDecls := TList.Create;
  FAllModeTemplates := TList.Create;
  FDupTemplates := TList.Create;
  FDupTemplateDecls := TList.Create;
  FChain := TXsltStringList.Create;
  FChain.CaseSensitive := True;
  FVarUris := TXsltStringList.Create;
  FVarUris.CaseSensitive := True;
  FFormatChecks := TList.Create;
  FResultChecks := TList.Create;
  FBaseUris := TXsltStringList.Create;
  FBaseUris.CaseSensitive := True;
  FCharMaps := TXsltStringList.Create;
  FCharMaps.CaseSensitive := True;
  FCharMaps.Sorted := True;
  FMapRefs := TObjectList.Create;
  FAliases := TXsltStringList.Create;
  FAliases.CaseSensitive := True;
  FAliases.Sorted := True;
  FIterates := TList.Create;
  FModeDecls := TList.Create;
  FEnclosingModes := TXsltStringList.Create;
  FEnclosingModes.CaseSensitive := True;
  FGlobalContextModules := TList.Create;
  FOutputSeen := TObjectList.Create;
  FParamDocs := TObjectList.Create;
  FParamTargets := TList.Create;
  FStatics := TObjectList.Create;
  FStaticInForce := TXsltStringList.Create;
  FStaticInForce.CaseSensitive := True;
  FStaticExprs := TObjectList.Create;
  FModeRefs := TObjectList.Create;
  FRuleModes := TXsltStringList.Create;
  FRuleModes.CaseSensitive := True;
  FRuleModes.Sorted := True;
  FRuleModes.Duplicates := dupIgnore;
  FLibIndex := -1;
  FUses := TList.Create;
  FUseDecls := TList.Create;
  FUserFunctions := TList.Create;
  FOwnTemplates := TList.Create;
  FGlobals := TList.Create;
  FGlobalDecls := TList.Create;
  FAcceptedTemplates := TXsltStringList.Create;
  FAcceptedTemplates.CaseSensitive := True;
  FAcceptedTemplates.Sorted := True;
  FAcceptedSets := TXsltStringList.Create;
  FAcceptedSets.CaseSensitive := True;
  FAcceptedSets.Sorted := True;
  FExports := TObjectList.Create;
  FAccepted := TObjectList.Create;
  FAcceptTokens := TObjectList.Create;
  FAcceptDecls := TObjectList.Create;
  FAccumulatorDecls := TList.Create;
  FAccumulators := TList.Create;
  FOwnTypes := TList.Create;
  FFieldDecls := TObjectList.Create;
  FGiven := TObjectList.Create;
  FEnvGiven := TList.Create;
  FConstructorModules := TObjectList.Create;
  FOverrides := TObjectList.Create;
  FEnvDirect := TList.Create;
  FEnvForwarded := TList.Create;
  FReboundTemplates := TXsltStringList.Create;
  FReboundTemplates.CaseSensitive := True;
  FReboundTemplates.Sorted := True;
  FReboundTemplates.Duplicates := dupIgnore;
  FReboundSets := TXsltStringList.Create;
  FReboundSets.CaseSensitive := True;
  FReboundSets.Sorted := True;
  FReboundSets.Duplicates := dupIgnore;
end;

destructor TCompiler.Destroy;
var
  I: Integer;
begin
  for I := 0 to Integer(FCharMaps.Count) - 1 do
    FCharMaps.Objects[I].Free;
  FCharMaps.Free;
  FMapRefs.Free;
  for I := 0 to Integer(FAliases.Count) - 1 do
    FAliases.Objects[I].Free;
  FAliases.Free;
  FIterates.Free;
  FModeDecls.Free;
  FEnclosingModes.Free;
  FModeRefs.Free;
  FRuleModes.Free;
  FGlobalContextModules.Free;
  FOutputSeen.Free;
  FParamDocs.Free;
  FParamTargets.Free;
  { the values first: they may hold items of the evaluator, whose
    function items refer to the expressions }
  FInstances.Free;
  FStaticInForce.Free;
  FStatics.Free;
  FUseWhenTrue.Free;
  FUseWhenFalse.Free;
  if FTop = Self then
    FUseWhenEvaluator.Free;
  FUseWhenRules.Free;
  FUseWhenFunctions.Free;
  FUseWhenDefs.Free;
  FUseWhenTree.Free;
  FStaticExprs.Free;
  FFormatChecks.Free;
  FResultChecks.Free;
  FBaseUris.Free;
  FVarUris.Free;
  FChain.Free;
  FAllModeTemplates.Free;
  FDupTemplates.Free;
  FDupTemplateDecls.Free;
  FFunctionDecls.Free;
  FDecls.Free;
  FModules.Free;
  FReading.Free;
  FUses.Free;
  FUseDecls.Free;
  FUserFunctions.Free;
  FOwnTemplates.Free;
  FGlobals.Free;
  FGlobalDecls.Free;
  FAcceptedTemplates.Free;
  FAcceptedSets.Free;
  FExports.Free;
  FAccepted.Free;
  FAcceptTokens.Free;
  FAcceptDecls.Free;
  FAccumulatorDecls.Free;
  FAccumulators.Free;
  FOwnTypes.Free;
  FFieldDecls.Free;
  FGiven.Free;
  FEnvGiven.Free;
  FConstructorModules.Free;
  FReboundTemplates.Free;
  FReboundSets.Free;
  FEnvDirect.Free;
  FEnvForwarded.Free;
  FOverrides.Free;
  if FOwnResolver then
    FResolver.Free;
  inherited Destroy;
end;

procedure TCompiler.Fail(M: TModule; E: Integer; const Code, Msg: string);
var
  Line, Column: Integer;
begin
  Line := 0;
  Column := 0;
  if (M <> nil) and (E >= 0) then
  begin
    Line := M.LineOf(E);
    Column := M.ColumnOf(E);
  end;
  if M <> nil then
    raise ELandrixXmlXsltError.CreateXslt(xecXslt, Code, Msg, M.Uri, Line, Column)
  else
    raise ELandrixXmlXsltError.CreateXslt(xecXslt, Code, Msg, '', 0, 0);
end;

procedure TCompiler.Unsupported(M: TModule; E: Integer; const Msg: string);
begin
  raise ELandrixXmlXsltError.CreateXslt(xecUnsupported, 'FOER0000', Msg + ' is not supported', M.Uri,
    M.LineOf(E), M.ColumnOf(E));
end;

{ [xsl:]default-collation: the first URI of the list (resolved against
  the static base URI) that is recognized as a collation is the default
  collation (XTSE0125 if there is none); FOER0000 if it is not supported }
procedure TCompiler.CheckDefaultCollation(M: TModule; E: Integer; const V: TLandrixXmlUtf8);
var
  K, Start: Integer;
  W, S: TLandrixXmlUtf8;
  Collation: TLandrixXmlXPathCollation;
begin
  S := V + ' ';
  Start := 1;
  for K := 1 to Length(S) do
    if S[K] in [#9, #10, #13, ' '] then
    begin
      W := Copy(S, Start, K - Start);
      Start := K + 1;
      if W = '' then
        Continue;
      case XsltCollationKind(LandrixXmlXPathResolveUri(W, StaticBase(M, E)), FC.Xslt40, Collation) of
        0:
          Exit;
        1:
          Unsupported(M, E, 'default-collation="' + LandrixXmlUtf8ToString(W) + '"');
      end;
    end;
  Fail(M, E, 'XTSE0125', 'default-collation names no known collation: "' +
    LandrixXmlUtf8ToString(V) + '"');
end;

{ the default collation of E: the first known one of the nearest
  [xsl:]default-collation (see CheckDefaultCollation) }
function TCompiler.DefaultCollationOf(M: TModule; E: Integer): TLandrixXmlXPathCollation;
var
  A, I, K, Start: Integer;
  Xsl, Found: Boolean;
  S: TLandrixXmlUtf8;
begin
  Result := xclCodepoint;
  A := E;
  while A >= 0 do
  begin
    if M.Tree.Kind[A] = xnkElement then
    begin
      Xsl := M.Tree.NamespaceUriUtf8(A) = XsltNamespace;
      Found := False;
      S := '';
      { a shadow attribute evaluated so far (see Attr) }
      if Xsl and (Length(M.ShadowElements) > 0) and (M.ShadowAt(A, 'default-collation') >= 0) then
      begin
        S := M.ShadowValues[M.ShadowAt(A, 'default-collation')];
        Found := True;
      end
      else
        for I := A + 1 to A + M.Tree.AttributeCount[A] do
          if (M.Tree.LocalNameUtf8(I) = 'default-collation') and
            ((Xsl and (M.Tree.NamespaceUriUtf8(I) = '')) or
            (not Xsl and (M.Tree.NamespaceUriUtf8(I) = XsltNamespace))) then
          begin
            S := M.Tree.ValueUtf8(I);
            Found := True;
          end;
      if Found then
      begin
        S := S + ' ';
        Start := 1;
        for K := 1 to Length(S) do
          if S[K] in [#9, #10, #13, ' '] then
          begin
            if K > Start then
              if XsltCollationKind(LandrixXmlXPathResolveUri(Copy(S, Start, K - Start), StaticBase(M, A)),
                FC.Xslt40, Result) = 0 then
                Exit;
            Start := K + 1;
          end;
        Exit;
      end;
    end;
    A := M.Tree.Parent[A];
  end;
end;

{ an XPath error of an expression at E, as an XSLT error with E's position }
procedure TCompiler.XPathFailed(M: TModule; E: Integer; X: ELandrixXmlXPathError);
var
  Code: TLandrixXmlErrorCode;
begin
  { a limit of the parser stays a limit }
  if X.Code = xecLimit then
    Code := xecLimit
  else
    Code := xecXPath;
  raise ELandrixXmlXsltError.CreateXslt(Code, X.XPathCode, Copy(X.Message, Length(X.XPathCode) + 3, MaxInt),
    M.Uri, M.LineOf(E), M.ColumnOf(E));
end;

function TCompiler.IsXsl(M: TModule; E: Integer; const Local: TLandrixXmlUtf8): Boolean;
begin
  Result := (M.Tree.Kind[E] = xnkElement) and (M.Tree.NamespaceUriUtf8(E) = XsltNamespace) and
    ((Local = '') or (M.Tree.LocalNameUtf8(E) = Local));
end;

function TCompiler.Attr(M: TModule; E: Integer; const Local: TLandrixXmlUtf8; out Value: TLandrixXmlUtf8): Boolean;
var
  I: Integer;
begin
  Result := True;
  { while the shadow attributes are evaluated: the value of a shadow
    attribute first (afterwards the tree holds it) }
  if Length(M.ShadowElements) > 0 then
  begin
    I := M.ShadowAt(E, Local);
    if I >= 0 then
    begin
      Value := M.ShadowValues[I];
      Exit;
    end;
  end;
  for I := E + 1 to E + M.Tree.AttributeCount[E] do
    if (M.Tree.NamespaceUriUtf8(I) = '') and (M.Tree.LocalNameUtf8(I) = Local) then
    begin
      Value := M.Tree.ValueUtf8(I);
      Exit;
    end;
  Value := '';
  Result := False;
end;

function TCompiler.ReqAttr(M: TModule; E: Integer; const Local: TLandrixXmlUtf8): TLandrixXmlUtf8;
begin
  if not Attr(M, E, Local, Result) then
    Fail(M, E, 'XTSE0010', 'xsl:' + LandrixXmlUtf8ToString(M.Tree.LocalNameUtf8(E)) + ' needs the attribute ' +
      LandrixXmlUtf8ToString(Local));
end;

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

{ S with its white space collapsed: runs of tab, line feed, carriage
  return and space one space, none at the ends }
function Collapse8(const S: TLandrixXmlUtf8): TLandrixXmlUtf8;
var
  I, N: Integer;
  Space: Boolean;
begin
  Result := '';
  SetLength(Result, Length(S));
  N := 0;
  Space := False;
  for I := 1 to Length(S) do
    if S[I] in [#9, #10, #13, ' '] then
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

{ the namespaces reserved for XSLT, XPath, XML Schema and XML (XTSE0080) }
function ReservedNamespace(const Uri: TLandrixXmlUtf8): Boolean;
begin
  Result := (Uri = XsltNamespace) or (Uri = LandrixXmlNamespaceXml) or (Uri = 'http://www.w3.org/2001/XMLSchema') or
    (Uri = 'http://www.w3.org/2001/XMLSchema-instance') or (Uri = XsltErrorNamespace) or
    (Uri = LandrixXmlXPathFunctionNamespace) or (Uri = 'http://www.w3.org/2005/xpath-functions/math') or
    (Uri = 'http://www.w3.org/2005/xpath-functions/map') or (Uri = 'http://www.w3.org/2005/xpath-functions/array') or
    (Uri = 'http://www.w3.org/2000/xmlns/');
end;

{ disable-output-escaping of xsl:text and xsl:value-of: yes or no (as
  Saxon also true, 1, false and 0; XTSE0020 otherwise) }
function TCompiler.NoEscape(M: TModule; E: Integer): Boolean;
var
  V: TLandrixXmlUtf8;
begin
  Result := False;
  if not Attr(M, E, 'disable-output-escaping', V) then
    Exit;
  V := Trim8(V);
  if (V = 'yes') or (V = 'true') or (V = '1') then
    Result := True
  else if (V <> 'no') and (V <> 'false') and (V <> '0') then
    Fail(M, E, 'XTSE0020', 'disable-output-escaping is yes or no');
end;

function IsNCName8(const S: TLandrixXmlUtf8): Boolean; forward;

{ XPath 4.0: the name after the namespace URI in braces may have a prefix,
  which means nothing here; not in no namespace }
function WithoutPrefix(const Uri, Name: TLandrixXmlUtf8): TLandrixXmlUtf8;
var
  I: Integer;
begin
  Result := Name;
  I := Pos8(':', Name);
  if (I > 0) and (Trim8(Uri) <> '') and IsNCName8(Copy(Name, 1, I - 1)) then
    Result := Copy(Name, I + 1, MaxInt);
end;

function TCompiler.QNameToClark(M: TModule; E: Integer; const QName: TLandrixXmlUtf8;
  UseDefault: Boolean): TLandrixXmlUtf8;
var
  I: Integer;
  Prefix, Local, Uri, Q: TLandrixXmlUtf8;
begin
  Q := Trim8(QName);
  { an EQName of XSLT 3.0 (Q, the namespace URI in braces, the local
    name), which Saxon takes in every name attribute; the URI's white
    space collapsed as XPath does }
  if (Length(Q) > 2) and (Q[1] = 'Q') and (Q[2] = '{') then
  begin
    I := Pos8('}', Q);
    Local := Copy(Q, I + 1, Length(Q) - I);
    Uri := Copy(Q, 3, I - 3);
    if FXslt40 then
      Local := WithoutPrefix(Uri, Local);
    if (I = 0) or (Pos8('{', Uri) > 0) or not IsNCName8(Local) then
      Fail(M, E, 'XTSE0020', 'not an EQName: "' + LandrixXmlUtf8ToString(QName) + '"');
    Result := XsltClarkOf(Collapse8(Uri), Local);
    Exit;
  end;
  I := Pos8(':', Q);
  { the lexical form first: a malformed name is XTSE0020 before its prefix
    is looked up (XTSE0280), as with Saxon }
  if I > 0 then
  begin
    Prefix := Copy(Q, 1, I - 1);
    Local := Copy(Q, I + 1, Length(Q) - I);
  end
  else
  begin
    Prefix := '';
    Local := Q;
  end;
  if not IsNCName8(Local) or (I > 0) and not IsNCName8(Prefix) then
    Fail(M, E, 'XTSE0020', 'not a QName: "' + LandrixXmlUtf8ToString(QName) + '"');
  if I > 0 then
  begin
    if not M.LookupNamespace(E, Prefix, Uri) then
      Fail(M, E, 'XTSE0280', 'the prefix ' + LandrixXmlUtf8ToString(Prefix) + ' is not declared');
  end
  else
  begin
    Uri := '';
    if UseDefault then
      M.Tree.LookupNamespace(E, '', Uri);
  end;
  Result := XsltClarkOf(Uri, Local);
end;

{ the Clark name of a declared object (a template, variable, parameter,
  key, attribute set, character map or output definition): XTSE0080 in a
  reserved namespace (but for the template xsl:initial-template of XSLT
  3.0) }
function TCompiler.DeclName(M: TModule; E: Integer; const QName: TLandrixXmlUtf8): TLandrixXmlUtf8;
begin
  Result := QNameToClark(M, E, QName, False);
  if (Result = XsltClarkOf(XsltNamespace, 'initial-template')) and IsXsl(M, E, 'template') then
    Exit;
  if (Copy(Result, 1, 1) = '{') and ReservedNamespace(Copy(Result, 2, Pos8('}', Result) - 2)) then
    Fail(M, E, 'XTSE0080', 'the name "' + LandrixXmlUtf8ToString(Trim8(QName)) + '" is in a reserved namespace');
end;

{ --- modules and declarations ------------------------------------------------ }

{ XSLT 4.0: whether the module Uri is one of the level being read already
  and Include; else it is noted as one }
function TCompiler.ReadBefore(const Uri: TLandrixXmlUtf8; Include: Boolean): Boolean;
var
  I, N: Integer;
begin
  Result := False;
  if not FXslt40 or (Uri = '') then
    Exit;
  N := Integer(Length(FReadUris));
  if Include then
    for I := 0 to N - 1 do
      if (FReadLevels[I] = FLevel) and (FReadUris[I] = Uri) then
      begin
        Result := True;
        Exit;
      end;
  SetLength(FReadUris, N + 1);
  SetLength(FReadLevels, N + 1);
  FReadUris[N] := Uri;
  FReadLevels[N] := FLevel;
end;

{ the module of the xsl:include or xsl:import E; nil if it is to be
  ignored (ReadBefore) }
function TCompiler.LoadModule(M: TModule; E: Integer; const Href: TLandrixXmlUtf8): TModule;
var
  Uri: TLandrixXmlUtf8;
  Content: TStream;
  Reader: TLandrixXmlReader;
  I: Integer;
begin
  Content := nil;
  Result := nil;
  if not FResolver.Resolve(xrkStylesheet, StaticBase(M, E), Href, Uri, Content) then
    Fail(M, E, 'XTSE0165', 'the stylesheet module ' + LandrixXmlUtf8ToString(Href) + ' cannot be read');
  try
    if ReadBefore(Uri, IsXsl(M, E, 'include')) then
      Exit;
    { a cycle: the module is being included or imported already (the same
      module imported twice elsewhere is no cycle); closed by an xsl:import
      XTSE0210, by an xsl:include XTSE0180; in XSLT 4.0 there is an
      xsl:import in it: XTSE0210 }
    for I := 0 to Integer(FChain.Count) - 1 do
      if FChain[I] = LandrixXmlUtf8ToKey(Uri) then
      begin
        if FXslt40 or IsXsl(M, E, 'import') then
          Fail(M, E, 'XTSE0210', 'the module ' + LandrixXmlUtf8ToString(Uri) + ' imports itself');
        Fail(M, E, 'XTSE0180', 'the module ' + LandrixXmlUtf8ToString(Uri) + ' includes itself');
      end;
    Result := TModule.Create;
    Result.Xslt40 := FXslt40;
    Result.Tree := TLandrixXmlXPathTree.Create;
    Result.Owned := True;
    Result.Uri := Uri;
    Result.Index := Integer(FModules.Count);
    FModules.Add(Result);
    Reader := TLandrixXmlReader.Create;
    try
      try
        Reader.LoadFromStream(Content);
        Result.Tree.LoadFromReader(Reader);
      except
        on X: ELandrixXmlXsltError do
          raise;
        on X: ELandrixXmlError do
          Fail(M, E, 'XTSE0165', 'the stylesheet module ' + LandrixXmlUtf8ToString(Uri) + ' is not well-formed: ' +
            X.Message);
      end;
    finally
      Reader.Free;
    end;
    Result.Tree.BaseUri := Uri;
  finally
    Content.Free;
  end;
  CheckRoot(Result);
  CheckModule(Result);
end;

{ The modules M includes, recursively (read in tree order when use-when
  and the shadow attributes were evaluated, see PruneUseWhen). }
procedure TCompiler.LoadIncludes(M: TModule);
var
  E, C, N: Integer;
  Inc: TModule;
begin
  E := M.Tree.DocumentElement;
  C := -1;
  if not M.Simplified then
    C := M.Tree.FirstChild(E);
  while C >= 0 do
  begin
    Inc := nil;
    if IsXsl(M, C, 'include') then
      Inc := M.LoadedAt(C);
    if Inc <> nil then
    begin
      N := Integer(Length(M.IncludeElements));
      SetLength(M.IncludeElements, N + 1);
      SetLength(M.IncludeModules, N + 1);
      M.IncludeElements[N] := C;
      M.IncludeModules[N] := Inc;
      LoadIncludes(Inc);
    end;
    C := M.Tree.NextSibling[C];
  end;
end;

{ The imports of M and of the modules it includes, in declaration order
  (those of an included module at the position of its xsl:include): lower
  precedence, the later import the higher. }
procedure TCompiler.ProcessImports(M: TModule);
var
  E, C: Integer;
begin
  E := M.Tree.DocumentElement;
  C := -1;
  if not M.Simplified then
    C := M.Tree.FirstChild(E);
  while C >= 0 do
  begin
    if IsXsl(M, C, 'import') then
      Collect(M.LoadedAt(C))
    else if IsXsl(M, C, 'include') and (M.IncludedAt(C) <> nil) then
      ProcessImports(M.IncludedAt(C));
    C := M.Tree.NextSibling[C];
  end;
end;

{ The declarations of M in document order, those of an included module at
  the position of its xsl:include. }
procedure TCompiler.CollectDecls(M: TModule; Precedence: Integer);
var
  E, C, O, X: Integer;
  D, Over: TDecl;
  L: TLandrixXmlUtf8;
begin
  E := M.Tree.DocumentElement;
  if M.Simplified then
  begin
    D := TDecl.Create;
    D.Module := M;
    D.Element := E;
    D.Precedence := Precedence;
    D.Order := FNextOrder;
    D.Simplified := True;
    Inc(FNextOrder);
    FDecls.Add(D);
    Exit;
  end;
  C := M.Tree.FirstChild(E);
  while C >= 0 do
  begin
    if M.Tree.Kind[C] = xnkElement then
    begin
      if IsXsl(M, C, 'include') then
      begin
        if M.IncludedAt(C) <> nil then
          CollectDecls(M.IncludedAt(C), Precedence);
      end
      else if not IsXsl(M, C, 'import') then
      begin
        D := TDecl.Create;
        D.Module := M;
        D.Element := C;
        D.Precedence := Precedence;
        D.Order := FNextOrder;
        Inc(FNextOrder);
        FDecls.Add(D);
        { the template rules of an enclosing mode }
        if FXslt40 and IsXsl(M, C, 'mode') then
        begin
          O := M.Tree.FirstChild(C);
          while O >= 0 do
          begin
            if IsXsl(M, O, 'template') then
            begin
              Over := TDecl.Create;
              Over.Module := M;
              Over.Element := O;
              Over.Precedence := Precedence;
              Over.Order := FNextOrder;
              Over.InMode := D;
              Inc(FNextOrder);
              FDecls.Add(Over);
            end;
            O := M.Tree.NextSibling[O];
          end;
        end;
        { the declarations in its xsl:override elements (the others are
          XTSE0010, ReadUses) are the package's own too }
        if IsXsl(M, C, 'use-package') then
        begin
          O := M.Tree.FirstChild(C);
          while O >= 0 do
          begin
            if IsXsl(M, O, 'override') then
            begin
              X := M.Tree.FirstChild(O);
              while X >= 0 do
              begin
                if (M.Tree.Kind[X] = xnkElement) and (M.Tree.NamespaceUriUtf8(X) = XsltNamespace) then
                begin
                  L := M.Tree.LocalNameUtf8(X);
                  if (L = 'template') or (L = 'function') or (L = 'variable') or (L = 'param') or
                    (L = 'attribute-set') then
                  begin
                    Over := TDecl.Create;
                    Over.Module := M;
                    Over.Element := X;
                    Over.Precedence := Precedence;
                    Over.Order := FNextOrder;
                    Over.InOverride := D;
                    Inc(FNextOrder);
                    FDecls.Add(Over);
                  end;
                end;
                X := M.Tree.NextSibling[X];
              end;
            end;
            O := M.Tree.NextSibling[O];
          end;
        end;
      end;
    end
    else if (M.Tree.Kind[C] = xnkText) and (Trim8(M.Tree.ValueUtf8(C)) <> '') then
      Fail(M, E, 'XTSE0120', 'text at the top level of a stylesheet');
    C := M.Tree.NextSibling[C];
  end;
end;

{ Imports first (lower precedence), then the declarations of M and its
  includes with the next precedence. }
procedure TCompiler.Collect(M: TModule);
var
  P, Low: Integer;
begin
  LoadIncludes(M);
  { the precedences are numbered across all packages (ImportLow) }
  Low := FTop.FNextPrecedence;
  ProcessImports(M);
  P := FTop.FNextPrecedence;
  Inc(FTop.FNextPrecedence);
  if Length(FAll.ImportLow) <= P then
    SetLength(FAll.ImportLow, P + 1);
  FAll.ImportLow[P] := Low;
  CollectDecls(M, P);
end;

{ the class of a version attribute (an xs:decimal): -1 not a decimal,
  0 below 2.0 (backwards compatible processing), 1 from 2.0 to 3.0, 2
  above 3.0 (forwards compatible processing, as for Saxon, an XSLT 3.0
  processor); Xslt40: 1 up to 4.0 }
function VersionClass(const Value: TLandrixXmlUtf8; Xslt40: Boolean): Integer;
var
  S, IntPart, Frac: TLandrixXmlUtf8;
  I, Dot: Integer;
  Negative: Boolean;
begin
  Result := -1;
  S := Trim8(Value);
  Negative := False;
  if (S <> '') and ((S[1] = '+') or (S[1] = '-')) then
  begin
    Negative := S[1] = '-';
    Delete(S, 1, 1);
  end;
  Dot := 0;
  for I := 1 to Length(S) do
    if S[I] = '.' then
    begin
      if Dot > 0 then
        Exit;
      Dot := I;
    end
    else if not (S[I] in ['0'..'9']) then
      Exit;
  if (S = '') or (S = '.') then
    Exit;
  if Dot > 0 then
  begin
    IntPart := Copy(S, 1, Dot - 1);
    Frac := Copy(S, Dot + 1, MaxInt);
  end
  else
  begin
    IntPart := S;
    Frac := '';
  end;
  while (IntPart <> '') and (IntPart[1] = '0') do
    Delete(IntPart, 1, 1);
  while (Frac <> '') and (Frac[Length(Frac)] = '0') do
    Delete(Frac, Length(Frac), 1);
  if Negative or (IntPart = '') or (Length(IntPart) = 1) and (IntPart[1] < '2') then
    Result := 0
  else if (IntPart = '2') or (IntPart = '3') and ((Frac = '') or Xslt40) or
    Xslt40 and (IntPart = '4') and (Frac = '') then
    Result := 1
  else
    Result := 2;
end;

{ the version E is processed with, as written: the nearest version
  (version on an XSLT element, but the output version of xsl:output;
  xsl:version on another element); False if there is none }
function VersionText(M: TModule; E: Integer; out Value: TLandrixXmlUtf8): Boolean;
var
  N, K: Integer;
  Xsl: Boolean;
begin
  Result := False;
  N := E;
  while N >= 0 do
  begin
    if M.Tree.Kind[N] = xnkElement then
    begin
      Xsl := M.Tree.NamespaceUriUtf8(N) = XsltNamespace;
      if not (Xsl and (M.Tree.LocalNameUtf8(N) = 'output')) then
        for K := N + 1 to N + M.Tree.AttributeCount[N] do
          if (M.Tree.LocalNameUtf8(K) = 'version') and
            (Xsl and (M.Tree.NamespaceUriUtf8(K) = '') or not Xsl and (M.Tree.NamespaceUriUtf8(K) = XsltNamespace)) then
          begin
            Value := M.Tree.ValueUtf8(K);
            Result := True;
            Exit;
          end;
    end;
    N := M.Tree.Parent[N];
  end;
  { XSLT 4.0 3.7: a simplified stylesheet needs none }
  if M.Simplified and M.Xslt40 then
  begin
    Value := '4.0';
    Result := True;
  end;
end;

{ the class of the version E is processed with (see VersionClass; 1 for
  none) }
function VersionAt(M: TModule; E: Integer): Integer;
var
  V: TLandrixXmlUtf8;
begin
  Result := 1;
  if VersionText(M, E, V) then
    Result := VersionClass(V, M.Xslt40);
end;

{ whether E has a version of 4.0 or above }
function Version40(M: TModule; E: Integer): Boolean;
var
  V: TLandrixXmlUtf8;
begin
  { an earlier version is of class 0 or 1 for a 3.0 processor, but 3.1 }
  Result := M.Xslt40 and VersionText(M, E, V) and (VersionClass(V, False) = 2) and
    (Copy(Trim8(V), 1, 2) <> '3.');
end;

{ whether E is processed in forwards compatible mode (a version above
  3.0, with Xslt40 above 4.0) }
function Forwards(M: TModule; E: Integer): Boolean;
begin
  Result := VersionAt(M, E) = 2;
end;

{ whether E is processed in backwards compatible mode (a version below
  2.0): its expressions in XPath 1.0 compatibility mode }
function Backwards(M: TModule; E: Integer): Boolean;
begin
  Result := VersionAt(M, E) = 0;
end;

{ a top-level element in the XSLT namespace that is no declaration XSLT
  3.0 knows, in forwards compatible mode: ignored with its content }
function IgnoredDeclaration(M: TModule; E: Integer): Boolean;
var
  Elem: TXsltElementId;
begin
  { the children of a simplified stylesheet are instructions; a known
    declaration of a version up to the one of the processor is not
    ignored }
  Elem := XsltElementOf(M.Tree.LocalNameUtf8(E), M.Xslt40);
  Result := not M.Simplified and (M.Tree.NamespaceUriUtf8(E) = XsltNamespace) and (M.Tree.Parent[E] >= 0) and
    (M.Tree.Parent[E] = M.Tree.DocumentElement) and
    (not (xekDeclaration in XsltElements[Elem].Kinds) or
    (XsltElements[Elem].Since > XsltLanguageLevel[M.Xslt40])) and Forwards(M, E);
end;

{ the first prefix of extension-element-prefixes that is not declared
  (#default always is: Saxon takes it for no namespace; #all is a prefix
  that is not declared, as in Saxon), or '#' and the first one bound to a
  reserved namespace; '' if none }
function BadExtensionPrefix(M: TModule; E: Integer; const V: TLandrixXmlUtf8): TLandrixXmlUtf8;
var
  K, Start: Integer;
  W, U, S: TLandrixXmlUtf8;
begin
  Result := '';
  S := V + ' ';
  Start := 1;
  for K := 1 to Length(S) do
    if S[K] in [#9, #10, #13, ' '] then
    begin
      W := Copy(S, Start, K - Start);
      Start := K + 1;
      if (W = '') or (W = '#default') then
        Continue;
      if not M.Tree.LookupNamespace(E, W, U) then
      begin
        Result := W;
        Exit;
      end;
      { a reserved namespace (Saxon: XTSE0085) }
      if ReservedNamespace(U) then
      begin
        Result := '#' + W;
        Exit;
      end;
    end;
end;

{ whether the element E of the stylesheet is in an extension namespace:
  one extension-element-prefixes of E or an ancestor names (on an XSLT
  element without, on another with the XSLT namespace); #default is no
  namespace, as in Saxon, in XSLT 4.0 the default one }
function IsExtension(M: TModule; E: Integer; Xslt40: Boolean): Boolean;
var
  N, K, J, Start: Integer;
  Uri, V, W, U: TLandrixXmlUtf8;
  Xsl: Boolean;
begin
  Result := False;
  Uri := M.Tree.NamespaceUriUtf8(E);
  if Uri = XsltNamespace then
    Exit;
  N := E;
  while N >= 0 do
  begin
    if M.Tree.Kind[N] = xnkElement then
    begin
      Xsl := M.Tree.NamespaceUriUtf8(N) = XsltNamespace;
      for K := N + 1 to N + M.Tree.AttributeCount[N] do
        if (M.Tree.LocalNameUtf8(K) = 'extension-element-prefixes') and
          (Xsl and (M.Tree.NamespaceUriUtf8(K) = '') or not Xsl and (M.Tree.NamespaceUriUtf8(K) = XsltNamespace)) then
        begin
          V := M.Tree.ValueUtf8(K) + ' ';
          Start := 1;
          for J := 1 to Length(V) do
            if V[J] in [#9, #10, #13, ' '] then
            begin
              W := Copy(V, Start, J - Start);
              Start := J + 1;
              if W = '' then
                Continue;
              if W = '#default' then
              begin
                if not Xslt40 or not M.Tree.LookupNamespace(N, '', U) then
                  U := '';
              end
              else if not M.Tree.LookupNamespace(N, W, U) then
                Continue;
              if U = Uri then
              begin
                Result := True;
                Exit;
              end;
            end;
        end;
    end;
    N := M.Tree.Parent[N];
  end;
end;

{ The attributes without namespace that XSLT element Local may have
  besides the standard ones, between spaces (the element table); False
  for an element not checked here (unknown, most of those not
  implemented, or checked where it is compiled: xsl:output,
  xsl:result-document). }
function XsltElementAttributes(const Local: TLandrixXmlUtf8; Xslt40: Boolean; out List: TLandrixXmlUtf8): Boolean;
var
  Elem: TXsltElementId;
  I: Integer;
begin
  Elem := XsltElementOf(Local, Xslt40);
  List := LandrixXmlStringToUtf8(XsltElements[Elem].Attributes);
  Result := List <> '';
  if Xslt40 and Result then
    for I := Low(XsltAttributes40) to High(XsltAttributes40) do
      if XsltAttributes40[I].Element = Elem then
        List := List + LandrixXmlStringToUtf8(XsltAttributes40[I].Attributes);
end;

{ the standard attributes: without namespace on an XSLT element, in the
  XSLT namespace on a literal result element (with the four of literal
  result elements) }
function IsStandardAttribute(const L: TLandrixXmlUtf8; Literal: Boolean): Boolean;
begin
  Result := (L = 'version') or (L = 'exclude-result-prefixes') or (L = 'extension-element-prefixes') or
    (L = 'xpath-default-namespace') or (L = 'default-collation') or (L = 'default-mode') or
    (L = 'default-validation') or (L = 'expand-text') or (L = 'use-when') or
    Literal and ((L = 'use-attribute-sets') or (L = 'type') or (L = 'validation') or
    (L = 'inherit-namespaces'));
end;

{ exclude-result-prefixes: #all alone (XTSE0020), every prefix declared
  (XTSE0808), #default only with a default namespace (XTSE0809) }
procedure TCompiler.CheckExcludedPrefixes(M: TModule; E: Integer; const V: TLandrixXmlUtf8);
var
  K, Start, Count: Integer;
  S, W, U: TLandrixXmlUtf8;
  All: Boolean;
begin
  S := V + ' ';
  Start := 1;
  Count := 0;
  All := False;
  for K := 1 to Length(S) do
    if S[K] in [#9, #10, #13, ' '] then
    begin
      if K > Start then
        Inc(Count);
      if Copy(S, Start, K - Start) = '#all' then
        All := True;
      Start := K + 1;
    end;
  if All and (Count > 1) then
    Fail(M, E, 'XTSE0020', 'exclude-result-prefixes="#all" cannot be combined with other prefixes');
  Start := 1;
  for K := 1 to Length(S) do
    if S[K] in [#9, #10, #13, ' '] then
    begin
      W := Copy(S, Start, K - Start);
      Start := K + 1;
      if (W = '') or (W = '#all') then
        Continue;
      if W = '#default' then
      begin
        if not M.Tree.LookupNamespace(E, '', U) or (U = '') then
          Fail(M, E, 'XTSE0809', 'exclude-result-prefixes names #default without a default namespace');
      end
      else if not M.Tree.LookupNamespace(E, W, U) or (U = '') then
        Fail(M, E, 'XTSE0808', 'the prefix ' + LandrixXmlUtf8ToString(W) + ' of exclude-result-prefixes ' +
          'is not declared');
    end;
end;

{ The attributes every XSLT element may have (an XSLT element: E, a
  literal result element: those in the XSLT namespace), rejected if they
  ask for what is not supported. Data: E is in a user-defined data
  element, whose xsl: attributes Saxon does not check against the
  literal result element (neither are those of an extension
  instruction). }
function DisplayName(M: TModule; E: Integer): string; forward;

procedure TCompiler.CheckStandard(M: TModule; E: Integer; Data: Boolean);
var
  I: Integer;
  L, V, Bad, Allowed: TLandrixXmlUtf8;
  Xsl, Known, Inherit: Boolean;
begin
  Xsl := M.Tree.NamespaceUriUtf8(E) = XsltNamespace;
  Allowed := '';
  Known := Xsl and XsltElementAttributes(M.Tree.LocalNameUtf8(E), FXslt40, Allowed);
  { inherit-namespaces counts on xsl:copy, xsl:element and a literal
    result element only: elsewhere (a user-defined data element, an
    extension instruction, an XSLT element in forwards compatible
    processing that does not define it) it is ignored, as by Saxon }
  if Xsl then
    Inherit := (M.Tree.LocalNameUtf8(E) = 'copy') or (M.Tree.LocalNameUtf8(E) = 'element')
  else
    Inherit := not Data and not IsExtension(M, E, FXslt40);
  for I := E + 1 to E + M.Tree.AttributeCount[E] do
  begin
    if Xsl then
    begin
      if (M.Tree.NamespaceUriUtf8(I) = XsltNamespace) and not Forwards(M, E) then
        Fail(M, E, 'XTSE0090', 'an XSLT element has no attribute in the XSLT namespace (' +
          LandrixXmlUtf8ToString(M.Tree.PrefixUtf8(I)) + ':' + LandrixXmlUtf8ToString(M.Tree.LocalNameUtf8(I)) + ')');
      if M.Tree.NamespaceUriUtf8(I) <> '' then
        Continue;
      L := M.Tree.LocalNameUtf8(I);
      { static on a variable or parameter that is not a declaration (Saxon:
        any value) }
      if (L = 'static') and (IsXsl(M, E, 'variable') or IsXsl(M, E, 'param')) and
        (M.Simplified or (M.Tree.Parent[E] <> M.Tree.DocumentElement)) and not Forwards(M, E) then
        Fail(M, E, 'XTSE0090', DisplayName(M, E) + ' has the attribute static only as a declaration');
      { visibility on a variable that is no component }
      if (L = 'visibility') and IsXsl(M, E, 'variable') and not Forwards(M, E) and
        (M.Simplified or (M.Tree.Parent[E] <> M.Tree.DocumentElement) and not IsXsl(M, M.Tree.Parent[E], 'override')) then
        Fail(M, E, 'XTSE0090', 'a local variable has no attribute visibility');
      { an attribute the element does not define (Saxon checks every
        element; forwards compatible processing ignores it) }
      if Known and not IsStandardAttribute(L, False) and (Pos8(' ' + L + ' ', Allowed) = 0) and
        not Forwards(M, E) then
        Fail(M, E, 'XTSE0090', 'xsl:' + LandrixXmlUtf8ToString(M.Tree.LocalNameUtf8(E)) + ' has no attribute ' +
          LandrixXmlUtf8ToString(L));
      { forwards compatible processing: an attribute the element does not
        define is ignored, also its value (type, validation) }
      if not IsStandardAttribute(L, False) and (not Known or (Pos8(' ' + L + ' ', Allowed) = 0)) and
        Forwards(M, E) then
        Continue;
    end
    else if M.Tree.NamespaceUriUtf8(I) <> XsltNamespace then
      Continue
    else if not Data and not IsStandardAttribute(M.Tree.LocalNameUtf8(I), True) and not IsExtension(M, E, FXslt40) then
    begin
      { forwards compatible processing: ignored, also its value (as for an
        XSLT element) }
      if Forwards(M, E) then
        Continue;
      Fail(M, E, 'XTSE0805', 'a literal result element has no attribute xsl:' +
        LandrixXmlUtf8ToString(M.Tree.LocalNameUtf8(I)));
    end;
    L := M.Tree.LocalNameUtf8(I);
    V := Trim8(M.Tree.ValueUtf8(I));
    if L = 'default-collation' then
      CheckDefaultCollation(M, E, V);
    if ((L = 'expand-text') or (L = 'inherit-namespaces') and Inherit) and (V <> 'yes') and
      (V <> 'no') and (V <> 'true') and (V <> 'false') and (V <> '1') and (V <> '0') then
      Fail(M, E, 'XTSE0020', LandrixXmlUtf8ToString(L) + '="' + LandrixXmlUtf8ToString(V) +
        '" is neither yes nor no');
    { #unnamed or a mode name (EQName): XTSE0020, XTSE0280 (not in a
      user-defined data element, as in Saxon); a mode of the stylesheet
      (with the mode="#all" rules), a reference to it in a package; made
      when the bodies are compiled (CompileBodies: it may be one accepted
      from a used package) }
    if (L = 'default-mode') and not Data then
    begin
      if V = '#unnamed' then
        DefaultModeRef(M, E, '')
      else
        DefaultModeRef(M, E, ModeName(M, E, V));
    end;
    if (L = 'default-validation') or (L = 'input-type-annotations') or
      { inherit-namespaces="no" in any spelling }
      ((L = 'inherit-namespaces') and Inherit and ((V = 'no') or (V = 'false') or (V = '0'))) or
      ((L = 'validation') and (V <> 'strip') and (V <> 'preserve')) or (L = 'type') then
      Unsupported(M, E, LandrixXmlUtf8ToString(L) + '="' + LandrixXmlUtf8ToString(V) + '"');
    if L = 'extension-element-prefixes' then
    begin
      Bad := BadExtensionPrefix(M, E, V);
      if Copy(Bad, 1, 1) = '#' then
        Fail(M, E, 'XTSE0085', 'extension-element-prefixes names a reserved namespace (prefix ' +
          LandrixXmlUtf8ToString(Copy(Bad, 2, MaxInt)) + ')')
      else if Bad <> '' then
        Fail(M, E, 'XTSE1430', 'the prefix ' + LandrixXmlUtf8ToString(Bad) + ' of extension-element-prefixes ' +
          'is not declared');
    end;
    { also in forwards compatible processing (Saxon) }
    if (L = 'exclude-result-prefixes') and not Data then
      CheckExcludedPrefixes(M, E, V);
    if (L = 'version') and not (Xsl and IsXsl(M, E, 'output')) then
      case VersionClass(V, FXslt40) of
        -1:
          Fail(M, E, 'XTSE0110', 'the version "' + LandrixXmlUtf8ToString(V) + '" is not a number');
      else
        { below 2.0 backwards compatible, 2.0 and 3.0 by the rules of XSLT
          3.0, above forwards compatible }
      end;
  end;
end;

function PreservesSpace(T: TLandrixXmlXPathTree; N: Integer): Boolean; forward;

{ True if a pattern branch is nothing but an element name: its expanded
  name. An undeclared prefix is left to the pattern compiler. }
function TCompiler.PlainNameTest(M: TModule; E: Integer; const Branch: TLandrixXmlUtf8;
  out Uri, Local: TLandrixXmlUtf8): Boolean;
var
  P: Integer;
  Prefix: TLandrixXmlUtf8;
begin
  Result := False;
  Uri := '';
  Local := Trim8(Branch);
  P := Pos8(':', Local);
  if P = 0 then
  begin
    Result := IsNCName8(Local);
    if Result then
    begin
      Uri := XPathDefaultNamespace(M, E);
      { XSLT 4.0: any namespace, which is not one name }
      if FXslt40 and (Uri = '##any') then
        Result := False;
    end;
    Exit;
  end;
  Prefix := Copy(Local, 1, P - 1);
  Local := Copy(Local, P + 1, MaxInt);
  if not IsNCName8(Prefix) or not IsNCName8(Local) then
    Exit;
  if Prefix = 'xml' then
  begin
    Uri := 'http://www.w3.org/XML/1998/namespace';
    Result := True;
  end
  else
    Result := M.LookupNamespace(E, Prefix, Uri) and (Uri <> '');
end;

{ the default element/type namespace of the XPath expressions of E: the
  [xsl:]xpath-default-namespace of E or of the nearest ancestor that has
  one ('' for none) }
function TCompiler.XPathDefaultNamespace(M: TModule; E: Integer): TLandrixXmlUtf8;
var
  A, I: Integer;
  Xsl: Boolean;
begin
  Result := '';
  A := E;
  while A >= 0 do
  begin
    if M.Tree.Kind[A] = xnkElement then
    begin
      Xsl := M.Tree.NamespaceUriUtf8(A) = XsltNamespace;
      { a shadow attribute evaluated so far (see Attr) }
      if Xsl and (Length(M.ShadowElements) > 0) and (M.ShadowAt(A, 'xpath-default-namespace') >= 0) then
      begin
        Result := Trim8(M.ShadowValues[M.ShadowAt(A, 'xpath-default-namespace')]);
        Exit;
      end;
      for I := A + 1 to A + M.Tree.AttributeCount[A] do
        if (M.Tree.LocalNameUtf8(I) = 'xpath-default-namespace') and
          ((Xsl and (M.Tree.NamespaceUriUtf8(I) = '')) or
          (not Xsl and (M.Tree.NamespaceUriUtf8(I) = XsltNamespace))) then
        begin
          { an xs:anyURI: white space collapsed (Saxon) }
          Result := Trim8(M.Tree.ValueUtf8(I));
          Exit;
        end;
    end;
    A := M.Tree.Parent[A];
  end;
end;

{ the static base URI of E: the module's URI with the xml:base
  attributes of E and its ancestors applied, outermost first }
function TCompiler.StaticBase(M: TModule; E: Integer): TLandrixXmlUtf8;
var
  Bases: TLandrixXmlUtf8Array;
  A, I, N: Integer;
begin
  Bases := nil;
  N := 0;
  A := E;
  while A >= 0 do
  begin
    if M.Tree.Kind[A] = xnkElement then
      for I := A + 1 to A + M.Tree.AttributeCount[A] do
        if (M.Tree.NamespaceUriUtf8(I) = LandrixXmlNamespaceXml) and (M.Tree.LocalNameUtf8(I) = 'base') then
        begin
          SetLength(Bases, N + 1);
          Bases[N] := M.Tree.ValueUtf8(I);
          Inc(N);
        end;
    A := M.Tree.Parent[A];
  end;
  Result := M.Uri;
  for I := N - 1 downto 0 do
    Result := LandrixXmlXPathResolveUri(Bases[I], Result);
end;

{ the index of the functions with E's static base URI (doc(),
  unparsed-text() and the others): the module's, or one xml:base gives
  (registered by AddModuleFunctions) }
function TCompiler.BaseIndex(M: TModule; E: Integer): Integer;
var
  B: TLandrixXmlUtf8;
begin
  { the package's modules, then its xml:base URIs, from FModuleBase }
  Result := FModuleBase + M.Index;
  if E < 0 then
    Exit;
  B := StaticBase(M, E);
  if B = M.Uri then
    Exit;
  Result := FBaseUris.IndexOf(LandrixXmlUtf8ToKey(B));
  if Result < 0 then
    Result := FModuleBase + M.Index
  else
    Inc(Result, FModuleBase + Integer(FModules.Count));
end;

function TCompiler.HasXmlBase(M: TModule; E: Integer): Boolean;
var
  A: Integer;
begin
  Result := True;
  for A := E + 1 to E + M.Tree.AttributeCount[E] do
    if (M.Tree.NamespaceUriUtf8(A) = LandrixXmlNamespaceXml) and (M.Tree.LocalNameUtf8(A) = 'base') then
      Exit;
  Result := False;
end;

function OnlyComments(const S: TLandrixXmlUtf8): Boolean; forward;

{ The evaluator of the static expressions (made on first use): an empty
  tree and the definitions of the XSLT functions it answers. }
procedure TCompiler.StartUseWhen;
const
  { the signatures of the functions below as function items (as at run
    time, see XsltSignatures), by tag }
  Signatures: array[0..9] of string = (
    'function(xs:string) as xs:string',
    'function(xs:string) as xs:boolean',
    'function(xs:string, xs:integer) as xs:boolean',
    'function(xs:string) as xs:boolean',
    'function(xs:string) as xs:boolean',
    'function() as xs:QName*',
    'function() as xs:string',
    'function(node()?) as xs:string',
    'function(item()*) as item()*',
    'function(item()*) as item()*');
  { XSLT 4.0: a name is also an xs:QName, the arity may be empty }
  Signatures40: array[0..4] of string = (
    'function((xs:string | xs:QName)) as xs:string',
    'function((xs:string | xs:QName)) as xs:boolean',
    'function((xs:string | xs:QName), xs:integer?) as xs:boolean',
    'function((xs:string | xs:QName)) as xs:boolean',
    'function((xs:string | xs:QName)) as xs:boolean');
var
  Ctx: TLandrixXmlXPathStaticContext;
  I, J, N: Integer;
  Text: string;
  Def: TLandrixXmlXPathFunctionDef;
  T: TLandrixXmlXPathSequenceType;
begin
  if FUseWhenEvaluator <> nil then
    Exit;
  { one for all packages: the value a package gives to a static parameter
    of another one may have nodes }
  if FTop <> Self then
  begin
    FTop.StartUseWhen;
    FUseWhenEvaluator := FTop.FUseWhenEvaluator;
    Exit;
  end;
  FUseWhenTree := TLandrixXmlXPathTree.Create;
  FUseWhenEvaluator := TLandrixXmlXPathEvaluator.Create(FUseWhenTree);
  FUseWhenDefs := TObjectList.Create;
  FUseWhenFunctions := TList.Create;
  Ctx := TLandrixXmlXPathStaticContext.Create;
  try
    Ctx.Profile := FProfile;
    if FXslt40 then
    begin
      FUseWhenRules := TLandrixXmlXPathExpression.Create('()', Ctx);
      FUseWhenEvaluator.HostExpression := FUseWhenRules;
      FUseWhenEvaluator.HostProperties := XsltSystemPropertyItems(True);
    end;
    for I := Low(Signatures) to High(Signatures) do
    begin
      Def := TLandrixXmlXPathFunctionDef.Create;
      Def.Host := UseWhenHost;
      Def.Tag := I;
      FUseWhenDefs.Add(Def);
      FUseWhenFunctions.Add(Def);
      { the parameter and result types (a function test on a
        reference such as system-property#1) }
      Text := Signatures[I];
      if FXslt40 and (I <= High(Signatures40)) then
        Text := Signatures40[I];
      T := LandrixXmlXPathParseSequenceType(LandrixXmlStringToUtf8(Text), Ctx);
      N := LandrixXmlXPathTypePartCount(T) - 1;
      SetLength(Def.ParamTypes, N);
      for J := 0 to N - 1 do
        Def.ParamTypes[J] := LandrixXmlXPathTypePart(T, J);
      Def.ResultType := LandrixXmlXPathTypePart(T, N);
    end;
  finally
    Ctx.Free;
  end;
  FUseWhenEvaluator.Functions := FUseWhenFunctions;
  FUseWhenTrue := TLandrixXmlXPathExpression.Create('true()', nil);
  FUseWhenFalse := TLandrixXmlXPathExpression.Create('false()', nil);
end;

{ XSLT 4.0: the parameters of the form with Arity parameters of the XSLT
  function Name, for keyword arguments; nil for one that XPath has too
  (the parser knows those) }
function XsltFunctionParams(const Name: string; Arity: Integer): TLandrixXmlXPathUserParams;
const
  Names: array[0..17] of string = ('key,key-name,key-value,top', 'document,uri-sequence,options',
    'regex-group,group', 'copy-of,input', 'snapshot,input', 'current-merge-group,source',
    'system-property,name', 'function-available,name,arity', 'element-available,name', 'type-available,name',
    'stream-available,uri', 'unparsed-entity-uri,entity-name,doc', 'unparsed-entity-public-id,entity-name,doc',
    'accumulator-before,name', 'accumulator-after,name', 'apply-templates,select,options',
    'map-for-key,key-name,top', 'character-map,name');
var
  I, K, P: Integer;
  S: string;
begin
  Result := nil;
  if Arity = 0 then
    Exit;
  for I := Low(Names) to High(Names) do
    if Copy(Names[I], 1, Length(Name) + 1) = Name + ',' then
    begin
      S := Copy(Names[I], Length(Name) + 2, MaxInt) + ',';
      SetLength(Result, Arity);
      for K := 0 to Arity - 1 do
      begin
        P := Pos(',', S);
        Result[K].NamespaceUri := '';
        Result[K].LocalName := LandrixXmlStringToUtf8(Copy(S, 1, P - 1));
        Result[K].DefaultFunction := -1;
        S := Copy(S, P + 1, MaxInt);
      end;
      Exit;
    end;
end;

{ The value of the static expression Text on element E (XSLT 3.0 9.7:
  use-when, the select of a static variable, a shadow attribute):
  evaluated with the namespaces of E, no context item, the static
  variables met before E in stylesheet tree order (those in force) and
  the functions of XPath and XSLT (system-property(),
  function-available(), element-available(), type-available(),
  available-system-properties() and generate-id() answer here; the
  other ones of XSLT raise an error when called); an
  error in it is a static error with its code. Keep: the expression is
  kept (a function item in the value refers to it). }
function TCompiler.StaticEvaluate(M: TModule; E: Integer; const Text: TLandrixXmlUtf8;
  Keep: Boolean): TLandrixXmlXPathSequence;
var
  Ctx: TLandrixXmlXPathStaticContext;
  Prefixes, Names: TLandrixXmlUtf8Array;
  Uri: TLandrixXmlUtf8;
  I, N: Integer;
  Expr: TLandrixXmlXPathExpression;
  Focus: TLandrixXmlXPathFocus;

  procedure Declare(const Name: string; Arity: Integer);
  var
    K: Integer;
  begin
    K := Ctx.DeclareFunction(LandrixXmlXPathFunctionNamespace, LandrixXmlStringToUtf8(Name), Arity);
    if FXslt40 then
      Ctx.SetFunctionParams(K, XsltFunctionParams(Name, Arity));
  end;

begin
  Result := LandrixXmlXPathEmpty;
  Names := nil;
  StartUseWhen;
  Expr := nil;
  Ctx := TLandrixXmlXPathStaticContext.Create;
  try
    Ctx.Profile := FProfile;
    { XSLT predeclares neither xs nor fn (as NewContext) }
    Ctx.AddNamespace('xs', '');
    Ctx.AddNamespace('fn', '');
    Prefixes := M.InScopePrefixes(E);
    for I := 0 to Integer(Length(Prefixes)) - 1 do
      if (Prefixes[I] <> 'xml') and M.LookupNamespace(E, Prefixes[I], Uri) and (Uri <> '') then
      begin
        if Prefixes[I] <> '' then
          Ctx.AddNamespace(Prefixes[I], Uri);
        Ctx.AddNamespace('#ns:' + Prefixes[I], Uri);
      end;
    if FXslt40 then
      BindEmptyPrefix(Ctx);
    { the static variables in force, named by their expanded names (see
      NewContext), in slots 0, 1, ... }
    N := Integer(FStaticInForce.Count);
    SetLength(Names, N);
    for I := 0 to N - 1 do
      Names[I] := VarName(TStaticVar(FStaticInForce.Objects[I]).Name);
    for I := 0 to Integer(FVarUris.Count) - 1 do
      Ctx.AddNamespace('#v' + LandrixXmlStringToUtf8(IntToStr(I)), LandrixXmlKeyToUtf8(FVarUris[I]));
    for I := 0 to N - 1 do
      Ctx.DeclareVariable(Names[I]);
    { in the order of the definitions (their tags) }
    Declare('system-property', 1);
    Declare('function-available', 1);
    Declare('function-available', 2);
    Declare('element-available', 1);
    Declare('type-available', 1);
    Ctx.DeclareFunction(LandrixXmlXPathFunctionNamespace, 'available-system-properties', 0);
    Ctx.SetFunctionFlags(Ctx.DeclareFunction(LandrixXmlXPathFunctionNamespace, 'generate-id', 0), [xffFocus]);
    Ctx.DeclareFunction(LandrixXmlXPathFunctionNamespace, 'generate-id', 1);
    Ctx.DeclareFunction(ExslCommonNamespace, 'node-set', 1);
    Ctx.DeclareFunction(MsxslNamespace, 'node-set', 1);
    Ctx.DefaultElementNamespace := XPathDefaultNamespace(M, E);
    Ctx.BaseUri := StaticBase(M, E);
    FUseWhenEvaluator.SetGlobalCount(N);
    for I := 0 to N - 1 do
      FUseWhenEvaluator.BindOwnValue(I, TStaticVar(FStaticInForce.Objects[I]).Value);
    try
      Expr := TLandrixXmlXPathExpression.Create(Text, Ctx);
      Focus.Node := -1;
      Focus.Item := LandrixXmlXPathEmpty;
      Focus.Position := 0;
      Focus.Size := 0;
      Result := FUseWhenEvaluator.EvaluateInFocus(Expr, Focus);
    except
      on X: ELandrixXmlXPathError do
        XPathFailed(M, E, X);
    end;
  finally
    if Keep and (Expr <> nil) then
      FTop.FStaticExprs.Add(Expr)
    else
      Expr.Free;
    Ctx.Free;
  end;
end;

{ The value of use-when="Text" on element E (XSLT 3.0 3.13.1): the
  effective boolean value of the static expression. }
function TCompiler.UseWhen(M: TModule; E: Integer; const Text: TLandrixXmlUtf8): Boolean;
var
  V: TLandrixXmlXPathSequence;
begin
  Result := True;
  V := StaticEvaluate(M, E, Text, False);
  try
    Result := FUseWhenEvaluator.EffectiveBoolean(V);
  except
    on X: ELandrixXmlXPathError do
      XPathFailed(M, E, X);
  end;
end;

{ The effective value of the value template Text of a shadow attribute
  of E (XSLT 3.0 3.13.2): each variable part a static expression, its
  value atomized and joined with spaces; an empty one (white space and
  comments only) is a zero-length string (XSLT 3.0 5.6). }
function TCompiler.StaticAvt(M: TModule; E: Integer; const Text: TLandrixXmlUtf8): TLandrixXmlUtf8;
var
  Parts: TLandrixXmlUtf8Array;
  Kinds: TLandrixXmlXPathIntArray;
  Error: string;
  I, J: Integer;
  V: TLandrixXmlXPathSequence;
begin
  Result := '';
  SplitValueTemplate(Text, FXslt40, Parts, Kinds, Error);
  for I := 0 to Integer(Length(Parts)) - 1 do
    if Kinds[I] = 0 then
      Result := Result + Parts[I]
    else if not OnlyComments(Parts[I]) then
    begin
      V := StaticEvaluate(M, E, Parts[I], False);
      try
        V := FUseWhenEvaluator.DataOf(V);
        for J := 0 to V.Count - 1 do
        begin
          if J > 0 then
            Result := Result + ' ';
          Result := Result + FUseWhenEvaluator.ItemString(V.Items[J]);
        end;
      except
        on X: ELandrixXmlXPathError do
          XPathFailed(M, E, X);
      end;
    end;
  if Error = 'XTSE0350' then
    Fail(M, E, 'XTSE0350', 'an attribute value template without "}"')
  else if Error <> '' then
    Fail(M, E, 'XTSE0370', 'a single "}" in an attribute value template');
end;

{ the index of a supplied static parameter, -1 if none is supplied }
function TCompiler.SuppliedIndex(const Name: TLandrixXmlUtf8): Integer;
var
  I: Integer;
begin
  for I := 0 to Integer(Length(FSuppliedNames)) - 1 do
    if FSuppliedNames[I] = Name then
    begin
      Result := I;
      Exit;
    end;
  Result := -1;
end;

{ the value of the supplied static parameter K at load time: a string as
  xs:untypedAtomic, an expression evaluated as at run time (Saxon
  profile, no focus, the namespaces xml, xs and fn) }
function TCompiler.SuppliedStatic(M: TModule; E: Integer; K: Integer): TLandrixXmlXPathSequence;
var
  It: TLandrixXmlXPathItem;
  Ctx: TLandrixXmlXPathStaticContext;
  X: TLandrixXmlXPathExpression;
  Focus: TLandrixXmlXPathFocus;
begin
  StartUseWhen;
  Result := LandrixXmlXPathEmpty;
  if FSuppliedKinds[K] = 0 then
  begin
    It.Kind := xikUntypedAtomic;
    It.Node := -1;
    It.Bits := 0;
    It.Text := FSuppliedValues[K];
    It.Payload := nil;
    LandrixXmlXPathAppend(Result, It);
    Exit;
  end;
  Ctx := TLandrixXmlXPathStaticContext.Create;
  try
    Ctx.Profile := FProfile;
    try
      X := TLandrixXmlXPathExpression.Create(FSuppliedValues[K], Ctx);
      FTop.FStaticExprs.Add(X);
      Focus.Node := -1;
      Focus.Item := LandrixXmlXPathEmpty;
      Focus.Position := 0;
      Focus.Size := 0;
      FUseWhenEvaluator.SetGlobalCount(0);
      Result := FUseWhenEvaluator.EvaluateInFocus(X, Focus);
    except
      on Y: ELandrixXmlXPathError do
        XPathFailed(M, E, Y);
    end;
  finally
    Ctx.Free;
  end;
end;

{ whether two static declarations of a name are consistent (XSLT 3.0
  9.6): both variables or both parameters, and unless both parameters
  have a supplied value the same values without function items (maps and
  arrays are function items too); the specification asks for identical
  values (F&O 3.0), checked here with deep-equal(), which also accepts
  equal values of other types and distinct nodes with the same content }
function TCompiler.StaticConsistent(A, B: TStaticVar): Boolean;
var
  Ctx: TLandrixXmlXPathStaticContext;
  X: TLandrixXmlXPathExpression;
  Focus: TLandrixXmlXPathFocus;
  I: Integer;
begin
  Result := A.IsParam = B.IsParam;
  if not Result or (A.Supplied and B.Supplied) then
    Exit;
  Result := False;
  for I := 0 to A.Value.Count - 1 do
    if A.Value.Items[I].Kind in LandrixXmlXPathFunctionItemKinds + [xikJNode] then
      Exit;
  for I := 0 to B.Value.Count - 1 do
    if B.Value.Items[I].Kind in LandrixXmlXPathFunctionItemKinds + [xikJNode] then
      Exit;
  StartUseWhen;
  X := nil;
  Ctx := TLandrixXmlXPathStaticContext.Create;
  try
    Ctx.Profile := FProfile;
    Ctx.DeclareVariable('a');
    Ctx.DeclareVariable('b');
    try
      X := TLandrixXmlXPathExpression.Create('deep-equal($a, $b)', Ctx);
      FUseWhenEvaluator.SetGlobalCount(2);
      FUseWhenEvaluator.BindOwnValue(0, A.Value);
      FUseWhenEvaluator.BindOwnValue(1, B.Value);
      Focus.Node := -1;
      Focus.Item := LandrixXmlXPathEmpty;
      Focus.Position := 0;
      Focus.Size := 0;
      Result := FUseWhenEvaluator.EffectiveBoolean(FUseWhenEvaluator.EvaluateInFocus(X, Focus));
    except
      on ELandrixXmlXPathError do
        Result := False;
    end;
  finally
    X.Free;
    Ctx.Free;
  end;
end;

{ A top-level xsl:variable or xsl:param met in stylesheet tree order: if
  it is static (XSLT 3.0 9.6), its checks, its value at load time (the
  supplied value of a parameter, else its select, converted to its type)
  and its entry as the static variable in force. Content: 0 none, 1
  white space only, 2 other content (elements or text). }
procedure TCompiler.DeclareStatic(M: TModule; E: Integer; Content: Integer);
var
  S, V, Sel, Name: TLandrixXmlUtf8;
  Kind: string;
  IsParam, HasSelect, Required, HasAs: Boolean;
  T: TLandrixXmlXPathSequenceType;
  Value: TLandrixXmlXPathSequence;
  K, I: Integer;
  SV, Old: TStaticVar;
  Given: TObject;
  Code, TypeCode: string;
begin
  Value := LandrixXmlXPathEmpty;
  if not Attr(M, E, 'static', S) then
    Exit;
  S := Trim8(S);
  if (S = 'no') or (S = 'false') or (S = '0') then
    Exit;
  if (S <> 'yes') and (S <> 'true') and (S <> '1') then
    Fail(M, E, 'XTSE0020', 'static="' + LandrixXmlUtf8ToString(S) + '" is neither yes nor no');
  IsParam := IsXsl(M, E, 'param');
  Kind := 'xsl:variable';
  if IsParam then
    Kind := 'xsl:param';
  if not IsParam and Attr(M, E, 'visibility', V) and (Trim8(V) <> 'private') then
    Fail(M, E, 'XTSE0020', 'a static variable must be private');
  HasSelect := Attr(M, E, 'select', Sel);
  if not IsParam and not HasSelect then
    Fail(M, E, 'XTSE0010', 'a static variable needs a select attribute');
  { content (white space, comments and elements use-when leaves out do
    not count): besides the select attribute XTSE0620 (as for any
    variable), else XTSE0010 }
  if HasSelect and (Content = 2) then
    Fail(M, E, 'XTSE0620', 'an ' + Kind + ' with a select attribute must be empty');
  if Content = 2 then
    Fail(M, E, 'XTSE0010', 'a static ' + Kind + ' must have no content');
  Name := DeclName(M, E, ReqAttr(M, E, 'name'));
  Required := False;
  if IsParam and Attr(M, E, 'required', V) then
  begin
    V := Trim8(V);
    Required := (V = 'yes') or (V = 'true') or (V = '1');
  end;
  if Required and HasSelect then
    Fail(M, E, 'XTSE0010', 'a required parameter has no select attribute');
  HasAs := Attr(M, E, 'as', V) and ParseTypeText(M, E, V, nil, T);
  K := -1;
  Given := nil;
  if IsParam then
  begin
    K := SuppliedIndex(Name);
    Given := GivenFor(Name);
  end;
  if (K >= 0) and (Given <> nil) then
    TCompiler(TGivenParam(Given).User).Fail(TGivenParam(Given).Decl.Module, TGivenParam(Given).Decl.Element, 'XTSE3013',
      'the static parameter $' + LandrixXmlUtf8ToString(Name) + ' has a value already');
  if (K < 0) and (Given = nil) and Required then
    Fail(M, E, 'XTDE0050', 'no value is supplied for the required static parameter $' +
      LandrixXmlUtf8ToString(Name));
  if (K >= 0) or (Given <> nil) or HasSelect then
  begin
    if Given <> nil then
      Value := TCompiler(TGivenParam(Given).User).GivenStatic(Given)
    else if K >= 0 then
      Value := SuppliedStatic(M, E, K)
    else
      Value := StaticEvaluate(M, E, Sel, True);
    { converted as the value of a global variable or parameter that is
      not static: a value that does not match the type is XTTE0590 for a
      parameter (also its default, XSLT 3.0 9.2.1) and XTTE0570 for a
      variable (9.1). Saxon difference: static-value-type }
    if HasAs then
    begin
      StartUseWhen;
      TypeCode := 'XTTE0570';
      if IsParam then
        TypeCode := 'XTTE0590';
      try
        Value := FUseWhenEvaluator.ConvertSequence(Value, T, '$' + LandrixXmlUtf8ToString(Name));
      except
        on X: ELandrixXmlXPathError do
        begin
          if X.Code = xecLimit then
            raise;
          Code := TypeCode;
          if (X is ELandrixXmlXPathCoercionError) or (X.XPathCode = 'FOTY0013') then
            Code := X.XPathCode;
          Fail(M, E, Code, Copy(X.Message, Length(X.XPathCode) + 3, MaxInt));
        end;
      end;
    end;
  end
  else if HasAs then
  begin
    StartUseWhen;
    try
      Value := FUseWhenEvaluator.ConvertSequence(LandrixXmlXPathEmpty, T, '$' + LandrixXmlUtf8ToString(Name));
    except
      { a parameter without a default whose type needs a value is
        implicitly mandatory (XSLT 3.0 9.2.2), so XTDE0050 as with
        required="yes" (2.3.2). Saxon difference: implicitly-mandatory }
      on X: ELandrixXmlXPathError do
      begin
        if X.Code = xecLimit then
          raise;
        Fail(M, E, 'XTDE0050', 'the parameter $' + LandrixXmlUtf8ToString(Name) + ' needs a value: ' +
          Copy(X.Message, Length(X.XPathCode) + 3, MaxInt));
      end;
    end;
  end
  else
    Value := LandrixXmlXPathStringItem('');
  SV := TStaticVar.Create;
  FStatics.Add(SV);
  SV.Name := Name;
  SV.IsParam := IsParam;
  SV.Supplied := (K >= 0) or (Given <> nil);
  SV.Level := FLevel;
  SV.Value := Value;
  I := FStaticInForce.IndexOf(LandrixXmlUtf8ToKey(Name));
  if I < 0 then
  begin
    FStaticInForce.AddObject(LandrixXmlUtf8ToKey(Name), SV);
    Exit;
  end;
  Old := TStaticVar(FStaticInForce.Objects[I]);
  { the same level: two declarations of one import precedence (XTSE0630
    when the globals are compiled, unless one of a higher precedence
    overrides them); an open level: the declaration in force has the
    higher precedence and stays; a level read already: the new
    declaration has the higher precedence and must be consistent with
    the one before it (XTSE3450) }
  if (Old.Level = FLevel) or FLevelOpen[Old.Level] then
    Exit;
  if not StaticConsistent(Old, SV) then
    Fail(M, E, 'XTSE3450', 'the static ' + Kind + ' $' + LandrixXmlUtf8ToString(Name) +
      ' is inconsistent with a declaration of lower import precedence before it');
  FStaticInForce.Objects[I] := SV;
end;

{ A top-level xsl:include or xsl:import of M met in stylesheet tree
  order: the module read (with its use-when and shadow attributes
  evaluated) and kept for LoadIncludes and ProcessImports; an import
  starts a new stylesheet level. }
procedure TCompiler.LoadAt(M: TModule; E: Integer);
var
  Href: TLandrixXmlUtf8;
  Sub: TModule;
  Saved, N: Integer;
  Import: Boolean;
begin
  Href := ReqAttr(M, E, 'href');
  Import := IsXsl(M, E, 'import');
  Saved := FLevel;
  if Import then
  begin
    N := Integer(Length(FLevelOpen));
    SetLength(FLevelOpen, N + 1);
    FLevelOpen[N] := True;
    FLevel := N;
  end;
  Sub := LoadModule(M, E, Href);
  if Import then
    FLevelOpen[FLevel] := False;
  FLevel := Saved;
  if Sub = nil then
    Exit;
  N := Integer(Length(M.LoadedElements));
  SetLength(M.LoadedElements, N + 1);
  SetLength(M.LoadedModules, N + 1);
  M.LoadedElements[N] := E;
  M.LoadedModules[N] := Sub;
end;

function TCompiler.UseWhenHost(Evaluator: TLandrixXmlXPathEvaluator; Def: TLandrixXmlXPathFunctionDef;
  const Args: array of TLandrixXmlXPathSequence; const Focus: TLandrixXmlXPathFocus): TLandrixXmlXPathSequence;
var
  Uri, Local: TLandrixXmlUtf8;
  I: Integer;
  Found: Boolean;
  V, Arg0, Arg1: TLandrixXmlXPathSequence;
begin
  { the arguments one by one (FPC 3.2.2 hints at an open array otherwise) }
  Arg0 := LandrixXmlXPathEmpty;
  Arg1 := LandrixXmlXPathEmpty;
  if High(Args) >= 0 then
    Arg0 := Args[0];
  if High(Args) >= 1 then
    Arg1 := Args[1];
  case Def.Tag of
    0:
      begin
        XsltNameArgument(Evaluator, Arg0, 'XTDE1390', 'system-property()', '', Uri, Local);
        { XSLT 3.0 10.4: a processor that disables xsl:evaluate at run
          time only answers yes here }
        Result := LandrixXmlXPathStringItem(XsltSystemProperty(Uri, Local, True, FXslt40));
        Exit;
      end;
    3:
      begin
        XsltNameArgument(Evaluator, Arg0, 'XTDE1440', 'element-available()', '#', Uri, Local);
        Found := (Uri = XsltNamespace) and XsltElementAvailable(Local, True, FXslt40);
      end;
    4:
      Found := XsltTypeAvailable(Evaluator, Arg0, FXslt40);
    5:
      begin
        Result := XsltAvailableSystemProperties(FXslt40);
        Exit;
      end;
    8, 9:
      begin
        { node-set() }
        Result := Arg0;
        Exit;
      end;
    6, 7:
      begin
        { generate-id(): the number of the node }
        I := Focus.Node;
        if Def.Tag = 7 then
        begin
          V := Evaluator.ConvertSequence(Arg0, LandrixXmlXPathParseSequenceType('node()?', nil), 'generate-id()');
          if V.Count = 0 then
          begin
            Result := LandrixXmlXPathStringItem('');
            Exit;
          end;
          if V.Items[0].Kind = xikJNode then
          begin
            Result := LandrixXmlXPathStringItem(Evaluator.JNodeId(V.Items[0]));
            Exit;
          end;
          I := V.Items[0].Node;
        end
        else if (I < 0) and (Focus.Item.Count = 0) then
          raise ELandrixXmlXPathError.CreateXPath('XPDY0002', 'generate-id(): there is no context item')
        else if (I < 0) and (Focus.Item.Count = 1) and (Focus.Item.Items[0].Kind = xikJNode) then
        begin
          Result := LandrixXmlXPathStringItem(Evaluator.JNodeId(Focus.Item.Items[0]));
          Exit;
        end
        else if I < 0 then
          raise ELandrixXmlXPathError.CreateXPath('XPTY0004', 'generate-id(): the context item is no node');
        Result := LandrixXmlXPathStringItem('n' + LandrixXmlStringToUtf8(IntToStr(I)));
        Exit;
      end;
  else
    XsltNameArgument(Evaluator, Arg0, 'XTDE1400', 'function-available()', LandrixXmlXPathFunctionNamespace,
      Uri, Local);
    if Def.Tag = 2 then
      Found := XsltFunctionAvailable(Evaluator, FC, Uri, Local, XsltArityArgument(Evaluator, Arg1))
    else
      Found := XsltFunctionAvailable(Evaluator, FC, Uri, Local, -1);
  end;
  if Found then
    Result := Evaluator.EvaluateInFocus(FUseWhenTrue, Focus)
  else
    Result := Evaluator.EvaluateInFocus(FUseWhenFalse, Focus);
end;

{ fixed-namespaces of the outermost element (XSLT 4.0 3.6.1) }
procedure TCompiler.LoadFixed(M: TModule);
const
  Standard: array[0..8] of string = ('xsl', 'xml', 'xs', 'xsi', 'fn', 'math', 'map', 'array', 'err');
var
  E, P, I, Start: Integer;
  V, T, Uri: TLandrixXmlUtf8;

  procedure Bad(const Why: string);
  begin
    Fail(M, E, 'XTSE0122', 'fixed-namespaces: "' + LandrixXmlUtf8ToString(T) + '" ' + Why);
  end;

  procedure Bind(const Prefix, Uri: TLandrixXmlUtf8);
  begin
    if (Prefix = 'xmlns') or ((Prefix = 'xml') <> (Uri = LandrixXmlNamespaceXml)) then
      Bad('must not bind this prefix or namespace');
    if Prefix <> 'xml' then
      M.BindFixed(Prefix, Uri);
  end;

  { a binding of the outermost element, or the conventional one }
  function Named(const Prefix: TLandrixXmlUtf8): Boolean;
  var
    U: TLandrixXmlUtf8;
  begin
    Result := True;
    if M.Tree.LookupNamespace(E, Prefix, U) and (U <> '') then
      Bind(Prefix, U)
    else if Prefix = 'xsl' then
      Bind(Prefix, XsltNamespace)
    else if Prefix = 'xs' then
      Bind(Prefix, 'http://www.w3.org/2001/XMLSchema')
    else if Prefix = 'xsi' then
      Bind(Prefix, 'http://www.w3.org/2001/XMLSchema-instance')
    else if Prefix = 'fn' then
      Bind(Prefix, LandrixXmlXPathFunctionNamespace)
    else if (Prefix = 'math') or (Prefix = 'map') or (Prefix = 'array') then
      Bind(Prefix, LandrixXmlXPathFunctionNamespace + '/' + Prefix)
    else if Prefix = 'err' then
      Bind(Prefix, XsltErrorNamespace)
    else
      Result := Prefix = 'xml';
  end;

  { the namespaces of the outermost element of the document T }
  procedure FromDocument;
  var
    Content: TStream;
    Reader: TLandrixXmlReader;
    Tree: TLandrixXmlXPathTree;
    Prefixes: TLandrixXmlUtf8Array;
    K: Integer;
  begin
    Content := nil;
    if not FResolver.Resolve(xrkStylesheet, StaticBase(M, E), T, Uri, Content) then
      Bad('is no prefix, and there is no document with this URI');
    Reader := nil;
    Tree := nil;
    try
      Reader := TLandrixXmlReader.Create;
      Tree := TLandrixXmlXPathTree.Create;
      try
        Reader.LoadFromStream(Content);
        Tree.LoadFromReader(Reader);
      except
        on X: ELandrixXmlError do
          Bad('is not well-formed: ' + X.Message);
      end;
      Prefixes := Tree.InScopePrefixesUtf8(Tree.DocumentElement);
      for K := 0 to Integer(Length(Prefixes)) - 1 do
        if (Prefixes[K] <> '') and Tree.LookupNamespace(Tree.DocumentElement, Prefixes[K], Uri) and (Uri <> '') then
          Bind(Prefixes[K], Uri);
    finally
      Tree.Free;
      Reader.Free;
      Content.Free;
    end;
  end;

begin
  E := M.Tree.DocumentElement;
  M.HasFixed := False;
  M.FixedPrefixes := nil;
  M.FixedUris := nil;
  if not FXslt40 or M.Simplified or not Attr(M, E, 'fixed-namespaces', V) then
    Exit;
  V := Collapse8(V) + ' ';
  Start := 1;
  for P := 1 to Length(V) do
    if V[P] = ' ' then
    begin
      T := Copy(V, Start, P - Start);
      Start := P + 1;
      if T = '' then
        Continue;
      I := Pos8('=', T);
      if T = '#standard' then
      begin
        for I := Low(Standard) to High(Standard) do
          Named(LandrixXmlStringToUtf8(Standard[I]));
      end
      else if IsNCName8(T) and Named(T) then
        { bound }
      else if (I > 1) and IsNCName8(Copy(T, 1, I - 1)) and (I < Length(T)) then
        Bind(Copy(T, 1, I - 1), Copy(T, I + 1, MaxInt))
      else
        FromDocument;
    end;
  M.HasFixed := True;
end;

{ The preprocessing of a module (XSLT 3.0 3.13) in stylesheet tree order:
  the shadow attributes of its XSLT elements (outside user-defined data
  elements) evaluated, the elements whose use-when is false left out
  (with their content; for the xsl:stylesheet element its content), the
  modules of its top-level xsl:include and xsl:import elements read at
  their places (see LoadAt) and its static variables and parameters
  evaluated where they are declared (see DeclareStatic). If anything
  changed, the module gets a copy of the tree with the shadow values in
  place of the attributes they stand for and the positions of the
  original nodes in Lines and Columns. }
procedure TCompiler.PruneUseWhen(M: TModule);
var
  Excluded: array of Boolean;
  NewIndex: array of Integer;
  Any: Boolean;
  T: TLandrixXmlXPathTree;
  Root: Integer;

  { the shadow attributes of the XSLT element I: _use-when alone (it
    decides whether the others count) or the others }
  procedure Shadows(I: Integer; UseWhenOnly: Boolean);
  var
    A, N: Integer;
    L, V: TLandrixXmlUtf8;
  begin
    for A := I + 1 to I + M.Tree.AttributeCount[I] do
    begin
      if M.Tree.NamespaceUriUtf8(A) <> '' then
        Continue;
      L := M.Tree.LocalNameUtf8(A);
      { two underscores are no shadow attribute (an unknown attribute) }
      if (Length(L) < 2) or (L[1] <> '_') or (L[2] = '_') or ((L = '_use-when') <> UseWhenOnly) then
        Continue;
      V := StaticAvt(M, I, M.Tree.ValueUtf8(A));
      N := Integer(Length(M.ShadowElements));
      SetLength(M.ShadowElements, N + 1);
      SetLength(M.ShadowNames, N + 1);
      SetLength(M.ShadowValues, N + 1);
      M.ShadowElements[N] := I;
      M.ShadowNames[N] := Copy(L, 2, MaxInt);
      M.ShadowValues[N] := V;
      Any := True;
    end;
  end;

  { an xsl:note (XSLT 4.0 3.11.2): removed as a comment is }
  function IsNote(I: Integer): Boolean;
  begin
    Result := FXslt40 and (I <> Root) and (M.Tree.Kind[I] = xnkElement) and IsXsl(M, I, 'note');
  end;

  procedure Mark(I: Integer; Data: Boolean);
  var
    C, A, Content: Integer;
    Xsl, Top: Boolean;
    V: TLandrixXmlUtf8;
    Statics: TStringList;
  begin
    Xsl := M.Tree.NamespaceUriUtf8(I) = XsltNamespace;
    Top := not M.Simplified and (M.Tree.Parent[I] = Root);
    { ignored with its attributes in forwards compatible processing }
    if Top and IgnoredDeclaration(M, I) or IsNote(I) then
    begin
      Excluded[I] := True;
      Any := True;
      Exit;
    end;
    { a user-defined data element: its XSLT elements are no instructions
      (no shadow attributes) }
    if Top and not Xsl then
      Data := True;
    if Xsl and not Data then
      Shadows(I, True);
    if Xsl then
    begin
      if Attr(M, I, 'use-when', V) and not UseWhen(M, I, V) then
        Excluded[I] := True;
    end
    else
      for A := I + 1 to I + M.Tree.AttributeCount[I] do
        if (M.Tree.LocalNameUtf8(A) = 'use-when') and (M.Tree.NamespaceUriUtf8(A) = XsltNamespace) and
          not UseWhen(M, I, M.Tree.ValueUtf8(A)) then
          Excluded[I] := True;
    if Excluded[I] then
    begin
      Any := True;
      if I <> Root then
        Exit;
    end;
    if Xsl and not Data then
      Shadows(I, False);
    if (I = Root) and (M.ShadowAt(I, 'fixed-namespaces') >= 0) then
      LoadFixed(M);
    if Excluded[I] then
      Exit;
    if Top and Xsl and (IsXsl(M, I, 'include') or IsXsl(M, I, 'import')) then
      LoadAt(M, I);
    Content := 0;
    C := M.Tree.FirstChild(I);
    while C >= 0 do
    begin
      if M.Tree.Kind[C] = xnkElement then
      begin
        Mark(C, Data);
        if not Excluded[C] then
          Content := 2;
      end
      else if (M.Tree.Kind[C] = xnkText) and (Content = 0) then
      begin
        Content := 1;
        if Trim8(M.Tree.ValueUtf8(C)) <> '' then
          Content := 2;
      end
      else if (M.Tree.Kind[C] = xnkText) and (Trim8(M.Tree.ValueUtf8(C)) <> '') then
        Content := 2;
      C := M.Tree.NextSibling[C];
    end;
    { after its content: a static variable is not in scope in its own
      declaration }
    if Top and (IsXsl(M, I, 'variable') or IsXsl(M, I, 'param')) then
      DeclareStatic(M, I, Content);
    if Top and FXslt40 and IsXsl(M, I, 'use-package') then
    begin
      if M.UseStatics = nil then
        M.UseStatics := TObjectList.Create;
      Statics := TXsltStringList.Create;
      M.UseStatics.Add(Statics);
      Statics.CaseSensitive := True;
      Statics.AddStrings(FStaticInForce);
    end;
  end;

  procedure Note(I: Integer);
  var
    N: Integer;
  begin
    N := T.Count - 1;
    if N >= Length(M.Lines) then
    begin
      SetLength(M.Lines, 2 * N + 64);
      SetLength(M.Columns, 2 * N + 64);
    end;
    M.Lines[N] := M.Tree.Line[I];
    M.Columns[N] := M.Tree.Column[I];
  end;

  procedure Copy1(I: Integer);
  var
    C, A, K, Before, D, Last: Integer;
    Prefixes, Uris: TLandrixXmlUtf8Array;
    S: TLandrixXmlUtf8;
    Drop: Boolean;
  begin
    Prefixes := nil;
    Uris := nil;
    case M.Tree.Kind[I] of
      xnkElement:
        begin
          T.BuildStartElement(M.Tree.NamespaceUriUtf8(I), M.Tree.PrefixUtf8(I), M.Tree.LocalNameUtf8(I));
          Note(I);
          NewIndex[I] := T.Count - 1;
          M.Tree.GetDeclarations(I, Prefixes, Uris);
          for K := 0 to Integer(Length(Prefixes)) - 1 do
            T.BuildNamespace(Prefixes[K], Uris[K]);
          for A := I + 1 to I + M.Tree.AttributeCount[I] do
          begin
            S := M.Tree.LocalNameUtf8(A);
            if M.Tree.NamespaceUriUtf8(A) = '' then
            begin
              { a shadow attribute: its value under the name it stands
                for; the attribute it replaces is left out }
              K := -1;
              if (S <> '') and (S[1] = '_') then
                K := M.ShadowAt(I, Copy(S, 2, MaxInt));
              if K >= 0 then
              begin
                T.BuildAttribute('', '', M.ShadowNames[K], M.ShadowValues[K]);
                Note(A);
                Continue;
              end;
              if M.ShadowAt(I, S) >= 0 then
                Continue;
            end;
            T.BuildAttribute(M.Tree.NamespaceUriUtf8(A), M.Tree.PrefixUtf8(A), S, M.Tree.ValueUtf8(A));
            Note(A);
          end;
          if not Excluded[I] then
          begin
            C := M.Tree.FirstChild(I);
            while C >= 0 do
            begin
              if (M.Tree.Kind[C] = xnkElement) and not IsNote(C) then
              begin
                if not Excluded[C] then
                  Copy1(C);
                C := M.Tree.NextSibling[C];
                Continue;
              end;
              { a run of text, comments and processing instructions up to
                the next element: white space is stripped before elements
                are left out (as Saxon does), so a run of white space goes
                here, not after its neighbours are merged }
              S := '';
              Last := C;
              D := C;
              while (D >= 0) and ((M.Tree.Kind[D] <> xnkElement) or IsNote(D)) do
              begin
                if M.Tree.Kind[D] = xnkText then
                  S := S + M.Tree.ValueUtf8(D);
                Last := D;
                D := M.Tree.NextSibling[D];
              end;
              Drop := (Trim8(S) = '') and not IsXsl(M, I, 'text') and not PreservesSpace(M.Tree, Last);
              while C >= 0 do
              begin
                if not (Drop and (M.Tree.Kind[C] = xnkText)) and not IsNote(C) then
                  Copy1(C);
                if C = Last then
                  Break;
                C := M.Tree.NextSibling[C];
              end;
              C := D;
            end;
          end;
          T.BuildEndElement;
        end;
      xnkText:
        begin
          Before := T.Count;
          T.BuildText(M.Tree.ValueUtf8(I));
          if T.Count > Before then
            Note(I);
        end;
      xnkComment:
        begin
          T.BuildComment(M.Tree.ValueUtf8(I));
          Note(I);
        end;
      xnkProcessingInstruction:
        begin
          T.BuildProcessingInstruction(M.Tree.LocalNameUtf8(I), M.Tree.ValueUtf8(I));
          Note(I);
        end;
    else
      { attributes come with their element; the document node is not copied }
    end;
  end;

var
  C, I: Integer;
begin
  Excluded := nil;
  NewIndex := nil;
  Root := M.Tree.DocumentElement;
  if Root < 0 then
    Exit;
  SetLength(Excluded, M.Tree.Count);
  Any := False;
  { the module is read: an xsl:include or xsl:import of it in it is a
    cycle (see LoadModule) }
  FChain.Add(LandrixXmlUtf8ToKey(M.Uri));
  try
    Mark(Root, False);
  finally
    FChain.Delete(FChain.Count - 1);
  end;
  if not Any then
    Exit;
  SetLength(NewIndex, M.Tree.Count);
  T := TLandrixXmlXPathTree.Create;
  try
    M.Lines := nil;
    M.Columns := nil;
    T.BeginBuild(True);
    SetLength(M.Lines, 64);
    SetLength(M.Columns, 64);
    M.Lines[0] := 0;
    M.Columns[0] := 0;
    C := M.Tree.FirstChild(0);
    while C >= 0 do
    begin
      Copy1(C);
      C := M.Tree.NextSibling[C];
    end;
    T.EndBuild;
    T.BaseUri := M.Tree.BaseUri;
  except
    T.Free;
    M.Lines := nil;
    M.Columns := nil;
    raise;
  end;
  SetLength(M.Lines, T.Count);
  SetLength(M.Columns, T.Count);
  if M.Owned then
    M.Tree.Free;
  M.Tree := T;
  M.Owned := True;
  { the shadow values are in the tree now; the modules read by element of
    the copy }
  M.ShadowElements := nil;
  M.ShadowNames := nil;
  M.ShadowValues := nil;
  for I := 0 to Integer(Length(M.LoadedElements)) - 1 do
    M.LoadedElements[I] := NewIndex[M.LoadedElements[I]];
end;

{ whether E has content besides white space, comments and processing
  instructions (white space xml:space keeps counts) }
function HasContent(M: TModule; E: Integer): Boolean;
var
  C: Integer;
begin
  Result := True;
  C := M.Tree.FirstChild(E);
  while C >= 0 do
  begin
    if (M.Tree.Kind[C] = xnkElement) or (M.Tree.Kind[C] = xnkText) and
      ((Trim8(M.Tree.ValueUtf8(C)) <> '') or PreservesSpace(M.Tree, C)) then
      Exit;
    C := M.Tree.NextSibling[C];
  end;
  Result := False;
end;

{ The component E, declared abstract, has no content besides parameters
  and xsl:context-item (XTSE0010), a variable neither content nor select
  (XTSE0620) }
procedure TCompiler.CheckAbstract(M: TModule; E: Integer; Variable: Boolean);
var
  C: Integer;
  V: TLandrixXmlUtf8;
begin
  if Variable then
  begin
    if Attr(M, E, 'select', V) or HasContent(M, E) then
      Fail(M, E, 'XTSE0620', 'the abstract ' + DisplayName(M, E) + ' has a value');
    Exit;
  end;
  C := M.Tree.FirstChild(E);
  while C >= 0 do
  begin
    if not IsXsl(M, C, 'param') and not IsXsl(M, C, 'context-item') and ((M.Tree.Kind[C] = xnkElement) or
      (M.Tree.Kind[C] = xnkText) and ((Trim8(M.Tree.ValueUtf8(C)) <> '') or PreservesSpace(M.Tree, C))) then
      Fail(M, E, 'XTSE0010', 'the abstract ' + DisplayName(M, E) + ' has content');
    C := M.Tree.NextSibling[C];
  end;
end;

{ the number of leading xsl:param children of the xsl:function E, its
  arity (a later xsl:param is XTSE0010 when the body is compiled) }
function FunctionArity(M: TModule; E: Integer): Integer;
var
  C: Integer;
begin
  Result := 0;
  C := M.Tree.FirstChild(E);
  while C >= 0 do
  begin
    if M.Tree.Kind[C] = xnkElement then
    begin
      if (M.Tree.NamespaceUriUtf8(C) <> XsltNamespace) or (M.Tree.LocalNameUtf8(C) <> 'param') then
        Exit;
      Inc(Result);
    end
    else if (M.Tree.Kind[C] = xnkText) and (Trim8(M.Tree.ValueUtf8(C)) <> '') then
      Exit;
    C := M.Tree.NextSibling[C];
  end;
end;

{ the name of an element of the stylesheet for a message }
function DisplayName(M: TModule; E: Integer): string;
begin
  if M.Tree.NamespaceUriUtf8(E) = XsltNamespace then
    Result := 'xsl:' + LandrixXmlUtf8ToString(M.Tree.LocalNameUtf8(E))
  else
    Result := LandrixXmlUtf8ToString(M.Tree.LocalNameUtf8(E));
end;

{ CheckStandard for every element of a module (also those the compiler
  never looks at as instructions, such as xsl:when or xsl:param);
  XTSE0130 and XTSE0260 for its top-level elements }
procedure TCompiler.CheckModule(M: TModule);
var
  I, DataEnd: Integer;
begin
  LoadFixed(M);
  PruneUseWhen(M);
  DataEnd := -1;
  I := 0;
  while I < M.Tree.Count do
  begin
    if M.Tree.Kind[I] = xnkElement then
    begin
      { a user-defined data element (a top-level element in another
        namespace): XSLT elements in it are no instructions (XSLT 2.0
        3.6.2); its own elements are checked (xsl:version, as Saxon) }
      if not M.Simplified and (M.Tree.Parent[I] = M.Tree.DocumentElement) and
        (M.Tree.NamespaceUriUtf8(I) <> XsltNamespace) and (M.Tree.NamespaceUriUtf8(I) <> '') then
      begin
        if M.Tree.NextSibling[I] >= 0 then
          DataEnd := M.Tree.NextSibling[I]
        else
          DataEnd := M.Tree.Count;
      end;
      if (I < DataEnd) and (M.Tree.NamespaceUriUtf8(I) = XsltNamespace) then
      begin
        Inc(I);
        Continue;
      end;
      if IgnoredDeclaration(M, I) then
      begin
        if M.Tree.NextSibling[I] >= 0 then
          I := M.Tree.NextSibling[I]
        else
          I := M.Tree.Count;
        Continue;
      end;
      CheckStandard(M, I, I < DataEnd);
    end;
    Inc(I);
  end;
  if M.Simplified then
    Exit;
  I := M.Tree.FirstChild(M.Tree.DocumentElement);
  while I >= 0 do
  begin
    if M.Tree.Kind[I] = xnkElement then
    begin
      { a top-level element in no namespace: XTSE0130 }
      if M.Tree.NamespaceUriUtf8(I) = '' then
        Fail(M, I, 'XTSE0130', 'the top-level element ' + LandrixXmlUtf8ToString(M.Tree.LocalNameUtf8(I)) +
          ' is in no namespace');
      { declarations that must be empty (xsl:mode is checked where it is
        compiled; xsl:namespace-alias with content is accepted, as Saxon) }
      if (IsXsl(M, I, 'include') or IsXsl(M, I, 'import') or IsXsl(M, I, 'strip-space') or
        IsXsl(M, I, 'preserve-space') or IsXsl(M, I, 'output') or IsXsl(M, I, 'decimal-format')) and
        HasContent(M, I) then
        Fail(M, I, 'XTSE0260', DisplayName(M, I) + ' must be empty');
    end;
    I := M.Tree.NextSibling[I];
  end;
end;

{ the Clark name of a mode name: a QName (no default namespace) or an
  EQName (Q, the URI in braces with its white space collapsed, the local
  name); XTSE0020 if it is neither (#unnamed, #default too), XTSE0280 for
  an undeclared prefix, XTSE0080 for a reserved namespace }
function TCompiler.ModeName(M: TModule; E: Integer; const Value: TLandrixXmlUtf8): TLandrixXmlUtf8;
var
  V, Uri, Local: TLandrixXmlUtf8;
  K: Integer;
begin
  V := Trim8(Value);
  if Copy(V, 1, 2) = 'Q{' then
  begin
    K := Pos8('}', V);
    Local := Copy(V, K + 1, MaxInt);
    if FXslt40 and (K > 0) then
      Local := WithoutPrefix(Copy(V, 3, K - 3), Local);
    if (K = 0) or not IsNCName8(Local) or (Pos8('{', Copy(V, 3, K - 3)) > 0) then
      Fail(M, E, 'XTSE0020', 'not a mode name: "' + LandrixXmlUtf8ToString(Value) + '"');
    Uri := Collapse8(Copy(V, 3, K - 3));
    Result := XsltClarkOf(Uri, Local);
  end
  else
  begin
    Result := QNameToClark(M, E, V, False);
    Uri := '';
    if Copy(Result, 1, 1) = '{' then
      Uri := Copy(Result, 2, Pos8('}', Result) - 2);
  end;
  if ReservedNamespace(Uri) then
    Fail(M, E, 'XTSE0080', 'a mode in a reserved namespace: "' + LandrixXmlUtf8ToString(Value) + '"');
end;

{ the default mode at E: the [xsl:]default-mode of E or of the nearest
  ancestor that has one (default-mode on an XSLT element, xsl:default-mode
  on another), '' (the unnamed mode) for #unnamed or none }
function TCompiler.DefaultModeOf(M: TModule; E: Integer): TLandrixXmlUtf8;
var
  A, I: Integer;
  Xsl: Boolean;
  V: TLandrixXmlUtf8;
begin
  Result := '';
  A := E;
  while A >= 0 do
  begin
    if M.Tree.Kind[A] = xnkElement then
    begin
      Xsl := M.Tree.NamespaceUriUtf8(A) = XsltNamespace;
      { in an enclosing mode that mode }
      if M.Xslt40 and Xsl and (A <> E) and (M.Tree.LocalNameUtf8(A) = 'mode') and Attr(M, A, 'name', V) then
      begin
        Result := ModeName(M, A, V);
        Exit;
      end;
      for I := A + 1 to A + M.Tree.AttributeCount[A] do
        if (M.Tree.LocalNameUtf8(I) = 'default-mode') and
          (Xsl and (M.Tree.NamespaceUriUtf8(I) = '') or not Xsl and (M.Tree.NamespaceUriUtf8(I) = XsltNamespace)) then
        begin
          V := Trim8(M.Tree.ValueUtf8(I));
          if V <> '#unnamed' then
            Result := ModeName(M, A, V);
          Exit;
        end;
    end;
    A := M.Tree.Parent[A];
  end;
end;

{ an attribute of an xsl:mode declaration, normalized: white space
  trimmed, a boolean as yes or no (XTSE0020 for another value), the names
  of use-accumulators sorted }
function TCompiler.ModeDeclValue(D: TDecl; const Local: TLandrixXmlUtf8; out Value: TLandrixXmlUtf8): Boolean;
var
  V: TLandrixXmlUtf8;

  procedure Check(const Allowed: string);
  begin
    if (V = '') or (Pos8(' ', V) > 0) or (Pos(' ' + LandrixXmlUtf8ToString(V) + ' ', ' ' + Allowed + ' ') = 0) then
      Fail(D.Module, D.Element, 'XTSE0020', 'xsl:mode ' + LandrixXmlUtf8ToString(Local) + ' is one of ' + Allowed +
        ', not "' + LandrixXmlUtf8ToString(V) + '"');
  end;

begin
  Result := Attr(D.Module, D.Element, Local, V);
  if not Result then
    Exit;
  V := Trim8(V);
  if (Local = 'streamable') or (Local = 'warning-on-no-match') or (Local = 'warning-on-multiple-match') or
    (Local = 'copy-namespaces') or (Local = 'typed') and (V <> 'strict') and (V <> 'lax') and (V <> 'unspecified') then
  begin
    if YesNoAttr(D.Module, D.Element, Local) then
      V := 'yes'
    else
      V := 'no';
  end
  else if Local = 'on-no-match' then
    Check('deep-copy shallow-copy deep-skip shallow-skip text-only-copy fail')
  else if Local = 'on-multiple-match' then
    Check('use-last fail')
  else if Local = 'visibility' then
    Check('public private final')
  else if Local = 'use-accumulators' then
    V := UseAccumulators(D.Module, D.Element, V);
  Value := V;
end;

{ The enclosing modes (XSLT 4.0 6.8.5), xsl:mode declarations with
  xsl:template children: XTSE4005 without a name; XTSE4010 for a child
  with a name or mode or without a match attribute; XTSE4015 for a
  default-mode, on the xsl:mode or a child, that is another mode;
  XTSE4025 for another xsl:mode of the name and import precedence. Their
  names go to FEnclosingModes, for XTSE4020 (AddRules). }
procedure TCompiler.CheckEnclosingModes;
var
  I, J: Integer;
  D, Other: TDecl;
  M: TModule;
  Name, V: TLandrixXmlUtf8;

  procedure CheckDefault(E: Integer);
  var
    W, Given: TLandrixXmlUtf8;
  begin
    if not Attr(M, E, 'default-mode', W) then
      Exit;
    Given := '';
    if Trim8(W) <> '#unnamed' then
      Given := ModeName(M, E, Trim8(W));
    if Given <> Name then
      Fail(M, E, 'XTSE4015', 'the default-mode in an enclosing mode is that mode, not "' +
        LandrixXmlUtf8ToString(W) + '"');
  end;

begin
  for I := 0 to Integer(FDecls.Count) - 1 do
  begin
    D := TDecl(FDecls[I]);
    if D.InMode = nil then
      Continue;
    M := D.Module;
    if not Attr(M, D.InMode.Element, 'name', V) then
      Fail(M, D.InMode.Element, 'XTSE4005', 'an xsl:mode with xsl:template children needs a name');
    Name := ModeName(M, D.InMode.Element, V);
    if Attr(M, D.Element, 'name', V) or Attr(M, D.Element, 'mode', V) or not Attr(M, D.Element, 'match', V) then
      Fail(M, D.Element, 'XTSE4010', 'xsl:template in xsl:mode has a match attribute and neither name nor mode');
    CheckDefault(D.InMode.Element);
    CheckDefault(D.Element);
    if TDecl(FDecls[I - 1]) <> D.InMode then
      Continue;
    { the first child: the mode itself }
    FEnclosingModes.Add(LandrixXmlUtf8ToKey(Name));
    for J := 0 to Integer(FDecls.Count) - 1 do
    begin
      Other := TDecl(FDecls[J]);
      if (Other <> D.InMode) and (Other.Precedence = D.Precedence) and not Other.Simplified and
        IsXsl(Other.Module, Other.Element, 'mode') and Attr(Other.Module, Other.Element, 'name', V) and
        (ModeName(Other.Module, Other.Element, V) = Name) then
        Fail(Other.Module, Other.Element, 'XTSE4025', 'the mode ' + LandrixXmlUtf8ToString(Name) +
          ' with xsl:template children is declared twice');
    end;
  end;
end;

{ The xsl:mode declarations (XSLT 3.0): each attribute of a mode from the
  declaration of the highest import precedence that has it (XTSE0545 for
  two of that precedence with different values, except streamable, which
  changes nothing here: nothing is streamed; use-accumulators is compared
  as the set of names). An xsl:mode is empty (XTSE0260, white
  space xml:space keeps counts); the unnamed mode is private (XTSE0020).
  An initial mode must not say visibility="private" (Saxon; the default
  visibility does not restrict it); typed="strict" is typed="yes" without
  a schema, as in Saxon HE. }
{ XTSE4040: a template rule of a mode with as whose own as is no subtype
  of that (XSLT 4.0 6.8.4) }
procedure TCompiler.CheckModeType(Mode: TXsltMode; Rule: TXsltRule);
begin
  if Mode.HasAs and Rule.Template.HasAs and not LandrixXmlXPathTypeWithin(Rule.Template.AsType, Mode.AsType) then
    raise ELandrixXmlXsltError.CreateXslt(xecXslt, 'XTSE4040', 'the type of the template rule is no subtype of ' +
      'that of the mode "' + LandrixXmlUtf8ToString(Mode.Name) + '"', Rule.Template.Module, Rule.Template.Line,
      Rule.Template.Column);
end;

{ whether TextA at the declaration A and TextB at B are one sequence type }
function TCompiler.SameTypeText(A: TDecl; const TextA: TLandrixXmlUtf8; B: TDecl; const TextB: TLandrixXmlUtf8): Boolean;
var
  TypeA, TypeB: TLandrixXmlXPathSequenceType;
begin
  ParseTypeText(A.Module, A.Element, TextA, nil, TypeA);
  ParseTypeText(B.Module, B.Element, TextB, nil, TypeB);
  Result := LandrixXmlXPathTypesIdentical(TypeA, TypeB);
end;

procedure TCompiler.CompileModes;
const
  { the last two: XSLT 4.0 }
  AttrCount = 10;
  AttrNames: array[0..AttrCount - 1] of string = ('streamable', 'use-accumulators', 'on-no-match',
    'on-multiple-match', 'warning-on-no-match', 'warning-on-multiple-match', 'typed', 'visibility', 'as',
    'copy-namespaces');
var
  I, J, K, C: Integer;
  D, E2: TDecl;
  Name, V: TLandrixXmlUtf8;
  Names: TXsltStringList;
  Done: array of Boolean;
  Mode: TXsltMode;
  Values: array[0..AttrCount - 1] of TLandrixXmlUtf8;
  Precs: array[0..AttrCount - 1] of Integer;
  Conflicts, Winners: array[0..AttrCount - 1] of TDecl;
  Last: Integer;
begin
  Done := nil;
  Last := AttrCount - 1;
  if not FXslt40 then
    Dec(Last, 2);
  Names := TXsltStringList.Create;
  try
    SetLength(Done, FModeDecls.Count);
    { the name of each declaration, checked in declaration order }
    for I := 0 to Integer(FModeDecls.Count) - 1 do
    begin
      D := TDecl(FModeDecls[I]);
      C := D.Module.Tree.FirstChild(D.Element);
      while C >= 0 do
      begin
        if FXslt40 and IsXsl(D.Module, C, 'template') then
          { a rule of an enclosing mode }
        else if (D.Module.Tree.Kind[C] = xnkElement) or (D.Module.Tree.Kind[C] = xnkText) and
          ((Trim8(D.Module.Tree.ValueUtf8(C)) <> '') or PreservesSpace(D.Module.Tree, C)) then
        begin
          if FXslt40 then
            Fail(D.Module, D.Element, 'XTSE0010', 'xsl:mode has xsl:template children only');
          Fail(D.Module, D.Element, 'XTSE0260', 'xsl:mode is empty');
        end;
        C := D.Module.Tree.NextSibling[C];
      end;
      Name := '';
      if Attr(D.Module, D.Element, 'name', V) then
        Name := ModeName(D.Module, D.Element, V);
      { a mode accepted from a used package (XSLT 3.0 3.5.4) }
      if (Name <> '') and FC.AcceptedModes.Find(LandrixXmlUtf8ToKey(Name), J) then
        Fail(D.Module, D.Element, 'XTSE3050', 'the mode ' + LandrixXmlUtf8ToString(Name) +
          ' is accepted from a used package and cannot be declared again');
      Names.Add(LandrixXmlUtf8ToKey(Name));
      if (Name = '') and Attr(D.Module, D.Element, 'visibility', V) and (Trim8(V) <> 'private') then
        Fail(D.Module, D.Element, 'XTSE0020', 'the unnamed mode is private');
      for K := 0 to Last do
        ModeDeclValue(D, LandrixXmlStringToUtf8(AttrNames[K]), V);
    end;
    for I := 0 to Integer(FModeDecls.Count) - 1 do
    begin
      if Done[I] then
        Continue;
      for K := 0 to AttrCount - 1 do
      begin
        Values[K] := '';
        Precs[K] := -1;
        Conflicts[K] := nil;
        Winners[K] := nil;
      end;
      for J := I to Integer(FModeDecls.Count) - 1 do
        if Names[J] = Names[I] then
        begin
          Done[J] := True;
          E2 := TDecl(FModeDecls[J]);
          for K := 0 to Last do
            if ModeDeclValue(E2, LandrixXmlStringToUtf8(AttrNames[K]), V) then
            begin
              if E2.Precedence > Precs[K] then
              begin
                Precs[K] := E2.Precedence;
                Values[K] := V;
                Winners[K] := E2;
                Conflicts[K] := nil;
              end
              else if (E2.Precedence = Precs[K]) and (Conflicts[K] = nil) and
                (((K <> 8) and (V <> Values[K])) or
                ((K = 8) and not SameTypeText(Winners[K], Values[K], E2, V))) then
                Conflicts[K] := E2;
            end;
        end;
      Name := LandrixXmlKeyToUtf8(Names[I]);
      for K := 1 to AttrCount - 1 do
        if Conflicts[K] <> nil then
          Fail(Conflicts[K].Module, Conflicts[K].Element, 'XTSE0545', 'two xsl:mode declarations of one import ' +
            'precedence give the mode "' + LandrixXmlUtf8ToString(Name) + '" different values of ' + AttrNames[K]);
      Mode := ModeOf(Name);
      Mode.IsDeclared := True;
      Mode.DeclaredVisibility := Values[7];
      Mode.IsPrivate := Values[7] = 'private';
      Mode.NoMatchGiven := Values[2] <> '';
      Mode.FailOnMultiple := Values[3] = 'fail';
      Mode.Typed := (Values[6] = 'yes') or (Values[6] = 'lax') or (Values[6] = 'strict');
      Mode.NoNamespaces := Values[9] = 'no';
      Mode.HasAs := Values[8] <> '';
      if Mode.HasAs then
      begin
        ParseTypeText(Winners[8].Module, Winners[8].Element, Values[8], nil, Mode.AsType);
        for J := 0 to Integer(Mode.Others.Count) - 1 do
          CheckModeType(Mode, TXsltRule(Mode.Others[J]));
        for K := 0 to Integer(Mode.Named.Count) - 1 do
          for J := 0 to Integer(TList(Mode.Named.Objects[K]).Count) - 1 do
            CheckModeType(Mode, TXsltRule(TList(Mode.Named.Objects[K])[J]));
      end;
      Mode.Accumulators.Clear;
      AccumulatorsOf(Values[1], Mode.Accumulators);
      if Values[2] = 'deep-copy' then
        Mode.OnNoMatch := xnmDeepCopy
      else if Values[2] = 'shallow-copy' then
        Mode.OnNoMatch := xnmShallowCopy
      else if Values[2] = 'deep-skip' then
        Mode.OnNoMatch := xnmDeepSkip
      else if Values[2] = 'shallow-skip' then
        Mode.OnNoMatch := xnmShallowSkip
      else if Values[2] = 'fail' then
        Mode.OnNoMatch := xnmFail
      else
        Mode.OnNoMatch := xnmTextOnlyCopy;
    end;
  finally
    Names.Free;
  end;
end;

{ --- packages ---------------------------------------------------------------- }

{ the syntax of a package version (XSLT 3.0 3.5.1, white space around it
  ignored): integers separated by dots (of any length), then optionally
  "-" and an NCName }
function IsPackageVersion(const Value: TLandrixXmlUtf8): Boolean;
var
  S: TLandrixXmlUtf8;
  I, Start: Integer;
begin
  Result := False;
  S := Trim8(Value);
  I := 1;
  repeat
    Start := I;
    while (I <= Length(S)) and (S[I] in ['0'..'9']) do
      Inc(I);
    if I = Start then
      Exit;
    if (I <= Length(S)) and (S[I] = '.') then
      Inc(I)
    else
      Break;
  until False;
  if I > Length(S) then
    Result := True
  else if S[I] = '-' then
    Result := IsNCName8(Copy(S, I + 1, MaxInt));
end;

{ the attribute Local (no namespace) of E as written, '' if absent }
function RawAttr(M: TModule; E: Integer; const Local: TLandrixXmlUtf8; out Value: TLandrixXmlUtf8): Boolean;
var
  A: Integer;
begin
  Result := False;
  Value := '';
  for A := E + 1 to E + M.Tree.AttributeCount[E] do
    if (M.Tree.NamespaceUriUtf8(A) = '') and (M.Tree.LocalNameUtf8(A) = Local) then
    begin
      Value := M.Tree.ValueUtf8(A);
      Result := True;
      Exit;
    end;
end;

{ The attributes of xsl:package (after use-when and the shadow
  attributes): package-version (XTSE0020 for another syntax) and
  declared-modes (a boolean, default yes). }
procedure TCompiler.CheckPackageRoot(M: TModule);
var
  E: Integer;
  V: TLandrixXmlUtf8;
begin
  if not FPackage then
    Exit;
  E := M.Tree.DocumentElement;
  if Attr(M, E, 'package-version', V) and not IsPackageVersion(V) then
    Fail(M, E, 'XTSE0020', 'the package-version "' + LandrixXmlUtf8ToString(V) + '" is no version number');
  if Attr(M, E, 'declared-modes', V) then
    FDeclaredModes := YesNoAttr(M, E, 'declared-modes');
end;

{ XTSE3085 (XSLT 3.0 3.5.4.1): with declared-modes="yes" every mode a
  package refers to (FModeRefs) has an xsl:mode declaration or is
  accepted from a used package, the unnamed mode too. }
procedure TCompiler.CheckDeclaredModes;
var
  I: Integer;
  D: TDecl;
  V: TLandrixXmlUtf8;
  Declared: TXsltStringList;
  R: TModeRef;
begin
  if not FPackage or not FDeclaredModes then
    Exit;
  Declared := TXsltStringList.Create;
  try
    Declared.CaseSensitive := True;
    Declared.Sorted := True;
    Declared.Duplicates := dupIgnore;
    for I := 0 to Integer(FModeDecls.Count) - 1 do
    begin
      D := TDecl(FModeDecls[I]);
      if Attr(D.Module, D.Element, 'name', V) then
        Declared.Add(LandrixXmlUtf8ToKey(ModeName(D.Module, D.Element, V)))
      else
        Declared.Add('');
    end;
    for I := 0 to Integer(FC.AcceptedModes.Count) - 1 do
      Declared.Add(FC.AcceptedModes[I]);
    for I := 0 to Integer(FModeRefs.Count) - 1 do
    begin
      R := TModeRef(FModeRefs[I]);
      if Declared.IndexOf(LandrixXmlUtf8ToKey(R.Name)) < 0 then
      begin
        if R.Name = '' then
          V := 'the unnamed mode'
        else
          V := 'the mode ' + R.Name;
        Fail(R.Module, R.Element, 'XTSE3085', LandrixXmlUtf8ToString(V) + ' is not declared (declared-modes="yes")');
      end;
    end;
  finally
    Declared.Free;
  end;
end;

{ The tokens of the names attribute of the xsl:expose or xsl:accept D,
  added to Tokens (TExposeToken): XTSE0010 without component, names or
  visibility, XTSE0020 for a value they do not have (a token that is
  neither a name test nor a function name with an arity, a prefix not
  declared, as Saxon; visibility hidden only in xsl:accept), XTSE3022
  (xsl:expose) or XTSE3032 (xsl:accept) for a name that is no wildcard
  with component="*". }
procedure TCompiler.ParseExpose(D: TDecl; Tokens: TObjectList);
const
  { the kinds of component="*" (see TPackageComponent) }
  AllKinds = 'TFVAMIR';
var
  M: TModule;
  E, K, J, Start, H, Arity: Integer;
  Comp, Vis, Names, W, N, Uri, Arg: TLandrixXmlUtf8;
  Kinds: TLandrixXmlUtf8;
  T: TExposeToken;
  Test: Integer;
  Accept: Boolean;

  procedure Bad(const Why: string);
  begin
    Fail(M, E, 'XTSE0020', DisplayName(M, E) + ': ' + Why);
  end;

begin
  M := D.Module;
  E := D.Element;
  Accept := IsXsl(M, E, 'accept');
  Kinds := '';
  Comp := Trim8(ReqAttr(M, E, 'component'));
  Names := ReqAttr(M, E, 'names');
  Vis := Trim8(ReqAttr(M, E, 'visibility'));
  if Comp = 'template' then
    Kinds := 'T'
  else if Comp = 'function' then
    Kinds := 'F'
  else if Comp = 'variable' then
    Kinds := 'V'
  else if Comp = 'attribute-set' then
    Kinds := 'A'
  else if Comp = 'mode' then
    Kinds := 'M'
  else if FXslt40 and (Comp = 'item-type') then
    Kinds := 'I'
  else if FXslt40 and (Comp = 'record-type') then
    Kinds := 'R'
  else if Comp = '*' then
    Kinds := AllKinds
  else if FXslt40 then
    Bad('component is template, function, attribute-set, variable, mode, item-type, record-type or *, not "' +
      LandrixXmlUtf8ToString(Comp) + '"')
  else
    Bad('component is template, function, attribute-set, variable, mode or *, not "' +
      LandrixXmlUtf8ToString(Comp) + '"');
  if Accept and (Vis = 'hidden') then
    { allowed }
  else if (Vis <> 'public') and (Vis <> 'private') and (Vis <> 'final') and (Vis <> 'abstract') then
  begin
    if Accept then
      Bad('visibility is public, private, final, abstract or hidden, not "' + LandrixXmlUtf8ToString(Vis) + '"')
    else
      Bad('visibility is public, private, final or abstract, not "' + LandrixXmlUtf8ToString(Vis) + '"');
  end;
  W := Names + ' ';
  Start := 1;
  for K := 1 to Length(W) do
    if W[K] in [#9, #10, #13, ' '] then
    begin
      N := Copy(W, Start, K - Start);
      Start := K + 1;
      if N = '' then
        Continue;
      Arity := -1;
      Arg := N;
      { a function name with its arity (after the braces of an EQName) }
      H := Length(Arg);
      while (H > 0) and (Arg[H] <> '#') and (Arg[H] <> '}') do
        Dec(H);
      if (H > 0) and (Arg[H] = '#') then
      begin
        if (H = Length(Arg)) or (Length(Arg) - H > 9) then
          Bad('"' + LandrixXmlUtf8ToString(N) + '" is no function name with an arity');
        Arity := 0;
        for J := H + 1 to Length(Arg) do
        begin
          if not (Arg[J] in ['0'..'9']) then
            Bad('"' + LandrixXmlUtf8ToString(N) + '" is no function name with an arity');
          Arity := Arity * 10 + Ord(Arg[J]) - Ord('0');
        end;
        Arg := Copy(Arg, 1, H - 1);
      end;
      Uri := '';
      if Arg = '*' then
        Test := 2
      else if (Copy(Arg, 1, 2) = '*:') and IsNCName8(Copy(Arg, 3, MaxInt)) then
      begin
        Test := 3;
        Arg := Copy(Arg, 3, MaxInt);
      end
      else if (Copy(Arg, 1, 2) = 'Q{') and (Copy(Arg, Length(Arg) - 1, 2) = '}*') and
        (Pos8('{', Copy(Arg, 3, Length(Arg) - 4)) = 0) and (Pos8('}', Copy(Arg, 3, Length(Arg) - 4)) = 0) then
      begin
        Test := 1;
        Uri := Collapse8(Copy(Arg, 3, Length(Arg) - 4));
      end
      else if (Length(Arg) > 2) and (Copy(Arg, Length(Arg) - 1, 2) = ':*') then
      begin
        Test := 1;
        if not IsNCName8(Copy(Arg, 1, Length(Arg) - 2)) or
          not M.LookupNamespace(E, Copy(Arg, 1, Length(Arg) - 2), Uri) then
          Bad('"' + LandrixXmlUtf8ToString(N) + '" is no name test (or its prefix is not declared)');
      end
      else
      begin
        Test := 0;
        if Copy(Arg, 1, 2) = 'Q{' then
        begin
          H := Pos8('}', Arg);
          Uri := Collapse8(Copy(Arg, 3, H - 3));
          Arg := Copy(Arg, H + 1, MaxInt);
          if FXslt40 then
            Arg := WithoutPrefix(Uri, Arg);
          if (H = 0) or (Pos8('{', Uri) > 0) or not IsNCName8(Arg) then
            Bad('"' + LandrixXmlUtf8ToString(N) + '" is no name test');
        end
        else
        begin
          H := Pos8(':', Arg);
          if (H > 0) and IsNCName8(Copy(Arg, 1, H - 1)) and IsNCName8(Copy(Arg, H + 1, MaxInt)) then
          begin
            if not M.LookupNamespace(E, Copy(Arg, 1, H - 1), Uri) then
              Bad('the prefix of "' + LandrixXmlUtf8ToString(N) + '" is not declared');
            Arg := Copy(Arg, H + 1, MaxInt);
          end
          else if not IsNCName8(Arg) then
            Bad('"' + LandrixXmlUtf8ToString(N) + '" is no name test');
        end;
      end;
      if (Test <> 0) and (Arity >= 0) then
        Bad('"' + LandrixXmlUtf8ToString(N) + '" is no function name with an arity');
      if (Kinds = AllKinds) and (Test = 0) and Accept then
        Fail(M, E, 'XTSE3032', 'xsl:accept with component="*" names only wildcards, not "' +
          LandrixXmlUtf8ToString(N) + '"')
      else if (Kinds = AllKinds) and (Test = 0) then
        Fail(M, E, 'XTSE3022', 'xsl:expose with component="*" names only wildcards, not "' +
          LandrixXmlUtf8ToString(N) + '"');
      T := TExposeToken.Create;
      Tokens.Add(T);
      T.Decl := D;
      T.Kinds := Kinds;
      T.Test := Test;
      T.Uri := Uri;
      T.Local := Arg;
      T.Arity := Arity;
      T.Text := N;
      T.Visibility := Vis;
    end;
end;

{ whether the visibility Exposed an xsl:expose gives by name is allowed
  with the visibility attribute Declared (XSLT 3.0 3.5.3.1, the table
  of exposed and potential visibility) }
function ExposedAllowed(const Declared, Exposed: TLandrixXmlUtf8): Boolean;
begin
  if Declared = 'public' then
    Result := Exposed <> 'abstract'
  else if Declared = 'final' then
    Result := (Exposed = 'final') or (Exposed = 'private')
  else
    Result := Exposed = Declared;
end;

{ the key of a component for homonyms: kind letter (a global parameter as
  a variable), Clark name, for a function "#" and its arity }
function ComponentKey(X: TPackageComponent): TLandrixXmlUtf8;
var
  Clark: TLandrixXmlUtf8;
begin
  Clark := XsltClarkOf(X.Uri, X.Local);
  if X.Kind = 'P' then
    Result := 'V' + Clark
  else if X.Kind = 'F' then
    Result := 'F' + Clark + '#' + LandrixXmlStringToUtf8(IntToStr(X.Arity))
  else
    Result := X.Kind + Clark;
end;

{ whether the name test of an xsl:expose or xsl:accept matches X (the kind
  too) }
function TokenMatches(T: TExposeToken; X: TPackageComponent): Boolean;
begin
  Result := Pos8(X.Kind, T.Kinds) > 0;
  if Result then
    case T.Test of
      0: Result := (T.Uri = X.Uri) and (T.Local = X.Local) and (T.Arity = X.Arity);
      1: Result := T.Uri = X.Uri;
      3: Result := T.Local = X.Local;
    else
      { "*" }
    end;
end;

{ The visibility of the component P of the package: a declaration in
  xsl:override has that of its visibility attribute, else private (a
  parameter always public, XSLT 4.0: private; xsl:expose does not apply,
  XSLT 3.0 3.5.3.3); for
  another one see CheckVisibility. Tokens: those of the xsl:expose
  elements. }
procedure TCompiler.SetVisibility(P: TPackageComponent; Tokens: TObjectList);
const
  { by FXslt40 }
  ParameterVisibility: array[Boolean] of TLandrixXmlUtf8 = ('public', 'private');
var
  J: Integer;
  T: TExposeToken;
  Partial, All: TLandrixXmlUtf8;
  PartialBy, AllBy: TDecl;
begin
  if (P.Decl <> nil) and (P.Decl.InOverride <> nil) then
  begin
    if P.Kind = 'P' then
      P.Visibility := ParameterVisibility[FXslt40]
    else if P.Declared <> '' then
      P.Visibility := P.Declared
    else
      P.Visibility := 'private';
    Exit;
  end;
  Partial := '';
  PartialBy := nil;
  All := '';
  AllBy := nil;
  if P.Kind <> 'P' then
    for J := 0 to Integer(Tokens.Count) - 1 do
    begin
      T := TExposeToken(Tokens[J]);
      if not TokenMatches(T, P) then
        Continue;
      case T.Test of
        0:
          begin
            T.Matched := True;
            P.Explicit := T.Visibility;
            P.ExplicitBy := T.Decl;
          end;
        2:
          begin
            All := T.Visibility;
            AllBy := T.Decl;
          end;
      else
        Partial := T.Visibility;
        PartialBy := T.Decl;
      end;
    end;
  if P.Kind = 'P' then
    P.Visibility := ParameterVisibility[FXslt40]
  else if P.Explicit <> '' then
  begin
    P.Visibility := P.Explicit;
    P.VisibilityBy := P.ExplicitBy;
  end
  else if P.Declared <> '' then
    P.Visibility := P.Declared
  else if Partial <> '' then
  begin
    P.Visibility := Partial;
    P.VisibilityBy := PartialBy;
  end
  else if All <> '' then
  begin
    P.Visibility := All;
    P.VisibilityBy := AllBy;
  end
  else if not FPackage and ((P.Kind = 'T') or (P.Kind = 'M')) then
    P.Visibility := 'public'
  else
  begin
    P.Visibility := 'private';
    P.Defaulted := True;
  end;
end;

{ The visibility of the named components of the top-level package (XSLT
  3.0 3.5.3.1): an xsl:expose that names it (the last one), its
  visibility attribute, an xsl:expose with "prefix:*" or "*:local", one
  with "*" (the last of each), else private; a global parameter is
  always public. An xsl:stylesheet (the implicit package) has no
  xsl:expose and its named templates and modes are public by default
  (XSLT 3.0 3.5); the initial template of a stylesheet is not checked at all.
  Errors in this order: XTSE0020 for a visibility attribute with another
  value than public, private, final or abstract, XTSE0010 or XTSE0620 (an
  abstract component with content, CheckAbstract), XTSE0010 (DropReplaced:
  the declarations of an attribute set differ in it), XTSE3010 (a name in
  xsl:expose with a visibility the attribute does not allow), XTSE3025
  (xsl:expose makes a component abstract), XTSE3020 (a name in xsl:expose
  matches no component; a function needs its arity, a global parameter
  never matches) and XTSE3080 (an abstract component of the top-level
  package). Sets TXsltTemplate.IsPublic of the named templates in force
  and TXsltMode.Eligible (see there); keeps the components in FExports
  (for the packages that use this one). }
procedure TCompiler.CheckVisibility;
const
  TypeKinds: array[Boolean] of TLandrixXmlUtf8 = ('I', 'R');
var
  Comps, Tokens: TObjectList;
  I, J, C: Integer;
  D: TDecl;
  M: TModule;
  Elem: TXsltElementId;
  P: TPackageComponent;
  T: TExposeToken;
  Tpl: TXsltTemplate;
  Mode: TXsltMode;
  V: TLandrixXmlUtf8;

  function Add(const Kind: TLandrixXmlUtf8; const Name: TLandrixXmlUtf8; Decl: TDecl): TPackageComponent;
  var
    K: Integer;
  begin
    Result := TPackageComponent.Create;
    Comps.Add(Result);
    Result.Kind := Kind;
    Result.Decl := Decl;
    Result.Arity := -1;
    Result.Uri := '';
    Result.Local := Name;
    if Copy(Name, 1, 1) = '{' then
    begin
      K := Pos8('}', Name);
      Result.Uri := Copy(Name, 2, K - 2);
      Result.Local := Copy(Name, K + 1, MaxInt);
    end;
  end;

  { drops the declarations a declaration of the same component with a
    higher import precedence replaces: the visibility is that of the one
    in force. The declarations of an attribute set all count: a
    visibility attribute on one must be on every one with the same value
    (XSLT 3.0 10.2.2; XTSE0010, the code of Saxon). }
  procedure DropReplaced;
  var
    Best: TXsltStringList;
    N, K: Integer;
    X: TPackageComponent;
    Key: string;
  begin
    Best := TXsltStringList.Create;
    try
      Best.CaseSensitive := True;
      Best.Sorted := True;
      for N := 0 to Integer(Comps.Count) - 1 do
      begin
        X := TPackageComponent(Comps[N]);
        Key := LandrixXmlUtf8ToKey(ComponentKey(X));
        if not Best.Find(Key, K) then
        begin
          Best.AddObject(Key, X);
          Continue;
        end;
        if (X.Kind = 'A') and (TPackageComponent(Best.Objects[K]).Declared <> X.Declared) then
          Fail(X.Decl.Module, X.Decl.Element, 'XTSE0010', 'the declarations of the attribute set ' +
            LandrixXmlUtf8ToString(XsltClarkOf(X.Uri, X.Local)) + ' must all have the same visibility attribute');
        if TPackageComponent(Best.Objects[K]).Decl.Precedence < X.Decl.Precedence then
          Best.Objects[K] := X;
      end;
      for N := 0 to Integer(Comps.Count) - 1 do
      begin
        X := TPackageComponent(Comps[N]);
        K := Integer(Best.IndexOf(LandrixXmlUtf8ToKey(ComponentKey(X))));
        X.Replaced := X.Decl.Precedence < TPackageComponent(Best.Objects[K]).Decl.Precedence;
      end;
    finally
      Best.Free;
    end;
    for N := Integer(Comps.Count) - 1 downto 0 do
      if TPackageComponent(Comps[N]).Replaced then
        Comps.Delete(N);
  end;

begin
  Comps := FExports;
  Tokens := TObjectList.Create;
  try
    for I := 0 to Integer(FDecls.Count) - 1 do
    begin
      D := TDecl(FDecls[I]);
      M := D.Module;
      if D.Simplified or D.Eclipsed or (M.Tree.NamespaceUriUtf8(D.Element) <> XsltNamespace) then
        Continue;
      Elem := XsltElementOf(M.Tree.LocalNameUtf8(D.Element), FXslt40);
      P := nil;
      if (Elem = xelTemplate) and Attr(M, D.Element, 'name', V) then
        P := Add('T', QNameToClark(M, D.Element, V, False), D)
      else if Elem = xelFunction then
      begin
        P := Add('F', QNameToClark(M, D.Element, ReqAttr(M, D.Element, 'name'), False), D);
        P.Arity := 0;
        C := M.Tree.FirstChild(D.Element);
        while C >= 0 do
        begin
          if IsXsl(M, C, 'param') then
            Inc(P.Arity);
          C := M.Tree.NextSibling[C];
        end;
      end
      else if Elem = xelVariable then
        P := Add('V', QNameToClark(M, D.Element, ReqAttr(M, D.Element, 'name'), False), D)
      else if Elem = xelParam then
        P := Add('P', QNameToClark(M, D.Element, ReqAttr(M, D.Element, 'name'), False), D)
      else if Elem = xelAttributeSet then
        P := Add('A', QNameToClark(M, D.Element, ReqAttr(M, D.Element, 'name'), False), D)
      else if (Elem = xelExpose) and FPackage then
        ParseExpose(D, Tokens);
      if (P <> nil) and (P.Kind <> 'P') and Attr(M, D.Element, 'visibility', V) then
      begin
        P.Declared := Trim8(V);
        if (P.Declared <> 'public') and (P.Declared <> 'private') and (P.Declared <> 'final') and
          (P.Declared <> 'abstract') then
          Fail(M, D.Element, 'XTSE0020', 'visibility is public, private, final or abstract, not "' +
            LandrixXmlUtf8ToString(P.Declared) + '"');
        if P.Declared = 'abstract' then
          CheckAbstract(M, D.Element, Elem = xelVariable);
      end;
    end;
    DropReplaced;
    { the modes with a name (xsl:expose does not apply to the unnamed
      mode, which is private) }
    for I := 0 to Integer(FC.Modes.Count) - 1 do
    begin
      Mode := TXsltMode(FC.Modes.Objects[I]);
      if Mode.Name = '' then
        Continue;
      P := Add('M', Mode.Name, nil);
      P.Mode := Mode;
      P.Declared := Mode.DeclaredVisibility;
    end;
    { its named types (XSLT 4.0 3.4.7) }
    for I := 0 to Integer(FOwnTypes.Count) - 1 do
    begin
      D := TDecl(TXsltNamedType(FOwnTypes[I]).Decl);
      P := Add(TypeKinds[TXsltNamedType(FOwnTypes[I]).IsRecord], TXsltNamedType(FOwnTypes[I]).Clark, D);
      if Attr(D.Module, D.Element, 'visibility', V) then
        P.Declared := Trim8(V);
    end;
    for I := 0 to Integer(Comps.Count) - 1 do
    begin
      P := TPackageComponent(Comps[I]);
      SetVisibility(P, Tokens);
      { final is public for a type (XSLT 4.0 3.4.5.1) }
      if ((P.Kind = 'I') or (P.Kind = 'R')) and (P.Visibility = 'final') then
        P.Visibility := 'public';
    end;
    for I := 0 to Integer(Comps.Count) - 1 do
    begin
      P := TPackageComponent(Comps[I]);
      if (P.Kind = 'F') and (P.Uri = '') and (P.Visibility <> 'private') then
        Fail(P.Decl.Module, P.Decl.Element, 'XTSE0740', 'a stylesheet function that is not private needs a name ' +
          'in a namespace');
      if (P.Explicit <> '') and (P.Declared <> '') and not ExposedAllowed(P.Declared, P.Explicit) then
        Fail(P.ExplicitBy.Module, P.ExplicitBy.Element, 'XTSE3010', 'xsl:expose makes ' +
          LandrixXmlUtf8ToString(XsltClarkOf(P.Uri, P.Local)) + ' ' + LandrixXmlUtf8ToString(P.Explicit) +
          ', its visibility attribute says ' + LandrixXmlUtf8ToString(P.Declared));
    end;
    for I := 0 to Integer(Comps.Count) - 1 do
    begin
      P := TPackageComponent(Comps[I]);
      if (P.Visibility = 'abstract') and (P.Declared <> 'abstract') then
        Fail(P.VisibilityBy.Module, P.VisibilityBy.Element, 'XTSE3025', 'xsl:expose makes ' +
          LandrixXmlUtf8ToString(XsltClarkOf(P.Uri, P.Local)) + ' abstract');
    end;
    for I := 0 to Integer(Tokens.Count) - 1 do
    begin
      T := TExposeToken(Tokens[I]);
      if (T.Test = 0) and not T.Matched then
        Fail(T.Decl.Module, T.Decl.Element, 'XTSE3020', 'xsl:expose names ' + LandrixXmlUtf8ToString(T.Text) +
          ', which matches no component of the package');
    end;
    for I := 0 to Integer(Comps.Count) - 1 do
    begin
      P := TPackageComponent(Comps[I]);
      if (P.Visibility = 'abstract') and (FPart = nil) then
        Fail(P.Decl.Module, P.Decl.Element, 'XTSE3080', 'the top-level package has the abstract component ' +
          LandrixXmlUtf8ToString(XsltClarkOf(P.Uri, P.Local)));
    end;
    { the functions in force that can be the initial function (public
      or final; in an xsl:stylesheet too, where a function is private
      unless its visibility attribute says otherwise) }
    if FPart = nil then
      for I := 0 to Integer(Comps.Count) - 1 do
      begin
        P := TPackageComponent(Comps[I]);
        if (P.Kind <> 'F') or not ((P.Visibility = 'public') or (P.Visibility = 'final')) then
          Continue;
        for J := 0 to Integer(FUserFunctions.Count) - 1 do
        begin
          Tpl := TXsltTemplate(FUserFunctions[J]);
          if (Tpl.Name = XsltClarkOf(P.Uri, P.Local)) and (Integer(Tpl.Params.Count) = P.Arity) and
            (Tpl.Precedence = P.Decl.Precedence) then
            AddInitialFunction(Tpl.Name, Tpl);
        end;
      end;
    if not FPackage then
      Exit;
    { the named templates in force (an initial template is public or
      final) }
    for I := 0 to Integer(Comps.Count) - 1 do
    begin
      P := TPackageComponent(Comps[I]);
      if P.Kind <> 'T' then
        Continue;
      Tpl := FC.FindNamedTemplate(XsltClarkOf(P.Uri, P.Local));
      if (Tpl <> nil) and (Tpl.Precedence = P.Decl.Precedence) then
        Tpl.IsPublic := (P.Visibility = 'public') or (P.Visibility = 'final');
    end;
    { the modes eligible as initial modes (XSLT 3.0 2.3.3): the unnamed
      and the default mode, a public or final mode an xsl:mode declares
      and, with declared-modes="no", a mode a template rule names unless
      its xsl:mode or an xsl:expose makes it private (W3C package-001j,
      package-001n) }
    for I := 0 to Integer(FC.Modes.Count) - 1 do
    begin
      Mode := TXsltMode(FC.Modes.Objects[I]);
      Mode.Eligible := (Mode.Name = '') or (Mode.Name = FC.DefaultMode);
    end;
    for I := 0 to Integer(Comps.Count) - 1 do
    begin
      P := TPackageComponent(Comps[I]);
      if P.Kind <> 'M' then
        Continue;
      P.Mode.IsPublic := (P.Visibility = 'public') or (P.Visibility = 'final');
      if P.Mode.IsDeclared and ((P.Visibility = 'public') or (P.Visibility = 'final')) then
        P.Mode.Eligible := True
      else if not FDeclaredModes and (FRuleModes.IndexOf(LandrixXmlUtf8ToKey(P.Mode.Name)) >= 0) and
        ((P.Visibility <> 'private') or P.Defaulted) then
        P.Mode.Eligible := True;
    end;
  finally
    Tokens.Free;
  end;
end;

{ --- expressions --------------------------------------------------------------- }

{ The name a static context declares for a variable: the local name, with
  a prefix the context binds to the namespace. The prefix starts with "#",
  so that it is never one a stylesheet can bind or write. }
function TCompiler.VarName(const Clark: TLandrixXmlUtf8): TLandrixXmlUtf8;
var
  I: Integer;
  Uri, Local: TLandrixXmlUtf8;
begin
  Result := Clark;
  if (Clark = '') or (Clark[1] <> '{') then
    Exit;
  I := Pos8('}', Clark);
  Uri := Copy(Clark, 2, I - 2);
  Local := Copy(Clark, I + 1, Length(Clark) - I);
  I := FVarUris.IndexOf(LandrixXmlUtf8ToKey(Uri));
  if I < 0 then
    I := FVarUris.Add(LandrixXmlUtf8ToKey(Uri));
  Result := '#v' + LandrixXmlStringToUtf8(IntToStr(I)) + ':' + Local;
end;

{ whether function I of the function table is one a static expression has
  too: no stylesheet function (XSLT 3.0 9.7), so also not for
  fn:function-lookup }
function StaticFunction(All: TXsltCompiled; I: Integer): Boolean;
begin
  if (I >= XfnCurrent) and (I < XfnFixedCount) then
    Result := XsltFixedFunctions[I].UseWhen
  else
    Result := (All.FunctionModules[I] >= 0) and (All.FunctionNames[I] <> 'document');
end;

{ whether a stylesheet function has the name and arity of function I }
function OwnFunction(All: TXsltCompiled; I: Integer): Boolean;
var
  J: Integer;
begin
  Result := False;
  for J := All.UserFunctionBase to Integer(Length(All.FunctionNames)) - 1 do
    if (All.FunctionNames[J] = All.FunctionNames[I]) and (All.FunctionUris[J] = All.FunctionUris[I]) and
      (All.FunctionArities[J] = All.FunctionArities[I]) then
      Result := True;
end;

{ The name and flags function I of the function table has in a static
  context of the package whose per-module functions are those of the
  base index Base; Original: the function xsl:original stands for (-1
  none). A function out of reach gets a name no expression can write. }
procedure TCompiler.FunctionDecl(I, Base, Original: Integer; out Uri, Name: TLandrixXmlUtf8;
  out Flags: TLandrixXmlXPathFunctionFlags);
var
  Hidden: Boolean;
begin
  Flags := FAll.FunctionFlags[I];
  Hidden := False;
  Uri := FAll.FunctionUris[I];
  Name := FAll.FunctionNames[I];
  if (I = XfnGlobal) and not FInternalCall then
  begin
    { out of reach of the stylesheet's expressions }
    Uri := XsltInternalNamespace;
    Name := '#global';
  end
  else if FAll.FunctionMain[I] = Original then
  begin
    Uri := XsltNamespace;
    Name := 'original';
    Flags := Flags + [xffNoLookup];
  end
  else if FStaticSelect and not StaticFunction(FAll, I) then
    Hidden := True
  else if (FAll.FunctionModules[I] >= 0) and (FAll.FunctionModules[I] <> Base) then
    Hidden := True
  else if ((I = XfnExslNodeSet) or (I = XfnMsxslNodeSet)) and OwnFunction(FAll, I) then
    { the stylesheet has a function of this name }
    Hidden := True
  else if (Length(FC.FunctionVisible) > 0) and not FC.FunctionVisible[FAll.FunctionMain[I]] then
  begin
    if (I < Length(FLookupOnly)) and FLookupOnly[FAll.FunctionMain[I]] then
      Flags := Flags + [xffLookupOnly]
    else
      Hidden := True;
  end
  else if (I < Length(FNoLookup)) and FNoLookup[FAll.FunctionMain[I]] then
    Flags := Flags + [xffNoLookup];
  if Hidden then
  begin
    Uri := XsltInternalNamespace;
    Name := '#m' + LandrixXmlStringToUtf8(IntToStr(I));
  end;
end;

{ the name of slot I in a static context where no expression may name its
  variable }
function TCompiler.SlotName(I: Integer): TLandrixXmlUtf8;
var
  K, Made: Integer;
begin
  Made := Integer(Length(FSlotNames));
  if I >= Made then
  begin
    SetLength(FSlotNames, 2 * I + 32);
    for K := Made to Integer(Length(FSlotNames)) - 1 do
      FSlotNames[K] := '#' + LandrixXmlStringToUtf8(IntToStr(K));
  end;
  Result := FSlotNames[I];
end;

function TCompiler.NewContext(M: TModule; E: Integer; Scope: TScope): TLandrixXmlXPathStaticContext;
var
  Prefixes, Names: TLandrixXmlUtf8Array;
  Uri, Local: TLandrixXmlUtf8;
  I, J, N, K, Base, Original: Integer;
  G: TXsltGlobal;
  Flags: TLandrixXmlXPathFunctionFlags;
begin
  Names := nil;
  Base := BaseIndex(M, E);
  Result := TLandrixXmlXPathStaticContext.Create;
  try
    Result.Profile := FProfile;
    Result.XPath10Compatible := Backwards(M, E);
    { the error comes when the call is evaluated }
    if Result.XPath10Compatible then
      Result.UnknownCallCode := 'XTDE1425';
    Result.DefaultElementNamespace := XPathDefaultNamespace(M, E);
    Result.NamedTypes := FC.Types;
    Result.BaseUri := StaticBase(M, E);
    { a static expression has the codepoint collation (XSLT 3.0 3.13.2) }
    if not FStaticSelect then
      Result.DefaultCollation := LandrixXmlStringToUtf8(LandrixXmlXPathCollationUris[DefaultCollationOf(M, E)]);
    { the stylesheet's expressions see only the namespaces declared in
      it: XSLT predeclares neither xs nor fn (XSLT 2.0 5.4.1; Saxon
      XPST0081, namespace-6202) }
    Result.AddNamespace('xs', '');
    Result.AddNamespace('fn', '');
    Prefixes := M.InScopePrefixes(E);
    for I := 0 to Integer(Length(Prefixes)) - 1 do
      if (Prefixes[I] <> 'xml') and M.LookupNamespace(E, Prefixes[I], Uri) and (Uri <> '') then
      begin
        if Prefixes[I] <> '' then
          Result.AddNamespace(Prefixes[I], Uri);
        { the stylesheet's own bindings once more, under a key no XPath
          name has ('#ns:' and the prefix, '#ns:' the default namespace;
          the variables' URIs use '#v' and a number): the
          names function-available() and the others get as strings are
          resolved with these alone (not with the xs and fn the XPath
          context adds) }
        Result.AddNamespace('#ns:' + Prefixes[I], Uri);
      end;
    if FXslt40 then
    begin
      BindEmptyPrefix(Result);
      if not FStaticSelect then
        Result.LateVariable := FOwnGlobal;
    end;
    if FInternalCall then
      Result.AddNamespace('xsl-internal-f', XsltInternalNamespace);
    { the select of a static variable, evaluated again by every run
      unless its value was kept (KeepStaticItems): what system-property() and
      the like answer is the answer of a static expression
      (XsltStaticCaller) }
    if FStaticSelect then
      Result.AddNamespace('#static:', '1');
    { the package instance (the run-time lookups of key() and
      format-number()) }
    if FPart <> nil then
      Result.AddNamespace('#pkg:', LandrixXmlStringToUtf8(IntToStr(FPart.PartIndex)));
    { the variables in slot order, named by their expanded names (those
      of the package and those it accepted from the packages it uses) }
    N := FAll.GlobalCount;
    if (Scope <> nil) and (Scope.NextSlot > N) then
      N := Scope.NextSlot;
    SetLength(Names, N);
    for I := 0 to N - 1 do
      Names[I] := SlotName(I);
    for I := 0 to Integer(FAll.Globals.Count) - 1 do
    begin
      G := TXsltGlobal(FAll.Globals[I]);
      if ((G.Slot <> FOwnGlobal) or FXslt40 and not FStaticSelect) and not G.Shadowed and GlobalVisible(G) then
        Names[G.Slot] := VarName(G.Name);
    end;
    { $xsl:original in the declaration of an override of a global
      (XSLT 3.0 3.5.3.4) }
    if (FOriginal <> nil) and (FOriginal.Kind = 'V') and (FOriginal.Original <> nil) then
      Names[TXsltGlobal(FOriginal.Original).Slot] := VarName(XsltClarkOf(XsltNamespace, 'original'));
    { a static select sees the static declaration of a name, not the
      non-static one of higher precedence that overrides it }
    if FStaticSelect then
      for I := 0 to Integer(FAll.Globals.Count) - 1 do
      begin
        G := TXsltGlobal(FAll.Globals[I]);
        if G.Shadowed and (G.Part = FPart) then
        begin
          J := VisibleGlobal(G.Name).Slot;
          Names[J] := SlotName(J);
          if G.Slot <> FOwnGlobal then
            Names[G.Slot] := VarName(G.Name);
        end;
      end;
    if Scope <> nil then
      for I := 0 to Scope.Count - 1 do
      begin
        { a later binding of the same name hides the earlier ones }
        G := VisibleGlobal(Scope.Clarks[I]);
        if G <> nil then
          Names[G.Slot] := SlotName(G.Slot);
        J := Scope.Previous[I];
        if J >= 0 then
          Names[Scope.Slots[J]] := SlotName(Scope.Slots[J]);
        Names[Scope.Slots[I]] := VarName(Scope.Clarks[I]);
      end;
    for I := 0 to Integer(FVarUris.Count) - 1 do
      Result.AddNamespace('#v' + LandrixXmlStringToUtf8(IntToStr(I)),
        LandrixXmlKeyToUtf8(FVarUris[I]));
    for I := 0 to N - 1 do
      Result.DeclareVariable(Names[I]);
    { the functions; those of a module (doc(), document()) under their
      own names for the expressions of that module only, the stylesheet
      functions of other packages only if this one accepted them; one an
      xsl:override replaces for fn:function-lookup only, the override
      not for it (W3C function-lookup-005), and in the declaration of
      the override the one it replaces as xsl:original (not for
      fn:function-lookup either, function-lookup-006) }
    Original := -1;
    if (FOriginal <> nil) and (FOriginal.Kind = 'F') and (FOriginal.Original <> nil) then
      Original := FAll.UserFunctionBase + Integer(FAll.UserFunctions.IndexOf(FOriginal.Original));
    for I := 0 to Integer(Length(FAll.FunctionNames)) - 1 do
    begin
      FunctionDecl(I, Base, Original, Uri, Local, Flags);
      K := Result.DeclareFunction(Uri, Local, FAll.FunctionArities[I]);
      Result.SetFunctionFlags(K, Flags);
      if FAll.FunctionParams[I] <> nil then
        Result.SetFunctionParams(K, FAll.FunctionParams[I]);
    end;
  except
    Result.Free;
    raise;
  end;
end;

function TCompiler.Compile(M: TModule; E: Integer; const Text: TLandrixXmlUtf8;
  Scope: TScope): TLandrixXmlXPathExpression;
var
  Ctx: TLandrixXmlXPathStaticContext;
begin
  Result := nil;
  Ctx := NewContext(M, E, Scope);
  try
    try
      Result := TLandrixXmlXPathExpression.Create(Text, Ctx);
    except
      on X: ELandrixXmlXPathError do
        XPathFailed(M, E, X);
    end;
  finally
    Ctx.Free;
  end;
  FAll.Expressions.Add(Result);
  if (Result <> nil) and (FOriginal <> nil) and (FOriginal.Original <> nil) then
    BindOriginalRefs(M, E, Result);
end;

function TCompiler.CompileAttr(M: TModule; E: Integer; const Local: TLandrixXmlUtf8;
  Scope: TScope): TLandrixXmlXPathExpression;
var
  V: TLandrixXmlUtf8;
begin
  Result := nil;
  if Attr(M, E, Local, V) then
    Result := Compile(M, E, V, Scope);
end;

{ whether an expression is only white space and XPath comments (empty) }
function OnlyComments(const S: TLandrixXmlUtf8): Boolean;
var
  I, Depth: Integer;
begin
  Result := False;
  I := 1;
  Depth := 0;
  while I <= Length(S) do
  begin
    if (S[I] = '(') and (I < Length(S)) and (S[I + 1] = ':') then
    begin
      Inc(Depth);
      Inc(I, 2);
    end
    else if (Depth > 0) and (S[I] = ':') and (I < Length(S)) and (S[I + 1] = ')') then
    begin
      Dec(Depth);
      Inc(I, 2);
    end
    else if (Depth > 0) or (S[I] in [#9, #10, #13, ' ']) then
      Inc(I)
    else
      Exit;
  end;
  Result := Depth = 0;
end;

function TCompiler.CompileAvt(M: TModule; E: Integer; const Text: TLandrixXmlUtf8; Scope: TScope): TXsltAvt;
var
  Parts: TLandrixXmlUtf8Array;
  Kinds: TLandrixXmlXPathIntArray;
  Error: string;
  I, N: Integer;

  procedure AddPart(const S: TLandrixXmlUtf8; X: TLandrixXmlXPathExpression);
  begin
    N := Integer(Length(Result.Parts));
    SetLength(Result.Parts, N + 1);
    SetLength(Result.Exprs, N + 1);
    Result.Parts[N] := S;
    Result.Exprs[N] := X;
  end;

begin
  Result := TXsltAvt.Create;
  FAll.Expressions.Add(Result);
  SplitValueTemplate(Text, FXslt40, Parts, Kinds, Error);
  { the parts before an error first (their errors come first) }
  for I := 0 to Integer(Length(Parts)) - 1 do
    if Kinds[I] = 0 then
    begin
      if Error = '' then
        AddPart(Parts[I], nil);
    end
    { empty braces (white space and comments only) are the empty sequence:
      in a text value template (Saxon) and, XSLT 3.0 5.6.1, in an
      attribute value template }
    else if not OnlyComments(Parts[I]) then
      AddPart('', Compile(M, E, Parts[I], Scope));
  if Error = 'XTSE0350' then
    Fail(M, E, 'XTSE0350', 'an attribute value template without "}"')
  else if Error <> '' then
    Fail(M, E, 'XTSE0370', 'a single "}" in an attribute value template');
  if Length(Result.Parts) = 0 then
    AddPart('', nil);
end;

{ expand-text in force for the content of element E: the nearest
  [xsl:]expand-text of E and its ancestors in the module (default no, but
  in a simplified stylesheet of XSLT 4.0) }
function TCompiler.ExpandText(M: TModule; E: Integer): Boolean;
var
  A: Integer;
  V: TLandrixXmlUtf8;
  Xsl: Boolean;
begin
  Result := False;
  while E >= 0 do
  begin
    if M.Tree.Kind[E] = xnkElement then
    begin
      Xsl := M.Tree.NamespaceUriUtf8(E) = XsltNamespace;
      for A := E + 1 to E + M.Tree.AttributeCount[E] do
        if (M.Tree.LocalNameUtf8(A) = 'expand-text') and (Xsl and (M.Tree.NamespaceUriUtf8(A) = '') or
          not Xsl and (M.Tree.NamespaceUriUtf8(A) = XsltNamespace)) then
        begin
          V := Trim8(M.Tree.ValueUtf8(A));
          Result := (V = 'yes') or (V = 'true') or (V = '1');
          Exit;
        end;
    end;
    E := M.Tree.Parent[E];
  end;
  { XSLT 4.0 3.7: a simplified stylesheet with a version above 3.0 }
  if M.Simplified and FXslt40 and VersionText(M, M.Tree.DocumentElement, V) then
    Result := VersionClass(V, False) = 2;
end;

{ the text of Instr (xskText) as a text value template: literal text
  stays in Text }
procedure TCompiler.CompileText(M: TModule; E: Integer; Instr: TXsltInstr; Scope: TScope);
var
  A: TXsltAvt;
  I: Integer;
  V: TLandrixXmlUtf8;
begin
  A := CompileAvt(M, E, Instr.Text, Scope);
  if A.IsLiteral then
  begin
    V := '';
    for I := 0 to Integer(Length(A.Parts)) - 1 do
      V := V + A.Parts[I];
    Instr.Text := V;
  end
  else
    Instr.TextAvt := A;
end;

function TCompiler.ParseType(M: TModule; E: Integer; Scope: TScope; out T: TLandrixXmlXPathSequenceType): Boolean;
var
  V: TLandrixXmlUtf8;
begin
  Result := Attr(M, E, 'as', V) and ParseTypeText(M, E, V, Scope, T);
end;

{ the type of the variable or parameter E: its as attribute, or item()*
  if a child makes that its value is no document node (XSLT 4.0 9.4) }
function TCompiler.BindingType(M: TModule; E: Integer; Scope: TScope; out T: TLandrixXmlXPathSequenceType): Boolean;
var
  C: Integer;
begin
  Result := ParseType(M, E, Scope, T);
  if Result or not FXslt40 then
    Exit;
  C := M.Tree.FirstChild(E);
  while (C >= 0) and not Result do
  begin
    Result := IsXsl(M, C, 'select') or IsXsl(M, C, 'map') or IsXsl(M, C, 'map-entry') or IsXsl(M, C, 'array') or
      IsXsl(M, C, 'array-member');
    C := M.Tree.NextSibling[C];
  end;
  if Result then
    T := LandrixXmlXPathParseSequenceType('item()*', nil);
end;

{ the sequence type V (an as attribute of E); always True }
function TCompiler.ParseTypeText(M: TModule; E: Integer; const V: TLandrixXmlUtf8; Scope: TScope;
  out T: TLandrixXmlXPathSequenceType): Boolean;
var
  Ctx: TLandrixXmlXPathStaticContext;
begin
  Result := True;
  Ctx := NewContext(M, E, Scope);
  try
    try
      T := LandrixXmlXPathParseSequenceType(V, Ctx);
    except
      on X: ELandrixXmlXPathError do
        raise ELandrixXmlXsltError.CreateXslt(xecXPath, X.XPathCode,
          Copy(X.Message, Length(X.XPathCode) + 3, MaxInt), M.Uri, M.LineOf(E), M.ColumnOf(E));
    end;
  finally
    Ctx.Free;
  end;
end;

{ --- instructions ----------------------------------------------------------------- }

function TCompiler.NewInstr(Kind: TXsltInstrKind; M: TModule; E: Integer): TXsltInstr;
begin
  Result := TXsltInstr.Create(Kind);
  Result.Module := M.Uri;
  Result.BaseUri := StaticBase(M, E);
  Result.Line := M.LineOf(E);
  Result.Column := M.ColumnOf(E);
  Result.Backwards := Backwards(M, E);
  Result.Part := FPart;
end;

{ The body of a component that a library package declares abstract
  (XSLT 3.0 3.5.3.2): one xskAbsent, which raises XTDE3052 when the
  component is invoked (never when an xsl:override replaces it: the
  references go to the override then); what was compiled stays in its
  NonMatching (never run). False and Body unchanged for a component that
  is not abstract or belongs to the top-level package (XTSE3080 there,
  CheckVisibility). }
function TCompiler.MakeAbsent(M: TModule; E: Integer; Body: TObjectList): Boolean;
var
  V: TLandrixXmlUtf8;
  I: Integer;
  A: TXsltInstr;
begin
  Result := (FPart <> nil) and Attr(M, E, 'visibility', V) and (Trim8(V) = 'abstract');
  if not Result then
    Exit;
  A := NewInstr(xskAbsent, M, E);
  A.Text := Trim8(ReqAttr(M, E, 'name'));
  A.NonMatching := TObjectList.Create;
  for I := 0 to Integer(Body.Count) - 1 do
    A.NonMatching.Add(Body[I]);
  Body.OwnsObjects := False;
  Body.Clear;
  Body.OwnsObjects := True;
  Body.Add(A);
end;

{ whether the white space text node N of a stylesheet module stays (XSLT
  3.0 4.3): xml:space="preserve" on an ancestor (nearest wins), unless
  its parent is one of the elements whose white space text children always
  go, it comes before xsl:param, xsl:sort, xsl:context-item or
  xsl:on-completion or after xsl:catch (comments and processing
  instructions are removed first, so white space beside them counts as
  one text node). Saxon difference: preserve-stripping }
function PreservesSpace(T: TLandrixXmlXPathTree; N: Integer): Boolean;

  { the local name of the XSLT element E, '' for another node }
  function XslName(E: Integer): TLandrixXmlUtf8;
  begin
    Result := '';
    if (E >= 0) and (T.Kind[E] = xnkElement) and (T.NamespaceUriUtf8(E) = XsltNamespace) then
      Result := T.LocalNameUtf8(E);
  end;

const
  Stripped: TLandrixXmlUtf8 = ' accumulator analyze-string apply-imports apply-templates attribute-set ' +
    'call-template character-map choose evaluate fork merge merge-source mode next-iteration next-match ' +
    'override package stylesheet switch transform use-package ';
var
  I, D: Integer;
  L: TLandrixXmlUtf8;
begin
  Result := False;
  D := N;
  while (D >= 0) and not Result do
  begin
    if T.Kind[D] = xnkElement then
      for I := D + 1 to D + T.AttributeCount[D] do
        if (T.NamespaceUriUtf8(I) = LandrixXmlNamespaceXml) and (T.LocalNameUtf8(I) = 'space') then
        begin
          if T.ValueUtf8(I) <> 'preserve' then
            Exit;
          Result := True;
        end;
    D := T.Parent[D];
  end;
  if not Result then
    Exit;
  Result := False;
  L := XslName(T.Parent[N]);
  if (L <> '') and (Pos8(' ' + L + ' ', Stripped) > 0) then
    Exit;
  D := T.NextSibling[N];
  while (D >= 0) and (T.Kind[D] in [xnkText, xnkComment, xnkProcessingInstruction]) do
    D := T.NextSibling[D];
  L := XslName(D);
  if (L = 'param') or (L = 'sort') or (L = 'context-item') or (L = 'on-completion') then
    Exit;
  { the element before N }
  I := -1;
  D := T.FirstChild(T.Parent[N]);
  while (D >= 0) and (D <> N) do
  begin
    if T.Kind[D] = xnkElement then
      I := D;
    D := T.NextSibling[D];
  end;
  Result := XslName(I) <> 'catch';
end;

{ The sequence constructor of Parent's children from First on (-1: all);
  the variables declared in it are visible to the instructions after
  them and leave the scope at its end (Stop: the child it ends before, -1
  for none). With xsl:on-empty or
  xsl:on-non-empty (XSLT 3.0 8.4) the instructions are put into one
  xskConditional, so that the run evaluates them with a buffer; any other
  sequence constructor runs as it is. }
procedure TCompiler.CompileBody(M: TModule; Parent: Integer; Scope: TScope; Body: TObjectList; First: Integer;
  Stop: Integer);
var
  C, SavedCount, D, Last, Start, K: Integer;
  I, W: TXsltInstr;
  S: TLandrixXmlUtf8;
  Conditional, AfterEmpty, Owns: Boolean;

  procedure Add(Instr: TXsltInstr);
  begin
    { xsl:on-empty is followed by xsl:fallback (not compiled) only: no
      instruction, literal result element or significant text }
    if AfterEmpty then
    begin
      Instr.Free;
      Fail(M, C, 'XTSE0010', 'xsl:on-empty must be the last instruction of a sequence constructor');
    end;
    Body.Add(Instr);
    if Instr.Kind in [xskOnEmpty, xskOnNonEmpty] then
      Conditional := True;
    if Instr.Kind = xskOnEmpty then
      AfterEmpty := True;
  end;

begin
  SavedCount := Scope.Count;
  Start := Integer(Body.Count);
  Conditional := False;
  AfterEmpty := False;
  if First < 0 then
    C := M.Tree.FirstChild(Parent)
  else
    C := First;
  while (C >= 0) and (C <> Stop) do
  begin
    case M.Tree.Kind[C] of
      xnkText:
        begin
          { the text up to the next element: comments and processing
            instructions of the stylesheet are removed before white space
            is stripped, so the text around them is one text node }
          S := M.Tree.ValueUtf8(C);
          Last := C;
          D := M.Tree.NextSibling[C];
          while (D >= 0) and (M.Tree.Kind[D] in [xnkText, xnkComment, xnkProcessingInstruction]) do
          begin
            if M.Tree.Kind[D] = xnkText then
              S := S + M.Tree.ValueUtf8(D);
            Last := D;
            D := M.Tree.NextSibling[D];
          end;
          if (Trim8(S) <> '') or PreservesSpace(M.Tree, Last) or IsXsl(M, Parent, 'text') then
          begin
            I := NewInstr(xskText, M, C);
            Add(I);
            I.Text := S;
            if ExpandText(M, Parent) then
              CompileText(M, Parent, I, Scope);
          end;
          C := Last;
        end;
      xnkElement:
        begin
          if IsXsl(M, C, '') then
            I := CompileInstr(M, C, Scope)
          else if IsExtension(M, C, FXslt40) then
          begin
            I := nil;
            if FXslt40 then
              I := CompileTemplateCall(M, C, Scope);
            if I = nil then
              I := CompileExtension(M, C, Scope, True);
          end
          else
            I := CompileLiteral(M, C, Scope);
          if I <> nil then
            Add(I);
        end;
    else
      { comments and processing instructions of the stylesheet }
    end;
    C := M.Tree.NextSibling[C];
  end;
  Scope.Count := SavedCount;
  if Conditional then
  begin
    W := NewInstr(xskConditional, M, Parent);
    Owns := Body.OwnsObjects;
    Body.OwnsObjects := False;
    try
      for K := Start to Integer(Body.Count) - 1 do
        W.Body.Add(Body[K]);
      for K := Integer(Body.Count) - 1 downto Start do
        Body.Delete(K);
    finally
      Body.OwnsObjects := Owns;
    end;
    Body.Add(W);
  end;
end;

{ The namespaces a literal result element copies: those in scope at E but
  the XSLT namespace, xml and the excluded prefixes of E and its ancestors
  (exclude-result-prefixes on XSLT elements, xsl:exclude-result-prefixes
  on literal result elements), and the extension namespaces
  (extension-element-prefixes, the same way). }
procedure LiteralNamespaces(M: TModule; E: Integer; Instr: TXsltInstr; Xslt40: Boolean);
var
  Prefixes, Excluded: TLandrixXmlUtf8Array;
  Uri, V, P: TLandrixXmlUtf8;
  I, J, N, Count: Integer;
  Skip: Boolean;

  procedure AddUri(Element: Integer; const Prefix: TLandrixXmlUtf8);
  var
    U: TLandrixXmlUtf8;
  begin
    if M.Tree.LookupNamespace(Element, Prefix, U) then
    begin
      SetLength(Excluded, Length(Excluded) + 1);
      Excluded[High(Excluded)] := U;
    end;
  end;

  { the namespace URIs exclude-result-prefixes names, resolved where it
    is (a prefix bound to another URI further in is not excluded) }
  procedure AddExcluded(Element: Integer; Stylesheet: Boolean; const Name: TLandrixXmlUtf8);
  var
    K, L, Start: Integer;
    W: TLandrixXmlUtf8;
    InScope: TLandrixXmlUtf8Array;
  begin
    InScope := nil;
    V := '';
    for K := Element + 1 to Element + M.Tree.AttributeCount[Element] do
      if (M.Tree.LocalNameUtf8(K) = Name) and
        ((Stylesheet and (M.Tree.NamespaceUriUtf8(K) = '')) or
        (not Stylesheet and (M.Tree.NamespaceUriUtf8(K) = XsltNamespace))) then
        V := M.Tree.ValueUtf8(K);
    V := V + ' ';
    Start := 1;
    for K := 1 to Length(V) do
      if V[K] in [#9, #10, #13, ' '] then
      begin
        W := Copy(V, Start, K - Start);
        Start := K + 1;
        if W = '' then
          Continue;
        { extension-element-prefixes: #default is no namespace (Saxon), in
          XSLT 4.0 the default one (as in IsExtension) }
        if (Name = 'extension-element-prefixes') and ((W = '#default') and not Xslt40 or (W = '#all')) then
          Continue;
        if W = '#all' then
        begin
          InScope := M.Tree.InScopePrefixesUtf8(Element);
          for L := 0 to Integer(Length(InScope)) - 1 do
            AddUri(Element, InScope[L]);
        end
        else
        begin
          if W = '#default' then
            W := '';
          AddUri(Element, W);
        end;
      end;
  end;

begin
  Excluded := nil;
  N := E;
  while N >= 0 do
  begin
    if M.Tree.Kind[N] = xnkElement then
    begin
      AddExcluded(N, M.Tree.NamespaceUriUtf8(N) = XsltNamespace, 'exclude-result-prefixes');
      AddExcluded(N, M.Tree.NamespaceUriUtf8(N) = XsltNamespace, 'extension-element-prefixes');
    end;
    N := M.Tree.Parent[N];
  end;
  Prefixes := M.Tree.InScopePrefixesUtf8(E);
  Count := 0;
  SetLength(Instr.NsPrefixes, Length(Prefixes));
  SetLength(Instr.NsUris, Length(Prefixes));
  for I := 0 to Integer(Length(Prefixes)) - 1 do
  begin
    P := Prefixes[I];
    if (P = 'xml') or not M.Tree.LookupNamespace(E, P, Uri) then
      Continue;
    { the XSLT namespace is never copied (unless it is the result of an
      alias: ApplyAlias) }
    Skip := Uri = XsltNamespace;
    { an excluded namespace the element or an attribute uses is no
      namespace node: the namespace fixup declares it (and gives the
      element another prefix if xsl:namespace binds this one otherwise,
      as Saxon does) }
    for J := 0 to Integer(Length(Excluded)) - 1 do
      if Excluded[J] = Uri then
        Skip := True;
    if Skip then
    begin
      N := Integer(Length(Instr.ExPrefixes));
      SetLength(Instr.ExPrefixes, N + 1);
      SetLength(Instr.ExUris, N + 1);
      Instr.ExPrefixes[N] := P;
      Instr.ExUris[N] := Uri;
      Continue;
    end;
    Instr.NsPrefixes[Count] := P;
    Instr.NsUris[Count] := Uri;
    Inc(Count);
  end;
  SetLength(Instr.NsPrefixes, Count);
  SetLength(Instr.NsUris, Count);
end;

function HasFallback(M: TModule; E: Integer): Boolean;
var
  C: Integer;
begin
  Result := False;
  C := M.Tree.FirstChild(E);
  while C >= 0 do
  begin
    if (M.Tree.Kind[C] = xnkElement) and (M.Tree.NamespaceUriUtf8(C) = XsltNamespace) and
      (M.Tree.LocalNameUtf8(C) = 'fallback') then
      Result := True;
    C := M.Tree.NextSibling[C];
  end;
end;

{ an extension instruction: no extension is known, so its xsl:fallback
  children are what it does (the other children are ignored) }
function TCompiler.CompileExtension(M: TModule; E: Integer; Scope: TScope; CheckOthers: Boolean): TXsltInstr;
var
  C: Integer;
begin
  Result := NewInstr(xskExtension, M, E);
  try
    Result.Text := M.Tree.NameUtf8(E);
    { the other children are compiled only for their static errors (as
      Saxon checks them); kept in NonMatching (never run), as compiled
      instructions may be registered for later checks }
    if CheckOthers then
    begin
      Result.NonMatching := TObjectList.Create;
      CompileBody(M, E, Scope, Result.NonMatching, -1);
    end;
    C := M.Tree.FirstChild(E);
    while C >= 0 do
    begin
      if (M.Tree.Kind[C] = xnkElement) and IsXsl(M, C, 'fallback') then
      begin
        Result.HasFallback := True;
        CompileBody(M, C, Scope, Result.Body, -1);
      end;
      C := M.Tree.NextSibling[C];
    end;
  except
    Result.Free;
    raise;
  end;
end;

{ whether the parameter Name (no tunnel parameter) of a named template
  has a type, and the type: of the declaration D, which may not be
  compiled yet, or of the template T of a used package if D is nil }
function TCompiler.ParamType(D: TDecl; T: TXsltTemplate; const Name: TLandrixXmlUtf8;
  out AsType: TLandrixXmlXPathSequenceType): Boolean;
var
  C, I: Integer;
  P: TXsltInstr;
  V: TLandrixXmlUtf8;
  Scope: TScope;
begin
  Result := False;
  if D = nil then
  begin
    for I := 0 to Integer(T.Params.Count) - 1 do
    begin
      P := TXsltInstr(T.Params[I]);
      if (P.VarName = Name) and not P.Tunnel and P.HasAs then
      begin
        AsType := P.AsType;
        Result := True;
        Exit;
      end;
    end;
    Exit;
  end;
  C := D.Module.Tree.FirstChild(D.Element);
  while C >= 0 do
  begin
    if IsXsl(D.Module, C, 'param') and Attr(D.Module, C, 'name', V) and (DeclName(D.Module, C, Trim8(V)) = Name) then
    begin
      Scope := TScope.Create;
      try
        Result := ParseType(D.Module, C, Scope, AsType);
      finally
        Scope.Free;
      end;
      Exit;
    end;
    C := D.Module.Tree.NextSibling[C];
  end;
end;

{ XSLT 4.0 10.1.3: an extension instruction with the name of a named
  template of the package (or one it accepted) calls the template, its
  attributes are the parameters. What the value of an attribute is
  depends on the type of the parameter: one atomic item without an
  occurrence indicator makes it an attribute value template, every other
  type (and none) an XPath expression. nil if there is no such template.
  Finish resolves the name and checks the parameters as for
  xsl:call-template. }
function TCompiler.CompileTemplateCall(M: TModule; E: Integer; Scope: TScope): TXsltInstr;
var
  Name, Uri: TLandrixXmlUtf8;
  D: TDecl;
  T: TXsltTemplate;
  A, C: Integer;
  P: TXsltWithParam;
  AsType: TLandrixXmlXPathSequenceType;
begin
  Result := nil;
  if M.Tree.NamespaceUriUtf8(E) = '' then
    Exit;
  Name := XsltClarkOf(M.Tree.NamespaceUriUtf8(E), M.Tree.LocalNameUtf8(E));
  T := nil;
  D := OwnDecl('T' + Name);
  if D = nil then
  begin
    { the accepted one, not an override of it (FindTemplate): that belongs
      to a package compiled later; its parameters have the same types }
    if not FAcceptedTemplates.Find(LandrixXmlUtf8ToKey(Name), C) then
      Exit;
    T := TXsltTemplate(FAcceptedTemplates.Objects[C]);
  end;
  Result := NewInstr(xskCallTemplate, M, E);
  try
    Result.VarName := Name;
    for A := E + 1 to E + M.Tree.AttributeCount[E] do
    begin
      Uri := M.Tree.NamespaceUriUtf8(A);
      { the standard attributes; xml:space and xml:base keep their meaning }
      if (Uri = XsltNamespace) or (Uri = 'http://www.w3.org/XML/1998/namespace') then
        Continue;
      P := TXsltWithParam.Create;
      Result.Params.Add(P);
      P.BaseUri := StaticBase(M, E);
      P.Name := XsltClarkOf(Uri, M.Tree.LocalNameUtf8(A));
      if ParamType(D, T, P.Name, AsType) and (AsType.Occurrence = xocOne) and
        LandrixXmlXPathTypeIsAtomic(AsType) then
      begin
        P.Avt := CompileAvt(M, E, M.Tree.ValueUtf8(A), Scope);
        P.AvtBoolean := (AsType.Kind = xtkAtomic) and (AsType.AtomicType = xikBoolean);
        if (AsType.Kind = xtkAtomic) and (AsType.AtomicType = xikQName) then
          P.AvtQName := Compile(M, E, 'Q{http://www.w3.org/2001/XMLSchema}QName(.)', nil);
        if P.AvtBoolean and P.Avt.IsLiteral and not XsltIsYesNo(Trim8(M.Tree.ValueUtf8(A))) then
          Fail(M, E, 'XTSE0020', LandrixXmlUtf8ToString(M.Tree.NameUtf8(A)) + '="' +
            LandrixXmlUtf8ToString(M.Tree.ValueUtf8(A)) + '" is neither yes nor no');
      end
      else
        P.Select := Compile(M, E, M.Tree.ValueUtf8(A), Scope);
    end;
    { no content but xsl:fallback, for a processor without the call }
    C := M.Tree.FirstChild(E);
    while C >= 0 do
    begin
      if ((M.Tree.Kind[C] = xnkElement) and not IsXsl(M, C, 'fallback')) or
        ((M.Tree.Kind[C] = xnkText) and (Trim8(M.Tree.ValueUtf8(C)) <> '')) then
        Fail(M, C, 'XTSE0010', 'an element that calls a named template has no content');
      C := M.Tree.NextSibling[C];
    end;
  except
    Result.Free;
    raise;
  end;
end;

function TCompiler.CompileLiteral(M: TModule; E: Integer; Scope: TScope): TXsltInstr;
var
  A: Integer;
  T: TXsltAttributeTemplate;
  Uri: TLandrixXmlUtf8;
begin
  Result := NewInstr(xskLiteralElement, M, E);
  try
    Result.NamespaceUri := M.Tree.NamespaceUriUtf8(E);
    Result.Prefix := M.Tree.PrefixUtf8(E);
    Result.LocalName := M.Tree.LocalNameUtf8(E);
    LiteralNamespaces(M, E, Result, FXslt40);
    for A := E + 1 to E + M.Tree.AttributeCount[E] do
    begin
      Uri := M.Tree.NamespaceUriUtf8(A);
      if Uri = XsltNamespace then
      begin
        if M.Tree.LocalNameUtf8(A) = 'use-attribute-sets' then
          Result.UseSets := UseAttributeSets(M, E, M.Tree.ValueUtf8(A));
        Continue;
      end;
      T := TXsltAttributeTemplate.Create;
      Result.Attributes.Add(T);
      T.NamespaceUri := Uri;
      T.Prefix := M.Tree.PrefixUtf8(A);
      T.LocalName := M.Tree.LocalNameUtf8(A);
      T.Value := CompileAvt(M, E, M.Tree.ValueUtf8(A), Scope);
    end;
    CompileBody(M, E, Scope, Result.Body, -1);
  except
    Result.Free;
    raise;
  end;
end;

procedure ScopeNamespaces(M: TModule; E: Integer; Instr: TXsltInstr); forward;

{ the text of an attribute value template without expressions (its
  literal parts) }
function LiteralOf(A: TXsltAvt): TLandrixXmlUtf8;
var
  I: Integer;
begin
  Result := '';
  for I := 0 to Integer(Length(A.Parts)) - 1 do
    Result := Result + A.Parts[I];
end;

{ xsl:result-document: the serialization attributes are attribute value
  templates; literal values are checked here as on xsl:output }
function TCompiler.CompileResultDocument(M: TModule; E: Integer; Scope: TScope): TXsltInstr;
var
  I, N: Integer;
  L, V, Name, Bad: TLandrixXmlUtf8;
  A: TXsltAvt;
  Literal: Boolean;
begin
  Result := NewInstr(xskResultDocument, M, E);
  try
    ScopeNamespaces(M, E, Result);
    for I := E + 1 to E + M.Tree.AttributeCount[E] do
    begin
      if M.Tree.NamespaceUriUtf8(I) <> '' then
        Continue;
      L := M.Tree.LocalNameUtf8(I);
      V := M.Tree.ValueUtf8(I);
      { standard attributes (CheckStandard) }
      if (L = 'version') or (L = 'exclude-result-prefixes') or (L = 'extension-element-prefixes') or
        (L = 'xpath-default-namespace') or (L = 'default-collation') or (L = 'use-when') or
        (L = 'expand-text') or (L = 'default-mode') or (L = 'default-validation') or
        (L = 'input-type-annotations') or (L = 'select') and FXslt40 then
        Continue;
      if L = 'href' then
      begin
        Result.HrefAvt := CompileAvt(M, E, V, Scope);
        Continue;
      end;
      if L = 'format' then
      begin
        Result.FormatAvt := CompileAvt(M, E, V, Scope);
        { a literal one is checked by Finish (an xsl:output may follow) }
        if Result.FormatAvt.IsLiteral then
          FFormatChecks.Add(Result);
        Continue;
      end;
      if (L = 'validation') and (Trim8(V) <> 'strip') and (Trim8(V) <> 'preserve') or (L = 'type') then
        Unsupported(M, E, 'a type or validation of xsl:result-document');
      if L = 'validation' then
        Continue;
      if L = 'use-character-maps' then
      begin
        if Result.MapProps = nil then
          Result.MapProps := TXPathOutputProperties.Create;
        AddMapRef(TXPathOutputProperties(Result.MapProps), M, E, V);
        Continue;
      end;
      if (L = 'cdata-section-elements') or (L = 'suppress-indentation') then
      begin
        A := CompileAvt(M, E, V, Scope);
        if L = 'cdata-section-elements' then
          Result.CDataAvt := A
        else
          Result.SuppressAvt := A;
        if A.IsLiteral and not XsltCDataNames(LiteralOf(A), Result.ScopePrefixes, Result.ScopeUris,
          FXslt40, V, Bad) then
          Fail(M, E, 'XTSE0020', 'not a QName (or its prefix is not declared) in ' + LandrixXmlUtf8ToString(L) +
            ': "' + LandrixXmlUtf8ToString(Bad) + '"');
        Continue;
      end;
      if L = 'output-version' then
        Name := 'version'
      else
        Name := L;
      if (L = 'name') or (L = 'version') or
        (XsltOutputPropertyStatus(Name, 'yes', FXslt40) = xosUnknown) then
      begin
        { forwards compatible: an unknown attribute is ignored }
        if not Forwards(M, E) then
          Fail(M, E, 'XTSE0090', 'xsl:result-document has no attribute ' + LandrixXmlUtf8ToString(L));
        Continue;
      end;
      A := CompileAvt(M, E, V, Scope);
      V := LiteralOf(A);
      if A.IsLiteral and (Name <> 'item-separator') then
        case XsltOutputPropertyStatus(Name, Trim8(V), FXslt40) of
          xosUnsupported:
            Unsupported(M, E, 'xsl:result-document ' + LandrixXmlUtf8ToString(L) + '="' +
              LandrixXmlUtf8ToString(Trim8(V)) + '"');
          xosInvalid:
            Fail(M, E, 'XTSE0020', 'xsl:result-document ' + LandrixXmlUtf8ToString(L) + '="' +
              LandrixXmlUtf8ToString(V) + '" is not a valid value');
        else
          { supported (the run checks it again) }
        end;
      N := Integer(Length(Result.OutputNames));
      SetLength(Result.OutputNames, N + 1);
      SetLength(Result.OutputAvts, N + 1);
      Result.OutputNames[N] := Name;
      Result.OutputAvts[N] := A;
    end;
    Literal := (Result.FormatAvt = nil) or Result.FormatAvt.IsLiteral;
    for N := 0 to Integer(Length(Result.OutputAvts)) - 1 do
      if not Result.OutputAvts[N].IsLiteral then
        Literal := False;
    if Literal then
      FResultChecks.Add(Result);
    CompileSelected(M, E, 'select', 'XTSE3185', Scope, Result.Body);
  except
    Result.Free;
    raise;
  end;
end;

function XsltParseStartAt(const Value: TLandrixXmlUtf8; out Starts: TLandrixXmlXPathIntArray): Integer;
var
  I, Count, Digits: Integer;
  Negative: Boolean;
  N: Int64;
begin
  Result := 1;
  Starts := nil;
  Count := 0;
  I := 1;
  repeat
    Negative := (I <= Length(Value)) and (Value[I] = '-');
    if Negative then
      Inc(I);
    N := 0;
    Digits := 0;
    while (I <= Length(Value)) and (Value[I] in ['0'..'9']) do
    begin
      if N <= MaxInt then
        N := N * 10 + Ord(Value[I]) - Ord('0');
      Inc(Digits);
      Inc(I);
    end;
    if Digits = 0 then
      Exit;
    if N > MaxInt then
    begin
      Result := 2;
      Exit;
    end;
    SetLength(Starts, Count + 1);
    if Negative then
      Starts[Count] := -Integer(N)
    else
      Starts[Count] := Integer(N);
    Inc(Count);
    if I > Length(Value) then
      Break;
    { white space before the next integer }
    Digits := I;
    while (I <= Length(Value)) and (Value[I] in [' ', #9, #10, #13]) do
      Inc(I);
    if I = Digits then
      Exit;
  until False;
  Result := 0;
end;

{ a yes/no attribute (also true/false and 1/0, as Saxon accepts them;
  absent: no) }
function XsltIsYesNo(const V: TLandrixXmlUtf8): Boolean;
begin
  Result := (V = 'yes') or (V = 'no') or (V = 'true') or (V = 'false') or (V = '1') or (V = '0');
end;

function TCompiler.YesNoAttr(M: TModule; E: Integer; const Local: TLandrixXmlUtf8): Boolean;
var
  V: TLandrixXmlUtf8;
begin
  Result := False;
  if not Attr(M, E, Local, V) then
    Exit;
  V := Trim8(V);
  if (V = 'yes') or (V = 'true') or (V = '1') then
    Result := True
  else if (V <> 'no') and (V <> 'false') and (V <> '0') then
    Fail(M, E, 'XTSE0020', LandrixXmlUtf8ToString(Local) + '="' + LandrixXmlUtf8ToString(V) +
      '" is neither yes nor no');
end;

procedure TCompiler.CompileWithParams(M: TModule; E: Integer; Scope: TScope; Instr: TXsltInstr);
var
  C, I: Integer;
  P: TXsltWithParam;
begin
  C := M.Tree.FirstChild(E);
  while C >= 0 do
  begin
    if IsXsl(M, C, 'with-param') then
    begin
      P := TXsltWithParam.Create;
      Instr.Params.Add(P);
      P.BaseUri := StaticBase(M, C);
      P.Name := DeclName(M, C, ReqAttr(M, C, 'name'));
      P.Tunnel := YesNoAttr(M, C, 'tunnel');
      for I := 0 to Integer(Instr.Params.Count) - 2 do
        if TXsltWithParam(Instr.Params[I]).Name = P.Name then
          Fail(M, C, 'XTSE0670', 'two xsl:with-param with the name ' + LandrixXmlUtf8ToString(P.Name));
      P.Select := CompileAttr(M, C, 'select', Scope);
      P.HasAs := BindingType(M, C, Scope, P.AsType);
      if P.Select = nil then
        CompileBody(M, C, Scope, P.Body, -1)
      else
        CheckSelectOnly(M, C, 'XTSE0620');
    end
    else if IsXsl(M, C, 'sort') and (Instr.Kind = xskApplyTemplates) then
      CompileSortKey(M, C, Scope, Instr)
    else if IsXsl(M, C, 'fallback') and ((Instr.Kind = xskNextMatch) or (Instr.Kind = xskEvaluate)) then
      { only for an instruction that is not available (xsl:evaluate:
        CompileEvaluate compiles it) }
    else if (M.Tree.Kind[C] = xnkElement) or
      ((M.Tree.Kind[C] = xnkText) and (Trim8(M.Tree.ValueUtf8(C)) <> '')) then
      Fail(M, C, 'XTSE0010', 'only xsl:with-param is allowed here');
    C := M.Tree.NextSibling[C];
  end;
end;

function XsltCollationKind(const Uri: TLandrixXmlUtf8; Xslt40: Boolean;
  out Collation: TLandrixXmlXPathCollation): Integer;

  function Starts(const Prefix: TLandrixXmlUtf8): Boolean;
  begin
    Result := Copy(Uri, 1, Length(Prefix)) = Prefix;
  end;

begin
  if LandrixXmlXPathCollationKnown(Uri, XsltProfile[Xslt40], Collation) then
    Result := 0
  else if (Uri = 'http://www.w3.org/2013/collation/UCA') or Starts('http://www.w3.org/2013/collation/UCA?') or
    (Uri = 'http://saxon.sf.net/collation') or Starts('http://saxon.sf.net/collation?') then
    Result := 1
  else
    Result := 2;
end;

{ a collation attribute (literal, after trimming; resolved against the
  static base URI): XTDE1035 (xsl:sort), XTDE1110 (xsl:for-each-group)
  or XTSE1210 (xsl:key) for an unknown one (Saxon raises the dynamic ones
  when compiling too) }
function CheckCollation(C: TCompiler; M: TModule; E: Integer;
  const V, Code: TLandrixXmlUtf8): TLandrixXmlXPathCollation;
begin
  case XsltCollationKind(LandrixXmlXPathResolveUri(V, C.StaticBase(M, E)), C.FC.Xslt40, Result) of
    1:
      C.Unsupported(M, E, 'the collation "' + LandrixXmlUtf8ToString(V) + '"');
    2:
      C.Fail(M, E, LandrixXmlUtf8ToString(Code), 'the collation "' + LandrixXmlUtf8ToString(V) + '" is not known');
  end;
end;

{ the value of an attribute value template without expressions }
function AvtLiteral(A: TXsltAvt; out Value: TLandrixXmlUtf8): Boolean;
var
  I: Integer;
begin
  Value := '';
  Result := (A <> nil) and A.IsLiteral;
  if Result then
    for I := 0 to Integer(Length(A.Parts)) - 1 do
      Value := Value + A.Parts[I];
end;

{ xsl:sort E, a sort key of Instr }
procedure TCompiler.CompileSortKey(M: TModule; E: Integer; Scope: TScope; Instr: TXsltInstr);
begin
  if Instr.SortKeys = nil then
    Instr.SortKeys := TObjectList.Create;
  CompileSortOrMergeKey(M, E, Scope, Instr.SortKeys, False);
end;

{ FOER0000 for a literal lang of the key K whose order is not supported,
  unless a collation or data-type="number" makes it irrelevant (the run
  checks the rest: TSortKeys.Settings) }
procedure TCompiler.CheckSortLanguage(M: TModule; E: Integer; K: TXsltSortKey);
var
  V, DataType: TLandrixXmlUtf8;
begin
  if (K.Collation = nil) and not Attr(M, E, 'collation', V) and AvtLiteral(K.Lang, V) and
    (not Attr(M, E, 'data-type', DataType) or (Trim8(DataType) = 'text')) and
    (LandrixXmlCollationLanguage(Trim8(V)) < 0) then
    Unsupported(M, E, 'sorting with lang="' + LandrixXmlUtf8ToString(Trim8(V)) + '"');
end;

{ xsl:sort E, or xsl:merge-key E (Merge), added to Keys: select or a
  sequence constructor (the context item by default); order, data-type,
  case-order, collation and lang as attribute value templates, checked
  here where they are literal (CompileMerge calls CheckSortLanguage for
  xsl:merge-key, after it compared the keys of the merge sources), stable
  only on the first xsl:sort (xsl:merge-key has none), and the sort is
  always stable }
procedure TCompiler.CompileSortOrMergeKey(M: TModule; E: Integer; Scope: TScope; Keys: TObjectList; Merge: Boolean);
var
  K: TXsltSortKey;
  V, Literal: TLandrixXmlUtf8;
  C: Integer;
  HasContent: Boolean;
  Elem: string;
begin
  K := TXsltSortKey.Create;
  Keys.Add(K);
  K.MergeKey := Merge;
  if Merge then
    Elem := 'xsl:merge-key'
  else
    Elem := 'xsl:sort';
  K.Where := NewInstr(xskText, M, E);
  K.DefaultCollation := DefaultCollationOf(M, E);
  HasContent := False;
  C := M.Tree.FirstChild(E);
  while C >= 0 do
  begin
    { white space text kept by xml:space is content as well }
    if (M.Tree.Kind[C] = xnkElement) or (M.Tree.Kind[C] = xnkText) and
      ((Trim8(M.Tree.ValueUtf8(C)) <> '') or PreservesSpace(M.Tree, C)) then
      HasContent := True;
    C := M.Tree.NextSibling[C];
  end;
  K.Select := CompileAttr(M, E, 'select', Scope);
  if (K.Select <> nil) and HasContent then
  begin
    if Merge then
      Fail(M, E, 'XTSE3200', 'xsl:merge-key has a select attribute and content');
    Fail(M, E, 'XTSE1015', 'xsl:sort has a select attribute and content');
  end;
  if HasContent then
    CompileBody(M, E, Scope, K.Body, -1)
  else if K.Select = nil then
    K.Select := Compile(M, E, '.', Scope);
  if Attr(M, E, 'order', V) then
  begin
    K.Order := CompileAvt(M, E, V, Scope);
    if AvtLiteral(K.Order, V) and (Trim8(V) <> 'ascending') and (Trim8(V) <> 'descending') then
      Fail(M, E, 'XTSE0020', Elem + ' order is ascending or descending');
  end;
  if Attr(M, E, 'case-order', V) then
  begin
    K.CaseOrder := CompileAvt(M, E, V, Scope);
    if AvtLiteral(K.CaseOrder, V) and (Trim8(V) <> 'upper-first') and (Trim8(V) <> 'lower-first') then
      Fail(M, E, 'XTSE0020', Elem + ' case-order is upper-first or lower-first');
  end;
  if Attr(M, E, 'data-type', V) then
  begin
    K.DataType := CompileAvt(M, E, V, Scope);
    if AvtLiteral(K.DataType, V) and (Trim8(V) <> 'text') and (Trim8(V) <> 'number') then
    begin
      if Pos8(':', V) > 0 then
        Unsupported(M, E, 'a data-type of ' + Elem + ' with a prefix')
      else
        Fail(M, E, 'XTSE0020', Elem + ' data-type is text, number or a prefixed name');
    end;
  end;
  if Attr(M, E, 'lang', V) and (Trim8(V) <> '') then
  begin
    K.Lang := CompileAvt(M, E, V, Scope);
    if AvtLiteral(K.Lang, Literal) and not XPathIsLanguage(Trim8(Literal)) then
      Fail(M, E, 'XTDE0030', Elem + ' lang must be a language code');
    if not Merge then
      CheckSortLanguage(M, E, K);
  end;
  if Attr(M, E, 'collation', V) then
  begin
    K.Collation := CompileAvt(M, E, V, Scope);
    if AvtLiteral(K.Collation, V) then
      CheckCollation(Self, M, E, Trim8(V), 'XTDE1035');
  end;
  if not Merge and Attr(M, E, 'stable', V) then
  begin
    if Keys.Count > 1 then
      Fail(M, E, 'XTSE1017', 'stable is allowed on the first xsl:sort only');
    K.Stable := CompileAvt(M, E, V, Scope);
    { yes or no, also true, false, 1, 0 (XSLT 3.0) }
    if AvtLiteral(K.Stable, Literal) and not XsltIsYesNo(Trim8(Literal)) then
      Fail(M, E, 'XTSE0020', 'xsl:sort stable is yes or no');
  end;
end;

{ xsl:merge (XSLT 3.0 15, without streaming): its xsl:merge-source
  elements (each with at least one xsl:merge-key and the same number of
  them, XTSE2200), one xsl:merge-action and then xsl:fallback elements,
  which are ignored (XTSE0010 for anything else). xsl:merge-source: name
  (an NCName, XTSE0020; XTSE3190 for the name of another one), select,
  for-each-item or for-each-source (XTSE3195 for both), sort-before-merge
  and streamable (yes or no; with yes the run takes snapshots of the
  selected items, see TRun.DoMerge),
  use-accumulators, validation and type (only with for-each-source,
  XTSE0020; strict, lax and a type are not supported and rejected before,
  as for xsl:source-document). use-accumulators and streamable are accepted
  without for-each-source too (XSLT 3.0 15.3: XTSE3195), as in Saxon:
  tests/data/xslt merge-attributes; use-accumulators has no effect
  there. Merge keys
  in the same position have the same order, collation, case-order,
  data-type and lang (XTDE2210): compared here where both are literal,
  with the values Saxon gives an absent attribute (ascending, the
  default collation unless there is a lang or case-order, and none for
  the others, which so differs from every value: tests/data/xslt
  merge-key-compatible, merge-lang and err-merge-key-*), and in the run
  for the others. }
procedure TCompiler.CompileMerge(M: TModule; E: Integer; Scope: TScope; Instr: TXsltInstr);
var
  C, S, J, A, Actions: Integer;
  V, W: TLandrixXmlUtf8;
  KeyElements: array of array of Integer;

  function KeyAttribute(I: Integer): TLandrixXmlUtf8;
  begin
    case I of
      0: Result := 'order';
      1: Result := 'collation';
      2: Result := 'case-order';
      3: Result := 'data-type';
    else
      Result := 'lang';
    end;
  end;

  { the effective value of the attribute I of the xsl:merge-key K; False
    for an attribute value template with an expression }
  function Effective(K, I: Integer; out Value: TLandrixXmlUtf8): Boolean;
  var
    T: TLandrixXmlUtf8;
  begin
    Result := True;
    if not Attr(M, K, KeyAttribute(I), Value) then
    begin
      Value := '';
      if I = 0 then
        Value := 'ascending'
      else if (I = 1) and (Attr(M, K, 'case-order', T) or Attr(M, K, 'lang', T) and (Trim8(T) <> '')) then
        { the default collation does not apply }
      else if I = 1 then
        Value := LandrixXmlStringToUtf8(LandrixXmlXPathCollationUris[DefaultCollationOf(M, K)]);
      Exit;
    end;
    if (Pos8('{', Value) > 0) or (Pos8('}', Value) > 0) then
    begin
      Result := False;
      Exit;
    end;
    Value := Trim8(Value);
    if I = 1 then
      Value := LandrixXmlXPathResolveUri(Value, StaticBase(M, K));
  end;

  procedure Source(SE: Integer);
  var
    Src: TXsltMergeSource;
    D, N: Integer;
    T: TLandrixXmlUtf8;
    HasValidation, HasType: Boolean;
  begin
    Src := TXsltMergeSource.Create;
    Instr.MergeSources.Add(Src);
    N := Integer(Instr.MergeSources.Count) - 1;
    SetLength(KeyElements, N + 1);
    Src.Where := NewInstr(xskText, M, SE);
    if Attr(M, SE, 'name', T) then
    begin
      T := Trim8(T);
      if not IsNCName8(T) then
        Fail(M, SE, 'XTSE0020', 'the name of xsl:merge-source is an NCName, not "' +
          LandrixXmlUtf8ToString(T) + '"');
      for D := 0 to N - 1 do
        if TXsltMergeSource(Instr.MergeSources[D]).Name = T then
          Fail(M, SE, 'XTSE3190', 'two xsl:merge-source elements with the name ' + LandrixXmlUtf8ToString(T));
      Src.Name := T;
    end;
    if Attr(M, SE, 'for-each-item', T) and Attr(M, SE, 'for-each-source', T) then
      Fail(M, SE, 'XTSE3195', 'xsl:merge-source has for-each-item or for-each-source, not both');
    Src.ForEachItem := CompileAttr(M, SE, 'for-each-item', Scope);
    Src.ForEachSource := CompileAttr(M, SE, 'for-each-source', Scope);
    Src.Select := Compile(M, SE, ReqAttr(M, SE, 'select'), Scope);
    Src.SortBefore := YesNoAttr(M, SE, 'sort-before-merge');
    Src.Streamable := YesNoAttr(M, SE, 'streamable');
    if Attr(M, SE, 'use-accumulators', T) then
    begin
      Src.Accumulators := UseAccumulators(M, SE, T);
      AccumulatorsOf(Src.Accumulators, Src.Sets);
    end;
    HasType := Attr(M, SE, 'type', T);
    HasValidation := Attr(M, SE, 'validation', T);
    if (HasValidation or HasType) and (Src.ForEachSource = nil) then
      Fail(M, SE, 'XTSE0020', 'validation and type of xsl:merge-source need for-each-source');
    if HasValidation then
    begin
      T := Trim8(T);
      if (T <> 'strip') and (T <> 'preserve') and (T <> 'lax') and (T <> 'strict') then
        Fail(M, SE, 'XTSE0020', 'xsl:merge-source validation is strict, lax, preserve or strip, not "' +
          LandrixXmlUtf8ToString(T) + '"');
      if T = 'strict' then
        Unsupported(M, SE, 'validation="strict" of xsl:merge-source');
    end;
    if HasType then
      Unsupported(M, SE, 'a type of xsl:merge-source');
    D := M.Tree.FirstChild(SE);
    while D >= 0 do
    begin
      if M.Tree.Kind[D] = xnkText then
      begin
        if Trim8(M.Tree.ValueUtf8(D)) <> '' then
          Fail(M, SE, 'XTSE0010', 'xsl:merge-source has no text content');
      end
      else if M.Tree.Kind[D] = xnkElement then
      begin
        if not IsXsl(M, D, 'merge-key') then
          Fail(M, D, 'XTSE0010', DisplayName(M, D) + ' is not allowed in xsl:merge-source');
        CompileSortOrMergeKey(M, D, Scope, Src.Keys, True);
        SetLength(KeyElements[N], Length(KeyElements[N]) + 1);
        KeyElements[N][High(KeyElements[N])] := D;
      end;
      D := M.Tree.NextSibling[D];
    end;
    if Src.Keys.Count = 0 then
      Fail(M, SE, 'XTSE0010', 'xsl:merge-source needs an xsl:merge-key');
  end;

begin
  KeyElements := nil;
  Instr.MergeSources := TObjectList.Create;
  Actions := 0;
  C := M.Tree.FirstChild(E);
  while C >= 0 do
  begin
    if M.Tree.Kind[C] = xnkText then
    begin
      if Trim8(M.Tree.ValueUtf8(C)) <> '' then
        Fail(M, E, 'XTSE0010', 'xsl:merge has no text content');
    end
    else if M.Tree.Kind[C] = xnkElement then
    begin
      if IsXsl(M, C, 'fallback') then
      begin
        { an XSLT 3.0 processor ignores it }
        if Actions = 0 then
          Fail(M, C, 'XTSE0010', 'xsl:fallback follows the xsl:merge-action of xsl:merge');
      end
      else if IsXsl(M, C, 'merge-source') and (Actions = 0) then
        Source(C)
      else if IsXsl(M, C, 'merge-action') and (Actions = 0) then
      begin
        Inc(Actions);
        CompileBody(M, C, Scope, Instr.Body, -1);
      end
      else if IsXsl(M, C, 'merge-action') then
        Fail(M, C, 'XTSE0010', 'xsl:merge has one xsl:merge-action')
      else if IsXsl(M, C, 'merge-source') then
        Fail(M, C, 'XTSE0010', 'xsl:merge-source precedes the xsl:merge-action')
      else
        Fail(M, C, 'XTSE0010', DisplayName(M, C) + ' is not allowed in xsl:merge');
    end;
    C := M.Tree.NextSibling[C];
  end;
  if Instr.MergeSources.Count = 0 then
    Fail(M, E, 'XTSE0010', 'xsl:merge needs an xsl:merge-source');
  if Actions = 0 then
    Fail(M, E, 'XTSE0010', 'xsl:merge needs an xsl:merge-action');
  for S := 1 to Integer(Length(KeyElements)) - 1 do
  begin
    if Length(KeyElements[S]) <> Length(KeyElements[0]) then
      Fail(M, E, 'XTSE2200', 'the xsl:merge-source elements of an xsl:merge have the same number of ' +
        'xsl:merge-key elements');
    for J := 0 to Integer(Length(KeyElements[0])) - 1 do
      for A := 0 to 4 do
        if Effective(KeyElements[0][J], A, V) and Effective(KeyElements[S][J], A, W) and (V <> W) then
          Fail(M, E, 'XTDE2210', 'the merge keys ' + IntToStr(J + 1) + ' of two xsl:merge-source elements ' +
            'differ in ' + LandrixXmlUtf8ToString(KeyAttribute(A)));
  end;
  for S := 0 to Integer(Length(KeyElements)) - 1 do
    for J := 0 to Integer(Length(KeyElements[S])) - 1 do
      CheckSortLanguage(M, KeyElements[S][J], TXsltSortKey(TXsltMergeSource(Instr.MergeSources[S]).Keys[J]));
end;

{ xsl:analyze-string: select, regex and flags (a literal regex and flags
  are checked here: XTDE1140, XTDE1145; one that matches the empty string
  is allowed since XSLT 3.0), then xsl:matching-substring and
  xsl:non-matching-substring in this order, at least one of them
  (XTSE1130), and after them xsl:fallback }
procedure TCompiler.CompileAnalyzeString(M: TModule; E: Integer; Scope: TScope; Instr: TXsltInstr);
var
  V, Pattern, Flags: TLandrixXmlUtf8;
  C: Integer;
  HasMatching, HasNonMatching, HasFallbacks: Boolean;
  R: TLandrixXmlRegex;
  Mode: TLandrixXmlRegexMode;
begin
  Instr.Select := Compile(M, E, ReqAttr(M, E, 'select'), Scope);
  if FXslt40 and Attr(M, E, 'compiled-regex', V) then
  begin
    { instead of regex and flags: an fn:compiled-regex-record }
    Instr.Test := Compile(M, E, V, Scope);
    if Attr(M, E, 'regex', V) or Attr(M, E, 'flags', V) then
      Fail(M, E, 'XTSE1132', 'xsl:analyze-string has compiled-regex or regex and flags, not both');
  end
  else if FXslt40 and not Attr(M, E, 'regex', V) then
    Fail(M, E, 'XTSE1132', 'xsl:analyze-string needs regex or compiled-regex')
  else
    Instr.RegexAvt := CompileAvt(M, E, ReqAttr(M, E, 'regex'), Scope);
  if Attr(M, E, 'flags', V) then
    Instr.FlagsAvt := CompileAvt(M, E, V, Scope);
  Flags := '';
  Mode := xrmXPath31;
  if FXslt40 then
    Mode := xrmXPath40;
  if (Instr.RegexAvt <> nil) and AvtLiteral(Instr.RegexAvt, Pattern) and ((Instr.FlagsAvt = nil) or AvtLiteral(Instr.FlagsAvt, Flags)) then
  begin
    if not LandrixXmlRegexFlagsValid(Flags, Mode) then
      Fail(M, E, 'XTDE1145', 'invalid regular expression flags "' + LandrixXmlUtf8ToString(Flags) + '"');
    R := nil;
    try
      try
        R := TLandrixXmlRegex.Create(Pattern, Mode, Flags);
      except
        on X: ELandrixXmlError do
          if X.Code = xecRegex then
            Fail(M, E, 'XTDE1140', 'invalid regular expression: ' + X.Message)
          else
            raise;
      end;

    finally
      R.Free;
    end;
  end;
  HasMatching := False;
  HasNonMatching := False;
  HasFallbacks := False;
  C := M.Tree.FirstChild(E);
  while C >= 0 do
  begin
    if IsXsl(M, C, 'matching-substring') and not HasMatching and not HasNonMatching and not HasFallbacks then
    begin
      HasMatching := True;
      CompileSelected(M, C, 'select', 'XTSE3185', Scope, Instr.Body);
    end
    else if IsXsl(M, C, 'non-matching-substring') and not HasNonMatching and not HasFallbacks then
    begin
      HasNonMatching := True;
      Instr.NonMatching := TObjectList.Create;
      CompileSelected(M, C, 'select', 'XTSE3185', Scope, Instr.NonMatching);
    end
    else if IsXsl(M, C, 'fallback') then
      { for an XSLT 1.0 processor only }
      HasFallbacks := True
    else if (M.Tree.Kind[C] = xnkElement) or (M.Tree.Kind[C] = xnkText) and
      (Trim8(M.Tree.ValueUtf8(C)) <> '') then
      Fail(M, C, 'XTSE0010', 'xsl:analyze-string contains xsl:matching-substring, ' +
        'xsl:non-matching-substring and xsl:fallback, in this order');
    C := M.Tree.NextSibling[C];
  end;
  if not HasMatching and not HasNonMatching then
    Fail(M, E, 'XTSE1130', 'xsl:analyze-string needs xsl:matching-substring or xsl:non-matching-substring');
end;

{ XSLT 4.0: the value of E is that of its attribute Local (then content
  is the error Code) or of its sequence constructor; compiled into Body }
procedure TCompiler.CompileSelected(M: TModule; E: Integer; const Local: TLandrixXmlUtf8; const Code: string;
  Scope: TScope; Body: TObjectList);
var
  I: TXsltInstr;
  V: TLandrixXmlUtf8;
begin
  if FXslt40 and Attr(M, E, Local, V) then
  begin
    I := NewInstr(xskSequence, M, E);
    Body.Add(I);
    I.Select := Compile(M, E, V, Scope);
    CheckSelectOnly(M, E, Code);
  end
  else
    CompileBody(M, E, Scope, Body, -1);
end;

{ xsl:choose and xsl:switch (XSLT 4.0 8.3): an xskChoose. For xsl:switch
  Select is the selector and Slot the slot of its value, the next slot
  that of the value of a test attribute; Test compares the two with the
  collation of the instruction. }
function TCompiler.CompileSwitch(M: TModule; E: Integer; Scope: TScope): TXsltInstr;
const
  Selector: TLandrixXmlUtf8 = 'Q{' + XsltInternalNamespace + '}selector';
  Value: TLandrixXmlUtf8 = 'Q{' + XsltInternalNamespace + '}value';
var
  C, Count: Integer;
  HasOtherwise, HasFallback, Switch: Boolean;
  W: TXsltInstr;
  Name: string;
begin
  Switch := IsXsl(M, E, 'switch');
  Name := DisplayName(M, E);
  Result := NewInstr(xskChoose, M, E);
  try
    if Switch then
    begin
      Result.Select := Compile(M, E, ReqAttr(M, E, 'select'), Scope);
      ParseTypeText(M, E, 'Q{http://www.w3.org/2001/XMLSchema}anyAtomicType', Scope, Result.AsType);
      Result.Slot := Scope.NextSlot;
      Inc(Scope.NextSlot, 2);
      if Scope.NextSlot > Scope.MaxSlot then
        Scope.MaxSlot := Scope.NextSlot;
      Count := Scope.Count;
      Scope.Add(Selector, '{' + XsltInternalNamespace + '}selector', Result.Slot);
      Scope.Add(Value, '{' + XsltInternalNamespace + '}value', Result.Slot + 1);
      Result.Test := Compile(M, E, '$' + Selector + ' = $' + Value, Scope);
      Scope.Count := Count;
    end;
    HasOtherwise := False;
    HasFallback := False;
    C := M.Tree.FirstChild(E);
    while C >= 0 do
    begin
      if HasFallback and (IsXsl(M, C, 'when') or IsXsl(M, C, 'otherwise')) then
        Fail(M, C, 'XTSE0010', 'xsl:fallback comes last in xsl:switch');
      if IsXsl(M, C, 'when') then
      begin
        if HasOtherwise then
          Fail(M, C, 'XTSE0010', 'xsl:when after xsl:otherwise');
        W := NewInstr(xskWhen, M, C);
        Result.Branches.Add(W);
        W.Test := Compile(M, C, ReqAttr(M, C, 'test'), Scope);
        CompileSelected(M, C, 'select', 'XTSE3185', Scope, W.Body);
      end
      else if IsXsl(M, C, 'otherwise') then
      begin
        if HasOtherwise then
          Fail(M, C, 'XTSE0010', Name + ' has one xsl:otherwise, after the xsl:when elements');
        HasOtherwise := True;
        CompileSelected(M, C, 'select', 'XTSE3185', Scope, Result.Body);
      end
      else if Switch and IsXsl(M, C, 'fallback') then
        { for a processor of an earlier version }
        HasFallback := True
      else if (M.Tree.Kind[C] = xnkElement) or
        ((M.Tree.Kind[C] = xnkText) and (Trim8(M.Tree.ValueUtf8(C)) <> '')) then
        Fail(M, C, 'XTSE0010', Name + ' contains xsl:when and xsl:otherwise only');
      C := M.Tree.NextSibling[C];
    end;
    if Result.Branches.Count = 0 then
      Fail(M, E, 'XTSE0010', Name + ' needs an xsl:when');
  except
    Result.Free;
    raise;
  end;
end;

{ whether an xsl:sort comes after C among its siblings before any other
  element or text that is not white space }
function TCompiler.SortFollows(M: TModule; C: Integer): Boolean;
begin
  Result := False;
  C := M.Tree.NextSibling[C];
  while C >= 0 do
  begin
    if IsXsl(M, C, 'sort') then
    begin
      Result := True;
      Exit;
    end;
    if (M.Tree.Kind[C] = xnkElement) or (M.Tree.Kind[C] = xnkText) and (Trim8(M.Tree.ValueUtf8(C)) <> '') then
      Exit;
    C := M.Tree.NextSibling[C];
  end;
end;

{ the xsl:sort children at the start of E as sort keys of Instr; the
  first child after them (-2 if there is none) }
function TCompiler.CompileSorts(M: TModule; E: Integer; Scope: TScope; Instr: TXsltInstr): Integer;
var
  C: Integer;
begin
  C := M.Tree.FirstChild(E);
  while C >= 0 do
  begin
    if IsXsl(M, C, 'sort') then
      CompileSortKey(M, C, Scope, Instr)
    else if (M.Tree.Kind[C] = xnkElement) or (M.Tree.Kind[C] = xnkText) and
      (Trim8(M.Tree.ValueUtf8(C)) <> '') then
      Break
    else if (M.Tree.Kind[C] = xnkText) and PreservesSpace(M.Tree, C) and not SortFollows(M, C) then
      { white space kept by xml:space after the last xsl:sort: content
        (before an xsl:sort it is dropped, as Saxon does) }
      Break;
    C := M.Tree.NextSibling[C];
  end;
  Result := C;
  if Result < 0 then
    Result := -2;
end;

{ the xsl:param E with required="yes" has no default value: neither a
  select attribute nor content (XTSE0010) }
procedure TCompiler.CheckRequired(M: TModule; E: Integer);
var
  V: TLandrixXmlUtf8;
begin
  if Attr(M, E, 'select', V) or HasContent(M, E) then
    Fail(M, E, 'XTSE0010', 'a parameter with required="yes" has no default value');
end;

function TCompiler.CompileVariable(M: TModule; E: Integer; Scope: TScope; Param: Boolean): TXsltInstr;
var
  Lexical: TLandrixXmlUtf8;
begin
  Result := NewInstr(xskVariable, M, E);
  try
    Result.IsParam := Param;
    Lexical := Trim8(ReqAttr(M, E, 'name'));
    Result.VarName := DeclName(M, E, Lexical);
    if Param then
    begin
      { yes, true or 1 (XTSE0020 for another value) }
      Result.Required := YesNoAttr(M, E, 'required');
      if Result.Required then
        CheckRequired(M, E);
      Result.Tunnel := YesNoAttr(M, E, 'tunnel');
    end;
    Result.Select := CompileAttr(M, E, 'select', Scope);
    Result.HasAs := BindingType(M, E, Scope, Result.AsType);
    if Result.Select = nil then
      CompileBody(M, E, Scope, Result.Body, -1)
    else
      CheckSelectOnly(M, E, 'XTSE0620');
    { visible after the declaration }
    Result.Slot := Scope.NextSlot;
    Inc(Scope.NextSlot);
    if Scope.NextSlot > Scope.MaxSlot then
      Scope.MaxSlot := Scope.NextSlot;
    Scope.Add(Lexical, Result.VarName, Result.Slot);
  except
    Result.Free;
    raise;
  end;
end;

{ an element with a select attribute must be empty (white space that
  xml:space keeps counts; comments and processing instructions do not):
  Code is the error code of the element; xsl:sequence may hold
  xsl:fallback (XSLT 3.0, as Saxon) }
procedure TCompiler.CheckSelectOnly(M: TModule; E: Integer; const Code: string);
var
  C: Integer;
begin
  C := M.Tree.FirstChild(E);
  while C >= 0 do
  begin
    if ((M.Tree.Kind[C] = xnkElement) and not (((Code = 'XTSE3185') or (Code = 'XTSE3280')) and
      IsXsl(M, C, 'fallback'))) or
      (M.Tree.Kind[C] = xnkText) and ((Trim8(M.Tree.ValueUtf8(C)) <> '') or PreservesSpace(M.Tree, C) or
      IsXsl(M, E, 'text')) then
      Fail(M, E, Code, DisplayName(M, E) + ' with a select attribute must be empty');
    C := M.Tree.NextSibling[C];
  end;
end;

{ The value of an instruction of XSLT 4.0: its select or its sequence
  constructor (XTSE3185 for both; xsl:fallback is allowed) }
procedure TCompiler.CompileSelectOrBody(M: TModule; E: Integer; Scope: TScope; Instr: TXsltInstr);
begin
  Instr.Select := CompileAttr(M, E, 'select', Scope);
  if Instr.Select = nil then
    CompileBody(M, E, Scope, Instr.Body, -1)
  else
    CheckSelectOnly(M, E, 'XTSE3185');
end;

{ What xsl:map and xsl:record of XSLT 4.0 have in common (21.1.1): the maps
  to merge and duplicates }
procedure TCompiler.CompileMap(M: TModule; E: Integer; Scope: TScope; Instr: TXsltInstr);
begin
  Instr.Test := CompileAttr(M, E, 'duplicates', Scope);
  CompileSelectOrBody(M, E, Scope, Instr);
end;

{ The labeled record type with this name (XSLT 4.0 21.3): XPST0051 for an
  unknown type, XTSE0020 for one that is no labeled record type }
procedure TCompiler.ParseRecordName(M: TModule; E: Integer; const Name: TLandrixXmlUtf8;
  out T: TLandrixXmlXPathSequenceType);
begin
  { a name, no other type }
  TypeName(M, E, Name);
  ParseTypeText(M, E, Name, nil, T);
  if (T.Kind <> xtkRecord) or (T.Parts <> nil) or (T.LocalName = '') then
    Fail(M, E, 'XTSE0020', LandrixXmlUtf8ToString(Name) + ' is no labeled record type');
end;

{ xsl:iterate (XSLT 3.0): select, the parameters (each with a value: no
  required, no tunnel, XTSE3520 for one that would need a value), the
  xsl:on-completion after them (without the focus; it sees the
  parameters, not the variables of the body), then the body }
procedure TCompiler.CompileIterate(M: TModule; E: Integer; Scope: TScope; Instr: TXsltInstr);
var
  C, D, I, SavedCount: Integer;
  P, W: TXsltInstr;
  V, S: TLandrixXmlUtf8;
  Started: Boolean;
begin
  Instr.Select := Compile(M, E, ReqAttr(M, E, 'select'), Scope);
  SavedCount := Scope.Count;
  try
    Started := False;
    C := M.Tree.FirstChild(E);
    while C >= 0 do
    begin
      if IsXsl(M, C, 'param') then
      begin
        if Started then
          Fail(M, C, 'XTSE0010', 'the xsl:param elements of xsl:iterate come first');
        if YesNoAttr(M, C, 'tunnel') then
          Fail(M, C, 'XTSE0020', 'a parameter of xsl:iterate cannot be a tunnel parameter');
        if Attr(M, C, 'static', V) then
          Fail(M, C, 'XTSE0090', 'a parameter of xsl:iterate has no attribute static');
        P := CompileVariable(M, C, Scope, True);
        Instr.Branches.Add(P);
        { required="yes" is XTDE0700 when it runs, as in Saxon }
        for I := 0 to Integer(Instr.Branches.Count) - 2 do
          if TXsltInstr(Instr.Branches[I]).VarName = P.VarName then
            Fail(M, C, 'XTSE0580', 'two parameters of xsl:iterate have the same name');
        if not P.Required and P.HasAs and (P.Select = nil) and (P.Body.Count = 0) and (P.AsType.Kind <> xtkEmpty) and
          not (P.AsType.Occurrence in [xocOptional, xocMany]) then
          Fail(M, C, 'XTSE3520', 'the parameter ' + LandrixXmlUtf8ToString(P.VarName) +
            ' of xsl:iterate needs an initial value: its type does not allow the empty sequence');
      end
      else if IsXsl(M, C, 'on-completion') then
      begin
        if Started then
          Fail(M, C, 'XTSE0010', 'xsl:on-completion comes first in xsl:iterate after the xsl:param elements');
        Started := True;
        W := NewInstr(xskSequence, M, C);
        Instr.Completion := W;
        W.Select := CompileAttr(M, C, 'select', Scope);
        if W.Select = nil then
          CompileBody(M, C, Scope, W.Body, -1)
        else if HasContent(M, C) then
          Fail(M, C, 'XTSE3125', 'xsl:on-completion with a select attribute must be empty');
      end
      else if M.Tree.Kind[C] = xnkElement then
        Break
      else if M.Tree.Kind[C] = xnkText then
      begin
        { the text up to the next element (comments and processing
          instructions between): content if it is not white space, or
          white space xml:space keeps that no declaration follows }
        S := '';
        D := C;
        while (D >= 0) and (M.Tree.Kind[D] in [xnkText, xnkComment, xnkProcessingInstruction]) do
        begin
          if M.Tree.Kind[D] = xnkText then
            S := S + M.Tree.ValueUtf8(D);
          D := M.Tree.NextSibling[D];
        end;
        if (Trim8(S) <> '') or PreservesSpace(M.Tree, C) and not ((D >= 0) and (IsXsl(M, D, 'param') or
          IsXsl(M, D, 'on-completion'))) then
          Break;
      end;
      C := M.Tree.NextSibling[C];
    end;
    if C >= 0 then
    begin
      FIterates.Add(Instr);
      try
        CompileBody(M, E, Scope, Instr.Body, C);
      finally
        FIterates.Delete(FIterates.Count - 1);
      end;
    end;
  finally
    { the parameters are not visible after xsl:iterate }
    Scope.Count := SavedCount;
  end;
end;

{ xsl:break and xsl:next-iteration in a tail position of the body of an
  xsl:iterate, checked as Saxon checks it (XTSE3120 also outside
  xsl:iterate, where XTSE0010 would do too): the nearest ancestor other
  than xsl:if, xsl:choose, xsl:when and xsl:otherwise is xsl:iterate, and
  it is the last instruction of its parent (xsl:fallback aside), the
  xsl:if or xsl:choose around it likewise up to the xsl:iterate }
procedure TCompiler.CheckTail(M: TModule; E: Integer);
var
  P, N, A: Integer;
  L: string;
begin
  L := DisplayName(M, E);
  P := M.Tree.Parent[E];
  while IsXsl(M, P, 'if') or IsXsl(M, P, 'choose') or IsXsl(M, P, 'switch') or IsXsl(M, P, 'when') or
    IsXsl(M, P, 'otherwise') or
    IsXsl(M, P, 'try') or IsXsl(M, P, 'catch') do
    P := M.Tree.Parent[P];
  if not IsXsl(M, P, 'iterate') then
    Fail(M, E, 'XTSE3120', L + ' is not allowed within ' + DisplayName(M, P));
  N := E;
  while True do
  begin
    A := M.Tree.NextSibling[N];
    while A >= 0 do
    begin
      { the xsl:catch elements after the sequence constructor of xsl:try }
      if (M.Tree.Kind[A] = xnkElement) and not IsXsl(M, A, 'fallback') and
        not (IsXsl(M, A, 'catch') and IsXsl(M, M.Tree.Parent[N], 'try')) or (M.Tree.Kind[A] = xnkText) and
        ((Trim8(M.Tree.ValueUtf8(A)) <> '') or PreservesSpace(M.Tree, A)) then
        Fail(M, E, 'XTSE3120', L + ' must be the last instruction of the xsl:iterate body');
      A := M.Tree.NextSibling[A];
    end;
    P := M.Tree.Parent[N];
    if IsXsl(M, P, 'iterate') then
      Exit;
    { xsl:try: the last instruction of its sequence constructor or of an
      xsl:catch is in tail position if the xsl:try is }
    if IsXsl(M, P, 'if') or IsXsl(M, P, 'try') then
      N := P
    else if IsXsl(M, P, 'when') or IsXsl(M, P, 'otherwise') or IsXsl(M, P, 'catch') then
      N := M.Tree.Parent[P]
    else
      Fail(M, E, 'XTSE3120', L + ' must be the last instruction of the xsl:iterate body');
  end;
end;

{ xsl:next-iteration: its xsl:with-param elements set parameters of the
  xsl:iterate around it (XTSE3130 for another name), no tunnel ones }
{ xsl:evaluate (XSLT 3.0 10.4). The target expression is compiled when
  the instruction runs (TRun.DoEvaluate); here its static context is
  prepared as far as the stylesheet gives it (XSLT 3.0 10.4.1): the
  namespaces of the instruction without the default one and
  xpath-default-namespace (used unless namespace-context is given), and
  the functions. Of the function table the target expression calls: the
  functions of XPath that the table holds (format-date ..., generate-id,
  format-number with the decimal formats of the package; doc,
  doc-available, unparsed-text ..., json-doc, here those of the base
  index EvaluateBlock, which take the static base URI of the calling
  expression), copy-of and snapshot (as Saxon HE 12.9, tests/data/xslt
  evaluate-functions) and the stylesheet functions that are not private
  (added when the instruction runs, see TXsltCompiled.EvaluateFunctions).
  The other functions of XSLT (current, key, document,
  system-property ...) are not there (XTDE3160), but fn:function-lookup
  finds them and the private stylesheet functions (as Saxon HE 12.9 but
  for current-group#0 and current-grouping-key#0, whose lookup fails
  there: tests/data/xslt evaluate-function-lookup; XSLT 3.0 10.4.2 allows
  functions that are available dynamically only). }
procedure TCompiler.CompileEvaluate(M: TModule; E: Integer; Scope: TScope; Instr: TXsltInstr);
var
  Ev: TXsltEvaluate;
  V, Uri, Name: TLandrixXmlUtf8;
  Prefixes: TLandrixXmlUtf8Array;
  Flags: TLandrixXmlXPathFunctionFlags;
  I, C, N, K: Integer;
  Hide, LookupOnly: Boolean;
begin
  Ev := TXsltEvaluate.Create;
  Instr.Evaluate := Ev;
  FHasEvaluate := True;
  Ev.Index := FAll.EvaluateCount;
  Inc(FAll.EvaluateCount);
  Ev.XPath := Compile(M, E, ReqAttr(M, E, 'xpath'), Scope);
  Ev.ContextItem := CompileAttr(M, E, 'context-item', Scope);
  Ev.WithParams := CompileAttr(M, E, 'with-params', Scope);
  Ev.NamespaceContext := CompileAttr(M, E, 'namespace-context', Scope);
  if Attr(M, E, 'base-uri', V) then
    Ev.BaseUri := CompileAvt(M, E, V, Scope);
  if Attr(M, E, 'schema-aware', V) then
  begin
    Ev.SchemaAware := CompileAvt(M, E, V, Scope);
    if Ev.SchemaAware.IsLiteral then
      YesNoAttr(M, E, 'schema-aware');
  end;
  if FXslt40 and Attr(M, E, 'trusted', V) then
  begin
    Ev.Trusted := CompileAvt(M, E, V, Scope);
    if Ev.Trusted.IsLiteral then
      YesNoAttr(M, E, 'trusted');
  end;
  Instr.HasAs := ParseType(M, E, Scope, Instr.AsType);
  CompileWithParams(M, E, Scope, Instr);
  for I := 0 to Integer(Instr.Params.Count) - 1 do
    if TXsltWithParam(Instr.Params[I]).Tunnel then
      { XSLT 3.0 9.10: tunnel must be omitted or no here (Saxon HE
        12.9 takes the attribute and leaves the parameter out. Saxon
        difference: evaluate-tunnel-param) }
      Fail(M, E, 'XTSE0020', 'xsl:with-param in xsl:evaluate cannot be a tunnel parameter');
  { what the instruction does while dynamic evaluation is not allowed }
  C := M.Tree.FirstChild(E);
  while C >= 0 do
  begin
    if IsXsl(M, C, 'fallback') then
    begin
      Instr.HasFallback := True;
      CompileBody(M, C, Scope, Instr.Body, -1);
    end;
    C := M.Tree.NextSibling[C];
  end;
  Ev.DefaultNamespace := XPathDefaultNamespace(M, E);
  Ev.DefaultCollation := DefaultCollationOf(M, E);
  Prefixes := M.InScopePrefixes(E);
  N := 0;
  SetLength(Ev.Prefixes, Length(Prefixes));
  SetLength(Ev.Uris, Length(Prefixes));
  for I := 0 to Integer(Length(Prefixes)) - 1 do
    if (Prefixes[I] <> '') and (Prefixes[I] <> 'xml') and M.LookupNamespace(E, Prefixes[I], Uri) and
      (Uri <> '') then
    begin
      Ev.Prefixes[N] := Prefixes[I];
      Ev.Uris[N] := Uri;
      Inc(N);
    end;
  SetLength(Ev.Prefixes, N);
  SetLength(Ev.Uris, N);
  N := Integer(Length(FAll.FunctionNames));
  SetLength(Ev.FunctionUris, N);
  SetLength(Ev.FunctionNames, N);
  SetLength(Ev.FunctionFlags, N);
  for I := 0 to N - 1 do
  begin
    FunctionDecl(I, FAll.EvaluateBlock, -1, Uri, Name, Flags);
    Hide := False;
    LookupOnly := False;
    if (I >= XfnCurrent) and (I < XfnFixedCount) then
      LookupOnly := not ((I >= XfnFormatDateTime2) and (I <= XfnFormatTime5) or (I = XfnGenerateId0) or
        (I = XfnGenerateId1) or (I = XfnFormatNumber2) or (I = XfnFormatNumber3) or
        (I >= XfnCopyOf0) and (I <= XfnSnapshot1) or (I = XfnExslNodeSet) or (I = XfnMsxslNodeSet))
    else if (I >= XfnFixedCount) and (I < FAll.UserFunctionBase) and (FAll.FunctionModules[I] = FAll.EvaluateBlock) then
    begin
      K := (I - XfnFixedCount) mod XfnPerModule;
      LookupOnly := (K = XfnDocument) or (K = XfnDocument2);
    end
    else if (I >= FAll.UserFunctionBase) and (Uri = XsltNamespace) then
      { xsl:original is no function of the package }
      Hide := True;
    if Hide then
    begin
      Uri := XsltInternalNamespace;
      Name := '#m' + LandrixXmlStringToUtf8(IntToStr(I));
    end
    else if LookupOnly and (Uri <> XsltInternalNamespace) then
      Flags := Flags + [xffLookupOnly];
    Ev.FunctionUris[I] := Uri;
    Ev.FunctionNames[I] := Name;
    Ev.FunctionFlags[I] := Flags;
  end;
end;

procedure TCompiler.CompileNextIteration(M: TModule; E: Integer; Scope: TScope; Instr: TXsltInstr);
var
  I, J: Integer;
  P: TXsltWithParam;
  It: TXsltInstr;
begin
  CompileWithParams(M, E, Scope, Instr);
  It := TXsltInstr(FIterates[FIterates.Count - 1]);
  for I := 0 to Integer(Instr.Params.Count) - 1 do
  begin
    P := TXsltWithParam(Instr.Params[I]);
    if P.Tunnel then
      Fail(M, E, 'XTSE0020', 'xsl:with-param in xsl:next-iteration cannot be a tunnel parameter');
    for J := 0 to Integer(It.Branches.Count) - 1 do
      if TXsltInstr(It.Branches[J]).VarName = P.Name then
        P.Target := TXsltInstr(It.Branches[J]);
    if P.Target = nil then
      Fail(M, E, 'XTSE3130', 'the xsl:iterate has no parameter ' + LandrixXmlUtf8ToString(P.Name));
  end;
end;

{ the name tests of the errors attribute of xsl:catch (* by default): *,
  prefix:*, *:local, Q with the URI in braces and *, a QName (no prefix: no namespace; the
  default namespaces do not apply) or an EQName }
procedure TCompiler.CompileErrorTests(M: TModule; E: Integer; Instr: TXsltInstr);
var
  V, T, Uri, Local: TLandrixXmlUtf8;
  I, K, N: Integer;
  AnyUri: Boolean;
begin
  if not Attr(M, E, 'errors', V) then
    V := '*';
  V := Collapse8(V);
  N := 0;
  I := 1;
  while I <= Length(V) do
  begin
    K := I;
    while (K <= Length(V)) and (V[K] <> ' ') do
      Inc(K);
    T := Copy(V, I, K - I);
    I := K + 1;
    AnyUri := False;
    Uri := '';
    if T = '*' then
    begin
      AnyUri := True;
      Local := '*';
    end
    else if Copy(T, 1, 2) = '*:' then
    begin
      AnyUri := True;
      Local := Copy(T, 3, MaxInt);
      if not IsNCName8(Local) then
        Fail(M, E, 'XTSE0020', 'not a name test in errors: "' + LandrixXmlUtf8ToString(T) + '"');
    end
    else if (Length(T) > 2) and (T[Length(T)] = '*') and (T[Length(T) - 1] = '}') and (Copy(T, 1, 2) = 'Q{') then
    begin
      Uri := Copy(T, 3, Length(T) - 4);
      if Pos8('{', Uri) > 0 then
        Fail(M, E, 'XTSE0020', 'not a name test in errors: "' + LandrixXmlUtf8ToString(T) + '"');
      Local := '*';
    end
    else if (Length(T) > 2) and (T[Length(T)] = '*') and (T[Length(T) - 1] = ':') then
    begin
      Local := Copy(T, 1, Length(T) - 2);
      if not IsNCName8(Local) then
        Fail(M, E, 'XTSE0020', 'not a name test in errors: "' + LandrixXmlUtf8ToString(T) + '"');
      if not M.LookupNamespace(E, Local, Uri) then
        Fail(M, E, 'XTSE0280', 'the prefix ' + LandrixXmlUtf8ToString(Local) + ' is not declared');
      Local := '*';
    end
    else
    begin
      Local := QNameToClark(M, E, T, False);
      if Copy(Local, 1, 1) = '{' then
      begin
        K := Pos8('}', Local);
        Uri := Copy(Local, 2, K - 2);
        Local := Copy(Local, K + 1, MaxInt);
      end;
    end;
    SetLength(Instr.ErrorUris, N + 1);
    SetLength(Instr.ErrorLocals, N + 1);
    SetLength(Instr.ErrorAnyUri, N + 1);
    Instr.ErrorUris[N] := Uri;
    Instr.ErrorLocals[N] := Local;
    Instr.ErrorAnyUri[N] := AnyUri;
    Inc(N);
  end;
end;

{ xsl:try (XSLT 3.0): select or the sequence constructor before the first
  xsl:catch (XTSE3140 for both), then xsl:catch and xsl:fallback only
  (XTSE0010 for anything else and for none of xsl:catch). Each xsl:catch
  sees the variables err:code, err:description, err:value, err:module,
  err:line-number, err:column-number and err:additional in seven slots of
  its own, in XSLT 4.0 also err:stack-trace and err:map in two more
  (TRun.DoTry binds them). rollback-output is checked only: the
  run always keeps the output of xsl:try until it succeeds. }
procedure TCompiler.CompileTry(M: TModule; E: Integer; Scope: TScope; Instr: TXsltInstr);
const
  ErrNames: array[0..8] of TLandrixXmlUtf8 = ('code', 'description', 'value', 'module', 'line-number',
    'column-number', 'additional', 'stack-trace', 'map');
  LastErrName: array[Boolean] of Integer = (6, 8);
var
  C, First, K, SavedCount: Integer;
  Content: Boolean;
  Catch: TXsltInstr;
begin
  Instr.Select := CompileAttr(M, E, 'select', Scope);
  { yes or no (XTSE0020 for another value) }
  YesNoAttr(M, E, 'rollback-output');
  First := -1;
  Content := False;
  C := M.Tree.FirstChild(E);
  while C >= 0 do
  begin
    if IsXsl(M, C, 'catch') then
    begin
      First := C;
      Break;
    end;
    if (M.Tree.Kind[C] = xnkElement) and not IsXsl(M, C, 'fallback') or (M.Tree.Kind[C] = xnkText) and
      ((Trim8(M.Tree.ValueUtf8(C)) <> '') or PreservesSpace(M.Tree, C)) then
      Content := True;
    C := M.Tree.NextSibling[C];
  end;
  if First < 0 then
    Fail(M, E, 'XTSE0010', 'xsl:try needs an xsl:catch');
  if (Instr.Select <> nil) and Content then
    Fail(M, E, 'XTSE3140', 'xsl:try with a select attribute has xsl:catch and xsl:fallback only');
  if Instr.Select = nil then
    CompileBody(M, E, Scope, Instr.Body, -1, First);
  C := First;
  while C >= 0 do
  begin
    if IsXsl(M, C, 'catch') then
    begin
      Catch := NewInstr(xskCatch, M, C);
      Instr.Branches.Add(Catch);
      CompileErrorTests(M, C, Catch);
      SavedCount := Scope.Count;
      Catch.Slot := Scope.NextSlot;
      for K := 0 to LastErrName[FXslt40] do
      begin
        Scope.Add('err:' + ErrNames[K], XsltClarkOf(XsltErrorNamespace, ErrNames[K]), Scope.NextSlot);
        Inc(Scope.NextSlot);
      end;
      if Scope.NextSlot > Scope.MaxSlot then
        Scope.MaxSlot := Scope.NextSlot;
      Catch.Select := CompileAttr(M, C, 'select', Scope);
      if Catch.Select = nil then
        CompileBody(M, C, Scope, Catch.Body, -1)
      else
        CheckSelectOnly(M, C, 'XTSE3150');
      Scope.Count := SavedCount;
    end
    else if (M.Tree.Kind[C] = xnkElement) and not IsXsl(M, C, 'fallback') or (M.Tree.Kind[C] = xnkText) and
      ((Trim8(M.Tree.ValueUtf8(C)) <> '') or PreservesSpace(M.Tree, C)) then
      Fail(M, C, 'XTSE0010', 'only xsl:catch and xsl:fallback may follow the first xsl:catch of xsl:try');
    C := M.Tree.NextSibling[C];
  end;
end;

procedure ScopeNamespaces(M: TModule; E: Integer; Instr: TXsltInstr);
var
  Prefixes: TLandrixXmlUtf8Array;
  Uri: TLandrixXmlUtf8;
  I: Integer;
begin
  Prefixes := M.InScopePrefixes(E);
  for I := 0 to Integer(Length(Prefixes)) - 1 do
    if M.LookupNamespace(E, Prefixes[I], Uri) then
    begin
      SetLength(Instr.ScopePrefixes, Length(Instr.ScopePrefixes) + 1);
      SetLength(Instr.ScopeUris, Length(Instr.ScopeUris) + 1);
      Instr.ScopePrefixes[High(Instr.ScopePrefixes)] := Prefixes[I];
      Instr.ScopeUris[High(Instr.ScopeUris)] := Uri;
    end;
end;

function TCompiler.CompileInstr(M: TModule; E: Integer; Scope: TScope): TXsltInstr;
var
  L, V: TLandrixXmlUtf8;
  Elem: TXsltElementId;
  C: Integer;
  W: TXsltInstr;

  { an xsl:text of XSLT 4.0 with an attribute or an element that makes it
    more than a text }
  function TextContent(E: Integer): Boolean;
  var
    N: Integer;
    V: TLandrixXmlUtf8;
  begin
    Result := False;
    if not FXslt40 then
      Exit;
    Result := Attr(M, E, 'select', V) or Attr(M, E, 'separator', V) or Attr(M, E, 'cdata', V);
    N := M.Tree.FirstChild(E);
    while N >= 0 do
    begin
      if M.Tree.Kind[N] = xnkElement then
        Result := True;
      N := M.Tree.NextSibling[N];
    end;
  end;

begin
  L := M.Tree.LocalNameUtf8(E);
  Elem := XsltElementOf(L, FXslt40);
  Result := nil;
  if Elem = xelVariable then
  begin
    Result := CompileVariable(M, E, Scope, False);
    Exit;
  end;
  { these two have codes of their own }
  if Elem = xelInclude then
    Fail(M, E, 'XTSE0170', 'xsl:include must be a top-level element');
  if Elem = xelImport then
    Fail(M, E, 'XTSE0190', 'xsl:import must be a top-level element');
  if (Elem = xelParam) or (Elem = xelWithParam) or (Elem = xelWhen) or (Elem = xelOtherwise) then
    Fail(M, E, 'XTSE0010', 'xsl:' + LandrixXmlUtf8ToString(L) + ' is not allowed here');
  { the places xsl:sort may have are compiled by CompileSorts }
  if Elem = xelSort then
    Fail(M, E, 'XTSE0010', 'xsl:sort is not allowed here');
  if Elem = xelFallback then
    Exit;
  if Elem = xelCatch then
    Fail(M, E, 'XTSE0010', 'xsl:catch is allowed in xsl:try only');
  if (Elem = xelMatchingSubstring) or (Elem = xelNonMatchingSubstring) then
    Fail(M, E, 'XTSE0010', 'xsl:' + LandrixXmlUtf8ToString(L) + ' is allowed in xsl:analyze-string only');
  if (Elem = xelAccept) or (Elem = xelOverride) then
    Fail(M, E, 'XTSE0010', 'xsl:' + LandrixXmlUtf8ToString(L) + ' is allowed in xsl:use-package only');
  if (Elem = xelMergeSource) or (Elem = xelMergeAction) then
    Fail(M, E, 'XTSE0010', 'xsl:' + LandrixXmlUtf8ToString(L) + ' is allowed in xsl:merge only');
  if Elem = xelMergeKey then
    Fail(M, E, 'XTSE0010', 'xsl:merge-key is allowed in xsl:merge-source only');

  { XSLT 3.0, also in a stylesheet of version 2.0 (as Saxon runs it) }
  if (Elem = xelBreak) or (Elem = xelNextIteration) then
    CheckTail(M, E);
  try
    if Elem = xelIterate then
    begin
      Result := NewInstr(xskIterate, M, E);
      CompileIterate(M, E, Scope, Result);
    end
    else if Elem = xelTry then
    begin
      Result := NewInstr(xskTry, M, E);
      CompileTry(M, E, Scope, Result);
    end
    else if Elem = xelBreak then
    begin
      Result := NewInstr(xskBreak, M, E);
      Result.Select := CompileAttr(M, E, 'select', Scope);
      if Result.Select = nil then
        CompileBody(M, E, Scope, Result.Body, -1)
      else if HasContent(M, E) then
        Fail(M, E, 'XTSE3125', 'xsl:break with a select attribute must be empty');
    end
    else if Elem = xelNextIteration then
    begin
      Result := NewInstr(xskNextIteration, M, E);
      CompileNextIteration(M, E, Scope, Result);
    end
    else if Elem = xelSelect then
    begin
      { XSLT 4.0 10.4.2: the expression is the text after the last
        xsl:fallback; no text value template }
      Result := NewInstr(xskSequence, M, E);
      Result.HasAs := ParseType(M, E, Scope, Result.AsType);
      V := '';
      C := M.Tree.FirstChild(E);
      while C >= 0 do
      begin
        if M.Tree.Kind[C] = xnkText then
          V := V + M.Tree.ValueUtf8(C)
        else if M.Tree.Kind[C] = xnkElement then
        begin
          if not IsXsl(M, C, 'fallback') then
            Fail(M, C, 'XTSE0010', 'xsl:select contains an expression as text and xsl:fallback only');
          if Trim8(V) <> '' then
            Fail(M, C, 'XTSE0010', 'xsl:fallback comes before the expression in xsl:select');
        end;
        C := M.Tree.NextSibling[C];
      end;
      if Trim8(V) = '' then
        V := '()';
      Result.Select := Compile(M, E, V, Scope);
    end
    else if (Elem = xelText) and not TextContent(E) then
    begin
      Result := NewInstr(xskText, M, E);
      C := M.Tree.FirstChild(E);
      while C >= 0 do
      begin
        if M.Tree.Kind[C] = xnkText then
          Result.Text := Result.Text + M.Tree.ValueUtf8(C)
        else if M.Tree.Kind[C] = xnkElement then
          Fail(M, C, 'XTSE0010', 'xsl:text contains text only');
        C := M.Tree.NextSibling[C];
      end;
      Result.NoEscape := NoEscape(M, E);
      if ExpandText(M, E) then
        CompileText(M, E, Result, Scope);
    end
    else if (Elem = xelValueOf) or (Elem = xelText) then
    begin
      { XSLT 4.0: both create a text node from select or content }
      Result := NewInstr(xskValueOf, M, E);
      Result.Select := CompileAttr(M, E, 'select', Scope);
      if Attr(M, E, 'separator', V) then
        Result.Separator := CompileAvt(M, E, V, Scope)
      else if (Elem = xelText) and (Result.Select <> nil) then
        { without it an xsl:value-of with XSLT 1.0 behaviour gives the
          first item only, an xsl:text does not }
        Result.Separator := CompileAvt(M, E, ' ', Scope);
      Result.NoEscape := NoEscape(M, E);
      { with cdata, whatever its value, disable-output-escaping is ignored }
      if FXslt40 and Attr(M, E, 'cdata', V) then
      begin
        Result.CData := CompileAvt(M, E, V, Scope);
        if AvtLiteral(Result.CData, V) and not XsltIsYesNo(Trim8(V)) then
          Fail(M, E, 'XTSE0020', 'cdata is yes or no');
        Result.NoEscape := False;
      end;
      if Result.Select = nil then
        CompileBody(M, E, Scope, Result.Body, -1)
      else
        CheckSelectOnly(M, E, 'XTSE0870');
    end
    else if Elem = xelApplyTemplates then
    begin
      Result := NewInstr(xskApplyTemplates, M, E);
      if Attr(M, E, 'select', V) then
        Result.Select := Compile(M, E, V, Scope)
      else
      begin
        Result.Select := Compile(M, E, 'child::node()', Scope);
        Result.ImplicitSelect := True;
      end;
      if FXslt40 and Attr(M, E, 'separator', V) then
        Result.Separator := CompileAvt(M, E, V, Scope);
      { none: the default mode; an empty one is XTSE0020 (Saxon) }
      if not Attr(M, E, 'mode', V) then
        V := '#default';
      V := Trim8(V);
      if V = '#current' then
        Result.CurrentMode := True
      else if V = '#default' then
        Result.Mode := ModeRef(M, E, DefaultModeOf(M, E))
      else if V = '#unnamed' then
        Result.Mode := ModeRef(M, E, '')
      else
      begin
        if (V = '') or (Pos8(' ', Collapse8(V)) > 0) then
          Fail(M, E, 'XTSE0020', 'not a mode name: "' + LandrixXmlUtf8ToString(V) + '"');
        Result.Mode := ModeRef(M, E, ModeName(M, E, V));
      end;
      CompileWithParams(M, E, Scope, Result);
    end
    else if Elem = xelResultDocument then
      Result := CompileResultDocument(M, E, Scope)
    else if (Elem = xelNextMatch) or (Elem = xelApplyImports) then
    begin
      { xsl:next-match reaches the rules of the used package (XSLT 3.0
        6.8) }
      if (Elem = xelApplyImports) and FOverrideRule then
        Fail(M, E, 'XTSE3460', 'xsl:apply-imports in a template rule of xsl:override (xsl:next-match calls the ' +
          'rule it overrides)');
      if Elem = xelNextMatch then
        Result := NewInstr(xskNextMatch, M, E)
      else
        Result := NewInstr(xskApplyImports, M, E);
      Result.PassParams := Version40(M, E);
      CompileWithParams(M, E, Scope, Result);
    end
    else if Elem = xelCallTemplate then
    begin
      V := QNameToClark(M, E, ReqAttr(M, E, 'name'), False);
      if V = XsltClarkOf(XsltNamespace, 'original') then
        OriginalRef(M, E, 'T', V);
      Result := NewInstr(xskCallTemplate, M, E);
      { resolved by Finish }
      Result.VarName := V;
      CompileWithParams(M, E, Scope, Result);
    end
    else if Elem = xelIf then
    begin
      Result := NewInstr(xskIf, M, E);
      Result.Test := Compile(M, E, ReqAttr(M, E, 'test'), Scope);
      CompileSelected(M, E, 'then', 'XTSE0010', Scope, Result.Body);
      { XSLT 4.0: NonMatching holds the value of else }
      if FXslt40 and Attr(M, E, 'else', V) then
      begin
        Result.NonMatching := TObjectList.Create;
        W := NewInstr(xskSequence, M, E);
        Result.NonMatching.Add(W);
        W.Select := Compile(M, E, V, Scope);
      end;
    end
    else if (Elem = xelChoose) or (Elem = xelSwitch) then
      Result := CompileSwitch(M, E, Scope)
    else if Elem = xelForEach then
    begin
      Result := NewInstr(xskForEach, M, E);
      Result.Select := Compile(M, E, ReqAttr(M, E, 'select'), Scope);
      if FXslt40 and Attr(M, E, 'separator', V) then
        Result.Separator := CompileAvt(M, E, V, Scope);
      C := CompileSorts(M, E, Scope, Result);
      if C >= 0 then
        CompileBody(M, E, Scope, Result.Body, C);
    end
    else if Elem = xelAnalyzeString then
    begin
      Result := NewInstr(xskAnalyzeString, M, E);
      CompileAnalyzeString(M, E, Scope, Result);
    end
    else if Elem = xelPerformSort then
    begin
      { the sorted sequence: select, or the sequence constructor after the
        sort keys }
      Result := NewInstr(xskPerformSort, M, E);
      Result.Select := CompileAttr(M, E, 'select', Scope);
      C := CompileSorts(M, E, Scope, Result);
      if Result.SortKeys = nil then
        Fail(M, E, 'XTSE0010', 'xsl:perform-sort needs an xsl:sort');
      if C >= 0 then
      begin
        if Result.Select <> nil then
        begin
          while C >= 0 do
          begin
            if not IsXsl(M, C, 'fallback') and ((M.Tree.Kind[C] = xnkElement) or
              (M.Tree.Kind[C] = xnkText) and (Trim8(M.Tree.ValueUtf8(C)) <> '')) then
              Fail(M, C, 'XTSE1040', 'xsl:perform-sort with select has xsl:sort and xsl:fallback only');
            C := M.Tree.NextSibling[C];
          end;
        end
        else
          CompileBody(M, E, Scope, Result.Body, C);
      end;
    end
    else if Elem = xelNumber then
    begin
      Result := NewInstr(xskNumber, M, E);
      CompileNumber(M, E, Scope, Result);
    end
    else if Elem = xelForEachGroup then
    begin
      Result := NewInstr(xskForEachGroup, M, E);
      CompileGroup(M, E, Scope, Result);
    end
    else if Elem = xelMap then
    begin
      { XSLT 3.0: the maps of the sequence constructor merged }
      Result := NewInstr(xskMap, M, E);
      if FXslt40 then
        CompileMap(M, E, Scope, Result)
      else
        CompileBody(M, E, Scope, Result.Body, -1);
    end
    else if Elem = xelRecord then
    begin
      { XSLT 4.0 21.3: an xsl:map converted to a labeled record type }
      Result := NewInstr(xskMap, M, E);
      Result.HasAs := True;
      ParseRecordName(M, E, ReqAttr(M, E, 'name'), Result.AsType);
      CompileMap(M, E, Scope, Result);
    end
    else if (Elem = xelArray) or (Elem = xelArrayMember) then
    begin
      { XSLT 4.0 22.1 }
      if Elem = xelArray then
      begin
        Result := NewInstr(xskArray, M, E);
        Result.Test := CompileAttr(M, E, 'for-each', Scope);
      end
      else
        Result := NewInstr(xskArrayMember, M, E);
      CompileSelectOrBody(M, E, Scope, Result);
    end
    else if Elem = xelMapEntry then
    begin
      { XSLT 3.0: a map of one entry, the key and the value of select or
        of the sequence constructor (XTSE3280 for both, XTSE3185 in 4.0;
        xsl:fallback allowed) }
      Result := NewInstr(xskMapEntry, M, E);
      Result.Test := Compile(M, E, ReqAttr(M, E, 'key'), Scope);
      if FXslt40 then
        CompileSelectOrBody(M, E, Scope, Result)
      else
      begin
        Result.Select := CompileAttr(M, E, 'select', Scope);
        if Result.Select = nil then
          CompileBody(M, E, Scope, Result.Body, -1)
        else
          CheckSelectOnly(M, E, 'XTSE3280');
      end;
    end
    else if Elem = xelSequence then
    begin
      { XSLT 3.0 11.10: the value of select or of the sequence constructor
        (XTSE3185 for both; xsl:fallback is allowed) }
      Result := NewInstr(xskSequence, M, E);
      Result.Select := CompileAttr(M, E, 'select', Scope);
      if FXslt40 then
        Result.HasAs := ParseType(M, E, Scope, Result.AsType);
      if Result.Select = nil then
        CompileBody(M, E, Scope, Result.Body, -1)
      else
        CheckSelectOnly(M, E, 'XTSE3185');
    end
    else if (Elem = xelOnEmpty) or (Elem = xelOnNonEmpty) then
    begin
      { XSLT 3.0: the content model of xsl:sequence; CompileBody puts them
        into an xskConditional }
      if Elem = xelOnEmpty then
        Result := NewInstr(xskOnEmpty, M, E)
      else
        Result := NewInstr(xskOnNonEmpty, M, E);
      Result.Select := CompileAttr(M, E, 'select', Scope);
      if Result.Select = nil then
        CompileBody(M, E, Scope, Result.Body, -1)
      else
        CheckSelectOnly(M, E, 'XTSE3185');
    end
    else if Elem = xelAssert then
    begin
      { XSLT 3.0: run when the transformer enables assertions; a failure
        is xsl:message with terminate="yes" and the error code XTMM9001 }
      Result := NewInstr(xskAssert, M, E);
      Result.Test := Compile(M, E, ReqAttr(M, E, 'test'), Scope);
      if Attr(M, E, 'error-code', V) then
      begin
        Result.NamespaceAvt := CompileAvt(M, E, V, Scope);
        ScopeNamespaces(M, E, Result);
      end;
      Result.Select := CompileAttr(M, E, 'select', Scope);
      CompileBody(M, E, Scope, Result.Body, -1);
    end
    else if Elem = xelFork then
    begin
      Result := NewInstr(xskSequence, M, E);
      CompileFork(M, E, Scope, Result);
    end
    else if Elem = xelMerge then
    begin
      Result := NewInstr(xskMerge, M, E);
      CompileMerge(M, E, Scope, Result);
    end
    else if Elem = xelEvaluate then
    begin
      Result := NewInstr(xskEvaluate, M, E);
      CompileEvaluate(M, E, Scope, Result);
    end
    else if Elem = xelSourceDocument then
    begin
      { XSLT 3.0, without streaming (also streamable="yes", as a
        non-streaming processor may, XSLT 3.0 19.10): the document of
        href (resolved against the static base URI) is the focus of the
        body }
      Result := NewInstr(xskSourceDocument, M, E);
      Result.HrefAvt := CompileAvt(M, E, ReqAttr(M, E, 'href'), Scope);
      if Attr(M, E, 'streamable', V) then
        YesNoAttr(M, E, 'streamable');
      Result.Sets := TList.Create;
      if Attr(M, E, 'use-accumulators', V) then
      begin
        Result.Text := UseAccumulators(M, E, V);
        AccumulatorsOf(Result.Text, Result.Sets);
      end;
      if Attr(M, E, 'validation', V) then
      begin
        V := Trim8(V);
        if (V <> 'strip') and (V <> 'preserve') and (V <> 'lax') and (V <> 'strict') then
          Fail(M, E, 'XTSE0020', 'xsl:source-document validation is strict, lax, preserve or strip, not "' +
            LandrixXmlUtf8ToString(V) + '"');
        if V = 'strict' then
          Unsupported(M, E, 'validation="strict" of xsl:source-document');
      end;
      if Attr(M, E, 'type', V) then
        Unsupported(M, E, 'a type of xsl:source-document');
      CompileBody(M, E, Scope, Result.Body, -1);
    end
    else if Elem = xelWherePopulated then
    begin
      { XSLT 3.0: the items of the sequence constructor that are not
        deemed empty }
      Result := NewInstr(xskWherePopulated, M, E);
      CompileBody(M, E, Scope, Result.Body, -1);
    end
    else if Elem = xelCopyOf then
    begin
      Result := NewInstr(xskCopyOf, M, E);
      Result.Select := Compile(M, E, ReqAttr(M, E, 'select'), Scope);
      CheckSelectOnly(M, E, 'XTSE0260');
      Result.NoNamespaces := Attr(M, E, 'copy-namespaces', V) and not YesNoAttr(M, E, 'copy-namespaces');
      Result.CopyAccumulators := YesNoAttr(M, E, 'copy-accumulators');
    end
    else if Elem = xelCopy then
    begin
      Result := NewInstr(xskCopy, M, E);
      { XSLT 3.0: select gives the item to copy (the focus of the body)
        instead of the context item }
      Result.Select := CompileAttr(M, E, 'select', Scope);
      Result.NoNamespaces := Attr(M, E, 'copy-namespaces', V) and not YesNoAttr(M, E, 'copy-namespaces');
      if Attr(M, E, 'use-attribute-sets', V) then
        Result.UseSets := UseAttributeSets(M, E, V);
      CompileBody(M, E, Scope, Result.Body, -1);
    end
    else if (Elem = xelElement) or (Elem = xelAttribute) then
    begin
      if Elem = xelElement then
        Result := NewInstr(xskElement, M, E)
      else
        Result := NewInstr(xskAttribute, M, E);
      Result.NameAvt := CompileAvt(M, E, ReqAttr(M, E, 'name'), Scope);
      if Attr(M, E, 'namespace', V) then
        Result.NamespaceAvt := CompileAvt(M, E, V, Scope);
      if Attr(M, E, 'use-attribute-sets', V) then
      begin
        if Elem <> xelAttribute then
          Result.UseSets := UseAttributeSets(M, E, V)
        else if not Forwards(M, E) then
          Fail(M, E, 'XTSE0090', 'xsl:attribute has no attribute use-attribute-sets');
      end;
      ScopeNamespaces(M, E, Result);
      if Elem = xelAttribute then
      begin
        Result.Select := CompileAttr(M, E, 'select', Scope);
        if Attr(M, E, 'separator', V) then
          Result.Separator := CompileAvt(M, E, V, Scope);
        if Attr(M, E, 'type', V) or Attr(M, E, 'validation', V) and (V <> 'strip') and (V <> 'preserve') then
          Unsupported(M, E, 'a type or validation of xsl:attribute');
      end;
      if Result.Select = nil then
        CompileBody(M, E, Scope, Result.Body, -1)
      else
        CheckSelectOnly(M, E, 'XTSE0840');
    end
    else if Elem = xelNamespace then
    begin
      Result := NewInstr(xskNamespace, M, E);
      Result.NameAvt := CompileAvt(M, E, ReqAttr(M, E, 'name'), Scope);
      Result.Select := CompileAttr(M, E, 'select', Scope);
      if Result.Select = nil then
        CompileBody(M, E, Scope, Result.Body, -1)
      else
        CheckSelectOnly(M, E, 'XTSE0910');
    end
    else if Elem = xelComment then
    begin
      Result := NewInstr(xskComment, M, E);
      Result.Select := CompileAttr(M, E, 'select', Scope);
      if Result.Select = nil then
        CompileBody(M, E, Scope, Result.Body, -1)
      else
        CheckSelectOnly(M, E, 'XTSE0940');
    end
    else if Elem = xelProcessingInstruction then
    begin
      Result := NewInstr(xskProcessingInstruction, M, E);
      Result.NameAvt := CompileAvt(M, E, ReqAttr(M, E, 'name'), Scope);
      Result.Select := CompileAttr(M, E, 'select', Scope);
      if Result.Select = nil then
        CompileBody(M, E, Scope, Result.Body, -1)
      else
        CheckSelectOnly(M, E, 'XTSE0880');
    end
    else if Elem = xelMessage then
    begin
      Result := NewInstr(xskMessage, M, E);
      if Attr(M, E, 'terminate', V) then
      begin
        { a fixed value is checked here (after the template syntax), a
          computed one when it is used }
        Result.NameAvt := CompileAvt(M, E, V, Scope);
        if Pos8('{', V) = 0 then
          YesNoAttr(M, E, 'terminate');
      end;
      { XSLT 3.0: the error code of terminate="yes" (an EQName, or a QName
        resolved with the namespaces of the instruction, no default
        namespace) }
      if Attr(M, E, 'error-code', V) then
      begin
        Result.NamespaceAvt := CompileAvt(M, E, V, Scope);
        ScopeNamespaces(M, E, Result);
      end;
      Result.Select := CompileAttr(M, E, 'select', Scope);
      CompileBody(M, E, Scope, Result.Body, -1);
    end
    else if Elem = xelDocument then
    begin
      Result := NewInstr(xskDocument, M, E);
      CompileBody(M, E, Scope, Result.Body, -1);
    end
    else if (Elem = xelNone) and Forwards(M, E) and HasFallback(M, E) then
      { forwards compatible: an instruction of a later version runs its
        xsl:fallback (as Saxon, only with one; without, XTSE0010; its
        other children are not compiled; a known element in the wrong
        place stays XTSE0010) }
      Result := CompileExtension(M, E, Scope, False)
    else if (XsltElements[Elem].Since = 40) and not XsltElements[Elem].Implemented then
      Unsupported(M, E, 'xsl:' + LandrixXmlUtf8ToString(L))
    else
      Fail(M, E, 'XTSE0010', 'unknown or misplaced XSLT element xsl:' + LandrixXmlUtf8ToString(L));
  except
    Result.Free;
    raise;
  end;
end;

{ --- declarations -------------------------------------------------------------- }

function TCompiler.ModeOf(const Name: TLandrixXmlUtf8): TXsltMode;
begin
  Result := FC.FindMode(Name);
  if Result <> nil then
    Exit;
  Result := TXsltMode.Create;
  Result.Name := Name;
  FC.Modes.AddObject(LandrixXmlUtf8ToKey(Name), Result);
end;

{ ModeOf for a reference to the mode at E of M, which a package notes
  (XTSE3085, see CheckDeclaredModes) }
function TCompiler.ModeRef(M: TModule; E: Integer; const Name: TLandrixXmlUtf8): TXsltMode;
var
  R: TModeRef;
begin
  Result := ModeOf(Name);
  if not FPackage then
    Exit;
  R := TModeRef.Create;
  FModeRefs.Add(R);
  R.Module := M;
  R.Element := E;
  R.Name := Name;
end;

{ a reference to the mode at E of M by an [xsl:]default-mode attribute,
  read with the modules: noted as ModeRef does, the mode made by
  CompileBodies (when the modes accepted from used packages are known) }
procedure TCompiler.DefaultModeRef(M: TModule; E: Integer; const Name: TLandrixXmlUtf8);
var
  R: TModeRef;
begin
  SetLength(FDefaultModeNames, Length(FDefaultModeNames) + 1);
  FDefaultModeNames[High(FDefaultModeNames)] := Name;
  if not FPackage then
    Exit;
  R := TModeRef.Create;
  FModeRefs.Add(R);
  R.Module := M;
  R.Element := E;
  R.Name := Name;
end;

{ The global variables and parameters of the package (the declaration in
  force of each name, and shadowed static ones), each in a slot of its own
  after those of the packages before it (FGlobals, FGlobalDecls); their
  values are compiled by CompileGlobalBodies once every package has its
  slots. }
procedure TCompiler.DeclareGlobals;
var
  I, J: Integer;
  D, Best: TDecl;
  G: TXsltGlobal;
  Name, Lexical: TLandrixXmlUtf8;
  Found: Boolean;
  Names: TStringList;
  Decls, DupDecls: TList;
  DupIndex: array of Integer;
  NameCount, FieldStart, GivenStart: Integer;
begin
  CheckOverrideHomonyms;
  { the declaration of each name with the highest precedence }
  DupIndex := nil;
  Names := TXsltStringList.Create;
  Decls := TList.Create;
  DupDecls := TList.Create;
  try
    for I := 0 to Integer(FDecls.Count) - 1 do
    begin
      D := TDecl(FDecls[I]);
      if not (IsXsl(D.Module, D.Element, 'variable') or IsXsl(D.Module, D.Element, 'param')) then
        Continue;
      Name := DeclName(D.Module, D.Element, ReqAttr(D.Module, D.Element, 'name'));
      Found := False;
      for J := 0 to Integer(Names.Count) - 1 do
        if Names[J] = LandrixXmlUtf8ToKey(Name) then
        begin
          Found := True;
          Best := TDecl(Decls[J]);
          { XTSE0630 only if no declaration of higher precedence
            overrides the two (checked below) }
          if Best.Precedence = D.Precedence then
          begin
            SetLength(DupIndex, Length(DupIndex) + 1);
            DupIndex[High(DupIndex)] := J;
            DupDecls.Add(D);
          end;
          if D.Precedence > Best.Precedence then
            Decls[J] := D;
        end;
      if not Found then
      begin
        Names.Add(LandrixXmlUtf8ToKey(Name));
        Decls.Add(D);
      end;
    end;
    for I := 0 to Integer(Length(DupIndex)) - 1 do
      if TDecl(Decls[DupIndex[I]]).Precedence = TDecl(DupDecls[I]).Precedence then
        Fail(TDecl(DupDecls[I]).Module, TDecl(DupDecls[I]).Element, 'XTSE0630', 'the global variable ' +
          LandrixXmlUtf8ToString(LandrixXmlKeyToUtf8(Names[DupIndex[I]])) + ' is declared twice');
    { a name whose declaration in force is not static but which has a
      static one (of lower precedence): that static declaration (the one
      of the highest precedence; they are consistent, XTSE3450) too, for
      the static selects (owner decision 2026-12-20, W3C static-027) }
    NameCount := Integer(Decls.Count);
    for I := 0 to NameCount - 1 do
    begin
      D := TDecl(Decls[I]);
      if YesNoAttr(D.Module, D.Element, 'static') then
        Continue;
      Best := nil;
      for J := 0 to Integer(FDecls.Count) - 1 do
      begin
        D := TDecl(FDecls[J]);
        if (IsXsl(D.Module, D.Element, 'variable') or IsXsl(D.Module, D.Element, 'param')) and
          YesNoAttr(D.Module, D.Element, 'static') and
          (LandrixXmlUtf8ToKey(DeclName(D.Module, D.Element, ReqAttr(D.Module, D.Element, 'name'))) = Names[I]) and
          ((Best = nil) or (D.Precedence > Best.Precedence)) then
          Best := D;
      end;
      if Best <> nil then
      begin
        Names.Add(Names[I]);
        Decls.Add(Best);
      end;
    end;
    { the initial values of the fields of its record types }
    FieldStart := Integer(Decls.Count);
    for I := 0 to Integer(FFieldDecls.Count) - 1 do
    begin
      Names.Add(LandrixXmlUtf8ToKey(FFieldNames[I]));
      Decls.Add(FFieldDecls[I]);
    end;
    { the values it gives to the parameters of the packages it uses }
    GivenStart := Integer(Decls.Count);
    for I := 0 to Integer(FGiven.Count) - 1 do
    begin
      Names.Add(LandrixXmlUtf8ToKey(TGivenParam(FGiven[I]).GlobalName));
      Decls.Add(TGivenParam(FGiven[I]).Decl);
    end;
    for I := 0 to Integer(Decls.Count) - 1 do
    begin
      D := TDecl(Decls[I]);
      G := TXsltGlobal.Create;
      G.Slot := Integer(FAll.Globals.Count);
      FAll.Globals.Add(G);
      FGlobals.Add(G);
      FGlobalDecls.Add(D);
      G.Part := FPart;
      G.Name := LandrixXmlKeyToUtf8(Names[I]);
      Lexical := Trim8(ReqAttr(D.Module, D.Element, 'name'));
      G.Lexical := Lexical;
      G.Module := D.Module.Uri;
      G.BaseUri := StaticBase(D.Module, D.Element);
      G.Line := D.Module.LineOf(D.Element);
      G.Column := D.Module.ColumnOf(D.Element);
      G.IsField := (I >= FieldStart) and (I < GivenStart);
      G.IsGivenValue := I >= GivenStart;
      G.Shadowed := (I >= NameCount) and (I < FieldStart);
      G.Precedence := D.Precedence;
      G.IsParam := IsXsl(D.Module, D.Element, 'param');
      { yes, true or 1 (XTSE0020 for another value) }
      G.Required := G.IsParam and YesNoAttr(D.Module, D.Element, 'required');
      G.IsGiven := G.IsParam and (GivenFor(G.Name) <> nil);
      if G.Required then
        CheckRequired(D.Module, D.Element);
      G.IsStatic := YesNoAttr(D.Module, D.Element, 'static');
      if G.IsStatic and G.IsParam then
      begin
        J := SuppliedIndex(G.Name);
        if J >= 0 then
        begin
          G.StaticKind := FSuppliedKinds[J];
          G.StaticValue := FSuppliedValues[J];
        end;
      end;
      if G.IsStatic then
        KeepStaticItems(G);
      if YesNoAttr(D.Module, D.Element, 'tunnel') then
        Fail(D.Module, D.Element, 'XTSE0020', 'a global parameter cannot be a tunnel parameter');
    end;
  finally
    DupDecls.Free;
    Decls.Free;
    Names.Free;
  end;
end;

{ the value the static global G got at load time, if each run can use it:
  that of the static declaration in force at the end, which is the one of
  the highest import precedence, as G is }
procedure TCompiler.KeepStaticItems(G: TXsltGlobal);
var
  I, J: Integer;
  V: TStaticVar;
begin
  I := FStaticInForce.IndexOf(LandrixXmlUtf8ToKey(G.Name));
  if I < 0 then
    Exit;
  V := TStaticVar(FStaticInForce.Objects[I]);
  for J := 0 to V.Value.Count - 1 do
    if V.Value.Items[J].Kind in LandrixXmlXPathNonAtomicKinds then
      Exit;
  G.StaticItems := V.Value;
  G.HasStaticItems := True;
end;

{ the values of the package's globals (DeclareGlobals) }
procedure TCompiler.CompileGlobalBodies;
var
  I, J: Integer;
  D: TDecl;
  G: TXsltGlobal;
  Scope: TScope;
begin
  for I := 0 to Integer(FGlobals.Count) - 1 do
  begin
    D := TDecl(FGlobalDecls[I]);
    G := TXsltGlobal(FGlobals[I]);
    Scope := TScope.Create;
    try
      Scope.NextSlot := FAll.GlobalCount;
      Scope.MaxSlot := FAll.GlobalCount;
      { the variable is out of scope in its own declaration, also in an
        inline function there (XPST0008), but for XSLT 4.0 }
      FOwnGlobal := G.Slot;
      FStaticSelect := G.IsStatic;
      if G.IsGivenValue then
        for J := 0 to Integer(FGiven.Count) - 1 do
          if TGivenParam(FGiven[J]).GlobalName = G.Name then
            FStaticSelect := TGivenParam(FGiven[J]).IsStatic;
      FOriginal := OverrideOf(D);
      try
        G.Select := CompileAttr(D.Module, D.Element, 'select', Scope);
        G.HasAs := BindingType(D.Module, D.Element, Scope, G.AsType);
        if G.Select = nil then
          CompileBody(D.Module, D.Element, Scope, G.Body, -1)
        else
          CheckSelectOnly(D.Module, D.Element, 'XTSE0620');
      finally
        FOwnGlobal := -1;
        FStaticSelect := False;
        FOriginal := nil;
      end;
      if MakeAbsent(D.Module, D.Element, G.Body) then
        G.Select := nil;
      if G.IsGiven then
      begin
        { the value the using package gives instead of the default (a
          body stays in G.Body, never run) }
        G.Select := Compile(D.Module, D.Element, '$Q{' + XsltInternalNamespace + '}' +
          TGivenParam(GivenFor(G.Name)).LocalName, nil);
      end;
      G.FrameSize := Scope.MaxSlot;
      if (G.Select = nil) and (G.Body.Count > 0) then
      begin
        { the only expression that sees the internal prefix }
        FInternalCall := True;
        try
          G.Call := Compile(D.Module, D.Element, 'xsl-internal-f:global(' +
            LandrixXmlStringToUtf8(IntToStr(G.Slot)) + ')', nil);
        finally
          FInternalCall := False;
        end;
      end;
    finally
      Scope.Free;
    end;
  end;
end;

{ an xs:decimal as written: [+-] digits [. digits] or [+-] . digits }
function IsDecimal(const S: TLandrixXmlUtf8): Boolean;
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

{ S without white space outside string literals (where it is only
  insignificant: "element (r)" is "element(r)") }
function StripSpace(const S: TLandrixXmlUtf8): TLandrixXmlUtf8;
var
  I, Depth, Start: Integer;
  Quote: AnsiChar;
begin
  Result := '';
  Quote := #0;
  I := 1;
  while I <= Length(S) do
  begin
    if Quote <> #0 then
    begin
      if S[I] = Quote then
        Quote := #0;
    end
    else if S[I] in ['''', '"'] then
      Quote := S[I]
    else if S[I] in [#9, #10, #13, ' '] then
    begin
      Inc(I);
      Continue;
    end
    { an XPath comment (nested ones too) is white space }
    else if (S[I] = '(') and (I < Length(S)) and (S[I + 1] = ':') then
    begin
      Start := I;
      Depth := 1;
      Inc(I, 2);
      while (I <= Length(S)) and (Depth > 0) do
      begin
        if (S[I] = '(') and (I < Length(S)) and (S[I + 1] = ':') then
        begin
          Inc(Depth);
          Inc(I);
        end
        else if (S[I] = ':') and (I < Length(S)) and (S[I + 1] = ')') then
        begin
          Dec(Depth);
          Inc(I);
        end;
        Inc(I);
      end;
      { an unclosed comment stays, for the parser to reject }
      if Depth > 0 then
      begin
        Result := Result + Copy(S, Start, MaxInt);
        Exit;
      end;
      Continue;
    end;
    Result := Result + Copy(S, I, 1);
    Inc(I);
  end;
end;

{ S with every EQName (Q, a URI in braces, a local name) as "Q:" and its
  local name, so that the URI (any text: "/", "[", ":", "*", white space)
  does not count as pattern syntax; outside string literals }
function MaskEQNames(const S: TLandrixXmlUtf8): TLandrixXmlUtf8;
var
  I, J, Depth: Integer;
  Quote: AnsiChar;
begin
  Result := '';
  Quote := #0;
  I := 1;
  while I <= Length(S) do
  begin
    if Quote <> #0 then
    begin
      if S[I] = Quote then
        Quote := #0;
    end
    else if (S[I] = '''') or (S[I] = '"') then
      Quote := S[I]
    else if (S[I] = '(') and (I < Length(S)) and (S[I + 1] = ':') then
    begin
      { an XPath comment (nested ones too), copied as it is }
      J := I;
      Depth := 0;
      repeat
        if (S[J] = '(') and (J < Length(S)) and (S[J + 1] = ':') then
        begin
          Inc(Depth);
          Inc(J);
        end
        else if (S[J] = ':') and (J < Length(S)) and (S[J + 1] = ')') then
        begin
          Dec(Depth);
          Inc(J);
        end;
        Inc(J);
      until (Depth = 0) or (J > Length(S));
      Result := Result + Copy(S, I, J - I);
      I := J;
      Continue;
    end
    else if (S[I] = 'Q') and (I < Length(S)) and (S[I + 1] = '{') and
      ((I = 1) or not (S[I - 1] in ['A'..'Z', 'a'..'z', '0'..'9', '_', '-', '.', #$80..#$FF])) then
    begin
      J := I + 2;
      while (J <= Length(S)) and (S[J] <> '}') do
        Inc(J);
      if J <= Length(S) then
      begin
        Result := Result + TLandrixXmlUtf8('Q:');
        I := J + 1;
        { XPath 4.0: a prefix may follow the braces; it says nothing }
        while (J < Length(S)) and (S[J + 1] in ['A'..'Z', 'a'..'z', '0'..'9', '_', '-', '.', #$80..#$FF]) do
          Inc(J);
        if (J + 1 > I) and (J + 2 <= Length(S)) and (S[J + 1] = ':') and
          (S[J + 2] in ['A'..'Z', 'a'..'z', '_', #$80..#$FF]) then
          I := J + 2;
        Continue;
      end;
    end;
    Result := Result + Copy(S, I, 1);
    Inc(I);
  end;
end;

{ The next operator of S from I on that stands outside parentheses and
  brackets: "|" and "union" (Union) or "intersect" and "except"; At its
  first byte, Len its length; False if there is none. S has no comments
  (StripComments). A name is an operator only after an operand. }
function NextPatternOperator(const S: TLandrixXmlUtf8; I: Integer; Union: Boolean; out At, Len: Integer): Boolean;
  function InName(C: AnsiChar): Boolean;
  begin
    Result := (C in ['A'..'Z', 'a'..'z', '0'..'9', '_', '-', '.']) or (C > #$7F);
  end;

var
  Start, Depth: Integer;
  Quote: AnsiChar;
  Operand: Boolean;
  W: TLandrixXmlUtf8;
begin
  Result := True;
  At := 0;
  Len := 0;
  Depth := 0;
  Operand := False;
  while I <= Length(S) do
  begin
    if (S[I] = '''') or (S[I] = '"') then
    begin
      Quote := S[I];
      Inc(I);
      while (I <= Length(S)) and (S[I] <> Quote) do
        Inc(I);
      Operand := True;
    end
    else if (S[I] = 'Q') and (I < Length(S)) and (S[I + 1] = '{') then
    begin
      { the URI of an EQName is any text up to the closing brace }
      while (I <= Length(S)) and (S[I] <> '}') do
        Inc(I);
      Operand := False;
    end
    else if InName(S[I]) then
    begin
      Start := I;
      while (I <= Length(S)) and InName(S[I]) do
        Inc(I);
      W := Copy(S, Start, I - Start);
      if Operand and (Depth = 0) and (Union and (W = 'union') or
        not Union and ((W = 'intersect') or (W = 'except'))) then
      begin
        At := Start;
        Len := I - Start;
        Exit;
      end;
      { any of the names after an operand is an operator }
      Operand := not Operand;
      Continue;
    end
    else
      case S[I] of
        '(', '[':
          begin
            Inc(Depth);
            Operand := False;
          end;
        ')', ']':
          begin
            Dec(Depth);
            Operand := True;
          end;
        '*':
          Operand := True;
        '|':
          begin
            if Union and (Depth = 0) then
            begin
              At := I;
              Len := 1;
              Exit;
            end;
            Operand := False;
          end;
        #9, #10, #13, ' ':
          { white space }
      else
        Operand := False;
      end;
    Inc(I);
  end;
  Result := False;
end;

function PatternPriority40(const Pattern, Axis: TLandrixXmlUtf8; AnyNamespace: Boolean): Double; forward;
function Parenthesized(const S: TLandrixXmlUtf8): Boolean; forward;

{ XSLT 4.0 6.4.1: the default priority of element(...) or attribute(...)
  with these arguments (no white space): the lowest of its names
  (AnyNamespace: one without a prefix is in any namespace) }
function KindTestPriority40(const Args: TLandrixXmlUtf8; AnyNamespace: Boolean): Double;
var
  I, Start: Integer;
  Names, Name: TLandrixXmlUtf8;
  P: Double;
begin
  Names := Args;
  I := Pos8(',', Names);
  if I > 0 then
    Names := Copy(Names, 1, I - 1);
  Names := Names + '|';
  Result := 0;
  Start := 1;
  for I := 1 to Length(Names) do
    if Names[I] = '|' then
    begin
      Name := Copy(Names, Start, I - Start);
      Start := I + 1;
      if (Name = '') or (Name = '*') then
        P := -0.5
      else if (Pos8('*', Name) > 0) or AnyNamespace and (Pos8(':', Name) = 0) then
        P := -0.25
      else
        P := 0;
      if P < Result then
        Result := P;
    end;
  { with a type: 0, 0.125 and 0.25 }
  if Pos8(',', Args) > 0 then
    Result := 0.25 + Result / 2;
end;

{ the default priority of a pattern branch (XSLT 3.0 6.5; Xslt40: XSLT
  4.0 6.4, AnyNamespace: xpath-default-namespace="##any") }
function DefaultPriority(const Branch: TLandrixXmlUtf8; Xslt40, AnyNamespace: Boolean): Double;
var
  S, Test: TLandrixXmlUtf8;
  I, At, Len: Integer;

  function IsNCName(const N: TLandrixXmlUtf8): Boolean;
  begin
    Result := IsNCName8(N);
  end;

  function IsQName(const N: TLandrixXmlUtf8): Boolean;
  var
    K: Integer;
  begin
    K := Pos8(':', N);
    if K = 0 then
      Result := IsNCName(N)
    else
      Result := IsNCName(Copy(N, 1, K - 1)) and IsNCName(Copy(N, K + 1, Length(N) - K));
  end;

begin
  { intersect and except: that of the first operand }
  if NextPatternOperator(Branch, 1, False, At, Len) then
  begin
    if Xslt40 then
      Result := PatternPriority40(Copy(Branch, 1, At - 1), '', AnyNamespace)
    else
      Result := DefaultPriority(Trim8(Copy(Branch, 1, At - 1)), False, False);
    Exit;
  end;
  Result := 0.5;
  S := StripSpace(MaskEQNames(Branch));
  if (S = '/') then
  begin
    Result := -0.5;
    Exit;
  end;
  { a predicate pattern (XSLT 3.0, 6.5): "." -1, with predicates +1 (in
    XSLT 4.0 +0.5) }
  if S = '.' then
  begin
    Result := -1;
    Exit;
  end;
  if Copy(S, 1, 2) = '.[' then
  begin
    if not Xslt40 then
      Result := 1;
    Exit;
  end;
  { several steps or a predicate }
  if (Pos8('/', S) > 0) or (Pos8('[', S) > 0) then
    Exit;
  if (Copy(S, 1, 14) = 'document-node(') and (Length(S) > 15) then
  begin
    Result := DefaultPriority(Copy(S, 15, Length(S) - 15), Xslt40, AnyNamespace);
    Exit;
  end;
  if Copy(S, 1, 7) = 'child::' then
    Delete(S, 1, 7)
  else if Copy(S, 1, 11) = 'attribute::' then
    S := '@' + Copy(S, 12, Length(S) - 11)
  else if Copy(S, 1, 11) = 'namespace::' then
    Delete(S, 1, 11)
  else if Copy(S, 1, 6) = 'self::' then
    Delete(S, 1, 6)
  else if Copy(S, 1, 12) = 'descendant::' then
    Delete(S, 1, 12)
  else if Copy(S, 1, 20) = 'descendant-or-self::' then
    Delete(S, 1, 20);
  Test := S;
  if Copy(Test, 1, 1) = '@' then
    Delete(Test, 1, 1);
  Test := Trim8(Test);
  { a union of node tests after the axis, @(a|b) }
  if Xslt40 and Parenthesized(Test) then
  begin
    if S[1] = '@' then
      Result := PatternPriority40(Test, '@', AnyNamespace)
    else
      Result := PatternPriority40(Test, '', AnyNamespace);
    Exit;
  end;
  if AnyNamespace and IsNCName(Test) and (S[1] <> '@') then
  begin
    Result := -0.25;
    Exit;
  end;
  if IsQName(Test) or (Copy(Test, 1, 23) = 'processing-instruction(') and (Length(Test) > 24) and
    (Test[Length(Test)] = ')') then
  begin
    Result := 0;
    Exit;
  end;
  if (Test = '*') or (Test = 'node()') or (Xslt40 and (Test = 'xnode()')) or (Test = 'text()') or (Test = 'comment()') or
    (Test = 'processing-instruction()') or (Test = 'document-node()') or (Test = 'element()') or
    (Test = 'attribute()') or (Test = 'element(*)') or (Test = 'attribute(*)') or (Test = 'namespace-node()') then
  begin
    Result := -0.5;
    Exit;
  end;
  I := Pos8(':', Test);
  if (I > 0) and (((Copy(Test, I + 1, MaxInt) = '*') and IsNCName(Copy(Test, 1, I - 1))) or
    ((Copy(Test, 1, I - 1) = '*') and IsNCName(Copy(Test, I + 1, MaxInt)))) then
  begin
    Result := -0.25;
    Exit;
  end;
  if (Copy(Test, 1, 8) = 'element(') or (Copy(Test, 1, 10) = 'attribute(') then
  begin
    if Xslt40 then
    begin
      I := Pos8('(', Test) + 1;
      Result := KindTestPriority40(Copy(Test, I, Length(Test) - I),
        AnyNamespace and (Copy(Test, 1, 8) = 'element('));
      Exit;
    end;
    if Pos8(',', Test) > 0 then
    begin
      if Pos8('(*', Test) > 0 then
        Result := 0
      else
        Result := 0.25;
    end
    else
      Result := 0;
  end;
end;

{ S with a space for every XPath comment (nested ones too; an unclosed
  one stays, for the parser to reject) }
function StripComments(const S: TLandrixXmlUtf8): TLandrixXmlUtf8;
var
  I, J, Depth: Integer;
  Quote: AnsiChar;
begin
  Result := S;
  if Pos8('(:', S) = 0 then
    Exit;
  Result := '';
  Quote := #0;
  I := 1;
  while I <= Length(S) do
  begin
    J := I + 1;
    if Quote <> #0 then
    begin
      if S[I] = Quote then
        Quote := #0;
    end
    else if (S[I] = '''') or (S[I] = '"') then
      Quote := S[I]
    else if (S[I] = 'Q') and (I < Length(S)) and (S[I + 1] = '{') then
      while (J <= Length(S)) and (S[J - 1] <> '}') do
        Inc(J)
    else if (S[I] = '(') and (I < Length(S)) and (S[I + 1] = ':') then
    begin
      Depth := 1;
      J := I + 2;
      while (J <= Length(S)) and (Depth > 0) do
      begin
        if (S[J] = '(') and (J < Length(S)) and (S[J + 1] = ':') then
        begin
          Inc(Depth);
          Inc(J);
        end
        else if (S[J] = ':') and (J < Length(S)) and (S[J + 1] = ')') then
        begin
          Dec(Depth);
          Inc(J);
        end;
        Inc(J);
      end;
      if Depth = 0 then
      begin
        Result := Result + ' ';
        I := J;
        Continue;
      end;
    end;
    Result := Result + Copy(S, I, J - I);
    I := J;
  end;
end;

{ The place after the text that starts at I in S and ends outside every
  bracket and string before one of the characters Stops, or after the
  last character }
function PatternPartEnd(const S: TLandrixXmlUtf8; I: Integer; const Stops: TLandrixXmlUtf8): Integer;
var
  Depth: Integer;
  Quote: AnsiChar;
begin
  Depth := 0;
  Quote := #0;
  while I <= Length(S) do
  begin
    if Quote <> #0 then
    begin
      if S[I] = Quote then
        Quote := #0;
    end
    else if (Depth = 0) and (Pos8(Copy(S, I, 1), Stops) > 0) then
      Break
    else if (S[I] = 'Q') and (I < Length(S)) and (S[I + 1] = '{') then
    begin
      { the URI of an EQName is any text up to the closing brace }
      while (I < Length(S)) and (S[I] <> '}') do
        Inc(I);
    end
    else
      case S[I] of
        '''', '"', '`':
          Quote := S[I];
        '(', '[', '{':
          Inc(Depth);
        ')', ']', '}':
          Dec(Depth);
      end;
    Inc(I);
  end;
  Result := I;
end;

function SkipSpace8(const S: TLandrixXmlUtf8; I: Integer): Integer;
begin
  while (I <= Length(S)) and (S[I] in [#9, #10, #13, ' ']) do
    Inc(I);
  Result := I;
end;

{ whether S (no comments, no white space around it) is nothing but
  predicates }
function OnlyPredicates(const S: TLandrixXmlUtf8): Boolean;
var
  I: Integer;
begin
  Result := True;
  I := 1;
  while Result and (I <= Length(S)) do
  begin
    Result := S[I] = '[';
    I := SkipSpace8(S, PatternPartEnd(S, I + 1, ']') + 1);
  end;
end;

{ Whether S (no comments, no white space before it) starts as a pattern of
  XSLT 4.0 for items that are no nodes, other than "."; Open: the place of
  its opening parenthesis or brace }
function IsItemPattern(const S: TLandrixXmlUtf8; out Kind: TXsltItemPatternKind; out Open: Integer): Boolean;
var
  I: Integer;
  Name: TLandrixXmlUtf8;
begin
  I := 1;
  while (I <= Length(S)) and (S[I] in ['a'..'z']) do
    Inc(I);
  Name := Copy(S, 1, I - 1);
  Open := SkipSpace8(S, I);
  Kind := xipMap;
  Result := False;
  if Open > Length(S) then
    Exit;
  if S[Open] = '{' then
    Result := (Name = '') or (Name = 'map')
  else if S[Open] = '(' then
  begin
    Result := True;
    if Name = 'atomic' then
      Kind := xipAtomic
    else if Name = 'record' then
      Kind := xipRecord
    else if Name = 'array' then
      Kind := xipArray
    else if Name = 'jnode' then
      Kind := xipJNode
    else
      Result := False;
  end;
end;

{ whether S (no comments, no white space around it) is one pair of
  parentheses around a pattern that does not start with "." and is none
  of XSLT 4.0 for other items than nodes }
function Parenthesized(const S: TLandrixXmlUtf8): Boolean;
var
  I, Depth, Open: Integer;
  Quote: AnsiChar;
  Inner: TLandrixXmlUtf8;
  Kind: TXsltItemPatternKind;
begin
  Result := False;
  if (Length(S) < 3) or (S[1] <> '(') then
    Exit;
  Depth := 0;
  Quote := #0;
  for I := 1 to Length(S) do
    if Quote <> #0 then
    begin
      if S[I] = Quote then
        Quote := #0;
    end
    else
      case S[I] of
        '''', '"':
          Quote := S[I];
        '(', '[':
          Inc(Depth);
        ')', ']':
          begin
            Dec(Depth);
            if Depth = 0 then
            begin
              Inner := Trim8(Copy(S, 2, Length(S) - 2));
              Result := (I = Length(S)) and (Inner <> '') and (Inner[1] <> '.') and
                not IsItemPattern(Inner, Kind, Open);
              Exit;
            end;
          end;
      end;
end;

{ The alternatives of a union pattern (top-level "|" and "union") without
  comments; the parentheses around a whole pattern or alternative are
  removed (XSLT 3.0 6.5). }
function SplitPattern(const S: TLandrixXmlUtf8): TLandrixXmlUtf8Array;
var
  Text: TLandrixXmlUtf8;

  procedure AddOne(const Branch: TLandrixXmlUtf8);
  begin
    SetLength(Result, Length(Result) + 1);
    Result[High(Result)] := Branch;
  end;

  procedure AddAll(const Branches: TLandrixXmlUtf8Array);
  var
    I: Integer;
  begin
    for I := 0 to Integer(Length(Branches)) - 1 do
      AddOne(Branches[I]);
  end;

  procedure Add(const Branch: TLandrixXmlUtf8);
  begin
    if Parenthesized(Branch) then
      AddAll(SplitPattern(Copy(Branch, 2, Length(Branch) - 2)))
    else
      AddOne(Branch);
  end;

var
  Start, At, Len: Integer;
  Kind: TXsltItemPatternKind;
begin
  Result := nil;
  Text := StripComments(S);
  { these stand alone }
  if IsItemPattern(Trim8(Text), Kind, At) then
  begin
    AddOne(Trim8(Text));
    Exit;
  end;
  Start := 1;
  while NextPatternOperator(Text, Start, True, At, Len) do
  begin
    Add(Trim8(Copy(Text, Start, At - Start)));
    Start := At + Len;
  end;
  Add(Trim8(Copy(Text, Start, Length(Text) - Start + 1)));
end;

{ the default priority of a pattern in XSLT 4.0 (6.4): the lowest of the
  alternatives of a union (each after Axis, "@" or none) }
function PatternPriority40(const Pattern, Axis: TLandrixXmlUtf8; AnyNamespace: Boolean): Double;
var
  Branches: TLandrixXmlUtf8Array;
  I: Integer;
  P: Double;
begin
  Branches := SplitPattern(Pattern);
  Result := 0.5;
  for I := 0 to Integer(Length(Branches)) - 1 do
  begin
    P := DefaultPriority(Axis + Branches[I], True, AnyNamespace);
    if P < Result then
      Result := P;
  end;
end;

function CompareRules(Item1, Item2: Pointer): Integer;
var
  A, B: TXsltRule;
begin
  A := TXsltRule(Item1);
  B := TXsltRule(Item2);
  { the rule tried first comes first: the package (a using package's
    rules first), precedence, priority, the later one }
  if A.Layer <> B.Layer then
    Result := B.Layer - A.Layer
  else if A.Precedence <> B.Precedence then
    Result := B.Precedence - A.Precedence
  else if A.Priority > B.Priority then
    Result := -1
  else if A.Priority < B.Priority then
    Result := 1
  else
    Result := B.Order - A.Order;
end;

procedure AddRuleToMode(Mode: TXsltMode; R: TXsltRule);
var
  Root, Last, I: Integer;
  Key: string;
  L: TList;
  N: TLandrixXmlXPathAstNode;
begin
  Key := '';
  Root := R.Pattern.Root;
  N := R.Pattern.Nodes[Root];
  if (N.Kind = xakPath) and (Length(N.Children) > 0) then
  begin
    Last := N.Children[High(N.Children)];
    N := R.Pattern.Nodes[Last];
    if (N.Kind = xakStep) and (N.NodeTest = xptName) then
    begin
      if N.Axis = xaxChild then
        Key := 'e' + LandrixXmlUtf8ToKey(XsltClarkOf(N.NamespaceUri, N.LocalName))
      else if N.Axis = xaxAttribute then
        Key := 'a' + LandrixXmlUtf8ToKey(XsltClarkOf(N.NamespaceUri, N.LocalName));
    end;
  end;
  if Key = '' then
  begin
    Mode.Others.Add(R);
    Exit;
  end;
  if Mode.Named.Find(Key, I) then
    L := TList(Mode.Named.Objects[I])
  else
  begin
    L := TList.Create;
    Mode.Named.AddObject(Key, L);
  end;
  L.Add(R);
end;

{ whether Text calls the function Name without a prefix or with the
  prefix fn (or as an EQName in the function namespace), outside string literals and
  XPath comments (the prefix is not resolved: fn is taken as the function
  namespace); names are read whole, and a name after $ (also with white
  space or comments between) is a variable, not a call }
function CallsFunction(const Text, Name: TLandrixXmlUtf8): Boolean;
var
  I, J, K, Depth, Start: Integer;
  Quote: AnsiChar;
  Dollar, Match: Boolean;
  Uri, Prefix, Local: TLandrixXmlUtf8;
begin
  Result := False;
  Quote := #0;
  Depth := 0;
  Dollar := False;
  I := 1;
  while I <= Length(Text) do
  begin
    Match := False;
    if Quote <> #0 then
    begin
      if Text[I] = Quote then
        Quote := #0;
    end
    else if (Text[I] = '(') and (I < Length(Text)) and (Text[I + 1] = ':') then
    begin
      Inc(Depth);
      Inc(I);
    end
    else if (Depth > 0) and (Text[I] = ':') and (I < Length(Text)) and (Text[I + 1] = ')') then
    begin
      Dec(Depth);
      Inc(I);
    end
    else if Depth > 0 then
      { inside a comment }
    else if Text[I] in [#9, #10, #13, ' '] then
      { white space keeps a pending $ }
    else if Text[I] = '$' then
      Dollar := True
    else if (Text[I] = '''') or (Text[I] = '"') then
    begin
      Quote := Text[I];
      Dollar := False;
    end
    else if (Text[I] = 'Q') and (I < Length(Text)) and (Text[I + 1] = '{') then
    begin
      { an EQName: its URI is any text up to the closing brace }
      Start := I + 2;
      I := Start;
      while (I <= Length(Text)) and (Text[I] <> '}') do
        Inc(I);
      Uri := Trim8(Copy(Text, Start, I - Start));
      Start := I + 1;
      while (I < Length(Text)) and (Text[I + 1] in ['A'..'Z', 'a'..'z', '0'..'9', '_', '-', '.', #128..#255]) do
        Inc(I);
      Local := Copy(Text, Start, I - Start + 1);
      Match := not Dollar and (Uri = 'http://www.w3.org/2005/xpath-functions') and (Local = Name);
      Dollar := False;
    end
    else if Text[I] in ['A'..'Z', 'a'..'z', '_', #128..#255] then
    begin
      { a name, with an optional prefix (a colon followed by a name start;
        "::" of an axis is no prefix) }
      Start := I;
      while (I < Length(Text)) and (Text[I + 1] in ['A'..'Z', 'a'..'z', '0'..'9', '_', '-', '.', #128..#255]) do
        Inc(I);
      Prefix := '';
      Local := Copy(Text, Start, I - Start + 1);
      if (I + 2 <= Length(Text)) and (Text[I + 1] = ':') and
        (Text[I + 2] in ['A'..'Z', 'a'..'z', '_', #128..#255]) then
      begin
        Prefix := Local;
        Inc(I, 2);
        Start := I;
        while (I < Length(Text)) and (Text[I + 1] in ['A'..'Z', 'a'..'z', '0'..'9', '_', '-', '.', #128..#255]) do
          Inc(I);
        Local := Copy(Text, Start, I - Start + 1);
      end;
      Match := not Dollar and ((Prefix = '') or (Prefix = 'fn')) and (Local = Name);
      Dollar := False;
    end
    else
      Dollar := False;
    if Match then
    begin
      { white space and comments (nested) up to the parenthesis of a call }
      J := I + 1;
      K := 0;
      while J <= Length(Text) do
      begin
        if (Text[J] = '(') and (J < Length(Text)) and (Text[J + 1] = ':') then
        begin
          Inc(K);
          Inc(J);
        end
        else if (K > 0) and (Text[J] = ':') and (J < Length(Text)) and (Text[J + 1] = ')') then
        begin
          Dec(K);
          Inc(J);
        end
        else if (K = 0) and not (Text[J] in [#9, #10, #13, ' ']) then
          Break;
        Inc(J);
      end;
      if (K = 0) and (J <= Length(Text)) and (Text[J] = '(') then
      begin
        Result := True;
        Exit;
      end;
    end;
    Inc(I);
  end;
end;

{ whether S starts with "." and then "/" (white space between) }
function DotSlash(const S: TLandrixXmlUtf8): Boolean;
var
  I: Integer;
begin
  Result := False;
  if (S = '') or (S[1] <> '.') then
    Exit;
  I := 2;
  while (I <= Length(S)) and (S[I] in [#9, #10, #13, ' ']) do
    Inc(I);
  Result := (I <= Length(S)) and (S[I] = '/');
end;

{ whether the pattern branch S is "." or "." with predicates in
  parentheses, or a union that starts so ("(.[1])", "(.)[1]", "(. | a)"):
  such a pattern stands alone and without parentheses (XSLT 3.0 5.5.2).
  Not "(./a)" and "(.)/b", accepted as Saxon does (case
  pattern-dot-parentheses); "(.[1])[1]" is accepted too. }
function ParenthesizedDot(const S: TLandrixXmlUtf8): Boolean;
var
  I, Depth: Integer;
  Quote: AnsiChar;
  HasPredicate: Boolean;

  procedure SkipSpace;
  begin
    while (I <= Length(S)) and (S[I] in [#9, #10, #13, ' ']) do
      Inc(I);
  end;

begin
  Result := False;
  if (S = '') or (S[1] <> '(') then
    Exit;
  I := 1;
  while (I <= Length(S)) and (S[I] in ['(', #9, #10, #13, ' ']) do
    Inc(I);
  if (I > Length(S)) or (S[I] <> '.') then
    Exit;
  Inc(I);
  SkipSpace;
  if (I > Length(S)) or (S[I] in ['.', '/']) then
    Exit;
  HasPredicate := S[I] = '[';
  { the parenthesis that closes the first one }
  Depth := 0;
  Quote := #0;
  I := 1;
  while I <= Length(S) do
  begin
    if Quote <> #0 then
    begin
      if S[I] = Quote then
        Quote := #0;
    end
    else if S[I] in ['''', '"'] then
      Quote := S[I]
    else if S[I] in ['(', '['] then
      Inc(Depth)
    else if S[I] in [')', ']'] then
    begin
      Dec(Depth);
      if Depth = 0 then
        Break;
    end;
    Inc(I);
  end;
  Inc(I);
  SkipSpace;
  Result := (I > Length(S)) or not ((S[I] = '/') or HasPredicate and (S[I] = '['));
end;

{ Whether the node Index of a compiled pattern branch is a pattern as
  Saxon accepts it (the rules of XSLT 3.0, also for XSLT 2.0): steps on the
  child, attribute, namespace, self, descendant and descendant-or-self axes,
  ".", parenthesized patterns and their unions, and at the very start
  (First) a variable or a call of id, key, doc or root; predicates
  anywhere. A number, a string, another function or the parent axis
  as a step is XTSE0340 (error-0340b, "name/1223"). }
function TCompiler.IsPatternNode(X: TLandrixXmlXPathExpression; Index: Integer; First: Boolean): Boolean;

  { the constants XPath 4.0 adds to the literals (Constant): a QName
    literal, true() and false(), a negative number }
  function IsConstant40(const A: TLandrixXmlXPathAstNode): Boolean;
  begin
    Result := (A.Kind = xakNegate) and (X.Nodes[A.Children[0]].Kind in [xakInteger, xakDecimal, xakDouble]) or
      (A.Kind = xakFunction) and
      ((A.Op = Ord(xfnQName)) or (A.Op = Ord(xfnTrue)) or (A.Op = Ord(xfnFalse)));
  end;
var
  N: TLandrixXmlXPathAstNode;
  J, K: Integer;
  Name: TLandrixXmlUtf8;
begin
  N := X.Nodes[Index];
  case N.Kind of
    xakRoot:
      Result := First;
    xakContextItem:
      { "." at the start only as the whole pattern (".[1]" too; not
        "./b" or "a | .") }
      if First then
        Result := FDotPattern
      else
        { not in XSLT 4.0 }
        Result := not FXslt40;
    xakStep:
      begin
        { document-node() without an axis is on the self axis in a pattern
          (XSLT 3.0 5.5.3) }
        if (N.Axis = xaxChild) and ((N.NodeTest = xptDocumentNode) or (N.NodeTest = xptKindTest) and
          (N.SequenceType.KindTest = xktDocument)) and (Copy(X.Text, N.Position, 5) <> 'child') then
          X.NodeArray[Index].Axis := xaxSelf;
        Result := (N.NodeTest <> xptDynamic) and
          not ((N.NodeTest = xptKindTest) and (N.SequenceType.Kind = xtkJNode)) and
          (N.Axis in [xaxChild, xaxAttribute, xaxNamespace, xaxSelf, xaxDescendant, xaxDescendantOrSelf]);
      end;
    xakPath:
      begin
        { the "//" PatternBranch puts before a relative branch (at its
          first byte, also as the first operand of intersect or except):
          the node after it stands at the start }
        if FRelativeBranch and N.RootStart and (N.Position = 1) then
          K := 1
        else if N.RootStart then
        begin
          { "/" only at the start ("a/(/b)" is no pattern) }
          K := -1;
          if not First then
          begin
            Result := False;
            Exit;
          end;
        end
        else
          K := 0;
        Result := True;
        for J := 0 to Integer(Length(N.Children)) - 1 do
          if not IsPatternNode(X, N.Children[J], First and (J = K)) then
            Result := False;
      end;
    xakFilter:
      Result := IsPatternNode(X, N.Children[0], First);
    xakUnion, xakIntersectExcept:
      begin
        Result := True;
        for J := 0 to Integer(Length(N.Children)) - 1 do
          if not IsPatternNode(X, N.Children[J], First) then
            Result := False;
      end;
    xakVariable:
      Result := First;
    xakFunction:
      begin
        Result := False;
        { XSLT 4.0 (6.3.2): also as a later step, doc('a.xml')/id('b') }
        if not First and not FXslt40 then
          Exit;
        { the arguments: literals and variables ("id(@id)" is no pattern) }
        for J := 0 to Integer(Length(N.Children)) - 1 do
          if not (X.Nodes[N.Children[J]].Kind in [xakString, xakInteger, xakDecimal, xakDouble, xakVariable]) and
            not (FXslt40 and IsConstant40(X.Nodes[N.Children[J]])) then
            Exit;
        if N.Op >= 0 then
          Result := (N.Op = Ord(xfnId)) or (N.Op = Ord(xfnElementWithId)) or (N.Op = Ord(xfnRoot)) or
            (N.Op = Ord(xfnDoc))
        else
        begin
          { the functions of the stylesheet's context, in the order
            NewContext declares them }
          K := -1 - N.Op;
          if (K < Integer(Length(FAll.FunctionNames))) and (FAll.FunctionUris[K] = LandrixXmlXPathFunctionNamespace) then
          begin
            Name := FAll.FunctionNames[K];
            Result := (Name = 'key') or (Name = 'doc') or (Name = 'id') or (Name = 'root');
          end;
        end;
      end;
  else
    Result := False;
  end;
end;

{ Whether the pattern part Index of X may match a namespace node: a step
  that asks for one, "." and the nodes of a variable, unless a path goes
  on to other nodes from there. CallsKey: set if it may match nodes of
  key() (id, element-with-id, doc and root give no namespace node) }
function GivesNamespaces(X: TLandrixXmlXPathExpression; Index: Integer; var CallsKey: Boolean): Boolean;
var
  N, Last: TLandrixXmlXPathAstNode;
  I: Integer;
begin
  N := X.Nodes[Index];
  case N.Kind of
    xakStep:
      Result := (N.Axis = xaxNamespace) or (N.NodeTest = xptKindTest) and (N.SequenceType.KindTest = xktNamespace);
    xakContextItem, xakVariable:
      Result := True;
    xakFunction:
      begin
        Result := False;
        if N.Op < 0 then
          CallsKey := True;
      end;
    xakPath, xakFilter, xakUnion, xakIntersectExcept:
      begin
        Result := False;
        if N.Kind = xakPath then
        begin
          Last := X.Nodes[N.Children[High(N.Children)]];
          if (Last.Kind = xakStep) and (Last.Axis in [xaxChild, xaxAttribute, xaxDescendant]) then
            Exit;
        end;
        for I := 0 to Integer(High(N.Children)) do
          if GivesNamespaces(X, N.Children[I], CallsKey) then
            Result := True;
      end;
  else
    Result := False;
  end;
end;

{ whether the pattern branch S (without comments and white space before
  it) starts with a call of id, key, doc, root or element-with-id, with
  or without a prefix (a function of a stylesheet is no pattern) }
function StartsWithRootCall(const S: TLandrixXmlUtf8): Boolean;
var
  I, Start: Integer;
  Name: TLandrixXmlUtf8;
begin
  I := 1;
  Start := 1;
  while (I <= Length(S)) and (S[I] in ['a'..'z', 'A'..'Z', '0'..'9', '-', '_', '.', ':']) do
  begin
    if S[I] = ':' then
      Start := I + 1;
    Inc(I);
  end;
  Name := Copy(S, Start, I - Start);
  while (I <= Length(S)) and (S[I] in [#9, #10, #13, ' ']) do
    Inc(I);
  Result := (I <= Length(S)) and (S[I] = '(') and ((Name = 'id') or (Name = 'key') or (Name = 'doc') or
    (Name = 'root') or (Name = 'element-with-id'));
end;

{ A branch of a pattern as the expression MatchesPattern takes: "//"
  before a relative path (Relative), rooted ones as they are (also one
  that starts with a variable reference, XSLT 3.0 5.5.2, so that it
  matches in a tree without document node),
  document-node(...) as the root tested. }
function TCompiler.PatternBranch(M: TModule; E: Integer; const Branch: TLandrixXmlUtf8; Scope: TScope;
  out Relative: Boolean): TLandrixXmlXPathExpression;
var
  B, Text: TLandrixXmlUtf8;
  Kind: TXsltItemPatternKind;
  Open: Integer;
begin
  { no current group in a pattern (XSLT 2.0 14) }
  if CallsFunction(Branch, 'current-group') then
    Fail(M, E, 'XTSE1060', 'current-group() in a pattern');
  if CallsFunction(Branch, 'current-grouping-key') then
    Fail(M, E, 'XTSE1070', 'current-grouping-key() in a pattern');
  { nor a current merge group (XSLT 3.0 15.6) }
  if CallsFunction(Branch, 'current-merge-group') then
    Fail(M, E, 'XTSE3470', 'current-merge-group() in a pattern');
  if CallsFunction(Branch, 'current-merge-key') or CallsFunction(Branch, 'current-merge-key-array') then
    Fail(M, E, 'XTSE3500', 'current-merge-key() in a pattern');
  B := Branch;
  Open := 1;
  while (Open <= Length(B)) and (B[Open] in ['(', #9, #10, #13, ' ']) do
    Inc(Open);
  if FXslt40 and IsItemPattern(Copy(B, Open, Length(B) - Open + 1), Kind, Open) then
  begin
    if not FSingleBranch or (B[1] = '(') then
      Fail(M, E, 'XTSE0340', 'a pattern for items that are no nodes stands alone: "' +
        LandrixXmlUtf8ToString(Branch) + '"');
    Result := ItemPattern(M, E, B, Scope, Relative);
    Exit;
  end;
  if StripSpace(B) = 'document-node()' then
    B := '/'
  else if Copy(StripSpace(B), 1, 14) = 'document-node(' then
    B := '/self::' + B;
  if (B[1] = '/') or (B[1] = '$') or StartsWithRootCall(B) then
  begin
    Text := B;
    Relative := False;
  end
  else
  begin
    Text := '//' + B;
    Relative := True;
  end;
  Result := nil;
  try
    Result := Compile(M, E, Text, Scope);
  except
    on X: ELandrixXmlXsltError do
      if X.XPathCode = 'XPST0003' then
        Fail(M, E, 'XTSE0340', 'not a pattern: "' + LandrixXmlUtf8ToString(Branch) + '"')
      else
        raise;
  end;
  if ParenthesizedDot(Branch) then
    Fail(M, E, 'XTSE0340', 'a pattern that starts with "." stands without parentheses: "' +
      LandrixXmlUtf8ToString(Branch) + '"');
  FRelativeBranch := Relative;
  { "." at the start: the pattern has this branch alone, and it is not
    "./" or ".//" }
  FDotPattern := FSingleBranch and not DotSlash(Branch);
  { XSLT 4.0: "." is no step at all }
  if FXslt40 and FDotPattern then
    FDotPattern := (Branch[1] = '.') and OnlyPredicates(Trim8(Copy(Branch, 2, Length(Branch) - 1)));
  { (the expression belongs to FC.Expressions) }
  if not IsPatternNode(Result, Result.Root, True) then
    Fail(M, E, 'XTSE0340', 'not a pattern: "' + LandrixXmlUtf8ToString(Branch) + '"');
end;

function IsEQName8(const S: TLandrixXmlUtf8; Prefixed: Boolean): Boolean; forward;
function IsQName8(const S: TLandrixXmlUtf8): Boolean; forward;

{ whether S is a name, with a prefix or a URI in braces or without }
function IsAnyName8(const S: TLandrixXmlUtf8): Boolean;
begin
  Result := IsQName8(S) or IsEQName8(S, True);
end;

{ whether S is the constant that a pattern takes for a key: a string, a
  number, #name, true() or false() (what is wrong in a number or a name
  is found when it is compiled) }
function IsPatternKey(const S: TLandrixXmlUtf8): Boolean;
var
  I: Integer;
begin
  Result := False;
  if S = '' then
    Exit;
  case S[1] of
    '''', '"':
      begin
        { a doubled quote is one in the string }
        I := 1;
        while (I <= Length(S)) and (S[I] = S[1]) do
        begin
          Inc(I);
          while (I <= Length(S)) and (S[I] <> S[1]) do
            Inc(I);
          Inc(I);
        end;
        Result := I = Length(S) + 1;
      end;
    '#':
      Result := IsAnyName8(Copy(S, 2, Length(S) - 1));
    '0'..'9', '.', '-':
      begin
        I := 1;
        if S[1] = '-' then
          I := SkipSpace8(S, 2);
        Result := (I <= Length(S)) and (S[I] in ['0'..'9', '.']);
        while Result and (I <= Length(S)) do
        begin
          Result := (S[I] in ['0'..'9', 'a'..'z', 'A'..'Z', '.', '_']) or
            (S[I] in ['+', '-']) and (S[I - 1] in ['e', 'E']);
          Inc(I);
        end;
      end;
  else
    Result := (StripSpace(S) = 'true()') or (StripSpace(S) = 'false()');
  end;
end;

{ the default priority of a pattern for the atomic type T: 0.5 - 2^-N, N
  the steps from xs:anyAtomicType (XSLT 4.0 6.4.3); False if T is no
  atomic type and no union of some }
function AtomicPriority(const T: TLandrixXmlXPathSequenceType; out Priority: Double): Boolean;
var
  I: Integer;
  P: Double;
begin
  Result := True;
  Priority := 0;
  if T.Kind = xtkEnum then
    { derived from xs:string }
    Priority := 0.25
  else if T.Kind = xtkChoice then
  begin
    Priority := 0.5;
    for I := 0 to LandrixXmlXPathTypePartCount(T) - 1 do
    begin
      Result := Result and AtomicPriority(LandrixXmlXPathTypePart(T, I), P);
      if P < Priority then
        Priority := P;
    end;
  end
  else if T.Kind = xtkAtomic then
    case T.AtomicType of
      xikAnyAtomic:
        Priority := -0.5;
      xikInteger, xikNormalizedString, xikYearMonthDuration, xikDayTimeDuration, xikDateTimeStamp:
        Priority := 0.25;
      xikNonPositiveInteger, xikLong, xikNonNegativeInteger, xikToken:
        Priority := 0.375;
      xikNegativeInteger, xikInt, xikUnsignedLong, xikPositiveInteger, xikLanguage, xikNMTOKEN, xikName:
        Priority := 0.4375;
      xikShort, xikUnsignedInt, xikNCName:
        Priority := 0.46875;
      xikByte, xikUnsignedShort, xikID, xikIDREF, xikENTITY:
        Priority := 0.484375;
      xikUnsignedByte:
        Priority := 0.4921875;
    end
  else
    Result := False;
end;

{ the default priority of a pattern for the labeled record type T: 0.5 -
  2^-(N+1), N the types it extends (6.4.5), whose numbers are in
  ContentType, each after a space }
function RecordPriority(const T: TLandrixXmlXPathSequenceType): Double;
var
  I: Integer;
  Step: Double;
begin
  Step := 1;
  for I := 1 to Length(T.ContentType) do
    if (T.ContentType[I] = ' ') and (I < Length(T.ContentType)) then
      Step := Step / 2;
  if Step = 1 then
    Step := 0.5;
  Result := 0.5 - Step;
end;

{ A pattern of XSLT 4.0 for atomic values, records, maps, arrays or JNodes
  (IsItemPattern): the expression, whose HostObject it is }
function TCompiler.ItemPattern(M: TModule; E: Integer; const Branch: TLandrixXmlUtf8; Scope: TScope;
  out Relative: Boolean): TLandrixXmlXPathExpression;
const
  MapCall = 'Q{http://www.w3.org/2005/xpath-functions/map}';
  Distinct = 'Q{http://www.w3.org/2005/xpath-functions}count(' +
    'Q{http://www.w3.org/2005/xpath-functions}distinct-values((';
var
  P: TXsltItemPattern;

  procedure Wrong;
  begin
    Fail(M, E, 'XTSE0340', 'not a pattern: "' + LandrixXmlUtf8ToString(Branch) + '"');
  end;

  procedure AddSequence(const Text: TLandrixXmlUtf8);
  begin
    P.Sequences.Add(SequencePattern(M, E, Text, Scope));
  end;

  { the test for the keys of a map pattern with the content Text }
  function MapTest(const Text: TLandrixXmlUtf8): TLandrixXmlUtf8;
  var
    I, Stop, Count, Entries: Integer;
    Part, Key, Keys: TLandrixXmlUtf8;
    Wildcard: Boolean;
  begin
    Result := '. instance of map(*)';
    P.Priority := 0.5;
    Wildcard := False;
    Entries := 0;
    Keys := '';
    I := 1;
    if Trim8(Text) <> '' then
      while I <= Length(Text) + 1 do
      begin
        Stop := PatternPartEnd(Text, I, ',');
        Part := Trim8(Copy(Text, I, Stop - I));
        I := Stop + 1;
        if Wildcard or (Part = '') then
          { "*" is the last one }
          Wrong;
        if Part = '*' then
        begin
          Wildcard := True;
          Continue;
        end;
        { the key goes up to a colon that is not in the name #p:n }
        Stop := PatternPartEnd(Part, 1, ':');
        if (Part[1] = '#') and (Stop < Length(Part)) and
          IsAnyName8(Copy(Part, 2, PatternPartEnd(Part, Stop + 1, ': '#9#10#13) - 2)) then
          Stop := PatternPartEnd(Part, Stop + 1, ':');
        Key := Trim8(Copy(Part, 1, Stop - 1));
        if not IsPatternKey(Key) then
          Wrong;
        Inc(Entries);
        if Keys <> '' then
          Keys := Keys + ',';
        Keys := Keys + Key;
        Result := Result + ' and ' + MapCall + 'contains(., ' + Key + ')';
        if Stop <= Length(Part) then
        begin
          AddSequence(Copy(Part, Stop + 1, Length(Part) - Stop));
          Count := Integer(Length(P.Access));
          SetLength(P.Access, Count + 1);
          P.Access[Count] := Compile(M, E, MapCall + 'get(., ' + Key + ')', Scope);
        end;
      end;
    if P.Sequences.Count > 0 then
      P.Priority := 0.25
    else if Entries > 0 then
      P.Priority := 0
    else if Wildcard then
      P.Priority := -0.25;
    if not Wildcard then
    begin
      Result := Result + ' and ' + MapCall + 'size(.) = ';
      if Entries < 2 then
        Result := Result + LandrixXmlStringToUtf8(IntToStr(Entries))
      else
        { a key may be there twice }
        Result := Result + Distinct + Keys + '), ''' + LandrixXmlXPathCodepointCollation + '''))';
    end;
  end;

  { "instance of" for each of the names in Text, separated by "|" }
  function NameTest(const Text: TLandrixXmlUtf8): TLandrixXmlUtf8;
  var
    I, Stop: Integer;
    Name: TLandrixXmlUtf8;
  begin
    Result := '';
    I := 1;
    while I <= Length(Text) + 1 do
    begin
      Stop := PatternPartEnd(Text, I, '|');
      Name := Trim8(Copy(Text, I, Stop - I));
      if not IsAnyName8(Name) or (Result <> '') and (P.Kind = xipRecord) then
        Wrong;
      if Result <> '' then
        Result := Result + ' or ';
      Result := Result + '. instance of ' + Name;
      I := Stop + 1;
    end;
  end;

  { the types of NameTest: the priority }
  procedure CheckTypes(X: TLandrixXmlXPathExpression);
  var
    I, Tests: Integer;
    Found: Double;
    N: TLandrixXmlXPathAstNode;
  begin
    Tests := 0;
    P.Priority := 0.5;
    for I := 0 to X.NodeCount - 1 do
    begin
      N := X.Nodes[I];
      if N.Kind <> xakInstanceOf then
        Continue;
      Inc(Tests);
      Found := 0;
      if P.Kind = xipRecord then
      begin
        if (N.SequenceType.Kind <> xtkRecord) or (N.SequenceType.LocalName = '') then
          Fail(M, E, 'XTSE0340', 'no labeled record type in the pattern "' + LandrixXmlUtf8ToString(Branch) + '"');
        Found := RecordPriority(N.SequenceType);
      end
      else if not AtomicPriority(N.SequenceType, Found) then
        Fail(M, E, 'XTSE0340', 'a type that is not atomic in the pattern "' + LandrixXmlUtf8ToString(Branch) + '"');
      if Found < P.Priority then
        P.Priority := Found;
    end;
    if Tests = 0 then
      Wrong;
  end;

var
  Kind: TXsltItemPatternKind;
  Open, Close: Integer;
  Inner, Rest, Test: TLandrixXmlUtf8;
  Single: Boolean;
begin
  Result := nil;
  Relative := True;
  Single := FSingleBranch;
  if not IsItemPattern(Branch, Kind, Open) then
    Wrong;
  { up to the bracket that closes the one at Open }
  if Kind = xipMap then
    Close := PatternPartEnd(Branch, Open + 1, '}')
  else
    Close := PatternPartEnd(Branch, Open + 1, ')');
  if Close > Length(Branch) then
    Wrong;
  Inner := Copy(Branch, Open + 1, Close - Open - 1);
  { nothing but predicates after it }
  Rest := Trim8(Copy(Branch, Close + 1, Length(Branch) - Close));
  if not OnlyPredicates(Rest) then
    Wrong;
  P := TXsltItemPattern.Create;
  FAll.ItemPatterns.Add(P);
  P.Kind := Kind;
  case Kind of
    xipMap:
      Test := MapTest(Inner);
    xipArray:
      begin
        Test := '. instance of array(*)';
        AddSequence(Inner);
        P.Priority := TXsltSequencePattern(P.Sequences[0]).Priority;
      end;
    xipJNode:
      begin
        { the key and the pattern of the value }
        Close := PatternPartEnd(Inner, 1, ',');
        Test := Trim8(Copy(Inner, 1, Close - 1));
        if (Close > Length(Inner)) or (Test <> '*') and not IsPatternKey(Test) then
          Wrong;
        AddSequence(Copy(Inner, Close + 1, Length(Inner) - Close));
        P.Priority := TXsltSequencePattern(P.Sequences[0]).Priority;
        if (Test <> '*') and (P.Priority < 0.5) then
          P.Priority := 0.5;
        Test := '. instance of jnode(' + Test + ')';
      end;
  else
    Test := NameTest(Inner);
  end;
  try
    if Kind in [xipAtomic, xipRecord] then
      CheckTypes(Compile(M, E, Test, Scope));
    Result := Compile(M, E, '//.[' + Test + ']' + Rest, Scope);
  except
    on X: ELandrixXmlXsltError do
      if X.XPathCode = 'XPST0003' then
        Wrong
      else
        raise;
  end;
  if Rest <> '' then
    if Kind = xipJNode then
      P.Priority := 1
    else
      P.Priority := 0.5;
  Result.HostObject := P;
  FSingleBranch := Single;
end;

{ The pattern Text for a sequence in one for maps, arrays or JNodes (XSLT
  4.0 6.3.5): empty-sequence(), or a pattern with "?", "*" or "+" }
function TCompiler.SequencePattern(M: TModule; E: Integer; const Text: TLandrixXmlUtf8;
  Scope: TScope): TXsltSequencePattern;

  { whether the "*" at the end of S is no wildcard but says how many: a
    whole pattern is before it }
  function StarCounts(const S: TLandrixXmlUtf8): Boolean;
  var
    Before: TLandrixXmlUtf8;
    I: Integer;
  begin
    { a star after a URI in braces is a wildcard }
    Before := MaskEQNames(S);
    Before := Trim8(Copy(Before, 1, Length(Before) - 1));
    Result := (Before <> '') and not (Before[Length(Before)] in ['/', ':', '@', '|']);
    if not Result then
      Exit;
    { an operator before it }
    I := Length(Before);
    while (I > 0) and (Before[I] in ['a'..'z']) do
      Dec(I);
    if (I > 0) and (Before[I] in [#9, #10, #13, ' ', ')', ']', '*']) then
    begin
      Before := Copy(Before, I + 1, Length(Before) - I);
      Result := (Before <> 'union') and (Before <> 'intersect') and (Before <> 'except');
    end;
  end;

var
  S: TLandrixXmlUtf8;
  Branches: TLandrixXmlUtf8Array;
  I: Integer;
  X: TLandrixXmlXPathExpression;
begin
  Branches := nil;
  Result := TXsltSequencePattern.Create;
  try
    S := Trim8(Text);
    Result.Priority := 0.5;
    if StripSpace(S) = 'empty-sequence()' then
    begin
      Result.Empty := True;
      Exit;
    end;
    Result.Occurrence := xocOne;
    if S <> '' then
      case S[Length(S)] of
        '?':
          Result.Occurrence := xocOptional;
        '+':
          Result.Occurrence := xocOneOrMore;
        '*':
          if StarCounts(S) then
            Result.Occurrence := xocMany;
      end;
    if Result.Occurrence <> xocOne then
      S := Trim8(Copy(S, 1, Length(S) - 1));
    Branches := SplitPattern(S);
    SetLength(Result.Patterns, Length(Branches));
    SetLength(Result.Relative, Length(Branches));
    for I := 0 to Integer(Length(Branches)) - 1 do
    begin
      if Branches[I] = '' then
        Fail(M, E, 'XTSE0340', 'an empty pattern');
      FSingleBranch := Length(Branches) = 1;
      Result.Patterns[I] := PatternBranch(M, E, Branches[I], Scope, Result.Relative[I]);
    end;
    X := Result.Patterns[0];
    if X.HostObject <> nil then
      Result.Priority := TXsltItemPattern(X.HostObject).Priority
    else
      Result.Priority := PatternPriority40(S, '', XPathDefaultNamespace(M, E) = '##any');
  except
    Result.Free;
    raise;
  end;
end;

{ xsl:number (XSLT 3.0 12): value or the place of the selected node
  (level, count, from), the format, lang, ordinal, letter-value, the
  grouping and start-at as templates. }
procedure TCompiler.CompileNumber(M: TModule; E: Integer; Scope: TScope; Instr: TXsltInstr);
var
  V: TLandrixXmlUtf8;
  Branches: TLandrixXmlUtf8Array;
  Starts: TLandrixXmlXPathIntArray;
  I: Integer;
begin
  Branches := nil;
  Starts := nil;
  for I := E + 1 to E + M.Tree.AttributeCount[E] do
    if M.Tree.NamespaceUriUtf8(I) = '' then
    begin
      V := M.Tree.LocalNameUtf8(I);
      if (V <> 'value') and (V <> 'select') and (V <> 'level') and (V <> 'count') and (V <> 'from') and
        (V <> 'format') and (V <> 'lang') and (V <> 'letter-value') and (V <> 'ordinal') and
        (V <> 'grouping-separator') and (V <> 'grouping-size') and (V <> 'start-at') and (V <> 'version') and
        (V <> 'xpath-default-namespace') and (V <> 'exclude-result-prefixes') and
        (V <> 'extension-element-prefixes') and (V <> 'use-when') and (V <> 'expand-text') and
        (V <> 'default-collation') and (V <> 'default-validation') and (V <> 'default-mode') and
        (V <> 'input-type-annotations') and not Forwards(M, E) then
        Fail(M, E, 'XTSE0090', 'xsl:number has no attribute ' + LandrixXmlUtf8ToString(V));
    end;
  I := M.Tree.FirstChild(E);
  while I >= 0 do
  begin
    if (M.Tree.Kind[I] = xnkElement) or (M.Tree.Kind[I] = xnkText) and (Trim8(M.Tree.ValueUtf8(I)) <> '') then
      Fail(M, E, 'XTSE0260', 'xsl:number must be empty');
    I := M.Tree.NextSibling[I];
  end;
  Instr.NumberValue := CompileAttr(M, E, 'value', Scope);
  Instr.Select := CompileAttr(M, E, 'select', Scope);
  if (Instr.NumberValue <> nil) and ((Instr.Select <> nil) or Attr(M, E, 'level', V) or Attr(M, E, 'count', V) or
    Attr(M, E, 'from', V)) then
    Fail(M, E, 'XTSE0975', 'xsl:number has value and select, level, count or from');
  Instr.NumberLevel := 0;
  if Attr(M, E, 'level', V) then
  begin
    V := Trim8(V);
    if V = 'multiple' then
      Instr.NumberLevel := 1
    else if V = 'any' then
      Instr.NumberLevel := 2
    else if V <> 'single' then
      Fail(M, E, 'XTSE0020', 'level must be single, multiple or any');
  end;
  if Attr(M, E, 'count', V) then
  begin
    Branches := SplitPattern(V);
    FSingleBranch := Length(Branches) = 1;
    SetLength(Instr.CountPatterns, Length(Branches));
    SetLength(Instr.CountRelative, Length(Branches));
    SetLength(Instr.CountUris, Length(Branches));
    SetLength(Instr.CountLocals, Length(Branches));
    Instr.CountPlain := True;
    for I := 0 to Integer(Length(Branches)) - 1 do
    begin
      if Branches[I] = '' then
        Fail(M, E, 'XTSE0340', 'an empty pattern');
      Instr.CountPatterns[I] := PatternBranch(M, E, Branches[I], Scope, Instr.CountRelative[I]);
      if not PlainNameTest(M, E, Branches[I], Instr.CountUris[I], Instr.CountLocals[I]) then
        Instr.CountPlain := False;
    end;
  end;
  if Attr(M, E, 'from', V) then
  begin
    Branches := SplitPattern(V);
    FSingleBranch := Length(Branches) = 1;
    SetLength(Instr.FromPatterns, Length(Branches));
    SetLength(Instr.FromRelative, Length(Branches));
    for I := 0 to Integer(Length(Branches)) - 1 do
    begin
      if Branches[I] = '' then
        Fail(M, E, 'XTSE0340', 'an empty pattern');
      Instr.FromPatterns[I] := PatternBranch(M, E, Branches[I], Scope, Instr.FromRelative[I]);
    end;
  end;
  if not Attr(M, E, 'format', V) then
    V := '1';
  Instr.FormatAvt := CompileAvt(M, E, V, Scope);
  if Attr(M, E, 'lang', V) and (V <> '') then
    Instr.NumberLang := CompileAvt(M, E, V, Scope);
  if Attr(M, E, 'ordinal', V) then
    Instr.NumberOrdinal := CompileAvt(M, E, V, Scope);
  { Saxon trims a literal letter-value, not the value of an expression }
  if Attr(M, E, 'letter-value', V) then
    Instr.LetterValue := CompileAvt(M, E, Trim8(V), Scope);
  if Attr(M, E, 'grouping-separator', V) then
    Instr.GroupingSeparator := CompileAvt(M, E, V, Scope);
  if Attr(M, E, 'grouping-size', V) then
    Instr.GroupingSize := CompileAvt(M, E, V, Scope);
  { a literal start-at is checked here (XTSE0020), a computed one when
    it is evaluated (XTDE0030) }
  if Attr(M, E, 'start-at', V) then
  begin
    Instr.StartAt := CompileAvt(M, E, V, Scope);
    if AvtLiteral(Instr.StartAt, V) then
      case XsltParseStartAt(V, Starts) of
        1: Fail(M, E, 'XTSE0020', 'start-at must be integers separated by white space: "' +
          LandrixXmlUtf8ToString(V) + '"');
        2: Unsupported(M, E, 'xsl:number start-at with an integer beyond 32 bits');
      end;
  end;
end;

{ xsl:for-each-group: the population, one of group-by, group-adjacent,
  group-starting-with, group-ending-with and in XSLT 4.0 split-when and
  merge-when (XTSE1080), the body. }
procedure TCompiler.CompileGroup(M: TModule; E: Integer; Scope: TScope; Instr: TXsltInstr);
var
  V, Pattern: TLandrixXmlUtf8;
  Branches: TLandrixXmlUtf8Array;
  I, Count, C: Integer;

  { the expression V of split-when or merge-when, with two variables in
    Slot and the slot after it }
  procedure CompileWhen(const First, Second: TLandrixXmlUtf8);
  var
    Saved: Integer;
  begin
    Instr.Slot := Scope.NextSlot;
    Inc(Scope.NextSlot, 2);
    if Scope.NextSlot > Scope.MaxSlot then
      Scope.MaxSlot := Scope.NextSlot;
    Saved := Scope.Count;
    Scope.Add(First, First, Instr.Slot);
    Scope.Add(Second, Second, Instr.Slot + 1);
    Instr.Test := Compile(M, E, V, Scope);
    Scope.Count := Saved;
  end;

begin
  Branches := nil;
  Instr.Select := Compile(M, E, ReqAttr(M, E, 'select'), Scope);
  Count := 0;
  if Attr(M, E, 'group-by', V) then
  begin
    Instr.GroupKind := 0;
    Instr.Test := Compile(M, E, V, Scope);
    Inc(Count);
  end;
  if Attr(M, E, 'group-adjacent', V) then
  begin
    Instr.GroupKind := 1;
    Instr.Test := Compile(M, E, V, Scope);
    Inc(Count);
  end;
  if Attr(M, E, 'group-starting-with', V) then
  begin
    Instr.GroupKind := 2;
    Pattern := V;
    Inc(Count);
  end;
  if Attr(M, E, 'group-ending-with', V) then
  begin
    Instr.GroupKind := 3;
    Pattern := V;
    Inc(Count);
  end;
  if FXslt40 and Attr(M, E, 'split-when', V) then
  begin
    CompileWhen('group', 'next');
    Instr.GroupKind := 4;
    Inc(Count);
  end;
  if FXslt40 and Attr(M, E, 'merge-when', V) then
  begin
    CompileWhen('group-a', 'group-b');
    Instr.GroupKind := 5;
    Instr.GroupPosition := (Pos8('position', V) > 0) or (Pos8('last', V) > 0);
    Inc(Count);
  end;
  if (Count <> 1) and FXslt40 then
    Fail(M, E, 'XTSE1080', 'xsl:for-each-group needs exactly one of group-by, group-adjacent, ' +
      'group-starting-with, group-ending-with, split-when and merge-when');
  if Count <> 1 then
    Fail(M, E, 'XTSE1080', 'xsl:for-each-group needs exactly one of group-by, group-adjacent, ' +
      'group-starting-with and group-ending-with');
  Instr.DefaultCollation := DefaultCollationOf(M, E);
  if (Instr.GroupKind <= 1) and Attr(M, E, 'collation', V) then
  begin
    Instr.CollationAvt := CompileAvt(M, E, V, Scope);
    if AvtLiteral(Instr.CollationAvt, V) then
      CheckCollation(Self, M, E, Trim8(V), 'XTDE1110');
  end;
  { composite="yes": the whole key one value (XSLT 3.0 14.1); with a
    pattern XTSE1090 as in Saxon (composite="no" passes; in XSLT 4.0
    the attribute itself is the error) }
  if FXslt40 and (Instr.GroupKind >= 2) and Attr(M, E, 'composite', V) then
    Fail(M, E, 'XTSE1090', 'composite only with group-by or group-adjacent');
  if YesNoAttr(M, E, 'composite') then
  begin
    if Instr.GroupKind >= 2 then
      Fail(M, E, 'XTSE1090', 'composite="yes" only with group-by or group-adjacent');
    Instr.GroupComposite := True;
  end;
  if Instr.GroupKind >= 2 then
  begin
    if Attr(M, E, 'collation', V) then
      Fail(M, E, 'XTSE1090', 'collation only with group-by or group-adjacent');
  end;
  if Instr.GroupKind in [2, 3] then
  begin
    Branches := SplitPattern(Pattern);
    FSingleBranch := Length(Branches) = 1;
    SetLength(Instr.CountPatterns, Length(Branches));
    SetLength(Instr.CountRelative, Length(Branches));
    for I := 0 to Integer(Length(Branches)) - 1 do
    begin
      if Branches[I] = '' then
        Fail(M, E, 'XTSE0340', 'an empty pattern');
      Instr.CountPatterns[I] := PatternBranch(M, E, Branches[I], Scope, Instr.CountRelative[I]);
    end;
  end;
  C := CompileSorts(M, E, Scope, Instr);
  if C >= 0 then
    CompileBody(M, E, Scope, Instr.Body, C);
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

function XsltFormatClark(const Name: TLandrixXmlUtf8; const Prefixes, Uris: TLandrixXmlUtf8Array;
  Prefixed: Boolean): TLandrixXmlUtf8;
var
  I, P: Integer;
  Prefix, Local: TLandrixXmlUtf8;
begin
  Result := '';
  if Copy(Name, 1, 2) = 'Q{' then
  begin
    { the URI's white space collapsed, as QNameToClark }
    P := Pos8('}', Name);
    Local := Copy(Name, P + 1, MaxInt);
    if Prefixed and (P > 0) then
      Local := WithoutPrefix(Copy(Name, 3, P - 3), Local);
    if (P > 0) and IsNCName8(Local) and (Pos8('{', Copy(Name, 3, P - 3)) = 0) then
      Result := XsltClarkOf(Collapse8(Copy(Name, 3, P - 3)), Local);
    Exit;
  end;
  P := Pos8(':', Name);
  if P = 0 then
  begin
    if IsNCName8(Name) then
      Result := Name;
    Exit;
  end;
  Prefix := Copy(Name, 1, P - 1);
  Local := Copy(Name, P + 1, MaxInt);
  if not IsNCName8(Prefix) or not IsNCName8(Local) then
    Exit;
  for I := 0 to Integer(Length(Prefixes)) - 1 do
    if Prefixes[I] = Prefix then
      Result := XsltClarkOf(Uris[I], Local);
end;

function XsltOutputPropertyStatus(const Name, Value: TLandrixXmlUtf8; Xslt40: Boolean): TXPathOutputStatus;
var
  Kind: Integer;
begin
  Kind := 0;
  if Xslt40 then
    Kind := LandrixXmlXPathOutputKind40(Name);
  { encoding: any name, an encoding the serializer does not write raises
    when it serializes (an xsl:output of lower precedence may name one
    that is never used, and TransformToTree does not serialize) }
  if (Name = 'item-separator') or (Name = 'parameter-document') or (Name = 'encoding') or (Kind = 2) then
    Result := xosSupported
  else if (Name = 'method') and ((Value = 'json') or (Value = 'adaptive') or Xslt40 and (Value = 'csv')) then
    Result := xosSupported
  else if (Name = 'allow-duplicate-names') or (Name = 'build-tree') or (Kind = 1) then
  begin
    if (Value = 'yes') or (Value = 'no') or (Value = 'true') or (Value = 'false') or (Value = '1') or
      (Value = '0') then
      Result := xosSupported
    else
      Result := xosInvalid;
  end
  else if Name = 'json-node-output-method' then
  begin
    if (Value = 'xml') or (Value = 'xhtml') or (Value = 'html') or (Value = 'text') then
      Result := xosSupported
    else if Pos8(':', Value) > 0 then
      { a vendor method }
      Result := xosUnsupported
    else
      Result := xosInvalid;
  end
  else
    Result := XPathOutputPropertyStatus(Name, Value);
end;

function XsltOutputValue(const Name, Value: TLandrixXmlUtf8): TLandrixXmlUtf8;
begin
  if (Name = 'item-separator') or (LandrixXmlXPathOutputKind40(Name) = 2) then
    Result := Value
  else
    Result := Trim8(Value);
end;

procedure XsltReadParameters(Tree: TLandrixXmlXPathTree; Props: TXPathOutputProperties; Xslt40: Boolean);
var
  E: Integer;
begin
  E := Tree.DocumentElement;
  if (E < 0) or (Tree.NamespaceUriUtf8(E) <> 'http://www.w3.org/2010/xslt-xquery-serialization') or
    (Tree.LocalNameUtf8(E) <> 'serialization-parameters') then
    raise ELandrixXmlXPathError.CreateXPath('SEPM0017', 'the document element is no ' +
      'output:serialization-parameters element');
  Props.Rules40 := Xslt40;
  LandrixXmlXPathReadSerializationParameters(Tree, E, Props);
end;

function XsltOutputConflict(Props: TXPathOutputProperties): string;
var
  Raw: Boolean;
begin
  Result := '';
  Raw := (Props.Value('method', '') = 'json') or (Props.Value('method', '') = 'adaptive') or
    (Props.Value('method', '') = 'csv');
  { build-tree="no" with a tree method changes nothing here: the
    serialized result is the same (sequence normalization), and
    TransformToTree builds the tree in any case }
  if Props.Has('build-tree') and Raw and (Props.Value('build-tree', '') = 'yes') then
    Result := 'build-tree="' + LandrixXmlUtf8ToString(Props.Value('build-tree', '')) + '" with the method ' +
      LandrixXmlUtf8ToString(Props.Value('method', 'xml'));
end;

function XsltCDataNames(const Value: TLandrixXmlUtf8; const Prefixes, Uris: TLandrixXmlUtf8Array;
  Prefixed: Boolean; out Names, Bad: TLandrixXmlUtf8): Boolean;
var
  I, J, Start: Integer;
  T, C, Default: TLandrixXmlUtf8;
begin
  Result := False;
  Names := '';
  Bad := '';
  Default := '';
  for J := 0 to Integer(Length(Prefixes)) - 1 do
    if Prefixes[J] = '' then
      Default := Uris[J];
  I := 1;
  while I <= Length(Value) do
  begin
    while (I <= Length(Value)) and (Value[I] in [#9, #10, #13, ' ']) do
      Inc(I);
    Start := I;
    while (I <= Length(Value)) and not (Value[I] in [#9, #10, #13, ' ']) do
      Inc(I);
    if I = Start then
      Continue;
    T := Copy(Value, Start, I - Start);
    if (Copy(T, 1, 2) <> 'Q{') and (Pos8(':', T) = 0) then
    begin
      C := '';
      if IsNCName8(T) then
        C := XsltClarkOf(Default, T);
    end
    else
      C := XsltFormatClark(T, Prefixes, Uris, Prefixed);
    if C = '' then
    begin
      Bad := T;
      Exit;
    end;
    if Names <> '' then
      Names := Names + ' ';
    Names := Names + C;
  end;
  Result := True;
end;

procedure XsltNameArgument(Evaluator: TLandrixXmlXPathEvaluator; const Arg: TLandrixXmlXPathSequence;
  const Code, FunctionName: string; const DefaultUri: TLandrixXmlUtf8; out Uri, Local: TLandrixXmlUtf8);
var
  S, Prefix: TLandrixXmlUtf8;
  A, B, I: Integer;
begin
  { XSLT 4.0: also an xs:QName }
  if (Arg.Count = 1) and (Arg.Items[0].Kind = xikQName) and (Evaluator.CallerExpression <> nil) and
    (Evaluator.CallerExpression.Profile = xppXPath40) then
  begin
    LandrixXmlXPathQNameParts(Arg.Items[0], Uri, Local);
    Exit;
  end;
  S := Evaluator.ItemString(Evaluator.ConvertSequence(Arg, LandrixXmlXPathParseSequenceType('xs:string', nil),
    FunctionName).Items[0]);
  A := 1;
  B := Length(S);
  while (A <= B) and (S[A] in [#9, #10, #13, ' ']) do
    Inc(A);
  while (B >= A) and (S[B] in [#9, #10, #13, ' ']) do
    Dec(B);
  S := Copy(S, A, B - A + 1);
  { an EQName (Q, the namespace URI in braces, the local name), as Saxon
    takes it }
  if (Length(S) > 2) and (S[1] = 'Q') and (S[2] = '{') then
  begin
    I := Pos8('}', S);
    Uri := Collapse8(Copy(S, 3, I - 3));
    Local := Copy(S, I + 1, Length(S) - I);
    if (Evaluator.CallerExpression <> nil) and (Evaluator.CallerExpression.Profile = xppXPath40) then
      Local := WithoutPrefix(Uri, Local);
    if (I = 0) or (Pos8('{', Uri) > 0) or not IsNCName8(Local) then
      raise ELandrixXmlXPathError.CreateXPath(Code, FunctionName + ': ' + LandrixXmlUtf8ToString(S) +
        ' is no EQName');
    Exit;
  end;
  I := Pos8(':', S);
  Uri := DefaultUri;
  Local := S;
  Prefix := '';
  if I > 0 then
  begin
    Prefix := Copy(S, 1, I - 1);
    Local := Copy(S, I + 1, Length(S) - I);
  end;
  if (I = 0) and (DefaultUri = '#') and ((Evaluator.CallerExpression = nil) or
    not Evaluator.CallerExpression.LookupNamespace('#ns:', Uri)) then
    Uri := '';
  if (I > 0) and (Prefix = 'xml') then
    Uri := LandrixXmlNamespaceXml;
  if not IsNCName8(Local) or (I > 0) and (Prefix <> 'xml') and (not IsNCName8(Prefix) or
    (Evaluator.CallerExpression = nil) or not Evaluator.CallerExpression.LookupNamespace('#ns:' + Prefix, Uri) or
    (Uri = '')) then
    raise ELandrixXmlXPathError.CreateXPath(Code, FunctionName + ': ' + LandrixXmlUtf8ToString(S) +
      ' is no QName with a bound prefix');
end;

procedure BindEmptyPrefix(Context: TLandrixXmlXPathStaticContext);
var
  Uri: TLandrixXmlUtf8;
begin
  if not Context.LookupNamespace('#ns:', Uri) then
    Uri := '';
  Context.AddNamespace('', Uri);
end;

function XsltSystemPropertyItems(AllowEvaluate: Boolean): TLandrixXmlXPathSequence;
var
  I: Integer;
  V: TLandrixXmlUtf8;

  procedure Add(const Local, Value: TLandrixXmlUtf8);
  begin
    LandrixXmlXPathAppend(Result, LandrixXmlXPathQNameItem(XsltNamespace, 'xsl', Local).Items[0]);
    if (Value = 'yes') or (Value = 'no') then
      LandrixXmlXPathAppend(Result, LandrixXmlXPathBooleanItem(Value = 'yes').Items[0])
    else
      LandrixXmlXPathAppend(Result, LandrixXmlXPathStringItem(Value).Items[0]);
  end;

begin
  Result := LandrixXmlXPathEmpty;
  for I := Low(XsltSystemProperties) to High(XsltSystemProperties) do
  begin
    V := LandrixXmlStringToUtf8(XsltSystemProperties[I].Name);
    Add(V, XsltSystemProperty(XsltNamespace, V, AllowEvaluate, True));
  end;
  for I := Low(XsltMissingLibraries40) to High(XsltMissingLibraries40) do
    Add(LandrixXmlStringToUtf8(XsltMissingLibraries40[I]), 'no');
end;

function XsltSystemProperty(const Uri, Local: TLandrixXmlUtf8; AllowEvaluate, Xslt40: Boolean): TLandrixXmlUtf8;
var
  I: Integer;
begin
  Result := '';
  if Uri <> XsltNamespace then
    Exit;
  for I := Low(XsltSystemProperties) to High(XsltSystemProperties) do
    if LandrixXmlStringToUtf8(XsltSystemProperties[I].Name) = Local then
    begin
      if not AllowEvaluate and (XsltSystemProperties[I].Name = XsltDynamicEvaluation) then
        Result := 'no'
      else if Xslt40 and ((Local = 'version') or (Local = 'xpath-version')) then
        Result := '4.0'
      else
        Result := LandrixXmlStringToUtf8(XsltSystemProperties[I].Value);
      Exit;
    end;
  if Xslt40 then
    for I := Low(XsltMissingLibraries40) to High(XsltMissingLibraries40) do
      if LandrixXmlStringToUtf8(XsltMissingLibraries40[I]) = Local then
        Result := 'no';
end;

function XsltStaticCaller(Evaluator: TLandrixXmlXPathEvaluator): Boolean;
var
  S: TLandrixXmlUtf8;
begin
  Result := (Evaluator.CallerExpression <> nil) and Evaluator.CallerExpression.LookupNamespace('#static:', S);
end;

function XsltArityArgument(Evaluator: TLandrixXmlXPathEvaluator; const Arg: TLandrixXmlXPathSequence): Integer;
var
  Count: TLandrixXmlUtf8;
begin
  Result := -1;
  { XSLT 4.0: the empty sequence for any arity }
  if (Arg.Count = 0) and (Evaluator.CallerExpression <> nil) and
    (Evaluator.CallerExpression.Profile = xppXPath40) then
    Exit;
  Count := Evaluator.ItemString(Evaluator.ConvertSequence(Arg, LandrixXmlXPathParseSequenceType('xs:integer', nil),
    'function-available()').Items[0]);
  if (Count = '') or (Count[1] <> '-') then
    if Length(Count) > 9 then
      Result := MaxInt
    else
      Result := StrToInt(LandrixXmlUtf8ToString(Count));
end;

function XsltFunctionAvailable(Evaluator: TLandrixXmlXPathEvaluator; FC: TXsltCompiled;
  const Uri, Local: TLandrixXmlUtf8; Arity: Integer): Boolean;
var
  Named, Listed: Boolean;

  procedure Check(const F: TXsltFunctionInfo);
  begin
    if (LandrixXmlStringToUtf8(F.Name) = Local) and ((Arity < 0) or (F.Arity = Arity)) then
    begin
      Named := True;
      if F.UseWhen then
        Listed := True;
    end;
  end;

var
  I: Integer;
begin
  if (Length(FC.Root.FunctionNames) = 0) or XsltStaticCaller(Evaluator) then
  begin
    { a static expression: the XSLT functions of the tables (also where the XPath
      units have a function of the name: current, document) }
    if (Uri = LandrixXmlXPathFunctionNamespace) or (Uri = ExslCommonNamespace) or (Uri = MsxslNamespace) then
    begin
      Named := False;
      Listed := False;
      for I := Low(XsltFixedFunctions) to High(XsltFixedFunctions) do
        if XsltFixedFunctionUri(I, FC.Xslt40) = Uri then
          Check(XsltFixedFunctions[I]);
      if Uri = LandrixXmlXPathFunctionNamespace then
        for I := Low(XsltModuleFunctions) to High(XsltModuleFunctions) do
          Check(XsltModuleFunctions[I]);
      if Named then
      begin
        Result := Listed;
        Exit;
      end;
    end;
    Result := (Evaluator.CallerExpression <> nil) and
      LandrixXmlXPathBuiltinExists(Uri, Local, Arity, Evaluator.CallerExpression.Profile);
    Exit;
  end;
  Result := (Evaluator.CallerExpression <> nil) and
    LandrixXmlXPathBuiltinExists(Uri, Local, Arity, Evaluator.CallerExpression.Profile);
  if Result then
    Exit;
  Result := FC.FindFunction(Uri, Local, Arity) >= 0;
end;

function XsltTypeAvailable(Evaluator: TLandrixXmlXPathEvaluator; const Arg: TLandrixXmlXPathSequence;
  Xslt40: Boolean): Boolean;
var
  Uri, Local: TLandrixXmlUtf8;
  Ctx: TLandrixXmlXPathStaticContext;
  DefaultUri: TLandrixXmlUtf8;
begin
  Result := False;
  { XSLT 4.0 24.2.4: a name without a prefix is in the default namespace
    of element and type names }
  DefaultUri := '';
  if Xslt40 and (Evaluator.CallerExpression <> nil) then
  begin
    DefaultUri := Evaluator.CallerExpression.DefaultElementNamespace;
    if DefaultUri = '##any' then
      DefaultUri := LandrixXmlXPathSchemaNamespace;
  end;
  XsltNameArgument(Evaluator, Arg, 'XTDE1428', 'type-available()', DefaultUri, Uri, Local);
  if Uri <> LandrixXmlXPathSchemaNamespace then
    Exit;
  { the names element(*, T) takes, and xs:numeric }
  if Local = 'numeric' then
  begin
    Result := True;
    Exit;
  end;
  Ctx := TLandrixXmlXPathStaticContext.Create;
  try
    Ctx.Profile := XsltProfile[Xslt40];
    try
      LandrixXmlXPathParseSequenceType('element(*, Q{' + LandrixXmlXPathSchemaNamespace + '}' + Local + ')', Ctx);
      Result := True;
    except
      on E: ELandrixXmlXPathError do
        if E.Code = xecLimit then
          raise;
    end;
  finally
    Ctx.Free;
  end;
end;

function XsltAvailableSystemProperties(Xslt40: Boolean): TLandrixXmlXPathSequence;
var
  I: Integer;
begin
  Result := LandrixXmlXPathEmpty;
  for I := Low(XsltSystemProperties) to High(XsltSystemProperties) do
    LandrixXmlXPathAppend(Result, LandrixXmlXPathQNameItem(XsltNamespace, 'xsl',
      LandrixXmlStringToUtf8(XsltSystemProperties[I].Name)).Items[0]);
  if Xslt40 then
    for I := Low(XsltMissingLibraries40) to High(XsltMissingLibraries40) do
      LandrixXmlXPathAppend(Result, LandrixXmlXPathQNameItem(XsltNamespace, 'xsl',
        LandrixXmlStringToUtf8(XsltMissingLibraries40[I])).Items[0]);
end;

{ xsl:strip-space or xsl:preserve-space: its elements attribute, a list
  of name tests ("*", "prefix:*", "*:name", a QName or an EQName with a
  local name or "*"). The same test in xsl:strip-space and
  xsl:preserve-space of one import precedence is XTSE0270 (XSLT 3.0
  4.4.2). }
procedure TCompiler.CompileSpace(D: TDecl; Strip: Boolean);
var
  M: TModule;
  E, I, Start, N, P: Integer;
  List, Token, Prefix, Uri, Local: TLandrixXmlUtf8;
  Kind: Integer;
begin
  M := D.Module;
  E := D.Element;
  List := ReqAttr(M, E, 'elements');
  I := 1;
  while I <= Length(List) do
  begin
    while (I <= Length(List)) and (List[I] in [#9, #10, #13, ' ']) do
      Inc(I);
    Start := I;
    while (I <= Length(List)) and not (List[I] in [#9, #10, #13, ' ']) do
      Inc(I);
    if I = Start then
      Break;
    Token := Copy(List, Start, I - Start);
    Uri := '';
    Local := '';
    P := Pos8('}', Token);
    if (Copy(Token, 1, 2) = 'Q{') and (P > 0) then
    begin
      Uri := Copy(Token, 3, P - 3);
      Local := Copy(Token, P + 1, MaxInt);
      if FXslt40 then
        Local := WithoutPrefix(Uri, Local);
      Kind := 0;
      if Local = '*' then
      begin
        Kind := 1;
        Local := '';
      end
      else if not IsNCName8(Local) then
        Fail(M, E, 'XTSE0020', 'not a name test: "' + LandrixXmlUtf8ToString(Token) + '"');
    end
    else if Token = '*' then
      Kind := 2
    else if (Length(Token) > 2) and (Token[1] = '*') and (Token[2] = ':') then
    begin
      Kind := 3;
      Local := Copy(Token, 3, MaxInt);
      Prefix := '';
      if not IsNCName8(Local) then
        Fail(M, E, 'XTSE0020', 'not a name test: "' + LandrixXmlUtf8ToString(Token) + '"');
    end
    else
    begin
      P := Pos8(':', Token);
      { an empty prefix is one that is not declared (as in Saxon) }
      if P = 1 then
        Fail(M, E, 'XTSE0280', 'the empty prefix in "' + LandrixXmlUtf8ToString(Token) + '" is not declared');
      if (P > 1) and (Copy(Token, P + 1, MaxInt) = '*') then
      begin
        Kind := 1;
        Prefix := Copy(Token, 1, P - 1);
      end
      else
      begin
        Kind := 0;
        if P > 0 then
        begin
          Prefix := Copy(Token, 1, P - 1);
          Local := Copy(Token, P + 1, MaxInt);
        end
        else
        begin
          Prefix := '';
          Local := Token;
        end;
        if not IsNCName8(Local) then
          Fail(M, E, 'XTSE0020', 'not a name test: "' + LandrixXmlUtf8ToString(Token) + '"');
      end;
      if Prefix <> '' then
      begin
        if not IsNCName8(Prefix) then
          Fail(M, E, 'XTSE0020', 'not a name test: "' + LandrixXmlUtf8ToString(Token) + '"');
        if Prefix = 'xml' then
          Uri := 'http://www.w3.org/XML/1998/namespace'
        else if not M.LookupNamespace(E, Prefix, Uri) or (Uri = '') then
          Fail(M, E, 'XTSE0280', 'the prefix ' + LandrixXmlUtf8ToString(Prefix) + ' is not declared');
      end
      else if Kind = 0 then
      begin
        { an unprefixed name: the default element namespace of XPath;
          ##any does not apply here (XSLT 4.0 5.1.2.1): no namespace }
        Uri := XPathDefaultNamespace(M, E);
        if FXslt40 and (Uri = '##any') then
          Uri := '';
      end;
    end;
    N := Integer(Length(FC.SpaceKinds));
    for P := 0 to N - 1 do
      if (FC.SpaceStrip[P] <> Strip) and (FC.SpacePrecedences[P] = D.Precedence) and (FC.SpaceKinds[P] = Kind) and
        (FC.SpaceUris[P] = Uri) and (FC.SpaceLocals[P] = Local) then
        Fail(M, E, 'XTSE0270', '"' + LandrixXmlUtf8ToString(Token) + '" is in xsl:strip-space and in ' +
          'xsl:preserve-space of the same import precedence');
    SetLength(FC.SpaceKinds, N + 1);
    SetLength(FC.SpaceUris, N + 1);
    SetLength(FC.SpaceLocals, N + 1);
    SetLength(FC.SpaceStrip, N + 1);
    SetLength(FC.SpacePrecedences, N + 1);
    SetLength(FC.SpaceOrders, N + 1);
    FC.SpaceKinds[N] := Kind;
    FC.SpaceUris[N] := Uri;
    FC.SpaceLocals[N] := Local;
    FC.SpaceStrip[N] := Strip;
    FC.SpacePrecedences[N] := D.Precedence;
    FC.SpaceOrders[N] := D.Order;
    if Strip then
      FC.HasStrip := True;
  end;
end;

{ xsl:key: the declarations of one name are combined (all precedences);
  key() resolves a prefix of the name with the namespaces of the calling
  expression. }
procedure TCompiler.CompileKey(D: TDecl);
var
  M: TModule;
  E, I: Integer;
  Name, V: TLandrixXmlUtf8;
  Branches: TLandrixXmlUtf8Array;
  K: TXsltKey;
  Decl: TXsltKeyDecl;
  HasUse, HasBody, Composite: Boolean;
  Collation: TLandrixXmlXPathCollation;
  Scope: TScope;
begin
  M := D.Module;
  E := D.Element;
  Branches := nil;
  V := Trim8(ReqAttr(M, E, 'name'));
  if not IsQName8(V) and (Copy(V, 1, 2) <> 'Q{') then
    Fail(M, E, 'XTSE0020', 'the name of xsl:key is not a QName: "' + LandrixXmlUtf8ToString(V) + '"');
  Name := DeclName(M, E, V);
  if Attr(M, E, 'collation', V) then
    Collation := CheckCollation(Self, M, E, Trim8(V), 'XTSE1210')
  else
    Collation := DefaultCollationOf(M, E);
  { composite="yes": the whole key one value (XSLT 3.0 20.2.1) }
  Composite := YesNoAttr(M, E, 'composite');
  HasUse := Attr(M, E, 'use', V);
  I := M.Tree.FirstChild(E);
  HasBody := False;
  while I >= 0 do
  begin
    if (M.Tree.Kind[I] = xnkElement) or (M.Tree.Kind[I] = xnkText) and
      ((Trim8(M.Tree.ValueUtf8(I)) <> '') or PreservesSpace(M.Tree, I)) then
      HasBody := True;
    I := M.Tree.NextSibling[I];
  end;
  if HasUse and HasBody then
    Fail(M, E, 'XTSE1205', 'xsl:key has use and content');
  if not HasUse and not HasBody then
    Fail(M, E, 'XTSE1205', 'xsl:key needs use or content');
  K := FC.FindKey(Name);
  if K = nil then
  begin
    K := TXsltKey.Create;
    K.Name := Name;
    K.Index := Integer(FC.Keys.Count);
    K.Composite := Composite;
    K.Collation := Collation;
    FC.Keys.AddObject(LandrixXmlUtf8ToKey(Name), K);
  end
  else if K.Collation <> Collation then
    Fail(M, E, 'XTSE1220', 'the declarations of the key ' + LandrixXmlUtf8ToString(Name) +
      ' differ in the collation')
  else if K.Composite <> Composite then
    Fail(M, E, 'XTSE1222', 'the declarations of the key ' + LandrixXmlUtf8ToString(Name) +
      ' differ in composite');
  Decl := TXsltKeyDecl.Create;
  K.Decls.Add(Decl);
  Decl.Backwards := Backwards(M, E);
  if HasUse then
    Decl.Use := Compile(M, E, V, nil)
  else
  begin
    { the sequence constructor with the globals in scope }
    Scope := TScope.Create;
    try
      Scope.NextSlot := FAll.GlobalCount;
      Scope.MaxSlot := FAll.GlobalCount;
      CompileBody(M, E, Scope, Decl.Body, -1);
      Decl.FrameSize := Scope.MaxSlot;
    finally
      Scope.Free;
    end;
  end;
  Branches := SplitPattern(ReqAttr(M, E, 'match'));
  FSingleBranch := Length(Branches) = 1;
  SetLength(Decl.Patterns, Length(Branches));
  SetLength(Decl.Relative, Length(Branches));
  for I := 0 to Integer(Length(Branches)) - 1 do
  begin
    if Branches[I] = '' then
      Fail(M, E, 'XTSE0340', 'an empty pattern');
    Decl.Patterns[I] := PatternBranch(M, E, Branches[I], nil, Decl.Relative[I]);
    if GivesNamespaces(Decl.Patterns[I], Decl.Patterns[I].Root, Decl.CallsKey) then
      Decl.Namespaces := True;
  end;
end;

{ A use-accumulators attribute (xsl:mode, xsl:source-document; XSLT 3.0
  18.2.2) in one form for every spelling: the names (Clark) of the
  accumulators in codepoint order, each followed by #1; #all gives those
  of all accumulators of the package (two xsl:mode declarations that
  name the same accumulators do not conflict, as in Saxon:
  tests/data/xslt mode-accumulators-equivalent). XTSE3300 for a token
  that is no name, a name twice, #all beside a name and a name no
  accumulator of the package has; XTSE0280 for a prefix that is not
  declared. }
function TCompiler.UseAccumulators(M: TModule; E: Integer; const Value: TLandrixXmlUtf8): TLandrixXmlUtf8;
var
  Names: TXsltStringList;
  S, Token, Clark, V: TLandrixXmlUtf8;
  K, I: Integer;
begin
  Result := '';
  S := Collapse8(Value);
  Names := TXsltStringList.Create;
  try
    Names.CaseSensitive := True;
    if S = '#all' then
    begin
      S := '';
      for I := 0 to Integer(FC.Accumulators.Count) - 1 do
        Names.Add(FC.Accumulators[I]);
    end;
    while S <> '' do
    begin
      K := Pos8(' ', S);
      if K > 0 then
      begin
        Token := Copy(S, 1, K - 1);
        S := Copy(S, K + 1, MaxInt);
      end
      else
      begin
        Token := S;
        S := '';
      end;
      if Token = '#all' then
        Fail(M, E, 'XTSE3300', 'use-accumulators: #all stands alone');
      if Copy(Token, 1, 2) = 'Q{' then
      begin
        K := Pos8('}', Token);
        V := Copy(Token, K + 1, MaxInt);
        if FXslt40 and (K > 0) then
          V := WithoutPrefix(Copy(Token, 3, K - 3), V);
        if (K = 0) or not IsNCName8(V) then
          Fail(M, E, 'XTSE3300', 'use-accumulators: not a name: "' + LandrixXmlUtf8ToString(Token) + '"');
        Clark := XsltClarkOf(Copy(Token, 3, K - 3), V);
      end
      else
      begin
        if not IsQName8(Token) then
          Fail(M, E, 'XTSE3300', 'use-accumulators: not a name: "' + LandrixXmlUtf8ToString(Token) + '"');
        Clark := QNameToClark(M, E, Token, False);
      end;
      if Names.IndexOf(LandrixXmlUtf8ToKey(Clark)) >= 0 then
        Fail(M, E, 'XTSE3300', 'use-accumulators names ' + LandrixXmlUtf8ToString(Token) + ' twice');
      if FC.FindAccumulator(Clark) = nil then
        Fail(M, E, 'XTSE3300', 'use-accumulators: the package has no accumulator ' +
          LandrixXmlUtf8ToString(Token));
      Names.Add(LandrixXmlUtf8ToKey(Clark));
    end;
    Names.Sort;
    for I := 0 to Integer(Names.Count) - 1 do
      Result := Result + LandrixXmlKeyToUtf8(Names[I]) + #1;
  finally
    Names.Free;
  end;
end;

{ the accumulators of a use-accumulators value (as UseAccumulators gives
  it) added to List }
procedure TCompiler.AccumulatorsOf(const Names: TLandrixXmlUtf8; List: TList);
var
  S: TLandrixXmlUtf8;
  K: Integer;
  A: TXsltAccumulator;
begin
  S := Names;
  while S <> '' do
  begin
    K := Pos8(#1, S);
    A := FC.FindAccumulator(Copy(S, 1, K - 1));
    if A <> nil then
      List.Add(A);
    S := Copy(S, K + 1, MaxInt);
  end;
end;

{ The xsl:accumulator declarations of the package, before anything
  refers to them (use-accumulators): the one of the highest import
  precedence counts for a name (XSLT 3.0 18.2.8); XTSE3350 for two of
  the same name and precedence unless one of a higher precedence
  replaces both. }
procedure TCompiler.DeclareAccumulators;
var
  I, K: Integer;
  D: TDecl;
  A, Old: TXsltAccumulator;
  V: TLandrixXmlUtf8;
  Dups: TList;
begin
  Dups := TList.Create;
  try
    for I := 0 to Integer(FDecls.Count) - 1 do
    begin
      D := TDecl(FDecls[I]);
      if D.Simplified or not IsXsl(D.Module, D.Element, 'accumulator') then
        Continue;
      V := Trim8(ReqAttr(D.Module, D.Element, 'name'));
      if not IsQName8(V) and (Copy(V, 1, 2) <> 'Q{') then
        Fail(D.Module, D.Element, 'XTSE0020', 'the name of xsl:accumulator is not a QName: "' +
          LandrixXmlUtf8ToString(V) + '"');
      A := TXsltAccumulator.Create;
      FC.AccumulatorList.Add(A);
      FAccumulatorDecls.Add(D);
      FAccumulators.Add(A);
      A.Name := DeclName(D.Module, D.Element, V);
      A.Precedence := D.Precedence;
      K := Integer(FC.Accumulators.IndexOf(LandrixXmlUtf8ToKey(A.Name)));
      if K < 0 then
      begin
        FC.Accumulators.AddObject(LandrixXmlUtf8ToKey(A.Name), A);
        Dups.Add(nil);
      end
      else
      begin
        Old := TXsltAccumulator(FC.Accumulators.Objects[K]);
        if A.Precedence > Old.Precedence then
        begin
          FC.Accumulators.Objects[K] := A;
          Dups[K] := nil;
        end
        else if (A.Precedence = Old.Precedence) and (Dups[K] = nil) then
          Dups[K] := D;
      end;
    end;
    for K := 0 to Integer(Dups.Count) - 1 do
      if Dups[K] <> nil then
        Fail(TDecl(Dups[K]).Module, TDecl(Dups[K]).Element, 'XTSE3350', 'two accumulators named ' +
          LandrixXmlUtf8ToString(LandrixXmlKeyToUtf8(FC.Accumulators[K])) + ' have the same import precedence');
  finally
    Dups.Free;
  end;
  if FC.Accumulators.Count > 0 then
    FAll.HasAccumulators := True;
end;

{ xsl:accumulator (XSLT 3.0 18.2.1): the initial value and the rules
  (xsl:accumulator-rule children only, at least one: XTSE0010). The
  initial value, the patterns and the new values see the global
  variables; a new value also $value, the value so far (not the
  pattern: XPST0008). A rule has select or content (both: XTSE0010);
  phase is start or end (XTSE0020). streamable changes nothing (nothing
  is streamed). }
procedure TCompiler.CompileAccumulator(D: TDecl);
var
  M: TModule;
  E, C, B, I: Integer;
  A: TXsltAccumulator;
  R: TXsltAccumulatorRule;
  V: TLandrixXmlUtf8;
  Scope: TScope;
  Branches: TLandrixXmlUtf8Array;
  HasSelect, HasBody: Boolean;
begin
  M := D.Module;
  E := D.Element;
  Branches := nil;
  A := TXsltAccumulator(FAccumulators[FAccumulatorDecls.IndexOf(D)]);
  YesNoAttr(M, E, 'streamable');
  A.HasAs := ParseType(M, E, nil, A.AsType);
  A.Initial := Compile(M, E, ReqAttr(M, E, 'initial-value'), nil);
  A.ValueSlot := FAll.GlobalCount;
  A.FrameSize := FAll.GlobalCount + 1;
  C := M.Tree.FirstChild(E);
  while C >= 0 do
  begin
    if IsXsl(M, C, 'accumulator-rule') then
    begin
      R := TXsltAccumulatorRule.Create;
      A.Rules.Add(R);
      if Attr(M, C, 'phase', V) then
      begin
        V := Trim8(V);
        if V = 'end' then
          R.Post := True
        else if V <> 'start' then
          Fail(M, C, 'XTSE0020', 'phase is start or end, not "' + LandrixXmlUtf8ToString(V) + '"');
      end;
      if FXslt40 and YesNoAttr(M, C, 'capture') then
      begin
        if not R.Post then
          Fail(M, C, 'XTSE3355', 'capture="yes" needs phase="end"');
        R.Capture := True;
      end;
      if R.Post then
        A.HasPost := True
      else
        A.HasPre := True;
      HasBody := False;
      B := M.Tree.FirstChild(C);
      while B >= 0 do
      begin
        if (M.Tree.Kind[B] = xnkElement) or (M.Tree.Kind[B] = xnkText) and
          ((Trim8(M.Tree.ValueUtf8(B)) <> '') or PreservesSpace(M.Tree, B)) then
          HasBody := True;
        B := M.Tree.NextSibling[B];
      end;
      HasSelect := Attr(M, C, 'select', V);
      if HasSelect and HasBody then
        Fail(M, C, 'XTSE0010', 'xsl:accumulator-rule has select and content');
      Scope := TScope.Create;
      try
        Scope.NextSlot := A.ValueSlot + 1;
        Scope.MaxSlot := A.ValueSlot + 1;
        Scope.Add('value', 'value', A.ValueSlot);
        if HasSelect then
          R.Select := Compile(M, C, V, Scope)
        else if HasBody then
          CompileBody(M, C, Scope, R.Body, -1);
        if Scope.MaxSlot > A.FrameSize then
          A.FrameSize := Scope.MaxSlot;
      finally
        Scope.Free;
      end;
      Branches := SplitPattern(ReqAttr(M, C, 'match'));
      FSingleBranch := Length(Branches) = 1;
      SetLength(R.Patterns, Length(Branches));
      SetLength(R.Relative, Length(Branches));
      for I := 0 to Integer(Length(Branches)) - 1 do
      begin
        if Branches[I] = '' then
          Fail(M, C, 'XTSE0340', 'an empty pattern');
        R.Patterns[I] := PatternBranch(M, C, Branches[I], nil, R.Relative[I]);
      end;
    end
    else if (M.Tree.Kind[C] = xnkElement) or (M.Tree.Kind[C] = xnkText) and
      ((Trim8(M.Tree.ValueUtf8(C)) <> '') or PreservesSpace(M.Tree, C)) then
      Fail(M, E, 'XTSE0010', 'xsl:accumulator has xsl:accumulator-rule children only');
    C := M.Tree.NextSibling[C];
  end;
  if A.Rules.Count = 0 then
    Fail(M, E, 'XTSE0010', 'xsl:accumulator needs an xsl:accumulator-rule');
end;

{ xsl:decimal-format: the name a QName or EQName, the characters one each
  (XTSE0020) }

procedure TCompiler.CompileDecimalFormat(D: TDecl);
var
  M: TModule;
  E, I, J: Integer;
  Name, L, V: TLandrixXmlUtf8;
  F: TXPathDecimalFormat;

  function CharCount(const S: TLandrixXmlUtf8): Integer;
  var
    J: Integer;
  begin
    Result := 0;
    for J := 1 to Length(S) do
      if Ord(S[J]) and $C0 <> $80 then
        Inc(Result);
  end;

begin
  M := D.Module;
  E := D.Element;
  Name := '';
  if Attr(M, E, 'name', V) then
  begin
    Name := DeclName(M, E, V);
  end;
  F := FC.FindDecimalFormat(Name);
  if F = nil then
  begin
    F := TXPathDecimalFormat.Create;
    FC.DecimalFormats.AddObject(LandrixXmlUtf8ToKey(Name), F);
  end;
  for I := E + 1 to E + M.Tree.AttributeCount[E] do
  begin
    if M.Tree.NamespaceUriUtf8(I) <> '' then
      Continue;
    L := M.Tree.LocalNameUtf8(I);
    V := M.Tree.ValueUtf8(I);
    if (L = 'name') or (L = 'infinity') or (L = 'NaN') then
      { strings }
    else if (L = 'xpath-default-namespace') or (L = 'exclude-result-prefixes') or
      (L = 'extension-element-prefixes') or (L = 'use-when') or (L = 'expand-text') or (L = 'version') or
      (L = 'default-mode') or (L = 'default-collation') then
      { standard attributes (CheckStandard): no property }
      Continue
    else if (L = 'decimal-separator') or (L = 'grouping-separator') or (L = 'minus-sign') or (L = 'percent') or
      (L = 'per-mille') or (L = 'zero-digit') or (L = 'digit') or (L = 'pattern-separator') or
      (L = 'exponent-separator') then
    begin
      { XSLT 4.0: SetOption below }
      if not FXslt40 and (CharCount(V) <> 1) then
        Fail(M, E, 'XTSE0020', 'xsl:decimal-format ' + LandrixXmlUtf8ToString(L) + ' must be one character');
    end
    else
    begin
      { forwards compatible: an unknown attribute is ignored }
      if not Forwards(M, E) then
        Fail(M, E, 'XTSE0090', 'xsl:decimal-format has no attribute ' + LandrixXmlUtf8ToString(L));
      Continue;
    end;
    { a property given twice with the same precedence and different values
      (CheckDecimalFormat); a higher precedence wins }
    if L <> 'name' then
    begin
      J := F.PropertyIndex(L);
      if F.Precedences[J] > D.Precedence then
        Continue;
      if F.Precedences[J] < D.Precedence then
        F.Conflicts[J] := nil
      else if F.Values[J] <> V then
        F.Conflicts[J] := D;
      F.Precedences[J] := D.Precedence;
      F.Values[J] := V;
    end;
    if FXslt40 and (L <> 'name') then
    begin
      { a character, for some properties with ":" and what the result has
        instead of it; that the zero digit is one is checked later }
      if not F.SetOption(L, V) and ((L <> 'zero-digit') or (CharCount(V) <> 1)) then
        Fail(M, E, 'XTSE0020', 'xsl:decimal-format ' + LandrixXmlUtf8ToString(L) + ' cannot be "' +
          LandrixXmlUtf8ToString(V) + '"');
    end
    else if L = 'decimal-separator' then
      F.DecimalSeparator := V
    else if L = 'grouping-separator' then
      F.GroupingSeparator := V
    else if L = 'infinity' then
      F.Infinity := V
    else if L = 'minus-sign' then
      F.MinusSign := V
    else if L = 'NaN' then
      F.NaN := V
    else if L = 'percent' then
      F.Percent := V
    else if L = 'per-mille' then
      F.PerMille := V
    else if L = 'zero-digit' then
      F.ZeroDigit := V
    else if L = 'digit' then
      F.Digit := V
    else if L = 'pattern-separator' then
      F.PatternSeparator := V
    else if L = 'exponent-separator' then
      F.ExponentSeparator := V;
  end;
  F.LastDecl := D;
end;

{ The decimal format F named Name when every declaration is known (an
  error may be gone with a declaration of higher import precedence):
  XTSE1290, XTSE1295 and XTSE1300. }
procedure TCompiler.CheckDecimalFormat(F: TXPathDecimalFormat; const Name: TLandrixXmlUtf8);
var
  M: TModule;
  E, I, J: Integer;
  Signs: array[0..6] of TLandrixXmlUtf8;
begin
  if F.LastDecl = nil then
    Exit;
  for J := 0 to 10 do
    if F.Conflicts[J] <> nil then
      Fail(TDecl(F.Conflicts[J]).Module, TDecl(F.Conflicts[J]).Element, 'XTSE1290',
        'two values of one property for the decimal format "' + LandrixXmlUtf8ToString(Name) + '"');
  M := TDecl(F.LastDecl).Module;
  E := TDecl(F.LastDecl).Element;
  F.LastDecl := nil;
  if FXslt40 then
  begin
    if not F.SetOption('zero-digit', F.ZeroDigit) then
      Fail(M, E, 'XTSE1295', 'the zero digit must be a digit of value zero');
    if not F.Distinct then
      Fail(M, E, 'XTSE1300', 'the characters of a decimal format must be distinct');
    Exit;
  end;
  if F.ZeroDigit <> '0' then
  begin
    if (Length(F.ZeroDigit) = 1) or not (F.ZeroDigit[1] in [#$C0..#$FF]) then
      Fail(M, E, 'XTSE1295', 'the zero digit must be a digit of value zero');
    Unsupported(M, E, 'a zero digit other than 0');
  end;
  { the characters that format a number are distinct }
  Signs[0] := F.DecimalSeparator;
  Signs[1] := F.GroupingSeparator;
  Signs[2] := F.Percent;
  Signs[3] := F.PerMille;
  Signs[4] := F.Digit;
  Signs[5] := F.PatternSeparator;
  Signs[6] := F.ExponentSeparator;
  for I := 0 to High(Signs) do
  begin
    if (Length(Signs[I]) = 1) and (Signs[I][1] in ['0'..'9']) then
      Fail(M, E, 'XTSE1300', 'the characters of a decimal format must be distinct');
    for J := I + 1 to High(Signs) do
      if Signs[I] = Signs[J] then
        Fail(M, E, 'XTSE1300', 'the characters of a decimal format must be distinct');
  end;
end;

procedure TCompiler.AddRules(D: TDecl; T: TXsltTemplate; const Match: TLandrixXmlUtf8; const Modes: TLandrixXmlUtf8;
  HasModes: Boolean);
var
  Branches: TLandrixXmlUtf8Array;
  ModeNames: TList;
  I, J, Start: Integer;
  R: TXsltRule;
  B, V, W: TLandrixXmlUtf8;
  Prio: Double;
  HasPrio, All, Over: Boolean;
  Count: Integer;
  Mode: TXsltMode;
  U: TCompiler;
begin
  { a template rule in xsl:override adds rules to a public mode of the
    package its xsl:use-package uses (XSLT 3.0 3.5.4) }
  Over := D.InOverride <> nil;
  U := nil;
  if Over then
    U := TCompiler(FUses[FUseDecls.IndexOf(D.InOverride)]);
  HasPrio := not D.Simplified and Attr(D.Module, D.Element, 'priority', V);
  Prio := 0;
  if HasPrio then
  begin
    { the library's parser, not Val (255 characters on FPC, EOverflow on
      x87): the same value on every compiler }
    if not IsDecimal(Trim8(V)) or not LandrixXmlTryParseDouble(Trim8(V), Prio) then
      Fail(D.Module, D.Element, 'XTSE0530', 'the priority "' + LandrixXmlUtf8ToString(V) + '" is not a number');
  end;
  ModeNames := TList.Create;
  try
    All := False;
    Mode := nil;
    Count := 0;
    W := Modes + ' ';
    Start := 1;
    for I := 1 to Length(W) do
      if W[I] in [#9, #10, #13, ' '] then
      begin
        B := Copy(W, Start, I - Start);
        Start := I + 1;
        if B = '' then
          Continue;
        Inc(Count);
        { XTSE0550: #all alone, no mode twice, no other #token; in
          xsl:override neither #all nor the unnamed mode (XTSE3440) }
        if B = '#all' then
        begin
          if Over then
            Fail(D.Module, D.Element, 'XTSE3440', 'a template rule in xsl:override cannot have mode="#all"');
          All := True;
        end
        { #default: the default mode at the template ([xsl:]default-mode,
          XSLT 3.0); #unnamed (XSLT 3.0) the unnamed mode, in Saxon also
          in 2.0 }
        else if B = '#default' then
        begin
          if Over then
            Mode := OverrideMode(D, U, DefaultModeOf(D.Module, D.Element))
          else
            Mode := ModeRef(D.Module, D.Element, DefaultModeOf(D.Module, D.Element));
        end
        else if B = '#unnamed' then
        begin
          if Over then
            OverrideMode(D, U, '');
          Mode := ModeRef(D.Module, D.Element, '');
        end
        else if (B[1] = '#') or not IsQName8(B) and (Copy(B, 1, 2) <> 'Q{') then
          Fail(D.Module, D.Element, 'XTSE0550', 'the mode ' + LandrixXmlUtf8ToString(B) + ' is not allowed here')
        else if Over then
        begin
          Mode := OverrideMode(D, U, ModeName(D.Module, D.Element, B));
          { with declared-modes="no" a mode a template rule of the package
            names is eligible as initial mode (XSLT 3.0 2.3.3), also one
            of a rule in xsl:override }
          if not FDeclaredModes then
            FC.InitialModes.AddObject(LandrixXmlUtf8ToKey(Mode.Name), Mode);
        end
        else
        begin
          Mode := ModeRef(D.Module, D.Element, ModeName(D.Module, D.Element, B));
          FRuleModes.Add(LandrixXmlUtf8ToKey(Mode.Name));
        end;
        if B <> '#all' then
        begin
          if ModeNames.IndexOf(Mode) >= 0 then
            Fail(D.Module, D.Element, 'XTSE0550', 'the mode ' + LandrixXmlUtf8ToString(B) + ' is listed twice');
          ModeNames.Add(Mode);
        end;
      end;
    if All and (Count > 1) then
      Fail(D.Module, D.Element, 'XTSE0550', 'mode="#all" cannot be combined with other modes');
    if HasModes and (Count = 0) then
      Fail(D.Module, D.Element, 'XTSE0550', 'an empty mode attribute');
    { the default mode (that of a simplified stylesheet's literal result
      element too, the mode it starts in) }
    if Count = 0 then
    begin
      if Over then
        ModeNames.Add(OverrideMode(D, U, DefaultModeOf(D.Module, D.Element)))
      else
        ModeNames.Add(ModeRef(D.Module, D.Element, DefaultModeOf(D.Module, D.Element)));
    end;
    { a template rule outside xsl:override in a mode accepted from a used
      package declares a mode of that name in the package (XTSE3050) }
    if not Over then
      for J := 0 to Integer(ModeNames.Count) - 1 do
        if IsAcceptedMode(TXsltMode(ModeNames[J])) then
          Fail(D.Module, D.Element, 'XTSE3050', 'the mode ' + LandrixXmlUtf8ToString(TXsltMode(ModeNames[J]).Name) +
            ' is accepted from a used package; template rules for it belong in xsl:override');
    { XSLT 4.0 6.8.5: the rules of an enclosing mode are in its xsl:mode }
    if (D.InMode = nil) and not Over and (FEnclosingModes.Count > 0) then
      for J := 0 to Integer(ModeNames.Count) - 1 do
        if FEnclosingModes.IndexOf(LandrixXmlUtf8ToKey(TXsltMode(ModeNames[J]).Name)) >= 0 then
          Fail(D.Module, D.Element, 'XTSE4020', 'the mode ' +
            LandrixXmlUtf8ToString(TXsltMode(ModeNames[J]).Name) + ' has its template rules in its xsl:mode');
    Branches := SplitPattern(Match);
    FSingleBranch := Length(Branches) = 1;
    { XSLT 4.0 6.4: a union is one rule, with the lowest priority of its
      branches (and xsl:next-match passes over its other branches) }
    if FXslt40 and not HasPrio then
      Prio := PatternPriority40(Match, '', XPathDefaultNamespace(D.Module, D.Element) = '##any');
    for I := 0 to Integer(Length(Branches)) - 1 do
    begin
      B := Branches[I];
      if B = '' then
        Fail(D.Module, D.Element, 'XTSE0340', 'an empty pattern');
      R := TXsltRule.Create;
      FAll.Rules.Add(R);
      R.Template := T;
      R.Precedence := D.Precedence;
      R.Order := D.Order;
      R.Layer := -FDepth;
      R.OneRule := HasPrio or FXslt40;
      if R.OneRule then
        R.Priority := Prio
      else
        R.Priority := DefaultPriority(B, False, False);
      R.Pattern := PatternBranch(D.Module, D.Element, B, nil, R.Relative);
      if not HasPrio and (R.Pattern.HostObject <> nil) then
        R.Priority := TXsltItemPattern(R.Pattern.HostObject).Priority;
      if All then
        FAllModeTemplates.Add(R)
      else
        for J := 0 to Integer(ModeNames.Count) - 1 do
        begin
          AddRuleToMode(TXsltMode(ModeNames[J]), R);
          { a mode of a used package (the others: CompileModes) }
          if Over then
            CheckModeType(TXsltMode(ModeNames[J]), R);
        end;
    end;
  finally
    ModeNames.Free;
  end;
end;

{ The xsl:function declarations: for each name and arity the one with the
  highest import precedence (XTSE0770 for two with the same). Their
  bodies are compiled after the globals and templates (CompileFunction),
  their names are known to every expression before. }
procedure TCompiler.CollectFunctions;
var
  I, K, C, Arity: Integer;
  D: TDecl;
  M: TModule;
  T: TXsltTemplate;
  Name, Uri, Key, V: TLandrixXmlUtf8;
  Keys: TXsltStringList;
  DupTemplates, DupDecls: TList;
begin
  Keys := TXsltStringList.Create;
  DupTemplates := TList.Create;
  DupDecls := TList.Create;
  try
    Keys.CaseSensitive := True;
    if FXslt40 then
      EclipseFunctions;
    for I := 0 to Integer(FDecls.Count) - 1 do
    begin
      D := TDecl(FDecls[I]);
      M := D.Module;
      if D.Eclipsed or not IsXsl(M, D.Element, 'function') then
        Continue;
      Name := QNameToClark(M, D.Element, Trim8(ReqAttr(M, D.Element, 'name')), False);
      Uri := '';
      if Copy(Name, 1, 1) = '{' then
        Uri := Copy(Name, 2, Pos8('}', Name) - 2);
      { XSLT 4.0: a private one needs none }
      if (Uri = '') and not (FXslt40 and (not Attr(M, D.Element, 'visibility', V) or (Trim8(V) = 'private'))) then
        Fail(M, D.Element, 'XTSE0740', 'a stylesheet function needs a name in a namespace');
      if ReservedNamespace(Uri) then
        Fail(M, D.Element, 'XTSE0080', 'a stylesheet function in a reserved namespace');
      Arity := FunctionArity(M, D.Element);
      Key := Name + '#' + LandrixXmlStringToUtf8(IntToStr(Arity));
      K := Keys.IndexOf(LandrixXmlUtf8ToKey(Key));
      if K >= 0 then
      begin
        T := TXsltTemplate(Keys.Objects[K]);
        { two with the same precedence: an error unless a higher one
          replaces both (checked at the end) }
        if T.Precedence = D.Precedence then
        begin
          DupTemplates.Add(T);
          DupDecls.Add(D);
          Continue;
        end;
        if T.Precedence > D.Precedence then
          Continue;
        { a higher precedence: this declaration instead }
        K := Integer(FUserFunctions.IndexOf(T));
        FFunctionDecls[K] := D;
        T.Precedence := D.Precedence;
        T.Module := M.Uri;
        T.Line := M.LineOf(D.Element);
        T.Column := M.ColumnOf(D.Element);
        Continue;
      end;
      T := TXsltTemplate.Create;
      AddTemplate(T);
      T.Name := Name;
      T.Module := M.Uri;
      T.Line := M.LineOf(D.Element);
      T.Column := M.ColumnOf(D.Element);
      T.Precedence := D.Precedence;
      { the parameters, to count them (CompileFunction compiles them) }
      for C := 1 to Arity do
        T.Params.Add(nil);
      T.FunctionIndex := Integer(FAll.UserFunctions.Add(T));
      FUserFunctions.Add(T);
      FFunctionDecls.Add(D);
      if FXslt40 then
        AddFunctionForms(T, M, D.Element);
      Keys.AddObject(LandrixXmlUtf8ToKey(Key), T);
    end;
    for I := 0 to Integer(DupTemplates.Count) - 1 do
      if TXsltTemplate(DupTemplates[I]).Precedence = TDecl(DupDecls[I]).Precedence then
        Fail(TDecl(DupDecls[I]).Module, TDecl(DupDecls[I]).Element, 'XTSE0770', 'two functions ' +
          LandrixXmlUtf8ToString(TXsltTemplate(DupTemplates[I]).Name) + ' with the same arity and precedence');
  finally
    DupDecls.Free;
    DupTemplates.Free;
    Keys.Free;
  end;
end;

{ whether the parameter E of an xsl:function is optional (XSLT 4.0
  10.3.1) }
function TCompiler.OptionalParam(M: TModule; E: Integer): Boolean;
var
  V: TLandrixXmlUtf8;
begin
  Result := FXslt40 and Attr(M, E, 'required', V) and not YesNoAttr(M, E, 'required');
end;

{ the smallest number of arguments the xsl:function E takes }
function TCompiler.MinimumArity(M: TModule; E: Integer): Integer;
var
  C: Integer;
begin
  Result := FunctionArity(M, E);
  C := M.Tree.FirstChild(E);
  while C >= 0 do
  begin
    if IsXsl(M, C, 'param') and OptionalParam(M, C) then
      Dec(Result);
    C := M.Tree.NextSibling[C];
  end;
end;

{ XSLT 4.0 10.3.4.1: marks each xsl:function whose arity range is within
  that of one of its name with a higher import precedence as eclipsed.
  XTSE0770 for overlapping ranges with the same precedence (unless both
  are eclipsed), XTSE0769 if the one with the higher precedence, not
  eclipsed itself, takes a part of the range only. }
procedure TCompiler.EclipseFunctions;
type
  TRange = record
    Decl: TDecl;
    Name: TLandrixXmlUtf8;
    Min: Integer;
    Max: Integer;
  end;
var
  Ranges: array of TRange;
  I, J, N: Integer;
  D: TDecl;

  function Within(const A, B: TRange): Boolean;
  begin
    Result := (A.Min >= B.Min) and (A.Max <= B.Max);
  end;

begin
  Ranges := nil;
  N := 0;
  for I := 0 to Integer(FDecls.Count) - 1 do
  begin
    D := TDecl(FDecls[I]);
    if not IsXsl(D.Module, D.Element, 'function') then
      Continue;
    if N = Length(Ranges) then
      SetLength(Ranges, 2 * N + 16);
    Ranges[N].Decl := D;
    Ranges[N].Name := QNameToClark(D.Module, D.Element, Trim8(ReqAttr(D.Module, D.Element, 'name')), False);
    Ranges[N].Max := FunctionArity(D.Module, D.Element);
    Ranges[N].Min := MinimumArity(D.Module, D.Element);
    Inc(N);
  end;
  for I := 0 to N - 1 do
    for J := 0 to N - 1 do
      if (Ranges[J].Name = Ranges[I].Name) and (Ranges[J].Decl.Precedence > Ranges[I].Decl.Precedence) and
        Within(Ranges[I], Ranges[J]) then
        Ranges[I].Decl.Eclipsed := True;
  for I := 0 to N - 1 do
    for J := 0 to N - 1 do
      if (I <> J) and (Ranges[J].Name = Ranges[I].Name) and (Ranges[J].Min <= Ranges[I].Max) and
        (Ranges[I].Min <= Ranges[J].Max) then
      begin
        D := Ranges[J].Decl;
        if (J > I) and (D.Precedence = Ranges[I].Decl.Precedence) and
          not (D.Eclipsed and Ranges[I].Decl.Eclipsed) then
          Fail(D.Module, D.Element, 'XTSE0770', 'two functions ' + LandrixXmlUtf8ToString(Ranges[J].Name) +
            ' with overlapping numbers of arguments and the same precedence');
        if (D.Precedence > Ranges[I].Decl.Precedence) and not D.Eclipsed and not Within(Ranges[I], Ranges[J]) then
          Fail(D.Module, D.Element, 'XTSE0769', 'the function ' + LandrixXmlUtf8ToString(Ranges[J].Name) +
            ' replaces one of a lower import precedence for a part of its numbers of arguments only');
      end;
end;

{ The names of the parameters of the function T, and its forms: one for
  each number of arguments that leaves out optional parameters at the
  end, one for the default of each optional parameter (see
  TXsltTemplate.MainFunction) }
procedure TCompiler.AddFunctionForms(T: TXsltTemplate; M: TModule; E: Integer);
var
  Params: array of Integer;
  C, I, Last: Integer;
  V: TLandrixXmlUtf8;

  function AddForm(Arity, Default: Integer): Integer;
  var
    F: TXsltTemplate;
    J: Integer;
    V: TLandrixXmlUtf8;
  begin
    F := TXsltTemplate.Create;
    AddTemplate(F);
    F.Name := T.Name;
    F.Module := T.Module;
    F.Line := T.Line;
    F.Column := T.Column;
    F.Precedence := T.Precedence;
    F.MainFunction := T;
    F.FormArity := Arity;
    F.DefaultParam := Default;
    for J := 0 to Integer(Length(Params)) - 1 do
      if (J = Default) or (Default < 0) and (J >= Arity) then
        if Attr(M, Params[J], 'select', V) or HasContent(M, Params[J]) then
          F.FormFocus := True;
    F.FunctionIndex := Integer(FAll.UserFunctions.Add(F));
    Result := F.FunctionIndex;
  end;

begin
  Params := nil;
  SetLength(Params, T.Params.Count);
  SetLength(T.ParamNames, T.Params.Count);
  SetLength(T.ParamDefaults, T.Params.Count);
  Last := 0;
  I := 0;
  C := M.Tree.FirstChild(E);
  while (C >= 0) and (I < Length(Params)) do
  begin
    if IsXsl(M, C, 'param') then
    begin
      Params[I] := C;
      Inc(I);
      if not OptionalParam(M, C) then
      begin
        if Attr(M, C, 'select', V) or HasContent(M, C) then
          Fail(M, C, 'XTSE0760', 'a required parameter of a function has no default value');
        Last := I;
      end;
    end;
    C := M.Tree.NextSibling[C];
  end;
  for I := 0 to Integer(Length(Params)) - 1 do
  begin
    T.ParamNames[I] := QNameToClark(M, Params[I], Trim8(ReqAttr(M, Params[I], 'name')), False);
    T.ParamDefaults[I] := -1;
    if OptionalParam(M, Params[I]) then
      T.ParamDefaults[I] := AddForm(0, I);
  end;
  for I := Last to Integer(Length(Params)) - 1 do
    AddForm(I, -1);
end;

{ the public function T, named Clark in this package, as a possible
  initial function, with each number of arguments it takes }
procedure TCompiler.AddInitialFunction(const Clark: TLandrixXmlUtf8; T: TXsltTemplate);
var
  I: Integer;
  F: TXsltTemplate;
begin
  FC.InitialFunctions.AddObject(LandrixXmlUtf8ToKey(Clark + '#' +
    LandrixXmlStringToUtf8(IntToStr(Integer(T.Params.Count)))), T);
  for I := 0 to Integer(FAll.UserFunctions.Count) - 1 do
  begin
    F := TXsltTemplate(FAll.UserFunctions[I]);
    if (F.MainFunction = T) and (F.DefaultParam < 0) then
      FC.InitialFunctions.AddObject(LandrixXmlUtf8ToKey(Clark + '#' +
        LandrixXmlStringToUtf8(IntToStr(F.FormArity))), F);
  end;
end;

{ The parameters and body of a stylesheet function (no focus inside; a
  parameter has neither select nor content: XTSE0760; in XSLT 4.0 an
  optional one may, evaluated with the focus of the caller and without the
  other parameters in scope). }
procedure TCompiler.CompileFunction(T: TXsltTemplate; D: TDecl);
var
  M: TModule;
  E, C, I: Integer;
  V: TLandrixXmlUtf8;
  Scope, ParamScope: TScope;
  P: TXsltInstr;
  Optional: Boolean;
begin
  M := D.Module;
  E := D.Element;
  T.Params.Clear;
  { XSLT 3.0 10.3: override is the old name; both must agree }
  if Attr(M, E, 'override', V) and Attr(M, E, 'override-extension-function', V) and
    (YesNoAttr(M, E, 'override') <> YesNoAttr(M, E, 'override-extension-function')) then
    Fail(M, E, 'XTSE0020', 'override and override-extension-function differ');
  if Attr(M, E, 'override', V) then
    YesNoAttr(M, E, 'override');
  if Attr(M, E, 'override-extension-function', V) then
    YesNoAttr(M, E, 'override-extension-function');
  T.Cache := YesNoAttr(M, E, 'cache');
  { new-each-time: yes, no or maybe; "no" (deterministic) as cache="yes" }
  if Attr(M, E, 'new-each-time', V) then
  begin
    V := Trim8(V);
    if (V = 'no') or (V = 'false') or (V = '0') then
      T.Cache := True
    else if (V <> 'yes') and (V <> 'true') and (V <> '1') and (V <> 'maybe') then
      Fail(M, E, 'XTSE0020', 'new-each-time="' + LandrixXmlUtf8ToString(V) + '" is neither yes, no nor maybe');
  end;
  Scope := TScope.Create;
  try
    Scope.NextSlot := FAll.GlobalCount;
    Scope.MaxSlot := FAll.GlobalCount;
    T.HasAs := ParseType(M, E, Scope, T.AsType);
    C := M.Tree.FirstChild(E);
    while C >= 0 do
    begin
      if IsXsl(M, C, 'param') then
      begin
        { XSLT 3.0 10.3: required="yes" is allowed }
        Optional := OptionalParam(M, C);
        if not Optional and Attr(M, C, 'required', V) and not YesNoAttr(M, C, 'required') then
          Fail(M, C, 'XTSE0020', 'the parameters of a function are required');
        if Optional then
        begin
          ParamScope := TScope.Create;
          try
            ParamScope.NextSlot := FAll.GlobalCount;
            ParamScope.MaxSlot := FAll.GlobalCount;
            P := CompileVariable(M, C, ParamScope, True);
            if ParamScope.MaxSlot > T.DefaultFrameSize then
              T.DefaultFrameSize := ParamScope.MaxSlot;
          finally
            ParamScope.Free;
          end;
          P.Slot := Scope.NextSlot;
          Inc(Scope.NextSlot);
          if Scope.NextSlot > Scope.MaxSlot then
            Scope.MaxSlot := Scope.NextSlot;
          Scope.Add(Trim8(ReqAttr(M, C, 'name')), P.VarName, P.Slot);
        end
        else
          P := CompileVariable(M, C, Scope, True);
        { tunnel="no" is accepted, as Saxon does }
        if P.Tunnel then
        begin
          P.Free;
          Fail(M, C, 'XTSE0020', 'a parameter of a function cannot be a tunnel parameter');
        end;
        if not Optional and ((P.Select <> nil) or (P.Body.Count > 0)) then
        begin
          P.Free;
          Fail(M, C, 'XTSE0760', 'a parameter of a function has no default value');
        end;
        for I := 0 to Integer(T.Params.Count) - 1 do
          if TXsltInstr(T.Params[I]).VarName = P.VarName then
          begin
            P.Free;
            Fail(M, C, 'XTSE0580', 'two parameters of a function have the same name');
          end;
        T.Params.Add(P);
      end
      else if (M.Tree.Kind[C] = xnkElement) or
        ((M.Tree.Kind[C] = xnkText) and ((Trim8(M.Tree.ValueUtf8(C)) <> '') or PreservesSpace(M.Tree, C))) then
        Break;
      C := M.Tree.NextSibling[C];
    end;
    if C >= 0 then
      CompileBody(M, E, Scope, T.Body, C);
    MakeAbsent(M, E, T.Body);
    T.FrameSize := Scope.MaxSlot;
  finally
    Scope.Free;
  end;
end;

{ The use attribute of xsl:context-item or xsl:global-context-item E
  (ContextOptional if absent; XTSE0020 for another value); E must be
  empty (XTSE0260). }
function TCompiler.ContextUseOf(M: TModule; E: Integer): Integer;
var
  V: TLandrixXmlUtf8;
begin
  if HasContent(M, E) then
    Fail(M, E, 'XTSE0260', DisplayName(M, E) + ' must be empty');
  Result := ContextOptional;
  if not Attr(M, E, 'use', V) then
    Exit;
  V := Trim8(V);
  if V = 'required' then
    Result := ContextRequired
  else if V = 'absent' then
    Result := ContextAbsent
  else if V <> 'optional' then
    Fail(M, E, 'XTSE0020', DisplayName(M, E) + ' use is required, optional or absent, not "' +
      LandrixXmlUtf8ToString(V) + '"');
end;

{ xsl:context-item E of the template T (XSLT 3.0 10.1.1): its use and
  the test of its as attribute, an item type (XTSE0020 for an occurrence
  indicator or empty-sequence(); XTSE3088 with use="absent"). The test is
  "instance of": the context item is not converted. }
procedure TCompiler.CompileContextItem(M: TModule; E: Integer; Scope: TScope; T: TXsltTemplate);
var
  V: TLandrixXmlUtf8;
  Ty: TLandrixXmlXPathSequenceType;
begin
  T.ContextUse := ContextUseOf(M, E);
  T.ContextLine := M.LineOf(E);
  T.ContextColumn := M.ColumnOf(E);
  if not Attr(M, E, 'as', V) then
    Exit;
  if T.ContextUse = ContextAbsent then
    Fail(M, E, 'XTSE3088', 'xsl:context-item with use="absent" has no as attribute');
  ParseTypeText(M, E, V, Scope, Ty);
  if (Ty.Occurrence <> xocOne) or (Ty.Kind = xtkEmpty) then
    Fail(M, E, 'XTSE0020', 'the as attribute of xsl:context-item is an item type, not "' +
      LandrixXmlUtf8ToString(Trim8(V)) + '"');
  T.ContextTest := Compile(M, E, '. instance of ' + V, Scope);
end;

{ xsl:global-context-item (XSLT 3.0 3.5.6): one per module, the same
  use and as in every module (XTSE3087; as compared as written without
  white space, item() when absent); XTSE3089 for as with use="absent". }
procedure TCompiler.CompileGlobalContextItem(D: TDecl);
var
  M: TModule;
  E, Use: Integer;
  V, Other: TLandrixXmlUtf8;
  HasAs: Boolean;

  { the value without white space }
  function NoSpace(const S: TLandrixXmlUtf8): TLandrixXmlUtf8;
  var
    I, J: Integer;
  begin
    Result := S;
    J := 0;
    for I := 1 to Length(S) do
      if not (S[I] in [#9, #10, #13, ' ']) then
      begin
        Inc(J);
        Result[J] := S[I];
      end;
    SetLength(Result, J);
  end;

begin
  M := D.Module;
  E := D.Element;
  Use := ContextUseOf(M, E);
  HasAs := Attr(M, E, 'as', V);
  V := Trim8(V);
  if not HasAs then
    V := 'item()';
  if HasAs and (Use = ContextAbsent) then
    Fail(M, E, 'XTSE3089', 'xsl:global-context-item with use="absent" has no as attribute');
  if FGlobalContextModules.IndexOf(M) >= 0 then
    Fail(M, E, 'XTSE3087', 'a stylesheet module has one xsl:global-context-item only');
  FGlobalContextModules.Add(M);
  if FGlobalContextDecl <> nil then
  begin
    if not Attr(FGlobalContextDecl.Module, FGlobalContextDecl.Element, 'as', Other) then
      Other := 'item()';
    if (Use <> FC.GlobalContextUse) or (NoSpace(V) <> NoSpace(Other)) then
      Fail(M, E, 'XTSE3087', 'the xsl:global-context-item declarations of the stylesheet differ');
    Exit;
  end;
  { in a library package it is ignored unless it says use="required"
    (XSLT 3.0 3.5.6) }
  if (FPart <> nil) and (Use = ContextRequired) then
    Fail(M, E, 'XTTE0590', 'xsl:global-context-item of a library package says use="required"');
  FGlobalContextDecl := D;
  FC.GlobalContextUse := Use;
  FC.GlobalContextModule := M.Uri;
  FC.GlobalContextLine := M.LineOf(E);
  FC.GlobalContextColumn := M.ColumnOf(E);
  if HasAs then
  begin
    ParseTypeText(M, E, V, nil, FC.GlobalContextType);
    if (FC.GlobalContextType.Occurrence <> xocOne) or (FC.GlobalContextType.Kind = xtkEmpty) then
      Fail(M, E, 'XTSE0020', 'the as attribute of xsl:global-context-item is an item type, not "' +
        LandrixXmlUtf8ToString(V) + '"');
    FC.GlobalContextHasAs := True;
  end;
end;

{ xsl:fork (XSLT 3.0 16.1), evaluated without streaming: its
  instructions in order (an xskSequence with the body). The content:
  xsl:fallback (ignored) and either xsl:sequence elements or one
  xsl:for-each-group (XTSE0010 for anything else); white space is
  ignored whatever xml:space says (XSLT 3.0 4.3; Saxon rejects it under
  xml:space="preserve". Saxon difference: fork-whitespace). }
procedure TCompiler.CompileFork(M: TModule; E: Integer; Scope: TScope; Instr: TXsltInstr);
var
  C: Integer;
  Sequences, Groups: Integer;
  I: TXsltInstr;
begin
  Sequences := 0;
  Groups := 0;
  C := M.Tree.FirstChild(E);
  while C >= 0 do
  begin
    if M.Tree.Kind[C] = xnkText then
    begin
      if Trim8(M.Tree.ValueUtf8(C)) <> '' then
        Fail(M, E, 'XTSE0010', 'xsl:fork has no text content');
    end
    else if M.Tree.Kind[C] = xnkElement then
    begin
      if IsXsl(M, C, 'fallback') then
        { an XSLT 3.0 processor ignores it }
      else if IsXsl(M, C, 'sequence') or IsXsl(M, C, 'for-each-group') then
      begin
        if IsXsl(M, C, 'sequence') then
          Inc(Sequences)
        else
          Inc(Groups);
        if (Groups > 1) or (Groups > 0) and (Sequences > 0) then
          Fail(M, C, 'XTSE0010', 'xsl:fork holds xsl:sequence elements or one xsl:for-each-group');
        I := CompileInstr(M, C, Scope);
        if I <> nil then
          Instr.Body.Add(I);
      end
      else
        Fail(M, C, 'XTSE0010', DisplayName(M, C) + ' is not allowed in xsl:fork');
    end;
    C := M.Tree.NextSibling[C];
  end;
end;

procedure TCompiler.CompileTemplate(D: TDecl);
var
  T: TXsltTemplate;
  M: TModule;
  E, C, I: Integer;
  V, Match, Modes: TLandrixXmlUtf8;
  Scope: TScope;
  P: TXsltInstr;
  HasMatch, HasModes, Seen: Boolean;
begin
  M := D.Module;
  E := D.Element;
  T := TXsltTemplate.Create;
  AddTemplate(T);
  T.Module := M.Uri;
  T.Line := M.LineOf(E);
  T.Column := M.ColumnOf(E);
  T.Precedence := D.Precedence;
  if Attr(M, E, 'name', V) then
    T.Name := DeclName(M, E, V);

  Match := '';
  HasMatch := Attr(M, E, 'match', Match);
  if not HasMatch and (T.Name = '') then
    Fail(M, E, 'XTSE0500', 'xsl:template needs a match or name attribute');
  if HasMatch and (Trim8(Match) = '') then
    Fail(M, E, 'XTSE0340', 'an empty pattern');
  Modes := '';
  HasModes := Attr(M, E, 'mode', Modes);
  if HasModes and not HasMatch then
    Fail(M, E, 'XTSE0500', 'xsl:template with a mode needs a match attribute');
  if not HasMatch and Attr(M, E, 'priority', V) then
    Fail(M, E, 'XTSE0500', 'xsl:template with a priority needs a match attribute');
  if (T.Name = '') and Attr(M, E, 'visibility', V) then
    Fail(M, E, 'XTSE0500', 'xsl:template with a visibility needs a name attribute');
  Scope := TScope.Create;
  FOverrideRule := (D.InOverride <> nil) and HasMatch;
  try
    Scope.NextSlot := FAll.GlobalCount;
    Scope.MaxSlot := FAll.GlobalCount;
    T.HasAs := ParseType(M, E, Scope, T.AsType);
    { xsl:context-item (first), the parameters, then the body after them }
    C := M.Tree.FirstChild(E);
    Seen := False;
    while C >= 0 do
    begin
      if IsXsl(M, C, 'context-item') then
      begin
        if Seen then
          Fail(M, C, 'XTSE0010', 'xsl:context-item must be the first child of xsl:template');
        CompileContextItem(M, C, Scope, T);
        { a template rule without a name: required only }
        if (T.Name = '') and (T.ContextUse <> ContextRequired) then
          Fail(M, C, 'XTSE0020', 'xsl:context-item of a template without a name has use="required" only');
        Seen := True;
      end
      else if IsXsl(M, C, 'param') then
      begin
        Seen := True;
        P := CompileVariable(M, C, Scope, True);
        for I := 0 to Integer(T.Params.Count) - 1 do
          if TXsltInstr(T.Params[I]).VarName = P.VarName then
          begin
            P.Free;
            Fail(M, C, 'XTSE0580', 'two parameters of a template have the same name');
          end;
        T.Params.Add(P);
      end
      else if (M.Tree.Kind[C] = xnkElement) or
        ((M.Tree.Kind[C] = xnkText) and ((Trim8(M.Tree.ValueUtf8(C)) <> '') or PreservesSpace(M.Tree, C))) then
        Break;
      C := M.Tree.NextSibling[C];
    end;
    if C >= 0 then
      CompileBody(M, E, Scope, T.Body, C);
    if T.Name <> '' then
      MakeAbsent(M, E, T.Body);
    T.FrameSize := Scope.MaxSlot;
  finally
    FOverrideRule := False;
    Scope.Free;
  end;
  if HasMatch then
    AddRules(D, T, Match, Modes, HasModes);
  if T.Name <> '' then
  begin
    if FC.NamedTemplates.Find(LandrixXmlUtf8ToKey(T.Name), I) then
    begin
      if TXsltTemplate(FC.NamedTemplates.Objects[I]).Precedence = T.Precedence then
      begin
        FDupTemplates.Add(T);
        FDupTemplateDecls.Add(D);
      end;
      if TXsltTemplate(FC.NamedTemplates.Objects[I]).Precedence < T.Precedence then
        FC.NamedTemplates.Objects[I] := T;
    end
    else
      FC.NamedTemplates.AddObject(LandrixXmlUtf8ToKey(T.Name), T);
  end;
end;

{ S is an EQName: Q, a URI in braces without a brace in it, an NCName
  (Prefixed: in XSLT 4.0 also a QName with a prefix) }
function IsEQName8(const S: TLandrixXmlUtf8; Prefixed: Boolean): Boolean;
var
  K: Integer;
  Local: TLandrixXmlUtf8;
begin
  K := Pos8('}', S);
  Local := Copy(S, K + 1, MaxInt);
  if Prefixed and (K > 0) then
    Local := WithoutPrefix(Copy(S, 3, K - 3), Local);
  Result := (Copy(S, 1, 2) = 'Q{') and (K > 0) and (Pos8('{', Copy(S, 3, K - 3)) = 0) and
    IsNCName8(Local);
end;

{ whether S is a QName (prefix:local or local) }
function IsQName8(const S: TLandrixXmlUtf8): Boolean;
var
  K: Integer;
begin
  K := Pos8(':', S);
  if K = 0 then
    Result := IsNCName8(S)
  else
    Result := IsNCName8(Copy(S, 1, K - 1)) and IsNCName8(Copy(S, K + 1, Length(S) - K));
end;

{ use-attribute-sets: the names (QNames separated by white space, no
  default namespace) as an xskUseAttributeSets, resolved by Finish; nil
  for an empty list (a name that is no QName: XTSE0710, as in Saxon) }
function TCompiler.UseAttributeSets(M: TModule; E: Integer; const Names: TLandrixXmlUtf8): TXsltInstr;
var
  I, J, N: Integer;
  S: TLandrixXmlUtf8;
begin
  Result := nil;
  S := Names;
  I := 1;
  N := 0;
  while I <= Length(S) do
  begin
    while (I <= Length(S)) and (S[I] in [' ', #9, #10, #13]) do
      Inc(I);
    if I > Length(S) then
      Break;
    J := I;
    while (J <= Length(S)) and not (S[J] in [' ', #9, #10, #13]) do
      Inc(J);
    if Result = nil then
      Result := NewInstr(xskUseAttributeSets, M, E);
    SetLength(Result.SetNames, N + 1);
    try
      if not IsQName8(Copy(S, I, J - I)) and not IsEQName8(Copy(S, I, J - I), FXslt40) then
        Fail(M, E, 'XTSE0710', 'not a QName in use-attribute-sets: "' + LandrixXmlUtf8ToString(Copy(S, I, J - I)) + '"');
      Result.SetNames[N] := QNameToClark(M, E, Copy(S, I, J - I), False);
      if Result.SetNames[N] = XsltClarkOf(XsltNamespace, 'original') then
        OriginalRef(M, E, 'A', Result.SetNames[N]);
    except
      Result.Free;
      raise;
    end;
    Inc(N);
    I := J;
  end;
end;

{ xsl:attribute-set: a TXsltTemplate of its own (Body: the attribute sets
  it uses, then its xsl:attribute instructions), added to the declarations
  of its name in order of import precedence, then declaration order }
procedure TCompiler.CompileAttributeSet(D: TDecl);
var
  T: TXsltTemplate;
  M: TModule;
  E, C, P, K: Integer;
  V, A: TLandrixXmlUtf8;
  Scope: TScope;
  I: TXsltInstr;
  L: TList;
begin
  M := D.Module;
  E := D.Element;
  for K := E + 1 to E + M.Tree.AttributeCount[E] do
  begin
    if M.Tree.NamespaceUriUtf8(K) <> '' then
      Continue;
    A := M.Tree.LocalNameUtf8(K);
    { the standard attributes (CheckStandard) and those of XSLT 3.0 }
    if not ((A = 'name') or (A = 'use-attribute-sets') or (A = 'visibility') or (A = 'streamable') or
      (A = 'version') or (A = 'exclude-result-prefixes') or (A = 'extension-element-prefixes') or
      (A = 'xpath-default-namespace') or (A = 'default-collation') or (A = 'use-when') or
      (A = 'expand-text') or (A = 'default-mode') or (A = 'default-validation') or
      (A = 'input-type-annotations')) and not Forwards(M, E) then
      Fail(M, E, 'XTSE0090', 'xsl:attribute-set has no attribute ' + LandrixXmlUtf8ToString(A));
  end;
  V := Trim8(ReqAttr(M, E, 'name'));
  if not IsQName8(V) and (Copy(V, 1, 2) <> 'Q{') then
    Fail(M, E, 'XTSE0020', 'the name of xsl:attribute-set is not a QName: "' + LandrixXmlUtf8ToString(V) + '"');
  T := TXsltTemplate.Create;
  AddTemplate(T);
  T.Name := DeclName(M, E, V);
  T.Module := M.Uri;
  T.Line := M.LineOf(E);
  T.Column := M.ColumnOf(E);
  T.Precedence := D.Precedence;
  if Attr(M, E, 'use-attribute-sets', V) then
  begin
    I := UseAttributeSets(M, E, V);
    if I <> nil then
      T.Body.Add(I);
  end;
  Scope := TScope.Create;
  try
    Scope.NextSlot := FAll.GlobalCount;
    Scope.MaxSlot := FAll.GlobalCount;
    C := M.Tree.FirstChild(E);
    while C >= 0 do
    begin
      if M.Tree.Kind[C] = xnkElement then
      begin
        if not IsXsl(M, C, 'attribute') then
          Fail(M, C, 'XTSE0010', 'xsl:attribute-set contains xsl:attribute only');
        I := CompileInstr(M, C, Scope);
        if I <> nil then
          T.Body.Add(I);
      end
      else if (M.Tree.Kind[C] = xnkText) and (Trim8(M.Tree.ValueUtf8(C)) <> '') then
        Fail(M, E, 'XTSE0010', 'text in xsl:attribute-set');
      C := M.Tree.NextSibling[C];
    end;
    MakeAbsent(M, E, T.Body);
    T.FrameSize := Scope.MaxSlot;
  finally
    Scope.Free;
  end;
  if not FC.AttributeSets.Find(LandrixXmlUtf8ToKey(T.Name), P) then
    P := FC.AttributeSets.AddObject(LandrixXmlUtf8ToKey(T.Name), TList.Create);
  L := TList(FC.AttributeSets.Objects[P]);
  K := Integer(L.Count);
  while (K > 0) and (TXsltTemplate(L[K - 1]).Precedence > T.Precedence) do
    Dec(K);
  L.Insert(K, T);
end;

{ use-character-maps: the names (QNames separated by white space, no
  default namespace) as Clark names; XTSE0020 for one that is no QName }
function TCompiler.MapNames(M: TModule; E: Integer; const Names: TLandrixXmlUtf8): TLandrixXmlUtf8Array;
var
  I, J, N: Integer;
begin
  Result := nil;
  I := 1;
  N := 0;
  while I <= Length(Names) do
  begin
    while (I <= Length(Names)) and (Names[I] in [' ', #9, #10, #13]) do
      Inc(I);
    if I > Length(Names) then
      Break;
    J := I;
    while (J <= Length(Names)) and not (Names[J] in [' ', #9, #10, #13]) do
      Inc(J);
    if not IsQName8(Copy(Names, I, J - I)) and (Copy(Names, I, 2) <> 'Q{') then
      Fail(M, E, 'XTSE0020', 'not a QName in use-character-maps: "' +
        LandrixXmlUtf8ToString(Copy(Names, I, J - I)) + '"');
    SetLength(Result, N + 1);
    Result[N] := QNameToClark(M, E, Copy(Names, I, J - I), False);
    Inc(N);
    I := J;
  end;
end;

procedure TCompiler.AddMapRef(Props: TXPathOutputProperties; M: TModule; E: Integer; const Names: TLandrixXmlUtf8);
var
  R: TMapRef;
  N: TLandrixXmlUtf8Array;
begin
  N := MapNames(M, E, Names);
  R := TMapRef.Create;
  FMapRefs.Add(R);
  R.Props := Props;
  R.Module := M;
  R.Element := E;
  R.Names := N;
end;

{ xsl:character-map with its xsl:output-character children; of several
  of one name the one of the highest import precedence (two of the same
  are XTSE1580 when FinishCharacterMaps finds no higher one) }
procedure TCompiler.CompileCharacterMap(D: TDecl);
var
  M: TModule;
  E, C, K, P, N, Len: Integer;
  A, V, Name: TLandrixXmlUtf8;
  Map: TCharMap;
  Code: Cardinal;
  Old: TCharMap;
begin
  M := D.Module;
  E := D.Element;
  for K := E + 1 to E + M.Tree.AttributeCount[E] do
  begin
    if M.Tree.NamespaceUriUtf8(K) <> '' then
      Continue;
    A := M.Tree.LocalNameUtf8(K);
    if not ((A = 'name') or (A = 'use-character-maps') or (A = 'version') or
      (A = 'exclude-result-prefixes') or (A = 'extension-element-prefixes') or
      (A = 'xpath-default-namespace') or (A = 'default-collation') or (A = 'use-when') or
      (A = 'expand-text') or (A = 'default-mode') or (A = 'default-validation') or
      (A = 'input-type-annotations')) and not Forwards(M, E) then
      Fail(M, E, 'XTSE0090', 'xsl:character-map has no attribute ' + LandrixXmlUtf8ToString(A));
  end;
  V := Trim8(ReqAttr(M, E, 'name'));
  if not IsQName8(V) and (Copy(V, 1, 2) <> 'Q{') then
    Fail(M, E, 'XTSE0020', 'the name of xsl:character-map is not a QName: "' + LandrixXmlUtf8ToString(V) + '"');
  Name := DeclName(M, E, V);
  Map := TCharMap.Create;
  try
    Map.Module := M;
    Map.Element := E;
    Map.Precedence := D.Precedence;
    if Attr(M, E, 'use-character-maps', V) then
      Map.UseNames := MapNames(M, E, V);
    N := 0;
    C := M.Tree.FirstChild(E);
    while C >= 0 do
    begin
      if M.Tree.Kind[C] = xnkElement then
      begin
        if not IsXsl(M, C, 'output-character') then
          Fail(M, C, 'XTSE0010', 'xsl:character-map contains xsl:output-character only');
        for K := C + 1 to C + M.Tree.AttributeCount[C] do
        begin
          if M.Tree.NamespaceUriUtf8(K) <> '' then
            Continue;
          A := M.Tree.LocalNameUtf8(K);
          if not ((A = 'character') or (A = 'string') or (A = 'version') or
            (A = 'exclude-result-prefixes') or (A = 'extension-element-prefixes') or
            (A = 'xpath-default-namespace') or (A = 'default-collation') or (A = 'use-when') or
            (A = 'expand-text') or (A = 'default-mode') or (A = 'default-validation') or
            (A = 'input-type-annotations')) and not Forwards(M, C) then
            Fail(M, C, 'XTSE0090', 'xsl:output-character has no attribute ' + LandrixXmlUtf8ToString(A));
        end;
        { one character, as it is (no white space trimmed) }
        V := ReqAttr(M, C, 'character');
        Len := 0;
        Code := 0;
        if V <> '' then
          Len := LandrixXmlDecodeUtf8(PAnsiChar(V), Length(V), Code);
        if V = '' then
          Fail(M, C, 'XTSE0020', 'the character of xsl:output-character is empty');
        if (Len = 0) or (Len <> Length(V)) then
          Fail(M, C, 'XTSE0020', 'the character of xsl:output-character must be a single character');
        SetLength(Map.Chars, N + 1);
        SetLength(Map.Strings, N + 1);
        Map.Chars[N] := Code;
        Map.Strings[N] := ReqAttr(M, C, 'string');
        Inc(N);
      end
      else if (M.Tree.Kind[C] = xnkText) and (Trim8(M.Tree.ValueUtf8(C)) <> '') then
        Fail(M, E, 'XTSE0010', 'xsl:character-map contains xsl:output-character only');
      C := M.Tree.NextSibling[C];
    end;
  except
    Map.Free;
    raise;
  end;
  if FCharMaps.Find(LandrixXmlUtf8ToKey(Name), P) then
  begin
    Old := TCharMap(FCharMaps.Objects[P]);
    if Old.Precedence = Map.Precedence then
    begin
      KeepMapNames(Map);
      Map.Free;
      Old.Duplicate := True;
    end
    else if Old.Precedence > Map.Precedence then
    begin
      KeepMapNames(Map);
      Map.Free;
    end
    else
    begin
      KeepMapNames(Old);
      Old.Free;
      FCharMaps.Objects[P] := Map;
    end;
  end
  else
    FCharMaps.AddObject(LandrixXmlUtf8ToKey(Name), Map);
end;

{ the names a map that is not used (another one of its name replaces it)
  refers to: still checked (XTSE1590), nothing composed }
procedure TCompiler.KeepMapNames(Map: TCharMap);
var
  R: TMapRef;
begin
  if Length(Map.UseNames) = 0 then
    Exit;
  R := TMapRef.Create;
  FMapRefs.Add(R);
  R.Module := Map.Module;
  R.Element := Map.Element;
  R.Names := Map.UseNames;
end;

function TCompiler.FindCharacterMap(const Name: TLandrixXmlUtf8): TCharMap;
var
  P: Integer;
begin
  Result := nil;
  if FCharMaps.Find(LandrixXmlUtf8ToKey(Name), P) then
    Result := TCharMap(FCharMaps.Objects[P]);
end;

{ the mappings of Map into Props: those of its maps first, then its own }
procedure TCompiler.ComposeMap(Map: TCharMap; Props: TXPathOutputProperties);
var
  I: Integer;
  Used: TCharMap;
begin
  for I := 0 to Integer(Length(Map.UseNames)) - 1 do
  begin
    Used := FindCharacterMap(Map.UseNames[I]);
    if Used <> nil then
      ComposeMap(Used, Props);
  end;
  for I := 0 to Integer(Length(Map.Chars)) - 1 do
    Props.AddMapping(Map.Chars[I], Map.Strings[I]);
end;

{ XTSE1590 for a character map name that is not declared, XTSE1600 for a
  map that uses itself; then the maps of each use-character-maps composed
  into its output properties }
procedure TCompiler.FinishCharacterMaps;
var
  I, J: Integer;
  R: TMapRef;
  Map: TCharMap;
  Path, Done: TStringList;
  Props: TXPathOutputProperties;

  procedure Check(Map: TCharMap; const Name: TLandrixXmlUtf8);
  var
    K: Integer;
    Used: TCharMap;
  begin
    if Done.IndexOf(LandrixXmlUtf8ToKey(Name)) >= 0 then
      Exit;
    if Path.IndexOf(LandrixXmlUtf8ToKey(Name)) >= 0 then
      Fail(Map.Module, Map.Element, 'XTSE1600', 'the character map ' + LandrixXmlUtf8ToString(Name) +
        ' uses itself');
    Path.Add(LandrixXmlUtf8ToKey(Name));
    for K := 0 to Integer(Length(Map.UseNames)) - 1 do
    begin
      Used := FindCharacterMap(Map.UseNames[K]);
      if Used = nil then
        Fail(Map.Module, Map.Element, 'XTSE1590', 'no character map named ' +
          LandrixXmlUtf8ToString(Map.UseNames[K]));
      Check(Used, Map.UseNames[K]);
    end;
    Path.Delete(Path.Count - 1);
    Done.Add(LandrixXmlUtf8ToKey(Name));
  end;

begin
  for I := 0 to Integer(FCharMaps.Count) - 1 do
  begin
    Map := TCharMap(FCharMaps.Objects[I]);
    if Map.Duplicate then
      Fail(Map.Module, Map.Element, 'XTSE1580', 'two character maps named ' +
        LandrixXmlUtf8ToString(LandrixXmlKeyToUtf8(FCharMaps[I])) + ' with the same import precedence');
  end;
  Path := TXsltStringList.Create;
  Done := TXsltStringList.Create;
  try
    Path.CaseSensitive := True;
    Done.CaseSensitive := True;
    Done.Sorted := True;
    for I := 0 to Integer(FCharMaps.Count) - 1 do
      Check(TCharMap(FCharMaps.Objects[I]), LandrixXmlKeyToUtf8(FCharMaps[I]));
  finally
    Done.Free;
    Path.Free;
  end;
  for I := 0 to Integer(FMapRefs.Count) - 1 do
  begin
    R := TMapRef(FMapRefs[I]);
    for J := 0 to Integer(Length(R.Names)) - 1 do
    begin
      Map := FindCharacterMap(R.Names[J]);
      if Map = nil then
        Fail(R.Module, R.Element, 'XTSE1590', 'no character map named ' + LandrixXmlUtf8ToString(R.Names[J]));
      if R.Props <> nil then
        ComposeMap(Map, R.Props);
    end;
  end;
  { XSLT 4.0: for character-map() }
  if FXslt40 then
    for I := 0 to Integer(FCharMaps.Count) - 1 do
    begin
      Props := TXPathOutputProperties.Create;
      FC.CharacterMaps.AddObject(FCharMaps[I], Props);
      ComposeMap(TCharMap(FCharMaps.Objects[I]), Props);
    end;
end;

{ xsl:namespace-alias: #default for the default namespace (none: no
  namespace); of several for one stylesheet namespace the one of the
  highest import precedence (two of the same with different result
  namespaces are XTSE0810 when Finish finds no higher one; Saxon reports
  it also when a higher one replaces both. Saxon difference:
  alias-precedence) }
procedure TCompiler.CompileNamespaceAlias(D: TDecl);
var
  M: TModule;
  E, K, P: Integer;
  A, V, SUri, RPrefix, RUri: TLandrixXmlUtf8;
  Alias: TNamespaceAlias;
begin
  M := D.Module;
  E := D.Element;
  for K := E + 1 to E + M.Tree.AttributeCount[E] do
  begin
    if M.Tree.NamespaceUriUtf8(K) <> '' then
      Continue;
    A := M.Tree.LocalNameUtf8(K);
    if not ((A = 'stylesheet-prefix') or (A = 'result-prefix') or (A = 'version') or
      (A = 'exclude-result-prefixes') or (A = 'extension-element-prefixes') or
      (A = 'xpath-default-namespace') or (A = 'default-collation') or (A = 'use-when') or
      (A = 'expand-text') or (A = 'default-mode') or (A = 'default-validation') or
      (A = 'input-type-annotations')) and not Forwards(M, E) then
      Fail(M, E, 'XTSE0090', 'xsl:namespace-alias has no attribute ' + LandrixXmlUtf8ToString(A));
  end;
  V := Trim8(ReqAttr(M, E, 'stylesheet-prefix'));
  if V = '#default' then
  begin
    if not M.Tree.LookupNamespace(E, '', SUri) then
      SUri := '';
  end
  else if not M.Tree.LookupNamespace(E, V, SUri) then
    Fail(M, E, 'XTSE0812', 'the stylesheet-prefix ' + LandrixXmlUtf8ToString(V) + ' is not declared');
  V := Trim8(ReqAttr(M, E, 'result-prefix'));
  if V = '#default' then
  begin
    RPrefix := '';
    if not M.Tree.LookupNamespace(E, '', RUri) then
      RUri := '';
  end
  else
  begin
    RPrefix := V;
    if not M.Tree.LookupNamespace(E, V, RUri) then
      Fail(M, E, 'XTSE0812', 'the result-prefix ' + LandrixXmlUtf8ToString(V) + ' is not declared');
  end;
  if FAliases.Find(LandrixXmlUtf8ToKey(SUri), P) then
  begin
    Alias := TNamespaceAlias(FAliases.Objects[P]);
    if Alias.Precedence > D.Precedence then
      Exit;
    if Alias.Precedence = D.Precedence then
    begin
      if Alias.Uri <> RUri then
        Alias.Conflict := True;
      Exit;
    end;
    Alias.Conflict := False;
  end
  else
  begin
    Alias := TNamespaceAlias.Create;
    FAliases.AddObject(LandrixXmlUtf8ToKey(SUri), Alias);
  end;
  Alias.Prefix := RPrefix;
  Alias.Uri := RUri;
  Alias.Precedence := D.Precedence;
  Alias.Module := M;
  Alias.Element := E;
end;

{ the namespace aliases for a literal result element: the names of the
  element and of its attributes in a stylesheet namespace get the result
  namespace and prefix, its namespace nodes for it become the result
  namespace (replacing another binding of the result prefix, as Saxon) }
procedure TCompiler.ApplyAlias(Instr: TXsltInstr);

  function IsAliasResult(const Uri: TLandrixXmlUtf8): Boolean;
  var
    K: Integer;
  begin
    Result := True;
    for K := 0 to Integer(FAliases.Count) - 1 do
      if (Uri <> '') and (TNamespaceAlias(FAliases.Objects[K]).Uri = Uri) then
        Exit;
    Result := False;
  end;

var
  I, J, P, Count: Integer;
  Alias: TNamespaceAlias;
  T: TXsltAttributeTemplate;
  Prefixes, Uris: TLandrixXmlUtf8Array;
  Mapped: array of Boolean;
begin
  if FAliases.Find(LandrixXmlUtf8ToKey(Instr.NamespaceUri), P) then
  begin
    Alias := TNamespaceAlias(FAliases.Objects[P]);
    Instr.NamespaceUri := Alias.Uri;
    Instr.Prefix := Alias.Prefix;
  end;
  for I := 0 to Integer(Instr.Attributes.Count) - 1 do
  begin
    T := TXsltAttributeTemplate(Instr.Attributes[I]);
    if (T.NamespaceUri <> '') and FAliases.Find(LandrixXmlUtf8ToKey(T.NamespaceUri), P) then
    begin
      Alias := TNamespaceAlias(FAliases.Objects[P]);
      T.NamespaceUri := Alias.Uri;
      T.Prefix := Alias.Prefix;
      if Alias.Uri = '' then
        T.Prefix := '';
    end;
  end;
  { the namespace nodes: the aliased ones first decided, then the others
    unless they bind a prefix an aliased one takes }
  Mapped := nil;
  Prefixes := Copy(Instr.NsPrefixes, 0, Length(Instr.NsPrefixes));
  Uris := Copy(Instr.NsUris, 0, Length(Instr.NsUris));
  { an excluded namespace that is aliased, or the result of an alias,
    is copied all the same (XSLT 2.0 11.1.4, Saxon) }
  for I := 0 to Integer(Length(Instr.ExPrefixes)) - 1 do
    if FAliases.Find(LandrixXmlUtf8ToKey(Instr.ExUris[I]), P) or IsAliasResult(Instr.ExUris[I]) then
    begin
      J := Integer(Length(Prefixes));
      SetLength(Prefixes, J + 1);
      SetLength(Uris, J + 1);
      Prefixes[J] := Instr.ExPrefixes[I];
      Uris[J] := Instr.ExUris[I];
    end;
  SetLength(Mapped, Length(Prefixes));
  for I := 0 to Integer(Length(Prefixes)) - 1 do
  begin
    Mapped[I] := FAliases.Find(LandrixXmlUtf8ToKey(Uris[I]), P);
    if Mapped[I] then
    begin
      Alias := TNamespaceAlias(FAliases.Objects[P]);
      Prefixes[I] := Alias.Prefix;
      Uris[I] := Alias.Uri;
      { an alias to no namespace declares nothing }
      if Uris[I] = '' then
      begin
        Mapped[I] := False;
        Prefixes[I] := #0;
      end;
    end;
  end;
  Count := 0;
  SetLength(Instr.NsPrefixes, Length(Prefixes));
  SetLength(Instr.NsUris, Length(Prefixes));
  for I := 0 to Integer(Length(Prefixes)) - 1 do
  begin
    if Prefixes[I] = #0 then
      Continue;
    if not Mapped[I] then
      for J := 0 to Integer(Length(Prefixes)) - 1 do
        if Mapped[J] and (Prefixes[J] = Prefixes[I]) then
          Prefixes[I] := #0;
    if Prefixes[I] = #0 then
      Continue;
    { once per binding }
    for J := 0 to Count - 1 do
      if Instr.NsPrefixes[J] = Prefixes[I] then
        Prefixes[I] := #0;
    if Prefixes[I] = #0 then
      Continue;
    Instr.NsPrefixes[Count] := Prefixes[I];
    Instr.NsUris[Count] := Uris[I];
    Inc(Count);
  end;
  SetLength(Instr.NsPrefixes, Count);
  SetLength(Instr.NsUris, Count);
end;

{ the document element of a module: xsl:stylesheet or xsl:transform, or
  a literal result element with xsl:version (a simplified stylesheet
  module; XTSE0150 without it, and for another XSLT element or an
  extension instruction, where Saxon reports XPST0010. Saxon difference:
  simplified-root); xsl:package (XSLT 3.0 3.5) in the principal module
  only: an included or imported package is no stylesheet module
  (XTSE0165, as Saxon) }
procedure TCompiler.CheckRoot(M: TModule);
var
  E, A: Integer;
  Found, Instruction: Boolean;
  V: TLandrixXmlUtf8;
begin
  E := M.Tree.DocumentElement;
  if E < 0 then
    Fail(M, -1, 'XTSE0150', 'the stylesheet has no element');
  if IsXsl(M, E, 'package') and (M.Index > 0) then
    Fail(M, E, 'XTSE0165', 'the module ' + LandrixXmlUtf8ToString(M.Uri) + ' is a package, not a stylesheet module');
  if IsXsl(M, E, 'stylesheet') or IsXsl(M, E, 'transform') or IsXsl(M, E, 'package') then
  begin
    { also in an included or imported module }
    { or its shadow attribute (evaluated later, XSLT 3.0 3.13.2) }
    if not Attr(M, E, 'version', V) and not Attr(M, E, '_version', V) then
      Fail(M, E, 'XTSE0010', DisplayName(M, E) + ' needs a version attribute');
    if IsXsl(M, E, 'package') then
    begin
      FPackage := True;
      FDeclaredModes := True;
    end;
    Exit;
  end;
  Found := False;
  for A := E + 1 to E + M.Tree.AttributeCount[E] do
    if (M.Tree.NamespaceUriUtf8(A) = XsltNamespace) and (M.Tree.LocalNameUtf8(A) = 'version') then
      Found := True;
  Instruction := (M.Tree.NamespaceUriUtf8(E) = XsltNamespace) and
    (xekInstruction in XsltElements[XsltElementOf(M.Tree.LocalNameUtf8(E), FXslt40)].Kinds);
  { XSLT 4.0 3.7: any instruction, and no version needed }
  if not (FXslt40 and (Instruction or (M.Tree.NamespaceUriUtf8(E) <> XsltNamespace))) and
    ((M.Tree.NamespaceUriUtf8(E) = XsltNamespace) or not Found) then
    Fail(M, E, 'XTSE0150', 'the document element is neither xsl:stylesheet nor a literal result element ' +
      'with xsl:version');
  { an extension instruction is no literal result element (Saxon:
    XPST0010) }
  if IsExtension(M, E, FXslt40) then
    Fail(M, E, 'XTSE0150', 'the document element of a simplified stylesheet module is an extension instruction');
  { the document element is not subject to use-when: XTSE0150 whatever
    its value (Saxon accepts true() and reports XPST0010 for false().
    Saxon difference: simplified-root) }
  for A := E + 1 to E + M.Tree.AttributeCount[E] do
    if (M.Tree.LocalNameUtf8(A) = 'use-when') and ((M.Tree.NamespaceUriUtf8(A) = XsltNamespace) or
      Instruction and (M.Tree.NamespaceUriUtf8(A) = '')) then
      Fail(M, E, 'XTSE0150', 'xsl:use-when on the document element of a simplified stylesheet module');
  M.Simplified := True;
end;

{ a simplified stylesheet module: a template rule for "/" (XSLT 4.0: ".")
  whose body is the literal result element (or the instruction) }
procedure TCompiler.CompileSimplified(D: TDecl);
var
  T: TXsltTemplate;
  M: TModule;
  Scope: TScope;
  I: TXsltInstr;
begin
  M := D.Module;
  T := TXsltTemplate.Create;
  AddTemplate(T);
  T.Module := M.Uri;
  T.Line := M.LineOf(D.Element);
  T.Column := M.ColumnOf(D.Element);
  T.Precedence := D.Precedence;
  Scope := TScope.Create;
  try
    Scope.NextSlot := FAll.GlobalCount;
    Scope.MaxSlot := FAll.GlobalCount;
    if IsXsl(M, D.Element, '') then
      I := CompileInstr(M, D.Element, Scope)
    else
      I := CompileLiteral(M, D.Element, Scope);
    if I <> nil then
      T.Body.Add(I);
    T.FrameSize := Scope.MaxSlot;
  finally
    Scope.Free;
  end;
  if FXslt40 then
    AddRules(D, T, '.', '', False)
  else
    AddRules(D, T, '/', '', False);
end;

procedure TCompiler.CompileOutput(D: TDecl);
var
  I, K: Integer;
  M: TModule;
  L, V, Name, Bad: TLandrixXmlUtf8;
  Target, Doc: TXPathOutputProperties;
  Prefixes, Uris: TLandrixXmlUtf8Array;
begin
  M := D.Module;
  Prefixes := nil;
  Uris := nil;
  { a named one: its own definition, the unnamed ones the default }
  Target := FC.Output;
  if Attr(M, D.Element, 'name', Name) then
  begin
    { a QName or an EQName (as Saxon accepts it) }
    if Copy(Trim8(Name), 1, 2) = 'Q{' then
    begin
      Name := XsltFormatClark(Trim8(Name), nil, nil, FXslt40);
      if Name = '' then
        Fail(M, D.Element, 'XTSE0020', 'the name of xsl:output is not a valid EQName');
      if (Copy(Name, 1, 1) = '{') and ReservedNamespace(Copy(Name, 2, Pos8('}', Name) - 2)) then
        Fail(M, D.Element, 'XTSE0080', 'the name of xsl:output is in a reserved namespace');
    end
    else
      Name := DeclName(M, D.Element, Trim8(Name));
    Target := FC.FindOutput(Name);
    if Target = nil then
    begin
      Target := TXPathOutputProperties.Create;
      FC.NamedOutputs.AddObject(LandrixXmlUtf8ToKey(Name), Target);
    end;
  end;
  for I := D.Element + 1 to D.Element + M.Tree.AttributeCount[D.Element] do
  begin
    if M.Tree.NamespaceUriUtf8(I) <> '' then
      Continue;
    L := M.Tree.LocalNameUtf8(I);
    { standard attributes (CheckStandard) }
    if (L = 'exclude-result-prefixes') or (L = 'extension-element-prefixes') or (L = 'expand-text') or
      (L = 'xpath-default-namespace') or (L = 'use-when') or (L = 'default-mode') or
      (L = 'default-collation') then
      Continue;
    if L = 'name' then
      Continue;
    if L = 'parameter-document' then
    begin
      { read now (XSLT 3.0 26.1: during static analysis), applied when
        the character maps are known (Finish). One document per output
        definition, as for any other attribute: that of the highest
        import precedence (the declarations come in ascending order);
        two documents at one precedence are XTSE1560 unless one of a
        higher precedence replaces them }
      Doc := ReadParameterDocument(M, D.Element, Trim8(M.Tree.ValueUtf8(I)), V);
      OutputSeen(D, Name + ' ' + L, V);
      K := Integer(FParamTargets.IndexOf(Target));
      if K >= 0 then
        FParamDocs[K] := Doc
      else
      begin
        FParamTargets.Add(Target);
        FParamDocs.Add(Doc);
      end;
      Continue;
    end;
    if L = 'use-character-maps' then
    begin
      { the maps of every xsl:output are used, in declaration order }
      AddMapRef(Target, M, D.Element, M.Tree.ValueUtf8(I));
      Continue;
    end;
    if (L = 'cdata-section-elements') or (L = 'suppress-indentation') then
    begin
      { the union of every xsl:output's }
      Prefixes := M.InScopePrefixes(D.Element);
      SetLength(Uris, Length(Prefixes));
      for K := 0 to Integer(Length(Prefixes)) - 1 do
        M.LookupNamespace(D.Element, Prefixes[K], Uris[K]);
      if not XsltCDataNames(M.Tree.ValueUtf8(I), Prefixes, Uris, FXslt40, V, Bad) then
        Fail(M, D.Element, 'XTSE0020', 'not a QName (or its prefix is not declared) in ' +
          LandrixXmlUtf8ToString(L) + ': "' + LandrixXmlUtf8ToString(Bad) + '"');
      Target.AddElementNames(L, V);
      Continue;
    end;
    { item-separator as it is (white space counts); "#absent" makes it
      absent (XSLT 3.0 26.1) }
    if L = 'item-separator' then
    begin
      V := M.Tree.ValueUtf8(I);
      if V = '#absent' then
      begin
        Target.Remove(L);
        OutputSeen(D, Name + ' ' + L, V);
        Continue;
      end;
    end
    else
      V := XsltOutputValue(L, M.Tree.ValueUtf8(I));
    case XsltOutputPropertyStatus(L, V, FXslt40) of
      xosUnsupported:
        Unsupported(M, D.Element, 'xsl:output ' + LandrixXmlUtf8ToString(L) + '="' + LandrixXmlUtf8ToString(V) + '"');
      xosUnknown:
        begin
          { forwards compatible: an unknown attribute is ignored }
          if not Forwards(M, D.Element) then
            Fail(M, D.Element, 'XTSE0090', 'xsl:output has no attribute ' + LandrixXmlUtf8ToString(L));
          Continue;
        end;
      xosInvalid:
        Fail(M, D.Element, 'XTSE0020', 'xsl:output ' + LandrixXmlUtf8ToString(L) + '="' +
          LandrixXmlUtf8ToString(V) + '" is not a valid value');
    else
      { supported }
    end;
    { compared as stored: yes, true and 1 are equal for the yes/no
      properties only }
    Target.SetValue(L, V);
    OutputSeen(D, Name + ' ' + L, Target.Value(L, V));
  end;
end;

{ The serialization parameters of the parameter document Href (an
  output:serialization-parameters element, Serialization 3.1 section
  3.1) of the xsl:output E (xsl:result-document: TRun.ReadParameterDocument
  when it runs), resolved against the element's base URI: read as fn:serialize reads them
  (SEPM0017, SEPM0018, SEPM0019; another element SEPM0017); a document
  that cannot be read or is not well-formed FODC0002 (XSLT 3.0 26.1 says
  an attribute whose document is not found should be ignored; here it
  is an error, the same for xsl:result-document). Uri: its URI. }
function TCompiler.ReadParameterDocument(M: TModule; E: Integer; const Href: TLandrixXmlUtf8;
  out Uri: TLandrixXmlUtf8): TXPathOutputProperties;
var
  Content: TStream;
  Reader: TLandrixXmlReader;
  Tree: TLandrixXmlXPathTree;
  Found: Boolean;
begin
  Content := nil;
  try
    Found := FResolver.Resolve(xrkDocument, StaticBase(M, E), Href, Uri, Content);
  except
    on EStreamError do
      Found := False;
    on EInOutError do
      Found := False;
  end;
  if not Found then
    Fail(M, E, 'FODC0002', 'the parameter document ' + LandrixXmlUtf8ToString(Href) + ' cannot be read');
  Result := TXPathOutputProperties.Create;
  Tree := TLandrixXmlXPathTree.Create;
  try
    try
      Reader := TLandrixXmlReader.Create;
      try
        try
          Reader.LoadFromStream(Content);
          Tree.LoadFromReader(Reader);
        except
          on X: ELandrixXmlXsltError do
            raise;
          on X: ELandrixXmlXPathError do
            raise;
          on X: ELandrixXmlError do
          begin
            if X.Code = xecLimit then
              raise;
            Fail(M, E, 'FODC0002', 'the parameter document ' + LandrixXmlUtf8ToString(Uri) +
              ' is not well-formed: ' + X.Message);
          end;
        end;
      finally
        Reader.Free;
      end;
      try
        XsltReadParameters(Tree, Result, FXslt40);
      except
        on X: ELandrixXmlXsltError do
          raise;
        on X: ELandrixXmlXPathError do
          Fail(M, E, X.XPathCode, 'the parameter document ' + LandrixXmlUtf8ToString(Uri) + ': ' +
            Copy(X.Message, Length(X.XPathCode) + 3, MaxInt));
      end;
    except
      Result.Free;
      raise;
    end;
  finally
    Tree.Free;
    Content.Free;
  end;
end;

{ records an explicit output property; D comes in ascending import
  precedence, so a higher one replaces the earlier ones and their conflict }
procedure TCompiler.OutputSeen(D: TDecl; const Key, Value: TLandrixXmlUtf8);
var
  I: Integer;
  S: TOutputSeen;
  V: TLandrixXmlUtf8;
begin
  V := Value;
  for I := 0 to Integer(FOutputSeen.Count) - 1 do
  begin
    S := TOutputSeen(FOutputSeen[I]);
    if S.Key = Key then
    begin
      if D.Precedence > S.Decl.Precedence then
      begin
        S.Decl := D;
        S.Value := V;
        S.Conflict := nil;
      end
      else if (D.Precedence = S.Decl.Precedence) and (V <> S.Value) and (S.Conflict = nil) then
        S.Conflict := D;
      Exit;
    end;
  end;
  S := TOutputSeen.Create;
  FOutputSeen.Add(S);
  S.Key := Key;
  S.Decl := D;
  S.Value := V;
end;

{ Call targets, modes for #all, rule order. }
procedure TCompiler.Finish;
var
  I, J, K: Integer;
  Mode: TXsltMode;
  Instr: TXsltInstr;
  V: TLandrixXmlUtf8;
  Props: TXPathOutputProperties;
  Msg: string;
  Decl: TXsltKeyDecl;
  Namespaces: Boolean;

  { every required parameter of the called template is supplied }
  procedure CheckRequired(Instr: TXsltInstr);
  var
    A, B: Integer;
    P: TXsltInstr;
    Found: Boolean;
  begin
    for A := 0 to Integer(TXsltTemplate(Instr.Template).Params.Count) - 1 do
    begin
      P := TXsltInstr(TXsltTemplate(Instr.Template).Params[A]);
      { a required tunnel parameter is checked when it is called (XTDE0700) }
      if not P.Required or P.Tunnel then
        Continue;
      Found := False;
      for B := 0 to Integer(Instr.Params.Count) - 1 do
        if (TXsltWithParam(Instr.Params[B]).Name = P.VarName) and not TXsltWithParam(Instr.Params[B]).Tunnel then
          Found := True;
      if not Found then
        raise ELandrixXmlXsltError.CreateXslt(xecXslt, 'XTSE0690', 'the required parameter ' +
          LandrixXmlUtf8ToString(P.VarName) + ' is not supplied', Instr.Module, Instr.Line, Instr.Column);
    end;
    for B := 0 to Integer(Instr.Params.Count) - 1 do
    begin
      { a tunnel parameter may be meant for a template called further on }
      if TXsltWithParam(Instr.Params[B]).Tunnel then
        Continue;
      Found := False;
      for A := 0 to Integer(TXsltTemplate(Instr.Template).Params.Count) - 1 do
        if (TXsltInstr(TXsltTemplate(Instr.Template).Params[A]).VarName = TXsltWithParam(Instr.Params[B]).Name) and
          not TXsltInstr(TXsltTemplate(Instr.Template).Params[A]).Tunnel then
          Found := True;
      { backwards compatible mode: a parameter the template does not
        declare is ignored }
      if not Found and not Instr.Backwards then
        raise ELandrixXmlXsltError.CreateXslt(xecXslt, 'XTSE0680', 'the template ' +
          LandrixXmlUtf8ToString(TXsltTemplate(Instr.Template).Name) + ' has no parameter ' +
          LandrixXmlUtf8ToString(TXsltWithParam(Instr.Params[B]).Name), Instr.Module, Instr.Line, Instr.Column);
    end;
  end;

  { the declarations the names of an xskUseAttributeSets expand to }
  procedure ResolveSets(Instr: TXsltInstr);
  var
    N, A: Integer;
    L: TList;
  begin
    Instr.Sets := TList.Create;
    for N := 0 to Integer(Length(Instr.SetNames)) - 1 do
    begin
      L := FindSet(Instr.SetNames[N]);
      if L = nil then
        raise ELandrixXmlXsltError.CreateXslt(xecXslt, 'XTSE0710', 'no attribute set named ' +
          LandrixXmlUtf8ToString(Instr.SetNames[N]), Instr.Module, Instr.Line, Instr.Column);
      for A := 0 to Integer(L.Count) - 1 do
        Instr.Sets.Add(L[A]);
    end;
  end;

  { XTSE0720: an attribute set that uses itself (Path: the names being
    expanded, Done: those without a cycle) }
  procedure CheckCycle(const Name: TLandrixXmlUtf8; Path, Done: TStringList);
  var
    A, B: Integer;
    L: TList;
    T: TXsltTemplate;
    U: TXsltInstr;
  begin
    if Done.IndexOf(LandrixXmlUtf8ToKey(Name)) >= 0 then
      Exit;
    { the package's own sets only (the others: CheckSetCycles) }
    if FReboundSets.IndexOf(LandrixXmlUtf8ToKey(Name)) >= 0 then
      Exit;
    L := FC.FindAttributeSet(Name);
    if L = nil then
      Exit;
    if Path.IndexOf(LandrixXmlUtf8ToKey(Name)) >= 0 then
    begin
      T := TXsltTemplate(L[0]);
      raise ELandrixXmlXsltError.CreateXslt(xecXslt, 'XTSE0720', 'the attribute set ' +
        LandrixXmlUtf8ToString(Name) + ' uses itself', T.Module, T.Line, T.Column);
    end;
    Path.Add(LandrixXmlUtf8ToKey(Name));
    for A := 0 to Integer(L.Count) - 1 do
    begin
      T := TXsltTemplate(L[A]);
      if (T.Body.Count = 0) or (TXsltInstr(T.Body[0]).Kind <> xskUseAttributeSets) then
        Continue;
      U := TXsltInstr(T.Body[0]);
      for B := 0 to Integer(Length(U.SetNames)) - 1 do
        CheckCycle(U.SetNames[B], Path, Done);
    end;
    Path.Delete(Path.Count - 1);
    Done.Add(LandrixXmlUtf8ToKey(Name));
  end;

  procedure CheckCycles;
  var
    N: Integer;
    Path, Done: TStringList;
  begin
    Path := TXsltStringList.Create;
    Done := TXsltStringList.Create;
    try
      Path.CaseSensitive := True;
      Done.CaseSensitive := True;
      Done.Sorted := True;
      for N := 0 to Integer(FC.AttributeSets.Count) - 1 do
        CheckCycle(LandrixXmlKeyToUtf8(FC.AttributeSets[N]), Path, Done);
    finally
      Done.Free;
      Path.Free;
    end;
  end;

  procedure Resolve(Body: TObjectList);
  var
    N, P, Q: Integer;
    Instr: TXsltInstr;
  begin
    for N := 0 to Integer(Body.Count) - 1 do
    begin
      Instr := TXsltInstr(Body[N]);
      if (Instr.Kind = xskLiteralElement) and (FAliases.Count > 0) then
        ApplyAlias(Instr);
      if Instr.Kind = xskUseAttributeSets then
        ResolveSets(Instr);
      if Instr.UseSets <> nil then
        ResolveSets(Instr.UseSets);
      if Instr.Kind = xskCallTemplate then
      begin
        Instr.Template := FindTemplate(Instr.VarName);
        if Instr.Template = nil then
          raise ELandrixXmlXsltError.CreateXslt(xecXslt, 'XTSE0650', 'no template named ' +
            LandrixXmlUtf8ToString(Instr.VarName), Instr.Module, Instr.Line, Instr.Column);
        CheckRequired(Instr);
      end;
      Resolve(Instr.Body);
      for P := 0 to Integer(Instr.Branches.Count) - 1 do
        Resolve(TXsltInstr(Instr.Branches[P]).Body);
      if Instr.Completion <> nil then
        Resolve(Instr.Completion.Body);
      for P := 0 to Integer(Instr.Params.Count) - 1 do
        Resolve(TXsltWithParam(Instr.Params[P]).Body);
      if Instr.SortKeys <> nil then
        for P := 0 to Integer(Instr.SortKeys.Count) - 1 do
          Resolve(TXsltSortKey(Instr.SortKeys[P]).Body);
      if Instr.MergeSources <> nil then
        for P := 0 to Integer(Instr.MergeSources.Count) - 1 do
          for Q := 0 to Integer(TXsltMergeSource(Instr.MergeSources[P]).Keys.Count) - 1 do
            Resolve(TXsltSortKey(TXsltMergeSource(Instr.MergeSources[P]).Keys[Q]).Body);
      if Instr.NonMatching <> nil then
        Resolve(Instr.NonMatching);
    end;
  end;

begin
  FinishCharacterMaps;
  { the parameter documents of xsl:output: their parameters applied after
    the declaration's attributes, so they take precedence over them
    (XSLT 3.0 26.1); cdata-section-elements and suppress-indentation are
    merged with the declaration's (TakeValues); for cdata-section-elements
    Saxon takes only the document's (Saxon difference:
    parameter-document-cdata-merge) }
  for I := 0 to Integer(FParamDocs.Count) - 1 do
    TXPathOutputProperties(FParamTargets[I]).TakeValues(TXPathOutputProperties(FParamDocs[I]));
  for I := 0 to Integer(FAliases.Count) - 1 do
    if TNamespaceAlias(FAliases.Objects[I]).Conflict then
      Fail(TNamespaceAlias(FAliases.Objects[I]).Module, TNamespaceAlias(FAliases.Objects[I]).Element,
        'XTSE0810', 'two xsl:namespace-alias for the namespace ' + LandrixXmlUtf8ToString(
        LandrixXmlKeyToUtf8(FAliases[I])));
  { XTDE1460 for a literal format that is not defined (or has an
    undeclared prefix), as in Saxon }
  for I := 0 to Integer(FFormatChecks.Count) - 1 do
  begin
    Instr := TXsltInstr(FFormatChecks[I]);
    V := Trim8(LiteralOf(Instr.FormatAvt));
    if FC.FindOutput(XsltFormatClark(V, Instr.ScopePrefixes, Instr.ScopeUris, FXslt40)) = nil then
      raise ELandrixXmlXsltError.CreateXslt(xecXslt, 'XTDE1460', 'no xsl:output named ' +
        LandrixXmlUtf8ToString(V), Instr.Module, Instr.Line, Instr.Column);
  end;
  { output properties of a literal xsl:result-document that do not go
    with its method (as the run checks a computed one) }
  for I := 0 to Integer(FResultChecks.Count) - 1 do
  begin
    Instr := TXsltInstr(FResultChecks[I]);
    if Instr.FormatAvt <> nil then
      Props := FC.FindOutput(XsltFormatClark(Trim8(LiteralOf(Instr.FormatAvt)), Instr.ScopePrefixes,
        Instr.ScopeUris, FXslt40)).Clone
    else
      Props := FC.Output.Clone;
    try
      for J := 0 to Integer(Length(Instr.OutputNames)) - 1 do
        Props.SetValue(Instr.OutputNames[J], XsltOutputValue(Instr.OutputNames[J],
          LiteralOf(Instr.OutputAvts[J])));
      Msg := XsltOutputConflict(Props);
    finally
      Props.Free;
    end;
    if Msg <> '' then
      raise ELandrixXmlXsltError.CreateXslt(xecUnsupported, 'FOER0000', 'xsl:result-document ' + Msg +
        ' is not supported', Instr.Module, Instr.Line, Instr.Column);
  end;
  CheckCycles;
  { the package's own templates and globals }
  for I := 0 to Integer(FOwnTemplates.Count) - 1 do
  begin
    Resolve(TXsltTemplate(FOwnTemplates[I]).Body);
    for J := 0 to Integer(TXsltTemplate(FOwnTemplates[I]).Params.Count) - 1 do
      Resolve(TXsltInstr(TXsltTemplate(FOwnTemplates[I]).Params[J]).Body);
  end;
  for I := 0 to Integer(FGlobals.Count) - 1 do
    Resolve(TXsltGlobal(FGlobals[I]).Body);
  Namespaces := False;
  for I := 0 to Integer(FC.Keys.Count) - 1 do
    for J := 0 to Integer(TXsltKey(FC.Keys.Objects[I]).Decls.Count) - 1 do
    begin
      Decl := TXsltKeyDecl(TXsltKey(FC.Keys.Objects[I]).Decls[J]);
      Resolve(Decl.Body);
      if Decl.Namespaces then
        Namespaces := True;
    end;
  { the nodes of key(): see TXsltKeyDecl.CallsKey }
  if Namespaces then
    for I := 0 to Integer(FC.Keys.Count) - 1 do
      for J := 0 to Integer(TXsltKey(FC.Keys.Objects[I]).Decls.Count) - 1 do
      begin
        Decl := TXsltKeyDecl(TXsltKey(FC.Keys.Objects[I]).Decls[J]);
        if Decl.CallsKey then
          Decl.Namespaces := True;
      end;
  for I := 0 to Integer(FAccumulators.Count) - 1 do
    for J := 0 to Integer(TXsltAccumulator(FAccumulators[I]).Rules.Count) - 1 do
      Resolve(TXsltAccumulatorRule(TXsltAccumulator(FAccumulators[I]).Rules[J]).Body);
  ModeOf('');
  for I := 0 to Integer(FC.Modes.Count) - 1 do
  begin
    Mode := TXsltMode(FC.Modes.Objects[I]);
    { mode="#all": not the enclosing modes of XSLT 4.0 }
    if FEnclosingModes.IndexOf(FC.Modes[I]) < 0 then
      for J := 0 to Integer(FAllModeTemplates.Count) - 1 do
      begin
        CheckModeType(Mode, TXsltRule(FAllModeTemplates[J]));
        AddRuleToMode(Mode, TXsltRule(FAllModeTemplates[J]));
      end;
    Mode.Others.Sort(CompareRules);
    for K := 0 to Integer(Mode.Named.Count) - 1 do
      TList(Mode.Named.Objects[K]).Sort(CompareRules);
  end;
end;


{ The functions of every static context: the fixed ones, then those of
  each module of each package (base index FModuleBase + I of each
  package, see BaseIndex), then the stylesheet functions of all packages.
  Called on the compiler of the top-level package. }
procedure TCompiler.AddModuleFunctions;
var
  N, I, J, K, F, E, Blocks: Integer;
  M: TModule;
  B: TLandrixXmlUtf8;
  All: TList;
  C: TCompiler;

  procedure Add(const Uri, Name: TLandrixXmlUtf8; Arity: Integer; Flags: TLandrixXmlXPathFunctionFlags;
    Module: Integer);
  begin
    FAll.FunctionUris[F] := Uri;
    FAll.FunctionNames[F] := Name;
    FAll.FunctionArities[F] := Arity;
    FAll.FunctionFlags[F] := Flags;
    FAll.FunctionModules[F] := Module;
    FAll.FunctionMain[F] := F;
    FAll.FunctionParams[F] := nil;
    if FXslt40 and (F < FAll.UserFunctionBase) then
      FAll.FunctionParams[F] := XsltFunctionParams(LandrixXmlUtf8ToString(Name), Arity);
    Inc(F);
  end;

  { the function K of FAll.UserFunctions, as the next one of the table }
  procedure AddUser(K: Integer);
  var
    T: TXsltTemplate;
    Params: TLandrixXmlXPathUserParams;
    I, Arity, Index: Integer;
    Flags: TLandrixXmlXPathFunctionFlags;
    Uri, Name: TLandrixXmlUtf8;
  begin
    T := TXsltTemplate(FAll.UserFunctions[K]);
    Index := F;
    SplitClark(T.Name, Uri, Name);
    Arity := Integer(T.Params.Count);
    Flags := [];
    if T.MainFunction <> nil then
    begin
      Arity := T.FormArity;
      if T.FormFocus then
        Flags := [xffFocus];
      { the default of a parameter: called by its index }
      if T.DefaultParam >= 0 then
      begin
        Uri := XsltInternalNamespace;
        Name := '#d' + LandrixXmlStringToUtf8(IntToStr(Index));
      end;
    end;
    Add(Uri, Name, Arity, Flags, -1);
    if (T.MainFunction <> nil) and (T.DefaultParam < 0) then
      FAll.FunctionMain[Index] := FAll.UserFunctionBase + T.MainFunction.FunctionIndex;
    if Length(T.ParamNames) = 0 then
      Exit;
    Params := nil;
    SetLength(Params, Length(T.ParamNames));
    for I := 0 to Integer(Length(Params)) - 1 do
    begin
      SplitClark(T.ParamNames[I], Params[I].NamespaceUri, Params[I].LocalName);
      Params[I].DefaultFunction := -1;
      if T.ParamDefaults[I] >= 0 then
        Params[I].DefaultFunction := FAll.UserFunctionBase + T.ParamDefaults[I];
    end;
    FAll.FunctionParams[Index] := Params;
  end;

begin
  All := TList.Create;
  try
    All.Add(Self);
    for J := 0 to Integer(FInstances.Count) - 1 do
      All.Add(FInstances[J]);
    { the static base URIs xml:base gives, per package }
    Blocks := 0;
    for J := 0 to Integer(All.Count) - 1 do
    begin
      C := TCompiler(All[J]);
      C.FModuleBase := Blocks;
      for I := 0 to Integer(C.FModules.Count) - 1 do
      begin
        M := TModule(C.FModules[I]);
        for E := 0 to M.Tree.Count - 1 do
          if (M.Tree.Kind[E] = xnkElement) and C.HasXmlBase(M, E) then
          begin
            B := C.StaticBase(M, E);
            if (B <> M.Uri) and (C.FBaseUris.IndexOf(LandrixXmlUtf8ToKey(B)) < 0) then
              C.FBaseUris.Add(LandrixXmlUtf8ToKey(B));
          end;
      end;
      Inc(Blocks, Integer(C.FModules.Count) + Integer(C.FBaseUris.Count));
    end;
    { one more for the target expressions of xsl:evaluate, if a module
      has that element (its static base URI is that of the calling
      expression, see TRun.DocFunction) }
    FAll.EvaluateBlock := -1;
    for J := 0 to Integer(All.Count) - 1 do
    begin
      C := TCompiler(All[J]);
      for I := 0 to Integer(C.FModules.Count) - 1 do
      begin
        M := TModule(C.FModules[I]);
        if FAll.EvaluateBlock < 0 then
          for E := 0 to M.Tree.Count - 1 do
            if (M.Tree.Kind[E] = xnkElement) and (M.Tree.LocalNameUtf8(E) = 'evaluate') and
              (M.Tree.NamespaceUriUtf8(E) = XsltNamespace) then
            begin
              FAll.EvaluateBlock := Blocks;
              Break;
            end;
      end;
    end;
    if FAll.EvaluateBlock >= 0 then
      Inc(Blocks);
    N := XfnFixedCount + XfnPerModule * Blocks + Integer(FAll.UserFunctions.Count);
    SetLength(FAll.FunctionUris, N);
    SetLength(FAll.FunctionNames, N);
    SetLength(FAll.FunctionArities, N);
    SetLength(FAll.FunctionFlags, N);
    SetLength(FAll.FunctionModules, N);
    SetLength(FAll.FunctionParams, N);
    SetLength(FAll.FunctionMain, N);
    FAll.UserFunctionBase := N - Integer(FAll.UserFunctions.Count);
    F := 0;
    Add(XsltInternalNamespace, 'global', 1, [], -1);
    for I := Low(XsltFixedFunctions) to High(XsltFixedFunctions) do
      Add(XsltFixedFunctionUri(I, FXslt40), LandrixXmlStringToUtf8(XsltFixedFunctions[I].Name),
        XsltFixedFunctions[I].Arity, XsltFixedFunctions[I].Flags, -1);
    SetLength(FAll.ModuleUris, Blocks);
    SetLength(FAll.ModuleParts, Blocks);
    if FAll.EvaluateBlock >= 0 then
    begin
      FAll.ModuleUris[FAll.EvaluateBlock] := '';
      FAll.ModuleParts[FAll.EvaluateBlock] := -1;
    end;
    for J := 0 to Integer(All.Count) - 1 do
    begin
      C := TCompiler(All[J]);
      for I := 0 to Integer(C.FModules.Count) - 1 do
      begin
        K := C.FModuleBase + TModule(C.FModules[I]).Index;
        FAll.ModuleUris[K] := TModule(C.FModules[I]).Uri;
        FAll.ModuleParts[K] := C.FC.PartIndex;
      end;
      for I := 0 to Integer(C.FBaseUris.Count) - 1 do
      begin
        K := C.FModuleBase + Integer(C.FModules.Count) + I;
        FAll.ModuleUris[K] := LandrixXmlKeyToUtf8(C.FBaseUris[I]);
        FAll.ModuleParts[K] := C.FC.PartIndex;
      end;
    end;
    for K := 0 to Blocks - 1 do
      for I := Low(XsltModuleFunctions) to High(XsltModuleFunctions) do
        Add(LandrixXmlXPathFunctionNamespace, LandrixXmlStringToUtf8(XsltModuleFunctions[I].Name),
          XsltModuleFunctions[I].Arity, XsltModuleFunctions[I].Flags, K);
    { the stylesheet functions, in every module }
    for K := 0 to Integer(FAll.UserFunctions.Count) - 1 do
      AddUser(K);
  finally
    All.Free;
  end;
end;

{ --- package versions (XSLT 3.0 3.5.1) ---------------------------------------- }

{ a valid version's integers (without leading zeros, '0' for zero) and
  its name part ('' none) }
procedure SplitVersion(const Value: TLandrixXmlUtf8; out Numbers: TLandrixXmlUtf8Array; out NamePart: TLandrixXmlUtf8);
var
  S, D: TLandrixXmlUtf8;
  I, N: Integer;
begin
  Numbers := nil;
  NamePart := '';
  S := Trim8(Value);
  I := 1;
  N := 0;
  while I <= Length(S) do
  begin
    D := '';
    while (I <= Length(S)) and (S[I] in ['0'..'9']) do
    begin
      if (D <> '') or (S[I] <> '0') then
        D := D + Copy(S, I, 1);
      Inc(I);
    end;
    if D = '' then
      D := '0';
    SetLength(Numbers, N + 1);
    Numbers[N] := D;
    Inc(N);
    if (I <= Length(S)) and (S[I] = '-') then
    begin
      NamePart := Copy(S, I + 1, MaxInt);
      Exit;
    end;
    { the dot }
    Inc(I);
  end;
end;

{ two integers without leading zeros, by value }
function CompareDigits(const A, B: TLandrixXmlUtf8): Integer;
begin
  if Length(A) <> Length(B) then
  begin
    if Length(A) < Length(B) then
      Result := -1
    else
      Result := 1;
  end
  else if A = B then
    Result := 0
  else if A < B then
    Result := -1
  else
    Result := 1;
end;

{ the integer I of a version, '0' beyond its last one }
function DigitsAt(const Numbers: TLandrixXmlUtf8Array; I: Integer): TLandrixXmlUtf8;
begin
  if I < Length(Numbers) then
    Result := Numbers[I]
  else
    Result := '0';
end;

function XsltComparePackageVersions(const A, B: TLandrixXmlUtf8): Integer;
var
  NA, NB: TLandrixXmlUtf8Array;
  PA, PB: TLandrixXmlUtf8;
  I, L: Integer;
begin
  SplitVersion(A, NA, PA);
  SplitVersion(B, NB, PB);
  L := Integer(Length(NA));
  if Integer(Length(NB)) > L then
    L := Integer(Length(NB));
  for I := 0 to L - 1 do
  begin
    Result := CompareDigits(DigitsAt(NA, I), DigitsAt(NB, I));
    if Result <> 0 then
      Exit;
  end;
  if PA = PB then
    Result := 0
  else if PA = '' then
    Result := 1
  else if PB = '' then
    Result := -1
  else if PA < PB then
    Result := -1
  else
    Result := 1;
end;

{ whether Bound is a version prefix ("V.*", V a package version; Value
  V then) }
function IsVersionPrefix(const Bound: TLandrixXmlUtf8; out Value: TLandrixXmlUtf8): Boolean;
begin
  Result := (Length(Bound) > 2) and (Copy(Bound, Length(Bound) - 1, 2) = '.*') and
    IsPackageVersion(Copy(Bound, 1, Length(Bound) - 2));
  if Result then
    Value := Copy(Bound, 1, Length(Bound) - 2)
  else
    Value := '';
end;

{ whether Version matches the version prefix Prefix ("V.*" without the
  ".*"): its leading portions are those of Prefix (a prefix with a name
  part matches only that version, as a name portion ends a version) }
function PrefixMatches(const Version, Prefix: TLandrixXmlUtf8): Boolean;
var
  NV, NP: TLandrixXmlUtf8Array;
  NameV, NameP: TLandrixXmlUtf8;
  I: Integer;
begin
  SplitVersion(Prefix, NP, NameP);
  if NameP <> '' then
  begin
    Result := XsltComparePackageVersions(Version, Prefix) = 0;
    Exit;
  end;
  SplitVersion(Version, NV, NameV);
  Result := True;
  for I := 0 to Integer(Length(NP)) - 1 do
    if CompareDigits(DigitsAt(NV, I), NP[I]) <> 0 then
      Result := False;
end;

{ whether Version is at most Bound (a version, or a version prefix: at
  most some version that matches it); Valid false if Bound is neither }
function VersionAtMost(const Version, Bound: TLandrixXmlUtf8; out Valid: Boolean): Boolean;
var
  Prefix: TLandrixXmlUtf8;
begin
  if IsVersionPrefix(Bound, Prefix) then
  begin
    Valid := True;
    Result := PrefixMatches(Version, Prefix) or (XsltComparePackageVersions(Version, Prefix) < 0);
  end
  else
  begin
    Valid := IsPackageVersion(Bound);
    Result := Valid and (XsltComparePackageVersions(Version, Bound) <= 0);
  end;
end;

{ whether Range is one version range (XSLT 3.0 3.5.1: "*", V, "V.*",
  "V+", "to B", "V to B" with B a version or "V.*"; white space around
  the parts) and Version is in it }
function VersionInOneRange(const Version, Range: TLandrixXmlUtf8; out Valid: Boolean): Boolean;
var
  Parts: TLandrixXmlUtf8Array;
  W, V, Prefix: TLandrixXmlUtf8;
  I, N, Start: Integer;
begin
  Result := False;
  Valid := False;
  Parts := nil;
  W := Range + ' ';
  N := 0;
  Start := 1;
  for I := 1 to Length(W) do
    if W[I] in [#9, #10, #13, ' '] then
    begin
      if I > Start then
      begin
        SetLength(Parts, N + 1);
        Parts[N] := Copy(W, Start, I - Start);
        Inc(N);
      end;
      Start := I + 1;
    end;
  if (N = 1) and (Parts[0] = '*') then
  begin
    Valid := True;
    Result := True;
  end
  else if N = 1 then
  begin
    V := Parts[0];
    if IsVersionPrefix(V, Prefix) then
    begin
      Valid := True;
      Result := PrefixMatches(Version, Prefix);
    end
    else if (Length(V) > 1) and (V[Length(V)] = '+') then
    begin
      V := Copy(V, 1, Length(V) - 1);
      Valid := IsPackageVersion(V);
      Result := Valid and (XsltComparePackageVersions(Version, V) >= 0);
    end
    else
    begin
      Valid := IsPackageVersion(V);
      Result := Valid and (XsltComparePackageVersions(Version, V) = 0);
    end;
  end
  else if (N = 2) and (Parts[0] = 'to') then
    Result := VersionAtMost(Version, Parts[1], Valid)
  else if (N = 3) and (Parts[1] = 'to') then
  begin
    Result := VersionAtMost(Version, Parts[2], Valid);
    Valid := Valid and IsPackageVersion(Parts[0]);
    Result := Valid and Result and (XsltComparePackageVersions(Version, Parts[0]) >= 0);
  end;
end;

{ whether Range is a list of version ranges separated by commas (XSLT
  3.0 3.5.1) and Version is in one of them }
function VersionInRange(const Version, Range: TLandrixXmlUtf8; out Valid: Boolean): Boolean;
var
  I, Start: Integer;
  One, List: Boolean;
begin
  Result := False;
  Valid := True;
  Start := 1;
  { "*" stands alone, not in a list }
  List := Pos8(',', Range) > 0;
  for I := 1 to Length(Range) + 1 do
    if (I > Length(Range)) or (Range[I] = ',') then
    begin
      if VersionInOneRange(Version, Copy(Range, Start, I - Start), One) then
        Result := True;
      if List and (Trim8(Copy(Range, Start, I - Start)) = '*') then
        One := False;
      if not One then
      begin
        Valid := False;
        Result := False;
        Exit;
      end;
      Start := I + 1;
    end;
end;

function XsltIsPackageVersion(const Value: TLandrixXmlUtf8): Boolean;
begin
  Result := IsPackageVersion(Value);
end;

{ --- packages: reading, linking, compiling ------------------------------------ }


procedure XsltPackageIdentity(Tree: TLandrixXmlXPathTree; const BaseUri: TLandrixXmlUtf8;
  out Name, Version: TLandrixXmlUtf8);
var
  C: TCompiler;
  M: TModule;
  E: Integer;
  V: TLandrixXmlUtf8;
begin
  Name := '';
  Version := '';
  C := TCompiler.Create(nil, False);
  try
    { the static evaluation of a shadow attribute needs a compiled
      stylesheet (function-available()) }
    C.FC := TXsltCompiled.Create;
    C.FAll := C.FC;
    C.FTop := C;
    M := TModule.Create;
    M.Tree := Tree;
    M.Uri := BaseUri;
    C.FModules.Add(M);
    E := Tree.DocumentElement;
    if (E < 0) or not C.IsXsl(M, E, 'package') then
      C.Fail(M, E, 'XTSE0150', 'the document element of a library package is no xsl:package');
    { the shadow attributes see no static variable (none is declared
      before the element's attributes) }
    if RawAttr(M, E, '_name', V) then
      Name := C.StaticAvt(M, E, V)
    else if RawAttr(M, E, 'name', V) then
      Name := V;
    Name := Trim8(Name);
    if RawAttr(M, E, '_package-version', V) then
      Version := C.StaticAvt(M, E, V)
    else if not RawAttr(M, E, 'package-version', Version) then
      Version := '1';
    Version := Trim8(Version);
    if not IsPackageVersion(Version) then
      C.Fail(M, E, 'XTSE0020', 'the package-version "' + LandrixXmlUtf8ToString(Version) + '" is no version number');
    if Name = '' then
      raise ELandrixXmlError.CreateCode(xecInvalidArgument, 'XSLT: a library package needs a name');
  finally
    C.FC.Free;
    C.Free;
  end;
end;

procedure TCompiler.AddTemplate(T: TXsltTemplate);
begin
  FAll.Templates.Add(T);
  FOwnTemplates.Add(T);
end;

{ G is the package's own (and no xsl:override replaces it) or accepted
  from a package it uses (or an override of one) }
function TCompiler.GlobalVisible(G: TXsltGlobal): Boolean;
begin
  Result := G.IsField or G.IsGivenValue or
    ((G.Part = FPart) and not ((G.Slot < Length(FGlobalHidden)) and FGlobalHidden[G.Slot])) or
    ((G.Slot < Length(FGlobalAccepted)) and FGlobalAccepted[G.Slot]);
end;

{ the global variable a name refers to in the package, nil if none }
function TCompiler.VisibleGlobal(const Name: TLandrixXmlUtf8): TXsltGlobal;
var
  I: Integer;
begin
  for I := 0 to Integer(FAll.Globals.Count) - 1 do
  begin
    Result := TXsltGlobal(FAll.Globals[I]);
    if (Result.Name = Name) and not Result.Shadowed and GlobalVisible(Result) then
      Exit;
  end;
  Result := nil;
end;

{ whether a component with visibility Used in a used package may be
  accepted with visibility Accepted (XSLT 3.0 3.5.3.2, the table of the
  visibility in xsl:accept and in the used package): a public one as
  anything but abstract, a final one as private, final or hidden, an
  abstract one as abstract or hidden, a private one not at all }
function AcceptAllowed(const Used, Accepted: TLandrixXmlUtf8): Boolean;
begin
  if Used = 'public' then
    Result := Accepted <> 'abstract'
  else if Used = 'final' then
    Result := (Accepted = 'private') or (Accepted = 'final') or (Accepted = 'hidden')
  else if Used = 'abstract' then
    Result := (Accepted = 'abstract') or (Accepted = 'hidden')
  else
    Result := False;
end;

{ The visibility the component X of a used package, which has the
  visibility Used there, gets in the package whose xsl:accept elements are
  Tokens (see TCompiler.AcceptComponents). Explicit: the token that names
  it (nil if none), whose visibility may be one not allowed (XTSE3040). }
function AcceptedVisibility(X: TPackageComponent; const Used: TLandrixXmlUtf8; Tokens: TObjectList;
  out Explicit: TExposeToken): TLandrixXmlUtf8;
var
  K: Integer;
  Tok: TExposeToken;
  Partial, All: TLandrixXmlUtf8;
begin
  Explicit := nil;
  Partial := '';
  All := '';
  if X.Kind <> 'P' then
    for K := 0 to Integer(Tokens.Count) - 1 do
    begin
      Tok := TExposeToken(Tokens[K]);
      if not TokenMatches(Tok, X) then
        Continue;
      if Tok.Test = 0 then
      begin
        Tok.Matched := True;
        Explicit := Tok;
      end
      else if AcceptAllowed(Used, Tok.Visibility) then
      begin
        if Tok.Test = 2 then
          All := Tok.Visibility
        else
          Partial := Tok.Visibility;
      end;
    end;
  if X.Kind = 'P' then
  begin
    { of the package that declares it only: not passed on by one that uses
      it, as other public components }
    if Used = 'public' then
      Result := 'private'
    else
      Result := 'hidden';
  end
  else if Explicit <> nil then
    Result := Explicit.Visibility
  else if Partial <> '' then
    Result := Partial
  else if All <> '' then
    Result := All
  else if (Used = 'public') or (Used = 'final') then
    Result := 'private'
  else
    Result := 'hidden';
end;

{ the key of an override (as ComponentKey) }
function OverrideKey(O: TOverride): TLandrixXmlUtf8;
begin
  Result := O.Kind + O.Clark;
  if O.Kind = 'F' then
    Result := Result + '#' + LandrixXmlStringToUtf8(IntToStr(O.Arity));
end;

{ Whether the override O that reached this instance (FEnvDirect,
  FEnvForwarded) is for its component of O's name: always one for its own
  xsl:use-package; one passed on only if the package that uses the
  instance accepted the component from it, and that package's own one is
  replaced by O in turn (XSLT 3.0 3.5.3.5: another component of the name,
  private or hidden there, stays. Saxon difference:
  override-hidden-component) }
function TCompiler.OverrideApplies(O: TOverride): Boolean;
var
  X: TPackageComponent;
  Tokens: TObjectList;
  Tok: TExposeToken;
  Own: TDecl;
  Key, V: TLandrixXmlUtf8;
  C: TCompiler;
  I: Integer;
begin
  Result := FEnvDirect.IndexOf(O) >= 0;
  if Result then
    Exit;
  Key := OverrideKey(O);
  Own := OwnDecl(Key);
  X := TPackageComponent.Create;
  try
    X.Kind := O.Kind;
    X.Arity := O.Arity;
    I := Pos8('}', O.Clark);
    X.Uri := Copy(O.Clark, 2, I - 2);
    X.Local := Copy(O.Clark, I + 1, MaxInt);
    if Own <> nil then
    begin
      X.Decl := Own;
      if IsXsl(Own.Module, Own.Element, 'param') then
        X.Kind := 'P'
      else if Attr(Own.Module, Own.Element, 'visibility', V) then
        X.Declared := Trim8(V);
      Tokens := TObjectList.Create;
      try
        if FPackage then
          for I := 0 to Integer(FDecls.Count) - 1 do
            if not TDecl(FDecls[I]).Simplified and IsXsl(TDecl(FDecls[I]).Module, TDecl(FDecls[I]).Element,
              'expose') then
              ParseExpose(TDecl(FDecls[I]), Tokens);
        SetVisibility(X, Tokens);
      finally
        Tokens.Free;
      end;
    end
    else
      for I := 0 to Integer(FAccepted.Count) - 1 do
        if ComponentKey(TPackageComponent(FAccepted[I])) = Key then
        begin
          X.Kind := TPackageComponent(FAccepted[I]).Kind;
          X.Visibility := TPackageComponent(FAccepted[I]).Visibility;
        end;
    C := Self;
    repeat
      if X.Visibility = '' then
        Exit;
      X.Visibility := AcceptedVisibility(X, X.Visibility, TObjectList(C.FUser.FAcceptTokens[C.FUserIndex]), Tok);
      if X.Visibility = 'hidden' then
        Exit;
      C := C.FUser;
    until C.FEnvDirect.IndexOf(O) >= 0;
    Result := True;
  finally
    X.Free;
  end;
end;

{ the override that finally replaces what O replaces: O, or the one
  that replaces O's declaration in turn in O's provider (given by the
  package that uses the provider, or passed on to the provider because
  that package accepted the declaration from it), and so on }
function OverrideChainEnd(O: TOverride): TOverride;
var
  I: Integer;
  Found: TOverride;
  E: TOverride;
  P: TCompiler;
begin
  Result := O;
  repeat
    Found := nil;
    P := TCompiler(Result.Provider);
    for I := 0 to Integer(P.FEnvDirect.Count) + Integer(P.FEnvForwarded.Count) - 1 do
    begin
      if I < P.FEnvDirect.Count then
        E := TOverride(P.FEnvDirect[I])
      else
        E := TOverride(P.FEnvForwarded[I - Integer(P.FEnvDirect.Count)]);
      if (E <> Result) and (E.Kind = Result.Kind) and (E.Clark = Result.Clark) and (E.Arity = Result.Arity) and
        P.OverrideApplies(E) then
        Found := E;
    end;
    if Found <> nil then
      Result := Found;
  until Found = nil;
end;

{ the override of the provider whose xsl:original name is Name, nil if
  none }
function OriginalNamed(C: TCompiler; const Name: TLandrixXmlUtf8): TOverride;
var
  I: Integer;
begin
  for I := 0 to Integer(C.FOverrides.Count) - 1 do
  begin
    Result := TOverride(C.FOverrides[I]);
    if Result.OriginalName = Name then
      Exit;
  end;
  Result := nil;
end;

{ the named template a name refers to in the package: one an override
  replaces it with, the overridden one (xsl:original), its own, an
  accepted one; nil if none }
function TCompiler.FindTemplate(const Name: TLandrixXmlUtf8): TXsltTemplate;
var
  I: Integer;
  O: TOverride;
begin
  if FReboundTemplates.Find(LandrixXmlUtf8ToKey(Name), I) then
  begin
    O := OverrideChainEnd(TOverride(FReboundTemplates.Objects[I]));
    Result := TCompiler(O.Provider).FC.FindNamedTemplate(O.Clark);
    Exit;
  end;
  if Copy(Name, 1, 10) = '#original:' then
  begin
    Result := nil;
    O := OriginalNamed(Self, Name);
    if O = nil then
      Exit;
    if O.OriginalOwner <> nil then
      Result := TCompiler(O.OriginalOwner).FC.FindNamedTemplate(O.Clark)
    else
      Result := TXsltTemplate(O.Original);
    Exit;
  end;
  Result := FC.FindNamedTemplate(Name);
  if (Result = nil) and FAcceptedTemplates.Find(LandrixXmlUtf8ToKey(Name), I) then
    Result := TXsltTemplate(FAcceptedTemplates.Objects[I]);
end;

{ the declarations of the attribute set a name refers to in the package
  (as FindTemplate) }
function TCompiler.FindSet(const Name: TLandrixXmlUtf8): TList;
var
  I: Integer;
  O: TOverride;
begin
  if FReboundSets.Find(LandrixXmlUtf8ToKey(Name), I) then
  begin
    O := OverrideChainEnd(TOverride(FReboundSets.Objects[I]));
    Result := TCompiler(O.Provider).FC.FindAttributeSet(O.Clark);
    Exit;
  end;
  if Copy(Name, 1, 10) = '#original:' then
  begin
    Result := nil;
    O := OriginalNamed(Self, Name);
    if O = nil then
      Exit;
    if O.OriginalOwner <> nil then
      Result := TCompiler(O.OriginalOwner).FC.FindAttributeSet(O.Clark)
    else
      Result := TList(O.Original);
    Exit;
  end;
  Result := FC.FindAttributeSet(Name);
  if (Result = nil) and FAcceptedSets.Find(LandrixXmlUtf8ToKey(Name), I) then
    Result := TList(FAcceptedSets.Objects[I]);
end;

{ Reads the package's principal module Tree (its URI BaseUri; owned for a
  library package), the modules it includes and imports (use-when, static
  variables) and its declarations, then the packages it uses. }
procedure TCompiler.ReadPackage(Tree: TLandrixXmlXPathTree; const BaseUri: TLandrixXmlUtf8);
begin
  FMain := TModule.Create;
  FMain.Xslt40 := FXslt40;
  FMain.Tree := Tree;
  FMain.Owned := FLibIndex >= 0;
  FMain.Uri := BaseUri;
  FMain.Index := 0;
  FModules.Add(FMain);
  { the stylesheet level of the principal module }
  SetLength(FLevelOpen, 1);
  FLevelOpen[0] := True;
  FLevel := 0;
  ReadBefore(FMain.Uri, False);
  CheckRoot(FMain);
  CheckModule(FMain);
  CheckPackageRoot(FMain);
  Collect(FMain);
  FMainPrecedence := FTop.FNextPrecedence - 1;
  ReadUses;
  if FXslt40 then
    DeclareTypes;
end;

{ the Clark name of the named type Name: without a prefix in the default
  namespace for elements and types }
function TCompiler.TypeName(M: TModule; E: Integer; const Name: TLandrixXmlUtf8): TLandrixXmlUtf8;
var
  Uri: TLandrixXmlUtf8;
begin
  Result := QNameToClark(M, E, Name, False);
  if (Copy(Result, 1, 1) <> '{') and (Copy(Trim8(Name), 1, 2) <> 'Q{') then
  begin
    { XSLT 4.0 5.1.2.1: with ##any the default namespace for types is that
      of XML Schema }
    Uri := XPathDefaultNamespace(M, E);
    if Uri = '##any' then
      Uri := 'http://www.w3.org/2001/XMLSchema';
    Result := XsltClarkOf(Uri, Result);
  end;
end;

{ The type T declares (XSLT 4.0 5.4.1 and 5.4.2.3), when a type or an
  expression first refers to it: XTSE4035 for an item type that refers to
  itself, XTSE4055 for a record type that extends itself or no labeled
  record type. The fields of a record type: DeclareFields. }
procedure TCompiler.ResolveType(T: TXsltNamedType);
var
  D: TDecl;
  M: TModule;
  V, Uri: TLandrixXmlUtf8;
  Def: TXsltRecordDef;
  Base: TLandrixXmlXPathSequenceType;
  I: Integer;

  procedure Bad(const Msg: string);
  begin
    if T.IsRecord then
      Fail(M, D.Element, 'XTSE4055', Msg)
    else
      Fail(M, D.Element, 'XTSE4035', Msg);
  end;

begin
  if T.State = 2 then
    Exit;
  D := TDecl(T.Decl);
  M := D.Module;
  if T.State = 1 then
    Bad('the type ' + LandrixXmlUtf8ToString(T.Clark) + ' refers to itself');
  T.State := 1;
  if not T.IsRecord then
  begin
    if HasContent(M, D.Element) then
      Fail(M, D.Element, 'XTSE0260', 'xsl:item-type must be empty');
    ParseTypeText(M, D.Element, ReqAttr(M, D.Element, 'as'), nil, T.Resolved);
    if (T.Resolved.Kind = xtkEmpty) or (T.Resolved.Occurrence <> xocOne) then
      Fail(M, D.Element, 'XPST0003', 'the attribute as of xsl:item-type is an item type');
    T.State := 2;
    Exit;
  end;
  Def := TXsltRecordDef.Create;
  FAll.Records.Add(Def);
  T.Def := Def;
  Def.Decl := D;
  Base := LandrixXmlXPathParseSequenceType('item()', nil);
  if Attr(M, D.Element, 'extends', V) then
  begin
    { a name, no other type }
    TypeName(M, D.Element, V);
    try
      ParseTypeText(M, D.Element, V, nil, Base);
    except
      on E: ELandrixXmlXPathError do
      begin
        if E.XPathCode = 'XPST0051' then
          Bad('extends="' + LandrixXmlUtf8ToString(V) + '" is no known type');
        raise;
      end;
    end;
    if (Base.Kind <> xtkRecord) or (Base.Parts <> nil) or (Base.LocalName = '') then
      Bad('extends="' + LandrixXmlUtf8ToString(V) + '" is no labeled record type');
    for I := 0 to Integer(FAll.Records.Count) - 1 do
      if (Base.ContentType <> '') and (TXsltRecordDef(FAll.Records[I]).TypeRef.ContentType = Base.ContentType) then
        Def.Base := TXsltRecordDef(FAll.Records[I]);
  end;
  Uri := '';
  V := T.Clark;
  if Copy(V, 1, 1) = '{' then
  begin
    I := Pos8('}', V);
    Uri := Copy(V, 2, I - 2);
    V := Copy(V, I + 1, MaxInt);
  end;
  Def.Name(Uri, V, Base);
  T.Resolved := Def.TypeRef;
  T.State := 2;
end;

{ The fields of the record type Def of the package (XSLT 4.0 5.4.2): those
  of the type it extends first, a fixed one of them possibly declared
  again. XTSE0010 for other content and a fixed field without an initial
  value, XTSE0020 for a name that is no NCName, XTSE4050 for a name used
  twice, XTSE4055 for the type of a fixed field declared again that is not
  within the one it had. }
procedure TCompiler.DeclareFields(Def: TXsltRecordDef);
var
  D, FieldDecl: TDecl;
  M: TModule;
  Names: TLandrixXmlUtf8Array;
  Types: array of TLandrixXmlXPathSequenceType;
  T: TLandrixXmlXPathSequenceType;
  Declared: array of Boolean;
  C, F, I, N: Integer;
  V, Name, Uri: TLandrixXmlUtf8;
  Local, Fields: string;
  Fixed, Initial: Boolean;
  Ctx: TLandrixXmlXPathStaticContext;
begin
  if Def.Ready then
    Exit;
  Def.Ready := True;
  D := TDecl(Def.Decl);
  M := D.Module;
  Names := nil;
  Types := nil;
  Declared := nil;
  if Def.Base <> nil then
  begin
    DeclareFields(TXsltRecordDef(Def.Base));
    T := Def.Base.Fields;
  end
  else
  begin
    T := LandrixXmlXPathParseSequenceType('item()', nil);
    { one of the library }
    if Attr(M, D.Element, 'extends', V) then
    begin
      ParseTypeText(M, D.Element, V, nil, T);
      I := 1;
      while LandrixXmlXPathRecordType(I, Local, Fields) and (LandrixXmlStringToUtf8(Local) <> T.LocalName) do
        Inc(I);
      Ctx := TLandrixXmlXPathStaticContext.Create;
      try
        Ctx.Profile := FProfile;
        T := LandrixXmlXPathParseSequenceType(LandrixXmlStringToUtf8(Fields), Ctx);
      finally
        Ctx.Free;
      end;
    end;
  end;
  N := 0;
  if T.Kind = xtkRecord then
    N := LandrixXmlXPathTypePartCount(T) div 2;
  SetLength(Names, N);
  SetLength(Types, N);
  SetLength(Declared, N);
  SetLength(Def.Fixed, N);
  SetLength(Def.Initial, N);
  SetLength(Def.ValueNames, N);
  for F := 0 to N - 1 do
  begin
    Names[F] := LandrixXmlXPathTypePart(T, 2 * F).LocalName;
    Types[F] := LandrixXmlXPathTypePart(T, 2 * F + 1);
    Declared[F] := False;
    Def.Fixed[F] := (Def.Base <> nil) and Def.Base.Fixed[F];
    Def.Initial[F] := (Def.Base <> nil) and Def.Base.Initial[F];
    if Def.Initial[F] then
      Def.ValueNames[F] := TXsltRecordDef(Def.Base).ValueNames[F];
  end;
  C := M.Tree.FirstChild(D.Element);
  while C >= 0 do
  begin
    if (M.Tree.Kind[C] = xnkText) and (Trim8(M.Tree.ValueUtf8(C)) <> '') then
      Fail(M, D.Element, 'XTSE0010', 'xsl:record-type has no text content')
    else if (M.Tree.Kind[C] = xnkElement) and not IsXsl(M, C, 'field') then
      Fail(M, C, 'XTSE0010', DisplayName(M, C) + ' is not allowed in xsl:record-type')
    else if M.Tree.Kind[C] = xnkElement then
    begin
      Name := Trim8(ReqAttr(M, C, 'name'));
      if not IsNCName8(Name) then
        Fail(M, C, 'XTSE0020', 'the name of a field is an NCName, not "' + LandrixXmlUtf8ToString(Name) + '"');
      Fixed := YesNoAttr(M, C, 'fixed');
      Initial := Attr(M, C, 'select', V) or HasContent(M, C);
      if Fixed and not Initial then
        Fail(M, C, 'XTSE0010', 'the fixed field ' + LandrixXmlUtf8ToString(Name) + ' needs an initial value');
      F := 0;
      while (F < N) and (Names[F] <> Name) do
        Inc(F);
      if (F < N) and (Declared[F] or not Fixed or not Def.Fixed[F]) then
        Fail(M, C, 'XTSE4050', 'the record type has two fields ' + LandrixXmlUtf8ToString(Name));
      if F = N then
      begin
        Inc(N);
        SetLength(Names, N);
        SetLength(Types, N);
        SetLength(Declared, N);
        SetLength(Def.Fixed, N);
        SetLength(Def.Initial, N);
        SetLength(Def.ValueNames, N);
        Names[F] := Name;
        if not BindingType(M, C, nil, Types[F]) then
          Types[F] := LandrixXmlXPathParseSequenceType('item()*', nil);
      end
      else if Attr(M, C, 'as', V) then
      begin
        BindingType(M, C, nil, T);
        if not LandrixXmlXPathTypeWithin(T, Types[F]) then
          Fail(M, C, 'XTSE4055', 'the type of the field ' + LandrixXmlUtf8ToString(Name) + ' is not within that ' +
            'of the field it declares again');
        Types[F] := T;
      end;
      Declared[F] := True;
      Def.Fixed[F] := Fixed;
      Def.Initial[F] := Initial;
      Def.ValueNames[F] := '';
      if Initial then
      begin
        Inc(FTop.FFieldCount);
        Uri := XsltClarkOf(XsltInternalNamespace, 'field' + LandrixXmlStringToUtf8(IntToStr(FTop.FFieldCount)));
        Def.ValueNames[F] := Uri;
        FieldDecl := TDecl.Create;
        FFieldDecls.Add(FieldDecl);
        FieldDecl.Module := M;
        FieldDecl.Element := C;
        FieldDecl.Precedence := D.Precedence;
        FieldDecl.Order := D.Order;
        SetLength(FFieldNames, FFieldDecls.Count);
        FFieldNames[High(FFieldNames)] := Uri;
      end;
    end;
    C := M.Tree.NextSibling[C];
  end;
  Def.Fields := LandrixXmlXPathSimpleRecord(Names, Types);
  Def.HasWhere := Attr(M, D.Element, 'where', V);
end;

{ The constructor function of the record type T (XSLT 4.0 5.4.2.2) as an
  xsl:function in a module of its own, after the declarations of the
  package: a parameter for each field that is not fixed, of the type of
  the field, its default the hidden global with the initial value; the
  body a map, which the result type makes a record }
procedure TCompiler.DeclareConstructor(T: TXsltNamedType);
var
  D, Fn: TDecl;
  M: TModule;
  Tree: TLandrixXmlXPathTree;
  F, I: Integer;
  V, Name, Text: TLandrixXmlUtf8;
  FieldType: TXsltNamedType;

  procedure Start(const Local: TLandrixXmlUtf8);
  begin
    Tree.BuildStartElement(XsltNamespace, 'xsl', Local);
  end;

  procedure Put(const Local, Value: TLandrixXmlUtf8);
  begin
    Tree.BuildAttribute('', '', Local, Value);
  end;

  { a Clark name as an EQName }
  function QName(const Clark: TLandrixXmlUtf8): TLandrixXmlUtf8;
  begin
    if Copy(Clark, 1, 1) = '{' then
      Result := 'Q' + Clark
    else
      Result := 'Q{}' + Clark;
  end;

begin
  D := TDecl(T.Decl);
  if Attr(D.Module, D.Element, 'constructor', V) and not YesNoAttr(D.Module, D.Element, 'constructor') then
    Exit;
  M := TModule.Create;
  FConstructorModules.Add(M);
  M.Xslt40 := True;
  M.Types := FC.Types;
  M.Uri := D.Module.Uri;
  M.Index := D.Module.Index;
  Tree := TLandrixXmlXPathTree.Create;
  M.Tree := Tree;
  M.Owned := True;
  Tree.BeginBuild(True);
  Start('stylesheet');
  Put('version', '4.0');
  Start('function');
  Put('name', QName(T.Clark));
  Put('as', QName(T.Clark));
  if (T.Visibility = 'public') or Attr(D.Module, D.Element, 'visibility', V) then
    Put('visibility', T.Visibility);
  Text := '';
  for F := 0 to LandrixXmlXPathTypePartCount(T.Def.Fields) div 2 - 1 do
  begin
    if T.Def.Fixed[F] then
      Continue;
    Name := LandrixXmlXPathTypePart(T.Def.Fields, 2 * F).LocalName;
    { the type of the field under a name of its own }
    Inc(FTop.FFieldCount);
    FieldType := FC.Types.Add(XsltClarkOf(XsltInternalNamespace, 'type' +
      LandrixXmlStringToUtf8(IntToStr(FTop.FFieldCount))));
    FieldType.Resolved := LandrixXmlXPathTypePart(T.Def.Fields, 2 * F + 1);
    FieldType.State := 2;
    Start('param');
    Put('name', Name);
    Put('as', QName(FieldType.Clark));
    if T.Def.Initial[F] then
    begin
      Put('required', 'no');
      Put('select', '$' + QName(T.Def.ValueNames[F]));
    end;
    Tree.BuildEndElement;
    if Text <> '' then
      Text := Text + ', ';
    Text := Text + '''' + Name + ''': $' + Name;
  end;
  Start('sequence');
  Put('select', 'map{' + Text + '}');
  Tree.BuildEndElement;
  Tree.BuildEndElement;
  Tree.BuildEndElement;
  Tree.EndBuild;
  Tree.BaseUri := M.Uri;
  SetLength(M.Lines, Tree.Count);
  SetLength(M.Columns, Tree.Count);
  for I := 0 to Tree.Count - 1 do
  begin
    M.Lines[I] := D.Module.LineOf(D.Element);
    M.Columns[I] := D.Module.ColumnOf(D.Element);
  end;
  Fn := TDecl.Create;
  FDecls.Add(Fn);
  Fn.Module := M;
  Fn.Element := Tree.FirstChild(Tree.DocumentElement);
  Fn.Precedence := D.Precedence;
  Fn.Order := D.Order;
  Fn.RecordType := T;
end;

{ The types of the packages it uses that are visible in the package (XSLT
  4.0 3.4.7): the public ones, private here unless an xsl:accept says
  otherwise. Its errors, and those for a name the package has already, are
  reported by AcceptComponents. }
procedure TCompiler.AcceptTypes;
var
  I, J: Integer;
  U: TCompiler;
  T, Own: TXsltNamedType;
  X: TPackageComponent;
  Tok: TExposeToken;
  Vis: TLandrixXmlUtf8;
begin
  for I := 0 to Integer(FUses.Count) - 1 do
  begin
    U := TCompiler(FUses[I]);
    for J := 0 to U.FC.Types.Count - 1 do
    begin
      T := U.FC.Types.Items[J];
      if (T.Visibility <> 'public') or (FC.Types.Find(T.Clark) <> nil) then
        Continue;
      X := TPackageComponent.Create;
      try
        if T.IsRecord then
          X.Kind := 'R'
        else
          X.Kind := 'I';
        X.Arity := -1;
        X.Uri := '';
        X.Local := T.Clark;
        if Copy(T.Clark, 1, 1) = '{' then
        begin
          X.Uri := Copy(T.Clark, 2, Pos8('}', T.Clark) - 2);
          X.Local := Copy(T.Clark, Pos8('}', T.Clark) + 1, MaxInt);
        end;
        Vis := AcceptedVisibility(X, 'public', TObjectList(FAcceptTokens[I]), Tok);
      finally
        X.Free;
      end;
      if Vis = 'hidden' then
        Continue;
      Own := FC.Types.Add(T.Clark);
      Own.Resolved := T.Resolved;
      Own.IsRecord := T.IsRecord;
      Own.Def := T.Def;
      Own.State := 2;
      Own.Visibility := 'private';
      if (Vis = 'public') or (Vis = 'final') then
        Own.Visibility := 'public';
    end;
  end;
end;

{ The named types of the package (XSLT 4.0 5.4), when its modules and the
  packages it uses are read: the declaration with the highest import
  precedence of each name (XTSE4030 for two, and for a name in a reserved
  namespace), then the types themselves, the fields and the constructor
  functions of the record types }
procedure TCompiler.DeclareTypes;
var
  I: Integer;
  D: TDecl;
  M: TModule;
  Clark, V: TLandrixXmlUtf8;
  T: TXsltNamedType;
  Tokens: TObjectList;
  P: TPackageComponent;
begin
  for I := 0 to Integer(FModules.Count) - 1 do
    TModule(FModules[I]).Types := FC.Types;
  FC.Types.OnResolve := ResolveType;
  for I := 0 to Integer(FDecls.Count) - 1 do
  begin
    D := TDecl(FDecls[I]);
    M := D.Module;
    if D.Simplified or not (IsXsl(M, D.Element, 'item-type') or IsXsl(M, D.Element, 'record-type')) then
      Continue;
    Clark := TypeName(M, D.Element, ReqAttr(M, D.Element, 'name'));
    if (Copy(Clark, 1, 1) = '{') and ReservedNamespace(Copy(Clark, 2, Pos8('}', Clark) - 2)) then
      Fail(M, D.Element, 'XTSE4030', 'the type ' + LandrixXmlUtf8ToString(Clark) + ' is in a reserved namespace');
    T := FC.Types.Find(Clark);
    if T = nil then
    begin
      T := FC.Types.Add(Clark);
      FOwnTypes.Add(T);
    end
    else if TDecl(T.Decl).Precedence = D.Precedence then
    begin
      T.Duplicate := D;
      Continue;
    end
    else if TDecl(T.Decl).Precedence > D.Precedence then
      Continue;
    T.Decl := D;
    T.Duplicate := nil;
    T.IsRecord := IsXsl(M, D.Element, 'record-type');
  end;
  if FOwnTypes.Count > 0 then
  begin
    Tokens := TObjectList.Create;
    P := TPackageComponent.Create;
    try
      if FPackage then
        for I := 0 to Integer(FDecls.Count) - 1 do
          if not TDecl(FDecls[I]).Simplified and IsXsl(TDecl(FDecls[I]).Module, TDecl(FDecls[I]).Element, 'expose') then
            ParseExpose(TDecl(FDecls[I]), Tokens);
      for I := 0 to Integer(FOwnTypes.Count) - 1 do
      begin
        T := TXsltNamedType(FOwnTypes[I]);
        D := TDecl(T.Decl);
        M := D.Module;
        if T.Duplicate <> nil then
          Fail(TDecl(T.Duplicate).Module, TDecl(T.Duplicate).Element, 'XTSE4030', 'the type ' +
            LandrixXmlUtf8ToString(T.Clark) + ' is declared twice');
        P.Declared := '';
        P.Explicit := '';
        if Attr(M, D.Element, 'visibility', V) then
        begin
          P.Declared := Trim8(V);
          if (P.Declared <> 'public') and (P.Declared <> 'private') then
            Fail(M, D.Element, 'XTSE0020', 'the visibility of a type is public or private, not "' +
              LandrixXmlUtf8ToString(P.Declared) + '"');
        end;
        P.Kind := 'I';
        if T.IsRecord then
          P.Kind := 'R';
        P.Arity := -1;
        P.Uri := '';
        P.Local := T.Clark;
        if Copy(T.Clark, 1, 1) = '{' then
        begin
          P.Uri := Copy(T.Clark, 2, Pos8('}', T.Clark) - 2);
          P.Local := Copy(T.Clark, Pos8('}', T.Clark) + 1, MaxInt);
        end;
        SetVisibility(P, Tokens);
        T.Visibility := 'private';
        if (P.Visibility = 'public') or (P.Visibility = 'final') then
          T.Visibility := 'public';
      end;
    finally
      P.Free;
      Tokens.Free;
    end;
  end;
  AcceptTypes;
  for I := 0 to Integer(FOwnTypes.Count) - 1 do
    ResolveType(TXsltNamedType(FOwnTypes[I]));
  for I := 0 to Integer(FOwnTypes.Count) - 1 do
    if TXsltNamedType(FOwnTypes[I]).IsRecord then
      DeclareFields(TXsltNamedType(FOwnTypes[I]).Def);
  for I := 0 to Integer(FOwnTypes.Count) - 1 do
    if TXsltNamedType(FOwnTypes[I]).IsRecord then
      DeclareConstructor(TXsltNamedType(FOwnTypes[I]));
end;

{ the expressions of the package's record types: the references to the
  initial values and the integrity constraint }
procedure TCompiler.CompileRecords;
var
  I, F: Integer;
  Def: TXsltRecordDef;
  D: TDecl;
begin
  for I := 0 to Integer(FOwnTypes.Count) - 1 do
  begin
    Def := TXsltNamedType(FOwnTypes[I]).Def;
    if Def = nil then
      Continue;
    D := TDecl(Def.Decl);
    SetLength(Def.Values, Length(Def.ValueNames));
    for F := 0 to Integer(Length(Def.Values)) - 1 do
    begin
      Def.Values[F] := nil;
      if Def.Initial[F] then
        Def.Values[F] := Compile(D.Module, D.Element, '$Q' + Def.ValueNames[F], nil);
    end;
    Def.Where := CompileAttr(D.Module, D.Element, 'where', nil);
  end;
end;

{ The library package xsl:use-package D names: of those with Name whose
  version is in Range the highest (XSLT 3.0 3.5.2 leaves the choice to
  the processor); XTSE0020 for a range that is none, XTSE3000 if no
  package matches. }
function TCompiler.FindLibraryPackage(D: TDecl; const Name, Range: TLandrixXmlUtf8): Integer;
var
  I, C, Pass: Integer;
  Valid: Boolean;
  Lib: TLandrixXmlXsltPackageLibrary;
  V: TLandrixXmlUtf8;
begin
  Result := -1;
  VersionInRange('1', Range, Valid);
  if not Valid then
    Fail(D.Module, D.Element, 'XTSE0020', 'the package-version "' + LandrixXmlUtf8ToString(Range) +
      '" of xsl:use-package is no version range');
  { XSLT 4.0 3.4.3: the xsl:package-location elements, then the library,
    then those with is-priority="no" }
  for Pass := 0 to 2 do
  begin
    Lib := FTop.FLibrary;
    if (Pass = 1) and (Lib <> nil) then
      for I := 0 to Lib.Count - 1 do
        if (Lib.Names[I] = Name) and VersionInRange(Lib.Versions[I], Range, Valid) and
          ((Result < 0) or (XsltComparePackageVersions(Lib.Versions[I], Lib.Versions[Result]) > 0)) then
          Result := I;
    C := -1;
    if FXslt40 and (Pass <> 1) then
      C := D.Module.Tree.FirstChild(D.Element);
    while (C >= 0) and (Result < 0) do
    begin
      if IsXsl(D.Module, C, 'package-location') and
        ((Attr(D.Module, C, 'is-priority', V) and not YesNoAttr(D.Module, C, 'is-priority')) = (Pass = 2)) then
        Result := LocatePackage(D, C, Name, Range);
      C := D.Module.Tree.NextSibling[C];
    end;
    if Result >= 0 then
      Exit;
  end;
  Fail(D.Module, D.Element, 'XTSE3000', 'no library package ' + LandrixXmlUtf8ToString(Name) + ' with a version in "' +
    LandrixXmlUtf8ToString(Range) + '"');
end;

function TCompiler.LibraryCount: Integer;
begin
  Result := 0;
  if FLibrary <> nil then
    Result := FLibrary.Count;
end;

function TCompiler.PackageName(LibIndex: Integer): TLandrixXmlUtf8;
begin
  if LibIndex < LibraryCount then
    Result := FLibrary.Names[LibIndex]
  else
    Result := FLocatedNames[LibIndex - LibraryCount];
end;

{ the static rules of the xsl:package-location E }
procedure TCompiler.CheckPackageLocation(M: TModule; E: Integer);
var
  V: TLandrixXmlUtf8;
begin
  if HasContent(M, E) then
    Fail(M, E, 'XTSE0260', 'xsl:package-location must be empty');
  ReqAttr(M, E, 'href');
  YesNoAttr(M, E, 'is-priority');
  if Attr(M, E, 'archive-type', V) and ((Trim8(V) <> 'zip') or not Attr(M, E, 'path-in-archive', V)) then
    Fail(M, E, 'XTSE3004', 'the archive-type of xsl:package-location is "zip", and only with path-in-archive');
end;

{ The package the xsl:package-location E of the xsl:use-package D leads
  to, read through the resolver as a stylesheet module; -1 if there is
  nothing. No archive is read: the entry of one is not found. }
function TCompiler.LocatePackage(D: TDecl; E: Integer; const Name, Range: TLandrixXmlUtf8): Integer;
var
  M: TModule;
  Uri, V, Found, Version, Text: TLandrixXmlUtf8;
  Content: TStream;
  Reader: TLandrixXmlReader;
  Tree: TLandrixXmlXPathTree;
  N: Integer;
  Valid: Boolean;
begin
  Result := -1;
  M := D.Module;
  if Attr(M, E, 'path-in-archive', V) then
    Exit;
  Content := nil;
  if not FResolver.Resolve(xrkStylesheet, StaticBase(M, E), Trim8(ReqAttr(M, E, 'href')), Uri, Content) then
    Exit;
  try
    if Attr(M, E, 'format', V) and (Trim8(V) <> 'xslt') then
      Fail(M, E, 'XTSE3002', 'packages of the format "' + LandrixXmlUtf8ToString(V) + '" are not read');
    N := 0;
    while (N < Integer(Length(FTop.FLocatedUris))) and ((Uri = '') or (FTop.FLocatedUris[N] <> Uri)) do
      Inc(N);
    if N = Integer(Length(FTop.FLocatedUris)) then
    begin
      Text := '';
      Reader := TLandrixXmlReader.Create;
      try
        Tree := TLandrixXmlXPathTree.Create;
        try
          try
            Reader.LoadFromStream(Content);
            if Reader.Input.Size > 0 then
            begin
              SetLength(Text, Reader.Input.Size);
              Move(Reader.Input.Data^, PAnsiChar(Text)^, Reader.Input.Size);
            end;
            Tree.LoadFromReader(Reader);
            Tree.BaseUri := Uri;
            XsltPackageIdentity(Tree, Uri, Found, Version);
          except
            on X: ELandrixXmlError do
            begin
              if X.Code = xecLimit then
                raise;
              Fail(M, E, 'XTSE3002', LandrixXmlUtf8ToString(Uri) + ' is no package: ' + X.Message);
            end;
          end;
        finally
          Tree.Free;
        end;
      finally
        Reader.Free;
      end;
      SetLength(FTop.FLocatedUris, N + 1);
      SetLength(FTop.FLocatedNames, N + 1);
      SetLength(FTop.FLocatedVersions, N + 1);
      SetLength(FTop.FLocatedContents, N + 1);
      FTop.FLocatedUris[N] := Uri;
      FTop.FLocatedNames[N] := Found;
      FTop.FLocatedVersions[N] := Version;
      FTop.FLocatedContents[N] := Text;
    end;
  finally
    Content.Free;
  end;
  if (FTop.FLocatedNames[N] <> Name) or not VersionInRange(FTop.FLocatedVersions[N], Range, Valid) then
    Fail(M, E, 'XTSE3003', LandrixXmlUtf8ToString(Uri) + ' is the package ' +
      LandrixXmlUtf8ToString(FTop.FLocatedNames[N]) + ' in version ' +
      LandrixXmlUtf8ToString(FTop.FLocatedVersions[N]));
  Result := FTop.LibraryCount + N;
end;

{ The children of the xsl:override E (XSLT 3.0 3.5.3.3): xsl:template,
  xsl:function, xsl:variable, xsl:param and xsl:attribute-set, else
  XTSE0010 (also xsl:mode: a mode is not overridden, 3.5.4). }
procedure TCompiler.CheckOverrideContent(M: TModule; E: Integer);
var
  C: Integer;
  L: TLandrixXmlUtf8;
begin
  C := M.Tree.FirstChild(E);
  while C >= 0 do
  begin
    if M.Tree.Kind[C] = xnkElement then
    begin
      L := M.Tree.LocalNameUtf8(C);
      if (M.Tree.NamespaceUriUtf8(C) <> XsltNamespace) or not ((L = 'template') or (L = 'function') or
        (L = 'variable') or (L = 'param') or (L = 'attribute-set')) then
        Fail(M, C, 'XTSE0010', DisplayName(M, C) + ' is not allowed in xsl:override');
    end
    else if (M.Tree.Kind[C] = xnkText) and (Trim8(M.Tree.ValueUtf8(C)) <> '') then
      Fail(M, E, 'XTSE0010', 'xsl:override has no text content');
    C := M.Tree.NextSibling[C];
  end;
end;

{ The kind letter (T, F, V also for a parameter, A), expanded name and
  arity (functions; else -1) of the named template, function, global
  variable or parameter or attribute set D; False for another
  declaration. }
function TCompiler.DeclNameOf(D: TDecl; out Kind, Clark: TLandrixXmlUtf8; out Arity: Integer): Boolean;
var
  M: TModule;
  Elem: TXsltElementId;
  V: TLandrixXmlUtf8;
begin
  Result := False;
  Kind := '';
  Clark := '';
  Arity := -1;
  M := D.Module;
  if D.Simplified or (M.Tree.NamespaceUriUtf8(D.Element) <> XsltNamespace) then
    Exit;
  Elem := XsltElementOf(M.Tree.LocalNameUtf8(D.Element), FXslt40);
  if (Elem = xelTemplate) and Attr(M, D.Element, 'name', V) then
  begin
    Kind := 'T';
    Clark := QNameToClark(M, D.Element, V, False);
  end
  else if (Elem = xelVariable) or (Elem = xelParam) then
  begin
    Kind := 'V';
    Clark := QNameToClark(M, D.Element, ReqAttr(M, D.Element, 'name'), False);
  end
  else if Elem = xelAttributeSet then
  begin
    Kind := 'A';
    Clark := QNameToClark(M, D.Element, ReqAttr(M, D.Element, 'name'), False);
  end
  else if Elem = xelFunction then
  begin
    Kind := 'F';
    Clark := QNameToClark(M, D.Element, Trim8(ReqAttr(M, D.Element, 'name')), False);
    Arity := FunctionArity(M, D.Element);
  end
  else
    Exit;
  Result := True;
end;

{ the key of a declaration for homonyms (as ComponentKey), '' for one
  without a name }
function TCompiler.DeclKey(D: TDecl): TLandrixXmlUtf8;
var
  Kind, Clark: TLandrixXmlUtf8;
  Arity: Integer;
begin
  Result := '';
  if not DeclNameOf(D, Kind, Clark, Arity) then
    Exit;
  Result := Kind + Clark;
  if Kind = 'F' then
    Result := Result + '#' + LandrixXmlStringToUtf8(IntToStr(Arity));
end;

{ the package's own declaration with the key of the highest import
  precedence, nil if none }
function TCompiler.OwnDecl(const Key: TLandrixXmlUtf8): TDecl;
var
  I: Integer;
  D: TDecl;
begin
  Result := nil;
  for I := 0 to Integer(FDecls.Count) - 1 do
  begin
    D := TDecl(FDecls[I]);
    if ((Result = nil) or (D.Precedence > Result.Precedence)) and (DeclKey(D) = Key) then
      Result := D;
  end;
end;

{ the override the declaration D of the package is (a named component,
  not the rules of a template rule), nil if none }
function TCompiler.OverrideOf(D: TDecl): TOverride;
var
  I: Integer;
begin
  if D.InOverride <> nil then
    for I := 0 to Integer(FOverrides.Count) - 1 do
    begin
      Result := TOverride(FOverrides[I]);
      if (Result.Decl = D) and (Result.Kind <> 'M') then
        Exit;
    end;
  Result := nil;
end;

{ an xsl:override of the xsl:use-package UseIndex has a declaration with
  the key (template rules do not replace their mode) }
function TCompiler.OverriddenAt(UseIndex: Integer; const Key: TLandrixXmlUtf8): Boolean;
var
  I: Integer;
begin
  Result := True;
  for I := 0 to Integer(FOverrides.Count) - 1 do
    if (TOverride(FOverrides[I]).UseIndex = UseIndex) and (TOverride(FOverrides[I]).Kind <> 'M') and
      (OverrideKey(TOverride(FOverrides[I])) = Key) then
      Exit;
  Result := False;
end;

{ the modes the template rule E names in its mode attribute (the
  default mode at E when it has none, also for #default), each once;
  #all, #unnamed and the unnamed mode left out (XTSE3440, AddRules) }
function TCompiler.RuleModeNames(M: TModule; E: Integer): TLandrixXmlUtf8Array;
var
  W, B, Name: TLandrixXmlUtf8;
  I, J, Start: Integer;
  Seen: Boolean;
begin
  Result := nil;
  if not Attr(M, E, 'mode', W) then
    W := '#default';
  W := W + ' ';
  Start := 1;
  for I := 1 to Length(W) do
    if W[I] in [#9, #10, #13, ' '] then
    begin
      B := Copy(W, Start, I - Start);
      Start := I + 1;
      if B = '' then
        Continue;
      if B = '#default' then
        Name := DefaultModeOf(M, E)
      else if (B[1] = '#') or not IsQName8(B) and (Copy(B, 1, 2) <> 'Q{') then
        Continue
      else
        Name := ModeName(M, E, B);
      if Name = '' then
        Continue;
      Seen := False;
      for J := 0 to Integer(Length(Result)) - 1 do
        if Result[J] = Name then
          Seen := True;
      if Seen then
        Continue;
      SetLength(Result, Length(Result) + 1);
      Result[High(Result)] := Name;
    end;
end;

{ The mode of the package U (its xsl:use-package has the xsl:override of
  the template rule D) that a template rule of D in the mode Name adds
  rules to (XSLT 3.0 3.5.4): its own named mode or one it accepted, of
  public visibility there. XTSE3440 for the unnamed mode (private),
  XTSE3058 if U has no such mode, XTSE3060 if it is not public (final or
  private) in U. }
function TCompiler.OverrideMode(D: TDecl; U: TCompiler; const Name: TLandrixXmlUtf8): TXsltMode;
var
  I: Integer;
  X: TPackageComponent;
  Vis: TLandrixXmlUtf8;
begin
  if Name = '' then
    Fail(D.Module, D.Element, 'XTSE3440', 'a template rule in xsl:override cannot be in the unnamed mode, ' +
      'which is private');
  Result := nil;
  Vis := '';
  for I := 0 to Integer(U.FExports.Count) - 1 do
  begin
    X := TPackageComponent(U.FExports[I]);
    if (X.Kind = 'M') and (XsltClarkOf(X.Uri, X.Local) = Name) then
    begin
      Result := X.Mode;
      Vis := X.Visibility;
    end;
  end;
  if Result = nil then
    for I := 0 to Integer(U.FAccepted.Count) - 1 do
    begin
      X := TPackageComponent(U.FAccepted[I]);
      if (X.Kind = 'M') and (XsltClarkOf(X.Uri, X.Local) = Name) then
      begin
        Result := TXsltMode(X.Target);
        Vis := X.Visibility;
      end;
    end;
  if Result = nil then
    Fail(D.Module, D.Element, 'XTSE3058', 'xsl:override has a template rule in the mode ' +
      LandrixXmlUtf8ToString(Name) + ', which is no mode of the package ' +
      LandrixXmlUtf8ToString(FTop.PackageName(U.FLibIndex)));
  if Vis <> 'public' then
    Fail(D.Module, D.Element, 'XTSE3060', 'xsl:override has a template rule in the mode ' +
      LandrixXmlUtf8ToString(Name) + ', which is ' + LandrixXmlUtf8ToString(Vis) + ' in the package ' +
      LandrixXmlUtf8ToString(FTop.PackageName(U.FLibIndex)));
end;

{ the mode is one the package accepts from a used package (not its own) }
function TCompiler.IsAcceptedMode(Mode: TXsltMode): Boolean;
var
  I: Integer;
begin
  Result := (Mode.Name <> '') and FC.AcceptedModes.Find(LandrixXmlUtf8ToKey(Mode.Name), I) and
    (FC.AcceptedModes.Objects[I] = Mode);
end;

{ XTSE3055: a declaration in an xsl:override with the key of another
  declaration of the package (any import precedence, another override
  too) }
procedure TCompiler.CheckOverrideHomonyms;
var
  I, J: Integer;
  D: TDecl;
  Key: TLandrixXmlUtf8;
begin
  if FOverrides.Count = 0 then
    Exit;
  for I := 0 to Integer(FDecls.Count) - 1 do
  begin
    D := TDecl(FDecls[I]);
    if D.InOverride = nil then
      Continue;
    Key := DeclKey(D);
    { a template rule without a name }
    if Key = '' then
      Continue;
    for J := 0 to Integer(FDecls.Count) - 1 do
      if (J <> I) and (DeclKey(TDecl(FDecls[J])) = Key) then
        Fail(D.Module, D.Element, 'XTSE3055', 'the package has another declaration of ' +
          LandrixXmlUtf8ToString(Copy(Key, 2, MaxInt)) + ', which xsl:override declares');
  end;
end;

constructor TGivenParam.Create;
begin
  inherited Create;
  Decl := TDecl.Create;
end;

destructor TGivenParam.Destroy;
begin
  Decl.Free;
  inherited Destroy;
end;

{ The xsl:with-param with which the package that uses this instance gives
  a value to its parameter Name (TGivenParam); nil if there is none }
function TCompiler.GivenFor(const Name: TLandrixXmlUtf8): TObject;
var
  I: Integer;
begin
  Result := nil;
  for I := 0 to Integer(FEnvGiven.Count) - 1 do
    if TGivenParam(FEnvGiven[I]).Name = Name then
      Result := TGivenParam(FEnvGiven[I]);
end;

{ An xsl:with-param E of the xsl:use-package D: added to ForUse }
procedure TCompiler.ReadGiven(D: TDecl; E: Integer; ForUse: TList);
var
  I, N: Integer;
  P: TGivenParam;
begin
  P := TGivenParam.Create;
  FGiven.Add(P);
  P.User := Self;
  P.Name := DeclName(D.Module, E, ReqAttr(D.Module, E, 'name'));
  if YesNoAttr(D.Module, E, 'tunnel') then
    Fail(D.Module, E, 'XTSE0020', 'a parameter of a package cannot be a tunnel parameter');
  for I := 0 to Integer(ForUse.Count) - 1 do
    if TGivenParam(ForUse[I]).Name = P.Name then
      Fail(D.Module, E, 'XTSE0670', 'two xsl:with-param with the name ' + LandrixXmlUtf8ToString(P.Name));
  Inc(FTop.FGivenCount);
  P.LocalName := 'given' + LandrixXmlStringToUtf8(IntToStr(FTop.FGivenCount));
  P.GlobalName := XsltClarkOf(XsltInternalNamespace, P.LocalName);
  P.Decl.Module := D.Module;
  P.Decl.Element := E;
  P.Decl.Precedence := D.Precedence;
  P.Decl.Order := D.Order;
  N := 0;
  I := D.Module.Tree.FirstChild(D.Module.Tree.Parent[D.Element]);
  while (I >= 0) and (I <> D.Element) do
  begin
    if IsXsl(D.Module, I, 'use-package') then
      Inc(N);
    I := D.Module.Tree.NextSibling[I];
  end;
  P.Statics := TStringList(D.Module.UseStatics[N]);
  ForUse.Add(P);
end;

{ The value the xsl:with-param Given of this package has for a static
  parameter: its select as a static expression (XTSE3012 if there is none
  or it is not static), converted to its type }
function TCompiler.GivenStatic(Given: TObject): TLandrixXmlXPathSequence;
var
  D: TDecl;
  V: TLandrixXmlUtf8;
  T: TLandrixXmlXPathSequenceType;
  Saved: TStringList;
begin
  Result := LandrixXmlXPathEmpty;
  D := TGivenParam(Given).Decl;
  TGivenParam(Given).IsStatic := True;
  if not Attr(D.Module, D.Element, 'select', V) then
    Fail(D.Module, D.Element, 'XTSE3012', 'the xsl:with-param for a static parameter needs a select attribute');
  { the static variables declared before the xsl:use-package }
  Saved := FStaticInForce;
  FStaticInForce := TGivenParam(Given).Statics;
  try
    try
      Result := StaticEvaluate(D.Module, D.Element, V, True);
    finally
      FStaticInForce := Saved;
    end;
  except
    on X: ELandrixXmlXsltError do
      if Copy(X.XPathCode, 1, 4) = 'XPST' then
        Fail(D.Module, D.Element, 'XTSE3012', 'the xsl:with-param for a static parameter needs a static ' +
          'expression: ' + X.Message)
      else
        raise;
  end;
  if Attr(D.Module, D.Element, 'as', V) and ParseTypeText(D.Module, D.Element, V, nil, T) then
    try
      Result := FUseWhenEvaluator.ConvertSequence(Result, T, '$' + LandrixXmlUtf8ToString(TGivenParam(Given).Name));
    except
      on X: ELandrixXmlXPathError do
        XPathFailed(D.Module, D.Element, X);
    end;
end;

{ The xsl:use-package declarations of the package (XSLT 3.0 3.5.2): each
  in the principal module's stylesheet level (XTSE3008), the tokens of
  its xsl:accept children read (FAcceptTokens), the content of its
  xsl:override children checked (a name an xsl:accept gives that a
  declaration in them has too is XTSE3051), its package found in the
  library and read as an instance: one of its own if there are
  overrides for it (XSLT 3.0 3.5.3.3: its declarations in xsl:override,
  and those overrides of the package that uses this one that replace a
  component this one does not declare itself, which may be one it
  accepted from the used package) or its xsl:with-param children give
  values to the package's parameters (XSLT 4.0 3.4.4). }
procedure TCompiler.ReadUses;
var
  I, C, O, J: Integer;
  D, A: TDecl;
  M: TModule;
  Name, Range, V, Kind, Clark, Key: TLandrixXmlUtf8;
  Tokens: TObjectList;
  OverrideAt: Integer;
  T: TExposeToken;
  Arity: Integer;
  Direct, Forwarded, Given: TList;
  Over: TOverride;
  OwnKeys: TXsltStringList;
  RuleModes: TLandrixXmlUtf8Array;
  K: Integer;
begin
  RuleModes := nil;
  Given := TList.Create;
  try
    for I := 0 to Integer(FDecls.Count) - 1 do
    begin
      D := TDecl(FDecls[I]);
      M := D.Module;
      if D.Simplified or not IsXsl(M, D.Element, 'use-package') then
        Continue;
      Name := Trim8(ReqAttr(M, D.Element, 'name'));
      if D.Precedence <> FMainPrecedence then
        Fail(M, D.Element, 'XTSE3008', 'xsl:use-package is in a module the principal module imports');
      Tokens := TObjectList.Create;
      FAcceptTokens.Add(Tokens);
      Given.Clear;
      OverrideAt := -1;
      C := M.Tree.FirstChild(D.Element);
      while C >= 0 do
      begin
        if IsXsl(M, C, 'accept') then
        begin
          A := TDecl.Create;
          FAcceptDecls.Add(A);
          A.Module := M;
          A.Element := C;
          A.Precedence := D.Precedence;
          if HasContent(M, C) then
            Fail(M, C, 'XTSE0260', 'xsl:accept must be empty');
          ParseExpose(A, Tokens);
        end
        else if IsXsl(M, C, 'override') then
        begin
          if OverrideAt < 0 then
            OverrideAt := C;
          CheckOverrideContent(M, C);
        end
        else if FXslt40 and IsXsl(M, C, 'package-location') then
          CheckPackageLocation(M, C)
        else if FXslt40 and IsXsl(M, C, 'with-param') then
          ReadGiven(D, C, Given)
        else if M.Tree.Kind[C] = xnkElement then
          Fail(M, C, 'XTSE0010', DisplayName(M, C) + ' is not allowed in xsl:use-package')
        else if (M.Tree.Kind[C] = xnkText) and (Trim8(M.Tree.ValueUtf8(C)) <> '') then
          Fail(M, D.Element, 'XTSE0010', 'xsl:use-package has no text content');
        C := M.Tree.NextSibling[C];
      end;
      if OverrideAt >= 0 then
      begin
        { XTSE3051: a name (no wildcard) of an xsl:accept that a declaration
          in an xsl:override of the same xsl:use-package has }
        C := M.Tree.FirstChild(D.Element);
        while C >= 0 do
        begin
          if IsXsl(M, C, 'override') then
          begin
            O := M.Tree.FirstChild(C);
            while O >= 0 do
            begin
              Kind := '';
              Arity := -1;
              if (M.Tree.Kind[O] = xnkElement) and (M.Tree.NamespaceUriUtf8(O) = XsltNamespace) and
                Attr(M, O, 'name', V) and (IsQName8(Trim8(V)) or IsEQName8(Trim8(V), FXslt40)) then
              begin
                if IsXsl(M, O, 'template') then
                  Kind := 'T'
                else if IsXsl(M, O, 'function') then
                begin
                  Kind := 'F';
                  Arity := FunctionArity(M, O);
                end
                else if IsXsl(M, O, 'variable') then
                  Kind := 'V'
                else if IsXsl(M, O, 'attribute-set') then
                  Kind := 'A'
                else if IsXsl(M, O, 'mode') then
                  Kind := 'M';
              end;
              if Kind <> '' then
              begin
                Clark := QNameToClark(M, O, Trim8(V), False);
                for J := 0 to Integer(Tokens.Count) - 1 do
                begin
                  T := TExposeToken(Tokens[J]);
                  if (T.Test = 0) and (Pos8(Kind, T.Kinds) > 0) and (XsltClarkOf(T.Uri, T.Local) = Clark) and
                    (T.Arity = Arity) then
                    Fail(T.Decl.Module, T.Decl.Element, 'XTSE3051', 'xsl:accept names ' +
                      LandrixXmlUtf8ToString(T.Text) + ', which the xsl:override of the same xsl:use-package declares');
                end;
              end;
              O := M.Tree.NextSibling[O];
            end;
          end;
          C := M.Tree.NextSibling[C];
        end;
      end;
      if not Attr(M, D.Element, 'package-version', Range) then
        Range := '*';
      Direct := TList.Create;
      Forwarded := TList.Create;
      try
        for J := 0 to Integer(FDecls.Count) - 1 do
        begin
          A := TDecl(FDecls[J]);
          if A.InOverride <> D then
            Continue;
          if DeclNameOf(A, Kind, Clark, Arity) then
          begin
            Over := TOverride.Create;
            FOverrides.Add(Over);
            Over.Kind := Kind;
            Over.Clark := Clark;
            Over.Arity := Arity;
            Over.Decl := A;
            Over.Provider := Self;
            Over.UseIndex := Integer(FUses.Count);
            Over.OriginalName := '#original:' + LandrixXmlStringToUtf8(IntToStr(FOverrides.Count - 1));
            Direct.Add(Over);
          end;
          { a template rule (XSLT 3.0 3.5.4): kind M per mode it names,
            which gives the instances it reaches keys of their own (the
            rules are added to the mode when the rule is compiled,
            AddRules) }
          if IsXsl(A.Module, A.Element, 'template') and Attr(A.Module, A.Element, 'match', V) then
          begin
            RuleModes := RuleModeNames(A.Module, A.Element);
            for K := 0 to Integer(Length(RuleModes)) - 1 do
            begin
              Over := TOverride.Create;
              FOverrides.Add(Over);
              Over.Kind := 'M';
              Over.Clark := RuleModes[K];
              Over.Arity := -1;
              Over.Decl := A;
              Over.Provider := Self;
              Over.UseIndex := Integer(FUses.Count);
              Direct.Add(Over);
            end;
          end;
        end;
        if Integer(FEnvDirect.Count) + Integer(FEnvForwarded.Count) > 0 then
        begin
          OwnKeys := TXsltStringList.Create;
          try
            OwnKeys.CaseSensitive := True;
            OwnKeys.Sorted := True;
            OwnKeys.Duplicates := dupIgnore;
            for J := 0 to Integer(FDecls.Count) - 1 do
            begin
              A := TDecl(FDecls[J]);
              Key := DeclKey(A);
              if Key <> '' then
                OwnKeys.Add(LandrixXmlUtf8ToKey(Key));
              { the package's own named modes: template rules for them stay
                here }
              if not A.Simplified and IsXsl(A.Module, A.Element, 'mode') and Attr(A.Module, A.Element, 'name', V) then
                OwnKeys.Add(LandrixXmlUtf8ToKey('M' + ModeName(A.Module, A.Element, V)));
            end;
            for J := 0 to Integer(FEnvDirect.Count) + Integer(FEnvForwarded.Count) - 1 do
            begin
              if J < FEnvDirect.Count then
                Over := TOverride(FEnvDirect[J])
              else
                Over := TOverride(FEnvForwarded[J - Integer(FEnvDirect.Count)]);
              if OwnKeys.IndexOf(LandrixXmlUtf8ToKey(OverrideKey(Over))) < 0 then
                Forwarded.Add(Over);
            end;
          finally
            OwnKeys.Free;
          end;
        end;
        Key := '';
        if Integer(Direct.Count) + Integer(Forwarded.Count) + Integer(Given.Count) > 0 then
        begin
          Inc(FTop.FOverrideCount);
          Key := '#' + LandrixXmlStringToUtf8(IntToStr(FTop.FOverrideCount));
        end;
        FUses.Add(Instantiate(FindLibraryPackage(D, Name, Range), Key, D, Direct, Forwarded, Given));
      finally
        Forwarded.Free;
        Direct.Free;
      end;
      FUseDecls.Add(D);
    end;
  finally
    Given.Free;
  end;
end;

const
  { the most package instances and declarations of library packages one
    stylesheet may have (xecLimit beyond) }
  XsltMaxPackageInstances = 1000;
  XsltMaxPackageDeclarations = 1000000;

{ The instance of library package LibIndex with the overrides OverrideKey
  (Direct and Forwarded, see FEnvDirect) and the parameter values Given
  for the use D: the one made already for the same package and overrides
  (OverrideKey: '' without any, else of this use alone), else a new one, read with
  ReadPackage. XTSE3005 for a package that depends on itself. }
function TCompiler.Instantiate(LibIndex: Integer; const OverrideKey: TLandrixXmlUtf8; D: TDecl;
  Direct, Forwarded, Given: TList): TCompiler;
var
  I, Located: Integer;
  C: TCompiler;
  Content, Base: TLandrixXmlUtf8;
  Tree: TLandrixXmlXPathTree;
begin
  for I := 0 to Integer(FTop.FReading.Count) - 1 do
    if TCompiler(FTop.FReading[I]).FLibIndex = LibIndex then
      Fail(D.Module, D.Element, 'XTSE3005', 'the package ' + LandrixXmlUtf8ToString(FTop.PackageName(LibIndex)) +
        ' depends on itself');
  for I := 0 to Integer(FTop.FInstances.Count) - 1 do
  begin
    Result := TCompiler(FTop.FInstances[I]);
    if (Result.FLibIndex = LibIndex) and (Result.FOverrideKey = OverrideKey) then
      Exit;
  end;
  { also the instances still being read (nested uses) }
  if FAll.Parts.Count >= XsltMaxPackageInstances then
    raise ELandrixXmlXsltError.CreateXslt(xecLimit, 'FOER0000', 'more than ' + IntToStr(XsltMaxPackageInstances) +
      ' package instances', D.Module.Uri, D.Module.LineOf(D.Element), D.Module.ColumnOf(D.Element));
  Located := LibIndex - FTop.LibraryCount;
  if Located < 0 then
    FTop.FLibrary.GetPackage(LibIndex, Content, Base)
  else
  begin
    Content := FTop.FLocatedContents[Located];
    Base := FTop.FLocatedUris[Located];
  end;
  C := TCompiler.Create(FResolver, FXslt40);
  try
    C.FTop := FTop;
    C.FAll := FAll;
    C.FLibIndex := LibIndex;
    C.FOverrideKey := OverrideKey;
    C.FDepth := FDepth + 1;
    C.FUser := Self;
    C.FUserIndex := Integer(FUses.Count);
    for I := 0 to Integer(Direct.Count) - 1 do
      C.FEnvDirect.Add(Direct[I]);
    for I := 0 to Integer(Forwarded.Count) - 1 do
      C.FEnvForwarded.Add(Forwarded[I]);
    for I := 0 to Integer(Given.Count) - 1 do
      C.FEnvGiven.Add(Given[I]);
    C.FC := TXsltCompiled.Create;
    C.FC.Xslt40 := FXslt40;
    FAll.Parts.Add(C.FC);
    C.FC.Root := FAll;
    C.FC.PartIndex := Integer(FAll.Parts.Count) - 1;
    C.FPart := C.FC;
    if Located < 0 then
      FTop.FLibrary.GetStaticParameters(LibIndex, C.FSuppliedNames, C.FSuppliedKinds, C.FSuppliedValues);
    { the document read when it was added to the library }
    Tree := TLandrixXmlXPathTree.Create;
    try
      Tree.LoadFromUtf8(Content);
      Tree.BaseUri := Base;
    except
      Tree.Free;
      raise;
    end;
    FTop.FReading.Add(C);
    C.ReadPackage(Tree, Base);
    FTop.FReading.Delete(FTop.FReading.IndexOf(C));
  except
    if FTop.FReading.IndexOf(C) >= 0 then
      FTop.FReading.Delete(FTop.FReading.IndexOf(C));
    C.Free;
    raise;
  end;
  FTop.FInstances.Add(C);
  Inc(FTop.FComponentCount, Integer(C.FDecls.Count));
  if FTop.FComponentCount > XsltMaxPackageDeclarations then
    raise ELandrixXmlXsltError.CreateXslt(xecLimit, 'FOER0000', 'more than ' + IntToStr(XsltMaxPackageDeclarations) +
      ' declarations in library packages', D.Module.Uri, D.Module.LineOf(D.Element), D.Module.ColumnOf(D.Element));
  Result := C;
end;

{ what the component X of the package U is: its Target if accepted there,
  else the named template, attribute set (TList), function (TXsltTemplate),
  global or mode of U with its name; nil if none }
function AcceptedTarget(U: TCompiler; X: TPackageComponent): TObject;
var
  K: Integer;
  Clark: TLandrixXmlUtf8;
begin
  Result := X.Target;
  if Result <> nil then
    Exit;
  Clark := XsltClarkOf(X.Uri, X.Local);
  if X.Kind = 'T' then
    Result := U.FC.FindNamedTemplate(Clark)
  else if X.Kind = 'A' then
    Result := U.FC.FindAttributeSet(Clark)
  else if X.Kind = 'F' then
  begin
    for K := 0 to Integer(U.FUserFunctions.Count) - 1 do
      if (TXsltTemplate(U.FUserFunctions[K]).Name = Clark) and
        (TXsltTemplate(U.FUserFunctions[K]).Params.Count = X.Arity) then
      begin
        Result := TXsltTemplate(U.FUserFunctions[K]);
        Exit;
      end;
  end
  else if (X.Kind = 'V') or (X.Kind = 'P') then
    Result := U.FC.FindGlobal(Clark)
  else
    { a mode; nil for a named type }
    Result := X.Mode;
end;

{ The components the package accepts from the packages it uses (XSLT 3.0
  3.5.3.2): for each component of a used package (its own, FExports, and
  those it accepted with a visibility other than hidden, FAccepted) the
  visibility here is that of the best xsl:accept that matches it (a name,
  then the last "prefix:*" or "*:local", then the last "*", as
  xsl:expose; a wildcard whose visibility the table does not allow does
  not match, a name is XTSE3040), else public and final ones become
  private, the others hidden; a global parameter is never matched
  (public in the package that declares it, XSLT 4.0: private). XTSE3030 for a name of an xsl:accept that matches no
  component, XTSE3050 for two components of one kind and name
  (functions: and arity) visible in the package, its own or accepted,
  XTSE3080 for an abstract component accepted into the top-level
  package. Sets FC.FunctionVisible, FGlobalAccepted, FAcceptedTemplates,
  FAcceptedSets, FC.AcceptedTemplates, FC.AcceptedModes, FC.InitialModes
  and FAccepted. An accepted mode is the used package's mode itself
  (XSLT 3.0 3.5.4): the package applies it, and its xsl:override adds
  template rules to it; a mode of the package's own of the same name is
  XTSE3050 (CompileModes, AddRules). A component an xsl:override of the
  xsl:use-package replaces is not accepted (template rules do not replace
  their mode). }
procedure TCompiler.AcceptComponents;
var
  I, J, K, A: Integer;
  U: TCompiler;
  D, UseDecl: TDecl;
  X, Y: TPackageComponent;
  Names, Given: TXsltStringList;
  Key, Clark, V: TLandrixXmlUtf8;
  Vis: TLandrixXmlUtf8Array;
  Elem: TXsltElementId;
  M: TModule;
  Tokens: TObjectList;
  Cands: TList;
  Tok, ExplTok: TExposeToken;
  Target: TObject;

  { whether the package has the record type T of a used one }
  function TypeAccepted(T: TXsltNamedType): Boolean;
  var
    Own: TXsltNamedType;
  begin
    Own := FC.Types.Find(T.Clark);
    Result := (Own <> nil) and (Own.Def = T.Def);
  end;

  { adds the names of the function F for the smaller numbers of arguments
    it takes; False if the package has one of them already }
  function AddForms(const F: TLandrixXmlUtf8; Decl: TDecl): Boolean;
  var
    N: Integer;
    S: string;
  begin
    Result := True;
    if Decl = nil then
      Exit;
    for N := MinimumArity(Decl.Module, Decl.Element) to FunctionArity(Decl.Module, Decl.Element) - 1 do
    begin
      S := LandrixXmlUtf8ToKey('F' + F + '#' + LandrixXmlStringToUtf8(IntToStr(N)));
      if Names.IndexOf(S) >= 0 then
        Result := False;
      Names.Add(S);
    end;
  end;

begin
  Vis := nil;
  Names := TXsltStringList.Create;
  Given := TXsltStringList.Create;
  Cands := TList.Create;
  try
    Names.CaseSensitive := True;
    Names.Sorted := True;
    Names.Duplicates := dupIgnore;
    Given.CaseSensitive := True;
    Given.Sorted := True;
    Given.Duplicates := dupIgnore;
    { the package's own named components (kind letter, Clark name, the
      arity of a function) }
    for I := 0 to Integer(FDecls.Count) - 1 do
    begin
      D := TDecl(FDecls[I]);
      M := D.Module;
      if D.Simplified or D.Eclipsed or (M.Tree.NamespaceUriUtf8(D.Element) <> XsltNamespace) then
        Continue;
      Elem := XsltElementOf(M.Tree.LocalNameUtf8(D.Element), FXslt40);
      Key := '';
      if (Elem = xelTemplate) and Attr(M, D.Element, 'name', V) then
        Key := 'T' + QNameToClark(M, D.Element, V, False)
      else if (Elem = xelVariable) or (Elem = xelParam) then
        Key := 'V' + QNameToClark(M, D.Element, ReqAttr(M, D.Element, 'name'), False)
      else if Elem = xelAttributeSet then
        Key := 'A' + QNameToClark(M, D.Element, ReqAttr(M, D.Element, 'name'), False)
      else if Elem = xelFunction then
      begin
        Clark := QNameToClark(M, D.Element, Trim8(ReqAttr(M, D.Element, 'name')), False);
        Key := 'F' + Clark + '#' + LandrixXmlStringToUtf8(IntToStr(FunctionArity(M, D.Element)));
        AddForms(Clark, D);
      end;
      if Key <> '' then
        Names.Add(LandrixXmlUtf8ToKey(Key));
    end;
    for I := 0 to Integer(FOwnTypes.Count) - 1 do
      Names.Add(LandrixXmlUtf8ToKey('I' + TXsltNamedType(FOwnTypes[I]).Clark));
    for I := 0 to Integer(FUses.Count) - 1 do
    begin
      U := TCompiler(FUses[I]);
      UseDecl := TDecl(FUseDecls[I]);
      Tokens := TObjectList(FAcceptTokens[I]);
      { one component per name of the package (an attribute set may have
        several declarations) }
      Given.Clear;
      Cands.Clear;
      for J := 0 to Integer(U.FExports.Count) + Integer(U.FAccepted.Count) - 1 do
      begin
        if J < U.FExports.Count then
          X := TPackageComponent(U.FExports[J])
        else
          X := TPackageComponent(U.FAccepted[J - Integer(U.FExports.Count)]);
        Key := ComponentKey(X);
        if Given.IndexOf(LandrixXmlUtf8ToKey(Key)) >= 0 then
          Continue;
        Given.Add(LandrixXmlUtf8ToKey(Key));
        { replaced by a declaration in an xsl:override (XSLT 3.0 3.5.3.3) }
        if OverriddenAt(I, Key) then
          Continue;
        Cands.Add(X);
      end;
      { the visibility of each here }
      SetLength(Vis, Cands.Count);
      for J := 0 to Integer(Cands.Count) - 1 do
      begin
        X := TPackageComponent(Cands[J]);
        Vis[J] := AcceptedVisibility(X, X.Visibility, Tokens, ExplTok);
        { XTSE3040 for the best (last) explicit match only }
        if (ExplTok <> nil) and not AcceptAllowed(X.Visibility, ExplTok.Visibility) then
          Fail(ExplTok.Decl.Module, ExplTok.Decl.Element, 'XTSE3040', 'xsl:accept makes ' +
            LandrixXmlUtf8ToString(XsltClarkOf(X.Uri, X.Local)) + ' ' + LandrixXmlUtf8ToString(ExplTok.Visibility) +
            ', which is ' + LandrixXmlUtf8ToString(X.Visibility) + ' in the package ' +
            LandrixXmlUtf8ToString(FTop.PackageName(U.FLibIndex)));
        if ((X.Kind = 'I') or (X.Kind = 'R')) and (Vis[J] = 'final') then
          Vis[J] := 'public';
        { the constructor function of a record type that is hidden here is
          hidden too, unless an xsl:accept names it (XSLT 4.0 3.4.7) }
        D := X.Decl;
        if D = nil then
          D := X.OrigDecl;
        if (X.Kind = 'F') and (ExplTok = nil) and (D <> nil) and (D.RecordType <> nil) and
          (D.RecordType.Visibility = 'public') and not TypeAccepted(D.RecordType) then
          Vis[J] := 'hidden';
      end;
      for K := 0 to Integer(Tokens.Count) - 1 do
      begin
        Tok := TExposeToken(Tokens[K]);
        if (Tok.Test = 0) and not Tok.Matched then
          Fail(Tok.Decl.Module, Tok.Decl.Element, 'XTSE3030', 'xsl:accept names ' + LandrixXmlUtf8ToString(Tok.Text) +
            ', which matches no component of the package ' + LandrixXmlUtf8ToString(FTop.PackageName(U.FLibIndex)));
      end;
      for J := 0 to Integer(Cands.Count) - 1 do
      begin
        if Vis[J] = 'hidden' then
          Continue;
        X := TPackageComponent(Cands[J]);
        Clark := XsltClarkOf(X.Uri, X.Local);
        Key := ComponentKey(X);
        { an item type and a record type of one name clash }
        if X.Kind = 'R' then
          Key := 'I' + Clark;
        { a mode too (XSLT 3.0 3.5.4): two used packages that give a mode
          of one name are XTSE3050; Saxon applies the mode of the first
          xsl:use-package (Saxon difference: package-mode-clash) }
        D := X.Decl;
        if D = nil then
          D := X.OrigDecl;
        if (Names.IndexOf(LandrixXmlUtf8ToKey(Key)) >= 0) or (X.Kind = 'F') and not AddForms(Clark, D) then
          Fail(UseDecl.Module, UseDecl.Element, 'XTSE3050', 'the package ' +
            LandrixXmlUtf8ToString(FTop.PackageName(U.FLibIndex)) + ' gives a component ' +
            LandrixXmlUtf8ToString(Clark) + ' the package has already');
        Names.Add(LandrixXmlUtf8ToKey(Key));
        if (Vis[J] = 'abstract') and (FPart = nil) then
          Fail(UseDecl.Module, UseDecl.Element, 'XTSE3080', 'the top-level package accepts the abstract component ' +
            LandrixXmlUtf8ToString(Clark));
        { a named type: AcceptTypes }
        Target := AcceptedTarget(U, X);
        if (Target = nil) and (X.Kind <> 'I') and (X.Kind <> 'R') then
          Continue;
        Y := TPackageComponent.Create;
        FAccepted.Add(Y);
        Y.Kind := X.Kind;
        Y.Uri := X.Uri;
        Y.Local := X.Local;
        Y.Arity := X.Arity;
        Y.Mode := X.Mode;
        Y.Visibility := Vis[J];
        Y.Target := Target;
        if X.Decl <> nil then
          Y.OrigDecl := X.Decl
        else
          Y.OrigDecl := X.OrigDecl;
        if X.Kind = 'T' then
        begin
          FAcceptedTemplates.AddObject(LandrixXmlUtf8ToKey(Clark), Target);
          if (Vis[J] = 'public') or (Vis[J] = 'final') then
            FC.AcceptedTemplates.AddObject(LandrixXmlUtf8ToKey(Clark), Target);
        end
        else if X.Kind = 'A' then
          FAcceptedSets.AddObject(LandrixXmlUtf8ToKey(Clark), Target)
        else if X.Kind = 'F' then
        begin
          A := Integer(FAll.UserFunctions.IndexOf(Target));
          if A >= 0 then
            FC.FunctionVisible[FAll.UserFunctionBase + A] := True;
          if (FPart = nil) and ((Vis[J] = 'public') or (Vis[J] = 'final')) then
            AddInitialFunction(Clark, TXsltTemplate(Target));
        end
        else if (X.Kind = 'V') or (X.Kind = 'P') then
          FGlobalAccepted[TXsltGlobal(Target).Slot] := True
        else if X.Kind = 'M' then
        begin
          FC.AcceptedModes.AddObject(LandrixXmlUtf8ToKey(Clark), Target);
          if (Vis[J] = 'public') or (Vis[J] = 'final') then
            FC.InitialModes.AddObject(LandrixXmlUtf8ToKey(Clark), Target);
        end;
      end;
    end;
  finally
    Cands.Free;
    Given.Free;
    Names.Free;
  end;
end;

{ The stylesheet functions the target expression of an xsl:evaluate of
  the package may call (XSLT 3.0 10.4.1: those present in the package
  whose visibility is not hidden or private): its own that are public,
  final or abstract (in an xsl:stylesheet a function is private unless
  its visibility attribute says otherwise) and those it accepted from
  the packages it uses as other than private; where an xsl:override
  replaced one, the function in force. After CheckVisibility. }
procedure TCompiler.NoteEvaluateFunctions;
var
  I, J: Integer;
  P: TPackageComponent;
  Tpl: TXsltTemplate;

  procedure Note(T: TXsltTemplate; const Uri, Local: TLandrixXmlUtf8; Arity: Integer);
  var
    A, B: Integer;
  begin
    A := Integer(FAll.UserFunctions.IndexOf(T));
    if A < 0 then
      Exit;
    Inc(A, FAll.UserFunctionBase);
    if (Length(FC.FunctionVisible) > 0) and not FC.FunctionVisible[A] then
      { replaced by an override: the one the package's references go to }
      for B := FAll.UserFunctionBase to Integer(Length(FAll.FunctionNames)) - 1 do
        if FC.FunctionVisible[B] and (FAll.FunctionNames[B] = Local) and (FAll.FunctionUris[B] = Uri) and
          (FAll.FunctionArities[B] = Arity) then
          A := B;
    FC.EvaluateFunctions[A] := True;
  end;

begin
  if not FHasEvaluate then
    Exit;
  SetLength(FC.EvaluateFunctions, Length(FAll.FunctionNames));
  for I := 0 to Integer(Length(FC.EvaluateFunctions)) - 1 do
    FC.EvaluateFunctions[I] := False;
  for I := 0 to Integer(FExports.Count) - 1 do
  begin
    P := TPackageComponent(FExports[I]);
    if (P.Kind <> 'F') or (P.Visibility = 'private') or (P.Visibility = '') then
      Continue;
    for J := 0 to Integer(FUserFunctions.Count) - 1 do
    begin
      Tpl := TXsltTemplate(FUserFunctions[J]);
      if (Tpl.Name = XsltClarkOf(P.Uri, P.Local)) and (Integer(Tpl.Params.Count) = P.Arity) and
        (Tpl.Precedence = P.Decl.Precedence) then
        Note(Tpl, P.Uri, P.Local, P.Arity);
    end;
  end;
  for I := 0 to Integer(FAccepted.Count) - 1 do
  begin
    P := TPackageComponent(FAccepted[I]);
    if (P.Kind = 'F') and (P.Visibility <> 'private') and (P.Visibility <> 'hidden') and (P.Visibility <> '') then
      Note(TXsltTemplate(P.Target), P.Uri, P.Local, P.Arity);
  end;
end;

{ The binding of the package's references (XSLT 3.0 3.5.3.2, 3.5.3.5): its
  own stylesheet functions visible, the components it accepts from the
  packages it uses (AcceptComponents), then the overrides of the package
  that uses it (ApplyOverrides). }
procedure TCompiler.Link;
var
  I: Integer;
begin
  if FTop.FInstances.Count = 0 then
    Exit;
  SetLength(FGlobalAccepted, FAll.Globals.Count);
  SetLength(FGlobalHidden, FAll.Globals.Count);
  SetLength(FC.FunctionVisible, Length(FAll.FunctionNames));
  SetLength(FLookupOnly, Length(FAll.FunctionNames));
  SetLength(FNoLookup, Length(FAll.FunctionNames));
  for I := 0 to Integer(Length(FAll.FunctionNames)) - 1 do
    FC.FunctionVisible[I] := (I < FAll.UserFunctionBase) or
      (FUserFunctions.IndexOf(FAll.UserFunctions[I - FAll.UserFunctionBase]) >= 0);
  if FUses.Count > 0 then
    AcceptComponents;
  ApplyOverrides;
end;

{ The overrides of the package that uses this instance (XSLT 3.0 3.5.3.3, 3.5.3.5):
  each replaces the package's own component of its kind and name (and
  arity) or one it accepted (XTSE3058 if there is none; an override
  passed on by that package that matches nothing, or a component of the
  name that package did not accept, is left out). Every
  reference here to the component goes to the override from now on (to
  the one that replaces the override in turn, if any): a function (the
  replaced one stays for fn:function-lookup unless it is abstract, the
  override does not get there; W3C function-lookup-005), a global (replaced by slot), a named
  template or attribute set (FindTemplate, FindSet). Sets the Original
  fields of the direct overrides. }
procedure TCompiler.ApplyOverrides;
var
  I, A, B, J, K: Integer;
  O, Last: TOverride;
  Direct, Abstract: Boolean;
  Key, V: TLandrixXmlUtf8;
  Own: TDecl;
  Y: TPackageComponent;
  T, Orig: TXsltTemplate;
  G, OrigG: TXsltGlobal;
  P: TCompiler;
begin
  for I := 0 to Integer(FEnvDirect.Count) + Integer(FEnvForwarded.Count) - 1 do
  begin
    Direct := I < FEnvDirect.Count;
    if Direct then
      O := TOverride(FEnvDirect[I])
    else
      O := TOverride(FEnvForwarded[I - Integer(FEnvDirect.Count)]);
    { template rules: added to the mode by the package that declares
      them (AddRules) }
    if O.Kind = 'M' then
      Continue;
    Key := OverrideKey(O);
    Own := OwnDecl(Key);
    Y := nil;
    if Own = nil then
      for J := 0 to Integer(FAccepted.Count) - 1 do
        if ComponentKey(TPackageComponent(FAccepted[J])) = Key then
          Y := TPackageComponent(FAccepted[J]);
    if (Own = nil) and (Y = nil) or not OverrideApplies(O) then
    begin
      if Direct then
        Fail(O.Decl.Module, O.Decl.Element, 'XTSE3058', 'xsl:override declares ' + LandrixXmlUtf8ToString(O.Clark) +
          ', which is no component of the package ' + LandrixXmlUtf8ToString(FTop.PackageName(FLibIndex)));
      Continue;
    end;
    if Own <> nil then
      Abstract := RawAttr(Own.Module, Own.Element, 'visibility', V) and (Trim8(V) = 'abstract')
    else
      Abstract := Y.Visibility = 'abstract';
    if Direct then
    begin
      O.Matched := True;
      O.OriginalAccepted := Y;
      O.OriginalAbstract := Abstract;
      if Own <> nil then
        O.OriginalDecl := Own
      else
        O.OriginalDecl := Y.OrigDecl;
    end;
    Last := OverrideChainEnd(O);
    P := TCompiler(Last.Provider);
    if O.Kind = 'F' then
    begin
      if Own <> nil then
      begin
        Orig := nil;
        for J := 0 to Integer(FUserFunctions.Count) - 1 do
          if (TXsltTemplate(FUserFunctions[J]).Name = O.Clark) and
            (TXsltTemplate(FUserFunctions[J]).Params.Count = O.Arity) then
            Orig := TXsltTemplate(FUserFunctions[J]);
      end
      else
        Orig := TXsltTemplate(Y.Target);
      J := Integer(P.FFunctionDecls.IndexOf(Last.Decl));
      if (Orig = nil) or (J < 0) then
        Continue;
      T := TXsltTemplate(P.FUserFunctions[J]);
      { all calls go to the override, also those in the body of the
        function replaced (XSLT 3.0 section 3.5.3.5); in Saxon that one
        goes on calling itself (Saxon difference:
        override-recursive-function) }
      { before the calls in this package are compiled }
      if Direct then
        for J := 0 to Integer(Length(T.ParamDefaults)) - 1 do
          if (T.ParamDefaults[J] < 0) <> (Orig.ParamDefaults[J] < 0) then
            Fail(O.Decl.Module, O.Decl.Element, 'XTSE3070', 'the override of ' + LandrixXmlUtf8ToString(O.Clark) +
              ' must have the same optional parameters');
      A := FAll.UserFunctionBase + Integer(FAll.UserFunctions.IndexOf(Orig));
      B := FAll.UserFunctionBase + Integer(FAll.UserFunctions.IndexOf(T));
      { keyword arguments: the names of the function replaced (XSLT 4.0
        3.4.5.3), also for an override that is replaced in turn }
      for J := 0 to Integer(Length(FAll.FunctionParams[A])) - 1 do
      begin
        FAll.FunctionParams[B][J].NamespaceUri := FAll.FunctionParams[A][J].NamespaceUri;
        FAll.FunctionParams[B][J].LocalName := FAll.FunctionParams[A][J].LocalName;
      end;
      if Direct and (Last <> O) then
      begin
        K := Integer(TCompiler(O.Provider).FFunctionDecls.IndexOf(O.Decl));
        if K >= 0 then
        begin
          K := FAll.UserFunctionBase +
            Integer(FAll.UserFunctions.IndexOf(TCompiler(O.Provider).FUserFunctions[K]));
          for J := 0 to Integer(Length(FAll.FunctionParams[A])) - 1 do
          begin
            FAll.FunctionParams[K][J].NamespaceUri := FAll.FunctionParams[A][J].NamespaceUri;
            FAll.FunctionParams[K][J].LocalName := FAll.FunctionParams[A][J].LocalName;
          end;
        end;
      end;
      FC.FunctionVisible[A] := False;
      FLookupOnly[A] := not Abstract;
      FC.FunctionVisible[B] := True;
      FNoLookup[B] := True;
      if Direct then
        O.Original := Orig;
    end
    else if O.Kind = 'V' then
    begin
      { the used package's own references see the override too (XSLT 3.0
        section 3.5.3.5); Saxon keeps the package's value there for a
        variable that is public through xsl:expose and has a constant
        value (Saxon difference: override-exposed-variable) }
      if Own <> nil then
        OrigG := FC.FindGlobal(O.Clark)
      else
        OrigG := TXsltGlobal(Y.Target);
      J := Integer(P.FGlobalDecls.IndexOf(Last.Decl));
      if (OrigG = nil) or (J < 0) then
        Continue;
      G := TXsltGlobal(P.FGlobals[J]);
      FGlobalHidden[OrigG.Slot] := True;
      FGlobalAccepted[OrigG.Slot] := False;
      if Own <> nil then
        OrigG.Overridden := True;
      FGlobalAccepted[G.Slot] := True;
      if Direct then
        O.Original := OrigG;
    end
    else
    begin
      if O.Kind = 'T' then
        FReboundTemplates.AddObject(LandrixXmlUtf8ToKey(O.Clark), O)
      else
        FReboundSets.AddObject(LandrixXmlUtf8ToKey(O.Clark), O);
      if Direct then
      begin
        if Own <> nil then
          O.OriginalOwner := Self
        else
          O.Original := Y.Target;
      end;
    end;
  end;
end;

{ The checks of the overrides of the package that uses this instance
  that need the visibility of the package's components (CheckVisibility):
  XTSE3060 if the component replaced is neither public nor abstract here,
  then XTSE3070 (CheckSignature). }
procedure TCompiler.CheckOverrides;
var
  I, J: Integer;
  O: TOverride;
  X: TPackageComponent;
  Vis: TLandrixXmlUtf8;
begin
  for I := 0 to Integer(FEnvDirect.Count) - 1 do
  begin
    O := TOverride(FEnvDirect[I]);
    if not O.Matched then
      Continue;
    Vis := '';
    if O.OriginalAccepted <> nil then
      Vis := O.OriginalAccepted.Visibility
    else
      for J := 0 to Integer(FExports.Count) - 1 do
      begin
        X := TPackageComponent(FExports[J]);
        if (X.Decl = O.OriginalDecl) and (ComponentKey(X) = OverrideKey(O)) then
          Vis := X.Visibility;
      end;
    if (Vis <> 'public') and (Vis <> 'abstract') then
      Fail(O.Decl.Module, O.Decl.Element, 'XTSE3060', 'xsl:override declares ' + LandrixXmlUtf8ToString(O.Clark) +
        ', which is ' + LandrixXmlUtf8ToString(Vis) + ' in the package ' +
        LandrixXmlUtf8ToString(FTop.PackageName(FLibIndex)));
    CheckSignature(O);
  end;
end;

{ whether the declared types (as attributes, Default without one) of A
  in MA and B in MB are identical (XSLT 3.0 3.5.3.3); a type with an error
  is not compared (its declaration reports the error) }
function TCompiler.SameType(MA: TModule; A: Integer; MB: TModule; B: Integer; const Default: TLandrixXmlUtf8): Boolean;
begin
  Result := SameTypeOr(MA, A, MB, B, Default, Default);
end;

{ the same for two variables. XSLT 4.0 3.4.5.3: without "as" item()* with
  a select, document-node() with content, else xs:string }
function TCompiler.SameVariableType(MA: TModule; A: Integer; MB: TModule; B: Integer): Boolean;

  function DefaultOf(M: TModule; E: Integer): TLandrixXmlUtf8;
  var
    V: TLandrixXmlUtf8;
  begin
    Result := 'item()*';
    if not FXslt40 or Attr(M, E, 'select', V) then
      Exit;
    if HasContent(M, E) then
      Result := 'document-node()'
    else
      Result := 'xs:string';
  end;

begin
  Result := SameTypeOr(MA, A, MB, B, DefaultOf(MA, A), DefaultOf(MB, B));
end;

function TCompiler.SameTypeOr(MA: TModule; A: Integer; MB: TModule; B: Integer;
  const DefaultA, DefaultB: TLandrixXmlUtf8): Boolean;

  function TypeOf(M: TModule; E: Integer; const Default: TLandrixXmlUtf8): TLandrixXmlXPathSequenceType;
  var
    V, Uri: TLandrixXmlUtf8;
    Prefixes: TLandrixXmlUtf8Array;
    I: Integer;
    Ctx: TLandrixXmlXPathStaticContext;
  begin
    Prefixes := nil;
    if (E < 0) or not RawAttr(M, E, 'as', V) then
    begin
      Result := LandrixXmlXPathParseSequenceType(Default, nil);
      Exit;
    end;
    Ctx := TLandrixXmlXPathStaticContext.Create;
    try
      Ctx.Profile := FProfile;
      Prefixes := M.InScopePrefixes(E);
      for I := 0 to Integer(Length(Prefixes)) - 1 do
        if (Prefixes[I] <> '') and (Prefixes[I] <> 'xml') and M.LookupNamespace(E, Prefixes[I], Uri) and
          (Uri <> '') then
          Ctx.AddNamespace(Prefixes[I], Uri);
      Ctx.DefaultElementNamespace := XPathDefaultNamespace(M, E);
      Ctx.NamedTypes := M.Types;
      Result := LandrixXmlXPathParseSequenceType(V, Ctx);
    finally
      Ctx.Free;
    end;
  end;

begin
  try
    Result := LandrixXmlXPathTypesIdentical(TypeOf(MA, A, DefaultA), TypeOf(MB, B, DefaultB));
  except
    on X: ELandrixXmlXPathError do
    begin
      if X.Code = xecLimit then
        raise;
      Result := True;
    end;
  end;
end;

{ the expanded name of a parameter E as a Clark name (no default
  namespace) }
function ParamClark(M: TModule; E: Integer): TLandrixXmlUtf8;
var
  V, Uri: TLandrixXmlUtf8;
  K: Integer;
begin
  RawAttr(M, E, 'name', V);
  V := Trim8(V);
  Result := V;
  K := Pos8(':', V);
  if (K > 0) and (Copy(V, 1, 2) <> 'Q{') and M.LookupNamespace(E, Copy(V, 1, K - 1), Uri) then
    Result := XsltClarkOf(Uri, Copy(V, K + 1, MaxInt))
  else if Copy(V, 1, 2) = 'Q{' then
    Result := Copy(V, 2, MaxInt);
end;

{ a yes/no attribute of E (synonyms true/false, 1/0): 1 yes, 0 no,
  Default if absent }
function YesNoValue(M: TModule; E: Integer; const Local: TLandrixXmlUtf8; Default: Integer): Integer;
var
  V: TLandrixXmlUtf8;
begin
  Result := Default;
  if not RawAttr(M, E, Local, V) then
    Exit;
  V := Trim8(V);
  if (V = 'yes') or (V = 'true') or (V = '1') then
    Result := 1
  else if (V = 'no') or (V = 'false') or (V = '0') then
    Result := 0;
end;

{ XTSE3070 (XSLT 3.0 3.5.3.3): the declaration of the override O is not
  compatible with that of the component it replaces. Functions: the
  same argument and result types (the same parameters optional:
  ApplyOverrides), the same new-each-time; named
  templates: the same result type, each non-tunnel parameter of the
  replaced one a non-tunnel parameter of the override of the same type
  and required, a tunnel parameter of it a tunnel parameter of the same
  type (if the override has one of the name), any other parameter of
  the override not required, the same xsl:context-item; variables and
  parameters: the same type; for all a streamable one replaced by a
  streamable one. }
procedure TCompiler.CheckSignature(O: TOverride);
var
  OM, NM: TModule;
  OE, NE, C, X: Integer;
  Ok, Found: Boolean;
  Name: TLandrixXmlUtf8;

  function NewEachTime(M: TModule; E: Integer): TLandrixXmlUtf8;
  begin
    if not RawAttr(M, E, 'new-each-time', Result) then
      Result := 'maybe';
    Result := Trim8(Result);
    if (Result = 'true') or (Result = '1') then
      Result := 'yes'
    else if (Result = 'false') or (Result = '0') then
      Result := 'no';
  end;

  { the xsl:context-item of the template E (-1: none) and its use }
  function ContextItem(M: TModule; E: Integer; out Use: TLandrixXmlUtf8): Integer;
  begin
    Use := 'optional';
    Result := M.Tree.FirstChild(E);
    while Result >= 0 do
    begin
      if (M.Tree.Kind[Result] = xnkElement) and (M.Tree.NamespaceUriUtf8(Result) = XsltNamespace) and
        (M.Tree.LocalNameUtf8(Result) = 'context-item') then
      begin
        if RawAttr(M, Result, 'use', Use) then
          Use := Trim8(Use)
        else
          Use := 'optional';
        Exit;
      end;
      Result := M.Tree.NextSibling[Result];
    end;
  end;

  { the same xsl:context-item, one without it as use="optional"
    as="item()" }
  function SameContextItem: Boolean;
  var
    A, B: Integer;
    UseA, UseB: TLandrixXmlUtf8;
  begin
    A := ContextItem(OM, OE, UseA);
    B := ContextItem(NM, NE, UseB);
    Result := (UseA = UseB) and SameType(OM, A, NM, B, 'item()');
  end;

  function IsParam(M: TModule; E: Integer): Boolean;
  begin
    Result := (M.Tree.Kind[E] = xnkElement) and (M.Tree.NamespaceUriUtf8(E) = XsltNamespace) and
      (M.Tree.LocalNameUtf8(E) = 'param');
  end;

begin
  if O.OriginalDecl = nil then
    Exit;
  OM := O.OriginalDecl.Module;
  OE := O.OriginalDecl.Element;
  NM := O.Decl.Module;
  NE := O.Decl.Element;
  Ok := (YesNoValue(OM, OE, 'streamable', 0) = 0) or (YesNoValue(NM, NE, 'streamable', 0) = 1);
  if Ok and (O.Kind = 'V') then
    Ok := SameVariableType(OM, OE, NM, NE)
  else if Ok and (O.Kind = 'F') then
  begin
    Ok := (SameType(OM, OE, NM, NE, 'item()*')) and
      (NewEachTime(OM, OE) = NewEachTime(NM, NE));
    { the parameters in order (the arities are the same) }
    C := OM.Tree.FirstChild(OE);
    X := NM.Tree.FirstChild(NE);
    while Ok do
    begin
      while (C >= 0) and not IsParam(OM, C) do
        C := OM.Tree.NextSibling[C];
      while (X >= 0) and not IsParam(NM, X) do
        X := NM.Tree.NextSibling[X];
      if (C < 0) or (X < 0) then
        Break;
      Ok := SameType(OM, C, NM, X, 'item()*');
      C := OM.Tree.NextSibling[C];
      X := NM.Tree.NextSibling[X];
    end;
  end
  else if Ok and (O.Kind = 'T') then
  begin
    Ok := (SameType(OM, OE, NM, NE, 'item()*')) and
      SameContextItem;
    { the parameters of the replaced template }
    C := OM.Tree.FirstChild(OE);
    while Ok and (C >= 0) do
    begin
      if IsParam(OM, C) then
      begin
        Name := ParamClark(OM, C);
        Found := False;
        X := NM.Tree.FirstChild(NE);
        while X >= 0 do
        begin
          if IsParam(NM, X) and (ParamClark(NM, X) = Name) then
          begin
            Found := True;
            Break;
          end;
          X := NM.Tree.NextSibling[X];
        end;
        if YesNoValue(OM, C, 'tunnel', 0) = 1 then
          Ok := not Found or ((YesNoValue(NM, X, 'tunnel', 0) = 1) and
            (SameType(OM, C, NM, X, 'item()*')))
        else
          Ok := Found and (YesNoValue(NM, X, 'tunnel', 0) = 0) and
            (SameType(OM, C, NM, X, 'item()*')) and
            (YesNoValue(OM, C, 'required', 0) = YesNoValue(NM, X, 'required', 0));
      end;
      C := OM.Tree.NextSibling[C];
    end;
    { the other parameters of the override }
    X := NM.Tree.FirstChild(NE);
    while Ok and (X >= 0) do
    begin
      if IsParam(NM, X) and (YesNoValue(NM, X, 'required', 0) = 1) then
      begin
        Name := ParamClark(NM, X);
        Found := False;
        C := OM.Tree.FirstChild(OE);
        while C >= 0 do
        begin
          if IsParam(OM, C) and (ParamClark(OM, C) = Name) then
            Found := True;
          C := OM.Tree.NextSibling[C];
        end;
        Ok := Found;
      end;
      X := NM.Tree.NextSibling[X];
    end;
  end;
  if not Ok then
    Fail(NM, NE, 'XTSE3070', 'the declaration of ' + LandrixXmlUtf8ToString(O.Clark) +
      ' in xsl:override is not compatible with the one it overrides');
end;

{ xsl:original in xsl:call-template (Kind T) or use-attribute-sets (A):
  in the declaration of an override of that kind the name of the
  component it replaces (XTSE3075 for an abstract one); else Name stays
  (XTSE0650, XTSE0710). }
procedure TCompiler.OriginalRef(M: TModule; E: Integer; const Kind: TLandrixXmlUtf8; var Name: TLandrixXmlUtf8);
begin
  if (FOriginal = nil) or (FOriginal.Kind <> Kind) then
    Exit;
  if FOriginal.OriginalAbstract then
    Fail(M, E, 'XTSE3075', 'xsl:original refers to an abstract component');
  Name := FOriginal.OriginalName;
end;

{ The references of the expression X of the declaration of an override
  to the component it replaces (xsl:original): XTSE3075 if that one is
  abstract; else a named function reference xsl:original#N gets the name
  of the function replaced (function-name(), XSLT 3.0 3.5.3.4), with the
  prefix of the override's name }
procedure TCompiler.BindOriginalRefs(M: TModule; E: Integer; X: TLandrixXmlXPathExpression);
var
  Nodes: TLandrixXmlXPathAstNodes;
  I, Index, Slot, K: Integer;
  V, Prefix: TLandrixXmlUtf8;

  { a call of the function or a reference to it, with any number of
    arguments }
  function IsOriginal(Op: Integer): Boolean;
  begin
    Result := (Op < 0) and (-1 - Op < Integer(Length(FAll.FunctionMain))) and (FAll.FunctionMain[-1 - Op] = Index);
  end;

begin
  Nodes := nil;
  Index := MaxInt;
  Slot := -1;
  if FOriginal.Kind = 'F' then
    Index := FAll.UserFunctionBase + Integer(FAll.UserFunctions.IndexOf(FOriginal.Original))
  else if FOriginal.Kind = 'V' then
    Slot := TXsltGlobal(FOriginal.Original).Slot
  else
    Exit;
  Nodes := X.NodeArray;
  if not FOriginal.OriginalAbstract then
  begin
    if FOriginal.Kind <> 'F' then
      Exit;
    Prefix := '';
    RawAttr(FOriginal.Decl.Module, FOriginal.Decl.Element, 'name', V);
    V := Trim8(V);
    K := Pos8(':', V);
    if (K > 0) and (Copy(V, 1, 2) <> 'Q{') then
      Prefix := Copy(V, 1, K - 1);
    { the nodes are the expression's own (not copied by NodeArray) }
    for I := 0 to X.NodeCount - 1 do
      if (Nodes[I].Kind = xakFunctionRef) and IsOriginal(Nodes[I].Op) then
      begin
        Nodes[I].NamespaceUri := FAll.FunctionUris[Index];
        Nodes[I].LocalName := FAll.FunctionNames[Index];
        Nodes[I].Text := Prefix;
      end;
    Exit;
  end;
  for I := 0 to X.NodeCount - 1 do
    if (((Nodes[I].Kind = xakFunction) or (Nodes[I].Kind = xakFunctionRef)) and IsOriginal(Nodes[I].Op)) or
      ((Nodes[I].Kind = xakVariable) and (Nodes[I].Slot = Slot)) then
      Fail(M, E, 'XTSE3075', 'xsl:original refers to an abstract component');
end;

{ XTDE0640 for an attribute set that uses itself through the attribute
  sets of other packages (an override of one; the cycles within one
  package are XTSE0720, Finish). Top only, after every Finish. }
procedure TCompiler.CheckSetCycles;
var
  Path, Done: TList;
  I, N, A: Integer;
  C: TXsltCompiled;
  L: TList;

  procedure Visit(T: TXsltTemplate);
  var
    B: Integer;
    U: TXsltInstr;
  begin
    if Done.IndexOf(T) >= 0 then
      Exit;
    if Path.IndexOf(T) >= 0 then
      raise ELandrixXmlXsltError.CreateXslt(xecXslt, 'XTDE0640', 'the attribute set ' +
        LandrixXmlUtf8ToString(T.Name) + ' uses itself', T.Module, T.Line, T.Column);
    Path.Add(T);
    if T.Body.Count > 0 then
    begin
      U := TXsltInstr(T.Body[0]);
      if (U.Kind = xskUseAttributeSets) and (U.Sets <> nil) then
        for B := 0 to Integer(U.Sets.Count) - 1 do
          Visit(TXsltTemplate(U.Sets[B]));
    end;
    Path.Delete(Path.Count - 1);
    Done.Add(T);
  end;

begin
  Path := TList.Create;
  Done := TList.Create;
  try
    for I := -1 to Integer(FAll.Parts.Count) - 1 do
    begin
      if I < 0 then
        C := FAll
      else
        C := TXsltCompiled(FAll.Parts[I]);
      for N := 0 to Integer(C.AttributeSets.Count) - 1 do
      begin
        L := TList(C.AttributeSets.Objects[N]);
        for A := 0 to Integer(L.Count) - 1 do
          Visit(TXsltTemplate(L[A]));
      end;
    end;
  finally
    Done.Free;
    Path.Free;
  end;
end;

{ The bodies of the package's declarations (its global variables, templates,
  functions, ...), then the checks that need all of them (Finish comes
  when every package is compiled, Run). }
procedure TCompiler.CompileBodies;
var
  I, J: Integer;
  D: TDecl;
  L: TLandrixXmlUtf8;
  Elem: TXsltElementId;
  Kept: TXsltTemplate;
  Msg: string;
begin
  for I := 0 to Integer(Length(FDefaultModeNames)) - 1 do
    ModeOf(FDefaultModeNames[I]);
  if FXslt40 then
    CheckEnclosingModes;
  DeclareAccumulators;
  CompileGlobalBodies;
  CompileRecords;
  for I := 0 to Integer(FDecls.Count) - 1 do
  begin
    D := TDecl(FDecls[I]);
    if D.Simplified then
    begin
      CompileSimplified(D);
      Continue;
    end;
    if D.Module.Tree.NamespaceUriUtf8(D.Element) <> XsltNamespace then
      Continue;
    L := D.Module.Tree.LocalNameUtf8(D.Element);
    Elem := XsltElementOf(L, FXslt40);
    if Elem = xelTemplate then
    begin
      FOriginal := OverrideOf(D);
      CompileTemplate(D);
      FOriginal := nil;
    end
    else if Elem = xelOutput then
      CompileOutput(D)
    else if Elem = xelAttributeSet then
    begin
      FOriginal := OverrideOf(D);
      CompileAttributeSet(D);
      FOriginal := nil;
    end
    else if Elem = xelCharacterMap then
      CompileCharacterMap(D)
    else if Elem = xelNamespaceAlias then
      CompileNamespaceAlias(D)
    else if Elem = xelKey then
      CompileKey(D)
    else if Elem = xelAccumulator then
      CompileAccumulator(D)
    else if Elem = xelDecimalFormat then
      CompileDecimalFormat(D)
    else if (Elem = xelStripSpace) or (Elem = xelPreserveSpace) then
      CompileSpace(D, Elem = xelStripSpace)
    else if (Elem = xelVariable) or (Elem = xelParam) or (Elem = xelImport) or (Elem = xelInclude) or
      (Elem = xelFunction) or (Elem = xelUsePackage) or (Elem = xelItemType) or (Elem = xelRecordType) then
      { done }
    else if Elem = xelMode then
      FModeDecls.Add(D)
    else if Elem = xelGlobalContextItem then
      CompileGlobalContextItem(D)
    else if Elem = xelExpose then
    begin
      { read by CheckVisibility; a child of xsl:package only (not of a
        stylesheet module the package includes or imports) }
      if not FPackage or (D.Module <> FMain) then
        Fail(D.Module, D.Element, 'XTSE0010', 'xsl:expose is allowed in xsl:package only');
    end
    else if (xekDeclaration in XsltElements[Elem].Kinds) and not XsltElements[Elem].Implemented then
      Unsupported(D.Module, D.Element, 'xsl:' + LandrixXmlUtf8ToString(L))
    else if IgnoredDeclaration(D.Module, D.Element) then
      { forwards compatible: ignored }
    else
      Fail(D.Module, D.Element, 'XTSE0010', 'unknown declaration xsl:' + LandrixXmlUtf8ToString(L));
  end;
  for I := 0 to Integer(FC.DecimalFormats.Count) - 1 do
    CheckDecimalFormat(TXPathDecimalFormat(FC.DecimalFormats.Objects[I]), LandrixXmlKeyToUtf8(FC.DecimalFormats[I]));
  for I := 0 to Integer(FDupTemplates.Count) - 1 do
  begin
    Kept := FC.FindNamedTemplate(TXsltTemplate(FDupTemplates[I]).Name);
    if (Kept <> nil) and (Kept.Precedence = TXsltTemplate(FDupTemplates[I]).Precedence) then
      Fail(TDecl(FDupTemplateDecls[I]).Module, TDecl(FDupTemplateDecls[I]).Element, 'XTSE0660',
        'two templates named ' + LandrixXmlUtf8ToString(TXsltTemplate(FDupTemplates[I]).Name));
  end;
  for I := 0 to Integer(FUserFunctions.Count) - 1 do
  begin
    FOriginal := OverrideOf(TDecl(FFunctionDecls[I]));
    CompileFunction(TXsltTemplate(FUserFunctions[I]), TDecl(FFunctionDecls[I]));
    FOriginal := nil;
  end;
  for I := 0 to Integer(FOutputSeen.Count) - 1 do
    if TOutputSeen(FOutputSeen[I]).Conflict <> nil then
      Fail(TOutputSeen(FOutputSeen[I]).Conflict.Module, TOutputSeen(FOutputSeen[I]).Conflict.Element, 'XTSE1560',
        'two xsl:output declarations of one import precedence give different values of ' +
        LandrixXmlUtf8ToString(Copy(TOutputSeen(FOutputSeen[I]).Key,
        Pos8(' ', TOutputSeen(FOutputSeen[I]).Key) + 1, MaxInt)));
  { properties the method does not go with (each output definition as
    all its xsl:output declarations make it) }
  for I := -1 to Integer(FC.NamedOutputs.Count) - 1 do
  begin
    if I < 0 then
      Msg := XsltOutputConflict(FC.Output)
    else
      Msg := XsltOutputConflict(TXPathOutputProperties(FC.NamedOutputs.Objects[I]));
    if Msg <> '' then
    begin
      { reported at the xsl:output that gave the property (the one of
        the highest import precedence) }
      if I < 0 then
        L := ''
      else
        L := LandrixXmlKeyToUtf8(FC.NamedOutputs[I]);
      if Copy(Msg, 1, 14) = 'item-separator' then
        L := L + ' item-separator'
      else
        L := L + ' build-tree';
      for J := 0 to Integer(FOutputSeen.Count) - 1 do
        if TOutputSeen(FOutputSeen[J]).Key = L then
          Unsupported(TOutputSeen(FOutputSeen[J]).Decl.Module, TOutputSeen(FOutputSeen[J]).Decl.Element,
            'xsl:output ' + Msg);
      raise ELandrixXmlXsltError.CreateXslt(xecUnsupported, 'FOER0000', 'xsl:output ' + Msg +
        ' is not supported', FMain.Uri, 0, 0);
    end;
  end;
  CompileModes;
  { the initial mode when none is given }
  FC.DefaultMode := DefaultModeOf(FMain, FMain.Tree.DocumentElement);
  FC.Output.XhtmlAsXml := Backwards(FMain, FMain.Tree.DocumentElement);
  ModeOf(FC.DefaultMode);
  FC.IsPackage := FPackage;
  CheckDeclaredModes;
  CheckVisibility;
  NoteEvaluateFunctions;
  CheckOverrides;
end;

function TCompiler.Run(Tree: TLandrixXmlXPathTree; const BaseUri: TLandrixXmlUtf8): TXsltCompiled;
var
  I: Integer;
begin
  FC := TXsltCompiled.Create;
  FC.Xslt40 := FXslt40;
  FAll := FC;
  FTop := Self;
  FInstances := TObjectList.Create;
  FReading := TList.Create;
  try
    { read: the top-level package and the packages it uses }
    ReadPackage(Tree, BaseUri);
    { declare: functions, the function table, the globals' slots }
    CollectFunctions;
    for I := 0 to Integer(FInstances.Count) - 1 do
      TCompiler(FInstances[I]).CollectFunctions;
    AddModuleFunctions;
    DeclareGlobals;
    for I := 0 to Integer(FInstances.Count) - 1 do
      TCompiler(FInstances[I]).DeclareGlobals;
    FAll.GlobalCount := Integer(FAll.Globals.Count);
    { link and compile: a package after those it uses }
    for I := 0 to Integer(FInstances.Count) - 1 do
    begin
      TCompiler(FInstances[I]).Link;
      TCompiler(FInstances[I]).CompileBodies;
    end;
    Link;
    CompileBodies;
    { the references to named templates and attribute sets, when every
      package is compiled (an override in a package compiled later) }
    for I := 0 to Integer(FInstances.Count) - 1 do
      TCompiler(FInstances[I]).Finish;
    Finish;
    if FInstances.Count > 0 then
      CheckSetCycles;
    Result := FC;
    FC := nil;
  except
    FC.Free;
    FC := nil;
    raise;
  end;
end;

function XsltCompile(Tree: TLandrixXmlXPathTree; const BaseUri: TLandrixXmlUtf8;
  Resolver: TLandrixXmlXsltResolver; const StaticNames: TLandrixXmlUtf8Array;
  const StaticKinds: TLandrixXmlXPathIntArray; const StaticValues: TLandrixXmlUtf8Array;
  Packages: TLandrixXmlXsltPackageLibrary; Xslt40: Boolean): TObject;
var
  C: TCompiler;
begin
  C := TCompiler.Create(Resolver, Xslt40);
  try
    C.FSuppliedNames := StaticNames;
    C.FSuppliedKinds := StaticKinds;
    C.FSuppliedValues := StaticValues;
    C.FLibrary := Packages;
    Result := C.Run(Tree, BaseUri);
  finally
    C.Free;
  end;
end;

end.
