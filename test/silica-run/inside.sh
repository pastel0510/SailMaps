#!/bin/bash
# Runs inside the Sailfish SDK container; started by run.sh.
#   /workspace  the repository (read-only)
#   ~/wl        the host's Wayland socket dir
#   ~/shots     output
# sb2 maps $HOME through to the target; /tmp and other top-level paths are
# private to it, hence the mounts under $HOME.
set -e
T=SailfishOS-5.2.0.15-i486
# A steps file path relative to the repository root.
STEPS="$HOME/b/${1:-test/silica-run/tour.json}"

# The target ships Mesa llvmpipe's EGL/GLES but not its DRI driver, which
# software rendering needs. Needs network (releases.jolla.com).
if ! sb2 -t $T ls /usr/lib/dri/swrast_dri.so >/dev/null 2>&1; then
    pkgs=$(sb2 -t $T -m sdk-install -R zypper -n --quiet se -u 'mesa-llvmpipe*' 2>/dev/null \
           | awk -F'|' '$2 ~ /dri|gallium/ { gsub(/ /, "", $2); print $2 }')
    echo "installing into the target: $pkgs"
    [ -n "$pkgs" ] && sb2 -t $T -m sdk-install -R zypper -n in $pkgs >/dev/null
fi

mkdir -p ~/b && cp -r /workspace/. ~/b/
cd ~/b/test/silica-run
sb2 -t $T qmake silicarun.pro >/dev/null
sb2 -t $T make -j4 >/dev/null 2>&1 || { sb2 -t $T make 2>&1 | grep -E 'error' >&2; exit 2; }

# Map tiles, search and routes from the mock server: reproducible, and no
# load on the real OSM services.
python3 ~/b/test/mock_server.py 8421 >/tmp/mock.log 2>&1 &
sleep 1

export XDG_RUNTIME_DIR=$HOME/wl WAYLAND_DISPLAY=wayland-0 QT_QPA_PLATFORM=wayland-egl
export LIBGL_ALWAYS_SOFTWARE=1 EGL_PLATFORM=wayland
rc=0
timeout 300 sb2 -t $T ./silicarun ~/b/harbour-sailmaps/qml/harbour-sailmaps.qml "$STEPS" ~/shots || rc=$?
echo "silicarun exit: $rc"
exit $rc
