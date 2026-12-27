use std::fs;
use std::path::{Path, PathBuf};
use std::process::Stdio;
use std::sync::Arc;
use std::time::{Duration, Instant};

use tokio::process::Command;
use tokio::sync::{broadcast, Mutex};

use crate::config::{
    format_timestamp_now, history_path, is_english, load_user_config, recordings_dir, state_dir,
};
use crate::devices::{
    build_audio_spec, focused_hyprland_monitor, list_audio_devices, list_monitors, probe_devices,
};
use crate::protocol::{
    normalize_region_geometry, CaptureTarget, DaemonState, HistoryEntry, RecordingStatus,
    ReplayOptions, Response, StartOptions,
};

struct ActiveSession {
    child_pid: u32,
    started_at: Instant,
    paused_at: Option<Instant>,
    paused_accum_ms: u64,
    target_label: String,
    output_path: PathBuf,
    fps: u32,
    desktop_audio: bool,
    mic_audio: bool,
    noise_suppression: bool,
    copy_path: bool,
    stopping: bool,
    discarded: bool,
    recorded_by_hook: bool,
}

struct ReplaySession {
    child_pid: u32,
    buffer_seconds: u32,
}

struct EngineInner {
    status: RecordingStatus,
    active: Option<ActiveSession>,
    replay: Option<ReplaySession>,
    last_saved_path: Option<String>,
    last_error: Option<String>,
}

impl Default for EngineInner {
    fn default() -> Self {
        Self {
            status: RecordingStatus::Idle,
            active: None,
            replay: None,
            last_saved_path: None,
            last_error: None,
        }
    }
}

#[derive(Clone)]
pub struct RecordEngine {
    inner: Arc<Mutex<EngineInner>>,
    start_lock: Arc<Mutex<()>>,
    replay_lock: Arc<Mutex<()>>,
    tx: broadcast::Sender<DaemonState>,
}

impl Default for RecordEngine {
    fn default() -> Self {
        Self::new()
    }
}

impl RecordEngine {
    pub fn new() -> Self {
        let (tx, _) = broadcast::channel(64);
        Self {
            inner: Arc::new(Mutex::new(EngineInner::default())),
            start_lock: Arc::new(Mutex::new(())),
            replay_lock: Arc::new(Mutex::new(())),
            tx,
        }
    }

    pub fn subscribe(&self) -> broadcast::Receiver<DaemonState> {
        self.tx.subscribe()
    }

    pub async fn snapshot(&self) -> DaemonState {
        let guard = self.inner.lock().await;
        snapshot_from_inner(&guard)
    }

    pub async fn tick_if_recording(&self) -> bool {
        let guard = self.inner.lock().await;
        if guard.status == RecordingStatus::Recording {
            let _ = self.tx.send(snapshot_from_inner(&guard));
            true
        } else {
            false
        }
    }

    pub async fn start(&self, mut opts: StartOptions) -> Response {
        let _start_guard = self.start_lock.lock().await;
        {
            let guard = self.inner.lock().await;
            if guard.status != RecordingStatus::Idle {
                return Response::Error {
                    message: "Recording already in progress".into(),
                };
            }
        }

        if let CaptureTarget::Region { geometry } = &mut opts.target {
            let Some(norm) = normalize_region_geometry(geometry) else {
                return Response::Error {
                    message: format!("Invalid or too small region geometry: {geometry}"),
                };
            };
            *geometry = norm;
        }

        if opts.fps == 0 {
            opts.fps = 60;
        }

        let cfg = load_user_config();
        let rec_dir = recordings_dir(&cfg);
        if let Err(e) = fs::create_dir_all(&rec_dir) {
            return Response::Error {
                message: format!("Failed to create recordings directory: {e}"),
            };
        }

        let (_, stamp) = format_timestamp_now();
        let output_path = opts
            .output_path
            .as_deref()
            .filter(|s| !s.trim().is_empty())
            .map(PathBuf::from)
            .unwrap_or_else(|| rec_dir.join(format!("enyxma_rec_{stamp}.mp4")));
        if let Some(parent) = output_path.parent().filter(|p| !p.as_os_str().is_empty()) {
            if let Err(e) = fs::create_dir_all(parent) {
                return Response::Error {
                    message: format!("Failed to create output directory: {e}"),
                };
            }
        }

        let need_audio = opts.desktop_audio || opts.mic_audio;
        let need_monitor_probe = matches!(&opts.target, CaptureTarget::Screen { output } if output.as_deref().is_none_or(|s| s.trim().is_empty()));

        let (probed_monitor, audio_devices) = tokio::join!(
            async {
                if !need_monitor_probe {
                    return None;
                }
                if let Some(focused) = focused_hyprland_monitor().await {
                    Some(focused)
                } else {
                    list_monitors().await.into_iter().next().map(|m| m.id)
                }
            },
            async {
                if need_audio {
                    list_audio_devices().await
                } else {
                    Vec::new()
                }
            }
        );

        let (w_arg, target_label) = match &opts.target {
            CaptureTarget::Screen { output } => {
                let mon = output
                    .as_deref()
                    .filter(|s| !s.trim().is_empty())
                    .map(ToString::to_string)
                    .or(probed_monitor)
                    .unwrap_or_else(|| "screen".to_string());
                (mon.clone(), mon)
            }
            CaptureTarget::Portal => ("portal".to_string(), "portal".to_string()),
            CaptureTarget::Region { geometry } => (geometry.clone(), format!("region:{geometry}")),
        };
        let audio_spec = build_audio_spec(
            opts.desktop_audio,
            opts.mic_audio,
            opts.noise_suppression,
            &audio_devices,
        );
        let hook_bin = resolve_hook_bin();
        let args = build_gsr_record_args(
            &w_arg,
            &opts,
            audio_spec.as_deref(),
            &hook_bin,
            &output_path,
        );

        let child = match Command::new("gpu-screen-recorder")
            .args(&args)
            .stdin(Stdio::null())
            .stdout(Stdio::null())
            .stderr(Stdio::piped())
            .spawn()
        {
            Ok(c) => c,
            Err(e) => {
                return Response::Error {
                    message: format!("Failed to spawn gpu-screen-recorder: {e}"),
                };
            }
        };

        let Some(pid) = child.id() else {
            return Response::Error {
                message: "gpu-screen-recorder exited before PID assignment".into(),
            };
        };

        let start_label = target_label.clone();
        let start_fps = opts.fps;
        let state = {
            let mut guard = self.inner.lock().await;
            guard.status = RecordingStatus::Recording;
            guard.last_error = None;
            guard.active = Some(ActiveSession {
                child_pid: pid,
                started_at: Instant::now(),
                paused_at: None,
                paused_accum_ms: 0,
                target_label,
                output_path: output_path.clone(),
                fps: opts.fps,
                desktop_audio: opts.desktop_audio,
                mic_audio: opts.mic_audio,
                noise_suppression: opts.noise_suppression,
                copy_path: opts.copy_path,
                stopping: false,
                discarded: false,
                recorded_by_hook: false,
            });
            let snap = snapshot_from_inner(&guard);
            let _ = self.tx.send(snap.clone());
            snap
        };

        if !opts.quiet_start {
            let start_toast_inner = self.inner.clone();
            tokio::spawn(async move {
                tokio::time::sleep(Duration::from_millis(150)).await;
                let alive = {
                    let guard = start_toast_inner.lock().await;
                    guard
                        .active
                        .as_ref()
                        .is_some_and(|s| s.child_pid == pid && !s.stopping)
                };
                if alive {
                    let en = is_english();
                    let title = if en {
                        "● Recording Started"
                    } else {
                        "● Kayıt Başladı"
                    };
                    let body = if en {
                        format!("{start_label} · {start_fps} fps — SUPER+CTRL+R or top bar to stop")
                    } else {
                        format!(
                            "{start_label} · {start_fps} fps — Durdurmak için SUPER+CTRL+R veya üst çubuk"
                        )
                    };
                    send_notification_timeout(title, &body, 1800).await;
                }
            });
        }

        let engine = self.clone();
        tokio::spawn(async move {
            let wait_res = child.wait_with_output().await;
            let mut should_copy = false;
            let notify_title: Option<&'static str>;
            let notify_body: Option<String>;
            let en = is_english();

            {
                let mut guard = engine.inner.lock().await;
                let Some(sess) = guard.active.take() else {
                    guard.status = RecordingStatus::Idle;
                    let _ = engine.tx.send(snapshot_from_inner(&guard));
                    return;
                };

                if sess.discarded {
                    let _ = fs::remove_file(&sess.output_path);
                    guard.status = RecordingStatus::Idle;
                    notify_title = Some(if en {
                        "Recording Discarded"
                    } else {
                        "Kayıt İptal Edildi"
                    });
                    notify_body = Some(
                        if en {
                            "Temporary recording removed."
                        } else {
                            "Geçici kayıt silindi."
                        }
                        .to_string(),
                    );
                } else {
                    let ok = match &wait_res {
                        Ok(out) => out.status.success() || sess.stopping,
                        Err(_) => false,
                    };
                    if ok && sess.output_path.exists() {
                        let path_str = sess.output_path.to_string_lossy().to_string();
                        guard.last_saved_path = Some(path_str.clone());
                        guard.status = RecordingStatus::Idle;
                        if !sess.recorded_by_hook {
                            append_history(&path_str, "regular");
                        }
                        should_copy = sess.copy_path;
                        notify_title = Some(if en {
                            "Recording Saved"
                        } else {
                            "Kayıt Tamamlandı"
                        });
                        notify_body = Some(path_str);
                    } else {
                        let err_msg = match &wait_res {
                            Ok(out) => {
                                let raw_err = String::from_utf8_lossy(&out.stderr);
                                if is_portal_user_cancel(&raw_err) {
                                    String::new()
                                } else {
                                    let cleaned: Vec<&str> = raw_err
                                        .lines()
                                        .map(str::trim)
                                        .filter(|l| {
                                            !l.is_empty()
                                                && !l.starts_with("gsr info:")
                                                && !l.starts_with("kms server info:")
                                                && !l.starts_with(
                                                    "gsr warning: failed to connect to the X server",
                                                )
                                        })
                                        .collect();
                                    if cleaned.is_empty() {
                                        format!("gpu-screen-recorder exited with {}", out.status)
                                    } else {
                                        cleaned.join(" | ")
                                    }
                                }
                            }
                            Err(e) => format!("Wait error: {e}"),
                        };
                        guard.status = RecordingStatus::Idle;
                        if err_msg.is_empty() {
                            guard.last_error = None;
                            notify_title = None;
                            notify_body = None;
                        } else {
                            guard.last_error = Some(err_msg.clone());
                            notify_title = Some(if en {
                                "Recording Failed"
                            } else {
                                "Kayıt Başarısız"
                            });
                            notify_body = Some(err_msg);
                        }
                    }
                }
                let _ = engine.tx.send(snapshot_from_inner(&guard));
            }

            if should_copy {
                if let Some(p) = &notify_body {
                    copy_to_clipboard(p).await;
                }
            }
            if let (Some(t), Some(b)) = (notify_title, notify_body) {
                send_notification(t, &b).await;
            }
        });

        Response::Ok {
            state: Box::new(state),
            devices: None,
            history: None,
            message: Some("Recording started".into()),
        }
    }

    pub async fn stop(&self) -> Response {
        let pid = {
            let mut guard = self.inner.lock().await;
            let pid = {
                let Some(sess) = guard.active.as_mut() else {
                    return Response::Error {
                        message: "No active recording".into(),
                    };
                };
                sess.stopping = true;
                sess.child_pid
            };
            guard.status = RecordingStatus::Saving;
            let _ = self.tx.send(snapshot_from_inner(&guard));
            pid
        };

        send_posix_signal(pid, libc::SIGINT);
        let state = self.snapshot().await;
        Response::Ok {
            state: Box::new(state),
            devices: None,
            history: None,
            message: Some("Stopping recording".into()),
        }
    }

    pub async fn toggle(&self, opts: Option<StartOptions>) -> Response {
        let status = self.inner.lock().await.status;
        match status {
            RecordingStatus::Idle => {
                let resolved = opts.unwrap_or_else(|| load_user_config().to_start_options());
                self.start(resolved).await
            }
            RecordingStatus::Recording | RecordingStatus::Paused => self.stop().await,
            RecordingStatus::Saving => Response::Ok {
                state: Box::new(self.snapshot().await),
                devices: None,
                history: None,
                message: Some("Saving in progress".into()),
            },
        }
    }

    pub async fn pause(&self) -> Response {
        let mut guard = self.inner.lock().await;
        let cur_status = guard.status;
        let (pid, next_status) = {
            let Some(sess) = guard.active.as_mut() else {
                return Response::Error {
                    message: "No active recording".into(),
                };
            };
            let next = match cur_status {
                RecordingStatus::Recording => {
                    sess.paused_at = Some(Instant::now());
                    RecordingStatus::Paused
                }
                RecordingStatus::Paused => {
                    if let Some(p) = sess.paused_at.take() {
                        sess.paused_accum_ms += p.elapsed().as_millis() as u64;
                    }
                    RecordingStatus::Recording
                }
                _ => {
                    return Response::Error {
                        message: "Cannot pause while saving".into(),
                    };
                }
            };
            (sess.child_pid, next)
        };
        guard.status = next_status;
        send_posix_signal(pid, libc::SIGUSR2);
        let snap = snapshot_from_inner(&guard);
        let _ = self.tx.send(snap.clone());
        Response::Ok {
            state: Box::new(snap),
            devices: None,
            history: None,
            message: None,
        }
    }

    pub async fn discard(&self) -> Response {
        let pid = {
            let mut guard = self.inner.lock().await;
            let pid = {
                let Some(sess) = guard.active.as_mut() else {
                    return Response::Error {
                        message: "No active recording".into(),
                    };
                };
                sess.discarded = true;
                sess.stopping = true;
                sess.child_pid
            };
            guard.status = RecordingStatus::Saving;
            let _ = self.tx.send(snapshot_from_inner(&guard));
            pid
        };

        send_posix_signal(pid, libc::SIGINT);
        let inner = self.inner.clone();
        tokio::spawn(async move {
            tokio::time::sleep(Duration::from_millis(1500)).await;
            let guard = inner.lock().await;
            if let Some(sess) = &guard.active {
                if sess.child_pid == pid && sess.discarded {
                    send_posix_signal(pid, libc::SIGKILL);
                }
            }
        });

        Response::Ok {
            state: Box::new(self.snapshot().await),
            devices: None,
            history: None,
            message: Some("Discarding recording".into()),
        }
    }

    pub async fn replay_start(&self, mut opts: ReplayOptions) -> Response {
        let _replay_guard = self.replay_lock.lock().await;
        {
            let guard = self.inner.lock().await;
            if guard.replay.is_some() {
                return Response::Error {
                    message: "Replay buffer is already running".into(),
                };
            }
        }

        if opts.fps == 0 {
            opts.fps = 60;
        }
        if opts.buffer_seconds < 2 {
            opts.buffer_seconds = 60;
        } else if opts.buffer_seconds > 300 {
            opts.buffer_seconds = 300;
        }

        let cfg = load_user_config();
        let rec_dir = recordings_dir(&cfg);
        if let Err(e) = fs::create_dir_all(&rec_dir) {
            return Response::Error {
                message: format!("Failed to create recordings directory: {e}"),
            };
        }

        let w_arg = if let Some(name) = opts.output.as_deref().filter(|s| !s.trim().is_empty()) {
            name.to_string()
        } else if let Some(focused) = focused_hyprland_monitor().await {
            focused
        } else {
            list_monitors()
                .await
                .into_iter()
                .next()
                .map(|m| m.id)
                .unwrap_or_else(|| "screen".to_string())
        };

        let audio_devices = if opts.desktop_audio || opts.mic_audio {
            list_audio_devices().await
        } else {
            Vec::new()
        };
        let audio_spec = build_audio_spec(
            opts.desktop_audio,
            opts.mic_audio,
            opts.noise_suppression,
            &audio_devices,
        );
        let hook_bin = resolve_hook_bin();
        let args = build_gsr_replay_args(&w_arg, &opts, audio_spec.as_deref(), &hook_bin, &rec_dir);

        let mut child = match Command::new("gpu-screen-recorder")
            .args(&args)
            .stdin(Stdio::null())
            .stdout(Stdio::null())
            .stderr(Stdio::null())
            .spawn()
        {
            Ok(c) => c,
            Err(e) => {
                return Response::Error {
                    message: format!("Failed to spawn replay buffer: {e}"),
                };
            }
        };

        let Some(pid) = child.id() else {
            return Response::Error {
                message: "Replay buffer exited before PID assignment".into(),
            };
        };

        let state = {
            let mut guard = self.inner.lock().await;
            guard.replay = Some(ReplaySession {
                child_pid: pid,
                buffer_seconds: opts.buffer_seconds,
            });
            let snap = snapshot_from_inner(&guard);
            let _ = self.tx.send(snap.clone());
            snap
        };

        let engine = self.clone();
        tokio::spawn(async move {
            let _ = child.wait().await;
            let mut guard = engine.inner.lock().await;
            guard.replay = None;
            let _ = engine.tx.send(snapshot_from_inner(&guard));
        });

        Response::Ok {
            state: Box::new(state),
            devices: None,
            history: None,
            message: Some("Replay buffer started".into()),
        }
    }

    pub async fn replay_stop(&self) -> Response {
        let pid = {
            let guard = self.inner.lock().await;
            let Some(rep) = &guard.replay else {
                return Response::Error {
                    message: "Replay buffer is not running".into(),
                };
            };
            rep.child_pid
        };
        send_posix_signal(pid, libc::SIGINT);
        Response::Ok {
            state: Box::new(self.snapshot().await),
            devices: None,
            history: None,
            message: Some("Stopping replay buffer".into()),
        }
    }

    pub async fn replay_save(&self) -> Response {
        let pid = {
            let guard = self.inner.lock().await;
            let Some(rep) = &guard.replay else {
                return Response::Error {
                    message: "Replay buffer is not running".into(),
                };
            };
            rep.child_pid
        };
        send_posix_signal(pid, libc::SIGUSR1);
        Response::Ok {
            state: Box::new(self.snapshot().await),
            devices: None,
            history: None,
            message: Some("Replay save requested".into()),
        }
    }

    pub async fn devices(&self) -> Response {
        let report = probe_devices().await;
        Response::Ok {
            state: Box::new(self.snapshot().await),
            devices: Some(report),
            history: None,
            message: None,
        }
    }

    pub async fn history(&self, limit: Option<usize>) -> Response {
        let items = load_history(limit.unwrap_or(20));
        Response::Ok {
            state: Box::new(self.snapshot().await),
            devices: None,
            history: Some(items),
            message: None,
        }
    }

    pub async fn delete_history(&self, target_path: &str) -> Response {
        let mut items = load_history(50);
        let before_len = items.len();
        items.retain(|e| e.path != target_path);
        if items.len() == before_len {
            return Response::Error {
                message: "Recording not found in history".into(),
            };
        }
        let cfg = load_user_config();
        let rec_dir = recordings_dir(&cfg);
        if let (Ok(base), Ok(cand)) = (fs::canonicalize(&rec_dir), fs::canonicalize(target_path)) {
            if cand.starts_with(&base) && cand.is_file() {
                let _ = fs::remove_file(&cand);
            }
        }
        save_history(&items);

        let state = {
            let mut guard = self.inner.lock().await;
            if guard.last_saved_path.as_deref() == Some(target_path) {
                guard.last_saved_path = items.first().map(|e| e.path.clone());
            }
            let snap = snapshot_from_inner(&guard);
            let _ = self.tx.send(snap.clone());
            snap
        };

        Response::Ok {
            state: Box::new(state),
            devices: None,
            history: Some(items),
            message: Some("Recording deleted".into()),
        }
    }

    pub async fn clear_error(&self) -> Response {
        let state = {
            let mut guard = self.inner.lock().await;
            guard.last_error = None;
            let snap = snapshot_from_inner(&guard);
            let _ = self.tx.send(snap.clone());
            snap
        };
        Response::Ok {
            state: Box::new(state),
            devices: None,
            history: None,
            message: None,
        }
    }

    pub async fn on_saved(&self, path: String, kind: String) -> Response {
        append_history(&path, &kind);
        let state = {
            let mut guard = self.inner.lock().await;
            if let Some(sess) = guard.active.as_mut() {
                if sess.output_path == Path::new(&path) {
                    sess.recorded_by_hook = true;
                }
            }
            guard.last_saved_path = Some(path.clone());
            let snap = snapshot_from_inner(&guard);
            let _ = self.tx.send(snap.clone());
            snap
        };
        if kind == "replay" {
            let en = is_english();
            let title = if en {
                "Replay Saved"
            } else {
                "Anlık Tekrar Kaydedildi"
            };
            send_notification(title, &path).await;
        }
        Response::Ok {
            state: Box::new(state),
            devices: None,
            history: None,
            message: None,
        }
    }

    pub async fn shutdown_children(&self) {
        let (active_pid, replay_pid) = {
            let guard = self.inner.lock().await;
            (
                guard.active.as_ref().map(|s| s.child_pid),
                guard.replay.as_ref().map(|r| r.child_pid),
            )
        };
        if let Some(pid) = active_pid {
            send_posix_signal(pid, libc::SIGINT);
        }
        if let Some(pid) = replay_pid {
            send_posix_signal(pid, libc::SIGINT);
        }
        // MP4 dosyasinin duzgun kapatilmasi icin en fazla 3 sn bekle
        let pids: Vec<u32> = [active_pid, replay_pid].into_iter().flatten().collect();
        if !pids.is_empty() {
            for _ in 0..30 {
                let any_alive = pids
                    .iter()
                    .any(|&p| unsafe { libc::kill(p as libc::pid_t, 0) } == 0);
                if !any_alive {
                    break;
                }
                tokio::time::sleep(std::time::Duration::from_millis(100)).await;
            }
        }
    }
}

pub fn build_gsr_record_args(
    w_arg: &str,
    opts: &StartOptions,
    audio_spec: Option<&str>,
    hook_bin: &Path,
    output_file: &Path,
) -> Vec<String> {
    let mut args = match &opts.target {
        CaptureTarget::Region { geometry } => vec![
            "-w".to_string(),
            "region".to_string(),
            "-region".to_string(),
            geometry.clone(),
        ],
        _ => vec!["-w".to_string(), w_arg.to_string()],
    };
    args.extend([
        "-f".to_string(),
        opts.fps.to_string(),
        "-k".to_string(),
        opts.codec.as_gsr_str().to_string(),
        "-q".to_string(),
        opts.quality.as_gsr_str().to_string(),
        "-ac".to_string(),
        "aac".to_string(),
        "-fm".to_string(),
        "cfr".to_string(),
        "-cr".to_string(),
        "limited".to_string(),
        "-cursor".to_string(),
        if opts.cursor { "yes" } else { "no" }.to_string(),
    ]);
    if let Some(audio) = audio_spec {
        args.push("-a".to_string());
        args.push(audio.to_string());
    }
    args.extend([
        "-sc".to_string(),
        hook_bin.to_string_lossy().to_string(),
        "-o".to_string(),
        output_file.to_string_lossy().to_string(),
    ]);
    args
}

pub fn build_gsr_replay_args(
    w_arg: &str,
    opts: &ReplayOptions,
    audio_spec: Option<&str>,
    hook_bin: &Path,
    output_dir: &Path,
) -> Vec<String> {
    let mut args = vec![
        "-w".to_string(),
        w_arg.to_string(),
        "-c".to_string(),
        "mp4".to_string(),
        "-f".to_string(),
        opts.fps.to_string(),
        "-k".to_string(),
        "h264".to_string(),
        "-bm".to_string(),
        "cbr".to_string(),
        "-q".to_string(),
        "16000".to_string(),
        "-ac".to_string(),
        "aac".to_string(),
        "-r".to_string(),
        opts.buffer_seconds.to_string(),
        "-replay-storage".to_string(),
        "ram".to_string(),
    ];
    if let Some(audio) = audio_spec {
        args.push("-a".to_string());
        args.push(audio.to_string());
    }
    args.extend([
        "-sc".to_string(),
        hook_bin.to_string_lossy().to_string(),
        "-o".to_string(),
        output_dir.to_string_lossy().to_string(),
    ]);
    args
}

fn snapshot_from_inner(inner: &EngineInner) -> DaemonState {
    let elapsed_ms = inner
        .active
        .as_ref()
        .map(|s| {
            let total = s.started_at.elapsed().as_millis() as u64;
            let active_pause = s
                .paused_at
                .map(|p| p.elapsed().as_millis() as u64)
                .unwrap_or(0);
            total.saturating_sub(s.paused_accum_ms + active_pause)
        })
        .unwrap_or(0);

    DaemonState {
        status: inner.status,
        elapsed_ms,
        target_label: inner.active.as_ref().map(|s| s.target_label.clone()),
        output_path: inner
            .active
            .as_ref()
            .map(|s| s.output_path.to_string_lossy().to_string()),
        fps: inner.active.as_ref().map(|s| s.fps),
        desktop_audio: inner.active.as_ref().is_some_and(|s| s.desktop_audio),
        mic_audio: inner.active.as_ref().is_some_and(|s| s.mic_audio),
        noise_suppression: inner.active.as_ref().is_some_and(|s| s.noise_suppression),
        replay_running: inner.replay.is_some(),
        replay_buffer_seconds: inner.replay.as_ref().map(|r| r.buffer_seconds),
        last_saved_path: inner.last_saved_path.clone(),
        last_error: inner.last_error.clone(),
    }
}

fn resolve_hook_bin() -> PathBuf {
    if let Ok(exe) = std::env::current_exe() {
        if let Some(dir) = exe.parent() {
            let candidate = dir.join("enyxma-record-hook");
            if candidate.exists() {
                return candidate;
            }
        }
    }
    PathBuf::from("enyxma-record-hook")
}

fn send_posix_signal(pid: u32, sig: i32) {
    unsafe {
        libc::kill(pid as libc::pid_t, sig);
    }
}

async fn send_notification(title: &str, body: &str) {
    send_notification_timeout(title, body, 3000).await;
}

async fn send_notification_timeout(title: &str, body: &str, timeout_ms: u32) {
    let t = timeout_ms.to_string();
    let _ = Command::new("notify-send")
        .args(["-a", "Enyxma Record", "-t", &t, title, body])
        .stdin(Stdio::null())
        .stdout(Stdio::null())
        .stderr(Stdio::null())
        .status()
        .await;
}

async fn copy_to_clipboard(text: &str) {
    let Ok(mut child) = Command::new("wl-copy")
        .stdin(Stdio::piped())
        .stdout(Stdio::null())
        .stderr(Stdio::null())
        .spawn()
    else {
        return;
    };
    if let Some(mut stdin) = child.stdin.take() {
        use tokio::io::AsyncWriteExt;
        let _ = stdin.write_all(text.as_bytes()).await;
    }
    let _ = child.wait().await;
}

fn is_portal_user_cancel(stderr: &str) -> bool {
    let lower = stderr.to_ascii_lowercase();
    lower.contains("canceled by the user")
        || lower.contains("cancelled by the user")
        || lower.contains("selectsources failed")
}

fn load_history(limit: usize) -> Vec<HistoryEntry> {
    let path = history_path();
    let Ok(raw) = fs::read_to_string(path) else {
        return Vec::new();
    };
    let mut list: Vec<HistoryEntry> = serde_json::from_str(&raw).unwrap_or_default();
    list.retain(|e| Path::new(&e.path).exists());
    list.truncate(limit);
    list
}

fn save_history(list: &[HistoryEntry]) {
    let sdir = state_dir();
    let _ = fs::create_dir_all(&sdir);
    if let Ok(json) = serde_json::to_string_pretty(list) {
        let target = history_path();
        let tmp = target.with_extension("json.tmp");
        if fs::write(&tmp, json).is_ok() {
            let _ = fs::rename(&tmp, &target);
        }
    }
}

fn append_history(path: &str, kind: &str) {
    let mut list = load_history(50);
    let (ts, _) = format_timestamp_now();
    let size_bytes = fs::metadata(path).map(|m| m.len()).unwrap_or(0);
    list.retain(|e| e.path != path);
    list.insert(
        0,
        HistoryEntry {
            path: path.to_string(),
            kind: kind.to_string(),
            timestamp_unix: ts,
            size_bytes,
        },
    );
    list.truncate(50);
    save_history(&list);
}

#[cfg(test)]
mod tests {
    use std::path::Path;

    use super::{build_gsr_record_args, build_gsr_replay_args, is_portal_user_cancel};
    use crate::protocol::{CaptureTarget, ReplayOptions, StartOptions};

    #[test]
    fn detects_portal_user_cancel() {
        assert!(is_portal_user_cancel(
            "gsr error: gsr_capture_portal_setup_dbus: SelectSources failed | It seems like desktop portal capture was canceled by the user."
        ));
        assert!(!is_portal_user_cancel(
            "gsr error: gsr_kms_client_init: kms server died"
        ));
    }

    #[test]
    fn builds_region_record_args() {
        let opts = StartOptions {
            target: CaptureTarget::Region {
                geometry: "640x480+10+20".into(),
            },
            fps: 60,
            ..StartOptions::default()
        };
        let args = build_gsr_record_args(
            "640x480+10+20",
            &opts,
            Some("default_output|rnnoise_source"),
            Path::new("/usr/bin/enyxma-record-hook"),
            Path::new("/tmp/out.mp4"),
        );
        assert!(args.windows(2).any(|w| w == ["-w", "region"]));
        assert!(args.windows(2).any(|w| w == ["-region", "640x480+10+20"]));
        assert!(args
            .windows(2)
            .any(|w| w == ["-a", "default_output|rnnoise_source"]));
        assert!(args.windows(2).any(|w| w == ["-o", "/tmp/out.mp4"]));
    }

    #[test]
    fn builds_replay_args() {
        let opts = ReplayOptions::default();
        let args = build_gsr_replay_args(
            "DP-1",
            &opts,
            Some("default_output"),
            Path::new("/usr/bin/enyxma-record-hook"),
            Path::new("/tmp/recordings"),
        );
        assert!(args.windows(2).any(|w| w == ["-r", "60"]));
        assert!(args.windows(2).any(|w| w == ["-replay-storage", "ram"]));
        assert!(args.windows(2).any(|w| w == ["-bm", "cbr"]));
    }
}
