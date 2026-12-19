import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../../app/router.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../../../core/utils/text_format.dart';
import '../../../../core/widgets/grouped_list.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/entities/prayer_name.dart';
import '../../domain/entities/streaks.dart' show dateKey;
import '../l10n_helpers.dart';
import '../providers/prayer_providers.dart';
import '../providers/tracker_providers.dart';

/// How many days back the home screen looks for prayers that were not ticked.
const kMissedDaysBack = 7;

/// Prayers of the last few days that are not ticked yet, so a day that was forgotten can be
/// fixed in one tap, even a few days later. The whole month is one tap away.
class MissedDaysCard extends ConsumerWidget {
  const MissedDaysCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final today = ref.watch(todayDateProvider);
    final start = ref.watch(trackingStartProvider).value;
    final done = ref.watch(doneByDateProvider).value;
    final pauses = ref.watch(pausesProvider).value;
    // Wait until the ticks are known. Before that every day would look missed for a moment.
    if (start == null || done == null || pauses == null) return const SizedBox.shrink();

    final days = <(DateTime, List<PrayerName>)>[];
    for (var i = 1; i <= kMissedDaysBack; i++) {
      final day = DateTime(today.year, today.month, today.day - i);
      if (day.isBefore(start)) continue;
      if (pauses.any((p) => p.contains(day))) continue;
      final ticked = done[dateKey(day)] ?? const <PrayerName>{};
      final missing = [for (final p in PrayerName.obligatory) if (!ticked.contains(p)) p];
      if (missing.isNotEmpty) days.add((day, missing));
    }
    if (days.isEmpty) return const SizedBox.shrink();

    final l10n = AppLocalizations.of(context);
    final locale = dateLocaleOf(context);
    final text = Theme.of(context).textTheme;

    return Padding(
      padding: const EdgeInsets.only(top: Space.m),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsetsDirectional.only(start: Space.l, end: Space.s, bottom: Space.xs),
            child: Row(
              children: [
                Expanded(child: Text(l10n.missedDaysTitle, style: text.labelMedium)),
                TextButton(
                  key: const ValueKey('missed-whole-month'),
                  onPressed: () => context.push(Routes.tracker),
                  child: Text(l10n.missedDaysMonth),
                ),
              ],
            ),
          ),
          GroupedSection(
            children: [
              for (final (day, missing) in days)
                Padding(
                  key: ValueKey('missed-day-${dateKey(day)}'),
                  padding: const EdgeInsetsDirectional.fromSTEB(Space.l, Space.s, Space.l, Space.s),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(DateFormat.MMMEd(locale).format(day), style: text.titleSmall),
                      const SizedBox(height: Space.xs),
                      Wrap(
                        spacing: Space.s,
                        runSpacing: Space.xs,
                        children: [
                          for (final p in missing)
                            ActionChip(
                              key: ValueKey('missed-${dateKey(day)}-${p.name}'),
                              label: Text(prayerLabel(l10n, p)),
                              avatar: const Icon(Icons.check, size: 16),
                              onPressed: () async {
                                HapticFeedback.lightImpact();
                                final router = GoRouter.maybeOf(context);
                                final result = await ref.read(prayerActionsProvider).setDone(day, p, done: true);
                                if (result == TickResult.needsProof) {
                                  router?.push('${Routes.verify}?prayer=${p.name}&date=${dateKey(day)}');
                                }
                              },
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
