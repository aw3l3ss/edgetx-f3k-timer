# Сторонние материалы

## Голосовые паки EdgeTX

Архивы релиза содержат официальные голосовые паки EdgeTX без изменений:
в архиве `-ru` — все файлы `SOUNDS/ru/`, в архиве `-en` — все файлы
`SOUNDS/en/`, кроме папок `f3k/` с фразами скрипта.

- Источник: [EdgeTX/edgetx-sdcard-sounds](https://github.com/EdgeTX/edgetx-sdcard-sounds),
  выпуск [v2.11.4](https://github.com/EdgeTX/edgetx-sdcard-sounds/releases/tag/v2.11.4),
  файлы `edgetx-sdcard-sounds-ru-2.11.4.zip` и `edgetx-sdcard-sounds-en-2.11.4.zip`
- Лицензия: GNU General Public License v2.0, текст ниже и в
  [`LICENSES/GPL-2.0.txt`](LICENSES/GPL-2.0.txt)

В самом репозитории паки не хранятся: `tools/package.sh` скачивает их при
сборке и сверяет sha256.

## Фразы скрипта

Файлы `SOUNDS/ru/f3k/*.wav` озвучены голосом `ru-RU-SvetlanaNeural`, а
`SOUNDS/en/f3k/*.wav` — голосом `en-IE-EmilyNeural`, теми же, что и
официальные паки. Фразы распространяются вместе с кодом под лицензией MIT
(см. [`LICENSE`](LICENSE)). Пересборка: `tools/build_sounds.py --lang ru|en`.

---

# Third-party material

The release archives bundle the official EdgeTX voice packs unmodified: the
`-ru` archive has everything under `SOUNDS/ru/`, the `-en` archive everything
under `SOUNDS/en/`, except the `f3k/` folders with the script's phrases. They
come from EdgeTX/edgetx-sdcard-sounds v2.11.4 and are licensed under GPL-2.0
(full text below). The script's own phrases in `SOUNDS/*/f3k/` use the same
voices as the official packs and are MIT-licensed together with the code.
