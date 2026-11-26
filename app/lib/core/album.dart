/// Album, composition and export types from the Rust core plus Dart-side
/// copy helpers (generated classes are immutable and have no copyWith).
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

const _unset = Object();

extension AlbumTemplateCopy on AlbumTemplate {
  AlbumTemplate copyWith({
    String? name,
    PageLayout? left,
    RightPageMode? rightMode,
    Object? rightCustom = _unset,
    double? spineGapMm,
    VAlign? vAlign,
    List<SlotNudge>? nudges,
  }) => AlbumTemplate(
    name: name ?? this.name,
    left: left ?? this.left,
    rightMode: rightMode ?? this.rightMode,
    rightCustom: identical(rightCustom, _unset)
        ? this.rightCustom
        : rightCustom as PageLayout?,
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

extension SlotSpecCopy on SlotSpec {
  SlotSpec copyWith({
    PrintSize? print,
    PrintOrientation? orientation,
    Object? insetOverride = _unset,
  }) => SlotSpec(
    print: print ?? this.print,
    orientation: orientation ?? this.orientation,
    insetOverride: identical(insetOverride, _unset)
        ? this.insetOverride
        : insetOverride as Insets?,
  );
}

extension InsetsX on Insets {
  static Insets all(double v) => Insets(top: v, right: v, bottom: v, left: v);

  bool get isUniform => top == right && right == bottom && bottom == left;

  Insets copyWith({double? top, double? right, double? bottom, double? left}) =>
      Insets(
        top: top ?? this.top,
        right: right ?? this.right,
        bottom: bottom ?? this.bottom,
        left: left ?? this.left,
      );

  /// Left and right swapped (for mirrored pages).
  Insets get mirrored =>
      Insets(top: top, right: left, bottom: bottom, left: right);
}

extension PrintSizeX on PrintSize {
  /// e.g. `10x15 (102×152)`.
  String get description => '$label (${_mm(shortMm)}×${_mm(longMm)})';

  static String _mm(double v) =>
      v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(1);
}
