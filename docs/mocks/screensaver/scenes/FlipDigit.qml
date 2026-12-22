import QtQuick
import "../../../../Commons" as Commons

// One split-flap card. Setting `value` folds the old top half down over the new one.
Item {
    id: root
    property string value: "0"
    property string _old: value
    property real u: 1
    property real fold: 1            // 0 = old value showing, 1 = settled
    readonly property var c: Commons.Appearance.colors
    width: 250 * u; height: 350 * u
    onValueChanged: { fold = 0; anim.restart() }
    NumberAnimation { id: anim; target: root; property: "fold"; to: 1; duration: 1100; easing.type: Easing.InOutQuad; onFinished: root._old = root.value }

    component Half: Item {
        id: h
        property string txt
        property bool upper: true
        width: root.width; height: root.height / 2; clip: true
        Rectangle {
            y: h.upper ? 0 : -root.height / 2
            width: root.width; height: root.height; radius: 22 * root.u
            color: h.upper ? root.c.surface0 : Qt.tint(root.c.surface0, Qt.alpha(root.c.surface1, 0.55))
            Text { anchors.centerIn: parent; anchors.verticalCenterOffset: 14 * root.u; renderType: Text.NativeRendering; text: h.txt; color: root.c.textPrimary
                   font.family: Commons.Appearance.font.clock; font.pixelSize: Math.max(1, 270 * root.u); font.weight: Font.Medium }
        }
    }
    Half { txt: root.value }
    Half { y: root.height / 2; upper: false; txt: root.fold < 1 ? root._old : root.value }
    Half { visible: root.fold < 0.5; txt: root._old
           transform: Scale { origin.y: root.height / 2; yScale: Math.max(0.001, 1 - root.fold * 2) } }
    Half { visible: root.fold >= 0.5 && root.fold < 1; y: root.height / 2; upper: false; txt: root.value
           transform: Scale { origin.y: 0; yScale: Math.max(0.001, root.fold * 2 - 1) } }
    Rectangle { y: root.height / 2 - height / 2; width: root.width; height: Math.max(1, 4 * root.u)
                color: Commons.Appearance.isLight ? root.c.base : root.c.crust }
}
