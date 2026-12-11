# Запуск WarCraft III 1.26 в этой песочнице (без root)

Проверено 2026-12-11. Итог: **игра запускается, карта Castle Defense загружается и играбельна.**
Версия подтверждена визуально в главном меню: **1.26.0.6401**, язык — русский.

## Что понадобилось (все шаги без root)

1. **Игра**: `/home/user/game-dl/game.zip` (1 020 927 333 Б) → `/home/user/game-dl/WarCraft III - 1.26/`.
2. **Wine 10.0 из deb Debian trixie** (`libwine`, `wine64`, `wine64-preloader`), распакован `dpkg-deb -x` в `/home/user/wine-local/root/`.
3. **Патч NLS-пути**: в `wineserver64` путь `/usr/share/wine/wine/nls` заменён на `/home/user/ws/wine/nls`
   (той же длины). Без этого `wineserver` падал с `failed to load l_intl.nls`.
   Патченный бинарник: `/home/user/ws/wineserver64p`.
4. **Патч базового каталога Wine**: в `x86_64-unix/ntdll.so` путь
   `/usr/lib/x86_64-linux-gnu/wine` заменён на `/home/user/wl/wine`.
   По нему Wine ищет `<base>/i386-windows` — без патча 32-битные программы не стартовали
   (`could not load kernel32.dll, status c0000135`). **Это key-фикс для war3.exe (PE32).**
5. **Раскладка модулей** `/home/user/wl/wine/`:
   - `x86_64-windows`, `i386-windows` — PE-модули из `libwine_10.0~repack-6_amd64.deb`
     и `libwine_10.0~repack-6_i386.deb` (в amd64-пакете `i386-windows` пустой!);
   - `x86_64-unix`, `i386-unix` — unix-части.
6. **`zlib1.dll`** — Wine 10.0 в Debian не кладёт его в `libwine`, а `user32.dll` его импортирует.
   Взят из `libz-mingw-w64_1.3.1+dfsg-2_all.deb` (x86_64 и i686 варианты), положен
   в `/home/user/wl/wine/x86_64-windows/`, `i386-windows/` и в префикс
   (`drive_c/windows/system32/`, `drive_c/windows/syswow64/`).
7. **Префикс**: `/home/user/wineprefix8` (`wineboot --init`), затем в `syswow64`
   скопированы `*.dll` и `*.drv` из `i386-windows` (`cp -rn`), в `system32` — `zlib1.dll`.
8. **Xvfb** `:99` 1024x768x24, софтверный GL: `LIBGL_ALWAYS_SOFTWARE=1 GALLIUM_DRIVER=llvmpipe`.

## Запуск

```bash
# 1) сервер Wine (держать в фоне; сам по себе завершается при закрытом stdin)
/home/user/ws/wineserver64p -f -d

# 2) меню игры
/home/user/launch2.sh          # war3.exe -opengl

# 3) сразу карта
/home/user/launch_map.sh       # war3.exe -opengl -window -loadfile "Maps\CD-current.w3x"
```

Переменные окружения (в `envwine.sh`):

```bash
export DISPLAY=:99
export WINEPREFIX=/home/user/wineprefix8
export LD_LIBRARY_PATH=/home/user/wine-local/root/usr/lib/x86_64-linux-gnu
export WINELOADER=/home/user/wine-local/root/usr/lib/wine/wine64
export LIBGL_ALWAYS_SOFTWARE=1 GALLIUM_DRIVER=llvmpipe
```

## Замечания и ограничения

- **Звук не работает** (нет audio-устройства): при старте выскакивает диалог
  «Не удалось инициализировать звуковую подсистему» — нажать OK мышью.
- Только программный OpenGL (`-opengl`); D3D8 через wined3d даёт чёрный экран.
- `wineserver` и `Xvfb` должны жить в фоне; при перезапуске контейнера их надо поднимать снова.
- Копия карты для теста: `Maps/CD-current.w3x`, SHA-256 `3329dc37a8ae3a9c…`
  (совпадает с `maps/Castle-Defense-current.w3x` в `main`).
- Игру и QA-копии карты в публичный GitHub не загружать.
