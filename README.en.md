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

## Features

- **Two large timers.** Flight stopwatch and working time in custom
  seven-segment digits, readable in bright sun at arm's length.
- **The script runs the working time itself.** One button: a spoken preroll
  countdown, "start of working time", countdown to zero, "end of working
  time". Pressing again pauses.
- **FAI and TRAIN.** In competition, altitude is never shown or announced,
  because that means disqualification. FAI is on after every model load, and
  training mode needs explicit confirmation.
- **Voice in English and Russian.** Remaining working time ("two minutes
  remaining"), the last 10 seconds spoken, flight mode changes, launch height
  (TRAIN only), three callout profiles. The phrase language follows the radio's
  voice language automatically.
- **Discharge-curve batteries.** The transmitter (Li-Ion) is shown in percent,
  the glider (LiPo) in volts and percent. Low values blink.
- **Persistent settings.** Settings live in `/SCRIPTS/f3k.cfg`, and switches are
  stored by name. Older file formats are migrated automatically.
- **Memory-friendly.** A core plus two on-demand modules: only one screen is in
  RAM at any time.

<table>
  <tr>
    <td align="center"><img src="docs/images/preroll.png" width="256" alt="Preroll"><br><sub>Preroll: countdown to the start of working time</sub></td>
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

1. From the [latest release](https://github.com/aw3l3ss/edgetx-f3k-timer/releases/latest)
   download the archive for your language: `edgetx-f3k-timer-vX.Y.Z-en.zip`
   (English) or `edgetx-f3k-timer-vX.Y.Z-ru.zip` (Russian).
2. Copy the `SCRIPTS` and `SOUNDS` folders from the archive to the root of the
   SD card, replacing files. `SOUNDS/en/` (or `SOUNDS/ru/`) holds the official
   EdgeTX voice pack v2.11.4 for that language (the same one EdgeTX Buddy
   installs) plus the `f3k/` folder with the script's phrases. If you already
   have that pack, or a custom one, copy only `SCRIPTS` and
   `SOUNDS/<language>/f3k`.
3. **When updating**, delete `SCRIPTS/TELEMETRY/f3k.luac`, `f3kscr.luac` and
   `f3kcfg.luac` from the card. Otherwise the radio keeps running the old code.
4. `RADIO SETUP` → `Voice language` → **English** (or **Russian**). The script
   picks its phrases from this setting: Russian voice — Russian phrases, any
   other — English.
5. `MODEL` → `DISPLAY` → screen 1 → type **Script** → **f3k**.

After installation the card contains:

```
SCRIPTS/TELEMETRY/f3k.lua      core: timers, sound, switches, sensors
SCRIPTS/TELEMETRY/f3kscr.lua   main screen module
SCRIPTS/TELEMETRY/f3kcfg.lua   settings menu module
SCRIPTS/f3k.cfg                settings file (created automatically)
SOUNDS/en/f3k/*.wav            the script's phrases (or SOUNDS/ru/f3k/)
```

The version is shown in the settings menu header (`v1.1`). If it does not change
after an update, the radio is running a stale `.luac`.

## Model setup

- **Timer1** is the flight stopwatch. Resetting it on the launch flight mode is
  set up in the model itself. The script only reads, shows and announces it.
- **Timer1 and Timer2:** turn `Minute call` off and set `Count down` to
  `Silent`. Otherwise the radio duplicates the script's voice.
- **Flight modes** are announced by name: `Cruise`, `Start`, `Speed`, `Therm`
  and `Brake` map to phrases in `SOUNDS/<language>/f3k/`. For any other mode
  name the script plays `SOUNDS/<language>/f3k/<name>.wav` if it exists.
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
               │  automatically → "start of working time"
               ▼
            WINDOW    10:00 → 00:00, label WINDOW
               │  00:00 → "end of working time"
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

"Start of working time" and "End of working time" are spoken in every profile.

## Voice

The script takes the phrase language from the radio's `Voice language`: with a
Russian voice it plays `SOUNDS/ru/f3k/`, with any other — `SOUNDS/en/f3k/`. The
phrases use the same voices as the official EdgeTX packs (Emily for English,
Microsoft Svetlana for Russian) at the same loudness, so "thirty seconds" from
the system pack and "remaining" from the script sound like one sentence.

| File | English | Russian |
|---|---|---|
| `rstart.wav` | Start of working time | старт тура |
| `rend.wav` | End of working time | тур окончен |
| `tur.wav` | remaining | до конца тура |
| `fai.wav` | F A I mode | режим эф а и |
| `train.wav` | Training mode | тренировочный режим |
| `cruise.wav` | Cruise | круиз |
| `start.wav` | Launch | взлёт |
| `speed.wav` | Speed | скорость |
| `therm.wav` | Thermal | термик |
| `brake.wav` | Brake | тормоз |

Working time is always followed by "remaining", so it cannot be confused with
the flight stopwatch. The last 10 seconds are bare numbers.

## Troubleshooting

| Symptom | Cause and fix |
|---|---|
| All numbers are silent, the script's phrases play | the pack for your `Voice language` is missing: system sounds come from `SOUNDS/<language>/` |
| Numbers play, the script's phrases are silent | `SOUNDS/<language>/f3k/` is missing: install the release archive for the language set in `Voice language` |
| Nothing changed after an update | a stale `.luac` is on the card: delete `f3k*.luac` in `SCRIPTS/TELEMETRY/` |
| `._*` files appeared on the card | copied with Finder on macOS. Clean up with `dot_clean /Volumes/<card>` |
| An `ERR` frame at the bottom | a script error: copy the tag and text into an [issue](https://github.com/aw3l3ss/edgetx-f3k-timer/issues/new/choose) |
| The voice is doubled | `Minute call` or a voice `Count down` is on for Timer1 or Timer2 |

## Development

```sh
./test/run.sh                                        # syntax, linter, 224 tests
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
| `tools/build_sounds.py` | voices `sounds/f3k-<lang>.csv` into `sdcard/SOUNDS/<lang>/f3k/` (`--lang en` or `ru`) |
| `tools/screenshots/` | screen renderer: `capture.lua` records `lcd.*` calls, `render.py` draws PNGs |
| `tools/package.sh` | per-language release archives: scripts, phrases and the official pack, sha256-checked |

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
publishes the archives with bilingual notes from [CHANGELOG.en](CHANGELOG.en.md) and
[CHANGELOG](CHANGELOG.md) (Russian). See
[CONTRIBUTING](CONTRIBUTING.md) to propose a change.

## License

The code and the script's phrases are released under the [MIT](LICENSE) license.
The official EdgeTX voice packs bundled in the release archives are GPL-2.0, see
[NOTICE](NOTICE.md).
