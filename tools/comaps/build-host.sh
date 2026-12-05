#!/usr/bin/env bash
# Build the CoMaps core for the desktop against Qt 5 (as on Sailfish: the
# SAILFISH switch, ICU from 3party, no LTO) and package it for the tests:
#   build-host.sh WORK_DIR        -> WORK_DIR/prebuilt
#   COMAPS_DIR=WORK_DIR/prebuilt SAILMAPS_TEST_MWM=WORK_DIR/prebuilt/test-maps/minsk-pass.mwm ./test/run-tests.sh
# About 3 minutes on 4 cores after fetch.sh. Needs qtbase5-dev, cmake, ninja.
set -euo pipefail
mkdir -p "${1:?work dir}"; WORK=$(cd "$1" && pwd)
HERE=$(cd "$(dirname "$0")" && pwd)
[ -d "$WORK/src" ] || "$HERE/fetch.sh" "$WORK"
export PYTHONPATH=$HERE/shims/pyshim
cmake -S "$WORK/src" -B "$WORK/build-host" -G Ninja -DCMAKE_BUILD_TYPE=Release -DSAILFISH=ON \
  -DSKIP_QT_GUI=ON -DSKIP_TESTS=ON -DSKIP_TOOLS=ON -DUSE_CCACHE=OFF \
  -DCMAKE_POSITION_INDEPENDENT_CODE=ON \
  -DCMAKE_CXX_FLAGS=-DGOOGLE_PROTOBUF_NO_THREADLOCAL \
  -DCMAKE_PREFIX_PATH="$HERE/shims/qt6-shim" -DQt6_DIR="$HERE/shims/qt6-shim/Qt6"
cmake --build "$WORK/build-host" -j"$(nproc)" --target routing search storage
"$HERE/package.sh" "$WORK/src" "$WORK/build-host" "$WORK/prebuilt" g++ -DGOOGLE_PROTOBUF_NO_THREADLOCAL   # as build-sfos.sh
# CoMaps' test map, for test/comaps/ (not part of what the app installs).
mkdir -p "$WORK/prebuilt/test-maps"
cp "$WORK/src/data/minsk-pass.mwm" "$WORK/prebuilt/test-maps/"
