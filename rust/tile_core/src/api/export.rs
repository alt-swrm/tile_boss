//! Flutter-facing composition and export API.

use flutter_rust_bridge::frb;

use super::image::PreviewImage;
pub use crate::compose::{
    Composition, GapMode, GroupInspection, ImageGroup, Placement, Project, SpreadPlan, TileMapping,
};
pub use crate::export::{AssemblyTile, ExportReport, ExportSettings, ExportedFile, OutputFormat};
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

/// The same photo position in `to` mode as `placement` in `from` mode (zoom
/// and rotation kept, the centre of the pockets shows the same spot).
#[frb(sync)]
pub fn convert_placement(
    template: AlbumTemplate,
    slot_ids: Vec<String>,
    placement: Placement,
    from: GapMode,
    to: GapMode,
) -> anyhow::Result<Placement> {
    let spread = crate::layout::resolve(&template)?;
    Ok(crate::compose::convert_placement(
        &spread, &slot_ids, placement, from, to,
    ))
}

/// Upper limit for `ExportSettings::photos_at_once`.
#[frb(sync)]
pub fn max_photos_at_once() -> u32 {
    crate::export::MAX_PHOTOS_AT_ONCE
}

#[frb(sync)]
pub fn default_export_settings(out_dir: String) -> ExportSettings {
    ExportSettings {
        out_dir,
        dpi: 300,
        format: OutputFormat::Jpeg,
        jpeg_quality: 95,
        file_prefix: "s".into(),
        photos_at_once: crate::export::DEFAULT_PHOTOS_AT_ONCE,
    }
}

/// Mappings, effective placement (auto fit when `placement` is None), DPI and
/// uncovered pockets of one photo group. Cheap enough to call per frame.
#[frb(sync)]
pub fn inspect_group(
    template: AlbumTemplate,
    slot_ids: Vec<String>,
    mode: GapMode,
    placement: Option<Placement>,
    image_width: u32,
    image_height: u32,
) -> anyhow::Result<GroupInspection> {
    let spread = crate::layout::resolve(&template)?;
    crate::compose::inspect_group(
        &spread,
        &slot_ids,
        mode,
        placement,
        image_width,
        image_height,
    )
    .ok_or_else(|| anyhow::anyhow!("no pockets or empty image"))
}

#[frb(sync)]
pub fn project_to_json(project: Project) -> anyhow::Result<String> {
    Ok(project.to_json()?)
}

#[frb(sync)]
pub fn project_from_json(json: String) -> anyhow::Result<Project> {
    Ok(Project::from_json(&json)?)
}

/// Spread mm → assembled image px: `(mm + assembly_margin_mm()) · px_per_mm`.
#[frb(sync)]
pub fn assembly_margin_mm() -> f64 {
    crate::export::ASSEMBLY_MARGIN_MM
}

/// The spread as it will look in the album, built from exported files.
pub fn assemble_spread(
    template: AlbumTemplate,
    tiles: Vec<AssemblyTile>,
    px_per_mm: f64,
) -> anyhow::Result<PreviewImage> {
    let started = std::time::Instant::now();
    let img = crate::export::assemble_spread(&template, &tiles, px_per_mm);
    crate::imaging::trim_heap();
    let img = img?;
    Ok(PreviewImage {
        width: img.width(),
        height: img.height(),
        rgba: img.into_raw(),
        elapsed_ms: started.elapsed().as_millis().min(u32::MAX as u128) as u32,
    })
}

/// Export every spread with photos (file prefix + 2-digit spread number);
/// streams progress, ends with the report. Errors arrive as a stream error.
pub fn export_project(project: Project, settings: ExportSettings, sink: StreamSink<ExportEvent>) {
    let result = crate::export::export_project(&project, &settings, |done, total| {
        let _ = sink.add(ExportEvent {
            done,
            total,
            report: None,
        });
    });
    finish(&sink, result);
}

fn finish(sink: &StreamSink<ExportEvent>, result: crate::export::Result<ExportReport>) {
    // Full-size decodes and tiles are freed: give the memory back.
    crate::imaging::trim_heap();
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
    finish(&sink, result);
}

/// Test prints with grid, diagonals and shaded hidden edges.
pub fn export_calibration(
    template: AlbumTemplate,
    settings: ExportSettings,
) -> anyhow::Result<ExportReport> {
    let report = crate::export::export_calibration(&template, &settings);
    crate::imaging::trim_heap();
    Ok(report?)
}
