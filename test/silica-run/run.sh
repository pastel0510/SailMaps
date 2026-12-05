#!/bin/bash
# Screenshots of the app running with the REAL Sailfish Silica (Qt 5.6),
# in the Sailfish SDK's i486 target, against a headless Weston on the host.
#
#   test/silica-run/run.sh <outdir> [steps.json, relative to the repo root]
#
# Needs docker, weston and the SDK image (see .github/workflows/build.yml for
# the digest), plus network for the SDK container (it installs Mesa's
# software GL driver into the target). The exit code is silicarun's: failed
# steps plus QML warnings.
set -e
HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
OUT="$(mkdir -p "$1" && cd "$1" && pwd)"
STEPS="${2:-test/silica-run/tour.json}"
IMAGE="${SDK_IMAGE:-coderus/sailfishos-platform-sdk:5.2.0.15}"

WL="$(mktemp -d)"
chmod 777 "$WL" "$OUT"
XDG_RUNTIME_DIR="$WL" weston --backend=headless --renderer=pixman \
    --width=540 --height=960 --socket=wayland-0 --idle-time=0 >"$OUT/weston.log" 2>&1 &
WESTON=$!
trap 'kill $WESTON 2>/dev/null || true' EXIT
for i in $(seq 50); do [ -S "$WL/wayland-0" ] && break; sleep 0.1; done
chmod 777 "$WL/wayland-0"   # the SDK runs as uid 100000

# RPMS_DIR: RPMs saved by an earlier run (<outdir>/rpms, also in CI's
# artifact), so the target can be set up without network.
EXTRA=()
[ -n "$RPMS_DIR" ] && EXTRA=(-v "$(cd "$RPMS_DIR" && pwd)":/home/mersdk/rpms:ro)

docker run --rm --privileged "${EXTRA[@]}" \
    -v "$ROOT":/workspace:ro -v "$WL":/home/mersdk/wl -v "$OUT":/home/mersdk/shots \
    "$IMAGE" /workspace/test/silica-run/inside.sh "$STEPS" 2>&1 | tee "$OUT/silicarun.log"
exit "${PIPESTATUS[0]}"
