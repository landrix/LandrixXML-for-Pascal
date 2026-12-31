#!/usr/bin/env python3
"""Fuzzer for the experimental XPath 4.0 profile (xppXPath40).

There is no second implementation of the draft to compare with, so the
three parts check different things:

  regex   random regular expressions in the syntax of XPath 4.0 (lookahead,
          lookbehind, named groups, back-references, word boundaries,
          comments, categories and scripts), written a second time for the
          module re of Python; fn:matches, fn:replace and fn:tokenize must
          give what re gives. Every character class is written for re as
          the set of its characters among those of the subjects, so only
          the matching is compared, not Python's own character classes.
          A pattern may reach the limit of 10,000,000 backtracking steps
          (counted, a finding only if it is not rare).
          Every tenth pattern is damaged at random: it may be an error,
          but nothing worse.
  expr    random expressions: those of tools/fuzz-xpath.py, the syntax of
          4.0 and calls of every function of the profile (names, parameters
          and types from source/LandrixXmlXPathSignatures*.inc), some with
          an argument of a wrong type. The values are not checked; a
          finding is a crash, an exception that is no XPath error, a
          syntax error (the generator writes valid syntax only), an
          expression that does not end and a memory leak.
  jnode   random maps and arrays with random paths into them (every axis
          for JNodes, node tests, selectors, predicates, union, intersect
          and except, functions such as innermost), evaluated a second time
          here on a plain tree, by the definitions of the axes in the draft
          (section 4.7.4); the JNodes must be the same ones in the same
          order. Some paths select what fn:update changes, with random
          actions: the whole result, or the code of the error, must be the
          one of the plain tree.

  python tools/fuzz-xpath40.py --exe build/fpc322-win64/LandrixXmlQt3.exe
      [--count 20000] [--seeds 1,2] [--only regex|expr|jnode] [--coverage]

Build the helper first (./tools/build.ps1 fpc322-win64 -Program
tests/LandrixXmlQt3.dpr -NoRun -Define LANDRIXXML_CHECK_SIGNATURES: a result
that does not match the declared type of its function is then an exception
too, but for functions, maps and arrays, which that check leaves out).
--count is the number of cases of each part and seed; they run in batches of
500, in parallel on all processors but two, the same for the
same seed (the functions of the current time aside). The findings go
to build/fuzz-xpath40/findings-PART-SEED.txt. --coverage lists the functions
of which no call that is the whole expression returned a value. Exit code 1 with a finding, 0 without.
"""

import argparse
import concurrent.futures
import importlib.util
import os
import random
import re
import subprocess
import sys
import unicodedata

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
WORK = os.path.join(ROOT, "build", "fuzz-xpath40")
sys.path.insert(0, os.path.join(ROOT, "tools"))
_spec = importlib.util.spec_from_file_location("fuzz_xpath", os.path.join(ROOT, "tools", "fuzz-xpath.py"))
base = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(base)

BATCH = 500
# the share of patterns that may reach the step limit of the regex unit
MAX_LIMIT = 0.0001
# seconds for one batch; the case that runs then is the finding
TIMEOUT = 60
NAMESPACES = "".join("ns %s http://www.w3.org/2005/xpath-functions/%s\n" % (p, p) for p in ("map", "array", "math"))


# --- running the helper --------------------------------------------------------

def run_helper(exe, name, exprs, doc):
    """Per expression the result lines without their "R ", or ["crash CODE"]
    or ["timeout"]; and the exit codes other than 0 of runs that came to
    their end (7: a leak)."""
    job = os.path.join(WORK, name + "-job.txt")
    res = os.path.join(WORK, name + "-res.txt")
    with open(job, "w", encoding="utf-8", newline="\n") as f:
        for i, e in enumerate(exprs):
            f.write("case c%d\nsource %s\n%sprofile xpath40\nexpr %s\nrun\n" % (
                i, base.esc(doc), NAMESPACES, base.esc(e)))
    results = [None] * len(exprs)
    bad = []
    first = 0
    while first < len(exprs):
        if os.path.exists(res):
            os.remove(res)
        try:
            code = subprocess.run([exe, job, res, str(first)], stdout=subprocess.DEVNULL,
                                  stderr=subprocess.DEVNULL, timeout=TIMEOUT).returncode
        except subprocess.TimeoutExpired:
            code = None
        cur, buf = None, []
        if os.path.exists(res):
            with open(res, encoding="utf-8", errors="replace") as f:
                for line in f.read().split("\n"):
                    if line.startswith("case "):
                        cur, buf = int(line[6:]), []
                    elif line == "done" and cur is not None:
                        results[cur] = buf or ["exception no result"]
                        cur = None
                    elif cur is not None and line.startswith("R "):
                        buf.append(line[2:])
                    elif cur is not None and line.startswith("setup error"):
                        buf.append("exception " + line)
        nxt = first
        while nxt < len(exprs) and results[nxt] is not None:
            nxt += 1
        if nxt >= len(exprs):
            if code != 0:
                bad.append(code)
            break
        results[nxt] = ["timeout"] if code is None else ["crash %d" % code]
        first = nxt + 1
    return results, bad


# --- regular expressions -------------------------------------------------------

ALPHABET = "abcdxABX019_- .,\n\u00e4\u00c4\u0416\u0436\u20ac\U0001F600"
PLAIN = "abcdxABX019_ ,\u00e4\u00c4\u0416\u20ac\U0001F600"
SCRIPTS = {"Latin": "abcdxABX\u00e4\u00c4", "Cyrillic": "\u0416\u0436"}


def category(ch):
    return unicodedata.category(ch)


CLASSES = {
    "d": set(c for c in ALPHABET if category(c) == "Nd"),
    "s": set(" \n"),
    "w": set(c for c in ALPHABET if category(c)[0] not in "PZC"),
}


def variants(chars):
    """The characters and their case variants."""
    return set(v for c in chars for v in (c, c.lower(), c.upper()))


def py_set(chars):
    if not chars:
        return "(?!)"
    return "[" + "".join("\\U%08x" % ord(c) for c in sorted(chars)) + "]"


def xp_char(c):
    if c == "\n":
        return "\\n"
    return "\\" + c if c in "\\|.?*+(){}[]^$-" else c


class RegexGen:
    """A random pattern: node() gives (XPath text, Python text, whether it
    can match the empty string)."""

    def __init__(self, rnd):
        self.r = rnd
        self.flags = "".join(f for f, p in (("i", 0.25), ("m", 0.2), ("s", 0.2), ("x", 0.1), ("c", 0.1))
                             if rnd.random() < p)
        self.groups = 0
        self.closed = []    # the groups a back-reference may name
        self.names = {}
        self.in_look = 0

    def chars(self, chars):
        return variants(chars) if "i" in self.flags else set(chars)

    def single(self):
        """One character: (XPath text, Python text)."""
        r = self.r
        c = r.random()
        if c < 0.55:
            ch = r.choice(PLAIN)
            if "x" in self.flags and ch == " ":
                ch = "a"
            return xp_char(ch), py_set(self.chars(ch))
        if c < 0.63:
            return ".", "[\\s\\S]" if "s" in self.flags else "[^\\n]"
        if c < 0.75:
            k = r.choice("dsw")
            if r.random() < 0.3:
                return "\\" + k.upper(), py_set(set(ALPHABET) - CLASSES[k])
            return "\\" + k, py_set(CLASSES[k])
        if c < 0.82:
            neg = r.random() < 0.3
            if r.random() < 0.6:
                p = r.choice(["L", "Lu", "Ll", "N", "Nd", "P", "S", "Z"])
                inside, text = set(x for x in ALPHABET if category(x).startswith(p)), p
            else:
                s = r.choice(sorted(SCRIPTS))
                inside, text = set(SCRIPTS[s]), "Script=" + s
            return "\\%s{%s}" % ("P" if neg else "p", text), py_set(set(ALPHABET) - inside if neg else inside)
        text, chars = self.klass()
        return text, py_set(chars)

    def klass(self, depth=0):
        """A character class expression and its characters."""
        r = self.r
        neg = r.random() < 0.25
        text, chars = "", set()
        for _ in range(r.randint(1, 3)):
            k = r.random()
            if k < 0.55:
                ch = r.choice(PLAIN)
                text += xp_char(ch)
                chars |= self.chars(ch)
            elif k < 0.85:
                a, b = r.choice([("a", "c"), ("A", "B"), ("0", "8"), ("b", "x")])
                text += a + "-" + b
                chars |= self.chars(x for x in ALPHABET if a <= x <= b)
            else:
                e = r.choice("dsw")
                text += "\\" + e
                chars |= CLASSES[e]
        if neg:
            chars = set(ALPHABET) - chars
        if depth == 0 and r.random() < 0.15:
            t, sub = self.klass(1)
            text += "-" + t
            chars = chars - sub
        return "[" + ("^" if neg else "") + text + "]", chars & set(ALPHABET)

    def space(self):
        out = ""
        if "x" in self.flags and self.r.random() < 0.3:
            out += self.r.choice([" ", "\n ", "\t"])
        if "c" in self.flags and self.r.random() < 0.3:
            out += self.r.choice(["#note#", "#(#", "##"])
        return out

    def quantified(self, xp, py, empty):
        r = self.r
        q, low, many = r.choice([("?", 0, False), ("*", 0, True), ("+", 1, True), ("{2}", 2, True),
                                 ("{1,2}", 1, True), ("{0,2}", 0, True), ("{1,}", 1, True)])
        if empty and many:
            # empty iterations of a loop are not compared
            q, low = "?", 0
        if r.random() < 0.3 and q != "{2}":
            q += "?"
        return xp + q, "(?:" + py + ")" + q, empty or low == 0

    def assertion(self, depth):
        r = self.r
        k = r.randrange(7)
        if k == 0:
            if "m" in self.flags:
                return "^", "(?:(?<![\\s\\S])|(?<=\\n)(?=[\\s\\S]))"
            return "^", "(?<![\\s\\S])"
        if k == 1:
            if "m" in self.flags:
                # not after an LF at the end
                return "$", "(?:(?=\\n)|(?<!\\n)(?![\\s\\S]))"
            return "$", "(?![\\s\\S])"
        w = py_set(CLASSES["w"])
        if k == 2:
            return "\\b", "(?:(?<=%s)(?!%s)|(?<!%s)(?=%s))" % (w, w, w, w)
        if k == 3:
            return "\\B", "(?:(?<=%s)(?=%s)|(?<!%s)(?!%s))" % (w, w, w, w)
        neg = r.random() < 0.4
        if k < 6:
            self.in_look += 1
            xp, py, _ = self.alternatives(depth - 1)
            self.in_look -= 1
            start = r.choice(["(?!", "(*negative_lookahead:"] if neg else ["(?=", "(*positive_lookahead:"])
            return start + xp + ")", ("(?!" if neg else "(?=") + py + ")"
        parts = [[self.single() for _ in range(r.randint(1, 2))] for _ in range(r.randint(1, 2))]
        xp = "|".join("".join(s[0] for s in p) for p in parts)
        # one lookbehind per alternative
        looks = ["(?<=" + "".join(s[1].replace("(?!)", "[^\\s\\S]") for s in p) + ")" for p in parts]
        py = "(?:" + "|".join(looks) + ")"
        start = r.choice(["(?<!", "(*negative_lookbehind:"] if neg else ["(?<=", "(*positive_lookbehind:"])
        return start + xp + ")", "(?!" + py + ")" if neg else py

    def item(self, depth):
        r = self.r
        c = r.random()
        if c < 0.14:
            xp, py = self.assertion(depth)
            return xp, py, True
        if c < 0.20 and self.closed:
            g = r.choice(self.closed)
            if g in self.names and r.random() < 0.7:
                xp = "\\k<%s>" % self.names[g]
            else:
                xp = "\\%d" % g
            ref = "(?i:\\%d)" % g if "i" in self.flags else "\\%d" % g
            # a group without a match is the empty string
            return xp, "(?(%d)%s|)" % (g, ref), True
        if c < 0.5 and depth > 0:
            kind = r.random()
            if kind < 0.35 or self.groups >= 4:
                xp, py, empty = self.alternatives(depth - 1)
                xp, py = "(?:" + xp + ")", "(?:" + py + ")"
            else:
                self.groups += 1
                g = self.groups
                start = "("
                if kind > 0.8:
                    self.names[g] = "n%d" % g
                    start = "(?<n%d>" % g
                xp, py, empty = self.alternatives(depth - 1)
                xp, py = start + xp + ")", "(" + py + ")"
                if self.in_look == 0:
                    self.closed.append(g)
            if r.random() < 0.4:
                return self.quantified(xp, py, empty)
            return xp, py, empty
        xp, py = self.single()
        if r.random() < 0.35:
            return self.quantified(xp, py, False)
        return xp, py, False

    def sequence(self, depth):
        xp, py, empty = "", "", True
        for _ in range(self.r.choice([1, 1, 2, 2, 3, 4])):
            x, p, e = self.item(depth)
            xp += self.space() + x
            py += p
            empty = empty and e
        return xp, py, empty

    def alternatives(self, depth):
        parts = [self.sequence(depth) for _ in range(self.r.choice([1, 1, 1, 2, 3]))]
        return ("|".join(p[0] for p in parts), "|".join(p[1] for p in parts), any(p[2] for p in parts))


def quote(s):
    return "'" + s.replace("'", "''") + "'"


def damaged(rnd, text):
    for _ in range(rnd.randint(1, 3)):
        i = rnd.randrange(len(text) + 1)
        if rnd.random() < 0.5:
            text = text[:i] + text[i + 1:]
        else:
            text = text[:i] + rnd.choice("()[]{}?*+|^$\\-#<>:=!,12kbpP.") + text[i:]
    return text


def regex_case(rnd):
    """(expression, the lines it must give or None for a damaged pattern)."""
    g = RegexGen(rnd)
    xp, py, _ = g.alternatives(rnd.choice([1, 2, 2, 3]))
    subject = "".join(rnd.choice(rnd.choice([ALPHABET, "ab", "aAbx1 "])) for _ in range(rnd.randint(0, 12)))
    groups = min(g.groups, 4)
    replacement = "<$0" + "".join(";$%d" % i for i in range(1, groups + 1)) + ">"
    hurt = rnd.random() < 0.1
    if hurt:
        whole, xp = xp, damaged(rnd, xp)
        hurt = xp != whole
    if hurt:
        replacement = "<$0>"
    expr = "let $s := %s, $p := %s, $f := '%s' return (matches($s, $p, $f), replace($s, $p, '%s', $f), " \
           "tokenize($s, $p, $f))" % (quote(subject), quote(xp), g.flags, replacement)
    if hurt:
        return expr, None
    program = re.compile(py)
    # after an empty match the search goes on at the next character
    found, pos = [], 0
    while pos <= len(subject):
        m = program.search(subject, pos)
        if not m:
            break
        found.append(m)
        pos = m.end() + (m.end() == m.start())
    out, tokens, last = "", [], 0
    for m in found:
        part = subject[last:m.start()]
        tokens.append(part)
        out += part + "<" + ";".join(m.group(i) or "" for i in range(groups + 1)) + ">"
        last = m.end()
    out += subject[last:]
    tokens.append(subject[last:])
    want = ["xs:boolean " + ("true" if found else "false"), "xs:string " + out]
    # an empty separator at the start or the end makes no empty token
    if found and found[0].end() == 0:
        del tokens[0]
    if found and found[-1].start() == len(subject):
        del tokens[-1]
    if subject:
        want += ["xs:string " + t for t in tokens]
    return expr, want


# --- expressions ---------------------------------------------------------------

def read_table(name, table, row):
    with open(os.path.join(ROOT, "source", name), encoding="utf-8") as f:
        text = f.read()
    start = text.index("  " + table + ": array[")
    return re.findall(row, re.sub(r"\s+", " ", text[start:text.index("\n  );", start)]))


def joined(text):
    """A Delphi string constant, perhaps in parts."""
    return "".join(p.replace("''", "'") for p in re.findall(r"'((?:[^']|'')*)'", text))


def load_functions():
    """(name, required, [(parameter, type)], variadic, result type) of every
    function of the profile."""
    string = r"('(?:[^']|'')*'(?:\s*\+\s*'(?:[^']|'')*')*)"
    forms = read_table("LandrixXmlXPathSignatures.inc", "Signatures",
                       r"\(Id: (\w+); Profiles: \[([^\]]*)\]; Arity: (\d+); Variadic: \w+; FirstParam: (\d+);\s*"
                       r"ResultType: " + string)
    params = read_table("LandrixXmlXPathSignatures.inc", "SignatureParams",
                        r"\(Name: '([^']*)'; SequenceType:\s*" + string)
    rows = read_table("LandrixXmlXPathSignatures40.inc", "Signatures40",
                      r"\{ ([\w:-]+) \}\s*\(Required: (\d+); Count: (\d+); FirstParam: (\d+); Variadic: (\w+); "
                      r"ResultType: " + string)
    params40 = read_table("LandrixXmlXPathSignatures40.inc", "Signature40Params",
                          r"\(Name: '([^']*)'; Default:\s*" + string + r"; Focus: \w+;\s*SequenceType:\s*" + string)
    # the longest form of every identifier, in the order of the rows
    longest, order = {}, []
    for ident, profiles, arity, first, result in forms:
        if "xppXPath40" not in profiles:
            continue
        if ident not in longest:
            order.append(ident)
        longest[ident] = (int(arity), int(first), joined(result))
    if len(order) != len(rows):
        sys.exit("signature tables: %d functions, %d rows of 4.0" % (len(order), len(rows)))
    functions = []
    for ident, (name, required, count, first, variadic, result) in zip(order, rows):
        arity, first31, result31 = longest[ident]
        args = []
        for k in range(int(count)):
            pname, _, ptype = params40[int(first) + k]
            ptype = joined(ptype)
            if not ptype:
                ptype = joined(params[first31 + k][1]) if k < arity else "item()*"
            args.append((pname, ptype))
        functions.append((name, int(required), args, variadic == "True", joined(result) or result31))
    return functions


FUNCTIONS = load_functions()
# arguments for functions that hardly accept others: the whole list
ARGUMENTS = {
    "fn:QName": ["'urn:p', 'p:x'", "(), 'x'", "'urn:p', 'x y'"],
    "fn:namespace-uri-for-prefix": ["'p', /r", "(), /r", "'xml', //a[1]"],
    "fn:op": ["'+'", "','", "'otherwise'", "'is'", "'to'", "'x'"],
    "fn:partial-apply": ["concat#3, { 2: 'x' }", "op('+'), { 1: 5, 2: 6 }", "count#1, {}"],
    "fn:sort-by": ["(3, 1, 2), { 'order': 'descending' }", "//a, { 'key': string#1 }",
                   "('b', 'A', 1), ({ 'key': fn { . instance of xs:integer } }, { 'key': string#1 })"],
    "array:sort-by": ["[3, 1, (2, 1)], { 'order': 'descending' }", "[(), 'a'], { 'key': count#1 }"],
    "fn:update": [
        "/, fn { //%s }, { %s }" % (n, a)
        for n in ("a", "b[1]", "@*", "text()", "(a | b)", "node()")
        for a in ("'delete': ()", "'replace': element #x { 1 }", "'replace-value': fn { count(.//node()) }",
                  "'rename': #p:x", "'rename': #Q{urn:u}p:x", "'insert-before': (//b)[1]",
                  "'insert-after': fn { . }, 'delete': ()", "'replace': fn { ., . }",
                  "'insert-after': attribute { 'z' || count(*) } {}, 'replace-value': 'v'")],
    "fn:zero-or-one": ["()", "//b", "(1, 2)"],
    "xs:date": ["'2024-02-29'", "'-0001-12-31Z'", "'2023-02-29'", "xs:dateTime('2024-02-29T12:00:00Z')"],
    "xs:gYear": ["'2024'", "'-0044Z'", "xs:dateTime('2024-02-29T12:00:00Z')"],
    "xs:gYearMonth": ["'2024-02'", "'2024-13'", "xs:dateTime('2024-02-29T12:00:00Z')"],
    "xs:yearMonthDuration": ["'P1Y2M'", "'-P14M'", "'P1D'", "xs:duration('P1M1D')"],
    "xs:QName": ["'xs:integer'", "'a'", "'zz:a'", "#a"],
    "xs:language": ["'en-GB'", "'e n'"],
    "xs:unsignedShort": ["65535", "65536", "'7'"],
    "xs:IDREFS": ["'a b'", "''", "'a 1'"],
}
# they run until a callback says stop, for ever if it never does (the draft
# allows that): called with one that does
LOOPS = ("fn:while-do", "fn:do-until", "fn:generate", "fn:transitive-closure")


def split_top(text):
    """The parts of a list at the commas outside parentheses."""
    parts, depth, cur = [], 0, ""
    for ch in text:
        if ch == "(":
            depth += 1
        elif ch == ")":
            depth -= 1
        if ch == "," and depth == 0:
            parts.append(cur.strip())
            cur = ""
        else:
            cur += ch
    return parts + [cur.strip()] if cur.strip() else parts


def function_type(text):
    """(number of parameters, result type) of "function(...) as T", else None."""
    if not text.startswith("function("):
        return None
    depth = 0
    for i in range(8, len(text)):
        depth += {"(": 1, ")": -1}.get(text[i], 0)
        if depth == 0:
            inner, rest = text[9:i], text[i + 1:].strip()
            if inner == "*":
                return None
            return len(split_top(inner)), rest[3:] if rest.startswith("as ") else "item()*"
    return None


def kind_of_type(text):
    t = text.rstrip("?*+")
    if t == "xs:string" and not text.endswith(("*", "+")):
        return "str"
    if t == "xs:boolean":
        return "bool"
    if t in ("xs:integer", "xs:nonNegativeInteger"):
        return "int"
    if t in ("xs:double", "xs:decimal", "xs:numeric", "xs:float"):
        return "num"
    if t.startswith("map(") or t.startswith("fn:") and t.endswith("-record"):
        return "map"
    if t.startswith("array("):
        return "array"
    if t in ("node()", "element()", "document-node()", "text()"):
        return "nodes"
    return "seq"


ATOMS = {
    "xs:anyURI": ["xs:anyURI('http://example.org/a?b=c#d')", "xs:anyURI('')"],
    "xs:QName": ["#a", "#fn:count", "xs:QName('xs:integer')", "node-name(/r/*[5])"],
    "xs:date": ["#2024-02-29", "xs:date('-0044-03-15')", "xs:date('9999-12-31+14:00')"],
    "xs:time": ["xs:time('23:59:59.999')", "xs:time('00:00:00-14:00')"],
    "xs:dateTime": ["xs:dateTime('2024-02-29T12:00:00Z')", "xs:dateTime('0001-01-01T00:00:00')"],
    "xs:duration": ["xs:duration('P1Y2M3DT4H5M6.7S')", "xs:dayTimeDuration('-PT36H')", "xs:duration('P0M')"],
    "xs:dayTimeDuration": ["xs:dayTimeDuration('PT5H')", "xs:dayTimeDuration('-P1DT0.001S')"],
    "xs:yearMonthDuration": ["xs:yearMonthDuration('P13M')", "xs:yearMonthDuration('-P1Y')"],
    "xs:hexBinary": ["xs:hexBinary('00ff10')", "xs:hexBinary('')"],
    "xs:base64Binary": ["xs:base64Binary('SGVsbG8=')", "xs:base64Binary('')"],
}
ATOMS["xs:date"][0] = "xs:date('2024-02-29')"

STRINGS = ["'[a-c]+'", "'(\\w)(\\d)?'", "'(?<x>a)|\\k<x>'", "'yyyy'", "'[Y0001]-[M01]-[D01]'", "'#,##0.00'",
           "'NFC'", "'http://www.w3.org/2005/xpath-functions/collation/html-ascii-case-insensitive'",
           "'http://example.org/p/q;x=1?a=b&amp;c=%20#f'", "'<a b=\"1\"><!--c-->t</a>'",
           "'{\"a\":[1,null,\"\\u0041\"]}'",
           "'en'", "'i'", "'%C3%A4%zz'", "'UTF-8'", "'SHA-256'", "'i;o'", "'Ww'", "'1.5e3'", "'P1D'", "'a\tb\n'",
           "'true'", "'h,\"a \"\"b\"\"\",\n1;2,\n\n#c\n\"x\ny\",3'"]

TYPES = ["xs:integer", "xs:string?", "item()*", "(xs:integer | xs:string)*", "enum('a', 'abc')", "map(*)", "array(*)",
         "record(a, b)", "record(a as xs:integer, 'k' as item()*)", "record(*)", "map(xs:string, item()*)",
         "array(xs:integer*)",
         "function(*)", "fn(item()) as item()*", "node()*", "element(a | b)", "xs:numeric+", "empty-sequence()",
         "fn:dateTime-record", "xs:double", "xs:date", "attribute(n)?"]

OPTIONS = ["{}", "{ 'method': 'json', 'indent': true() }", "{ 'method': 'adaptive' }", "{ 'canonical': true() }",
           "{ 'duplicates': 'use-last' }", "{ 'liberal': true(), 'escape': true() }", "{ 'number-format': 'double' }",
           "{ 'debug': true() }", "{ 'collation': 'x' }", "{ 'whitespace': 'normalize' }", "{ 'a': 1 }",
           "{ 'header': true(), 'trim-whitespace': true() }", "{ 'separator': ';', 'select-columns': (2, 0, 1) }",
           "{ 'comment-marker': '#', 'trim-rows': true(), 'header': ('a', '', 'b') }",
           "{ 'method': 'csv', 'csv-header': true() }",
           "{ 'name-format': 'lexical', 'escape-names': true(), 'attribute-marker': '' }",
           "{ 'plan': { 'a': { 'layout': 'list', 'child': 'b' }, '*': { 'layout': 'mixed' } } }",
           "{ 'plan': { 'a': { 'layout': 'xml' }, '@b': { 'type': 'string' } }, 'liberal': true() }"]


class Gen40(base.Gen):
    """The expressions of the 3.1 fuzzer with the syntax and the functions
    of 4.0 at every level; the kinds map and array besides."""

    def gen(self, kind, depth):
        if kind in ("map", "array"):
            if depth <= 0:
                return self.leaf40(kind)
            if self.r.random() < 0.4:
                return self.call(kind, depth - 1)
            return getattr(self, "n_" + kind)(depth - 1)
        if depth > 0 and self.r.random() < 0.6:
            if self.r.random() < 0.5:
                return self.call(kind, depth - 1)
            return self.syntax(kind, depth - 1)
        return super().gen(kind, depth)

    def leaf(self, kind):
        # "/" on its own takes the word after it as a step
        e = super().leaf(kind)
        return "(/)" if e == "/" else e

    def leaf40(self, kind):
        if kind == "map":
            return self.pick(["{}", "{ 'a': 1 }", "{ 'a': 1, 'b': (2, 'x') }", "{ 1: 'a', 1.5: () }",
                              "map { 'a': { 'b': [1, 2] } }", "map:entry('k', //a)"])
        return self.pick(["[]", "[1, 2, 3]", "[(), 'a', (1, 2)]", "array { //a }", "[[1], ['b']]"])

    def n_map(self, d):
        c = self.r.randrange(6)
        if c == 0:
            return "{ 'a': %s, %s: %s }" % (self.gen("seq", d), self.pick(["'b'", "2", "xs:date('2024-01-01')"]),
                                          self.gen(self.pick(["str", "map", "array"]), d))
        if c == 1:
            return "map:merge((%s, %s))" % (self.gen("map", d), self.gen("map", d))
        if c == 2:
            return "(%s but with { 'a': %s })" % (self.gen("map", d), self.gen("seq", d))
        if c == 3:
            k, v = self.bind("str"), self.bind("seq")
            body = self.gen("seq", d)
            self.unbind()
            self.unbind()
            return "map:merge(for key $%s value $%s in %s return { $%s: (%s) })" % (k, v, self.gen("map", d), k, body)
        if c == 4:
            return "((if (%s) { %s }) otherwise %s)" % (self.gen("bool", d), self.gen("map", d), self.leaf40("map"))
        return self.leaf40("map")

    def n_array(self, d):
        c = self.r.randrange(5)
        if c == 0:
            return "[%s, %s]" % (self.gen("seq", d), self.gen(self.pick(["str", "map", "array"]), d))
        if c == 1:
            return "array { %s }" % self.gen("seq", d)
        if c == 2:
            name = self.bind("seq")
            body = self.gen("seq", d)
            self.unbind()
            return "array:join(for member $%s in %s return [%s])" % (name, self.gen("array", d), body)
        if c == 3:
            return "(%s otherwise %s)" % (self.gen("array", d), self.leaf40("array"))
        return self.leaf40("array")

    def syntax(self, kind, d):
        """An expression of the wanted kind (as a rule) in the syntax of 4.0."""
        c = self.r.randrange(18)
        a = self.gen(kind, d)
        if c == 0:
            return "(%s otherwise %s)" % (a, self.gen(kind, d))
        if c == 1:
            return "((if (%s) { %s }), if (%s) then %s else %s)[1]" % (
                self.gen("bool", d), a, self.gen("bool", d), self.gen(kind, d), self.leaf(kind))
        if c == 2:
            return "(%s -> (., .)[1])" % a
        if c == 3:
            return "(%s =!> %s())" % (a, self.pick(["string", "count", "data", "exists", "identity"]))
        if c == 4:
            t = self.pick(["item()*", "(xs:integer | xs:string | node() | item())*"])
            name = self.bind(kind)
            body = self.gen(kind, d)
            self.unbind()
            return "(let $%s as %s := %s return %s)" % (name, t, a, body)
        if c == 5:
            one, two = self.bind("seq"), self.bind("seq")
            body = self.gen(kind, d)
            self.unbind()
            self.unbind()
            form = self.pick(["$(%s) := %s", "$[%s] := %s", "${%s} := %s"])
            names = "$%s, $%s" % (one, two)
            source = self.gen("seq" if form[1] == "(" else "array" if form[1] == "[" else "map", d)
            return "(let %s return %s)" % (form % (names, source), body)
        if c == 6:
            name, pos = self.bind("seq"), self.bind("int")
            body = self.gen(kind, d)
            self.unbind()
            self.unbind()
            return "(for $%s at $%s in %s return %s)" % (name, pos, self.gen("seq", d), body)
        if c == 7:
            name = self.bind("seq")
            body = self.gen(kind, d)
            self.unbind()
            return "(for member $%s in %s return %s)" % (name, self.gen("array", d), body)
        if c == 8:
            return "(%s, %s)[%s]" % (a, self.gen(kind, d), self.pick(["1", "last()", "(1, 2)", "true()"]))
        if c == 9:
            return "array:filter(%s, fn { . instance of %s })" % (self.gen("array", d), self.pick(TYPES))
        if c == 10:
            return "(%s)?%s" % (self.gen("map", d), self.pick(["a", "b", "*", "('a', 1)", "'a'", "1"]))
        if c == 11:
            return "(%s => fn($x) { ($x, %s)[1] }())" % (a, self.leaf(kind))
        if c == 12:
            return "fn{ %s }(%s)" % (self.pick([".", "(., 1)", "string(.)", "count(.)"]), a)
        if kind == "str":
            return "`x{ %s }-{{ }}{ }`" % self.gen(self.pick(["str", "seq", "num"]), d)
        if kind == "bool":
            return self.pick([
                "(%s instance of %s)" % (self.gen(self.pick(["seq", "map", "array"]), d), self.pick(TYPES)),
                "(%s castable as %s)" % (a, self.pick(["xs:integer", "(xs:integer | xs:date)", "enum('a', 'true')"])),
                "(%s %s %s)" % (self.gen("nodes", d), self.pick(["precedes", "follows", "is", "is-not",
                                                                "precedes-or-is", "follows-or-is"]),
                                self.gen("nodes", d))])
        if kind in ("num", "int"):
            return self.pick(["(%s \u00d7 0x1F)" % a, "(%s + 1_000)" % a, "(%s \u00f7 0b101)" % a,
                              "abs(value := %s)" % a])
        if kind == "nodes" and self.r.random() < 0.5:
            content = self.gen(self.pick(["nodes", "seq", "str", "array"]), d)
            return self.pick([
                "element #x { %s }", "element { 'y' } { (%s)[. instance of attribute()], . }", "document { %s }",
                "text { %s }", "comment { %s }", "processing-instruction #t { %s }", "attribute #Q{urn:p}p:z { %s }",
                "namespace #q { string((%s)[1]) }", "element { string((%s)[1]) } {}",
                "element #Q{urn:a}x { attribute #n { 1 }, %s }"]) % content
        if kind == "nodes":
            return "(%s)/%s" % (a, self.pick(["(a | b)", "following-sibling-or-self::*", "preceding-or-self::node()",
                                             "child::(a|text())", "@(n|s)"]))
        return self.pick(["(%s treat as %s)" % (a, self.pick(TYPES)), "(%s coerce as %s)" % (a, self.pick(TYPES)),
                          "(%s cast as %s)" % (a, self.pick(["xs:string?", "(xs:integer | xs:string)?",
                                                             "enum('a', 'b')", "array(xs:string)"]))])

    def callback(self, arity, result, d):
        """An inline function of that many parameters."""
        names = [self.bind(self.pick(["seq", "seq", "str", "int"])) for _ in range(arity)]
        if names and self.r.random() < 0.4:
            body = "$" + names[0]
            if result.startswith("xs:boolean"):
                body = "deep-equal($%s, %s)" % (names[0], self.leaf("seq"))
        else:
            body = self.value(result, d - 1)
        for _ in names:
            self.unbind()
        return "fn(%s) { %s }" % (", ".join("$" + n for n in names), body)

    def value(self, text, d):
        """An expression of the sequence type of a parameter."""
        t = text
        if t.endswith("?") and self.r.random() < 0.12:
            return "()"
        if t[-1:] in "?*+" and not t.startswith("function("):
            t = t[:-1]
        if t.startswith("(") and t.endswith(")"):
            inner = t[1:-1]
            if not inner.startswith("function("):
                inner = self.pick(inner.split(" | "))
            return self.value(inner, d)
        f = function_type(t)
        if f:
            if self.r.random() < 0.15:
                return self.pick(["op('+')", "string#1", "count#1", "concat#2", "deep-equal#2", "identity#1",
                                  "op('=')"])
            return self.callback(f[0], f[1], d)
        if t.startswith("function("):
            return self.pick(["count#1", "fn($a, $b) { $a }", "fn { . }", "map:get#2", "{ 'a': 1 }", "concat#3",
                              "substring(?, 2)"])
        if t in ATOMS:
            return self.pick(ATOMS[t])
        if t in ("xs:string", "xs:anyURI") and self.r.random() < 0.5:
            return self.pick(STRINGS)
        if t == "xs:anyAtomicType" and self.r.random() < 0.4:
            return self.pick(ATOMS[self.pick(sorted(ATOMS))])
        kind = kind_of_type(text)
        if text.startswith("map(") and self.r.random() < 0.5:
            return self.pick(OPTIONS)
        if t in ("node()", "element()", "document-node()") and not text.endswith(("*", "+")):
            return "(%s)[1]" % self.gen("nodes", d)
        if kind == "seq" and t in ("xs:anyAtomicType", "item()") and not text.endswith(("*", "+")):
            return self.gen(self.pick(["str", "num", "int", "bool"]), d)
        if kind == "bool" and d <= 0:
            return self.pick(["true()", "false()"])
        return self.gen(kind, max(d, 0))

    def call(self, kind, d):
        """A call of a function whose result has the wanted kind."""
        choice = [f for f in FUNCTIONS if kind_of_type(f[4]) == kind]
        return self.call_of(self.pick(choice), d)

    def call_of(self, function, d):
        name, required, params, variadic, _ = function
        r = self.r
        if name in ARGUMENTS and r.random() < 0.7:
            return "%s(%s)" % (name, r.choice(ARGUMENTS[name]))
        count = r.randint(required, len(params))
        if name == "fn:generate":
            return "fn:generate(%s, fn($x, $n) { if ($n lt 5) { %s } })" % (
                self.gen("seq", d), self.pick(["$x", "($x, 1)", self.gen("seq", d)]))
        if name == "fn:transitive-closure":
            # new nodes at every step would never end
            return "fn:transitive-closure((%s)[1], fn($x) { $x/%s })" % (
                self.gen("nodes", d), self.pick(["*", "..", "(node() | @*)", "following::*", "root()", "."]))
        if name in LOOPS:
            stop = "fn($x, $n) { $n %s 3 }" % ("lt" if name == "fn:while-do" else "ge")
            step = self.callback(2, "item()*", d)
            both = [stop, step] if name == "fn:while-do" else [step, stop]
            return "%s(%s, %s)" % (name, self.gen("seq", d), ", ".join(both))
        args = []
        for _, t in params[:count]:
            if r.random() < 0.05:
                args.append(self.gen(self.pick(["seq", "map", "array", "str", "nodes", "num"]), d))
            else:
                args.append(self.value(t, d))
        if variadic:
            args += [self.gen("str", d) for _ in range(r.randint(1, 2))]
        elif args and r.random() < 0.15:
            # the last ones by their names
            k = r.randrange(len(args))
            for i in range(k, len(args)):
                args[i] = "%s := %s" % (params[i][0], args[i])
        elif args and r.random() < 0.1:
            return "(%s => %s(%s))" % ("(" + args[0] + ")", name, ", ".join(args[1:]))
        return "%s(%s)" % (name, ", ".join(args))


def expr_case(rnd):
    """(expression, the function if the whole expression is a call of it)."""
    g = Gen40(rnd)
    depth = rnd.choice([1, 2, 2, 3])
    if rnd.random() < 0.5:
        function = rnd.choice(FUNCTIONS)
        return g.call_of(function, depth - 1), function[0]
    return g.gen(rnd.choice(["num", "int", "str", "bool", "seq", "nodes", "map", "array"]), depth), None


# --- JNodes ----------------------------------------------------------------------

class JNode:
    """A node of the tree of a map or an array. A key is an int or a text,
    with "#" in front for an xs:QName. A value is a list of items:
    an int, or (key, value) pairs in a list for a map, or a tuple of values
    for an array."""

    def __init__(self, value, parent=None, key=None, edge=()):
        self.value, self.parent, self.key = value, parent, key
        # the place in document order; the item axis is before the children
        self.order = (parent.order if parent else ()) + edge
        self.kids = self.only = None

    def children(self):
        if self.kids is None:
            v = self.value
            if len(v) > 1:
                pairs = [(i + 1, [x]) for i, x in enumerate(v)]
            elif not v or isinstance(v[0], int):
                pairs = []
            elif isinstance(v[0], tuple):
                pairs = [(i + 1, x) for i, x in enumerate(v[0])]
            else:
                pairs = v[0]
            self.kids = [JNode(x, self, k, ((1, i),)) for i, (k, x) in enumerate(pairs)]
        return self.kids

    def items(self):
        if len(self.value) != 1:
            return self.children()
        if self.only is None:
            self.only = JNode(self.value, self, 1, ((0, 0),))
        return [self.only]

    def descendants(self):
        for c in self.children():
            yield c
            yield from c.descendants()

    def ancestors(self):
        n = self.parent
        while n:
            yield n
            n = n.parent

    def axis(self, name):
        """The nodes on the axis, the nearest first."""
        if name.endswith("-or-self"):
            return [self] + self.axis(name[:-8])
        if name == "self":
            return [self]
        if name == "child":
            return self.children()
        if name == "item":
            return self.items()
        if name == "descendant":
            return list(self.descendants())
        above = list(self.ancestors())
        if name == "parent":
            return above[:1]
        if name == "ancestor":
            return above
        if name.endswith("-sibling"):
            found = self.parent.children() if self.parent else []
            if self not in found:
                return []
        else:
            below = list(self.descendants())
            # below a node of the item axis, which is no descendant of the
            # root, the definitions differ: preceding has the siblings
            # there, following has not
            tops = above if name == "preceding" else (above or [self])[-1:]
            found = in_order(n for a in tops for n in a.descendants() if n not in below and n not in above)
        if name.startswith("following"):
            return [n for n in found if n.order > self.order]
        return [n for n in reversed(found) if n.order < self.order]

    def name(self):
        """The keys on the way from the root, "." before one of the item
        axis (NAMES gives the same)."""
        return "/".join(["" if n.key is None else ("." if n.order[-1][0] == 0 else "") + str(n.key)
                         for n in list(self.ancestors())[::-1] + [self]])


NAMES = ("string-join($n/ancestor-or-self::* ! (if (empty(jkey())) then '' else string-join((if (. intersect ../*) "
         "then () else '.', if (jkey() instance of xs:QName) then '#' else (), string(jkey())))), '/')")
JAXES = ["child", "child", "descendant", "parent", "ancestor", "self", "following-sibling", "preceding-sibling",
         "following", "preceding", "item", "descendant-or-self", "ancestor-or-self", "following-or-self",
         "preceding-or-self", "following-sibling-or-self", "preceding-sibling-or-self"]


def json_key(key):
    return quote(key) if isinstance(key, str) and key[0] != "#" else str(key)


def json_value(rnd, depth):
    """(text, value) of a sequence of integers, maps and arrays."""
    count = rnd.choice([0, 1, 1, 1, 1, 1, 2, 3])
    texts, items = [], []
    for _ in range(count):
        t, v = json_item(rnd, depth) if depth > 0 and rnd.random() < 0.7 else ("7", 7)
        texts.append(t)
        items.append(v)
    return (texts[0] if count == 1 else "(%s)" % ", ".join(texts)), items


def json_item(rnd, depth):
    """(text, value) of a map or an array."""
    if rnd.random() < 0.4:
        members = [json_value(rnd, depth - 1) for _ in range(rnd.randrange(4))]
        return "[%s]" % ", ".join(m[0] for m in members), tuple(m[1] for m in members)
    keys = rnd.sample(["a", "b", "c", "#a", "#b", 1, 2, 3], rnd.randrange(5))
    if rnd.random() < 0.05:
        # one that is no flat list of entries in the library
        keys = rnd.sample(["a", "b", "c"] + ["k%d" % i for i in range(40)] + list(range(1, 40)), 60)
        depth = 1
    entries = [(k, json_value(rnd, depth - 1)) for k in keys]
    text = "{ %s }" % ", ".join("%s: %s" % (json_key(k), v[0]) for k, v in entries)
    return text, [(k, v[1]) for k, v in entries]


def json_keys(rnd):
    keys = [rnd.choice(["a", "b", "c", "#a", 1, 2, 3, 4]) for _ in range(rnd.randint(1, 3))]
    return ", ".join(json_key(k) for k in keys), keys


def in_order(nodes):
    """In document order, without duplicates."""
    return sorted({id(n): n for n in nodes}.values(), key=lambda n: n.order)


def json_step(rnd, nodes):
    """(text, nodes) of a random step from the nodes."""
    if rnd.random() < 0.15:
        text, keys = json_keys(rnd)
        return "/(%s)" % text, in_order(c for n in nodes for c in n.children() if c.key in keys)
    slashes, axis, test = "/", rnd.choice(JAXES), rnd.choice(["*", "*", "node()", "jnode()", "name", "keys", "type"])
    if test == "name":
        name = rnd.choice("abc")
        # an NCName is a string, any other name an xs:QName
        text, wanted = rnd.choice([(name, name), ("Q{}" + name, "#" + name), ("*:" + name, "#" + name),
                                   ("jnode(%s)" % name, name)])
        passes = lambda n: n.key == wanted
    elif test == "keys":
        text, keys = json_keys(rnd)
        text, passes = "{ %s }" % text, lambda n: n.key in keys
    elif test == "type":
        text, passes = "jnode(*, xs:integer)", lambda n: len(n.value) == 1 and isinstance(n.value[0], int)
    else:
        text, passes = test, lambda n: True
    if rnd.random() < 0.2:
        slashes = "//"
        nodes = in_order(m for n in nodes for m in n.axis("descendant-or-self"))
    k = rnd.randint(1, 3)
    predicate, keep = rnd.choice([
        ("", lambda f: f), ("", lambda f: f), ("", lambda f: f), ("[%d]" % k, lambda f: f[k - 1:k]),
        ("[last()]", lambda f: f[-1:]), ("[position() <= %d]" % k, lambda f: f[:k]),
        ("[position() > %d]" % k, lambda f: f[k:]), ("[*]", lambda f: [n for n in f if n.children()]),
        ("[*][%d]" % k, lambda f: [n for n in f if n.children()][k - 1:k])])
    found = []
    for n in nodes:
        found += keep([m for m in n.axis(axis) if passes(m)])
    prefix = "" if axis == "child" and rnd.random() < 0.7 else axis + "::"
    if test == "keys" and not prefix:
        prefix = "child::"
    return slashes + prefix + text + predicate, in_order(found)


def json_path(rnd, root):
    text, nodes = "$j", [root]
    for _ in range(rnd.randint(1, 4)):
        step, nodes = json_step(rnd, nodes)
        text += step
    return text, nodes


class UpdateError(Exception):
    pass


def kind_of(value):
    """What the children of a JNode with this value are: "m" entries of a
    map, "a" members of an array, "s" items of a sequence."""
    if len(value) != 1 or isinstance(value[0], int):
        return "s"
    return "a" if isinstance(value[0], tuple) else "m"


def children_of(value):
    """[(kind, key, value)] of the children."""
    return [(kind_of(value), n.key, n.value) for n in JNode(value).children()]


# the operands of replace, insert-before and insert-after: the text and what
# is contributed for the new node with a key and a value; "f": a JNode
# without a parent, allowed everywhere
OPERANDS = [
    ("()", lambda k, v: []),
    ("{ 'x': 9, 'y': (7, 7) }", lambda k, v: [("m", "x", [9]), ("m", "y", [7, 7])]),
    ("fn { { 'n' || jkey(): 9 } }", lambda k, v: [("m", "n" + str(k).lstrip("#"), [9])]),
    ("fn { { jkey(): { 'v': jvalue() } } }", lambda k, v: [("m", k, [[("v", v)]])]),
    ("[9, (7, 7)]", lambda k, v: [("a", 0, [9]), ("a", 0, [7, 7])]),
    ("fn { [jvalue()] }", lambda k, v: [("a", 0, v)]),
    ("jtree((9, 7))/*", lambda k, v: [("s", 0, [9]), ("s", 0, [7])]),
    ("fn { . }", lambda k, v: [("f", k, v)]),
    ("fn { * }", lambda k, v: children_of(v)),
]
VALUES = [("9", lambda k, v: [9]), ("()", lambda k, v: []), ("{ 'x': 9 }", lambda k, v: [[("x", [9])]]),
          ("fn { count(*) }", lambda k, v: [len(children_of(v))]), ("fn { jvalue(), 9 }", lambda k, v: v + [9]),
          ("fn { [jvalue()] }", lambda k, v: [(v,)])]
KEYS = [("fn { 'r' || jkey() }", lambda k, v: "r" + str(k).lstrip("#")), ("'a'", lambda k, v: "a")]


def update_actions(rnd):
    """The texts and the functions of random actions, by name."""
    names = rnd.choice([["delete"], ["replace"], ["replace"], ["replace-value"], ["rename"],
                        ["replace-value", "rename"], []])
    names += [n for n in ("insert-before", "insert-after") if rnd.random() < (0.2 if names else 0.7)]
    names = names or ["delete"]
    rnd.shuffle(names)
    made = {}
    for n in names:
        made[n] = (("()", None) if n == "delete" else rnd.choice(
            VALUES if n == "replace-value" else KEYS if n == "rename" else OPERANDS))
    return made


def updated(node, selected, actions):
    """The value of the node after the update of the nodes below it."""
    if not any(n.order[:len(node.order)] == node.order and n is not node for n in selected):
        return node.value
    kind = kind_of(node.value)
    new = []

    def contribute(name, k, v):
        if name in actions:
            for of, key, value in actions[name][1](k, v):
                if of != "f" and of != kind and not (kind == "s" and of == "a"):
                    raise UpdateError()
                new.append((key, value))

    for c in node.children():
        k, v = c.key, updated(c, selected, actions)
        if any(c is n for n in selected):
            contribute("insert-before", k, v)
            if "replace" in actions:
                contribute("replace", k, v)
            elif "delete" not in actions:
                key = k
                if "rename" in actions:
                    if kind != "m":
                        raise UpdateError()
                    key = actions["rename"][1](k, v)
                new.append((key, actions["replace-value"][1](k, v) if "replace-value" in actions else v))
            contribute("insert-after", k, v)
        else:
            new.append((k, v))
    if kind == "m":
        if len({k for k, _ in new}) < len(new):
            raise UpdateError()
        return [new]
    if kind == "a":
        return [tuple(v for _, v in new)]
    return [x for _, v in new for x in v]


KINDS = (" || (if (jvalue($n) instance of xs:integer) then '=' || jvalue($n) else if (jvalue($n) instance of map(*)) "
         "then ' map' else if (jvalue($n) instance of array(*)) then ' array' else '')")


def update_case(rnd, source, root, path, nodes):
    """update() of the source: the whole tree of the result."""
    actions = update_actions(rnd)
    text = "fn($j) { %s }, { %s }" % (path, ", ".join("'%s': %s" % (n, a[0]) for n, a in actions.items()))
    text = rnd.choice(["update(%s, %s)", "update(jtree(%s), %s) ! jvalue()"]) % (source, text)
    text = "for $n in jtree(%s)/descendant-or-self::* return %s%s" % (text, NAMES, KINDS)
    if any(not n.order or any(edge[0] == 0 for edge in n.order) for n in nodes):
        return text, "FOUP0003"
    try:
        value = updated(root, nodes, actions)
    except UpdateError:
        return text, "FOUP0004"

    def lines(n):
        v = n.value
        end = "=%d" % v[0] if len(v) == 1 and isinstance(v[0], int) else (
            {"m": " map", "a": " array", "s": ""}[kind_of(v)])
        return ["xs:string " + n.name() + end] + [line for c in n.children() for line in lines(c)]
    return text, lines(JNode(value))


def jnode_case(rnd):
    """(expression, the lines it must give, or the code of the error)."""
    source, value = json_item(rnd, rnd.randint(1, 3))
    root = JNode([value])
    path, nodes = json_path(rnd, root)
    if rnd.random() < 0.4:
        return update_case(rnd, source, root, path, nodes)
    if rnd.random() < 0.3:
        other, more = json_path(rnd, root)
        op = rnd.choice(["union", "intersect", "except"])
        path = "(%s %s %s)" % (path, op, other)
        if op == "union":
            nodes = in_order(nodes + more)
        else:
            nodes = [n for n in nodes if (n in more) == (op == "intersect")]
    if rnd.random() < 0.3:
        function = rnd.choice(["innermost", "outermost", "distinct-ordered-nodes", "siblings", "root", "closure"])
        if function == "siblings":
            path = "distinct-ordered-nodes(%s ! siblings())" % path
            nodes = in_order(m for n in nodes for m in ([n] if n.order[-1:] in ((), ((0, 0),)) else n.parent.children()))
        elif function == "root":
            path = "distinct-ordered-nodes(%s ! root())" % path
            nodes = [root] if nodes else []
        elif function == "closure":
            path = "distinct-ordered-nodes(%s ! transitive-closure(., fn { siblings() | .. }))" % path
            found, todo = {}, nodes
            while todo:
                todo = [m for n in todo for m in ([n] if n.order[-1:] in ((), ((0, 0),)) else n.parent.children())
                        + n.axis("parent")]
                todo = [n for n in {id(n): n for n in todo}.values() if id(n) not in found]
                found.update((id(n), n) for n in todo)
            nodes = in_order(found.values())
        else:
            path = "%s(reverse(%s))" % (function, path)
            if function == "innermost":
                above = {id(a) for n in nodes for a in n.ancestors()}
                nodes = [n for n in nodes if id(n) not in above]
            elif function == "outermost":
                given = {id(n) for n in nodes}
                nodes = [n for n in nodes if not any(id(a) in given for a in n.ancestors())]
    return ("let $j := jtree(%s) for $n in %s return %s"
            % (source, path, NAMES)), ["xs:string " + n.name() for n in nodes]


# --- the run -------------------------------------------------------------------

def run_batch(exe, part, seed, number, count, doc):
    """(findings, results by kind, functions that returned a value) of one
    batch; the same cases for the same part, seed and number."""
    rnd = random.Random("%s-%d-%d" % (part, seed, number))
    findings, kinds, covered = [], {}, set()
    make = {"regex": regex_case, "expr": expr_case, "jnode": jnode_case}[part]
    cases = [make(rnd) for _ in range(count)]
    name = "%s-%d-%d" % (part, seed, number)
    results, bad = run_helper(exe, name, [c[0] for c in cases], doc)
    for code in bad:
        findings.append(("leak" if code == 7 else "exit code %s" % code, "a case of " + name + "-job.txt", "", ""))
    for (expr, extra), lines in zip(cases, results):
        head = lines[0].split(" ")
        kind = head[0] if head[0] != "count" else "value"
        if kind == "error":
            kind = "error " + head[1]
        kinds[kind] = kinds.get(kind, 0) + 1
        got = [base.unesc(l) for l in lines]
        if head[0] in ("crash", "timeout", "exception"):
            findings.append((head[0], expr, " | ".join(got), ""))
        elif part == "regex":
            if kind == "error FOER0000" and "backtracking steps" in got[0]:
                kinds["step limit"] = kinds.get("step limit", 0) + 1
            elif extra is not None and got[1:] != extra:
                findings.append(("value", expr, " | ".join(got), " | ".join(extra)))
        elif part == "jnode":
            if isinstance(extra, str):
                if kind != "error " + extra:
                    findings.append(("value", expr, " | ".join(got), "error " + extra))
            elif got != ["count %d" % len(extra)] + extra:
                findings.append(("value", expr, " | ".join(got), " | ".join(extra) or "nothing"))
        elif kind == "error XPST0003":
            findings.append(("syntax", expr, got[0], ""))
        elif kind == "value" and extra:
            covered.add(extra)
    if not bad:
        for end in ("-job.txt", "-res.txt"):
            if os.path.exists(os.path.join(WORK, name + end)):
                os.remove(os.path.join(WORK, name + end))
    return findings, kinds, covered


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--exe", default=os.path.join(ROOT, "build", "fpc322-win64", "LandrixXmlQt3.exe"))
    ap.add_argument("--count", type=int, default=20000)
    ap.add_argument("--seeds", default="1,2")
    ap.add_argument("--only", choices=["regex", "expr", "jnode"])
    ap.add_argument("--coverage", action="store_true")
    args = ap.parse_args()
    sys.stdout.reconfigure(encoding="utf-8", errors="backslashreplace")
    exe = os.path.abspath(args.exe)
    defines = os.path.splitext(exe)[0] + ".defines"
    if not os.path.isfile(defines) or "LANDRIXXML_CHECK_SIGNATURES" not in open(defines).read().split():
        sys.exit("%s was not built with -Define LANDRIXXML_CHECK_SIGNATURES" % exe)
    os.makedirs(WORK, exist_ok=True)
    doc = os.path.join(WORK, "doc.xml")
    with open(doc, "w", encoding="utf-8", newline="\n") as f:
        f.write(base.DOCUMENT)
    seeds = [int(s) for s in args.seeds.split(",")]
    parts = [args.only] if args.only else ["regex", "expr", "jnode"]
    total, covered = 0, set()
    with concurrent.futures.ProcessPoolExecutor(max_workers=max(1, (os.cpu_count() or 1) - 2)) as pool:
        jobs = [(p, s, [pool.submit(run_batch, exe, p, s, n, min(BATCH, args.count - n * BATCH), doc)
                        for n in range((args.count + BATCH - 1) // BATCH)]) for p in parts for s in seeds]
        for part, seed, batches in jobs:
            findings, kinds = [], {}
            for job in batches:
                found, by_kind, cov = job.result()
                findings += found
                covered |= cov
                for k, n in by_kind.items():
                    kinds[k] = kinds.get(k, 0) + n
            total += len(findings)
            # the limit of the backtracking matcher: allowed, but rare
            limit = kinds.get("step limit", 0)
            if limit > 1 + args.count * MAX_LIMIT:
                findings.append(("step limit %d times" % limit, "", "", ""))
                total += 1
            out = os.path.join(WORK, "findings-%s-%d.txt" % (part, seed))
            with open(out, "w", encoding="utf-8", newline="\n") as f:
                for kind, expr, got, want in findings:
                    f.write("%s: %s\n  got:  %s\n%s\n" % (kind, expr, got, "  want: %s\n" % want if want else ""))
            by = {}
            for f in findings:
                by[f[0]] = by.get(f[0], 0) + 1
            print("%s, seed %d: %d cases, %d with a value; findings: %s" % (
                part, seed, args.count, kinds.get("value", 0),
                ", ".join("%s %d" % x for x in sorted(by.items())) or "none"))
            if part == "regex":
                print("  more than 10,000,000 backtracking steps: %d" % limit)
            print("  errors: " + ", ".join("%s %d" % (k[6:], n) for k, n in sorted(kinds.items(), key=lambda x: -x[1])
                                           if k.startswith("error "))[:300])
    if args.coverage and "expr" in parts:
        missing = sorted(f[0] for f in FUNCTIONS if f[0] not in covered)
        print("%d of %d functions returned a value in a call of their own; not: %s" % (
            len(FUNCTIONS) - len(missing), len(FUNCTIONS), ", ".join(missing)))
    if total:
        print("FAILED: %d findings, see %s" % (total, WORK))
    return 1 if total else 0


if __name__ == "__main__":
    sys.exit(main())
