#!/usr/bin/env bash
set -euo pipefail

# Read-only, distro-agnostic preflight check for Enyxma Record.
# Exit 0 when all required dependencies are present (warnings allowed); exit 1 otherwise.

if [[ -t 1 && -z "${NO_COLOR:-}" ]]; then
  C_OK=$'\e[32m' C_WARN=$'\e[33m' C_FAIL=$'\e[31m' C_DIM=$'\e[2m' C_RST=$'\e[0m'
else
  C_OK="" C_WARN="" C_FAIL="" C_DIM="" C_RST=""
fi

FAIL=0
WARN=0

ok()   { printf '%s[ OK ]%s %-20s %s\n' "$C_OK"   "$C_RST" "$1" "$2"; }
warn() { printf '%s[WARN]%s %-20s %s\n' "$C_WARN" "$C_RST" "$1" "$2"; WARN=$((WARN + 1)); }
fail() { printf '%s[FAIL]%s %-20s %s\n' "$C_FAIL" "$C_RST" "$1" "$2"; FAIL=$((FAIL + 1)); }

check_req() {
  if command -v "$1" >/dev/null 2>&1; then ok "$1" "$2"; else fail "$1" "missing — $2"; fi
}

check_opt() {
  if command -v "$1" >/dev/null 2>&1; then ok "$1" "$2"; else warn "$1" "optional — $2"; fi
}

printf '%s== Enyxma Record Doctor ==%s\n' "$C_DIM" "$C_RST"

printf '\nRequired:\n'
check_req gpu-screen-recorder "Zero-copy GPU capture backend"
check_req slurp               "Wayland region selector (--target region)"
check_req wl-copy             "Copy recording path to clipboard (wl-clipboard)"
check_req flock               "Single-instance studio lock (util-linux)"

printf '\nOptional (UI, notifications, audio):\n'
check_opt enyxma-record  "CLI binary in PATH (build via cargo or Nix Flake)"
check_opt enyxma-recordd "User daemon binary in PATH"
check_opt quickshell     "Studio overlay panel (enyxma-record-studio)"
check_opt notify-send    "Recording saved notifications (libnotify)"
check_opt xdg-open       "Open recordings folder (xdg-utils)"
if command -v pactl >/dev/null 2>&1 || command -v pw-cli >/dev/null 2>&1; then
  ok "pipewire-tools" "audio device discovery available"
else
  warn "pipewire-tools" "optional — install pactl or pw-cli for audio device listing"
fi

printf '\nHardware & Session:\n'
if compgen -G "/dev/dri/renderD*" >/dev/null 2>&1; then
  ok "gpu-render" "DRM render node found under /dev/dri"
else
  warn "gpu-render" "no /dev/dri/renderD* node found (hardware encode unavailable)"
fi

if [[ -n "${WAYLAND_DISPLAY:-}" ]]; then
  ok "session" "Wayland session detected (${WAYLAND_DISPLAY})"
else
  warn "session" "WAYLAND_DISPLAY not set"
fi

printf '\nSummary: %d failed, %d warnings.\n' "$FAIL" "$WARN"
(( FAIL == 0 ))
