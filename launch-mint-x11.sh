#!/usr/bin/env bash
set -euo pipefail

HERE="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
ENGINE="${LINUX_WALLPAPERENGINE_BIN:-linux-wallpaperengine}"
LOCAL_ASSETS="$HERE/assets"

if [[ "${XDG_SESSION_TYPE:-}" != "x11" ]]; then
  echo "Нужна сессия X11 для глобального отслеживания мыши в Cinnamon." >&2
  echo "Текущий тип сессии: ${XDG_SESSION_TYPE:-не определён}" >&2
  exit 2
fi
if ! command -v "$ENGINE" >/dev/null 2>&1; then
  echo "Не найден $ENGINE. Соберите Linux Vulkan-движок скриптом build-vulkan-engine-mint.sh." >&2
  exit 127
fi
if ! command -v xrandr >/dev/null 2>&1; then
  echo "Не найден xrandr; установите x11-xserver-utils." >&2
  exit 127
fi
if [[ ! -d "$LOCAL_ASSETS" ]]; then
  echo "Не найдена локальная папка assets: $LOCAL_ASSETS" >&2
  exit 1
fi

# Primary connected output, or the first connected output as a fallback.
read -r OUT_NAME MODE < <(xrandr --query | awk '
  / connected primary / {
    for(i=1;i<=NF;i++) if($i ~ /^[0-9]+x[0-9]+\+[0-9]+\+[0-9]+$/) {print $1, $i; found=1; exit}
  }
  / connected / && !fallback {
    for(i=1;i<=NF;i++) if($i ~ /^[0-9]+x[0-9]+\+[0-9]+\+[0-9]+$/) fallback=$1" "$i
  }
  END {if(!found && fallback) print fallback}
')
if [[ -z "${OUT_NAME:-}" || -z "${MODE:-}" ]]; then
  echo "Не удалось определить монитор и разрешение через xrandr." >&2
  exit 1
fi

WIDTH="${MODE%%x*}"
REST="${MODE#*x}"
HEIGHT="${REST%%+*}"
# Preserve original CFG.scale=0.55, with even render-target dimensions.
RW=$(( (WIDTH * 55 + 50) / 100 )); RH=$(( (HEIGHT * 55 + 50) / 100 ))
RW=$(( RW - RW % 2 )); RH=$(( RH - RH % 2 ))

ARGS=(--fps 60 --pointer x11 --resolution "${RW}x${RH}" --scaling fill
      --screen-root "$OUT_NAME" --layer bottom --transition none
      --assets-dir "$LOCAL_ASSETS" --no-web-devtools)

echo "GARGANTUA native Vulkan: $OUT_NAME ${WIDTH}x${HEIGHT} → ${RW}x${RH} @ 60 FPS"
echo "Все ресурсы сцены загружаются локально из комплекта."
exec "$ENGINE" "${ARGS[@]}" "$HERE"
