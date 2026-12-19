import 'package:flutter_test/flutter_test.dart';
import 'package:saathi/core/storage/app_database.dart';
import 'package:saathi/features/udhaar/data/pay_info.dart';
import 'package:saathi/features/udhaar/domain/reminder_message.dart';
import 'package:shared_preferences/shared_preferences.dart';

UdhaarEntry entry(int id, String type, double amount, String date, {String note = ''}) => UdhaarEntry(
  id: id,
  contactId: 1,
  amount: amount,
  type: type,
  note: note,
  date: date,
  dueDate: null,
  createdAt: DateTime.parse('${date}T10:00:00').add(Duration(minutes: id)),
);

String gave(String d, String a) => '$d: Rs. $a diye';
String received(String d, String a) => '$d: Rs. $a wapas mile';

void main() {
  group('reminderEntryLines', () {
    test('lists entries oldest first with date, amount and wording', () {
      final lines = reminderEntryLines(
        [entry(2, 'received', 200, '2026-12-08'), entry(1, 'gave', 1500, '2026-12-05')],
        gave: gave,
        received: received,
      );
      expect(lines, ['• 5 Dec: Rs. 1,500 diye', '• 8 Dec: Rs. 200 wapas mile']);
    });

    test('keeps only the latest five', () {
      final entries = [for (var i = 1; i <= 8; i++) entry(i, 'gave', i * 100.0, '2026-12-0$i')];
      final lines = reminderEntryLines(entries, gave: gave, received: received);
      expect(lines, hasLength(5));
      expect(lines.first, '• 4 Dec: Rs. 400 diye');
      expect(lines.last, '• 8 Dec: Rs. 800 diye');
    });

    test('shows a short note in brackets and cuts a long one', () {
      final lines = reminderEntryLines(
        [
          entry(1, 'gave', 500, '2026-12-05', note: 'Bike repair'),
          entry(2, 'gave', 600, '2026-12-06', note: 'x' * 80),
        ],
        gave: gave,
        received: received,
      );
      expect(lines[0], '• 5 Dec: Rs. 500 diye (Bike repair)');
      expect(lines[1], '• 6 Dec: Rs. 600 diye (${'x' * 40}…)');
    });

    test('no entries gives no lines', () {
      expect(reminderEntryLines([], gave: gave, received: received), isEmpty);
    });
  });

  group('buildReminderMessage', () {
    test('only the intro when nothing else is given', () {
      expect(buildReminderMessage(intro: 'Hello'), 'Hello');
    });

    test('adds recent entries and payment details as separate blocks', () {
      final m = buildReminderMessage(
        intro: 'Hello',
        entryLines: ['• 5 Dec: Rs. 1,500 diye'],
        recentHeader: 'Recent:',
        payInfo: 'Raast: 0300 1234567',
        payHeader: 'Pay to:',
      );
      expect(m, 'Hello\n\nRecent:\n• 5 Dec: Rs. 1,500 diye\n\nPay to:\nRaast: 0300 1234567');
    });

    test('blank payment details are left out', () {
      expect(buildReminderMessage(intro: 'Hello', payInfo: '  \n ', payHeader: 'Pay to:'), 'Hello');
    });
  });

  group('PayInfo', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    test('saves, trims and loads', () async {
      await PayInfo.save('  JazzCash 0300 1234567  \n\n  IBAN PK00ABCD  ');
      expect(await PayInfo.load(), 'JazzCash 0300 1234567\nIBAN PK00ABCD');
    });

    test('saving nothing clears it', () async {
      await PayInfo.save('Raast 03001234567');
      await PayInfo.save('   ');
      expect(await PayInfo.load(), '');
    });

    test('a very long text is cut to the limit', () async {
      await PayInfo.save('a' * 500);
      expect((await PayInfo.load()).length, PayInfo.maxLength);
    });
  });
}
