# Changelog

[Русский](CHANGELOG.md) · **English**

All notable changes to this project. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/), versions follow
[Semantic Versioning](https://semver.org/).

## [1.1.0] - 2026-11-30

### Added

- The script's phrases in English (`SOUNDS/en/f3k/`) in the voice of the
  official EdgeTX English pack (Emily): "Start of working time",
  "… remaining", "End of working time", modes and flight modes.
- The phrase language follows the radio's `Voice language`: a Russian voice
  gets Russian phrases, any other gets English. If the radio does not report a
  language, Russian is used, as in 1.0.
- Per-language release archives: `-ru.zip` and `-en.zip`, each with the
  official pack for its language.

### Changed

- The script's phrases now match the loudness of the official packs: they used
  to be 5–7 dB quieter than the system numbers.

### Fixed

- Settings menu header: with 100 KB of free memory or more the label overlapped
  `EXIT=SAVE`; memory is now shown capped at `99K`.
- `tools/screenshots/render.py` prints its own usage when run without arguments.
- The release archive test no longer writes temporary files into `sdcard/`.

## [1.0.0] - 2026-11-30

First public release.

### Added

- Two large timers in a custom seven-segment font: the flight stopwatch
  (radio Timer1) and the working time.
- The working time is run by the script itself: a start/pause switch (SE by
  default), a spoken preroll countdown, "round start", "round over".
- FAI and TRAIN modes: in FAI altitude is never shown, announced or read; FAI
  is set on every model load, TRAIN only after confirmation.
- RARE / NORM / FULL working-time callout profiles, the "to the end of the
  round" tail, asking for the remaining time with a separate switch (SF by
  default).
- Flight stopwatch callouts with a selectable step, launch height in TRAIN and
  flight mode changes; vibration on mode change.
- Transmitter (Li-Ion) and glider (LiPo, 1S/2S) charge from discharge curves.
- Settings menu saved to `/SCRIPTS/f3k.cfg`, switches stored by name, older file
  formats migrated automatically.
- Fault tolerance: an error does not stop the script, an `ERR` frame shows where
  it happened; values are kept if telemetry is lost in flight.
- Script phrases in the voice of the official EdgeTX Russian pack; a release
  archive with that pack.

[1.1.0]: https://github.com/aw3l3ss/edgetx-f3k-timer/releases/tag/v1.1.0
[1.0.0]: https://github.com/aw3l3ss/edgetx-f3k-timer/releases/tag/v1.0.0
