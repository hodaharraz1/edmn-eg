import 'package:flutter/widgets.dart';

/// PKG-MOTION-01: shared curves and helpers for the EDMN motion widgets.
///
/// The widgets re-implement the behaviour (interaction, timing, easing) of the MIT-licensed "UI Moments" gallery by
/// Guanmo (https://github.com/guanmo-ai/ui-moments). No code or asset from that project is copied; only the numbers
/// that describe the motion are reused. See docs/mobile/MOTION.md.
abstract final class EdmnMotionSpec {
  /// Overshooting spring used for knobs, pops and width changes (UI Moments `--spring`).
  static const spring = Cubic(.3, 1.45, .5, 1);

  /// Soft ease-out (UI Moments `--ease`).
  static const ease = Cubic(.16, 1, .3, 1);

  /// Fast ease for press feedback (UI Moments `--press-ease`).
  static const press = Cubic(.2, .8, .2, 1);

  /// Gentle overshoot on release (UI Moments `--return-ease`).
  static const settle = Cubic(.2, .9, .34, 1.16);

  /// Press feedback duration. Zero when reduced motion is on.
  static const pressDuration = Duration(milliseconds: 45);

  /// False when the OS asks for reduced motion. Every widget then jumps to its end state instead of animating.
  static bool enabled(BuildContext context) =>
      !MediaQuery.disableAnimationsOf(context);

  static Duration scaled(BuildContext context, Duration d) =>
      enabled(context) ? d : Duration.zero;
}

/// Scales its child to [pressedScale] while a pointer is down, then springs back. Does not take part in gestures:
/// it only watches the pointer.
class EdmnPressScale extends StatefulWidget {
  const EdmnPressScale({
    super.key,
    required this.child,
    this.pressedScale = .95,
  });

  final Widget child;
  final double pressedScale;

  @override
  State<EdmnPressScale> createState() => _EdmnPressScaleState();
}

class _EdmnPressScaleState extends State<EdmnPressScale> {
  bool _down = false;

  void _set(bool v) {
    if (_down != v) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) {
    final on = EdmnMotionSpec.enabled(context);
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) => _set(true),
      onPointerUp: (_) => _set(false),
      onPointerCancel: (_) => _set(false),
      child: AnimatedScale(
        scale: _down ? widget.pressedScale : 1,
        duration: on
            ? (_down
                  ? const Duration(milliseconds: 100)
                  : const Duration(milliseconds: 350))
            : Duration.zero,
        curve: _down ? EdmnMotionSpec.press : EdmnMotionSpec.spring,
        child: widget.child,
      ),
    );
  }
}
