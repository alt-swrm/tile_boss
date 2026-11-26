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
class GradientBackground extends ConsumerStatefulWidget {
  const GradientBackground({super.key, required this.child});

  final Widget child;

  /// One full drift cycle.
  static const period = Duration(seconds: 48);

  @override
  ConsumerState<GradientBackground> createState() =>
      _GradientBackgroundState();
}

class _GradientBackgroundState extends ConsumerState<GradientBackground>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: GradientBackground.period,
  );

  /// The drift is slow, so repaint (and re-blur the glass above) only when
  /// the phase moved visibly: ~12 times a second instead of every frame.
  late final _phase = _Quantized(_controller, steps: 600);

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

  /// Start or stop the drift; when stopped, the mesh keeps its current look.
  void _sync() {
    final animate =
        debugAnimateBackground &&
        ref.read(animateBackgroundProvider) &&
        !MediaQuery.of(context).disableAnimations;
    if (animate && !_controller.isAnimating) {
      _controller.repeat();
    } else if (!animate && _controller.isAnimating) {
      _controller.stop();
    }
  }

  @override
  void dispose() {
    _phase.dispose();
    _controller.dispose();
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
        widget.child,
      ],
    );
  }
}

/// Notifies only when the animation value crosses a step boundary.
class _Quantized extends ChangeNotifier implements ValueListenable<double> {
  _Quantized(this.source, {required this.steps}) {
    source.addListener(_onTick);
  }

  final Animation<double> source;
  final int steps;
  double _value = 0;

  @override
  double get value => _value;

  void _onTick() {
    final v = (source.value * steps).floorToDouble() / steps;
    if (v != _value) {
      _value = v;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    source.removeListener(_onTick);
    super.dispose();
  }
}

/// Paints the mesh for a phase in [0, 1).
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
      canvas.drawCircle(
        center,
        r,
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
