//! Flutter-facing album template API. Plain data in, plain data out.

use flutter_rust_bridge::frb;

pub use crate::geometry::{Insets, RectMm};
pub use crate::layout::PageSide;
pub use crate::layout::{
    AlbumTemplate, FreePocket, PageLayout, PocketColumn, PrintOrientation, PrintSize, ResolvedSlot,
    ResolvedSpread, RightPageMode, SlotNudge, SlotSpec, VAlign,
};

/// Built-in album templates.
#[frb(sync)]
pub fn album_presets() -> Vec<AlbumTemplate> {
    crate::layout::album_presets()
}

/// Common lab print sizes (real mm).
#[frb(sync)]
pub fn standard_print_sizes() -> Vec<PrintSize> {
    PrintSize::standard()
}

/// Compute absolute pocket positions; errors describe what to fix.
#[frb(sync)]
pub fn resolve_template(template: AlbumTemplate) -> anyhow::Result<ResolvedSpread> {
    Ok(crate::layout::resolve(&template)?)
}

/// Make a page freeform with every pocket where it is and the same ids.
#[frb(sync)]
pub fn template_to_freeform(
    template: AlbumTemplate,
    side: PageSide,
) -> anyhow::Result<AlbumTemplate> {
    Ok(crate::layout::to_freeform(&template, side)?)
}

#[frb(sync)]
pub fn template_to_json(template: AlbumTemplate) -> anyhow::Result<String> {
    Ok(template.to_json()?)
}

#[frb(sync)]
pub fn template_from_json(json: String) -> anyhow::Result<AlbumTemplate> {
    Ok(AlbumTemplate::from_json(&json)?)
}
