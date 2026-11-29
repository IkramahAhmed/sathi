import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/theme/app_tokens.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/entities/prayer_name.dart';

/// One of the five prayer rows on the Home screen, drawn as a row of an iOS
/// grouped list (the list supplies the card and the hairlines).
///
/// Stateless and driven entirely by its arguments so it is easy to test.
class PrayerRow extends StatelessWidget {
  const PrayerRow({
    required this.prayer,
    required this.name,
    required this.time,
    required this.azanEnabled,
    required this.prayed,
    required this.onToggleAzan,
    required this.onTogglePrayed,
    this.isNext = false,
    this.isHighlighted = false,
    this.isPast = false,
    this.jamaatText,
    super.key,
  });

  final PrayerName prayer;
  final String name;
  final String time;
  final bool azanEnabled;
  final bool prayed;
  final bool isNext;
  final bool isHighlighted;
  final bool isPast;

  /// For example "Jama'at 1:20 PM". Shown under the name when set.
  final String? jamaatText;
  final ValueChanged<bool> onToggleAzan;
  final ValueChanged<bool> onTogglePrayed;

  static IconData iconFor(PrayerName prayer) => switch (prayer) {
        PrayerName.fajr => CupertinoIcons.moon_stars,
        PrayerName.sunrise => CupertinoIcons.sunrise,
        PrayerName.dhuhr => CupertinoIcons.sun_max,
        PrayerName.asr => CupertinoIcons.cloud_sun,
        PrayerName.maghrib => CupertinoIcons.sunset,
        PrayerName.isha => CupertinoIcons.moon,
      };

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final t = AppTokens.of(context);
    final text = Theme.of(context).textTheme;
    final emphasised = isNext || isHighlighted;
    final fade = isPast && !emphasised ? 0.55 : 1.0;
    // A soft wash of the accent marks the next prayer; a stronger one marks the
    // prayer a notification just pointed to.
    final wash = isHighlighted ? 0.18 : (isNext ? 0.09 : 0.0);

    return Semantics(
      container: true,
      label: '$name $time',
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 250),
        color: t.accent.withValues(alpha: wash),
        padding: const EdgeInsetsDirectional.fromSTEB(Space.l, 4, 4, 4),
        constraints: const BoxConstraints(minHeight: 56),
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 250),
          opacity: fade,
          child: Row(
            children: [
              DecoratedBox(
                decoration: ShapeDecoration(color: t.prayerTint, shape: AppShape.rounded(7)),
                child: SizedBox.square(
                  dimension: 30,
                  child: Icon(iconFor(prayer), size: 18, color: Colors.white),
                ),
              ),
              const SizedBox(width: Space.m),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      style: text.titleMedium?.copyWith(
                        fontWeight: emphasised ? FontWeight.w700 : FontWeight.w600,
                      ),
                    ),
                    if (jamaatText != null)
                      Text(
                        jamaatText!,
                        key: ValueKey('jamaat-text-${prayer.name}'),
                        style: text.bodySmall,
                      ),
                  ],
                ),
              ),
              Text(
                time,
                key: ValueKey('prayer-time-${prayer.name}'),
                style: text.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  fontFeatures: const [FontFeature.tabularFigures()],
                  color: isNext ? t.accent : null,
                ),
              ),
              IconButton(
                key: ValueKey('azan-toggle-${prayer.name}'),
                tooltip: l10n.azanToggle(name),
                constraints: const BoxConstraints.tightFor(width: 48, height: 48),
                isSelected: azanEnabled,
                color: t.tertiaryLabel,
                icon: const Icon(CupertinoIcons.bell_slash, size: 22),
                selectedIcon: Icon(CupertinoIcons.bell_fill, size: 22, color: t.accent),
                onPressed: () {
                  HapticFeedback.selectionClick();
                  onToggleAzan(!azanEnabled);
                },
              ),
              SizedBox(
                width: 48,
                height: 48,
                child: Checkbox(
                  key: ValueKey('prayed-${prayer.name}'),
                  value: prayed,
                  semanticLabel: l10n.markPrayed(name),
                  onChanged: (v) {
                    HapticFeedback.lightImpact();
                    onTogglePrayed(v ?? false);
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
