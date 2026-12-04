import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../tokens.dart';
import 'motion_core.dart';

/// Paper Plane Send: a send button. On tap the plane folds out of the pill (560 ms, up and away), the button turns
/// white with the label [doneLabel], and after 1.6 s a new plane flies back in (480 ms). Calls [onSend] once per tap;
/// taps while it shows the done state are ignored.
class EdmnPaperPlaneSend extends StatefulWidget {
  const EdmnPaperPlaneSend({
    super.key,
    required this.label,
    required this.doneLabel,
    required this.onSend,
    this.color = EdmnColors.primary,
  });

  final String label;
  final String doneLabel;
  final VoidCallback onSend;
  final Color color;

  @override
  State<EdmnPaperPlaneSend> createState() => _EdmnPaperPlaneSendState();
}

class _EdmnPaperPlaneSendState extends State<EdmnPaperPlaneSend>
    with TickerProviderStateMixin {
  late final AnimationController _out = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 560),
  );
  late final AnimationController _in = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 480),
  );
  bool _busy = false;
  Timer? _timer;

  @override
  void dispose() {
    _out.dispose();
    _in.dispose();
    _timer?.cancel();
    super.dispose();
  }

  void _tap() {
    if (_busy) return;
    HapticFeedback.lightImpact();
    setState(() => _busy = true);
    widget.onSend();
    final motion = EdmnMotionSpec.enabled(context);
    _in.value = 0;
    if (motion) _out.forward(from: 0);
    _timer = Timer(const Duration(milliseconds: 1600), () {
      if (!mounted) return;
      setState(() => _busy = false);
      if (motion) {
        _out.value = 0;
        _in.forward(from: 0);
      }
    });
  }

  /// Plane transform for the current phase. Directions flip in RTL so the plane flies toward the reading end.
  Widget _plane(bool rtl) {
    return AnimatedBuilder(
      animation: Listenable.merge([_out, _in]),
      builder: (context, _) {
        var dx = 0.0, dy = 0.0, rot = 0.0, sc = 1.0, op = 1.0;
        if (_out.isAnimating || (_busy && _out.value > 0)) {
          final t = const Cubic(.5, 0, .75, 0).transform(_out.value);
          // keyframes: 0 -> (0,0), .2 -> (-4,3,8deg), 1 -> (70,-46,-14deg,.5,0)
          if (_out.value < .2) {
            final k = _out.value / .2;
            dx = -4 * k;
            dy = 3 * k;
            rot = 8 * k;
          } else {
            final k = t;
            dx = -4 + 74 * k;
            dy = 3 - 49 * k;
            rot = 8 - 22 * k;
            sc = 1 - .5 * k;
            op = 1 - k;
          }
        } else if (_in.isAnimating) {
          final k = const Cubic(.2, .8, .3, 1.15).transform(_in.value);
          dx = -60 * (1 - k);
          dy = 18 * (1 - k);
          rot = 10 * (1 - k);
          sc = .6 + .4 * k;
          op = k.clamp(0.0, 1.0);
        } else if (_busy) {
          op = 0;
        }
        return Opacity(
          opacity: op.clamp(0.0, 1.0),
          child: Transform.translate(
            offset: Offset(rtl ? -dx : dx, dy),
            child: Transform.rotate(
              angle: (rtl ? -rot : rot) * math.pi / 180,
              child: Transform.scale(
                scale: sc,
                child: Transform.flip(
                  flipX: rtl,
                  child: Icon(
                    Icons.send_rounded,
                    size: 18,
                    color: _busy ? widget.color : Colors.white,
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final d = EdmnMotionSpec.scaled(context, const Duration(milliseconds: 350));
    return Semantics(
      button: true,
      liveRegion: true,
      label: _busy ? widget.doneLabel : widget.label,
      onTap: _busy ? null : _tap,
      child: ExcludeSemantics(
        child: EdmnPressScale(
          pressedScale: .95,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _tap,
            child: AnimatedContainer(
              duration: d,
              constraints: const BoxConstraints(minWidth: 120),
              height: 46,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              decoration: BoxDecoration(
                color: _busy ? Colors.white : widget.color,
                borderRadius: BorderRadius.circular(23),
                border: Border.all(color: widget.color),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  AnimatedContainer(
                    duration: d,
                    curve: EdmnMotionSpec.spring,
                    width: _busy ? 0 : 18,
                    margin: EdgeInsetsDirectional.only(end: _busy ? 0 : 9),
                    child: OverflowBox(
                      maxWidth: 18,
                      minWidth: 0,
                      child: _plane(rtl),
                    ),
                  ),
                  Text(
                    _busy ? widget.doneLabel : widget.label,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: _busy ? widget.color : Colors.white,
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
