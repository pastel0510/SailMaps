#!/usr/bin/env bash
# Build the render test (spike.cpp + qt_glue.cpp) for a Sailfish OS target
# and pack it with the data it reads, to try CoMaps' renderer on a phone.
#   build-sfos.sh WORK_DIR [ARCH] [SDK_IMAGE]   -> WORK_DIR/render-test-ARCH.tar.gz
# WORK_DIR is a tools/comaps/build-sfos.sh work directory: its configured
# build-sfos-ARCH tree is reused, and the renderer's libraries are added to
# it. The CoMaps data must hold generated symbols (CoMaps'
# tools/unix/generate_symbols.sh, run in WORK_DIR/src).
set -euo pipefail
WORK=$(cd "${1:?work dir}" && pwd)
ARCH=${2:-aarch64}
IMG=${3:-coderus/sailfishos-platform-sdk:5.2.0.15}
HERE=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$HERE/../.." && pwd)
[ -d "$WORK/build-sfos-$ARCH" ] || { echo "run tools/comaps/build-sfos.sh $WORK $ARCH first"; exit 1; }
[ -f "$WORK/src/data/symbols/xhdpi/light/symbols.png" ] || { echo "generate the symbols first"; exit 1; }
mkdir -p "$WORK/render-test"
cp "$HERE/spike.cpp" "$HERE/qt_glue.cpp" "$WORK/render-test/"
chmod -R a+rwX "$WORK/render-test"
# The repository too: the build tree's CMake configuration points at its
# Qt6 shim and Python shims (tools/comaps/build-sfos.sh).
docker run --rm --privileged -v "$WORK":/home/mersdk/work -v "$REPO":/home/mersdk/repo:ro "$IMG" bash -c "
set -e
export PYTHONPATH=/home/mersdk/repo/tools/comaps/shims/pyshim
T=SailfishOS-\${RELEASE:-5.2.0.15}-$ARCH
cd /home/mersdk/work
B=build-sfos-$ARCH
sb2 -t \$T cmake --build \$B -j\$(nproc) --target drape_frontend shaders
F=\$B/libs/drape_frontend/CMakeFiles/drape_frontend.dir/flags.make
DEFS=\$(sed -n 's/^CXX_DEFINES = //p' \$F)
INCS=\$(sed -n 's/^CXX_INCLUDES = //p' \$F)
FLGS=\$(sed -n 's/^CXX_FLAGS = //p' \$F)
QT=\$(sb2 -t \$T pkg-config --cflags Qt5Gui)
cd render-test
sb2 -t \$T bash -c \"g++ \$FLGS \$DEFS \$INCS \$QT -w -c spike.cpp -o spike.o\"
sb2 -t \$T bash -c \"g++ -O2 -fPIC \$QT -c qt_glue.cpp -o qt_glue.o\"
LIBS=\$(find ../\$B -name '*.a' | sort | tr '\n' ' ')
sb2 -t \$T bash -c \"g++ -o render-test spike.o qt_glue.o -Wl,--start-group \$LIBS -Wl,--end-group \
  -lQt5Gui -lQt5Network -lQt5Core -lEGL -lGLESv2 -lz -ldl -lpthread\"
sb2 -t \$T strip render-test
"
OUT="$WORK/render-test"
# The Mali driver's TLS rule (see harbour-sailmaps/src/comaps/comapscore.cpp).
NZ=$(readelf -x .tdata "$OUT/render-test" 2>/dev/null | awk '/^ *0x/' | head -256 | awk '{ for (i = 2; i <= 5; i++) if ($i != "00000000") n++ } END { print n + 0 }')
LINES=$(readelf -x .tdata "$OUT/render-test" 2>/dev/null | awk '/^ *0x/' | head -256 | wc -l)
[ "$LINES" = 256 ] && [ "$NZ" = 0 ] || { echo "the first 4 KiB of TLS are not zero ($LINES lines, $NZ non-zero words)"; exit 1; }
echo "first 4 KiB of TLS: zero"
# The data the renderer reads: classificator and style tables, the default
# light and dark styles, fonts, and the symbols for 2x and 3x screens.
D="$WORK/src/data"
P="$OUT/pkg/render-test"
rm -rf "$OUT/pkg"; mkdir -p "$P/data/symbols" "$P/maps"
find "$D" -maxdepth 1 -type f ! -name 'drules_proto*' ! -name '*.mwm' ! -name '*.osm.bz2' -exec cp {} "$P/data/" \;
cp "$D"/drules_proto_default_light.bin "$D"/drules_proto_default_dark.bin "$P/data/"
cp -r "$D/fonts" "$P/data/"
cp -r "$D/symbols/default" "$D/symbols/xhdpi" "$D/symbols/xxhdpi" "$P/data/symbols/"
cp "$D/minsk-pass.mwm" "$P/maps/"
cp "$OUT/render-test" "$P/"
cp "$HERE/run.sh" "$P/"
tar czf "$WORK/render-test-$ARCH.tar.gz" -C "$OUT/pkg" render-test
ls -la "$WORK/render-test-$ARCH.tar.gz"
