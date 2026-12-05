#!/bin/bash
# The complete source of everything the voices build ships in binary form,
# as one archive for a release:
#
#   tools/voices/source-bundle.sh OUT_DIR [WORK]   -> OUT_DIR/voices-sources-<sherpa version>.tar
#
# The RPM's libsherpa-onnx-c-api.so contains espeak-ng (GPL-3.0-or-later)
# and Eigen (MPL-2.0). Both licences ask that whoever distributes the binary
# also makes its source available; GPL-3.0 counts the libraries the binary is
# built with and links to (here ONNX Runtime) as part of that source. The
# release job publishes this archive next to the RPMs, so the source is
# offered from the same place as the binaries, for as long as they are.
#
# One .tar.gz per component of components.txt (git archive of the pinned
# commit), this directory's build scripts, and a README saying how the
# binaries were made.
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
. "$HERE/components.sh"
OUTDIR=${1:?output directory}
WORK=${2:-$(mktemp -d)}
VERSION=$(cat "$HERE/SHERPA_VERSION")
NAME=voices-sources-$VERSION
mkdir -p "$OUTDIR" "$WORK"
OUTDIR=$(cd "$OUTDIR" && pwd)
STAGE="$WORK/$NAME"
rm -rf "$STAGE"
mkdir -p "$STAGE"

components | while IFS='|' read -r name spdx url ref files role where; do
    dir="$WORK/src/$name"
    rm -rf "$dir"
    fetch_tree "$name" "$url" "$ref" "$dir" --full
    short=${ref#refs/tags/}
    git -C "$dir" archive --format=tar.gz --prefix="$name-$short/" -o "$STAGE/$name-$short.tar.gz" FETCH_HEAD
    echo "$name-$short.tar.gz  $spdx  $url $short  ($role)" >> "$STAGE/CONTENTS.txt"
done

mkdir -p "$STAGE/sailmaps-tools-voices"
cp "$HERE"/*.sh "$HERE"/*.py "$HERE"/*.txt "$HERE/SHERPA_VERSION" "$STAGE/sailmaps-tools-voices/"
cat > "$STAGE/README.txt" <<EOF
Source of SailMaps' built-in voices
===================================

SailMaps' voices build (aarch64 RPMs) ships, in /usr/share/harbour-sailmaps:

  lib/libsherpa-onnx-c-api.so   sherpa-onnx $VERSION with the components below compiled in
  lib/libonnxruntime.so         ONNX Runtime
  espeak-ng-data/               compiled from espeak-ng's source
  licenses/                     the licence of every component

libsherpa-onnx-c-api.so is built from the sherpa-onnx tag with exactly the
component versions in CONTENTS.txt: sailmaps-tools-voices/fetch-sherpa.sh
points sherpa-onnx's CMake downloads at them (sherpa-deps.py, with the
components.txt table) and builds it in the Sailfish OS platform SDK.
libonnxruntime.so is ONNX Runtime as built from its tag for sherpa-onnx
(github.com/csukuangfj/onnxruntime-libs); ONNX Runtime's own build fetches
the dependencies listed in its cmake/deps.txt.

espeak-ng-data/ is made by building espeak-ng's "data" target (CMake), as
sailmaps-tools-voices/fetch-sherpa.sh does.

SailMaps' own source, under the MIT licence, is in the same release
(Source code archives) and at https://github.com/pastel0510/SailMaps.
EOF
tar -cf "$OUTDIR/$NAME.tar" -C "$WORK" "$NAME"
echo "source-bundle: $OUTDIR/$NAME.tar ($(du -h "$OUTDIR/$NAME.tar" | cut -f1))"
