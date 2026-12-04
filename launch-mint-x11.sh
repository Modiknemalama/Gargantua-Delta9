#!/usr/bin/env bash
set -euo pipefail

HERE="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
ENGINE="${LINUX_WALLPAPERENGINE_BIN:-linux-wallpaperengine}"
LOCAL_ASSETS="$HERE/assets"
PAUSE_ON_FULLSCREEN="${GARGANTUA_PAUSE_ON_FULLSCREEN:-1}"
POLL_INTERVAL="${GARGANTUA_FULLSCREEN_POLL_INTERVAL:-0.5}"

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
if [[ "$PAUSE_ON_FULLSCREEN" != "0" ]] && ! command -v xprop >/dev/null 2>&1; then
  echo "Не найден xprop; установите пакет x11-utils (sudo apt install x11-utils)." >&2
  echo "Либо временно отключите наблюдение: GARGANTUA_PAUSE_ON_FULLSCREEN=0" >&2
  exit 127
fi
if [[ ! "$POLL_INTERVAL" =~ ^[0-9]+([.][0-9]+)?$ ]]; then
  echo "Некорректный GARGANTUA_FULLSCREEN_POLL_INTERVAL='$POLL_INTERVAL'; используется 0.5 с." >&2
  POLL_INTERVAL="0.5"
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

ENGINE_PID=""
WATCHER_PID=""

cleanup() {
  local status=$?
  trap - EXIT INT TERM

  if [[ -n "$WATCHER_PID" ]]; then
    kill "$WATCHER_PID" 2>/dev/null || true
    wait "$WATCHER_PID" 2>/dev/null || true
  fi

  # Never leave the renderer stopped if the launcher is interrupted or exits.
  if [[ -n "$ENGINE_PID" ]] && kill -0 "$ENGINE_PID" 2>/dev/null; then
    kill -CONT "$ENGINE_PID" 2>/dev/null || true
    kill -TERM "$ENGINE_PID" 2>/dev/null || true
    wait "$ENGINE_PID" 2>/dev/null || true
  fi
  exit "$status"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

has_visible_fullscreen_window() {
  local root_props current_desktop client_line client_ids window window_props window_desktop

  # Read the EWMH client list and current workspace in one X11 query.
  if ! root_props="$(xprop -root _NET_CLIENT_LIST_STACKING _NET_CURRENT_DESKTOP 2>/dev/null)"; then
    return 2
  fi
  if [[ "$root_props" != *"_NET_CLIENT_LIST_STACKING"* || "$root_props" != *"_NET_CURRENT_DESKTOP"* ]]; then
    return 2
  fi

  current_desktop="$(sed -n 's/^_NET_CURRENT_DESKTOP(CARDINAL) = //p' <<< "$root_props" | awk '{print $1}')"
  if [[ -z "$current_desktop" ]]; then
    return 2
  fi

  client_line="$(sed -n '/^_NET_CLIENT_LIST_STACKING(/p' <<< "$root_props" | head -n 1)"
  client_ids="$(grep -oE '0x[[:xdigit:]]+' <<< "$client_line" || true)"

  while IFS= read -r window; do
    [[ -n "$window" ]] || continue
    if ! window_props="$(xprop -id "$window" _NET_WM_STATE _NET_WM_DESKTOP 2>/dev/null)"; then
      continue
    fi

    # Treat a window maximized in both dimensions as fullscreen.
    [[ "$window_props" == *"_NET_WM_STATE_MAXIMIZED_HORZ"* &&
       "$window_props" == *"_NET_WM_STATE_MAXIMIZED_VERT"* ]] || continue
    # A minimized fullscreen window should not keep the wallpaper paused.
    [[ "$window_props" == *"_NET_WM_STATE_HIDDEN"* ]] && continue

    window_desktop="$(sed -n 's/^_NET_WM_DESKTOP(CARDINAL) = //p' <<< "$window_props" | awk '{print $1}')"
    # Include windows on this workspace or sticky windows (all workspaces).
    if [[ -n "$window_desktop" && "$window_desktop" != "$current_desktop" \
          && "$window_desktop" != "4294967295" && "$window_desktop" != "0xffffffff" ]]; then
      continue
    fi
    return 0
  done <<< "$client_ids"

  return 1
}

watch_fullscreen_windows() {
  local paused=0 warned=0 state

  while kill -0 "$ENGINE_PID" 2>/dev/null; do
    if has_visible_fullscreen_window; then
      state=0
    else
      state=$?
    fi

    case "$state" in
      0)
        if (( paused == 0 )); then
          if kill -STOP "$ENGINE_PID" 2>/dev/null; then
            paused=1
            echo "[GARGANTUA] Обнаружено полноэкранное окно — рендеринг приостановлен." >&2
          fi
        fi
        ;;
      1)
        if (( paused == 1 )); then
          if kill -CONT "$ENGINE_PID" 2>/dev/null; then
            paused=0
            echo "[GARGANTUA] Полноэкранных окон больше нет — рендеринг возобновлён." >&2
          fi
        fi
        ;;
      *)
        if (( warned == 0 )); then
          echo "[GARGANTUA] Не удалось прочитать состояние окон X11; текущее состояние рендерера сохранено." >&2
          warned=1
        fi
        ;;
    esac

    sleep "$POLL_INTERVAL"
  done

  if (( paused == 1 )); then
    kill -CONT "$ENGINE_PID" 2>/dev/null || true
  fi
}

echo "GARGANTUA native Vulkan: $OUT_NAME ${WIDTH}x${HEIGHT} → ${RW}x${RH} @ 60 FPS"
echo "Все ресурсы сцены загружаются локально из комплекта."
if [[ "$PAUSE_ON_FULLSCREEN" != "0" ]]; then
  echo "Пауза при полноэкранных окнах включена (проверка каждые ${POLL_INTERVAL} с)."
else
  echo "Пауза при полноэкранных окнах отключена через GARGANTUA_PAUSE_ON_FULLSCREEN=0."
fi

"$ENGINE" "${ARGS[@]}" "$HERE" &
ENGINE_PID=$!

if [[ "$PAUSE_ON_FULLSCREEN" != "0" ]]; then
  (
    trap - EXIT INT TERM
    watch_fullscreen_windows
  ) &
  WATCHER_PID=$!
fi

if wait "$ENGINE_PID"; then
  ENGINE_STATUS=0
else
  ENGINE_STATUS=$?
fi
exit "$ENGINE_STATUS"
