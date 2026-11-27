# Enyxma Record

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

## Quick Installation — Nix Flake

```nix
inputs = {
  enyxma-record.url = "git+https://codeberg.org/enyxma/record";
};
```

### NixOS System Module

```nix
imports = [
  inputs.enyxma-record.nixosModules.default
];

enyxma.record.enable = true;
```

### Home Manager Module

```nix
imports = [
  inputs.enyxma-record.homeManagerModules.default
];

enyxma.record.enable = true;
```

## CLI Usage

```bash
enyxma-record status [--json]
enyxma-record start [--target screen|portal|region] [--fps 30|60|120] [--codec h264|hevc|av1] [--mic] [--no-desktop-audio] [--no-denoise] [--copy-path]
enyxma-record stop
enyxma-record toggle
enyxma-record pause
enyxma-record discard
enyxma-record replay start [--buffer-seconds 60] [--mic]
enyxma-record replay save
enyxma-record replay stop
enyxma-record devices [--json]
enyxma-record history [--limit 20] [--json]
enyxma-record watch
```

