use std::io::Write;
use std::os::unix::net::UnixStream;

use enyxma_record::config::socket_path;
use enyxma_record::protocol::Request;

fn main() {
    let mut args = std::env::args().skip(1);
    let Some(path) = args.next() else {
        return;
    };
    let kind = args.next().unwrap_or_else(|| "regular".to_string());

    let sock = socket_path();
    let Ok(mut stream) = UnixStream::connect(sock) else {
        return;
    };
    let req = Request::OnSaved { path, kind };
    if let Ok(mut line) = serde_json::to_string(&req) {
        line.push('\n');
        let _ = stream.write_all(line.as_bytes());
        let _ = stream.flush();
    }
}
