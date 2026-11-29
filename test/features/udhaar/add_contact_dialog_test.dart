import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saathi/app/theme.dart';
import 'package:saathi/features/udhaar/data/phone_contacts.dart';
import 'package:saathi/features/udhaar/presentation/widgets/add_contact_dialog.dart';
import 'package:saathi/l10n/app_localizations.dart';

void main() {
  const people = [
    PhoneContact(name: 'Subhan Ali', phone: '03001234567'),
    PhoneContact(name: 'Subhan Bro', phone: '03217654321'),
  ];

  Future<List<PhoneContact>> fakeSearch(String q) async =>
      q.isEmpty ? people : people.where((p) => p.name.toLowerCase().contains(q.toLowerCase())).toList();

  (String, String)? saved;

  Future<void> open(
    WidgetTester tester, {
    ContactsAccess access = ContactsAccess.granted,
    ContactSearch? search,
  }) async {
    saved = null;
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light(),
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () async => saved = await showDialog<(String, String)>(
            context: context,
            builder: (_) => AddContactDialog(search: search ?? fakeSearch, access: () async => access),
          ),
          child: const Text('open'),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  Finder name() => find.byKey(const ValueKey('contact-name'));
  Finder phone() => find.byKey(const ValueKey('contact-phone'));
  String text(WidgetTester t, Finder f) => t.widget<TextField>(f).controller!.text;

  Future<void> type(WidgetTester tester, String value) async {
    await tester.enterText(name(), value);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();
  }

  Future<void> save(WidgetTester tester) async {
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
  }

  testWidgets('typing a name shows phone contacts and picking one fills name and number', (tester) async {
    await open(tester);
    await type(tester, 'sub');
    expect(find.text('Subhan Ali'), findsOneWidget);
    expect(find.text('Subhan Bro'), findsOneWidget);

    await tester.tap(find.text('Subhan Ali'));
    await tester.pump();

    expect(text(tester, name()), 'Subhan Ali');
    expect(text(tester, phone()), '03001234567');
    expect(find.text('Subhan Bro'), findsNothing, reason: 'the list closes after picking');

    await save(tester);
    expect(saved, ('Subhan Ali', '03001234567'));
  });

  testWidgets('changing the name after picking clears the number', (tester) async {
    await open(tester);
    await type(tester, 'sub');
    await tester.tap(find.text('Subhan Ali'));
    await tester.pump();
    expect(text(tester, phone()), '03001234567');

    await tester.enterText(name(), 'Subhan Alii');
    await tester.pump();
    expect(text(tester, phone()), isEmpty);

    await tester.enterText(name(), 'Someone Else');
    await tester.pump(const Duration(milliseconds: 300));
    expect(text(tester, phone()), isEmpty);

    await save(tester);
    expect(saved, ('Someone Else', ''));
  });

  testWidgets('a number typed by hand stays when the name changes', (tester) async {
    await open(tester);
    await type(tester, 'sub');
    await tester.tap(find.text('Subhan Ali'));
    await tester.pump();

    await tester.enterText(phone(), '03111111111');
    await tester.enterText(name(), 'My Friend');
    await tester.pump();
    expect(text(tester, phone()), '03111111111');
  });

  testWidgets('typing name and number by hand works when the person is not in the phone', (tester) async {
    await open(tester);
    await type(tester, 'Zed Nobody');
    expect(find.byType(ListTile), findsNothing);
    await tester.enterText(phone(), '03111111111');
    await save(tester);
    expect(saved, ('Zed Nobody', '03111111111'));
  });

  testWidgets('the same person twice in the phone does not crash', (tester) async {
    await open(tester, search: (_) async => [people.first, people.first, people.first]);
    await type(tester, 'sub');
    expect(tester.takeException(), isNull);
    expect(find.text('Subhan Ali'), findsNWidgets(3));
    await tester.tap(find.text('Subhan Ali').first);
    await tester.pump();
    expect(text(tester, phone()), '03001234567');
  });

  testWidgets('the contacts button shows contacts before typing', (tester) async {
    await open(tester);
    await tester.tap(find.byKey(const ValueKey('contact-browse')));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.text('Subhan Ali'), findsOneWidget);
    expect(find.text('Subhan Bro'), findsOneWidget);
  });

  testWidgets('without permission it explains, never crashes, and typing still works', (tester) async {
    await open(tester, access: ContactsAccess.denied);
    await tester.tap(find.byKey(const ValueKey('contact-browse')));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.textContaining('Contacts are off'), findsOneWidget);
    expect(find.byType(ListTile), findsNothing);

    await type(tester, 'sub');
    await tester.enterText(phone(), '0300');
    await save(tester);
    expect(saved, ('sub', '0300'));
  });

  testWidgets('if reading contacts fails the box keeps working', (tester) async {
    await open(tester, search: (_) async => throw Exception('contacts service down'));
    await type(tester, 'sub');
    await tester.tap(find.byKey(const ValueKey('contact-browse')));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();
    expect(tester.takeException(), isNull);
    await tester.enterText(phone(), '0300');
    await save(tester);
    expect(saved, ('sub', '0300'));
  });

  testWidgets('a short name starts no search, and clearing it removes the list', (tester) async {
    await open(tester);
    await type(tester, 's');
    expect(find.byType(ListTile), findsNothing);
    await type(tester, 'sub');
    expect(find.byType(ListTile), findsWidgets);
    await type(tester, '');
    expect(find.byType(ListTile), findsNothing);
  });

  group('withoutRepeats', () {
    test('keeps one of each name and number, sorted by name', () {
      const rows = [
        PhoneContact(name: 'Zaid', phone: '0301'),
        PhoneContact(name: 'Ali', phone: '0300'),
        PhoneContact(name: 'ali', phone: '0300'),
        PhoneContact(name: 'Ali', phone: '0302'),
      ];
      final out = withoutRepeats(rows);
      expect(out.map((r) => '${r.name}|${r.phone}'), ['Ali|0300', 'Ali|0302', 'Zaid|0301']);
    });

    test('a number saved as the name still works', () {
      const rows = [
        PhoneContact(name: '+92 342 2218860', phone: '03422218860'),
        PhoneContact(name: '+92 342 2218860', phone: '03422218860'),
      ];
      expect(withoutRepeats(rows), hasLength(1));
    });
  });
}
