use std::fs;
use std::path::PathBuf;

use serde::{Deserialize, Serialize};

use crate::protocol::{QualityPreset, StartOptions, VideoCodec};

fn default_true() -> bool {
    true
}

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(default)]
pub struct UserConfig {
    pub target: String,
    pub fps: u32,
    pub codec: VideoCodec,
    pub quality: QualityPreset,
    pub desktop_audio: bool,
    pub mic_audio: bool,
    pub noise_suppression: bool,
    pub cursor: bool,
    pub copy_path: bool,
    #[serde(default = "default_true")]
    pub show_reticle: bool,
    #[serde(default = "default_true")]
    pub show_osd: bool,
    pub countdown_secs: u32,
    pub replay_seconds: u32,
    pub recordings_dir: Option<String>,
}

impl Default for UserConfig {
    fn default() -> Self {
        Self {
            target: "screen".to_string(),
            fps: 60,
            codec: VideoCodec::H264,
            quality: QualityPreset::VeryHigh,
            desktop_audio: true,
            mic_audio: false,
            noise_suppression: true,
            cursor: true,
            copy_path: false,
            show_reticle: true,
            show_osd: true,
            countdown_secs: 0,
            replay_seconds: 60,
            recordings_dir: None,
        }
    }
}

impl UserConfig {
    pub fn to_start_options(&self) -> StartOptions {
        StartOptions {
            fps: self.fps,
            codec: self.codec,
            quality: self.quality,
            desktop_audio: self.desktop_audio,
            mic_audio: self.mic_audio,
            noise_suppression: self.noise_suppression,
            cursor: self.cursor,
            copy_path: self.copy_path,
            ..StartOptions::default()
        }
    }
}

pub fn runtime_dir() -> PathBuf {
    if let Ok(dir) = std::env::var("XDG_RUNTIME_DIR") {
        if !dir.trim().is_empty() {
            return PathBuf::from(dir).join("enyxma-record");
        }
    }
    let uid = unsafe { libc::getuid() };
    PathBuf::from(format!("/tmp/enyxma-record-{uid}"))
}

pub fn socket_path() -> PathBuf {
    runtime_dir().join("control.sock")
}

pub fn config_dir() -> PathBuf {
    if let Ok(dir) = std::env::var("XDG_CONFIG_HOME") {
        if !dir.trim().is_empty() {
            return PathBuf::from(dir).join("enyxma");
        }
    }
    if let Ok(home) = std::env::var("HOME") {
        if !home.trim().is_empty() {
            return PathBuf::from(home).join(".config").join("enyxma");
        }
    }
    PathBuf::from(".config/enyxma")
}

pub fn state_dir() -> PathBuf {
    if let Ok(dir) = std::env::var("XDG_STATE_HOME") {
        if !dir.trim().is_empty() {
            return PathBuf::from(dir).join("enyxma-record");
        }
    }
    if let Ok(home) = std::env::var("HOME") {
        if !home.trim().is_empty() {
            return PathBuf::from(home)
                .join(".local")
                .join("state")
                .join("enyxma-record");
        }
    }
    PathBuf::from(".local/state/enyxma-record")
}

pub fn history_path() -> PathBuf {
    state_dir().join("history.json")
}

pub fn traces_dir() -> PathBuf {
    state_dir().join("traces")
}

pub fn trace_path_for_video(video_path: &std::path::Path) -> PathBuf {
    let stem = video_path
        .file_stem()
        .and_then(|s| s.to_str())
        .unwrap_or("recording");
    traces_dir().join(format!("{stem}.cursor.json"))
}

pub fn load_user_config() -> UserConfig {
    let path = config_dir().join("record.json");
    let Ok(raw) = fs::read_to_string(path) else {
        return UserConfig::default();
    };
    serde_json::from_str(&raw).unwrap_or_default()
}

pub fn recordings_dir(cfg: &UserConfig) -> PathBuf {
    if let Some(custom) = &cfg.recordings_dir {
        if !custom.trim().is_empty() {
            return PathBuf::from(custom.trim());
        }
    }

    let videos_root = std::env::var("XDG_VIDEOS_DIR")
        .ok()
        .filter(|s| !s.trim().is_empty())
        .map(PathBuf::from)
        .unwrap_or_else(|| {
            std::env::var("HOME")
                .ok()
                .filter(|s| !s.trim().is_empty())
                .map(|h| PathBuf::from(h).join("Videos"))
                .unwrap_or_else(|| PathBuf::from("Videos"))
        });

    videos_root.join("Recordings")
}

pub fn is_english() -> bool {
    let path = config_dir().join("settings.json");
    let Ok(raw) = fs::read_to_string(path) else {
        return false;
    };
    let Ok(val) = serde_json::from_str::<serde_json::Value>(&raw) else {
        return false;
    };
    val.get("language")
        .and_then(|v| v.as_str())
        .is_some_and(|l| l.eq_ignore_ascii_case("en"))
}

pub fn format_timestamp_now() -> (u64, String) {
    unsafe {
        let now = libc::time(std::ptr::null_mut());
        let mut tm: libc::tm = std::mem::zeroed();
        libc::localtime_r(&now, &mut tm);
        let stamp = format!(
            "{:04}{:02}{:02}_{:02}{:02}{:02}",
            tm.tm_year + 1900,
            tm.tm_mon + 1,
            tm.tm_mday,
            tm.tm_hour,
            tm.tm_min,
            tm.tm_sec
        );
        (now.max(0) as u64, stamp)
    }
}
