import QtQuick
import "../../../../Commons" as Commons

// Scene 3, "Flip clock": split-flap time with the next event, weather, battery
// and notifications under it. Sample data. The board wanders a few pixels a
// minute. Drawn at a 1200 px design height.
Item {
    id: root
    property bool running: true
    property real t: 0
    property int minute: 47
    readonly property real u: height / 1200
    readonly property var c: Commons.Appearance.colors
    clip: true
    FrameAnimation { running: root.running; onTriggered: root.t += frameTime }
    // Sample clock: a flip every 6 s so the motion shows in a short clip.
    Timer { interval: 6000; running: root.running; repeat: true; onTriggered: root.minute = root.minute % 59 + 1 }

    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0; color: Commons.Appearance.isLight ? root.c.base : root.c.crust }
            GradientStop { position: 1; color: Commons.Appearance.isLight ? root.c.mantle : root.c.base }
        }
    }
    Column {
        anchors.centerIn: parent
        anchors.horizontalCenterOffset: Math.sin(root.t * 0.03) * 40 * root.u
        anchors.verticalCenterOffset: Math.sin(root.t * 0.023) * 24 * root.u
        spacing: 56 * root.u

        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 20 * root.u
            FlipDigit { u: root.u; value: "2" }
            FlipDigit { u: root.u; value: "1" }
            Column {
                anchors.verticalCenter: parent.verticalCenter
                spacing: 56 * root.u; padding: 12 * root.u
                Repeater { model: 2; Rectangle { width: 22 * root.u; height: width; radius: width / 2; color: root.c.accent } }
            }
            FlipDigit { u: root.u; value: String(Math.floor(root.minute / 10)) }
            FlipDigit { u: root.u; value: String(root.minute % 10) }
        }
        Text { anchors.horizontalCenter: parent.horizontalCenter; text: "Tuesday 22 December"; color: root.c.textSecondary
               font.family: Commons.Appearance.font.family; font.pixelSize: Math.max(1, 34 * root.u) }
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 84 * root.u
            Repeater {
                model: [
                    { g: "󰃭", a: "Dentist",  b: "tomorrow 09:30" },
                    { g: "󰖐", a: "4 °C",     b: "cloudy, dry" },
                    { g: "󰁹", a: "82 %",     b: "on battery" },
                    { g: "󰂚", a: "3 new",    b: "notifications" }]
                Row {
                    required property var modelData
                    spacing: 18 * root.u
                    Text { anchors.verticalCenter: parent.verticalCenter; text: modelData.g; color: root.c.accent
                           font.family: Commons.Appearance.font.family; font.pixelSize: Math.max(1, 46 * root.u) }
                    Column {
                        Text { text: modelData.a; color: root.c.textPrimary; font.family: Commons.Appearance.font.family; font.pixelSize: Math.max(1, 28 * root.u) }
                        Text { text: modelData.b; color: root.c.textSecondary; font.family: Commons.Appearance.font.family; font.pixelSize: Math.max(1, 20 * root.u) }
                    }
                }
            }
        }
    }
}
