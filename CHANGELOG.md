# Changelog

All notable changes to this project are documented here: the changes
since the last release in this file, each release in a file of its own
under [docs/changelog](docs/changelog) (moved there when it is released).
The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [Unreleased]

### Changed

- The item kinds `xikMap` and `xikArray` are new in
  `TLandrixXmlXPathItemKind` (appended after `xikFunction`) and members of
  `LandrixXmlXPathFunctionItemKinds`: maps and arrays of XPath 3.1 are
  function items, neither nodes nor atomic values (code that handles every
  item kind needs them). `TLandrixXmlXPathResult.TypeName` gives `map(*)`
  and `array(*)`, `StringValueUtf8` raises FOTY0014 and `AsBoolean`
  FORG0006 for them. The XPath syntax that makes maps and arrays follows
  in the next steps; the evaluator already stores them (immutable, shared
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
