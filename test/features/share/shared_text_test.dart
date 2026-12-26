import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saathi/core/storage/app_database.dart';
import 'package:saathi/features/share/domain/shared_text.dart';
import 'package:saathi/features/share/presentation/share_screen.dart';
import 'package:saathi/features/udhaar/domain/quick_entry.dart';
import 'package:drift/drift.dart' show Value;

import '../../support/harness.dart';

void main() {
  setUpAll(Harness.setUpAll);

  group('resolveSharedText', () {
    final at = DateTime(2026, 12, 16, 10);

    test('a bank debit alert is read as a spend', () {
      final r = resolveSharedText('Meezan: Rs 1,500.00 has been debited from your A/C ending 1234 via Raast', now: at);
      expect(r, isA<BankAlertResolution>());
      final tx = (r as BankAlertResolution).tx;
      expect(tx.amount, 1500);
      expect(tx.isCredit, isFalse);
      expect(tx.bankName, startsWith('Meezan'));
    });

    test('a wallet alert (MyPay) naming a receipt is read as income', () {
      final r = resolveSharedText('You have received Rs. 2,000 from ALI RAZA in your MyPay wallet', now: at);
      expect(r, isA<BankAlertResolution>());
      final tx = (r as BankAlertResolution).tx;
      expect(tx.amount, 2000);
      expect(tx.isCredit, isTrue);
      expect(tx.bankName, startsWith('MyPay'));
    });

    test('a WhatsApp ledger message is a loan, not a bank alert', () {
      final r = resolveSharedText('430 lent to Ali', now: at);
      expect(r, isA<LedgerResolution>());
    });

    test('a person\'s loan message is not taken for a bank alert', () {
      final ali = UdhaarContact(id: 1, name: 'Ali', phone: '', createdAt: DateTime(2026), source: 'normal');
      expect(resolveSharedText('Rs 500 sent to Ali', contacts: [ali], now: at), isA<LedgerResolution>());
      expect(resolveSharedText('Ali ne 500 udhaar liye', now: at), isA<LedgerResolution>());
      // A real alert that names a contact stays a bank alert.
      expect(
        resolveSharedText('Rs 500 debited from your A/C ending 1234, sent to Ali', contacts: [ali], now: at),
        isA<BankAlertResolution>(),
      );
    });

    test('plain "250 chai" is an expense', () {
      expect(resolveSharedText('250 chai', now: at), isA<ExpenseResolution>());
    });

    test('a failed payment or promo is not saved as a bank alert', () {
      expect(resolveSharedText('Your Netflix payment of Rs 1,200 failed due to insufficient funds', now: at), isNot(isA<BankAlertResolution>()));
      expect(resolveSharedText('Win up to Rs 5000 cashback! Use code SAVE', now: at), isNot(isA<BankAlertResolution>()));
    });

    test('a failed payment message offers nothing to save', () {
      expect(
        resolveSharedText("SadaPay: A payment to SFPY*Netflix Pakistan Karachi PAK of PKR1100.00 didn't go through due to low balance. Multiple declines may lead to card suspension!", now: at),
        isNull,
      );
      expect(resolveSharedText('Win up to Rs 5000 cashback! Use code SAVE', now: at), isNull);
    });

    test('text with no amount resolves to nothing', () {
      expect(resolveSharedText('hello how are you', now: at), isNull);
    });
  });

  group('ShareScreen', () {
    Future<Harness> open(WidgetTester tester, String text, {List<String> contacts = const []}) async {
      final h = await Harness.pump(tester, home: ShareScreen(text: text), now: DateTime(2026, 12, 16, 10));
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(milliseconds: 100));
      });
      for (final n in contacts) {
        await h.db.udhaarDao.addContact(UdhaarContactsCompanion.insert(name: n, createdAt: DateTime.now()));
      }
      await Harness.settle(tester);
      return h;
    }

    testWidgets('a shared ledger message is saved to Udhaar only after Save', (tester) async {
      final h = await open(tester, 'Ali ko 430 diye', contacts: ['Ali']);
      expect(find.byKey(const Key('share-line')), findsOneWidget);
      expect(await h.db.udhaarDao.getAllEntries(), isEmpty);
      await tester.tap(find.byKey(const Key('share-save')));
      await Harness.settle(tester);
      final e = (await h.db.udhaarDao.getAllEntries()).single;
      expect(e.amount, 430);
      expect(e.type, 'gave');
    });

    testWidgets('a shared bank alert is saved as a bank entry', (tester) async {
      final h = await open(tester, 'Meezan: Rs 1,500.00 has been debited from your A/C ending 1234 via Raast');
      await tester.tap(find.byKey(const Key('share-save')));
      await Harness.settle(tester);
      final rows = await h.db.select(h.db.expenses).get();
      expect(rows, hasLength(1));
      expect(rows.single.source, 'bank');
      expect(rows.single.type, 'expense');
      expect(rows.single.amount, 1500);
    });

    testWidgets('text with no amount shows a hint and Save is disabled', (tester) async {
      final h = await open(tester, 'hello there');
      expect(find.byKey(const Key('share-no-amount')), findsOneWidget);
      expect(tester.widget<FilledButton>(find.byKey(const Key('share-save'))).onPressed, isNull);
      expect(await h.db.select(h.db.expenses).get(), isEmpty);
    });

    testWidgets('editing the text updates what will be saved', (tester) async {
      await open(tester, 'hello there');
      await tester.enterText(find.byKey(const Key('share-text')), '250 chai');
      await Harness.settle(tester);
      expect(find.byKey(const Key('share-line')), findsOneWidget);
      expect(tester.widget<FilledButton>(find.byKey(const Key('share-save'))).onPressed, isNotNull);
    });

    testWidgets('a same-named pair needs a pick before saving', (tester) async {
      final h = await open(tester, 'Hanzala Bro ko 300 diye', contacts: ['Hanzala Bro', 'Hanzala Bro']);
      await tester.tap(find.byKey(const Key('share-save')));
      await Harness.settle(tester);
      expect(await h.db.udhaarDao.getAllEntries(), isEmpty);
      final first = (await h.db.udhaarDao.getAllContacts()).first;
      await tester.tap(find.byKey(Key('share-pick-${first.id}')));
      await Harness.settle(tester);
      await tester.tap(find.byKey(const Key('share-save')));
      await Harness.settle(tester);
      expect((await h.db.udhaarDao.getAllEntries()).single.contactId, first.id);
    });

    testWidgets('a vault contact is not matched', (tester) async {
      final h = await open(tester, 'Secret ko 300 diye');
      await h.db.udhaarDao.addContact(UdhaarContactsCompanion.insert(
          name: 'Secret', createdAt: DateTime.now(), source: const Value('vault')));
      await Harness.settle(tester);
      expect(find.text('New person — will be added to Udhaar'), findsOneWidget);
    });
  });
}
