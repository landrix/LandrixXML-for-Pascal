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
- XPath variables by name: `SetVariable`, `SetVariableUtf8`,
  `SetVariableW`, `SetVariableNode` and `SetVariableResult` of
  `TLandrixXmlXPathEvaluator`.
- `TLandrixXmlXPathEvaluator.Create(nil)` evaluates without a document;
  `parse-xml` and its like failed there with an access violation.
- README: the section "API stability" says what stays compatible from
  1.0 on. What does not is marked `internal` in the units.

### Changed

- **API, check your code:** text without a suffix is the native `string`
  now, as in the rest of the library, and the UTF-8 form has the suffix
  `Utf8`. This concerns `TLandrixXmlSchematronResult` (`Id`, `Flag`,
  `Role`, `Test`, `Message`, `RawMessage`, `Location`, `Pattern`,
  `RuleContext`), `Title` and `Source` of `TLandrixXmlSchematronRules`,
  `Path` of `TLandrixXmlXsdValidationError` and
  `TLandrixXmlXPathEvaluator.EvaluateString`. All of them also have a
  `...W` form.
  **Delphi 6 to 2007 and Free Pascal compile the old code without a
  message**, but the text is now in the system code page instead of
  UTF-8 (Free Pascal: unless that is UTF-8, as usual on Linux and macOS)
  and loses the characters this one does not have; read as UTF-8 again
  it raises "Invalid UTF-8 byte sequence" or gives a wrong text. Use the
  `...Utf8` form where the program expects UTF-8. Delphi 2009 and later
  warn about an implicit conversion or need none.
- **API:** the XPath 3.1 profile is called `xppXPath31` and the regular
  expression mode `xrmXPath31`; the old names `xppSaxon` and `xrmXPath`
  still work.
- **API:** the node tests of the XPath syntax tree
  (`TLandrixXmlXPathNodeTest`) have the prefix `xpt` instead of `xnt`,
  which the node types of the DOM have too.
- **API:** `AddFile`, `AddStream` and `AddUtf8` of
  `TLandrixXmlXsltPackageLibrary` are `AddPackageFile`,
  `AddPackageStream` and `AddPackageUtf8`.
- The error of `MaxDepth` in XPath and XSLT has the code `xecLimit`, as
  those of the other limits; it had `xecXPath` or `xecXslt`.
- Numbers are compared faster: integers directly, and an untyped value
  with a list of numbers converts the value once.
- XPath 4.0: `lower-case` gives the final sigma at the end of a word; the
  other profiles are unchanged. `fn:error` has the result type `xs:error`,
  which is within every type, and `json-to-xml` that of the draft.
- XSLT 4.0: the parameters of a package are private, as the draft says:
  no other package refers to them, and both may have one of a name.
- XPath 4.0: `deep-equal` applies the option `ordered` also to the values
  of maps and the members of arrays.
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

### Fixed

- XSLT 3.0: a global parameter of a library package is known in the
  packages that use it directly only (`XPST0008` elsewhere, as in Saxon),
  no longer in those that use one of these.
- The error of a schema document that is not well-formed has its line,
  column and offset.
- A Schematron validator that checked a file and then a DOM document no
  longer names the file in the SVRL of the second one.
- XPath 4.0: an expression that begins with `declare namespace` knows the
  named types of the stylesheet; `document-node(element)` is the name
  `element`; `generate(...)[0 to 4]` stops; the collation
  `html-ascii-case-insensitive` orders by the lower-case letters; the
  string of a result with an empty JNode has no space too many; a map
  found by a path can be applied partially; `type-of` keeps every
  character of the name of a record type, also with Delphi 6 and 7, and
  tells names apart that differ in case only; the second parameter of
  `serialize#2` has the type of the draft.
- `format-number` with a percent or per mille sign multiplies a value of
  the type `xs:float` as an `xs:float`, as Saxon does.
- A function of a used package that calls itself calls the overriding
  function if one overrides it.
- `cdata-section-elements` works with the method `html` for elements in a
  namespace.
- An `xsl:message` whose content raises an error reports it instead of
  ending the transformation. It still ends with `terminate="yes"`, with
  `XTDE0450` (a map or function in the content of an element) and with an
  exceeded limit.
- `xsl:number` with `level="any"` is fast also when the nodes are not
  numbered in document order.
- An included or imported file that is no XML Schema document is the
  `SchemaFile` of the exception, with its own position; it named the
  document with the `xs:include`, which the message names now.
- A file of `TLandrixXmlXsltResolver.AddFile` that does not exist is a
  resource that was not found: `doc-available` is false, `xsl:include`
  raises `XTSE0165`. It was an `EFOpenError`.
- XML Schema: a file that a relative path of `AddLocation` names and the
  file itself are one document; `schemaLocation="D:/x.xsd"` is an absolute
  path on Windows; the error of a document that is no schema has the file
  and the position.
- XPath 4.0: `doc`, `doc-available` and the like with options find the
  registered documents also after `AddNamespacesFrom`.
- Schematron: a rule context that starts with rooted branches in
  parentheses, such as those of the CVD rules of XRechnung, is evaluated
  once and not for every node (the time grew with the square of the size
  of the invoice). The SVRL has the `schemaVersion` of the schema. The
  error of an unknown `defaultPhase` has the file and the line.
- Schematron: `p` in a rule is documentation. Rules with two variables of
  one name in a function or a variable that hides another one raise
  `xecUnsupported` with the file and the line.
- XSLT 4.0: the pattern `namespace::(p|q)` matches these prefixes only;
  a template rule with `as="xs:error"` fits every type of its mode;
  `xpath-default-namespace="##any"` works for type names and in
  `xsl:number`; `capture` of `xsl:accumulator-rule` copies the node;
  `ordinal` of `xsl:number` takes `no`, `false` and `0`;
  `system-properties()` has the XSLT properties; `regex-group` takes
  untyped values and types derived from `xs:string`; `xsl:evaluate` takes
  any sequence as the context value; `xsl:number` numbers JNodes, and
  `document()`, `xsl:on-empty` and `xsl:where-populated` take them;
  `function-available(?, 1)` and its like take an `xs:QName` in static
  expressions; `type-available` uses the default namespace of element and
  type names; a default namespace that `extension-element-prefixes` names
  is not copied to the result; `xnode()` and `Q{uri}p:name` have the
  default priority of the draft; `id()` may follow `doc()` in a pattern;
  the method `html` writes custom elements inline and raises `SERE0008`
  for a character in `script` or `style` that the encoding does not have;
  a module included twice in one stylesheet level counts once; a global
  variable without `as` that is overridden has the type the draft gives it.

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
