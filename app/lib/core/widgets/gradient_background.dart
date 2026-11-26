import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Full-screen pastel gradient with two soft colour blobs for a mesh feel.
class GradientBackground extends StatelessWidget {
  const GradientBackground({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final c = dark ? AppTheme.darkGradient : AppTheme.lightGradient;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [c[0], c[1], c[2]],
        ),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          _Blob(color: c[3], alignment: const Alignment(0.9, -0.8)),
          _Blob(color: c[0], alignment: const Alignment(-0.9, 0.9)),
          child,
        ],
      ),
    );
  }
}

class _Blob extends StatelessWidget {
  const _Blob({required this.color, required this.alignment});

  final Color color;
  final Alignment alignment;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: alignment,
            radius: 0.9,
            colors: [color.withValues(alpha: 0.85), color.withValues(alpha: 0)],
          ),
        ),
      ),
    );
  }
}
