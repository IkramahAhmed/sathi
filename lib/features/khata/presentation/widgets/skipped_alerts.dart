import 'package:drift/drift.dart' show Value;
import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../../app/providers.dart';
import '../../../../core/services/notification_capture_service.dart';
import '../../../../core/services/skipped_alerts.dart';
import '../../../../core/storage/app_database.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/quick_add.dart';
import '../../../../core/utils/text_format.dart';

/// "N bank alerts could not be read · Review" row shown above the Bank list.
class SkippedAlertsBanner extends StatelessWidget {
  const SkippedAlertsBanner({
    super.key,
    required this.count,
    required this.onReview,
  });

  final int count;
  final VoidCallback onReview;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Material(
        color: scheme.errorContainer,
        borderRadius: BorderRadius.circular(Radii.card),
        child: InkWell(
          borderRadius: BorderRadius.circular(Radii.card),
          onTap: onReview,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(
              children: [
                Icon(
                  CupertinoIcons.exclamationmark_circle,
                  size: 20,
                  color: scheme.onErrorContainer,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    l10n.bankSkippedBanner(count),
                    style: Theme.of(context).textTheme.bodyMedium
                        ?.copyWith(color: scheme.onErrorContainer),
                  ),
                ),
                Text(
                  l10n.bankSkippedReview,
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    color: scheme.onErrorContainer,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Lists the alerts that could not be read, so the user can add or ignore each one.
Future<void> showSkippedAlertsSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => const _SkippedAlertsSheet(),
  );
}

class _SkippedAlertsSheet extends ConsumerStatefulWidget {
  const _SkippedAlertsSheet();

  @override
  ConsumerState<_SkippedAlertsSheet> createState() =>
      _SkippedAlertsSheetState();
}

class _SkippedAlertsSheetState extends ConsumerState<_SkippedAlertsSheet> {
  List<SkippedAlert>? _alerts;
  final _amounts = <String, TextEditingController>{};
  final _incoming = <String>{};
  bool _closing = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final c in _amounts.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    final list = await SkippedAlerts.load();
    if (!mounted) return;
    setState(() => _alerts = list);
  }

  Future<void> _ignore(SkippedAlert a) async {
    // Remember it, so Android re-delivering the old notification does not bring it back.
    await NotificationCaptureService.markCaptured(a.id);
    await SkippedAlerts.remove(a.id);
    await _load();
  }

  Future<void> _add(SkippedAlert a) async {
    final amount = double.tryParse(
      (_amounts[a.id]?.text ?? '').replaceAll(',', '').trim(),
    );
    if (amount == null || amount <= 0) {
      HapticFeedback.mediumImpact();
      return;
    }
    final credit = _incoming.contains(a.id);
    final at = DateTime.fromMillisecondsSinceEpoch(a.timeMs);
    final text = a.text;
    await ref
        .read(appDatabaseProvider)
        .expensesDao
        .add(
          ExpensesCompanion.insert(
            amount: amount,
            date: DateFormat('yyyy-MM-dd').format(at),
            type: Value(credit ? 'income' : 'expense'),
            category: credit
                ? guessIncomeSource(text).name
                : guessExpenseCategory(text).name,
            note: Value('${a.bank}: $text'),
            source: const Value('bank'),
            createdAt: at,
          ),
        );
    await NotificationCaptureService.markCaptured(a.id);
    await SkippedAlerts.remove(a.id);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final alerts = _alerts;
    final bottom = MediaQuery.of(context).viewInsets.bottom;
    final dateLocale = dateLocaleOf(context);
    String when(DateTime t) => '${DateFormat('d MMM', dateLocale).format(t)}, ${formatTime12(t)}';

    // Nothing left to review: close by itself.
    // Only once: the sheet rebuilds while it slides away, and a second pop would
    // close the page underneath.
    if (alerts != null && alerts.isEmpty && !_closing) {
      _closing = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) Navigator.of(context).pop();
      });
    }

    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.85,
        ),
        child: ListView(
          shrinkWrap: true,
          padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + bottom),
          children: [
            Text(l10n.bankSkippedTitle, style: theme.textTheme.titleLarge),
            const SizedBox(height: 4),
            Text(
              l10n.bankSkippedHelp,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            if (alerts == null)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              )
            else
              for (final a in alerts) ...[
                _AlertCard(
                  alert: a,
                  when: when(DateTime.fromMillisecondsSinceEpoch(a.timeMs)),
                  controller: _amounts.putIfAbsent(
                    a.id,
                    TextEditingController.new,
                  ),
                  incoming: _incoming.contains(a.id),
                  onDirection: (v) => setState(
                    () => v ? _incoming.add(a.id) : _incoming.remove(a.id),
                  ),
                  onAdd: () => _add(a),
                  onIgnore: () => _ignore(a),
                ),
                const SizedBox(height: 10),
              ],
          ],
        ),
      ),
    );
  }
}

class _AlertCard extends StatelessWidget {
  const _AlertCard({
    required this.alert,
    required this.when,
    required this.controller,
    required this.incoming,
    required this.onDirection,
    required this.onAdd,
    required this.onIgnore,
  });

  final SkippedAlert alert;
  final String when;
  final TextEditingController controller;
  final bool incoming;
  final ValueChanged<bool> onDirection;
  final VoidCallback onAdd;
  final VoidCallback onIgnore;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppTokens.of(context).fill,
        borderRadius: BorderRadius.circular(Radii.card),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${alert.bank} · $when', style: theme.textTheme.labelMedium),
            const SizedBox(height: 4),
            Text(
              alert.text,
              maxLines: 6,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: controller,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: InputDecoration(
                      labelText: l10n.bankSkippedAmount,
                      isDense: true,
                      border: const OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: Text(l10n.bankOut),
                  selected: !incoming,
                  onSelected: (_) => onDirection(false),
                ),
                const SizedBox(width: 6),
                ChoiceChip(
                  label: Text(l10n.bankIn),
                  selected: incoming,
                  onSelected: (_) => onDirection(true),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: onIgnore,
                  child: Text(l10n.bankSkippedIgnore),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: onAdd,
                  child: Text(l10n.bankSkippedAdd),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
