import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../components/floating_nav.dart' show EdmnFloatingNavItem;
import '../tokens.dart';
import 'motion_core.dart';

/// PKG-MOTION-02: the bottom navigation bar with the "Leaf Tabs" motion of UI Moments. Same frosted pill, same
/// height, same tabs, same blue circle behind the active tab, same lime icon. What changes is the feel: the circle
/// now travels to the tapped tab and flips on the way (460 ms, a lift and a slight dimming at the midpoint), and the
/// icon pops when its tab becomes active.
///
/// Drop-in for `EdmnFloatingNavigation`: same constructor, same [barHeight] and [clearanceOf], same item keys,
/// same semantics. It does not decide navigation; it only calls [onTap] with the tapped index. To go back to the
/// old bar, rename this class to `EdmnFloatingNavigation` at its one call site (customer router).
class EdmnMotionNavigation extends StatefulWidget {
  const EdmnMotionNavigation({
    super.key,
    required this.items,
    required this.currentIndex,
    required this.onTap,
  });

  final List<EdmnFloatingNavItem> items;
  final int currentIndex;
  final ValueChanged<int> onTap;

  static const double barHeight = 64;

  static double clearanceOf(BuildContext context) =>
      barHeight + EdmnSpacing.lg + MediaQuery.viewPaddingOf(context).bottom;

  @override
  State<EdmnMotionNavigation> createState() => _EdmnMotionNavigationState();
}

class _EdmnMotionNavigationState extends State<EdmnMotionNavigation>
    with SingleTickerProviderStateMixin {
  static const _circle = 44.0;
  late final AnimationController _flip = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 460),
  );
  late int _from = widget.currentIndex;
  late int _to = widget.currentIndex;

  @override
  void didUpdateWidget(EdmnMotionNavigation old) {
    super.didUpdateWidget(old);
    if (old.currentIndex == widget.currentIndex) return;
    _from = old.currentIndex;
    _to = widget.currentIndex;
    if (EdmnMotionSpec.enabled(context)) {
      _flip.forward(from: 0);
    } else {
      _flip.value = 1;
    }
  }

  @override
  void dispose() {
    _flip.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final padding = MediaQuery.viewPaddingOf(context);
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final n = widget.items.length;
    // Same arithmetic as the old bar: label height decides where the circle sits in the 62 px inner height.
    final labelH =
        (EdmnType.caption.fontSize ?? 12) *
        (EdmnType.caption.height ?? 1.3) *
        MediaQuery.textScalerOf(context).scale(1);
    final column = _circle + 2 + labelH;
    final top =
        math.max(0.0, (EdmnMotionNavigation.barHeight - 2 - column) / 2) + 1;
    return Padding(
      padding: EdgeInsetsDirectional.fromSTEB(
        EdmnSpacing.md,
        0,
        EdmnSpacing.md,
        EdmnSpacing.sm + padding.bottom,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(EdmnRadii.chip),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
          child: Container(
            height: EdmnMotionNavigation.barHeight,
            decoration: BoxDecoration(
              color: EdmnColors.surface.withValues(alpha: 0.82),
              borderRadius: BorderRadius.circular(EdmnRadii.chip),
              border: Border.all(
                color: EdmnColors.surface.withValues(alpha: 0.9),
              ),
              boxShadow: EdmnShadows.floating,
            ),
            child: LayoutBuilder(
              builder: (context, box) {
                final inner = box.maxWidth - 2; // the 1 px border on each side
                final slot = inner / n;
                double centerOf(int i) =>
                    (rtl ? (n - 1 - i) : i) * slot + slot / 2 + 1;
                return Stack(
                  children: [
                    AnimatedBuilder(
                      animation: _flip,
                      builder: (context, _) {
                        final t = const Cubic(
                          .45,
                          .05,
                          .25,
                          1,
                        ).transform(_flip.value);
                        final x =
                            centerOf(_from) +
                            (centerOf(_to) - centerOf(_from)) * t;
                        final dir = (_to > _from) != rtl
                            ? -1.0
                            : 1.0; // turns against the direction of travel
                        final mid = math.sin(
                          t * math.pi,
                        ); // 0 at the ends, 1 in the middle
                        final m = Matrix4.identity()
                          ..setEntry(3, 2, 1 / 260)
                          ..rotateY(dir * math.pi * t)
                          ..scaleByDouble(1.0, 1 + .08 * mid, 1.0, 1.0);
                        return Positioned(
                          left: x - _circle / 2,
                          top: top,
                          child: Transform(
                            alignment: Alignment.center,
                            transform: m,
                            child: Container(
                              width: _circle,
                              height: _circle,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: Color.lerp(
                                  EdmnColors.primary,
                                  EdmnColors.primaryDeep,
                                  .45 * mid,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: EdmnColors.primary.withValues(
                                      alpha: .45,
                                    ),
                                    blurRadius: 12,
                                    offset: const Offset(0, 4),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                    Row(
                      children: [
                        for (var i = 0; i < n; i++)
                          Expanded(
                            child: _Tab(
                              item: widget.items[i],
                              selected: i == widget.currentIndex,
                              onTap: () {
                                HapticFeedback.selectionClick();
                                widget.onTap(i);
                              },
                            ),
                          ),
                      ],
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _Tab extends StatefulWidget {
  const _Tab({required this.item, required this.selected, required this.onTap});
  final EdmnFloatingNavItem item;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_Tab> createState() => _TabState();
}

class _TabState extends State<_Tab> with SingleTickerProviderStateMixin {
  late final AnimationController _pop = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
  );

  @override
  void didUpdateWidget(_Tab old) {
    super.didUpdateWidget(old);
    if (!old.selected && widget.selected && EdmnMotionSpec.enabled(context)) {
      _pop.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _pop.dispose();
    super.dispose();
  }

  double get _scale => _pop.isAnimating
      ? 1 - .22 * math.sin(math.pi * Curves.easeOut.transform(_pop.value))
      : 1;

  /// The lime icon only appears once the circle has mostly arrived (lime on the white bar alone is 1.09:1).
  Color get _iconColor {
    if (!widget.selected) return EdmnColors.sunburstText;
    if (!_pop.isAnimating) return EdmnColors.accent;
    return Color.lerp(
      EdmnColors.sunburstText,
      EdmnColors.accent,
      ((_pop.value - .35) / .3).clamp(0.0, 1.0),
    )!;
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final selected = widget.selected;
    return Semantics(
      selected: selected,
      button: true,
      label: item.label,
      child: InkWell(
        key: item.key,
        onTap: widget.onTap,
        customBorder: const CircleBorder(),
        child: SizedBox(
          height: double.infinity,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              SizedBox(
                width: 44,
                height: 44,
                child: Center(
                  child: AnimatedBuilder(
                    animation: _pop,
                    builder: (context, _) => Transform.scale(
                      scale: _scale,
                      child: Badge(
                        isLabelVisible: (item.badge ?? 0) > 0,
                        backgroundColor: EdmnColors.brandRed,
                        label: Text('${item.badge}'),
                        child: Icon(
                          selected ? item.activeIcon : item.icon,
                          size: EdmnSizes.icon,
                          color: _iconColor,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                item.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: EdmnType.caption.copyWith(
                  color: EdmnColors.sunburstText,
                  fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
