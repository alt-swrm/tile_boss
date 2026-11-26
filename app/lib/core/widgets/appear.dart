import 'package:flutter/material.dart';

/// Shows [child] (or nothing) with a short size + fade transition.
class Appear extends StatelessWidget {
  const Appear({super.key, required this.child, this.topGap = 12});

  /// `null` hides it.
  final Widget? child;
  final double topGap;

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
    duration: const Duration(milliseconds: 220),
    switchInCurve: Curves.easeOutCubic,
    switchOutCurve: Curves.easeInCubic,
    transitionBuilder: (child, a) => FadeTransition(
      opacity: a,
      child: SizeTransition(
        sizeFactor: a,
        alignment: Alignment.topCenter,
        child: child,
      ),
    ),
    child: child == null
        ? const SizedBox(key: ValueKey('appear-empty'), width: double.infinity)
        : Padding(
            key: const ValueKey('appear-shown'),
            padding: EdgeInsets.only(top: topGap),
            child: child,
          ),
  );
}
