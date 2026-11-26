use super::*;
use crate::layout::{album_presets, resolve};

fn close(a: f64, b: f64) -> bool {
    (a - b).abs() < 1e-9
}

fn reference() -> ResolvedSpread {
    resolve(&album_presets().remove(0)).unwrap()
}

fn all_ids(s: &ResolvedSpread) -> Vec<String> {
    s.slots.iter().map(|s| s.id.clone()).collect()
}

#[test]
fn placement_round_trips_with_rotation() {
    let p = Placement {
        center_x_mm: 120.0,
        center_y_mm: -30.0,
        mm_per_px: 0.07,
        rotation_deg: 37.0,
    };
    for (u, v) in [(0.0, 0.0), (4000.0, 3000.0), (123.4, 2999.9)] {
        let (x, y) = p.source_to_mm(4000.0, 3000.0, u, v);
        let (u2, v2) = p.mm_to_source(4000.0, 3000.0, x, y);
        assert!((u - u2).abs() < 1e-6 && (v - v2).abs() < 1e-6);
    }
}

#[test]
fn rotation_is_clockwise_on_screen() {
    // 90° clockwise: the image's top-left corner ends up top-right.
    let p = Placement {
        center_x_mm: 0.0,
        center_y_mm: 0.0,
        mm_per_px: 1.0,
        rotation_deg: 90.0,
    };
    let (x, y) = p.source_to_mm(4.0, 2.0, 0.0, 0.0);
    assert!(close(x, 1.0) && close(y, -2.0), "({x}, {y})");
}

#[test]
fn window_mode_uses_spread_coordinates() {
    let s = reference();
    let m = tile_mappings(&s, &all_ids(&s), GapMode::Window);
    assert_eq!(m.len(), 10);
    for t in &m {
        let slot = s.slot(&t.slot_id).unwrap();
        assert_eq!(t.window_image, slot.window);
        assert_eq!(t.print_image, slot.print);
    }
}

#[test]
fn split_mode_squeezes_gaps() {
    let s = reference();
    // One landscape column on the left page: three windows, two 5 mm row gaps.
    let ids: Vec<String> = ["L-c2-r1", "L-c2-r2", "L-c2-r3"].map(String::from).to_vec();
    let m = tile_mappings(&s, &ids, GapMode::Split);
    assert!(close(m[0].window_image.bottom(), m[1].window_image.y));
    assert!(close(m[1].window_image.bottom(), m[2].window_image.y));
    // insets survive the squeeze
    assert!(close(m[1].print_image.y, m[1].window_image.y - 2.0));
    // spread position is untouched
    assert_eq!(m[1].window_spread, s.slot("L-c2-r2").unwrap().window);
}

#[test]
fn split_mode_squeezes_spine_too() {
    let s = reference();
    let ids: Vec<String> = ["L-c2-r1", "R-c1-r1"].map(String::from).to_vec();
    let m = tile_mappings(&s, &ids, GapMode::Split);
    assert!(close(m[0].window_image.right(), m[1].window_image.x));
}

#[test]
fn unknown_ids_are_skipped() {
    let s = reference();
    let m = tile_mappings(
        &s,
        &["nope".to_string(), "L-c1-r1".to_string()],
        GapMode::Window,
    );
    assert_eq!(m.len(), 1);
}

#[test]
fn auto_placement_covers_all_prints() {
    let s = reference();
    let m = tile_mappings(&s, &all_ids(&s), GapMode::Window);
    // 3:2 photo over a much wider spread → width decides the scale
    let p = auto_placement(&m, 6000, 4000).unwrap();
    let b = prints_bounds(&m).unwrap();
    assert!(close(p.mm_per_px, b.width / 6000.0));
    assert!(close(p.center_x_mm, b.x + b.width / 2.0));
    assert!(uncovered_windows(&m, &p, 6000, 4000).is_empty());
    assert!((p.effective_dpi() - 25.4 * 6000.0 / b.width).abs() < 1e-9);
}

#[test]
fn zoomed_out_photo_leaves_windows_uncovered() {
    let s = reference();
    let m = tile_mappings(&s, &all_ids(&s), GapMode::Window);
    let mut p = auto_placement(&m, 6000, 4000).unwrap();
    p.mm_per_px *= 0.8;
    let uncovered = uncovered_windows(&m, &p, 6000, 4000);
    assert!(uncovered.contains(&"L-c1-r1".to_string()));
    assert!(uncovered.contains(&"R-c2-r2".to_string()));
    assert!(!uncovered.contains(&"L-c2-r2".to_string()), "{uncovered:?}");
}

#[test]
fn gaps_merges_overlapping_spans() {
    let g = gaps([(0.0, 10.0), (5.0, 12.0), (20.0, 30.0), (31.0, 40.0)].into_iter());
    assert_eq!(g, vec![(12.0, 20.0), (30.0, 31.0)]);
}

#[test]
fn inspect_group_auto_fits_or_keeps_placement() {
    let s = reference();
    let ids = all_ids(&s);
    let auto = inspect_group(&s, &ids, GapMode::Window, None, 6000, 4000).unwrap();
    assert!(auto.uncovered.is_empty());
    assert_eq!(auto.mappings.len(), 10);

    let mut zoomed = auto.placement;
    zoomed.mm_per_px *= 0.5;
    let kept = inspect_group(&s, &ids, GapMode::Window, Some(zoomed), 6000, 4000).unwrap();
    assert_eq!(kept.placement, zoomed);
    assert!((kept.effective_dpi - 2.0 * auto.effective_dpi).abs() < 1e-9);
    assert!(!kept.uncovered.is_empty());

    assert!(inspect_group(&s, &[], GapMode::Window, None, 6000, 4000).is_none());
}

#[test]
fn project_json_round_trip() {
    let p = Project {
        template: album_presets().remove(0),
        spreads: vec![
            SpreadPlan {
                groups: vec![ImageGroup {
                    image_path: "/photos/a.jpg".into(),
                    slot_ids: vec!["L-c1-r1".into()],
                    placement: Some(Placement {
                        center_x_mm: 1.0,
                        center_y_mm: 2.0,
                        mm_per_px: 0.1,
                        rotation_deg: 5.0,
                    }),
                    mode: GapMode::Split,
                }],
            },
            SpreadPlan::default(),
        ],
    };
    assert_eq!(Project::from_json(&p.to_json().unwrap()).unwrap(), p);
}
