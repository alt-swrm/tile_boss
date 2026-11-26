import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Compact millimetre input. Commits on Enter or when focus leaves; shows
/// external changes while not being edited.
class MmField extends StatefulWidget {
  const MmField({
    super.key,
    required this.value,
    required this.onChanged,
    this.min = 0,
    this.max = 1000,
    this.width = 84,
    this.label,
  });

  final double value;
  final ValueChanged<double> onChanged;
  final double min, max;
  final double width;
  final String? label;

  @override
  State<MmField> createState() => _MmFieldState();
}

class _MmFieldState extends State<MmField> {
  late final _controller = TextEditingController(text: _fmt(widget.value));
  final _focus = FocusNode();

  static String _fmt(double v) =>
      v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(1);

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (!_focus.hasFocus) _commit();
    });
  }

  @override
  void didUpdateWidget(MmField old) {
    super.didUpdateWidget(old);
    if (!_focus.hasFocus && double.tryParse(_controller.text) != widget.value) {
      _controller.text = _fmt(widget.value);
    }
  }

  void _commit() {
    final v = double.tryParse(_controller.text.replaceAll(',', '.'));
    if (v == null || v < widget.min || v > widget.max) {
      _controller.text = _fmt(widget.value);
      return;
    }
    if (v != widget.value) widget.onChanged(v);
  }

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    width: widget.width,
    child: TextField(
      controller: _controller,
      focusNode: _focus,
      textAlign: TextAlign.end,
      keyboardType: const TextInputType.numberWithOptions(
        decimal: true,
        signed: true,
      ),
      inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[-0-9.,]'))],
      decoration: InputDecoration(
        isDense: true,
        labelText: widget.label,
        suffixText: 'mm',
      ),
      onSubmitted: (_) => _commit(),
    ),
  );
}
