import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../l10n/edmn_localizations.dart';
import '../theme.dart';
import 'motion_core.dart';

/// Drop-in for `EdmnQuantityStepper` (same constructor, same pill, same 36 px buttons, same keys `qty-inc` and
/// `qty-dec`, same labels, same busy spinner). Only the number changes: it rolls like an odometer reel (up when the
/// value rises, down when it falls) instead of swapping. One tap is one change: there is no hold-to-repeat, so a screen
/// that makes a server call per change never gets a burst of calls. Reduced motion: the number swaps at once.
class EdmnMotionQuantityStepper extends StatefulWidget {
  const EdmnMotionQuantityStepper({
    super.key,
    required this.value,
    this.onChanged,
    this.min = 1,
    this.max = 99,
    this.busy = false,
  });
  final int value;
  final ValueChanged<int>? onChanged;
  final int min;
  final int max;
  final bool busy;

  @override
  State<EdmnMotionQuantityStepper> createState() =>
      _EdmnMotionQuantityStepperState();
}

class _EdmnMotionQuantityStepperState extends State<EdmnMotionQuantityStepper> {
  bool _rising = true;

  @override
  void didUpdateWidget(EdmnMotionQuantityStepper old) {
    super.didUpdateWidget(old);
    if (old.value != widget.value) _rising = widget.value > old.value;
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onChanged != null && !widget.busy;
    final t = EdmnLocalizations.of(context);
    Widget btn(IconData i, int next, String key) => SizedBox.square(
      dimension: 36,
      child: IconButton(
        key: Key(key),
        padding: EdgeInsets.zero,
        iconSize: EdmnSizes.iconSm,
        color: EdmnColors.textPrimary,
        disabledColor: EdmnColors.disabled,
        icon: Icon(
          i,
          semanticLabel: key == 'qty-inc' ? t.qtyIncrease : t.qtyDecrease,
        ),
        onPressed: enabled && next >= widget.min && next <= widget.max
            ? () {
                HapticFeedback.selectionClick();
                widget.onChanged!(next);
              }
            : null,
      ),
    );
    final d = EdmnMotionSpec.scaled(context, const Duration(milliseconds: 380));
    return Container(
      decoration: BoxDecoration(
        color: EdmnColors.surface,
        border: Border.all(color: EdmnColors.border),
        borderRadius: BorderRadius.circular(EdmnRadii.chip),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          btn(Icons.add_rounded, widget.value + 1, 'qty-inc'),
          SizedBox(
            width: 28,
            child: widget.busy
                ? const Center(
                    child: SizedBox.square(
                      dimension: 14,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  )
                : ClipRect(
                    child: AnimatedSwitcher(
                      duration: d,
                      switchInCurve: EdmnMotionSpec.spring,
                      switchOutCurve: Curves.easeIn,
                      layoutBuilder: (current, previous) => Stack(
                        alignment: Alignment.center,
                        children: [...previous, ?current],
                      ),
                      transitionBuilder: (child, a) {
                        final incoming =
                            child.key == ValueKey<int>(widget.value);
                        final from = incoming
                            ? (_rising ? 1.0 : -1.0)
                            : (_rising ? -1.0 : 1.0);
                        return SlideTransition(
                          position: Tween(
                            begin: Offset(0, from),
                            end: Offset.zero,
                          ).animate(a),
                          child: FadeTransition(opacity: a, child: child),
                        );
                      },
                      child: Text(
                        '${widget.value}',
                        key: ValueKey<int>(widget.value),
                        textAlign: TextAlign.center,
                        style: EdmnType.bodyStrong.copyWith(
                          color: EdmnColors.textPrimary,
                        ),
                      ),
                    ),
                  ),
          ),
          btn(Icons.remove_rounded, widget.value - 1, 'qty-dec'),
        ],
      ),
    );
  }
}
