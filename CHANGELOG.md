# Changelog

All notable changes to this project are documented here: the changes
since the last release in this file, each release in a file of its own
under [docs/changelog](docs/changelog) (moved there when it is released).
The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [Unreleased]

### Added

- XPath 3.1 map and array syntax in the `xppSaxon` profile (also XSLT
  and Schematron): the map constructor `map { K : V, ... }` (a key is one
  atomic value, XPTY0004 otherwise; a duplicate key XQDY0137), the array
  constructors `[E, ...]` and `array { E }`, and the lookup operator
  `E?K` and `?K` with a name, an integer, a parenthesized expression or
  `*` as the key (XPTY0004 on other items, FOAY0001 outside an array).
  A lookup may follow an axis step as in Saxon. `map`, `array` and the
  other names XPath 3.1 reserves are no function names in calls
  (XPST0003). Map keys of `xs:date` and the Gregorian types with time
  zones compare on the time line (op:same-key), where Saxon ignores the
  offset (README list "XSLT: the specification, not Saxon").
  In the Saxon profile 19,258 of 20,768 QT3 cases pass (was 18,998).
- Typed map and array tests in the `xppSaxon` profile (also XSLT `as`
  attributes): `map(K, V)` and `array(T)` in `instance of`, `treat as`
  and declared types match by their keys, values and members, nothing
  converted (no promotion or cast inside). A value that does not match
  makes `instance of` false, `treat as` XPDY0050, and a declared
  parameter, variable or result XPTY0004 or the XSLT type error of the
  declaration; maps and arrays match typed
  function tests through their signatures `function(xs:anyAtomicType)
  as V?` and `function(xs:integer) as X`, and function coercion wraps
  one that does not match (it stays a map or array when it matches, as
  Saxon). The subtype rules of maps and arrays compare declared types.
  These tests raised an unsupported error (FOER0000) before. One place
  follows XPath 3.1 instead of Saxon (README list, mark
  `array-function-subtype`). In XPath 1.0 compatibility mode a key of a
  map constructor takes the first item of its value, as Saxon (it was
  XPTY0004).
  In the Saxon profile 19,303 of 20,768 QT3 cases pass (was 19,258).
- The functions of the map namespace (F&O 3.1 section 17.1,
  `http://www.w3.org/2005/xpath-functions/map`) in the `xppSaxon`
  profile (also XSLT and Schematron): `map:merge` (one or two arguments;
  the option `duplicates` with `reject` (FOJS0003), `use-first`,
  `use-last`, `use-any` and `combine`, another value FOJS0005; a map or
  function item as the value raises FOTY0013, where Saxon reports
  XPTY0117, README list "XSLT: the specification, not Saxon"),
  `map:size`, `map:keys`, `map:contains`, `map:get`, `map:find` (through
  nested maps and arrays), `map:put`, `map:remove` (a sequence of keys),
  `map:entry` and `map:for-each`, with their signatures for named
  function references, `function-lookup` and `function-available`. The
  operations keep the map they work on: `map:put` and `map:remove` share
  the unchanged entries, and `map:merge` of many maps builds the result
  once, so building a map of 100,000 entries one `map:put` or one map at
  a time takes linear time. The order of the entries (see maps above):
  `map:put` of an existing key keeps its place, a new key comes last,
  `map:merge` keeps the place where a key occurs first.
  In the Saxon profile 19,553 of 20,768 QT3 cases pass (was 19,303).
- The functions of the array namespace (F&O 3.1 section 17.3,
  `http://www.w3.org/2005/xpath-functions/array`) in the `xppSaxon`
  profile (also XSLT and Schematron): `array:size`, `array:get`,
  `array:put`, `array:append`, `array:subarray`, `array:remove` (a
  sequence of positions), `array:insert-before`, `array:head`,
  `array:tail`, `array:reverse`, `array:join`, `array:flatten`,
  `array:for-each`, `array:filter` (the callback's result converted to
  one `xs:boolean`: an `xs:untypedAtomic` cast, FORG0001 if it is no
  boolean, XPTY0004 for anything but one boolean), `array:fold-left`,
  `array:fold-right`, `array:for-each-pair` and `array:sort`, with their
  signatures for named function references, `function-lookup` and
  `function-available`; FOAY0001 for a position outside the array,
  FOAY0002 for a negative length. A key function of `array:sort` that
  returns a map or a function item that is no array (neither can be
  atomized) raises FOTY0013 as for `sort`, where Saxon reports XPTY0117
  (README list "XSLT: the specification, not Saxon", mark
  `sort-key-function`). Arithmetic atomizes an array operand to its
  members, so `data((2, [()])) * 2` is 4, where Saxon gives the empty
  sequence (same list, mark `arith-atomized-array`). `array:flatten`
  and the atomization of arrays read an array shared within their
  argument once. Arrays built with more than 32 members (or
  64 items) live in a persistent vector: `array:put`, `array:append` and
  changes near the end copy one path, parts share the vector, so an
  array of 100,000 members built by `array:append` in `fold-left`
  takes linear time; an insertion or removal in the middle and most
  joins rebuild the member references (README).
  In the Saxon profile 19,761 of 20,768 QT3 cases pass (was 19,553).
- JSON input and text resources in the `xppSaxon` profile (also XSLT
  and Schematron): `parse-json` (one or two arguments; the options
  `liberal`, `duplicates` with `use-first`, `use-last` or `reject`
  (FOJS0003), `escape` and `fallback`, a wrong value FOJS0005 or
  XPTY0004; FOJS0001 with the character position), read by one
  tokenizer without recursion, so a nesting of 100,000 levels and texts
  of any length take linear time; `json-doc`, `unparsed-text`,
  `unparsed-text-lines` and `unparsed-text-available` with one or two
  arguments, with their signatures for named function references,
  `function-lookup` and `function-available`. The evaluator reads no
  file and no network: `TLandrixXmlXPathEvaluator.AddTextResource(Uri,
  Bytes, Encoding)` gives a URI its bytes (the URI as written, the last
  call wins, Encoding the encoding the resource is known to have); any
  other URI raises FOUT1170. The bytes are decoded as F&O 3.1 section
  14.6.1 says (UTF-8, UTF-16, UTF-32, ISO-8859-1 and their aliases;
  another encoding FOUT1190); a query is part of the URI, a fragment or
  an invalid URI raises FOUT1170. In XSLT these functions read through the resolver, relative
  to the stylesheet module, and decode as the evaluator does;
  `unparsed-text-lines` and `json-doc` are new there. Three places follow F&O 3.1
  instead of Saxon (README list "XSLT: the specification, not Saxon",
  marks `json-escape-supplementary`, `json-doc-encoding`,
  `unparsed-text-zero-bytes`). The QT3 runner registers the text
  resources of the test catalog and the files of a test set's folder a
  case names.
  In the Saxon profile 20,094 of 20,896 QT3 cases pass (was 19,761 of
  20,768; the cases with text resources are applicable now).
- `json-to-xml` and `xml-to-json` in the `xppSaxon` profile (also XSLT
  and Schematron), each with one or two arguments, with their
  signatures for named function references, `function-lookup` and
  `function-available`. `json-to-xml` reads JSON with the `parse-json`
  tokenizer and options (`duplicates` `retain`, `reject` or
  `use-first`; `validate` true raises FOJS0004) into the XML
  representation of F&O 3.1 section 17.4.2; `xml-to-json` writes it
  back (the option `indent`), FOJS0006 for input that is not valid
  against the schema of F&O 3.1 section C.2, FOJS0007 for a bad escape.
  Neither recurses: a nesting of 100,000 levels and 100,000 keys take
  linear time. Four places follow F&O 3.1 instead of Saxon (README
  list "XSLT: the specification, not Saxon", marks
  `xml-to-json-node-kind`, `xml-to-json-schema`,
  `xml-to-json-key-escapes`, `json-to-xml-signature`;
  `json-escape-supplementary` now covers
  `json-to-xml` too; the schema constraint `unique-key-2` is in
  `xml-to-json-schema`). With `duplicates` `use-first` the value of a
  later duplicate key is only checked for its syntax, the `fallback`
  function is not called for it (in `parse-json` and `json-doc` too;
  an object value keeps its own key there, mark
  `json-use-first-nested`). The document `json-to-xml` returns has the
  static base URI of the expression as its base URI (also in
  `use-when`). In
  XPath 1.0 compatibility mode an empty node selection is the string
  "" for it (FOJS0001), as for `parse-xml`.
  In the Saxon profile 20,253 of 20,950 QT3 cases pass (was 20,094).
- `serialize` with an options map and the `json` output method in the
  `xppSaxon` profile (also XSLT and Schematron). Each entry of the map is
  converted to the type of its parameter (XPTY0004), a value the
  serialization rules do not allow is SEPM0016, the empty sequence
  gives the default, unknown keys are ignored; the element form shares
  the same parameters and now also takes `allow-duplicate-names`,
  `json-node-output-method` and the method `json` (SEPM0017 for invalid
  values). The `json` method writes maps, arrays, atomic values and
  nodes (by `json-node-output-method`) without recursion (100,000 levels
  of nesting and 100,000 entries are tested). `indent` puts short
  containers on one line as Saxon does; SERE0020, SERE0021, SERE0022,
  SERE0023, SENR0001, SESU0011 and SERE0008 as Serialization 3.1 says.
  Doubles are written as Saxon writes them (`1.0E18`, `0.0E0`); the
  encodings UTF-8, UTF-16, US-ASCII and ISO-8859-1. Both forms now check
  an encoding (printable ASCII: SEPM0016 or SEPM0017; one the method does
  not write: SESU0007, was FOER0000; UTF-16 with the other methods stays
  unsupported) and a media type (no charset parameter, quoted values
  respected, comments skipped, a malformed one rejected); an XML `version` other than 1.0 is
  SESU0013 (was FOER0000; 1.1 too, XML 1.1 output is not written), in
  the map form one that is no VersionNum SEPM0016; `html-version`
  is 5 by default in the map form (the `html` method writes HTML5, a
  requested HTML version other than 5 is SESU0013, was FOER0000; the
  `xhtml` method with `html-version` 5 is not supported, in the element
  form `html-version` below 5 now writes XHTML 1); the element form is
  checked against the schema of Serialization 3.1 appendix B (a
  parameter element and a `character-map` must be empty, `Q{ }json`
  names the json method, an encoding is a name of the schema,
  `doctype-public` is collapsed as xs:token, no attribute in the
  serialization namespace). The output of the `json` method is limited
  to 1 GB (beyond it a limit error, FOER0000).
  Seven places follow the specifications instead of Saxon (README list
  "XSLT: the specification, not Saxon", marks `serialize-map-empty`,
  `serialize-map-codes`, `serialize-map-indent`,
  `serialize-map-html-version`, `json-mapped-encoding`,
  `json-encoding-check`, `serialize-params-schema`).
  In the Saxon profile 20,302 of 20,950 QT3 cases pass (was 20,253).
- The `adaptive` output method of `serialize` (Serialization 3.1
  section 10; map and element form, `xppSaxon` profile): maps and arrays
  without recursion (100,000 levels are tested; element nodes go through
  the `xml` method and its stack limit), strings quoted, booleans
  `true()`/`false()`, integers and decimals as `fn:string` writes them,
  doubles `1.0e0` (shortest form that reads back), other atomic values
  `xs:TYPE("value")`, QNames
  `Q{uri}local`, arrays, maps, function items `name#arity`, nodes with
  the `xml` method; `item-separator` (newline by default), character
  maps, normalization and `byte-order-mark`. Was an unsupported error.
- `suppress-indentation` for the `xml`, `html` and `xhtml` methods: in
  `serialize` (map: `xs:QName*`; element form: names, SEPM0017 for an
  undeclared prefix), on `xsl:output` (the union of every one, XTSE0020
  for a bad name) and on `xsl:result-document` (an attribute value
  template added to the output definition's, XTDE0030 at run time);
  `TLandrixXmlXsltTransformer.SetOutputProperty` takes it as Clark
  names. Was an unsupported error.
  Six places follow the specification instead of Saxon (README list
  "XSLT: the specification, not Saxon", marks `adaptive-attribute`,
  `adaptive-normalization`, `adaptive-byte-order-mark`,
  `serialize-item-separator-absent`, `suppress-indentation-xhtml`,
  `suppress-indentation-comment`). A character map of the `xml`,
  `xhtml` and `html` methods is looked up by binary search (was linear
  per character), and `serialize` stops at 1 GB of output (after the
  conversion from ISO-8859-1 too) with a limit error (FOER0000), also
  for a character map that writes long strings in an attribute value;
  the output of a stylesheet to a stream has no such limit.
  The QT3 runner declares the `map` and `array` prefixes for the
  assertions. In the Saxon profile 20,339 of 20,950 QT3 cases pass (was
  20,302).
- `random-number-generator` with no argument or a seed (`xppSaxon`
  profile, also XSLT): the map of F&O 3.1 section 4.9.1 with `number`,
  `next` and `permute`. `xoshiro128**` in integer arithmetic, seeded with
  a hash of the seed's exact type and value: the same numbers on every
  compiler and target, and the same generator for identical seeds (`-0`
  and `0`, QNames by expanded name, dates and times by their instant, a
  value without a time zone in the implicit one, as `eq`); some
  distinct `xs:time` seeds share one. Without a seed (or with the empty
  sequence) the instant of `current-dateTime()` is the seed, the same
  for an evaluator until `CurrentDateTime` is set or cleared (or
  `ImplicitTimeZone` is set while the clock has no time zone). Both
  forms read the dynamic context, so their references and inline
  functions that call them are bound to their evaluator as
  `current-dateTime#0`. `permute` is linear and
  keeps node identity, a chain of `next` calls neither recurses nor
  grows; both count towards `MaxDepth`. Was an unknown
  function (XPST0017). In the Saxon profile 20,382 of 20,950 QT3 cases
  pass (was 20,339; 40 of `fn-random-number-generator`, 3 of
  `fn-function-lookup`).
- `TLandrixXmlXPathStaticContext.BaseUri`: the static base URI (default
  '': none), bound when an expression is compiled and kept by its
  function items wherever they are called. `static-base-uri()` returns
  it, `resolve-uri` with one argument resolves against it (FONS0005
  without one), and the documents of `parse-xml`, `parse-xml-fragment`
  and `json-to-xml` have it as their base URI. The value is not checked
  (with a relative one, `resolve-uri` of a relative reference raises
  FORG0002). The XSLT units
  set it for every expression (the module's URI with `xml:base` applied). The QT3 runner
  gives each case the static base URI of its environment (else the URI
  of its test set file): 6 more cases pass in the XPath 2.0 profile
  (15,132 of 15,157).
- Maps, arrays and the JSON functions across XSLT and Schematron, with
  Saxon cases: map and array types in `as` of variables, parameters
  (also tunnel and stylesheet parameters set with `SetParameterXPath`),
  templates and functions, arrays in result trees and atomized values
  (their members, flattened), maps raising `XTDE0450`, `SENR0001` or
  `FOTY0013` as function items do, the map, array and JSON functions,
  `serialize` with a map and `random-number-generator` in stylesheets,
  `use-when` and rules. At the top of `xsl:message` a map is written as
  `map(*)`, an array as its members.
- XSLT 3.0 `xsl:copy select`: the item it selects is copied and is the
  focus of the content, without a current template rule (`xsl:next-match`
  and `xsl:apply-imports` there are `XTDE0560`); none gives nothing, more
  than one is `XTTE3180`. The attribute was accepted and ignored before.
- The W3C XSLT runner also runs the XSLT 3.0 sets `json-to-xml` and
  `xml-to-json` plus 34 cases of other sets about maps, arrays, JSON and
  `xsl:copy select`; 5,624 of 5,924 applicable cases pass (was 5,462 of
  5,761).

### Changed

- `tools/xslt-crosscheck.py --config zugferd` runs the ZUGFeRD 2.6
  (Factur-X 1.10) validator configuration 2027-01-04 (was 2.5.2). A
  document whose file name holds other characters than letters, digits,
  `.`, `-` and `_` (a space, for example) is checked as a copy with
  those characters replaced by `_`; such a document ended in "no input".
  The report inputs and outputs of the `--local` documents go to a
  folder of their own (`local/` in the work folder; the verdicts name
  them `local/NAME`), and document names that differ only in case are
  refused like equal ones.
- XSLT `parse-xml()` and `parse-xml-fragment()`: the document they
  return has the static base URI of the expression (the module's, or
  the one `xml:base` gives) as its base URI, as F&O 3.1 says; it had
  none.
- A tree that `parse-xml`, `parse-xml-fragment`, `analyze-string` or
  `json-to-xml` makes and the evaluator can no longer number (too many
  nodes) raises FOER0000 with `xecLimit`; it lost `xecLimit`.
- XSLT `unparsed-text()` and `unparsed-text-available()` decode as the
  XPath evaluator does: UTF-32 is read too, and an encoding they do not
  support raises FOUT1190 as F&O 3.1 says (it raised an unsupported
  error); `unparsed-text-available()` is false for it, as before.
  A URI with a query is passed to the resolver (the catalog may have
  it; the default resolver reads no file for it), an invalid percent
  escape raises FOUT1170, and a resolver stream that fails to read gives
  FOUT1170 (false for `unparsed-text-available()`).
- XSLT `document()`: a map, an array or another function item in the
  first argument raises FOTY0014 when it is reached (the string value of
  the item), as Saxon; it was FOTY0013 for function items.
- The item kinds `xikMap` and `xikArray` are new in
  `TLandrixXmlXPathItemKind` (appended after `xikFunction`) and members of
  `LandrixXmlXPathFunctionItemKinds`: maps and arrays of XPath 3.1 are
  function items, neither nodes nor atomic values (code that handles every
  item kind needs them). `TLandrixXmlXPathResult.TypeName` gives `map(*)`
  and `array(*)`, `StringValueUtf8` raises FOTY0014 and `AsBoolean`
  FORG0006 for them. The evaluator stores them (immutable, shared
  between versions), atomizes an array to its members (a map raises
  FOTY0013, also as simple content), compares them in `deep-equal`, calls
  them as functions of one argument and flattens arrays in serialization
  and in XSLT and Schematron content (a map raises SENR0001 or XTDE0450).

### Fixed

- XSLT `composite="yes"` on `xsl:key` and `xsl:for-each-group` is
  rejected as unsupported when the stylesheet is loaded (it was ignored,
  so the key values were matched and grouped one by one); with
  `group-starting-with` or `group-ending-with` it is `XTSE1090`, as in
  Saxon.
- XSLT `xsl:copy-of copy-namespaces="no"` of an array: the nodes among
  its members keep their namespaces, as in Saxon (the array is passed on
  as it is).
- XSLT backwards compatible processing (`xsl:value-of`, attribute value
  templates): the first item, if an array, is atomized as a whole, so a
  map or function item among its members is `FOTY0013`, as in Saxon (only
  its first member was looked at).
- XSLT: `FOTY0013` from atomizing a map or function item (also inside an
  array) while converting a parameter, variable, template or function
  result or `xsl:next-iteration` parameter to its declared type keeps its
  code, as in Saxon (it became `XTTE0590`, `XTTE0570`, `XTTE0505` or
  `XTTE0780`).
- XSLT `json-doc()` in XPath 1.0 compatibility mode: options that are no
  map are `XPTY0004` also when the URI is the empty sequence.
- XSLT forwards compatible processing: an `xsl:` attribute that a literal
  result element does not have is ignored with its value, as in Saxon
  (`xsl:input-type-annotations` there was rejected as unsupported).
- XSLT `document()`, `doc()`, `doc-available()`, `unparsed-text()`,
  `unparsed-text-lines()`, `unparsed-text-available()` and `json-doc()`
  follow one rule: one result per exact call (base URI and reference as
  given), and a resource read is shared by every call of the same kind
  (documents or text) the resolver answers with the same URI. A call asks the resolver unless the same
  call was made before; a call it does not answer, a read or parse
  failure and a resource with an empty URI stand for that call only.
  The text functions read the resource anew on every call, so a resolver
  giving other content made them unstable. The document functions
  looked a document up by the reference resolved against the base URI
  before asking the resolver: a document read under one spelling
  answered another one the resolver would refuse or map to another
  resource (without a base URI, `a.xml` and `../a.xml` were one
  document), and a document that was not well-formed was kept under the
  resolver's URI, so another call reaching a well-formed one there did
  not get it. A text resource read is now kept in memory until the end
  of the run, as documents are.
- `TLandrixXmlXsltTransformer.SetOutputProperty` raises
  `xecInvalidArgument` for a `cdata-section-elements` or
  `suppress-indentation` value that is no list of Clark names as the
  serializer reads it: names separated by spaces, each an NCName, after
  a namespace URI in braces (not empty, no brace; spaces allowed) or not
  (it was stored and had no effect).
- `TransformToUtf8` and `SerializeToUtf8` of the XSLT processor stop
  at 1 GB of output with a limit error (`xecLimit`), as `serialize`
  does; on 64-bit targets an output beyond 2 GB came back cut off or
  empty without an error.
- `serialize` with an `output:serialization-parameters` element: text
  other than white space and an attribute of the serialization namespace
  on that element are SEPM0017; white space inside `media-type` is
  collapsed (xs:token); a malformed `media-type` or one with a charset
  parameter is SEPM0016 (was SEPM0017), as in the map form. In XPath 1.0
  compatibility mode the second argument may be a sequence (its first
  item counts), as Saxon does.
- `deep-equal` compares the values of two maps with the second map's
  value first, so a function item in them raises FOTY0015 or gives false
  as in Saxon; maps and arrays shared within the compared values are
  compared once (a structure of shared members took exponential time).
- The HTML and XHTML output with `indent` no longer applies the
  character map to a character that only `normalization-form` makes
  (the character map comes first, as without `indent`).
- XSLT `inherit-namespaces` (of `xsl:copy`, `xsl:element` and literal
  result elements): `false` and `0` are rejected as unsupported as `no`
  is (they were accepted and namespaces were inherited); a value that is
  no boolean is `XTSE0020`. Where the attribute does not count (a
  user-defined data element, an XSLT element in forwards compatible
  processing) it is ignored, as by Saxon (`no` there was rejected).
- `cdata-section-elements` with an element whose namespace URI holds a
  space (XSLT `xsl:output` and `serialize`): the name was split at the
  spaces, so the element itself got no CDATA section and an element in
  no namespace named like a part of the URI got one.
- Every call that makes nodes makes new ones, as in Saxon: the
  evaluator kept the value of a part of an expression that depends on
  neither the focus nor a local variable and returned the same nodes
  again (also in a later evaluation of the expression), and it evaluated
  the value of a step `a[@id = value]` once for all children. This hit
  `parse-xml()`, `parse-xml-fragment()`, `analyze-string()` and
  `json-to-xml()` with constant arguments (`(., .) ! parse-xml('<x/>')`
  gave the same document twice), and user functions that make nodes: an
  `xsl:function` with a literal result element, a temporary tree or one
  of those calls, a Schematron function, a host function, a function
  item. A call of a built-in function that is nondeterministic in its
  signature is never kept; a part whose evaluation made a new tree (any
  tree the evaluator numbers) or called a user function flagged
  `xffVolatile` (also through a function item in a variable) is not
  kept. Such a key value, and one the index cannot answer (a number),
  is used for the first child only and evaluated as usual for the
  others, once per child as without the index (it was evaluated once
  more and thrown away); the next evaluation of the step tries the
  index again (a variable or document read for the first time makes a
  tree only once). A variable still keeps its value (`let $d :=
  parse-xml('<x/>') return $d is $d` is true).
- Reading a value of a map or a member of a large array (`$m?key`,
  `map:get`, `$m(key)`, `array:get`, `$a(n)`, `$a?n`) copied the whole
  value each time; it is shared now, so a loop over a large value takes
  linear time (a lookup of several keys or `?*` still copies the values
  into one sequence). `array:sort` without a key function no longer
  copies every member for its key, and `map:merge` with `use-last` no
  longer copies and reads each value it replaces, also when the first
  map is much larger than the others (many maps with one shared large
  value took quadratic time).
- A map built of more than 2^28 entries (`map:merge`, a map constructor,
  `parse-json`) raises FOER0000 with `xecLimit`; the size of its table
  overflowed and the build did not end.
- XSLT patterns: a predicate whose number comes from the context item
  inside an array constructor (`a[p][xs:integer(@n) ! data([.])]`)
  counts as one that may use the position, so after an error in an
  earlier predicate a later sibling is not taken as the first, as in
  Saxon.
- `AddTextResource` changes the dynamic context, as `AddDocument` does:
  a function item that took it (`unparsed-text#1`, `json-doc#1`) raises
  FOER0000 afterwards instead of reading the new resource.
- `serialize()` with the json method and `indent`: a map with an empty
  value (`null`) stays on one line where it fits, as in Saxon.
- `parse-json()`, `json-doc()` and `json-to-xml()` raise FOER0000 with
  `xecLimit` when the value they parse does not fit into memory (a very
  deep nesting in a 32-bit process); it was an `EOutOfMemory`. This
  covers the parsing only: reading and decoding the text resource of
  `json-doc()` may still raise `EOutOfMemory`.
- `BindString` refuses a string that is no UTF-8 (`ELandrixXmlError`,
  `xecInvalidUnicode`). The json output method writes a byte that is no
  UTF-8 in a string bound otherwise as U+FFFD (escaped where the
  encoding lacks it), also with `normalization-form` (was
  `xecInvalidUnicode`) and in a string of the character map (SERE0008
  where the encoding lacks U+FFFD); it wrote the byte as it was, also
  into US-ASCII output.
- `BindValue`, `EvaluateInFocus` and `LandrixXmlXPathMakeMap` copy the
  caller's sequence, so a later write by the caller to its items cannot
  change a bound value or a map.
- A decoded text resource of exactly 2^31 - 1 bytes raises the limit
  error FOER0000 as a longer one does (`unparsed-text-available` gave
  true for it).

## Releases

- [0.6.1](docs/changelog/0.6.1.md) - 2026-12-05
- [0.6.0](docs/changelog/0.6.0.md) - 2026-12-03
- [0.5.1](docs/changelog/0.5.1.md) - 2026-11-23
- [0.5.0](docs/changelog/0.5.0.md) - 2026-11-17
- [0.4.0](docs/changelog/0.4.0.md) - 2026-11-12
- [0.3.0](docs/changelog/0.3.0.md) - 2026-11-10
- [0.2.0](docs/changelog/0.2.0.md) - 2026-10-15
- [0.1.0](docs/changelog/0.1.0.md) - 2026-10-15

[Unreleased]: https://github.com/landrix/LandrixXML-for-Pascal/compare/v0.6.1...HEAD
