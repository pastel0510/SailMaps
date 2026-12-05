#!/usr/bin/env bash
# Fetch CoMaps at the commit in COMAPS_COMMIT and prepare only what the
# routing/search core needs (from the spike's 01-fetch-and-prepare.sh,
# docs/03-comaps-core-spike.md). Usage: fetch.sh WORK_DIR
# Needs: git, python3 with venv, boost headers in /usr/include/boost.
set -euo pipefail
WORK=${1:?work dir}
HERE=$(cd "$(dirname "$0")" && pwd)
COMMIT=$(cat "$HERE/COMAPS_COMMIT")
mkdir -p "$WORK"; cd "$WORK"
if [ ! -d src/.git ]; then
  git init -q src
  git -C src remote add origin https://github.com/comaps/comaps
fi
cd src
git fetch -q --depth 1 origin "$COMMIT"
git checkout -q -f FETCH_HEAD
git submodule update --init --depth 1 \
  3party/protobuf/protobuf 3party/expat 3party/jansson/jansson 3party/gflags \
  3party/pugixml/pugixml 3party/utfcpp 3party/fast_double_parser 3party/glaze \
  3party/Vulkan-Headers 3party/glfw 3party/imgui/imgui 3party/glm tools/kothic \
  3party/just_gtfs 3party/fast_obj 3party/harfbuzz/harfbuzz 3party/icu/icu
# Boost is used header-only: the distro's headers, copied (the SDK container
# cannot follow a symlink out of the mount).
[ -e 3party/boost/boost ] || cp -r /usr/include/boost 3party/boost/boost
# FreeType from its GitHub mirror (gitlab.freedesktop.org is not always reachable).
if [ ! -e 3party/freetype/freetype/CMakeLists.txt ]; then
  FT_REV=$(git ls-tree HEAD 3party/freetype/freetype | awk '{print $3}')
  rm -rf 3party/freetype/freetype; mkdir -p 3party/freetype/freetype
  (cd 3party/freetype/freetype && git init -q && git remote add origin https://github.com/freetype/freetype.git \
     && git fetch -q --depth 1 origin "$FT_REV" && git checkout -q FETCH_HEAD)
fi
# The SAILFISH CMake switch, and a guard for maps without a cross_mwm section.
git apply "$HERE/sfos-cmake.patch"
git apply "$HERE/minsk-pass-no-cross-mwm.patch"
# Generated sources and data (a subset of CoMaps' configure.sh).
./tools/unix/generate_json_strings.sh
./tools/unix/generate_categories.sh
./tools/unix/generate_desktop_ui_strings.sh
bash ./tools/unix/generate_drules.sh
echo "CoMaps $COMMIT ready in $WORK/src"
