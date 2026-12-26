import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../tokens.dart';
import 'motion_core.dart';

enum EdmnDownloadState { idle, loading, done }

/// Download Ring: a button that shrinks to a circle with a progress ring while working, then a green check.
/// Width 124 to 46 on a 450 ms spring; the ring is 32 px with a 3 px stroke; the check is drawn over 350 ms.
/// Controlled: the caller owns [state] and [progress] (0..1, real progress, not a timer). Tap while loading calls
/// [onCancel]; tap while idle calls [onStart].
class EdmnDownloadRing extends StatelessWidget {
  const EdmnDownloadRing({
    super.key,
    required this.label,
    required this.state,
    required this.progress,
    required this.onStart,
    this.onCancel,
    this.doneLabel = '',
    this.loadingLabel = '',
    this.color = EdmnColors.primary,
  });

  final String label;
  final String doneLabel;
  final String loadingLabel;
  final EdmnDownloadState state;
  final double progress;
  final VoidCallback onStart;
  final VoidCallback? onCancel;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final idle = state == EdmnDownloadState.idle;
    final done = state == EdmnDownloadState.done;
    final d = EdmnMotionSpec.scaled(context, const Duration(milliseconds: 450));
    return Semantics(
      button: true,
      liveRegion: true,
      label: done
          ? doneLabel
          : (state == EdmnDownloadState.loading ? loadingLabel : label),
      value: state == EdmnDownloadState.loading
          ? '${(progress * 100).round()}%'
          : null,
      child: ExcludeSemantics(
        child: EdmnPressScale(
          pressedScale: .95,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              if (done) return;
              HapticFeedback.lightImpact();
              if (idle) {
                onStart();
              } else {
                onCancel?.call();
              }
            },
            child: AnimatedContainer(
              duration: d,
              curve: EdmnMotionSpec.spring,
              width: idle ? 124 : 46,
              height: 46,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: done ? EdmnColors.success : Colors.white,
                borderRadius: BorderRadius.circular(23),
                border: Border.all(
                  color: done ? EdmnColors.success : EdmnColors.border,
                ),
              ),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  AnimatedOpacity(
                    duration: EdmnMotionSpec.scaled(
                      context,
                      const Duration(milliseconds: 200),
                    ),
                    opacity: idle ? 1 : 0,
                    child: OverflowBox(
                      maxWidth: 124,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.download_rounded,
                            size: 18,
                            color: EdmnColors.textPrimary,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            label,
                            maxLines: 1,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: EdmnColors.textPrimary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: progress.clamp(0.0, 1.0)),
                    duration: Duration.zero,
                    builder: (context, p, _) => AnimatedOpacity(
                      duration: EdmnMotionSpec.scaled(
                        context,
                        const Duration(milliseconds: 250),
                      ),
                      opacity: state == EdmnDownloadState.loading ? 1 : 0,
                      child: CustomPaint(
                        size: const Size(32, 32),
                        painter: _RingPainter(p, color),
                      ),
                    ),
                  ),
                  TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: done ? 1 : 0),
                    duration: done
                        ? EdmnMotionSpec.scaled(
                            context,
                            const Duration(milliseconds: 350),
                          )
                        : Duration.zero,
                    curve: EdmnMotionSpec.ease,
                    builder: (context, t, _) => CustomPaint(
                      size: const Size(20, 20),
                      painter: _Tick(t),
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
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.p, this.color);
  final double p;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final r = (size.width - 3) / 2;
    final c = size.center(Offset.zero);
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = EdmnColors.border,
    );
    canvas.drawArc(
      Rect.fromCircle(center: c, radius: r),
      -math.pi / 2,
      2 * math.pi * p,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round
        ..color = color,
    );
  }

  @override
  bool shouldRepaint(_RingPainter o) => o.p != p || o.color != color;
}

class _Tick extends CustomPainter {
  _Tick(this.t);
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    if (t <= 0) return;
    final s = size.width / 20;
    final path = Path()
      ..moveTo(4 * s, 10.5 * s)
      ..lineTo(8.2 * s, 14.7 * s)
      ..lineTo(16 * s, 6 * s);
    final m = path.computeMetrics().first;
    canvas.drawPath(
      m.extractPath(0, m.length * t),
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4 * s
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_Tick o) => o.t != t;
}
