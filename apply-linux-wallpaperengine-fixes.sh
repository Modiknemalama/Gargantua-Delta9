#!/usr/bin/env bash
set -euo pipefail

HERE="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
ENGINE_DIR="${1:-${HOME}/src/linux-wallpaperengine}"
PATCH_FILE="$HERE/patches/linux-wallpaperengine-hdr-x11.patch"

if [[ ! -d "$ENGINE_DIR/.git" ]]; then
  echo "Не найден Git-клон linux-wallpaperengine: $ENGINE_DIR" >&2
  echo "Передайте путь к каталогу исходников первым аргументом." >&2
  exit 2
fi
if [[ ! -f "$PATCH_FILE" ]]; then
  echo "Не найден патч: $PATCH_FILE" >&2
  exit 2
fi

if git -C "$ENGINE_DIR" apply --reverse --check "$PATCH_FILE" >/dev/null 2>&1; then
  echo "Исправления уже применены: $ENGINE_DIR"
  exit 0
fi

if ! git -C "$ENGINE_DIR" apply --check "$PATCH_FILE"; then
  echo "Патч не подходит к текущему состоянию исходников. Ничего не изменено." >&2
  echo "Проверьте версию linux-wallpaperengine и локальные изменения." >&2
  exit 1
fi

git -C "$ENGINE_DIR" apply "$PATCH_FILE"
echo "Применены исправления HDR-буферов и X11-поиска окна."
echo "Исходники: $ENGINE_DIR"
echo "Следующий шаг: собрать движок командой xmake в этом каталоге."
