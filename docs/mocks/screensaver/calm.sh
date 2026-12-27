#!/bin/bash
# Render round 4 mocks, four at once (more and the capture fires before the mock is up).
#   docs/mocks/screensaver/calm.sh <out-dir> <mock>...      SIZE=3840x2400 for wallpaper files
set -euo pipefail
export HERE OUT SIZE="${SIZE:-1920x1200}"
HERE="$(cd "$(dirname "$0")" && pwd)"; OUT="${1:?out-dir}"; shift
mkdir -p "$OUT"
one() {
  local f="$OUT/$1-dark.png" top
  timeout 60 bash "$HERE/render.sh" "$OUT" dark "$1" -w 4 > "$OUT/$1.log" 2>&1 || { echo "failed: $1"; return 1; }
  # The mocks are dark at the top left. The stand-in photo behind them is not.
  top=$(magick "$f" -crop 40x40+20+300 -resize 1x1! -colorspace Gray -format '%[fx:int(100*u)]' info:)
  [ "$top" -lt 35 ] || { echo "mock not up in time: $1"; return 1; }
}
export -f one
printf '%s\n' "$@" | xargs -P4 -I{} bash -c 'one {}'
