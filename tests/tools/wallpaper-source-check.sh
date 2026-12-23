#!/bin/bash
# Wallpaper source check (item_146), run INSIDE a nested session:
#   scripts/shot.sh --fresh --theme archeotech-latte --outputs 2 --burst 45 -i 0 \
#     --module tests/fixtures/modules/wallpaper-test \
#     --exec "bash $PWD/tests/tools/wallpaper-source-check.sh <out dir>" /tmp/end.png
# (--theme is needed: the service waits for a theme before it applies anything.
# --burst only widens the time shot.sh allows the session.)
# Switches between the sources and checks what reached the screen each time, and
# that a source that is not active never applies. Prints PASS/FAIL lines to
# <out dir>/check.log. Takes about 45 s.
# It writes to $HOME's config and sets the wallpaper: never outside a nested session.
case "$HOME" in */archeotech-shot.*) ;; *) echo "refused: run this through scripts/shot.sh --exec (see the header)" >&2; exit 2 ;; esac
[ -n "$QSPID" ] && [ -n "$1" ] || { echo "refused: needs QSPID and an output directory" >&2; exit 2; }
OUT="$1"; mkdir -p "$OUT"; exec > "$OUT/check.log" 2>&1
fails=0
W="$(mktemp -d)"
CFG="$HOME/.config/archeotech/config.json"
LAST="$HOME/.cache/wallpaper"
ipc()    { qs ipc --pid "$QSPID" call wallpaper "$@"; }
field()  { ipc status | python3 -c 'import json,sys; print(json.load(sys.stdin)[sys.argv[1]])' "$1"; }
check()  { if [ "$2" = "$3" ]; then echo "PASS $1 ($2)"; else echo "FAIL $1: got '$2', want '$3'"; fails=$((fails+1)); fi; }
# becomes <name> <want> <command...>: polls up to 8 s for the value.
becomes() {
  local name="$1" want="$2" got=""; shift 2
  for _ in $(seq 40); do got="$("$@")"; [ "$got" = "$want" ] && break; sleep 0.2; done
  check "$name" "$got" "$want"
}
# Longer than the service's 0.8 s debounce plus an apply: for "nothing happens".
quiet()  { sleep 2.5; }
shown()  { basename "$(cat "$LAST/last-wallpaper" 2>/dev/null)"; }
second() { cut -sf2 "$LAST/last-screens" 2>/dev/null | sed 's|.*/||'; }
layers() { mmsg get all-layers | grep -o 'quickshell:wallpaper' | wc -l; }
# conf key value: sets one config.json key (flat or nested, as the file has it).
conf()   { python3 - "$CFG" "$1" "$2" <<'PY'
import json, os, sys
path, key, value = sys.argv[1], sys.argv[2], json.loads(sys.argv[3])
d = json.load(open(path)) if os.path.exists(path) else {}
if key in d or "." not in key: d[key] = value
else:
    node = d
    *parents, leaf = key.split(".")
    for p in parents: node = node.setdefault(p, {})
    node[leaf] = value
os.makedirs(os.path.dirname(path), exist_ok=True)
json.dump(d, open(path, "w"))
PY
}
options() { conf wallpaper.options "{\"wallpaper-test\": {\"dir\": \"$1\", \"live\": ${2:-false}}}"; }

i=0; c=(navy khaki darkgreen palegreen maroon gray)
for n in slot-dark slot-light plugin-dark plugin-light plugin-second start; do
  magick -size 640x360 "xc:${c[$i]}" "$W/$n.png"; i=$((i+1))
done
(awww-daemon >/dev/null 2>&1 &); sleep 1
MODE="$(field mode)"
"$HOME/.local/bin/wallpaper-set.sh" "$W/start.png" >/dev/null 2>&1

conf wallpaper.dark "\"$W/slot-dark.png\""; conf wallpaper.light "\"$W/slot-light.png\""
becomes "the mode's slot is applied" "slot-$MODE.png" shown
check "default source"               "$(field source)" mode
check "unknown source refused"       "$(ipc source plugin:nope)" false
check "source unchanged"             "$(field source)" mode

options "$W"; quiet
check "registered plugin not active: nothing applied" "$(shown)" "slot-$MODE.png"
check "plugin source accepted"       "$(ipc source plugin:wallpaper-test)" true
check "plugin is the source"         "$(field source)" plugin:wallpaper-test
becomes "the plugin's image is applied" "plugin-$MODE.png" shown
check "no per-output image in the same layout" "$(second)" ""

conf "wallpaper.$MODE" "\"$W/start.png\""; quiet
check "a slot change does not apply over the plugin" "$(shown)" "plugin-$MODE.png"
conf "wallpaper.$MODE" "\"$W/slot-$MODE.png\""

conf wallpaper.layout '"screens"'
becomes "the plugin's own image on one output" plugin-second.png second
sleep 1; grim "$OUT/plugin-screens.png"
conf wallpaper.layout '"same"'
becomes "back to one image" "" second

options "$W" true
becomes "live surface on every output" 2 layers
sleep 0.5; grim "$OUT/live.png"
# awww mapping after the surface (login race, daemon restart) must not cover it.
awww kill >/dev/null 2>&1; sleep 0.5; (awww-daemon >/dev/null 2>&1 &); sleep 1
awww img -t none "$W/plugin-$MODE.png" >/dev/null 2>&1; sleep 0.5; grim -o HEADLESS-1 "$OUT/live-restart.png"
check "live surface stays above a restarted awww" \
  "$(magick "$OUT/live-restart.png" -gravity West -crop 1x1+100+20 +repage -format '%[hex:p{0,0}]' info:)" D020D0

check "fixed accepted"               "$(ipc source fixed)" true; quiet
check "fixed keeps what is on screen" "$(shown)" "plugin-$MODE.png"
check "live surface gone"            "$(layers)" 0
ipc source mode >/dev/null
becomes "back to the mode's slot"    "slot-$MODE.png" shown
options /nowhere; quiet
check "the inactive plugin applies nothing" "$(shown)" "slot-$MODE.png"
options "$W"

# Fast switches: only the last one may stay on screen.
for s in plugin:wallpaper-test fixed plugin:wallpaper-test mode; do ipc source "$s" >/dev/null; done; quiet
check "last switch wins"             "$(shown)" "slot-$MODE.png"
ipc source plugin:wallpaper-test >/dev/null
becomes "plugin again"               "plugin-$MODE.png" shown
conf plugins.disabled '["wallpaper-test"]'
becomes "disabled plugin falls back" mode field source
becomes "fallback applies the slot"  "slot-$MODE.png" shown
echo "status: $(ipc status)"
echo "failures: $fails"
rm -rf "$W"
