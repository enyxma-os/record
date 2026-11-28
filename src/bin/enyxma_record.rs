use std::io::{BufRead, BufReader, Write};
use std::os::unix::net::UnixStream;
use std::process::{Command, Stdio};
use std::time::Duration;

use clap::{Parser, Subcommand, ValueEnum};

use enyxma_record::config::{config_dir, load_user_config, recordings_dir, socket_path};
use enyxma_record::protocol::{
    CaptureTarget, ExportPreset, QualityPreset, ReplayOptions, Request, Response, StartOptions,
    VideoCodec,
};

#[derive(Parser)]
#[command(
    name = "enyxma-record",
    about = "Enyxma OS zero-copy screen recorder CLI"
)]
struct Cli {
    #[command(subcommand)]
    command: Commands,
}

#[derive(Clone, ValueEnum)]
enum TargetArg {
    Screen,
    Portal,
    Region,
}

#[derive(Clone, ValueEnum)]
enum CodecArg {
    H264,
    Hevc,
    Av1,
}

impl From<CodecArg> for VideoCodec {
    fn from(v: CodecArg) -> Self {
        match v {
            CodecArg::H264 => Self::H264,
            CodecArg::Hevc => Self::Hevc,
            CodecArg::Av1 => Self::Av1,
        }
    }
}

#[derive(Clone, ValueEnum)]
enum QualityArg {
    Medium,
    High,
    VeryHigh,
    Ultra,
}

impl From<QualityArg> for QualityPreset {
    fn from(v: QualityArg) -> Self {
        match v {
            QualityArg::Medium => Self::Medium,
            QualityArg::High => Self::High,
            QualityArg::VeryHigh => Self::VeryHigh,
            QualityArg::Ultra => Self::Ultra,
        }
    }
}

#[derive(Clone, Copy, ValueEnum)]
enum ExportPresetArg {
    Social,
    Mockup,
    AutoZoom,
}

impl From<ExportPresetArg> for ExportPreset {
    fn from(v: ExportPresetArg) -> Self {
        match v {
            ExportPresetArg::Social => Self::Social,
            ExportPresetArg::Mockup => Self::Mockup,
            ExportPresetArg::AutoZoom => Self::AutoZoom,
        }
    }
}

#[derive(Clone, Copy, ValueEnum)]
enum PanelAction {
    Toggle,
    Open,
    Close,
}

#[derive(Subcommand)]
enum Commands {
    Status {
        #[arg(long)]
        json: bool,
    },
    Start {
        #[arg(long, value_enum, default_value_t = TargetArg::Screen)]
        target: TargetArg,
        #[arg(long)]
        output: Option<String>,
        #[arg(long)]
        region: Option<String>,
        #[arg(long)]
        fps: Option<u32>,
        #[arg(long, value_enum)]
        codec: Option<CodecArg>,
        #[arg(long, value_enum)]
        quality: Option<QualityArg>,
        #[arg(long)]
        no_desktop_audio: bool,
        #[arg(long)]
        mic: bool,
        #[arg(long)]
        no_denoise: bool,
        #[arg(long)]
        no_cursor: bool,
        #[arg(long)]
        copy_path: bool,
        #[arg(long)]
        quiet_start: bool,
        #[arg(long)]
        file: Option<String>,
    },
    Stop,
    Toggle {
        #[arg(long, value_enum)]
        target: Option<TargetArg>,
        #[arg(long)]
        fps: Option<u32>,
        #[arg(long)]
        mic: bool,
    },
    Pause,
    Discard,
    Panel {
        #[arg(value_enum, default_value_t = PanelAction::Toggle)]
        action: PanelAction,
    },
    Replay {
        #[command(subcommand)]
        action: ReplayCommands,
    },
    Devices {
        #[arg(long)]
        json: bool,
    },
    History {
        #[arg(long)]
        limit: Option<usize>,
        #[arg(long)]
        json: bool,
    },
    Delete {
        path: String,
    },
    ClearError,
    Copy {
        path: String,
    },
    OpenDir,
    Osd {
        badge: String,
        text: String,
    },
    Export {
        path: String,
        #[arg(long, value_enum, default_value_t = ExportPresetArg::Social)]
        preset: ExportPresetArg,
    },
    Watch,
}

#[derive(Subcommand)]
enum ReplayCommands {
    Start {
        #[arg(long)]
        output: Option<String>,
        #[arg(long, default_value_t = 60)]
        fps: u32,
        #[arg(long, default_value_t = 60)]
        buffer_seconds: u32,
        #[arg(long)]
        no_desktop_audio: bool,
        #[arg(long)]
        mic: bool,
        #[arg(long)]
        no_denoise: bool,
    },
    Stop,
    Save,
}

fn main() {
    let cli = Cli::parse();
    match cli.command {
        Commands::Status { json } => handle_single(Request::Status, json),
        Commands::Start {
            target,
            output,
            region,
            fps,
            codec,
            quality,
            no_desktop_audio,
            mic,
            no_denoise,
            no_cursor,
            copy_path,
            quiet_start,
            file,
        } => {
            let Some(mut opts) = build_start_options(
                target,
                output,
                region,
                fps,
                codec,
                quality,
                !no_desktop_audio,
                mic,
                !no_denoise,
                !no_cursor,
                copy_path,
                file,
            ) else {
                return;
            };
            opts.quiet_start = quiet_start;
            handle_single(Request::Start { opts }, false);
        }
        Commands::Stop => handle_single(Request::Stop, false),
        Commands::Toggle { target, fps, mic } => {
            let mut opts = load_user_config().to_start_options();
            if let Some(t) = target {
                let Some(built) = build_start_options(
                    t,
                    None,
                    None,
                    fps,
                    None,
                    None,
                    opts.desktop_audio,
                    opts.mic_audio || mic,
                    opts.noise_suppression,
                    opts.cursor,
                    opts.copy_path,
                    None,
                ) else {
                    return;
                };
                opts = built;
            } else {
                if let Some(f) = fps {
                    opts.fps = f;
                }
                if mic {
                    opts.mic_audio = true;
                }
            }
            handle_single(Request::Toggle { opts: Some(opts) }, false);
        }
        Commands::Pause => handle_single(Request::Pause, false),
        Commands::Discard => handle_single(Request::Discard, false),
        Commands::Panel { action } => handle_panel(action),
        Commands::Replay { action } => match action {
            ReplayCommands::Start {
                output,
                fps,
                buffer_seconds,
                no_desktop_audio,
                mic,
                no_denoise,
            } => handle_single(
                Request::ReplayStart {
                    opts: ReplayOptions {
                        output,
                        fps,
                        buffer_seconds,
                        desktop_audio: !no_desktop_audio,
                        mic_audio: mic,
                        noise_suppression: !no_denoise,
                    },
                },
                false,
            ),
            ReplayCommands::Stop => handle_single(Request::ReplayStop, false),
            ReplayCommands::Save => handle_single(Request::ReplaySave, false),
        },
        Commands::Devices { json } => handle_single(Request::Devices, json),
        Commands::History { limit, json } => handle_single(Request::History { limit }, json),
        Commands::Delete { path } => handle_single(Request::DeleteHistory { path }, false),
        Commands::ClearError => handle_single(Request::ClearError, false),
        Commands::Copy { path } => handle_copy_file(&path),
        Commands::OpenDir => handle_open_dir(),
        Commands::Osd { badge, text } => handle_osd(&badge, &text),
        Commands::Export { path, preset } => handle_single(
            Request::Export {
                path,
                preset: preset.into(),
            },
            false,
        ),
        Commands::Watch => watch_stream(),
    }
}

#[allow(clippy::too_many_arguments)]
fn build_start_options(
    target: TargetArg,
    output: Option<String>,
    region: Option<String>,
    fps: Option<u32>,
    codec: Option<CodecArg>,
    quality: Option<QualityArg>,
    desktop_audio: bool,
    mic_audio: bool,
    noise_suppression: bool,
    cursor: bool,
    copy_path: bool,
    file: Option<String>,
) -> Option<StartOptions> {
    let cfg = load_user_config();
    let mut opts = cfg.to_start_options();
    opts.target = match target {
        TargetArg::Screen => CaptureTarget::Screen { output },
        TargetArg::Portal => CaptureTarget::Portal,
        TargetArg::Region => {
            let geom = if let Some(g) = region {
                g
            } else {
                let Ok(out) = Command::new("slurp").args(["-f", "%wx%h+%x+%y"]).output() else {
                    eprintln!("enyxma-record: failed to run slurp");
                    std::process::exit(1);
                };
                if !out.status.success() {
                    return None;
                }
                String::from_utf8_lossy(&out.stdout).trim().to_string()
            };
            CaptureTarget::Region { geometry: geom }
        }
    };
    if let Some(f) = fps {
        opts.fps = f;
    }
    if let Some(c) = codec {
        opts.codec = c.into();
    }
    if let Some(q) = quality {
        opts.quality = q.into();
    }
    opts.desktop_audio = desktop_audio;
    opts.mic_audio = mic_audio;
    opts.noise_suppression = noise_suppression;
    opts.cursor = cursor;
    opts.copy_path = copy_path;
    opts.output_path = file;
    Some(opts)
}

fn connect_or_spawn() -> UnixStream {
    let sock = socket_path();
    if let Ok(stream) = UnixStream::connect(&sock) {
        return stream;
    }

    let daemon_bin = std::env::current_exe()
        .ok()
        .and_then(|p| p.parent().map(|d| d.join("enyxma-recordd")))
        .filter(|p| p.exists())
        .unwrap_or_else(|| "enyxma-recordd".into());

    let _ = Command::new(daemon_bin)
        .stdin(Stdio::null())
        .stdout(Stdio::null())
        .stderr(Stdio::null())
        .spawn();

    for _ in 0..20 {
        std::thread::sleep(Duration::from_millis(50));
        if let Ok(stream) = UnixStream::connect(&sock) {
            return stream;
        }
    }

    eprintln!("enyxma-record: could not connect to enyxma-recordd");
    std::process::exit(1);
}

fn handle_single(req: Request, json_out: bool) {
    let mut stream = connect_or_spawn();
    let mut line = serde_json::to_string(&req).expect("serialize request");
    line.push('\n');
    if let Err(e) = stream
        .write_all(line.as_bytes())
        .and_then(|_| stream.flush())
    {
        eprintln!("enyxma-record: write error: {e}");
        std::process::exit(1);
    }

    let mut reader = BufReader::new(stream);
    let mut resp_line = String::new();
    if let Err(e) = reader.read_line(&mut resp_line) {
        eprintln!("enyxma-record: read error: {e}");
        std::process::exit(1);
    }

    let Ok(resp) = serde_json::from_str::<Response>(resp_line.trim()) else {
        eprintln!(
            "enyxma-record: invalid daemon response: {}",
            resp_line.trim()
        );
        std::process::exit(1);
    };

    if json_out {
        println!(
            "{}",
            serde_json::to_string_pretty(&resp).unwrap_or_default()
        );
        if matches!(resp, Response::Error { .. }) {
            std::process::exit(1);
        }
        return;
    }

    match resp {
        Response::Ok {
            state,
            devices,
            history,
            message,
        } => {
            if let Some(devs) = devices {
                println!(
                    "Focused: {} | RNNoise: {}",
                    devs.focused_monitor.as_deref().unwrap_or("none"),
                    if devs.rnnoise_available { "yes" } else { "no" }
                );
                for m in devs.monitors {
                    println!("Monitor: {} ({})", m.id, m.description);
                }
                for a in devs.audio_devices {
                    println!("Audio: {} ({})", a.id, a.description);
                }
            } else if let Some(items) = history {
                for item in items {
                    println!("{} [{}] ({} B)", item.path, item.kind, item.size_bytes);
                }
            } else {
                let secs = state.elapsed_ms / 1000;
                println!(
                    "status={:?} elapsed={}s replay={} {}",
                    state.status,
                    secs,
                    state.replay_running,
                    message.unwrap_or_default()
                );
            }
        }
        Response::Error { message } => {
            eprintln!("error: {message}");
            std::process::exit(1);
        }
    }
}

fn watch_stream() {
    let mut stream = connect_or_spawn();
    let mut line = serde_json::to_string(&Request::Subscribe).expect("serialize subscribe");
    line.push('\n');
    if stream
        .write_all(line.as_bytes())
        .and_then(|_| stream.flush())
        .is_err()
    {
        std::process::exit(1);
    }

    let reader = BufReader::new(stream);
    for l in reader.lines() {
        let Ok(raw) = l else {
            break;
        };
        let trimmed = raw.trim();
        if !trimmed.is_empty() {
            println!("{trimmed}");
        }
    }
}

fn resolve_studio_qml() -> Option<std::path::PathBuf> {
    if let Ok(env_path) = std::env::var("ENYXMA_RECORD_STUDIO_QML") {
        let trimmed = env_path.trim();
        if !trimmed.is_empty() {
            let p = std::path::PathBuf::from(trimmed);
            if p.exists() {
                return Some(p);
            }
        }
    }

    if let Ok(exe) = std::env::current_exe() {
        if let Some(rel) = exe
            .parent()
            .and_then(|d| d.parent())
            .map(|prefix| prefix.join("share/enyxma-record/studio/shell.qml"))
        {
            if rel.exists() {
                return Some(rel);
            }
        }
    }

    let sys_path =
        std::path::PathBuf::from("/run/current-system/sw/share/enyxma-record/studio/shell.qml");
    if sys_path.exists() {
        return Some(sys_path);
    }

    None
}

fn handle_panel(action: PanelAction) {
    let action_str = match action {
        PanelAction::Toggle => "toggle",
        PanelAction::Open => "open",
        PanelAction::Close => "close",
    };

    let Some(qml_path) = resolve_studio_qml() else {
        eprintln!("enyxma-record: Studio UI QML not found");
        std::process::exit(1);
    };
    let qml_str = qml_path.to_string_lossy();

    let ipc_ok = Command::new("quickshell")
        .args([
            "-p",
            qml_str.as_ref(),
            "ipc",
            "call",
            "record-studio",
            action_str,
        ])
        .stdin(Stdio::null())
        .stdout(Stdio::null())
        .stderr(Stdio::null())
        .status()
        .is_ok_and(|s| s.success());

    if ipc_ok || matches!(action, PanelAction::Close) {
        return;
    }

    let studio_bin = std::env::current_exe()
        .ok()
        .and_then(|p| p.parent().map(|d| d.join("enyxma-record-studio")))
        .filter(|p| p.exists())
        .unwrap_or_else(|| "enyxma-record-studio".into());

    let spawned = Command::new(studio_bin)
        .env("ENYXMA_RECORD_OPEN_ON_START", "1")
        .stdin(Stdio::null())
        .stdout(Stdio::null())
        .stderr(Stdio::null())
        .spawn()
        .is_ok();

    if !spawned
        && Command::new("quickshell")
            .args(["-p", qml_str.as_ref()])
            .env("ENYXMA_RECORD_OPEN_ON_START", "1")
            .stdin(Stdio::null())
            .stdout(Stdio::null())
            .stderr(Stdio::null())
            .spawn()
            .is_err()
    {
        eprintln!("enyxma-record: failed to launch Studio UI");
        std::process::exit(1);
    }
}

fn find_in_path(bin: &str) -> Option<std::path::PathBuf> {
    let path_var = std::env::var_os("PATH")?;
    for dir in std::env::split_paths(&path_var) {
        let candidate = dir.join(bin);
        if candidate.is_file() {
            return Some(candidate);
        }
    }
    None
}

fn read_enyxma_setting(key: &str) -> Option<String> {
    let raw = std::fs::read_to_string(config_dir().join("settings.json")).ok()?;
    let val: serde_json::Value = serde_json::from_str(&raw).ok()?;
    val.get(key)
        .and_then(|v| v.as_str())
        .map(|s| s.trim().to_string())
        .filter(|s| !s.is_empty())
}

fn handle_open_dir() {
    let dir = recordings_dir(&load_user_config());
    let _ = std::fs::create_dir_all(&dir);
    let dir_str = dir.to_string_lossy().to_string();

    if let Ok(env_fm) = std::env::var("FILEMANAGER") {
        let trimmed = env_fm.trim();
        if !trimmed.is_empty() && find_in_path(trimmed).is_some() {
            let _ = Command::new(trimmed)
                .arg(&dir_str)
                .stdin(Stdio::null())
                .stdout(Stdio::null())
                .stderr(Stdio::null())
                .spawn();
            return;
        }
    }

    if let Some(pref_fm) = read_enyxma_setting("defaultFileManager") {
        if pref_fm == "yazi" && find_in_path("yazi").is_some() {
            let term = read_enyxma_setting("defaultTerminal")
                .filter(|t| find_in_path(t).is_some())
                .or_else(|| {
                    ["kitty", "foot", "alacritty", "wezterm", "konsole"]
                        .into_iter()
                        .find(|t| find_in_path(t).is_some())
                        .map(str::to_string)
                });
            if let Some(t) = term {
                let _ = Command::new(t)
                    .args(["-e", "yazi", &dir_str])
                    .stdin(Stdio::null())
                    .stdout(Stdio::null())
                    .stderr(Stdio::null())
                    .spawn();
                return;
            }
        } else if find_in_path(&pref_fm).is_some() {
            let _ = Command::new(pref_fm)
                .arg(&dir_str)
                .stdin(Stdio::null())
                .stdout(Stdio::null())
                .stderr(Stdio::null())
                .spawn();
            return;
        }
    }

    for gui_fm in ["dolphin", "nautilus", "thunar", "nemo", "pcmanfm", "caja"] {
        if find_in_path(gui_fm).is_some() {
            let _ = Command::new(gui_fm)
                .arg(&dir_str)
                .stdin(Stdio::null())
                .stdout(Stdio::null())
                .stderr(Stdio::null())
                .spawn();
            return;
        }
    }

    let _ = Command::new("xdg-open")
        .arg(&dir_str)
        .stdin(Stdio::null())
        .stdout(Stdio::null())
        .stderr(Stdio::null())
        .spawn();
}

fn percent_encode_uri_path(path: &str) -> String {
    let mut out = String::with_capacity(path.len() + 8);
    for b in path.bytes() {
        let safe = b.is_ascii_alphanumeric() || matches!(b, b'/' | b'-' | b'_' | b'.' | b'~');
        if safe {
            out.push(b as char);
        } else {
            out.push_str(&format!("%{b:02X}"));
        }
    }
    out
}

fn handle_copy_file(path: &str) {
    let uri = format!("file://{}\r\n", percent_encode_uri_path(path));
    let Ok(mut child) = Command::new("wl-copy")
        .args(["--type", "text/uri-list"])
        .stdin(Stdio::piped())
        .stdout(Stdio::null())
        .stderr(Stdio::null())
        .spawn()
    else {
        eprintln!("enyxma-record: failed to run wl-copy");
        std::process::exit(1);
    };
    if let Some(mut stdin) = child.stdin.take() {
        let _ = stdin.write_all(uri.as_bytes());
    }
    let _ = child.wait();
}

fn handle_osd(badge: &str, text: &str) {
    let Some(qml_path) = resolve_studio_qml() else {
        return;
    };
    let qml_str = qml_path.to_string_lossy();
    let _ = Command::new("quickshell")
        .args([
            "-p",
            qml_str.as_ref(),
            "ipc",
            "call",
            "record-studio",
            "showOsd",
            badge,
            text,
        ])
        .stdin(Stdio::null())
        .stdout(Stdio::null())
        .stderr(Stdio::null())
        .status();
}
