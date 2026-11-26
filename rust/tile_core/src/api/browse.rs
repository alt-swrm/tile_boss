//! Flutter-facing API for the built-in photo browser.

use std::path::Path;

use flutter_rust_bridge::frb;

use super::image::PreviewImage;
pub use crate::browse::{DirEntry, DirListing, PhotoInfo, UserPlace};

/// Folders and supported images in `path` (folders first, natural order).
pub fn list_dir(path: String, show_hidden: bool) -> anyhow::Result<DirListing> {
    Ok(crate::browse::list_dir(Path::new(&path), show_hidden)?)
}

/// Displayed size (EXIF orientation applied) without decoding pixels.
pub fn photo_info(path: String) -> anyhow::Result<PhotoInfo> {
    Ok(crate::browse::image_info(Path::new(&path))?)
}

/// Upright RGBA thumbnail, longest side at most `max_side`.
pub fn thumbnail(path: String, max_side: u32) -> anyhow::Result<PreviewImage> {
    let started = std::time::Instant::now();
    let img = crate::browse::thumbnail(Path::new(&path), max_side)?;
    Ok(PreviewImage {
        width: img.width(),
        height: img.height(),
        rgba: img.into_raw(),
        elapsed_ms: started.elapsed().as_millis().min(u32::MAX as u128) as u32,
    })
}

/// Sidebar starting points: home, Pictures, Desktop, Downloads, drives, `/`.
#[frb(sync)]
pub fn user_places() -> Vec<UserPlace> {
    crate::browse::user_places()
}

/// Lower-case extensions the app can open.
#[frb(sync)]
pub fn image_extensions() -> Vec<String> {
    crate::browse::IMAGE_EXTENSIONS
        .iter()
        .map(|s| s.to_string())
        .collect()
}
