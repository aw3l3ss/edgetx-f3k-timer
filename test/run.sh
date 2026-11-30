#!/bin/sh
# Прогон всей проверки: синтаксис -> линтер -> тесты.
# Требует lua, luac и python3. Запускается из любого места.
cd "$(dirname "$0")/.." || exit 1
export SP="$(pwd)/test"
SRC="sdcard/SCRIPTS/TELEMETRY"

echo "== синтаксис =="
for f in "$SRC"/f3k.lua "$SRC"/f3kscr.lua "$SRC"/f3kcfg.lua; do
  luac -p "$f" || exit 1
  echo "  ok  $f"
done

echo "== линтер (порядок объявлений, необъявленные вызовы) =="
python3 test/lint.py "$SRC"/f3k.lua "$SRC"/f3kscr.lua "$SRC"/f3kcfg.lua || exit 1

echo "== тесты =="
lua test/test_f3k.lua     || exit 1
lua test/test_sensors.lua || exit 1
echo "ВСЁ ЗЕЛЁНОЕ"
