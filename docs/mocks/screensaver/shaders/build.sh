#!/bin/bash
# Compile the round 3 shaders: common.glsl goes in front of each one.
set -euo pipefail
cd "$(dirname "$0")"
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
for n in "${@:-wings eclipse field}"; do for f in $n; do
  cat common.glsl "$f.frag" > "$tmp/$f.frag"
  /usr/lib/qt6/bin/qsb --glsl "300 es,150" --hlsl 50 --msl 12 -o "$f.frag.qsb" "$tmp/$f.frag"
done; done
