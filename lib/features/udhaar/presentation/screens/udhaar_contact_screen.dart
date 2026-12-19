import 'package:drift/drift.dart' show Value;
import 'package:flutter/cupertino.dart'
    show
        CupertinoAlertDialog,
        CupertinoDialogAction,
        CupertinoIcons,
        showCupertinoDialog;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../app/providers.dart';
import '../../../../core/pdf/pdf_generator.dart';
import '../../../../core/storage/app_database.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/overdue.dart';
import '../../data/pay_info.dart';
import '../../domain/phone.dart';
import '../../domain/reminder_message.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../../../core/widgets/card_slice.dart';
import '../../../../core/widgets/large_title_page.dart';
import '../../domain/settle.dart';
import '../../../../core/utils/text_format.dart';

class UdhaarContactScreen extends ConsumerStatefulWidget {
  const UdhaarContactScreen({super.key, required this.contact});

  final UdhaarContact contact;

  @override
  ConsumerState<UdhaarContactScreen> createState() =>
      _UdhaarContactScreenState();
}

class _UdhaarContactScreenState extends ConsumerState<UdhaarContactScreen> {
  late UdhaarContact _contact;

  @override
  void initState() {
    super.initState();
    _contact = widget.contact;
  }

  Future<void> _addEntry(String type) async {
    final l10n = AppLocalizations.of(context);
    final result = await showModalBottomSheet<_EntryInput>(
      useRootNavigator: true,
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _AddEntrySheet(type: type, l10n: l10n),
    );
    if (result == null) return;
    await ref
        .read(appDatabaseProvider)
        .udhaarDao
        .addEntry(
          UdhaarEntriesCompanion.insert(
            contactId: _contact.id,
            amount: result.amount,
            type: type,
            note: Value(result.note),
            date: result.date,
            dueDate: Value(result.dueDate),
            createdAt: DateTime.now().toUtc(),
          ),
        );
  }

  /// Brings the balance to zero with one entry and keeps every older entry, like
  /// "settle up" in Splitwise. A balance owed to you is paid back (`received`);
  /// a balance you owe is paid (`gave`).
  Future<void> _settleUp(double balance) async {
    final settlement = settlementFor(balance);
    if (settlement == null) return;
    final l10n = AppLocalizations.of(context);
    final amount = settlement.amount;
    final shown = NumberFormat('#,##0.##', 'en').format(amount);
    final ok = await showCupertinoDialog<bool>(
      context: context,
      builder: (ctx) => CupertinoAlertDialog(
        title: Text(l10n.udhaarSettleTitle(_contact.name)),
        content: Text(l10n.udhaarSettleBody(shown)),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(l10n.cancel),
          ),
          CupertinoDialogAction(
            isDefaultAction: true,
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(l10n.udhaarSettleUp),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final now = DateTime.now();
    await ref
        .read(appDatabaseProvider)
        .udhaarDao
        .addEntry(
          UdhaarEntriesCompanion.insert(
            contactId: _contact.id,
            amount: amount,
            type: settlement.type,
            note: Value(l10n.udhaarSettleNote),
            date: DateFormat('yyyy-MM-dd').format(now),
            createdAt: now.toUtc(),
          ),
        );
  }

  Future<void> _editEntry(UdhaarEntry entry) async {
    final l10n = AppLocalizations.of(context);
    final result = await showModalBottomSheet<_EntryInput>(
      useRootNavigator: true,
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) =>
          _AddEntrySheet(type: entry.type, l10n: l10n, existing: entry),
    );
    if (result == null) return;
    await ref
        .read(appDatabaseProvider)
        .udhaarDao
        .updateEntry(
          entry.id,
          UdhaarEntriesCompanion(
            amount: Value(result.amount),
            type: Value(entry.type),
            note: Value(result.note),
            date: Value(result.date),
            dueDate: Value(result.dueDate),
          ),
        );
  }

  Future<void> _sendWhatsApp(double balance, List<UdhaarEntry> entries) async {
    final l10n = AppLocalizations.of(context);
    final fmt = NumberFormat('#,##0', 'en');
    final amount = fmt.format(balance.abs());
    final isLena = balance > 0;
    final intro = isLena
        ? l10n.udhaarWhatsAppLena(_contact.name, amount)
        : l10n.udhaarWhatsAppDena(_contact.name, amount);
    // How to pay is only useful when they owe me, not when I owe them.
    final payInfo = isLena ? await PayInfo.load() : '';
    final message = buildReminderMessage(
      intro: intro,
      entryLines: reminderEntryLines(
        entries,
        gave: l10n.udhaarWaGave,
        received: l10n.udhaarWaReceived,
      ),
      recentHeader: l10n.udhaarWaRecent,
      payInfo: payInfo,
      payHeader: l10n.udhaarWaPayTo,
    );
    if (!mounted) return;

    // If a usable phone is saved, open WhatsApp directly; otherwise share
    final number = whatsAppNumber(_contact.phone);
    if (number != null) {
      final uri = Uri.parse(
        'https://wa.me/$number?text=${Uri.encodeComponent(message)}',
      );
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
        return;
      }
    }
    // Fallback: system share sheet
    final uri = Uri.parse(
      'whatsapp://send?text=${Uri.encodeComponent(message)}',
    );
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(l10n.udhaarWhatsAppNotFound)));
      }
    }
  }

  Future<void> _editName() async {
    final l10n = AppLocalizations.of(context);
    final nameCtrl = TextEditingController(text: _contact.name);
    final phoneCtrl = TextEditingController(text: _contact.phone);
    final result = await showDialog<(String, String)>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.udhaarEditContact),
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
              onSubmitted: (_) =>
                  Navigator.pop(ctx, (nameCtrl.text, phoneCtrl.text)),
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
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.pop(ctx, (nameCtrl.text, phoneCtrl.text)),
            child: Text(l10n.udhaarSave),
          ),
        ],
      ),
    );
    if (result == null || result.$1.trim().isEmpty) return;
    await ref
        .read(appDatabaseProvider)
        .udhaarDao
        .updateContact(
          _contact.id,
          UdhaarContactsCompanion(
            name: Value(result.$1.trim()),
            phone: Value(result.$2.trim()),
          ),
        );
    setState(
      () => _contact = _contact.copyWith(
        name: result.$1.trim(),
        phone: result.$2.trim(),
      ),
    );
  }

  Future<void> _deleteContact() async {
    final l10n = AppLocalizations.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.udhaarDeleteContact),
        content: Text(l10n.udhaarDeleteContactConfirm(_contact.name)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
            ),
            child: Text(l10n.udhaarDelete),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      await ref.read(appDatabaseProvider).udhaarDao.deleteContact(_contact.id);
      if (mounted) Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final db = ref.watch(appDatabaseProvider);

    return StreamBuilder<List<UdhaarEntry>>(
      stream: db.udhaarDao.watchEntries(_contact.id),
      builder: (context, snap) {
        if (!snap.hasData) {
          return Scaffold(
            appBar: AppBar(title: Text(_contact.name)),
            body: const Center(child: CircularProgressIndicator()),
          );
        }
        final entries = snap.data!;

        // Compute running balance
        double balance = 0;
        for (final e in entries) {
          balance += e.type == 'gave' ? e.amount : -e.amount;
        }

        return LargeTitleScaffold(
          title: _contact.name,
          showBack: true,
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (entries.isNotEmpty)
                IosBarButton(
                  icon: CupertinoIcons.doc_text,
                  tooltip: l10n.udhaarPdfPassbook,
                  onPressed: () =>
                      shareUdhaarPassbookPdf(_contact, entries, balance),
                ),
              if (balance != 0)
                IosBarButton(
                  icon: CupertinoIcons.chat_bubble,
                  tooltip: l10n.udhaarWhatsAppReminder,
                  onPressed: () => _sendWhatsApp(balance, entries),
                  child: Image.asset(
                    'assets/whatsapp.png',
                    width: 24,
                    height: 24,
                    errorBuilder: (_, __, ___) =>
                        const Icon(CupertinoIcons.chat_bubble, size: 24),
                  ),
                ),
              IosBarButton(
                icon: CupertinoIcons.pencil,
                tooltip: l10n.udhaarEditContact,
                onPressed: _editName,
              ),
              IosBarButton(
                icon: CupertinoIcons.delete,
                tooltip: l10n.udhaarDeleteContact,
                onPressed: _deleteContact,
              ),
            ],
          ),
          headerSlivers: [
            SliverToBoxAdapter(
              child: _BalanceHeader(
                balance: balance,
                contact: _contact,
                scheme: scheme,
                l10n: l10n,
              ),
            ),
          ],
          body: Column(
            children: [
              Expanded(
                child: entries.isEmpty
                    ? _EmptyLedger(l10n: l10n)
                    : _EntryList(
                        entries: entries,
                        l10n: l10n,
                        scheme: scheme,
                        onDelete: (id) => ref
                            .read(appDatabaseProvider)
                            .udhaarDao
                            .deleteEntry(id),
                        onEdit: _editEntry,
                      ),
              ),
              _ActionButtons(
                l10n: l10n,
                onSettle: balance == 0 ? null : () => _settleUp(balance),
                onGave: () => _addEntry('gave'),
                onReceived: () => _addEntry('received'),
              ),
            ],
          ),
        );
      },
    );
  }
}

// ── Balance header ────────────────────────────────────────────────────────────

class _BalanceHeader extends StatelessWidget {
  const _BalanceHeader({
    required this.balance,
    required this.contact,
    required this.scheme,
    required this.l10n,
  });

  final double balance;
  final UdhaarContact contact;
  final ColorScheme scheme;
  final AppLocalizations l10n;

  @override
  Widget build(BuildContext context) {
    final fmt = NumberFormat('#,##0.##', 'en');
    final isPositive = balance >= 0;
    final color = balance == 0
        ? scheme.onSurfaceVariant
        : isPositive
        ? AppTokens.of(context).positive
        : scheme.error;
    final label = balance == 0
        ? l10n.udhaarSettled
        : isPositive
        ? l10n.udhaarOwesYou(contact.name)
        : l10n.udhaarYouOweContact(contact.name);

    return Card(
      margin: const EdgeInsets.fromLTRB(Space.l, Space.s, Space.l, Space.m),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 16),
        child: SizedBox(
          width: double.infinity,
          child: Column(
            children: [
              Text(
                label,
                style: Theme.of(context).textTheme.bodyMedium
                    ?.copyWith(color: scheme.onSurfaceVariant),
              ),
              const SizedBox(height: 4),
              Text(
                balance == 0
                    ? l10n.udhaarClear
                    : 'Rs. ${fmt.format(balance.abs())}',
                style: Theme.of(context).textTheme.headlineMedium
                    ?.copyWith(fontWeight: FontWeight.w800, color: color),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Entry list ────────────────────────────────────────────────────────────────

class _EntryList extends StatelessWidget {
  const _EntryList({
    required this.entries,
    required this.l10n,
    required this.scheme,
    required this.onDelete,
    required this.onEdit,
  });

  final List<UdhaarEntry> entries;
  final AppLocalizations l10n;
  final ColorScheme scheme;
  final Future<void> Function(int id) onDelete;
  final Future<void> Function(UdhaarEntry entry) onEdit;

  @override
  Widget build(BuildContext context) {
    final fmt = NumberFormat('#,##0.##', 'en');
    return ListView.builder(
      padding: const EdgeInsets.only(bottom: Space.m),
      itemCount: entries.length,
      itemBuilder: (_, i) {
        final e = entries[i];
        final isGave = e.type == 'gave';
        final color = isGave ? AppTokens.of(context).positive : scheme.error;
        final sign = isGave ? '+' : '−';
        final dateLabel = DateFormat('d MMM yyyy', dateLocaleOf(context))
            .format(DateTime.parse(e.date));

        return CardSlice(
          key: ValueKey(e.id),
          index: i,
          count: entries.length,
          child: Dismissible(
            key: ValueKey(e.id),
            direction: DismissDirection.endToStart,
            confirmDismiss: (_) => showCupertinoDialog<bool>(
              context: context,
              builder: (ctx) => CupertinoAlertDialog(
                title: Text(l10n.udhaarDeleteEntry),
                content: Text('Rs. ${fmt.format(e.amount)}'),
                actions: [
                  CupertinoDialogAction(
                    onPressed: () => Navigator.pop(ctx, false),
                    child: Text(l10n.cancel),
                  ),
                  CupertinoDialogAction(
                    isDestructiveAction: true,
                    onPressed: () => Navigator.pop(ctx, true),
                    child: Text(l10n.udhaarDelete),
                  ),
                ],
              ),
            ),
            onDismissed: (_) => onDelete(e.id),
            background: Container(
              color: scheme.error,
              alignment: Alignment.centerRight,
              padding: const EdgeInsets.only(right: 20),
              child: Icon(CupertinoIcons.delete, color: scheme.onError),
            ),
            child: ListTile(
              onTap: () => onEdit(e),
              leading: CircleAvatar(
                radius: 20,
                backgroundColor: isGave
                    ? AppTokens.of(context).positive.withAlpha(30)
                    : scheme.errorContainer,
                child: Icon(
                  isGave ? CupertinoIcons.arrow_up : CupertinoIcons.arrow_down,
                  size: 18,
                  color: color,
                ),
              ),
              title: Text(
                '$sign Rs. ${fmt.format(e.amount)}',
                style: TextStyle(fontWeight: FontWeight.w700, color: color),
              ),
              subtitle: Text(
                [
                  if (e.note.isNotEmpty) e.note,
                  dateLabel,
                  if (e.dueDate != null)
                    '${l10n.udhaarDueOn}: ${DateFormat('d MMM yyyy', dateLocaleOf(context)).format(DateTime.parse(e.dueDate!))}',
                ].join(' · '),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: isGave && e.dueDate != null && isPastDue(e.dueDate!)
                    ? TextStyle(
                        color: scheme.error,
                        fontWeight: FontWeight.w600,
                      )
                    : null,
              ),
            ),
          ),
        );
      },
    );
  }
}

// ── Action buttons ────────────────────────────────────────────────────────────

class _ActionButtons extends StatelessWidget {
  const _ActionButtons({
    required this.l10n,
    required this.onGave,
    required this.onReceived,
    this.onSettle,
  });

  final AppLocalizations l10n;
  final VoidCallback onGave;
  final VoidCallback onReceived;

  /// Null when the balance is already zero.
  final VoidCallback? onSettle;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (onSettle != null) ...[
              SizedBox(
                width: double.infinity,
                child: FilledButton.tonalIcon(
                  key: const ValueKey('udhaar-settle'),
                  onPressed: onSettle,
                  icon: const Icon(CupertinoIcons.checkmark_circle, size: 18),
                  label: Text(l10n.udhaarSettleUp),
                ),
              ),
              const SizedBox(height: 8),
            ],
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: onGave,
                    style: FilledButton.styleFrom(
                      backgroundColor: AppTokens.of(context).positive,
                      foregroundColor: Colors.white,
                    ),
                    icon: const Icon(CupertinoIcons.arrow_up, size: 18),
                    label: Text(l10n.udhaarGave),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: onReceived,
                    style: FilledButton.styleFrom(
                      backgroundColor: scheme.error,
                      foregroundColor: scheme.onError,
                    ),
                    icon: const Icon(CupertinoIcons.arrow_down, size: 18),
                    label: Text(l10n.udhaarReceived),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ── Empty ledger ──────────────────────────────────────────────────────────────

class _EmptyLedger extends StatelessWidget {
  const _EmptyLedger({required this.l10n});

  final AppLocalizations l10n;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.receipt_long_outlined,
              size: 64,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: 16),
            Text(
              l10n.udhaarNoEntries,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

// ── Add entry bottom sheet ────────────────────────────────────────────────────

class _EntryInput {
  const _EntryInput({
    required this.amount,
    required this.note,
    required this.date,
    this.dueDate,
  });

  final double amount;
  final String note;
  final String date;
  final String? dueDate;
}

class _AddEntrySheet extends StatefulWidget {
  const _AddEntrySheet({required this.type, required this.l10n, this.existing});

  final String type;
  final AppLocalizations l10n;
  final UdhaarEntry? existing;

  @override
  State<_AddEntrySheet> createState() => _AddEntrySheetState();
}

class _AddEntrySheetState extends State<_AddEntrySheet> {
  late final TextEditingController _amountCtrl;
  late final TextEditingController _noteCtrl;
  late DateTime _date;
  DateTime? _due;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _amountCtrl = TextEditingController(
      text: e != null
          ? e.amount.toStringAsFixed(e.amount % 1 == 0 ? 0 : 2)
          : '',
    );
    _noteCtrl = TextEditingController(text: e?.note ?? '');
    _date = e != null ? DateTime.parse(e.date) : DateTime.now();
    _due = e?.dueDate != null ? DateTime.parse(e!.dueDate!) : null;
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  String _fmt(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  String get _dateStr => _fmt(_date);

  Future<void> _pickDue() async {
    final now = DateTime.now();
    final initial = _due ?? now.add(const Duration(days: 7));
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: initial.isBefore(now) ? initial : now,
      lastDate: DateTime(2100),
    );
    if (picked != null) setState(() => _due = picked);
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
    );
    if (picked != null) setState(() => _date = picked);
  }

  void _submit() {
    final amount = double.tryParse(_amountCtrl.text.trim());
    if (amount == null || amount <= 0) return;
    Navigator.pop(
      context,
      _EntryInput(
        amount: amount,
        note: _noteCtrl.text.trim(),
        date: _dateStr,
        dueDate: _due != null ? _fmt(_due!) : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = widget.l10n;
    final isGave = widget.type == 'gave';
    final isEdit = widget.existing != null;
    final scheme = Theme.of(context).colorScheme;
    final color = isGave ? AppTokens.of(context).positive : scheme.error;
    final title = isEdit
        ? l10n.udhaarEditEntry
        : (isGave ? l10n.udhaarGave : l10n.udhaarReceived);

    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        16,
        16,
        MediaQuery.of(context).viewInsets.bottom + 16,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                isGave ? CupertinoIcons.arrow_up : CupertinoIcons.arrow_down,
                color: color,
              ),
              const SizedBox(width: 8),
              Text(
                title,
                style: Theme.of(context).textTheme.titleLarge
                    ?.copyWith(fontWeight: FontWeight.w700, color: color),
              ),
            ],
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _amountCtrl,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}')),
            ],
            decoration: InputDecoration(
              prefixText: 'Rs. ',
              labelText: l10n.udhaarAmount,
              border: const OutlineInputBorder(),
            ),
            onSubmitted: (_) => _submit(),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _noteCtrl,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(
              labelText: l10n.udhaarNote,
              border: const OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 8),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.calendar_today_outlined),
            title: Text(DateFormat.yMMMd(dateLocaleOf(context)).format(_date)),
            trailing: TextButton(
              onPressed: _pickDate,
              child: Text(l10n.udhaarChangeDate),
            ),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.event_outlined),
            title: Text(
              _due == null
                  ? l10n.udhaarNoDueDate
                  : '${l10n.udhaarDueOn}: ${DateFormat.yMMMd(dateLocaleOf(context)).format(_due!)}',
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (_due != null)
                  IconButton(
                    icon: const Icon(Icons.close, size: 18),
                    onPressed: () => setState(() => _due = null),
                  ),
                TextButton(
                  onPressed: _pickDue,
                  child: Text(
                    _due == null
                        ? l10n.udhaarSetDueDate
                        : l10n.udhaarChangeDate,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: _submit,
              style: FilledButton.styleFrom(
                backgroundColor: color,
                foregroundColor: isGave ? Colors.white : scheme.onError,
              ),
              child: Text(l10n.udhaarSave),
            ),
          ),
        ],
      ),
    );
  }
}
