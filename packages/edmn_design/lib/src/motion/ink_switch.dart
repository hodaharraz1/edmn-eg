import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../tokens.dart';
import 'motion_core.dart';

/// Ink Switch: a toggle whose knob carries a drop of ink. Turning it on, the drop empties into the track and the
/// colour floods out from the knob; turning it off, the drop re-forms. Timing from UI Moments: knob 520 ms spring,
/// ink flood from the knob, drop collapses in 220 ms and re-forms after a 260 ms delay over 420 ms.
class EdmnInkSwitch extends StatefulWidget {
  const EdmnInkSwitch({
    super.key,
    required this.value,
    required this.onChanged,
    this.activeColor = EdmnColors.primary,
    this.semanticLabel,
  });

  final bool value;
  final ValueChanged<bool>? onChanged;
  final Color activeColor;
  final String? semanticLabel;

  static const double width = 84;
  static const double height = 46;

  @override
  State<EdmnInkSwitch> createState() => _EdmnInkSwitchState();
}

class _EdmnInkSwitchState extends State<EdmnInkSwitch>
    with TickerProviderStateMixin {
  late final AnimationController _move = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 520),
    value: widget.value ? 1 : 0,
  );
  late final AnimationController _dot = AnimationController(
    vsync: this,
    value: widget.value ? 0 : 1,
  );
  late final Animation<double> _spring = CurvedAnimation(
    parent: _move,
    curve: EdmnMotionSpec.spring,
    reverseCurve: EdmnMotionSpec.spring,
  );
  int _gen = 0;
  Timer? _later;

  @override
  void didUpdateWidget(EdmnInkSwitch old) {
    super.didUpdateWidget(old);
    if (old.value == widget.value) return;
    final on = EdmnMotionSpec.enabled(context);
    final gen = ++_gen;
    if (!on) {
      _move.value = widget.value ? 1 : 0;
      _dot.value = widget.value ? 0 : 1;
      return;
    }
    if (widget.value) {
      _move.forward();
      _dot.animateTo(
        0,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
      );
    } else {
      _move.reverse();
      _later?.cancel();
      _later = Timer(const Duration(milliseconds: 260), () {
        if (mounted && gen == _gen) {
          _dot.animateTo(
            1,
            duration: const Duration(milliseconds: 420),
            curve: EdmnMotionSpec.spring,
          );
        }
      });
    }
  }

  @override
  void dispose() {
    _later?.cancel();
    _move.dispose();
    _dot.dispose();
    super.dispose();
  }

  void _toggle() {
    HapticFeedback.selectionClick();
    widget.onChanged?.call(!widget.value);
  }

  @override
  Widget build(BuildContext context) {
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final enabled = widget.onChanged != null;
    return Semantics(
      toggled: widget.value,
      enabled: enabled,
      label: widget.semanticLabel,
      onTap: enabled ? _toggle : null,
      child: ExcludeSemantics(
        child: EdmnPressScale(
          pressedScale: .96,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: enabled ? _toggle : null,
            child: Opacity(
              opacity: enabled ? 1 : .5,
              child: SizedBox(
                width: EdmnInkSwitch.width,
                height: EdmnInkSwitch.height,
                child: AnimatedBuilder(
                  animation: Listenable.merge([_move, _dot]),
                  builder: (context, _) => CustomPaint(
                    painter: _InkPainter(
                      move: _spring.value,
                      flood: Curves.easeOut.transform(
                        _move.value.clamp(0.0, 1.0),
                      ),
                      dot: _dot.value,
                      color: widget.activeColor,
                      rtl: rtl,
                    ),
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

class _InkPainter extends CustomPainter {
  _InkPainter({
    required this.move,
    required this.flood,
    required this.dot,
    required this.color,
    required this.rtl,
  });

  final double move; // 0 off, 1 on, overshoots
  final double flood; // 0..1
  final double dot; // 1 = drop shown
  final Color color;
  final bool rtl;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final track = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(h / 2),
    );
    canvas.save();
    if (rtl) {
      canvas.translate(w, 0);
      canvas.scale(-1, 1);
    }
    canvas.drawRRect(track, Paint()..color = EdmnColors.border);
    canvas.save();
    canvas.clipRRect(track);
    // Ink flood: a circle that grows from the knob's off position to cover the track once on.
    final radius = flood * 80;
    if (radius > 0.5) {
      final cx = 23 + (61 - 23) * flood;
      canvas.drawCircle(Offset(cx, h / 2), radius, Paint()..color = color);
    }
    canvas.restore();
    // Knob.
    final left = 5 + 38 * move;
    final knob = Offset(left + 18, h / 2);
    canvas.drawCircle(
      knob.translate(0, 1.5),
      18,
      Paint()
        ..color = const Color(0x330B1340)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
    );
    canvas.drawCircle(knob, 18, Paint()..color = Colors.white);
    // Ink drop inside the knob: a rounded blob that collapses when switched on.
    if (dot > 0.01) {
      final r = 6.0 * dot;
      final rect = Rect.fromCenter(center: knob, width: r * 2, height: r * 2);
      canvas.drawRRect(
        RRect.fromRectAndCorners(
          rect,
          topLeft: Radius.elliptical(r, r * .58),
          topRight: Radius.elliptical(r, r * .58),
          bottomLeft: Radius.elliptical(r, r * .42),
          bottomRight: Radius.elliptical(r, r * .42),
        ),
        Paint()..color = color,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_InkPainter o) =>
      o.move != move ||
      o.flood != flood ||
      o.dot != dot ||
      o.color != color ||
      o.rtl != rtl;
}
