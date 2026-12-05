#!/usr/bin/env bash
# Build the CoMaps core for a Sailfish OS target in the platform SDK image and
# package it (package.sh) as WORK_DIR/prebuilt-ARCH, which the app links
# with CONFIG+=comaps. Usage: build-sfos.sh WORK_DIR ARCH [SDK_IMAGE]
# About 20 minutes per architecture on 4 cores. RELEASE picks the SDK target
# (default 5.2.0.15).
set -euo pipefail
mkdir -p "${1:?work dir}"; WORK=$(cd "$1" && pwd)
ARCH=${2:?aarch64, armv7hl or i486}
IMG=${3:-coderus/sailfishos-platform-sdk:5.2.0.15}
HERE=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$HERE/../.." && pwd)
[ -d "$WORK/src" ] || "$HERE/fetch.sh" "$WORK"
# 32-bit targets: libs/coding/internal/file64_api.hpp needs a 64-bit off_t.
# CoMaps builds with -ffast-math, under which glibc's math.h declares SIMD
# variants of the maths functions, and GCC vectorises calls into them: on
# aarch64 that links libmvec.so.1, which Harbour rejects. Hiding
# __FAST_MATH__ from the headers keeps fast-math code without them.
#
# GOOGLE_PROTOBUF_NO_THREADLOCAL: protobuf's arena otherwise puts an
# initialised thread-local ({-1, NULL}) first in the app's TLS block. On the
# Jolla Phone the Mali GPU driver, through libhybris, reads the word at
# TPIDR_EL0+0x10, which is exactly there, and crashes when the GL context is
# created unless it is 0 (github.com/JimKnopfIoT/supertuxkart-sailfishos).
# It goes into defines.txt too: the app's compile must agree (a mismatch is a
# link error).
NOTLS=-DGOOGLE_PROTOBUF_NO_THREADLOCAL
FLAGS="-fPIC -U__FAST_MATH__ $NOTLS"; LFS=""
case "$ARCH" in armv7hl|i486) LFS="-D_FILE_OFFSET_BITS=64" ;; esac
# Sailfish has no desktop <GL/gl.h>, which drape includes; the core only
# needs drape/color.hpp, so the host's Khronos headers let it compile.
# Nothing GL is linked.
mkdir -p "$WORK/gl-headers"; cp -r /usr/include/GL /usr/include/KHR "$WORK/gl-headers/"
chmod -R a+rwX "$WORK"   # the SDK runs as mersdk
docker run --rm --privileged -v "$WORK":/home/mersdk/work -v "$REPO":/home/mersdk/repo:ro "$IMG" bash -c "
set -e
T=SailfishOS-${RELEASE:-5.2.0.15}-$ARCH
cd /home/mersdk/work
export PYTHONPATH=/home/mersdk/repo/tools/comaps/shims/pyshim
sb2 -t \$T cmake -S src -B build-sfos-$ARCH -G 'Unix Makefiles' \
  -DCMAKE_BUILD_TYPE=Release -DSAILFISH=ON \
  -DSKIP_QT_GUI=ON -DSKIP_TESTS=ON -DSKIP_TOOLS=ON -DUSE_CCACHE=OFF \
  -DCMAKE_POSITION_INDEPENDENT_CODE=ON \
  -DCMAKE_CXX_FLAGS='-isystem /home/mersdk/work/gl-headers $FLAGS $LFS' -DCMAKE_C_FLAGS='$FLAGS $LFS' \
  -DCMAKE_PREFIX_PATH=/home/mersdk/repo/tools/comaps/shims/qt6-shim \
  -DQt6_DIR=/home/mersdk/repo/tools/comaps/shims/qt6-shim/Qt6
sb2 -t \$T cmake --build build-sfos-$ARCH -j\$(nproc) --target routing search storage
sb2 -t \$T bash /home/mersdk/repo/tools/comaps/package.sh src build-sfos-$ARCH prebuilt-$ARCH g++ $LFS $NOTLS
"
ls -la "$WORK/prebuilt-$ARCH"
