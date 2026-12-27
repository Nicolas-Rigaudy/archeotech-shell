#!/bin/bash
# Render the screensaver mocks (item_161) through scripts/shot.sh at 1920x1200.
#   docs/mocks/screensaver/render.sh <out-dir> <dark|light> <mock> [shot.sh args...]
# Mocks: see Stage.qml. Quickshell only accepts imports under its config root, so
# a temporary entry file sits in the repo root for the run and is removed after.
# Round 3 needs the Nest faces in fonts/ (not committed: Barlow Condensed, Orbitron, Oxanium from Google Fonts)
# and the bot art in bots/ (bots.mjs). After editing a shader: shaders/build.sh
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../../.." && pwd)"
OUT="${1:?out-dir}"; MODE="${2:?dark|light}"; MOCK="${3:?mock}"; shift 3
THEME=archeotech-mocha; [ "$MODE" = light ] && THEME=archeotech-latte
SIZE="${SIZE:-1920x1200}"
ENTRY="$ROOT/.mock-entry-$$.qml"
trap 'rm -f "$ENTRY"' EXIT
printf 'import Quickshell\nimport "docs/mocks/screensaver" as M\nShellRoot { M.Stage { mock: "%s" } }\n' "$MOCK" > "$ENTRY"
"$ROOT/scripts/shot.sh" --qml "$ENTRY" --renderer gles2 -w 5 --theme "$THEME" --pack base --flat 0 \
  --wallpaper "$ROOT/wallpapers/pexels-eberhardgross-1287145.jpg" \
  --mango-line "monitor_rule=name:HEADLESS-1,width:${SIZE%x*},height:${SIZE#*x},refresh:60,x:0,y:0,scale:1,rr:0" \
  --mango-line blur_layer=1 --mango-line blur_optimized=0 "$@" "$OUT/$MOCK-$MODE.png"
