import QtQuick
import "Sample.js" as Sample

// What every screensaver shares: the CR-0W name with its part code, the clock, the theme's corners.
Item {
    id: ch
    property var skin
    property real u: 1
    property string code
    property bool name: true
    anchors.fill: parent
    Row {
        visible: ch.name
        x: 70 * ch.u; y: 52 * ch.u; spacing: 18 * ch.u
        Big { id: logo; skin: ch.skin; size: 72 * ch.u; text: "CR-0W"; color: ch.skin.t.logo; font.capitalization: Font.MixedCase }
        Small { visible: ch.skin.style < 2; skin: ch.skin; num: true; size: 30 * ch.u; color: ch.skin.t.dim; anchors.baseline: logo.baseline
                text: (ch.skin.style === 1 ? "//" : "") + ch.code; font.capitalization: Font.MixedCase }
    }
    Column {
        anchors { right: parent.right; rightMargin: 70 * ch.u }
        y: 52 * ch.u
        Big { anchors.right: parent.right; skin: ch.skin; size: 72 * ch.u; text: Sample.time }
        Small { anchors.right: parent.right; skin: ch.skin; size: 32 * ch.u; text: Sample.date; color: ch.skin.t.dim }
    }
    // Reticle corners: white in gundam, cyan and violet in cyber, none in modern
    Repeater {
        model: ch.skin.style < 2 ? 4 : 0
        Item {
            id: k
            required property int index
            readonly property bool r: index % 2 === 1
            readonly property bool b: index > 1
            readonly property color ink: ch.skin.style === 0 ? ch.skin.t.fg : (index === 0 || index === 3) ? ch.skin.t.c1 : ch.skin.t.c3
            width: 40 * ch.u; height: width
            x: r ? ch.width - width - 24 * ch.u : 24 * ch.u
            y: b ? ch.height - height - 24 * ch.u : 24 * ch.u
            Rectangle { width: parent.width; height: 3 * ch.u; y: k.b ? parent.height - height : 0; color: k.ink }
            Rectangle { height: parent.height; width: 3 * ch.u; x: k.r ? parent.width - width : 0; color: k.ink }
        }
    }
}
