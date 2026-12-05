#!/bin/bash
# Screenshots of the app running with the REAL Sailfish Silica (Qt 5.6),
# in the Sailfish SDK's i486 target, against a headless Weston on the host.
#
#   test/silica-run/run.sh <outdir> [steps.json, relative to the repo root]
#
# Needs docker and the SDK image (see .github/workflows/build.yml for
# the digest), plus network for the SDK container (it installs Mesa's
# software GL driver into the target). The exit code is silicarun's: failed
# steps plus QML warnings.
set -e
HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
OUT="$(mkdir -p "$1" && cd "$1" && pwd)"
STEPS="${2:-test/silica-run/tour.json}"
IMAGE="${SDK_IMAGE:-coderus/sailfishos-platform-sdk:5.2.0.15}"

# Weston 9 in a container: the last Weston with wl_shell, which Qt 5.6's
# Wayland client needs (weston9.Dockerfile). Built on first use.
WESTON_IMAGE=sailmaps-weston9
docker image inspect $WESTON_IMAGE >/dev/null 2>&1 \
    || docker build -q -t $WESTON_IMAGE -f "$HERE/weston9.Dockerfile" "$HERE" >/dev/null

WL="$(mktemp -d)"
chmod 777 "$WL" "$OUT"
WESTON=$(docker run -d --rm -v "$WL":/run/wl -e XDG_RUNTIME_DIR=/run/wl $WESTON_IMAGE \
    weston --backend=headless-backend.so --use-pixman --width=540 --height=960 \
           --socket=wayland-0 --idle-time=0)
trap 'docker logs $WESTON >"$OUT/weston.log" 2>&1; docker stop $WESTON >/dev/null 2>&1 || true' EXIT
for i in $(seq 100); do [ -S "$WL/wayland-0" ] && break; sleep 0.1; done
# The SDK runs as uid 100000; the socket belongs to the container's root.
docker exec $WESTON chmod 777 /run/wl/wayland-0

# RPMS_DIR: RPMs saved by an earlier run (<outdir>/rpms, also in CI's
# artifact), so the target can be set up without network.
EXTRA=()
[ -n "$RPMS_DIR" ] && EXTRA=(-v "$(cd "$RPMS_DIR" && pwd)":/home/mersdk/rpms:ro)

docker run --rm --privileged "${EXTRA[@]}" \
    -v "$ROOT":/workspace:ro -v "$WL":/home/mersdk/wl -v "$OUT":/home/mersdk/shots \
    "$IMAGE" /workspace/test/silica-run/inside.sh "$STEPS" 2>&1 | tee "$OUT/silicarun.log"
exit "${PIPESTATUS[0]}"
