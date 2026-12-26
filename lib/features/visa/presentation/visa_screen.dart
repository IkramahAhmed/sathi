import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart' show DateFormat;

import '../../../app/providers.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/large_title_page.dart';
import '../../../l10n/app_localizations.dart';
import '../../news/presentation/news_providers.dart' show openStoryProvider;
import '../../prayer/presentation/l10n_helpers.dart';
import '../domain/work_week.dart';
import 'visa_providers.dart';

final _officialRules = Uri.parse(
  'https://www.citizensinformation.ie/en/moving-country/moving-to-ireland/studying-in-ireland/immigration-nonEEA-students/',
);

/// Weekly work hours against the limit for students in Ireland on Stamp 2.
class VisaScreen extends ConsumerStatefulWidget {
  const VisaScreen({super.key});

  @override
  ConsumerState<VisaScreen> createState() => _VisaScreenState();
}

class _VisaScreenState extends ConsumerState<VisaScreen> {
  /// Weeks from the current one. Negative is the past.
  int _offset = 0;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final t = AppTokens.of(context);
    final locale = dateLocale(Localizations.localeOf(context));
    final now = ref.watch(clockProvider)();
    final week = WorkWeek(DateTime(now.year, now.month, now.day + _offset * 7), ref.watch(shiftsProvider));
    final range = [week.days.first, week.days.last].map(DateFormat.MMMd(locale).format).join(' – ');

    return LargeTitlePage(
      title: l10n.visaTitle,
      showBack: true,
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _add(_offset == 0 ? now : week.start),
        icon: const Icon(Icons.add),
        label: Text(l10n.visaAdd),
      ),
      children: [
        Row(
          children: [
            IconButton(
              tooltip: MaterialLocalizations.of(context).previousPageTooltip,
              onPressed: () => setState(() => _offset--),
              icon: const Icon(Icons.chevron_left),
            ),
            Expanded(
              child: Text(range, textAlign: TextAlign.center, style: text.titleMedium),
            ),
            IconButton(
              tooltip: MaterialLocalizations.of(context).nextPageTooltip,
              onPressed: () => setState(() => _offset++),
              icon: const Icon(Icons.chevron_right),
            ),
          ],
        ),
        const SizedBox(height: Space.s),
        _StatusCard(week: week),
        const SizedBox(height: Space.l),
        if (week.shifts.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: Space.xl),
            child: Text(
              l10n.visaEmpty,
              textAlign: TextAlign.center,
              style: text.bodyLarge?.copyWith(color: t.secondaryLabel),
            ),
          ),
        for (final shift in week.shifts)
          Card(
            margin: const EdgeInsets.only(bottom: Space.s),
            child: ListTile(
              title: Text(shift.job),
              subtitle: Text(DateFormat.MMMEd(locale).format(shift.date)),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(l10n.visaHoursShort(hoursText(shift.minutes)), style: text.titleMedium),
                  IconButton(
                    tooltip: l10n.delete,
                    onPressed: () => _delete(shift),
                    icon: Icon(CupertinoIcons.delete, size: 20, color: t.secondaryLabel),
                  ),
                ],
              ),
            ),
          ),
        const SizedBox(height: Space.l),
        Text(l10n.visaNote, style: text.bodySmall?.copyWith(color: t.secondaryLabel)),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton(onPressed: _openRules, child: Text(l10n.visaOfficial)),
        ),
        const SizedBox(height: 88),
      ],
    );
  }

  Future<void> _openRules() async {
    final messenger = ScaffoldMessenger.of(context);
    final failed = AppLocalizations.of(context).newsOpenFailed;
    var opened = false;
    try {
      opened = await ref.read(openStoryProvider)(_officialRules);
    } on Exception {
      // Reported below.
    }
    if (!opened) messenger.showSnackBar(SnackBar(content: Text(failed)));
  }

  Future<void> _delete(Shift shift) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final shifts = ref.read(shiftsProvider.notifier);
    await shifts.remove(shift.id);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(l10n.visaDeleted),
          action: SnackBarAction(label: l10n.undo, onPressed: () => shifts.add(shift)),
        ),
      );
  }

  Future<void> _add(DateTime day) async {
    final shift = await showModalBottomSheet<Shift>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _ShiftSheet(day: DateTime(day.year, day.month, day.day)),
    );
    if (shift != null) await ref.read(shiftsProvider.notifier).add(shift);
  }
}

class _StatusCard extends StatelessWidget {
  const _StatusCard({required this.week});

  final WorkWeek week;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final t = AppTokens.of(context);
    final left = week.leftMinutes;
    final color = left <= 0 ? t.negative : (left <= 4 * 60 ? t.rozaTint : t.positive);

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(Space.xl),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              l10n.visaUsed(hoursText(week.usedMinutes), hoursText(week.limitMinutes)),
              style: text.headlineSmall,
            ),
            const SizedBox(height: Space.m),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: (week.usedMinutes / week.limitMinutes).clamp(0, 1).toDouble(),
                minHeight: 12,
                color: color,
                backgroundColor: t.fill,
              ),
            ),
            const SizedBox(height: Space.m),
            Row(
              children: [
                Icon(
                  left < 0 ? CupertinoIcons.exclamationmark_triangle : CupertinoIcons.shield,
                  size: 20,
                  color: color,
                ),
                const SizedBox(width: Space.s),
                Expanded(
                  child: Text(
                    left > 0
                        ? l10n.visaLeft(hoursText(left))
                        : left == 0
                        ? l10n.visaFull
                        : l10n.visaOver(hoursText(-left)),
                    style: text.bodyLarge,
                  ),
                ),
              ],
            ),
            if (week.payCents > 0) ...[
              const SizedBox(height: Space.s),
              Text(
                l10n.visaPay((week.payCents / 100).toStringAsFixed(2)),
                style: text.bodyMedium?.copyWith(color: t.secondaryLabel),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ShiftSheet extends ConsumerStatefulWidget {
  const _ShiftSheet({required this.day});

  final DateTime day;

  @override
  ConsumerState<_ShiftSheet> createState() => _ShiftSheetState();
}

class _ShiftSheetState extends ConsumerState<_ShiftSheet> {
  late DateTime _day = widget.day;
  final _job = TextEditingController();
  final _hours = TextEditingController();
  final _rate = TextEditingController();

  @override
  void initState() {
    super.initState();
    // Most shifts are at the same job as the last one.
    final last = ref.read(shiftsProvider).lastOrNull;
    if (last != null) {
      _job.text = last.job;
      final rate = last.centsPerHour;
      if (rate != null) _rate.text = (rate / 100).toStringAsFixed(2);
    }
  }

  @override
  void dispose() {
    _job.dispose();
    _hours.dispose();
    _rate.dispose();
    super.dispose();
  }

  int? get _minutes {
    final minutes = ((parseAmount(_hours.text) ?? 0) * 60).round();
    return minutes > 0 && minutes <= 24 * 60 ? minutes : null;
  }

  void _save() {
    final rate = parseAmount(_rate.text);
    Navigator.of(context).pop(
      Shift(
        id: DateTime.now().microsecondsSinceEpoch.toString(),
        date: _day,
        job: _job.text.trim(),
        minutes: _minutes!,
        centsPerHour: rate == null ? null : (rate * 100).round(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final t = AppTokens.of(context);
    final text = Theme.of(context).textTheme;
    final week = WorkWeek(_day, ref.watch(shiftsProvider));
    final minutes = _minutes;
    final total = week.usedMinutes + (minutes ?? 0);
    final over = total > week.limitMinutes;
    final rateOk = _rate.text.trim().isEmpty || parseAmount(_rate.text) != null;
    void changed(String _) => setState(() {});
    const number = TextInputType.numberWithOptions(decimal: true);

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        Space.l,
        0,
        Space.l,
        Space.l + MediaQuery.viewInsetsOf(context).bottom + MediaQuery.viewPaddingOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l10n.visaAdd, style: text.titleLarge),
          const SizedBox(height: Space.m),
          OutlinedButton.icon(
            onPressed: () async {
              final picked = await showDatePicker(
                context: context,
                initialDate: _day,
                firstDate: DateTime(_day.year - 2),
                lastDate: DateTime(_day.year + 2),
              );
              if (picked != null && mounted) setState(() => _day = picked);
            },
            icon: const Icon(CupertinoIcons.calendar),
            label: Text(DateFormat.MMMEd(dateLocale(Localizations.localeOf(context))).format(_day)),
          ),
          const SizedBox(height: Space.m),
          TextField(
            key: const Key('visa-job'),
            controller: _job,
            onChanged: changed,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(labelText: l10n.visaJob),
          ),
          const SizedBox(height: Space.m),
          TextField(
            key: const Key('visa-hours'),
            controller: _hours,
            onChanged: changed,
            keyboardType: number,
            decoration: InputDecoration(labelText: l10n.visaHours),
          ),
          const SizedBox(height: Space.m),
          TextField(
            key: const Key('visa-rate'),
            controller: _rate,
            onChanged: changed,
            keyboardType: number,
            decoration: InputDecoration(labelText: l10n.visaRate),
          ),
          if (minutes != null) ...[
            const SizedBox(height: Space.m),
            Row(
              children: [
                Icon(
                  over ? CupertinoIcons.exclamationmark_triangle : CupertinoIcons.checkmark_shield,
                  color: over ? t.negative : t.positive,
                ),
                const SizedBox(width: Space.s),
                Expanded(
                  child: Text(
                    over
                        ? l10n.visaWouldBeOver(hoursText(total), hoursText(week.limitMinutes))
                        : l10n.visaWouldBe(hoursText(total), hoursText(week.limitMinutes)),
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: Space.l),
          FilledButton(
            onPressed: minutes != null && rateOk && _job.text.trim().isNotEmpty ? _save : null,
            child: Text(l10n.save),
          ),
        ],
      ),
    );
  }
}
