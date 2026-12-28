import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show DateFormat;

import '../../../core/theme/app_tokens.dart';
import '../../../core/utils/text_format.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/class_plan.dart';

/// `1:05 PM` for [minutes] after midnight.
String clockText(BuildContext context, int minutes) {
  final time = formatTime12(DateTime(2000, 1, 1, 0, minutes));
  return Localizations.localeOf(context).languageCode == 'ur' ? keepLtr(time) : time;
}

/// Asks for a class. Returns one entry for each chosen day, or null if cancelled.
Future<List<ClassSlot>?> showClassSheet(BuildContext context, {required int weekday, ClassSlot? existing}) =>
    showModalBottomSheet<List<ClassSlot>>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _ClassSheet(weekday: weekday, existing: existing),
    );

class _ClassSheet extends StatefulWidget {
  const _ClassSheet({required this.weekday, this.existing});

  final int weekday;
  final ClassSlot? existing;

  @override
  State<_ClassSheet> createState() => _ClassSheetState();
}

class _ClassSheetState extends State<_ClassSheet> {
  late final _name = TextEditingController(text: widget.existing?.name);
  late final Set<int> _days = {widget.weekday};
  late int _start = widget.existing?.start ?? 9 * 60;
  late int _end = widget.existing?.end ?? 10 * 60;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<int?> _pick(int minutes) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: minutes ~/ 60, minute: minutes % 60),
    );
    return picked == null ? null : picked.hour * 60 + picked.minute;
  }

  Future<void> _pickStart() async {
    final start = await _pick(_start);
    if (start == null || !mounted) return;
    setState(() {
      // Keep the length, so most classes need only one change.
      _end = (start + _end - _start).clamp(0, 24 * 60 - 1);
      _start = start;
    });
  }

  Future<void> _pickEnd() async {
    final end = await _pick(_end);
    if (end != null && mounted) setState(() => _end = end);
  }

  void _save() {
    final id = DateTime.now().microsecondsSinceEpoch;
    Navigator.of(context).pop([
      for (final day in _days)
        ClassSlot(id: '$id-$day', name: _name.text.trim(), weekday: day, start: _start, end: _end),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final t = AppTokens.of(context);
    final text = Theme.of(context).textTheme;
    final dayName = DateFormat.E(dateLocaleOf(context));
    final timesOk = _end > _start;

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
          Text(widget.existing == null ? l10n.classesAdd : l10n.classesEdit, style: text.titleLarge),
          const SizedBox(height: Space.m),
          TextField(
            key: const Key('class-name'),
            controller: _name,
            onChanged: (_) => setState(() {}),
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(labelText: l10n.classesName),
          ),
          const SizedBox(height: Space.m),
          Text(l10n.classesDays, style: text.labelMedium),
          const SizedBox(height: Space.xs),
          Wrap(
            spacing: Space.s,
            children: [
              for (var day = 1; day <= 7; day++)
                FilterChip(
                  // 1 January 2024 was a Monday.
                  label: Text(dayName.format(DateTime(2024, 1, day))),
                  selected: _days.contains(day),
                  onSelected: (on) => setState(() => on ? _days.add(day) : _days.remove(day)),
                ),
            ],
          ),
          const SizedBox(height: Space.m),
          OutlinedButton.icon(
            key: const Key('class-start'),
            onPressed: _pickStart,
            icon: const Icon(CupertinoIcons.clock),
            label: Text(l10n.classesStart(clockText(context, _start))),
          ),
          const SizedBox(height: Space.s),
          OutlinedButton.icon(
            key: const Key('class-end'),
            onPressed: _pickEnd,
            icon: const Icon(CupertinoIcons.clock_fill),
            label: Text(l10n.classesEnd(clockText(context, _end))),
          ),
          if (!timesOk) ...[
            const SizedBox(height: Space.s),
            Text(l10n.classesEndEarly, style: text.bodyMedium?.copyWith(color: t.negative)),
          ],
          const SizedBox(height: Space.l),
          FilledButton(
            onPressed: timesOk && _days.isNotEmpty && _name.text.trim().isNotEmpty ? _save : null,
            child: Text(l10n.save),
          ),
        ],
      ),
    );
  }
}
