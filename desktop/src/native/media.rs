//! O que está tocando em qualquer app, pelos controles de mídia do Windows (os mesmos do painel de volume).

use base64::Engine;
use base64::engine::general_purpose::STANDARD;
use deskweb_core::now_playing::{App, Command, Kind, NowPlaying, app_name};
use std::sync::{Arc, Condvar, Mutex};
use std::time::Duration;
use windows::ApplicationModel::AppInfo;
use windows::Foundation::TypedEventHandler;
use windows::Graphics::Imaging::{
    BitmapAlphaMode, BitmapDecoder, BitmapEncoder, BitmapInterpolationMode, BitmapPixelFormat, BitmapTransform,
    ColorManagementMode, ExifOrientationMode,
};
use windows::Media::Control::{
    GlobalSystemMediaTransportControlsSession as Session, GlobalSystemMediaTransportControlsSessionManager as Manager,
    GlobalSystemMediaTransportControlsSessionPlaybackStatus as Status,
};
use windows::Media::MediaPlaybackType;
use windows::Storage::Streams::{DataReader, IRandomAccessStreamReference, InMemoryRandomAccessStream};
use windows::core::{HSTRING, Result};

/// Junta os avisos de uma troca de faixa, que chegam em sequência.
const SETTLE: Duration = Duration::from_millis(300);
/// Sem aviso nenhum, confere mesmo assim.
const CHECK: Duration = Duration::from_secs(5);
/// Lado maior da capa.
const ARTWORK: f64 = 320.0;
/// Unidades de 100 ns por segundo.
const TICKS: f64 = 10_000_000.0;

type Signal = Arc<(Mutex<bool>, Condvar)>;

fn ring(signal: &Signal) {
    *signal.0.lock().unwrap() = true;
    signal.1.notify_all();
}

/// Capa da faixa atual: só é lida e reduzida de novo quando a faixa muda.
struct Cover {
    track: (String, String, String),
    image: Option<(String, f64, f64)>,
}

/// Acompanha a mídia. Vive na thread que a criou.
pub struct Watcher {
    manager: Manager,
    signal: Signal,
    session: Option<Session>,
    cover: Option<Cover>,
}

impl Watcher {
    pub fn new() -> Result<Self> {
        let manager = Manager::RequestAsync()?.join()?;
        let signal = Signal::default();
        let bell = Arc::clone(&signal);
        manager.CurrentSessionChanged(&TypedEventHandler::new(move |_, _| {
            ring(&bell);
            Ok(())
        }))?;
        Ok(Self { manager, signal, session: None, cover: None })
    }

    /// Espera algo mudar.
    pub fn wait(&self) {
        let (changed, bell) = &*self.signal;
        let (mut changed, timeout) = bell.wait_timeout_while(changed.lock().unwrap(), CHECK, |changed| !*changed).unwrap();
        *changed = false;
        drop(changed);
        if !timeout.timed_out() {
            std::thread::sleep(SETTLE);
        }
    }

    /// Nada quando nenhum app está tocando nem em pausa.
    pub fn read(&mut self) -> Result<Option<NowPlaying>> {
        let Ok(session) = self.manager.GetCurrentSession() else {
            self.session = None;
            self.cover = None;
            return Ok(None);
        };
        if self.session.as_ref() != Some(&session) {
            self.follow(&session)?;
            self.session = Some(session.clone());
        }
        self.describe(&session)
    }

    fn follow(&self, session: &Session) -> Result<()> {
        let (properties, playback, timeline) = (Arc::clone(&self.signal), Arc::clone(&self.signal), Arc::clone(&self.signal));
        session.MediaPropertiesChanged(&TypedEventHandler::new(move |_, _| {
            ring(&properties);
            Ok(())
        }))?;
        session.PlaybackInfoChanged(&TypedEventHandler::new(move |_, _| {
            ring(&playback);
            Ok(())
        }))?;
        session.TimelinePropertiesChanged(&TypedEventHandler::new(move |_, _| {
            ring(&timeline);
            Ok(())
        }))?;
        Ok(())
    }

    fn describe(&mut self, session: &Session) -> Result<Option<NowPlaying>> {
        let playback = session.GetPlaybackInfo()?;
        let status = playback.PlaybackStatus()?;
        let properties = session.TryGetMediaPropertiesAsync()?.join()?;
        let text = |value: Result<HSTRING>| value.ok().map(|t| t.to_string()).filter(|t| !t.is_empty());
        let title = text(properties.Title());
        if status == Status::Closed || title.is_none() {
            return Ok(None);
        }
        let app = session.SourceAppUserModelId()?.to_string();
        let artist = text(properties.Artist());
        let track = (app.clone(), title.clone().unwrap_or_default(), artist.clone().unwrap_or_default());
        // A capa costuma chegar um instante depois do título: sem ela, tenta de novo na próxima leitura.
        if self.cover.as_ref().is_none_or(|c| c.track != track || c.image.is_none()) {
            let image = properties.Thumbnail().and_then(|thumbnail| jpeg(&thumbnail)).ok();
            self.cover = Some(Cover { track, image });
        }
        let cover = self.cover.as_ref().and_then(|c| c.image.clone());
        let size = cover.as_ref().map(|(_, width, height)| (*width, *height));
        let playing = status == Status::Playing;
        let says_video = playback.PlaybackType().and_then(|t| t.Value()).is_ok_and(|t| t == MediaPlaybackType::Video);
        let rate = playback.PlaybackRate().and_then(|r| r.Value()).unwrap_or(1.0);

        let timeline = session.GetTimelineProperties()?;
        let start = timeline.StartTime()?.Duration;
        let duration = (timeline.EndTime()?.Duration - start) as f64 / TICKS;
        let duration = (duration > 0.0).then_some(duration);
        Ok(Some(NowPlaying {
            kind: Kind::guess(&app, says_video, size),
            app: Some(App { name: display_name(&app).unwrap_or_else(|| app_name(&app)), bundle_id: Some(app) }),
            title,
            artist,
            album: text(properties.AlbumTitle()),
            playing,
            rate: if playing { rate } else { 0.0 },
            elapsed: duration.is_some().then_some((timeline.Position()?.Duration - start) as f64 / TICKS),
            elapsed_at: duration.is_some().then_some(unix_milliseconds(timeline.LastUpdatedTime()?.UniversalTime)),
            duration,
            artwork: cover.map(|(image, _, _)| image),
            artwork_width: size.map(|(width, _)| width),
            artwork_height: size.map(|(_, height)| height),
        }))
    }
}

/// O Windows conta desde 1601. Alguns apps não informam a hora da leitura: vale agora.
fn unix_milliseconds(ticks: i64) -> f64 {
    const FROM_1601_TO_1970: f64 = 11_644_473_600_000.0;
    let time = ticks as f64 / 10_000.0 - FROM_1601_TO_1970;
    if time > 0.0 {
        return time.round();
    }
    std::time::SystemTime::now().duration_since(std::time::UNIX_EPOCH).map_or(0.0, |t| t.as_millis() as f64)
}

fn display_name(app: &str) -> Option<String> {
    let name = AppInfo::GetFromAppUserModelId(&HSTRING::from(app)).ok()?.DisplayInfo().ok()?.DisplayName().ok()?.to_string();
    (!name.is_empty()).then_some(name)
}

/// Endereço `data:` da capa, reduzida, com largura e altura.
fn jpeg(thumbnail: &IRandomAccessStreamReference) -> Result<(String, f64, f64)> {
    let decoder = BitmapDecoder::CreateAsync(&thumbnail.OpenReadAsync()?.join()?)?.join()?;
    let (width, height) = (f64::from(decoder.PixelWidth()?), f64::from(decoder.PixelHeight()?));
    let scale = (ARTWORK / width.max(height)).min(1.0);
    let (width, height) = ((width * scale).round().max(1.0), (height * scale).round().max(1.0));

    let transform = BitmapTransform::new()?;
    transform.SetScaledWidth(width as u32)?;
    transform.SetScaledHeight(height as u32)?;
    transform.SetInterpolationMode(BitmapInterpolationMode::Fant)?;
    let (format, alpha) = (BitmapPixelFormat::Rgba8, BitmapAlphaMode::Ignore);
    let pixels = decoder
        .GetPixelDataTransformedAsync(
            format,
            alpha,
            &transform,
            ExifOrientationMode::IgnoreExifOrientation,
            ColorManagementMode::DoNotColorManage,
        )?
        .join()?
        .DetachPixelData()?;

    let stream = InMemoryRandomAccessStream::new()?;
    let encoder = BitmapEncoder::CreateAsync(BitmapEncoder::JpegEncoderId()?, &stream)?.join()?;
    encoder.SetPixelData(format, alpha, width as u32, height as u32, 96.0, 96.0, &pixels)?;
    encoder.FlushAsync()?.join()?;
    let size = stream.Size()? as u32;
    let reader = DataReader::CreateDataReader(&stream.GetInputStreamAt(0)?)?;
    reader.LoadAsync(size)?.join()?;
    let mut image = vec![0; size as usize];
    reader.ReadBytes(&mut image)?;
    Ok((format!("data:image/jpeg;base64,{}", STANDARD.encode(image)), width, height))
}

/// Manda o comando ao app que está tocando. Devolve se ele aceitou.
pub fn send(command: Command) -> Result<bool> {
    let session = Manager::RequestAsync()?.join()?.GetCurrentSession()?;
    match command {
        Command::Play => session.TryPlayAsync(),
        Command::Pause => session.TryPauseAsync(),
        Command::Toggle => session.TryTogglePlayPauseAsync(),
        Command::Next => session.TrySkipNextAsync(),
        Command::Previous => session.TrySkipPreviousAsync(),
        Command::Seek(position) => {
            let start = session.GetTimelineProperties()?.StartTime()?.Duration;
            session.TryChangePlaybackPositionAsync(start + (position * TICKS) as i64)
        }
    }?
    .join()
}
