import 'package:flutter_test/flutter_test.dart';
import 'package:saathi/core/storage/app_database.dart';
import 'package:saathi/features/udhaar/domain/ledger_phrase.dart';

UdhaarContact contact(int id, String name) =>
    UdhaarContact(id: id, name: name, phone: '', createdAt: DateTime(2026), source: 'normal');

void main() {
  directionAndNoiseTests();
  group('lending and borrowing sentences', () {
    void expectPhrase(String text, double amount, LedgerDirection dir, String name, {String note = '', bool? strong}) {
      final p = parseLedgerPhrase(text);
      expect(p, isNotNull, reason: text);
      expect(p!.amount, amount, reason: text);
      expect(p.direction, dir, reason: text);
      expect(p.name, name, reason: text);
      expect(p.note, note, reason: text);
      if (strong != null) expect(p.strong, strong, reason: text);
    }

    test('English: lent / gave to someone', () {
      expectPhrase('430 lent to Ali', 430, LedgerDirection.gave, 'Ali', strong: true);
      expectPhrase('lent 430 to ali', 430, LedgerDirection.gave, 'Ali');
      expectPhrase('lent ali 430', 430, LedgerDirection.gave, 'Ali');
      expectPhrase('gave Ali Rs 1,500', 1500, LedgerDirection.gave, 'Ali');
      expectPhrase('I gave 430 to Ali', 430, LedgerDirection.gave, 'Ali');
      expectPhrase('lent 2k to Hanzala Bro for biryani', 2000, LedgerDirection.gave, 'Hanzala Bro', note: 'Biryani');
    });

    test('English: borrowed / received from someone', () {
      expectPhrase('borrowed 500 from Sara', 500, LedgerDirection.received, 'Sara', strong: true);
      expectPhrase('Ali paid me 300', 300, LedgerDirection.received, 'Ali');
      expectPhrase('Ali returned 300', 300, LedgerDirection.received, 'Ali');
      expectPhrase('Ali gave me Rs 700', 700, LedgerDirection.received, 'Ali');
      expectPhrase('received 500 from ali', 500, LedgerDirection.received, 'Ali');
    });

    test('Roman Urdu', () {
      expectPhrase('Ali ko 430 diye', 430, LedgerDirection.gave, 'Ali', strong: true);
      expectPhrase('430 Ali ko diye', 430, LedgerDirection.gave, 'Ali');
      expectPhrase('ali ko diye 430', 430, LedgerDirection.gave, 'Ali');
      expectPhrase('Hanzala Bro ko 300 udhaar', 300, LedgerDirection.gave, 'Hanzala Bro');
      expectPhrase('maine ali ko 430 diye', 430, LedgerDirection.gave, 'Ali');
      expectPhrase('Ali ne 500 diye', 500, LedgerDirection.received, 'Ali', strong: true);
      expectPhrase('Ali ne 500 wapas kiye', 500, LedgerDirection.received, 'Ali');
      expectPhrase('ali se 500 udhaar liye', 500, LedgerDirection.received, 'Ali');
      expectPhrase('Ali ko 500 wapas kiye', 500, LedgerDirection.gave, 'Ali');
      expectPhrase('ali ko 430 diye biryani ke', 430, LedgerDirection.gave, 'Ali', note: 'Biryani');
    });

    test('amount words: k, lac', () {
      expectPhrase('ali ko 5k diye', 5000, LedgerDirection.gave, 'Ali');
      expectPhrase('lent 1.5 lakh to sara', 150000, LedgerDirection.gave, 'Sara');
    });

    test('ordinary expenses and income are not ledger sentences', () {
      for (final t in ['250 chai', 'petrol 1500', '+50000 salary', 'rs 1,500 grocery', 'bonus mila 5000', '430']) {
        expect(parseLedgerPhrase(t), isNull, reason: t);
      }
    });

    test('a sentence with no person or no direction is not a ledger sentence', () {
      expect(parseLedgerPhrase('lent 430'), isNull);
      expect(parseLedgerPhrase('Ali 430'), isNull);
      expect(parseLedgerPhrase('ko 430 diye'), isNull);
      expect(parseLedgerPhrase(''), isNull);
    });

    test('purchases that look like a loan are not strong, so they need a known contact', () {
      expect(parseLedgerPhrase('paid 430 to daraz')!.strong, isFalse);
      expect(parseLedgerPhrase('received 50000 from client')!.strong, isFalse);
      expect(parseLedgerPhrase('daraz se 2000 ka kapra')!.strong, isFalse);
    });
  });

  group('finding the contact', () {
    final contacts = [
      contact(1, 'Ali'),
      contact(2, 'Ali Raza'),
      contact(3, 'Hanzala Bro'),
      contact(4, 'Hanzala Bro'),
      contact(5, 'Sara Khan'),
    ];
    List<int> ids(String q) => [for (final c in matchContacts(q, contacts)) c.id];

    test('the exact name wins over longer names that contain it', () {
      expect(ids('ali'), [1]);
      expect(ids('Ali Raza'), [2]);
    });
    test('two contacts with the same name are both returned', () {
      expect(ids('hanzala bro'), [3, 4]);
    });
    test('first name, prefix and one-letter typo', () {
      expect(ids('sara'), [5]);
      expect(ids('khan'), [5]);
      expect(ids('hanz'), [3, 4]);
      expect(ids('alii'), [1, 2]);
    });
    test('nobody fits', () {
      expect(ids('zubair'), isEmpty);
      expect(ids(''), isEmpty);
    });
  });
}

void directionAndNoiseTests() {
  group('direction and pasted noise', () {
    test('"ne ... liye" means they took money', () {
      expect(parseLedgerPhrase('Ali ne 500 liye')!.direction, LedgerDirection.gave);
      expect(parseLedgerPhrase('Ali ne 500 udhaar liye')!.direction, LedgerDirection.gave);
      expect(parseLedgerPhrase('ali se 500 udhaar liye')!.direction, LedgerDirection.received);
      expect(parseLedgerPhrase('Ali ne 500 diye')!.direction, LedgerDirection.received);
    });
    test('dates, times and phone numbers are not amounts', () {
      expect(parseLedgerPhrase('[16/12/2026, 10:15 am] Me: 430 lent to Ali')!.amount, 430);
      expect(parseLedgerPhrase('430 lent to Ali 03323335070')!.amount, 430);
      expect(parseLedgerPhrase('Ali ko 1,500 diye on 16-12-2026')!.amount, 1500);
    });
  });
}
