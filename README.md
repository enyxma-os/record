# Enyxma Record (`v0.2.0`)

> **Language / Dil:** **English** | [Türkçe](./README.tr.md)

Zero-copy GPU screen recorder daemon, CLI, and PipeWire RNNoise audio module for **Enyxma OS** and **Hyprland / Wayland**, packaged as a standalone Nix Flake.

- **Repository:** https://codeberg.org/enyxma/record
- **License:** GPL-3.0-or-later — [LICENSE](./LICENSE)

## Architecture

- `enyxma-recordd`: Tokio-based user daemon managing `gpu-screen-recorder` child PIDs, state transitions (`idle`, `recording`, `paused`, `saving`), replay buffer, and recording history over an NDJSON UNIX socket at `$XDG_RUNTIME_DIR/enyxma-record/control.sock` (`0600`).
- `enyxma-record`: CLI client with automatic daemon startup, `slurp` region selection, `panel` Studio toggle, and live `watch` stream.
- `enyxma-record-studio`: Dual-theme Quickshell Studio panel (`Gotham 2.0` / `Dynamic Matugen`) with live timer, Pause/Resume/Discard, Replay Buffer, and History tabs.
- `bar-plugin`: Self-contained Enyxma Shell top-bar recording capsule (`~/.config/enyxma/plugins/record`).
- `enyxma-record-hook`: Callback binary invoked by `gpu-screen-recorder -sc` upon saving recordings or instant replays.
- **PipeWire RNNoise Chain:** Optional `libpipewire-module-filter-chain` virtual microphone (`rnnoise_source`) with `node.passive = true` for `0%` idle CPU usage.

## Installation Guide

Enyxma Record is an independent **Lego piece**: it only uses `$XDG_RUNTIME_DIR/enyxma-record/` and `~/.config/enyxma/plugins/record` (when linked), so it runs cleanly on any Wayland compositor or alongside Enyxma Shell.

### Option A: NixOS Flake (Recommended — Zero Missing Dependencies)

```nix
inputs = {
  enyxma-record.url = "git+https://codeberg.org/enyxma/record";
};
```

#### NixOS System Module (Zero-HM Ready)

```nix
imports = [
  inputs.enyxma-record.nixosModules.default
];

enyxma.record.enable = true;
```

Automatically installs the CLI, enables `gpu-screen-recorder`, configures PipeWire `rnnoise_source` (`noiseSuppression.enable`), registers `enyxma-recordd` + `enyxma-record-studio` systemd user services, and links the top-bar plugin (`/etc/xdg/enyxma/plugins/record`) without requiring Home Manager.

#### Home Manager Module

```nix
imports = [
  inputs.enyxma-record.homeManagerModules.default
];

enyxma.record.enable = true;
```

### Option B: Standalone / Other Linux Distributions

Build from source with Rust (`cargo`) on any Linux distribution without a distro-specific installer script:

```bash
# 1. Clone the repository
git clone https://codeberg.org/enyxma/record
cd record

# 2. Check required & optional runtime tools + GPU encode node (read-only)
./scripts/doctor.sh

# 3. Build and install binaries to ~/.cargo/bin
cargo install --path .
```

## Dependencies

| Binary / Node | Level | Purpose & Fallback Behavior |
| :--- | :--- | :--- |
| `gpu-screen-recorder` | **Required** | Zero-copy GPU screen capture backend |
| `slurp` | **Required** | Wayland region selector (`--target region`) |
| `wl-copy` | **Required** | Copy saved recording path to clipboard (`wl-clipboard`) |
| `flock` | **Required** | Single-instance Studio lock (`util-linux`) |
| `/dev/dri/renderD*` | **Recommended** | DRM render node for VA-API / NVENC hardware encode |
| `quickshell` | Optional | Studio overlay panel (`enyxma-record-studio`) |
| `notify-send`, `xdg-open` | Optional | Desktop notifications and opening the recordings folder |
| `pactl` or `pw-cli` | Optional | PipeWire audio / RNNoise device listing |

## CLI Usage

```bash
enyxma-record status [--json]
enyxma-record start [--target screen|portal|region] [--output NAME] [--region WxH+X+Y] [--fps 30|60|120] [--codec h264|hevc|av1] [--quality medium|high|very_high|ultra] [--mic] [--no-desktop-audio] [--no-denoise] [--no-cursor] [--quiet-start] [--copy-path] [--file PATH]
enyxma-record stop
enyxma-record toggle [--target screen|portal|region] [--fps 30|60|120] [--mic]
enyxma-record pause
enyxma-record discard
enyxma-record panel [toggle|open|close]
enyxma-record replay start [--output NAME] [--fps 30|60|120] [--buffer-seconds 60] [--no-desktop-audio] [--mic] [--no-denoise]
enyxma-record replay save
enyxma-record replay stop
enyxma-record devices [--json]
enyxma-record history [--limit 20] [--json]
enyxma-record delete <path>
enyxma-record copy <path>
enyxma-record open-dir
enyxma-record clear-error
enyxma-record osd <badge> <text>
enyxma-record watch
```

