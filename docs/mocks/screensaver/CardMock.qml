import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import "../../../Commons" as Commons

// The "CR-0W is working" card over the running source, in its own layer so the
// compositor blurs the scene behind it. Same sample content in all three places.
PanelWindow {
    id: win
    property string place: "corner"      // corner | band | centre
    readonly property bool band: place === "band"
    readonly property bool centre: place === "centre"
    readonly property real k: centre ? 1.3 : 1
    readonly property var c: Commons.Appearance.colors
    readonly property var runs: [
        { name: "Screensaver mockups", project: "archeotech-shell", time: "24 min", ctx: 38 },
        { name: "Invoice import tests", project: "ledger",          time: "1 h 06", ctx: 61 },
        { name: "Photo sorter speed-up", project: "photo-sorter",   time: "7 min",  ctx: 12 }]

    WlrLayershell.layer: WlrLayer.Top
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    anchors { bottom: !centre; right: !centre; left: band }
    margins { bottom: centre ? 0 : 56; right: centre ? 0 : 56; left: band ? 56 : 0 }
    implicitWidth: centre ? 800 : band ? 1808 : 500
    implicitHeight: box.implicitHeight + 2 * box.pad

    component T: Text { color: win.c.textPrimary; font.family: Commons.Appearance.font.family; font.pixelSize: 17 * win.k; elide: Text.ElideRight }

    component Run: ColumnLayout {
        id: run
        property var d
        spacing: 8 * win.k
        RowLayout {
            Layout.fillWidth: true
            spacing: 12
            T { Layout.fillWidth: true; text: run.d.name }
            T { text: run.d.time; color: win.c.textSecondary; font.pixelSize: 15 * win.k }
        }
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 6 * win.k; radius: height / 2
            color: win.c.surface1
            Rectangle { width: parent.width * run.d.ctx / 100; height: parent.height; radius: height / 2; color: win.c.accent }
        }
        RowLayout {
            Layout.fillWidth: true
            T { Layout.fillWidth: true; text: run.d.project; color: win.c.textSecondary; font.pixelSize: 14 * win.k }
            T { text: run.d.ctx + " % context used"; color: win.c.textSecondary; font.pixelSize: 14 * win.k }
        }
    }
    // Peach text is too faint on the light card, so the dot carries the colour.
    component Ask: RowLayout {
        id: ask
        property real size: 16
        spacing: 12 * win.k
        Rectangle { implicitWidth: 11 * win.k; implicitHeight: implicitWidth; radius: width / 2; color: win.c.peach }
        T { text: "1 question for you"; font.pixelSize: ask.size; font.weight: Font.DemiBold }
    }
    component Head: RowLayout {
        spacing: 12 * win.k
        Rectangle {
            id: dot
            implicitWidth: 11 * win.k; implicitHeight: implicitWidth; radius: width / 2; color: win.c.green
            SequentialAnimation on opacity { loops: Animation.Infinite
                NumberAnimation { to: 0.35; duration: 1800; easing.type: Easing.InOutSine }
                NumberAnimation { to: 1; duration: 1800; easing.type: Easing.InOutSine } }
        }
        T { text: "CR-0W is working"; font.pixelSize: 21 * win.k; font.weight: Font.DemiBold }
    }

    Rectangle {
        anchors.fill: parent
        radius: Commons.Appearance.radius.xl
        color: Qt.alpha(win.c.base, 0.78)
        border.width: 1
        border.color: win.c.glassBorder

        GridLayout {
            id: box
            readonly property int pad: win.centre ? 36 : 26
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: pad }
            columns: win.band ? 4 : 1
            columnSpacing: 48
            rowSpacing: 24 * win.k

            ColumnLayout {
                Layout.fillWidth: !win.band
                Layout.preferredWidth: win.band ? 270 : -1
                spacing: 8
                RowLayout {
                    Head {}
                    Item { Layout.fillWidth: true }
                    T { visible: !win.band; text: "3 of 3 busy"; color: win.c.textSecondary; font.pixelSize: 15 * win.k }
                }
                T { visible: win.band; text: "3 of 3 busy"; color: win.c.textSecondary; font.pixelSize: 15 }
                Ask { visible: win.band; size: 15 }
            }
            Repeater { model: win.runs; Run { required property var modelData; d: modelData; Layout.fillWidth: true; Layout.preferredWidth: 1 } }
            Ask { visible: !win.band; size: 16 * win.k }
        }
    }
}
