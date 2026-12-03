#!/usr/bin/env bash
# QA step Q3 (docs/QA_PLAN.md): the soak matrix, 4 processes at a time.
#   CrazyGames build: every mode × Virulence 1/5/10 × deck free/bought/mixed (rich profile)
#   plain build: every mode × Virulence 1/5/10 (rich profile)
#   both builds: a first launch (Patient Zero, then the modes as they unlock, with coaches)
#   tools/qa/soak.sh [OUT_DIR]
# One log per process in OUT_DIR; prints each process's summary line. Exit 1 on any failure.
set -u
cd "$(dirname "$0")/../.."
OUT="${1:-build/qa/soak}"
mkdir -p "$OUT"
run() {  # name, args...
  local name=$1; shift
  timeout 5400 godot --headless --path . -s res://tools/qa/soak.gd -- "$@" > "$OUT/$name.log" 2>&1
  echo "$name: $(grep -E '^SOAK (ok|FAIL):' "$OUT/$name.log" || echo 'did not finish')"
}
for m in classic infection swarm nucleus; do run "cg_$m" --crazygames --modes $m --seed 1 --speed 16 & done
wait
run plain_all --modes classic,infection,swarm,nucleus --decks free --seed 2 --speed 16 &
run cg_new --crazygames --profile new --runs 10 --seed 3 --speed 16 &
run plain_new --profile new --runs 10 --seed 4 --speed 16 &
wait
! grep -L -E '^SOAK ok:' "$OUT"/*.log | grep -q .
