use serde::{Deserialize, Serialize};

use crate::geometry::Insets;

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
pub enum PrintOrientation {
    Portrait,
    Landscape,
}

/// A physical print size, described by its short and long side in mm
/// (labs print "10x15" as 102×152 mm).
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct PrintSize {
    pub label: String,
    pub short_mm: f64,
    pub long_mm: f64,
}

impl PrintSize {
    pub fn new(label: &str, short_mm: f64, long_mm: f64) -> Self {
        Self {
            label: label.to_string(),
            short_mm,
            long_mm,
        }
    }

    /// (width, height) in mm for the given orientation.
    pub fn oriented(&self, o: PrintOrientation) -> (f64, f64) {
        match o {
            PrintOrientation::Portrait => (self.short_mm, self.long_mm),
            PrintOrientation::Landscape => (self.long_mm, self.short_mm),
        }
    }

    /// Common lab sizes with their real dimensions.
    pub fn standard() -> Vec<PrintSize> {
        vec![
            Self::new("9x13", 89.0, 127.0),
            Self::new("10x15", 102.0, 152.0),
            Self::new("13x18", 127.0, 178.0),
            Self::new("15x20", 152.0, 203.0),
            Self::new("15x21", 152.0, 216.0),
            Self::new("20x30", 203.0, 305.0),
        ]
    }

    pub fn standard_10x15() -> Self {
        Self::new("10x15", 102.0, 152.0)
    }
}

/// One pocket in a column.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct SlotSpec {
    pub print: PrintSize,
    pub orientation: PrintOrientation,
    /// Overrides the page's `pocket_inset` for this slot.
    pub inset_override: Option<Insets>,
}

impl SlotSpec {
    pub fn new(print: PrintSize, orientation: PrintOrientation) -> Self {
        Self {
            print,
            orientation,
            inset_override: None,
        }
    }
}

/// A vertical stack of pockets.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct PocketColumn {
    pub slots: Vec<SlotSpec>,
}

impl PocketColumn {
    pub fn repeat(count: usize, slot: SlotSpec) -> Self {
        Self {
            slots: vec![slot; count],
        }
    }
}

/// One album page, built from columns left to right.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct PageLayout {
    pub columns: Vec<PocketColumn>,
    /// Gap between the visible windows of neighbouring columns.
    pub column_gap_mm: f64,
    /// Gap between the visible windows of stacked pockets (stitching).
    pub row_gap_mm: f64,
    /// How much of each print edge the pocket hides.
    pub pocket_inset: Insets,
}

impl PageLayout {
    /// Columns in reverse order with left/right insets swapped.
    pub fn mirrored(&self) -> Self {
        Self {
            columns: self
                .columns
                .iter()
                .rev()
                .map(|c| PocketColumn {
                    slots: c
                        .slots
                        .iter()
                        .map(|s| SlotSpec {
                            inset_override: s.inset_override.map(|i| i.mirrored()),
                            ..s.clone()
                        })
                        .collect(),
                })
                .collect(),
            pocket_inset: self.pocket_inset.mirrored(),
            ..self.clone()
        }
    }
}

/// How the right-hand page is derived.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
pub enum RightPageMode {
    /// Single-page template.
    None,
    /// Identical copy of the left page.
    Same,
    /// Left page mirrored around the spine.
    Mirror,
    /// Use `AlbumTemplate::right_custom`.
    Custom,
}

/// Vertical alignment of columns with different heights.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
pub enum VAlign {
    Top,
    Center,
    Bottom,
}

/// Real-world correction for one slot (moves window and print together).
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct SlotNudge {
    pub slot_id: String,
    pub dx_mm: f64,
    pub dy_mm: f64,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct AlbumTemplate {
    pub name: String,
    pub left: PageLayout,
    pub right_mode: RightPageMode,
    pub right_custom: Option<PageLayout>,
    /// Gap between the facing visible windows of the left and right page.
    pub spine_gap_mm: f64,
    pub v_align: VAlign,
    pub nudges: Vec<SlotNudge>,
}

impl AlbumTemplate {
    /// The effective right page, if any.
    pub fn right_page(&self) -> Option<PageLayout> {
        match self.right_mode {
            RightPageMode::None => None,
            RightPageMode::Same => Some(self.left.clone()),
            RightPageMode::Mirror => Some(self.left.mirrored()),
            RightPageMode::Custom => self.right_custom.clone(),
        }
    }

    pub fn to_json(&self) -> serde_json::Result<String> {
        serde_json::to_string_pretty(self)
    }

    pub fn from_json(json: &str) -> serde_json::Result<Self> {
        serde_json::from_str(json)
    }
}
