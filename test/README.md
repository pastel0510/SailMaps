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
| C++ layer compiles | `src/` builds with `-Werror`, Harbour and Chum variants (against a `sailfishapp.h` stub) |
| Geo / Polyline / Navigator | projection, distances, parsing, formatting, polyline codec, the navigation state machine |
| Provider conformance | Photon, Nominatim, OSM Scout, Valhalla and OSRM answers from `mock_server.py` come out in the `Providers.md` shape; errors and timeouts |
| MapView render | tile maths and a real render to PNG, checked pixel by pixel (`check_render.py`) |
| Backend end to end | through the real C++ network factory (`qmlrun/`): search, routing, a whole navigation session with a wrong turn and reroute, arrival, User-Agent, offline cache |
| Page instantiation | all 21 pages and components create without errors (`pageload/`) |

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
