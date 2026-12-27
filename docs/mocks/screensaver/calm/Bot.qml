import QtQuick
import "../../../../Commons" as Commons

// The hero bot or R4-VN in the bar's greys. Only its eyes keep the accent.
ShaderEffect {
    id: root
    property var piece
    property string shot
    property real level: 0.62
    width: height * img.implicitWidth / Math.max(1, img.implicitHeight)
    property var src: img
    property color lo: Commons.Appearance.colors.surface0
    property color hi: Commons.Appearance.colors.textSecondary
    property color accent: Commons.Appearance.colors.accent
    opacity: level
    fragmentShader: Qt.resolvedUrl("../shaders/bot.frag.qsb")
    transform: Translate { y: Math.sin(root.piece.t * Math.PI / 12) * Commons.Appearance.spacing.s1 * root.piece.u }
    Image { id: img; visible: false; mipmap: true; source: Qt.resolvedUrl("../bots/" + root.shot + "-modern.png") }
}
