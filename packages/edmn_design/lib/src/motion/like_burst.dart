import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../tokens.dart';
import 'motion_core.dart';

/// Like Burst: a heart button for favourites. On like the heart squeezes, pops and settles (520 ms), a ring
/// expands and eight sparks fly out (560 ms, 60 ms delay); the counter rolls a full line up (like) or down (unlike)
/// over 380 ms. Unlike is a quick 240 ms dip with no burst.
///
/// Controlled: the parent owns [liked] and [count].
class EdmnLikeBurst extends StatefulWidget {
  const EdmnLikeBurst({
    super.key,
    required this.liked,
    required this.count,
    required this.onChanged,
    this.color = EdmnColors.brandRed,
    this.semanticLabel,
  });

  final bool liked;
  final int count;
  final ValueChanged<bool> onChanged;
  final Color color;
  final String? semanticLabel;

  @override
  State<EdmnLikeBurst> createState() => _EdmnLikeBurstState();
}

class _EdmnLikeBurstState extends State<EdmnLikeBurst>
    with TickerProviderStateMixin {
  late final AnimationController _heart = AnimationController(vsync: this);
  late final AnimationController _burst = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 620),
  );
  late final AnimationController _fillC = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 250),
    value: widget.liked ? 1 : 0,
  );
  bool _up = true;

  @override
  void didUpdateWidget(EdmnLikeBurst old) {
    super.didUpdateWidget(old);
    if (old.liked == widget.liked) return;
    _up = widget.liked;
    if (!EdmnMotionSpec.enabled(context)) {
      _fillC.value = widget.liked ? 1 : 0;
      return;
    }
    if (widget.liked) {
      _fillC.forward();
      _heart.duration = const Duration(milliseconds: 520);
      _heart.forward(from: 0);
      _burst.forward(from: 0);
    } else {
      _fillC.reverse();
      _heart.duration = const Duration(milliseconds: 240);
      _heart.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _heart.dispose();
    _burst.dispose();
    _fillC.dispose();
    super.dispose();
  }

  double _heartScale() {
    final t = Curves.easeOut.transform(_heart.value);
    if (!_heart.isAnimating && _heart.value == 0) return 1;
    final keys = widget.liked
        ? const [1.0, .7, 1.28, .95, 1.0]
        : const [1.0, .82, 1.0];
    final seg = (keys.length - 1) * t;
    final i = seg.floor().clamp(0, keys.length - 2);
    return keys[i] + (keys[i + 1] - keys[i]) * (seg - i);
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      toggled: widget.liked,
      label: widget.semanticLabel,
      value: '${widget.count}',
      child: ExcludeSemantics(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          textDirection: TextDirection.ltr,
          children: [
            EdmnPressScale(
              pressedScale: .92,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  HapticFeedback.lightImpact();
                  widget.onChanged(!widget.liked);
                },
                child: SizedBox(
                  width: 54,
                  height: 54,
                  child: AnimatedBuilder(
                    animation: Listenable.merge([_heart, _burst, _fillC]),
                    builder: (context, _) => CustomPaint(
                      painter: _LikePainter(
                        fill: _fillC.value,
                        scale: _heartScale(),
                        burst: _burst.isAnimating ? _burst.value : 1,
                        color: widget.color,
                        accent: EdmnColors.primary,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            _RollingCount(count: widget.count, up: _up),
          ],
        ),
      ),
    );
  }
}

class _RollingCount extends StatelessWidget {
  const _RollingCount({required this.count, required this.up});
  final int count;
  final bool up;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 40,
      height: 22,
      child: ClipRect(
        child: AnimatedSwitcher(
          duration: EdmnMotionSpec.scaled(
            context,
            const Duration(milliseconds: 380),
          ),
          switchInCurve: const Cubic(.2, .9, .3, 1.12),
          switchOutCurve: const Cubic(.2, .9, .3, 1.12).flipped,
          layoutBuilder: (current, previous) => Stack(
            alignment: Alignment.centerLeft,
            children: [...previous, ?current],
          ),
          transitionBuilder: (child, animation) {
            final incoming = child.key == ValueKey<int>(count);
            final from = incoming ? (up ? 1.0 : -1.0) : (up ? -1.0 : 1.0);
            return FadeTransition(
              opacity: Tween<double>(begin: .2, end: 1).animate(animation),
              child: SlideTransition(
                position: Tween<Offset>(
                  begin: Offset(0, from),
                  end: Offset.zero,
                ).animate(animation),
                child: child,
              ),
            );
          },
          child: Text(
            '$count',
            key: ValueKey<int>(count),
            style: const TextStyle(
              fontSize: 16,
              height: 22 / 16,
              fontWeight: FontWeight.w600,
              color: EdmnColors.textPrimary,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ),
    );
  }
}

class _LikePainter extends CustomPainter {
  _LikePainter({
    required this.fill,
    required this.scale,
    required this.burst,
    required this.color,
    required this.accent,
  });

  final double fill; // 0 outline, 1 filled
  final double scale;
  final double burst; // 0..1, 1 = finished
  final Color color;
  final Color accent;

  static Path _heart(double s) {
    // A 24 x 24 heart.
    final p = Path()
      ..moveTo(12 * s, 20.5 * s)
      ..cubicTo(4 * s, 14.5 * s, 2.5 * s, 11 * s, 2.5 * s, 8 * s)
      ..cubicTo(2.5 * s, 5 * s, 4.8 * s, 3.2 * s, 7.2 * s, 3.2 * s)
      ..cubicTo(9.2 * s, 3.2 * s, 11 * s, 4.4 * s, 12 * s, 6.2 * s)
      ..cubicTo(13 * s, 4.4 * s, 14.8 * s, 3.2 * s, 16.8 * s, 3.2 * s)
      ..cubicTo(19.2 * s, 3.2 * s, 21.5 * s, 5 * s, 21.5 * s, 8 * s)
      ..cubicTo(21.5 * s, 11 * s, 20 * s, 14.5 * s, 12 * s, 20.5 * s)
      ..close();
    return p;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    canvas.drawCircle(
      c.translate(0, 2),
      27,
      Paint()
        ..color = const Color(0x140B1340)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
    );
    canvas.drawCircle(c, 27, Paint()..color = Colors.white);
    canvas.drawCircle(
      c,
      26.5,
      Paint()
        ..color = EdmnColors.border
        ..style = PaintingStyle.stroke,
    );

    final ink = Color.lerp(EdmnColors.textSecondary, color, fill)!;
    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.scale(scale);
    canvas.translate(-12, -12);
    final path = _heart(1);
    canvas.drawPath(path, Paint()..color = color.withValues(alpha: fill));
    canvas.drawPath(
      path,
      Paint()
        ..color = ink
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.restore();

    if (burst < 1) {
      // Ring: scale .4 -> 1.55, opacity .9 -> 0 over 520 of 620 ms.
      final rt = (burst * 620 / 520).clamp(0.0, 1.0);
      final ringT = const Cubic(.2, .7, .3, 1).transform(rt);
      canvas.drawCircle(
        c,
        27 * (.4 + 1.15 * ringT),
        Paint()
          ..color = color.withValues(alpha: .9 * (1 - ringT))
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
      // Sparks: 60 ms delay, 560 ms run.
      final st = ((burst * 620 - 60) / 560).clamp(0.0, 1.0);
      final e = const Cubic(.15, .75, .3, 1).transform(st);
      for (var i = 0; i < 8; i++) {
        final a = i / 8 * math.pi * 2 + .2;
        final d = (i.isOdd ? 34 : 42) * e;
        final big = i.isEven;
        final r = (big ? 3.0 : 2.0) * (1 - .8 * e);
        canvas.drawCircle(
          c + Offset(math.cos(a) * d, math.sin(a) * d),
          r,
          Paint()..color = (big ? color : accent).withValues(alpha: 1 - e),
        );
      }
    }
  }

  @override
  bool shouldRepaint(_LikePainter o) =>
      o.fill != fill ||
      o.scale != scale ||
      o.burst != burst ||
      o.color != color;
}
