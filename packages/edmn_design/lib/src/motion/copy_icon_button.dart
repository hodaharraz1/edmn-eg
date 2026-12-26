import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../tokens.dart';
import 'motion_core.dart';

/// Icon-only copy control, a drop-in for `IconButton(Icons.copy_rounded, onPressed: Clipboard.setData(...))`.
/// Same size, tooltip and semantics label as the button it replaces (the caller passes the existing label, so no new
/// string). Motion from the UI Moments copy button: the clipboard shrinks away and a check is drawn in, then it swaps
/// back after 1.6 s. Under reduced motion it jumps between the two icons.
class EdmnCopyIconButton extends StatefulWidget {
  const EdmnCopyIconButton({
    super.key,
    required this.text,
    required this.label,
    this.color = EdmnColors.primary,
    this.size = EdmnSizes.iconSm,
    this.onCopied,
  });

  final String text;

  /// Used as tooltip and semantics label.
  final String label;
  final Color color;
  final double size;
  final VoidCallback? onCopied;

  @override
  State<EdmnCopyIconButton> createState() => _EdmnCopyIconButtonState();
}

class _EdmnCopyIconButtonState extends State<EdmnCopyIconButton> {
  bool _done = false;
  Timer? _timer;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _copy() {
    Clipboard.setData(ClipboardData(text: widget.text));
    HapticFeedback.lightImpact();
    widget.onCopied?.call();
    setState(() => _done = true);
    _timer?.cancel();
    _timer = Timer(const Duration(milliseconds: 1600), () {
      if (mounted) setState(() => _done = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final d = EdmnMotionSpec.scaled(context, const Duration(milliseconds: 350));
    return IconButton(
      tooltip: widget.label,
      onPressed: _copy,
      icon: AnimatedSwitcher(
        duration: d,
        switchInCurve: EdmnMotionSpec.spring,
        transitionBuilder: (child, a) => ScaleTransition(
          scale: a,
          child: FadeTransition(opacity: a, child: child),
        ),
        child: Icon(
          _done ? Icons.check_rounded : Icons.copy_rounded,
          key: ValueKey(_done),
          size: widget.size,
          color: _done ? EdmnColors.success : widget.color,
          semanticLabel: widget.label,
        ),
      ),
    );
  }
}
