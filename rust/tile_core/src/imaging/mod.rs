//! Decoding, orientation and high-quality downscaling.

use std::path::Path;

use fast_image_resize::{self as fr, FilterType, ResizeAlg, ResizeOptions, Resizer};
use image::{DynamicImage, ImageDecoder, ImageReader, RgbaImage};

#[derive(Debug, thiserror::Error)]
pub enum ImagingError {
    #[error("cannot read file: {0}")]
    Io(#[from] std::io::Error),
    #[error("cannot decode image: {0}")]
    Decode(#[from] image::ImageError),
    #[error("resize failed: {0}")]
    Resize(String),
    #[error("invalid preview size: {0}")]
    InvalidSize(u32),
}

pub type Result<T> = std::result::Result<T, ImagingError>;

/// Decode `path` and rotate/flip it according to its EXIF orientation so the
/// returned pixels are upright.
pub fn load(path: &Path) -> Result<DynamicImage> {
    let mut decoder = ImageReader::open(path)?
        .with_guessed_format()?
        .into_decoder()?;
    let orientation = decoder
        .orientation()
        .unwrap_or(image::metadata::Orientation::NoTransforms);
    let mut image = DynamicImage::from_decoder(decoder)?;
    image.apply_orientation(orientation);
    Ok(image)
}

/// Size that fits within `max_side` on the longest edge, keeping aspect ratio.
/// Never upscales.
pub fn fit_within(width: u32, height: u32, max_side: u32) -> (u32, u32) {
    let longest = width.max(height);
    if longest <= max_side {
        return (width, height);
    }
    let scale = max_side as f64 / longest as f64;
    let w = ((width as f64 * scale).round() as u32).max(1);
    let h = ((height as f64 * scale).round() as u32).max(1);
    (w, h)
}

/// Downscale with Lanczos3 (SIMD) and return RGBA8 for display.
///
/// Resizing happens in the source pixel format so a 50 MP photo is never
/// expanded to RGBA at full size.
pub fn preview(image: &DynamicImage, max_side: u32) -> Result<RgbaImage> {
    if max_side == 0 {
        return Err(ImagingError::InvalidSize(max_side));
    }
    let (w, h) = fit_within(image.width(), image.height(), max_side);
    if (w, h) == (image.width(), image.height()) {
        return Ok(image.to_rgba8());
    }
    let resized = resize(image, w, h)?;
    Ok(resized.into_rgba8())
}

/// High-quality resize to an exact size.
pub fn resize(image: &DynamicImage, width: u32, height: u32) -> Result<DynamicImage> {
    // fast_image_resize handles 8/16-bit L/LA/RGB/RGBA; float formats are
    // rare in photos, so convert those to RGBA8 first.
    let converted;
    let src = match image {
        DynamicImage::ImageRgb32F(_) | DynamicImage::ImageRgba32F(_) => {
            converted = DynamicImage::ImageRgba8(image.to_rgba8());
            &converted
        }
        _ => image,
    };
    let mut dst = DynamicImage::new(width, height, src.color());
    let options = ResizeOptions::new().resize_alg(ResizeAlg::Convolution(FilterType::Lanczos3));
    Resizer::new()
        .resize(src, &mut dst, &options)
        .map_err(|e: fr::ResizeError| ImagingError::Resize(e.to_string()))?;
    Ok(dst)
}

#[cfg(test)]
mod tests {
    use super::*;
    use image::{ImageFormat, Rgb, RgbImage};

    #[test]
    fn fit_within_keeps_aspect_and_never_upscales() {
        assert_eq!(fit_within(6000, 4000, 2048), (2048, 1365));
        assert_eq!(fit_within(4000, 6000, 2048), (1365, 2048));
        assert_eq!(fit_within(800, 600, 2048), (800, 600));
        assert_eq!(fit_within(10000, 1, 100), (100, 1));
    }

    fn write_test_jpeg(dir: &Path, w: u32, h: u32) -> std::path::PathBuf {
        let img = RgbImage::from_fn(w, h, |x, y| Rgb([(x % 256) as u8, (y % 256) as u8, 128]));
        let path = dir.join("test.jpg");
        img.save_with_format(&path, ImageFormat::Jpeg).unwrap();
        path
    }

    #[test]
    fn load_and_preview_jpeg() {
        let dir = tempfile::tempdir().unwrap();
        let path = write_test_jpeg(dir.path(), 3000, 2000);
        let img = load(&path).unwrap();
        assert_eq!((img.width(), img.height()), (3000, 2000));

        let p = preview(&img, 1024).unwrap();
        assert_eq!(p.dimensions(), (1024, 683));
        assert_eq!(p.as_raw().len(), 1024 * 683 * 4);
    }

    #[test]
    fn preview_rejects_zero_size() {
        let img = DynamicImage::new_rgb8(10, 10);
        assert!(matches!(
            preview(&img, 0),
            Err(ImagingError::InvalidSize(0))
        ));
    }

    #[test]
    fn load_reports_missing_file() {
        assert!(matches!(
            load(Path::new("/nonexistent/x.jpg")),
            Err(ImagingError::Io(_))
        ));
    }
}
