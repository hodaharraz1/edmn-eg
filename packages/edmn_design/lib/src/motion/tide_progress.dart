import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../tokens.dart';
import 'motion_core.dart';

/// Tide Progress: a circular progress control where the level is water. The level follows [value] on a spring
/// (stiffness 46, damping 10.5), the surface slops harder the faster it moves and tilts with the velocity, and the
/// percentage is drawn twice (dark on the water, light below the surface) so it stays readable at any level.
/// Tapping calls [onTap]; the showcase adds 25 % per tap and empties when full, as in UI Moments.
///
/// Controlled: the parent owns [value] (0..1). Under reduced motion the level jumps and the surface stays flat.
class EdmnTideProgress extends StatefulWidget {
  const EdmnTideProgress({
    super.key,
    required this.value,
    this.onTap,
    this.size = 116,
    this.color = EdmnColors.primary,
    this.semanticLabel,
  });

  final double value;
  final VoidCallback? onTap;
  final double size;
  final Color color;
  final String? semanticLabel;

  @override
  State<EdmnTideProgress> createState() => _EdmnTideProgressState();
}

class _EdmnTideProgressState extends State<EdmnTideProgress>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker(_step);
  late double _level = widget.value;
  double _velocity = 0;
  double _slosh = .016;
  double _phase = 0;
  Duration _last = Duration.zero;
  final _repaint = ValueNotifier<int>(0);
  bool _motion = true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _motion = EdmnMotionSpec.enabled(context);
    if (_motion) {
      if (!_ticker.isActive) _ticker.start();
    } else {
      _ticker.stop();
      _last = Duration.zero;
      _level = widget.value;
      _velocity = 0;
      _slosh = .016;
      _repaint.value++;
    }
  }

  @override
  void didUpdateWidget(EdmnTideProgress old) {
    super.didUpdateWidget(old);
    if (!_motion && old.value != widget.value) {
      _level = widget.value;
      _repaint.value++;
    }
  }

  void _step(Duration now) {
    final dt = math.min(
      .034,
      _last == Duration.zero ? .016 : (now - _last).inMicroseconds / 1e6,
    );
    _last = now;
    final target = widget.value;
    _velocity += (46 * (target - _level) - 10.5 * _velocity) * dt;
    _level = (_level + _velocity * dt).clamp(0.0, 1.0);
    _slosh +=
        (.016 + math.min(.09, _velocity.abs() * .22) - _slosh) *
        math.min(1, dt * 3.2);
    _phase += dt * (2.2 + _velocity.abs() * 6);
    _repaint.value++;
  }

  @override
  void dispose() {
    _ticker.dispose();
    _repaint.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pct = (widget.value * 100).round();
    return Semantics(
      button: widget.onTap != null,
      label: widget.semanticLabel,
      value: '$pct%',
      onTap: widget.onTap,
      child: ExcludeSemantics(
        child: EdmnPressScale(
          pressedScale: .96,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.onTap == null
                ? null
                : () {
                    HapticFeedback.selectionClick();
                    widget.onTap!();
                  },
            child: Container(
              width: widget.size,
              height: widget.size,
              decoration: BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
                border: Border.all(color: EdmnColors.border),
                boxShadow: EdmnShadows.card,
              ),
              clipBehavior: Clip.antiAlias,
              child: RepaintBoundary(
                child: CustomPaint(
                  painter: _TidePainter(
                    repaint: _repaint,
                    read: () => (_level, _velocity, _slosh, _phase),
                    color: widget.color,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TidePainter extends CustomPainter {
  _TidePainter({
    required Listenable repaint,
    required this.read,
    required this.color,
  }) : super(repaint: repaint);

  final (double, double, double, double) Function() read;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final (level, velocity, slosh, phase) = read();
    final s = size.width;
    final amp = level <= .002 || level >= .998 ? 0.0 : slosh;
    final tilt = (velocity * .5).clamp(-.25, .25);

    Path surface(double offset, double amplitude, double tl) {
      final base = s * (1 - level);
      final p = Path()..moveTo(0, s);
      for (double x = 0; x <= s; x += 2) {
        final t = x / s;
        p.lineTo(
          x,
          base +
              math.sin(t * math.pi * 2.2 + phase + offset) * amplitude * s +
              (t - .5) * tl * s,
        );
      }
      return p
        ..lineTo(s, s)
        ..close();
    }

    void label(Color c) {
      final tp = TextPainter(
        text: TextSpan(
          text: '${(level * 100).round()}%',
          style: TextStyle(
            color: c,
            fontSize: s * .2,
            fontWeight: FontWeight.w700,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset((s - tp.width) / 2, (s - tp.height) / 2 + 1));
    }

    canvas.drawPath(
      surface(1.6, amp * .8, -tilt * .6),
      Paint()..color = color.withValues(alpha: .14),
    );
    label(EdmnColors.textPrimary);
    canvas.save();
    final water = surface(0, amp, tilt);
    canvas.drawPath(water, Paint()..color = color);
    canvas.clipPath(water);
    label(Colors.white);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_TidePainter o) => o.color != color;
}
