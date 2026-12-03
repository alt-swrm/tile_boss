import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tile_boss/core/doc_types.dart';

void main() {
  test('kind from the extension, any case', () {
    expect(kindOf('/a/b.tbalbum'), DocKind.album);
    expect(kindOf('/a/b.TBLAYOUT'), DocKind.layout);
    expect(kindOf(r'C:\a\b.json'), DocKind.json);
    expect(kindOf('/a/b.jpg'), isNull);
    expect(kindOf('tbalbum'), isNull);
    expect(kindOf('/a/.tbalbum'), isNull);
  });

  test('suggested names swap the extension', () {
    expect(suggestName(null, 'album', albumExt), 'album.tbalbum');
    expect(
      suggestName('/p/Trip.tileboss.json', 'album', albumExt),
      'Trip.tbalbum',
    );
    expect(suggestName('/p/Trip.json', 'album', albumExt), 'Trip.tbalbum');
    expect(suggestName('/p/Trip.tbalbum', 'album', albumExt), 'Trip.tbalbum');
    expect(
      suggestName('10x15 mirrored', 'x', layoutExt),
      '10x15 mirrored.tblayout',
    );
  });

  test('extension added only when the name has none', () {
    expect(ensureExt('/p/trip', albumExt), '/p/trip.tbalbum');
    expect(ensureExt('/p/trip.tbalbum', albumExt), '/p/trip.tbalbum');
    expect(ensureExt('/p/trip.json', albumExt), '/p/trip.json');
    expect(ensureExt('/p.d/trip', albumExt), '/p.d/trip.tbalbum');
    expect(ensureExt('/p/.trip', albumExt), '/p/.trip.tbalbum');
  });

  test('command line: existing documents only', () {
    final dir = Directory.systemTemp.createTempSync('tb_docs');
    addTearDown(() => dir.deleteSync(recursive: true));
    final a = File('${dir.path}/a.tbalbum')..writeAsStringSync('{}');
    File('${dir.path}/b.txt').writeAsStringSync('');
    expect(
      docsFromArgs([
        '-psn_0_123',
        a.path,
        '${dir.path}/b.txt',
        '/nope/missing.tbalbum',
      ]),
      [a.path],
    );
  });
}
