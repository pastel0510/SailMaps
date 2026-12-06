#!/bin/sh
# Run on the phone, from the Terminal app, in the unpacked render-test
# directory:  sh run.sh            (Turku from SailMaps' downloaded maps, if
#                                    any; else CoMaps' test map of Minsk)
#             sh run.sh LAT LON ZOOM
# It draws for 10 s and saves render-light.png and render-dark.png here,
# and the log in render.log. Send those back.
cd "$(dirname "$0")" || exit 1
MAPS=$HOME/.local/share/org.sailmaps/SailMaps/maps
if [ $# -ge 3 ]; then LAT=$1; LON=$2; ZOOM=$3
elif ls "$MAPS"/*.mwm >/dev/null 2>&1; then LAT=60.4518; LON=22.2666; ZOOM=16
else MAPS=$PWD/maps; LAT=53.9; LON=27.56; ZOOM=16
fi
[ -d "$MAPS" ] || MAPS=$PWD/maps
export MWM_RESOURCES_DIR=$PWD/data/ MWM_WRITABLE_DIR=$MAPS/ XDG_CONFIG_HOME=$PWD/cfg LANG=${LANG:-C.UTF-8}
mkdir -p cfg
{
  echo "maps: $MAPS ($LAT $LON zoom $ZOOM)"
  ./render-test "$LAT" "$LON" "$ZOOM" render-light.png 19 2>&1
  echo "exit $?"
  ./render-test "$LAT" "$LON" "$ZOOM" render-dark.png 20 2>&1
  echo "exit $?"
} > render.log 2>&1
tail -5 render.log
ls -la render-*.png 2>/dev/null
