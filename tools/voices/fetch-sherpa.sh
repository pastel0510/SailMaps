#!/bin/bash
# Assemble the sherpa-onnx prebuilt that CONFIG+=voices links and installs
# (harbour-sailmaps/voices.pri):
#
#   tools/voices/fetch-sherpa.sh ARCH OUT [WORK]
#
#   ARCH  aarch64 (a phone) or x86_64 (desktop tests)
#   OUT   e.g. harbour-sailmaps/sherpa-prebuilt
#   WORK  scratch directory (default: a temporary one)
#
# What goes in OUT:
#   lib/       libsherpa-onnx-c-api.so and libonnxruntime.so, from the
#              sherpa-onnx-core wheel on PyPI (built for glibc 2.17, so they
#              run on Sailfish OS; they need only libc, libm, libdl, librt,
#              libpthread, libstdc++ and libgcc_s, all on Harbour's list)
#   include/   sherpa-onnx/c-api/c-api.h from the same wheel
#   espeak-ng-data/  compiled from the espeak-ng fork that this sherpa-onnx
#              version builds in (ESPEAK_COMMIT), so the data matches the code
#   LICENSES/  sherpa-onnx (Apache-2.0), onnxruntime (MIT), espeak-ng (GPL-3.0)
#
# Versions are pinned in SHERPA_VERSION and ESPEAK_COMMIT. sherpa-onnx 2.x
# no longer phonemises Piper voices itself, so stay on 1.13.x.
# There is no armv7hl or i486 build of sherpa-onnx-core on PyPI; those
# targets build without voices.
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
ARCH=${1:?arch: aarch64 or x86_64}
OUT=${2:?output directory}
WORK=${3:-$(mktemp -d)}
VERSION=$(cat "$HERE/SHERPA_VERSION")
ESPEAK=$(cat "$HERE/ESPEAK_COMMIT")

case "$ARCH" in
    aarch64|x86_64) ;;
    *) echo "fetch-sherpa: no sherpa-onnx build for $ARCH; build without CONFIG+=voices" >&2; exit 3 ;;
esac
mkdir -p "$WORK" "$OUT"
WORK=$(cd "$WORK" && pwd)
OUT=$(cd "$OUT" && pwd)

# 1. The wheel: plain zip, no Python needed to use what is inside.
mkdir -p "$WORK/wheel-$ARCH"
python3 -m pip download -q --no-deps --only-binary=:all: \
    --platform "manylinux2014_$ARCH" "sherpa-onnx-core==$VERSION" -d "$WORK/wheel-$ARCH"
rm -rf "$WORK/unpacked-$ARCH"
mkdir -p "$WORK/unpacked-$ARCH"
python3 -I -m zipfile -e "$WORK"/wheel-"$ARCH"/sherpa_onnx_core-*.whl "$WORK/unpacked-$ARCH"
mkdir -p "$OUT/lib" "$OUT/include"
cp "$WORK/unpacked-$ARCH/sherpa_onnx/lib/libsherpa-onnx-c-api.so" \
   "$WORK/unpacked-$ARCH/sherpa_onnx/lib/libonnxruntime.so" "$OUT/lib/"
cp -r "$WORK/unpacked-$ARCH/sherpa_onnx/include/sherpa-onnx" "$OUT/include/"

# 2. espeak-ng-data, compiled on this machine (the data is the same on
#    every little-endian target).
if [ ! -f "$WORK/espeak-build/espeak-ng-data/phontab" ]; then
    if [ ! -d "$WORK/espeak-src/.git" ]; then
        git init -q "$WORK/espeak-src"
        git -C "$WORK/espeak-src" remote add origin https://github.com/csukuangfj/espeak-ng
    fi
    git -C "$WORK/espeak-src" fetch -q --depth 1 origin "$ESPEAK"
    git -C "$WORK/espeak-src" checkout -q FETCH_HEAD
    cmake -S "$WORK/espeak-src" -B "$WORK/espeak-build" -G Ninja -DCMAKE_BUILD_TYPE=Release \
        -DUSE_ASYNC=OFF -DUSE_MBROLA=OFF -DUSE_LIBSONIC=OFF -DUSE_LIBPCAUDIO=OFF \
        -DUSE_KLATT=OFF -DUSE_SPEECHPLAYER=OFF -DBUILD_ESPEAK_NG_TESTS=OFF \
        -DESPEAK_BUILD_MANPAGES=OFF >/dev/null
    ninja -C "$WORK/espeak-build" data >/dev/null
fi
rm -rf "$OUT/espeak-ng-data"
cp -r "$WORK/espeak-build/espeak-ng-data" "$OUT/"

# 3. Licences, from the sources of exactly these versions.
mkdir -p "$OUT/LICENSES"
cp "$WORK/espeak-src/COPYING" "$OUT/LICENSES/espeak-ng-GPL-3.0.txt"
if [ ! -f "$WORK/sherpa-LICENSE" ]; then
    git init -q "$WORK/sherpa-src" 2>/dev/null || true
    git -C "$WORK/sherpa-src" remote add origin https://github.com/k2-fsa/sherpa-onnx 2>/dev/null || true
    git -C "$WORK/sherpa-src" fetch -q --depth 1 --filter=blob:none origin "refs/tags/v$VERSION"
    git -C "$WORK/sherpa-src" show FETCH_HEAD:LICENSE > "$WORK/sherpa-LICENSE"
fi
cp "$WORK/sherpa-LICENSE" "$OUT/LICENSES/sherpa-onnx-Apache-2.0.txt"
cp "$HERE/onnxruntime-LICENSE" "$OUT/LICENSES/onnxruntime-MIT.txt"
{
    echo "sherpa-onnx-core $VERSION (PyPI, manylinux2014_$ARCH)"
    echo "espeak-ng https://github.com/csukuangfj/espeak-ng $ESPEAK"
} > "$OUT/VERSION"
echo "fetch-sherpa: $OUT ($(du -sh "$OUT" | cut -f1))"
