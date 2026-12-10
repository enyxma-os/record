#!/usr/bin/env bash
set -euo pipefail

# Read-only dependency and hardware check for Enyxma Record.
# Exit 0 when all required tools are present; exit 1 otherwise.

if [[ -t 1 && -z "${NO_COLOR:-}" ]]; then
  C_OK=$'\e[32m' C_WARN=$'\e[33m' C_FAIL=$'\e[31m' C_DIM=$'\e[2m' C_RST=$'\e[0m'
else
  C_OK="" C_WARN="" C_FAIL="" C_DIM="" C_RST=""
fi

FAIL=0
WARN=0
MISSING_REQ=()
MISSING_OPT=()

ok()   { printf '%s[ OK ]%s %-20s %s\n' "$C_OK"   "$C_RST" "$1" "$2"; }
warn() { printf '%s[WARN]%s %-20s %s\n' "$C_WARN" "$C_RST" "$1" "$2"; WARN=$((WARN + 1)); }
fail() { printf '%s[FAIL]%s %-20s %s\n' "$C_FAIL" "$C_RST" "$1" "$2"; FAIL=$((FAIL + 1)); }

check_req() {
  if command -v "$1" >/dev/null 2>&1; then
    ok "$1" "$2"
  else
    fail "$1" "missing; $3"
    [[ " ${MISSING_REQ[*]} " == *" $4 "* ]] || MISSING_REQ+=("$4")
  fi
}

check_opt() {
  if command -v "$1" >/dev/null 2>&1; then
    ok "$1" "$2"
  else
    warn "$1" "optional; $3"
    [[ " ${MISSING_OPT[*]} " == *" $4 "* ]] || MISSING_OPT+=("$4")
  fi
}

print_install_hint() {
  local label="$1"; shift
  local pkgs=("$@")
  (( ${#pkgs[@]} == 0 )) && return
  if command -v pacman >/dev/null 2>&1; then
    printf '  %s (Arch):   sudo pacman -S %s\n' "$label" "${pkgs[*]}"
  elif command -v dnf >/dev/null 2>&1; then
    printf '  %s (Fedora): sudo dnf install %s\n' "$label" "${pkgs[*]}"
  elif command -v apt-get >/dev/null 2>&1; then
    printf '  %s (Debian): sudo apt install %s\n' "$label" "${pkgs[*]}"
  elif command -v nix >/dev/null 2>&1; then
    printf '  %s (Nix):    use nixosModules.default or nix run git+https://codeberg.org/enyxma/record\n' "$label"
  else
    printf '  %s packages: %s\n' "$label" "${pkgs[*]}"
  fi
}

printf '%s== Enyxma Record Doctor ==%s\n' "$C_DIM" "$C_RST"

printf '\nRequired:\n'
check_req gpu-screen-recorder "Zero-copy GPU capture"  "recording fails to start"        gpu-screen-recorder
check_req slurp               "Wayland region picker"  "--target region fails"           slurp
check_req wl-copy             "Wayland clipboard"      "--copy-path and copy subcmd fail" wl-clipboard
check_req flock               "Single-instance lock"   "studio lock wrapper fails"       util-linux

printf '\nOptional:\n'
check_opt enyxma-record  "CLI binary in PATH"    "install via Nix, release binary, or cargo" enyxma-record
check_opt enyxma-recordd "Daemon binary in PATH" "background capture daemon missing"         enyxma-record
check_opt quickshell     "Studio overlay UI"     "enyxma-record panel will not open"         quickshell
check_opt notify-send    "Desktop notifications" "saved alerts skipped"                      libnotify
check_opt xdg-open       "Open output folder"    "open-dir subcommand fails"                 xdg-utils
if command -v pactl >/dev/null 2>&1 || command -v pw-cli >/dev/null 2>&1; then
  ok "pipewire-tools" "audio device listing available"
else
  warn "pipewire-tools" "optional; devices subcommand cannot list audio sources"
  MISSING_OPT+=(pipewire-utils)
fi

printf '\nHardware & Session:\n'
if compgen -G "/dev/dri/renderD*" >/dev/null 2>&1; then
  ok "gpu-render" "DRM render node found under /dev/dri"
else
  warn "gpu-render" "no /dev/dri/renderD* node; hardware encode unavailable"
fi

if [[ -n "${WAYLAND_DISPLAY:-}" ]]; then
  ok "session" "Wayland active: ${WAYLAND_DISPLAY}"
else
  warn "session" "WAYLAND_DISPLAY not set"
fi

printf '\nSummary: %d failed, %d warnings.\n' "$FAIL" "$WARN"
if (( ${#MISSING_REQ[@]} > 0 || ${#MISSING_OPT[@]} > 0 )); then
  printf '\nSuggested next step (read-only hint; nothing was installed):\n'
  print_install_hint "Required" "${MISSING_REQ[@]}"
  print_install_hint "Optional" "${MISSING_OPT[@]}"
fi

(( FAIL == 0 ))
