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
      people.where((p) => p.name.toLowerCase().contains(q.toLowerCase())).toList();

  Future<(String, String)?> open(
    WidgetTester tester, {
    ContactsAccess access = ContactsAccess.granted,
  }) async {
    (String, String)? result;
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
          onPressed: () async => result = await showDialog<(String, String)>(
            context: context,
            builder: (_) => AddContactDialog(search: fakeSearch, access: () async => access),
          ),
          child: const Text('open'),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    return result;
  }

  testWidgets('typing a name shows phone contacts and picking one fills name and number', (tester) async {
    await open(tester);
    await tester.enterText(find.byKey(const ValueKey('contact-name')), 'sub');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();

    expect(find.text('Subhan Ali'), findsOneWidget);
    expect(find.text('Subhan Bro'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('suggest-Subhan Ali-03001234567')));
    await tester.pump();

    final name = tester.widget<TextField>(find.byKey(const ValueKey('contact-name'))).controller!.text;
    final phone = tester.widget<TextField>(find.byKey(const ValueKey('contact-phone'))).controller!.text;
    expect(name, 'Subhan Ali');
    expect(phone, '03001234567');
    expect(find.text('Subhan Bro'), findsNothing, reason: 'the list closes after picking');
  });

  testWidgets('a name that is not in the phone can still be typed by hand', (tester) async {
    await open(tester);
    await tester.enterText(find.byKey(const ValueKey('contact-name')), 'Zed Nobody');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();
    expect(find.byType(ListTile), findsNothing);

    await tester.enterText(find.byKey(const ValueKey('contact-phone')), '03111111111');
    final name = tester.widget<TextField>(find.byKey(const ValueKey('contact-name'))).controller!.text;
    expect(name, 'Zed Nobody');
  });

  testWidgets('without contacts permission it explains and still lets you type', (tester) async {
    await open(tester, access: ContactsAccess.denied);
    await tester.enterText(find.byKey(const ValueKey('contact-name')), 'sub');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();

    expect(find.textContaining('Contacts are off'), findsOneWidget);
    expect(find.byType(ListTile), findsNothing);
    await tester.enterText(find.byKey(const ValueKey('contact-phone')), '0300');
    expect(find.byKey(const ValueKey('contact-phone')), findsOneWidget);
  });
}
