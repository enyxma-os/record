#!/usr/bin/env bash
set -euo pipefail

# Read-only dependency and hardware check for Enyxma Record.
# Exit 0 when all required tools are present; exit 1 otherwise.

if [[ -t 1 && -z "${NO_COLOR:-}" ]]; then
  C_OK=$'\e[32m' C_WARN=$'\e[33m' C_FAIL=$'\e[31m' C_DIM=$'\e[2m' C_RST=$'\e[0m'
else
  C_OK="" C_WARN="" C_FAIL="" C_DIM="" C_RST=""
fi

IS_TR=0
case "${LC_ALL:-${LANG:-}}" in tr*|TR*) IS_TR=1 ;; esac
t() { if (( IS_TR )); then printf '%s' "$1"; else printf '%s' "$2"; fi; }

FAIL=0
WARN=0
MISSING_REQ=()

ok()   { printf '%s[ OK ]%s %-20s %s\n' "$C_OK"   "$C_RST" "$1" "$2"; }
warn() { printf '%s[WARN]%s %-20s %s\n' "$C_WARN" "$C_RST" "$1" "$2"; WARN=$((WARN + 1)); }
fail() { printf '%s[FAIL]%s %-20s %s\n' "$C_FAIL" "$C_RST" "$1" "$2"; FAIL=$((FAIL + 1)); }

check_req() {
  if command -v "$1" >/dev/null 2>&1; then
    ok "$1" "$(t "$2" "$3")"
  else
    fail "$1" "$(t "eksik; $4" "missing; $5")"
    [[ " ${MISSING_REQ[*]} " == *" $1 "* ]] || MISSING_REQ+=("$1")
  fi
}

check_opt() {
  if command -v "$1" >/dev/null 2>&1; then
    ok "$1" "$(t "$2" "$3")"
  else
    warn "$1" "$(t "isteğe bağlı; $4" "optional; $5")"
  fi
}

printf '%s== %s ==%s\n' "$C_DIM" "$(t "Enyxma Record Teşhis" "Enyxma Record Doctor")" "$C_RST"

printf '\n%s\n' "$(t "Zorunlu:" "Required:")"
check_req gpu-screen-recorder "Sıfır kopya GPU yakalama"  "Zero-copy GPU capture"  "kayıt başlatılamaz"                   "recording fails to start"
check_req slurp               "Wayland bölge seçici"      "Wayland region picker"  "--target region çalışmaz"             "--target region fails"
check_req wl-copy             "Wayland pano"              "Wayland clipboard"      "--copy-path ve copy çalışmaz"         "--copy-path and copy subcmd fail"
check_req flock               "Tekil örnek kilidi"        "Single-instance lock"   "stüdyo kilidi çalışmaz"               "studio lock wrapper fails"

printf '\n%s\n' "$(t "İsteğe bağlı:" "Optional:")"
check_opt enyxma-record  "CLI ikilisi PATH içinde"    "CLI binary in PATH"    "Nix, Releases veya cargo ile kurun"   "install via Nix, Releases, or cargo"
check_opt enyxma-recordd "Servis ikilisi PATH içinde" "Daemon binary in PATH" "arka plan kayıt servisi yok"          "background capture daemon missing"
check_opt quickshell     "Stüdyo arayüzü"             "Studio overlay UI"     "enyxma-record panel açılmaz"          "enyxma-record panel will not open"
check_opt notify-send    "Masaüstü bildirimleri"      "Desktop notifications" "kayıt bildirimleri atlanır"           "saved alerts skipped"
check_opt xdg-open       "Kayıt klasörünü aç"         "Open output folder"    "open-dir komutu çalışmaz"             "open-dir subcommand fails"
if command -v pactl >/dev/null 2>&1 || command -v pw-cli >/dev/null 2>&1; then
  ok "pipewire-tools" "$(t "ses aygıtı listeleme hazır" "audio device listing available")"
else
  warn "pipewire-tools" "$(t "isteğe bağlı; devices ses kaynaklarını listeleyemez" "optional; devices cannot list audio sources")"
fi

printf '\n%s\n' "$(t "Donanım ve Oturum:" "Hardware & Session:")"
if compgen -G "/dev/dri/renderD*" >/dev/null 2>&1; then
  ok "gpu-render" "$(t "/dev/dri altında DRM düğümü bulundu" "DRM render node found under /dev/dri")"
else
  warn "gpu-render" "$(t "/dev/dri/renderD* yok; donanım kodlaması kapalı" "no /dev/dri/renderD* node; hardware encode unavailable")"
fi

if [[ -n "${WAYLAND_DISPLAY:-}" ]]; then
  ok "session" "$(t "Wayland aktif: ${WAYLAND_DISPLAY}" "Wayland active: ${WAYLAND_DISPLAY}")"
else
  warn "session" "$(t "WAYLAND_DISPLAY tanımlı değil" "WAYLAND_DISPLAY not set")"
fi

printf '\n%s\n' "$(t "Özet: $FAIL eksik zorunlu, $WARN uyarı." "Summary: $FAIL failed, $WARN warnings.")"
if (( ${#MISSING_REQ[@]} > 0 )); then
  printf '%s %s\n' "$(t "Eksik zorunlu araçlar:" "Missing required tools:")" "${MISSING_REQ[*]}"
  printf '%s\n' "$(t "Not: gpu-screen-recorder Fedora'da COPR/Flatpak, Arch'ta AUR veya NixOS Flake ile kurulur." "Note: gpu-screen-recorder may require COPR/Flatpak on Fedora, AUR on Arch, or the NixOS Flake.")"
fi

(( FAIL == 0 ))
