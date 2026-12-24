import QtQuick

// The hero bot or R4-VN, exported from Nest's live head by bots.mjs. It breathes slowly.
Image {
    property var piece
    property string shot
    property real lift: 0
    source: Qt.resolvedUrl("../bots/" + shot + "-" + piece.theme + ".png")
    fillMode: Image.PreserveAspectFit
    smooth: true; mipmap: true
    transform: Translate { y: Math.sin(piece.t * 0.9 + lift) * 8 * piece.u }
}
