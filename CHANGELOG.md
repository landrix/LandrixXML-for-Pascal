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

### Changed

- `tools/run-xslt-tests.py` takes every XSLT 3.0 case whose dependencies
  are met, no longer only the test sets and cases of `XSLT30_SETS` and
  `XSLT30_CASES`. Left out: a principal stylesheet that is a package
  (`xsl:package`, as the test and environment packages), an XSLT 3.0
  case with parameters for its initial template (not passed yet), with an
  output file or a result variable, and until static
  variables and parameters are implemented, the cases whose result only
  comes from `static="yes"` being ignored (`ACCIDENTAL`).
  8,194 applicable cases (was 5,924), 7,040 pass (was 5,624), 73 give
  another error code (was 38); cases whose assertions the harness
  cannot check are counted but not run; harness version 3.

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
