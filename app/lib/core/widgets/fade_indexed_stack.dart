import 'package:flutter/material.dart';

/// Like [IndexedStack] (children keep their state, hidden ones are offstage)
/// but cross-fades with a slight rise when the index changes.
class FadeIndexedStack extends StatefulWidget {
  const FadeIndexedStack({
    super.key,
    required this.index,
    required this.children,
    this.duration = const Duration(milliseconds: 220),
  });

  final int index;
  final List<Widget> children;
  final Duration duration;

  @override
  State<FadeIndexedStack> createState() => _FadeIndexedStackState();
}

class _FadeIndexedStackState extends State<FadeIndexedStack>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: widget.duration,
    value: 1,
  );
  late final _curve = CurvedAnimation(
    parent: _controller,
    curve: Curves.easeOutCubic,
  );
  late final _rise = Tween(
    begin: const Offset(0, 0.015),
    end: Offset.zero,
  ).animate(_curve);
  int? _previous;

  @override
  void initState() {
    super.initState();
    _controller.addStatusListener((s) {
      if (s == AnimationStatus.completed && _previous != null) {
        setState(() => _previous = null);
      }
    });
  }

  @override
  void didUpdateWidget(FadeIndexedStack old) {
    super.didUpdateWidget(old);
    if (old.index != widget.index) {
      _previous = old.index;
      if (MediaQuery.of(context).disableAnimations) {
        _controller.value = 1;
        _previous = null;
      } else {
        _controller.forward(from: 0);
      }
    }
  }

  @override
  void dispose() {
    _curve.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        for (final (i, child) in widget.children.indexed)
          Offstage(
            offstage: i != widget.index && i != _previous,
            child: TickerMode(
              enabled: i == widget.index,
              child: IgnorePointer(
                ignoring: i != widget.index,
                // Same widget structure for every child, so switching never
                // rebuilds a tab from scratch (its state is kept).
                child: FadeTransition(
                  opacity: i == widget.index
                      ? _curve
                      : (i == _previous
                            ? ReverseAnimation(_curve)
                            : kAlwaysCompleteAnimation),
                  child: SlideTransition(
                    position: i == widget.index
                        ? _rise
                        : const AlwaysStoppedAnimation(Offset.zero),
                    child: child,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
