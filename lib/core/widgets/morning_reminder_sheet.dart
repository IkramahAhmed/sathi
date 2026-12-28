import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../l10n/app_localizations.dart';
import '../notifications/morning_reminder.dart';
import '../theme/app_tokens.dart';
import '../utils/text_format.dart';
import 'large_title_page.dart';

/// Overridden in tests.
final applyMorningReminderProvider = Provider<ApplyMorningReminder>((ref) => applyMorningReminder);

/// The bell of a page with a morning notification. It opens a sheet to turn the
/// notification on or off and to set its time.
class MorningReminderBell extends StatelessWidget {
  const MorningReminderBell({required this.reminder, required this.hint, required this.text, super.key});

  final MorningReminder reminder;
  final String hint;
  final ReminderText? text;

  @override
  Widget build(BuildContext context) => IosBarButton(
    icon: CupertinoIcons.bell,
    tooltip: AppLocalizations.of(context).morningReminder,
    onPressed: () => showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      showDragHandle: true,
      builder: (_) => _Sheet(this),
    ),
  );
}

class _Sheet extends ConsumerStatefulWidget {
  const _Sheet(this.bell);

  final MorningReminderBell bell;

  @override
  ConsumerState<_Sheet> createState() => _SheetState();
}

class _SheetState extends ConsumerState<_Sheet> {
  late ReminderTime _time = widget.bell.reminder.load(ref.read(sharedPreferencesProvider));

  Future<void> _change(ReminderTime next) async {
    setState(() => _time = next);
    final prefs = ref.read(sharedPreferencesProvider);
    final apply = ref.read(applyMorningReminderProvider);
    await widget.bell.reminder.save(prefs, next);
    await apply(prefs, widget.bell.reminder, widget.bell.text);
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: _time.minutes ~/ 60, minute: _time.minutes % 60),
    );
    if (picked != null && mounted) await _change((enabled: true, minutes: picked.hour * 60 + picked.minute));
  }

  @override
  Widget build(BuildContext context) {
    final time = formatTime12(DateTime(2000, 1, 1, 0, _time.minutes));
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.only(bottom: Space.l),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SwitchListTile.adaptive(
              title: Text(AppLocalizations.of(context).morningReminder),
              subtitle: Text(widget.bell.hint),
              value: _time.enabled,
              onChanged: (on) => _change((enabled: on, minutes: _time.minutes)),
            ),
            ListTile(
              enabled: _time.enabled,
              leading: const Icon(CupertinoIcons.clock),
              title: Text(Localizations.localeOf(context).languageCode == 'ur' ? keepLtr(time) : time),
              onTap: _pickTime,
            ),
          ],
        ),
      ),
    );
  }
}
