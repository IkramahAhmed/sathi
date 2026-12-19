import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:intl/intl.dart';

import '../../../../core/utils/text_format.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../prayer/presentation/providers/prayer_providers.dart' show todayDateProvider;
import 'categories_screen.dart';
import '../../../../core/storage/app_database.dart';
import '../providers/khata_providers.dart';
import '../../../../core/widgets/large_title_page.dart';

class BudgetScreen extends ConsumerStatefulWidget {
  const BudgetScreen({super.key});

  @override
  ConsumerState<BudgetScreen> createState() => _BudgetScreenState();
}

class _BudgetScreenState extends ConsumerState<BudgetScreen> {
  final Map<String, TextEditingController> _controllers = {};

  @override
  void initState() {
    super.initState();
  }

  /// A field for [key], created on first use so categories added while this
  /// screen is open get one too.
  TextEditingController _controllerFor(String key) => _controllers.putIfAbsent(key, () {
        final current = ref.read(budgetNotifierProvider)[key] ?? 0;
        return TextEditingController(text: current > 0 ? _fmt(current) : '');
      });

  @override
  void dispose() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  String _fmt(double v) =>
      v == v.truncateToDouble() ? v.toInt().toString() : v.toStringAsFixed(2);

  Future<void> _save(AppLocalizations l10n) async {
    final budgets = <String, double>{};
    for (final cat in ref.read(categoryCatalogProvider).all) {
      final raw = _controllerFor(cat.key).text.trim();
      budgets[cat.key] = double.tryParse(raw) ?? 0;
    }
    await ref.read(budgetNotifierProvider.notifier).saveAll(budgets);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.khataBudgetSaved), duration: const Duration(seconds: 2)),
      );
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final today = ref.watch(todayDateProvider);
    final saved = ref.watch(budgetNotifierProvider);
    final fmt = NumberFormat('#,##0', 'en');
    Map<String, double> spentBy(Iterable<Expense> rows) {
      final out = <String, double>{};
      for (final e in rows) {
        if (e.type == 'income') continue;
        out[e.category] = (out[e.category] ?? 0) + e.amount;
      }
      return out;
    }

    final thisMonth = spentBy(ref.watch(monthSpendingProvider((today.year, today.month))).value ?? const []);
    final prev = DateTime(today.year, today.month - 1); // January's previous month is December
    final lastMonth = spentBy(ref.watch(monthSpendingProvider((prev.year, prev.month))).value ?? const []);

    return LargeTitleScaffold(
      title: l10n.khataBudget,
      showBack: true,
      trailing: IosBarButton(
        icon: CupertinoIcons.tag,
        tooltip: l10n.categoriesManage,
        onPressed: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const CategoriesScreen()),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 8, 4, 16),
            child: Text(l10n.khataBudgetHint, style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
          ),
          for (final cat in ref.watch(categoryCatalogProvider).all)
            Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
              Row(
                children: [
                  CircleAvatar(
                    radius: 18,
                    backgroundColor: scheme.secondaryContainer,
                    child: cat.iconWidget(size: 18, color: scheme.onSecondaryContainer),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(cat.label(l10n), style: text.bodyLarge),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 110,
                    child: TextField(
                      controller: _controllerFor(cat.key),
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      inputFormatters: [
                        FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}')),
                      ],
                      textAlign: TextAlign.right,
                      style: text.bodyLarge,
                      decoration: InputDecoration(
                        prefixText: 'Rs. ',
                        prefixStyle: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                        hintText: '0',
                        isDense: true,
                        border: const OutlineInputBorder(),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                      ),
                    ),
                  ),
                ],
              ),
              _SpendLine(
                budget: saved[cat.key] ?? 0,
                thisMonth: thisMonth[cat.key] ?? 0,
                lastMonth: lastMonth[cat.key] ?? 0,
                format: (v) => keepLtr('Rs ${fmt.format(v)}'),
              ),
                ],
              ),
            ),
          const SizedBox(height: 32),
          FilledButton(
            onPressed: () => _save(l10n),
            child: Text(l10n.done),
          ),
        ],
      ),
    );
  }
}


/// Under each category: how much of the budget is used this month (green, orange at 80%, red
/// when over), and what was spent last month, to help choose next month's budget.
class _SpendLine extends StatelessWidget {
  const _SpendLine({required this.budget, required this.thisMonth, required this.lastMonth, required this.format});

  final double budget;
  final double thisMonth;
  final double lastMonth;
  final String Function(double) format;

  @override
  Widget build(BuildContext context) {
    if (budget <= 0 && thisMonth <= 0 && lastMonth <= 0) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final used = budget > 0 ? thisMonth / budget : 0.0;
    final color = used >= 1
        ? scheme.error
        : used >= 0.8
            ? Colors.orange.shade800
            : Colors.green.shade700;
    return Padding(
      padding: const EdgeInsets.only(left: 48, top: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (budget > 0)
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                key: const ValueKey('budget-bar'),
                value: used.clamp(0.0, 1.0),
                minHeight: 8,
                color: color,
                backgroundColor: scheme.surfaceContainerHighest,
              ),
            ),
          const SizedBox(height: 4),
          Text(
            budget > 0 && used >= 1
                ? l10n.budgetOver(format(thisMonth - budget))
                : l10n.budgetSpentLine(format(thisMonth), format(lastMonth)),
            style: text.bodySmall?.copyWith(
              color: budget > 0 && used >= 1 ? scheme.error : scheme.onSurfaceVariant,
              fontWeight: budget > 0 && used >= 1 ? FontWeight.w700 : null,
            ),
          ),
        ],
      ),
    );
  }
}
