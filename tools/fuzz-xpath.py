#!/usr/bin/env python3
"""Differential XPath fuzzer: the evaluator against Saxon HE.

Generates random, valid XPath expressions from the constructs the Saxon
profile supports (numbers, strings, booleans, sequences, paths, the common
functions, casts, for/some/every/if, let, "!" and "||"), evaluates them on a
small fixed document with the QT3 helper (tests/LandrixXmlQt3.dpr, profile
saxon) and with Saxon HE (tools/XPathOracle.java, the Saxon classes of the
KoSIT validator jar, checked against tests/data/saxon-oracle.txt), and
compares the results: the items (type and string value; nodes by kind,
name and string value; maps and arrays by their normal form,
tools/xdmform.py, read and written again so that the order of map
entries does not count) or the error code.

  python tools/fuzz-xpath.py --exe build/fpc322-win64/LandrixXmlQt3.exe
      --java D:/Bin/jdk-21.0.6+7/bin/java.exe
      --jar .../validator-1.6.3-standalone.jar [--count 5000] [--seed N]
  python tools/fuzz-xpath.py ... --seeds 61,62   (each seed a process of its own)
  python tools/fuzz-xpath.py --self-test   (the comparison on made-up lines)
  python tools/fuzz-xpath.py --regress --exe ...   (the regression list, no Java)
  python tools/fuzz-xpath.py --regress-update --exe ... --java ... --jar ...

Build the helper first (./tools/build.ps1 fpc322-win64 -Program
tests/LandrixXmlQt3.dpr -NoRun -Define LANDRIXXML_CHECK_SIGNATURES: a
built-in call whose arguments or result do not match its declared
signature is then a crash). javac next to --java compiles the oracle
into build/fuzz-xpath/classes. Only the Saxon profile: the oracle runs
XPath 3.1. The generator never writes random-number-generator (its
numbers are implementation-dependent, so they would differ by design);
expression() checks that.

Each difference gets a class: crash (the helper died, gave no result or
raised another exception than an XPath error), value (both sides have a
value), ours-error and saxon-error (only one side raises an error: XPath
lets an implementation skip an error whose value it does not need, and
Saxon raises type errors from static types; a spurious error of the
evaluator would show as ours-error), code (both raise, other codes: which
error comes first), saxon-internal (Saxon failed with a Java exception:
the expression is not compared). tests/data/xpath/fuzz-known.txt lists
known differences: "CATEGORY REGEX", optionally a tab and a regex for the
results "OURS || SAXON", "=same items" (the same items in another order)
or "=types A B" (the same items, but some of type A here and B in Saxon
with the same value) or "=operand error" (for "(E instance of T)": an
error here where Saxon gives a boolean, and E alone raises the same error
here) or "=surrogate escapes" (the same items, but Saxon writes at least
one character above U+FFFF as an escaped surrogate pair) or "=json white
space" (the same strings once the white space between JSON tokens is
removed, white space inside JSON strings kept). Every difference goes
to build/fuzz-xpath/findings-SEED.txt (class or known category,
expression, both results); the files a run writes for the helper and the
oracle lie in build/fuzz-xpath/seed-SEED, so runs with other seeds can
run at the same time. --seeds runs several seeds in parallel processes
(the oracle compiled once before), the console output of each in
build/fuzz-xpath/run-SEED.log, and prints the summary of each; it fails
if one of them fails. The run fails (exit code 1) on a crash or a value
difference not in the list, when more than 1 % of the expressions are
ours-error or saxon-internal, when fewer than 97 % are equal, or when
the helper ends with another exit code than 0; code and saxon-error are
only listed.

The regression list tests/data/xpath/fuzz-regress.txt holds expressions
the fuzzer found (comment lines with ";", "# EXPRESSION", the oracle's
result lines, "= CLASS": equal, known CATEGORY or a class above).
--regress evaluates them with the helper alone and compares with the
stored results of Saxon: every expression must still have its class, so
a fixed finding stays fixed and a known difference stays the known one
(tools/run-qt3.py runs it with the Saxon profile). A new entry: add "#
EXPRESSION" and "= ?" by hand, then --regress-update, which asks Saxon
and writes the results and classes of all entries (check the diff).
"""

import argparse
import os
import random
import re
import shutil
import subprocess
import sys
import tempfile

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import saxonjar  # noqa: E402
import xdmform  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
WORK = os.path.join(ROOT, "build", "fuzz-xpath")
# the files of this run (job, results, cases, document): one folder per seed
RUN = WORK
KNOWN = os.path.join(ROOT, "tests", "data", "xpath", "fuzz-known.txt")

DOCUMENT = (
    '<r xmlns:p="urn:p" id="r1">'
    '<a n="1" s="x y">10</a>'
    '<a n="2">-2.5</a>'
    '<a n="3" s="">abc</a>'
    '<b>text <c>in</c> tail</b>'
    '<p:d k="3" p:k="4"/>'
    '<!--note--><?pi data?>'
    '<e/>'
    '<f>2024-01-31</f>'
    '<g>  white  space  </g>'
    '</r>')

ESC_RE = re.compile(re.escape(chr(92)) + "x([0-9A-Fa-f]{2})")


def esc(s, spaces=False):
    out = []
    for ch in s:
        if ord(ch) < 32 or ch == chr(92) or (spaces and ch == " "):
            out.append(chr(92) + "x%02X" % ord(ch))
        else:
            out.append(ch)
    return "".join(out)


def unesc(s):
    return ESC_RE.sub(lambda m: chr(int(m.group(1), 16)), s)


# --- the generator ------------------------------------------------------------

class Gen:
    """Random expressions of a wanted kind: num, int, str, bool, seq (atomic
    values), nodes. Depth bounds the nesting; variables in scope are kept
    with their kind."""

    def __init__(self, rnd):
        self.r = rnd
        self.vars = []
        self.next_var = 0

    def pick(self, seq):
        return self.r.choice(seq)

    def position(self, whole=False, finite=False):
        """A position or length for substring() and subsequence(): small
        values only (Saxon converts a large one to a Java int, which wraps;
        see the end of tests/data/xpath/fuzz-known.txt); whole: no fraction
        (the start of substring(), where Saxon fails on one); finite: no
        infinity (the length of substring(), where Saxon fails on it)."""
        pool = ["-1", "0", "1", "2", "3", "1e1", "-0e0", "xs:double('NaN')", "count(//a)",
                "string-length('abc')", "number(//a[1])", "@n", "round(2.5)"]
        if not whole:
            pool += ["-0.5", "0.5", "1.5", "2.5", "xs:float(1.5)"]
        if not finite:
            pool += ["xs:double('INF')", "-xs:double('INF')"]
        return self.pick(pool)

    def var_of(self, kind):
        vs = [n for n, k in self.vars if k == kind]
        return "$" + self.pick(vs) if vs else None

    def gen(self, kind, depth):
        if depth <= 0 or self.r.random() < 0.25:
            return self.leaf(kind)
        return getattr(self, "g_" + kind)(depth - 1)

    def leaf(self, kind):
        v = self.var_of(kind)
        if v and self.r.random() < 0.4:
            return v
        if kind == "int":
            return self.pick(["0", "1", "2", "3", "-1", "7", "10", "100", "12345678901",
                              "count(//a)", "string-length('abc')"])
        if kind == "num":
            return self.pick(["0", "1", "-3", "2.5", "-0.5", "1e3", "1.5e-2", "0.1", "3.0", "xs:double('NaN')",
                              "xs:double('INF')", "-0e0", "xs:float(1.5)", "number(//a[1])", "@n", "sum(//a/@n)"])
        if kind == "str":
            return self.pick(["''", "'a'", "'abc'", "'Hello World'", "' x  y '", "'10'", "'-2.5'", "'2024-01-31'",
                              "string(//a[1])", "string(/r/b)", "name(/*)", "'&amp;'", "'\u00e4\u00df'",
                              "'\U0001F600x'", "string(//@s)"])
        if kind == "bool":
            return self.pick(["true()", "false()", "exists(//a)", "empty(//z)", "boolean(//e)"])
        if kind == "seq":
            return self.pick(["()", "(1, 2, 3)", "('a', 'b', 'a')", "(1, 'a', 2.5)", "1 to 5", "//a/@n",
                              "data(//a)", "(3, 1, 2)", "(1.5, 2, 1e0)", "tokenize('a b c', ' ')"])
        if kind == "nodes":
            return self.pick(["//a", "/r/*", "//@*", "//text()", "/r/node()", "//b//node()", "/r", "/",
                              "//*", "//a[2]", "/r/a/@n", "//comment()", "//processing-instruction()",
                              "//c", "//*[@k]", "/r/e"])
        raise ValueError(kind)

    def bind(self, kind):
        name = "v%d" % self.next_var
        self.next_var += 1
        self.vars.append((name, kind))
        return name

    def unbind(self):
        self.vars.pop()

    def scoped(self, kind, depth, body_kind):
        """for/let/some/every: a binding of kind and a body of body_kind."""
        src = self.gen("seq" if kind != "nodes" else "nodes", depth)
        name = self.bind("num" if kind == "num" else kind)
        try:
            body = self.gen(body_kind, depth)
        finally:
            self.unbind()
        return name, src, body

    def g_int(self, d):
        c = self.r.randrange(9)
        a, b = self.gen("int", d), self.gen("int", d)
        if c == 0:
            return "(%s %s %s)" % (a, self.pick(["+", "-", "*"]), b)
        if c == 1:
            return "(%s %s %s)" % (a, self.pick(["idiv", "mod"]), b)
        if c == 2:
            return "count(%s)" % self.gen(self.pick(["seq", "nodes"]), d)
        if c == 3:
            return "string-length(%s)" % self.gen("str", d)
        if c == 4:
            return "xs:integer(%s)" % self.gen(self.pick(["num", "str", "int"]), d)
        if c == 5:
            return "-%s" % a
        if c == 6:
            return "abs(%s)" % a
        if c == 7:
            return "(index-of(%s, %s)[1], 0)[1]" % (self.gen("seq", d), self.gen("int", d))
        return "%s(%s)" % (self.pick(["floor", "ceiling", "round"]), a)

    def g_num(self, d):
        c = self.r.randrange(12)
        a, b = self.gen("num", d), self.gen(self.pick(["num", "int"]), d)
        if c == 0:
            return "(%s %s %s)" % (a, self.pick(["+", "-", "*", "div"]), b)
        if c == 1:
            return "(%s mod %s)" % (a, b)
        if c == 2:
            return "%s(%s)" % (self.pick(["round", "floor", "ceiling", "abs"]), a)
        if c == 3:
            return "round-half-to-even(%s, %s)" % (a, self.pick(["0", "1", "2", "-1"]))
        if c == 4:
            return "number(%s)" % self.gen(self.pick(["str", "nodes", "int"]), d)
        if c == 5:
            return "%s(%s)" % (self.pick(["sum", "avg", "max", "min"]),
                               self.pick(["(1, 2.5, 3)", "(1e0, 2)", "//a/@n", "()", "(xs:float(1), 2)",
                                          "for $x in 1 to 3 return $x * 1.5"]))
        if c == 6:
            return "xs:%s(%s)" % (self.pick(["decimal", "double", "float"]),
                                  self.gen(self.pick(["num", "int", "str"]), d))
        if c == 7:
            return "-%s" % a
        if c == 8:
            return "round(%s, %s)" % (a, self.pick(["0", "1", "2", "-1"]))
        if c == 9:
            return "(if (%s) then %s else %s)" % (self.gen("bool", d), a, b)
        if c == 10:
            value = self.gen("num", d)
            name = self.bind("num")
            try:
                body = self.gen("num", d)
            finally:
                self.unbind()
            return "(let $%s := %s return %s)" % (name, value, body)
        return self.gen("int", d)

    def g_str(self, d):
        c = self.r.randrange(16)
        a = self.gen("str", d)
        if c == 0:
            return "concat(%s, %s)" % (a, self.gen(self.pick(["str", "num", "int"]), d))
        if c == 1:
            return "substring(%s, %s)" % (a, self.position(True, True))
        if c == 2:
            return "substring(%s, %s, %s)" % (a, self.position(True, True), self.position(False, True))
        if c == 3:
            return "%s(%s)" % (self.pick(["upper-case", "lower-case", "normalize-space", "string"]), a)
        if c == 4:
            return "translate(%s, %s, %s)" % (a, self.pick(["'abc'", "'a '", "''"]), self.pick(["'ABC'", "'x'", "''"]))
        if c == 5:
            return "string-join(%s, %s)" % (self.gen("seq", d), self.pick(["''", "', '", "'-'"]))
        if c == 6:
            return "%s(%s, %s)" % (self.pick(["substring-before", "substring-after"]), a, self.gen("str", d))
        if c == 7:
            return "replace(%s, %s, %s)" % (a, self.pick(["'a'", "'[a-c]+'", "'\\s+'", "'(b)(c)'", "'^'", "'.$'"]),
                                            self.pick(["''", "'X'", "'$1'", "'[$0]'"]))
        if c == 8:
            return "string(%s)" % self.gen(self.pick(["num", "int", "bool"]), d)
        if c == 9:
            return "%s(%s)" % (self.pick(["name", "local-name", "namespace-uri", "string"]),
                               "(" + self.gen("nodes", d) + ")[1]")
        if c == 10:
            return "(%s || %s)" % (a, self.gen(self.pick(["str", "int"]), d))
        if c == 11:
            return "codepoints-to-string(%s)" % self.pick(["(65, 66)", "()", "string-to-codepoints('ab')",
                                                          "(128512, 97)"])
        if c == 12:
            return "xs:string(%s)" % self.gen(self.pick(["num", "int", "bool", "str"]), d)
        if c == 13:
            return "(if (%s) then %s else %s)" % (self.gen("bool", d), a, self.gen("str", d))
        if c == 14:
            return "normalize-unicode(%s)" % a
        return "string((%s)[1])" % self.gen("seq", d)

    def g_bool(self, d):
        c = self.r.randrange(15)
        if c == 0:
            k = self.pick(["num", "int", "str"])
            return "(%s %s %s)" % (self.gen(k, d), self.pick(["=", "!=", "<", "<=", ">", ">="]), self.gen(k, d))
        if c == 1:
            k = self.pick(["num", "int", "str"])
            return "(%s %s %s)" % (self.gen(k, d), self.pick(["eq", "ne", "lt", "le", "gt", "ge"]), self.gen(k, d))
        if c == 2:
            return "(%s %s %s)" % (self.gen("bool", d), self.pick(["and", "or"]), self.gen("bool", d))
        if c == 3:
            return "not(%s)" % self.gen("bool", d)
        if c == 4:
            return "%s(%s, %s)" % (self.pick(["contains", "starts-with", "ends-with"]), self.gen("str", d),
                                   self.gen("str", d))
        if c == 5:
            return "matches(%s, %s)" % (self.gen("str", d), self.pick(["'a'", "'^\\d+$'", "'[a-z]'", "'b.c'",
                                                                        "'(?:x)?'"]))
        if c == 6:
            return "%s(%s)" % (self.pick(["empty", "exists", "boolean"]), self.gen(self.pick(["seq", "nodes"]), d))
        if c == 7:
            return "(%s instance of %s)" % (self.gen(self.pick(["num", "int", "str", "seq"]), d),
                                            self.pick(["xs:integer", "xs:decimal", "xs:double", "xs:string",
                                                       "xs:anyAtomicType*", "item()+", "xs:integer?",
                                                       "node()*", "empty-sequence()"]))
        if c == 8:
            return "(%s castable as %s)" % (self.gen(self.pick(["str", "num", "int"]), d),
                                            self.pick(["xs:integer", "xs:decimal", "xs:double", "xs:date",
                                                       "xs:boolean", "xs:string"]))
        if c == 9:
            name, src, body = self.scoped("seq", d, "bool")
            return "(%s $%s in %s satisfies %s)" % (self.pick(["some", "every"]), name, src, body)
        if c == 10:
            return "(%s = %s)" % (self.gen(self.pick(["seq", "nodes"]), d), self.gen(self.pick(["seq", "str", "int"]), d))
        if c == 11:
            return "deep-equal(%s, %s)" % (self.gen("seq", d), self.gen("seq", d))
        if c == 12:
            return "((%s)[1] %s (%s)[1])" % (self.gen("nodes", d), self.pick(["is", "<<", ">>"]),
                                         self.gen("nodes", d))
        if c == 13:
            # node identity: every call of a node-making function makes new
            # nodes, also at the same place; a variable keeps its value
            made = self.pick(["parse-xml('<x/>')", "parse-xml-fragment('x')", "json-to-xml('1')",
                              "analyze-string(%s, 'a')" % self.gen("str", d)])
            return self.pick(["(let $d := (., .) ! %s return $d[1] is $d[2])" % made,
                              "(%s is %s)" % (made, made),
                              "(let $f := function() { %s } return $f() is $f())" % made,
                              "(let $d := %s return $d is $d)" % made])
        if c == 14:
            # maps and arrays against map, array and function tests
            a, b = self.gen("seq", d), self.gen(self.pick(["seq", "str", "int", "num"]), d)
            v = self.pick(["[%s, %s]" % (a, b), "array { %s }" % a, "[[%s], [%s]]" % (a, b),
                           "map { 'a' : %s, 1 : %s }" % (a, b), "map { 'a' : map { 'b' : %s } }" % a])
            return "(%s instance of %s)" % (v, self.pick([
                "map(*)", "array(*)", "function(*)", "array(xs:integer)", "array(xs:anyAtomicType*)",
                "array(xs:string?)", "array(array(xs:integer+))", "array(item())", "map(xs:string, item()*)",
                "map(xs:anyAtomicType, xs:integer*)", "map(xs:string, map(xs:string, xs:integer))",
                "map(xs:numeric, item())", "function(xs:anyAtomicType) as item()*",
                "function(xs:integer) as xs:anyAtomicType*", "function(xs:string) as xs:integer?",
                "function(xs:long) as item()", "function(xs:integer) as array(*)"]))
        return "boolean(%s)" % self.gen(self.pick(["str", "num", "int"]), d)

    def g_seq(self, d):
        c = self.r.randrange(20)
        if c == 0:
            return "(%s, %s)" % (self.gen(self.pick(["num", "int", "str"]), d), self.gen(self.pick(["seq", "int"]), d))
        if c == 1:
            return "(%s to %s)" % (self.pick(["1", "0", "-2", "3"]), self.pick(["4", "1", "0", "6"]))
        if c == 2:
            return "%s(%s)" % (self.pick(["reverse", "distinct-values", "data"]), self.gen("seq", d))
        if c == 3:
            return "subsequence(%s, %s, %s)" % (self.gen("seq", d), self.position(), self.position())
        if c == 4:
            name, src, body = self.scoped("seq", d, self.pick(["num", "str", "int"]))
            return "(for $%s in %s return %s)" % (name, src, body)
        if c == 5:
            return "(%s)[%s]" % (self.gen("seq", d), self.pick(["1", "last()", "position() > 1", ". > 1",
                                                                 "position() mod 2 = 0", "2.0"]))
        if c == 6:
            return "tokenize(%s, %s)" % (self.gen("str", d), self.pick(["' '", "','", "'\\s+'", "'a'"]))
        if c == 7:
            return "remove(%s, %s)" % (self.gen("seq", d), self.pick(["-1", "0", "1", "2", "3", "5", "count(//a)"]))
        if c == 8:
            return "insert-before(%s, %s, %s)" % (self.gen("seq", d), self.pick(["-1", "0", "1", "2", "3", "5", "count(//a)"]), self.gen("str", d))
        if c == 9:
            return "(%s ! %s)" % (self.gen("seq", d), self.pick(["string(.)", ". * 2", "string-length(string(.))",
                                                                "position()"]))
        if c == 10:
            return "index-of(%s, %s)" % (self.gen("seq", d), self.gen(self.pick(["int", "str"]), d))
        if c == 11:
            return "(if (%s) then %s else %s)" % (self.gen("bool", d), self.gen("seq", d), self.gen("seq", d))
        if c == 12:
            # parse-json on texts built from generated values (lookups by
            # key only: the order of map entries is not Saxon's)
            a, b = self.gen("seq", d), self.gen(self.pick(["str", "int", "num"]), d)
            opts = self.pick(["", ", map { 'liberal' : true() }", ", map { 'escape' : true() }",
                              ", map { 'duplicates' : '%s' }" % self.pick(["use-first", "use-last", "reject"]),
                              ", map { 'fallback' : function($s) { upper-case($s) } }"])
            xopts = self.pick(["", ", map { 'liberal' : true() }",
                               ", map { 'duplicates' : '%s' }" % self.pick(["use-first", "retain", "reject"]),
                               ", map { 'fallback' : function($s) { upper-case($s) } }"])
            return self.pick([
                "parse-json('[' || string-join((%s) ! ('\"' || string(.) || '\"'), ',') || ']'%s)?*" % (a, opts),
                "parse-json('[' || string-join((%s) ! string(.), ',') || ']'%s)?*" % (a, opts),
                "parse-json('{\"a\":' || (%s) || ',\"a\":[' || string-join((%s) ! string(.), ',') || ']}'%s)?a"
                % (self.gen(self.pick(["int", "num"]), d), a, opts),
                "parse-json(%s%s)" % (b, opts),
                "parse-json(string(%s)%s)" % (b, opts),
                # json-to-xml and back (no escape: a character above U+FFFF
                # is a known difference, json-escape-supplementary)
                "xml-to-json(json-to-xml('[' || string-join((%s) ! ('\"' || string(.) || '\"'), ',') || ']'%s))"
                % (a, xopts),
                "json-to-xml('{\"a\":' || (%s) || ',\"a\":[' || string-join((%s) ! string(.), ',') || ']}'%s)"
                "//*!(local-name() || '=' || @key || '=' || string())"
                % (self.gen(self.pick(["int", "num"]), d), a, xopts),
                "xml-to-json(json-to-xml(string(%s)%s), map { 'indent' : %s })"
                % (b, xopts, self.pick(["true()", "false()"])),
                # the json output method (a map of one entry: the order of
                # map entries is not Saxon's)
                "serialize(%s, map { 'method' : 'json', 'indent' : %s })"
                % (self.pick(["[%s, %s]" % (a, b), "array { %s }" % a, "map { 'k' : %s }" % a,
                              "map { 'k' : [%s] }" % b]), self.pick(["true()", "false()"])),
                # the adaptive output method (maps of one entry, as above)
                "serialize(%s, map { 'method' : 'adaptive'%s })"
                % (self.pick([a, "[%s, %s]" % (a, b), "array { %s }" % a, "map { 'k' : %s }" % a,
                              "map { 'k' : [%s] }" % b]),
                   self.pick(["", ", 'item-separator' : '|'", ", 'indent' : true()"]))])
        if c == 13:
            # the higher-order functions with inline callbacks
            return "%s(%s, function($x) { %s })" % (self.pick(["for-each", "filter"]), self.gen("seq", d),
                                                   self.pick(["string($x) = '1'", "$x = 2", "exists($x)",
                                                              "string($x) < 'b'"]))
        if c == 14:
            return self.pick(["sort(%s)", "sort(%s, (), function($x) { string($x) })",
                              "sort(%s, (), function($x) { -string-length(string($x)) })"]) % self.gen("seq", d)
        if c == 16:
            # array constructors and lookups (the members in order)
            a, b = self.gen("seq", d), self.gen(self.pick(["seq", "str", "int"]), d)
            return self.pick(["[%s, %s]?*" % (a, b), "array { %s }?*" % a,
                              "[%s, %s]?%s" % (a, b, self.pick(["1", "2", "3", "0", "(2, 1)", "(1 to 2)"])),
                              "array { %s }?(%s)" % (a, self.gen("int", d)),
                              "[[%s], [%s]]?*?*" % (a, b), "data([%s, [%s]])" % (a, b)])
        if c == 17:
            # map constructors and lookups (a wildcard only on one entry:
            # the order of more entries is not Saxon's)
            a, b = self.gen("seq", d), self.gen(self.pick(["seq", "str", "num"]), d)
            k = self.pick(["'a'", "1", "2.0", "xs:double(1)", "'1'", "xs:untypedAtomic('a')"])
            return self.pick(["map { %s : %s }?*" % (k, a),
                              "map { 'a' : %s, 'b' : %s }?%s" % (a, b, self.pick(["a", "b", "c", "('b', 'a')"])),
                              "map { 1 : %s, 'b' : %s }(%s)" % (a, b, self.pick(["1", "1.0", "'1'", "'b'"])),
                              "map { %s : %s }?(%s)" % (k, a, self.gen(self.pick(["int", "str", "num"]), d)),
                              "(%s) ! map { 'k' : . }?k" % a])
        if c == 18:
            # the functions of the map namespace (keys sorted, and walks
            # only over one entry: the order of more is not Saxon's)
            m = "Q{http://www.w3.org/2005/xpath-functions/map}"
            a, b = self.gen("seq", d), self.gen(self.pick(["seq", "str", "num"]), d)
            k = self.pick(["'a'", "1", "2.0", "xs:double(1)", "'1'", "xs:untypedAtomic('a')"])
            key = self.gen(self.pick(["int", "str", "num"]), d)
            return self.pick([
                "%sget(map { %s : %s, 'b' : %s }, %s)" % (m, k, a, b, key),
                "%smerge((map { 'a' : %s }, map { 'a' : %s, 'b' : 1 }), map { 'duplicates' : '%s' })?a"
                % (m, a, b, self.pick(["use-first", "use-last", "combine", "reject", "use-any"])),
                "%sfind([map { 'a' : %s }, map { 'a' : %s }], 'a')?*" % (m, a, b),
                "sort(%skeys(%sput(map { 'a' : %s }, %s, 1)) ! string())" % (m, m, a, key),
                "%scontains(%sremove(map { 1 : %s, 'b' : 2 }, %s), %s)" % (m, m, a, key, k),
                "%sfor-each(map { %s : %s }, function($k, $v) { ($v, $k) })" % (m, k, a),
                "%sentry(%s, %s)?*" % (m, k, a),
                "%ssize(%sput(map { 'a' : %s, 1 : 2 }, %s, %s))" % (m, m, a, key, b)])
        if c == 19:
            # the functions of the array namespace (the members in order)
            m = "Q{http://www.w3.org/2005/xpath-functions/array}"
            a, b = self.gen("seq", d), self.gen(self.pick(["seq", "str", "int"]), d)
            arr = self.pick(["[%s, %s]" % (a, b), "array { %s }" % a, "[[%s], %s]" % (a, b)])
            p = self.pick(["1", "2", "3", "0", "-1", "count(//a)"])
            return self.pick([
                "%sget(%s, %s)" % (m, arr, p),
                "%sput(%s, %s, %s)?*" % (m, arr, p, b),
                "%sappend(%s, %s)?*" % (m, arr, b),
                "%ssubarray(%s, %s, %s)?*" % (m, arr, p, self.pick(["0", "1", "2", "-1"])),
                "%sremove(%s, (%s, %s))?*" % (m, arr, p, self.pick(["1", "2", "3"])),
                "%sinsert-before(%s, %s, %s)?*" % (m, arr, p, b),
                "%shead(%s)" % (m, arr), "%stail(%s)?*" % (m, arr), "%sreverse(%s)?*" % (m, arr),
                "%sjoin((%s, [%s], []))?*" % (m, arr, b), "%sflatten((%s, [%s]))" % (m, arr, b),
                "%ssize(%s)" % (m, arr),
                "%sfor-each(%s, function($x) { count($x) })?*" % (m, arr),
                "%sfilter(%s, function($x) { exists($x) })?*" % (m, arr),
                "%sfold-left(%s, (), function($a, $x) { ($x, $a) })" % (m, arr),
                "%sfold-right(%s, (), function($x, $a) { ($a, $x) })" % (m, arr),
                "%sfor-each-pair(%s, %s, function($x, $y) { count(($x, $y)) })?*" % (m, arr, arr),
                "%ssort(%s)?*" % (m, arr),
                "%ssort(%s, (), function($x) { string-join($x ! string(.)) })?*" % (m, arr)])
        if c == 15:
            return self.pick(["fold-left(%s, (), function($a, $b) { ($b, $a) })",
                              "fold-right(%s, (), function($a, $b) { ($b, $a) })",
                              "tokenize(string-join(%s, ' '))"]) % self.gen("seq", d)
        return "string-to-codepoints(%s)" % self.gen("str", d)

    def g_nodes(self, d):
        c = self.r.randrange(10)
        a = self.gen("nodes", d)
        if c == 0:
            return "(%s %s %s)" % (a, self.pick(["|", "union", "intersect", "except"]), self.gen("nodes", d))
        if c == 1:
            return "(%s)[%s]" % (a, self.pick(["1", "last()", "position() = 2", "@n", "text()", "not(*)",
                                               "@n > 1", "position() < 3"]))
        if c == 2:
            return "(%s)/%s" % (a, self.pick(["*", "@*", "node()", "..", "text()", "ancestor::*",
                                              "following-sibling::*[1]", "preceding-sibling::node()",
                                              "descendant-or-self::*", "self::a", "ancestor-or-self::node()"]))
        if c == 3:
            return "//a[%s]" % self.gen("bool", d)
        if c == 4:
            return "/r/*[%s]" % self.pick(["position() = last()", "@n = 2", "self::b or self::e", "string() = ''",
                                          "@*", "number(.) > 0"])
        if c == 5:
            name, src, body = self.scoped("nodes", d, "nodes")
            return "(for $%s in %s return $%s)" % (name, src, name)
        if c == 6:
            return "(%s)[%s]" % (a, self.gen("int", d))
        if c == 7:
            return "root((%s)[1])" % a
        if c == 8:
            return "(if (%s) then %s else %s)" % (self.gen("bool", d), a, self.gen("nodes", d))
        return a


def expression(rnd):
    g = Gen(rnd)
    kind = rnd.choice(["num", "int", "str", "bool", "seq", "nodes", "num", "str", "bool"])
    e = g.gen(kind, rnd.choice([1, 2, 3, 3, 4]))
    # implementation-dependent numbers: never compared with Saxon
    assert "random-number-generator" not in e, e
    return e


# --- running both sides -------------------------------------------------------

def run_ours(exe, exprs, doc):
    """The helper's result lines per expression ("count N" first, or "error
    CODE ..."/"exception ..."), ["crash"] for a case that did not end, and
    the exit codes of the helper runs that did not crash."""
    job = os.path.join(RUN, "job.txt")
    res = os.path.join(RUN, "ours.txt")
    lines = []
    for i, e in enumerate(exprs):
        lines += ["case c%d" % i, "source " + esc(doc), "profile saxon", "expr " + esc(e), "run"]
    with open(job, "w", encoding="utf-8", newline="\n") as f:
        f.write("\n".join(lines) + "\n")
    results = [None] * len(exprs)
    codes = []
    first = 0
    while first < len(exprs):
        # never read the results of an earlier run
        if os.path.exists(res):
            os.remove(res)
        code = None
        try:
            code = subprocess.run([exe, job, res, str(first)], stdout=subprocess.DEVNULL,
                                  stderr=subprocess.DEVNULL, timeout=300).returncode
        except subprocess.TimeoutExpired:
            pass
        cur, buf = None, []
        if os.path.exists(res):
            with open(res, encoding="utf-8", errors="replace") as f:
                for line in f.read().split("\n"):
                    if line.startswith("case "):
                        cur = int(line[6:])
                        buf = []
                    elif line == "done" and cur is not None:
                        # a case without its value or error (a setup error)
                        # is no result
                        ok = buf and (buf[0].startswith(("count ", "error ", "exception ")))
                        results[cur] = buf if ok else ["crash"]
                        cur = None
                    elif cur is not None and line.startswith("R "):
                        buf.append(line[2:])
                    elif cur is not None and line.startswith("setup error"):
                        buf.append("exception setup " + line)
        # a crash: the case after the last one done failed
        nxt = first
        while nxt < len(exprs) and results[nxt] is not None:
            nxt += 1
        if nxt >= len(exprs):
            codes.append(code)
            break
        results[nxt] = ["crash"]
        first = nxt + 1
    return results, codes


def norm_container(line):
    """A map or array line ("map(*) FORM", "array(*) FORM", unescaped)
    with its form written again (map entries sorted); a form that cannot
    be read is a defect of the helper or the oracle ("exception
    unreadable ...": a crash on our side, the end of the run on the
    oracle's, see norm_saxon)."""
    kind, _, text = line.partition(" ")
    try:
        item = xdmform.parse(text)
    except ValueError:
        return "exception unreadable " + line
    if item[0] != kind:
        return "exception unreadable " + line
    return kind + " " + item[2]


def norm_ours(lines):
    if lines == ["crash"]:
        return ["crash"]
    out = []
    for l in lines:
        if l.startswith("count "):
            continue
        if l.startswith("error "):
            out.append("error " + l.split(" ")[1])
        elif l.startswith("exception "):
            out.append("exception " + l.split(" ")[1])
        elif l.startswith("xs:QName "):
            # the helper writes the expanded name before the string value;
            # the oracle writes the string value only
            out.append("xs:QName " + unesc(l.split(" ", 2)[2]))
        elif l.startswith("function(*) "):
            # the oracle writes "function" for a function item
            out.append("function")
        elif l.startswith(("map(*) ", "array(*) ")):
            out.append(norm_container(unesc(l)))
        else:
            out.append(unesc(l))
    return out


def run_saxon(args, classes, exprs, doc, raw=False):
    cases = os.path.join(RUN, "cases.txt")
    with open(cases, "w", encoding="utf-8", newline="\n") as f:
        f.write("nodes value\n")
        for e in exprs:
            f.write("expr " + e + "\n")
    cp = os.pathsep.join([args.jar, classes])
    # the implicit time zone UTC, the evaluator's default; exit code 1 only
    # means a Java exception in an expression ("error internal")
    try:
        p = subprocess.run([args.java, "-Duser.timezone=UTC", "-cp", cp, "XPathOracle", doc, cases],
                           capture_output=True, timeout=1800)
    except subprocess.TimeoutExpired:
        sys.exit("oracle: no answer within 30 minutes")
    text = p.stdout.decode("utf-8").replace("\r\n", "\n")
    results, cur = [], None
    for line in text.split("\n"):
        if line.startswith("# "):
            cur = []
            results.append(cur)
        elif cur is not None and line:
            cur.append(line)
    # exit code 1 only with an "error internal" (another uncaught Java
    # error also ends with 1, perhaps after the last expression's "# " line)
    internal = any(r == ["error internal"] for r in results)
    if p.returncode not in (0, 1) or (p.returncode == 1 and not internal) or len(results) != len(exprs):
        sys.exit("oracle: exit code %d, %d results for %d expressions\n%s" % (
            p.returncode, len(results), len(exprs), p.stderr.decode("utf-8", "replace")[-2000:]))
    if raw:
        return results
    try:
        return [norm_saxon(r) for r in results]
    except ValueError as e:
        sys.exit("oracle: %s" % e)


def norm_saxon(lines):
    """The oracle's lines of one expression, unescaped, maps and arrays
    written again; ValueError for a line that cannot be read."""
    out = []
    for l in lines:
        if l.startswith(("map(*) ", "array(*) ")):
            l = norm_container(unesc(l))
            if l.startswith("exception "):
                raise ValueError(l[:300])
            out.append(l)
        else:
            out.append(unesc(l))
    return out


def compare(ours, saxon):
    """"equal" or the class of the difference (kind_of); an exception on
    our side (also an unreadable line) is a crash even if the oracle
    wrote the same."""
    if ours != saxon or any(l.startswith("exception ") for l in ours):
        return kind_of(ours, saxon)
    return "equal"


def self_test():
    """The normalization and comparison on made-up lines."""
    bad = 0
    m1 = 'map(*) map{xs:string "b":(), xs:string "a":(xs:integer "1")}'
    m2 = 'map(*) map{xs:string "a":(xs:integer "1"), xs:string "b":()}'
    unreadable = 'map(*) map{xs:string "a"'
    checks = [
        (compare(norm_ours(["count 1", esc(m1)]), norm_saxon([esc(m2)])), "equal"),
        (compare(norm_ours(["count 1", esc(m1)]), norm_saxon(['map(*) map{xs:string "a":()}'])), "value"),
        (compare(norm_ours(["count 1", esc('array(*) array[(xs:integer "1")]')]),
                 norm_saxon(['array(*) array[(xs:integer "1")]'])), "equal"),
        # the same unreadable line on both sides is not equal
        (compare(norm_ours(["count 1", unreadable]), [norm_container(unreadable)]), "crash"),
        (compare(norm_ours(["count 1", 'map(*) array[]']), ["map(*) array[]"]), "crash"),
        (compare(norm_ours(["count 1", esc('array(*) array(*) "array[]"')]),
                 [norm_container('array(*) array(*) "array[]"')]), "crash"),
        (compare(norm_ours(["count 1", esc('map(*) map{xs:double "junk":()}')]),
                 [norm_container('map(*) map{xs:double "junk":()}')]), "crash"),
        # only the unquoted - is no name
        (compare(norm_ours(["count 1", esc('array(*) array[(function(*) "-" 1)]')]),
                 norm_saxon(['array(*) array[(function(*) - 1)]'])), "crash"),
    ]
    # "=operand error": only when the operand alone raises the same error
    rule = [("c", re.compile(r"^\(\["), OPERAND_ERROR)]
    seen = {"[1 idiv 0]": ["error FOAR0001"], "[1, 2]": ["array(*) array[]"]}
    checks += [
        (known_category(rule, "([1 idiv 0] instance of array(*))", ["error FOAR0001"], ["xs:boolean true"],
                        seen.get), "c"),
        (known_category(rule, "([1, 2] instance of array(xs:integer))", ["error XPTY0004"], ["xs:boolean true"],
                        seen.get), None),
        (known_category(rule, "([1 idiv 0] instance of array(*))", ["error XPTY0004"], ["xs:boolean true"],
                        seen.get), None),
        (known_category(rule, "([1 idiv 0] instance of array(*))", ["error FOAR0001"], ["xs:integer 1"],
                        seen.get), None),
        (known_category(rule, "([1 idiv 0] instance of array(*))", ["error FOAR0001"], ["xs:boolean true"]), None),
    ]
    # the known entry for Saxon's arithmetic on atomized arrays: only its
    # generated arithmetic form with the result 4, not any expression with
    # an empty member or another result
    known = load_known()
    arith = ("tokenize(string(((Q{http://www.w3.org/2005/xpath-functions/array}fold-right([[()], 2], (), "
             "function($x, $a) { ($a, $x) }) ! . * 2))[1]), 'a')")
    checks += [
        (known_category(known, arith, ["xs:string 4"], []), "saxon-arith-atomized-array"),
        (known_category(known, "Q{http://www.w3.org/2005/xpath-functions/array}head([()])", ["xs:integer 1"], []),
         None),
        (known_category(known, arith, ["xs:string 999"], []), None),
        (known_category(known, "if (false()) then (" + arith + ") else ()", ["xs:integer 4"], []), None),
        (known_category(known, "(if (false()) then [()] else (() ! . * 2))", ["xs:integer 7"], []), None),
    ]
    # the known entry for parse-json's escape option: only a character
    # above U+FFFF that Saxon escapes as a surrogate pair
    pj = "parse-json('[\"x\"]', map { 'escape' : true() })?*"
    bs = chr(92)
    checks += [
        (known_category(known, pj, ["xs:string " + chr(0x1F600) + "x"],
                        ["xs:string " + bs + "uD83D" + bs + "uDE00x"]), "json-escape-supplementary"),
        (known_category(known, pj, ["xs:string " + chr(0x1F600) + "y"],
                        ["xs:string " + bs + "uD83D" + bs + "uDE00x"]), None),
        (known_category(known, pj, ["xs:string x"], ["xs:string y"]), None),
        (known_category(known, pj, ["xs:string " + bs + "uD83D"], ["xs:string " + bs + "uD83D"]), None),
        (known_category(known, pj.replace("true()", "false()"), ["xs:string " + chr(0x1F600)],
                        ["xs:string " + bs + "uD83D" + bs + "uDE00"]), None),
    ]
    # the known entry for the json method with indent: only white space
    # between JSON tokens, not inside a string, not another method
    sj = "serialize([1 to count(1), 2], map { 'method' : 'json', 'indent' : true() })"
    nl = chr(10)
    checks += [
        (known_category(known, sj, ["xs:string [ 1, 2 ]"], ["xs:string [" + nl + "  1," + nl + "  2" + nl + "]"]),
         "json-indent-layout"),
        (known_category(known, sj, ["xs:string [ 1, 3 ]"], ["xs:string [" + nl + "  1," + nl + "  2" + nl + "]"]),
         None),
        (known_category(known, sj, ['xs:string [ "a b" ]'], ['xs:string [ "ab" ]']), None),
        (known_category(known, sj, ['xs:string [ "a\\" b" ]'], ['xs:string [' + nl + '"a\\" b" ]']),
         "json-indent-layout"),
        (known_category(known, sj, ['xs:string [ "a\\" b" ]'], ['xs:string [ "a\\"b" ]']), None),
        (known_category(known, sj, ["xs:integer 1"], ["xs:integer 2"]), None),
        (known_category(known, sj.replace("true()", "false()"), ["xs:string [ 1 ]"], ["xs:string [1]"]), None),
        (known_category(known, sj.replace("'json'", "'adaptive'"), ["xs:string [ 1 ]"], ["xs:string [1]"]), None),
    ]
    for k, (got, want) in enumerate(checks):
        if got != want:
            bad += 1
            print("self-test %d: %s, expected %s" % (k, got, want))
    try:
        norm_saxon([unreadable])
        bad += 1
        print("self-test: an unreadable oracle line was read")
    except ValueError:
        pass
    print("self-test: %d checks, %d wrong" % (len(checks) + 1, bad))
    return 1 if bad else 0


def load_known():
    """The known differences: (category, expression regex, results regex,
    None, or "same items" for a rule that only allows another order)."""
    known = []
    if os.path.isfile(KNOWN):
        with open(KNOWN, encoding="utf-8") as f:
            for line in f:
                line = line.rstrip("\r\n")
                if not line.strip() or line.startswith("#"):
                    continue
                cat, rest = line.split(" ", 1)
                parts = rest.split(chr(9))
                rr = None
                if len(parts) > 1:
                    if parts[1] == "=same items":
                        rr = SAME_ITEMS
                    elif parts[1].startswith("=types "):
                        rr = tuple(parts[1].split(" ")[1:3])
                    elif parts[1] == "=operand error":
                        rr = OPERAND_ERROR
                    elif parts[1] == "=surrogate escapes":
                        rr = SURROGATE_ESCAPES
                    elif parts[1] == "=json white space":
                        rr = JSON_WHITE_SPACE
                    else:
                        rr = re.compile(parts[1])
                known.append((cat, re.compile(parts[0]), rr))
    return known


SAME_ITEMS = "same items"
OPERAND_ERROR = "operand error"
SURROGATE_ESCAPES = "surrogate escapes"
JSON_WHITE_SPACE = "json white space"


def json_tokens(text):
    """A JSON text without the white space between its tokens (space, tab,
    line feed, carriage return); a string keeps all of its characters."""
    out = []
    in_string = escaped = False
    for ch in text:
        if in_string:
            out.append(ch)
            if escaped:
                escaped = False
            elif ch == chr(92):
                escaped = True
            elif ch == '"':
                in_string = False
        elif ch in " " + chr(9) + chr(10) + chr(13):
            continue
        else:
            out.append(ch)
            if ch == '"':
                in_string = True
    return "".join(out)


def json_white_space(ours, saxon):
    """The same xs:string items, but at least one where only the white
    space between JSON tokens differs."""
    if len(ours) != len(saxon):
        return False
    differs = False
    for o, s in zip(ours, saxon):
        if o == s:
            continue
        if not (o.startswith("xs:string ") and s.startswith("xs:string ")):
            return False
        if json_tokens(o[len("xs:string "):]) != json_tokens(s[len("xs:string "):]):
            return False
        differs = True
    return differs
# an escaped surrogate pair as Saxon writes it (upper case hex digits)
SURROGATE_ESCAPE_RE = re.compile(r"\\u(D[89AB][0-9A-F]{2})\\u(D[C-F][0-9A-F]{2})")


def surrogate_escapes(ours, saxon):
    """The same items, but Saxon writes at least one character above U+FFFF
    of ours as an escaped surrogate pair (a \\uD800 to \\uDBFF escape
    followed by a \\uDC00 to \\uDFFF one)."""
    if len(ours) != len(saxon):
        return False
    escaped = False
    for o, s in zip(ours, saxon):
        if o == s:
            continue
        n = SURROGATE_ESCAPE_RE.sub(lambda m: chr(0x10000 + ((int(m.group(1), 16) - 0xD800) << 10)
                                                  + int(m.group(2), 16) - 0xDC00), s)
        if n != o:
            return False
        escaped = True
    return escaped


def operand_error(expr, ours, saxon, confirm):
    """For "(E instance of T)": an error here, a boolean in Saxon, and the
    same error here for E alone (confirm(E): our normalized result)."""
    if not (expr.startswith("(") and expr.endswith(")")) or " instance of " not in expr:
        return False
    if len(ours) != 1 or not ours[0].startswith("error ") or len(saxon) != 1 or             saxon[0] not in ("xs:boolean true", "xs:boolean false"):
        return False
    operand = expr[1:expr.rindex(" instance of ")]
    return confirm(operand) == ours


def same_but_types(ours, saxon, a, b):
    """The same items, but at least one that is of type a here and b in
    Saxon with the same value."""
    if len(ours) != len(saxon):
        return False
    swapped = False
    for o, s in zip(ours, saxon):
        if o == s:
            continue
        if o.startswith(a + " ") and s.startswith(b + " ") and o[len(a):] == s[len(b):]:
            swapped = True
            continue
        return False
    return swapped


def known_category(known, expr, ours, saxon, confirm=None):
    both = " | ".join(ours) + " || " + " | ".join(saxon)
    for cat, rx, rr in known:
        if not rx.search(expr):
            continue
        if rr is None:
            return cat
        if rr == OPERAND_ERROR:
            if confirm is not None and operand_error(expr, ours, saxon, confirm):
                return cat
        elif rr == SAME_ITEMS:
            if sorted(ours) == sorted(saxon):
                return cat
        elif rr == SURROGATE_ESCAPES:
            if surrogate_escapes(ours, saxon):
                return cat
        elif rr == JSON_WHITE_SPACE:
            if json_white_space(ours, saxon):
                return cat
        elif isinstance(rr, tuple):
            if same_but_types(ours, saxon, rr[0], rr[1]):
                return cat
        elif rr.search(both):
            return cat
    return None


def kind_of(ours, saxon):
    """The class of a difference: crash (the helper died, gave no result or
    raised another exception than an XPath error), saxon-internal (Saxon
    failed with a Java exception: not compared), value (both have a value),
    code (both an error, other codes: which error comes first),
    ours-error / saxon-error (only one side an error: XPath lets an
    implementation skip an error whose value it does not need, and Saxon
    raises type errors from static types; a spurious error of the evaluator
    would land in ours-error)."""
    if ours == ["crash"] or any(l.startswith("exception ") for l in ours):
        return "crash"
    if saxon == ["error internal"]:
        return "saxon-internal"
    oe = len(ours) == 1 and ours[0].startswith("error ")
    se = len(saxon) == 1 and saxon[0].startswith("error ")
    if oe and se:
        return "code"
    if oe:
        return "ours-error"
    if se:
        return "saxon-error"
    return "value"


KINDS = ("crash", "value", "ours-error", "code", "saxon-error", "saxon-internal")
FAILING = ("crash", "value")
# shares of all expressions above which a run fails: errors only the
# evaluator raises (0.24 % with seeds 20 and 21) and expressions Saxon
# cannot compare (0.06 %); and the share that must be equal (99.5 %)
MAX_OURS_ERROR = 0.01
MAX_SAXON_INTERNAL = 0.01
MIN_EQUAL = 0.97


REGRESS = os.path.join(ROOT, "tests", "data", "xpath", "fuzz-regress.txt")


def load_regress(path=None):
    """The regression list: the comment lines at the top and the entries
    (comment lines, expression, the oracle's result lines as it wrote
    them, class). ValueError for a file that cannot be read."""
    with open(path or REGRESS, encoding="utf-8") as f:
        lines = f.read().split("\n")
    head, entries, comments, cur = [], [], [], None
    for no, line in enumerate(lines, 1):
        if line.startswith(";"):
            comments.append(line)
        elif line.startswith("# "):
            if cur is not None:
                raise ValueError("line %d: the entry before has no class line" % no)
            cur = [comments, line[2:], [], None]
            comments = []
        elif line.startswith("= "):
            if cur is None:
                raise ValueError("line %d: a class line without an expression" % no)
            cur[3] = line[2:]
            entries.append(tuple(cur))
            cur = None
        elif line == "":
            if cur is None and not entries and comments:
                # the comment block at the top ends with an empty line
                head, comments = comments, []
        elif cur is None:
            raise ValueError("line %d: a result line without an expression" % no)
        else:
            cur[2].append(line)
    if cur is not None or comments:
        raise ValueError("the file ends inside an entry")
    seen = set()
    for _, expr, _, _ in entries:
        if expr in seen:
            raise ValueError("twice in the list: " + expr)
        seen.add(expr)
    return head, entries


def save_regress(head, entries, path=None):
    out = list(head) + [""]
    for comments, expr, saxon, cls in entries:
        out += list(comments) + ["# " + expr] + list(saxon) + ["= " + cls, ""]
    with open(path or REGRESS, "w", encoding="utf-8", newline="\n") as f:
        f.write("\n".join(out[:-1]) + "\n")


def regress_classes(exe, doc, exprs, saxon_raw):
    """The class of each expression today ("equal", "known CATEGORY" or a
    class of kind_of), our results, Saxon's results and the exit codes
    of the helper that are not 0."""
    known = load_known()
    raw, codes = run_ours(exe, exprs, doc)
    ours = [norm_ours(r or ["crash"]) for r in raw]
    saxon = [norm_saxon(r) for r in saxon_raw]
    cache = {}

    def confirm(operand):
        if operand not in cache:
            r, c = run_ours(exe, [operand], doc)
            cache[operand] = norm_ours(r[0] or ["crash"]) if c == [0] else ["crash"]
        return cache[operand]

    classes = []
    for e, o, s in zip(exprs, ours, saxon):
        kind = compare(o, s)
        if kind not in ("equal", "crash", "saxon-internal"):
            cat = known_category(known, e, o, s, confirm)
            if cat:
                kind = "known " + cat
        classes.append(kind)
    return classes, ours, saxon, [c for c in codes if c != 0]


def regress(args):
    """--regress: the expressions of the regression list with the helper,
    compared with Saxon's results stored there (no Java); the class of
    each must be the stored one. --regress-update: Saxon's results and
    the classes written anew (with Java)."""
    global RUN
    try:
        head, entries = load_regress()
    except ValueError as e:
        sys.exit("%s: %s" % (REGRESS, e))
    if not entries:
        sys.exit("%s: no entries" % REGRESS)
    RUN = os.path.join(WORK, "regress")
    os.makedirs(RUN, exist_ok=True)
    doc = os.path.join(RUN, "doc.xml")
    with open(doc, "w", encoding="utf-8", newline="\n") as f:
        f.write(DOCUMENT)
    exprs = [e[1] for e in entries]
    if args.regress_update:
        saxonjar.check(args.jar)
        saxon_raw = run_saxon(args, compile_oracle(args), exprs, doc, raw=True)
    else:
        saxon_raw = [e[2] for e in entries]
    try:
        classes, ours, saxon, bad_exit = regress_classes(args.exe, doc, exprs, saxon_raw)
    except ValueError as e:
        sys.exit("%s: %s" % (REGRESS, e))
    if args.regress_update:
        crashed = [e for e, c in zip(exprs, classes) if c == "crash"]
        if crashed or bad_exit:
            sys.exit("not written: the helper crashed (%d expressions, exit codes %s)" % (len(crashed), bad_exit))
        changed = sum(1 for e, r, c in zip(entries, saxon_raw, classes) if e[2] != r or e[3] != c)
        save_regress(head, [(e[0], e[1], r, c) for e, r, c in zip(entries, saxon_raw, classes)])
        print("regression list: %d entries written, %d changed" % (len(entries), changed))
        return 0
    wrong = 0
    for e, c, o, s in zip(entries, classes, ours, saxon):
        if c != e[3]:
            wrong += 1
            print("%s (was %s): %s\n  ours:  %s\n  saxon: %s" % (c, e[3], e[1], " | ".join(o) or "()",
                                                               " | ".join(s) or "()"))
    print("regression list: %d entries, %d with another class than stored" % (len(entries), wrong))
    if bad_exit:
        print("FAILED: the helper ended with exit code %s" % ", ".join(str(c) for c in sorted(set(bad_exit))))
    return 1 if wrong or bad_exit else 0


def compile_oracle(args):
    """The oracle's classes in build/fuzz-xpath/classes, compiled again
    when XPathOracle.java is newer: into a folder of this process first,
    then moved in (XPathOracle.class, the stamp, last), so that runs
    started at the same time never write into each other's class files."""
    classes = os.path.join(WORK, "classes")
    javac = os.path.join(os.path.dirname(args.java), "javac" + (".exe" if args.java.endswith(".exe") else ""))
    src = os.path.join(ROOT, "tools", "XPathOracle.java")
    stamp = os.path.join(classes, "XPathOracle.class")
    if not os.path.isfile(stamp) or os.path.getmtime(stamp) < os.path.getmtime(src):
        os.makedirs(classes, exist_ok=True)
        tmp = tempfile.mkdtemp(prefix="classes-", dir=WORK)
        try:
            subprocess.run([javac, "-cp", args.jar, "-d", tmp, src], check=True)
            names = sorted(os.listdir(tmp), key=lambda n: n == "XPathOracle.class")
            for name in names:
                os.replace(os.path.join(tmp, name), os.path.join(classes, name))
        finally:
            shutil.rmtree(tmp, ignore_errors=True)
    return classes


def run_seeds(args, seeds):
    """Every seed in a process of its own (this script with --seed), all
    at once; the summary lines of each, exit code 1 if one fails."""
    compile_oracle(args)
    procs = []
    for seed in seeds:
        cmd = [sys.executable, os.path.abspath(__file__), "--exe", args.exe, "--java", args.java,
               "--jar", args.jar, "--count", str(args.count), "--batch", str(args.batch), "--seed", str(seed)]
        if args.verbose:
            cmd.append("--verbose")
        log = os.path.join(WORK, "run-%d.log" % seed)
        f = open(log, "w", encoding="utf-8", newline="\n")
        env = dict(os.environ, PYTHONIOENCODING="utf-8")
        procs.append((seed, log, f, subprocess.Popen(cmd, stdout=f, stderr=subprocess.STDOUT, env=env)))
    print("seeds %s: %d expressions each, logs in %s" % (", ".join(str(s) for s in seeds), args.count,
                                                          os.path.join(WORK, "run-SEED.log")), flush=True)
    failed = []
    for seed, log, f, p in procs:
        code = p.wait()
        f.close()
        with open(log, encoding="utf-8", errors="replace") as g:
            lines = [l for l in g.read().split("\n") if l and not l.endswith(" expressions")]
        print("\n=== seed %d (exit code %d) ===" % (seed, code))
        for l in lines[-40:]:
            print("  " + l)
        if code != 0:
            failed.append(seed)
    print()
    if failed:
        print("FAILED: seed %s" % ", ".join(str(s) for s in failed))
        return 1
    print("all %d seeds passed" % len(seeds))
    return 0


def main():
    global RUN
    ap = argparse.ArgumentParser()
    ap.add_argument("--exe")
    ap.add_argument("--java")
    ap.add_argument("--jar")
    ap.add_argument("--count", type=int, default=5000)
    ap.add_argument("--seed", type=int, default=1)
    ap.add_argument("--seeds", help="comma-separated seeds, run as parallel processes (instead of --seed)")
    ap.add_argument("--batch", type=int, default=1000)
    ap.add_argument("--verbose", action="store_true")
    ap.add_argument("--self-test", action="store_true", help="only check the comparison on made-up lines")
    ap.add_argument("--regress", action="store_true",
                    help="check the regression list tests/data/xpath/fuzz-regress.txt (needs only --exe)")
    ap.add_argument("--regress-update", action="store_true",
                    help="write Saxon's results and the classes of the regression list anew")
    args = ap.parse_args()
    if args.self_test:
        return self_test()
    sys.stdout.reconfigure(encoding="utf-8", errors="backslashreplace")
    if args.regress and not args.regress_update:
        if not args.exe:
            ap.error("--regress needs --exe")
        args.exe = os.path.abspath(args.exe)
        os.makedirs(WORK, exist_ok=True)
        return regress(args)
    if not (args.exe and args.java and args.jar):
        ap.error("--exe, --java and --jar are required")
    args.exe = os.path.abspath(args.exe)
    if args.regress_update:
        os.makedirs(WORK, exist_ok=True)
        return regress(args)
    defines = os.path.splitext(args.exe)[0] + ".defines"
    if not os.path.isfile(defines) or "LANDRIXXML_CHECK_SIGNATURES" not in open(defines).read().split():
        sys.exit("%s was not built with -Define LANDRIXXML_CHECK_SIGNATURES (see %s)"
                 % (args.exe, os.path.basename(defines)))
    saxonjar.check(args.jar)
    os.makedirs(WORK, exist_ok=True)
    if args.seeds is not None:
        try:
            seeds = [int(x) for x in args.seeds.split(",") if x.strip()]
        except ValueError:
            ap.error("--seeds: comma-separated integers expected")
        if not seeds or len(set(seeds)) != len(seeds):
            ap.error("--seeds: one or more different seeds expected")
        return run_seeds(args, seeds)
    classes = compile_oracle(args)
    RUN = os.path.join(WORK, "seed-%d" % args.seed)
    os.makedirs(RUN, exist_ok=True)
    doc = os.path.join(RUN, "doc.xml")
    with open(doc, "w", encoding="utf-8", newline="\n") as f:
        f.write(DOCUMENT)
    known = load_known()
    rnd = random.Random(args.seed)
    exprs, seen = [], set()
    while len(exprs) < args.count:
        e = expression(rnd)
        if e not in seen:
            seen.add(e)
            exprs.append(e)
    by_kind, explained, same, bad_exit = {}, {}, 0, []
    for start in range(0, len(exprs), args.batch):
        part = exprs[start:start + args.batch]
        raw, codes = run_ours(args.exe, part, doc)
        bad_exit += [c for c in codes if c != 0]
        ours = [norm_ours(r or ["crash"]) for r in raw]
        sax = run_saxon(args, classes, part, doc)
        cache = {}

        def confirm(operand):
            """our result for the operand of an instance-of test alone"""
            if operand not in cache:
                r, c = run_ours(args.exe, [operand], doc)
                cache[operand] = norm_ours(r[0] or ["crash"]) if c == [0] else ["crash"]
            return cache[operand]

        for e, o, s in zip(part, ours, sax):
            kind = compare(o, s)
            if kind == "equal":
                same += 1
                continue
            cat = None
            if kind not in ("crash", "saxon-internal"):
                cat = known_category(known, e, o, s, confirm)
            if cat:
                explained.setdefault(cat, []).append((e, o, s))
            else:
                by_kind.setdefault(kind, []).append((e, o, s))
        print("%d / %d expressions" % (min(start + args.batch, len(exprs)), len(exprs)), flush=True)
    out = os.path.join(WORK, "findings-%d.txt" % args.seed)
    with open(out, "w", encoding="utf-8", newline="\n") as f:
        f.write("seed %d, %d expressions\n" % (args.seed, len(exprs)))
        groups = [(k, by_kind.get(k, [])) for k in KINDS] + [("known " + c, l) for c, l in sorted(explained.items())]
        for kind, items in groups:
            for e, o, s in items:
                f.write("\n%s: %s\n  ours:  %s\n  saxon: %s\n" % (kind, e, " | ".join(o) or "()",
                                                                 " | ".join(s) or "()"))
    n = len(exprs)
    count = dict((k, len(by_kind.get(k, []))) for k in KINDS)
    print("%d equal; known: %s" % (same, ", ".join("%s %d" % (c, len(l)) for c, l in sorted(explained.items()))
                                   or "none"))
    print("differences: " + ", ".join("%s %d" % (k, count[k]) for k in KINDS))
    print("details: " + out)
    problems = []
    if count["crash"] or count["value"]:
        problems.append("%d crash, %d value" % (count["crash"], count["value"]))
    if count["ours-error"] > MAX_OURS_ERROR * n:
        problems.append("errors only the evaluator raises: %d (more than %g %%)" % (count["ours-error"],
                                                                                   MAX_OURS_ERROR * 100))
    if count["saxon-internal"] > MAX_SAXON_INTERNAL * n:
        problems.append("expressions Saxon cannot evaluate: %d (more than %g %%)" % (count["saxon-internal"],
                                                                                    MAX_SAXON_INTERNAL * 100))
    if same < MIN_EQUAL * n:
        problems.append("only %d equal (less than %g %%)" % (same, MIN_EQUAL * 100))
    if bad_exit:
        problems.append("the helper ended with exit code %s" % ", ".join(str(c) for c in sorted(set(
            str(x) for x in bad_exit))))
    if args.verbose:
        for k in FAILING:
            for e, o, s in by_kind.get(k, [])[:20]:
                print(k + ":", e, "\n  ours: ", " | ".join(o), "\n  saxon:", " | ".join(s))
    if problems:
        print("FAILED: " + "; ".join(problems))
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
