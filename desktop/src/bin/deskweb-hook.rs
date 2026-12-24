//! O que o Claude Code, o Codex, o Cursor e o Antigravity chamam para avisar a mesa. Um programa à parte porque o
//! PowerShell não espera nem lê a saída de um programa de janela, como o `deskweb.exe`.

use deskweb_core::agent_hooks::{self, Agent};
use std::path::PathBuf;

fn folder(variable: &str) -> PathBuf {
    std::env::var_os(variable).map(PathBuf::from).unwrap_or_default()
}

fn main() {
    let args: Vec<String> = std::env::args().skip(1).collect();
    if args.first().is_some_and(|a| a == "--uninstall") {
        // Chamado pelo desinstalador. Um arquivo que não dá para mudar fica como está.
        Agent::ALL.into_iter().for_each(|agent| _ = agent_hooks::remove_from(agent, &folder("USERPROFILE")));
        return;
    }
    // `identifier` de tauri.conf.json.
    let connection = folder("APPDATA").join("app.deskweb.desktop").join(agent_hooks::CONNECTION_FILE);
    let connection = std::fs::read_to_string(connection).unwrap_or_default();
    agent_hooks::run(&args, std::io::stdin(), std::io::stdout(), &connection, host_program().as_deref());
}

/// O programa em que o agente roda: o primeiro com janela, subindo por quem abriu quem.
#[cfg(windows)]
fn host_program() -> Option<String> {
    use std::collections::{HashMap, HashSet};
    use windows::Win32::Foundation::{CloseHandle, HWND, LPARAM};
    use windows::Win32::System::Diagnostics::ToolHelp::{
        CreateToolhelp32Snapshot, PROCESSENTRY32W, Process32FirstW, Process32NextW, TH32CS_SNAPPROCESS,
    };
    use windows::Win32::UI::WindowsAndMessaging::{EnumWindows, GetWindowTextLengthW, GetWindowThreadProcessId, IsWindowVisible};
    use windows::core::BOOL;

    unsafe extern "system" fn collect(window: HWND, owners: LPARAM) -> BOOL {
        let mut process = 0;
        unsafe {
            if IsWindowVisible(window).as_bool() && GetWindowTextLengthW(window) > 0 {
                GetWindowThreadProcessId(window, Some(&mut process));
                (*(owners.0 as *mut HashSet<u32>)).insert(process);
            }
        }
        true.into()
    }

    let mut processes = HashMap::new();
    let mut with_window: HashSet<u32> = HashSet::new();
    unsafe {
        let snapshot = CreateToolhelp32Snapshot(TH32CS_SNAPPROCESS, 0).ok()?;
        let mut entry = PROCESSENTRY32W { dwSize: size_of::<PROCESSENTRY32W>() as u32, ..Default::default() };
        let mut more = Process32FirstW(snapshot, &mut entry).is_ok();
        while more {
            let length = entry.szExeFile.iter().position(|c| *c == 0).unwrap_or(entry.szExeFile.len());
            processes.insert(entry.th32ProcessID, (entry.th32ParentProcessID, String::from_utf16_lossy(&entry.szExeFile[..length])));
            more = Process32NextW(snapshot, &mut entry).is_ok();
        }
        let _ = CloseHandle(snapshot);
        EnumWindows(Some(collect), LPARAM(&raw mut with_window as isize)).ok()?;
    }
    let mut current = std::process::id();
    // O número de um programa que fechou pode ser reaproveitado e formar um círculo.
    for _ in 0..32 {
        let (parent, name) = processes.get(&current)?;
        if name.eq_ignore_ascii_case("explorer.exe") {
            return None;
        }
        if with_window.contains(&current) {
            return Some(name.clone());
        }
        current = *parent;
    }
    None
}

#[cfg(not(windows))]
fn host_program() -> Option<String> {
    None
}
