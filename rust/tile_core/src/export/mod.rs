//! Rendering pockets to print files.

mod calibration;
mod render;
mod write;

use std::collections::HashMap;
use std::path::{Path, PathBuf};
use std::sync::atomic::{AtomicU32, Ordering};

use rayon::prelude::*;
use serde::{Deserialize, Serialize};

use crate::compose::{self, Composition, Placement, TileMapping};
use crate::imaging::{self, ImagingError};
use crate::layout::{self, TemplateError};

pub use calibration::render_calibration_tile;
pub use render::{output_size, render_tile};

/// Below this the print may look soft.
pub const LOW_DPI: f64 = 200.0;

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
pub enum OutputFormat {
    Jpeg,
    Png,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct ExportSettings {
    pub out_dir: String,
    pub dpi: u32,
    pub format: OutputFormat,
    /// 1..=100, JPEG only.
    pub jpeg_quality: u8,
    /// File name prefix, e.g. `s01` → `10x15/s01_L-c1-r2.jpg`.
    pub file_prefix: String,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct ExportedFile {
    pub slot_id: String,
    pub path: String,
    pub print_label: String,
    pub width_px: u32,
    pub height_px: u32,
    /// Source pixels per inch at print size (0 for calibration tiles).
    pub effective_dpi: f64,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct ExportReport {
    pub files: Vec<ExportedFile>,
    pub warnings: Vec<String>,
}

#[derive(Debug, thiserror::Error)]
pub enum ExportError {
    #[error(transparent)]
    Template(#[from] TemplateError),
    #[error("photo {group} covers no pockets")]
    EmptyGroup { group: usize },
    #[error("unknown pocket {slot}")]
    UnknownSlot { slot: String },
    #[error("pocket {slot} is used by more than one photo")]
    SlotInTwoGroups { slot: String },
    #[error("photo {group} has an invalid placement")]
    InvalidPlacement { group: usize },
    #[error("DPI must be between 50 and 1200, got {0}")]
    InvalidDpi(u32),
    #[error("{path}: {source}")]
    Image { path: String, source: ImagingError },
    #[error("cannot write {path}: {source}")]
    Write {
        path: String,
        source: std::io::Error,
    },
    #[error("cannot encode {path}: {message}")]
    Encode { path: String, message: String },
}

pub type Result<T> = std::result::Result<T, ExportError>;

/// A pocket ready to render.
struct Job<'a> {
    group: usize,
    mapping: TileMapping,
    placement: Placement,
    image: &'a image::DynamicImage,
}

/// Validate, decode, render and write every pocket of `comp`.
/// `progress(done, total)` is called from worker threads.
pub fn export_composition(
    comp: &Composition,
    settings: &ExportSettings,
    progress: impl Fn(u32, u32) + Sync,
) -> Result<ExportReport> {
    check_dpi(settings.dpi)?;
    let spread = layout::resolve(&comp.template)?;
    validate_groups(comp, &spread)?;

    let images = comp
        .groups
        .par_iter()
        .map(|g| {
            imaging::load(Path::new(&g.image_path)).map_err(|source| ExportError::Image {
                path: g.image_path.clone(),
                source,
            })
        })
        .collect::<Result<Vec<_>>>()?;

    let mut warnings = spread.warnings.clone();
    let mut jobs = Vec::new();
    for (gi, g) in comp.groups.iter().enumerate() {
        let img = &images[gi];
        let mappings = compose::tile_mappings(&spread, &g.slot_ids, g.mode);
        let placement = match g.placement {
            Some(p) if p.is_valid() => p,
            Some(_) => return Err(ExportError::InvalidPlacement { group: gi + 1 }),
            None => compose::auto_placement(&mappings, img.width(), img.height())
                .ok_or(ExportError::InvalidPlacement { group: gi + 1 })?,
        };
        let dpi = placement.effective_dpi();
        if dpi < LOW_DPI {
            warnings.push(format!(
                "Photo {} ({}) is only {:.0} DPI at this size; prints may look soft",
                gi + 1,
                file_name(&g.image_path),
                dpi
            ));
        }
        let uncovered =
            compose::uncovered_windows(&mappings, &placement, img.width(), img.height());
        if !uncovered.is_empty() {
            warnings.push(format!(
                "Photo {} does not fully cover pockets {}; edges are stretched there",
                gi + 1,
                uncovered.join(", ")
            ));
        }
        jobs.extend(mappings.into_iter().map(|mapping| Job {
            group: gi,
            mapping,
            placement,
            image: img,
        }));
    }

    let total = jobs.len() as u32;
    let done = AtomicU32::new(0);
    progress(0, total);
    let mut files = jobs
        .par_iter()
        .map(|job| {
            let tile = render_tile(
                job.image,
                &job.placement,
                job.mapping.print_image,
                settings.dpi as f64,
            )
            .map_err(|source| ExportError::Image {
                path: comp.groups[job.group].image_path.clone(),
                source,
            })?;
            let path = tile_path(settings, &job.mapping.print_label, &job.mapping.slot_id);
            write::write_tile(&tile, &path, settings)?;
            progress(done.fetch_add(1, Ordering::Relaxed) + 1, total);
            Ok(ExportedFile {
                slot_id: job.mapping.slot_id.clone(),
                path: path.to_string_lossy().into_owned(),
                print_label: job.mapping.print_label.clone(),
                width_px: tile.width(),
                height_px: tile.height(),
                effective_dpi: job.placement.effective_dpi(),
            })
        })
        .collect::<Result<Vec<_>>>()?;
    files.sort_by(|a, b| a.path.cmp(&b.path));
    Ok(ExportReport { files, warnings })
}

/// Test prints for every pocket of `template`: grid, diagonals and circles
/// across the whole spread, hidden pocket edges shaded grey.
pub fn export_calibration(
    template: &layout::AlbumTemplate,
    settings: &ExportSettings,
) -> Result<ExportReport> {
    check_dpi(settings.dpi)?;
    let spread = layout::resolve(template)?;
    let mut files = spread
        .slots
        .par_iter()
        .map(|slot| {
            let tile = render_calibration_tile(&spread, slot, settings.dpi as f64);
            let path = tile_path(settings, &slot.print_label, &slot.id);
            write::write_tile(&tile, &path, settings)?;
            Ok(ExportedFile {
                slot_id: slot.id.clone(),
                path: path.to_string_lossy().into_owned(),
                print_label: slot.print_label.clone(),
                width_px: tile.width(),
                height_px: tile.height(),
                effective_dpi: 0.0,
            })
        })
        .collect::<Result<Vec<_>>>()?;
    files.sort_by(|a, b| a.path.cmp(&b.path));
    Ok(ExportReport {
        files,
        warnings: spread.warnings,
    })
}

fn check_dpi(dpi: u32) -> Result<()> {
    if (50..=1200).contains(&dpi) {
        Ok(())
    } else {
        Err(ExportError::InvalidDpi(dpi))
    }
}

fn validate_groups(comp: &Composition, spread: &layout::ResolvedSpread) -> Result<()> {
    let mut owner: HashMap<&str, usize> = HashMap::new();
    for (gi, g) in comp.groups.iter().enumerate() {
        if g.slot_ids.is_empty() {
            return Err(ExportError::EmptyGroup { group: gi + 1 });
        }
        for id in &g.slot_ids {
            if spread.slot(id).is_none() {
                return Err(ExportError::UnknownSlot { slot: id.clone() });
            }
            if owner.insert(id, gi).is_some() {
                return Err(ExportError::SlotInTwoGroups { slot: id.clone() });
            }
        }
    }
    Ok(())
}

/// `<out_dir>/<print label>/<prefix>_<slot>.<ext>`
pub fn tile_path(settings: &ExportSettings, print_label: &str, slot_id: &str) -> PathBuf {
    let ext = match settings.format {
        OutputFormat::Jpeg => "jpg",
        OutputFormat::Png => "png",
    };
    let name = if settings.file_prefix.is_empty() {
        format!("{}.{ext}", sanitize(slot_id))
    } else {
        format!(
            "{}_{}.{ext}",
            sanitize(&settings.file_prefix),
            sanitize(slot_id)
        )
    };
    Path::new(&settings.out_dir)
        .join(sanitize(print_label))
        .join(name)
}

fn sanitize(s: &str) -> String {
    let out: String = s
        .chars()
        .map(|c| {
            if c.is_alphanumeric() || matches!(c, '-' | '_' | '.') {
                c
            } else {
                '_'
            }
        })
        .collect();
    if out.is_empty() || out.chars().all(|c| c == '.') {
        "_".to_string()
    } else {
        out
    }
}

fn file_name(path: &str) -> String {
    Path::new(path)
        .file_name()
        .map_or_else(|| path.to_string(), |n| n.to_string_lossy().into_owned())
}

#[cfg(test)]
mod tests;
