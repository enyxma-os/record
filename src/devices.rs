use tokio::process::Command;

use crate::protocol::{DeviceInfo, DevicesReport};

pub fn parse_pipe_list(stdout: &str) -> Vec<DeviceInfo> {
    stdout
        .lines()
        .filter_map(|line| {
            let trimmed = line.trim();
            if trimmed.is_empty() {
                return None;
            }
            let (id, desc) = trimmed
                .split_once('|')
                .map(|(a, b)| (a.trim(), b.trim()))
                .unwrap_or((trimmed, trimmed));
            if id.is_empty() {
                return None;
            }
            Some(DeviceInfo {
                id: id.to_string(),
                description: desc.to_string(),
            })
        })
        .collect()
}

pub fn rnnoise_available(audio_devices: &[DeviceInfo]) -> bool {
    audio_devices
        .iter()
        .any(|d| d.id == "rnnoise_source" || d.id.contains("rnnoise_source"))
}

pub fn build_audio_spec(
    desktop_audio: bool,
    mic_audio: bool,
    noise_suppression: bool,
    audio_devices: &[DeviceInfo],
) -> Option<String> {
    let mut parts: Vec<String> = Vec::new();
    if desktop_audio {
        parts.push("default_output".to_string());
    }
    if mic_audio {
        if noise_suppression {
            if let Some(rn) = audio_devices
                .iter()
                .find(|d| d.id == "rnnoise_source" || d.id.contains("rnnoise_source"))
            {
                parts.push(rn.id.clone());
            } else {
                parts.push("default_input".to_string());
            }
        } else {
            parts.push("default_input".to_string());
        }
    }
    if parts.is_empty() {
        None
    } else {
        Some(parts.join("|"))
    }
}

pub async fn list_monitors() -> Vec<DeviceInfo> {
    let Ok(out) = Command::new("gpu-screen-recorder")
        .arg("--list-monitors")
        .output()
        .await
    else {
        return Vec::new();
    };
    parse_pipe_list(&String::from_utf8_lossy(&out.stdout))
}

pub async fn list_audio_devices() -> Vec<DeviceInfo> {
    let Ok(out) = Command::new("gpu-screen-recorder")
        .arg("--list-audio-devices")
        .output()
        .await
    else {
        return Vec::new();
    };
    parse_pipe_list(&String::from_utf8_lossy(&out.stdout))
}

pub async fn focused_hyprland_monitor() -> Option<String> {
    let Ok(out) = Command::new("hyprctl")
        .args(["monitors", "-j"])
        .output()
        .await
    else {
        return None;
    };
    if !out.status.success() {
        return None;
    }
    let Ok(arr) = serde_json::from_slice::<Vec<serde_json::Value>>(&out.stdout) else {
        return None;
    };
    for m in arr {
        if m.get("focused").and_then(|v| v.as_bool()) == Some(true) {
            if let Some(name) = m.get("name").and_then(|v| v.as_str()) {
                return Some(name.to_string());
            }
        }
    }
    None
}

pub async fn probe_devices() -> DevicesReport {
    let (monitors, audio_devices, focused_monitor) = tokio::join!(
        list_monitors(),
        list_audio_devices(),
        focused_hyprland_monitor()
    );
    let rnnoise = rnnoise_available(&audio_devices);
    DevicesReport {
        monitors,
        audio_devices,
        focused_monitor,
        rnnoise_available: rnnoise,
    }
}

#[cfg(test)]
mod tests {
    use super::{build_audio_spec, parse_pipe_list, rnnoise_available};
    use crate::protocol::DeviceInfo;

    #[test]
    fn parses_gsr_pipe_lists() {
        let sample = "DP-1|2560x1440\nHDMI-A-1|1920x1080\n";
        let res = parse_pipe_list(sample);
        assert_eq!(res.len(), 2);
        assert_eq!(res[0].id, "DP-1");
        assert_eq!(res[0].description, "2560x1440");
    }

    #[test]
    fn picks_rnnoise_when_available() {
        let devs = vec![
            DeviceInfo {
                id: "default_output".into(),
                description: "Default output".into(),
            },
            DeviceInfo {
                id: "rnnoise_source".into(),
                description: "Enyxma RNNoise Mic".into(),
            },
        ];
        assert!(rnnoise_available(&devs));
        assert_eq!(
            build_audio_spec(true, true, true, &devs).as_deref(),
            Some("default_output|rnnoise_source")
        );
        assert_eq!(
            build_audio_spec(true, true, false, &devs).as_deref(),
            Some("default_output|default_input")
        );
        assert_eq!(build_audio_spec(false, false, true, &devs), None);
    }
}
