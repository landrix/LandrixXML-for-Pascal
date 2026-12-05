"""The normal form of maps and arrays in result lines (shared module).

The QT3 helper (tests/LandrixXmlQt3.dpr, read by tools/run-qt3.py) and
the XPath oracle (tools/XPathOracle.java, read by tools/fuzz-xpath.py)
write a map or an array as one line, "map(*) FORM" or "array(*) FORM"
(FORM escaped like every value of the line, see esc/unesc there):

  item   := atomic | qname | node | func | map | array
  atomic := TYPE ' ' str                    xs:integer "1"
  qname  := 'xs:QName' ' ' name ' ' str     xs:QName "Q{u}a" "p:a"
  node   := 'node' ' ' KIND ' ' name ' ' str
                                            node element "Q{}a" "text"
  func   := 'function(*)' ' ' name ' ' ARITY
                                            function(*) "Q{u}f" 2
  map    := 'map{' [entry (', ' entry)*] '}'
  entry  := item ':' seq                    the key is an atomic item
  array  := 'array[' [seq (', ' seq)*] ']'
  seq    := '(' [item (', ' item)*] ')'
  name   := '-' | str                       '-' for no name
  str    := '"' text, a '"' doubled '"'

TYPE and KIND are written as in the lines of single items (xs:string,
element, ...). The entries of a map are sorted by the UTF-8 bytes of the
form of their keys alone (the insertion order of one engine is not the
order of another), so equal maps give equal forms; members of an array
and items of a sequence keep their order.

Parsed items are the tuples of the result lines: (TYPE, None, value),
("xs:QName", expanded name, value), ("node:KIND", name or "-", value),
("function(*)", name or None, arity), ("map(*)", entries, form) with
entries a list of (key item, list of items), ("array(*)", members, form)
with members a list of lists of items. The reader works without
recursion, so deep nesting cannot exhaust the Python stack.
"""

import re

CONTAINERS = ("map(*)", "array(*)")

# the lexical forms of numbers (ASCII digits only); the integer types
# derived from xs:integer take the form of xs:integer
_DOUBLE = re.compile("(NaN|-?INF|[+-]?([0-9]+([.][0-9]*)?|[.][0-9]+)([eE][+-]?[0-9]+)?)")
_DECIMAL = re.compile("[+-]?([0-9]+([.][0-9]*)?|[.][0-9]+)")
_INTEGER = re.compile("[+-]?[0-9]+")
NUMBER_FORMS = {"xs:double": _DOUBLE, "xs:float": _DOUBLE, "xs:decimal": _DECIMAL}
# the integer types and their ranges (None: no bound)
INTEGER_RANGES = {
    "xs:integer": (None, None), "xs:nonPositiveInteger": (None, 0), "xs:negativeInteger": (None, -1),
    "xs:long": (-2 ** 63, 2 ** 63 - 1), "xs:int": (-2 ** 31, 2 ** 31 - 1), "xs:short": (-2 ** 15, 2 ** 15 - 1),
    "xs:byte": (-128, 127), "xs:nonNegativeInteger": (0, None), "xs:unsignedLong": (0, 2 ** 64 - 1),
    "xs:unsignedInt": (0, 2 ** 32 - 1), "xs:unsignedShort": (0, 65535), "xs:unsignedByte": (0, 255),
    "xs:positiveInteger": (1, None),
}
for _t in INTEGER_RANGES:
    NUMBER_FORMS[_t] = _INTEGER

# an expanded name: Q{uri}local
_EXPANDED_NAME = re.compile("Q[{][^{}]*[}][^{}: " + chr(9) + chr(10) + chr(13) + "]+")

# dates and times: the fields each type needs, checked against the calendar
_ZONE = "(Z|[+-][0-9]{2}:[0-9]{2})"
_YEAR = "(-?(?:[1-9][0-9]{4,}|[0-9]{4}))"
_TIME = "([0-9]{2}):([0-9]{2}):([0-9]{2})([.][0-9]+)?"
TEMPORAL_FORMS = {
    "xs:date": re.compile(_YEAR + "-([0-9]{2})-([0-9]{2})" + _ZONE + "?"),
    "xs:dateTime": re.compile(_YEAR + "-([0-9]{2})-([0-9]{2})T" + _TIME + _ZONE + "?"),
    "xs:dateTimeStamp": re.compile(_YEAR + "-([0-9]{2})-([0-9]{2})T" + _TIME + _ZONE),
    "xs:time": re.compile(_TIME + _ZONE + "?"),
}


def _temporal_ok(t, v):
    """Whether v is a valid value of the date or time type t."""
    m = TEMPORAL_FORMS[t].fullmatch(v)
    if not m:
        return False
    g = m.groups()
    if t == "xs:time":
        hh, mi, ss, frac, zone = g
    else:
        year, month, day = g[0], int(g[1]), int(g[2])
        y = int(year)
        if y == 0 or not 1 <= month <= 12:
            return False
        # which years before 1 are leap years is not decided here: 29
        # February is accepted in each of them
        leap = y < 0 or (y % 4 == 0 and (y % 100 != 0 or y % 400 == 0))
        days = [31, 29 if leap else 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31][month - 1]
        if not 1 <= day <= days:
            return False
        if t == "xs:date":
            zone = g[3]
            hh = mi = ss = "00"
            frac = None
        else:
            hh, mi, ss, frac, zone = g[3:8]
    if int(mi) > 59 or int(ss) > 59:
        return False
    if int(hh) > 24 or (int(hh) == 24 and (mi != "00" or ss != "00" or (frac and frac.strip(".0")))):
        return False
    if zone and zone != "Z":
        zh, zm = int(zone[1:3]), int(zone[4:6])
        if zm > 59 or zh > 14 or (zh == 14 and zm != 0):
            return False
    return True


class TooDeep(ValueError):
    """Maps and arrays nested deeper than the reader was allowed."""


def quote(s):
    return '"' + s.replace('"', '""') + '"'


def _name(n):
    return "-" if n is None or n == "-" else quote(n)


def form(item):
    """The normal form of a parsed item (of a map or array: the form read
    with it, entries sorted)."""
    t, n, v = item
    if t in CONTAINERS:
        return v
    if t.startswith("node:"):
        return "node %s %s %s" % (t[5:], _name(n), quote(v))
    if t == "function(*)":
        return "function(*) %s %s" % (_name(n), v)
    if t == "xs:QName":
        return "xs:QName %s %s" % (_name(n), quote(v))
    return "%s %s" % (t, quote(v))


def is_atomic(item):
    t = item[0]
    return t not in CONTAINERS and t != "function(*)" and not t.startswith("node:")


class _Reader:
    def __init__(self, text):
        self.s = text
        self.p = 0

    def fail(self, what):
        raise ValueError("normal form: %s at %d in %r" % (what, self.p, self.s[:200]))

    def take(self, lit):
        if not self.s.startswith(lit, self.p):
            self.fail("expected %r" % lit)
        self.p += len(lit)

    def peek(self, lit):
        return self.s.startswith(lit, self.p)

    def token(self):
        start = self.p
        while self.p < len(self.s) and self.s[self.p] != " ":
            self.p += 1
        if self.p == start:
            self.fail("expected a token")
        return self.s[start:self.p]

    def string(self):
        self.take('"')
        out = []
        while True:
            q = self.s.find('"', self.p)
            if q < 0:
                self.fail("unterminated string")
            out.append(self.s[self.p:q])
            self.p = q + 1
            if self.peek('"'):
                out.append('"')
                self.p += 1
            else:
                return "".join(out)

    def name(self):
        if self.peek("-"):
            self.p += 1
            return None
        n = self.string()
        if not _EXPANDED_NAME.fullmatch(n):
            self.fail("not an expanded name: %r" % n)
        return n

    def leaf(self):
        t = self.token()
        self.take(" ")
        if t == "node":
            kind = self.token()
            self.take(" ")
            n = self.name()
            self.take(" ")
            return ("node:" + kind, "-" if n is None else n, self.string())
        if t == "function(*)":
            n = self.name()
            self.take(" ")
            start = self.p
            while self.p < len(self.s) and self.s[self.p].isdigit():
                self.p += 1
            if self.p == start:
                self.fail("expected an arity")
            return (t, n, self.s[start:self.p])
        if t == "xs:QName":
            n = self.name()
            self.take(" ")
            return (t, n, self.string())
        if t in CONTAINERS or t.startswith("node:"):
            self.fail("%s written as an atomic value" % t)
        v = self.string()
        rx = NUMBER_FORMS.get(t)
        if rx is not None and not rx.fullmatch(v):
            self.fail("not a number of type %s: %r" % (t, v))
        if t in INTEGER_RANGES:
            low, high = INTEGER_RANGES[t]
            if (low is not None and int(v) < low) or (high is not None and int(v) > high):
                self.fail("out of the range of %s: %r" % (t, v))
        if t in TEMPORAL_FORMS and not _temporal_ok(t, v):
            self.fail("not a value of type %s: %r" % (t, v))
        return (t, None, v)


def parse(text, max_depth=None):
    """The item of a normal form: ValueError if it is not one, TooDeep
    (a ValueError) if maps and arrays are nested deeper than max_depth."""
    r = _Reader(text)
    # frames: ["seq", items, forms], ["array", members, forms],
    # ["map", entries, forms, pending key, its form]
    stack = []
    depth = 0
    want = "item"
    while True:
        # read the next item or sequence, or open a frame
        if want == "seq":
            r.take("(")
            if r.peek(")"):
                r.p += 1
                value = ([], "()")
            else:
                stack.append(["seq", [], []])
                want = "item"
                continue
        elif r.peek("map{") or r.peek("array["):
            kind = "map" if r.peek("map{") else "array"
            r.p += len(kind) + 1
            depth += 1
            if max_depth is not None and depth > max_depth:
                raise TooDeep("maps and arrays nested deeper than %d levels" % max_depth)
            close = "}" if kind == "map" else "]"
            if r.peek(close):
                r.p += 1
                depth -= 1
                f = kind + ("{}" if kind == "map" else "[]")
                value = ((kind + "(*)", [], f), f)
            else:
                stack.append([kind, [], [], None, None] if kind == "map" else [kind, [], []])
                want = "item" if kind == "map" else "seq"
                continue
        else:
            leaf = r.leaf()
            value = (leaf, form(leaf))
        # hand the finished value (an item with its form, or a sequence)
        # to the frames, closing those it completes
        while True:
            if not stack:
                if r.p != len(r.s):
                    r.fail("text after the item")
                return value[0]
            top = stack[-1]
            if top[0] == "seq":
                top[1].append(value[0])
                top[2].append(value[1])
                if r.peek(", "):
                    r.p += 2
                    want = "item"
                    break
                r.take(")")
                stack.pop()
                value = (top[1], "(" + ", ".join(top[2]) + ")")
                continue
            if top[0] == "map" and top[3] is None:
                if not is_atomic(value[0]):
                    r.fail("a map key that is not an atomic value")
                top[3], top[4] = value
                r.take(":")
                want = "seq"
                break
            if top[0] == "map":
                top[1].append((top[3], value[0]))
                top[2].append((top[4], value[1]))
                top[3] = top[4] = None
                if r.peek(", "):
                    r.p += 2
                    want = "item"
                    break
                r.take("}")
                stack.pop()
                depth -= 1
                entries = sorted(top[2], key=lambda e: e[0].encode("utf-8"))
                f = "map{" + ", ".join(k + ":" + s for k, s in entries) + "}"
                value = (("map(*)", top[1], f), f)
                continue
            # array
            top[1].append(value[0])
            top[2].append(value[1])
            if r.peek(", "):
                r.p += 2
                want = "seq"
                break
            r.take("]")
            stack.pop()
            depth -= 1
            f = "array[" + ", ".join(top[2]) + "]"
            value = (("array(*)", top[1], f), f)
            continue


def canonical(text):
    """The form of text with the entries of every map sorted."""
    return form(parse(text))


def self_test():
    """Made-up forms: (text, canonical form or None for an error)."""
    deep = "array[(" * 3000 + ")]" * 3000
    cases = [
        ('xs:integer "1"', 'xs:integer "1"'),
        ('map{}', 'map{}'),
        ('array[]', 'array[]'),
        ('array[()]', 'array[()]'),
        ('map{xs:string "b":(xs:integer "2"), xs:string "a":()}',
         'map{xs:string "a":(), xs:string "b":(xs:integer "2")}'),
        ('array[(xs:string "say ""hi"", (x)"), (node element "Q{}a" "t", node text - "x")]',
         'array[(xs:string "say ""hi"", (x)"), (node element "Q{}a" "t", node text - "x")]'),
        ('map{xs:integer "1":(array[(map{xs:string "z":(), xs:string "y":()})]), '
         'xs:QName "Q{u}a" "p:a":(function(*) - 2, function(*) "Q{u}f" 1)}',
         'map{xs:QName "Q{u}a" "p:a":(function(*) - 2, function(*) "Q{u}f" 1), '
         'xs:integer "1":(array[(map{xs:string "y":(), xs:string "z":()})])}'),
        # sorted by UTF-8 bytes (code points), not UTF-16 units
        ('map{xs:string "' + chr(0x10000) + '":(), xs:string "' + chr(0xff61) + '":()}',
         'map{xs:string "' + chr(0xff61) + '":(), xs:string "' + chr(0x10000) + '":()}'),
        # by the key form alone: "a" before "a""" although ":" sorts after '"'
        ('map{xs:string "a""":(), xs:string "a":()}', 'map{xs:string "a":(), xs:string "a""":()}'),
        (deep, deep),
        ('map{xs:string "a":()', None),
        ('array[(xs:string "a")] x', None),
        ('xs:string "a', None),
        ('function(*) - x', None),
        # a key must be an atomic value
        ('map{array[]:()}', None),
        ('map{map{}:()}', None),
        ('map{node element "Q{}a" "":()}', None),
        ('map{function(*) - 1:()}', None),
        # the types of maps and arrays are not atomic types
        ('array(*) "array[]"', None),
        ('map(*) "map{}"', None),
        # numbers in their lexical forms only
        ('array[(xs:double "1.5E3", xs:float "-INF", xs:decimal ".5", xs:byte "-1")]',
         'array[(xs:double "1.5E3", xs:float "-INF", xs:decimal ".5", xs:byte "-1")]'),
        ('map{xs:decimal "INF":()}', None),
        ('map{xs:double "junk":()}', None),
        ('array[(xs:integer "1.5")]', None),
        ('array[(xs:integer "' + chr(0x661) + '")]', None),
        ('array[(xs:double "1' + chr(10) + '")]', None),
        # the ranges of the integer types
        ('array[(xs:byte "-128", xs:byte "127", xs:unsignedByte "255", xs:positiveInteger "1")]',
         'array[(xs:byte "-128", xs:byte "127", xs:unsignedByte "255", xs:positiveInteger "1")]'),
        ('array[(xs:byte "128")]', None),
        ('array[(xs:unsignedLong "-1")]', None),
        ('array[(xs:negativeInteger "0")]', None),
        # a quoted name is an expanded name; only - is no name
        ('array[(function(*) "-" 1)]', None),
        ('array[(node element "a" "")]', None),
        ('array[(xs:QName "Q{u}p:a" "p:a")]', None),
        ('array[(function(*) - 1, node element "Q{}a" "", xs:QName "Q{u}a" "p:a")]',
         'array[(function(*) - 1, node element "Q{}a" "", xs:QName "Q{u}a" "p:a")]'),
        # dates and times: the fields of the type, the calendar
        ('array[(xs:date "2000-02-29", xs:date "-0001-02-29Z", xs:dateTime "2000-01-01T24:00:00+14:00", '
         'xs:time "23:59:59.5-05:30", xs:dateTimeStamp "2000-01-01T00:00:00Z")]',
         'array[(xs:date "2000-02-29", xs:date "-0001-02-29Z", xs:dateTime "2000-01-01T24:00:00+14:00", '
         'xs:time "23:59:59.5-05:30", xs:dateTimeStamp "2000-01-01T00:00:00Z")]'),
        ('map{xs:dateTime "2000-01-01":()}', None),
        ('map{xs:date "2001-02-29":()}', None),
        ('map{xs:date "1900-02-29":()}', None),
        ('map{xs:date "0000-01-01":()}', None),
        ('map{xs:time "24:00:01":()}', None),
        ('map{xs:time "10:60:00":()}', None),
        ('map{xs:date "2000-01-01+14:01":()}', None),
        ('map{xs:dateTimeStamp "2000-01-01T00:00:00":()}', None),
    ]
    bad = 0
    for text, want in cases:
        try:
            got = canonical(text)
        except ValueError:
            got = None
        if got != want:
            bad += 1
            print("xdmform self-test: %r gives %r, expected %r" % (text[:80], (got or "")[:80], (want or "")[:80]))
    try:
        parse("array[(" * 5 + ")]" * 5, 4)
        bad += 1
        print("xdmform self-test: depth limit not applied")
    except TooDeep:
        pass
    if parse("array[(" * 4 + ")]" * 4, 4)[0] != "array(*)":
        bad += 1
        print("xdmform self-test: depth 4 refused at limit 4")
    return len(cases) + 2, bad
