import QtQuick
import QtQuick.Layouts
import "../../../Commons" as Commons
import "../../../Commons/Primitives"
import "Sources.js" as Sources

// Option B: gallery of tiles; the picked tile itself plays, the others are still.
ColumnLayout {
    property string current: "aurora"
    spacing: Commons.Appearance.spacing.s3
    GridLayout {
        id: grid
        Layout.fillWidth: true
        columns: 3
        columnSpacing: Commons.Appearance.spacing.s3
        rowSpacing: Commons.Appearance.spacing.s3
        Repeater {
            model: Sources.list
            ColumnLayout {
                id: tile
                required property var modelData
                readonly property bool on: modelData.id === current
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                spacing: 5
                SourceView { Layout.fillWidth: true; Layout.preferredHeight: width * 10 / 16; source: tile.modelData.id
                             live: tile.on; picked: tile.on; radius: Commons.Appearance.radius.base }
                RowLayout {
                    Layout.fillWidth: true
                    Label { Layout.fillWidth: true; text: tile.modelData.name; font.pixelSize: Commons.Appearance.font.sizeBase; font.weight: tile.on ? Font.Medium : Font.Normal }
                    Label { sub: true; text: tile.on ? "󰄬 picked" : tile.modelData.kind; font.pixelSize: Commons.Appearance.font.size2xs
                            color: tile.on ? Commons.Appearance.colors.accent : Commons.Appearance.colors.textSecondary }
                }
            }
        }
    }
    GlassButton { text: "Try it full screen" }
}
