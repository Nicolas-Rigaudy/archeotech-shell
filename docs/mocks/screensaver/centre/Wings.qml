import QtQuick

// The crow itself, wings across the whole screen.
Piece {
    id: root
    shader: "wings"; code: "W-01"
    Big { skin: root.skin; size: 128 * root.u; text: "3 jobs in flight"; anchors.horizontalCenter: parent.horizontalCenter; y: 846 * root.u }
    JobRow { skin: root.skin; u: root.u }
}
