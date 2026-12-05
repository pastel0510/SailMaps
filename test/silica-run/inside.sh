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
# software rendering needs; gdb gives a backtrace if the app crashes. From
# ~/rpms if present (no network needed), else from releases.jolla.com, and
# then the RPMs are saved to ~/shots/rpms for the next offline run.
TARGET_ROOT=/srv/mer/targets/$T
if ! sb2 -t $T ls /usr/lib/dri/swrast_dri.so >/dev/null 2>&1; then
    if ls ~/rpms/*.rpm >/dev/null 2>&1; then
        mkdir -p ~/rpmtmp && cp ~/rpms/*.rpm ~/rpmtmp/
        sb2 -t $T -m sdk-install -R rpm -i --nodeps --replacepkgs ~/rpmtmp/*.rpm
    else
        sb2 -t $T -m sdk-install -R zypper -n in --download-only mesa-llvmpipe-dri-swrast-driver gdb >/dev/null || true
        sb2 -t $T -m sdk-install -R zypper -n in mesa-llvmpipe-dri-swrast-driver gdb >/dev/null
        mkdir -p ~/shots/rpms
        find "$TARGET_ROOT/var/cache/zypp/packages" -name '*.rpm' -exec cp {} ~/shots/rpms/ \; 2>/dev/null || true
    fi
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
timeout 300 sb2 -t $T ./silicarun ~/b/harbour-sailmaps/qml/harbour-sailmaps.qml "$STEPS" ~/shots \
    > >(tee /tmp/run.log) 2>&1 || rc=$?
sleep 1   # let tee finish
echo "silicarun exit: $rc"
# A crash (sb2 reports it as exit 1 plus a line naming the signal): run it
# again under gdb for a backtrace.
if grep -q -e 'signal [0-9]' -e 'core dumped' /tmp/run.log && sb2 -t $T which gdb >/dev/null 2>&1; then
    timeout 300 sb2 -t $T gdb -q -batch -ex run -ex 'thread apply all bt 25' \
        --args ./silicarun ~/b/harbour-sailmaps/qml/harbour-sailmaps.qml "$STEPS" ~/shots 2>&1 | tail -150
fi
exit $rc
