import 'package:drift/drift.dart' show Value;
import 'package:flutter/cupertino.dart' show CupertinoIcons, CupertinoSearchTextField;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../../app/providers.dart';
import '../../../../core/storage/app_database.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/overdue.dart';
import 'udhaar_contact_screen.dart';
import '../../../../core/widgets/blurred_bar.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../../../core/widgets/card_slice.dart';
import '../../../../core/widgets/large_title_page.dart';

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
  Future<(String, String)?> _contactDialog(BuildContext context,
      {String initialName = '', String initialPhone = ''}) {
    final nameCtrl = TextEditingController(text: initialName);
    final phoneCtrl = TextEditingController(text: initialPhone);
    final l10n = AppLocalizations.of(context);
    return showDialog<(String, String)>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.udhaarAddContact),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameCtrl,
              autofocus: true,
              textCapitalization: TextCapitalization.words,
              decoration: InputDecoration(
                labelText: l10n.udhaarContactName,
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: phoneCtrl,
              keyboardType: TextInputType.phone,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: InputDecoration(
                labelText: l10n.udhaarPhone,
                hintText: '03001234567',
                prefixText: '+92 ',
                border: const OutlineInputBorder(),
              ),
              onSubmitted: (_) =>
                  Navigator.pop(ctx, (nameCtrl.text, phoneCtrl.text)),
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: Text(l10n.cancel)),
          FilledButton(
              onPressed: () =>
                  Navigator.pop(ctx, (nameCtrl.text, phoneCtrl.text)),
              child: Text(l10n.udhaarSave)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final db = ref.watch(appDatabaseProvider);

    final searchBar = Padding(
      padding: const EdgeInsets.fromLTRB(0, 0, 0, Space.m),
      child: CupertinoSearchTextField(
        controller: _search,
        placeholder: l10n.udhaarSearch,
        backgroundColor: AppTokens.of(context).fill,
        onChanged: (v) => setState(() => _query = v.toLowerCase()),
        onSuffixTap: () {
          _search.clear();
          setState(() => _query = '');
        },
      ),
    );

    final list = StreamBuilder<List<UdhaarEntry>>(
        stream: db.udhaarDao.watchAllEntries(),
        builder: (context, balSnap) {
          final entries = balSnap.data ?? const <UdhaarEntry>[];
          final balances = <int, double>{};
          for (final e in entries) {
            balances[e.contactId] =
                (balances[e.contactId] ?? 0) + (e.type == 'gave' ? e.amount : -e.amount);
          }
          final allOverdue = overdueByContact(entries);
          return StreamBuilder<List<UdhaarContact>>(
            stream: db.udhaarDao.watchContacts(),
            builder: (context, snap) {
              if (!snap.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              final all = snap.data!;
              final overdue = {
                for (final c in all)
                  if (allOverdue.containsKey(c.id)) c.id: allOverdue[c.id]!,
              };
              final filtered = _query.isEmpty
                  ? all
                  : all
                      .where((c) => c.name.toLowerCase().contains(_query))
                      .toList();

              if (all.isEmpty) {
                return _EmptyState(l10n: l10n, onAdd: _addContact);
              }

              final rows = filtered.where((c) {
                final b = balances[c.id] ?? 0;
                return switch (_filter) {
                  _UdhaarFilter.all => true,
                  _UdhaarFilter.lena => b > 0,
                  _UdhaarFilter.dena => b < 0,
                  _UdhaarFilter.late => overdue.containsKey(c.id),
                };
              }).toList();
              if (_byAmount) {
                rows.sort((a, b) => (balances[b.id] ?? 0).abs().compareTo((balances[a.id] ?? 0).abs()));
              }

              // Summary row — only count balances for contacts visible in
              // this list (vault contacts are excluded from `all`).
              double totalOwedToMe = 0;
              double totalIOwe = 0;
              for (final c in all) {
                final b = balances[c.id] ?? 0;
                if (b > 0) totalOwedToMe += b;
                if (b < 0) totalIOwe += b.abs();
              }

              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _SummaryBar(
                    owedToMe: totalOwedToMe,
                    iOwe: totalIOwe,
                    scheme: scheme,
                  ),
                  if (overdue.isNotEmpty)
                    _OverdueBanner(
                      names: all
                          .where((c) => overdue.containsKey(c.id))
                          .map((c) => c.name)
                          .join(', '),
                      l10n: l10n,
                      scheme: scheme,
                    ),
                  Padding(
                    padding: const EdgeInsets.only(bottom: Space.m),
                    child: Row(
                      children: [
                        Expanded(
                          child: SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              children: [
                                for (final f in _UdhaarFilter.values)
                                  Padding(
                                    padding: const EdgeInsets.only(right: 8),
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
                          icon: Icon(CupertinoIcons.arrow_up_arrow_down, size: 20, color: _byAmount ? scheme.primary : null),
                          onPressed: () => setState(() => _byAmount = !_byAmount),
                        ),
                      ],
                    ),
                  ),
                  for (var i = 0; i < rows.length; i++)
                    CardSlice(
                      index: i,
                      count: rows.length,
                      dividerIndent: 72,
                      inset: 0,
                      child: _ContactTile(
                        contact: rows[i],
                        balance: balances[rows[i].id] ?? 0,
                        late: overdue.containsKey(rows[i].id),
                        l10n: l10n,
                        scheme: scheme,
                        onTap: () => Navigator.of(context, rootNavigator: true).push(
                          MaterialPageRoute(
                            builder: (_) => UdhaarContactScreen(contact: rows[i]),
                          ),
                        ),
                        onMoveToVault: () => ref
                            .read(appDatabaseProvider)
                            .udhaarDao
                            .setContactSource(rows[i].id, 'vault'),
                      ),
                    ),
                ],
              );
            },
          );
        },
      );

    final addButton = FloatingActionButton.extended(
      onPressed: _addContact,
      icon: const Icon(CupertinoIcons.person_add),
      label: Text(l10n.udhaarAddContact),
    );

    return LargeTitlePage(
      title: l10n.udhaarTitle,
      floatingActionButton: AboveTabBar(child: addButton),
      children: [searchBar, list],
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

// ── Summary bar ──────────────────────────────────────────────────────────────

class _SummaryBar extends StatelessWidget {
  const _SummaryBar(
      {required this.owedToMe, required this.iOwe, required this.scheme});

  final double owedToMe;
  final double iOwe;
  final ColorScheme scheme;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final fmt = NumberFormat('#,##0', 'en');
    return Card(
      margin: const EdgeInsets.only(bottom: Space.m),
      child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Row(
        children: [
          Expanded(
            child: _SummaryCell(
              label: l10n.udhaarOwedToMe,
              amount: 'Rs. ${fmt.format(owedToMe)}',
              color: AppTokens.of(context).positive,
            ),
          ),
          Container(width: 1, height: 32, color: scheme.outlineVariant),
          Expanded(
            child: _SummaryCell(
              label: l10n.udhaarIOwe,
              amount: 'Rs. ${fmt.format(iOwe)}',
              color: scheme.error,
            ),
          ),
        ],
      ),
    ));
  }
}

class _SummaryCell extends StatelessWidget {
  const _SummaryCell(
      {required this.label, required this.amount, required this.color});

  final String label;
  final String amount;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Column(
      children: [
        Text(label,
            style: text.labelSmall
                ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant)),
        const SizedBox(height: 2),
        Text(amount,
            style: text.titleMedium
                ?.copyWith(fontWeight: FontWeight.w700, color: color)),
      ],
    );
  }
}

// ── Contact tile ─────────────────────────────────────────────────────────────

class _ContactTile extends StatelessWidget {
  const _ContactTile({
    required this.contact,
    required this.balance,
    required this.late,
    required this.l10n,
    required this.scheme,
    required this.onTap,
    required this.onMoveToVault,
  });

  final UdhaarContact contact;
  final double balance;
  final bool late;
  final AppLocalizations l10n;
  final ColorScheme scheme;
  final VoidCallback onTap;
  final VoidCallback onMoveToVault;

  @override
  Widget build(BuildContext context) {
    final fmt = NumberFormat('#,##0', 'en');
    final isPositive = balance >= 0;
    final color =
        isPositive ? AppTokens.of(context).positive : scheme.error;
    final label = isPositive ? l10n.udhaarOwes : l10n.udhaarYouOwe;

    return ListTile(
      onTap: onTap,
      onLongPress: () => showModalBottomSheet<void>(useRootNavigator: true, 
        context: context,
        builder: (sheet) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(CupertinoIcons.lock),
                title: Text(l10n.vaultMove),
                subtitle: Text(l10n.vaultMoveUdhaarHint),
                onTap: () {
                  Navigator.pop(sheet);
                  onMoveToVault();
                },
              ),
            ],
          ),
        ),
      ),
      leading: CircleAvatar(
        backgroundColor: scheme.primaryContainer,
        child: Text(
          contact.name.isNotEmpty
              ? contact.name[0].toUpperCase()
              : '?',
          style: TextStyle(
              color: scheme.onPrimaryContainer, fontWeight: FontWeight.w700),
        ),
      ),
      title: Text(contact.name,
          style: const TextStyle(fontWeight: FontWeight.w600)),
      subtitle: balance == 0
          ? Text(l10n.udhaarSettled,
              style: TextStyle(color: scheme.onSurfaceVariant))
          : late
              ? Text(l10n.udhaarLate,
                  style: TextStyle(color: scheme.error, fontWeight: FontWeight.w700))
              : Text(label, style: TextStyle(color: color)),
      trailing: balance == 0
          ? Icon(CupertinoIcons.checkmark_circle,
              color: scheme.onSurfaceVariant, size: 20)
          : Text(
              'Rs. ${fmt.format(balance.abs())}',
              style: TextStyle(
                  fontWeight: FontWeight.w700, color: color, fontSize: 15),
            ),
    );
  }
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
