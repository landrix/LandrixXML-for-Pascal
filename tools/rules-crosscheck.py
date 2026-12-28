#!/usr/bin/env python3
"""Cross-check the XSLT processor with Saxon HE on the rule sets of phive-rules.

github.com/phax/phive-rules collects the business rules of many invoice
and order formats (EN 16931, Peppol, national rules ...) as compiled
Schematron, that is as XSLT, with sample documents. The archive of one
pinned commit is downloaded into the git-ignored tests/data/phive-suite/
and never committed: the modules have different licences, among them the
GPL (see their NOTICE files); they are only run here.

Every stylesheet of a module runs on the sample documents of the same
module whose root element it names (namespace and local name both occur
in the stylesheet; without such a document, those whose namespace
occurs), once with Saxon HE (tools/XsltBatchOracle.java, one
Java process for all) and once with the helper tests/LandrixXmlXsltRun.dpr.
The outputs must be equal byte for byte, and where one ends with an error
the other must end with the same error code. Stylesheets and samples with
the same content count once. At most --samples documents (default 12, 0 for
all) run per stylesheet, spread evenly over the ones that fit; the summary
says how many were left out and which modules have stylesheets without a
document. A rule set that is known not to run (KNOWN) counts as known, not
as a failure, as long as it stops with the error named there.

Usage: python tools/rules-crosscheck.py --java JAVA --jar VALIDATOR_JAR
      [--exe PATH] [--module NAME] [--filter TEXT] [--samples N]
      [--keep-reference] [--jobs N] [--verbose]
Build the helper first, e.g.
  ./tools/build.ps1 fpc322-win64 -Program tests/LandrixXmlXsltRun.dpr -NoRun
--module: only this module (without the prefix "phive-rules-"); --filter:
only stylesheets with TEXT in their path. --keep-reference reuses Saxon's
outputs of an earlier run (build/rules-crosscheck/; only valid with the
same jar). Results per run in build/rules-crosscheck/results.txt. Exit
code: 0 if every output is equal, 1 otherwise or if nothing was compared
(also if every run was one of a known rule set).
"""

import argparse
import concurrent.futures
import hashlib
import os
import re
import shutil
import subprocess
import sys
import tarfile
import time
import urllib.request
import xml.etree.ElementTree as ET
import saxonjar

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
# the drive letter in upper case, as the helper writes it in a document's URI
ROOT = os.path.splitdrive(ROOT)[0].upper() + os.path.splitdrive(ROOT)[1]
WORK = os.path.join(ROOT, "build", "rules-crosscheck")
DATA = os.path.join(ROOT, "tests", "data", "phive-suite")
COMMIT = "119795c22bccc1e2e764bfd9a2c6b9af394cf065"
URL = "https://codeload.github.com/phax/phive-rules/tar.gz/" + COMMIT
# of the names and contents of all files taken from the archive (see
# digest_files); the bytes of the archive itself are not fixed
FILES_SHA256 = "0000c1188760e4b96863c1b2ebfe37b6d15ee1830fa72cd697f0ab350cacf419"
# rule sets that do not run here: the error code and the reason
# (rule_name: (code, reason)); none at present
KNOWN = {}
RUN_TIMEOUT = 300
ORACLE_TIMEOUT = 3600
MEMBER = re.compile(r"^[^/]+/phive-rules-([^/]+)/src/(main|test)/resources/(.+)$")
# what a stylesheet can need: other stylesheets and code lists
MAIN_TYPES = (".xsl", ".xslt", ".xml", ".gc")


def digest_files(folder):
    """SHA-256 over the sorted relative names and contents of a folder."""
    names = []
    for base, _, files in os.walk(folder):
        for name in files:
            path = os.path.join(base, name)
            names.append((os.path.relpath(path, folder).replace(os.sep, "/"), path))
    h = hashlib.sha256()
    for name, path in sorted(names):
        with open(path, "rb") as f:
            h.update(("%s %s\n" % (name, hashlib.sha256(f.read()).hexdigest())).encode("utf-8"))
    return h.hexdigest()


def fetch():
    """The files of the pinned commit: DATA/MODULE/rules/... (the resources
    of the module) and DATA/MODULE/samples/... (the XML files of its test
    resources)."""
    stamp = os.path.join(DATA, ".sha256")
    want = "%s %s" % (COMMIT, FILES_SHA256)
    if os.path.exists(stamp):
        with open(stamp) as f:
            if f.read().strip() == want:
                return
    part = DATA + ".part"
    for folder in (DATA, part):
        if os.path.exists(folder):
            shutil.rmtree(folder)
    print("downloading", URL)
    request = urllib.request.Request(URL, headers={"User-Agent": "rules-crosscheck"})
    with urllib.request.urlopen(request, timeout=600) as response:
        with tarfile.open(fileobj=response, mode="r|gz") as tar:
            for member in tar:
                m = MEMBER.match(member.name)
                if not m or not member.isfile():
                    continue
                module, side, name = m.groups()
                lower = name.lower()
                if side == "main" and not lower.endswith(MAIN_TYPES):
                    continue
                if side == "test" and not lower.endswith(".xml"):
                    continue
                parts = name.split("/")
                if ".." in parts or ":" in name or chr(92) in name:
                    sys.exit("unexpected archive member: " + member.name)
                if parts[0] == "external":
                    parts = parts[1:]
                path = os.path.join(part, module, "rules" if side == "main" else "samples", *parts)
                os.makedirs(os.path.dirname(path), exist_ok=True)
                with open(path, "wb") as f:
                    shutil.copyfileobj(tar.extractfile(member), f)
    got = digest_files(part)
    if got != FILES_SHA256:
        sys.exit("the files of %s have SHA-256 %s, expected %s" % (URL, got, FILES_SHA256))
    os.rename(part, DATA)
    with open(stamp, "w") as f:
        f.write(want + "\n")


def tree_files(folder, types):
    result = []
    for base, _, files in os.walk(folder):
        result += [os.path.join(base, f) for f in files if f.lower().endswith(types)]
    return sorted(result)


def rule_name(path):
    """The path of a file relative to DATA, with "/"."""
    return os.path.relpath(path, DATA).replace(os.sep, "/")


def unique(paths):
    """The paths without those whose content came before."""
    seen, result = set(), []
    for path in paths:
        with open(path, "rb") as f:
            h = hashlib.sha256(f.read()).digest()
        if h not in seen:
            seen.add(h)
            result.append(path)
    return result


def root_name(doc):
    """(namespace, local name) of the root element, None if the document
    breaks before it."""
    try:
        for _, element in ET.iterparse(doc, events=("start",)):
            uri, _, local = element.tag.rpartition("}")
            return uri[1:], local
    except ET.ParseError:
        pass
    return None


def spread(items, count):
    """count of the items, evenly spaced (all of them for count 0)."""
    if count == 0 or len(items) <= count:
        return items
    return [items[i * len(items) // count] for i in range(count)]


def ascii_copy(doc):
    """doc, or a copy of it if its path is not ASCII: the helper gets its
    arguments in the ANSI code page."""
    if doc.isascii():
        return doc
    name = os.path.basename(doc).encode("ascii", "replace").decode("ascii").replace("?", "_")
    path = os.path.join(WORK, "copies", hashlib.sha256(rule_name(doc).encode("utf-8")).hexdigest()[:12], name)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    shutil.copyfile(doc, path)
    return path


def make_jobs(args):
    """(stylesheet, document, output without extension) of every run."""
    jobs, left_out, without = [], 0, {}
    for module in sorted(os.listdir(DATA)):
        folder = os.path.join(DATA, module)
        if not os.path.isdir(folder) or args.module not in ("", module):
            continue
        # filtered first: of equal files the one the filter names stays
        sheets = unique([s for s in tree_files(os.path.join(folder, "rules"), (".xsl", ".xslt"))
                         if args.filter in rule_name(s)])
        if not sheets:
            continue
        docs = unique(tree_files(os.path.join(folder, "samples"), (".xml",)))
        # rule-source: the Schematron sources and code lists of the rules
        docs = [(d, root_name(d)) for d in docs if "/samples/rule-source/" not in rule_name(d)]
        for sheet in sheets:
            with open(sheet, encoding="utf-8", errors="replace") as f:
                text = f.read()
            words = set(re.findall(r"[\w.-]+", text))
            fits = [d for d, name in docs if name and name[1] in words and name[0] in text]
            if not fits:
                # rules on elements below the root only
                fits = [d for d, name in docs if name and name[0] and name[0] in text]
            if not fits:
                without[module] = without.get(module, 0) + 1
                continue
            chosen = spread(fits, args.samples)
            left_out += len(fits) - len(chosen)
            key = hashlib.sha256(rule_name(sheet).encode("utf-8")).hexdigest()[:12]
            for doc in chosen:
                copy = ascii_copy(doc)
                # a copy has another document URI, so another reference
                name = rule_name(doc) + ("" if copy == doc else " copy")
                name = hashlib.sha256(name.encode("utf-8")).hexdigest()[:12]
                jobs.append((sheet, copy, os.path.join(WORK, module, key, name)))
    return jobs, left_out, without


def run_saxon(args, jobs):
    """Saxon's outputs OUT.saxon.xml or errors OUT.saxon.xml.err."""
    todo = [j for j in jobs if not any(os.path.exists(j[2] + ".saxon.xml" + e) for e in ("", ".err"))]
    if not todo:
        return
    lines = os.path.join(WORK, "jobs.txt")
    with open(lines, "w", encoding="utf-8", newline="\n") as f:
        for sheet, doc, out in todo:
            f.write("%s\t%s\t%s.saxon.xml\n" % (sheet, doc, out))
    cmd = [args.java, "-Xmx" + args.memory, "-cp", args.jar, os.path.join(ROOT, "tools", "XsltBatchOracle.java"),
           lines, str(args.jobs)]
    run = subprocess.run(cmd, stdin=subprocess.DEVNULL, capture_output=True, timeout=ORACLE_TIMEOUT)
    if run.returncode != 0:
        sys.exit("the Saxon run failed:\n" + (run.stdout + run.stderr).decode("utf-8", "replace")[-3000:])


def read(path):
    with open(path, "rb") as f:
        return f.read()


def check(args, job):
    """The verdict of one run: "equal", "equal error", "known" or the difference."""
    sheet, doc, out = job
    saxon, ours = out + ".saxon.xml", out + ".ours.xml"
    if os.path.exists(ours):
        os.remove(ours)
    try:
        run = subprocess.run([args.exe, sheet, doc, ours], stdin=subprocess.DEVNULL, capture_output=True,
                             timeout=RUN_TIMEOUT)
    except subprocess.TimeoutExpired:
        return "timed out"
    message = run.stdout.decode("utf-8", "replace").strip()
    code = KNOWN.get(rule_name(sheet), ("", ""))[0]
    if code and run.returncode == 1 and message.startswith("error %s " % code):
        return "known"
    if os.path.exists(saxon + ".err"):
        want = read(saxon + ".err").decode("utf-8").split()[1]
        if run.returncode == 0:
            return "no error, Saxon %s" % want
        words = message.split()
        if run.returncode == 1 and len(words) > 1 and words[0] == "error" and words[1] == want:
            return "equal error"
        return "failed: %s, Saxon %s" % (message[:300], want)
    if not os.path.exists(saxon):
        return "no result of Saxon"
    if run.returncode != 0:
        return "failed: exit code %d %s" % (run.returncode, message[:300])
    want, got = read(saxon), read(ours)
    if want == got:
        return "equal"
    i = 0
    while i < min(len(want), len(got)) and want[i] == got[i]:
        i += 1
    return "differs at byte %d" % i


def default_exe():
    name = "LandrixXmlXsltRun.exe" if os.name == "nt" else "LandrixXmlXsltRun"
    return os.path.join(ROOT, "build", "fpc322-win64", name)


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--java", required=True)
    ap.add_argument("--jar", required=True)
    ap.add_argument("--exe", default=default_exe())
    ap.add_argument("--module", default="")
    ap.add_argument("--filter", default="")
    ap.add_argument("--samples", type=int, default=12)
    ap.add_argument("--memory", default="4g", help="heap of the Java process")
    ap.add_argument("--keep-reference", action="store_true")
    ap.add_argument("--jobs", type=int, default=max(1, (os.cpu_count() or 2) - 1))
    ap.add_argument("--verbose", action="store_true")
    args = ap.parse_args()
    saxonjar.check(args.jar)
    if args.jobs < 1 or args.samples < 0:
        sys.exit("--jobs must be at least 1 and --samples at least 0")
    args.exe, args.jar = os.path.abspath(args.exe), os.path.abspath(args.jar)
    if not os.path.exists(args.exe):
        sys.exit("helper not found: %s (build tests/LandrixXmlXsltRun.dpr)" % args.exe)
    start = time.time()
    fetch()
    if not args.keep_reference and os.path.exists(WORK):
        shutil.rmtree(WORK)
    os.makedirs(WORK, exist_ok=True)
    jobs, left_out, without = make_jobs(args)
    for _, _, out in jobs:
        os.makedirs(os.path.dirname(out), exist_ok=True)
    run_saxon(args, jobs)
    with concurrent.futures.ThreadPoolExecutor(args.jobs) as pool:
        verdicts = list(pool.map(lambda j: check(args, j), jobs))
    bad, modules = 0, {}
    with open(os.path.join(WORK, "results.txt"), "w", encoding="utf-8", newline="\n") as f:
        for (sheet, doc, out), verdict in zip(jobs, verdicts):
            line = "%s | %s | %s" % (rule_name(sheet),
                                     rule_name(doc), verdict)
            f.write("%s | %s\n" % (line, os.path.relpath(out, WORK).replace(os.sep, "/")))
            counts = modules.setdefault(line.split("/")[0], {"sheets": set(), "equal": 0, "equal error": 0, "known": 0,
                                                                 "not": 0})
            counts["sheets"].add(sheet)
            if verdict in ("equal", "equal error", "known"):
                counts[verdict] += 1
            else:
                counts["not"] += 1
                bad += 1
                if args.verbose or bad <= 50:
                    print(line)
    if bad > 50 and not args.verbose:
        print("... %d more, see build/rules-crosscheck/results.txt" % (bad - 50))
    for module in sorted(modules):
        c = modules[module]
        print("%-18s %3d stylesheets, %5d runs, %5d equal, %3d equal errors, %2d known, %d not" % (
            module, len(c["sheets"]), c["equal"] + c["equal error"] + c["known"] + c["not"],
            c["equal"], c["equal error"], c["known"], c["not"]))
    for name in sorted(KNOWN):
        if any(v == "known" and rule_name(j[0]) == name for j, v in zip(jobs, verdicts)):
            print("known: %s: %s" % (name, KNOWN[name][1]))
    if without:
        print("stylesheets without a document: " + ", ".join("%s %d" % (m, without[m]) for m in sorted(without)))
    print("%d runs, %d not equal, %d left out by --samples %d, %d s" % (
        len(jobs), bad, left_out, args.samples, round(time.time() - start)))
    compared = sum(1 for v in verdicts if v in ("equal", "equal error"))
    if not bad and not compared:
        print("nothing was compared")
    return 1 if bad or not compared else 0


if __name__ == "__main__":
    sys.exit(main())
