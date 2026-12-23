# Changelog

All notable changes to this project are documented here: the changes
since the last release in this file, each release in a file of its own
under [docs/changelog](docs/changelog) (moved there when it is released).
The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [Unreleased]

### Added

- `TLandrixXmlXsltTransformer.TransformToRaw(Source)`: the raw principal
  result (XSLT 3.0 section 2.3.6) as a `TLandrixXmlXPathResult`, for
  every entry point: nodes, atomic values with their types, maps, arrays
  and functions, neither serialized nor built into a tree; output
  properties are not applied. The result keeps what the run made until
  it is freed: the transformer and the stylesheet may be freed before,
  and a further run does not change it. The trees the caller gave are
  borrowed (see the README).
- `TLandrixXmlXPathResult` (also the result of
  `TLandrixXmlXPathEvaluator.Evaluate`) has `NodeTree` (the tree of a
  node and its index there), `MapSize`, `MapKey`, `MapValue`,
  `ArraySize` and `ArrayMember`.
- The W3C XSLT test runner checks the raw result of an initial function
  (harness 15; 19 cases more pass).
- XSLT: `xsl:apply-templates` takes any items, also atomic values, maps,
  arrays and functions, with the built-in rules of XSLT 3.0 (section
  6.7), and so does the initial match selection
  (`SetInitialMatchSelectionXPath`); before, `XTTE0520`. Patterns match
  them (`.`, `.[. instance of xs:integer]`), also in
  `group-starting-with` and `group-ending-with` of `xsl:for-each-group`.
- XSLT: `union`, `intersect`, `except`, parentheses, XPath comments and
  the descendant and self axes in patterns, as XSLT 3.0 section 5.5
  has them.
- XSLT: `xsl:sequence` with a sequence constructor instead of `select`
  (`XTSE3185` for both).
- XSLT: `generate-id()` in `use-when` and static expressions;
  `system-property()` knows the properties of XSLT 3.0
  (`xsl:xpath-version`, `xsl:xsd-version`,
  `xsl:supports-higher-order-functions`,
  `xsl:supports-dynamic-evaluation`, `xsl:supports-streaming`,
  `xsl:supports-namespace-axis`); `Q{uri}name` and `Q{uri}*` in
  `xsl:strip-space` and `xsl:preserve-space`; `required="yes"` on the
  parameter of a stylesheet function.
- `ELandrixXmlXPathError` has `XPathCodeNamespace` and
  `XPathCodeLocalName`, the two parts of `XPathCode`; the constant
  `LandrixXmlXPathErrorNamespace` (the namespace of the W3C codes) and
  the function `LandrixXmlXPathErrorCodeName` (the `XPathCode` of a
  namespace URI and a local name).
- `xsl:evaluate` (XSLT 3.0 section 10.4, without streaming): `xpath`,
  `as`, `context-item`, `with-params`, `namespace-context`, `base-uri`,
  `schema-aware` (checked, changes nothing), `xsl:with-param` and
  `xsl:fallback`. Disabled by default: the new transformer property
  `AllowEvaluate` (default False) enables it; without it the
  instruction runs its `xsl:fallback` children or raises `XTDE3175`. A
  string it evaluates is code (it can read documents through the
  resolver, call the public functions of the stylesheet and, through
  `function-lookup()`, also the private ones and `key()`, `document()`,
  `system-property()` and the other functions of XSLT), so enable
  it only for stylesheets and inputs you trust. The target expression
  can call the XPath 3.1 functions, the public and final stylesheet
  functions, `format-date()`, `format-time()`, `format-dateTime()`,
  `format-number()`, `generate-id()`, `copy-of()` and `snapshot()`.
  Errors `XTDE3160`, `XTTE3165`, `XTTE3170`, `XTDE3175` and `XTTE3210`.
  Compiled target expressions are kept for the run (bounded).
  `element-available()` and
  `system-property('xsl:supports-dynamic-evaluation')` follow
  `AllowEvaluate` at run time and are true and `yes` in static
  expressions. Before, `xsl:evaluate` was rejected as unsupported.
- `xsl:merge` (XSLT 3.0 chapter 15, without streaming):
  `xsl:merge-source` (`name`, `for-each-item`, `for-each-source`,
  `select`, `sort-before-merge`, `use-accumulators`, `streamable`),
  `xsl:merge-key` (`select` or a sequence
  constructor, `order`, `data-type`, `case-order`, the codepoint
  collation), `xsl:merge-action` and the functions
  `current-merge-group()` and `current-merge-key()`. All input
  sequences are read before the first group is written; with
  `streamable="yes"` the selected items are snapshots (section 15.4).
  `current-merge-key()` gives `xs:untypedAtomic` key values as
  `xs:string`; the merge keys of an `xsl:merge` in an
  `xsl:merge-action` see the outer merge group and key; `xsl:merge`
  clears the current template rule (`xsl:next-match` inside is
  `XTDE0560`). In these four points the specification is followed, not
  Saxon (README, "XSLT: the specification, not Saxon"). Errors
  `XTSE2200`, `XTDE2210`, `XTDE2220`, `XTTE2230`, `XTSE3190`,
  `XTSE3195`, `XTSE3200`, `XTSE3470`, `XTDE3480`, `XTDE3490`,
  `XTSE3500` and `XTDE3510`. Not supported: another collation, `lang`
  on `xsl:merge-key`, `validation` other than `strip` and `preserve`,
  `type`. Before,
  `xsl:merge` was rejected as unsupported.
- Accumulators (XSLT 3.0 section 18.2, without streaming):
  `xsl:accumulator` and `xsl:accumulator-rule`, the functions
  `accumulator-before()` and `accumulator-after()`, `use-accumulators`
  on `xsl:mode` and `xsl:source-document` (which accumulators apply to
  the documents of the initial match selection and to a document read
  by `xsl:source-document`; `XTDE3362` for another one) and
  `copy-accumulators` on `xsl:copy-of`; `copy-of()` and `snapshot()`
  give copies with the accumulator values of their originals. The
  values for a tree are computed with the first call for one of its
  nodes, in one pass in document order. A dynamic error in a rule or
  in the initial value is raised by the calls for the values that
  depend on it (section 18.2.5: the value of the failing visit and
  those after it), not for the values before it (Saxon raises it for
  every node; README, "XSLT: the specification, not Saxon"). An
  accumulator belongs to its
  package. Errors `XTSE3300`, `XTSE3350`, `XTDE3340`, `XTDE3350`,
  `XTTE3360`, `XTDE3362` and `XTDE3400`. Before, `xsl:accumulator` was rejected as
  unsupported and `use-accumulators` naming an accumulator was
  `XTSE3300`.
- How an XSLT run starts (XSLT 3.0 section 2.3), new on
  `TLandrixXmlXsltTransformer`: `InitialFunction` with
  `AddFunctionArgument`, `AddFunctionArgumentTree`,
  `AddFunctionArgumentXPath` and `ClearFunctionArguments` (a public or
  final stylesheet function as the entry point, its result the
  principal result; `XTDE0041` if there is none), the parameters of the
  initial template or the initial mode with
  `SetInitialTemplateParameter`, `SetInitialTemplateParameterTree`,
  `SetInitialTemplateParameterXPath` (tunnel ones too) and
  `ClearInitialTemplateParameters` (a required one not supplied is
  `XTDE0700`), and the initial match selection with
  `SetInitialMatchSelectionXPath` and `ClearInitialMatchSelection`.
  With an initial function or a match selection the source document may
  be nil; conflicting entry points raise `xecInvalidArgument`. Before,
  an initial template could have no parameters (a required one was
  always `XTDE0060`).
- XSLT 3.0 output properties (section 26.1): `html-version` (the
  `xhtml` method writes XHTML5 for 5: the HTML5 void elements as
  `<br/>`, `<!DOCTYPE html>`, no prefixes for the XHTML, SVG and MathML
  namespaces; the `html` method takes 5 in any decimal form, SESU0013
  for another version but 4.0 and 4.01, which stay unsupported),
  `item-separator` with the `xml`, `html`, `xhtml` and `text` methods
  (the items of the result separated by the string, also `#absent`),
  `parameter-document` on `xsl:output` and `xsl:result-document`
  (serialization parameters from an `output:serialization-parameters`
  document; of several `xsl:output` declarations of one name the
  document of the highest import precedence, two different ones of one
  precedence are `XTSE1560` unless one of a higher precedence replaces
  them; not through `SetOutputProperty`), `build-tree="no"` with the
  tree methods, and the encodings UTF-16, UTF-16BE and UTF-16LE for
  the XSLT output (with `byte-order-mark`). Before, they were rejected
  as unsupported. `fn:serialize` with the `xhtml` method and
  `html-version` 5 (the default of the map form) writes XHTML5 instead
  of raising an unsupported error.
- `xsl:on-empty`, `xsl:on-non-empty` and `xsl:where-populated` (XSLT 3.0
  section 8.4): `xsl:on-empty` gives the result of its sequence
  constructor when the other instructions give only vacuous items (which
  are dropped then; it must be the last instruction apart from
  `xsl:fallback`, else `XTSE0010`),
  `xsl:on-non-empty` gives its result only when they give a non-vacuous
  item, `xsl:where-populated` drops the items deemed empty (elements and
  documents without children, empty attributes, comments and text,
  atomic values with an empty string value, empty maps).
  A sequence constructor
  without them runs as before; before, they were rejected as unsupported.
  Five places where Saxon applies these rules differently keep the
  specification (README, "XSLT: the specification, not Saxon").
- `xsl:try` and `xsl:catch` (XSLT 3.0 section 8.3): the output of a
  failed `xsl:try` is dropped and the first `xsl:catch` whose `errors`
  name tests match the error code runs instead, with the variables
  `err:code`, `err:description`, `err:value`, `err:module`,
  `err:line-number`, `err:column-number` and `err:additional`. Resource
  limits, unsupported features and errors of global variables read
  inside are not caught. `xsl:message terminate="yes"` can be caught
  (its message is `err:value`) and takes the `error-code` attribute.
  Before, it was rejected as unsupported.
- `xsl:context-item` and `xsl:global-context-item` (XSLT 3.0 sections
  10.1.1 and 3.5.6): the context item a template, the global variables
  and the initial template need (`use` required, optional or absent;
  `as` an item type, checked without conversion for a template).
  Errors `XTTE3090`, `XTTE0590`, `XTDE3086`, `XTSE3087`, `XTSE3088`,
  `XTSE3089`; white space before `xsl:context-item` is ignored also
  under `xml:space="preserve"`, as before `xsl:param`.
- `xsl:assert` (XSLT 3.0 section 23.2) and the transformer property
  `EnableAssertions` (default false: assertions do nothing). A failed
  assertion ends the run with `XTMM9001` or its `error-code`, as
  `xsl:message terminate="yes"` does; `xsl:try` can catch it.
- `xsl:fork` and `xsl:source-document` (XSLT 3.0 sections 16.1 and
  18.1), without streaming (also with `streamable="yes"`): `xsl:fork`
  runs its instructions in order, `xsl:source-document` reads the
  document of `href` and runs its content on it, without a current
  template rule. White space in
  `xsl:fork` is ignored also under `xml:space="preserve"`, as the
  specification says (Saxon rejects it; README, "XSLT: the
  specification, not Saxon").
  Before, they were rejected as unsupported.
- The W3C XSLT test runner enables assertions for the cases that depend
  on them (`enable_assertions`).
- `xsl:package` as the stylesheet itself (XSLT 3.0 section 3.5): `name`, `package-version` (its syntax is
  checked, `XTSE0020`) and `declared-modes` (every mode a template rule,
  `xsl:apply-templates` or `default-mode` names must then be declared
  with `xsl:mode` or accepted from a used package, `XTSE3085`). Templates, functions, variables,
  attribute sets and modes of a package are private unless their
  `visibility` or an `xsl:expose` says otherwise (`XTSE3010`,
  `XTSE3020`, `XTSE3022`, `XTSE3025`); only a public or final named
  template is an initial template (`XTDE0040`), only the unnamed mode,
  the default mode and a public or final mode (with
  `declared-modes="no"` also a mode a template rule names, unless
  `xsl:mode` or `xsl:expose` makes it private) is an
  initial mode (`XTDE0045`). An `xsl:stylesheet` keeps its rules (every
  named template can start a run, a mode declared private cannot unless
  it is the default mode or the unnamed mode).
- The transformer's `InitialMode` takes `#default` (the default mode)
  and `#unnamed` (the unnamed mode).
- `xsl:use-package` (XSLT 3.0 section 3.5.2) with the new class
  `TLandrixXmlXsltPackageLibrary` (`AddFile`, `AddStream`, `AddUtf8`,
  `Clear`, `Count`, `Names`, `Versions`, static parameters per package
  name and exact version with `SetStaticParameter`,
  `SetStaticParameterXPath` and `ClearStaticParameters`) and the
  stylesheet property `Packages`, set before loading; the stylesheet
  keeps nothing of the library after loading. The highest version in the
  `package-version` range is used (ranges and version order of section
  3.5.1; `XTSE3000` if none matches, `XTSE0020` for a range that is
  none). A used package is compiled as an instance of its own (one per
  package, also when several packages use it), with
  its own keys, decimal formats, output definitions, character maps,
  `xsl:strip-space`, unnamed mode and global context item; its global
  variables have no context item. Its public and final templates,
  functions, variables and attribute sets become private
  components of the using package, its global parameters public ones (`XTSE3050` for another component of
  the same kind and name, for a function also the same arity), the others are hidden
  (an abstract one unless an `xsl:accept` accepts it as abstract; see
  `xsl:accept` below). Also `XTSE3005` (a package that
  uses itself) and `XTSE3008` (`xsl:use-package` outside the principal
  module and the modules it includes). The parameters of library
  packages are set with `SetParameter` and listed in `ParameterNames`
  (once per name; not their static ones).
  Stylesheets that do not
  use packages compile and run as before.
- `xsl:accept` (XSLT 3.0 section 3.5.3.2): the visibility a component of
  a used package gets in the using package (public, private, final,
  abstract or hidden) by component kind and name, name test or function
  name with arity, the best match chosen as for `xsl:expose`. Components
  accepted with a visibility other than hidden become components of the
  using package with that visibility, which a package that uses it
  accepts in turn by the same rules (a component accepted as private is
  hidden there); an initial template can be one accepted as public or
  final; hidden components
  cannot be named and do not clash. Errors `XTSE3030` (a name that
  matches no component), `XTSE3032` (`component="*"` with a name),
  `XTSE3040` (a visibility the used one does not allow), `XTSE3050`,
  `XTSE3051` (a name also declared in the `xsl:override` of the same
  `xsl:use-package`) and `XTSE3080` (an
  abstract component accepted into the top-level package). Invoking an
  abstract component of a used package that nothing overrides is the
  dynamic error `XTDE3052` (before, it ran its empty body).
- `xsl:override` (XSLT 3.0 section 3.5.3.3): an `xsl:use-package` replaces
  named templates, functions, global variables and parameters and
  attribute sets of the used package (its own or ones it accepted). The
  package is then compiled as an instance of its own for that use, and
  its references to the component go to the override, also from the
  package the component was accepted from, and on to an override of the
  override further up; a component of the same name that is private or
  hidden in another package stays. The override is a component of the using package
  with its own `visibility` (private by default, a parameter public);
  the component replaced is not accepted. `xsl:original` refers to the
  component replaced (`xsl:call-template`, `use-attribute-sets`,
  function calls and references, `$xsl:original`; `function-name()` of
  `xsl:original#N` is the name of the function replaced);
  `fn:function-lookup` in the used package still finds the function
  replaced (unless it is abstract), not the override, as the W3C cases
  `function-lookup-005` and `-006` expect. Errors
  `XTSE0010`, `XTSE3055`, `XTSE3058`, `XTSE3060`, `XTSE3070` (the
  compatibility rules of section 3.5.3.3), `XTSE3075`, and `XTDE0640`
  for attribute sets that use each other across packages.
- Modes across packages (XSLT 3.0 section 3.5.4): a public or final
  named mode of a used package is applied in the using package under
  its name, with the used package's template rules and `xsl:mode`
  properties, and can be the initial mode when it is accepted as public
  or final. Template rules in `xsl:override` add rules to a public mode
  of the used package; they are tried before its rules whatever the
  import precedence and priority (through several packages the
  outermost first), and `xsl:next-match` goes on to them. Errors
  `XTSE3050` (an `xsl:mode` or a template rule outside `xsl:override`
  for an accepted mode, a mode accepted from two packages: a
  deliberate difference from Saxon, see the README), `XTSE3440`,
  `XTSE3460`, `XTSE3058` and `XTSE3060` for such rules; before, a
  template rule in `xsl:override` was rejected as unsupported and a
  mode of a used package could not be applied.
- The XSLT test cases in `tests/data/xslt` can use library packages
  (`NAME.packages`, passed to Saxon with `-lib`).
- The W3C XSLT test runner runs the cases whose stylesheet is a package
  and the cases that use library packages (harness 8: they go into a
  package library, whose names and versions come from the files; a case
  that needs another choice among versions than the highest is left
  out), unless the harness leaves them out for another reason, as
  before.
- The functions `copy-of()` and `snapshot()` (XSLT 3.0 sections 18.3 and
  18.4, without streaming): copies of nodes in new trees, for a snapshot
  with the ancestors (their namespaces and attributes, no other
  children); other items are returned as they are. An element that
  `copy-of()` copies with an `xml:base` of its own has that value as its
  base URI, a relative one resolved against the static base URI of the
  call; a snapshot of a node with a parent has the base URIs of the
  originals.
- `current-output-uri()` (XSLT 3.0 section 25.3.1): the base output URI
  or the URI of the `xsl:result-document` being evaluated; absent in
  stylesheet functions, inline functions, calls of a function item,
  global variables and parameters and patterns.
- `available-system-properties()` (XSLT 3.0 section 20.4.5) and
  `stream-available()` (section 18.1.3: true when the resource can be
  parsed up to the start tag of its first element; a later XML error
  does not count).
- `type-available()` (XSLT 2.0; XSLT 3.0 section 24.1.4) for the built-in
  types, also in `use-when`, and `unparsed-entity-uri()` and
  `unparsed-entity-public-id()` (XSLT 3.0 sections 20.4.2 and 20.4.3,
  one and two arguments; no DTD is read, so they give the zero-length
  string); before, these XSLT 1.0 and 2.0 functions were unknown.
- The XSLT test cases run with the base output URI
  `file:///out/NAME.out`.

### Changed

- An index out of range in `Kind`, `Node`, `TypeName` and
  `StringValueUtf8` of `TLandrixXmlXPathResult` raises `ELandrixXmlError`
  (`xecInvalidArgument`); before, it was not checked.
- **XSLT 3.0:** the XSLT units now are an XSLT 3.0 processor (without
  streaming and schema awareness, see the README), as Saxon is: one
  processor for every stylesheet, also for `version="2.0"`; only a
  version below 2.0 is backwards compatible. What a caller may notice:
  - `system-property('xsl:version')` is `3.0` (before `2.0`), and
    `element-available()` and `function-available()` are true for the
    XSLT 3.0 elements and functions the processor supports, so a
    stylesheet that asks takes its XSLT 3.0 branch;
  - a required parameter of the initial template without a value is
    `XTDE0700` in every stylesheet version (before `XTDE0060` below 3.0);
  - `xsl:apply-templates` to an atomic value runs the built-in rule
    (its text) instead of `XTTE0520`;
  - `xsl:result-document` works inside `xsl:attribute`, `xsl:comment`,
    `xsl:processing-instruction`, `xsl:value-of` and `xsl:message`;
    before, `XTDE1480`;
  - the regular expression of `xsl:analyze-string` may match a
    zero-length string; before, `XTDE1150`;
  - more static errors: the same name test in `xsl:strip-space` and
    `xsl:preserve-space` of one import precedence (`XTSE0270`; before,
    the later one won), `override` and `override-extension-function` of
    `xsl:function` that differ or are no yes/no value (`XTSE0020`),
    `xsl:fallback` in `xsl:analyze-string` before the matching elements
    (`XTSE0010`);
  - `xsl:array`, which is no element of XSLT 3.0, is an unknown
    instruction (`XTSE0010`, or its `xsl:fallback` in a stylesheet with
    a version above 3.0); before, it was rejected as unsupported.
- **Error codes of XSLT 3.0 instead of Saxon's** (change a caller that
  compares `XPathCode`, or a stylesheet that catches the old code):
  - an invalid computed `regex` of `xsl:analyze-string` is `XTDE1140`
    (before `FORX0002`), invalid computed `flags` are `XTDE1145` (before
    `FORX0001`);
  - an unknown computed `collation` of `xsl:for-each-group` is
    `XTDE1110` (before `FOCH0002`);
  - a global parameter without a value and a default whose declared type
    needs one is `XTDE0050`, static or not (before `XTDE0700`, which
    stays the code for template parameters);
  - a static variable whose value does not match its type is `XTTE0570`,
    a static parameter whose default does not match `XTTE0590` (before
    `XTDE0050`).
- XSLT: the copy of an element with a relative `xml:base` made by
  `xsl:copy-of` (at the top of a sequence, such as a variable with `as`)
  or by the built-in rule of `on-no-match="deep-copy"` has that value
  resolved once, against the static base URI of the `xsl:copy-of` (XSLT
  3.0 section 11.9.2) or, for the built-in rule, as in the original;
  before, as in Saxon, the relative value was applied twice
  (`.../sub/sub/`). The same for an element that `xsl:copy` makes and
  that gets a relative `xml:base` (the static base URI of the
  `xsl:copy`, section 11.9.1), and for `on-no-match="shallow-copy"`.
- XSLT: four more points follow the specification instead of Saxon
  (README, "XSLT: the specification, not Saxon"):
  - `current-grouping-key()` gives a key taken from a node as
    `xs:string` (XSLT 3.0 section 14.2.2; before `xs:untypedAtomic`, so
    a comparison such as `current-grouping-key() = 5` now needs
    `xs:integer(current-grouping-key())` or `number()`);
  - a template called from an `xsl:attribute-set` or an `xsl:key` no
    longer receives the tunnel parameters of the calling template
    (section 10.1.3);
  - `mode="#current"` in the content of an `xsl:sort` is the unnamed mode
    (section 6.6);
  - white space in `xsl:mode` under `xml:space="preserve"` is removed
    (section 4.3); before, `XTSE0260`.
- The `html` output method writes elements in the SVG and MathML
  namespaces without their prefix, with the namespace as the default one
  (`<svg xmlns="http://www.w3.org/2000/svg">`), as Saxon does; before,
  only for the XHTML namespace.
- XSLT: a function item such as `current-group#0`, also one found by
  `function-lookup()` or made by a partial application, sees no current
  group, merge group, merge key or output URI when it is called (XSLT
  3.0 section 5.3.4). `current-group#0` and `current-grouping-key#0` no
  longer fail where they are written, only when they are called.
- XPath, also in XSLT and Schematron (profile `xppSaxon`): some values
  follow the specification instead of Saxon, as the profile `xppXPath20`
  did already: an `xs:double` or `xs:float` from 2^63 on becomes the
  `xs:integer` of exactly its value; text and `xs:decimal` values become
  the nearest `xs:float`, rounded once (so `round` of an `xs:float` does
  too); `seconds-from-dateTime` and
  `seconds-from-time` give all digits instead of microseconds; with the
  flag `i` a character before a closing hyphen of a character class
  (`[a-]`) matches its case variants too.
- The W3C XSLT test runner leaves out the 1,119 cases for processors
  older than XSLT 3.0 (harness 14).
- **Breaking for callers that compare error codes of their own:**
  `XPathCode` of `ELandrixXmlXPathError` (and `ELandrixXmlXsltError`) is
  the EQName `Q{uri}local` for an error code outside the namespace of
  the W3C codes (`Q{}local` for one in no namespace), which `fn:error`,
  `xsl:message` and `xsl:assert` with `error-code` raise; before, it was
  the local name alone. Compare with `XPathCodeLocalName` or
  `LandrixXmlXPathErrorCodeName`. The namespace is no longer repeated in
  the text of `Message`, which is always `XPathCode`, a colon, a space
  and the text. W3C codes are unchanged, except that `fn:error` no
  longer names their namespace in the message. `ErrorCode` of a
  Schematron result and the error comment in the SVRL follow.
- XSLT: a call of an unknown function (or with an unknown number of
  arguments) in backwards compatible processing is an error only when it
  is evaluated (`XTDE1425`); before, the stylesheet did not load
  (`XPST0017`), also with a `function-available()` test around the call.
- XSLT: more static errors: a template or global parameter with
  `required="yes"` and a `select` attribute or content (`XTSE0010`), an
  `xsl:param` of a function after another instruction (`XTSE0010`), a
  pattern of `.` in parentheses, such as `(.[1])` or `(. | a)`
  (`XTSE0340`); `xsl:include` and `xsl:import` that are not top-level
  are `XTSE0170` and `XTSE0190` (before `XTSE0010`).
- XSLT: a document read with `doc()`, `document()`, `xsl:source-document`
  or `xsl:merge` and written by `xsl:result-document` under the same
  absolute URI in one run is `XTDE1500`, in either order; after it is
  written, `doc-available()` is false for it. Not checked: text
  resources (`unparsed-text()`, `json-doc()`), parameter documents, the
  source document and the stylesheet modules. Before, both orders ran.
- XSLT: `document()` with an attribute, text or other
  leaf node without a parent, which has no base URI, and a relative
  reference is `XTDE1162` (before, resolved against the stylesheet).
- XSLT: a pattern that starts with a variable reference (`$v`,
  `$v/c`) matches the variable's nodes also in a tree without a
  document node (an element of a variable with `as`); before, such a
  node never matched. An attribute value template may have an empty
  expression (only white space and comments, XSLT 3.0 5.6.1): a
  zero-length string, as in a text value template; before, `XPST0003`.
  `stable` of `xsl:sort` and `override` of `xsl:function` take the XSLT
  3.0 values `true`, `false`, `1` and `0`; before, `XTSE0020` (or
  `XTDE0030` for `stable` as an attribute value template).
  `required="true"` and `required="1"` make a parameter of a template
  or a global parameter required; before, only `yes` did there (static
  parameters took all three already; another value than the six is
  `XTSE0020` now).
- The W3C XSLT test runner starts `xsl:initial-template` for every case
  without a source document and another entry point, also in an XSLT
  1.0 or 2.0 case, and passes the initial function, the initial
  template and mode parameters and the initial match selection
  (harness 10).
- The `xhtml` output method (XHTML 1.0) writes an empty `embed`
  element in the XHTML namespace as `<embed />`, as Saxon does; before,
  as `<embed></embed>`.
- `function-available()` in `use-when` answers false for `current()`,
  `current-group()`, `current-grouping-key()`, `key()`, `regex-group()`
  and `document()` (one and two arguments), as Saxon does; before, it
  answered true for them except `document#2`.
- An initial mode without a source document, an initial template and an
  initial match selection is the error `XTDE0044` (before `XTDE0040`, as
  for no initial template).
- `package-version` on `xsl:stylesheet` is `XTSE0090` (it belongs to
  `xsl:package`; before, it was ignored); a `visibility` value other
  than public, private, final and abstract (for `xsl:accept` also
  hidden) is `XTSE0020`; an abstract
  component in a stylesheet is `XTSE3080`; `xsl:expose` outside a
  package is `XTSE0010`; `visibility` on a template without a name is
  `XTSE0500`.

### Fixed

- XSLT: the declarations of one decimal format are checked together:
  a conflict (`XTSE1290`) that a declaration of higher import precedence
  overrides is no error, and a character with two roles (`XTSE1300`) is
  found when the attributes come from several declarations or is gone
  when a later one changes it.
- XSLT: `document-uri()` of a document read with `doc()` or `document()`
  gives its URI; before, the empty sequence.
- XSLT: `xsl:namespace` whose computed URI is white space only writes no
  namespace node; before, `XTDE0930` (which a literal one still is).
- XSLT: `err:code` and `err:description` in `xsl:catch` keep characters
  outside the code page on Delphi 6 and 7 for the errors of `fn:error`
  and `xsl:message`.
- XSLT: a static variable or parameter of atomic values has the same
  value when the stylesheet runs as in `use-when` and static
  expressions; before, it was evaluated again, so that
  `function-lookup()` could find a stylesheet function in it.
- `ParameterRequired` of `TLandrixXmlXsltStylesheet` is true also for a
  global parameter that is implicitly mandatory: without a default value
  and with a declared type that does not allow the empty sequence (XSLT
  3.0 section 9.2.2; the run raised `XTDE0050` or, before, `XTDE0700`
  for it already).
- `TransformToUtf8` and `SerializeToUtf8` with the `json` or `adaptive`
  method and an encoding other than UTF-8: characters the encoding lacks
  are written as they are, and the XML declaration of a node names UTF-8;
  before, they were escaped for that encoding or an error.

## Releases

- [0.6.3](docs/changelog/0.6.3.md) - 2026-12-20
- [0.6.2](docs/changelog/0.6.2.md) - 2026-12-20
- [0.6.1](docs/changelog/0.6.1.md) - 2026-12-05
- [0.6.0](docs/changelog/0.6.0.md) - 2026-12-03
- [0.5.1](docs/changelog/0.5.1.md) - 2026-11-23
- [0.5.0](docs/changelog/0.5.0.md) - 2026-11-17
- [0.4.0](docs/changelog/0.4.0.md) - 2026-11-12
- [0.3.0](docs/changelog/0.3.0.md) - 2026-11-10
- [0.2.0](docs/changelog/0.2.0.md) - 2026-10-15
- [0.1.0](docs/changelog/0.1.0.md) - 2026-10-15

[Unreleased]: https://github.com/landrix/LandrixXML-for-Pascal/compare/v0.6.3...HEAD
