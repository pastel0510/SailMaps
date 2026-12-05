# Offline maps with the CoMaps core

SailMaps can search and route with no network, using CoMaps' own C++
routing and search engine on CoMaps' own maps. It all runs inside the app:
no second app and no local server. This is phase 3 of the roadmap
(`02-architecture.md`). The build questions were settled by the spike in
`03-comaps-core-spike.md`.

## What the user sees

- **Menu → Offline maps.** Lists the installed maps with their size, a
  download in progress (tap it to cancel), and "update available" when a map
  is older than the build's map version. Each map's context menu offers
  Update and Delete.
- **Pull down → Download maps.** CoMaps' catalogue of 1,166 regions, grouped
  by country and searchable. The names are in the UI language where CoMaps
  has them, else English. Tapping a region queues it for download.
- **"Use for search and routes"** sets both providers to *Offline maps
  (CoMaps)*. They can also be chosen in Settings, next to the online ones.
- **Settings → Offline maps:** a map server of one's own, which replaces
  CoMaps' mirrors.

Builds without the core (no `CONFIG+=comaps`) show none of this. A provider
saved earlier then falls back to the default.

## How it fits together

```
qml/api/CoMaps.js            geocoder + router module (Providers.md contract)
   │ cfg.engine (Backend passes the context property)
src/comaps/comapsengine.*    QObject: route()/search()/cancel() -> signals; one worker thread
src/comaps/comapscore.*      the only code that includes CoMaps headers (C++23)
src/comaps/mapdownloader.*   catalogue (countries.txt) + .mwm downloads
CoMaps static libraries      routing, search, storage, indexer, ... + ICU, all linked in
/usr/share/harbour-sailmaps/comaps/   data files (~8 MB)
~/.local/share/org.sailmaps/SailMaps/maps/   downloaded .mwm files
~/.config/org.sailmaps/SailMaps/CoMaps/      CoMaps' settings.ini
```

### Why the core sits behind a plain C++ interface

CoMaps needs C++23. The app builds as C++11 against Qt 5.6. `comapscore.h`
uses only the standard library. `comapscore.cpp` gets its own compile rule
in `comaps.pri`, with `-std=gnu++23`, CoMaps' include paths, and the flags
the libraries were built with (`defines.txt`). Nothing else in the app sees
a CoMaps type.

### Engine details

- **Platform setup.** `Core::PrepareEnvironment` runs before anything
  touches CoMaps' `Platform`, which reads these settings once:
  - `MWM_RESOURCES_DIR` points at the data files.
  - `MWM_WRITABLE_DIR` points at the maps directory.
  - `LANG` is set to `C.UTF-8` if it is empty, because search crashes
    without a locale.
  - `XDG_CONFIG_HOME` points into the app's own config directory, and only
    while `Platform` is constructed. CoMaps makes `$XDG_CONFIG_HOME/CoMaps`
    there and throws if it cannot. Sailjail does not allow `~/.config/CoMaps`.
- **Maps.** Every `*.mwm` in the maps directory is registered.
  - `World` and `WorldCoasts` are only searched, never routed on.
  - A point is assigned to a map by CoMaps' region polygons
    (`packed_polygons.bin`). A map that is not a CoMaps region, such as the
    test map, is matched by its bounding box instead.
- **Routing.** Uses `IndexRouter` with cross-map routing over all
  registered maps.
  - **Profiles.** car, bicycle and foot.
  - **Headings.** A heading on the first waypoint (during a reroute) becomes
    the start direction.
  - **Maneuvers.** `GetTurnsForDisplay()` gives the turns. `TurnItem::m_index`
    is the vertex in the polyline. Turn types map onto `MANEUVER_TYPES`; for
    example, `ExitHighwayToRight` becomes `keep-right` and `LeaveRoundAbout`
    becomes `roundabout-exit`.
  - **Added maneuvers.** A synthetic `depart` is added first. CoMaps has no
    turn for intermediate waypoints, so each subroute end becomes a
    `waypoint`.
  - **Timings.** A time per vertex (`timeAt`) lets `CoMaps.js` fill each
    maneuver's `duration`.
  - **Instructions.** CoMaps' own sentences are used in English and
    Finnish, the `sound-strings` that ship. Where CoMaps has none (the
    start), the app's `Instructions.js` supplies the sentence.
  - **Avoid options.** tolls, motorways and ferries are not passed yet.
    CoMaps keeps them in its settings file. Settings says so.
- **Search.** Uses `search::Engine`, biased to about 20 km around the map
  centre.
  - **Categories.** Result categories come from the classificator
    (`amenity-pharmacy` becomes `amenity/pharmacy`).
  - **Reverse geocoding.** Not offered yet (`reverse: false`).
- **Threads and cancel.** All CoMaps work runs on one worker thread, and
  requests queue in order. `cancel(id)` stops a running route through its
  `RouterDelegate`, or a search through its `ProcessorHandle`. A request
  still waiting in the queue is dropped. A cancelled request never answers.

### Map downloads

The scheme is CoMaps' own, from `libs/platform/downloader_utils.cpp`:

```
<server>/maps/<map_series>/<v>/<id>.mwm
```

- `map_series` and `v` come from the `countries.txt` shipped with the build,
  so the app only fetches maps its engine reads.
- Each file is written as `<id>.mwm.download`, checked against the
  catalogue's size and SHA-1, and only then renamed. The engine never sees a
  partial or damaged map.
- On a network error the next mirror is tried.
- The mirrors are CoMaps' list (`private.h`, `DEFAULT_URLS_JSON`). Requests
  carry the app's User-Agent.

**Open question:** CoMaps' servers are run for the CoMaps apps. Before a
store release, ask the CoMaps community whether a third-party app may use
them, or point the default at a mirror of our own. The server is a setting
either way.

## Building

```
tools/comaps/fetch.sh WORK                    # pinned commit (COMAPS_COMMIT), newer 3party releases (3party-pins.txt), patches, generated data
tools/comaps/build-sfos.sh WORK aarch64       # in the SDK image, ~20 min -> WORK/prebuilt-aarch64
cp -r WORK/prebuilt-aarch64 harbour-sailmaps/comaps-prebuilt
cd harbour-sailmaps && mb2 -t SailfishOS-5.2.0.15-aarch64 build
```

- **Spec.** The spec adds `CONFIG+=comaps` by itself when
  `comaps-prebuilt/lib/librouting.a` exists. Otherwise the app builds without
  offline maps, as before.
- **The prebuilt.** `tools/comaps/package.sh` makes it, with:
  - all the static archives, linked in one `--start-group`;
  - CoMaps' headers, plus the boost and 3party headers `comapscore.cpp`
    reaches;
  - the data files the engine opens. The list was found with `strace` on the
    test:
    - `classificator.txt`, `types.txt`, `drules_proto_walking_light.bin`;
    - `categories.txt`, `countries.txt`, `countries_meta.txt`;
    - `packed_polygons.bin`, `editor.config`, `subtypes.csv`;
    - `icudt75l.dat`;
    - the English and Finnish `sound-strings` and `countries-strings`;
  - CoMaps' licence and `copyright.html`.
- **Build flags.** The libraries are built position-independent, because
  the app links as PIE. On 32-bit targets they use `-D_FILE_OFFSET_BITS=64`,
  which is carried to `comapscore.cpp` through `defines.txt`.
- **Harbour.** The only system libraries added are libz, libdl and
  libpthread, all allowed. ICU is static, with its data file installed with
  the app. CI runs Jolla's validator on the RPMs that contain the core.
- **CI** (`.github/workflows/build.yml`):
  - The `comaps-core` job builds the prebuilt for aarch64, armv7hl and
    i486. The result is cached until the pinned commit, the scripts or the
    SDK release change, so the 20 minutes are paid once.
  - The `build` job unpacks it before `mb2`.
  - The `test` job builds the core for the desktop (`build-host.sh`, about
    5 minutes, also cached) and runs the engine tests.

## Starting on a phone: what crashed 0.1.34

Release 0.1.34 crashed on opening on a Jolla Phone (2026), although the same
binary got through start-up in the SDK's emulation. Three things about how
the CoMaps core is linked can do that, and all three are now prevented:

- **Thread-local data at the start of the executable.** The Jolla Phone's
  Mali GPU driver runs through libhybris. Its linker puts the thread-local
  data of every Android library it loads at `TPIDR_EL0 + 0` onwards
  (`tls_tp_base` is 0 in `hybris/common/q/linker.cpp`), and bionic's slots
  at `TPIDR_EL0 + 0x10..0x38`. With glibc on aarch64, the executable's own
  thread-local block starts at `TPIDR_EL0 + 0x10`, so those libraries share
  its start. If it is not 0 there, the driver crashes as soon as Qt creates
  the GL context (SuperTuxKart hit the same:
  github.com/JimKnopfIoT/supertuxkart-sailfishos). Protobuf's arena put
  `{-1, NULL}` there. Now:
  - CoMaps is built with `GOOGLE_PROTOBUF_NO_THREADLOCAL` (`build-sfos.sh`,
    `build-host.sh`, and `defines.txt` for the app's own compile);
  - `comapscore.cpp`, the first object linked, puts 4 KiB of zeros first,
    room for the Android libraries' own thread-local data;
  - `build.yml` fails a build with anything but zeros in the first 4 KiB of
    its thread-local data.
- **CoMaps' renderer.** A drape object that happened to contain a copy of a
  standard-library function made the linker take in the whole renderer:
  OpenGL ES, Vulkan, FreeType, HarfBuzz and their static initialisers.
  `comaps.pri` leaves `libdrape.a` and `libvulkan_wrapper.a` out, and
  `build.yml` fails a binary that refers to GL or Vulkan.
- **Exported copies of system libraries.** The app is linked with
  `-rdynamic`, so it exported its static FreeType and co., which then stood
  in for the system's own inside Qt and fontconfig. `-Wl,--exclude-libs,ALL`
  keeps the archives' symbols private.

Start-up is also more forgiving now:
- If CoMaps' Platform cannot be set up, offline maps are unavailable and
  the app runs on the online services, instead of aborting.
- If the D-Bus name cannot be registered and nobody else holds it, the app
  runs without the D-Bus service instead of quitting silently.

CI installs the built i486 RPM in the SDK and starts the real app
(`test/silica-run/start-app.sh`). It cannot reproduce the phone's GPU driver.
If an RPM still fails on a phone, run `harbour-sailmaps` in the Terminal app
and `devel-su coredumpctl info harbour-sailmaps`: the crashing thread and the
backtrace say where.

## Tests

| Test | Proves |
|---|---|
| `test/comaps/tst_comaps.cpp` | the real engine on CoMaps' test map `minsk-pass.mwm`: car, foot and bicycle routes match the spike's CLI (4,544 m, 455 s, 141 points); via points, heading, a place outside the maps, cancel, address and category search, re-scan after a delete |
| same, `realMap()` | in CI, a **current** map (Andorra) fetched from CoMaps' servers as the app does: it registers, routes by car and on foot, and searches. Skipped when no server answers |
| `test/mapdownloader/` | catalogue and names, URL scheme, queue, falling back to the next mirror, a damaged download is rejected, 404, cancel, delete |
| `test/qml/tst_providers.qml` | `CoMaps.js` passes the same conformance checks as every other provider (through `FakeCoMaps.qml`); the real engine's route (`test/comaps/fixture-route-car.js`) satisfies the contract and is navigable; options, cancel, no engine, registry filtering |
| `test/pageload` | Offline maps and Download maps pages instantiate (fake engine and downloader) |
| `test/cpp` | the app's C++ layer compiles and links with `CONFIG+=comaps` |

Not verified: a device run, speed and memory on a phone, a whole country
(Andorra is small), and cross-map routes between two downloaded regions.
