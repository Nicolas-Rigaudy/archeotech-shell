import QtQuick
import QtQuick.Layouts
import "../../../Commons" as Commons
import "../../../Commons/Primitives"
import "../../../Modules/Settings/Widgets"
import "Sources.js" as Sources

// Option C: one large live preview, with a dropdown and arrows under it.
ColumnLayout {
    property string current: "aurora"
    readonly property var cur: Sources.list.find(s => s.id === current)
    spacing: Commons.Appearance.spacing.s2
    SourceView { Layout.fillWidth: true; Layout.preferredHeight: width * 10 / 16; source: current; live: true; radius: Commons.Appearance.radius.base }
    RowLayout {
        Layout.fillWidth: true
        spacing: Commons.Appearance.spacing.s2
        DropdownRow {
            label: cur.name
            description: cur.about
            fieldWidth: 150
            options: Sources.list.map(s => ({ value: s.id, label: s.name }))
            currentValue: current
        }
        GlassButton { text: "󰅁"; hpad: 10 }
        GlassButton { text: "󰅂"; hpad: 10 }
        GlassButton { text: "Try it full screen" }
    }
}
