#!/usr/bin/env bash
set -euo pipefail

HERE="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
ENGINE_DIR="${1:-${HOME}/src/linux-wallpaperengine}"
HDR_PATCH="$HERE/patches/linux-wallpaperengine-hdr-x11.patch"
X11_PATCH="$HERE/patches/linux-wallpaperengine-x11-recursive.patch"

if [[ ! -d "$ENGINE_DIR/.git" ]]; then
  echo "Не найден Git-клон linux-wallpaperengine: $ENGINE_DIR" >&2
  echo "Передайте путь к каталогу исходников первым аргументом." >&2
  exit 2
fi

# Validate both patches before modifying anything. This prevents a half-applied state.
check_patch() {
  local name="$1"
  local patch="$2"
  if git -C "$ENGINE_DIR" apply --reverse --check "$patch" >/dev/null 2>&1; then
    printf '%s: уже применён\n' "$name"
    return 0
  fi
  if ! git -C "$ENGINE_DIR" apply --check "$patch"; then
    echo "$name: патч не подходит к текущему состоянию исходников." >&2
    echo "Ничего не применено. Проверьте версию движка и локальные изменения." >&2
    return 1
  fi
  printf '%s: готов к применению\n' "$name"
  return 2
}

hdr_state=0
x11_state=0
check_patch "HDR" "$HDR_PATCH" || hdr_state=$?
check_patch "X11" "$X11_PATCH" || x11_state=$?

if [[ "$hdr_state" -eq 1 || "$x11_state" -eq 1 ]]; then
  exit 1
fi

if [[ "$hdr_state" -eq 2 ]]; then
  git -C "$ENGINE_DIR" apply "$HDR_PATCH"
  echo "HDR: применён RGBA16F для именованного буфера трассировки."
fi
if [[ "$x11_state" -eq 2 ]]; then
  git -C "$ENGINE_DIR" apply "$X11_PATCH"
  echo "X11: применён рекурсивный поиск окна с резервом WM_NAME."
fi

echo
echo "Готово. Для сборки выполните:"
echo "  cd \"$ENGINE_DIR\""
echo "  xmake"
