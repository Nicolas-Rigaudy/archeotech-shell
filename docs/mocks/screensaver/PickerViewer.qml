import QtQuick
import QtQuick.Layouts
import "../../../Commons" as Commons
import "../../../Commons/Primitives"
import "Sources.js" as Sources

// The owner's pick (24/12): a large viewer, the choices as a gallery grid under
// it, and a button that plays the choice on the desktop.
ColumnLayout {
    id: root
    property string current: "wings"
    readonly property var cur: Sources.list.find(s => s.id === current)
    spacing: Commons.Appearance.spacing.s3
    SourceView {
        Layout.alignment: Qt.AlignHCenter   // the whole 16:10 screen, nothing cropped
        Layout.preferredWidth: 520
        Layout.preferredHeight: 325
        source: root.current; radius: Commons.Appearance.radius.md
    }
    RowLayout {
        Layout.fillWidth: true
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 2
            Label { text: root.cur.name; font.pixelSize: Commons.Appearance.font.sizeXl; font.weight: Font.Medium }
            Label { sub: true; Layout.fillWidth: true; font.pixelSize: Commons.Appearance.font.sizeBase; text: root.cur.about }
        }
        GlassButton { text: "Preview on desktop" }
    }
    GridLayout {
        Layout.fillWidth: true
        columns: 6
        columnSpacing: Commons.Appearance.spacing.s2
        rowSpacing: Commons.Appearance.spacing.s2
        Repeater {
            model: Sources.list
            ColumnLayout {
                id: tile
                required property var modelData
                readonly property bool on: modelData.id === root.current
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                spacing: 4
                SourceView { Layout.fillWidth: true; Layout.preferredHeight: width * 10 / 16; source: tile.modelData.id; picked: tile.on; radius: Commons.Appearance.radius.base }
                Label { Layout.fillWidth: true; horizontalAlignment: Text.AlignHCenter; text: tile.modelData.name; font.pixelSize: Commons.Appearance.font.sizeBase
                        font.weight: tile.on ? Font.DemiBold : Font.Normal }
            }
        }
    }
}
