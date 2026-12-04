import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:saathi/core/utils/text_format.dart';

void main() {
  group('formatTime12', () {
    test('morning', () => expect(formatTime12(DateTime(2026, 12, 4, 5, 41)), '5:41 AM'));
    test('afternoon', () => expect(formatTime12(DateTime(2026, 12, 4, 17, 42)), '5:42 PM'));
    test('midnight is 12 AM', () => expect(formatTime12(DateTime(2026, 12, 4, 0, 5)), '12:05 AM'));
    test('noon is 12 PM', () => expect(formatTime12(DateTime(2026, 12, 4, 12, 0)), '12:00 PM'));
    test('minutes are padded', () => expect(formatTime12(DateTime(2026, 12, 4, 9, 3)), '9:03 AM'));
  });

  group('keepLtr', () {
    test('wraps the text in left-to-right isolate marks and keeps the text', () {
      final out = keepLtr('+ Rs 1,500');
      expect(out.codeUnits.first, 0x2066);
      expect(out.codeUnits.last, 0x2069);
      expect(out.substring(1, out.length - 1), '+ Rs 1,500');
    });
  });

  group('dateLocaleOf', () {
    Future<String> localeFor(WidgetTester tester, Locale locale) async {
      late String result;
      await tester.pumpWidget(
        Localizations(
          locale: locale,
          delegates: const [DefaultWidgetsLocalizations.delegate],
          child: Builder(
            builder: (context) {
              result = dateLocaleOf(context);
              return const SizedBox();
            },
          ),
        ),
      );
      return result;
    }

    testWidgets('Urdu follows Urdu', (tester) async => expect(await localeFor(tester, const Locale('ur')), 'ur'));
    testWidgets('English stays English', (tester) async => expect(await localeFor(tester, const Locale('en')), 'en'));
    testWidgets('Roman Urdu uses English dates', (tester) async {
      expect(await localeFor(tester, const Locale('en', 'PK')), 'en');
    });
  });

  test('Urdu month names come out in Urdu when the locale is passed', () async {
    await initializeDateFormatting();
    expect(DateFormat.yMMMM('ur').format(DateTime(2026, 12, 4)), contains('دسمبر'));
  });
}
