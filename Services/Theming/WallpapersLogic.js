.pragma library
// Per-screen wallpaper helpers (item_148 wave 2), pure so tests/qml can run them.
//
// config.json `wallpaper`:
//   light / dark      the all-screens image per mode ("" = keep what is on screen)
//   fit / anchor      the all-screens fit (screens of the other orientation)
//   layout            "same" (one image everywhere) | "screens" (an image per screen)
//                     | "span" (one image across the arrangement, item_148 wave 3;
//                     uses the all-screens images and Keep, no per-screen fit)
//   screens           { "<output>": { light, dark, fit, anchor } }; a missing or
//                     empty field inherits the all-screens value. Fit and anchor
//                     apply in both layouts; the images only in "screens".
//   source            who chooses the image (item_146): "mode" (the light/dark
//                     slots) | "fixed" (one image for both modes, its slot is
//                     `fixed`, also per screen) | "plugin:<id>"

var FITS = ["fill", "blur", "edges"]
var ANCHORS = ["left", "centre", "right"]

function _obj(v) { return v && typeof v === "object" && !Array.isArray(v) ? v : {} }

// One field of one screen's entry ("" when unset).
function screenValue(screens, name, key) {
    var s = _obj(_obj(screens)[name])
    var v = s[key]
    return typeof v === "string" ? v : ""
}

// The fit / anchor a screen uses: its own valid value, else the all-screens one.
function fitOf(fit, screens, name) {
    var own = name ? screenValue(screens, name, "fit") : ""
    if (FITS.indexOf(own) >= 0) return own
    return FITS.indexOf(fit) >= 0 ? fit : "fill"
}
function anchorOf(anchor, screens, name) {
    var own = name ? screenValue(screens, name, "anchor") : ""
    if (ANCHORS.indexOf(own) >= 0) return own
    return ANCHORS.indexOf(anchor) >= 0 ? anchor : "centre"
}

// A copy of `screens` with screens[name][key] = value; "" or undefined removes
// the field, and a screen left with no fields is removed.
function withScreen(screens, name, key, value) {
    var next = JSON.parse(JSON.stringify(_obj(screens)))
    var s = _obj(next[name])
    if (value === undefined || value === null || value === "") delete s[key]
    else s[key] = value
    if (Object.keys(s).length) next[name] = s
    else delete next[name]
    return next
}

// { name: path } of the screens with their own image for `mode` (layout
// "screens" only), keeping only paths `known(path)` accepts when given.
function screenImages(layout, screens, mode, known) {
    var out = {}
    if (layout !== "screens") return out
    var all = _obj(screens)
    var names = Object.keys(all).sort()
    for (var i = 0; i < names.length; i++) {
        var p = screenValue(all, names[i], mode)
        if (p && (!known || known(p))) out[names[i]] = p
    }
    return out
}

// wallpaper-set.sh arguments: <main> [--screen NAME IMAGE]... (sorted by name),
// or <main> --span (the screens' own images do not apply then).
function args(main, images, span) {
    var a = [main]
    if (span) return a.concat(["--span"])
    var names = Object.keys(_obj(images)).sort()
    for (var i = 0; i < names.length; i++) a.push("--screen", names[i], images[names[i]])
    return a
}

// A string that is equal for two plans that put the same images on screen.
function signature(main, images, span) { return args(main || "", images, span).join("\n") }

// The image shown on `name`: its own, else the main one.
function shownOn(main, images, name) { return _obj(images)[name] || main || "" }

// Parse last-screens ("NAME<TAB>PATH" lines) into { name: path }.
function parseScreens(text) {
    var out = {}
    var lines = (text || "").split("\n")
    for (var i = 0; i < lines.length; i++) {
        var t = lines[i].indexOf("\t")
        if (t <= 0) continue
        var p = lines[i].slice(t + 1).trim()
        if (p) out[lines[i].slice(0, t)] = p
    }
    return out
}

// WALLPAPER_CONFIG for wallpaper-set.sh: the fits only (images go as arguments).
// Span ignores the screens' own fits, so none are sent.
function envConfig(fit, anchor, screens, span) {
    var sc = {}
    if (span) return JSON.stringify({ fit: fit, anchor: anchor, screens: sc })
    var all = _obj(screens)
    var names = Object.keys(all)
    for (var i = 0; i < names.length; i++) {
        var f = screenValue(all, names[i], "fit"), a = screenValue(all, names[i], "anchor")
        if (f || a) sc[names[i]] = { fit: f, anchor: a }
    }
    return JSON.stringify({ fit: fit, anchor: anchor, screens: sc })
}

// ── Sources (item_146, docs/WALLPAPER_API.md) ───────────────────────────────
var BUILTIN_SOURCES = ["mode", "fixed"]
var PLUGIN_TARGET = "wallpaper-source"

// The module id of a "plugin:<id>" source, "" for a built-in one.
function pluginId(source) {
    return typeof source === "string" && source.indexOf("plugin:") === 0 ? source.slice(7) : ""
}

// The one source that is active: the saved one, or "mode" when it is unknown or
// its plugin cannot be used (`usable(id)`: missing, disabled, incompatible).
function activeSource(saved, usable) {
    if (BUILTIN_SOURCES.indexOf(saved) >= 0) return saved
    var id = pluginId(saved)
    return id && usable(id) ? saved : "mode"
}

// The slot a built-in source reads and a pick fills. Under a plugin it is the
// mode's: a pick there goes back to the light/dark wallpapers.
function activeSlot(source, mode) { return source === "fixed" ? "fixed" : mode }

// A proposed path as wallpaper-set.sh takes it; "" for anything but an absolute file.
function cleanPath(p) {
    var s = p === undefined || p === null ? "" : String(p)
    if (s.indexOf("file://") === 0) {
        s = s.slice(7)
        try { s = decodeURIComponent(s) } catch (e) {}   // a bare % in the name: not encoded
    }
    return s.charAt(0) === "/" ? s : ""
}

// What a plugin's { path, screens } puts on screen: { main, images }, or null to
// keep what is there. Images per output count only in the "screens" layout, as
// for the built-in sources.
function proposalPlan(proposal, layout, current) {
    var p = _obj(proposal), path = cleanPath(p.path), images = {}
    if (layout === "screens") {
        var all = _obj(p.screens)
        for (var name in all) {
            var own = cleanPath(all[name])
            if (own) images[name] = own
        }
    }
    if (!path && !Object.keys(images).length) return null
    var main = path || current
    return main ? { main: main, images: images } : null
}
