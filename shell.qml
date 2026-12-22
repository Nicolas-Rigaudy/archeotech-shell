//@ pragma UseQApplication
// QApplication mode (QtWidgets) is required for platform menus — the tray
// widget's right-click context menu (QsMenuAnchor) needs it. Harmless for the
// rest of the shell (QApplication is a superset of QGuiApplication).
import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import QtQuick
import "Commons" as Commons
import "Services/Media" as MediaServices
import "Services/Hardware" as HardwareServices
import "Services/Networking" as NetworkServices
import "Services/Compositor" as CompositorServices
import "Services/System" as SystemServices
import "Services/Persistence" as Persistence
import "Services/Shell" as ShellServices
import "Services/Theming" as ThemeServices
import "Modules/OSD"
import "Modules/Screensaver"
import "Modules/Wallpaper"
import "Modules/OSD/OsdLogic.js" as OsdLogic
import "Modules/Shell" as Shell
import "Modules/Settings" as Stg
import "Modules/NotificationCenter"

ShellRoot {
    id: shell

    // ── Singleton instantiation ────────────────────────────────────────────────
    property var _audio:         MediaServices.Audio
    property var _battery:       HardwareServices.Battery
    property var _network:       NetworkServices.Network
    property var _bt:            NetworkServices.Bluetooth
    property var _vpn:           NetworkServices.VPN
    property var _mango:         CompositorServices.CompositorService
    property var _brightness:    HardwareServices.Brightness
    property var _mpris:         MediaServices.MprisService
    property var _notifications: SystemServices.Notifications
    property var _config:        Persistence.Config
    property var _persistent:    Persistence.Persistent
    property var _shellConfig:   ShellServices.ShellConfig
    property var _shellState:    ShellServices.ShellState
    property var _panelRegistry: ShellServices.PanelRegistry
    property var _moduleRegistry: ShellServices.ModuleRegistry
    property var _colorScheme:   ThemeServices.ColorScheme

    Component.onCompleted: {
        console.log("[Sprint 17] shellConfig.ready =", _shellConfig.ready,
                    "  shellState screens =", Object.keys(_shellState.stateMap).join(","))
        // Touch a ColorScheme property to force eager singleton instantiation
        // (Quickshell singletons are lazy — a bare reference never runs their
        // Component.onCompleted, so the day-night/boot apply would never arm).
        _colorScheme.effectiveMode
        // Same for the input service: its boot sync re-writes mango's input conf
        // from the saved choices if they diverged (item_136).
        HardwareServices.Input.supported
    }

    // Drive the flat/glass aesthetic from the persisted setting. Commons can't
    // import a Service without inverting layers, so the token flag is set from
    // here (reactive: Config.get re-evaluates when the value changes).
    Binding {
        target: Commons.Appearance
        property: "flatMode"
        // The active pack's material can force flat/matte (drops glass) — adr_027;
        // else the persisted user toggle. (flatMode → base-pack setting is a later
        // refactor; the OR keeps the user toggle working until then.)
        value: Persistence.Config.get("appearance.flatMode") || Commons.Appearance.packMaterialFlat
    }

    // Text size multiplier (item_110 wave 2), same wiring.
    Binding {
        target: Commons.Appearance
        property: "fontScale"
        // Clamped: a hand-edited config.json must not blow the layout apart.
        value: Math.max(0.8, Math.min(1.4, Number(Persistence.Config.get("appearance.fontScale")) || 1.0))
    }

    // Animation speed and reduced motion (item_114), same wiring; MotionLogic
    // clamps the scale, so a hand-edited config.json cannot stall the shell.
    Binding {
        target: Commons.Appearance
        property: "animScale"
        value: Number(Persistence.Config.get("appearance.animScale"))
    }
    Binding {
        target: Commons.Appearance
        property: "reducedMotion"
        value: !!Persistence.Config.get("appearance.reducedMotion")
    }

    // Glass opacity preset (item_139), same wiring.
    Binding {
        target: Commons.Appearance
        property: "glassPreset"
        value: Persistence.Config.get("appearance.glass")   // "" = table default
    }
    // Coverage-weighted blur (patched scenefx): "auto" follows the package's
    // marker file; "on"/"off" force it (headless renders, a manual install).
    Binding {
        target: Commons.Appearance
        property: "coverageBlurMode"
        value: Persistence.Config.get("appearance.coverageBlur")
    }
    // Blur-mode compensation preset (glass-presets.json blurTunes), same wiring.
    Binding {
        target: Commons.Appearance
        property: "blurTuneSetting"
        value: Persistence.Config.get("appearance.blurTune")
    }
    // What layer blur shows over a window (item_116), same wiring.
    Binding {
        target: Commons.Appearance
        property: "glassBlur"
        value: Persistence.Config.get("appearance.glassBlur")
    }

    // Drive the active theme pack (adr_027 Layer A) from the persisted setting,
    // same reason/wiring as flatMode. Empty string = base look (no token overlay).
    // activePackDir is resolved via PackRegistry here (Commons can't import a
    // Service); the binding re-evaluates when discovery finishes (packs changes).
    Binding {
        target: Commons.Appearance
        property: "activePack"
        value: Persistence.Config.get("appearance.activePack", "")
    }
    Binding {
        target: Commons.Appearance
        property: "activePackDir"
        value: ShellServices.PackRegistry.dirFor(Persistence.Config.get("appearance.activePack", ""))
    }
    // Component style-delegate ids for the active pack (adr_027 Layer C),
    // minShellVersion-gated in PackRegistry. Empty ⇒ base visuals everywhere.
    Binding {
        target: Commons.Appearance
        property: "activePackStyles"
        value: ShellServices.PackRegistry.stylesCompatible(
                   Persistence.Config.get("appearance.activePack", ""),
                   Commons.Appearance.shellVersion)
    }
    // Feed the running shell version to ModuleRegistry so it can gate plugins
    // whose minShellVersion the shell doesn't satisfy (Plugins pane + placement).
    Binding {
        target: ShellServices.ModuleRegistry
        property: "shellVersion"
        value: Commons.Appearance.shellVersion
    }
    // Pack-scoped settings (adr_027 Layer D): the active pack's Config object
    // { "<dotted token path>": value }, overriding matching pack token paths.
    Binding {
        target: Commons.Appearance
        property: "packSettings"
        value: {
            var id = Persistence.Config.get("appearance.activePack", "")
            return id ? Persistence.Config.get("packs." + id, ({})) : ({})
        }
    }

    // Apply the active pack's window decoration to the compositor (adr_027 — the
    // theme reaching the real windows: corner radius + border). Fires when the
    // pack (re)loads or changes; MangoWC.applyWindowDecor is idempotent (only
    // seds + reloads mango when a value actually differs), so no-op cases —
    // including every base-look startup — cost nothing. No `window` block ⇒ base
    // decoration (radius 12, border 2), so switching back to base restores it.
    Item {
        id: _winDecor
        function apply() {
            var w  = Commons.Appearance.packWindow
            var r  = (w && w.cornerRadius !== undefined) ? w.cornerRadius : 12
            var bp = (w && w.borderWidth  !== undefined) ? w.borderWidth  : 2
            CompositorServices.CompositorService.applyWindowDecor(r, bp)
        }
        Component.onCompleted: apply()
        Connections {
            target: Commons.Appearance
            function on_PackDataChanged()   { _winDecor.apply() }
            function onActivePackChanged()  { _winDecor.apply() }
            function onPackSettingsChanged() { _winDecor.apply() }   // window.* pack settings
        }
    }

    // ── IPC handlers ───────────────────────────────────────────────────────────

    IpcHandler {
        target: "theme"
        function reload() { Commons.Appearance.reload() }
    }

    // Presentation mode (item_187): runs presentation-mode.sh; state follows its file.
    IpcHandler {
        target: "presentation"
        function toggle() { SystemServices.Presentation.toggle() }
        function on()     { SystemServices.Presentation.setActive(true) }
        function off()    { SystemServices.Presentation.setActive(false) }
        function status(): string { return SystemServices.Presentation.active ? "on" : "off" }
    }

    IpcHandler {
        target: "notifications"
        function toggle() {
            if (ShellServices.ShellState.isOpenAnywhere("nc")) {
                ShellServices.ShellState.closeAllAcross()
            } else {
                ShellServices.ShellState.openGlobal("nc")
                SystemServices.Notifications.unreadCount = 0
            }
        }
        function open() {
            ShellServices.ShellState.openGlobal("nc")
            SystemServices.Notifications.unreadCount = 0
        }
        function close() { ShellServices.ShellState.closeAllAcross() }
    }

    IpcHandler {
        target: "launcher"
        function toggle() { ShellServices.ShellState.toggleGlobal("launcher") }
        function open()   { ShellServices.ShellState.openGlobal("launcher")  }
        function close()  { ShellServices.ShellState.closeAllAcross()        }
        // Open with the search box pre-filled: `ipc call launcher search "fire"`.
        function search(text: string) {
            Commons.State.launcherQuery = text
            ShellServices.ShellState.openGlobal("launcher")
        }
    }

    IpcHandler {
        target: "settings"
        function toggle()               { ShellServices.ShellState.toggleGlobal("settings") }
        function open()                 { ShellServices.ShellState.openGlobal("settings")  }
        function close()                { ShellServices.ShellState.closeAllAcross()         }
        function openPane(pane: string) { Commons.State.settingsOpenPane = pane; ShellServices.ShellState.openGlobal("settings") }
        // Open Settings on one setting and reveal it (search index key, e.g. "clock.format").
        function focus(key: string): bool {
            if (!Stg.PaneRegistry.focusSetting(key)) return false
            ShellServices.ShellState.openGlobal("settings")
            return true
        }
    }

    IpcHandler {
        target: "dashboard"
        function toggle()   { ShellServices.ShellState.toggleGlobal("dashboard") }
        function open()     { ShellServices.ShellState.openGlobal("dashboard")  }
        function close()    { ShellServices.ShellState.closeAllAcross()         }
        // Auto-show on login. Opens like open() and stays until dismissed
        // (Esc / click-out) — no auto-dismiss timer.
        function openAuto() { ShellServices.ShellState.openGlobal("dashboard")  }
    }

    // Screensaver engine (docs/SCREENSAVER_API.md). preview shows one source without
    // saving it; false = no such source. status returns JSON.
    IpcHandler {
        target: "screensaver"
        function start()                       { ShellServices.Screensaver.start() }
        function stop()                        { ShellServices.Screensaver.stop()  }
        function preview(source: string): bool { return ShellServices.Screensaver.preview(source) }
        function status(): string              { return ShellServices.Screensaver.status() }
    }

    // Manual force-hide of the sides (bar/strips) — on top of the automatic
    // hide-in-fullscreen. Toggle via Super+Shift+H (item_015).
    IpcHandler {
        target: "sides"
        function toggleHidden() { ShellServices.ShellState.toggleSidesHidden()      }
        function hide()         { ShellServices.ShellState.sidesForceHidden = true   }
        function show()         { ShellServices.ShellState.sidesForceHidden = false  }
    }

    IpcHandler {
        target: "wallpaper"
        function toggle() { ShellServices.ShellState.toggleGlobal("wallpaper") }
        function open()   { ShellServices.ShellState.openGlobal("wallpaper")  }
        function close()  { ShellServices.ShellState.closeAllAcross()         }
        // Who chooses the wallpaper: mode | fixed | plugin:<id> (docs/WALLPAPER_API.md).
        function source(id: string): bool { return ThemeServices.Wallpapers.setSource(id) }
        function status(): string         { return ThemeServices.Wallpapers.status() }
    }

    // Keyboard panel tab toggle (kept outside the IpcHandler: every function
    // there is parsed as an IPC call, and untyped arguments are refused).
    function _keyboardTab(t) {
        if (Commons.State.keyboardTab === t) ShellServices.ShellState.toggleGlobal("keybinds")
        else { Commons.State.keyboardTab = t; ShellServices.ShellState.openGlobal("keybinds") }
    }

    // Any panel by id, plugins included: `ipc call panel toggle plugin:notes`.
    IpcHandler {
        target: "panel"
        function toggle(id: string) { ShellServices.ShellState.toggleGlobal(id) }
        function open(id: string)   { ShellServices.ShellState.openGlobal(id)  }
        function close()            { ShellServices.ShellState.closeAllAcross() }
    }

    // Storage panel (item_184): the disk-alert notice's Open action calls this.
    IpcHandler {
        target: "storage"
        function open()   { ShellServices.ShellState.openGlobal("storage")   }
        function toggle() { ShellServices.ShellState.toggleGlobal("storage") }
    }

    // Hover/click popups without a pointer (headless renders, item_116).
    IpcHandler {
        target: "popup"
        function open(name: string) { Commons.State.popupProbe = name }
        function close()            { Commons.State.popupProbe = "" }
    }

    IpcHandler {
        // The Keyboard panel. toggle() / characters() open it on the Shortcuts /
        // Characters tab; on the other tab they switch, on the same tab they close.
        target: "keybinds"
        function toggle()     { shell._keyboardTab("shortcuts") }
        function characters() { shell._keyboardTab("characters") }
        function open()       { ShellServices.ShellState.openGlobal("keybinds") }
        function close()      { ShellServices.ShellState.closeAllAcross() }
    }

    IpcHandler {
        target: "media"
        function toggle() { ShellServices.ShellState.toggleGlobal("media") }
        function open()   { ShellServices.ShellState.openGlobal("media")  }
        function close()  { ShellServices.ShellState.closeAllAcross()     }
    }

    // Tiling-layout picker (Super+Shift+T). Visual alternative to the Super+T cycle.
    IpcHandler {
        target: "layout"
        function toggle() { ShellServices.ShellState.toggleGlobal("layout") }
        function open()   { ShellServices.ShellState.openGlobal("layout")  }
        function close()  { ShellServices.ShellState.closeAllAcross()      }
    }

    // Sprint 21 — visual builder edit mode (Super+Shift+E). Closes any open
    // panel when entering so the editor has the surface to itself.
    IpcHandler {
        target: "editmode"
        function toggle() { shell._setEditMode(!Commons.State.editMode) }
        function open()   { shell._setEditMode(true)  }
        function close()  { shell._setEditMode(false) }
    }

    function _setEditMode(on) {
        if (on) ShellServices.ShellState.closeAllAcross()
        Commons.State.editMode = on
    }

    // Settings is now a ShellState panel (Sprint 24), so single-open exclusion
    // is handled by ShellState itself — the old settings↔panels mutual-exclusion
    // Connections were removed.

    // ── Toast queue ────────────────────────────────────────────────────────────
    // One toast window per screen (toastVariants below), each with its own
    // ListModel. A new toast joins the window on the focused output and stays
    // there; toasts already showing never move to another screen. ListModel, not
    // a reassigned JS array: a Repeater over a replaced array re-creates every
    // delegate on each arrival or dismiss, which restarted every other toast's
    // timeout (in a burst, toasts never expired). Rows carry a stable uid so a
    // toast removes itself by identity, not by a delegate index that has shifted.
    property int _toastUid: 0

    Connections {
        target: SystemServices.Notifications
        function onArrived(notification) {
            if (SystemServices.Notifications.dndEnabled) return
            // Presentation mode (item_187): no popups while presenting; the
            // notification still lands in the centre, and DND is left as set.
            if (SystemServices.Presentation.active) return
            var urgency = notification.urgency || 0
            // Settings → Notifications "Show when fullscreen": off by default, so a
            // fullscreen app on the focused output is not covered. Critical
            // notifications always show.
            var comp = CompositorServices.CompositorService
            if (urgency !== 2
                    && !Persistence.Config.get("notifications.showOnFullscreen")
                    && comp.isFullscreen(comp.focusedOutput))
                return
            var wins = toastVariants.instances
            if (wins.length === 0) return
            var win = wins[0]  // focused output unknown: the first screen
            for (var i = 0; i < wins.length; i++)
                if (wins[i].screen && wins[i].screen.name === comp.focusedOutput) win = wins[i]
            win.toasts.append({
                uid:           ++shell._toastUid,
                appIcon:       notification.appIcon       || "",
                appName:       notification.appName       || "",
                summary:       notification.summary       || "",
                body:          notification.body          || "",
                urgency:       urgency,
                expireTimeout: notification.expireTimeout || -1
            })
            // "Max Visible Toasts" (per screen): drop the oldest beyond the limit.
            var max = Math.max(1, Math.round(Persistence.Config.get("notifications.maxToasts")))
            while (win.toasts.count > max) win.toasts.remove(0)
        }
    }

    // ── OSD — one per screen ──────────────────────────────────────────────────
    Variants {
        id: osdVariants
        model: Quickshell.screens
        delegate: Osd {
            required property var modelData
            screen: modelData
            screenName: modelData.name
        }
    }

    // Live wallpaper host (item_146): mapped only while the active wallpaper source
    // draws a surface.
    Variants {
        model: Quickshell.screens
        delegate: WallpaperSurface {
            required property var modelData
            screen: modelData
        }
    }

    // Screensaver host (item_162): one fullscreen surface per screen, mapped only
    // while the screensaver runs.
    Variants {
        model: Quickshell.screens
        delegate: ScreensaverSurface {
            required property var modelData
            screen: modelData
        }
    }

    // Display-change confirmation (item_135): one centred card per screen while
    // Hardware.Displays awaits Keep / Revert after a risky change.
    Variants {
        model: Quickshell.screens
        delegate: DisplayConfirm {
            required property var modelData
            screen: modelData
        }
    }

    function _osdShow(type) {
        var items = osdVariants.instances
        for (var i = 0; i < items.length; i++)
            items[i].show(type)
    }

    // The OSD follows state (item_120): a volume, mute or brightness change from
    // any source shows it, not only the keybinds' `ipc call osd`. OsdLogic keeps
    // startup reads and default-sink switches silent. Last values are kept here
    // (not bound), and the sink identity is re-checked on every change, so the
    // order in which the Audio signals arrive does not matter.
    QtObject {
        id: _osdFollow
        readonly property double armedAt: Date.now()
        property double sinkChangedAt: Date.now()
        property string sink: ""
        property bool   bound: false
        property int    volume: 0
        property bool   muted: false
        property int    brightness: 0

        function _checkSink() {
            var a = MediaServices.Audio
            if (a.defaultSink !== sink || a.sinkBound !== bound) {
                sink = a.defaultSink
                bound = a.sinkBound
                sinkChangedAt = Date.now()
            }
        }
        function changed(kind, prev, next) {
            if (kind !== "brightness") _checkSink()
            if (kind !== "brightness" && !bound) return
            var type = OsdLogic.trigger(kind, prev, next,
                { now: Date.now(), armedAt: armedAt, sinkChangedAt: sinkChangedAt })
            if (type !== "") shell._osdShow(type)
        }
        Component.onCompleted: {
            _checkSink()
            volume = MediaServices.Audio.volume
            muted = MediaServices.Audio.muted
            brightness = HardwareServices.Brightness.percent
        }
    }
    Connections {
        target: MediaServices.Audio
        function onDefaultSinkChanged() { _osdFollow._checkSink() }
        function onSinkBoundChanged()   { _osdFollow._checkSink() }
        function onVolumeChanged() {
            var v = MediaServices.Audio.volume
            _osdFollow.changed("volume", _osdFollow.volume, v)
            _osdFollow.volume = v
        }
        function onMutedChanged() {
            var m = MediaServices.Audio.muted
            _osdFollow.changed("muted", _osdFollow.muted, m)
            _osdFollow.muted = m
        }
    }
    Connections {
        target: HardwareServices.Brightness
        function onPercentChanged() {
            var p = HardwareServices.Brightness.percent
            _osdFollow.changed("brightness", _osdFollow.brightness, p)
            _osdFollow.brightness = p
        }
    }

    IpcHandler {
        target: "osd"
        function volume()     { shell._osdShow("volume") }
        function brightness() { shell._osdShow("brightness") }
    }

    // Full-screen overlay per monitor — hosts the 4 sides (bar/strip/none),
    // the frame background, and panels (NC/Launcher/Dashboard/Wallpaper/
    // Settings) as siblings in one coordinate space.
    Shell.ShellSurface  {}

    // Thin compositor-exclusion windows, one per active side per monitor.
    // exclusiveZone = sideSize + outerGap.
    Shell.ShellExclusions {}

    // ── Toast layer — one window per screen ───────────────────────────────────
    Variants {
        id: toastVariants
        model: Quickshell.screens
        delegate: PanelWindow {
            id: toastWindow
            required property var modelData
            screen: modelData
            property ListModel toasts: ListModel {}

            function removeToast(uid) {
                for (var i = 0; i < toasts.count; i++) {
                    if (toasts.get(i).uid === uid) { toasts.remove(i); return }
                }
            }

            visible: toasts.count > 0
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "quickshell:toasts"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

            anchors { top: true; right: true }
            // _pad of room on each side so the toast cards' drop shadow can bleed
            // instead of being clipped hard by the layer-surface edge. Under layer
            // blur there is no shadow, and the window hugs the toasts: mango blurs
            // the whole window when it loses the transparency mask on a re-map (adr_035).
            readonly property int _pad: Commons.Appearance.outerShadows ? 24 : 0
            margins.top:   Commons.Appearance.bar.marginTop + Commons.Appearance.bar.height + 16 - _pad
            margins.right: Commons.Appearance.spacing.s6 - _pad
            implicitWidth:  316 + 2 * _pad
            implicitHeight: toastStack.implicitHeight + 2 * _pad
            color: "transparent"

            Column {
                id: toastStack
                x: toastWindow._pad
                y: toastWindow._pad
                width: 316
                spacing: Commons.Appearance.spacing.s2

                Repeater {
                    model: toastWindow.toasts
                    delegate: Item {
                        id: toastSlot
                        required property var model
                        required property int uid
                        width: 316
                        height: _toast.height

                        NotifToast {
                            id: _toast
                            width: 316
                            notification: toastSlot.model
                            onDismissClicked: toastWindow.removeToast(toastSlot.uid)
                            onTimedOut:       toastWindow.removeToast(toastSlot.uid)
                        }
                    }
                }
            }
        }
    }

}
