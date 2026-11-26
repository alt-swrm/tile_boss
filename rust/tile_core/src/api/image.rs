//! Flutter-facing image API. Full-resolution pixels stay in Rust behind an
//! opaque handle; Dart only ever receives small preview buffers.

use std::sync::Arc;
use std::time::Instant;

use flutter_rust_bridge::frb;
use image::DynamicImage;

use crate::imaging;

/// A decoded, orientation-corrected source photo held in Rust memory.
#[frb(opaque)]
pub struct SourceImage {
    image: Arc<DynamicImage>,
    path: String,
    decode_ms: u32,
}

/// RGBA8 pixels ready for `ui.decodeImageFromPixels`.
pub struct PreviewImage {
    pub width: u32,
    pub height: u32,
    pub rgba: Vec<u8>,
    pub elapsed_ms: u32,
}

/// Decode an image file (JPEG/PNG/WebP/TIFF) and apply its EXIF orientation.
/// Shares the decode with the exporter through the image cache.
pub fn open_image(path: String) -> anyhow::Result<SourceImage> {
    let started = Instant::now();
    let image = imaging::load_cached(&path)?;
    Ok(SourceImage {
        image,
        path,
        decode_ms: elapsed_ms(started),
    })
}

impl SourceImage {
    #[frb(sync, getter)]
    pub fn width(&self) -> u32 {
        self.image.width()
    }

    #[frb(sync, getter)]
    pub fn height(&self) -> u32 {
        self.image.height()
    }

    #[frb(sync, getter)]
    pub fn path(&self) -> String {
        self.path.clone()
    }

    #[frb(sync, getter)]
    pub fn decode_ms(&self) -> u32 {
        self.decode_ms
    }

    /// Downscale so the longest side is at most `max_side` px.
    pub fn preview(&self, max_side: u32) -> anyhow::Result<PreviewImage> {
        let started = Instant::now();
        let rgba = imaging::preview(&self.image, max_side)?;
        Ok(PreviewImage {
            width: rgba.width(),
            height: rgba.height(),
            rgba: rgba.into_raw(),
            elapsed_ms: elapsed_ms(started),
        })
    }
}

fn elapsed_ms(since: Instant) -> u32 {
    since.elapsed().as_millis().min(u32::MAX as u128) as u32
}
