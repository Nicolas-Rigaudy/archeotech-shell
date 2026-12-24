import QtQuick

// The hero bot at the centre of its table, one planet per job.
Piece {
    id: root
    shader: "field"; kind: 0; code: "H-03"
    component At: Job { property real cx; skin: root.skin; u: root.u; width: 460 * root.u; align: Qt.AlignHCenter; x: root.width / 2 + cx * root.u - width / 2 }
    Bot { piece: root; shot: "hero-run"; height: 850 * root.u; x: root.width / 2 - 322 * root.u; y: 130 * root.u }
    At { n: 0; cx: -654; y: 625 * root.u }
    At { n: 1; cx: 672; y: 645 * root.u }
    At { n: 2; cx: -516; y: 1012 * root.u }
    At { n: 3; cx: 480; y: 1054 * root.u }
}
