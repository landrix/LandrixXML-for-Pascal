#!/usr/bin/env python3
"""Generate the expected results of the XSLT tests with Saxon HE.

Every NAME.xsl in tests/data/xslt (not starting with "_": those are modules
the cases import or include) is a case: Saxon runs it on NAME.xml (or on
<doc/> if there is none) with the classes of the KoSIT validator jar and
writes the output to NAME.out, or the error code to NAME.err (the EQName
of a code outside the namespace of the W3C codes, only with NAME.invoke).
The time zone
is UTC, as the processor's default implicit time zone. The replacement
<doc/> lies in a temporary folder and the test runner loads it without a
base URI, so a case without NAME.xml must not show the base URI of its
source document (base-uri(/), document-uri(/)). Saxon writes the output
to a file NAME.out, the test runner gives file:///out/NAME.out as the
base output URI: a case shows only the end of current-output-uri().

A case may have parameters in NAME.params, one per line in Saxon's
command line form: NAME=VALUE (a string) or ?NAME=EXPR (an XPath
expression), with "static " before a static parameter (the test runner
sets it before loading the stylesheet; Saxon takes every parameter of
its command line as static too). The line "noevaluate" disables
xsl:evaluate: Saxon runs with --disableXslEvaluate:true, the test runner
with AllowEvaluate False (it allows xsl:evaluate otherwise; not together
with NAME.invoke).

A case may name library packages in NAME.packages, one file of
tests/data/xslt per line (a module starting with "_"); Saxon gets them
with -lib, the test runner in a TLandrixXmlXsltPackageLibrary.

A case may say how the run starts in NAME.invoke (an initial function
with its arguments, initial template or mode parameters, tunnel ones, an
initial match selection, no source; see tools/XsltInvokeOracle.java for
the directives): such a case runs through s9api with tools/XsltInvokeOracle.java (Java source-file mode,
the Saxon jar on the class path), the test runner with the transformer's
InitialFunction, AddFunctionArgumentXPath, SetInitialTemplateParameterXPath
and SetInitialMatchSelectionXPath.

  python tools/gen-xslt-testdata.py --java PATH/java.exe --saxon validator-1.6.3-standalone.jar
      [--only NAME[,NAME...]]

--only regenerates only the named cases (base names, e.g. functions);
an unknown name is an error. The files are committed; rerun this script
when a case changes.
"""

import argparse
import os
import re
import subprocess
import sys
import tempfile
import saxonjar

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DATA = os.path.join(ROOT, "tests", "data", "xslt")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--java", required=True)
    ap.add_argument("--saxon", required=True)
    ap.add_argument("--only", help="comma-separated case names (NAME of NAME.xsl); default: every case")
    args = ap.parse_args()
    cases = [n[:-4] for n in sorted(os.listdir(DATA)) if n.endswith(".xsl") and not n.startswith("_")]
    if args.only is not None:
        only = [n.strip() for n in args.only.split(",") if n.strip()]
        if not only:
            sys.exit("--only: no case name")
        unknown = [n for n in only if n not in cases]
        if unknown:
            sys.exit("--only: unknown case %s (no %s in tests/data/xslt)"
                     % (", ".join(unknown), ", ".join(n + ".xsl" for n in unknown)))
        cases = [c for c in cases if c in only]
    saxonjar.check(args.saxon)
    with tempfile.TemporaryDirectory(prefix="xslt-testdata-") as work:
        # the replacement source apart from the outputs (an xsl:result-document
        # of one case must not change the source of a later one)
        os.mkdir(os.path.join(work, "src"))
        os.mkdir(os.path.join(work, "out"))
        empty = os.path.join(work, "src", "doc.xml")
        with open(empty, "w", encoding="utf-8") as f:
            f.write("<doc/>")
        for case in cases:
            name = case + ".xsl"
            source = os.path.join(DATA, case + ".xml")
            if not os.path.isfile(source):
                source = empty
            out_file = os.path.join(DATA, case + ".out")
            err_file = os.path.join(DATA, case + ".err")
            for f in (out_file, err_file):
                if os.path.exists(f):
                    os.remove(f)
            tmp = os.path.join(work, "out", case + ".out")
            params = []
            params_file = os.path.join(DATA, case + ".params")
            if os.path.isfile(params_file):
                with open(params_file, encoding="utf-8") as f:
                    for line in f.read().splitlines():
                        if line.startswith("static "):
                            line = line[len("static "):]
                        if line == "noevaluate":
                            line = "--disableXslEvaluate:true"
                        if line:
                            params.append(line)
            packages_file = os.path.join(DATA, case + ".packages")
            if os.path.isfile(packages_file):
                with open(packages_file, encoding="utf-8") as f:
                    libs = [os.path.join(DATA, n.strip()) for n in f.read().splitlines() if n.strip()]
                params.insert(0, "-lib:" + os.pathsep.join(libs))
            invoke_file = os.path.join(DATA, case + ".invoke")
            if os.path.isfile(invoke_file):
                if os.path.isfile(packages_file):
                    sys.exit("%s: NAME.invoke and NAME.packages together are not supported" % case)
                run = subprocess.run([args.java, "-Duser.timezone=UTC", "-cp", args.saxon,
                                      os.path.join(ROOT, "tools", "XsltInvokeOracle.java"),
                                      os.path.join(DATA, name), source, tmp,
                                      params_file if os.path.isfile(params_file) else "-", invoke_file],
                                     capture_output=True)
            else:
                run = subprocess.run([args.java, "-Duser.timezone=UTC", "-cp", args.saxon, "net.sf.saxon.Transform",
                                      "-s:" + source, "-xsl:" + os.path.join(DATA, name), "-o:" + tmp] + params,
                                     capture_output=True)
            if run.returncode == 0:
                with open(tmp, "rb") as f:
                    data = f.read()
                with open(out_file, "wb") as f:
                    f.write(data)
                print("%s: %d bytes" % (case, len(data)))
                continue
            text = run.stderr.decode("utf-8", "replace")
            # the first error code (not a warning such as SXWN9027)
            codes = [c for c in re.findall(r"\b([A-Z]{4}[0-9]{4})\b", text) if not c.startswith("SXWN")]
            # a code outside the namespace of the W3C codes (only the oracle of
            # NAME.invoke prints its EQName)
            own = re.search(r"^ERROR (Q\{[^}]*\}\S+)", text, re.M)
            if own:
                codes = [own.group(1)]
            if not codes:
                sys.exit("%s failed without an error code:\n%s" % (case, text[-2000:]))
            with open(err_file, "w", encoding="utf-8", newline="\n") as f:
                f.write(codes[0] + "\n")
            print("%s: error %s" % (case, codes[0]))


if __name__ == "__main__":
    main()
