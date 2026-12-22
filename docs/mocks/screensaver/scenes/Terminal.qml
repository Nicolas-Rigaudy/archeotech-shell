import QtQuick
import "../../../../Commons" as Commons

// Still stand-ins for the terminal and program sources, for the picker
// thumbnails only (the real ones are cmatrix, pipes.sh, cbonsai, asciiquarium
// and gource). Drawn on a 320x200 grid with a fixed seed.
Canvas {
    id: root
    property string kind: "matrix"
    readonly property var c: Commons.Appearance.colors
    onCChanged: requestPaint()
    onWidthChanged: requestPaint()
    onPaint: {
        const g = getContext("2d"), C = root.c
        g.reset(); g.fillStyle = Commons.Appearance.isLight ? C.base : C.crust; g.fillRect(0, 0, width, height)
        g.scale(width / 320, height / 200)
        let s = 7; const rnd = () => (s = (s * 16807) % 2147483647) / 2147483647
        const pick = a => a[Math.floor(rnd() * a.length)]
        if (kind === "matrix") {
            g.font = "12px '" + Commons.Appearance.font.mono + "'"
            for (let x = 4; x < 320; x += 13) {
                const head = rnd() * 220, len = 4 + rnd() * 9
                for (let i = 0; i < len; i++) {
                    g.globalAlpha = i === 0 ? 1 : 0.85 * (1 - i / len)
                    g.fillStyle = i === 0 ? C.textPrimary : C.green
                    g.fillText(pick("01ABCDEF<>=+*#$%&{}"), x, head - i * 14)
                }
            }
        } else if (kind === "pipes") {
            g.lineWidth = 6; g.lineJoin = "round"; g.lineCap = "round"
            for (const col of [C.red, C.blue, C.yellow, C.green, C.accent, C.teal]) {
                let x = Math.round(rnd() * 15) * 20 + 10, y = Math.round(rnd() * 9) * 20 + 10, h = rnd() > 0.5
                g.strokeStyle = col; g.beginPath(); g.moveTo(x, y)
                for (let i = 0; i < 9; i++) { const d = pick([-3, -2, 2, 3]) * 20
                    if (h) x = Math.max(10, Math.min(310, x + d)); else y = Math.max(10, Math.min(190, y + d))
                    g.lineTo(x, y); h = !h }
                g.stroke()
            }
        } else if (kind === "bonsai") {
            const leaves = []
            const br = (x, y, a, l, w) => {
                const x2 = x + Math.cos(a) * l, y2 = y + Math.sin(a) * l
                g.strokeStyle = C.peach; g.lineWidth = w; g.beginPath(); g.moveTo(x, y); g.lineTo(x2, y2); g.stroke()
                if (l < 13) { leaves.push([x2, y2]); return }
                br(x2, y2, a - 0.35 - rnd() * 0.4, l * 0.76, w * 0.68); br(x2, y2, a + 0.3 + rnd() * 0.45, l * 0.74, w * 0.68)
            }
            g.lineCap = "round"; br(160, 166, -Math.PI / 2 - 0.12, 42, 9)
            for (const p of leaves) for (let i = 0; i < 4; i++) { g.globalAlpha = 0.8; g.fillStyle = pick([C.green, C.green, C.teal])
                g.beginPath(); g.arc(p[0] + (rnd() - .5) * 20, p[1] + (rnd() - .5) * 14, 3.4, 0, 7); g.fill() }
            g.globalAlpha = 1; g.fillStyle = C.surface2; g.fillRect(118, 166, 84, 7); g.fillRect(126, 173, 68, 14)
        } else if (kind === "aquarium") {
            g.font = "bold 15px '" + Commons.Appearance.font.mono + "'"; g.fillStyle = C.blue
            for (let x = 0; x < 320; x += 18) g.fillText(x % 36 ? "^" : "~", x, 30)
            for (const f of [["><(((°>", 40, 74, C.peach], ["<°)))><", 190, 104, C.yellow], ["><>", 120, 130, C.accent], ["<><", 250, 62, C.teal], ["><(((°>", 90, 168, C.red]])
                { g.fillStyle = f[3]; g.fillText(f[0], f[1], f[2]) }
            g.fillStyle = C.green; for (const x of [18, 30, 270, 284, 298]) for (let y = 196; y > 148 + x % 7 * 4; y -= 11) g.fillText(y % 2 ? "(" : ")", x, y)
        } else {   // gource
            const cols = [C.blue, C.green, C.yellow, C.peach, C.accent, C.teal]
            for (let k = 0; k < 6; k++) {
                const a = k * 1.05 + 0.3, x = 160 + Math.cos(a) * 72, y = 100 + Math.sin(a) * 52
                g.strokeStyle = C.surface2; g.lineWidth = 1.5; g.beginPath(); g.moveTo(160, 100); g.lineTo(x, y); g.stroke()
                for (let i = 0; i < 11; i++) { const b = rnd() * 6.28, r = 8 + rnd() * 20
                    g.fillStyle = cols[k]; g.beginPath(); g.arc(x + Math.cos(b) * r, y + Math.sin(b) * r * .8, 3.2, 0, 7); g.fill() }
            }
            g.fillStyle = C.textPrimary; g.beginPath(); g.arc(160, 100, 5, 0, 7); g.fill()
        }
    }
}
