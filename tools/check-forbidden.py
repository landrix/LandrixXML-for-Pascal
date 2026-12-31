#!/usr/bin/env python3
"""Check Pascal sources for language features and units that Delphi 6 lacks.

Rules: PLAN.md sections 2.2 to 2.4. Exits with code 1 if any violation is
found, 0 otherwise.

A line may opt out of the identifier checks with the marker comment
``// check-forbidden: allow`` (only for conditional compatibility code, e.g.
``NativeInt`` inside a ``{$IF CompilerVersion >= 20.0}`` branch).

With the default paths it also checks that the deliberate deviations of
the XML Schema validator from the specification are marked: every test
name listed in README.md ("XML Schema: Xerces, not the letter of the
specification") appears after a comment tag "Xerces deviation:" in
source/, and every tagged name is listed there.

Usage: python tools/check-forbidden.py [path ...]
Default paths: source, tests, samples, examples.
"""

import os
import re
import subprocess
import sys

ALLOW_MARKER = "check-forbidden: allow"
EXTENSIONS = (".pas", ".inc", ".dpr", ".lpr")

ALLOWED_UNITS = {"sysutils", "classes", "contnrs"}
# Free Pascal's thread manager on Unix: only a program can install it, so
# it is allowed in programs (a test runner with threads), never in units.
PROGRAM_UNITS = {"cthreads"}
OWN_UNIT_PREFIX = "landrixxml"

FORBIDDEN_IDENTIFIERS = [
    "TStringBuilder", "TEncoding", "TFormatSettings", "PosEx", "CharInSet",
    "RawByteString", "NativeInt", "NativeUInt", "TBytes", "UInt64",
    "UTF8ToString",
]

# (regex on comment-free code, message)
FORBIDDEN_PATTERNS = [
    (r"\bfor\s+(var\s+)?\w+\s+in\b", "for ... in"),
    (r"\bExit\s*\(", "Exit(Value)"),
    (r"\bstrict\s+(private|protected)\b", "strict private/protected"),
    (r"\breference\s+to\b", "anonymous method type (reference to)"),
    (r"(:=|\(|,)\s*(procedure|function)\b", "anonymous method"),
    (r"\b(class|record|type)\s+helper\b", "class/record helper"),
    (r"\bclass\s+operator\b", "operator overloading"),
    (r"^\s*operator\b", "operator overloading"),
    (r"\binline\b", "inline"),
    (r"\bclass\s+var\b", "class var"),
    (r"\bclass\s+(property|const|threadvar)\b", "class property/const"),
    (r"\bclass\s+(sealed|abstract)\b", "class sealed/abstract"),
    (r";\s*(static|final)\s*;", "static/final method directive"),
    (r"\bDefault\s*\(", "Default()"),
    (r"\bvar\s+\w+\s*(:\s*[\w.]+\s*)?:=", "inline variable declaration"),
    (r"\b(generic|specialize)\b", "generics"),
    (r"((?<!:)(?<!xppSaxon )=|<>)\s*(xppXPath31|xppSaxon)\b",
     "comparison with xppXPath31 (compare with xppXPath20, a later profile keeps the 3.1 rules)"),
    (r"\b[A-Za-z_]\w*\s*<\s*[A-Za-z_][\w.]*(\s*,\s*[A-Za-z_][\w.]*)*\s*>", "generics"),
]

# messages of the patterns that are also matched across line breaks (for
# example "Exit" at the end of a line and "(1)" on the next one); the others
# would give false hits there (comparisons, parameter lists, line starts)
MULTILINE_MESSAGES = {
    "for ... in", "Exit(Value)", "strict private/protected",
    "anonymous method type (reference to)", "class/record helper",
    "operator overloading", "class var", "class property/const",
    "class sealed/abstract", "static/final method directive", "Default()",
    "inline variable declaration",
}


class Violation(object):
    def __init__(self, path, line, message):
        self.path = path
        self.line = line
        self.message = message

    def __str__(self):
        return "%s:%d: %s" % (self.path, self.line, self.message)


def strip_comments(text):
    """Return (code, directives).

    code has comments and string literals replaced by spaces (newlines kept,
    so line numbers stay valid). directives is a list of (line, text) for
    every compiler directive {$...}.
    """
    out = []
    directives = []
    i = 0
    n = len(text)
    line = 1

    def blank(s):
        return "".join(c if c == "\n" else " " for c in s)

    while i < n:
        c = text[i]
        if c == "\n":
            line += 1
            out.append(c)
            i += 1
        elif c == "'":
            j = i + 1
            while j < n:
                if text[j] == "'":
                    if j + 1 < n and text[j + 1] == "'":
                        j += 2
                        continue
                    break
                if text[j] == "\n":
                    break
                j += 1
            out.append("'" + " " * (j - i - 1) + "'")
            i = j + 1
        elif text.startswith("//", i):
            j = text.find("\n", i)
            if j < 0:
                j = n
            out.append(" " * (j - i))
            i = j
        elif c == "{":
            j = text.find("}", i)
            if j < 0:
                j = n - 1
            chunk = text[i:j + 1]
            if chunk.startswith("{$"):
                directives.append((line, chunk))
            line += chunk.count("\n")
            out.append(blank(chunk))
            i = j + 1
        elif text.startswith("(*", i):
            j = text.find("*)", i)
            if j < 0:
                j = n - 2
            chunk = text[i:j + 2]
            line += chunk.count("\n")
            out.append(blank(chunk))
            i = j + 2
        else:
            out.append(c)
            i += 1
    return "".join(out), directives


def check_directives(path, directives, violations):
    stack = []
    for line, d in directives:
        m = re.match(r"\{\$(\w+)", d)
        if not m:
            continue
        name = m.group(1).upper()
        if name == "REGION" or name == "ENDREGION":
            violations.append(Violation(path, line, "{$%s}" % name))
        elif name == "IF":
            stack.append(("IF", line))
        elif name in ("IFDEF", "IFNDEF", "IFOPT"):
            stack.append(("IFDEF", line))
        elif name == "ENDIF":
            if not stack:
                violations.append(Violation(path, line, "unbalanced {$ENDIF}"))
            elif stack.pop()[0] == "IF":
                violations.append(Violation(path, line, "{$IF} closed with {$ENDIF}; use {$IFEND}"))
        elif name == "IFEND":
            if not stack:
                violations.append(Violation(path, line, "unbalanced {$IFEND}"))
            elif stack.pop()[0] != "IF":
                violations.append(Violation(path, line, "{$IFDEF} closed with {$IFEND}; use {$ENDIF}"))
    for kind, line in stack:
        if not path.lower().endswith(".inc"):
            violations.append(Violation(path, line, "unclosed {$%s}" % kind))


def check_uses(path, code, violations):
    for m in re.finditer(r"\buses\b(.*?);", code, re.IGNORECASE | re.DOTALL):
        line = code.count("\n", 0, m.start()) + 1
        for item in m.group(1).split(","):
            name = item.strip().split()[0] if item.strip() else ""
            if not name:
                continue
            low = name.lower()
            if "." in name:
                violations.append(Violation(path, line, "qualified unit name: %s" % name))
            elif low in PROGRAM_UNITS and path.lower().endswith((".dpr", ".lpr")):
                continue
            elif low not in ALLOWED_UNITS and not low.startswith(OWN_UNIT_PREFIX):
                violations.append(Violation(path, line, "unit not allowed: %s" % name))


def block_bodies(code, opener):
    """Yield (start, body) for declaration blocks starting with opener regex
    and ending at the matching 'end' (counting nested record/class/object)."""
    tokens = re.compile(r"\b(record|class|object|interface|end|case|try|begin|asm)\b|[A-Za-z_]\w*|.", re.IGNORECASE | re.DOTALL)
    for m in re.finditer(opener, code, re.IGNORECASE):
        depth = 1
        pos = m.end()
        tm = tokens.search(code, pos)
        while tm is not None and depth > 0:
            word = (tm.group(1) or "").lower()
            if word in ("record",):
                depth += 1
            elif word == "class":
                after = code[tm.end():tm.end() + 40]
                if re.match(r"\s*(\(|\b(private|protected|public|published)\b|[A-Za-z_]\w*\s*[:;(])", after) and not re.match(r"\s*(of|function|procedure|constructor|destructor|property|var|operator)\b", after):
                    depth += 1
            elif word == "end":
                depth -= 1
            pos = tm.end()
            if depth == 0:
                break
            tm = tokens.search(code, pos)
        yield m.start(), code[m.end():pos]


def check_blocks(path, code, violations):
    for start, body in block_bodies(code, r"=\s*(packed\s+)?record\b"):
        if re.search(r"\b(procedure|function|constructor|destructor|property|class)\b", body, re.IGNORECASE):
            line = code.count("\n", 0, start) + 1
            violations.append(Violation(path, line, "record with methods"))
    for start, body in block_bodies(code, r"=\s*class\b(?!\s*(of\b|;|\([\w\s,.]*\)\s*;))"):
        # a nested section starts a line ("type" alone, or "const X = ...");
        # "const" as a parameter modifier does not count
        if re.search(r"^\s*(type|const)\s*$|^\s*(type|const)\s+\w+\s*=", body, re.IGNORECASE | re.MULTILINE):
            line = code.count("\n", 0, start) + 1
            violations.append(Violation(path, line, "nested type/const in class"))


def check_file(path, violations):
    with open(path, "rb") as f:
        raw = f.read()
    for idx, b in enumerate(raw):
        if b > 127:
            line = raw.count(b"\n", 0, idx) + 1
            violations.append(Violation(path, line, "non-ASCII byte in source (use #$xx constants)"))
            break
    text = raw.decode("latin-1")
    raw_lines = text.split("\n")
    code, directives = strip_comments(text)
    code_lines = code.split("\n")

    check_directives(path, directives, violations)
    check_uses(path, code, violations)
    check_blocks(path, code, violations)

    ident_re = re.compile(r"\b(%s)\b" % "|".join(FORBIDDEN_IDENTIFIERS), re.IGNORECASE)
    pattern_res = [(re.compile(p, re.IGNORECASE), msg) for p, msg in FORBIDDEN_PATTERNS]
    for no, cl in enumerate(code_lines, 1):
        allowed = ALLOW_MARKER in raw_lines[no - 1]
        if not allowed:
            for m in ident_re.finditer(cl):
                violations.append(Violation(path, no, "forbidden identifier: %s" % m.group(1)))
        for rx, msg in pattern_res:
            if rx.search(cl):
                violations.append(Violation(path, no, msg))
    # the same patterns on the whole code: only matches that span a line
    # break are new, they are reported at the line where they start
    for rx, msg in pattern_res:
        if msg not in MULTILINE_MESSAGES or rx.pattern.startswith("^"):
            continue
        for m in rx.finditer(code):
            if "\n" in m.group(0):
                no = code.count("\n", 0, m.start()) + 1
                violations.append(Violation(path, no, msg))


DEVIATION_SECTION = "### XML Schema: Xerces, not the letter of the specification"
DEVIATION_TAG = re.compile(r"Xerces deviation:\s*((?:[A-Za-z][A-Za-z0-9_]*\s*,\s*)*[A-Za-z][A-Za-z0-9_]*)")
# a parenthesis that holds only test names in backticks, e.g. "(`xv001`, `xv002`)"
NAME_GROUP = re.compile(r"\(((?:\s*(?:ElemDecl\s+)?`[^`]+`\s*,?)+)\)")
TEST_NAME = re.compile(r"^[A-Za-z][A-Za-z0-9_]*$")


def comment_blocks(text):
    """Return (line, text) for every comment; "//" comments on consecutive
    lines form one block. String literals are skipped."""
    blocks = []
    i = 0
    n = len(text)
    line = 1
    last_slash = None  # index in blocks of a "//" block ending on line - 1
    while i < n:
        c = text[i]
        if c == "\n":
            line += 1
            i += 1
        elif c == "'":
            j = i + 1
            while j < n and text[j] != "\n":
                if text[j] == "'":
                    if j + 1 < n and text[j + 1] == "'":
                        j += 2
                        continue
                    break
                j += 1
            i = j + 1
            last_slash = None
        elif text.startswith("//", i):
            j = text.find("\n", i)
            if j < 0:
                j = n
            body = text[i + 2:j]
            if last_slash is not None and blocks[last_slash][2] == line - 1:
                start, prev, _ = blocks[last_slash]
                blocks[last_slash] = (start, prev + " " + body, line)
            else:
                blocks.append((line, body, line))
                last_slash = len(blocks) - 1
            i = j
        elif c == "{" or text.startswith("(*", i):
            close = "}" if c == "{" else "*)"
            j = text.find(close, i)
            if j < 0:
                j = n
            chunk = text[i:j + len(close)]
            blocks.append((line, chunk, -1))
            line += chunk.count("\n")
            i = j + len(close)
            last_slash = None
        else:
            if not c.isspace():
                last_slash = None
            i += 1
    return [(start, body) for start, body, _ in blocks]


def check_deviations(root, violations):
    readme = os.path.join(root, "README.md")
    with open(readme, encoding="utf-8") as f:
        text = f.read()
    start = text.find(DEVIATION_SECTION)
    if start < 0:
        violations.append(Violation(readme, 0, "section %r missing" % DEVIATION_SECTION))
        return
    end = text.find("\n#", start + len(DEVIATION_SECTION))
    section = text[start:end if end >= 0 else len(text)]
    listed = {}
    for m in NAME_GROUP.finditer(section):
        line = text.count("\n", 0, start + m.start()) + 1
        for name in re.findall(r"`([^`]+)`", m.group(1)):
            if TEST_NAME.match(name):
                listed.setdefault(name, line)
    tagged = {}
    for dirpath, dirnames, filenames in os.walk(os.path.join(root, "source")):
        for fn in sorted(filenames):
            if not fn.lower().endswith(EXTENSIONS):
                continue
            path = os.path.join(dirpath, fn)
            with open(path, encoding="latin-1") as f:
                src = f.read()
            for start, body in comment_blocks(src):
                for m in DEVIATION_TAG.finditer(body):
                    line = start + body.count("\n", 0, m.start())
                    for name in re.split(r"\s*,\s*", m.group(1).strip()):
                        tagged.setdefault(name, (path, line))
    for name in sorted(listed):
        if name not in tagged:
            violations.append(Violation(readme, listed[name],
                                        "deviation %s has no \"Xerces deviation:\" tag in source/" % name))
    for name in sorted(tagged):
        if name not in listed:
            path, line = tagged[name]
            violations.append(Violation(path, line, "tagged deviation %s is not listed in README.md" % name))


SAXON_SECTION = "### XSLT: the specification, not Saxon"
# the whole name: a following name character (e.g. "one_typo") fails it
SAXON_TAG = re.compile(r"Saxon difference:\s*([a-z][a-z0-9-]*(?:\s*,\s*[a-z][a-z0-9-]*)*)(?![A-Za-z0-9_-])")
SAXON_MARK = re.compile(r"\(mark\s+`([^`]*)`\)")
SAXON_NAME = re.compile(r"^[a-z][a-z0-9-]*$")
HEADING = re.compile(r"^ {0,3}#{1,6}\s", re.M)


def check_saxon_differences(root, violations):
    """Each entry ("- ...") of the README list of XSLT cases that follow
    the specification instead of Saxon ends with exactly one
    "(mark `name`)", the names are unique, every name has a
    "Saxon difference: name" comment in source/, and every such comment
    is listed."""
    readme = os.path.join(root, "README.md")
    with open(readme, encoding="utf-8") as f:
        text = f.read()
    start = text.find(SAXON_SECTION)
    if start < 0:
        violations.append(Violation(readme, 0, "section %r missing" % SAXON_SECTION))
        return
    body_start = start + len(SAXON_SECTION)
    # the section ends at the next heading of any level, outside code blocks
    end = len(text)
    fence = False
    pos = body_start
    for line in text[body_start:].splitlines(True):
        if line.lstrip().startswith("```"):
            fence = not fence
        elif not fence and HEADING.match(line):
            end = pos
            break
        pos += len(line)
    section = text[body_start:end]
    # list entries: a line starting with "- " up to the next one; code
    # blocks do not count
    entries = []
    fence = False
    line_no = text.count("\n", 0, body_start) + 1
    for line in section.splitlines():
        line_no += 1
        if line.lstrip().startswith("```"):
            fence = not fence
            continue
        if fence:
            continue
        if line.startswith("- "):
            entries.append([line_no - 1, line])
        elif entries and line.startswith("  "):
            entries[-1][1] += " " + line.strip()
    listed = {}
    for line, entry in entries:
        marks = SAXON_MARK.findall(entry)
        if len(marks) != 1 or not entry.rstrip().rstrip(".").endswith(")"):
            violations.append(Violation(readme, line, "XSLT case entry needs exactly one (mark `name`) at its end"))
            continue
        name = marks[0]
        if not SAXON_NAME.match(name):
            violations.append(Violation(readme, line, "invalid XSLT case name %r" % name))
        elif name in listed:
            violations.append(Violation(readme, line, "XSLT case %s is listed twice" % name))
        else:
            listed[name] = line
    tagged = {}
    for dirpath, dirnames, filenames in os.walk(os.path.join(root, "source")):
        for fn in sorted(filenames):
            if not fn.lower().endswith(EXTENSIONS):
                continue
            path = os.path.join(dirpath, fn)
            with open(path, encoding="latin-1") as f:
                src = f.read()
            for bstart, body in comment_blocks(src):
                flat = re.sub(r"\s+", " ", body)
                for m in re.finditer(r"Saxon difference:", flat):
                    t = SAXON_TAG.match(flat, m.start())
                    if not t:
                        violations.append(Violation(path, bstart, "malformed \"Saxon difference:\" mark"))
                        continue
                    for name in re.split(r"\s*,\s*", t.group(1).strip()):
                        tagged.setdefault(name, (path, bstart))
    for name in sorted(listed):
        if name not in tagged:
            violations.append(Violation(readme, listed[name],
                                        "XSLT case %s has no \"Saxon difference:\" mark in source/" % name))
    for name in sorted(tagged):
        if name not in listed:
            path, line = tagged[name]
            violations.append(Violation(path, line, "Saxon difference %s is not listed in README.md" % name))


def check_normalize_version(root, violations):
    """LandrixXmlNormalizeUnicodeVersion must name the version of the
    generated normalization data."""
    unit = os.path.join(root, "source", "LandrixXmlNormalize.pas")
    data = os.path.join(root, "source", "LandrixXmlNormalizeData.inc")
    for path in (unit, data):
        if not os.path.exists(path):
            violations.append(Violation(path, 0, "file missing"))
            return
    with open(unit, encoding="latin-1") as f:
        declared = re.search(r"LandrixXmlNormalizeUnicodeVersion\s*=\s*'([^']*)'", f.read())
    with open(data, encoding="latin-1") as f:
        generated = re.search(r"Unicode normalization data, version (\S+) ", f.read())
    if not declared or not generated:
        violations.append(Violation(unit, 0, "Unicode version of the normalization data not found"))
    elif declared.group(1) != generated.group(1):
        violations.append(Violation(unit, 0, "LandrixXmlNormalizeUnicodeVersion is %s, the data is %s"
                                    % (declared.group(1), generated.group(1))))


def check_signatures(root, violations):
    """The generated signature tables are up to date with their generator,
    overlay and the function table (only when the pinned catalogs were
    downloaded before into build/xpath-signatures/; no network here)."""
    if not all(os.path.exists(os.path.join(root, "build", "xpath-signatures", "function-catalog-%s.xml" % v))
               for v in ("31", "40")):
        print("check-forbidden: signature table not checked (run tools/gen-xpath-signatures.py once)")
        return
    r = subprocess.run([sys.executable, os.path.join(root, "tools", "gen-xpath-signatures.py"), "--check"],
                       capture_output=True, text=True)
    if r.returncode != 0:
        violations.append(Violation(os.path.join(root, "source", "LandrixXmlXPathSignatures.inc"), 0,
                                    (r.stderr or r.stdout).strip()))


def main(argv):
    root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    paths = argv[1:] or [os.path.join(root, d) for d in ("source", "tests", "samples", "examples")]
    files = []
    for p in paths:
        if os.path.isfile(p):
            files.append(p)
        elif os.path.isdir(p):
            for dirpath, dirnames, filenames in os.walk(p):
                dirnames[:] = [d for d in dirnames if d not in ("local", "build", "data")]
                for fn in sorted(filenames):
                    if fn.lower().endswith(EXTENSIONS):
                        files.append(os.path.join(dirpath, fn))
    violations = []
    for f in files:
        check_file(f, violations)
    if not argv[1:]:
        check_deviations(root, violations)
        check_saxon_differences(root, violations)
        check_normalize_version(root, violations)
        check_signatures(root, violations)
    for v in violations:
        print(v)
    print("check-forbidden: %d file(s), %d violation(s)" % (len(files), len(violations)))
    return 1 if violations else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
