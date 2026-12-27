import QtQuick
import "../../../../Commons" as Commons
import "../../../../Commons/Primitives" as Prim
import "../centre/Sample.js" as Sample

// R4-VN on watch, a slow radar behind it. What needs the owner comes first.
Calm {
    id: root
    kind: 1
    Bot { piece: root; shot: "raven-watch"; height: 520 * root.u; x: root.width / 2 + 20 * root.u; y: 450 * root.u }
    Column {
        x: root.margin; width: 640 * root.u
        anchors { bottom: parent.bottom; bottomMargin: root.margin }
        spacing: Commons.Appearance.spacing.s4 * root.k
        Text {
            text: "1 question for you"; color: root.c.textPrimary
            font { family: Commons.Appearance.font.family; pixelSize: Commons.Appearance.font.size6xl * root.k; weight: Commons.Appearance.font.weightLight }
        }
        Column {
            width: parent.width; spacing: Commons.Appearance.spacing.s2 * root.k
            Text {
                text: "RUNNING"; color: root.c.accent
                font { family: Commons.Appearance.font.display; pixelSize: Commons.Appearance.font.sizeMd * root.k; letterSpacing: Commons.Appearance.font.trackingLabel * root.k }
            }
            Prim.Divider { width: parent.width; height: implicitHeight; thin: true }
        }
        Repeater {
            model: Sample.jobs.filter(j => j.tag === "RUN")
            Job { required property var modelData; job: modelData; k: root.k; width: parent.width }
        }
    }
}
