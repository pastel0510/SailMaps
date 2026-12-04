<!-- Research done 2026-12-04 from the CoMaps GitHub mirror at c6892e10ce0b and the cloned Sailfish projects listed below. Items marked [UNVERIFIED] could not be confirmed from a primary source in that session. -->

# CoMaps and the Sailfish OS mapping ecosystem: research for "SailMaps"

Research date: 2026-12-04.

**Method.** I read the CoMaps source directly from a shallow clone of the GitHub mirror `github.com/comaps/comaps`, at commit `c6892e10ce0b`, dated 2026-12-04. The proxy blocked `codeberg.org` (CONNECT 403). The clone is at `comaps`. I also cloned these Sailfish repos into ``:
- `rinigus/pure-maps`
- `rinigus/osmscout-server`
- `rinigus/mapbox-gl-qml`
- `Karry/osmscout-sailfish`
- `otsaloma/whogo-maps`
- `sailfishos/sdk-harbour-rpmvalidator`

No downloaded code was executed. I only ran grep, cat and `python3 -I` JSON parsing on the data files.

**Limits on what I could check.** In this session most non-GitHub websites could not be fetched: comaps.app, the OSM wiki, forum.sailfishos.org, nlnet.nl, linuxphoneapps.org and forums.ubports.com. The CoMaps map CDN hosts were also refused (403). For those topics I relied on web-search summaries, and the text says so. Anything marked **[UNVERIFIED]** I could not confirm from a primary source.

Paths written as `libs/...`, `data/...` and so on are relative to the CoMaps repo root.

---

## 1. CoMaps: history, licence, governance, releases, platforms

### History
- **Lineage:** MAPS.ME (Mail.Ru) → Organic Maps (2020, by former MAPS.ME developers; run by Organic Maps OÜ, an Estonian company) → CoMaps (2025).
- **Why it forked:** governance and transparency concerns about Organic Maps OÜ.
  - On 21 March 2025, Organic Maps community contributors sent an open letter privately to the shareholders. It was made public on 16 April 2025. The letter asked for a governance structure guaranteeing that the project stays not-for-profit, plus transparency about donations and finances.
  - Episodes cited by critics include an undisclosed affiliate partnership and alleged misuse of donations. These are allegations from one side; the company's response is under-represented in the sources I found.
  - The negotiations stalled. The fork was announced in May 2025, and the name "CoMaps" was confirmed by a public vote that ended on 20 May 2025.
  - Sources:
    - https://www.comaps.app/news/2025-04-16/1/
    - https://www.comaps.app/news/2025-05-12/3/
    - https://openletter.earth/open-letter-to-organic-maps-shareholders-a0bf770c
    - https://lwn.net/Articles/1024387
    - https://itsfoss.com/news/organic-maps-fork-comaps/
    - https://en.wikibooks.org/wiki/MAPS.ME_to_Organic_Maps/OM_Crisis
    - https://alternativeto.net/news/2025/5/organic-maps-contributors-fork-project-as-concerns-over-governance-and-transparency-grow
- **Launch milestones:**
  - Android preview on Codeberg on about 1 June 2025.
  - F-Droid on about 19 June 2025.
  - General availability on Google Play and the App Store announced on about 3 July 2025.
  - Linux build on Flathub since about end of January 2026.
  - Sources:
    - https://en.wikipedia.org/wiki/CoMaps
    - https://alternativeto.net/news/2025/7/organic-maps-fork-comaps-launches-on-major-app-stores-for-ios-and-android
    - https://community.openstreetmap.org/t/announcing-comaps-navigate-with-privacy-discover-more-of-your-journey/132197
    - The Flathub date comes from a search summary of the OSM wiki and is [UNVERIFIED in primary source].
- CoMaps builds its own maps and does not depend on Organic Maps infrastructure. See section 3 for the map servers.

### Licence
- **Code: Apache-2.0** (`LICENSE`).
- `NOTICE` lists the copyright holders: "Copyright 2020 My.com B.V. (Mail.Ru Group), Copyright 2025 Organic Maps Contributors, Copyright 2026 CoMaps Contributors".
- Third-party code in `3party/` and `tools/` keeps its own licences. Full attributions are in `data/copyright.html`.
- **Map data** is OpenStreetMap, under ODbL, so attribution is required.
- Apache-2.0 allows SailMaps to embed the core under any licence, including GPL, provided you keep NOTICE and attribution.

### Governance
- Repo: https://codeberg.org/comaps/Governance (linked from the README).
- Stated principles: community decision-making, transparency, not-for-profit, open source.
- **Money:** handled through Open Collective (https://opencollective.com/comaps), with Platform 6 as the fiscal host according to Wikipedia, and through Liberapay.
- **Decision-making:** still being formalised.
  - Issue #164 says "we lack a formal decision-making process": https://codeberg.org/comaps/Governance/issues/164
  - PR #175 "Adopt new governance model", based on Codeberg e.V.'s model with Members and constitutional votes: https://codeberg.org/comaps/Governance/pulls/175
  - Fiscal-host polls: issues #163 and #166.
  - A non-profit or co-op legal entity was "in progress" according to the sources I found. **[UNVERIFIED whether one has been formed by Dec 2026]**
- Contributors coordinate on Zulip.

### Current release
`packaging/app.comaps.comaps.metainfo.xml` lists these recent releases:

| Version | Notes |
|---|---|
| **2026.11.07** (latest in repo) | Dark-mode contrast, Hazardous Areas, "?reviews" search keyword, split Tanzania/Vietnam/Malaysia/China-Guangdong maps, OSM data of 5 Nov plus weekly updates |
| 2026.10.05 | Add-review link on place page |
| 2026.08.31 | Switching between transport-specific map styles, favourite names on map, font size setting |
| 2026.07.16 | Mangrove user reviews on place page, EV / disabled-parking counts |
| 2026.06.05 and 2026.05.06 | "Check for updates" button and weekly map updates |

- Map series and data version in this commit: `data/countries.txt` has `"v": 261105` and `"map_series": "2026.10.27"`. `private.h` has `MAP_SERIES "2026.10.27"`.
- Release tags look like `v2026.10.05-19`: https://codeberg.org/comaps/comaps/releases

### Platforms
- Android: Google Play `app.comaps.google`, F-Droid `app.comaps.fdroid`, IzzyOnDroid, Obtainium.
- iOS and macOS: App Store id 6747180809.
- Linux desktop: Flathub `app.comaps.comaps`.
- Android Auto and CarPlay.
- The metainfo file says the Linux build "does not yet have feature parity with the Android and iOS versions, and has not yet been optimised for mobile devices".
- Windows builds are possible from source (`docs/INSTALL_DESKTOP.md`).

---

## 2. Repository architecture

The top level was recently reorganised: the core libraries now live under `libs/`.

| Path | Role |
|---|---|
| `libs/base/` | Macros, logging, containers, string utils, Levenshtein DFA, caches |
| `libs/coding/` | Readers and writers, varint, compression, `files_container` (the MWM container), succinct structures, geometry coding |
| `libs/geometry/` | Points, rects, mercator, polylines, triangulation helpers |
| `libs/indexer/` | Reads MWM features. Includes the classificator (`classificator.cpp`), drawing rules (`drawing_rules.cpp`, `drules_struct.proto`), feature decoding (`feature.cpp`, `feature_data.cpp`), the scale index (`scale_index.hpp`), the `MwmSet`/`DataSource` registry, the search trie, rank tables, centers table, cities boundaries, metadata and reviews loading |
| `libs/drape/` | Low-level graphics abstraction over OpenGL ES 3 / Metal / Vulkan. Covers buffers, textures, glyph manager (FreeType + HarfBuzz shaping), batcher, overlay tree (label collision), GPU programs |
| `libs/drape_frontend/` | Map scene. FrontendRenderer and BackendRenderer threads, tile reading and feature styling (rule drawers), route renderer, my-position controller, user marks (bookmarks, tracks), traffic and transit renderers, 3D buildings, animations, GUI widgets (ruler, compass) |
| `libs/shaders/` | GLSL ES 3.00 shaders (`GL/*.glsl`, preprocessed by `gl_shaders_preprocessor.py`; version string `#version 300 es`), plus Metal shaders |
| `libs/map/` | **Framework**, the facade that apps call (`framework.cpp/hpp`). Also `bookmark_manager`, `routing_manager`, `search_api`, `place_page_info`, `gps_tracker` and `gps_track_*` (track recording), `elevation_info` and `track_statistics`, `isolines_manager`, `traffic_manager`, `transit/`, `power_management/`, `mwm_url` (deep links / `cm://` API) |
| `libs/routing/` | Routing engine: IndexRouter, A* (`base/astar_algorithm.hpp`), cross-MWM, turns, TTS text, RoutingSession (follow and reroute), speed cameras, maxspeeds, restrictions, road access, transit graph |
| `libs/routing_common/` | Vehicle models: `car_model`, `bicycle_model`, `pedestrian_model`, `decoder_model` (TraFF location decoding) |
| `libs/search/` | Offline search: processor, geocoder, pre-ranker, ranker, reverse geocoder, house numbers, postcodes, UTM/MGRS and lat/lon parsing, bookmark search |
| `libs/storage/` | Map download manager: `countries.txt` tree, download queue, `map_files_downloader` (metaserver, server list), diffs, country-info getter (point → region) |
| `libs/platform/` | OS abstraction: paths, settings, HTTP (Qt, curl or Apple), location service (`location_service/qt_location_service.cpp` uses QtPositioning), localisation, measurement units, secure storage, ed25519 crypto (`platform/crypto`) |
| `libs/kml/` | Bookmark and track model and serialisation: KML text, binary KMB (`serdes_binary*`), GPX (`serdes_gpx.cpp`); versioned types v3 to v9 |
| `libs/editor/` | Built-in OSM editor: OAuth2 (`osm_auth`), changesets, `editor.config`, opening-hours UI model, notes, reviews (`review.cpp`) |
| `libs/traffic/` | Traffic info and speed groups (legacy MAPS.ME traffic format, plus TraFF message decoding in progress; see section 4) |
| `libs/transit/` | GTFS-based transit (experimental) and subway-layer data, `world_feed` |
| `libs/tracking/` | Archival or reporting of tracks (legacy MAPS.ME tracking protocol) |
| `libs/descriptions/` | Wikipedia-description section reader |
| `libs/ge0/` | Short-URL (ge0) encoding for shared places |
| `libs/mwm_diff/` | Binary MWM diffs (bsdiff/courgette) |
| `libs/i18n/`, `libs/std/`, `libs/testing/`, `libs/qt_tstfrm/`, `libs/pyhelpers/`, `libs/cppjansson/` | Support libraries |
| `generator/` | Map generator (`generator_tool`): OSM to MWM |
| `tools/` | `python/maps_generator` (pipeline orchestrator), `python/mwm` (MWM dumper), skin generator, kothic (MapCSS style compiler), topography/isolines generator, translation tools |
| `data/` | Styles (`data/styles/{default,outdoors,walking,cycling,driving,vehicle,public-transport,...}/{light,dark}`), `countries.txt`, borders, `mapcss-mapping.csv`, `classificator.txt`, `editor.config`, translations (`data/translations/{sound-strings,categories-strings,countries-strings}`), symbols, fonts |
| `qt/` | Desktop app (Qt Widgets): `mainwindow.cpp`, `draw_widget.cpp`, `search_panel.cpp`, `place_page_dialog_*`, `editor_dialog.cpp`, `bookmark_dialog.cpp`, `routing_settings_dialog.cpp`, `update_dialog.cpp` (downloader), `qt_common/` (map widget and GL context factory) |
| `android/`, `iphone/`, `xcode/` | Mobile UIs. The Android Java package is still `app.organicmaps` |
| `dev_sandbox/` | GLFW/ImGui rendering sandbox |
| `3party/` | Vendored dependencies (below) |

Architecture overview: `docs/STRUCTURE.md`. Click-to-place-page flow: `docs/internals/From-ClickTheMap-To-OpenPlacePageDialog.md`.

### Language standard and toolchain
- **C++23 and C23.** `CMakeLists.txt` sets `CMAKE_CXX_STANDARD 23`, `CMAKE_C_STANDARD 23` and `CMAKE_CXX_EXTENSIONS OFF`.
- In practice the library-level C++23 usage is light. A grep found:
  - none of `std::print`, `ranges::to`, `flat_map`, `std::expected`, deducing-`this`, `views::zip` or `enumerate`;
  - `std::format` in 2 files;
  - `std::byteswap` in 1 file;
  - plenty of C++20 (`contains`, `starts_with`, concepts and the like).
- **CMake ≥ 3.25.3** (`cmake_minimum_required`). The docs still mention 3.22.1.
- **GCC ≥ 10 is enforced** (`cmake/OmimConfig.cmake`), but `-std=c++23` effectively needs GCC 11+ (as `c++2b`), and `std::format` needs GCC 13. Clang is supported.
- Release builds use `-O3`, LTO and `-ffast-math`. Unity builds and precompiled headers are optional.

### Build system and dependencies
- CMake, with `configure.sh` to bootstrap submodules, Boost headers, a Python venv (protobuf) and World MWMs.
- Submodules in `3party/`: boost (headers), ICU, FreeType, HarfBuzz, expat, protobuf, jansson, pugixml, glm, utfcpp, fast_double_parser, glaze, gflags, googletest, just_gtfs, Vulkan-Headers, glfw, imgui, fast_obj.
- Vendored libraries: agg, minizip, succinct, opening_hours, open-location-code, kdtree++, libtess2, stb_image, monocypher (ed25519), bsdiff-courgette, and others.
- Almost everything is statically linked into the app. That suits Harbour, which disallows most shared system libraries (section 8).

### Qt desktop app
- **Qt6 only.** `find_package(Qt6 ...)` with `MINIMUM_REQUIRED_QT_VERSION 6.4.0`, components Core, Network, Widgets, Gui, Xml, Svg, OpenGL, OpenGLWidgets.
- Qt usage in the core is small and confined to `libs/platform/`, about 750 lines across 5 files:
  - `platform_qt.cpp`, `platform_linux.cpp`
  - `http_thread_qt.cpp` (QNetworkAccessManager)
  - `gui_thread_qt.cpp`
  - `location_service/qt_location_service.cpp` (QGeoPositionInfoSource)
- All the Qt classes used there also exist in Qt 5.6.

### Graphics requirements
- `dp::ApiVersion` in `libs/drape/drape_global.hpp` has only three values: `OpenGLES3`, `Metal` and `Vulkan`. **OpenGL ES 2 support is gone.**
- The Android manifest declares `glEsVersion 0x00030000`.
- The Qt app asks for an OpenGL ES context: `QSurfaceFormat::OpenGLES` with version 3.0 (`qt/qt_common/helpers.cpp`, `map_widget.cpp`). It logs a critical error if the context is not GLES.
- Vulkan is used on Android (`3party/vulkan_wrapper`, `data/vulkan_shaders`). The Linux and Qt path is GL-only.
- On Linux, `libs/drape/gl_includes.hpp` includes desktop `<GL/gl.h>`/`glext.h` with `GL_GLEXT_PROTOTYPES`. The Android path uses `GLES2/gl2.h` plus a `gl3stub`.
- Rendering in the Qt app (`qt/qt_common/qtoglcontext*.cpp`, `qtoglcontextfactory.cpp`):
  - drape runs on its own threads with two shared contexts, a render context and an upload context;
  - each uses a `QOffscreenSurface` and draws into `QOpenGLFramebufferObject` front and back buffers;
  - the result is composited into a `QOpenGLWidget`.

---

## 3. Map data: MWM format, distribution, generator

### MWM container (`libs/coding/files_container.{hpp,cpp}`)
- A single file made of tagged sections.
- The first 8 bytes hold the offset of a section table at the end of the file. Each table entry is a tag, an offset and a size.
- New sections are aligned to 8 bytes.
- Sections are read with memory-mapped readers.

Section tags are defined in `defines.hpp`:

| Tag | Contents |
|---|---|
| `header` | Data header: bounds, scales, codings (`indexer/data_header.hpp`) |
| `version` | Format version and timestamp |
| `features` | Feature records |
| `offs` | Feature offsets table |
| `geom`, `trg` | Simplified line/area geometry and triangles per scale range |
| `idx` | Scale index (cell-id interval index) |
| `sdx` | Search index (trie) |
| `addr` | Feature → street table |
| `ft2place` | Feature → place table |
| `postcodes`, `postcode_points` | Postcode data |
| `cities_boundaries` | City boundaries |
| `centers` | Feature centers |
| `ranks`, `popularity` | Search ranks and popularity |
| `meta` | Metadata: opening hours, phone, website and similar |
| `descriptions` | Wikipedia text |
| `reviews` | Reviews (new in CoMaps) |
| `altitudes` | Road altitudes |
| `routing` | Index graph and joints |
| `cross_mwm` | Transition segments between MWMs |
| `restrictions`, `roadaccess`, `roadpenalty`, `maxspeeds`, `city_roads` | Routing attributes |
| `speedcams` | Speed cameras |
| `transit`, `transit_cross_mwm` | Transit data |
| `metalines` | Merged long lines |
| `isolines_info` | Contour lines metadata |
| `rgninfo` | Region info |
| `routing_world` | World-level routing |
| `traffic` | Traffic keys |
| `relations`, `rel_offs` | Relations |

- **Feature encoding** (`docs/FEATURE_STRUCTURE.md`, flagged "might be outdated"):
  - The header byte holds the type count (1 to 8), name, layer and geometry type flags.
  - Classificator types are stored as indices.
  - Point features carry coordinates inline. Lines and areas either carry inline simplified geometry for the top scale or offsets to extracted geometry blocks in `geom`/`trg` for each of 4 scale rows.
  - Coordinates are delta-encoded varints.
- **MWM format versions** (`libs/platform/mwm_version.hpp`): v1 (2011) through v11 (Sept 2020), then **v12 in June 2026** (CoMaps), which added the DecoderModel vehicle and construction types in routing.
- **Feature types:** OSM tags are mapped to CoMaps "feature types" via `data/mapcss-mapping.csv` (for example `highway|path|expert`). Only type IDs are stored, not raw tags (`docs/MAPS.md`).
- **Styles:** MapCSS under `data/styles/` is compiled by kothic into binary `drules_proto*`. Styles include `default`, `outdoors`, `walking`, `cycling`, `driving`, `vehicle` and `public-transport`, each with `_outdoor` variants and light/dark themes (`docs/STYLES.md`).

### Regions, countries.txt, versions, sizes
- `data/countries.txt` is JSON: `{"id":"Countries","v":261105,"map_series":"2026.10.27","g":[...]}`.
  - It holds a hierarchy of groups.
  - Each leaf has an `id` (for example `Germany_Berlin`), `s` (size in bytes), `sha1_base64` and `affiliations`.
  - The version `v` is a YYMMDD date.
- Totals in this commit, parsed locally: **1,166 downloadable leaf files, about 99.9 GB in total**. Examples:

| File | Size |
|---|---|
| World.mwm | 53.6 MB |
| WorldCoasts.mwm | 8.5 MB |
| Andorra | 5.3 MB |
| Luxembourg | 50 MB |
| Germany_Berlin | 112 MB |
| Estonia_East | 71 MB |
| Finland_Southern Finland_Helsinki | 139 MB |
| Finland_Western Finland_Tampere | 115 MB |
| Finland_Northern Finland | 150 MB |

- **Download URL pattern** (`libs/platform/downloader_utils.cpp`, `defines.hpp`): `<server>/maps/<map_series>/<version>/<url-encoded file>.mwm`. Example from `configure.sh`: `https://mapgen-fi-1.comaps.app/maps/2026.10.27/261105/World.mwm`.
- **Servers and metaserver** (`private.h`):
  - `METASERVER_URL "https://cdn-us-1.comaps.app"`. The app fetches `<meta>/servers`, which is JSON `{"servers":[...], "settings":{...}}` (`libs/platform/servers_list.cpp`).
  - Default mirrors (`DEFAULT_URLS_JSON`):
    - comaps.firewall-gateway.de
    - cdn-us-2.comaps.tech
    - cdn-fi-1.comaps.app
    - comaps.openstreetmap.fr
    - comaps-it1.unfoxo.it
    - comaps-cdn.s3-website.cloud.ru
    - mapgen-fi-1.comaps.app
  - Downloads use mirror ping and selection (`libs/storage/map_files_downloader_with_ping.cpp`, `pinger.cpp`).
  - The user can set a custom map server in Settings → Advanced.
- **Update check** (`libs/storage/storage.cpp`, `RunCountriesCheckAsyncSaveOnly`), added in 2026:
  1. Fetch `meta/maps.json`, which contains `{"map-series":{"2026.10.27":{"latest":<ver>,"status":"EOL"?}}}`.
  2. If the latest version is newer, download `countries.txt` for it plus `countries.txt.sig`.
  3. **Verify the Ed25519 signature** against `COUNTRIES_TXT_SIGNATURE_HEX` in `private.h`.
  4. Apply the new list. The app only accepts maps of its own `MAP_SERIES`; MWM format changes move to a new series.
- **Self-hosting:** see `docs/DEPLOY_OWN_MAP_SERVER.md`, which points to `pip install comaps-map-distributor` and the Docker image `ghcr.io/myanesp/comaps-server`.
- **Implication for SailMaps:** you can reuse CoMaps MWMs and CDN, or mirror them. Ask the CoMaps community before pointing a third-party app at their donation-funded CDN. **[Their policy on third-party clients is UNVERIFIED]**

### Generator pipeline (OSM PBF → MWM)
- Orchestrated by `tools/python/maps_generator` (see its README). The C++ work is done by `generator/generator_tool`.
- Stages are in `tools/python/maps_generator/generator/stages_declaration.py`:
  1. `StageDownloadAndConvertPlanet` and `StageUpdatePlanet`: fetch the planet PBF and convert it to o5m with osmctools.
  2. `StageCoastline`
  3. `StagePreprocess`: intermediate node, way and relation caches (`nodes.dat`, `ways.dat`, `relations.dat`).
  4. `StageFeatures`: tag translation (`generator/osm2type.cpp`, `osm2meta.cpp`, `replaced_tags.txt`, `mapcss-mapping.csv`), splitting by country polygons (`data/borders`), feature builders, collectors for cameras, restrictions, maxspeeds, roundabouts and city boundaries.
  5. `StageMwm`: per country, `StageIndex` (geometry, triangulation, scale index), the search index (`search_index_builder.cpp`), `StagePopularity`, `StageSrtm` (altitudes), `StageIsolinesInfo`, `StageDescriptions` (Wikipedia), `StageReviews`, `StageRouting` (`routing_index_generator.cpp`, cross-MWM, restrictions, road access, maxspeeds, cameras), `StageRoutingTransit`, `StageCitiesIdsWorld`, `StageRoutingWorld`.
  6. `StageMwmDiffs`, `StageCountriesTxt`, `StageStatistics`, `StageCleanup`.
- Isolines come from SRTM via `tools/topography_generator` (`docs/ISOLINES.md`). Subway layer: `docs/SUBWAY_GENERATION.md`.
- Custom maps from GeoJSON are possible (maps_generator README, "Custom maps from GeoJSON").
- An `.mwm` can be dumped with `python3 -m mwm dump_mwm` (`tools/python/mwm`).

---

## 4. Routing

### Engine
- `IndexRouter` (`libs/routing/index_router.cpp`) runs over a segment and joint graph (`index_graph.cpp`, `joint_index.cpp`) loaded from the `routing` section of each MWM.
- **Algorithm:** A* (`libs/routing/base/astar_algorithm.hpp`), including bidirectional A* (`FindPathBidirectional`/`FindPathBidirectionalEx`) with a potential (reduced-weight) heuristic.
- **World graph modes** (`world_graph.hpp`):

| Mode | Meaning |
|---|---|
| `SingleMwm` / `JointSingleMwm` | Search within the source MWM |
| `Joints` | Jump between graph joints, for speed |
| `NoLeaps` | Full graph, no shortcuts |
| `LeapsOnly` | Cross-MWM long-distance mode. Start and finish connect to all transition segments of their MWM via fake "leap" edges, and the weights between transitions come from precomputed `cross_mwm` sections |

- Leaps results are refined afterwards (`ProcessLeapsJoints`, `leaps_postprocessor.cpp`).
- Mode choice per vehicle (`index_router.cpp` around line 1805):
  - Pedestrian and transit: `NoLeaps`.
  - Bicycle: `Joints`.
  - Car: `Joints` if the MWMs are near, otherwise `LeapsOnly`.
- Cross-border helpers: `regions_router.cpp`, `cross_border_graph.cpp`, `mwm_hierarchy_handler.cpp` (penalties for crossing country borders). `absent_regions_finder.cpp` tells the UI which maps to download for a route.
- **Profiles:**
  - `VehicleType` values: `Pedestrian`, `Bicycle`, `Car`, `Transit`, `Decoder` (`vehicle_mask.hpp`).
  - `RouterType` values: `Vehicle` (car), `Pedestrian`, `Bicycle`, `Transit`, `Ruler` (straight line) (`router.hpp`).
  - Speed and permission models live in `libs/routing_common/{car,bicycle,pedestrian}_model.cpp`. Edge weights come from `edge_estimator.cpp`, using altitude for bike and foot, maxspeeds, and traffic.
- **Routing options:** avoid toll roads, motorways, ferries, dirt roads and similar (`routing_options.cpp`, UI in Settings → Routing).
- **Restrictions and access:** turn restrictions, `access=*` with time-conditional opening hours (`opening_hours_serdes.cpp`), and road penalties.
- **Transit:** pedestrian plus GTFS/subway graph (`transit_graph.cpp`, `transit_world_graph.cpp`). It is "experimental" (`docs/EXPERIMENTAL_PUBLIC_TRANSPORT_SUPPORT.md`) and in practice mostly the subway layer.
- **Traffic:**
  - `TrafficManager` (`libs/map/traffic_manager.*`) has states for disabled, stale, invalid and outdated data.
  - The new `DecoderModel` (`routing_common/decoder_model.hpp`) is "a VehicleModel suitable for TraFF location decoding", which points to ongoing TraFF (open traffic message format) integration.
  - Android has a TRAFFIC layer mode.
  - **[UNVERIFIED whether live traffic is enabled in production builds]**

### Turn generation
- `turns_generator.cpp`, `car_directions.cpp` and `pedestrian_directions.cpp` analyse junction candidates (`turn_candidate.hpp`) to build `CarDirection` values (`turns.hpp`):
  - GoStraight
  - TurnRight / Sharp / Slight, TurnLeft / Sharp / Slight
  - UTurnLeft / UTurnRight
  - EnterRoundAbout / LeaveRoundAbout / StayOnRoundAbout (with exit number)
  - ExitHighwayToLeft / ExitHighwayToRight
  - ReachedYourDestination
- There is also `PedestrianDirection`. Lanes come from `routing/lanes/`, and the lane display is shown within 500 m (`kShowLanesMinDistInMeters`).
- Street names and refs, road shields and `destination` / `destination:ref` tags are used for instructions.

### Voice guidance (TTS)
- The core **produces text**. The platform speaks it (Android TextToSpeech, iOS AVSpeechSynthesizer).
- Code:
  - `turns_notification_manager.cpp` decides when to announce, with distance thresholds per speed (`turns_sound_settings.cpp`).
  - `turns_tts_text.cpp` and `turns_tts_text_i18n.cpp` build the phrases, including language-specific grammar such as Hungarian suffixes.
- Strings: `data/translations/sound-strings/<lang>.json/localize.json`, **50 languages**. Keys include `make_a_slight_right_turn`, `make_a_right_turn`, `enter_the_roundabout`, plus `_street` / `_street_verb` variants that splice in street names, distance phrases and `then` chaining.
- Settings: TTS on/off, street names, language, volume, test voice, speed-camera alerts (`android/app/src/main/res/xml/prefs_voice_instructions.xml`).
- **For SailMaps:** Sailfish has no Harbour-allowed system TTS API, so you must bring an engine (section 8).

### Rerouting and following (`routing_session.cpp`)
- Positions are matched to the followed polyline (`base/followed_polyline.cpp`).
- When the user moves away from the route, a counter increments. Past `kOnRouteMissedCount = 10` the session triggers `RouteNeedRebuild`, with auto-reroute if enabled (`pref_enable_auto_reroute`). Without auto-reroute the user is told after more than 20 (`kAnnounceRouteMissedCount`).
- `checkpoint_predictor.cpp` handles intermediate points.
- The ETA minimum is 60 s, and there is route-completion detection.
- Position extrapolation is in `libs/map/extrapolation/`.

### Speed cameras
- Cameras are collected from OSM (`highway=speed_camera`) by `generator/camera_info_collector.cpp` and stored in the `speedcams` section.
- `speed_camera_manager.cpp` has modes `Auto`, `Always` and `Never` (`SpeedCameraManagerMode`) and beeps or announces when speeding.
- `speed_camera_prohibition.cpp` turns warnings off in countries where they are illegal.
- Speed-limit display (`pref_speedlimit`) uses the `maxspeeds` section.

---

## 5. Search (`libs/search/`)

- **Pipeline:** `Engine` → `Processor` (`processor.cpp`) → `Geocoder` → `PreRanker` → `Ranker` → `Emitter`.
  - The processor tokenises and normalises the query (`string_utils`, transliteration) and expands synonyms and categories.
  - It also catches special inputs: coordinates (`latlon_match.cpp`), UTM/MGRS (`utm_mgrs_coords_match.cpp`), Open Location Code, postcodes, house numbers, and hidden "?" commands such as the new `?reviews`.
- **Geocoder** (`geocoder.hpp`, quoted from its header comment):
  - It builds all partitions of the query into layers (POI, BUILDING, STREET, SUBURB, CITY, STATE, COUNTRY).
  - It builds a layered graph whose edges link features on adjacent layers when one lies within the other (building on street, street in city).
  - It enumerates paths through the graph (`features_layer_path_finder.cpp`, `features_layer_matcher.cpp`).
- Retrieval (`retrieval.cpp`) walks the `sdx` trie with Levenshtein DFAs for fuzzy matching (`base/levenshtein_dfa.hpp`). Localities come from `locality_finder.cpp` and `cities_boundaries_table.cpp`. Streets and houses use `house_to_street_table.cpp`, `house_numbers_matcher.cpp` and `house_detector.cpp`.
- **Modes:** Everywhere, Viewport, Downloader (search for maps to download), plus bookmark search (`search/bookmarks/`).
- **Ranking:** a hand-tuned linear model (`ranking_info.cpp`). Weights include:
  - `kDistanceToPivot = -0.95`
  - `kRank = 0.23`
  - `kPopularity = 0.42`
  - `kErrorsMade = -0.4`
  - `kMatchedFraction ≈ 0.19`
  - `kAllTokensUsed = 0.3`
  - name-score, type, POI-type and street-type tables
  - separate coefficients for category queries
- Recent releases add "more preference for nearby results". A search-quality toolkit is in `search_quality/`.
- **Categories:** `data/translations/categories-strings/` (category synonyms per language, compiled to `categories.txt`) and `data/categories_brands.txt`. The UI category list is `displayed_categories.cpp`.
- **Reverse geocoding** (`reverse_geocoder.cpp`) gives the nearest address for the place page.
- Results carry highlighting ranges (`highlighting.cpp`) and suggestions (`suggest.cpp`). Search history is optional (`pref_search_history`).

---

## 6. CoMaps UI/UX feature list (mapped for SailMaps)

Sources: the README, Android sources under `android/app/src/main/java/app/organicmaps/`, prefs XML, the Qt app, and release notes.

**Main map screen**
- Offline vector map with smooth zoom and rotate, 3D tilt, 3D buildings (setting), light and dark themes (auto, night).
- Compass and North-reset, scale ruler, zoom buttons (optional), and a My-Position button cycling through not-follow → follow → follow-and-rotate (`EMyPositionMode`).
- Layers button (`maplayer/`): **Outdoors** style, **Isolines** (contour lines), **Subway**, Traffic.
- Transport-specific styles: walking, cycling, driving, public transport (from 2026.08).
- Customisable left button (`leftbutton/`). Map labels in a chosen language, transliteration, font-size scale.
- Display of bookmark names on the map.
- Long-tap to drop a pin, or fullscreen (setting).

**Place page** (`widget/placepage/`)
- Name, type, address, coordinates in several formats (copyable), distance and direction arrow.
- Opening hours with open/closed state, phone, website, email, social links, cuisine, Wi-Fi, wheelchair, fees.
- EV charge sockets, parking capacity, second-hand info.
- Wikipedia/Wikivoyage description (offline, `descriptions` section).
- **Mangrove reviews** display and "add review".
- Buttons: route from/to, add stop, bookmark, share (ge0 link), edit in OSM.
- Elevation profile for tracks (`ElevationProfileChart`).

**Search**
- Search box with history and category grid (`SearchCategoriesFragment`).
- Results list with distance, results shown on the map, viewport re-search.
- Coordinate and plus-code input, and downloader search.

**Bookmarks and tracks** (`bookmarks/`, `libs/kml`)
- Lists (categories) with colours and icons, sorting (by type, distance, time), visibility toggles.
- Edit name, description and colour.
- Import and export **KML, KMZ, GPX**, plus share.
- Tracks with statistics and elevation profile.
- Backup settings (`prefs_backup.xml`: location, interval, history count).

**Track recording** (`location/TrackRecordingService.java`, `libs/map/gps_tracker.cpp`, `gps_track_filter.cpp`)
- Background recording. Points are filtered for accuracy under 250 m, a 10 m minimum spacing and a maximum acceleration.
- Save as a track to a list; export as GPX.

**OSM editor** (`editor/`, `libs/editor`)
- OSM login via OAuth2.
- Edit POI name (multilingual), category, address, street, opening hours (simple and advanced timetable), phones, website, cuisine, self-service.
- Add a new POI, or "add a note" for problems.
- Upload edits and see the profile with an edit counter.

**Routing UI** (`routing/`)
- Plan panel with mode selector: car, foot, bike, transit, ruler.
- Start, finish and intermediate stops (manage and reorder), route preview with time, distance and elevation for bike and foot.
- Step-by-step directions list.
- Missing-maps prompt (`RoutingMapsDownloadFragment`).
- Routing options: avoid tolls, motorways, ferries, unpaved.

**Navigation UI** (`NavigationController`, `NavigationService`)
- Next-turn icon and distance, then the following turn.
- Street name, lanes, speed and speed limit, ETA, remaining distance and time, progress.
- 3D perspective and auto-zoom (settings), keep screen on, show on lock screen.
- Voice prompts, speed-camera alerts, auto-reroute.
- Android Auto and CarPlay screens.

**Downloader** (`downloader/`)
- Tree of countries and regions with sizes, search within the downloader, "download nearby" suggestion.
- Download, cancel, delete, update all, "Check for updates" (weekly maps).
- Auto-download on browse (setting), storage location chooser, custom map server URL.
- Mobile-data policy.

**Settings** (`settings/`, `prefs_*.xml`)
- **Navigation:** routing options, 3D, auto-zoom, voice, speed limit, auto-reroute, Android Auto.
- **Map appearance:** style, 3D buildings, font scale, map language, transliteration, bookmark labels.
- **Interface:** zoom buttons, left button, app language, long-tap fullscreen.
- **Data:** storage, backup, autodownload.
- **Power:** power-saving modes (`libs/map/power_management`).
- **Privacy:** search history.
- **Advanced:** logging, custom map server.
- Units: metric or imperial.

**Misc**
- Deep-link API (`cm://`, `geo:`, `ge0`; `libs/map/mwm_url.cpp`), "What's new", FAQ, About, donate.

### Suggested SailMaps (Silica) mapping
- **Main map:** a `Page` with the map item and overlaid `IconButton`s.
- **Pull-down menu:** Search, Bookmarks, Downloader, Track recording, Settings.
- **Place page:** a `DockedPanel` (peek) that expands to a full `Page`.
- **Route planner:** a `Dialog`.
- **Navigation:** a fullscreen `Page` with a banner. The cover page (`CoverBackground`) shows the next maneuver and ETA, plus a cover action to stop navigation.
- **Downloader:** a hierarchical `SilicaListView` with a search field.
- **Settings:** `Page`s using `TextSwitch` and `ComboBox`.

---

## 7. Feasibility: CoMaps core on Sailfish OS

### Target platform facts
- **Jolla Phone (2026)** ([GSMArena](https://www.gsmarena.com/jolla_phone_5g-14342.php), [Jolla store](https://commerce.jolla.com/products/jolla-phone-sep-ii-2026), [Notebookcheck](https://www.notebookcheck.net/New-Jolla-Phone-arrives-with-SailfishOS-5-available-to-pre-order-for-EUR499.1179923.0.html)):
  - MediaTek Dimensity 7100, 4×A78 + 4×A55, **Mali-G610 MC2**, which supports OpenGL ES 3.2 and Vulkan 1.3.
  - 8 or 12 GB RAM, aarch64, Sailfish OS 5.x.
  - The exact shipping OS minor version (5.1 or 5.2) is **[UNVERIFIED]**.
  - Older Sailfish devices (Xperia 10 II–V on Adreno, Jolla C2 on Mali-G57) are also ES 3.2-capable.
- **Toolchain:**
  - Sailfish OS 5.0 (Tampella) used **GCC 10.3.1**.
  - **Sailfish OS 5.1 "Pispala"** (released to all on about 16 June 2026) and **Sailfish SDK 3.13** (July 2026) moved to **GCC 13.4.0**, with newer CMake.
  - The exact CMake version in the 5.1 target is **[UNVERIFIED]**.
  - Sources: https://forum.sailfishos.org/t/release-notes-sailfish-sdk-3-13/30094, https://forum.sailfishos.org/t/release-notes-pispala-5-1-0-11/29751, https://forum.sailfishos.org/t/sailfish-os-5-1-developer-early-access/29515 (via search summaries; the forum could not be fetched directly).
- **Qt:**
  - The system Qt is still **5.6**: https://linuxfr.org/news/nouveautes-de-sailfish-os-5-0 ("Sailfish reste coincé avec la version 5.6 de Qt").
  - Qt 5.15.14 is packaged in Chum (https://github.com/sailfishos-chum/qt5), and Qt 6.7+ is in Chum:Testing. Neither is usable for Harbour.
  - Silica is Qt5-only. There is a community "Onyx" Silica-alike for Qt6 (https://forum.sailfishos.org/t/onyx-silica-alternative-for-qt6/28772).

### Blockers and costs
1. **C++23 compiler.**
   - This is impossible with GCC 10.3 (Sailfish OS 5.0 targets).
   - It should be feasible with **GCC 13.4 (SDK 3.13, 5.1 targets)**: CoMaps uses only `std::format` and `std::byteswap` from C++23, and GCC 13 has both.
   - Target Sailfish OS ≥ 5.1 for SailMaps. The Jolla Phone ships with Sailfish OS 5.x; make sure it is 5.1 or later.
   - You may need to patch `cmake_minimum_required(3.25.3)` if the SDK's CMake is older, and maybe the odd libstdc++ gap. **Not tested here.**
2. **Qt 5.6 versus the Qt6-only CoMaps build.**
   - The core's Qt dependency is tiny: 5 platform files using QStandardPaths, QDir, QNetworkAccessManager and QGeoPositionInfoSource, all available in Qt 5.6. Replace the `Qt6::` targets with `Qt5::` for platform, or write a `platform_sailfish.cpp`.
   - Skip the whole `qt/` Widgets app. A Silica QML app is new UI work anyway.
3. **OpenGL ES 3 inside a Qt 5.6 QtQuick/Silica scene.** This is the hardest part.
   - drape needs an **ES 3.0 context** (GLSL `#version 300 es`). ES2 is no longer supported.
   - Use the Android-style include path (`GLES2/gl2.h` plus `gl3stub` or `GLES3/gl3.h`), not the desktop `GL/gl.h` Linux path in `gl_includes.hpp`.
   - Harbour allows only `libEGL.so.1` and `libGLESv2.so.2`. On libhybris, `libGLESv2` normally also exports the ES 3 entry points, and the gl3stub approach loads them through `eglGetProcAddress`.
   - Qt 5.6 on Sailfish (Wayland + hybris EGL) must hand out an ES 3 context, via `QSurfaceFormat::setVersion(3,0)` on the QQuickWindow or shared contexts. **[Not verified on device]**
   - drape uses its own render and upload threads with two shared contexts and offscreen surfaces (`qt/qt_common/qtoglcontext*.cpp`). On Sailfish's Qt 5.6 Wayland platform plugin, `QOffscreenSurface` support is uncertain; a fallback is EGL pbuffers or surfaceless contexts created by hand.
   - Composite drape's FBO texture into the scene graph with a `QQuickItem` + `QSGSimpleTextureNode`, or with `QQuickFramebufferObject`. `mapbox-gl-qml` does the latter for MapLibre on Qt 5.6, so that is a working reference pattern for GL maps in Silica.
4. **Harbour packaging.**
   - CoMaps statically links its 3party libraries, which is good.
   - The only system libraries needed would be Qt5 Core/Gui/Qml/Quick/Network/Positioning, EGL, GLESv2, libstdc++, libz, libpthread and libdl, all of which are on the allowlist (section 8).
   - Bundle data such as styles, fonts, `countries.txt` and World.mwm under `/usr/share/harbour-sailmaps/`. The default World and WorldCoasts files are about 62 MB.
   - Store downloaded MWMs under `~/.local/share/<org>/<app>/` or on the SD card (`RemovableMedia` permission).
5. **TTS.** Bring an engine, as described in section 8. The CoMaps core just emits localised strings.
6. **Build size and time.** It is a big codebase of over 13k files. Building in the SDK (scratchbox2/docker) for aarch64 takes a long time. Unity builds help. **[Build not attempted]**

### Alternative architectures
- **(a) Full port:** CoMaps core plus drape, with a Silica UI. This is the most CoMaps-like and works offline with MWMs, but carries the most risk (point 3).
- **(b) Headless core:** use CoMaps' storage, search, routing, kml and editor without drape, and render with MapLibre (mapbox-gl-qml) using online vector tiles (OpenFreeMap) or OSM Scout Server tiles. MWMs cannot be rendered by MapLibre, so offline display needs another tile source. A hybrid like this is less coherent.
- **(c) Run the CoMaps Android APK** under Jolla AppSupport. Users can already do this; it is not a native app. **[Not verified that CoMaps runs well under AppSupport]**

### Existing ports of MAPS.ME, Organic Maps or CoMaps to Sailfish and Linux phones
- **Sailfish OS:**
  - No native port of MAPS.ME, Organic Maps or CoMaps found.
  - There was a 2015 request when MAPS.ME went open source: https://together.jolla.com/question/114430/feature-request-mapsme-goes-open-source-possible-sailfish-porting
  - Nothing related turns up on forum.sailfishos.org search results. **[Searched; none found]**
- **Ubuntu Touch:**
  - Community work on running the **Organic Maps Qt desktop app** started on XWayland and later ran natively via qtubuntu.
  - Build scripts: https://github.com/pparent76/organicmap-ut (clickable, arm64, 8 commits, no releases).
  - Forum: https://forums.ubports.com/post/91819, which says it is "far from being usable" and blocked on Qt6/Mir2 and on the need for a phone-friendly UI.
  - No OpenStore listing of Organic Maps or CoMaps was found.
- **Organic Maps "ConvergentUI":** an NLnet-funded project (started January 2025) to build a touch-friendly Qt Quick/QML (Kirigami) UI for Linux: https://nlnet.nl/project/OrganicMaps-ConvergentUI/. LinuxPhoneApps (updated 2026-05-31) says the Kirigami port is funded but does not say it has shipped: https://linuxphoneapps.org/apps/app.organicmaps.desktop/. **[Code location and status UNVERIFIED]** It could be a useful reference for QML integration of drape, although it would be Qt6.
- **CoMaps Linux / Flathub:** desktop Qt6 Widgets app, not optimised for mobile, according to its own metainfo. Some phone users run it via Flathub on postmarketOS or Mobian with poor fit. **[No dedicated mobile port found]**

---

## 8. Sailfish mapping prior art and Harbour rules

### Apps
- **Pure Maps** (rinigus), https://github.com/rinigus/pure-maps, GPLv3+.
  - Latest release 3.5.1 (2026-05-30). The repo is active (last commit 2026-12-01).
  - QML (Silica or Kirigami flavours) with Python logic via PyOtherSide, and C++ parts using s2geometry.
  - Rendering via **mapbox-gl-qml** (MapLibre Native Qt).
  - Plugins in `maps/`, `routers/`, `geocoders/` and `guides/`:
    - Maps: OpenFreeMap (default since 3.4.0: Liberty/Bright/Positron), MapTiler, Mapbox, HERE, Stadia, OpenTopoMap, Digitransit, OS GB, and OSM Scout Server for offline.
    - Routers: OSRM demo, Stadia (Valhalla), HERE, MapQuest, OSM Scout Server (Valhalla offline), GPX.
    - Geocoders: Photon, OpenCage, HERE, Digitransit, OSM Scout Server.
  - Navigation with voice (picotts, mimic, flite), map-matching, and a DBus API for navigation status.
  - **Distribution:** primary via **Sailfish:Chum** (https://build.sailfishos.org/package/show/sailfishos:chum/pure-maps). A **"limited edition" is in the Jolla Store (Harbour)**.
    - The Harbour build (`rpm/harbour-pure-maps.spec`, `%if jollastore`) bundles `libQMapLibre.so.3`, the `MapboxMap` QML plugin, `libs2` and `libabsl` under `/usr/share/harbour-pure-maps/lib` with an RPATH, and excludes them from RPM Requires and Provides.
    - Sailjail desktop file: `Permissions=Internet;Location;Audio;Downloads`.
    - The in-app message (`qml/InitPage.qml`) says: *"Due to Jolla Store restrictions ... limitations include inability to provide voice prompts, display current street and speed limits through matching position to street network ... recommended to use Sailfish Chum."* The reason is that external TTS binaries and the OSM Scout Server map-matching daemon cannot be used from a sandboxed Harbour app.
- **OSM Scout Server** (rinigus), https://github.com/rinigus/osmscout-server, v3.1.7.
  - An offline server on localhost providing vector tiles (MapLibre), raster tiles (Mapnik), search (geocoder-nlp/libpostal), routing (Valhalla) and libosmscout.
  - Maps are hosted by the modRana / Masaryk University mirror and updated every 2–3 months.
  - Distributed via Chum, the OpenStore and Flathub.
- **OSM Scout for Sailfish** (Karry), https://github.com/Karry/osmscout-sailfish.
  - Native Silica app on libosmscout with offline rendering, search and routing.
  - Map styles: standard, outdoor, public transport, winter sports. Per-country databases updated monthly.
  - Contours and hillshade, GPX import/export, waypoint collections.
  - Active: **v3.2 released 2026-11-28**.
  - Packaged to Harbour rules as `harbour-osmscout`. The spec has a section "Jolla harbour rules: ship all shared unallowed libraries with the app". It **bundles Piper TTS (onnxruntime) and espeak-ng data** in `/usr/share/harbour-osmscout/`, which is the closest prior art for SailMaps' TTS.
  - Sailjail: `Permissions=Internet;Audio;Location;RemovableMedia;Documents;Downloads`.
  - Whether it is currently listed in the Jolla Store is **[UNVERIFIED]**. It is on OpenRepos/Chum.
- **mapbox-gl-qml** (rinigus), https://github.com/rinigus/mapbox-gl-qml, v3.1.0, LGPL-3.0.
  - QML bindings for **MapLibre Native Qt**, supporting Qt 5.6 (Sailfish) through 5.15 and Qt6.
  - Used by Pure Maps and Laufhelden. Packaged in Chum. A demo is at https://github.com/rinigus/mapbox-demo-sfos.
- **WhoGo Maps** (otsaloma): marked "Not maintained" since 2018 (https://github.com/otsaloma/whogo-maps). Pure Maps is its fork.
- **Poor Maps:** WhoGo's predecessor, in minimal maintenance.
- **modRana** (M4rtinK): Python multi-platform app with an older Jolla Store release. Current status **[UNVERIFIED]**. Hosts the OSM Scout Server map mirror (https://modrana.org).
- **uNav:** Ubuntu Touch navigation app with an OSM Scout Server plugin. Not a Sailfish app.
- **QtLocation on Sailfish:** Qt 5.6 QtLocation is available, and its QML imports QtLocation 5.0/5.3/5.4 are on the Harbour allowlist. But Qt 5.6 QtLocation predates the MapboxGL plugin (Qt 5.9), so it only offers raster plugins. That is why mapbox-gl-qml exists. Which geoservice plugins Sailfish installs by default is **[UNVERIFIED]**.
- **Valhalla, OSRM, GraphHopper:**
  - Valhalla runs on-device inside OSM Scout Server.
  - OSRM is used online via the demo server in Pure Maps (`routers/osrm.py` uses `http://router.project-osrm.org/route/v1/car/...`).
  - Stadia Maps provides Valhalla as a paid API.
  - No GraphHopper usage found in the Sailfish apps.

### Harbour allowlist
Primary source: https://github.com/sailfishos/sdk-harbour-rpmvalidator, last commit 2026-11-12; human-readable docs at https://docs.sailfishos.org/Develop/Apps/Harbour/Allowed_APIs/.
- **QtPositioning and QtLocation ARE allowed:**
  - `allowed_libraries.conf` includes `libQt5Positioning.so.5` and `libQt5Location.so.5`.
  - `allowed_qmlimports.conf` includes `QtPositioning 5.2/5.4` and `QtLocation 5.0/5.3/5.4`.
  - `allowed_requires.conf` includes `qml(QtPositioning)`, `qml(QtLocation)`, `qt5-qtpositioning` and `qt5-qtlocation`.
  - History: QtPositioning was allowed from May 2015 and QtLocation was added later. 2015–2019 posts said QtLocation was not allowed, so older forum answers are out of date.
- Other allowed libraries: Qt5 Core, Quick, Qml, Network, Gui, Concurrent, Multimedia, Sql, Svg, Xml, XmlPatterns, DBus, Sensors, WebSockets.
- **GL: `libEGL.so.1`, `libGLESv1_CM.so.1`, `libGLESv2.so.2`**. The heading says "OpenGL ES 1.1, 2.0 and EGL"; ES 3 entry points come through libGLESv2 on hybris.
- Also allowed: libcurl, libsqlite3, libexpat, libz, libbz2, liblzma, libxml2, libpng16, OpenSSL 3 (`libcrypto.so.3`, `libssl.so.3`), GLib, PulseAudio (`libpulse`, `libpulse-simple`, `libaudioresource`), Ogg/Vorbis, libsndfile, SDL2, Wayland client, libkeepalive (`Nemo.KeepAlive`, used to keep navigation alive with the screen off), nemonotifications, sailfishsilica, sailfishapp, mlite5, BluezQt.
- **QML imports:** Sailfish.Silica, Pickers, Share, WebView, Media, Secrets, Crypto, Contacts, Accounts, Bluetooth, Telephony; QtQuick 2.0–2.6; QtMultimedia 5.0–5.6; QtSensors (compass); QtPositioning and QtLocation; QtFeedback; Nemo.Notifications, DBus 2.0, Configuration, KeepAlive 1.2, Time; Amber.Mpris; io.thp.pyotherside 1.0–1.5.
- **Sailjail permissions:** Audio, Bluetooth, Camera, Internet, Location, MediaIndexing, Microphone, NFC, RemovableMedia, UserDirs, WebView, Documents, Downloads, Music, Pictures, PublicDir, Videos, Compatibility, Secrets, Contacts, Accounts. Required desktop keys: `Permissions`, `OrganizationName`, `ApplicationName`, plus optional `ExecDBus`.
- **Not allowed:** any other shared library from the system, such as ICU, protobuf, boost or FreeType. Ship them privately under `/usr/share/<harbour-name>/lib` with an RPATH and exclude them from `Requires` and `Provides`, as Pure Maps and OSM Scout do. A recent validator change (#189) also allows private executables in `$SHARE_NAME/libexec`.
- **No system TTS service is available to Harbour apps**, which is the main reason Pure Maps' Harbour build has no voice. Bundle a TTS engine in-process, as OSM Scout for Sailfish does with Piper/onnxruntime and espeak-ng, and play audio via QtMultimedia or PulseAudio, which are allowed.

---

## 9. Online services without keys or on free tiers

| Service | Endpoint | Key | Policy (summary) |
|---|---|---|---|
| **OSM raster tiles** | `https://tile.openstreetmap.org/{z}/{x}/{y}.png` | No | [OSMF Tile Usage Policy](https://operations.osmfoundation.org/policies/tiles/). Clear attribution "© OpenStreetMap contributors". A **valid, app-specific User-Agent** (spoofing gets you blocked); a Referer for web apps. **No bulk or prefetch downloading**: "download area for offline" features are explicitly prohibited. Cache according to HTTP headers. No SLA; can be blocked without notice. A separate [vector tile policy](https://operations.osmfoundation.org/policies/vector/) also bans bulk downloading. Not suitable as a primary source for a navigation app. |
| **OpenFreeMap** | Styles `https://tiles.openfreemap.org/styles/{liberty,bright,positron}`, vector tiles in OpenMapTiles schema | No | [openfreemap.org](https://openfreemap.org): "no limits on the number of map views or requests", no registration or keys, commercial use allowed. [ToS](https://openfreemap.org/tos/) (Feb 2025): as-is, no warranty, can change. Funded by donations, so continuity is a risk. Pure Maps defaults to it. Needs a MapLibre renderer; not usable by drape, which only reads MWM. |
| **Nominatim** (OSMF) | `https://nominatim.openstreetmap.org/search`, `/reverse` | No | [Usage policy](https://operations.osmfoundation.org/policies/nominatim/): **max 1 request/s for the whole application** (summed over all users), identifying User-Agent or Referer, **no client-side autocomplete**, no bulk or systematic queries, cache results, attribution. Can be blocked. |
| **Photon** (komoot) | `https://photon.komoot.io/api/?q=`, `/reverse` | No | Public terms: "use the API for your project, but please be fair – extensive usage will be throttled", no availability guarantee. A maintainer has described it as demo/testing. It **does allow search-as-you-type** (it is built for it), but self-host for heavy use. Used by Pure Maps. ([OSM wiki](https://wiki.openstreetmap.org/wiki/Photon), [mailing list](https://lists.openstreetmap.org/pipermail/photon/2023-June/000209.html)) |
| **OSRM demo** | `https://router.project-osrm.org/route/v1/driving/...` (car only) | No | [API Usage Policy](https://github.com/Project-OSRM/osrm-backend/wiki/API%20Usage%20Policy): best effort, can be withdrawn at any time, no heavy use; per-device polling every few seconds counts as heavy. Now operated by FOSSGIS. |
| **FOSSGIS OSRM** | `https://routing.openstreetmap.de/routed-{car,bike,foot}/route/v1/...` | No | [FOSSGIS terms](https://fossgis.de/arbeitsgruppen/osm-server/nutzungsbedingungen): **max 1 request/s**, no high-traffic sites, no mass downloading, requests logged, single server with no availability guarantee. Contact fossgis-routing-server@openstreetmap.de. |
| **FOSSGIS Valhalla** | `https://valhalla1.openstreetmap.de/route` (also `/isochrone`, `/height`, `/locate`) | No | Same FOSSGIS terms: **1 request/s**, fair use, elevation endpoint more tightly limited. Used by osm.org's directions. |
| Stadia Maps (Valhalla, tiles) | api.stadiamaps.com | Yes | Free tier for non-commercial use. **[Tier limits UNVERIFIED]** |
| CoMaps map CDN | See section 3 | No | Donation-funded community mirrors. No published third-party usage policy found. Ask the community, or self-host a mirror via comaps-map-distributor. |

**Recommendation for SailMaps:**
- Use **offline MWMs** for map, search and routing, as CoMaps does.
- Online use should be optional fallbacks only, each with a proper `User-Agent: SailMaps/<ver> (+contact URL)`:
  - Photon for typo-tolerant online search;
  - FOSSGIS Valhalla for online routing (rate-limited to 1 request/s; no polling).
- Never bulk-prefetch OSM tiles.

---

## Summary of unverified items
- Whether CoMaps has formed a legal entity, and the final state of its governance model (PR #175).
- The exact Flathub launch date (about end of January 2026, from a search summary).
- Whether CoMaps live traffic (TraFF) is enabled in production.
- CoMaps CDN policy for third-party clients.
- The Jolla Phone's shipping Sailfish OS minor version (5.1 or 5.2), and the CMake version in the SDK 3.13 / 5.1 target.
- Whether Qt 5.6 on Sailfish (Wayland/hybris) delivers ES 3.0 contexts and `QOffscreenSurface` in QtQuick apps. This must be tested on a device.
- The status and code location of Organic Maps "ConvergentUI" (NLnet), and of the Ubuntu Touch Organic Maps click (no OpenStore release found).
- The current Jolla Store listing of OSM Scout for Sailfish, and the status of modRana.
- Whether CoMaps Android runs well under Jolla AppSupport.
- I did not build or run any code.
