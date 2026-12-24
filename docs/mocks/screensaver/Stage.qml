import QtQuick
import Quickshell

// One mock by name: picker-list|gallery|compact, scene-<source>,
// preview-beside|above|desktop (always the list picker, only the preview moves),
// pair-gallery (the gallery picker with the preview on the desktop),
// settings (round 2: the picked layout), saver-<piece>-<gundam|cyber|modern> (round 3: wings, eclipse, table, watch, plate, pair),
// card-corner|band|centre[-<source>] (default source: aurora).
Scope {
    id: root
    property string mock: "picker-list"
    readonly property var p: mock.split("-")
    LazyLoader { active: root.mock === "settings"; SettingsMock { option: "viewer" } }
    LazyLoader { active: root.p[0] === "picker"; SettingsMock { option: root.p[1] } }
    LazyLoader { active: root.p[0] === "preview"; SettingsMock { option: "list"; preview: root.p[1] } }
    LazyLoader { active: root.p[0] === "pair"; SettingsMock { option: root.p[1]; preview: "desktop" } }
    LazyLoader { active: root.p[0] === "pair" || root.p[0] === "scene" || root.p[0] === "card" || root.mock === "preview-desktop"; SceneMock { source: root.p[0] === "scene" ? root.p[1] : (root.p[2] ?? "aurora") } }
    LazyLoader { active: root.p[0] === "saver"; SceneMock { source: root.p[1]; theme: root.p[2] } }
    LazyLoader { active: root.p[0] === "card"; CardMock { place: root.p[1] } }
}
