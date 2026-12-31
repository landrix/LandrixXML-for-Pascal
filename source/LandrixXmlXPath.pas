{ LandrixXml - dependency-free XML library for Delphi and Free Pascal.

  Copyright (c) 2026 Landrix Software
  Licensed under the MIT License. See the LICENSE file in the project root
  or https://opensource.org/licenses/MIT for the full license text.

  XPath 2.0 expressions: lexer, parser and syntax tree, for the evaluator
  in LandrixXmlXPathEval. XPath 2.0 is supported apart from
  schema-element()/schema-attribute() without a schema (XPST0008): all
  axes (the namespace axis too, with the kind test namespace-node() of
  XPath 3.0), predicates, every operator (also intersect,
  except, is, << and >>), for, some, every, if, instance of, treat as,
  cast as and castable as, kind tests with arguments, literals, variables
  and function calls. The profile xppXPath31 adds parts of XPath 3.0/3.1
  (let, the functions of 3.0/3.1 that Saxon runs; see the README). What
  is not supported is rejected with the XPath error code and the
  position, when the expression is compiled or, for some function
  arguments (format pictures), when it is evaluated; never ignored. The
  collations are the code point collation, not in xppXPath20
  html-ascii-case-insensitive (F&O 3.1) and in xppXPath40
  unicode-case-insensitive (F&O 4.0); a collation argument naming
  another gives FOCH0002.

  Names in the expression are resolved when it is compiled, with the
  namespaces of the static context: an unprefixed element name test is
  in the context's DefaultElementNamespace (default '', no namespace, as
  in Schematron; attribute names stay in no namespace), an unprefixed
  function name in the XPath function namespace. Variables and
  user functions must be declared in the static context; each variable
  becomes a slot number. Static errors raise ELandrixXmlXPathError with the
  W3C code (XPST0003 syntax, XPST0008 unknown variable, XPST0017 unknown
  function or wrong number of arguments, XPST0051 unknown type, XPST0081
  unknown prefix). }

unit LandrixXmlXPath;

{$I LandrixXml.inc}

interface

uses
  SysUtils,
  Classes,
  LandrixXmlBase,
  LandrixXmlDecimal,
  LandrixXmlDouble,
  LandrixXmlXPathTree;

const
  LandrixXmlXPathFunctionNamespace = 'http://www.w3.org/2005/xpath-functions';
  LandrixXmlXPathSchemaNamespace = 'http://www.w3.org/2001/XMLSchema';
  { the namespace of the W3C error codes (prefix err) }
  LandrixXmlXPathErrorNamespace = 'http://www.w3.org/2005/xqt-errors';

type
  { An XPath error. XPathCode is the error code: the local name for a code
    of the W3C error namespace (XPST0003, FORG0001, ...), the EQName (Q,
    the namespace URI in curly brackets, the local name; empty brackets
    for no namespace) for every other code, which only fn:error and the
    error-code of xsl:message and xsl:assert raise, and '' for an error
    without a code. LandrixXmlXPathErrorCodeName builds such a name.
    Message is always XPathCode + ': ' + the text of the error. }
  ELandrixXmlXPathError = class(ELandrixXmlError)
  private
    FXPathCode: string;
    function GetXPathCodeNamespace: string;
    function GetXPathCodeLocalName: string;
  public
    { AXPathCode as in XPathCode }
    constructor CreateXPath(const AXPathCode, Msg: string);
    { with another error code (xecXslt) and a position (an instruction of a
      stylesheet; internal) }
    constructor CreateXPathAt(ACode: TLandrixXmlErrorCode; const AXPathCode, Msg: string;
      ALine, AColumn: Integer);
    property XPathCode: string read FXPathCode;
    { the two parts of XPathCode: LandrixXmlXPathErrorNamespace for a W3C
      code, '' for a code in no namespace; both '' without a code }
    property XPathCodeNamespace: string read GetXPathCodeNamespace;
    property XPathCodeLocalName: string read GetXPathCodeLocalName;
  end;

  TLandrixXmlXPathAstKind = (
    xakSequence,      { E1, E2, ...: Children }
    xakEmpty,         { () }
    xakFor,           { for: Children = binding expressions, last = return; Slots }
    xakSome,          { some: as for, last = satisfies }
    xakEvery,
    xakIf,            { Children = condition, then, else }
    xakOr,            { Children = left, right }
    xakAnd,
    xakGeneralCompare, { Op = TLandrixXmlXPathCompare }
    xakValueCompare,
    xakRange,         { to }
    xakArithmetic,    { Op = TLandrixXmlXPathArithmetic }
    xakUnion,
    xakIntersectExcept, { Op = 0 intersect, 1 except }
    xakNodeCompare,   { Op = xpcEq for is, xpcLt for <<, xpcGt for >>; in XPath 4.0 also xpcNe for is-not,
                        xpcLe for precedes-or-is, xpcGe for follows-or-is }
    xakNegate,        { unary minus; unary plus is xakUnaryPlus }
    xakUnaryPlus,
    xakCast,          { Children = operand; AtomicType, AllowEmpty;
                        AtomicType xikNone: SequenceType (xppXPath40) }
    xakCastable,
    xakRoot,          { / alone: the root of the context node }
    xakPath,          { Children = first, step, step ...; RootStart: begins at the root }
    xakStep,          { Axis, NodeTest; Predicates }
    xakFilter,        { Children = primary; Predicates }
    xakString,        { Text }
    xakInteger,       { Decimal (integral) }
    xakDecimal,       { Decimal }
    xakDouble,        { DoubleValue }
    xakVariable,      { Slot }
    xakContextItem,   { . }
    xakFunction,      { Op = function id (built-in) or -1 - user function index; Children = arguments }
    xakLet,           { let (XPath 3.0): as for, last = return; Slots;
                        Op 1 = its bindings are evaluated at once, used
                        or not (typed variables of a for, some or every) }
    xakInstanceOf,    { Children = operand; SequenceType }
    xakTreat,         { Children = operand; SequenceType }
    xakSimpleMap,     { E1 ! E2 ! ... (XPath 3.0): Children = the operands }
    xakFunctionRef,   { name#N (XPath 3.0): Op as xakFunction; NamespaceUri, LocalName, Arity; Text: the prefix of
                        the name; FunctionFlags: xffFocus for a focus-dependent built-in }
    xakDynamicCall,   { E(args) (XPath 3.0): Children = the function expression, then the arguments }
    xakInlineFunction { function($a as T, ...) as R, the body in braces (XPath 3.0): Children = the captured variables
                        (xakVariable nodes read where the function is created), then the body; Arity = the
                        number of parameters; Slots = the parameters' slots, then one slot per captured
                        variable; ParamTypes; SequenceType = the result type (Declared False: none); Op and
                        Slot = the first slot and the slot after the last of the body's own range;
                        FunctionFlags = [xffVolatile] if the body calls or refers to a user function
                        or to implicit-timezone, current-dateTime, current-date or current-time }
    ,
    xakPlaceholder,   { "?" as an argument (XPath 3.0): only as a child of xakPartialApply; Op = its number among
                        the placeholders as written (0-based), the parameter of the result it stands for }
    xakPartialApply,  { f(1, ?) or E(?, 2) (XPath 3.0): Children = the function expression (an xakFunctionRef
                        of the arity of the call for a static one), then the arguments, xakPlaceholder for
                        each "?"; Arity = the number of placeholders }
    xakMapConstructor, { map constructor (XPath 3.1): Children = each key, then its value }
    xakArrayConstructor, { [E, ...] (Op 0: Children = the members) or the curly array constructor (Op 1:
                        Children = its expression, none if empty) (XPath 3.1) }
    xakLookup         { E?K (XPath 3.1): Children = E (an xakContextItem for the unary lookup ?K), then the key
                        expression (an xakString for a name, an xakInteger, the parenthesized expression);
                        Op 1: the wildcard "*", no key expression }
    ,
    xakCoerce         { the coercion rules of XPath 4.0 applied to a value: Children = the operand, then for an
                        argument that may be empty the expression to take in place of the empty sequence;
                        SequenceType; Text = what is converted, for messages; Op 1: the argument of a
                        built-in function (not converted in XPath 1.0 compatibility mode) }
    ,
    xakForEach,       { for with "member", "key", "value" or "at" (XPath 4.0), one binding: Children = the
                        binding expression, the return expression; Op 0 = the items, 1 = the members of
                        arrays, 2 = the keys, 3 = the values, 4 = the keys and values of maps; Slots = the
                        variable (for 4 the two), then the one of "at" if there is one }
    xakPipeline,      { E1 -> E2 (XPath 4.0), also the body E2 of a focus function: Children = E1, E2; the
                        whole value of E1 is the context value of E2 }
    xakDemand,        { an expression that needs only the first items of fn:generate (XPath 4.0): Children =
                        the expression; Slot = the node of that call; Op = how many of its items are needed
                        at least; Arity = how many items the value has if there are enough }
    xakButWith        { E1 but with E2 (XPath 4.0): Children = the record, the map of the fields to change }
    ,
    xakConstructor    { a node constructor (XPath 4.0): Op = the ordinal of the TLandrixXmlXPathNodeKind or
                        LandrixXmlXPathNamespaceConstructor; Children = the name expression (not for a document,
                        a text or a comment), then the content expression if there is one; NamespaceUri = the
                        namespace of an element whose name is a string without a prefix }
  );

  TLandrixXmlXPathCompare = (xpcEq, xpcNe, xpcLt, xpcLe, xpcGt, xpcGe);
  TLandrixXmlXPathArithmetic = (xpaAdd, xpaSubtract, xpaMultiply, xpaDivide, xpaIntegerDivide, xpaModulo);

  TLandrixXmlXPathAxis = (xaxChild, xaxDescendant, xaxAttribute, xaxSelf, xaxDescendantOrSelf,
    xaxFollowingSibling, xaxParent, xaxAncestor, xaxPrecedingSibling, xaxPreceding,
    xaxAncestorOrSelf, xaxFollowing, xaxNamespace,
    { XPath 4.0 }
    xaxFollowingOrSelf, xaxFollowingSiblingOrSelf, xaxPrecedingOrSelf, xaxPrecedingSiblingOrSelf,
    { of JNodes only }
    xaxItem);

  { node tests: any node; a kind; names (uri + local, uri:*, *:local, *);
    a kind test with a name or type (element(N), attribute(N, T),
    document-node(element(...)) and namespace-node(): the step's
    SequenceType, of the kind xtkChoice for the unions of XPath 4.0); the
    names or keys an expression gives (XPath 4.0: Children[0]) }
  TLandrixXmlXPathNodeTest = (xptAnyNode, xptText, xptComment, xptProcessingInstruction,
    xptDocumentNode, xptAnyElement, xptAnyAttribute, xptName, xptNamespaceWildcard, xptLocalWildcard,
    xptAnyName, xptKindTest, xptDynamic);

  { The type labels: the kind of an item (a node or an atomic value) and
    the atomic type of a cast, a constructor function or a parameter. The
    list grows with the supported types; new labels are appended. Items
    have the kinds xikNode to xikTime, the types derived from
    xs:integer (xikNonPositiveInteger to xikPositiveInteger) and from
    xs:string (xikNormalizedString to xikENTITY) and the durations
    (xikDuration to xikDayTimeDuration), xikFloat, the Gregorian types
    (xikGYearMonth to xikGMonth), the binary types (xikHexBinary,
    xikBase64Binary) and xikQName; xikAnyAtomic (abstract), xikNumeric
    (the union type xs:numeric of XPath 3.1: xs:double, xs:float and
    xs:decimal) and xikNone (no type) only label types. xikFunction is
    a function item of XPath 3.0 (profile xppXPath31; a named function
    reference such as abs#1): neither a node nor an atomic value (see
    LandrixXmlXPathFunctionItemKinds); it has no string value and no
    effective boolean value. xikMap and xikArray are the maps and arrays
    of XPath 3.1 (profile xppXPath31), function items too: a map has no
    typed value, an array's is that of its members. Of XML Schema 1.1
    (profile xppXPath31): xikDateTimeStamp, a type derived from xs:dateTime;
    xikError (xs:error, the type no value has) is the type of a cast or a
    sequence type (xs:error? holds for the empty sequence); the list types
    xikNMTOKENS, xikIDREFS and xikENTITIES only label the type of a cast
    (their values are sequences of items of the member type). xikJNode is
    a JNode of XPath 4.0 (profile xppXPath40): a node of a tree of maps
    and arrays, no function item. }
  TLandrixXmlXPathItemKind = (xikNode, xikUntypedAtomic, xikString, xikAnyUri, xikBoolean, xikInteger,
    xikDecimal, xikDouble, xikDate, xikDateTime, xikTime, xikFloat, xikAnyAtomic, xikNone,
    xikNonPositiveInteger, xikNegativeInteger, xikLong, xikInt, xikShort, xikByte, xikNonNegativeInteger,
    xikUnsignedLong, xikUnsignedInt, xikUnsignedShort, xikUnsignedByte, xikPositiveInteger,
    xikNormalizedString, xikToken, xikLanguage, xikNMTOKEN, xikName, xikNCName, xikID, xikIDREF, xikENTITY,
    xikDuration, xikYearMonthDuration, xikDayTimeDuration,
    xikGYearMonth, xikGYear, xikGMonthDay, xikGDay, xikGMonth, xikHexBinary, xikBase64Binary, xikQName,
    xikNumeric, xikFunction, xikMap, xikArray, xikDateTimeStamp, xikError, xikNMTOKENS, xikIDREFS, xikENTITIES,
    xikJNode);

const
  { The kinds of the items that are neither nodes nor atomic values: the
    function items, maps and arrays among them. }
  LandrixXmlXPathFunctionItemKinds = [xikFunction, xikMap, xikArray];
  { The kinds of the items that are no atomic values }
  LandrixXmlXPathNonAtomicKinds = [xikNode, xikFunction, xikMap, xikArray, xikJNode];
  { Op of an xakConstructor for a namespace node }
  LandrixXmlXPathNamespaceConstructor = 6;

type
  { Sequence types: the declared type of a variable, parameter or function
    result. Occurrence: exactly one, ?, * and +. }
  TLandrixXmlXPathOccurrence = (xocOne, xocOptional, xocMany, xocOneOrMore);
  { item(), a kind test, an atomic type, empty-sequence(); of XPath 3.1
    function(...), map(...) and array(...); of XPath 4.0 (profile
    xppXPath40) a choice of item types, (T | U), enum("V"), one
    string (an enumeration of several strings is a choice of these), and
    the record types: record(...), a simple one, the name of a labeled
    one (fn:dateTime-record) and record(*), every labeled one; and
    jnode(...) }
  TLandrixXmlXPathTypeKind = (xtkAnyItem, xtkNode, xtkAtomic, xtkEmpty, xtkFunction, xtkMap, xtkArray,
    xtkChoice, xtkEnum, xtkRecord, xtkJNode);

  { The parts of a function, map, array, choice or record type: of a
    function the parameter types and the result type last, of a map the
    key and the value type, of an array the member type, of a choice the
    alternatives (never choices themselves), of a record two for each
    field, its name (as the xtkEnum of that string) and its type; so
    record() has no parts, but Parts is not nil. The name of a labeled
    record type has Parts nil, like record(*). Of jnode(K) and
    jnode(K, T) the test of the key and, if there is one, the type T of
    the value; the test is xtkAnyItem for "*", xtkEmpty for "()", the
    xtkEnum of a string, else xtkAtomic with AtomicType xikDecimal (any
    number), xikBoolean or xikQName and the value in LocalName (and
    NamespaceUri); jnode() has Parts nil. Immutable once built and
    shared by the copies of a sequence type; read them with
    LandrixXmlXPathTypePartCount and LandrixXmlXPathTypePart. }
  ILandrixXmlXPathTypeParts = interface
    function Count: Integer;
    function GetObject: TObject;
  end;
  { the kind tests: node() (in XPath 4.0 JNodes too), document-node(),
    element(), attribute(), text(), comment(), processing-instruction(),
    namespace-node(), and xnode() of XPath 4.0, a node that is no JNode }
  TLandrixXmlXPathKindTest = (xktAnyNode, xktDocument, xktElement, xktAttribute, xktText, xktComment,
    xktProcessingInstruction, xktNamespace, xktXNode);
  TLandrixXmlXPathSequenceType = record
    Kind: TLandrixXmlXPathTypeKind;
    { xtkAtomic; xikNone stands for xs:NOTATION, the abstract type that
      no value has }
    AtomicType: TLandrixXmlXPathItemKind;
    { xtkNode }
    KindTest: TLandrixXmlXPathKindTest;
    { (a choice made by element(a|b), attribute(a|b) or document-node(a|b)
      has the KindTest of its alternatives; a union (a|text()) after an
      axis has xktAnyNode or xktNamespace if one of them is that, else
      xktElement) }
    { the name of element(N), attribute(N) and processing-instruction(N),
      empty LocalName for any name; in XPath 4.0 LocalName "*" for any
      name in the namespace, NamespaceUri "*" for the name in any
      namespace; xtkEnum: LocalName is the string; xtkRecord: the name of
      a labeled record type, empty for record(*) and a simple one (for a
      type of a host language ContentType is not empty, see
      TLandrixXmlXPathRecordDef) }
    NamespaceUri: TLandrixXmlUtf8;
    LocalName: TLandrixXmlUtf8;
    { element(N, T) and attribute(N, T): the local name of T in the xs
      namespace, empty if none }
    ContentType: TLandrixXmlUtf8;
    { element(N, T?) }
    Nilled: Boolean;
    { document-node(element(...)): NamespaceUri, LocalName, ContentType
      and Nilled describe the element }
    ElementTest: Boolean;
    Occurrence: TLandrixXmlXPathOccurrence;
    { False: no "as", anything goes }
    Declared: Boolean;
    { xtkFunction, xtkMap, xtkArray, xtkChoice, xtkRecord, xtkJNode: the
      parts, nil for function(*), map(*), array(*), record(*), jnode()
      and the name of a labeled record type }
    Parts: ILandrixXmlXPathTypeParts;
  end;

  { How the value of a user function depends on the dynamic context beyond its
    arguments (internal): xffFocus on the context item, position or size,
    xffVolatile on anything else (current-group(), a counter). The evaluator
    keeps no value of a call that depends on them. Two flags say which lookup
    finds a function: xffNoLookup, static calls and named function references
    only (fn:function-lookup does not find it); xffLookupOnly,
    fn:function-lookup only (FindFunction does not find it). A function with
    one of them may share its name with another one. xffStable beside
    xffVolatile: the function only reads the dynamic context (the current item
    of XSLT), so while one expression is being evaluated every call at the
    same place gives the same value; the evaluator keeps a value of it only
    within one step or predicate. }
  TLandrixXmlXPathFunctionFlag = (xffFocus, xffVolatile, xffNoLookup, xffLookupOnly, xffStable);
  TLandrixXmlXPathFunctionFlags = set of TLandrixXmlXPathFunctionFlag;

  { internal: a node of the syntax tree of an expression }
  TLandrixXmlXPathAstNode = record
    Kind: TLandrixXmlXPathAstKind;
    Op: Integer;
    Children: array of Integer;
    Predicates: array of Integer;
    Slots: array of Integer;
    Slot: Integer;
    Axis: TLandrixXmlXPathAxis;
    NodeTest: TLandrixXmlXPathNodeTest;
    { name test: namespace URI and local name; a processing-instruction()
      test with a target has it in LocalName }
    NamespaceUri: TLandrixXmlUtf8;
    LocalName: TLandrixXmlUtf8;
    RootStart: Boolean;
    { a step of a path of xppXPath40 that is no navigational expression
      (section 4.7.3): from a JNode it gives keys }
    Selector: Boolean;
    { a string literal and others; the name test of a step of xppXPath40: the
      name if it is written without a prefix, for the keys of JNodes }
    Text: TLandrixXmlUtf8;
    Decimal: TLandrixXmlDecimal;
    DoubleValue: TLandrixXmlDouble;
    AtomicType: TLandrixXmlXPathItemKind;
    AllowEmpty: Boolean;
    { instance of, treat as; a step with the node test xptKindTest; of
      xppXPath40 also a cast to a type that is not one atomic type }
    SequenceType: TLandrixXmlXPathSequenceType;
    { the call of a user function: its flags in the static context; the
      call of a built-in: xffVolatile for a nondeterministic form (F&O 3.1
      section 1.7.4: a new node at every call); a named function
      reference: those of the user function, xffFocus for a
      focus-dependent built-in, xffVolatile for another context-dependent
      one }
    FunctionFlags: TLandrixXmlXPathFunctionFlags;
    { a named function reference: the number of arguments; an inline
      function: the number of parameters }
    Arity: Integer;
    { an inline function: the declared parameter types (Declared False:
      none) }
    ParamTypes: array of TLandrixXmlXPathSequenceType;
    { 1-based byte index into the expression text (messages print it
      0-based as "offset") }
    Position: Integer;
  end;
  TLandrixXmlXPathAstNodes = array of TLandrixXmlXPathAstNode;

  { Internal: the built-in functions (XPath functions, XSLT's current(), and the
    constructor functions of the xs: types). }
  TLandrixXmlXPathFunctionId = (
    xfnNot, xfnTrue, xfnFalse, xfnBoolean, xfnCount, xfnSum, xfnAvg, xfnMin, xfnMax,
    xfnExists, xfnEmpty, xfnString, xfnStringLength, xfnNormalizeSpace, xfnConcat, xfnStringJoin,
    xfnSubstring, xfnSubstringBefore, xfnSubstringAfter, xfnContains, xfnStartsWith, xfnEndsWith,
    xfnUpperCase, xfnLowerCase, xfnTranslate, xfnMatches, xfnReplace, xfnTokenize,
    xfnStringToCodepoints, xfnCodepointsToString, xfnNumber, xfnAbs, xfnRound, xfnRoundHalfToEven,
    xfnFloor, xfnCeiling, xfnName, xfnLocalName, xfnNamespaceUri, xfnRoot, xfnPosition, xfnLast,
    xfnReverse, xfnDistinctValues, xfnSubsequence, xfnIndexOf, xfnData, xfnExactlyOne,
    xfnZeroOrOne, xfnOneOrMore, xfnCurrent, xfnDocument,
    xfnXsString, xfnXsBoolean, xfnXsDecimal, xfnXsInteger, xfnXsDouble, xfnXsFloat, xfnXsDate,
    xfnXsDateTime, xfnXsTime, xfnXsAnyUri, xfnXsUntypedAtomic,
    xfnXsNonPositiveInteger, xfnXsNegativeInteger, xfnXsLong, xfnXsInt, xfnXsShort, xfnXsByte,
    xfnXsNonNegativeInteger, xfnXsUnsignedLong, xfnXsUnsignedInt, xfnXsUnsignedShort, xfnXsUnsignedByte,
    xfnXsPositiveInteger,
    xfnXsNormalizedString, xfnXsToken, xfnXsLanguage, xfnXsNMTOKEN, xfnXsName, xfnXsNCName, xfnXsID,
    xfnXsIDREF, xfnXsENTITY,
    xfnXsDuration, xfnXsYearMonthDuration, xfnXsDayTimeDuration,
    xfnYearsFromDuration, xfnMonthsFromDuration, xfnDaysFromDuration, xfnHoursFromDuration,
    xfnMinutesFromDuration, xfnSecondsFromDuration,
    xfnYearFromDateTime, xfnMonthFromDateTime, xfnDayFromDateTime, xfnHoursFromDateTime,
    xfnMinutesFromDateTime, xfnSecondsFromDateTime, xfnTimezoneFromDateTime,
    xfnYearFromDate, xfnMonthFromDate, xfnDayFromDate, xfnTimezoneFromDate,
    xfnHoursFromTime, xfnMinutesFromTime, xfnSecondsFromTime, xfnTimezoneFromTime,
    xfnAdjustDateTimeToTimezone, xfnAdjustDateToTimezone, xfnAdjustTimeToTimezone,
    xfnDateTime, xfnCurrentDateTime, xfnCurrentDate, xfnCurrentTime, xfnImplicitTimezone,
    xfnXsGYearMonth, xfnXsGYear, xfnXsGMonthDay, xfnXsGDay, xfnXsGMonth, xfnXsHexBinary, xfnXsBase64Binary,
    xfnXsQName, xfnQName, xfnPrefixFromQName, xfnLocalNameFromQName, xfnNamespaceUriFromQName, xfnNodeName,
    xfnResolveQName, xfnNamespaceUriForPrefix, xfnInScopePrefixes,
    xfnDeepEqual, xfnCompare, xfnCodepointEqual, xfnDefaultCollation,
    xfnRemove, xfnInsertBefore, xfnUnordered, xfnError,
    xfnEncodeForUri, xfnIriToUri, xfnEscapeHtmlUri, xfnResolveUri,
    xfnLang, xfnTrace, xfnDoc, xfnDocAvailable, xfnDocumentUri,
    xfnNormalizeUnicode, xfnNilled, xfnStaticBaseUri, xfnBaseUri, xfnCollection, xfnId, xfnIdref,
    { XPath 3.0: not in profile xppXPath20 }
    xfnFormatNumber, xfnFormatDateTime, xfnFormatDate, xfnFormatTime,
    xfnHead, xfnTail, xfnContainsToken, xfnHasChildren, xfnInnermost, xfnOutermost, xfnPath,
    xfnFormatInteger, xfnAnalyzeString, xfnParseXml, xfnParseXmlFragment, xfnSerialize,
    { the math namespace }
    xfnMathPi, xfnMathExp, xfnMathExp10, xfnMathLog, xfnMathLog10, xfnMathPow, xfnMathSqrt,
    xfnMathSin, xfnMathCos, xfnMathTan, xfnMathAsin, xfnMathAcos, xfnMathAtan, xfnMathAtan2,
    { XPath 3.1: the constructor of the union type xs:numeric }
    xfnXsNumeric,
    { XPath 3.0: function items }
    xfnFunctionName, xfnFunctionArity,
    { XPath 3.0: the higher-order functions (fn:sort with one argument too) }
    xfnForEach, xfnFilter, xfnFoldLeft, xfnFoldRight, xfnForEachPair, xfnSort, xfnFunctionLookup,
    { XPath 3.1: the map namespace }
    xfnMapMerge, xfnMapSize, xfnMapKeys, xfnMapContains, xfnMapGet, xfnMapFind, xfnMapPut, xfnMapEntry,
    xfnMapRemove, xfnMapForEach,
    { XPath 3.1: the array namespace }
    xfnArraySize, xfnArrayGet, xfnArrayPut, xfnArrayAppend, xfnArraySubarray, xfnArrayRemove,
    xfnArrayInsertBefore, xfnArrayHead, xfnArrayTail, xfnArrayReverse, xfnArrayJoin, xfnArrayFlatten,
    xfnArrayForEach, xfnArrayFilter, xfnArrayFoldLeft, xfnArrayFoldRight, xfnArrayForEachPair, xfnArraySort,
    { XPath 3.0 and 3.1: text resources and JSON }
    xfnUnparsedText, xfnUnparsedTextLines, xfnUnparsedTextAvailable, xfnParseJson, xfnJsonDoc,
    xfnJsonToXml, xfnXmlToJson,
    { XPath 3.1: random numbers }
    xfnRandomNumberGenerator,
    { XPath 3.0 and 3.1: the functions added last }
    xfnApply, xfnDefaultLanguage, xfnEnvironmentVariable, xfnAvailableEnvironmentVariables,
    xfnElementWithId, xfnCollationKey, xfnParseIetfDate, xfnUriCollection,
    xfnXsDateTimeStamp, xfnXsError, xfnXsNMTOKENS, xfnXsIDREFS, xfnXsENTITIES,
    { the functions of XPath 4.0 (profile xppXPath40 only) from here on }
    xfnIdentity, xfnVoid, xfnFoot, xfnTrunk, xfnItemsAt, xfnSlice, xfnReplicate, xfnInsertSeparator,
    xfnCharacters, xfnIsNaN, xfnAtomicEqual, xfnAllEqual, xfnAllDifferent, xfnDuplicateValues, xfnIndexWhere,
    xfnTakeWhile, xfnDropWhile, xfnSome, xfnEvery, xfnHighest, xfnLowest, xfnPartition, xfnScan, xfnWhileDo,
    xfnDoUntil, xfnStartsWithSubsequence, xfnEndsWithSubsequence, xfnContainsSubsequence, xfnPartialApply,
    xfnOp, xfnDistinctOrderedNodes, xfnSiblings, xfnTransitiveClosure, xfnSubstringBeforeLast,
    xfnSubstringAfterLast, xfnIndexOfSubstring,
    { their math namespace }
    xfnMathE, xfnMathCosh, xfnMathSinh, xfnMathTanh,
    { their map namespace }
    xfnMapEmpty, xfnMapEntries, xfnMapItems, xfnMapFilter, xfnMapBuild,
    { their array namespace }
    xfnArrayEmpty, xfnArrayFoot, xfnArrayTrunk, xfnArraySlice, xfnArrayBuild, xfnArrayItems, xfnArraySplit,
    xfnArrayIndexWhere, xfnArrayIndexOf,
    { the second group: sequences, strings, numbers, dates, types and names }
    xfnGenerate, xfnSortBy, xfnSortWith, xfnChar, xfnTrimSpace, xfnPadString, xfnCollation,
    xfnCollationAvailable, xfnMatchingSegments, xfnParseInteger, xfnDivideDecimals, xfnBuildDateTime,
    xfnPartsOfDateTime, xfnUnixDateTime, xfnDaysInMonth, xfnSeconds, xfnDurationToSeconds, xfnTypeOf,
    xfnSchemaType, xfnAtomicTypeAnnotation, xfnNodeTypeAnnotation, xfnParseQName, xfnExpandedQName, xfnMessage,
    xfnInScopeNamespaces, xfnLocation, xfnSystemProperties, xfnFunctionAnnotations,
    { its array namespace }
    xfnArraySortBy, xfnArraySortWith,
    { of fn again: a node and a text resource; URIs and hashes }
    xfnGenerateId, xfnUnparsedBinary, xfnDecodeFromUri, xfnParseUri, xfnBuildUri, xfnHash,
    { regular expressions }
    xfnRegex,
    { CSV }
    xfnParseCsv, xfnCsvDoc, xfnCsvToXml,
    { elements as maps }
    xfnElementToMapPlan, xfnElementToMap, xfnElementFromMap,
    { a changed copy of a tree }
    xfnUpdate, xfnJTree, xfnJKey, xfnJValue,
    { JNodes in the array namespace }
    xfnArrayMembers, xfnArrayOfMembers, xfnGraphemes
  );

  { A parameter of a user function, for keyword arguments (XPath 4.0,
    see TLandrixXmlXPathStaticContext.SetFunctionParams): its name;
    DefaultFunction: the index of the declared function without parameters
    whose value is the default, -1 for a required parameter. }
  TLandrixXmlXPathUserParam = record
    NamespaceUri: TLandrixXmlUtf8;
    LocalName: TLandrixXmlUtf8;
    DefaultFunction: Integer;
  end;
  TLandrixXmlXPathUserParams = array of TLandrixXmlXPathUserParam;

  { A user function (Schematron rule sets declare them): name, parameter
    count, the parameters if they are known; the caller keeps the rest. }
  TLandrixXmlXPathUserFunction = record
    NamespaceUri: TLandrixXmlUtf8;
    LocalName: TLandrixXmlUtf8;
    Arity: Integer;
    Flags: TLandrixXmlXPathFunctionFlags;
    Params: TLandrixXmlXPathUserParams;
  end;
  TLandrixXmlXPathUserFunctions = array of TLandrixXmlXPathUserFunction;

  { The language an expression is compiled and evaluated for.
    xppXPath20: XPath 2.0 as specified (the function signatures, casting
    and argument rules of XPath 2.0 and XML Schema 1.0).
    xppXPath31: XPath 3.1 as Saxon HE 12 runs it, also for the XPath 2.0
    rule sets of the KoSIT validator (XML Schema 1.1 lexical forms); where
    the README list "XSLT: the specification, not Saxon" says so, it
    follows the specification instead.
    xppXPath40: XPath 4.0 (the draft of 16 December 2026), experimental
    and unfinished: what is not done yet behaves as in xppXPath31, and it
    may change in every release. The README says what is done. }
  TLandrixXmlXPathProfile = (xppXPath20, xppXPath31, xppXPath40);
  TLandrixXmlXPathProfiles = set of TLandrixXmlXPathProfile;

const
  { the name of xppXPath31 before 1.0 }
  xppSaxon = xppXPath31;

type
  { The collations strings are compared by: their code points; the same
    with the ASCII letters a to z taken for A to Z
    (html-ascii-case-insensitive, not in xppXPath20); the code points of
    their fn:lower-case (unicode-case-insensitive, xppXPath40 only);
    xclHtmlAsciiLower: html-ascii-case-insensitive in xppXPath40, which
    takes A to Z for a to z }
  TLandrixXmlXPathCollation = (xclCodepoint, xclHtmlAscii, xclUnicode, xclHtmlAsciiLower);

  { The properties of a form of a built-in function (F&O 3.1 section
    1.7.4) beyond the defaults (deterministic, context-independent,
    focus-independent, first order). }
  TLandrixXmlXPathFunctionProperty = (xfpNondeterministic, xfpNondeterministicOrder, xfpContextDependent,
    xfpFocusDependent, xfpHigherOrder);
  TLandrixXmlXPathFunctionProperties = set of TLandrixXmlXPathFunctionProperty;

  { A parameter of a form of a built-in function: its name (ASCII; the
    catalog's Greek theta of math:sin, cos and tan is "theta"), its
    declared type as XPath 3.1 writes it ("xs:string?", "function(item())
    as xs:anyAtomicType*"; read it in profile xppXPath31, also for a form of
    xppXPath20; a form of xppXPath40 alone is written as XPath 4.0 writes
    it, "(xs:string | xs:integer)": read it in that profile), and whether the form with one parameter less (in the
    same profiles) takes the context item in its place. }
  TLandrixXmlXPathSignatureParam = record
    Name: string;
    SequenceType: string;
    ContextDefault: Boolean;
  end;

  { One form (arity) of a built-in function and the profiles that have
    it, from the function catalog of F&O 3.1 (see
    tools/gen-xpath-signatures.py). Variadic: the last parameter may
    repeat, Arity is the least number of arguments (fn:concat).
    ResultType "none": the function never returns (fn:error). }
  TLandrixXmlXPathSignature = record
    Id: TLandrixXmlXPathFunctionId;
    Profiles: TLandrixXmlXPathProfiles;
    Arity: Integer;
    Variadic: Boolean;
    Params: array of TLandrixXmlXPathSignatureParam;
    ResultType: string;
    Properties: TLandrixXmlXPathFunctionProperties;
  end;

  { Internal, for the XSLT units: the named item types of a static context
    (XPath 4.0 section 2.2.1), xsl:item-type and xsl:record-type }
  TLandrixXmlXPathTypeLookup = class
  public
    { T the type of this name, with its occurrence; False if there is none }
    function FindType(const NamespaceUri, LocalName: TLandrixXmlUtf8;
      out T: TLandrixXmlXPathSequenceType): Boolean; virtual; abstract;
  end;

  { Internal, for the evaluator and the XSLT units: a labeled record type
    (XPath 4.0 section 3.2.10.2) a host language declares }
  TLandrixXmlXPathRecordDef = class
  public
    { never the same in a process, beyond the numbers of the types of the
      library (LandrixXmlXPathRecordType) }
    Number: Int64;
    { the type as its name refers to it; ContentType: its number and
      those of the types it extends }
    TypeRef: TLandrixXmlXPathSequenceType;
    { the fields, those of the extended type first, as a simple record
      type; which are fixed, and which have an initial value }
    Fields: TLandrixXmlXPathSequenceType;
    Fixed: array of Boolean;
    Initial: array of Boolean;
    { the type it extends, nil for none or one of the library }
    Base: TLandrixXmlXPathRecordDef;
    { it has an integrity constraint of its own }
    HasWhere: Boolean;
    { a new Number, and TypeRef for the type of this name that extends the
      type BaseRef (its Kind another one: none) }
    procedure Name(const NamespaceUri, LocalName: TLandrixXmlUtf8; const BaseRef: TLandrixXmlXPathSequenceType);
  end;

  { Namespaces, variables and user functions an expression may use. Not
    thread-safe while declarations are added; compiling only reads it. }
  TLandrixXmlXPathStaticContext = class
  private
    FProfile: TLandrixXmlXPathProfile;
    FXPath10Compatible: Boolean;
    FUnknownCallCode: TLandrixXmlUtf8;
    FDefaultElementNamespace: TLandrixXmlUtf8;
    FBaseUri: TLandrixXmlUtf8;
    FDefaultCollation: TLandrixXmlUtf8;
    FNamedTypes: TLandrixXmlXPathTypeLookup;
    FPrefixes: TLandrixXmlUtf8Array;
    FUris: TLandrixXmlUtf8Array;
    { those of AddNamespacesFrom (each prefix once; replaced as a whole,
      never changed in place), and whether it was called }
    FTreePrefixes: TLandrixXmlUtf8Array;
    FTreeUris: TLandrixXmlUtf8Array;
    FDeriveMissing: Boolean;
    { FVariableCount names (with room for more), and from 32 names on a
      hash table of them (open addressing, -1 free) for DeclareVariable }
    FVariables: TLandrixXmlUtf8Array;
    FVariableCount: Integer;
    FVariableTable: array of Integer;
    FFunctions: TLandrixXmlXPathUserFunctions;
    FLateVariable: Integer;
    function VariableEntry(const Key: TLandrixXmlUtf8): Integer;
    function GetVariableCount: Integer;
    function GetFunctionCount: Integer;
  public
    { the xml and xs prefixes are predeclared; fn too }
    constructor Create;
    { binds Prefix; an empty NamespaceUri undeclares it (a prefix cannot
      stand for no namespace), also xs and fn }
    procedure AddNamespace(const Prefix, NamespaceUri: TLandrixXmlUtf8);
    { For documents whose namespaces are not known in advance: the
      prefixes in scope at the root element of Tree, and its default
      namespace as DefaultElementNamespace. A prefix given with
      AddNamespace (also xs and fn) keeps its namespace. A prefix known
      from neither stands for LandrixXmlUndeclaredPrefixNamespace and the
      prefix from now on, the namespace AutoDeclareNamespaces binds it to
      when a document is loaded, and is no error. Called again it replaces
      what it took from the other tree. }
    procedure AddNamespacesFrom(Tree: TLandrixXmlXPathTree);
    function LookupNamespace(const Prefix: TLandrixXmlUtf8; out NamespaceUri: TLandrixXmlUtf8): Boolean;
    { A variable by its name as written after "$" (a prefix is resolved
      when the expression refers to it; also an EQName: Q, the namespace
      URI in braces, the local name); returns its slot. Declaring a name
      again gives the existing slot. }
    function DeclareVariable(const Name: TLandrixXmlUtf8): Integer;
    function FindVariable(const NamespaceUri, LocalName: TLandrixXmlUtf8): Integer;
    { the slot DeclareVariable gave the variable Name (written as there),
      -1 if it is not declared }
    function VariableSlot(const Name: TLandrixXmlUtf8): Integer;
    { returns the function's index }
    function DeclareFunction(const NamespaceUri, LocalName: TLandrixXmlUtf8; Arity: Integer): Integer;
    function FindFunction(const NamespaceUri, LocalName: TLandrixXmlUtf8; Arity: Integer): Integer;
    { True if a declared function of this name and arity has the flag
      xffLookupOnly and none is without it: a static call or a named
      reference then finds no built-in function of that name either }
    function HidesFunction(const NamespaceUri, LocalName: TLandrixXmlUtf8; Arity: Integer): Boolean;
    { the flags of the declared function Index (see
      TLandrixXmlXPathFunctionFlag); expressions compiled before keep the
      flags they were compiled with }
    procedure SetFunctionFlags(Index: Integer; Flags: TLandrixXmlXPathFunctionFlags);
    { the parameters of the declared function Index, as many as its arity
      (internal) }
    procedure SetFunctionParams(Index: Integer; const Params: TLandrixXmlXPathUserParams);
    { the declared function a static call with Count arguments, by
      position or by keyword, is for: one whose parameters are known and
      with Count in its arity range, else one of the arity Count; -1 if
      there is none }
    function FindDeclaration(const NamespaceUri, LocalName: TLandrixXmlUtf8; Count: Integer): Integer;
    property VariableCount: Integer read GetVariableCount;
    property FunctionCount: Integer read GetFunctionCount;
    { xppXPath20 unless set; every expression keeps the profile it was
      compiled with }
    property Profile: TLandrixXmlXPathProfile read FProfile write FProfile;
    { XPath 1.0 compatibility mode (XPath 2.0 section 2.1.1; False unless
      set), as XSLT uses it for backwards compatible processing: a
      function argument of a single-item type takes the first item, an
      xs:string argument the string value, a numeric one the result of
      fn:number; arithmetic takes the first item of each operand as
      xs:double (NaN for the empty sequence); a general comparison
      follows the rules of XPath 1.0 (a boolean operand makes the other
      its effective boolean value, "<" and the like compare numbers).
      Every expression keeps the mode it was compiled with; the argument
      conversion of a user function follows the caller's mode. }
    property XPath10Compatible: Boolean read FXPath10Compatible write FXPath10Compatible;
    { '' (the default): a call of a function that is not known, or not with
      this number of arguments, is the static error XPST0017. Otherwise such a
      call compiles, and evaluating it raises the W3C error code given here
      without evaluating the arguments (XTDE1425 of XSLT's backwards
      compatible processing; internal). A named function reference stays
      XPST0017. }
    property UnknownCallCode: TLandrixXmlUtf8 read FUnknownCallCode write FUnknownCallCode;
    { The slot of a declared variable (-1, the default: none) whose value the
      body of an inline function reads when it is called, not when the
      function item is made: a global variable of XSLT 4.0 in its own
      declaration, which may be a recursive function (internal). }
    property LateVariable: Integer read FLateVariable write FLateVariable;
    { The default element/type namespace ('' unless set): the namespace
      of an unprefixed name in an element name test (not on the attribute
      axis), in element() and schema-element(), and of an unprefixed
      atomic type name. Attribute, variable and function names are not
      affected, nor is a string cast to xs:QName (as in Saxon) but
      in xppXPath40, where one without a prefix is in this namespace. }
    property DefaultElementNamespace: TLandrixXmlUtf8 read FDefaultElementNamespace
      write FDefaultElementNamespace;
    { The static base URI ('' unless set: there is none), an absolute
      URI (not checked: with a relative one, resolve-uri of a relative
      reference raises FORG0002): the value of fn:static-base-uri(),
      the base of fn:resolve-uri with one argument (FONS0005 without
      one), and the base URI of the
      documents fn:parse-xml, fn:parse-xml-fragment and fn:json-to-xml
      make. Every expression keeps the base URI it was compiled with (a
      function item too, wherever it is called). UTF-8, as every URI. }
    property BaseUri: TLandrixXmlUtf8 read FBaseUri write FBaseUri;
    { The default collation, an absolute URI ('' unless set: the code
      point collation): of the comparison operators on strings and of the
      functions that take a collation, where the call has none. Compiling
      raises FOCH0002 for a collation LandrixXmlXPathCollationKnown does
      not know. }
    property DefaultCollation: TLandrixXmlUtf8 read FDefaultCollation write FDefaultCollation;
    { internal: the named item types of xppXPath40 besides those of the
      library (nil: none; not owned) }
    property NamedTypes: TLandrixXmlXPathTypeLookup read FNamedTypes write FNamedTypes;
  end;

  { Internal, for the evaluator: the compiled form of an expression, immutable
    and reference counted (hold it through an IInterface), so that it can
    outlive the TLandrixXmlXPathExpression it was compiled for (function items
    keep it). }
  TLandrixXmlXPathCode = class(TInterfacedObject)
  private
    FText: TLandrixXmlUtf8;
    FNodes: TLandrixXmlXPathAstNodes;
    FRoot: Integer;
    FSlotCount: Integer;
    FFirstLocalSlot: Integer;
    FSerial: Int64;
    FProfile: TLandrixXmlXPathProfile;
    FXPath10Compatible: Boolean;
    FDefaultElementNamespace: TLandrixXmlUtf8;
    FNsPrefixes: TLandrixXmlUtf8Array;
    FNsUris: TLandrixXmlUtf8Array;
    FTreePrefixes: TLandrixXmlUtf8Array;
    FTreeUris: TLandrixXmlUtf8Array;
    FDeriveMissing: Boolean;
    FIsCall: Boolean;
    { the user functions of the static context, kept if the expression
      uses fn:function-lookup }
    FUserFunctions: TLandrixXmlXPathUserFunctions;
    FBaseUri: TLandrixXmlUtf8;
    FCollation: TLandrixXmlXPathCollation;
    function GetNode(Index: Integer): TLandrixXmlXPathAstNode;
    function GetNodeCount: Integer;
    { called once, after an interface holds the object: a failed compile
      frees it through that reference }
    procedure Compile(const Text: TLandrixXmlUtf8; Context: TLandrixXmlXPathStaticContext);
  public
    { The code of a call of the built-in function Id with Arity arguments,
      argument K the value of local slot K (FirstLocalSlot 0, SlotCount
      Arity), compiled for Profile without XPath 1.0 compatibility: the
      evaluator calls a function item of a built-in function through it.
      If the form of Id that is implemented has more parameters
      (xppXPath40), their defaults are the other arguments.
      The namespaces, the default element namespace and the user
      functions are those of Namespaces (shared with it; nil: xml, xs and
      fn), the static base URI is BaseUri, Collation the default
      collation. Ref holds the result. }
    class function CreateCall(Id: TLandrixXmlXPathFunctionId; Arity: Integer; Profile: TLandrixXmlXPathProfile;
      Namespaces: TLandrixXmlXPathCode; const BaseUri: TLandrixXmlUtf8; Collation: TLandrixXmlXPathCollation;
      out Ref: IInterface): TLandrixXmlXPathCode;
    { The namespaces of the static context when the expression was compiled
      (xml, xs and fn included); a cast to xs:QName resolves its prefix
      with them. False if Prefix is not bound. }
    function LookupNamespace(const Prefix: TLandrixXmlUtf8; out NamespaceUri: TLandrixXmlUtf8): Boolean;
    { fn:function-lookup: the named function reference to the function
      NamespaceUri:LocalName#Arity of the static context the expression
      was compiled with (a user function first, then the built-ins of the
      profile), as the parser makes it for name#Arity; False if there is
      none. Prefix is the prefix function-name gives a user function. }
    function LookupFunction(const NamespaceUri, LocalName, Prefix: TLandrixXmlUtf8; Arity: Integer;
      out Node: TLandrixXmlXPathAstNode): Boolean;
    property Text: TLandrixXmlUtf8 read FText;
    property Root: Integer read FRoot;
    property Nodes[Index: Integer]: TLandrixXmlXPathAstNode read GetNode;
    { internal: all nodes, for the evaluator (do not change them) }
    property NodeArray: TLandrixXmlXPathAstNodes read FNodes;
    property NodeCount: Integer read GetNodeCount;
    { the number of variable slots: the static context's variables, then
      those of for, some and every in the expression }
    property SlotCount: Integer read FSlotCount;
    { the first slot of for, some and every (the static context's
      variable count when compiled) }
    property FirstLocalSlot: Integer read FFirstLocalSlot;
    { a number counted up (under a lock) for every expression created, so
      that no two expressions of a process share it: it tells an
      expression from a later one at the same address (the evaluator
      keeps values per expression) }
    property Serial: Int64 read FSerial;
    { made by CreateCall: it has no part worth keeping a value of, so the
      evaluator keeps none (no cache entry; Serial is 0) }
    property IsCall: Boolean read FIsCall;
    { the static context's profile when compiled }
    property Profile: TLandrixXmlXPathProfile read FProfile;
    { the static context's XPath 1.0 compatibility mode when compiled }
    property XPath10Compatible: Boolean read FXPath10Compatible;
    { the static context's default element/type namespace when compiled }
    property DefaultElementNamespace: TLandrixXmlUtf8 read FDefaultElementNamespace;
    { the static context's static base URI when compiled }
    property BaseUri: TLandrixXmlUtf8 read FBaseUri;
    { the static context's default collation when compiled }
    property Collation: TLandrixXmlXPathCollation read FCollation;
  end;

  { A compiled expression; immutable, usable from several threads. The
    properties are those of TLandrixXmlXPathCode. }
  TLandrixXmlXPathExpression = class
  private
    FCode: TLandrixXmlXPathCode;
    { keeps FCode }
    FCodeRef: IInterface;
    FHostObject: TObject;
    function GetText: TLandrixXmlUtf8;
    function GetRoot: Integer;
    function GetNode(Index: Integer): TLandrixXmlXPathAstNode;
    function GetNodeArray: TLandrixXmlXPathAstNodes;
    function GetNodeCount: Integer;
    function GetSlotCount: Integer;
    function GetFirstLocalSlot: Integer;
    function GetSerial: Int64;
    function GetProfile: TLandrixXmlXPathProfile;
    function GetXPath10Compatible: Boolean;
    function GetDefaultElementNamespace: TLandrixXmlUtf8;
  public
    { Compiles Text. Context may be nil (no namespaces besides xml, xs and
      fn, no variables, no user functions, profile xppXPath20). Raises
      ELandrixXmlXPathError. }
    constructor Create(const Text: TLandrixXmlUtf8; Context: TLandrixXmlXPathStaticContext);
    function LookupNamespace(const Prefix: TLandrixXmlUtf8; out NamespaceUri: TLandrixXmlUtf8): Boolean;
    { internal: the compiled form (lives as long as the expression or longer
      while something holds it) }
    property Code: TLandrixXmlXPathCode read FCode;
    { internal: what the host language keeps with the expression, not owned
      (the XSLT units: the TXsltItemPattern of a pattern) }
    property HostObject: TObject read FHostObject write FHostObject;
    { the expression as it was given, in UTF-8 }
    property Text: TLandrixXmlUtf8 read GetText;
    { internal: the syntax tree }
    property Root: Integer read GetRoot;
    property Nodes[Index: Integer]: TLandrixXmlXPathAstNode read GetNode;
    property NodeArray: TLandrixXmlXPathAstNodes read GetNodeArray;
    property NodeCount: Integer read GetNodeCount;
    property SlotCount: Integer read GetSlotCount;
    property FirstLocalSlot: Integer read GetFirstLocalSlot;
    property Serial: Int64 read GetSerial;
    property Profile: TLandrixXmlXPathProfile read GetProfile;
    property XPath10Compatible: Boolean read GetXPath10Compatible;
    property DefaultElementNamespace: TLandrixXmlUtf8 read GetDefaultElementNamespace;
  end;

const
  { the collations: the code point collation, and the one of XPath 3.1
    (profiles xppXPath31 and xppXPath40) that takes the ASCII letters a to
    z for A to Z }
  LandrixXmlXPathCodepointCollation = 'http://www.w3.org/2005/xpath-functions/collation/codepoint';
  LandrixXmlXPathHtmlAsciiCollation =
    'http://www.w3.org/2005/xpath-functions/collation/html-ascii-case-insensitive';
  { of XPath 4.0 (profile xppXPath40): strings compare as their
    fn:lower-case does }
  LandrixXmlXPathUnicodeCollation =
    'http://www.w3.org/2005/xpath-functions/collation/unicode-case-insensitive';

  { the URI of each collation }
  LandrixXmlXPathCollationUris: array[TLandrixXmlXPathCollation] of string = (LandrixXmlXPathCodepointCollation,
    LandrixXmlXPathHtmlAsciiCollation, LandrixXmlXPathUnicodeCollation, LandrixXmlXPathHtmlAsciiCollation);

{ Whether Profile has the collation Uri (absolute), and which one it is
  (xclCodepoint if the result is False). }
function LandrixXmlXPathCollationKnown(const Uri: TLandrixXmlUtf8; Profile: TLandrixXmlXPathProfile;
  out Collation: TLandrixXmlXPathCollation): Boolean;

{ The error code of a QName as ELandrixXmlXPathError.XPathCode holds it:
  LocalName in the W3C error namespace, else Q, NamespaceUri in curly
  brackets and LocalName (also with an empty NamespaceUri); '' if
  LocalName is empty. To compare XPathCode with a code of one's own. }
function LandrixXmlXPathErrorCodeName(const NamespaceUri, LocalName: string): string;

  { The name and number of arguments of a built-in function, for messages
    and the evaluator. }
function LandrixXmlXPathFunctionName(Id: TLandrixXmlXPathFunctionId): string;
{ "xs:" and the local name of an atomic type; "node()" for xikNode,
  "function(*)" for xikFunction, "map(*)" and "array(*)" for xikMap and
  xikArray. }
function LandrixXmlXPathAtomicTypeName(T: TLandrixXmlXPathItemKind): string;
{ The atomic or list type (xs:NMTOKENS, xs:IDREFS, xs:ENTITIES, no
  sequence types) with this local name in the xs namespace; xikNone if it
  is not supported. }
function LandrixXmlXPathAtomicTypeByName(const LocalName: TLandrixXmlUtf8): TLandrixXmlXPathItemKind;
{ Whether a built-in function (in the fn or the math namespace, or a
  constructor in the xs namespace) has this name and takes Arity arguments (a negative
  Arity: any number) in Profile; for function-available() of the XSLT
  units. }
function LandrixXmlXPathBuiltinExists(const NamespaceUri, LocalName: TLandrixXmlUtf8; Arity: Integer;
  Profile: TLandrixXmlXPathProfile): Boolean;
{ The signatures of the built-in functions: their number, signature
  Index (0-based, grouped by function in the order of
  TLandrixXmlXPathFunctionId), and the form of Id that takes Arity
  arguments in Profile (False if there is none). Of XPath 4.0 the list of
  all has the functions that are new there, each in its longest form, and
  the longer forms of round, path, doc, doc-available, parse-xml,
  parse-xml-fragment, map:get and array:get (their types written as XPath
  4.0 writes them), but not the other new signatures: for xppXPath40 FindSignature gives
  the parameter names of 4.0 and also finds the forms whose missing arguments
  have a default; the types are those of 4.0 too, but for the parameters
  and results whose new types are not supported yet (the options of
  functions of 3.1: those of 3.1). }
{ internal, as the two functions after it }
function LandrixXmlXPathSignatureCount: Integer;
function LandrixXmlXPathSignatureAt(Index: Integer): TLandrixXmlXPathSignature;
function LandrixXmlXPathFindSignature(Id: TLandrixXmlXPathFunctionId; Arity: Integer;
  Profile: TLandrixXmlXPathProfile; out Signature: TLandrixXmlXPathSignature): Boolean;

{ Internal, for the evaluator: a number counted up under a lock, never the
  same twice in a process (the serials of expressions and of user function
  definitions). }
function LandrixXmlXPathNextSerial: Int64;
{ Internal, for the evaluator: the labeled record type Index (from 1; False
  beyond the last) of XPath 4.0, its local name in the namespace fn and its
  fields as a simple record type. }
function LandrixXmlXPathRecordType(Index: Integer; out LocalName, Fields: string): Boolean;
{ Internal, for the evaluator: whether the labeled record type A is B or
  extends it }
function LandrixXmlXPathRecordExtends(const A, B: TLandrixXmlXPathSequenceType): Boolean;
{ Internal, for the evaluator: whether the labeled record types A and B are of
  one hierarchy (one the base of the other, or both with a common base) }
function LandrixXmlXPathRecordRelated(const A, B: TLandrixXmlXPathSequenceType): Boolean;
{ Internal, for the XSLT units: the simple record type with these fields }
function LandrixXmlXPathSimpleRecord(const Names: TLandrixXmlUtf8Array;
  const Types: array of TLandrixXmlXPathSequenceType): TLandrixXmlXPathSequenceType;

{ Parses an XPath 2.0 SequenceType ("xs:decimal?", "element(a)*",
  "document-node(element(*, xs:untyped))", "empty-sequence()"); the
  prefixes are Context's (nil: xml, xs and fn). Raises
  ELandrixXmlXPathError (XPST0003 syntax, XPST0081 prefix, XPST0051
  unknown or unsupported atomic type, XPST0008 unknown type name or
  schema-element()). }
function LandrixXmlXPathParseSequenceType(const Text: TLandrixXmlUtf8;
  Context: TLandrixXmlXPathStaticContext): TLandrixXmlXPathSequenceType;
{ A sequence type as XPath writes it, for messages (a name in a
  namespace as Q, the URI in curly brackets, and the local name). }
function LandrixXmlXPathSequenceTypeName(const T: TLandrixXmlXPathSequenceType): string;

{ The number of parts of a function, map, array, choice or record type
  (two for each field of a record and up to two of a JNode test, the key
  and the type of the value; 0 for the wildcards function(*),
  map(*), array(*) and record(*), for the name of a labeled record type
  and for the other kinds) and
  part I (0-based; see ILandrixXmlXPathTypeParts). }
function LandrixXmlXPathTypePartCount(const T: TLandrixXmlXPathSequenceType): Integer;
function LandrixXmlXPathTypePart(const T: TLandrixXmlXPathSequenceType; I: Integer): TLandrixXmlXPathSequenceType;
{ The function type T was read in the profile xppXPath40, where the
  parameter types of a function that matches it are the same as T's (in
  XPath 3.1 they may be more general) }
function LandrixXmlXPathTypeInvariant(const T: TLandrixXmlXPathSequenceType): Boolean;
{ T is an atomic type, an enumeration or a choice of only these (a
  generalized atomic type of XPath 4.0) }
function LandrixXmlXPathTypeIsAtomic(const T: TLandrixXmlXPathSequenceType): Boolean;

implementation

var
  ExpressionCounter: Int64 = 0;
  CounterLock: TMultiReadExclusiveWriteSynchronizer;

const
  MathNamespace = 'http://www.w3.org/2005/xpath-functions/math';
  MapNamespace = 'http://www.w3.org/2005/xpath-functions/map';
  ArrayNamespace = 'http://www.w3.org/2005/xpath-functions/array';

type
  TFunctionInfo = record
    Name: string;
    Xs: Boolean;
  end;

  { a parameter of the generated signature table }
  TSignatureParamRow = record
    Name: string;
    SequenceType: string;
    ContextDefault: Boolean;
  end;

  { a row of the generated signature table; its parameters are
    SignatureParams[FirstParam .. FirstParam + Arity - 1] }
  TSignatureRow = record
    Id: TLandrixXmlXPathFunctionId;
    Profiles: TLandrixXmlXPathProfiles;
    Arity: Integer;
    Variadic: Boolean;
    FirstParam: Integer;
    ResultType: string;
    Properties: TLandrixXmlXPathFunctionProperties;
  end;

  { a parameter and a function of the generated table for XPath 4.0 }
  TSignature40ParamRow = record
    Name: string;
    Default: string;
    Focus: Boolean;
    { the type where the argument is converted to it before the call (''
      elsewhere: the type of the form), and the expression that stands for
      the empty sequence then ('' if the function takes that) }
    SequenceType: string;
    Empty: string;
  end;
  TSignature40Row = record
    Required: Integer;
    Count: Integer;
    FirstParam: Integer;
    Variadic: Boolean;
    { '' if it is that of the form }
    ResultType: string;
  end;
  { a labeled record type of XPath 4.0 }
  TRecordType40Row = record
    LocalName: string;
    Fields: string;
  end;

{$I LandrixXmlXPathSignatures.inc}
{$I LandrixXmlXPathSignatures40.inc}

const
  Functions: array[TLandrixXmlXPathFunctionId] of TFunctionInfo = (
    (Name: 'not'; Xs: False),
    (Name: 'true'; Xs: False),
    (Name: 'false'; Xs: False),
    (Name: 'boolean'; Xs: False),
    (Name: 'count'; Xs: False),
    (Name: 'sum'; Xs: False),
    (Name: 'avg'; Xs: False),
    (Name: 'min'; Xs: False),
    (Name: 'max'; Xs: False),
    (Name: 'exists'; Xs: False),
    (Name: 'empty'; Xs: False),
    (Name: 'string'; Xs: False),
    (Name: 'string-length'; Xs: False),
    (Name: 'normalize-space'; Xs: False),
    (Name: 'concat'; Xs: False),
    (Name: 'string-join'; Xs: False),
    (Name: 'substring'; Xs: False),
    (Name: 'substring-before'; Xs: False),
    (Name: 'substring-after'; Xs: False),
    (Name: 'contains'; Xs: False),
    (Name: 'starts-with'; Xs: False),
    (Name: 'ends-with'; Xs: False),
    (Name: 'upper-case'; Xs: False),
    (Name: 'lower-case'; Xs: False),
    (Name: 'translate'; Xs: False),
    (Name: 'matches'; Xs: False),
    (Name: 'replace'; Xs: False),
    (Name: 'tokenize'; Xs: False),
    (Name: 'string-to-codepoints'; Xs: False),
    (Name: 'codepoints-to-string'; Xs: False),
    (Name: 'number'; Xs: False),
    (Name: 'abs'; Xs: False),
    (Name: 'round'; Xs: False),
    (Name: 'round-half-to-even'; Xs: False),
    (Name: 'floor'; Xs: False),
    (Name: 'ceiling'; Xs: False),
    (Name: 'name'; Xs: False),
    (Name: 'local-name'; Xs: False),
    (Name: 'namespace-uri'; Xs: False),
    (Name: 'root'; Xs: False),
    (Name: 'position'; Xs: False),
    (Name: 'last'; Xs: False),
    (Name: 'reverse'; Xs: False),
    (Name: 'distinct-values'; Xs: False),
    (Name: 'subsequence'; Xs: False),
    (Name: 'index-of'; Xs: False),
    (Name: 'data'; Xs: False),
    (Name: 'exactly-one'; Xs: False),
    (Name: 'zero-or-one'; Xs: False),
    (Name: 'one-or-more'; Xs: False),
    (Name: 'current'; Xs: False),
    (Name: 'document'; Xs: False),
    (Name: 'string'; Xs: True),
    (Name: 'boolean'; Xs: True),
    (Name: 'decimal'; Xs: True),
    (Name: 'integer'; Xs: True),
    (Name: 'double'; Xs: True),
    (Name: 'float'; Xs: True),
    (Name: 'date'; Xs: True),
    (Name: 'dateTime'; Xs: True),
    (Name: 'time'; Xs: True),
    (Name: 'anyURI'; Xs: True),
    (Name: 'untypedAtomic'; Xs: True),
    (Name: 'nonPositiveInteger'; Xs: True),
    (Name: 'negativeInteger'; Xs: True),
    (Name: 'long'; Xs: True),
    (Name: 'int'; Xs: True),
    (Name: 'short'; Xs: True),
    (Name: 'byte'; Xs: True),
    (Name: 'nonNegativeInteger'; Xs: True),
    (Name: 'unsignedLong'; Xs: True),
    (Name: 'unsignedInt'; Xs: True),
    (Name: 'unsignedShort'; Xs: True),
    (Name: 'unsignedByte'; Xs: True),
    (Name: 'positiveInteger'; Xs: True),
    (Name: 'normalizedString'; Xs: True),
    (Name: 'token'; Xs: True),
    (Name: 'language'; Xs: True),
    (Name: 'NMTOKEN'; Xs: True),
    (Name: 'Name'; Xs: True),
    (Name: 'NCName'; Xs: True),
    (Name: 'ID'; Xs: True),
    (Name: 'IDREF'; Xs: True),
    (Name: 'ENTITY'; Xs: True),
    (Name: 'duration'; Xs: True),
    (Name: 'yearMonthDuration'; Xs: True),
    (Name: 'dayTimeDuration'; Xs: True),
    (Name: 'years-from-duration'; Xs: False),
    (Name: 'months-from-duration'; Xs: False),
    (Name: 'days-from-duration'; Xs: False),
    (Name: 'hours-from-duration'; Xs: False),
    (Name: 'minutes-from-duration'; Xs: False),
    (Name: 'seconds-from-duration'; Xs: False),
    (Name: 'year-from-dateTime'; Xs: False),
    (Name: 'month-from-dateTime'; Xs: False),
    (Name: 'day-from-dateTime'; Xs: False),
    (Name: 'hours-from-dateTime'; Xs: False),
    (Name: 'minutes-from-dateTime'; Xs: False),
    (Name: 'seconds-from-dateTime'; Xs: False),
    (Name: 'timezone-from-dateTime'; Xs: False),
    (Name: 'year-from-date'; Xs: False),
    (Name: 'month-from-date'; Xs: False),
    (Name: 'day-from-date'; Xs: False),
    (Name: 'timezone-from-date'; Xs: False),
    (Name: 'hours-from-time'; Xs: False),
    (Name: 'minutes-from-time'; Xs: False),
    (Name: 'seconds-from-time'; Xs: False),
    (Name: 'timezone-from-time'; Xs: False),
    (Name: 'adjust-dateTime-to-timezone'; Xs: False),
    (Name: 'adjust-date-to-timezone'; Xs: False),
    (Name: 'adjust-time-to-timezone'; Xs: False),
    (Name: 'dateTime'; Xs: False),
    (Name: 'current-dateTime'; Xs: False),
    (Name: 'current-date'; Xs: False),
    (Name: 'current-time'; Xs: False),
    (Name: 'implicit-timezone'; Xs: False),
    (Name: 'gYearMonth'; Xs: True),
    (Name: 'gYear'; Xs: True),
    (Name: 'gMonthDay'; Xs: True),
    (Name: 'gDay'; Xs: True),
    (Name: 'gMonth'; Xs: True),
    (Name: 'hexBinary'; Xs: True),
    (Name: 'base64Binary'; Xs: True),
    (Name: 'QName'; Xs: True),
    (Name: 'QName'; Xs: False),
    (Name: 'prefix-from-QName'; Xs: False),
    (Name: 'local-name-from-QName'; Xs: False),
    (Name: 'namespace-uri-from-QName'; Xs: False),
    (Name: 'node-name'; Xs: False),
    (Name: 'resolve-QName'; Xs: False),
    (Name: 'namespace-uri-for-prefix'; Xs: False),
    (Name: 'in-scope-prefixes'; Xs: False),
    (Name: 'deep-equal'; Xs: False),
    (Name: 'compare'; Xs: False),
    (Name: 'codepoint-equal'; Xs: False),
    (Name: 'default-collation'; Xs: False),
    (Name: 'remove'; Xs: False),
    (Name: 'insert-before'; Xs: False),
    (Name: 'unordered'; Xs: False),
    (Name: 'error'; Xs: False),
    (Name: 'encode-for-uri'; Xs: False),
    (Name: 'iri-to-uri'; Xs: False),
    (Name: 'escape-html-uri'; Xs: False),
    (Name: 'resolve-uri'; Xs: False),
    (Name: 'lang'; Xs: False),
    (Name: 'trace'; Xs: False),
    (Name: 'doc'; Xs: False),
    (Name: 'doc-available'; Xs: False),
    (Name: 'document-uri'; Xs: False),
    (Name: 'normalize-unicode'; Xs: False),
    (Name: 'nilled'; Xs: False),
    (Name: 'static-base-uri'; Xs: False),
    (Name: 'base-uri'; Xs: False),
    (Name: 'collection'; Xs: False),
    (Name: 'id'; Xs: False),
    (Name: 'idref'; Xs: False),
    (Name: 'format-number'; Xs: False),
    (Name: 'format-dateTime'; Xs: False),
    (Name: 'format-date'; Xs: False),
    (Name: 'format-time'; Xs: False),
    (Name: 'head'; Xs: False),
    (Name: 'tail'; Xs: False),
    (Name: 'contains-token'; Xs: False),
    (Name: 'has-children'; Xs: False),
    (Name: 'innermost'; Xs: False),
    (Name: 'outermost'; Xs: False),
    (Name: 'path'; Xs: False),
    (Name: 'format-integer'; Xs: False),
    (Name: 'analyze-string'; Xs: False),
    (Name: 'parse-xml'; Xs: False),
    (Name: 'parse-xml-fragment'; Xs: False),
    (Name: 'serialize'; Xs: False),
    (Name: 'pi'; Xs: False),
    (Name: 'exp'; Xs: False),
    (Name: 'exp10'; Xs: False),
    (Name: 'log'; Xs: False),
    (Name: 'log10'; Xs: False),
    (Name: 'pow'; Xs: False),
    (Name: 'sqrt'; Xs: False),
    (Name: 'sin'; Xs: False),
    (Name: 'cos'; Xs: False),
    (Name: 'tan'; Xs: False),
    (Name: 'asin'; Xs: False),
    (Name: 'acos'; Xs: False),
    (Name: 'atan'; Xs: False),
    (Name: 'atan2'; Xs: False),
    (Name: 'numeric'; Xs: True),
    (Name: 'function-name'; Xs: False),
    (Name: 'function-arity'; Xs: False),
    (Name: 'for-each'; Xs: False),
    (Name: 'filter'; Xs: False),
    (Name: 'fold-left'; Xs: False),
    (Name: 'fold-right'; Xs: False),
    (Name: 'for-each-pair'; Xs: False),
    (Name: 'sort'; Xs: False),
    (Name: 'function-lookup'; Xs: False),
    (Name: 'merge'; Xs: False),
    (Name: 'size'; Xs: False),
    (Name: 'keys'; Xs: False),
    (Name: 'contains'; Xs: False),
    (Name: 'get'; Xs: False),
    (Name: 'find'; Xs: False),
    (Name: 'put'; Xs: False),
    (Name: 'entry'; Xs: False),
    (Name: 'remove'; Xs: False),
    (Name: 'for-each'; Xs: False),
    (Name: 'size'; Xs: False),
    (Name: 'get'; Xs: False),
    (Name: 'put'; Xs: False),
    (Name: 'append'; Xs: False),
    (Name: 'subarray'; Xs: False),
    (Name: 'remove'; Xs: False),
    (Name: 'insert-before'; Xs: False),
    (Name: 'head'; Xs: False),
    (Name: 'tail'; Xs: False),
    (Name: 'reverse'; Xs: False),
    (Name: 'join'; Xs: False),
    (Name: 'flatten'; Xs: False),
    (Name: 'for-each'; Xs: False),
    (Name: 'filter'; Xs: False),
    (Name: 'fold-left'; Xs: False),
    (Name: 'fold-right'; Xs: False),
    (Name: 'for-each-pair'; Xs: False),
    (Name: 'sort'; Xs: False),
    (Name: 'unparsed-text'; Xs: False),
    (Name: 'unparsed-text-lines'; Xs: False),
    (Name: 'unparsed-text-available'; Xs: False),
    (Name: 'parse-json'; Xs: False),
    (Name: 'json-doc'; Xs: False),
    (Name: 'json-to-xml'; Xs: False),
    (Name: 'xml-to-json'; Xs: False),
    (Name: 'random-number-generator'; Xs: False),
    (Name: 'apply'; Xs: False),
    (Name: 'default-language'; Xs: False),
    (Name: 'environment-variable'; Xs: False),
    (Name: 'available-environment-variables'; Xs: False),
    (Name: 'element-with-id'; Xs: False),
    (Name: 'collation-key'; Xs: False),
    (Name: 'parse-ietf-date'; Xs: False),
    (Name: 'uri-collection'; Xs: False),
    (Name: 'dateTimeStamp'; Xs: True),
    (Name: 'error'; Xs: True),
    (Name: 'NMTOKENS'; Xs: True),
    (Name: 'IDREFS'; Xs: True),
    (Name: 'ENTITIES'; Xs: True),
    (Name: 'identity'; Xs: False),
    (Name: 'void'; Xs: False),
    (Name: 'foot'; Xs: False),
    (Name: 'trunk'; Xs: False),
    (Name: 'items-at'; Xs: False),
    (Name: 'slice'; Xs: False),
    (Name: 'replicate'; Xs: False),
    (Name: 'insert-separator'; Xs: False),
    (Name: 'characters'; Xs: False),
    (Name: 'is-NaN'; Xs: False),
    (Name: 'atomic-equal'; Xs: False),
    (Name: 'all-equal'; Xs: False),
    (Name: 'all-different'; Xs: False),
    (Name: 'duplicate-values'; Xs: False),
    (Name: 'index-where'; Xs: False),
    (Name: 'take-while'; Xs: False),
    (Name: 'drop-while'; Xs: False),
    (Name: 'some'; Xs: False),
    (Name: 'every'; Xs: False),
    (Name: 'highest'; Xs: False),
    (Name: 'lowest'; Xs: False),
    (Name: 'partition'; Xs: False),
    (Name: 'scan'; Xs: False),
    (Name: 'while-do'; Xs: False),
    (Name: 'do-until'; Xs: False),
    (Name: 'starts-with-subsequence'; Xs: False),
    (Name: 'ends-with-subsequence'; Xs: False),
    (Name: 'contains-subsequence'; Xs: False),
    (Name: 'partial-apply'; Xs: False),
    (Name: 'op'; Xs: False),
    (Name: 'distinct-ordered-nodes'; Xs: False),
    (Name: 'siblings'; Xs: False),
    (Name: 'transitive-closure'; Xs: False),
    (Name: 'substring-before-last'; Xs: False),
    (Name: 'substring-after-last'; Xs: False),
    (Name: 'index-of-substring'; Xs: False),
    (Name: 'e'; Xs: False),
    (Name: 'cosh'; Xs: False),
    (Name: 'sinh'; Xs: False),
    (Name: 'tanh'; Xs: False),
    (Name: 'empty'; Xs: False),
    (Name: 'entries'; Xs: False),
    (Name: 'items'; Xs: False),
    (Name: 'filter'; Xs: False),
    (Name: 'build'; Xs: False),
    (Name: 'empty'; Xs: False),
    (Name: 'foot'; Xs: False),
    (Name: 'trunk'; Xs: False),
    (Name: 'slice'; Xs: False),
    (Name: 'build'; Xs: False),
    (Name: 'items'; Xs: False),
    (Name: 'split'; Xs: False),
    (Name: 'index-where'; Xs: False),
    (Name: 'index-of'; Xs: False),
    (Name: 'generate'; Xs: False),
    (Name: 'sort-by'; Xs: False),
    (Name: 'sort-with'; Xs: False),
    (Name: 'char'; Xs: False),
    (Name: 'trim-space'; Xs: False),
    (Name: 'pad-string'; Xs: False),
    (Name: 'collation'; Xs: False),
    (Name: 'collation-available'; Xs: False),
    (Name: 'matching-segments'; Xs: False),
    (Name: 'parse-integer'; Xs: False),
    (Name: 'divide-decimals'; Xs: False),
    (Name: 'build-dateTime'; Xs: False),
    (Name: 'parts-of-dateTime'; Xs: False),
    (Name: 'unix-dateTime'; Xs: False),
    (Name: 'days-in-month'; Xs: False),
    (Name: 'seconds'; Xs: False),
    (Name: 'duration-to-seconds'; Xs: False),
    (Name: 'type-of'; Xs: False),
    (Name: 'schema-type'; Xs: False),
    (Name: 'atomic-type-annotation'; Xs: False),
    (Name: 'node-type-annotation'; Xs: False),
    (Name: 'parse-QName'; Xs: False),
    (Name: 'expanded-QName'; Xs: False),
    (Name: 'message'; Xs: False),
    (Name: 'in-scope-namespaces'; Xs: False),
    (Name: 'location'; Xs: False),
    (Name: 'system-properties'; Xs: False),
    (Name: 'function-annotations'; Xs: False),
    (Name: 'sort-by'; Xs: False),
    (Name: 'sort-with'; Xs: False),
    (Name: 'generate-id'; Xs: False),
    (Name: 'unparsed-binary'; Xs: False),
    (Name: 'decode-from-uri'; Xs: False),
    (Name: 'parse-uri'; Xs: False),
    (Name: 'build-uri'; Xs: False),
    (Name: 'hash'; Xs: False),
    (Name: 'regex'; Xs: False),
    (Name: 'parse-csv'; Xs: False),
    (Name: 'csv-doc'; Xs: False),
    (Name: 'csv-to-xml'; Xs: False),
    (Name: 'element-to-map-plan'; Xs: False),
    (Name: 'element-to-map'; Xs: False),
    (Name: 'map-to-element'; Xs: False),
    (Name: 'update'; Xs: False),
    (Name: 'jtree'; Xs: False),
    (Name: 'jkey'; Xs: False),
    (Name: 'jvalue'; Xs: False),
    (Name: 'members'; Xs: False),
    (Name: 'of-members'; Xs: False),
    (Name: 'graphemes'; Xs: False)
  );

  { local names in the xs namespace; empty for the labels without one }
  AtomicNames: array[TLandrixXmlXPathItemKind] of string = ('', 'untypedAtomic', 'string', 'anyURI',
    'boolean', 'integer', 'decimal', 'double', 'date', 'dateTime', 'time', 'float', 'anyAtomicType', '',
    'nonPositiveInteger', 'negativeInteger', 'long', 'int', 'short', 'byte', 'nonNegativeInteger',
    'unsignedLong', 'unsignedInt', 'unsignedShort', 'unsignedByte', 'positiveInteger',
    'normalizedString', 'token', 'language', 'NMTOKEN', 'Name', 'NCName', 'ID', 'IDREF', 'ENTITY',
    'duration', 'yearMonthDuration', 'dayTimeDuration', 'gYearMonth', 'gYear', 'gMonthDay', 'gDay', 'gMonth',
    'hexBinary', 'base64Binary', 'QName', 'numeric', '', '', '', 'dateTimeStamp', 'error', 'NMTOKENS', 'IDREFS',
    'ENTITIES', '');
  { the types XPath 3.1 with XML Schema 1.1 has (not xppXPath20), and
    those of them no sequence type can name }
  XPath31Types = [xikNumeric, xikDateTimeStamp, xikError, xikNMTOKENS, xikIDREFS, xikENTITIES];
  ListTypes = [xikNMTOKENS, xikIDREFS, xikENTITIES];

function LandrixXmlXPathCollationKnown(const Uri: TLandrixXmlUtf8; Profile: TLandrixXmlXPathProfile;
  out Collation: TLandrixXmlXPathCollation): Boolean;
begin
  Collation := xclCodepoint;
  if (Profile = xppXPath40) and (Uri = LandrixXmlXPathHtmlAsciiCollation) then
    Collation := xclHtmlAsciiLower
  else if (Profile <> xppXPath20) and (Uri = LandrixXmlXPathHtmlAsciiCollation) then
    Collation := xclHtmlAscii
  else if (Profile = xppXPath40) and (Uri = LandrixXmlXPathUnicodeCollation) then
    Collation := xclUnicode;
  Result := (Collation <> xclCodepoint) or (Uri = LandrixXmlXPathCodepointCollation);
end;

{ The usual prefix of the namespace of a built-in function: xs for the
  constructors, math, map, array or fn. (No sets here or for any function
  of XPath 4.0: a set has room for the ordinals up to 255 only.) }
function FunctionPrefix(Id: TLandrixXmlXPathFunctionId): string;
begin
  if Functions[Id].Xs then
  begin
    Result := 'xs';
    Exit;
  end;
  case Id of
    xfnMathPi .. xfnMathAtan2, xfnMathE .. xfnMathTanh: Result := 'math';
    xfnMapMerge .. xfnMapForEach, xfnMapEmpty .. xfnMapBuild: Result := 'map';
    xfnArraySize .. xfnArraySort, xfnArrayEmpty .. xfnArrayIndexOf, xfnArraySortBy .. xfnArraySortWith,
    xfnArrayMembers .. xfnArrayOfMembers:
      Result := 'array';
  else
    Result := '';
  end;
end;

{ The last function that Profile may have: the table is searched up to it }
function LastFunction(Profile: TLandrixXmlXPathProfile): TLandrixXmlXPathFunctionId;
begin
  if Profile = xppXPath40 then
    Result := High(TLandrixXmlXPathFunctionId)
  else
    Result := xfnXsENTITIES;
end;

function LandrixXmlXPathFunctionName(Id: TLandrixXmlXPathFunctionId): string;
begin
  Result := FunctionPrefix(Id);
  if Result = '' then
    Result := Functions[Id].Name
  else
    Result := Result + ':' + Functions[Id].Name;
end;

{ the namespace of a built-in function: xs for the constructors, the
  math, map or array namespace, or fn }
function FunctionUri(Id: TLandrixXmlXPathFunctionId): TLandrixXmlUtf8;
begin
  if Functions[Id].Xs then
  begin
    Result := LandrixXmlXPathSchemaNamespace;
    Exit;
  end;
  case Id of
    xfnMathPi .. xfnMathAtan2, xfnMathE .. xfnMathTanh: Result := MathNamespace;
    xfnMapMerge .. xfnMapForEach, xfnMapEmpty .. xfnMapBuild: Result := MapNamespace;
    xfnArraySize .. xfnArraySort, xfnArrayEmpty .. xfnArrayIndexOf, xfnArraySortBy .. xfnArraySortWith,
    xfnArrayMembers .. xfnArrayOfMembers:
      Result := ArrayNamespace;
  else
    Result := LandrixXmlXPathFunctionNamespace;
  end;
end;

function LandrixXmlXPathAtomicTypeName(T: TLandrixXmlXPathItemKind): string;
begin
  if T = xikNode then
    Result := 'node()'
  else if T = xikFunction then
    Result := 'function(*)'
  else if T = xikMap then
    Result := 'map(*)'
  else if T = xikArray then
    Result := 'array(*)'
  else if T = xikJNode then
    Result := 'jnode()'
  else
    Result := 'xs:' + AtomicNames[T];
end;

{ the row of the form of F with Count arguments in Profile; -1 if there is
  none (XPath 2.0 knows fewer functions, and fewer forms of some, than
  XPath 3.0); a negative Count: any form }
function FindRow(F: TLandrixXmlXPathFunctionId; Count: Integer; Profile: TLandrixXmlXPathProfile): Integer;
begin
  Result := SignatureFirst[F];
  while (Result < SignatureCount) and (Signatures[Result].Id = F) do
  begin
    if (Profile in Signatures[Result].Profiles) and ((Count < 0) or (Signatures[Result].Arity = Count) or
      (Signatures[Result].Variadic and (Count > Signatures[Result].Arity))) then
      Exit;
    Inc(Result);
  end;
  Result := -1;
end;

{ The row of Signature40Params of parameter I (0-based) of F; -1 if F has
  none (a variadic function repeats its last one) }
function Param40(F: TLandrixXmlXPathFunctionId; I: Integer): Integer;
begin
  Result := -1;
  if I < Signatures40[Ord(F)].Count then
    Result := Signatures40[Ord(F)].FirstParam + I
  else if Signatures40[Ord(F)].Variadic then
    Result := Signatures40[Ord(F)].FirstParam + Signatures40[Ord(F)].Count - 1;
end;

{ Whether the default expression of parameter I of F can be the argument
  of the form Row: there is one that compiles so far (not the empty map
  constructor without "map"), and the empty sequence only where the
  parameter takes it. }
function DefaultWorks(F: TLandrixXmlXPathFunctionId; Row, I: Integer): Boolean;
var
  P: Integer;
  T: string;
begin
  P := Param40(F, I);
  Result := (P >= 0) and (Signature40Params[P].Default <> '') and (Signature40Params[P].Default <> '{}');
  if Result and (Signature40Params[P].Default = '()') then
  begin
    if I >= Signatures[Row].Arity then
      I := Signatures[Row].Arity - 1;
    T := Signature40Params[P].SequenceType;
    if T = '' then
      T := SignatureParams[Signatures[Row].FirstParam + I].SequenceType;
    Result := (T <> '') and ((T[Length(T)] = '?') or (T[Length(T)] = '*'));
  end;
end;

{ The row of the form that a call of F with its first Count arguments
  uses; -1 if there is none. In xppXPath40 that is, where no form has
  Count parameters, the one with the fewest more, if their defaults can
  be its arguments. }
function FindForm(F: TLandrixXmlXPathFunctionId; Count: Integer; Profile: TLandrixXmlXPathProfile): Integer;
var
  Row, I: Integer;
begin
  Result := FindRow(F, Count, Profile);
  if (Result >= 0) or (Profile <> xppXPath40) or (Count < Signatures40[Ord(F)].Required) then
    Exit;
  Row := SignatureFirst[F];
  while (Row < SignatureCount) and (Signatures[Row].Id = F) do
  begin
    if (xppXPath40 in Signatures[Row].Profiles) and (Signatures[Row].Arity > Count) and
      ((Result < 0) or (Signatures[Row].Arity < Signatures[Result].Arity)) then
      Result := Row;
    Inc(Row);
  end;
  if Result >= 0 then
    for I := Count to Signatures[Result].Arity - 1 do
      if not DefaultWorks(F, Result, I) then
      begin
        Result := -1;
        Exit;
      end;
end;

{ Whether the form Row of F, called with its first Count arguments,
  takes the focus for the others (their default expressions) }
function DefaultsTakeFocus(F: TLandrixXmlXPathFunctionId; Row, Count: Integer): Boolean;
var
  I: Integer;
begin
  Result := False;
  for I := Count to Signatures[Row].Arity - 1 do
    if Signature40Params[Param40(F, I)].Focus then
      Result := True;
end;

{ whether Profile has the function F at all }
function InProfile(F: TLandrixXmlXPathFunctionId; Profile: TLandrixXmlXPathProfile): Boolean;
begin
  Result := FindRow(F, -1, Profile) >= 0;
end;

function RowSignature(Index: Integer): TLandrixXmlXPathSignature;
var
  I: Integer;
begin
  Result.Id := Signatures[Index].Id;
  Result.Profiles := Signatures[Index].Profiles;
  Result.Arity := Signatures[Index].Arity;
  Result.Variadic := Signatures[Index].Variadic;
  SetLength(Result.Params, Signatures[Index].Arity);
  for I := 0 to Signatures[Index].Arity - 1 do
  begin
    Result.Params[I].Name := SignatureParams[Signatures[Index].FirstParam + I].Name;
    Result.Params[I].SequenceType := SignatureParams[Signatures[Index].FirstParam + I].SequenceType;
    Result.Params[I].ContextDefault := SignatureParams[Signatures[Index].FirstParam + I].ContextDefault;
  end;
  Result.ResultType := Signatures[Index].ResultType;
  Result.Properties := Signatures[Index].Properties;
end;

function LandrixXmlXPathSignatureCount: Integer;
begin
  Result := SignatureCount;
end;

function LandrixXmlXPathSignatureAt(Index: Integer): TLandrixXmlXPathSignature;
begin
  if (Index < 0) or (Index >= SignatureCount) then
    raise ELandrixXmlError.CreateCode(xecInvalidArgument, 'signature ' + IntToStr(Index) + ' does not exist');
  Result := RowSignature(Index);
end;

function LandrixXmlXPathFindSignature(Id: TLandrixXmlXPathFunctionId; Arity: Integer;
  Profile: TLandrixXmlXPathProfile; out Signature: TLandrixXmlXPathSignature): Boolean;
var
  Row, I: Integer;
begin
  Row := -1;
  if Arity >= 0 then
    Row := FindForm(Id, Arity, Profile);
  Result := Row >= 0;
  if Result then
    Signature := RowSignature(Row);
  if Result and (Profile = xppXPath40) then
  begin
    Signature.Profiles := [xppXPath40];
    if Arity < Signature.Arity then
    begin
      if DefaultsTakeFocus(Id, Row, Arity) then
        Signature.Properties := Signature.Properties + [xfpContextDependent, xfpFocusDependent];
      Signature.Arity := Arity;
      Signature.Variadic := False;
      SetLength(Signature.Params, Arity);
    end;
    for I := 0 to Integer(Length(Signature.Params)) - 1 do
    begin
      Signature.Params[I].Name := Signature40Params[Param40(Id, I)].Name;
      if Signature40Params[Param40(Id, I)].SequenceType <> '' then
        Signature.Params[I].SequenceType := Signature40Params[Param40(Id, I)].SequenceType;
      { fn:replace takes a function in XPath 4.0 only }
      if Pos('function(', Signature.Params[I].SequenceType) > 0 then
        Include(Signature.Properties, xfpHigherOrder);
    end;
    if Signatures40[Ord(Id)].ResultType <> '' then
      Signature.ResultType := Signatures40[Ord(Id)].ResultType;
    { the constructors: xs:int() takes the context item }
    I := Integer(Length(Signature.Params)) - 1;
    if (I >= 0) and (Signature40Params[Param40(Id, I)].Default = '.') then
      Signature.Params[I].ContextDefault := True;
  end;
end;

function LandrixXmlXPathBuiltinExists(const NamespaceUri, LocalName: TLandrixXmlUtf8; Arity: Integer;
  Profile: TLandrixXmlXPathProfile): Boolean;
var
  Id: TLandrixXmlXPathFunctionId;
begin
  Result := True;
  for Id := Low(TLandrixXmlXPathFunctionId) to LastFunction(Profile) do
    if (LandrixXmlStringToUtf8(Functions[Id].Name) = LocalName) and InProfile(Id, Profile) and
      (NamespaceUri = FunctionUri(Id)) then
    begin
      if FindForm(Id, Arity, Profile) >= 0 then
        Exit;
    end;
  Result := False;
end;

function LandrixXmlXPathAtomicTypeByName(const LocalName: TLandrixXmlUtf8): TLandrixXmlXPathItemKind;
var
  T: TLandrixXmlXPathItemKind;
begin
  for T := Low(TLandrixXmlXPathItemKind) to High(TLandrixXmlXPathItemKind) do
    if (AtomicNames[T] <> '') and (LandrixXmlStringToUtf8(AtomicNames[T]) = LocalName) then
    begin
      Result := T;
      Exit;
    end;
  Result := xikNone;
end;

function LandrixXmlXPathRecordType(Index: Integer; out LocalName, Fields: string): Boolean;
begin
  LocalName := '';
  Fields := '';
  Result := (Index >= 1) and (Index <= RecordType40Count);
  if Result then
  begin
    LocalName := RecordTypes40[Index].LocalName;
    Fields := RecordTypes40[Index].Fields;
  end;
end;

{ the text T.ContentType has for the labeled record type T itself: a
  space, its number and a space }
function RecordNumberText(const T: TLandrixXmlXPathSequenceType): TLandrixXmlUtf8;
var
  I: Integer;
begin
  Result := '';
  if T.ContentType <> '' then
  begin
    I := 2;
    while T.ContentType[I] <> ' ' do
      Inc(I);
    Result := Copy(T.ContentType, 1, I);
    Exit;
  end;
  for I := 1 to RecordType40Count do
    if LandrixXmlStringToUtf8(RecordTypes40[I].LocalName) = T.LocalName then
      Result := LandrixXmlStringToUtf8(' ' + IntToStr(I) + ' ');
end;

function LandrixXmlXPathRecordExtends(const A, B: TLandrixXmlXPathSequenceType): Boolean;
var
  I: Integer;
  Text: TLandrixXmlUtf8;
begin
  if (A.ContentType = '') or (A.ContentType = B.ContentType) then
  begin
    Result := (A.ContentType = B.ContentType) and (A.LocalName = B.LocalName);
    Exit;
  end;
  Text := RecordNumberText(B);
  Result := False;
  for I := 1 to Length(A.ContentType) - Length(Text) + 1 do
    if (A.ContentType[I] = ' ') and (Copy(A.ContentType, I, Length(Text)) = Text) then
      Result := True;
end;

{ The number of the labeled record type T extends in the end, T's own if it
  extends none, between spaces }
function RootNumberText(const T: TLandrixXmlXPathSequenceType): TLandrixXmlUtf8;
var
  I: Integer;
begin
  Result := T.ContentType;
  if Result = '' then
  begin
    Result := RecordNumberText(T);
    Exit;
  end;
  I := Length(Result) - 1;
  while Result[I] <> ' ' do
    Dec(I);
  Result := Copy(Result, I, MaxInt);
end;

function LandrixXmlXPathRecordRelated(const A, B: TLandrixXmlXPathSequenceType): Boolean;
begin
  Result := RootNumberText(A) = RootNumberText(B);
end;

{ Whether XPath 4.0 has a labeled record type of this name }
function IsRecordTypeName(const NamespaceUri, LocalName: TLandrixXmlUtf8): Boolean;
var
  I: Integer;
begin
  Result := False;
  if NamespaceUri <> LandrixXmlXPathFunctionNamespace then
    Exit;
  I := 1;
  while not Result and (I <= RecordType40Count) do
  begin
    Result := LandrixXmlStringToUtf8(RecordTypes40[I].LocalName) = LocalName;
    Inc(I);
  end;
end;

{ --- ELandrixXmlXPathError --------------------------------------------- }

function LandrixXmlXPathErrorCodeName(const NamespaceUri, LocalName: string): string;
begin
  if (LocalName = '') or (NamespaceUri = LandrixXmlXPathErrorNamespace) then
    Result := LocalName
  else
    Result := 'Q{' + NamespaceUri + '}' + LocalName;
end;

{ The position of the curly bracket that ends the namespace URI of the
  error code Code, 0 if Code is only a local name. The last one: a local
  name has none, the URI given to fn:QName may. }
function CodeUriEnd(const Code: string): Integer;
begin
  Result := 0;
  if Copy(Code, 1, 2) <> 'Q{' then
    Exit;
  Result := Length(Code);
  while (Result > 0) and (Code[Result] <> '}') do
    Dec(Result);
end;

function ELandrixXmlXPathError.GetXPathCodeNamespace: string;
var
  P: Integer;
begin
  P := CodeUriEnd(FXPathCode);
  if P > 0 then
    Result := Copy(FXPathCode, 3, P - 3)
  else if FXPathCode <> '' then
    Result := LandrixXmlXPathErrorNamespace
  else
    Result := '';
end;

function ELandrixXmlXPathError.GetXPathCodeLocalName: string;
begin
  Result := Copy(FXPathCode, CodeUriEnd(FXPathCode) + 1, MaxInt);
end;

constructor ELandrixXmlXPathError.CreateXPath(const AXPathCode, Msg: string);
begin
  inherited CreateCode(xecXPath, AXPathCode + ': ' + Msg);
  FXPathCode := AXPathCode;
end;

constructor ELandrixXmlXPathError.CreateXPathAt(ACode: TLandrixXmlErrorCode; const AXPathCode, Msg: string;
  ALine, AColumn: Integer);
begin
  if ALine > 0 then
    inherited CreateAt(ACode, AXPathCode + ': ' + Msg, ALine, AColumn, -1)
  else
    inherited CreateCode(ACode, AXPathCode + ': ' + Msg);
  FXPathCode := AXPathCode;
end;

{ --- TLandrixXmlXPathStaticContext ------------------------------------- }

constructor TLandrixXmlXPathStaticContext.Create;
begin
  inherited Create;
  FLateVariable := -1;
  AddNamespace('xml', 'http://www.w3.org/XML/1998/namespace');
  AddNamespace('xs', LandrixXmlXPathSchemaNamespace);
  AddNamespace('fn', LandrixXmlXPathFunctionNamespace);
end;

procedure TLandrixXmlXPathStaticContext.AddNamespace(const Prefix, NamespaceUri: TLandrixXmlUtf8);
var
  I: Integer;
begin
  for I := 0 to Integer(Length(FPrefixes)) - 1 do
    if FPrefixes[I] = Prefix then
    begin
      FUris[I] := NamespaceUri;
      Exit;
    end;
  SetLength(FPrefixes, Length(FPrefixes) + 1);
  SetLength(FUris, Length(FUris) + 1);
  FPrefixes[High(FPrefixes)] := Prefix;
  FUris[High(FUris)] := NamespaceUri;
end;

procedure TLandrixXmlXPathStaticContext.AddNamespacesFrom(Tree: TLandrixXmlXPathTree);
var
  Prefixes, Uris: TLandrixXmlUtf8Array;
  I, N: Integer;
begin
  Prefixes := nil;
  Uris := nil;
  FDefaultElementNamespace := '';
  { a constructed tree may have no element (no namespaces) or one without
    a document node }
  I := Tree.DocumentElement;
  if (I < 0) and (Tree.Kind[0] = xnkElement) then
    I := 0;
  if I >= 0 then
    Tree.InScopeNamespacesUtf8(I, Prefixes, Uris);
  N := 0;
  for I := 0 to Integer(Length(Prefixes)) - 1 do
    if Prefixes[I] = '' then
      FDefaultElementNamespace := Uris[I]
    else
    begin
      Prefixes[N] := Prefixes[I];
      Uris[N] := Uris[I];
      Inc(N);
    end;
  SetLength(Prefixes, N);
  SetLength(Uris, N);
  FTreePrefixes := Prefixes;
  FTreeUris := Uris;
  FDeriveMissing := True;
end;

{ a prefix AddNamespace does not know: that of AddNamespacesFrom }
function LookupTreeNamespace(const Prefixes, Uris: TLandrixXmlUtf8Array; DeriveMissing: Boolean;
  const Prefix: TLandrixXmlUtf8; out NamespaceUri: TLandrixXmlUtf8): Boolean;
var
  I: Integer;
begin
  { "#...": a mark of the XPath units, no prefix }
  Result := DeriveMissing and (Prefix <> '') and (Prefix <> 'xmlns') and (Prefix[1] <> '#');
  if not Result then
  begin
    NamespaceUri := '';
    Exit;
  end;
  for I := 0 to Integer(Length(Prefixes)) - 1 do
    if Prefixes[I] = Prefix then
    begin
      NamespaceUri := Uris[I];
      Exit;
    end;
  NamespaceUri := LandrixXmlUndeclaredPrefixNamespace + Prefix;
end;

function TLandrixXmlXPathStaticContext.LookupNamespace(const Prefix: TLandrixXmlUtf8;
  out NamespaceUri: TLandrixXmlUtf8): Boolean;
var
  I: Integer;
begin
  for I := 0 to Integer(Length(FPrefixes)) - 1 do
    if FPrefixes[I] = Prefix then
    begin
      NamespaceUri := FUris[I];
      Result := (NamespaceUri <> '') or (Prefix = '');
      Exit;
    end;
  Result := LookupTreeNamespace(FTreePrefixes, FTreeUris, FDeriveMissing, Prefix, NamespaceUri);
end;

{ An EQName of XPath 3.0 (Q, the URI in braces, the local name; the
  lexer keeps the URI with its white space collapsed): True and its
  parts, also for the wildcard form with "*" as the local name. }
function SplitEQName(const Name: TLandrixXmlUtf8; out NamespaceUri, LocalName: TLandrixXmlUtf8): Boolean;
var
  I: Integer;
begin
  Result := False;
  NamespaceUri := '';
  LocalName := Name;
  if (Length(Name) < 3) or (Name[1] <> 'Q') or (Name[2] <> '{') then
    Exit;
  for I := 3 to Length(Name) do
    if Name[I] = '}' then
    begin
      NamespaceUri := Copy(Name, 3, I - 3);
      LocalName := Copy(Name, I + 1, MaxInt);
      Result := True;
      Exit;
    end;
end;

{ S with leading and trailing white space removed and inner runs of it
  replaced by one space (the URI of a braced URI literal) }
function CollapseSpace(const S: TLandrixXmlUtf8): TLandrixXmlUtf8;
var
  I, Start: Integer;
begin
  Result := '';
  I := 1;
  while I <= Length(S) do
  begin
    if S[I] in [#9, #10, #13, ' '] then
    begin
      Inc(I);
      Continue;
    end;
    Start := I;
    while (I <= Length(S)) and not (S[I] in [#9, #10, #13, ' ']) do
      Inc(I);
    if Result <> '' then
      Result := Result + TLandrixXmlUtf8(' ');
    Result := Result + Copy(S, Start, I - Start);
  end;
end;

{ the place of Key in the hash table: that of the variable of this name,
  or the free one for it }
function TLandrixXmlXPathStaticContext.VariableEntry(const Key: TLandrixXmlUtf8): Integer;
var
  Mask: Integer;
begin
  Mask := Integer(Length(FVariableTable)) - 1;
  Result := Integer(LandrixXmlHashFinish(LandrixXmlHashBytes(PAnsiChar(Key), Length(Key), LandrixXmlHashSalt)) and
    Cardinal(Mask));
  while (FVariableTable[Result] >= 0) and (FVariables[FVariableTable[Result]] <> Key) do
    Result := (Result + 1) and Mask;
end;

{ the name of a variable as FVariables has it: an EQName as the lexer
  reads it, the URI's white space collapsed }
function VariableKey(const Name: TLandrixXmlUtf8): TLandrixXmlUtf8;
var
  Uri, Local: TLandrixXmlUtf8;
begin
  Result := Name;
  if SplitEQName(Name, Uri, Local) then
    Result := TLandrixXmlUtf8('Q{') + CollapseSpace(Uri) + TLandrixXmlUtf8('}') + Local;
end;

function TLandrixXmlXPathStaticContext.VariableSlot(const Name: TLandrixXmlUtf8): Integer;
var
  I: Integer;
  Key: TLandrixXmlUtf8;
begin
  Result := -1;
  Key := VariableKey(Name);
  if FVariableTable <> nil then
    Result := FVariableTable[VariableEntry(Key)]
  else
    for I := 0 to FVariableCount - 1 do
      if FVariables[I] = Key then
      begin
        Result := I;
        Exit;
      end;
end;

function TLandrixXmlXPathStaticContext.DeclareVariable(const Name: TLandrixXmlUtf8): Integer;
var
  I, Size: Integer;
  Key: TLandrixXmlUtf8;
begin
  Result := VariableSlot(Name);
  if Result >= 0 then
    Exit;
  Key := VariableKey(Name);
  if FVariableCount = Integer(Length(FVariables)) then
    SetLength(FVariables, 2 * FVariableCount + 8);
  Result := FVariableCount;
  FVariables[Result] := Key;
  Inc(FVariableCount);
  if 2 * FVariableCount > Integer(Length(FVariableTable)) then
  begin
    if FVariableCount < 32 then
      Exit;
    Size := 4 * Integer(Length(FVariableTable));
    if Size = 0 then
      Size := 128;
    SetLength(FVariableTable, Size);
    for I := 0 to Size - 1 do
      FVariableTable[I] := -1;
    for I := 0 to FVariableCount - 1 do
      FVariableTable[VariableEntry(FVariables[I])] := I;
  end
  else
    FVariableTable[VariableEntry(Key)] := Result;
end;

function SplitQName(const Name: TLandrixXmlUtf8; out Prefix, LocalName: TLandrixXmlUtf8): Boolean;
var
  I: Integer;
begin
  Prefix := '';
  LocalName := Name;
  for I := 1 to Length(Name) do
    if Name[I] = ':' then
    begin
      Prefix := Copy(Name, 1, I - 1);
      LocalName := Copy(Name, I + 1, MaxInt);
      Break;
    end;
  Result := Prefix <> '';
end;

function TLandrixXmlXPathStaticContext.FindVariable(const NamespaceUri, LocalName: TLandrixXmlUtf8): Integer;
var
  I: Integer;
  Prefix, Local, Uri: TLandrixXmlUtf8;
begin
  for I := 0 to FVariableCount - 1 do
  begin
    Uri := '';
    { an EQName names its namespace itself; a prefix that is not bound
      names no variable here }
    if SplitEQName(FVariables[I], Uri, Local) then
      { as the lexer reads the URI of an EQName }
      Uri := CollapseSpace(Uri)
    else
    begin
      SplitQName(FVariables[I], Prefix, Local);
      if (Prefix <> '') and not LookupNamespace(Prefix, Uri) then
        Continue;
    end;
    if (Local = LocalName) and (Uri = NamespaceUri) then
    begin
      Result := I;
      Exit;
    end;
  end;
  Result := -1;
end;

function TLandrixXmlXPathStaticContext.DeclareFunction(const NamespaceUri, LocalName: TLandrixXmlUtf8;
  Arity: Integer): Integer;
var
  I: Integer;
begin
  { again: the same index, unless the earlier one has a lookup flag }
  for I := 0 to Integer(Length(FFunctions)) - 1 do
    if (FFunctions[I].LocalName = LocalName) and (FFunctions[I].NamespaceUri = NamespaceUri) and
      (FFunctions[I].Arity = Arity) and (FFunctions[I].Flags * [xffNoLookup, xffLookupOnly] = []) then
    begin
      Result := I;
      Exit;
    end;
  SetLength(FFunctions, Length(FFunctions) + 1);
  Result := Integer(High(FFunctions));
  FFunctions[Result].NamespaceUri := NamespaceUri;
  FFunctions[Result].LocalName := LocalName;
  FFunctions[Result].Arity := Arity;
  FFunctions[Result].Flags := [];
end;

procedure TLandrixXmlXPathStaticContext.SetFunctionFlags(Index: Integer; Flags: TLandrixXmlXPathFunctionFlags);
begin
  if (Index < 0) or (Index >= Length(FFunctions)) then
    raise ELandrixXmlError.CreateCode(xecInvalidArgument, 'SetFunctionFlags: no function ' + IntToStr(Index));
  FFunctions[Index].Flags := Flags;
end;

procedure TLandrixXmlXPathStaticContext.SetFunctionParams(Index: Integer; const Params: TLandrixXmlXPathUserParams);
begin
  if (Index < 0) or (Index >= Length(FFunctions)) or (Length(Params) <> FFunctions[Index].Arity) then
    raise ELandrixXmlError.CreateCode(xecInvalidArgument, 'SetFunctionParams: function ' + IntToStr(Index) +
      ' does not have ' + IntToStr(Length(Params)) + ' parameters');
  FFunctions[Index].Params := Params;
end;

function TLandrixXmlXPathStaticContext.FindDeclaration(const NamespaceUri, LocalName: TLandrixXmlUtf8;
  Count: Integer): Integer;
var
  I, J, Required: Integer;
begin
  Result := -1;
  for I := 0 to Integer(Length(FFunctions)) - 1 do
    if (FFunctions[I].LocalName = LocalName) and (FFunctions[I].NamespaceUri = NamespaceUri) and
      (FFunctions[I].Arity >= Count) and not (xffLookupOnly in FFunctions[I].Flags) then
    begin
      if (Result < 0) and (FFunctions[I].Arity = Count) then
        Result := I;
      if FFunctions[I].Params = nil then
        Continue;
      Required := 0;
      for J := 0 to Integer(Length(FFunctions[I].Params)) - 1 do
        if FFunctions[I].Params[J].DefaultFunction < 0 then
          Inc(Required);
      if Count >= Required then
      begin
        Result := I;
        Exit;
      end;
    end;
end;

function TLandrixXmlXPathStaticContext.FindFunction(const NamespaceUri, LocalName: TLandrixXmlUtf8;
  Arity: Integer): Integer;
var
  I: Integer;
begin
  for I := 0 to Integer(Length(FFunctions)) - 1 do
    if (FFunctions[I].LocalName = LocalName) and (FFunctions[I].NamespaceUri = NamespaceUri) and
      (FFunctions[I].Arity = Arity) and not (xffLookupOnly in FFunctions[I].Flags) then
    begin
      Result := I;
      Exit;
    end;
  Result := -1;
end;

function TLandrixXmlXPathStaticContext.HidesFunction(const NamespaceUri, LocalName: TLandrixXmlUtf8;
  Arity: Integer): Boolean;
var
  I: Integer;
begin
  Result := False;
  for I := 0 to Integer(Length(FFunctions)) - 1 do
    if (FFunctions[I].LocalName = LocalName) and (FFunctions[I].NamespaceUri = NamespaceUri) and
      (FFunctions[I].Arity = Arity) then
    begin
      Result := xffLookupOnly in FFunctions[I].Flags;
      if not Result then
        Exit;
    end;
end;

function TLandrixXmlXPathStaticContext.GetVariableCount: Integer;
begin
  Result := FVariableCount;
end;

function TLandrixXmlXPathStaticContext.GetFunctionCount: Integer;
begin
  Result := Integer(Length(FFunctions));
end;

{ --- lexer ------------------------------------------------------------- }

type
  TTokenKind = (tkEnd, tkName, tkString, tkInteger, tkDecimal, tkDouble, tkVariable, tkSymbol,
    { #name (XPath 4.0): Text the name }
    tkQName);

  TToken = record
    Kind: TTokenKind;
    { a name (also prefix:*, *:local and * as names), a symbol, the
      string value, the number text, a variable name without $ }
    Text: TLandrixXmlUtf8;
    { the prefix written in an EQName (after the URI) (XPath 4.0), which
      Text leaves out }
    Prefix: TLandrixXmlUtf8;
    Position: Integer;
  end;

  { how ResolveName treats a name without a prefix }
  TNameDefault = (ndNone, ndFunction, ndElement);

  { an inline function being parsed: its node, the index of its first
    parameter among the variables in scope, and the variables of the
    expressions around it that it captures (name and slot in its range) }
  TInlineScope = record
    Node: Integer;
    LocalStart: Integer;
    CaptureKeys: TLandrixXmlUtf8Array;
    CaptureSlots: array of Integer;
  end;

  { a keyword argument of XPath 4.0: the name before ":=" }
  TKeyword = record
    Uri: TLandrixXmlUtf8;
    Local: TLandrixXmlUtf8;
    Position: Integer;
  end;
  TKeywords = array of TKeyword;

  TParser = class
  private
    FSource: TLandrixXmlUtf8;
    FPos: Integer;
    FToken: TToken;
    FContext: TLandrixXmlXPathStaticContext;
    FOwnContext: Boolean;
    FNodes: TLandrixXmlXPathAstNodes;
    FCount: Integer;
    FSlotCount: Integer;
    { the for/some/every variables in scope: name and slot, innermost last }
    FLocalNames: TLandrixXmlUtf8Array;
    FLocalSlots: array of Integer;
    FLocalCount: Integer;
    { the inline functions being parsed, innermost last }
    FScopes: array of TInlineScope;
    FScopeCount: Integer;
    { nesting of ExprSingle and unary signs being parsed (MaxNesting), and
      the stack address where Parse started (MaxParseStack) }
    FNesting: Integer;
    { a call of or a reference to fn:function-lookup: the code keeps the
      user functions of the static context }
    FUsesLookup: Boolean;
    FStackBase: PAnsiChar;
    procedure Error(const Msg: string; Position: Integer);
    procedure EnterNesting(Position: Integer);
    procedure CheckTreeDepth(Root: Integer);
    procedure ErrorCode(const Code, Msg: string; Position: Integer);
    procedure SkipSpace;
    procedure Next;
    procedure CheckName(const Name: TLandrixXmlUtf8; Position: Integer);
    function PeekChar(Offset: Integer): AnsiChar;
    function OperatorAt(P: Integer): Boolean;
    function NameAt(P: Integer; First: Boolean): Boolean;
    function IsSymbol(const S: TLandrixXmlUtf8): Boolean;
    function IsName(const S: TLandrixXmlUtf8): Boolean;
    procedure Expect(const S: TLandrixXmlUtf8);
    function NextIsSymbol(const S: TLandrixXmlUtf8): Boolean;
    function NewNode(Kind: TLandrixXmlXPathAstKind; Position: Integer): Integer;
    procedure AddChild(Parent, Child: Integer);
    procedure AddPredicate(Parent, Child: Integer);
    procedure ResolveName(const QName: TLandrixXmlUtf8; Position: Integer; Mode: TNameDefault;
      out NamespaceUri, LocalName: TLandrixXmlUtf8);
    procedure ParseProlog;
    function ParseExpr: Integer;
    function ParseExprSingle: Integer;
    function ParseExprSingleCore: Integer;
    function ParseQuantified(Kind: TLandrixXmlXPathAstKind; const Keyword: TLandrixXmlUtf8): Integer;
    function StartsForLet: Boolean;
    function ReadVariable(out Name, Key: TLandrixXmlUtf8; out T: TLandrixXmlXPathSequenceType): Boolean;
    procedure ParseDestructuring(Node: Integer);
    function AddLocal(Node: Integer; const Key: TLandrixXmlUtf8): Integer;
    function CoerceNode(Child: Integer; const T: TLandrixXmlXPathSequenceType; const What: TLandrixXmlUtf8): Integer;
    procedure CoerceArguments(Node: Integer);
    function ParseIf: Integer;
    function ParseOr: Integer;
    function ParseAnd: Integer;
    function ParseComparison: Integer;
    function ParseStringConcat: Integer;
    function ParseOtherwise(Left: Integer): Integer;
    function ParseRange: Integer;
    function ParseAdditive: Integer;
    function ParseMultiplicative: Integer;
    function ParseUnion: Integer;
    function ParseButWith: Integer;
    function ParseIntersectExcept: Integer;
    function ParseInstanceOf: Integer;
    function ParseTreat: Integer;
    function ParseCastable: Integer;
    function ParseCast: Integer;
    function ParseArrow: Integer;
    function ParsePipeline(Left: Integer): Integer;
    function ParseMethodCall(Base: Integer): Integer;
    function ParseTemplate: Integer;
    function ConstructedNamespace: TLandrixXmlUtf8;
    function ParseQNameLiteral(Element: Boolean = False): Integer;
    function ParseUnary: Integer;
    function ParseSimpleMap: Integer;
    function ParsePath: Integer;
    function ParseRelativePath(Path: Integer): Integer;
    function ParseRelativeSteps(Path: Integer): Integer;
    function ParseStep: Integer;
    function ParseNodeTest(Step: Integer): Boolean;
    procedure ParseUnionTest(Step: Integer);
    procedure ReadNameTest(Element: Boolean; var T: TLandrixXmlXPathSequenceType);
    function ParsePrimary: Integer;
    function ParsePostfix(Primary: Integer; AxisStep: Boolean): Integer;
    function ParseLookup(Base: Integer): Integer;
    function ParseMapConstructor: Integer;
    function ParseArrayConstructor: Integer;
    function StartsConstructor: Boolean;
    function StartsNodeConstructor: Boolean;
    function ParseNodeConstructor: Integer;
    function ParseFunctionCall(const AName: TLandrixXmlUtf8; Position: Integer; FirstArg: Integer = -1): Integer;
    procedure UnknownCall(Node: Integer; const What: TLandrixXmlUtf8; Position: Integer);
    function ParseArgument: Integer;
    procedure ParseArguments(Node: Integer);
    procedure ParseStaticArguments(Node: Integer; out Keywords: TKeywords);
    function PartialApply(Node: Integer): Boolean;
    function GenerateBelow(Node: Integer): Integer;
    function DemandNode(Node, Generate: Integer; const Last, Count: Int64): Integer;
    function NoteDemand(Node: Integer): Integer;
    function AllOpen(Node: Integer): Boolean;
    function ParseDefault(const Text: string; Position: Integer): Integer;
    function CompleteArguments(Node: Integer; const Uri, Local: TLandrixXmlUtf8; const Keywords: TKeywords): Integer;
    function DeclaredArguments(Node, User: Integer; const Keywords: TKeywords): Integer;
    procedure ResolveUnprefixed(const Name, Local: TLandrixXmlUtf8; Count: Integer; var Uri: TLandrixXmlUtf8);
    function ParseFunctionRef: Integer;
    function FunctionRefNode(const Name, Uri, Local: TLandrixXmlUtf8; Arity, Position: Integer): Integer;
    function ParseInlineFunction: Integer;
    function ResolveVariable(const Key, Uri, Local: TLandrixXmlUtf8; Level, Top, Position: Integer): Integer;
    procedure ParsePredicates(Node: Integer);
    procedure CastTarget(Node: Integer; const T: TLandrixXmlXPathSequenceType; Position: Integer);
    procedure ParseSingleType(Node: Integer);
    function IsNamedType(const Uri, Local: TLandrixXmlUtf8; var T: TLandrixXmlXPathSequenceType): Boolean;
    function ParseSequenceType: TLandrixXmlXPathSequenceType;
    procedure ParseItemType(var T: TLandrixXmlXPathSequenceType);
    procedure ParseItemTypeCore(var T: TLandrixXmlXPathSequenceType);
    procedure ParseChoice(var T: TLandrixXmlXPathSequenceType);
    procedure ParseEnum(var T: TLandrixXmlXPathSequenceType);
    procedure ParseRecord(var T: TLandrixXmlXPathSequenceType);
    procedure ParseJNodeType(var T: TLandrixXmlXPathSequenceType);
    procedure ParseCompoundTest(var T: TLandrixXmlXPathSequenceType);
    procedure ParseKindTest(var T: TLandrixXmlXPathSequenceType);
    procedure ParseSchemaTest;
    procedure ParseNameAndType(var T: TLandrixXmlXPathSequenceType; Element: Boolean);
    function DescendantStep(Position: Integer): Integer;
    function Navigational(Node: Integer): Boolean;
    procedure AddStep(Path, Step: Integer);
    function StartsStep: Boolean;
  public
    constructor Create(const Source: TLandrixXmlUtf8; Context: TLandrixXmlXPathStaticContext);
    destructor Destroy; override;
    function Parse: Integer;
  end;

{ XPath's normalize-space for the target of processing-instruction('x'),
  which has no inner spaces to keep: leading and trailing white space go. }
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

{ True if the ASCII character C occurs in S (compared as bytes: no
  conversion, which could map other characters to C). }
function ContainsByte(const S: TLandrixXmlUtf8; C: AnsiChar): Boolean;
var
  I: Integer;
begin
  Result := False;
  for I := 1 to Integer(Length(S)) do
    if S[I] = C then
    begin
      Result := True;
      Exit;
    end;
end;

{ True if S is an NCName (the target of processing-instruction('...')),
  with the name characters of XML 1.0 fifth edition as the reader. }
function IsNCName(const S: TLandrixXmlUtf8): Boolean;
begin
  Result := (S <> '') and (not ContainsByte(S, ':')) and
    (LandrixXmlCheckName(PAnsiChar(S), Integer(Length(S))) = -1);
end;

function IsNameStart(C: AnsiChar): Boolean;
begin
  Result := (C in ['A'..'Z', 'a'..'z', '_']) or (Ord(C) >= $80);
end;

function IsNameChar(C: AnsiChar): Boolean;
begin
  Result := IsNameStart(C) or (C in ['0'..'9', '-', '.']);
end;

constructor TParser.Create(const Source: TLandrixXmlUtf8; Context: TLandrixXmlXPathStaticContext);
begin
  inherited Create;
  FSource := Source;
  FPos := 1;
  if Context = nil then
  begin
    FContext := TLandrixXmlXPathStaticContext.Create;
    FOwnContext := True;
  end
  else
    FContext := Context;
  FSlotCount := FContext.VariableCount;
end;

destructor TParser.Destroy;
begin
  if FOwnContext then
    FContext.Free;
  inherited Destroy;
end;

{ True if the name (a QName or an EQName) has a wildcard part; the URI of
  an EQName may contain "*" }
function NameHasWildcard(const Name: TLandrixXmlUtf8): Boolean;
var
  Uri, Local: TLandrixXmlUtf8;
begin
  if SplitEQName(Name, Uri, Local) then
    Result := Local = '*'
  else
    Result := ContainsByte(Name, '*');
end;

procedure TParser.ErrorCode(const Code, Msg: string; Position: Integer);
begin
  raise ELandrixXmlXPathError.CreateXPath(Code, Msg + ' at offset ' + IntToStr(Position - 1) + ' in "' +
    LandrixXmlEscapeForMessage(FSource, 200) + '"');
end;

procedure TParser.Error(const Msg: string; Position: Integer);
begin
  ErrorCode('XPST0003', Msg, Position);
end;

const
  { The nesting of expressions (parentheses, predicates, arguments, unary
    signs) and the depth of the expression tree (a+b+c+...): the parser
    and the evaluator recurse once per level, and about 30,000 levels
    overflow a 1 MB stack. Real expressions stay far below. }
  MaxNesting = 3000;
  { The depth of the expression tree: the evaluator and its analysis of
    the tree (before any stack check) recurse once per level. }
  MaxTreeDepth = 1000;
  { The stack the parser may use for nesting: a level takes about 2 KB
    with Delphi 6 (some 125 levels), much less with the other compilers,
    which then stop at MaxNesting. }
  MaxParseStack = 256 * 1024;

procedure TParser.EnterNesting(Position: Integer);
var
  Used: Integer;
begin
  Inc(FNesting);
  Used := LandrixXmlStackUsed(FStackBase, @Used);
  if (FNesting > MaxNesting) or (Used > MaxParseStack) then
    raise ELandrixXmlXPathError.CreateXPathAt(xecLimit, 'FOER0000', 'expression nested too deeply (' +
      IntToStr(FNesting) + ' levels) at offset ' + IntToStr(Position - 1), 0, 0);
end;

{ The depth of the expression tree, without recursion (a long chain such
  as 1+1+1+... is parsed in a loop but evaluated recursively). }
procedure TParser.CheckTreeDepth(Root: Integer);
var
  Nodes, Depths: array of Integer;
  Top, N, D, I, K: Integer;
begin
  Nodes := nil;
  Depths := nil;
  SetLength(Nodes, 64);
  SetLength(Depths, 64);
  Nodes[0] := Root;
  Depths[0] := 1;
  Top := 1;
  while Top > 0 do
  begin
    Dec(Top);
    N := Nodes[Top];
    D := Depths[Top];
    if D > MaxTreeDepth then
      raise ELandrixXmlXPathError.CreateXPathAt(xecLimit, 'FOER0000', 'expression tree deeper than ' +
        IntToStr(MaxTreeDepth) + ' levels at offset ' + IntToStr(FNodes[N].Position - 1), 0, 0);
    K := Integer(Length(FNodes[N].Children)) + Integer(Length(FNodes[N].Predicates));
    if Top + K > Length(Nodes) then
    begin
      SetLength(Nodes, 2 * (Top + K));
      SetLength(Depths, 2 * (Top + K));
    end;
    for I := 0 to Integer(Length(FNodes[N].Children)) - 1 do
    begin
      Nodes[Top] := FNodes[N].Children[I];
      Depths[Top] := D + 1;
      Inc(Top);
    end;
    for I := 0 to Integer(Length(FNodes[N].Predicates)) - 1 do
    begin
      Nodes[Top] := FNodes[N].Predicates[I];
      Depths[Top] := D + 1;
      Inc(Top);
    end;
  end;
end;

function TParser.PeekChar(Offset: Integer): AnsiChar;
begin
  if FPos + Offset <= Length(FSource) then
    Result := AnsiChar(FSource[FPos + Offset])
  else
    Result := #0;
end;

{ True if the multiplication sign (U+00D7) or the division sign (U+00F7)
  stands at P, operators of XPath 4.0 }
function TParser.OperatorAt(P: Integer): Boolean;
begin
  Result := (P < Length(FSource)) and (Ord(FSource[P]) = $C3) and (Ord(FSource[P + 1]) in [$97, $B7]) and
    (FContext.Profile = xppXPath40);
end;

{ True if the byte at P can be part of a name (First: begin one) }
function TParser.NameAt(P: Integer; First: Boolean): Boolean;
begin
  Result := (P <= Length(FSource)) and (IsNameStart(AnsiChar(FSource[P])) or
    not First and IsNameChar(AnsiChar(FSource[P]))) and not OperatorAt(P);
end;

{ The hexadecimal (Base 16) or binary (Base 2) digits S as a decimal
  number; '' if there are more than any integer here can have }
function DecimalDigits(const S: TLandrixXmlUtf8; Base: Integer): TLandrixXmlUtf8;
const
  Limit = 1000000000;
var
  Parts: array of Int64;
  Count, I, J, Digit: Integer;
  Carry: Int64;
  Text: string;
begin
  Parts := nil;
  Count := 0;
  I := 1;
  while (I <= Length(S)) and (S[I] = '0') do
    Inc(I);
  if Length(S) - I >= 1000 then
  begin
    Result := '';
    Exit;
  end;
  for I := I to Length(S) do
  begin
    Digit := Ord(S[I]) - Ord('0');
    if Digit > 9 then
      Digit := (Ord(S[I]) or $20) - Ord('a') + 10;
    Carry := Digit;
    for J := 0 to Count - 1 do
    begin
      Carry := Carry + Parts[J] * Base;
      Parts[J] := Carry mod Limit;
      Carry := Carry div Limit;
    end;
    if Carry > 0 then
    begin
      SetLength(Parts, Count + 1);
      Parts[Count] := Carry;
      Inc(Count);
    end;
  end;
  if Count = 0 then
  begin
    Result := '0';
    Exit;
  end;
  Text := IntToStr(Integer(Parts[Count - 1]));
  for I := Count - 2 downto 0 do
    Text := Text + Copy(IntToStr(Limit + Integer(Parts[I])), 2, 9);
  Result := LandrixXmlStringToUtf8(Text);
end;

{ S without its underscores }
function WithoutUnderscores(const S: TLandrixXmlUtf8): TLandrixXmlUtf8;
var
  I, N: Integer;
begin
  Result := S;
  if not ContainsByte(S, '_') then
    Exit;
  N := 0;
  for I := 1 to Length(S) do
    if S[I] <> '_' then
    begin
      Inc(N);
      Result[N] := S[I];
    end;
  SetLength(Result, N);
end;

procedure TParser.SkipSpace;
var
  Depth: Integer;
begin
  while FPos <= Length(FSource) do
  begin
    if FSource[FPos] in [' ', #9, #10, #13] then
      Inc(FPos)
    else if (FSource[FPos] = '(') and (PeekChar(1) = ':') then
    begin
      { a comment, maybe nested }
      Depth := 0;
      repeat
        if (FSource[FPos] = '(') and (PeekChar(1) = ':') then
        begin
          Inc(Depth);
          Inc(FPos, 2);
        end
        else if (FSource[FPos] = ':') and (PeekChar(1) = ')') then
        begin
          Dec(Depth);
          Inc(FPos, 2);
        end
        else
          Inc(FPos);
      until (Depth = 0) or (FPos > Length(FSource));
      if Depth > 0 then
        Error('unterminated comment', FPos);
    end
    else
      Break;
  end;
end;

procedure TParser.Next;
var
  Start: Integer;
  Quote: AnsiChar;
  S: TLandrixXmlUtf8;

  procedure ReadName;
  begin
    while NameAt(FPos, False) do
      Inc(FPos);
  end;

  { digits; in XPath 4.0 underscores may stand between them }
  procedure ReadDigits;
  begin
    if (FPos > Length(FSource)) or not (FSource[FPos] in ['0'..'9']) then
      Exit;
    while (FPos <= Length(FSource)) and ((FSource[FPos] in ['0'..'9']) or
      (FSource[FPos] = '_') and (FContext.Profile = xppXPath40)) do
      Inc(FPos);
    if FSource[FPos - 1] = '_' then
      Error('a number must not end with "_"', Start);
  end;

  { the rest of a number from its exponent on }
  procedure EndNumber;
  begin
    if (FPos <= Length(FSource)) and (FSource[FPos] in ['e', 'E']) then
    begin
      Inc(FPos);
      if (FPos <= Length(FSource)) and (FSource[FPos] in ['+', '-']) then
        Inc(FPos);
      if (FPos > Length(FSource)) or not (FSource[FPos] in ['0'..'9']) then
        Error('invalid number', Start);
      ReadDigits;
      FToken.Kind := tkDouble;
    end;
    if NameAt(FPos, True) then
      Error('a number must not be followed by a name', Start);
    FToken.Text := WithoutUnderscores(Copy(FSource, Start, FPos - Start));
  end;

  { 0x and hexadecimal, 0b and binary digits (XPath 4.0): the token has
    the decimal number }
  procedure ReadBasedInteger(Base: Integer);
  var
    First: Integer;
  begin
    Inc(FPos, 2);
    First := FPos;
    while (FPos <= Length(FSource)) and ((FSource[FPos] in ['0', '1', '_']) or
      (Base = 16) and (FSource[FPos] in ['2'..'9', 'a'..'f', 'A'..'F'])) do
      Inc(FPos);
    if (FPos = First) or (FSource[First] = '_') or (FSource[FPos - 1] = '_') or NameAt(FPos, True) or
      (FPos <= Length(FSource)) and (FSource[FPos] in ['0'..'9', '.']) then
      Error('invalid number', Start);
    FToken.Kind := tkInteger;
    FToken.Text := DecimalDigits(WithoutUnderscores(Copy(FSource, First, FPos - First)), Base);
    if FToken.Text = '' then
      ErrorCode('FOAR0002', 'the numeric literal is out of range', Start);
  end;

  procedure Symbol(Len: Integer);
  begin
    FToken.Kind := tkSymbol;
    FToken.Text := Copy(FSource, FPos, Len);
    Inc(FPos, Len);
  end;

  { an EQName at FPos (Q and an opening brace, Saxon profile): the URI in braces with its
    white space collapsed, then a local name or (Wildcard) "*" }
  function IsBraced: Boolean;
  begin
    Result := (FContext.Profile <> xppXPath20) and (FPos < Length(FSource)) and (FSource[FPos] = 'Q') and
      (FSource[FPos + 1] = '{');
  end;

  procedure ReadEQName(Wildcard: Boolean);
  var
    UriStart, LocalStart: Integer;
    Uri: TLandrixXmlUtf8;
  begin
    Inc(FPos, 2);
    UriStart := FPos;
    while (FPos <= Length(FSource)) and (FSource[FPos] <> '}') do
    begin
      if FSource[FPos] = '{' then
        Error('"{" in a braced URI literal', FPos);
      Inc(FPos);
    end;
    if FPos > Length(FSource) then
      Error('unterminated braced URI literal', Start);
    Uri := CollapseSpace(Copy(FSource, UriStart, FPos - UriStart));
    Inc(FPos);
    FToken.Prefix := '';
    { a prefix, with a meaning in a QName literal only (XPath 4.0) }
    if (FContext.Profile = xppXPath40) and NameAt(FPos, True) then
    begin
      LocalStart := FPos;
      ReadName;
      if (FPos < Length(FSource)) and (FSource[FPos] = ':') and NameAt(FPos + 1, True) then
      begin
        FToken.Prefix := Copy(FSource, LocalStart, FPos - LocalStart);
        CheckName(FToken.Prefix, LocalStart);
        if Uri = '' then
          ErrorCode('XPST0154', 'a name in no namespace has no prefix', LocalStart);
        Inc(FPos);
      end
      else
        FPos := LocalStart;
    end;
    LocalStart := FPos;
    if Wildcard and (FPos <= Length(FSource)) and (FSource[FPos] = '*') then
      Inc(FPos)
    else if NameAt(FPos, True) then
    begin
      ReadName;
      CheckName(Copy(FSource, LocalStart, FPos - LocalStart), LocalStart);
    end
    else
      Error('a local name was expected after the braced URI literal', FPos);
    FToken.Text := 'Q{' + Uri + '}' + Copy(FSource, LocalStart, FPos - LocalStart);
  end;

  { the name of a variable or of a QName literal at FPos }
  procedure ReadVariableName;
  begin
    Start := FPos;
    if IsBraced then
      ReadEQName(False)
    else
    begin
      ReadName;
      if (FPos < Length(FSource)) and (FSource[FPos] = ':') and NameAt(FPos + 1, True) then
      begin
        Inc(FPos);
        ReadName;
      end;
      FToken.Text := Copy(FSource, Start, FPos - Start);
    end;
  end;

begin
  SkipSpace;
  FToken.Position := FPos;
  FToken.Text := '';
  if FPos > Length(FSource) then
  begin
    FToken.Kind := tkEnd;
    Exit;
  end;
  Start := FPos;
  case FSource[FPos] of
    '''', '"':
      begin
        Quote := AnsiChar(FSource[FPos]);
        Inc(FPos);
        S := '';
        while True do
        begin
          if FPos > Length(FSource) then
            Error('unterminated string literal', Start);
          if AnsiChar(FSource[FPos]) = Quote then
          begin
            if PeekChar(1) = Quote then
            begin
              S := S + Copy(FSource, FPos, 1);
              Inc(FPos, 2);
              Continue;
            end;
            Inc(FPos);
            Break;
          end;
          S := S + Copy(FSource, FPos, 1);
          Inc(FPos);
        end;
        FToken.Kind := tkString;
        FToken.Text := S;
      end;
    '0'..'9':
      if (FSource[FPos] = '0') and (FContext.Profile = xppXPath40) and (PeekChar(1) = 'x') then
        ReadBasedInteger(16)
      else if (FSource[FPos] = '0') and (FContext.Profile = xppXPath40) and (PeekChar(1) = 'b') then
        ReadBasedInteger(2)
      else
      begin
        FToken.Kind := tkInteger;
        ReadDigits;
        if (FPos <= Length(FSource)) and (FSource[FPos] = '.') and (PeekChar(1) <> '.') then
        begin
          FToken.Kind := tkDecimal;
          Inc(FPos);
          ReadDigits;
        end;
        EndNumber;
      end;
    '.':
      if PeekChar(1) in ['0'..'9'] then
      begin
        { .5 }
        Inc(FPos);
        FToken.Kind := tkDecimal;
        ReadDigits;
        EndNumber;
      end
      else if PeekChar(1) = '.' then
        Symbol(2)
      else
        Symbol(1);
    '$':
      begin
        Inc(FPos);
        SkipSpace;
        { a let that takes its value apart (XPath 4.0) }
        if (FContext.Profile = xppXPath40) and (FPos <= Length(FSource)) and
          (FSource[FPos] in ['(', '[', '{']) then
        begin
          FToken.Kind := tkSymbol;
          FToken.Text := '$';
          Exit;
        end;
        if not NameAt(FPos, True) then
          Error('a variable name was expected', Start);
        FToken.Kind := tkVariable;
        ReadVariableName;
      end;
    '*':
      if (PeekChar(1) = ':') and NameAt(FPos + 2, True) then
      begin
        { *:local }
        Inc(FPos, 2);
        ReadName;
        FToken.Kind := tkName;
        FToken.Text := Copy(FSource, Start, FPos - Start);
      end
      else
      begin
        FToken.Kind := tkName;
        FToken.Text := '*';
        Inc(FPos);
      end;
    '/':
      if PeekChar(1) = '/' then
        Symbol(2)
      else
        Symbol(1);
    '!':
      if PeekChar(1) = '=' then
        Symbol(2)
      else
        Symbol(1);
    '<', '>':
      if (PeekChar(1) = '=') or (PeekChar(1) = FSource[FPos]) then
        Symbol(2)
      else
        Symbol(1);
    ':':
      if (PeekChar(1) = ':') or (PeekChar(1) = '=') then
        Symbol(2)
      { between the key and the value in a map constructor (XPath 3.1) }
      else if FContext.Profile <> xppXPath20 then
        Symbol(1)
      else
        Error('unexpected character ":"', Start);
    '|':
      if PeekChar(1) = '|' then
        Symbol(2)
      else
        Symbol(1);
    '=':
      { the arrow operator (XPath 3.1) }
      if (PeekChar(1) = '>') and (FContext.Profile <> xppXPath20) then
        Symbol(2)
      { the mapping arrow and the method call (XPath 4.0) }
      else if (PeekChar(1) in ['!', '?']) and (PeekChar(2) = '>') and (FContext.Profile = xppXPath40) then
        Symbol(3)
      else
        Symbol(1);
    '-':
      { the pipeline operator (XPath 4.0) }
      if (PeekChar(1) = '>') and (FContext.Profile = xppXPath40) then
        Symbol(2)
      else
        Symbol(1);
    '(', ')', '[', ']', ',', '@', '+', '?':
      Symbol(1);
    '`', ';':
      { a string template (its content is read by ParseTemplate), the end
        of a declaration (XPath 4.0) }
      if FContext.Profile = xppXPath40 then
        Symbol(1)
      else
        Error('unexpected character', Start);
    '{', '}':
      { the body of an inline function (XPath 3.0), map and array
        constructors (XPath 3.1) }
      if FContext.Profile <> xppXPath20 then
        Symbol(1)
      else
        Error('unexpected character', Start);
    '#':
      { a QName literal (XPath 4.0) }
      if (FContext.Profile = xppXPath40) and NameAt(FPos + 1, True) then
      begin
        Inc(FPos);
        FToken.Kind := tkQName;
        ReadVariableName;
      end
      { a named function reference (XPath 3.0) }
      else if FContext.Profile <> xppXPath20 then
        Symbol(1)
      else
        Error('unexpected character', Start);
  else
    if IsBraced then
    begin
      FToken.Kind := tkName;
      ReadEQName(True);
    end
    else if NameAt(FPos, True) then
    begin
      ReadName;
      if (FPos < Length(FSource)) and (FSource[FPos] = ':') then
      begin
        if NameAt(FPos + 1, True) then
        begin
          Inc(FPos);
          ReadName;
        end
        else if PeekChar(1) = '*' then
          Inc(FPos, 2);
      end;
      FToken.Kind := tkName;
      FToken.Text := Copy(FSource, Start, FPos - Start);
    end
    else if OperatorAt(FPos) then
      Symbol(2)
    else
      Error('unexpected character', Start);
  end;
  if FToken.Kind in [tkName, tkVariable, tkQName] then
    CheckName(FToken.Text, Start);
end;

{ The lexer takes every byte from $80 on as a name character: a name
  with such bytes must consist of the name characters of XML 1.0 fifth
  edition (as the reader), prefix and local part each; a "*" part is a
  wildcard. }
procedure TParser.CheckName(const Name: TLandrixXmlUtf8; Position: Integer);
var
  I, First, Start: Integer;
  Ascii: Boolean;

  procedure Part(Last: Integer);
  var
    Bad: Integer;
  begin
    if (Last < First) or ((Last = First) and (Name[First] = '*')) then
      Exit;
    Bad := LandrixXmlCheckName(PAnsiChar(@Name[First]), Last - First + 1);
    if Bad >= 0 then
      Error('"' + LandrixXmlEscapeForMessage(Name, 60) + '" is not a name', Position + First - 1 + Bad);
  end;

begin
  { an EQName: its local part is checked by the lexer (the URI is any
    text, and its white space is collapsed here) }
  if (Length(Name) > 2) and (Name[1] = 'Q') and (Name[2] = '{') then
    Exit;
  Start := 1;
  Ascii := True;
  for I := Start to Length(Name) do
    if Ord(Name[I]) >= $80 then
    begin
      Ascii := False;
      Break;
    end;
  if Ascii then
    Exit;
  First := Start;
  for I := Start to Length(Name) do
    if Name[I] = ':' then
    begin
      Part(I - 1);
      First := I + 1;
    end;
  Part(Length(Name));
end;

function TParser.IsSymbol(const S: TLandrixXmlUtf8): Boolean;
begin
  Result := (FToken.Kind = tkSymbol) and (FToken.Text = S);
end;

function TParser.IsName(const S: TLandrixXmlUtf8): Boolean;
begin
  Result := (FToken.Kind = tkName) and (FToken.Text = S);
end;

procedure TParser.Expect(const S: TLandrixXmlUtf8);
begin
  if not IsSymbol(S) then
    Error('"' + LandrixXmlUtf8ToString(S) + '" was expected', FToken.Position);
  Next;
end;

{ True if the next non-space character after the current token starts S. }
function TParser.NextIsSymbol(const S: TLandrixXmlUtf8): Boolean;
var
  Saved: Integer;
begin
  Saved := FPos;
  SkipSpace;
  Result := Copy(FSource, FPos, Length(S)) = S;
  FPos := Saved;
end;

function TParser.NewNode(Kind: TLandrixXmlXPathAstKind; Position: Integer): Integer;
begin
  if FCount = Length(FNodes) then
    SetLength(FNodes, 2 * FCount + 16);
  Result := FCount;
  FNodes[Result].Kind := Kind;
  FNodes[Result].Op := 0;
  FNodes[Result].Children := nil;
  FNodes[Result].Predicates := nil;
  FNodes[Result].Slots := nil;
  FNodes[Result].Slot := -1;
  FNodes[Result].Axis := xaxChild;
  FNodes[Result].NodeTest := xptAnyNode;
  FNodes[Result].NamespaceUri := '';
  FNodes[Result].LocalName := '';
  FNodes[Result].RootStart := False;
  FNodes[Result].Selector := False;
  FNodes[Result].Text := '';
  FNodes[Result].Decimal := LandrixXmlDecimalZero;
  FNodes[Result].DoubleValue := LandrixXmlDoubleZero(False);
  FNodes[Result].AtomicType := xikNone;
  FNodes[Result].AllowEmpty := False;
  FNodes[Result].FunctionFlags := [];
  FNodes[Result].Arity := 0;
  FNodes[Result].ParamTypes := nil;
  FNodes[Result].Position := Position;
  Inc(FCount);
end;

procedure TParser.AddChild(Parent, Child: Integer);
begin
  SetLength(FNodes[Parent].Children, Length(FNodes[Parent].Children) + 1);
  FNodes[Parent].Children[High(FNodes[Parent].Children)] := Child;
end;

procedure TParser.AddPredicate(Parent, Child: Integer);
begin
  SetLength(FNodes[Parent].Predicates, Length(FNodes[Parent].Predicates) + 1);
  FNodes[Parent].Predicates[High(FNodes[Parent].Predicates)] := Child;
end;

{ a QName resolved with the static context; without a prefix in no
  namespace, the function namespace (ndFunction) or the default
  element/type namespace (ndElement) }
{ True if the default namespace for elements and types is "##any" (XPath
  4.0): an unprefixed element name has any namespace, an unprefixed type
  name that of xs }
function AnyElementNamespace(Context: TLandrixXmlXPathStaticContext): Boolean;
begin
  Result := (Context.Profile = xppXPath40) and (Context.DefaultElementNamespace = '##any');
end;

procedure TParser.ResolveName(const QName: TLandrixXmlUtf8; Position: Integer; Mode: TNameDefault;
  out NamespaceUri, LocalName: TLandrixXmlUtf8);
var
  Prefix: TLandrixXmlUtf8;
begin
  { an EQName names its namespace itself (an empty URI: none); the
    namespace of xmlns attributes is no name's (as Saxon: XQST0070) }
  if SplitEQName(QName, NamespaceUri, LocalName) then
  begin
    if NamespaceUri = 'http://www.w3.org/2000/xmlns/' then
      ErrorCode('XQST0070', 'the namespace of xmlns attributes cannot be used in a name', Position);
    Exit;
  end;
  if SplitQName(QName, Prefix, LocalName) then
  begin
    if not FContext.LookupNamespace(Prefix, NamespaceUri) then
      ErrorCode('XPST0081', 'the prefix "' + LandrixXmlUtf8ToString(Prefix) + '" is not declared', Position);
  end
  else if Mode = ndFunction then
    NamespaceUri := LandrixXmlXPathFunctionNamespace
  else if (Mode = ndElement) and AnyElementNamespace(FContext) then
    NamespaceUri := LandrixXmlXPathSchemaNamespace
  else if Mode = ndElement then
    NamespaceUri := FContext.DefaultElementNamespace
  else
    NamespaceUri := '';
end;

{ The namespace declarations before the expression (XPath 4.0, section
  4.1): they go to a static context of the parser's own }
procedure TParser.ParseProlog;
var
  Own: TLandrixXmlXPathStaticContext;
  Declared: TLandrixXmlUtf8Array;
  Prefix, Uri: TLandrixXmlUtf8;
  Position, I: Integer;
  Default: Boolean;
begin
  Own := TLandrixXmlXPathStaticContext.Create;
  Own.FProfile := FContext.FProfile;
  Own.FXPath10Compatible := FContext.FXPath10Compatible;
  Own.FUnknownCallCode := FContext.FUnknownCallCode;
  Own.FDefaultElementNamespace := FContext.FDefaultElementNamespace;
  Own.FBaseUri := FContext.FBaseUri;
  Own.FDefaultCollation := FContext.FDefaultCollation;
  Own.FPrefixes := Copy(FContext.FPrefixes, 0, Length(FContext.FPrefixes));
  Own.FUris := Copy(FContext.FUris, 0, Length(FContext.FUris));
  Own.FTreePrefixes := FContext.FTreePrefixes;
  Own.FTreeUris := FContext.FTreeUris;
  Own.FDeriveMissing := FContext.FDeriveMissing;
  Own.FVariables := FContext.FVariables;
  Own.FVariableCount := FContext.FVariableCount;
  Own.FVariableTable := FContext.FVariableTable;
  Own.FFunctions := FContext.FFunctions;
  Own.FLateVariable := FContext.FLateVariable;
  Own.FNamedTypes := FContext.FNamedTypes;
  if FOwnContext then
    FContext.Free;
  FContext := Own;
  FOwnContext := True;
  Declared := nil;
  Default := NextIsSymbol('default');
  repeat
    Next;
    Prefix := '';
    Position := FToken.Position;
    if Default then
    begin
      Next;
      if not IsName('element') then
        Error('"element" was expected', FToken.Position);
      Next;
      if not IsName('namespace') then
        Error('"namespace" was expected', FToken.Position);
      Next;
    end
    else
    begin
      if not IsName('namespace') then
        Error('"namespace" was expected', FToken.Position);
      Next;
      Position := FToken.Position;
      if (FToken.Kind <> tkName) or not IsNCName(FToken.Text) then
        Error('a namespace prefix was expected', Position);
      Prefix := FToken.Text;
      Next;
      Expect('=');
    end;
    if FToken.Kind <> tkString then
      Error('a namespace URI (a string literal) was expected', FToken.Position);
    Uri := CollapseSpace(FToken.Text);
    Next;
    Expect(';');
    if (Prefix = 'xml') or (Prefix = 'xmlns') or (Uri = 'http://www.w3.org/XML/1998/namespace') or
      (Uri = 'http://www.w3.org/2000/xmlns/') then
      ErrorCode('XQST0070', 'the prefixes xml and xmlns and their namespaces cannot be declared', Position);
    if Default then
      Own.FDefaultElementNamespace := Uri
    else
    begin
      for I := 0 to Integer(Length(Declared)) - 1 do
        if Declared[I] = Prefix then
          ErrorCode('XQST0033', 'the prefix "' + LandrixXmlUtf8ToString(Prefix) + '" is declared twice', Position);
      SetLength(Declared, Length(Declared) + 1);
      Declared[Integer(High(Declared))] := Prefix;
      Own.AddNamespace(Prefix, Uri);
    end;
    Default := False;
  until not (IsName('declare') and NextIsSymbol('namespace'));
end;

function TParser.Parse: Integer;
var
  Base: Integer;
begin
  Base := 0;
  FStackBase := PAnsiChar(@Base);
  Next;
  if (FContext.Profile = xppXPath40) and IsName('declare') and
    (NextIsSymbol('default') or NextIsSymbol('namespace')) then
    ParseProlog;
  Result := ParseExpr;
  if FToken.Kind <> tkEnd then
    Error('unexpected "' + LandrixXmlUtf8ToString(FToken.Text) + '"', FToken.Position);
  CheckTreeDepth(Result);
end;

function TParser.ParseExpr: Integer;
var
  First, Seq: Integer;
begin
  First := ParseExprSingle;
  if not IsSymbol(',') then
  begin
    Result := First;
    Exit;
  end;
  Seq := NewNode(xakSequence, FNodes[First].Position);
  AddChild(Seq, First);
  while IsSymbol(',') do
  begin
    Next;
    AddChild(Seq, ParseExprSingle);
  end;
  Result := Seq;
end;

procedure InitSequenceType(out T: TLandrixXmlXPathSequenceType); forward;

function TParser.ParseExprSingle: Integer;
begin
  EnterNesting(FToken.Position);
  Result := ParseExprSingleCore;
  Dec(FNesting);
end;

function TParser.ParseExprSingleCore: Integer;
begin
  if (FToken.Kind = tkName) and (NextIsSymbol('$') or (FContext.Profile = xppXPath40) and StartsForLet) then
  begin
    if FToken.Text = 'for' then
    begin
      Result := ParseQuantified(xakFor, 'return');
      Exit;
    end;
    if FToken.Text = 'some' then
    begin
      Result := ParseQuantified(xakSome, 'satisfies');
      Exit;
    end;
    if FToken.Text = 'every' then
    begin
      Result := ParseQuantified(xakEvery, 'satisfies');
      Exit;
    end;
    if (FToken.Text = 'let') and (FContext.Profile <> xppXPath20) then
    begin
      Result := ParseQuantified(xakLet, 'return');
      Exit;
    end;
  end;
  if IsName('if') and NextIsSymbol('(') then
  begin
    Result := ParseIf;
    Exit;
  end;
  Result := ParseOr;
end;

{ A new local variable Key (namespace URI, #0, local name) bound by
  Node, in scope from here on; returns its slot }
function TParser.AddLocal(Node: Integer; const Key: TLandrixXmlUtf8): Integer;
begin
  Result := FSlotCount;
  Inc(FSlotCount);
  SetLength(FNodes[Node].Slots, Length(FNodes[Node].Slots) + 1);
  FNodes[Node].Slots[High(FNodes[Node].Slots)] := Result;
  if FLocalCount = Length(FLocalNames) then
  begin
    SetLength(FLocalNames, 2 * FLocalCount + 4);
    SetLength(FLocalSlots, 2 * FLocalCount + 4);
  end;
  FLocalNames[FLocalCount] := Key;
  FLocalSlots[FLocalCount] := Result;
  Inc(FLocalCount);
end;

{ The value of Child converted to T by the coercion rules of XPath 4.0
  (section 3.4), What for messages }
function TParser.CoerceNode(Child: Integer; const T: TLandrixXmlXPathSequenceType;
  const What: TLandrixXmlUtf8): Integer;
begin
  Result := NewNode(xakCoerce, FNodes[Child].Position);
  FNodes[Result].SequenceType := T;
  FNodes[Result].Text := What;
  AddChild(Result, Child);
end;

{ True if the current token begins a for or let expression of XPath 4.0:
  "for" may have "member", "key" or "value" before the variable }
function TParser.StartsForLet: Boolean;
var
  Saved: Integer;
  Token: TToken;
begin
  Result := (IsName('for') or IsName('let')) and NextIsSymbol('$');
  if Result or not IsName('for') or
    not (NextIsSymbol('member') or NextIsSymbol('key') or NextIsSymbol('value')) then
    Exit;
  Saved := FPos;
  Token := FToken;
  Next;
  Result := (IsName('member') or IsName('key') or IsName('value')) and NextIsSymbol('$');
  FPos := Saved;
  FToken := Token;
end;

{ $name, in XPath 4.0 with an optional "as T" (then True): Key as
  AddLocal takes it }
function TParser.ReadVariable(out Name, Key: TLandrixXmlUtf8; out T: TLandrixXmlXPathSequenceType): Boolean;
var
  Uri, Local: TLandrixXmlUtf8;
begin
  if FToken.Kind <> tkVariable then
    Error('a variable was expected', FToken.Position);
  Name := FToken.Text;
  ResolveName(Name, FToken.Position, ndNone, Uri, Local);
  Key := Uri + #0 + Local;
  Next;
  Result := (FContext.Profile = xppXPath40) and IsName('as');
  if Result then
  begin
    Next;
    T := ParseSequenceType;
  end
  else
    InitSequenceType(T);
end;

{ The binding $($a, $b) or $[$a, $b] of let, or one with braces (XPath
  4.0, section 4.13.2) at the "$": the value is bound to a variable without a name,
  then each variable to its part of it: an item (the last one to the
  rest), a member of the array, the value of the key with its local name }
procedure TParser.ParseDestructuring(Node: Integer);
var
  Names, Keys: array of TLandrixXmlUtf8;
  Types: array of TLandrixXmlXPathSequenceType;
  Typed: array of Boolean;
  Open, Close: TLandrixXmlUtf8;
  T: TLandrixXmlXPathSequenceType;
  I, Count, Item, Part, Slot, Start: Integer;

  procedure AddPosition(Value: Integer);
  var
    N: Integer;
  begin
    N := NewNode(xakInteger, Start);
    FNodes[N].Decimal := LandrixXmlDecimalFromInt64(Value);
    AddChild(Part, N);
  end;

begin
  Start := FToken.Position;
  Next;
  Open := FToken.Text;
  Close := ')';
  if Open = '[' then
    Close := ']'
  else if Open = '{' then
    Close := '}';
  Next;
  Names := nil;
  Keys := nil;
  Types := nil;
  Typed := nil;
  Count := 0;
  repeat
    if Count = Integer(Length(Names)) then
    begin
      SetLength(Names, 2 * Count + 4);
      SetLength(Keys, 2 * Count + 4);
      SetLength(Types, 2 * Count + 4);
      SetLength(Typed, 2 * Count + 4);
    end;
    Typed[Count] := ReadVariable(Names[Count], Keys[Count], Types[Count]);
    Inc(Count);
    if not IsSymbol(',') then
      Break;
    Next;
  until False;
  Expect(Close);
  InitSequenceType(T);
  T.Occurrence := xocMany;
  if IsName('as') then
  begin
    Next;
    T := ParseSequenceType;
  end;
  if not IsSymbol(':=') then
    Error('":=" was expected', FToken.Position);
  Next;
  Item := CoerceNode(ParseExprSingle, T, 'the value of let');
  if Open <> '(' then
  begin
    { one array or map, whatever the type says }
    InitSequenceType(T);
    T.Kind := xtkArray;
    if Open = '{' then
      T.Kind := xtkMap;
    Item := CoerceNode(Item, T, 'the value of let');
  end;
  AddChild(Node, Item);
  Slot := AddLocal(Node, #0);
  for I := 0 to Count - 1 do
  begin
    Item := NewNode(xakVariable, Start);
    FNodes[Item].Slot := Slot;
    if Open = '(' then
    begin
      Part := NewNode(xakFunction, Start);
      FNodes[Part].Op := Ord(xfnSubsequence);
      FNodes[Part].Text := 'subsequence';
      AddChild(Part, Item);
      AddPosition(I + 1);
      if I < Count - 1 then
        AddPosition(1);
    end
    else
    begin
      Part := NewNode(xakLookup, Start);
      AddChild(Part, Item);
      if Open = '[' then
        AddPosition(I + 1)
      else
      begin
        Item := NewNode(xakString, Start);
        FNodes[Item].Text := Copy(Keys[I], Pos(TLandrixXmlUtf8(#0), Keys[I]) + 1, MaxInt);
        AddChild(Part, Item);
      end;
    end;
    if Typed[I] then
      Part := CoerceNode(Part, Types[I], 'the variable $' + Names[I]);
    AddChild(Node, Part);
    AddLocal(Node, Keys[I]);
  end;
end;

{ for/some/every $a in E (, $b in E)* return|satisfies E; let $a := E
  (, $b := E)* return E. In XPath 4.0:
  - "as" and a type may follow each variable: the value of let is
    converted to it; "for $a as T in E" is "for $i in E return
    let $a as T := $i", so each item is converted by itself;
  - "for member $a", "for key $a value $b" and "at $p" (xakForEach);
  - let takes a sequence, an array or a map apart;
  - after the bindings another for or let may follow without "return".
  The bindings after a typed one of a loop, and after an xakForEach,
  belong to an expression of their own within it. }
function TParser.ParseQuantified(Kind: TLandrixXmlXPathAstKind; const Keyword: TLandrixXmlUtf8): Integer;
var
  SavedLocals, Node, Inner, Item, Mode, Count, I: Integer;
  Names, Keys: array[0..1] of TLandrixXmlUtf8;
  Types: array[0..1] of TLandrixXmlXPathSequenceType;
  Typed: array[0..1] of Boolean;
  Slots: array[0..1] of Integer;
  At, AtKey: TLandrixXmlUtf8;
  AtType: TLandrixXmlXPathSequenceType;
  Is40, HasAt, Nest: Boolean;
begin
  Result := NewNode(Kind, FToken.Position);
  Is40 := FContext.Profile = xppXPath40;
  { the expression the bindings go to; Nest: a further one needs its own }
  Node := Result;
  Nest := False;
  SavedLocals := FLocalCount;
  Next;
  repeat
    if Nest then
    begin
      Inner := NewNode(Kind, FToken.Position);
      AddChild(Node, Inner);
      Node := Inner;
      Nest := False;
    end;
    if (Kind = xakLet) and IsSymbol('$') then
      ParseDestructuring(Node)
    else
    begin
      Mode := 0;
      if Is40 and (Kind = xakFor) then
      begin
        if IsName('member') then
          Mode := 1
        else if IsName('key') then
          Mode := 2
        else if IsName('value') then
          Mode := 3;
        if Mode > 0 then
          Next;
      end;
      Count := 1;
      Typed[0] := ReadVariable(Names[0], Keys[0], Types[0]);
      Typed[1] := False;
      if (Mode = 2) and IsName('value') then
      begin
        Mode := 4;
        Count := 2;
        Next;
        Typed[1] := ReadVariable(Names[1], Keys[1], Types[1]);
        if Keys[1] = Keys[0] then
          ErrorCode('XQST0089', 'the variable $' + LandrixXmlUtf8ToString(Names[1]) + ' is declared twice',
            FToken.Position);
      end;
      HasAt := Is40 and (Kind = xakFor) and IsName('at');
      if HasAt then
      begin
        Next;
        if ReadVariable(At, AtKey, AtType) then
          Error('the variable after "at" has no type', FToken.Position);
        if (AtKey = Keys[0]) or (Count = 2) and (AtKey = Keys[1]) then
          ErrorCode('XQST0089', 'the variable $' + LandrixXmlUtf8ToString(At) + ' is declared twice',
            FToken.Position);
      end;
      if Kind = xakLet then
      begin
        if not IsSymbol(':=') then
          Error('":=" was expected', FToken.Position);
      end
      else if not IsName('in') then
        Error('"in" was expected', FToken.Position);
      Next;
      { the binding expression does not see its own variable }
      Item := ParseExprSingle;
      if Typed[0] and (Kind = xakLet) then
        Item := CoerceNode(Item, Types[0], 'the variable $' + Names[0]);
      if (Mode > 0) or HasAt then
      begin
        if Length(FNodes[Node].Children) > 0 then
        begin
          Inner := NewNode(xakForEach, FNodes[Node].Position);
          AddChild(Node, Inner);
          Node := Inner;
        end;
        FNodes[Node].Kind := xakForEach;
        FNodes[Node].Op := Mode;
        Nest := True;
      end;
      AddChild(Node, Item);
      { for/some/every evaluate their bindings recursively, one level each }
      if (Kind <> xakLet) and (Length(FNodes[Node].Children) > MaxTreeDepth) then
        raise ELandrixXmlXPathError.CreateXPathAt(xecLimit, 'FOER0000', 'more than ' + IntToStr(MaxTreeDepth) +
          ' bindings in one expression at offset ' + IntToStr(FNodes[Result].Position - 1), 0, 0);
      { a variable to convert has no name in a loop: a let has the named one }
      for I := 0 to Count - 1 do
        if Typed[I] and (Kind <> xakLet) then
          Slots[I] := AddLocal(Node, #0)
        else
          Slots[I] := AddLocal(Node, Keys[I]);
      if HasAt then
        AddLocal(Node, AtKey);
      if (Typed[0] or Typed[1]) and (Kind <> xakLet) then
      begin
        Inner := NewNode(xakLet, FNodes[Item].Position);
        FNodes[Inner].Op := 1;
        AddChild(Node, Inner);
        for I := 0 to Count - 1 do
          if Typed[I] then
          begin
            Item := NewNode(xakVariable, FNodes[Inner].Position);
            FNodes[Item].Slot := Slots[I];
            AddChild(Inner, CoerceNode(Item, Types[I], 'the variable $' + Names[I]));
            AddLocal(Inner, Keys[I]);
          end;
        Node := Inner;
        Nest := True;
      end;
    end;
    if not IsSymbol(',') then
      Break;
    Next;
  until False;
  if Is40 and ((Kind = xakFor) or (Kind = xakLet)) and StartsForLet then
    AddChild(Node, ParseExprSingle)
  else
  begin
    if not IsName(Keyword) then
      Error('"' + LandrixXmlUtf8ToString(Keyword) + '" was expected', FToken.Position);
    Next;
    AddChild(Node, ParseExprSingle);
  end;
  FLocalCount := SavedLocals;
end;

function TParser.ParseIf: Integer;
begin
  Result := NewNode(xakIf, FToken.Position);
  Next;
  Expect('(');
  AddChild(Result, ParseExpr);
  Expect(')');
  if IsSymbol('{') and (FContext.Profile = xppXPath40) then
  begin
    { if (C) and an expression in braces: without it () }
    Next;
    if IsSymbol('}') then
      AddChild(Result, NewNode(xakEmpty, FToken.Position))
    else
      AddChild(Result, ParseExpr);
    Expect('}');
    AddChild(Result, NewNode(xakEmpty, FToken.Position));
    Exit;
  end;
  if not IsName('then') then
    Error('"then" was expected', FToken.Position);
  Next;
  AddChild(Result, ParseExprSingle);
  if not IsName('else') then
    Error('"else" was expected', FToken.Position);
  Next;
  AddChild(Result, ParseExprSingle);
end;

function TParser.ParseOr: Integer;
var
  N: Integer;
begin
  Result := ParseAnd;
  while IsName('or') do
  begin
    N := NewNode(xakOr, FToken.Position);
    Next;
    AddChild(N, Result);
    AddChild(N, ParseAnd);
    Result := N;
  end;
end;

function TParser.ParseAnd: Integer;
var
  N: Integer;
begin
  Result := ParseComparison;
  while IsName('and') do
  begin
    N := NewNode(xakAnd, FToken.Position);
    Next;
    AddChild(N, Result);
    AddChild(N, ParseComparison);
    Result := N;
  end;
end;

function TParser.ParseComparison: Integer;
var
  N: Integer;
  Kind: TLandrixXmlXPathAstKind;
  Op: TLandrixXmlXPathCompare;
begin
  Result := ParseStringConcat;
  if IsName('otherwise') then
    Result := ParseOtherwise(Result);
  Kind := xakGeneralCompare;
  if FToken.Kind = tkSymbol then
  begin
    if FToken.Text = '=' then
      Op := xpcEq
    else if FToken.Text = '!=' then
      Op := xpcNe
    else if FToken.Text = '<' then
      Op := xpcLt
    else if FToken.Text = '<=' then
      Op := xpcLe
    else if FToken.Text = '>' then
      Op := xpcGt
    else if FToken.Text = '>=' then
      Op := xpcGe
    else if FToken.Text = '<<' then
    begin
      Kind := xakNodeCompare;
      Op := xpcLt;
    end
    else if FToken.Text = '>>' then
    begin
      Kind := xakNodeCompare;
      Op := xpcGt;
    end
    else
      Exit;
  end
  else if FToken.Kind = tkName then
  begin
    Kind := xakValueCompare;
    if FToken.Text = 'eq' then
      Op := xpcEq
    else if FToken.Text = 'ne' then
      Op := xpcNe
    else if FToken.Text = 'lt' then
      Op := xpcLt
    else if FToken.Text = 'le' then
      Op := xpcLe
    else if FToken.Text = 'gt' then
      Op := xpcGt
    else if FToken.Text = 'ge' then
      Op := xpcGe
    else if FToken.Text = 'is' then
    begin
      Kind := xakNodeCompare;
      Op := xpcEq;
    end
    else if FContext.Profile = xppXPath40 then
    begin
      Kind := xakNodeCompare;
      if FToken.Text = 'is-not' then
        Op := xpcNe
      else if FToken.Text = 'precedes' then
        Op := xpcLt
      else if FToken.Text = 'follows' then
        Op := xpcGt
      else if FToken.Text = 'precedes-or-is' then
        Op := xpcLe
      else if FToken.Text = 'follows-or-is' then
        Op := xpcGe
      else
        Exit;
    end
    else
      Exit;
  end
  else
    Exit;
  N := NewNode(Kind, FToken.Position);
  FNodes[N].Op := Ord(Op);
  Next;
  AddChild(N, Result);
  Result := ParseStringConcat;
  if IsName('otherwise') then
    Result := ParseOtherwise(Result);
  AddChild(N, Result);
  Result := N;
end;

{ Left otherwise B otherwise ... (XPath 4.0, section 4.17), "otherwise"
  the current token: let $v := Left return if (exists($v)) then $v else B,
  $v a variable without a name }
function TParser.ParseOtherwise(Left: Integer): Integer;
var
  Position, Saved, Slot, Choice, Test, V: Integer;

  function Value: Integer;
  begin
    Result := NewNode(xakVariable, Position);
    FNodes[Result].Slot := Slot;
  end;

begin
  Result := Left;
  while IsName('otherwise') and (FContext.Profile = xppXPath40) do
  begin
    Position := FToken.Position;
    Next;
    Left := Result;
    Result := NewNode(xakLet, Position);
    FNodes[Result].Op := 1;
    AddChild(Result, Left);
    Saved := FLocalCount;
    Slot := AddLocal(Result, #0);
    Choice := NewNode(xakIf, Position);
    Test := NewNode(xakFunction, Position);
    FNodes[Test].Op := Ord(xfnExists);
    V := Value;
    AddChild(Test, V);
    AddChild(Choice, Test);
    V := Value;
    AddChild(Choice, V);
    AddChild(Choice, ParseStringConcat);
    AddChild(Result, Choice);
    FLocalCount := Saved;
  end;
end;


{ a || b || c (XPath 3.0, not in xppXPath20) is concat(a, b, c) }
function TParser.ParseStringConcat: Integer;
var
  N: Integer;
begin
  Result := ParseRange;
  if not IsSymbol('||') then
    Exit;
  if FContext.Profile = xppXPath20 then
    Error('"||" is XPath 3.0', FToken.Position);
  N := NewNode(xakFunction, FToken.Position);
  FNodes[N].Op := Ord(xfnConcat);
  AddChild(N, Result);
  while IsSymbol('||') do
  begin
    Next;
    AddChild(N, ParseRange);
  end;
  Result := N;
end;

function TParser.ParseRange: Integer;
var
  N: Integer;
begin
  Result := ParseAdditive;
  if IsName('to') then
  begin
    N := NewNode(xakRange, FToken.Position);
    Next;
    AddChild(N, Result);
    AddChild(N, ParseAdditive);
    Result := N;
  end;
end;

function TParser.ParseAdditive: Integer;
var
  N: Integer;
begin
  Result := ParseMultiplicative;
  while IsSymbol('+') or IsSymbol('-') do
  begin
    N := NewNode(xakArithmetic, FToken.Position);
    if FToken.Text = '+' then
      FNodes[N].Op := Ord(xpaAdd)
    else
      FNodes[N].Op := Ord(xpaSubtract);
    Next;
    AddChild(N, Result);
    AddChild(N, ParseMultiplicative);
    Result := N;
  end;
end;

{ True and Op if the current token is *, div, idiv or mod, or one of the
  signs of XPath 4.0 for * and div (OperatorAt). }
function MultiplicativeOp(const Token: TToken; out Op: TLandrixXmlXPathArithmetic): Boolean;
begin
  Result := True;
  Op := xpaMultiply;
  if (Token.Kind = tkSymbol) and (Length(Token.Text) = 2) and (Ord(Token.Text[1]) = $C3) then
  begin
    if Ord(Token.Text[2]) = $B7 then
      Op := xpaDivide;
  end
  else if Token.Kind <> tkName then
    Result := False
  else if Token.Text = 'div' then
    Op := xpaDivide
  else if Token.Text = 'idiv' then
    Op := xpaIntegerDivide
  else if Token.Text = 'mod' then
    Op := xpaModulo
  else if Token.Text <> '*' then
    Result := False;
end;

function TParser.ParseMultiplicative: Integer;
var
  N: Integer;
  Op: TLandrixXmlXPathArithmetic;
begin
  Result := ParseUnion;
  while MultiplicativeOp(FToken, Op) do
  begin
    N := NewNode(xakArithmetic, FToken.Position);
    FNodes[N].Op := Ord(Op);
    Next;
    AddChild(N, Result);
    AddChild(N, ParseUnion);
    Result := N;
  end;
end;

function TParser.ParseUnion: Integer;
var
  N: Integer;
begin
  Result := ParseIntersectExcept;
  while IsSymbol('|') or IsName('union') do
  begin
    N := NewNode(xakUnion, FToken.Position);
    Next;
    AddChild(N, Result);
    AddChild(N, ParseIntersectExcept);
    Result := N;
  end;
end;

function TParser.ParseIntersectExcept: Integer;
var
  N: Integer;

begin
  Result := ParseButWith;
  while IsName('intersect') or IsName('except') do
  begin
    N := NewNode(xakIntersectExcept, FToken.Position);
    FNodes[N].Op := Ord(IsName('except'));
    Next;
    AddChild(N, Result);
    AddChild(N, ParseButWith);
    Result := N;
  end;
end;

{ E but with E (XPath 4.0, section 4.15.4) }
function TParser.ParseButWith: Integer;
var
  N: Integer;
begin
  Result := ParseInstanceOf;
  while IsName('but') and (FContext.Profile = xppXPath40) do
  begin
    N := NewNode(xakButWith, FToken.Position);
    Next;
    if not IsName('with') then
      Error('"with" was expected', FToken.Position);
    Next;
    AddChild(N, Result);
    AddChild(N, ParseInstanceOf);
    Result := N;
  end;
end;

function TParser.ParseInstanceOf: Integer;
var
  N: Integer;
  T: TLandrixXmlXPathSequenceType;
begin
  Result := ParseTreat;
  if IsName('instance') then
  begin
    N := NewNode(xakInstanceOf, FToken.Position);
    Next;
    if not IsName('of') then
      Error('"of" was expected', FToken.Position);
    Next;
    AddChild(N, Result);
    T := ParseSequenceType;
    FNodes[N].SequenceType := T;
    Result := N;
  end;
end;

function TParser.ParseTreat: Integer;
var
  N: Integer;
  T: TLandrixXmlXPathSequenceType;
begin
  Result := ParseCastable;
  if IsName('coerce') and (FContext.Profile = xppXPath40) then
  begin
    Next;
    if not IsName('as') then
      Error('"as" was expected', FToken.Position);
    Next;
    T := ParseSequenceType;
    Result := CoerceNode(Result, T, 'the value of "coerce as"');
  end;
  if IsName('treat') then
  begin
    N := NewNode(xakTreat, FToken.Position);
    Next;
    if not IsName('as') then
      Error('"as" was expected', FToken.Position);
    Next;
    AddChild(N, Result);
    T := ParseSequenceType;
    FNodes[N].SequenceType := T;
    Result := N;
  end;
end;

function TParser.ParseCastable: Integer;
var
  N: Integer;
begin
  Result := ParseCast;
  if IsName('castable') then
  begin
    N := NewNode(xakCastable, FToken.Position);
    Next;
    if not IsName('as') then
      Error('"as" was expected', FToken.Position);
    Next;
    AddChild(N, Result);
    ParseSingleType(N);
    Result := N;
  end;
end;

function TParser.ParseCast: Integer;
var
  N: Integer;
begin
  Result := ParseArrow;
  if IsSymbol('->') then
    Result := ParsePipeline(Result);
  if IsName('cast') then
  begin
    N := NewNode(xakCast, FToken.Position);
    Next;
    if not IsName('as') then
      Error('"as" was expected', FToken.Position);
    Next;
    AddChild(N, Result);
    ParseSingleType(N);
    Result := N;
  end;
end;

procedure InitSequenceType(out T: TLandrixXmlXPathSequenceType);
begin
  T.Kind := xtkAnyItem;
  T.AtomicType := xikNone;
  T.KindTest := xktAnyNode;
  T.NamespaceUri := '';
  T.LocalName := '';
  T.ContentType := '';
  T.Nilled := False;
  T.ElementTest := False;
  T.Occurrence := xocOne;
  T.Declared := True;
  T.Parts := nil;
end;

{ T, read at Position, as the type of the cast Node, then "?" if there is
  one }
procedure TParser.CastTarget(Node: Integer; const T: TLandrixXmlXPathSequenceType; Position: Integer);
begin
  if not (LandrixXmlXPathTypeIsAtomic(T) or (T.Kind in [xtkArray, xtkMap, xtkRecord])) or
    (T.Kind = xtkAtomic) and (T.AtomicType in [xikNone, xikAnyAtomic]) then
    ErrorCode('XPST0080', 'cannot cast to ' + LandrixXmlXPathSequenceTypeName(T), Position);
  { a type in parentheses }
  if T.Kind = xtkAtomic then
    FNodes[Node].AtomicType := T.AtomicType
  else
    FNodes[Node].SequenceType := T;
  if IsSymbol('?') then
  begin
    FNodes[Node].AllowEmpty := True;
    Next;
  end;
end;

procedure TParser.ParseSingleType(Node: Integer);
var
  Uri, Local: TLandrixXmlUtf8;
  Unknown: string;
  T: TLandrixXmlXPathSequenceType;
  Position: Integer;
begin
  { an unknown type has an error code of its own since XPath 3.1 }
  Unknown := 'XQST0052';
  if FContext.Profile = xppXPath20 then
    Unknown := 'XPST0051';
  InitSequenceType(T);
  FNodes[Node].SequenceType := T;
  { XPath 4.0 (section 4.19.2): also a choice of atomic types, an
    enumeration, an array, map or record type: AtomicType stays xikNone,
    SequenceType has it }
  if (FContext.Profile = xppXPath40) and
    (IsSymbol('(') or (FToken.Kind = tkName) and ((FToken.Text = 'enum') or (FToken.Text = 'array') or
    (FToken.Text = 'map') or (FToken.Text = 'record')) and NextIsSymbol('(')) then
  begin
    Position := FToken.Position;
    ParseItemType(T);
    CastTarget(Node, T, Position);
    Exit;
  end;
  if (FToken.Kind <> tkName) or NameHasWildcard(FToken.Text) or
    (FContext.Profile <> xppXPath20) and NextIsSymbol('(') then
    Error('an atomic type name was expected', FToken.Position);
  ResolveName(FToken.Text, FToken.Position, ndElement, Uri, Local);
  if IsNamedType(Uri, Local, T) then
  begin
    Position := FToken.Position;
    Next;
    CastTarget(Node, T, Position);
    Exit;
  end;
  if (FContext.Profile = xppXPath40) and IsRecordTypeName(Uri, Local) then
  begin
    T.Kind := xtkRecord;
    T.NamespaceUri := Uri;
    T.LocalName := Local;
    FNodes[Node].SequenceType := T;
    Next;
    if IsSymbol('?') then
    begin
      FNodes[Node].AllowEmpty := True;
      Next;
    end;
    Exit;
  end;
  if Uri <> LandrixXmlXPathSchemaNamespace then
  begin
    { in XPath 4.0 the name of an item type may stand here }
    if FContext.Profile = xppXPath40 then
      Unknown := 'XPST0051';
    ErrorCode(Unknown, 'unknown atomic type "' + LandrixXmlUtf8ToString(FToken.Text) + '"', FToken.Position);
  end;
  FNodes[Node].AtomicType := LandrixXmlXPathAtomicTypeByName(Local);
  if (FNodes[Node].AtomicType in XPath31Types) and (FContext.Profile = xppXPath20) then
    ErrorCode('XPST0051', 'unknown atomic type "' + LandrixXmlUtf8ToString(FToken.Text) + '" (XPath 3.1)',
      FToken.Position);
  { xs:anySimpleType: XPST0080 since XPath 3.0 }
  if (FNodes[Node].AtomicType = xikAnyAtomic) or (Local = 'NOTATION') or
    (Local = 'anySimpleType') and (FContext.Profile <> xppXPath20) then
    ErrorCode('XPST0080', 'cannot cast to "' + LandrixXmlUtf8ToString(FToken.Text) + '"', FToken.Position);
  if FNodes[Node].AtomicType = xikNone then
    ErrorCode(Unknown, 'the type "' + LandrixXmlUtf8ToString(FToken.Text) + '" is not supported here',
      FToken.Position);
  Next;
  if IsSymbol('?') then
  begin
    FNodes[Node].AllowEmpty := True;
    Next;
  end;
end;

type
  { the parts of a compound type, filled while it is parsed }
  TTypeParts = class(TInterfacedObject, ILandrixXmlXPathTypeParts)
  public
    Types: array of TLandrixXmlXPathSequenceType;
    { of a function type: read in XPath 4.0 (LandrixXmlXPathTypeInvariant) }
    Invariant: Boolean;
    function Count: Integer;
    function GetObject: TObject;
    procedure Add(const T: TLandrixXmlXPathSequenceType);
  end;

function TTypeParts.Count: Integer;
begin
  Result := Integer(Length(Types));
end;

function TTypeParts.GetObject: TObject;
begin
  Result := Self;
end;

procedure TTypeParts.Add(const T: TLandrixXmlXPathSequenceType);
begin
  SetLength(Types, Length(Types) + 1);
  Types[High(Types)] := T;
end;

function LandrixXmlXPathTypePartCount(const T: TLandrixXmlXPathSequenceType): Integer;
begin
  if T.Parts = nil then
    Result := 0
  else
    Result := T.Parts.Count;
end;

function LandrixXmlXPathTypePart(const T: TLandrixXmlXPathSequenceType; I: Integer): TLandrixXmlXPathSequenceType;
begin
  if (I < 0) or (I >= LandrixXmlXPathTypePartCount(T)) or not (T.Parts.GetObject is TTypeParts) then
    raise ELandrixXmlError.CreateCode(xecInvalidArgument, 'type part ' + IntToStr(I) + ' does not exist');
  Result := TTypeParts(T.Parts.GetObject).Types[I];
end;

function LandrixXmlXPathTypeInvariant(const T: TLandrixXmlXPathSequenceType): Boolean;
begin
  Result := (T.Parts <> nil) and (T.Parts.GetObject is TTypeParts) and TTypeParts(T.Parts.GetObject).Invariant;
end;

function LandrixXmlXPathTypeIsAtomic(const T: TLandrixXmlXPathSequenceType): Boolean;
var
  I: Integer;
begin
  Result := T.Kind in [xtkAtomic, xtkEnum, xtkChoice];
  if T.Kind = xtkChoice then
    for I := 0 to LandrixXmlXPathTypePartCount(T) - 1 do
      if not (LandrixXmlXPathTypePart(T, I).Kind in [xtkAtomic, xtkEnum]) then
        Result := False;
end;

const
  { the built-in types of XML Schema 1.0 and XPath 2.0 }
  TypeNames: array[0..50] of string = (
    'anyType', 'anySimpleType', 'anyAtomicType', 'untyped', 'untypedAtomic', 'string', 'boolean', 'decimal',
    'float', 'double', 'duration', 'dayTimeDuration', 'yearMonthDuration', 'dateTime', 'time', 'date',
    'gYearMonth', 'gYear', 'gMonthDay', 'gDay', 'gMonth', 'hexBinary', 'base64Binary', 'anyURI', 'QName',
    'NOTATION', 'normalizedString', 'token', 'language', 'NMTOKEN', 'NMTOKENS', 'Name', 'NCName', 'ID',
    'IDREF', 'IDREFS', 'ENTITY', 'ENTITIES', 'integer', 'nonPositiveInteger', 'negativeInteger', 'long',
    'int', 'short', 'byte', 'nonNegativeInteger', 'unsignedLong', 'unsignedInt', 'unsignedShort',
    'unsignedByte', 'positiveInteger');

{ The type names of element(N, T) and attribute(N, T). }
function KnownTypeName(const LocalName: TLandrixXmlUtf8): Boolean;
var
  I: Integer;
begin
  for I := Low(TypeNames) to High(TypeNames) do
    if LandrixXmlStringToUtf8(TypeNames[I]) = LocalName then
    begin
      Result := True;
      Exit;
    end;
  Result := False;
end;

{ SequenceType: empty-sequence(), or an item type with an optional
  occurrence indicator. }
function TParser.ParseSequenceType: TLandrixXmlXPathSequenceType;
begin
  InitSequenceType(Result);
  if (FToken.Kind = tkName) and (FToken.Text = 'empty-sequence') and NextIsSymbol('(') then
  begin
    Next;
    Expect('(');
    Expect(')');
    { no occurrence indicator: matches the empty sequence only }
    Result.Kind := xtkEmpty;
    Result.Occurrence := xocOptional;
    Exit;
  end;
  ParseItemType(Result);
  if IsSymbol('?') then
    Result.Occurrence := xocOptional
  else if IsName('*') then
    Result.Occurrence := xocMany
  else if IsSymbol('+') then
    Result.Occurrence := xocOneOrMore
  else
    Exit;
  Next;
end;

{ An item type: item(), a kind test, an atomic type; in XPath 3.1 also a
  function, map or array test and a parenthesized item type (nested
  types count towards the nesting limit). }
procedure TParser.ParseItemType(var T: TLandrixXmlXPathSequenceType);
begin
  EnterNesting(FToken.Position);
  ParseItemTypeCore(T);
  Dec(FNesting);
end;

procedure TLandrixXmlXPathRecordDef.Name(const NamespaceUri, LocalName: TLandrixXmlUtf8;
  const BaseRef: TLandrixXmlXPathSequenceType);
begin
  InitSequenceType(TypeRef);
  TypeRef.Kind := xtkRecord;
  TypeRef.NamespaceUri := NamespaceUri;
  TypeRef.LocalName := LocalName;
  Number := RecordType40Count + LandrixXmlXPathNextSerial;
  TypeRef.ContentType := LandrixXmlStringToUtf8(' ' + IntToStr(Number) + ' ');
  if BaseRef.Kind <> xtkRecord then
    Exit;
  if BaseRef.ContentType <> '' then
    TypeRef.ContentType := TypeRef.ContentType + Copy(BaseRef.ContentType, 2, MaxInt)
  else
    TypeRef.ContentType := TypeRef.ContentType + Copy(RecordNumberText(BaseRef), 2, MaxInt);
end;

function LandrixXmlXPathSimpleRecord(const Names: TLandrixXmlUtf8Array;
  const Types: array of TLandrixXmlXPathSequenceType): TLandrixXmlXPathSequenceType;
var
  Parts: TTypeParts;
  Part: TLandrixXmlXPathSequenceType;
  I: Integer;
begin
  InitSequenceType(Result);
  Result.Kind := xtkRecord;
  Parts := TTypeParts.Create;
  Result.Parts := Parts;
  for I := 0 to Integer(High(Types)) do
  begin
    InitSequenceType(Part);
    Part.Kind := xtkEnum;
    Part.LocalName := Names[I];
    Parts.Add(Part);
    Parts.Add(Types[I]);
  end;
end;

{ T the type of this name the static context has besides those of the
  library }
function TParser.IsNamedType(const Uri, Local: TLandrixXmlUtf8; var T: TLandrixXmlXPathSequenceType): Boolean;
var
  Found: TLandrixXmlXPathSequenceType;
begin
  Result := (FContext.Profile = xppXPath40) and (FContext.NamedTypes <> nil) and
    FContext.NamedTypes.FindType(Uri, Local, Found);
  if Result then
    T := Found;
end;

procedure TParser.ParseItemTypeCore(var T: TLandrixXmlXPathSequenceType);
var
  Name, Uri, Local: TLandrixXmlUtf8;
  Position: Integer;
begin
  if IsSymbol('(') and (FContext.Profile <> xppXPath20) then
  begin
    Next;
    ParseItemType(T);
    if IsSymbol('|') and (FContext.Profile = xppXPath40) then
      ParseChoice(T);
    Expect(')');
    Exit;
  end;
  if FToken.Kind <> tkName then
    Error('a sequence type was expected', FToken.Position);
  Name := FToken.Text;
  Position := FToken.Position;
  if NextIsSymbol('(') then
  begin
    if Name = 'item' then
    begin
      Next;
      Expect('(');
      Expect(')');
    end
    else if ((Name = 'function') or (Name = 'map') or (Name = 'array')) and (FContext.Profile <> xppXPath20) or
      (Name = 'fn') and (FContext.Profile = xppXPath40) then
      ParseCompoundTest(T)
    else if (Name = 'enum') and (FContext.Profile = xppXPath40) then
      ParseEnum(T)
    else if (Name = 'record') and (FContext.Profile = xppXPath40) then
      ParseRecord(T)
    else if (Name = 'jnode') and (FContext.Profile = xppXPath40) then
      ParseJNodeType(T)
    else
    begin
      T.Kind := xtkNode;
      ParseKindTest(T);
    end;
  end
  else
  begin
    if NameHasWildcard(Name) then
      Error('an atomic type name was expected', Position);
    ResolveName(Name, Position, ndElement, Uri, Local);
    if IsNamedType(Uri, Local, T) then
    begin
      Next;
      Exit;
    end;
    if (FContext.Profile = xppXPath40) and IsRecordTypeName(Uri, Local) then
    begin
      T.Kind := xtkRecord;
      T.NamespaceUri := Uri;
      T.LocalName := Local;
      Next;
      Exit;
    end;
    if Uri <> LandrixXmlXPathSchemaNamespace then
      ErrorCode('XPST0051', 'unknown atomic type "' + LandrixXmlUtf8ToString(Name) + '"', Position);
    T.Kind := xtkAtomic;
    T.AtomicType := LandrixXmlXPathAtomicTypeByName(Local);
    if (T.AtomicType in XPath31Types) and (FContext.Profile = xppXPath20) then
      ErrorCode('XPST0051', 'unknown atomic type "' + LandrixXmlUtf8ToString(Name) + '" (XPath 3.1)', Position);
    if (T.AtomicType = xikNone) and (Local <> 'NOTATION') or (T.AtomicType in ListTypes) then
      ErrorCode('XPST0051', 'the type "' + LandrixXmlUtf8ToString(Name) + '" is not supported here', Position);
    Next;
  end;
end;

{ T, or the alternatives of a choice T, added to a choice }
procedure AddAlternatives(Parts: TTypeParts; const T: TLandrixXmlXPathSequenceType);
var
  I: Integer;
begin
  if T.Kind = xtkChoice then
    for I := 0 to LandrixXmlXPathTypePartCount(T) - 1 do
      Parts.Add(LandrixXmlXPathTypePart(T, I))
  else
    Parts.Add(T);
end;

{ (T | U | ...) of XPath 4.0 (section 3.2.5) at the first "|", T read }
procedure TParser.ParseChoice(var T: TLandrixXmlXPathSequenceType);
var
  Parts: TTypeParts;
  Choice, Part: TLandrixXmlXPathSequenceType;
begin
  InitSequenceType(Choice);
  Choice.Kind := xtkChoice;
  Parts := TTypeParts.Create;
  { from here the record owns it }
  Choice.Parts := Parts;
  AddAlternatives(Parts, T);
  while IsSymbol('|') do
  begin
    Next;
    InitSequenceType(Part);
    ParseItemType(Part);
    AddAlternatives(Parts, Part);
  end;
  T := Choice;
end;

{ enum("A", "B", ...) of XPath 4.0 (section 3.2.6) at the current token
  (its name; "(" follows): with one string that string, else a choice }
procedure TParser.ParseEnum(var T: TLandrixXmlXPathSequenceType);
var
  Parts: TTypeParts;
  Choice, Part: TLandrixXmlXPathSequenceType;
begin
  InitSequenceType(Choice);
  Choice.Kind := xtkChoice;
  Parts := TTypeParts.Create;
  Choice.Parts := Parts;
  Next;
  Expect('(');
  repeat
    if FToken.Kind <> tkString then
      Error('a string literal was expected', FToken.Position);
    InitSequenceType(Part);
    Part.Kind := xtkEnum;
    Part.LocalName := FToken.Text;
    Parts.Add(Part);
    Next;
    if not IsSymbol(',') then
      Break;
    Next;
  until False;
  Expect(')');
  if Parts.Count = 1 then
    T := Part
  else
    T := Choice;
end;

{ record(*) or record(NAME as T, "NAME", ...) of XPath 4.0 (section
  3.2.10.1) at the current token (its name; "(" follows) }
procedure TParser.ParseRecord(var T: TLandrixXmlXPathSequenceType);
var
  Parts: TTypeParts;
  Part: TLandrixXmlXPathSequenceType;
  I: Integer;
begin
  T.Kind := xtkRecord;
  Next;
  Expect('(');
  if IsName('*') then
  begin
    Next;
    Expect(')');
    Exit;
  end;
  Parts := TTypeParts.Create;
  { from here the record owns it }
  T.Parts := Parts;
  if not IsSymbol(')') then
    repeat
      if (FToken.Kind <> tkString) and ((FToken.Kind <> tkName) or not IsNCName(FToken.Text)) then
        Error('the name of a field was expected', FToken.Position);
      for I := 0 to Parts.Count div 2 - 1 do
        if Parts.Types[2 * I].LocalName = FToken.Text then
          ErrorCode('XPST0021', 'the field "' + LandrixXmlUtf8ToString(FToken.Text) + '" is declared twice',
            FToken.Position);
      InitSequenceType(Part);
      Part.Kind := xtkEnum;
      Part.LocalName := FToken.Text;
      Parts.Add(Part);
      Next;
      if IsName('as') then
      begin
        Next;
        Parts.Add(ParseSequenceType);
      end
      else
      begin
        InitSequenceType(Part);
        Part.Occurrence := xocMany;
        Parts.Add(Part);
      end;
      if not IsSymbol(',') then
        Break;
      Next;
    until False;
  Expect(')');
end;

{ jnode(), jnode(K) or jnode(K, T) of XPath 4.0 (section 3.2.12) at the
  current token (its name; "(" follows): K is "*", "()", a name (a string)
  or a constant }
procedure TParser.ParseJNodeType(var T: TLandrixXmlXPathSequenceType);
var
  Parts: TTypeParts;
  Key: TLandrixXmlXPathSequenceType;
  Negative: Boolean;
  Number: TLandrixXmlDecimal;
  D: TLandrixXmlDouble;
begin
  T.Kind := xtkJNode;
  Next;
  Expect('(');
  if IsSymbol(')') then
  begin
    Next;
    Exit;
  end;
  InitSequenceType(Key);
  if IsName('*') then
    Next
  else if IsSymbol('(') then
  begin
    Next;
    Expect(')');
    Key.Kind := xtkEmpty;
  end
  else if (FToken.Kind = tkName) and ((FToken.Text = 'true') or (FToken.Text = 'false')) and NextIsSymbol('(') then
  begin
    Key.Kind := xtkAtomic;
    Key.AtomicType := xikBoolean;
    Key.LocalName := FToken.Text;
    Next;
    Expect('(');
    Expect(')');
  end
  else if (FToken.Kind = tkString) or (FToken.Kind = tkName) and IsNCName(FToken.Text) then
  begin
    Key.Kind := xtkEnum;
    Key.LocalName := FToken.Text;
    Next;
  end
  else if FToken.Kind = tkQName then
  begin
    Key.Kind := xtkAtomic;
    Key.AtomicType := xikQName;
    ResolveName(FToken.Text, FToken.Position, ndNone, Key.NamespaceUri, Key.LocalName);
    Next;
  end
  else
  begin
    Negative := IsSymbol('-');
    if Negative then
      Next;
    Key.Kind := xtkAtomic;
    Key.AtomicType := xikDecimal;
    Number := LandrixXmlDecimalZero;
    if FToken.Kind = tkDouble then
    begin
      D := LandrixXmlDoubleParse(FToken.Text);
      if LandrixXmlDoubleIsInfinite(D) then
        Key.LocalName := 'INF'
      else
        Number := LandrixXmlDoubleToDecimal(D);
    end
    else if not (FToken.Kind in [tkInteger, tkDecimal]) then
      Error('"*", "()", a name or a constant was expected', FToken.Position)
    else if not LandrixXmlTryParseDecimal(FToken.Text, Number) then
      ErrorCode('FOAR0002', 'the numeric literal is out of range', FToken.Position);
    { the form the evaluator gives a key (KeyForm) }
    if Key.LocalName = '' then
      Key.LocalName := LandrixXmlFormatDecimal(Number);
    if Negative and (Key.LocalName <> '0') then
      Key.LocalName := '-' + Key.LocalName;
    Next;
  end;
  if IsSymbol(',') or (Key.Kind <> xtkAnyItem) then
  begin
    Parts := TTypeParts.Create;
    { from here the record owns it }
    T.Parts := Parts;
    Parts.Add(Key);
    if IsSymbol(',') then
    begin
      Next;
      Parts.Add(ParseSequenceType);
    end;
  end;
  Expect(')');
end;

{ function(*), function(T, ...) as R, map(*), map(K, V), array(*),
  array(T) at the current token (its name; "(" follows). }
procedure TParser.ParseCompoundTest(var T: TLandrixXmlXPathSequenceType);
var
  Parts: TTypeParts;
  Key: TLandrixXmlXPathSequenceType;
  Position, I: Integer;
  Names: array of TLandrixXmlUtf8;
  Uri, Local: TLandrixXmlUtf8;
begin
  Names := nil;
  if (FToken.Text = 'function') or (FToken.Text = 'fn') then
    T.Kind := xtkFunction
  else if FToken.Text = 'map' then
    T.Kind := xtkMap
  else
    T.Kind := xtkArray;
  Next;
  Expect('(');
  if IsName('*') then
  begin
    Next;
    Expect(')');
    Exit;
  end;
  Parts := TTypeParts.Create;
  { from here the record owns it }
  T.Parts := Parts;
  Parts.Invariant := (T.Kind = xtkFunction) and (FContext.Profile = xppXPath40);
  case T.Kind of
    xtkFunction:
      begin
        if not IsSymbol(')') then
          repeat
            { a parameter may have a name in XPath 4.0, without a meaning }
            if (FContext.Profile = xppXPath40) and (FToken.Kind = tkVariable) then
            begin
              ResolveName(FToken.Text, FToken.Position, ndNone, Uri, Local);
              for I := 0 to Integer(Length(Names)) - 1 do
                if Names[I] = Uri + #0 + Local then
                  ErrorCode('XQST0039', 'the parameter $' + LandrixXmlUtf8ToString(FToken.Text) +
                    ' is declared twice', FToken.Position);
              SetLength(Names, Length(Names) + 1);
              Names[Integer(High(Names))] := Uri + #0 + Local;
              Next;
              if not IsName('as') then
                Error('"as" and the type of the parameter were expected', FToken.Position);
              Next;
            end;
            Parts.Add(ParseSequenceType);
            if not IsSymbol(',') then
              Break;
            Next;
          until False;
        Expect(')');
        if not IsName('as') then
          Error('"as" and the result type were expected', FToken.Position);
        Next;
        Parts.Add(ParseSequenceType);
      end;
    xtkMap:
      begin
        { the key: an atomic type (in XPath 4.0 also an enumeration or a
          choice of atomic types), no occurrence indicator }
        if (FContext.Profile <> xppXPath40) and ((FToken.Kind <> tkName) or NextIsSymbol('(')) then
          Error('an atomic type name was expected', FToken.Position);
        InitSequenceType(Key);
        Position := FToken.Position;
        ParseItemType(Key);
        if not LandrixXmlXPathTypeIsAtomic(Key) then
          ErrorCode('XPST0152', 'the key type of a map must be atomic, not ' +
            LandrixXmlXPathSequenceTypeName(Key), Position);
        Parts.Add(Key);
        Expect(',');
        Parts.Add(ParseSequenceType);
        Expect(')');
      end;
  else
    begin
      Parts.Add(ParseSequenceType);
      Expect(')');
    end;
  end;
end;

{ A kind test at the current token (its name; "(" follows). }
procedure TParser.ParseKindTest(var T: TLandrixXmlXPathSequenceType);
var
  Name: TLandrixXmlUtf8;
  Position: Integer;
begin
  Name := FToken.Text;
  Position := FToken.Position;
  if Name = 'node' then
    T.KindTest := xktAnyNode
  else if (Name = 'xnode') and (FContext.Profile = xppXPath40) then
    T.KindTest := xktXNode
  else if Name = 'document-node' then
    T.KindTest := xktDocument
  else if Name = 'element' then
    T.KindTest := xktElement
  else if Name = 'attribute' then
    T.KindTest := xktAttribute
  else if Name = 'text' then
    T.KindTest := xktText
  else if Name = 'comment' then
    T.KindTest := xktComment
  else if Name = 'processing-instruction' then
    T.KindTest := xktProcessingInstruction
  else if Name = 'namespace-node' then
    T.KindTest := xktNamespace
  else if (Name = 'schema-element') or (Name = 'schema-attribute') then
    ParseSchemaTest
  else
    Error('unknown item type "' + LandrixXmlUtf8ToString(Name) + '()"', Position);
  Next;
  Expect('(');
  case T.KindTest of
    xktProcessingInstruction:
      if (FToken.Kind = tkName) or (FToken.Kind = tkString) then
      begin
        if (FToken.Kind = tkName) and (ContainsByte(FToken.Text, ':') or ContainsByte(FToken.Text, '{') or
          (FToken.Text = '*')) then
          Error('the target of processing-instruction() must be a name without prefix', FToken.Position);
        if (FToken.Kind = tkString) and not IsNCName(Trimmed(FToken.Text)) then
          ErrorCode('XPTY0004', 'the target of processing-instruction() is not a name', FToken.Position);
        T.LocalName := Trimmed(FToken.Text);
        Next;
      end;
    xktDocument:
      { in XPath 4.0 "element" without "(" is a name }
      if IsName('element') and ((FContext.Profile <> xppXPath40) or NextIsSymbol('(')) then
      begin
        T.ElementTest := True;
        Next;
        Expect('(');
        ParseNameAndType(T, True);
        Expect(')');
      end
      else if IsName('schema-element') and ((FContext.Profile <> xppXPath40) or NextIsSymbol('(')) then
        ParseSchemaTest
      else if (FContext.Profile = xppXPath40) and not IsSymbol(')') then
      begin
        { a name or a union of names: that of the element }
        T.ElementTest := True;
        ParseNameAndType(T, True);
      end;
    xktElement:
      ParseNameAndType(T, True);
    xktAttribute:
      ParseNameAndType(T, False);
    xktNamespace:
      { no reserved name in XPath 2.0: with an argument a function call }
      if (FContext.Profile = xppXPath20) and not IsSymbol(')') then
        ErrorCode('XPST0017', 'unknown function namespace-node#1', Position);
  else
    { node(), xnode(), text(), comment() }
  end;
  Expect(')');
end;

{ schema-element(N) or schema-attribute(N) at the current token: the
  name is checked (XPST0003 for none or a wildcard, XPST0081 for an
  unbound prefix), then XPST0008, as there is no schema. }
procedure TParser.ParseSchemaTest;
var
  Name, Uri, Local: TLandrixXmlUtf8;
  Position: Integer;
begin
  Name := FToken.Text;
  Position := FToken.Position;
  Next;
  Expect('(');
  if (FToken.Kind <> tkName) or NameHasWildcard(FToken.Text) then
    Error('a name was expected', FToken.Position);
  if Name = 'schema-element' then
    ResolveName(FToken.Text, FToken.Position, ndElement, Uri, Local)
  else
    ResolveName(FToken.Text, FToken.Position, ndNone, Uri, Local);
  Next;
  Expect(')');
  ErrorCode('XPST0008', '"' + LandrixXmlUtf8ToString(Name) + '()" needs a schema, none is in scope', Position);
end;

{ The arguments of element() and attribute(): nothing, a name or *, and
  optionally a type name (with "?" for elements). In XPath 4.0 instead of
  the name a union a|b|... of names and wildcards: T is then a choice. }
procedure TParser.ParseNameAndType(var T: TLandrixXmlXPathSequenceType; Element: Boolean);
var
  Uri, Local: TLandrixXmlUtf8;
  Names, Part: TLandrixXmlXPathSequenceType;
  Parts, Result40: TTypeParts;
  I: Integer;
begin
  if IsSymbol(')') then
    Exit;
  Parts := nil;
  if FContext.Profile = xppXPath40 then
  begin
    ReadNameTest(Element, T);
    if IsSymbol('|') then
    begin
      { the names of the union }
      InitSequenceType(Names);
      Parts := TTypeParts.Create;
      Names.Parts := Parts;
      Parts.Add(T);
      while IsSymbol('|') do
      begin
        Next;
        ReadNameTest(Element, T);
        Parts.Add(T);
      end;
    end;
  end
  else
  begin
    if FToken.Kind <> tkName then
      Error('a name or "*" was expected', FToken.Position);
    if FToken.Text <> '*' then
    begin
      if NameHasWildcard(FToken.Text) then
        Error('a name or "*" was expected', FToken.Position);
      if Element then
        ResolveName(FToken.Text, FToken.Position, ndElement, T.NamespaceUri, T.LocalName)
      else
        ResolveName(FToken.Text, FToken.Position, ndNone, T.NamespaceUri, T.LocalName);
    end;
    Next;
  end;
  if IsSymbol(',') then
  begin
    Next;
    if (FToken.Kind <> tkName) or NameHasWildcard(FToken.Text) then
      Error('a type name was expected', FToken.Position);
    ResolveName(FToken.Text, FToken.Position, ndElement, Uri, Local);
    if (Uri <> LandrixXmlXPathSchemaNamespace) or not (KnownTypeName(Local) or
      ((Local = 'numeric') or (Local = 'dateTimeStamp') or (Local = 'error')) and
      (FContext.Profile <> xppXPath20)) then
      ErrorCode('XPST0008', 'unknown type "' + LandrixXmlUtf8ToString(FToken.Text) + '"', FToken.Position);
    T.ContentType := Local;
    Next;
    if Element and IsSymbol('?') then
    begin
      T.Nilled := True;
      Next;
    end;
  end;
  if Parts = nil then
    Exit;
  { each name with the kind and the type }
  Result40 := TTypeParts.Create;
  InitSequenceType(Part);
  Part.Kind := xtkChoice;
  Part.KindTest := T.KindTest;
  Part.Parts := Result40;
  for I := 0 to Parts.Count - 1 do
  begin
    T.NamespaceUri := LandrixXmlXPathTypePart(Names, I).NamespaceUri;
    T.LocalName := LandrixXmlXPathTypePart(Names, I).LocalName;
    Result40.Add(T);
  end;
  T := Part;
end;

{ Left -> E -> ... (XPath 4.0, section 4.20), "->" the current token }
function TParser.ParsePipeline(Left: Integer): Integer;
var
  N: Integer;
begin
  Result := Left;
  while IsSymbol('->') do
  begin
    N := NewNode(xakPipeline, FToken.Position);
    Next;
    AddChild(N, Result);
    AddChild(N, ParseArrow);
    Result := N;
  end;
end;

{ Base =?> name(args) (XPath 4.0, section 4.15.5), "=?>" the current
  token: for $m in (Base as maps) return $m?name($m, args), $m a variable
  without a name }
function TParser.ParseMethodCall(Base: Integer): Integer;
var
  T: TLandrixXmlXPathSequenceType;
  Position, Saved, Slot, Call, Lookup, N: Integer;
begin
  Position := FToken.Position;
  Result := NewNode(xakFor, Position);
  InitSequenceType(T);
  T.Kind := xtkMap;
  T.Occurrence := xocMany;
  AddChild(Result, CoerceNode(Base, T, 'the value before "=?>"'));
  Saved := FLocalCount;
  Slot := AddLocal(Result, #0);
  Next;
  if (FToken.Kind <> tkName) or not IsNCName(FToken.Text) then
    Error('the name of a method was expected', FToken.Position);
  Lookup := NewNode(xakLookup, Position);
  N := NewNode(xakVariable, Position);
  FNodes[N].Slot := Slot;
  AddChild(Lookup, N);
  N := NewNode(xakString, FToken.Position);
  FNodes[N].Text := FToken.Text;
  AddChild(Lookup, N);
  Next;
  Call := NewNode(xakDynamicCall, Position);
  AddChild(Call, Lookup);
  N := NewNode(xakVariable, Position);
  FNodes[N].Slot := Slot;
  AddChild(Call, N);
  ParseArguments(Call);
  if PartialApply(Call) then
    Error('a method call takes no placeholder', Position);
  AddChild(Result, Call);
  FLocalCount := Saved;
end;

{ `...` (XPath 4.0, section 4.10.2), its first character the current token
  and FPos after it: the fixed parts and the values of the expressions in
  braces, each with a space between its items, in one string }
function TParser.ParseTemplate: Integer;
var
  Parts: array of Integer;
  Fixed: TLandrixXmlUtf8;
  Start, First, N, E: Integer;
  C: AnsiChar;

  procedure Add(Node: Integer);
  begin
    SetLength(Parts, Length(Parts) + 1);
    Parts[Integer(High(Parts))] := Node;
  end;

  procedure AddFixed;
  var
    K: Integer;
  begin
    if Fixed = '' then
      Exit;
    K := NewNode(xakString, Start);
    FNodes[K].Text := Fixed;
    Add(K);
    Fixed := '';
  end;

begin
  Parts := nil;
  Fixed := '';
  Start := FToken.Position;
  if (FPos < Length(FSource)) and (FSource[FPos] = '`') and (PeekChar(1) = '[') then
    Error('"``[" does not begin a string template', Start);
  while True do
  begin
    First := FPos;
    while (FPos <= Length(FSource)) and not (FSource[FPos] in ['{', '}', '`']) do
      Inc(FPos);
    Fixed := Fixed + Copy(FSource, First, FPos - First);
    if FPos > Length(FSource) then
      Error('unterminated string template', Start);
    C := AnsiChar(FSource[FPos]);
    if PeekChar(1) = C then
    begin
      Fixed := Fixed + Copy(FSource, FPos, 1);
      Inc(FPos, 2);
    end
    else if C = '}' then
      Error('"}" in a string template must be doubled', FPos)
    else if C = '`' then
    begin
      Inc(FPos);
      Break;
    end
    else
    begin
      AddFixed;
      Inc(FPos);
      Next;
      if not IsSymbol('}') then
      begin
        E := ParseExpr;
        { what follows the closing brace belongs to the template }
        if not IsSymbol('}') then
          Error('"}" was expected', FToken.Position);
        N := NewNode(xakFunction, Start);
        FNodes[N].Op := Ord(xfnStringJoin);
        AddChild(N, E);
        E := NewNode(xakString, Start);
        FNodes[E].Text := ' ';
        AddChild(N, E);
        Add(N);
      end;
    end;
  end;
  AddFixed;
  Next;
  if Length(Parts) = 1 then
    Result := Parts[0]
  else if Length(Parts) = 0 then
    Result := NewNode(xakString, Start)
  else
  begin
    Result := NewNode(xakFunction, Start);
    FNodes[Result].Op := Ord(xfnConcat);
    for N := 0 to Integer(High(Parts)) do
      AddChild(Result, Parts[N]);
  end;
end;

{ The namespace of a constructed element without a prefix: that bound to
  the empty prefix, where the host says so (XSLT), or the default
  namespace for elements }
function TParser.ConstructedNamespace: TLandrixXmlUtf8;
begin
  if not FContext.LookupNamespace('', Result) and not AnyElementNamespace(FContext) then
    Result := FContext.DefaultElementNamespace;
end;

{ #name (XPath 4.0, section 4.3.1.3) as the call fn:QName(URI, name);
  Element: the name of a constructed element }
function TParser.ParseQNameLiteral(Element: Boolean): Integer;
var
  Uri, Local, Name: TLandrixXmlUtf8;
  N: Integer;
begin
  Name := FToken.Text;
  ResolveName(Name, FToken.Position, ndNone, Uri, Local);
  if Element and (Name = Local) then
    Uri := ConstructedNamespace;
  if (Length(Name) > 2) and (Name[1] = 'Q') and (Name[2] = '{') then
  begin
    Name := Local;
    if FToken.Prefix <> '' then
      Name := FToken.Prefix + ':' + Local;
  end;
  Result := NewNode(xakFunction, FToken.Position);
  FNodes[Result].Op := Ord(xfnQName);
  N := NewNode(xakString, FToken.Position);
  FNodes[N].Text := Uri;
  AddChild(Result, N);
  N := NewNode(xakString, FToken.Position);
  FNodes[N].Text := Name;
  AddChild(Result, N);
  Next;
end;

{ E => f(args), E => $f(args), E => (expr)(args) (XPath 3.1, only in the
  Saxon profile): a call with E as its first argument (a partial
  application if the arguments have a placeholder); in XPath 4.0 also an
  inline function, a function reference or a constructor of a map or an
  array as the function called; a chain from the left. It binds tighter than cast and weaker than a sign: -1 => abs()
  is abs(-1). In XPath 4.0 also E =!> f(args): for $i in E return
  f($i, args), $i a variable without a name. }
function TParser.ParseArrow: Integer;
var
  N, Callee, Position, Loop, Saved: Integer;
begin
  Result := ParseUnary;
  while IsSymbol('=>') or IsSymbol('=!>') do
  begin
    Position := FToken.Position;
    EnterNesting(Position);
    Loop := -1;
    Saved := FLocalCount;
    if IsSymbol('=!>') then
    begin
      Loop := NewNode(xakFor, Position);
      AddChild(Loop, Result);
      Callee := AddLocal(Loop, #0);
      Result := NewNode(xakVariable, Position);
      FNodes[Result].Slot := Callee;
    end;
    Next;
    { a wildcard (fn:*, *:abs, *) is no function name: a syntax error }
    if (FToken.Kind = tkName) and not NameHasWildcard(FToken.Text) and NextIsSymbol('(') and
      not ((FContext.Profile = xppXPath40) and (IsName('fn') or IsName('function'))) then
      Result := ParseFunctionCall(FToken.Text, FToken.Position, Result)
    else
    begin
      if (FToken.Kind = tkVariable) or IsSymbol('(') or (FContext.Profile = xppXPath40) and
        (StartsConstructor or IsSymbol('[') or IsSymbol('{') or (FToken.Kind = tkName) and
        not NameHasWildcard(FToken.Text) and (NextIsSymbol('#') or NextIsSymbol('('))) then
        Callee := ParsePrimary
      else
      begin
        Error('a function name, a variable or a parenthesized expression was expected after "=>"',
          FToken.Position);
        Callee := -1;
      end;
      if not IsSymbol('(') then
        Error('"(" was expected', FToken.Position);
      N := NewNode(xakDynamicCall, Position);
      AddChild(N, Callee);
      AddChild(N, Result);
      ParseArguments(N);
      PartialApply(N);
      Result := N;
    end;
    if Loop >= 0 then
    begin
      AddChild(Loop, Result);
      Result := Loop;
      FLocalCount := Saved;
    end;
    Dec(FNesting);
  end;
end;

function TParser.ParseUnary: Integer;
var
  N: Integer;
begin
  if IsSymbol('-') then
  begin
    N := NewNode(xakNegate, FToken.Position);
    EnterNesting(FToken.Position);
    Next;
    AddChild(N, ParseUnary);
    Dec(FNesting);
    Result := N;
  end
  else if IsSymbol('+') then
  begin
    N := NewNode(xakUnaryPlus, FToken.Position);
    EnterNesting(FToken.Position);
    Next;
    AddChild(N, ParseUnary);
    Dec(FNesting);
    Result := N;
  end
  else
    Result := ParseSimpleMap;
end;

{ E1 ! E2 ! ... (XPath 3.0, not in xppXPath20): the operands are
  path expressions (a sign binds weaker: -a!b is -(a!b)); a chain is one
  node, evaluated from the left }
function TParser.ParseSimpleMap: Integer;
var
  N: Integer;
begin
  Result := ParsePath;
  if not IsSymbol('!') then
    Exit;
  if FContext.Profile = xppXPath20 then
    Error('"!" is XPath 3.0', FToken.Position);
  N := NewNode(xakSimpleMap, FNodes[Result].Position);
  AddChild(N, Result);
  while IsSymbol('!') do
  begin
    Next;
    AddChild(N, ParsePath);
  end;
  Result := N;
end;

{ descendant-or-self::node(), what "//" stands for }
function TParser.DescendantStep(Position: Integer): Integer;
begin
  Result := NewNode(xakStep, Position);
  FNodes[Result].Axis := xaxDescendantOrSelf;
  FNodes[Result].NodeTest := xptAnyNode;
end;

{ True if the current token can begin a step of a relative path. }
function TParser.StartsStep: Boolean;
begin
  case FToken.Kind of
    tkName, tkString, tkInteger, tkDecimal, tkDouble, tkVariable, tkQName:
      Result := True;
    tkSymbol:
      { a square array constructor too (XPath 3.1; as Saxon, not the unary
        lookup "?") }
      Result := IsSymbol('@') or IsSymbol('.') or IsSymbol('..') or IsSymbol('(') or
        (IsSymbol('[') and (FContext.Profile <> xppXPath20)) or
        (IsSymbol('{') and (FContext.Profile = xppXPath40)) or IsSymbol('`');
  else
    Result := False;
  end;
end;

{ True if the current token begins a map constructor (the name map and a left
  brace) or a curly array constructor (array and a left brace) (XPath 3.1, Saxon profile),
  in XPath 4.0 also a focus function (fn or function and a left brace) }
function TParser.StartsConstructor: Boolean;
begin
  Result := (FContext.Profile <> xppXPath20) and (IsName('map') or IsName('array') or
    (FContext.Profile = xppXPath40) and (IsName('fn') or IsName('function'))) and NextIsSymbol('{');
end;

{ True if the current token begins a node constructor (XPath 4.0): the kind
  of the node and a left brace or, for one with a name, a QName literal }
function TParser.StartsNodeConstructor: Boolean;
var
  Saved: Integer;
begin
  Result := (FContext.Profile = xppXPath40) and (FToken.Kind = tkName) and (IsName('element') or
    IsName('attribute') or IsName('text') or IsName('document') or IsName('comment') or
    IsName('processing-instruction') or IsName('namespace'));
  if not Result or NextIsSymbol('{') then
    Exit;
  Result := NextIsSymbol('#') and not (IsName('text') or IsName('document') or IsName('comment'));
  if not Result then
    Exit;
  Saved := FPos;
  SkipSpace;
  { no white space after "#" (section 4.3.1.3) }
  Result := NameAt(FPos + 1, True);
  FPos := Saved;
end;

{ A node constructor (section 4.13.2) }
function TParser.ParseNodeConstructor: Integer;
var
  Named: Boolean;
  N: Integer;

  { an expression in braces, not added to Result if there is none }
  procedure Enclosed(Required: Boolean);
  begin
    Expect('{');
    if Required or not IsSymbol('}') then
      AddChild(Result, ParseExpr);
    Expect('}');
  end;

begin
  Result := NewNode(xakConstructor, FToken.Position);
  Named := True;
  if IsName('element') then
  begin
    FNodes[Result].Op := Ord(xnkElement);
    FNodes[Result].NamespaceUri := ConstructedNamespace;
  end
  else if IsName('attribute') then
    FNodes[Result].Op := Ord(xnkAttribute)
  else if IsName('processing-instruction') then
    FNodes[Result].Op := Ord(xnkProcessingInstruction)
  else if IsName('namespace') then
    FNodes[Result].Op := LandrixXmlXPathNamespaceConstructor
  else
  begin
    Named := False;
    if IsName('document') then
      FNodes[Result].Op := Ord(xnkDocument)
    else if IsName('text') then
      FNodes[Result].Op := Ord(xnkText)
    else
      FNodes[Result].Op := Ord(xnkComment);
  end;
  Next;
  if Named then
    if FToken.Kind <> tkQName then
      Enclosed(True)
    else if FNodes[Result].Op in [Ord(xnkElement), Ord(xnkAttribute)] then
    begin
      N := ParseQNameLiteral(FNodes[Result].Op = Ord(xnkElement));
      AddChild(Result, N);
    end
    else
    begin
      if not IsNCName(FToken.Text) then
        Error('a name without a namespace was expected', FToken.Position);
      N := NewNode(xakString, FToken.Position);
      FNodes[N].Text := FToken.Text;
      AddChild(Result, N);
      Next;
    end;
  Enclosed(False);
end;

function TParser.ParsePath: Integer;
var
  Path, First: Integer;
begin
  if IsSymbol('/') then
  begin
    Path := NewNode(xakPath, FToken.Position);
    FNodes[Path].RootStart := True;
    Next;
    { "/" alone, or followed by a relative path (anything that can start
      one belongs to it, as the XPath grammar note on a leading "/" says) }
    if not StartsStep then
    begin
      FNodes[Path].Kind := xakRoot;
      Result := Path;
      Exit;
    end;
    Result := ParseRelativePath(Path);
    Exit;
  end;
  if IsSymbol('//') then
  begin
    Path := NewNode(xakPath, FToken.Position);
    FNodes[Path].RootStart := True;
    AddChild(Path, DescendantStep(FToken.Position));
    Next;
    Result := ParseRelativePath(Path);
    Exit;
  end;
  { a relative path: a single step stays as it is }
  First := ParseStep;
  if not IsSymbol('/') and not IsSymbol('//') then
  begin
    Result := First;
    Exit;
  end;
  Path := NewNode(xakPath, FNodes[First].Position);
  AddChild(Path, First);
  Result := ParseRelativeSteps(Path);
end;

function TParser.ParseRelativePath(Path: Integer): Integer;
begin
  AddStep(Path, ParseStep);
  Result := ParseRelativeSteps(Path);
end;

{ XPath 4.0, section 4.7.3: whether the expression at Node is
  navigational, so that it gives JNodes as a step from a JNode, not keys }
function TParser.Navigational(Node: Integer): Boolean;
var
  I, First: Integer;
  N: ^TLandrixXmlXPathAstNode;
begin
  Result := True;
  { the first operand in the loop: "a | b | c" and the like nest there, as
    deep as the expression is long }
  while Result do
  begin
    N := @FNodes[Node];
    First := 0;
    case N^.Kind of
      xakContextItem, xakStep, xakRoot, xakEmpty:
        Exit;
      xakPath:
        if N^.RootStart then
          Exit;
      xakUnion, xakIntersectExcept, xakSequence:
        { all operands };
      xakFilter, xakDemand:
        begin
          Node := N^.Children[0];
          Continue;
        end;
      { the branches (without "else" the empty sequence) }
      xakIf:
        First := 1;
      { the return expression; of "otherwise" (see ParseOtherwise) both
        operands }
      xakFor, xakForEach, xakLet:
        begin
          First := Integer(High(N^.Children));
          I := N^.Children[First];
          if (N^.Kind = xakLet) and (N^.Op = 1) and (FNodes[I].Kind = xakIf) and
            (FNodes[FNodes[I].Children[1]].Kind = xakVariable) and
            (FNodes[FNodes[I].Children[1]].Slot = N^.Slots[0]) then
          begin
            Result := Navigational(FNodes[I].Children[2]);
            Node := N^.Children[0];
            Continue;
          end;
        end;
    else
      begin
        Result := False;
        Exit;
      end;
    end;
    for I := First + 1 to Integer(High(N^.Children)) do
      if not Navigational(N^.Children[I]) then
        Result := False;
    if First > Integer(High(N^.Children)) then
      Exit;
    Node := N^.Children[First];
  end;
end;

{ Step added to the path Path }
procedure TParser.AddStep(Path, Step: Integer);
begin
  if FContext.Profile = xppXPath40 then
    FNodes[Step].Selector := not Navigational(Step);
  AddChild(Path, Step);
end;

{ the steps after the first one: ("/" | "//") step ... }
function TParser.ParseRelativeSteps(Path: Integer): Integer;
begin
  while IsSymbol('/') or IsSymbol('//') do
  begin
    if IsSymbol('//') then
      AddChild(Path, DescendantStep(FToken.Position));
    Next;
    AddStep(Path, ParseStep);
  end;
  Result := Path;
end;

const
  AxisNames: array[TLandrixXmlXPathAxis] of string = ('child', 'descendant', 'attribute', 'self',
    'descendant-or-self', 'following-sibling', 'parent', 'ancestor', 'preceding-sibling', 'preceding',
    'ancestor-or-self', 'following', 'namespace', 'following-or-self', 'following-sibling-or-self',
    'preceding-or-self', 'preceding-sibling-or-self', 'item');

function TParser.ParseStep: Integer;
var
  Step: Integer;
  A: TLandrixXmlXPathAxis;
  Found: Boolean;
begin
  if IsSymbol('..') then
  begin
    Step := NewNode(xakStep, FToken.Position);
    FNodes[Step].Axis := xaxParent;
    FNodes[Step].NodeTest := xptAnyNode;
    Next;
    ParsePredicates(Step);
    Result := ParsePostfix(Step, True);
    Exit;
  end;
  if IsSymbol('@') then
  begin
    Step := NewNode(xakStep, FToken.Position);
    FNodes[Step].Axis := xaxAttribute;
    Next;
    if not ParseNodeTest(Step) then
      Error('a node test was expected', FToken.Position);
    ParsePredicates(Step);
    Result := ParsePostfix(Step, True);
    Exit;
  end;
  if (FToken.Kind = tkName) and NextIsSymbol('::') then
  begin
    Step := NewNode(xakStep, FToken.Position);
    Found := False;
    for A := Low(TLandrixXmlXPathAxis) to High(TLandrixXmlXPathAxis) do
      if (FToken.Text = LandrixXmlStringToUtf8(AxisNames[A])) and
        ((A <= xaxNamespace) or (FContext.Profile = xppXPath40)) then
      begin
        FNodes[Step].Axis := A;
        Found := True;
      end;
    if not Found then
      Error('unknown axis "' + LandrixXmlUtf8ToString(FToken.Text) + '"', FToken.Position);
    Next;
    Expect('::');
    if not ParseNodeTest(Step) then
      Error('a node test was expected', FToken.Position);
    ParsePredicates(Step);
    Result := ParsePostfix(Step, True);
    Exit;
  end;
  { a name test or kind test on the child axis (the attribute axis for
    attribute(), the namespace axis for namespace-node()), else a postfix
    expression (a named function reference name#N and the constructors of
    maps and curly arrays too) }
  if (FToken.Kind = tkName) and not ((FContext.Profile <> xppXPath20) and NextIsSymbol('#')) and
    not StartsConstructor and not StartsNodeConstructor then
  begin
    Step := NewNode(xakStep, FToken.Position);
    FNodes[Step].Axis := xaxChild;
    if ParseNodeTest(Step) then
    begin
      if (FNodes[Step].NodeTest = xptAnyAttribute) or ((FNodes[Step].NodeTest = xptKindTest) and
        (FNodes[Step].SequenceType.KindTest = xktAttribute)) then
        FNodes[Step].Axis := xaxAttribute
      else if (FNodes[Step].NodeTest = xptKindTest) and (FNodes[Step].SequenceType.KindTest = xktNamespace) then
        FNodes[Step].Axis := xaxNamespace;
      ParsePredicates(Step);
      Result := ParsePostfix(Step, True);
      Exit;
    end;
    { not a node test: drop the node again }
    Dec(FCount);
  end;
  Result := ParsePostfix(ParsePrimary, False);
end;

{ The postfix operators after Primary: predicates, (Saxon profile)
  dynamic calls and lookups, in the order written: $f(1)[2](3) calls the
  second item of the first call's result; the predicates in a row form
  one filter. After an axis step (AxisStep; its predicates parsed
  already) Primary is the step: only a lookup may follow, as Saxon reads r?a (XPath 3.1
  allows it after a primary expression only, and so does the profile
  xppXPath40); then the rest. }
function TParser.ParsePostfix(Primary: Integer; AxisStep: Boolean): Integer;
var
  Step, Filter: Integer;
begin
  Result := Primary;
  if AxisStep and (not (IsSymbol('?') and (FContext.Profile <> xppXPath20)) or
    (FContext.Profile = xppXPath40)) then
    Exit;
  Filter := -1;
  while True do
    if IsSymbol('?') and (FContext.Profile <> xppXPath20) then
    begin
      Result := ParseLookup(Result);
      Filter := -1;
    end
    else if IsSymbol('[') then
    begin
      if Filter < 0 then
      begin
        Filter := NewNode(xakFilter, FNodes[Result].Position);
        AddChild(Filter, Result);
        Result := Filter;
      end;
      Next;
      AddPredicate(Filter, ParseExpr);
      Expect(']');
      if FContext.Profile = xppXPath40 then
      begin
        Result := NoteDemand(Filter);
        { more predicates filter the items it gives }
        if Result <> Filter then
          Filter := -1;
      end;
    end
    else if IsSymbol('(') and (FContext.Profile <> xppXPath20) then
    begin
      Step := NewNode(xakDynamicCall, FToken.Position);
      AddChild(Step, Result);
      ParseArguments(Step);
      PartialApply(Step);
      Result := Step;
      Filter := -1;
    end
    else if IsSymbol('=?>') then
    begin
      Result := ParseMethodCall(Result);
      Filter := -1;
    end
    else
      Break;
end;

{ A name or wildcard (XPath 4.0) at the current token as the name of the
  test T of an element (Element) or an attribute }
procedure TParser.ReadNameTest(Element: Boolean; var T: TLandrixXmlXPathSequenceType);
var
  Name, Uri, Local: TLandrixXmlUtf8;
begin
  if FToken.Kind <> tkName then
    Error('a name or a wildcard was expected', FToken.Position);
  Name := FToken.Text;
  if SplitEQName(Name, Uri, Local) and (Local = '*') then
  begin
    T.NamespaceUri := Uri;
    T.LocalName := '*';
  end
  else if Name = '*' then
  begin
    T.NamespaceUri := '';
    T.LocalName := '';
  end
  else if Copy(Name, 1, 2) = '*:' then
  begin
    T.NamespaceUri := '*';
    T.LocalName := Copy(Name, 3, MaxInt);
  end
  else if (Length(Name) > 2) and (Copy(Name, Length(Name) - 1, 2) = ':*') then
  begin
    ResolveName(Copy(Name, 1, Length(Name) - 1) + 'x', FToken.Position, ndNone, T.NamespaceUri, Local);
    T.LocalName := '*';
  end
  else if Element and AnyElementNamespace(FContext) and not ContainsByte(Name, ':') and
    not ContainsByte(Name, '{') then
  begin
    T.NamespaceUri := '*';
    T.LocalName := Name;
  end
  else if Element then
    ResolveName(Name, FToken.Position, ndElement, T.NamespaceUri, T.LocalName)
  else
    ResolveName(Name, FToken.Position, ndNone, T.NamespaceUri, T.LocalName);
  Next;
end;

{ The union (a|text()|...) of XPath 4.0 (section 4.7.5.2) as the node test
  of Step, "(" the current token: a choice of kind tests, the names those
  of the principal node kind of the axis }
procedure TParser.ParseUnionTest(Step: Integer);
var
  Parts: TTypeParts;
  Choice, Part: TLandrixXmlXPathSequenceType;
  Other: Integer;
begin
  InitSequenceType(Choice);
  Choice.Kind := xtkChoice;
  Choice.KindTest := xktElement;
  Parts := TTypeParts.Create;
  { from here the record owns it }
  Choice.Parts := Parts;
  repeat
    Next;
    InitSequenceType(Part);
    Part.Kind := xtkNode;
    if (FToken.Kind = tkName) and NextIsSymbol('(') then
    begin
      Other := NewNode(xakStep, FToken.Position);
      if not ParseNodeTest(Other) then
        Error('a node test was expected', FToken.Position);
      case FNodes[Other].NodeTest of
        xptAnyNode: Part.KindTest := xktAnyNode;
        xptText: Part.KindTest := xktText;
        xptComment: Part.KindTest := xktComment;
        xptProcessingInstruction:
          begin
            Part.KindTest := xktProcessingInstruction;
            Part.LocalName := FNodes[Other].LocalName;
          end;
        xptDocumentNode: Part.KindTest := xktDocument;
        xptAnyElement: Part.KindTest := xktElement;
        xptAnyAttribute: Part.KindTest := xktAttribute;
      else
        Part := FNodes[Other].SequenceType;
      end;
      Dec(FCount);
    end
    else
    begin
      if FNodes[Step].Axis = xaxAttribute then
        Part.KindTest := xktAttribute
      else if FNodes[Step].Axis = xaxNamespace then
        Part.KindTest := xktNamespace
      else
        Part.KindTest := xktElement;
      { AtomicType tells a name from element(name), for the keys of JNodes }
      if IsNCName(FToken.Text) then
        Part.AtomicType := xikString
      else
        Part.AtomicType := xikQName;
      ReadNameTest(Part.KindTest = xktElement, Part);
    end;
    if (Part.KindTest = xktAnyNode) or (Part.KindTest = xktNamespace) and (Choice.KindTest <> xktAnyNode) then
      Choice.KindTest := Part.KindTest;
    AddAlternatives(Parts, Part);
  until not IsSymbol('|');
  Expect(')');
  FNodes[Step].NodeTest := xptKindTest;
  FNodes[Step].SequenceType := Choice;
end;

{ A name test or kind test at the current token; False (nothing consumed)
  if the token is a function call instead. }
function TParser.ParseNodeTest(Step: Integer): Boolean;
var
  Name, Prefix, Local, Uri: TLandrixXmlUtf8;
  Position: Integer;
  T: TLandrixXmlXPathSequenceType;
begin
  Result := False;
  { after an axis or "@" only }
  if IsSymbol('(') and (FContext.Profile = xppXPath40) then
  begin
    ParseUnionTest(Step);
    Result := True;
    Exit;
  end;
  if IsSymbol('{') and (FContext.Profile = xppXPath40) then
  begin
    Next;
    FNodes[Step].NodeTest := xptDynamic;
    if IsSymbol('}') then
      AddChild(Step, NewNode(xakEmpty, FToken.Position))
    else
      AddChild(Step, ParseExpr);
    Expect('}');
    Result := True;
    Exit;
  end;
  if FToken.Kind <> tkName then
    Exit;
  Name := FToken.Text;
  Position := FToken.Position;
  { a wildcard is no function name }
  if NameHasWildcard(Name) and NextIsSymbol('(') then
    Error('a wildcard cannot be followed by "("', Position);
  if NextIsSymbol('(') then
  begin
    { element(), attribute() and document-node() as in a sequence type
      (names, types, unbound prefixes XPST0081, schema-element() and
      schema-attribute() XPST0008 without a schema), and namespace-node() }
    if (Name = 'element') or (Name = 'attribute') or (Name = 'document-node') or (Name = 'schema-element') or
      (Name = 'schema-attribute') or (Name = 'namespace-node') or
      ((Name = 'xnode') or (Name = 'jnode')) and (FContext.Profile = xppXPath40) then
    begin
      InitSequenceType(T);
      T.Kind := xtkNode;
      if Name = 'jnode' then
        ParseJNodeType(T)
      else
        ParseKindTest(T);
      FNodes[Step].SequenceType := T;
      FNodes[Step].NodeTest := xptKindTest;
      if (T.Kind = xtkNode) and (T.LocalName = '') and (T.ContentType = '') and not T.ElementTest then
        if T.KindTest = xktElement then
          FNodes[Step].NodeTest := xptAnyElement
        else if T.KindTest = xktAttribute then
          FNodes[Step].NodeTest := xptAnyAttribute
        else if T.KindTest = xktDocument then
          FNodes[Step].NodeTest := xptDocumentNode;
      Result := True;
      Exit;
    end;
    { the other kind tests }
    if Name = 'node' then
      FNodes[Step].NodeTest := xptAnyNode
    else if Name = 'text' then
      FNodes[Step].NodeTest := xptText
    else if Name = 'comment' then
      FNodes[Step].NodeTest := xptComment
    else if Name = 'processing-instruction' then
      FNodes[Step].NodeTest := xptProcessingInstruction
    else
      Exit;
    Next;
    Expect('(');
    if FNodes[Step].NodeTest = xptProcessingInstruction then
    begin
      if (FToken.Kind = tkName) or (FToken.Kind = tkString) then
      begin
        if (FToken.Kind = tkName) and (ContainsByte(FToken.Text, ':') or ContainsByte(FToken.Text, '{') or
          (FToken.Text = '*')) then
          Error('the target of processing-instruction() must be a name without prefix', FToken.Position);
        if (FToken.Kind = tkString) and not IsNCName(Trimmed(FToken.Text)) then
          ErrorCode('XPTY0004', 'the target of processing-instruction() is not a name', FToken.Position);
        FNodes[Step].LocalName := Trimmed(FToken.Text);
        Next;
      end;
    end;
    Expect(')');
    Result := True;
    Exit;
  end;
  if SplitEQName(Name, Uri, Local) then
  begin
    { an EQName, also with "*": no default namespace }
    if Local = '*' then
      FNodes[Step].NodeTest := xptNamespaceWildcard
    else
    begin
      ResolveName(Name, Position, ndNone, Uri, Local);
      FNodes[Step].NodeTest := xptName;
      FNodes[Step].LocalName := Local;
    end;
    FNodes[Step].NamespaceUri := Uri;
  end
  else if Name = '*' then
    FNodes[Step].NodeTest := xptAnyName
  else if Copy(Name, 1, 2) = '*:' then
  begin
    FNodes[Step].NodeTest := xptLocalWildcard;
    FNodes[Step].LocalName := Copy(Name, 3, MaxInt);
  end
  else if (Length(Name) > 2) and (Copy(Name, Length(Name) - 1, 2) = ':*') then
  begin
    Prefix := Copy(Name, 1, Length(Name) - 2);
    if not FContext.LookupNamespace(Prefix, Uri) then
      ErrorCode('XPST0081', 'the prefix "' + LandrixXmlUtf8ToString(Prefix) + '" is not declared', Position);
    FNodes[Step].NodeTest := xptNamespaceWildcard;
    FNodes[Step].NamespaceUri := Uri;
  end
  else
  begin
    { the default element namespace on the axes of elements }
    FNodes[Step].NodeTest := xptName;
    if (FContext.Profile = xppXPath40) and not ContainsByte(Name, ':') then
      FNodes[Step].Text := Name;
    if FNodes[Step].Axis in [xaxAttribute, xaxNamespace] then
      ResolveName(Name, Position, ndNone, Uri, Local)
    else
    begin
      ResolveName(Name, Position, ndElement, Uri, Local);
      if AnyElementNamespace(FContext) and not ContainsByte(Name, ':') then
      begin
        Uri := '';
        FNodes[Step].NodeTest := xptLocalWildcard;
      end;
    end;
    FNodes[Step].NamespaceUri := Uri;
    FNodes[Step].LocalName := Local;
  end;
  Next;
  Result := True;
end;

procedure TParser.ParsePredicates(Node: Integer);
begin
  while IsSymbol('[') do
  begin
    Next;
    AddPredicate(Node, ParseExpr);
    Expect(']');
  end;
end;

function TParser.ParsePrimary: Integer;
var
  Uri, Local, Key: TLandrixXmlUtf8;
  Slot: Integer;
begin
  case FToken.Kind of
    tkString:
      begin
        Result := NewNode(xakString, FToken.Position);
        FNodes[Result].Text := FToken.Text;
        Next;
      end;
    tkInteger:
      begin
        Result := NewNode(xakInteger, FToken.Position);
        if not LandrixXmlTryParseDecimal(FToken.Text, FNodes[Result].Decimal) then
          ErrorCode('FOAR0002', 'the numeric literal is out of range', FToken.Position);
        Next;
      end;
    tkDecimal:
      begin
        Result := NewNode(xakDecimal, FToken.Position);
        if not LandrixXmlTryParseDecimal(FToken.Text, FNodes[Result].Decimal) then
          ErrorCode('FOAR0002', 'the numeric literal is out of range', FToken.Position);
        Next;
      end;
    tkDouble:
      begin
        Result := NewNode(xakDouble, FToken.Position);
        FNodes[Result].DoubleValue := LandrixXmlDoubleParse(FToken.Text);
        Next;
      end;
    tkQName:
      Result := ParseQNameLiteral;
    tkVariable:
      begin
        Result := NewNode(xakVariable, FToken.Position);
        ResolveName(FToken.Text, FToken.Position, ndNone, Uri, Local);
        Key := Uri + #0 + Local;
        Slot := ResolveVariable(Key, Uri, Local, FScopeCount, FLocalCount, FToken.Position);
        if Slot < 0 then
          ErrorCode('XPST0008', 'the variable $' + LandrixXmlUtf8ToString(FToken.Text) + ' is not declared',
            FToken.Position);
        FNodes[Result].Slot := Slot;
        Next;
      end;
    tkName:
      if StartsConstructor then
      begin
        if FToken.Text = 'map' then
          Result := ParseMapConstructor
        else if (FToken.Text = 'fn') or (FToken.Text = 'function') then
          Result := ParseInlineFunction
        else
          Result := ParseArrayConstructor;
      end
      else if StartsNodeConstructor then
        Result := ParseNodeConstructor
      else if (FContext.Profile <> xppXPath20) and NextIsSymbol('#') then
        Result := ParseFunctionRef
      else if (FContext.Profile <> xppXPath20) and ((FToken.Text = 'function') or
        (FToken.Text = 'fn') and (FContext.Profile = xppXPath40)) and NextIsSymbol('(') then
        Result := ParseInlineFunction
      else
      begin
        if not NextIsSymbol('(') then
          Error('unexpected "' + LandrixXmlUtf8ToString(FToken.Text) + '"', FToken.Position);
        Result := ParseFunctionCall(FToken.Text, FToken.Position);
      end;
    tkSymbol:
      if IsSymbol('.') then
      begin
        Result := NewNode(xakContextItem, FToken.Position);
        Next;
      end
      else if IsSymbol('(') then
      begin
        Next;
        if IsSymbol(')') then
        begin
          Result := NewNode(xakEmpty, FToken.Position);
          Next;
        end
        else
        begin
          Result := ParseExpr;
          Expect(')');
        end;
      end
      else if IsSymbol('[') and (FContext.Profile <> xppXPath20) then
        Result := ParseArrayConstructor
      else if IsSymbol('{') and (FContext.Profile = xppXPath40) then
        Result := ParseMapConstructor
      else if IsSymbol('`') then
        Result := ParseTemplate
      else if IsSymbol('?') and (FContext.Profile <> xppXPath20) then
        { the unary lookup ?K: a lookup on the context item }
        Result := ParseLookup(NewNode(xakContextItem, FToken.Position))
      else
      begin
        Error('unexpected "' + LandrixXmlUtf8ToString(FToken.Text) + '"', FToken.Position);
        Result := -1;
      end;
  else
    Error('unexpected end of the expression', FToken.Position);
    Result := -1;
  end;
end;

{ A lookup Base?K (XPath 3.1, Saxon profile), "?" the current token. The
  key specifier: an NCName (a string key), an IntegerLiteral, a
  parenthesized expression (evaluated in the focus of the lookup
  expression, not the map's) or "*" (all values or members). }
function TParser.ParseLookup(Base: Integer): Integer;
var
  Key, Position, Start: Integer;
begin
  Result := NewNode(xakLookup, FToken.Position);
  AddChild(Result, Base);
  { a name is read as an NCName: a colon after it is no prefix but the
    colon of a map constructor (the key $m?a:1 is $m?a, then the value 1) }
  SkipSpace;
  if NameAt(FPos, True) then
  begin
    Start := FPos;
    while NameAt(FPos, False) do
      Inc(FPos);
    FToken.Kind := tkName;
    FToken.Position := Start;
    FToken.Text := Copy(FSource, Start, FPos - Start);
    CheckName(FToken.Text, Start);
  end
  else
    Next;
  Position := FToken.Position;
  if IsName('*') then
  begin
    FNodes[Result].Op := 1;
    Next;
  end
  else if (FToken.Kind = tkName) and IsNCName(FToken.Text) then
  begin
    Key := NewNode(xakString, Position);
    FNodes[Key].Text := FToken.Text;
    AddChild(Result, Key);
    Next;
  end
  else if FToken.Kind = tkInteger then
  begin
    Key := NewNode(xakInteger, Position);
    if not LandrixXmlTryParseDecimal(FToken.Text, FNodes[Key].Decimal) then
      ErrorCode('FOAR0002', 'the numeric literal is out of range', Position);
    AddChild(Result, Key);
    Next;
  end
  else if IsSymbol('(') then
  begin
    Next;
    if IsSymbol(')') then
      Key := NewNode(xakEmpty, Position)
    else
      Key := ParseExpr;
    Expect(')');
    AddChild(Result, Key);
  end
  else if (FContext.Profile = xppXPath40) and ((FToken.Kind in [tkString, tkDecimal, tkDouble, tkVariable, tkQName]) or
    IsSymbol('.')) then
    AddChild(Result, ParsePrimary)
  else
    Error('a name, an integer, "(" or "*" was expected after the lookup operator "?"', Position);
end;

{ A map constructor (XPath 3.1, Saxon profile): map, then K : V, ... in
  braces; "map" the current token. Each key, then its value. }
function TParser.ParseMapConstructor: Integer;
var
  Key, Maps: Integer;
begin
  Result := NewNode(xakMapConstructor, FToken.Position);
  { without the keyword in XPath 4.0 }
  if IsName('map') then
    Next;
  Expect('{');
  if not IsSymbol('}') then
    repeat
      Key := ParseExprSingle;
      if (FContext.Profile = xppXPath40) and not IsSymbol(':') then
      begin
        Maps := NewNode(xakEmpty, FNodes[Key].Position);
        FNodes[Maps].Op := 1;
        AddChild(Result, Maps);
        AddChild(Result, Key);
      end
      else
      begin
        AddChild(Result, Key);
        Expect(':');
        AddChild(Result, ParseExprSingle);
      end;
      if not IsSymbol(',') then
        Break;
      Next;
    until False;
  Expect('}');
end;

{ [E, ...] or the curly array constructor (XPath 3.1, Saxon profile), "[" or "array" the
  current token }
function TParser.ParseArrayConstructor: Integer;
begin
  Result := NewNode(xakArrayConstructor, FToken.Position);
  if IsSymbol('[') then
  begin
    Next;
    if not IsSymbol(']') then
      repeat
        AddChild(Result, ParseExprSingle);
        if not IsSymbol(',') then
          Break;
        Next;
      until False;
    Expect(']');
    Exit;
  end;
  FNodes[Result].Op := 1;
  Next;
  Expect('{');
  if not IsSymbol('}') then
    AddChild(Result, ParseExpr);
  Expect('}');
end;

{ The arguments of a call in parentheses, "(" the current token, added to
  Node }
procedure TParser.ParseArguments(Node: Integer);
begin
  Expect('(');
  if not IsSymbol(')') then
  begin
    AddChild(Node, ParseArgument);
    while IsSymbol(',') do
    begin
      Next;
      AddChild(Node, ParseArgument);
    end;
  end;
  Expect(')');
end;

{ The arguments of a static call, as ParseArguments; in XPath 4.0 (section
  4.6.1.1) keyword arguments may follow the positional ones, EQName ":="
  and the argument: their names go to Keywords, in the order of the last
  children of Node. }
procedure TParser.ParseStaticArguments(Node: Integer; out Keywords: TKeywords);
var
  N: Integer;
begin
  Keywords := nil;
  Expect('(');
  if not IsSymbol(')') then
    while True do
    begin
      N := Integer(Length(Keywords));
      if (FContext.Profile = xppXPath40) and (FToken.Kind = tkName) and NextIsSymbol(':=') and
        not NameHasWildcard(FToken.Text) then
      begin
        SetLength(Keywords, N + 1);
        Keywords[N].Position := FToken.Position;
        ResolveName(FToken.Text, FToken.Position, ndNone, Keywords[N].Uri, Keywords[N].Local);
        Next;
        Expect(':=');
      end
      else if N > 0 then
        Error('a keyword argument was expected (a positional argument cannot follow one)', FToken.Position);
      AddChild(Node, ParseArgument);
      if not IsSymbol(',') then
        Break;
      Next;
    end;
  Expect(')');
end;

{ An argument: an expression, or (Saxon profile) the placeholder "?" of a
  partial application, a "?" followed by "," or ")" (any other "?" is
  the unary lookup of XPath 3.1) }
function TParser.ParseArgument: Integer;
begin
  if IsSymbol('?') and (FContext.Profile <> xppXPath20) and (NextIsSymbol(',') or NextIsSymbol(')')) then
  begin
    Result := NewNode(xakPlaceholder, FToken.Position);
    Next;
  end
  else
    Result := ParseExprSingle;
end;

{ Node (a call with its arguments) becomes a partial application if an
  argument is a placeholder: the kind xakPartialApply, Arity the number
  of placeholders, which are numbered. }
function TParser.PartialApply(Node: Integer): Boolean;
var
  I, Count: Integer;
begin
  Count := 0;
  for I := 0 to Integer(High(FNodes[Node].Children)) do
    if FNodes[FNodes[Node].Children[I]].Kind = xakPlaceholder then
    begin
      FNodes[FNodes[Node].Children[I]].Op := Count;
      Inc(Count);
    end;
  Result := Count > 0;
  if Result then
  begin
    FNodes[Node].Kind := xakPartialApply;
    FNodes[Node].Arity := Count;
  end;
end;

{ Whether every argument of the static call Node is a placeholder, in the
  order of the parameters }
function TParser.AllOpen(Node: Integer): Boolean;
var
  I: Integer;
begin
  Result := True;
  for I := 0 to Integer(High(FNodes[Node].Children)) do
    if (FNodes[FNodes[Node].Children[I]].Kind <> xakPlaceholder) or
      (FNodes[FNodes[Node].Children[I]].Op <> I) then
      Result := False;
end;

{ The expression Text of the table (the default of a parameter) as a part
  of the expression being parsed, in place of an argument: its focus is
  that of the call (XPath 4.0 section 4.6.1.2), its names are resolved
  with the predeclared prefixes. Position: that of the call. }
function TParser.ParseDefault(const Text: string; Position: Integer): Integer;
var
  Source: TLandrixXmlUtf8;
  Pos, First, I: Integer;
  Token: TToken;
  Context: TLandrixXmlXPathStaticContext;
begin
  Source := FSource;
  Pos := FPos;
  Token := FToken;
  Context := FContext;
  First := FCount;
  FContext := TLandrixXmlXPathStaticContext.Create;
  try
    FContext.Profile := xppXPath40;
    FSource := LandrixXmlStringToUtf8(Text);
    FPos := 1;
    Next;
    Result := ParseExprSingle;
  finally
    FContext.Free;
    FContext := Context;
    FToken := Token;
    FPos := Pos;
    FSource := Source;
  end;
  for I := First to FCount - 1 do
    FNodes[I].Position := Position;
end;

{ The built-in function Uri:Local of Profile }
function FindBuiltin(const Uri, Local: TLandrixXmlUtf8; Profile: TLandrixXmlXPathProfile;
  out Id: TLandrixXmlXPathFunctionId): Boolean;
var
  F: TLandrixXmlXPathFunctionId;
begin
  Result := False;
  Id := Low(TLandrixXmlXPathFunctionId);
  for F := Low(TLandrixXmlXPathFunctionId) to LastFunction(Profile) do
    if (LandrixXmlStringToUtf8(Functions[F].Name) = Local) and (Uri = FunctionUri(F)) and
      InProfile(F, Profile) then
    begin
      Id := F;
      Result := True;
      Exit;
    end;
end;

{ XPath 4.0, section 4.6.1.2: the arguments of the static call Node (Kind
  xakFunction or xakPartialApply) of the function Uri:Local, the last of
  them given by Keywords, in the order of the parameters of a built-in
  function, with the default expression in place of each argument left out
  up to the form of the function that is implemented. Returns the arity
  of the call: that form, or the number of arguments as written if they
  are left as they are (a user function without keywords; no such function
  or form, which the caller reports; placeholders for all the parameters
  given). }
function TParser.CompleteArguments(Node: Integer; const Uri, Local: TLandrixXmlUtf8;
  const Keywords: TKeywords): Integer;
var
  Id: TLandrixXmlXPathFunctionId;
  Places, Children: array of Integer;
  I, J, K, Count, Index, Positional, Row, First, Required, Position, User: Integer;
  Name: string;
begin
  Count := Integer(Length(FNodes[Node].Children));
  Result := Count;
  User := FContext.FindDeclaration(Uri, Local, Count);
  if User >= 0 then
  begin
    if Keywords = nil then
      Exit;
    if FContext.FFunctions[User].Params <> nil then
    begin
      Result := DeclaredArguments(Node, User, Keywords);
      Exit;
    end;
    { else the host's own form of a built-in function: its parameters }
    if not FindBuiltin(Uri, Local, xppXPath40, Id) then
      ErrorCode('XPST0017', 'no keyword arguments here: the parameters of ' + LandrixXmlUtf8ToString(Local) + '#' +
        IntToStr(Count) + ' have no names', Keywords[0].Position);
  end
  else if FContext.HidesFunction(Uri, Local, Count) or not FindBuiltin(Uri, Local, xppXPath40, Id) then
    Exit;
  if (Keywords = nil) and (FindRow(Id, Count, xppXPath40) >= 0) then
    Exit;
  Position := FNodes[Node].Position;
  Name := LandrixXmlXPathFunctionName(Id) + '()';
  { fn:concat: "it cannot use keywords" }
  if (Keywords <> nil) and Signatures40[Ord(Id)].Variadic then
    ErrorCode('XPST0017', Name + ' takes no keyword arguments', Keywords[0].Position);
  Positional := Count - Integer(Length(Keywords));
  First := Signatures40[Ord(Id)].FirstParam;
  Required := Signatures40[Ord(Id)].Required;
  { the argument of each parameter, -1: none }
  Places := nil;
  K := Signatures40[Ord(Id)].Count;
  if K < Positional then
    K := Positional;
  SetLength(Places, K);
  for I := 0 to K - 1 do
    if I < Positional then
      Places[I] := FNodes[Node].Children[I]
    else
      Places[I] := -1;
  K := Positional;
  for J := 0 to Integer(Length(Keywords)) - 1 do
  begin
    Index := -1;
    if Keywords[J].Uri = '' then
      for I := 0 to Signatures40[Ord(Id)].Count - 1 do
        if LandrixXmlStringToUtf8(Signature40Params[First + I].Name) = Keywords[J].Local then
          Index := I;
    if Index < 0 then
      ErrorCode('XPST0017', Name + ' has no parameter "' + LandrixXmlUtf8ToString(Keywords[J].Local) + '"',
        Keywords[J].Position);
    if Places[Index] >= 0 then
      ErrorCode('XPST0017', 'the parameter "' + LandrixXmlUtf8ToString(Keywords[J].Local) + '" of ' + Name +
        ' is given twice', Keywords[J].Position);
    Places[Index] := FNodes[Node].Children[Positional + J];
    if K <= Index then
      K := Index + 1;
  end;
  if Keywords <> nil then
    for I := 0 to Required - 1 do
      if Places[I] < 0 then
        ErrorCode('XPST0017', 'the parameter "' + Signature40Params[First + I].Name + '" of ' + Name +
          ' is required', Position);
  { K parameters up to the last one given }
  Row := FindForm(Id, K, xppXPath40);
  if Row >= 0 then
    for I := 0 to K - 1 do
      if (Row >= 0) and (Places[I] < 0) and not DefaultWorks(Id, Row, I) then
        Row := -1;
  if Row < 0 then
  begin
    if Keywords <> nil then
      ErrorCode('XPST0017', 'no form of ' + Name + ' takes these arguments', Position);
    Exit;
  end;
  Children := nil;
  SetLength(Children, K);
  for I := 0 to K - 1 do
    if Places[I] >= 0 then
      Children[I] := Places[I]
    else
      Children[I] := ParseDefault(Signature40Params[Param40(Id, I)].Default, Position);
  FNodes[Node].Children := nil;
  for I := 0 to K - 1 do
    AddChild(Node, Children[I]);
  Result := K;
  if (FNodes[Node].Kind = xakPartialApply) and (K = Count) and AllOpen(Node) then
    Exit;
  if FContext.FindFunction(Uri, Local, K) >= 0 then
    Exit;
  for I := K to Signatures[Row].Arity - 1 do
    AddChild(Node, ParseDefault(Signature40Params[Param40(Id, I)].Default, Position));
  Result := Integer(Length(FNodes[Node].Children));
end;

{ CompleteArguments for the declared function User whose parameters are
  known: returns the number of arguments up to the last one given (the
  function has a form of that arity), a call of the function of the
  default in place of each one left out before it }
function TParser.DeclaredArguments(Node, User: Integer; const Keywords: TKeywords): Integer;
var
  Places: array of Integer;
  Params: TLandrixXmlXPathUserParams;
  I, J, Index, Positional, Position: Integer;
  Name: string;
begin
  Position := FNodes[Node].Position;
  Name := LandrixXmlUtf8ToString(FContext.FFunctions[User].LocalName) + '()';
  Params := FContext.FFunctions[User].Params;
  Positional := Integer(Length(FNodes[Node].Children)) - Integer(Length(Keywords));
  Places := nil;
  SetLength(Places, Length(Params));
  for I := 0 to Integer(Length(Places)) - 1 do
    if I < Positional then
      Places[I] := FNodes[Node].Children[I]
    else
      Places[I] := -1;
  Result := Positional;
  for J := 0 to Integer(Length(Keywords)) - 1 do
  begin
    Index := -1;
    for I := 0 to Integer(Length(Params)) - 1 do
      if (Params[I].LocalName = Keywords[J].Local) and (Params[I].NamespaceUri = Keywords[J].Uri) then
        Index := I;
    if Index < 0 then
      ErrorCode('XPST0017', Name + ' has no parameter "' + LandrixXmlUtf8ToString(Keywords[J].Local) + '"',
        Keywords[J].Position);
    if Places[Index] >= 0 then
      ErrorCode('XPST0017', 'the parameter "' + LandrixXmlUtf8ToString(Keywords[J].Local) + '" of ' + Name +
        ' is given twice', Keywords[J].Position);
    Places[Index] := FNodes[Node].Children[Positional + J];
    if Result <= Index then
      Result := Index + 1;
  end;
  for I := 0 to Integer(Length(Params)) - 1 do
    if (Places[I] < 0) and (Params[I].DefaultFunction < 0) then
      ErrorCode('XPST0017', 'the parameter "' + LandrixXmlUtf8ToString(Params[I].LocalName) + '" of ' + Name +
        ' is required', Position);
  FNodes[Node].Children := nil;
  for I := 0 to Result - 1 do
  begin
    if Places[I] < 0 then
    begin
      Places[I] := NewNode(xakFunction, Position);
      FNodes[Places[I]].Op := -1 - Params[I].DefaultFunction;
      FNodes[Places[I]].FunctionFlags := FContext.FFunctions[Params[I].DefaultFunction].Flags;
    end;
    AddChild(Node, Places[I]);
  end;
end;

{ XPath 4.0: a function name without a prefix (Uri: the namespace of the
  built-in functions) is first that of a function in no namespace, if
  one is declared that takes Count arguments }
procedure TParser.ResolveUnprefixed(const Name, Local: TLandrixXmlUtf8; Count: Integer; var Uri: TLandrixXmlUtf8);
begin
  if (FContext.Profile = xppXPath40) and (Name = Local) and (Uri <> '') and
    (FContext.FindDeclaration('', Local, Count) >= 0) then
    Uri := '';
end;

{ Whether the literal Node is of the type Text of a parameter, so that
  there is nothing to convert }
function LiteralFits(const Node: TLandrixXmlXPathAstNode; const Text: string): Boolean;

  function StartsWith(const S: string): Boolean;
  begin
    Result := Copy(Text, 1, Length(S)) = S;
  end;

begin
  case Node.Kind of
    xakString: Result := StartsWith('xs:string') or StartsWith('(xs:string |') or StartsWith('xs:anyAtomicType');
    xakInteger: Result := StartsWith('xs:integer') or StartsWith('xs:numeric') or StartsWith('xs:anyAtomicType');
  else
    Result := False;
  end;
end;

{ The arguments of Node, the call of a built-in function in XPath 4.0
  (kind xakFunction): each one whose parameter has a type in
  Signature40Params is converted to it by a node of its own, with the
  default expression for the empty sequence where the function (that of
  XPath 3.1) does not take it. }
procedure TParser.CoerceArguments(Node: Integer);
var
  I, P, N: Integer;
  Id: TLandrixXmlXPathFunctionId;
  Context: TLandrixXmlXPathStaticContext;
begin
  Id := TLandrixXmlXPathFunctionId(FNodes[Node].Op);
  for I := 0 to Integer(High(FNodes[Node].Children)) do
  begin
    P := Param40(Id, I);
    if (P < 0) or (Signature40Params[P].SequenceType = '') or
      LiteralFits(FNodes[FNodes[Node].Children[I]], Signature40Params[P].SequenceType) then
      Continue;
    Context := TLandrixXmlXPathStaticContext.Create;
    try
      Context.Profile := xppXPath40;
      N := CoerceNode(FNodes[Node].Children[I], LandrixXmlXPathParseSequenceType(
        LandrixXmlStringToUtf8(Signature40Params[P].SequenceType), Context),
        LandrixXmlStringToUtf8(LandrixXmlXPathFunctionName(Id) + '()'));
    finally
      Context.Free;
    end;
    FNodes[N].Op := 1;
    FNodes[Node].Children[I] := N;
    if Signature40Params[P].Empty <> '' then
      AddChild(N, ParseDefault(Signature40Params[P].Empty, FNodes[N].Position));
  end;
end;

{ The names XPath 3.1 reserves (appendix A.3): unprefixed, they name no
  function; in XPath 4.0 (appendix A.4) some more, but not
  empty-sequence. }
function IsReservedFunctionName(const Name: TLandrixXmlUtf8; Profile: TLandrixXmlXPathProfile): Boolean;
begin
  Result := (Name = 'attribute') or (Name = 'comment') or (Name = 'document-node') or (Name = 'element') or
    (Name = 'empty-sequence') and (Profile <> xppXPath40) or (Name = 'function') or (Name = 'if') or (Name = 'item') or (Name = 'map') or
    (Name = 'namespace-node') or (Name = 'node') or (Name = 'processing-instruction') or
    (Name = 'schema-attribute') or (Name = 'schema-element') or (Name = 'switch') or (Name = 'text') or
    (Name = 'typeswitch') or (Name = 'array') or
    (Profile = xppXPath40) and ((Name = 'enum') or (Name = 'fn') or (Name = 'jnode') or (Name = 'record') or
    (Name = 'type') or (Name = 'xnode'));
end;

{ Node is the call of a function that is not known: XPST0017, or with
  UnknownCallCode of the static context the call
  fn:error(fn:QName(NAMESPACE, CODE), MESSAGE) in its place }
procedure TParser.UnknownCall(Node: Integer; const What: TLandrixXmlUtf8; Position: Integer);
var
  Code, Arg: Integer;
begin
  if FContext.UnknownCallCode = '' then
    ErrorCode('XPST0017', LandrixXmlUtf8ToString(What), Position);
  FNodes[Node].Children := nil;
  FNodes[Node].Op := Ord(xfnError);
  Code := NewNode(xakFunction, Position);
  FNodes[Code].Op := Ord(xfnQName);
  Arg := NewNode(xakString, Position);
  FNodes[Arg].Text := LandrixXmlXPathErrorNamespace;
  AddChild(Code, Arg);
  Arg := NewNode(xakString, Position);
  FNodes[Arg].Text := 'err:' + FContext.UnknownCallCode;
  AddChild(Code, Arg);
  AddChild(Node, Code);
  Arg := NewNode(xakString, Position);
  FNodes[Arg].Text := What;
  AddChild(Node, Arg);
end;

{ The call of fn:generate whose items Node is made of: Node itself or what
  lookups are applied to; -1 if there is none }
function TParser.GenerateBelow(Node: Integer): Integer;
begin
  while FNodes[Node].Kind = xakLookup do
    Node := FNodes[Node].Children[0];
  Result := -1;
  if (FNodes[Node].Kind = xakFunction) and (FNodes[Node].Op = Ord(xfnGenerate)) then
    Result := Node;
end;

{ Node in an xakDemand: the items up to the position Last of what the call
  Generate gives are enough for the Count items of its value }
function TParser.DemandNode(Node, Generate: Integer; const Last, Count: Int64): Integer;
begin
  Result := Node;
  if (Generate < 0) or (Last > MaxInt) then
    Exit;
  Result := NewNode(xakDemand, FNodes[Node].Position);
  AddChild(Result, Node);
  FNodes[Result].Slot := Generate;
  { none at all: the first item is made nevertheless }
  FNodes[Result].Op := 1;
  if (Last < 1) or (Count < 1) then
    Exit;
  FNodes[Result].Op := Integer(Last);
  FNodes[Result].Arity := Integer(Count);
end;

{ The sequence of fn:generate may have no end (F&O 4.0: a processor is
  expected to stop at least in simple cases). These are the filters [N]
  and [M to N] with integer literals, fn:head, fn:subsequence and fn:slice
  with literals, fn:take-while and fn:starts-with-subsequence: Node, just
  made, or an xakDemand in its place; for the last two functions the Slot
  of Node is the call of fn:generate. }
function TParser.NoteDemand(Node: Integer): Integer;

  { an integer literal, also one converted to the type of a parameter }
  function Literal(N: Integer; out V: Int64): Boolean;
  var
    Negative: Boolean;
  begin
    V := 0;
    if FNodes[N].Kind = xakCoerce then
      N := FNodes[N].Children[0];
    Negative := FNodes[N].Kind = xakNegate;
    if Negative then
      N := FNodes[N].Children[0];
    Result := (FNodes[N].Kind = xakInteger) and LandrixXmlDecimalTryToInt64(FNodes[N].Decimal, V) and
      (V > -MaxInt) and (V < MaxInt);
    if Negative then
      V := -V;
  end;

  { the same for fn:slice, whose value for the empty sequence is 0 }
  function Bound(N: Integer; out V: Int64): Boolean;
  begin
    Result := Literal(N, V) or (FNodes[N].Kind = xakEmpty) or
      (FNodes[N].Kind = xakCoerce) and (FNodes[FNodes[N].Children[0]].Kind = xakEmpty);
  end;

var
  P: Integer;
  First, Last, Step, Count: Int64;
begin
  Result := Node;
  if FNodes[Node].Kind = xakFilter then
  begin
    if Length(FNodes[Node].Predicates) <> 1 then
      Exit;
    P := FNodes[Node].Predicates[0];
    if Literal(P, Last) then
      Result := DemandNode(Node, GenerateBelow(FNodes[Node].Children[0]), Last, 1)
    else if (FNodes[P].Kind = xakRange) and Literal(FNodes[P].Children[0], First) and
      Literal(FNodes[P].Children[1], Last) then
    begin
      { no item has a position below 1 }
      if First < 1 then
        First := 1;
      Result := DemandNode(Node, GenerateBelow(FNodes[Node].Children[0]), Last, Last - First + 1);
    end;
    Exit;
  end;
  if (FNodes[Node].Op = Ord(xfnTakeWhile)) or (FNodes[Node].Op = Ord(xfnStartsWithSubsequence)) then
    FNodes[Node].Slot := GenerateBelow(FNodes[Node].Children[0])
  else if FNodes[Node].Op = Ord(xfnHead) then
    Result := DemandNode(Node, GenerateBelow(FNodes[Node].Children[0]), 1, 1)
  else if (FNodes[Node].Op = Ord(xfnSubsequence)) and (Length(FNodes[Node].Children) = 3) and
    Literal(FNodes[Node].Children[1], First) and Literal(FNodes[Node].Children[2], Last) then
  begin
    Last := First + Last - 1;
    if First < 1 then
      First := 1;
    Result := DemandNode(Node, GenerateBelow(FNodes[Node].Children[0]), Last, Last - First + 1);
  end
  else if (FNodes[Node].Op = Ord(xfnSlice)) and (Length(FNodes[Node].Children) = 4) and
    Bound(FNodes[Node].Children[1], First) and Bound(FNodes[Node].Children[2], Last) and
    Bound(FNodes[Node].Children[3], Step) then
  begin
    { 0 is the default: the first item for the lower end, and for the
      upper one the last item, which needs them all }
    if (First = 0) and (Step >= 0) then
      First := 1;
    if (Last = 0) and (Step < 0) then
      Last := 1;
    if (First < 1) or (Last < 1) then
      Exit;
    if (Step = 0) and (First > Last) then
      Step := -1
    else if Step = 0 then
      Step := 1;
    Count := 0;
    if (First = Last) or ((First < Last) = (Step > 0)) then
      Count := (Last - First) div Step + 1;
    { the last item needed: that of the last step, or the first one of a
      slice backwards }
    Last := First;
    if (Count > 0) and (Step > 0) then
      Last := First + (Count - 1) * Step;
    Result := DemandNode(Node, GenerateBelow(FNodes[Node].Children[0]), Last, Count);
  end;
end;

{ A static call: FirstArg (if not -1) is the left operand of "=>", the
  first argument. With a placeholder: a partial application of a
  reference to the function of the arity of the call. }
function TParser.ParseFunctionCall(const AName: TLandrixXmlUtf8; Position: Integer; FirstArg: Integer): Integer;
var
  Name, Uri, Local: TLandrixXmlUtf8;
  Id: TLandrixXmlXPathFunctionId;
  Found: Boolean;
  Args, User, I, Ref, Row: Integer;
  Children: array of Integer;
  Keywords: TKeywords;
  Partial: Boolean;
begin
  { AName may be the current token's text, which Next replaces; the
    local variable keeps its own reference }
  Name := AName;
  { XPath 3.1 reserves more names (as Saxon, XPST0003 for map(1) too) }
  if (Name = 'if') or (Name = 'typeswitch') or (Name = 'item') or
    (Name = 'empty-sequence') and (FContext.Profile = xppXPath20) or
    (FContext.Profile <> xppXPath20) and IsReservedFunctionName(Name, FContext.Profile) then
    Error('unexpected "' + LandrixXmlUtf8ToString(Name) + '("', Position);
  ResolveName(Name, Position, ndFunction, Uri, Local);
  Result := NewNode(xakFunction, Position);
  if FirstArg >= 0 then
    AddChild(Result, FirstArg);
  Next;
  ParseStaticArguments(Result, Keywords);
  Args := Integer(Length(FNodes[Result].Children));
  Partial := PartialApply(Result);
  if FContext.Profile = xppXPath40 then
  begin
    ResolveUnprefixed(Name, Local, Args, Uri);
    Args := CompleteArguments(Result, Uri, Local, Keywords);
  end;
  { XPath 4.0 (section 4.6.4): with a placeholder for every parameter, in
    their order, it is the reference to the function, which has a name;
    in place of the nodes made since Result (the placeholders) }
  if Partial and (FContext.Profile = xppXPath40) and AllOpen(Result) then
  begin
    FCount := Result;
    Result := FunctionRefNode(Name, Uri, Local, Args, Position);
    Exit;
  end;
  if Partial then
  begin
    { the reference first, then the arguments }
    Ref := FunctionRefNode(Name, Uri, Local, Args, Position);
    Children := nil;
    SetLength(Children, Args);
    for I := 0 to Args - 1 do
      Children[I] := FNodes[Result].Children[I];
    FNodes[Result].Children := nil;
    AddChild(Result, Ref);
    for I := 0 to Integer(High(Children)) do
      AddChild(Result, Children[I]);
    Exit;
  end;
  { a user function first, then the built-ins }
  User := FContext.FindFunction(Uri, Local, Args);
  if User >= 0 then
  begin
    FNodes[Result].Op := -1 - User;
    FNodes[Result].FunctionFlags := FContext.FFunctions[User].Flags;
    Exit;
  end;
  if FContext.HidesFunction(Uri, Local, Args) then
  begin
    UnknownCall(Result, 'unknown function ' + Name + '#' + LandrixXmlStringToUtf8(IntToStr(Args)), Position);
    Exit;
  end;
  Found := False;
  for Id := Low(TLandrixXmlXPathFunctionId) to LastFunction(FContext.Profile) do
    if (LandrixXmlStringToUtf8(Functions[Id].Name) = Local) and InProfile(Id, FContext.Profile) and
      (Uri = FunctionUri(Id)) then
    begin
      Found := True;
      Row := FindRow(Id, Args, FContext.Profile);
      if Row < 0 then
      begin
        UnknownCall(Result, 'wrong number of arguments for ' + LandrixXmlStringToUtf8(LandrixXmlXPathFunctionName(Id)) +
          '()', Position);
        Exit;
      end;
      FNodes[Result].Op := Ord(Id);
      { a nondeterministic form (a new node at every call): the evaluator
        keeps no value of the call (a reference to it is no call) }
      if xfpNondeterministic in Signatures[Row].Properties then
        FNodes[Result].FunctionFlags := [xffVolatile];
      if FContext.Profile = xppXPath40 then
        CoerceArguments(Result);
      if Functions[Id].Xs then
        FNodes[Result].AtomicType := LandrixXmlXPathAtomicTypeByName(Local);
      if Id = xfnFunctionLookup then
        FUsesLookup := True;
      if FContext.Profile = xppXPath40 then
        Result := NoteDemand(Result);
      Break;
    end;
  if not Found then
    UnknownCall(Result, 'unknown function ' + Name + '#' + LandrixXmlStringToUtf8(IntToStr(Args)), Position);
end;

const
  { the context-dependent built-ins (F&O 3.1 section 1.7.4) whose value
    depends on the static context only, as this library has it }
  StaticContextFunctions = [xfnXsQName, xfnDefaultCollation, xfnStaticBaseUri, xfnCompare, xfnContains,
    xfnContainsToken, xfnStartsWith, xfnEndsWith, xfnSubstringBefore, xfnSubstringAfter, xfnResolveUri,
    xfnFormatNumber, xfnFormatInteger, xfnFormatDate, xfnFormatTime, xfnFormatDateTime, xfnParseXml,
    xfnParseXmlFragment, xfnJsonToXml,
    { constants here: the default language, no environment variables,
      the default collation of the expression }
    xfnDefaultLanguage, xfnEnvironmentVariable, xfnAvailableEnvironmentVariables, xfnCollationKey];

{ StaticContextFunctions for those that XPath 4.0 adds: their ordinals are
  beyond the range of a set }
function StaticContextFunction40(Id: TLandrixXmlXPathFunctionId): Boolean;
begin
  case Id of
    xfnSubstringBeforeLast, xfnSubstringAfterLast, xfnCollation, xfnCollationAvailable, xfnParseQName,
    xfnSchemaType, xfnCsvToXml, xfnElementFromMap, xfnUpdate: Result := True;
  else
    Result := False;
  end;
end;

{ The reference to the built-in function Uri:Local#Arity of Profile:
  Op, AtomicType, Text (the prefix function-name gives it) and
  FunctionFlags of Node; False if there is none }
function ResolveBuiltinRef(const Uri, Local: TLandrixXmlUtf8; Arity: Integer; Profile: TLandrixXmlXPathProfile;
  var Node: TLandrixXmlXPathAstNode): Boolean;
var
  Id: TLandrixXmlXPathFunctionId;
  Found: Boolean;
  Row: Integer;
begin
  Found := False;
  for Id := Low(TLandrixXmlXPathFunctionId) to LastFunction(Profile) do
    if (LandrixXmlStringToUtf8(Functions[Id].Name) = Local) and InProfile(Id, Profile) and
      (Uri = FunctionUri(Id)) then
    begin
      Row := FindForm(Id, Arity, Profile);
      if Row < 0 then
        Break;
      Found := True;
      Node.Op := Ord(Id);
      if Functions[Id].Xs then
        Node.AtomicType := LandrixXmlXPathAtomicTypeByName(Local);
      Node.Text := LandrixXmlStringToUtf8(FunctionPrefix(Id));
      if Node.Text = '' then
        Node.Text := 'fn';
      { the focus is taken when the reference is evaluated; one that
        depends on the rest of the dynamic context (the time, the
        implicit time zone in comparisons, the documents) takes that and
        is marked xffVolatile; one that depends on the static context
        only (namespaces, the default collation, the base URI, the
        decimal formats) is valid everywhere, and so is current#0, whose
        call always fails (XTDE1360) }
      if (xfpFocusDependent in Signatures[Row].Properties) or DefaultsTakeFocus(Id, Row, Arity) then
        Node.FunctionFlags := [xffFocus]
      else if (xfpContextDependent in Signatures[Row].Properties) and not (Id in StaticContextFunctions) and
        (Id <> xfnCurrent) and not StaticContextFunction40(Id) then
        Node.FunctionFlags := [xffVolatile];
      Break;
    end;
  Result := Found;
end;

{ The slot of the variable Key as the expression at inline function level
  Level sees it, among the variables in scope below Top: a variable of the
  function itself (a parameter, for, let), a variable it captures (added
  to it, and to the functions around it, on first use), or at level 0 a
  variable of the static context, which LateVariable stays at every
  level. -1 if there is none. }
function TParser.ResolveVariable(const Key, Uri, Local: TLandrixXmlUtf8; Level, Top, Position: Integer): Integer;
var
  I, Low, Source, Capture, N: Integer;
begin
  Low := 0;
  if Level > 0 then
    Low := FScopes[Level - 1].LocalStart;
  for I := Top - 1 downto Low do
    if FLocalNames[I] = Key then
    begin
      Result := FLocalSlots[I];
      Exit;
    end;
  if Level = 0 then
  begin
    Result := FContext.FindVariable(Uri, Local);
    Exit;
  end;
  for I := 0 to Integer(Length(FScopes[Level - 1].CaptureKeys)) - 1 do
    if FScopes[Level - 1].CaptureKeys[I] = Key then
    begin
      Result := FScopes[Level - 1].CaptureSlots[I];
      Exit;
    end;
  { the variable as the expression around the function sees it where the
    function begins }
  Source := ResolveVariable(Key, Uri, Local, Level - 1, FScopes[Level - 1].LocalStart, Position);
  { none, or one that is read when the function is called (its slot is
    below those of the expression) }
  if (Source < 0) or (Source = FContext.LateVariable) then
  begin
    Result := Source;
    Exit;
  end;
  Result := FSlotCount;
  Inc(FSlotCount);
  Capture := NewNode(xakVariable, Position);
  FNodes[Capture].Slot := Source;
  N := FScopes[Level - 1].Node;
  AddChild(N, Capture);
  SetLength(FNodes[N].Slots, Length(FNodes[N].Slots) + 1);
  FNodes[N].Slots[High(FNodes[N].Slots)] := Result;
  I := Integer(Length(FScopes[Level - 1].CaptureKeys));
  SetLength(FScopes[Level - 1].CaptureKeys, I + 1);
  SetLength(FScopes[Level - 1].CaptureSlots, I + 1);
  FScopes[Level - 1].CaptureKeys[I] := Key;
  FScopes[Level - 1].CaptureSlots[I] := Result;
end;

{ An inline function (XPath 3.0, Saxon profile): function($a as T, ...)
  as R and the body in braces, the types optional, the body may be empty
  (XPath 3.1). Its
  parameters, the variables it captures and its own variables (for, let,
  those of inline functions in it) take the slots from Op to Slot - 1;
  a call gives them a block of locals of their own. }
function TParser.ParseInlineFunction: Integer;
var
  Uri, Local, Key: TLandrixXmlUtf8;
  SavedLocals, Slot, I, Body, Level, Pipe: Integer;
  T: TLandrixXmlXPathSequenceType;
  Focus: Boolean;
begin
  Result := NewNode(xakInlineFunction, FToken.Position);
  FNodes[Result].Op := FSlotCount;
  SavedLocals := FLocalCount;
  Next;
  { XPath 4.0: without parameters a focus function, whose one argument is
    the context value of the body }
  Focus := (FContext.Profile = xppXPath40) and IsSymbol('{');
  if not Focus then
    Expect('(');
  if FScopeCount = Length(FScopes) then
    SetLength(FScopes, 2 * FScopeCount + 4);
  FScopes[FScopeCount].Node := Result;
  FScopes[FScopeCount].LocalStart := FLocalCount;
  FScopes[FScopeCount].CaptureKeys := nil;
  FScopes[FScopeCount].CaptureSlots := nil;
  Inc(FScopeCount);
  Level := FScopeCount;
  if Focus then
  begin
    AddLocal(Result, #0);
    SetLength(FNodes[Result].ParamTypes, 1);
    InitSequenceType(T);
    T.Occurrence := xocMany;
    T.Declared := False;
    FNodes[Result].ParamTypes[0] := T;
  end
  else if not IsSymbol(')') then
    repeat
      if FToken.Kind <> tkVariable then
        Error('a parameter was expected', FToken.Position);
      ResolveName(FToken.Text, FToken.Position, ndNone, Uri, Local);
      Key := Uri + #0 + Local;
      for I := SavedLocals to FLocalCount - 1 do
        if FLocalNames[I] = Key then
          ErrorCode('XQST0039', 'the parameter $' + LandrixXmlUtf8ToString(FToken.Text) + ' is declared twice',
            FToken.Position);
      Next;
      if IsName('as') then
      begin
        Next;
        T := ParseSequenceType;
      end
      else
      begin
        InitSequenceType(T);
        T.Occurrence := xocMany;
        T.Declared := False;
      end;
      Slot := FSlotCount;
      Inc(FSlotCount);
      I := Integer(Length(FNodes[Result].Slots));
      SetLength(FNodes[Result].Slots, I + 1);
      FNodes[Result].Slots[I] := Slot;
      SetLength(FNodes[Result].ParamTypes, I + 1);
      FNodes[Result].ParamTypes[I] := T;
      if FLocalCount = Length(FLocalNames) then
      begin
        SetLength(FLocalNames, 2 * FLocalCount + 4);
        SetLength(FLocalSlots, 2 * FLocalCount + 4);
      end;
      FLocalNames[FLocalCount] := Key;
      FLocalSlots[FLocalCount] := Slot;
      Inc(FLocalCount);
      if not IsSymbol(',') then
        Break;
      Next;
    until False;
  if not Focus then
    Expect(')');
  FNodes[Result].Arity := Integer(Length(FNodes[Result].Slots));
  if IsName('as') then
  begin
    Next;
    T := ParseSequenceType;
  end
  else
  begin
    InitSequenceType(T);
    T.Occurrence := xocMany;
    T.Declared := False;
  end;
  FNodes[Result].SequenceType := T;
  if not IsSymbol('{') then
    Error('"{" was expected', FToken.Position);
  Next;
  if IsSymbol('}') then
    Body := NewNode(xakEmpty, FToken.Position)
  else
    Body := ParseExpr;
  if not IsSymbol('}') then
    Error('"}" was expected', FToken.Position);
  Next;
  if Focus then
  begin
    I := NewNode(xakVariable, FNodes[Body].Position);
    FNodes[I].Slot := FNodes[Result].Slots[0];
    Pipe := NewNode(xakPipeline, FNodes[Body].Position);
    AddChild(Pipe, I);
    AddChild(Pipe, Body);
    Body := Pipe;
  end;
  { the captured variables were added as children while the body was
    parsed: the body comes last }
  AddChild(Result, Body);
  FNodes[Result].Slot := FSlotCount;
  { a body that calls or refers to a user function depends on the
    evaluator's function list (also one with fn:function-lookup, which
    may find one); one that reads the implicit time zone (also the one-
    argument form of adjust-*-to-timezone) or the clock (also
    random-number-generator in every form: an empty seed is the clock,
    a seed without a time zone takes the implicit one) is
    bound to its evaluator too: another one may have another time zone
    or clock than the one the item was made in; so is one that reads
    LateVariable }
  for I := Result + 1 to FCount - 1 do
    if (FNodes[I].Kind = xakVariable) and (FNodes[I].Slot = FContext.LateVariable) or
      (FNodes[I].Kind in [xakFunction, xakFunctionRef]) and ((FNodes[I].Op < 0) or
      (FNodes[I].Op = Ord(xfnFunctionLookup)) or (FNodes[I].Op = Ord(xfnImplicitTimezone)) or
      (FNodes[I].Op = Ord(xfnCurrentDateTime)) or (FNodes[I].Op = Ord(xfnCurrentDate)) or
      (FNodes[I].Op = Ord(xfnCurrentTime)) or
      (FNodes[I].Op = Ord(xfnRandomNumberGenerator)) or
      (((FNodes[I].Op = Ord(xfnAdjustDateTimeToTimezone)) or (FNodes[I].Op = Ord(xfnAdjustDateToTimezone)) or
      (FNodes[I].Op = Ord(xfnAdjustTimeToTimezone))) and
      (((FNodes[I].Kind = xakFunction) and (Length(FNodes[I].Children) = 1)) or
      ((FNodes[I].Kind = xakFunctionRef) and (FNodes[I].Arity = 1))))) then
      FNodes[Result].FunctionFlags := [xffVolatile];
  { Level is this function's: the scopes inside it are closed }
  FScopeCount := Level - 1;
  FScopes[FScopeCount].CaptureKeys := nil;
  FScopes[FScopeCount].CaptureSlots := nil;
  FLocalCount := SavedLocals;
end;

{ A named function reference (XPath 3.0, Saxon profile): EQName "#"
  IntegerLiteral, a user function of the static context first, then the
  built-ins (XPST0017 if there is none of that name and arity; FOAR0002
  for an arity beyond the integers of 32 bits, as in Saxon). }
function TParser.ParseFunctionRef: Integer;
var
  Name, Uri, Local, Digits: TLandrixXmlUtf8;
  Big: Boolean;
  Position, Arity, I, D: Integer;
begin
  Name := FToken.Text;
  Position := FToken.Position;
  if NameHasWildcard(Name) then
    Error('a wildcard cannot be followed by "#"', Position);
  if IsReservedFunctionName(Name, FContext.Profile) then
    Error('unexpected "' + LandrixXmlUtf8ToString(Name) + '#"', Position);
  ResolveName(Name, Position, ndFunction, Uri, Local);
  Next;
  Expect('#');
  { digits only, not 0x or 0b (XPath 4.0) }
  if (FToken.Kind <> tkInteger) or (Copy(FSource, FToken.Position, 2) = '0x') or (Copy(FSource, FToken.Position, 2) = '0b') then
    Error('an integer literal was expected after "#"', FToken.Position);
  Digits := FToken.Text;
  Arity := 0;
  Big := False;
  for I := 1 to Length(Digits) do
  begin
    D := Ord(Digits[I]) - Ord('0');
    if Big or (Arity > (MaxInt - D) div 10) then
      Big := True
    else
      Arity := 10 * Arity + D;
  end;
  Next;
  if Big then
    ErrorCode('FOAR0002', 'the arity of ' + LandrixXmlUtf8ToString(Name) + '#' +
      LandrixXmlUtf8ToString(Digits) + ' is too large', Position);
  ResolveUnprefixed(Name, Local, Arity, Uri);
  Result := FunctionRefNode(Name, Uri, Local, Arity, Position);
end;

{ The node of a reference to the function Name (resolved to Uri and
  Local) of Arity: XPST0017 if there is none. }
function TParser.FunctionRefNode(const Name, Uri, Local: TLandrixXmlUtf8; Arity, Position: Integer): Integer;
var
  Prefix: TLandrixXmlUtf8;
  User, I: Integer;
begin
  { the prefix as written (none for an EQName or an unprefixed name) }
  Prefix := '';
  if (Length(Name) < 2) or (Name[1] <> 'Q') or (Name[2] <> '{') then
  begin
    for I := 1 to Length(Name) do
      if Name[I] = ':' then
      begin
        Prefix := Copy(Name, 1, I - 1);
        Break;
      end;
  end;
  Result := NewNode(xakFunctionRef, Position);
  FNodes[Result].NamespaceUri := Uri;
  FNodes[Result].LocalName := Local;
  FNodes[Result].Arity := Arity;
  User := FContext.FindFunction(Uri, Local, Arity);
  if User >= 0 then
  begin
    FNodes[Result].Op := -1 - User;
    FNodes[Result].FunctionFlags := FContext.FFunctions[User].Flags;
    FNodes[Result].Text := Prefix;
    Exit;
  end;
  if FContext.HidesFunction(Uri, Local, Arity) or
    not ResolveBuiltinRef(Uri, Local, Arity, FContext.Profile, FNodes[Result]) then
    ErrorCode('XPST0017', 'unknown function ' + LandrixXmlUtf8ToString(Name) + '#' + IntToStr(Arity), Position);
  if TLandrixXmlXPathFunctionId(FNodes[Result].Op) = xfnFunctionLookup then
    FUsesLookup := True;
end;

{ --- sequence types --------------------------------------------------- }

function LandrixXmlXPathParseSequenceType(const Text: TLandrixXmlUtf8;
  Context: TLandrixXmlXPathStaticContext): TLandrixXmlXPathSequenceType;
var
  P: TParser;
  Base: Integer;
begin
  Base := 0;
  P := TParser.Create(Text, Context);
  try
    P.FStackBase := PAnsiChar(@Base);
    P.Next;
    Result := P.ParseSequenceType;
    if P.FToken.Kind <> tkEnd then
      P.Error('unexpected "' + LandrixXmlUtf8ToString(P.FToken.Text) + '"', P.FToken.Position);
  finally
    P.Free;
  end;
end;

function LandrixXmlXPathSequenceTypeName(const T: TLandrixXmlXPathSequenceType): string;
var
  I, N: Integer;
  Part: TLandrixXmlXPathSequenceType;

  function Quoted(const S: TLandrixXmlUtf8): string;
  begin
    Result := '"' + StringReplace(LandrixXmlUtf8ToString(S), '"', '""', [rfReplaceAll]) + '"';
  end;

  function NameText: string;
  begin
    if T.LocalName = '' then
      Result := '*'
    else if T.NamespaceUri = '*' then
      Result := '*:' + LandrixXmlUtf8ToString(T.LocalName)
    else if (T.NamespaceUri = '') and (T.LocalName <> '*') then
      Result := LandrixXmlUtf8ToString(T.LocalName)
    else
      Result := 'Q{' + LandrixXmlUtf8ToString(T.NamespaceUri) + '}' + LandrixXmlUtf8ToString(T.LocalName);
  end;

  function NameAndType: string;
  begin
    Result := '';
    if T.ContentType <> '' then
    begin
      Result := NameText + ', xs:' + LandrixXmlUtf8ToString(T.ContentType);
      if T.Nilled then
        Result := Result + '?';
    end
    else if T.LocalName <> '' then
      Result := NameText;
  end;

begin
  case T.Kind of
    xtkEmpty:
      begin
        Result := 'empty-sequence()';
        Exit;
      end;
    xtkAtomic:
      if T.AtomicType = xikNone then
        Result := 'xs:NOTATION'
      else
        Result := LandrixXmlXPathAtomicTypeName(T.AtomicType);
    xtkNode:
      case T.KindTest of
        xktDocument:
          if T.ElementTest then
            Result := 'document-node(element(' + NameAndType + '))'
          else
            Result := 'document-node()';
        xktElement: Result := 'element(' + NameAndType + ')';
        xktAttribute: Result := 'attribute(' + NameAndType + ')';
        xktText: Result := 'text()';
        xktComment: Result := 'comment()';
        xktNamespace: Result := 'namespace-node()';
        xktXNode: Result := 'xnode()';
        xktProcessingInstruction:
          Result := 'processing-instruction(' + LandrixXmlUtf8ToString(T.LocalName) + ')';
      else
        Result := 'node()';
      end;
    xtkEnum:
      Result := 'enum(' + Quoted(T.LocalName) + ')';
    xtkJNode:
      begin
        Result := '*';
        if T.Parts = nil then
          Result := ''
        else
        begin
          Part := LandrixXmlXPathTypePart(T, 0);
          case Part.Kind of
            xtkEmpty: Result := '()';
            xtkEnum: Result := Quoted(Part.LocalName);
            xtkAtomic:
              if Part.AtomicType = xikBoolean then
                Result := LandrixXmlUtf8ToString(Part.LocalName) + '()'
              else if Part.AtomicType = xikQName then
                Result := '#Q{' + LandrixXmlUtf8ToString(Part.NamespaceUri) + '}' + LandrixXmlUtf8ToString(Part.LocalName)
              else
                Result := LandrixXmlUtf8ToString(Part.LocalName);
          else
            { any key }
          end;
          if LandrixXmlXPathTypePartCount(T) > 1 then
            Result := Result + ', ' + LandrixXmlXPathSequenceTypeName(LandrixXmlXPathTypePart(T, 1));
        end;
        Result := 'jnode(' + Result + ')';
      end;
    xtkRecord:
      if (T.Parts = nil) and (T.LocalName <> '') then
        Result := NameText
      else if T.Parts = nil then
        Result := 'record(*)'
      else
      begin
        Result := 'record(';
        for I := 0 to LandrixXmlXPathTypePartCount(T) div 2 - 1 do
        begin
          if I > 0 then
            Result := Result + ', ';
          Part := LandrixXmlXPathTypePart(T, 2 * I);
          if IsNCName(Part.LocalName) then
            Result := Result + LandrixXmlUtf8ToString(Part.LocalName)
          else
            Result := Result + Quoted(Part.LocalName);
          Part := LandrixXmlXPathTypePart(T, 2 * I + 1);
          { item()* is what a field without a type has }
          if (Part.Kind <> xtkAnyItem) or (Part.Occurrence <> xocMany) then
            Result := Result + ' as ' + LandrixXmlXPathSequenceTypeName(Part);
        end;
        Result := Result + ')';
      end;
    xtkChoice:
      begin
        Result := '(';
        N := LandrixXmlXPathTypePartCount(T);
        for I := 0 to N - 1 do
        begin
          if I > 0 then
            Result := Result + ' | ';
          Result := Result + LandrixXmlXPathSequenceTypeName(LandrixXmlXPathTypePart(T, I));
        end;
        Result := Result + ')';
      end;
    xtkFunction, xtkMap, xtkArray:
      begin
        case T.Kind of
          xtkFunction: Result := 'function(';
          xtkMap: Result := 'map(';
        else
          Result := 'array(';
        end;
        N := LandrixXmlXPathTypePartCount(T);
        if T.Parts = nil then
          Result := Result + '*)'
        else if T.Kind = xtkFunction then
        begin
          for I := 0 to N - 2 do
          begin
            if I > 0 then
              Result := Result + ', ';
            Result := Result + LandrixXmlXPathSequenceTypeName(LandrixXmlXPathTypePart(T, I));
          end;
          Result := Result + ') as ' + LandrixXmlXPathSequenceTypeName(LandrixXmlXPathTypePart(T, N - 1));
          { an occurrence indicator would belong to the result type }
          if T.Occurrence <> xocOne then
            Result := '(' + Result + ')';
        end
        else
        begin
          for I := 0 to N - 1 do
          begin
            if I > 0 then
              Result := Result + ', ';
            Result := Result + LandrixXmlXPathSequenceTypeName(LandrixXmlXPathTypePart(T, I));
          end;
          Result := Result + ')';
        end;
      end;
  else
    Result := 'item()';
  end;
  case T.Occurrence of
    xocOptional: Result := Result + '?';
    xocMany: Result := Result + '*';
    xocOneOrMore: Result := Result + '+';
  else
    { exactly one }
  end;
end;

{ --- TLandrixXmlXPathExpression ---------------------------------------- }

function LandrixXmlXPathNextSerial: Int64;
begin
  CounterLock.BeginWrite;
  try
    Inc(ExpressionCounter);
    Result := ExpressionCounter;
  finally
    CounterLock.EndWrite;
  end;
end;

procedure TLandrixXmlXPathCode.Compile(const Text: TLandrixXmlUtf8; Context: TLandrixXmlXPathStaticContext);
var
  P: TParser;
  Bad: Integer;
begin
  { a string literal would go into values and results as it is }
  if not LandrixXmlValidateUtf8(Text, Bad) then
    raise ELandrixXmlXPathError.CreateXPathAt(xecXPath, 'XPST0003', 'the expression is not UTF-8 (byte ' +
      IntToStr(Bad) + ')', 0, 0);
  FCollation := xclCodepoint;
  if (Context <> nil) and (Context.DefaultCollation <> '') and
    not LandrixXmlXPathCollationKnown(Context.DefaultCollation, Context.Profile, FCollation) then
    raise ELandrixXmlXPathError.CreateXPathAt(xecXPath, 'FOCH0002', 'the default collation ' +
      LandrixXmlUtf8ToString(Context.DefaultCollation) + ' is not supported', 0, 0);
  FText := Text;
  FSerial := LandrixXmlXPathNextSerial;
  P := TParser.Create(Text, Context);
  try
    FRoot := P.Parse;
    FNodes := Copy(P.FNodes, 0, P.FCount);
    FSlotCount := P.FSlotCount;
    FFirstLocalSlot := P.FContext.VariableCount;
    FProfile := P.FContext.Profile;
    FXPath10Compatible := P.FContext.XPath10Compatible;
    FDefaultElementNamespace := P.FContext.DefaultElementNamespace;
    FBaseUri := P.FContext.BaseUri;
    { a copy: the static context may change or go after compiling }
    FNsPrefixes := Copy(P.FContext.FPrefixes, 0, Length(P.FContext.FPrefixes));
    FNsUris := Copy(P.FContext.FUris, 0, Length(P.FContext.FUris));
    FTreePrefixes := P.FContext.FTreePrefixes;
    FTreeUris := P.FContext.FTreeUris;
    FDeriveMissing := P.FContext.FDeriveMissing;
    if P.FUsesLookup then
      FUserFunctions := Copy(P.FContext.FFunctions, 0, Length(P.FContext.FFunctions));
  finally
    P.Free;
  end;
end;

class function TLandrixXmlXPathCode.CreateCall(Id: TLandrixXmlXPathFunctionId; Arity: Integer;
  Profile: TLandrixXmlXPathProfile; Namespaces: TLandrixXmlXPathCode; const BaseUri: TLandrixXmlUtf8;
  Collation: TLandrixXmlXPathCollation; out Ref: IInterface): TLandrixXmlXPathCode;
var
  I, Row, Base: Integer;
  Defaults: TLandrixXmlXPathStaticContext;
  C: TLandrixXmlXPathCode;
  P: TParser;

  procedure InitNode(K: Integer; Kind: TLandrixXmlXPathAstKind);
  begin
    C.FNodes[K].Kind := Kind;
    C.FNodes[K].Op := 0;
    C.FNodes[K].Children := nil;
    C.FNodes[K].Predicates := nil;
    C.FNodes[K].Slots := nil;
    C.FNodes[K].Slot := -1;
    C.FNodes[K].Axis := xaxChild;
    C.FNodes[K].NodeTest := xptAnyNode;
    C.FNodes[K].NamespaceUri := '';
    C.FNodes[K].LocalName := '';
    C.FNodes[K].RootStart := False;
    C.FNodes[K].Selector := False;
    C.FNodes[K].Text := '';
    C.FNodes[K].Decimal := LandrixXmlDecimalZero;
    C.FNodes[K].DoubleValue := LandrixXmlDoubleZero(False);
    C.FNodes[K].AtomicType := xikNone;
    C.FNodes[K].AllowEmpty := False;
    C.FNodes[K].FunctionFlags := [];
    C.FNodes[K].Arity := 0;
    C.FNodes[K].Position := 1;
  end;

begin
  Row := -1;
  if Arity >= 0 then
    Row := FindForm(Id, Arity, Profile);
  if Row < 0 then
    raise ELandrixXmlError.CreateCode(xecInvalidArgument, 'CreateCall: ' + LandrixXmlXPathFunctionName(Id) + '#' +
      IntToStr(Arity) + ' does not exist');
  C := TLandrixXmlXPathCode.Create;
  Ref := C;
  Result := C;
  C.FText := LandrixXmlStringToUtf8(LandrixXmlXPathFunctionName(Id) + '#' + IntToStr(Arity));
  { no serial: the evaluator keeps no values for it (IsCall) }
  C.FSerial := 0;
  C.FIsCall := True;
  C.FBaseUri := BaseUri;
  C.FCollation := Collation;
  SetLength(C.FNodes, Arity + 1);
  InitNode(0, xakFunction);
  C.FNodes[0].Op := Ord(Id);
  if Functions[Id].Xs then
    C.FNodes[0].AtomicType := LandrixXmlXPathAtomicTypeByName(LandrixXmlStringToUtf8(Functions[Id].Name));
  SetLength(C.FNodes[0].Children, Arity);
  for I := 1 to Arity do
  begin
    InitNode(I, xakVariable);
    C.FNodes[I].Slot := I - 1;
    C.FNodes[0].Children[I - 1] := I;
  end;
  if Profile = xppXPath40 then
  begin
    Base := 0;
    P := TParser.Create('', nil);
    try
      P.FStackBase := PAnsiChar(@Base);
      P.FNodes := C.FNodes;
      P.FCount := Arity + 1;
      for I := Arity to Signatures[Row].Arity - 1 do
        P.AddChild(0, P.ParseDefault(Signature40Params[Param40(Id, I)].Default, 1));
      P.CoerceArguments(0);
      C.FNodes := Copy(P.FNodes, 0, P.FCount);
    finally
      P.Free;
    end;
  end;
  C.FRoot := 0;
  C.FSlotCount := Arity;
  C.FFirstLocalSlot := 0;
  C.FProfile := Profile;
  C.FXPath10Compatible := False;
  if Namespaces <> nil then
  begin
    { shared: neither changes them }
    C.FDefaultElementNamespace := Namespaces.FDefaultElementNamespace;
    C.FNsPrefixes := Namespaces.FNsPrefixes;
    C.FNsUris := Namespaces.FNsUris;
    C.FTreePrefixes := Namespaces.FTreePrefixes;
    C.FTreeUris := Namespaces.FTreeUris;
    C.FDeriveMissing := Namespaces.FDeriveMissing;
    C.FUserFunctions := Namespaces.FUserFunctions;
  end
  else
  begin
    Defaults := TLandrixXmlXPathStaticContext.Create;
    try
      C.FNsPrefixes := Copy(Defaults.FPrefixes, 0, Length(Defaults.FPrefixes));
      C.FNsUris := Copy(Defaults.FUris, 0, Length(Defaults.FUris));
    finally
      Defaults.Free;
    end;
  end;
end;

function TLandrixXmlXPathCode.LookupFunction(const NamespaceUri, LocalName, Prefix: TLandrixXmlUtf8;
  Arity: Integer; out Node: TLandrixXmlXPathAstNode): Boolean;
var
  I: Integer;
begin
  Node.Kind := xakFunctionRef;
  Node.Op := 0;
  Node.Arity := Arity;
  Node.NamespaceUri := NamespaceUri;
  Node.LocalName := LocalName;
  Node.Text := '';
  Node.AtomicType := xikNone;
  Node.FunctionFlags := [];
  Node.Slot := -1;
  Node.Position := 1;
  for I := 0 to Integer(Length(FUserFunctions)) - 1 do
    if (FUserFunctions[I].LocalName = LocalName) and (FUserFunctions[I].NamespaceUri = NamespaceUri) and
      (FUserFunctions[I].Arity = Arity) and not (xffNoLookup in FUserFunctions[I].Flags) then
    begin
      Node.Op := -1 - I;
      Node.FunctionFlags := FUserFunctions[I].Flags;
      Node.Text := Prefix;
      Result := True;
      Exit;
    end;
  { the built-ins a static call finds, current#0 too (a call of current()
    compiles in plain XPath and fails when it is evaluated without a
    current node); Saxon finds no current#0 outside XSLT. Saxon
    difference: function-lookup-current }
  Result := ResolveBuiltinRef(NamespaceUri, LocalName, Arity, FProfile, Node);
end;

function TLandrixXmlXPathCode.LookupNamespace(const Prefix: TLandrixXmlUtf8;
  out NamespaceUri: TLandrixXmlUtf8): Boolean;
var
  I: Integer;
begin
  for I := 0 to Integer(Length(FNsPrefixes)) - 1 do
    if FNsPrefixes[I] = Prefix then
    begin
      { an empty URI: undeclared (AddNamespace) }
      NamespaceUri := FNsUris[I];
      Result := (NamespaceUri <> '') or (Prefix = '');
      Exit;
    end;
  Result := LookupTreeNamespace(FTreePrefixes, FTreeUris, FDeriveMissing, Prefix, NamespaceUri);
end;

function TLandrixXmlXPathCode.GetNode(Index: Integer): TLandrixXmlXPathAstNode;
begin
  Result := FNodes[Index];
end;

function TLandrixXmlXPathCode.GetNodeCount: Integer;
begin
  Result := Integer(Length(FNodes));
end;

constructor TLandrixXmlXPathExpression.Create(const Text: TLandrixXmlUtf8; Context: TLandrixXmlXPathStaticContext);
begin
  inherited Create;
  FCode := TLandrixXmlXPathCode.Create;
  FCodeRef := FCode;
  FCode.Compile(Text, Context);
end;

function TLandrixXmlXPathExpression.LookupNamespace(const Prefix: TLandrixXmlUtf8;
  out NamespaceUri: TLandrixXmlUtf8): Boolean;
begin
  Result := FCode.LookupNamespace(Prefix, NamespaceUri);
end;

function TLandrixXmlXPathExpression.GetText: TLandrixXmlUtf8;
begin
  Result := FCode.Text;
end;

function TLandrixXmlXPathExpression.GetRoot: Integer;
begin
  Result := FCode.Root;
end;

function TLandrixXmlXPathExpression.GetNode(Index: Integer): TLandrixXmlXPathAstNode;
begin
  Result := FCode.FNodes[Index];
end;

function TLandrixXmlXPathExpression.GetNodeArray: TLandrixXmlXPathAstNodes;
begin
  Result := FCode.FNodes;
end;

function TLandrixXmlXPathExpression.GetNodeCount: Integer;
begin
  Result := Integer(Length(FCode.FNodes));
end;

function TLandrixXmlXPathExpression.GetSlotCount: Integer;
begin
  Result := FCode.SlotCount;
end;

function TLandrixXmlXPathExpression.GetFirstLocalSlot: Integer;
begin
  Result := FCode.FirstLocalSlot;
end;

function TLandrixXmlXPathExpression.GetSerial: Int64;
begin
  Result := FCode.Serial;
end;

function TLandrixXmlXPathExpression.GetProfile: TLandrixXmlXPathProfile;
begin
  Result := FCode.Profile;
end;

function TLandrixXmlXPathExpression.GetXPath10Compatible: Boolean;
begin
  Result := FCode.XPath10Compatible;
end;

function TLandrixXmlXPathExpression.GetDefaultElementNamespace: TLandrixXmlUtf8;
begin
  Result := FCode.DefaultElementNamespace;
end;

initialization
  CounterLock := TMultiReadExclusiveWriteSynchronizer.Create;

finalization
  CounterLock.Free;

end.
