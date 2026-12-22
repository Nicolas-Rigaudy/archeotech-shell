import QtQuick

// Test source for the wallpaper contract (item_146): <dir>/plugin-<mode>.png,
// its own image on HEADLESS-2, and with `live` a band that names its output.
Item {
    id: root
    property var    config: ({})
    property string mode: ""
    property bool   animate: true

    readonly property string path: config.dir && mode ? config.dir + "/plugin-" + mode + ".png" : ""
    readonly property var screens: config.dir ? { "HEADLESS-2": config.dir + "/plugin-second.png" } : ({})
    readonly property Component surface: config.live ? band : null

    Component {
        id: band
        Item {
            id: live
            property string screenName: ""
            Rectangle {
                y: parent.height / 2; width: parent.width; height: 80; color: "#d020d0"
                Text { anchors.centerIn: parent; color: "white"; font.pixelSize: 28
                       text: "live " + live.screenName + " " + root.mode + " animate=" + root.animate }
            }
        }
    }
}
