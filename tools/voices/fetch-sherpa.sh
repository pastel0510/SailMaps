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
#              version builds in, so the data matches the code
#   LICENSES/  every component's licence files, from the exact source it
#              was built from (components.txt), and COMPONENTS.txt listing
#              them with their sources
#
# sherpa-onnx 2.x no longer phonemises Piper voices itself, so stay on
# 1.13.x. There is no armv7hl or i486 build of sherpa-onnx-core on PyPI;
# those targets build without voices.
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
. "$HERE/components.sh"
ARCH=${1:?arch: aarch64 or x86_64}
OUT=${2:?output directory}
WORK=${3:-$(mktemp -d)}
VERSION=$(cat "$HERE/SHERPA_VERSION")

case "$ARCH" in
    aarch64|x86_64) ;;
    *) echo "fetch-sherpa: no sherpa-onnx build for $ARCH; build without CONFIG+=voices" >&2; exit 3 ;;
esac
# LICENSE -> name-LICENSE.txt, licenses/uni-algo/LICENSE.md -> name-licenses-uni-algo-LICENSE.md
licence_name() {
    local f; f=$(echo "$2" | tr '/' '-')
    case "$f" in *.txt|*.md) echo "$1-$f" ;; *) echo "$1-$f.txt" ;; esac
}
field() { components | awk -F'|' -v n="$1" -v f="$2" '$1 == n { print $f }'; }
[ "$(field sherpa-onnx 4)" = "refs/tags/v$VERSION" ] \
    || { echo "fetch-sherpa: components.txt pins sherpa-onnx $(field sherpa-onnx 4), SHERPA_VERSION is $VERSION" >&2; exit 1; }
ESPEAK=$(field espeak-ng 4)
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
    rm -rf "$WORK/espeak-src"
    fetch_tree espeak-ng "$(field espeak-ng 3)" "$ESPEAK" "$WORK/espeak-src" --full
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
rm -rf "$OUT/LICENSES"
mkdir -p "$OUT/LICENSES"
list="$OUT/LICENSES/COMPONENTS.txt"
{
    echo "Components of SailMaps' built-in voices (CONFIG+=voices)"
    echo
    echo "Each is shipped in binary form, built from the source named here; the"
    echo "licence files beside this one are taken from that source. The complete"
    echo "source of every component is published with each SailMaps release"
    echo "(voices-sources-*.tar), and can be fetched from these repositories."
    echo
} > "$list"
components | while IFS='|' read -r name spdx url ref files role; do
    dir="$WORK/licences/$name"
    got=0
    if fetch_tree "$name" "$url" "$ref" "$dir" 2>/dev/null; then
        got=1
        for f in $files; do
            git -C "$dir" show "FETCH_HEAD:$f" > "$OUT/LICENSES/$(licence_name "$name" "$f")"
        done
    elif [ "$name" = onnxruntime ]; then
        # Some networks block microsoft/*; the closest PyPI wheel carries the
        # same two files. CI fetches them from the tag itself.
        v=${ref#refs/tags/v}; near=${v%.*}.0
        echo "fetch-sherpa: warning: $url unreachable; licence files from onnxruntime $near on PyPI" >&2
        mkdir -p "$WORK/ort-wheel"
        python3 -m pip download -q --no-deps --only-binary=:all: --platform manylinux_2_27_x86_64 \
            --python-version 3.12 "onnxruntime==$near" -d "$WORK/ort-wheel"
        python3 -I - "$WORK"/ort-wheel/onnxruntime-*.whl "$OUT/LICENSES" <<'PY'
import sys, zipfile
z = zipfile.ZipFile(sys.argv[1])
for src, dst in (("onnxruntime/LICENSE", "onnxruntime-LICENSE.txt"),
                 ("onnxruntime/ThirdPartyNotices.txt", "onnxruntime-ThirdPartyNotices.txt")):
    open(sys.argv[2] + "/" + dst, "wb").write(z.read(src))
PY
        got=1
    fi
    [ $got = 1 ] || { echo "fetch-sherpa: cannot fetch $url $ref" >&2; exit 1; }
    printf '%s (%s)\n  %s\n  source: %s %s\n\n' "$name" "$spdx" "$role" "$url" "${ref#refs/tags/}" >> "$list"
    # For the app's Licences page: name, licence, role, source.
    printf '%s\t%s\t%s\t%s %s\n' "$name" "$spdx" "$role" "$url" "${ref#refs/tags/}" >> "$OUT/LICENSES/components.tsv"
done
{
    echo "espeak-ng-data/ is compiled from the espeak-ng source above."
    echo "The libraries are the sherpa-onnx-core $VERSION wheel from PyPI (manylinux2014_$ARCH),"
    echo "which the sherpa-onnx project builds from its tag with the components above."
} >> "$list"
{
    echo "sherpa-onnx-core $VERSION (PyPI, manylinux2014_$ARCH)"
    echo "espeak-ng $(field espeak-ng 3) $ESPEAK"
} > "$OUT/VERSION"
echo "fetch-sherpa: $OUT ($(du -sh "$OUT" | cut -f1))"
