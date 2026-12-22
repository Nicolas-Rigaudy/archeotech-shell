import QtQuick
import QtQuick.Shapes
import "../../../../Commons" as Commons

// Scene 2, "Project orbit": the dashboard's dev radar at rest. Each project
// circles the clock; the orbit is how recently it was touched, the size is how
// many files are uncommitted. Sample data. Drawn at a 1200 px design height.
Item {
    id: root
    property bool running: true
    property real t: 40
    property bool labels: true
    readonly property real u: height / 1200
    readonly property var c: Commons.Appearance.colors
    readonly property color sky: Commons.Appearance.isLight ? c.base : c.crust
    // Behind text that a ring crosses, so the line does not run through the letters.
    readonly property color plate: Qt.tint(sky, Qt.alpha(Commons.Appearance.isLight ? c.mantle : c.base, 0.5))
    readonly property var speeds: [1.5, 1.0, 0.65]   // degrees per second, inner ring first
    clip: true
    FrameAnimation { running: root.running; onTriggered: root.t += frameTime }

    readonly property var rings: [
        { r: 265, cap: "today" }, { r: 390, cap: "this week" }, { r: 515, cap: "this month" }]
    // ring, start angle (deg), files uncommitted, colour token
    readonly property var nodes: [
        { name: "dotfiles",     ring: 0, a: 200, n: 3, col: "teal"   },
        { name: "homelab",      ring: 0, a: 20,  n: 0, col: "blue"   },
        { name: "notes",        ring: 1, a: 318, n: 5, col: "accent" },
        { name: "website",      ring: 1, a: 150, n: 1, col: "peach"  },
        { name: "weather-cli",  ring: 2, a: 205, n: 0, col: "green"  },
        { name: "photo-sorter", ring: 2, a: 350, n: 2, col: "yellow" },
        { name: "budget",       ring: 2, a: 30,  n: 0, col: "sapphire" }]

    Rectangle { anchors.fill: parent; color: root.plate }   // flat, so label backings vanish into it

    Item {
        id: stage
        anchors.centerIn: parent
        width: 1; height: 1
        // Slow breathing drift so no pixel stays lit in place.
        transform: Translate { x: Math.sin(root.t * 0.03) * 26 * root.u; y: Math.cos(root.t * 0.023) * 14 * root.u }

        Repeater {
            model: root.rings
            Item {
                id: ring
                required property var modelData
                required property int index
                readonly property real rr: modelData.r * root.u
                // The caption steps aside while a project passes over it.
                readonly property real near: Math.min(...root.nodes.filter(n => n.ring === index).map(n => {
                    const d = Math.abs((n.a + root.t * root.speeds[index] + 90) % 360); return Math.min(d, 360 - d) }))
                Shape {
                    preferredRendererType: Shape.CurveRenderer
                    ShapePath {
                        strokeColor: root.c.surface1; strokeWidth: Math.max(1, 1.5 * root.u); fillColor: "transparent"
                        PathAngleArc { radiusX: ring.rr; radiusY: ring.rr; startAngle: 0; sweepAngle: 360 }
                    }
                }
                Rectangle {
                    visible: root.labels
                    opacity: Math.max(0, Math.min(1, (ring.near * ring.rr / root.u * Math.PI / 180 - 190) / 40))
                    x: -width / 2; y: -ring.rr - height / 2
                    width: cap.implicitWidth + 24 * root.u; height: cap.implicitHeight
                    color: root.plate
                    Text { id: cap; anchors.centerIn: parent; text: ring.modelData.cap; color: root.c.textSecondary
                           font.family: Commons.Appearance.font.family; font.pixelSize: Math.max(1, 17 * root.u) }
                }
            }
        }

        Repeater {   // fading wakes, under every node and label
            model: root.nodes
            Shape {
                id: wake
                required property var modelData
                readonly property real rr: root.rings[modelData.ring].r * root.u
                readonly property real deg: modelData.a + root.t * root.speeds[modelData.ring]
                preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    strokeColor: Qt.alpha(root.c[wake.modelData.col], 0.45); strokeWidth: 4 * root.u; fillColor: "transparent"; capStyle: ShapePath.FlatCap
                    PathAngleArc { radiusX: wake.rr; radiusY: wake.rr; startAngle: wake.deg - 14; sweepAngle: 14 }
                }
                ShapePath {
                    strokeColor: Qt.alpha(root.c[wake.modelData.col], 0.20); strokeWidth: 4 * root.u; fillColor: "transparent"; capStyle: ShapePath.FlatCap
                    PathAngleArc { radiusX: wake.rr; radiusY: wake.rr; startAngle: wake.deg - 30; sweepAngle: 16 }
                }
            }
        }

        Repeater {
            model: root.nodes
            Item {
                id: nd
                required property var modelData
                readonly property real rr: root.rings[modelData.ring].r * root.u
                readonly property real ang: (modelData.a + root.t * root.speeds[modelData.ring]) * Math.PI / 180
                readonly property color col: root.c[modelData.col]
                readonly property real d: (20 + modelData.n * 5) * root.u
                x: Math.cos(ang) * rr; y: Math.sin(ang) * rr

                Rectangle { anchors.centerIn: parent; width: nd.d * 2.1; height: width; radius: width / 2; color: Qt.alpha(nd.col, 0.18) }
                Rectangle { anchors.centerIn: parent; width: nd.d; height: width; radius: width / 2; color: nd.col }
                Item {
                    id: tag
                    visible: root.labels
                    width: tagText.width; height: tagText.height
                    readonly property bool onLeft: Math.cos(nd.ang) < 0
                    x: onLeft ? -nd.d * 1.05 - 14 * root.u - width : nd.d * 1.05 + 14 * root.u
                    y: -height / 2
                    Rectangle { anchors { fill: parent; margins: -6 * root.u } radius: 8 * root.u; color: root.plate }
                    Column { id: tagText
                    Text {
                           text: nd.modelData.name; color: root.c.textPrimary
                           font.family: Commons.Appearance.font.family; font.pixelSize: Math.max(1, 24 * root.u) }
                    Text { text: nd.modelData.n ? nd.modelData.n + (nd.modelData.n > 1 ? " files open" : " file open") : "clean"
                           color: root.c.textSecondary
                           font.family: Commons.Appearance.font.family; font.pixelSize: Math.max(1, 18 * root.u) }
                    }
                }
            }
        }

        Column {
            anchors.centerIn: parent
            Text { anchors.horizontalCenter: parent.horizontalCenter; text: "21:47"; renderType: Text.NativeRendering; color: root.c.textPrimary
                   font.family: Commons.Appearance.font.clock; font.pixelSize: Math.max(1, 116 * root.u); font.weight: Font.Light }
            Text { anchors.horizontalCenter: parent.horizontalCenter; text: "Tuesday 22 December"; color: root.c.textSecondary
                   font.family: Commons.Appearance.font.family; font.pixelSize: Math.max(1, 25 * root.u) }
        }
    }
}
