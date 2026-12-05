#!/bin/bash
# Runs inside the Sailfish SDK container; started by start-app.sh.
#   ~/app.rpm   the RPM to install     ~/wl   the host's Wayland socket dir
#   ~/out       output
set -e
T=SailfishOS-5.2.0.15-i486
if ! sb2 -t $T ls /usr/lib/dri/swrast_dri.so >/dev/null 2>&1; then
    sb2 -t $T -m sdk-install -R zypper -n in mesa-llvmpipe-dri-swrast-driver >/dev/null
fi
mkdir -p ~/r && cp ~/app.rpm ~/r/
sb2 -t $T -m sdk-install -R rpm -i --nodeps --replacepkgs ~/r/app.rpm

export XDG_RUNTIME_DIR=$HOME/wl WAYLAND_DISPLAY=wayland-0 QT_QPA_PLATFORM=wayland-egl
export LIBGL_ALWAYS_SOFTWARE=1 EGL_PLATFORM=wayland GALLIUM_DRIVER=llvmpipe
# Qt's messages to the console, not the journal.
export QT_LOGGING_TO_CONSOLE=1
rc=0
timeout "$START_SECONDS" sb2 -t $T /usr/bin/harbour-sailmaps > ~/out/app.log 2>&1 || rc=$?
cat ~/out/app.log
# 124: still running when the timeout stopped it, which is what should happen.
# sb2 reports how the app ended; signal 15 is timeout's own SIGTERM.
if [ $rc -ne 124 ] || grep -E 'signal [0-9]+|core dumped|is not a type|is not installed' ~/out/app.log | grep -qv 'signal 15$'; then
    echo "harbour-sailmaps did not keep running (exit $rc)"
    if sb2 -t $T which gdb >/dev/null 2>&1; then
        timeout 120 sb2 -t $T gdb -q -batch -ex run -ex 'bt 40' --args /usr/bin/harbour-sailmaps 2>&1 | tail -60
    fi
    exit 1
fi
echo "harbour-sailmaps kept running for $START_SECONDS s"
