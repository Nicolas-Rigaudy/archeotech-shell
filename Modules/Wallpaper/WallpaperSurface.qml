pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Wayland
import "../../Services/Theming" as Theming

// Live wallpaper host (item_146), one per output (shell.qml Variants). Draws the
// `surface` of the active wallpaper source on the bottom layer: on the background
// one, awww's own surface covers it whenever the daemon starts or maps later.
// Takes no input; the window exists only while there is a surface.
PanelWindow {
    id: win

    readonly property string _screenName: screen ? screen.name : ""

    visible: Theming.Wallpapers.surface !== null
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Bottom
    WlrLayershell.namespace: "quickshell:wallpaper"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"
    mask: Region {}

    Loader {
        id: slot
        anchors.fill: parent
        sourceComponent: Theming.Wallpapers.surface
        function _inject() { if (item && "screenName" in item) item.screenName = win._screenName }
        onLoaded: _inject()
        Connections {
            target: win
            function on_ScreenNameChanged() { slot._inject() }
        }
    }
}
