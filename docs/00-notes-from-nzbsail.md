# Notes on the NzbSail codebase, and what SailMaps takes from it

Read 2026-12-04 from `pastel0510/NzbSail` at `bf4651e`. NzbSail is a native
Sailfish OS (Silica/QML + a little C++) client for a self-hosted media stack,
built for the Jolla Phone (2026) on Sailfish OS 5.2. It has never run on a
device, but it builds with the real SDK in CI and passes Jolla's Harbour
validator (one open error, see its `docs/09`). Its conventions are hard-won and
SailMaps follows them unless a map app needs something different.

## 1. Platform facts it established (all re-usable as-is)

| Fact | Consequence for SailMaps |
| --- | --- |
| Sailfish 5.2 app API is still **Qt 5.6.3**; Silica is not ported to Qt 6 | QML imports are pinned (`QtQuick 2.6`, `QtQuick.Layouts 1.1`); JS is ES5 — use `var`/`function` |
| No `QtQuick.Controls`, no QtCharts | Silica is the control set; custom drawing via `Canvas` or C++ `QQuickPaintedItem` |
| Harbour is an **allowlist** (`sdk-harbour-rpmvalidator`, validator 1.114) | Every QML import, linked library and `Requires:` is checked by scripts in `tools/` |
| **`QtPositioning 5.2/5.4` and `QtLocation 5.0/5.3/5.4` are on the QML allowlist**, `Qt5Positioning`/`Qt5Location` on the library allowlist | GPS and a `Map` item are legal in a Harbour build — the core of a map app |
| `Nemo.KeepAlive 1.2` is allowed: `KeepAlive` (inhibit blanking) and `BackgroundJob` | Screen-on during navigation is legal. `BackgroundJob.onTriggered` **must** end in `finished()` |
| `Nemo.Notifications`, `Nemo.DBus 2.0`, `Nemo.Configuration`, `QtQuick.LocalStorage`, `QtMultimedia`, `Sailfish.Share` (sending) allowed | Settings, bookmarks DB, voice prompts (audio files) and "share location" are all fine |
| No connman, no transfer-engine (share **target**), no system files outside the app's paths, no D-Bus service files, no private Qt API | SailMaps cannot be a share target in the Harbour build (use `MimeType` + `x-scheme-handler/geo` instead) |
| OpenSSL 3 only; no bundled copies of allowlisted libs | Any vendored C++ must link the system libs |
| Sailjail sandbox since 4.4: desktop `[X-Sailjail]` with `Permissions=`, `OrganizationName`, `ApplicationName` | SailMaps needs `Internet;Location` (+ maybe `Audio`); org/app names must match `main()` |
| 1080×2400 AMOLED → `Theme.pixelRatio` 2.0; cover 532×745 | Map tiles: request @2x (512 px) tiles; never hardcode px; dark ambience is cheaper |

## 2. Repository shape

```
harbour-<name>/            the app (what is copied into the SDK container)
  harbour-<name>.pro       qmake, CONFIG += sailfishapp c++11, QT_NO_CAST_* defines
  harbour-<name>.desktop   silica-qt5 booster, MimeType, [X-Sailjail], [X-HarbourBackup]
  rpm/<name>.spec          Requires only from allowed_requires.conf; Chum metadata under %if 0%{?_chum}
  rpm/<name>.changes       changelog (mb2 appends it); newest entry = release notes
  src/                     minimal C++: only what QML can't do inside Harbour rules
  qml/                     app root, cover/, pages/, components/, api/ (JS modules + Backend singleton)
  icons/<size>/            86, 108, 128, 172, 256 white-on-transparent PNGs
  translations/            .ts
  tools/                   Harbour allowlist checkers + vendored allowlists
test/                      run-tests.sh, mock_server.py, qml tests, silica-stub, qmlrun, pageload, cpp
docs/                      numbered research/architecture/build docs
.github/workflows/         build.yml (SDK matrix + validator + release), live-services.yml
```

## 3. Architectural patterns

1. **C++ only for what QML can't do** (TLS policy NAM factory, cookie jar,
   multipart upload, UDP, D-Bus single instance, Secrets). Everything else is
   QML/JS so it is small and testable. Context properties are installed in
   `main()`; QML guards with `typeof X !== "undefined"` so test runners can
   omit or stub them.
2. **One shared-state singleton** (`api/Backend.qml`, `pragma Singleton` +
   `qmldir`). Cover and pages bind to it; the cover never makes requests.
3. **Polling by app state**: fast `Timer` only while `Qt.application.active`,
   slower while the cover shows, `BackgroundJob` when suspended. Background
   work is always "shallow" to keep wakelock windows short.
4. **`.pragma library` JS modules** per service, one shared `Http.js`
   (URL join, query building, own timeout because XHR timeout is unreliable in
   Qt 5.6, error objects `{status, message, url, xhr}`).
5. **Normalised contracts** (`Client.md` + a registry): new backend = new
   module, zero UI change; one conformance test runs over every registered
   module. SailMaps uses the same idea for *providers* (tiles, geocoder, router).
6. **Storage**: `QtQuick.LocalStorage` (SQLite) with a `prefs` table and a
   `schemaVersion` migration key. Data dir derives from Sailjail org/app names.
7. **Silica idioms instead of Android ones**: pulley menus (≤5 items, most used
   nearest content, `busy` while loading), `RemorseItem` in past tense,
   `ViewPlaceholder`, `ContextMenu`, no back/close buttons, `Theme.*` only,
   `image://theme/icon-*` icons verified against a corpus of shipped apps
   (a wrong icon name renders blank silently; e.g. `icon-cover-sync` exists,
   `icon-cover-refresh` does not).
8. **Single instance + handoff over D-Bus** (`AppService`), activation via
   `ExecDBus=` in `[X-Sailjail]` (Harbour rejects a packaged `.service` file).
9. **Harbour vs Chum** from one spec: `CONFIG+=chum` / `NZBSAIL_CHUM` define
   for non-allowlisted extras installed outside `qml/`.

## 4. Testing approach (no SDK, no device)

| Layer | Method |
| --- | --- |
| JS modules | executed in a real desktop Qt 5 QML engine (`qml -platform offscreen`) against `mock_server.py` over real HTTP |
| QML syntax | `qmllint` |
| Runtime errors in pages | `pageload` (C++ runner) instantiates every page against `test/silica-stub` (Silica shells + `Theme` singleton with Jolla Phone metrics + small C++ plugin for attached props/enums) |
| Silica API use | `tools/check-silica-api.py` vs the public Silica mirror (`dm8tbr/sailfishsilica-qt5`) and 379 shipped QML files |
| Harbour | `check-harbour-imports.py`, `-libraries.py`, `-requires.py`, `check-desktop.py` (Sailjail ↔ `appinfo.h` ↔ backup paths) |
| Drawing | render offscreen at real cover size, assert on PNG pixels (`check_render.py`) |
| C++ | compiled with desktop Qt 5.15 `-Wall -Wextra`, QTest unit tests; real Qt 5.6 compile only in CI's SDK build |
| Background | wakelock contract: callback must fire on every path (no server, refused, black hole) |
| Live | real services in Docker on a schedule (mocks agreed with bugs twice) |

`run-tests.sh` is POSIX sh: exit code = number of failures; avoid
`cmd | tail` (pipeline status hides failures).

Lesson repeated throughout: a stub/mock written from our own beliefs can
only agree with us. Silica **layout** is unverifiable off-device (the hybrid
real-Silica attempt is documented as a dead end).

## 5. CI / release (from harbour-tailscale)

* `coderus/sailfishos-platform-sdk:5.2.0.15` pinned by tag **and digest**;
  `mb2 -t SailfishOS-$RELEASE-$arch build --prepare` for aarch64/armv7hl/i486.
* Free ~6 GB of runner disk first (image is 20 GB); `chmod 0777 RPMS` because
  sudo in the 5.2 image wants a password.
* `harbour-validate` job runs `rpmvalidation` on the built RPM.
* Tag = bare version, must match `Version:`; `-` makes a pre-release;
  `SHA256SUMS`; attestation skipped while the repo is private.
* Actions pinned to SHAs, Dependabot weekly; `permissions: contents: read`.

## 6. Bugs NzbSail hit that SailMaps must not repeat

* `std::function` without `<functional>` — compiles on Qt 5.15, fails on 5.6.
* `CONFIG += link_pkgconfig` in the `.pro` breaks `sailfishapp.prf` linkage.
* `%{?_chum}` in a spec comment gets expanded — escape as `%%`.
* Unstripped binary flagged by the validator — strip in `%install`.
* Tests binding privileged ports fail on CI runners.
* `qml-module-qtquick-window2` needed for the `qml` runner.
* `Requires:` on a package that does not exist (keepalive is `libkeepalive`).
* Placeholders that blink because they bind to a "refreshing" flag.

## 7. What a map app needs that NzbSail did not

* A **map renderer** (tiles or vectors) at 60 fps with pinch/rotate — NzbSail
  only draws a sparkline.
* **Positioning** (`QtPositioning`, Sailjail `Location` permission) and screen
  keep-alive while navigating.
* **Offline data** of hundreds of MB: download manager, storage under
  `~/.local/share/<org>/<app>`, resumable transfers.
* **Routing/turn-by-turn** and **voice** (QtMultimedia audio; there is no
  Harbour-allowed TTS — needs a decision, see the architecture doc).
* Polite use of community servers (tile/geocoder/router usage policies,
  identifying User-Agent, caching).
