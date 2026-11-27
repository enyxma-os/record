# Enyxma Record — Agent & Architecture Rules

1. **Zero Shell Injection:** Never invoke `sh -c` or `bash -c` or `pkill`. All external commands (`gpu-screen-recorder`, `slurp`, `hyprctl`, `notify-send`, `wl-copy`) must be spawned directly with argument arrays.
2. **Direct PID Signaling:** Track spawned child PIDs in memory and send POSIX signals (`SIGINT`, `SIGUSR1`, `SIGUSR2`, `SIGKILL`) directly via `libc::kill`.
3. **Zero Keylogger / Zero `input` Group:** Never read `/dev/input/event*` or require membership in the `input` group.
4. **XDG & Impermanence Compliance:** Store runtime sockets under `$XDG_RUNTIME_DIR/enyxma-record`, state under `$XDG_STATE_HOME/enyxma-record`, config under `$XDG_CONFIG_HOME/enyxma/record.json`, and recordings under `$XDG_VIDEOS_DIR/Recordings` (or `$HOME/Videos/Recordings`). Never hardcode `/home/` or `/run/user/<uid>`.
5. **NixOS Flake Guardian:** Never use `with pkgs;` at top-level or inside `let ... in`; always reference `pkgs.<name>` explicitly and use `lib.mkDefault` / `lib.mkIf`.
6. **Verification Gate:** Run `just verify`, `cargo clippy --all-targets -- -D warnings`, `cargo test`, and `nix build --no-link` before committing.

