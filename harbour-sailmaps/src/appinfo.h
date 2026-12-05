/*
 * SailMaps — identity constants shared by C++ and the desktop file.
 *
 * Sailjail derives the writable data directories, the D-Bus name the app may
 * own and the backup paths from OrganizationName + ApplicationName in
 * harbour-sailmaps.desktop. main() must set the same pair on
 * QCoreApplication so QtQuick.LocalStorage and the tile cache land inside the
 * sandbox. tools/check-desktop.py fails the test run if these drift apart.
 */
#ifndef SAILMAPS_APPINFO_H
#define SAILMAPS_APPINFO_H

#define SAILMAPS_ORG "org.sailmaps"
#define SAILMAPS_APP "SailMaps"
/* The build passes the spec's Version (qmake SAILMAPS_VERSION=...), which CI
   sets for every commit on main (tools/version.sh). */
#ifndef SAILMAPS_VERSION
#define SAILMAPS_VERSION "0.1.0"
#endif

/* D-Bus: <OrganizationName>.<ApplicationName> is the name Sailjail grants. */
#define SAILMAPS_DBUS_SERVICE "org.sailmaps.SailMaps"
#define SAILMAPS_DBUS_PATH "/org/sailmaps/SailMaps"
#define SAILMAPS_DBUS_IFACE "org.sailmaps.SailMaps"

/*
 * Sent with every request. OSM's tile and Nominatim usage policies require
 * an identifying User-Agent with a way to reach the developer; without one
 * the servers may block the app.
 */
#define SAILMAPS_USER_AGENT \
    "SailMaps/" SAILMAPS_VERSION " (Sailfish OS; +https://github.com/pastel0510/SailMaps)"

#endif // SAILMAPS_APPINFO_H
