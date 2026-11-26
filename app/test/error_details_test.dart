import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tile_boss/core/widgets/error_details.dart';

void main() {
  testWidgets('shows a summary, expands to details and copies a report', (
    tester,
  ) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String;
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );

    const error =
        'AnyhowException(/x/broken.jpg: cannot decode image: unsupported format\n'
        '\nStack backtrace:\n   0: tile_core::browse::thumbnail\n   1: frb_generated::wire)';
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: ErrorDetails(
            title: 'Cannot decode photo',
            error: error,
            subject: '/x/broken.jpg',
          ),
        ),
      ),
    );
    expect(find.text('Cannot decode photo'), findsOneWidget);
    expect(
      find.text('/x/broken.jpg: cannot decode image: unsupported format'),
      findsOneWidget,
    );
    expect(find.textContaining('Stack backtrace'), findsNothing);

    await tester.tap(find.byKey(const Key('expand-error')));
    await tester.pump();
    expect(find.textContaining('tile_core::browse::thumbnail'), findsOneWidget);

    await tester.tap(find.byKey(const Key('copy-error')));
    await tester.pump();
    expect(copied, contains('Tile Boss (core v'));
    expect(copied, contains('Cannot decode photo\n/x/broken.jpg'));
    expect(copied, contains('tile_core::browse::thumbnail'));
    expect(find.byIcon(Icons.check), findsOneWidget); // "copied" feedback
    await tester.pump(const Duration(seconds: 3));
    expect(find.byIcon(Icons.check), findsNothing);
  });
}
