#!/usr/bin/env python3
"""Run the W3C XPath/XQuery test suite QT3 (XPath cases) against LandrixXml.

Downloads the suite at a pinned commit into tests/data/qt3-suite/
(git-ignored, not redistributed), selects the test cases that apply to
the profile (XPath 2.0, or XPath 3.1 for the Saxon profile) and lets
the helper tests/LandrixXmlQt3.dpr evaluate them; this script checks
the assertions and compares the outcome with the committed baseline of
the profile (tests/data/qt3-baseline.txt, qt3-baseline-saxon.txt).

The profile xpath40 (XPath 4.0, experimental) runs the suite of the QT4
community group instead (qt4cg/qt4tests, pinned commit, into
tests/data/qt4-suite/, git-ignored; baseline tests/data/qt4-baseline.txt).
A case that expects an error may pass by accident as long as its syntax
or function is missing: the run prints how many of the passing cases
ended in an error (rightly or by accident).

Applicability: the dependencies of the test set and of the test case
must all hold (the tokens of one spec value are alternatives): spec
XP20 or XP20+ (profile saxon: XP20+, XP30+, XP31 or XP31+; xpath40: XP20+,
XP30+, XP31+, XP40 or XP40+), no optional feature but
namespace-axis (profiles saxon and xpath40: also higherOrderFunctions), XML 1.0 (fifth edition), XSD 1.0 (saxon and xpath40: 1.1), the normalization forms NFC,
NFD, NFKC and NFKD (not FULLY-NORMALIZED).
Text resources (unparsed-text, json-doc) are registered with the helper
under their URI, with the encoding the catalog gives them; so is a file
that a case names in a string literal as the first argument of one of
these functions (a URI relative to the test set, its static base URI;
a file within the suite). Environments
with schemas, typed sources, collections, collations (except
html-ascii-case-insensitive in the profiles saxon and xpath40)
or decimal formats are not provided; the profile xpath40 leaves out only
the cases that call format-number and use a decimal format of their
environment (it declares the default one, or the case names it).

Assertions: values are checked here from the typed lines the helper
writes (type and string value per item), so that the engine does not
judge itself: assert-true/false (a single xs:boolean), assert-empty,
assert-count, assert-string-value, assert-type (from the item types),
error codes (as expanded names: see error_code), and assert-eq/assert-deep-eq/assert-permutation against
the expected expression evaluated on its own. Only assert (an XPath
expression over $result) and an assert-type whose type is not read here
($result instance of T) are evaluated by the engine. Maps and arrays
come as one line each with the normal form of their content (entries
sorted by key, values and members recursively; tools/xdmform.py):
assert-deep-eq and assert-permutation compare them as deep-equal does
(map keys by op:same-key, in any order; nodes inside, keys of the g
types and a function item against a map or array are not compared
here), assert-eq atomizes an array to its flattened members (a map
fails, FOTY0013), assert-string-value and assert-true fail on them (no
string value, FOTY0014; not an xs:boolean), assert-count counts each as
one item, and assert-type reads map(*), array(*), map(K, V) and array(T)
(also nested; function(*) matches them too) when K, V and T are types
read here. assert-xml: the
helper writes the subtrees of the result nodes, the expected XML is
parsed here with expat, and both are compared exactly as the XML
serialization of the sequence (arrays flattened, adjacent atomic values
separated by a space, a document node by its children, adjacent text
merged, white space around the only element of a document left out; a map or function item fails, SENR0001): names
with prefix (unless ignore-prefixes), attributes as a set, text,
comments and processing instructions; namespace declarations are not
compared. The serialization assertions (serialization-matches,
assert-serialization-error) are not supported yet.

Outcomes: pass; wrong-code (an error was expected, another code came);
fail (with the error our engine raised, or "value"); assertion-error
(the engine could not evaluate an assert expression);
assertion-unsupported; excluded (not applicable, with the reason);
harness-error (crash, timeout, setup; an exception while planning
the case, reading its helper lines or checking it, the run goes on).

Usage:
  python tools/run-qt3.py [--exe PATH] [--filter PREFIX] [--jobs N]
                          [--profile xpath20|saxon|xpath40] [--update-baseline]
                          [--force-baseline] [--verbose] [--sets [N]] [--self-test]
Build the helper first, e.g.
  ./tools/build.ps1 fpc322-win64 -Program tests/LandrixXmlQt3.dpr -NoRun
Exit code: 0 if no baseline case got worse, no harness error occurred
(a helper that crashes or hangs after its last case counts as one) and
no case met the signature check of a helper built with
LANDRIXXML_CHECK_SIGNATURES (in any value, whatever the case's outcome); a
missing or empty baseline file fails the run. --update-baseline needs the
whole suite and refuses on harness errors and, without --force-baseline,
when baseline cases got worse. A whole run of the Saxon profile also
checks the regression list of the XPath fuzzer (python
tools/fuzz-xpath.py --regress, tests/data/xpath/fuzz-regress.txt).
Results per case: build/qt3/results-PROFILE.txt; per test set (pass /
applicable, rate, change to the baseline): build/qt3/sets-PROFILE.txt. A
set with fewer passing cases than its baseline is printed as SET DOWN;
--sets lists the N sets (default 25) with the most cases that do not pass.
--self-test checks the assertion checks on made-up results.
"""

import argparse
import collections
import concurrent.futures
import decimal
import hashlib
import http.client
import io
import os
import pathlib
import re
import subprocess
import sys
import tarfile
import time
import urllib.error
import urllib.request
import xml.etree.ElementTree as ET
import xml.parsers.expat
from fractions import Fraction

# the shared module next to this script (also with python -m)
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import suitesets  # noqa: E402
import xdmform  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
COMMIT = "201a6e466940cdfc727f4babfedcde5332b9f578"
URL = "https://codeload.github.com/w3c/qt3tests/tar.gz/" + COMMIT
CATALOG_SHA256 = "d65d6fb5e77776a537db32ca59554cbf00388a38f2c532866691de9e668e88ea"
SUITE_DIR = os.path.join(ROOT, "tests", "data", "qt3-suite")
SUITE = os.path.join(SUITE_DIR, "qt3tests-" + COMMIT)
BASELINES = {"xpath20": os.path.join(ROOT, "tests", "data", "qt3-baseline.txt"),
             "saxon": os.path.join(ROOT, "tests", "data", "qt3-baseline-saxon.txt"),
             "xpath40": os.path.join(ROOT, "tests", "data", "qt4-baseline.txt")}
BASELINE = BASELINES["xpath20"]
# the suite of the profile xpath40 (main() puts it in place of the one above)
QT4_COMMIT = "1b35b8364e8d2ccf4c9a7aa3522b3efb725120a1"
QT4_URL = "https://codeload.github.com/qt4cg/qt4tests/tar.gz/" + QT4_COMMIT
QT4_CATALOG_SHA256 = "10f2b84e557d7fa409141d91f7588cb30d2b8ee0e487209ed6eda985bb8b218c"
QT4_SUITE_DIR = os.path.join(ROOT, "tests", "data", "qt4-suite")
SUITE_NAME = "QT3"
WORK = os.path.join(ROOT, "build", "qt3")
HARNESS_VERSION = "11"
ERROR_NS = "http://www.w3.org/2005/xqt-errors"
PROFILE = "xpath20"
NS = "{http://www.w3.org/2010/09/qt-fots-catalog}"

# Cases whose outcome depends on the platform: neither in the baseline nor
# a regression, reported on their own.
PLATFORM_DEPENDENT = {
    "fn-count/cbcl-count-001": "10^7 items do not fit into a 32-bit process",
}

# Cases of the QT4 suite that cannot be set up: the reason they are left out.
NOT_PROVIDED = {
    "fn-serialize/serialize-xml-canonical-5": "source with DTD entities",
}

# Spec tokens per profile: the XPath 2.0 profile runs the XPath 2.0 cases, the
# Saxon profile those of an XPath 3.1 processor (Saxon HE 12 evaluates XPath
# 3.1 also in XSLT 2.0 stylesheets), so cases of XPath 2.0 only drop out.
SPECS_BY_PROFILE = {"xpath20": {"XP20", "XP20+"},
                    "saxon": {"XP20+", "XP30+", "XP31", "XP31+"},
                    "xpath40": {"XP20+", "XP30+", "XP31+", "XP40", "XP40+"}}
SPECS = SPECS_BY_PROFILE["xpath20"]
# Optional features per profile: Saxon HE 12 has higher-order functions.
FEATURES_BY_PROFILE = {"xpath20": {"namespace-axis"}, "saxon": {"namespace-axis", "higherOrderFunctions"},
                       "xpath40": {"namespace-axis", "higherOrderFunctions"}}
FEATURES = FEATURES_BY_PROFILE["xpath20"]
XML_VERSIONS = {"1.0", "1.0:5+"}
# the Saxon profile has the types and the year 0 of XSD 1.1
HTML_COLLATION = "http://www.w3.org/2005/xpath-functions/collation/html-ascii-case-insensitive"
XSD_VERSIONS_BY_PROFILE = {"xpath20": {"1.0"}, "saxon": {"1.1"}, "xpath40": {"1.1"}}
XSD_VERSIONS = XSD_VERSIONS_BY_PROFILE["xpath20"]
NORMALIZATION_FORMS = {"NFC", "NFD", "NFKC", "NFKD"}


def read_url(url, timeout=120):
    """The body of url; a failed request is retried, as runners lose DNS now and then.
    An HTTP client error other than 408 and 429 fails at once."""
    for attempt in range(4):
        try:
            with urllib.request.urlopen(url, timeout=timeout) as resp:
                return resp.read()
        except (OSError, http.client.HTTPException) as e:
            permanent = (isinstance(e, urllib.error.HTTPError) and 400 <= e.code < 500
                         and e.code not in (408, 429))
            if permanent or attempt == 3:
                raise
            print("download failed (%s), retrying" % e)
            time.sleep(10 * (attempt + 1))


def download():
    os.makedirs(SUITE_DIR, exist_ok=True)
    print("downloading", URL)
    data = read_url(URL)
    with tarfile.open(fileobj=io.BytesIO(data), mode="r:gz") as tar:
        for member in tar.getmembers():
            name = os.path.normpath(member.name)
            if name.startswith("..") or os.path.isabs(name) or not (member.isfile() or member.isdir()):
                sys.exit("unexpected archive member: " + member.name)
        tar.extractall(SUITE_DIR)


def check_catalog():
    with open(os.path.join(SUITE, "catalog.xml"), "rb") as f:
        digest = hashlib.sha256(f.read()).hexdigest()
    if digest != CATALOG_SHA256:
        sys.exit("catalog.xml has SHA-256 %s, expected %s" % (digest, CATALOG_SHA256))


# --- applicability ---------------------------------------------------------

def dependency_problem(dep):
    kind, value = dep.get("type"), dep.get("value", "")
    satisfied = dep.get("satisfied", "true") == "true"
    tokens = set(value.split())
    if kind == "spec":
        have = bool(tokens & SPECS)
    elif kind == "feature":
        have = bool(tokens & FEATURES)
    elif kind == "xml-version":
        have = bool(tokens & XML_VERSIONS)
    elif kind == "xsd-version":
        have = bool(tokens & XSD_VERSIONS)
    elif kind == "unicode-normalization-form":
        have = bool(tokens & NORMALIZATION_FORMS)
    else:
        have = None
    if have is None:
        return "dependency %s %s" % (kind, value)
    if have != satisfied:
        return "%s %s%s" % (kind, value, "" if satisfied else " (not)")
    return None


# --- environments ----------------------------------------------------------

class Environment:
    def __init__(self, el, base):
        self.problem = None
        self.source = None
        self.vars = []
        self.docs = []
        # text resources (unparsed-text, json-doc): (uri, encoding or "-", path)
        self.resources = []
        self.ns = []
        self.params = []
        # the local names of its decimal formats, "" for the default one
        # (accepted in the profile xpath40 only)
        self.decimal_formats = []
        # the static base URI: None if not given, "" for #UNDEFINED
        self.base_uri = None
        for ch in el:
            tag = ch.tag.replace(NS, "")
            if tag == "source":
                if ch.get("validation") not in (None, "skip"):
                    self.problem = "typed source"
                    continue
                path = os.path.join(base, ch.get("file", ""))
                role = ch.get("role")
                if role and ch.get("uri"):
                    # doc(uri) must return the same document: not provided yet
                    self.problem = "source with role and uri"
                elif role == ".":
                    self.source = path
                elif role and role.startswith("$"):
                    self.vars.append((role[1:], path))
                elif ch.get("uri"):
                    self.docs.append((ch.get("uri"), path))
                else:
                    self.problem = "source without role"
            elif tag == "param":
                if ch.get("select") is None or ch.get("source"):
                    self.problem = "param without select"
                else:
                    self.params.append((ch.get("name"), ch.get("select")))
            elif tag == "static-base-uri":
                uri = ch.get("uri", "")
                self.base_uri = "" if uri == "#UNDEFINED" else uri
            elif tag == "namespace":
                self.ns.append((ch.get("prefix"), ch.get("uri")))
            elif tag == "resource":
                if not ch.get("uri") or not ch.get("file"):
                    self.problem = "resource without uri or file"
                else:
                    self.resources.append((ch.get("uri"), ch.get("encoding") or "-",
                                           os.path.join(base, ch.get("file"))))
            elif tag == "description" or tag == "created" or tag == "modified":
                pass
            elif (tag == "collation" and PROFILE != "xpath20" and ch.get("uri") == HTML_COLLATION
                  and ch.get("default") != "true"):
                pass                    # built in
            elif tag == "decimal-format" and PROFILE == "xpath40":
                self.decimal_formats.append((ch.get("name") or "").rpartition(":")[2])
            else:
                self.problem = "environment " + tag


# --- the cases ---------------------------------------------------------------

class Case:
    def __init__(self, test_set, name, category):
        self.test_set = test_set
        self.name = name
        self.category = category
        self.excluded = None
        self.env = None
        self.expr = None
        self.result = None
        self.checks = []
        self.values = []
        # assertion element (id) -> number of its check or value; for
        # assert-xml the expected XML (text inline, bytes from a file)
        self.idx = {}
        self.serialize = False
        # the static base URI: the environment's, else the URI of the test
        # set file
        self.base_uri = ""
        # text resources named relative to the test set: (uri, "-", path)
        self.resources = []
        # XML documents named so: (uri, path)
        self.docs = []
        # an exception while planning the case: a harness error, not run
        self.harness = None
        # the expression ended in an error (whatever was expected)
        self.gave_error = False
        self.outcome = None
        self.detail = ""

    @property
    def key(self):
        return self.test_set + "/" + self.name


def plan_assertion(case, el, base):
    """Number the checks and values the assertion tree needs (case.idx)."""
    tag = el.tag.replace(NS, "")
    if tag in ("any-of", "all-of", "not"):
        for ch in el:
            plan_assertion(case, ch, base)
    elif tag == "assert-xml":
        case.serialize = True
        if el.get("file"):
            with open(os.path.join(base, el.get("file")), "rb") as f:
                case.idx[id(el)] = f.read()
        else:
            case.idx[id(el)] = el.text or ""
    elif tag == "assert":
        text = el.text or ""
        if PROFILE == "xpath40":
            # some checks of QT4 have the result as the context value too
            text = "$result -> (" + text + "\n)"
        case.checks.append(text)
        case.idx[id(el)] = len(case.checks)
    elif tag == "assert-type":
        # a type the driver cannot read is checked by the helper
        t = " ".join((el.text or "").split())
        if t != "empty-sequence()" and not type_readable(t.rstrip("?*+").strip()):
            case.checks.append("$result instance of " + t)
            case.idx[id(el)] = len(case.checks)
    elif tag in ("assert-eq", "assert-deep-eq", "assert-permutation"):
        case.values.append(el.text or "")
        case.idx[id(el)] = len(case.values)


# the first argument of unparsed-text and the others as a string literal
# of a relative URI (no scheme, query or fragment), resolved against the
# test set's folder (the default static base URI); the file must lie
# within the suite. The evaluator looks a resource up by the URI as the
# expression writes it, so the file is registered under the literal.
TEXT_LITERAL = re.compile(r"(?:unparsed-text(?:-lines|-available)?|json-doc)\(\s*"
                          r"(?:'([^':?#]+)'|\"([^\":?#]+)\")")
# the name of a CSV file anywhere in the expression (csv-doc), in the
# profile xpath40 only
CSV_LITERAL = re.compile(r"([\w./-]+\.csv)()")
# the same for the XML documents of doc and doc-available and the bytes of
# unparsed-binary, in the profile xpath40 only
DOC_LITERAL = re.compile(r"\b(doc|doc-available|unparsed-binary)\(\s*"
                         r"(?:'([^':?#]+)'|\"([^\":?#]+)\")")


def load_cases(filt):
    catalog = ET.parse(os.path.join(SUITE, "catalog.xml")).getroot()
    global_envs = {}
    for e in catalog.findall(NS + "environment"):
        global_envs[e.get("name")] = Environment(e, SUITE)
    cases = []
    for ts in catalog.findall(NS + "test-set"):
        name, file = ts.get("name"), ts.get("file")
        if filt and not name.startswith(filt):
            continue
        path = os.path.join(SUITE, file)
        base = os.path.dirname(path)
        root = ET.parse(path).getroot()
        set_envs = {}
        for e in root.findall(NS + "environment"):
            if e.get("name"):
                set_envs[e.get("name")] = Environment(e, base)
        set_deps = root.findall(NS + "dependency")
        for tc in root.findall(NS + "test-case"):
            case = Case(name, tc.get("name"), file.split("/")[0])
            cases.append(case)
            for dep in set_deps + tc.findall(NS + "dependency"):
                problem = dependency_problem(dep)
                if problem:
                    case.excluded = problem
                    break
            if PROFILE == "xpath40" and case.excluded is None:
                case.excluded = NOT_PROVIDED.get(case.key)
            if case.excluded:
                continue
            env = tc.find(NS + "environment")
            if env is not None:
                ref = env.get("ref")
                if ref:
                    case.env = set_envs.get(ref) or global_envs.get(ref)
                    if case.env is None:
                        case.excluded = "unknown environment " + ref
                        continue
                else:
                    case.env = Environment(env, base)
                if case.env.problem:
                    case.excluded = case.env.problem
                    continue
            case.base_uri = pathlib.Path(os.path.abspath(path)).as_uri()
            if case.env is not None and case.env.base_uri is not None:
                case.base_uri = case.env.base_uri
            test = tc.find(NS + "test")
            if test is None or test.get("file"):
                case.excluded = "test in a file"
                continue
            case.expr = test.text or ""
            text = "".join(tc.itertext())
            if (case.env is not None and "format-number" in text and
                    any(n == "" or re.search("['\":}]\\s*" + re.escape(n) + "\\s*['\"]", text)
                        for n in case.env.decimal_formats)):
                case.excluded = "environment decimal-format"
                continue
            # only with the default base URI (the test set file): with
            # #UNDEFINED a relative URI has nothing to be resolved against,
            # with an explicit base the environment names its resources
            literals = list(TEXT_LITERAL.finditer(case.expr))
            if PROFILE == "xpath40" and "csv-doc(" in case.expr:
                literals += CSV_LITERAL.finditer(case.expr)
            if case.env is not None and case.env.base_uri is not None:
                literals = []
            for m in literals:
                uri = m.group(1) or m.group(2)
                res = os.path.normcase(os.path.realpath(os.path.join(base, uri)))
                root = os.path.normcase(os.path.realpath(SUITE))
                if res.startswith(root + os.sep) and os.path.isfile(res):
                    case.resources.append((uri, "-", res))
            literals = DOC_LITERAL.finditer(case.expr)
            if PROFILE != "xpath40" or case.env is not None and case.env.base_uri is not None:
                literals = []
            for m in literals:
                uri = m.group(2) or m.group(3)
                res = os.path.normcase(os.path.realpath(os.path.join(base, uri)))
                root = os.path.normcase(os.path.realpath(SUITE))
                if not res.startswith(root + os.sep) or not os.path.isfile(res):
                    continue
                if m.group(1) == "unparsed-binary":
                    case.resources.append((uri, "-", res))
                elif res.endswith(".xml") and (uri, res) not in case.docs:
                    case.docs.append((uri, res))
            case.result = list(tc.find(NS + "result"))[0]
            try:
                plan_assertion(case, case.result, base)
            except Exception as e:
                case.harness = "planning: %s: %s" % (type(e).__name__, e)
    return cases


# --- helper protocol ---------------------------------------------------------

def esc(s, spaces=False):
    out = []
    for ch in s:
        if ord(ch) < 32 or ch == chr(92) or (spaces and ch == " "):
            out.append(chr(92) + "x%02X" % ord(ch))
        else:
            out.append(ch)
    return "".join(out)


ESC_RE = re.compile(re.escape(chr(92)) + "x([0-9A-Fa-f]{2})")


def unesc(s):
    return ESC_RE.sub(lambda m: chr(int(m.group(1), 16)), s)


def job_text(cases, profile):
    lines = []
    for c in cases:
        lines.append("case " + esc(c.name, True))
        if profile != "xpath20":
            lines.append("profile " + profile)
        if c.serialize:
            lines.append("serialize")
        if c.base_uri:
            lines.append("base " + esc(c.base_uri))
        env = c.env
        if env:
            if env.source:
                lines.append("source " + esc(env.source))
            for n, p in env.vars:
                lines.append("var %s %s" % (esc(n, True), esc(p)))
            for u, p in env.docs:
                lines.append("doc %s %s" % (esc(u, True), esc(p)))
            for u, e, p in env.resources:
                lines.append("resource %s %s %s" % (esc(u, True), esc(e, True), esc(p)))
            for prefix, uri in env.ns:
                lines.append("ns %s %s" % (esc(prefix, True), esc(uri)))
            for n, s in env.params:
                lines.append("param %s %s" % (esc(n, True), esc(s)))
        # the assertions are XQuery 3.1 or 4.0, which predeclares the prefixes map,
        # array and math; for them only (not the expression), unless the
        # environment binds the prefix. The expressions of the QT4 suite use
        # these prefixes without a declaration (the host provides them).
        if profile != "xpath20":
            bound = set(prefix for prefix, uri in env.ns) if env else set()
            for prefix, uri in (("map", "http://www.w3.org/2005/xpath-functions/map"),
                                ("array", "http://www.w3.org/2005/xpath-functions/array"),
                                ("math", "http://www.w3.org/2005/xpath-functions/math")):
                if prefix not in bound:
                    lines.append("%s %s %s" % ("ns" if profile == "xpath40" else "assertns", prefix, esc(uri)))
        for u, p in c.docs:
            lines.append("doc %s %s" % (esc(u, True), esc(p)))
        for u, e, p in c.resources:
            lines.append("resource %s %s %s" % (esc(u, True), esc(e, True), esc(p)))
        lines.append("expr " + esc(c.expr))
        for x in c.checks:
            lines.append("check " + esc(x))
        for x in c.values:
            lines.append("value " + esc(x))
        lines.append("run")
    return "\n".join(lines) + "\n"


def parse_output(text):
    """{case name: {tag: value}}; a value is ("error", code, msg) or a list
    of items (type, name, string; a map or array as tools/xdmform.py
    parses it); "done" marks a complete case. With serialize, "T" + tag
    maps the index of a node item to the tree lines of its subtree
    (tree_events reads them), and the index of an array to the lines
    "member N" (N the position of a node among the flattened members)
    each followed by the tree lines of that node. A line that cannot be
    read (or any other exception while reading it) gives the case the
    key "harness" (a harness error); the run goes on."""
    out = collections.OrderedDict()
    cur = None
    for line in text.split("\n"):
        if not line:
            continue
        head, _, rest = line.partition(" ")
        if head == "case":
            cur = {"done": False}
            out[unesc(rest)] = cur
        elif cur is None:
            continue
        elif head == "done":
            cur["done"] = True
        elif head == "setup":
            cur["setup"] = unesc(rest.partition(" ")[2])
        else:
            try:
                read_value_line(cur, head, rest, line)
            except Exception as e:
                # an unreadable line or a defect of the checks: a harness
                # error of this case (judge), the run goes on
                cur.setdefault("harness", "helper output: %s: %s: %s" % (type(e).__name__, e, line[:200]))
    return out


def read_value_line(cur, head, rest, line):
    """One line of a value (head R, C1.., V1..) into the case result cur."""
    kind, _, rest = rest.partition(" ")
    if isinstance(cur.get(head), tuple) and kind != "count":
        # the rest of a value already judged (a map or array too deep)
        return
    if kind == "count":
        cur[head] = []
    elif kind in ("error", "exception"):
        code, _, msg = rest.partition(" ")
        cur[head] = (kind, code, unesc(msg))
    elif kind == "node":
        nk, _, rest = rest.partition(" ")
        name, _, value = rest.partition(" ")
        cur.setdefault(head, []).append(("node:" + nk, unesc(name), unesc(value)))
    elif kind == "xs:QName":
        # the expanded name, then the string value (prefix:local)
        name, sep, value = rest.partition(" ")
        if not sep or not name.startswith("Q{"):
            raise SystemExit("helper output: xs:QName without its expanded name "
                             "(an older helper?): " + line)
        cur.setdefault(head, []).append((kind, unesc(name), unesc(value)))
    elif kind == "function(*)":
        # a function item: its name (Q{uri}local, "-" for none)
        # and its arity; it has no string value
        name, _, arity = rest.partition(" ")
        name = None if name == "-" else unesc(name)
        cur.setdefault(head, []).append((kind, name, arity))
    elif kind in ("map(*)", "array(*)"):
        # the normal form of the whole map or array
        try:
            item = xdmform.parse(unesc(rest), MAX_DEPTH)
            if item[0] != kind:
                raise ValueError("a %s line with another item" % kind)
            check_container(item)
        except xdmform.TooDeep as e:
            # fails this case only (the checks recurse per level)
            cur[head] = ("exception", "depth-limit", str(e))
            return
        cur.setdefault(head, []).append(item)
    elif kind == "tree":
        trees = cur.setdefault("T" + head, {})
        trees.setdefault(len(cur[head]) - 1, []).append(rest)
    else:
        cur.setdefault(head, []).append((kind, None, unesc(rest)))


# maps and arrays nested deeper fail their case (the checks recurse)
MAX_DEPTH = 100

def check_container(item):
    """ValueError if a map or array the helper wrote is not a value: two
    keys of one map that are the same key (op:same-key, or the same type
    and form for a key without an identity here). Numbers are checked
    by the reader (tools/xdmform.py)."""
    todo = [item]
    while todo:
        t, n, v = todo.pop()
        if t == "array(*)":
            for m in n:
                todo.extend(m)
        elif t == "map(*)":
            seen = set()
            for k, vs in n:
                todo.append(k)
                todo.extend(vs)
                ident = key_identity(k)
                if ident is None:
                    ident = ("form", xdmform.form(k))
                if ident in seen:
                    raise ValueError("two keys of a map are the same key: " + xdmform.form(k))
                seen.add(ident)


# key in the results of run_set for a crash or hang after the last case
EXIT_KEY = "\x00exit"


def run_set(exe, cases, timeout_per_case, profile):
    """Run the cases of one test set; resume after a crash or timeout."""
    os.makedirs(os.path.join(WORK, "jobs"), exist_ok=True)
    name = cases[0].test_set
    job = os.path.join(WORK, "jobs", "%s.%s.job" % (name, profile))
    with open(job, "w", encoding="utf-8", newline="\n") as f:
        f.write(job_text(cases, profile))
    results = {}
    first = 0
    attempt = 0
    while first < len(cases):
        attempt += 1
        out = os.path.join(WORK, "jobs", "%s.%s.%d.out" % (name, profile, attempt))
        # never read the output of an earlier run
        if os.path.exists(out):
            os.remove(out)
        problem = None
        try:
            proc = subprocess.run([exe, job, out, str(first)], stdout=subprocess.DEVNULL,
                                  stderr=subprocess.DEVNULL,
                                  timeout=10 + timeout_per_case * (len(cases) - first))
            if proc.returncode != 0:
                problem = "exit code %d" % proc.returncode
        except subprocess.TimeoutExpired:
            problem = "timeout"
        text = ""
        if os.path.exists(out):
            with open(out, encoding="utf-8", errors="replace", newline="") as f:
                text = f.read()
        parsed = parse_output(text)
        done = 0
        for k in range(first, len(cases)):
            r = parsed.get(cases[k].name)
            if r is None or not r["done"]:
                break
            results[cases[k].name] = r
            done += 1
        first += done
        if first < len(cases):
            # the case after the last complete one crashed or hung
            results[cases[first].name] = {"harness": problem or "crash"}
            first += 1
        elif problem:
            # every case is complete, but the helper crashed or hung while
            # shutting down; main() counts this as a harness error
            results[EXIT_KEY] = "%s: %s after the last case" % (name, problem)
    return results


# --- values ------------------------------------------------------------------

# the types derived from xs:integer and the type each one restricts
INTEGER_BASES = {
    "xs:nonPositiveInteger": "xs:integer", "xs:negativeInteger": "xs:nonPositiveInteger",
    "xs:long": "xs:integer", "xs:int": "xs:long", "xs:short": "xs:int", "xs:byte": "xs:short",
    "xs:nonNegativeInteger": "xs:integer", "xs:unsignedLong": "xs:nonNegativeInteger",
    "xs:unsignedInt": "xs:unsignedLong", "xs:unsignedShort": "xs:unsignedInt",
    "xs:unsignedByte": "xs:unsignedShort", "xs:positiveInteger": "xs:nonNegativeInteger",
}
NUMERIC = {"xs:integer", "xs:decimal", "xs:double", "xs:float"} | set(INTEGER_BASES)
# the types derived from xs:string and the type each one restricts
STRING_BASES = {
    "xs:normalizedString": "xs:string", "xs:token": "xs:normalizedString",
    "xs:language": "xs:token", "xs:NMTOKEN": "xs:token", "xs:Name": "xs:token",
    "xs:NCName": "xs:Name", "xs:ID": "xs:NCName", "xs:IDREF": "xs:NCName", "xs:ENTITY": "xs:NCName",
}
STRINGS = {"xs:string", "xs:anyURI", "xs:untypedAtomic"} | set(STRING_BASES)


def to_float32(x):
    """The binary32 value nearest to x (a float or an exact decimal.Decimal,
    rounded once), as a Python float; +-inf beyond the range."""
    if isinstance(x, float):
        if x != x or x in (float("inf"), float("-inf")):
            return x
        x = Fraction(x)
    else:
        x = Fraction(x)
    if x == 0:
        return 0.0
    a = abs(x)
    e = a.numerator.bit_length() - a.denominator.bit_length()
    while Fraction(2) ** e > a:
        e -= 1
    while Fraction(2) ** (e + 1) <= a:
        e += 1
    ulp = Fraction(2) ** (max(e, -126) - 23)
    v = round(a / ulp) * ulp
    if v >= Fraction(2) ** 128:
        return float("inf") if x > 0 else float("-inf")
    return float(v) if x > 0 else -float(v)


def number(t, v):
    if t in ("xs:double", "xs:float"):
        try:
            x = float(v.replace("INF", "inf"))
        except ValueError:
            return float("nan")
        return to_float32(x) if t == "xs:float" else x
    return decimal.Decimal(v)


def same_number(a, b, float32=False):
    """eq of two numbers; float32: in xs:float (no xs:double involved)."""
    if float32:
        return to_float32(a) == to_float32(b)
    if isinstance(a, float) or isinstance(b, float):
        return float(a) == float(b)
    return a == b


TEMPORAL_RE = re.compile(r"^(-?\d{4,})-(\d\d)-(\d\d)(?:T(\d\d):(\d\d):(\d\d)(\.\d+)?)?(Z|[+-]\d\d:\d\d)?$")
TIME_RE = re.compile(r"^(\d\d):(\d\d):(\d\d)(\.\d+)?(Z|[+-]\d\d:\d\d)?$")


def days_from_civil(y, m, d):
    """Days since 1970-01-01 in the proleptic Gregorian calendar; y is the
    astronomical year (0 = 1 BCE). Python's // rounds down for negative
    numbers, so no correction is needed."""
    y -= m <= 2
    era = y // 400
    yoe = y - era * 400
    doy = (153 * (m + (-3 if m > 2 else 9)) + 2) // 5 + d - 1
    doe = yoe * 365 + yoe // 4 - yoe // 100 + doy
    return era * 146097 + doe - 719468


def temporal_key(t, v):
    """A date, dateTime or time as (has time zone, seconds, fraction):
    equal values give equal keys (time zones applied; 24:00:00 is the
    next day of a date, midnight of a time); None if it cannot be read."""
    if t == "xs:time":
        m = TIME_RE.match(v)
        if not m:
            return None
        year, month, day = 1972, 12, 31
        hh, mi, ss, frac, zone = m.groups()
        if hh == "24":
            # xs:time 24:00:00 is 00:00:00
            hh = "00"
    else:
        m = TEMPORAL_RE.match(v)
        if not m:
            return None
        year, month, day, hh, mi, ss, frac, zone = m.groups()
        year, month, day = int(year), int(month), int(day)
        if t == "xs:date":
            hh = mi = ss = "00"
    if year > 0 or "1.1" in XSD_VERSIONS:
        # XSD 1.1: with a year 0
        days = days_from_civil(year, month, day)
    else:
        # XSD 1.0 as Xerces and the engine count: no year 0, the year -N as
        # long as the year N, the years before 1 backwards from 0001-01-01
        n = -year
        first = days_from_civil(1, 1, 1)
        days = 2 * first - days_from_civil(n + 1, 1, 1) + days_from_civil(n, month, day) - days_from_civil(n, 1, 1)
    seconds = days * 86400 + int(hh) * 3600 + int(mi) * 60 + int(ss)
    if zone and zone != "Z":
        sign = -1 if zone[0] == "+" else 1
        seconds += sign * (int(zone[1:3]) * 3600 + int(zone[4:6]) * 60)
    return (zone is not None, seconds, decimal.Decimal(frac or ".0"))


DURATIONS = {"xs:duration", "xs:yearMonthDuration", "xs:dayTimeDuration"}
DURATION_RE = re.compile(r"^(-)?P(?:(\d+)Y)?(?:(\d+)M)?(?:(\d+)D)?(?:T(?:(\d+)H)?(?:(\d+)M)?(?:(\d+(?:\.\d+)?)S)?)?$")


def duration_key(v):
    """A duration as (months, seconds as a Fraction); None if it cannot be read."""
    m = DURATION_RE.match(v)
    if not m or v.endswith("P") or v.endswith("T"):
        return None
    sign, y, mo, d, h, mi, sec = m.groups()
    months = int(y or 0) * 12 + int(mo or 0)
    seconds = (int(d or 0) * 86400 + int(h or 0) * 3600 + int(mi or 0) * 60) + Fraction(sec or 0)
    if sign:
        months, seconds = -months, -seconds
    return (months, seconds)


def atomic_equal(x, y, deep=False):
    """eq of two items from the serialization (nodes atomized to
    xs:untypedAtomic, which compares as a string); None if not decidable
    here (nodes in deep-equal)."""
    (tx, _, vx), (ty, _, vy) = x, y
    if tx == "function(*)" or ty == "function(*)":
        # eq atomizes (FOTY0013); deep-equal of two function items raises
        # FOTY0015, of a function item and another item it is false (Saxon
        # HE 12.9: deep-equal(abs#1, 1) and deep-equal(1, abs#1) are false)
        if deep and (tx == "function(*)") != (ty == "function(*)"):
            return False
        return None
    if tx.startswith("node:") or ty.startswith("node:"):
        if deep:
            return None
        tx = "xs:untypedAtomic" if tx.startswith("node:") else tx
        ty = "xs:untypedAtomic" if ty.startswith("node:") else ty
    if tx in NUMERIC and ty in NUMERIC:
        try:
            a, b = number(tx, vx), number(ty, vy)
        except decimal.InvalidOperation:
            return False
        if deep and isinstance(a, float) and isinstance(b, float) and a != a and b != b:
            return True
        return same_number(a, b, "xs:float" in (tx, ty) and "xs:double" not in (tx, ty))
    if tx in STRINGS and ty in STRINGS:
        return vx == vy
    if tx in DURATIONS and ty in DURATIONS:
        kx, ky = duration_key(vx), duration_key(vy)
        if kx is None or ky is None:
            return vx == vy
        return kx == ky
    if tx == ty == "xs:QName" and x[1] is not None and y[1] is not None:
        # eq on QNames compares namespace URI and local name, not the prefix
        return x[1] == y[1]
    # an xs:dateTimeStamp is an xs:dateTime (inside maps and arrays:
    # LEXICAL_ONLY)
    tx, ty = ("xs:dateTime" if t == "xs:dateTimeStamp" else t for t in (tx, ty))
    if tx == ty and tx in ("xs:date", "xs:dateTime", "xs:time"):
        kx, ky = temporal_key(tx, vx), temporal_key(ty, vy)
        if kx is None or ky is None:
            return vx == vy
        # a value without time zone is in the implicit time zone, which is
        # UTC in the helper (the engine's default)
        return kx[1:] == ky[1:]
    if tx == ty:
        return vx == vy
    return False


CONTAINERS = ("map(*)", "array(*)")
# items without a string value or typed value of their own
NO_STRING_VALUE = ("function(*)",) + CONTAINERS


def flatten(items):
    """The items with every array replaced by its members, recursively (as
    atomization and the serialization flatten them)."""
    out = []
    for it in items:
        if it[0] == "array(*)":
            for m in it[1]:
                out.extend(flatten(m))
        else:
            out.append(it)
    return out


# deep-equal of a function item and a map or array: not decided here (an
# error or false); it makes the whole comparison undecidable, also when
# another pair differs
FUNCTION_PAIR = "function and map or array"


def all_of(oks):
    """A decided difference wins over a pair that is not decidable."""
    if any(o is FUNCTION_PAIR for o in oks):
        return FUNCTION_PAIR
    return False if False in oks else (None if None in oks else True)


def decided(ok):
    """True, False or None (not decidable here) for an assertion."""
    return None if ok is FUNCTION_PAIR else ok


def key_identity(k):
    """A value equal for two map keys exactly when op:same-key holds:
    numbers by their exact value (NaN equal to NaN), strings, anyURI and
    untypedAtomic by code points, dates and times with the time zone
    applied but a value without one apart from a value with one,
    durations by months and exact seconds, QNames by expanded name; None
    if it cannot be read or is not decided here (the g types and
    unknown types; xs:dateTimeStamp as xs:dateTime)."""
    t, n, v = k
    if t in NUMERIC:
        try:
            x = number(t, v)
        except decimal.InvalidOperation:
            return None
        if isinstance(x, float):
            if x != x:
                return ("num", "NaN")
            if x in (float("inf"), float("-inf")):
                return ("num", x)
        return ("num", Fraction(x))
    if t in STRINGS:
        return ("str", v)
    if t in DURATIONS:
        d = duration_key(v)
        return None if d is None else ("dur",) + d
    if t == "xs:QName":
        return None if n is None else ("qname", n)
    if t == "xs:dateTimeStamp":
        # the same key as an xs:dateTime of the same instant
        t = "xs:dateTime"
    if t in ("xs:date", "xs:dateTime", "xs:time"):
        tk = temporal_key(t, v)
        return None if tk is None else (t,) + tk
    if t in ("xs:boolean", "xs:hexBinary", "xs:base64Binary"):
        return (t, v)
    return None


# types whose values are compared lexically by atomic_equal; inside a map
# or array two different forms are not decided here
LEXICAL_ONLY = {"xs:gYearMonth", "xs:gYear", "xs:gMonthDay", "xs:gDay", "xs:gMonth", "xs:dateTimeStamp"}


def has_function(item):
    """Whether item is or holds a function item (not a map or array)."""
    todo = [item]
    while todo:
        t, n, _ = todo.pop()
        if t == "function(*)":
            return True
        if t == "array(*)":
            for m in n:
                todo.extend(m)
        elif t == "map(*)":
            for k, vs in n:
                todo.extend(vs)
    return False


def deep_item_equal(x, y, inside=False):
    """deep-equal of two items: maps by their entries (keys by
    op:same-key, any order), arrays member by member, other items as
    atomic_equal(deep=True); None if not decidable here. inside: the
    items are members or values of a map or array."""
    tx, ty = x[0], y[0]
    if tx not in CONTAINERS and ty not in CONTAINERS:
        if inside and (tx in LEXICAL_ONLY or ty in LEXICAL_ONLY) and not (tx == ty and x[2] == y[2]):
            return None
        return atomic_equal(x, y, True)
    # a function item anywhere in the pair: not decided, whatever the
    # lengths or the other items
    if has_function(x) or has_function(y):
        return FUNCTION_PAIR
    if tx != ty or len(x[1]) != len(y[1]):
        return False
    if tx == "array(*)":
        return all_of([deep_seq_equal(a, b, True) for a, b in zip(x[1], y[1])])
    others = {}
    for k, vs in y[1]:
        ident = key_identity(k)
        if ident is None:
            return None
        others[ident] = vs
    oks = []
    for k, vs in x[1]:
        ident = key_identity(k)
        if ident is None:
            return None
        if ident not in others:
            return False
        # each entry matches once (the keys of a map are distinct)
        oks.append(deep_seq_equal(vs, others.pop(ident), True))
    return all_of(oks)


def deep_seq_equal(a, b, inside=False):
    """deep-equal of two sequences; None if not decidable here."""
    oks = [deep_item_equal(x, y, inside) for x, y in zip(a, b)]
    if len(a) != len(b):
        # a function item against a map or array in the common part is
        # not decided here either
        return FUNCTION_PAIR if any(o is FUNCTION_PAIR for o in oks) else False
    return all_of(oks)


def permutation_equal(a, b):
    """The same items in any order (deep-equal per item, with counts);
    None if not decidable here."""
    if len(a) != len(b):
        return False
    edges = []
    for x in a:
        row = []
        for k, y in enumerate(b):
            same = decided(deep_item_equal(x, y))
            if same is None:
                return None
            if same:
                row.append(k)
        edges.append(row)
    # a perfect matching (augmenting paths, found breadth first without
    # recursion): equality with numeric promotion is not transitive, so a
    # greedy match is not enough
    owner = [-1] * len(b)
    match = [-1] * len(a)
    for i in range(len(a)):
        reached = {}
        queue = collections.deque([i])
        found = -1
        while queue and found < 0:
            u = queue.popleft()
            for k in edges[u]:
                if k in reached:
                    continue
                reached[k] = u
                if owner[k] < 0:
                    found = k
                    break
                queue.append(owner[k])
        if found < 0:
            return False
        k = found
        while k >= 0:
            u = reached[k]
            before = match[u]
            owner[k], match[u] = u, k
            k = before
    return True


XML_SPACE_RE = re.compile("[ \t\r\n]+")


def xs_true(v):
    """An xs:boolean attribute of the catalog: true or 1, maybe with XML
    white space around."""
    return v is not None and v.strip(" \t\r\n") in ("true", "1")


def normalize_space(s):
    """fn:normalize-space: XML white space only (not U+00A0)."""
    return XML_SPACE_RE.sub(" ", s).strip(" ")


ATOMIC_PARENTS = {
    "xs:integer": {"xs:integer", "xs:decimal", "xs:anyAtomicType"},
    "xs:decimal": {"xs:decimal", "xs:anyAtomicType"},
    "xs:double": {"xs:double", "xs:anyAtomicType"},
    "xs:float": {"xs:float", "xs:anyAtomicType"},
    "xs:gYearMonth": {"xs:gYearMonth", "xs:anyAtomicType"},
    "xs:gYear": {"xs:gYear", "xs:anyAtomicType"},
    "xs:gMonthDay": {"xs:gMonthDay", "xs:anyAtomicType"},
    "xs:gDay": {"xs:gDay", "xs:anyAtomicType"},
    "xs:gMonth": {"xs:gMonth", "xs:anyAtomicType"},
    "xs:hexBinary": {"xs:hexBinary", "xs:anyAtomicType"},
    "xs:base64Binary": {"xs:base64Binary", "xs:anyAtomicType"},
    "xs:QName": {"xs:QName", "xs:anyAtomicType"},
    "xs:string": {"xs:string", "xs:anyAtomicType"},
    "xs:anyURI": {"xs:anyURI", "xs:anyAtomicType"},
    "xs:untypedAtomic": {"xs:untypedAtomic", "xs:anyAtomicType"},
    "xs:boolean": {"xs:boolean", "xs:anyAtomicType"},
    "xs:date": {"xs:date", "xs:anyAtomicType"},
    "xs:dateTime": {"xs:dateTime", "xs:anyAtomicType"},
    "xs:dateTimeStamp": {"xs:dateTimeStamp", "xs:dateTime", "xs:anyAtomicType"},
    "xs:time": {"xs:time", "xs:anyAtomicType"},
    "xs:duration": {"xs:duration", "xs:anyAtomicType"},
    "xs:yearMonthDuration": {"xs:yearMonthDuration", "xs:duration", "xs:anyAtomicType"},
    "xs:dayTimeDuration": {"xs:dayTimeDuration", "xs:duration", "xs:anyAtomicType"},
}
for _derived in STRING_BASES:
    _chain, _t = {_derived}, _derived
    while _t in STRING_BASES:
        _t = STRING_BASES[_t]
        _chain.add(_t)
    ATOMIC_PARENTS[_derived] = _chain | ATOMIC_PARENTS["xs:string"]
for _derived in INTEGER_BASES:
    _chain, _t = {_derived}, _derived
    while _t in INTEGER_BASES:
        _t = INTEGER_BASES[_t]
        _chain.add(_t)
    ATOMIC_PARENTS[_derived] = _chain | ATOMIC_PARENTS["xs:integer"]
# the atomic types item_matches decides (others go to the engine)
KNOWN_ATOMIC = set(ATOMIC_PARENTS) | {"xs:anyAtomicType", "xs:numeric"}
NODE_TESTS = {"element": "element", "attribute": "attribute", "text": "text", "comment": "comment",
              "processing-instruction": "processing-instruction", "document-node": "document-node"}


CONTAINER_TYPE_RE = re.compile(r"^(map|array)\((.*)\)$")


def split_top(s):
    """The parts of s between the commas outside parentheses."""
    parts, depth, start = [], 0, 0
    for i, ch in enumerate(s):
        if ch == "(":
            depth += 1
        elif ch == ")":
            depth -= 1
        elif ch == "," and depth == 0:
            parts.append(s[start:i].strip())
            start = i + 1
    parts.append(s[start:].strip())
    return parts


def split_occurrence(st):
    """(item type, occurrence) of the sequence type st."""
    st = " ".join(st.split())
    if st and st[-1] in "?*+":
        return st[:-1].strip(), st[-1]
    return st, ""


def sequence_readable(st):
    t = split_occurrence(st)[0]
    return t == "empty-sequence()" or type_readable(t)


# item types nested deeper are left to the engine (the matcher recurses)
MAX_TYPE_DEPTH = 50


def type_depth(t):
    """The deepest nesting of parentheses in t."""
    depth = deepest = 0
    for ch in t:
        if ch == "(":
            depth += 1
            deepest = max(deepest, depth)
        elif ch == ")":
            depth -= 1
    return deepest


def type_readable(t):
    """Whether type_matches can read the item type t (no occurrence)."""
    if type_depth(t) > MAX_TYPE_DEPTH:
        return False
    if t in ("item()", "node()", "function(*)", "map(*)", "array(*)"):
        return True
    m = CONTAINER_TYPE_RE.match(t)
    if m:
        args = split_top(m.group(2))
        if m.group(1) == "map":
            return len(args) == 2 and args[0] in KNOWN_ATOMIC and sequence_readable(args[1])
        return len(args) == 1 and sequence_readable(args[0])
    m = re.match(r"^([a-z-]+)\((.*)\)$", t)
    if m:
        kind = NODE_TESTS.get(m.group(1))
        arg = m.group(2).strip()
        if kind is None:
            return False
        if arg and arg != "*":
            return kind in ("element", "attribute") and "," not in arg and ":" not in arg
        return True
    return t in KNOWN_ATOMIC


def item_matches(item, t):
    """Whether item matches the item type t (readable, see type_readable)."""
    typ, name, _ = item
    if t == "item()":
        return True
    if t == "node()":
        return typ.startswith("node:")
    if t == "function(*)":
        # maps and arrays are function items
        return typ in NO_STRING_VALUE
    if t in CONTAINERS:
        return typ == t
    m = CONTAINER_TYPE_RE.match(t)
    if m:
        args = split_top(m.group(2))
        if m.group(1) == "map":
            return typ == "map(*)" and all(item_matches(k, args[0]) and sequence_matches(vs, args[1])
                                           for k, vs in item[1])
        return typ == "array(*)" and all(sequence_matches(v, args[0]) for v in item[1])
    m = re.match(r"^([a-z-]+)\((.*)\)$", t)
    if m:
        kind = NODE_TESTS.get(m.group(1))
        if typ != "node:" + kind:
            return False
        arg = m.group(2).strip()
        if not arg or arg == "*":
            return True
        # an EQName, or a name without prefix: no default element namespace
        # in the static context
        return name == (arg if arg.startswith("Q{") else "Q{}" + arg)
    if typ.startswith("node:") or typ in NO_STRING_VALUE:
        return False
    if t == "xs:numeric":
        return typ in NUMERIC
    return t in ATOMIC_PARENTS.get(typ, ())


def sequence_matches(items, st):
    """Whether items match the sequence type st (readable)."""
    t, occ = split_occurrence(st)
    if t == "empty-sequence()":
        return len(items) == 0
    n = len(items)
    if (occ == "" and n != 1) or (occ == "?" and n > 1) or (occ == "+" and n < 1):
        return False
    return all(item_matches(i, t) for i in items)


def type_matches(items, t):
    """assert-type from the item types; None if the type cannot be read."""
    if not sequence_readable(t):
        return None
    return sequence_matches(items, t)


# --- assertions --------------------------------------------------------------

def effective_boolean(items):
    """fn:boolean of the serialized items; None for FORG0006."""
    if not items:
        return False
    t, _, v = items[0]
    if t.startswith("node:"):
        return True
    if len(items) > 1:
        return None
    if t == "xs:boolean":
        return v == "true"
    if t in STRINGS:
        return v != ""
    if t in NUMERIC:
        x = number(t, v)
        return x == x and x != 0
    return None


def tree_events(lines, ignore_prefixes):
    """The events of the helper's tree lines: ("start", prefix, name,
    attributes as a list of (name, prefix, value)), ("end",),
    ("text", s), ("comment", s), ("pi", target, data)."""
    out = []
    for line in lines:
        kind, _, rest = line.partition(" ")
        if kind in ("start", "attr"):
            prefix, _, rest = rest.partition(" ")
            name, _, value = rest.partition(" ")
            prefix = "" if prefix == "-" or ignore_prefixes else unesc(prefix)
            if kind == "start":
                out.append(("start", prefix, unesc(name), []))
            elif out and out[-1][0] == "start":
                out[-1][3].append((unesc(name), prefix, unesc(value)))
            else:
                # an attribute node outside an element (SENR0001)
                return None
        elif kind == "end":
            out.append(("end",))
        elif kind in ("text", "comment"):
            out.append((kind, unesc(rest)))
        elif kind == "pi":
            target, _, data = rest.partition(" ")
            out.append(("pi", unesc(target), unesc(data)))
    return out


def normalize_events(events):
    """Sorted attributes, adjacent text merged, empty text dropped."""
    out = []
    for e in events:
        if e[0] == "start":
            e = ("start", e[1], e[2], tuple(sorted(e[3])))
        elif e[0] == "text":
            if out and out[-1][0] == "text":
                out[-1] = ("text", out[-1][1] + e[1])
                continue
        out.append(e)
    return [e for e in out if e != ("text", "")]


XML_DECL_RE = re.compile(r"^[ \t\r\n]*<\?xml[ \t\r\n][^?]*\?>[ \t\r\n]*")
XML_ENCODING_RE = re.compile(rb"^[ \t\r\n]*<\?xml[ \t\r\n][^?]*encoding[ \t\r\n]*=[ \t\r\n]*[\"']([A-Za-z0-9._-]+)")


def xml_utf8(data):
    """The expected XML as UTF-8 without byte order mark and XML
    declaration (nor the white space after it). Text (inline in the
    catalog) is already decoded; bytes (a file) are decoded by their byte
    order mark, the UTF-16 signature of "<?" or the declared encoding."""
    if isinstance(data, str):
        text = data
    elif data.startswith(b"\xef\xbb\xbf"):
        text = data[3:].decode("utf-8")
    elif data.startswith(b"\xff\xfe") or data.startswith(b"\xfe\xff"):
        text = data.decode("utf-16")
    elif data.startswith(b"\x00<\x00?"):
        text = data.decode("utf-16-be")
    elif data.startswith(b"<\x00?\x00"):
        text = data.decode("utf-16-le")
    else:
        m = XML_ENCODING_RE.match(data)
        text = data.decode(m.group(1).decode("ascii") if m else "utf-8")
    return XML_DECL_RE.sub("", text, 1).encode("utf-8")


def xml_events(data, ignore_prefixes):
    """The events of the expected XML (a fragment, see xml_utf8); None if
    it is not well-formed or cannot be decoded."""
    events = []
    sep = chr(1)

    def name(n):
        parts = n.split(sep)
        if len(parts) == 1:
            return "", "Q{}" + parts[0]
        prefix = parts[2] if len(parts) == 3 and not ignore_prefixes else ""
        return prefix, "Q{%s}%s" % (parts[0], parts[1])

    def start(n, attrs):
        prefix, q = name(n)
        a = []
        for i in range(0, len(attrs), 2):
            ap, aq = name(attrs[i])
            a.append((aq, ap, attrs[i + 1]))
        events.append(("start", prefix, q, a))

    p = xml.parsers.expat.ParserCreate("UTF-8", sep)
    p.namespace_prefixes = True
    p.ordered_attributes = True
    p.StartElementHandler = start
    p.EndElementHandler = lambda n: events.append(("end",))
    p.CharacterDataHandler = lambda s: events.append(("text", s))
    p.CommentHandler = lambda s: events.append(("comment", s))
    p.ProcessingInstructionHandler = lambda t, d: events.append(("pi", t, d))
    wrap = b"landrixxml-qt3-wrap"
    try:
        p.Parse(b"<" + wrap + b">" + xml_utf8(data) + b"</" + wrap + b">", True)
    except (xml.parsers.expat.ExpatError, LookupError, UnicodeError):
        return None
    return normalize_events(events[1:-1])


def document_events(events):
    """events without white space text outside the element if they are a
    document (one element, no other text at the top): parsed as a document
    (canonical XML) that white space does not exist"""
    if events is None:
        return None
    depth = 0
    elements = 0
    top = []
    for i, e in enumerate(events):
        if e[0] == "start":
            if depth == 0:
                elements += 1
            depth += 1
        elif e[0] == "end":
            depth -= 1
        elif e[0] == "text" and depth == 0:
            if e[1].strip(" \t\r\n"):
                return events
            top.append(i)
    if elements != 1:
        return events
    return [e for i, e in enumerate(events) if i not in top]


# the first line of the subtree lines of a node by its kind (a document
# node may have none)
TREE_START = {"node:element": "start ", "node:attribute": "attr ", "node:text": "text ",
              "node:comment": "comment ", "node:processing-instruction": "pi "}


def tree_name(line):
    """The expanded name in the first tree line of a node (start, attr:
    PREFIX NAME; pi: TARGET, a name without namespace); None for a line
    without a name."""
    kind, _, rest = line.partition(" ")
    if kind in ("start", "attr"):
        return unesc(rest.split(" ")[1]) if " " in rest else None
    if kind == "pi":
        return "Q{}" + unesc(rest.split(" ")[0])
    return None


def subtree_problem(leaf, sub):
    """None if the tree lines sub are the subtree of exactly one node of
    the kind, name and string value of leaf (a document node: any
    children), else what is wrong."""
    t, name, value = leaf
    first = TREE_START.get(t)
    if first is None and t != "node:document-node":
        # a namespace node: refused when serialized (result_events)
        return None
    if t == "node:document-node":
        children = sub
    else:
        if not sub or not sub[0].startswith(first):
            return "subtree lines of another kind"
        if tree_name(sub[0]) not in (None, name):
            return "subtree lines of another node"
        if first == "start ":
            # one element: the start tag closes on the last line only
            depth = 0
            for k, line in enumerate(sub):
                if line.startswith("start "):
                    depth += 1
                elif line == "end":
                    depth -= 1
                    if depth == 0 and k != len(sub) - 1:
                        return "more than one subtree"
            if depth != 0:
                return "an element that does not end"
            children = sub[1:-1]
        else:
            if len(sub) != 1:
                return "more than one subtree"
            kind, _, rest = sub[0].partition(" ")
            if kind == "attr":
                got = unesc(rest.split(" ", 2)[2]) if rest.count(" ") >= 2 else ""
            elif kind == "pi":
                got = unesc(rest.partition(" ")[2])
            else:
                got = unesc(rest)
            return None if got == value else "string value %r, not %r" % (got, value)
    got = "".join(unesc(line[5:]) for line in children if line.startswith("text "))
    return None if got == value else "string value %r, not %r" % (got, value)


def member_trees(lines):
    """The tree lines of the nodes in an array: {N: lines} by the lines
    "member N" that start them."""
    out, cur = {}, None
    for line in lines:
        if line.startswith("member "):
            cur = out.setdefault(int(line[7:]), [])
        elif cur is not None:
            cur.append(line)
    return out


def result_events(items, trees, ignore_prefixes):
    """The events of the XML serialization of the result (arrays
    flattened); None for an attribute node outside an element, a map or
    a function item (SENR0001)."""
    leaves = []
    for i, it in enumerate(items):
        if it[0] == "array(*)":
            inner = member_trees(trees.get(i, []))
            for k, leaf in enumerate(flatten([it])):
                if leaf[0].startswith("node:"):
                    # a protocol error of the helper (a harness error)
                    if k not in inner:
                        raise ValueError("array member %d: a node without its subtree lines" % k)
                    problem = subtree_problem(leaf, inner[k])
                    if problem:
                        raise ValueError("array member %d (%s %s): %s" % (k, leaf[0], leaf[1], problem))
                leaves.append((leaf, inner.get(k, [])))
        else:
            leaves.append((it, trees.get(i, [])))
    events = []
    atomic = False
    for (t, _, v), lines in leaves:
        # the XML method refuses namespace nodes as items, like attributes
        if t in NO_STRING_VALUE or t == "node:namespace":
            return None
        if t.startswith("node:"):
            e = tree_events(lines, ignore_prefixes)
            if e is None:
                return None
            events.extend(e)
            atomic = False
        else:
            if atomic:
                events.append(("text", " "))
            events.append(("text", v))
            atomic = True
    return normalize_events(events)


def show_events(events):
    parts = []
    for e in events[:6]:
        if e[0] == "start":
            parts.append("<" + (e[1] + ":" if e[1] else "") + e[2] + ">")
        elif e[0] == "end":
            parts.append("</>")
        else:
            parts.append("%s %r" % (e[0], e[1][:30]))
    if len(events) > 6:
        parts.append("... (%d events)" % len(events))
    return " ".join(parts)


RANK = {"pass": 0, "wrong-code": 1, "assertion-unsupported": 2, "assertion-error": 3, "fail": 4}


def error_code(code, ns=None):
    """The error code of the catalog as ELandrixXmlXPathError.XPathCode
    holds it: the local name in the W3C error namespace, Q{uri}local
    otherwise. A name without prefix is a W3C code; a prefix is looked up
    in ns (the prefix err needs no declaration, an unknown prefix leaves
    the name as it is, which no code matches)."""
    if not code.startswith("Q{") and ":" in code:
        prefix, name = code.split(":", 1)
        uri = (ns or {}).get(prefix, ERROR_NS if prefix == "err" else None)
        if uri is None:
            return code
        code = "Q{%s}%s" % (uri, name)
    prefix = "Q{%s}" % ERROR_NS
    return code[len(prefix):] if code.startswith(prefix) else code


def check(el, r, idx):
    """(outcome, detail) of the assertion el against the case result r."""
    tag = el.tag.replace(NS, "")
    got = r.get("R")
    if tag in ("any-of", "all-of"):
        subs = [check(ch, r, idx) for ch in el]
        if tag == "any-of":
            return min(subs, key=lambda s: RANK[s[0]])
        return max(subs, key=lambda s: RANK[s[0]])
    if tag == "not":
        o, d = check(list(el)[0], r, idx)
        if o == "pass":
            return "fail", "not: " + d
        if o == "fail":
            return "pass", ""
        return o, d
    if tag == "error":
        code = error_code(el.get("code", "*"))
        if isinstance(got, tuple) and got[0] == "error":
            if code == "*" or got[1] == code:
                return "pass", ""
            return "wrong-code", "expected %s, got %s" % (code, got[1])
        if isinstance(got, tuple):
            # another exception is a defect, never the expected error
            return "fail", "exception %s: %s" % (got[1], got[2][:200])
        return "fail", "expected error %s, got %s" % (code, show(got))
    if isinstance(got, tuple):
        return "fail", "%s%s: %s" % ("exception " if got[0] == "exception" else "", got[1], got[2][:200])
    items = got
    if tag in ("assert-true", "assert-false"):
        want = "true" if tag == "assert-true" else "false"
        if len(items) == 1 and items[0][0] == "xs:boolean" and items[0][2] == want:
            return "pass", ""
        return "fail", "expected %s, got %s" % (want, show(items))
    if tag == "assert-empty":
        return ("pass", "") if not items else ("fail", "expected empty, got " + show(items))
    if tag == "assert-count":
        want = int((el.text or "").strip())
        return ("pass", "") if len(items) == want else ("fail", "expected %d items, got %d" % (want, len(items)))
    if tag == "assert-string-value":
        if any(t in NO_STRING_VALUE for t, _, _ in items):
            return "fail", "assert-string-value: a function item, map or array has no string value (FOTY0014)"
        got_s = " ".join(v for _, _, v in items)
        want = el.text or ""
        if xs_true(el.get("normalize-space")):
            got_s, want = normalize_space(got_s), normalize_space(want)
        return ("pass", "") if got_s == want else ("fail", "expected %r, got %r" % (want[:100], got_s[:100]))
    if tag == "assert-type":
        ok = type_matches(items, el.text or "")
        if ok is None:
            c = r.get("C%d" % idx[id(el)]) if id(el) in idx else None
            if isinstance(c, tuple):
                return "assertion-error", "assert-type %s: %s" % (c[1], c[2][:200])
            if c is None or len(c) != 1 or c[0][0] != "xs:boolean":
                return "assertion-unsupported", "assert-type " + (el.text or "")
            ok = c[0][2] == "true"
        return ("pass", "") if ok else ("fail", "expected type %s, got %s" % (el.text, show(items)))
    if tag == "assert":
        c = r.get("C%d" % idx[id(el)])
        if isinstance(c, tuple):
            return "assertion-error", "assert %s: %s" % (c[1], c[2][:200])
        ebv = effective_boolean(c or [])
        if ebv is None:
            return "assertion-error", "assert: no effective boolean value of " + show(c)
        if ebv:
            return "pass", ""
        return "fail", "assert %s on %s" % ((el.text or "").strip()[:100], show(items))
    if tag == "assert-xml":
        ignore = xs_true(el.get("ignore-prefixes"))
        want = xml_events(idx[id(el)], ignore)
        if want is None:
            return "assertion-error", "assert-xml: the expected XML is not well-formed"
        got_e = result_events(items, r.get("TR", {}), ignore)
        if got_e is None:
            return "fail", "assert-xml: attribute node outside an element, map or function item (SENR0001)"
        if got_e == want or document_events(got_e) == document_events(want):
            return "pass", ""
        k = 0
        while k < min(len(got_e), len(want)) and got_e[k] == want[k]:
            k += 1
        return "fail", "assert-xml: from event %d expected %s, got %s" % (
            k, show_events(want[k:]), show_events(got_e[k:]))
    if tag in ("assert-eq", "assert-deep-eq", "assert-permutation"):
        v = r.get("V%d" % idx[id(el)])
        if isinstance(v, tuple) or v is None:
            return "assertion-error", "expected value %s: %s" % (el.text, v[1] if v else "missing")
        if tag == "assert-eq":
            # eq atomizes: an array gives its flattened members
            a, b = flatten(items), flatten(v)
            if any(x[0] == "map(*)" for x in a + b):
                return "fail", "assert-eq: a map has no typed value (FOTY0013)"
            if len(a) != 1 or len(b) != 1:
                return "fail", "expected %s, got %s" % (show(v), show(items))
            ok = atomic_equal(a[0], b[0])
            arrays = any(x[0] == "array(*)" for x in items + v)
            if arrays and (a[0][0] in LEXICAL_ONLY or b[0][0] in LEXICAL_ONLY) and \
                    not (a[0][0] == b[0][0] and a[0][2] == b[0][2]):
                # compared lexically here: not decided for a member of an array
                ok = None
        elif tag == "assert-deep-eq":
            ok = decided(deep_seq_equal(items, v))
        else:
            ok = permutation_equal(items, v)
        if ok is None:
            return "assertion-unsupported", tag + ": nodes"
        return ("pass", "") if ok else ("fail", "expected %s, got %s" % (show(v), show(items)))
    return "assertion-unsupported", tag


def show(items):
    if items is None:
        return "nothing"
    if isinstance(items, tuple):
        return "error " + items[1]
    parts = ["%s %s#%s" % (t, n or "(anonymous)", v) if t == "function(*)" else
             "%s %s" % (t, v[:40]) if t != "xs:QName" else "%s %s %s" % (t, n, v[:40])
             for t, n, v in items[:3]]
    if len(items) > 3:
        parts.append("... (%d items)" % len(items))
    return "(" + ", ".join(parts) + ")"


def judge(case, r):
    if "harness" in r:
        return "harness-error", r["harness"]
    if "setup" in r:
        return "harness-error", "setup: " + r["setup"][:200]
    got = r.get("R")
    if isinstance(got, tuple) and got[0] == "exception":
        # a defect whatever the assertion says (also inside not or any-of)
        return "fail", "exception %s: %s" % (got[1], got[2][:200])
    return check(case.result, r, case.idx)


def fail_class(case):
    """XPST0003 (parser), XPST0017 (function), another error, or value."""
    if case.outcome != "fail":
        return case.outcome
    if case.detail.startswith("exception "):
        return "fail exception"
    head = case.detail.split(":")[0]
    if re.match(r"^[A-Z]{4}[0-9]{4}$", head):
        return "fail " + head
    return "fail value"


# --- baseline ----------------------------------------------------------------

def read_baseline():
    """The baseline cases, or None when the file is missing."""
    if not os.path.exists(BASELINE):
        return None
    base = {}
    with open(BASELINE, encoding="utf-8") as f:
        for line in f:
            line = line.strip()
            if line and not line.startswith("#"):
                k, _, o = line.partition(" ")
                base[k] = o
    return base


def write_baseline(cases):
    with open(BASELINE, "w", encoding="utf-8", newline="\n") as f:
        f.write("# %s baseline: the cases of the profile that pass (or give another error code)\n" % SUITE_NAME)
        f.write("# profile %s, suite commit %s, harness %s; written by tools/run-qt3.py --update-baseline\n"
                % (PROFILE, COMMIT, HARNESS_VERSION))
        for c in sorted(cases, key=lambda c: c.key):
            if c.outcome in ("pass", "wrong-code") and c.key not in PLATFORM_DEPENDENT:
                f.write("%s %s\n" % (c.key, c.outcome))


def self_test():
    """The assertion checks on made-up results: each must give its outcome."""
    def el(xml):
        return ET.fromstring('<r xmlns="http://www.w3.org/2010/09/qt-fots-catalog">%s</r>' % xml)[0]

    def items(*pairs):
        return [(t, None, v) if not t.startswith("node:") else (t, "Q{}a", v) for t, v in pairs]
    b_true, i1 = ("xs:boolean", "true"), ("xs:integer", "1")
    cases = [
        ("<assert-true/>", {"R": items(b_true)}, "pass"),
        # QNames: equal by namespace URI and local name, the prefix does not count
        ("<assert-eq>x</assert-eq>", {"R": [("xs:QName", "Q{u}a", "p:a")],
                                       "V1": [("xs:QName", "Q{u}a", "q:a")]}, "pass"),
        ("<assert-eq>x</assert-eq>", {"R": [("xs:QName", "Q{u}a", "p:a")],
                                       "V1": [("xs:QName", "Q{v}a", "p:a")]}, "fail"),
        ("<assert-string-value>p:a</assert-string-value>", {"R": [("xs:QName", "Q{u}a", "p:a")]}, "pass"),
        # an xs:dateTimeStamp is an xs:dateTime
        ("<assert-eq>x</assert-eq>", {"R": items(("xs:dateTimeStamp", "2000-01-01T00:00:00Z")),
                                       "V1": items(("xs:dateTime", "2000-01-01T01:00:00+01:00"))}, "pass"),
        ("<assert-eq>x</assert-eq>", {"R": items(("xs:dateTimeStamp", "2000-01-01T00:00:00Z")),
                                       "V1": items(("xs:date", "2000-01-01Z"))}, "fail"),
        ("<assert-true/>", {"R": items(i1)}, "fail"),
        ("<assert-true/>", {"R": items(b_true, b_true)}, "fail"),
        # function items: a type of their own, no string value, no eq
        ("<assert-type>function(*)</assert-type>", {"R": [("function(*)", "Q{u}f", "1")]}, "pass"),
        ("<assert-type>xs:anyAtomicType</assert-type>", {"R": [("function(*)", "Q{u}f", "1")]}, "fail"),
        ("<assert-type>function(*)</assert-type>", {"R": items(i1)}, "fail"),
        ("<assert-type>item()</assert-type>", {"R": [("function(*)", None, "0")]}, "pass"),
        ("<assert-string-value>1</assert-string-value>", {"R": [("function(*)", "Q{u}f", "1")]}, "fail"),
        ("<assert-eq>1</assert-eq>", {"R": [("function(*)", "Q{u}f", "1")], "V1": items(i1)},
         "assertion-unsupported"),
        ("<assert-deep-eq>1</assert-deep-eq>", {"R": [("function(*)", "Q{u}f", "1")], "V1": items(i1)},
         "fail"),
        ("<not><assert-deep-eq>1</assert-deep-eq></not>", {"R": [("function(*)", "Q{u}f", "1")],
                                                           "V1": items(i1)}, "pass"),
        ("<assert-deep-eq>1</assert-deep-eq>", {"R": [("function(*)", "Q{u}f", "1")],
                                                "V1": [("function(*)", "Q{u}f", "1")]},
         "assertion-unsupported"),
        # a difference on an earlier pair decides, a later undecidable pair does not hide it
        ("<not><assert-deep-eq>1, 2</assert-deep-eq></not>",
         {"R": [("xs:integer", None, "2"), ("function(*)", "Q{u}f", "1")],
          "V1": [("xs:integer", None, "1"), ("function(*)", "Q{u}f", "1")]}, "pass"),
        ("<assert-deep-eq>1, 2</assert-deep-eq>",
         {"R": [("xs:integer", None, "1"), ("function(*)", "Q{u}f", "1")],
          "V1": [("xs:integer", None, "1"), ("function(*)", "Q{u}f", "1")]}, "assertion-unsupported"),
        ("<assert-false/>", {"R": items(b_true)}, "fail"),
        ("<assert-empty/>", {"R": []}, "pass"),
        ("<assert-empty/>", {"R": items(i1)}, "fail"),
        ("<assert-count>2</assert-count>", {"R": items(i1, i1)}, "pass"),
        ("<assert-count>2</assert-count>", {"R": items(i1)}, "fail"),
        ("<assert-string-value>1 a</assert-string-value>", {"R": items(i1, ("node:element", "a"))}, "pass"),
        ("<assert-string-value normalize-space='true'> x  y</assert-string-value>",
         {"R": items(("xs:string", "x y "))}, "pass"),
        ("<assert-string-value>x</assert-string-value>", {"R": items(("xs:string", "x "))}, "fail"),
        ("<error code='FOAR0001'/>", {"R": ("error", "FOAR0001", "")}, "pass"),
        ("<error code='FOAR0001'/>", {"R": ("error", "XPST0017", "")}, "wrong-code"),
        ("<error code='*'/>", {"R": ("error", "XPTY0004", "")}, "pass"),
        ("<error code='Q{}USER1'/>", {"R": ("error", "Q{}USER1", "")}, "pass"),
        ("<error code='Q{urn:x}E'/>", {"R": ("error", "Q{urn:x}E", "")}, "pass"),
        ("<error code='Q{urn:x}E'/>", {"R": ("error", "E", "")}, "wrong-code"),
        ("<error code='FOAR0001'/>", {"R": ("error", "Q{urn:x}FOAR0001", "")}, "wrong-code"),
        ("<error code='Q{http://www.w3.org/2005/xqt-errors}FOAR0001'/>", {"R": ("error", "FOAR0001", "")}, "pass"),
        ("<error code='FOAR0001'/>", {"R": items(i1)}, "fail"),
        ("<assert-true/>", {"R": ("error", "XPST0017", "")}, "fail"),
        ("<assert-eq>1.0</assert-eq>", {"R": items(i1), "V1": items(("xs:decimal", "1"))}, "pass"),
        ("<assert-eq>1</assert-eq>", {"R": items(("xs:double", "1")), "V1": items(i1)}, "pass"),
        ("<assert-eq>0.1</assert-eq>", {"R": items(("xs:float", "0.1")), "V1": items(("xs:decimal", "0.1"))},
         "pass"),
        ("<assert-eq>0.1e0</assert-eq>", {"R": items(("xs:float", "0.1")), "V1": items(("xs:double", "0.1"))},
         "fail"),
        ("<assert-type>xs:float</assert-type>", {"R": items(("xs:float", "1"))}, "pass"),
        # a decimal next to a float is rounded once (not through a double)
        ("<assert-eq>1.00000005960464477539062500000001</assert-eq>",
         {"R": items(("xs:float", "1.0000001")), "V1": items(("xs:decimal", "1.00000005960464477539062500000001"))},
         "pass"),
        ("<assert-eq>1.00000005960464477539062500000001</assert-eq>",
         {"R": items(("xs:float", "1")), "V1": items(("xs:decimal", "1.00000005960464477539062500000001"))},
         "fail"),
        ("<assert-eq>'1'</assert-eq>", {"R": items(i1), "V1": items(("xs:string", "1"))}, "fail"),
        ("<assert-eq>2</assert-eq>", {"R": items(i1), "V1": items(("xs:integer", "2"))}, "fail"),
        ("<assert-eq>'a'</assert-eq>", {"R": items(("node:element", "a")), "V1": items(("xs:string", "a"))}, "pass"),
        ("<assert-deep-eq>1, 2</assert-deep-eq>", {"R": items(i1, ("xs:integer", "2")),
                                                   "V1": items(i1, ("xs:integer", "2"))}, "pass"),
        ("<assert-deep-eq>2, 1</assert-deep-eq>", {"R": items(i1, ("xs:integer", "2")),
                                                   "V1": items(("xs:integer", "2"), i1)}, "fail"),
        ("<assert-permutation>2, 1</assert-permutation>", {"R": items(i1, ("xs:integer", "2")),
                                                           "V1": items(("xs:integer", "2"), i1)}, "pass"),
        ("<assert-type>xs:decimal</assert-type>", {"R": items(i1)}, "pass"),
        ("<assert-type>xs:integer</assert-type>", {"R": items(("xs:byte", "1"))}, "pass"),
        ("<assert-type>xs:long</assert-type>", {"R": items(i1)}, "fail"),
        ("<assert-type>xs:token</assert-type>", {"R": items(("xs:ID", "a"))}, "pass"),
        ("<assert-eq>'a'</assert-eq>", {"R": items(("xs:NCName", "a")), "V1": items(("xs:string", "a"))}, "pass"),
        ("<assert-eq>1</assert-eq>", {"R": items(("xs:unsignedLong", "1")), "V1": items(i1)}, "pass"),
        ("<assert-eq>x</assert-eq>", {"R": items(("xs:duration", "P1Y")),
                                     "V1": items(("xs:yearMonthDuration", "P12M"))}, "pass"),
        ("<assert-eq>x</assert-eq>", {"R": items(("xs:dayTimeDuration", "PT0S")),
                                     "V1": items(("xs:yearMonthDuration", "P0M"))}, "pass"),
        ("<assert-eq>x</assert-eq>", {"R": items(("xs:dayTimeDuration", "P1D")),
                                     "V1": items(("xs:yearMonthDuration", "P1M"))}, "fail"),
        ("<assert-type>xs:duration</assert-type>", {"R": items(("xs:dayTimeDuration", "P1D"))}, "pass"),
        ("<assert-type>xs:string</assert-type>", {"R": items(i1)}, "fail"),
        ("<assert-type>xs:int</assert-type>", {"R": items(i1)}, "fail"),
        ("<assert-type>xs:integer*</assert-type>", {"R": items(i1, i1)}, "pass"),
        ("<assert-type>xs:integer</assert-type>", {"R": items(i1, i1)}, "fail"),
        ("<assert-type>element(a)</assert-type>", {"R": items(("node:element", "x"))}, "pass"),
        ("<assert-type>attribute()</assert-type>", {"R": items(("node:element", "x"))}, "fail"),
        ("<assert>$result</assert>", {"R": [], "C1": items(("node:element", ""))}, "pass"),
        ("<assert>$result</assert>", {"R": [], "C1": []}, "fail"),
        ("<assert>$result</assert>", {"R": [], "C1": ("error", "XPST0003", "")}, "assertion-error"),
        ("<any-of><assert-true/><error code='FOAR0001'/></any-of>", {"R": ("error", "FOAR0001", "")}, "pass"),
        ("<all-of><assert-count>1</assert-count><assert-true/></all-of>", {"R": items(i1)}, "fail"),
        ("<not><assert-true/></not>", {"R": items(("xs:boolean", "false"))}, "pass"),
        ("<error code='*'/>", {"R": ("exception", "EAccessViolation", "")}, "fail"),
        ("<assert-deep-eq>1</assert-deep-eq>", {"R": items(("xs:untypedAtomic", "1")), "V1": items(i1)}, "fail"),
        ("<assert-eq>1</assert-eq>", {"R": items(("node:element", "1")), "V1": items(i1)}, "fail"),
        ("<assert-type>element(a)</assert-type>", {"R": [("node:element", "Q{urn:x}a", "")]}, "fail"),
        ("<assert-string-value normalize-space='true'>a b</assert-string-value>",
         {"R": items(("xs:string", "a" + chr(160) + "b"))}, "fail"),
        ("<assert-permutation>1, 0</assert-permutation>", {"R": items(("xs:double", "0"), i1),
                                                           "V1": items(i1, ("xs:integer", "0"))}, "pass"),
        ("<assert-permutation>1, 1</assert-permutation>", {"R": items(i1, ("xs:integer", "2")),
                                                           "V1": items(i1, i1)}, "fail"),
        ("<assert-eq>x</assert-eq>", {"R": items(("xs:dateTime", "2000-01-01T01:00:00+01:00")),
                                      "V1": items(("xs:dateTime", "2000-01-01T00:00:00Z"))}, "pass"),
        ("<assert-eq>x</assert-eq>", {"R": items(("xs:dateTime", "2000-01-01T01:00:00Z")),
                                      "V1": items(("xs:dateTime", "2000-01-01T00:00:00Z"))}, "fail"),
        ("<assert-eq>x</assert-eq>", {"R": items(("xs:time", "24:00:00")),
                                      "V1": items(("xs:time", "00:00:00"))}, "pass"),
        ("<assert-permutation>x</assert-permutation>",
         {"R": items(("xs:double", "9007199254740992"), ("xs:integer", "9007199254740992")),
          "V1": items(("xs:integer", "9007199254740992"), ("xs:integer", "9007199254740993"))}, "pass"),
        ("<assert-eq>x</assert-eq>", {"R": items(("xs:dateTime", "0001-01-01T00:00:00+01:00")),
                                      "V1": items(("xs:dateTime", "0001-01-01T00:00:00+01:00"))}, "pass"),
        ("<assert-eq>x</assert-eq>", {"R": items(("xs:dateTime", "9999-01-01T01:00:00+01:00")),
                                      "V1": items(("xs:dateTime", "9999-01-01T00:00:00Z"))}, "pass"),
        ("<assert-eq>x</assert-eq>", {"R": items(("xs:dateTime", "-0044-03-15T12:00:00Z")),
                                      "V1": items(("xs:dateTime", "-0044-03-15T13:00:00+01:00"))}, "pass"),
        ("<assert-eq>x</assert-eq>", {"R": items(("xs:dateTime", "2000-01-01T00:00:00")),
                                      "V1": items(("xs:dateTime", "2000-01-01T00:00:00Z"))}, "pass"),
        ("<assert-eq>x</assert-eq>", {"R": items(("xs:dateTime", "-0001-12-31T23:00:00Z")),
                                      "V1": items(("xs:dateTime", "0001-01-01T00:00:00+01:00"))}, "pass"),
        ("<assert-permutation>x</assert-permutation>", {"R": items(*([i1] * 1000)), "V1": items(*([i1] * 1000))},
         "pass"),
        ("<assert-permutation>x</assert-permutation>", {"R": items(*([i1] * 999 + [("xs:integer", "2")])),
                                                        "V1": items(*([i1] * 1000))}, "fail"),
        ("<assert-xml>&lt;a x='1'>t&lt;/a></assert-xml>",
         {"R": items(("node:element", "t")), "TR": {0: ["start - Q{}a", "attr - Q{}x 1", "text t", "end"]}}, "pass"),
        ("<assert-xml>&lt;a x='2'>t&lt;/a></assert-xml>",
         {"R": items(("node:element", "t")), "TR": {0: ["start - Q{}a", "attr - Q{}x 1", "text t", "end"]}}, "fail"),
        ("<assert-xml>&lt;a>&lt;!--c-->&lt;?p d?>&lt;/a></assert-xml>",
         {"R": items(("node:document-node", "")), "TR": {0: ["start - Q{}a", "comment c", "pi p d", "end"]}},
         "pass"),
        ("<assert-xml>1 2</assert-xml>", {"R": items(i1, ("xs:integer", "2"))}, "pass"),
        ("<assert-xml>12</assert-xml>", {"R": items(i1, ("xs:integer", "2"))}, "fail"),
        ("<assert-xml>a1</assert-xml>", {"R": items(("node:text", "a"), i1), "TR": {0: ["text a"]}}, "pass"),
        ("<assert-xml>&lt;p:a xmlns:p='u'/></assert-xml>",
         {"R": items(("node:element", "")), "TR": {0: ["start q Q{u}a", "end"]}}, "fail"),
        ("<assert-xml ignore-prefixes='true'>&lt;p:a xmlns:p='u'/></assert-xml>",
         {"R": items(("node:element", "")), "TR": {0: ["start q Q{u}a", "end"]}}, "pass"),
        ("<assert-xml>x='1'</assert-xml>", {"R": items(("node:attribute", "1")), "TR": {0: ["attr - Q{}x 1"]}},
         "fail"),
        ("<assert-xml>&lt;a></assert-xml>", {"R": []}, "assertion-error"),
        ("<assert-xml>&lt;a>t&lt;/a>\n </assert-xml>",
         {"R": items(("node:element", "t")), "TR": {0: ["start - Q{}a", "text t", "end"]}}, "pass"),
        ("<assert-xml>&lt;a>t &lt;/a></assert-xml>",
         {"R": items(("node:element", "t")), "TR": {0: ["start - Q{}a", "text t", "end"]}}, "fail"),
        ("<assert-type>document-node(element(a))</assert-type>",
         {"R": items(("node:document", "")), "C1": items(b_true)}, "pass"),
        ("<assert-type>document-node(element(a))</assert-type>",
         {"R": items(("node:document", "")), "C1": items(("xs:boolean", "false"))}, "fail"),
        ("<assert-type>document-node(element(a))</assert-type>",
         {"R": items(("node:document", "")), "C1": ("error", "XPST0003", "")}, "assertion-error"),
        ("<assert-type>xs:integer?</assert-type>", {"R": items(i1, i1)}, "fail"),
        ("<assert-xml ignore-prefixes=' 1 '>&lt;p:a xmlns:p='u'/></assert-xml>",
         {"R": items(("node:element", "")), "TR": {0: ["start q Q{u}a", "end"]}}, "pass"),
        ("<assert-xml>&lt;?xml version='1.0'?>\n&lt;a/></assert-xml>",
         {"R": items(("node:element", "")), "TR": {0: ["start - Q{}a", "end"]}}, "pass"),
    ]
    # maps and arrays: made-up helper lines (the form escaped as the helper
    # writes it), read by parse_output
    def lines(*ls):
        text = "case t" + chr(10) + chr(10).join(ls) + chr(10) + "done" + chr(10)
        return parse_output(text)["t"]

    def m(tag, nf):
        return "%s %s %s" % (tag, "map(*)" if nf.startswith("map{") else "array(*)", esc(nf))
    m1 = 'map{xs:string "a":(xs:integer "1"), xs:integer "2":(xs:string "x", xs:string "y")}'
    # the same map: other order, the key 2 as a decimal (op:same-key)
    m1b = 'map{xs:decimal "2":(xs:string "x", xs:string "y"), xs:string "a":(xs:double "1")}'
    m2 = 'map{xs:string "a":(xs:integer "1"), xs:integer "2":(xs:string "y", xs:string "x")}'
    a1 = 'array[(xs:integer "1"), (), (xs:integer "2", xs:integer "3")]'
    cases += [
        ("<assert-deep-eq>x</assert-deep-eq>", lines("R count 1", m("R", m1), "V1 count 1", m("V1", m1b)), "pass"),
        ("<assert-deep-eq>x</assert-deep-eq>", lines("R count 1", m("R", m1), "V1 count 1", m("V1", m2)), "fail"),
        ("<assert-deep-eq>x</assert-deep-eq>", lines("R count 1", m("R", 'map{xs:string "1":()}'),
                                                     "V1 count 1", m("V1", 'map{xs:integer "1":()}')), "fail"),
        ("<assert-deep-eq>x</assert-deep-eq>", lines("R count 1", m("R", 'map{xs:untypedAtomic "1":()}'),
                                                     "V1 count 1", m("V1", 'map{xs:anyURI "1":()}')), "pass"),
        ("<assert-deep-eq>x</assert-deep-eq>", lines("R count 1", m("R", 'map{xs:double "NaN":()}'),
                                                     "V1 count 1", m("V1", 'map{xs:float "NaN":()}')), "pass"),
        # 0.1 as a float is another number than 0.1 as a decimal
        ("<assert-deep-eq>x</assert-deep-eq>", lines("R count 1", m("R", 'map{xs:float "0.1":()}'),
                                                     "V1 count 1", m("V1", 'map{xs:decimal "0.1":()}')), "fail"),
        ("<assert-deep-eq>x</assert-deep-eq>", lines("R count 1", m("R", 'map{xs:date "2000-01-01Z":()}'),
                                                     "V1 count 1", m("V1", 'map{xs:date "2000-01-01":()}')), "fail"),
        ("<assert-deep-eq>x</assert-deep-eq>",
         lines("R count 1", m("R", 'map{xs:dateTime "2000-01-01T01:00:00+01:00":()}'),
               "V1 count 1", m("V1", 'map{xs:dateTime "2000-01-01T00:00:00Z":()}')), "pass"),
        ("<assert-deep-eq>x</assert-deep-eq>", lines("R count 1", m("R", 'map{}'), "V1 count 1",
                                                     m("V1", 'array[]')), "fail"),
        ("<assert-deep-eq>x</assert-deep-eq>", lines("R count 1", m("R", a1), "V1 count 1", m("V1", a1)), "pass"),
        ("<assert-deep-eq>x</assert-deep-eq>",
         lines("R count 1", m("R", a1), "V1 count 3", "V1 xs:integer 1", "V1 xs:integer 2", "V1 xs:integer 3"),
         "fail"),
        ("<assert-deep-eq>x</assert-deep-eq>", lines("R count 1", m("R", 'array[(xs:integer "1", xs:integer "2")]'),
                                                     "V1 count 1", m("V1", 'array[(xs:integer "1"), (xs:integer "2")]')),
         "fail"),
        ("<assert-deep-eq>x</assert-deep-eq>", lines("R count 1", m("R", "array[(" + m1 + ")]"),
                                                     "V1 count 1", m("V1", "array[(" + m1b + ")]")), "pass"),
        ("<assert-deep-eq>x</assert-deep-eq>", lines("R count 1", m("R", 'map{xs:string "a":(node element "Q{}a" "")}'),
                                                     "V1 count 1", m("V1", 'map{xs:string "a":(node element "Q{}a" "")}')),
         "assertion-unsupported"),
        # a decided difference wins over the nodes
        ("<assert-deep-eq>x</assert-deep-eq>", lines("R count 1", m("R", 'map{xs:string "a":(node element "Q{}a" ""), '
                                                                    'xs:string "b":()}'),
                                                     "V1 count 1", m("V1", 'map{xs:string "a":(node element "Q{}a" ""), '
                                                                     'xs:string "c":()}')), "fail"),
        ("<assert-permutation>x</assert-permutation>",
         lines("R count 2", m("R", m1), m("R", a1), "V1 count 2", m("V1", a1), m("V1", m1b)), "pass"),
        ("<assert-eq>1</assert-eq>", lines("R count 1", m("R", 'array[(xs:integer "1")]'), "V1 count 1",
                                          "V1 xs:integer 1"), "pass"),
        ("<assert-eq>1</assert-eq>", lines("R count 1", m("R", 'array[(), (xs:decimal "1.0")]'), "V1 count 1",
                                          "V1 xs:integer 1"), "pass"),
        ("<assert-eq>1</assert-eq>", lines("R count 1", m("R", a1), "V1 count 1", "V1 xs:integer 1"), "fail"),
        ("<assert-eq>1</assert-eq>", lines("R count 1", m("R", 'map{xs:integer "1":()}'), "V1 count 1",
                                          "V1 xs:integer 1"), "fail"),
        ("<assert-count>1</assert-count>", lines("R count 1", m("R", a1)), "pass"),
        ("<assert-empty/>", lines("R count 1", m("R", 'array[]')), "fail"),
        ("<assert-true/>", lines("R count 1", m("R", 'array[(xs:boolean "true")]')), "fail"),
        ("<assert>$result</assert>", lines("R count 0", "C1 count 1", m("C1", 'map{}')), "assertion-error"),
        ("<assert-string-value>1</assert-string-value>", lines("R count 1", m("R", 'array[(xs:integer "1")]')),
         "fail"),
        ("<assert-string-value></assert-string-value>", lines("R count 1", m("R", 'map{}')), "fail"),
        ("<assert-type>map(*)</assert-type>", lines("R count 1", m("R", m1)), "pass"),
        ("<assert-type>array(*)</assert-type>", lines("R count 1", m("R", m1)), "fail"),
        ("<assert-type>map(*)</assert-type>", lines("R count 1", "R xs:integer 1"), "fail"),
        ("<assert-type>function(*)</assert-type>", lines("R count 1", m("R", a1)), "pass"),
        ("<assert-type>item()</assert-type>", lines("R count 1", m("R", m1)), "pass"),
        ("<assert-type>xs:anyAtomicType</assert-type>", lines("R count 1", m("R", m1)), "fail"),
        ("<assert-type>array(*)+</assert-type>", lines("R count 2", m("R", a1), m("R", "array[]")), "pass"),
        ("<assert-type>map(xs:string, xs:integer+)</assert-type>",
         lines("R count 1", m("R", 'map{xs:string "a":(xs:integer "1"), xs:string "b":(xs:byte "2", xs:integer "3")}')),
         "pass"),
        ("<assert-type>map(xs:string, xs:integer+)</assert-type>",
         lines("R count 1", m("R", 'map{xs:string "a":(xs:integer "1"), xs:string "b":()}')), "fail"),
        ("<assert-type>map(xs:string, xs:integer)</assert-type>", lines("R count 1", m("R", m1)), "fail"),
        ("<assert-type>map(xs:integer, xs:integer)</assert-type>", lines("R count 1", m("R", 'map{}')), "pass"),
        ("<assert-type>map(xs:integer, map(xs:integer, xs:string))</assert-type>",
         lines("R count 1", m("R", 'map{xs:integer "1":(map{xs:integer "2":(xs:string "x")})}')), "pass"),
        ("<assert-type>map(xs:integer, map(xs:integer, xs:string))</assert-type>",
         lines("R count 1", m("R", 'map{xs:integer "1":(map{xs:string "2":(xs:string "x")})}')), "fail"),
        ("<assert-type>map(xs:QName, element()+)</assert-type>",
         lines("R count 1", m("R", 'map{xs:QName "Q{u}a" "p:a":(node element "Q{}e" "")}')), "pass"),
        ("<assert-type>array(xs:string)</assert-type>",
         lines("R count 1", m("R", 'array[(xs:string "a"), (xs:NCName "b")]')), "pass"),
        ("<assert-type>array(xs:string)</assert-type>",
         lines("R count 1", m("R", 'array[(xs:string "a"), ()]')), "fail"),
        ("<assert-type>array(empty-sequence())</assert-type>", lines("R count 1", m("R", 'array[(), ()]')), "pass"),
        ("<assert-type>array(array(array(*)))</assert-type>", lines("R count 1", m("R", 'array[(array[(array[])])]')),
         "pass"),
        ("<assert-type>array(map(*))</assert-type>", lines("R count 1", m("R", 'array[(array[])]')), "fail"),
        # a function type is read by the engine
        ("<assert-type>function(xs:anyAtomicType) as item()*</assert-type>",
         lines("R count 1", m("R", 'map{}'), "C1 count 1", "C1 xs:boolean true"), "pass"),
        ("<assert-xml>1 2 3</assert-xml>", lines("R count 1", m("R", a1)), "pass"),
        ("<assert-xml>&lt;a>t&lt;/a>1&lt;b/></assert-xml>",
         lines("R count 2", m("R", 'array[(node element "Q{}a" "t"), (xs:integer "1")]'),
               "R tree member 0", "R tree start - Q{}a", "R tree text t", "R tree end",
               "R node element Q{}b ", "R tree start - Q{}b", "R tree end"), "pass"),
        ("<assert-xml>&lt;a>t&lt;/a>1</assert-xml>",
         lines("R count 1", m("R", 'array[(xs:integer "1"), (node element "Q{}a" "t")]'),
               "R tree member 1", "R tree start - Q{}a", "R tree text t", "R tree end"), "fail"),
        ("<assert-xml></assert-xml>", lines("R count 1", m("R", 'map{}')), "fail"),
        # every node among the members needs its subtree lines, of its kind
        ("<assert-xml></assert-xml>", lines("R count 1", m("R", 'array[(node element "Q{}a" "")]')),
         "harness-error"),
        ("<assert-xml>x</assert-xml>", lines("R count 1", m("R", 'array[(node element "Q{}a" "")]'),
                                             "R tree member 0", "R tree text x"), "harness-error"),
        ("<assert-xml>x</assert-xml>", lines("R count 1", m("R", 'array[(node text - "x")]'),
                                             "R tree member 0", "R tree text x"), "pass"),
        ("<assert-xml></assert-xml>", lines("R count 1", m("R", 'array[(node document-node - "")]'),
                                            "R tree member 0"), "pass"),
        # map keys: op:same-key
        ("<assert-deep-eq>x</assert-deep-eq>", lines("R count 1", m("R", 'map{xs:float "1":()}'),
                                                     "V1 count 1", m("V1", 'map{xs:double "1":()}')), "pass"),
        ("<assert-deep-eq>x</assert-deep-eq>", lines("R count 1", m("R", 'map{xs:float "0.1":()}'),
                                                     "V1 count 1", m("V1", 'map{xs:double "0.1":()}')), "fail"),
        ("<assert-deep-eq>x</assert-deep-eq>", lines("R count 1", m("R", 'map{xs:float "INF":()}'),
                                                     "V1 count 1", m("V1", 'map{xs:double "INF":()}')), "pass"),
        ("<assert-deep-eq>x</assert-deep-eq>", lines("R count 1", m("R", 'map{xs:double "-INF":()}'),
                                                     "V1 count 1", m("V1", 'map{xs:double "INF":()}')), "fail"),
        ("<assert-deep-eq>x</assert-deep-eq>", lines("R count 1", m("R", 'map{xs:double "-0":()}'),
                                                     "V1 count 1", m("V1", 'map{xs:integer "0":()}')), "pass"),
        ("<assert-deep-eq>x</assert-deep-eq>", lines("R count 1", m("R", 'map{xs:QName "Q{u}a" "p:a":()}'),
                                                     "V1 count 1", m("V1", 'map{xs:QName "Q{u}a" "q:a":()}')), "pass"),
        ("<assert-deep-eq>x</assert-deep-eq>", lines("R count 1", m("R", 'map{xs:QName "Q{u}a" "p:a":()}'),
                                                     "V1 count 1", m("V1", 'map{xs:QName "Q{v}a" "p:a":()}')), "fail"),
        ("<assert-deep-eq>x</assert-deep-eq>", lines("R count 1", m("R", 'map{xs:dayTimeDuration "PT60S":()}'),
                                                     "V1 count 1", m("V1", 'map{xs:duration "PT1M":()}')), "pass"),
        # durations exactly, beyond 28 digits
        ("<assert-deep-eq>x</assert-deep-eq>",
         lines("R count 1", m("R", 'map{xs:dayTimeDuration "PT1.00000000000000000000000000001S":()}'),
               "V1 count 1", m("V1", 'map{xs:dayTimeDuration "PT1S":()}')), "fail"),
        ("<assert-eq>x</assert-eq>", lines("R count 1", "R xs:dayTimeDuration PT1.00000000000000000000000000001S",
                                          "V1 count 1", "V1 xs:dayTimeDuration PT1S"), "fail"),
        ("<assert-deep-eq>x</assert-deep-eq>", lines("R count 1", m("R", 'map{xs:time "24:00:00":()}'),
                                                     "V1 count 1", m("V1", 'map{xs:time "00:00:00":()}')), "pass"),
        ("<assert-deep-eq>x</assert-deep-eq>", lines("R count 1", m("R", 'map{xs:time "10:00:00Z":()}'),
                                                     "V1 count 1", m("V1", 'map{xs:time "10:00:00":()}')), "fail"),
        ("<assert-deep-eq>x</assert-deep-eq>", lines("R count 1", m("R", 'map{xs:integer "1":(), xs:integer "2":()}'),
                                                     "V1 count 1", m("V1", 'map{xs:integer "1":()}')), "fail"),
        # keys of the g types are not compared here
        ("<assert-deep-eq>x</assert-deep-eq>", lines("R count 1", m("R", 'map{xs:gYear "2000Z":()}'),
                                                     "V1 count 1", m("V1", 'map{xs:gYear "2000Z":()}')),
         "assertion-unsupported"),
        # a function item against a map or array is not decided here, even
        # when another pair differs or under not
        ("<assert-deep-eq>x</assert-deep-eq>", lines("R count 1", m("R", 'array[(function(*) "Q{u}f" 1)]'),
                                                     "V1 count 1", m("V1", 'array[(map{})]')), "assertion-unsupported"),
        ("<not><assert-deep-eq>x</assert-deep-eq></not>",
         lines("R count 1", m("R", 'array[(function(*) "Q{u}f" 1)]'), "V1 count 1", m("V1", 'array[(array[])]')),
         "assertion-unsupported"),
        ("<not><assert-deep-eq>x</assert-deep-eq></not>",
         lines("R count 2", "R function(*) Q{u}f 1", "R xs:integer 1", "V1 count 2", m("V1", 'map{}'),
               "V1 xs:integer 2"), "assertion-unsupported"),
        ("<assert-permutation>x</assert-permutation>",
         lines("R count 1", m("R", 'map{}'), "V1 count 1", "V1 function(*) Q{u}f 1"), "assertion-unsupported"),
        # xs:numeric is read here; types the matcher does not know go to the engine
        ("<assert-type>array(xs:numeric)</assert-type>", lines("R count 1", m("R", 'array[(xs:integer "1")]')),
         "pass"),
        ("<assert-type>array(xs:numeric)</assert-type>", lines("R count 1", m("R", 'array[(xs:string "1")]')),
         "fail"),
        ("<assert-type>map(xs:numeric, xs:string)</assert-type>",
         lines("R count 1", m("R", 'map{xs:double "1":(xs:string "a")}')), "pass"),
        ("<assert-type>xs:numeric</assert-type>", lines("R count 1", "R xs:float 1"), "pass"),
        ("<assert-type>xs:numeric</assert-type>", lines("R count 1", "R xs:string 1"), "fail"),
        ("<assert-type>array(xs:NOTATION)</assert-type>",
         lines("R count 1", m("R", 'array[]'), "C1 count 1", "C1 xs:boolean false"), "fail"),
        # a function item anywhere in a container pair, whatever the lengths
        ("<assert-deep-eq>x</assert-deep-eq>",
         lines("R count 1", m("R", 'array[(function(*) "Q{u}f" 1, xs:integer "1")]'),
               "V1 count 1", m("V1", 'array[(map{})]')), "assertion-unsupported"),
        ("<not><assert-deep-eq>x</assert-deep-eq></not>",
         lines("R count 1", m("R", 'array[(function(*) "Q{u}f" 1, xs:integer "1")]'),
               "V1 count 1", m("V1", 'array[(map{})]')), "assertion-unsupported"),
        ("<not><assert-deep-eq>x</assert-deep-eq></not>",
         lines("R count 1", m("R", 'map{xs:string "a":(array[(function(*) - 1)])}'),
               "V1 count 1", m("V1", 'map{xs:string "b":()}')), "assertion-unsupported"),
        # g types inside maps and arrays: only equal forms are decided
        ("<assert-deep-eq>x</assert-deep-eq>", lines("R count 1", m("R", 'array[(xs:gDay "---02+14:00")]'),
                                                     "V1 count 1", m("V1", 'array[(xs:gDay "---01-10:00")]')),
         "assertion-unsupported"),
        ("<not><assert-deep-eq>x</assert-deep-eq></not>",
         lines("R count 1", m("R", 'map{xs:string "a":(xs:gYear "2000Z")}'),
               "V1 count 1", m("V1", 'map{xs:string "a":(xs:gYear "2000+00:00")}')), "assertion-unsupported"),
        ("<assert-deep-eq>x</assert-deep-eq>", lines("R count 1", m("R", 'array[(xs:gDay "---02Z")]'),
                                                     "V1 count 1", m("V1", 'array[(xs:gDay "---02Z")]')), "pass"),
        # EQNames in element() and attribute()
        ("<assert-type>array(element(Q{urn}a))</assert-type>",
         lines("R count 1", m("R", 'array[(node element "Q{urn}a" "")]')), "pass"),
        ("<assert-type>array(element(Q{urn}b))</assert-type>",
         lines("R count 1", m("R", 'array[(node element "Q{urn}a" "")]')), "fail"),
        ("<assert-type>element(Q{urn}a)</assert-type>", lines("R count 1", "R node element Q{urn}a "), "pass"),
        ("<assert-type>attribute(Q{}x)</assert-type>", lines("R count 1", "R node attribute Q{}x 1"), "pass"),
        # xs:dateTimeStamp is an xs:dateTime
        ("<assert-type>array(xs:dateTime)</assert-type>",
         lines("R count 1", m("R", 'array[(xs:dateTimeStamp "2000-01-01T00:00:00Z")]')), "pass"),
        ("<assert-type>xs:dateTimeStamp</assert-type>", lines("R count 1", "R xs:dateTime 2000-01-01T00:00:00Z"),
         "fail"),
        # serialization: a namespace node is refused; the subtree lines of a
        # member must belong to its node
        ("<assert-xml></assert-xml>", lines("R count 1", m("R", 'array[(node namespace "Q{}p" "urn:p")]'),
                                            "R tree member 0"), "fail"),
        ("<assert-xml>&lt;b/></assert-xml>", lines("R count 1", m("R", 'array[(node element "Q{}a" "")]'),
                                                    "R tree member 0", "R tree start - Q{}b", "R tree end"),
         "harness-error"),
        ("<assert-xml>&lt;?p d?></assert-xml>",
         lines("R count 1", m("R", 'array[(node processing-instruction "Q{}p" "d")]'), "R tree member 0",
               "R tree pi p d"), "pass"),
        ("<assert-xml>&lt;?q d?></assert-xml>",
         lines("R count 1", m("R", 'array[(node processing-instruction "Q{}p" "d")]'), "R tree member 0",
               "R tree pi q d"), "harness-error"),
        # g types and xs:dateTimeStamp from arrays in assert-eq: only equal
        # forms are decided
        ("<assert-eq>x</assert-eq>", lines("R count 1", m("R", 'array[(xs:gDay "---02+14:00")]'),
                                          "V1 count 1", "V1 xs:gDay ---01-10:00"), "assertion-unsupported"),
        ("<not><assert-eq>x</assert-eq></not>", lines("R count 1", m("R", 'array[(xs:gDay "---02+14:00")]'),
                                                     "V1 count 1", "V1 xs:gDay ---01-10:00"), "assertion-unsupported"),
        ("<not><assert-eq>x</assert-eq></not>",
         lines("R count 1", m("R", 'array[(xs:dateTimeStamp "2000-01-01T00:00:00Z")]'),
               "V1 count 1", "V1 xs:dateTime 2000-01-01T00:00:00Z"), "assertion-unsupported"),
        ("<assert-eq>x</assert-eq>", lines("R count 1", m("R", 'array[(xs:gDay "---02Z")]'),
                                          "V1 count 1", "V1 xs:gDay ---02Z"), "pass"),
        # an xs:dateTimeStamp key is the same key as an xs:dateTime of the same instant
        ("<assert-deep-eq>x</assert-deep-eq>",
         lines("R count 1", m("R", 'map{xs:dateTimeStamp "2000-01-01T01:00:00+01:00":()}'),
               "V1 count 1", m("V1", 'map{xs:dateTime "2000-01-01T00:00:00Z":()}')), "pass"),
        # a function item against a map or array in the common part of
        # sequences of other lengths
        ("<not><assert-deep-eq>x</assert-deep-eq></not>",
         lines("R count 2", m("R", 'array[(function(*) "Q{u}f" 1)]'), "R xs:integer 1",
               "V1 count 1", m("V1", 'array[(map{})]')), "assertion-unsupported"),
        ("<assert-deep-eq>x</assert-deep-eq>",
         lines("R count 2", m("R", 'array[]'), "R xs:integer 1", "V1 count 1", m("V1", 'array[]')), "fail"),
        # one subtree per member, of its kind, name and string value
        ("<assert-xml>richtig</assert-xml>", lines("R count 1", m("R", 'array[(node text - "falsch")]'),
                                                   "R tree member 0", "R tree text richtig"), "harness-error"),
        ("<assert-xml>&lt;a/>&lt;b/></assert-xml>",
         lines("R count 1", m("R", 'array[(node element "Q{}a" "")]'), "R tree member 0",
               "R tree start - Q{}a", "R tree end", "R tree start - Q{}b", "R tree end"), "harness-error"),
        ("<assert-xml>&lt;a>y&lt;/a></assert-xml>",
         lines("R count 1", m("R", 'array[(node element "Q{}a" "x")]'), "R tree member 0",
               "R tree start - Q{}a", "R tree text y", "R tree end"), "harness-error"),
        ("<assert-xml>&lt;a n='v'>x&lt;b>y&lt;/b>&lt;/a></assert-xml>",
         lines("R count 1", m("R", 'array[(node element "Q{}a" "xy")]'), "R tree member 0",
               "R tree start - Q{}a", "R tree attr - Q{}n v", "R tree text x", "R tree start - Q{}b",
               "R tree text y", "R tree end", "R tree end"), "pass"),
        ("<assert-xml>&lt;?p d?></assert-xml>",
         lines("R count 1", m("R", 'array[(node processing-instruction "Q{}p" "e")]'), "R tree member 0",
               "R tree pi p d"), "harness-error"),
        # an item type nested too deep is left to the engine
        ("<assert-type>" + "array(" * 600 + "xs:integer" + ")" * 600 + "</assert-type>",
         lines("R count 1", m("R", 'array[]'), "C1 count 1", "C1 xs:boolean true"), "pass"),
        # an unexpected exception while checking: a harness error of the case
        ("<assert-count>x</assert-count>", lines("R count 1", "R xs:integer 1"), "harness-error"),
        ("<assert-count>1</assert-count>", lines("R tree text x", "R count 1", "R xs:integer 1"), "harness-error"),
        # too deep: this case fails, the others go on
        ("<assert-count>1</assert-count>",
         lines("R count 1", m("R", "array[(" * (MAX_DEPTH + 1) + ")]" * (MAX_DEPTH + 1)), "R xs:integer 1"), "fail"),
        ("<assert-count>1</assert-count>",
         lines("R count 1", m("R", "array[(" * MAX_DEPTH + ")]" * MAX_DEPTH)), "pass"),
    ]
    bad = 0
    for xml, r, want in cases:
        e = el(xml)
        idx = {}
        for k, sub in enumerate([x for x in e.iter() if x.tag.replace(NS, "") in
                                 ("assert", "assert-eq", "assert-deep-eq", "assert-permutation")]):
            idx[id(sub)] = 1
        for sub in e.iter(NS + "assert-type"):
            if not type_readable(" ".join((sub.text or "").split()).rstrip("?*+").strip()):
                idx[id(sub)] = 1
        for sub in e.iter(NS + "assert-xml"):
            idx[id(sub)] = sub.text or ""
        try:
            # judge: a harness error of the case comes first
            got = "harness-error" if "harness" in r else check(e, r, idx)[0]
        except Exception:
            # main() counts an exception of the checker as a harness error
            got = "harness-error"
        if got != want:
            bad += 1
            print("self-test: %s on %r gives %s, expected %s" % (xml, r, got, want))
    # judge: an exception is a failure whatever the assertion (also under not)
    fake = Case("t", "t", "t")
    fake.result = el("<not><assert-true/></not>")
    if judge(fake, {"R": ("exception", "EAccessViolation", "")})[0] != "fail":
        bad += 1
        print("self-test: an exception under not does not fail")
    # expected files: byte order mark, declared encoding, UTF-16
    plain = xml_events(("<a>" + chr(0xe9) + "</a>").encode("utf-8"), False)
    for data in (bytes([0xef, 0xbb, 0xbf]) + b"<a>" + bytes([0xc3, 0xa9]) + b"</a>",
                 b"<?xml version='1.0' encoding='ISO-8859-1'?>" + bytes([10]) + b"<a>" + bytes([0xe9]) + b"</a>",
                 bytes([0xef, 0xbb, 0xbf]) + b"<?xml version='1.0'?><a>" + bytes([0xc3, 0xa9]) + b"</a>",
                 "<a>" + chr(0xe9) + "</a>"):
        if isinstance(data, str):
            data = data.encode("utf-16")
        if xml_events(data, False) != plain:
            bad += 1
            print("self-test: expected file %r not read as %r" % (data, plain))
    # inline text is not decoded again; only XML white space follows a
    # declaration
    if xml_events("<?xml version='1.0' encoding='ISO-8859-1'?><a>" + chr(0xe9) + "</a>", False) != plain:
        bad += 1
        print("self-test: inline text decoded twice")
    if xml_events("<?xml version='1.0'?>" + chr(0xa0) + "<a/>", False) == xml_events("<a/>", False):
        bad += 1
        print("self-test: U+00A0 after the declaration dropped")
    for codec in ("utf-16-be", "utf-16-le"):
        data = ("<?xml version='1.0' encoding='%s'?><a>" % codec.upper() + chr(0xe9) + "</a>").encode(codec)
        if xml_events(data, False) != plain:
            bad += 1
            print("self-test: %s without byte order mark not read" % codec)
    # a line that is not a normal form is a harness error of its case
    for bad_line in ("R map(*) map{", "R array(*) " + esc('map{}'), "R map(*) " + esc('map{xs:string "a":()} x'),
                     # the same key twice, a key that is not atomic, a number that is not one
                     "R map(*) " + esc('map{xs:integer "1":(), xs:decimal "1.0":()}'),
                     "R map(*) " + esc('map{xs:string "a":(), xs:untypedAtomic "a":()}'),
                     "R map(*) " + esc('map{array[]:()}'),
                     "R map(*) " + esc('map{xs:double "junk":()}'),
                     "R array(*) " + esc('array[(xs:integer "1.5")]'),
                     # a container type as an atomic value, a decimal that is not one,
                     # the same key without an identity here
                     "R array(*) " + esc('array(*) "array[]"'),
                     "R map(*) " + esc('map{xs:decimal "INF":()}'),
                     "R map(*) " + esc('map{xs:gDay "---01":(), xs:gDay "---01":()}'),
                     # dates without their fields or off the calendar, the same
                     # instant as xs:dateTime and xs:dateTimeStamp keys, an
                     # integer out of range, a name that is not an expanded name
                     "R map(*) " + esc('map{xs:dateTime "2000-01-01":()}'),
                     "R map(*) " + esc('map{xs:date "2001-02-29":()}'),
                     "R map(*) " + esc('map{xs:dateTime "2000-01-01T00:00:00Z":(), '
                                       'xs:dateTimeStamp "2000-01-01T01:00:00+01:00":()}'),
                     "R array(*) " + esc('array[(xs:byte "128")]'),
                     "R array(*) " + esc('array[(function(*) "-" 1)]')):
        if "harness" not in lines("R count 1", bad_line):
            bad += 1
            print("self-test: %r read" % bad_line)
    form_count, form_bad = xdmform.self_test()
    print("self-test: %d checks, %d wrong" % (len(cases) + 25 + form_count, bad + form_bad))
    return 1 if bad or form_bad else 0


def main():
    ap = argparse.ArgumentParser()
    if os.name == "nt":
        default_exe = os.path.join(ROOT, "build", "fpc322-win64", "LandrixXmlQt3.exe")
    else:
        default_exe = os.path.join(ROOT, "build", "fpc322-linux", "LandrixXmlQt3")
    ap.add_argument("--exe", default=default_exe)
    ap.add_argument("--filter", default="")
    ap.add_argument("--jobs", type=int, default=os.cpu_count() or 4)
    ap.add_argument("--timeout", type=float, default=5.0, help="seconds per case")
    ap.add_argument("--profile", choices=sorted(BASELINES), default="xpath20",
                    help="the language profile; the Saxon profile has its own baseline")
    ap.add_argument("--update-baseline", action="store_true")
    ap.add_argument("--force-baseline", action="store_true",
                    help="with --update-baseline: write it even if baseline cases got worse")
    ap.add_argument("--verbose", action="store_true")
    ap.add_argument("--sets", type=suitesets.count, nargs="?", const=25, default=0, metavar="N",
                    help="list the N test sets (default 25) with the most cases that do not pass")
    ap.add_argument("--self-test", action="store_true", help="only check the assertion checks")
    args = ap.parse_args()
    if args.self_test:
        return self_test()
    if args.update_baseline and args.filter:
        sys.exit("--update-baseline needs the whole suite (no --filter)")
    if args.force_baseline and not args.update_baseline:
        sys.exit("--force-baseline only goes with --update-baseline")
    global BASELINE, PROFILE, SPECS, FEATURES, XSD_VERSIONS
    global SUITE_NAME, COMMIT, URL, CATALOG_SHA256, SUITE_DIR, SUITE
    PROFILE = args.profile
    SPECS = SPECS_BY_PROFILE[PROFILE]
    FEATURES = FEATURES_BY_PROFILE[PROFILE]
    XSD_VERSIONS = XSD_VERSIONS_BY_PROFILE[PROFILE]
    BASELINE = BASELINES[PROFILE]
    if PROFILE == "xpath40":
        SUITE_NAME, COMMIT, URL, CATALOG_SHA256 = "QT4", QT4_COMMIT, QT4_URL, QT4_CATALOG_SHA256
        SUITE_DIR = QT4_SUITE_DIR
        SUITE = os.path.join(SUITE_DIR, "qt4tests-" + COMMIT)
    if not os.path.exists(os.path.join(SUITE, "catalog.xml")):
        download()
    check_catalog()
    exe = os.path.abspath(args.exe)
    if not os.path.exists(exe):
        sys.exit("helper not found: " + exe)

    cases = load_cases(args.filter)
    if args.filter and not cases:
        sys.exit("--filter %r matches no case" % args.filter)
    exit_problems = []
    signature = []
    by_set = collections.OrderedDict()
    for c in cases:
        if c.excluded:
            c.outcome, c.detail = "excluded", c.excluded
        elif c.harness:
            c.outcome, c.detail = "harness-error", c.harness
        else:
            by_set.setdefault(c.test_set, []).append(c)
    with concurrent.futures.ThreadPoolExecutor(args.jobs) as pool:
        futures = {pool.submit(run_set, exe, cs, args.timeout, PROFILE): cs for cs in by_set.values()}
        for fut in concurrent.futures.as_completed(futures):
            cs = futures[fut]
            results = fut.result()
            if EXIT_KEY in results:
                exit_problems.append(results[EXIT_KEY])
            for c in cs:
                c.gave_error = isinstance(results.get(c.name, {}).get("R"), tuple)
                try:
                    c.outcome, c.detail = judge(c, results.get(c.name, {"harness": "missing"}))
                except Exception as e:
                    c.outcome, c.detail = "harness-error", "checker: %s: %s" % (type(e).__name__, e)
                for v in results.get(c.name, {}).values():
                    if isinstance(v, tuple) and v[:2] == ("exception", "ELandrixXmlXPathSignatureCheck"):
                        signature.append("%s: %s" % (c.key, v[2][:200]))

    os.makedirs(WORK, exist_ok=True)
    with open(os.path.join(WORK, "results-%s.txt" % PROFILE), "w", encoding="utf-8", newline="\n") as f:
        for c in sorted(cases, key=lambda c: c.key):
            f.write("%s\t%s\t%s\n" % (c.key, c.outcome, c.detail.replace("\n", " ").replace("\t", " ")))

    applicable = [c for c in cases if c.outcome != "excluded"]
    totals = collections.Counter(c.outcome for c in applicable)
    print("%s %s, profile %s: %d cases, %d excluded, %d applicable" % (SUITE_NAME, COMMIT[:7], PROFILE, len(cases), len(cases) - len(applicable),
                                                         len(applicable)))
    for o in ("pass", "wrong-code", "fail", "assertion-error", "assertion-unsupported", "harness-error"):
        print("  %-22s %6d" % (o, totals[o]))
    if PROFILE == "xpath40":
        print("  of the passes, %d gave an expected error" % sum(c.outcome == "pass" and c.gave_error for c in applicable))
    print("per category (pass / applicable):")
    cats = collections.defaultdict(collections.Counter)
    for c in applicable:
        cats[c.category][c.outcome] += 1
    for cat in sorted(cats):
        n = sum(cats[cat].values())
        print("  %-6s %6d / %6d  %5.1f %%" % (cat, cats[cat]["pass"], n, 100.0 * cats[cat]["pass"] / n))
    fails = collections.Counter(fail_class(c) for c in applicable if c.outcome == "fail")
    print("failures by kind:")
    for k, n in fails.most_common(12):
        print("  %-22s %6d" % (k, n))
    missing = collections.Counter()
    for c in applicable:
        if c.outcome == "fail" and c.detail.startswith("XPST0017"):
            m = re.search(r"([A-Za-z][\w.-]*:)?[A-Za-z][\w.-]*#\d+|function [^ ]+|unknown function [^ ]+", c.detail)
            missing[m.group(0) if m else c.detail[:60]] += 1
    if missing:
        print("most frequent XPST0017:")
        for k, n in missing.most_common(15):
            print("  %-40s %5d" % (k, n))
    if args.verbose:
        for c in applicable:
            if c.outcome != "pass":
                print("%s %s: %s" % (c.outcome, c.key, c.detail))

    status = 0
    harness = [c for c in applicable if c.outcome == "harness-error"]
    if harness:
        print("%d harness errors (see build/qt3/results-%s.txt)" % (len(harness), PROFILE))
        status = 1
    for p in sorted(exit_problems):
        print("HARNESS helper " + p)
        status = 1
    base = read_baseline()
    if base is None or not base:
        print("baseline %s is %s" % (os.path.relpath(BASELINE, ROOT),
                                    "missing" if base is None else "empty"))
        if not args.update_baseline:
            return 1
        base = {}
    if args.filter:
        base = {k: o for k, o in base.items() if k.startswith(args.filter)}
    for k, why in sorted(PLATFORM_DEPENDENT.items()):
        if k in {c.key for c in applicable}:
            print("platform-dependent %s: %s (%s)" % (k, [c.outcome for c in applicable if c.key == k][0], why))
    now = {c.key: c for c in cases}
    worse = []
    for k, o in sorted(base.items()):
        if k in PLATFORM_DEPENDENT:
            continue
        c = now.get(k)
        if c is None or RANK.get(c.outcome, 9) > RANK[o]:
            worse.append("%s: %s -> %s %s" % (k, o, c.outcome if c else "missing", c.detail if c else ""))
    better = [c for c in applicable if c.outcome in ("pass", "wrong-code") and c.key not in PLATFORM_DEPENDENT and
              (c.key not in base or RANK[c.outcome] < RANK[base[c.key]])]
    suitesets.report([(c.key, c.outcome) for c in cases], base,
                     os.path.join(WORK, "sets-%s.txt" % PROFILE), args.sets, PLATFORM_DEPENDENT)
    print("baseline: %d cases, %d worse, %d better" % (len(base), len(worse), len(better)))
    for w in worse[:50]:
        print("  WORSE " + w)
    if PROFILE == "saxon" and not args.filter:
        # the regression list of the XPath fuzzer (tools/fuzz-xpath.py):
        # its expressions against the stored results of Saxon
        fuzz = subprocess.run([sys.executable, os.path.join(ROOT, "tools", "fuzz-xpath.py"), "--regress",
                               "--exe", exe])
        if fuzz.returncode != 0:
            print("FUZZ REGRESSION: the regression list of the XPath fuzzer failed (exit code %d)" % fuzz.returncode)
            status = 1
    if signature:
        print("signature check failed in %d cases:" % len(signature))
        for s in sorted(signature)[:50]:
            print("  SIGNATURE " + s)
        status = 1
    if args.update_baseline:
        if status:
            print("baseline not written: harness errors or signature check failures")
            return 1
        if worse and not args.force_baseline:
            print("baseline not written: cases got worse (--force-baseline to accept them)")
            return 1
        write_baseline(cases)
        print("baseline written:", os.path.relpath(BASELINE, ROOT))
        return 0
    if worse:
        status = 1
    return status


if __name__ == "__main__":
    sys.exit(main())
