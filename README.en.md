<div align="center">

# F3K Timer

**A pilot's assistant for discus-launch gliders on EdgeTX radios**

Flight and working-time timers, voice callouts, a strict competition mode.

[![CI](https://github.com/aw3l3ss/edgetx-f3k-timer/actions/workflows/ci.yml/badge.svg)](https://github.com/aw3l3ss/edgetx-f3k-timer/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/aw3l3ss/edgetx-f3k-timer?label=release)](https://github.com/aw3l3ss/edgetx-f3k-timer/releases/latest)
[![EdgeTX](https://img.shields.io/badge/EdgeTX-2.11-0a7bbb)](https://edgetx.org)
[![Lua](https://img.shields.io/badge/Lua-5.2-2c2d72?logo=lua&logoColor=white)](https://www.lua.org)
[![License: MIT](https://img.shields.io/badge/license-MIT-green)](LICENSE)

[Русский](README.md) · **English**

<img src="docs/images/main.png" width="512" alt="Main screen: flight timer 01:23, working time 05:37, FAI mode">

</div>

---

> The voice pack is Russian. Screen labels are in English.

## Features

- **Two large timers.** Flight stopwatch and working time in custom
  seven-segment digits, readable in bright sun at arm's length.
- **The script runs the working time itself.** One button: a spoken preroll
  countdown, "round start", countdown to zero, "round over". Pressing again
  pauses.
- **FAI and TRAIN.** In competition, altitude is never shown or announced,
  because that means disqualification. FAI is on after every model load, and
  training mode needs explicit confirmation.
- **Voice.** Remaining working time with a "to the end of the round" tail,
  the last 10 seconds spoken, flight mode changes, launch height (TRAIN only).
  Three callout profiles.
- **Discharge-curve batteries.** The transmitter (Li-Ion) is shown in percent,
  the glider (LiPo) in volts and percent. Low values blink.
- **Persistent settings.** Settings live in `/SCRIPTS/f3k.cfg`, and switches are
  stored by name. Older file formats are migrated automatically.
- **Memory-friendly.** A core plus two on-demand modules: only one screen is in
  RAM at any time.

<table>
  <tr>
    <td align="center"><img src="docs/images/preroll.png" width="256" alt="Preroll"><br><sub>Preroll: countdown to round start</sub></td>
    <td align="center"><img src="docs/images/last-minute.png" width="256" alt="Last minute"><br><sub>Last minute: the working-time zone flashes</sub></td>
  </tr>
  <tr>
    <td align="center"><img src="docs/images/train.png" width="256" alt="TRAIN mode"><br><sub>TRAIN: inverted block and altitude</sub></td>
    <td align="center"><img src="docs/images/settings.png" width="256" alt="Settings"><br><sub>Settings menu</sub></td>
  </tr>
</table>

<sub>The images are rendered from the script's own drawing code using the EdgeTX
drawing rules and stock fonts (`tools/screenshots/`); they are not photos.</sub>

## Requirements

| | |
|---|---|
| Firmware | EdgeTX 2.11 |
| Screen | monochrome 128 × 64 |
| Tested on | FrSky X-Lite Pro, EdgeTX 2.11.7 |
| Telemetry | sensors `Alt`, `RxBt`, source `RSSI` |

Other radios with a monochrome 128 × 64 screen on EdgeTX 2.11 will most likely
work, but the script has not been tested on them. If you try one, please report
it in an [issue](https://github.com/aw3l3ss/edgetx-f3k-timer/issues).

## Installation

1. Download `edgetx-f3k-timer-vX.Y.Z.zip` from the
   [latest release](https://github.com/aw3l3ss/edgetx-f3k-timer/releases/latest).
2. Copy the `SCRIPTS` and `SOUNDS` folders from the archive to the root of the
   SD card, replacing files. `SOUNDS/ru/` holds the official EdgeTX Russian
   voice pack v2.11.4 (the same one EdgeTX Buddy installs) plus the `f3k/`
   folder with the script's phrases. If you already have a Russian pack, or a
   custom one, copy only `SCRIPTS` and `SOUNDS/ru/f3k`.
3. **When updating**, delete `SCRIPTS/TELEMETRY/f3k.luac`, `f3kscr.luac` and
   `f3kcfg.luac` from the card. Otherwise the radio keeps running the old code.
4. `RADIO SETUP` → `Voice language` → **Russian**.
5. `MODEL` → `DISPLAY` → screen 1 → type **Script** → **f3k**.

After installation the card contains:

```
SCRIPTS/TELEMETRY/f3k.lua      core: timers, sound, switches, sensors
SCRIPTS/TELEMETRY/f3kscr.lua   main screen module
SCRIPTS/TELEMETRY/f3kcfg.lua   settings menu module
SCRIPTS/f3k.cfg                settings file (created automatically)
SOUNDS/ru/f3k/*.wav            the script's phrases
```

The version is shown in the settings menu header (`v1.0`). If it does not change
after an update, the radio is running a stale `.luac`.

## Model setup

- **Timer1** is the flight stopwatch. Resetting it on the launch flight mode is
  set up in the model itself. The script only reads, shows and announces it.
- **Timer1 and Timer2:** turn `Minute call` off and set `Count down` to
  `Silent`. Otherwise the radio duplicates the script's voice.
- **Flight modes** are announced by name: `Cruise`, `Start`, `Speed`, `Therm`
  and `Brake` map to phrases in `SOUNDS/ru/f3k/`. For any other mode name the
  script plays `SOUNDS/ru/f3k/<name>.wav` if it exists.
- **Switches** default to `SE` for start and pause and `SF` to ask for the
  remaining time. Any switch found on the radio can be chosen in the settings.

## Controls

| Action | Control |
|---|---|
| Start / pause working time | **SE** (`START KEY`) |
| Announce remaining time | **SF** (`ASK KEY`) |
| Open settings | **ENTER** on the main screen |
| Select / change item | up-down, **ENTER** |
| Save and exit | **EXIT** |

Long presses are never used: on the X-Lite Pro the radio menu captures them.

### Working time

```
power on ──► PAUSE
               │  SE
               ▼
            PREROLL   spoken 10…1, label START
               │  automatically → "round start"
               ▼
            WINDOW    10:00 → 00:00, label WINDOW
               │  00:00 → "round over"
               ▼
            PAUSE  ──SE──► preroll again
```

The working time is counted inside the script from the radio clock, and no
reset special function is needed. Pressing SE while it runs pauses it, the next
press starts again from the preroll.

## FAI and TRAIN

In **FAI** altitude is never shown or announced, and the altitude sensor is not
even read. Getting into TRAIN by accident is made impossible:

- FAI is set on **every** model load and is never saved to the settings file;
- to enable TRAIN: settings → `ENTER` on `MODE` → on the full-screen warning
  move the cursor from **NO** to **YES** → `ENTER`;
- back to FAI takes one press;
- in TRAIN the whole right block is inverted (a black field you notice from
  the corner of your eye) and flashes for 5 seconds after enabling.

## Screen

| State | What you see |
|---|---|
| Header | transmitter charge, model name, RSSI |
| Working time running | large countdown, label `WINDOW` |
| Last minute | the zone inverts once per second, digits readable in both phases |
| Waiting | inverted `PAUSE` tag instead of digits |
| Preroll | large countdown to the start, label `START` |
| No telemetry | blinking `NO SIGNAL`, `R--` |
| Link lost in flight | values are kept, only RSSI blinks |
| Script error | an `ERR` frame with a location tag and text, the script keeps running |

## Settings

`ENTER` opens the menu, `EXIT` saves to `/SCRIPTS/f3k.cfg`.

| Item | Values | Default | Meaning |
|---|---|---|---|
| `MODE` | FAI / TRAIN | FAI | mode, never saved |
| `WINDOW` | 3:00 … 12:00 | 10:00 | working time |
| `PREROLL` | 0, 5, 10, 15, 20, 30 s | 10 s | countdown before the round starts |
| `CALLS` | RARE / NORM / FULL | RARE | working-time callout profile |
| `FLT CALL` | OFF / 15 / 30 / 60 s | 30 s | flight stopwatch callout step |
| `LAUNCH` | ON / OFF | ON | launch height (TRAIN only) |
| `RX BATT` | ON / OFF | ON | show the glider battery |
| `RX CELLS` | 1S / 2S | 2S | cells in the glider battery |
| `START KEY` | switches on the radio | SE | start and pause |
| `ASK KEY` | switches on the radio | SF | ask for remaining time |
| `HAPTIC` | OFF / 5 / 10 / 15 / 20 | 10 | vibration on flight mode change |
| `SAY MODE` | ON / OFF | ON | announce FAI / TRAIN |
| `SAY FM` | ON / OFF | ON | announce flight mode changes |

`START KEY` and `ASK KEY` only cycle through switches actually found on the radio
at power-up. `SAY FM` turns off only the voice, the vibration stays.

`CALLS` profiles:

| Profile | Marks, seconds | Whole minutes |
|---|---|---|
| `RARE` | 60, 30, 15, 10…1, 0 | no |
| `NORM` | 60, 30, 15, 10…1, 0 | yes |
| `FULL` | 90, 60, 45, 30, 20, 15, 10…1, 0 | yes |

"Round start" and "round over" are spoken in every profile.

## Voice

The script's phrases use the same voice as the official EdgeTX Russian pack
(Microsoft Svetlana), so "thirty seconds" from the system pack and "to the end of
the round" from the script sound like one sentence.

| File in `SOUNDS/ru/f3k/` | Meaning |
|---|---|
| `rstart.wav` | round start |
| `rend.wav` | round over |
| `tur.wav` | to the end of the round |
| `fai.wav` | FAI mode |
| `train.wav` | training mode |
| `cruise.wav` · `start.wav` · `speed.wav` · `therm.wav` · `brake.wav` | cruise · launch · speed · thermal · brake |

Working time is always followed by "to the end of the round", so it cannot be
confused with the flight stopwatch. The last 10 seconds are bare numbers.

## Troubleshooting

| Symptom | Cause and fix |
|---|---|
| All numbers are silent, the script's phrases play | `Voice language` is not Russian: system sounds come from `SOUNDS/<language>/` |
| Nothing changed after an update | a stale `.luac` is on the card: delete `f3k*.luac` in `SCRIPTS/TELEMETRY/` |
| `._*` files appeared on the card | copied with Finder on macOS. Clean up with `dot_clean /Volumes/<card>` |
| An `ERR` frame at the bottom | a script error: copy the tag and text into an [issue](https://github.com/aw3l3ss/edgetx-f3k-timer/issues/new/choose) |
| The voice is doubled | `Minute call` or a voice `Count down` is on for Timer1 or Timer2 |

## Development

```sh
./test/run.sh                                        # syntax, linter, 217 tests
python3 -m unittest discover -s tools -p 'test_*.py' # tools
python3 -m unittest discover -s tools/screenshots -p 'test_*.py'
```

You need `lua` and `luac` (5.2 or newer) and `python3`. The tools also need
`ffmpeg` and `pip install -r tools/requirements.txt`.

| Path | Purpose |
|---|---|
| `sdcard/` | files in the exact SD card layout |
| `test/harness.lua` | EdgeTX API stubs: screen, sound, telemetry, switches, clock, files |
| `test/test_f3k.lua` | modes, working time, sound, settings, robustness |
| `test/lint.py` | calls before declaration and undeclared calls |
| `tools/build_sounds.py` | voices `sounds/f3k-ru.csv` into `sdcard/SOUNDS/ru/f3k/` |
| `tools/screenshots/` | screen renderer: `capture.lua` records `lcd.*` calls, `render.py` draws PNGs |
| `tools/package.sh` | release archive: scripts, phrases and the official pack, sha256-checked |

### Why three files

Lua memory on monochrome radios is tight, so the telemetry script is split into
modules loaded on demand:

- `f3k.lua` — core: timers, sound, working time, sensor and switch polling,
  reading settings. Always in memory;
- `f3kscr.lua` — the main screen. Draws from a table the core fills in;
- `f3kcfg.lua` — the settings menu and saving.

Exactly one module is loaded at a time: entering the menu unloads the screen and
vice versa, followed by `collectgarbage()`.

Releases are automatic: a `vX.Y.Z` tag runs the checks, `tools/package.sh` and
publishes the archive with notes from the [CHANGELOG](CHANGELOG.md). See
[CONTRIBUTING](CONTRIBUTING.md) to propose a change.

## License

The code and the script's phrases are released under the [MIT](LICENSE) license.
The official EdgeTX Russian voice pack bundled in the release archive is GPL-2.0,
see [NOTICE](NOTICE.md).
