//! HTTP/1.1 mínimo para a conexão local: um pedido por conexão, só em 127.0.0.1 (LocalHTTP.swift e LocalServer.swift).

use percent_encoding::percent_decode_str;
use serde_json::{Value, json};
use std::collections::HashMap;
use std::io::{self, Read, Write};
use std::net::{Ipv4Addr, TcpListener, TcpStream};
use std::sync::Arc;
use std::sync::atomic::{AtomicBool, AtomicUsize, Ordering};
use std::thread::JoinHandle;
use std::time::{Duration, Instant};

const MAX_HEAD: usize = 16 * 1024;
const MAX_BODY: usize = 1024 * 1024;
/// Pedido parado no meio não segura a conexão.
const PATIENCE: Duration = Duration::from_secs(10);
const MAX_CONNECTIONS: usize = 32;

#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct Request {
    pub method: String,
    pub path: String,
    query: HashMap<String, String>,
    /// Nomes em minúsculas.
    headers: HashMap<String, String>,
    pub body: Vec<u8>,
}

impl Request {
    pub fn header(&self, name: &str) -> Option<&str> {
        self.headers.get(name).map(String::as_str)
    }

    pub fn query(&self, name: &str) -> Option<&str> {
        self.query.get(name).map(String::as_str)
    }

    /// Nada: ainda faltam bytes.
    fn parse(data: &[u8]) -> Result<Option<Self>, Response> {
        let Some(end) = data.windows(4).position(|w| w == b"\r\n\r\n") else {
            return if data.len() > MAX_HEAD { Err(Response::error(431, "header too large")) } else { Ok(None) };
        };
        let bad = |reason: &str| Response::error(400, reason);
        let head = std::str::from_utf8(&data[..end]).map_err(|_| bad("header is not UTF-8"))?;
        let mut lines = head.split("\r\n");
        let first: Vec<&str> = lines.next().unwrap_or_default().split(' ').filter(|p| !p.is_empty()).collect();
        let [method, target, version] = first[..] else { return Err(bad("bad request line")) };
        if !version.starts_with("HTTP/1.") {
            return Err(bad("bad request line"));
        }
        let mut headers = HashMap::new();
        for line in lines.filter(|l| !l.is_empty()) {
            let (name, value) = line.split_once(':').ok_or_else(|| bad("bad header"))?;
            headers.insert(name.trim().to_lowercase(), value.trim().to_owned());
        }
        if headers.contains_key("transfer-encoding") {
            return Err(Response::error(501, "chunked bodies are not supported"));
        }
        let length = headers.get("content-length").map_or(Ok(0), |l| l.parse::<usize>()).map_err(|_| bad("bad content-length"))?;
        if length > MAX_BODY {
            return Err(Response::error(413, "body too large"));
        }
        let Some(body) = data[end + 4..].get(..length) else { return Ok(None) };
        let (path, query) = target.split_once('?').unwrap_or((target, ""));
        Ok(Some(Self {
            method: method.to_uppercase(),
            path: percent_decode_str(path).decode_utf8_lossy().into_owned(),
            query: url::form_urlencoded::parse(query.as_bytes()).into_owned().collect(),
            headers,
            body: body.to_vec(),
        }))
    }

    #[cfg(test)]
    pub fn test(line: &str, headers: &[(&str, &str)], body: &str) -> Self {
        let headers: String = headers.iter().map(|(name, value)| format!("{name}: {value}\r\n")).collect();
        let text = format!("{line} HTTP/1.1\r\nContent-Length: {}\r\n{headers}\r\n{body}", body.len());
        Self::parse(text.as_bytes()).unwrap().unwrap()
    }
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Response {
    pub status: u16,
    /// Cabeçalho a mais.
    extra: Option<(&'static str, &'static str)>,
    pub body: Option<String>,
}

impl Response {
    pub fn json(value: &Value) -> Self {
        Self { status: 200, extra: None, body: Some(value.to_string()) }
    }

    pub fn error(status: u16, message: &str) -> Self {
        Self { status, extra: None, body: Some(json!({ "error": message }).to_string()) }
    }

    pub fn empty(status: u16) -> Self {
        Self { status, extra: None, body: None }
    }

    pub fn with(self, name: &'static str, value: &'static str) -> Self {
        Self { extra: Some((name, value)), ..self }
    }

    fn serialized(&self) -> String {
        let reason = match self.status {
            200 => "OK",
            202 => "Accepted",
            400 => "Bad Request",
            401 => "Unauthorized",
            403 => "Forbidden",
            404 => "Not Found",
            405 => "Method Not Allowed",
            413 => "Payload Too Large",
            431 => "Request Header Fields Too Large",
            501 => "Not Implemented",
            _ => "Status",
        };
        let body = self.body.as_deref().unwrap_or_default();
        let kind = if self.body.is_some() { "Content-Type: application/json; charset=utf-8\r\n" } else { "" };
        let extra = self.extra.map(|(name, value)| format!("{name}: {value}\r\n")).unwrap_or_default();
        format!("HTTP/1.1 {} {reason}\r\nConnection: close\r\nContent-Length: {}\r\n{kind}{extra}\r\n{body}", self.status, body.len())
    }
}

/// Atende até ser descartado.
pub struct Server {
    port: u16,
    stop: Arc<AtomicBool>,
    thread: Option<JoinHandle<()>>,
}

impl Server {
    pub fn start(port: u16, answer: impl Fn(&Request) -> Response + Send + Sync + 'static) -> io::Result<Self> {
        let listener = TcpListener::bind((Ipv4Addr::LOCALHOST, port))?;
        let port = listener.local_addr()?.port();
        let stop = Arc::new(AtomicBool::new(false));
        let stopped = Arc::clone(&stop);
        let thread = std::thread::spawn(move || accept(&listener, &stopped, &Arc::new(answer)));
        Ok(Self { port, stop, thread: Some(thread) })
    }

    pub fn port(&self) -> u16 {
        self.port
    }
}

impl Drop for Server {
    fn drop(&mut self) {
        self.stop.store(true, Ordering::Release);
        // Acorda quem espera em `accept`. Sem conseguir, a thread sai no próximo pedido.
        if TcpStream::connect((Ipv4Addr::LOCALHOST, self.port)).is_ok()
            && let Some(thread) = self.thread.take()
        {
            let _ = thread.join();
        }
    }
}

fn accept<A: Fn(&Request) -> Response + Send + Sync + 'static>(listener: &TcpListener, stop: &AtomicBool, answer: &Arc<A>) {
    let open = Arc::new(AtomicUsize::new(0));
    loop {
        let connection = listener.accept();
        if stop.load(Ordering::Acquire) {
            return;
        }
        match connection {
            Ok((stream, _)) if open.fetch_add(1, Ordering::AcqRel) < MAX_CONNECTIONS => {
                let (open, answer) = (Arc::clone(&open), Arc::clone(answer));
                std::thread::spawn(move || {
                    // Quem pediu desistiu: não há a quem responder.
                    let _ = serve(stream, &*answer);
                    open.fetch_sub(1, Ordering::AcqRel);
                });
            }
            Ok(_) => _ = open.fetch_sub(1, Ordering::AcqRel),
            Err(_) => std::thread::sleep(Duration::from_millis(100)),
        }
    }
}

fn serve(mut stream: TcpStream, answer: &dyn Fn(&Request) -> Response) -> io::Result<()> {
    let deadline = Instant::now() + PATIENCE;
    stream.set_write_timeout(Some(PATIENCE))?;
    let (mut data, mut chunk) = (Vec::new(), [0; 16 * 1024]);
    let response = loop {
        match Request::parse(&data) {
            Ok(Some(request)) => break answer(&request),
            Err(response) => break response,
            Ok(None) => {}
        }
        let left = deadline.saturating_duration_since(Instant::now());
        if left.is_zero() {
            return Err(io::ErrorKind::TimedOut.into());
        }
        stream.set_read_timeout(Some(left))?;
        match stream.read(&mut chunk)? {
            0 => return Ok(()),
            read => data.extend_from_slice(&chunk[..read]),
        }
    };
    stream.write_all(response.serialized().as_bytes())?;
    stream.shutdown(std::net::Shutdown::Write)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn reads_a_request() {
        let request = Request::test("post /v1/ntfy/a%20b?t=ol%C3%A1+mundo&x", &[("Authorization", "Bearer t")], "abcd");
        assert_eq!((request.method.as_str(), request.path.as_str()), ("POST", "/v1/ntfy/a b"));
        assert_eq!((request.query("t"), request.header("authorization")), (Some("olá mundo"), Some("Bearer t")));
        assert_eq!(request.body, b"abcd");
    }

    #[test]
    fn waits_for_the_rest_and_refuses_what_is_wrong() {
        assert_eq!(Request::parse(b"GET / HTTP/1.1\r\nHost: x"), Ok(None));
        assert_eq!(Request::parse(b"POST / HTTP/1.1\r\nContent-Length: 10\r\n\r\nabc"), Ok(None));
        let status = |text: &str| Request::parse(text.as_bytes()).unwrap_err().status;
        assert_eq!(status("oi\r\n\r\n"), 400);
        assert_eq!(status("POST / HTTP/1.1\r\nContent-Length: -1\r\n\r\n"), 400);
        assert_eq!(status("POST / HTTP/1.1\r\nContent-Length: 99999999\r\n\r\n"), 413);
        assert_eq!(status("POST / HTTP/1.1\r\nTransfer-Encoding: chunked\r\n\r\n"), 501);
        assert_eq!(status(&"a".repeat(MAX_HEAD + 1)), 431);
    }

    #[test]
    fn answers_on_the_port_and_frees_it() {
        let server = Server::start(0, |request| Response::json(&json!({ "path": request.path }))).unwrap();
        let port = server.port();
        assert!(Server::start(port, |_| Response::empty(200)).is_err(), "porta em uso");
        let ask = || {
            let mut stream = TcpStream::connect((Ipv4Addr::LOCALHOST, port))?;
            stream.write_all(b"GET /oi HTTP/1.1\r\n\r\n")?;
            io::read_to_string(stream)
        };
        let answer = ask().unwrap();
        assert!(answer.starts_with("HTTP/1.1 200 OK\r\n") && answer.ends_with("\r\n\r\n{\"path\":\"/oi\"}"), "{answer}");
        drop(server);
        assert!(ask().is_err(), "parou de ouvir");
    }
}
