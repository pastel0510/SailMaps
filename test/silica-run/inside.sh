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

# Messages that come from this setup, not from the app: no device config
# (pixel ratio), no window decorations under Weston, and the app icon is
# only installed by the RPM. Any other warning fails the run.
export SILICARUN_IGNORE="No pixel ratio defined|Defaulting to pixel ratio|No decoration plugins|/usr/share/icons/hicolor/86x86/apps/harbour-sailmaps.png"

export XDG_RUNTIME_DIR=$HOME/wl WAYLAND_DISPLAY=wayland-0 QT_QPA_PLATFORM=wayland-egl
export LIBGL_ALWAYS_SOFTWARE=1 EGL_PLATFORM=wayland
# Diagnostics first: does GL work at all (plain QtQuick), with Mesa's
# llvmpipe (LLVM JIT) and with softpipe (no JIT)? Then the app.
gdb_run() {   # gdb_run <log-prefix> <qml> <steps>
    sb2 -t $T which gdb >/dev/null 2>&1 || return 0
    timeout 300 sb2 -t $T gdb -q -batch -ex run -ex 'info sharedlibrary' -ex 'bt 30' \
        -ex 'info registers eip' -ex 'x/6i $pc' \
        --args ./silicarun "$2" "$3" ~/shots 2>&1 | grep -v '^\[New LWP' | tail -120
}
for drv in llvmpipe softpipe; do
    echo "== GL smoke, GALLIUM_DRIVER=$drv =="
    src=0
    GALLIUM_DRIVER=$drv timeout 120 sb2 -t $T ./silicarun ~/b/test/silica-run/smoke.qml \
        ~/b/test/silica-run/smoke.json ~/shots > /tmp/smoke-$drv.log 2>&1 || src=$?
    cat /tmp/smoke-$drv.log
    [ -f ~/shots/00-smoke.png ] && mv ~/shots/00-smoke.png ~/shots/00-smoke-$drv.png
    if grep -q -e 'signal [0-9]' /tmp/smoke-$drv.log; then
        GALLIUM_DRIVER=$drv gdb_run smoke ~/b/test/silica-run/smoke.qml ~/b/test/silica-run/smoke.json
    elif [ $src -eq 0 ] && [ -z "$GOOD_DRIVER" ]; then
        GOOD_DRIVER=$drv
    fi
done
echo "GL driver used for the app: ${GOOD_DRIVER:-llvmpipe (none passed)}"
export GALLIUM_DRIVER=${GOOD_DRIVER:-llvmpipe}

rc=0
timeout 300 sb2 -t $T ./silicarun ~/b/harbour-sailmaps/qml/harbour-sailmaps.qml "$STEPS" ~/shots \
    > >(tee /tmp/run.log) 2>&1 || rc=$?
sleep 1   # let tee finish
echo "silicarun exit: $rc"
# A crash (sb2 reports it as exit 1 plus a line naming the signal): run it
# again under gdb for a backtrace.
if grep -q -e 'signal [0-9]' -e 'core dumped' /tmp/run.log; then
    gdb_run app ~/b/harbour-sailmaps/qml/harbour-sailmaps.qml "$STEPS"
fi
exit $rc
