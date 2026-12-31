#!/usr/bin/env python3
"""Compile a Schematron file (ISO Schematron, queryBinding xslt2) into the rule
file LandrixXmlSchematron loads.

  python tools/sch-compile.py SCHEMA.sch OUT.xml [--url URL] [--title TEXT]
                                [--override ID=TEST ...]

--override replaces the test of an assert or report, for the cases where the
upstream source and the XSLT the KoSIT validator runs differ (what KoSIT runs
is the reference, tools/sch-crosscheck.py finds the cases); the rule file
marks such a check with original="..." (the test of the source).

Handled: sch:include (whole documents), sch:ns, sch:let (in the schema and in
patterns: global; in rules: per rule), sch:pattern, sch:rule (context, id,
abstract rules are rejected), sch:assert and sch:report (id, flag, role, test,
message text with sch:name and sch:value-of; text that is only white space
is left out, as XSLT strips it from the stylesheet SchXslt generates), sch:phase (the phases must
name a default phase that activates every pattern with a rule, else the
file is rejected; without a default phase all patterns run, as in SchXslt), and the subset
of XSLT functions the XRechnung and Peppol rules use: xsl:function with
xsl:param, xsl:variable (select, text content or one xsl:sequence child) and
one result, either xsl:sequence or xsl:choose with xsl:when/xsl:otherwise around
xsl:sequence. Variables inside a choose branch become function variables (they
are evaluated lazily, so this does not change the result); their names must be
unique within the function. This tool does not check that a lifted variable is
used only inside its branch (it has no XPath parser); the Pascal compiler does.

Anything else (abstract patterns, sch:extends, sch:diagnostics, sch:properties,
sch:param, the Schematron 2025 elements group, library and rules, the
attributes diagnostics, properties and subject of checks, documents of
patterns, "as" of lets, other XSLT elements, elements without a namespace,
one prefix bound to two namespaces, every attribute of a Schematron or XSLT
element not in ALLOWED, xml:space="preserve", xml:base) is rejected
with file and line, never dropped; elements of other namespaces
(documentation) are ignored.
source/LandrixXmlSchematronCompiler.pas does the same in Pascal; the tests
compare both on tests/data/schematron/sources. sch:include is replaced by the included element where it stands
(recursively; cycles are rejected). The expressions are copied as written
(white space outside string literals collapsed); the XPath parser checks them
when the rule file is loaded.

Output: one XML document

  <rules xmlns="urn:landrix:schematron-rules" format="1" source=".." sha256=".."
         title=".." [url=".."] [schemaVersion=".."]>
    <ns prefix=".." uri=".."/>
    <let name=".." value=".." line=".."/>                       global
    <function name=".." as=".." line="..">
      <param name=".." as=".."/> <variable name=".." as=".." value=".."/>
      <result value=".."/>
    </function>
    <pattern id="..">
      <rule context=".." id=".." line="..">
        <let name=".." value=".."/>
        <assert|report id=".." flag=".." role=".." test=".." line="..">
          <text>..</text> <value-of select=".."/> <name path=".."/>
        </assert>
      </rule>
    </pattern>
  </rules>
"""

import argparse
import hashlib
import os
import sys
import xml.etree.ElementTree as ET
from xml.sax.saxutils import quoteattr, escape

SCH = "http://purl.oclc.org/dsdl/schematron"
XSL = "http://www.w3.org/1999/XSL/Transform"
XML_SPACE = "{http://www.w3.org/XML/1998/namespace}space"
XML_BASE = "{http://www.w3.org/XML/1998/namespace}base"
OUT_NS = "urn:landrix:schematron-rules"


class CompileError(Exception):
    pass


def declared_encoding(raw):
    """The encoding of the XML declaration at the start, lower case; ''
    without a declaration or encoding. As DeclaredEncoding in Pascal."""
    d = raw.decode("latin-1")
    if not d.startswith("<?xml") or len(d) < 6 or d[5] not in WS:
        return ""
    k = d.find("?>")
    if k < 0:
        return ""
    d = d[:k + 1]
    k = d.find("encoding")
    if k < 0:
        return ""
    k += 8
    while k < len(d) and d[k] in WS + "=":
        k += 1
    if k >= len(d) or d[k] not in "'\"":
        return ""
    e = d.find(d[k], k + 1)
    return d[k + 1:e if e >= 0 else len(d)].lower()


def has_doctype(text):
    """True if the prolog (before the root element, after the declaration,
    processing instructions, comments and white space) has a document type
    declaration. As HasDoctype in Pascal."""
    i, n = 0, len(text)
    while i < n:
        if text[i] in WS:
            i += 1
        elif text.startswith("<?", i):
            k = text.find("?>", i)
            i = n if k < 0 else k + 2
        elif text.startswith("<!--", i):
            k = text.find("-->", i)
            i = n if k < 0 else k + 3
        else:
            return text.startswith("<!DOCTYPE", i)
    return False


def name_char(c):
    return c.isalnum() or c in "_-.:" or ord(c) >= 0x80


def is_expression_attribute(ns, local, name):
    """True if the attribute name of the element holds an XPath expression."""
    if ns == SCH:
        return ((local, name) in (("let", "value"), ("rule", "context"), ("assert", "test"),
                                  ("report", "test"), ("value-of", "select"), ("name", "path")))
    return name == "select" or (local, name) == ("when", "test")


# The attributes (without namespace) a Schematron or XSLT element may have
# here; elements not listed are not checked (rejected or ignored as a whole).
# Some are allowed only to reject them with a better message where the
# element is compiled; icon, see and fpi are documentation. As
# AllowedAttributes in LandrixXmlSchematronCompiler.
DOC_ATTRS = {"icon", "see", "fpi"}
ALLOWED = {
    (SCH, "schema"): {"queryBinding", "schemaVersion", "defaultPhase", "id"} | DOC_ATTRS,
    (SCH, "ns"): {"prefix", "uri"},
    (SCH, "let"): {"name", "value", "as"},
    (SCH, "pattern"): {"id", "abstract", "is-a", "documents"} | DOC_ATTRS,
    (SCH, "rule"): {"context", "id", "flag", "role", "abstract", "subject"} | DOC_ATTRS,
    (SCH, "assert"): {"test", "id", "flag", "role", "diagnostics", "properties", "subject"} | DOC_ATTRS,
    (SCH, "report"): {"test", "id", "flag", "role", "diagnostics", "properties", "subject"} | DOC_ATTRS,
    (SCH, "name"): {"path"},
    (SCH, "value-of"): {"select"},
    (SCH, "emph"): set(),
    (SCH, "dir"): {"value"},
    (SCH, "span"): {"class"},
    (SCH, "phase"): {"id"} | DOC_ATTRS,
    (SCH, "active"): {"pattern"},
    (SCH, "include"): {"href"},
    (XSL, "function"): {"name", "as"},
    (XSL, "param"): {"name", "as", "select"},
    (XSL, "variable"): {"name", "as", "select"},
    (XSL, "sequence"): {"select"},
    (XSL, "choose"): set(),
    (XSL, "when"): {"test"},
    (XSL, "otherwise"): set(),
}


def tag(el):
    if el.tag.startswith("{"):
        ns, local = el.tag[1:].split("}", 1)
        return ns, local
    return "", el.tag


# XML white space; NBSP and other Unicode spaces are text
WS = " " + chr(9) + chr(10) + chr(13)


def collapse(s):
    """Collapse white space runs to one space and trim, except inside XPath
    comments and string literals ('..' or "..", the quote doubled inside), whose content
    is kept exactly."""
    s = s or ""
    out = []
    i, n = 0, len(s)
    while i < n:
        ch = s[i]
        if s.startswith("(:", i):
            # a comment, nested ones too, as it is (quotes inside are no strings)
            depth, j = 0, i
            while j < n:
                if s.startswith("(:", j):
                    depth += 1
                    j += 2
                elif s.startswith(":)", j):
                    depth -= 1
                    j += 2
                    if depth == 0:
                        break
                else:
                    j += 1
            out.append(s[i:j])
            i = j
        elif ch in "'\"":
            j = i + 1
            while j < n:
                if s[j] == ch:
                    if j + 1 < n and s[j + 1] == ch:
                        j += 2
                        continue
                    break
                j += 1
            out.append(s[i:j + 1])
            i = j + 1
        elif ch in WS:
            while i < n and s[i] in WS:
                i += 1
            out.append(" ")
        else:
            out.append(ch)
            i += 1
    return "".join(out).strip(WS)


class LineParser:
    """ElementTree elements with the line of their start tag (expat, namespaces resolved)."""

    @staticmethod
    def parse(path):
        import xml.parsers.expat
        lines = {}
        builder = ET.TreeBuilder()
        parser = xml.parsers.expat.ParserCreate(namespace_separator="}")

        def name(n):
            return "{" + n if "}" in n else n

        def start(n, attrs):
            el = builder.start(name(n), {name(k): v for k, v in attrs.items()})
            lines[id(el)] = parser.CurrentLineNumber

        parser.StartElementHandler = start
        parser.EndElementHandler = lambda n: builder.end(name(n))
        parser.CharacterDataHandler = builder.data
        parser.buffer_text = True
        parser.ordered_attributes = False
        with open(path, "rb") as f:
            parser.Parse(f.read(), True)
        return builder.close(), lines


class Compiler:
    def __init__(self, path):
        self.path = path
        self.docs = []           # (root, path, lines)
        self.ns = []
        self.globals = []
        self.functions = []
        self.patterns = []
        self.global_names = set()
        self.documents = []      # document(): (literal, path, text, sha256)
        self.document_calls = []  # (el, doc, prefix, literal, is literal)

    def where(self, el, doc):
        root, path, lines = doc
        return "%s:%s" % (os.path.basename(path), lines.get(id(el), "?"))

    def fail(self, msg, el=None, doc=None):
        if el is not None:
            raise CompileError("%s: %s" % (self.where(el, doc), msg))
        raise CompileError(msg)

    def load(self, path):
        root, lines = LineParser.parse(path)
        doc = (root, path, lines)
        self.docs.append(doc)
        self.check_attributes(root, doc)
        return doc

    def check_attributes(self, el, doc):
        """Every attribute without namespace that a Schematron or XSLT element
        may not have is rejected (attributes of other namespaces are allowed).
        Documentation (sch:title, sch:p, other namespaces) is not looked into.
        xml:space="preserve" (white space text content in XSLT, also through
        sch:include) and xml:base (other include paths) are not supported."""
        if not isinstance(el.tag, str):
            return
        ns, local = tag(el)
        if ns not in (SCH, XSL) or (ns, local) in ((SCH, "title"), (SCH, "p")):
            return
        if el.get(XML_SPACE) == "preserve":
            self.fail('xml:space="preserve" is not supported', el, doc)
        if el.get(XML_BASE) is not None:
            self.fail("xml:base is not supported", el, doc)
        allowed = ALLOWED.get((ns, local))
        if allowed is not None:
            for a in el.attrib:
                if not a.startswith("{") and a not in allowed:
                    self.fail("the attribute %s of %s:%s is not supported"
                              % (a, "sch" if ns == SCH else "xsl", local), el, doc)
        for a, v in el.attrib.items():
            if is_expression_attribute(ns, local, a):
                self.scan_document_calls(el, doc, v)
        for c in el:
            self.check_attributes(c, doc)

    def scan_document_calls(self, el, doc, expr):
        """The calls of a function named document (no prefix or any prefix) in
        expr, outside string literals and comments; with or without one string
        literal. resolve_document_calls decides which are fn:document."""
        n = len(expr)

        def comment_end(k):
            depth = 0
            while k < n:
                if expr.startswith("(:", k):
                    depth += 1
                    k += 2
                elif expr.startswith(":)", k):
                    depth -= 1
                    k += 2
                    if depth == 0:
                        break
                else:
                    k += 1
            return k

        def skip(k):
            while k < n:
                if expr[k] in WS:
                    k += 1
                elif expr.startswith("(:", k):
                    k = comment_end(k)
                else:
                    break
            return k

        def literal_end(k):
            q = expr[k]
            k += 1
            while k < n:
                if expr[k] == q:
                    if k + 1 < n and expr[k + 1] == q:
                        k += 1
                    else:
                        break
                k += 1
            return k + 1

        i = 0
        while i < n:
            ch = expr[i]
            if ch in "'\"":
                i = literal_end(i)
            elif expr.startswith("(:", i):
                i = comment_end(i)
            elif name_char(ch) and ch not in "0123456789-.:":
                variable = i > 0 and expr[i - 1] == "$"
                j = i
                while j < n and name_char(expr[j]):
                    j += 1
                name = expr[i:j]
                i = j
                prefix = ""
                if len(name) > 9 and name.endswith(":document"):
                    prefix, name = name[:-9], "document"
                if not variable and name == "document" and ":" not in prefix:
                    j = skip(j)
                    if j < n and expr[j] == "(":
                        j = skip(j + 1)
                        is_literal, literal = False, ""
                        if j < n and expr[j] in "'\"":
                            q = expr[j]
                            e = literal_end(j)
                            literal = expr[j + 1:e - 1].replace(q + q, q)
                            j = skip(e)
                            is_literal = j < n and expr[j] == ")"
                        self.document_calls.append((el, doc, prefix, literal, is_literal))
                        i = j
            else:
                i += 1

    def resolve_document_calls(self):
        """The calls of fn:document (no prefix, fn, or a prefix of that
        namespace): each needs one string literal; its file is embedded."""
        fn_ns = "http://www.w3.org/2005/xpath-functions"
        bound = dict(self.ns)
        for el, doc, prefix, literal, is_literal in self.document_calls:
            if prefix == "":
                uri = fn_ns
            elif prefix in bound:
                uri = bound[prefix]
            else:
                uri = fn_ns if prefix == "fn" else ""
            if uri != fn_ns:
                continue
            if not is_literal:
                self.fail("document() is only supported with a string literal", el, doc)
            self.add_document(el, doc, literal)

    def add_document(self, el, doc, href):
        """The file document(href) names, relative to the file el stands in."""
        if not href or "#" in href or ":/" in href[1:]:
            self.fail("document('%s') needs a plain relative file name" % href, el, doc)
        path = os.path.normcase(os.path.abspath(os.path.join(os.path.dirname(doc[1]), href)))
        for h, p, _, _ in self.documents:
            if h == href and p == path:
                return
            if h == href:
                self.fail("document('%s') names two files" % href, el, doc)
            if p == path:
                self.fail("two names for the document " + path, el, doc)
        if not os.path.isfile(path):
            self.fail("the document %s does not exist" % path, el, doc)
        raw = open(path, "rb").read()
        sha = hashlib.sha256(raw).hexdigest()
        if raw.startswith(b"\xef\xbb\xbf"):
            raw = raw[3:]
        enc = declared_encoding(raw)
        if enc and enc != "utf-8":
            self.fail("the document %s is not UTF-8" % path, el, doc)
        try:
            text = raw.decode("utf-8")
        except UnicodeDecodeError:
            self.fail("the document %s is not UTF-8" % path, el, doc)
        text = text.replace(chr(13) + chr(10), chr(10)).replace(chr(13), chr(10))
        if has_doctype(text):
            self.fail("the document %s has a DOCTYPE, which is not supported" % path, el, doc)
        try:
            ET.fromstring(text.encode("utf-8"))
        except ET.ParseError as x:
            self.fail("the document %s: %s" % (path, x), el, doc)
        self.documents.append((href, path, text, sha))

    def include(self, el, doc):
        """The root of the document an sch:include names, loaded; a cycle is an error."""
        href = el.get("href")
        if not href or "#" in href:
            self.fail("sch:include needs a plain href", el, doc)
        path = os.path.abspath(os.path.join(os.path.dirname(doc[1]), href))
        # the case is folded for the cycle check only: the line attributes
        # keep the file name as written (the Pascal compiler does the same)
        key = os.path.normcase(path)
        if key in self.including:
            self.fail("sch:include of %s is circular" % href, el, doc)
        return self.load(path), key

    def compile(self):
        self.including = [os.path.normcase(os.path.abspath(self.path))]
        self.load(self.path)
        main = self.docs[0][0]
        if tag(main) != (SCH, "schema"):
            raise CompileError("not a Schematron schema: " + self.path)
        qb = main.get("queryBinding", "xslt")
        if qb not in ("xslt2", "xslt3"):
            raise CompileError("queryBinding %r is not supported" % qb)
        self.walk(main, self.docs[0])
        self.check_phases()

    def walk(self, el, doc, top=True):
        ns, local = tag(el)
        if ns == SCH:
            if local in ("schema",):
                for c in el:
                    self.walk(c, doc)
            elif local == "include":
                inc, path = self.include(el, doc)
                if tag(inc[0]) == (SCH, "schema"):
                    self.fail("sch:include of a whole schema is not supported", el, doc)
                self.including.append(path)
                self.walk(inc[0], inc)
                self.including.pop()
            elif local in ("title", "p", "phase", "active"):
                pass
            elif local == "ns":
                if not el.get("prefix") or el.get("uri") is None:
                    self.fail("sch:ns needs prefix and uri", el, doc)
                for prefix, uri in self.ns:
                    if prefix == el.get("prefix") and uri != el.get("uri"):
                        self.fail("the prefix %s is bound to two namespaces" % prefix, el, doc)
                self.ns.append((el.get("prefix"), el.get("uri")))
            elif local == "let":
                self.add_global(el, doc)
            elif local == "pattern":
                self.pattern(el, doc)
            elif local in ("diagnostics", "properties", "extends", "param"):
                self.fail("sch:%s is not supported" % local, el, doc)
            elif local in ("group", "library", "rules"):
                self.fail("sch:%s (Schematron 2025) is not supported" % local, el, doc)
            else:
                self.fail("unexpected sch:%s" % local, el, doc)
        elif ns == XSL:
            if local == "function":
                self.function(el, doc)
            else:
                self.fail("xsl:%s outside a function is not supported" % local, el, doc)
        elif ns == "":
            self.fail("element %s without namespace" % local, el, doc)
        else:
            # foreign elements (documentation) are ignored as Schematron allows
            pass

    def add_global(self, el, doc):
        name = el.get("name")
        if not name:
            self.fail("a let needs a name", el, doc)
        if name in self.global_names:
            self.fail("global variable $%s is defined twice" % name, el, doc)
        if el.get("value") is None:
            self.fail("a let without value is not supported", el, doc)
        if el.get("as") is not None:
            self.fail("a let with \"as\" is not supported", el, doc)
        self.global_names.add(name)
        self.globals.append((name, collapse(el.get("value")), self.where(el, doc)))

    def pattern(self, el, doc):
        if el.get("abstract") == "true" or el.get("is-a"):
            self.fail("abstract patterns are not supported (compile the preprocessed file)", el, doc)
        if el.get("documents") is not None:
            self.fail("patterns on other documents are not supported", el, doc)
        rules = []

        def member(c, doc):
            ns, local = tag(c)
            if (ns, local) == (SCH, "let"):
                self.add_global(c, doc)
            elif (ns, local) == (SCH, "rule"):
                rules.append(self.rule(c, doc))
            elif (ns, local) == (SCH, "include"):
                inc, path = self.include(c, doc)
                self.including.append(path)
                member(inc[0], inc)
                self.including.pop()
            elif (ns, local) in ((SCH, "title"), (SCH, "p")):
                pass
            elif ns == SCH:
                self.fail("unexpected sch:%s in a pattern" % local, c, doc)
            elif ns == XSL:
                self.fail("xsl:%s in a pattern is not supported" % local, c, doc)
            elif ns == "":
                self.fail("element %s without namespace" % local, c, doc)
        for c in el:
            member(c, doc)
        self.patterns.append((el.get("id") or "", rules))

    def rule(self, el, doc):
        if el.get("abstract") == "true":
            self.fail("abstract rules are not supported", el, doc)
        if el.get("context") is None:
            self.fail("a rule without context", el, doc)
        if el.get("subject") is not None:
            self.fail("the subject of a rule is not supported", el, doc)
        lets, checks = [], []
        names = set()

        def member(c, doc):
            ns, local = tag(c)
            if (ns, local) == (SCH, "let"):
                if not c.get("name"):
                    self.fail("a let needs a name", c, doc)
                if c.get("value") is None:
                    self.fail("a let without value is not supported", c, doc)
                if c.get("as") is not None:
                    self.fail("a let with \"as\" is not supported", c, doc)
                if c.get("name") in names:
                    self.fail("rule variable $%s is defined twice" % c.get("name"), c, doc)
                names.add(c.get("name"))
                lets.append((c.get("name"), collapse(c.get("value"))))
            elif (ns, local) in ((SCH, "assert"), (SCH, "report")):
                checks.append(self.check(c, local, doc))
            elif (ns, local) == (SCH, "include"):
                inc, path = self.include(c, doc)
                self.including.append(path)
                member(inc[0], inc)
                self.including.pop()
            elif (ns, local) == (SCH, "extends"):
                self.fail("sch:extends is not supported", c, doc)
            elif (ns, local) == (SCH, "p"):
                pass  # documentation
            elif ns == SCH:
                self.fail("unexpected sch:%s in a rule" % local, c, doc)
            elif ns == XSL:
                self.fail("xsl:%s in a rule is not supported" % local, c, doc)
            elif ns == "":
                self.fail("element %s without namespace" % local, c, doc)
        for c in el:
            member(c, doc)
        return {"context": collapse(el.get("context")), "id": el.get("id") or "", "line": self.where(el, doc),
                "flag": el.get("flag") or "", "role": el.get("role") or "", "lets": lets, "checks": checks}

    def check(self, el, kind, doc):
        if el.get("test") is None:
            self.fail("sch:%s without test" % kind, el, doc)
        if el.get("diagnostics") is not None:
            self.fail("diagnostics are not supported", el, doc)
        if el.get("properties") is not None:
            self.fail("properties are not supported", el, doc)
        if el.get("subject") is not None:
            self.fail("the subject of a check is not supported", el, doc)
        parts = []

        def text(t):
            if t:
                if parts and parts[-1][0] == "text":
                    parts[-1] = ("text", parts[-1][1] + t)
                else:
                    parts.append(("text", t))

        def content(e):
            """Text, sch:name and sch:value-of; emph, dir and span only add their content."""
            text(e.text)
            for c in e:
                ns, local = tag(c)
                if (ns, local) == (SCH, "name"):
                    parts.append(("name", c.get("path") or ""))
                elif (ns, local) == (SCH, "value-of"):
                    parts.append(("value-of", collapse(c.get("select"))))
                elif (ns, local) in ((SCH, "emph"), (SCH, "dir"), (SCH, "span")):
                    content(c)
                else:
                    self.fail("%s inside sch:%s is not supported" % (local, kind), c, doc)
                text(c.tail)
        content(el)
        # the text between two values (or at either end) that is only white
        # space is left out, as the XSLT processor strips it from the
        # stylesheet SchXslt generates (svrl:text)
        parts = [p for p in parts if p[0] != "text" or p[1].strip(WS)]
        return {"kind": kind, "id": el.get("id") or "", "flag": el.get("flag") or "", "role": el.get("role") or "",
                "test": collapse(el.get("test")), "line": self.where(el, doc), "parts": parts,
                "el": el, "doc": doc}

    def function(self, el, doc):
        name = el.get("name")
        params, variables = [], []
        result = None
        names = set()
        def check_no_text(owner):
            """No text where XSLT would put it into the result."""
            if (owner.text or "").strip(WS) or any((c.tail or "").strip(WS) for c in owner):
                self.fail("text in %s is not supported" % owner.tag.split("}")[-1], owner, doc)

        def variable(v):
            vname = v.get("name")
            if vname in names:
                self.fail("variable $%s is defined twice in %s" % (vname, name), v, doc)
            names.add(vname)
            if v.get("select") is not None:
                if len(v) or (v.text or "").strip(WS):
                    self.fail("xsl:variable with select and content", v, doc)
                value = collapse(v.get("select"))
            elif len(v) == 1 and tag(v[0]) == (XSL, "sequence") and v[0].get("select") is not None:
                # without as the content would build a document node
                if not v.get("as"):
                    self.fail("xsl:variable with an xsl:sequence child needs as", v, doc)
                if len(v[0]) or (v[0].text or "").strip(WS):
                    self.fail("xsl:sequence needs select and no content", v[0], doc)
                if (v.text or "").strip(WS) or (v[0].tail or "").strip(WS):
                    self.fail("xsl:variable with text around xsl:sequence", v, doc)
                value = collapse(v[0].get("select"))
            elif len(v) == 0:
                # text content: a document node with that text; atomized it is untypedAtomic
                if not (v.text or "").strip(WS):
                    self.fail("xsl:variable without select and content is not supported", v, doc)
                value = "xs:untypedAtomic(%s)" % string_literal(v.text)
                if v.get("as"):
                    self.fail("xsl:variable with text content and as is not supported", v, doc)
            else:
                self.fail("this form of xsl:variable is not supported", v, doc)
            variables.append((vname, v.get("as") or "", value))

        def body(elements, where):
            """The result expression of a sequence of variables and one result instruction."""
            res = None
            for c in elements:
                ns, local = tag(c)
                if (ns, local) == (XSL, "variable"):
                    if res is not None:
                        self.fail("xsl:variable after the result", c, doc)
                    variable(c)
                elif (ns, local) == (XSL, "sequence"):
                    if res is not None:
                        self.fail("more than one result instruction", c, doc)
                    if c.get("select") is None or len(c) or (c.text or "").strip(WS):
                        self.fail("xsl:sequence needs select and no content", c, doc)
                    res = "(" + collapse(c.get("select")) + ")"
                elif (ns, local) == (XSL, "choose"):
                    if res is not None:
                        self.fail("more than one result instruction", c, doc)
                    res = choose(c)
                else:
                    self.fail("xsl:%s is not supported in a function" % local, c, doc)
            if res is None:
                self.fail("no result in " + where, where_el, doc)
            return res

        def choose(c):
            whens = [w for w in c if tag(w) == (XSL, "when")]
            others = [w for w in c if tag(w) == (XSL, "otherwise")]
            if len(whens) + len(others) != len(c) or len(others) > 1 or not whens or (
                    others and c[-1] is not others[0]):
                self.fail("unsupported xsl:choose", c, doc)
            check_no_text(c)
            for b in whens + others:
                check_no_text(b)
            expr = body(list(others[0]), "xsl:otherwise") if others else "()"
            for w in reversed(whens):
                expr = "(if (%s) then %s else %s)" % (collapse(w.get("test")), body(list(w), "xsl:when"), expr)
            return expr

        where_el = el
        rest = []
        for c in el:
            if tag(c) == (XSL, "param"):
                if rest:
                    self.fail("xsl:param after other instructions", c, doc)
                if c.get("select") is not None or len(c) or (c.text or "").strip(WS):
                    self.fail("default values of parameters are not supported", c, doc)
                if c.get("name") in names:
                    self.fail("parameter $%s is defined twice" % c.get("name"), c, doc)
                names.add(c.get("name"))
                params.append((c.get("name"), c.get("as") or ""))
            else:
                rest.append(c)
        check_no_text(el)
        result = body(rest, "function " + name)
        for f in self.functions:
            if f["name"] == name and len(f["params"]) == len(params):
                self.fail("function %s#%d is defined twice" % (name, len(params)), el, doc)
        self.functions.append({"name": name, "as": el.get("as") or "", "line": self.where(el, doc),
                               "params": params, "variables": variables, "result": result})

    def check_phases(self):
        """SchXslt runs all patterns unless the schema names a default phase; such a
        phase must activate every pattern with a rule. A pattern without rules that
        it does not activate is dropped (no svrl:active-pattern), a let in it (also
        through sch:include) is not supported."""
        main = self.docs[0][0]
        default = main.get("defaultPhase")
        if not default or default == "#ALL":
            return
        for root, path, lines in self.docs:
            for ph in root.iter("{%s}phase" % SCH):
                if ph.get("id") != default:
                    continue
                active = set()

                def member(c, doc):
                    """A member of the phase (an sch:include stands for the element it names;
                    documentation is not looked into); an active without pattern names none."""
                    if tag(c) == (SCH, "active"):
                        if c.get("pattern") is not None:
                            active.add(c.get("pattern"))
                    elif tag(c) == (SCH, "let"):
                        raise CompileError("%s: a let in the default phase is not supported" % self.where(c, doc))
                    elif tag(c) == (SCH, "include"):
                        inc, key = self.include(c, doc)
                        self.including.append(key)
                        member(inc[0], inc)
                        self.including.pop()
                for c in ph:
                    member(c, (root, path, lines))
                for pid, rules in self.patterns:
                    if rules and pid not in active:
                        raise CompileError("%s: the default phase %s does not activate pattern %s; phases are not "
                                           "supported" % (self.where(ph, (root, path, lines)), default, pid))
                self.patterns = [(pid, rules) for pid, rules in self.patterns if pid in active]
                return
        self.fail("the default phase %s is not defined" % default, main, self.docs[0])

    def override(self, items):
        for item in items:
            if "=" not in item:
                raise CompileError("--override needs ID=TEST: " + item)
            ident, test = item.split("=", 1)
            found = [c for _, rules in self.patterns for r in rules for c in r["checks"] if c["id"] == ident]
            if len(found) != 1:
                raise CompileError("--override %s: %d checks have this id" % (ident, len(found)))
            found[0]["original"] = found[0]["test"]
            found[0]["test"] = collapse(test)
            # the document() calls of the replaced test are gone, those of the new one count
            el = found[0]["el"]
            self.document_calls = [c for c in self.document_calls if c[0] is not el]
            self.scan_document_calls(el, found[0]["doc"], found[0]["test"])

    def write(self, out, url, title):
        raw = open(self.path, "rb").read()
        sha = hashlib.sha256(raw).hexdigest()
        main = self.docs[0][0]
        if title is None:
            t = main.find("{%s}title" % SCH)
            title = collapse("".join(t.itertext())) if t is not None else ""
        a = lambda v: quoteattr(v)
        lines = ['<?xml version="1.0" encoding="UTF-8"?>',
                 '<rules xmlns="%s" format="%s" source=%s sha256="%s" title=%s%s%s>' % (
                     OUT_NS, "2" if self.documents else "1", a(os.path.basename(self.path)), sha, a(title),
                     (" url=" + a(url)) if url else "",
                     (" schemaVersion=" + a(main.get("schemaVersion"))) if main.get("schemaVersion") else "")]
        seen = set()
        for p, u in self.ns:
            if p in seen:
                continue
            seen.add(p)
            lines.append("  <ns prefix=%s uri=%s/>" % (a(p), a(u)))
        for h, _, text, dsha in self.documents:
            lines.append("  <document href=%s sha256=\"%s\">%s</document>" % (a(h), dsha, escape(text)))
        for n, v, w in self.globals:
            lines.append("  <let name=%s value=%s line=%s/>" % (a(n), a(v), a(w)))
        for f in self.functions:
            lines.append("  <function name=%s as=%s line=%s>" % (a(f["name"]), a(f["as"]), a(f["line"])))
            for n, t in f["params"]:
                lines.append("    <param name=%s as=%s/>" % (a(n), a(t)))
            for n, t, v in f["variables"]:
                lines.append("    <variable name=%s as=%s value=%s/>" % (a(n), a(t), a(v)))
            lines.append("    <result value=%s/>" % a(f["result"]))
            lines.append("  </function>")
        for pid, rules in self.patterns:
            # a pattern without rules too: SVRL reports it as active
            lines.append("  <pattern id=%s>" % a(pid))
            for r in rules:
                extra = "".join(" %s=%s" % (k, a(r[k])) for k in ("flag", "role") if r[k])
                lines.append("    <rule context=%s id=%s%s line=%s>" % (a(r["context"]), a(r["id"]), extra, a(r["line"])))
                for n, v in r["lets"]:
                    lines.append("      <let name=%s value=%s/>" % (a(n), a(v)))
                for c in r["checks"]:
                    msg = "".join(part_xml(k, v) for k, v in c["parts"])
                    orig = (" original=" + a(c["original"])) if "original" in c else ""
                    lines.append("      <%s id=%s flag=%s role=%s test=%s line=%s%s>%s</%s>" % (
                        c["kind"], a(c["id"]), a(c["flag"]), a(c["role"]), a(c["test"]), a(c["line"]), orig, msg,
                        c["kind"]))
                lines.append("    </rule>")
            lines.append("  </pattern>")
        lines.append("</rules>")
        with open(out, "w", encoding="utf-8", newline="\n") as f:
            f.write("\n".join(lines) + "\n")


def part_xml(kind, value):
    if kind == "text":
        # a CR as a reference: the loader would read a raw one as LF
        return "<text>%s</text>" % escape(value, {chr(13): "&#13;"})
    if kind == "name":
        return "<name path=%s/>" % quoteattr(value)
    return "<value-of select=%s/>" % quoteattr(value)


def string_literal(s):
    return "'" + s.replace("'", "''") + "'"


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("schema")
    ap.add_argument("out")
    ap.add_argument("--url")
    ap.add_argument("--title")
    ap.add_argument("--override", nargs="*", default=[])
    args = ap.parse_args()
    c = Compiler(args.schema)
    try:
        c.compile()
        c.override(args.override)
        c.resolve_document_calls()
    except CompileError as e:
        sys.exit("sch-compile: " + str(e))
    c.write(args.out, args.url, args.title)
    n = sum(len(r) for _, r in c.patterns)
    k = sum(len(x["checks"]) for _, r in c.patterns for x in r)
    print("%s: %d patterns, %d rules, %d asserts/reports, %d globals, %d functions" % (
        args.out, len([p for p in c.patterns if p[1]]), n, k, len(c.globals), len(c.functions)))


if __name__ == "__main__":
    main()
