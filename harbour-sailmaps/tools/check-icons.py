#!/usr/bin/env python3
"""Every theme icon the QML uses must be attested in shipped Sailfish code.

A wrong `image://theme/icon-…` name raises no error: it renders as nothing,
so a typo ships as a blank button (NzbSail found four that way). There is
no published list of theme icons, so the list below records, per name, a
shipped app whose source uses it (checked 2026-12-04 in Pure Maps 3.5.1 and
OSM Scout for Sailfish 3.2 sources; see docs/01-research-comaps.md §8).

Usage: check-icons.py <qml-dir>
"""
import os
import re
import sys

ATTESTED = {
    "icon-m-search": "pure-maps, osmscout-sailfish",
    "icon-m-favorite": "pure-maps, osmscout-sailfish",
    "icon-m-favorite-selected": "pure-maps, osmscout-sailfish",
    "icon-m-menu": "pure-maps, osmscout-sailfish",
    "icon-m-whereami": "osmscout-sailfish",
    "icon-m-clear": "pure-maps",
    "icon-m-about": "pure-maps, osmscout-sailfish",
    "icon-m-developer-mode": "pure-maps, osmscout-sailfish",
    "icon-m-enter-accept": "pure-maps, nzbsail",
    "icon-m-enter-next": "pure-maps, nzbsail",
    "icon-m-delete": "pure-maps, osmscout-sailfish",
    "icon-m-share": "pure-maps, osmscout-sailfish",
    "icon-cover-cancel": "pure-maps",
    "icon-m-cloud-download": "osmscout-server (gui/qml/platform.silica/StylerPL.qml)",
}

ICON = re.compile(r"image://theme/(icon-[a-z0-9-]+)")


def main():
    root = sys.argv[1] if len(sys.argv) > 1 else "qml"
    bad = []
    used = set()
    for d, _, files in os.walk(root):
        for f in files:
            if not f.endswith((".qml", ".js")):
                continue
            p = os.path.join(d, f)
            for n, line in enumerate(open(p, encoding="utf-8"), 1):
                for m in ICON.finditer(line):
                    used.add(m.group(1))
                    if m.group(1) not in ATTESTED:
                        bad.append("%s:%d %s" % (p, n, m.group(1)))
    for b in bad:
        print("  FAIL  unattested theme icon " + b)
    if not bad:
        print("  All %d theme icons used are attested in shipped apps." % len(used))
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
