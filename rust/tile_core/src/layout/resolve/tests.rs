use super::*;
use crate::layout::album_presets;

fn close(a: f64, b: f64) -> bool {
    (a - b).abs() < 1e-9
}

fn assert_rect(r: RectMm, x: f64, y: f64, w: f64, h: f64) {
    assert!(
        close(r.x, x) && close(r.y, y) && close(r.width, w) && close(r.height, h),
        "got {r:?}, expected ({x}, {y}, {w}, {h})"
    );
}

/// The reference album: 2 portrait + 3 landscape per page, mirrored.
fn reference() -> AlbumTemplate {
    album_presets().remove(0)
}

#[test]
fn reference_album_positions() {
    // inset 2 → portrait window 98×148, landscape 148×98
    // col1 height 2*148+5 = 301, col2 3*98+2*5 = 304 → col1 centred at y=1.5
    let s = resolve(&reference()).unwrap();
    assert_eq!(s.slots.len(), 10);
    assert!(s.warnings.is_empty(), "{:?}", s.warnings);

    assert_rect(s.slot("L-c1-r1").unwrap().window, 0.0, 1.5, 98.0, 148.0);
    assert_rect(s.slot("L-c1-r2").unwrap().window, 0.0, 154.5, 98.0, 148.0);
    assert_rect(s.slot("L-c2-r1").unwrap().window, 106.0, 0.0, 148.0, 98.0);
    assert_rect(s.slot("L-c2-r3").unwrap().window, 106.0, 206.0, 148.0, 98.0);
    // right page starts after left width 254 + spine 30, landscape column first
    assert_rect(s.slot("R-c1-r1").unwrap().window, 284.0, 0.0, 148.0, 98.0);
    assert_rect(s.slot("R-c2-r2").unwrap().window, 440.0, 154.5, 98.0, 148.0);

    assert!(close(s.width_mm, 538.0));
    assert!(close(s.height_mm, 304.0));
    assert_rect(s.spine.unwrap(), 254.0, 0.0, 30.0, 304.0);
}

#[test]
fn print_is_window_plus_insets() {
    let s = resolve(&reference()).unwrap();
    let slot = s.slot("L-c2-r1").unwrap();
    assert_rect(slot.print, 104.0, -2.0, 152.0, 102.0);
    assert_eq!(slot.print_label, "10x15");
    assert_eq!(slot.orientation, PrintOrientation::Landscape);
}

#[test]
fn gaps_are_measured_between_windows() {
    let mut t = reference();
    t.left.column_gap_mm = 11.0;
    t.left.row_gap_mm = 4.5;
    t.spine_gap_mm = 42.0;
    let s = resolve(&t).unwrap();
    let w = |id: &str| s.slot(id).unwrap().window;

    assert!(close(w("L-c2-r1").x - w("L-c1-r1").right(), 11.0));
    assert!(close(w("L-c2-r2").y - w("L-c2-r1").bottom(), 4.5));
    assert!(close(w("R-c1-r1").x - w("L-c2-r1").right(), 42.0));
    // mirrored page inherits the gaps
    assert!(close(w("R-c2-r1").x - w("R-c1-r1").right(), 11.0));
}

#[test]
fn mirror_is_symmetric_about_spine() {
    let mut t = reference();
    t.left.pocket_inset = Insets {
        top: 1.0,
        right: 4.0,
        bottom: 2.0,
        left: 6.0,
    };
    let s = resolve(&t).unwrap();
    let axis = s.spine.unwrap().x + s.spine.unwrap().width / 2.0;

    let lefts: Vec<_> = s
        .slots
        .iter()
        .filter(|x| x.page == PageSide::Left)
        .collect();
    let rights: Vec<_> = s
        .slots
        .iter()
        .filter(|x| x.page == PageSide::Right)
        .collect();
    assert_eq!(lefts.len(), rights.len());

    for l in lefts {
        let mirrored_x = 2.0 * axis - l.window.right();
        let r = rights
            .iter()
            .find(|r| close(r.window.x, mirrored_x) && close(r.window.y, l.window.y))
            .unwrap_or_else(|| panic!("no mirror for {}", l.id));
        assert!(close(r.window.width, l.window.width) && close(r.window.height, l.window.height));
        // insets swap sides, so whole prints are mirror images too
        assert!(
            close(r.print.x, 2.0 * axis - l.print.right()),
            "{} vs {}",
            l.id,
            r.id
        );
        assert!(close(r.print.width, l.print.width));
    }
}

#[test]
fn same_mode_copies_without_mirroring() {
    let mut t = reference();
    t.right_mode = RightPageMode::Same;
    let s = resolve(&t).unwrap();
    assert_eq!(
        s.slot("R-c1-r1").unwrap().orientation,
        PrintOrientation::Portrait
    );
    assert_eq!(
        s.slot("R-c2-r3").unwrap().orientation,
        PrintOrientation::Landscape
    );
}

#[test]
fn single_page_has_no_spine() {
    let mut t = reference();
    t.right_mode = RightPageMode::None;
    let s = resolve(&t).unwrap();
    assert_eq!(s.slots.len(), 5);
    assert!(s.spine.is_none());
    assert!(close(s.width_mm, 254.0));
}

#[test]
fn custom_right_page() {
    let mut t = reference();
    t.right_mode = RightPageMode::Custom;
    assert_eq!(resolve(&t), Err(TemplateError::MissingCustomRight));

    t.right_custom = Some(PageLayout {
        columns: vec![PocketColumn::repeat(
            1,
            SlotSpec::new(
                PrintSize::new("13x18", 127.0, 178.0),
                PrintOrientation::Portrait,
            ),
        )],
        ..t.left.clone()
    });
    let s = resolve(&t).unwrap();
    let r = s.slot("R-c1-r1").unwrap();
    assert_eq!(r.print_label, "13x18");
    assert!(close(r.window.height, 174.0));
    assert!(s.slot("R-c1-r2").is_none());
}

#[test]
fn v_align_positions_shorter_column() {
    // col1 is 3 mm shorter than col2
    let y_of = |a: VAlign| {
        let mut t = reference();
        t.v_align = a;
        resolve(&t).unwrap().slot("L-c1-r1").unwrap().window.y
    };
    assert!(close(y_of(VAlign::Top), 0.0));
    assert!(close(y_of(VAlign::Center), 1.5));
    assert!(close(y_of(VAlign::Bottom), 3.0));
}

#[test]
fn slots_of_different_width_are_centred_in_column() {
    let mut t = reference();
    t.right_mode = RightPageMode::None;
    t.left.columns = vec![PocketColumn {
        slots: vec![
            SlotSpec::new(PrintSize::standard_10x15(), PrintOrientation::Landscape),
            SlotSpec::new(PrintSize::standard_10x15(), PrintOrientation::Portrait),
        ],
    }];
    let s = resolve(&t).unwrap();
    assert!(close(s.slot("L-c1-r2").unwrap().window.x, 25.0)); // (148-98)/2
}

#[test]
fn per_slot_inset_override() {
    let mut t = reference();
    t.left.columns[0].slots[0].inset_override = Some(Insets::all(5.0));
    let s = resolve(&t).unwrap();
    let slot = s.slot("L-c1-r1").unwrap();
    assert!(close(slot.window.width, 92.0));
    assert!(close(slot.print.width, 102.0));
}

#[test]
fn nudges_move_window_and_print() {
    let mut t = reference();
    let before = resolve(&t).unwrap();
    t.nudges.push(SlotNudge {
        slot_id: "R-c1-r2".into(),
        dx_mm: 1.5,
        dy_mm: -0.5,
    });
    let after = resolve(&t).unwrap();

    let b = before.slot("R-c1-r2").unwrap();
    let a = after.slot("R-c1-r2").unwrap();
    assert!(close(a.window.x - b.window.x, 1.5));
    assert!(close(a.window.y - b.window.y, -0.5));
    assert!(close(a.print.x - b.print.x, 1.5));
}

#[test]
fn nudge_outside_bounds_renormalises_origin() {
    let mut t = reference();
    t.nudges.push(SlotNudge {
        slot_id: "L-c2-r1".into(),
        dx_mm: 0.0,
        dy_mm: -3.0,
    });
    let s = resolve(&t).unwrap();
    assert!(close(s.slot("L-c2-r1").unwrap().window.y, 0.0));
    assert!(close(s.height_mm, 307.0));
}

#[test]
fn unknown_nudge_is_an_error() {
    let mut t = reference();
    t.nudges.push(SlotNudge {
        slot_id: "L-c9-r9".into(),
        dx_mm: 1.0,
        dy_mm: 0.0,
    });
    assert_eq!(
        resolve(&t),
        Err(TemplateError::UnknownNudge {
            slot: "L-c9-r9".into()
        })
    );
}

#[test]
fn overlapping_prints_warn_but_resolve() {
    let mut t = reference();
    t.left.row_gap_mm = 1.0; // insets 2+2 > 1 mm gap
    let s = resolve(&t).unwrap();
    assert!(s
        .warnings
        .iter()
        .any(|w| w.contains("L-c1-r1") && w.contains("L-c1-r2")));
}

#[test]
fn overlapping_windows_are_an_error() {
    let mut t = reference();
    t.nudges.push(SlotNudge {
        slot_id: "L-c1-r1".into(),
        dx_mm: 20.0,
        dy_mm: 0.0,
    });
    assert!(matches!(
        resolve(&t),
        Err(TemplateError::WindowOverlap { .. })
    ));
}

#[test]
fn validation_errors() {
    let mut t = reference();
    t.left.columns.clear();
    assert_eq!(resolve(&t), Err(TemplateError::NoColumns { page: "left" }));

    let mut t = reference();
    t.left.columns[1].slots.clear();
    assert_eq!(
        resolve(&t),
        Err(TemplateError::EmptyColumn {
            page: "left",
            column: 2
        })
    );

    let mut t = reference();
    t.left.row_gap_mm = -1.0;
    assert!(matches!(
        resolve(&t),
        Err(TemplateError::InvalidMeasure { .. })
    ));

    let mut t = reference();
    t.spine_gap_mm = f64::NAN;
    assert!(matches!(
        resolve(&t),
        Err(TemplateError::InvalidMeasure { .. })
    ));

    let mut t = reference();
    t.left.pocket_inset = Insets::all(60.0);
    assert!(matches!(
        resolve(&t),
        Err(TemplateError::InsetTooLarge { .. })
    ));

    let mut t = reference();
    t.left.columns[0].slots[0].print.short_mm = 0.0;
    assert!(matches!(
        resolve(&t),
        Err(TemplateError::InvalidPrint { .. })
    ));
}

#[test]
fn json_roundtrip() {
    for t in album_presets() {
        let json = t.to_json().unwrap();
        assert_eq!(AlbumTemplate::from_json(&json).unwrap(), t);
    }
}

#[test]
fn all_presets_resolve_cleanly() {
    for t in album_presets() {
        let s = resolve(&t).unwrap_or_else(|e| panic!("{}: {e}", t.name));
        assert!(s.warnings.is_empty(), "{}: {:?}", t.name, s.warnings);
    }
}
