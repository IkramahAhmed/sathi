import 'package:drift/drift.dart' show Value;
import 'package:flutter/cupertino.dart' show CupertinoAlertDialog, CupertinoDialogAction, showCupertinoDialog;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../app/providers.dart';
import '../../../core/storage/app_database.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/settle.dart';

/// Asks first, then records the entry that brings [contact]'s balance to zero.
Future<void> settleUp(BuildContext context, WidgetRef ref, UdhaarContact contact, double balance) async {
  final settlement = settlementFor(balance);
  if (settlement == null) return;
  final l10n = AppLocalizations.of(context);
  final dao = ref.read(appDatabaseProvider).udhaarDao;
  final ok = await showCupertinoDialog<bool>(
    context: context,
    builder: (ctx) => CupertinoAlertDialog(
      title: Text(l10n.udhaarSettleTitle(contact.name)),
      content: Text(l10n.udhaarSettleBody(NumberFormat('#,##0.##', 'en').format(settlement.amount))),
      actions: [
        CupertinoDialogAction(onPressed: () => Navigator.pop(ctx, false), child: Text(l10n.cancel)),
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
  await dao.addEntry(
    UdhaarEntriesCompanion.insert(
      contactId: contact.id,
      amount: settlement.amount,
      type: settlement.type,
      note: Value(l10n.udhaarSettleNote),
      date: DateFormat('yyyy-MM-dd').format(now),
      createdAt: now.toUtc(),
    ),
  );
}
