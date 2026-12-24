//! Modo interação: o que a página pode fazer quando a pessoa clica nela. Links e janelas novas vão para o navegador, e o
//! botão direito abre o menu do DeskWeb no lugar do menu do WebView2.

use tauri::{Url, WebviewWindow};

/// Só endereços que o navegador ou o e-mail abrem: nada de programas ou arquivos.
fn is_external(url: &Url) -> bool {
    match url.scheme() {
        "http" | "https" => url.has_host(),
        "mailto" => true,
        _ => false,
    }
}

/// Páginas de dentro do app (`desktop/ui`).
pub fn is_app_page(url: &Url) -> bool {
    url.scheme() == "tauri" || url.host_str() == Some("tauri.localhost") || url.as_str() == "about:blank"
}

#[cfg(windows)]
pub fn open_externally(url: &Url) {
    use windows::Win32::UI::Shell::ShellExecuteW;
    use windows::Win32::UI::WindowsAndMessaging::SW_SHOWNORMAL;
    use windows::core::{HSTRING, w};

    if is_external(url) {
        unsafe { ShellExecuteW(None, w!("open"), &HSTRING::from(url.as_str()), None, None, SW_SHOWNORMAL) };
    }
}

#[cfg(not(windows))]
pub fn open_externally(url: &Url) {
    if is_external(url) {
        // Só para conferir a página durante o desenvolvimento.
        let _ = std::process::Command::new("open").arg(url.as_str()).spawn();
    }
}

/// `menu` abre o menu do botão direito. Em campos de texto fica o do WebView2, que tem copiar e colar.
#[cfg(windows)]
pub fn install(window: &WebviewWindow, menu: impl Fn() + Send + 'static) -> tauri::Result<()> {
    use webview2_com::Microsoft::Web::WebView2::Win32::ICoreWebView2_11;
    use webview2_com::{ContextMenuRequestedEventHandler, NewWindowRequestedEventHandler, take_pwstr};
    use windows::core::{BOOL, Interface, PWSTR};

    window.with_webview(move |webview| {
        let new_window = NewWindowRequestedEventHandler::create(Box::new(|_, event| {
            let Some(event) = event else { return Ok(()) };
            let (mut clicked, mut address) = (BOOL::default(), PWSTR::null());
            unsafe {
                event.SetHandled(true)?;
                event.IsUserInitiated(&mut clicked)?;
                event.Uri(&mut address)?;
            }
            // Sem clique, seria a página abrindo janelas sozinha.
            if let (true, Ok(url)) = (clicked.as_bool(), Url::parse(&take_pwstr(address))) {
                open_externally(&url);
            }
            Ok(())
        }));
        let context_menu = ContextMenuRequestedEventHandler::create(Box::new(move |_, event| {
            let Some(event) = event else { return Ok(()) };
            let mut editable = BOOL::default();
            unsafe {
                event.ContextMenuTarget()?.IsEditable(&mut editable)?;
                if !editable.as_bool() {
                    event.SetHandled(true)?;
                    menu();
                }
            }
            Ok(())
        }));
        // Num WebView2 antigo, sem estes eventos, ficam o menu dele e nenhuma janela nova.
        let _ = unsafe {
            webview.controller().CoreWebView2().and_then(|core| {
                core.add_NewWindowRequested(&new_window, &mut 0)?;
                core.cast::<ICoreWebView2_11>()?.add_ContextMenuRequested(&context_menu, &mut 0)
            })
        };
    })
}

#[cfg(not(windows))]
pub fn install(_: &WebviewWindow, _: impl Fn() + Send + 'static) -> tauri::Result<()> {
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn only_web_and_mail_leave_the_app() {
        let url = |text: &str| Url::parse(text).unwrap();
        for text in ["https://site.com/a?b=1", "http://localhost:5173", "mailto:a@b.c"] {
            assert!(is_external(&url(text)), "{text}");
        }
        for text in ["file:///C:/Windows/System32/calc.exe", "ms-settings:display", "javascript:alert(1)"] {
            assert!(!is_external(&url(text)), "{text}");
        }
        assert!(is_app_page(&url("http://tauri.localhost/index.html")));
        assert!(!is_app_page(&url("https://site.com")));
    }
}
