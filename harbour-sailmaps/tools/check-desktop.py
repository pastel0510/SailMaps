#!/usr/bin/env python3
"""Cross-check the desktop file's Sailjail section against the C++ identity.

Sailjail derives the writable data directories, the D-Bus name and (via
X-HarbourBackup) the backup paths from OrganizationName + ApplicationName. If
main() passes a different pair to QCoreApplication, QtQuick.LocalStorage writes
outside the sandbox whitelist and every Db.js call fails on the device with no
error visible off-device. This script is the off-device guard.

Usage: python3 tools/check-desktop.py [app-dir]
"""
import configparser
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))


def main():
    app = sys.argv[1] if len(sys.argv) > 1 else os.path.join(HERE, os.pardir)
    desktop = os.path.join(app, "harbour-sailmaps.desktop")
    appinfo = os.path.join(app, "src", "appinfo.h")

    cp = configparser.RawConfigParser(strict=False)
    cp.optionxform = str
    with open(desktop) as fh:
        cp.read_file(fh)

    fails = []

    def check(cond, msg):
        print(("  PASS  " if cond else "  FAIL  ") + msg)
        if not cond:
            fails.append(msg)

    check(cp.has_section("X-Sailjail"), "[X-Sailjail] section present")
    if not cp.has_section("X-Sailjail"):
        return 1
    perms = cp.get("X-Sailjail", "Permissions", fallback="").split(";")
    check("Internet" in perms, "Internet permission requested")
    check("Location" in perms, "Location permission requested (GPS)")
    allowed = set(l.strip() for l in open(os.path.join(HERE, "allowed_permissions.conf"))
                  if l.strip() and not l.startswith("#"))
    bad = [p for p in perms if p and p not in allowed]
    check(not bad, "every permission is on Harbour's allowed_permissions.conf %s" % (bad or ""))
    org = cp.get("X-Sailjail", "OrganizationName", fallback="")
    name = cp.get("X-Sailjail", "ApplicationName", fallback="")
    check(bool(org) and bool(name), "OrganizationName and ApplicationName set")
    check(re.match(r"^[A-Za-z][A-Za-z0-9_.]*$", org or "") is not None
          and re.match(r"^[A-Za-z][A-Za-z0-9_]*$", name or "") is not None,
          "names are valid D-Bus name elements (no '-')")

    src = open(appinfo).read()
    m_org = re.search(r'#define SAILMAPS_ORG "([^"]+)"', src)
    m_app = re.search(r'#define SAILMAPS_APP "([^"]+)"', src)
    m_bus = re.search(r'#define SAILMAPS_DBUS_SERVICE "([^"]+)"', src)
    check(m_org and m_org.group(1) == org,
          "appinfo.h SAILMAPS_ORG matches desktop OrganizationName (%s)" % org)
    check(m_app and m_app.group(1) == name,
          "appinfo.h SAILMAPS_APP matches desktop ApplicationName (%s)" % name)
    check(m_bus and m_bus.group(1) == org + "." + name,
          "D-Bus service is <org>.<app> (%s.%s)" % (org, name))

    backup = cp.get("X-HarbourBackup", "BackupPathList", fallback="")
    expected = ".local/share/%s/%s/" % (org, name)
    check(expected in backup.split(":"),
          "X-HarbourBackup includes %s" % expected)

    exec_line = cp.get("Desktop Entry", "Exec", fallback="")
    check(exec_line.split(" ")[0] == "harbour-sailmaps",
          "Exec is the bare binary name (Harbour rule)")

    # D-Bus activation (notification deep links) comes from ExecDBus: sailjaild
    # writes the <org>.<app>.service file under /run/user/UID/dbus-1/services.
    # Harbour rejects a packaged /usr/share/dbus-1/services file, and its
    # rpmvalidation accepts ExecDBus only as the package name plus at most one
    # argument (sdk-harbour-rpmvalidator, validatesailjailkey).
    exec_dbus = cp.get("X-Sailjail", "ExecDBus", fallback="")
    check(re.match(r"^harbour-sailmaps(|\s+[A-Za-z_-][A-Za-z0-9_-]*)$", exec_dbus)
          is not None,
          "ExecDBus is the bare binary name, as rpmvalidation requires (%s)" % exec_dbus)
    check(not os.path.exists(os.path.join(app, "dbus")),
          "no packaged D-Bus service file (Harbour rejects /usr/share/dbus-1)")

    main_cpp = open(os.path.join(app, "src", "harbour-sailmaps.cpp")).read()
    check("SAILMAPS_ORG" in main_cpp and "SAILMAPS_APP" in main_cpp,
          "main() uses the appinfo.h constants")

    print("\n%d desktop-file check(s) failed" % len(fails) if fails
          else "\nDesktop file and C++ identity agree.")
    return 1 if fails else 0


if __name__ == "__main__":
    sys.exit(main())
