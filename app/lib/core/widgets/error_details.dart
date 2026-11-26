import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../src/rust/api/app.dart';

/// An error with a one-line summary, expandable full text (Rust errors carry
/// a backtrace) and a Copy button that copies a ready-to-share report.
class ErrorDetails extends StatefulWidget {
  const ErrorDetails({
    super.key,
    required this.title,
    required this.error,
    this.subject,
  });

  /// What failed, e.g. "Cannot decode photo".
  final String title;
  final Object error;

  /// What it failed on (file path…), included in the copied report.
  final String? subject;

  /// The text put on the clipboard.
  static String report({
    required String title,
    required Object error,
    String? subject,
  }) {
    String version;
    try {
      version = coreVersion();
    } catch (_) {
      version = '?';
    }
    return [
      'Tile Boss (core v$version) on ${Platform.operatingSystem} ${Platform.operatingSystemVersion}',
      title,
      ?subject,
      '',
      '$error',
    ].join('\n');
  }

  @override
  State<ErrorDetails> createState() => _ErrorDetailsState();
}

class _ErrorDetailsState extends State<ErrorDetails> {
  bool _expanded = false;
  bool _copied = false;
  Timer? _reset;

  String get _full => '${widget.error}'.trim();

  String get _summary {
    final first = _full
        .split('\n')
        .firstWhere((l) => l.trim().isNotEmpty, orElse: () => '');
    return first.replaceFirst(RegExp(r'^AnyhowException\('), '');
  }

  Future<void> _copy() async {
    await Clipboard.setData(
      ClipboardData(
        text: ErrorDetails.report(
          title: widget.title,
          error: widget.error,
          subject: widget.subject,
        ),
      ),
    );
    if (!mounted) return;
    setState(() => _copied = true);
    _reset?.cancel();
    _reset = Timer(const Duration(seconds: 2), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  @override
  void dispose() {
    _reset?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final hasDetails = _full.contains('\n');
    return Container(
      key: const Key('error-details'),
      padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
      decoration: BoxDecoration(
        color: scheme.errorContainer.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Icon(
                  Icons.error_outline,
                  size: 18,
                  color: scheme.onErrorContainer,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.title,
                      style: text.labelLarge?.copyWith(
                        color: scheme.onErrorContainer,
                      ),
                    ),
                    Text(
                      _summary,
                      maxLines: _expanded ? null : 2,
                      overflow: _expanded ? null : TextOverflow.ellipsis,
                      style: text.bodySmall?.copyWith(
                        color: scheme.onErrorContainer,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                key: const Key('copy-error'),
                tooltip: _copied ? 'Copied' : 'Copy error details',
                visualDensity: VisualDensity.compact,
                onPressed: _copy,
                icon: Icon(
                  _copied ? Icons.check : Icons.copy_rounded,
                  size: 18,
                  color: scheme.onErrorContainer,
                ),
              ),
              if (hasDetails)
                IconButton(
                  key: const Key('expand-error'),
                  tooltip: _expanded ? 'Hide details' : 'Show details',
                  visualDensity: VisualDensity.compact,
                  onPressed: () => setState(() => _expanded = !_expanded),
                  icon: Icon(
                    _expanded ? Icons.expand_less : Icons.expand_more,
                    color: scheme.onErrorContainer,
                  ),
                ),
            ],
          ),
          if (_expanded && hasDetails) ...[
            const SizedBox(height: 6),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 240),
              child: SingleChildScrollView(
                padding: const EdgeInsets.only(right: 8),
                child: SelectableText(
                  _full,
                  style: text.bodySmall?.copyWith(
                    fontFamily: 'monospace',
                    fontSize: 11,
                    color: scheme.onErrorContainer,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
