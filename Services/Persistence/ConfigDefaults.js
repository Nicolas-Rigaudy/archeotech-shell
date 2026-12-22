.pragma library
// Defaults for config.json keys that Settings can reset (item_138), declared once.
// Config.get(key) with no second argument falls back to this table; a key here
// must not also carry an inline default at its call sites (tests/py enforces it).
// Reset removes the key from config.json, so the value follows this table again.

var DEFAULTS = {
    "appearance.fontScale":           1,
    "appearance.flatMode":            false,
    "appearance.animScale":           1,         // 0 = off, 0.5 quick, 1 normal, 1.5 slow
    "appearance.reducedMotion":       false,     // spatial motion instant, no decorative loops
    "appearance.glass":               "",        // "" = the mode's preset (glass-presets.json)
    "appearance.glassBlur":           "xray",    // layer blur over windows: xray (wallpaper) | windows
    "appearance.blurTune":            "none",    // Blur-mode compensation: none | brightness | tint | opacity (glass-presets.json blurTunes)
    "appearance.coverageBlur":        "auto",    // patched scenefx (coverage-weighted blur): auto (marker file) | on | off
    "clock.format":                   "24h",
    "clock.seconds":                  false,
    "clock.date":                     "short",
    "notifications.toastTimeout":     5000,
    "notifications.maxToasts":        5,
    "notifications.showOnFullscreen": false,
    "notifications.persistDnd":       false,
    "scroller.proportion":            0.98,
    "dashboard.scanRoots":            ["~/Projects"],
    "input.repeatDelay":              600,       // unset input.* = mango's own value
    "input.repeatRate":               25,
    "input.tapToClick":               true,
    "input.naturalScroll":            true,
    "input.disableWhileTyping":       true,
    "input.pointerSpeed":             0,
    "nightLight.temperature":         4000,
    "screensaver.source":             "",        // module id; "" = plain black
    "screensaver.card":               "screensaver-clock",
    "screensaver.cardMode":           "overlay", // overlay | takeover | off
    "screensaver.cardPlacement":      "center",  // ScreensaverLogic.PLACEMENTS (overlay only)
    "screensaver.options":            {},        // { module id: { configSchema key: value } }
    "storage.warnPct":                15,        // item_181: % of / free at which the bar widget warns (disk-alert.sh's default)
    "storage.critPct":                8,         // item_181: % free that is critical
    "wallpaper.light":                "",        // item_140: "" = keep what is on screen
    "wallpaper.dark":                 "",
    "wallpaper.fit":                  "fill",    // item_148: fill | blur | edges (screens of the other orientation)
    "wallpaper.anchor":               "centre",  // item_148: left | centre | right (fill only)
    "wallpaper.layout":               "same",    // item_148: same | screens (an image per output) | span (one image across all)
    "wallpaper.screens":              {},        // item_148: { output: { light, dark, fixed, fit, anchor } }
    "wallpaper.source":               "mode",    // item_146: mode (light/dark slots) | fixed | plugin:<id>
    "wallpaper.fixed":                "",        // item_146: the image of the fixed source
    "wallpaper.options":              {}         // item_146: { "<module id>": { ... } } for wallpaper plugins
}

function has(key) { return DEFAULTS.hasOwnProperty(key) }
// Shared value: callers must copy an array/object before changing it.
function value(key) { return has(key) ? DEFAULTS[key] : undefined }

// True when `current` (undefined = unset) differs from the key's default.
function isModified(key, current) {
    if (current === undefined || !has(key)) return false
    return JSON.stringify(current) !== JSON.stringify(DEFAULTS[key])
}
