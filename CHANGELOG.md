# Changelog

All notable changes to this project are documented here: the changes
since the last release in this file, each release in a file of its own
under [docs/changelog](docs/changelog) (moved there when it is released).
The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [Unreleased]

### Added

- `TLandrixXmlXsltStylesheet.Xslt40` (experimental, default `False`): the
  stylesheet runs by the rules of XSLT 4.0, as far as they are done, with
  XPath 4.0 in its expressions.
- XPath 4.0 (experimental, `xppXPath40`): the functions `parse-csv`,
  `csv-doc` and `csv-to-xml`, the method `csv` of `serialize`,
  `element-to-map-plan`, `element-to-map` and `map-to-element`, the node
  constructors (`element #a { ... }`) and `update` for XML trees, maps and
  arrays, and of the JNodes `jtree`, `jkey`, `jvalue`, `array:members`,
  `array:of-members`, the types `jnode(...)` and `xnode()`; `TLandrixXmlXPathResult.JNodeKey` and `JNodeValue` read a
  JNode of the result (`xikJNode`). Paths go into maps and arrays
  (`$json/order//price`), with all axes but `attribute` and `namespace`,
  `item::`, node tests in braces (`child::{ $names }`), and `union`,
  `intersect`, `except`, `is`, `<<` and their like take JNodes, as do
  functions such as `path`, `root`, `siblings`, `innermost` and
  `generate-id`.
- XSLT 4.0 (experimental): JNodes in `xsl:copy`, `xsl:array`, `xsl:map`,
  `xsl:apply-templates` without `select` and the built-in template rules;
  the patterns `atomic(...)`, `record(...)`, `{...}`, `array(...)` and
  `jnode(...)` with their default priorities.

- XPath 4.0 and XSLT 4.0: the collation `unicode-case-insensitive`, as an
  argument, as the `DefaultCollation` and on `xsl:sort`, `xsl:key` and
  the like.
- XPath 4.0: the function `graphemes`.
- XSLT 4.0: `xsl:with-param` in `xsl:use-package` gives values to the
  parameters of the used package; the function of a global variable may
  call itself through the variable.

### Changed

- XPath 4.0: `lower-case` gives the final sigma at the end of a word; the
  other profiles are unchanged. `fn:error` has the result type `xs:error`,
  which is within every type, and `json-to-xml` that of the draft.
- **API:** `TLandrixXmlXPathCollation` (`xclCodepoint`, `xclHtmlAscii`,
  `xclUnicode`) names a collation where `IgnoreCase: Boolean` did:
  `LandrixXmlXPathCollationKnown` gives it, `LandrixXmlXPathFoldCase`
  takes it (and is in the unit `LandrixXmlXPathEval` now), and the
  property `IgnoreCase` of `TLandrixXmlXPathCode` is `Collation`.
- `xsl:number` counts long lists of sibling elements faster: the names of
  neighbours of the same name are no longer compared one by one.
- Calls of the XPath functions are faster (`matches`, `contains`,
  `substring`, `codepoints-to-string` and most others): a call no longer
  sets up the temporary values of all the others.

## Releases

- [0.9.0](docs/changelog/0.9.0.md) - 2026-12-30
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

[Unreleased]: https://github.com/landrix/LandrixXML-for-Pascal/compare/v0.9.0...HEAD
