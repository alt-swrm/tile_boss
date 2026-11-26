//! Flutter-facing composition and export API.

use flutter_rust_bridge::frb;

pub use crate::compose::{Composition, GapMode, ImageGroup, Placement, TileMapping};
pub use crate::export::{ExportReport, ExportSettings, ExportedFile, OutputFormat};
use crate::frb_generated::StreamSink;
use crate::layout::AlbumTemplate;

/// Progress of an export; the last event carries the report.
pub struct ExportEvent {
    pub done: u32,
    pub total: u32,
    pub report: Option<ExportReport>,
}

/// How the given pockets map into the photo for `mode`.
#[frb(sync)]
pub fn tile_mappings(
    template: AlbumTemplate,
    slot_ids: Vec<String>,
    mode: GapMode,
) -> anyhow::Result<Vec<TileMapping>> {
    let spread = crate::layout::resolve(&template)?;
    Ok(crate::compose::tile_mappings(&spread, &slot_ids, mode))
}

/// Upright placement that just covers every print of the pockets.
#[frb(sync)]
pub fn auto_placement(
    template: AlbumTemplate,
    slot_ids: Vec<String>,
    mode: GapMode,
    image_width: u32,
    image_height: u32,
) -> anyhow::Result<Placement> {
    let spread = crate::layout::resolve(&template)?;
    let mappings = crate::compose::tile_mappings(&spread, &slot_ids, mode);
    crate::compose::auto_placement(&mappings, image_width, image_height)
        .ok_or_else(|| anyhow::anyhow!("no pockets or empty image"))
}

#[frb(sync)]
pub fn default_export_settings(out_dir: String) -> ExportSettings {
    ExportSettings {
        out_dir,
        dpi: 300,
        format: OutputFormat::Jpeg,
        jpeg_quality: 95,
        file_prefix: "s01".into(),
    }
}

/// Render and write every pocket; streams progress, ends with the report.
///
/// Failures arrive as a stream error: an error returned from a stream
/// function never reaches the Dart listener (the stream just closes).
pub fn export_composition(
    composition: Composition,
    settings: ExportSettings,
    sink: StreamSink<ExportEvent>,
) {
    let result = crate::export::export_composition(&composition, &settings, |done, total| {
        let _ = sink.add(ExportEvent {
            done,
            total,
            report: None,
        });
    });
    let _ = match result {
        Ok(report) => {
            let total = report.files.len() as u32;
            sink.add(ExportEvent {
                done: total,
                total,
                report: Some(report),
            })
        }
        Err(e) => sink.add_error(anyhow::Error::from(e)),
    };
}

/// Test prints with grid, diagonals and shaded hidden edges.
pub fn export_calibration(
    template: AlbumTemplate,
    settings: ExportSettings,
) -> anyhow::Result<ExportReport> {
    Ok(crate::export::export_calibration(&template, &settings)?)
}
