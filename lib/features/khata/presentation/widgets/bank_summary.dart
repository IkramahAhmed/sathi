import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../../app/providers.dart';
import '../../../../core/pdf/pdf_generator.dart';
import '../../../../core/storage/app_database.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../../../core/utils/text_format.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/bank_statement.dart';

/// How much was spent and received in the chosen month (and the month before it), with a
/// button to download a bank statement. Totals follow the selected bank, if one is chosen.
class BankSummaryCard extends ConsumerWidget {
  const BankSummaryCard({required this.month, required this.thisMonth, required this.bank, super.key});

  final DateTime month;
  final List<Expense> thisMonth;
  final String? bank;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final fmt = NumberFormat('#,##0', 'en');
    final locale = dateLocaleOf(context);
    final prev = DateTime(month.year, month.month - 1);
    final now = bankTotals(thisMonth, bank: bank);

    Widget amounts(BankTotals t, {required bool big}) {
      final style = big ? text.titleMedium : text.bodyMedium;
      return Row(
        children: [
          Expanded(
            child: Text(
              '${l10n.bankSpentLabel}  ${keepLtr('Rs ${fmt.format(t.spent)}')}',
              style: style?.copyWith(color: scheme.error, fontWeight: FontWeight.w700),
            ),
          ),
          Expanded(
            child: Text(
              '${l10n.bankReceivedLabel}  ${keepLtr('Rs ${fmt.format(t.received)}')}',
              style: style?.copyWith(color: AppTokens.of(context).positive, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 4),
      child: Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      DateFormat.yMMMM(locale).format(month),
                      style: text.labelLarge?.copyWith(color: scheme.onSurfaceVariant),
                    ),
                  ),
                  IconButton(
                    key: const ValueKey('bank-statement'),
                    tooltip: l10n.bankStatementTitle,
                    icon: const Icon(CupertinoIcons.arrow_down_doc),
                    onPressed: () => showBankStatementSheet(context, ref, bank: bank),
                  ),
                ],
              ),
              amounts(now, big: true),
              const SizedBox(height: 10),
              StreamBuilder<List<Expense>>(
                stream: ref.watch(appDatabaseProvider).expensesDao.watchBankMonth(DateFormat('yyyy-MM').format(prev)),
                builder: (context, snap) {
                  final t = bankTotals(snap.data ?? const [], bank: bank);
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${l10n.bankPrevMonth} · ${DateFormat.MMMM(locale).format(prev)}',
                        style: text.labelMedium?.copyWith(color: scheme.onSurfaceVariant),
                      ),
                      const SizedBox(height: 2),
                      amounts(t, big: false),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Lets the user pick a period and shares a bank statement PDF for it.
Future<void> showBankStatementSheet(BuildContext context, WidgetRef ref, {String? bank}) async {
  final l10n = AppLocalizations.of(context);
  final n = DateTime.now();
  final today = DateTime(n.year, n.month, n.day);
  final locale = dateLocaleOf(context);
  final shortDate = DateFormat.yMMMd(locale);

  Future<void> make(DateTime from, DateTime to) async {
    final dao = ref.read(appDatabaseProvider).expensesDao;
    var entries = await dao.bankBetween(statementDateKey(from), statementDateKey(to));
    if (bank != null) entries = entries.where((e) => bankNameOf(e) == bank).toList();
    final ok = await shareBankStatementPdf(entries, from, to, bank: bank);
    if (!ok && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(l10n.bankStmtEmpty)));
    }
  }

  final choice = await showModalBottomSheet<int>(
    context: context,
    // Above the bottom bar, so the last choice ("Pick dates") is not hidden behind it.
    useRootNavigator: true,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
              child: Text(l10n.bankStatementTitle, style: Theme.of(ctx).textTheme.titleLarge),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text(
                bank == null ? l10n.bankStatementHelp : '${l10n.bankStatementHelp}\n${l10n.bankStmtBank(bank)}',
                style: Theme.of(ctx).textTheme.bodyMedium,
              ),
            ),
            for (final (months, label) in [
              (1, l10n.bankStmt1),
              (3, l10n.bankStmt3),
              (6, l10n.bankStmt6),
              (12, l10n.bankStmt12),
            ])
              ListTile(
                leading: const Icon(Icons.picture_as_pdf_outlined),
                title: Text(label),
                subtitle: Text('${shortDate.format(statementStart(today, months))} – ${shortDate.format(today)}'),
                onTap: () => Navigator.pop(ctx, months),
              ),
            ListTile(
              leading: const Icon(Icons.date_range_outlined),
              title: Text(l10n.bankStmtCustom),
              onTap: () => Navigator.pop(ctx, 0),
            ),
          ],
        ),
      ),
    ),
  );
  if (choice == null || !context.mounted) return;
  if (choice > 0) {
    await make(statementStart(today, choice), today);
    return;
  }
  final range = await showDateRangePicker(
    context: context,
    firstDate: DateTime(today.year - 3),
    lastDate: today,
    initialDateRange: DateTimeRange(start: statementStart(today, 3), end: today),
  );
  if (range != null) await make(range.start, range.end);
}
