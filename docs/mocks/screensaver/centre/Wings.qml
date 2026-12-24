import QtQuick
import "Sample.js" as Sample

// The crow itself, wings across the whole screen.
Piece {
    id: root
    shader: "wings"
    Big {
        id: head
        anchors.horizontalCenter: parent.horizontalCenter
        y: 868 * root.u
        text: "3 jobs in flight"; font.pixelSize: 112 * root.u
    }
    Row {
        anchors.horizontalCenter: parent.horizontalCenter
        y: 1022 * root.u
        spacing: 64 * root.u
        Repeater {
            model: Sample.jobs
            Small { required property var modelData; text: modelData.name; font.pixelSize: 34 * root.u }
        }
    }
    Row {
        anchors.horizontalCenter: parent.horizontalCenter
        y: 1092 * root.u
        spacing: 18 * root.u
        Rectangle { width: 18 * root.u; height: width; radius: width / 2; color: root.c.peach; anchors.verticalCenter: parent.verticalCenter }
        Small { text: "1 question for you"; font.pixelSize: 34 * root.u; font.weight: Font.DemiBold }
    }
}
