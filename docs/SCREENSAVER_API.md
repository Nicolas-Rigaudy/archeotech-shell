# Screensaver API

The engine covers every output with black, draws a **source** on it and a **card**
above the source. Any key, click, wheel or pointer move ends it, and the keyboard
goes back to the window that had it. Sources and cards are modules
([MODULE_API.md](MODULE_API.md)).

Host: `Modules/Screensaver/ScreensaverSurface.qml`, one per output. State:
`Services/Shell/Screensaver.qml`. Pure logic: `Services/Shell/ScreensaverLogic.js`.

## IPC

| Call | Effect |
|------|--------|
| `screensaver start` | Shows the configured source on every output. |
| `screensaver stop` | Ends it. |
| `screensaver preview <source>` | Shows a source once without saving it. Returns `false` if the module is missing, disabled, incompatible or not a source. |
| `screensaver status` | JSON: `active`, `preview`, `source`, `card`, `cardMode`, `cardPlacement`, and the installed `sources` and `cards`. |

```bash
qs -c archeotech ipc call screensaver start
```

## Config

| Key | Default | Values |
|-----|---------|--------|
| `screensaver.source` | `""` | Module id. Empty is plain black. |
| `screensaver.card` | `"screensaver-clock"` | Module id. |
| `screensaver.cardMode` | `"overlay"` | `overlay`: above the source. `takeover`: replaces it, the source is not loaded. `off`: no card. |
| `screensaver.cardPlacement` | `"center"` | `top-left`, `top`, `top-right`, `left`, `center`, `right`, `bottom-left`, `bottom`, `bottom-right`. Used in overlay mode. |
| `screensaver.options` | `{}` | `{ "<module id>": { ... } }`, laid over that module's `configSchema` defaults. |

A card mode without a usable card counts as `off`.

## Contract

A source lists `"screensaver-source"` in `canLiveIn`, a card `"screensaver-card"`.
The host sets each of these properties that the entry declares, and updates it when
it changes. All are optional.

| Property | Type | Meaning |
|----------|------|---------|
| `appearance` | var | The shell's design tokens (`Commons.Appearance`). |
| `config` | var | The module's options. |
| `animate` | bool | `false` under reduced motion or with animations off. Then hold a still frame. |
| `screenName` | string | Output the instance is on. |
| `mode` | string | Cards only: `overlay` or `takeover`. |

- **Source**: it is sized to the output.
- **Card**: in overlay mode it keeps its `implicitWidth` and `implicitHeight`, and the
  host places it. In take-over mode it gets the whole output.
- **Input**: neither gets any. The host takes it all, so buttons do not work here.
- **Lifetime**: one instance per output, loaded at the start and destroyed after the
  fade-out. Keep shared or slow data in a service, not in the entry.

`modules/screensaver-clock` is a complete card.
`tests/fixtures/modules/screensaver-test` is a complete source.

## Motion

The host fades with the effects token, so the animation setting scales the fade.
Reduced motion keeps it, like other opacity fades in the shell. Where the compositor
blurs a fading surface in one step, the host appears at once.

## Checking a change

`tests/tools/screensaver-check.sh` runs in a nested two-output session and covers
start, each way to end it, and focus. Its header has the command.

## Decision: how a terminal source is hosted

For sources that are terminal programs (cmatrix, pipes and the like). Not built yet.

**Decision**: run the program in a kitty panel surface, one per output, on the overlay
layer. Map it before the host, and let the host drop its black background for such a
source.

```bash
kitten panel --edge=center --layer=overlay --exclusive-zone=-1 --override-exclusive-zone \
  --focus-policy=not-allowed --output-name=<output> <program>
```

| Option | Result |
|--------|--------|
| **kitty panel surface** | Chosen. Covers the output and the bars, stays out of the window list, never takes the focus. No compositor rule. |
| Fullscreen kitty window with a compositor rule | Works, but it is a real window: it took the focus from the previous one and needs a rule per compositor to pick its output. |
| Terminal embedded in QML (`qmltermwidget`) | Not tried. The host would stay a single surface, at the cost of a new dependency and a second terminal emulator to theme. |

Tested with kitty 0.51.1 and mango 0.19.19, in nested sessions:

- **Order matters.** Surfaces on one layer stack in map order. Panel first, then host:
  the card is above the terminal. Host first: the terminal hides the card. The source
  must start the panels, wait until they are mapped, then show the host.
- **`--layer=top` does not work.** The shell frame and any fullscreen window cover it.
- **`--edge=none` gives a 1x1 terminal, and `--edge=background` ignores `--layer`.**
  Only `--edge=center` fills the output on the overlay layer.

Left for the terminal source to build: the contract property that turns the host's
black off, the wait for the panels, and ending the panel processes on stop.
