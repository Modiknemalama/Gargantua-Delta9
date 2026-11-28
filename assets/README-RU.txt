Локальный assets-root для linux-wallpaperengine.
Сцена не использует общие ресурсы Windows Wallpaper Engine: материалы, эффекты, шейдеры,
render-source.png, preview.png и WAV находятся непосредственно в scene.pkg.
Базовая текстура render-source.png — локальный чёрный холст 1920x1080; raymarch-проход
генерирует весь кадр и не использует содержимое текстуры.
Папка намеренно минимальна и нужна, чтобы движок не искал Steam Assets.
