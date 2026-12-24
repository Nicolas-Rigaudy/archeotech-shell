import QtQuick
import QtQuick.Effects
import "../../../Commons" as Commons
import "scenes"

// A source drawn at any size with rounded corners: thumbnail or live preview.
Item {
    id: root
    property string source: "aurora"
    property bool live: false
    property real radius: Commons.Appearance.radius.sm
    property bool picked: false

    Item {
        id: body
        anchors.fill: parent
        layer.enabled: true
        layer.smooth: true
        layer.effect: MultiEffect { maskEnabled: true; maskSource: mask; maskThresholdMin: 0.5; maskSpreadAtMin: 1 }
        Loader {
            anchors.fill: parent
            sourceComponent: root.family.includes(root.source) ? cSaved
                           : ({ aurora: cAurora, orbit: cOrbit, glance: cGlance, drift: cDrift })[root.source] ?? cTerm
        }
    }
    Item { id: mask; anchors.fill: parent; layer.enabled: true; visible: false
           Rectangle { anchors.fill: parent; radius: root.radius } }
    Rectangle {
        anchors.fill: parent; radius: root.radius; color: "transparent"
        border.width: root.picked ? 2 : 1
        border.color: root.picked ? Commons.Appearance.colors.accent : Commons.Appearance.colors.glassBorder
    }
    // The centre family shows a saved frame of its own render (thumbs/, made from the finals)
    readonly property var family: ["wings", "eclipse", "table", "watch", "plate", "pair"]
    Component { id: cSaved; Image { source: Qt.resolvedUrl("thumbs/" + root.source + ".jpg"); fillMode: Image.PreserveAspectCrop; mipmap: true } }
    Component { id: cAurora; Aurora { running: root.live } }
    Component { id: cOrbit;  Orbit  { running: root.live; labels: root.width > 250 } }
    Component { id: cGlance; Glance { running: root.live } }
    Component { id: cDrift;  Drift  { running: root.live } }
    Component { id: cTerm;   Terminal { kind: root.source } }
}
