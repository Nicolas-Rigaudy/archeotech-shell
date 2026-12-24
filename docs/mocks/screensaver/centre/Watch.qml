import QtQuick

// R4-VN keeps watch in front of its radar. Its voice: the signal word first.
Piece {
    id: root
    shader: "field"; kind: 1; code: "R4-VN"
    Bot { piece: root; shot: "raven-watch"; width: 1260 * root.u; x: root.width / 2 - 360 * root.u; y: 140 * root.u }
    Column {
        x: 70 * root.u; y: 655 * root.u; spacing: 2 * root.u
        Big { skin: root.skin; size: (root.skin.style === 2 ? 150 : 190) * root.u; text: "Waiting." }
        Big { skin: root.skin; size: (root.skin.style === 2 ? 52 : 72) * root.u; text: "1 question, 3 jobs running"; color: root.skin.t.accent; font.capitalization: Font.MixedCase }
    }
    JobRow { skin: root.skin; u: root.u }
}
