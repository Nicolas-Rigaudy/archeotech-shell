import QtQuick

// Title or big number. size is in Barlow Condensed terms; wider faces shrink to match.
Text {
    property var skin
    property real size: 40
    color: skin.t.fg
    font.family: skin.display
    font.capitalization: skin.casing
    font.weight: Font.Bold
    font.pixelSize: size * skin.kd
    font.variableAxes: skin.style === 1 ? { "wght": 700 } : ({})
    renderType: Text.CurveRendering
}
