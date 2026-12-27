#!/bin/bash
# Compile the shaders. common.glsl goes in front of the round 3 ones; calm and bot (round 4) stand alone.
set -euo pipefail
cd "$(dirname "$0")"
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
for n in "${@:-wings eclipse field calm bot}"; do for f in $n; do
  case $f in calm|bot) cat "$f.frag" ;; *) cat common.glsl "$f.frag" ;; esac > "$tmp/$f.frag"
  /usr/lib/qt6/bin/qsb --glsl "300 es,150" --hlsl 50 --msl 12 -o "$f.frag.qsb" "$tmp/$f.frag"
done; done
