import 'package:drift/drift.dart' show Value;
import 'package:intl/intl.dart';

import '../../../core/storage/app_database.dart';
import '../domain/ledger_phrase.dart';

/// What a quick ledger entry created, so it can be taken back.
class SavedLedger {
  const SavedLedger({required this.entryId, required this.contactId, required this.createdContact});
  final int entryId;
  final int contactId;
  final bool createdContact;
}

/// Saves [phrase] as an Udhaar entry for [contact], or for a new contact named after the
/// phrase when [contact] is null. Dated today, no due date.
Future<SavedLedger> saveLedgerPhrase(
  AppDatabase db,
  LedgerPhrase phrase, {
  UdhaarContact? contact,
  DateTime? now,
}) async {
  final at = now ?? DateTime.now();
  return db.transaction(() async {
    final contactId = contact?.id ??
        await db.udhaarDao.addContact(
          UdhaarContactsCompanion.insert(name: phrase.name, createdAt: at.toUtc()),
        );
    final entryId = await db.udhaarDao.addEntry(
      UdhaarEntriesCompanion.insert(
        contactId: contactId,
        amount: phrase.amount,
        type: phrase.direction == LedgerDirection.gave ? 'gave' : 'received',
        note: Value(phrase.note),
        date: DateFormat('yyyy-MM-dd').format(at),
        createdAt: at.toUtc(),
      ),
    );
    return SavedLedger(entryId: entryId, contactId: contactId, createdContact: contact == null);
  });
}

/// Takes back a quick ledger entry. A contact the quick add created is removed too, but only
/// if nothing else was added to it since.
Future<void> undoLedgerSave(AppDatabase db, SavedLedger saved) async {
  await db.transaction(() async {
    await db.udhaarDao.deleteEntry(saved.entryId);
    if (!saved.createdContact) return;
    final left = await (db.select(db.udhaarEntries)..where((t) => t.contactId.equals(saved.contactId))).get();
    if (left.isEmpty) await db.udhaarDao.deleteContact(saved.contactId);
  });
}
