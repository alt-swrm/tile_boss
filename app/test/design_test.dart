import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tile_boss/core/debug.dart';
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

  Widget bg({bool reduceMotion = false}) => MaterialApp(
    home: MediaQuery(
      data: MediaQueryData(disableAnimations: reduceMotion),
      child: const GradientBackground(child: SizedBox.expand()),
    ),
  );

  testWidgets(
    'mesh background drifts, but not with reduced motion or in tests',
    (tester) async {
      await tester.pumpWidget(bg());
      await tester.pump(const Duration(seconds: 1));
      expect(tester.hasRunningAnimations, isTrue);

      await tester.pumpWidget(bg(reduceMotion: true));
      await tester.pump();
      expect(tester.hasRunningAnimations, isFalse);

      debugAnimateBackground = false;
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(bg());
      await tester.pump();
      expect(tester.hasRunningAnimations, isFalse);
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
