import QtQuick

// "Wallpaper drift": the current wallpaper, zoomed in and panned very slowly.
Item {
    id: root
    property bool running: true
    property real t: 40
    clip: true
    FrameAnimation { running: root.running; onTriggered: root.t += frameTime }
    Image {
        anchors.centerIn: parent
        anchors.horizontalCenterOffset: Math.sin(root.t * 0.04) * root.width * 0.06
        width: root.width * 1.25; height: root.height * 1.25
        source: Qt.resolvedUrl("../../../../wallpapers/pexels-eberhardgross-1287145.jpg")
        sourceSize.width: 1920; fillMode: Image.PreserveAspectCrop; smooth: true; mipmap: true
    }
}
