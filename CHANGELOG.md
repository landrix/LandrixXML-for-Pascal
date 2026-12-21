# Changelog

All notable changes to this project are documented here: the changes
since the last release in this file, each release in a file of its own
under [docs/changelog](docs/changelog) (moved there when it is released).
The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [Unreleased]

### Added

- `xsl:on-empty`, `xsl:on-non-empty` and `xsl:where-populated` (XSLT 3.0
  section 8.4): `xsl:on-empty` gives the result of its sequence
  constructor when the other instructions give only vacuous items (which
  are dropped then; it must be the last instruction apart from
  `xsl:fallback`, else `XTSE0010`),
  `xsl:on-non-empty` gives its result only when they give a non-vacuous
  item, `xsl:where-populated` drops the items deemed empty (elements and
  documents without children, empty attributes, comments and text,
  atomic values with an empty string value, empty maps).
  `element-available()` answers false for them until the processor
  reports XSLT 3.0. A sequence constructor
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
  `element-available()` answers false for `xsl:try` and `xsl:catch` until the processor
  reports XSLT 3.0; before, it was rejected as unsupported.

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
