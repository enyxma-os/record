use std::fs;
use std::path::{Path, PathBuf};
use std::process::Stdio;

use tokio::process::Command;

use crate::config::{runtime_dir, trace_path_for_video};
use crate::cursor::{build_zoom_sendcmd, CursorTrace};
use crate::protocol::ExportPreset;

pub fn build_export_output_path(input: &Path, preset: ExportPreset) -> PathBuf {
    let parent = input.parent().unwrap_or_else(|| Path::new("."));
    let stem = input
        .file_stem()
        .and_then(|s| s.to_str())
        .unwrap_or("recording");
    parent.join(format!("{stem}_{}.mp4", preset.as_suffix()))
}

pub async fn probe_video_info(path: &Path) -> Option<(u32, u32, u32)> {
    let out = Command::new("ffprobe")
        .args([
            "-v",
            "error",
            "-select_streams",
            "v:0",
            "-show_entries",
            "stream=width,height,r_frame_rate",
            "-of",
            "csv=p=0:s=x",
        ])
        .arg(path)
        .output()
        .await
        .ok()?;
    if !out.status.success() {
        return None;
    }
    let raw = String::from_utf8_lossy(&out.stdout);
    let parts: Vec<&str> = raw.trim().split('x').collect();
    if parts.len() < 2 {
        return None;
    }
    let w = parts[0].trim().parse::<u32>().ok()?;
    let h = parts[1].trim().parse::<u32>().ok()?;
    let fps = parts
        .get(2)
        .and_then(|rate| {
            if let Some((num, den)) = rate.trim().split_once('/') {
                let n = num.parse::<f64>().ok()?;
                let d = den.parse::<f64>().ok()?;
                if d > 0.0 {
                    Some((n / d).round() as u32)
                } else {
                    None
                }
            } else {
                rate.trim().parse::<f64>().ok().map(|v| v.round() as u32)
            }
        })
        .unwrap_or(60)
        .clamp(24, 120);
    if w == 0 || h == 0 {
        return None;
    }
    Some((w, h, fps))
}

pub async fn run_export_job(input: &Path, preset: ExportPreset) -> Result<PathBuf, String> {
    if !input.exists() {
        return Err(format!("Source video not found: {}", input.display()));
    }
    let (vid_w, vid_h, fps) = probe_video_info(input)
        .await
        .ok_or_else(|| "Failed to inspect video stream with ffprobe".to_string())?;
    let output = build_export_output_path(input, preset);

    match preset {
        ExportPreset::Social => run_social_export(input, &output, vid_w).await?,
        ExportPreset::Mockup => run_mockup_export(input, &output, vid_w, vid_h, fps).await?,
        ExportPreset::AutoZoom => run_autozoom_export(input, &output, vid_w, vid_h).await?,
    }

    Ok(output)
}

async fn run_social_export(input: &Path, output: &Path, vid_w: u32) -> Result<(), String> {
    let vf = if vid_w > 1920 {
        "scale=1920:-2:flags=lanczos,format=yuv420p"
    } else {
        "scale=trunc(iw/2)*2:trunc(ih/2)*2,format=yuv420p"
    };

    run_ffmpeg(&[
        "-y",
        "-i",
        &input.to_string_lossy(),
        "-vf",
        vf,
        "-map",
        "0:v:0",
        "-map",
        "0:a?",
        "-c:v",
        "libx264",
        "-preset",
        "medium",
        "-crf",
        "20",
        "-pix_fmt",
        "yuv420p",
        "-colorspace",
        "bt709",
        "-color_primaries",
        "bt709",
        "-color_trc",
        "bt709",
        "-c:a",
        "aac",
        "-b:a",
        "192k",
        "-movflags",
        "+faststart",
        &output.to_string_lossy(),
    ])
    .await
}

async fn run_mockup_export(
    input: &Path,
    output: &Path,
    vid_w: u32,
    vid_h: u32,
    fps: u32,
) -> Result<(), String> {
    let (fg_w, fg_h) = if vid_w > 1760 {
        let scaled_h = (((vid_h as f64) * 1760.0 / (vid_w as f64)).round() as u32) & !1;
        (1760_u32, scaled_h.max(16))
    } else {
        ((vid_w & !1).max(16), (vid_h & !1).max(16))
    };

    let pad_x = ((((fg_w as f64) * 0.055).round() as u32) & !1).clamp(40, 120);
    let pad_y = ((((fg_h as f64) * 0.065).round() as u32) & !1).clamp(40, 120);
    let cw = (fg_w + pad_x * 2) & !1;
    let ch = (fg_h + pad_y * 2) & !1;
    let shadow_y = (pad_y + 10).min(ch.saturating_sub(fg_h));

    let filter = format!(
        "color=c=#0b0f19:s={cw}x{ch}:r={fps}[bg];\
         [0:v]scale={fg_w}:{fg_h}:flags=lanczos,drawbox=x=0:y=0:w=iw:h=ih:color=#334155@0.85:t=2,split=2[fg][sh];\
         [sh]format=rgba,drawbox=x=0:y=0:w=iw:h=ih:color=black@0.65:t=fill,pad={cw}:{ch}:{pad_x}:{shadow_y}:color=black@0.0,boxblur=14:2[shadow];\
         [bg][shadow]overlay=0:0:shortest=1[bgsh];\
         [bgsh][fg]overlay={pad_x}:{pad_y}:shortest=1,format=yuv420p[out]"
    );

    run_ffmpeg(&[
        "-y",
        "-i",
        &input.to_string_lossy(),
        "-filter_complex",
        &filter,
        "-map",
        "[out]",
        "-map",
        "0:a?",
        "-c:v",
        "libx264",
        "-preset",
        "medium",
        "-crf",
        "20",
        "-pix_fmt",
        "yuv420p",
        "-colorspace",
        "bt709",
        "-color_primaries",
        "bt709",
        "-color_trc",
        "bt709",
        "-c:a",
        "aac",
        "-b:a",
        "192k",
        "-movflags",
        "+faststart",
        &output.to_string_lossy(),
    ])
    .await
}

async fn run_autozoom_export(
    input: &Path,
    output: &Path,
    vid_w: u32,
    vid_h: u32,
) -> Result<(), String> {
    let trace_path = trace_path_for_video(input);
    let raw = fs::read_to_string(&trace_path)
        .map_err(|_| "Cursor trace not available for this recording".to_string())?;
    let trace: CursorTrace =
        serde_json::from_str(&raw).map_err(|e| format!("Invalid cursor trace file: {e}"))?;
    if trace.samples.len() < 2 {
        return Err("Cursor trace has too few samples for auto-zoom".to_string());
    }

    let sendcmd_body = build_zoom_sendcmd(&trace, vid_w, vid_h, 1.85);
    let rdir = runtime_dir();
    let _ = fs::create_dir_all(&rdir);
    let cmd_file = rdir.join("autozoom.sendcmd");
    fs::write(&cmd_file, sendcmd_body).map_err(|e| format!("Failed to write zoom script: {e}"))?;

    let vf = format!(
        "sendcmd=f={},crop@z=w={vid_w}:h={vid_h}:x=0:y=0,scale={vid_w}:{vid_h}:flags=lanczos,format=yuv420p",
        cmd_file.to_string_lossy()
    );

    let res = run_ffmpeg(&[
        "-y",
        "-i",
        &input.to_string_lossy(),
        "-vf",
        &vf,
        "-map",
        "0:v:0",
        "-map",
        "0:a?",
        "-c:v",
        "libx264",
        "-preset",
        "medium",
        "-crf",
        "20",
        "-pix_fmt",
        "yuv420p",
        "-colorspace",
        "bt709",
        "-color_primaries",
        "bt709",
        "-color_trc",
        "bt709",
        "-c:a",
        "aac",
        "-b:a",
        "192k",
        "-movflags",
        "+faststart",
        &output.to_string_lossy(),
    ])
    .await;

    let _ = fs::remove_file(&cmd_file);
    res
}

async fn run_ffmpeg(args: &[&str]) -> Result<(), String> {
    let out = Command::new("ffmpeg")
        .arg("-hide_banner")
        .arg("-loglevel")
        .arg("error")
        .args(args)
        .stdin(Stdio::null())
        .stdout(Stdio::null())
        .stderr(Stdio::piped())
        .output()
        .await
        .map_err(|e| format!("Failed to launch ffmpeg: {e}"))?;

    if out.status.success() {
        Ok(())
    } else {
        let err = String::from_utf8_lossy(&out.stderr).trim().to_string();
        if err.is_empty() {
            Err(format!("ffmpeg exited with {}", out.status))
        } else {
            Err(err)
        }
    }
}

#[cfg(test)]
mod tests {
    use std::path::Path;

    use super::build_export_output_path;
    use crate::protocol::ExportPreset;

    #[test]
    fn builds_distinct_export_paths() {
        let src = Path::new("/tmp/enyxma_rec_20261129_013000.mp4");
        assert_eq!(
            build_export_output_path(src, ExportPreset::Social),
            Path::new("/tmp/enyxma_rec_20261129_013000_social.mp4")
        );
        assert_eq!(
            build_export_output_path(src, ExportPreset::Mockup),
            Path::new("/tmp/enyxma_rec_20261129_013000_mockup.mp4")
        );
        assert_eq!(
            build_export_output_path(src, ExportPreset::AutoZoom),
            Path::new("/tmp/enyxma_rec_20261129_013000_zoom.mp4")
        );
    }
}
