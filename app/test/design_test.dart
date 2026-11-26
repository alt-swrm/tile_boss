import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tile_boss/core/debug.dart';
import 'package:tile_boss/core/settings.dart';
import 'package:tile_boss/core/theme/app_theme.dart';
import 'package:tile_boss/core/widgets/fade_indexed_stack.dart';
import 'package:tile_boss/core/widgets/gradient_background.dart';

class _Counter extends StatefulWidget {
  const _Counter(this.label);

  final String label;

  @override
  State<_Counter> createState() => _CounterState();
}

class _CounterState extends State<_Counter> {
  int n = 0;

  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: () => setState(() => n++),
    child: Text('${widget.label} $n'),
  );
}

void main() {
  tearDown(() => debugAnimateBackground = true);

  // Saved settings are not readable here (no app data dir in unit tests),
  // so every setting starts at its default.
  late ProviderContainer container;
  setUp(() => container = ProviderContainer());
  tearDown(() => container.dispose());

  Widget bg({bool reduceMotion = false}) => UncontrolledProviderScope(
    container: container,
    child: MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(disableAnimations: reduceMotion),
        child: const GradientBackground(child: SizedBox.expand()),
      ),
    ),
  );

  testWidgets(
    'mesh background drifts at a low frame rate, but not when turned off, '
    'with reduced motion or in tests',
    (tester) async {
      bool drifting() =>
          (tester.state(find.byType(GradientBackground)) as dynamic).drifting
              as bool;
      var paints = 0;
      CustomPainter painter() => tester
          .widget<CustomPaint>(find.byKey(const Key('mesh-background')))
          .painter!;

      await tester.pumpWidget(bg());
      expect(drifting(), isTrue);
      painter().addListener(() => paints++);
      // A second of drift repaints about updatesPerSecond times, not at the
      // display refresh rate.
      for (var i = 0; i < 100; i++) {
        await tester.pump(const Duration(milliseconds: 10));
      }
      expect(
        paints,
        inInclusiveRange(
          GradientBackground.updatesPerSecond - 2,
          GradientBackground.updatesPerSecond + 2,
        ),
      );
      // Between drift updates nothing asks for a frame.
      expect(tester.hasRunningAnimations, isFalse);

      // The Settings switch stops and restarts it in place.
      container.read(animateBackgroundProvider.notifier).set(false);
      await tester.pump();
      expect(drifting(), isFalse);
      container.read(animateBackgroundProvider.notifier).set(true);
      await tester.pump();
      expect(drifting(), isTrue);

      await tester.pumpWidget(bg(reduceMotion: true));
      await tester.pump();
      expect(drifting(), isFalse);

      debugAnimateBackground = false;
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(bg());
      await tester.pump();
      expect(drifting(), isFalse);
    },
  );

  testWidgets('fade stack keeps tab state and hides inactive tabs', (
    tester,
  ) async {
    var index = 0;
    late StateSetter set;
    await tester.pumpWidget(
      MaterialApp(
        home: StatefulBuilder(
          builder: (context, s) {
            set = s;
            return FadeIndexedStack(
              index: index,
              children: const [_Counter('a'), _Counter('b')],
            );
          },
        ),
      ),
    );
    await tester.tap(find.text('a 0'));
    await tester.pump();
    expect(find.text('a 1'), findsOneWidget);
    expect(find.text('b 0'), findsNothing); // offstage

    set(() => index = 1);
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('a 1'), findsOneWidget); // still fading out
    await tester.pumpAndSettle();
    expect(find.text('a 1'), findsNothing);
    expect(find.text('b 0'), findsOneWidget);

    set(() => index = 0);
    await tester.pumpAndSettle();
    expect(find.text('a 1'), findsOneWidget); // state survived the switch
  });

  test('themes use Onest and stay transparent over the mesh', () {
    for (final t in [AppTheme.light(), AppTheme.dark()]) {
      expect(t.textTheme.bodyMedium!.fontFamily, 'Onest');
      expect(t.textTheme.headlineMedium!.fontWeight, FontWeight.w300);
      expect(t.scaffoldBackgroundColor, Colors.transparent);
    }
    expect(AppTheme.dark().brightness, Brightness.dark);
  });
}
