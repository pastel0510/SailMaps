#!/usr/bin/env python3
"""Check the project's declared native dependencies against Harbour's allowlist.

Harbour gates two things, and tools/check-harbour-imports.py only covered one.
This is the other half: the shared libraries the package is allowed to link.
An unlisted library is as fatal at store intake as an unlisted QML import, and
it is easier to add one by accident — `QT += multimedia` or a new
`BuildRequires: pkgconfig(...)` is a one-line change that silently widens the
link set.

What it reads, rather than guessing:
  * `QT += ...` in the .pro (plus core and gui, which qmake adds by default)
  * `BuildRequires: pkgconfig(...)` and `Requires:` in the RPM spec

and maps each to the soname Harbour lists, then checks it.

This does not replace rpmvalidation.sh, which inspects a built RPM's actual
ELF NEEDED entries. It catches the mistake at the point it is made.

Refresh the allowlist with:
  curl -sSLO https://raw.githubusercontent.com/sailfishos/sdk-harbour-rpmvalidator/master/allowed_libraries.conf

Usage: check-harbour-libraries.py [project-dir]
"""
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ALLOWLIST = os.path.join(HERE, "allowed_libraries.conf")

# Qt module (as written in `QT +=`) -> soname Harbour lists.
QT_MODULE_SONAME = {
    "core": "libQt5Core.so.5", "gui": "libQt5Gui.so.5",
    "qml": "libQt5Qml.so.5", "quick": "libQt5Quick.so.5",
    "network": "libQt5Network.so.5", "dbus": "libQt5DBus.so.5",
    "sql": "libQt5Sql.so.5", "svg": "libQt5Svg.so.5",
    "xml": "libQt5Xml.so.5", "xmlpatterns": "libQt5XmlPatterns.so.5",
    "concurrent": "libQt5Concurrent.so.5", "multimedia": "libQt5Multimedia.so.5",
    "sensors": "libQt5Sensors.so.5", "positioning": "libQt5Positioning.so.5",
    "websockets": "libQt5WebSockets.so.5", "location": "libQt5Location.so.5",
}
# pkgconfig name / RPM requirement -> soname.
PKG_SONAME = {
    "sailfishapp": "libsailfishapp.so.1",
    "sailfishsecrets": "libsailfishsecrets.so.0",
    "sailfishcrypto": "libsailfishcrypto.so.0",
    "sailfishsecretscrypto": "libsailfishsecretscrypto.so.0",
    "mlite5": "libmlite5.so.0",
    "nemonotifications-qt5": "libnemonotifications-qt5.so.1",
    "nemothumbnailer-qt5": "libnemothumbnailer-qt5.so.1",
    "keepalive": "libkeepalive.so.1",
    "amberwebauthorization": "libamberwebauthorization.so.1",
    "sailfishaccounts": "libsailfishaccounts.so.0",
    "connman-qt5": "libconnman-qt5.so.0",      # deliberately NOT allowlisted
    "libsolv": "libsolv.so.1",                  # deliberately NOT allowlisted
}
# Requirements that pull in no library of ours (QML plugins, build tools).
NON_LINKING = {
    "sailfishsilica-qt5", "nemo-qml-plugin-notifications-qt5",
    "libkeepalive", "nemo-qml-plugin-dbus-qt5",
    # QML-only: PositionSource is loaded as a QML plugin at run time; the
    # binary does not link libQt5Positioning.
    "qt5-qtpositioning", "qml(QtPositioning)",
    "desktop-file-utils", "qt5-qttools-linguist", "sailfish-version",
}


def load_allowed(path):
    allowed = set()
    for line in open(path):
        line = line.split("#", 1)[0].strip()
        if not line:
            continue
        # Entries may carry a version-script guard: libQt5Core.so.5!((Qt_5_PRIVATE_API))
        allowed.add(line.split("!", 1)[0].strip())
    return allowed


def declared(project_dir):
    """Return {soname or raw name: where it was declared}."""
    found = {}
    pro = None
    for name in os.listdir(project_dir):
        if name.endswith(".pro"):
            pro = os.path.join(project_dir, name)
            break
    if pro:
        text = open(pro).read()
        # qmake links QtCore and QtGui unless told otherwise.
        mods = {"core", "gui"}
        for m in re.finditer(r"^\s*QT\s*[+\-]?=\s*(.+)$", text, re.M):
            for mod in m.group(1).split():
                mods.add(mod.strip().lower())
        for mod in sorted(mods):
            found.setdefault(QT_MODULE_SONAME.get(mod, "QT module: " + mod),
                             "%s (QT += %s)" % (os.path.basename(pro), mod))

    spec_dir = os.path.join(project_dir, "rpm")
    if os.path.isdir(spec_dir):
        for name in sorted(os.listdir(spec_dir)):
            if not name.endswith(".spec"):
                continue
            text = open(os.path.join(spec_dir, name)).read()
            for m in re.finditer(r"^(?:Build)?Requires:\s*(.+)$", text, re.M):
                req = m.group(1).strip()
                pkg = re.match(r"pkgconfig\(([^)]+)\)", req)
                key = pkg.group(1) if pkg else req.split()[0]
                if key in NON_LINKING:
                    continue
                if key.startswith("Qt5"):
                    key_l = key[3:].lower()
                    found.setdefault(QT_MODULE_SONAME.get(key_l, "Qt module: " + key),
                                     "%s (%s)" % (name, req))
                    continue
                found.setdefault(PKG_SONAME.get(key, "unmapped: " + key),
                                 "%s (%s)" % (name, req))
    return found


def main():
    project = sys.argv[1] if len(sys.argv) > 1 else os.path.join(HERE, os.pardir)
    if not os.path.exists(ALLOWLIST):
        print("missing %s — see the docstring for how to fetch it" % ALLOWLIST)
        return 2

    allowed = load_allowed(ALLOWLIST)
    found = declared(project)
    problems, unmapped = [], []

    for soname in sorted(found):
        where = found[soname]
        if soname.startswith(("unmapped:", "QT module:", "Qt module:")):
            unmapped.append((soname, where))
            print("  ?      %-34s %s" % (soname, where))
        elif soname in allowed:
            print("  ok     %-34s %s" % (soname, where))
        else:
            problems.append((soname, where))
            print("  DENIED %-34s %s" % (soname, where))

    print()
    if problems:
        print("NOT on the Harbour library allowlist:")
        for soname, where in problems:
            print("  %s  (declared in %s)" % (soname, where))
        print("A Harbour build must drop these; a SailfishOS:Chum build may keep them.")
    if unmapped:
        print("No soname mapping for %d entr%s — add it to this script so it is "
              "checked rather than skipped." % (len(unmapped),
                                                "y" if len(unmapped) == 1 else "ies"))
    if not problems and not unmapped:
        print("All %d declared native dependencies are on the Harbour allowlist."
              % len(found))
    return 1 if (problems or unmapped) else 0


if __name__ == "__main__":
    sys.exit(main())
