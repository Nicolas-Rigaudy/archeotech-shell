#!/bin/bash
# One review page from the full set of renders: a row per choice, dark then light.
#   docs/mocks/screensaver/board.sh <out-dir>      -> <out-dir>/review.png
set -euo pipefail
cd "${1:?out-dir}"
args=()
add() { args+=(-label "$1" "$2.png"); }
for m in dark light; do
  add "Picker A: list ($m)" picker-list-$m;            add "Picker B: gallery ($m)" picker-gallery-$m;   add "Picker C: compact ($m)" picker-compact-$m
  add "Preview A: beside the list ($m)" preview-beside-$m; add "Preview B: above the list ($m)" preview-above-$m; add "Preview C: on the desktop ($m)" preview-desktop-$m
  add "Card A: corner ($m)" card-corner-$m;            add "Card B: lower band ($m)" card-band-$m;       add "Card C: centred ($m)" card-centre-$m
done
add "Scene: aurora" scene-aurora-dark; add "Scene: project orbit" scene-orbit-dark; add "Scene: flip clock" scene-glance-dark
montage -background '#14141c' -fill '#e6e6f0' -font "$(fc-match -f '%{file}' 'Noto Sans')" -pointsize 34 \
  "${args[@]}" -depth 8 -tile 3x -geometry 1200x750+20+20 review.png
