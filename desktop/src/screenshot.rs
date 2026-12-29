//! Recorta e reduz a foto de uma tela para o agente (`photo` em WallpaperManager.swift).

use deskweb_core::widgets::Bounds;
use png::{BitDepth, ColorType, Decoder, Encoder, Transformations};

/// Lado maior da imagem, em pixels: além disso o agente não ganha nada.
const LIMIT: usize = 1600;

/// `area` em px da página, que tem `page_width` de largura; sem ela, a foto inteira.
pub fn crop(image: &[u8], page_width: f64, area: Option<Bounds>) -> Result<Vec<u8>, String> {
    let mut decoder = Decoder::new(std::io::Cursor::new(image));
    decoder.set_transformations(Transformations::ALPHA | Transformations::STRIP_16);
    let mut reader = decoder.read_info().map_err(|e| e.to_string())?;
    let mut pixels = vec![0; reader.output_buffer_size().ok_or("imagem grande demais")?];
    let info = reader.next_frame(&mut pixels).map_err(|e| e.to_string())?;
    let (width, height) = (info.width as usize, info.height as usize);

    let scale = width as f64 / page_width;
    let area = area.unwrap_or(Bounds { x: 0.0, y: 0.0, width: width as f64 / scale, height: height as f64 / scale });
    let edge = |point: f64, limit: usize| ((point * scale).round().max(0.0) as usize).min(limit);
    let (left, right) = (edge(area.x, width), edge(area.x + area.width, width));
    let (top, bottom) = (edge(area.y, height), edge(area.y + area.height, height));
    // Cada pixel da saída é a média de um bloco de `step` por `step`.
    let step = (right - left).max(bottom - top).div_ceil(LIMIT).max(1);
    let (columns, rows) = ((right - left) / step, (bottom - top) / step);
    if columns == 0 || rows == 0 {
        return Err("área fora da tela".into());
    }
    let mut output = Vec::with_capacity(columns * rows * 4);
    for (row, column) in (0..rows).flat_map(|row| (0..columns).map(move |column| (row, column))) {
        for channel in 0..4 {
            let block = (0..step * step).map(|i| {
                let (x, y) = (left + column * step + i % step, top + row * step + i / step);
                usize::from(pixels[y * info.line_size + x * 4 + channel])
            });
            output.push((block.sum::<usize>() / (step * step)) as u8);
        }
    }
    let mut png = Vec::new();
    let mut encoder = Encoder::new(&mut png, columns as u32, rows as u32);
    encoder.set_color(ColorType::Rgba);
    encoder.set_depth(BitDepth::Eight);
    encoder.write_header().and_then(|mut writer| writer.write_image_data(&output)).map_err(|e| e.to_string())?;
    Ok(png)
}

#[cfg(test)]
mod tests {
    use super::*;

    /// Metade esquerda preta, direita branca.
    fn halves(width: u32, height: u32) -> Vec<u8> {
        let row = (0..width).flat_map(|x| [if x < width / 2 { 0 } else { 255 }; 3]);
        let pixels: Vec<u8> = std::iter::repeat_n(row.collect::<Vec<_>>(), height as usize).flatten().collect();
        let mut png = Vec::new();
        let mut encoder = Encoder::new(&mut png, width, height);
        encoder.set_color(ColorType::Rgb);
        encoder.write_header().unwrap().write_image_data(&pixels).unwrap();
        png
    }

    fn read(image: &[u8]) -> (u32, u32, u8) {
        let mut reader = Decoder::new(std::io::Cursor::new(image)).read_info().unwrap();
        let mut pixels = vec![0; reader.output_buffer_size().unwrap()];
        let info = reader.next_frame(&mut pixels).unwrap();
        (info.width, info.height, pixels[0])
    }

    #[test]
    fn cuts_the_widget_and_shrinks_the_screen() {
        let screen = halves(40, 20);
        let area = |x: f64| Some(Bounds { x, y: 2.0, width: 5.0, height: 4.0 });
        assert_eq!(read(&crop(&screen, 20.0, area(12.0)).unwrap()), (10, 8, 255), "escala 2");
        assert_eq!(read(&crop(&screen, 20.0, area(0.0)).unwrap()), (10, 8, 0));
        assert_eq!(read(&crop(&screen, 40.0, None).unwrap()), (40, 20, 0));
        assert!(crop(&screen, 20.0, area(30.0)).is_err());
        assert_eq!(read(&crop(&halves(3840, 40), 1920.0, None).unwrap()), (1280, 13, 0));
    }
}
