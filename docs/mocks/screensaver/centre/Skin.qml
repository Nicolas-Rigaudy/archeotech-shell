import QtQuick

// One Nest theme (dark), as in cr-0w tools/nest/src/themes: colours, faces, shape, label case.
// Stand-ins, the faces are not on this machine: Fira Code for Michroma (modern titles)
// and for B612 Mono (gundam codes).
QtObject {
    id: s
    property string name: "gundam"
    readonly property int style: ["gundam", "cyber", "modern"].indexOf(name)
    readonly property var t: ({
        gundam: { bg: "#0d0d0f", low: "#17171a", ink: "#121214", line: "#3c3c44", fg: "#ecebe6", dim: "#a3a2a9", accent: "#b99cf2",
                  run: "#8fb4ff", need: "#f2c230", logo: "#ecebe6", c1: "#ecebe6", c2: "#a3a2a9", c3: "#b99cf2" },
        cyber:  { bg: "#05070c", low: "#0a141c", ink: "#05070c", line: "#1d3a46", fg: "#d3e6ee", dim: "#93adb9", accent: "#b07ae8",
                  run: "#4cc8d8", need: "#e0a046", logo: "#4cc8d8", c1: "#4cc8d8", c2: "#4f86e0", c3: "#b07ae8" },
        modern: { bg: "#181825", low: "#1e1e2e", ink: "#11111b", line: "#585b70", fg: "#e4e9ff", dim: "#bac2de", accent: "#cba6f7",
                  run: "#74c7ec", need: "#f9e2af", logo: "#89b4fa", c1: "#94e2d5", c2: "#89b4fa", c3: "#cba6f7" } })[name]
    readonly property string display: [cond.name, orb.name, "FiraCode Nerd Font"][style]
    readonly property string body: [semi.name, ox.name, "FiraCode Nerd Font"][style]
    readonly property string num: ["FiraCode Nerd Font", ox.name, "FiraCode Nerd Font"][style]
    readonly property real kd: [1, 0.70, 0.74][style]    // wide faces are set smaller
    readonly property real kb: [1, 0.86, 0.70][style]
    readonly property int casing: style === 1 ? Font.AllLowercase : Font.MixedCase
    readonly property FontLoader cond: FontLoader { source: "../fonts/barlowcondensed_BarlowCondensed-Bold.ttf" }
    readonly property FontLoader semi: FontLoader { source: "../fonts/barlowcondensed_BarlowCondensed-SemiBold.ttf" }
    readonly property FontLoader orb: FontLoader { source: "../fonts/orbitron_Orbitron[wght].ttf" }
    readonly property FontLoader ox: FontLoader { source: "../fonts/oxanium_Oxanium[wght].ttf" }
}
