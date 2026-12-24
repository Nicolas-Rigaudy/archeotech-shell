// Export the hero bot and R4-VN from Nest's live head shader, one transparent PNG per theme and pose.
//   node docs/mocks/screensaver/bots.mjs      reads cr-0w, writes only bots/
// The R4-VN shape is shape H of the approved rework (head with floating wings).
import { readFileSync, writeFileSync } from 'node:fs'
import { createServer } from 'node:http'
import { homedir } from 'node:os'
const CROW = process.env.CROW_ROOT ?? homedir().replace(/\/\.cdx\/.*/, '') + '/Projects/cr-0w'
const NEST = CROW + '/tools/nest', OUT = new URL('./bots/', import.meta.url).pathname
process.env.PLAYWRIGHT_BROWSERS_PATH ||= homedir().replace(/\/\.cdx\/.*/, '') + '/.cache/ms-playwright'
const { rolldown } = await import(NEST + '/node_modules/rolldown/dist/index.mjs')
const { chromium } = await import(NEST + '/node_modules/playwright-core/index.mjs')
const { patch, VIEW } = await import(CROW + '/local/state/shots/r4vn-rework/droid.mjs')
const bundle = async (f) => (await (await rolldown({ input: `${NEST}/src/hero/gl/${f}.ts` })).generate({ format: 'esm' })).output[0].code
const head = await bundle('head'), files = {
  '/hero.js': [head, 'text/javascript'], '/raven.js': [patch(head, 'H'), 'text/javascript'], '/palette.js': [await bundle('palette'), 'text/javascript'],
  '/': [`<!doctype html><meta charset=utf8><style>${['theme', 'themes/cyber', 'themes/gundam', 'themes/modern'].map((n) => readFileSync(`${NEST}/src/${n}.css`, 'utf8').replace(/@import[^;]+;/g, '')).join('\n')}
@font-face{font-family:'Fira Code';font-weight:300 700;src:url(/f.ttf)}</style><body>x`, 'text/html'],
  '/f.ttf': [readFileSync('/usr/share/fonts/TTF/FiraCodeNerdFont-SemiBold.ttf'), 'font/ttf'] }
const srv = createServer((q, r) => { const f = files[q.url]; r.writeHead(f ? 200 : 404, { 'content-type': f?.[1] ?? 'text/plain' }); r.end(f?.[0] ?? '') }).listen(0, '127.0.0.1')
await new Promise((r) => srv.once('listening', r))
const b = await chromium.launch({ headless: true, args: ['--use-gl=angle', '--use-angle=gl-egl', '--ignore-gpu-blocklist'] })
const p = await b.newPage()
p.on('console', (m) => console.log(m.text().slice(0, 600))); p.on('pageerror', (e) => console.log(String(e).slice(0, 600)))
await p.goto(`http://127.0.0.1:${srv.address().port}/`)
const R = VIEW.H
// rg: beak, crest, wings; rh: yaw, nod, bob
const SHOTS = {
  'hero-run': { js: 'hero', yaw: 0, pitch: 0, face: 'run', eye: '--c-w', pose: 'present' },
  'hero-idle': { js: 'hero', yaw: 0, pitch: 0, face: 'idle', pose: 'rest' },
  'hero-side': { js: 'hero', yaw: 26, pitch: 2, face: 'idle', pose: 'wave' },
  'raven-watch': { js: 'raven', yaw: R.yaw, pitch: R.pitch, face: 'idle', eyes: 3, eye: '--c-w', rg: [0, .55, .5, .5], rh: [0, -.05, 0] },
  'raven-needs': { js: 'raven', yaw: R.yaw, pitch: R.pitch, face: 'idle', eyes: 8, eye: '--c-n', rg: [.15, 1, .9, .9], rh: [0, -.14, .05] },
}
for (const theme of ['gundam', 'cyber', 'modern']) {
  const res = await p.evaluate(async ({ theme, SHOTS }) => {
    document.documentElement.dataset.theme = theme; document.documentElement.dataset.mode = 'dark'
    await document.fonts.load('600 12px "Fira Code"')
    const { readHeadPalette, cssColour } = await import('/palette.js'), out = {}
    const css = (n) => cssColour(getComputedStyle(document.documentElement).getPropertyValue(n), [255, 0, 0])
    for (const n in SHOTS) {
      const s = SHOTS[n], { createHead } = await import(`/${s.js}.js`), cv = document.createElement('canvas'), h = createHead(cv)
      const pal = readHeadPalette(); if (s.js === 'raven') pal.k.set(cssColour('#8d78e6', [0, 0, 0]).map((v) => v / 255), 36)
      h.palette(pal); h.layout({ cw: 6, ch: 10.5, font: 10, dpr: 1 })
      h.render({ yaw: s.yaw, pitch: s.pitch, tilt: 0, blink: 0, gaze: [0, 0], face: s.face, eyes: s.eyes, pose: { from: s.pose ?? 'rest', to: s.pose ?? 'rest', k: 1 }, eye: s.eye && css(s.eye), tip: css('--c-w'), hold: css('--c-w'), glitch: 0, flicker: 1, shimmer: 0, rg: s.rg, rh: s.rh && [...s.rh, 0] }, 1)
      out[n] = cv.toDataURL(); h.dispose()
    }
    return out
  }, { theme, SHOTS })
  for (const n in res) writeFileSync(`${OUT}${n}-${theme}.png`, Buffer.from(res[n].split(',')[1], 'base64'))
}
await b.close(); srv.close()
