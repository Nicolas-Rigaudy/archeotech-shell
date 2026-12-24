import QtQuick

// The name across the screen on a dot matrix. Its zero is the eclipse.
Piece {
    id: root
    shader: "field"; kind: 2; code: "N-05"; chrome: false
    word: wordTex
    readonly property real fit: 1700 * u / Math.max(1, line.implicitWidth)
    zero: Qt.vector4d((line.x + line.width / 2 + (gap.x + gap.width / 2 - line.width / 2) * fit - width / 2) / height,
                      0.5 - (line.y + line.height / 2 + (capMid - line.height / 2) * fit) / height, gap.width / 2 * fit / height, 0)
    readonly property real capMid: a.baselineOffset - capH.tightBoundingRect.height / 2
    Item {
        id: wordItem
        anchors.fill: parent
        visible: false
        Row {
            id: line
            anchors.horizontalCenter: parent.horizontalCenter
            y: 510 * root.u - height / 2
            scale: root.fit
            Big { id: a; skin: root.skin; size: 640 * root.u; text: "CR-"; color: "white"; font.capitalization: Font.MixedCase }
            Item { id: gap; width: capH.tightBoundingRect.height * 1.12; height: 1 }
            Big { skin: root.skin; size: 640 * root.u; text: "W"; color: "white"; font.capitalization: Font.MixedCase }
        }
    }
    TextMetrics { id: capH; font: a.font; text: "H" }
    ShaderEffectSource { id: wordTex; sourceItem: wordItem; anchors.fill: parent; visible: false }
    JobRow { skin: root.skin; u: root.u }
}
