# Wallpaper source API

One **source** chooses the wallpaper at a time. `Services/Theming/Wallpapers.qml` is the
only part of the shell that applies it. A plugin is a source: it proposes an image or a
live surface, and never runs `wallpaper-set.sh` or `awww` itself.

Pure logic: `Services/Theming/WallpapersLogic.js`. Live surface host:
`Modules/Wallpaper/WallpaperSurface.qml`, one per output.

## Sources

| `wallpaper.source` | Chooses |
|--------------------|---------|
| `mode` (default) | `wallpaper.light` or `wallpaper.dark`, following the theme's mode. |
| `fixed` | `wallpaper.fixed` in both modes. The first switch to it keeps the image on screen. |
| `plugin:<id>` | The module's proposal. |

A plugin that is missing, disabled or incompatible counts as `mode`. The saved value stays,
so the plugin takes over again when it comes back.

Picking a wallpaper while a plugin is active goes back to `mode` and fills its slot.

| Other key | Default | Meaning |
|-----------|---------|---------|
| `wallpaper.options` | `{}` | `{ "<module id>": { ... } }`, laid over that module's `configSchema` defaults. |

## IPC

| Call | Effect |
|------|--------|
| `wallpaper source <id>` | Selects a source and saves it. Returns `false` if it does not exist or cannot be used. |
| `wallpaper status` | JSON: `source`, `saved`, `mode`, `path`, `screens`, `surface`, `applying`, and the available `sources`. |

## Contract

A source is a module ([MODULE_API.md](MODULE_API.md)) with `"wallpaper-source"` in
`canLiveIn`. Set `minShellVersion` to the shell version it was written for.
Its entry is loaded once, only while the source is active, and is not drawn.

The shell sets each of these properties that the entry declares, and updates it when it
changes:

| Property | Type | Meaning |
|----------|------|---------|
| `appearance` | var | The shell's design tokens (`Commons.Appearance`). |
| `config` | var | The module's options. |
| `mode` | string | `light` or `dark`. |
| `outputs` | var | `[{ name, width, height }]`, logical size. |
| `layout` | string | `same`, `screens` or `span`. |
| `wallpapers` | var | The user's own and the active pack's catalogue paths that suit the mode. |
| `animate` | bool | `false` under reduced motion or with animations off. |

The entry proposes with these. All are optional, and a change is applied after 0.8 s:

| Property | Type | Meaning |
|----------|------|---------|
| `path` | string | Image for every output, absolute path or `file://` URL. Empty keeps what is on screen. |
| `screens` | var | `{ "<output>": path }`. Used only in the `screens` layout. |
| `surface` | Component | Live wallpaper, one instance per output, above the image. It gets `screenName` if its root declares it, and no input. |

A source with a `surface` should still set `path`: the lock screen and the wallpaper accent
use the image. A proposed file that does not exist is ignored, and is not looked for again
until the proposal changes: write the file first, then propose it. New content at the same
path is not noticed either, so use a new name.

```qml
import QtQuick
Item {
    property string mode: ""
    property var config: ({})
    readonly property string path: mode === "light" ? config.day : config.night
}
```

`tests/fixtures/modules/wallpaper-test` is a complete source.

## Checking a change

`tests/tools/wallpaper-source-check.sh` runs in a nested two-output session and switches
between the sources. Its header has the command. `tests/py/test_wallpaper_owner.py` fails
when another QML file applies a wallpaper.

## Decision: sources propose, one service applies

Rotation, per-mode, weather and effect wallpapers all want the same screen.

**Decision**: the Wallpapers service holds one active source and applies its proposal.
Built-in and plugin sources go through the same plan, file check and queue.

| Option | Result |
|--------|--------|
| **Declared properties, one active source** | Chosen. An inactive plugin is not loaded, so it cannot apply through the contract. Follows mode, output and option changes through bindings. |
| Plugins call an `apply()` function | Two callers can still overwrite each other, and the service cannot re-apply after a mode or layout change. |
| Priorities between several active sources | More rules to explain, for no known need. |

Limits: a module can still start a process of its own, so the contract is a rule there, not
a sandbox. `wallpaper-set.sh` run from a keybind or a terminal also stays possible; the
active source is applied again at its next change.
