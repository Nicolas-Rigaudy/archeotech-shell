#!/bin/bash
# Render several mocks, three at a time, and print each one's QML errors.
#   docs/mocks/screensaver/check.sh <out-dir> <mode>:<mock> ...
# The logs stay in /tmp/screensaver-mocks (overwritten by the next run).
HERE="$(dirname "$0")"; OUT="${1:?out-dir}"; shift
mkdir -p /tmp/screensaver-mocks
one() {
  log="/tmp/screensaver-mocks/${3/:/-}.log"
  : > "$log"
  res=$("$1/render.sh" "$2" "${3%%:*}" "${3#*:}" --exec "cp \"\$HOME/../../log/qs.log\" $log" 2>&1)
  echo "== $3: $(grep -E '^shot|fail|error' <<<"$res" | head -3 | sed 's/.*screensaver\///')"
  [ -s "$log" ] || echo "   no log captured"
  sed 's/\x1b\[[0-9;]*m//g' "$log" | grep -E 'WARN|ERROR' | grep -v 'built against' | sort | uniq -c | head -8
}
export -f one
printf '%s\n' "$@" | xargs -P3 -I{} bash -c 'one "$@"' _ "$HERE" "$OUT" {}
