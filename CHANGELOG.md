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
- `xsl:context-item` and `xsl:global-context-item` (XSLT 3.0 sections
  10.1.1 and 3.5.6): the context item a template, the global variables
  and the initial template need (`use` required, optional or absent;
  `as` an item type, checked without conversion for a template).
  Errors `XTTE3090`, `XTTE0590`, `XTDE3086`, `XTSE3087`, `XTSE3088`,
  `XTSE3089`; white space before `xsl:context-item` is ignored also
  under `xml:space="preserve"`, as before `xsl:param`.
- `xsl:assert` (XSLT 3.0 section 23.2) and the transformer property
  `EnableAssertions` (default false: assertions do nothing). A failed
  assertion ends the run with `XTMM9001` or its `error-code`, as
  `xsl:message terminate="yes"` does; `xsl:try` can catch it.
- `xsl:fork` and `xsl:source-document` (XSLT 3.0 sections 16.1 and
  18.1), without streaming (also with `streamable="yes"`): `xsl:fork`
  runs its instructions in order, `xsl:source-document` reads the
  document of `href` and runs its content on it. White space in
  `xsl:fork` is ignored also under `xml:space="preserve"`, as the
  specification says (Saxon rejects it; README, "XSLT: the
  specification, not Saxon").
  `element-available()` answers false for these instructions until the
  processor reports XSLT 3.0; before, they were rejected as unsupported.
- The W3C XSLT test runner enables assertions for the cases that depend
  on them (`enable_assertions`).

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
