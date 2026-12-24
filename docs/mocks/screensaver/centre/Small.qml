import QtQuick

// Body line, or a code or time with num: true.
Text {
    property var skin
    property real size: 34
    property bool num: false
    color: skin.t.fg
    font.family: num ? skin.num : skin.body
    font.capitalization: skin.casing
    font.weight: num ? Font.Medium : Font.DemiBold
    font.pixelSize: size * (num && skin.style === 0 ? 0.76 : skin.kb)
    font.variableAxes: skin.style === 1 ? { "wght": 600 } : ({})
    renderType: Text.CurveRendering
}
