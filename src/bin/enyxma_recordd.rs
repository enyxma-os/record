use std::os::unix::fs::PermissionsExt;
use std::os::unix::io::AsRawFd;
use std::time::Duration;

use tokio::io::{AsyncBufReadExt, AsyncReadExt, AsyncWriteExt, BufReader};
use tokio::net::{UnixListener, UnixStream};
use tokio::signal::unix::{signal, SignalKind};

use enyxma_record::config::{runtime_dir, socket_path};
use enyxma_record::engine::RecordEngine;
use enyxma_record::protocol::{Request, Response};

#[tokio::main(flavor = "current_thread")]
async fn main() {
    let rdir = runtime_dir();
    if let Err(e) = std::fs::create_dir_all(&rdir) {
        eprintln!("enyxma-recordd: failed to create runtime dir: {e}");
        std::process::exit(1);
    }
    let _ = std::fs::set_permissions(&rdir, std::fs::Permissions::from_mode(0o700));

    let lock_path = rdir.join("enyxma-recordd.lock");
    let _lock_file = match std::fs::OpenOptions::new()
        .create(true)
        .truncate(false)
        .write(true)
        .open(&lock_path)
    {
        Ok(f) => f,
        Err(e) => {
            eprintln!("enyxma-recordd: failed to open lock file: {e}");
            std::process::exit(1);
        }
    };
    if unsafe { libc::flock(_lock_file.as_raw_fd(), libc::LOCK_EX | libc::LOCK_NB) } != 0 {
        return;
    }

    let sock = socket_path();
    if sock.exists() {
        if UnixStream::connect(&sock).await.is_ok() {
            return;
        }
        let _ = std::fs::remove_file(&sock);
    }

    let listener = match UnixListener::bind(&sock) {
        Ok(l) => l,
        Err(e) => {
            eprintln!("enyxma-recordd: failed to bind socket: {e}");
            std::process::exit(1);
        }
    };
    let _ = std::fs::set_permissions(&sock, std::fs::Permissions::from_mode(0o600));

    let engine = RecordEngine::new();

    let ticker_engine = engine.clone();
    tokio::spawn(async move {
        let mut rx = ticker_engine.subscribe();
        loop {
            if ticker_engine.tick_if_recording().await {
                tokio::time::sleep(Duration::from_millis(500)).await;
            } else {
                // Boşta iken sıfır CPU uyanması: yeni bir kayıt durumu gelene kadar uyu
                if rx.recv().await.is_err() {
                    tokio::time::sleep(Duration::from_millis(500)).await;
                }
            }
        }
    });

    let mut sigterm = signal(SignalKind::terminate()).expect("SIGTERM handler");
    let mut sigint = signal(SignalKind::interrupt()).expect("SIGINT handler");

    loop {
        tokio::select! {
            accepted = listener.accept() => {
                if let Ok((stream, _)) = accepted {
                    let eng = engine.clone();
                    tokio::spawn(async move {
                        handle_client(stream, eng).await;
                    });
                }
            }
            _ = sigterm.recv() => break,
            _ = sigint.recv() => break,
        }
    }

    engine.shutdown_children().await;
    let _ = std::fs::remove_file(&sock);
}

const MAX_IPC_LINE_BYTES: u64 = 64 * 1024;

async fn handle_client(stream: UnixStream, engine: RecordEngine) {
    let (read_half, mut write_half) = stream.into_split();
    let mut reader = BufReader::new(read_half);
    let mut line = String::new();

    while let Ok(n) = (&mut reader).take(MAX_IPC_LINE_BYTES + 1).read_line(&mut line).await {
        if n == 0 {
            break;
        }
        if (n as u64) > MAX_IPC_LINE_BYTES && !line.ends_with('\n') {
            let err = Response::Error {
                message: "IPC request exceeds maximum line size".into(),
            };
            let _ = send_line(&mut write_half, &err).await;
            break;
        }
        let trimmed = line.trim();
        if trimmed.is_empty() {
            line.clear();
            continue;
        }

        let req = match serde_json::from_str::<Request>(trimmed) {
            Ok(r) => r,
            Err(e) => {
                let err = Response::Error {
                    message: format!("Invalid request: {e}"),
                };
                if send_line(&mut write_half, &err).await.is_err() {
                    break;
                }
                line.clear();
                continue;
            }
        };
        line.clear();

        if matches!(req, Request::Subscribe) {
            let mut rx = engine.subscribe();
            let init = Response::Ok {
                state: Box::new(engine.snapshot().await),
                devices: None,
                history: None,
                message: None,
            };
            if send_line(&mut write_half, &init).await.is_err() {
                break;
            }
            while let Ok(snap) = rx.recv().await {
                let msg = Response::Ok {
                    state: Box::new(snap),
                    devices: None,
                    history: None,
                    message: None,
                };
                if send_line(&mut write_half, &msg).await.is_err() {
                    break;
                }
            }
            break;
        }

        let resp = match req {
            Request::Status => Response::Ok {
                state: Box::new(engine.snapshot().await),
                devices: None,
                history: None,
                message: None,
            },
            Request::Start { opts } => engine.start(opts).await,
            Request::Stop => engine.stop().await,
            Request::Toggle { opts } => engine.toggle(opts).await,
            Request::Pause => engine.pause().await,
            Request::Discard => engine.discard().await,
            Request::ReplayStart { opts } => engine.replay_start(opts).await,
            Request::ReplayStop => engine.replay_stop().await,
            Request::ReplaySave => engine.replay_save().await,
            Request::Devices => engine.devices().await,
            Request::History { limit } => engine.history(limit).await,
            Request::DeleteHistory { path } => engine.delete_history(&path).await,
            Request::ClearError => engine.clear_error().await,
            Request::OnSaved { path, kind } => engine.on_saved(path, kind).await,
            Request::Subscribe => unreachable!(),
        };

        if send_line(&mut write_half, &resp).await.is_err() {
            break;
        }
    }
}

async fn send_line(
    writer: &mut tokio::net::unix::OwnedWriteHalf,
    resp: &Response,
) -> std::io::Result<()> {
    let mut json = serde_json::to_string(resp).unwrap_or_else(|_| {
        "{\"status\":\"error\",\"message\":\"Serialization failure\"}".to_string()
    });
    json.push('\n');
    writer.write_all(json.as_bytes()).await?;
    writer.flush().await
}
