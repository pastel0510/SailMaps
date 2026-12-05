#!/usr/bin/env bash
# Link the spike CLI (comaps_cli.cpp, kept next to this script) against the static
# libs from 02-build-desktop.sh, the way a qmake/Sailfish project would (no CMake export).
# Usage: 03-build-cli.sh SPIKE_DIR [BUILD_DIR_NAME]
set -euo pipefail
SPIKE=${1:?spike dir}; BLD=$SPIKE/${2:-build-host}; SRC=$SPIKE/src
HERE=$(cd "$(dirname "$0")" && pwd)
CXX=${CXX:-g++}
LIBS="libs/search libs/routing libs/storage libs/editor libs/kml libs/traffic libs/transit
      libs/routing_common libs/indexer libs/drape libs/i18n libs/platform libs/ge0 libs/mwm_diff
      libs/coding libs/geometry libs/cppjansson libs/base
      3party/opening_hours 3party/open-location-code 3party/protobuf 3party/pugixml
      3party/jansson/jansson/lib 3party/expat/expat 3party/minizip 3party/succinct
      3party/monocypher 3party/bsdiff-courgette 3party/stb_image 3party/vulkan_wrapper"
ARCHIVES=$(for d in $LIBS; do ls "$BLD/$d"/*.a; done)
QTINC=${QTINC:-$(pkg-config --cflags Qt6Core Qt6Network)}
QTLIB=${QTLIB:-$(pkg-config --libs Qt6Core Qt6Network)}
set -x
$CXX -std=c++23 -O2 ${CLI_FLAGS:-} ${LTO:--flto=auto} -ffast-math -DRELEASE -DNDEBUG -DJANSSON_USING_CMAKE \
  -I"$SRC" -I"$SRC/libs" -I"$SRC/3party/utfcpp/source" -I"$SRC/3party/protobuf/protobuf/src" \
  -I"$SRC/3party/opening_hours" -I"$SRC/3party/glm" -I"$BLD/3party/jansson/jansson/include" \
  -isystem "$SRC/3party/boost" $QTINC \
  "$HERE/comaps_cli.cpp" -o "$BLD/comaps_cli" \
  -Wl,--start-group $ARCHIVES -Wl,--end-group \
  $QTLIB ${EXTRA_LIBS:--licui18n -licuuc -licudata -lz} -lpthread
