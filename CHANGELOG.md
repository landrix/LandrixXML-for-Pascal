# Changelog

All notable changes to this project are documented here: the changes
since the last release in this file, each release in a file of its own
under [docs/changelog](docs/changelog) (moved there when it is released).
The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [Unreleased]

### Added

- `TLandrixXmlDocument` and `TLandrixXmlReader`: `AddFallbackNamespace`
  and `ClearFallbackNamespaces`, for documents that use prefixes without
  declaring them. A prefix given there is bound to its namespace where the
  document has no declaration for it, and the DOM adds the declaration to
  the root element; without it the prefix is an error as before.
  `TLandrixXmlReader.FallbackNamespaceUsed` tells whether one was used.
- `AutoDeclareNamespaces` on `TLandrixXmlReader`, `TLandrixXmlDocument` and
  `TLandrixXmlXPathTree`, for documents whose prefixes are not known in
  advance: an undeclared prefix is bound to `urn:undeclared-prefix:` and
  the prefix, and the element gets the declaration. Off by default.
- XPath: `TLandrixXmlXPathStaticContext.AddNamespacesFrom` takes the
  prefixes and the default namespace of a document's root element; a prefix
  not declared there stands for the same `urn:undeclared-prefix:` namespace
  instead of raising `XPST0081`.
- XSLT: `lang` on `xsl:sort` and `xsl:merge-key`, also as an attribute
  value template and with `case-order`: the order Saxon HE gives, that of
  `java.text.Collator`. Supported are `cs`, `da`, `es`, `hr`, `hu`, `pl`,
  `sk`, `sv`, `tr` and every language in the root order (`de`, `en`, `it`,
  `pt`, unknown ones and so on); other languages with an order of their
  own (`fr`, `ru`, `el`, `fi`, `no` and so on) are still rejected
  (`xecUnsupported`). New internal unit `LandrixXmlCollation`
  (`tests/data/xslt/sort-lang*`, `merge-lang`, `tests/data/collation`).
- XPath: the namespace axis (`namespace::`) and the kind test
  `namespace-node()`, in both profiles; the axis was the static error
  `XPST0010`, the kind test `XPST0003`. The operators and functions on
  nodes take namespace nodes: name and string value, `parent::` and the other axes, identity and
  document order (directly after their element, by prefix, `xml` last),
  `deep-equal`, `path`, `innermost`, `serialize` with the adaptive method
  and so on (`tests/data/xpath/namespacenodes`, results of Saxon). The
  Turkish UBL-TR rules, which use the axis, now run. The
  rules and tests of Schematron and the expressions of XSLT have them
  too (`tests/data/xslt/namespace-axis`).
- XPath: `TLandrixXmlXPathResult.IsNamespaceNode`,
  `NamespacePrefixUtf8`, `NamespaceUriUtf8` and `NamespaceParent`.
  `NodeTree` gives `nil` for a namespace node, which no tree holds.
- XSLT: namespace nodes in every instruction and pattern
  (`tests/data/xslt/namespace-*`, `err-namespace-node-*`): patterns with
  the axis or `namespace-node()` and their default priorities,
  `xsl:apply-templates` with the built-in rules of every `on-no-match`,
  `xsl:copy`, `xsl:copy-of` and `xsl:sequence` into an element,
  `xsl:number`, keys, `key()`, `copy-of()`, `snapshot()`,
  `xsl:evaluate` and the other functions. `xsl:namespace` in a function
  and in a variable or parameter with `as` makes a namespace node without
  a parent (it was
  rejected), and `system-property('xsl:supports-namespace-axis')` is
  `yes`. A namespace node as the context of a Schematron rule stays an
  error (`xecUnsupported`).

### Changed

- XSLT: `generate-id()` numbers the nodes of a temporary tree without a
  document node from 0 on, not from 1, as Saxon does
  (`tests/data/xslt/generate-id-own`).
- XPath: one evaluator numbers at most 1,073,741,824 nodes of its trees
  (2,147,483,647 before); more raise `xecLimit`.

### Fixed

- XSLT: two merge keys with `case-order`, of which only one names a
  `collation`, are `XTDE2210` also when that is the default collation,
  and two with `case-order` and another default collation are not, as in
  Saxon (`tests/data/xslt/err-merge-key-case-order-collation`,
  `merge-lang`).
- XSLT: `xsl:attribute` with a `namespace` and the prefix `xmlns` in its
  name wrote `xmlns:xmlns="..."`, which is not well-formed; it gets a
  generated prefix now (`tests/data/xslt/attribute-xmlns-prefix`).
- XPath, XSLT: a recursion through a built-in function that calls a
  function item counted twice towards `MaxDepth` (a partial application
  or a coerced callback, as in `filter` and `sort`, or `for-each#2`): 250
  levels were beyond the default of 500. Such calls do not count any
  more. Such a recursion also takes less stack (Delphi 6: 1.8 KB per
  level through `for-each`, 6.4 KB before; Delphi Win64: 4 KB, 11.5 KB
  before).
- XSLT: text with `disable-output-escaping` below a document node that
  `xsl:document`, `xsl:copy` or `on-no-match="shallow-copy"` adds to a
  final result is written raw, as Saxon does (it was rejected, `FOER0000`)
  (`tests/data/xslt/doe-document`).
- XSLT, `fn:serialize`: `byte-order-mark="yes"` with the `html` method
  writes a byte order mark in UTF-8 only if `encoding="UTF-8"` is given,
  as Saxon; it was also written without an encoding and with `utf8`
  (`tests/data/xslt/bom-html-*`, `bom-serialize`).
- XSLT: `doc()`, `doc-available()`, `unparsed-text()`, `json-doc()` and
  the like in the expression of `SetInitialMatchSelectionXPath` read
  through the resolver of the run, a relative URI against that of the
  principal stylesheet module, which is the static base URI of the
  expression (`doc()` was always `FODC0002`)
  (`tests/data/xslt/initial-match-selection-doc`).
- XSLT: the time to load a stylesheet no longer grows with the cube of the
  number of variables in one template (those of `xsl:catch` included): a
  template with 400 `xsl:try` loads in 0.2 s, 4.8 s before.
- XSLT patterns: `descendant-or-self::node()` matches an attribute or
  namespace node without a parent, as XSLT 3.0 5.5.3 and Saxon
  (`tests/data/xslt/pattern-parentless-axes`).

## Releases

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

[Unreleased]: https://github.com/landrix/LandrixXML-for-Pascal/compare/v0.7.0...HEAD
