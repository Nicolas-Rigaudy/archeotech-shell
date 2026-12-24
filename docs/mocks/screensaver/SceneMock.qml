import QtQuick
import Quickshell
import Quickshell.Wayland
import "centre"   // static, or Quickshell does not see the folder

// A source running full screen.
PanelWindow {
    id: win
    property string source: "aurora"
    property string theme: "modern"
    readonly property var pieces: ({ wings: "Wings", eclipse: "Eclipse", table: "Table", watch: "Watch", plate: "Plate", pair: "Pair" })
    WlrLayershell.layer: WlrLayer.Bottom
    exclusionMode: ExclusionMode.Ignore
    anchors { top: true; bottom: true; left: true; right: true }
    color: "black"
    Loader {
        anchors.fill: parent
        readonly property bool family: win.source in win.pieces
        Component.onCompleted: setSource(Qt.resolvedUrl((family ? "centre/" + win.pieces[win.source] : "scenes/" + ({ aurora: "Aurora", orbit: "Orbit", glance: "Glance" })[win.source]) + ".qml"),
                                         family ? { theme: win.theme, running: false } : {})
    }
    Component { Wings {} }
}
