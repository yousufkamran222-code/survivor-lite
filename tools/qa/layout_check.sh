#!/usr/bin/env bash
# QA step Q1 (docs/QA_PLAN.md): the layout checker at every window size, in
# the CrazyGames build (landscape on desktop sizes) and the plain build.
#   tools/qa/layout_check.sh [OUT_DIR] [--only NAME]
# Prints one summary line per size; details + screenshots of problems in OUT_DIR.
# Exit code 1 if any size has an S1/S2 problem.
set -u
cd "$(dirname "$0")/../.."
OUT="${1:-build/qa/layout}"
shift || true
mkdir -p "$OUT"
PHONES="720x1280 720x1560 720x1600 720x1100 900x1200"
DESKTOPS="800x450 907x510 1280x720 1920x1080 1280x800 1024x600"
rc=0
for build in crazygames plain; do
  for size in $PHONES $DESKTOPS; do
    flag=""
    [ "$build" = crazygames ] && flag="--crazygames"
    line=$(timeout 1200 xvfb-run -a godot --path . --rendering-driver opengl3 --resolution "$size" \
      -s res://tools/qa/layout_check.gd -- $flag --out "$OUT" "$@" 2>&1 | grep -E '^LAYOUT .*problem')
    status=$?
    echo "${line:-LAYOUT $size $build: did not finish}"
    if [ -z "$line" ] || ! echo "$line" | grep -q ': 0 screen problem'; then rc=1; fi
  done
done
exit $rc
