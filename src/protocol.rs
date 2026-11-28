use serde::{Deserialize, Serialize};

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, Eq)]
#[serde(tag = "kind", rename_all = "snake_case")]
pub enum CaptureTarget {
    Screen { output: Option<String> },
    Portal,
    Region { geometry: String },
}

impl Default for CaptureTarget {
    fn default() -> Self {
        Self::Screen { output: None }
    }
}

pub fn normalize_region_geometry(s: &str) -> Option<String> {
    let (size_part, pos_part) = s.trim().split_once('+')?;
    let (w_str, h_str) = size_part.split_once('x')?;
    let (x_str, y_str) = pos_part.split_once('+')?;
    let all_digits = [w_str, h_str, x_str, y_str]
        .iter()
        .all(|p| !p.is_empty() && p.bytes().all(|b| b.is_ascii_digit()));
    if !all_digits {
        return None;
    }
    let w = w_str.parse::<u32>().ok()? & !1;
    let h = h_str.parse::<u32>().ok()? & !1;
    let x = x_str.parse::<u32>().ok()?;
    let y = y_str.parse::<u32>().ok()?;
    if w < 16 || h < 16 {
        return None;
    }
    Some(format!("{w}x{h}+{x}+{y}"))
}

pub fn is_valid_region_geometry(s: &str) -> bool {
    normalize_region_geometry(s).is_some()
}

#[derive(Debug, Clone, Copy, Serialize, Deserialize, PartialEq, Eq)]
#[serde(rename_all = "snake_case")]
pub enum ExportPreset {
    Social,
    Mockup,
    AutoZoom,
}

impl ExportPreset {
    pub fn as_suffix(self) -> &'static str {
        match self {
            Self::Social => "social",
            Self::Mockup => "mockup",
            Self::AutoZoom => "zoom",
        }
    }
}

#[derive(Debug, Clone, Copy, Serialize, Deserialize, PartialEq, Eq, Default)]
#[serde(rename_all = "snake_case")]
pub enum VideoCodec {
    #[default]
    H264,
    Hevc,
    Av1,
}

impl VideoCodec {
    pub fn as_gsr_str(self) -> &'static str {
        match self {
            Self::H264 => "h264",
            Self::Hevc => "hevc",
            Self::Av1 => "av1",
        }
    }
}

#[derive(Debug, Clone, Copy, Serialize, Deserialize, PartialEq, Eq, Default)]
#[serde(rename_all = "snake_case")]
pub enum QualityPreset {
    Medium,
    High,
    #[default]
    VeryHigh,
    Ultra,
}

impl QualityPreset {
    pub fn as_gsr_str(self) -> &'static str {
        match self {
            Self::Medium => "medium",
            Self::High => "high",
            Self::VeryHigh => "very_high",
            Self::Ultra => "ultra",
        }
    }
}

#[derive(Debug, Clone, Copy, Serialize, Deserialize, PartialEq, Eq, Default)]
#[serde(rename_all = "snake_case")]
pub enum RecordingStatus {
    #[default]
    Idle,
    Recording,
    Paused,
    Saving,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(default)]
pub struct StartOptions {
    pub target: CaptureTarget,
    pub fps: u32,
    pub codec: VideoCodec,
    pub quality: QualityPreset,
    pub desktop_audio: bool,
    pub mic_audio: bool,
    pub noise_suppression: bool,
    pub cursor: bool,
    pub copy_path: bool,
    pub quiet_start: bool,
    pub output_path: Option<String>,
}

impl Default for StartOptions {
    fn default() -> Self {
        Self {
            target: CaptureTarget::default(),
            fps: 60,
            codec: VideoCodec::H264,
            quality: QualityPreset::VeryHigh,
            desktop_audio: true,
            mic_audio: false,
            noise_suppression: true,
            cursor: true,
            copy_path: false,
            quiet_start: false,
            output_path: None,
        }
    }
}

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(default)]
pub struct ReplayOptions {
    pub output: Option<String>,
    pub fps: u32,
    pub buffer_seconds: u32,
    pub desktop_audio: bool,
    pub mic_audio: bool,
    pub noise_suppression: bool,
}

impl Default for ReplayOptions {
    fn default() -> Self {
        Self {
            output: None,
            fps: 60,
            buffer_seconds: 60,
            desktop_audio: true,
            mic_audio: false,
            noise_suppression: true,
        }
    }
}

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, Eq)]
pub struct DeviceInfo {
    pub id: String,
    pub description: String,
}

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, Eq)]
pub struct WindowInfo {
    pub address: String,
    pub title: String,
    pub class: String,
    pub geometry: String,
    pub focused: bool,
}

#[derive(Debug, Clone, Serialize, Deserialize, Default)]
pub struct DevicesReport {
    pub monitors: Vec<DeviceInfo>,
    pub audio_devices: Vec<DeviceInfo>,
    #[serde(default)]
    pub windows: Vec<WindowInfo>,
    pub focused_monitor: Option<String>,
    pub rnnoise_available: bool,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct HistoryEntry {
    pub path: String,
    pub kind: String,
    pub timestamp_unix: u64,
    pub size_bytes: u64,
}

#[derive(Debug, Clone, Serialize, Deserialize, Default)]
pub struct DaemonState {
    pub status: RecordingStatus,
    pub elapsed_ms: u64,
    pub target_label: Option<String>,
    pub output_path: Option<String>,
    pub fps: Option<u32>,
    pub desktop_audio: bool,
    pub mic_audio: bool,
    pub noise_suppression: bool,
    pub replay_running: bool,
    pub replay_buffer_seconds: Option<u32>,
    #[serde(default)]
    pub export_active: bool,
    #[serde(default)]
    pub export_preset: Option<String>,
    pub last_saved_path: Option<String>,
    pub last_error: Option<String>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(tag = "cmd", rename_all = "snake_case")]
pub enum Request {
    Status,
    Start { opts: StartOptions },
    Stop,
    Toggle { opts: Option<StartOptions> },
    Pause,
    Discard,
    ReplayStart { opts: ReplayOptions },
    ReplayStop,
    ReplaySave,
    Devices,
    History { limit: Option<usize> },
    DeleteHistory { path: String },
    ClearError,
    Export { path: String, preset: ExportPreset },
    OnSaved { path: String, kind: String },
    Subscribe,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(tag = "status", rename_all = "snake_case")]
pub enum Response {
    Ok {
        state: Box<DaemonState>,
        #[serde(skip_serializing_if = "Option::is_none")]
        devices: Option<DevicesReport>,
        #[serde(skip_serializing_if = "Option::is_none")]
        history: Option<Vec<HistoryEntry>>,
        #[serde(skip_serializing_if = "Option::is_none")]
        message: Option<String>,
    },
    Error {
        message: String,
    },
}

#[cfg(test)]
mod tests {
    use super::{is_valid_region_geometry, normalize_region_geometry};

    #[test]
    fn valid_geometries_pass() {
        assert!(is_valid_region_geometry("1920x1080+0+0"));
        assert!(is_valid_region_geometry("800x600+120+45"));
    }

    #[test]
    fn normalizes_odd_dimensions_to_even() {
        assert_eq!(
            normalize_region_geometry("813x547+120+80").as_deref(),
            Some("812x546+120+80")
        );
        assert_eq!(normalize_region_geometry("15x100+0+0"), None);
    }

    #[test]
    fn invalid_geometries_fail() {
        assert!(!is_valid_region_geometry("0x600+0+0"));
        assert!(!is_valid_region_geometry("800x0+0+0"));
        assert!(!is_valid_region_geometry("800x600-10+0"));
        assert!(!is_valid_region_geometry("800x600+0+0;rm -rf"));
        assert!(!is_valid_region_geometry(""));
    }
}
