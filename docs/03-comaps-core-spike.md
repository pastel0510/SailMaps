<!-- Spike done 2026-12-05 against the CoMaps GitHub mirror at c6892e10ce0b. Everything below was observed in this session unless marked [UNVERIFIED]. -->

# CoMaps core on Sailfish OS: build spike

Date: 2026-12-05. Question: can CoMaps' non-rendering core (MWM reading, routing, search) be built as libraries for a Sailfish OS app, and what does it take?

## Answer in short

**Yes.**
- The core libraries build with CMake on the desktop (Ubuntu 24.04, GCC 13.3).
- They also build inside the Sailfish OS 5.2 platform SDK for **aarch64 and armv7hl** with its GCC 13.4, against **Qt 5.6**.
- A 136-line C++ CLI links them and does car, bicycle and foot routing plus name, category and address search on an MWM. It works on the desktop, and the aarch64 and armv7hl builds work under the SDK's qemu.
- The aarch64 binary's `NEEDED` list is `libQt5Network.so.5 libQt5Core.so.5 libz.so.1 libstdc++.so.6 libm.so.6 libgcc_s.so.1 libc.so.6`. **Every one of those is on the Harbour allowlist.** Everything else (ICU, protobuf, expat, jansson, pugixml, opening_hours and the rest) is linked statically.

**What it takes:**
- A 7-hunk CMake patch adding a `SAILFISH` switch.
- Two configure-time shims: Qt6 mapped to Qt5, and a Python protobuf version stub.
- Desktop GL headers, needed only so `libs/drape` compiles.
- Building ICU from CoMaps' `3party/icu` instead of using system ICU.
- `-D_FILE_OFFSET_BITS=64` on armv7hl.

No C++ source change was needed for Qt 5.6 or GCC 13.4.

**Two runtime pitfalls were found:**
- A crash in search when `LANG` is unset.
- A routing assertion path that needs a `cross_mwm` section, which only the old test MWM lacks.

**Not tested:**
- A current (2026, format v12) CoMaps country MWM: the CoMaps CDN was blocked from this machine.
- Running on a real device.

---

## 1. Source and environment

| Item | Value |
|---|---|
| CoMaps source | `git clone --depth 1 https://github.com/comaps/comaps` (GitHub mirror). `codeberg.org` was refused by this machine's proxy (`CONNECT tunnel failed, response 403`). |
| Commit | `c6892e10ce0b313110ddbbce21b62c4181c18949`, 2026-12-04, the same commit as `01-research-comaps.md` |
| Host | Ubuntu 24.04, GCC 13.3.0, CMake 3.28.3, Ninja 1.11.1, 4 cores |
| Sailfish SDK | Docker image `coderus/sailfishos-platform-sdk:5.2.0.15` |
| SDK targets | `SailfishOS-5.2.0.15-{aarch64,armv7hl,i486}` |
| SDK compilers | `aarch64-meego-linux-gnu-gcc (GCC) 13.4.0 20250605 (Sailfish OS gcc 13.4.0-1)`; the armv7hl compiler is the same version |
| SDK CMake | 3.31.8 |
| SDK Qt | `qt5-qtcore-devel-5.6.3+git60` |
| Map CDN | Every CoMaps mirror listed in `private.h` was refused by the proxy (403): mapgen-fi-1, cdn-fi-1, cdn-us-1, cdn-us-2, firewall-gateway.de, openstreetmap.fr, unfoxo.it. |
| Jolla package repos from inside the container | `zypper` could not refresh `releases.jolla.com`, so `libicu-devel` and `boost-devel` could not be installed into the target. Neither package was present in the target. |

Because the CDN was blocked, all runtime tests use **`data/minsk-pass.mwm`**, the test map shipped in the CoMaps repo:
- Size 801 kB.
- MWM format **v10**, data version 210811.
- Contains a small central-Minsk extract with sections `routing`, `sdx`, `addr`, `restrictions`, `roadaccess`, `centers` and others.
- It has **no `cross_mwm` section**.

---

## 2. Which CMake targets and options

### Options
There is no "core only" option. The relevant switches, from `cmake/OmimOptions.cmake` and the top-level `CMakeLists.txt`, are:
- `-DSKIP_QT_GUI=ON`: skips `qt/` and drops the Qt Widgets/Gui/OpenGL/Svg/Xml components. Only Qt `Core` and `Network` are still searched for.
- `-DSKIP_TESTS=ON`
- `-DSKIP_TOOLS=ON`
- `-DUSE_CCACHE=OFF`
- `CMAKE_UNITY_BUILD`, which is ON by default.

`libs/drape`, `drape_frontend`, `map` and `shaders` are still *configured*, but they are not *built* unless you ask for those targets.

### Targets
Building `routing search storage` builds everything needed. The dependency closure, read from the `libs/*/CMakeLists.txt` files and confirmed by the build, is:

```
search  -> editor, ge0, indexer, kml, storage, i18n, coding, geometry, base, openlocationcode
routing -> indexer, kml, platform, routing_common, traffic, transit, i18n, opening_hours
storage -> mwm_diff(bsdiff), platform, routing_common, monocypher, cppjansson
indexer -> coding, drape (!), geometry, i18n, platform, protobuf, storage(private)
coding  -> expat, succinct, ICU::uc, ICU::i18n, minizip, zlib, cppjansson(jansson)
platform-> Qt::Core, Qt::Network (Linux), monocypher
drape   -> FreeType, HarfBuzz, ICU, expat, stb_image, vulkan_wrapper, OpenGL::GL (Linux)
```

### The drape dependency
**Important wart:** `indexer` and `kml` link `drape` as PUBLIC, but they only `#include "drape/color.hpp"` (`indexer/route_relation.hpp`, `kml/types.hpp`). The consequences:
- drape must *compile*, which needs FreeType, HarfBuzz and GL headers.
- No drape object is pulled into the final link. The host CLI links without FreeType, HarfBuzz or GL; see `NEEDED` in section 4.

A proper port would cut this edge, for example by moving `dp::Color` into `base` or `coding`.

---

## 3. Desktop (host) build

### Host packages
```
apt-get install qt6-base-dev libicu-dev libharfbuzz-dev libfreetype-dev libgl1-mesa-dev \
  zlib1g-dev libboost-dev jq libxrandr-dev libxinerama-dev libxcursor-dev libxi-dev
```
- The X11 dev packages are needed only because `3party/glfw` is configured for `dev_sandbox`, even though it is never built.
- Python protobuf `>=3.20,<4` is checked at configure time. The scripts create `src/.venv` with protobuf 3.20.3, because the host's `python3` is 3.13 with protobuf 5.

### Submodules
Fetched with `--depth 1`; only these:
- `3party/protobuf/protobuf`, `expat`, `jansson/jansson`, `gflags`, `pugixml/pugixml`, `utfcpp`, `fast_double_parser`, `glaze`, `Vulkan-Headers`
- `glfw`, `imgui/imgui`, `glm`, `just_gtfs`, `fast_obj`
- `tools/kothic`
- `3party/harfbuzz/harfbuzz`: drape includes `3party/harfbuzz/harfbuzz/src/hb.h` by path even when system HarfBuzz is used.

Not fetched:
- `boost`: the distro's 1.83 headers were copied into `3party/boost/boost`. All CoMaps boost use is header-only.
- `icu`, `freetype`: system libraries were used for the desktop build.
- `googletest`, `osmctools`, `jndcrash`, `CMake-MetalShaderSupport`.

### Generated data
These steps come from `configure.sh`, minus the World map download, symbol generation and the recursive submodule update:
- `tools/unix/generate_json_strings.sh`
- `generate_categories.sh`
- `generate_desktop_ui_strings.sh`: generates `libs/platform/localized_types_map.cpp`, which `platform` needs.
- `generate_drules.sh` (kothic): produces `classificator.txt`, `types.txt` and `drules_proto*.bin`. These are needed at runtime by `classificator::Load()`.

### Commands
See `tools/comaps-spike/01-fetch-and-prepare.sh` and `02-build-desktop.sh`.
```
cmake -S src -B build-host -G Ninja -DCMAKE_BUILD_TYPE=Release \
  -DSKIP_QT_GUI=ON -DSKIP_TESTS=ON -DSKIP_TOOLS=ON -DUSE_CCACHE=OFF
cmake --build build-host -j4 --target routing search storage
```
Configure took 2 s. The build was 78 Ninja steps: **1 min 11 s wall** (user 3 min 56 s).

Release mode means `-O3 -flto=auto -fno-fat-lto-objects -ffast-math` plus a unity build. Because of LTO, most code generation happens at the final link: linking the CLI took **47 s**.

### 3party libraries compiled
- jansson, bsdiff-courgette, minizip, pugixml, open-location-code, protobuf (lite runtime, `3party/protobuf`)
- stb_image, monocypher, vulkan_wrapper, expat, succinct, opening_hours

gflags is configured but was not built for these targets.

### Static library sizes, host
These are LTO IR archives, so they are not comparable with real object code; the aarch64 sizes in section 5 are the meaningful ones. Total: 112 MB.

| Library | Size |
|---|---|
| routing | 19.0 MB |
| search | 16.9 MB |
| indexer | 14.9 MB |
| opening_hours | 13.7 MB |
| editor | 11.0 MB |
| drape | 7.9 MB |
| platform | 5.8 MB |
| storage | 4.0 MB |
| transit | 3.9 MB |
| geometry, base, coding | about 2.2 MB each |
| everything else | under 1.6 MB each |

---

## 4. The CLI

Source: `tools/comaps-spike/comaps_cli.cpp`. Link scripts: `03-build-cli.sh` (host) and `05-build-cli-sfos.sh` (SDK).

### How it uses the core
- `classificator::Load()`, then a `FrozenDataSource`.
- `RegisterMap(platform::LocalCountryFile::MakeForTesting(name))`.
- **Routing:**
  - `routing::IndexRouter(vehicleType, loadAltitudes, parentNameFn, pointToCountryFn, countryRectFn, NumMwmIds, m4::Tree, TrafficCache, dataSource)`, then `CalculateRoute(Checkpoints(a,b), ...)`.
  - Then `Route::GetTotalDistanceMeters/GetTotalTimeSec/GetPoly/GetTurnsForDisplay("en")`.
  - The pattern is copied from `libs/routing/routes_builder/routes_builder.cpp`. With one MWM, the country callbacks are trivial lambdas.
- **Search:**
  - `search::Engine(dataSource, GetDefaultCategories(), *CountryInfoReader::CreateCountryInfoGetter(GetPlatform()), Engine::Params("en", 1))`.
  - `Engine::Search(SearchParams{query, viewport, position, m_onResults})`, waiting for `Results::IsEndMarker()`.
  - This follows `libs/search/search_tests_support/test_search_request.cpp`.
- **Paths** come from the env vars `MWM_RESOURCES_DIR` (CoMaps `data/`) and `MWM_WRITABLE_DIR` (the folder with the `.mwm`), which `platform_linux.cpp` honours.

Link line, in the style a qmake `.pro` would use:
```
g++ -std=c++23 -O2 -flto=auto -ffast-math -DRELEASE -DNDEBUG ... comaps_cli.cpp \
  -Wl,--start-group <30 .a files> -Wl,--end-group  $(pkg-config --libs Qt6Core Qt6Network) -licui18n -licuuc -licudata -lz -lpthread
```

### Host binary
- 7.2 MB, or 5.8 MB stripped.
- `NEEDED`: `libQt6Core.so.6 libicui18n.so.74 libicuuc.so.74 libz.so.1 libstdc++ libm libgcc_s libc`.
- Qt Network, FreeType, HarfBuzz and GL are not needed at all.

### Results on the host (minsk-pass.mwm)
```
$ comaps_cli minsk-pass route car 53.8835 27.5300 53.8960 27.5700
Loaded minsk-pass: format v10 (data version 210811), bounds 52.38807,26.00464 .. 55.02289,29.49280, init 0.016 s
Route result: NoError in 0.012 s
Distance: 4544 m, ETA: 455 s, polyline points: 141
Steps (12):
  TurnLeft          'Суражская улица'       Turn left onto Суражская улица      (+1023 m)
  TurnSlightRight   'Суражская улица'       Keep right onto Суражская улица     (+43 m)
  TurnLeft          'улица Толстого'        Turn left onto улица Толстого       (+171 m)
  ...  TurnRight 'Московская улица', TurnRight 'Бобруйская улица', ExitHighwayToRight 'Ульяновская улица',
  ...  TurnRight 'Красноармейская улица', ..., ReachedYourDestination  You have arrived
```
- Foot: `NoError`, 3544 m, 2567 s, 168 points, 38 steps, in 0.054 s.
- Bicycle: `NoError`, 4002 m, 1098 s, 158 points, 29 steps, in 0.044 s.
- Each step has a turn enum, the street names, `m_distMeters` and a ready English `m_textualInstruction`.
- `m_distFromStartMeters` came back as 0 in every step in this call path. Use `m_distMeters` or the polyline index.

```
$ comaps_cli minsk-pass search "Независимости 4" 53.89 27.55
Search 'Независимости 4': 2 results in 0.069 s
  Фундаментальная библиотека БГУ | praspiekt Niezaliežnasci, 4, minsk-pass | 53.89364,27.54731
  Главный корпус БГУ             | praspiekt Niezaliežnasci, 4, minsk-pass | 53.89386,27.54686
$ comaps_cli minsk-pass search "pharmacy" 53.89 27.55     -> 10 results in 0.063 s (Pharmacy N13, Pharmacy N19, Аптека №4, ...)
$ comaps_cli minsk-pass search "cafe" ...                 -> 10 results (category search via categories.txt)
$ comaps_cli minsk-pass search "Беларусбанк" ...          -> 10 results with addresses
$ comaps_cli minsk-pass search "Bobruiskaya" ...          -> 0 results (Latin transliteration of the street name did not match)
```
The addresses are transliterated through ICU into the "en" locale.

### Runtime data files opened
Checked with `strace`. All are from CoMaps `data/`:

| Used by | Files |
|---|---|
| Routing | `classificator.txt`, `types.txt`, `drules_proto_walking_light.bin` (read by the classificator loader), `sound-strings/en.json/localize.json` |
| Search, in addition | `categories.txt`, `countries.txt`, `countries_meta.txt`, `packed_polygons.bin` (5.0 MB), `editor.config`, `subtypes.csv`, `countries-strings/en.json/localize.json` |
| Target build, in addition | `icudt75l.dat` (1.3 MB, ICU data for transliteration) |

**Without World/WorldCoasts:** search logs `Can't find World map file` and `Can't load cities boundaries`, then continues. City-level search needs `World.mwm`, 53.6 MB per `countries.txt` [UNVERIFIED how badly search degrades without it].

### Problems found

1. **Missing `cross_mwm` section.**
   - Every route first failed with `InternalError`: `Can't find section: minsk-pass.mwm cross_mwm`.
   - Cause: `CrossMwmGraph::GetTwinFeature()` (`libs/routing/cross_mwm_graph.cpp`) reads the `cross_mwm` section without checking that it exists. It is called from `SingleVehicleWorldGraph::CheckAndProcessTransitFeatures`, found with gdb `catch throw`.
   - Real country MWMs generated by CoMaps carry `cross_mwm`, so this only affects the test map [UNVERIFIED with a 2026 MWM].
   - A 3-line guard (`tools/comaps-spike/minsk-pass-no-cross-mwm.patch`) fixed it. All routing results above use that patch.
2. **Search crash when `LANG` is unset.**
   - Search **segfaults** when the environment has no `LANG`.
   - `localisation::PrioritizedMapLanguageIndexes` → `GetMapLanguageIndexes()` calls `.front()` on an empty system-language list (`libs/i18n/localisation.cpp`).
   - With `LANG=en_US.UTF-8` it works. A Sailfish app has `LANG` set [UNVERIFIED under sailjail], but a provider should set the locale explicitly or guard this.
3. **Platform construction touches the filesystem.**
   - The constructor creates `~/.config/CoMaps/` (`QStandardPaths::GenericConfigLocation` + `"CoMaps"`) and throws if it cannot.
   - It reads `settings.ini` from there and logs a warning when the file is missing.
   - Under sailjail, an app can normally write only its own `~/.config/<org>/<app>` [UNVERIFIED for this path]. A Sailfish build will need a small platform patch, or `XDG_CONFIG_HOME` pointed into the app's own directory.
   - The resources and writable dirs can already be set through `MWM_RESOURCES_DIR` and `MWM_WRITABLE_DIR` (`qputenv` before first use).

---

## 5. Sailfish SDK build (aarch64; armv7hl see end of section)

### What had to change
All changes are in `tools/comaps-spike/`. The first four rows are in the 7-hunk `sfos-cmake.patch`, which adds a `-DSAILFISH=ON` switch.

| Problem in the SDK | Fix used in the spike |
|---|---|
| `find_package(ICU)`, `Freetype` and `harfbuzz` are system packages on Linux. The target has no `libicu-devel` or `harfbuzz-devel`, and Harbour forbids system ICU anyway. | Patch: with `SAILFISH`, skip the system lookups and build `3party/icu`, `3party/freetype` and `3party/harfbuzz` statically, as CoMaps already does for Android and iOS. Needs the `3party/icu/icu` submodule (315 MB checkout) and FreeType; FreeType was fetched from `github.com/freetype/freetype` at the pinned commit because gitlab.freedesktop.org was blocked. |
| `dev_sandbox`, `generator`, `tools`, glfw, imgui and libtess2 are configured on every Linux desktop build, and glfw needs X11/RandR headers. | Patch: skip them when `SAILFISH`. |
| `3party/vulkan_wrapper` defines `VK_USE_PLATFORM_XLIB_KHR` on Linux, which needs `X11/Xlib.h`. | Patch: not when `SAILFISH`. |
| Release builds force `CMAKE_INTERPROCEDURAL_OPTIMIZATION`. The sb2 target has no `gcc-ar` and no LTO plugin for `ar`, so linking the static libs failed: "Error running link command: no such file or directory". | Patch: no LTO when `SAILFISH`. |
| `find_package(Qt6 ...)` is hard-coded, with a minimum version of 6.4.0. | **No patch.** `shims/qt6-shim/Qt6/Qt6Config.cmake` maps `Qt6::Core` and `Qt6::Network` to `Qt5::*`. The platform sources (`platform_qt.cpp`, `platform_linux.cpp`, `http_thread_qt.cpp`, `gui_thread_qt.cpp`, `secure_storage_qt.cpp`) then **compiled unchanged against Qt 5.6.3**. |
| The configure step checks that `python3 -c "import google.protobuf"` gives 3.20 or later; the SDK has no python protobuf. | `shims/pyshim/google/protobuf/__init__.py` with `__version__ = "3.20.3"`. Real protobuf is only needed to generate drules, which is done on the host. |
| `drape` links `OpenGL::GL` and includes `<GL/gl.h>` on Linux. The target has GLES2/GLES3 headers but no desktop GL. | Patch: drop `OpenGL::GL` for `SAILFISH`. Copy the host's Khronos `GL/` and `KHR/` headers into the build so drape compiles. Nothing from drape is linked. A real port should cut the `indexer → drape` edge instead. |
| sb2 does not see `/workspace` inside the container. | Mount the spike dir at `/home/mersdk/workspace`. |

### Commands
See `04-build-sfos.sh` and `05-build-cli-sfos.sh`.
```
docker run --rm --privileged -v SPIKE:/home/mersdk/workspace -v tools/comaps-spike/shims:/home/mersdk/shims:ro \
  coderus/sailfishos-platform-sdk:5.2.0.15 bash -c '
  cd /home/mersdk/workspace; export PYTHONPATH=/home/mersdk/shims/pyshim
  sb2 -t SailfishOS-5.2.0.15-aarch64 cmake -S src -B build-sfos-aarch64 -G "Unix Makefiles" \
    -DCMAKE_BUILD_TYPE=Release -DSAILFISH=ON -DSKIP_QT_GUI=ON -DSKIP_TESTS=ON -DSKIP_TOOLS=ON -DUSE_CCACHE=OFF \
    -DCMAKE_CXX_FLAGS="-isystem /home/mersdk/workspace/gl-headers" \
    -DCMAKE_PREFIX_PATH=/home/mersdk/shims/qt6-shim -DQt6_DIR=/home/mersdk/shims/qt6-shim/Qt6
  sb2 -t SailfishOS-5.2.0.15-aarch64 cmake --build build-sfos-aarch64 -j4 --target routing search storage'
```

### Result
- Configure succeeded (13.5 s). The **clean build succeeded in 22 min 59 s wall** on 4 cores, using make inside sb2 with no LTO.
- That time includes ICU, FreeType and HarfBuzz; the target has no `ninja`.
- There were compiler warnings, mostly in ICU, but **no errors and no source changes**.

### Static library sizes, aarch64
Real object code, -O3, no LTO. Total **34 MB**.

| Group | Library sizes |
|---|---|
| CoMaps libs | routing 4.7 MB, search 4.0 MB, indexer 3.9 MB, editor 2.8 MB, platform 2.5 MB, drape 2.0 MB, storage 1.1 MB, transit 1.0 MB, base 0.7 MB, coding 0.6 MB, ge0 0.5 MB, geometry 0.5 MB, kml 0.4 MB, routing_common 0.4 MB, i18n 0.2 MB, others under 0.2 MB |
| 3party | icuuc 2.3 MB, harfbuzz 1.7 MB, opening_hours 1.3 MB, freetype 0.9 MB, icui18n 0.6 MB, protobuf 0.5 MB, pugixml 0.3 MB, stb_image 0.2 MB, expat 0.2 MB, jansson 0.2 MB, others under 0.1 MB |

### CLI for aarch64
- Linked inside sb2 against `libicui18n.a` and `libicuuc.a` from the 3party build.
- ICU's `stubdata` symbol `icudt75_dat` lives in `icui18n`, so the two archives must be in one `--start-group` … `--end-group`.
- Size: **12.5 MB, or 9.9 MB stripped**. `ELF 64-bit LSB executable, ARM aarch64`.

`NEEDED`:
```
libQt5Network.so.5 libQt5Core.so.5 libz.so.1 libstdc++.so.6 libm.so.6 libgcc_s.so.1 libc.so.6
```
- Symbol versions required go up to `GLIBCXX_3.4.32` (GCC 13), `CXXABI_1.3.9`, `GLIBC_2.38` and `Qt_5`.
- **No `Qt_5_PRIVATE_API` symbols.**
- The binary therefore needs the GCC 13 libstdc++ of SFOS 5.x. Whether SFOS 5.0 and 5.1 devices ship it is [UNVERIFIED].

It runs under the SDK's qemu-aarch64 (`sb2 -t SailfishOS-5.2.0.15-aarch64 ./comaps_cli ...`) and gives the same results as the host:
```
Route result: NoError in 0.967 s      Distance: 4544 m, ETA: 455 s, polyline points: 141   (same 12 steps)
Search 'Независимости 4': 2 results in 0.731 s   (same two БГУ buildings, "praspiekt Niezaliežnasci, 4")
Search 'pharmacy': 10 results in 1.194 s
```
- Timings are under qemu emulation, so they say nothing about device speed.
- Transliteration works, which shows the bundled ICU 75 is loading `icudt75l.dat` from the resources dir.

### armv7hl
- **First attempt failed.** `libs/coding/internal/file64_api.hpp:22: static assertion failed: FileReader and FileWriter require 64-bit file operations`. On 32-bit glibc, `off_t` is 4 bytes unless `_FILE_OFFSET_BITS=64` is set; CoMaps only special-cases 32-bit Android.
- **Fix:** add `-D_FILE_OFFSET_BITS=64` to `CMAKE_C_FLAGS`/`CMAKE_CXX_FLAGS` and to the CLI compile. `04` and `05` do this for `armv7hl`.
- **Second attempt:** the clean build succeeded in **20 min 19 s** wall, with no errors.
  - Static libs total 25 MB.
  - CLI: 9.7 MB, or **7.1 MB stripped**. `ELF 32-bit LSB executable, ARM, EABI5`.
  - `NEEDED`: the same as aarch64 plus `ld-linux-armhf.so.3`, which is on the allowlist.
- **Under qemu-arm**, results match aarch64:
  - car: `NoError`, 4544 m, 455 s, 141 points;
  - foot: 3544 m, 2567 s;
  - search `Независимости 4`: 2 results, the same БГУ buildings.

---

## 6. Harbour check

Allowlist: `harbour-sailmaps/tools/allowed_libraries.conf`.

| Dependency | How it ends up | Harbour |
|---|---|---|
| Qt5Core, Qt5Network | system, shared | allowed |
| libz, libstdc++, libm, libgcc_s, libc, (libpthread, libdl) | system, shared | allowed |
| ICU 75 (uc, i18n) | **static**, from `3party/icu`; data file `icudt75l.dat` shipped as a resource | fine, nothing shared |
| protobuf (lite), expat, jansson, pugixml, minizip, succinct, opening_hours, open-location-code, monocypher, bsdiff, utfcpp, glaze, fast_double_parser, boost (headers) | static or header-only | fine |
| FreeType, HarfBuzz, stb_image, vulkan_wrapper | static, compiled only because of drape; **no object reaches the binary** | fine (better: do not build them) |
| OpenGL / GL headers | not linked | fine |
| Qt5Positioning (if `platform/location_service` is used later) | system | allowed |

**No dependency was found that cannot be bundled or statically linked.**
- All the 3party code is under permissive licences per `data/copyright.html` (ICU, MIT/BSD, zlib, BSL, Apache). The core itself is Apache-2.0, so NOTICE and attributions must ship.
- The `rpmvalidation.sh` from the SDK image was not run on a real RPM; no RPM was built.

---

## 7. Blockers, risks, open items

1. **Map files.**
   - The CDN could not be reached from here, so routing and search are proven only on a 2021-era v10 test MWM.
   - The CoMaps 2026 maps are format v12, and the reader is the same code, but this is [UNVERIFIED].
   - Cross-MWM routing (`LeapsOnly`, `cross_mwm`) and World.mwm city search are not tested.
   - Policy on third-party apps using the CoMaps CDN is still [UNVERIFIED] (see 01-research).
2. **Build cost.**
   - About 20 to 23 minutes for each architecture in the SDK, on 4 cores (aarch64 22 min 59 s, armv7hl 20 min 19 s).
   - ICU (115 .cpp files listed in `3party/icu/CMakeLists.txt`; `icui18n` has `UNITY_BUILD OFF`) is a large share of that [UNVERIFIED exact split]. Unity build is on.
   - For Harbour RPM builds on the SDK this is tolerable but slow. Consider prebuilding the static libs once per CoMaps update and committing only a build script.
3. **The `drape` and `indexer` coupling** drags FreeType, HarfBuzz and GL headers into a non-rendering build. It is easy to cut upstream (`dp::Color` only); worth proposing to CoMaps.
4. **Platform layer assumptions:**
   - the settings dir `~/.config/CoMaps` (sailjail);
   - an empty-locale crash;
   - `GuiThread` uses Qt events, so a real app needs a running `QCoreApplication`, which a QML app has anyway. The CLI did not need one.
5. **Patch maintenance.** CoMaps moves fast: the top-level tree was reorganised into `libs/` recently. The `SAILFISH` patch is small (7 hunks, 4 files) but will need rebasing. Upstreaming a `PLATFORM_SAILFISH`/"core only" switch would be the durable fix.
6. **Not done:**
   - no device run;
   - no RPM or `rpmvalidation`;
   - no `storage` downloader test (which also needs Qt Network);
   - no TTS: the strings exist in `sound-strings/*.json`.

---

## 8. Recommendation for SailMaps

**Use the CoMaps core as an offline provider behind the existing `Providers.js` contract, through a small C++ QML module linked statically into the app.**

1. **`CoMapsEngine` (C++ `QObject`).**
   - Owns the `Platform` setup (`MWM_RESOURCES_DIR` pointing to `/usr/share/harbour-sailmaps/comaps-data`, `MWM_WRITABLE_DIR` pointing to the app's data dir) and `classificator::Load()`.
   - Owns one `FrozenDataSource` with every downloaded MWM registered, plus the `CountryInfoGetter`.
   - Runs routing on a worker thread and search on `search::Engine`'s own thread.
   - Exposes `route(waypoints, profile, avoid)` and `search(query, lat, lon)` as async methods returning JS objects through signals.
2. **`api/CoMaps.js`.**
   - A module registered in `ROUTERS` and `GEOCODERS` with `local: true`.
   - Maps `Route::GetPoly()` to `points`, and `GetTurnsForDisplay()` to `maneuvers`. `CarDirection` and `PedestrianDirection` map onto `MANEUVER_TYPES` (TurnLeft → `left`, TurnSlightRight → `slight-right`, ExitHighwayToRight → `keep-right`, EnterRoundAbout / LeaveRoundAbout → `roundabout` / `roundabout-exit`, ReachedYourDestination → `arrive`). The first step needs a synthetic `depart`.
   - `m_textualInstruction` gives `instruction`; `m_toRoad.m_name` gives `street`; `m_exitNum` gives `exit`.
   - `finishRoute()` then validates it like any other module.
   - The route length cross-check needs the step index to polyline index mapping; derive it from `RouteStepInfo::m_index` [UNVERIFIED semantics: `Route::m_routeSegments` is 1-based per the comment in `route.cpp`].
3. **Packaging.**
   - Link the CoMaps static libs into the main executable. A separate `.so` under `/usr/share/harbour-sailmaps/lib` also works, but adds nothing.
   - The `NEEDED` set stays within the allowlist, as shown above.
   - Ship about 7 to 8 MB of data:
     - `classificator.txt`, `types.txt`, one `drules_proto_*.bin` (about 0.5 MB), `categories.txt` (0.65 MB), `countries.txt`, `countries_meta.txt`, `packed_polygons.bin` (5.0 MB), `icudt75l.dat` (1.3 MB), `editor.config`, `subtypes.csv`;
     - only the needed languages of `sound-strings` (12 KB for en) and `countries-strings` (140 KB for en).
   - World/WorldCoasts (about 62 MB) should be downloaded rather than bundled.
4. **Maps.**
   - Download `.mwm` files with SailMaps' own Qt downloader, using the URL scheme `<server>/maps/<map_series>/<version>/<id>.mwm`.
   - Pin `countries.txt` and `MAP_SERIES` to the CoMaps commit you build from.
   - Reuse `storage` later if its downloader proves usable.
   - Ask the CoMaps community before using their CDN.
5. **Build.**
   - Keep a script like `tools/comaps-spike/04-build-sfos.sh` that builds the static libs for aarch64 and armv7hl from a pinned CoMaps commit with the `SAILFISH` patch.
   - Then let the app's qmake/spec link them.
   - Upstream the patch, or better, a "core only" CMake option plus the drape decoupling.

**Why this rather than OSM Scout Server:**
- It works inside the Harbour sandbox: no second daemon, no `localhost` server.
- It uses the same maps and turn texts as CoMaps.

**The cost:** about 10 MB (aarch64) or 7 MB (armv7hl) of stripped binary, about 8 MB of data, and a 20 to 23 minute dependency build per architecture per CoMaps update.

**Next steps:**
1. Verify with a real 2026 country MWM, including cross-border routing.
2. Then run on a device.

---

## 9. Files

All scripts live in `tools/comaps-spike/`; no source or build output is kept. Run `01` → `02` → `03` for the host, and `01` → `04` → `05` for Sailfish.

| File | What it does |
|---|---|
| `01-fetch-and-prepare.sh SPIKE_DIR` | Clones the source, fetches the submodules listed above (plus ICU and FreeType for the SDK), copies boost headers, applies both patches and generates data. |
| `02-build-desktop.sh SPIKE_DIR` | Host configure and build. |
| `03-build-cli.sh SPIKE_DIR [BUILD_DIR]` | Links `comaps_cli`. Also used inside sb2 by `05`. |
| `04-build-sfos.sh SPIKE_DIR [aarch64\|armv7hl] [targets]` | SDK configure and build. |
| `05-build-cli-sfos.sh SPIKE_DIR [arch]` | Links the CLI in the SDK and prints `NEEDED`. |
| `comaps_cli.cpp` | The CLI. |
| `sfos-cmake.patch` | The `SAILFISH` CMake switch. |
| `minsk-pass-no-cross-mwm.patch` | The test-MWM-only routing guard. |
| `shims/qt6-shim/Qt6/Qt6Config.cmake` | Maps Qt6 targets onto Qt5. |
| `shims/pyshim/google/protobuf/__init__.py` | Satisfies the protobuf version check. |

The scripts were edited as problems were found, so not every one was re-run end to end in its final form:
- `01` was run in pieces. The ICU/FreeType fetch and patch-apply steps were added after the fact, from the commands actually used.
- `04` and `05` were last run in their final form for armv7hl only. The aarch64 build ran before the `_FILE_OFFSET_BITS` line was added.

The spike workspace was `/tmp/claude-0/s/382427635222/scratchpad/comaps-spike/` (`src/`, `build-host/`, `build-sfos-aarch64/`, `maps/`, logs); it is temporary.
