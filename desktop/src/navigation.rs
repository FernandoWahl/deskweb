//! Abre uma URL da pessoa e percebe quando ela não carrega (sem rede, endereço errado, arquivo apagado).

use std::sync::Arc;
use std::sync::atomic::AtomicBool;
use tauri::{Url, WebviewWindow};

/// Navega a janela até `url`; `failed` passa a valer se a página não abrir.
#[cfg(windows)]
pub fn open(window: &WebviewWindow, url: &Url, failed: Arc<AtomicBool>) -> tauri::Result<()> {
    use std::sync::atomic::Ordering;
    use webview2_com::Microsoft::Web::WebView2::Win32::{
        COREWEBVIEW2_WEB_ERROR_STATUS, COREWEBVIEW2_WEB_ERROR_STATUS_OPERATION_CANCELED, ICoreWebView2,
        ICoreWebView2Controller2, ICoreWebView2NavigationCompletedEventArgs2,
    };
    use webview2_com::{ContentLoadingEventHandler, NavigationCompletedEventHandler};
    use windows::core::{BOOL, HSTRING, Interface};

    let address = HSTRING::from(url.as_str());
    window.with_webview(move |webview| {
        let start_failed = Arc::clone(&failed);
        let handler = NavigationCompletedEventHandler::create(Box::new(move |_, event| {
            let Some(event) = event else { return Ok(()) };
            let (mut ok, mut status, mut http) = (BOOL::default(), COREWEBVIEW2_WEB_ERROR_STATUS::default(), 0);
            unsafe {
                event.IsSuccess(&mut ok)?;
                event.WebErrorStatus(&mut status)?;
                event.cast::<ICoreWebView2NavigationCompletedEventArgs2>()?.HttpStatusCode(&mut http)?;
            }
            // Com código HTTP (404, 500), o site respondeu e mostra a página dele. Cancelada: outra navegação a trocou.
            if !ok.as_bool() && http == 0 && status != COREWEBVIEW2_WEB_ERROR_STATUS_OPERATION_CANCELED {
                failed.store(true, Ordering::Release);
            }
            Ok(())
        }));
        let start = || -> windows::core::Result<()> {
            unsafe {
                let controller: ICoreWebView2Controller2 = webview.controller().cast()?;
                let core: ICoreWebView2 = controller.CoreWebView2()?;
                // O fundo do aviso até a página chegar, e nada da página de erro do Edge: tentar de novo não pisca.
                core.Settings()?.SetIsBuiltInErrorPageEnabled(false)?;
                controller.SetDefaultBackgroundColor(color(0x1b, 0x1b, 0x1f))?;
                let loading = ContentLoadingEventHandler::create(Box::new(move |_, event| {
                    let mut is_error = BOOL::default();
                    if let Some(event) = event {
                        event.IsErrorPage(&mut is_error)?;
                    }
                    // Uma página que não escolhe o fundo conta com o branco.
                    if is_error.as_bool() { Ok(()) } else { controller.SetDefaultBackgroundColor(color(255, 255, 255)) }
                }));
                core.add_ContentLoading(&loading, &mut 0)?;
                core.add_NavigationCompleted(&handler, &mut 0)?;
                core.Navigate(&address)
            }
        };
        if start().is_err() {
            start_failed.store(true, Ordering::Release);
        }
    })
}

#[cfg(windows)]
fn color(red: u8, green: u8, blue: u8) -> webview2_com::Microsoft::Web::WebView2::Win32::COREWEBVIEW2_COLOR {
    webview2_com::Microsoft::Web::WebView2::Win32::COREWEBVIEW2_COLOR { A: 255, R: red, G: green, B: blue }
}

#[cfg(not(windows))]
pub fn open(window: &WebviewWindow, url: &Url, _failed: Arc<AtomicBool>) -> tauri::Result<()> {
    window.navigate(url.clone())
}
