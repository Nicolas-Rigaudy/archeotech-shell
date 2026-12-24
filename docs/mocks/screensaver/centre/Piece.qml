import QtQuick
import "../../../../Commons" as Commons

// Base of a centre piece: the clock, the theme colours as shader inputs, the type.
// Sizes are drawn for a 1200 px high screen and scale with it.
Item {
    id: root
    property string shader
    property var word: null
    property var soft: null
    property bool running: true
    property real t: 40
    readonly property real u: height / 1200
    readonly property var c: Commons.Appearance.colors
    readonly property bool light: Commons.Appearance.isLight
    default property alias content: over.data
    FrameAnimation { running: root.running; onTriggered: root.t += frameTime }

    ShaderEffect {
        anchors.fill: parent
        property real t: root.t
        property real aspect: width / Math.max(1, height)
        property real light: root.light ? 1 : 0
        property color skyTop: root.light ? root.c.base : root.c.crust
        property color skyLow: root.light ? root.c.surface0 : root.c.base
        property color ink: root.light ? (root.shader === "eclipse" ? root.c.base : root.c.textPrimary) : Qt.darker(root.c.crust, 1.35)
        property color c1: root.c.teal
        property color c2: root.c.blue
        property color c3: root.c.accent
        property color ask: root.c.peach
        property var word: root.word
        property var soft: root.soft
        fragmentShader: Qt.resolvedUrl("../shaders/" + root.shader + ".frag.qsb")
    }
    Item { id: over; anchors.fill: parent }
}
