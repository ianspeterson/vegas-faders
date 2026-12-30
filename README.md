# Vegas Faders

A grandMA3 Lua plugin. It animates a row of executor faders and changes
their colours, for show-off moments on a desk with motor faders.

It moves the faders and colours straight from Lua, so it needs no patched
fixtures, DMX remotes or per-colour macros, and works in any showfile.

## Status

Written for grandMA3 **2.5.1** and tested on onPC (macOS).

- Tested live: Setup, the Wave pattern with Rainbow colours on 15 faders,
  and stopping (faders go to 0, colours reset, you go back to your page).
- Tested offline against a mock console (Lua 5.5): every pattern with every
  colour mode, stopping, page return, and refusing to take over executors
  that are in use.
- Not yet tested: physical motor faders, and the patterns other than Wave on
  a real console.

## Install

1. Copy `VegasFaders.lua` and `VegasFaders.xml` into
   `gma3_library/datapools/plugins`.
2. In the plugin pool, import `VegasFaders.xml`.

## Use

Run the plugin with no argument to open the settings box:

| Button | What it does |
|---|---|
| Start | Saves the settings and starts the effect. Runs Setup first if needed. |
| Pattern > | Steps through the patterns. Saved straight away. |
| Colours > | Steps through the colour modes. Saved straight away. |
| Setup only | Builds the objects without starting. |
| Cancel | Closes the box. |

While it is running, running the plugin again stops it.

### Macro lines

```
Call Plugin "Vegas Faders" "toggle"
Call Plugin "Vegas Faders" "start"
Call Plugin "Vegas Faders" "stop"
Call Plugin "Vegas Faders" "setup"
```

`toggle` starts it, or stops it if it is running. `start` does nothing if it
is already running.

## What Setup builds

In the DataPool you are in:

- Empty sequences **VEGAS 1** to **VEGAS N** (from 9001, or the next free
  block). They are made directly, so nothing in the programmer is stored.
- Appearances **VEGAS 1** to **VEGAS N**, one per sequence.
- A page (default **99**, labelled VEGAS) with the sequences on executors
  201 and up.
- A macro **Vegas Faders Toggle** that runs `toggle`.

If any of those executors hold something else, Setup asks before replacing
them. Running Setup again reuses the same objects. The effect only runs from
the DataPool it was set up in.

## Options

| Option | Default | What it does |
|---|---|---|
| Faders | 15 | How many faders. Changing it rebuilds the objects. |
| Page | 99 | The page the faders go on. |
| First executor | 201 | The first executor. All faders must fit in one row. |
| Speed | 1.0 | Animation speed. |
| Frames per second | 25 | 5 to 40. |
| View to open | (none) | A view to call when it starts. |

### Patterns

| Pattern | Movement |
|---|---|
| Wave | A sine wave travelling along the row |
| Bounce | Bouncing humps |
| Center | A wave moving out from the middle |
| Chase | One peak running back and forth |
| Meter | Random level-meter jumps with fast attack and slow fall |
| Random | Smooth random levels |

### Colours

| Mode | Colour |
|---|---|
| Rainbow | A rainbow across the row that drifts over time |
| By Level | Ten colours from red to magenta by fader height |
| Meter | Green, then yellow above 60 %, red above 85 % |
| White | Brighter as the fader goes up |

Settings are saved in global variables named `VEGAS_*`, so they are kept
with the show.
