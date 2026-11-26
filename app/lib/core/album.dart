/// Album, composition and export types from the Rust core plus Dart-side
/// copy helpers
/// (generated classes are immutable and have no copyWith).
library;

import '../src/rust/geometry.dart';
import '../src/rust/layout/model.dart';

export '../src/rust/api/export.dart';
export '../src/rust/api/layout.dart';
export '../src/rust/compose.dart';
export '../src/rust/export.dart';
export '../src/rust/export/assemble.dart';
export '../src/rust/geometry.dart';
export '../src/rust/layout/model.dart';
export '../src/rust/layout/resolve.dart';

extension AlbumTemplateCopy on AlbumTemplate {
  AlbumTemplate copyWith({
    String? name,
    PageLayout? left,
    RightPageMode? rightMode,
    double? spineGapMm,
    VAlign? vAlign,
    List<SlotNudge>? nudges,
  }) => AlbumTemplate(
    name: name ?? this.name,
    left: left ?? this.left,
    rightMode: rightMode ?? this.rightMode,
    rightCustom: rightCustom,
    spineGapMm: spineGapMm ?? this.spineGapMm,
    vAlign: vAlign ?? this.vAlign,
    nudges: nudges ?? this.nudges,
  );
}

extension PageLayoutCopy on PageLayout {
  PageLayout copyWith({
    List<PocketColumn>? columns,
    double? columnGapMm,
    double? rowGapMm,
    Insets? pocketInset,
  }) => PageLayout(
    columns: columns ?? this.columns,
    columnGapMm: columnGapMm ?? this.columnGapMm,
    rowGapMm: rowGapMm ?? this.rowGapMm,
    pocketInset: pocketInset ?? this.pocketInset,
  );
}

extension InsetsX on Insets {
  static Insets all(double v) => Insets(top: v, right: v, bottom: v, left: v);

  bool get isUniform => top == right && right == bottom && bottom == left;
}
