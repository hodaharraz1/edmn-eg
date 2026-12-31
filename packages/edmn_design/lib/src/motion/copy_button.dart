import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../tokens.dart';
import 'motion_core.dart';

/// Copy Button: a pill that copies [text] and confirms. The clipboard icon shrinks away while the label slides up
/// out of view and a check is drawn in; after 1.6 s it swaps back. Timing from UI Moments: swap 400 ms spring with
/// a 250 ms fade, check drawn over 350 ms after a 100 ms delay, press scale .95.
class EdmnCopyButton extends StatefulWidget {
  const EdmnCopyButton({
    super.key,
    required this.text,
    required this.label,
    required this.doneLabel,
    this.onCopied,
  });

  final String text;
  final String label;
  final String doneLabel;
  final VoidCallback? onCopied;

  @override
  State<EdmnCopyButton> createState() => _EdmnCopyButtonState();
}

class _EdmnCopyButtonState extends State<EdmnCopyButton> {
  bool _done = false;
  Timer? _timer;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _copy() async {
    try {
      await Clipboard.setData(ClipboardData(text: widget.text));
    } catch (_) {
      // Clipboard can be unavailable (some web contexts); the confirmation still shows.
    }
    if (!mounted) return;
    HapticFeedback.lightImpact();
    setState(() => _done = true);
    widget.onCopied?.call();
    _timer?.cancel();
    _timer = Timer(const Duration(milliseconds: 1600), () {
      if (mounted) setState(() => _done = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final d = EdmnMotionSpec.scaled(context, const Duration(milliseconds: 400));
    final fade = EdmnMotionSpec.scaled(
      context,
      const Duration(milliseconds: 250),
    );
    final color = _done ? EdmnColors.success : EdmnColors.textPrimary;
    return Semantics(
      button: true,
      liveRegion: true,
      label: _done ? widget.doneLabel : widget.label,
      child: ExcludeSemantics(
        child: EdmnPressScale(
          pressedScale: .95,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _copy,
            child: AnimatedContainer(
              duration: fade,
              height: 46,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(23),
                border: Border.all(
                  color: _done
                      ? EdmnColors.success.withValues(alpha: .4)
                      : EdmnColors.border,
                ),
                boxShadow: EdmnShadows.card,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: 18,
                    height: 18,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        AnimatedScale(
                          scale: _done ? .4 : 1,
                          duration: EdmnMotionSpec.scaled(
                            context,
                            const Duration(milliseconds: 350),
                          ),
                          curve: EdmnMotionSpec.spring,
                          child: AnimatedOpacity(
                            opacity: _done ? 0 : 1,
                            duration: fade,
                            child: Icon(
                              Icons.content_copy_rounded,
                              size: 18,
                              color: color,
                            ),
                          ),
                        ),
                        TweenAnimationBuilder<double>(
                          tween: Tween(begin: 0, end: _done ? 1 : 0),
                          duration: _done
                              ? EdmnMotionSpec.scaled(
                                  context,
                                  const Duration(milliseconds: 350),
                                )
                              : Duration.zero,
                          curve: EdmnMotionSpec.ease,
                          builder: (context, t, _) => CustomPaint(
                            size: const Size(18, 18),
                            painter: _TickPainter(t, color),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 9),
                  ClipRect(
                    child: _Swap(
                      done: _done,
                      duration: d,
                      fade: fade,
                      first: Text(widget.label, style: _style(color)),
                      second: Text(widget.doneLabel, style: _style(color)),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  TextStyle _style(Color c) =>
      TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: c);
}

/// Two children stacked in one cell; [first] leaves upward and [second] arrives from below.
class _Swap extends StatelessWidget {
  const _Swap({
    required this.done,
    required this.duration,
    required this.fade,
    required this.first,
    required this.second,
  });
  final bool done;
  final Duration duration;
  final Duration fade;
  final Widget first;
  final Widget second;

  @override
  Widget build(BuildContext context) {
    Widget slot(Widget child, bool visible, double hidden) => AnimatedSlide(
      offset: Offset(0, visible ? 0 : hidden),
      duration: duration,
      curve: EdmnMotionSpec.spring,
      child: AnimatedOpacity(
        opacity: visible ? 1 : 0,
        duration: fade,
        child: child,
      ),
    );
    return Stack(
      alignment: AlignmentDirectional.centerStart,
      children: [
        // Both labels reserve the wider width so the pill does not jump.
        Opacity(opacity: 0, child: Column(children: [first, second])),
        slot(first, !done, -1.1),
        slot(second, done, 1.1),
      ],
    );
  }
}

class _TickPainter extends CustomPainter {
  _TickPainter(this.t, this.color);
  final double t;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (t <= 0) return;
    final s = size.width / 18;
    final path = Path()
      ..moveTo(3.5 * s, 9.5 * s)
      ..lineTo(7.5 * s, 13.5 * s)
      ..lineTo(14.5 * s, 5 * s);
    final m = path.computeMetrics().first;
    canvas.drawPath(
      m.extractPath(0, m.length * t),
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2 * s
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_TickPainter o) => o.t != t || o.color != color;
}
