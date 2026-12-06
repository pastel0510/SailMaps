# SailMaps architecture and roadmap

SailMaps is an offline-friendly maps and turn-by-turn navigation app for
Sailfish OS in the spirit of CoMaps (search, routes, guidance, bookmarks;
privacy first; no account). This document records what was built, why, and
what comes next. Background: `00-notes-from-nzbsail.md` (platform and repo
conventions) and `01-research-comaps.md` (how CoMaps works and what porting it
would take).

## Why not port CoMaps directly (yet)

CoMaps' core is a large C++23 code base (GCC 13+) with a GLES3 renderer, its
own MWM map format and its own build of Boost, ICU, protobuf and friends. The
Sailfish SDK only gained GCC 13 with 5.1, the Harbour store forbids linking
most of those libraries, and the renderer's GLES3 path on Sailfish devices
is unverified. A port is a research project, not a first release. So:

- **Phase 1 (this code):** a pure-QML app with the CoMaps feature set,
  backed by OpenStreetMap services online and OSM Scout Server offline.
  Harbour-compliant, no native map engine.
- **Phase 2 (done for Chum):** vector maps through MapLibre
  (`mapbox-gl-qml`, as Pure Maps does) behind the same `MapView` API; see
  `04-vector-maps.md`. Harbour would need the plugin bundled privately, as
  Pure Maps does.
- **Phase 3 (built, see `05-comaps-offline.md`):** CoMaps' own routing
  and search engine inside the app, as the "Offline maps (CoMaps)" provider,
  with an in-app downloader for CoMaps' maps. The static libraries build with
  the 5.2 SDK for every target and need only Harbour-allowed shared libraries
  (`03-comaps-core-spike.md`). Tested off device on CoMaps' test map and, in
  CI, on a current map from CoMaps' servers; not yet on a phone.
- **Voice (built, see `06-voices.md`):** Piper voices run inside the app
  through sherpa-onnx (`CONFIG+=voices`, Harbour and Chum, aarch64), with
  in-app voice downloads. Chum build: also an installed `piper`, else
  espeak-ng. Builds without either show prompts on screen. The GPL-3.0
  espeak-ng inside sherpa-onnx is complied with by publishing its source
  with each release (`07-licences.md`).

## Layers

```
pages/ components/ cover/          Silica UI; binds to Backend, never talks to the network
api/Backend.qml (singleton)        settings, GPS, route, navigation session, speech
api/Providers.js                   registry + normalised contract (api/Providers.md)
api/{Photon,Nominatim,OsmScout,Valhalla,Osrm,CoMaps}.js   one module per service
api/Http.js                        XHR with timeout, cancel, error bodies
js/{Geo,Polyline,Navigator,TileSources}.js          pure logic, no Qt types
src/ (C++)                         main(), D-Bus activation, network factory, speech
src/voices/                        Piper voices: sherpa-onnx engine, conversion, downloads
src/comaps/ (CONFIG+=comaps)       CoMaps engine (worker thread) and map downloader
```

The rule borrowed from NzbSail: every service is translated into one shape at
the edge (`Providers.md`), and nothing above `Providers.js` knows which
service answered. Adding a router means one module plus a registry entry, and
`test/qml/tst_providers.qml` holds it to the contract.

### Map (`components/MapView.qml`)

A raster slippy map in plain QML: tiles in a `ListModel` diffed on every view
change, the previous zoom level kept as a backdrop until the new one has
loaded, rotation for heading-up navigation, pinch and kinetic panning.
Overlays (route line, pins, position) are children positioned with
`coordinateToPoint()`. The route line is a `Canvas` that is transformed while
the map moves and repainted when it stops, so panning stays cheap.

### Navigation (`js/Navigator.js`)

A pure state machine: `create(route)`, then `update(nav, fix)` per GPS fix
returns `{events, snapshot}`. It snaps the fix to the route in a window ahead
of the last position, announces each maneuver at far/near/now distances that
depend on the profile (car, bicycle, foot), declares off-route only after
several consecutive bad fixes, and detects arrival. `Backend.onFix()` turns
events into at most one spoken prompt per fix and asks for a new route (at
most once per 10 s) when off route.

### Network (`src/networkfactory.cpp`)

All QML network access goes through one factory: an identifying User-Agent
(OSM's tile and Nominatim policies require it), a disk cache per manager, and
`AlwaysCache` when the device is offline so tiles already seen keep working.

## Online services and their rules

| Service | Used for | Rule we follow |
|---|---|---|
| tile.openstreetmap.org | default tiles | UA set; no bulk download (no "download area" for this source) |
| Photon (komoot) | search, autocomplete | fair use |
| Nominatim | search, reverse | ≤ 1 request/s, no autocomplete |
| Valhalla / OSRM on FOSSGIS | routing | ≤ 1 request/s; reroutes are rate-limited |
| OSM Scout Server (127.0.0.1:8553) | offline tiles, search, routing | local; bulk allowed |
| CoMaps map mirrors | `.mwm` downloads for offline search and routing | one file per region, on request, checksummed; permission to be asked before a store release (`05-comaps-offline.md`) |

Every URL can be replaced in Settings, so a self-hosted Valhalla or Photon
works without code changes.

## Platform constraints we design around

- Qt 5.6 / QtQuick 2.6 and ES5 JavaScript; nothing newer.
- Harbour QML import and library allowlists (vendored in `harbour-sailmaps/tools/`,
  checked on every test run); Sailjail permissions `Internet;Location;Audio`.
- GPS stays on only while the app is in front, or during navigation
  (`KeepAlive` keeps guidance running with the screen off; `DisplayBlanking`
  keeps the screen on while navigating in front, if the setting allows).

## What is verified and what is not

Verified off device (see `test/README.md`): the JS core, every provider
against a mock server, the map's tile maths and a pixel render, a full
navigation session including a wrong turn and reroute, the C++ layer with
`-Werror` in both variants, Harbour allowlists, and that every page
instantiates. CI also builds against the SDK's Qt 5.6 toolchain, runs Jolla's
validator, and runs the app with the real Silica in the SDK's i486 target
(`test/silica-run/`, software GL, screenshots as an artifact).

On a Jolla Phone (2026), Sailfish OS 5.x, aarch64, by the owner: v0.1.41
starts and shows the map; with v0.1.46, outdoors, the GPS position is right.
Indoors, only network positions came (Wi-Fi, masts, or beaconDB's IP-address
guess, which put a phone in Turku in Porvoo); 0.1.45 and 0.1.46 label or drop
those. Not verified yet: navigation and rerouting on the road, touch
behaviour in detail, MapLibre rendering, offline maps, voices and battery
use on a phone.
