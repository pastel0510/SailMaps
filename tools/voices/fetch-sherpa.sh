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
#   lib/       libsherpa-onnx-c-api.so, built here from sherpa-onnx's tag with
#              the component versions in components.txt (sherpa-deps.py), and
#              libonnxruntime.so, the prebuilt ONNX Runtime it links (glibc
#              2.17). aarch64 is built in the Sailfish platform SDK, so it
#              runs on Sailfish OS and needs only libraries on Harbour's list
#              (libc, libm, libstdc++, libgcc_s).
#   include/   sherpa-onnx/c-api/c-api.h
#   espeak-ng-data/  compiled from the same espeak-ng source
#   LICENSES/  every component's licence files, from the exact source it
#              was built from, and COMPONENTS.txt listing them with their
#              sources
#
# sherpa-onnx 2.x no longer phonemises Piper voices itself (it needs a
# lexicon per word), so stay on 1.13.x. ONNX Runtime has no armv7hl or i486
# build here; those targets build without voices.
#
# Needs cmake, ninja, git, curl, python3; for aarch64 also docker (SDK_IMAGE,
# default coderus/sailfishos-platform-sdk:5.2.0.15; RELEASE picks the target).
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

# 1. sherpa-onnx, built from source with the pinned components.
SRC="$WORK/sherpa-src"
rm -rf "$SRC"
fetch_tree sherpa-onnx "$(field sherpa-onnx 3)" "$(field sherpa-onnx 4)" "$SRC" --full
git -C "$SRC" checkout -q -f FETCH_HEAD
# The archives go inside the tree (sherpa-deps.py names them relative to it);
# WORK/deps keeps them between runs.
mkdir -p "$WORK/deps"
cp -r "$WORK/deps" "$SRC/sailmaps-deps"
python3 -I "$HERE/sherpa-deps.py" "$SRC" "$SRC/sailmaps-deps" "$HERE/components.txt"
# Newer kaldi-native-fbank and kaldi-decoder include Eigen themselves too.
sed -i '1i include_guard(GLOBAL)  # SailMaps: included more than once' "$SRC/cmake/eigen.cmake"
ORT=$(field onnxruntime 4); ORT=${ORT#refs/tags/v}
case "$ARCH" in
    x86_64)  ortcmake=onnxruntime-linux-x86_64.cmake;  ortzip=onnxruntime-linux-x64-glibc2_17-Release-$ORT.zip ;;
    aarch64) ortcmake=onnxruntime-linux-aarch64.cmake; ortzip=onnxruntime-linux-aarch64-glibc2_17-Release-$ORT.zip ;;
esac
[ -s "$SRC/sailmaps-deps/$ortzip" ] || curl -fsSL --retry 3 -o "$SRC/sailmaps-deps/$ortzip" \
    "https://github.com/csukuangfj/onnxruntime-libs/releases/download/v$ORT/$ortzip"
python3 -I "$HERE/sherpa-deps.py" --file "$SRC" "$SRC/cmake/$ortcmake" onnxruntime "$SRC/sailmaps-deps/$ortzip"
cp -rn "$SRC/sailmaps-deps/." "$WORK/deps/"
OPTS="-DCMAKE_BUILD_TYPE=Release -DBUILD_SHARED_LIBS=ON -DSHERPA_ONNX_ENABLE_C_API=ON
 -DSHERPA_ONNX_ENABLE_TTS=ON -DSHERPA_ONNX_ENABLE_PYTHON=OFF -DSHERPA_ONNX_ENABLE_TESTS=OFF
 -DSHERPA_ONNX_ENABLE_CHECK=OFF -DSHERPA_ONNX_ENABLE_PORTAUDIO=OFF -DSHERPA_ONNX_ENABLE_WEBSOCKET=OFF
 -DSHERPA_ONNX_ENABLE_BINARY=OFF -DSHERPA_ONNX_BUILD_C_API_EXAMPLES=OFF
 -DSHERPA_ONNX_ENABLE_SPEAKER_DIARIZATION=OFF -DSHERPA_ONNX_USE_PRE_INSTALLED_ONNXRUNTIME_IF_AVAILABLE=OFF"
INST="$WORK/install-$ARCH"
rm -rf "$WORK/build-$ARCH" "$INST"
if [ "$ARCH" = x86_64 ]; then
    cmake -S "$SRC" -B "$WORK/build-$ARCH" -G Ninja $OPTS -DCMAKE_INSTALL_PREFIX="$INST" > "$WORK/build-$ARCH.log"
    cmake --build "$WORK/build-$ARCH" -j"$(nproc)" >> "$WORK/build-$ARCH.log"
    cmake --install "$WORK/build-$ARCH" >> "$WORK/build-$ARCH.log"
else
    # Under the SDK's sb2, CMake waits for ever on a command the target does
    # not have (sherpa-onnx runs lsb_release, Eigen git): give it ones that
    # fail at once.
    mkdir -p "$WORK/sb2-stubs"
    for cmd in git lsb_release; do printf '#!/bin/sh\nexit 1\n' > "$WORK/sb2-stubs/$cmd"; chmod +x "$WORK/sb2-stubs/$cmd"; done
    # Under -ffast-math glibc's math.h declares SIMD variants of sin, cos and
    # co, and GCC vectorises calls into them: on aarch64 that links
    # libmvec.so.1, which Harbour rejects. Hiding __FAST_MATH__ from the
    # headers avoids them (as in tools/comaps/build-sfos.sh).
    chmod -R a+rwX "$WORK"   # the SDK runs as mersdk
    W=/home/mersdk/work
    docker run --rm --privileged -v "$WORK":$W "${SDK_IMAGE:-coderus/sailfishos-platform-sdk:5.2.0.15}" bash -c "
set -e
T=SailfishOS-${RELEASE:-5.2.0.15}-$ARCH
export PATH=$W/sb2-stubs:\$PATH
sb2 -t \$T cmake -S $W/sherpa-src -B $W/build-$ARCH -G 'Unix Makefiles' $(echo $OPTS) -DCMAKE_C_FLAGS='-U__FAST_MATH__' -DCMAKE_CXX_FLAGS='-U__FAST_MATH__' -DCMAKE_INSTALL_PREFIX=$W/install-$ARCH
sb2 -t \$T cmake --build $W/build-$ARCH -j\$(nproc)
sb2 -t \$T cmake --install $W/build-$ARCH
" > "$WORK/build-$ARCH.log" 2>&1 || { tail -40 "$WORK/build-$ARCH.log" >&2; exit 1; }
fi
rm -rf "${OUT:?}/lib" "${OUT:?}/include"
mkdir -p "$OUT/lib" "$OUT/include/sherpa-onnx/c-api"
cp "$INST/lib/libsherpa-onnx-c-api.so" "$INST/lib/libonnxruntime.so" "$OUT/lib/"
cp "$INST/include/sherpa-onnx/c-api/c-api.h" "$OUT/include/sherpa-onnx/c-api/"
if [ "$ARCH" = aarch64 ] && readelf -d "$OUT"/lib/*.so | grep -q 'libmvec'; then
    echo "fetch-sherpa: the libraries link libmvec, which Harbour rejects" >&2; exit 1
fi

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
components | while IFS='|' read -r name spdx url ref files role _; do
    dir="$WORK/licences/$name"
    got=0
    if fetch_tree "$name" "$url" "$ref" "$dir" 2>/dev/null; then
        got=1
        for f in $files; do
            git -C "$dir" show "FETCH_HEAD:$f" > "$OUT/LICENSES/$(licence_name "$name" "$f")"
        done
    elif [ -n "${GITHUB_ACTIONS:-}" ]; then
        # CI can reach every upstream: a ref that cannot be fetched is a bad
        # pin, and the release could not offer its source (source-bundle.sh).
        echo "fetch-sherpa: cannot fetch $name $ref from $url" >&2; exit 1
    elif [ "$name" = onnxruntime ]; then
        # Some networks block microsoft/*; the closest PyPI wheel carries the
        # same two files.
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
    echo "libsherpa-onnx-c-api.so is built from sherpa-onnx $VERSION with the components above"
    echo "(tools/voices/fetch-sherpa.sh in SailMaps' source); libonnxruntime.so is ONNX Runtime $ORT"
    echo "as built for sherpa-onnx (github.com/csukuangfj/onnxruntime-libs, $ortzip)."
} >> "$list"
{
    echo "sherpa-onnx $VERSION built for $ARCH, onnxruntime $ORT"
    echo "espeak-ng $(field espeak-ng 3) $ESPEAK"
} > "$OUT/VERSION"
echo "fetch-sherpa: $OUT ($(du -sh "$OUT" | cut -f1))"
