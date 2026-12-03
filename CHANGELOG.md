# Changelog

All notable changes to this project are documented here: the changes
since the last release in this file, each release in a file of its own
under [docs/changelog](docs/changelog) (moved there when it is released).
The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [Unreleased]

### Added

- XPath profile `xppSaxon`: EQNames of XPath 3.0 (`Q{uri}local`, the
  namespace URI written out, its white space collapsed; `Q{}local` for no
  namespace) in name tests and patterns (also `Q{uri}*`), for variables,
  function calls and type names in `cast`, `castable`, `instance of`,
  `treat` and kind tests. The namespace of xmlns attributes is refused
  with XQST0070, as Saxon does; `xppXPath20` keeps them a syntax error.
- XSLT: EQNames (`Q{uri}local`) in the name attributes of declarations
  and calls (templates, modes, variables, parameters, keys, attribute
  sets, character maps, output definitions, decimal formats in no
  namespace as `Q{}name`; `xsl:call-template`, `xsl:with-param`, `mode`,
  `use-attribute-sets`, `use-character-maps`)
  and in the name arguments of `key()`, `function-available()`,
  `element-available()` and `system-property()`, as Saxon accepts them;
  they gave XTSE0020.
- XPath profile `xppSaxon`: the XPath 3.0 functions `head`, `tail`,
  `has-children`, `innermost`, `outermost` and `path`, and
  `contains-token` of XPath 3.1 (code point collation).
- XPath profile `xppSaxon`: `format-integer` of XPath 3.0, formatted as
  Saxon HE formats (English words and ordinals whatever the language,
  decimal digit patterns of any decimal digit family (Unicode 6.2) with regular and
  irregular grouping, letters, roman numerals; picture errors are
  FODF1310). Format tokens Saxon has special sequences for (Greek,
  Cyrillic and other letters below U+1100, kana, kanji, circled numbers)
  are not supported.
- XPath profile `xppSaxon` and XSLT: the functions of the math namespace
  of XPath 3.0 (`math:pi`, `exp`, `exp10`, `log`, `log10`, `pow`,
  `sqrt`, `sin`, `cos`, `tan`, `asin`, `acos`, `atan`, `atan2`). They
  compute with 60 decimal digits on the exact value of the argument and
  round once, so every toolchain (x87 or not) gives the same, correctly
  rounded result; Saxon (Java's `Math`) may be one unit in the last
  place off. `function-available()` knows them.
- XPath profile `xppSaxon` and XSLT: `fn:analyze-string` of XPath 3.0.
  A call builds a new tree (`fn:analyze-string-result` with `match`,
  `non-match` and nested `group` elements, as Saxon writes it), which
  the evaluator owns until it is freed.
- XPath profile `xppSaxon` and XSLT: `fn:parse-xml` and
  `fn:parse-xml-fragment` of XPath 3.0 (FODC0006 for text that is not
  well-formed; a fragment may start with a text declaration). The new
  document belongs to the evaluator, like the trees of
  `fn:analyze-string`.
- XPath profile `xppSaxon` and XSLT: `fn:serialize` of XPath 3.0, with
  the serializer of the XSLT output, so the result is what Saxon writes.
  The parameters come as an `output:serialization-parameters` element,
  checked as Saxon checks it (SEPM0017, SEPM0018, SEPM0019); besides
  the output properties of the XSLT output it knows `item-separator` and
  `html-version` 5. A map as the parameters, the methods `json` and
  `adaptive` and `suppress-indentation` are not supported yet.
- `TLandrixXmlXPathTree.PathUtf8`: the location of a node as `fn:path`
  writes it.
- `tools/fuzz-xpath.py`: a differential fuzzer for the XPath evaluator. It
  generates random valid expressions from the constructs of the Saxon
  profile, evaluates them on a small document with the QT3 helper and
  with Saxon HE (`tools/XPathOracle.java`, which can now write nodes by
  kind, name and string value, and reports a Java exception, a stack
  overflow or an out-of-memory error of Saxon as `error internal`) and
  sorts the differences into crashes, values, error codes and errors only
  one side raises. A crash or a value difference that
  `tests/data/xpath/fuzz-known.txt` does not explain fails the run, as do
  errors only the evaluator raises or Saxon failures in more than 1 % of
  the expressions, fewer than 97 % equal results or another exit code of
  the helper; the
  rest is listed in `build/fuzz-xpath/findings.txt`. 100,000 expressions
  found no defect of the evaluator; the known list holds defects of Saxon
  12.9 and one deliberate difference (the exact integer quotient of
  `div`).
- `tools/bench.py`: a benchmark of fixed scenarios (writer, reader and
  DOM through `LandrixXmlPerf`; XPath expressions and regular expressions
  through the QT3 helper; an XSLT transformation through the cross-check
  helper; the KoSIT suite) against the times stored per machine and build
  folder in `build/bench`; a measurement more than 20 % slower fails the
  run. `tools/x86-suites.ps1 bench` runs it alone on the x86 machine.
- Leak check in every test program (`tests/LandrixXmlLeakCheck.pas`,
  first in the uses clause of the test runner and the suite helpers): the
  heap at the end, after every other unit is finalized, must be what it
  was at the start, also for memory of other threads, or the program
  ends with exit code 7 and names what is left. Free Pascal counts the
  live blocks through a memory manager in front of its own (its heap
  status is per thread); Delphi on Windows reads the memory manager's
  state (no check on other Delphi platforms). So `build.ps1` and every
  suite run check it. A test of the XML Schema validator built a file
  name in a `finally` part, which leaked a string temporary with Free
  Pascal 3.3.1; the names are now built before the `try`.
- Tests `Xslt.StackDefault` and a case of `XPathEval.StackBudget`: with
  the default stack budget and the depth limits lifted, recursion through
  functions, templates, predicates, sort and grouping keys, attribute
  value templates and `xsl:analyze-string` stops with `FOER0000` (limit)
  instead of overflowing the stack, and the budget of a 1 MB stack holds
  200 function and 400 template levels on every toolchain (Delphi Win64,
  with the largest frames, stops at about 240 function and 550 template
  levels; the README now gives these numbers).
- XPath profile `xppSaxon` and XSLT: the union type `xs:numeric` of
  XPath 3.1 in sequence types (`instance of`, `treat as`, `as`
  attributes), `cast as`, `castable as` and the constructor function
  `xs:numeric()`. A number keeps its type, anything else is cast to
  xs:double (in backwards compatible processing a
  parameter of that type takes `number()` of its first item, as
  xs:double does). The type label `xikNumeric` is appended to
  `TLandrixXmlXPathItemKind` (it labels types only, no item has it).
- XPath profile `xppSaxon` and XSLT: the sequence types of XPath 3.1 for
  functions, maps and arrays (`function(*)`, `function(T, ...) as R`,
  `map(*)`, `map(K, V)`, `array(*)`, `array(T)`) and parenthesized item
  types. No value has these types yet. `TLandrixXmlXPathTypeKind` has
  the new values `xtkFunction`, `xtkMap` and `xtkArray`, and
  `TLandrixXmlXPathSequenceType` the field `Parts` (an interface, the
  parameter and result types, key and value type, member type), read
  with `LandrixXmlXPathTypePartCount` and `LandrixXmlXPathTypePart`; a
  `case` over the kinds needs the new values.
- XPath: the signatures of the built-in functions as a table generated
  from the function catalog of F&O 3.1 (`tools/gen-xpath-signatures.py`,
  pinned catalog, with an overlay for the XPath 2.0 forms, the forms not
  implemented yet and the XSLT functions): parameter names and types,
  result type, properties and the profiles of every form, read with
  `LandrixXmlXPathSignatureCount`, `LandrixXmlXPathSignatureAt` and
  `LandrixXmlXPathFindSignature` (new types `TLandrixXmlXPathSignature`,
  `TLandrixXmlXPathSignatureParam`, `TLandrixXmlXPathProfiles`,
  `TLandrixXmlXPathFunctionProperty`). The parser and
  `LandrixXmlXPathBuiltinExists` take the arities from it; they are the
  same as before. Parameter names are those of F&O 3.1 in both
  profiles; `distinct-values#2` is nondeterministic with respect to
  ordering and `format-number#2` context-dependent, as their rules say
  (the catalog lists other properties).

### Changed

- The internal unit `LandrixXmlXsltOutput` is now
  `LandrixXmlXPathSerialize` (its types and routines named `TXPath...`
  and `XPath...`): the XPath evaluator serializes with it, and the XPath
  units must not use an XSLT unit. A project that names the unit in a
  uses clause or a project file needs the new name.
- XPath: a filter with a literal position or `last()` as its predicate
  (`$seq[1]`, `$seq[last()]`) takes that item directly instead of
  evaluating the predicate for every item; on a sequence of a million
  items this took seconds (a test of the W3C XSLT suite went from 9 to
  2 seconds).
- `tools/x86-suites.ps1` runs the test suites (QT3 in both profiles, the
  W3C XSLT suite, XSTS, KoSIT, the W3C XML conformance suite) on the x86
  machine, all at once, and brings their per-case results (per set too
  for QT3 and XSLT; the console output of each suite) and, with
  `-UpdateBaseline`, the baselines of the suites that passed back; the
  helpers are built here. There only the downloaded suites last between
  calls, everything else is sent anew. All six suites take about 2
  minutes instead of more than 15 one after the other on the development
  machine.
- `tools/build.ps1` runs the toolchains in parallel, each in a child
  process (`-Jobs`, default processor count minus 2; output in
  `build/<toolchain>/worker.log`), and runs the test runners of the Windows
  toolchains on the x86 machine (SSH alias `ai-rtx5090`) all at once as soon
  as they are built, natively instead of in the x86 emulator of the ARM
  development machine (not `fpc331-winarm`, which runs natively here);
  `-Here` runs them locally, and they run locally with a warning when the
  machine does not answer. With the toolchain `x86` in the list (the x87
  check of `all`) the machine stays required. The development set takes
  about 2.5 instead of 14 minutes.
- `tools/run-qt3.py` and `tools/run-xslt-tests.py` report each test set:
  pass / applicable, rate and the change to the baseline go into
  `build/qt3/sets-PROFILE.txt` and `build/xslt-tests/sets.txt`; a set in
  which a passing case of the baseline no longer passes is printed as
  `SET DOWN` even when the set or the run as a whole has more passing
  cases, and `--sets [N]` lists the sets with the most cases that do not
  pass (shared module `tools/suitesets.py`).
- `tools/check-suite-updates.py` also reports newer versions of the
  oracles the reference data comes from: Saxon HE (Maven Central) and the
  KoSIT validator (GitHub releases) of `tests/data/saxon-oracle.txt`, the
  Java runtime of `tests/data/xerces-oracle.txt` (updates of its feature
  release and a newer LTS release, Adoptium API) and Free Pascal (the
  newest release `tools/build.ps1` builds with, release tags on GitLab).
  As for the suites, a newer version is only reported; a newer Java LTS
  release is a note that does not change the exit code. A release check
  whose reply does not list the pinned release now fails instead of
  reporting "current".

### Fixed

- XPath: `fn:dateTime` checks the type of each argument also when the
  other one is empty (`dateTime((), 1)` gave the empty sequence, now
  XPTY0004).
- XPath profile `xppSaxon`: a cast of `'+INF'` to `xs:numeric` is
  FORG0001 (`castable` false), as Saxon has it; it gave the xs:double
  INF.
- Output with a character map: Saxon writes an attribute value in
  apostrophes when it has a quotation mark (and no apostrophe) and a
  character from the lowest to the highest mapped character, mapped or
  not; only a value with a mapped character was written so, so such a
  value differed from Saxon.
- XSLT: a pattern with an element named `current-group` or
  `current-grouping-key` followed by an XPath comment (`current-group (: c :)`)
  was taken as a call of that function and refused with XTSE1060 or
  XTSE1070.
- A regular expression with hundreds of nested groups, compiled at run
  time deep in a recursion (`matches`, `replace`, `tokenize`,
  `xsl:analyze-string`), could overflow the stack with Delphi Win64: the
  parser kept only to 1000 levels, about 0.5 KB each there, while a run
  near its stack budget has a quarter of the stack left. The parser now
  also stops at 64 KB of stack on Windows (about 120 nested groups with Win64, 230
  to 300 with Win32) with `xecLimit`.
- XSLT static errors the compiler did not report, now as Saxon does: a
  `select` attribute together with content on `xsl:variable`,
  `xsl:param`, `xsl:with-param` (XTSE0620), `xsl:value-of` (XTSE0870),
  `xsl:attribute` (XTSE0840), `xsl:comment` (XTSE0940),
  `xsl:processing-instruction` (XTSE0880), `xsl:sequence` (XTSE3185;
  `xsl:fallback` stays allowed) and `xsl:copy-of` (XTSE0260), whose
  content was silently dropped; `xsl:output` declarations of one import
  precedence with different values for a property (XTSE1560, the last
  one won); a top-level element in no namespace (XTSE0130, skipped);
  content in `xsl:include`, `xsl:import`, `xsl:strip-space`,
  `xsl:preserve-space`, `xsl:output` and `xsl:decimal-format` (XTSE0260); a named template, variable, parameter,
  key, attribute set, character map, output definition or `xsl:with-param`
  in a reserved namespace (XTSE0080; `xsl:initial-template` stays
  allowed); `priority` without `match` (XTSE0500).
- XSLT error codes as Saxon gives them: a module that imports itself
  XTSE0210 (was XTSE0180); a variable whose value does not match its
  `as` type XTTE0570, also a global one and when the conversion fails
  (was XPTY0004 or FORG0001), also the content default of a parameter;
  the `select` default of a parameter XTTE0600 (also of an `xsl:iterate`
  parameter, whose content gives XTTE0570); `xsl:with-param` with its own
  `as` XTTE0590 for `select`, XTTE0570 for content; a global variable with
  `as` and no value XTTE0570; a
  parameter without a default whose type needs a value XTDE0700 (both
  XPTY0004 before); the result of a template with `as` XTTE0505;
  `current()` without a current item inside an expression in a
  stylesheet function XTDE1360 (XPDY0002 stays for a global without a
  source); `xsl:apply-templates`
  without `select` on an atomic context item XTTE0510 (was XPTY0020); a
  global parameter whose default does not match its type XTTE0590, one
  without a default whose type needs a value XTDE0700.
  XTSE3520 of an `xsl:iterate` parameter now points at the parameter.
- The default priority of the XSLT 3.0 pattern `.` is -1 and of `.[...]`
  +1 (both were 0.5, so `match="."` won over `match="/"` and element
  names).
- A match pattern evaluated while another one is (a stylesheet function in
  a predicate that applies templates) reset the other's record of the
  nodes its union branches failed on, so its result depended on whether
  the function matched templates.
- An error stored for a variable kept its library error code only on the
  first read: later reads raised `xecXPath` (an unsupported construct
  became an ordinary XPath error).

## Releases

- [0.5.1](docs/changelog/0.5.1.md) - 2026-11-23
- [0.5.0](docs/changelog/0.5.0.md) - 2026-11-17
- [0.4.0](docs/changelog/0.4.0.md) - 2026-11-12
- [0.3.0](docs/changelog/0.3.0.md) - 2026-11-10
- [0.2.0](docs/changelog/0.2.0.md) - 2026-10-15
- [0.1.0](docs/changelog/0.1.0.md) - 2026-10-15

[Unreleased]: https://github.com/landrix/LandrixXML-for-Pascal/compare/v0.5.1...HEAD
