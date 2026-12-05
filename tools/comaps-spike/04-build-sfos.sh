#!/usr/bin/env bash
# Configure + build the CoMaps core libs for Sailfish OS inside the platform SDK docker image.
# Prereqs (host): 01-fetch-and-prepare.sh done; 3party/icu/icu submodule and FreeType
# (from github.com/freetype/freetype, gitlab.freedesktop.org was blocked) checked out;
# boost headers copied (not symlinked) into src/3party/boost/boost;
# sfos-cmake.patch applied (adds a SAILFISH switch: build ICU/FreeType/HarfBuzz from 3party,
# skip dev_sandbox/generator/tools/glfw/imgui/libtess2).
# Usage: 04-build-sfos.sh SPIKE_DIR [aarch64|armv7hl] [targets...]
set -euo pipefail
SPIKE=${1:?spike dir}; ARCH=${2:-aarch64}; shift 2 || true
TARGETS=${*:-routing search storage}
HERE=$(cd "$(dirname "$0")" && pwd)
IMG=coderus/sailfishos-platform-sdk:5.2.0.15
# 32-bit ARM: libs/coding/internal/file64_api.hpp static_asserts sizeof(off_t) == 8.
LFS=""; [ "$ARCH" = armv7hl ] && LFS="-D_FILE_OFFSET_BITS=64"
# Sailfish has GLES2/GLES3 headers but no desktop <GL/gl.h>, which libs/drape/gl_includes.hpp
# includes on Linux. The core libs only need drape/color.hpp, so give drape the host's Khronos
# desktop GL headers just to compile; nothing GL is linked into the CLI.
mkdir -p "$SPIKE/gl-headers"; cp -r /usr/include/GL /usr/include/KHR "$SPIKE/gl-headers/"
chmod -R a+rwX "$SPIKE"   # the SDK image runs as user mersdk
docker run --rm --privileged -v "$SPIKE":/home/mersdk/workspace -v "$HERE/shims":/home/mersdk/shims:ro "$IMG" bash -c "
set -e
T=SailfishOS-5.2.0.15-$ARCH
cd /home/mersdk/workspace
sb2 -t \$T gcc --version | head -1
export PYTHONPATH=/home/mersdk/shims/pyshim
sb2 -t \$T cmake -S src -B build-sfos-$ARCH -G 'Unix Makefiles' \
  -DCMAKE_BUILD_TYPE=Release -DSAILFISH=ON \
  -DSKIP_QT_GUI=ON -DSKIP_TESTS=ON -DSKIP_TOOLS=ON -DUSE_CCACHE=OFF \
  -DCMAKE_CXX_FLAGS=-isystem\ /home/mersdk/workspace/gl-headers\ $LFS -DCMAKE_C_FLAGS=$LFS \
  -DCMAKE_PREFIX_PATH=/home/mersdk/shims/qt6-shim -DQt6_DIR=/home/mersdk/shims/qt6-shim/Qt6
time sb2 -t \$T cmake --build build-sfos-$ARCH -j\$(nproc) --target $TARGETS
"
