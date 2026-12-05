#!/usr/bin/env bash
# Configure and build only the CoMaps core libraries needed for MWM reading,
# routing and search (host build, Ubuntu 24.04 / GCC 13.3).
# Host packages: apt-get install qt6-base-dev libicu-dev libharfbuzz-dev
#   libfreetype-dev libgl1-mesa-dev zlib1g-dev libboost-dev jq ninja-build cmake
#   libxrandr-dev libxinerama-dev libxcursor-dev libxi-dev  (glfw for dev_sandbox, configured even if unused)
# Usage: 02-build-desktop.sh SPIKE_DIR
set -euo pipefail
SPIKE=${1:?spike dir}
SRC=$SPIKE/src; BLD=$SPIKE/build-host
source "$SRC/.venv/bin/activate"   # protobuf>=3.20,<4 for the configure-time check
cmake -S "$SRC" -B "$BLD" -G Ninja \
  -DCMAKE_BUILD_TYPE=Release \
  -DSKIP_QT_GUI=ON -DSKIP_TESTS=ON -DSKIP_TOOLS=ON \
  -DUSE_CCACHE=OFF   # Release => -O3 + LTO + unity build (CoMaps defaults)
# Targets: routing pulls indexer, platform, coding, geometry, base, storage, kml,
# traffic, transit, routing_common, i18n, drape(!) ...; search adds editor, ge0.
time cmake --build "$BLD" -j"$(nproc)" --target routing search storage
