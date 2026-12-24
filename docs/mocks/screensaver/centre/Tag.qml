import QtQuick
import QtQuick.Shapes

// State tag (C-01): filled chamfer in gundam, double chamfer in cyber, rounded in modern.
Item {
    id: tag
    property var skin
    property real u: 1
    property string text: "RUN"
    property color fill: skin.t.run
    readonly property real c: 9 * u
    implicitWidth: lab.implicitWidth + 24 * u
    implicitHeight: 38 * u
    Rectangle { visible: tag.skin.style === 2; anchors.fill: parent; radius: 8 * tag.u; color: tag.fill }
    Shape {
        visible: tag.skin.style < 2
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            id: sp
            readonly property real b: tag.skin.style === 1 ? tag.c : 0
            strokeWidth: -1; fillColor: tag.fill
            startX: tag.c; startY: 0
            PathLine { x: tag.width; y: 0 }
            PathLine { x: tag.width; y: tag.height - sp.b }
            PathLine { x: tag.width - sp.b; y: tag.height }
            PathLine { x: 0; y: tag.height }
            PathLine { x: 0; y: tag.c }
            PathLine { x: tag.c; y: 0 }
        }
    }
    Text { id: lab; anchors.centerIn: parent; text: tag.text; color: tag.skin.t.ink; font.family: tag.skin.num; font.weight: Font.Bold; font.pixelSize: 22 * tag.u }
}
