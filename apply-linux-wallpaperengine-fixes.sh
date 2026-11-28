#!/usr/bin/env bash
set -euo pipefail

HERE="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
ENGINE_DIR="${1:-${HOME}/src/linux-wallpaperengine}"
PATCH_FILE="$HERE/patches/linux-wallpaperengine-hdr-x11.patch"
if [[ ! -d "$ENGINE_DIR/.git" ]]; then
  echo "Не найден Git-клон linux-wallpaperengine: $ENGINE_DIR" >&2
  exit 2
fi
if git -C "$ENGINE_DIR" apply --reverse --check "$PATCH_FILE" >/dev/null 2>&1; then
  echo "HDR-патч уже применён."
else
  git -C "$ENGINE_DIR" apply --check "$PATCH_FILE"
  git -C "$ENGINE_DIR" apply "$PATCH_FILE"
  echo "Применён HDR-патч промежуточных эффектов."
fi
if git -C "$ENGINE_DIR" apply --reverse --check "$HERE/patches/linux-wallpaperengine-x11-recursive.patch" >/dev/null 2>&1; then
  echo "X11-патч уже применён."
else
  git -C "$ENGINE_DIR" apply --check "$HERE/patches/linux-wallpaperengine-x11-recursive.patch"
  git -C "$ENGINE_DIR" apply "$HERE/patches/linux-wallpaperengine-x11-recursive.patch"
  echo "Применён X11-патч поиска вложенного окна."
fi
echo "Готово. Перейдите в $ENGINE_DIR и выполните: xmake"
