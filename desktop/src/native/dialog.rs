//! Janelas do Windows para escolher um arquivo. Cada uma roda na própria thread, que é o que o COM pede.

use std::path::PathBuf;
use windows::Win32::Foundation::{ERROR_CANCELLED, HWND};
use windows::Win32::System::Com::{
    CLSCTX_INPROC_SERVER, COINIT_APARTMENTTHREADED, CoCreateInstance, CoInitializeEx, CoTaskMemFree, CoUninitialize,
};
use windows::Win32::UI::Shell::Common::COMDLG_FILTERSPEC;
use windows::Win32::UI::Shell::{
    FOS_FORCEFILESYSTEM, FOS_NODEREFERENCELINKS, FOS_PICKFOLDERS, FileOpenDialog, FileSaveDialog, IFileDialog, IShellItem,
    SHCreateItemFromParsingName, SIGDN_FILESYSPATH,
};
use windows::core::{HRESULT, HSTRING, PCWSTR};

/// Tipo de arquivo que a janela mostra: descrição e extensão, sem o ponto.
#[derive(Clone, Copy)]
pub struct FileKind<'a> {
    pub name: &'a str,
    pub extension: &'a str,
}

/// Onde salvar; `None` se a pessoa cancelar. O Windows já pergunta antes de substituir.
pub fn save_file(owner: isize, kind: FileKind, suggested: &str) -> Result<Option<PathBuf>, String> {
    on_own_thread(|| unsafe {
        let dialog: IFileDialog = CoCreateInstance(&FileSaveDialog, None, CLSCTX_INPROC_SERVER)?;
        dialog.SetFileName(&HSTRING::from(suggested))?;
        ask(&dialog, owner, kind)
    })
}

/// Arquivo que já existe; `None` se a pessoa cancelar.
pub fn open_file(owner: isize, kind: FileKind) -> Result<Option<PathBuf>, String> {
    on_own_thread(|| unsafe { ask(&CoCreateInstance(&FileOpenDialog, None, CLSCTX_INPROC_SERVER)?, owner, kind) })
}

/// Um app: abre no menu Iniciar de todos, onde ficam os atalhos dos programas.
pub fn open_program(owner: isize, name: &str) -> Result<Option<PathBuf>, String> {
    let programs = std::env::var("ProgramData").map(|folder| format!("{folder}\\Microsoft\\Windows\\Start Menu\\Programs"));
    on_own_thread(|| unsafe {
        let dialog: IFileDialog = CoCreateInstance(&FileOpenDialog, None, CLSCTX_INPROC_SERVER)?;
        if let Ok(folder) = &programs {
            dialog.SetFolder(&SHCreateItemFromParsingName::<_, _, IShellItem>(&HSTRING::from(folder), None)?)?;
        }
        // O atalho serve como está: segui-lo perderia os argumentos dele.
        dialog.SetOptions(dialog.GetOptions()? | FOS_NODEREFERENCELINKS)?;
        ask(&dialog, owner, FileKind { name, extension: "lnk;*.exe;*.appref-ms" })
    })
}

pub fn open_folder(owner: isize) -> Result<Option<PathBuf>, String> {
    on_own_thread(|| unsafe {
        let dialog: IFileDialog = CoCreateInstance(&FileOpenDialog, None, CLSCTX_INPROC_SERVER)?;
        dialog.SetOptions(dialog.GetOptions()? | FOS_PICKFOLDERS | FOS_FORCEFILESYSTEM)?;
        show(&dialog, owner)
    })
}

fn on_own_thread(ask: impl FnOnce() -> windows::core::Result<Option<PathBuf>> + Send) -> Result<Option<PathBuf>, String> {
    let run = || unsafe {
        CoInitializeEx(None, COINIT_APARTMENTTHREADED).ok()?;
        let answer = ask();
        CoUninitialize();
        answer
    };
    let answer = std::thread::scope(|scope| scope.spawn(run).join());
    answer.map_err(|_| "a janela de arquivos falhou".to_owned())?.map_err(|e| e.message())
}

unsafe fn ask(dialog: &IFileDialog, owner: isize, kind: FileKind) -> windows::core::Result<Option<PathBuf>> {
    let (name, pattern) = (HSTRING::from(kind.name), HSTRING::from(format!("*.{}", kind.extension)));
    let filter = COMDLG_FILTERSPEC { pszName: PCWSTR(name.as_ptr()), pszSpec: PCWSTR(pattern.as_ptr()) };
    unsafe {
        dialog.SetFileTypes(&[filter])?;
        dialog.SetDefaultExtension(&HSTRING::from(kind.extension))?;
        dialog.SetOptions(dialog.GetOptions()? | FOS_FORCEFILESYSTEM)?;
        show(dialog, owner)
    }
}

unsafe fn show(dialog: &IFileDialog, owner: isize) -> windows::core::Result<Option<PathBuf>> {
    unsafe {
        match dialog.Show(Some(HWND(owner as _))) {
            Err(error) if error.code() == HRESULT::from_win32(ERROR_CANCELLED.0) => return Ok(None),
            shown => shown?,
        }
        let path = dialog.GetResult()?.GetDisplayName(SIGDN_FILESYSPATH)?;
        let text = path.to_string();
        CoTaskMemFree(Some(path.0.cast()));
        Ok(Some(PathBuf::from(text?)))
    }
}
