import QtQuick
import QtQuick.Effects
import "Sample.js" as Sample

// The name on the horizon, lit by the aurora, over a lake. One shore light per job.
Piece {
    id: root
    shader: "horizon"
    word: wordTex
    soft: softTex
    Item {
        id: wordItem
        anchors.fill: parent
        visible: false
        layer.enabled: true
        Big {
            id: w
            anchors.horizontalCenter: parent.horizontalCenter
            y: root.height * 0.665 - baselineOffset + 6 * root.u
            text: "CR-0W"; font.weight: Font.Black; color: "white"
            font.pixelSize: 760 * root.u
            // Fills the width whatever face the theme brings.
            transform: Scale { origin.x: w.width / 2; origin.y: w.baselineOffset
                xScale: Math.min(1.25, root.width * 0.90 / w.width); yScale: 1 }
        }
    }
    MultiEffect { id: softItem; anchors.fill: parent; source: wordItem; visible: false; blurEnabled: true; blur: 1; blurMax: 64; blurMultiplier: 1.5; layer.enabled: true; autoPaddingEnabled: false }
    ShaderEffectSource { id: wordTex; sourceItem: wordItem; anchors.fill: parent; visible: false }
    ShaderEffectSource { id: softTex; sourceItem: softItem; anchors.fill: parent; visible: false }

    Repeater {
        model: Sample.jobs.map(j => ({ a: j.name, b: j.time })).concat([{ a: "1 question for you", b: "ledger" }])
        Column {
            id: col
            required property var modelData
            required property int index
            width: 450 * root.u
            x: root.width * (0.14 + 0.24 * index) - width / 2
            y: 1010 * root.u
            Big { width: parent.width; horizontalAlignment: Text.AlignHCenter; text: col.modelData.a; font.pixelSize: 38 * root.u }
            Small { width: parent.width; horizontalAlignment: Text.AlignHCenter; text: col.modelData.b; font.pixelSize: 30 * root.u; color: root.c.textSecondary }
        }
    }
    Small { anchors.horizontalCenter: parent.horizontalCenter; y: 60 * root.u; text: "3 jobs running"; font.pixelSize: 60 * root.u; font.weight: Font.DemiBold }
}
