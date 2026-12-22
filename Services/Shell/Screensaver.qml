pragma Singleton
import QtQuick
import "../../Commons" as Commons
import "../Persistence" as Persistence
import "ScreensaverLogic.js" as Logic

// Screensaver engine state (item_162). Modules/Screensaver/ScreensaverSurface.qml
// draws it on every output; the `screensaver` IPC target in shell.qml drives it.
// Sources and cards are modules: see docs/SCREENSAVER_API.md.
QtObject {
    id: root

    property bool active: false
    property string _preview: ""   // source shown by preview(), never saved

    // "" = plain black.
    readonly property string sourceId: _preview !== "" ? _preview : Persistence.Config.get("screensaver.source")
    readonly property string cardId:   Persistence.Config.get("screensaver.card")
    readonly property string cardPlacement: Logic.placement(Persistence.Config.get("screensaver.cardPlacement"))

    readonly property string sourceUrl: _url(sourceId, "screensaver-source")
    readonly property string cardUrl:   _url(cardId, "screensaver-card")
    readonly property string cardMode:
        Logic.effectiveMode(Persistence.Config.get("screensaver.cardMode"), cardUrl !== "")

    readonly property bool animate: Logic.mayAnimate(Commons.Appearance.animScale, Commons.Appearance.reducedMotion)

    function _usable(id, target) {
        return ModuleRegistry.canLiveIn(id, target)
            && ModuleRegistry.isEnabled(id) && ModuleRegistry.isCompatible(id)
    }
    function _url(id, target) { return _usable(id, target) ? ModuleRegistry.entryUrl(id) : "" }

    // A module's options: its configSchema defaults under the saved values.
    function configFor(id) {
        var m = ModuleRegistry.moduleFor(id)
        return Object.assign({}, WidgetRegistry.schemaDefaults(m ? m.configSchema : null),
                             Persistence.Config.get("screensaver.options")[id] || {})
    }

    function _show(preview) {
        ShellState.closeAllAcross()   // an open panel also claims the keyboard
        _preview = preview
        active = true
    }

    function start() { if (!active) _show("") }
    // _preview stays until the next start, so the fade-out keeps its source;
    // status() then reports the saved one again.
    function stop()  { active = false }

    function preview(id) {
        if (!_usable(id, "screensaver-source")) return false
        _show(id)
        return true
    }

    function status() {
        var src = active ? sourceId : Persistence.Config.get("screensaver.source")
        return JSON.stringify({
            active: active, preview: active && _preview !== "",
            source: _url(src, "screensaver-source") !== "" ? src : "",
            card: cardUrl !== "" ? cardId : "", cardMode: cardMode, cardPlacement: cardPlacement,
            sources: ModuleRegistry.modulesFor(["screensaver-source"]).map(m => m.id),
            cards:   ModuleRegistry.modulesFor(["screensaver-card"]).map(m => m.id)
        })
    }
}
