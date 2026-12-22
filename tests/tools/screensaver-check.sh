#!/bin/bash
# Screensaver engine check (item_162), run INSIDE a nested session:
#   scripts/shot.sh --outputs 2 --burst 40 -i 0 --module tests/fixtures/modules/screensaver-test \
#     --set screensaver.source=screensaver-test \
#     --exec "bash $PWD/tests/tools/screensaver-check.sh <out dir>" /tmp/end.png
# (--burst only widens the time shot.sh allows the session.)
# Starts the screensaver, ends it by key, pointer, click and stop, and checks that
# every output is covered, focus returns to the previous window and the ending
# key does not reach it. Prints PASS/FAIL lines to <out dir>/check.log.
OUT="$1"; mkdir -p "$OUT"; exec > "$OUT/check.log" 2>&1
fails=0
ipc()     { qs ipc --pid "$QSPID" call screensaver "$@"; }
focused() { mmsg get focusing-client | python3 -c 'import json,sys; d=json.load(sys.stdin); print(d.get("id"), d.get("appid"))'; }
layers()  { mmsg get all-layers | grep -o 'quickshell:screensaver' | wc -l; }
active()  { ipc status | python3 -c 'import json,sys; print(json.load(sys.stdin)["active"])'; }
check()   { if [ "$2" = "$3" ]; then echo "PASS $1 ($2)"; else echo "FAIL $1: got '$2', want '$3'"; fails=$((fails+1)); fi; }

input()   { echo "$*" >&3; }

# One virtual keyboard and pointer for the whole run.
TMP="$(mktemp -d)"; TYPED="$TMP/typed"; mkfifo "$TMP/input"
python3 "$(dirname "$0")/wl-input.py" < "$TMP/input" &
exec 3> "$TMP/input"
kitty --class other sh -c 'sleep 600' >/dev/null 2>&1 &
sleep 2
kitty --class typing sh -c "stty -echo -icanon; cat > '$TYPED'" >/dev/null 2>&1 &
sleep 3
want="$(focused)"
echo "outputs: $(mmsg get all-monitors | grep -o 'HEADLESS-[0-9]' | sort -u | paste -sd' ')   window before: $want"
input type pre; sleep 0.5
check "keys reach the window before the start" "$(cat "$TYPED")" pre
check "previous window is the typing one" "${want#* }" typing

end_by() {   # name, command that should end it
  ipc start; sleep 1.2
  check "$1: active"              "$(active)" True
  check "$1: a surface per output" "$(layers)" 2
  grim "$OUT/$1-running.png"
  eval "$2"; sleep 0.2
  check "$1: ended"               "$(active)" False
  sleep 1
  check "$1: surfaces gone"       "$(layers)" 0
  check "$1: focus restored"      "$(focused)" "$want"
}
ipc start; sleep 1.5
check "resting pointer does not end it" "$(active)" True
input move 2 0; sleep 0.3
check "2 px nudge does not end it" "$(active)" True
ipc stop; sleep 1

end_by key     "input type x"
end_by pointer "input move 40 0"
end_by click   "input click"
end_by stop    "ipc stop"
input type hello; sleep 0.5
check "only later keys reach the window" "$(cat "$TYPED")" prehello

check "preview of an unknown source" "$(ipc preview nope)" false
check "unknown source starts nothing" "$(active)" False
echo "status: $(ipc status)"
echo "failures: $fails"
