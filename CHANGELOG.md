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
- XSLT: a namespace node where the instructions do not support one yet (a
  copy, `xsl:sequence` into a result tree, `xsl:apply-templates`,
  `xsl:number`, a pattern with the axis) is an error with the code
  `xecUnsupported`.

### Changed

- XPath: one evaluator numbers at most 1,073,741,824 nodes of its trees
  (2,147,483,647 before); more raise `xecLimit`.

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
