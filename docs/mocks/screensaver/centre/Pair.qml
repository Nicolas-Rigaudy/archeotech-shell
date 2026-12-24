import QtQuick

// The two bots on duty, with the work passing between them.
Piece {
    id: root
    shader: "field"; kind: 3; code: "P-06"; chrome: false
    Bot { piece: root; shot: "hero-side"; height: 720 * root.u; x: root.width / 2 - 880 * root.u; y: 190 * root.u }
    Bot { piece: root; shot: "raven-needs"; width: 720 * root.u; x: root.width / 2 + 212 * root.u; y: 240 * root.u; mirror: true; lift: 1.5 }
    Big { skin: root.skin; size: 270 * root.u; text: "3"; anchors.horizontalCenter: parent.horizontalCenter; y: 466 * root.u - height / 2 }
    Big { skin: root.skin; size: 46 * root.u; text: "jobs running"; anchors.horizontalCenter: parent.horizontalCenter; y: 574 * root.u }
    Big { skin: root.skin; size: 64 * root.u; text: "CR-0W"; font.capitalization: Font.MixedCase; x: root.width / 2 - 600 * root.u - width / 2; y: 926 * root.u }
    Big { skin: root.skin; size: 64 * root.u; text: "R4-VN"; color: root.skin.t.accent; font.capitalization: Font.MixedCase; x: root.width / 2 + 550 * root.u - width / 2; y: 926 * root.u }
    JobRow { skin: root.skin; u: root.u }
}
