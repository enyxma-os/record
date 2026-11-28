use tokio::process::Command;

use crate::protocol::{normalize_region_geometry, DeviceInfo, DevicesReport, WindowInfo};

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

pub async fn list_hyprland_windows() -> Vec<WindowInfo> {
    let active_ws = match Command::new("hyprctl")
        .args(["activeworkspace", "-j"])
        .output()
        .await
    {
        Ok(out) if out.status.success() => serde_json::from_slice::<serde_json::Value>(&out.stdout)
            .ok()
            .and_then(|v| v.get("id").and_then(|id| id.as_i64())),
        _ => None,
    };

    let Ok(out) = Command::new("hyprctl")
        .args(["clients", "-j"])
        .output()
        .await
    else {
        return Vec::new();
    };
    if !out.status.success() {
        return Vec::new();
    }
    let Ok(clients) = serde_json::from_slice::<Vec<serde_json::Value>>(&out.stdout) else {
        return Vec::new();
    };

    let mut windows = Vec::new();
    for c in clients {
        if c.get("mapped").and_then(|v| v.as_bool()) != Some(true)
            || c.get("hidden").and_then(|v| v.as_bool()) == Some(true)
        {
            continue;
        }
        if let Some(ws_target) = active_ws {
            let win_ws = c
                .get("workspace")
                .and_then(|w| w.get("id"))
                .and_then(|id| id.as_i64());
            if win_ws != Some(ws_target) {
                continue;
            }
        }
        let Some(at) = c.get("at").and_then(|v| v.as_array()) else {
            continue;
        };
        let Some(size) = c.get("size").and_then(|v| v.as_array()) else {
            continue;
        };
        if at.len() < 2 || size.len() < 2 {
            continue;
        }
        let raw_x = at[0].as_i64().unwrap_or(0);
        let raw_y = at[1].as_i64().unwrap_or(0);
        let raw_w = size[0].as_i64().unwrap_or(0);
        let raw_h = size[1].as_i64().unwrap_or(0);
        if raw_w <= 0 || raw_h <= 0 {
            continue;
        }
        let x = raw_x.max(0) as u32;
        let y = raw_y.max(0) as u32;
        let adj_w = (raw_w + raw_x.min(0)).max(0) as u32;
        let adj_h = (raw_h + raw_y.min(0)).max(0) as u32;
        let raw_geom = format!("{adj_w}x{adj_h}+{x}+{y}");
        let Some(geometry) = normalize_region_geometry(&raw_geom) else {
            continue;
        };

        let class = c
            .get("class")
            .and_then(|v| v.as_str())
            .unwrap_or("")
            .trim()
            .to_string();
        let raw_title = c
            .get("title")
            .and_then(|v| v.as_str())
            .unwrap_or("")
            .trim()
            .to_string();
        let title = if raw_title.is_empty() {
            class.clone()
        } else {
            raw_title
        };
        let address = c
            .get("address")
            .and_then(|v| v.as_str())
            .unwrap_or("")
            .to_string();
        let focused = c.get("focusHistoryID").and_then(|v| v.as_i64()) == Some(0);

        windows.push(WindowInfo {
            address,
            title,
            class,
            geometry,
            focused,
        });
    }

    windows.sort_by_key(|w| !w.focused);
    windows
}

pub async fn probe_devices() -> DevicesReport {
    let (monitors, audio_devices, windows, focused_monitor) = tokio::join!(
        list_monitors(),
        list_audio_devices(),
        list_hyprland_windows(),
        focused_hyprland_monitor()
    );
    let rnnoise = rnnoise_available(&audio_devices);
    DevicesReport {
        monitors,
        audio_devices,
        windows,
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
