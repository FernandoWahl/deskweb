fn main() {
    println!("cargo:rerun-if-changed=windows.manifest");
    println!("cargo:rerun-if-changed=ui");
    // Sem o supportedOS do manifesto, o Windows recusa janela filha com WS_EX_LAYERED, usada atrás dos ícones.
    let manifest = include_str!("windows.manifest");
    assert!(manifest.is_ascii(), "o compilador de recursos da Microsoft troca os acentos, e o Windows não abre o app");
    let windows = tauri_build::WindowsAttributes::new().app_manifest(manifest);
    // Declarar os comandos faz o Tauri recusá-los fora da janela liberada em tauri.conf.json: a dos ajustes.
    let commands = tauri_build::AppManifest::new().commands(&[
        "read_settings",
        "save_settings",
        "check_url",
        "reload_screen",
        "read_status",
        "preview_format",
        "set_paused",
        "pin_interaction",
        "start_with_system",
        "find_city",
        "open_place",
        "read_updates",
        "check_updates",
        "set_automatic_updates",
        "open_release",
        "read_news",
        "close_window",
        "read_lock_screen",
        "refresh_lock_screen",
        "read_agents",
        "save_agents",
        "new_agent_token",
        "set_agent_hooks",
        "forget_agents",
        "remove_cards",
        "read_profiles",
        "activate_profile",
        "create_profile",
        "update_profile",
        "delete_profile",
        "save_schedule",
        "read_backup",
        "create_backup",
        "show_backup",
        "choose_backup",
        "unlock_backup",
        "restore_backup",
        "undo_restore",
        "delete_undo",
        "close_backup",
    ]);
    let attributes = tauri_build::Attributes::new().app_manifest(commands);
    tauri_build::try_build(attributes.windows_attributes(windows))
        .expect("falha ao preparar o app (rode scripts/build-desktop.sh, que gera desktop/ui)");
}
