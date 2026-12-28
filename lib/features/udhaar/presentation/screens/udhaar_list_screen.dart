import 'package:drift/drift.dart' show Value;
import 'package:flutter/cupertino.dart' show CupertinoIcons, CupertinoSearchTextField;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../../app/providers.dart';
import '../../../../core/storage/app_database.dart';
import '../../../../core/utils/text_format.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/overdue.dart';
import 'udhaar_contact_screen.dart';
import '../../../../core/sky/examples.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../../../core/widgets/large_title_page.dart';
import '../../../../core/widgets/sky_button.dart';
import '../settle_up.dart';
import '../udhaar_providers.dart';
import '../widgets/add_contact_dialog.dart';

enum _UdhaarFilter { all, lena, dena, late }

class UdhaarListScreen extends ConsumerStatefulWidget {
  const UdhaarListScreen({super.key, this.embedded = false});

  /// Kept for callers that still pass it. The page now always has its own title.
  final bool embedded;

  @override
  ConsumerState<UdhaarListScreen> createState() => _UdhaarListScreenState();
}

class _UdhaarListScreenState extends ConsumerState<UdhaarListScreen> {
  final _search = TextEditingController();
  String _query = '';
  _UdhaarFilter _filter = _UdhaarFilter.all;
  bool _byAmount = false;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _addContact() async {
    final result = await _contactDialog(context);
    if (result == null || result.$1.trim().isEmpty) return;
    await ref.read(appDatabaseProvider).udhaarDao.addContact(
          UdhaarContactsCompanion.insert(
            name: result.$1.trim(),
            phone: Value(result.$2.trim()),
            createdAt: DateTime.now().toUtc(),
          ),
        );
  }

  /// Returns (name, phone) or null if cancelled.
  Future<(String, String)?> _contactDialog(BuildContext context) =>
      showDialog<(String, String)>(context: context, builder: (_) => const AddContactDialog());

  void _open(UdhaarContact contact) => Navigator.of(context, rootNavigator: true).push(
    MaterialPageRoute<void>(builder: (_) => UdhaarContactScreen(contact: contact)),
  );

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final t = AppTokens.of(context);
    final contacts = ref.watch(udhaarContactsProvider).value;
    final entries = ref.watch(udhaarEntriesProvider).value ?? const <UdhaarEntry>[];
    final all = contacts ?? const <UdhaarContact>[];

    final balances = <int, double>{};
    final lastEntry = <int, UdhaarEntry>{};
    for (final e in entries) {
      balances[e.contactId] = (balances[e.contactId] ?? 0) + (e.type == 'gave' ? e.amount : -e.amount);
      final cur = lastEntry[e.contactId];
      if (cur == null || e.createdAt.isAfter(cur.createdAt)) lastEntry[e.contactId] = e;
    }
    final allOverdue = overdueByContact(entries);
    final overdue = {
      for (final c in all)
        if (allOverdue.containsKey(c.id)) c.id,
    };

    final rows = [
      for (final c in all)
        if (_query.isEmpty || c.name.toLowerCase().contains(_query))
          if (switch (_filter) {
            _UdhaarFilter.all => true,
            _UdhaarFilter.lena => (balances[c.id] ?? 0) > 0,
            _UdhaarFilter.dena => (balances[c.id] ?? 0) < 0,
            _UdhaarFilter.late => overdue.contains(c.id),
          })
            c,
    ];
    int bySize(UdhaarContact a, UdhaarContact b) =>
        (balances[b.id] ?? 0).abs().compareTo((balances[a.id] ?? 0).abs());
    if (_byAmount) rows.sort(bySize);

    return LargeTitlePage(
      title: l10n.udhaarTitle,
      top: _sky(l10n, [...all]..sort(bySize), balances),
      children: [
        if (contacts == null)
          const Padding(
            padding: EdgeInsets.all(Space.xxxl),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (all.isEmpty)
          _EmptyState(l10n: l10n, onAdd: _addContact)
        else ...[
          FilledButton(onPressed: _addContact, child: Text(l10n.udhaarAddContact)),
          const SizedBox(height: Space.m),
          CupertinoSearchTextField(
            controller: _search,
            placeholder: l10n.udhaarSearch,
            backgroundColor: t.fill,
            style: Theme.of(context).textTheme.bodyLarge,
            onChanged: (v) => setState(() => _query = v.toLowerCase()),
            onSuffixTap: () {
              _search.clear();
              setState(() => _query = '');
            },
          ),
          const SizedBox(height: Space.m),
          if (overdue.isNotEmpty)
            _OverdueBanner(
              names: all.where((c) => overdue.contains(c.id)).map((c) => c.name).join(', '),
              l10n: l10n,
              scheme: Theme.of(context).colorScheme,
            ),
          Row(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final f in _UdhaarFilter.values)
                        Padding(
                          padding: const EdgeInsetsDirectional.only(end: Space.s),
                          child: ChoiceChip(
                            label: Text(switch (f) {
                              _UdhaarFilter.all => l10n.filterAll,
                              _UdhaarFilter.lena => l10n.udhaarOwes,
                              _UdhaarFilter.dena => l10n.udhaarYouOwe,
                              _UdhaarFilter.late => l10n.udhaarLateTitle,
                            }),
                            selected: _filter == f,
                            onSelected: (_) => setState(() => _filter = f),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              IconButton(
                tooltip: l10n.udhaarSortAmount,
                icon: Icon(CupertinoIcons.arrow_up_arrow_down, size: 20, color: _byAmount ? t.accent : t.secondaryLabel),
                onPressed: () => setState(() => _byAmount = !_byAmount),
              ),
            ],
          ),
          for (final (i, c) in rows.indexed) ...[
            if (i > 0) const Divider(height: 1),
            _ContactTile(
              key: ValueKey(c.id),
              contact: c,
              balance: balances[c.id] ?? 0,
              late: overdue.contains(c.id),
              last: lastEntry[c.id],
              onTap: () => _open(c),
              onSettle: () => settleUp(context, ref, c, balances[c.id] ?? 0),
              onMoveToVault: () => ref.read(appDatabaseProvider).udhaarDao.setContactSource(c.id, 'vault'),
            ),
          ],
        ],
      ],
    );
  }

  /// The biggest amounts as boats. The big number is what the user has to give back,
  /// or what is coming when they owe nobody.
  SkyTop _sky(AppLocalizations l10n, List<UdhaarContact> bySize, Map<int, double> balances) {
    final fmt = NumberFormat('#,##0', 'en');
    var give = 0.0;
    var get = 0.0;
    for (final c in bySize) {
      final b = balances[c.id] ?? 0;
      b > 0 ? get += b : give -= b;
    }
    final shown = bySize.take(5).toList();
    return SkyTop(
      figure: BigFigure.of(fmt.format(give > 0 ? give : get), before: 'Rs'),
      sentence: Text(
        give > 0
            ? (get > 0 ? l10n.udhaarTopBoth(fmt.format(get)) : l10n.udhaarTopGive)
            : (get > 0 ? l10n.udhaarTopGet : l10n.udhaarTopCalm),
      ),
      scene: BoatsScene([
        for (final c in shown) Boat((balances[c.id] ?? 0).abs(), toMe: (balances[c.id] ?? 0) > 0),
      ]),
      labels: [
        for (final c in shown)
          if (balances[c.id] ?? 0 case final b)
            SkyLabel(
              firstWord(c.name),
              b == 0
                  ? l10n.skySettled
                  : b < 0
                  ? l10n.udhaarGive(shortNumber(-b))
                  : l10n.udhaarGet(shortNumber(b)),
              () => _open(c),
              c.name,
            ),
      ],
      rule: l10n.ruleUdhaar,
      example: SkyExamples.udhaar(l10n),
    );
  }
}

// ── Overdue banner ───────────────────────────────────────────────────────────

class _OverdueBanner extends StatelessWidget {
  const _OverdueBanner(
      {required this.names, required this.l10n, required this.scheme});

  final String names;
  final AppLocalizations l10n;
  final ColorScheme scheme;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: Space.m),
      decoration: ShapeDecoration(color: scheme.errorContainer, shape: AppShape.card),
      padding: const EdgeInsets.symmetric(horizontal: Space.l, vertical: Space.m),
      child: Row(
        children: [
          Icon(CupertinoIcons.exclamationmark_triangle, color: scheme.onErrorContainer, size: 20),
          const SizedBox(width: Space.s),
          Expanded(
            child: Text(
              '${l10n.udhaarLateTitle}: $names',
              style: TextStyle(color: scheme.onErrorContainer, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Contact tile ─────────────────────────────────────────────────────────────

class _ContactTile extends StatelessWidget {
  const _ContactTile({
    required this.contact,
    required this.balance,
    required this.late,
    required this.last,
    required this.onTap,
    required this.onSettle,
    required this.onMoveToVault,
    super.key,
  });

  final UdhaarContact contact;
  final double balance;
  final bool late;

  /// The entry recorded most recently for this contact, or null if there is none.
  final UdhaarEntry? last;
  final VoidCallback onTap;
  final VoidCallback onSettle;
  final VoidCallback onMoveToVault;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final t = AppTokens.of(context);
    final text = Theme.of(context).textTheme;
    final status = balance == 0
        ? l10n.udhaarSettled
        : late
        ? l10n.udhaarLate
        : balance > 0
        ? l10n.udhaarOwes
        : l10n.udhaarYouOwe;

    return InkWell(
      onTap: onTap,
      onLongPress: () => showModalBottomSheet<void>(
        useRootNavigator: true,
        context: context,
        builder: (sheet) => SafeArea(
          child: ListTile(
            leading: const Icon(CupertinoIcons.lock),
            title: Text(l10n.vaultMove),
            subtitle: Text(l10n.vaultMoveUdhaarHint),
            onTap: () {
              Navigator.pop(sheet);
              onMoveToVault();
            },
          ),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: Space.m),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(contact.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: text.titleMedium),
                  const SizedBox(height: 2),
                  Text(status, style: text.bodySmall?.copyWith(color: late && balance != 0 ? t.negative : null)),
                  if (last != null) Text(_lastChangeText(context, last!), style: text.bodySmall),
                ],
              ),
            ),
            const SizedBox(width: Space.s),
            Text(
              NumberFormat('#,##0', 'en').format(balance.abs()),
              style: text.titleMedium?.copyWith(color: balance > 0 ? t.positive : null),
            ),
            if (balance != 0) ...[
              const SizedBox(width: Space.m),
              FilledButton(style: quietButton(context), onPressed: onSettle, child: Text(l10n.udhaarSettleShort)),
            ],
          ],
        ),
      ),
    );
  }
}

/// "Last: 5 Dec · gave Rs. 500": when the latest entry was recorded and what it was.
String _lastChangeText(BuildContext context, UdhaarEntry e) {
  final l10n = AppLocalizations.of(context);
  final when = DateFormat.MMMd(dateLocaleOf(context)).format(e.createdAt.toLocal());
  final amount = NumberFormat('#,##0', 'en').format(e.amount);
  return e.type == 'gave' ? l10n.udhaarLastGave(when, amount) : l10n.udhaarLastReceived(when, amount);
}

// ── Empty state ───────────────────────────────────────────────────────────────

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.l10n, required this.onAdd});

  final AppLocalizations l10n;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(CupertinoIcons.person_2, size: 72,
                color: scheme.onSurfaceVariant),
            const SizedBox(height: 16),
            Text(l10n.udhaarEmpty,
                style: Theme.of(context).textTheme.titleMedium,
                textAlign: TextAlign.center),
            const SizedBox(height: 8),
            Text(l10n.udhaarEmptyHint,
                style: Theme.of(context)
                    .textTheme
                    .bodyMedium
                    ?.copyWith(color: scheme.onSurfaceVariant),
                textAlign: TextAlign.center),
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: onAdd,
              icon: const Icon(CupertinoIcons.person_add),
              label: Text(l10n.udhaarAddContact),
            ),
          ],
        ),
      ),
    );
  }
}
