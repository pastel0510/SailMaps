# Licences

SailMaps' own code is under the [MIT licence](../LICENSE). What else a build
contains depends on how it was built, and each part keeps its own licence.
This page says what is shipped, under which licence, and how the project
meets each licence's terms.

## What each build contains

| Build | Contains | Licences |
|---|---|---|
| Plain (`qmake`) | SailMaps | MIT |
| `CONFIG+=comaps` | the CoMaps core, compiled in, with its third-party libraries (ICU, FreeType, HarfBuzz, protobuf, expat, jansson, pugixml, minizip, Boost headers, …; versions in `tools/comaps/3party-pins.txt`) | Apache-2.0, plus BSD-2-Clause, BSD-3-Clause, BSL-1.0, FTL, MIT, Unicode-3.0 (ICU), Zlib |
| `CONFIG+=voices` | sherpa-onnx and ONNX Runtime as private libraries, espeak-ng's data; the components compiled into them are in [tools/voices/components.txt](../tools/voices/components.txt) | Apache-2.0, MIT, BSD-3-Clause, MPL-2.0 (Eigen), **GPL-3.0-or-later** (espeak-ng) |
| `CONFIG+=chum` | SailMaps; MapLibre (mapbox-gl-qml) and Piper are separate Chum packages, not bundled | MIT |

The RPM's `License:` field is worked out the same way the build is (the spec
checks for `comaps-prebuilt/` and `sherpa-prebuilt/`), so it names what that
RPM contains.

Data is not code: map data and offline maps are © OpenStreetMap contributors
under the ODbL, credited on the map and in About. Piper voices are not
shipped. The app downloads them when the user asks, together with each
voice's model card, which states its licence (Voices → a voice's menu →
Licence and credits).

## How the terms are met

- **Licence texts and notices go with the binaries.** The RPM installs them
  in `/usr/share/harbour-sailmaps/`:
  - `LICENSE` (SailMaps);
  - `comaps/COMAPS-LICENSE`, `COMAPS-NOTICE` (Apache-2.0 §4(d)), and
    `copyright.html`, CoMaps' list of its third-party code with their
    licences, plus `ICU-LICENSE` (that of the ICU release used), `HARFBUZZ-COPYING`
    and `MINIZIP-LICENSE`, which that list omits (`tools/comaps/package.sh`);
  - `licenses/`, every voices component's licence files and
    `COMPONENTS.txt` (`tools/voices/fetch-sherpa.sh`).
- **The app shows them.** About → pull down → Licences lists every component
  of the running build (`src/licences.cpp`), its licence and source, and
  opens each licence text.
- **Source for GPL-3.0 and MPL-2.0 code.** espeak-ng (GPL-3.0-or-later) and
  Eigen (MPL-2.0) are compiled into `libsherpa-onnx-c-api.so`. Both licences
  require the source of what is shipped in binary form to be made available.
  GPL-3.0's "Corresponding Source" also covers the libraries the work needs
  to run, here ONNX Runtime and the other components.
  `tools/voices/source-bundle.sh` archives every component of
  `components.txt` at its pinned commit, together with the scripts that
  fetch and assemble them. The release job publishes that archive
  (`voices-sources-<version>.tar`) with the RPMs of every tagged release.
  So the source is offered from the same place as the binary, for as long
  as the binary is (GPL-3.0 §6(d)). The Licences page says where.
- **GPL-3.0 compatibility.** MIT, Apache-2.0, BSD and MPL-2.0 code can be
  combined with GPL-3.0 code. The combined voices library is distributed
  under GPL-3.0's terms, and each part's own licence still applies to it.
  SailMaps' own code stays MIT. Builds without voices contain no GPL code.
- **No extra restrictions.** Users may share and change the GPL parts under
  its terms. Nothing in the app or its packaging stops them. The
  libraries are ordinary files in the app's directory.

## Keeping it right

- Changing a voices component means changing `components.txt`, which pins
  the source that is built and published. Component ages are checked by
  `tools/check-freshness.py` ([08-freshness.md](08-freshness.md)). `test/licences` checks that the table is
  well formed and matches `SHERPA_VERSION`. `fetch-sherpa.sh` refuses a
  mismatch.
- A new library in the CoMaps core: check that `copyright.html` covers it,
  or copy its licence in `tools/comaps/package.sh` and add it in
  `src/licences.cpp`.
- The root `LICENSE` and `harbour-sailmaps/LICENSE` must stay identical
  (`test/licences` checks).

This is how the project reads the licences, not legal advice.
