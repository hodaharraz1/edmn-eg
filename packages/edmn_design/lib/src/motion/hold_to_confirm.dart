import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../tokens.dart';
import 'motion_core.dart';

/// Hold to Confirm: a destructive action that needs a deliberate press. While held, a fill sweeps across the button
/// over 1.1 s and the label trembles from 55 % on. Let go early and the fill springs back; hold to the end and the
/// button shrinks to a circle with a drawn check, then resets after 1.8 s. A quick tap shows a hint.
class EdmnHoldToConfirm extends StatefulWidget {
  const EdmnHoldToConfirm({
    super.key,
    required this.label,
    required this.onConfirmed,
    this.hint = '',
    this.doneLabel = '',
    this.icon = Icons.delete_outline_rounded,
    this.color = EdmnColors.error,
    this.holdDuration = const Duration(milliseconds: 1100),
  });

  final String label;

  /// Shown under the button after a tap that was too short.
  final String hint;

  /// Screen-reader label once confirmed.
  final String doneLabel;
  final IconData icon;
  final Color color;
  final Duration holdDuration;
  final VoidCallback onConfirmed;

  @override
  State<EdmnHoldToConfirm> createState() => _EdmnHoldToConfirmState();
}

enum _HoldPhase { idle, holding, done }

class _EdmnHoldToConfirmState extends State<EdmnHoldToConfirm>
    with TickerProviderStateMixin {
  late final AnimationController _fill = AnimationController(
    vsync: this,
    duration: widget.holdDuration,
  );
  late final AnimationController _tremble = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 110),
  );
  _HoldPhase _phase = _HoldPhase.idle;
  bool _hintVisible = false;
  DateTime? _started;
  Timer? _resetTimer;
  Timer? _hintTimer;
  Timer? _trembleTimer;

  @override
  void dispose() {
    _fill.dispose();
    _tremble.dispose();
    _resetTimer?.cancel();
    _hintTimer?.cancel();
    _trembleTimer?.cancel();
    super.dispose();
  }

  void _start() {
    if (_phase != _HoldPhase.idle) return;
    setState(() => _phase = _HoldPhase.holding);
    _started = DateTime.now();
    _fill.stop();
    if (!EdmnMotionSpec.enabled(context)) {
      _fill.value = 1;
      _finish();
      return;
    }
    _fill.animateTo(1, curve: const Cubic(.45, 0, .6, 1)).whenComplete(() {
      if (_phase == _HoldPhase.holding && _fill.value >= 1) _finish();
    });
    _trembleTimer = Timer(widget.holdDuration * .55, () {
      if (mounted && _phase == _HoldPhase.holding) {
        _tremble.repeat(reverse: true);
      }
    });
  }

  void _release() {
    if (_phase != _HoldPhase.holding) return;
    if (_fill.value >= 1) {
      _finish(); // the fill reached the end on the same frame as the release
      return;
    }
    _trembleTimer?.cancel();
    _tremble.stop();
    _tremble.value = 0;
    setState(() => _phase = _HoldPhase.idle);
    _fill.animateBack(
      0,
      duration: EdmnMotionSpec.scaled(
        context,
        const Duration(milliseconds: 480),
      ),
      curve: EdmnMotionSpec.settle,
    );
    final held = DateTime.now().difference(_started ?? DateTime.now());
    if (held < const Duration(milliseconds: 240) && widget.hint.isNotEmpty) {
      setState(() => _hintVisible = true);
      _hintTimer?.cancel();
      _hintTimer = Timer(const Duration(milliseconds: 1400), () {
        if (mounted) setState(() => _hintVisible = false);
      });
    }
  }

  void _finish() {
    if (_phase != _HoldPhase.holding) return;
    _trembleTimer?.cancel();
    _tremble.stop();
    _tremble.value = 0;
    HapticFeedback.mediumImpact();
    setState(() => _phase = _HoldPhase.done);
    widget.onConfirmed();
    _resetTimer?.cancel();
    _resetTimer = Timer(const Duration(milliseconds: 1800), () {
      if (!mounted) return;
      setState(() => _phase = _HoldPhase.idle);
      _fill.animateBack(
        0,
        duration: EdmnMotionSpec.scaled(
          context,
          const Duration(milliseconds: 480),
        ),
        curve: Curves.easeOut,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final done = _phase == _HoldPhase.done;
    final on = EdmnMotionSpec.enabled(context);
    final c = widget.color;
    return Semantics(
      button: true,
      label: done && widget.doneLabel.isNotEmpty
          ? widget.doneLabel
          : widget.label,
      onLongPress: done ? null : _finishFromSemantics,
      child: ExcludeSemantics(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Raw pointer events: a tap or long-press recogniser would cancel a long hold midway.
            Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: (_) => _start(),
              onPointerUp: (_) => _release(),
              onPointerCancel: (_) => _release(),
              child: AnimatedScale(
                scale: _phase == _HoldPhase.holding ? .965 : 1,
                duration: EdmnMotionSpec.scaled(
                  context,
                  const Duration(milliseconds: 250),
                ),
                curve: EdmnMotionSpec.spring,
                child: AnimatedContainer(
                  duration: EdmnMotionSpec.scaled(
                    context,
                    const Duration(milliseconds: 550),
                  ),
                  curve: EdmnMotionSpec.spring,
                  width: done ? 50 : 168,
                  height: 50,
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    color: done ? c : Colors.white,
                    borderRadius: BorderRadius.circular(25),
                    border: Border.all(color: c.withValues(alpha: .32)),
                  ),
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Positioned.fill(
                        child: AnimatedBuilder(
                          animation: _fill,
                          builder: (context, _) => Align(
                            alignment: AlignmentDirectional.centerStart,
                            child: FractionallySizedBox(
                              widthFactor: done
                                  ? 0
                                  : _fill.value.clamp(0.0, 1.0),
                              heightFactor: 1,
                              child: ColoredBox(
                                color: c.withValues(alpha: .12),
                              ),
                            ),
                          ),
                        ),
                      ),
                      AnimatedBuilder(
                        animation: _tremble,
                        builder: (context, child) => Transform.translate(
                          offset: Offset((_tremble.value - .5) * 1.2, 0),
                          child: child,
                        ),
                        child: AnimatedOpacity(
                          duration: EdmnMotionSpec.scaled(
                            context,
                            const Duration(milliseconds: 200),
                          ),
                          opacity: done ? 0 : 1,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(widget.icon, size: 18, color: c),
                              const SizedBox(width: 7),
                              Flexible(
                                child: Text(
                                  widget.label,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: c,
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      TweenAnimationBuilder<double>(
                        tween: Tween(begin: 0, end: done ? 1 : 0),
                        duration: done && on
                            ? const Duration(milliseconds: 400)
                            : Duration.zero,
                        curve: EdmnMotionSpec.ease,
                        builder: (context, t, _) => CustomPaint(
                          size: const Size(22, 22),
                          painter: _CheckPainter(t, Colors.white),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            AnimatedOpacity(
              duration: EdmnMotionSpec.scaled(
                context,
                const Duration(milliseconds: 250),
              ),
              opacity: _hintVisible ? 1 : 0,
              child: Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(
                  widget.hint,
                  style: const TextStyle(
                    fontSize: 12,
                    color: EdmnColors.textSecondary,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Screen-reader users cannot hold; their long-press action confirms directly.
  void _finishFromSemantics() {
    if (_phase != _HoldPhase.idle) return;
    setState(() => _phase = _HoldPhase.holding);
    _finish();
  }
}

class _CheckPainter extends CustomPainter {
  _CheckPainter(this.t, this.color);
  final double t;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (t <= 0) return;
    final s = size.width / 24;
    final path = Path()
      ..moveTo(5 * s, 12.5 * s)
      ..lineTo(9.5 * s, 17 * s)
      ..lineTo(19 * s, 7.5 * s);
    final m = path.computeMetrics().first;
    canvas.drawPath(
      m.extractPath(0, m.length * t),
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4 * s
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_CheckPainter o) => o.t != t || o.color != color;
}
