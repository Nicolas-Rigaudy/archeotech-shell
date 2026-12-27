import QtQuick
import Quickshell
import Quickshell.Wayland
import "calm"   // static, or Quickshell does not see the folder

// A round 4 piece full screen, frozen at a given second.
PanelWindow {
    id: win
    property string source: "table"
    property bool clock: true
    property real at: 40
    readonly property var walls: ["strata", "orbit", "eclipse", "dots"]
    WlrLayershell.layer: WlrLayer.Bottom
    exclusionMode: ExclusionMode.Ignore
    anchors { top: true; bottom: true; left: true; right: true }
    color: "black"
    Loader {
        anchors.fill: parent
        sourceComponent: ({ table: table, watch: watch, name: name })[win.source] ?? wall
    }
    Component { id: table; Table { running: false; t: win.at } }
    Component { id: watch; Watch { running: false; t: win.at } }
    Component { id: name; Name { running: false; t: win.at } }
    Component { id: wall; Calm { running: false; t: win.at; clock: win.clock; kind: 3 + win.walls.indexOf(win.source) } }
}
