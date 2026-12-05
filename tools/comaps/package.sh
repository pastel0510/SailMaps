#!/usr/bin/env bash
# Package a CoMaps core build into the "prebuilt" directory that
# harbour-sailmaps.pro links with CONFIG+=comaps COMAPS_DIR=<dir>:
#
#   lib/*.a        every static library of the build (the linker takes what it needs)
#   include/...    only the headers src/comaps/comapscore.cpp includes, found with
#                  the compiler's -M, at their paths relative to the CoMaps tree
#   data/...       the runtime data files (installed to /usr/share/harbour-sailmaps/comaps)
#   defines.txt    compile flags the libraries were built with and that change ABI
#   VERSION        the CoMaps commit
#
# Usage: package.sh COMAPS_SRC COMAPS_BUILD OUT [CXX] [extra flags...]
# Run where the build's compiler runs (inside sb2 for a Sailfish target).
set -euo pipefail
SRC=$(cd "${1:?CoMaps source}" && pwd)
BLD=$(cd "${2:?CoMaps build dir}" && pwd)
OUT=${3:?output dir}
CXX=${4:-g++}
shift 4 2>/dev/null || shift $#
EXTRA="$*"
HERE=$(cd "$(dirname "$0")" && pwd)
APP=$(cd "$HERE/../../harbour-sailmaps" && pwd)

rm -rf "$OUT"
mkdir -p "$OUT/lib" "$OUT/include" "$OUT/data"

# Libraries. Names are unique across the tree (checked here, not assumed).
find "$BLD" -name '*.a' -not -path '*/CMakeFiles/*' | while read -r a; do
  [ -e "$OUT/lib/$(basename "$a")" ] && { echo "duplicate archive name: $a" >&2; exit 1; }
  cp "$a" "$OUT/lib/"
done

# Headers: all of CoMaps' own (libs/), so comapscore.cpp can change without
# a rebuild of the libraries, plus whatever else it reaches (boost, 3party),
# found with the compiler's -M.
(cd "$SRC" && find libs -name '*.hpp' -o -name '*.h') | while read -r h; do
  mkdir -p "$OUT/include/$(dirname "$h")"; cp "$SRC/$h" "$OUT/include/$h"
done
cp "$SRC/defines.hpp" "$SRC/private.h" "$OUT/include/" 2>/dev/null || true
echo "$EXTRA" > "$OUT/defines.txt"
INC="-I$SRC -I$SRC/libs -I$SRC/3party/utfcpp/source -I$SRC/3party/protobuf/protobuf/src
     -I$SRC/3party/opening_hours -I$SRC/3party/glm -I$BLD/3party/jansson/jansson/include
     -isystem $SRC/3party/boost"
# shellcheck disable=SC2086
$CXX -std=c++23 -DRELEASE -DNDEBUG $EXTRA $INC -M -MT x "$APP/src/comaps/comapscore.cpp" \
  | tr -d '\\' | tr ' ' '\n' | grep -v '^$' | grep -v '^x:$' | while read -r h; do
    case "$h" in
      "$SRC"/*) rel=${h#"$SRC"/}; mkdir -p "$OUT/include/$(dirname "$rel")"; cp "$h" "$OUT/include/$rel" ;;
      "$BLD"/*) rel=${h#"$BLD"/}; mkdir -p "$OUT/include/build/$(dirname "$rel")"; cp "$h" "$OUT/include/build/$rel" ;;
    esac
  done

# Data. The file list is what Core::Load(), routing and search open (found
# with strace on the test in test/comaps/); docs/05-comaps-offline.md.
D=$SRC/data
cp "$D/classificator.txt" "$D/types.txt" "$D/categories.txt" "$D/countries.txt" \
   "$D/countries_meta.txt" "$D/packed_polygons.bin" "$D/editor.config" "$D"/icudt*l.dat \
   "$D/drules_proto_walking_light.bin" "$OUT/data/"
[ -e "$D/subtypes.csv" ] && cp "$D/subtypes.csv" "$OUT/data/"
for dir in sound-strings countries-strings; do
  mkdir -p "$OUT/data/$dir"
  # The app's languages; English is the fallback.
  for l in en "fi"; do
    for f in "$D/$dir/$l.json" "$D/$dir/$l.json/localize.json"; do
      [ -f "$f" ] && { mkdir -p "$(dirname "$OUT/data/$dir/${f#"$D/$dir/"}")"; cp "$f" "$OUT/data/$dir/${f#"$D/$dir/"}"; }
    done
  done
done
# Apache-2.0 asks for the licence and the NOTICE file to go with the
# binaries; copyright.html carries the notices and licences of the
# third-party code linked in (ICU, FreeType, protobuf, expat, ...). It does
# not name HarfBuzz (whose licence asks for its notice) or minizip, so their
# texts go too. stb_image is public domain.
cp "$D/copyright.html" "$OUT/data/"
cp "$SRC/LICENSE" "$OUT/data/COMAPS-LICENSE"
cp "$SRC/NOTICE" "$OUT/data/COMAPS-NOTICE"
cp "$SRC/3party/harfbuzz/harfbuzz/COPYING" "$OUT/data/HARFBUZZ-COPYING"
# ICU's own licence for the release in 3party-pins.txt (Unicode-3.0 since
# ICU 74; copyright.html quotes an older one).
cp "$SRC/3party/icu/icu/LICENSE" "$OUT/data/ICU-LICENSE"
sed -n '1,/\*\//p' "$SRC/3party/minizip/src/zip.h" > "$OUT/data/MINIZIP-LICENSE"

cp "$HERE/COMAPS_COMMIT" "$OUT/VERSION"
du -sh "$OUT/lib" "$OUT/include" "$OUT/data"
