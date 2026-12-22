import QtQuick
import Quickshell
import Quickshell.Wayland

// A source running full screen.
PanelWindow {
    id: win
    property string source: "aurora"
    WlrLayershell.layer: WlrLayer.Bottom
    exclusionMode: ExclusionMode.Ignore
    anchors { top: true; bottom: true; left: true; right: true }
    color: "black"
    Loader {
        anchors.fill: parent
        source: Qt.resolvedUrl("scenes/" + ({ aurora: "Aurora", orbit: "Orbit", glance: "Glance" })[win.source] + ".qml")
    }
}
