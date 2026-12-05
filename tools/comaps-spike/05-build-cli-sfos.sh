#!/usr/bin/env bash
# Link comaps_cli for Sailfish OS inside the SDK image (after 04-build-sfos.sh), with
# ICU from CoMaps' 3party build (static) instead of system ICU, Qt5 instead of Qt6, no LTO.
# Usage: 05-build-cli-sfos.sh SPIKE_DIR [aarch64|armv7hl]
set -euo pipefail
SPIKE=${1:?spike dir}; ARCH=${2:-aarch64}
HERE=$(cd "$(dirname "$0")" && pwd)
IMG=coderus/sailfishos-platform-sdk:5.2.0.15
docker run --rm --privileged -v "$SPIKE":/home/mersdk/workspace -v "$HERE":/home/mersdk/spike-scripts:ro "$IMG" bash -c "
set -e
T=SailfishOS-5.2.0.15-$ARCH
cd /home/mersdk/workspace
B=/home/mersdk/workspace/build-sfos-$ARCH
sb2 -t \$T env LTO=' ' CLI_FLAGS=\"$( [ "$ARCH" = armv7hl ] && echo -D_FILE_OFFSET_BITS=64 )\" \
  QTINC=\"\$(sb2 -t \$T pkg-config --cflags Qt5Core Qt5Network)\" \
  QTLIB=\"\$(sb2 -t \$T pkg-config --libs Qt5Core Qt5Network)\" \
  EXTRA_LIBS=\"-Wl,--start-group \$B/3party/icu/libicui18n.a \$B/3party/icu/libicuuc.a -Wl,--end-group -lz -ldl\" \
  bash /home/mersdk/spike-scripts/03-build-cli.sh /home/mersdk/workspace build-sfos-$ARCH
sb2 -t \$T strip -o \$B/comaps_cli.stripped \$B/comaps_cli
ls -l \$B/comaps_cli \$B/comaps_cli.stripped
sb2 -t \$T readelf -d \$B/comaps_cli | grep NEEDED
"
