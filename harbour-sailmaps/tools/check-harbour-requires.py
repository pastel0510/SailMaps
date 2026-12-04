#!/usr/bin/env python3
"""Check the RPM spec's runtime `Requires:` against Harbour's allowlist.

The third Harbour gate, next to check-harbour-imports.py (QML imports) and
check-harbour-libraries.py (linked libraries): every package the app declares
it needs at run time must be on allowed_requires.conf. A name that is not
there is rejected at store intake, and a name no package provides is worse —
the RPM will not install at all. Both happened here: the spec required
"nemo-qml-plugin-keepalive-qt5", which neither the allowlist nor any Sailfish
repository has (Nemo.KeepAlive ships in libkeepalive).

The allowlist uses bash extglob patterns, e.g. `libc.so.6(!(GLIBC_PRIVATE))`
or `libsailfishsecrets.so.0(*)`; they are translated to regular expressions.
BuildRequires are not checked: Harbour does not restrict build dependencies.

Refresh the allowlist with:
  curl -sSLO https://raw.githubusercontent.com/sailfishos/sdk-harbour-rpmvalidator/master/allowed_requires.conf

Usage: check-harbour-requires.py [project-dir]
"""
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ALLOWLIST = os.path.join(HERE, "allowed_requires.conf")


def extglob_to_regex(pattern):
    """Translate a bash extglob pattern to an anchored regular expression."""
    return "^" + _body(pattern) + "$"


def _body(pattern):
    out, i = [], 0
    while i < len(pattern):
        c = pattern[i]
        if c in "?*+@!" and i + 1 < len(pattern) and pattern[i + 1] == "(":
            depth, j = 1, i + 2
            while j < len(pattern) and depth:
                depth += {"(": 1, ")": -1}.get(pattern[j], 0)
                j += 1
            inner = "|".join(_body(alt) for alt in pattern[i + 2:j - 1].split("|"))
            if c == "!":
                # !(x) matches anything except x *in this position*, so the
                # exclusion has to see the rest of the pattern too.
                rest = _body(pattern[j:])
                out.append("(?:(?!(?:%s)%s$).*?)%s" % (inner, rest, rest))
                return "".join(out)
            out.append({"?": "(?:%s)?", "*": "(?:%s)*", "+": "(?:%s)+",
                        "@": "(?:%s)"}[c] % inner)
            i = j
        elif c == "*":
            out.append(".*"); i += 1
        elif c == "?":
            out.append("."); i += 1
        else:
            out.append(re.escape(c)); i += 1
    return "".join(out)


def load_allowed(path):
    pats = []
    for line in open(path):
        line = line.strip()
        if not line or line.startswith("#"):
            continue
        pats.append((line, re.compile(extglob_to_regex(line))))
    return pats


def runtime_requires(project_dir):
    found = []
    spec_dir = os.path.join(project_dir, "rpm")
    for name in sorted(os.listdir(spec_dir)):
        if not name.endswith(".spec"):
            continue
        for m in re.finditer(r"^Requires(?:\([^)]*\))?:\s*(.+)$",
                             open(os.path.join(spec_dir, name)).read(), re.M):
            # "foo >= 1.0, bar" -> ["foo", "bar"]; drop version constraints.
            for part in re.split(r"[,\s]+(?=[^<>=\s,]+(?:\s|,|$))", m.group(1).strip()):
                req = re.split(r"\s*[<>=]", part.strip())[0].strip()
                if req and not re.match(r"^[\d.]+$", req):
                    found.append((req, name))
    return found


def main():
    project = sys.argv[1] if len(sys.argv) > 1 else os.path.join(HERE, os.pardir)
    if not os.path.exists(ALLOWLIST):
        print("missing %s — see the docstring for how to fetch it" % ALLOWLIST)
        return 2
    allowed = load_allowed(ALLOWLIST)
    denied = []
    for req, where in runtime_requires(project):
        hit = next((p for p, rx in allowed if rx.match(req)), None)
        print("  %-6s %-38s %s" % ("ok" if hit else "DENIED", req, where))
        if not hit:
            denied.append(req)
    print()
    if denied:
        print("NOT on the Harbour requires allowlist: " + ", ".join(denied))
        return 1
    print("All runtime Requires are on the Harbour allowlist.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
