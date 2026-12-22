pragma ComponentBehavior: Bound
import QtQuick

// Test source for the screensaver engine (item_162): colour bars, the output
// name and whether motion is allowed, so a render shows what was injected.
Item {
    id: root
    property var    appearance
    property var    config: ({})
    property bool   animate: true
    property string screenName: ""

    Row {
        anchors.fill: parent
        Repeater {
            model: ["#7a2e2e", "#7a6a2e", "#2e7a3f", "#2e6a7a", "#3a2e7a", "#7a2e6a"]
            Rectangle {
                required property string modelData
                width: root.width / 6; height: root.height; color: modelData
            }
        }
    }
    Text {
        x: 40; y: 40
        text: (root.config.label || "?") + " " + root.screenName + " animate=" + root.animate
              + " tokens=" + !!root.appearance
        color: "white"
        font.pixelSize: 28
    }
    Rectangle {
        y: root.height - 120
        width: 80; height: 80; color: "white"
        NumberAnimation on x {
            running: root.animate
            from: 0; to: 1000; duration: 4000; loops: Animation.Infinite
        }
    }
}
