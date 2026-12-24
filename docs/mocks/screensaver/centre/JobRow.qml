import QtQuick

// The three jobs and the question along the bottom, on one ruled line.
Item {
    id: row
    property var skin
    property real u: 1
    anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: 70 * u; rightMargin: 70 * u; bottomMargin: 56 * u }
    height: 130 * u
    Rectangle { width: parent.width; height: Math.max(1, 2 * row.u); color: row.skin.t.line }
    Repeater {
        model: 4
        Item {
            id: c
            required property int index
            x: index * row.width / 4; width: row.width / 4 - 20 * row.u; height: row.height
            Rectangle { width: 60 * row.u; height: 6 * row.u; y: -2 * row.u; radius: row.skin.style === 2 ? height / 2 : 0; color: c.index === 3 ? row.skin.t.need : row.skin.t.fg }
            Job { y: 28 * row.u; width: parent.width; skin: row.skin; u: row.u; n: c.index }
        }
    }
}
