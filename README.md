# SailMaps

A CoMaps-style maps and navigation app for Sailfish OS (Jolla phones), using
OpenStreetMap data.

- Map with OpenStreetMap, OpenTopoMap, CyclOSM or offline tiles
- Search places and addresses (Photon, Nominatim, or offline)
- Routes for car, bicycle and walking (Valhalla, OSRM, or offline)
- Turn-by-turn guidance: maneuver banner, distance and arrival time,
  automatic rerouting, heading-up map, screen kept on while navigating
- Bookmarks and recent places; opens `geo:` links
- Offline: install [OSM Scout Server](https://openrepos.net/content/rinigus/osm-scout-server)
  and pick it in Settings for tiles, search and routing
- Voice prompts in the SailfishOS:Chum build (espeak-ng); the Harbour build
  shows prompts on screen

No account, no tracking. Requests go only to the services chosen in Settings.

## Layout

- `harbour-sailmaps/` — the app (QML, C++ launcher, RPM spec, Harbour checks)
- `test/` — off-device test suite, see [test/README.md](test/README.md)
- `docs/` — [notes from NzbSail](docs/00-notes-from-nzbsail.md),
  [CoMaps research](docs/01-research-comaps.md),
  [architecture and roadmap](docs/02-architecture.md)

## Building

With the Sailfish SDK:

```
cd harbour-sailmaps
mb2 -t SailfishOS-5.2.0.15-aarch64 build
```

Add `CONFIG+=chum` to qmake for the Chum variant with voice. CI
(`.github/workflows/build.yml`) builds aarch64, armv7hl and i486 RPMs, runs
the tests and Jolla's Harbour validator, and publishes a release on tags.

## Status

Version 0.1.0, untested on a device. See the roadmap in
[docs/02-architecture.md](docs/02-architecture.md).

Map data © OpenStreetMap contributors.
