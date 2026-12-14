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

### Changed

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
