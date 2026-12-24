import QtQuick
import "Sample.js" as Sample

// One job: tag and time, then its name. n 3 is the question.
Column {
    id: job
    property var skin
    property real u: 1
    property int n: 0
    property int align: Qt.AlignLeft
    readonly property var d: Sample.jobs[n]
    function at(w) { return align === Qt.AlignRight ? width - w : align === Qt.AlignHCenter ? (width - w) / 2 : 0 }
    spacing: 8 * u
    Row {
        x: job.at(width)
        spacing: 16 * job.u
        Tag { skin: job.skin; u: job.u; text: job.d.tag; fill: job.n === 3 ? job.skin.t.need : job.skin.t.run }
        Small { skin: job.skin; num: true; size: 34 * job.u; text: job.d.sub; color: job.skin.t.dim; anchors.verticalCenter: parent.verticalCenter }
    }
    Small { x: job.at(width); skin: job.skin; size: 46 * job.u; text: job.d.name }
}
