#!/usr/bin/env bash
# Export the CrazyGames build and upload it to a private itch.io test page,
# so Yousuf can play it on PC and phone without downloading the zip
# (crazygamesv2, 2026-11-30). Same as tools/web_push.sh, but the CrazyGames
# preset and its own page. The page must exist on itch.io first (kind HTML,
# Restricted with a password, "Mobile friendly" on).
# Usage (repo root): tools/cg_push.sh [path/to/butler] [user/game]
# Needs: the web export templates, butler, and BUTLER_API_KEY in the environment.
set -euo pipefail
cd "$(dirname "$0")/.."  # always this repo, whatever folder it is called from
BUTLER="${1:-butler}"
TARGET="${2:-light213/petri-cg}:html5"
# CHEATS=1: a playtest build with the cheat menu; never upload that to CrazyGames.
if [ "${CHEATS:-0}" = 1 ]; then
  cp data/balance.json /tmp/balance.json.bak
  trap 'cp /tmp/balance.json.bak data/balance.json' EXIT
  sed -i 's/"cheats": false,/"cheats": true,/' data/balance.json
fi
tools/crazygames_build.sh
if [ "${CHEATS:-0}" = 1 ]; then rm -f build/crazygames.zip; fi  # that name is the one to submit
"$BUTLER" push build/crazygames "$TARGET" --userversion "$(git rev-parse --short=7 HEAD)"
"$BUTLER" status "$TARGET"
