import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../tokens.dart';
import 'motion_core.dart';

/// Odometer Stepper: a quantity stepper whose digits roll like an odometer. Tap changes by one; hold repeats,
/// starting every 140 ms and speeding up (x0.86 per step) down to 45 ms. Each digit rolls over 420 ms with an
/// overshoot. 9 to 0 keeps rolling up and 0 to 9 rolls back down. At the limit the reels nudge sideways.
///
/// Controlled: the parent owns [value] and updates it in [onChanged].
class EdmnOdometerStepper extends StatefulWidget {
  const EdmnOdometerStepper({
    super.key,
    required this.value,
    required this.onChanged,
    this.min = 0,
    this.max = 99,
    this.decreaseLabel = '-',
    this.increaseLabel = '+',
  }) : assert(max <= 99 && min >= 0 && min <= max);

  final int value;
  final int min;
  final int max;
  final ValueChanged<int> onChanged;
  final String decreaseLabel;
  final String increaseLabel;

  @override
  State<EdmnOdometerStepper> createState() => _EdmnOdometerStepperState();
}

class _EdmnOdometerStepperState extends State<EdmnOdometerStepper>
    with SingleTickerProviderStateMixin {
  late final AnimationController _nudge = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 300),
  );
  bool _rising = true;
  Timer? _delay;
  Timer? _repeat;
  int _pending = 0; // value as the parent will see it once its rebuild lands, for fast repeats

  @override
  void initState() {
    super.initState();
    _pending = widget.value;
  }

  @override
  void didUpdateWidget(EdmnOdometerStepper old) {
    super.didUpdateWidget(old);
    if (old.value != widget.value) {
      _rising = widget.value > old.value;
      _pending = widget.value;
    }
  }

  @override
  void dispose() {
    _stop();
    _nudge.dispose();
    super.dispose();
  }

  void _stop() {
    _delay?.cancel();
    _repeat?.cancel();
  }

  bool _change(int delta) {
    final next = (_pending + delta).clamp(widget.min, widget.max);
    if (next == _pending) {
      _stop();
      if (EdmnMotionSpec.enabled(context)) _nudge.forward(from: 0);
      _nudgeDir = delta > 0 ? 1.0 : -1.0;
      return false;
    }
    _pending = next;
    _rising = delta > 0;
    HapticFeedback.selectionClick();
    widget.onChanged(next);
    return true;
  }

  double _nudgeDir = 1;

  void _press(int delta) {
    _change(delta);
    var interval = 140.0;
    void tick() {
      if (!_change(delta)) return;
      interval = math.max(45, interval * .86);
      _repeat = Timer(Duration(milliseconds: interval.round()), tick);
    }

    _delay = Timer(const Duration(milliseconds: 420), () {
      _repeat = Timer(Duration(milliseconds: interval.round()), tick);
    });
  }

  @override
  Widget build(BuildContext context) {
    final digits = widget.value.toString().padLeft(2, '0');
    return Row(
      mainAxisSize: MainAxisSize.min,
      textDirection:
          TextDirection.ltr, // digits and the minus / plus order never mirror
      children: [
        _StepButton(
          icon: Icons.remove_rounded,
          label: widget.decreaseLabel,
          disabled: widget.value <= widget.min,
          onDown: () => _press(-1),
          onUp: _stop,
        ),
        const SizedBox(width: 14),
        AnimatedBuilder(
          animation: _nudge,
          builder: (context, child) {
            // 0 -> +4 -> -2 -> 0, eased.
            final t = Curves.easeOut.transform(_nudge.value);
            final x = _nudge.isAnimating
                ? _nudgeDir * 4 * math.sin(t * math.pi * 2) * (1 - t * .5)
                : 0.0;
            return Transform.translate(offset: Offset(x, 0), child: child);
          },
          child: Semantics(
            value: '${widget.value}',
            increasedValue: '${math.min(widget.max, widget.value + 1)}',
            decreasedValue: '${math.max(widget.min, widget.value - 1)}',
            onIncrease: widget.value < widget.max ? () => _change(1) : null,
            onDecrease: widget.value > widget.min ? () => _change(-1) : null,
            child: ExcludeSemantics(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                textDirection: TextDirection.ltr,
                children: [
                  _Reel(
                    digit: int.parse(digits[0]),
                    rising: _rising,
                    dimWhenZero: true,
                  ),
                  _Reel(digit: int.parse(digits[1]), rising: _rising),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(width: 14),
        _StepButton(
          icon: Icons.add_rounded,
          label: widget.increaseLabel,
          disabled: widget.value >= widget.max,
          onDown: () => _press(1),
          onUp: _stop,
        ),
      ],
    );
  }
}

class _StepButton extends StatelessWidget {
  const _StepButton({
    required this.icon,
    required this.label,
    required this.disabled,
    required this.onDown,
    required this.onUp,
  });

  final IconData icon;
  final String label;
  final bool disabled;
  final VoidCallback onDown;
  final VoidCallback onUp;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      enabled: !disabled,
      child: ExcludeSemantics(
        child: EdmnPressScale(
          pressedScale: .9,
          child: Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: (_) => onDown(),
            onPointerUp: (_) => onUp(),
            onPointerCancel: (_) => onUp(),
            child: Opacity(
              opacity: disabled ? .35 : 1,
              child: Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                  border: Border.all(color: EdmnColors.border),
                  boxShadow: EdmnShadows.card,
                ),
                child: Icon(icon, size: 22, color: EdmnColors.textPrimary),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// One digit column: eleven cells (0-9 then 0 again) on a strip that slides in line units.
class _Reel extends StatefulWidget {
  const _Reel({
    required this.digit,
    required this.rising,
    this.dimWhenZero = false,
  });
  final int digit;
  final bool rising;
  final bool dimWhenZero;

  @override
  State<_Reel> createState() => _ReelState();
}

class _ReelState extends State<_Reel> with SingleTickerProviderStateMixin {
  static const double line = 39;
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
  );
  late int _digit = widget.digit;
  late double _from = widget.digit.toDouble();
  late double _to = widget.digit.toDouble();
  double _pos = 0; // resting position in lines (0..10)

  double get _now =>
      _from +
      (_to - _from) * const Cubic(.25, 1.35, .45, 1).transform(_c.value);

  @override
  void initState() {
    super.initState();
    _pos = widget.digit.toDouble();
    _c.addStatusListener((s) {
      if (s == AnimationStatus.completed && _pos == 10) {
        setState(() {
          _pos = 0;
          _from = 0;
          _to = 0;
          _c.value = 1;
        });
      }
    });
  }

  @override
  void didUpdateWidget(_Reel old) {
    super.didUpdateWidget(old);
    if (old.digit == widget.digit) return;
    var from = _c.isAnimating ? _now : _pos;
    if (_pos == 10) {
      _pos = 0;
      from -= 10;
    }
    var target = widget.digit.toDouble();
    if (widget.rising && widget.digit < _digit) target = 10;
    if (!widget.rising && widget.digit > _digit) from = 10;
    _digit = widget.digit;
    _pos = target;
    _from = from;
    _to = target;
    if (!EdmnMotionSpec.enabled(context) || from == target) {
      _c.value = 1;
      _from = target;
      if (target == 10) {
        _pos = 0;
        _from = 0;
        _to = 0;
      }
      return;
    }
    _c.forward(from: 0);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dim = widget.dimWhenZero && widget.digit == 0;
    return AnimatedOpacity(
      duration: EdmnMotionSpec.scaled(
        context,
        const Duration(milliseconds: 200),
      ),
      opacity: dim ? .25 : 1,
      child: SizedBox(
        width: 26,
        height: line,
        child: ClipRect(
          child: AnimatedBuilder(
            animation: _c,
            builder: (context, _) {
              final at = _c.value == 1 && !_c.isAnimating ? _to : _now;
              return OverflowBox(
                alignment: Alignment.topCenter,
                minHeight: 0,
                maxHeight: line * 12,
                child: Transform.translate(
                  offset: Offset(0, -at * line),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (var i = 0; i < 11; i++)
                        SizedBox(
                          height: line,
                          child: Center(
                            child: Text(
                              '${i % 10}',
                              textDirection: TextDirection.ltr,
                              style: const TextStyle(
                                fontSize: 30,
                                height: 1,
                                fontWeight: FontWeight.w700,
                                color: EdmnColors.textPrimary,
                                fontFeatures: [FontFeature.tabularFigures()],
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
