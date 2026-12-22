import QtQuick

// Example screensaver card (docs/SCREENSAVER_API.md): time and date on a plain
// panel. In overlay mode the engine sizes it to its implicit size and places it;
// in take-over mode it gets the whole output.
Item {
    id: root
    property var    appearance
    property string mode: "overlay"
    readonly property var _a: appearance

    implicitWidth:  col.implicitWidth  + (_a ? 2 * _a.spacing.s6 : 48)
    implicitHeight: col.implicitHeight + (_a ? 2 * _a.spacing.s5 : 40)

    property date _now: new Date()
    Timer {
        interval: 1000; running: true; repeat: true
        onTriggered: root._now = new Date()
    }

    Rectangle {
        anchors.fill: parent
        visible: root.mode === "overlay"
        radius: root._a ? root._a.radius.lg : 12
        color: root._a ? root._a.colors.base : "#1e1e2e"
    }

    Column {
        id: col
        anchors.centerIn: parent
        spacing: root._a ? root._a.spacing.s1 : 4
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: Qt.formatTime(root._now, "HH:mm")
            color: root._a ? root._a.colors.textPrimary : "#cdd6f4"
            font.family: root._a ? root._a.font.family : "sans-serif"
            font.pixelSize: root._a ? root._a.font.sizeDisplay : 48
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: root._now.toLocaleDateString(Qt.locale(), "dddd d MMMM")
            color: root._a ? root._a.colors.textSecondary : "#a6adc8"
            font.family: root._a ? root._a.font.family : "sans-serif"
            font.pixelSize: root._a ? root._a.font.sizeBase : 13
        }
    }
}
