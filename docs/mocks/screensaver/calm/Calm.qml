import QtQuick
import "../../../../Commons" as Commons

// Base of the round 4 pieces: the bar's own tokens, one shader, the clock.
// Tokens are drawn at twice their size, for a screen read from across the room.
Item {
    id: root
    property int kind: 0
    property bool clock: true
    property bool running: true
    property real t: 40
    property var word: null
    property vector4d zero: Qt.vector4d(0, 0, 0, 0)
    readonly property real u: height / 1200
    readonly property real k: 2 * u
    readonly property real margin: Commons.Appearance.spacing.s12 * k
    readonly property var c: Commons.Appearance.colors
    readonly property real wander: !clock ? 0 : Math.sin(t * Math.PI / 150) * Commons.Appearance.spacing.s3 * u   // against burn-in
    default property alias content: over.data
    clip: true
    FrameAnimation {
        running: root.running && !Commons.Appearance.reducedMotion
        onTriggered: root.t += frameTime * Commons.Appearance.animScale
    }
    ShaderEffect {
        anchors.fill: parent
        property real t: root.t
        property real kind: root.kind
        property real shift: root.wander / root.u
        property vector2d res: Qt.vector2d(width, height)
        property color sky: root.c.crust
        property color low: root.c.base
        property color line: root.c.borderSubtle
        property color dim: root.c.surface2
        property color soft: root.c.textDisabled
        property color accent: root.c.accent
        property color ask: root.c.warning
        property vector4d zero: root.zero
        property var word: root.word ?? blank
        fragmentShader: Qt.resolvedUrl("../shaders/calm.frag.qsb")
    }
    ShaderEffectSource { id: blank; sourceItem: Item { width: 2; height: 2 }
        visible: false }
    Item { id: over; width: parent.width; height: parent.height; x: root.wander }
    Column {
        visible: root.clock
        anchors { right: parent.right; top: parent.top; margins: root.margin }
        anchors.rightMargin: root.margin - root.wander
        spacing: Commons.Appearance.spacing.s1 * root.k
        Text {
            anchors.right: parent.right
            text: "22:41"; color: root.c.clock
            font { family: Commons.Appearance.font.clock; pixelSize: Commons.Appearance.font.size7xl * root.k; weight: Commons.Appearance.font.weightLight; letterSpacing: Commons.Appearance.font.trackingDisplay * root.k }
        }
        Text {
            anchors.right: parent.right
            text: "Thursday, 24 December"; color: root.c.textSecondary
            font { family: Commons.Appearance.font.family; pixelSize: Commons.Appearance.font.sizeMd * root.k }
        }
    }
}
