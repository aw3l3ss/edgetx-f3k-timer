#!/bin/sh
# Текст релиза на двух языках: раздел версии из CHANGELOG.md (русский) и из
# CHANGELOG.en.md (английский) — без заголовков версий и без ссылок.
#
#   tools/release-notes.sh 1.1.0 [CHANGELOG.md] [CHANGELOG.en.md]
#
# Код выхода 1, если версии нет хотя бы в одном журнале: релиз не должен
# выйти на одном языке.
set -eu
VERSION=${1:?usage: tools/release-notes.sh <version> [changelog-ru] [changelog-en]}
DIR=$(dirname "$0")/..
RU=${2:-$DIR/CHANGELOG.md}
EN=${3:-$DIR/CHANGELOG.en.md}

section() {
  awk -v head="## [$VERSION]" '
    index($0, head) == 1 { found = 1; on = 1; next }
    on && (/^## \[/ || /^\[[^]]+\]: /) { on = 0 }
    on { print }
    END { exit found ? 0 : 1 }
  ' "$1"
}

ru=$(section "$RU") || { echo "release-notes: нет версии $VERSION в $RU" >&2; exit 1; }
en=$(section "$EN") || { echo "release-notes: нет версии $VERSION в $EN" >&2; exit 1; }
printf '## Русский\n%s\n\n## English\n%s\n' "$ru" "$en"
