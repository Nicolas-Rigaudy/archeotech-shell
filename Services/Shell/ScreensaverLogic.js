.pragma library
// Pure parts of the screensaver engine (item_162), covered by
// tests/qml/tst_screensaverlogic.qml. State lives in Screensaver.qml.

var CARD_MODES = ["overlay", "takeover", "off"]
var PLACEMENTS = ["top-left", "top", "top-right", "left", "center", "right",
                  "bottom-left", "bottom", "bottom-right"]
// Pointer travel (px) that counts as a move. The surface maps under a resting
// pointer, which sends one position event, and a nudged desk sends a pixel or two.
var MOVE_THRESHOLD = 6

function cardMode(v)  { return CARD_MODES.indexOf(v) !== -1 ? v : "overlay" }
function placement(v) { return PLACEMENTS.indexOf(v) !== -1 ? v : "center" }

// What is drawn: a card mode without a usable card is "off", so take-over never
// leaves an empty screen.
function effectiveMode(mode, hasCard) { return hasCard ? cardMode(mode) : "off" }

// Top-left corner of a w x h card on a screenW x screenH output. A card larger
// than the space inside the margins stays centred on that axis.
function cardPos(where, screenW, screenH, w, h, margin) {
    var p = placement(where)
    function axis(size, len, start, end) {
        if (len + 2 * margin > size || (!start && !end)) return Math.round((size - len) / 2)
        return start ? margin : size - len - margin
    }
    return { x: axis(screenW, w, /left/.test(p), /right/.test(p)),
             y: axis(screenH, h, /^top/.test(p), /^bottom/.test(p)) }
}

function moved(x0, y0, x, y) {
    var dx = x - x0, dy = y - y0
    return dx * dx + dy * dy >= MOVE_THRESHOLD * MOVE_THRESHOLD
}

// Screensaver items may animate unless motion is reduced or animations are off.
function mayAnimate(animScale, reduced) { return !reduced && animScale > 0 }
