import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../tokens.dart';
import 'motion_core.dart';

/// Pebble Rating: five organic pebbles instead of stars. Choosing a rating fills that many pebbles and each one hops
/// in turn (380 ms, 45 ms apart, a squash on the way up). Controlled: the parent owns [value] (0 = none, 1..5).
class EdmnPebbleRating extends StatefulWidget {
  const EdmnPebbleRating({
    super.key,
    required this.value,
    required this.onChanged,
    this.words = const ['', '', '', '', '', ''],
    this.color = EdmnColors.primary,
  }) : assert(words.length == 6);

  final int value;
  final ValueChanged<int> onChanged;

  /// Word for each value, index 0 = no rating. Shown under the pebbles as "3 / 5 . word".
  final List<String> words;
  final Color color;

  @override
  State<EdmnPebbleRating> createState() => _EdmnPebbleRatingState();
}

class _EdmnPebbleRatingState extends State<EdmnPebbleRating>
    with SingleTickerProviderStateMixin {
  late final AnimationController _hop = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 380 + 4 * 45),
  );
  int _hopTo = 0;

  static const _shapes = <List<double>>[
    [.52, .48, .46, .54, .60, .55, .45, .40],
    [.45, .55, .58, .42, .50, .62, .38, .50],
    [.58, .42, .50, .50, .46, .52, .48, .54],
    [.48, .52, .42, .58, .58, .44, .56, .42],
    [.55, .45, .52, .48, .42, .58, .42, .58],
  ];

  @override
  void didUpdateWidget(EdmnPebbleRating old) {
    super.didUpdateWidget(old);
    if (old.value != widget.value &&
        widget.value > 0 &&
        EdmnMotionSpec.enabled(context)) {
      _hopTo = widget.value;
      _hop.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _hop.dispose();
    super.dispose();
  }

  /// 0..1 progress of pebble [i] (0-based) within its own 380 ms hop.
  double _progress(int i) {
    if (!_hop.isAnimating || i >= _hopTo) return -1;
    final ms = _hop.value * _hop.duration!.inMilliseconds - i * 45;
    return (ms / 380).clamp(0.0, 1.0);
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      value: widget.value == 0 ? null : '${widget.value} / 5',
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedBuilder(
            animation: _hop,
            builder: (context, _) => Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 0; i < 5; i++)
                  Semantics(
                    button: true,
                    selected: i < widget.value,
                    label: '${i + 1} / 5',
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () {
                        HapticFeedback.selectionClick();
                        widget.onChanged(i + 1);
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 3.5,
                          vertical: 12,
                        ),
                        child: _pebble(i),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          SizedBox(
            height: 20,
            child: Text(
              widget.value == 0
                  ? ''
                  : '${widget.value} / 5 \u00b7 ${widget.words[widget.value]}',
              style: const TextStyle(
                fontSize: 13,
                color: EdmnColors.textSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _pebble(int i) {
    final p = _progress(i);
    var dy = 0.0, sx = 1.0, sy = 1.0;
    if (p >= 0) {
      final t = const Cubic(.3, .7, .4, 1.4).transform(p);
      final bump = 1 - (2 * t - 1).abs(); // 0 -> 1 -> 0 across the hop
      dy = -7 * bump;
      sx = 1 + .12 * bump;
      sy = 1 - .1 * bump;
    }
    final s = _shapes[i];
    return Transform.translate(
      offset: Offset(0, dy),
      child: Transform.scale(
        scaleX: sx,
        scaleY: sy,
        child: AnimatedContainer(
          duration: EdmnMotionSpec.scaled(
            context,
            const Duration(milliseconds: 250),
          ),
          width: 28,
          height: 24,
          decoration: BoxDecoration(
            color: i < widget.value ? widget.color : EdmnColors.border,
            borderRadius: BorderRadius.only(
              topLeft: Radius.elliptical(28 * s[0], 24 * s[4]),
              topRight: Radius.elliptical(28 * s[1], 24 * s[5]),
              bottomRight: Radius.elliptical(28 * s[2], 24 * s[6]),
              bottomLeft: Radius.elliptical(28 * s[3], 24 * s[7]),
            ),
          ),
        ),
      ),
    );
  }
}
