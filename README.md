# Sekiro Steam Deck / Linux Ultrawide & 16:10

Install the 16:10 UI fix on Steam Deck/Linux from Nexus archives. The script does **not** download anything: save the archives to `~/Downloads` first. It:
- Finds the latest matching zips in `~/Downloads` (Mod Engine, UI Fix, FPS Unlock ImGui).
- Copies required DLLs and deploys the UI files into `mods/menu`.

## Download first (manual, via browser)
1) Mod Engine — provides `dinput8.dll` / `modengine.ini` (https://www.nexusmods.com/sekiro/mods/6).  
2) 16:10 UI Fix — archive with a `menu/` folder (https://www.nexusmods.com/sekiro/mods/216).  
3) Sekiro FPS Unlock ImGui — provides `d3dcompiler_43.dll` (https://www.nexusmods.com/sekiro/mods/2164).

## Run the script
```bash
cd /path/to/sekiro-ultrawide-mod
./install_sekiro_ultrawide.sh
```
- Default game path on Steam Deck: `/home/deck/.local/share/Steam/steamapps/common/Sekiro` (the script looks there unless you pass `--game-dir`).

## Script options
- `--game-dir PATH` — set a custom Sekiro folder (otherwise uses the Deck default above).
- `--downloads PATH` — where to look for the three archives (default: `~/Downloads`).
- `-h` / `--help` — show usage.
## Steam Launch Options (game properties → Launch options)
```
WINEDLLOVERRIDES=d3dcompiler_43=n,b %command%
```
Test without other mods first to avoid conflicts.

## Minimal manual install
1) Put `dinput8.dll` (Mod Engine) in the game folder.  
2) Unpack the UI fix so `menu/*.gfx` ends up in `mods/`.  
3) Steam Launch Options (game properties → Launch options): `WINEDLLOVERRIDES=d3dcompiler_43=n,b %command%`.
