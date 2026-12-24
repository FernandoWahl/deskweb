//! O Explorador: abrir, ícones de arquivo, Lixeira e imagem na área de transferência.

use base64::Engine;
use base64::prelude::BASE64_STANDARD;
use std::ffi::OsStr;
use std::path::Path;
use windows::Win32::Foundation::{E_FAIL, HANDLE, HWND, LPARAM, SIZE, WPARAM};
use windows::Win32::Graphics::Gdi::{
    BI_RGB, BITMAPINFO, BITMAPINFOHEADER, DIB_RGB_COLORS, DeleteObject, GetDC, GetDIBits, HBITMAP, ReleaseDC,
};
use windows::Win32::System::Com::CoIncrementMTAUsage;
use windows::Win32::System::DataExchange::{CloseClipboard, EmptyClipboard, OpenClipboard, SetClipboardData};
use windows::Win32::System::Diagnostics::Debug::MessageBeep;
use windows::Win32::System::Memory::{GMEM_MOVEABLE, GlobalAlloc, GlobalLock, GlobalUnlock};
use windows::Win32::System::Ole::CF_DIB;
use windows::Win32::UI::Shell::{
    FO_DELETE, FOF_ALLOWUNDO, FOF_NO_UI, IShellItemImageFactory, SHCreateItemFromParsingName, SHFILEOPSTRUCTW, SHFileOperationW, SIIGBF_ICONONLY,
    ShellExecuteW,
};
use windows::Win32::UI::WindowsAndMessaging::{MB_OK, SW_SHOWNORMAL, SendMessageW, WM_COMMAND};
use windows::core::{HSTRING, PCWSTR, w};

/// Abre um arquivo, uma pasta, um programa ou um endereço com o app padrão dele.
pub fn open(target: &OsStr) -> Result<(), String> {
    // Programas esperam começar na própria pasta.
    let folder = Path::new(target).parent().filter(|f| f.is_dir()).map(|f| HSTRING::from(f.as_os_str()));
    let folder = folder.as_ref().map_or(PCWSTR::null(), |f| PCWSTR(f.as_ptr()));
    let result = unsafe { ShellExecuteW(None, w!("open"), &HSTRING::from(target), None, folder, SW_SHOWNORMAL) };
    // Até 32 é código de erro; acima, deu certo.
    if result.0 as usize > 32 { Ok(()) } else { Err(windows::core::Error::from_thread().message()) }
}

/// Som de "não deu".
pub fn beep() {
    // Sem som, não há o que avisar.
    let _ = unsafe { MessageBeep(MB_OK) };
}

/// Manda para a Lixeira.
pub fn recycle(path: &Path) -> Result<(), String> {
    // A lista de caminhos acaba com dois zeros.
    let from: Vec<u16> = path.to_string_lossy().encode_utf16().chain([0, 0]).collect();
    let mut operation = SHFILEOPSTRUCTW {
        wFunc: FO_DELETE,
        pFrom: PCWSTR(from.as_ptr()),
        fFlags: (FOF_ALLOWUNDO | FOF_NO_UI).0 as u16,
        ..Default::default()
    };
    let code = unsafe { SHFileOperationW(&mut operation) };
    if code == 0 && !operation.fAnyOperationsAborted.as_bool() { Ok(()) } else { Err(format!("erro {code} do Windows")) }
}

/// Ícone do Explorador, como `data:image/png;base64,…`.
pub fn file_icon(path: &str) -> Option<String> {
    let png = icon_png(path).ok()?;
    Some(format!("data:image/png;base64,{}", BASE64_STANDARD.encode(png)))
}

const ICON: i32 = 128;

fn icon_png(path: &str) -> windows::core::Result<Vec<u8>> {
    let mut pixels = vec![0u8; (ICON * ICON * 4) as usize];
    unsafe {
        // Deixa qualquer thread usar COM.
        CoIncrementMTAUsage()?;
        let item: IShellItemImageFactory = SHCreateItemFromParsingName(&HSTRING::from(path), None)?;
        let bitmap = item.GetImage(SIZE { cx: ICON, cy: ICON }, SIIGBF_ICONONLY)?;
        let read = read_pixels(bitmap, &mut pixels);
        let _ = DeleteObject(bitmap.into());
        read?;
    }
    // Vem em BGRA, já multiplicado pela transparência.
    for pixel in pixels.as_chunks_mut::<4>().0 {
        pixel.swap(0, 2);
        let alpha = u32::from(pixel[3]);
        for color in pixel.iter_mut().take(3).filter(|_| alpha > 0) {
            *color = (u32::from(*color) * 255 / alpha).min(255) as u8;
        }
    }
    encode(&pixels, ICON as u32, ICON as u32).map_err(|_| E_FAIL.into())
}

fn header(width: i32, height: i32) -> BITMAPINFOHEADER {
    BITMAPINFOHEADER {
        biSize: size_of::<BITMAPINFOHEADER>() as u32,
        biWidth: width,
        // Negativa: a primeira linha é a de cima.
        biHeight: height,
        biPlanes: 1,
        biBitCount: 32,
        biCompression: BI_RGB.0,
        ..Default::default()
    }
}

unsafe fn read_pixels(bitmap: HBITMAP, pixels: &mut [u8]) -> windows::core::Result<()> {
    let mut info = BITMAPINFO { bmiHeader: header(ICON, -ICON), ..Default::default() };
    unsafe {
        let screen = GetDC(None);
        let lines = GetDIBits(screen, bitmap, 0, ICON as u32, Some(pixels.as_mut_ptr().cast()), &mut info, DIB_RGB_COLORS);
        ReleaseDC(None, screen);
        if lines == 0 { Err(E_FAIL.into()) } else { Ok(()) }
    }
}

fn encode(pixels: &[u8], width: u32, height: u32) -> Result<Vec<u8>, png::EncodingError> {
    let mut image = Vec::new();
    let mut encoder = png::Encoder::new(&mut image, width, height);
    encoder.set_color(png::ColorType::Rgba);
    encoder.set_depth(png::BitDepth::Eight);
    encoder.write_header()?.write_image_data(pixels)?;
    Ok(image)
}

/// Põe um PNG na área de transferência.
pub fn copy_image(image: &[u8]) -> Result<(), String> {
    let mut decoder = png::Decoder::new(std::io::Cursor::new(image));
    decoder.set_transformations(png::Transformations::ALPHA | png::Transformations::STRIP_16);
    let mut reader = decoder.read_info().map_err(|e| e.to_string())?;
    let mut pixels = vec![0; reader.output_buffer_size().ok_or("imagem grande demais")?];
    let info = reader.next_frame(&mut pixels).map_err(|e| e.to_string())?;
    pixels.truncate(info.buffer_size());
    for pixel in pixels.as_chunks_mut::<4>().0 {
        pixel.swap(0, 2);
    }
    // Aqui a primeira linha é a de baixo: nem todo app entende a altura negativa.
    let rows = pixels.chunks_exact(info.line_size).rev();
    let header = header(info.width as i32, info.height as i32);
    let header = unsafe { std::slice::from_raw_parts((&raw const header).cast::<u8>(), size_of::<BITMAPINFOHEADER>()) };
    let content: Vec<u8> = header.iter().chain(rows.flatten()).copied().collect();
    unsafe { set_clipboard(&content) }.map_err(|e| e.message())
}

unsafe fn set_clipboard(content: &[u8]) -> windows::core::Result<()> {
    unsafe {
        let memory = GlobalAlloc(GMEM_MOVEABLE, content.len())?;
        std::ptr::copy_nonoverlapping(content.as_ptr(), GlobalLock(memory).cast(), content.len());
        // Devolve erro mesmo quando dá certo e a memória fica solta.
        let _ = GlobalUnlock(memory);
        OpenClipboard(None)?;
        // A partir daqui, a memória é do Windows.
        let set = EmptyClipboard().and_then(|()| SetClipboardData(CF_DIB.0.into(), Some(HANDLE(memory.0))));
        CloseClipboard()?;
        set.map(|_| ())
    }
}

/// O mesmo que "Exibir › Mostrar ícones da área de trabalho" no menu dela. O Windows guarda a escolha.
pub fn toggle_desktop_icons(icons: HWND) {
    const TOGGLE: usize = 0x7402;
    unsafe { SendMessageW(icons, WM_COMMAND, Some(WPARAM(TOGGLE)), Some(LPARAM(0))) };
}
