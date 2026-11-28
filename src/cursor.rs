use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::Arc;
use std::time::{Duration, Instant};

use serde::{Deserialize, Serialize};
use tokio::process::Command;
use tokio::task::JoinHandle;

use crate::protocol::CaptureTarget;

#[derive(Debug, Clone, Copy)]
pub struct CaptureBounds {
    pub x: i64,
    pub y: i64,
    pub w: u32,
    pub h: u32,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct CursorSample {
    pub t_ms: u64,
    pub nx: f64,
    pub ny: f64,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct CursorTrace {
    pub width: u32,
    pub height: u32,
    pub samples: Vec<CursorSample>,
}

pub fn parse_cursorpos(raw: &str) -> Option<(i64, i64)> {
    let (xs, ys) = raw.trim().split_once(',')?;
    let x = xs.trim().parse::<i64>().ok()?;
    let y = ys.trim().parse::<i64>().ok()?;
    Some((x, y))
}

pub fn parse_region_bounds(geom: &str) -> Option<CaptureBounds> {
    let (size_part, pos_part) = geom.trim().split_once('+')?;
    let (w_str, h_str) = size_part.split_once('x')?;
    let (x_str, y_str) = pos_part.split_once('+')?;
    let w = w_str.parse::<u32>().ok()?;
    let h = h_str.parse::<u32>().ok()?;
    let x = x_str.parse::<i64>().ok()?;
    let y = y_str.parse::<i64>().ok()?;
    if w == 0 || h == 0 {
        return None;
    }
    Some(CaptureBounds { x, y, w, h })
}

pub async fn resolve_capture_bounds(target: &CaptureTarget, w_arg: &str) -> Option<CaptureBounds> {
    match target {
        CaptureTarget::Region { geometry } => parse_region_bounds(geometry),
        CaptureTarget::Screen { .. } => {
            let out = Command::new("hyprctl")
                .args(["monitors", "-j"])
                .output()
                .await
                .ok()?;
            if !out.status.success() {
                return None;
            }
            let monitors = serde_json::from_slice::<Vec<serde_json::Value>>(&out.stdout).ok()?;
            for m in monitors {
                let name = m.get("name").and_then(|v| v.as_str()).unwrap_or("");
                if name == w_arg || w_arg == "screen" {
                    let x = m.get("x").and_then(|v| v.as_i64()).unwrap_or(0);
                    let y = m.get("y").and_then(|v| v.as_i64()).unwrap_or(0);
                    let w = m.get("width").and_then(|v| v.as_u64()).unwrap_or(0) as u32;
                    let h = m.get("height").and_then(|v| v.as_u64()).unwrap_or(0) as u32;
                    if w > 0 && h > 0 {
                        return Some(CaptureBounds { x, y, w, h });
                    }
                }
            }
            None
        }
        CaptureTarget::Portal => None,
    }
}

pub fn spawn_cursor_sampler(
    bounds: CaptureBounds,
    stop_flag: Arc<AtomicBool>,
) -> JoinHandle<CursorTrace> {
    tokio::spawn(async move {
        let mut samples = Vec::with_capacity(1024);
        let started = Instant::now();
        let mut interval = tokio::time::interval(Duration::from_millis(50));

        while !stop_flag.load(Ordering::Relaxed) {
            interval.tick().await;
            if stop_flag.load(Ordering::Relaxed) {
                break;
            }
            if let Ok(out) = Command::new("hyprctl").arg("cursorpos").output().await {
                if out.status.success() {
                    let raw = String::from_utf8_lossy(&out.stdout);
                    if let Some((px, py)) = parse_cursorpos(&raw) {
                        let nx = ((px - bounds.x) as f64 / bounds.w as f64).clamp(0.0, 1.0);
                        let ny = ((py - bounds.y) as f64 / bounds.h as f64).clamp(0.0, 1.0);
                        samples.push(CursorSample {
                            t_ms: started.elapsed().as_millis() as u64,
                            nx,
                            ny,
                        });
                    }
                }
            }
        }

        CursorTrace {
            width: bounds.w,
            height: bounds.h,
            samples,
        }
    })
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct CropFrame {
    pub t_ms: u64,
    pub w: u32,
    pub h: u32,
    pub x: u32,
    pub y: u32,
}

pub fn smooth_cursor_track(
    trace: &CursorTrace,
    vid_w: u32,
    vid_h: u32,
    max_zoom: f64,
) -> Vec<CropFrame> {
    if trace.samples.is_empty() || vid_w < 32 || vid_h < 32 {
        return Vec::new();
    }

    let dt = 0.05_f64;
    let stiffness = 28.0_f64;
    let damping = 10.5_f64;

    let mut fx = trace.samples[0].nx;
    let mut fy = trace.samples[0].ny;
    let mut vx = 0.0_f64;
    let mut vy = 0.0_f64;

    let mut zoom = 1.0_f64;
    let mut vz = 0.0_f64;

    let mut prev_nx = fx;
    let mut prev_ny = fy;
    let mut frames = Vec::with_capacity(trace.samples.len());

    for s in &trace.samples {
        let speed = ((s.nx - prev_nx).hypot(s.ny - prev_ny)) / dt;
        prev_nx = s.nx;
        prev_ny = s.ny;

        let active_region = s.nx > 0.02 && s.nx < 0.98 && s.ny > 0.02 && s.ny < 0.98;
        let target_zoom = if active_region && speed < 1.8 {
            max_zoom.clamp(1.0, 2.2)
        } else {
            1.0
        };

        let ax = stiffness * (s.nx - fx) - damping * vx;
        let ay = stiffness * (s.ny - fy) - damping * vy;
        vx += ax * dt;
        vy += ay * dt;
        fx = (fx + vx * dt).clamp(0.0, 1.0);
        fy = (fy + vy * dt).clamp(0.0, 1.0);

        let az = stiffness * (target_zoom - zoom) - damping * vz;
        vz += az * dt;
        zoom = (zoom + vz * dt).clamp(1.0, max_zoom);

        let raw_cw = ((vid_w as f64) / zoom).round() as u32;
        let raw_ch = ((vid_h as f64) / zoom).round() as u32;
        let cw = (raw_cw & !1).clamp(32, vid_w & !1);
        let ch = (raw_ch & !1).clamp(32, vid_h & !1);

        let center_x = (fx * vid_w as f64).round() as i64;
        let center_y = (fy * vid_h as f64).round() as i64;
        let max_x = (vid_w.saturating_sub(cw)) as i64;
        let max_y = (vid_h.saturating_sub(ch)) as i64;
        let cx = (center_x - (cw as i64 / 2)).clamp(0, max_x) as u32;
        let cy = (center_y - (ch as i64 / 2)).clamp(0, max_y) as u32;

        frames.push(CropFrame {
            t_ms: s.t_ms,
            w: cw,
            h: ch,
            x: cx,
            y: cy,
        });
    }

    frames
}

pub fn build_zoom_sendcmd(trace: &CursorTrace, vid_w: u32, vid_h: u32, max_zoom: f64) -> String {
    let frames = smooth_cursor_track(trace, vid_w, vid_h, max_zoom);
    let mut out = String::new();
    for f in frames {
        let sec = f.t_ms as f64 / 1000.0;
        out.push_str(&format!(
            "{sec:.3} crop@z w {}, crop@z h {}, crop@z x {}, crop@z y {};\n",
            f.w, f.h, f.x, f.y
        ));
    }
    out
}

#[cfg(test)]
mod tests {
    use super::{
        build_zoom_sendcmd, parse_cursorpos, parse_region_bounds, smooth_cursor_track,
        CursorSample, CursorTrace,
    };

    #[test]
    fn parses_hyprctl_cursorpos() {
        assert_eq!(parse_cursorpos("1240, 680\n"), Some((1240, 680)));
        assert_eq!(parse_cursorpos("-10, 50"), Some((-10, 50)));
        assert_eq!(parse_cursorpos("bad"), None);
    }

    #[test]
    fn parses_region_bounds() {
        let b = parse_region_bounds("1280x720+100+50").expect("valid bounds");
        assert_eq!((b.x, b.y, b.w, b.h), (100, 50, 1280, 720));
    }

    #[test]
    fn smooth_track_stays_even_and_in_bounds() {
        let trace = CursorTrace {
            width: 1920,
            height: 1080,
            samples: (0..30)
                .map(|i| CursorSample {
                    t_ms: i * 50,
                    nx: 0.5,
                    ny: 0.5,
                })
                .collect(),
        };
        let frames = smooth_cursor_track(&trace, 1920, 1080, 1.85);
        assert_eq!(frames.len(), 30);
        for f in &frames {
            assert_eq!(f.w % 2, 0);
            assert_eq!(f.h % 2, 0);
            assert!(f.x + f.w <= 1920);
            assert!(f.y + f.h <= 1080);
        }
        let cmd = build_zoom_sendcmd(&trace, 1920, 1080, 1.85);
        assert!(cmd.contains("crop@z w"));
        assert!(cmd.contains("0.000 crop@z"));
    }
}
