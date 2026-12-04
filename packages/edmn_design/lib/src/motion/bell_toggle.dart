import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../tokens.dart';
import 'motion_core.dart';

/// Bell Toggle: a notifications switch. Turning on swings the bell and its clapper (760 ms, damped, the clapper
/// counter-swings 40 ms later); turning off draws a slash across it. An optional [badge] pops in when on.
/// Controlled: the parent owns [on].
class EdmnBellToggle extends StatefulWidget {
  const EdmnBellToggle({
    super.key,
    required this.on,
    required this.onChanged,
    this.badge,
    this.semanticLabel,
  });

  final bool on;
  final ValueChanged<bool> onChanged;
  final int? badge;
  final String? semanticLabel;

  @override
  State<EdmnBellToggle> createState() => _EdmnBellToggleState();
}

class _EdmnBellToggleState extends State<EdmnBellToggle>
    with TickerProviderStateMixin {
  late final AnimationController _swing = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 800),
  );
  late final AnimationController _slash = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 350),
    value: widget.on ? 0 : 1,
  );

  @override
  void didUpdateWidget(EdmnBellToggle old) {
    super.didUpdateWidget(old);
    if (old.on == widget.on) return;
    final motion = EdmnMotionSpec.enabled(context);
    if (!motion) {
      _slash.value = widget.on ? 0 : 1;
      return;
    }
    if (widget.on) {
      _slash.reverse();
      _swing.forward(from: 0);
    } else {
      _slash.forward();
    }
  }

  @override
  void dispose() {
    _swing.dispose();
    _slash.dispose();
    super.dispose();
  }

  // 0, 18, -15, 11, -7, 3, 0 degrees, eased between keys.
  static const _keys = [0.0, 18.0, -15.0, 11.0, -7.0, 3.0, 0.0];

  double _angle(double ms) {
    if (ms <= 0 || ms >= 760) return 0;
    final seg = ms / 760 * 6;
    final i = seg.floor().clamp(0, 5);
    final k = Curves.easeOut.transform(seg - i);
    return (_keys[i] + (_keys[i + 1] - _keys[i]) * k) * math.pi / 180;
  }

  @override
  Widget build(BuildContext context) {
    final color = widget.on ? EdmnColors.primary : EdmnColors.textSecondary;
    return Semantics(
      button: true,
      toggled: widget.on,
      label: widget.semanticLabel,
      child: ExcludeSemantics(
        child: EdmnPressScale(
          pressedScale: .93,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              HapticFeedback.selectionClick();
              widget.onChanged(!widget.on);
            },
            child: SizedBox(
              width: 58,
              height: 58,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Container(
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: EdmnColors.border),
                      boxShadow: EdmnShadows.card,
                    ),
                    child: Center(
                      child: AnimatedBuilder(
                        animation: Listenable.merge([_swing, _slash]),
                        builder: (context, _) {
                          final ms = _swing.isAnimating
                              ? _swing.value * 800
                              : 0.0;
                          return CustomPaint(
                            size: const Size(26, 26),
                            painter: _BellPainter(
                              body: _angle(ms),
                              clapper: -_angle(ms - 40) * 1.4,
                              slash: _slash.value,
                              color: color,
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                  if ((widget.badge ?? 0) > 0)
                    PositionedDirectional(
                      top: -6,
                      end: -6,
                      child: AnimatedScale(
                        scale: widget.on ? 1 : 0,
                        duration: EdmnMotionSpec.scaled(
                          context,
                          const Duration(milliseconds: 300),
                        ),
                        curve: EdmnMotionSpec.spring,
                        child: Container(
                          constraints: const BoxConstraints(minWidth: 20),
                          height: 20,
                          padding: const EdgeInsets.symmetric(horizontal: 5),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: EdmnColors.brandRed,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: EdmnColors.background,
                              width: 2,
                            ),
                          ),
                          child: Text(
                            '${widget.badge}',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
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

class _BellPainter extends CustomPainter {
  _BellPainter({
    required this.body,
    required this.clapper,
    required this.slash,
    required this.color,
  });
  final double body, clapper, slash;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 24;
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.7 * s
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    // Both parts hang from (12, 3).
    void swing(double a, void Function() draw) {
      canvas.save();
      canvas.translate(12 * s, 3 * s);
      canvas.rotate(a);
      canvas.translate(-12 * s, -3 * s);
      draw();
      canvas.restore();
    }

    swing(body, () {
      final p = Path()
        ..moveTo(6 * s, 16 * s)
        ..lineTo(6 * s, 11 * s)
        ..cubicTo(6 * s, 7.5 * s, 8.5 * s, 5 * s, 12 * s, 5 * s)
        ..cubicTo(15.5 * s, 5 * s, 18 * s, 7.5 * s, 18 * s, 11 * s)
        ..lineTo(18 * s, 16 * s)
        ..lineTo(19.5 * s, 17.5 * s)
        ..lineTo(4.5 * s, 17.5 * s)
        ..close();
      canvas.drawPath(p, stroke);
      canvas.drawLine(Offset(12 * s, 3 * s), Offset(12 * s, 5 * s), stroke);
    });
    swing(clapper, () {
      canvas.drawArc(
        Rect.fromCenter(
          center: Offset(12 * s, 18 * s),
          width: 5 * s,
          height: 5 * s,
        ),
        0,
        math.pi,
        false,
        stroke,
      );
    });
    if (slash > 0) {
      final a = Offset(4 * s, 4 * s), b = Offset(20 * s, 20 * s);
      canvas.drawLine(a, Offset.lerp(a, b, slash)!, stroke);
    }
  }

  @override
  bool shouldRepaint(_BellPainter o) =>
      o.body != body ||
      o.clapper != clapper ||
      o.slash != slash ||
      o.color != color;
}
