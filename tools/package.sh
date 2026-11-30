#!/bin/sh
# Архивы для SD-карты, по одному на язык: скрипты, фразы скрипта этого языка
# и официальный голосовой пак EdgeTX этого языка.
#
#   tools/package.sh v1.1.0          ->  dist/edgetx-f3k-timer-v1.1.0-ru.zip
#                                        dist/edgetx-f3k-timer-v1.1.0-en.zip
#   tools/package.sh v1.1.0 en       ->  только английский
#
# Официальные паки скачиваются в .cache/ один раз и сверяются по sha256;
# все паки проверяются до сборки, так что при ошибке не появляется ни один
# архив. Переменные для проверок и офлайн-сборки:
#   EDGETX_RU_ZIP, EDGETX_EN_ZIP        путь к уже скачанному архиву пака
#   EDGETX_RU_SHA256, EDGETX_EN_SHA256  ожидаемый sha256 этого архива
#   DIST_DIR                            куда положить результат (dist)
#   SDCARD_DIR                          откуда брать скрипты и фразы (sdcard)
set -eu
cd "$(dirname "$0")/.."

VERSION=${1:?usage: tools/package.sh <version> [ru] [en]}
shift
LANGS=${*:-ru en}
PACK_VERSION=2.11.4
DIST=${DIST_DIR:-dist}
SDCARD=${SDCARD_DIR:-sdcard}

pack_zip() {
  case $1 in
    ru) echo "${EDGETX_RU_ZIP:-.cache/edgetx-sdcard-sounds-ru-$PACK_VERSION.zip}" ;;
    en) echo "${EDGETX_EN_ZIP:-.cache/edgetx-sdcard-sounds-en-$PACK_VERSION.zip}" ;;
  esac
}
pack_sha() {
  case $1 in
    ru) echo "${EDGETX_RU_SHA256:-7ad752ba9e90dab4f439cf74cab413c7e24614b938d65cf1f6258200e09d9e3c}" ;;
    en) echo "${EDGETX_EN_SHA256:-5847222c6c2bd1174770d4658a3cc953695d442435baab1bd20dab8341d287ee}" ;;
  esac
}
sha256() {
  if command -v sha256sum >/dev/null 2>&1; then sha256sum "$1" | cut -d' ' -f1
  else shasum -a 256 "$1" | cut -d' ' -f1; fi
}

# 1. все языки известны, все паки на месте и целые
for lang in $LANGS; do
  case $lang in
    ru|en) ;;
    *) echo "package: неизвестный язык '$lang', есть ru и en" >&2; exit 1 ;;
  esac
  zip=$(pack_zip "$lang")
  if [ ! -f "$zip" ]; then
    mkdir -p "$(dirname "$zip")"
    curl -fsSL -o "$zip.part" \
      "https://github.com/EdgeTX/edgetx-sdcard-sounds/releases/download/v$PACK_VERSION/edgetx-sdcard-sounds-$lang-$PACK_VERSION.zip"
    mv -f "$zip.part" "$zip"
  fi
  actual=$(sha256 "$zip")
  if [ "$actual" != "$(pack_sha "$lang")" ]; then
    echo "package: sha256 $zip = $actual, ожидалось $(pack_sha "$lang")" >&2
    exit 1
  fi
done

STAGE=$(mktemp -d)
trap 'rm -rf "$STAGE"' EXIT
mkdir -p "$DIST"
DIST_ABS=$(cd "$DIST" && pwd)

# 2. сборка по языкам
for lang in $LANGS; do
  PKG="$STAGE/$lang/pkg"
  mkdir -p "$STAGE/$lang/official"
  unzip -q "$(pack_zip "$lang")" -d "$STAGE/$lang/official"
  mkdir -p "$PKG/SOUNDS" "$PKG/SCRIPTS/TELEMETRY"
  # из официального архива берём только SOUNDS/<язык>
  cp -R "$STAGE/$lang/official/SOUNDS/$lang" "$PKG/SOUNDS/$lang"

  cp -f "$SDCARD/SCRIPTS/TELEMETRY/f3k.lua" "$SDCARD/SCRIPTS/TELEMETRY/f3kscr.lua" \
        "$SDCARD/SCRIPTS/TELEMETRY/f3kcfg.lua" "$PKG/SCRIPTS/TELEMETRY/"
  mkdir -p "$PKG/SOUNDS/$lang/f3k"
  cp -f "$SDCARD/SOUNDS/$lang/f3k/"*.wav "$PKG/SOUNDS/$lang/f3k/"

  cp -f LICENSE "$PKG/LICENSE.txt"
  { cat NOTICE.md; printf '\n\n'; cat LICENSES/GPL-2.0.txt; } > "$PKG/NOTICE.txt"

  # мусор macOS и кэш прошивки на карту не нужен
  find "$PKG" \( -name '._*' -o -name '.DS_Store' -o -name '*.luac' \) -exec rm -f {} +

  OUT="$DIST_ABS/edgetx-f3k-timer-$VERSION-$lang.zip"
  rm -f "$OUT"
  (cd "$PKG" && COPYFILE_DISABLE=1 zip -q -r -X "$OUT" SCRIPTS SOUNDS LICENSE.txt NOTICE.txt)
  echo "$DIST/edgetx-f3k-timer-$VERSION-$lang.zip"
done
