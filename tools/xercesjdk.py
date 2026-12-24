"""The Java runtime whose Xerces the committed XML Schema reference data
comes from.

tests/data/xerces-oracle.txt names it. Every tool that asks the JDK's
XML Schema validator to write reference data calls check() with the java
it was given and stops on another runtime, so that data from another
Xerces is never committed by accident. To move to a new JDK on purpose
use tools/check-xerces-drift.py (it sets LANDRIX_OTHER_JDK=1 for its
steps: the tools then only warn), decide per difference and record the
new runtime with its --record.
"""

import os
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
RECORD = os.path.join("tests", "data", "xerces-oracle.txt")
OVERRIDE = "LANDRIX_OTHER_JDK"


def runtime(java):
    """The runtime of java as "VERSION (VENDOR)"."""
    p = subprocess.run([java, "-XshowSettings:properties", "-version"], capture_output=True, text=True,
                       encoding="utf-8", errors="replace")
    props = {}
    for line in p.stderr.splitlines():
        line = line.strip()
        if " = " in line:
            key, value = line.split(" = ", 1)
            props[key] = value
    return "%s (%s)" % (props.get("java.runtime.version", "?"), props.get("java.vendor", "?"))


def recorded():
    """The runtime named in tests/data/xerces-oracle.txt, None if none is."""
    path = os.path.join(ROOT, RECORD)
    if not os.path.exists(path):
        return None
    with open(path, encoding="ascii") as f:
        for line in f:
            if line.startswith("runtime "):
                return line[len("runtime "):].strip()
    return None


def check(java):
    """Stops the tool unless java is the recorded runtime; with
    LANDRIX_OTHER_JDK=1 it only warns."""
    want = recorded()
    have = runtime(java)
    if want is None or have == want:
        return
    msg = ("%s is %s, not the Java runtime the reference data comes from (%s: %s)"
           % (java, have, RECORD.replace(os.sep, "/"), want))
    if os.environ.get(OVERRIDE) == "1":
        print("warning: " + msg, file=sys.stderr)
        return
    sys.exit(msg + "; use tools/check-xerces-drift.py to move to another JDK")
