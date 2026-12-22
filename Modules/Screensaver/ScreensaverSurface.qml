pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Wayland
import "../../Commons" as Commons
import "../../Services/Shell" as ShellServices
import "../../Services/Shell/ScreensaverLogic.js" as Logic

// Fullscreen screensaver host (item_162), one per output (shell.qml Variants).
// Black, then the source, then the card, then an input layer that ends the
// screensaver on any key, click, wheel or pointer move. Sources and cards never
// receive input. The window exists only while something is drawn.
PanelWindow {
    id: win

    readonly property var _s: ShellServices.Screensaver
    readonly property string _screenName: screen ? screen.name : ""

    visible: _s.active || stage.opacity > 0
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell:screensaver"
    // Released as soon as the screensaver ends, not after the fade: the compositor
    // then gives the keyboard back to the window that had it.
    WlrLayershell.keyboardFocus: _s.active ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"

    // The desktop is usable during the fade-out.
    mask: Region { item: inputLayer }

    // Mounts one module entry and hands it the contract properties it declares.
    component ModuleSlot: Loader {
        id: slot
        required property string moduleId
        property string mode: ""
        readonly property var values: ({
            "appearance": Commons.Appearance,
            "config":     ShellServices.Screensaver.configFor(moduleId),
            "animate":    ShellServices.Screensaver.animate,
            "screenName": win._screenName,
            "mode":       mode
        })
        function _inject() {
            if (!item) return
            for (const k in values) if (k in item) item[k] = values[k]
        }
        onLoaded: _inject()
        onValuesChanged: _inject()
        onStatusChanged: if (status === Loader.Error)
            console.warn("[Screensaver] failed to load", moduleId)
    }

    Item {
        id: stage
        anchors.fill: parent
        opacity: win._s.active ? 1 : 0
        // Effects token: scaled by the animation setting, kept under reduced motion.
        // Under stock layer blur a fading surface blurs the desktop in one step
        // (adr_035), so it appears at once there.
        Behavior on opacity {
            Commons.Tween { time: Commons.Appearance.glassFades ? Commons.Appearance.anim.effectsSlow : 0 }
        }

        Rectangle { anchors.fill: parent; color: "black" }

        ModuleSlot {
            anchors.fill: parent
            moduleId: win._s.sourceId
            source: win.visible && win._s.cardMode !== "takeover" ? win._s.sourceUrl : ""
        }

        ModuleSlot {
            id: card
            readonly property bool _full: win._s.cardMode === "takeover"
            readonly property var _pos: Logic.cardPos(win._s.cardPlacement, stage.width, stage.height,
                                                      width, height, Commons.Appearance.spacing.s12)
            moduleId: win._s.cardId
            mode: win._s.cardMode
            source: win.visible && win._s.cardMode !== "off" ? win._s.cardUrl : ""
            x: _full ? 0 : _pos.x
            y: _full ? 0 : _pos.y
            width:  _full ? stage.width  : implicitWidth
            height: _full ? stage.height : implicitHeight
        }
    }

    MouseArea {
        id: inputLayer
        width:  win._s.active ? win.width  : 0
        height: win._s.active ? win.height : 0
        focus: true
        hoverEnabled: true
        acceptedButtons: Qt.AllButtons
        cursorShape: Qt.BlankCursor

        // Pointer position when it entered this output; null while it is elsewhere.
        property var _from: null
        Connections {
            target: win._s
            function onActiveChanged() { inputLayer._from = null }
        }
        onEntered: _from = Qt.point(mouseX, mouseY)
        onExited: _from = null
        onPositionChanged: m => {
            if (!_from) _from = Qt.point(m.x, m.y)
            else if (Logic.moved(_from.x, _from.y, m.x, m.y)) win._s.stop()
        }
        onPressed: win._s.stop()
        onWheel: win._s.stop()
        Keys.onPressed: e => { e.accepted = true; win._s.stop() }
    }
}
