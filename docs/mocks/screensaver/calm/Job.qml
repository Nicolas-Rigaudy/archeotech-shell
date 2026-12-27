import QtQuick
import "../../../../Commons" as Commons

// One job, as a row of the Dashboard: status dot, name, value in the mono face.
Item {
    id: root
    property var job
    property real k
    property bool centred: false
    readonly property var c: Commons.Appearance.colors
    readonly property bool ask: job.tag === "ASK"
    implicitHeight: centred ? name.height + val.height + Commons.Appearance.spacing.s1 * k : name.height
    Rectangle {
        id: dot
        visible: !root.centred
        width: 7 * root.k; height: width; radius: width / 2
        anchors.verticalCenter: name.verticalCenter
        color: root.ask ? root.c.warning : root.c.info
    }
    Text {
        id: name
        x: root.centred ? (root.width - width) / 2 : dot.width + Commons.Appearance.spacing.s2 * root.k
        text: root.job.name; color: root.c.textPrimary
        font { family: Commons.Appearance.font.family; pixelSize: Commons.Appearance.font.sizeLg * root.k }
    }
    Text {
        id: val
        x: root.centred ? (root.width - width) / 2 : root.width - width
        y: root.centred ? name.height + Commons.Appearance.spacing.s1 * root.k : (name.height - height) / 2
        text: root.job.sub; color: root.ask ? root.c.warning : root.c.textSecondary
        font { family: Commons.Appearance.font.mono; pixelSize: Commons.Appearance.font.sizeBase * root.k }
    }
}
