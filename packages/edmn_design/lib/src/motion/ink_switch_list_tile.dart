import 'package:flutter/material.dart';

import 'ink_switch.dart';

/// Drop-in for `SwitchListTile` with the same parameters the app uses (key, value, onChanged, title, subtitle,
/// contentPadding). The whole row stays tappable, the title and subtitle are read together with the on/off state,
/// and `onChanged: null` disables the row. Only the switch itself is the Ink Switch.
class EdmnInkSwitchListTile extends StatelessWidget {
  const EdmnInkSwitchListTile({
    super.key,
    required this.value,
    required this.onChanged,
    required this.title,
    this.subtitle,
    this.contentPadding,
  });

  final bool value;
  final ValueChanged<bool>? onChanged;
  final Widget title;
  final Widget? subtitle;
  final EdgeInsetsGeometry? contentPadding;

  @override
  Widget build(BuildContext context) {
    final enabled = onChanged != null;
    return MergeSemantics(
      child: ListTile(
        contentPadding: contentPadding,
        title: title,
        subtitle: subtitle,
        enabled: enabled,
        onTap: enabled ? () => onChanged!(!value) : null,
        trailing: EdmnInkSwitchCompact(value: value, onChanged: onChanged),
      ),
    );
  }
}

/// The Ink Switch scaled to the size of the app's ordinary switch (about 48 x 27 drawn, 48 x 48 touch box), so
/// swapping it in does not change row heights. Same behaviour as [EdmnInkSwitch].
class EdmnInkSwitchCompact extends StatelessWidget {
  const EdmnInkSwitchCompact({
    super.key,
    required this.value,
    required this.onChanged,
    this.semanticLabel,
  });

  final bool value;
  final ValueChanged<bool>? onChanged;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 48,
      height: 48,
      child: Center(
        child: SizedBox(
          width: 48,
          height: 27,
          child: FittedBox(
            child: EdmnInkSwitch(
              value: value,
              onChanged: onChanged,
              semanticLabel: semanticLabel,
            ),
          ),
        ),
      ),
    );
  }
}
