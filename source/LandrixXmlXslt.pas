{ LandrixXml - dependency-free XML library for Delphi and Free Pascal.

  Copyright (c) 2026 Landrix Software
  Licensed under the MIT License. See the LICENSE file in the project root
  or https://opensource.org/licenses/MIT for the full license text.

  XSLT 3.0 transformations as Saxon HE runs them, with XPath 3.1 (the
  Saxon profile of LandrixXmlXPathEval), without streaming and schema
  awareness; the README lists what is supported. A stylesheet of version
  2.0 runs by the rules of XSLT 3.0 too, one of a lower version (XSLT
  1.0) in backwards compatible mode, one above 3.0 in forwards compatible
  mode. Constructs that are not supported are rejected (xecUnsupported)
  when the stylesheet is loaded, those that only the run shows when they
  are evaluated.

  TLandrixXmlXsltStylesheet is the compiled stylesheet: loaded once,
  immutable afterwards, shareable between threads. A
  TLandrixXmlXsltTransformer runs it, one run at a time; its parameters
  stay set across runs. Names of parameters, modes and templates are
  written in Clark notation (the namespace URI in curly brackets, then
  the local name), or as an NCName for no
  namespace.

  Errors raise ELandrixXmlXsltError (an ELandrixXmlXPathError): the W3C
  code in XPathCode (XTSE.. for the stylesheet, XTDE.. for the run, or an
  XPath code such as FORG0001; a code the stylesheet gives itself outside
  the W3C error namespace as an EQName, see ELandrixXmlXPathError), the
  stylesheet module in ModuleUri and
  the position of the instruction in Line and Column. Code is xecXslt,
  xecXPath for an XPath expression that does not compile, and
  xecUnsupported for a construct that is not supported.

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
  LandrixXmlReader,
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
    URI and run, per package where packages strip space differently and
    once more for each use-accumulators list of xsl:source-document
    or of an xsl:merge-source with for-each-source
    that does not name every accumulator;
    stream-available() and the parameter-document of xsl:result-document,
    read each time the instruction runs, open it outside that cache;
    xrkDocument also for parameter-document, of xsl:output when the
    stylesheet is loaded) and a stream the caller frees, or False if there is no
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
    { a file that is missing when it is asked for: nothing is found }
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
    { the json and adaptive methods with another encoding than UTF-8: the
      text SerializeToUtf8 gives }
    FUtf8Text: TLandrixXmlUtf8;
    FHasUtf8Text: Boolean;
  public
    { internal: made by the run, which hands over the tree and the
      output properties }
    constructor Create(const AUri: TLandrixXmlUtf8; ATree: TLandrixXmlXPathTree; AProperties: TObject);
    { internal, as Create }
    procedure SetUtf8Text(const Text: TLandrixXmlUtf8);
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

  { Library packages (XSLT 3.0 xsl:package) that the xsl:use-package
    declarations of a stylesheet can name (see
    TLandrixXmlXsltStylesheet.Packages). Add reads the principal module of
    a package and takes its name and version from its xsl:package element
    (the name and package-version attributes or their shadow attributes;
    version 1 when absent); its includes, imports, use-when and static
    variables are processed when a stylesheet that uses it is loaded,
    with the resolver of that load, and it is compiled again for each
    stylesheet that uses it. When several versions match an
    xsl:use-package, the highest is used (XSLT 3.0 3.5.1 order: 1 = 1.0 =
    1.0.0, 2.0-beta before 2.0). A stylesheet does not own the library and
    keeps nothing of it after loading: the library may be changed or
    freed then. Several stylesheets may load from one library at the same
    time if it is not changed meanwhile. }
  TLandrixXmlXsltPackageLibrary = class
  private
    FNames: TLandrixXmlUtf8Array;
    FVersions: TLandrixXmlUtf8Array;
    FBaseUris: TLandrixXmlUtf8Array;
    FContents: TLandrixXmlUtf8Array;
    FStaticNames: array of TLandrixXmlUtf8Array;
    FStaticKinds: array of TLandrixXmlXPathIntArray;
    FStaticValues: array of TLandrixXmlUtf8Array;
    FCount: Integer;
    procedure Add(Reader: TLandrixXmlReader; const BaseUri: TLandrixXmlUtf8);
    function IndexOfPackage(const PackageName, PackageVersion: TLandrixXmlUtf8): Integer;
    procedure SetStatic(const PackageName, PackageVersion, Name: TLandrixXmlUtf8; Kind: Integer;
      const Value: TLandrixXmlUtf8);
    function GetName(Index: Integer): TLandrixXmlUtf8;
    function GetVersion(Index: Integer): TLandrixXmlUtf8;
  public
    constructor Create;
    destructor Destroy; override;
    { Adds a package. Raises ELandrixXmlError for a document that is not
      well-formed (as TLandrixXmlXsltStylesheet.LoadFromFile),
      ELandrixXmlXsltError XTSE0150 if its document element is no
      xsl:package and XTSE0020 for a package-version that is no version
      number, xecInvalidArgument for a package without a name or with the
      name and an equal version of a package added before. }
    procedure AddPackageFile(const FileName: string);
    { the stream is read from its position, not freed }
    procedure AddPackageStream(Stream: TStream; const BaseUri: TLandrixXmlUtf8);
    { S is UTF-8 whatever the encoding in its XML declaration says }
    procedure AddPackageUtf8(const S, BaseUri: TLandrixXmlUtf8);
    { removes every package (with its static parameters) }
    procedure Clear;
    { Static parameters (xsl:param static="yes") of the package with this
      name and version (as Names and Versions give them; an equal version
      in the order above counts; another raises xecInvalidArgument), used
      whenever a stylesheet that uses this package is loaded. Names in
      Clark notation; a name the package does not declare as a static
      parameter is ignored. A string parameter: an xs:untypedAtomic
      value. The static parameters of the stylesheet itself
      (TLandrixXmlXsltStylesheet.SetStaticParameter) do not reach its
      library packages. }
    procedure SetStaticParameter(const PackageName, PackageVersion, Name, Value: TLandrixXmlUtf8);
    { the value of an XPath expression (the profile xppXPath31, with
      Xslt40 of the stylesheet xppXPath40; no focus, the namespaces xml,
      xs and fn) }
    procedure SetStaticParameterXPath(const PackageName, PackageVersion, Name, Expression: TLandrixXmlUtf8);
    procedure ClearStaticParameters(const PackageName, PackageVersion: TLandrixXmlUtf8);
    property Count: Integer read FCount;
    { the name (a URI) and the version (as written, '1' when absent) of
      package Index }
    property Names[Index: Integer]: TLandrixXmlUtf8 read GetName;
    property Versions[Index: Integer]: TLandrixXmlUtf8 read GetVersion;
    { internal (LandrixXmlXsltCompiler): the document of package Index as
      added and its base URI, its static parameters (kind 0 a string, 2
      an XPath expression) }
    procedure GetPackage(Index: Integer; out Content, BaseUri: TLandrixXmlUtf8);
    procedure GetStaticParameters(Index: Integer; out Names: TLandrixXmlUtf8Array;
      out Kinds: TLandrixXmlXPathIntArray; out Values: TLandrixXmlUtf8Array);
  end;

  TLandrixXmlXsltStylesheet = class
  private
    FCompiled: TObject;
    FPackages: TLandrixXmlXsltPackageLibrary;
    FStaticNames: TLandrixXmlUtf8Array;
    { 0 a string (xs:untypedAtomic), 2 an XPath expression }
    FStaticKinds: TLandrixXmlXPathIntArray;
    FStaticValues: TLandrixXmlUtf8Array;
    FXslt40: Boolean;
    procedure CheckUnloaded;
    procedure SetXslt40(Value: Boolean);
    procedure SetPackages(Value: TLandrixXmlXsltPackageLibrary);
    procedure Compile(Tree: TLandrixXmlXPathTree; const BaseUri: TLandrixXmlUtf8; Resolver: TLandrixXmlXsltResolver);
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
      static variables) and in each run; a
      transformer cannot set them (SetParameter raises
      xecInvalidArgument). Names in Clark notation; a name the
      stylesheet does not declare as a static parameter is ignored. A
      string parameter: an xs:untypedAtomic value (converted to the
      declared type as by SetParameter). }
    procedure SetStaticParameter(const Name, Value: TLandrixXmlUtf8);
    { the value of an XPath expression (the profile xppXPath31, with
      Xslt40 xppXPath40; no focus, the namespaces xml, xs and fn),
      evaluated when the stylesheet is loaded;
      a value of atomic items is kept for every run, one with nodes is
      evaluated again at the start of each run }
    procedure SetStaticParameterXPath(const Name, Expression: TLandrixXmlUtf8);
    procedure ClearStaticParameters;
    { The library packages xsl:use-package can name (XSLT 3.0 3.5.2), set
      before loading (afterwards xecInvalidOperation); nil: none (a valid
      xsl:use-package declaration is XTSE3000, in XSLT 4.0 unless its
      xsl:package-location finds the package). Not owned; the stylesheet keeps
      nothing of it after loading (the property is nil again after every load,
      also a failed one). }
    property Packages: TLandrixXmlXsltPackageLibrary read FPackages write SetPackages;
    { Experimental: the stylesheet and its library packages are compiled
      and run by the rules of XSLT 4.0 with XPath 4.0 (the profile
      xppXPath40), as far as the README says; default False. Set before
      loading (afterwards xecInvalidOperation). The version attribute
      alone (version="4.0") does not switch: without this property such a
      stylesheet runs in forwards compatible mode. What is there may still
      change with the drafts. }
    property Xslt40: Boolean read FXslt40 write SetXslt40;
    { the global parameters (after import precedence, static ones too;
      also the parameters of library packages, once per name, without
      their static ones), Clark names; Required if a parameter of the
      name needs a value (XTDE0050 without one): required="yes", or no
      default and a type that does not take the empty sequence (XSLT 3.0
      section 9.2.2) }
    property ParameterCount: Integer read GetParameterCount;
    property ParameterNames[Index: Integer]: TLandrixXmlUtf8 read GetParameterName;
    property ParameterRequired[Index: Integer]: Boolean read GetParameterRequired;
    { internal: the compiled form (LandrixXmlXsltCompiler) }
    property Compiled: TObject read FCompiled;
  end;

  { internal: a value the caller supplies for a run (a stylesheet or
    initial template parameter, a function argument, the initial match
    selection) }
  TXsltSuppliedValue = record
    { the Clark name of a parameter ('' otherwise) }
    Name: TLandrixXmlUtf8;
    { 0 a string (xs:untypedAtomic), 1 a tree (its document node), 2
      an XPath expression }
    Kind: Integer;
    Text: TLandrixXmlUtf8;
    Tree: TLandrixXmlXPathTree;
    { an initial template parameter: a tunnel parameter }
    Tunnel: Boolean;
  end;
  TXsltSuppliedValues = array of TXsltSuppliedValue;

  TLandrixXmlXsltTransformer = class
  private
    FStylesheet: TLandrixXmlXsltStylesheet;
    FParams: TXsltSuppliedValues;
    FInitialFunction: TLandrixXmlUtf8;
    FFunctionArgs: TXsltSuppliedValues;
    FTemplateParams: TXsltSuppliedValues;
    FSelection: TXsltSuppliedValue;
    FHasSelection: Boolean;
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
    FAllowEvaluate: Boolean;
    procedure SetBaseOutputUri(const Value: TLandrixXmlUtf8);
    function GetResultDocumentCount: Integer;
    function GetResultDocument(Index: Integer): TLandrixXmlXsltResultDocument;
    procedure SetParam(const Name: TLandrixXmlUtf8; Kind: Integer; const Value: TLandrixXmlUtf8;
      Tree: TLandrixXmlXPathTree);
    procedure AddArgument(Kind: Integer; const Value: TLandrixXmlUtf8; Tree: TLandrixXmlXPathTree);
    procedure SetTemplateParam(const Name: TLandrixXmlUtf8; Kind: Integer; const Value: TLandrixXmlUtf8;
      Tree: TLandrixXmlXPathTree; Tunnel: Boolean);
    procedure SetImplicitTimeZone(Value: Integer);
    function GetMessageCount: Integer;
    function GetMessage(Index: Integer): TLandrixXmlXsltMessage;
    procedure Run(Source, Target: TLandrixXmlXPathTree; out Output: TObject; Serialize, ForceUtf8: Boolean);
  public
    { the stylesheet is not owned and must stay loaded }
    constructor Create(Stylesheet: TLandrixXmlXsltStylesheet);
    destructor Destroy; override;
    { a string parameter: an xs:untypedAtomic value (converted to the
      declared type as Saxon's command line does). Here and in the other
      routines that take a string: invalid UTF-8 is xecInvalidUnicode, a
      character XML does not allow xecInvalidArgument }
    procedure SetParameter(const Name, Value: TLandrixXmlUtf8);
    { a document: the tree's document node; the tree is not owned }
    procedure SetParameterTree(const Name: TLandrixXmlUtf8; Tree: TLandrixXmlXPathTree);
    { the value of an XPath expression (the profile xppXPath31, with
      Xslt40 of the stylesheet xppXPath40; no focus, the namespaces xml,
      xs and fn) evaluated at the start of each run }
    procedure SetParameterXPath(const Name, Expression: TLandrixXmlUtf8);
    procedure ClearParameters;
    { overrides of xsl:output (indent, method, omit-xml-declaration, ...;
      cdata-section-elements and suppress-indentation as Clark names, the
      namespace URI in braces before the local name, separated by spaces,
      as in JAXP; method json, adaptive or (XSLT 4.0) csv serializes the
      raw result, item-separator also goes with the tree methods); raises for what
      xsl:output does not accept and for parameter-document
      (xecUnsupported, and xecInvalidArgument for a name xsl:output does
      not define); a property that does not go with the method in effect
      (build-tree="yes" with json or adaptive) raises xecUnsupported when
      Transform or TransformToUtf8 runs }
    procedure SetOutputProperty(const Name, Value: TLandrixXmlUtf8);
    procedure ClearOutputProperties;
    { Runs the stylesheet on Source (its document node is the initial
      context, also of an InitialTemplate unless xsl:global-context-item
      says use="absent"; nil only with an InitialTemplate, an
      InitialFunction or an initial match selection; conflicting entry
      points raise xecInvalidArgument, see there) and writes the principal
      result to Output at its position (UTF-8, UTF-16, UTF-16BE,
      UTF-16LE, US-ASCII, ISO-8859-1, ISO-8859-15 or windows-1252;
      another encoding raises
      xecUnsupported; SESU0007 with the json method, and with the
      adaptive method once it writes a node). A serialization error
      (for example a character the encoding lacks in a name) can come
      after part of the result was written: Output then holds an
      incomplete document, as with Saxon. With the json and adaptive
      methods (XSLT 3.0) the raw result (maps, arrays, atomic values,
      nodes) is serialized as fn:serialize does it. }
    procedure Transform(Source: TLandrixXmlXPathTree; Output: TStream);
    { the result serialized as UTF-8, whatever xsl:output says }
    function TransformToUtf8(Source: TLandrixXmlXPathTree): TLandrixXmlUtf8;
    { the principal result as a tree (with a document node); of
      xsl:output only item-separator matters (written between the items
      as the tree is built, XSLT 3.0 2.3.6.1): also with the json and
      adaptive methods the tree is built (a map or function item at its
      top is SENR0001, XTDE0450 with an item-separator) }
    procedure TransformToTree(Source, Target: TLandrixXmlXPathTree);
    { The raw principal result (XSLT 3.0 2.3.6): the items the
      templates or the function give, neither made a tree nor
      serialized: nodes, atomic values with their types, maps, arrays and
      functions (visible with Kind and TypeName, not callable). For every
      entry point, Source as for Transform. The caller frees the result;
      the empty sequence is a result with Count 0. xsl:output and
      SetOutputProperty (item-separator, build-tree and the method too)
      have no effect. The output properties of an xsl:result-document that
      makes the principal result are not applied, but evaluated and
      checked as ever (XTDE0030, a parameter-document that cannot be read
      FODC0002). disable-output-escaping in the principal result is
      ignored; elsewhere it is treated as in every run (see the README).
      The other result documents are in ResultDocuments as ever.
      Lifetime: the result, and each one made from it with MapKey,
      MapValue or ArrayMember, keeps the evaluator and the trees of the
      run (constructed nodes, documents read, the copy of Source without
      the white space xsl:strip-space removes) until the last of them is
      freed, in any order. It does not need the transformer, the
      stylesheet or the resolver: they may be freed first, and another
      run, also one that fails, changes nothing in it. Trees given by the
      caller (Source and those of parameters and arguments) are borrowed:
      they must live and stay unchanged as long as a result whose run
      got them. }
    function TransformToRaw(Source: TLandrixXmlXPathTree): TLandrixXmlXPathResult;
    { Clark names in UTF-8; '' = the stylesheet's default mode (the default-mode
      of the principal module, else the unnamed mode, as in Saxon) and
      applying templates to the source; '#default' names the default mode
      and '#unnamed' the unnamed mode (XSLT 3.0). An initial mode needs a
      source document unless an InitialTemplate or an initial match
      selection is set (XTDE0044); in an
      xsl:package it must be the unnamed mode, the default mode or a
      public or final mode (with declared-modes="no" also a mode a
      template rule names that is not made private; XSLT 3.0 2.3.3;
      XTDE0045), and an InitialTemplate must be public or final
      (XTDE0040) }
    property InitialMode: TLandrixXmlUtf8 read FInitialMode write FInitialMode;
    property InitialTemplate: TLandrixXmlUtf8 read FInitialTemplate write FInitialTemplate;
    { The parameters of the initial template, or of the template rules
      the initial mode starts (XSLT 3.0 2.3.4, 2.3.3), by Clark name and
      tunnel (a tunnel parameter and an ordinary one of the same name
      are two parameters); set again: replaced. Converted to the
      declared type as SetParameter does; a parameter the template does
      not declare is ignored, a required one not supplied is XTDE0700.
      Ignored with an InitialFunction. }
    procedure SetInitialTemplateParameter(const Name, Value: TLandrixXmlUtf8; Tunnel: Boolean = False);
    { a tree: its document node; the tree is not owned }
    procedure SetInitialTemplateParameterTree(const Name: TLandrixXmlUtf8; Tree: TLandrixXmlXPathTree;
      Tunnel: Boolean = False);
    { the value of an XPath expression as for SetParameterXPath }
    procedure SetInitialTemplateParameterXPath(const Name, Expression: TLandrixXmlUtf8;
      Tunnel: Boolean = False);
    procedure ClearInitialTemplateParameters;
    { The initial match selection (XSLT 3.0 2.3.3) instead of the
      document node of Source: the value of an XPath expression (as for
      SetParameterXPath, with the document node of Source as the
      context item, none without a Source), evaluated at the start of
      each run; doc(), doc-available(), unparsed-text(),
      unparsed-text-available(), unparsed-text-lines() and json-doc()
      read through the resolver of the run, a relative URI against that
      of the principal stylesheet module (its static base URI); the empty sequence applies no template. Source is
      then only the global context item and may be nil. The initial
      mode (InitialMode) is applied to it: nodes, atomic values,
      function items, maps and arrays. With an InitialTemplate or an
      InitialFunction a selection is xecInvalidArgument when the run
      starts. }
    procedure SetInitialMatchSelectionXPath(const Expression: TLandrixXmlUtf8);
    procedure ClearInitialMatchSelection;
    { The initial function (XSLT 3.0 2.3.5) as a Clark name: the run
      calls the stylesheet function of this name whose arity is the
      number of arguments added, which must be public or final (in an
      xsl:stylesheet a function is private unless its visibility
      attribute says otherwise; XTDE0041 if there is no such
      function). Its result is the principal result: Transform and
      TransformToUtf8 serialize it as xsl:output says (with json or
      adaptive the raw result), TransformToTree builds a tree of it,
      TransformToRaw gives its items.
      Source is then only the global context item and may be nil.
      With an InitialTemplate, an InitialMode or a match selection
      the run raises xecInvalidArgument. '' (the default): none. }
    property InitialFunction: TLandrixXmlUtf8 read FInitialFunction write FInitialFunction;
    { the arguments of the initial function, in order (converted to
      the parameter types as a function call does): a string as
      xs:untypedAtomic, a tree (its document node; not owned) or the
      value of an XPath expression as for SetParameterXPath; ignored
      without an InitialFunction }
    procedure AddFunctionArgument(const Value: TLandrixXmlUtf8);
    procedure AddFunctionArgumentTree(Tree: TLandrixXmlXPathTree);
    procedure AddFunctionArgumentXPath(const Expression: TLandrixXmlUtf8);
    procedure ClearFunctionArguments;
    { doc(), document(), unparsed-text(), xsl:source-document and the
      for-each-source of xsl:merge-source; nil: the default }
    property Resolver: TLandrixXmlXsltResolver read FResolver write FResolver;
    { as TLandrixXmlXPathEvaluator }
    property ImplicitTimeZone: Integer read FImplicitTimeZone write SetImplicitTimeZone;
    procedure SetCurrentDateTime(const Value: TLandrixXmlXsdDateTime);
    procedure ClearCurrentDateTime;
    { nesting of stylesheet and XPath user functions (default 500) and of
      template calls (default 1000); deeper raises FOER0000 (xecLimit) }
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
    { xsl:evaluate (XSLT 3.0) compiles and evaluates the string its xpath
      attribute gives (default False: the instruction runs its
      xsl:fallback children, or raises XTDE3175 if it has none). The
      string is an XPath expression with the rights of the stylesheet:
      it calls the public stylesheet functions, through
      fn:function-lookup also the private ones and the functions of XSLT
      (key, document, system-property and the others), and reads
      documents and text resources through the resolver (doc,
      unparsed-text, json-doc), and its cost is bounded by the limits of the transformer only.
      Allow it only for stylesheets that do not build the expression
      from text they do not trust. The run keeps the compiled
      expressions (up to 4,096, for up to 256 static contexts: base URI,
      namespaces and variable names), so an instruction in a loop compiles
      its expression once. }
    property AllowEvaluate: Boolean read FAllowEvaluate write FAllowEvaluate;
    { the messages of the last run (also after XTMM9000) }
    property MessageCount: Integer read GetMessageCount;
    property Messages[Index: Integer]: TLandrixXmlXsltMessage read GetMessage;
    { what the href of xsl:result-document is resolved against: '' or an
      absolute URI (else xecInvalidArgument). With '' a relative href is a
      dynamic error (FOER0000). xsl:result-document without href, or with
      one that resolves to this URI, makes the principal result. A
      document read with doc(), document(), xsl:source-document or
      xsl:merge and written by xsl:result-document under the same
      absolute URI in one run, in either order, is XTDE1500 (after
      writing it doc-available() is false); not checked for the source
      document, the stylesheet modules, parameter documents and text
      resources. }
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
  LandrixXmlXsltCompiler,
  LandrixXmlXsltRuntime,
  LandrixXmlXPathSerialize;

{$IFDEF FPC}
  { again below the uses clause (see LandrixXmlDom): note 6058 for Move }
  {$WARN 6058 OFF}
{$ENDIF}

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
  { Only a path on a drive is a local file. The host can also stand in
    the path (file:////server/share/x, or with the slashes or backslashes
    percent-encoded), which would be a network path as well; so every
    path that does not begin with a drive letter is refused, as a host
    is. }
  if (Length(Decoded) < 3) or not (Decoded[1] in ['A'..'Z', 'a'..'z']) or (Decoded[2] <> ':') or
    (Decoded[3] <> '\') then
    Exit;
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
      else if FileExists(FFiles[I]) then
        Content := TFileStream.Create(FFiles[I], fmOpenRead or fmShareDenyWrite)
      else
        Exit;
      Result := True;
      Exit;
    end;
  { a query names no file of a text resource (the catalog may have one) }
  if (Kind = xrkText) and (Pos8('?', Uri) > 0) then
    Exit;
  FileName := LandrixXmlXsltUriToFileName(Uri);
  if (FileName = '') or not FileExists(FileName) then
    Exit;
  { the base URI and document-uri() of a file whose name has a space }
  if Kind = xrkDocument then
    for I := Length(Uri) downto 1 do
      if Uri[I] = ' ' then
        Uri := Copy(Uri, 1, I - 1) + '%20' + Copy(Uri, I + 1, MaxInt);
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

{ --- TLandrixXmlXsltPackageLibrary ----------------------------------------- }

constructor TLandrixXmlXsltPackageLibrary.Create;
begin
  inherited Create;
end;

destructor TLandrixXmlXsltPackageLibrary.Destroy;
begin
  Clear;
  inherited Destroy;
end;

{ adds the package a reader has loaded, kept as the UTF-8 text it is
  decoded to }
procedure TLandrixXmlXsltPackageLibrary.Add(Reader: TLandrixXmlReader; const BaseUri: TLandrixXmlUtf8);
var
  Tree: TLandrixXmlXPathTree;
  Content, Name, Version: TLandrixXmlUtf8;
  I: Integer;
begin
  Content := '';
  if Reader.Input.Size > 0 then
  begin
    SetLength(Content, Reader.Input.Size);
    Move(Reader.Input.Data^, PAnsiChar(Content)^, Reader.Input.Size);
  end;
  Tree := TLandrixXmlXPathTree.Create;
  try
    Tree.LoadFromReader(Reader);
    Tree.BaseUri := BaseUri;
    XsltPackageIdentity(Tree, BaseUri, Name, Version);
  finally
    Tree.Free;
  end;
  for I := 0 to FCount - 1 do
    if (FNames[I] = Name) and (XsltComparePackageVersions(FVersions[I], Version) = 0) then
      raise ELandrixXmlError.CreateCode(xecInvalidArgument, 'XSLT: the library has the package ' +
        LandrixXmlUtf8ToString(Name) + ' version ' + LandrixXmlUtf8ToString(Version) + ' already');
  if FCount = Length(FNames) then
  begin
    SetLength(FNames, 2 * FCount + 4);
    SetLength(FVersions, 2 * FCount + 4);
    SetLength(FBaseUris, 2 * FCount + 4);
    SetLength(FContents, 2 * FCount + 4);
    SetLength(FStaticNames, 2 * FCount + 4);
    SetLength(FStaticKinds, 2 * FCount + 4);
    SetLength(FStaticValues, 2 * FCount + 4);
  end;
  FNames[FCount] := Name;
  FVersions[FCount] := Version;
  FBaseUris[FCount] := BaseUri;
  FContents[FCount] := Content;
  FStaticNames[FCount] := nil;
  FStaticKinds[FCount] := nil;
  FStaticValues[FCount] := nil;
  Inc(FCount);
end;

procedure TLandrixXmlXsltPackageLibrary.AddPackageFile(const FileName: string);
var
  F: TFileStream;
begin
  F := TFileStream.Create(FileName, fmOpenRead or fmShareDenyWrite);
  try
    AddPackageStream(F, LandrixXmlFileUri(FileName));
  finally
    F.Free;
  end;
end;

procedure TLandrixXmlXsltPackageLibrary.AddPackageStream(Stream: TStream; const BaseUri: TLandrixXmlUtf8);
var
  Reader: TLandrixXmlReader;
begin
  Reader := TLandrixXmlReader.Create;
  try
    Reader.LoadFromStream(Stream);
    Add(Reader, BaseUri);
  finally
    Reader.Free;
  end;
end;

procedure TLandrixXmlXsltPackageLibrary.AddPackageUtf8(const S, BaseUri: TLandrixXmlUtf8);
var
  Reader: TLandrixXmlReader;
begin
  Reader := TLandrixXmlReader.Create;
  try
    Reader.LoadFromUtf8(S);
    Add(Reader, BaseUri);
  finally
    Reader.Free;
  end;
end;

procedure TLandrixXmlXsltPackageLibrary.Clear;
begin
  FNames := nil;
  FVersions := nil;
  FBaseUris := nil;
  FContents := nil;
  FStaticNames := nil;
  FStaticKinds := nil;
  FStaticValues := nil;
  FCount := 0;
end;

function TLandrixXmlXsltPackageLibrary.IndexOfPackage(const PackageName, PackageVersion: TLandrixXmlUtf8): Integer;
var
  I: Integer;
begin
  for I := 0 to FCount - 1 do
    if (FNames[I] = PackageName) and XsltIsPackageVersion(PackageVersion) and
      (XsltComparePackageVersions(FVersions[I], PackageVersion) = 0) then
    begin
      Result := I;
      Exit;
    end;
  raise ELandrixXmlError.CreateCode(xecInvalidArgument, 'XSLT: the library has no package ' +
    LandrixXmlUtf8ToString(PackageName) + ' version ' + LandrixXmlUtf8ToString(PackageVersion));
end;

{ a string the caller supplies (Kind 0): UTF-8 of characters XML allows,
  as it may go into a result (a form feed would make one no XML parser
  reads); the XPath expressions are checked when they are compiled }
procedure CheckSuppliedText(Kind: Integer; const Value: TLandrixXmlUtf8);
var
  I, Bad: Integer;
begin
  if Kind <> 0 then
    Exit;
  if not LandrixXmlValidateUtf8(Value, Bad) then
    raise ELandrixXmlError.CreateAt(xecInvalidUnicode, 'XSLT: a parameter value: invalid UTF-8 byte sequence', 0, 0,
      Bad);
  for I := 1 to Length(Value) do
    if (Value[I] < ' ') and not (Value[I] in [#9, #10, #13]) or
      (Value[I] = #$EF) and (Value[I + 1] = #$BF) and (Value[I + 2] in [#$BE, #$BF]) then
      raise ELandrixXmlError.CreateCode(xecInvalidArgument, 'XSLT: a parameter value has a character XML does ' +
        'not allow (byte ' + IntToStr(I) + ')');
end;

procedure TLandrixXmlXsltPackageLibrary.SetStatic(const PackageName, PackageVersion, Name: TLandrixXmlUtf8;
  Kind: Integer; const Value: TLandrixXmlUtf8);
var
  P, I: Integer;
  N: TLandrixXmlUtf8;
begin
  CheckSuppliedText(Kind, Value);
  P := IndexOfPackage(PackageName, PackageVersion);
  N := LandrixXmlXsltClark(Name);
  if N = '' then
    raise ELandrixXmlError.CreateCode(xecInvalidArgument, 'XSLT: a parameter needs a name');
  I := 0;
  while (I < Integer(Length(FStaticNames[P]))) and (FStaticNames[P][I] <> N) do
    Inc(I);
  if I = Integer(Length(FStaticNames[P])) then
  begin
    SetLength(FStaticNames[P], I + 1);
    SetLength(FStaticKinds[P], I + 1);
    SetLength(FStaticValues[P], I + 1);
  end;
  FStaticNames[P][I] := N;
  FStaticKinds[P][I] := Kind;
  FStaticValues[P][I] := Value;
end;

procedure TLandrixXmlXsltPackageLibrary.SetStaticParameter(const PackageName, PackageVersion, Name,
  Value: TLandrixXmlUtf8);
begin
  SetStatic(PackageName, PackageVersion, Name, 0, Value);
end;

procedure TLandrixXmlXsltPackageLibrary.SetStaticParameterXPath(const PackageName, PackageVersion, Name,
  Expression: TLandrixXmlUtf8);
begin
  SetStatic(PackageName, PackageVersion, Name, 2, Expression);
end;

procedure TLandrixXmlXsltPackageLibrary.ClearStaticParameters(const PackageName, PackageVersion: TLandrixXmlUtf8);
var
  P: Integer;
begin
  P := IndexOfPackage(PackageName, PackageVersion);
  FStaticNames[P] := nil;
  FStaticKinds[P] := nil;
  FStaticValues[P] := nil;
end;

function TLandrixXmlXsltPackageLibrary.GetName(Index: Integer): TLandrixXmlUtf8;
begin
  if (Index < 0) or (Index >= FCount) then
    raise ELandrixXmlError.CreateCode(xecInvalidArgument, 'XSLT: no package with this index');
  Result := FNames[Index];
end;

function TLandrixXmlXsltPackageLibrary.GetVersion(Index: Integer): TLandrixXmlUtf8;
begin
  if (Index < 0) or (Index >= FCount) then
    raise ELandrixXmlError.CreateCode(xecInvalidArgument, 'XSLT: no package with this index');
  Result := FVersions[Index];
end;

procedure TLandrixXmlXsltPackageLibrary.GetPackage(Index: Integer; out Content, BaseUri: TLandrixXmlUtf8);
begin
  Content := FContents[Index];
  BaseUri := FBaseUris[Index];
end;

procedure TLandrixXmlXsltPackageLibrary.GetStaticParameters(Index: Integer; out Names: TLandrixXmlUtf8Array;
  out Kinds: TLandrixXmlXPathIntArray; out Values: TLandrixXmlUtf8Array);
begin
  Names := FStaticNames[Index];
  Kinds := FStaticKinds[Index];
  Values := FStaticValues[Index];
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

procedure TLandrixXmlXsltStylesheet.SetXslt40(Value: Boolean);
begin
  CheckUnloaded;
  FXslt40 := Value;
end;

procedure TLandrixXmlXsltStylesheet.SetPackages(Value: TLandrixXmlXsltPackageLibrary);
begin
  CheckUnloaded;
  FPackages := Value;
end;

{ the compiled form of the principal module Tree; the LoadFrom* routines drop the library }
procedure TLandrixXmlXsltStylesheet.Compile(Tree: TLandrixXmlXPathTree; const BaseUri: TLandrixXmlUtf8;
  Resolver: TLandrixXmlXsltResolver);
begin
  FCompiled := XsltCompile(Tree, BaseUri, Resolver, FStaticNames, FStaticKinds, FStaticValues, FPackages, FXslt40);
end;

procedure TLandrixXmlXsltStylesheet.LoadFromFile(const FileName: string; Resolver: TLandrixXmlXsltResolver);
var
  Tree: TLandrixXmlXPathTree;
begin
  CheckUnloaded;
  Tree := TLandrixXmlXPathTree.Create;
  try
    Tree.LoadFromFile(FileName);
    Compile(Tree, Tree.BaseUri, Resolver);
  finally
    FPackages := nil;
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
    Compile(Tree, BaseUri, Resolver);
  finally
    FPackages := nil;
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
    Compile(Tree, BaseUri, Resolver);
  finally
    FPackages := nil;
    Tree.Free;
  end;
end;

procedure TLandrixXmlXsltStylesheet.SetStatic(const Name: TLandrixXmlUtf8; Kind: Integer;
  const Value: TLandrixXmlUtf8);
var
  I: Integer;
  N: TLandrixXmlUtf8;
begin
  CheckSuppliedText(Kind, Value);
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

procedure TLandrixXmlXsltResultDocument.SetUtf8Text(const Text: TLandrixXmlUtf8);
begin
  FUtf8Text := Text;
  FHasUtf8Text := True;
end;

function TLandrixXmlXsltResultDocument.SerializeToUtf8: TLandrixXmlUtf8;
begin
  if FHasUtf8Text then
    Result := FUtf8Text
  else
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

{ a supplied value of the kind Kind (see TXsltSuppliedValue) }
function SuppliedValue(const Name: TLandrixXmlUtf8; Kind: Integer; const Value: TLandrixXmlUtf8;
  Tree: TLandrixXmlXPathTree; Tunnel: Boolean): TXsltSuppliedValue;
begin
  Result.Name := Name;
  Result.Kind := Kind;
  Result.Text := Value;
  Result.Tree := Tree;
  Result.Tunnel := Tunnel;
end;

{ the tree of a parameter or argument: one with a document node }
procedure CheckSuppliedTree(Tree: TLandrixXmlXPathTree; const What: string);
begin
  if (Tree = nil) or (Tree.Count = 0) or (Tree.Kind[0] <> xnkDocument) then
    raise ELandrixXmlError.CreateCode(xecInvalidArgument, 'XSLT: ' + What + ' needs a document node');
end;

{ a parameter's Clark name ('' is xecInvalidArgument) }
function SuppliedName(const Name: TLandrixXmlUtf8): TLandrixXmlUtf8;
begin
  Result := LandrixXmlXsltClark(Name);
  if Result = '' then
    raise ELandrixXmlError.CreateCode(xecInvalidArgument, 'XSLT: a parameter needs a name');
end;

{ Value into Values, replacing the one of the same name and tunnel }
procedure PutSupplied(var Values: TXsltSuppliedValues; const Value: TXsltSuppliedValue);
var
  I: Integer;
begin
  I := 0;
  while (I < Length(Values)) and ((Values[I].Name <> Value.Name) or (Values[I].Tunnel <> Value.Tunnel)) do
    Inc(I);
  if I = Length(Values) then
    SetLength(Values, I + 1);
  Values[I] := Value;
end;

procedure TLandrixXmlXsltTransformer.SetParam(const Name: TLandrixXmlUtf8; Kind: Integer;
  const Value: TLandrixXmlUtf8; Tree: TLandrixXmlXPathTree);
var
  N: TLandrixXmlUtf8;
begin
  CheckSuppliedText(Kind, Value);
  N := SuppliedName(Name);
  if (FStylesheet.Compiled <> nil) and XsltIsStaticParameter(FStylesheet.Compiled, N) then
    raise ELandrixXmlError.CreateCode(xecInvalidArgument, 'XSLT: ' + LandrixXmlUtf8ToString(N) +
      ' is a static parameter (TLandrixXmlXsltStylesheet.SetStaticParameter)');
  PutSupplied(FParams, SuppliedValue(N, Kind, Value, Tree, False));
end;

procedure TLandrixXmlXsltTransformer.SetParameter(const Name, Value: TLandrixXmlUtf8);
begin
  SetParam(Name, 0, Value, nil);
end;

procedure TLandrixXmlXsltTransformer.SetParameterTree(const Name: TLandrixXmlUtf8; Tree: TLandrixXmlXPathTree);
begin
  CheckSuppliedTree(Tree, 'a parameter tree');
  SetParam(Name, 1, '', Tree);
end;

procedure TLandrixXmlXsltTransformer.SetParameterXPath(const Name, Expression: TLandrixXmlUtf8);
begin
  SetParam(Name, 2, Expression, nil);
end;

procedure TLandrixXmlXsltTransformer.ClearParameters;
begin
  FParams := nil;
end;

procedure TLandrixXmlXsltTransformer.SetTemplateParam(const Name: TLandrixXmlUtf8; Kind: Integer;
  const Value: TLandrixXmlUtf8; Tree: TLandrixXmlXPathTree; Tunnel: Boolean);
begin
  CheckSuppliedText(Kind, Value);
  PutSupplied(FTemplateParams, SuppliedValue(SuppliedName(Name), Kind, Value, Tree, Tunnel));
end;

procedure TLandrixXmlXsltTransformer.SetInitialTemplateParameter(const Name, Value: TLandrixXmlUtf8;
  Tunnel: Boolean);
begin
  SetTemplateParam(Name, 0, Value, nil, Tunnel);
end;

procedure TLandrixXmlXsltTransformer.SetInitialTemplateParameterTree(const Name: TLandrixXmlUtf8;
  Tree: TLandrixXmlXPathTree; Tunnel: Boolean);
begin
  CheckSuppliedTree(Tree, 'a parameter tree');
  SetTemplateParam(Name, 1, '', Tree, Tunnel);
end;

procedure TLandrixXmlXsltTransformer.SetInitialTemplateParameterXPath(const Name, Expression: TLandrixXmlUtf8;
  Tunnel: Boolean);
begin
  SetTemplateParam(Name, 2, Expression, nil, Tunnel);
end;

procedure TLandrixXmlXsltTransformer.ClearInitialTemplateParameters;
begin
  FTemplateParams := nil;
end;

procedure TLandrixXmlXsltTransformer.SetInitialMatchSelectionXPath(const Expression: TLandrixXmlUtf8);
begin
  FSelection := SuppliedValue('', 2, Expression, nil, False);
  FHasSelection := True;
end;

procedure TLandrixXmlXsltTransformer.ClearInitialMatchSelection;
begin
  FSelection := SuppliedValue('', 2, '', nil, False);
  FHasSelection := False;
end;

procedure TLandrixXmlXsltTransformer.AddArgument(Kind: Integer; const Value: TLandrixXmlUtf8;
  Tree: TLandrixXmlXPathTree);
var
  N: Integer;
begin
  CheckSuppliedText(Kind, Value);
  N := Integer(Length(FFunctionArgs));
  SetLength(FFunctionArgs, N + 1);
  FFunctionArgs[N] := SuppliedValue('', Kind, Value, Tree, False);
end;

procedure TLandrixXmlXsltTransformer.AddFunctionArgument(const Value: TLandrixXmlUtf8);
begin
  AddArgument(0, Value, nil);
end;

procedure TLandrixXmlXsltTransformer.AddFunctionArgumentTree(Tree: TLandrixXmlXPathTree);
begin
  CheckSuppliedTree(Tree, 'a function argument tree');
  AddArgument(1, '', Tree);
end;

procedure TLandrixXmlXsltTransformer.AddFunctionArgumentXPath(const Expression: TLandrixXmlUtf8);
begin
  AddArgument(2, Expression, nil);
end;

procedure TLandrixXmlXsltTransformer.ClearFunctionArguments;
begin
  FFunctionArgs := nil;
end;

procedure TLandrixXmlXsltTransformer.SetOutputProperty(const Name, Value: TLandrixXmlUtf8);
var
  I: Integer;
begin
  { the element names as Clark names }
  if ((Name = 'cdata-section-elements') or (Name = 'suppress-indentation')) and not XPathClarkNamesOk(Value) then
    raise ELandrixXmlError.CreateCode(xecInvalidArgument, 'SetOutputProperty: ' + LandrixXmlUtf8ToString(Name) +
      '="' + LandrixXmlUtf8ToString(Value) + '" is not a list of Clark names');
  { a parameter document is read from the stylesheet only }
  if Name = 'parameter-document' then
    raise ELandrixXmlXsltError.CreateXslt(xecUnsupported, 'FOER0000', 'the output property parameter-document ' +
      'is not supported by SetOutputProperty', '', 0, 0);
  { the checks of xsl:output }
  case XsltOutputPropertyStatus(Name, Value, FStylesheet.Xslt40) of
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

{ XsltRun (XsltRunRaw if Target is nil, else the result is nil); an XPath
  error outside an instruction (the value of a parameter, a limit there)
  is an XSLT error with the same codes (a parameter that does not compile
  stays xecXPath, as before) }
function RunAsXslt(Compiled: TObject; Settings: TXsltRunSettings;
  Source, Target: TLandrixXmlXPathTree): TLandrixXmlXPathResult;
begin
  Result := nil;
  try
    if Target = nil then
      Result := XsltRunRaw(Compiled, Settings, Source)
    else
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

{ The start of a run: the messages and result documents of the last one
  forgotten, the entry point checked, the settings of T (without those of
  the output) }
function StartSettings(T: TLandrixXmlXsltTransformer): TXsltRunSettings;
begin
  T.FMessages.Clear;
  T.FResultDocuments.Clear;
  { one entry point (XSLT 3.0 2.3): a function, else a template, else
    templates applied to a match selection (with a mode) }
  if (T.FInitialFunction <> '') and ((T.FInitialTemplate <> '') or (T.FInitialMode <> '') or T.FHasSelection) then
    raise ELandrixXmlError.CreateCode(xecInvalidArgument, 'XSLT: an InitialFunction excludes an ' +
      'InitialTemplate, an InitialMode and an initial match selection');
  if (T.FInitialTemplate <> '') and T.FHasSelection then
    raise ELandrixXmlError.CreateCode(xecInvalidArgument, 'XSLT: an InitialTemplate excludes an initial ' +
      'match selection');
  Result := TXsltRunSettings.Create;
  Result.Params := T.FParams;
  Result.InitialMode := LandrixXmlXsltClark(T.FInitialMode);
  Result.InitialTemplate := LandrixXmlXsltClark(T.FInitialTemplate);
  Result.InitialFunction := LandrixXmlXsltClark(T.FInitialFunction);
  { the values of the entry point chosen }
  if Result.InitialFunction <> '' then
    Result.FunctionArgs := T.FFunctionArgs
  else
    Result.TemplateParams := T.FTemplateParams;
  Result.HasSelection := T.FHasSelection;
  Result.Selection := T.FSelection;
  Result.Resolver := T.FResolver;
  Result.ImplicitTimeZone := T.FImplicitTimeZone;
  Result.HasClock := T.FHasClock;
  Result.Clock := T.FClock;
  Result.MaxDepth := T.FMaxDepth;
  Result.MaxTemplateDepth := T.FMaxTemplateDepth;
  Result.MaxStackBytes := T.FMaxStackBytes;
  Result.EnableAssertions := T.FEnableAssertions;
  Result.AllowEvaluate := T.FAllowEvaluate;
  Result.Messages := T.FMessages;
  Result.BaseOutputUri := T.FBaseOutputUri;
  Result.ResultDocuments := T.FResultDocuments;
end;

{ One run into Target; Output: the output properties in effect (a
  TXPathOutputProperties the caller frees). Serialize: the caller
  serializes Target with them (the json and adaptive methods then give
  Target as the text of their serialization), ForceUtf8: as UTF-8
  whatever the encoding property says }
procedure TLandrixXmlXsltTransformer.Run(Source, Target: TLandrixXmlXPathTree; out Output: TObject;
  Serialize, ForceUtf8: Boolean);
var
  Settings: TXsltRunSettings;
  I: Integer;
  Props, Given: TXPathOutputProperties;
begin
  Output := nil;
  Given := nil;
  Settings := StartSettings(Self);
  try
    if Serialize then
    begin
      { the output properties of xsl:output with those of the transformer }
      Given := XsltOutputProperties(FStylesheet.Compiled);
      for I := 0 to Integer(Length(FOutputNames)) - 1 do
        Given.SetValue(FOutputNames[I], FOutputValues[I]);
    end;
    Settings.OutputProps := Given;
    Settings.ForceUtf8 := ForceUtf8;
    Settings.OutputNames := FOutputNames;
    Settings.OutputValues := FOutputValues;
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
  if Serialize and FStylesheet.Xslt40 then
    try
      LandrixXmlXPathOutputRules40(Props);
    except
      Props.Free;
      raise;
    end;
  Output := Props;
end;

procedure TLandrixXmlXsltTransformer.TransformToTree(Source, Target: TLandrixXmlXPathTree);
var
  Props: TObject;
begin
  if Target = nil then
    raise ELandrixXmlError.CreateCode(xecInvalidArgument, 'XSLT: TransformToTree needs a target tree');
  if Target = Source then
    raise ELandrixXmlError.CreateCode(xecInvalidArgument, 'XSLT: the target tree cannot be the source tree');
  try
    Run(Source, Target, Props, False, False);
  except
    { no half of a result: the document node alone }
    Target.Clear;
    raise;
  end;
  Props.Free;
end;

function TLandrixXmlXsltTransformer.TransformToRaw(Source: TLandrixXmlXPathTree): TLandrixXmlXPathResult;
var
  Settings: TXsltRunSettings;
begin
  Settings := StartSettings(Self);
  try
    Result := RunAsXslt(FStylesheet.Compiled, Settings, Source, nil);
  finally
    Settings.Free;
  end;
end;

procedure TLandrixXmlXsltTransformer.Transform(Source: TLandrixXmlXPathTree; Output: TStream);
var
  Target: TLandrixXmlXPathTree;
  Props: TObject;
begin
  Target := TLandrixXmlXPathTree.Create;
  Props := nil;
  try
    Run(Source, Target, Props, True, False);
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
    Run(Source, Target, Props, True, True);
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
