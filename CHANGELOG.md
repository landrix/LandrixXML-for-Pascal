# Changelog

All notable changes to this project are documented here: the changes
since the last release in this file, each release in a file of its own
under [docs/changelog](docs/changelog) (moved there when it is released).
The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [Unreleased]

### Added

- `xsl:function cache="yes"` (XSLT 3.0; also `true` or `1`): a run
  remembers the results of such a function and gives a remembered result
  again for a call with arguments of the same types and values (by their
  string values; an `xs:double` or `xs:float` by its exact value, a QName
  also by its namespace URI) without running the body. Calls with a node
  or a function item among the arguments or in the result are not
  remembered, nor errors; at most 100,000 results per run. A value
  other than yes, no, true, false, 1 or 0 is XTSE0020 (before, the
  attribute and its value were ignored). W3C case function-1031 (a recursive
  Fibonacci number) passes, it timed out before.
- Static variables and parameters (XSLT 3.0 section 9.6: top-level
  `xsl:variable` and `xsl:param` with `static="yes"`): evaluated when the
  stylesheet is loaded, in stylesheet tree order, and in scope for the
  `use-when` attributes, shadow attributes and static variables after
  them; in each run they are evaluated again as ordinary global
  variables, their `select` still seeing only static variables (a static
  declaration overridden by a non-static one of higher import precedence
  stays visible there; W3C case static-027 passes). Static parameters are set before loading with the new
  `TLandrixXmlXsltStylesheet.SetStaticParameter`,
  `SetStaticParameterXPath` and `ClearStaticParameters`;
  `TLandrixXmlXsltTransformer.SetParameter` (and `SetParameterTree`,
  `SetParameterXPath`) on a static parameter raises `xecInvalidArgument`.
  Errors: `XPST0008` for a variable a static expression cannot see,
  `XTDE0050` for a static parameter with `required="yes"` without a
  value and (as in Saxon) for a `select` value of the wrong type,
  `XTDE0700` for a static parameter without a value, without `select`
  and with a type that needs a value, `XTSE0010` for content, a static
  `xsl:variable` without `select` or a required parameter with
  `select`, `XTSE0620` for content besides `select`, `XTSE0020` for an invalid `static` value or a
  static `xsl:variable` with a visibility other than private, `XTSE0090`
  for `static` on a local variable or parameter, `XTSE3450` for a
  declaration of higher import precedence after an inconsistent one of
  lower precedence. Before, `static` was ignored
  and the declaration was an ordinary global variable.
- Shadow attributes (XSLT 3.0 section 3.13.2): an attribute `_name` on an
  XSLT element is a static value template whose value replaces the
  attribute `name`, also on `xsl:stylesheet`, `xsl:include`
  (`_href`) and for `use-when`. Before, a shadow attribute was rejected as
  unsupported.
- `new-each-time="no"` on `xsl:function` remembers results as
  `cache="yes"` does (as Saxon); a value other than yes, no, maybe, true,
  false, 1 or 0 is `XTSE0020`.
- `xsl:map` and `xsl:map-entry` (XSLT 3.0): `xsl:map-entry` makes a map
  of one entry (the key atomized, one atomic value or `XPTY0004`; the
  value of `select` or of the sequence constructor; both is `XTSE3280`),
  `xsl:map` merges the maps of its sequence constructor (an item that is
  no map is `XTTE3375`, a key in two maps `XTDE3365`).
  `element-available()` answers false for both until the processor
  reports XSLT 3.0. Before, `xsl:map` was
  rejected as unsupported and `xsl:map-entry` was `XTSE0010`.
- The output methods `json` and `adaptive` (XSLT 3.0) on `xsl:output`,
  `xsl:result-document` and `TLandrixXmlXsltTransformer.SetOutputProperty`:
  `Transform`, `TransformToUtf8` and the result documents serialize the
  raw result (maps, arrays, atomic values, nodes) as `fn:serialize` does
  with these methods; the properties `allow-duplicate-names`,
  `json-node-output-method` and `item-separator` are accepted (with
  another method `item-separator` is not supported), `build-tree` as `no`
  with these methods and `yes` with the others. `TransformToTree` still
  builds a tree; a result document of these methods holds its
  serialization as one text node in `Tree`. Before, these methods and
  properties were rejected as unsupported (`build-tree="yes"` too).
  A comment or processing instruction the adaptive method writes holding
  a character the encoding lacks is `SERE0008`, as with the `xml` method
  (a Saxon difference, mark `adaptive-comment-encoding`). An error
  turning the items of a result document of these methods into text
  names the `xsl:result-document`; an output property that does not go with the
  method names the `xsl:output` that sets it.
- The XSLT test cases of `tests/data/xslt` may have parameters
  (`NAME.params`, Saxon's command line form, `static ` before a static
  one).

### Changed

- `tools/run-xslt-tests.py` takes every XSLT 3.0 case whose dependencies
  are met, no longer only the test sets and cases of `XSLT30_SETS` and
  `XSLT30_CASES`. Left out: a principal stylesheet that is a package
  (`xsl:package`, as the test and environment packages), an XSLT 3.0
  case with parameters for its initial template (not passed yet), with an
  output file or a result variable. The static parameters of a case are
  passed to the helper (job line `staticparam`, set before the
  stylesheet is loaded; the value is its `select`, `as` is documentation
  only as the catalog schema says), so the cases with static
  declarations run too (the `ACCIDENTAL` list of cases left out is
  empty). `assert-string-value` compares after normalizing white space
  unless `normalize-space` is false (the default of the catalog schema
  and of the W3C runner). Cases whose assertions the harness cannot
  check are counted but not run; harness version 4.
  8,359 applicable cases (was 5,924), 7,210 pass (was 5,624), 73 give
  another error code (was 38); with `xsl:map` and the json and adaptive
  output methods 7,244 pass and 74 give another error code.

### Fixed

- Free Pascal 3.2.4 on aarch64-darwin reported note 6058 ("call to
  subroutine marked as inline is not inlined") for the `Move` calls in
  LandrixXmlReader, LandrixXmlDom, LandrixXmlDouble, LandrixXmlXPathTree
  and LandrixXmlXPathSerialize when a program uses one of them before the
  others, although `LandrixXml.inc` switches the note off. Every unit that
  calls `Move` or `CompareMem` switches it off again below each of its
  uses clauses.

## Releases

- [0.6.2](docs/changelog/0.6.2.md) - 2026-12-20
- [0.6.1](docs/changelog/0.6.1.md) - 2026-12-05
- [0.6.0](docs/changelog/0.6.0.md) - 2026-12-03
- [0.5.1](docs/changelog/0.5.1.md) - 2026-11-23
- [0.5.0](docs/changelog/0.5.0.md) - 2026-11-17
- [0.4.0](docs/changelog/0.4.0.md) - 2026-11-12
- [0.3.0](docs/changelog/0.3.0.md) - 2026-11-10
- [0.2.0](docs/changelog/0.2.0.md) - 2026-10-15
- [0.1.0](docs/changelog/0.1.0.md) - 2026-10-15

[Unreleased]: https://github.com/landrix/LandrixXML-for-Pascal/compare/v0.6.2...HEAD
