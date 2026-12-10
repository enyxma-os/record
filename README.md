# Enyxma Record

> **Language:** **English** | [Türkçe](./README.tr.md)

Zero-copy GPU screen recorder daemon, CLI, Studio UI, and PipeWire RNNoise module for Wayland.

## Install

### NixOS Flake

Installs all binaries, `gpu-screen-recorder`, PipeWire `rnnoise_source`, systemd user services, and the top-bar plugin without Home Manager:

```nix
inputs.enyxma-record.url = "git+https://codeberg.org/enyxma/record";
```

```nix
imports = [ inputs.enyxma-record.nixosModules.default ];
enyxma.record.enable = true;
```

Home Manager module:

```nix
imports = [ inputs.enyxma-record.homeManagerModules.default ];
enyxma.record.enable = true;
```

### Run Without Installing NixOS

On any Linux distribution with Nix installed, run directly without compiling Rust locally:

```bash
nix run git+https://codeberg.org/enyxma/record -- status
```

Prebuilt release binaries will be published on the [Releases](https://codeberg.org/enyxma/record/releases) page.

### Build From Source

Only needed if you want to compile locally with Rust:

```bash
git clone https://codeberg.org/enyxma/record && \
  cd record && \
  ./scripts/doctor.sh && \
  cargo install --path .
```

## Common Usage

```bash
# Open or close the Studio UI
enyxma-record panel toggle

# Start or stop full-screen recording at 60 FPS
enyxma-record toggle --fps 60

# Record a selected region with microphone enabled
enyxma-record start --target region --mic

# Start a 60-second replay buffer and save the last clip
enyxma-record replay start --buffer-seconds 60
enyxma-record replay save

# Inspect daemon state or recent recordings
enyxma-record status
enyxma-record history --limit 10
```

Run `enyxma-record --help` for the full list of subcommands and flags.

## Components

- `enyxma-recordd` — Tokio user daemon managing `gpu-screen-recorder` processes, replay buffer, and history over `$XDG_RUNTIME_DIR/enyxma-record/control.sock`.
- `enyxma-record` — CLI client with automatic daemon startup, `slurp` region selection, and live `watch` output.
- `enyxma-record-studio` — Quickshell overlay panel with live timer, Pause/Resume/Discard, Replay Buffer, and History.
- `bar-plugin` — Top-bar recording capsule for Enyxma Shell.
- `enyxma-record-hook` — Post-save callback invoked by `gpu-screen-recorder`.

## Dependencies

| Binary / Device | Level | If missing |
| :--- | :--- | :--- |
| `gpu-screen-recorder` | Required | Recording fails to start |
| `slurp` | Required | `--target region` fails |
| `wl-copy` | Required | `--copy-path` and `copy` fail |
| `flock` | Required | Studio single-instance wrapper fails |
| `/dev/dri/renderD*` | Recommended | Hardware GPU encode unavailable |
| `quickshell` | Optional | `enyxma-record panel` will not open; CLI still works |
| `notify-send`, `xdg-open` | Optional | Save alerts and `open-dir` disabled |
| `pactl` or `pw-cli` | Optional | `devices` cannot list PipeWire audio sources |

## License

GPL-3.0-or-later — [LICENSE](./LICENSE)
