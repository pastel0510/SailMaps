#!/usr/bin/env python3
"""Check every QML import in this project against the Jolla Harbour allowlist.

The real gate is rpmvalidation.sh inside the Sailfish SDK, which needs a built
RPM. This runs on the source tree in a second and catches the single most common
store rejection: importing a QML module that is not whitelisted.

The allowlist is vendored from
  sailfishos/sdk-harbour-rpmvalidator :: allowed_qmlimports.conf
Refresh it with:
  curl -sSLO https://raw.githubusercontent.com/sailfishos/sdk-harbour-rpmvalidator/master/allowed_qmlimports.conf

Usage: python3 tools/check-harbour-imports.py [qml-dir]
"""
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ALLOWLIST = os.path.join(HERE, "allowed_qmlimports.conf")

# Matches both QML `import Foo 1.0` and the `.import Foo 1.0 as X` form used
# inside .js library files.
IMPORT_RE = re.compile(r'^\s*\.?import\s+([A-Za-z][\w.]*)\s+([\d.]+)')


def load_allowed(path):
    allowed = set()
    with open(path) as fh:
        for line in fh:
            line = line.split("#", 1)[0].strip()
            if line:
                allowed.add(line)
    return allowed


def main():
    qmldir = sys.argv[1] if len(sys.argv) > 1 else os.path.join(HERE, os.pardir, "qml")
    if not os.path.exists(ALLOWLIST):
        print("missing %s — see the docstring for how to fetch it" % ALLOWLIST)
        return 2

    allowed = load_allowed(ALLOWLIST)
    problems = []
    seen = set()

    for root, dirs, names in os.walk(qmldir):
        dirs.sort()
        # qml/chum/ is for the SailfishOS:Chum build only; the spec removes
        # it from the Harbour package (rpmvalidation checks the real RPM).
        if os.path.abspath(root) == os.path.abspath(qmldir) and "chum" in dirs:
            dirs.remove("chum")
            print("Skipped qml/chum/ (not in the Harbour package).")
        for name in sorted(names):
            if not name.endswith((".qml", ".js")):
                continue
            path = os.path.join(root, name)
            for lineno, line in enumerate(open(path), 1):
                m = IMPORT_RE.match(line)
                if not m:
                    continue
                module, version = m.group(1), m.group(2)
                entry = "%s %s" % (module, version)
                seen.add(entry)
                if entry not in allowed:
                    problems.append((path, lineno, entry))

    for entry in sorted(seen):
        print("  allowed: %s" % entry)

    if problems:
        print("\nNOT on the Harbour allowlist:")
        for path, lineno, entry in problems:
            print("  %s:%d  %s" % (os.path.relpath(path), lineno, entry))
        return 1

    print("\nAll %d QML imports are on the Harbour allowlist." % len(seen))
    return 0


if __name__ == "__main__":
    sys.exit(main())
