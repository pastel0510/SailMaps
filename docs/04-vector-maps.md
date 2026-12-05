# Vector maps (phase 2)

Vector maps come from MapLibre through rinigus' **mapbox-gl-qml** plugin
(`import MapboxMap 1.0`, package `mapboxgl-qml` in SailfishOS:Chum), the
same renderer Pure Maps uses. They are in the **Chum build only**, and only
when the plugin is installed. The Harbour build keeps the raster map.

Facts about the plugin below come from its source at tag 3.2.2
(`src/qquickitemmapboxgl.h`, `api.md`) and from Pure Maps 3.5.1 (`qml/Map.qml`,
`rpm/harbour-pure-maps.spec`).

## Design: MapLibre only paints

`MapView` keeps doing everything else: gestures, view state, synchronous
coordinate maths, and the QML overlays (route line, pins, position). With a
vector source it stops loading tiles. A `Loader` puts
`qml/chum/VectorLayer.qml`, a `MapboxMap`, under the overlays and binds it to
MapView's state.

Why not hand the map to MapboxMap, as Pure Maps does:

- MapboxMap converts coordinates **only asynchronously**
  (`queryCoordinateForPixel` → `replyCoordinateForPixel`, `trackLocation` →
  `locationChanged`). SailMaps' overlays, follow mode and tap handling all
  convert synchronously. Rewriting them around replies would mean a second
  code path for every overlay.
- MapboxMap's gesture area has no rotate gesture. MapView's has one.
- Raster and vector maps behave the same, and everything except the base
  layer is tested off device as before.

### Matching the two scales

MapView's `zoom` is for a 256 px world scaled by `pixelRatio`. MapLibre's
`zoomLevel` is for 512 px tiles in its own logical pixels, and the plugin
says not to assume how those relate to Qt pixels (api.md, `pixelRatio`). So:

```
zoomLevel = view.zoom + zoomOffset
```

`zoomOffset` is calibrated from the plugin's `metersPerPixel` (meters per Qt
pixel at the centre, reported after each render) against MapView's, at the
same latitude. The scale is linear in 2^zoom, so a single correction
converges. Other settings:

- `center` is set to the coordinate under the item's middle, because MapView
  may put its own centre lower on screen while navigating.
- `bearing` passes through unchanged: both mean "the direction that points
  up", with the map turned counter-clockwise (api.md: "The direction of the
  rotation is counterclockwise").
- `pitch` is 0, which keeps the flat-map maths exact.

`test/qml/tst_vector.qml` checks these against a stub `MapboxMap`
(`test/silica-stub/MapboxMap`). The stub reports scale the way the plugin does
and uses a deliberately odd map-to-Qt pixel ratio, so a calibration that
assumed a ratio would fail. The checks cover scale within 0.3 % after zooming
and panning, the off-centre middle, the bearing, and switching back to raster.

## Styles

| id | style | terms |
|---|---|---|
| `openfreemap` | `https://tiles.openfreemap.org/styles/liberty` | no key, no request limit; credit "© OpenMapTiles, Data from OpenStreetMap"; offline downloads only in small areas (≤ 3000 tiles, ≤ 50 MB each), so no bulk |
| `osmscout-vector` | `http://127.0.0.1:8553/v1/mbgl/style?style=osmbright` | local, offline: OSM Scout Server's Mapbox GL endpoint (its `README.api.md`) |

The settings menu lists these styles only when the plugin is present
(`TileSources.ids(true)`). If a vector style was saved earlier and the
plugin was removed later, `Backend.tileSource` falls back to the default
raster source.

## Packaging

- `main()` (Chum) sets `vectorMapsAvailable` if any QML import path has
  `MapboxMap/qmldir`. The plugin is optional; the spec does not require it.
- Harbour: `MapboxMap` is not on the QML allowlist. The spec deletes
  `qml/chum/` from the Harbour package, `tools/check-harbour-imports.py`
  skips it, and `vectorMapsAvailable` is always false.
- Pure Maps does get vector maps into the Jolla Store, by bundling the plugin
  and `libQMapLibre` under `/usr/share/<app>/lib` with an extra QML import
  path and RPATH (its spec, `%if jollastore`). SailMaps could do the same
  later. It needs a build of QMapLibre in CI and a check that the validator
  accepts it.

## Not verified yet

- Rendering on a device. MapLibre Native 11+ needs **OpenGL ES 3.0**. Which
  core the Chum `qmaplibregl` package is built on, and so whether a given
  phone can run it, is [UNVERIFIED]. Pure Maps runs it on current Sailfish
  phones.
- That OpenFreeMap's Liberty style renders correctly in this plugin is
  [UNVERIFIED] here, but Pure Maps ships the same style URL.
- Day and night variants, and labels in the user's language
  (`styleJson` rewriting, as Pure Maps does) are next.
