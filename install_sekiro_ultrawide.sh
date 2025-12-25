#!/usr/bin/env bash
# Installs the 16:10 UI fix (and optionally Mod Engine) for Sekiro on Steam Deck/Linux.
# Usage:
#   ./install_sekiro_ultrawide.sh
# Flags:
#   --downloads PATH   Where to search for zips (default: ~/Downloads).
#   --game-dir PATH    Override game dir (default: /home/deck/.local/share/Steam/steamapps/common/Sekiro).
# If you omit flags, the script will pick the most recent matching zips from ~/Downloads and install to the default game path.

set -euo pipefail

DEFAULT_GAME_DIR="/home/deck/.local/share/Steam/steamapps/common/Sekiro"
GAME_DIR="${SEKIRO_GAME_DIR:-$DEFAULT_GAME_DIR}"

DOWNLOADS_DIR="${DOWNLOADS_DIR:-$HOME/Downloads}"
MODS_DIR="$GAME_DIR/mods"

UI_ZIP=""
MODENGINE_ZIP=""
FPS_ZIP=""
UI_PATTERNS=(
  '*16x10*UI*Fixes*Sekiro*.zip'
  '*16x10*UI*Sekiro*.zip'
)
MODENGINE_PATTERNS=(
  '*ModEngine-0.1.16*.zip'
  '*ModEngine*.zip'
)
FPS_PATTERNS=(
  '*Sekiro*FPS*Unlock*ImGui*.7z'
)
CHAIN_DLL="d3dcompiler_43.dll"
# Keep defaults from Mod Engine (includes leading backslashes in paths).
IMG_UI_INI_CONTENT='[Settings]
EnableFpsUnlock = 1
FpsLimit = 165
EnableVSync = 1
EnableFOV = 0
ValueFOV = 0
EnableCustomRes = 1
CustomResWidth = 1280
CustomResHeight = 800
EnableAutoloot = 0
EnableIntroSkip = 1
EnableBorderlessFullscreen = 1
EnableTimescale = 0
ValueTimescale = 1.0
EnablePlayerTimescale = 0
ValuePlayerTimescale = 1.0
EnableShowPlayerDeathsKills = 0
PlayerDeathsKillsX = 100
PlayerDeathsKillsY = 100
PlayerDeathsKillsFZ = 24
DisableCamReset = 0
DisableCamAutorotate = 0
DisableDeathPenalties = 0
DisableDragonrot = 0
UIOpenKey = 57'
mod_engine_present=false
mod_engine_ready=false
mod_engine_present_initial=false

success() { printf '\033[1;32m%s\033[0m\n' "$*"; }
info() { printf '\033[1;34m%s\033[0m\n' "$*"; }
warn() { printf '\033[1;33m%s\033[0m\n' "$*" >&2; }
error() { printf '\033[1;31m%s\033[0m\n' "$*" >&2; }
log() { info "$@"; }
step() { printf '\033[1;36m%s\033[0m\n' "$*"; }
extract_override_dir() {
  local ini_file="$1" line val
  line="$(grep -i '^modOverrideDirectory=' "$ini_file" | head -n1 || true)"
  if [[ -n "$line" ]]; then
    val="${line#*=}"
    val="${val//$'\r'/}"
    val="${val%\"}"
    val="${val#\"}"
    val="${val#\\}"
    [[ -z "$val" ]] && val="mods"
    printf '%s' "$val"
    return
  fi
  printf 'mods'
}
detect_mod_engine() {
  if [[ -f "$GAME_DIR/dinput8.dll" ]]; then
    mod_engine_present=true
    mod_engine_ready=true
  fi
}

usage() {
  cat <<'EOF'
Install the 16:10 UI fix (and optionally Mod Engine) for Sekiro.

Flags:
  --downloads PATH   Where to search for zips (default: ~/Downloads).
  --game-dir PATH    Override game dir (default: /home/deck/.local/share/Steam/steamapps/common/Sekiro).
  -h, --help         Show this message.

Auto-detect (most recent match):
  UI: *16x10*UI*Fixes*Sekiro*.zip, *16x10*UI*Sekiro*.zip
  ModEngine: *ModEngine-0.1.16*.zip, *ModEngine*.zip

Example:
  ./install_sekiro_ultrawide.sh
EOF
}

require_cmd() {
  if ! command -v "$1" >/dev/null 2>&1; then
    error "Missing required command: $1"
    exit 1
  fi
}

find_latest_zip() {
  local dir="$1" pattern="$2" latest="" latest_time=0 file mtime
  while IFS= read -r -d '' file; do
    mtime=$(stat -c %Y "$file")
    if [[ $mtime -gt $latest_time ]]; then
      latest_time=$mtime
      latest=$file
    fi
  done < <(find "$dir" -maxdepth 1 -type f -iname "$pattern" -print0 2>/dev/null)
  printf '%s' "$latest"
}

find_zip_from_patterns() {
  local dir="$1"; shift
  local patterns=("$@") found=""
  for pat in "${patterns[@]}"; do
    found="$(find_latest_zip "$dir" "$pat")"
    if [[ -n "$found" ]]; then
      printf '%s' "$found"
      return 0
    fi
  done
  return 1
}

copy_if_exists() {
  local source="$1" dest_dir="$2" name="$3"
  if [[ -f "$source" ]]; then
    mkdir -p "$dest_dir"
    cp -f "$source" "$dest_dir/"
    log "Placed $name into $dest_dir"
    return 0
  fi
  return 1
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --game-dir)
      GAME_DIR="${2:-}"
      MODS_DIR="$GAME_DIR/mods"
      shift 2
      ;;
    --downloads)
      DOWNLOADS_DIR="${2:-}"
      shift 2
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      printf 'Unknown argument: %s\n' "$1" >&2
      usage
      exit 1
      ;;
  esac
done

require_cmd unzip
require_cmd rsync
if command -v bsdtar >/dev/null 2>&1; then
  has_7z_extractor=true
else
  has_7z_extractor=false
  warn "bsdtar (for .7z) not found; skipping FPS Unlock ImGui extraction if present."
fi

detect_mod_engine

mod_engine_present_initial=$mod_engine_present

if ! UI_ZIP="$(find_zip_from_patterns "$DOWNLOADS_DIR" "${UI_PATTERNS[@]}")"; then
  UI_ZIP=""
fi

if [[ -z "$UI_ZIP" ]] || [[ ! -f "$UI_ZIP" ]]; then
  error "UI zip not found. Put the 16:10 UI Fix zip into $DOWNLOADS_DIR (or point --downloads elsewhere)."
  exit 1
fi

if ! $mod_engine_present; then
  if ! MODENGINE_ZIP="$(find_zip_from_patterns "$DOWNLOADS_DIR" "${MODENGINE_PATTERNS[@]}")"; then
    MODENGINE_ZIP=""
  fi
fi
# Always try to locate the Mod Engine zip so we can read the default ini even if dinput8.dll already exists.
if [[ -z "$MODENGINE_ZIP" ]]; then
  if ! MODENGINE_ZIP="$(find_zip_from_patterns "$DOWNLOADS_DIR" "${MODENGINE_PATTERNS[@]}")"; then
    MODENGINE_ZIP=""
  fi
fi
if ! FPS_ZIP="$(find_zip_from_patterns "$DOWNLOADS_DIR" "${FPS_PATTERNS[@]}")"; then
  FPS_ZIP=""
fi

log "Using UI zip: $UI_ZIP"
if $mod_engine_present; then
  log "Mod Engine already present (dinput8.dll found); skipping install."
else
  [[ -n "$MODENGINE_ZIP" ]] && log "Using Mod Engine zip: $MODENGINE_ZIP" || warn "No Mod Engine zip found; expecting dinput8.dll to already be in the game folder."
fi
[[ -n "$FPS_ZIP" ]] && log "FPS Unlock ImGui archive detected: $FPS_ZIP" || info "No FPS Unlock ImGui archive detected."
log "Game directory: $GAME_DIR"

mkdir -p "$MODS_DIR"

temp_root="$(mktemp -d)"
cleanup() { rm -rf "$temp_root"; }
trap cleanup EXIT

if ! $mod_engine_present && [[ -n "$MODENGINE_ZIP" ]]; then
  log "Extracting Mod Engine..."
  unzip -oq "$MODENGINE_ZIP" -d "$temp_root/modengine"
  found_modengine_dll="$(find "$temp_root/modengine" -maxdepth 3 -type f -iname 'dinput8.dll' -print -quit)"
  if [[ -n "$found_modengine_dll" ]]; then
    if copy_if_exists "$found_modengine_dll" "$GAME_DIR" "dinput8.dll"; then
      mod_engine_ready=true
    fi
  else
    warn "Mod Engine zip did not contain dinput8.dll (or different path); add it manually if missing."
  fi
fi
default_modengine_ini=""
if [[ -n "$MODENGINE_ZIP" ]]; then
  default_modengine_ini="$temp_root/modengine_default.ini"
  unzip -p "$MODENGINE_ZIP" 'ModEngine-0.1.16/modengine.ini' > "$default_modengine_ini" 2>/dev/null || true
  [[ -s "$default_modengine_ini" ]] || default_modengine_ini=""
fi
detect_mod_engine

if $mod_engine_ready; then
  if $mod_engine_present_initial; then
    success "Mod Engine detected (dinput8.dll present in $GAME_DIR)."
  else
    success "Mod Engine installed (dinput8.dll placed in $GAME_DIR)."
  fi
else
  error "Mod Engine not detected. Place dinput8.dll in $GAME_DIR and rerun."
  exit 1
fi

if [[ -n "$FPS_ZIP" ]] && $has_7z_extractor; then
  log "Extracting FPS Unlock ImGui..."
  mkdir -p "$temp_root/fps"
  if bsdtar -xf "$FPS_ZIP" -C "$temp_root/fps"; then
    found_fps_dll="$(find "$temp_root/fps" -maxdepth 3 -type f -iname 'd3dcompiler_43.dll' -print -quit)"
    if [[ -n "$found_fps_dll" ]]; then
      if copy_if_exists "$found_fps_dll" "$GAME_DIR" "d3dcompiler_43.dll"; then
        success "Placed FPS Unlock ImGui DLL in $GAME_DIR"
      else
        error "Failed to copy d3dcompiler_43.dll from FPS Unlock archive (required)."
        exit 1
      fi
    else
      error "d3dcompiler_43.dll not found in FPS Unlock archive (required)."
      exit 1
    fi
  else
    error "Failed to extract FPS Unlock ImGui archive with bsdtar."
    exit 1
  fi
else
  error "d3dcompiler_43.dll is required; provide the FPS Unlock ImGui archive."
  exit 1
fi

IMG_INI_PATH="$GAME_DIR/sekiroimgui.ini"
printf '%s\n' "$IMG_UI_INI_CONTENT" > "$IMG_INI_PATH"
log "Wrote sekiroimgui.ini with default settings (UIOpenKey=57)."

INI_PATH="$GAME_DIR/modengine.ini"
custom_ini=false
if [[ -f "$INI_PATH" ]]; then
  if [[ -n "$default_modengine_ini" ]] && cmp -s "$INI_PATH" "$default_modengine_ini"; then
    log "Existing modengine.ini matches the Mod Engine default; leaving as is."
  else
    custom_ini=true
    error "Custom modengine.ini detected; UI will be installed into /ultrawide. If you want it loaded, point modOverrideDirectory to \"\\ultrawide\"."
  fi
else
  if [[ -n "$default_modengine_ini" ]]; then
    cp -f "$default_modengine_ini" "$INI_PATH"
    log "Copied default modengine.ini from Mod Engine zip."
  else
    error "modengine.ini not found in game dir and not present in Mod Engine zip; aborting."
    exit 1
  fi
fi

override_dir="mods"
if $custom_ini; then
  override_dir="ultrawide"
elif [[ -f "$INI_PATH" ]]; then
  override_dir="$(extract_override_dir "$INI_PATH")"
fi

ui_target_root="$GAME_DIR/$override_dir/menu"
unzip -oq "$UI_ZIP" -d "$temp_root/ui"
if [[ ! -d "$temp_root/ui/menu" ]]; then
  error "UI archive does not contain a menu/ folder; aborting."
  exit 1
fi
mkdir -p "$ui_target_root"
log "Extracting UI mod into $ui_target_root..."
rsync -a "$temp_root/ui/menu/" "$ui_target_root/"

success "Done."
printf '\n'
step "Next steps:"
step '1) In Steam launch options for Sekiro, set:'
step '   WINEDLLOVERRIDES=d3dcompiler_43=n,b %command%'
step '2) Start the game and verify the 16:10 UI is active.'
