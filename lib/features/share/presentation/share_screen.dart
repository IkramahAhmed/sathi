import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../app/providers.dart';
import '../../../core/services/notification_capture_service.dart' show NotificationTransaction;
import '../../../core/storage/app_database.dart';
import '../../../l10n/app_localizations.dart';
import '../../khata/background/budget_check.dart';
import '../../khata/domain/quick_add.dart';
import '../../khata/presentation/providers/khata_providers.dart';
import '../../udhaar/data/quick_ledger_saver.dart';
import '../../udhaar/domain/ledger_phrase.dart';
import '../../udhaar/domain/quick_entry.dart';
import '../../udhaar/presentation/udhaar_providers.dart';
import '../domain/shared_text.dart';

/// Where text shared from another app (a WhatsApp message, an SMS, a pasted bank alert)
/// lands. It shows what Saathi understood and saves only when the user taps Save.
class ShareScreen extends ConsumerStatefulWidget {
  const ShareScreen({required this.text, super.key});
  final String text;

  @override
  ConsumerState<ShareScreen> createState() => _ShareScreenState();
}

class _ShareScreenState extends ConsumerState<ShareScreen> {
  late final _controller = TextEditingController(text: widget.text);
  final _fmt = NumberFormat('#,##0.##', 'en');
  int? _pickedId;
  bool _saving = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  QuickResolution? _resolve() => resolveSharedText(
    _controller.text,
    contacts: ref.read(udhaarContactsProvider).value ?? const [],
    custom: [
      for (final c in ref.read(categoryCatalogProvider).custom) (key: c.key, name: c.customName ?? ''),
    ],
  );

  String _ledgerLine(LedgerResolution r, AppLocalizations l10n) {
    final p = r.phrase;
    final name = r.only?.name ?? p.name;
    return p.direction == LedgerDirection.gave
        ? l10n.quickLedgerGave(_fmt.format(p.amount), name)
        : l10n.quickLedgerGot(_fmt.format(p.amount), name);
  }

  String _bankLine(NotificationTransaction tx, AppLocalizations l10n) => tx.isCredit
      ? l10n.shareBankGot(_fmt.format(tx.amount), tx.bankName)
      : l10n.shareBankSpent(_fmt.format(tx.amount), tx.bankName);

  String _expenseLine(QuickEntry e, AppLocalizations l10n) {
    final category = e.isIncome
        ? e.incomeSource.label(l10n)
        : ref.read(categoryCatalogProvider).resolve(e.categoryKey).label(l10n);
    return l10n.todayQuickAddPreview(_fmt.format(e.amount), category);
  }

  Future<void> _save(QuickResolution r) async {
    if (_saving) return;
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final db = ref.read(appDatabaseProvider);
    final now = DateTime.now();

    if (r is LedgerResolution) {
      UdhaarContact? contact = r.only;
      if (r.needsChoice) {
        contact = r.matches.where((c) => c.id == _pickedId).firstOrNull;
        if (contact == null) {
          messenger.showSnackBar(SnackBar(content: Text(l10n.quickLedgerNeedPick(r.phrase.name))));
          return;
        }
      }
      setState(() => _saving = true);
      await saveLedgerPhrase(db, r.phrase, contact: contact);
    } else if (r is BankAlertResolution) {
      setState(() => _saving = true);
      final tx = r.tx;
      await db.expensesDao.add(
        ExpensesCompanion.insert(
          amount: tx.amount,
          date: DateFormat('yyyy-MM-dd').format(tx.timestamp),
          type: Value(tx.isCredit ? 'income' : 'expense'),
          category: tx.isCredit ? guessIncomeSource(tx.body).name : guessExpenseCategory(tx.body).name,
          note: Value('${tx.bankName}: ${tx.body}'),
          source: const Value('bank'),
          createdAt: tx.timestamp,
        ),
      );
    } else if (r is ExpenseResolution) {
      setState(() => _saving = true);
      final e = r.entry;
      await db.expensesDao.add(
        ExpensesCompanion.insert(
          amount: e.amount,
          category: e.categoryKey,
          type: Value(e.isIncome ? 'income' : 'expense'),
          note: Value(e.note),
          date: DateFormat('yyyy-MM-dd').format(now),
          createdAt: now.toUtc(),
        ),
      );
      if (!e.isIncome) {
        checkBudgetAndNotify(
          db: db,
          yearMonth: DateFormat('yyyy-MM').format(now),
          categoryKey: e.categoryKey,
          addedAmount: e.amount,
        );
      }
    } else {
      return;
    }
    if (!mounted) return;
    messenger.showSnackBar(SnackBar(content: Text(l10n.shareSaved)));
    Navigator.of(context).maybePop();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final small = Theme.of(context).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant);
    ref.watch(udhaarContactsProvider);
    final r = _resolve();

    final String? line = switch (r) {
      LedgerResolution() => _ledgerLine(r, l10n),
      BankAlertResolution() => _bankLine(r.tx, l10n),
      ExpenseResolution() => _expenseLine(r.entry, l10n),
      _ => null,
    };

    return Scaffold(
      appBar: AppBar(title: Text(l10n.shareTitle)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
            key: const Key('share-text'),
            controller: _controller,
            minLines: 2,
            maxLines: 6,
            onChanged: (_) => setState(() => _pickedId = null),
            decoration: InputDecoration(labelText: l10n.shareTextLabel, border: const OutlineInputBorder()),
          ),
          const SizedBox(height: 16),
          if (line == null)
            Text(l10n.shareNoAmount, key: const Key('share-no-amount'), style: small)
          else
            Card(
              margin: EdgeInsets.zero,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(line, key: const Key('share-line'), style: Theme.of(context).textTheme.titleMedium),
                    if (r is LedgerResolution && r.isNewPerson) ...[
                      const SizedBox(height: 4),
                      Text(l10n.quickLedgerNew, style: small),
                    ],
                    if (r is LedgerResolution && r.needsChoice) ...[
                      const SizedBox(height: 8),
                      Text(l10n.quickLedgerPick(r.phrase.name), style: small),
                      Wrap(
                        spacing: 8,
                        children: [
                          for (final c in r.matches)
                            ChoiceChip(
                              key: Key('share-pick-${c.id}'),
                              label: Text(c.phone.isEmpty ? '${c.name} · #${c.id}' : '${c.name} · ${c.phone}'),
                              selected: _pickedId == c.id,
                              onSelected: (_) => setState(() => _pickedId = c.id),
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(onPressed: () => Navigator.of(context).maybePop(), child: Text(l10n.cancel)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton(
                  key: const Key('share-save'),
                  onPressed: r == null || _saving ? null : () => _save(r),
                  child: Text(l10n.save),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
