import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../../app/providers.dart';
import '../../../../core/utils/text_format.dart';
import '../../../../core/widgets/large_title_page.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../prayer/presentation/providers/prayer_providers.dart' show todayDateProvider;
import '../../data/task_reminders.dart';
import '../../domain/task_series.dart';
import '../repeating_providers.dart';
import '../task_providers.dart';

/// Every repeating task with a month calendar, so a forgotten day can be ticked later.
class RepeatingTasksScreen extends ConsumerWidget {
  const RepeatingTasksScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final series = ref.watch(repeatingSeriesProvider);
    return LargeTitlePage(
      title: l10n.repeatingTitle,
      showBack: true,
      children: [
        if (series.isEmpty)
          Padding(
            padding: const EdgeInsets.all(24),
            child: Text(l10n.repeatingEmpty, textAlign: TextAlign.center),
          )
        else
          for (final s in series) ...[
            _SeriesCard(series: s),
            const SizedBox(height: 12),
          ],
      ],
    );
  }
}

/// Ticks or unticks one day of a repeating task.
///
/// If the task is waiting for exactly that day, it is finished the normal way (so the next
/// copy is made). Otherwise only the history is written.
Future<void> toggleSeriesDay(WidgetRef ref, RepeatingSeries series, DateTime day, {required bool isDone}) async {
  final db = ref.read(appDatabaseProvider);
  final key = dayKeyOf(day);
  if (isDone) {
    await db.taskDoneDaysDao.unmark(series.key, key);
    return;
  }
  final pending = series.pending;
  if (pending != null && pending.dueDate == key) {
    await completeTask(db, pending, prayerTime: ref.read(prayerTimeResolverProvider));
  } else {
    await db.taskDoneDaysDao.markDone(series.key, key, DateTime.now());
  }
}

class _SeriesCard extends ConsumerStatefulWidget {
  const _SeriesCard({required this.series});
  final RepeatingSeries series;

  @override
  ConsumerState<_SeriesCard> createState() => _SeriesCardState();
}

class _SeriesCardState extends ConsumerState<_SeriesCard> {
  DateTime? _shown;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final locale = dateLocaleOf(context);
    final series = widget.series;
    final today = ref.watch(todayDateProvider);
    final done = (ref.watch(repeatingDoneDaysProvider).value ?? const {})[series.key] ?? const <String>{};
    final isDaily = series.recurrence == 'daily';

    final thisMonth = DateTime(today.year, today.month);
    final month = _shown ?? thisMonth;
    final oldest = DateTime(today.year, today.month, today.day - kRepeatingHistoryDays);
    final daysInMonth = DateTime(month.year, month.month + 1, 0).day;
    final leading = DateTime(month.year, month.month, 1).weekday - 1; // Monday first
    final missed = isDaily ? missedDays(today: today, start: series.start, doneDays: done) : const <DateTime>[];

    final recLabel = switch (series.recurrence) {
      'daily' => l10n.taskDailyShort,
      'weekly' => l10n.taskWeeklyShort,
      _ => l10n.taskMonthlyShort,
    };

    Future<void> toggle(DateTime day) async {
      HapticFeedback.lightImpact();
      await toggleSeriesDay(ref, series, day, isDone: done.contains(dayKeyOf(day)));
    }

    return Card(
      key: ValueKey('series-${series.key}'),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(child: Text(series.title, style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700))),
                Text(recLabel, style: text.labelMedium?.copyWith(color: scheme.onSurfaceVariant)),
              ],
            ),
            if (missed.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(l10n.repeatingForgot, style: text.labelMedium?.copyWith(color: scheme.error)),
              const SizedBox(height: 4),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  for (final d in missed)
                    ActionChip(
                      key: ValueKey('missed-${series.key}-${dayKeyOf(d)}'),
                      avatar: const Icon(Icons.check, size: 16),
                      label: Text(DateFormat.MMMEd(locale).format(d)),
                      onPressed: () => toggle(d),
                    ),
                ],
              ),
            ],
            const SizedBox(height: 8),
            Row(
              children: [
                IconButton(
                  tooltip: l10n.trackerPrevMonth,
                  icon: const Icon(Icons.chevron_left),
                  onPressed: month.isAfter(DateTime(oldest.year, oldest.month))
                      ? () => setState(() => _shown = DateTime(month.year, month.month - 1))
                      : null,
                ),
                Expanded(
                  child: Text(
                    DateFormat.yMMMM(locale).format(month),
                    textAlign: TextAlign.center,
                    style: text.titleSmall,
                  ),
                ),
                IconButton(
                  tooltip: l10n.trackerNextMonth,
                  icon: const Icon(Icons.chevron_right),
                  onPressed: month.isBefore(thisMonth)
                      ? () => setState(() => _shown = DateTime(month.year, month.month + 1))
                      : null,
                ),
              ],
            ),
            Row(
              children: [
                for (var i = 0; i < 7; i++)
                  Expanded(
                    child: Center(
                      child: Text(
                        DateFormat.E(locale).format(DateTime(2024, 1, 1 + i)).substring(0, 1),
                        style: text.labelSmall?.copyWith(color: scheme.outline),
                      ),
                    ),
                  ),
              ],
            ),
            GridView.count(
              crossAxisCount: 7,
              shrinkWrap: true,
              padding: EdgeInsets.zero,
              physics: const NeverScrollableScrollPhysics(),
              children: [
                for (var i = 0; i < leading; i++) const SizedBox.shrink(),
                for (var d = 1; d <= daysInMonth; d++)
                  Builder(builder: (context) {
                    final day = DateTime(month.year, month.month, d);
                    final key = dayKeyOf(day);
                    final isDone = done.contains(key);
                    final future = day.isAfter(today);
                    final isMissed = isDaily && !isDone && !future && day != today && !day.isBefore(series.start);
                    final bg = isDone
                        ? scheme.primary
                        : isMissed
                            ? scheme.errorContainer
                            : Colors.transparent;
                    final fg = isDone
                        ? scheme.onPrimary
                        : isMissed
                            ? scheme.onErrorContainer
                            : (future ? scheme.outlineVariant : scheme.onSurface);
                    return InkWell(
                      key: ValueKey('series-day-${series.key}-$key'),
                      borderRadius: BorderRadius.circular(10),
                      onTap: future || day.isBefore(oldest) ? null : () => toggle(day),
                      child: Container(
                        margin: const EdgeInsets.all(2),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: bg,
                          borderRadius: BorderRadius.circular(10),
                          border: day == today ? Border.all(color: scheme.primary, width: 2) : null,
                        ),
                        child: Text('$d', style: text.bodyMedium?.copyWith(color: fg, fontWeight: FontWeight.w600)),
                      ),
                    );
                  }),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// A note at the top of Tasks when daily tasks have days that were not ticked.
class RepeatingNudge extends ConsumerWidget {
  const RepeatingNudge({required this.onOpen, super.key});
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final n = ref.watch(missedRepeatingCountProvider);
    if (n == 0) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Material(
        color: scheme.errorContainer,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          key: const ValueKey('repeating-nudge'),
          borderRadius: BorderRadius.circular(12),
          onTap: onOpen,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(
              children: [
                Icon(Icons.event_repeat, color: scheme.onErrorContainer),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    AppLocalizations.of(context).repeatingNudge(n),
                    style: TextStyle(color: scheme.onErrorContainer, fontWeight: FontWeight.w600),
                  ),
                ),
                Icon(Icons.chevron_right, color: scheme.onErrorContainer),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
