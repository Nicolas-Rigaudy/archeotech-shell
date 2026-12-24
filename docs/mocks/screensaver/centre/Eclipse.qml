import QtQuick
import "../../../../Commons" as Commons
import "Sample.js" as Sample

// An eclipse. One flare per job, a bright bead on the rim when CR-0W has a question.
Piece {
    id: root
    shader: "eclipse"
    component Tag: Column {
        id: tag
        property string title
        property string sub
        property bool onLeft
        property bool up
        width: 460 * root.u
        x: onLeft ? 60 * root.u : root.width - width - 60 * root.u
        y: root.height / 2 + (up ? -335 : 340) * root.u - height / 2
        Big { width: parent.width; horizontalAlignment: tag.onLeft ? Text.AlignLeft : Text.AlignRight; text: tag.title; font.pixelSize: 44 * root.u }
        Small { width: parent.width; horizontalAlignment: tag.onLeft ? Text.AlignLeft : Text.AlignRight; text: tag.sub; font.pixelSize: 30 * root.u; color: root.c.textSecondary }
    }
    Tag { onLeft: true;  up: true;  title: Sample.jobs[0].name; sub: Sample.jobs[0].time }
    Tag { onLeft: false; up: true;  title: Sample.jobs[1].name; sub: Sample.jobs[1].time }
    Tag { onLeft: true;  up: false; title: Sample.jobs[2].name; sub: Sample.jobs[2].time }
    Tag { onLeft: false; up: false; title: "1 question for you"; sub: "ledger" }

    Big {
        id: n
        anchors { horizontalCenter: parent.horizontalCenter; verticalCenter: parent.verticalCenter; verticalCenterOffset: -62 * root.u }
        text: "3"; font.pixelSize: 340 * root.u
    }
    Big { anchors.horizontalCenter: parent.horizontalCenter; y: root.height / 2 + 92 * root.u; text: "jobs running"; font.pixelSize: 58 * root.u }
    Small { anchors.horizontalCenter: parent.horizontalCenter; y: root.height / 2 + 178 * root.u; text: Sample.time; font.family: Commons.Appearance.font.clock; font.pixelSize: 40 * root.u; color: root.c.textSecondary }
}
