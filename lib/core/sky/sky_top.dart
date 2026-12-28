import 'package:flutter/material.dart';

import '../theme/app_tokens.dart';
import 'day_line.dart';

/// One name under the line, with its value: "Fajr / 5:54".
class SkyLabel {
  const SkyLabel(this.name, [this.value = '', this.onTap, this.spoken]);

  final String name;
  final String value;

  /// Makes the shape above the label a button.
  final VoidCallback? onTap;

  /// Read out by a screen reader instead of [name] and [value].
  final String? spoken;
}

/// A short example that plays on "Show me". It only moves the picture: nothing is
/// saved and the user's own data is never touched.
class SkyExample {
  const SkyExample({
    required this.before,
    required this.after,
    required this.labels,
    required this.labelsAfter,
    required this.note,
    required this.slot,
  });

  final DayScene before;
  final DayScene after;
  final List<SkyLabel> labels;
  final List<SkyLabel> labelsAfter;

  /// What changed, for example "Food: 2,600 → 2,850".
  final String note;

  /// The shape that changes; the note stands above it.
  final int slot;
}

/// What a screen puts in its sky: one big number, one sentence and one picture.
class SkyTop {
  const SkyTop({
    required this.figure,
    required this.sentence,
    required this.scene,
    this.labels = const [],
    this.stars = 0,
    this.rule,
    this.example,
    this.onFigureTap,
  });

  /// Usually a [BigFigure].
  final Widget figure;
  final Widget sentence;
  final DayScene scene;
  final List<SkyLabel> labels;
  final int stars;

  /// One line that explains the picture: "Spend, and that tower grows."
  final String? rule;
  final SkyExample? example;
  final VoidCallback? onFigureTap;
}

/// The one big number of a screen, with small words around it: "Rs 6,550", "3 left".
class BigFigure extends StatelessWidget {
  const BigFigure(this.parts, {this.leftToRight = false, super.key});

  final bool leftToRight;

  /// A number with a small word before or after it. "Rs 950" keeps its order in Urdu.
  factory BigFigure.of(String number, {String before = '', String after = '', Key? key}) => BigFigure(leftToRight: before.isNotEmpty, [
    if (before.isNotEmpty) (before, false),
    (number, true),
    if (after.isNotEmpty) (after, false),
  ], key: key);

  /// Text and whether it is the big kind.
  final List<(String, bool)> parts;

  @override
  Widget build(BuildContext context) => FittedBox(
    fit: BoxFit.scaleDown,
    alignment: AlignmentDirectional.centerStart,
    child: Row(
      textDirection: leftToRight ? TextDirection.ltr : null,
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        for (final (i, (text, big)) in parts.indexed)
          Padding(
            padding: leftToRight
                ? EdgeInsets.only(left: i == 0 ? 0 : 8)
                : EdgeInsetsDirectional.only(start: i == 0 ? 0 : (big ? 8 : 5)),
            child: Text(
              text,
              style: TextStyle(
                color: big ? Colors.white : AppTokens.of(context).skySoft,
                fontSize: big ? 58 : 25,
                height: 1.05,
                letterSpacing: big ? -1.2 : -0.2,
                fontWeight: big ? FontWeight.w700 : FontWeight.w600,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
      ],
    ),
  );
}
