import QtQuick
import "../centre/Sample.js" as Sample

// The hero bot behind its table. One planet per job, its name right under it.
Calm {
    id: root
    kind: 0
    Bot { piece: root; shot: "hero-run"; level: 0.72; height: 620 * root.u; x: (root.width - width) / 2; y: 190 * root.u }
    Repeater {
        model: Sample.jobs
        Job {
            required property int index
            required property var modelData
            job: modelData; k: root.k; centred: true
            width: 432 * root.u
            x: root.width / 2 + (index - 2) * width; y: 968 * root.u
        }
    }
}
