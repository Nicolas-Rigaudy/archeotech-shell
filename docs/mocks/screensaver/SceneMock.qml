import QtQuick
import Quickshell
import Quickshell.Wayland
import "centre"   // static, or Quickshell does not see the folder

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
        source: Qt.resolvedUrl(({ aurora: "scenes/Aurora", orbit: "scenes/Orbit", glance: "scenes/Glance",
                                  wings: "centre/Wings", eclipse: "centre/Eclipse", horizon: "centre/Horizon" })[win.source] + ".qml")
    }
    Component { Wings {} }
}
