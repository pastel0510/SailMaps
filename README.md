# SailMaps

A CoMaps-style maps and navigation app for Sailfish OS (Jolla phones), using
OpenStreetMap data.

- Map with OpenStreetMap, OpenTopoMap, CyclOSM or offline tiles
- Search places and addresses (Photon, Nominatim, or offline)
- Routes for car, bicycle and walking (Valhalla, OSRM, or offline)
- Turn-by-turn guidance: maneuver banner, distance and arrival time,
  automatic rerouting, heading-up map, screen kept on while navigating
- Bookmarks and recent places; opens `geo:` links
- Offline search and routing inside the app with CoMaps' own engine and
  maps (Menu → Offline maps), in builds made with the CoMaps core
- Or offline through [OSM Scout Server](https://openrepos.net/content/rinigus/osm-scout-server),
  picked in Settings for tiles, search and routing
- Spoken prompts with natural Piper voices, downloaded in the app and run
  on the phone (Settings → Voices), in aarch64 builds made with voices;
  otherwise the prompts are shown on screen
- SailfishOS:Chum build extras: vector maps (MapLibre, when the
  `mapboxgl-qml` plugin is installed) and voice prompts through an installed
  `piper` or espeak-ng
- English and Finnish

No account, no tracking. Requests go only to the services chosen in Settings.

## Layout

- `harbour-sailmaps/` — the app (QML, C++ launcher, RPM spec, Harbour checks)
- `test/` — off-device test suite, see [test/README.md](test/README.md)
- `docs/` — [notes from NzbSail](docs/00-notes-from-nzbsail.md),
  [CoMaps research](docs/01-research-comaps.md),
  [architecture and roadmap](docs/02-architecture.md),
  [CoMaps core build spike](docs/03-comaps-core-spike.md),
  [vector maps](docs/04-vector-maps.md),
  [offline maps with the CoMaps core](docs/05-comaps-offline.md),
  [voices](docs/06-voices.md)

## Building

With the Sailfish SDK:

```
cd harbour-sailmaps
mb2 -t SailfishOS-5.2.0.15-aarch64 build
```

Add `CONFIG+=chum` to qmake for the Chum variant (vector maps, voice).
For offline maps, build CoMaps' core first and put it in
`harbour-sailmaps/comaps-prebuilt` (`tools/comaps/`, see
[docs/05-comaps-offline.md](docs/05-comaps-offline.md)); the spec then links
it in. Likewise for voices: `tools/voices/fetch-sherpa.sh aarch64
harbour-sailmaps/sherpa-prebuilt` (see [docs/06-voices.md](docs/06-voices.md),
which also has a licence question to settle). CI
(`.github/workflows/build.yml`) builds aarch64, armv7hl and i486 RPMs, runs
the tests and Jolla's Harbour validator, runs the app with the real Silica
in the SDK and screenshots it (`test/silica-run/`), and publishes a release on tags.

Piper voices: download them in Settings → Voices. They are stored in
`~/.local/share/org.sailmaps/SailMaps/voices/`; a voice's `.onnx` and
`.onnx.json` copied there by hand work too (in the Chum build, with an
installed `piper`).

## Status

Version 0.1.0, untested on a device. See the roadmap in
[docs/02-architecture.md](docs/02-architecture.md).

Map data © OpenStreetMap contributors.
