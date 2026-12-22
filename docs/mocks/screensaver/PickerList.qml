import QtQuick
import QtQuick.Layouts
import "../../../Commons" as Commons
import "../../../Commons/Primitives"
import "Sources.js" as Sources

// Option A: list with thumbnails. The live preview sits beside it, above it, or
// plays on the desktop behind the panel; without a side column the list folds
// into two columns.
GridLayout {
    id: root
    property string current: "aurora"
    property string preview: "beside"    // beside | above | desktop
    readonly property bool beside: preview === "beside"
    readonly property var cur: Sources.list.find(s => s.id === current)
    columns: beside ? 2 : 1
    columnSpacing: Commons.Appearance.spacing.s4
    rowSpacing: Commons.Appearance.spacing.s3

    SourceView {
        visible: root.preview === "above"
        Layout.fillWidth: true
        Layout.preferredHeight: width * 10 / 16
        source: root.current; live: true; radius: Commons.Appearance.radius.base
    }
    RowLayout {
        visible: !root.beside
        Layout.fillWidth: true
        spacing: Commons.Appearance.spacing.s3
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 2
            Label { text: root.cur.name; font.pixelSize: Commons.Appearance.font.sizeLg; font.weight: Font.Medium }
            Label { sub: true; Layout.fillWidth: true; wrapMode: Text.WordWrap
                    text: root.preview === "desktop" ? "Playing on the desktop behind this panel." : root.cur.about }
        }
        GlassButton { visible: root.preview === "desktop"; text: "Stop preview" }
        GlassButton { text: "Try it full screen" }
    }
    Grid {
        id: rows
        readonly property real rowWidth: root.beside ? 224 : (root.width - columnSpacing) / 2
        Layout.preferredWidth: root.beside ? 224 : -1
        Layout.fillWidth: !root.beside
        Layout.alignment: Qt.AlignTop
        columns: root.beside ? 1 : 2
        columnSpacing: root.beside ? 0 : Commons.Appearance.spacing.s3
        Repeater {
            model: Sources.list
            Rectangle {
                id: row
                required property var modelData
                readonly property bool on: modelData.id === root.current
                width: rows.rowWidth; height: 40; radius: Commons.Appearance.radius.base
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
        visible: root.beside
        Layout.fillWidth: true
        Layout.alignment: Qt.AlignTop
        spacing: Commons.Appearance.spacing.s2
        SourceView { Layout.fillWidth: true; Layout.preferredHeight: width * 10 / 16; source: root.current; live: root.beside; radius: Commons.Appearance.radius.base }
        Label { Layout.topMargin: 4; text: root.cur.name; font.pixelSize: Commons.Appearance.font.sizeLg; font.weight: Font.Medium }
        Label { sub: true; Layout.fillWidth: true; wrapMode: Text.WordWrap; text: root.cur.about }
        GlassButton { Layout.topMargin: 4; text: "Try it full screen" }
    }
}
