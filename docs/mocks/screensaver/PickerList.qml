import QtQuick
import QtQuick.Layouts
import "../../../Commons" as Commons
import "../../../Commons/Primitives"
import "Sources.js" as Sources

// Option A: list with thumbnails on the left, live preview beside it.
RowLayout {
    property string current: "aurora"
    readonly property var cur: Sources.list.find(s => s.id === current)
    spacing: Commons.Appearance.spacing.s4
    Column {
        Layout.preferredWidth: 224
        Layout.alignment: Qt.AlignTop
        Repeater {
            model: Sources.list
            Rectangle {
                id: row
                required property var modelData
                readonly property bool on: modelData.id === current
                width: 224; height: 40; radius: Commons.Appearance.radius.base
                color: on ? Commons.Appearance.colors.accentAlpha : "transparent"
                SourceView { id: th; x: 5; anchors.verticalCenter: parent.verticalCenter; width: 48; height: 30; radius: 4; source: row.modelData.id }
                Label { anchors { left: th.right; leftMargin: 10; right: kind.left; rightMargin: 6; verticalCenter: parent.verticalCenter }
                        text: row.modelData.name; font.pixelSize: Commons.Appearance.font.sizeBase
                        font.weight: row.on ? Font.Medium : Font.Normal }
                Label { id: kind; sub: true; anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
                        text: row.modelData.kind; font.pixelSize: Commons.Appearance.font.size2xs }
            }
        }
    }
    ColumnLayout {
        Layout.fillWidth: true
        Layout.alignment: Qt.AlignTop
        spacing: Commons.Appearance.spacing.s2
        SourceView { Layout.fillWidth: true; Layout.preferredHeight: width * 10 / 16; source: current; live: true; radius: Commons.Appearance.radius.base }
        Label { Layout.topMargin: 4; text: cur.name; font.pixelSize: Commons.Appearance.font.sizeLg; font.weight: Font.Medium }
        Label { sub: true; Layout.fillWidth: true; wrapMode: Text.WordWrap; text: cur.about }
        GlassButton { Layout.topMargin: 4; text: "Try it full screen" }
    }
}
