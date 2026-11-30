#!/bin/sh
# Архив для SD-карты: скрипты, фразы скрипта и официальный русский пак EdgeTX.
#
#   tools/package.sh v1.0.0   ->  dist/edgetx-f3k-timer-v1.0.0.zip
#
# Официальный пак скачивается в .cache/ один раз и сверяется по sha256.
# Переменные для проверок и офлайн-сборки:
#   EDGETX_RU_ZIP     путь к уже скачанному архиву пака
#   EDGETX_RU_SHA256  ожидаемый sha256 этого архива
#   DIST_DIR          куда положить результат (по умолчанию dist)
set -eu
cd "$(dirname "$0")/.."

VERSION=${1:?usage: tools/package.sh <version>}
RU_VERSION=2.11.4
RU_URL="https://github.com/EdgeTX/edgetx-sdcard-sounds/releases/download/v$RU_VERSION/edgetx-sdcard-sounds-ru-$RU_VERSION.zip"
RU_ZIP=${EDGETX_RU_ZIP:-.cache/edgetx-sdcard-sounds-ru-$RU_VERSION.zip}
RU_SHA256=${EDGETX_RU_SHA256:-7ad752ba9e90dab4f439cf74cab413c7e24614b938d65cf1f6258200e09d9e3c}
DIST=${DIST_DIR:-dist}
NAME="edgetx-f3k-timer-$VERSION"

sha256() {
  if command -v sha256sum >/dev/null 2>&1; then sha256sum "$1" | cut -d' ' -f1
  else shasum -a 256 "$1" | cut -d' ' -f1; fi
}

if [ ! -f "$RU_ZIP" ]; then
  mkdir -p "$(dirname "$RU_ZIP")"
  curl -fsSL -o "$RU_ZIP.part" "$RU_URL"
  mv -f "$RU_ZIP.part" "$RU_ZIP"
fi
actual=$(sha256 "$RU_ZIP")
if [ "$actual" != "$RU_SHA256" ]; then
  echo "package: sha256 $RU_ZIP = $actual, ожидалось $RU_SHA256" >&2
  exit 1
fi

STAGE=$(mktemp -d)
trap 'rm -rf "$STAGE"' EXIT
PKG="$STAGE/pkg"

# из официального архива берём только SOUNDS/ru
unzip -q "$RU_ZIP" -d "$STAGE/ru"
mkdir -p "$PKG/SOUNDS" "$PKG/SCRIPTS/TELEMETRY"
cp -R "$STAGE/ru/SOUNDS/ru" "$PKG/SOUNDS/ru"

cp -f sdcard/SCRIPTS/TELEMETRY/f3k.lua sdcard/SCRIPTS/TELEMETRY/f3kscr.lua \
      sdcard/SCRIPTS/TELEMETRY/f3kcfg.lua "$PKG/SCRIPTS/TELEMETRY/"
mkdir -p "$PKG/SOUNDS/ru/f3k"
cp -f sdcard/SOUNDS/ru/f3k/*.wav "$PKG/SOUNDS/ru/f3k/"

cp -f LICENSE "$PKG/LICENSE.txt"
{ cat NOTICE.md; printf '\n\n'; cat LICENSES/GPL-2.0.txt; } > "$PKG/NOTICE.txt"

# мусор macOS и кэш прошивки на карту не нужен
find "$PKG" \( -name '._*' -o -name '.DS_Store' -o -name '*.luac' \) -exec rm -f {} +

mkdir -p "$DIST"
OUT="$(cd "$DIST" && pwd)/$NAME.zip"
rm -f "$OUT"
(cd "$PKG" && COPYFILE_DISABLE=1 zip -q -r -X "$OUT" SCRIPTS SOUNDS LICENSE.txt NOTICE.txt)
echo "$DIST/$NAME.zip"
