# Сторонние материалы

## Русский голосовой пак EdgeTX

Архив релиза содержит официальный русский голосовой пак EdgeTX без изменений:
все файлы `SOUNDS/ru/`, кроме папки `SOUNDS/ru/f3k/`.

- Источник: [EdgeTX/edgetx-sdcard-sounds](https://github.com/EdgeTX/edgetx-sdcard-sounds),
  выпуск [v2.11.4](https://github.com/EdgeTX/edgetx-sdcard-sounds/releases/tag/v2.11.4),
  файл `edgetx-sdcard-sounds-ru-2.11.4.zip`
- Лицензия: GNU General Public License v2.0, текст ниже и в
  [`LICENSES/GPL-2.0.txt`](LICENSES/GPL-2.0.txt)

В самом репозитории пак не хранится: `tools/package.sh` скачивает его при
сборке и сверяет sha256.

## Фразы скрипта

Файлы `SOUNDS/ru/f3k/*.wav` озвучены голосом `ru-RU-SvetlanaNeural`, тем же,
что и официальный пак, и распространяются вместе с кодом под лицензией MIT
(см. [`LICENSE`](LICENSE)). Пересборка: `tools/build_sounds.py`.

---

# Third-party material

The release archive bundles the official EdgeTX Russian voice pack unmodified
(everything under `SOUNDS/ru/` except `SOUNDS/ru/f3k/`), taken from
EdgeTX/edgetx-sdcard-sounds v2.11.4 and licensed under GPL-2.0 (full text
below). The script's own phrases in `SOUNDS/ru/f3k/` use the same voice and are
MIT-licensed together with the code.
