#!/usr/bin/env bash
# Put the music beside a web export: the web build streams it with <audio>
# (Sfx, WEB_MUSIC_JS) instead of packing it, so it downloads after the game
# starts and is never decoded on the main thread. Ogg, plus MP3 for older
# Safari (web/music, made with ffmpeg -q:a 5 from the same tracks).
# Usage (repo root): tools/web_music.sh <export_dir>
set -euo pipefail
OUT="${1:?export dir}"
mkdir -p "$OUT/music"
cp assets/raw/juhani_junkala_action_chiptunes/*.ogg web/music/*.mp3 "$OUT/music/"
