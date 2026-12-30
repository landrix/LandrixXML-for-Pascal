# Changelog

All notable changes to this project are documented here: the changes
since the last release in this file, each release in a file of its own
under [docs/changelog](docs/changelog) (moved there when it is released).
The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [Unreleased]

### Added

- The profile `xppXPath40` (`TLandrixXmlXPathStaticContext.Profile`),
  experimental: the place where XPath 4.0 (draft of 16 December 2026) is
  being built. It behaves as `xppSaxon` but for what is listed here. Code
  with a `case` over the profiles, or an array indexed by them, needs a
  third entry.
- XPath 4.0 (`xppXPath40` only): keyword arguments of the built-in
  functions (`substring("abc", start := 2)`), also with placeholders
  (`substring(?, ?)` is `substring#2`, with its name), and
  the default values of their parameters: `xs:int()` and the other
  constructors without an argument take the context item,
  `format-date#3`, `replace#2`, `concat#0` and the like exist, also as
  named references and for `function-lookup`.
- XPath 4.0 (`xppXPath40` only): the coercion rules for arguments,
  results and the operands of `to`, variables with a type in `let`, `for`, `some` and `every`
  (`let $x as xs:double := 1`), choice types (`(xs:integer | xs:string)`)
  and enumerations (`enum("a", "b")`), also in `cast` and `castable`
  (which take array and map types too: `$a cast as array(xs:integer)`),
  simple record types (`record(name as xs:string, size)`) and the labeled
  ones of the draft (`fn:dateTime-record`, `record(*)`) as item types and
  in `cast` and `castable`, a
  string without a prefix cast to `xs:QName` is in the default
  element/type namespace, `"+INF"` can be cast to `xs:numeric`, and
  most parameter types of the draft: `concat(("a", "b"), 1)`,
  `string-length(1234)`, `remove($s, (2, 4))`, callbacks of `for-each`,
  `filter` and their like that take the position too.
- XPath 4.0 (`xppXPath40` only): maps without the keyword
  (`{ "a": 1, $more }`), `fn` for `function`, focus functions
  (`fn { . + 1 }`), the context value may be any sequence in them;
  `for member`, `for key ... value ...` and `at`, `for` and `let` in a row
  without `return`, a `let` that takes a sequence, an array or a map apart
  (`let $($a, $b) := $s`), `if (...) { ... }`, lookups with a string, a
  number, a variable or `.` as the key, and a call of a sequence
  of functions.
- XPath 4.0 (`xppXPath40` only): the operators `->`, `=!>`, `=?>`,
  `otherwise`, `is-not`, `precedes`, `follows`, `precedes-or-is`,
  `follows-or-is`, `coerce as`, `but with` (a record with some fields
  changed) and the signs U+00D7 and U+00F7 for `*` and
  `div`; the literals `0xff`, `0b1010`, `1_000` and `#xs:int`; string
  templates; the axes `following-or-self`, `following-sibling-or-self`,
  `preceding-or-self` and `preceding-sibling-or-self`; unions of node
  tests and names (`child::(a|b)`, `element(a|b)`); namespace
  declarations before the expression.
- XPath 4.0 (`xppXPath40` only): numbers of different types are compared
  by their exact values (`0.1 = 0.1e0` is false), an untyped value beside
  a number becomes a number of its type; all types have an order
  (durations, `xs:gYear` and its like, `xs:QName`), and `xs:hexBinary` and
  `xs:base64Binary` compare with each other. Typed values compare so in
  `min`, `max`, `sort`, `distinct-values`, `index-of`, `deep-equal` and
  the keys of maps; `compare` takes any two values that
  compare with each other.
- XPath 4.0 (`xppXPath40` only): 91 new functions, among them `slice`,
  `foot`, `trunk`, `items-at`, `replicate`, `characters`, `all-equal`,
  `duplicate-values`, `index-where`, `take-while`, `some`, `every`,
  `highest`, `lowest`, `partition`, `while-do`, `contains-subsequence`,
  `op`, `siblings`, `transitive-closure`, `substring-before-last`,
  `array:build`, `array:split`, `map:build`, `map:filter`, `math:e`,
  `sort-by`, `sort-with`, `generate`, `char`, `trim-space`, `pad-string`,
  `matching-segments`, `parse-integer`, `divide-decimals`,
  `build-dateTime`, `parts-of-dateTime`, `unix-dateTime`, `type-of`,
  `schema-type`, `parse-QName`, `in-scope-namespaces`, `unparsed-binary`,
  `generate-id` (outside of XSLT), `decode-from-uri`, `parse-uri`,
  `build-uri`, `hash` (MD5, SHA-1, SHA-256, BLAKE3, CRC-32) and `regex`;
  the README has the full list.
- XPath 4.0 (`xppXPath40` only): the new rules of functions that XPath 3.1
  has. `deep-equal` with a map of options and for function items; `round`
  with a rounding mode; `replace` with a function, `replace` and
  `tokenize` with a regular expression that matches the empty string;
  `path`, `parse-json`, `xml-to-json`, `format-number` and `map:merge` with
  the new options; `map:get` and `array:get` with a default; `map:find` in
  the order of the entries; `format-integer`
  with other bases; `year-from-dateTime` and its like for all types of
  dates and times; exact positions in `substring` and `subsequence`;
  `resolve-uri` with any absolute base; `take` of `random-number-generator`;
  durations times and
  divided by a number to the nearest nanosecond, with the error FOCA0002
  for NaN and infinity; predicates of several numbers (`$s[1 to 3]`).
- XPath 4.0 (`xppXPath40` only): the new syntax of regular expressions:
  lookahead and lookbehind, named groups (`(?<name>...)`, `\k<name>`,
  `$<name>` in `replace`, the names in `analyze-string` and
  `matching-segments`), `\b` and `\B`, comments (flag `c`), and scripts
  (`\p{Script=Greek}`); a pattern with a lookahead runs with the step limit
  of the back-references. `LandrixXmlRegex` has the mode `xrmXPath40` for
  it: code with a `case` over `TLandrixXmlRegexMode`, or an array indexed by
  it, needs a fourth entry.
- XPath 4.0 (`xppXPath40` only): the parameters of Serialization 4.0 in
  `serialize` (`canonical`, `escape-solidus`, `json-lines`, `indent-unit`,
  `indent-attributes`, `line-ending`; not the csv method), NaN and infinity
  in JSON, a labeled record in JSON without its empty fields; the options of `doc`, `doc-available`, `parse-xml`,
  `parse-xml-fragment` and `unparsed-text` and its like (none of them gives
  access to anything the host has not added), binary values for
  `parse-xml`; the pictures of `format-date` and its like with the digit
  patterns of `format-integer`, the week in the month and military time zones.
- New unit `LandrixXmlHash`, internal, used by `LandrixXmlXPathEval` for
  `fn:hash`.
- New unit `LandrixXmlMemoryFiles`, internal, used by
  `LandrixXmlXsdSchemaLoader` and `LandrixXmlSchematronCompiler`: add it
  where a project lists the units.
- `TLandrixXmlXPathFunctionId` has 91 more values, 336 in all: a `set of`
  this type is no longer possible, and an array indexed by it needs their
  entries.
- `LandrixXmlXPathSignatureAt` lists 99 more forms, those of
  `xppXPath40` alone (`Profiles` is `[xppXPath40]`; 427 in all). Their
  types are written as XPath 4.0 writes them: parse them in that profile,
  or skip these forms.
- `TLandrixXmlXPathAxis` has four more values for these axes: code with an
  array indexed by the axes needs their entries.
- `TLandrixXmlXPathTypeKind` has the values `xtkChoice`, `xtkEnum` and
  `xtkRecord` (`LandrixXmlXPathTypePart` gives the name of each field, as
  an `xtkEnum`, and its type; a labeled record type has its name in
  `NamespaceUri` and `LocalName` and no parts), the
  expression tree the node kinds `xakCoerce`, `xakForEach`, `xakPipeline`,
  `xakDemand` and `xakButWith`; they occur in the profile `xppXPath40` only.
- XML Schema from memory: `TLandrixXmlXsdResolver.AddUtf8` and
  `AddStream` hold schema documents under names like file paths,
  `LandrixXmlXsdLoadSchemaFromUtf8` and
  `LandrixXmlXsdLoadSchemaFromStream` load a schema from text or a stream.
  A document from memory finds its includes and imports only in memory or
  through the catalog, never on the disk by itself (issue 2).
- Schematron from memory:
  `TLandrixXmlSchematronRules.LoadFromSchematronUtf8` and
  `LoadFromSchematronStream`; `TLandrixXmlSchematronCompiler.AddUtf8`,
  `AddStream`, `CompileUtf8` and `CompileStream` for a schema with
  includes or `document()` (issue 2). The error of `LoadFromUtf8` for a
  Schematron source names them.
- `TLandrixXmlXsdValidator` and `TLandrixXmlSchematronValidator` can be
  created without a schema or rules, and `Schema` and `Rules` can be
  assigned, also between validations: the errors and results are cleared,
  the settings kept. Validating without one raises `xecInvalidOperation`
  (issue 2).

### Fixed

- Free Pascal 3.3.1 on x86_64 (Linux; it computes `Double` values in
  extended precision by default): `LandrixXmlParseDouble` could return the
  neighbouring value, wrong in the last bit (`64.6843154590428`). The
  units switch `{$EXCESSPRECISION OFF}` now.
- The error for a Schematron file or an included one that is not
  well-formed names the file.

## Releases

- [0.8.0](docs/changelog/0.8.0.md) - 2026-12-28
- [0.7.0](docs/changelog/0.7.0.md) - 2026-12-26
- [0.6.4](docs/changelog/0.6.4.md) - 2026-12-23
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

[Unreleased]: https://github.com/landrix/LandrixXML-for-Pascal/compare/v0.8.0...HEAD
