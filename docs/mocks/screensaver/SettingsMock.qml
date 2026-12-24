import QtQuick
import QtQuick.Layouts
import Quickshell
import "../../../Commons" as Commons
import "../../../Commons/Primitives"
import "../../../Modules/Settings"
import "../../../Modules/Settings/Widgets"

// The Settings panel at its real size and place, Power pane open, with the new
// SCREENSAVER section between the power profile and the idle timeouts.
PanelWindow {
    id: win
    property string option: "list"
    property string preview: "beside"
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    anchors { top: true; right: true }
    margins { top: 180; right: 67 }
    implicitWidth: 883
    implicitHeight: 860

    Rectangle {
        anchors.fill: parent
        radius: Commons.Appearance.radius.lg
        color: Commons.Appearance.colors.glassBg
        border.width: 1
        border.color: Commons.Appearance.colors.glassBorder

        SettingsSidebar { id: side; width: 200; height: parent.height; activeIndex: 8 }
        Rectangle { x: 200; width: 1; height: parent.height; color: Commons.Appearance.colors.glassBorder }

        ColumnLayout {
            anchors { fill: parent; leftMargin: 201 }
            spacing: 0
            PaneHeader { icon: "󱐋"; title: "Power"; description: "Power profile, screensaver, idle behaviour, and lock timeouts" }
            Divider {}
            Flickable {
                Layout.fillWidth: true
                Layout.fillHeight: true
                contentHeight: col.implicitHeight + 32
                clip: true
                ColumnLayout {
                    id: col
                    x: Commons.Appearance.spacing.s6
                    y: Commons.Appearance.spacing.s4
                    width: parent.width - 48
                    spacing: Commons.Appearance.spacing.s2

                    SectionLabel { text: "SCREENSAVER" }
                    SettingsCard {
                        Loader {
                            visible: win.option === "viewer"
                            active: visible
                            Layout.fillWidth: true
                            sourceComponent: PickerViewer {}
                        }
                        Item { visible: win.option === "viewer"; implicitHeight: Commons.Appearance.spacing.s2 }
                        Divider { visible: win.option === "viewer" }
                        ToggleRow { label: "Start when idle"; description: "Before the lock, which comes at 20 min"; checked: true }
                        ButtonGroupRow {
                            options: [{ value: "2", label: "2 min" }, { value: "5", label: "5 min" }, { value: "10", label: "10 min" }, { value: "15", label: "15 min" }]
                            currentValue: "5"
                        }
                        Item { visible: win.option !== "viewer"; implicitHeight: Commons.Appearance.spacing.s3 }
                        Divider { visible: win.option !== "viewer" }
                        Item { visible: win.option !== "viewer"; implicitHeight: Commons.Appearance.spacing.s3 }
                        Loader {
                            visible: win.option !== "viewer"
                            active: visible
                            Layout.fillWidth: true
                            sourceComponent: win.option === "gallery" ? gallery : win.option === "compact" ? compact : list
                        }
                        Item { implicitHeight: Commons.Appearance.spacing.s2 }
                        Divider {}
                        ToggleRow { label: "Shuffle"; description: "A different one each time" }
                    }
                    Item { implicitHeight: Commons.Appearance.spacing.s2 }
                    SectionLabel { text: "IDLE & SLEEP" }
                    SettingsCard {
                        ToggleRow { label: "Dim screen on idle"; description: "Reduce brightness when inactive"; checked: true }
                        ButtonGroupRow {
                            options: [{ value: "300", label: "5 min" }, { value: "600", label: "10 min" }, { value: "900", label: "15 min" }, { value: "1800", label: "30 min" }]
                            currentValue: "600"
                        }
                        Item { implicitHeight: Commons.Appearance.spacing.s2 }
                        Divider {}
                        ToggleRow { label: "Lock screen"; description: "Lock after inactivity"; checked: true }
                    }
                }
            }
        }
    }
    Component { id: list; PickerList { preview: win.preview } }
    Component { id: gallery; PickerGallery {} }
    Component { id: compact; PickerCompact {} }
}
