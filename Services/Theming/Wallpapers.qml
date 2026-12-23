pragma Singleton
import QtQuick
import Quickshell.Io
import "../../Commons" as Commons
import "../Persistence" as Persistence
import "../Shell" as ShellServices
import "../Hardware" as Hardware
import "WallpapersLogic.js" as Logic

// Persistent wallpaper catalogue (picker perf). Scanned ONCE at shell startup
// and held here, so opening the picker is instant — the old WallpaperPickerBody
// cleared + re-scanned + rebuilt the grid on every open. Small thumbnails are
// generated once via ImageMagick into a cache dir; the picker loads those, not
// the full-res wallpapers (up to 4K PNG / 6K JPEG). This mirrors Caelestia's
// persistent Wallpapers service — minus the C++ (magick via Process instead).
QtObject {
    id: root

    // [{ path, name, thumb, pack }] — bound by the picker; never cleared on open.
    // `pack` is the id of the pack the wallpaper belongs to (shipped, or the
    // user's private folder for it), "" for the user's own
    // (~/.config/archeotech/wallpapers). Every pack's are listed, the active
    // pack's first; the pickers hide the others until Show all (offered()).
    property var list: []
    // Bumped when thumbnail generation finishes so delegates retry the thumb.
    property int thumbGen: 0
    property bool _scanned: false

    // NB: Paths.cache is a file:// URL; strip it so thumb is a plain path and
    // the delegate's "file://" + thumb doesn't double up to "file://file///…".
    readonly property string _thumbsDir:
        (Commons.Paths.cache + "").replace(/^file:\/\//, "") + "/archeotech/wallpaper-thumbs"

    Component.onCompleted: { refresh(); readCurrent(); _arrangement = _arrangementKey() }

    // ── Applied wallpaper ─────────────────────────────────────────────────────
    // Shared by every picker (quick switcher, Settings) so they agree on what is
    // applied. wallpaper-set.sh stays the one writer: it records the main image
    // in ~/.cache/wallpaper/last-wallpaper (its LAST_WALL) and the screens with
    // their own image in last-screens; the keybind and --restore write them too,
    // so those files, not these properties, are the truth.
    property string currentPath: ""
    property var currentScreens: ({})      // { output: path } with their own image
    property bool currentSpan: false       // the applied image spans the arrangement (last-span)
    property bool _currentRead: false
    // Set as soon as apply() launches: Process.running only turns true once the
    // process has started, and a pick in between would replace the command of
    // a run already launching (and be lost).
    property bool _launched: false
    readonly property bool applying: _launched || _applyProc.running || _logoProc.running

    // The catalogue thumbnail of a wallpaper (the image itself when it has none).
    function thumbOf(path) {
        const w = root.list.find(e => e.path === path)
        return w && w.thumb ? w.thumb : path
    }
    // The image on one output (item_148): its own, else the main one.
    function shownOn(name) { return Logic.shownOn(root.currentPath, root.currentScreens, name) }

    // Env for any wallpaper-set.sh run (item_148): the fits go in by env
    // because config.json is written on a debounce, so a just-changed Fit
    // would not be on disk yet. Merged over the inherited environment.
    function fitEnv() {
        return { WALLPAPER_CONFIG: Logic.envConfig(Persistence.Config.get("wallpaper.fit"),
            Persistence.Config.get("wallpaper.anchor"), root.screens, root.span) }
    }

    function readCurrent() { if (!_currentReader.running) _currentReader.running = true }

    // apply(path[, images]): `path` on every output, `images` ({ output: path })
    // on the outputs with their own (default: the active slot's per-screen
    // images, none in the "same" layout). Internal: a picker calls choose(), a
    // plugin proposes (item_146), so only the active source gets here.
    function apply(path, images) {
        if (!path) return
        var im = images !== undefined ? images : root._imagesFor(root.activeSlot)
        // One wallpaper-set at a time; the last request wins once it exits.
        if (applying) { root._pending = { path: path, images: im }; return }
        root.currentPath = path
        root.currentScreens = im
        root.currentSpan = root.span
        _applyProc.environment = root.fitEnv()
        _applyProc.command = [Commons.Paths.wallpaperSet].concat(Logic.args(path, im, root.span))
        root._launched = true
        _applyProc.running = true
        _launchGuard.restart()
    }
    // A run that never started (no exit follows) must not block later picks.
    property Timer _launchGuard: Timer {
        interval: 5000
        onTriggered: if (root._launched && !root._applyProc.running && !root._logoProc.running) root._runNext()
    }
    // After a run: the waiting logo, then the waiting wallpaper, else re-read.
    function _runNext() {
        root._launched = false
        if (root._logoWant !== null) { _runLogo(); return }
        var next = root._pending
        root._pending = null
        if (next) root.apply(next.path, next.images)
        else root.readCurrent()
    }

    // Logo overlay: redraws the applied wallpaper, so it takes its turn with the
    // applies. `args` is what follows --toggle-logo ([] or [name]).
    property var _logoWant: null
    readonly property bool logoBusy: _logoWant !== null || _logoProc.running
    function toggleLogo(args) {
        root._logoWant = args
        if (!applying) _runLogo()
    }
    function _runLogo() {
        _logoProc.environment = root.fitEnv()
        _logoProc.command = [Commons.Paths.wallpaperSet, "--toggle-logo"].concat(root._logoWant)
        root._launched = true
        _logoProc.running = true
        root._logoWant = null
        _launchGuard.restart()
    }
    property Process _logoProc: Process {
        running: false
        onRunningChanged: if (running) root._launchGuard.stop()
        onExited: root._runNext()
    }

    // Re-send the applied wallpaper, e.g. after a Fit setting changed.
    function reapply() { apply(root.currentPath, root.currentScreens) }
    property var _pending: null
    property string _failedSig: ""

    property Process _applyProc: Process {
        running: false
        // A failed run leaves the old wallpaper on screen: re-read what is applied
        // (which also re-checks the mode's slot) rather than trust the pick.
        onRunningChanged: if (running) root._launchGuard.stop()
        onExited: (exitCode) => {
            // A plan that failed is not retried by the mode follow (it would loop);
            // a pick from a picker still tries it again.
            root._failedSig = exitCode !== 0 ? root._currentSig() : ""
            root._runNext()
        }
    }
    property Process _currentReader: Process {
        property string _main: ""
        property string _screens: ""
        running: false
        // Section markers keep the two files apart in one run.
        command: ["bash", "-c", "d=\"$HOME/.cache/wallpaper\"; cat \"$d/last-wallpaper\" 2>/dev/null; "
            + "echo @@screens; cat \"$d/last-screens\" 2>/dev/null; "
            + "[ -e \"$d/last-span\" ] && echo @@span; true"]
        onStarted: { _main = ""; _screens = ""; _inScreens = false; _span = false }
        property bool _inScreens: false
        property bool _span: false
        stdout: SplitParser {
            onRead: line => {
                var r = root._currentReader
                if (line === "@@screens") { r._inScreens = true; return }
                if (line === "@@span") { r._span = true; return }
                if (r._inScreens) r._screens += line + "\n"
                else if (line.trim()) r._main = line.trim()
            }
        }
        onExited: {
            if (_main) root.currentPath = _main
            root.currentScreens = Logic.parseScreens(_screens)
            root.currentSpan = _span
            root._currentRead = true
            root._applyPlan()
        }
    }

    // ── Source (item_146) ─────────────────────────────────────────────────────
    // Who chooses the wallpaper, one at a time (docs/WALLPAPER_API.md): "mode"
    // (the light/dark slots below), "fixed" (one image for both) or
    // "plugin:<id>". A plugin only proposes: just the active one is loaded, and
    // every source goes through _applyPlan, so two can never apply over each other.
    readonly property string savedSource: Persistence.Config.get("wallpaper.source")
    readonly property string source: Logic.activeSource(savedSource, root._pluginUsable)
    readonly property string pluginId: Logic.pluginId(source)
    readonly property string activeSlot: Logic.activeSlot(source, mode)
    // Until the modules are scanned a saved plugin looks missing: wait, rather
    // than flash the mode's wallpaper at startup.
    readonly property bool _sourceReady: Logic.pluginId(savedSource) === "" || ShellServices.ModuleRegistry.ready
    function _pluginUsable(id) {
        const reg = ShellServices.ModuleRegistry
        return reg.canLiveIn(id, Logic.PLUGIN_TARGET) && reg.isEnabled(id) && reg.isCompatible(id)
    }
    // [{ value, label }] for the Settings selector.
    readonly property var sources: [{ value: "mode", label: "Light and dark" }, { value: "fixed", label: "Fixed" }]
        .concat(ShellServices.ModuleRegistry.modulesFor([Logic.PLUGIN_TARGET])
            .map(m => ({ value: "plugin:" + m.id, label: m.name || m.id })))

    // False for a source that does not exist or cannot be used.
    function setSource(v) {
        if (Logic.activeSource(v, root._pluginUsable) !== v) return false
        // The first switch to Fixed keeps what is on screen.
        if (v === "fixed" && !root.fixedPath && root.currentPath) {
            if (root.perScreen)
                for (const name in root.currentScreens) root._setScreen(name, "fixed", root.currentScreens[name])
            Persistence.Config.set("wallpaper.fixed", root.currentPath)
        }
        if (v === Persistence.Config.defaultFor("wallpaper.source")) Persistence.Config.reset("wallpaper.source")
        else Persistence.Config.set("wallpaper.source", v)
        return true
    }
    // The previous source's waiting apply and unfinished check are dropped.
    onSourceChanged: {
        root._pending = null
        root._failedSig = ""
        root._checkedKey = ""
        if (existProc.running) existProc.again = true
        _followMode()
    }
    on_SourceReadyChanged: _followMode()

    // Contract properties, set on the plugin's entry when it declares them.
    readonly property var _pluginValues: {
        if (!root.pluginId) return {}   // no catalogue filtering while unused
        const m = ShellServices.ModuleRegistry.moduleFor(root.pluginId)
        return {
            "appearance": Commons.Appearance,
            "config": Object.assign({}, ShellServices.WidgetRegistry.schemaDefaults(m ? m.configSchema : null),
                                    Persistence.Config.get("wallpaper.options")[root.pluginId] || {}),
            "animate": Commons.Appearance.animScale > 0 && !Commons.Appearance.reducedMotion,
            "mode": root.mode,
            "layout": root.layout,
            "outputs": (Hardware.Displays.outputs || []).filter(o => o.enabled).map(o => {
                const s = Hardware.Displays.logicalSize(o)
                return { name: o.name, width: s.w, height: s.h }
            }),
            "wallpapers": root.list.filter(w => (!w.pack || w.pack === root.packId) && root.suits(w.path, root.mode))
                                   .map(w => w.path)
        }
    }
    on_PluginValuesChanged: _inject()
    // Any config write rebuilds these values: set only the ones that differ, or a
    // plugin would see its catalogue or options change on every unrelated setting.
    property var _injected: ({})
    function _inject() {
        const it = _plugin.item
        if (!it) return
        for (const k in root._pluginValues) {
            if (!(k in it)) continue
            const v = root._pluginValues[k]
            const sig = k === "appearance" ? k : JSON.stringify(v)   // a live object, set once
            if (root._injected[k] === sig) continue
            root._injected[k] = sig
            it[k] = v
        }
    }
    property Loader _plugin: Loader {
        source: root.pluginId ? ShellServices.ModuleRegistry.entryUrl(root.pluginId) : ""
        onLoaded: { root._injected = {}; root._inject() }
        onStatusChanged: if (status === Loader.Error)
            console.warn("[Wallpapers] failed to load source", root.pluginId)
    }
    readonly property var _proposal: _plugin.item
        ? { path: _plugin.item.path, screens: _plugin.item.screens } : null
    on_ProposalChanged: if (_proposal) _followMode()
    // A live wallpaper: a Component drawn on every output above the image
    // (Modules/Wallpaper/WallpaperSurface.qml), null when the source has none.
    readonly property Component surface: (_plugin.item && _plugin.item.surface) || null

    function status() {
        return JSON.stringify({
            source: root.source, saved: root.savedSource, mode: root.mode,
            path: root.currentPath, screens: root.currentScreens,
            surface: root.surface !== null, applying: root.applying,
            sources: root.sources.map(s => s.value)
        })
    }

    // ── Per-mode wallpapers (item_140) ────────────────────────────────────────
    // Each mode remembers its own wallpaper: a pick fills the slot of the mode
    // it was made in (or the slot a Settings card targets), and the slot for the
    // theme's mode is applied whenever the mode flips (a theme pick, the day/night
    // schedule, or theme-switch from a terminal: all of them rewrite theme.json,
    // which drives Appearance.isLight). An empty slot keeps whatever is on screen,
    // so nothing changes until a wallpaper is picked in that mode. A pack that
    // owns its palette counts as dark. A wallpaper set outside the pickers
    // (wallpaper-picker.sh, a script) fills no slot: the next flip puts the
    // mode's slot back.
    readonly property string mode: Commons.Appearance.isLight ? "light" : "dark"
    readonly property string lightPath: Persistence.Config.get("wallpaper.light")
    readonly property string darkPath: Persistence.Config.get("wallpaper.dark")
    readonly property string fixedPath: Persistence.Config.get("wallpaper.fixed")

    // ── Per screen (item_148 wave 2) ─────────────────────────────────────────
    // layout "same": one image everywhere; "screens": each output may hold its
    // own light/dark image in wallpaper.screens.<output> (unset = the all-screens
    // one). Fit/anchor per output apply in both layouts. Outputs not in the
    // config (a new monitor, after a dock) get the all-screens image and fit.
    readonly property string layout: Persistence.Config.get("wallpaper.layout")
    readonly property bool perScreen: root.layout === "screens"
    // layout "span" (wave 3): the all-screens image across the whole
    // arrangement, each output showing its part; Keep slides the crop, the
    // screens' own images and fits do not apply.
    readonly property bool span: root.layout === "span"
    function _currentSig() { return Logic.signature(root.currentPath, root.currentScreens, root.currentSpan) }
    readonly property var screens: Persistence.Config.get("wallpaper.screens")
    function _imagesFor(mode) {
        return Logic.screenImages(root.layout, root.screens, mode)
    }
    function setLayout(v) {
        if (v === Persistence.Config.defaultFor("wallpaper.layout")) Persistence.Config.reset("wallpaper.layout")
        else Persistence.Config.set("wallpaper.layout", v)
    }
    function _setScreen(name, key, value) {
        var next = Logic.withScreen(root.screens, name, key, value)
        if (Object.keys(next).length) Persistence.Config.set("wallpaper.screens", next)
        else Persistence.Config.reset("wallpaper.screens")
    }
    // The fit/anchor an output uses ("" = the all-screens value), whether it has
    // its own, and setting it ("" output = all screens; "" value = inherit).
    function fitOf(name) { return Logic.fitOf(Persistence.Config.get("wallpaper.fit"), root.screens, name) }
    function anchorOf(name) { return Logic.anchorOf(Persistence.Config.get("wallpaper.anchor"), root.screens, name) }
    function ownFit(name, key) { return !!name && Logic.screenValue(root.screens, name, key || "fit") !== "" }
    function setFit(name, key, value) {
        if (name) root._setScreen(name, key, value)
        else if (!value || value === Persistence.Config.defaultFor("wallpaper." + key)) Persistence.Config.reset("wallpaper." + key)
        else Persistence.Config.set("wallpaper." + key, value)
        root.reapply()
    }

    // The mode is only final once theme.json is read and a configured pack has
    // resolved: before that isLight reads false, and following it would flash the
    // dark slot on a light theme at boot.
    readonly property bool _paletteReady: !!(Commons.Appearance._data && Commons.Appearance._data.mode)
        && (Persistence.Config.get("appearance.activePack", "") === "" || Commons.Appearance.activePackDir !== "")

    // The wallpaper a slot holds ("light" | "dark" | "fixed"; "" = the active one), for
    // all screens, or for output `screen` in the per-screen layout ("" = unset,
    // the all-screens one shows).
    function slotPath(slot, screen) {
        var s = slot || root.activeSlot
        if (screen && root.perScreen) return Logic.screenValue(root.screens, screen, s)
        return s === "fixed" ? root.fixedPath : s === "light" ? root.lightPath : root.darkPath
    }
    // What a picker marks for a slot: the slot's wallpaper, or (an empty slot of
    // the current mode) the one on screen. An output with no image of its own
    // marks the all-screens one. Under a plugin: what is on screen.
    function markedPath(slot, screen) {
        if (root.pluginId && !slot) return screen ? root.shownOn(screen) : root.currentPath
        var s = slot || root.activeSlot
        if (screen && root.perScreen) {
            const own = root.slotPath(s, screen)
            if (own) return own
        }
        return root.slotPath(s) || (s === root.activeSlot ? root.currentPath : "")
    }

    // A pick from a picker: fills `slot` (default: the active one), of output
    // `screen` in the per-screen layout, and is applied only when that slot is
    // the active one. Under a plugin such a pick ends the plugin first, or its
    // next proposal would undo it.
    function choose(path, slot, screen) {
        var s = slot || root.activeSlot
        if (root.pluginId && s === root.activeSlot) root.setSource("mode")
        if (screen && root.perScreen) {
            root._setScreen(screen, s, path)
            if (s === root.activeSlot) {
                const im = Object.assign({}, root._imagesFor(s))
                im[screen] = path
                apply(root.slotPath(s) || root.currentPath || path, im)
            }
            return
        }
        Persistence.Config.set("wallpaper." + s, path)
        if (s === root.activeSlot) apply(path)
    }
    // Back to the all-screens image for one output's slot.
    function clearScreen(screen, slot) {
        var s = slot || root.activeSlot
        root._setScreen(screen, s, "")
        if (s === root.activeSlot) _followMode()
    }

    // ── Brightness (which mode a wallpaper suits) ───────────────────────────
    // Measured once per wallpaper from its thumbnail and cached beside it
    // (<thumb>.lum, mean grey 0..1). Dark ones are offered in dark mode, light
    // ones in light mode, the middle band in both; `showAll` lifts the filter for
    // the session (shared by every picker).
    readonly property real darkMax: 0.35
    readonly property real lightMin: 0.60
    property var _lum: ({})
    property bool showAll: false
    function toneOf(path) {
        var l = root._lum[path]
        if (l === undefined) return "both"
        return l < root.darkMax ? "dark" : (l > root.lightMin ? "light" : "both")
    }
    function suits(path, mode) {
        var t = root.toneOf(path)
        return t === "both" || t === (mode || root.mode)
    }

    // ── Colour preview (item_006) ────────────────────────────────────────────
    // The accent wallpaper-set.sh would extract for a wallpaper, so a picker can
    // show it while it scrolls. Nothing is applied: `--print-color` only reads the
    // image. One lookup at a time, debounced, cached per path for the session.
    property string previewFor: ""
    property var _previewCache: ({})
    readonly property string previewColor: root.previewFor ? (root._previewCache[root.previewFor] || "") : ""

    function preview(path) {
        root.previewFor = path || ""
        if (root.previewFor && !root._previewCache[root.previewFor]) _previewWant.restart()
    }
    property Timer _previewWant: Timer {
        interval: 150
        onTriggered: root._previewNext()
    }
    function _previewNext() {
        if (_previewProc.running) return
        var p = root.previewFor
        if (!p || root._previewCache[p]) return
        _previewProc.target = p
        _previewProc.command = [Commons.Paths.wallpaperSet, "--print-color", p]
        _previewProc.running = true
    }
    property Process _previewProc: Process {
        property string target: ""
        running: false
        stdout: SplitParser {
            onRead: line => {
                var c = line.trim()
                if (!/^#[0-9a-fA-F]{6}$/.test(c)) return
                var next = Object.assign({}, root._previewCache)
                next[root._previewProc.target] = c
                root._previewCache = next
            }
        }
        // The pick moved on while this ran: look the new one up now.
        onExited: root._previewNext()
    }

    // Settled, so a theme switch (palette file rewritten, pack resolved at boot)
    // applies once, after the mode has stopped moving. The timer re-reads the
    // applied wallpaper first (it may have changed outside the shell); the reader
    // then applies the active source's plan if it differs.
    function _followMode() { _follow.restart() }
    property Timer _follow: Timer {
        interval: 800
        onTriggered: root.readCurrent()
    }
    // What the active source wants on screen ({ main, images }); null = keep it.
    function _plan() {
        if (root.pluginId) return Logic.proposalPlan(root._proposal, root.layout, root.currentPath)
        var main = root.slotPath(root.activeSlot) || root.currentPath
        return main ? { main: main, images: root._imagesFor(root.activeSlot) } : null
    }
    function _applyPlan() {
        if (!root._sourceReady || !Persistence.Config.ready || !root._currentRead || !root._scanned || !root._paletteReady) return
        if (root.applying) return
        // Any saved wallpaper applies, in the catalogue or not (another pack's,
        // a file outside the wallpaper folders; owner, 2026-11-24): only files
        // that no longer exist are dropped (_existProc), so a deleted one is
        // never handed to wallpaper-set.sh. An empty main slot keeps the image
        // on screen.
        var plan = root._plan()
        if (!plan) return
        var main = plan.main, im = plan.images
        var sig = Logic.signature(main, im, root.span)
        var key = sig + "\n" + root._currentSig()
        if (sig === root._currentSig() || sig === root._failedSig) return
        // Already checked against this screen state: its missing files left
        // nothing to apply. Skips a bash run on every readCurrent.
        if (key === root._checkedKey) return
        if (existProc.running) { existProc.again = true; return }
        existProc.key = key
        existProc.main = main
        existProc.images = im
        existProc.found = ({})
        var paths = [main]
        for (var k in im) paths.push(im[k])
        existProc.command = ["bash", "-c", "for p; do [ -f \"$p\" ] && printf '%s\\n' \"$p\"; done; true", "_"].concat(paths)
        existProc.running = true
    }
    property string _checkedKey: ""
    // Which of a mode plan's files exist; applies the plan without the missing
    // ones (a missing main falls back to the image on screen).
    property Process _existProc: Process {
        id: existProc
        property string key: ""
        property string main: ""
        property var images: ({})
        property var found: ({})
        property bool again: false
        running: false
        stdout: SplitParser {
            onRead: line => { if (line) existProc.found[line] = true }
        }
        onExited: {
            if (existProc.again) { existProc.again = false; root._applyPlan(); return }
            // A pick started meanwhile wins; its readCurrent re-runs this check.
            if (root.applying) return
            var f = existProc.found
            var path = f[existProc.main] ? existProc.main : root.currentPath
            if (!path) return
            var im = {}
            for (var k in existProc.images)
                if (f[existProc.images[k]]) im[k] = existProc.images[k]
            var sig = Logic.signature(path, im, root.span)
            if (sig === root._currentSig() || sig === root._failedSig) {
                root._checkedKey = existProc.key
                return
            }
            root.apply(path, im)
        }
    }
    onModeChanged: _followMode()
    onLightPathChanged: _followMode()
    onDarkPathChanged: _followMode()
    onFixedPathChanged: _followMode()
    onLayoutChanged: _followMode()
    onScreensChanged: _followMode()

    // Span follows the arrangement: a screen plugged, moved, rotated or
    // rescaled re-cuts the parts (debounced, the compositor settles first).
    // Seeded on creation, so the first real change is never taken for the
    // initial read; Displays' re-reads after each apply match and do nothing.
    function _arrangementKey() {
        return (Hardware.Displays.outputs || []).filter(o => o.enabled).map(o => {
            const s = Hardware.Displays.logicalSize(o)
            return [o.name, o.x, o.y, s.w, s.h, o.scale].join(",")
        }).sort().join(";")
    }
    property string _arrangement: ""
    property Connections _displaysConn: Connections {
        target: Hardware.Displays
        function onOutputsChanged() {
            var a = root._arrangementKey()
            if (a === root._arrangement) return
            root._arrangement = a
            if (root.span && a !== "") root._spanFollow.restart()
        }
    }
    property Timer _spanFollow: Timer {
        interval: 1000
        onTriggered: if (root.span && root.currentSpan && root.currentPath) root.reapply()
    }
    on_PaletteReadyChanged: _followMode()
    property Connections _readyConn: Connections {
        target: Persistence.Config
        function onReadyChanged() { root._followMode() }
    }

    // ── Pack wallpapers (item_151) ───────────────────────────────────────────
    // The active pack's own wallpapers (pack.json "wallpapers", a folder in the
    // pack) join the catalogue while that pack is active and leave it when the
    // pack changes. Their thumbs are keyed "pack-<id>-<file>" so a pack's
    // netrunner.png never shares a thumb with a user file of the same name; the
    // user's own ones for the pack (see _packsNow) are keyed "pack-<id>~own~<file>".
    readonly property string packId: Persistence.Config.get("appearance.activePack", "")
    readonly property string packDir: ShellServices.PackRegistry.wallpaperDirFor(root.packId)
    onPackIdChanged: refresh()
    // Display name of the active pack ("" for the base look), for picker labels.
    readonly property string packName: {
        var p = root.packId ? ShellServices.PackRegistry.packFor(root.packId) : null
        return p ? (p.name || p.id) : ""
    }

    // What a picker offers for `mode` (owner, 2026-11-06): while the active pack
    // ships wallpapers that suit the mode, only those, with `keep` (the marked
    // one) first so the carousel opens on it and the pack's sit beside it;
    // otherwise the user's own that suit the mode. Other packs' wallpapers are
    // never offered by default (owner, 2026-11-24: a cyberdeck one in the base
    // look is hidden, not unavailable). `packOnly` says which one a list is, for
    // the label. Show all lifts every filter: anything listed can be applied.
    function offered(mode, keep) {
        var all = root.list
        if (root.showAll) return { list: all, packOnly: false }
        var m = mode || root.mode
        var pk = all.filter(w => w.pack && w.pack === root.packId && root.suits(w.path, m))
        if (pk.length)
            return { list: all.filter(w => w.path === keep).concat(pk.filter(w => w.path !== keep)), packOnly: true }
        return { list: all.filter(w => w.path === keep || (!w.pack && root.suits(w.path, m))), packOnly: false }
    }
    // Read fresh by each pass (not from bindings, which may not have settled
    // when onPackIdChanged runs): flat [id, shipped dir, id, shipped dir, ...]
    // for every known pack, the active one first (its wallpapers lead the
    // list). Each pack's own folder is the user's private one,
    // ~/.local/share/archeotech/pack-wallpapers/<id>/ (subfolders included):
    // wallpapers that can't ship publicly with the pack (franchise art) but
    // count as the pack's in the pickers. Basenames must be unique across its
    // subfolders (thumbs are keyed by basename). Thumb prefixes:
    // "pack-<id>-" (shipped), "pack-<id>~own~" (own).
    function _packsNow() {
        var ids = (ShellServices.PackRegistry.packs || []).map(p => p.id)
        if (root.packId && ids.indexOf(root.packId) < 0) ids.push(root.packId)
        ids.sort((a, b) => (b === root.packId) - (a === root.packId))
        var out = []
        for (var i = 0; i < ids.length; i++) {
            var id = ids[i]
            if (!id || !/^[A-Za-z0-9][A-Za-z0-9_-]*$/.test(id)) continue
            out.push(id, ShellServices.PackRegistry.wallpaperDirFor(id) || "")
        }
        return out
    }
    readonly property var _knownPacks: ShellServices.PackRegistry.packs
    on_KnownPacksChanged: refresh()

    // Re-scan + regenerate stale thumbs. Runs at startup and when the active
    // pack's wallpapers change; call again only to pick up newly-added
    // wallpapers (reassigns `list`, which rebuilds the grid — so not wired to
    // panel-open, which must stay instant). A call while a scan runs queues one
    // more pass, so a pack switch mid-scan is never lost.
    function refresh() {
        if (root._scan.running) root._scan.again = true
        else root._scan.start()
        if (root._thumbs.running) root._thumbs.again = true
        else root._thumbs.start()
    }

    // Prints "p\t<path>" for the pack's wallpapers ($1, may be empty), "o\t<path>"
    // for the user's own ones for the pack ($2 under ~/.local/share/archeotech,
    // recursive), then "u\t<path>" for the user's. ls1's $3 is unquoted on
    // purpose: '' adds nothing, '-maxdepth 1' splits into two find args.
    property Process _scan: Process {
        id: scanProc
        running: false
        property bool again: false
        function start() {
            scanProc.command = ["bash", "-c",
                "ls1(){ [ -n \"$3\" ] && [ -d \"$3\" ] || return 0; " +
                "find -L \"$3\" $4 -type f -regextype posix-extended " +
                "-iregex '.*\\.(jpe?g|png|webp)$' | sort | " +
                "while IFS= read -r f; do printf '%s\\t%s\\t%s\\n' \"$1\" \"$2\" \"$f\"; done; }; " +
                "while [ $# -ge 2 ]; do ls1 p \"$1\" \"$2\" '-maxdepth 1'; " +
                "ls1 o \"$1\" \"$HOME/.local/share/archeotech/pack-wallpapers/$1\" ''; shift 2; done; " +
                "ls1 u '' \"$HOME/.config/archeotech/wallpapers\" '-maxdepth 1'",
                "_"].concat(root._packsNow())
            scanProc.running = true
        }
        property var _buf: []
        onRunningChanged: if (running) scanProc._buf = []
        stdout: SplitParser {
            onRead: line => {
                var tab = line.indexOf("\t")
                var tab2 = tab < 0 ? -1 : line.indexOf("\t", tab + 1)
                if (tab2 < 0) return
                var tag = line.substring(0, tab)
                var pack = line.substring(tab + 1, tab2)
                var p = line.substring(tab2 + 1).trim()
                if (!p || (scanProc._buf || []).some(w => w.path === p)) return
                var slash = p.lastIndexOf("/")
                var dot   = p.lastIndexOf(".")
                var stem  = p.substring(slash + 1, dot >= 0 ? dot : p.length)
                var name  = stem.replace(/[_-]/g, " ")
                // Thumb keyed by full basename (+.jpg) so a.png/a.jpg don't collide.
                var thumb = root._thumbsDir + "/"
                    + (tag === "p" ? "pack-" + pack + "-" : tag === "o" ? "pack-" + pack + "~own~" : "")
                    + p.substring(slash + 1) + ".jpg"
                scanProc._buf = (scanProc._buf || []).concat([
                    { path: p, name: name, thumb: thumb, pack: tag === "u" ? "" : pack }])
            }
        }
        onExited: {
            if (scanProc.again) { scanProc.again = false; scanProc.start(); return }
            root.list = scanProc._buf || []; root._scanned = true; root._followMode()
        }
    }

    property Process _thumbs: Process {
        id: thumbsProc
        running: false
        property bool again: false
        // Thumbnail, then its brightness (cached as <thumb>.lum); prints
        // "<wallpaper>\t<lum>" per wallpaper. Args: pairs of pack id + shipped
        // dir (may be empty), as _packsNow (same thumb keys as the scan).
        function start() {
            thumbsProc.command = ["bash", "-c",
            "export TH=\"$HOME/.cache/archeotech/wallpaper-thumbs\"; mkdir -p \"$TH\"; " +
            "one(){ [ -n \"$1\" ] && [ -d \"$1\" ] || return 0; export PFX=\"$2\"; " +
            "find -L \"$1\" $3 -type f " +
            "-regextype posix-extended -iregex '.*\\.(jpe?g|png|webp)$' -print0 | " +
            "xargs -0 -r -P4 -I{} bash -c '" +
            "t=\"$TH/$PFX$(basename \"$1\").jpg\"; l=\"$t.lum\"; " +
            "{ [ -f \"$t\" ] && [ ! \"$1\" -nt \"$t\" ]; } || " +
            "magick \"$1\" -thumbnail 640x480 -strip -quality 82 \"$t\"; " +
            "{ [ -s \"$l\" ] && [ ! \"$t\" -nt \"$l\" ]; } || " +
            "magick \"$t\" -alpha off -resize 1x1! -colorspace Gray -format \"%[fx:mean]\" info: > \"$l\"; " +
            "printf \"%s\\t%s\\n\" \"$1\" \"$(cat \"$l\")\"' _ {}; }; " +
            "while [ $# -ge 2 ]; do one \"$2\" \"pack-$1-\" '-maxdepth 1'; " +
            "one \"$HOME/.local/share/archeotech/pack-wallpapers/$1\" \"pack-$1~own~\" ''; shift 2; done; " +
            "one \"$HOME/.config/archeotech/wallpapers\" '' '-maxdepth 1'",
            "_"].concat(root._packsNow())
            thumbsProc.running = true
        }
        property var _buf: ({})
        onRunningChanged: if (running) _buf = ({})
        stdout: SplitParser {
            onRead: line => {
                var tab = line.indexOf("\t")
                if (tab < 0) return
                var v = parseFloat(line.substring(tab + 1))
                if (!isNaN(v)) root._thumbs._buf[line.substring(0, tab)] = v
            }
        }
        onExited: {
            if (thumbsProc.again) { thumbsProc.again = false; thumbsProc.start(); return }
            root._lum = root._thumbs._buf; root.thumbGen++
        }
    }
}
