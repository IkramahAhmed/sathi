import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart' show DateFormat;

import '../../../app/look.dart' show minuteOfDay;
import '../../../core/sky/examples.dart';
import '../../../core/utils/text_format.dart';
import '../../../core/widgets/grouped_list.dart';
import '../../../core/widgets/sky_button.dart';
import '../../../app/providers.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/utils/tz_utils.dart';
import '../../../core/widgets/large_title_page.dart';
import '../../../l10n/app_localizations.dart';
import '../../prayer/domain/entities/prayer_name.dart';
import '../../prayer/domain/entities/prayer_window.dart';
import '../../prayer/presentation/l10n_helpers.dart';
import '../../prayer/presentation/providers/prayer_providers.dart';
import '../domain/class_plan.dart';
import 'class_sheet.dart';
import 'classes_providers.dart';

/// The weekly classes, and when to pray between them.
class ClassesScreen extends ConsumerStatefulWidget {
  const ClassesScreen({super.key});

  @override
  ConsumerState<ClassesScreen> createState() => _ClassesScreenState();
}

class _ClassesScreenState extends ConsumerState<ClassesScreen> {
  /// Days from today. The timetable repeats, so there is nothing before today.
  int _offset = 0;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final t = AppTokens.of(context);
    final settings = ref.watch(currentSettingsProvider);
    final plan = ref.watch(classPlanProvider);
    final today = ref.watch(todayDateProvider);
    final date = DateTime(today.year, today.month, today.day + _offset);
    final classes = plan.classesOn(date.weekday);
    final dateText = DateFormat.MMMEd(dateLocaleOf(context)).format(date);

    return LargeTitlePage(
      title: l10n.classesTitle,
      showBack: true,
      top: plan.classes.isEmpty ? null : _sky(l10n, plan, today),
      floatingActionButton: SkyFab(child: FloatingActionButton.extended(
        onPressed: () => _add(date.weekday),
        icon: const Icon(Icons.add),
        label: Text(l10n.classesAdd),
      )),
      children: [
        if (plan.classes.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: Space.xl),
            child: Text(
              l10n.classesEmpty,
              textAlign: TextAlign.center,
              style: text.bodyLarge?.copyWith(color: t.secondaryLabel),
            ),
          )
        else ...[
          Row(
            children: [
              IconButton(
                tooltip: MaterialLocalizations.of(context).previousPageTooltip,
                onPressed: _offset == 0 ? null : () => setState(() => _offset--),
                icon: const Icon(Icons.chevron_left),
              ),
              Expanded(
                child: Text(
                  _offset == 0 ? '${l10n.classesToday} · $dateText' : dateText,
                  textAlign: TextAlign.center,
                  style: text.titleMedium,
                ),
              ),
              IconButton(
                tooltip: MaterialLocalizations.of(context).nextPageTooltip,
                onPressed: _offset == 6 ? null : () => setState(() => _offset++),
                icon: const Icon(Icons.chevron_right),
              ),
            ],
          ),
          const SizedBox(height: Space.s),
          if (!plan.onHoliday && classes.isNotEmpty) ...[
            _Header(l10n.classesPrayers),
            _PrayerCard(date: date, isToday: _offset == 0),
            const SizedBox(height: Space.l),
          ],
          _Header(l10n.classesList),
          if (classes.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: Space.s),
              child: Text(l10n.classesNone, style: text.bodyLarge?.copyWith(color: t.secondaryLabel)),
            ),
          for (final slot in classes)
            PlainTiles(
              child: ListTile(
                onTap: () => _edit(slot),
                title: Text(slot.name),
                subtitle: Text('${clockText(context, slot.start)} – ${clockText(context, slot.end)}'),
                trailing: IconButton(
                  tooltip: l10n.delete,
                  onPressed: () => _delete(slot),
                  icon: Icon(CupertinoIcons.delete, size: 20, color: t.secondaryLabel),
                ),
              ),
            ),
          const SizedBox(height: Space.l),
          _Header(l10n.classesNeed),
          Wrap(
            spacing: Space.s,
            children: [
              for (final minutes in const [10, 15, 20, 30])
                ChoiceChip(
                  label: Text(l10n.durationMinutes(minutes)),
                  selected: plan.needMinutes == minutes,
                  onSelected: (_) => _save(plan.copyWith(needMinutes: minutes)),
                ),
            ],
          ),
          const SizedBox(height: Space.l),
          _Header(l10n.classesPlaces),
          Wrap(
            spacing: Space.s,
            children: [
              for (final place in plan.places)
                InputChip(
                  label: Text(place),
                  deleteButtonTooltipMessage: l10n.delete,
                  onDeleted: () => _save(plan.copyWith(places: [...plan.places]..remove(place))),
                ),
              ActionChip(
                avatar: const Icon(Icons.add, size: 18),
                label: Text(l10n.classesPlaceAdd),
                onPressed: _addPlace,
              ),
            ],
          ),
          const SizedBox(height: Space.l),
          PlainTiles(
            child: SwitchListTile.adaptive(
              title: Text(l10n.classesHoliday),
              subtitle: Text(l10n.classesHolidayHint),
              value: plan.onHoliday,
              onChanged: (on) => _save(plan.copyWith(onHoliday: on)),
            ),
          ),
          const SizedBox(height: Space.l),
          Text(
            l10n.classesNote(settings.cityName),
            style: text.bodySmall?.copyWith(color: t.secondaryLabel),
          ),
        ],
        const SizedBox(height: 88),
      ],
    );
  }

  /// Today's classes on a path, with the light where the day is now.
  SkyTop _sky(AppLocalizations l10n, ClassPlan plan, DateTime today) {
    final zone = ref.watch(currentSettingsProvider.select((s) => s.timezoneId));
    final minute = ref.watch(nowTickProvider.select((now) => minuteOfDay(now, zone).floor()));
    final classes = plan.onHoliday ? const <ClassSlot>[] : plan.classesOn(today.weekday);
    final next = classes.where((c) => c.start > minute).firstOrNull;
    final left = next == null ? 0 : next.start - minute;
    return SkyTop(
      figure: next == null
          ? BigFigure.of('${classes.length}', after: l10n.classesUnit(classes.length))
          : BigFigure([
              if (left >= 60) ...[('${left ~/ 60}', true), (l10n.unitHour, false)],
              if (left % 60 > 0) ...[('${left % 60}', true), (l10n.unitMin, false)],
            ]),
      sentence: Text(
        classes.isEmpty
            ? l10n.classesFreeDay
            : next == null
            ? l10n.classesDoneToday
            : l10n.classesUntil(next.name, clockText(context, next.start)),
      ),
      scene: PathScene(
        stops: classes.length,
        along: classes.isEmpty ? 0.5 : walk(minute.toDouble(), [for (final c in classes) c.start.toDouble()]),
      ),
      labels: [for (final c in classes) SkyLabel(firstWord(c.name), withoutAmPm(clockText(context, c.start)))],
      rule: l10n.ruleClasses,
      example: SkyExamples.classes(l10n),
    );
  }

  Future<void> _save(ClassPlan plan) => ref.read(classPlanProvider.notifier).save(plan);

  Future<void> _add(int weekday) async {
    final slots = await showClassSheet(context, weekday: weekday);
    if (slots != null) await ref.read(classPlanProvider.notifier).addAll(slots);
  }

  Future<void> _edit(ClassSlot slot) async {
    final slots = await showClassSheet(context, weekday: slot.weekday, existing: slot);
    if (slots != null) await ref.read(classPlanProvider.notifier).replace(slot, slots);
  }

  Future<void> _delete(ClassSlot slot) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final plan = ref.read(classPlanProvider.notifier);
    await plan.replace(slot, const []);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(l10n.classesDeleted),
          action: SnackBarAction(label: l10n.undo, onPressed: () => plan.addAll([slot])),
        ),
      );
  }

  Future<void> _addPlace() async {
    final place = await showDialog<String>(context: context, builder: (_) => const _PlaceDialog());
    final plan = ref.read(classPlanProvider);
    if (place == null || place.isEmpty || plan.places.contains(place)) return;
    await _save(plan.copyWith(places: [...plan.places, place]));
  }
}

class _Header extends StatelessWidget {
  const _Header(this.label);

  final String label;

  @override
  Widget build(BuildContext context) => SectionTitle(label);
}

class _PrayerCard extends ConsumerWidget {
  const _PrayerCard({required this.date, required this.isToday});

  final DateTime date;
  final bool isToday;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final t = AppTokens.of(context);
    final settings = ref.watch(currentSettingsProvider);
    final repo = ref.watch(prayerRepositoryProvider);
    final day = repo.timesFor(date, settings);
    // Once a minute is enough; the tick itself runs every second.
    final now = isToday
        ? ref.watch(
            nowTickProvider.select((instant) {
              final local = toZoned(instant, settings.timezoneId);
              return local.hour * 60 + local.minute;
            }),
          )
        : 0;
    final gaps = planPrayers(
      date: date,
      windows: prayerWindows(day, repo.timesFor(DateTime(date.year, date.month, date.day + 1), settings)),
      timezoneId: settings.timezoneId,
      plan: ref.watch(classPlanProvider),
      now: now,
    );
    final prayed = isToday ? ref.watch(prayedTodayProvider).value ?? const <PrayerName>{} : const <PrayerName>{};

    return PlainTiles(
      child: Padding(
        padding: EdgeInsets.zero,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (gaps.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: Space.s),
                child: Text(l10n.classesNoClash, style: text.bodyLarge),
              ),
            for (final gap in gaps)
              _GapRow(
                gap: gap,
                name: prayerLabel(l10n, gap.prayer, jumma: day.isFriday),
                prayed: prayed.contains(gap.prayer),
                isNow: isToday && gap.start == now,
              ),
            if (day.isFriday && gaps.any((g) => g.prayer == PrayerName.dhuhr))
              Padding(
                padding: const EdgeInsets.symmetric(vertical: Space.s),
                child: Text(l10n.classesJummaNote, style: text.bodySmall?.copyWith(color: t.secondaryLabel)),
              ),
          ],
        ),
      ),
    );
  }
}

class _GapRow extends StatelessWidget {
  const _GapRow({required this.gap, required this.name, required this.prayed, required this.isNow});

  final PrayerGap gap;
  final String name;
  final bool prayed;
  final bool isNow;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final t = AppTokens.of(context);
    final duration = humanDuration(l10n, Duration(minutes: gap.minutes));
    final next = gap.nextClass;

    final (icon, color, line, detail) = switch (gap.status) {
      _ when prayed => (CupertinoIcons.checkmark_circle_fill, t.sun, l10n.classesPrayed, null),
      PrayerGapStatus.free => (
        CupertinoIcons.clock,
        t.accent,
        isNow ? l10n.classesPrayNow : l10n.classesPrayAt(clockText(context, gap.start)),
        next == null ? l10n.classesFreeUntilEnd(duration) : l10n.classesFreeUntilClass(duration, next.name),
      ),
      PrayerGapStatus.short => (
        CupertinoIcons.exclamationmark_triangle,
        t.sun,
        l10n.classesShort(duration, clockText(context, gap.start)),
        null,
      ),
      PrayerGapStatus.none => (CupertinoIcons.exclamationmark_triangle, t.negative, l10n.classesNoTime, null),
      PrayerGapStatus.over => (CupertinoIcons.minus_circle, t.secondaryLabel, l10n.classesOver, null),
    };

    return ListTile(
      leading: Icon(icon, color: color),
      title: Text(name),
      subtitle: Text(detail == null ? line : '$line\n$detail'),
    );
  }
}

class _PlaceDialog extends StatefulWidget {
  const _PlaceDialog();

  @override
  State<_PlaceDialog> createState() => _PlaceDialogState();
}

class _PlaceDialogState extends State<_PlaceDialog> {
  final _place = TextEditingController();

  @override
  void dispose() {
    _place.dispose();
    super.dispose();
  }

  void _done() => Navigator.of(context).pop(_place.text.trim());

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AlertDialog(
      title: Text(l10n.classesPlaceAdd),
      content: TextField(
        controller: _place,
        autofocus: true,
        textCapitalization: TextCapitalization.sentences,
        decoration: InputDecoration(hintText: l10n.classesPlaceHint),
        onSubmitted: (_) => _done(),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(l10n.cancel)),
        FilledButton(onPressed: _done, child: Text(l10n.save)),
      ],
    );
  }
}
