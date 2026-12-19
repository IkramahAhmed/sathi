import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saathi/core/storage/app_database.dart';
import 'package:saathi/features/udhaar/data/quick_ledger_saver.dart';
import 'package:saathi/features/udhaar/domain/ledger_phrase.dart';
import 'package:saathi/features/udhaar/domain/quick_entry.dart';

UdhaarContact contact(int id, String name) =>
    UdhaarContact(id: id, name: name, phone: '', createdAt: DateTime(2026), source: 'normal');

void main() {
  final contacts = [contact(1, 'Ali'), contact(2, 'Sara'), contact(3, 'Hanzala Bro'), contact(4, 'Hanzala Bro')];

  group('resolveQuickText', () {
    test('a loan sentence with a known person picks that contact', () {
      final r = resolveQuickText('430 lent to Ali', contacts: contacts) as LedgerResolution;
      expect(r.only!.id, 1);
      expect(r.phrase.amount, 430);
      expect(r.phrase.direction, LedgerDirection.gave);
    });
    test('a loan sentence with a new person is still a loan', () {
      final r = resolveQuickText('Zubair ko 300 diye', contacts: contacts) as LedgerResolution;
      expect(r.isNewPerson, isTrue);
      expect(r.phrase.name, 'Zubair');
    });
    test('two contacts with the same name need a choice', () {
      final r = resolveQuickText('hanzala bro ko 300 diye', contacts: contacts) as LedgerResolution;
      expect(r.needsChoice, isTrue);
      expect(r.matches.map((c) => c.id), [3, 4]);
    });
    test('ordinary text stays an expense', () {
      expect(resolveQuickText('250 chai', contacts: contacts), isA<ExpenseResolution>());
      expect(resolveQuickText('+50000 salary', contacts: contacts), isA<ExpenseResolution>());
      expect(resolveQuickText('received 50000 from client', contacts: contacts), isA<ExpenseResolution>());
      expect(resolveQuickText('paid 430 to daraz', contacts: contacts), isA<ExpenseResolution>());
    });
    test('without a loan word, a sentence only counts if the person is a contact', () {
      expect(resolveQuickText('Sara paid 500', contacts: contacts), isA<LedgerResolution>());
      expect(resolveQuickText('Zubair paid 500', contacts: contacts), isA<ExpenseResolution>());
    });
    test('no amount is nothing', () {
      expect(resolveQuickText('lent to Ali', contacts: contacts), isNull);
      expect(resolveQuickText('', contacts: contacts), isNull);
    });
    test('vault contacts are never offered, because they are not passed in', () {
      final r = resolveQuickText('Secret ko 300 diye', contacts: contacts) as LedgerResolution;
      expect(r.isNewPerson, isTrue);
    });
  });

  group('saving and undoing', () {
    late AppDatabase db;
    setUp(() => db = AppDatabase(NativeDatabase.memory()));
    tearDown(() => db.close());

    Future<double> balance(int contactId) async => (await db.udhaarDao.watchBalances().first)[contactId] ?? 0;

    test('adds an entry to an existing contact and changes the balance', () async {
      final id = await db.udhaarDao.addContact(UdhaarContactsCompanion.insert(name: 'Ali', createdAt: DateTime.now()));
      final c = (await db.udhaarDao.getAllContacts()).single;
      final phrase = parseLedgerPhrase('430 lent to Ali for biryani')!;
      final saved = await saveLedgerPhrase(db, phrase, contact: c, now: DateTime(2026, 12, 16, 10));
      expect(saved.createdContact, isFalse);
      expect(await balance(id), 430);
      final e = (await db.udhaarDao.getAllEntries()).single;
      expect(e.type, 'gave');
      expect(e.note, 'Biryani');
      expect(e.date, '2026-12-16');
      expect(e.dueDate, isNull);
    });

    test('"received" lowers what they owe', () async {
      final id = await db.udhaarDao.addContact(UdhaarContactsCompanion.insert(name: 'Ali', createdAt: DateTime.now()));
      final c = (await db.udhaarDao.getAllContacts()).single;
      await saveLedgerPhrase(db, parseLedgerPhrase('lent 1000 to ali')!, contact: c);
      await saveLedgerPhrase(db, parseLedgerPhrase('Ali ne 400 wapas kiye')!, contact: c);
      expect(await balance(id), 600);
    });

    test('a new person is created, and undo removes the entry and the person', () async {
      final saved = await saveLedgerPhrase(db, parseLedgerPhrase('Zubair ko 300 diye')!);
      expect(saved.createdContact, isTrue);
      expect((await db.udhaarDao.getAllContacts()).single.name, 'Zubair');
      await undoLedgerSave(db, saved);
      expect(await db.udhaarDao.getAllContacts(), isEmpty);
      expect(await db.udhaarDao.getAllEntries(), isEmpty);
    });

    test('undo keeps a new person who has other entries by now', () async {
      final saved = await saveLedgerPhrase(db, parseLedgerPhrase('Zubair ko 300 diye')!);
      final c = (await db.udhaarDao.getAllContacts()).single;
      await saveLedgerPhrase(db, parseLedgerPhrase('Zubair ko 100 diye')!, contact: c);
      await undoLedgerSave(db, saved);
      expect(await db.udhaarDao.getAllContacts(), hasLength(1));
      expect(await db.udhaarDao.getAllEntries(), hasLength(1));
    });

    test('undo of an entry for an existing contact never deletes the contact', () async {
      await db.udhaarDao.addContact(UdhaarContactsCompanion.insert(name: 'Ali', createdAt: DateTime.now()));
      final c = (await db.udhaarDao.getAllContacts()).single;
      final saved = await saveLedgerPhrase(db, parseLedgerPhrase('lent 50 to ali')!, contact: c);
      await undoLedgerSave(db, saved);
      expect(await db.udhaarDao.getAllContacts(), hasLength(1));
      expect(await db.udhaarDao.getAllEntries(), isEmpty);
    });
  });
}
