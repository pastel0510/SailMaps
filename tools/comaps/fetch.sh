#!/usr/bin/env bash
# Fetch CoMaps at the commit in COMAPS_COMMIT and prepare only what the
# routing/search core needs (from the spike's 01-fetch-and-prepare.sh,
# docs/03-comaps-core-spike.md). Usage: fetch.sh WORK_DIR
# Needs: git, curl, python3 with venv.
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
# FreeType's submodule points at gitlab.freedesktop.org, which is not always
# reachable; its GitHub mirror has the same commits.
if [ ! -e 3party/freetype/freetype/.git ]; then
  rm -rf 3party/freetype/freetype; mkdir -p 3party/freetype/freetype
  git -C 3party/freetype/freetype init -q
fi
# Newer releases than CoMaps' submodule pins (3party-pins.txt).
grep -v '^\s*#' "$HERE/3party-pins.txt" | grep -v '^\s*$' | sed 's/\s*|\s*/|/g' |
while IFS='|' read -r path url tag; do
  git -C "$path" fetch -q --depth 1 "$url" "refs/tags/$tag"
  git -C "$path" checkout -q -f FETCH_HEAD
  echo "  $path -> $tag"
done
# ICU sources newer releases added (CoMaps lists the ones it compiles).
for f in $(cat "$HERE/icu-extra-sources.txt"); do
  grep -q "source/$f\$" 3party/icu/CMakeLists.txt ||
    sed -i "s#^\(  icu/icu4c/source/common/edits.cpp\)\$#\1\n  icu/icu4c/source/$f#" 3party/icu/CMakeLists.txt
done
# The ICU data CoMaps ships (data/icudtNNl.dat, transliteration only) must
# match the ICU sources: rebuild it as 3party/icu/README.md says.
ICUV=$(awk '/define U_ICU_VERSION_MAJOR_NUM/ {print $3}' 3party/icu/icu/icu4c/source/common/unicode/uvernum.h)
if [ ! -e "data/icudt${ICUV}l.dat" ]; then
  rm -rf "$WORK/icu-data"; mkdir -p "$WORK/icu-data"
  (cd "$WORK/icu-data" &&
   ICU_DATA_FILTER_FILE="$PWD/../src/3party/icu/icu_filter.json" "$PWD/../src/3party/icu/icu/icu4c/source/configure" \
     --disable-shared --enable-static --disable-renaming --disable-extras --disable-icuio \
     --disable-tests --disable-samples --with-data-packaging=archive > configure.log &&
   make -j"$(nproc)" > make.log 2>&1)
  rm -f data/icudt*l.dat
  cp "$WORK/icu-data/data/out/icudt${ICUV}l.dat" data/
  sed -i "s/icudt[0-9]*l\.dat/icudt${ICUV}l.dat/" libs/indexer/transliteration_loader.cpp
fi
# Boost is used header-only, from its release (BOOST_VERSION).
BOOST=$(awk '{print $2}' "$HERE/BOOST_VERSION")
if [ "$(cat 3party/boost/.sailmaps-boost 2>/dev/null)" != "$BOOST" ]; then
  rm -rf 3party/boost/boost "$WORK/boost-$BOOST"
  curl -fsSL "https://github.com/boostorg/boost/releases/download/boost-$BOOST/boost-$BOOST-b2-nodocs.tar.xz" \
    | tar -xJ -C "$WORK" "boost-$BOOST/boost"
  mv "$WORK/boost-$BOOST/boost" 3party/boost/boost
  rm -rf "$WORK/boost-$BOOST"
  echo "$BOOST" > 3party/boost/.sailmaps-boost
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
