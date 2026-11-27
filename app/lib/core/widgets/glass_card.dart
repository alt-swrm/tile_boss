import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../settings.dart';
import '../theme/app_theme.dart';

/// Frosted-glass surface: blurred backdrop (Settings → Glass blur), soft
/// diagonal fill and a light edge highlight that fades from the top-left
/// corner.
class GlassCard extends ConsumerWidget {
  const GlassCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(20),
    this.radius = AppTheme.radius,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final blur = ref.watch(glassBlurProvider);
    final shape = BorderRadius.circular(radius);
    final surface = CustomPaint(
      foregroundPainter: _EdgePainter(radius: radius, dark: dark),
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: shape,
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: dark
                ? [
                    Colors.white.withValues(alpha: 0.10),
                    Colors.white.withValues(alpha: 0.04),
                  ]
                : [
                    Colors.white.withValues(alpha: 0.72),
                    Colors.white.withValues(alpha: 0.46),
                  ],
          ),
        ),
        child: Padding(padding: padding, child: child),
      ),
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: shape,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: dark ? 0.30 : 0.07),
            blurRadius: 36,
            offset: const Offset(0, 14),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: shape,
        // The blur shares the backdrop with the other cards on the page (see
        // GradientBackground's BackdropGroup): one blur pass, not one each.
        // Still a full-window pass per frame (~450 MB of VRAM fullscreen on
        // a 6K monitor), and over the smooth mesh it barely shows, hence the
        // setting.
        child: blur
            ? BackdropFilter.grouped(
                filter: ImageFilter.blur(sigmaX: 28, sigmaY: 28),
                child: surface,
              )
            : surface,
      ),
    );
  }
}

class _EdgePainter extends CustomPainter {
  _EdgePainter({required this.radius, required this.dark});

  final double radius;
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(0.5);
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, Radius.circular(radius)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Colors.white.withValues(alpha: dark ? 0.28 : 0.95),
            Colors.white.withValues(alpha: dark ? 0.04 : 0.25),
          ],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(_EdgePainter old) =>
      old.dark != dark || old.radius != radius;
}
