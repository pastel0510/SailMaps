# Off-device tests

```
./test/run-tests.sh
```

Needs desktop Qt 5 (see the header of `run-tests.sh` for the apt packages)
and Python 3. No Sailfish SDK. The exit code is the number of failed groups.

| Group | What it proves |
|---|---|
| qmllint | every `.qml` and `.js` parses |
| Harbour gate | desktop file, QML imports, linked libraries, RPM `Requires`, Sailjail permissions and theme icons are all on Jolla's allowlists |
| C++ layer compiles | `src/` builds with `-Werror`, Harbour and Chum variants (against a `sailfishapp.h` stub), and the CoMaps and voices variants when their libraries are present |
| Geo / Polyline / Navigator | projection, distances, parsing, formatting, polyline codec, the navigation state machine |
| Provider conformance | Photon, Nominatim, OSM Scout, Valhalla and OSRM answers from `mock_server.py` come out in the `Providers.md` shape; errors and timeouts |
| MapView render | tile maths and a real render to PNG, checked pixel by pixel (`check_render.py`) |
| Backend end to end | through the real C++ network factory (`qmlrun/`): search, routing, a whole navigation session with a wrong turn and reroute, arrival, User-Agent, offline cache |
| Piper voices | a voice converted for sherpa-onnx as sherpa's script would; voice downloads (with model cards) from Piper's catalogue (local HTTP server); with `SHERPA_DIR`, the built-in engine speaking through `Speech` (`voices/`) |
| Licences | the Licences page's model: components per build, GPL notice, HTML licences as text, nothing read outside the app's directory; the repository's `LICENSE` files and `tools/voices/components.txt` (`licences/`) |
| Map downloader | CoMaps map catalogue, URL scheme, queue, mirror fallback, checksum, cancel, delete, against a local HTTP server (`mapdownloader/`) |
| CoMaps engine | the real CoMaps core on CoMaps' test map: routes, via points, cancel, search (`comaps/`); needs `COMAPS_DIR`, see below |
| Page instantiation | all 25 pages and components create without errors (`pageload/`) |

## The CoMaps engine

`test/comaps/` links the real CoMaps libraries, so it needs a desktop build of
them (about 5 minutes once):

```
tools/comaps/build-host.sh ~/comaps-host
COMAPS_DIR=~/comaps-host/prebuilt SAILMAPS_TEST_MWM=~/comaps-host/prebuilt/test-maps/minsk-pass.mwm ./test/run-tests.sh
```

Without `COMAPS_DIR` that group is skipped. With `SAILMAPS_REAL_MWM`
pointing at a current map (CI fetches Andorra with `tools/comaps/fetch-map.py`)
it also routes and searches on that. Setting `SAILMAPS_COMAPS_FIXTURE=test/comaps`
rewrites `fixture-route-car.js`, the real engine's route that
`tst_providers.qml` checks `CoMaps.js` against.

## The built-in voice engine

`test/voices/` always tests voice conversion and downloads. With sherpa-onnx
for the desktop it also runs the real engine:

```
tools/voices/fetch-sherpa.sh x86_64 ~/sherpa-host
SHERPA_DIR=~/sherpa-host ./test/run-tests.sh
```

`SAILMAPS_REAL_PIPER` pointing at a folder with a Finnish Piper voice adds a
run with that voice (CI downloads `fi_FI-harri-low`).

## What the Silica stub can and cannot prove

`silica-stub/` provides the Sailfish.Silica and Nemo types the app uses, with
the real property names and types (checked against Silica's own QML sources).
It catches typos, missing properties and binding errors. It does not show what
the app looks like on a phone: layout, theme colours and gestures need a
device or the SDK emulator.

## Mock server

`mock_server.py <port>` answers the services' real request shapes. It records
each call (path, query, body, User-Agent) at `/__calls`; `/__reset` clears
them; `/slow` never answers, for timeout tests.

## With the real Silica (`silica-run/`)

`test/silica-run/run.sh <outdir>` runs the app with Sailfish's own Silica
and Qt 5.6 inside the Sailfish SDK's i486 target, rendering with Mesa's
software GL into a headless Weston 9 (the last Weston with `wl_shell`, which
Qt 5.6 needs). It drives a tour of the screens (`tour.json`: evaluate JS in
the app, wait, screenshot) against the mock server, and fails on a failed
step or any QML warning. It needs docker and network for the SDK container.
CI runs it on every push; the screenshots are uploaded and also printed into
the job log as a base64 tarball (see the workflow for how to decode it).

What it found that the stub could not: Silica's `Button` does not stretch to
`preferredWidth`, so the route panel's mode buttons came out narrower than
the row; and route previews and the map attribution needed to account for
the bottom panels.
