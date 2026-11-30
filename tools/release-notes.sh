#!/bin/sh
# Текст релиза: раздел CHANGELOG для версии — без заголовка и без ссылок.
#
#   tools/release-notes.sh 1.0.0 [CHANGELOG.md]
#
# Код выхода 1, если такой версии в CHANGELOG нет.
set -eu
VERSION=${1:?usage: tools/release-notes.sh <version> [changelog]}
FILE=${2:-$(dirname "$0")/../CHANGELOG.md}

awk -v head="## [$VERSION]" '
  index($0, head) == 1 { found = 1; on = 1; next }
  on && (/^## \[/ || /^\[[^]]+\]: /) { on = 0 }
  on { print }
  END { exit found ? 0 : 1 }
' "$FILE"
