# Changelog

All notable changes to this project are documented here: the changes
since the last release in this file, each release in a file of its own
under [docs/changelog](docs/changelog) (moved there when it is released).
The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [Unreleased]

### Added

- XPath 3.1 (profile `xppSaxon`, so also XSLT and Schematron): the
  functions `fn:apply` (FOAP0001 if the array has not as many members as
  the function has parameters), `fn:parse-ietf-date` (the grammar of
  F&O 3.1 section 9.9.1, FORG0010 for other input), `fn:collation-key`
  (the key is the UTF-8 form of the string as `xs:base64Binary`, for
  `html-ascii-case-insensitive` with the letters a-z in upper case), `fn:element-with-id`
  (as `fn:id`: the IDs are the `xml:id` attributes; also as the start of
  an XSLT pattern), `fn:default-language` (always `en`, no locale is
  read), `fn:environment-variable` and
  `fn:available-environment-variables` (the environment of the process
  is never shown: the empty sequence), `fn:uri-collection` (no
  collections, the errors of `fn:collection`), and `fn:nilled` and
  `fn:document-uri` without an argument (the context item). All of
  them also as named function references and through
  `fn:function-lookup`. `parse-ietf-date` follows the grammar where
  Saxon does not: seconds with a fraction may end the input, and the
  year `0000` is the year 0 (Saxon gives the year -0001). Cases checked with Saxon:
  `tests/data/xpath/functions31`.
- XPath 3.1 and XSLT: the collation
  `http://www.w3.org/2005/xpath-functions/collation/html-ascii-case-insensitive`
  (F&O 3.1 section 5.3.4) in every function with a collation argument,
  in the `collation` attributes of `xsl:sort`, `xsl:for-each-group`,
  `xsl:key` and `xsl:merge-key`, and as the default collation:
  `[xsl:]default-collation` in XSLT, the new property `DefaultCollation`
  of `TLandrixXmlXPathStaticContext` in XPath. It was rejected before. A
  relative collation URI is resolved against the static base URI, also
  in the function calls (FOCH0002 before). Declarations of one key with
  different collations are `XTSE1220`. Cases checked with Saxon:
  `tests/data/xslt/collation-html-ascii`, `collation-default-html`.
- XPath 3.1 (profile `xppSaxon`): the types `xs:dateTimeStamp` (also the
  type of `current-dateTime()`) and `xs:error`, and the list types
  `xs:NMTOKENS`, `xs:IDREFS` and `xs:ENTITIES` in constructor functions
  and casts. A cast to `xs:anySimpleType` is XPST0080 and one to an
  unknown type XQST0052, both were XPST0051. `system-property()` gives
  `1.1` for `xsl:xsd-version` (was `1.0`).
- XPath 3.1 (profile `xppSaxon`): the year 0 of XML Schema 1.1.
  `xs:date('0000-01-01')` is a date, date arithmetic passes through it
  (`xs:date('0001-01-01') - xs:dayTimeDuration('P1D')` is `0000-12-31`,
  was `-0001-12-31`). The XPath 2.0 profile and the XML Schema validator keep
  the calendar of XML Schema 1.0, which has no year 0.
- XSLT 3.0: composite keys. `xsl:key composite="yes"` makes the whole
  value of the key one key value, and `key()` then takes its second
  argument as one value (`key('emp', ('Tim', 'Lee'))`); declarations of
  one name that differ in `composite` are `XTSE1222`.
  `xsl:for-each-group composite="yes"` with `group-by` or
  `group-adjacent` makes the whole value one grouping key (the empty
  sequence too; `group-adjacent` may then give any number of values)
  and `current-grouping-key()` gives the sequence. The parts are
  compared as single keys are: numbers by value, dates and times
  without a time zone in the implicit one. Both were rejected as
  unsupported before. Cases checked with Saxon:
  `tests/data/xslt/key-composite` and `group-composite`.
- XSLT 3.0: `xsl:number start-at`, an attribute value template with the
  integers the numbers start at instead of 1, one per level and the
  last one for the further levels, also with `value` (`XTSE0020` for a
  literal value of another form, `XTDE0030` for a computed one). It was
  rejected as unsupported before. Case checked with Saxon:
  `tests/data/xslt/number-start-at`.

- HTML 4 output: `method="html"` with `version` (`output-version` of
  `xsl:result-document`) or `html-version` 4.0 or 4.01, also with
  `SetOutputProperty` and `fn:serialize` (with an options map only
  `html-version` 4.01), was rejected as unsupported. It is now written as Saxon
  writes it: no DOCTYPE unless one is asked for, `source`, `track`, `wbr`
  and `keygen` with end tags, elements in a namespace (XHTML too) with
  their prefixes and `<p/>` when empty, SERE0014 for the control
  characters U+0080 to U+009F in escaped text and attribute values. Cases `tests/data/xslt/html4*`.
- Output in windows-1252 (`cp1252`) and ISO-8859-15 (`latin9`), with
  `xsl:output`, `SetOutputProperty` and `fn:serialize`; they were
  rejected as unsupported. A character the encoding does not have is
  treated as with ISO-8859-1. Cases `output-windows-1252`,
  `output-iso-8859-15` and `html-windows-1252`.
- `unparsed-text()`, `unparsed-text-lines()`, `unparsed-text-available()`
  and the encoding of a text resource (`AddTextResource`, also for
  `json-doc()`): Windows-1252, ISO-8859-15 and US-ASCII with their usual
  alias names (`cp1252`, `latin9`, `ascii`). They were FOUT1190 before (false
  with `unparsed-text-available()`); a byte the encoding does not define
  still is. Case
  `tests/data/xslt/unparsed-text-encodings`.
- `format-date()`, `format-dateTime()` and `format-time()`: a width
  modifier on the am/pm component and on a time zone, and the time zone
  as a name (`[ZN]`, `[Zn]`, `[ZNn]`), were rejected as unsupported. They
  are written as Saxon writes them: for am/pm a maximum width of 2 or 3
  gives `pm` (`PM`, `Pm`), a maximum of 1 `p`, and nothing is padded; a
  time zone name is the offset (`+01:00`) and `Z` (`z` for `[Zn]`) for
  UTC; a width on a time zone without a format token chooses one or two
  hour digits (minimum 1 or `*`, otherwise two) and leaves out minutes
  of zero when the maximum is at most the hour digits plus two, and is
  ignored with a format token. Cases `format-ampm-width` and
  `format-zone-name`.
- `format-number()`: an exponent in the picture (`0.00e0`), and
  `exponent-separator` on `xsl:decimal-format`. Case
  `format-number-exponent`.
- XSLT: a decimal format in a namespace (`name="f:de"`, or an EQName);
  `format-number()` resolves the prefix with the namespaces of the calling
  expression, also in `xsl:evaluate`. Case `decimal-format-names`.
- `xsl:number`: numbers above 2147483647, of any size (case
  `number-large`), the digits of every decimal digit family (Unicode 6.2) and
  the Greek alpha as format token, and every other token of ASCII letters and
  digits (`ii`, `b`, `wW`), of which the first character counts (cases
  `number-tokens` and `number-greek`). `format-integer()` takes the Greek
  alpha too. All were rejected as unsupported before.
- `format-date()`, `format-dateTime()` and `format-time()`: the modifier
  `t` (`[Z00:00t]` gives `Z` for UTC), a modifier without a format token
  (`[Do]`), letters after a digit (`[D1w]`) and a separator other than
  the colon in a time zone (`[Z00.00]`). Case `format-date-modifiers`.

- XSLT: `node-set()` of EXSLT (`http://exslt.org/common`) and MSXML
  (`urn:schemas-microsoft-com:xslt`), which stylesheets for XSLT 1.0
  call on a temporary tree. It gives its argument.
- `TLandrixXmlXPathTree.Clear`.

### Changed

- Removed: the function `LandrixXmlDoubleToInteger` (unit
  `LandrixXmlDouble`) and the field `ReferenceError` of
  `TLandrixXmlXPathFunctionDef`. The library did not use them. For the
  former, `LandrixXmlDecimalRound(LandrixXmlDoubleToDecimal(A), 0,
  xdrDown)` gives the exact integer part.
- XSLT: a string given to the transformer or the stylesheet
  (`SetParameter`, `SetInitialTemplateParameter`, `AddFunctionArgument`,
  `SetStaticParameter`) must be UTF-8 (`xecInvalidUnicode`) of
  characters XML allows (`xecInvalidArgument`). A form feed went into
  the result as `&#xc;`, which no XML parser reads.
- XPath: `fn:doc`, `fn:doc-available`, `fn:unparsed-text`,
  `fn:unparsed-text-lines`, `fn:unparsed-text-available` and
  `fn:json-doc` resolve a relative URI against
  `TLandrixXmlXPathStaticContext.BaseUri` if that is set to an absolute
  URI, before they look it up among the documents and text resources
  added to the evaluator. Without a base URI it counts as written, as
  before.
- Schematron rule files: a function with two results and a missing or
  empty attribute the format needs (such as a `let` without `name`) are
  `xecSchema`.
- XPath and XSLT, faster on large documents:
  - `map:merge` with a few entries before a large map, as in
    `fold-left(..., map{}, function($m, $i) { map:merge((map:entry(...),
    $m)) })`, shares the large map instead of building it anew (10,000
    entries: 0.5 instead of 100 seconds);
  - `//item[@id = $value]`, evaluated repeatedly (typically with
    `current()/@ref` in a loop), uses an index of the attribute values
    of the document from the second time on, as `/list/item[@id =
    $value]` did before (10,000 lookups among 10,000 items: 0.2 instead
    of 24 seconds);
  - `key()` with a sequence that has the same value many times looks
    its nodes up once per value (10,000 values, two of them different:
    0.1 instead of 7.8 seconds);
  - a call of a partial application of an inline or built-in function no
    longer copies the arguments bound before, except those of a
    parameter with a declared type (10,000 calls with a
    sequence of 10,000 nodes: 0.5 instead of 4 seconds).
- XSLT: `key()` with an untyped value (a node, an `xs:untypedAtomic`)
  found no key whose value is typed, such as one made with
  `use="xs:integer(@id)"` or `xs:date(@d)`, because the value was
  compared as a string only (XSLT 3.0 section 20.2). As in Saxon it is
  now also cast to the type of every kind of typed value the key has in
  the document (`xs:decimal` for integers and decimals, `xs:duration`
  for the durations, else the type itself), so `key('k', @ref)` finds
  the node; a value that cannot be cast raises `FORG0001`, where the
  call gave the empty sequence before. Not for composite keys and
  `xs:QName` values. Case `tests/data/xslt/key-untyped-value`.

- XSLT: without an output method, the implicit result with an `html`
  root element in the XHTML namespace is written with the `xml` method
  when the principal stylesheet module has a version below 2.0, as in
  Saxon (XSLT 3.0 section 26.2); it was `xhtml` before (indented, with a
  Content-Type `meta`). Name `method="xhtml"` in `xsl:output` to keep
  that. Case `tests/data/xslt/backwards-xhtml-default`.
- XPath and XSLT: the URI made from a file name (`base-uri()`,
  `document-uri()` and `static-base-uri()` of a document or stylesheet
  loaded from a file, the `documents` of SVRL) keeps the characters
  outside ASCII as they are: `file:/D:/Rechnungen/Müller.xml`, where it
  was `M%C3%BCller.xml`. ASCII characters a path may not contain are
  percent-encoded as before (`%20` for a space). A stylesheet that
  takes the file name from `base-uri()` so gets the name as written.
- README, "XSLT: the specification, not Saxon": four differences that
  were there without an entry are listed now, each with a case and its
  mark: `case-order` without a collation (code points, not a language
  order), the weekday name with a maximum width of 2, the override of a
  package variable made public through `xsl:expose`, and the byte order
  mark with UTF-16BE/UTF-16LE, which Saxon leaves out also for `html`
  with UTF-16BE and for `json` and `adaptive`. No behaviour changed.
- Schematron: a compiled rule file (`LoadFromFile`, `LoadFromUtf8`,
  `LoadFromDocument`) with content the format does not have is rejected
  with `xecSchema` and the line of the rule file (and the Schematron
  source line where the rule or check around it records one): an
  unknown or misspelt element at any level, an element of another
  namespace, an unknown attribute (also one of another namespace) and
  text outside `text` and `document`. Before, unknown children of
  `pattern`, `rule`, `function` and of the elements without content and
  all unknown attributes were skipped, so a misspelt `assert` gave a rule
  that checked nothing. Namespace declarations, comments and processing
  instructions are still allowed; the rule files of
  `TLandrixXmlSchematronCompiler` and `tools/sch-compile.py` load as
  before.
- `tools/xslt-crosscheck.py` takes the Peppol examples from the Peppol
  BIS Billing release 3.1.0; the configuration that validates them is
  still 3.0.21, the newest one.
- XSLT: `xsl:number` with a `count` pattern that is an element name, or
  several joined by `|` (`count="item"`, `count="cac:InvoiceLine |
  cac:CreditNoteLine"`), compares the names of the nodes instead of
  evaluating the pattern for each of them. The XSLT scenario of
  `tools/bench.py` (5,000 numbered rows among 20,000 siblings) takes 1.2 s
  instead of 8.2 s.

- XSLT: temporary trees (the values of variables with content, nodes made
  in a stylesheet function, a template or an iteration) are freed when
  the function, template, `xsl:for-each`, `xsl:for-each-group` or
  `xsl:iterate` iteration that made them ends and its result has no node
  of them; before they stayed until the end of the run. The trees at
  hand stay when it gives a map, an array or a function item, reads a
  document or a global variable for the first time or raises an error
  with a value; what is made inside `xsl:try` is freed after it. A tree
  made by `json-to-xml()`, `parse-xml()` or `parse-xml-fragment()` stays
  as before. The first step
  of the XRechnung visualization of an invoice with 100 long lines takes
  29 MB instead of 498 MB. Results, document order and `generate-id()`
  do not change. Case `temporary-trees-released`.

- XPath: a general comparison with `=` and a long list of strings
  (`cbc:ID[. = $codes]`, `//cbc:ID = $blocked`) looks the values up in a
  hash table of the list, which is kept while the same list is compared
  again, instead of comparing every pair: 5,000 IDs against 10,000
  strings take 0.1 s instead of 3 s. Results and errors do not change.

- XPath: `distinct-values()` compares numbers, dates and durations
  through a hash table, as it did for strings: 30,000 different decimal
  numbers take 0.2 s instead of minutes. Results do not change.

- Predicates such as `preceding-sibling::*[name(.) = name(current())]` and
  `*[local-name() = 'x']` compare a name about once and not once per
  item: counting equal siblings of 1,500 elements takes 1.2 s instead
  of 93 s, the XR stage of the XRechnung visualization for an invoice with
  100 lines 3.7 s instead of 31 s.

- A list that grows by one expression at a time (`$list, $x` in
  `fold-left()`, `xsl:iterate` or a recursive template) is
  extended and not copied at every step: `fold-left()` over 40,000 items
  takes 0.3 s instead of 62 s, `xsl:iterate` over 20,000 items 0.2 s
  instead of 29 s.

- A general comparison with a range (`$c = (32 to 55295)`) compares
  integers with the bounds and no longer makes the integers of the range:
  the test of a character against the ranges of XML takes no time and no
  memory, and such a range may have more than 10,000,000 integers.

- `number()`, the comparisons of XPath 1.0 compatibility mode and
  `castable as` with xs:double, xs:decimal or xs:integer test a string
  without raising an exception inside, which halves the time for lists
  with many values that are no numbers.

### Fixed

- XSLT: `TransformToTree` left a half built target tree after an error;
  it holds only the document node now.
- XSLT: the base URI and `document-uri()` of a file whose name has a
  space, read by `doc()` or `document()` through a relative reference,
  have `%20`.
- `format-number()`: grouping separators were repeated to the left also
  when the picture leaves a place of them out: `0000,000` gave
  `123,456,789` instead of `123456,789`. Case `format-number-regular`.
- `format-date()` and its siblings: a roman numeral is padded with
  spaces to a minimum width (`[MI,4]`), and the maximum width cuts a year
  written in roman numerals to its last decimal digits (`[YI,2-2]`: 2003 is `III`); the calendar (`[C]`) is neither
  cut nor padded; a time zone has two hour digits at most (`[Z00000]`
  gave `+00100`). Case `format-date-modifiers`.
- `xsl:number ordinal` with a format token such as `2` wrote the ordinal
  suffix; it is written for tokens that start with `0`, `1`, `x` or `X`,
  as Saxon does, up to the Int64 range (case `number-tokens`).
- XSLT: `xsl:for-each-group` puts an `xs:decimal` and an equal
  `xs:float` key into one group (0.1 and `xs:float('0.1')`), as
  `fn:distinct-values` and Saxon do; they made two groups. Case
  `group-key-float`.
- XSLT: `key()` compared integers and decimals as `xs:double`, so with
  `use="xs:integer(.)"` numbers of more than 15 digits that differ only
  at the end (an SSCC) were found for each other. Two integers or
  decimals are compared exactly now, as `eq` does (case
  `tests/data/xslt/key-long-number`; Saxon returns another node there,
  see the README).
- XSLT patterns (checked with Saxon, case
  `tests/data/xslt/pattern-error-parts`):
  - `match="$rows[1]"` on a variable with several nodes without parent
    matched each of them, not only the first one;
  - an error in the right operand of `except` made the node match
    (`line except line[xs:decimal(@amount) le 0]` with an `amount` that
    is no number); it does not match now;
  - an error in a predicate before one with a position made all siblings
    in a temporary tree without document node (a variable
    `as="element()"`) fail to match, not only those from the failing
    one on;
  - `match="doc('x.xml')//item"` with a document that is not there ended
    the transformation with `FODC0002`; it matches nothing now;
  - `document-node()` in parentheses with more steps
    (`match="(document-node() | Batch)/Invoice"`) matched nothing (case
    `pattern-document-node`).
- XSLT, stylesheet errors that were not reported (one case each, checked
  with Saxon): an attribute `visibility` on a local `xsl:variable`
  (`err-local-visibility`) or on `xsl:override` (`err-override-attribute`)
  is `XTSE0090`; an abstract function, template or attribute set with
  content is `XTSE0010`, an abstract variable with a value `XTSE0620`
  (`err-abstract-*`).
- Schematron rules, context of a rule:
  - `.[...]` was not tested on attributes, only on the other nodes;
  - an expression that is no XSLT pattern is `XTSE0340` now:
    `cac:InvoiceLine or cac:CreditNoteLine` was accepted and never fired;
    a context with a step on the parent axis outside a predicate
    (`cbc:ID/..`) was accepted and fired.
- Schematron rule files: a prefix bound to two namespaces and an embedded
  document in a file of format 1 are `xecSchema`; the error for a `line`
  attribute where none is allowed names the source line of the rule.
- Schematron: `fn:path` on a document embedded in the rules was not safe
  when validators in several threads share the rules.
- XPath: an expression that is not valid UTF-8 (on Delphi 6 to 2007 a
  literal with umlauts passed as it is) was accepted and could give wrong
  results; it is `XPST0003` now.
- Regular expressions: `^.{1,50000}$` was `xecLimit` although the same
  expression with a larger upper limit was accepted.
- XSLT: `xsl:copy-of`, `copy-of()`, `snapshot()` and other deep copies
  lost an `xmlns=""` on an element with a prefix (`<s:element xmlns=""
  ref="abcd"/>` below an element with a default namespace), so a QName
  in its content got the default namespace of the parent. The element
  has the default namespace of the place of the copy now, if there is
  one, as in Saxon (case `copy-of-undeclared-default`).
- XSLT: `generate-id()` without an argument in a static expression could
  give the id of the first context item for all others (case
  `static-focus-generate-id`).
- `TLandrixXmlXsltTransformer.TransformToTree` with the source tree as the
  target emptied the source and transformed nothing; it raises
  `xecInvalidArgument` now and leaves the tree as it is.
- `map:find` returned the matches in the value of the key after those in
  entries that stand before it in the map. They follow the value now, as
  the function is defined.
- `fn:apply` with an array of another evaluator read its nodes in the
  wrong document; it raises `FOER0000` now, as every other access.
- `round-half-to-even` in the XPath 2.0 profile accepted an empty second
  argument when the first was empty (now `XPTY0004`; `xppSaxon` is
  unchanged).
- The URI of a file name with a no-break space or another space outside
  ASCII could not be used to resolve a relative reference; such spaces
  are percent-encoded now.
- XSLT, one case each in `tests/data/xslt`, all but the last as Saxon:
  - `xsl:copy-of` wrote a space between two atomic values with an empty
    temporary document between them (`copy-of-empty-document`);
  - a zero-length text node in an element built in `xsl:try` counted as
    content, so an attribute after it was `XTDE0410`
    (`try-empty-text`);
  - `xsl:on-non-empty` in `xsl:iterate` could see the parameters of the
    next iteration (`iterate-on-non-empty`);
  - an attribute alone as a final result is `SENR0001`, not `XTDE0420`
    (`err-attribute-result`);
  - after an empty copy that `xsl:where-populated` dropped, the next
    copy with a relative `xml:base` lost the base URI it is resolved
    against (`where-populated-base`).
- XML Schema: `ValidateFile` with a file that cannot be read or decoded
  left the errors of the document validated before in `Errors`.

- XSLT: `xsl:number` rejected every `format` with a character outside
  ASCII as unsupported, also when it was only punctuation around or
  between the tokens (`format="§ 1"`, `"«1–a»"`, `"1°"`), and the error had
  no code. Such characters are punctuation of the format now, as the
  ASCII ones (case `tests/data/xslt/number-format-punctuation`, checked
  with Saxon). The error of a format token that is still unsupported is
  `FOER0000` with the position of the instruction.

- Documentation: the README now says that a file that cannot be opened
  raises the exception of the RTL's file stream (`EFOpenError`), not
  `ELandrixXmlError`; that an XPath pattern with a back-reference is not
  matched in linear time; that an output setting the serializer does
  not support is a plain `ELandrixXmlError`; and it names the 137
  failing cases of the W3C XSLT suite. `apply` is no longer listed as
  missing, the size of the test runner is current (about 400 test
  cases), and the comment on `MaxDepth` names the code it raises.
- XML Schema validation: the memory of the collected errors is
  bounded. Every error keeps the path of its element, which names all
  ancestors, so an instance with a very long element name kept its size
  once per error (an instance of 416 KB took 211 MB, with `MaxErrors`
  at its default of 1000). `MaxErrors` now also bounds the messages and
  paths kept: more than 65,536 per allowed error together (characters of
  the message, UTF-8 bytes of the path) stop the
  validation with `Truncated`, as too many errors do (the first error
  is always kept). `MaxErrors := 0` still means no limit.
- XSLT: a transformation that writes very many result documents
  (`xsl:result-document` once per record) took quadratic time, as the
  list of the URIs written was searched from its start for each new one
  (20,000 result documents: 0.4 s, was 7.4 s). The list is sorted now.
- Writer: after one element with very many attributes, every later
  element with 13 or more attributes cost time in proportion to that
  first element, because the table of the duplicate check was cleared
  in its largest size ever. Saving a DOM of such a document was
  quadratic (3.8 MB with one element of 200,000 attributes and 20,000
  elements of 13: 0.2 s, was 13.8 s). Only the part of the table the
  current start tag needs is used now.
- XPath: `distinct-values()` was slow for many strings with a common
  tail (`00001.pdf`, `1234.00`, `RE00001/2026`): its hash table took the
  slot from the low bits of an unmixed hash, so such values shared a few
  slots (100,000 values `000001.pdf`: 0.03 s, was 46.7 s). It uses the
  salted hash of the library now, as the other tables keyed by values
  of a document do.
- XPath: two expressions of the e-invoice rules took quadratic time on
  a long value, so a small document could keep a validation busy for
  minutes. A predicate made of variables and numbers only, such as
  `$digits[$i + 1]` in a loop over `$i` (the check digit of a GLN in
  the Peppol rules), was evaluated for every item of the sequence; it
  is now evaluated once and the item taken by its position (an endpoint
  identifier of 8,000 digits: 0.3 s, was 270 s). In `some` and `every`,
  an operand of the `and` or `or` in the condition that depends on no
  local variable was evaluated for every item of the loop; it is now
  evaluated once per loop, when it is first needed (rule BR-DE-18 of
  XRechnung with a payment terms note of 4,000 lines: 0.5 s, was 254 s).
- Schematron: the memory of the results is bounded. Each result keeps
  its location, a path that names every ancestor with its namespace
  URI, so a small document with a long namespace URI and deep nesting
  could make the results take hundreds of megabytes (14 KB of input
  gave 405 MB with the EN 16931 rules). `MaxResults` now also bounds
  the messages and locations kept: more than 64 KB per allowed result
  together, 64 MB with the default of 1000, stops the validation with
  `Truncated`, as too many results do. The fired rules kept with
  `RecordFiredRules` have a bound of their own (that much plus 2 KB for
  every node of the document). `MaxResults := 0` still means no limit.
  The location path is also built in one pass now (it was copied once
  per level).
- XSLT, default resolver on Windows: a `file:` URI that names another
  machine in its path was still opened as a network path
  (`file:////server/share/x.xml`, also with the slashes or backslashes
  percent-encoded, e.g. `file:%5C%5Cserver%5Cshare%5Cx.xml`); only the
  form with the host in the authority (`file://server/share/x.xml`) was
  refused. A stylesheet that passes a URI taken from the source document
  to `doc()`, `document()` or `unparsed-text()` could so be made to
  connect to a host the document names. On Windows only a path that
  begins with a drive letter is read now (`file:///D:/x.xml`); every
  other path is refused, as a host is. A resolver of the application
  can still map such URIs.
- XSLT: grouping keys (`xsl:for-each-group`) and key values (`xsl:key`,
  `key()`) that are `xs:dateTime`, `xs:date`, `xs:time` or Gregorian values
  without a time zone are compared in the implicit time zone, as `eq`
  compares them: `xs:dateTime('2026-01-01T12:00:00')` and
  `xs:dateTime('2026-01-01T12:00:00Z')` are one group with the implicit
  time zone UTC (they were two, and `key()` did not find the node). Two
  `xs:time` values are the same key only at the same point of one day:
  `23:00:00-05:00` and `04:00:00Z` are two groups (they were one).
- XSLT: a match pattern with a predicate that reads the position, other
  than `[1]` and the like, took quadratic time in the number of
  siblings: `match="item[position() mod 2 = 0]"` (every other row),
  `item[position() > 1]` (all but the first) or
  `item[position() > last() - 3]` evaluated the step from the parent,
  with the predicate for every sibling, once for each node the pattern
  was tried on. The nodes a step selects from a parent are now kept for
  the next nodes with that parent, if the predicates read nothing but
  the node, its position and the document (no `current()`, no local
  variable, no call that may give another value) and no more than 32
  such patterns are tried for the same nodes. A list of 2,000 items
  with such a template takes 0.3 s instead of 43 s, one of 20,000 items
  0.5 s; a table of 20,000 rows of three cells with templates for the
  even rows and for all cells but the first 2.4 s (2,000 rows: 0.4 s,
  was 43 s). The same holds for a pattern that is evaluated from the
  root of the document (a parenthesized step with such a predicate,
  `(item)[position() mod 2 = 0]`, or a predicate that fails with a
  dynamic error on one of the siblings before one that reads the
  position): it is evaluated once for the document, not once per node
  (the parenthesized step on 2,000 items: 0.2 s, was 52 s).
- `xsl:number` in a template that is applied to the children of one
  element counted the preceding siblings anew for every child, and with
  `level="any"` the nodes from the start of the document: quadratic in
  the number of children. The last number of an instruction is now kept
  per parent (for `level="any"` per document; without `count` for each
  element name) and counted on from, if
  the instruction has no `count` or one made of element names
  (`count="item | note"`) and, for `level="any"`, no `from`. A list of
  20,000 items: `<xsl:number/>` 0.14 s instead of 22 s,
  `level="any"` 0.13 s instead of 52 s; the cells of a table of 5,000
  rows numbered with `level="multiple" count="item | cell"` together
  with three numbers per row 0.2 s instead of 11.6 s. Other `count`
  patterns and `level="any"` with `from` are counted as before.
- `key()` copied and sorted the nodes of the key value on every call,
  so the grouping idiom of XSLT 1.0
  (`item[generate-id() = generate-id(key('k', @g)[1])]`) was quadratic
  in the size of a group. A call for one key value in the whole
  document now returns the nodes as they were put in order at the first
  call. 20,000 items in 10 groups: 0.5 s instead of 9.6 s; 80,000 items:
  1.9 s instead of 160 s.
- A match pattern with a predicate that fails for one of the siblings
  (a cast such as `item[xs:integer(@n) > 0]` on a value that is no
  number) followed by one that calls `position()`
  (`[position() mod 2 = 0]`) matched no item of that parent. As in
  Saxon the items before the failing one are now matched by their
  position; a predicate that needs `last()` still matches none.
- A step on a reverse axis (`preceding-sibling::x`, `ancestor::*`,
  `preceding::x`) sorted its nodes into document order although they
  only had to be turned round: `count(preceding-sibling::x)` for each
  of 4,000 siblings takes 1.2 s instead of 4.2 s.
- The sibling idioms of XSLT 1.0 stylesheets, a count or sum over the
  preceding or following siblings of every element, cost 2.5 to 5.5
  microseconds per sibling visited, now 0.3 to 0.6. The name of a step
  is no longer looked up for every element it starts from, a predicate that
  compares an attribute with a value that does not depend on the context
  item (`[@t = 'a']`, `[@t = current()/@t]`) no longer evaluates that
  value for every sibling, and most xs:double sums and the parsing of
  numbers of up to 15 digits use 64-bit integers. For each of 4,000 siblings:
  `sum(preceding-sibling::x/@a)` 4.7 s instead of 20 s,
  `count(preceding-sibling::x[@t = 'a'])` 2.3 s instead of 25 s,
  `count(following-sibling::x[@t = current()/@t])` 2.3 s instead of 44 s.
- A single character counted up to a very large number, as in
  `^(.{1,6826666})$` (the Portuguese rules CIUS-PT), was refused with
  `xecLimit`. If only the upper limit is too large for the compiled
  program (the lower one is below 50,000), it is now compiled without
  it, which is the same for every string of at most that many
  characters; a longer one is `xecLimit`.

## Releases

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

[Unreleased]: https://github.com/landrix/LandrixXML-for-Pascal/compare/v0.6.4...HEAD
