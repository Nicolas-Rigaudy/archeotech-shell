import QtQuick

// Base of a screensaver: the clock, the theme, the shader. Sizes are drawn for a
// 1200 px high screen and scale with it.
Item {
    id: root
    property string theme: "modern"
    property string shader
    property string code
    property real kind: 0
    property var word: null
    property vector4d zero: Qt.vector4d(0, 0, 0.2, 0)
    property bool chrome: true
    property bool running: true
    property real t: 40
    readonly property real u: height / 1200
    readonly property Skin skin: Skin { name: root.theme }
    default property alias content: over.data
    FrameAnimation { running: root.running; onTriggered: root.t += frameTime }

    ShaderEffect {
        anchors.fill: parent
        property real t: root.t
        property real aspect: width / Math.max(1, height)
        property real style: root.skin.style
        property real kind: root.kind
        property color skyTop: root.skin.t.bg
        property color skyLow: root.skin.t.low
        property color ink: root.skin.t.ink
        property color c1: root.skin.t.c1
        property color c2: root.skin.t.c2
        property color c3: root.skin.t.c3
        property color ask: root.skin.t.need
        property color fg: root.skin.t.fg
        property vector4d zero: root.zero
        property var word: root.word
        fragmentShader: Qt.resolvedUrl("../shaders/" + root.shader + ".frag.qsb")
    }
    Item { id: over; anchors.fill: parent }
    Chrome { skin: root.skin; u: root.u; code: root.code; name: root.chrome }
}
