# Changelog

All notable changes to this project are documented here: the changes
since the last release in this file, each release in a file of its own
under [docs/changelog](docs/changelog) (moved there when it is released).
The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [Unreleased]

### Added

- Function items in the XPath profile `xppSaxon` (XPath 3.0): named
  function references (`abs#1`, `fn:concat#3`, `Q{uri}local#2`,
  `xs:integer#1`, user functions of the static context), dynamic function
  calls (`$f(-3)`, `(abs#1)(-3)`, predicates and calls in the order
  written), and the functions `function-name` and `function-arity`. A
  built-in function is called through a small compiled call of it,
  without XPath 1.0 compatibility mode (as Saxon); a reference to a
  focus-dependent function takes the focus when it is evaluated. The item
  kind `xikFunction` is new in `TLandrixXmlXPathItemKind` (appended), with
  the set `LandrixXmlXPathFunctionItemKinds`: a function item is neither a
  node nor an atomic value. `TLandrixXmlXPathResult` gives it the kind
  `xikFunction`, the node -1 and the type name `function(*)`;
  `StringValueUtf8` raises FOTY0014 and `AsBoolean` FORG0006 for it.
  Atomization raises FOTY0013, also in simple content
  (`TLandrixXmlXPathEvaluator.EvaluateString`, `xsl:value-of`, attribute
  value templates, `xsl:attribute` content, Schematron messages) and in
  sort, grouping and `xsl:key` keys (in element content and temporary
  trees XSLT raises XTDE0450, as Saxon); `deep-equal` of two function items raises FOTY0015,
  `serialize` SENR0001. The arity of a reference may be any 32-bit
  integer (`concat#123456`), a larger one raises FOAR0002. A reference
  to a built-in function that depends on neither the focus nor the
  dynamic context (`abs#1`, `xs:QName#1`, `contains#2`) stays valid
  after its expression and its evaluator are freed. One that took the
  focus or the dynamic context (`name#0`, `current-dateTime#0`,
  `doc#1`) raises FOER0000 when it is called in another evaluator or
  after the evaluator's dynamic context or tree changed
  (`ImplicitTimeZone`, `CurrentDateTime`, `AddDocument`, `ClearCache`).
  One of a user function raises FOER0000 in another evaluator and when
  its definition is no longer in `Functions` (each
  `TLandrixXmlXPathFunctionDef` has a new `Serial` for this); a host
  function's item also took the focus. `current#0` (XPath, Schematron
  and XSLT) can be referred to, but calling it raises XTDE1360, as
  Saxon does in XSLT; the item belongs to no evaluator, and a reference
  in a Schematron rule context is no use of `current()`. A declared type `function(*)` takes function items. In XSLT
  a dynamic call of a stylesheet function converts the arguments as
  XPath 2.0 does (also in a backwards compatible stylesheet);
  `current-group#0` and `current-grouping-key#0` raise XTDE1061 and
  XTDE1071 where the reference is evaluated, and `regex-group#1` called
  through a function item converts its argument and gives the empty
  string, as in Saxon. A function item as a string argument of an XSLT
  function in a backwards compatible stylesheet raises FOTY0014
  (`fn:string` of the first item). In the
  QT3 run of the Saxon profile 540 more cases pass (18,218 of 20,768).
- Inline functions in the XPath profile `xppSaxon` (XPath 3.0):
  `function($a as xs:integer, $b) as xs:integer { $a + $b }`, types
  optional, an empty body `{}` (XPath 3.1), XQST0039 for a parameter
  declared twice. The variables of the surroundings that the body uses
  are taken by value when the item is created (also global and XSLT
  variables; an error of such a variable is raised there, as in Saxon),
  so items made in a loop keep their own values and nested inline
  functions take them through the outer one. In the body the focus is
  absent (XPDY0002); in XSLT `current()` raises XTDE1360,
  `current-group()` XTDE1061, `current-grouping-key()` XTDE1071 and
  `regex-group()` gives the empty string there, as in Saxon. Arguments
  and result are converted to the declared types; a parameter of a typed
  function type takes a function item of the same arity through function
  coercion (see below), one of another arity raises XPTY0004.
  Every call counts against `MaxDepth` and the stack budget, so a function applied to itself 100,000 times stops with
  FOER0000. An item without captured nodes and without a reference to a
  user function stays valid after its expression and evaluator are
  freed; otherwise it belongs to its evaluator as a function reference
  does. A captured function item keeps its own binding (a captured
  `implicit-timezone#0` still fails in another evaluator). `function-name` gives the
  empty sequence. `TLandrixXmlXPathEvaluator.InlineHostCall`
  (undocumented, for host functions) tells a call from the body of an
  inline function. In XPath 2.0 (`xppXPath20`) `function(` stays a
  function call. In the QT3 run of the Saxon profile 67 more cases pass
  (18,285 of 20,768).
- Function types and function coercion in the XPath profile `xppSaxon`
  (XPath 3.1 sections 3.7.2 and 3.1.5.3). `instance of` and declared
  types decide a typed function test (`function(xs:string) as
  xs:integer`) by the subtype rules of sequence types: the same arity,
  parameters contravariant, result covariant. Every function item has a
  signature: the generated one of a built-in function (with the types
  Saxon gives for `fn:sum#1`, `fn:error`, `fn:analyze-string`,
  `fn:substring`, `fn:subsequence`, `fn:deep-equal#3`, `math:pow#2` and
  `xs:numeric#1`), the declared types of a user
  function (`ParamTypes`, `ResultType`, also for a host function, where
  they are not used to convert), of an inline function and of an XSLT
  stylesheet function, and the signatures of XSLT 3.0 for `current`,
  `key`, `format-number`, `doc` and the other XSLT functions. A function
  item whose signature is not within a typed function test it is
  converted to (a parameter, an XSLT `as` on a variable, parameter,
  template or function) gets a wrapper with the test's signature that
  converts its arguments and result when it is called (XPTY0004 then;
  each wrapper call counts towards `MaxDepth`);
  one within the test stays as it is (as Saxon). A function item of
  another arity raises XPTY0004, in XSLT also for a declaration with an
  error code of its own (as Saxon). A test that depends on a map or
  array type still raises an unsupported error (FOER0000). In the QT3
  run of the Saxon profile 14 more cases pass (18,299 of 20,768).
- Partial function application and the arrow operator in the XPath
  profile `xppSaxon` (XPath 3.1 sections 3.1.5.4 and 3.21). A static or
  dynamic call with the placeholder `?` (`substring(?, 2, ?)`,
  `$f(1, ?)`, also of host, user, inline and XSLT stylesheet functions
  and of other partial applications) gives a function item: arity the
  number of placeholders, no name, the signature of the function at the
  placeholders. The other arguments are evaluated and converted to the
  function's parameter types when the partial application is evaluated
  (the conversion's error there: XPTY0004, FOTY0013, FORG0001, ...); the
  arguments of a call are converted to the parameter types of the
  partial application. A partial application of a focus-dependent
  function (`lang(?)`) takes the focus where it is evaluated, as
  `lang#1` does (Saxon uses the focus of the call; see the README list
  "XSLT: the specification, not Saxon"). The item belongs to the evaluator of its function, or
  to the evaluator that made it when a fixed argument holds nodes; each
  call counts against `MaxDepth`. `E => f(a)`, `E => $f(a)` and
  `E => (expr)(a)` call the function with `E` as the first argument; the
  arrow binds tighter than arithmetic and looser than unary minus; a
  wildcard after it (`1 => fn:*()`) is XPST0003. A `?`
  that is no placeholder (the lookup operator) raises XPST0003 for now.
  Both stay syntax errors in `xppXPath20`. In the QT3 run of the Saxon
  profile 47 more cases pass (18,346 of 20,768).
- The higher-order functions of XPath 3.1 in the profile `xppSaxon`:
  `for-each`, `filter`, `fold-left`, `fold-right`, `for-each-pair`,
  `sort` (one to three arguments, stable, the code point collation only)
  and `function-lookup`, and the XPath 3.1 forms `tokenize#1` and
  `data#0`. Callbacks are converted to the declared function types
  (function coercion: a `filter` callback that returns no single
  `xs:boolean` raises XPTY0004) and called as dynamic calls (MaxDepth,
  the stack budget, FOER0000 for a callback of another evaluator); the
  loops need no stack per item (a fold over a million items).
  `function-lookup` finds user, host and XSLT functions of the static
  context and the built-ins of the profile, made in the focus of the
  call (it counts as a use of `position()` and `last()` for the
  optimizer, and an inline function that calls it belongs to its
  evaluator). In XPath 1.0 compatibility mode a static call takes the
  first item for a parameter of one item, as for the other built-ins.
  The Schematron loader rejects a `function-lookup` that is not a call
  with a literal name of a rule function or of a built-in other than
  `document()` and `function-lookup()`. A call of
  one of them is never kept for another evaluation. Three deliberate
  differences from Saxon are listed in the README (marks
  `sort-key-function`, `function-lookup-arity`,
  `function-lookup-current`). In the QT3 run of the Saxon profile 652
  more cases pass (18,998 of 20,768).
- Function items in XSLT and Schematron: closures in global variables,
  template variables, tunnel and `xsl:iterate` parameters, function types
  in `as`, and function calls in keys, sort and grouping keys and
  `xsl:number value` (cases `tests/data/xslt/function-item-*`, checked
  with Saxon). A function item at the top of the principal result or of
  an `xsl:result-document` raises SENR0001 (in element content and
  temporary trees XTDE0450, as before), and at the top of
  `xsl:message` its name is written (`fn:abs#1`, `f:x#1`, `function#2`
  for an inline function) instead of failing. A global variable is
  not in scope in its own declaration (XPST0008). A test data case may hold
  our result in a `NAME.ours` file where it differs from Saxon on
  purpose.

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
- `tools/run-xslt-tests.py` also runs the XSLT 3.0 cases of the test sets
  `higher-order-functions` and `function-lookup` and 37 XSLT 3.0 cases of
  other sets about function items (`XSLT30_CASES`); an XSLT 3.0 case
  without a source document and an initial template or mode starts with
  `xsl:initial-template`. 5,761 applicable cases (was 5,643), 5,461 pass
  (was 5,344).
- Two more cases where the XPath evaluator follows the specification
  instead of Saxon are listed in the README: a function item as an
  argument of an atomic type raises FOTY0013 (Saxon: XPTY0117 for one
  item in a dynamic call or to an inline function, XPTY0004 for some built-ins' argument with more items; mark
  `function-item-argument`), and the function item `function-lookup#2`
  takes the focus of the reference (mark `function-lookup-focus`).
- An `xs:untypedAtomic` for an `xs:numeric` parameter is cast to
  `xs:double`, so `(function($x as xs:numeric) { $x })(xs:untypedAtomic('+INF'))`
  gives INF (it raised FORG0001 by the rules of the `xs:numeric` cast);
  Saxon raises XPTY0004 where a dynamic call supplies the argument (mark
  `untyped-numeric-argument`).
- `tools/xslt-crosscheck.py` runs the XRechnung visualization release
  2026-12-03 (was 2026-01-31). Its HTML stage names the attachment
  download links with `generate-id()`, whose values are
  implementation-dependent: an HTML output whose only differences are
  those values (in the link, its `downloadData()` call and the
  attachment's `id`), in a one-to-one correspondence, counts as equal;
  the stage summary counts these outputs ("up to generate-id", 32 of
  the 86) and `--verbose` names them. Report and XR outputs must still
  be equal byte for byte.

### Fixed

- The XSLT functions (`doc`, `doc-available`, `document`, `key`,
  `format-number`, `unparsed-text`, `resolve-uri`, `system-property`
  and the others) convert their arguments to their signature in a
  static call outside backwards compatible processing, in a dynamic call
  and in a partial application alike: `doc(42)`, `doc#1(42)` and
  `doc(?)(42)` all raise XPTY0004 (`doc#1(42)` gave FODC0002,
  `doc-available#1(42)` false), an untyped value or `xs:anyURI` is
  taken (as Saxon).
- `format-number` in XSLT takes the empty sequence as the name of the
  unnamed decimal format (`format-number#3(12, '0', ())` raised
  XPTY0004), also in a backwards compatible stylesheet; an empty or
  blank name raises FODF1280 (it gave the unnamed format), as Saxon.
- `function-available('document', 2)` is true at run time (as
  `function-lookup` finds `document#2`); in `use-when` it stays false,
  as in Saxon.
- In `use-when`, `system-property#1`, `function-available#1` and `#2`,
  `element-available#1`, `static-base-uri#0` and `resolve-uri#1` have
  their signatures (`system-property#1 instance of function(xs:string)
  as xs:string` was false and removed the element).
- An inline function whose body calls or refers to `implicit-timezone`,
  `current-dateTime`, `current-date` or `current-time` belongs to the
  evaluator that made it (FOER0000 in another one), as one that calls a
  user function: it read the time zone and the clock of the evaluator
  that called it.
- In a backwards compatible stylesheet `deep-equal(1, 1, ())` is true
  (the default collation, as Saxon; it raised XPTY0004) and
  `xs:numeric((1, abs#1))` takes the first item before it is atomized
  (1, as Saxon; it raised FOTY0013).
- An `xs:untypedAtomic` argument for an `xs:NOTATION` parameter (an
  inline function, a function coercion) raises XPTY0117 in the Saxon
  profile, as for `xs:QName` (it raised XPTY0004).

## Releases

- [0.6.0](docs/changelog/0.6.0.md) - 2026-12-03
- [0.5.1](docs/changelog/0.5.1.md) - 2026-11-23
- [0.5.0](docs/changelog/0.5.0.md) - 2026-11-17
- [0.4.0](docs/changelog/0.4.0.md) - 2026-11-12
- [0.3.0](docs/changelog/0.3.0.md) - 2026-11-10
- [0.2.0](docs/changelog/0.2.0.md) - 2026-10-15
- [0.1.0](docs/changelog/0.1.0.md) - 2026-10-15

[Unreleased]: https://github.com/landrix/LandrixXML-for-Pascal/compare/v0.6.0...HEAD
