//! Docker Engine local, pela API dele e só para leitura (Docker.swift e DockerCollector.swift).

use serde::{Deserialize, Serialize};
use serde_json::Value;
use std::collections::HashMap;
use std::io::{self, Read, Write};
use std::path::{Path, PathBuf};
use std::sync::{Arc, Mutex};
use std::time::{Duration, Instant};

/// Lista e uso dos containers.
const REFRESH: Duration = Duration::from_secs(5);
/// `/system/df` percorre imagens e volumes: é pesado.
const DISK_REFRESH: Duration = Duration::from_secs(300);
/// Containers com uso medido por leitura (cada um é uma chamada).
const STATS_LIMIT: usize = 40;
const MAX_RESPONSE: u64 = 32 * 1024 * 1024;
const PIPE_NOT_CONNECTED: i32 = 233;

#[derive(Clone, Debug, Default, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct Docker {
    /// Falso com o Docker parado ou não instalado: os números ficam zerados.
    pub available: bool,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub version: Option<String>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub engine: Option<String>,
    pub total: u64,
    pub running: u64,
    pub paused: u64,
    pub stopped: u64,
    pub unhealthy: usize,
    pub images: u64,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub volumes: Option<u64>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub cpus: Option<u64>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub memory_total: Option<u64>,
    /// % somado (100 = um núcleo, como no `docker stats`).
    pub cpu: f64,
    pub memory: u64,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub storage: Option<Storage>,
    pub containers: Vec<Container>,
}

/// Bytes, como no `docker system df`.
#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct Storage {
    pub images: u64,
    pub containers: u64,
    pub volumes: u64,
    pub build_cache: u64,
    pub total: u64,
    pub reclaimable: u64,
}

#[derive(Clone, Debug, Default, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct Container {
    pub id: String,
    pub name: String,
    pub image: String,
    pub state: String,
    pub status: String,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub health: Option<String>,
    /// Projeto do Docker Compose.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub project: Option<String>,
    pub created: u64,
    /// "8080:80/tcp"
    pub ports: Vec<String>,
    /// Só nos que estão rodando.
    #[serde(flatten)]
    pub usage: Usage,
}

#[derive(Clone, Debug, Default, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct Usage {
    #[serde(skip_serializing_if = "Option::is_none")]
    pub cpu: Option<f64>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub memory: Option<u64>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub memory_limit: Option<u64>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub network_rx: Option<u64>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub network_tx: Option<u64>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub block_read: Option<u64>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub block_write: Option<u64>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub pids: Option<u64>,
}

/// Contadores acumulados de CPU, em nanossegundos.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
struct CpuSample {
    total: u64,
    system: u64,
    online: u64,
}

impl CpuSample {
    fn usage_since(self, old: Self) -> Option<f64> {
        let system = self.system.checked_sub(old.system).filter(|s| *s > 0)?;
        let total = self.total.checked_sub(old.total)?;
        Some(total as f64 / system as f64 * self.online.max(1) as f64 * 100.0)
    }
}

type Fetch<'a> = &'a dyn Fn(&str) -> io::Result<Value>;

/// Última leitura e quem a faz, numa thread própria: um Docker lento não atrasa as outras métricas.
#[derive(Default)]
pub struct Monitor(Arc<Mutex<Shared>>);

#[derive(Default)]
struct Shared {
    latest: Option<Docker>,
    started: Option<Instant>,
    /// Falta enquanto uma leitura está em curso.
    reader: Option<Reader>,
    reading: bool,
}

impl Monitor {
    /// A última leitura, sem esperar; pede outra quando ela ficou velha.
    pub fn latest(&self) -> Option<Docker> {
        let mut shared = self.0.lock().unwrap();
        if !shared.reading && shared.started.is_none_or(|s| s.elapsed() >= REFRESH) {
            shared.reading = true;
            shared.started = Some(Instant::now());
            let mut reader = shared.reader.take().unwrap_or_default();
            let monitor = Arc::clone(&self.0);
            std::thread::spawn(move || {
                let docker = reader.read_local();
                let mut shared = monitor.lock().unwrap();
                shared.latest = Some(docker);
                shared.reader = Some(reader);
                shared.reading = false;
            });
        }
        shared.latest.clone()
    }
}

#[derive(Default)]
struct Reader {
    endpoint: Option<PathBuf>,
    cpu: HashMap<String, CpuSample>,
    disk: Option<(Storage, u64)>,
    disk_read: Option<Instant>,
}

impl Reader {
    fn read_local(&mut self) -> Docker {
        let endpoint = self.endpoint.take().or_else(|| {
            let host = std::env::var("DOCKER_HOST").ok();
            candidates(host.as_deref()).into_iter().find(|path| exchange(path, "/_ping").is_ok())
        });
        let Some(endpoint) = endpoint else { return Docker::default() };
        match self.read(&|path| Ok(serde_json::from_slice(&exchange(&endpoint, path)?)?)) {
            Ok(docker) => {
                self.endpoint = Some(endpoint);
                docker
            }
            Err(_) => {
                // Docker parado ou trocado por outro: procura de novo na próxima.
                *self = Self::default();
                Docker::default()
            }
        }
    }

    fn read(&mut self, fetch: Fetch) -> io::Result<Docker> {
        let info = fetch("/info")?;
        let mut containers = parse_containers(&fetch("/containers/json?all=1")?)?;
        self.measure(&mut containers, fetch);
        if self.disk_read.is_none_or(|read| read.elapsed() >= DISK_REFRESH) {
            self.disk_read = Some(Instant::now());
            // Sem resposta, fica a leitura anterior.
            if let Ok(usage) = fetch("/system/df") {
                self.disk = Some(disk_usage(&usage));
            }
        }
        let count = |name: &str| info[name].as_u64().unwrap_or(0);
        Ok(Docker {
            available: true,
            version: string(&info["ServerVersion"]),
            engine: string(&info["OperatingSystem"]),
            total: count("Containers"),
            running: count("ContainersRunning"),
            paused: count("ContainersPaused"),
            stopped: count("ContainersStopped"),
            unhealthy: containers.iter().filter(|c| c.health.as_deref() == Some("unhealthy")).count(),
            images: count("Images"),
            volumes: self.disk.as_ref().map(|(_, volumes)| *volumes),
            cpus: info["NCPU"].as_u64(),
            memory_total: info["MemTotal"].as_u64(),
            cpu: containers.iter().filter_map(|c| c.usage.cpu).sum(),
            memory: containers.iter().filter_map(|c| c.usage.memory).sum(),
            storage: self.disk.as_ref().map(|(storage, _)| storage.clone()),
            containers,
        })
    }

    /// CPU pela diferença para a leitura anterior do mesmo container: o `one-shot` não traz a anterior.
    fn measure(&mut self, containers: &mut [Container], fetch: Fetch) {
        let mut samples = HashMap::new();
        for container in containers.iter_mut().filter(|c| c.state == "running").take(STATS_LIMIT) {
            // Um container que acabou de parar não responde: fica sem os números.
            let Ok(stats) = fetch(&format!("/containers/{}/stats?stream=false&one-shot=true", container.id)) else { continue };
            container.usage = parse_usage(&stats);
            if let Some(current) = cpu_sample(&stats["cpu_stats"]) {
                let before = self.cpu.get(&container.id).copied().or_else(|| cpu_sample(&stats["precpu_stats"]));
                container.usage.cpu = before.and_then(|before| current.usage_since(before));
                samples.insert(container.id.clone(), current);
            }
        }
        self.cpu = samples;
    }
}

/// Onde o Docker escuta, na ordem de preferência.
fn candidates(host: Option<&str>) -> Vec<PathBuf> {
    let mut paths = Vec::new();
    if cfg!(windows) {
        // npipe:////./pipe/docker_engine
        paths.extend(host.and_then(|h| h.strip_prefix("npipe://")).map(|p| p.replace('/', "\\").into()));
        let names = ["docker_engine", "dockerDesktopLinuxEngine", "podman-machine-default"];
        paths.extend(names.map(|name| PathBuf::from(format!(r"\\.\pipe\{name}"))));
    } else {
        paths.extend(host.and_then(|h| h.strip_prefix("unix://")).map(PathBuf::from));
        paths.extend(std::env::var_os("HOME").map(|home| Path::new(&home).join(".docker/run/docker.sock")));
        paths.push("/var/run/docker.sock".into());
    }
    paths
}

/// Um pedido por conexão: o Docker fecha ao terminar.
fn exchange(endpoint: &Path, path: &str) -> io::Result<Vec<u8>> {
    let mut stream = connect(endpoint)?;
    let request = format!(
        "GET {path} HTTP/1.1\r\nHost: docker\r\nUser-Agent: DeskWeb\r\nAccept: application/json\r\nConnection: close\r\n\r\n"
    );
    stream.write_all(request.as_bytes())?;
    let mut response = Vec::new();
    match stream.take(MAX_RESPONSE).read_to_end(&mut response) {
        // No Windows, o outro lado pode terminar desligando o pipe em vez de fechá-lo. Resposta cortada não passa em `body`.
        Err(error) if cfg!(windows) && error.raw_os_error() == Some(PIPE_NOT_CONNECTED) => {}
        result => _ = result?,
    }
    body(&response).ok_or_else(|| io::ErrorKind::InvalidData.into())
}

/// O Windows não tem prazo para ler um pipe: se o Docker travar, só esta leitura fica parada.
#[cfg(windows)]
fn connect(endpoint: &Path) -> io::Result<std::fs::File> {
    const PIPE_BUSY: i32 = 231;
    let mut attempts = 0;
    loop {
        match std::fs::OpenOptions::new().read(true).write(true).open(endpoint) {
            Err(error) if error.raw_os_error() == Some(PIPE_BUSY) && attempts < 20 => {
                attempts += 1;
                std::thread::sleep(Duration::from_millis(50));
            }
            result => return result,
        }
    }
}

#[cfg(unix)]
fn connect(endpoint: &Path) -> io::Result<std::os::unix::net::UnixStream> {
    let stream = std::os::unix::net::UnixStream::connect(endpoint)?;
    stream.set_read_timeout(Some(Duration::from_secs(30)))?;
    Ok(stream)
}

/// Corpo de uma resposta 2xx inteira; nada em qualquer outra.
fn body(response: &[u8]) -> Option<Vec<u8>> {
    let split = response.windows(4).position(|w| w == b"\r\n\r\n")?;
    let head = std::str::from_utf8(&response[..split]).ok()?.to_lowercase();
    let status: u16 = head.split(' ').nth(1)?.parse().ok()?;
    let raw = &response[split + 4..];
    if !(200..300).contains(&status) {
        return None;
    }
    let chunked = head.lines().any(|l| l.starts_with("transfer-encoding:") && l.contains("chunked"));
    if chunked { dechunk(raw) } else { Some(raw.to_vec()) }
}

fn dechunk(mut data: &[u8]) -> Option<Vec<u8>> {
    let mut output = Vec::new();
    loop {
        let end = data.windows(2).position(|w| w == b"\r\n")?;
        let size = std::str::from_utf8(&data[..end]).ok()?.split(';').next()?.trim();
        let size = usize::from_str_radix(size, 16).ok()?;
        if size == 0 {
            return Some(output);
        }
        data = &data[end + 2..];
        output.extend_from_slice(data.get(..size)?);
        data = data.get(size + 2..)?;
    }
}

fn string(value: &Value) -> Option<String> {
    value.as_str().filter(|s| !s.is_empty()).map(str::to_owned)
}

fn list(value: &Value) -> &[Value] {
    value.as_array().map_or(&[], Vec::as_slice)
}

/// Rodando primeiro, depois por nome.
fn parse_containers(value: &Value) -> io::Result<Vec<Container>> {
    let items = value.as_array().ok_or(io::ErrorKind::InvalidData)?;
    let mut containers: Vec<Container> = items.iter().map(parse_container).collect();
    containers.sort_by_cached_key(|c| (c.state != "running", c.name.to_lowercase()));
    Ok(containers)
}

fn parse_container(item: &Value) -> Container {
    let text = |name: &str| item[name].as_str().unwrap_or_default().to_owned();
    let id: String = text("Id").chars().take(12).collect();
    let status = text("Status");
    let mut ports: Vec<String> = list(&item["Ports"])
        .iter()
        .filter_map(|p| Some(format!("{}:{}/{}", p["PublicPort"].as_u64()?, p["PrivatePort"].as_u64()?, p["Type"].as_str().unwrap_or("tcp"))))
        .collect();
    ports.sort_by_cached_key(|p| (p.split(':').next().and_then(|n| n.parse::<u32>().ok()), p.clone()));
    ports.dedup(); // IPv4 e IPv6
    Container {
        name: item["Names"][0].as_str().map_or_else(|| id.clone(), |n| n.trim_start_matches('/').into()),
        image: text("Image"),
        state: text("State"),
        health: health(item["Health"]["Status"].as_str(), &status),
        project: string(&item["Labels"]["com.docker.compose.project"]),
        created: item["Created"].as_u64().unwrap_or(0),
        ports,
        usage: Usage::default(),
        id,
        status,
    }
}

/// O campo `Health` só existe nas APIs novas; nas antigas o estado vem no texto do status.
fn health(field: Option<&str>, status: &str) -> Option<String> {
    if let Some(health) = field.filter(|h| !h.is_empty() && *h != "none") {
        return Some(health.into());
    }
    [("(unhealthy)", "unhealthy"), ("(healthy)", "healthy"), ("(health: starting)", "starting")]
        .into_iter()
        .find(|(text, _)| status.contains(text))
        .map(|(_, health)| health.into())
}

fn parse_usage(stats: &Value) -> Usage {
    let memory = &stats["memory_stats"];
    // Sem o cache de arquivos inativo, como o `docker stats`.
    let cache = &memory["stats"];
    let cache = cache["inactive_file"].as_u64().or(cache["total_inactive_file"].as_u64()).unwrap_or(0);
    let network = |name: &str| {
        stats["networks"].as_object().map(|all| all.values().filter_map(|n| n[name].as_u64()).sum::<u64>())
    };
    let block = |operation: &str| {
        let entries = stats["blkio_stats"]["io_service_bytes_recursive"].as_array()?;
        let same = entries.iter().filter(|e| e["op"].as_str().is_some_and(|op| op.eq_ignore_ascii_case(operation)));
        Some(same.filter_map(|e| e["value"].as_u64()).sum())
    };
    Usage {
        cpu: None,
        memory: memory["usage"].as_u64().map(|usage| usage.checked_sub(cache).filter(|m| *m > 0).unwrap_or(usage)),
        memory_limit: memory["limit"].as_u64(),
        network_rx: network("rx_bytes"),
        network_tx: network("tx_bytes"),
        block_read: block("read"),
        block_write: block("write"),
        pids: stats["pids_stats"]["current"].as_u64(),
    }
}

fn cpu_sample(stats: &Value) -> Option<CpuSample> {
    let cores = stats["cpu_usage"]["percpu_usage"].as_array().map_or(1, |c| c.len() as u64);
    Some(CpuSample {
        total: stats["cpu_usage"]["total_usage"].as_u64()?,
        system: stats["system_cpu_usage"].as_u64().filter(|s| *s > 0)?,
        online: stats["online_cpus"].as_u64().unwrap_or(cores),
    })
}

/// Espaço e número de volumes. Usa os resumos das APIs novas; nas antigas, soma as listas.
fn disk_usage(usage: &Value) -> (Storage, u64) {
    /// Tamanho, quanto dá para liberar e quantos são.
    fn part(usage: &Value, summary: &str, items: &str, size: fn(&Value) -> u64, unused: fn(&Value) -> bool) -> (u64, u64, u64) {
        let summary = &usage[summary];
        if let Some(size) = summary["TotalSize"].as_u64() {
            return (size, summary["Reclaimable"].as_u64().unwrap_or(0), summary["TotalCount"].as_u64().unwrap_or(0));
        }
        let items = list(&usage[items]);
        let free = items.iter().filter(|i| unused(i)).map(size).sum();
        (items.iter().map(size).sum(), free, items.len() as u64)
    }
    let mut images = part(usage, "ImageUsage", "Images", |i| i["Size"].as_u64().unwrap_or(0), |i| i["Containers"].as_i64().unwrap_or(0) == 0);
    if usage["ImageUsage"]["TotalSize"].is_null() && let Some(layers) = usage["LayersSize"].as_u64() {
        images.0 = layers; // camadas repetidas contam uma vez
    }
    let containers = part(usage, "ContainerUsage", "Containers", |c| c["SizeRw"].as_u64().unwrap_or(0), |c| c["State"] != "running");
    let volumes = part(
        usage,
        "VolumeUsage",
        "Volumes",
        |v| v["UsageData"]["Size"].as_u64().unwrap_or(0),
        |v| v["UsageData"]["RefCount"].as_i64().unwrap_or(0) == 0,
    );
    let cache = part(usage, "BuildCacheUsage", "BuildCache", |c| c["Size"].as_u64().unwrap_or(0), |c| c["InUse"] != true);
    let storage = Storage {
        images: images.0,
        containers: containers.0,
        volumes: volumes.0,
        build_cache: cache.0,
        total: images.0 + containers.0 + volumes.0 + cache.0,
        reclaimable: images.1 + containers.1 + volumes.1 + cache.1,
    };
    (storage, volumes.2)
}

#[cfg(test)]
mod tests {
    use super::*;
    use serde_json::json;

    #[test]
    fn reads_plain_and_chunked_answers() {
        assert_eq!(body(b"HTTP/1.1 200 OK\r\nServer: x\r\n\r\nOK").unwrap(), b"OK");
        let chunked = b"HTTP/1.1 200 OK\r\nTransfer-Encoding: Chunked\r\n\r\n4\r\nabcd\r\n2;x=1\r\nef\r\n0\r\n\r\n";
        assert_eq!(body(chunked).unwrap(), b"abcdef");
        assert!(body(b"HTTP/1.1 500 Erro\r\n\r\n{}").is_none());
        assert!(body(b"HTTP/1.1 200 OK\r\nTransfer-Encoding: chunked\r\n\r\n9\r\nabc").is_none(), "cortada no meio");
        assert!(body(b"lixo").is_none());
    }

    fn answer(path: &str, total: u64, system: u64) -> io::Result<Value> {
        Ok(match path {
            "/info" => json!({ "Containers": 2, "ContainersRunning": 1, "ContainersStopped": 1, "Images": 5, "NCPU": 4,
                "MemTotal": 8000, "ServerVersion": "29.1.3", "OperatingSystem": "Docker Desktop" }),
            "/containers/json?all=1" => json!([
                { "Id": "ffffffffffffffff", "Names": ["/antigo"], "Image": "a", "State": "exited", "Status": "Exited (0)" },
                { "Id": "0123456789abcdef", "Names": ["/web"], "Image": "nginx", "State": "running", "Created": 7,
                  "Status": "Up 2 hours (unhealthy)", "Labels": { "com.docker.compose.project": "loja" },
                  "Ports": [{ "PublicPort": 8080, "PrivatePort": 80, "Type": "tcp" }, { "PublicPort": 8080, "PrivatePort": 80, "Type": "tcp" },
                            { "PublicPort": 443, "PrivatePort": 443, "Type": "tcp" }, { "PrivatePort": 9000 }] },
            ]),
            "/containers/0123456789ab/stats?stream=false&one-shot=true" => json!({
                "cpu_stats": { "cpu_usage": { "total_usage": total }, "system_cpu_usage": system, "online_cpus": 4 },
                "memory_stats": { "usage": 1000, "limit": 8000, "stats": { "inactive_file": 200 } },
                "networks": { "eth0": { "rx_bytes": 1, "tx_bytes": 2 }, "eth1": { "rx_bytes": 3, "tx_bytes": 4 } },
                "blkio_stats": { "io_service_bytes_recursive": [{ "op": "Read", "value": 5 }, { "op": "write", "value": 6 }] },
                "pids_stats": { "current": 9 } }),
            "/system/df" => json!({ "LayersSize": 100, "Images": [{ "Size": 80, "Containers": 1 }, { "Size": 60, "Containers": 0 }],
                "Volumes": [{ "UsageData": { "Size": 10, "RefCount": 0 } }, { "UsageData": { "Size": -1, "RefCount": 1 } }],
                "BuildCache": [{ "Size": 7, "InUse": true }] }),
            _ => return Err(io::ErrorKind::NotFound.into()),
        })
    }

    #[test]
    fn joins_the_readings() {
        let mut reader = Reader::default();
        assert_eq!(reader.read(&|p| answer(p, 100, 1000)).unwrap().containers[0].usage.cpu, None);
        let docker = reader.read(&|p| answer(p, 150, 2000)).unwrap();
        assert!(docker.available);
        assert_eq!((docker.total, docker.running, docker.stopped, docker.unhealthy), (2, 1, 1, 1));
        assert_eq!((docker.cpu, docker.memory, docker.volumes), (20.0, 800, Some(2)));
        let expected = Storage { images: 100, containers: 0, volumes: 10, build_cache: 7, total: 117, reclaimable: 70 };
        assert_eq!(docker.storage, Some(expected));
        let web = &docker.containers[0];
        assert_eq!((web.id.as_str(), web.name.as_str(), web.project.as_deref()), ("0123456789ab", "web", Some("loja")));
        assert_eq!(web.ports, ["443:443/tcp", "8080:80/tcp"]);
        assert_eq!((web.usage.network_rx, web.usage.block_write, web.usage.pids), (Some(4), Some(6), Some(9)));
    }

    #[test]
    fn a_stopped_docker_is_an_error_for_the_reader() {
        assert!(Reader::default().read(&|_| Err(io::ErrorKind::ConnectionRefused.into())).is_err());
    }
}
