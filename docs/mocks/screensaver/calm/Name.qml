import QtQuick
import "../../../../Commons" as Commons
import "../centre/Sample.js" as Sample

// The name in quiet dots. Its zero is the eclipse.
Calm {
    id: root
    kind: 2
    word: tex
    readonly property real cap: 300 * u
    readonly property real cy: 540 * u
    zero: Qt.vector4d((row.x + gap.x + gap.width / 2 - width / 2) / u, (cy - height / 2) / u, cap / 2 / u, 0)
    component Glyphs: Text { color: "white"; font { family: Commons.Appearance.font.family; weight: Commons.Appearance.font.weightSemibold; pixelSize: root.cap / 0.714 } }   // Noto Sans cap height
    Item {
        id: art
        anchors.fill: parent; visible: false
        Row {
            id: row
            x: (root.width - width) / 2
            y: root.cy + root.cap / 2 - first.baselineOffset
            Glyphs { id: first; text: "CR-" }
            Item { id: gap; width: root.cap * 1.16; height: 1 }
            Glyphs { text: "W" }
        }
    }
    ShaderEffectSource { id: tex; sourceItem: art; visible: false }
    Repeater {
        model: Sample.jobs
        Job {
            required property int index
            required property var modelData
            job: modelData; k: root.k; centred: true
            width: 432 * root.u
            x: root.width / 2 + (index - 2) * width; y: 968 * root.u
        }
    }
}
