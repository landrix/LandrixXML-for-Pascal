# LandrixXML for Pascal

A small, fast and dependency-free XML library for **Delphi 6 through
Delphi 13** and **Free Pascal 3.2+**: a pull reader, a streaming writer, a
DOM and locale-independent conversion helpers for XML Schema values, and
on top of them, as optional units, XML Schema 1.0 validation, XPath 3.1,
Schematron and XSLT 3.0.

> **Status:** version 1.0.0. The documented API stays compatible in every
> 1.x; see [API stability](#api-stability) and the [CHANGELOG](CHANGELOG.md).

**Built on it:**

- [EInvoice for Pascal](https://github.com/LandrixSoftware/EInvoice-for-Pascal):
  electronic invoices for Delphi and Free Pascal (XRechnung,
  ZUGFeRD/Factur-X, Peppol BIS Billing, UBL and CII)
- [GAEB for Pascal](https://github.com/LandrixSoftware/GAEB-for-Pascal):
  read, write, check and convert GAEB DA XML files (bills of quantities,
  bids and awards)

## Features

- **No dependencies:** only `SysUtils`, `Classes` and `Contnrs`. One code
  base for Ansi Delphi (6 to 2007), Unicode Delphi (2009 to 13, Win32 and
  Win64) and Free Pascal (Windows, Linux, macOS).
- **XML 1.0 with namespaces:** well-formedness is checked strictly, errors
  carry an error code, line, column and byte offset.
- **Input encodings:** UTF-8, UTF-16 LE/BE, ISO-8859-1, ISO-8859-15,
  Windows-1252 and US-ASCII; everything is converted to UTF-8 internally.
- **Pull reader** (`TLandrixXmlReader`) for large files, with zero-copy
  access to names and values.
- **Streaming writer** (`TLandrixXmlWriter`) with correct escaping, namespace
  checks, optional indentation that never alters mixed content, and base64
  output for attachments.
- **DOM** (`TLandrixXmlDocument`) with search by namespace and local name,
  mixed content (GAEB long texts), line and column per node, and saving
  through the writer; optionally with namespaces for prefixes a document
  fails to declare.
- **Conversion helpers** for `xs:decimal` (`Currency`, `Double`), integers,
  `xs:boolean`, `xs:date`, `xs:dateTime`, `xs:time`, the CII date formats
  102 and 610, and base64 – all independent of locale settings.
- **Safe by default:** no DTD processing, no expansion of entities declared
  in a DTD (the five predefined entities and character references are
  supported), no network access, nesting depth limit (256 by default).
  Reading a document opens no other file; schemas, Schematron sources and
  XSLT stylesheets read the local files they name (see
  [Files a stylesheet reads](#files-a-stylesheet-reads)).
- **XML Schema 1.0 validation** (`TLandrixXmlXsdValidator`) while reading
  or on a DOM, with include, import and redefine, identity constraints and
  error positions; schemas from files or from memory; 39,218 of the 39,336
  applicable tests of the W3C XML Schema Test Suite pass.
- **XPath 3.1** (`TLandrixXmlXPathEvaluator`) with maps, arrays, higher
  order functions, JSON and serialization, in a second profile strict
  XPath 2.0; 20,824 of the 21,048 applicable cases of the W3C test suite
  QT3 pass. A third profile with the drafts of
  [XPath 4.0](#xpath-40-experimental) is experimental.
- **Schematron** for electronic invoices (EN16931, XRechnung, Peppol BIS,
  Factur-X/ZUGFeRD), from ISO Schematron sources or compiled rule files,
  on disk or in memory, with SVRL output; the 86 instances of the KoSIT
  XRechnung test suite give the results of the KoSIT validator.
- **XSLT 3.0** (`TLandrixXmlXsltStylesheet`,
  `TLandrixXmlXsltTransformer`) with packages, accumulators,
  `xsl:merge`, `xsl:evaluate`, maps and the output methods xml, html,
  xhtml, text, json and adaptive; without streaming and schema
  awareness. 7,695 of the 7,861 applicable cases of the W3C XSLT test
  suite pass, and the KoSIT report and the XRechnung visualization come
  out byte for byte as from Saxon (but for the values of
  `generate-id()`).
- **Tested on every toolchain:** one test runner, the W3C suites and a
  leak check on Delphi 6, 7 and 13 and on Free Pascal for Windows,
  Linux and macOS; details under "Conformance and tests".

## Units

| Unit | Contents |
|---|---|
| `LandrixXmlBase` | string types, UTF-8/UTF-16 conversion, `ELandrixXmlError`, byte buffer, base64 |
| `LandrixXmlEncoding` | input encoding detection and conversion (used by the reader) |
| `LandrixXmlReader` | pull reader `TLandrixXmlReader`, push adapter `TLandrixXmlHandler` |
| `LandrixXmlWriter` | streaming writer `TLandrixXmlWriter` |
| `LandrixXmlDom` | `TLandrixXmlDocument`, `TLandrixXmlNode` |
| `LandrixXmlConvert` | `xs:*` value conversion |
| `LandrixXmlDecimal` | exact `xs:decimal`/`xs:integer` arithmetic with Saxon-compatible division (first of the optional validation units; the units above do not use it) |
| `LandrixXmlDouble` | `xs:double` and `xs:float` in software (IEEE 754 bit pattern, Saxon-compatible string value), optional validation unit |
| `LandrixXmlRegex` | XSD and XPath regular expressions, linear-time matching (an XPath pattern with a back-reference or, in XPath 4.0, a lookahead is matched by backtracking, with a step limit), optional validation unit |
| `LandrixXmlUnicode` | Unicode 6.2.0 general categories, code point strings, optional validation unit |
| `LandrixXmlNormalize` | Unicode normalization NFC, NFD, NFKC, NFKD and the exact check whether a text is normalized (Unicode 15.0.0), optional validation unit |
| `LandrixXmlXsdTypes` | XML Schema simple types and facets, optional validation unit |
| `LandrixXmlXsdContent` | XML Schema content models (sequence, choice, occurrence bounds, wildcards), internal, optional validation unit |
| `LandrixXmlXsdSchema` | loaded XML Schema components, optional validation unit |
| `LandrixXmlXsdSchemaLoader` | loads XML Schema documents (include, import, redefine), optional validation unit |
| `LandrixXmlMemoryFiles` | the documents in memory of the schema loader and the Schematron compiler, internal |
| `LandrixXmlXsdValidator` | validates documents (reader or DOM) against a loaded schema, optional validation unit |
| `LandrixXmlXPathTree` | read-only document tree for XPath (from reader or DOM), optional validation unit |
| `LandrixXmlXPath` | XPath parser and static context (profile `xppXPath20`: XPath 2.0, `xppXPath31`: XPath 3.1, `xppXPath40`: XPath 4.0, experimental), optional validation unit |
| `LandrixXmlXPathEval` | evaluates XPath expressions on the tree, as XPath 2.0 specifies, XPath 3.1 as Saxon HE runs it or the drafts of XPath 4.0 (by profile), optional validation unit |
| `LandrixXmlSchematron` | Schematron validation (EN16931, XRechnung, Peppol BIS, Factur-X), SVRL output, optional validation unit |
| `LandrixXmlSchematronCompiler` | compiles ISO Schematron (`.sch`) into rule files, optional validation unit |
| `LandrixXmlSha256` | SHA-256, used for the source fingerprint of compiled rules and `fn:hash` |
| `LandrixXmlHash` | MD5, SHA-1, BLAKE3 and CRC-32 for `fn:hash`, internal, no security component |
| `LandrixXmlXslt` | XSLT 3.0 transformations (without streaming and schema awareness, see below): `TLandrixXmlXsltStylesheet`, `TLandrixXmlXsltTransformer`, optional unit |
| `LandrixXmlXsltCompiler`, `LandrixXmlXsltRuntime` | internals of `LandrixXmlXslt` |
| `LandrixXmlXPathSerialize` | the serializer (output methods xml, html, xhtml and text), internal, shared by `LandrixXmlXslt` and the XPath evaluator (`fn:serialize`) |
| `LandrixXmlCollation` | the order of strings in a language (`lang` of `xsl:sort` and `xsl:merge-key`), internal, used by `LandrixXmlXslt` |
| `LandrixXmlXPathFormat` | picture formatting (`format-number`, `format-date` and the like, number words), internal, shared by `LandrixXmlXslt` and the XPath evaluator |

Add the `source` folder to the search path (Delphi: unit and include path;
Free Pascal: `-Fusource -Fisource`).

## Examples

[examples/LandrixXmlExamples.dpr](examples/LandrixXmlExamples.dpr) has
the examples below as complete procedures (the short fragments aside); it
is compiled and run in CI (Free Pascal).

### Writing an invoice with the streaming writer

```pascal
Writer := TLandrixXmlWriter.Create;   { or CreateFile('invoice.xml'), then without AsUtf8 }
try
  Writer.Indent := True;
  Writer.StartElementNs(NsInvoice, '', 'Invoice');
  Writer.DeclareNamespace('cac', NsCac);
  Writer.DeclareNamespace('cbc', NsCbc);
  Writer.ElementUtf8('cbc:ID', 'R-2026-0042');
  Writer.ElementUtf8('cbc:IssueDate', LandrixXmlFormatDate(EncodeDate(2026, 10, 15)));
  Writer.StartElement('cac:LegalMonetaryTotal');
  Writer.StartElement('cbc:PayableAmount');
  Writer.AttributeUtf8('currencyID', 'EUR');
  Writer.TextUtf8(LandrixXmlFormatCurrency(119, 2));
  Writer.EndElement;
  Writer.EndElement;
  Writer.StartElement('cac:InvoiceLine');
  Writer.ElementUtf8('cbc:ID', '1');      { the line has an ID of its own }
  Writer.EndElement;
  Writer.EndElement;
  Writer.EndDocument;
  Result := Writer.AsUtf8;
finally
  Writer.Free;
end;
```

The XML declaration `<?xml version="1.0" encoding="UTF-8"?>` is written
automatically. A call that would produce invalid XML (an undeclared
prefix, a control character, `--` in a comment, ...) raises
`ELandrixXmlError` and leaves the output unchanged.

### Reading it back with the pull reader

```pascal
Reader := TLandrixXmlReader.Create;
try
  Reader.LoadFromFile('invoice.xml');
  while Reader.Read do
    case Reader.TokenType of
      xttStartElement:
        if Reader.NamespaceUriUtf8 = NsCbc then
        begin
          { Depth = 1: of the invoice itself, not of a line or a referenced
            invoice }
          if (Reader.LocalNameUtf8 = 'ID') and (Reader.Depth = 1) then
            Number := Reader.ReadElementText
          else if (Reader.LocalNameUtf8 = 'IssueDate') and (Reader.Depth = 1) then
            Issued := LandrixXmlParseDate(Reader.ReadElementTextUtf8)
          else if InTotal and (Reader.LocalNameUtf8 = 'PayableAmount') then
            Amount := LandrixXmlParseCurrency(Reader.ReadElementTextUtf8);
        end
        else if (Reader.NamespaceUriUtf8 = NsCac) and
          (Reader.LocalNameUtf8 = 'LegalMonetaryTotal') then
          InTotal := True;
      xttEndElement:
        if Reader.LocalNameUtf8 = 'LegalMonetaryTotal' then
          InTotal := False;
      else
        { text, comments, ...: nothing to do }
    end;
finally
  Reader.Free;
end;
```

Elements are matched by namespace URI and local name, so the prefixes
used in the document do not matter. `ReadElementText` reads the text of a
simple element up to its end tag: text and CDATA are joined, comments and PIs
are ignored, and a child element raises `xecUnexpectedElement` (the reader stays
on the child, so it can be skipped). `Reader.Skip` skips a whole subtree.
`Reader.ElementPath` gives the path of the current element, such as
`/Invoice/cac:InvoiceLine/cbc:ID`, for messages about skipped elements;
after an `ELandrixXmlError` it still tells in which element the error
occurred.

### Reading GAEB long texts (mixed content) with the DOM

```pascal
{ the items below Parent: a BoQBody holds categories (BoQCtgy), each with
  a BoQBody of its own, or an Itemlist. Ns: the namespace of the file, which
  differs between the phases and versions of GAEB }
procedure ReadItems(Parent: TLandrixXmlNode; const Ns: TLandrixXmlUtf8);
var
  Node, Text: TLandrixXmlNode;
  Qty: Double;
  LongText: string;
begin
  Node := Parent.FirstChildElement;
  while Node <> nil do
  begin
    if Node.LocalNameUtf8 = 'Item' then
    begin
      Qty := 0;
      if Node.FindChild(Ns, 'Qty') <> nil then
        Qty := LandrixXmlParseDouble(Node.ChildTextUtf8(Ns, 'Qty'));
      LongText := '';
      Text := Node.FindDescendant(Ns, 'Text');
      if Text <> nil then
        LongText := Text.Text;        { all text of the paragraphs and spans }
      { ... use Qty and LongText }
    end
    else if (Node.LocalNameUtf8 = 'BoQCtgy') or (Node.LocalNameUtf8 = 'BoQBody') or
      (Node.LocalNameUtf8 = 'Itemlist') then
      ReadItems(Node, Ns);
    Node := Node.NextSiblingElement;
  end;
end;

Doc := TLandrixXmlDocument.Create;
try
  Doc.LoadFromFile('bill.x86');
  Ns := Doc.Root.NamespaceUriUtf8;
  ReadItems(Doc.Root.FindChild(Ns, 'Award').FindChild(Ns, 'BoQ'), Ns);
finally
  Doc.Free;
end;
```

Text, elements, CDATA sections, comments and processing instructions are
separate child nodes, so formatted long texts (`<p>`, `<span>`, tables)
are kept exactly. `FindChildLocal('Item')` matches the local name in any
namespace. Missing children give `nil`, missing attributes and child texts
an empty string.

### Building and saving a document with the DOM

```pascal
Doc := TLandrixXmlDocument.Create;
try
  Doc.Indent := True;
  Doc.LineBreak := xlbCRLF;
  Root := Doc.AddElement(NsGaeb, '', 'GAEB');
  Item := Root.AddElement('Award').AddElement('Item');
  Item.SetAttribute('ID', '1');
  Item.AddElement('Qty').TextUtf8 := LandrixXmlFormatDouble(12.5, 3);
  Doc.SaveToFile('bill.x86');
finally
  Doc.Free;
end;
```

`AddElement('prefix:name')` resolves the prefix through the declarations in
scope; `AddElement(Uri, Prefix, LocalName)` declares it where needed.

### Loading a document with missing namespace declarations

A prefix without a declaration (`<cbc:ID>` and no `xmlns:cbc` anywhere) is
an error (`xecNamespace`). Where the sender cannot be changed, give the
namespaces of the format before loading:

```pascal
Doc := TLandrixXmlDocument.Create;
try
  Doc.AddFallbackNamespace('cac', NsCac);
  Doc.AddFallbackNamespace('cbc', NsCbc);
  Doc.LoadFromFile('invoice.xml');
finally
  Doc.Free;
end;
```

A fallback namespace is used only where the document has no declaration for
the prefix in scope; other undeclared prefixes of element and attribute
names stay an error (see the next section). The root
element gets a declaration for each one that a name or the value of an
`xsi:type` attribute needs, so a saved document is complete; a prefix that
occurs in other values only (an XPath expression in an attribute) is not
seen. The namespaces are kept for later loads until
`ClearFallbackNamespaces`.

`TLandrixXmlReader` has the same two methods; there the prefix is bound,
but no attribute shows a declaration, and `FallbackNamespaceUsed` tells
whether a name read so far or a call of `LookupNamespace` was resolved
with it. `AppendFromReader` declares the prefixes of names on the new
element, not one that only an `xsi:type` value uses. A reader set up this way also works for
`TLandrixXmlXsdValidator.ValidateReader`. For XPath and Schematron load the
document with the DOM: a tree read directly from such a reader does not
record the added declarations.

### Loading documents with prefixes not known in advance

With `AutoDeclareNamespaces` no undeclared prefix is an error, and
`AddNamespacesFrom` lets XPath expressions use the prefixes as the document
does:

```pascal
Tree := TLandrixXmlXPathTree.Create;
Context := TLandrixXmlXPathStaticContext.Create;
...
Tree.AutoDeclareNamespaces := True;
Tree.LoadFromFile(FileName);
Context.AddNamespacesFrom(Tree);
{ found whether the document declares cbc or not }
Expr := TLandrixXmlXPathExpression.Create('/Invoice/cbc:ID', Context);
```

`TLandrixXmlDocument` and `TLandrixXmlReader` have the same property
(`False` unless set). The namespace of an undeclared prefix is
`LandrixXmlUndeclaredPrefixNamespace` and the prefix,
`urn:undeclared-prefix:cbc`, in every document. A declaration of the
document and `AddFallbackNamespace` come first. The element that uses the
prefix gets the declaration, siblings each their own, so a saved document
is complete; the reader shows it among the attributes, after those of the
document. An undeclared `xsi` is a prefix like any other, and a prefix only
the value of `xsi:type` uses gets no declaration. Validating with a schema
needs the real namespaces: give them with `AddFallbackNamespace`.

`AddNamespacesFrom` takes the prefixes in scope at the root element and its
default namespace (as `DefaultElementNamespace`, so `Invoice` above is found
in a UBL invoice too). Any other prefix stands for
`urn:undeclared-prefix:` and the prefix instead of raising `XPST0081`; a
prefix given with `AddNamespace`, `xs` and `fn` keep their namespace. An
expression keeps the namespaces it was compiled with: call the method and
compile again for the next document. A prefix the document declares only
below the root element is not taken over, so expressions find its elements
only if their namespace is `urn:undeclared-prefix:` and the prefix.

### Validating with an XML Schema

```pascal
Schema := LandrixXmlXsdLoadSchema('order.xsd');   { include, import, redefine }
try
  Validator := TLandrixXmlXsdValidator.Create(Schema);
  try
    if not Validator.ValidateFile('order.xml') then
      for I := 0 to Validator.ErrorCount - 1 do
        WriteLn(Validator.Errors[I].Line, ':', Validator.Errors[I].Column, ' ',
          Validator.Errors[I].Code, ' ', Validator.Errors[I].Message);
        { 3:26 cvc-datatype-valid.1.2.1 '2026-02-30' is not a valid value for 'date'. }
  finally
    Validator.Free;
  end;
finally
  Schema.Free;
end;
```

The errors carry the codes and messages of Xerces, the validator of the
Java runtime behind the KoSIT and Mustang validators, with the position
(`ValidateFile` and `ValidateReader`: where Xerces reports it, with the
column counted in code points where Xerces counts UTF-16 units, so it
differs after a character outside the BMP on the same line;
`ValidateDocument`: the start of the element), a path such as
`/Order/Item[1]/Qty[1]` and the declaration concerned. A schema that
breaks an XML Schema rule (or a document that is no schema) raises
`ELandrixXmlXsdSchemaError` with `ConstraintCode` and the schema file and
position; a schema document that is not well-formed raises the reader's
`ELandrixXmlError`, and a construct the loader does not support
`ELandrixXmlError` with `xecUnsupported` (it is never ignored);
`ELandrixXmlError` is the base class of all of them. A loaded schema set is read-only and can be
shared by validators in several threads.

Schemas can also come from memory (a database, a resource):

```pascal
Resolver.AddUtf8('common/types.xsd', TypesXsd);   { or AddStream }
Schema := LandrixXmlXsdLoadSchemaFromUtf8(MainXsd, 'main/order.xsd', Resolver);
Validator.Schema := Schema;                       { TLandrixXmlXsdValidator.Create without a schema }
```

`Resolver` is a `TLandrixXmlXsdResolver`; a schema that is one document
needs none, and `LandrixXmlXsdLoadSchemaFromStream` reads a stream. The
names are written like file paths, so `../common/types.xsd` in
`main/order.xsd` is the document above. (To replace a document that a
file on the disk includes, add it under its full path.) A document from memory finds its
includes and imports only among the documents in memory, never on the
disk by itself; only the catalog (`AddNamespace`, `AddLocation`) or an
override of `Resolve` can name a file for it. As with files, a document
that is not found is skipped: look at `Schema.Warnings` (an import
without `schemaLocation` is skipped without a warning). The text
passed to `AddUtf8` and `...FromUtf8` is UTF-8 whatever its XML
declaration says (`LandrixXmlStringToUtf8` converts a `string`); a stream
is read as its byte order mark or declaration says.
`LandrixXmlXsdLoadSchemaFromUtf8` adds its document to the resolver. For
several threads with one resolver, add all documents first and load them by
name with `LandrixXmlXsdLoadSchema('main/order.xsd', Resolver)`, which
only reads it.

One validator can be used for several schemas: `Schema` can be assigned
between validations. That clears the errors and keeps the settings; the
schema set is not owned and must live until another one is assigned or
the last validation is done. Load a schema once and keep it, rather than
once per document.

### Validating with Schematron

```pascal
Rules := TLandrixXmlSchematronRules.Create;
try
  Rules.LoadFromSchematronFile('EN16931-UBL-validation.sch');
  Validator := TLandrixXmlSchematronValidator.Create(Rules);
  try
    Valid := Validator.ValidateFile('invoice.xml');
    for I := 0 to Validator.ResultCount - 1 do
      WriteLn(Validator.Results[I].Id, ' ', Validator.Results[I].Flag, ' ',
        Validator.Results[I].Location, ': ', Validator.Results[I].Message);
    Validator.SaveSvrlToFile('invoice.svrl');   { optional }
  finally
    Validator.Free;
  end;
finally
  Rules.Free;
end;
```

ISO Schematron with the `xslt2` query binding is compiled when it is
loaded (`LoadFromSchematronFile`); `tools/sch-compile.py` or
`TLandrixXmlSchematronCompiler` can also compile it once into a rule file
for `LoadFromFile`. The expressions of the rules are those of the
`xppXPath31` profile (see the XPath section): also function items, maps,
arrays and the JSON functions (`parse-json`, `json-to-xml`,
`xml-to-json`; no text resources are registered, so `json-doc` and
`unparsed-text` raise `FOUT1170`); an array in `value-of` is its
members, a map there or an array as a test is a dynamic error of that
check (see below). A validation ends in one of five ways:

| Outcome | How it shows |
|---|---|
| valid | `ValidateFile` returns `True`. `Results` may still hold failed asserts and reports flagged `warning` or `information`. |
| invalid | `False`, `Incomplete = False`: at least one failed assert or successful report with another flag (`fatal`, `error`, none). |
| incomplete | `False`, `Incomplete = True`: an expression raised a dynamic error (an invalid cast, a type error), shown as a result of kind `xsrDynamicError` with `ErrorCode`. The other rules were still checked. Saxon, and so the KoSIT validator, stops with no result here; `AbortOnDynamicError := True` stops at the first error too. |
| truncated | `False`, `Truncated = True` (it takes precedence over the rows above): there were more than `MaxResults` results (default 1000, as `MaxErrors` of the XML Schema validator); the first `MaxResults` are kept and the validation stopped, so not every rule was checked. The same happens when the messages and locations of the results together take more than 64 KB per allowed result (64 MB with the default; the fired rules kept with `RecordFiredRules` have a bound of their own, that much plus 2 KB for every node of the document): a location names every ancestor with its namespace URI, so a document chooses its length. Saxon and the KoSIT validator have no such limit: `MaxResults := 0` gives the complete report. |
| not checked | the document is not well-formed: `ValidateFile` raises `ELandrixXmlError` as the DOM does, and there are no results. |

A Schematron file that does not compile raises `ELandrixXmlError`:
`xecSchema` for invalid Schematron, `xecUnsupported` for a construct the
compiler does not implement (it is never ignored; one is a variable that
hides another: a rule's `let` or a function parameter with the name of a
global `let`, or two variables of one name in a function; another is namespace nodes
as the context of a rule, while tests can use them; where the context is a
variable that holds one, the validation raises it), an XPath error for an
expression, each with file and line (of a rule's `let` those of the
rule); the reader's errors for malformed
XML; a file that cannot be opened raises the RTL's stream error. A rule
file is loaded as strictly: an element, an attribute or text that the
format does not have at that place (a misspelt `assert`, an attribute
of another namespace) raises `xecSchema` with the line of the rule file (and the Schematron
source line where the rule or check around it records one), it is
never skipped; only namespace declarations,
comments and processing instructions are allowed besides. A loaded
`TLandrixXmlSchematronRules` is read-only and can be shared by validators
in several threads; each validator belongs to one thread. Loading it
again while another thread validates with it is not safe: load a new
object instead.

`LoadFromSchematronUtf8` and `LoadFromSchematronStream` compile a
Schematron source from memory (`LoadFromUtf8` takes a compiled rule file).
If it has an `sch:include` or a `document('file')`, add those documents to
a compiler, under names as for schemas above. A Schematron document from
memory finds others only in memory (there is no catalog); one that is not
found raises `xecSchema`. The bytes of a `document('file')` added with
`AddStream` must be UTF-8, as those of a file:

```pascal
Compiler.AddUtf8('rules/codes.xml', Codes);       { TLandrixXmlSchematronCompiler }
RuleFile := Compiler.CompileUtf8(Source, 'rules/invoice.sch');
Rules.LoadFromDocument(RuleFile);                 { RuleFile is a TLandrixXmlDocument: free it }
Validator.Rules := Rules;                         { TLandrixXmlSchematronValidator.Create without rules }
```

`Rules` of a validator can be assigned between validations as `Schema`
above; write the SVRL of the last validation before.

Two differences from SchXslt, which none of the e-invoice rule sets
notices: in the assertions of a rule, `position()` and `last()` are 1
(the context node is checked on its own; SchXslt gives its position among
its siblings), and an `xsl:variable` in an `xsl:function` with text
content and neither `select` nor `as` is an `xs:untypedAtomic` of that
text, not a document node (so `instance of document-node()` and path
steps on it differ).

`SaveSvrlToStream` and `SaveSvrlToFile` write the last validation as SVRL
in the layout of SchXslt, which the KoSIT validator reports;
`SaveSvrlToWriter` writes only the `svrl:schematron-output` element into
an open `TLandrixXmlWriter` (for a report of one's own, with the writer's
settings; `xmlns:svrl` is declared on the element). `Message` is the text
of an assert or report with its white space normalized, `RawMessage` the
text as the rule file has it (line breaks and indentation of the source,
as SchXslt writes `svrl:text`); `SvrlPreserveWhitespace := True` writes
`RawMessage` into the SVRL, so that a report made from it (such as the
KoSIT report, whose messages keep that white space) is the same.

### Querying with XPath

```pascal
Tree := TLandrixXmlXPathTree.Create;   { read-only, from a file, reader or DOM }
Context := TLandrixXmlXPathStaticContext.Create;
try
  Tree.LoadFromFile('order.xml');
  Context.AddNamespace('o', 'urn:example:order');
  Expr := TLandrixXmlXPathExpression.Create('sum(/o:Order/o:Item/o:Qty)', Context);
  Evaluator := TLandrixXmlXPathEvaluator.Create(Tree);
  try
    WriteLn(Evaluator.EvaluateString(Expr, 0));   { node 0: the document node }
  finally
    Evaluator.Free;
    Expr.Free;
  end;
finally
  Context.Free;
  Tree.Free;
end;
```

`Context.Profile`, set before the expression is compiled, chooses the
language: `xppXPath20` (the default) is XPath 2.0, `xppXPath31` XPath 3.1
with maps, arrays and higher order functions, as Saxon HE runs it, and
`xppXPath40` the experimental [XPath 4.0](#xpath-40-experimental).
(`xppSaxon` is the older name of `xppXPath31`.)

An expression can use variables: declare the name before it is compiled,
and give the evaluator a value for it before each evaluation. Do not
build the text of an expression from values:

```pascal
Context.DeclareVariable('name');
Expr := TLandrixXmlXPathExpression.Create('sum(/o:Order/o:Item[o:Name = $name]/o:Qty)', Context);
Evaluator := TLandrixXmlXPathEvaluator.Create(Tree);
try
  Evaluator.SetVariable(Context, 'name', 'Screws');
  WriteLn(Evaluator.EvaluateString(Expr, 0));
  Evaluator.SetVariable(Context, 'name', 'Nuts');
  WriteLn(Evaluator.EvaluateString(Expr, 0));
finally
  Evaluator.Free;
  Expr.Free;
end;
```

`SetVariable` (also `SetVariableUtf8` and `SetVariableW`) gives an
`xs:string`, `SetVariableNode` a node and `SetVariableResult` the items
of an earlier result, for numbers and dates too: the result of
`xs:date('2027-01-01')`, for example. The name is written as in
`DeclareVariable` (`p:name` with a prefix, or an EQName); one that is not
declared raises `ELandrixXmlError` (`xecInvalidArgument`), and a variable
that has no value `XPDY0002` when it is read. An evaluator without a
document is `TLandrixXmlXPathEvaluator.Create(nil)`; evaluate with the
context node -1 there.

`Evaluate` returns the items (nodes and atomic values) as a
`TLandrixXmlXPathResult`; `EvaluateBoolean` and `EvaluateSequence` are
the other forms. The result gives the items by index, from 0: `Kind`,
`TypeName`, `StringValueUtf8`, `NodeTree` (the tree of a node and its
index there), `IsNamespaceNode`, `NamespacePrefixUtf8`,
`NamespaceUriUtf8` and `NamespaceParent`, `MapSize`, `MapKey` and `MapValue`, `ArraySize` and
`ArrayMember`, in XPath 4.0 `JNodeKey` and `JNodeValue`. A key, value or member is a `TLandrixXmlXPathResult` of
its own, which the caller frees; it stays valid when the result it comes
from is freed. An index out of range, or a map or array accessor on an
item of another kind, raises `ELandrixXmlError` (`xecInvalidArgument`);
`NodeTree` gives `nil` for an item that is no node. A namespace node
(the axis `namespace::`) has the kind of a node, but no tree holds it:
`NodeTree` gives `nil` for it too, `IsNamespaceNode` tells it from an
atomic value, `NamespacePrefixUtf8` (empty for the default namespace)
and `NamespaceUriUtf8` (also its string value) give what it declares,
and `NamespaceParent` the tree and the index of its element. Trees are not
copied: results with nodes need the evaluator's tree and the trees added
to it, all unchanged, and, for nodes the expression made (`parse-xml()`,
`json-to-xml()`), the evaluator.
`StringValueUtf8`
of an `xs:QName` is its lexical form; its namespace URI is not available
there. An expression is compiled once and can be evaluated
any number of times; errors raise `ELandrixXmlXPathError` with the XPath
error code: `XPathCode` is the local name of a W3C code (`FORG0001`)
and the EQName of every other code, `Q{urn:my}stop` for
`error(QName('urn:my', 'my:stop'))` and `Q{}stop` for a code in no
namespace. `XPathCodeNamespace` and `XPathCodeLocalName` are its two
parts, `LandrixXmlXPathErrorCodeName` builds such a name to compare
with, and `Message` is always `XPathCode`, a colon, a space and the text.

### Transforming with XSLT

```pascal
Sheet := TLandrixXmlXsltStylesheet.Create;   { compiled once, shareable }
Source := nil;
Output := nil;
try
  Source := TLandrixXmlXPathTree.Create;
  Output := TMemoryStream.Create;
  Sheet.LoadFromUtf8(LandrixXmlStringToUtf8(ReportXsl), '');   { or LoadFromFile('report.xsl') }
  Source.LoadFromUtf8(LandrixXmlStringToUtf8(GoodOrder));       { or LoadFromFile('order.xml') }
  T := TLandrixXmlXsltTransformer.Create(Sheet);   { one run at a time }
  try
    T.SetParameter('lang', 'de');                 { xs:untypedAtomic }
    T.Transform(Source, Output);                  { the result, as xsl:output says }
  finally
    T.Free;
  end;
finally
  Output.Free;
  Source.Free;
  Sheet.Free;
end;
```

`TransformToRaw` gives the items of the result instead, neither
serialized nor built into a tree, so that a stylesheet can return a map
or typed values. Here the stylesheet has a public function
`t:totals` (namespace `urn:totals`) that returns a map with the entries
`count` and `sum`:

```pascal
T.InitialFunction := '{urn:totals}totals';
T.AddFunctionArgumentTree(Source);
Raw := T.TransformToRaw(nil);               { a TLandrixXmlXPathResult, one item: the map }
try
  for I := 0 to Raw.MapSize(0) - 1 do
  begin
    Key := Raw.MapKey(0, I);
    Value := Raw.MapValue(0, I);
    try
      Lines := Lines + LandrixXmlUtf8ToString(Key.StringValueUtf8(0)) + ': ' +
        LandrixXmlUtf8ToString(Value.StringValueUtf8(0)) + ' ' + Value.TypeName(0) + ';';
    finally
      Value.Free;
      Key.Free;
    end;
  end;
finally
  Raw.Free;
end;                                        { count: 2 xs:integer;sum: 3.5 xs:decimal; }
```

What the XSLT units support is described under [XSLT](#xslt).

### Errors

```pascal
try
  Doc.LoadFromString('<Invoice><ID>1</Invoice>');
except
  on E: ELandrixXmlError do
    { E.Code = xecSyntax, E.Line = 1, E.Column = 17 (the wrong end tag name) }
end;
```

Every error of the library raises `ELandrixXmlError` with `Code`
(`TLandrixXmlErrorCode`), `Line` and `Column` (1-based, 0 = unknown) and
`Offset` (0-based byte offset in the original file, -1 = unknown; an
error of a conversion routine such as `LandrixXmlParseDate` counts from
the start of the value it was given and has no line). Messages
are English diagnostics; use `Code` to react programmatically. A failed
load leaves the document empty. A file that cannot be opened, read or
written is not such an error: `LoadFromFile`, `SaveToFile` and the other
routines that take a file name let the exception of the RTL's file stream
pass (`EFOpenError` and the like, which do not descend
from `ELandrixXmlError`), so catch those as well where a file may be
missing or locked.

## Strings

All text is stored internally as UTF-8. Text is available in three forms:

| Accessor | Type | Lossless |
|---|---|---|
| `...Utf8` | `TLandrixXmlUtf8` (`AnsiString` on Delphi 6-2007, `UTF8String` elsewhere) | yes |
| `...W` | `TLandrixXmlWide` (`WideString` on Delphi 6-2007, `UnicodeString` elsewhere) | yes |
| no suffix | native `string` | Delphi 2009+: yes. Delphi 6-2007: converted to the system code page, characters outside it become `?` or a similar letter (`Ω` becomes `O` on a Western European Windows), so the loss is easy to miss. Free Pascal: passed through when the code page is UTF-8, otherwise converted by the RTL with the same loss (on Unix add the `cwstring` unit to your program). |

The rule for the whole library: *text* (content of documents, messages,
results) without a suffix is always the native `string`, and the lossless
form beside it has the suffix, so `Message` is a `string` and
`MessageUtf8` UTF-8. The names the reader and the DOM return follow it
too: `Name`, `LocalName`, `Prefix` and `NamespaceUri` are strings, with
`NameUtf8` and its like beside them. *Parameters* for names and other
identifiers (element, attribute and variable names, namespace URIs, the
text of an XPath expression, the values of options), and in the other
units their results too, as well as the lexical forms of the conversion
helpers, are `TLandrixXmlUtf8` without a suffix. String literals of ASCII
characters work everywhere (on Delphi 6-2007 one with umlauts is in the
code page of the source file, not UTF-8: pass it through a `string`
parameter or `LandrixXmlStringToUtf8`). Values passed to the
writer and the DOM come in the same three forms (`TextUtf8`, `TextW`,
`Text`).

The message of an exception is a native `string` too, and with it what is
made from one: `MessageUtf8` of a Schematron result for a dynamic error
(`xsrDynamicError`) has lost the characters the code page does not have.
So has `$err:description` in XSLT for an error the library itself
reports; the text given to `error()` or `xsl:message` is kept there.

**Delphi 6 to 2007, Free Pascal on Windows:** use the `...W` accessors (or `...Utf8`) for text
that may contain characters outside the system code page, e.g. Polish or
Czech names on a German Windows. The native `string` accessors are
convenient but lossy there.

Invalid Unicode (malformed UTF-8, unpaired UTF-16 surrogates) is never
replaced silently; it raises `ELandrixXmlError`.

## API stability

From version 1.0 on, the documented API stays compatible within a major
version: code that compiles with 1.0 compiles and behaves the same with
every 1.x, bug fixes aside. Not covered by this:

- **What is marked `internal`** in a comment of the interface section, or
  `internal` in the table of the units above. It is visible because the
  units of the library use it from each other, or because Delphi 6 has no
  nested types. That includes the syntax tree of a compiled XPath
  expression (`TLandrixXmlXPathCode`, `TLandrixXmlXPathAstNode`,
  `NodeArray`), the numbers of functions
  (`TLandrixXmlXPathFunctionId`) and the lookup of their signatures, the
  layout of `TLandrixXmlXPathItem` and `TLandrixXmlXPathSequence`, the
  variables of an evaluator by their slot (`SetGlobalCount`,
  `SetFrameSize`, `BindValue` and its like: use `SetVariable`), user
  functions of the host, the compiled patterns of
  `TLandrixXmlSchematronRules`, the unit `LandrixXmlXsdContent` and the
  methods that build a schema in `LandrixXmlXsdSchema` (load schemas with
  `LandrixXmlXsdSchemaLoader`; reading the components is covered).
- **XPath 4.0 and XSLT 4.0** (`xppXPath40`, `xrmXPath40`, `Xslt40` and
  whatever only they use): the drafts still change.
- **New values of an enumeration:** `TLandrixXmlErrorCode`, the item kinds
  and other enumerations may get more values at the end, so give a `case`
  an `else` and do not store ordinal numbers.
- **The words of messages.** Use the codes.

## Conversion helpers

`LandrixXmlConvert` converts between XML Schema lexical forms and Pascal
values without looking at `DecimalSeparator`, date formats or any other
locale setting. Every type has `LandrixXmlFormatX`, `LandrixXmlParseX`
(raises `ELandrixXmlError` with `xecConversion`) and `LandrixXmlTryParseX`,
and the parsers also take a pointer and a length (`...Buf`).

- `xs:decimal` for `Currency` is exact: `'0.12345'` is rejected unless
  rounding is requested (`AllowRounding = True`). Rounding is half away
  from zero; `LandrixXmlFormatCurrency(1.005, 2)` gives `1.01`.
- `Double` values are parsed correctly rounded for up to 15 significant
  digits within 22 powers of ten in the default rounding mode (beyond
  that through the RTL, which may differ in the last places) and
  formatted as written (`2.675` with two decimals gives `2.68`).
- Dates and times keep their time zone in `TLandrixXmlDateTime`; the
  `TDateTime` variants return the value as written, without converting to
  UTC.

## XPath 4.0 (experimental)

The profile `xppXPath40` is the place where XPath 4.0 is being built, after
the drafts of the [QT4 community group](https://qt4cg.org/) of 16 December
2026. It is experimental: the drafts still change, and so may this profile
in every release. The default profile and `xppXPath31` are not affected.
Schematron does not use it, and XSLT only with the switch
[`Xslt40`](#xslt-40-experimental).

```pascal
Context.Profile := xppXPath40;   { TLandrixXmlXPathStaticContext, before compiling }
Expr := TLandrixXmlXPathExpression.Create(
  'for $i at $n in /o:Order/o:Item[o:Qty > 1] ' +
  'return `{$n}. {$i/o:Name} ({format-number($i/o:Qty, "0.0")})`', Context);
```

30,114 of the 30,559 applicable cases of the group's
[test suite](https://github.com/qt4cg/qt4tests) pass (98.5 %). What is not
named here behaves as in `xppXPath31`.

### What is there

| Area | Examples |
|---|---|
| Keyword arguments and defaults | `sort($s, key := string#1)`, `format-date($d, $p, "en")`, `replace($s, "x")`, `xs:int()` for the context item |
| Functions | `fn($x) { $x + 1 }`, `fn { . + 1 }`, `$s => fn($x) { count($x) }()`, `$f(1)` for each function of the sequence `$f` |
| Maps and lookups | `{ "a": 1, $more }`, `$m?"a b"`, `$m?1.5`, `$m?#xs:int`, `$m?$key`, `$m?.` |
| Loops and bindings | `for member $m in $array`, `for key $k value $v in $map`, `at $i`, `let $($a, $b) := $s`, `$[$a, $b]` for an array, `${$a, $b}` for a map, `for` and `let` in a row without `return` |
| Conditions | `if ($c) { $x }` without `else`, `$x otherwise 0` |
| Operators | `E1 -> E2` (`E2` with the value of `E1` as its context value), `E =!> f()` (a call for each item), `$map =?> name()` (a method call), `is-not`, `precedes`, `follows`, `precedes-or-is`, `follows-or-is`, U+00D7 and U+00F7 for `*` and `div` |
| Literals | `0xff`, `0b1010`, `1_000_000`, `#xs:int` (an `xs:QName`), string templates `` `a{$x}b` `` |
| Paths | the axes `following-or-self`, `following-sibling-or-self`, `preceding-or-self` and `preceding-sibling-or-self`; `child::(a\|b\|text())`, `element(a\|b)`, `attribute(p:*)`, `document-node(a)`; predicates with several numbers, `$s[1 to 3]`; `child::{ $names }` for names (strings, `xs:QName` values) that are computed |
| Paths into maps and arrays | `$json/order/items/*[price > 5]/name`, `$json//name`, `$array/2`, `$map/"a b"`, `$map/($key)`, `$j/..`, all axes but `attribute` and `namespace`, the axis `item::` |
| Types | `(xs:integer \| xs:string)`, `enum("a", "b")`, `record(name as xs:string, size)`, `$x coerce as xs:double`; all of them, array and map types too, in `cast` and `castable`: `$a cast as array(xs:integer)`; `$r but with { "year": 2027 }` |
| Namespaces | `declare namespace p = "...";` and `declare default element namespace "...";` (also `"##any"`) before the expression |
| Node constructors | `element #item { attribute #id { 1 }, "text" }`, `element { $name } {}`, `document { ... }`, `text { ... }`, `comment { ... }`, `processing-instruction #t { ... }`, `namespace #p { "urn:p" }` |
| Collations | `unicode-case-insensitive`: strings compare as their `lower-case()` does |
| Regular expressions | `(?=...)`, `(?<=...)`, `(?<name>...)`, `\b`, `\p{Script=Greek}` |

New functions (104):

- **Sequences:** `identity`, `void`, `foot`, `trunk`, `items-at`, `slice`,
  `replicate`, `insert-separator`, `atomic-equal`, `all-equal`,
  `all-different`, `duplicate-values`, `index-where`, `take-while`,
  `drop-while`, `some`, `every`, `highest`, `lowest`, `partition`, `scan`,
  `while-do`, `do-until`, `generate`, `sort-by`, `sort-with`,
  `starts-with-subsequence`, `ends-with-subsequence`,
  `contains-subsequence`, `partial-apply`, `op`
- **Nodes:** `distinct-ordered-nodes`, `siblings`, `transitive-closure`,
  `in-scope-namespaces`, `location`, `node-type-annotation`; `generate-id`
  exists outside of XSLT too
- **Strings:** `characters`, `graphemes` (Unicode 17.0), `char`, `substring-before-last`,
  `substring-after-last`, `index-of-substring`, `trim-space`, `pad-string`,
  `matching-segments`, `regex`, `collation`, `collation-available`, `hash`
- **Numbers, dates, durations:** `is-NaN`, `parse-integer`,
  `divide-decimals`, `build-dateTime`, `parts-of-dateTime`,
  `unix-dateTime`, `days-in-month`, `seconds`, `duration-to-seconds`;
  `math:e`, `math:cosh`, `math:sinh`, `math:tanh`
- **Types, names, URIs, system:** `type-of`, `schema-type`,
  `atomic-type-annotation`, `parse-QName`, `expanded-QName`, `parse-uri`,
  `build-uri`, `decode-from-uri`, `unparsed-binary`, `message`,
  `system-properties`, `function-annotations`
- **CSV:** `parse-csv`, `csv-doc`, `csv-to-xml`
- **Elements as maps:** `element-to-map-plan`, `element-to-map`,
  `map-to-element` (nodes are untyped here, so the rules for elements
  validated by a schema never apply)
- **Changed copies of a tree:** `update`
- **Arrays:** `array:empty`, `array:foot`, `array:trunk`, `array:slice`,
  `array:build`, `array:items`, `array:split`, `array:index-where`,
  `array:index-of`, `array:sort-by`, `array:sort-with`, `array:members`,
  `array:of-members`
- **Maps:** `map:empty`, `map:entries`, `map:items`, `map:filter`,
  `map:build`
- **JNodes:** `jtree`, `jkey`, `jvalue`

A path from a map or an array goes through its JNodes, the nodes of a tree
with the map or the array as the root, its entries or members as the
children and so on. `jkey` gives the key of a JNode and `jvalue` its value;
where a value is needed, as in `$json/order/total * 2`, the JNode gives it
by itself. A name is a key that is a string; a step that is a literal, a
variable or an expression such as `("a", "b")` or `($n + 1)` gives keys or
positions. Each path from a map may make a tree of its own, so to compare
JNodes or to combine them with `union`, `intersect` or `except` start from
one JNode:

```
let $j := jtree(parse-json($text))
return $j//item except $j/archive//item
```

`path`, `root`, `siblings`, `has-children`, `innermost`, `outermost`,
`transitive-closure`, `distinct-ordered-nodes` and `generate-id` take
JNodes too; `path(($j//price)[2])` gives a text such as `/order/items/2/price`.

### What is missing

- As XPST0017 the other new functions, for example `parse-html`,
  `invisible-xml` and `civil-timezone`, and `collection` with
  options. `civil-timezone` stays out: it needs the time zone database,
  which changes several times a year.
- The collations of the Unicode Collation Algorithm
  (`http://www.w3.org/2013/collation/UCA`), left out on purpose: they
  raise FOCH0002, also where the draft lets a processor fall back to
  another collation (`fallback=yes`, its default).
- Labeled record types of the caller's own (a stylesheet can declare them,
  see [XSLT 4.0](#xslt-40-experimental)).

### Coming from the other profiles

These expressions are valid in both, but may give another result:

- Numbers of different types are compared exactly: `0.1 = 0.1e0` is false,
  as the `xs:double` is a little more than 0.1. In `=`, `<` and their like
  an untyped value takes the type of the number beside it (`xs:decimal`
  beside an `xs:integer`), so `@price = 8.95` stays true (beside an
  `xs:decimal` or `xs:integer` a text such as `1e0`, which is none, becomes
  an `xs:double`). `min`, `max`, `sort`, `distinct-values`, `index-of`,
  `deep-equal`, `compare` and the keys of maps compare typed values in the
  same way; `min` and `max` return one of the values as it is (an untyped
  one as an `xs:double`), and NaN is equal to itself for `index-of`.
  `compare` takes two values of any types that compare with each other, not
  only strings; `compare(1, "1")` stays XPTY0004.
- Durations, the Gregorian types and `xs:QName` have an order;
  `xs:hexBinary` and `xs:base64Binary` compare by their octets.
- `deep-equal` ignores comments and processing instructions without being
  asked.
- `lower-case` gives a final sigma at the end of a Greek word.
- `map:find` gives the values in the order of the entries (`xppXPath31` gives
  a value of the map itself before those of the maps in its other entries).
- A string without a prefix cast to `xs:QName` is in the default
  element/type namespace; `"+INF"` can be cast to `xs:numeric`.
- A duration times or divided by a number, and `avg` of durations, is
  rounded to the nearest nanosecond (`xppXPath31` cuts it off), a product
  or quotient also for an `xs:duration`; NaN and
  infinity are FOCA0002.
- Paths that start from a value that is no node are XPTY0004 (XPTY0019 and
  XPTY0020 before).
- The parameter types of a function type have to be the same (not only
  wider) for `instance of`.
- `serialize` writes NaN and infinity in JSON as `null` and `1e9999` (with
  `canonical` they stay SERE0020) and the name `#fn:null` as `null`, HTML
  is HTML5 by default, and the adaptive method writes `{"a":1}` and
  `#xs:int`.
- With the flag `m` of a regular expression, `$` does not match behind a
  final newline; with the flag `i`, characters are variants of each other
  if their lower-case or their upper-case forms are equal (so U+0130 no
  longer matches `i`); a quantifier after `^` or `$` and a space or
  underscore in a block name are errors (FORX0002).

### Calls, types and records

- Keyword arguments work in static calls and partial applications of the
  built-in functions, with the parameter names of the draft; the defaults
  of the parameters also in `name#arity` and `function-lookup`
  (`replace#2`).
- A user function of the static context has no parameter names (XPST0017
  for a keyword argument). A static call with a placeholder for every
  parameter in order (`substring(?, ?)`) is the function itself and keeps
  its name, and so is a dynamic partial application of a named or inline
  function (`$f(?)`).
- The coercion rules hold for arguments, function results, typed
  variables (`let $x as xs:integer := /a/b`, also in `for`, `some` and
  `every`) and the operands of `to` (`1 to ceiling($n div 50)`): numbers convert between `xs:decimal`, `xs:float` and
  `xs:double`, `xs:string` and `xs:anyURI` and the two binary types into
  each other, a value to a derived type it is one of (`3.0` to
  `xs:integer`), arrays and maps member by member, and a function may have
  fewer parameters than the type asks for.
- Most parameter types are those of the draft: `concat` and `remove` take
  several items per argument, `string-length` and `normalize-space` any
  atomic value, and the callbacks of `for-each`, `filter` and their like
  get the position as one more argument.
- `cast` to an array or map type casts each value that does not match, at
  any depth up to the limit of the evaluator; two keys that become the
  same are XQDY0137.
- A record type matches a map with an `xs:string` key for each field and no
  other entry, in any order. A map converted to one gets the fields it does
  not have, empty, after its own entries (XPTY0004 if the type of the field
  does not take the empty sequence); an entry that is no field is XPTY0004,
  while `cast as record(...)` leaves it out.
- The 17 labeled record types of the draft (`fn:dateTime-record`,
  `fn:compiled-regex-record` and so on, with the prefix or as `Q{uri}local`)
  match only a map with that label, `record(*)` any of them. The functions
  that give a record in the draft make one (`parts-of-dateTime`,
  `divide-decimals`, `parse-uri`, `schema-type` and its like, `regex`,
  `matching-segments`, `random-number-generator`), a map gets the label by
  the coercion rules or a cast, which also put its entries into the order of
  the type, and every function that makes a new map of a record drops it
  (`map:put`, `map:remove`, `map:merge` also of one map). A record called or
  looked up with a name that is no field of its type is XPTY0004 (`$r?hour`;
  `map:get` gives the empty sequence).

### Functions with new rules or limits

- `replicate` stops with FOAR0002 at more than 10,000,000 items,
  `pad-string` at as many characters, `take` of
  `random-number-generator` at 1,000,000 numbers.
- `generate` makes its items at once: only as many as needed when its call
  stands directly in `[N]`, `[M to N]`, `subsequence` or `slice` (all with
  integer literals, for `slice` places counted from the first item), `head`,
  `take-while` or `starts-with-subsequence` (with a lookup in between,
  `generate(...)?name`, at most some more), otherwise all of them, with
  FOAR0002 at more than 1,000,000.
- Strings hold the characters of XML 1.0 only, as in the other profiles,
  where the draft also has U+0001 to U+001F: `char(1)`, `char('\b')` and
  `codepoints-to-string(1)` are FOCH0001.
- `collation` makes URIs of the Unicode Collation Algorithm, but the
  library has no such collation (`collation-available` says so); it does
  not check the types of the options (`{ 'numeric': 'yes' }` goes into the
  URI, as the test suite expects; only an untyped value of a boolean option
  is converted).
- `schema-type` knows the built-in types, `message` writes nothing (as
  `trace`), `location` and `function-annotations` are always empty, and
  `system-properties` tells about the library only.
- `deep-equal` takes a map of options (`ordered` for the order of the
  items, also in the values of maps and the members of arrays,
  `collation`, `comments`, `processing-instructions`,
  `whitespace`, `unordered-elements`, `map-order`, `items-equal` and the
  others of the draft; `type-annotations` compares the types of atomic
  values, those that need a schema or a DTD, such as `nilled-property` and
  `id-property`, and `debug` change nothing). With `ordered` false the
  items (as the children of `unordered-elements`) are paired one to one,
  each with an equal one not taken yet, so `(1, 1, 2)` and `(1, 2, 2)`
  are not equal, as in the examples of the draft (its rules read
  otherwise): a function `items-equal` with a tolerance (10.1
  equals 10.5 and 10.5 equals 10.9, but not 10.1 and 10.9) can miss
  another pairing. Without an order the time grows with the square of the
  number of items, unless both lists are in much the same or the reverse
  order; sort long lists first. Function items are equal if
  they are the same function or inline functions that differ only in the
  names of their variables, with equal captured values (1 and 1.0 are equal
  here, as the test suite expects; by the text of the draft the functions
  would differ).
- `round` has nine rounding modes (`round(2.5, 0, "half-to-even")`); `path`
  the options `origin`, `lexical`, `namespaces` and `indexes`; `map:get` and
  `array:get` a default as the third argument; the option `duplicates` of
  `map:merge` may be a function, or empty for the default `use-first`;
  `parse-json` and `json-doc` have the options `number-format` and `null`,
  and the function of `fallback` may return any atomic value; `xml-to-json`
  has `escape-solidus` and writes numbers as they stand. An unknown option
  is XPTY0004 in all these functions (not a key that is an `xs:QName` with a
  namespace).
- `year-from-dateTime` and its like take every type of dates and times;
  `substring` and `subsequence` compute with exact numbers; `resolve-uri`
  takes a base with a fragment or without a hierarchy (`urn:x:y`).

### URIs and hashes

`parse-uri` and `build-uri` work on the string alone, nothing is opened.
The result of `parse-uri` for a string has every field of the draft's
record, empty where the URI has no such part; a port that is no number is
left out, the default ports known are those of `http`, `https`, `ftp` and
`ssh`, and `build-uri` accepts the option `unc-path` without an effect (the
test suite passes it). `decode-from-uri`, also inside `parse-uri`, gives
U+FFFD for octets that are not UTF-8 and for characters XML 1.0 does not
have (`%00`). `hash` has the algorithms MD5 (the default), SHA-1, SHA-256,
BLAKE3 and CRC-32, another one is FOHA0001, and it knows no options (a key
in the map of options is XPTY0004, but for an `xs:QName` with a namespace).
For an empty first argument `parse-uri` and `hash` give the empty sequence
and `decode-from-uri` a zero-length string.

### Regular expressions of XPath 4.0

- Lookahead `(?=...)` and `(?!...)`, lookbehind `(?<=...)` and `(?<!...)`
  (alternatives of any number of single-character items such as `ab` or
  `[a-z]\d`, without groups and quantifiers), and their long forms such as
  `(*positive_lookahead:...)`. A pattern with a lookahead has a step limit,
  see [Limitations](#limitations).
- Named groups `(?<name>...)` (at most 1000) with `\k<name>`, `$<name>` in
  `replace`; the function of `replace` and `matching-segments` have the
  groups under their names, `analyze-string` gives them the attribute
  `name` and writes a group in a lookahead as a `lookahead-group`.
- The word boundaries `\b` and `\B`, `\#`, comments (`#...#`, flag `c`),
  `\p{Script=Greek}` and `\p{Script_Extensions=Grek}` (Unicode 15.0; the
  categories such as `\p{Lu}` stay those of Unicode 6.2 and the blocks
  those of Unicode 6.0, as in `xppXPath31`).
- `replace` takes a function that makes the replacement, and it,
  `tokenize` and `analyze-string` a regular expression that matches the
  empty string. `regex` gives a record of `pattern`, `flags` and the
  function items `matches`, `tokenize`, `replace`, `analyze-string` and
  `matching-segments`.

### Constructed and changed trees

- A constructor makes a new, untyped node each time it is evaluated; what
  its content selects is copied. The name follows `#` or stands in braces:
  a bare name (`element a {}`) is a syntax error. The evaluator keeps the
  nodes until it is freed, also those an action of `update` is called with.
- An element whose name has no prefix is in the namespace the empty prefix
  is bound to (`Context.AddNamespace('', Uri)`), without such a binding in
  the default namespace for elements. In a stylesheet that is the
  namespace of `xmlns`, or none, and never `xpath-default-namespace`; in
  the expression of `xsl:evaluate` only `namespace-context` gives one.
- The name of a processing instruction and the prefix of a namespace node
  are converted to `xs:NCName` as an argument is: the string `" t "`, with
  white space, is XPTY0004.
- `update($tree, $select, $actions)` gives a copy of the tree in which the
  attributes and descendants that the function `$select` finds are
  changed; the tree itself stays as it is. The actions: `delete`,
  `replace`, `replace-value`, `rename`, `insert-before`, `insert-after`.
  A function as the action gets the node with the changes inside it. If
  `xml:base` itself is changed, the base URI of the nodes inside changes
  with it (the draft keeps it).

```
update(/, fn { //Price[. = 0] }, { "delete": () })
update(/, fn { //Price }, { "replace-value": fn { . * 1.19 } })
update(/, fn { //Item[last()] }, { "insert-after": element #Item { "new" } })
```

- The tree can be a map or an array too. `$select` is then called with the
  JNode of it, and a path from there finds the entries, members and items to
  be changed; those must be below that JNode (FOUP0003). `rename` changes
  the key of an entry. A map or an array as the value of `replace`,
  `insert-before` or `insert-after` stands for its entries or members, as
  the value of `replace-value` for itself. For a JNode the result is a JNode
  with the same key and no parent.

```
update($json, fn { .//price }, { "replace-value": fn { . * 1.19 } })
update($json, fn { .//draft }, { "delete": () })
update([1, 2], fn { ./1 }, { "insert-after": ["a", "b"] })    (: [1, "a", "b", 2] :)
```

### Formatting

`format-integer` writes other bases (`16^xxxx`). `format-number` takes the
properties of a decimal format in a map (a named format is FODF1280,
there are none). `format-date`, `format-time` and
`format-dateTime` take the digit patterns of `format-integer` (digits of
any family, grouping separators, `[Y##99]`) beside `a`, `i`, `w` and their
like, the week in the month (`[w]`), military time zones (`[ZZ]`) and
fractional seconds with every digit there is. What is not supported is
written in the default form of the component, a calendar other than `AD`
and `ISO` as `[Calendar: AD]` and the Gregorian date, a language other than
English as `[Language: en]`, and a time zone has no name (`[ZN]` gives the
offset, `Z` for UTC).

### Reading and writing documents

- `serialize` has the parameters of Serialization 4.0: `canonical`
  (Canonical XML 1.1 with comments for the xml and xhtml methods, RFC 8785
  for json; `version` and `encoding` are ignored then for the first two),
  `escape-solidus`, `json-lines`, `indent-unit`, `indent-attributes` (xml
  method) and `line-ending`. A labeled record is written in JSON without its
  empty fields, any other map has `null` for them. The `xhtml` method takes
  prefixes off as in `xppXPath31`, whatever attributes use them.
- `parse-csv`, `csv-doc` and `csv-to-xml` read CSV with every option of the
  draft, `serialize` writes it with the method `csv` (a map as `parse-csv`
  gives it, or arrays). `csv-doc` reads what the host has added with
  `AddTextResource`, as `unparsed-text` does. The options `select-columns`
  and `trim-rows` add at most 1,000,000 empty fields and 16 more for each
  byte of the text (FOER0000).
- `doc`, `doc-available`, `parse-xml` and `parse-xml-fragment` take a map of
  options, the last two also the bytes of a document (`xs:hexBinary`,
  `xs:base64Binary`). None of the options opens anything that the host has
  not added. All four know `strip-space` (`"all"` strips) and
  `retain-location` (no effect), the last two `base-uri`, the first two
  `stable` (no effect); `parse-xml-fragment` has no others. In the other
  three `use-xsi-schema-location` has no effect, `dtd-validation` and an
  `xinclude` element with the option `xinclude` are FODC0013,
  `xsd-validation` with `strict`, `lax` or a type `Q{uri}local` is FODC0009
  (`doc-available` is false in these cases). A document with an external DTD
  or a reference to an external entity is FODC0016 in `parse-xml`; with
  `trust-external` the external DTD is passed over as in the other profiles,
  the entity is FODC0013.
- `unparsed-text` and its like take the options `encoding` and `fallback`,
  `unparsed-text` and `unparsed-text-available` also `normalize-newlines`,
  and `unparsed-binary` gives the bytes of a text resource
  (`AddTextResource`).

## XSLT

> **A stylesheet reads local files.** Without a resolver of your own, it
> can read every file it names with a `file:` URI that the program may
> read. Give a stylesheet you do not trust a resolver: see
> [Files a stylesheet reads](#files-a-stylesheet-reads).

The XSLT units are an XSLT 3.0 processor without the optional features
streaming and schema awareness and without the parts of the language
listed below; they run stylesheets as Saxon HE does (XPath in the Saxon
profile, XPath 3.1). There is one processor for every stylesheet: a
stylesheet with `version="2.0"` runs with the rules of XSLT 3.0, as with
Saxon, and only a version below 2.0 means backwards compatible
processing. Not supported: streaming (`streamable` is read and the input
is processed as a tree), schema awareness (`xsl:import-schema`,
`validation="strict"` and `lax`, `type`, and any `default-validation`
and `input-type-annotations`), DTD entities,
`inherit-namespaces="no"`,
some languages of `lang` on `xsl:sort` and `xsl:merge-key` (see below),
on `xsl:decimal-format` a
`zero-digit` other than `0`, some
width modifiers and format tokens of `format-date()`,
`format-dateTime()` and `format-time()`, `disable-output-escaping` for
text in a temporary tree or a node built in a sequence (see below),
collations other than the codepoint
collation and `html-ascii-case-insensitive` (F&O 3.1 section 5.3.4),
the functions `fn:transform` and `fn:load-xquery-module` (these are
missing in XPath outside XSLT too, and there also `fn:generate-id`,
which only XSLT and the profile `xppXPath40` have). Apart from
streaming they are rejected, never run differently.

Supported are templates with match patterns, modes and priorities,
named templates, parameters (also tunnel parameters), global and local
variables (also with a sequence constructor and `as`), `xsl:import` and
`xsl:include` with import precedence, literal result elements, `xsl:element`,
`xsl:attribute`, `xsl:value-of` and `xsl:text` (with
`disable-output-escaping` as Saxon does it: for text written to a
serialized final result, also a text node a function or a template with
`as` returns, unless it is copied with `xsl:copy-of`, and for text below
a document node that `xsl:document`, `xsl:copy` or
`on-no-match="shallow-copy"` adds to it; ignored in
temporary trees, attributes and comments, and in a result tree that is
not serialized; where Saxon keeps it in a node built in a sequence or
puts such a text node into a temporary tree it is rejected as unsupported
when the instruction runs), `xsl:if`, `xsl:choose`,
`xsl:for-each`, `xsl:sequence`, `xsl:copy` and `xsl:copy-of` (also with
`copy-namespaces="no"`, the namespaces as Saxon writes them; `xsl:copy`
also with the `select` of XSLT 3.0: the item it gives is copied and is
the focus of the content, none gives nothing, more than one is
`XTTE3180`),
`xsl:document`, `xsl:comment`, `xsl:processing-instruction`,
`xsl:message` (with `terminate="yes"` also the `error-code` of XSLT 3.0:
an EQName or a QName with the namespaces of the instruction, no prefix
meaning no namespace; a value that is neither leaves `XTMM9000`; the
`XPathCode` of the error is the EQName `Q{uri}local` for a code outside
the namespace of the W3C codes, as for `fn:error`),
`xsl:number` (also English words, ordinals, `lang` and
`letter-value`; Saxon HE numbers in English whatever the language; the
`start-at` of XSLT 3.0: integers separated by white space, one per
level, the last one for the further levels, also with `value`;
`XTSE0020` for a literal value of another form, white space around the
integers included, `XTDE0030` for a computed one; a number that
`start-at` moves below 0 is written as the plain integer, as in Saxon:
case `tests/data/xslt/number-start-at`; an integer of `start-at` beyond
32 bits is rejected as unsupported. The numbers themselves have no
upper limit; beyond the Int64 range only decimal digits are written,
whatever the format token: case `number-large`. The first character of a
format token says how the number is written: a digit of any decimal
digit family of the Unicode 6.2 tables (`x` and `X` count as digits, as
in Saxon), a letter from which the letters to z or Z are counted, `i`
and `I`, `w` and `W`, the Greek alpha, small or capital: cases
`number-tokens` and `number-greek`. The tokens of other scripts that
`format-integer()` does not support (see below) are rejected here too;
characters outside ASCII that are neither letters nor digits or numerals
are punctuation of the format),
`xsl:function`, `xsl:for-each-group` (with `composite="yes"` the whole
value of `group-by` or `group-adjacent` is one grouping key, the empty
sequence too, and `current-grouping-key()` gives the sequence; two keys
are equal item by item, numbers by value and `NaN` equal to `NaN`: case
`tests/data/xslt/group-composite`),
`use-when` (and `xsl:use-when` on literal result elements; evaluated
when the stylesheet is loaded, with `system-property()`,
`function-available()`, `element-available()`, `type-available()`,
`available-system-properties()`, `static-base-uri()`,
`generate-id()` and the static variables and parameters declared before it, see below;
there `function-available()` answers false for `current()`,
`current-group()`, `current-grouping-key()`, `key()`, `regex-group()`
and `document()`, as Saxon does: case `function-available-use-when`),
`xsl:strip-space` and `xsl:preserve-space` (for the source and the
documents `doc()` and `document()` read), `xsl:sort` (in `xsl:for-each`, `xsl:apply-templates`,
`xsl:for-each-group` and `xsl:perform-sort`; the codepoint collation and
`html-ascii-case-insensitive`, `case-order`, and `lang`, see "Sorting in
a language" below; a collation URI
that names no collation is the error of the instruction,
`default-collation` takes the first URI of its
list that names one, the other collations Saxon knows are rejected as
unsupported; the default collation holds for the XPath expressions
(not for `use-when` and static variables, which have the codepoint
collation), `xsl:key`, `xsl:for-each-group`, and for
`xsl:sort` and `xsl:merge-key` without `collation`, `case-order` and
`lang`; cases `collation-html-ascii`, `collation-default-html`), `xsl:analyze-string`, `xsl:next-match`,
`xsl:apply-imports`, `xsl:result-document` (with named `xsl:output`
formats), `xsl:attribute-set` (with `use-attribute-sets` on literal
result elements, `xsl:element` and `xsl:copy`), `xsl:character-map`
(with `use-character-maps` on `xsl:output` and `xsl:result-document`;
applied to text and attribute values as Saxon applies it),
`xsl:namespace` (a namespace node of the element being built, or, in a
function and in a variable or parameter with `as`, one without a parent; a computed URI of
white space only writes none, as Saxon), namespace nodes in every
instruction and pattern (cases `tests/data/xslt/namespace-*` and
`err-namespace-node-*`: template rules and their built-in
rules, copies, `xsl:number`, keys, grouping, `snapshot()` and so on; a
result with one at its top can be read with `TransformToRaw` or written
with the adaptive method, the other methods raise `SENR0001`, json for more than one item
`SERE0023`),
`xsl:namespace-alias`
(literal result elements, their attributes and namespace nodes, as
Saxon applies it), simplified stylesheets (a literal result element
with `xsl:version` as the stylesheet or as an included or imported
module), `xpath-default-namespace` (expressions, patterns, sequence
types and the names of `xsl:strip-space` and `xsl:preserve-space`), `xml:base` in a
stylesheet (the static base URI of the instructions below it, of the
`href` of `xsl:include` and `xsl:import`, and of temporary trees),
`xsl:key` (with `composite="yes"` the whole value of the key is one
key value and `key()` takes its second argument as one value; a node
whose key has `NaN` is found by no value, as in Saxon: case
`tests/data/xslt/key-composite`; `XTSE1222` for declarations of one
name that differ in `composite`; an untyped value given to `key()`, a
node or an `xs:untypedAtomic`, is compared as a string and, as in Saxon,
also cast to the type of every kind of typed value the key has in that
document: `key('by-number', @ref)` finds a key made with
`xs:integer(@id)`, and a value that cannot be cast is `FORG0001`; XSLT
3.0 compares it as a string only; not for a composite key and not for
`xs:QName` values: case `tests/data/xslt/key-untyped-value`) and
`xsl:decimal-format`,
`extension-element-prefixes` (no
extension instruction is known: their `xsl:fallback` runs, without one
`XTDE1450` when evaluated); `key()`, `generate-id()`, `regex-group()`,
`current-group()`, `current-grouping-key()`, `format-number()`,
`unparsed-text()`, `unparsed-text-lines()` and
`unparsed-text-available()` (UTF-8, UTF-16, UTF-32, ISO-8859-1,
ISO-8859-15, Windows-1252 and US-ASCII with their usual alias names;
another encoding raises FOUT1190, as does a byte the encoding does not
define, and `unparsed-text-available()` is false) and `json-doc()` (no encoding argument: UTF-8, UTF-16 and
UTF-32), decoded as the XPath evaluator decodes its text resources, `type-available()` (true for the built-in types of XML
Schema the XPath units know and `xs:numeric`; an unprefixed name is in
no namespace; a string that is no name is `XTDE1428`), `unparsed-entity-uri()` and `unparsed-entity-public-id()`
(no DTD is read, so they give the zero-length string; `XTDE1370` and
`XTDE1380` when the context node's root is no document node),
`function-available()`, `element-available()` (true for every XSLT
element the processor supports; for `xsl:evaluate` see below) and
`system-property()` (`xsl:version` is `3.0`, `xsl:xpath-version` `3.1`,
`xsl:xsd-version` `1.1`; vendor and product are this library's;
`xsl:supports-serialization`, `xsl:supports-backwards-compatibility`,
`xsl:supports-namespace-axis` and
`xsl:supports-higher-order-functions` are `yes`,
`xsl:is-schema-aware` and
`xsl:supports-streaming` are `no`, `xsl:supports-dynamic-evaluation`
follows the transformer's `AllowEvaluate`, see below; cases
`capabilities*`) and `format-date()`, `format-time()` and
`format-dateTime()` in English (numbers, roman numerals, letters, words,
ordinals, names, widths);
output methods xml, html (HTML5, HTML 4 with `version="4.0"`), xhtml
(XHTML 1.0 elements with the
HTML indentation, as Saxon writes it; also the default for an `html`
root element in the XHTML namespace, as in Saxon, but xml when the
principal stylesheet module has a version below 2.0 and no
`xsl:result-document` writes the result; XHTML5 with
`html-version="5"`, see below), text, and json and
adaptive of XSLT 3.0 (see below) in UTF-8, UTF-16 (also UTF-16BE and
UTF-16LE), US-ASCII,
ISO-8859-1, ISO-8859-15 or windows-1252 (with xml, html and xhtml a character of text or an attribute
value the encoding does not have is a character reference, as in Saxon;
in a name, and with method text, it is the error SERE0008, raised as
`ELandrixXmlXPathError`), indented as Saxon indents, with
`cdata-section-elements` (xml and xhtml, with html for elements in a
namespace such as SVG; CDATA sections as Saxon writes them), `doctype-system`, `doctype-public` and `normalization-form` (NFC, NFD,
NFKC, NFKD; applied after the character map, as in Saxon) and
`byte-order-mark` (UTF-8, UTF-16BE and UTF-16LE only with `yes`, UTF-16
big endian with a byte order mark unless `no`; for the `html` method in
UTF-8 only if the encoding is given as `UTF-8` in any case, as in Saxon). XSLT 3.0
output properties (section 26.1): `html-version` (an `xs:decimal`; the
`html` method writes HTML5 for 5 in any decimal form and HTML 4 for 4.0
and 4.01, the `xhtml` method writes
XHTML5 for 5 and XHTML 1 for any other version, another value with the
`html` method, 4 too, is SESU0013, as in Saxon; without `html-version`
the `version` property decides). HTML 4 as Saxon writes it: no DOCTYPE
unless `doctype-public` or `doctype-system` asks for one, `source`,
`track`, `wbr` and `keygen` with end tags, elements in a namespace (also
XHTML) with their prefixes and, when empty, as `<p/>` (URI attributes and
the Content-Type `meta` as in HTML), SERE0014 for a control character
from U+0080 to U+009F in escaped text or an attribute value that is not a
URI, unless a character map replaces it. XHTML5 as Saxon writes it
(Serialization 3.1 section 6): the void elements of HTML5 as `<br/>`,
`<!DOCTYPE html>` before an `html` document element in no namespace or
the XHTML namespace when there is no `doctype-system` (also after text
before it, as Saxon; white space before the first element is dropped),
the prefixes of the XHTML, SVG and MathML namespaces removed from
element names (so also with the `html` method when it writes HTML5). `item-separator` (also `#absent` on `xsl:output` and
`xsl:result-document`) with the `xml`, `html`, `xhtml` and `text`
methods and in the tree of `TransformToTree` (XSLT 3.0 section
2.3.6.1): the items of the result, arrays flattened, are written into
the tree with the separator as text between them (an attribute node
`SENR0001`, a map `XTDE0450`, as in Saxon); the `json` and `adaptive`
methods use it as `fn:serialize` does (see below). `parameter-document` (on `xsl:output` read when the stylesheet
is compiled, on `xsl:result-document` an attribute value template read
when it runs; through the document resolver, a missing or ill-formed
document `FODC0002`, another document element `SEPM0017`):
its parameters take precedence over the attributes of the same element
(`cdata-section-elements` and `suppress-indentation` merged, the
character map replaced, also by an empty `use-character-maps`; of
several `xsl:output` declarations of one name the document of the
highest import precedence is taken, two different ones of the same
precedence are `XTSE1560` unless one of a higher precedence replaces
them), and the attributes of `xsl:result-document` over its output definition, also over that definition's parameter
document (XSLT 3.0 sections 25.1 and 26.1);
`SetOutputProperty` does not take it (unsupported). `build-tree` `no`
with a tree method writes the same output. The exceptions from what
Saxon does are listed under
[XSLT: the specification, not Saxon](#xslt-the-specification-not-saxon). The report stylesheet of the KoSIT validator and the XRechnung
visualization (invoice to XR XML to HTML) run with it: for the 86
invoices of the KoSIT test suite the report, the XR XML and the HTML
are the ones Saxon writes, byte for byte (up to the values of
`generate-id()`), and so are the reports of the
Peppol BIS and ZUGFeRD configurations, also for a schema error, a
document that is not well-formed and one no scenario matches
(`tools/xslt-crosscheck.py`).
Anything else is rejected when the stylesheet is loaded
(`xecUnsupported`), never run differently; only a serialization
attribute of `xsl:result-document` computed at run time can ask for an
unsupported value, a computed collation another collation and a
computed `lang` (or any `lang` with a computed `data-type`) a language
whose order is not supported, which
raise `xecUnsupported` when the instruction is evaluated; an `encoding`
the serializer does not write raises `xecUnsupported` (with the `json`
method, and the `adaptive` method once it writes a node, `SESU0007`) only when a result is serialized in it (an
`xsl:output` of lower import precedence may name one).

`xsl:apply-templates` takes any items, not only nodes, and so does the
initial match selection (XSLT 3.0 sections 6.3 and 6.7): the built-in
rules write an atomic value as text, apply templates to the members of
an array and follow the `on-no-match` of the mode. Patterns match them
with `.` and predicates (`match=".[. instance of xs:integer]"`); node
patterns take `union` (or `|`), `intersect`, `except`, parentheses and
XPath comments, every axis from the child axis down, a call of
`root()`, `id()`, `element-with-id()`, `key()` or `doc()` or a variable
as their start; also
`group-starting-with` and `group-ending-with` match any items (cases
`apply-templates-items-*`, `pattern-set-operators`,
`group-pattern-atomic`). `xsl:sequence` has a `select` attribute or a
sequence constructor (both: `XTSE3185`; case `sequence-constructor`). The
regular expression of `xsl:analyze-string` may match a zero-length
string (case `analyze-string-zero-length`). The same name test in
`xsl:strip-space` and `xsl:preserve-space` of one import precedence is
`XTSE0270`.
`[xsl:]expand-text` (text value templates in sequence
constructors and `xsl:text`; braces with only white space and comments
are the empty sequence there and a zero-length string in an attribute
value template) and `xsl:iterate` (with `xsl:param`,
`xsl:next-iteration`, `xsl:break` and `xsl:on-completion`; not
streamed) are supported, also in a stylesheet with `version="2.0"`, as
Saxon runs them. `xsl:break` and `xsl:next-iteration` outside a tail
position of `xsl:iterate` are `XTSE3120` as in Saxon, also where they
are not inside an `xsl:iterate` at all (`XTSE0010` would do there too).
The `select` of `xsl:iterate` is evaluated completely before the first
iteration (as that of `xsl:for-each`), where Saxon reads it item by item:
an `xsl:break` does not save evaluating the rest, and an error in an
item after the break still fails the instruction.
`cache="yes"` on `xsl:function` (also `true` or `1`; XSLT 3.0 makes it a
hint) lets a run remember the function's results: a call whose
arguments have the same types and values as those of an earlier call
(compared by their string values; an `xs:double` or `xs:float` by its
exact value, a QName also by its namespace URI) gives the earlier result
without running the body, so its `xsl:message` instructions do not run
again either. Only calls whose arguments and result hold no node and no
function item are remembered, at most 100,000 results per run, and an
error is not remembered; a result is remembered also when the body made
nodes, so the `generate-id()` of a node made inside is the same for the
same arguments, as in Saxon (cases `tests/data/xslt/function-cache` and
`function-cache-nodes`). `new-each-time="no"` (XSLT 3.0: the function is
deterministic) works as `cache="yes"`, as in Saxon; `yes` and `maybe`
remember nothing unless `cache="yes"` is given too (case
`function-new-each-time`).
Static variables and parameters of XSLT 3.0 (top-level `xsl:variable`
and `xsl:param` with `static="yes"`, also `true` or `1`) are evaluated
when the stylesheet is loaded, in stylesheet tree order (the modules of
`xsl:include` and `xsl:import` at their places): each is in scope for
the `use-when`, shadow attributes and static variables after it, not in
its own declaration, and a static expression sees no other variable
(`XPST0008`). A static parameter gets the value set with
`TLandrixXmlXsltStylesheet.SetStaticParameter` or
`SetStaticParameterXPath` before loading (a transformer cannot set it,
`xecInvalidArgument`). When loading, a parameter with `required="yes"`
and no value is `XTDE0050`, and so is one without a value and without
`select` whose declared type needs a value. A supplied value or the
`select` of a parameter that does not match the declared type is
`XTTE0590`, the `select` of a variable `XTTE0570`. In a run they are
ordinary global variables: a value of atomic values only is the one from
loading, any other (with a node, a map, an array or another function
item) is evaluated once more from the `select` or the supplied value and
belongs to that run; the `select` of a static declaration still sees only the
static variables: where a non-static declaration of higher import
precedence overrides a static one of the same name, everything else
sees the non-static one, but a static `select` the static one, as at
load time (as the W3C case static-027 expects; case `static-shadowed`).
Static declarations of one name in several modules: the one of the
highest import precedence is in force; one of higher precedence after
one of lower precedence must be of the same kind with the same value
(`XTSE3450`). The values are compared with `deep-equal()`, which is
looser than the identity the specification asks for (equal values of
different types and different nodes with the same content count as the
same), with two exceptions: two parameters whose values were both
supplied before loading are not compared (they have the same value),
and otherwise a value with a function item (maps and arrays too) is
always inconsistent. As in Saxon, a static declaration has no content besides
white space (`XTSE0010`; `XTSE0620` with a `select` attribute), a static
variable needs a `select` and a required parameter has none (both
`XTSE0010`), and `static` on a local variable or parameter is `XTSE0090`
(cases `tests/data/xslt/static-*`, `err-static-*`).
`xsl:map` and `xsl:map-entry` of XSLT 3.0 make maps: `xsl:map-entry`
a map of one entry (the `key` atomized must be one atomic value,
`XPTY0004`; an `xs:untypedAtomic` key stays one, as in Saxon, where
XSLT 3.0 casts it to `xs:string`: lookups are the same either way, but
the key keeps its type (`map:keys`, `instance of`, a declared type
such as `map(xs:string, item())`); the value of `select` or of the sequence constructor, nodes
it makes without a parent; both is `XTSE3280`), `xsl:map` the maps its
sequence constructor gives merged into one (an item that is no map is
`XTTE3375`, a key in two of them `XTDE3365`). A map in element content
is `XTDE0450` (cases `tests/data/xslt/map-*`). The output methods `json`
and `adaptive` of XSLT 3.0 (on `xsl:output`, `xsl:result-document` and
through `SetOutputProperty`) serialize the raw result, the items the
templates give, as `fn:serialize` does with these methods but with the
defaults of `xsl:output` (`omit-xml-declaration` is `no`, so an element
or comment written by the adaptive method gets an XML declaration, as
in Saxon), with
`allow-duplicate-names`, `json-node-output-method`, `indent`, the
character map, `normalization-form` and `item-separator`; `build-tree`
may be `no` with them and `yes` with the other methods (cases
`output-json*`, `output-adaptive`, `result-document-json`,
`result-document-adaptive`). `TransformToTree` builds the principal
result as a tree also with these methods (a map at its top is
`SENR0001`, `XTDE0450` with an `item-separator`); a result document of these methods holds its serialization
as one text node in `Tree`. With `encoding="us-ascii"`, a comment
holding a character the encoding does not have is `SERE0008` in the
adaptive output as with the xml method, where the output is written in
that encoding (not from `TransformToUtf8`); Saxon
writes `_170_` for such a character there (see
[XSLT: the specification, not Saxon](#xslt-the-specification-not-saxon),
mark `adaptive-comment-encoding`).
`xsl:on-empty`, `xsl:on-non-empty` and `xsl:where-populated` of XSLT 3.0
(section 8.4) make content depending on what a sequence constructor
gives. `xsl:on-empty` (`select` or content; it must be the last
instruction of its sequence constructor, only `xsl:fallback` may follow,
else `XTSE0010`) gives the result of the sequence constructor when the
other instructions give only vacuous items (zero-length text nodes,
atomic values whose string value is empty, documents without children,
arrays of them); those
items are dropped then. `xsl:on-non-empty` gives its result in its place
only when they give a non-vacuous item. `xsl:where-populated` drops the
items deemed empty: an element or document without children (attributes
do not count), another node with an empty string value, an atomic
value whose string value is empty, an empty map, an array of such
items. The output of a sequence
constructor is kept back only where one of these instructions needs it:
with `xsl:on-empty` or `xsl:on-non-empty`, until the first non-vacuous
item, or to its end when an `xsl:on-non-empty` comes before that item;
in `xsl:where-populated`, an element at its top until the element's
first child comes. Without them (and without `xsl:try`, see below)
nothing is kept back (cases `on-empty-*`,
`on-non-empty-*`, `where-populated-*`). Saxon applies these rules
differently in five places; this library keeps the specification (see
[XSLT: the specification, not Saxon](#xslt-the-specification-not-saxon),
marks `on-empty-separator` to `where-populated-empty-node`).
`xsl:try` and `xsl:catch` of XSLT 3.0 (section 8.3) catch dynamic
errors: the value of `select` or of the sequence constructor before the
first `xsl:catch` (both: `XTSE3140`) is kept back until it is complete;
on an error the first `xsl:catch` whose `errors` name tests (`*`,
`prefix:*`, `*:local`, `Q{uri}*`, a QName without prefix in no
namespace, an EQName; default `*`) match the code drops it and gives its
own result (`select` or content, both: `XTSE3150`) with the variables
`err:code`, `err:description`, `err:value` (the third argument of
`fn:error`, the message of `xsl:message terminate="yes"`), `err:module`,
`err:line-number`, `err:column-number` (of the instruction that failed)
and `err:additional` (empty); without a match the error goes on.
`rollback-output="no"` is accepted and works as `yes` (the output can
always be dropped). Not caught: resource limits (`MaxDepth`,
`MaxTemplateDepth`, `MaxStackBytes` and the like, also a limit of
the reader while `document()` loads a document), what is not supported
(`xecUnsupported`, and `FOER0000` other than from `fn:error`, such as a
relative `href` of `xsl:result-document` without a base output URI),
and an error of a global variable or parameter read
inside the `xsl:try` (the error belongs to the declaration). Secondary
result documents completed before the error are kept, messages too; an
`xsl:result-document` that failed frees its URI. An error in passing the
result on to its parent (an attribute after a child element) comes
after the `xsl:try` and is not caught. `xsl:break` and
`xsl:next-iteration` may be the last instruction of an `xsl:try` or
`xsl:catch` in tail position (cases `try-*`, `err-try-*`).
`xsl:context-item` (XSLT 3.0 section 10.1.1, the first child of
`xsl:template`) checks the context item a template is called with:
`use="required"` is `XTTE3090` without one (a template rule without a
name allows `required` only, else `XTSE0020`), `use="absent"` runs the
template and its parameters without one (with `as`: `XTSE3088`), and
`as` (an item type) is `XTTE0590` for a context item of another type,
which is not converted. `xsl:global-context-item` (section 3.5.6) does
the same for the source document as the context item of the global
variables and of an `InitialTemplate`: `use="required"` without a
source document is `XTDE3086`, `use="absent"` leaves them without
one (the templates applied to the source still get it), `as` is
`XTTE0590` for a source document that does not match (a type the
function conversion rules would reach by atomizing the document node is
not supported); one per module (`XTSE3087`), and the same `use` and
`as` in every module (`XTSE3087`): the `as` values are compared as text
without white space (no `as` counts as `item()`), not as types, which
XSLT 3.0 section 3.5.6 asks for, and only the first declaration's type
is parsed; with `as` and `use="absent"` `XTSE3089`. `xsl:assert` (section 23.2) does nothing unless the
transformer's `EnableAssertions` is set; then a test that is false or
raises a dynamic error ends the run like `xsl:message
terminate="yes"` with the code `XTMM9001` (or its `error-code`), which
`xsl:try` can catch. A run ended by `xsl:message terminate="yes"` or by
another `xsl:assert` in a stylesheet function the test calls keeps its
own code (it is not taken as this assertion failing). `xsl:fork` (section 16.1) runs its `xsl:sequence`
instructions in order (or its one `xsl:for-each-group`; anything else
is `XTSE0010`, `xsl:fallback` is ignored), and `xsl:source-document`
(section 18.1) reads the document of `href` (resolved against the
static base URI, read as `doc()` reads it; a fragment identifier
selects no element, the default resolver reads the whole document) and
runs its content with
the document node as the focus; both without streaming, also with
`streamable="yes"`, as XSLT 3.0 section 19.10 allows a processor
without streaming. `validation="strict"` and `type` are not supported
(no schema awareness); `use-accumulators` names the accumulators that
apply to the document (see the accumulators below); there is no current
template rule in its content (`xsl:next-match` is `XTDE0560`) (cases
`context-item`,
`err-context-item-*`, `global-context-item`, `err-global-context-item-*`,
`assert-disabled`, `fork`, `source-document`,
`err-source-document-missing`, `err-source-document-next-match`).

Sorting in a language: `lang` on `xsl:sort` and `xsl:merge-key` (also as an
attribute value template, evaluated once per sort) gives the order of Saxon
HE, which is the one of `java.text.Collator`: letters, digits and most
punctuation count first, then accents, spaces and hyphens, then upper and
lower case. So in German `Ärger` stands next to `Arger`, `co-op` next to
`coop` and `haus` before `Haus`, all before `Zimmer` (case `sort-lang`). It
is not the Unicode Collation Algorithm: a character these collators do not know comes
after all others, by its UTF-16 code units, in the root order for example
`Ł` and `Ø`.

- With an order of their own: `cs`, `da`, `es`, `hr`, `hu`, `pl`, `sk`, `sv`
  and `tr` (case `sort-lang-own`).
- In the root order: `de`, `en`, `it`, `pt`, `nl` and every other language
  without an order of its own in the collators, also an unknown one and an
  empty computed value. An empty literal value is no `lang`.
- Rejected as unsupported (`FOER0000`), because the collators have another
  order for them: `ar`, `be`, `bg`, `ca`, `el`, `et`, `fi`, `fr`, `he`
  (`iw`), `hi`, `is`, `ja`, `ko`, `lt`, `lv`, `mk`, `nb`, `nn`, `no`, `ro`,
  `ru`, `sl`, `sq`, `sr`, `th`, `uk`, `vi` and `zh`.

Only the first part of the language code counts, in upper or lower case, not
the region or script (`sv-FI`, case `sort-lang-avt`); a value that is no
language code is `XTDE0030` (cases `err-sort-lang*`). A `collation` wins
over `lang` (a computed `lang` is then only compared with those of the
other merge sources, not checked), and `data-type="number"` and keys that are no strings are
sorted as without it (but a language whose order is not supported is
rejected with them too, unless `data-type="number"` is given). With `case-order` the case decides after everything else, by
the first letter that is upper case in one string and not in the other
(lower case with `lower-first`; case `sort-lang-keys`). Two merge keys with
another `lang` are `XTDE2210` (`de` and `de-DE` too), and items whose keys
are equal in the language are one group, for example `ä` as one character
and as `a` with a combining diaeresis (cases `merge-lang`,
`err-merge-key-lang*`). `lang` of `xsl:number` and `format-date()` is
another matter, and the collation URIs of the Unicode Collation Algorithm
and of Saxon are not supported.

`xsl:merge` (XSLT 3.0 chapter 15, without streaming) with its
`xsl:merge-source` children (`name`, `for-each-item`, `for-each-source`,
`select`, `sort-before-merge`, `use-accumulators`), their `xsl:merge-key`
children (`select` or a sequence constructor, `order`, `data-type`,
`case-order`, `collation`, `lang`) and the one `xsl:merge-action`, in which
`current-merge-group()` (also with the name of a merge source) and
`current-merge-key()` give the items and the key values of the group,
the first item of the group is the context item, `position()` the number
of the group and `last()` the number of groups. All input sequences are
read before the first group is written: the documents of
`for-each-source` (a sequence of `xs:string` or `xs:anyURI`, each
resolved against the static base URI and read as `doc()` reads it,
`FODC0002` if there is none) are whole trees. With `streamable="yes"`
the items `select` gives are snapshots, as section 15.4 asks also of a
processor without streaming: a merge key and the `xsl:merge-action` see
such a node with its ancestors and their attributes, not the rest of
its document, and with the accumulator values of the original (case
`merge-streamable`). To a document of `for-each-source` apply the
accumulators of `use-accumulators` (none without it); in a stylesheet
with accumulators such a document is a node of its own when the list
does not name all of them, as for `xsl:source-document` (case
`merge-accumulators`).
As in Saxon,
the merge keys of two merge sources are compared (`XTDE2210`) by their
effective values, so `order="ascending"`, the default collation (of keys
without `lang` and `case-order`) and
white space around a value count as the attribute left out (when the
stylesheet is loaded for literal values, in the run for attribute value
templates; case `merge-key-compatible`, `err-merge-key-*`), and
`use-accumulators` and `streamable` are
accepted without `for-each-source` (`use-accumulators` changes nothing
there, `streamable="yes"` gives snapshots there too; cases
`merge-attributes`, `merge-streamable`).
`current-merge-key()` gives the key values after atomization, an
`xs:untypedAtomic` one as `xs:string` (`data-type="number"` converts
nothing; case `merge-key-string`). The merge keys of an `xsl:merge`
written in an `xsl:merge-action` see the current merge group and key of
the outer `xsl:merge`, as the `select` of its merge sources does (case
`merge-key-outer-group`). `xsl:merge` clears the current template rule:
`xsl:next-match` and `xsl:apply-imports` in an `xsl:merge-action` are
`XTDE0560` (case `merge-rule`).
A function item such as `current-merge-group#0` or `current-merge-key#0`
and the body of an inline function have no current merge group and key:
their call is `XTDE3480` or `XTDE3510` (case `merge-function-items`).
Not supported: a `collation` other than the codepoint collation and
`html-ascii-case-insensitive`, `validation` other than `strip` and `preserve`, and
`type` (no schema awareness). `last()` in a merge key is 1 (section
15.5: the focus is the one item; case `merge-key-last`).
Errors: `XTSE0010` (a child that does not belong there, no
`xsl:merge-source`, none or two `xsl:merge-action`), `XTSE3190` (two
merge sources of one name), `XTSE3195` (`for-each-item` with
`for-each-source`), `XTSE3200` (`select` and content on
`xsl:merge-key`), `XTSE2200` (merge sources with different numbers of
keys), `XTDE2210`, `XTDE2220` (an input sequence is not in the order of
its keys and has no `sort-before-merge`), `XTTE2230` (key values that
cannot be compared; `XTDE1030` when found while `sort-before-merge`
sorts), `XTTE1020` (a key of more than one value), `XTSE3470` and
`XTSE3500` (the functions in a pattern), `XTDE3480` and `XTDE3510` (no
current merge group or key: outside an `xsl:merge-action`, in a called
template or stylesheet function, in a global variable), `XTDE3490` (no
merge source of that name) (cases `merge`, `merge-*`, `err-merge-*`).
`xsl:evaluate` (XSLT 3.0 section 10.4, without streaming) evaluates a
string as an XPath 3.1 expression: `xpath` (the string), `as`,
`context-item`, `with-params` (a map from `xs:QName` to the values),
`namespace-context`, `base-uri` and `schema-aware` (both attribute value
templates), `xsl:with-param` children and `xsl:fallback`. It is
**disabled by default**: set `AllowEvaluate` of the transformer to run
it. A string from a source document or a parameter is code: with
`AllowEvaluate` whoever writes that string can read every document the
resolver gives out (`doc()`, `unparsed-text()`, `json-doc()`), call the
public functions of the stylesheet, through `function-lookup()` also the
private ones and `key()`, `document()`, `system-property()` and the
other functions of XSLT, and use as much time and memory as the limits
of the transformer allow, so allow it only for stylesheets
and inputs you trust. While it is disabled the instruction runs its
`xsl:fallback` children, or raises the dynamic error `XTDE3175` without
one; an instruction that is not reached is no error (case
`evaluate-disabled`).
The target expression sees the parameters of the instruction only (the
`xsl:with-param` children and the entries of the `with-params` map; the
map wins for a name in both), no variable of the stylesheet; the context
item is the value of `context-item`, absent without it (`XPDY0002` when
the expression needs it), position and size are 1 with a context item. Its namespaces are
those of the instruction, with `xpath-default-namespace` for elements
and types, or the in-scope namespaces of the `namespace-context` node
(its unprefixed one for elements and types; of the parent element for an
attribute, text or namespace node; none at all, not even `xml`, for a
document node or a namespace node without a parent); its static base URI is that of the instruction or the value of
`base-uri`, taken as it is (white space around it removed), and `doc()`,
`unparsed-text()` and the like resolve against it. XPath 1.0
compatibility mode is off, also in a stylesheet of version 1.0 (cases
`evaluate-basic`, `evaluate-namespace-context`, `evaluate-base-uri`).
It can call the functions of XPath 3.1 this library has, the stylesheet
functions with visibility `public` or `final` (not a private one, which
is the default in `xsl:stylesheet`), and of the functions of XSLT
`format-date()`, `format-time()`, `format-dateTime()`, `format-number()`
(with the decimal formats of the stylesheet), `generate-id()`,
`copy-of()` and `snapshot()`; the other functions of XSLT (`current()`,
`key()`, `document()`, `system-property()`, `current-group()`,
`regex-group()`, the accumulator functions and so on) are unknown in it,
as in Saxon. `function-lookup()` in the target expression finds those
functions and the private stylesheet functions all the same, as in
Saxon, and also `current-group#0` and `current-grouping-key#0`, whose
lookup fails in Saxon (here only their call does, with `XTDE1061` or
`XTDE1071`; cases `evaluate-functions`, `evaluate-function-lookup`). The target expression and a function it
calls have no current group, merge group, captured substrings or
current output URI of the instruction's surroundings.
`schema-aware` is checked (`yes`, `no`, `true`, `false`, `1`, `0`) and
changes nothing: there are no schema components in either case (case
`evaluate-schema-aware`).
Errors: `XTDE3160` (the string is no valid expression: a syntax error,
an unknown function, variable or prefix), `XTTE3165` (`with-params` is
not one map with `xs:QName` keys), `XTTE3170` (`namespace-context` is
not one node), `XTTE3210` (`context-item` has more than one item),
`XPTY0004` (the `xpath` value is not one string, or the result does not
match `as`), `XTDE0030` (a `schema-aware` value that is no boolean;
`XTSE0020` without a value template), `XTSE0010`, `XTSE0090`, `XTSE0670`
(two `xsl:with-param` of one name), `XTSE0020` (`tunnel="yes"` on
`xsl:with-param`); a dynamic error of the target expression keeps its
code (cases `evaluate-basic`, `err-evaluate-*`). The compiled target
expressions are kept for the run, per instruction, static context and
string (up to 256 static contexts and 4,096 expressions; at either
bound all of them are released the next time an instruction evaluates
another string or static context than its last one; while a target
expression is running nothing is released, and an expression that does
not fit within the bounds is not kept), and freed with it.
`element-available('xsl:evaluate')` and
`system-property('xsl:supports-dynamic-evaluation')` follow
`AllowEvaluate` when the stylesheet runs (false and `no` without it, as
Saxon with dynamic evaluation disabled: case `capabilities-noevaluate`);
in `use-when` and other static expressions, where the transformer and its
property are not known yet, they are true and `yes`. A stylesheet that
wants to know tests at run time, or gives `xsl:evaluate` an
`xsl:fallback`.
Accumulators (XSLT 3.0 section 18.2, without streaming):
`xsl:accumulator` (`name`, `initial-value`, `as`; `streamable` is
checked and ignored) with its `xsl:accumulator-rule` children (`match`,
`phase` `start` or `end`, `select` or a sequence constructor, the
variable `$value` in both but not in the pattern), read with
`accumulator-before()` and `accumulator-after()`. The values of an
accumulator for a tree are computed with the first call for a node of
that tree, in one pass over the tree in document order, and kept for
the run; for a tree no call asks about, no value is computed. Of the rules that
match a node in one phase the last one counts; of the declarations of
one name the one of the highest import precedence (two of that
precedence are `XTSE3350`). The initial value and the value of a rule
are converted to the type of `as` with the function conversion rules
(`XPTY0004` raised by the calls for the values that depend on it, see
below, not when the stylesheet is loaded). An accumulator belongs to its package: it has no
visibility, and one of the same name in another package is another
accumulator.
Every accumulator applies to every tree (temporary trees, the documents
of `doc()` and `document()`, trees given as parameters, the source
document of a run that starts with an initial template or function),
except where a `use-accumulators` attribute names them, in three
places (sections 18.2.2 and 15.3; a copy that keeps the accumulators of
its original follows it, see below): to the documents of
the initial match selection (the source document of a run that starts
by applying templates, or the trees of `SetInitialMatchSelectionXPath`)
apply the accumulators of `use-accumulators` on the `xsl:mode`
declaration of the initial mode (none without it), to a document read
by `xsl:source-document` those of its `use-accumulators` (none without
it; `#all` for all of the package), and to a document read by the
`for-each-source` of an `xsl:merge-source` those of that element's
`use-accumulators`, in the same way (case `merge-accumulators`). A call
for another accumulator is `XTDE3362`. In a stylesheet with
accumulators, an `xsl:source-document` or such an `xsl:merge-source`
whose `use-accumulators` does not name all of them reads a document
node of its own, one per list, not the node `doc()` gives for the URI
(section 18.1: a different node where `use-accumulators` differ).
Two `xsl:mode` declarations of one mode and precedence that
name the same accumulators (in any order and spelling, or `#all` for
all of them) do not conflict, as in Saxon (case
`mode-accumulators-equivalent`); other lists are `XTSE0545` when that
precedence is the highest one with a `use-accumulators` for the mode
(a declaration of a higher precedence decides otherwise).
`copy-of()`, `snapshot()` and `xsl:copy-of` with
`copy-accumulators="yes"` give copies with the accumulator values of
their originals, and with the accumulators that apply to the original's
tree (section 18.2.10), as long as the copy is a tree of its own: a copy
written into the content of an element or document node is a part of
that tree and has its values.
Errors: `XTSE3300` (`use-accumulators` with a name twice, `#all` beside
a name, or a name no accumulator of the package has), `XTDE3340` (the
argument is no name or names no accumulator of the package),
`XTDE3350` (no context item), `XTTE3360` (the context item is an
attribute, a namespace node or no node), `XTDE3400` (a rule or the
initial value of an accumulator needs a value of the same accumulator).
An error in a rule or in the initial value is raised by the calls for
the values that depend on it (section 18.2.5): the value of the visit
whose rule failed and those of all later visits (each value comes from
the one before it; the W3C case `accumulator-056` expects the error
also after a rule that does not read `$value`). The values before it
are there, and an accumulator nobody asks for raises nothing (case
`accumulator-error-dependency`). A cycle (`XTDE3400`) is an error of
the accumulator as a whole and comes with every call (case
`accumulator-errors`).
(Cases `accumulator`, `accumulator-*`, `mode-accumulators-equivalent`,
`err-accumulator-*`, `err-use-accumulators-*`.)
The functions of XSLT 3.0 `copy-of()` and `snapshot()` (sections 18.3
and 18.4, without streaming) copy their nodes as `xsl:copy-of` does
(new trees on every call, namespaces kept, base URIs kept, but a
copied attribute, text node, comment or processing instruction without
its parent has none; as for
`xsl:copy-of`, an item that is an element with an `xml:base` of its own gets
that value, a relative one resolved against the static base URI of the
call; case `copy-of-relative-base`); a
snapshot of a node with a parent also copies the ancestors with their
namespaces and attributes but no other children, and its base URIs are
those of the originals (a node without a parent is copied as `copy-of()`
copies it). Other items, also arrays with the nodes they hold, are
returned as they are. The copies keep the accumulator values of their
originals (see the accumulators above).
`current-output-uri()` (section 25.3.1) is the transformer's
`BaseOutputUri` (absent if that is empty) or the URI of the
`xsl:result-document` being evaluated, absent in stylesheet functions,
inline functions, calls of a function item (`current-output-uri#0`),
global variables and parameters and patterns.
`available-system-properties()` (section 20.4.5) names the
`system-property()` names in the XSLT namespace. `stream-available()`
(section 18.1.3) is true when the resource can be parsed up to the start
tag of its first element, as in Saxon (a later XML error does not
count); the resource is loaded and decoded whole, outside the
one-load-per-URI cache of `doc()`.
`copy-of()` and `snapshot()` cannot be called in static expressions,
and `function-available()` is false for them there. (Cases
`copy-of-function`, `snapshot`, `current-output-uri`,
`available-system-properties`, `stream-available`, `type-available`,
`unparsed-entity`, `static-copy-of`.)
Shadow attributes (an attribute `_name` on an XSLT element, XSLT 3.0
section 3.13.2) are static value templates evaluated when the stylesheet
is loaded; the value replaces the attribute `name` (which is then
ignored), also `use-when`, `static`, `version` and the `href` of
`xsl:include` and `xsl:import`. On a literal result element `_name` is an
ordinary attribute (cases `shadow-attributes`, `err-shadow-*`).
`xsl:mode` declarations of XSLT 3.0 are supported too: `on-no-match`
(`text-only-copy`, `deep-copy`, `shallow-copy`, `deep-skip`,
`shallow-skip`, `fail`), `on-multiple-match="fail"` (`XTDE0540`),
`typed` (`yes`, `lax` and `strict` are `XTTE3100` for an element or
attribute node, as nothing is typed here, as in Saxon HE), `visibility`
(an `InitialMode` must not be a mode declared `private`, other than
the default mode and the unnamed mode, and needs a template rule or an
`on-no-match`, as in
Saxon; the default visibility does not count),
`warning-on-*` (no warnings are reported) and `streamable` (ignored, as by
Saxon HE); conflicting declarations of the same import precedence are
`XTSE0545`. `[xsl:]default-mode` sets the mode of `xsl:apply-templates`
and template rules without a `mode` (also on the element itself), and
`InitialMode = ''` (or `#default`) starts in the principal module's
default mode, as Saxon does, `#unnamed` in the unnamed mode; an initial
mode without a source document, an `InitialTemplate` and an initial
match selection is
`XTDE0044`; an initial template
starts in the unnamed mode, also with an `InitialMode` (which must
exist), as in Saxon.
How a run starts (XSLT 3.0 section 2.3): besides the source document
with an `InitialMode` and an `InitialTemplate`, the transformer has an
`InitialFunction` (a Clark name; its arity is the number of arguments
added with `AddFunctionArgument` (a string, `xs:untypedAtomic`),
`AddFunctionArgumentTree` (a document node) and
`AddFunctionArgumentXPath`, in order; `ClearFunctionArguments`). The
public or final stylesheet function of that name and arity is called
(in an `xsl:stylesheet` a function without a `visibility` attribute is
private; none is `XTDE0041`), the arguments converted as in a function
call, in temporary output state (`xsl:result-document` is `XTDE1480`,
`current-output-uri()` empty), and its result is the principal result:
`Transform` and `TransformToUtf8` serialize it as `xsl:output` says
(the `json` and `adaptive` methods the raw result), `TransformToTree`
builds a tree of it (adjacent atomic values separated by a space, or
by the `item-separator` when one is set), `TransformToRaw` gives its
items.
`TransformToRaw` works for every entry point and gives the raw principal
result (XSLT 3.0 section 2.3.6) as a `TLandrixXmlXPathResult`, which the
caller frees; the empty sequence is a result with `Count` 0.
`xsl:output` and `SetOutputProperty` (also `item-separator` and
`build-tree`) have no effect on it. The output properties of an
`xsl:result-document` that makes the principal result are not applied,
but still evaluated and checked (`XTDE0030`; `FODC0002` for a
`parameter-document` that cannot be read). `disable-output-escaping` in
the principal result is ignored; elsewhere (temporary trees, sequences,
the result of a template with an `as` attribute) it is treated as in
every run, see above. Other result documents are in
`ResultDocuments` as after every run.
The result, and every one made from it with `MapKey`, `MapValue` and
`ArrayMember`, keeps what the run made (constructed nodes, documents it
read) until the last of them is freed, in any order. The transformer, the
stylesheet and the resolver may be freed before, and a further run, also
one that fails, does not change it. Only the trees the caller gave (the
source document, those of parameters and arguments) are borrowed: they
must live and stay unchanged as long as the results of the run are used.
When the stylesheet has `xsl:strip-space`, the nodes of the source
document are those of the run's copy without this white space, so
`NodeTree` is not the caller's tree then. A function item is visible
(`Kind`, `TypeName`) but cannot be called. One thread at a time may use
a result and those made from it.
`SetInitialTemplateParameter`, `SetInitialTemplateParameterTree` and
`SetInitialTemplateParameterXPath` (name, value and `Tunnel`, default
false; `ClearInitialTemplateParameters`) give parameters to the initial
template, or to the template rules the initial mode starts (tunnel ones
reach the templates called from there): they are converted to the
declared type, one the template does not declare is ignored, and a
required parameter not supplied is `XTDE0700`, whatever the version of
the stylesheet (case `initial-template-required-param`).
`SetInitialMatchSelectionXPath` (`ClearInitialMatchSelection`) applies
the templates of the initial mode to the value of an XPath expression
(evaluated with the source's document node as the context item, without
one if there is no source; `doc()`, `unparsed-text()` and the like read
as in the stylesheet, a relative URI against that of its principal
module) instead of the source's document node: any
items, the empty sequence applies no template. With an initial function or a match selection
the source is only the global context item and may be nil. An initial
function together with an initial template, an initial mode or a match
selection, or an initial template with a match selection, raises
`xecInvalidArgument` when the run starts; values that belong to another
entry point (function arguments without an initial function, template
parameters with one) are ignored. The XPath forms use the Saxon profile
(with `Xslt40` that of XPath 4.0)
with the namespaces `xml`, `xs` and `fn`, as `SetParameterXPath`
(cases `initial-function*`, `initial-template-params`,
`initial-mode-params`, `initial-match-selection*`, `err-initial-*`).
The stylesheet may be an `xsl:package` (XSLT 3.0 section 3.5) instead
of an `xsl:stylesheet`. `package-version` must follow the grammar of section
3.5.1 (`XTSE0020`; on `xsl:stylesheet` the attribute is `XTSE0090`);
with `declared-modes="yes"` (the default of a package) every mode a
template rule, an `xsl:apply-templates` or a `default-mode` names must
be declared by an `xsl:mode` or accepted from a used package
(`XTSE3085`). In a package the templates,
functions, global variables, attribute sets and modes are private
unless their `visibility` or an `xsl:expose` makes them public or final
(the precedence of section 3.5.3.1; `XTSE3010`, `XTSE3020`,
`XTSE3022`, `XTSE3025`; a parameter is always public, in XSLT 4.0
private; `visibility` on
a template without a name is `XTSE0500`), and only a
public or final named template can be the `InitialTemplate`
(`XTDE0040`), only the unnamed mode, the default mode and a public or
final mode (with `declared-modes="no"` also a mode a template rule
names, unless its `xsl:mode` or an `xsl:expose` makes it private) the
`InitialMode` (`XTDE0045`). An `xsl:stylesheet` keeps the
rules above (every named template can be the `InitialTemplate`). An
abstract component is
`XTSE3080` in both (cases `package*`, `err-package-*`,
`err-expose-*`).
A stylesheet or package can use library packages with
`xsl:use-package` (section 3.5.2). They come from a
`TLandrixXmlXsltPackageLibrary`: `AddPackageFile`, `AddPackageStream`
(read from its position, not freed) or `AddPackageUtf8` (UTF-8 whatever
its XML declaration names) add a package (its document element
must be an `xsl:package`, `XTSE0150`, with a `name`, else
`xecInvalidArgument`, and a valid `package-version`, `XTSE0020`, `1`
when absent; a second package with the same name and an equal version
is `xecInvalidArgument`), `Count`, `Names` and `Versions` list them,
`Clear` removes them. The stylesheet's `Packages` property is set to
the library before loading (afterwards `xecInvalidOperation`); the
stylesheet does not own it and keeps nothing of it after loading, so
the library can be freed or reused then; without a library a valid
`xsl:use-package` declaration is `XTSE3000`.

```pascal
Lib := TLandrixXmlXsltPackageLibrary.Create;
try
  Lib.AddPackageFile('csv-parser.xsl');
  Lib.SetStaticParameter('http://example.com/csv-parser', '1.0', 'debug', 'no');
  Sheet.Packages := Lib;
  Sheet.LoadFromFile('main.xsl');
finally
  Lib.Free;
end;
```

Of the packages with the name `xsl:use-package` gives, the one with the
highest version in its `package-version` range is used (section 3.5.1:
`*` alone, or `V`, `V.*`, `V+`, `to V`, `V to W` (`V.*` also after
`to`) and lists of these separated by commas; `1` = `1.0` = `1.0.0`, `2.0-beta` before `2.0`; the default
`*`); none is `XTSE3000`, a range that is no range `XTSE0020`.
`xsl:use-package` may stand only in the principal module of a package
and the modules it includes (`XTSE3008`); a package that uses itself,
also through others, is `XTSE3005`. A used package is compiled as an
instance of its own (one instance per package, also when several
packages use it; an `xsl:use-package` with overrides, see below, gets an
instance of its own): its keys, decimal formats, output definitions,
character maps, `xsl:strip-space` (for the documents it reads with
`doc()`, `document()` and `xsl:source-document`), unnamed and default
mode and its global context item (ignored unless `use="required"`,
which is `XTTE0590`) stay local to it; its global variables and
parameters have no context item. Its public and final templates,
functions, variables and attribute sets become private
components of the using package, its private ones hidden (no
`xsl:accept` can change that) and its abstract ones hidden unless an
`xsl:accept` accepts them as abstract; its global parameters can be used and overridden there, but not in a
package that uses the using package in turn (in XSLT 4.0 only the package
itself uses them). `xsl:accept` (section 3.5.3.2) changes
this per component: `component` (`template`, `function`, `variable`,
`attribute-set`, `mode` or `*`), `names` (names, `prefix:*`, `*:local`,
`Q{uri}*`, `*`; a function as `name#arity`) and `visibility` (`public`,
`private`, `final`, `abstract` or `hidden`), the best match chosen as
for `xsl:expose` (a name before `prefix:*` and `*:local` before `*`, the
last one of each); a visibility the table of the section does not allow
is `XTSE3040` for a name and makes a wildcard not match, a name that
matches no component is `XTSE3030`, `component="*"` with a name
`XTSE3032`. A parameter of a used package is public and never matched.
Components accepted with a visibility other than hidden become
components of the using package with that visibility; a package that
uses it in turn accepts them by the same rules as the package's own
components (by default a public or final one becomes private, a private
or abstract one hidden), so a component accepted as private is hidden
in the package above (no `xsl:accept` can change that). An
initial template may be one accepted as public or final. Two components of the same kind and name (for a function also
the same arity) that are not hidden, at least one of them accepted from
a used package, are `XTSE3050`; an abstract component accepted into the top-level package is
`XTSE3080`. Invoking an abstract component of a used package (from that
package, or after accepting it as abstract) is the dynamic error
`XTDE3052`. A named mode is a component too (section 3.5.4; the
unnamed mode stays private to each package): a public or final mode of
a used package, accepted with a visibility other than hidden, is the
mode the using package applies with `xsl:apply-templates` under its
name, with the used package's template rules and `xsl:mode` properties
(the built-in rules of its `on-no-match`); with `declared-modes="yes"`
it counts as declared. It can be the `InitialMode` only when it is
accepted as public or final, is the top-level package's default mode,
or (with `declared-modes="no"` in the top-level package) a template
rule in its `xsl:override` names it (else `XTDE0045`). An `xsl:mode` or a
template rule outside `xsl:override` with the name of an accepted mode
is `XTSE3050`, and so are two used packages that both give a mode of
one name (see [XSLT: the specification, not Saxon](#xslt-the-specification-not-saxon)).
`xsl:override` (section 3.5.3.3) in an `xsl:use-package` replaces named
templates, functions, global variables and parameters and attribute
sets of the used package and adds template rules to its modes (a mode
itself cannot be replaced: `xsl:mode` in `xsl:override` is `XTSE0010`).
The component replaced may be one of the used package's own or one it
accepted from a package it uses. Every reference to it inside the used
package goes to the override, also from the package it was accepted
from, and to the override of the override when a package further up
replaces that in turn; an abstract component replaced is no longer
`XTDE3052`, and a required parameter replaced needs no value. The
overriding declaration is a component of the using package with the
visibility of its `visibility` attribute, private without one (a
parameter public); `xsl:expose` does not apply to it. The component it
replaces is not accepted by the using package; only the override is
its component, with the override's own visibility (a package that uses
it accepts the override by the rules above). Inside the override `xsl:original`
is the component it replaces: `xsl:call-template name="xsl:original"`,
`use-attribute-sets="xsl:original"`, a call `xsl:original(...)` or a
reference `xsl:original#N` (its `function-name()` is the name of the
function replaced), `$xsl:original`; for an abstract one it is
`XTSE3075`. `fn:function-lookup` inside the used package finds the
function replaced (not an abstract one), not the override, and
`xsl:original` is not found by it (sections 3.5.3.4 and 3.5.3.6; W3C
cases `function-lookup-005`, `-006`). In the using package the name is
the override's, also for `fn:function-lookup`. Errors:
`XTSE0010` (another element or text in `xsl:override`), `XTSE3051` (a
name an `xsl:accept` of the same `xsl:use-package` gives too),
`XTSE3055` (another declaration of the kind and name in the using
package, of any import precedence, another override too; two functions
of one name, arity and import precedence are `XTSE0770` first),
`XTSE3058` (no component of
the kind, name and arity in the used package, of its own or accepted
with a visibility other than hidden), `XTSE3060` (the component is
neither public nor abstract there), `XTSE3070` (not compatible: the
declared types, `new-each-time` of a function, the parameters and
`xsl:context-item` of a template, `streamable`; section 3.5.3.3) and
`XTDE0640` for attribute sets that use each other across packages
through an override (raised when the stylesheet is compiled).
A template rule in `xsl:override` (section 3.5.4) adds a rule to a mode
that is public in the used package, one of its own or one it accepted
as public (accepting it as final in the using package does not stop
that, W3C case `override-m-016`). The rules of the using package are
tried before every rule of the used package, whatever their import
precedence and priority; among themselves by priority, then the last
one; through several packages the outermost package's rules come first.
`xsl:next-match` in such a rule goes on to the next rule of the using
package, then to the used package's rules and the built-in rule of the
mode; the rule's other references (named templates, functions,
`xsl:apply-templates` without a mode, which applies the using package's
unnamed or default mode) are those of the using package. A template
with a `match` and a `name` in `xsl:override` replaces the named
template and adds the rule. An `xsl:use-package` with template rules
gets instances of its own of the package and of the packages the rules
reach through it, so another use of the same package does not see the
rules. Errors: `XTSE3440` (`mode="#all"`, `#unnamed`, or no mode or
`#default` while the default mode is the unnamed mode), `XTSE3460`
(`xsl:apply-imports` in such a rule), `XTSE3058` (the used package has
no mode of that name, of its own or accepted), `XTSE3060` (the mode is
final or private there).
Not supported with packages: a choice among the matching
versions of a package other than the highest, and compiled (exported)
packages; a package is always read from its XML.
Static parameters of a library package are set on the
library, per name and exact version (`SetStaticParameter`,
`SetStaticParameterXPath`, `ClearStaticParameters`; another version is
`xecInvalidArgument`); the stylesheet's own static parameters do not
reach its packages. Their other parameters are set as usual with the
transformer's `SetParameter` by name (every package with a parameter of
that name gets the value); `ParameterNames` lists each name once
(`ParameterRequired` if one of them is).
Function items (inline functions and closures, function references,
dynamic calls, partial application, the arrow operator and the
higher-order functions; see the XPath section below) work in every XPath
expression of a stylesheet, also with `version="2.0"`: in variables and
parameters with function types in `as` (also of `xsl:function`,
templates, tunnel parameters and `xsl:iterate`), and as functions called
in keys, sort and grouping keys and `xsl:number value`. A closure keeps
the values it uses, also those of a template's local variables after the
template returned and those of global variables in every run. A function
item is never part of a result tree: in element content and in a temporary
tree it raises `XTDE0450`, at the top of the principal result (not with `TransformToRaw`) or of an
`xsl:result-document` `SENR0001` (`XTDE0450` with an `item-separator`;
neither if the output method is `json` or
`adaptive`, which serialize the raw result, see above), and where it is atomized
(`xsl:value-of`, attribute value templates, `xsl:attribute`,
`xsl:comment`, `xsl:processing-instruction`, sort and grouping keys,
`xsl:key use`, `xsl:number value`) `FOTY0013`, as in Saxon (cases
`tests/data/xslt/function-item-*`). At the top of an `xsl:message`
its text is the function's name and arity (`fn:abs#1` for a built-in,
`f:x#1` for a stylesheet function, `function#2` for an inline function),
after an atomic value or another function item with a space; in an element
inside the message it is `XTDE0450`. Function items leave
a run only in the result of `TransformToRaw`, where they can be seen but
not called. A parameter set with
`SetParameterXPath` may be one (evaluated anew in each run). A global
variable is not in scope in its own declaration (`XPST0008`, as the W3C
XSLT test suite expects).
Maps and arrays (see the XPath section below) work in the same places,
with the map and array functions, the JSON functions, `serialize` with an
options map and `random-number-generator`, also in `use-when`: the types
`map(*)`, `map(K, V)`, `array(*)` and `array(T)` in `as` (a value of
another type is the type error of the declaration, nothing inside is
converted; a map or array coerced to a function type is called as that
function), in global and local variables, template, tunnel and
stylesheet parameters (`SetParameterXPath`) and `xsl:iterate`. An array
in a result tree or where it is atomized is its members, flattened (in
an attribute value template, `xsl:value-of`, a sort or grouping key, a
key, `xsl:number value`); a map is treated as a function item
(`XTDE0450`, `SENR0001`, `FOTY0013` as above, `FOTY0014` for `string()`),
as in Saxon (cases `tests/data/xslt/map-*`, `array-*`, `json-*` and
`err-map-*`). At the top of an `xsl:message` a map is written as
`map(*)` and an array as its members. `use-when` reads no documents or
text resources (implementation-defined): `doc-available()` is false
there and `doc()`, `json-doc()` and `unparsed-text()` fail
(`FODC0002` for documents, `FOUT1170` for text resources).
A version above 3.0 (with `Xslt40` above 4.0) means forwards compatible
processing as in Saxon (an
unknown declaration is ignored with its attributes, also a nested
`xsl:stylesheet` or `xsl:transform`, an unknown instruction runs its
`xsl:fallback` and is `XTSE0010` without one, unknown attributes of XSLT
elements are ignored); one that is no decimal is `XTSE0110`.
A version below 2.0, such as an XSLT 1.0 stylesheet, means backwards
compatible processing for the elements it applies to, as in Saxon: their
XPath expressions run in XPath 1.0 compatibility mode (see
`XPath10Compatible` below), `xsl:value-of` without `separator`, attribute
value templates and sort keys take the first item, `xsl:number` takes
the first item and writes `NaN` for a value that is no positive number,
`key()` also compares the values as strings, a parameter the called
template does not declare is ignored (no `XTSE0680`), and the functions
of XSLT and stylesheet functions convert their arguments as XPath 1.0
does. `system-property('xsl:supports-backwards-compatibility')` is
`yes`. It is not an XSLT 1.0 processor: a double of a million or
more is written as `1.0E6` without `format-number()` (Saxon does the
same, an XSLT 1.0 processor writes `1000000`), of the EXSLT and MSXML
extension functions there is only `node-set()` (`exsl:node-set()` in
`http://exslt.org/common` and `msxsl:node-set()` in
`urn:schemas-microsoft-com:xslt`: the argument itself, as a temporary
tree is a document already), and errors an
XSLT 1.0 processor may recover from are reported as Saxon reports them.
A call of an unknown function in such an expression is an error only
when it is evaluated (`XTDE1425`; elsewhere the static error
`XPST0017`), so a stylesheet may test `function-available()` first.
The default output method for an XHTML `html` element is `xml` when the
principal stylesheet module has a version below 2.0 (not for the result
of an `xsl:result-document`).
The cases in
`tests/data/xslt` give the output Saxon gives, byte for byte (but those
with a `.ours` file, see the list of Saxon differences below). Errors
raise `ELandrixXmlXsltError` with the code in `XPathCode` (the local name
of a W3C code; the EQName of a code the stylesheet gives itself in
another namespace or in none, as for XPath above), the stylesheet module
and the line of the instruction. An output setting the serializer does
not support (XML version 1.1, for example) is raised as a plain
`ELandrixXmlError` with `xecUnsupported`, the base class, without an
`XPathCode`: catch the base class around a transformation. An error the serializer reports while it
writes a result (an `SE` code) has no module and line (with the tree
methods it is an `ELandrixXmlXPathError`, the parent class), and so has
an error met while the items of the implicit principal result (the one
no `xsl:result-document` makes) are joined by `item-separator`
(`SENR0001`, `XTDE0450`; in an `xsl:result-document` it has the line of
that instruction), except one
an `xsl:result-document` of the `json` or `adaptive` method meets while
it turns its items into text (then the line of that instruction; a
character the encoding lacks in a string of the `adaptive` method is
found only when that text is written).

Recursion is limited three ways: `MaxDepth` (nested stylesheet and
XPath user functions, default 500), `MaxTemplateDepth` (templates and
functions together, default 1000) and `MaxStackBytes`, the stack a run
may use from its start (also on `TLandrixXmlXPathEvaluator` for user
functions). A built-in function that calls a function item (`for-each`,
`sort`, `apply`), a partial application and a function coerced to another
type are no level of `MaxDepth`; at most twice as many calls of such items may be
nested. Beyond a limit the run stops with `FOER0000` and the `Code`
`xecLimit` instead of overflowing the stack. The default of `MaxStackBytes`
(`LandrixXmlDefaultMaxStackBytes`) is on Windows 3/4 of the program's
stack size (the `SizeOfStackReserve` of its PE header, 1 MB unless set
with `{$MAXSTACKSIZE}` or a linker option) and 0 (no budget) elsewhere,
where the 8 MB main stack holds the depth limits. A level takes about
0.5 KB (template) and 1.5 KB (function) with Delphi Win32 and 1 to 1.4
KB (template; more with a literal result element in it) and 3.2 KB with
Delphi Win64, so 1 MB allows some 550 to 850 nested templates or 240
nested functions there (a recursion through `for-each` or a fold takes
1.8 KB and 4 KB, through `sort` with a key function 3 KB and 6.7 KB); for deeper recursion give the program a larger
stack. Set
`MaxStackBytes` for a thread with a stack of its own size. Stripping
white space from a source and copying a tree go down the tree within
`MaxStackBytes` too (without a budget at most 10,000 levels), and the
serializer within `LandrixXmlDefaultMaxStackBytes` (4 MB where that is
0): a tree built through the API has no depth limit of its own.

### Files a stylesheet reads

Without a resolver of its own (`TLandrixXmlXsltResolver`), a stylesheet
reads any `file:` URI it names, with `xsl:include`, `xsl:import`,
`doc()`, `document()`, `unparsed-text()` and `json-doc()` (and the other
text functions), `xsl:source-document`, `for-each-source` of
`xsl:merge-source` and `parameter-document`, as
XSLT processors do. For
a stylesheet you do not trust, pass a resolver that only returns what it
may read, both to `LoadFromFile`/`LoadFromStream`/`LoadFromUtf8`
(`xsl:include`, `xsl:import`, `parameter-document` of `xsl:output`) and
to `TLandrixXmlXsltTransformer.Resolver` (`doc()`, `document()`,
`unparsed-text()`, `json-doc()`, `xsl:source-document`,
`for-each-source` of `xsl:merge-source`,
`parameter-document` of `xsl:result-document`, read each time the
instruction runs, outside the document cache). A `file:`
URI with a host other than `localhost` (`file://server/share/x.xsl`) is
not read: it would be a network path. On Windows the same holds when
the host stands in the path (`file:////server/share/x.xsl`, also with
the slashes or backslashes percent-encoded): only a path that begins
with a drive letter (`file:///D:/x.xsl`) is read. For stylesheets on a
network share, let your resolver map such URIs.

`xsl:result-document` never writes anything itself. With an `href`, its
result is collected by the transformer: after a run without error,
`ResultDocumentCount` and `ResultDocuments[I]`
(`TLandrixXmlXsltResultDocument`: `Uri`, `Tree`, `Serialize`,
`SerializeToUtf8`, `SaveToFile`, `OutputProperty`) or
`FindResultDocument(Uri)` give the results; the caller decides where
they go. `href` is resolved against `BaseOutputUri` (an absolute URI;
with none, a relative `href` is `FOER0000`). Without `href`, or with one
that resolves to `BaseOutputUri`, it makes the principal result, which
`Transform`, `TransformToUtf8` and `TransformToTree` return with its own
output properties (`SetOutputProperty` applies to the principal result
only). A document read with `doc()`, `document()`, `xsl:source-document`
or `xsl:merge` and written by `xsl:result-document` under the same
absolute URI in one run is `XTDE1500`, in either order; after it is
written, `doc-available()` is false for it. Text resources
(`unparsed-text()`, `json-doc()`), parameter documents, the source
document and the stylesheet modules are not checked.
`xsl:result-document` inside variables, parameters (also
`xsl:with-param`), functions, keys, sort keys, merge keys and accumulator
rules (the temporary output state of XSLT 3.0 section 25.2) is
`XTDE1480`; inside attributes, comments, processing instructions,
`xsl:value-of` and messages it works, as in Saxon (cases
`result-document-nested`, `err-result-document-*`).

### XSLT 4.0 (experimental)

With `TLandrixXmlXsltStylesheet.Xslt40 := True`, set before loading, a
stylesheet and its library packages run by the rules of XSLT 4.0 (the
[draft](https://qt4cg.org/2026-12-16/xslt-40/) of 16 December 2026) as far
as they are done, with [XPath 4.0](#xpath-40-experimental) in every
expression. The property alone decides: a stylesheet with `version="4.0"`
runs without it in forwards compatible mode, as before, and one with
`version="3.0"` runs with it by the rules of 4.0. What is there may
still change with the draft, so do not use it for production.

```pascal
Sheet := TLandrixXmlXsltStylesheet.Create;
Sheet.Xslt40 := True;
Sheet.LoadFromFile('invoice.xsl');
```

What is there so far: XPath 4.0 with its collation
`unicode-case-insensitive`, `version="4.0"` without forwards
compatible processing, and "4.0" as the system properties
`xsl:version` and `xsl:xpath-version`. Then the changed rules for
templates:

- A template rule with a union pattern is one rule: its default priority
  is the lowest of the branches, and `xsl:next-match` does not run it
  twice for a node two branches match. The default priority of
  `element(p:*)` is -0.25, of `element(a|b)` the lowest of the names, of
  `.[...]` 0.5 (in 3.0 it is 1).
- An enclosing mode: `xsl:mode` with the `xsl:template` rules of the mode
  as children (section 6.8.5, with the errors XTSE4005 to XTSE4025); a
  rule with `mode="#all"` does not apply to it.
- `xsl:next-match` and `xsl:apply-imports` pass the parameters of the
  current template rule on, unless their version is below 4.0.

And the functions:

- An `xsl:param` of `xsl:function` with `required="no"` is optional; its
  default (`select`, content, else the empty sequence) is evaluated with
  the focus of the caller. The function has every number of arguments that
  leaves out optional parameters at the end, also as `f:x#1` and for
  `function-lookup`. Two functions of one name must not overlap in that
  (XTSE0770), and one with a higher import precedence replaces another
  one as a whole (XTSE0769).
- Keyword arguments (`f:x(1, c := 3)`) for the functions of the
  stylesheet and for those of XSLT.
- A private function needs no namespace: `<xsl:function name="round">` is
  called as `round(...)`, before the function of XPath with that name.
- A function item of `current`, `current-group`, `current-grouping-key`,
  `current-merge-group`, `current-merge-key`, `regex-group` or
  `current-output-uri` (`current-group#0`) keeps the value of the place
  where it was made. In the body of an inline function there is still none.
- `key()` and `xsl:for-each-group` compare numbers by their exact value
  (`0.1` and `xs:double('0.1')` are two keys), and an `xs:hexBinary` is
  equal to the `xs:base64Binary` of the same bytes. For `key()` NaN is equal
  to NaN, a date or time with a time zone to none without one, and an
  untyped value is a string, not cast to the type of the keys as in 3.0.
- `format-number()` takes a map of options, and an `xs:QName` names a key
  (also in a pattern), an accumulator, a system property, the option
  `format-name` or whatever `function-available()` and the like ask for.

- `apply-templates()`, the function for `xsl:apply-templates`, with the
  options `params`, `tunnel-params` and `mode`; `map-for-key()`;
  `character-map()`.
- `regex-groups()`, and `regex-group()` with the name of a group
  (`(?<year>[0-9]+)`); `xsl:analyze-string` takes the regular expressions
  of XPath 4.0, or a compiled one from `regex()` in `compiled-regex`.
- `xsl:sort` and `xsl:merge-key` take keys of several values, compared
  item by item, and values of every type as `fn:compare` does (an
  `xs:duration` too); `current-merge-key-array()` gives an array with a
  member for each `xsl:merge-key`.

An element calls a named template with its name (section 10.1.3) if
`[xsl:]extension-element-prefixes` names its namespace: `<log:message
text="..."/>`. Its attributes are the parameters; one whose type is one
atomic item is an attribute value template, every other one an XPath
expression. It has no content but `xsl:fallback`.

New instructions and attributes:

- `xsl:switch`; `xsl:select` with an XPath expression as its text;
  `xsl:note`, which is ignored wherever it stands.
- `then` and `else` of `xsl:if`; `select` of `xsl:when`, `xsl:otherwise`,
  `xsl:matching-substring`, `xsl:non-matching-substring` and
  `xsl:result-document`.
- `as` of `xsl:sequence`; `separator` of `xsl:for-each` and
  `xsl:apply-templates`.
- `xsl:text` takes `select`, `separator` and instructions as `xsl:value-of`
  does, and both take `cdata`: `yes` writes the text as a CDATA section
  with the methods `xml` and `xhtml` if it goes straight into the result (it
  is ignored in a variable, an attribute, the result of a function or of a
  template with `as`, and with `item-separator`).
- A variable or parameter without `as` whose content has an `xsl:select`,
  `xsl:map`, `xsl:map-entry`, `xsl:array` or `xsl:array-member` child has
  the value of the content, not a document node.
- `capture="yes"` of `xsl:accumulator-rule` with `phase="end"`: `.` is a
  copy of the node with what is below it, so the value may keep it.
- `ordinal` of `xsl:number` with `no`, `false` or `0` gives cardinal
  numbers (in XSLT 3.0 every value but the empty string gives ordinal
  ones, as Saxon has it).
- `system-properties()` has the properties of XSLT too.
- Not there yet: the attributes `dtd-validation`, `retain-location`,
  `strip-space`, `trust-external`, `use-xsi-schema-location`, `xinclude`
  and `stable` of `xsl:source-document` and `xsl:merge-source` (XTSE0090).
- The methods `html` and `xhtml` indent an element whose name HTML does not
  have (a custom element) as they do `span`, and a character of `script`
  or `style` in HTML that the encoding does not have is `SERE0008` (a
  character reference in the other profiles, as in Saxon).
- A module that `xsl:include` names more than once in a stylesheet level
  (also in a circle) counts once.
- `context-item` of `xsl:evaluate` may give any sequence, and `xsl:number`
  numbers JNodes.
- `split-when` and `merge-when` of `xsl:for-each-group`.
- `as` of `xsl:mode`: the type of what the rules of the mode return, also of
  the built-in ones (XTTE0505), and the `as` of a rule must be a subtype of
  it (XTSE4040). `copy-namespaces` of `xsl:mode` for `on-no-match`
  `shallow-copy` and `deep-copy`.
- `fixed-namespaces` of the outermost element: the prefixes of all
  expressions, patterns, names and types of the module, whatever its
  elements declare. A URI in it is read through the resolver, as
  `xsl:include` is. `main-module` is accepted and has no effect.
- `$err:stack-trace` (always the empty sequence) and `$err:map` in
  `xsl:catch`.
- `xsl:decimal-format`: a character with what the result has instead of it
  (`decimal-separator=".:,"`), a minus sign of several characters, another
  `zero-digit` than `0` (`٠`: the digits of that family in the picture and
  in the result).
- A simplified stylesheet needs no `xsl:version` (4.0 is assumed), so a
  document with any literal result element as its outermost element is one;
  that element may also be an instruction of XSLT.
- `xsl:package-location` in `xsl:use-package`: where the package is, read
  through the resolver. The locations are tried in order, then the package
  library, then the locations with `is-priority="no"`. An archive
  (`path-in-archive`) is not read, so the next location counts; another
  `format` than `xslt` is XTSE3002, a package with another name or version
  XTSE3003.
- `xsl:with-param` in `xsl:use-package`: a value for a parameter of the
  used package, instead of its default and, as the parameter is set then,
  of one set with `SetParameter`. It is evaluated as a global variable of
  the using package, for a static parameter as a static expression
  (XTSE3012; XTSE3013 if the package library has a value for that). A
  package used with such values is not shared with its other uses. The
  parameters of a package are private: no other package refers to them or
  overrides them.
- A global variable that is not static is in scope in its own declaration, so
  its value can be a recursive function: `<xsl:variable name="f"
  select="fn($n) { if ($n = 0) then 1 else $n * $f($n - 1) }"/>`. Any other
  use of its own value is XTDE0640; so are two variables whose functions call
  each other.
- `Q{uri}p:local` where a name may be an EQName; the prefix has no meaning.

Named types (section 5.4), for every `as` attribute and every expression of
the package but the static ones (`use-when`, static variables):

- `xsl:item-type` gives an item type a name.
- `xsl:record-type` declares a labeled record type: its fields
  (`xsl:field`) with a type, an initial value and `fixed`, a type it
  `extends`, and `where`, a condition every record meets (XPDY0157; an
  error in it keeps its code). A map becomes such a record by its
  constructor function (the name of the type, unless `constructor="no"`),
  by `cast as`, `coerce as`, `but with`, or as the value of a declaration.
- `visibility="public"` offers a type, and the constructor with it, to a
  package that uses this one; `xsl:expose` and `xsl:accept` know the
  components `item-type` and `record-type`. The names clash as those of
  components do (XTSE3050).
- `type-available()` does not know these names: the draft asks for schema
  types there.
- `xsl:record` makes a record of the type `name` from the maps of `select`
  or its content, as `xsl:map` merges them.

Maps and arrays (sections 21 and 22):

- `select` and `duplicates` of `xsl:map`; `duplicates` is a value for the
  option of `map:merge` or a function of two values. Without it a key in
  two of the maps is XTDE3365. A `select` besides content is XTSE3185, for
  `xsl:map-entry` too, and its key is a string if it is untyped.
- `xsl:array` with a member for each item of `select` or of its content, or
  with `for-each` for each item of that. `xsl:array-member` gives a member
  of any number of items: a JNode without key and parent. In `xsl:array`
  every JNode is the member that is its value, so `<xsl:array
  select="$a/*[. gt 0]"/>` filters an array; in `xsl:map` it counts as its
  value, any number of maps.
- `xsl:copy` of a JNode makes a new one with the same key. For an array the
  content gives the members, for a map the entries: maps, and JNodes that
  stand for an entry (children of a map or copies of them); of two entries
  with the same key the last one counts. For a sequence of several items
  each one is copied as `xsl:copy` does it, so an item that is no node stays
  as it is (an example in the draft has another result). Any other value is
  kept and the content ignored.
- `xsl:apply-templates` without `select` goes to the children of a JNode, of
  a map or of an array.
- The built-in template rules know JNodes: `on-no-match="shallow-copy"`
  copies the tree of `jtree($json)` but for what a template changes.
  `text-only-copy` goes to the children and writes nothing itself, not even
  a string or number in them.

Patterns for items that are no nodes (section 6.3), wherever a pattern
stands:

| Pattern | Matches |
|---|---|
| `atomic(xs:date \| xs:dateTime)` | an atomic value of one of the types |
| `record(my:point)` | a record of the labeled type or one that extends it |
| `{'x', 'y': atomic(xs:integer)+, *}` | a map with these keys; without `*` with no others |
| `array(atomic(xs:string)*)` | an array whose members all match |
| `jnode('price', atomic(xs:double))` | a JNode with this key (`*`: any) and value |

Predicates may follow. The patterns nest, a pattern for nodes such as
`book/@id` may stand in them, `?`, `*` and `+` say how many items a value
has (without one: exactly one, so any array is `array(.*)`), and
`empty-sequence()` matches no item. Such a pattern stands alone, not in a
union with `|` and not in parentheses (XTSE0340), and so does `.`, which is
no longer accepted as a step either. The default priorities are those of
section 6.4.

```xml
<xsl:mode on-no-match="shallow-copy"/>
<xsl:template match="jnode('note', .*)"/>
<xsl:template match="/">
  <xsl:sequence select="serialize(jvalue(apply-templates(jtree(parse-json($json)))),
    { 'method': 'json' })"/>
</xsl:template>
```

Documents and resources (section 20 and the functions of XPath 4.0):

- The functions that read something (`doc`, `document`, `json-doc`,
  `csv-doc`, `unparsed-text`, `unparsed-binary` and their `-available`)
  read it through the resolver of the transformation and nothing else.
- `doc()` and `document()` take the map of options of XPath 4.0, such as
  `strip-space` and `stable`. No option makes them read an external DTD or
  entity: a document with an external DTD is read without it, whatever
  `trust-external` says (the draft: FODC0016 unless that is true).
  Validation is not there.
- The options of `unparsed-text()` and its like.
- `xsl:evaluate` has the attribute `trusted`. Unless it is `yes`, the
  expression reads no resource: `doc()` is FODC0016, the functions for text
  and binary files are FOUT1170, and the `-available` functions false
  (`document()` is only found by `function-lookup`, as in XSLT 3.0, and
  then FODC0016). That holds also for a function item the expression makes,
  not for a function of the stylesheet it calls. `AllowEvaluate` stays off
  by default.

Output (section 26, Serialization 4.0), for `xsl:output`,
`xsl:result-document`, `SetOutputProperty` and parameter documents:

- The method `csv` with `csv-header`, `csv-separator` and
  `csv-quote-character`; `canonical` (Canonical XML, always in UTF-8, and
  canonical JSON), `escape-solidus`, `json-lines`, `indent-unit`,
  `indent-attributes` and `line-ending` (`\r\n` for CR LF). A string
  that is not allowed (`indent-unit`, `line-ending`, the CSV characters) is
  SEPM0016; a value that is no Boolean is an error like that of any other
  attribute of `xsl:output`.
- Without `method`, a result that starts with a map or an array is written
  as JSON. `TransformToTree` builds a tree as before.
- `xhtml` is XHTML5 unless `html-version` says otherwise, HTML5 has a `meta`
  element with `charset`, and indented XML keeps the attributes of an
  element on one line. The other rules are those of `fn:serialize` in
  XPath 4.0 too: HTML5 writes a processing instruction as a comment, the
  adaptive method a map without `map` before the brace.

The shadow attributes that name a library package (`_name`, `_package-version`) are
evaluated by the rules of 3.0 when it is added to
`TLandrixXmlXsltPackageLibrary`.

### XSLT: the specification, not Saxon

Where Saxon departs from XSLT 3.0, the XSLT units follow Saxon, except
in the cases below, which follow the specification (the entries from
`partial-application-focus` on are cases of the XPath evaluator, also
outside XSLT). The code of each
case carries the comment `Saxon difference: name` with the name given
at the end of the entry; `tools/check-forbidden.py` fails on an entry
without such a comment and on a comment without an entry.


- `xsl:analyze-string` has no current template rule, so `xsl:next-match`
  and `xsl:apply-imports` in it are `XTDE0560`; Saxon keeps the rule of
  the template around it (case `tests/data/xslt/saxon-analyze-string-rule`)
  (mark `analyze-string-rule`).
- `xsl:next-match` in the body of `xsl:key` is `XTDE0560`; Saxon runs it
  (case `tests/data/xslt/saxon-key-rule`) (mark `key-rule`).
- `key()` compares integers and decimals exactly, as `eq` does (XSLT 3.0
  section 20.2), also those with more digits than an `xs:double` keeps;
  an `xs:double` finds every number that gives it (in a composite key
  an integer or decimal of more than 15 digits is found by an integer or
  decimal only). With such numbers
  (an SSCC of 18 digits as `xs:integer`) Saxon can return the node of
  another number (case `tests/data/xslt/key-long-number`, our result in
  its `.ours` file) (mark `key-long-number`).
- The grouping separators of a fraction in a `format-number()` picture
  stand at their distance from the decimal separator (F&O 3.1 section
  4.7), and those of a mantissa at theirs too: `#,##0.000,0` writes
  1234.5678 as `1,234.567,8`. Saxon moves them by the separators of the
  integer part (`1,234.56,78`) (case
  `tests/data/xslt/fraction-grouping`, our result in its `.ours` file)
  (mark `fraction-grouping`).
- `current()` in a pattern such as `.[current() instance of node()]` is
  the item the pattern is matched against (XSLT 3.0 section 20.4.1);
  with Saxon such a pattern matches nothing (case
  `tests/data/xslt/dot-pattern-current`, our result in its `.ours`
  file) (mark `dot-pattern-current`).
- `copy-of()` and `snapshot()` are no functions of a static expression
  (XSLT 3.0 section 9.7), so `function-available()` is false for them in
  `use-when` and `static="yes"`; Saxon says true (case
  `tests/data/xslt/static-copy-of`, our result in its `.ours` file) (mark
  `static-copy-of`).
- The computed name of `xsl:element` and `xsl:attribute` may have white
  space around it (`name="{' e '}"`, XSLT 2.0 erratum E2); Saxon reports
  `XTDE0820` or `XTDE0850` (cases `tests/data/xslt/saxon-computed-name-trim`
  and `saxon-computed-attribute-trim`) (mark `computed-name-trim`).
- `document()` with a second argument whose node has no base URI reads
  an absolute URI (and gives the empty sequence for the empty
  sequence); Saxon reports `XTDE1162` for both (cases
  `tests/data/xslt/saxon-document-base` and `saxon-document-base-absolute`)
  (mark `document-base`).
- An invalid value of a `cdata-section-elements` or other serialization
  attribute of `xsl:result-document` that is computed by an expression
  with a constant value (`"{'1bad'}"`) is `XTDE0030` when the
  instruction runs; Saxon reports `XTSE0020` when compiling (a literal
  value is `XTSE0020` here too; case `tests/data/xslt/saxon-constant-avt`)
  (mark `constant-avt`).
- Two `xsl:namespace-alias` of one import precedence for one namespace
  with different results are no error when an alias of a higher
  precedence replaces them; Saxon reports `XTSE0810` unless the higher
  alias has the result of the first of them (cases
  `tests/data/xslt/saxon-alias-precedence` and `namespace-alias-override`)
  (mark `alias-precedence`).
- The document element of a simplified stylesheet module that is
  another XSLT element or an extension instruction is `XTSE0150`, where
  Saxon reports `XPST0010`; `xsl:use-when` on it is `XTSE0150` whatever
  its value, where Saxon accepts `true()` and reports `XPST0010` for
  `false()` (cases `tests/data/xslt/saxon-simplified-root`, `-extension`,
  `-use-when` and `-use-when-false`) (mark `simplified-root`).
- Two zero-length strings before `xsl:on-empty` (`<xsl:sequence
  select="$p, $p"/>` with `$p` the string `''`) are vacuous items, so
  only the content of `xsl:on-empty` is written (XSLT 3.0 section 8.4.2;
  the space between the strings is added only where a tree is built);
  Saxon writes that space and then the content of `xsl:on-empty` (case
  `tests/data/xslt/on-empty-separator`, our result in its `.ours` file)
  (mark `on-empty-separator`).
- In a typed variable or function result (`as="item()*"`), the value of
  `xsl:on-empty` replaces the vacuous items before it (a zero-length text
  node, a document node without children), as in any other sequence
  constructor; Saxon keeps those items and adds the value after them
  (case `tests/data/xslt/on-empty-typed-result`, our result in its
  `.ours` file) (mark `on-empty-typed-result`).
- In `xsl:where-populated`, an element whose content is a zero-length
  string (`<xsl:sequence select="''"/>`) has no child and is dropped
  (XSLT 3.0 section 8.4.1: an element without children is deemed empty);
  Saxon keeps it (case `tests/data/xslt/where-populated-atomic`, our
  result in its `.ours` file) (mark `where-populated-atomic`).
- In `xsl:where-populated`, an element whose content is an array without
  a member that makes a child (`[]`, `[()]`, `['']`) has no child and is
  dropped, also with an attribute; Saxon keeps it (case
  `tests/data/xslt/where-populated-array`, our result in its `.ours`
  file) (mark `where-populated-array`).
- In `xsl:where-populated`, an element whose only child is an empty
  comment or processing instruction has a child and is kept (only an
  element or document node without children is deemed empty, the rule
  is not applied to its children); Saxon drops it (case
  `tests/data/xslt/where-populated-empty-node`, our result in its `.ours`
  file) (mark `where-populated-empty-node`).
- White space text in `xsl:fork` is removed also under
  `xml:space="preserve"` (XSLT 3.0 section 4.3 lists `xsl:fork` among
  the elements whose white space text children are always removed);
  Saxon reports `XTSE0010` (case `tests/data/xslt/fork-whitespace`, our
  result in its `.ours` file) (mark `fork-whitespace`).
- Under `xml:space="preserve"`, white space text in `xsl:mode` and after
  an `xsl:catch` is removed all the same (XSLT 3.0 section 4.3); Saxon
  reports `XTSE0260` and `XTSE0010` (cases
  `tests/data/xslt/err-mode-preserve` and `preserve-stripping-catch`, our
  results in their `.ours` files) (mark `preserve-stripping`).
- `snapshot()` of a node under a relative `xml:base` gives copies with
  the base URIs of the originals (XSLT 3.0 section 18.4); Saxon applies
  the relative `xml:base` twice (case
  `tests/data/xslt/snapshot-relative-base`, our result in its `.ours`
  file) (mark `snapshot-relative-base`).
- `exsl:node-set()` with several nodes gives all of them (EXSLT: the
  argument of a node-set is returned); Saxon takes the first one in an
  XSLT 1.0 stylesheet (case `tests/data/xslt/exsl-node-set-several`, our
  result in its `.ours` file) (mark `exsl-node-set-several`).
- Two used packages that both give a mode of one name (accepted with a
  visibility other than hidden) are `XTSE3050` (XSLT 3.0 section 3.5.4,
  as for the other kinds of components); Saxon applies the mode of the
  first `xsl:use-package` (case `tests/data/xslt/package-mode-clash`,
  our result in its `.ours` file) (mark `package-mode-clash`).
- An `xsl:override` replaces the component the used package has or
  passes on, not another one of the same kind and name in a package
  that one uses and accepts as hidden (XSLT 3.0 section 3.5.3.5); Saxon
  replaces a public template there too (case
  `tests/data/xslt/package-override-hidden`, our result in its `.ours`
  file) (mark `override-hidden-component`).
- The `cdata-section-elements` of a `parameter-document` of
  `xsl:output` are merged with those of the declaration (XSLT 3.0
  section 26.1, as `suppress-indentation`); Saxon takes only the
  document's
  (case `tests/data/xslt/parameter-document-cdata-merge`, our result in
  its `.ours` file) (mark `parameter-document-cdata-merge`).
- An attribute of `xsl:result-document` takes precedence over its
  output definition, also over the parameters of that definition's
  `parameter-document` (XSLT 3.0 section 25.1); Saxon lets the document
  win (case `tests/data/xslt/parameter-document-precedence`, our result
  in its `.ours` file) (mark `parameter-document-precedence`).
- The name of a weekday with a maximum width of 2 and a smaller minimum
  (`[FNn,*-2]`, `[FN,1-2]`) is the two-letter form for every day (`Mo`,
  `We`, `Fr`), the longest that fits the width; Saxon writes one letter
  for Monday, Wednesday and Friday and two for the other days (case
  `tests/data/xslt/format-dayname-width`, our result in its `.ours`
  file) (mark `dayname-max-width`).
- `xsl:sort` and `xsl:merge-key` with `case-order` and neither a
  collation nor `lang` compare the strings in lower case by code point and look at the case
  only where nothing else differs (XSLT 3.0 section 13.1.3 leaves the
  order without a collation to the implementation; with `lang` they sort
  as Saxon does); Saxon then sorts
  like a language collation, so a letter with a diacritic stands next to
  its base letter (`Ärger` before `Ober`; here after `Zebra`) and some
  punctuation changes places. A merge input sorted that way is not
  sorted here (case `tests/data/xslt/sort-case-order-letters`, our
  result in its `.ours` file) (mark `case-order-codepoints`).
- White space around a computed `lang` of `xsl:sort` and
  `xsl:merge-key` does not count, as around a literal one; Saxon takes it
  for a part of the language, which then is an unknown one with the root
  order (case `tests/data/xslt/sort-lang-space`, our result in its
  `.ours` file) (mark `sort-lang-space`).
- With `lang` the order is that of the collation keys of `java.text`.
  Saxon sorts with the `compare()` of the collators, which contradicts
  these keys where a character without any weight stands next to an
  accent, a space or a hyphen. In text that needs a control character or
  a zero-width one, or in Croatian a letter with a caron that is no
  Croatian one before a hyphen or a space (case
  `tests/data/xslt/sort-lang-weightless`, our result in its `.ours`
  file) (mark `sort-lang-weightless`).
- The `xsl:override` of a global variable replaces the variable also in
  the references of the used package itself (XSLT 3.0 section 3.5.3.5);
  Saxon keeps the value of the package there when the variable is
  public only through `xsl:expose` and its value is a constant (case
  `tests/data/xslt/package-override-exposed`, our result in its `.ours`
  file) (mark `override-exposed-variable`).
- A recursive function of a used package that is overridden calls the
  overriding function also from its own body (XSLT 3.0 section 3.5.3.5,
  as for every reference to an overridden component); in Saxon the
  original goes on calling itself (case
  `tests/data/xslt/package-override-recursive`, our result in its `.ours`
  file) (mark `override-recursive-function`).
- With the `html` method `cdata-section-elements` does not apply to
  elements of the XHTML namespace in HTML5: they are HTML elements there,
  and a browser drops a CDATA section in them. Saxon writes one (case
  `tests/data/xslt/html-cdata-xhtml`, our result in its `.ours` file)
  (mark `html-cdata-xhtml`).
- HTML 4 output has the elements without an end tag of HTML 4 whatever
  was written before; Saxon takes those of HTML5 (`<wbr>`, `<source>`,
  `<track>`, `<keygen>`) for HTML 4 as soon as it has written HTML5 in the
  same process (case `tests/data/xslt/html4-after-html5`, our result in
  its `.ours` file) (mark `html4-after-html5`).
- `byte-order-mark="yes"` with UTF-16BE or UTF-16LE writes a byte order
  mark with every method (Serialization 3.1 section 7.4.11 for `html`);
  Saxon writes none with the `html`, `json` and `adaptive` methods, for
  both encodings (cases `tests/data/xslt/html-utf16-bom`,
  `html-utf16be-bom`, `json-utf16le-bom`, `json-utf16be-bom`,
  `adaptive-utf16le-bom` and `adaptive-utf16be-bom`, our results in
  their `.ours` files) (mark `html-utf16-bom`).
- `xsl:copy-of` with `copy-accumulators="yes"` gives every copied node
  the accumulator values of its original, also when `select` gives
  several nodes (XSLT 3.0 section 18.2.10); for a `select` such as
  `a, b` Saxon computes the values in the copies (case
  `tests/data/xslt/copy-accumulators-sequence`, our result in its
  `.ours` file) (mark `copy-accumulators-sequence`).
- In a stylesheet with accumulators, `xsl:source-document` whose
  `use-accumulators` does not name all of them reads a document node of
  its own, so `. is doc(...)` is false there (XSLT 3.0 section 18.1: a
  different node where `use-accumulators` differ), and so does
  `xsl:merge-source` with `for-each-source`; Saxon gives the node of
  `doc()` (cases `tests/data/xslt/source-document-accumulator-node` and
  `tests/data/xslt/merge-accumulators`, our results in their `.ours`
  files) (mark `source-document-accumulator-node`).
- `last()` in an `xsl:merge-key` is 1: the merge key is evaluated with
  the one item as the focus (XSLT 3.0 section 15.5); Saxon raises an
  error there (case `tests/data/xslt/merge-key-last`, our result in its
  `.ours` file) (mark `merge-key-last`).
- A `with-params` value of `xsl:evaluate` that is not one map is the
  type error `XTTE3165` (XSLT 3.0 section 10.4); Saxon raises
  `XTTE3170`, the code of a wrong `namespace-context` (case
  `tests/data/xslt/evaluate-with-params-type`, our result in its
  `.ours` file) (mark `evaluate-with-params-type`).
- `tunnel="yes"` on an `xsl:with-param` child of `xsl:evaluate` is the
  static error `XTSE0020` (XSLT 3.0 section 9.10: the attribute must be
  omitted or `no` there); Saxon accepts it and leaves the parameter out
  (case `tests/data/xslt/evaluate-tunnel-param`, our result in its
  `.ours` file) (mark `evaluate-tunnel-param`).
- A target expression of `xsl:evaluate` with an undeclared variable is
  always `XTDE3160` (XSLT 3.0 section 10.4: a static error in the target
  expression); Saxon raises `XPST0008` when the instruction evaluated
  the same string before with that variable (case
  `tests/data/xslt/evaluate-undeclared-variable`, our result in its
  `.ours` file) (mark `evaluate-undeclared-variable`).
- The target expression of `xsl:evaluate` has no current output URI
  (XSLT 3.0 section 10.4.2: the XSLT-specific components of the dynamic
  context are absent), so `current-output-uri#0` found by
  `function-lookup()` gives the empty sequence there; Saxon gives the
  URI of the instruction (case `tests/data/xslt/evaluate-output-uri`,
  our result in its `.ours` file) (mark `evaluate-output-uri`).
- Reading a document that `xsl:result-document` has written in the same
  run (`doc()`, `document()`, `xsl:source-document`, `xsl:merge`) is
  `XTDE1500` (XSLT 3.0 section 25.2); Saxon reports `XTRE1500`, the code
  of XSLT 2.0 (case `tests/data/xslt/read-after-write-code`, our result
  in its `.ours` file) (mark `read-after-write-code`).
- `error-code` of `xsl:message` may be a name in the namespace of the W3C
  error codes (`err:FOAR0001`): the static error `XTSE0080` of XSLT 3.0
  section 5.1.3 is about the names of templates, functions, variables
  and other declarations; Saxon raises it for a prefix of that namespace
  written in the attribute (case
  `tests/data/xslt/message-error-code-namespace`, our result in its
  `.ours` file) (mark `message-error-code-namespace`).
- `snapshot()` of a node in a tree no accumulator applies to gives a
  copy none applies to either, `XTDE3362` as for the original and for
  `copy-of()` (XSLT 3.0 section 18.2.10); Saxon gives a value (case
  `tests/data/xslt/snapshot-accumulator-applicability`, our result in
  its `.ours` file) (mark `snapshot-accumulator-applicability`).
- `xsl:merge-source` with `streamable="yes"` gives snapshots of the
  items of `select`, also without streaming (XSLT 3.0 section 15.4): the
  merge keys and the `xsl:merge-action` see a node with its ancestors
  but not the rest of its document; Saxon HE gives the nodes themselves
  (case `tests/data/xslt/merge-streamable`, our result in its `.ours`
  file) (mark `merge-streamable-snapshot`).
- `current-merge-key()` gives a merge key that was `xs:untypedAtomic`
  after atomization as `xs:string` (XSLT 3.0 section 15.6.2); Saxon
  gives `xs:untypedAtomic` (case `tests/data/xslt/merge-key-string`, our
  result in its `.ours` file) (mark `merge-key-string`).
- `current-grouping-key()` gives a grouping key that was
  `xs:untypedAtomic` after atomization as `xs:string` (XSLT 3.0 section
  14.2.2), with `group-by` and with `group-adjacent`, also each part of
  a composite key; Saxon gives `xs:untypedAtomic` (cases
  `tests/data/xslt/grouping-key-string` and
  `grouping-key-string-composite`, our results in their `.ours` files)
  (mark `grouping-key-string`).
- A template called from an `xsl:attribute-set` or an `xsl:key` gets no
  tunnel parameters but those the call gives (XSLT 3.0 section 10.1.3:
  the base set is empty where the instruction is in no `xsl:template`);
  Saxon passes on those of the template that uses the attribute set or
  calls `key()` (case `tests/data/xslt/attribute-set-tunnel`, our result
  in its `.ours` file) (mark `attribute-set-tunnel`).
- `mode="#current"` in the sequence constructor of an `xsl:sort` is the
  unnamed mode (XSLT 3.0 section 6.6); Saxon takes the current mode of
  the instruction that sorts (case `tests/data/xslt/sort-current-mode`,
  our result in its `.ours` file) (mark `sort-current-mode`).
- The merge keys of an `xsl:merge` written in an `xsl:merge-action` see
  the current merge group and key of the outer `xsl:merge` (XSLT 3.0
  section 15.6); Saxon raises an error there, `XTDE3510` in the case
  `tests/data/xslt/merge-key-outer-group` (our result in its `.ours`
  file) (mark `merge-key-outer-group`).
- `xsl:merge` clears the current template rule, so `xsl:next-match` and
  `xsl:apply-imports` in an `xsl:merge-action` are `XTDE0560` (XSLT 3.0
  section 6.8); Saxon keeps the rule there (case
  `tests/data/xslt/merge-rule`, our result in its `.ours` file) (mark
  `merge-rule`).
- A dynamic error in the initial value or in a rule of an accumulator is
  raised by `accumulator-before()` and `accumulator-after()` only for
  the values that depend on the failed computation (XSLT 3.0 section
  18.2.5): that of the failing visit and those after it; Saxon raises it
  for every node of the tree, also for those before the rule that failed
  (case
  `tests/data/xslt/accumulator-error-dependency`, our result in its
  `.ours` file) (mark `accumulator-error-dependency`).
- The copy of an element with a relative `xml:base` that `xsl:copy`,
  `xsl:copy-of`, `copy-of()` or the built-in rules of
  `on-no-match="deep-copy"` and `"shallow-copy"` make
  has that value resolved once: against the static base URI of the
  instruction or call (XSLT 3.0 sections 11.9.1, 11.9.2 and 18.3), for
  the built-in rules against the base URI of the original's parent; Saxon
  applies the relative `xml:base` twice (cases
  `tests/data/xslt/copy-relative-base`, `xml-base-copy-of`,
  `copy-of-relative-base`, `where-populated-base` and
  `mode-base`, our results in their `.ours` files) (mark
  `copy-relative-base`).
- A static variable whose value does not match its declared type is
  `XTTE0570`, a static parameter whose default value does not match
  `XTTE0590` (XSLT 3.0 sections 9.2.1 and 9.1, as for other variables
  and parameters); Saxon reports `XTDE0050` for both, and `FORG0001`
  for an untyped value it cannot cast (cases
  `tests/data/xslt/err-static-type`, `err-static-param-default-type` and
  `err-static-untyped-value`, our results in their `.ours` files); the
  W3C case `static-013` expects `XTDE0050` for the default value (mark
  `static-value-type`).
- A global parameter, static or not, without a value and a default whose
  declared type needs one is `XTDE0050`, as with `required="yes"`: it is
  implicitly mandatory (XSLT 3.0 sections 2.3.2 and 9.2.2); Saxon
  reports `XTDE0700`, the code for template parameters (cases
  `tests/data/xslt/err-global-param-required` and
  `err-static-param-type`, our results in their `.ours` files); the W3C
  cases `error-0610d` and `static-012` expect `XTDE0700`. For a
  parameter that is not static the error is raised when the
  transformation starts, also if it is never read, which Saxon does not
  notice (case
  `err-global-param-unread`) (mark `implicitly-mandatory`).
- In a stylesheet with a version below 2.0 the argument of a stylesheet
  function whose parameter is declared `as="xs:numeric*"` keeps all its
  items (XPath 3.1 section 3.1.5.2 takes the first item only for a type
  of one item); Saxon passes the first number alone, though all of them
  for `xs:double*` (case `tests/data/xslt/numeric-sequence-compatible`,
  our result in its `.ours` file) (mark `numeric-sequence-compatible`).
- An invalid `regex` or `flags` of `xsl:analyze-string` and an unknown
  `collation` of `xsl:for-each-group` have the codes `XTDE1140`,
  `XTDE1145` and `XTDE1110` (XSLT 3.0 sections 17.1 and 14.1) also when
  an attribute value template computes them; Saxon then reports
  `FORX0002`, `FORX0001` and `FOCH0002` (cases
  `tests/data/xslt/err-analyze-regex-avt`, `err-analyze-flags-avt` and
  `err-collation-group-avt`, our results in their `.ours` files) (mark
  `computed-attribute-codes`).
- `type-available()` with a string that is no EQName (`'1x'`, `''`) is
  `XTDE1428` (XSLT 3.0 section 24.1.4), also in `use-when`; Saxon gives
  false when the string has no colon (cases
  `tests/data/xslt/type-available-name` and
  `err-type-available-name-static`, our results in their `.ours` files)
  (mark `type-available-name`).
- A function item (`current-group#0`, one found by `function-lookup()`,
  a partial application) has none of the additions of XSLT to the
  dynamic context when it is called (XSLT 3.0 section 5.3.4): no current
  group and grouping key (`XTDE1061`, `XTDE1071`), no current merge
  group and merge key (`XTDE3480`, `XTDE3510`), no current output URI
  (the empty sequence). Making the item is no error. Saxon fails where
  `current-group#0` and `current-grouping-key#0` are written, also when
  nothing calls them or `function-lookup()` finds them, and
  `current-merge-group#0`, `current-merge-key#0` and
  `current-output-uri#0`, made and called in the same place, give the
  value a direct call gives there (cases
  `tests/data/xslt/context-function-items`, `merge-function-items`,
  `current-output-uri`, `evaluate-function-lookup`,
  `err-function-item-*` and `err-function-lookup-current-group`, our
  results in their `.ours` files) (mark `context-function-items`).
- Two namespace nodes with one prefix and different URIs in the content
  of an element are `XTDE0430`, whatever made them (XSLT 3.0 section
  5.7.1): a node copied by `xsl:copy-of` or `xsl:sequence` against an
  `xsl:namespace` or a declaration of the literal result element. Saxon
  keeps the last one there (cases
  `tests/data/xslt/namespace-conflict-sequence` and
  `namespace-conflict-copy`, our results in their `.ours` files) (mark
  `namespace-conflict`).
- The `snapshot()` of a namespace node is the node its parent in the
  snapshot has (XSLT 3.0 section 18.4); in Saxon the two are different
  nodes (case `tests/data/xslt/namespace-snapshot-identity`, our result
  in its `.ours` file) (mark `namespace-snapshot-identity`).
- A namespace node without a parent matches a pattern such as
  `namespace::*[1]` or `namespace-node() except namespace::xml` (XSLT
  3.0 section 5.5.3); in Saxon it does not (cases
  `tests/data/xslt/namespace-own-position` and `namespace-own-except`,
  our results in their `.ours` files) (mark `namespace-own-pattern`).
- `key()` gives the namespace nodes a key with a variable as its pattern
  matches in document order among the other nodes (XSLT 3.0 section
  20.2.2); Saxon gives them first (case
  `tests/data/xslt/namespace-key-variable`, our result in its `.ours`
  file) (mark `namespace-key-order`).
- A pattern with the axis `self`, `descendant` or `descendant-or-self`
  matches the nodes that `root(.)//(EE)` selects, `EE` being the pattern
  as an expression (XSLT 3.0 section 5.5.3). So `self::attribute()` and
  `descendant-or-self::node()` match an attribute only if it has no
  parent (and `node()` a namespace node likewise), `self::node()` matches
  those too, `descendant::node()` no node without a parent, and
  `//self::document-node()` the document node; in Saxon each of these is
  different (case `tests/data/xslt/pattern-other-axes`, our result in its
  `.ours` file) (mark `pattern-other-axes`).
- An attribute at the top of a result document that is serialized with
  the `xml` method is `SENR0001`, an error of the sequence normalization
  (XSLT 3.0 sections 2.3.6.1 and 25.1); where it is written in the
  `xsl:result-document`, Saxon raises `XTDE0420` (case
  `tests/data/xslt/err-result-document-attribute`, our result in its
  `.ours` file) (mark `result-document-attribute`).

- A partial application of a focus-dependent function (`lang(?)`,
  XPath in XSLT and in the `xppXPath31` profile) takes the focus where the
  partial application is evaluated, as a function reference such as
  `lang#1` does (F&O 3.1 section 1.7.4); Saxon uses the focus of the
  later call (cases in `tests/data/xpath/partialapply/ours.txt`) (mark
  `partial-application-focus`).
- An `xs:double` or `xs:float` becomes an `xs:integer` (cast, `idiv`) by
  dropping its fraction and nothing else (F&O 3.1 section 19.1.2.4), so
  `xs:integer(xs:double('9.223372036854775808E18'))` is
  9223372036854775808; Saxon gives 9223372036854775807 there and above
  2^63 the shortest digits of the value filled up with zeros (cases in
  `tests/data/xpath/exactvalues/ours.txt`) (mark `double-to-integer`).
- A number written as text, an `xs:decimal` and the decimal result of
  `round` and `round-half-to-even` become the nearest `xs:float`,
  rounded once (F&O 3.1 sections 19.1.2.1 and 4.4.4, XML Schema); Saxon
  rounds to an `xs:double` first, so
  `xs:float('1.00000005960464477539062500000001')` is 1 there and
  1.0000001 here (cases in `tests/data/xpath/exactvalues/ours.txt`)
  (mark `float-rounding`).
- `seconds-from-dateTime` and `seconds-from-time` give the seconds with
  all their digits (F&O 3.1 sections 9.5.6 and 9.5.14); Saxon rounds
  them to microseconds, 59.9999999 to 60 (cases in
  `tests/data/xpath/exactvalues/ours.txt`) (mark `seconds-component`).
- With the flag `i` every character of a regex character class matches
  its case variants (F&O 3.1 section 5.6.2), so
  `matches('A', '[a-]', 'i')` is true; Saxon leaves out the case variants
  of a character directly before a hyphen that ends the group (`[a-]`,
  `[a-[x]]`), the character itself matches
  (cases in `tests/data/xpath/regexcase/ours.txt`) (mark
  `regex-class-case`).
- A key function of `sort` or `array:sort` that returns a map or a
  function item that is no array raises FOTY0013 (its result is
  atomized, F&O 3.1 section 2.1, and only an array can be: to its
  members); Saxon reports XPTY0117 when the key is one such function
  item (cases in
  `tests/data/xpath/hof/ours.txt` and `tests/data/xpath/arrays/ours.txt`)
  (mark `sort-key-function`).
- An operand of arithmetic is atomized as XPath 3.1 says, an array to
  its members, so `data((2, [()])) * 2` and
  `let $s := (2, [()]) return $s * 2` are 4 (the array adds no value);
  Saxon gives the empty sequence when the operand is computed and the
  array comes after a number (also `(2, [()]) ! . * 2`; 4 for the
  literal `(2, [()]) * 2` and for `([()], 2) ! . * 2`) (cases in
  `tests/data/xpath/arrays/ours.txt`) (mark `arith-atomized-array`).
- `function-lookup` with a negative arity gives the empty sequence (no
  function has that arity); Saxon gives a function item for the arity
  -1 only (for -2 and -3 it gives the empty sequence too) (cases in
  `tests/data/xpath/hof/ours.txt`) (mark `function-lookup-arity`).
- `function-lookup` finds `current#0` in the `xppXPath31` profile outside
  XSLT too, as a static call of `current()` compiles there (and fails
  when it is evaluated without a current node); Saxon gives the empty
  sequence there (cases in `tests/data/xpath/hof/ours.txt`) (mark
  `function-lookup-current`).
- A function item as an argument of an atomic type is atomized and
  raises FOTY0013 (XPath 3.1 section 3.1.5.2), also when it is one item
  too many; Saxon reports XPTY0117 for one function item to the atomic
  parameter of an inline function or of a function called dynamically
  (`(function($x as xs:integer) { $x })(abs#1)`,
  `key#2('k', abs#1)`) and XPTY0004 for some built-ins' single-item
  argument with more items (`string-length((1, abs#1))`, while
  `abs((1, abs#1))` is FOTY0013 there too) (cases in
  `tests/data/xpath/hof/ours.txt`) (mark `function-item-argument`).
- The function item `function-lookup#2` takes the focus where the
  reference is evaluated, as other focus-dependent functions do (F&O 3.1
  section 1.7.4), so a function it finds through a dynamic call sees
  that focus; Saxon's result does not follow it
  (`/r/a ! (function-lookup#2)(QName(..., 'position'), 0)()` gives 1
  for every `a`) (cases in
  `tests/data/xpath/hof/ours.txt`) (mark `function-lookup-focus`).
- Map keys of `xs:date` and the Gregorian types (`xs:gYear`, `xs:gDay`
  and the others) that have time zones are the same key only when they
  are equal (op:same-key: `eq`, the same point on the time line), so
  `xs:gDay('---01Z')` and `xs:gDay('---01+01:00')` are two keys; Saxon
  compares their values without the time zone offset and finds one key
  (cases in `tests/data/xpath/maps/ours.txt`) (mark `map-key-zone`).
- A map or function item as the value of the option `duplicates` of
  `map:merge` is atomized by the function conversion rules and raises
  FOTY0013; Saxon reports XPTY0117 (cases in
  `tests/data/xpath/maps/ours.txt`) (mark `map-merge-option-code`).
- `array(X)` is within `function(xs:integer) as X` (XPath 3.1 section
  2.5.6.2), so `function() as array(*) {[]}` is an instance of
  `function() as function(xs:integer) as item()*`; Saxon says no when
  the parameter type is `xs:integer` itself and yes for `xs:long` (cases
  in `tests/data/xpath/maps/ours.txt`) (mark `array-function-subtype`).
- An `xs:untypedAtomic` for a parameter of type `xs:numeric` is cast
  to `xs:double` (XPath 3.1 section 3.1.5.2), so `"+INF"` gives INF in
  every call; Saxon does so where a static call binds the argument
  and reports XPTY0004 where a dynamic call supplies it
  (`format-number#2(xs:untypedAtomic('+INF'), '0')`) and for an inline
  function's parameter (cases in `tests/data/xpath/hof/ours.txt`) (mark
  `untyped-numeric-argument`).
- `parse-json`, `json-doc` and `json-to-xml` with the option `escape`
  escape only the special characters F&O 3.1 names (controls, U+007F to
  U+009F, the backslash, characters that are no XML characters), so a
  character above U+FFFF stays as it is; Saxon writes each one as an
  escaped surrogate pair (cases in `tests/data/xpath/json/ours.txt`)
  (mark `json-escape-supplementary`).
- `xml-to-json` takes a document node or an element and raises FOJS0006
  for any other node (an attribute node too); Saxon returns an empty
  string for a comment, a processing instruction and a text node (cases in
  `tests/data/xpath/json/ours.txt`) (mark `xml-to-json-node-kind`).
- `xml-to-json` raises FOJS0006 for every input that is not valid
  against the schema of F&O 3.1 section C.2: `null` with white space in
  it, a document node with a text child, the attribute `escaped` on an
  outermost element other than `string`, two children of a map in a map
  with the same `key` attribute (the constraint `unique-key-2`, also when
  only their `escaped-key` differs); Saxon accepts these (cases in
  `tests/data/xpath/json/ours.txt`) (mark `xml-to-json-schema`).
- `xml-to-json` compares the keys of a map after the escapes of a key
  with `escaped-key="true"` are replaced (the normalized key of F&O 3.1
  section 17.5.4), also when only one of two keys is escaped: two that
  are the same raise FOJS0006; Saxon accepts such a pair (cases in
  `tests/data/xpath/json/ours.txt`) (mark `xml-to-json-key-escapes`).
- `parse-json` and `json-doc` with `duplicates` `use-first` (the
  default) keep the value of a key that holds an object whose own keys
  repeat, also inside arrays; Saxon stores the value of that key under
  the repeated key instead (`{"a":{"q":1,"q":2}}` gives
  `map{"q":map{"q":1}}`, `{"a":[{"q":1,"q":2}]}` a map with the key
  `q` alone). A later key of the first name then counts as new there
  (`{"a":{"q":1,"q":2},"a":{"x":1}}` keeps both values, under `q` and
  `a`), a later key of the repeated name as a duplicate
  (`{"a":{"q":1,"q":2},"q":9}` gives `map{"q":map{"q":1}}`) (cases in
  `tests/data/xpath/json/ours.txt`) (mark `json-use-first-nested`).
- `json-to-xml#1` and `json-to-xml#2` as function items have the result
  type `document-node()?` of F&O 3.1; in Saxon they are no instances of
  `function(xs:string?) as document-node()?` (cases in
  `tests/data/xpath/json/ours.txt`) (mark `json-to-xml-signature`).
- `json-doc` reads UTF-16 and UTF-32 with a byte order mark, and without
  one by the zero bytes of the first characters (RFC 4627 section 3);
  Saxon reads UTF-8 only and raises FOUT1200 or FOJS0001 (cases in
  `tests/data/xpath/json/ours.txt`) (mark `json-doc-encoding`).
- `unparsed-text` without a byte order mark, an encoding of the resource
  or an encoding argument reads UTF-8 and does not guess another
  encoding from zero bytes: a zero byte raises FOUT1190 (no XML
  character); Saxon guesses (`"h"` and a zero byte read as UTF-16, other
  zero bytes FOUT1200) (cases in `tests/data/xpath/json/ours.txt`) (mark
  `unparsed-text-zero-bytes`).
- `serialize` with an options map uses the default of an option whose
  value is the empty sequence (F&O 3.1 section 14.7.3); Saxon raises
  XPTY0004 for `indent`, `use-character-maps`, `item-separator`,
  `doctype-public` and `doctype-system` (cases in
  `tests/data/xpath/serializejson/ours.txt`) (mark `serialize-map-empty`).
- `serialize` with an options map raises SEPM0016 for a value of the
  right type that the serialization rules do not allow (an unknown
  `method` or `json-node-output-method`, also `json` and `adaptive` as
  `json-node-output-method`, an `xs:QName` in no namespace, an
  `encoding` with other characters than printable ASCII, a `media-type`
  with a charset parameter, also after a comment, or malformed (an
  unclosed comment or quoted string), a `doctype-public`
  with a character that is no PubidChar of XML, a tab too, a `version`
  that is no VersionNum of XML) and XPTY0004 for a key of
  `use-character-maps` that is no `xs:string`; Saxon raises SXCH0004,
  XPTY0004 for the `xs:QName`, SESU0007 for the encoding, SESU0013 for
  the version, accepts `json` and `adaptive` as node methods (any value
  unless the method is `json`), the media type, the public identifier
  and an `xs:untypedAtomic` key (cases in
  `tests/data/xpath/serializejson/ours.txt`) (mark `serialize-map-codes`).
- `serialize` with an options map does not indent unless `indent` is
  true, for every method (the default `no` of F&O 3.1); Saxon indents the
  methods `html` and `xhtml` when the map has no `indent` (cases in
  `tests/data/xpath/serializejson/ours.txt`) (mark `serialize-map-indent`).
- `serialize` with an options map has `html-version` 5 by default (F&O
  3.1 section 14.7.3): the `html` method writes HTML5 also with
  `version` 4.0 (the requested HTML version is `html-version`,
  Serialization 3.1 section 7.4.1), and the `xhtml` method writes
  XHTML5; Saxon writes HTML 4 and XHTML 1 then (cases in
  `tests/data/xpath/serializejson/ours.txt`) (mark
  `serialize-map-html-version`).
- The `json` output method raises SESU0007 for an encoding it does not
  support (Serialization 3.1 section 9.1.3); Saxon accepts any encoding
  there (cases in `tests/data/xpath/serializejson/ours.txt`) (mark
  `json-encoding-check`).
- `serialize` with an `output:serialization-parameters` element makes
  these checks of the schema of Serialization 3.1 appendix B (not all of
  them): a parameter element other than `use-character-maps` must be
  empty (SEPM0017), as must a `character-map`, and
  `serialization-parameters` and `use-character-maps` hold no text but
  white space; `Q{ }` with only white space between the braces is no
  namespace in `method` and `json-node-output-method`; an `encoding` is
  a letter followed by letters, digits, `.`, `_` and `-` (SEPM0017);
  white space inside `doctype-public` and `media-type` is collapsed
  (xs:token); `serialization-parameters`, the parameter elements,
  `use-character-maps` and `character-map` take no attribute in the
  serialization namespace and a `Q{...}` name holds no `{` in its URI
  (SEPM0017); a malformed `media-type` or one with a charset parameter
  is SEPM0016, as in the map form. Saxon ignores the content, raises
  SXCH0004 or SEPM0017 for `Q{ }json` and `Q{ }text`, SESU0007 for the
  encoding, keeps the white space and accepts those attributes, a `{` in
  `cdata-section-elements` and the media type (cases in
  `tests/data/xpath/serialize/ours.txt` and
  `tests/data/xpath/serializejson/ours.txt`) (mark
  `serialize-params-schema`).
- The `json` output method raises SERE0008 when a character map writes
  a character the encoding does not have (Serialization 3.1 section 11,
  character maps);
  Saxon writes the character (cases in
  `tests/data/xpath/serializejson/ours.txt`) (mark `json-mapped-encoding`).

- The `adaptive` output method writes a free-standing attribute node as
  the `xml` method writes it in a start tag, `name="value"` escaped as
  there (`&#34;` for a quotation mark), with the character map, the
  normalization form, character references for characters the encoding
  lacks, SESU0007 for an encoding the `xml` method does not write and
  the parameter checks of the `xml` method (SEPM0009 for `standalone`
  with `omit-xml-declaration`, SEPM0010 for `undeclare-prefixes`), which
  an element node gets as well (Serialization 3.1 section 10: "as if it
  had a containing element node"); Saxon writes `&quot;`, ignores the
  other parameters and makes neither check for a node of the adaptive
  method (cases in `tests/data/xpath/serializeadaptive/ours.txt`) (mark
  `adaptive-attribute`).
- `serialize` with an options map takes the `item-separator` `#absent`
  as that string, as any other (F&O 3.1 section 14.7.3: an `xs:string?`
  whose default is absent); Saxon takes it as no `item-separator` (a
  space between atomic values of the `xml` and `text` methods, a
  newline with `adaptive`) (cases in
  `tests/data/xpath/serializeadaptive/ours.txt`) (mark
  `serialize-item-separator-absent`).
- The `adaptive` output method applies the normalization form to the
  quoted string as written (the Text output method, Serialization 3.1
  section 10); Saxon does not normalize it (cases in
  `tests/data/xpath/serializeadaptive/ours.txt`) (mark
  `adaptive-normalization`).
- The `adaptive` output method writes the byte order mark once at the
  start, not again before each node (Serialization 3.1 section 10.1.12:
  the parameter is not passed on to the `xml` method); Saxon writes it
  before every node and not before other items (cases in
  `tests/data/xpath/serializeadaptive/ours.txt`) (mark
  `adaptive-byte-order-mark`).
- The `adaptive` output method writes a comment or processing
  instruction as the `xml` method does, so a character the encoding
  does not have there is `SERE0008` as with the `xml` method
  (Serialization 3.1 section 10 writes a node as the `xml` method does;
  also with `fn:serialize`); Saxon's
  adaptive output of an XSLT result writes `_170_` for U+00AA in a
  comment (case `tests/data/xslt/output-adaptive-comment-encoding`, our
  result in its `.ours` file; W3C `output-0707` and
  `result-document-1407` fail here) (mark `adaptive-comment-encoding`).
- The `xhtml` output method with an `html-version` below 5 suppresses the
  indentation of an element in the XHTML namespace only for a name in
  `suppress-indentation` in that namespace (Serialization 3.1 section
  6.1.4: a name in no namespace matches it only for HTML5); Saxon also
  takes `div` in no namespace for the XHTML `div` (cases in
  `tests/data/xpath/suppressindent/ours.txt`) (mark
  `suppress-indentation-xhtml`).
- The `html` and `xhtml` output methods add no white space before a
  comment or processing instruction inside an element of
  `suppress-indentation` (Serialization 3.1 sections 6.1.4 and 7.4.3:
  "Whitespace characters MUST NOT be added in the content of an
  element" named there); Saxon starts a new indented line before one
  that follows an element (cases in
  `tests/data/xpath/suppressindent/ours.txt`) (mark
  `suppress-indentation-comment`).
- `parse-ietf-date()` takes seconds with a fraction at the end of the
  input (`01 Sep 2023 17:00:00.5`; F&O 3.1 section 9.9.1, the
  production `seconds`); Saxon raises FORG0010 there in the form that
  begins with the day, and takes the fraction before a time zone and
  in the asctime form (cases in
  `tests/data/xpath/functions31/ours.txt`) (mark `ietf-date-fraction`).
- `parse-ietf-date()` gives the year 0 for the year `0000` (F&O 3.1
  section 9.9.1: a year "is to be treated as given"); Saxon gives the
  year -0001 (cases in
  `tests/data/xpath/functions31/ours.txt`) (mark
  `ietf-date-year-zero`).

## Limitations

- **No DTD processing.** A `<!DOCTYPE>` is skipped and reported, but not
  checked; entities declared in it are not expanded, and references to them
  are errors. No external entities or DTDs are ever read.
- **Encodings** other than the ones listed above are rejected with a clear
  error.
- **XML 1.1** documents are read with XML 1.0 rules.
- **XML 1.1 output** is not written by `serialize`: `version` 1.1 is
  SESU0013
  (Serialization 3.1 section 5.1.1).
- **Output as a string** (`serialize`, `TransformToUtf8`,
  `SerializeToUtf8`) is limited to 1 GB (`xecLimit`), and so is output
  of the `json`, `adaptive` and (XSLT 4.0) `csv` methods in every form, as it is made as a
  string; the stream and
  file forms (`Transform`, `Serialize`, `SaveToFile`) of the other
  methods have no limit (in
  UTF-16, the XSLT output is first held in memory as UTF-8).
- **Nesting depth** is limited to 256 by default (`MaxDepth`).
- **Nesting of XPath expressions** is limited to 3000 levels, or to
  256 KB of stack while parsing (about 125 levels of parentheses with
  Delphi 6), and the expression tree to 1000 levels (a chain such as
  `1+1+...`); the evaluator stops a deep expression at `MaxStackBytes`
  and a chain of more than 3000 variables evaluated within each other.
  All raise FOER0000 (`xecLimit`).
- **Nesting of regular expressions** (groups and class subtractions) is
  limited to 1000 levels and on Windows to 64 KB of stack while parsing
  (about 120 nested groups with Win64, 230 to 300 with Win32; more
  class subtractions), so a pattern compiled at run
  time deep in a recursion still fits into the rest of the stack;
  `xecLimit`, FOER0000 in XPath.
- **Regular expressions with a back-reference or a lookahead** (the
  latter in `xppXPath40` only) may take 10,000,000 steps per call
  (`xecLimit`, FOER0000 beyond); a search for a match of any other one
  takes time linear in the text. The steps are
  enough for a text of a million characters with `a(?=b)`, but only for
  about 2,000 characters if the lookahead reads to the end of the text
  from every place, as `(?=.*x)`; `^(?=.*x)` is tried once and has no such
  problem. Nested quantifiers such as `(?=(a+)+b)` can reach the limit
  with a few dozen characters.
- **xs:decimal arithmetic** (XPath, XSLT, Schematron) refuses a
  multiplication, division, `idiv` or `mod` whose operands have more than
  about 400,000,000 as the product of their digit counts
  (`LandrixXmlDecimalMaxDigitProduct`, e.g. 20,000 × 20,000 digits;
  counted in groups of four digits, for a division after aligning the
  scales; error FOAR0002): values from a document must not make an
  expression run for minutes. Long values times short ones, rounding and
  casts are not limited. Exponents are limited to
  ±1,000,000 (`LandrixXmlDecimalMaxExponent`); the XML Schema validator
  takes an `xs:time` or `xs:dateTime` whose seconds have more fraction
  digits as invalid (a limit of this library; Xerces accepts them).
- **Unique Particle Attribution** is not checked for a content model
  too large for the check (more than 4096 positions after the bounds
  are expanded, 20,000 states or about a second of work for the
  automaton); such a model is taken as unambiguous, where Xerces may
  report `cos-nonambig`. A content model that keeps very many
  configurations for one child (a repeated group with a minOccurs of
  hundreds around a repeated element) stops validation with `xecLimit`.
- **Saving keeps the content, not the bytes:** a document saved from the
  DOM reads back with the same nodes, but quotes, character references and
  line ends may be written differently.
- **White-space dropping** (`WhitespaceMode := xwmDropBetweenElements`) is
  lossy by design: in `<p><span>A</span> <span>B</span></p>` the space
  between the spans is dropped. The default keeps everything. In indented
  files it removes about half of the nodes and a quarter of the memory.
  It also drops white space that XML Schema validation sees (`<a> </a>`
  under `xsi:nil="true"` or an empty content type, or instead of a
  default value): validate such a DOM with `ValidateDocument` only if it
  was loaded with the default, or validate the file.

### XML Schema: Xerces, not the letter of the specification

For the constructs it supports (the others are rejected as unsupported,
see the W3C XML Schema Test Suite below), the XML Schema validator aims at
the results of Xerces in the Java runtime, the validator behind the KoSIT
and Mustang validators: the same verdicts, error codes, messages and
order. Where Xerces departs from XML Schema 1.0 or from the expectations
of the W3C XML Schema Test Suite, LandrixXml follows Xerces on purpose,
so that a document gets the same verdict as with the official
validators. A profile that follows the specification instead may be
added as an option later; there is none yet. The known cases (with the
test suite's names; in the source code each place is marked with a
comment `Xerces deviation:` and these names, and every new case gets
both the mark and an entry here):

- Name characters of `Name`, `NCName`, `ID`, `IDREF` and `NMTOKEN` are
  those of XML 1.0 Fourth Edition, as in Xerces; the suite's XML 1.1 /
  Fifth Edition tests expect the newer ones (`xv001`, `xv002`, `xv004`,
  `xv009`).
- `gMonth` also accepts the form `--MM--` of XML Schema 1.0 before its
  errata, also in facet values (`gMonth_pattern001_1274`,
  `gMonth_enumeration002_203`, `gMonth_maxInclusive002_205`,
  `gMonth_maxExclusive002_208`, `gMonth_minInclusive002_210`,
  `gMonth_minExclusive002_213`, `gMonth_enumeration001_1275`,
  `gMonth_enumeration002_1276`, `gMonth_enumeration003_1277`,
  `gMonth_enumeration004_1278`, `gMonth_maxInclusive001_1279`,
  `gMonth_maxInclusive002_1280`, `gMonth_maxInclusive003_1281`,
  `gMonth_maxExclusive001_1282`, `gMonth_maxExclusive002_1283`,
  `gMonth_maxExclusive003_1284`, `gMonth_minInclusive001_1285`,
  `gMonth_minInclusive002_1286`, `gMonth_minInclusive003_1287`,
  `gMonth_minInclusive004_1288`, `gMonth_minInclusive005_1289`,
  `gMonth_minExclusive001_1290`, `gMonth_minExclusive002_1291`,
  `gMonth_minExclusive003_1292`, `gMonth_minExclusive004_1293`,
  `gMonth_minExclusive005_1294`).
- An exclusive bound only has to be a valid value of the base type, so
  `maxExclusive="1"` on `positiveInteger` is accepted though no value is
  left (`positiveInteger_maxExclusive001_1834`,
  `positiveInteger_maxExclusive002_1835`).
- An `xs:import` of a namespace that a schema document loaded or being
  loaded already has, or that the same document imported before, is
  skipped, whatever its `schemaLocation`, as in
  Xerces without honour-all-schemaLocations (the setting of the KoSIT
  validator); the suite expects the components of every location
  (`schG3`, `schG12`).
- An `xs:import` with `namespace=""` is accepted (`schZ014_a`,
  `schZ014_b`).
- A schema document with `targetNamespace=""` counts as one without a
  target namespace, so an `xs:include` takes it as a chameleon (no test
  of the suite covers this; in the source code the mark reads
  `Xerces deviation, not in the test suite`).
- In a restriction the identity constraints of an element are not
  checked to be a subset of those of the base element
  (rcase-NameAndTypeOK.5; no test of the suite covers this; in the
  source code the mark reads `Xerces deviation, not in the test
  suite`).
- An `IDREF`/`IDREFS` attribute value supplied by a default or fixed
  value of the schema is not checked as a reference, and a key field that
  selects an attribute matched by a lax or skip wildcard is accepted
  (`idZ012`, `idZ015`).
- A field `@*` matches the first attribute of an element only, so an
  element with two attributes (one of them `xsi:nil`) gives one value
  (`idL100`).
- A field whose union branches match one element or attributes of one
  element (`@a|@b` with both attributes, `.|@a`) gives one value, that of
  the first branch that matches; the specification asks for
  `cvc-identity-constraint.3` (more than one node). Nodes of different
  elements (`a|b`, `a|@b`) are reported (no test of the suite covers
  this; in the source code the mark reads `Xerces deviation, not in the
  test suite`).
- An element whose content model is an empty `xs:choice` may be empty
  (`complex022`).
- A prohibited attribute use with a fixed value (`use="prohibited"
  fixed="37"`) does not allow the attribute, unless an attribute wildcard
  does; the suite expects the attribute with that value to be valid under
  XML Schema 1.0 (`attP031`).
- Empty `pattern` facets of one restriction before its first other
  pattern are dropped, as Xerces joins the patterns into one expression
  that starts with the first non-empty one: `pattern=""` followed by
  `pattern="b"` does not accept the empty value (an empty pattern after
  another one does). No test of the suite covers this; in the source code
  the mark reads `Xerces deviation, not in the test suite`.
- The regular expression forms `\p{IsHighSurrogates}`,
  `\p{IsLowSurrogates}` and `[a-z--[b-z]]` are errors (`reF56`, `reM77`,
  `reN75`, `HighSurrogates`).
- The character classes of patterns are those of Xerces in the Java
  runtime (Java 21; the classes Xerces gives for every code point are in
  `tests/data/regex/xsd-classes.txt`, the tests check their range
  bounds): `.` does not match U+2028 and
  U+2029; `\p{..}` and `\w` take the general categories of Unicode 15.0 for
  the Basic Multilingual Plane only, so a character above U+FFFF is in no
  category but `Cn` (not even in `\p{C}`) and always in `\w`; `\d` are the
  decimal digits of Unicode 3.1; `\c` is `NameChar` of XML 1.0 Fourth
  Edition, Appendix B, and `\i` its `Letter`, `_` and `:` plus the ranges
  Xerces adds (U+01C4 to U+01CC, U+02B0 to U+02BA, U+02C2 to U+02D1,
  U+FF66 to U+FF9F, U+1D790 to U+1D7A8, U+1D7AA to U+1D7C9, U+2FA1B to
  U+2FA1D); `\p{Cs}` is allowed. The XPath functions keep Saxon's classes
  (Unicode 6.2). The suite expects the name characters of XML 1.0 Fifth
  Edition for `\i` and `\c` (`reZ006i`, `xv005`, `xv006`, `xv007`, `xv008`,
  `xv100c`, `xv100i`); in the other classes no test of the suite finds a
  difference, in the source code their mark reads `Xerces deviation, not
  in the test suite`.
- A missing type (also the item type of a list) or substitution group
  head is an error when the schema is loaded, also if nothing uses it;
  the suite expects the error only when the component is needed
  (`missing001`, `missing002`, `missing003`, `missing006`).
- The XSD 1.1 version attributes (`vc:minVersion` and the like) are not
  evaluated, so XSD 1.1 constructs they would exclude are errors (`vc001`,
  `vc002`, `vc024`).
- The XSD 1.1 wildcard attributes `notNamespace` and `notQName` are errors
  (`s3_10_1ii08`, `s3_10_1ii09`, `s3_10_6ii01`, `s3_10_6ii02`, `s3_10_6ii04`).
- A default or fixed value is not allowed on an element whose type is a
  union with an `ID` member, as for `ID` itself (`stE072`); a complex type
  with `ID` content does not count (Xerces never marks one).
- Unique Particle Attribution is checked on the content model as Xerces
  rewrites it: where its validator counts the bounds of an element, the
  element stands for any number of repetitions, so for example a sequence
  of `a` (exactly twice), `a` and a repeated choice is ambiguous, though
  XML Schema 1.0 allows it.
- A wildcard with bounds other than 0, 1 and unbounded is counted over
  the whole content of the element, also inside a repeated group: in
  `(any{2,3}, c)*` with a wildcard for `##other` the foreign children
  `x x c x c` are valid and `x x c x x x c` is not, while XML Schema 1.0 counts per repetition of the group (no
  test of the suite covers this; in the source code the mark reads
  `Xerces deviation, not in the test suite`).
- The length facets (length, minLength, maxLength) of string types
  and xs:anyURI count UTF-16 code units as Java's `String.length`: a character
  above U+FFFF counts as two, while XML Schema 1.0 counts characters
  (no test of the suite covers this; in the source code the mark reads
  `Xerces deviation, not in the test suite`).
- The `final` of a simple type also forbids the extension by a complex
  type with simple content when it is `#all` or comes from a
  `finalDefault` that names `extension`; XML Schema 1.0 limits the
  `{final}` of simple types to restriction, list and union (no test of
  the suite covers this; in the source code the mark reads
  `Xerces deviation, not in the test suite`).
- An `xs:anyURI` with a bracketed IPv6 host and a port outside
  0..65535 (`http://[::1]:65536/`) is invalid, as Xerces reads the port
  as an Integer and refuses it for a server-based authority (a sign is
  allowed, `+80`); the URI syntax allows any number of digits and no
  sign (no test of the suite
  covers this; in the source code the mark reads
  `Xerces deviation, not in the test suite`).
- A component that two documents redefine (two `xs:redefine` of the
  same document) is an error (`sch-props-correct.2`), as Xerces sees
  two components of the same name; the suite expects the schema to load
  (`schU3`, `schU4`, `schU5`).
- The particles of a restriction are checked as Xerces checks them, so
  some restrictions the suite expects to load are rejected: a sequence
  whose only element has `maxOccurs="0"` stays an empty sequence, which
  cannot restrict an element (`mgE014`); a wildcard in a group that
  restricts a wildcard must fit the occurrence range of that wildcard
  (`particlesHa080`, `particlesHa084`); and an element repeated without
  bound does not restrict a repeated choice of elements that occur once,
  which only XML Schema 1.1 allows (`particlesZ001`).
- Empty content may restrict a complex type with simple content, as
  Xerces compares only the particles; XML Schema 1.0 requires the base
  to have empty or emptiable element content (`particlesZ039`).
- A union that is a member type of another union stands for its own
  member types, so the facets of a restricted union are dropped there
  (no test of the suite covers this; in the source code the mark reads
  `Xerces deviation, not in the test suite`).
- The prefix `xmlns` is bound in QName values, as `xml` is, so
  `xmlns:xsi` is a valid `xs:QName` (`QName009_2092`).
- The versioning attributes of XML Schema 1.1 (`vc:typeAvailable` and
  the like) are not read, so a reference to a type that only XML Schema
  1.1 has (`xs:error`) is an error (`vc014`).
- A restriction that has or inherits a `length` may give `minLength` or
  `maxLength` only if its base type has the same one; the errata of XML
  Schema 1.0 allow more (`errF001`).
- `xs:duration` follows Xerces: the numbers of years, months, days,
  hours and minutes may not exceed 2147483647, seconds may start with the
  point (`PT.5S`), and the order of durations is computed with Xerces'
  arithmetic, whose int sums wrap around and whose quotients are floats,
  so very large durations compare wrongly (62914619 minutes count as
  more than 1048576 hours and 59 minutes, the same duration) (no test
  of the suite covers these; in the source code the mark reads
  `Xerces deviation, not in the test suite`).
- Fixed values in a schema (an attribute use against its declaration, a
  restriction against its base) compare as Java's equals of Xerces'
  values, so date and time values of different types are equal if their
  fields are, with Xerces' placeholders for the missing ones (year 2000,
  month 1, day 1, or 15 for `xs:time`): in a union of `xs:date` and
  `xs:dateTime` a fixed 2026-11-04 may be restricted to
  2026-11-04T00:00:00. The comparison is one-sided as in Xerces: when the
  value of the declaration or the base is a `gMonth` or `gMonthDay` the
  year is not compared, for a `gDay` or `xs:time` neither year nor month
  (a fixed `--01` may be restricted to 2026-01-01, not the other way
  round). In documents (fixed values, enumerations, identity constraints)
  such values stay different, as in XML Schema 1.0 (no test of the suite
  covers this; in the source code the mark reads `Xerces deviation, not in
  the test suite`).
- An `xs:time` of 24:00:00 is 00:00:00 of the next day, as Xerces gives
  every time the same placeholder date: it differs from 00:00:00 and
  comes after 23:59:59 (in enumerations, ranges, fixed values and
  identity constraints), and a default or fixed value of 24:00:00
  becomes 00:00:00 (its canonical form); XML Schema 1.0 makes 24:00:00
  the same time of day as 00:00:00. For `xs:dateTime` both agree:
  T24:00:00 equals 00:00:00 of the next day (no test of the suite covers
  this; in the source code the mark reads `Xerces deviation, not in the
  test suite`).
- `xs:gDay`, `xs:gMonthDay` and `xs:gMonth` values with a time zone are
  moved to UTC on Xerces' placeholder date (2000-01-01), and then only
  their own fields count: the month and day for `gMonthDay` and `gMonth`,
  the day for `gDay`, together with the time of day. So `---01+14:00` (the
  31st at 10:00 UTC) equals `---31-10:00` and `--01-01+14:00` equals
  `--12-31-10:00` and comes after `--06-01Z` (in enumerations, ranges and
  identity constraints). If only one of two values has a time zone, the
  other is moved by +14:00 and -14:00 first; when that is the instance
  value, all its fields count, also the year and month of the bound the
  time zone carried over. XML Schema 1.0 orders these values on one time
  line (no test of the suite covers this; in the source code the mark
  reads `Xerces deviation, not in the test suite`).
- A value that fails a facet other than pattern is still the value of
  identity constraints (a failed list item gives its own value, or that
  of the item before it; a union no member type matches gives that of
  the last member type that had one), so equal invalid values are
  duplicates; XML Schema gives an invalid value no actual value (no test
  of the suite covers this; in the source code the mark reads
  `Xerces deviation, not in the test suite`).
- An attribute matched by an attribute wildcard is a wild ID also when
  its type is a list of ID items or a union with an ID member type, as
  Xerces' notion of an ID type, so a second one is cvc-complex-type.5.1
  and one beside such an attribute use cvc-complex-type.5.2; XML Schema
  1.0 counts only `xs:ID` and types derived from it (no test of the suite
  covers this; in the source code the mark reads `Xerces deviation, not in
  the test suite`).
- `xsi:schemaLocation` and `xsi:noNamespaceSchemaLocation` hints in
  documents are checked against their types (an anyURI and a list of
  anyURI) but never followed: the schema is the one given to the loader, as
  with a preloaded schema in Xerces (the setup of the KoSIT validator), so
  tests that rely on hints fail (`schA1`, `ctL021`, `attgD034`,
  `particlesB013`, ElemDecl `targetNS00101m1_p`,
  `ST_targetNS00101m2_p`).

Differences from Xerces, also on purpose:

- The seconds of dates, times and durations are exact decimals; Xerces
  uses doubles, so values with more than about 15 significant digits may
  compare differently.
- An `xs:ENTITY` value of a document (not a default value of the schema,
  as in Xerces) must name an unparsed entity declared in the
  internal subset of the document's DOCTYPE (also through an internal
  parameter entity); the external subset is never
  read (no DTD processing), so an entity declared only there is reported
  as undeclared, and attribute defaults of the DTD are not added. After
  a reference to an external or undeclared parameter entity the entity
  declarations that follow are not processed unless the document is
  `standalone="yes"` (XML 1.0, 5.1; Xerces reads the external entity
  instead). The internal subset is read when the first ENTITY value is checked: a
  parameter entity that refers to itself raises `xecSyntax`, one that
  nests deeper than 64 levels or expands to more than 1 MiB `xecLimit`.
- The loader checks each schema document against the schema for schemas
  (attributes, their values, children and their order) and the facets of
  each simple type against each other and against its base type (as
  Xerces, also fixed facets), Unique Particle Attribution of content
  models, the rules of element and attribute declarations (value
  constraints, ID types, consistent element types) and of type
  derivations (`final`, the content types of extensions and restrictions,
  the attributes, attribute wildcards and particles of restrictions) and
  of references, imports and redefinitions; schemas that Xerces rejects
  for a schema component constraint it does not check may load (the
  target schemas are valid for Xerces).

## Conformance and tests

- The [W3C XML conformance test suite](https://www.w3.org/XML/Test/) is
  run with `tools/run-xmlconf.py` and cross-checked against Python's expat:
  1965 applicable tests, 1482 pass, 0 unexplained failures; the rest are
  the documented DTD and encoding decisions. The passing tests are a
  baseline (`tests/data/xmlconf-baseline.txt`): one that no longer
  passes fails the run, also when it would fall under one of those
  decisions. Every accepted test document
  is also written back through the writer and through the DOM and must
  read back unchanged.
- The [W3C XPath/XQuery test suite QT3](https://github.com/w3c/qt3tests)
  measures how much of XPath 2.0 the evaluator covers (`tools/run-qt3.py`,
  pinned suite revision): of 15,169 applicable XPath 2.0 cases 15,148
  pass (99.9 %) and 9 more raise an error where one is expected, but
  with another code.
  The passing cases are a baseline: the CI fails if one of them stops
  passing (except `cbcl-count-001`, whose ten million items do not fit
  into a 32-bit process). The evaluator has two finished profiles
  (`TLandrixXmlXPathStaticContext.Profile`): `xppXPath20` (the default)
  follows XPath 2.0 where Saxon, which runs XPath 2.0 rule sets as XPath
  3.1, differs, e.g. `round` with two arguments is an error;
  `xppXPath31` behaves as Saxon in the KoSIT validator (but for the
  differences in the list "XSLT: the specification, not Saxon") and is
  what the Schematron validator uses; it also accepts the XPath 3.0 string
  concatenation operator `||`, which XSLT 2.0 stylesheets run by Saxon
  use. Both profiles have a QT3 baseline; the differences are tested in
  `tests/data/xpath/profiles.txt`. A third profile, `xppXPath40`, is
  experimental: see [XPath 4.0](#xpath-40-experimental). Its test suite is
  that of the [QT4 community group](https://github.com/qt4cg/qt4tests),
  with a baseline too (30,114 of 30,559 applicable cases pass).
  `xppXPath31` grows towards XPath 3.1:
  its QT3 run takes the cases of an XPath 3.1 processor (spec XP20+,
  XP30+, XP31 or XP31+, so the XPath 2.0 only cases drop out; the text
  resources of the catalog are registered); of 21,048 applicable cases
  20,824 pass today. The XPath 3.0 parts it has so far:
  the simple map operator `!` (`E1 ! E2`: `E2` for each item of `E1` as
  the context item, the results in order with duplicates, unlike `/`);
  EQNames (`Q{uri}local`: a name with its namespace URI written out,
  white space in the URI collapsed, `Q{}local` in no namespace) for
  elements and attributes in steps and patterns, also `Q{uri}*`, for
  variables, functions and type names, as Saxon (the namespace of xmlns
  attributes gives XQST0070);
  `let` (a binding is evaluated when its variable is first read, as in
  Saxon: one the result does not use raises no dynamic error; static
  errors such as an unknown variable are reported as always); the
  functions `format-number` (the default decimal format only; pictures
  with an exponent such as `0.00e0` too),
  `format-dateTime`, `format-date` and `format-time`, formatted as Saxon
  HE formats them (in English; the place argument is ignored, so a time
  zone name such as `America/New_York` does not adjust the value, which
  Saxon does); `head`, `tail`, `has-children`, `innermost`,
  `outermost` and `path`; `format-integer` as Saxon HE formats (in
  English whatever the language; digits of any decimal digit family of
  the Unicode 6.2 tables, grouping as XPath 3.1 says, letters, roman
  numerals up to 9999, words, ordinals and the Greek alpha; the other
  format tokens Saxon has sequences of its own for,
  letters other than ASCII below U+1100 such as Cyrillic or Hebrew, kana,
  kanji, circled and a few other numbers, raise an unsupported error; words, letters
  and roman numerals of a value beyond the Int64 range are written as
  digits, where Saxon overflows, and so are the tokens z and Z, which
  repeat the letter, beyond 9999); the functions of the math namespace
  (`math:pi`, `exp`, `exp10`, `log`, `log10`, `pow`, `sqrt`, `sin`,
  `cos`, `tan`, `asin`, `acos`, `atan`, `atan2`), computed with 60
  decimal digits and rounded once, so that every toolchain gives the
  same, correctly rounded double; Saxon takes Java's `Math` functions,
  which may be one unit in the last place off (`math:sin(2.5)` gives
  0.5984721441039565, Saxon 0.5984721441039564), and they are slower
  than native floating point; of XPath 3.1
  `contains-token`, `tokenize` with one
  argument and `sort` (see the function items below); `data` without an
  argument (the context item); the collation
  `html-ascii-case-insensitive` besides the code point collation, as an
  argument (a relative URI is resolved against `BaseUri`) and as the
  `DefaultCollation` of the static context (cases in
  `tests/data/xpath/collations`); the types `xs:dateTimeStamp` and
  `xs:error`, casts to `xs:NMTOKENS`, `xs:IDREFS` and `xs:ENTITIES`, and
  the year 0 of XML Schema 1.1 in dates and their arithmetic (cases in
  `tests/data/xpath/types31`). Of XPath 3.0 also
  `analyze-string`, its groups nested as Saxon nests them (a group
  captured by an earlier repetition stands next to the later one); every
  call makes a new tree, as in Saxon (also a call with constant arguments,
  and a user function, a host function or a function item that makes
  nodes: the evaluator keeps no value of a part of an expression whose
  evaluation made a tree), that the evaluator keeps until it is freed
  (`TreeOfNode` gives the tree of a result node): a result must not
  outlive the evaluator, and an evaluator that calls it for every row of
  a long run keeps all those trees. The same holds for `parse-xml` and
  `parse-xml-fragment`, which parse with this library's reader: the
  string is taken as characters whatever its declaration says, a
  reference to an entity of a DTD is an error (FODC0006; the reader does
  not expand them), an external DTD is not read (Saxon reads it), the
  nesting limit of the reader holds (FOER0000), the result has the
  static base URI of the expression as its base URI (`BaseUri` of the
  static context, see below; in XSLT the module's or the one `xml:base`
  gives); a
  processing instruction `xml-stylesheet` at the start of a fragment is
  kept (Saxon drops it). `serialize` writes its argument as the XSLT
  output does (the same serializer, byte for byte as Saxon): the items
  normalized into a document (atomic values as text, adjacent ones
  separated by a space; a document node by its children; an attribute
  SENR0001), method `xml` without XML declaration unless the parameters
  say otherwise. The parameters are an `output:serialization-parameters`
  element (checked as Saxon checks it: SEPM0017, SEPM0018, SEPM0019,
  XPTY0004, and with some checks of the schema of Serialization 3.1
  appendix B, see the list "XSLT: the specification, not Saxon"), with
  the output properties the XSLT output supports (but `build-tree` and
  `parameter-document`) plus
  `item-separator` and `html-version` (the `html` method writes HTML5
  for 5 and HTML 4 for 4.0 and 4.01, another version is SESU0013, as is
  the number 4.0 in a map (a decimal has no trailing zero, Saxon does the
  same: write 4.01); the `xhtml`
  method writes XHTML5 for 5 and XHTML 1 for another version). The XML `version` of the `xml` and
  `xhtml` methods is 1.0 (another one, 1.1 too, SESU0013; in the map
  form a value that is no VersionNum of XML is SEPM0016). An
  encoding is a name of the schema (element form, SEPM0017) or printable
  ASCII (map, SEPM0016), one the method does not write SESU0007; UTF-16
  only with the `json` and `adaptive` methods (an unsupported error with
  the others). In the
  `xppXPath31` profile the parameters may
  also be a map (F&O 3.1 section 14.7.3): each entry converted to the
  type of its parameter (XPTY0004), a value the serialization rules do
  not allow SEPM0016, the empty sequence the default, other keys
  ignored, `indent` no and `html-version` 5 by default for every
  method (so `xhtml` writes XHTML5 there unless `html-version` is
  another version); and the method
  `json` (Serialization 3.1 section 9, also in the element form) writes
  maps, arrays and atomic values without recursion (any depth), nodes by `json-node-output-method`, with
  `indent`, `allow-duplicate-names`, a character map, the encodings
  UTF-8, UTF-16, US-ASCII, ISO-8859-1, ISO-8859-15 and windows-1252
  (other characters escaped) and
  the normalization forms; doubles as Saxon writes them (`1.0E18` from
  1e18 on, `0.0E0` for zero). With `indent` the line layout follows
  Saxon by the value, not by how Saxon computed it: Saxon writes
  `[1 to count(1), 2]` on several lines and `[head(1 to count(1)), 2]`,
  the same value, on one line, both are on one line here (decided
  2026-12-20; cases in `tests/data/xpath/serializejson/ours.txt`).
  `byte-order-mark` has no effect with the
  `json` method, as in Saxon (`serialize` skips the encoding stage, F&O
  3.1 section 14.7.3; the `xml` method writes U+FEFF, as Saxon; decided
  2026-12-15). An `xs:untypedAtomic` value of `method` or
  `json-node-output-method` is taken as a string, as in Saxon (decided
  2026-12-15; XPath 3.1 section 3.1.5.2 asks for XPTY0117 because the
  type is a union with `xs:QName`). The method `adaptive`
  (Serialization 3.1 section 10, also in the element form) writes maps
  and arrays without recursion (any depth; an element node goes through
  the `xml` method, whose depth the stack limits as there): strings
  quoted with doubled quotation marks, `true()` and `false()`, integers
  and decimals as `fn:string` writes them, doubles in the form `1.0e0`
  (the shortest one that reads back, at least two digits), other atomic
  values as `xs:TYPE("value")` of their primitive type (`xs:duration`
  for its subtypes), `xs:QName` as `Q{uri}local`, arrays `[a,(b,c)]`,
  maps `map{k:v}`, functions `fn:abs#1` and `(anonymous-function)#2`,
  and nodes with the `xml` method (each node a document of its own,
  `indent` as there; `version`, `encoding` and the other `xml` checks
  only when a node is written, for an attribute node too); items separated by a newline unless
  `item-separator` says otherwise; a character map and the normalization
  form apply to strings, characters the encoding lacks are written as
  they are (implementation-defined). `suppress-indentation` (map: a
  sequence of `xs:QName`; element form, `xsl:output` and
  `xsl:result-document`: names separated by white space, a name without
  prefix in the default namespace, `Q{uri}local` too) keeps the `xml`,
  `html` and `xhtml` methods from adding white space inside the named
  elements (html and xhtml: also by local name without regard to case
  when both are in no namespace; html: a name in no namespace also
  matches the element of that name in the XHTML namespace). In XSLT
  `suppress-indentation` is accepted on `xsl:output` and
  `xsl:result-document` whatever the stylesheet's `version`. The XSLT 3.0
  properties of the json and adaptive methods (`allow-duplicate-names`,
  `json-node-output-method`, `item-separator`, `build-tree` as the
  method goes, see the XSLT section), `html-version`, `item-separator`
  with the tree methods and `parameter-document` are accepted too (see
  the XSLT section). Of XPath 3.1 the union type `xs:numeric` (xs:double,
  xs:float, xs:decimal and the types derived from them) in sequence
  types, `cast as`, `castable as` and its constructor function: a
  number keeps its type, anything else is cast to xs:double (FORG0001
  if it cannot be); in a declared type an untyped value becomes an
  xs:double. Sequence types of XPath 3.1: `function(*)`,
  `function(T, ...) as R`, `map(*)`, `map(K, V)`, `array(*)`,
  `array(T)` and parenthesized item types (the parts of a parsed type:
  `LandrixXmlXPathTypePartCount`, `LandrixXmlXPathTypePart`); how maps
  and arrays match them is described with maps and arrays below.
  Function items of XPath 3.0, so far named function references
  (`abs#1`, `fn:concat#3`, `Q{uri}local#2`, `xs:integer#1`, a user
  function of the static context), inline functions
  (`function($a as xs:integer, $b) as xs:integer { $a + $b }`, see
  below) and dynamic function calls
  (`$f(-3)`, `(abs#1)(-3)`, `abs#1(-3)[1]`), with `function-name` and
  `function-arity`, partial function application (`substring(?, 2)`,
  see below), the arrow operator (`$s => upper-case()`) and the
  higher-order functions `for-each`, `filter`, `fold-left`, `fold-right`,
  `for-each-pair`, `sort`, `apply` and `function-lookup` (see below).
  A reference to a function that depends on the focus (`position#0`,
  `name#0`, `lang#1`) takes the focus when it is evaluated, as F&O 3.1
  says; an absent focus fails when the item is called (XPDY0002). The
  arity of a reference may be any 32-bit integer (`concat#123456`; a
  larger literal raises FOAR0002). A function item has the item kind `xikFunction`
  (`LandrixXmlXPathFunctionItemKinds`): it is no atomic value and has no
  string value (FOTY0014: `TLandrixXmlXPathResult.StringValueUtf8`), no
  typed value (FOTY0013, also as simple content: `EvaluateString`,
  `xsl:value-of`, attribute value templates, the content of
  `xsl:attribute`, sort and grouping keys, `xsl:key`; in the content of
  an element or a temporary tree XSLT raises XTDE0450, as Saxon),
  no effective boolean
  value (FORG0006: `AsBoolean`) and cannot be serialized (SENR0001);
  `TypeName` gives `function(*)`. A reference to a built-in function
  that depends on neither the focus nor the dynamic context (`abs#1`;
  also those that depend on the static context only, such as
  `xs:QName#1`, `contains#2` and `default-collation#0`) stays valid
  after its expression and its evaluator are freed. One that took the
  focus or depends on the dynamic context (`name#0`,
  `current-dateTime#0`, `implicit-timezone#0`, `doc#1`, `deep-equal#2`
  with the implicit time zone of its comparisons) belongs to the
  evaluator that made it: FOER0000 in another one and once
  `ImplicitTimeZone`, `CurrentDateTime`, `AddDocument`,
  `AddTextResource` or `ClearCache` changed it. One of a user function
  belongs to the evaluator too and raises FOER0000 once its definition
  is no longer in `Functions` (a freed definition is told from a new one
  by its `Serial`).
  `current#0` (the built-in of XPath and Schematron, and the XSLT
  function) can be referred to, but has no current item when it is
  called: XTDE1360, as Saxon gives for XSLT (a Schematron schema with
  the query binding xslt2 runs as XSLT there); such an item belongs to
  no evaluator. A static call `current()` is unchanged, and a
  Schematron rule context may contain `current#0` (it is no use of
  `current()`, which a rule context does not support). A dynamic call of an
  XSLT stylesheet function converts its arguments as XPath 2.0 does,
  also in a backwards compatible stylesheet. A function item sees no
  addition of XSLT to the dynamic context when it is called:
  `current-group#0` and `current-grouping-key#0` raise XTDE1061 and
  XTDE1071 then (the reference itself is no error), and `regex-group#1`
  converts its argument and gives the empty string. The other XSLT functions (`doc`,
  `doc-available`, `document`, `key`, `format-number`, `unparsed-text`
  and the rest) convert their arguments to their signature as XPath 2.0
  does in a static call outside backwards compatible processing, in a
  dynamic call and in a partial application alike: `doc(42)`,
  `doc#1(42)` and `doc(?)(42)` raise XPTY0004, an untyped value or an
  `xs:anyURI` is taken (as Saxon). `format-number` takes the empty
  sequence as the name of the unnamed decimal format (as Saxon).
  An inline function `function($a as T, $b) as R { body }` (types
  optional: `item()*`; a parameter declared twice raises XQST0039; an
  empty body `{}` returns the empty sequence) takes the values of the
  variables of its surroundings that the body uses when the function
  item is created, also global variables and XSLT variables (so an
  error of such a variable is raised there, as in Saxon, even if the
  function is never called; two items made in the iterations of a loop
  keep their own values). In the body the focus is absent (XPDY0002 for
  `.`, `position()`, a step without a context), and in XSLT `current()`
  raises XTDE1360, `current-group()` XTDE1061, `current-grouping-key()`
  XTDE1071, and `regex-group()` gives the empty string, as in Saxon.
  The arguments are converted to the declared parameter types and the
  result to the declared result type (XPTY0004 as for a user function);
  a parameter of a typed function type (`$a as function() as
  xs:integer`) takes a function item of the same arity through function
  coercion (below); one with another number of parameters raises
  XPTY0004. Each call counts against
  `MaxDepth` and the stack budget like a user function call, so a
  function that calls itself through a parameter stops cleanly
  (FOER0000). `function-name` of an inline function is the empty
  sequence. An inline function item stays valid after its expression
  and its evaluator are freed, unless it took nodes (from its
  variables) or its body refers to a user function or to
  `implicit-timezone`, `current-dateTime`, `current-date`,
  `current-time` or `random-number-generator` (a call or a reference):
  then it belongs to
  the evaluator that made it, as a function reference does (FOER0000
  in another evaluator; with nodes also after `ClearCache` and the other
  changes of the dynamic context listed above). A function item among
  its variables keeps its own binding: a captured `implicit-timezone#0`
  still raises FOER0000 when the inline function calls it in another
  evaluator. The dynamic context of
  the body (current date and time, implicit time zone, documents) is
  that of the evaluator that calls it; for a body that reads the clock
  or the implicit time zone that is the evaluator that made it (the
  implicit time zone of comparisons in a body without those calls is
  the caller's). In XSLT the braces of an inline
  function inside an attribute value template are fine
  (`a="{function() {1}()}"`).
  `instance of function(*)` and a declared type `function(*)` take every
  function item, and a function type with another number of parameters
  does not (false, XPTY0004). A function item is an instance of a typed
  function test (`function(xs:string) as xs:integer`) when its
  signature is a subtype of the test (XPath 3.1 section 3.7.2): the same
  arity, each parameter type of the test within the function's
  parameter type, and the function's result type within the test's
  (sequence types, atomic types by derivation, node tests and function
  tests in their parameters and results compared the same way). The
  signature of a function item is its declared one: for a built-in
  function the generated signature below, with the types Saxon gives
  where they differ (`fn:sum#1` returns `xs:anyAtomicType?`, `fn:error`
  `item()?`, `fn:analyze-string` `element()`, `xs:numeric#1`
  `xs:anyAtomicType*`; the second parameter of `math:pow` is
  `xs:double`, the position and length of `fn:substring` and
  `fn:subsequence` are `xs:numeric` (the length of `substring#3`
  `xs:numeric?`), the collation of `fn:deep-equal#3` is `xs:string?`
  (an empty one is the default collation, also in a static call);
  cases in `tests/data/xpath/functiontypes`); for a user function its
  `ParamTypes` and `ResultType` (`item()*` where none is declared); for
  an inline function its declared types (`item()*` where none); for an
  XSLT function the signature of XSLT 3.0, for a stylesheet function its
  `as` attributes. Function coercion (XPath 3.1 section 3.1.5.3): where
  a declared type is a typed function test (a parameter of an inline or
  user function, the `as` of an XSLT variable, parameter, template or
  stylesheet function), a function item of the same arity whose
  signature is not within the test is wrapped. The wrapper has the test
  as its signature (`instance of` sees the test's types) and the
  original's name and arity; its call converts the arguments to the
  test's parameter types, calls the original and converts the result to
  the test's result type, so a value that does not match raises
  XPTY0004 when it is called, not when it is converted. A function item
  whose signature is within the test stays as it is (as Saxon: an
  `xs:untypedAtomic` argument reaches an untyped inline function
  unconverted), so a wrapper converted again to its own type or a wider
  one gets no second wrapper. A wrapper is no level of `MaxDepth`, but at
  most twice `MaxDepth` such calls may be nested, and the stack budget
  counts, so a long chain of wrappers stops cleanly (FOER0000). The number of items is checked
  first: two function items for a declared type of one item are a type
  error of the declaration (XTTE0570 for an XSLT variable), as Saxon. A
  function item of another arity raises XPTY0004, in XSLT also where
  the declaration has a code of its own (XTTE0570, XTTE0590, XTTE0600,
  XTTE0505, XTTE0780), as Saxon. A wrapper belongs to the evaluator the
  original belongs to. Map and array types in the parameters and
  results of function types are compared by the rules of maps and
  arrays below.
  Partial function application (XPath 3.1 section 3.1.5.4): a static
  or dynamic call with the placeholder `?` for some arguments
  (`substring(?, 2, ?)`, `$f(1, ?)`, `f:add(?, 10)` of an XSLT
  stylesheet function) gives a function item instead of calling the
  function. Its arity is the number of placeholders, it has no name
  (`function-name` gives the empty sequence), and its signature is that
  of the function at the placeholders, with the function's result
  type. The other arguments are evaluated and converted to the
  function's parameter types when the partial application is
  evaluated, with the error of the conversion there (XPTY0004,
  FOTY0013, FORG0001, ...), not when it is called; the arguments of a
  call are converted to the parameter types of the partial
  application. A
  dynamic call with another number of arguments than the arity of the
  function raises XPTY0004, a static one XPST0017. A partial
  application of a focus-dependent function (`lang(?)`) uses the focus
  of the partial application, as for a function reference (F&O 3.1
  section 1.7.4; Saxon differs, see
  [XSLT: the specification, not Saxon](#xslt-the-specification-not-saxon)). The item belongs to the evaluator of its function;
  if a fixed argument holds nodes, to the evaluator that made it
  (FOER0000 in another one, as above). At most twice `MaxDepth` such
  calls may be nested, and the stack budget counts, so a long chain of
  partial applications stops cleanly (FOER0000). The arrow operator (XPath 3.1
  section 3.21) `E => f(a)`, `E => $f(a)` and `E => (expr)(a)` calls
  the function with `E` as its first argument; it binds tighter than
  the arithmetic operators and looser than unary minus (`-1 => abs()`
  is 1), and may be chained (`(1 to 3) => sum() => string()`); a
  wildcard is no function name there (`1 => fn:*()` is XPST0003).
  Neither exists in the `xppXPath20` profile (XPST0003).
  Maps and arrays (XPath 3.1 sections 3.11.1 and 3.11.2, not in the
  `xppXPath20` profile): the map constructor `map { 'a' : 1, 2 : (3, 4) }` (each
  key atomized to one atomic value, XPTY0004 otherwise; a key twice is
  XQDY0137, the keys compared as op:same-key), the square array
  constructor `[1, (2, 3), ()]` (one member per expression) and the curly
  one `array { 1 to 3 }` (one member per item). `map` and `array` are
  reserved function names: `map(1)` is XPST0003, as Saxon. The lookup
  operator (section 3.11.3) `E?K` and the unary `?K` (on the context
  item, e.g. in a predicate `[?1 = 3]`) take a name (a string key), an
  integer, a parenthesized expression (evaluated in the focus of the
  lookup, every atomized value a key) or `*` (all values of a map in its
  order, all members of an array); on an array a key must be an integer
  (an `xs:untypedAtomic` is cast; XPTY0004 otherwise, FOAY0001 outside
  the array), on a sequence it applies to each item, on anything else it
  raises XPTY0004. A `?` followed by `,` or `)` in an argument list is a
  placeholder. As Saxon, a lookup may also follow an axis step (`r?a`,
  XPTY0004 unless the step is empty). `?*` and every other walk over a
  map give its entries in insertion order in this library (a replaced
  value keeps its place); XPath 3.1 leaves that order unspecified. A
  map or array can also be partially applied (`[7](?)`, a function of
  one argument). In XPath 1.0 compatibility mode a dynamic call of a map
  or array takes the first item of its argument, as Saxon
  (`[11, 22]((1, 2))` is 11), and so does a key of a map constructor
  (`map{(1, 2): 0}?1` is 0); a map or array wrapped by function
  coercion takes exactly one item there too (XPTY0004, as Saxon).
  Sequence types with maps and arrays (XPath 3.1 sections 2.5.5.7 to
  2.5.5.9, in `instance of`, `treat as` and every declared type): a map
  is an instance of `map(*)`, of `map(K, V)` when every key is an
  instance of `K` and every value of `V` (the empty map of every map
  type), and of a function test `function(P) as R` when `P` is within
  `xs:anyAtomicType` and the empty sequence and every value match `R`
  (its signature is `function(xs:anyAtomicType) as V?`); an array is an
  instance of `array(*)`, of `array(X)` when every member matches `X`,
  and of `function(P) as R` when `P` is within `xs:integer` and every
  member matches `R`. Nothing is converted on the way: a declared
  `map(xs:string, xs:double)` does not promote an `xs:integer` value
  nor cast an `xs:untypedAtomic` one (XPTY0004, as Saxon). A map or
  array for a typed function test of one parameter that it does not
  match is wrapped by function coercion (its calls convert the key and
  the result; the wrapper is no map or array any more); one that matches
  stays the map or array it is, as Saxon (XPath 3.1 wraps every one).
  The subtype rules of section 2.5.6.2 compare declared types:
  `map(K1, V1)` within `map(K2, V2)` when `K1` is within `K2` and `V1`
  within `V2`, `array(X)` within `array(Y)` when `X` is within `Y`,
  every `map(K, V)` within `map(*)`, every `array(X)` within `array(*)`,
  both within `function(*)` and through their signatures within
  function tests; `map(*)` counts as `map(xs:anyAtomicType,
  item()*)` and `array(*)` as `array(item()*)` both ways, as Saxon
  (section 2.5.6.2 has no rule for that). The check reads values only as deep as the
  type goes (`array(array(*))` looks at two levels of an array nested
  100,000 times), and each level counts against `MaxDepth` and the stack
  budget, so a type nested deeper than `MaxDepth` stops cleanly
  (FOER0000). `instance of` and `treat as` evaluate their operand, a
  map or array constructor too, so an error in it is raised
  (`[error()] instance of array(*)` is FOER0000; XPath 3.1 section 2.3.4
  would also allow deciding from the constructor alone). A shared map or
  array (the same value as several members or items) that matches is
  read once per type within one test, so nesting shared values does not
  multiply the work; one that does not match may be read again.
  The functions of the map namespace (F&O 3.1 section 17.1, namespace
  `http://www.w3.org/2005/xpath-functions/map`, bound to a prefix as
  every namespace; XSLT and Schematron take the prefix of the document):
  `map:merge` with the option `duplicates`, its value converted to one
  `xs:string` by the function conversion rules (so atomized: a map or
  function item raises FOTY0013, see the list below; anything but one
  string XPTY0004): `reject` raises FOJS0003, `use-first` and `use-any`
  keep the first value, `use-last` the last one, `combine` joins the
  values in order, another string raises FOJS0005 (also when no key
  repeats); other options are ignored;
  `map:size`, `map:keys`, `map:contains`, `map:get`, `map:find` (every
  value of the key in maps and arrays nested in the argument, at any
  depth, as an array: of a map the value of the key and what it holds
  first, then what the other values hold; a value shared within the
  argument is searched once), `map:put`, `map:remove` (every key of a
  sequence), `map:entry` and `map:for-each`. A map is never changed:
  `map:put` and `map:remove` give a new map that shares the unchanged
  entries with the old one, and `map:merge` of many maps builds its
  result once, or adds a few entries to a large first or last map, so a
  map of 100,000 entries built in `fold-left` by `map:put` or
  `map:merge((map:entry($k, $v), $m))`, or by one `map:merge`, takes
  linear time. In this library's
  order of entries `map:put` of an existing key keeps its place, a new
  key comes last, and `map:merge` keeps the place where a key occurs
  first.
  The functions of the array namespace (F&O 3.1 section 17.3, namespace
  `http://www.w3.org/2005/xpath-functions/array`, bound to a prefix in
  the same way): `array:size`, `array:get`, `array:put`, `array:append`,
  `array:subarray` (two or three arguments), `array:remove` (a sequence
  of positions, in any order, duplicates once), `array:insert-before`,
  `array:head`, `array:tail`, `array:reverse`, `array:join`,
  `array:flatten` (at any depth, without recursion; an array shared
  within the argument is read once, as in atomization), `array:for-each`,
  `array:filter` (the callback's result converted to one `xs:boolean`
  by the function conversion rules: an `xs:untypedAtomic` is cast, so
  `'true'` is true and `'yes'` raises FORG0001; anything but one boolean
  XPTY0004), `array:fold-left`, `array:fold-right`,
  `array:for-each-pair` and `array:sort` (the rules of `sort` above). A
  position outside the array raises FOAY0001, a negative length of
  `array:subarray` FOAY0002. An array is never changed: an array built
  with up to 32 members (and 64 items) is stored flat, a larger one in a
  persistent vector of 32-way nodes (`array:put` keeps the form of the
  array it changes), so `array:put`, `array:append` and
  the removal or insertion near the end copy one path of the vector,
  and `array:subarray`, `array:tail` and `array:remove` at the start or
  the end share the vector (a part of less than a quarter of a large
  array is copied, so it does not keep the whole array alive; so is the
  result of changes near the end that leave less than a quarter). An
  insertion or removal in the middle and `array:join` (unless the first
  array ends its vector or the others have at most 32 members together)
  build the result again from the member
  references (linear in the number of members, the members themselves
  are shared). An array of 100,000 members built by `array:append` in
  `fold-left` takes linear time.
  The higher-order functions (F&O 3.1 section 16.2) convert their
  arguments to the declared types, so a callback goes through function
  coercion (`for-each`: `function(item()) as item()*`; `filter`:
  `function(item()) as xs:boolean`, so a callback that returns another
  value raises XPTY0004 when it is called, and an `xs:untypedAtomic` is
  cast; one of another arity raises XPTY0004). Every call of a user or
  inline function as a callback counts against `MaxDepth` and the stack
  budget and follows the rules of a
  dynamic call (FOER0000 for a callback that belongs to another
  evaluator); the items are visited in a loop, so a fold over a million
  items needs no stack per item (`fold-right` runs from the end), and an
  error of a callback ends the call. `sort` orders by the atomized items
  or the keys of its key function, item by item as F&O 3.1 says
  (`xs:untypedAtomic` as `xs:string`, NaN before every other value, a
  shorter key first, XPTY0004 for keys that cannot be compared), stable.
  `function-lookup` gives the function of that name and arity
  as a named function reference would (a user or host function of the
  static context first, also an XSLT function, then a built-in of the
  profile), made in the focus of the call, or the empty sequence; an
  arity beyond the 32-bit integers gives the empty sequence. A call of
  one of these functions is never kept for another evaluation (it is
  treated as a dynamic call); a `function-lookup` call counts as a use of
  `position()` and `last()`, and an inline function that calls it
  belongs to its evaluator as one that calls a user function. In a
  pattern, a predicate with `function-lookup` after a predicate that
  failed on a node keeps only the nodes before that one, as Saxon does
  (whatever it looks up). In XPath 1.0 compatibility mode a static call
  takes the first item for a parameter of one item. Schematron rules may
  use `function-lookup` only in a call whose name is a literal
  (`xs:QName('...')` or `QName('...', '...')`, resolved as the call
  resolves it) of a rule function or of a built-in other than
  `document()` and `function-lookup()`.
  Text resources and JSON (F&O 3.1 sections 14.6 and 17.5, not in
  the `xppXPath20` profile): `unparsed-text`, `unparsed-text-lines` (lines end at CR LF, CR
  or LF; one at the end ends the last line) and `unparsed-text-available`
  with one or two arguments, `parse-json` and `json-doc` with one or two.
  The evaluator never reads a file or the network: a text resource comes
  from its catalog, filled by
  `AddTextResource(Uri, Bytes, Encoding = '')` with the raw bytes under
  the URI as the expression writes it, a relative one resolved against
  `TLandrixXmlXPathStaticContext.BaseUri` if that is set (the last
  call for a URI wins; Encoding is the encoding the resource is known to
  have, such as the charset of a media type). A URI that is not in the
  catalog, or has a fragment, a space or a control character or is no
  valid URI (as `resolve-uri` takes it), raises FOUT1170, as in XSLT; a
  query is part of the URI. The decoding (F&O 3.1 section 14.6.1): the encoding of
  the resource, else the encoding argument (which is also checked when
  the resource has one), else a byte order mark (UTF-8, UTF-16; for
  `json-doc` also UTF-32 and, without one, the zero bytes of the first
  characters), else UTF-8. Encodings: UTF-8, UTF-16, UTF-16LE, UTF-16BE,
  UTF-32, UTF-32LE, UTF-32BE, ISO-8859-1, ISO-8859-15, Windows-1252 and
  US-ASCII and the aliases Saxon takes
  for them (such as `utf8`, `utf16`, `utf32`, `latin1`, `iso8859-1`,
  `l1`, `ISO_8859_1`, `cp1252`, `latin9`, `ascii`, `UnicodeBigUnmarked`;
  the list is in `TextEncodingByName`, cases in
  `tests/data/xpath/json/c.txt` and
  `tests/data/xslt/unparsed-text-encodings`; case ignored, not trimmed); any other name raises FOUT1190, as do bytes
  that are not in an encoding given and a character that is no XML
  character; bytes that are not in the encoding found raise FOUT1200.
  `json-doc` leaves a character that is no XML character to the parser:
  U+0000 to U+001F raise FOJS0001 (also after a backslash), U+FFFE and
  U+FFFF in a string are handled as their escapes. `unparsed-text-available` is true
  exactly where `unparsed-text` returns a string. `parse-json` reads RFC
  7159 JSON with one tokenizer without recursion (a nesting of 100,000
  levels is read like any other; the work is linear in the text): an
  object becomes a map, an array an array, a number an `xs:double`
  (beyond its range INF or 0), `true`/`false` an `xs:boolean`, `null`
  the empty sequence; one byte order mark at the start is skipped; an
  error raises FOJS0001 with the character position. The options:
  `liberal` (a trailing comma, numbers with leading zeros, a `+`, a
  missing integer or fraction part, unknown escapes as the character,
  unquoted keys of ASCII letters, digits, `_`, `-` and `.` that start
  with a letter or `_`, and of characters of XML names below U+10000
  anywhere, but not `true`, `false` and `null`), `duplicates` (`use-first`, the default, `use-last` or
  `reject`: FOJS0003), `escape` (special characters written as JSON
  escapes) and `fallback` (a function called with the six-character
  escape of a character that is no XML character, U+FFFD replaces it
  without one); other keys are ignored, a wrong value raises FOJS0005
  (`escape` true with `fallback`, an unknown `duplicates`) or XPTY0004 (a
  wrong type). `json-doc` reads the resource as `unparsed-text` does and
  parses it as `parse-json` (with the differences from Saxon listed in
  [XSLT: the specification, not Saxon](#xslt-the-specification-not-saxon)).
  `json-to-xml` with one or two arguments reads JSON with the same
  tokenizer and options (`duplicates` is `retain`, the default, `reject`
  or `use-first`; `validate` true raises FOJS0004, as no schema is
  imported) into a new document of the XML representation of F&O 3.1
  section 17.4.2 (the default namespace on the outermost element; the
  static base URI of the expression is the base URI of the document, as
  for `parse-xml`). As with `parse-xml`, each result is a
  new tree that the evaluator keeps until it is freed (`ClearCache` does
  not free it): an evaluator reused for many calls keeps them all.
  `xml-to-json` with one or two arguments (the option `indent`) writes a
  document node or element of that representation as JSON: anything that
  is not valid against its schema raises FOJS0006, an escape that is not
  valid in a string or key marked as escaped FOJS0007; `/` is written as
  `\/` in every string and key (as Saxon does; F&O 3.1 names it for
  strings and keys marked as escaped only), the other special characters
  as `\"`, `\\`, `\b`, `\f`, `\n`, `\r`, `\t` or `\uXXXX`, numbers as
  `xs:double` in its canonical form; with `indent` the layout is the one
  Saxon writes. Both walk without recursion, so a nesting of 100,000
  levels and 100,000 keys take linear time; a tree that deep cannot be
  serialized or copied in XSLT (the depth limit of the serializer and of
  copying a tree in XSLT raises FOER0000), and indenting it would need
  gigabytes of spaces.
  `random-number-generator` with no argument or a seed (any atomic
  value; the empty sequence counts as none) returns the map of F&O 3.1
  section 4.9.1: `number` (an `xs:double` from 0 up to 1, 53 random
  bits), `next` (a function without arguments that returns the next
  generator) and `permute` (a function that returns its argument
  sequence in a random order, the items themselves, so nodes keep their
  identity). The numbers come from `xoshiro128**` seeded with a hash of
  the seed's exact type and its value, in integer arithmetic only: a
  seed gives the same numbers and permutations on every compiler, target
  and run (a seed without a time zone only with the same implicit time
  zone), and identical seeds (F&O 3.1
  section 1.7.4: the same type, equal by `eq`) give the same generator:
  `-0e0` and `0e0`, two QNames with the same namespace URI and local
  name but other prefixes, two dates or times with time zones at the
  same instant (`12:00:00Z` and `13:00:00+01:00`); one without a time
  zone is taken in the implicit time zone, as `eq` compares it (with
  UTC, `12:00:00` and `12:00:00Z` are one seed). `1` and `1.0` are two seeds
  (two types). Some distinct seeds share a generator, as F&O allows: an
  `xs:time` counts by its time of day in UTC, so `23:00:00-05:00` and
  `04:00:00Z` are one seed. F&O leaves the numbers to the implementation. Without a
  seed the seed is the instant of `current-dateTime()`: it stays the
  same for an evaluator until `CurrentDateTime` is set or cleared (or
  `ImplicitTimeZone` is set while the clock has no time zone, such as
  the system clock read by default), so every call in that time gives
  the same generator, as F&O 3.1 asks within one execution; set
  `CurrentDateTime` for repeatable numbers. As an empty seed reads the
  clock and a seed without a time zone the implicit time zone, both
  forms depend on the dynamic context: `random-number-generator#0` and
  `#1` (also from `function-lookup`) and every inline function that
  calls `random-number-generator` are bound to their evaluator as
  `current-dateTime#0` is (FOER0000 in another one). `permute` takes
  linear time (100,000 items are tested), and `next` makes the new
  generator without keeping the old one (a chain of 100,000 steps is
  tested); a call of `next` or `permute` counts towards `MaxStackBytes` as other
  calls of function items. The generator and
  its functions belong to no evaluator. Not for cryptographic use.
  `apply` calls a function item with the members of an array as its
  arguments (FOAP0001 if their number is not its arity). `nilled()` and
  `document-uri()` without an argument take the context item.
  `default-language()` is always `en`: the library reads no locale (the
  value is implementation-defined). `environment-variable()` returns
  the empty sequence for every name and
  `available-environment-variables()` no name: a document or stylesheet
  never sees the environment of the process (F&O 3.1 leaves the set
  of variables to the implementation).
  `uri-collection()` fails as `collection()` does, as there are no
  collections (FODC0002, FODC0004 for an invalid URI).
  `element-with-id()` is `id()`: the trees have no type annotations, so
  the IDs are the `xml:id` attributes. `collation-key()` gives the UTF-8
  form of the string (for `html-ascii-case-insensitive` with the ASCII
  letters in upper case, in `xppXPath40` in lower case, for
  `unicode-case-insensitive` in lower case) as `xs:base64Binary`, so keys are equal for equal
  strings and compare as the strings do (the value itself is
  implementation-dependent). `parse-ietf-date()` reads the grammar of
  F&O 3.1 section 9.9.1 (day and month names in any case, years of two
  or four digits, the time zone names UT, UTC, GMT, EST, EDT, CST, CDT,
  MST, MDT, PST and PDT, offsets, `24:00:00`; FORG0010 otherwise) and
  keeps every fraction digit of the seconds, as `xs:dateTime` does. An
  offset may end with its colon (`+01:`, as the grammar says). Cases:
  `tests/data/xpath/functions31`; two differences from Saxon are in the
  list "XSLT: the specification, not Saxon".
  The declared signatures of the built-in functions (parameter names and
  types, result type, the properties of F&O 3.1 section 1.7.4, the
  profiles that have the form), generated from the function catalog of
  F&O 3.1 with the XPath 2.0 forms where they differ, and from that of
  F&O 4.0 for the functions new there, each in its longest form, and for
  the longer forms of `round`, `path`, `doc`, `doc-available`,
  `parse-xml`, `parse-xml-fragment`, `map:get` and `array:get`:
  `LandrixXmlXPathSignatureCount`, `LandrixXmlXPathSignatureAt`,
  `LandrixXmlXPathFindSignature`.
  The static context's
  `DefaultElementNamespace` (default '') is the default element/type
  namespace of XPath 2.0: unprefixed element names in name tests (not on
  the attribute axis), `element()` and atomic type names are in it (a
  string cast to `xs:QName` is not, as in Saxon, but it is in
  `xppXPath40`).
  `BaseUri` (default '': none) is the static base URI, an absolute URI
  (not checked: with a relative one, `resolve-uri` of a relative
  reference raises FORG0002):
  `static-base-uri()` returns it (`()` without one), `resolve-uri` with
  one argument resolves against it (FONS0005 without one), and the
  documents of `parse-xml`, `parse-xml-fragment` and `json-to-xml` have
  it as their base URI. It is bound when an expression is compiled: a
  change applies to the expressions compiled afterwards, and a function
  item keeps the one of the expression that made it (a reference, a
  partial application, an inline function, an item `function-lookup`
  returns), in whatever expression or evaluator it is called. The XSLT
  units set it for each expression: the module's URI with the
  `xml:base` attributes around it applied.
  `XPath10Compatible` (default `False`) switches on XPath 1.0
  compatibility mode, as XSLT uses it for stylesheets with a version below
  2.0: a function argument of a single-item type takes the first item, an
  `xs:string` argument its string value ('' for an empty selection) and a
  numeric one `fn:number` of it; arithmetic takes the first item of each
  operand as `xs:double` (NaN for the empty sequence; dates, durations and
  `xs:anyURI` stay as they are), and unary minus makes any value a number
  (NaN for a date); general comparisons convert a side to a boolean when
  the other is a single boolean, compare numbers with `<`, `<=`, `>`,
  `>=`, compare strings when one value is a string or both are untyped,
  and treat values that cannot be compared as unequal (except dates and
  times, which stay a type error). Arguments of user functions follow the
  caller's mode: the first item for a single-item type, `fn:number` for
  `xs:double` and `xs:numeric` (not for the other numeric types) and the string value for
  `xs:string` (a value of a string type stays as it is). All as in Saxon
  (except that a literal `()` is converted too, which Saxon leaves empty);
  tested against it in `tests/data/xpath/compat10.txt`. The conversions
  of `=` and `!=` are the same in both profiles: also with `xppXPath20`
  a string beside a date is compared as a string, where the text of
  XPath 2.0 has a type error (`XPTY0004`); Saxon follows XPath 3.1 there.
- The [KoSIT XRechnung test suite](https://github.com/itplr-kosit/xrechnung-testsuite)
  (`tools/run-kosit-suite.py`, pinned release 2026-08-31 with the
  matching KoSIT validator configuration): all 86 invoices are validated
  with the UBL or CII XML schema and the EN16931 and XRechnung rule sets
  of the scenario the KoSIT validator chooses. The schema verdict with
  error codes and positions is the KoSIT validator's, and fired rules,
  failed asserts, reports, messages and locations match Saxon with the
  validator's XSLT line by line, for all 86 invoices. All of them are
  schema-valid, so schema errors are not exercised here; the W3C XML
  Schema Test Suite below covers them. The full KoSIT
  report (assessment, custom levels) is not part of this library, but
  its report stylesheet runs with the XSLT units:
  `tools/xslt-crosscheck.py` lets the KoSIT validator write the report
  input of each of the 86 invoices and compares the report the XSLT
  units write with Saxon's, byte for byte, and does the same for both
  stages of the XRechnung visualization (pinned release 2026-12-03):
  all 3 x 86 outputs are equal (32 HTML outputs up to the values of
  `generate-id()`, which are implementation-dependent). With `--config bis` and
  `--config zugferd` it checks the report stylesheets (each with its
  own `default-report.xsl`) of the Peppol BIS 3.0.21 configuration on
  the 10 Peppol examples (release 3.1.0) and of the ZUGFeRD 2.6 configuration on the
  41 CII invoices of the KoSIT suite, given the ZUGFeRD profiles EN16931
  and Extended in turn; every configuration also gets a
  document with a schema error, one that is not well-formed (a
  processing error) and one no scenario matches: all equal. It needs
  Java and the validator jar.
- `tools/rules-crosscheck.py` runs the business rules of other invoice
  and order formats, compiled Schematron collected by
  [phive-rules](https://github.com/phax/phive-rules) (pinned commit,
  downloaded and not part of this repository), on the sample documents
  that come with them, with Saxon and with the XSLT units: Peppol (also
  PINT and national rules), EN 16931, ZUGFeRD and Factur-X, XRechnung,
  EHF, CIUS-RO, CIUS-PT, NLCIUS, OIOUBL, ZATCA and others, 553
  stylesheets with up to 12 documents each. Of 5,819 runs 5,799 give
  the same output byte for byte and the other 20 end with the same error
  code.
- The XSLT cases in `tests/data/xslt` hold the output (or the error
  code) of Saxon HE for each stylesheet, generated with
  `tools/gen-xslt-testdata.py` (a case that starts with an initial
  function, initial template parameters or a match selection, given in
  its `NAME.invoke`, through Saxon's s9api with
  `tools/XsltInvokeOracle.java`), and are compared byte for byte.
- Every tool that writes or compares reference data with Saxon checks
  the jar it is given against `tests/data/saxon-oracle.txt` (Saxon HE
  12.9, by SHA-256), so data from another Saxon is not mixed in by
  accident.
- The [W3C XSLT test suite](https://github.com/w3c/xslt30-test)
  (`tools/run-xslt-tests.py`, pinned revision) measures how much of
  XSLT 3.0 the XSLT units cover: of its 14,601 cases 7,861 are
  applicable. 1,119 cases are left out because the suite marks them as
  cases for older processors only (`spec` is `XSLT10`, `XSLT20` or both; 987 of them
  are the set `regex-syntax-xslt20`, whose XSLT 3.0 version
  `regex-syntax` runs): this is an XSLT 3.0 processor for every
  stylesheet, and the suite does not mean these cases for one. Applicable
  are the other
  cases without a feature the catalog names that this
  library does not support (schema awareness, streaming,
  DTDs and the like) and without what the harness
  cannot set up yet (an output file or a result variable;
  a case that needs `on-multiple-match="recover"` runs, as Saxon takes
  the last matching rule; a case without a source document, an initial
  template or mode, an initial function and a match selection starts
  with the template `xsl:initial-template`, as an XSLT 3.0 processor
  does it, also in an XSLT 1.0 or 2.0 case; static parameters are set before the
  stylesheet is loaded; assertions are enabled for the cases that need
  them, `xsl:evaluate` is allowed unless the case says it is not; library packages go into a package library, and a case that
  needs another choice among versions than the highest is left out; so is
  `date-018`, which expects 2026-12-23 to lie in the future).
  7,695 of them pass and 15 more raise an error where one is expected,
  but with another code. 49 use an instruction or option that is not
  supported and are rejected as
  such, and 24 expect a result the harness cannot check (an assertion on
  messages or warnings, or on the type of a result of another entry point
  than an initial function, which are not run). The other 78 fail: 7 call
  `fn:transform`, 50 give another result than the expected one (22 of
  the failing cases are in the set `regex-classes`), and the rest raise
  an error where none is expected (a DTD entity, for
  example) or none where one is. The assertions on the raw
  result of an initial function (`assert-eq`, `assert-count`,
  `assert-deep-eq`, `assert-type`) are checked with `TransformToRaw`. The test set `unicode-90` is left out: its cases never pass
  the parameter the stylesheet needs. The passing cases are a baseline
  for the CI.
- The [W3C XML Schema Test Suite](https://github.com/w3c/xsdtests)
  (`tools/run-xsts.py`, pinned revision) checks the XML Schema
  validation: of its 39,336 applicable XSD 1.0 tests (schemas that must
  load or be rejected, documents that must be valid or invalid) 39,218
  pass and none uses a construct this library does not support (such a
  construct, a selector with an attribute step before its last step, is
  reported as unsupported, never accepted silently). Of the 118 failures,
  114 are the cases of the list above, where the result of Xerces is
  given on purpose; 3 are XML 1.1 documents, read with the rules of
  XML 1.0 (`xv003`, `xv006`, `xv008`); and one has a schema whose
  verdict the suite itself disputes (`ste110`, a circular union, which
  XML Schema 1.0 and Xerces reject). The passing tests are a baseline
  for the CI.
- The XML Schema reference data (simple types, validator cases, content
  models, Unique Particle Attribution, the schema rules in
  `tests/data/xsdschema/rules.txt`) comes from the validator of the Java
  runtime, the one the KoSIT validator uses; `tests/data/xerces-oracle.txt`
  names the runtime. `tools/check-xerces-drift.py --jdk DIR` regenerates
  it with another JDK and reports what changed, so a new Java version
  that changes Xerces' results is noticed.
- The order of the languages (`LandrixXmlCollationData.inc`) is measured
  from the collators of `java.text` in the same Java runtime:
  `tools/gen-collation.py` asks them through `tools/CollationOracle.java`
  for the elements of every character of the BMP and of the character
  sequences that count as one (searched among the characters the
  collators know, without the Chinese, Japanese and Korean ones),
  computes those of the other characters, and
  compares the order of its tables with theirs for about 590,000 pairs
  of strings (words and random strings of the ten orders). The unit test
  sorts the words of `tests/data/collation`, the cases `sort-lang*`,
  `merge-lang` and `err-*-lang*` are compared with Saxon.
- More than 480 test cases with more than 115,000 checks, including
  generated conversion cases with Python's `decimal` module as an
  independent oracle, and 1.5 million more checks with the normalization
  test file of Unicode.
- Real-world XRechnung, ZUGFeRD and GAEB files (kept locally, not in the
  repository) are round-tripped through the DOM, and damaged copies must be
  rejected cleanly.
- `tools/fuzz.py` derives randomly damaged documents from the test files
  and compares the verdict with expat; every variant must either be read
  or be rejected with `ELandrixXmlError`, and accepted ones must survive
  the writer and DOM round trips. 50,000 variants per run, built with range
  and overflow checking: no crash, no other exception, no unexplained
  difference.
- `tools/fuzz-xpath.py` generates random XPath expressions (arithmetic,
  comparisons, strings, sequences, paths, the common functions, casts,
  `for`/`let`/`some`/`every`/`if`, `!` and `||`) and compares the results
  of the evaluator (Saxon profile) on a small document with Saxon HE.
  100,000 expressions per run: no crash and no difference in a value
  except the known ones of `tests/data/xpath/fuzz-known.txt` (defects of
  Saxon, such as the type of `xs:decimal(1)` or the order after a parent
  step, and the evaluator's exact integer quotient of `div`, which follows
  the values where Saxon follows the static type). Expressions where
  only one side raises an error (XPath lets an implementation skip an
  error whose value it does not need, and Saxon raises type errors from
  static types), where both raise different errors, or where Saxon
  itself fails (well below 1 %, not compared) are listed for review; the run
  fails if the evaluator alone raises an error in more than 1 % of them.
- `tools/fuzz-xpath40.py` does three things for the experimental XPath 4.0
  profile, for which there is no second implementation to compare with:
  random regular expressions in the syntax of 4.0 must match, replace and
  tokenize as the same expression written for Python's `re`; random paths
  into random maps and arrays must give the JNodes that a plain
  evaluation of the draft's definitions in Python gives; and random
  expressions with the syntax of 4.0 and calls of every function must end
  without a crash, a memory leak, an exception that is no XPath error or
  a time-out (their values are not checked).
- Every test program (the test runner and the suite helpers) checks for
  leaks: the unit `LandrixXmlLeakCheck`, first in its uses clause, compares
  the heap at the start with the heap after every other unit is finalized
  and ends the program with exit code 7 (unless it already ends with
  another code) if anything is left, also memory allocated in another
  thread (Free Pascal: live blocks counted by a memory manager in front
  of the program's one; Delphi on Windows: the memory manager's state).
  The test runner runs without a leak on every toolchain, every suite
  with the Free Pascal Win64 helpers, and the XSTS, QT3 and KoSIT runs
  with the Delphi 6 and 13 helpers.
- With the default stack budget (on Windows three quarters of the
  program's stack) and the depth limits lifted, every kind of recursion
  tested (stylesheet functions, also tail calls, in predicates, sort and
  grouping keys and attribute value templates; named and applied
  templates; functions through templates; `xsl:analyze-string`; a growing
  result tree) stops with `FOER0000` instead of overflowing the stack, and
  the budget of a 1 MB stack holds 200 nested functions and 400 nested
  templates on every toolchain.

## Performance

Measured with `tools/perf.ps1` on a 47 MB indented GAEB-like document
(3.8 million tokens):

| | Delphi 13 Win64 | Free Pascal 3.2.2 Win64 | Delphi 6 |
|---|---|---|---|
| Pull reader | 0.3 s | 0.5 s | 0.3 s |
| DOM load | 1.1 s | 1.6 s | 1.4 s |
| DOM save | 1.1 s | 1.4 s | 1.1 s |
| Peak memory with the DOM | 448 MB | 445 MB | 320 MB |

The peaks include the generated test document in memory several times
(source, reader input, saved output). The peak of a run with the pull
reader only was about 110 MB, most of it the generated document itself.

`tools/bench.py` guards against slowdowns: it times fixed scenarios
(writer, reader and DOM; XPath expressions; regular expressions with
category escapes and class subtraction over 55,000 code points; an XSLT
transformation with keys, grouping, sorting and numbering; the KoSIT
suite) and fails if one takes more than 20 % (and 0.05 s) longer than
the time stored for that machine.

## Supported compilers

Tested, also with overflow and range checking enabled:

- Delphi 6, Delphi 7, Delphi 13 (Win32 and Win64); Delphi 13 macOS ARM64
  compiles without warnings (not run)
- Free Pascal 3.2.2 on Windows (i386, x86_64) and Linux (x86_64, aarch64)
- Free Pascal 3.2.4 on Linux (x86_64, aarch64) and macOS (aarch64)
- Free Pascal 3.3.1 on Windows (aarch64) and Linux (x86_64, aarch64)

Delphi 2007 and Delphi 2009 to 12 are expected to work but are not tested.

## Building the tests

```powershell
./tools/build.ps1          # minimum set: FPC 3.2.2, Delphi 6, Delphi 13 Win32
./tools/build.ps1 dev      # development set: FPC 3.2.2 Win32/Win64/Linux, Delphi 6, Delphi 13 Win32/Win64
./tools/build.ps1 all      # every toolchain incl. macOS and Windows/Linux on ARM64 over SSH (maintainer setup)
```

Or directly with Free Pascal:

```bash
mkdir -p build/fpc
fpc -B -Fusource -Fisource -FUbuild/fpc -FEbuild/fpc tests/LandrixXmlTests.dpr
./build/fpc/LandrixXmlTests
```

## License

MIT, see [LICENSE](LICENSE). The generated Unicode, XML 1.0 and case
tables and the Xerces-compatible XML Schema validation are derived from
third-party material; see [THIRD-PARTY-NOTICES.md](THIRD-PARTY-NOTICES.md).
