#!/bin/sh
# Run SailMaps' off-device test suite. Exit code = number of failed groups.
#
# Needs a desktop Qt 5 with QML, QtPositioning and LocalStorage:
#   apt-get install -y qtbase5-dev qtdeclarative5-dev qtdeclarative5-dev-tools qml \
#     qml-module-qtquick2 qml-module-qtquick-window2 qml-module-qtquick-localstorage \
#     qml-module-qtpositioning dbus desktop-file-utils qttools5-dev-tools qtmultimedia5-dev
# No Sailfish SDK: QML that imports Sailfish.Silica / Nemo.* runs against
# test/silica-stub (see test/README.md for what that can and cannot prove).
set -e

PORT=8421
HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$HERE/.."
APP="$ROOT/harbour-sailmaps"

QML_BIN="$(command -v qml || true)"
[ -x /usr/lib/qt5/bin/qml ] && QML_BIN=/usr/lib/qt5/bin/qml
QMLLINT="$(command -v qmllint || true)"
[ -x /usr/lib/qt5/bin/qmllint ] && QMLLINT=/usr/lib/qt5/bin/qmllint
[ -n "$QML_BIN" ] || { echo "error: no 'qml' runtime (install qml + qtdeclarative5-dev-tools)" >&2; exit 2; }
command -v qmake >/dev/null 2>&1 || { echo "error: no qmake (install qtbase5-dev)" >&2; exit 2; }

mkdir -p /tmp/runtime-sailmaps && chmod 700 /tmp/runtime-sailmaps
export XDG_RUNTIME_DIR=/tmp/runtime-sailmaps
export QT_QPA_PLATFORM=offscreen
export QT_QUICK_BACKEND=software      # offscreen has no GL context

python3 "$HERE/mock_server.py" "$PORT" >/tmp/sailmaps-mock.log 2>&1 &
MOCK=$!
trap 'kill $MOCK 2>/dev/null || true' EXIT
i=0
while [ $i -lt 50 ]; do
    curl -sf "http://127.0.0.1:$PORT/__calls" >/dev/null 2>&1 && break
    i=$((i + 1)); sleep 0.1
done
[ $i -lt 50 ] || { echo "mock server did not start"; cat /tmp/sailmaps-mock.log; exit 2; }

FAILED=0
SUMMARY=""
# Run one group; its own exit status decides. (sh has no PIPESTATUS, so the
# output is captured to a file rather than piped through a filter.)
group() {
    name="$1"; shift
    echo; echo "== $name =="
    log="$(mktemp)"
    rc=0
    "$@" >"$log" 2>&1 || rc=$?
    # Known noise from desktop Qt, not from the app (see pageload.cpp).
    grep -v -e '^QStandardPaths' -e 'serialnmea:' -e 'Implicitly defined onFoo' "$log" || true
    rm -f "$log"
    if [ "$rc" -ne 0 ]; then
        FAILED=$((FAILED + 1)); SUMMARY="$SUMMARY\n  FAIL  $name ($rc)"
    else
        SUMMARY="$SUMMARY\n  ok    $name"
    fi
}

build() {   # build <dir> <pro> [qmake args]
    ( rm -rf "$1/.build" && mkdir -p "$1/.build" && cd "$1/.build" \
      && qmake "../$2" $3 >/dev/null && make -j4 >/dev/null 2>&1 )
}

lint_all() {
    [ -n "$QMLLINT" ] || { echo "  SKIP  no qmllint"; return 0; }
    n=0; bad=0
    # The paths have no spaces.
    # shellcheck disable=SC2044
    for f in $(find "$APP/qml" "$HERE/qml" -name '*.qml' -o -name '*.js'); do
        n=$((n + 1))
        "$QMLLINT" "$f" >/dev/null 2>&1 || { echo "  FAIL  $f"; "$QMLLINT" "$f" || true; bad=$((bad + 1)); }
    done
    echo "  $((n - bad))/$n files parse"
    return $bad
}

harbour() {
    rc=0
    python3 "$APP/tools/check-desktop.py" "$APP" || rc=$((rc + 1))
    # The SDK's %install runs this and fails the build on any error.
    if command -v desktop-file-validate >/dev/null; then
        desktop-file-validate "$APP/harbour-sailmaps.desktop" || rc=$((rc + 1))
    else
        echo "  SKIP  desktop-file-validate (install desktop-file-utils)"
    fi
    python3 "$APP/tools/check-harbour-imports.py" "$APP/qml" | tail -1 || rc=$((rc + 1))
    python3 "$APP/tools/check-harbour-imports.py" "$APP/qml" >/dev/null || rc=$((rc + 1))
    python3 "$APP/tools/check-harbour-libraries.py" "$APP" >/dev/null || rc=$((rc + 1))
    python3 "$APP/tools/check-harbour-requires.py" "$APP" >/dev/null || rc=$((rc + 1))
    python3 "$APP/tools/check-icons.py" "$APP/qml" || rc=$((rc + 1))
    # Every shipped translation must be complete and compile.
    if command -v lrelease >/dev/null; then
        for ts in "$APP"/translations/harbour-sailmaps-*.ts; do
            out="$(lrelease "$ts" -qm /dev/null)" || rc=$((rc + 1))
            echo "$out" | grep -q ' 0 unfinished' || { echo "  FAIL  $(basename "$ts"): $(echo "$out" | tail -1)"; rc=$((rc + 1)); }
        done
    else
        echo "  SKIP  translations (install qttools5-dev-tools)"
    fi
    [ $rc -eq 0 ] && echo "  libraries, Requires, permissions and icons: all allowed"
    return $rc
}

mapview() {
    rm -f /tmp/sailmaps-mapview.png
    "$QML_BIN" -platform offscreen "$HERE/qml/tst_mapview.qml" && python3 "$HERE/check_render.py" /tmp/sailmaps-mapview.png
}

speech() {
    build "$HERE/speech" speech.pro && "$HERE/speech/.build/tst_speech" 2>&1 \
      | grep -v -e 'PulseAudioService' -e 'Error decoding source'
    # grep's status is not the test's: rerun quietly for the verdict.
    "$HERE/speech/.build/tst_speech" >/dev/null 2>&1
}

compile_check() {
    build "$HERE/cpp" compile-check.pro && echo "  Harbour variant compiles (-Werror, main() included)" \
      && build "$HERE/cpp" compile-check.pro "CONFIG+=chum" && echo "  Chum variant compiles" || return 1
    if [ -n "$COMAPS_DIR" ]; then
        build "$HERE/cpp" compile-check.pro "CONFIG+=comaps" && echo "  CoMaps variant compiles and links"
    else
        echo "  SKIP  CoMaps variant (no COMAPS_DIR)"
    fi
    if [ -n "$SHERPA_DIR" ]; then
        build "$HERE/cpp" compile-check.pro "CONFIG+=voices" && echo "  Voices variant compiles and links"
    else
        echo "  SKIP  Voices variant (no SHERPA_DIR)"
    fi
}

# Piper voices: preparing a voice, downloads, and (with SHERPA_DIR, from
# tools/voices/fetch-sherpa.sh x86_64 DIR) the built-in engine speaking.
voices() {
    build "$HERE/voices" voices.pro && "$HERE/voices/.build/tst_voices" 2>&1 \
      | grep -E '^(PASS|FAIL|XFAIL|SKIP|Totals|QINFO)|Loc:'
    "$HERE/voices/.build/tst_voices" >/dev/null 2>&1
}

# The Licences page's model and the licence files the builds carry.
licences() {
    build "$HERE/licences" licences.pro && "$HERE/licences/.build/tst_licences" 2>&1 \
      | grep -E '^(PASS|FAIL|XFAIL|SKIP|Totals|QINFO)|Loc:'
    "$HERE/licences/.build/tst_licences" >/dev/null 2>&1
}

# The CoMaps engine on CoMaps' test map. Needs a host build of the core:
# tools/comaps/build-host.sh, which sets COMAPS_DIR and SAILMAPS_TEST_MWM.
comaps_engine() {
    if [ -z "$COMAPS_DIR" ] || [ ! -f "$SAILMAPS_TEST_MWM" ]; then
        echo "  SKIP  no COMAPS_DIR / SAILMAPS_TEST_MWM (see test/comaps/comaps.pro)"
        return 0
    fi
    build "$HERE/comaps" comaps.pro && "$HERE/comaps/.build/tst_comaps" 2>&1 \
      | grep -E '^(PASS|FAIL|XFAIL|SKIP|Totals)|Loc:'
    "$HERE/comaps/.build/tst_comaps" >/dev/null 2>&1
}

group "qmllint"                       lint_all
group "Harbour gate (source tree)"    harbour
group "C++ layer compiles"            compile_check
group "Speech engines (Chum)"         speech
group "Piper voices"                  voices
group "Licences"                      licences
group "Map downloader (CoMaps maps)" build "$HERE/mapdownloader" mapdownloader.pro
group "Map downloader run"            "$HERE/mapdownloader/.build/tst_mapdownloader"
group "CoMaps engine"                 comaps_engine
group "Silica stub plugin"            build "$HERE/silica-stub/plugin" plugin.pro
group "Geo / Polyline / Navigator"    "$QML_BIN" -platform offscreen "$HERE/qml/tst_geo.qml"
group "Provider conformance"          "$QML_BIN" -platform offscreen "$HERE/qml/tst_providers.qml"
group "MapView render"                mapview
group "qmlrun build"                  build "$HERE/qmlrun" qmlrun.pro
group "Vector maps (Chum)"            env QMLRUN_VECTOR=1 "$HERE/qmlrun/.build/qmlrun" "$HERE/qml/tst_vector.qml" "$HERE/silica-stub"
group "Backend end to end"            "$HERE/qmlrun/.build/qmlrun" "$HERE/qml/tst_backend.qml" "$HERE/silica-stub"
group "pageload build"                build "$HERE/pageload" pageload.pro
group "Page instantiation"            "$HERE/pageload/.build/pageload" "$ROOT"

printf "\n== totals ==%b\n\n%d group(s) failed\n" "$SUMMARY" "$FAILED"
exit $FAILED
