import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../../core/theme/app_tokens.dart';
import '../../../../core/widgets/grouped_list.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/entities/prayer_name.dart';
import '../../domain/entities/streaks.dart' show dateKey;
import '../l10n_helpers.dart';
import '../providers/prayer_providers.dart';
import '../providers/tracker_providers.dart';
import 'prayer_row.dart';

/// Yesterday's prayers that are not ticked yet, for the one who prays Isha after
/// midnight and wants to tick it on the right day. It shows until Dhuhr and goes
/// away once everything from yesterday is ticked.
class YesterdayCard extends ConsumerWidget {
  const YesterdayCard({required this.now, super.key});

  /// The current time, from the page, so this card follows it by the minute.
  final DateTime now;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final today = ref.watch(todayDateProvider);
    final dhuhr = ref.watch(todayTimesProvider).times[PrayerName.dhuhr];
    if (dhuhr != null && !now.isBefore(dhuhr)) return const SizedBox.shrink();

    final yesterday = DateTime(today.year, today.month, today.day - 1);
    final start = ref.watch(trackingStartProvider).value;
    if (start != null && yesterday.isBefore(start)) return const SizedBox.shrink();
    final pauses = ref.watch(pausesProvider).value ?? const [];
    if (pauses.any((p) => p.contains(yesterday))) return const SizedBox.shrink();

    final done = ref.watch(doneByDateProvider).value ?? const <String, Set<PrayerName>>{};
    final ticked = done[dateKey(yesterday)] ?? const <PrayerName>{};
    final missing = [for (final p in PrayerName.obligatory) if (!ticked.contains(p)) p];
    if (missing.isEmpty) return const SizedBox.shrink();

    final l10n = AppLocalizations.of(context);
    final locale = Localizations.localeOf(context);
    final t = AppTokens.of(context);
    final text = Theme.of(context).textTheme;
    final date = DateFormat.MMMEd(dateLocale(locale)).format(yesterday);

    return Padding(
      padding: const EdgeInsets.only(top: Space.m),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: Space.l, bottom: Space.s),
            child: Text('${l10n.khataYesterday} · $date', style: text.labelMedium),
          ),
          GroupedSection(
            children: [
              for (final p in missing)
                Padding(
                  key: ValueKey('yesterday-row-${p.name}'),
                  padding: const EdgeInsetsDirectional.fromSTEB(Space.l, 4, 4, 4),
                  child: SizedBox(
                    height: 48,
                    child: Row(
                      children: [
                        DecoratedBox(
                          decoration: ShapeDecoration(color: t.prayerTint, shape: AppShape.rounded(7)),
                          child: SizedBox.square(
                            dimension: 30,
                            child: Icon(PrayerRow.iconFor(p), size: 18, color: Colors.white),
                          ),
                        ),
                        const SizedBox(width: Space.m),
                        Expanded(child: Text(prayerLabel(l10n, p), style: text.titleMedium)),
                        SizedBox(
                          width: 48,
                          height: 48,
                          child: Checkbox(
                            key: ValueKey('yesterday-prayed-${p.name}'),
                            value: false,
                            semanticLabel: l10n.markPrayed(prayerLabel(l10n, p)),
                            onChanged: (_) {
                              HapticFeedback.lightImpact();
                              ref.read(prayerActionsProvider).setDone(yesterday, p, done: true);
                            },
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
