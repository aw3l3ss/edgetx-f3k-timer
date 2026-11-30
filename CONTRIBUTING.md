# Как помочь проекту

Спасибо, что хотите улучшить F3K Timer! Ошибки и идеи —
в [issues](https://github.com/aw3l3ss/edgetx-f3k-timer/issues/new/choose),
изменения — пулл-реквестом.

## Подготовка

Нужны `lua` и `luac` 5.2 или новее (`brew install lua`, `apt install lua5.4`)
и `python3`. Для озвучки и картинок ещё `ffmpeg` и
`pip install -r tools/requirements.txt`.

## Проверки

```sh
./test/run.sh                                        # синтаксис, линтер, тесты скрипта
python3 -m unittest discover -s tools -p 'test_*.py' # озвучка, архив, CHANGELOG
python3 -m unittest discover -s tools/screenshots -p 'test_*.py'
```

CI гоняет то же самое на Lua 5.2 (как в EdgeTX) и 5.4.

## Правила

- **Изменение поведения — с тестом.** Сначала тест, который падает, потом код.
  Заглушки API EdgeTX лежат в `test/harness.lua`.
- **Память.** Скрипт работает на аппаратуре с тесной Lua-машиной: не тяните
  в ядро то, что нужно только экрану или меню.
- **Высота в FAI недоступна.** Любой доступ к высоте идёт только через `altOn()`.
- **Проверка на аппаратуре** очень ценна: напишите в PR, на какой аппаратуре и
  версии EdgeTX проверяли.
- **Картинки экрана** после изменения отрисовки пересоберите:
  ```sh
  lua tools/screenshots/capture.lua > build/frames.txt
  python3 tools/screenshots/render.py build/frames.txt docs/images
  ```
- **Новая фраза**: строка в `sounds/f3k-ru.csv` и `sounds/f3k-en.csv` (имя до
  6 символов, текст только буквами своего языка, без цифр), затем
  `python3 tools/build_sounds.py --lang ru` и `--lang en`. Фразы озвучиваются
  голосами официальных паков и приводятся к их громкости — проверьте на слух в
  склейке с официальными числами.
- Сообщения коммитов: `тип: что сделано` — `feat`, `fix`, `docs`, `test`,
  `build`, `ci`, `chore`.

## Выпуск версии

1. Обновить метку версии в `sdcard/SCRIPTS/TELEMETRY/f3kcfg.lua` и тест на неё.
2. Добавить раздел версии в `CHANGELOG.md` и `CHANGELOG.en.md` — текст релиза
   собирается из обоих, без английского раздела релиз не выйдет.
3. Тег `vX.Y.Z` — дальше релиз соберёт и опубликует CI.
