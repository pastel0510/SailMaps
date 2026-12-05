#!/bin/bash
# Installs a built SailMaps RPM in the Sailfish SDK's i486 target and starts
# the real /usr/bin/harbour-sailmaps, as a phone would (run.sh only runs the
# QML in a test harness). Passes if the app is still running after
# START_SECONDS (default 30) without a crash or a fatal message.
#
#   test/silica-run/start-app.sh RPM OUTDIR
#
# Needs docker, the SDK image (SDK_IMAGE) and network for the SDK container
# (Mesa's software GL driver for the target, as in run.sh).
set -e
HERE="$(cd "$(dirname "$0")" && pwd)"
RPM="$(cd "$(dirname "$1")" && pwd)/$(basename "$1")"
OUT="$(mkdir -p "$2" && cd "$2" && pwd)"
IMAGE="${SDK_IMAGE:-coderus/sailfishos-platform-sdk:5.2.0.15}"

WESTON_IMAGE=sailmaps-weston9
docker image inspect $WESTON_IMAGE >/dev/null 2>&1 \
    || docker build -q -t $WESTON_IMAGE -f "$HERE/weston9.Dockerfile" "$HERE" >/dev/null
WL="$(mktemp -d)"
chmod 777 "$WL" "$OUT"
WESTON=$(docker run -d --rm -v "$WL":/run/wl -e XDG_RUNTIME_DIR=/run/wl $WESTON_IMAGE \
    weston --backend=headless-backend.so --use-pixman --width=540 --height=960 \
           --socket=wayland-0 --idle-time=0)
trap 'docker stop $WESTON >/dev/null 2>&1 || true' EXIT
for i in $(seq 100); do [ -S "$WL/wayland-0" ] && break; sleep 0.1; done
docker exec $WESTON chmod 777 /run/wl/wayland-0

docker run --rm --privileged -e START_SECONDS="${START_SECONDS:-30}" \
    -v "$RPM":/home/mersdk/app.rpm:ro -v "$HERE":/home/mersdk/silica-run:ro \
    -v "$WL":/home/mersdk/wl -v "$OUT":/home/mersdk/out \
    "$IMAGE" /home/mersdk/silica-run/start-app-inside.sh 2>&1 | tee "$OUT/start-app.log"
exit "${PIPESTATUS[0]}"
