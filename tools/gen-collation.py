#!/usr/bin/env python3
"""Generate source/LandrixXmlCollationData.inc, the tables of
LandrixXmlCollation: the order in which the collators of java.text (the
Java runtime of tests/data/xerces-oracle.txt) sort strings, for the root
collator and the languages in LANGUAGES, and tests/data/collation, words
in this order for the unit test.

  python tools/gen-collation.py --java PATH/java.exe [--check] [--pairs N]

tools/CollationOracle.java asks the running collators through their
public interface which collation elements each character and character
sequence has. The tables hold numbers of our own: the primary, secondary
and tertiary weights are the ranks 1, 2, ... of the distinct weights in
their order, one numbering for all languages. The numbering is found by
merging the orders of the languages (Ranks). The secondary (and
tertiary) weights of elements without a primary weight, the accents and
punctuation such as the hyphen, rank after those of the letters.

A sort key made from these tables is the primary weights, 0, the
secondary weights, 0, the tertiary weights (LandrixXmlCollation). The
script makes the same keys and compares the order they give with
compare() of the collators for the words below and for random strings
(--pairs per language, default 40000); it stops if one pair differs.
Left out are strings in which an element without any weight (control
characters, U+200C, in Croatian also U+030C) stands next to an accent or
another element without a primary weight: there compare() can contradict
the collation keys of java.text, and these tables follow the keys (which
the script checks for them).

--check writes nothing and fails if a file would change.
"""

import argparse
import bisect
import os
import random
import re
import subprocess
import sys
import tempfile

import xercesjdk

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "source", "LandrixXmlCollationData.inc")
DATA = os.path.join(ROOT, "tests", "data", "collation")
ORACLE = os.path.join(ROOT, "tools", "CollationOracle.java")

LANGUAGES = ["root", "cs", "da", "es", "hr", "hu", "pl", "sk", "sv", "tr"]
# characters below this have a direct index in the root table
# (LandrixXmlCollatorDirect)
DIRECT = 0x180

COMMON = """
Müller Mueller Muller müller MÜLLER Mutter Muhler Muster
Straße Strasse strasse STRASSE Straßen Strassen Strasser Strand
Ärger ärger Arger Aerger Ober ober Öl Oel öl Zebra zebra Übel Uebel übel Ufer
co-op coop co|op CO-OP Co-op de|luge deluge de-luge de|Luge deLuge
A a B b Z z 1 10 2 02 100 -1 +1 1,5 1.5 $1 €1 §1 %
Haus Hausbau Haus|bau Haus-bau Hausbau2 Haus|2 Haus|10
cote côte coté côté Cote Élan élan elan naïve naive façade facade
Łódź Lodz Þór Thor Ørsted Orsted Œuvre Oeuvre Čapek Capek
(a) [a] {a} "a" 'a' a/b a_b a.b a:b a;b a!b a?b a&b a@b a#b a*b a=b a<b a>b
Анна Борис ανα Ωμέγα 東京 京都 😀 😁 a😀 …
""".split()

WORDS = {
    "root": "äa az ae ÿ yz ñu nz œz of ſs İzmir Izmir ızgara",
    "cs": "cena Cena čas Čas cukr cyklus chata Chata CHATA cHata hrad ihned duha ruka řeka Řeka ryba sůl "
          "šest Šest sýr zub žena Žena zvon cz ch d h i cC cH Ch CH",
    "da": "Aabenraa aabenraa Ålborg ålborg Aalborg AALBORG aAlborg Abel æble Æble zoo øl Øl ø ö Ö ä Ä å Å "
          "az yt üt Üt þ ð đ dz oe ae Azz ẞ é É ő ű",
    "es": "nada Nada ñandú Ñandú nube niño nino ninguno oso llama luz loma chico cuna dedo cz lz nz",
    "hr": "cvijet čamac ćup Čamac Ćup dan džep Džep DŽEP dZep đak Đak dom lopta ljeto Ljeto LJETO lZ more noga "
          "njegov Njegov NJEGOV oko sat šator Šator zub žaba Žaba dž ǆ ǉ ǌ dz lj nj",
    "hu": "cukor csak Csak CSAK dal gáz gyár Gyár GYÁR hal lap lyuk Lyuk nap nyak oda ó öl Öl ő ő Ő orr szép "
          "Szép SZÉP sor zug zseb Zseb út üt Üt űr Űr ur cz gz lz sz zs dz dzs ty tz",
    "pl": "ar ątek Ątek az bar cena ćma Ćma czas elf ęsi Ęsi las łza Łza lz noc ńoc Ń ołtarz ósmy Ósmy "
          "syn świt Świt szum zero źle Źle żaba Żaba zz oz",
    "sk": "auto äno Äno bar cena čas Čas chlieb Chlieb CHLIEB hrad ihla dom ďalej ľad list ĺ obed ôsmy Ôsmy "
          "pes ryba ŕ ř sad šaty Šaty zub žena Žena ž az oz cz",
    "sv": "ande ål Ål ärende Ärende öga Öga zoo yta über Über ue valp Wera vete Ő ű ø Ø æ Æ þ ð đ az "
          "A O å ä ö Å Ä Ö",
    "tr": "cam çam Çam dam gaz ğ Ğ göz hal ılık Ilık ILIK ırmak ilk İlk İLK iz ız kar on ön Ön öz sal "
          "şal Şal tuz ün Ün uz",
}


def ask(java, *args):
    p = subprocess.run([java, "-Xmx1g", "-XX:+UseSerialGC", ORACLE] + list(args), check=True, capture_output=True,
                       encoding="ascii")
    return p.stdout.splitlines()


def read_elements(lines):
    """language -> {character sequence: [(primary, secondary, tertiary)]}"""
    tables = {}
    table = None
    for line in lines:
        f = line.split()
        if f[0] == "L":
            table = tables[f[1]] = {}
            continue
        i = f.index(":")
        table["".join(chr(int(x, 16)) for x in f[1:i])] = [tuple(int(n) for n in x.split(".")) for x in f[i + 1:]]
    return tables


class Ranks:
    """One numbering 1, 2, ... for the weights of one level of every
    language, which keeps the order of each. Two weights of the root and
    of a language are taken as the same where they are weights of the
    same element of the same character and that keeps the order (the
    longest such list); the other weights of a language get numbers of
    their own between them. That only decides how small the tables are:
    any numbering in the order of a language is right for it."""

    def __init__(self, tables, weight):
        self.weight = weight
        used = {}
        for lang, table in tables.items():
            used[lang] = sorted({weight(e) for v in table.values() for e in v} - {None})
        root = used["root"]
        # the place of a weight in the numbering: after the N-th root
        # weight, then by language and order
        places = {("root", w): (i, 0, 0) for i, w in enumerate(root)}
        for number, lang in enumerate(used):
            if lang == "root":
                continue
            votes = {}
            for text, elements in tables[lang].items():
                other = tables["root"].get(text)
                if len(text) == 1 and other is not None and len(other) == len(elements):
                    for a, b in zip(elements, other):
                        if weight(a) is not None and weight(b) is not None:
                            key = (weight(a), weight(b))
                            votes[key] = votes.get(key, 0) + 1
            same = self.longest([(root.index(b), a, n) for (a, b), n in votes.items()])
            place = -1
            for i, w in enumerate(used[lang]):
                if w in same:
                    place = same[w]
                    places[(lang, w)] = (place, 0, 0)
                else:
                    places[(lang, w)] = (place, number, i + 1)
        order = sorted(set(places.values()))
        self.count = len(order)
        self.rank = {k: bisect.bisect_left(order, v) + 1 for k, v in places.items()}
        for lang in used:
            ranks = [self.rank[(lang, w)] for w in used[lang]]
            assert all(a < b for a, b in zip(ranks, ranks[1:])), lang

    @staticmethod
    def longest(pairs):
        """The rising list of (root place, weight, votes) with the most
        votes, as weight -> root place."""
        pairs.sort()
        best = []
        for i, (b, a, n) in enumerate(pairs):
            total, before = n, -1
            for j in range(i):
                if pairs[j][0] < b and pairs[j][1] < a and best[j][0] + n > total:
                    total, before = best[j][0] + n, j
            best.append((total, before))
        i = max(range(len(best)), key=lambda k: best[k][0])
        same = {}
        while i >= 0:
            same[pairs[i][1]] = pairs[i][0]
            i = best[i][1]
        return same

    def of(self, lang, element):
        w = self.weight(element)
        return 0 if w is None else self.rank[(lang, w)]


# elements without a primary weight rank after the others; 0: no weight
def primary(e):
    return e[0] or None


def secondary(e):
    return (0, e[1]) if e[0] else (1, e[1]) if e[1] else None


def tertiary(e):
    return (0, e[2]) if e[0] else (1, e[2]) if e[2] else None


class Model:
    """The sort keys as LandrixXmlCollation makes them."""

    def __init__(self, tables, unmapped):
        self.tables, self.unmapped = tables, unmapped
        self.longest = {lang: max(len(k) for k in t) for lang, t in tables.items()}

    def lists(self, lang, s):
        """(character, elements) of the parts of s; None: unmapped"""
        table = self.tables[lang]
        i = 0
        while i < len(s):
            for n in range(min(self.longest[lang], len(s) - i), 0, -1):
                e = table.get(s[i:i + n])
                if e is not None:
                    break
            yield s[i], e
            i += n

    def contradictory(self, lang, s):
        """an element without any weight next to one without a primary
        weight (a model of the elements as they were measured)"""
        elements = []
        for _, e in self.lists(lang, s):
            elements += [(1, 0, 0)] if e is None else e
        return any((a == (0, 0, 0) and b[0] == 0) or (b == (0, 0, 0) and a[0] == 0)
                   for a, b in zip(elements, elements[1:]))

    def key(self, lang, s):
        p, q, r = bytearray(), bytearray(), bytearray()
        for ch, e in self.lists(lang, s):
            if e is None:
                # secondary and tertiary weight 1, below every accent:
                # with the same primary weights there is an unmapped
                # character too, so no other weight is compared with it
                p.append(self.unmapped)
                p += ch.encode("utf-16-be")
                q.append(1)
                r.append(1)
            else:
                for a, b, c in e:
                    if a:
                        p.append(a)
                    if b:
                        q.append(b)
                    if c:
                        r.append(c)
        return bytes(p) + b"\0" + bytes(q) + b"\0" + bytes(r)


def words(lang):
    w = COMMON + WORDS[lang].split() + (WORDS["root"].split() if lang != "root" else [])
    w = [x.replace("|", " ") for x in w]
    # the letters of the language and its neighbours, with combining marks too
    special = sorted({c for x in w for c in x if ord(c) > 0x7F and c.isalpha()})
    w += [y for c in special for y in (c, c + "a", "a" + c)]
    w += ["a\u0308", "A\u0308", "o\u0308", "n\u0303", "c\u030c", "u\u0301", "e\u0301a", "a\u030a", "a\u0301b", "a\u0308\u0304"]
    return list(dict.fromkeys(w))


def random_pairs(lang, table, count):
    rnd = random.Random("collation " + lang)
    special = sorted({c for x in words(lang) for c in x})
    mapped = sorted({c for k in table for c in k if ord(c) >= 32 and not 0x7F <= ord(c) < 0xA0})
    sequences = sorted(k for k in table if len(k) > 1)
    ascii_letters = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ"

    def one(kind):
        if kind == 0:
            pool = [rnd.choice(ascii_letters) for _ in range(4)] + [rnd.choice(sequences)]
            return "".join(rnd.choice(pool) for _ in range(rnd.randint(1, 8)))
        if kind == 1:
            return "".join(rnd.choice(special) for _ in range(rnd.randint(1, 6)))
        if kind == 2:
            return "".join(rnd.choice(mapped) if rnd.random() < 0.7 else rnd.choice(sequences)
                           for _ in range(rnd.randint(1, 6)))
        return "".join(chr(rnd.choice((rnd.randint(0xA0, 0xD7FF), rnd.randint(0xE000, 0xFFFD),
                                       rnd.randint(0x10000, 0x1FFFF), rnd.randint(0x20, 0x7E))))
                       for _ in range(rnd.randint(1, 4)))

    def change(s):
        i = rnd.randrange(len(s))
        k = rnd.randrange(5)
        if k == 0:
            return s[:i] + s[i].swapcase() + s[i + 1:]
        if k == 1:
            return s[:i] + rnd.choice("-' \u0301\u0308\u030c") + s[i:]
        if k == 2:
            return s[:i] + rnd.choice(special) + s[i + 1:]
        if k == 3:
            return s[:i] + s[i + 1:]
        return s + rnd.choice(special)

    result = []
    while len(result) < count:
        a = one(rnd.randrange(4))
        result.append((a, change(a) if rnd.random() < 0.6 else one(rnd.randrange(4))))
    return result


def hex16(s):
    return s.encode("utf-16-be").hex().upper()


def compare(java, jobs):
    """(what compare() gives, what the collation keys give) of the
    collators for (language, a, b)."""
    fd, path = tempfile.mkstemp(suffix=".txt")
    try:
        with os.fdopen(fd, "w", encoding="ascii", newline="\n") as f:
            for lang, a, b in jobs:
                f.write("%s %s %s\n" % (lang, hex16(a), hex16(b)))
        return [tuple(int(n) for n in x.split()) for x in ask(java, "compare", path)]
    finally:
        os.unlink(path)


def verify(java, model, raw, pairs):
    jobs = []
    for lang in LANGUAGES:
        w = words(lang)
        rnd = random.Random(lang)
        jobs += [(lang, a, b) for a in w for b in rnd.sample(w, 60)]
        jobs += [(lang, a, b) for a, b in random_pairs(lang, model.tables[lang], pairs)]
    bad = left = 0
    for (lang, a, b), (order, keys) in zip(jobs, compare(java, jobs), strict=True):
        want = order
        if raw.contradictory(lang, a) or raw.contradictory(lang, b):
            left += 1
            want = keys
        x, y = model.key(lang, a), model.key(lang, b)
        if (x > y) - (x < y) != want:
            bad += 1
            if bad <= 10:
                print("%s: %s %s: java.text gives %d" % (lang, ascii(a), ascii(b), want))
    print("%d pairs compared with java.text (%d of them by the collation keys), %d differ" % (len(jobs), left, bad))
    if bad:
        sys.exit(1)


def make_source(tables, counts, others):
    """The text of the .inc file; tables hold the ranks."""
    lines = ["{ LandrixXml - dependency-free XML library for Delphi and Free Pascal.", "",
             "  Copyright (c) 2026 Landrix Software",
             "  Licensed under the MIT License. See the LICENSE file in the project root",
             "  or https://opensource.org/licenses/MIT for the full license text.", "",
             "  GENERATED by tools/gen-collation.py - do not edit.", "",
             "  The order of strings in the languages of LandrixXmlCollation, measured",
             "  from the collators of java.text through their public interface (the",
             "  Java runtime of tests/data/xerces-oracle.txt); the weights are ranks of",
             "  our own. }", "", "const"]
    size = [0]

    def array(name, count_name, kind, items, per_line, hexa=False):
        size[0] += len(items) * {"Byte": 1, "Word": 2}[kind]
        text = [("$%04X" % x) if hexa else str(x) for x in items]
        lines.append("  %s = %d;" % (count_name, len(items)))
        lines.append("  %s: array[0..%s - 1] of %s = (" % (name, count_name, kind))
        for i in range(0, len(text), per_line):
            lines.append("    " + ", ".join(text[i:i + per_line]) + ("," if i + per_line < len(text) else ");"))

    # the element lists, each once; list 0: a character without elements
    # of its own
    lists = {None: 0}
    pool = []
    starts = [0]

    def number(elements):
        key = None if elements is None else tuple(elements)
        if key not in lists:
            lists[key] = len(lists)
            pool.extend(key)
            starts.append(len(pool))
        return lists[key]

    starts.append(0)
    root = tables["root"]
    chars = sorted({ord(k) for k in root if len(k) == 1} | set(range(DIRECT)))
    root_lists = [number(root.get(chr(c))) for c in chars]
    diff_start, diff_chars, diff_lists = [], [], []
    seq_start, seq, seq_lists = [], [], []
    for lang in LANGUAGES:
        table = tables[lang]
        diff_start.append(len(diff_chars))
        for c in sorted({ord(k) for k in list(table) + list(root) if len(k) == 1}):
            if table.get(chr(c)) != root.get(chr(c)):
                diff_chars.append(c)
                diff_lists.append(number(table.get(chr(c))))
        seq_start.append(len(seq_lists))
        # the longer of two sequences with the same beginning first
        for k in sorted((k for k in table if len(k) > 1), key=lambda k: (k[:2], -len(k), k)):
            assert len(k) <= 3
            # where TLandrixXmlCollator.Key looks for a sequence
            assert ord(k[0]) < DIRECT or 0x300 <= ord(k[0]) < 0x370
            seq.append([ord(c) for c in k] + [0] * (3 - len(k)))
            seq_lists.append(number(table[k]))
    diff_start.append(len(diff_chars))
    seq_start.append(len(seq_lists))
    assert len(starts) == len(lists) + 1 and max(counts) < 255

    lines.append("  { languages with an order of their own; 0 is the root order }")
    lines.append("  CollLanguageCount = %d;" % len(LANGUAGES))
    lines.append("  CollLanguages: array[0..CollLanguageCount - 1] of string = (")
    lines.append("    " + ", ".join("'%s'" % ("" if x == "root" else x) for x in LANGUAGES) + ");")
    lines.append("  { languages with another order than the root one that have no table here }")
    lines.append("  CollOtherLanguages =")
    text = " " + " ".join(others) + " "
    lines.append("    '%s';" % text)
    lines.append("  { the primary weight before a character without elements of its own }")
    lines.append("  CollUnmapped = %d;" % (counts[0] + 1))
    lines.append("")
    lines.append("  { the elements of list I are CollListStart[I] .. CollListStart[I + 1] - 1 (0: no weight")
    lines.append("    on this level); list 0: a character without elements of its own }")
    array("CollListStart", "CollListStartCount", "Word", starts, 16)
    array("CollPrimary", "CollPrimaryCount", "Byte", [e[0] for e in pool], 25)
    array("CollSecondary", "CollSecondaryCount", "Byte", [e[1] for e in pool], 25)
    array("CollTertiary", "CollTertiaryCount", "Byte", [e[2] for e in pool], 25)
    lines.append("")
    lines.append("  { the root order: the characters and their lists }")
    array("CollChars", "CollCharCount", "Word", chars, 14, True)
    array("CollLists", "CollListsCount", "Word", root_lists, 16)
    lines.append("")
    lines.append("  { the characters of language I with other lists than in the root order }")
    array("CollDiffStart", "CollDiffStartCount", "Word", diff_start, 16)
    array("CollDiffChars", "CollDiffCount", "Word", diff_chars, 14, True)
    array("CollDiffLists", "CollDiffListsCount", "Word", diff_lists, 16)
    lines.append("")
    lines.append("  { the character sequences of language I with a list (two characters: the")
    lines.append("    third is 0), a longer one before its beginning }")
    array("CollSeqStart", "CollSeqStartCount", "Word", seq_start, 16)
    array("CollSeqFirst", "CollSeqCount", "Word", [s[0] for s in seq], 14, True)
    array("CollSeqSecond", "CollSeqSecondCount", "Word", [s[1] for s in seq], 14, True)
    array("CollSeqThird", "CollSeqThirdCount", "Word", [s[2] for s in seq], 14, True)
    array("CollSeqLists", "CollSeqListsCount", "Word", seq_lists, 16)
    print("weights: %d primary, %d secondary, %d tertiary; %d characters, %d lists of %d elements, "
          "%d differences, %d sequences: %d bytes" % (counts[0], counts[1], counts[2], len(chars), len(lists),
                                                      len(pool), len(diff_chars), len(seq), size[0]))
    return "\n".join(lines) + "\n"


def make_words(java, model):
    """tests/data/collation/LANGUAGE.txt: the words in order."""
    files = {}
    for lang in LANGUAGES:
        # the same order as the keys, checked with compare() below
        w = sorted(words(lang), key=lambda s: (model.key(lang, s), s))
        signs = [x[0] for x in compare(java, [(lang, a, b) for a, b in zip(w, w[1:])])]
        assert all(x <= 0 for x in signs), lang
        text = "# GENERATED by tools/gen-collation.py: words in the order of java.text\n" \
               "# (%s); < after the word before, = equal to it\n" % ("the root collator" if lang == "root" else lang)
        text += "".join("%s%s\n" % ("=" if s == 0 else "<", x) for s, x in zip([-1] + signs, w))
        files[os.path.join(DATA, lang + ".txt")] = text.encode("utf-8")
    return files


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--java", required=True)
    ap.add_argument("--pairs", type=int, default=40000)
    ap.add_argument("--check", action="store_true")
    args = ap.parse_args()
    xercesjdk.check(args.java)
    raw = read_elements(ask(args.java, "elements", *LANGUAGES))
    others = [line.split()[0] for line in ask(args.java, "languages")]
    missing = [x for x in LANGUAGES[1:] if x not in others]
    if missing:
        sys.exit("in the root order: " + ", ".join(missing))
    others = [x for x in others if x not in LANGUAGES]
    for lang, table in raw.items():
        # the unmapped element is only used where no table entry is
        assert not any(e[0] == 0x7FFF for v in table.values() for e in v), lang
        assert all(k in table for k in map(chr, range(0x20, 0x7F))), lang
    levels = [Ranks(raw, w) for w in (primary, secondary, tertiary)]
    tables = {}
    for lang, table in raw.items():
        tables[lang] = {k: [e for e in (tuple(level.of(lang, x) for level in levels) for x in v) if any(e)]
                        for k, v in table.items()}
    counts = [level.count for level in levels]
    model = Model(tables, counts[0] + 1)
    verify(args.java, model, Model(raw, 0), args.pairs)
    files = {OUT: make_source(tables, counts, others).replace("\n", "\r\n").encode("ascii")}
    files.update(make_words(args.java, model))
    changed = []
    for path, data in sorted(files.items()):
        old = None
        if os.path.exists(path):
            with open(path, "rb") as f:
                old = f.read()
        if old != data:
            changed.append(os.path.relpath(path, ROOT).replace(os.sep, "/"))
            if not args.check:
                os.makedirs(os.path.dirname(path), exist_ok=True)
                with open(path, "wb") as f:
                    f.write(data)
    print("%s: %s" % ("would change" if args.check else "written", ", ".join(changed) or "nothing"))
    if args.check and changed:
        sys.exit(1)


if __name__ == "__main__":
    main()
