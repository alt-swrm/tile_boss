# Tile Boss — Plan

Cut one or more photos into separate print files that, placed in a slip-in
photo album, read as one continuous picture across slots, gaps and the spine.

## Decisions

| Topic | Decision |
|---|---|
| Output | Separate tile files per slot, sent to a photo lab |
| Gap mode | **Window** (image continues "behind" gaps; pixels under gaps discarded) — Split kept as an option |
| Platforms | Linux first, macOS (personal, Intel MacBook) second, Android third, Windows later |
| Photos | Multiple photos per spread, each spanning any group of slots |
| Stack | Flutter UI + Rust core via flutter_rust_bridge v2 (cargokit) |

## 1. Domain model

The **spread** (two facing pages) is the unit of design, because an image may
span the spine.

### Key insight
Only the **visible windows** matter for continuity. Page margins, album size,
etc. are irrelevant — we need the position of every visible window in one
spread coordinate system (mm), plus each slot's print size.

```
AlbumTemplate {
  name
  spine_gap_mm            // between adjacent windows of left & right page (wider)
  left:  PageLayout
  right: PageLayout | Mirror(left) | Same(left)
}

PageLayout {
  columns: [Column]       // column-builder (covers most pocket albums)
  column_gap_mm           // vertical strip between columns
  row_gap_mm              // stitching between stacked pockets
  v_align: top|center|bottom   // columns with different stack heights
}

Column { slots: [SlotSpec{ print: 10x15|15x10|13x18|..., orientation }] }

Slot (resolved) {
  id                      // e.g. L-c1-r2
  window: Rect mm         // visible area in spread coords
  print:  Size mm         // physical print (lab real size, e.g. 102x152)
  insets: {t,r,b,l} mm    // print hidden under pocket edges/stitching
  nudge:  {dx,dy} mm      // per-slot real-world correction
}
```

Rule of thumb enforced by validation: a visible gap must be at least the sum
of the hidden edges on both sides of it, otherwise the prints would physically
overlap (reported as a warning).

Dart-facing type names avoid Flutter clashes: `RectMm`, `PocketColumn`,
`PrintOrientation`.

Builder resolves columns → absolute `Slot` rects. A freeform editor can then
nudge or add slots for albums that don't fit the column model.

Example (the reference album): left page = col1: 2× portrait 10x15,
col2: 3× landscape 15x10; right page = Mirror.

### Compositions
```
Spread { template_ref, groups: [ImageGroup] }
ImageGroup {
  image: path
  slot_ids: [..]          // which slots this photo covers (1..all)
  transform: { scale, offset_mm, rotation }   // photo placed in spread mm space
}
Project { album_template, spreads: [Spread], export_settings }
```
Each slot belongs to at most one group; unassigned slots are left empty.

## 2. Geometry (Rust, fully unit-tested)

- Source image is placed in spread mm space via the group's transform.
- **Window mode**: tile pixels = source region under `window ⊕ insets`
  (the print rect). Hidden insets naturally contain the real neighbouring
  pixels, so lab trimming / pocket overlap never shows a seam.
- **Split mode**: windows are packed together without gaps, then mapped.
- Effective DPI per group = source px / (group extent mm / 25.4);
  warn < 200 DPI, error < 120 DPI.
- Tests: lines crossing gaps/spine stay collinear; mirror symmetry;
  stacked columns with different heights align per `v_align`.

## 3. Rust core (`rust/tile_core`)

| Module | Responsibility | Crates |
|---|---|---|
| `layout` | template model, column builder, mirror, validation, JSON (serde) | serde |
| `geometry` | mm ↔ px mapping, window/split, DPI | glam |
| `image` | decode, EXIF orientation, ICC passthrough, preview proxy | image, zune-jpeg, kamadak-exif, fast_image_resize |
| `export` | crop + resample per slot, JPEG/PNG/TIFF with DPI metadata, parallel | rayon, jpeg-encoder |
| `api` | FRB surface, opaque image handles, progress streams | flutter_rust_bridge |

```rust
fn open_image(path: String) -> Result<ImageHandle>;            // decode once, keep in Rust
fn preview(h: &ImageHandle, max_side: u32) -> PreviewImage;     // ~2048px RGBA for Flutter
fn resolve_template(t: AlbumTemplate) -> ResolvedSpread;        // slots in spread mm
fn tile_mappings(s: &ResolvedSpread, g: &ImageGroup, mode: GapMode) -> Vec<TileMapping>;
fn export_project(p: Project, out_dir: String, sink: StreamSink<Progress>) -> Result<ExportReport>;
fn calibration_sheet(t: AlbumTemplate, out_dir: String) -> Result<Vec<String>>;
```

Flutter never touches full-res pixels (opened photos are kept at preview
size; only export decodes full size, a few photos at a time); interactive
pan/zoom is GPU-rendered
from the preview proxy using the same mapping math (mirrored in Dart from
`TileMapping`, or fetched on gesture end).

### HEIC / AVIF

Decoding sits behind `imaging::heif` (`load`, `dimensions`, `thumbnail`).
`load`, `browse::thumbnail` and `browse::image_info` branch on the sniffed
`FileKind`, never on the extension.

- **HEIC: `heifer`** (pure safe Rust, HEVC decoder included). There's no
  native library, so the same build works on Linux, Windows, macOS and
  Android. Use `decode_srgb_rgba8` (iPhone photos are Display P3), falling
  back to the raw values when the colour space can't be converted (PQ/HLG).
  irot/imir/clap are applied by heifer; EXIF orientation is ignored for
  HEIF, as the spec says and as libheif does. Thumbnails use the embedded
  `thmb` item when it's big enough and has the same orientation as the
  primary image.
  The crate is young (first published 2026-10). If it fails on real photos,
  `libheif-rs` (+ libde265) is the drop-in fallback behind the same module.
- **AVIF: later.** Still shown as "not supported yet". Candidates: `image`'s
  `avif-native` (dav1d, a C library) or `avif-parse` + `rav1d` (Rust).
- **Windows / macOS:** nothing to bundle for HEIC. The file picker
  lists `.heic/.heif/.hif`. If AVIF uses dav1d, it needs bundling there
  (vcpkg on Windows, a dylib in the .app on macOS); macOS could use ImageIO
  for AVIF instead (13+). Windows' own WIC decoder isn't an option for
  either format: it needs paid/optional Store codecs.
- **Android:** heifer as is. The platform `ImageDecoder` (HEIF API 28+,
  AVIF API 31+) is an option for AVIF on Android.
- **Patents:** shipping an HEVC decoder (heifer or libde265) is a
  licensing question for store releases. Check before publishing.

## 4. Export (lab-oriented)

```
out/<project>/
  10x15/  s01_L_c1_r1.jpg  s01_L_c1_r2.jpg  ...
  15x10/  s01_L_c2_r1.jpg  ...
  assembly/ s01.png        // spread map: which file goes in which pocket
  report.json              // sizes, DPI, warnings
```
- Grouped by print size → easy lab ordering.
- Lab presets with real mm (10x15 = 102×152, 13x18 = 127×178, …), DPI 300.
- Optional per-file label in filename only (no marks on the photo).
- **Calibration sheet**: exports one test tile set with a thin grid + diagonal
  lines across the whole spread. Print cheaply, slot in, check alignment,
  adjust gaps/insets/nudges.

## 5. UI

Style: pastel mesh gradient background, frosted-glass cards (BackdropFilter),
24–28px radii, soft shadows, Onest/Manrope (Cyrillic), light + dark.

Screens:
1. **Home** — projects + album templates (glass cards).
2. **Album template editor** — schematic spread; measurement form with diagram
   (column gap, row gap, spine gap, pocket insets); column builder (add column,
   add slot, toggle portrait/landscape); mirror toggle; per-slot nudge.
3. **Spread editor** — canvas showing the spread with album-coloured gaps over
   the photo(s); select slots → "assign photo"; pan/zoom/rotate per group;
   DPI badge per group; spread navigator strip at bottom.
4. **Export** — format, DPI, lab preset, progress, open folder / share.

Desktop: side panel; phone: bottom sheet with tabs.

## 6. Repo layout

```
tile_boss/
  app/            Flutter (lib/core/theme, lib/features/{projects,template,editor,export})
  rust/tile_core/ Rust crate
  PLAN.md
```
State: Riverpod. Persistence: project + template JSON in app documents dir.

## 7. Milestones

1. ✅ **Skeleton (Linux)** — Flutter app, Rust crate, FRB bridge, open image → preview.
2. ✅ **Template model** — column builder, mirror, spine gap, insets, JSON, tests.
3. ✅ **Geometry + export** — window/split mapping, Lanczos + bicubic tile
   renderer, parallel export to folders with DPI metadata, report,
   calibration sheet; Print tab (single photo over all pockets, auto fit).
4. ✅ **Spread editor** — pocket selection, multi-photo groups, drag/scroll/
   pinch/rotate placement, zoom & rotation sliders, multiple spreads, undo/redo,
   project save/load (JSON), shared Rust image cache, assembled preview built
   from exported files + `assembly/*.png` maps (also for calibration).
5. ✅ **Template editor UI** — columns/pockets editor (add, remove, reorder,
   orientation, print size incl. custom), right page None/Same/Mirror/Custom
   (custom edited separately), slider + exact mm fields, per-side hidden edge,
   per-pocket hidden-edge override and nudges, template library (saved in app
   support dir) with import/export.
6. ✅ **Design pass** — bundled Onest (static weights), drifting pastel mesh
   background (throttled repaint, still with reduced motion), refined glass,
   full Material theme for light/dark, theme toggle (system/light/dark),
   persisted settings (theme, export), adaptive rail/bottom bar, fading tab
   switches, animated panels, tile logo, window title.
   ✅ *Extra:* built-in photo browser (thumbnails via DCT-scaled JPEG
   decode, preview pane with print DPI, places, multi-select) and a Settings
   page (gear in the rail) to choose it vs the system dialog.
7. **macOS** — personal use on one Intel MacBook (x86_64 only, no universal
   binary). Built on that Mac (Xcode can't run on Linux), driven over SSH.
   - *Setup:* Xcode + CocoaPods (cargokit builds Rust via the podspec),
     Flutter 3.47.7, rustup `x86_64-apple-darwin`; Remote Login on, repo
     pushed to the Mac over SSH.
   - *Scaffold:* `flutter create --platforms=macos .`, bundle id
     `dev.tileboss.tile_boss`, min window size in `MainFlutterWindow.swift`.
   - *No App Sandbox:* the built-in browser reads any folder from Rust and
     projects store plain photo paths; both break under the sandbox. Keep
     TCC purpose strings in `Info.plist` (Desktop/Documents/Downloads,
     removable and network volumes).
   - *Code:* `user_places()` for macOS (~/Pictures, ~/Desktop, ~/Downloads,
     `/Volumes` minus the boot volume); hide `._*`/`.DS_Store`; shortcuts on
     Cmd (undo/redo/select all), Backspace deletes in the spread editor,
     browser "up" on Cmd+↑; `PlatformMenuBar` (app, Edit undo/redo, Window).
   - *Checks:* `cargo clippy --target x86_64-apple-darwin` from Linux;
     `tool/test_all.sh` Darwin branch (no xvfb, `-d macos`); frame cost of
     mesh + glass blur on the Intel GPU / Retina (`TB_FRAME_LOG=1`); `.heic`
     in the system picker.
   - *Release:* `flutter build macos`, ad-hoc signed, copy the `.app` to
     /Applications. Built on the Mac itself, so no quarantine; no Developer ID,
     notarization or dmg. A copy built elsewhere needs
     `xattr -dr com.apple.quarantine` or "Open Anyway".
   - ✅ *Done from Linux (2026-11-27):* scaffold (`Tile Boss.app`,
     `dev.tileboss.tile-boss`: bundle ids can't contain `_`), no sandbox +
     purpose strings, `ARCHS = x86_64` in Release, window size, places,
     `PlatformKeys` (Cmd/Backspace/Cmd+↑) + `PlatformMenuBar`, icon
     (`tool/mac/make_icon.py`), macOS clippy step in `tool/test_all.sh`.
     Built on GitHub Actions (`.github/workflows/macos.yml`, tests pass there).
   - *Rendering:* Skia (`FLTEnableImpeller` = false in `Info.plist`). On the
     Intel MacBook Impeller lagged everywhere (tabs, resize, dragging), and
     turning off the background animation or glass blur didn't help; Skia
     is smooth with both on (confirmed on the MacBook, 2026-11-27).
8. **Android** — cargokit ABIs, photo picker, MediaStore save/share, memory limits.
9. **Extras** — ✅ Split mode UI (Window/Split per group in the Spreads panel), ✅ freeform pockets (per page: "Convert to freeform" keeps every pocket and id; drag with snapping to edges and gaps, Alt places freely; add/duplicate/delete; Mirror/Same follow; "Back to columns"), ✅ HEIC (heifer; AVIF later), Windows.

## 10. Backported from the native rewrite (2026-12-03)

`tile_boss_native_ui` (Rust + GTK/AppKit/Win32) went further in places; ported back:

- Export plans from header sizes, then decodes `photos_at_once` photos at a
  time (Settings → Performance, default 2) instead of every photo at once.
- Photos open at preview size (2048 px, JPEG DCT scaling); the full-size
  image cache is gone.
- Linux: fixed glibc mmap threshold + `malloc_trim` after open/close/export,
  so freed photo memory goes back to the system.
- `.tbalbum` / `.tblayout` file types: dialogs (older `.json` as a second
  filter), command-line arguments, Finder (Info.plist document types +
  `tile_boss/files` channel), MIME types in the AppImage.
- The project remembers its file: Save writes it, Save As asks; unsaved
  changes are shown in the header; New Project asks before discarding them.
- Shortcuts on Linux (Ctrl+O/N/S, Shift variants, Ctrl+, Ctrl+Q), Ctrl+A
  selects all pockets, Shift+scroll rotates, F1 / Ctrl+? lists shortcuts.
- Result viewer assembles only the spread shown; maps are saved one at a time.

Not ported (Windows only, no Windows build here yet): Known Folders and drive
letters in the browser's places, hidden/system file attributes.

