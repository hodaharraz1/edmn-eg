import 'package:flutter/material.dart';

import '../tokens.dart';
import 'motion_core.dart';

/// Password strength score, 0 (too short) to 4 (strong). Same rule as UI Moments: under 4 characters is 0; 8 or more
/// characters earn 2 points, shorter earn 1; each of lower case, upper case, digit and symbol present earns one more
/// (the first is already counted), clamped to 1..4. This is a display hint only. It is not a security control and
/// never replaces the server's password policy.
int edmnPasswordScore(String text) {
  if (text.length < 4) return 0;
  var points = text.length >= 8 ? 2 : 1;
  final kinds = [
    RegExp('[a-z]'),
    RegExp('[A-Z]'),
    RegExp(r'\d'),
    RegExp(r'[^\w]'),
  ].where((r) => r.hasMatch(text)).length;
  points += kinds - 1;
  return points.clamp(1, 4);
}

/// Strength Meter: four segments that fill and change colour as the password gets stronger, with a word.
/// Pass the current text as [password]; [labels] are the five words for scores 0..4.
class EdmnStrengthMeter extends StatelessWidget {
  const EdmnStrengthMeter({
    super.key,
    required this.password,
    this.labels = const ['', '', '', '', ''],
  }) : assert(labels.length == 5);

  final String password;
  final List<String> labels;

  static const _tones = [
    EdmnColors.error,
    EdmnColors.error,
    EdmnColors.warning,
    EdmnColors.primary,
    EdmnColors.success,
  ];

  @override
  Widget build(BuildContext context) {
    final level = edmnPasswordScore(password);
    final tone = _tones[level];
    final d = EdmnMotionSpec.scaled(context, const Duration(milliseconds: 300));
    return Semantics(
      liveRegion: true,
      label: labels[level],
      value: '$level / 4',
      child: ExcludeSemantics(
        child: Row(
          children: [
            Expanded(
              child: Row(
                children: [
                  for (var i = 0; i < 4; i++) ...[
                    if (i > 0) const SizedBox(width: 4),
                    Expanded(
                      child: AnimatedContainer(
                        duration: d,
                        curve: EdmnMotionSpec.ease,
                        height: 4,
                        decoration: BoxDecoration(
                          color: i < level ? tone : EdmnColors.border,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 10),
            AnimatedDefaultTextStyle(
              duration: d,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: tone,
              ),
              child: Text(labels[level]),
            ),
          ],
        ),
      ),
    );
  }
}
