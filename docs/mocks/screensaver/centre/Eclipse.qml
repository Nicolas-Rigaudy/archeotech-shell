import QtQuick
import QtQuick.Shapes

// An eclipse. One bundle of light per job, a gold one when CR-0W has a question.
Piece {
    id: root
    shader: "eclipse"; code: "E-02"
    Repeater {
        model: 4
        Item {
            id: k
            required property int index
            readonly property int sx: index % 2 === 0 ? -1 : 1
            readonly property int sy: index < 2 ? -1 : 1
            // Leader from the rim to the ruled line the name sits on
            Shape {
                preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    strokeColor: k.index === 3 ? root.skin.t.need : root.skin.t.fg; strokeWidth: 2.5 * root.u; fillColor: "transparent"
                    startX: root.width / 2 + k.sx * 301 * root.u; startY: root.height / 2 + k.sy * 189 * root.u
                    PathLine { x: root.width / 2 + k.sx * 392 * root.u; y: root.height / 2 + k.sy * 236 * root.u }
                    PathLine { x: k.sx < 0 ? 70 * root.u : root.width - 70 * root.u; y: root.height / 2 + k.sy * 236 * root.u }
                }
            }
            Job {
                skin: root.skin; u: root.u * 1.06; n: k.index
                width: 480 * root.u; align: k.sx < 0 ? Qt.AlignLeft : Qt.AlignRight
                x: k.sx < 0 ? 70 * root.u : root.width - width - 70 * root.u
                y: root.height / 2 + (k.sy < 0 ? -254 * root.u - height : 256 * root.u)
            }
        }
    }
    Big { skin: root.skin; size: 400 * root.u; text: "3"; anchors { horizontalCenter: parent.horizontalCenter; verticalCenter: parent.verticalCenter; verticalCenterOffset: -42 * root.u } }
    Big { skin: root.skin; size: 72 * root.u; text: "jobs running"; anchors.horizontalCenter: parent.horizontalCenter; y: root.height / 2 + 138 * root.u }
}
