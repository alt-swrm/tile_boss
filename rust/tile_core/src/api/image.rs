//! Flutter-facing image API. Opened photos stay in Rust at preview size
//! behind an opaque handle; full-resolution pixels exist only during export.

use std::path::Path;
use std::time::Instant;

use flutter_rust_bridge::frb;
use image::{DynamicImage, RgbaImage};

use crate::{browse, imaging};

/// Longest side a photo is decoded at when opened: the on-screen preview.
/// Export decodes the full photo itself, a few at a time.
pub const OPEN_MAX_SIDE: u32 = 2048;

/// An opened, orientation-corrected source photo: its full size, and its
/// pixels only at preview size ([`OPEN_MAX_SIDE`]), so an open 50 MP photo
/// costs ~16 MB instead of ~150 MB.
#[frb(opaque)]
pub struct SourceImage {
    preview: RgbaImage,
    width: u32,
    height: u32,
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

/// Open an image file (JPEG/PNG/WebP/TIFF/HEIC) with its EXIF orientation
/// applied: size from the header, pixels decoded at preview size (JPEGs
/// straight from the DCT data).
pub fn open_image(path: String) -> anyhow::Result<SourceImage> {
    let started = Instant::now();
    let p = Path::new(&path);
    let (width, height) = imaging::dimensions(p)?;
    let preview = browse::thumbnail(p, OPEN_MAX_SIDE);
    // The decode buffers are freed by now (also after a failed decode).
    imaging::trim_heap();
    let preview = preview?;
    Ok(SourceImage {
        preview,
        width,
        height,
        path,
        decode_ms: elapsed_ms(started),
    })
}

impl SourceImage {
    #[frb(sync, getter)]
    pub fn width(&self) -> u32 {
        self.width
    }

    #[frb(sync, getter)]
    pub fn height(&self) -> u32 {
        self.height
    }

    #[frb(sync, getter)]
    pub fn path(&self) -> String {
        self.path.clone()
    }

    #[frb(sync, getter)]
    pub fn decode_ms(&self) -> u32 {
        self.decode_ms
    }

    /// Downscale so the longest side is at most `max_side` px (and at most
    /// [`OPEN_MAX_SIDE`]: the pixels kept when the photo was opened).
    pub fn preview(&self, max_side: u32) -> anyhow::Result<PreviewImage> {
        let started = Instant::now();
        let (w, h) = self.preview.dimensions();
        let rgba = if max_side >= w.max(h) {
            self.preview.clone()
        } else {
            imaging::preview(&DynamicImage::ImageRgba8(self.preview.clone()), max_side)?
        };
        Ok(PreviewImage {
            width: rgba.width(),
            height: rgba.height(),
            rgba: rgba.into_raw(),
            elapsed_ms: elapsed_ms(started),
        })
    }
}

/// Closing a photo hands its memory back to the system.
impl Drop for SourceImage {
    fn drop(&mut self) {
        self.preview = RgbaImage::new(0, 0);
        imaging::trim_heap();
    }
}

fn elapsed_ms(since: Instant) -> u32 {
    since.elapsed().as_millis().min(u32::MAX as u128) as u32
}
