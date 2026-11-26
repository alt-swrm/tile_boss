import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../debug.dart';
import '../settings.dart';
import '../theme/app_theme.dart';

/// Full-screen pastel mesh: a base gradient with soft colour blobs drifting
/// slowly. Still when turned off in Settings, when the system asks for
/// reduced motion, and in tests.
///
/// Also the [BackdropGroup] for the glass cards above it, so they share one
/// backdrop copy instead of each blurring its own.
class GradientBackground extends ConsumerStatefulWidget {
  const GradientBackground({super.key, required this.child});

  final Widget child;

  /// One full drift cycle.
  static const period = Duration(seconds: 48);

  /// Drift updates per second. Each one makes Flutter render a whole frame
  /// and GTK/the compositor redraw the window, a fixed GPU cost whatever is
  /// drawn, so this is deliberately low. (An AnimationController would
  /// render at the display's refresh rate, 60–165 Hz.) The drift is slow
  /// enough that 6 steps a second still read as motion.
  static const updatesPerSecond = 6;

  @override
  ConsumerState<GradientBackground> createState() =>
      _GradientBackgroundState();
}

class _GradientBackgroundState extends ConsumerState<GradientBackground> {
  final _phase = ValueNotifier<double>(0);
  final _clock = Stopwatch();

  /// Phase at the last stop, so the drift resumes where it stopped.
  double _phaseOffset = 0;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    ref.listenManual(animateBackgroundProvider, (_, _) => _sync());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  /// Whether the background is drifting (for tests).
  @visibleForTesting
  bool get drifting => _timer != null;

  /// Start or stop the drift; when stopped, the mesh keeps its current look.
  void _sync() {
    final animate =
        debugAnimateBackground &&
        ref.read(animateBackgroundProvider) &&
        !MediaQuery.of(context).disableAnimations;
    if (animate && _timer == null) {
      _clock
        ..reset()
        ..start();
      _timer = Timer.periodic(
        Duration(microseconds: 1000000 ~/ GradientBackground.updatesPerSecond),
        (_) => _phase.value = _currentPhase(),
      );
    } else if (!animate && _timer != null) {
      _phaseOffset = _currentPhase();
      _timer!.cancel();
      _timer = null;
      _clock.stop();
    }
  }

  double _currentPhase() =>
      (_phaseOffset +
          _clock.elapsedMicroseconds /
              GradientBackground.period.inMicroseconds) %
      1.0;

  @override
  void dispose() {
    _timer?.cancel();
    _phase.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Stack(
      fit: StackFit.expand,
      children: [
        RepaintBoundary(
          child: CustomPaint(
            key: const Key('mesh-background'),
            painter: MeshPainter(
              phase: _phase,
              palette: dark ? AppTheme.darkMesh : AppTheme.lightMesh,
            ),
            isComplex: true,
            willChange: true,
          ),
        ),
        BackdropGroup(child: widget.child),
      ],
    );
  }
}

class MeshPainter extends CustomPainter {
  MeshPainter({required this.phase, required this.palette})
    : super(repaint: phase);

  final ValueListenable<double> phase;
  final MeshPalette palette;

  // Each blob drifts on its own Lissajous path (centre, amplitude, speeds).
  static const _paths = [
    (0.85, -0.75, 0.25, 0.20, 1, 2),
    (-0.85, 0.80, 0.30, 0.18, 2, 1),
    (0.10, 0.10, 0.45, 0.35, 1, 1),
    (-0.60, -0.70, 0.25, 0.30, 3, 2),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: palette.base,
        ).createShader(rect),
    );
    final t = phase.value * 2 * math.pi;
    final r = size.longestSide * 0.55;
    for (final (i, (cx, cy, ax, ay, fx, fy)) in _paths.indexed) {
      final color = palette.blobs[i % palette.blobs.length];
      final center = Offset(
        size.width * (0.5 + 0.5 * (cx + ax * math.sin(t * fx + i))),
        size.height * (0.5 + 0.5 * (cy + ay * math.cos(t * fy + i * 1.7))),
      );
      // Fill the whole canvas rather than the blob's circle: the gradient is
      // transparent beyond `r` (clamped), so it looks the same, and Impeller
      // (OpenGL ES) draws a full-coverage rect ~100× faster than a large
      // circle or a partial rect with this shader (NVIDIA: 500 ms → 4 ms
      // per frame, Intel: 11 → 3 ms).
      canvas.drawRect(
        rect,
        Paint()
          ..shader = RadialGradient(
            colors: [color.withValues(alpha: 0.85), color.withValues(alpha: 0)],
          ).createShader(Rect.fromCircle(center: center, radius: r)),
      );
    }
  }

  @override
  bool shouldRepaint(MeshPainter old) =>
      old.palette != palette || old.phase != phase;
}
