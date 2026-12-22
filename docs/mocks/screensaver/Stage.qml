import QtQuick
import Quickshell

// One mock by name: picker-list|gallery|compact, scene-<source>,
// card-corner|band|centre[-<source>] (default source: aurora).
Scope {
    id: root
    property string mock: "picker-list"
    readonly property var p: mock.split("-")
    LazyLoader { active: root.p[0] === "picker"; SettingsMock { option: root.p[1] } }
    LazyLoader { active: root.p[0] !== "picker"; SceneMock { source: root.p[0] === "scene" ? root.p[1] : (root.p[2] ?? "aurora") } }
    LazyLoader { active: root.p[0] === "card"; CardMock { place: root.p[1] } }
}
