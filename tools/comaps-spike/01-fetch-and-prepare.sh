#!/usr/bin/env bash
# Fetch CoMaps (GitHub mirror; codeberg.org was blocked by the proxy) and prepare
# only what the non-rendering core needs. Usage: 01-fetch-and-prepare.sh SPIKE_DIR
set -euo pipefail
SPIKE=${1:?spike dir}
HERE=$(cd "$(dirname "$0")" && pwd)
mkdir -p "$SPIKE"; cd "$SPIKE"
[ -d src ] || git clone --depth 1 https://github.com/comaps/comaps src
cd src
# Submodules: everything the CMake tree add_subdirectory()s on Linux desktop, minus
# boost (system headers used instead), icu/freetype/harfbuzz (system libs on Linux),
# googletest (SKIP_TESTS), osmctools, jndcrash, Metal.
git submodule update --init --depth 1 \
  3party/protobuf/protobuf 3party/expat 3party/jansson/jansson 3party/gflags \
  3party/pugixml/pugixml 3party/utfcpp 3party/fast_double_parser 3party/glaze \
  3party/Vulkan-Headers 3party/glfw 3party/imgui/imgui 3party/glm tools/kothic \
  3party/just_gtfs 3party/fast_obj
# Boost: header-only use; copy the distro headers (Ubuntu 24.04: 1.83) instead of
# fetching the ~150-submodule boost superproject. A copy, not a symlink, so the
# Sailfish SDK container sees it too.
[ -e 3party/boost/boost ] || cp -r /usr/include/boost 3party/boost/boost
# For the Sailfish build (04-build-sfos.sh): ICU from 3party (Harbour forbids system
# libicu), FreeType from its GitHub mirror (gitlab.freedesktop.org was blocked here).
git submodule update --init --depth 1 3party/icu/icu
if [ ! -e 3party/freetype/freetype/CMakeLists.txt ]; then
  FT_REV=$(git ls-tree HEAD 3party/freetype/freetype | awk '{print $3}')
  rm -rf 3party/freetype/freetype; mkdir -p 3party/freetype/freetype
  (cd 3party/freetype/freetype && git init -q && git remote add origin https://github.com/freetype/freetype.git \
     && git fetch -q --depth 1 origin "$FT_REV" && git checkout -q FETCH_HEAD)
fi
# Patches: SAILFISH CMake switch, and a guard needed only for the cross_mwm-less test MWM.
git apply --check "$HERE/sfos-cmake.patch" 2>/dev/null && git apply "$HERE/sfos-cmake.patch"
git apply --check "$HERE/minsk-pass-no-cross-mwm.patch" 2>/dev/null && git apply "$HERE/minsk-pass-no-cross-mwm.patch"
# Generated data/sources (subset of configure.sh, without World map download,
# symbols, and without the recursive submodule update).
# Let the scripts create .venv with protobuf>=3.20,<4 (python3 on this host is 3.13 with protobuf 5+).
./tools/unix/generate_json_strings.sh
./tools/unix/generate_categories.sh
./tools/unix/generate_desktop_ui_strings.sh
bash ./tools/unix/generate_drules.sh
