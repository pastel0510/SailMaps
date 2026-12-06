# Offline map display: options kept open

Status: option 2 is being tried (December 2026); see below. The focus is a working app first. Offline
search and routing are built in (CoMaps core, docs/05-comaps-offline.md);
drawing the map offline still needs OSM Scout Server, as before.

## OSM Scout Server: use, don't fork

Research of 2026-12-05 (github.com/rinigus/osmscout-server and its import
scripts):

- Maintained by one person. 3.1.7 was released 2026-05-30, and the last
  commit is from 2026-08. It is in SailfishOS:Chum, not in Harbour: it is a
  separate server with D-Bus/systemd activation and bundled libraries.
- GPL-3.0. Linking it in would make SailMaps' binary GPL-3.0. Its MIT parts
  (geocoder-nlp, libpostal, Valhalla) could be taken without that.
- Its value is its map data. That is built by its author on a 128 GB-class
  server (planet import with Nominatim, Planetiler and Valhalla) and hosted
  on data.modrana.org. A fork would need its own pipeline and hosting. The
  vector tiles were last refreshed 2026-06; before that, 2023.

So SailMaps keeps it as an optional external backend (Settings), and does
not fork it.

## Ways to draw the map offline with no outside dependency

1. **Protomaps PMTiles + MapLibre (Chum build).** Protomaps publishes daily
   planet builds; a region can be cut out with HTTP range requests
   (`pmtiles extract`), so there is no pipeline of our own. Rendered by
   mapbox-gl-qml (docs/04-vector-maps.md). First check: does the Chum
   MapLibre read PMTiles or MBTiles? If not, the app serves the tiles to it
   itself. Data ODbL, schema credit to Protomaps.
2. **CoMaps' drape renderer on the .mwm maps already downloaded.**
   *Milestone 1 done (2026-12-06):* drape drew `minsk-pass.mwm` in CoMaps'
   style on the build machine, without CoMaps' Framework
   (`tools/comaps-render-spike/`). Next: the generated symbols (POI
   icons), the same test on the phone (libhybris EGL, GL ES 3.2), then a
   Qt Quick item showing drape where maps are downloaded, online tiles
   elsewhere. Adds about 4-5 MB of code and 3-6 MB of data (styles,
   symbols, fonts); drape needs GL ES 3.1+, Mali-G610 has 3.2. One
   download per region, and possibly Harbour-compatible. Nobody has put drape
   in a Qt Quick item yet (it needs GL ES 3, its own render threads, and a
   QQuickFramebufferObject). It is also what was linked in by accident in
   0.1.34 (docs/05-comaps-offline.md), so it must come back on purpose.
3. **Karry's OSM Scout** (github.com/Karry/osmscout-sailfish) is a very
   active offline maps app for Sailfish with monthly data: worth following,
   or working with, rather than copying.
