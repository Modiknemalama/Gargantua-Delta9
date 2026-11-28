#!/usr/bin/env bash
set -euo pipefail

# Linux Vulkan renderer dependencies only. No Steam or Windows Wallpaper Engine.
sudo apt update
sudo apt install -y build-essential pkg-config git curl ca-certificates \
  libvulkan-dev mesa-vulkan-drivers vulkan-tools x11-xserver-utils x11-utils \
  libx11-dev libxcursor-dev libxi-dev libxrandr-dev \
  libavformat-dev libavcodec-dev libavutil-dev libswscale-dev libswresample-dev \
  libva-dev libdrm-dev libpulse-dev

if ! command -v xmake >/dev/null 2>&1; then
  echo 'Установите xmake с https://xmake.io/ и повторите запуск.' >&2
  exit 1
fi
if ! command -v slangc >/dev/null 2>&1; then
  echo 'Установите slangc из официальных релизов Slang: https://github.com/shader-slang/slang/releases' >&2
  exit 1
fi
WORK="${HOME}/src/linux-wallpaperengine-vulkan"
mkdir -p "$(dirname "$WORK")"
if [[ ! -d "$WORK/.git" ]]; then
  git clone --recurse-submodules https://github.com/AzPepoze/linux-wallpaperengine.git "$WORK"
fi
cd "$WORK"
git pull --ff-only
xmake
sudo install -Dm755 bin/release/linux-wallpaperengine /usr/local/bin/linux-wallpaperengine
printf '\nГотово. Проверка Vulkan: vulkaninfo --summary\n'
