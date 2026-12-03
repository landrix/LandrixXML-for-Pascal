# Changelog

All notable changes to this project are documented here: the changes
since the last release in this file, each release in a file of its own
under [docs/changelog](docs/changelog) (moved there when it is released).
The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [Unreleased]

### Changed

- The compiled form of an XPath expression is a reference counted object
  of its own (`TLandrixXmlXPathCode`, undocumented, property `Code` of
  `TLandrixXmlXPathExpression`), so that function items can keep it after
  the expression is freed; the properties of `TLandrixXmlXPathExpression`
  are unchanged. `TLandrixXmlXPathEvaluator.CallerExpression` (undocumented,
  for host functions) is now the caller's `TLandrixXmlXPathCode`, with the
  same `LookupNamespace`, `Profile` and `XPath10Compatible`.
- `tools/run-qt3.py` in the Saxon profile also runs the cases that need the
  optional feature higherOrderFunctions (Saxon HE 12 has it): 1,678 more
  applicable cases, most of them fail until function items are in. xs:QName
  results are compared by namespace URI and local name, no longer by the
  lexical form (the QT3 helper writes the expanded name too).

## Releases

- [0.6.0](docs/changelog/0.6.0.md) - 2026-12-03
- [0.5.1](docs/changelog/0.5.1.md) - 2026-11-23
- [0.5.0](docs/changelog/0.5.0.md) - 2026-11-17
- [0.4.0](docs/changelog/0.4.0.md) - 2026-11-12
- [0.3.0](docs/changelog/0.3.0.md) - 2026-11-10
- [0.2.0](docs/changelog/0.2.0.md) - 2026-10-15
- [0.1.0](docs/changelog/0.1.0.md) - 2026-10-15

[Unreleased]: https://github.com/landrix/LandrixXML-for-Pascal/compare/v0.6.0...HEAD
