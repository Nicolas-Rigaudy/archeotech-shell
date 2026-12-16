pragma Singleton
import QtQuick
import QtCore
import Quickshell.Io
import "MotionLogic.js" as Motion
import "PaletteLogic.js" as Palette

QtObject {
    id: root

    // ── Aesthetic mode ───────────────────────────────────────────────────────
    // flatMode drops the DEPTH cues — no sheen gradient, no drop shadows — for a
    // flatter look. It does NOT touch opacity: the shell stays translucent glass in
    // both modes (transparency + blur are always on); flat is just glass minus the
    // skeuomorphic 3D. Opacity is a separate, PACK-driven decision (packMaterialFlat
    // → opaque slab) — see the glassBg/surfaceCard tokens. Set from shell.qml (bound
    // to Persistence.Config "appearance.flatMode"); Commons can't import a Service,
    // so it's a plain settable prop driven from above. depthFlat/shadowStrength gate
    // the shading branches; shared primitives multiply shadowStrength into shadow
    // alpha (1 = 3D, 0 = flat).
    property bool flatMode: false
    // depthFlat = "no depth cues" (sheen + shadows off). A "matte" pack is OPAQUE
    // but still DIMENSIONAL, so it keeps depth (depthFlat false) while packMaterialFlat
    // makes it opaque. With no matte pack, depthFlat == flatMode.
    readonly property bool depthFlat: flatMode && !root.packMaterialMatte
    // Light themes (item_111): the theme's mode, unless a pack owns the palette.
    // Light surfaces get their own recipe (panel = side-pane colour, lighter
    // "paper" cards, sheen lit toward base, soft shadows); dark values are untouched.
    readonly property bool isLight: !root.packOwnsPalette && !!(root._data && root._data.mode === "light")
    // Glass opacity preset (item_139): "solid" | "glass" (an unknown saved value,
    // e.g. the old "soft", falls back to the table default), set from
    // shell.qml (Persistence.Config "appearance.glass"), same wiring as flatMode.
    // The alphas live in ONE table, themes/glass-presets.json, shared with
    // theme-switch.py (kitty) and contrast-check.py --glass. A pack material
    // flat/matte stays opaque whatever the preset; any active pack owns material
    // (adr_027, the control is hidden), so it uses the table default.
    property string glassPreset: ""
    property var _glassTable: ({})
    readonly property string glassDefault: (root._glassTable && root._glassTable["default"]) || "glass"
    readonly property string effectiveGlassPreset: {
        var t = root._glassTable && root._glassTable.presets
        var known = !!(t && t[root.glassPreset])
        return (root.activePack !== "" || !known) ? root.glassDefault : root.glassPreset
    }
    // Options for the Settings control, in the table's order: [{ value, label }].
    readonly property var glassPresets: {
        var t = root._glassTable
        return ((t && t.order) || []).map(id => ({ value: id, label: (t.presets[id] && t.presets[id].label) || id }))
    }
    property FileView _glassFile: FileView {
        path: decodeURIComponent(Qt.resolvedUrl("../themes/glass-presets.json").toString().replace("file://", ""))
        blockLoading: true
        printErrors: false
        onTextChanged: {
            try { root._glassTable = JSON.parse(text()) } catch (_) {}
        }
    }
    // Alpha of one surface role (panel | panelAlt | card) for the active preset
    // and mode. Opaque (1.0) for a pack slab, or if the table is unreadable.
    function glassAlpha(role) {
        if (root.packMaterialFlat) return 1.0
        var t = root._glassTable && root._glassTable.presets
        var p = t && (t[root.effectiveGlassPreset] || t[root.glassDefault])
        var mode = root.isLight ? "light" : "dark"
        // Blur mode (blur over windows) may carry its own alphas: the blurred
        // window reads darker than the X-ray wallpaper, so the panel can let
        // more of it through (owner, 2026-10-15). Falls back to the base alphas.
        var w = p && root.layerBlur && root.glassBlur === "windows" && p[mode + "Windows"]
        if (w && w[role] !== undefined) return w[role]
        var m = p && p[mode]
        var a = (m && m[role] !== undefined) ? m[role] : 1.0
        // blurTune "opacity": panels sit at least that opaque in Blur mode.
        if (root.blurTune === "opacity" && (role === "panel" || role === "panelAlt"))
            a = Math.max(a, root._blurTuneValue("panel", a))
        return a
    }

    // Blur-mode compensation (owner picks, 2026-10-21): over a dark window a Blur
    // panel reads darker than X-ray. appearance.blurTune picks one of the
    // presets in glass-presets.json "blurTunes"; "none" (default) changes nothing.
    // Only live in Blur mode (glassBlur = windows) under layer blur.
    property string blurTuneSetting: ""
    readonly property string blurTune: {
        var t = root._glassTable && root._glassTable.blurTunes
        var known = !!(t && root.blurTuneSetting !== "none" && t[root.blurTuneSetting])
        return (known && root.layerBlur && root.glassBlur === "windows") ? root.blurTuneSetting : "none"
    }
    function _blurTuneValue(key, fallback) {
        var t = root._glassTable && root._glassTable.blurTunes
        var v = t && t[root.blurTune] && t[root.blurTune][key]
        return v !== undefined ? v : fallback
    }
    // Panel base colour: mantle, lifted toward surface2 (white on light) by the
    // blurTune "tint" preset.
    readonly property color _panelBase: {
        var c = root._c("mantle", "#1e2030")
        if (root.blurTune !== "tint") return Qt.color(c)
        return root._blend(c, root.isLight ? "#ffffff" : root._c("surface2", "#5b6078"),
                           root._blurTuneValue("lift", 0))
    }

    // Compositor blur behind the shell's surfaces (item_116, adr_035): on for a
    // preset with "blur": true and no pack (a pack owns material). theme-switch
    // writes the matching mango blur_layer. glassBlur picks what the blur shows
    // over a window: "xray" (the wallpaper, mango blur_optimized=1, cheap) or
    // "windows" (what is really behind, blur_optimized=0); set from shell.qml.
    property string glassBlur: ""
    readonly property string effectiveGlassBlur: root.glassBlur === "windows" ? "windows" : "xray"
    readonly property bool layerBlur: {
        var t = root._glassTable && root._glassTable.presets
        var p = t && t[root.effectiveGlassPreset]
        return root.activePack === "" && !!(p && p.blur)
    }
    // mango (0.17) turns a layer's blur on when the layer commits but never turns
    // it off: after Glass -> Solid the shell's surfaces stay blurred until the
    // shell restarts. So the blur-safe rendering below sticks for the session
    // once blur has been on (otherwise Solid's shadows show as a hard halo).
    // ColorScheme latches _blurSeen after boot: before config and pack load,
    // layerBlur is briefly true for every start.
    property bool _blurSeen: false
    readonly property bool surfaceBlurred: root.layerBlur || root._blurSeen
    // scenefx-coverage (dotfiles packages/scenefx-coverage) weights layer blur by
    // the surface's alpha, so a faint pixel blurs only faintly: no ring on
    // anti-aliased curves, no band under soft shadows, no ghost while fading. The
    // blur-safe workarounds below are then not needed. The package installs a
    // marker file, but a running mango keeps the scenefx it started with (an
    // install shows the old lib as "(deleted)" in its maps until mango restarts;
    // 2026-10-15 the marker alone switched the shell to soft shadows over a stock
    // blur: a halo on every panel). So: marker AND the running mango maps a
    // current libscenefx. Checked once; a mango restart restarts the shell too.
    // appearance.coverageBlur "on"/"off" overrides it (set from shell.qml).
    property string coverageBlurMode: "auto"
    property bool _coverageMarker: false
    property Process _coverageProbe: Process {
        running: true
        // every running mango must map it (a headless test session runs its own)
        command: ["sh", "-c", "test -e /usr/share/scenefx/coverage-blur && ps=$(pidof mango) && for p in $ps; do grep -q 'libscenefx[^ ]*\\.so$' /proc/$p/maps || exit 1; done"]
        onExited: (code, status) => root._coverageMarker = (code === 0)
    }
    readonly property bool coverageBlur: root.coverageBlurMode === "on"
        || (root.coverageBlurMode !== "off" && root._coverageMarker)
    readonly property bool blurSafe: root.surfaceBlurred && !root.coverageBlur
    // mango blurs every shell pixel that is not fully transparent, so a soft
    // shadow outside a floating surface turns into a hard-edged blurred band.
    // Under layer blur, shadows that fall outside their surface are dropped
    // (a clean edge, adr_035). Shadows inside a panel stay.
    readonly property bool outerShadows: !root.blurSafe
    function outerShadowColor(tier) { return root.outerShadows ? tier.color : "transparent" }
    // The blur under a surface is all-or-nothing, so a glass shape fading in shows
    // its full blurred patch while the glass is still faint (a ghost that "flows
    // out" around popups). Under layer blur, floating glass shapes appear and
    // disappear at full opacity; their slide/scale motion stays, only the fade goes.
    readonly property bool glassFades: !root.blurSafe
    // The faintest anti-aliased pixel on a curve is blurred at full strength too:
    // over a dark window, X-ray shows it as a bright speck. Under layer blur the
    // OUTER edges of floating surfaces (frame, panels, popups, toasts, OSD,
    // tooltips) render crisp; edges inside a panel stay smooth (owner pick 2026-10-15).
    readonly property bool crispEdges: root.blurSafe

    // Light UIs use soft shadows: the dark-tuned alphas read as grime on pale glass.
    readonly property real shadowStrength: depthFlat ? 0.0 : (isLight ? 0.4 : 1.0)

    // ── Elevation (item_110 wave 4) ──
    // Five drop-shadow tiers for RectangularShadow: blur, y offset, spread and a
    // colour whose alpha already carries shadowStrength (flat = none, light =
    // softer). e1 knobs/chips/swatches · e2 buttons, bar pills, segmented pill ·
    // e3 cards, toasts, panels · e4 edit-mode floating panels · e5 hero (the
    // selected carousel card).
    function _elev(blur, y, alpha, spread) {
        return { blur: blur, y: y, spread: spread, alpha: alpha,
                 color: Qt.rgba(0, 0, 0, alpha * root.shadowStrength) }
    }
    readonly property QtObject elevation: QtObject {
        readonly property var e1: root._elev(7,  1.5, 0.50, 0)
        readonly property var e2: root._elev(12, 3,   0.45, 0)
        readonly property var e3: root._elev(16, 4,   0.45, 0)
        readonly property var e4: root._elev(20, 6,   0.50, 0)
        readonly property var e5: root._elev(32, 12,  0.55, 2)
    }

    // ── Opacity tiers (item_110 wave 4) ── for decoration only; never fade
    // text (use a text role: the roles carry the contrast floor).
    readonly property QtObject opacity: QtObject {
        readonly property real divider:  0.5    // hairline separators
        readonly property real ghost:    0.85   // drag previews
        readonly property real specular: 0.9    // decorative highlights
    }

    // Sheen helpers — the gradient-side twin of shadowStrength. A top-lit fill
    // (lighter top → darker bottom) reads as a raised, glossy surface; in
    // depthFlat mode that sheen must collapse so the fill reads as a flat slab,
    // just as shadowStrength zeroes the drop shadow. Pass the base fill + the
    // lighten/darken amount a surface already uses; depthFlat returns the bare
    // base, flattening the sheen while keeping the exact same colour. Called from
    // GradientStop bindings, so toggling flatMode re-evaluates them live.
    function sheenHi(base, amt) { return root.depthFlat ? base : Qt.lighter(base, amt) }
    function sheenLo(base, amt) { return root.depthFlat ? base : Qt.darker(base, amt) }

    // Sheen intensity scale — the single source for HOW MUCH a top-lit fill lifts
    // (hi) and settles (lo), so every sheened surface speaks one language instead
    // of each call site hardcoding its own multipliers. Three tiers by surface
    // role: bigger surfaces need less lift than tiny knobs to read the same. Feed
    // the tier into sheenHi/sheenLo, e.g. sheenHi(surfaceCard, sheen.surface.hi).
    readonly property QtObject sheen: QtObject {
        readonly property QtObject surface: QtObject {   // cards, resting buttons, housings
            readonly property real hi: 1.13
            readonly property real lo: 1.16
        }
        readonly property QtObject control: QtObject {   // toggles, sliders, segmented, swatches
            readonly property real hi: 1.18
            readonly property real lo: 1.13
        }
        readonly property QtObject knob: QtObject {       // tiny thumbs/knobs
            readonly property real hi: 1.22
            readonly property real lo: 1.15
        }
    }

    // ── Theme hot-reload ───────────────────────────────────────────────────────
    property var _data: ({})

    readonly property string _themePath:
        StandardPaths.writableLocation(StandardPaths.HomeLocation) + "/.config/archeotech/theme.json"

    property FileView _themeFile: FileView {
        path: root._themePath
        watchChanges: true
        preload: true
        printErrors: false
        onTextChanged: {
            var content = text()
            if (!content || !content.trim()) return
            try { root._applyTheme(JSON.parse(content)) } catch (_) {}
        }
    }

    // ── Palette crossfade (item_009) ─────────────────────────────────────────
    // A theme switch rewrites theme.json; instead of snapping, every base palette
    // colour eases from what is on screen to the new value. `_c` is the single
    // colour source, so it does the mixing: while `_mix` < 1 it returns
    // blend(_prevData, _data, _mix). The snapshot is taken from `_c` itself, so a
    // switch landing mid-fade starts from the blended colours (no jump). The accent
    // follows the accent ROLE, not its palette name, so picking a different accent
    // fades too. Pack colours and the first load snap; animation scale 0 and
    // reduced motion are honoured by the duration token (0 = snap).
    property var    _prevData: null
    property real   _mix: 1.0
    property NumberAnimation _fade: NumberAnimation {
        target: root; property: "_mix"; from: 0; to: 1
        duration: Motion.effects(root._tok("anim", "effectsSlow", 300), root.animScale)
        easing.type: Easing.OutCubic
    }

    function _applyTheme(next) {
        var first = !(root._data && root._data.colors)
        if (first || root.animScale <= 0 || !Palette.differs(root._data, next)) {
            root._fade.stop(); root._prevData = null; root._mix = 1
            root._data = next
            return
        }
        var snap = { colors: {}, accent: root._baseColor(root._accentName, "") }
        var keys = Object.keys((root._data && root._data.colors) || {})
        for (var i = 0; i < keys.length; i++)
            snap.colors[keys[i]] = root._baseColor(keys[i], "")
        root._fade.stop()
        root._prevData = snap
        root._mix = 0
        root._data = next
        root._fade.start()
    }

    // Base theme colour for a key (no pack overlay), mid-fade aware.
    function _baseColor(key, fallback) {
        var d = root._data
        var to = (d && d.colors && d.colors[key]) || fallback
        var pd = root._prevData
        if (!pd || root._mix >= 1) return to
        var from = (key === root._accentName) ? pd.accent : pd.colors[key]
        return from ? Palette.blend(from, to, root._mix) : to
    }

    // Colour lookup with pack overlay (adr_027 Layer A): the active pack's tokens
    // win, then base theme.json, then the hardcoded fallback.
    function _c(key, fallback) {
        var p = root._mergedPack
        if (p && p.colors && p.colors[key] !== undefined && p.colors[key] !== null)
            return p.colors[key]
        return root._baseColor(key, fallback)
    }

    // Slot a semantic role maps to: the active pack's roles win, then the theme's
    // roles, then `fallbackSlot`. Resolved through _c() (pack colours > theme >
    // hex), never through `colors`, so a role binding inside `colors` does not
    // read the object while it is still being built.
    // Slot name a role resolves to (pack, then theme, then fallback).
    function _roleSlot(name, fallbackSlot) {
        var p = root._mergedPack, d = root._data
        return (p && p.roles && p.roles[name]) || (d && d.roles && d.roles[name]) || fallbackSlot
    }

    function _role(name, fallbackSlot, fallbackHex) {
        var slot = root._roleSlot(name, fallbackSlot)
        if (slot === "accent") return root._c(root._accentName, "#c6a0f6")
        return root._c(slot, root._c(fallbackSlot, fallbackHex))
    }

    // Palette color name that drives `accent` (Sprint 25 accent picker). The
    // theme's top-level `accent` key holds a color name (e.g. "blue"); falls
    // back to "mauve" so themes without the key behave as before.
    readonly property string _accentName:
        (root._mergedPack && root._mergedPack.accent)
        || (root._data && root._data.accent) || "mauve"

    // A pack that ships its own palette (colors{}) owns the theme — the Catppuccin
    // family/flavor/accent pickers don't apply (Settings hides them; the pack's own
    // controls, e.g. a faction register, drive its colours instead).
    readonly property bool packOwnsPalette: !!(root._mergedPack && root._mergedPack.colors)

    function _rgba(key, fallback, alpha) {
        var c = Qt.color(root._c(key, fallback))
        return Qt.rgba(c.r, c.g, c.b, alpha)
    }

    // Linear blend between two theme colors (t=0 → a, t=1 → b), preserving
    // alpha. Used for accent-tinted "surface container" warmth (§18.2 warmth).
    function _blend(a, b, t) {
        var ca = Qt.color(a), cb = Qt.color(b)
        return Qt.rgba(ca.r + (cb.r - ca.r) * t,
                       ca.g + (cb.g - ca.g) * t,
                       ca.b + (cb.b - ca.b) * t,
                       ca.a + (cb.a - ca.a) * t)
    }

    // Called by IpcHandler when theme-switch.sh writes a new theme.json.
    // Resets the file path to force FileView to re-read (watchChanges alone is unreliable).
    function reload() {
        var p = root._themePath
        root._themeFile.path = ""
        root._themeFile.path = p
    }

    // ── Active theme pack (adr_027 Layer A: token overlay) ───────────────────────
    // A pack is a plugin-style dir under $XDG_DATA_HOME
    // (~/.local/share/archeotech/packs/<id>/) shipping a tokens.json that OVERLAYS
    // the base theme.json. `activePack` is a plain settable prop driven from
    // shell.qml (bound to Persistence.Config "appearance.activePack"), same wiring
    // as flatMode. Empty string = base look, no overlay. `inherits` chaining is not
    // resolved yet — single-level overlay for now (Wave 1).
    property string activePack: ""       // pack id (informational; set from shell.qml)
    // Absolute pack dir (trailing slash), resolved from PackRegistry in shell.qml
    // and pushed here — Commons can't import a Service. Empty = base look.
    property string activePackDir: ""
    property var _packData: ({})
    onActivePackDirChanged: root._packData = ({})   // reset; _packFile repopulates from the new dir

    property FileView _packFile: FileView {
        path: root.activePackDir ? (root.activePackDir + "tokens.json") : ""
        watchChanges: true
        preload: true
        printErrors: false
        onTextChanged: {
            var content = text()
            if (!content || !content.trim()) { root._packData = ({}); return }
            try { root._packData = JSON.parse(content) } catch (_) { root._packData = ({}) }
        }
    }

    // Pack-scoped settings (adr_027 Layer D): a flat map { "<dotted token path>":
    // value } persisted under Config `packs.<id>` and pushed here from shell.qml
    // (Commons can't import a Service). Each entry OVERRIDES that path in the
    // pack's token data, so a settings slider/toggle drives the real look through
    // the same getters below — no separate wiring, no fake toggles.
    property var packSettings: ({})

    // Active pack tokens with pack-settings overrides applied. Everything
    // pack-aware (_c, _accentName, _tok, fx, packWindow) reads THIS, not the raw
    // _packData, so overrides reach colours, tokens, fx and window decor alike.
    // Active pack tokens = pack base → active REGISTER overlay → pack-settings.
    // Registers (adr_027) re-livery the pack per faction (Legion / Ordos / Forge):
    // each deep-merges its colours + panels.steel over the base.
    readonly property var _mergedPack: {
        var m = root._packData ? JSON.parse(JSON.stringify(root._packData)) : ({})
        var reg = (root.packSettings && root.packSettings.register)
                  ? root.packSettings.register
                  : (m.defaultRegister || "")
        if (reg && m.registers && m.registers[reg]) root._deepMerge(m, m.registers[reg])
        if (root.packSettings) for (var k in root.packSettings) root._setPath(m, k, root.packSettings[k])
        return m
    }

    // Registers the active pack ships, and which one is live (for the pack's
    // palette selector — replaces the inert base colour selectors under a pack).
    readonly property var registers: (root._packData && root._packData.registers) ? root._packData.registers : ({})
    readonly property string activeRegister:
        (root.packSettings && root.packSettings.register) ? root.packSettings.register
        : ((root._packData && root._packData.defaultRegister) || "")

    function _deepMerge(target, src) {
        for (var k in src) {
            if (src[k] && typeof src[k] === "object" && !Array.isArray(src[k])) {
                if (typeof target[k] !== "object" || target[k] === null) target[k] = ({})
                root._deepMerge(target[k], src[k])
            } else target[k] = src[k]
        }
        return target
    }
    function _setPath(obj, path, val) {
        var parts = String(path).split(".")
        var o = obj
        for (var i = 0; i < parts.length - 1; i++) {
            if (typeof o[parts[i]] !== "object" || o[parts[i]] === null) o[parts[i]] = {}
            o = o[parts[i]]
        }
        o[parts[parts.length - 1]] = val
    }

    // Non-colour token lookup with pack overlay: pack[group][key] wins, else the
    // base literal supplied by the caller. Used by radius/spacing/font/bar below.
    function _tok(group, key, fallback) {
        var p = root._mergedPack
        if (p && p[group] && p[group][key] !== undefined && p[group][key] !== null)
            return p[group][key]
        return fallback
    }

    // Frame corner radius override for the active pack (adr_027 Wave 2: shape).
    // The bar/strip corner connections are always-visible chrome, so a pack's
    // shape wins over the user's Settings→Shell corner radius; -1 = pack unset,
    // ShellConfig.cornerRadius() then falls back to the user config value.
    // Reads _packData so callers binding through cornerRadius() re-evaluate on
    // pack change (FrameBackground rebuilds imperatively — see its Connections).
    function packFrameRadius() {
        return root._tok("frame", "cornerRadius", -1)
    }

    // Corner style for the frame + popups: "chamfer" cuts the corner at 45° instead
    // of an arc. Consumed by FrameBackground (shape geometry) and popup cards so the
    // whole shell shares one corner language. Reads _mergedPack.frame.corners.
    readonly property bool frameChamfer: !!(root._mergedPack && root._mergedPack.frame
                                            && root._mergedPack.frame.corners === "chamfer")

    // Decorator/FX block from the active pack (adr_027 Wave 2). Consumed by the
    // FrameFx overlay: { glow{}, brackets{}, texture{} }, each optional. Empty
    // object when no pack (or no fx) — the base look stays untouched. Re-evaluates
    // on pack change (reads _packData) so the overlay reacts live.
    readonly property var fx: (root._mergedPack && root._mergedPack.fx) ? root._mergedPack.fx : ({})

    // Window-decoration block from the active pack (adr_027 — theme touches real
    // windows): { cornerRadius, borderWidth }. Applied to the compositor from
    // shell.qml (Commons can't import a Service). Empty ⇒ base window decoration.
    readonly property var packWindow: (root._mergedPack && root._mergedPack.window) ? root._mergedPack.window : ({})

    // Pack chrome surface (metal plating): a pack may ship a 9-slice plate asset
    // that the shared MetalSurface primitive renders behind cards/panels/pills so
    // the material propagates shell-wide. "" (no pack asset) → components use their
    // plain themed fill. Absolute file:// URL; `panels.surface` is pack-relative.
    readonly property string panelPlate:
        (root.activePackDir && root._mergedPack && root._mergedPack.panels && root._mergedPack.panels.surface)
            ? ("file://" + root.activePackDir + root._mergedPack.panels.surface) : ""

    // Flat welded-steel family (Grimdark). The frame (FrameFx) defines the
    // look; this single-sources its tones so the popups/cards/buttons match the
    // bezel instead of re-hardcoding. Pack `panels.steel` overrides; defaults
    // mirror the frame. Only consumed under a chamfer/matte pack — base look
    // never reads these. hi=top-lit, md=body, lo=lower, edge=recess/cut shadow,
    // lip=lit machined lip.
    function _steelTok(key, fb) {
        var p = root._mergedPack
        if (p && p.panels && p.panels.steel && p.panels.steel[key] !== undefined && p.panels.steel[key] !== null)
            return p.panels.steel[key]
        return fb
    }
    readonly property QtObject steel: QtObject {
        readonly property color hi:   root._steelTok("hi",   "#333f4d")
        readonly property color md:   root._steelTok("md",   "#28313d")
        readonly property color lo:   root._steelTok("lo",   "#1c232d")
        readonly property color edge: root._steelTok("edge", "#05080d")
        readonly property color lip:  root._steelTok("lip",  "#9fb0c2")
        // Frame-corner plate (FrameFx; item_110 wave 4 moved them here).
        readonly property color mid:    root._steelTok("mid",    "#2b3542")
        readonly property color faceHi: root._steelTok("faceHi", "#3a4757")   // facet hotspot, outer corner
        readonly property color faceMd: root._steelTok("faceMd", "#2c3644")
        readonly property color faceLo: root._steelTok("faceLo", "#1a212b")   // toward the content
        readonly property color lit:    root._steelTok("lit",    "#cdd9e8")   // lit outer bevel
    }

    // ── Surface recipes (item_112) ───────────────────────────────────────────────
    // A recipe says HOW a surface role is drawn, so primitives read values instead
    // of asking "is this the steel pack". A pack overrides a role with
    // `surfaces.<role>` in its tokens.json; unset keys fall back to the glass
    // default (docs/THEME_PACK.md lists the roles and keys).
    // Colours are role names ("steel.hi", "copperLit", any colors key) or literal
    // colours, with optional modifiers: "accent+1.25" = Qt.lighter(accent, 1.25),
    // "steel.lo-1.5" = Qt.darker, "peach/0.32" = that colour at alpha 0.32.
    function _surfaceColor(c) {
        if (typeof c !== "string") return c
        var m = /^(.*?)([+\-\/])([0-9.]+)$/.exec(c)
        if (m && m[1] !== "") {
            var b = root._surfaceColor(m[1]), f = parseFloat(m[3])
            if (m[2] === "+") return Qt.lighter(b, f)
            if (m[2] === "-") return Qt.darker(b, f)
            var q = Qt.color(b)
            return Qt.rgba(q.r, q.g, q.b, f)
        }
        var d = c.indexOf(".")
        if (d > 0) {
            var grp = root[c.substring(0, d)]
            return grp ? grp[c.substring(d + 1)] : c
        }
        return (root.colors && root.colors[c] !== undefined) ? root.colors[c] : c
    }
    function _surfaceTok(role, key, fallback) {
        var p = root._mergedPack
        if (p && p.surfaces && p.surfaces[role] && p.surfaces[role][key] !== undefined)
            return p.surfaces[role][key]
        return fallback
    }
    readonly property var _glassStops: [[0.0, "glassSheenTop"], [1.0, "glassSheenBot"], [1.0, "glassSheenBot"]]
    // popup: bar hover/click popups (PopupSurface).
    readonly property QtObject popupSurface: QtObject {
        readonly property string sheen:       root._surfaceTok("popup", "sheen", "screen")
        readonly property var    stops:       root._surfaceTok("popup", "stops", root._glassStops)
        readonly property real   strokeWidth: root._surfaceTok("popup", "strokeWidth", 0)
        readonly property string strokeColor: root._surfaceTok("popup", "strokeColor", "transparent")
        readonly property bool   collar:      root._surfaceTok("popup", "collar", false)
        readonly property real   padTop:      root._surfaceTok("popup", "padTop", 0)
    }
    // panel: the bar panel card and the strip popup card (same keys as popup).
    readonly property QtObject panelSurface: QtObject {
        readonly property string sheen:       root._surfaceTok("panel", "sheen", "screen")
        readonly property var    stops:       root._surfaceTok("panel", "stops", root._glassStops)
        readonly property real   strokeWidth: root._surfaceTok("panel", "strokeWidth", 0)
        readonly property string strokeColor: root._surfaceTok("panel", "strokeColor", "transparent")
    }
    // selector: SegmentedControl track (recessed slot) and its sliding key.
    // radius -1 = the base token; keyStops [] = the accent sheen; keyShadow
    // "soft" (e2 drop shadow) | "seat" (hard offset seat in seatColor).
    readonly property QtObject selectorSurface: QtObject {
        readonly property real   trackRadius:      root._surfaceTok("selector", "trackRadius", -1)
        readonly property string trackColor:       root._surfaceTok("selector", "trackColor", "recessedTrack")
        readonly property real   trackBorderWidth: root._surfaceTok("selector", "trackBorderWidth", 0)
        readonly property string trackBorderColor: root._surfaceTok("selector", "trackBorderColor", "transparent")
        readonly property bool   innerShadow:      root._surfaceTok("selector", "innerShadow", false)
        readonly property real   keyRadius:        root._surfaceTok("selector", "keyRadius", -1)
        readonly property real   keyBorderWidth:   root._surfaceTok("selector", "keyBorderWidth", 0)
        readonly property string keyBorderColor:   root._surfaceTok("selector", "keyBorderColor", "transparent")
        readonly property var    keyStops:         root._surfaceTok("selector", "keyStops", [])
        readonly property string keyShadow:        root._surfaceTok("selector", "keyShadow", "soft")
        readonly property string seatColor:        root._surfaceTok("selector", "seatColor", "crust")
        readonly property string keyText:          root._surfaceTok("selector", "keyText", "base")
    }
    // choice: a pickable card (theme family cards). stops [] = the card sheen.
    readonly property QtObject choiceSurface: QtObject {
        readonly property real   radius:         root._surfaceTok("choice", "radius", -1)
        readonly property bool   softShadow:     root._surfaceTok("choice", "softShadow", true)
        readonly property real   borderOn:       root._surfaceTok("choice", "borderOn", 3)
        readonly property real   borderOff:      root._surfaceTok("choice", "borderOff", 1)
        readonly property string borderOnColor:  root._surfaceTok("choice", "borderOnColor", "accent")
        readonly property string borderOffColor: root._surfaceTok("choice", "borderOffColor", "glassBorder")
        readonly property var    stops:          root._surfaceTok("choice", "stops", [])
    }
    // key: the raised key behind an active/hovered strip icon (BarPill).
    readonly property QtObject keySurface: QtObject {
        readonly property bool stripShadow: root._surfaceTok("key", "stripShadow", true)
    }
    // button: GlassButton label on an active button ("base" reads on the accent fill).
    readonly property QtObject buttonSurface: QtObject {
        readonly property string activeText: root._surfaceTok("button", "activeText", "base")
        // Passed to a GlassButton style delegate as api.colors.chamfer.
        readonly property bool   chamfer:    root._surfaceTok("button", "chamfer", false)
    }
    // segment: inner padding of bar clusters housed in a BarSegment (only used
    // when the pack ships a BarSegment style). Keys: clock, title, workspaces,
    // mediaLead, mediaTail, bank (right status bank, per side).
    function segmentPad(key, fallback) {
        var pad = root._surfaceTok("segment", "pad", null)
        return (pad && pad[key] !== undefined) ? pad[key] : fallback
    }

    // Pack material (adr_027 / item_083): a pack may drop the base frosted-glass
    // look for a flat/matte "slab" (dataslate). Drives flatMode from shell.qml so
    // all the existing glass/flat branches follow — no per-component work.
    readonly property bool packMaterialFlat:
        !!(root._mergedPack && (root._mergedPack.material === "flat" || root._mergedPack.material === "matte"))
    // "matte" = opaque like flat (flatMode gates opacity), but KEEPS depth
    // (shadows + gradients) via depthFlat staying false. Dimensional plating.
    readonly property bool packMaterialMatte:
        !!(root._mergedPack && root._mergedPack.material === "matte")

    // ── Component style delegates (adr_027 Layer C) ──────────────────────────────
    // Current shell version, checked against a pack's minShellVersion before its
    // style delegates are honoured (the delegate prop contract is versioned).
    readonly property string shellVersion: "0.5.0"
    // Component ids the active pack ships a style delegate for, pushed from
    // shell.qml (PackRegistry, minShellVersion-gated — Commons can't import a
    // Service). A StyleDelegate loads `<packDir>/styles/<id>.qml` for these.
    property var activePackStyles: []
    // Resolve a component's pack style delegate URL, or "" to use the base visual.
    function styleUrl(componentId) {
        if (!root.activePackDir || root.activePackStyles.indexOf(componentId) === -1) return ""
        return "file://" + root.activePackDir + "styles/" + componentId + ".qml"
    }
    // True when the active pack ships a style delegate for this component. Hosts
    // with no base visual (BarSegment, ConsoleChrome, BarDivider rivets) and the
    // layouts that make room for them read this instead of naming a pack.
    function hasStyle(componentId) {
        return !!root.activePackDir && root.activePackStyles.indexOf(componentId) !== -1
    }

    // Resolve an fx colour string: a palette name ("accent","mauve",…) maps to
    // the live theme colour; anything else is passed through as a literal colour.
    function fxColor(name, fallback) {
        if (!name) return fallback
        if (name === "accent") return root.colors.accent
        if (root.colors.hasOwnProperty(name)) return root.colors[name]
        return name
    }

    // ── Palette (Macchiato defaults; all bindings re-evaluate on _data change) ─
    readonly property QtObject colors: QtObject {
        // Base surfaces
        readonly property color base:     root._c("base",     "#24273a")
        readonly property color mantle:   root._c("mantle",   "#1e2030")
        readonly property color crust:    root._c("crust",    "#181926")
        readonly property color surface0: root._c("surface0", "#363a4f")
        readonly property color surface1: root._c("surface1", "#494d64")
        readonly property color surface2: root._c("surface2", "#5b6078")

        // Text
        readonly property color text:     root._c("text",     "#cad3f5")
        readonly property color subtext1: root._c("subtext1", "#b8c0e0")
        readonly property color subtext0: root._c("subtext0", "#a5adcb")
        readonly property color overlay2: root._c("overlay2", "#939ab7")
        readonly property color overlay1: root._c("overlay1", "#8087a2")
        readonly property color overlay0: root._c("overlay0", "#6e738d")

        // Accents
        readonly property color mauve:    root._c("mauve",    "#c6a0f6")
        readonly property color blue:     root._c("blue",     "#8aadf4")
        readonly property color sapphire: root._c("sapphire", "#7dc4e4")
        readonly property color sky:      root._c("sky",      "#91d7e3")
        readonly property color teal:     root._c("teal",     "#8bd5ca")
        readonly property color green:    root._c("green",    "#a6da95")
        readonly property color yellow:   root._c("yellow",   "#eed49f")
        readonly property color peach:    root._c("peach",    "#f5a97f")
        // Lit copper — peach lightened (saturation kept) to the frame trim's PEACHY
        // read (its bright highlight lifts the same base). Panels use this for their
        // flat copper so they match the frame instead of showing the raw orange base.
        readonly property color copperLit: Qt.lighter(peach, 1.2)
        readonly property color maroon:   root._c("maroon",   "#ee99a0")
        readonly property color red:      root._c("red",      "#ed8796")
        readonly property color pink:     root._c("pink",     "#f5bde6")
        readonly property color flamingo: root._c("flamingo", "#f0c6c6")
        readonly property color rosewater:root._c("rosewater","#f4dbd6")
        readonly property color lavender: root._c("lavender", "#b7bdf8")

        // Semantic aliases. The accent is the palette color named by the
        // theme's top-level `accent` key (Sprint 25 accent picker) — defaults
        // to mauve when unset (e.g. dark Catppuccin / non-accent families).
        readonly property color accent:  root._c(root._accentName, "#c6a0f6")
        readonly property color error:   red
        readonly property color warning: yellow
        readonly property color success: green
        readonly property color info:    blue

        // Semantic roles (item_110). Components pick a ROLE, never a palette step:
        // each theme's theme.json `roles` names the official slot that passes the
        // role's contrast floor there (body 4.5:1, muted 3:1 on base/mantle/cards;
        // scripts/contrast-check.py --strict). The fallbacks are the Catppuccin
        // dark map. Owner rule: official colours only, never mixed to pass.
        readonly property color textPrimary:   root._role("textPrimary",   "text",     "#cad3f5")
        readonly property color textSecondary: root._role("textSecondary", "subtext0", "#a5adcb")
        readonly property color textMuted:     root._role("textMuted",     "overlay1", "#8087a2")
        readonly property color textDisabled:  root._role("textDisabled",  "overlay0", "#6e738d")
        readonly property color textOnAccent:  root._role("textOnAccent",  "base",     "#24273a")
        readonly property color borderSubtle:  root._role("borderSubtle",  "surface1", "#494d64")
        readonly property color borderStrong:  root._role("borderStrong",  "surface2", "#5b6078")
        readonly property color focus:         root._role("focus",         "accent",   "#c6a0f6")
        // Time readouts (bar clock, dashboard hero clock): accent unless a pack
        // names another slot (Cyberdeck Netrunner: yellow).
        readonly property color clock:         root._role("clock",         "accent",   "#c6a0f6")
        readonly property color barClock:      root._role("barClock",      "text",     "#cad3f5")
        // Settings section captions: the theme's textMuted slot unless a pack
        // names one (themes map textMuted to overlay0/1/2 or subtext0).
        readonly property color sectionLabel:  root._role("sectionLabel",  root._roleSlot("textMuted", "overlay1"), "#8087a2")

        // Recessed track — the sunk groove behind sliders and dashboard stat
        // bars (a fixed black overlay for the 3d "sunk" read, not a palette
        // color). Pack-overridable via colors.recessedTrack. Replaces an inline
        // Qt.rgba(0,0,0,0.22) that was copied into 3 components.
        // Light: a black overlay reads as dirt on pale glass; the groove is the
        // palette's own element step (surface0) instead.
        readonly property color recessedTrack: root._c("recessedTrack", root.isLight ? root._rgba("surface0", "#ccd0da", 0.90) : Qt.rgba(0, 0, 0, 0.22))

        // Transparent variants
        readonly property color baseAlpha:     root._rgba("base",     "#24273a", 0.85)
        readonly property color mantleAlpha:   root._rgba("mantle",   "#1e2030", 0.90)
        readonly property color surface0Alpha: root._rgba("surface0", "#363a4f", 0.60)
        readonly property color accentAlpha:   root._rgba(root._accentName, "#c6a0f6", 0.15)
        readonly property color accentBorder:  root._rgba(root._accentName, "#c6a0f6", 0.40)

        // Glass panel backgrounds
        // Opacity is the user's glass preset (item_139, glassAlpha) or a PACK
        // MATERIAL decision: a pack `material:"flat"|"matte"` (→ packMaterialFlat)
        // makes the fills fully OPAQUE (a solid slab, no wallpaper bleed). The flat
        // toggle never touches opacity; it just drops the sheen/shadows.
        // Light: mantle is each designer's side-pane / float colour (Latte mantle,
        // Tokyo bg_dark, Alucard Floating, Gruvbox bg1), as a light glass.
        readonly property color glassBg:      Qt.rgba(root._panelBase.r, root._panelBase.g, root._panelBase.b, root.glassAlpha("panel"))
        readonly property color glassBgLight: Qt.rgba(root._panelBase.r, root._panelBase.g, root._panelBase.b, root.glassAlpha("panelAlt"))
        readonly property color glassBorder:  root.isLight ? root._rgba("surface1", "#bcc0cc", 0.85) : root._rgba("surface0", "#363a4f", 0.90)

        // Liquid-glass sheen — endpoints for a subtle top-lit vertical gradient
        // (see FrameBackground). SAME alpha as glassBgLight (no transparency
        // change); only lightness varies: lifted toward surface1 at the top,
        // sunk toward crust at the bottom.
        readonly property color glassSheenTop: {
            // Truly flat: both stops collapse to the panel fill → no sheen gradient.
            // Matte keeps the top-lit gradient but OPAQUE (alpha 1) — grimdark plate.
            if (root.depthFlat) return glassBg
            // Lit from above: on light palettes surface2 is DARKER than mantle, so
            // the light recipe lifts toward base (the lightest official background).
            var c = root.isLight
                ? root._blend(root._panelBase, root._c("base", "#24273a"), 0.60)
                : root._blend(root._panelBase, root._c("surface2", "#5b6078"), 0.38)
            return Qt.rgba(c.r, c.g, c.b, root.glassAlpha("panelAlt"))
        }
        readonly property color glassSheenBot: {
            if (root.depthFlat) return glassBg
            // crust is barely darker than mantle, so sink toward black instead —
            // except on light palettes, where black reads as dirt: settle into crust.
            var c = root.isLight
                ? root._blend(root._panelBase, root._c("crust", "#181926"), 0.55)
                : root._blend(root._panelBase, "#000000", 0.22)
            return Qt.rgba(c.r, c.g, c.b, root.glassAlpha("panelAlt"))
        }

        // ── Warmth (§18.2) — accent-tinted surfaces, not flat grey. ──
        // Resting container = surface0 pulled toward the accent, and more opaque
        // than surface0Alpha (0.60) so cards read as solid raised surfaces over
        // the glass rather than another sheet of the same grey. The M3 8%/0.60
        // values were invisible on our dark glass — dialled up during the
        // launcher taste-test (2026-07-17).
        readonly property color surfaceWarm: {
            // Light: resting containers are paper (base) with a faint accent warmth.
            var c = root.isLight
                ? root._blend(root._c("base", "#24273a"), root._c(root._accentName, "#c6a0f6"), 0.06)
                : root._blend(root._c("surface0", "#363a4f"), root._c(root._accentName, "#c6a0f6"), 0.15)
            return Qt.rgba(c.r, c.g, c.b, root.isLight ? 0.88 : 0.85)
        }
        // State-layer tints (accent-hued). Punchier than the M3 0.08/0.12
        // canon — that wash didn't register on the dark palette.
        // Light: the M3-canon washes read fine on pale surfaces.
        readonly property color stateHover:   root._rgba(root._accentName, "#c6a0f6", root.isLight ? 0.12 : 0.20)
        readonly property color statePressed: root._rgba(root._accentName, "#c6a0f6", root.isLight ? 0.18 : 0.30)

        // Elevated card surface (dashboard): a LIGHTER translucent glass than the
        // panel (surface0 > mantle) so it lifts off with the shadow, but stays
        // glassy — not opaque/plasticky. Only a whisper of accent warmth (0.06);
        // surfaceWarm's 0.15 was too much for a wall of cards.
        readonly property color surfaceCard: {
            // Opaque ONLY when a pack material demands it (flat/matte slab): un-tinted
            // surface0, no bleed. The base look — glass OR the user's flat toggle —
            // keeps the translucent card below; flat just drops sheen/shadow (depth).
            // NB: _c() returns a hex STRING; go through _rgba (which Qt.color-wraps
            // it) — Qt.rgba(str.r,…) would be Qt.rgba(undefined,…) = solid black.
            if (root.packMaterialFlat)
                return root._rgba("surface0", "#363a4f", 1.0)   // opaque slab, no bleed
            // Light: "paper" cards — the designer's main background (base), LIGHTER
            // than the side-pane panel, mostly opaque so the wallpaper does not muddy
            // them (owner, 2026-09-29). Dark keeps the translucent surface0 glass.
            if (root.isLight)
                return root._rgba("base", "#eff1f5", root.glassAlpha("card"))
            var c = root._blend(root._c("surface0", "#363a4f"),
                                root._c(root._accentName, "#c6a0f6"), 0.06)
            return Qt.rgba(c.r, c.g, c.b, root.glassAlpha("card"))
        }
    }

    // ── Typography ─────────────────────────────────────────────────────────────
    // Font hook (adr_027 / item_083): a pack MAY ship its own display face for
    // headers (gothic/blackletter for a grimdark pack) while body text stays the mono
    // base for legibility. `font.displayFile` (pack-relative .ttf/.otf) is loaded
    // here via FontLoader; `font.displayFamily` names an already-installed family.
    // `font.display` resolves loaded-file → declared-family → body family.
    property FontLoader _displayFont: FontLoader {
        source: (root.activePackDir && root._mergedPack.font && root._mergedPack.font.displayFile)
                ? ("file://" + root.activePackDir + root._mergedPack.font.displayFile) : ""
    }

    // Same hook for the data face: `font.monoFile` (pack-relative) loads a pack
    // mono for readouts; `font.mono` resolves loaded-file → declared family.
    property FontLoader _monoFont: FontLoader {
        source: (root.activePackDir && root._mergedPack.font && root._mergedPack.font.monoFile)
                ? ("file://" + root.activePackDir + root._mergedPack.font.monoFile) : ""
    }

    readonly property QtObject font: QtObject {
        // UI face (labels, titles, body): proportional. Mono is reserved for data
        // (clock, readouts, branch names, values) via `mono`. Corvus Dataslate
        // identity (item_115, adr_032); a pack may set either in tokens.json font.
        readonly property string family: root._tok("font", "family", "Noto Sans")
        readonly property string mono:
            (root._monoFont.status === FontLoader.Ready && root._monoFont.name)
                ? root._monoFont.name
                : root._tok("font", "mono", "FiraCode Nerd Font")
        // Display/header face — falls back to the body family when the pack ships none.
        readonly property string display:
            (root._displayFont.status === FontLoader.Ready && root._displayFont.name)
                ? root._displayFont.name
                : root._tok("font", "displayFamily", family)
        // Display text in capitals (pack token font.displayCaps): headers and
        // hero headings set `font.capitalization: Appearance.font.displayCase`.
        readonly property int displayCase: root._tok("font", "displayCaps", false) ? Font.AllUppercase : Font.MixedCase
        // Face for time readouts: the mono data face unless a pack sets
        // font.clockFace "display".
        readonly property string clock: root._tok("font", "clockFace", "mono") === "display" ? display : mono
        // ── Type scale (item_110 wave 2) ──
        // ONE size scale for text and icon glyphs; every font.pixelSize in the
        // shell picks a step (CI: scripts/token-lint.py rejects raw numbers). A
        // pack may override any step (tokens.json font.<key>); the user's Text
        // size setting (root.fontScale) multiplies them all.
        readonly property int size2xs:  root._fsz("size2xs",  10)   // captions, section labels, times
        readonly property int sizeSm:   root._fsz("sizeSm",   11)
        readonly property int sizeBase: root._fsz("sizeBase", 12)
        readonly property int sizeMd:   root._fsz("sizeMd",   13)
        readonly property int sizeLg:   root._fsz("sizeLg",   14)
        readonly property int sizeXl:   root._fsz("sizeXl",   16)
        readonly property int size2xl:  root._fsz("size2xl",  18)
        readonly property int size3xl:  root._fsz("size3xl",  20)
        readonly property int size4xl:  root._fsz("size4xl",  22)
        readonly property int size5xl:  root._fsz("size5xl",  24)
        readonly property int size6xl:  root._fsz("size6xl",  32)
        readonly property int size7xl:  root._fsz("size7xl",  40)
        readonly property int sizeIcon: root._fsz("sizeIcon", 16)
        // Semantic text tiers on the scale: pane/section titles, hero headings
        // (dashboard greeting, About, now playing), the big clock.
        readonly property int sizeTitle:    size2xl
        readonly property int sizeHeadline: size4xl
        readonly property int sizeDisplay:  size7xl

        // Weights and tracking. Section labels (SectionLabel, "AVAILABLE") are
        // spaced caps (label); wide = HoverCard caps; display = a pack's display
        // face in SectionLabel, which needs less spacing than the mono caps.
        readonly property int  weightRegular:  Font.Normal
        readonly property int  weightMedium:   Font.Medium
        readonly property int  weightSemibold: Font.DemiBold
        readonly property int  weightBold:     Font.Bold
        readonly property int  weightLight:    Font.Light
        readonly property real trackingNone:   0
        readonly property real trackingLabel:  1.5
        readonly property real trackingWide:   1.2
        readonly property real trackingDisplay: root._tok("font", "trackingDisplay", 1.0)
    }

    // Text size multiplier (item_110 wave 2), set from shell.qml (Persistence.Config
    // "appearance.fontScale"), same wiring as flatMode.
    property real fontScale: 1.0
    function _fsz(key, px) { return Math.round(root._tok("font", key, px) * root.fontScale) }

    // ── Geometry ───────────────────────────────────────────────────────────────
    readonly property QtObject radius: QtObject {
        // xs: thin tracks/bars (sliders, status bars). Circles and pill bars use
        // width / 2 or height / 2 at the call site, not a token (item_110 wave 3).
        readonly property int xs:   root._tok("radius", "xs",   4)
        readonly property int sm:   root._tok("radius", "sm",   6)
        readonly property int base: root._tok("radius", "base", 8)
        readonly property int md:   root._tok("radius", "md",   10)
        readonly property int lg:   root._tok("radius", "lg",   14)
        readonly property int xl:   root._tok("radius", "xl",   18)
        readonly property int pill: root._tok("radius", "pill", 999)
    }

    // ── Spacing: 4pt grid (item_110 wave 3) ──
    // s<N> = N x 4 px. Every spacing / margin / padding literal >= 4 in the shell
    // is one of these steps; 0-3 px hairlines and nudges stay literal. The legacy
    // names are aliases; sm and md were 6 and 10 (off-grid) before wave 3.
    readonly property QtObject spacing: QtObject {
        readonly property int s1:  root._tok("spacing", "s1",  4)
        readonly property int s2:  root._tok("spacing", "s2",  8)
        readonly property int s3:  root._tok("spacing", "s3",  12)
        readonly property int s4:  root._tok("spacing", "s4",  16)
        readonly property int s5:  root._tok("spacing", "s5",  20)
        readonly property int s6:  root._tok("spacing", "s6",  24)
        readonly property int s7:  root._tok("spacing", "s7",  28)
        readonly property int s8:  root._tok("spacing", "s8",  32)
        // (no s9 / 36 px: nothing uses it yet; add it when something does)
        readonly property int s10: root._tok("spacing", "s10", 40)
        readonly property int s11: root._tok("spacing", "s11", 44)
        readonly property int s12: root._tok("spacing", "s12", 48)
        readonly property int xs:   root._tok("spacing", "xs",   s1)
        readonly property int sm:   root._tok("spacing", "sm",   s2)
        readonly property int base: root._tok("spacing", "base", s2)
        readonly property int md:   root._tok("spacing", "md",   s3)
        readonly property int lg:   root._tok("spacing", "lg",   s3)
        readonly property int xl:   root._tok("spacing", "xl",   s4)
    }

    // ── Bar geometry ───────────────────────────────────────────────────────────
    readonly property QtObject bar: QtObject {
        readonly property int height:       root._tok("bar", "height",       30)
        readonly property int marginTop:    root._tok("bar", "marginTop",     0)
        readonly property int marginSide:   root._tok("bar", "marginSide",    0)
        readonly property int innerPadding: root._tok("bar", "innerPadding",  4)
        // Console structure (adr_027 / item_083): a pack can segment the bar with
        // vertical seam dividers flanking the centre gauge, so it reads as bolted
        // instrument-panel sections. Off for the base look.
        readonly property bool dividers: root._tok("bar", "dividers", false)
        // With dividers on, draw the full-height seam grooves between the
        // zones (Grimdark). A pack whose segments stand on their own (Cyberdeck)
        // sets bar.grooves false.
        readonly property bool grooves: root._tok("bar", "grooves", true)
        // Bar clock readout: time size (0 = font.sizeMd), date face
        // ("display" | "mono") and capitals for the date.
        readonly property int clockSize: root._tok("bar", "clockSize", 0)
        readonly property string dateFace: root._tok("bar", "dateFace", "display")
        readonly property bool dateCaps: root._tok("bar", "dateCaps", false)
    }

    // ── Launcher + list text (pack tokens `launcher`, `list`) ─────────────────
    // Caption prefix and face for the launcher's RECENTS label, and the footer
    // key-hint style: "keycap" (boxed keys, base) or "bracket" ("[ESC] CLOSE"
    // in one caption-coloured mono run, Cyberdeck Netrunner).
    readonly property QtObject launcher: QtObject {
        readonly property string captionPrefix: root._tok("launcher", "captionPrefix", "")
        readonly property string captionFace:   root._tok("launcher", "captionFace", "display") === "mono" ? root.font.mono : root.font.display
        readonly property bool   bracketHints:  root._tok("launcher", "hints", "keycap") === "bracket"
    }
    // Status bullets in dashboard lists: "dot" (base) or "slant" (a sheared
    // parallelogram, Cyberdeck Netrunner).
    readonly property QtObject list: QtObject {
        readonly property bool slantBullets: root._tok("list", "bullet", "dot") === "slant"
    }

    // ── Side strips (pack token `strip`) ──────────────────────────────────────
    // Icon slot along the strip (== hit area), padding at each strip end, and the
    // clearance around the icon cell (floored at radius.md / 2 by Strip). A pack
    // whose StripButton housing fills most of the slot widens these. panelCutInset:
    // extra top space a strip panel's content leaves under a pack PanelChrome's
    // corner cut (0 = no cut).
    readonly property QtObject strip: QtObject {
        readonly property int iconStride:    root._tok("strip", "iconStride", 48)
        readonly property int padLong:       root._tok("strip", "padLong", 10)
        readonly property int iconMargin:    root._tok("strip", "iconMargin", 9)
        readonly property int panelCutInset: root._tok("strip", "panelCutInset", 0)
    }

    // ── Animation ─────────────────────────────────────────────────────────────
    // Durations. Kept `fast`/`base`/`panel` as-is (used across ~125 call sites);
    // dropped the never-referenced `slow`/`spring`. New semantic names follow the
    // §18.2 converged ranges: effects (opacity/colour) short, spatial (move/size)
    // longer, and the enter/exit split ("enter gently, leave briskly").
    // Durations route through _tok so a pack's `anim` group can retune the whole
    // shell's motion (adr_027 Wave 2) — components already read these tokens.
    // Motion settings (item_114), driven from shell.qml like fontScale. animScale
    // multiplies every duration below (0 = off); reducedMotion makes spatial
    // durations instant and stops decorative loops (see MotionLogic.js).
    property real animScale: 1.0
    property bool reducedMotion: false
    function _fx(key, ms)  { return Motion.effects(root._tok("anim", key, ms), root.animScale) }
    function _sp(key, ms)  { return Motion.spatial(root._tok("anim", key, ms), root.animScale, root.reducedMotion) }

    readonly property QtObject anim: QtObject {
        readonly property int fast:   root._fx("fast",   100)
        readonly property int base:   root._fx("base",   200)
        // Strip popup → panel transitions (perp + axis growth).
        readonly property int panel:  root._sp("panel",  240)

        // Effects — opacity / colour crossfades.
        readonly property int effectsFast: root._fx("effectsFast", 150)
        readonly property int effectsMed:  root._fx("effectsMed",  200)
        readonly property int effectsSlow: root._fx("effectsSlow", 300)
        // Spatial — position / size moves.
        readonly property int spatialFast:    root._sp("spatialFast",    350)
        readonly property int spatialDefault: root._sp("spatialDefault", 500)
        readonly property int spatialSlow:    root._sp("spatialSlow",    650)
        // Enter/exit asymmetry defaults.
        readonly property int enter: root._sp("enter", 400)
        readonly property int exit:  root._sp("exit",  200)
        // Once-a-second progress smoothing (media position): spatial, just under
        // the tick so each step lands as the next arrives.
        readonly property int tick: root._sp("tick", 950)
        // Dwell before a looping scroll restarts (media title marquee).
        readonly property int hold: root._fx("hold", 600)
        // Busy-spinner revolution. Unscaled: a spinner is a state indicator, and a
        // zero duration on an infinite loop would freeze it.
        readonly property int spin: root._tok("anim", "spin", 900)
    }

    // Keyboard focus ring (FocusRing primitive) and the dim of a disabled control.
    readonly property QtObject focusRing: QtObject {
        readonly property int   width: root._tok("focusRing", "width", 2)
        readonly property int   gap:   root._tok("focusRing", "gap",   2)
        readonly property color color: root.colors.accent
    }
    readonly property real disabledOpacity: root._tok("state", "disabledOpacity", 0.4)

    // Linear easing for constant-speed scrolls (marquee); a named token so call sites
    // carry no Easing literal.
    readonly property int easingLinear: Easing.Linear

    // ── Motion curves (§18.2) ────────────────────────────────────────────────
    // M3 bezier control-point lists for `easing.bezierCurve` (with
    // `easing.type: Easing.BezierSpline`). The `expressive*Spatial` curves have
    // a control-point y > 1 → overshoot-and-settle (no physics engine); use them
    // ONLY on spatial props (position/size), never on colour/opacity (they'd
    // flash). Effects/enter/exit pairs give the asymmetric "enter decel, exit
    // accel" idiom.
    // A pack's `curve` group may override any bezier control-point list (adr_027
    // Wave 2) — _tok returns the pack array when present, else the M3 default.
    readonly property QtObject curve: QtObject {
        readonly property var standard:      root._tok("curve", "standard",      [0.2, 0, 0, 1, 1, 1])
        readonly property var standardAccel: root._tok("curve", "standardAccel", [0.3, 0, 1, 1, 1, 1])
        readonly property var standardDecel: root._tok("curve", "standardDecel", [0, 0, 0, 1, 1, 1])

        readonly property var emphasized:      root._tok("curve", "emphasized",      [0.05, 0, 2/15, 0.06, 1/6, 0.4, 5/24, 0.82, 0.25, 1, 1, 1])
        readonly property var emphasizedAccel: root._tok("curve", "emphasizedAccel", [0.3, 0, 0.8, 0.15, 1, 1])
        readonly property var emphasizedDecel: root._tok("curve", "emphasizedDecel", [0.05, 0.7, 0.1, 1, 1, 1])

        readonly property var expressiveFastSpatial:    root._tok("curve", "expressiveFastSpatial",    [0.42, 1.67, 0.21, 0.90, 1, 1])
        readonly property var expressiveDefaultSpatial: root._tok("curve", "expressiveDefaultSpatial", [0.38, 1.21, 0.22, 1.00, 1, 1])
        readonly property var expressiveSlowSpatial:    root._tok("curve", "expressiveSlowSpatial",    [0.39, 1.29, 0.35, 0.98, 1, 1])
        readonly property var expressiveEffects:        root._tok("curve", "expressiveEffects",        [0.34, 0.80, 0.34, 1.00, 1, 1])
    }
}
