#!/usr/bin/env python3
"""Generate source/LandrixXmlXPathSignatures.inc: the signatures of the
built-in functions (one row per form, that is per arity and profile), and
source/LandrixXmlXPathSignatures40.inc: the parameters of the same
functions in XPath 4.0 (one row per function).

  python tools/gen-xpath-signatures.py [--catalog FILE] [--catalog40 FILE] [--check]

The rows come from the function catalog of XPath and XQuery Functions
and Operators 3.1 (function-catalog.xml of w3c/qtspecs, pinned commit
and SHA-256 below; downloaded into build/xpath-signatures/ unless
--catalog names a copy) and the overlay tools/xpath-signatures-overlay.txt,
which says what the catalog does not: the forms not implemented yet,
the forms and functions not in profile xppXPath20 (XPath 3.0 and 3.1;
xppXPath40 starts from the forms of xppXPath31),
the XPath 2.0 signatures that differ (Functions and Operators 2.0,
second edition), type replacements, and the forms the catalog does not
have (the XSLT functions current() and document()). The constructor
functions of the xs: types get the generic signature of F&O 3.1 section
18.1, xs:T($arg as xs:anyAtomicType?) as xs:T?.

The functions themselves (identifier, local name, namespace) are read
from the enumeration TLandrixXmlXPathFunctionId and the table Functions
in source/LandrixXmlXPath.pas; every identifier must get at least one
row. The script fails on an overlay line that matches nothing, on a
catalog type text longer than a Delphi 6 string literal and on a
function the catalog does not know.

The rows for XPath 4.0 (profile xppXPath40 only) come from the function
catalog of the draft of XPath and XQuery Functions and Operators 4.0 of
16 December 2026 (URL and SHA-256 below, cached beside the other one):
the names of the parameters, how many are required, and the default
expression of each optional one, as the draft writes it. The constructor
functions have the signature of section 22.1, xs:T($value := .), the
XSLT functions that of EXTRA_40. Functions the library does not have yet
are left out. The type of a parameter is given where it differs from that
of the forms above. A function that only this catalog has gets one row
among the forms too, of its longest form and in profile xppXPath40 only,
with the types and properties of the draft; a call with fewer arguments
completes them with the default expressions. The labeled record types of
the draft (fn:dateTime-record and so on) are rows of a table of their own:
the local name and the fields, written as a simple record type. The script
fails on what the table cannot hold: a default, a fixed field, a type that
extends another one or has a constraint; the draft has none of them.
"""

import argparse
import hashlib
import io
import os
import re
import sys
import urllib.request
from xml.etree import ElementTree

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SOURCE = os.path.join(ROOT, "source", "LandrixXmlXPath.pas")
OUT = os.path.join(ROOT, "source", "LandrixXmlXPathSignatures.inc")
OVERLAY = os.path.join(ROOT, "tools", "xpath-signatures-overlay.txt")
CACHE = os.path.join(ROOT, "build", "xpath-signatures", "function-catalog-31.xml")

COMMIT = "7b892b410186a6623be2a0da8d2968051e4c3d6a"
CATALOG_URL = ("https://raw.githubusercontent.com/w3c/qtspecs/" + COMMIT +
               "/specifications/xpath-functions-31/src/function-catalog.xml")
CATALOG_SHA256 = "0a387a2a160d608788e293479412fc4b43152a07193184b315e6323b799426da"
FOS = "{http://www.w3.org/xpath-functions/spec/namespace}"

OUT_40 = os.path.join(ROOT, "source", "LandrixXmlXPathSignatures40.inc")
CACHE_40 = os.path.join(ROOT, "build", "xpath-signatures", "function-catalog-40.xml")
CATALOG_40_URL = "https://qt4cg.org/2026-12-16/xpath-functions-40/function-catalog.xml"
CATALOG_40_SHA256 = "14848f941150c8180e4fb629d44115792a0b668763b5bc386a34f5760380897b"
# the default expressions of the draft for the functions the library has:
# whether the value depends on the focus of the call
DEFAULTS_40 = {
    ".": True, "fn:string(.)": True,
    "()": False, "{}": False, "map{}": False, '""': False, '"NFC"': False, '"MD5"': False, "0": False, "10": False,
    "'half-to-ceiling'": False,
    "fn:default-collation()": False, "fn:implicit-timezone()": False, "fn:data#1": False,
    "fn:boolean#1": False, "fn:identity#1": False, "fn:deep-equal#2": False,
}
# the XSLT functions (XSLT 4.0, draft of the same day): [(name, default)]
EXTRA_40 = {("fn", "current"): [], ("fn", "document"): [("uri-sequence", None), ("options", "map{}")]}

# Parameter types of the draft that the library does not have yet: the type
# to take instead, None for that of the form of XPath 3.1
TYPES_40 = {
    ("fn", "deep-equal", "options"): "(xs:string | map(*))?", ("fn", "format-number", "options"): "(xs:string | map(*))?",
    ("fn", "serialize", "options"):
        "(element(Q{http://www.w3.org/2010/xslt-xquery-serialization}serialization-parameters) | map(*))?",
    ("fn", "unparsed-text", "options"): "(xs:string | map(*))?",
    ("fn", "unparsed-text-lines", "options"): "(xs:string | map(*))?",
    ("fn", "unparsed-text-available", "options"): "(xs:string | map(*))?",
    ("fn", "collection", "source"): None, ("fn", "uri-collection", "source"): None,
}
RESULTS_40 = {("fn", "current-dateTime"), ("fn", "parse-xml")}
# The functions of XPath 3.1 that have a longer form in the draft, which the
# library has; its row is for XPath 4.0 only
LONGER_40 = [("fn", "round"), ("fn", "path"), ("map", "get"), ("array", "get"), ("fn", "doc"),
             ("fn", "doc-available"), ("fn", "parse-xml"), ("fn", "parse-xml-fragment")]
# Functions of XPath 3.1 that the library has in the profile xppXPath40 only
# (in XSLT fn:generate-id is a function of the stylesheet)
ONLY_40 = {("fn", "generate-id")}
# Parameters that are converted although their type is that of XPath 3.1: the
# evaluator tells by the conversion that the map may hold a function
COERCED_40 = {("map", "merge", "options")}
# What stands for the empty sequence where the functions, written for XPath
# 3.1, do not take it and the draft does not name a default for it; None: the
# function takes it
EMPTY_40 = {
    ("fn", "deep-equal", "options"): None, ("fn", "format-number", "options"): None,
    ("fn", "substring", "length"): "xs:double('INF')", ("fn", "subsequence", "length"): "xs:double('INF')",
    ("fn", "error", "description"): "'error() was called'", ("fn", "trace", "label"): '""',
    ("fn", "error", "code"): None, ("fn", "tokenize", "pattern"): None, ("fn", "resolve-uri", "base"): None,
    ("fn", "unparsed-text", "options"): None, ("fn", "unparsed-text-lines", "options"): None,
    ("fn", "unparsed-text-available", "options"): None,
    ("fn", "remove", "positions"): None, ("array", "subarray", "length"): None,
}

PROFILES = ("xppXPath20", "xppXPath31")
PROFILE_40 = "xppXPath40"
# catalog property -> TLandrixXmlXPathFunctionProperty; the others
# (deterministic, context-independent, focus-independent, special-streaming-rules)
# are the defaults or concern XSLT streaming only
PROPERTIES = [
    ("nondeterministic", "xfpNondeterministic"),
    ("nondeterministic-wrt-ordering", "xfpNondeterministicOrder"),
    ("context-dependent", "xfpContextDependent"),
    ("focus-dependent", "xfpFocusDependent"),
    ("higher-order", "xfpHigherOrder"),
]
KNOWN_PROPERTIES = {"deterministic", "context-independent", "focus-independent",
                    "special-streaming-rules"} | {p for p, _ in PROPERTIES}
MAX_LITERAL = 250
# the sources are ASCII only: parameter names spelled out
ASCII_NAMES = {chr(0x3B8): "theta"}


def fail(message):
    sys.stderr.write("gen-xpath-signatures: " + message + "\n")
    sys.exit(1)


def load_catalog(path, cache, url, sha256):
    if path is None:
        path = cache
        if not os.path.exists(path):
            os.makedirs(os.path.dirname(path), exist_ok=True)
            req = urllib.request.Request(url, headers={"User-Agent": "landrixxml-gen"})
            with urllib.request.urlopen(req, timeout=60) as r:
                data = r.read()
            check_digest(url, data, sha256)
            with open(path, "wb") as f:
                f.write(data)
    with open(path, "rb") as f:
        data = f.read()
    check_digest(path, data, sha256)
    return ElementTree.fromstring(data)


def check_digest(source, data, sha256):
    digest = hashlib.sha256(data).hexdigest()
    if digest != sha256:
        fail("%s: SHA-256 %s, expected %s" % (source, digest, sha256))


def read_functions():
    """[(identifier, prefix, local name)] in the order of the enumeration."""
    src = io.open(SOURCE, encoding="utf-8").read()
    m = re.search(r"TLandrixXmlXPathFunctionId = \((.*?)\);", src, re.S)
    if not m:
        fail("enumeration TLandrixXmlXPathFunctionId not found")
    body = re.sub(r"\{[^}]*\}", "", m.group(1))
    ids = [x.strip() for x in body.split(",") if x.strip()]
    m = re.search(r"Functions: array\[TLandrixXmlXPathFunctionId\] of TFunctionInfo = \((.*?)\n  \);", src, re.S)
    if not m:
        fail("table Functions not found")
    rows = re.findall(r"\(Name: '([^']*)';[^)]*Xs: (True|False)\)", m.group(1))
    if len(rows) != len(ids):
        fail("%d identifiers, %d rows in Functions" % (len(ids), len(rows)))
    result = []
    for ident, (name, xs) in zip(ids, rows):
        if xs == "True":
            prefix = "xs"
        elif ident.startswith("xfnMath"):
            prefix = "math"
        elif ident.startswith("xfnMap"):
            prefix = "map"
        elif ident.startswith("xfnArray"):
            prefix = "array"
        else:
            prefix = "fn"
        result.append((ident, prefix, name))
    return result


def read_catalog_forms(root):
    """{(prefix, name): {arity: form}}, a form is a dict; and
    {(prefix, name): arities} of the properties elements for an arity the
    function does not have (a catalog error)."""
    forms, stray = {}, {}
    for f in root.findall(FOS + "function"):
        key = (f.get("prefix"), f.get("name"))
        props_any, props_by = None, {}
        for p in f.findall(FOS + "properties"):
            values = [x.text.strip() for x in p.findall(FOS + "property")]
            for v in values:
                if v not in KNOWN_PROPERTIES:
                    fail("%s:%s: unknown property %s" % (key[0], key[1], v))
            if p.get("arity") is None:
                props_any = values
            else:
                props_by.setdefault(int(p.get("arity")), []).append(values)
        for proto in f.findall(FOS + "signatures/" + FOS + "proto"):
            names, types, defaults, variadic = [], [], [], False
            for a in proto.findall(FOS + "arg"):
                if a.get("name") == "...":
                    variadic = True
                    if a.get("type") != types[-1]:
                        fail("%s:%s: variadic type differs" % key)
                    continue
                name = ASCII_NAMES.get(a.get("name"), a.get("name"))
                if any(ord(c) > 126 for c in name):
                    fail("%s:%s: parameter name %r is not ASCII" % (key[0], key[1], name))
                names.append(name)
                types.append(a.get("type"))
                defaults.append("." if a.get("default") == "." else "")
            arity = len(types)
            by = props_by.get(arity, [])
            if len(by) == 1:
                props = by[0]
            elif not by and props_any is not None:
                props = props_any
            elif not by and not props_by:
                props = []  # no properties element: the defaults (deterministic, independent)
            else:
                props = None  # ambiguous or missing: only an error if the form is used
            if arity in forms.get(key, {}):
                fail("%s:%s#%d: two prototypes in the catalog" % (key[0], key[1], arity))
            forms.setdefault(key, {})[arity] = {
                "names": names, "types": types, "defaults": defaults, "result": proto.get("return-type"),
                "variadic": variadic, "props": props, "profiles": set(PROFILES),
            }
        missing = set(props_by) - set(forms.get(key, {}))
        if missing:
            stray[key] = missing
    return forms, stray


def split_qname(text, line_no):
    m = re.match(r"^(fn|math|map|array|xs):([\w.-]+)(?:#(\d+))?$", text)
    if not m:
        fail("overlay line %d: bad form %r" % (line_no, text))
    return m.group(1), m.group(2), (int(m.group(3)) if m.group(3) is not None else None)


def form_from_fields(fields, line_no, arity):
    if len(fields) != 4:
        fail("overlay line %d: names, types, result and properties expected" % line_no)
    names = [] if fields[0] == "-" else fields[0].split(";")
    types = [] if fields[1] == "-" else fields[1].split(";")
    if len(names) != len(types) or len(types) != arity:
        fail("overlay line %d: %d names, %d types, arity %d" % (line_no, len(names), len(types), arity))
    props = [] if fields[3] == "-" else fields[3].split(";")
    for p in props:
        if p not in KNOWN_PROPERTIES:
            fail("overlay line %d: unknown property %s" % (line_no, p))
    return {"names": names, "types": types, "defaults": [""] * len(types), "result": fields[2],
            "variadic": False, "props": props}


def form_40(key, entry):
    """The row of a function that only the 4.0 catalog has: the longest form."""
    params, _, variadic, types, result_type, properties = entry
    if variadic or any(name not in types for name, _ in params):
        fail("%s:%s: a new function with this signature needs code here" % key)
    declared = [plain_type(types[name][0]) for name, _ in params]
    props = {p for p in properties if p in KNOWN_PROPERTIES}
    # F&O 4.0 section 13: a function that takes or returns a function
    if any("function(" in t for t in declared + [plain_type(result_type)]):
        props.add("higher-order")
    # of the defaults only the context value is in these rows (the others:
    # LandrixXmlXPathSignatures40.inc)
    return {"names": [name for name, _ in params], "types": declared,
            "defaults": ["." if d == "." else "" for _, d in params],
            "result": plain_type(result_type), "variadic": False, "props": sorted(props),
            "profiles": {PROFILE_40}}


def apply_overlay(functions, forms, stray, catalog_40):
    """The rows: [(identifier, arity, form)] in the order of the enumeration."""
    wanted = {}
    overlaid_props = set()
    for ident, prefix, name in functions:
        key = (prefix, name)
        if prefix == "xs":
            # F&O 3.1 section 18.1: the constructor of xs:QName resolves a
            # prefix with the namespaces of the static context
            wanted[ident] = {1: {"names": ["arg"], "types": ["xs:anyAtomicType?"], "defaults": [""],
                                 "result": "xs:" + name + "?", "variadic": False,
                                 "props": ["context-dependent"] if name == "QName" else [],
                                 "profiles": set(PROFILES)}}
        elif key in forms and key not in ONLY_40:
            wanted[ident] = {a: dict(f, profiles=set(PROFILES)) for a, f in forms[key].items()}
        elif key in catalog_40:
            wanted[ident] = {len(catalog_40[key][0]): form_40(key, catalog_40[key])}
        else:
            wanted[ident] = {}
    by_key = {(p, n): i for i, p, n in functions}
    extra_20 = []
    with io.open(OVERLAY, encoding="utf-8") as f:
        for line_no, line in enumerate(f, 1):
            line = line.rstrip("\r\n")
            if not line.strip() or line.lstrip().startswith("#"):
                continue
            fields = line.split("\t")
            directive = fields[0]
            prefix, name, arity = split_qname(fields[1], line_no)
            ident = by_key.get((prefix, name))
            if ident is None:
                fail("overlay line %d: %s:%s is not a built-in function" % (line_no, prefix, name))
            table = wanted[ident]
            if directive == "extra":
                if arity is None or arity in table:
                    fail("overlay line %d: extra form exists or has no arity" % line_no)
                table[arity] = dict(form_from_fields(fields[2:], line_no, arity), profiles=set(PROFILES))
                continue
            if arity is None:
                targets = sorted(table)
                if directive != "saxon" or not targets:
                    fail("overlay line %d: %s needs an arity" % (line_no, directive))
            else:
                if arity not in table:
                    fail("overlay line %d: %s:%s#%d not in the catalog" % (line_no, prefix, name, arity))
                targets = [arity]
            for a in targets:
                # the XPath 2.0 rows split off before
                split = [f2 for i2, a2, f2 in extra_20 if i2 == ident and a2 == a]
                if split and directive not in ("props", "result"):
                    fail("overlay line %d: %s after xpath20" % (line_no, directive))
                if directive == "omit":
                    del table[a]
                elif directive == "saxon":
                    table[a]["profiles"] = {"xppXPath31"}
                elif directive == "props":
                    if len(fields) != 3:
                        fail("overlay line %d: props takes one list" % line_no)
                    table[a]["props"] = [] if fields[2] == "-" else fields[2].split(";")
                    for f2 in split:
                        f2["props"] = table[a]["props"]
                    overlaid_props.add((ident, a))
                    for p in table[a]["props"]:
                        if p not in KNOWN_PROPERTIES:
                            fail("overlay line %d: unknown property %s" % (line_no, p))
                elif directive == "nodefault":
                    table[a]["defaults"] = [""] * len(table[a]["types"])
                elif directive == "result":
                    if len(fields) != 3:
                        fail("overlay line %d: result takes one type" % line_no)
                    table[a]["result"] = fields[2]
                    for f2 in split:
                        f2["result"] = fields[2]
                elif directive == "xpath20":
                    if table[a]["profiles"] != set(PROFILES):
                        fail("overlay line %d: form is not in both profiles" % line_no)
                    old = table[a]
                    old["profiles"] = {"xppXPath31"}
                    new = form_from_fields(fields[2:], line_no, a)
                    new["variadic"] = old["variadic"]
                    new["defaults"] = old["defaults"]
                    new["profiles"] = {"xppXPath20"}
                    extra_20.append((ident, a, new))
                else:
                    fail("overlay line %d: unknown directive %s" % (line_no, directive))
    for key in LONGER_40:
        form = form_40(key, catalog_40[key])
        if len(form["types"]) != max(wanted[by_key[key]]) + 1:
            fail("%s:%s: not one parameter more than in XPath 3.1" % key)
        # the parameters before the new one stay those of XPath 3.1
        form["defaults"] = [""] * len(form["types"])
        wanted[by_key[key]][len(form["types"])] = form
        overlaid_props.add((by_key[key], len(form["types"])))
    rows = []
    for ident, prefix, name in functions:
        table = wanted[ident]
        if not table:
            fail("%s (%s:%s) has no form" % (ident, prefix, name))
        # properties for an arity the function does not have: the catalog
        # gave them for the wrong form; every form needs a props line then
        if (prefix, name) in stray and any((ident, a) not in overlaid_props for a in table):
            fail("%s:%s: catalog properties for arity %s, which has no form; add props lines"
                 % (prefix, name, sorted(stray[(prefix, name)])))
        # a parameter with the context item as default: the form without it
        # depends on the focus, this one does not (catches catalog
        # properties given for the wrong arity)
        for a, form in table.items():
            if "." in form["defaults"] and a - 1 in table:
                if form["props"] is not None and "focus-dependent" in form["props"]:
                    fail("%s#%d: focus-dependent, but has a context default" % (ident, a))
                if table[a - 1]["props"] is None or "focus-dependent" not in table[a - 1]["props"]:
                    fail("%s#%d: not focus-dependent, but the next form has a context default" % (ident, a - 1))
        own = []
        for a in sorted(table):
            own.append((ident, a, table[a]))
            for i2, a2, f2 in extra_20:
                if i2 == ident and a2 == a:
                    own.append((ident, a, f2))
        rows.extend(context_defaults(own))
    return rows


def context_defaults(rows):
    """A context item default holds only in the profiles that have the form
    with one parameter less: elsewhere the row is split off without it. A
    function of 4.0 only has one row, its shorter forms come from the
    defaults."""
    result = []
    for ident, a, form in rows:
        if "." not in form["defaults"] or form["profiles"] == {PROFILE_40}:
            result.append((ident, a, form))
            continue
        before = set()
        for _, a2, f2 in rows:
            if a2 == a - 1:
                before |= f2["profiles"]
        keep = form["profiles"] & before
        drop = form["profiles"] - before
        if keep:
            result.append((ident, a, dict(form, profiles=keep)))
        if drop:
            result.append((ident, a, dict(form, profiles=drop, defaults=[""] * len(form["defaults"]))))
    return result


def read_catalog_40(root):
    """{(prefix, name): ([(parameter, default or None)], required, variadic,
    {parameter: (type, default for the empty sequence)}, result type,
    properties of the longest form)}.
    A function with two prototypes (array:get) has the parameters of the
    longer one; those the shorter one does not have are optional, but have
    no default expression."""
    result = {}
    for f in root.findall(FOS + "function"):
        key = (f.get("prefix"), f.get("name"))
        properties = {x.text.strip() for x in f.iter(FOS + "property")}
        protos = []
        for proto in f.findall(FOS + "signatures/" + FOS + "proto"):
            protos.append([(a.get("name"), a.get("default")) for a in proto.findall(FOS + "arg")])
        if not protos:
            fail("%s:%s: no prototype in the 4.0 catalog" % key)
        protos.sort(key=len)
        params = protos[-1]
        for p in protos:
            if [n for n, _ in p] != [n for n, _ in params][:len(p)]:
                fail("%s:%s: the 4.0 prototypes have different parameters" % key)
        required = 0
        while required < len(protos[0]) and protos[0][required][1] is None:
            required += 1
        if any(d is None for _, d in protos[0][required:]):
            fail("%s:%s: a required parameter after an optional one" % key)
        proto = max(f.findall(FOS + "signatures/" + FOS + "proto"), key=lambda p: len(p.findall(FOS + "arg")))
        types = {a.get("name"): (declared_type(a, "type"), a.get("default") if a.get("note") == "default-on-empty" else None)
                 for a in proto.findall(FOS + "arg")}
        own = [x.text.strip() for p in f.findall(FOS + "properties") if p.get("arity") in (None, str(len(params)))
               for x in p.findall(FOS + "property")]
        result[key] = (params, required, "variadic" in properties, types, declared_type(proto, "return-type"), own)
    return result


def declared_type(element, name):
    """The type in the attribute name of element, or the record type its
    attribute name-ref refers to."""
    if element.get(name) is None and element.get(name + "-ref") is not None:
        return "fn:" + element.get(name + "-ref") + element.get(name + "-ref-occurs", "")
    return element.get(name)


def plain_type(text):
    """A sequence type of the draft as the library reads it: no names of the
    parameters of function types."""
    if text is None:
        return None
    text = re.sub(r"\$[\w-]+ as ", "", " ".join(text.split()))
    return re.sub(r"\bfn\(", "function(", text)


def record_types(root):
    """[(local name, [(field, type)])] of the labeled record types, in the
    order of the catalog."""
    result = []
    for r in root.iter(FOS + "record-type"):
        name = r.get("id")
        if not re.match(r"^[A-Za-z][\w-]*-record$", name):
            fail("record type %r: unexpected name" % name)
        fields = []
        # diff and at mark what a draft has changed
        if set(r.keys()) - {"id", "diff", "at"} or {c.tag for c in r} - {FOS + "summary", FOS + "field"}:
            fail("record type %s: more than fields" % name)
        for f in r.findall(FOS + "field"):
            if set(f.keys()) - {"name", "type", "diff", "at"} or {c.tag for c in f} - {FOS + "meaning"} \
                    or not re.match(r"^[a-z][a-z-]*$", f.get("name")):
                fail("record type %s, field %s: more than a name and a type" % (name, f.get("name")))
            fields.append((f.get("name"), plain_type(f.get("type"))))
        if not fields or len({n for n, _ in fields}) != len(fields):
            fail("record type %s: no fields, or two of one name" % name)
        result.append((name, fields))
    if not result or len({n for n, _ in result}) != len(result):
        fail("no record types in the 4.0 catalog, or two of one name")
    names = {"fn:" + n for n, _ in result}
    for name, fields in result:
        for ref in re.findall(r"\bfn:[\w-]+-record\b", " ".join(t for _, t in fields)):
            if ref not in names:
                fail("record type %s: unknown type %s" % (name, ref))
    return result


def takes_empty(text):
    # the indicator at the end of a function type is that of its result
    return text.endswith(("?", "*")) and not text.startswith("function(")


def types_40(key, params, types, result_type, forms):
    """({parameter: (type, expression for the empty sequence)}, result type)
    where they differ from those of the forms of XPath 3.1. Parameters of
    whole numbers are converted too: in XPath 4.0 they take 1.0."""
    result = {}
    for i, (name, _) in enumerate(params):
        if name not in types:
            continue
        before = {" ".join(f["types"][min(i, a - 1)].split()) for a, f in forms if a > i or f["variadic"] and a}
        t, on_empty = types[name]
        t = plain_type(t)
        if not before and key in LONGER_40:
            # not for map:get and array:get, whose default is item()*
            result[name] = (t, on_empty or "") if t != "item()*" else ("", "")
            if on_empty == "{}":
                result[name] = (t, "map{}")
            continue
        if not before or before == {t} and not t.startswith("xs:integer") and key + (name,) not in COERCED_40:
            continue
        place = key + (name,)
        if place in TYPES_40:
            t = TYPES_40[place]
        if t is None:
            continue
        empty = ""
        if takes_empty(t) and not all(takes_empty(b) for b in before):
            if place in EMPTY_40:
                empty = EMPTY_40[place] or ""
            elif on_empty is not None:
                empty = "map{}" if on_empty == "{}" else on_empty
            else:
                fail("%s:%s: no expression for the empty sequence as $%s" % place)
        result[name] = (t, empty)
    changed = ""
    if result_type is not None and key not in RESULTS_40:
        t = plain_type(result_type)
        if any(t != " ".join(f["result"].split()) for _, f in forms):
            changed = t
    return result, changed


def rows_40(functions, catalog, rows):
    """[(identifier, prefix:name, params, required, variadic, types, result
    type)] in the order of the enumeration; every form of XPath 3.1 must fit."""
    result = []
    for ident, prefix, name in functions:
        key = (prefix, name)
        types, result_type = {}, None
        if prefix == "xs":
            params, required, variadic = [("value", ".")], 0, False
        elif key in EXTRA_40:
            params, variadic = EXTRA_40[key], False
            required = sum(1 for _, d in params if d is None)
        elif key in catalog:
            params, required, variadic, types, result_type, _ = catalog[key]
            if any(i == ident and PROFILE_40 in form["profiles"] for i, _, form in rows):
                # the types are those of the row; an empty map as XPath 3.1 writes it
                params = [(n, "map{}" if d == "{}" else d) for n, d in params]
        else:
            fail("%s:%s is not in the 4.0 catalog" % key)
        for _, default in params:
            if default is not None and default not in DEFAULTS_40:
                fail("%s:%s: unknown default expression %s" % (prefix, name, default))
        for i, arity, form in rows:
            if (i == ident and "xppXPath31" in form["profiles"] and not variadic
                    and not required <= arity <= len(params)):
                fail("%s:%s#%d of XPath 3.1 does not fit the 4.0 signature" % (prefix, name, arity))
        if len({n for n, _ in params}) != len(params):
            fail("%s:%s: two parameters of one name" % key)
        forms = [(a, f) for i, a, f in rows if i == ident and "xppXPath31" in f["profiles"]]
        types, result_type = types_40(key, params, types, result_type, forms)
        result.append((ident, prefix + ":" + name, params, required, variadic, types, result_type))
    return result


def literal(text):
    if any(ord(c) > 126 or ord(c) < 32 for c in text):
        fail("not printable ASCII: %r" % text)
    if len(text) > MAX_LITERAL:
        fail("literal longer than %d characters: %s" % (MAX_LITERAL, text))
    return "'" + text.replace("'", "''") + "'"


def wrap(items, indent, width=100):
    lines, cur = [], indent
    for i, item in enumerate(items):
        piece = item + ("," if i < len(items) - 1 else "")
        if len(cur) + len(piece) + 1 > width and cur.strip():
            lines.append(cur.rstrip())
            cur = indent
        cur += piece + " "
    if cur.strip():
        lines.append(cur.rstrip())
    return lines


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--catalog", help="a copy of function-catalog.xml (SHA-256 checked)")
    ap.add_argument("--check", action="store_true",
                    help="write nothing; exit code 1 if the include file is not up to date")
    ap.add_argument("--catalog40", help="a copy of the function-catalog.xml of the 4.0 draft (SHA-256 checked)")
    args = ap.parse_args()
    functions = read_functions()
    forms, stray = read_catalog_forms(load_catalog(args.catalog, CACHE, CATALOG_URL, CATALOG_SHA256))
    root_40 = load_catalog(args.catalog40, CACHE_40, CATALOG_40_URL, CATALOG_40_SHA256)
    catalog_40 = read_catalog_40(root_40)
    rows = apply_overlay(functions, forms, stray, catalog_40)
    text_40 = table_40(rows_40(functions, catalog_40, rows), record_types(root_40))

    out = []
    out.append("{ LandrixXml - dependency-free XML library for Delphi and Free Pascal.")
    out.append("")
    out.append("  Copyright (c) 2026 Landrix Software")
    out.append("  Licensed under the MIT License. See the LICENSE file in the project root")
    out.append("  or https://opensource.org/licenses/MIT for the full license text.")
    out.append("")
    out.append("  GENERATED by tools/gen-xpath-signatures.py - do not edit.")
    out.append("")
    out.append("  The signatures of the built-in functions, one row per form (arity)")
    out.append("  and the profiles that have it; the rows of a function follow each")
    out.append("  other in the order of TLandrixXmlXPathFunctionId, SignatureFirst")
    out.append("  holds the first. The parameters of a row are SignatureParams from")
    out.append("  FirstParam on, Arity of them. Source: the function")
    out.append("  catalog of XPath and XQuery Functions and Operators 3.1")
    out.append("  (function-catalog.xml, github.com/w3c/qtspecs commit")
    out.append("  " + COMMIT + "),")
    out.append("  Copyright (c) 2017 W3C (MIT, ERCIM, Keio, Beihang), used under the")
    out.append("  W3C Document License (https://www.w3.org/copyright/document-license/);")
    out.append("  and the overlay tools/xpath-signatures-overlay.txt. The functions of")
    out.append("  profile xppXPath40 only have one row, their longest form, from the")
    out.append("  catalog of the 4.0 draft (see LandrixXmlXPathSignatures40.inc). }")
    out.append("")
    out.append("const")
    out.append("  SignatureCount = %d;" % len(rows))
    out.append("  Signatures: array[0..SignatureCount - 1] of TSignatureRow = (")
    first = {}
    params = []
    for n, (ident, arity, form) in enumerate(rows):
        first.setdefault(ident, n)
        if form["props"] is None:
            fail("%s#%d: no properties in the catalog" % (ident, arity))
        props = [pas for cat, pas in PROPERTIES if cat in form["props"]]
        profiles = [p for p in PROFILES if p in form["profiles"]]
        # XPath 4.0 starts from the forms of 3.1
        if "xppXPath31" in profiles or PROFILE_40 in form["profiles"]:
            profiles.append(PROFILE_40)
        fields = [
            "Id: %s" % ident,
            "Profiles: [%s]" % ", ".join(profiles),
            "Arity: %d" % arity,
            "Variadic: %s" % ("True" if form["variadic"] else "False"),
            "FirstParam: %d" % len(params),
            "ResultType: %s" % literal(form["result"]),
            "Properties: [%s]" % ", ".join(props),
        ]
        text = "(" + "; ".join(fields) + ")" + ("," if n < len(rows) - 1 else "")
        out.extend(wrap_row(text))
        for name, t, default in zip(form["names"], form["types"], form["defaults"]):
            params.append("(Name: %s; SequenceType: %s; ContextDefault: %s)"
                          % (literal(name), literal(t), "True" if default == "." else "False"))
    out.append("  );")
    out.append("")
    out.append("  SignatureParamCount = %d;" % len(params))
    out.append("  SignatureParams: array[0..SignatureParamCount - 1] of TSignatureParamRow = (")
    for n, text in enumerate(params):
        out.extend(wrap_row(text + ("," if n < len(params) - 1 else "")))
    out.append("  );")
    out.append("")
    out.append("  SignatureFirst: array[TLandrixXmlXPathFunctionId] of Integer = (")
    out.extend(wrap([str(first[i]) for i, _, _ in functions], "    "))
    out.append("  );")
    text = "\r\n".join(out) + "\r\n"
    for path, content in ((OUT, text), (OUT_40, text_40)):
        if args.check:
            with open(path, encoding="utf-8", newline="") as f:
                if f.read() != content:
                    fail("%s is not up to date; run tools/gen-xpath-signatures.py" % os.path.relpath(path, ROOT))
        else:
            with open(path, "w", encoding="utf-8", newline="") as f:
                f.write(content)
    if not args.check:
        print("%s: %d rows for %d functions" % (os.path.relpath(OUT, ROOT), len(rows), len(functions)))
        print("%s: %d functions" % (os.path.relpath(OUT_40, ROOT), len(functions)))


def table_40(rows, records):
    out = []
    out.append("{ LandrixXml - dependency-free XML library for Delphi and Free Pascal.")
    out.append("")
    out.append("  Copyright (c) 2026 Landrix Software")
    out.append("  Licensed under the MIT License. See the LICENSE file in the project root")
    out.append("  or https://opensource.org/licenses/MIT for the full license text.")
    out.append("")
    out.append("  GENERATED by tools/gen-xpath-signatures.py - do not edit.")
    out.append("")
    out.append("  The parameters of the built-in functions in XPath 4.0 (profile")
    out.append("  xppXPath40), one row per function: row N is that of the")
    out.append("  TLandrixXmlXPathFunctionId with the ordinal N. Its parameters are")
    out.append("  Signature40Params from FirstParam on, Count of them, the first")
    out.append("  Required of them without a default; Default is the default expression")
    out.append("  ('' for an optional parameter: the draft gives a second signature")
    out.append("  instead), Focus whether its value depends on the focus. SequenceType")
    out.append("  is the type an argument is converted to before the call ('': the type")
    out.append("  of the form of XPath 3.1, nothing to do), Empty the expression that")
    out.append("  stands for the empty sequence where the function does not take it;")
    out.append("  ResultType '' is that of the form. A variadic")
    out.append("  function takes any number of its last parameter. RecordTypes40 are the")
    out.append("  labeled record types in the namespace fn: the local name and the fields")
    out.append("  as a simple record type. Source: the function")
    out.append("  catalog of XPath and XQuery Functions and Operators 4.0, draft of 16")
    out.append("  December 2026 (" + CATALOG_40_URL.replace("function-catalog.xml", ""))
    out.append("  function-catalog.xml), Copyright (c) 2000 W3C (MIT, ERCIM, Keio,")
    out.append("  Beihang), used under the W3C Document License")
    out.append("  (https://www.w3.org/copyright/document-license/). }")
    out.append("")
    out.append("const")
    out.append("  Signature40Count = %d;" % len(rows))
    out.append("  Signatures40: array[0..Signature40Count - 1] of TSignature40Row = (")
    params = []
    for n, (_, name, ps, required, variadic, types, result_type) in enumerate(rows):
        out.append("    { %s }" % name)
        out.extend(wrap_row("(Required: %d; Count: %d; FirstParam: %d; Variadic: %s; ResultType: %s)%s"
                            % (required, len(ps), len(params), "True" if variadic else "False",
                               literal(result_type),
                               "," if n < len(rows) - 1 else "")))
        for pname, default in ps:
            params.append("(Name: %s; Default: %s; Focus: %s; SequenceType: %s; Empty: %s)"
                          % ((literal(pname), literal(default or ""), DEFAULTS_40.get(default, False))
                             + tuple(literal(t) for t in types.get(pname, ("", "")))))
    out.append("  );")
    out.append("")
    out.append("  Signature40ParamCount = %d;" % len(params))
    out.append("  Signature40Params: array[0..Signature40ParamCount - 1] of TSignature40ParamRow = (")
    for n, text in enumerate(params):
        out.extend(wrap_row(text + ("," if n < len(params) - 1 else "")))
    out.append("  );")
    out.append("")
    out.append("  RecordType40Count = %d;" % len(records))
    out.append("  RecordTypes40: array[1..RecordType40Count] of TRecordType40Row = (")
    for n, (name, fields) in enumerate(records):
        out.append("    (LocalName: %s;" % literal(name))
        pieces = [f + " as " + t + ("," if i < len(fields) - 1 else ")") for i, (f, t) in enumerate(fields)]
        lines = [literal(("record(" if i == 0 else " ") + piece) for i, piece in enumerate(pieces)]
        for i, line in enumerate(lines):
            end = " +" if i < len(lines) - 1 else ")" + ("," if n < len(records) - 1 else "")
            out.append(("      Fields: " if i == 0 else "        ") + line + end)
    out.append("  );")
    return "\r\n".join(out) + "\r\n"


def wrap_row(text, width=110):
    """One row, broken after a field separator when it is too long."""
    parts = text.split("; ")
    lines, cur = [], "    "
    for i, part in enumerate(parts):
        piece = part + (";" if i < len(parts) - 1 else "")
        if len(cur) + len(piece) + 1 > width and cur.strip():
            lines.append(cur.rstrip())
            cur = "      "
        cur += piece + " "
    lines.append(cur.rstrip())
    return lines


if __name__ == "__main__":
    main()
