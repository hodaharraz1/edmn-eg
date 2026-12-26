import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';

import '../tokens.dart';
import 'motion_core.dart';

/// Swipe to Confirm: drag the knob along the track to confirm. Past 88 % (or a fast flick past 32 %) it confirms and
/// the knob swaps its arrow for a check; short of that it springs back. Past the end it resists (rubber band). Resets
/// after 1.6 s. The knob also confirms from a screen reader's activate action, since dragging is not accessible.
class EdmnSwipeToConfirm extends StatefulWidget {
  const EdmnSwipeToConfirm({
    super.key,
    required this.label,
    required this.onConfirmed,
    this.width = 240,
    this.color = EdmnColors.primary,
  });

  final String label;
  final VoidCallback onConfirmed;
  final double width;
  final Color color;

  @override
  State<EdmnSwipeToConfirm> createState() => _EdmnSwipeToConfirmState();
}

class _EdmnSwipeToConfirmState extends State<EdmnSwipeToConfirm>
    with SingleTickerProviderStateMixin {
  static const _h = 52.0, _knob = 44.0;
  late final AnimationController _c = AnimationController.unbounded(
    vsync: this,
  );
  bool _done = false, _drag = false;
  double _x = 0;
  Future<void>? _reset;

  double get _max => widget.width - 52;
  bool get _rtl => Directionality.of(context) == TextDirection.rtl;

  static const _spring = SpringDescription(
    mass: 1,
    stiffness: 394,
    damping: 30,
  );

  @override
  void initState() {
    super.initState();
    _c.addListener(() {
      if (!_drag) setState(() => _x = _c.value);
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _springTo(double target, [double v = 0]) {
    if (!EdmnMotionSpec.enabled(context)) {
      _c.value = target;
      return;
    }
    _c.value = _x;
    _c.animateWith(SpringSimulation(_spring, _x, target, v));
  }

  double _rubber(double x) {
    if (x < 0) return -math.sqrt(-x) * math.sqrt(20) * .5;
    if (x > _max) return _max + math.sqrt(x - _max) * math.sqrt(20) * .5;
    return x;
  }

  void _confirm() {
    if (_done) return;
    HapticFeedback.mediumImpact();
    setState(() => _done = true);
    _springTo(_max);
    widget.onConfirmed();
    final ticket = _reset = Future<void>.delayed(
      const Duration(milliseconds: 1600),
    );
    ticket.then((_) {
      if (!mounted || _reset != ticket) return;
      setState(() => _done = false);
      _springTo(0);
    });
  }

  @override
  Widget build(BuildContext context) {
    final progress = (_x / _max).clamp(0.0, 1.0);
    final sign = _rtl ? -1.0 : 1.0;
    return Semantics(
      button: true,
      label: widget.label,
      onTap: _done ? null : _confirm,
      child: ExcludeSemantics(
        child: SizedBox(
          width: widget.width,
          height: _h,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(_h / 2),
            child: Stack(
              children: [
                Positioned.fill(child: ColoredBox(color: EdmnColors.border)),
                Positioned.fill(
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: FractionallySizedBox(
                      widthFactor: .23 + .77 * progress,
                      heightFactor: 1,
                      child: ColoredBox(
                        color: widget.color.withValues(alpha: .12),
                      ),
                    ),
                  ),
                ),
                PositionedDirectional(
                  start: 64,
                  end: 0,
                  top: 0,
                  bottom: 0,
                  child: Opacity(
                    opacity: 1 - progress,
                    child: Center(
                      child: Text(
                        widget.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: EdmnColors.textSecondary,
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: _rtl ? null : 4 + _x,
                  right: _rtl ? 4 + _x : null,
                  top: 4,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onHorizontalDragStart: (_) {
                      if (_done) return;
                      _c.stop();
                      _drag = true;
                    },
                    onHorizontalDragUpdate: (d) {
                      if (!_drag) return;
                      setState(() => _x = _rubber(_x + d.delta.dx * sign));
                    },
                    onHorizontalDragEnd: (d) {
                      if (!_drag) return;
                      _drag = false;
                      final v = d.velocity.pixelsPerSecond.dx * sign;
                      if (_x >= _max * .88 ||
                          (_x > _max * .32 &&
                              v > 450 &&
                              _x + v * .12 >= _max)) {
                        _confirm();
                      } else {
                        _springTo(0, v * .4);
                      }
                    },
                    onHorizontalDragCancel: () {
                      if (_drag) {
                        _drag = false;
                        _springTo(0);
                      }
                    },
                    child: AnimatedScale(
                      scale: _drag ? .96 : 1,
                      duration: EdmnMotionSpec.scaled(
                        context,
                        const Duration(milliseconds: 130),
                      ),
                      curve: EdmnMotionSpec.settle,
                      child: Container(
                        width: _knob,
                        height: _knob,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: widget.color,
                        ),
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            AnimatedOpacity(
                              duration: EdmnMotionSpec.scaled(
                                context,
                                const Duration(milliseconds: 200),
                              ),
                              opacity: _done ? 0 : 1,
                              child: Icon(
                                // arrow_forward mirrors itself in RTL, so it points the way the knob travels
                                Icons.arrow_forward_rounded,
                                color: Colors.white,
                                size: 22,
                              ),
                            ),
                            AnimatedScale(
                              duration: EdmnMotionSpec.scaled(
                                context,
                                const Duration(milliseconds: 300),
                              ),
                              curve: EdmnMotionSpec.spring,
                              scale: _done ? 1 : .4,
                              child: AnimatedOpacity(
                                duration: EdmnMotionSpec.scaled(
                                  context,
                                  const Duration(milliseconds: 200),
                                ),
                                opacity: _done ? 1 : 0,
                                child: const Icon(
                                  Icons.check_rounded,
                                  color: Colors.white,
                                  size: 22,
                                ),
                              ),
                            ),
                          ],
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
    );
  }
}
