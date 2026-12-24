//! Leitura das métricas. O `sysinfo` cobre CPU, memória, rede e disco; o resto vem de `Platform`.

use crate::docker::{self, Docker};
use crate::platform::{Activity, Appearance, Connection, Platform, Power};
use crate::settings::MetricGroup;
use crate::time::{Seconds, iso};
use serde::{Deserialize, Serialize};
use std::collections::HashMap;
use std::path::Path;
use std::time::Instant;
use sysinfo::{Disks, Networks, System};

#[derive(Clone, Debug, Default, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct Snapshot {
    #[serde(skip_serializing_if = "Option::is_none")]
    pub cpu: Option<Cpu>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub memory: Option<Memory>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub network: Option<Network>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub disk: Option<Disk>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub power: Option<Power>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub gpu: Option<Gpu>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub system: Option<SystemInfo>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub activity: Option<Activity>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub docker: Option<Docker>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub updated_at: Option<String>,
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct Cpu {
    /// % total (0 a 100)
    pub usage: f64,
    pub cores: Vec<f64>,
    pub count: usize,
}

/// Em bytes.
#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct Memory {
    pub total: u64,
    pub used: u64,
    pub free: u64,
    pub swap_total: u64,
    pub swap_used: u64,
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct Network {
    #[serde(flatten)]
    pub connection: Connection,
    /// bytes/s
    pub download: f64,
    pub upload: f64,
    /// Bytes desde que o computador ligou.
    pub total_download: u64,
    pub total_upload: u64,
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct Disk {
    /// Do volume do sistema.
    pub total: u64,
    pub free: u64,
    pub used: u64,
    /// bytes/s, todos os discos
    pub read: f64,
    pub write: f64,
    pub volumes: Vec<Volume>,
}

#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub struct Volume {
    pub name: String,
    pub path: String,
    pub total: u64,
    pub free: u64,
}

#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct SystemInfo {
    pub hostname: String,
    pub os_version: String,
    pub model: String,
    pub chip: String,
    /// Segundos ligado.
    pub uptime: u64,
    pub boot_time: String,
    pub appearance: Appearance,
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct Gpu {
    /// % (0 a 100)
    pub usage: f64,
}

/// Uso da placa de vídeo como no Gerenciador de Tarefas: soma os programas em cada motor (3D, vídeo, cópia…) e fica
/// com o motor mais ocupado. O contador é "pid_4_luid_0x0_0x1_phys_0_eng_3_engtype_3D".
pub fn busiest_engine(counters: impl IntoIterator<Item = (String, f64)>) -> Option<f64> {
    let mut engines: HashMap<String, f64> = HashMap::new();
    for (name, value) in counters {
        let engine = name.find("luid").map(|at| name[at..].to_owned())?;
        *engines.entry(engine).or_default() += value;
    }
    engines.into_values().reduce(f64::max).map(|usage| usage.clamp(0.0, 100.0))
}

/// Guarda a leitura anterior: uso da CPU e bytes por segundo são sempre a diferença entre duas leituras.
pub struct Sampler {
    /// Cada fonte falta quando o sistema não deixa ler: o grupo dela some do painel.
    system: Option<System>,
    networks: Option<Networks>,
    disks: Option<Disks>,
    network_read: Option<Instant>,
    disk_read: Option<Instant>,
    docker: docker::Monitor,
    /// Pasta do sistema, para saber qual é o volume principal.
    system_volume: &'static Path,
}

impl Default for Sampler {
    fn default() -> Self {
        Self {
            system: System::new().ok(),
            networks: Networks::new().ok(),
            disks: Disks::new().ok(),
            network_read: None,
            disk_read: None,
            docker: docker::Monitor::default(),
            system_volume: Path::new(if cfg!(windows) { "C:\\" } else { "/" }),
        }
    }
}

impl Sampler {
    /// Lê só os grupos pedidos. Na primeira leitura, a CPU e as taxas vêm zeradas.
    pub fn sample(&mut self, groups: &[MetricGroup], platform: &dyn Platform, now: Seconds) -> Snapshot {
        let wants = |group| groups.contains(&group);
        Snapshot {
            cpu: wants(MetricGroup::Cpu).then(|| self.cpu()).flatten(),
            memory: wants(MetricGroup::Memory).then(|| self.memory()).flatten(),
            network: wants(MetricGroup::Network).then(|| self.network(platform)).flatten(),
            disk: wants(MetricGroup::Disk).then(|| self.disk()).flatten(),
            power: wants(MetricGroup::Power).then(|| platform.power()).flatten(),
            system: wants(MetricGroup::System).then(|| self.info(platform)),
            gpu: wants(MetricGroup::Gpu).then(|| platform.gpu_usage()).flatten().map(|usage| Gpu { usage: percent(usage as f32) }),
            activity: wants(MetricGroup::Activity).then(|| platform.activity()).flatten(),
            docker: wants(MetricGroup::Docker).then(|| self.docker.latest()).flatten(),
            updated_at: Some(iso(now)),
        }
    }

    fn cpu(&mut self) -> Option<Cpu> {
        let system = self.system.as_mut()?;
        system.refresh_cpu_usage();
        let cores: Vec<f64> = system.cpus().iter().map(|c| percent(c.usage())).collect();
        Some(Cpu { usage: percent(system.global_cpu_usage()), count: cores.len(), cores })
    }

    fn memory(&mut self) -> Option<Memory> {
        let system = self.system.as_mut()?;
        system.refresh_memory();
        let total = system.total_memory();
        let free = system.available_memory().min(total);
        Some(Memory {
            total,
            used: total - free,
            free,
            swap_total: system.total_swap(),
            swap_used: system.used_swap(),
        })
    }

    fn network(&mut self, platform: &dyn Platform) -> Option<Network> {
        let connection = platform.connection()?;
        let networks = self.networks.as_mut()?;
        networks.refresh(true);
        let elapsed = elapsed_since(&mut self.network_read);
        let (mut received, mut sent, mut total_download, mut total_upload) = (0, 0, 0u64, 0u64);
        for (name, data) in &*networks {
            if is_loopback(&name.to_string_lossy()) {
                continue;
            }
            received += data.received();
            sent += data.transmitted();
            total_download = total_download.saturating_add(data.total_received());
            total_upload = total_upload.saturating_add(data.total_transmitted());
        }
        Some(Network {
            connection,
            download: rate(received, elapsed),
            upload: rate(sent, elapsed),
            total_download,
            total_upload,
        })
    }

    fn disk(&mut self) -> Option<Disk> {
        let disks = self.disks.as_mut()?;
        disks.refresh(true);
        let elapsed = elapsed_since(&mut self.disk_read);
        let (mut read, mut written) = (0, 0);
        let mut volumes: Vec<(bool, Volume)> = Vec::new();
        for disk in disks.iter().filter(|d| d.total_space() > 0) {
            let usage = disk.usage();
            read += usage.read_bytes;
            written += usage.written_bytes;
            let path = disk.mount_point();
            volumes.push((
                path == self.system_volume,
                Volume {
                    name: volume_name(&disk.name().to_string_lossy(), path),
                    path: path.to_string_lossy().into_owned(),
                    total: disk.total_space(),
                    free: disk.available_space().min(disk.total_space()),
                },
            ));
        }
        // O do sistema primeiro; os outros na ordem em que o Windows os lista.
        volumes.sort_by_key(|(is_system, _)| !is_system);
        let volumes: Vec<Volume> = volumes.into_iter().map(|(_, v)| v).collect();
        let main = volumes.first()?;
        Some(Disk {
            total: main.total,
            free: main.free,
            used: main.total - main.free,
            read: rate(read, elapsed),
            write: rate(written, elapsed),
            volumes,
        })
    }

    fn info(&mut self, platform: &dyn Platform) -> SystemInfo {
        let chip = self.system.as_mut().and_then(|system| {
            if system.cpus().is_empty() {
                system.refresh_cpu_usage(); // o nome do processador vem na lista de núcleos
            }
            system.cpus().first().map(|c| c.brand().trim().to_owned())
        });
        SystemInfo {
            hostname: System::host_name().unwrap_or_default(),
            os_version: System::long_os_version().unwrap_or_default(),
            model: platform.model().unwrap_or_default(),
            chip: chip.unwrap_or_default(),
            uptime: System::uptime().unwrap_or_default(),
            boot_time: System::boot_time().map(iso).unwrap_or_default(),
            appearance: platform.appearance(),
        }
    }
}

/// Uma casa decimal: mais que isso só aumenta o JSON enviado a cada leitura.
fn percent(value: f32) -> f64 {
    (f64::from(value.clamp(0.0, 100.0)) * 10.0).round() / 10.0
}

/// Segundos desde a leitura anterior; nada na primeira.
fn elapsed_since(last: &mut Option<Instant>) -> Option<f64> {
    let now = Instant::now();
    last.replace(now).map(|before| (now - before).as_secs_f64())
}

fn rate(bytes: u64, elapsed: Option<f64>) -> f64 {
    match elapsed {
        Some(seconds) if seconds > 0.0 => (bytes as f64 / seconds).round(),
        _ => 0.0,
    }
}

fn is_loopback(name: &str) -> bool {
    name == "lo" || name == "lo0" || name.to_lowercase().contains("loopback")
}

/// Volume sem nome aparece pela letra.
fn volume_name(name: &str, path: &Path) -> String {
    let name = name.trim();
    if name.is_empty() { path.to_string_lossy().trim_end_matches('\\').to_owned() } else { name.to_owned() }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::context::tests::FakePlatform;
    use crate::testing::{fixture, normalized};

    #[test]
    fn matches_the_contract() {
        let example = fixture("system-windows");
        let snapshot: Snapshot = serde_json::from_value(example.clone()).unwrap();
        assert_eq!(normalized(serde_json::to_value(snapshot).unwrap()), normalized(example));
    }

    #[test]
    fn reads_this_computer() {
        let mut sampler = Sampler::default();
        let platform = FakePlatform::default();
        sampler.sample(&MetricGroup::ALL, &platform, 0);
        std::thread::sleep(sysinfo::MINIMUM_CPU_UPDATE_INTERVAL);
        let s = sampler.sample(&MetricGroup::ALL, &platform, 1_798_038_000);

        let cpu = s.cpu.unwrap();
        assert!(cpu.count > 0 && cpu.cores.len() == cpu.count);
        assert!(cpu.cores.iter().all(|c| (0.0..=100.0).contains(c)));
        let memory = s.memory.unwrap();
        assert!(memory.total > 0 && memory.used + memory.free == memory.total);
        let disk = s.disk.unwrap();
        assert!(disk.total > 0 && disk.used + disk.free == disk.total);
        assert!(s.network.unwrap().total_download > 0);
        let system = s.system.unwrap();
        assert!(system.uptime > 0 && !system.chip.is_empty() && !system.hostname.is_empty());
        assert_eq!(s.updated_at.unwrap(), "2026-12-23T15:00:00Z");
    }

    #[test]
    fn groups_left_out_are_absent() {
        let s = Sampler::default().sample(&[MetricGroup::Memory], &FakePlatform::default(), 0);
        assert!(s.memory.is_some());
        assert!(s.cpu.is_none() && s.network.is_none() && s.disk.is_none() && s.power.is_none() && s.system.is_none());
    }

    #[test]
    fn what_the_system_does_not_know_is_absent() {
        let platform = FakePlatform { power: None, connection: None, ..FakePlatform::default() };
        let s = Sampler::default().sample(&MetricGroup::ALL, &platform, 0);
        assert!(s.power.is_none() && s.network.is_none());
    }

    #[test]
    fn gpu_is_the_busiest_engine() {
        let counter = |pid, engine, value| (format!("pid_{pid}_luid_0x0_0x1_phys_0_eng_{engine}_engtype_x"), value);
        let usage = busiest_engine([counter(1, 0, 30.0), counter(2, 0, 25.0), counter(1, 3, 40.0)]);
        assert_eq!(usage, Some(55.0));
        assert_eq!(busiest_engine([]), None);
    }

    #[test]
    fn first_reading_has_no_rate() {
        assert_eq!(rate(1000, None), 0.0);
        assert_eq!(rate(1000, Some(0.0)), 0.0);
        assert_eq!(rate(1000, Some(2.0)), 500.0);
    }

    #[test]
    fn unnamed_volume_shows_the_letter() {
        assert_eq!(volume_name("", Path::new("C:\\")), "C:");
        assert_eq!(volume_name("Dados", Path::new("D:\\")), "Dados");
    }
}
