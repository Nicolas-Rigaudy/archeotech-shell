import QtQuick
import "../../../../Commons" as Commons

// Scene 1, "Aurora": a slow theme-coloured shader. No text, no data.
Item {
    id: root
    property bool running: true
    property real t: 40
    readonly property var c: Commons.Appearance.colors
    readonly property bool _light: Commons.Appearance.isLight
    FrameAnimation { running: root.running; onTriggered: root.t += frameTime }

    ShaderEffect {
        anchors.fill: parent
        property real t: root.t
        property real aspect: width / Math.max(1, height)
        property real light: root._light ? 1 : 0
        property color skyTop: root._light ? root.c.base : root.c.crust
        property color skyLow: root._light ? root.c.surface0 : root.c.surface0
        property color ridge: root._light ? root.c.surface2 : Qt.darker(root.c.crust, 1.35)
        property color c1: root.c.teal
        property color c2: root.c.blue
        property color c3: root.c.accent
        fragmentShader: Qt.resolvedUrl("../shaders/aurora.frag.qsb")
    }
}
