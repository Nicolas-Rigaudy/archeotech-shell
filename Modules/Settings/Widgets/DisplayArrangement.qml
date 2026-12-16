pragma ComponentBehavior: Bound
import QtQuick
import "../../../Commons" as Commons
import "../../../Services/Hardware" as Hardware
import "../../../Services/Hardware/DisplaysLogic.js" as Logic

// Monitor arrangement canvas (item_135 wave 1): the enabled outputs drawn to
// scale in their logical size (rotation swaps w/h, scale divides), fitted to
// the canvas. Click selects; drag moves an output and, on release, snaps it
// flush against the nearest neighbour edge (never overlapping) with edges
// aligned within a threshold. The layout is re-normalised to start at 0,0.
// Stateless: `outputs` is the caller's staged list; edits come back as signals.
// The wallpaper editor (item_148) uses it read-only (`movable: false`) with an
// image per tile (`images`: { name: path }); a click on the empty canvas there
// selects "" (all screens).
Item {
    id: root

    property var    outputs: []        // staged, same shape as Displays.outputs
    property string selected: ""
    property bool   movable: true
    property var    images: ({})       // { output name: image path } drawn in the tiles
    // One image laid across the whole arrangement (wallpaper span): each tile
    // shows its part, cover-fitted to the bounding box; spanAnchor ("left" |
    // "centre" | "right", left = top of a tall image) is the part kept.
    property string spanImage: ""
    property string spanAnchor: "centre"
    signal select(string name)
    signal moved(string name, int x, int y)

    implicitHeight: 220

    readonly property var _shown: outputs.filter(o => o.enabled)
    // Layout bounds (logical px) and the fit scale into the canvas.
    readonly property var _bounds: {
        var x0 = 1e9, y0 = 1e9, x1 = -1e9, y1 = -1e9
        for (var i = 0; i < _shown.length; i++) {
            var o = _shown[i], s = Hardware.Displays.logicalSize(o)
            x0 = Math.min(x0, o.x); y0 = Math.min(y0, o.y)
            x1 = Math.max(x1, o.x + s.w); y1 = Math.max(y1, o.y + s.h)
        }
        return _shown.length ? { x: x0, y: y0, w: x1 - x0, h: y1 - y0 } : { x: 0, y: 0, w: 1, h: 1 }
    }
    readonly property real _pad: Commons.Appearance.spacing.s4
    readonly property real _k: Math.min((width - 2 * _pad) / Math.max(1, _bounds.w),
                                        (height - 2 * _pad) / Math.max(1, _bounds.h))
    readonly property real _ox: (width - _bounds.w * _k) / 2
    readonly property real _oy: (height - _bounds.h * _k) / 2

    // Snapping lives in DisplaysLogic.js (tested in tests/qml/tst_displayslogic.qml).
    function snap(name, px, py) { return Logic.snap(root.outputs, name, px, py) }

    Rectangle {
        anchors.fill: parent
        radius: Commons.Appearance.radius.md
        color: Commons.Appearance.colors.recessedTrack
    }

    // Read-only mode: the empty canvas means "all screens".
    MouseArea {
        anchors.fill: parent
        enabled: !root.movable
        onClicked: root.select("")
    }

    Repeater {
        model: root._shown
        delegate: Rectangle {
            id: tile
            required property var modelData
            readonly property var _s: Hardware.Displays.logicalSize(tile.modelData)
            readonly property bool _sel: tile.modelData.name === root.selected
            // Where the model puts the tile on the canvas (x/y bind to these).
            readonly property real _homeX: root._ox + (tile.modelData.x - root._bounds.x) * root._k
            readonly property real _homeY: root._oy + (tile.modelData.y - root._bounds.y) * root._k
            x: _homeX
            y: _homeY
            width:  Math.max(24, _s.w * root._k)
            height: Math.max(24, _s.h * root._k)
            radius: Commons.Appearance.radius.sm
            color: _sel ? Commons.Appearance.colors.accentAlpha
                 : drag.containsMouse ? Commons.Appearance.colors.stateHover : Commons.Appearance.colors.surfaceCard
            border.width: _sel || drag.containsMouse ? 2 : 1
            border.color: _sel ? Commons.Appearance.colors.accent
                        : drag.containsMouse ? Commons.Appearance.colors.accentBorder : Commons.Appearance.colors.borderStrong
            z: drag.drag.active ? 10 : (_sel ? 2 : 1)

            readonly property string _img: root.spanImage ? "" : (root.images[tile.modelData.name] || "")
            // Span: a window onto the image laid over the bounding box.
            Item {
                anchors.fill: parent
                anchors.margins: tile.border.width
                visible: root.spanImage !== ""
                clip: true
                Image {
                    x: root._ox - tile.x - tile.border.width
                    y: root._oy - tile.y - tile.border.width
                    width: root._bounds.w * root._k
                    height: root._bounds.h * root._k
                    source: root.spanImage ? "file://" + root.spanImage : ""
                    fillMode: Image.PreserveAspectCrop
                    horizontalAlignment: root.spanAnchor === "left" ? Image.AlignLeft
                                       : root.spanAnchor === "right" ? Image.AlignRight : Image.AlignHCenter
                    verticalAlignment: root.spanAnchor === "left" ? Image.AlignTop
                                     : root.spanAnchor === "right" ? Image.AlignBottom : Image.AlignVCenter
                    asynchronous: true
                    sourceSize.width: 640
                    sourceSize.height: 640
                    opacity: tile._sel || drag.containsMouse ? 1 : 0.8
                }
            }
            Image {
                // Inside the border, so the image never covers the selection ring.
                anchors.fill: parent
                anchors.margins: tile.border.width
                visible: tile._img !== ""
                source: tile._img ? "file://" + tile._img : ""
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                sourceSize.width: 320
                sourceSize.height: 320
                opacity: tile._sel || drag.containsMouse ? 1 : 0.8
            }
            // A chip behind the labels so they read on any wallpaper.
            Rectangle {
                visible: tile._img !== "" || root.spanImage !== ""
                anchors.centerIn: labels
                width: labels.width + 2 * Commons.Appearance.spacing.s2
                height: labels.height + Commons.Appearance.spacing.s2
                radius: Commons.Appearance.radius.sm
                color: Commons.Appearance.colors.glassBg
            }

            Column {
                id: labels
                anchors.centerIn: parent
                spacing: 2
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: tile.modelData.name
                    color: Commons.Appearance.colors.textPrimary
                    font.family: Commons.Appearance.font.family
                    font.pixelSize: Commons.Appearance.font.sizeBase
                    font.weight: Commons.Appearance.font.weightMedium
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: tile._s.w + "×" + tile._s.h
                    color: Commons.Appearance.colors.textMuted
                    font.family: Commons.Appearance.font.family
                    font.pixelSize: Commons.Appearance.font.size2xs
                    visible: tile.height > 40
                }
            }

            MouseArea {
                id: drag
                anchors.fill: parent
                cursorShape: !root.movable ? Qt.PointingHandCursor
                           : drag.drag.active ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                drag.target: root.movable ? tile : null
                drag.threshold: 4
                onPressed: root.select(tile.modelData.name)
                hoverEnabled: true
                onReleased: {
                    // Only a real drag moves the output; a click just selected it.
                    if (drag.drag.active || tile.x !== tile._homeX || tile.y !== tile._homeY) {
                        // Canvas → logical, then snap and hand back.
                        var lx = root._bounds.x + (tile.x - root._ox) / root._k
                        var ly = root._bounds.y + (tile.y - root._oy) / root._k
                        var p = root.snap(tile.modelData.name, lx, ly)
                        root.moved(tile.modelData.name, p.x, p.y)
                    }
                    // Always re-bind to the model (dragging broke the x/y bindings).
                    tile.x = Qt.binding(() => tile._homeX)
                    tile.y = Qt.binding(() => tile._homeY)
                }
            }
        }
    }

    Text {
        anchors.centerIn: parent
        visible: root._shown.length === 0
        text: Hardware.Displays.ready ? "No enabled outputs" : "Reading outputs…"
        color: Commons.Appearance.colors.textMuted
        font.family: Commons.Appearance.font.family
        font.pixelSize: Commons.Appearance.font.sizeBase
    }
}
