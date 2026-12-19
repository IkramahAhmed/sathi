import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saathi/core/storage/app_database.dart';
import 'package:saathi/features/dashboard/presentation/screens/dashboard_screen.dart';

import '../../support/harness.dart';

void main() {
  setUpAll(Harness.setUpAll);

  Future<Harness> open(WidgetTester tester, {List<String> contacts = const []}) async {
    final h = await Harness.pump(
      tester,
      home: const Scaffold(body: SingleChildScrollView(child: QuickAddCard())),
      now: DateTime(2026, 12, 16, 10),
    );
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

  Future<void> type(WidgetTester tester, String text) async {
    await tester.enterText(find.byType(TextField), text);
    await Harness.settle(tester);
  }

  Future<List<Expense>> expenses(Harness h) => h.db.select(h.db.expenses).get();

  testWidgets('a loan sentence for a known contact shows a chip; one tap saves an Udhaar entry', (tester) async {
    final h = await open(tester, contacts: ['Ali']);
    await type(tester, '430 lent to Ali');
    expect(find.byKey(const Key('quick-ledger-chip')), findsOneWidget);
    expect(find.textContaining('Gave Rs 430 to Ali'), findsOneWidget);

    await tester.tap(find.byKey(const Key('quick-ledger-chip')));
    await Harness.settle(tester);

    final entries = await h.db.udhaarDao.getAllEntries();
    expect(entries, hasLength(1));
    expect(entries.single.amount, 430);
    expect(entries.single.type, 'gave');
    expect(await expenses(h), isEmpty, reason: 'a loan is not an expense');
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, isEmpty);
    expect(find.text('Undo'), findsOneWidget);
  });

  testWidgets('Undo takes the entry back', (tester) async {
    final h = await open(tester, contacts: ['Ali']);
    await type(tester, 'Ali ne 500 diye');
    await tester.tap(find.byKey(const Key('quick-ledger-chip')));
    await Harness.settle(tester);
    expect((await h.db.udhaarDao.getAllEntries()).single.type, 'received');
    await tester.tap(find.text('Undo'));
    await Harness.settle(tester);
    expect(await h.db.udhaarDao.getAllEntries(), isEmpty);
    expect(await h.db.udhaarDao.getAllContacts(), hasLength(1));
  });

  testWidgets('a new person is created, and Undo removes them again', (tester) async {
    final h = await open(tester);
    await type(tester, 'Zubair ko 300 diye');
    expect(find.text('New person — will be added to Udhaar'), findsOneWidget);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await Harness.settle(tester);
    expect((await h.db.udhaarDao.getAllContacts()).single.name, 'Zubair');
    await tester.tap(find.text('Undo'));
    await Harness.settle(tester);
    expect(await h.db.udhaarDao.getAllContacts(), isEmpty);
  });

  testWidgets('two people with the same name: nothing is saved until one is picked', (tester) async {
    final h = await open(tester, contacts: ['Hanzala Bro', 'Hanzala Bro']);
    await type(tester, 'hanzala bro ko 300 diye');
    expect(find.textContaining('Which Hanzala Bro?'), findsOneWidget);

    await tester.tap(find.byKey(const Key('quick-ledger-chip')));
    await Harness.settle(tester);
    expect(await h.db.udhaarDao.getAllEntries(), isEmpty);
    expect(find.textContaining('Pick which Hanzala Bro first'), findsOneWidget);

    final second = (await h.db.udhaarDao.getAllContacts()).last;
    await tester.tap(find.byKey(Key('quick-ledger-pick-${second.id}')));
    await Harness.settle(tester);
    await tester.tap(find.byKey(const Key('quick-ledger-chip')));
    await Harness.settle(tester);
    expect((await h.db.udhaarDao.getAllEntries()).single.contactId, second.id);
  });

  testWidgets('ordinary text still adds a normal expense', (tester) async {
    final h = await open(tester, contacts: ['Ali']);
    await type(tester, '250 chai');
    expect(find.byKey(const Key('quick-ledger-chip')), findsNothing);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await Harness.settle(tester);
    expect(await expenses(h), hasLength(1));
    expect(await h.db.udhaarDao.getAllEntries(), isEmpty);
  });

  testWidgets('a vault contact is never matched or shown', (tester) async {
    final h = await open(tester);
    await h.db.udhaarDao.addContact(UdhaarContactsCompanion.insert(
        name: 'Secret', createdAt: DateTime.now(), source: const Value('vault')));
    await Harness.settle(tester);
    await type(tester, 'Secret ko 300 diye');
    expect(find.text('New person — will be added to Udhaar'), findsOneWidget);
  });
}
