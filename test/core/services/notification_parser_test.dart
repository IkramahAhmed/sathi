import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saathi/core/services/capture_memory.dart';
import 'package:saathi/core/services/notification_capture_service.dart';
import 'package:saathi/core/services/skipped_alerts.dart';
import 'package:saathi/core/storage/app_database.dart';
import 'package:saathi/core/storage/daos.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FailingDao extends ExpensesDao {
  _FailingDao(super.db);

  @override
  Future<bool> addIfNew(ExpensesCompanion entry) => throw StateError('disk full');
}

NotificationTransaction? parse(String body, {String pkg = 'invo8.meezan.mb', String title = 'Meezan Bank'}) =>
    parseNotification(packageName: pkg, title: title, body: body, timeMs: 1763900000000);

void main() {
  group('ignores things that are not transactions', () {
    test("Saathi's own confirmation notification", () {
      expect(
        parseNotification(
          packageName: 'com.ikramah.saathi',
          title: 'Meezan transaction saved',
          body: '-Rs 500 added to your Bank tab',
          timeMs: 0,
        ),
        isNull,
      );
    });

    test('OTP', () => expect(parse('Your OTP for transaction of Rs 5,000 is 482913'), isNull));
    test('failed transaction', () => expect(parse('Your transaction of PKR 500 was unsuccessful'), isNull));
    test('declined card', () => expect(parse('Card purchase of Rs 1,200 declined. Insufficient funds'), isNull));
    test('future debit', () => expect(parse('Rs 5,000 will be debited tomorrow for your installment'), isNull));
    test('bill due reminder', () => expect(parse('Your K-Electric bill of Rs 3,400 is due on 25 Nov'), isNull));
    test('balance only', () => expect(parse('Your available balance is PKR 45,000.00'), isNull));
    test('"Rs" inside a word', () => expect(parse('Office hours 9 to 5. Offers 50% off'), isNull));
  });

  group('amount', () {
    test('ignores the balance that follows', () {
      expect(parse('PKR 500 debited from A/C **4521. Avl Bal PKR 45,000.00')!.amount, 500);
    });
    test('ignores the balance that comes first', () {
      expect(parse('Avl Bal PKR 45,000 after debit of PKR 500')!.amount, 500);
    });
    test('ignores the fee', () {
      expect(parse('Fee Rs 15 charged. Rs 5,000 transferred from your A/C to Ali')!.amount, 5000);
    });
    test('decimals and commas', () => expect(parse('Rs.1,500.50 debited')!.amount, 1500.5));
    test('no space after PKR', () => expect(parse('PKR5000 credited to your account')!.amount, 5000));
    test('amount before currency', () => expect(parse('5,000 PKR received from Ali')!.amount, 5000));
    test('slash-dash format', () => expect(parse('Aap ke account mein 2500/- jama ho gaye')!.amount, 2500));
  });

  group('direction', () {
    test('outgoing transfer that mentions "credited to" the receiver is a debit', () {
      expect(parse('PKR 500 debited from your A/C **4521 and credited to ALI KHAN')!.isCredit, isFalse);
    });
    test('incoming IBFT is a credit', () {
      expect(parse('PKR 5,000 credited to your A/C **4521 from ALI KHAN via IBFT')!.isCredit, isTrue);
    });
    test('"sent you" is a credit', () {
      expect(parse('Ali sent you Rs 500', pkg: 'com.jazzcash.android', title: 'JazzCash')!.isCredit, isTrue);
    });
    test('"you have sent" is a debit', () {
      expect(parse('You have sent Rs 500 to Ali', pkg: 'com.jazzcash.android', title: 'JazzCash')!.isCredit, isFalse);
    });
    test('card spend is a debit', () => expect(parse('Rs 1,200 spent at KFC using debit card')!.isCredit, isFalse));
    test('bill payment received by biller is a debit', () {
      expect(parse('Your payment of Rs 3,400 has been received by K-Electric')!.isCredit, isFalse);
    });
    test('refund is a credit even with "purchase" in it', () {
      expect(parse('Refund of Rs 800 for your purchase at Daraz')!.isCredit, isTrue);
    });
    test('reversal of a failed transaction is kept as a credit', () {
      final tx = parse('Your failed transaction of Rs 500 has been reversed');
      expect(tx, isNotNull);
      expect(tx!.isCredit, isTrue);
    });
    test('Roman Urdu "jama" is a credit', () => expect(parse('Rs 2000 aap ke account mein jama')!.isCredit, isTrue));
  });

  group('bank name', () {
    test('known package', () => expect(parse('Rs 500 debited')!.bankName, 'Meezan'));
    test('SMS sender title', () {
      expect(parse('Rs 500 debited', pkg: 'com.google.android.apps.messaging', title: 'MEEZAN')!.bankName, 'MEEZAN');
    });
    test('long title falls back to package', () {
      expect(
        parse('Rs 500 debited', pkg: 'com.example.wallet', title: 'Dear customer your transaction alert')!.bankName,
        'wallet',
      );
    });
  });

  group('account suffix', () {
    test('masked suffix — A/C **4521', () {
      expect(parse('PKR 500 debited from A/C **4521. Avl Bal PKR 45,000')!.bankName, 'Meezan **4521');
    });

    test('prefers "your A/C" over sender A/C in IBFT alert', () {
      // Real Meezan RAAST: sender AC# first, then "your AC# 0106338406"
      // Last 4 of 0106338406 = 8406
      expect(
        parse(
          'PKR 1.00 received from ALI AC# xxxPYMT PK55NAYA12345 as RAAST payment '
          'to your AC# 0106338406 of UP MORH BR KHI',
        )!.bankName,
        'Meezan **8406',
      );
    });

    test('no account number — no suffix', () {
      expect(
        parse(
          'PKR 500.00 has been debited at 01:51 on 23-Nov-2026 TID:014120, '
          'If you have not done this transaction, please inform us at 021111331331',
        )!.bankName,
        'Meezan',
      );
    });

    test('helpline phone number after "at" is not mistaken for an account', () {
      // "at 021111331331" must NOT produce a suffix
      final tx = parse('PKR 1,000.00 debited. If not done by you call us at 021111331331')!;
      expect(tx.bankName, 'Meezan');
    });

    test('8+ digit full account number', () {
      expect(parse('PKR 2,000 credited to your A/C 0106338406')!.bankName, 'Meezan **8406');
    });
  });

  // Real notifications captured on a device (names and account numbers changed).
  group('real-world notifications', () {
    const sms = 'com.google.android.apps.messaging';

    test('NayaPay outgoing', () {
      final tx = parse(
        "Rs. 1 sent to ALI KHAN. Your wallet's seen better days.",
        pkg: 'com.nayapay.app',
        title: 'Off it goes',
      )!;
      expect((tx.bankName, tx.amount, tx.isCredit), ('NayaPay', 1.0, false));
    });

    test('Meezan Raast incoming', () {
      final tx = parse(
        'PKR 1.00 received from ALI KHAN AC# xxxPYMT PK00NAYA00000000 as RAAST payment to your '
        'AC# 0100005678 of UP MORH BR KHI on 21-Nov-2026 at 20:56',
      )!;
      expect((tx.bankName, tx.amount, tx.isCredit), ('Meezan **5678', 1.0, true));
    });

    test('Meezan app debit with helpline number', () {
      final tx = parse(
        'PKR 500.00 has been debited at 01:51 on 23-Nov-2026 TID:014120, '
        'If you have not done this transaction, please inform us at 021111331331',
      )!;
      expect((tx.amount, tx.isCredit), (500.0, false));
    });

    test('Meezan SMS from 8079 is labelled Meezan', () {
      final tx = parse(
        'PKR 1,000.00 has been debited at 01:46 on 23-Nov-2026, '
        'If you have not done this transaction, please inform us at 021111331331',
        pkg: sms,
        title: '8079',
      )!;
      expect((tx.bankName, tx.amount, tx.isCredit), ('Meezan', 1000.0, false));
    });

    test('Splitwise debt summary is ignored', () {
      expect(
        parse('You owe PKR350.00. See your total balance →', pkg: 'com.Splitwise.SplitwiseMobile', title: 'Gs'),
        isNull,
      );
    });

    test('debt summary from any app is ignored', () {
      expect(parse('You owe PKR350.00', pkg: 'com.example.split', title: 'Trip'), isNull);
    });

    test('WhatsApp chat with an amount is ignored', () {
      expect(parse('bhai Rs. 500 bhej do', pkg: 'com.whatsapp', title: 'Ahmed'), isNull);
    });

    test('SMS promo with no money verb is ignored', () {
      expect(parse('Flat Rs. 200 off on your next order! Use code SAVE200', pkg: sms, title: 'DARAZ'), isNull);
    });
  });

  group('queue processing', () {
    late AppDatabase db;
    setUp(() {
      SharedPreferences.setMockInitialValues({});
      db = AppDatabase(NativeDatabase.memory());
    });
    tearDown(() => db.close());

    final t0 = DateTime(2026, 11, 23, 1, 51).millisecondsSinceEpoch;
    QueuedNotification q(
      String id,
      String body,
      int timeMs, {
      String pkg = 'invo8.meezan.mb',
      String title = 'Meezan',
    }) => QueuedNotification(id: id, packageName: pkg, title: title, body: body, timeMs: timeMs);

    Future<List<Expense>> bankRows() => (db.select(db.expenses)..where((t) => t.source.equals('bank'))).get();

    test('saves a transaction and marks every item handled, including non-transactions', () async {
      final handled = await processQueued([
        q('a', 'PKR 500.00 has been debited', t0),
        q('b', 'Your OTP is 123456', t0),
      ], db.expensesDao);
      expect(handled, ['a', 'b']);
      expect((await bankRows()).single.amount, 500);
    });

    test('catch-up re-delivering the same notification hours later is not saved again', () async {
      await processQueued([q('a', 'PKR 500.00 has been debited', t0)], db.expensesDao);
      final handled = await processQueued([q('a', 'PKR 500.00 has been debited', t0)], db.expensesDao);
      expect(handled, ['a']);
      expect(await bankRows(), hasLength(1));
    });

    test('an entry the user deleted does not come back on re-delivery', () async {
      await processQueued([q('a', 'PKR 500.00 has been debited', t0)], db.expensesDao);
      await db.expensesDao.remove((await bankRows()).single.id);
      await processQueued([q('a', 'PKR 500.00 has been debited', t0)], db.expensesDao);
      expect(await bankRows(), isEmpty);
    });

    test('two stacked SMS messages are two transactions', () async {
      const sms = 'com.google.android.apps.messaging';
      await processQueued([
        q('s1', 'PKR 1,000.00 has been debited', t0, pkg: sms, title: '8079'),
        q('s2', 'PKR 250.00 has been debited', t0 + 60000, pkg: sms, title: '8079'),
      ], db.expensesDao);
      expect((await bankRows()).map((e) => e.amount).toSet(), {1000.0, 250.0});
    });

    test('app push and its SMS a minute later are saved once, both handled', () async {
      final handled = await processQueued([
        q('push', 'PKR 500.00 has been debited', t0),
        q('sms', 'PKR 500.00 has been debited', t0 + 60000, pkg: 'com.google.android.apps.messaging', title: '8079'),
      ], db.expensesDao);
      expect(handled, ['push', 'sms']);
      expect(await bankRows(), hasLength(1));
    });

    test('a save that fails stays in the queue for the next drain', () async {
      final handled = await processQueued([q('a', 'PKR 500.00 has been debited', t0)], _FailingDao(db));
      expect(handled, isEmpty);
      expect(await NotificationCaptureService.alreadyCaptured('a'), isFalse, reason: 'must be retried');
    });
  });

  group('bank save guard', () {
    late AppDatabase db;
    setUp(() => db = AppDatabase(NativeDatabase.memory()));
    tearDown(() => db.close());

    final t0 = DateTime(2026, 11, 23, 23, 58);

    ExpensesCompanion entry(double amount, String type, DateTime at, String note) => ExpensesCompanion.insert(
      amount: amount,
      category: 'other',
      type: Value(type),
      note: Value(note),
      date: '${at.year}-${at.month.toString().padLeft(2, '0')}-${at.day.toString().padLeft(2, '0')}',
      source: const Value('bank'),
      createdAt: at,
    );

    test('the identical capture handed over twice is saved once', () async {
      expect(await db.expensesDao.addIfNew(entry(500, 'expense', t0, 'Meezan: push')), isTrue);
      expect(await db.expensesDao.addIfNew(entry(500, 'expense', t0, 'Meezan: push')), isFalse);
    });

    test('two payments of the same amount a minute apart are both saved', () async {
      expect(await db.expensesDao.addIfNew(entry(500, 'expense', t0, 'JazzCash: a')), isTrue);
      expect(
        await db.expensesDao.addIfNew(entry(500, 'expense', t0.add(const Duration(minutes: 1)), 'JazzCash: a')),
        isTrue,
      );
    });

    test('same amount in and out are different transactions', () async {
      expect(await db.expensesDao.addIfNew(entry(500, 'expense', t0, 'a')), isTrue);
      expect(await db.expensesDao.addIfNew(entry(500, 'income', t0, 'a')), isTrue);
    });

    test('a manual entry never blocks a bank capture', () async {
      await db.expensesDao.add(
        ExpensesCompanion.insert(amount: 500, category: 'food', date: '2026-11-23', createdAt: t0),
      );
      expect(await db.expensesDao.addIfNew(entry(500, 'expense', t0, 'Meezan: push')), isTrue);
    });
  });

  group('duplicate memory', () {
    final t0 = DateTime(2026, 11, 23, 12).millisecondsSinceEpoch;
    RecentCapture r(String pkg, int hash, {double amount = 500, bool credit = false, int at = 0}) =>
        RecentCapture(amount: amount, credit: credit, package: pkg, textHash: hash, timeMs: t0 + at);

    bool dup(List<RecentCapture> recent, String pkg, int hash, {int at = 60000, double amount = 500}) =>
        looksLikeDuplicate(recent, amount: amount, credit: false, package: pkg, textHash: hash, timeMs: t0 + at);

    test('app push then SMS (different apps, same amount) is one transaction', () {
      expect(dup([r('bank.app', 1)], 'sms.app', 2), isTrue);
    });

    test('two payments from the same app with different text are both kept', () {
      expect(dup([r('bank.app', 1)], 'bank.app', 2), isFalse);
    });

    test('the same app repeating the same text is one transaction', () {
      expect(dup([r('bank.app', 1)], 'bank.app', 1), isTrue);
    });

    test('a different amount is never a duplicate', () {
      expect(dup([r('bank.app', 1)], 'sms.app', 2, amount: 600), isFalse);
    });

    test('far apart in time is never a duplicate', () {
      expect(dup([r('bank.app', 1)], 'sms.app', 2, at: 11 * 60000), isFalse);
    });

    test('money in and money out are different', () {
      expect(
        looksLikeDuplicate(
          [r('bank.app', 1)],
          amount: 500,
          credit: true,
          package: 'sms.app',
          textHash: 2,
          timeMs: t0 + 1000,
        ),
        isFalse,
      );
    });

    test('the stable hash does not depend on the run', () {
      expect(stableHash('PKR 500 debited'), stableHash('PKR 500 debited'));
      expect(stableHash('PKR 500 debited'), isNot(stableHash('PKR 600 debited')));
    });

    test('old captures are forgotten and the list stays short', () {
      final old = r('a', 1, at: -3 * 3600 * 1000);
      final next = remember([old], r('b', 2));
      expect(next.map((c) => c.package), ['b']);
      var many = <RecentCapture>[];
      for (var i = 0; i < 100; i++) {
        many = remember(many, r('p', i, at: i));
      }
      expect(many.length, 40);
    });
  });

  group('alerts that used to be lost', () {
    test('a bank alert that mentions the total balance is a transaction', () {
      final tx = parse('PKR 500 debited from A/C **4521. Total balance PKR 45,000.00');
      expect(tx!.amount, 500);
      expect(tx.isCredit, isFalse);
    });
    test('a small amount under one rupee is kept', () {
      expect(parse('PKR 0.50 credited to your account')!.amount, 0.5);
    });
    test('a bank alert that says "owes you" is still a transaction', () {
      expect(parse('Ali owes you? No: Rs 700 received from Ali')!.amount, 700);
    });
    test('SMS: transaction word counts as a money verb', () {
      final tx = parse('Txn of Rs 1,250 at DARAZ', pkg: 'com.google.android.apps.messaging', title: '8079');
      expect(tx!.amount, 1250);
    });
    test('SMS: top-up counts as a money verb', () {
      expect(parse('Top-up of Rs 300 successful', pkg: 'com.samsung.android.messaging', title: 'JAZZ')!.amount, 300);
    });
    test('a refund is money in', () {
      expect(parse('Refund of PKR 2,000 processed to your account')!.isCredit, isTrue);
    });
    test('a split-bill app is still ignored', () {
      expect(parse('You owe Rs 300', pkg: 'com.example.split', title: 'Trip'), isNull);
    });
  });

  group('payments that did not go through', () {
    test('a declined card payment for low balance is not a transaction', () {
      expect(
        parse(
          "SadaPay: A payment to SFPY*Netflix Pakistan  Karachi       PAK of PKR1100.00 didn't go through due to low balance. Multiple declines may lead to card suspension!",
          pkg: 'com.sadapay.app',
          title: 'SadaPay',
        ),
        isNull,
      );
    });
    test('other ways banks say it failed', () {
      for (final body in [
        'Your payment of Rs 500 did not go through',
        'Payment of PKR 1,200 couldn’t be completed due to insufficient balance',
        'Rs. 300 payment to Daraz was not enough funds',
        'Your transaction of PKR 700 could not be processed',
      ]) {
        expect(parse(body, pkg: 'com.sadapay.app', title: 'SadaPay'), isNull, reason: body);
      }
    });
    test('and they are not offered for review either', () {
      expect(
        looksLikeMissedTransaction(
          packageName: 'com.sadapay.app',
          title: 'SadaPay',
          body: "A payment of USD 12 didn't go through due to low balance",
        ),
        isFalse,
      );
    });
    test('a real payment is still saved', () {
      expect(parse('SadaPay: You spent PKR 1,100.00 at Netflix', pkg: 'com.sadapay.app', title: 'SadaPay')!.amount, 1100);
    });
  });

  group('payment-app marketing', () {
    test('the SadaPay Messi card promo is not a Rs 500 spend', () {
      const body =
          'Your Meta and Google ad spends, Amazon orders and gaming purchases count. Pay with SadaPay (Rs. 500+) to unlock your Messi card.';
      expect(parse(body, pkg: 'com.sadapay.app', title: 'SadaPay'), isNull);
      expect(parse('SadaPay: $body', pkg: 'com.sadapay.app', title: 'SadaPay'), isNull);
      expect(
        looksLikeMissedTransaction(packageName: 'com.sadapay.app', title: 'SadaPay', body: body),
        isFalse,
      );
    });
    test('other offers are ignored too', () {
      for (final body in [
        'Get 10% off on your next order of Rs 2,000 with code SAVE10',
        'Earn up to Rs 500 when you refer a friend',
        'Limited time: pay Rs 1,000 or more and win a prize',
      ]) {
        expect(parse(body, pkg: 'com.nayapay.app', title: 'NayaPay'), isNull, reason: body);
      }
    });
    test('real alerts that mention an offer are still saved', () {
      expect(
        parse('You spent Rs 1,250 at Daraz. Use code SAVE10 for a discount next time.', pkg: 'com.sadapay.app', title: 'SadaPay')!.amount,
        1250,
      );
      expect(parse('PKR 500.00 has been debited from your account', pkg: 'invo8.meezan.mb', title: 'Meezan')!.amount, 500);
    });
  });

  group('promo emails', () {
    const promo =
        'Your hosting free trial ends soon. Your free trial expires in 7 days. '
        'Renewal price: 2599.00 PKR for 1 month(s) (plus tax). Cancelling before renewal will affect '
        'your services: your website(s) will go offline, search engine rankings could drop, associated '
        'email mailboxes will not send or receive emails. Have any questions? Just reply to this email. '
        'You have received this email because you are registered at Hostinger, to ensure the '
        'implementation of our Terms of Service and (or) for other legitimate matters.';

    test('a long newsletter from an email app is not a transaction', () {
      expect(
        parseNotification(packageName: 'com.google.android.gm', title: 'Hostinger', body: promo, timeMs: 1),
        isNull,
      );
    });
    test('and it is not offered for review either', () {
      expect(
        looksLikeMissedTransaction(packageName: 'com.google.android.gm', title: 'Hostinger', body: promo),
        isFalse,
      );
    });
    test('a short renewal reminder is not a transaction', () {
      for (final body in [
        'Your free trial ends soon. Renewal price: 2599.00 PKR',
        'Your plan will renew automatically on 14 Dec for PKR 2,599',
        'Your subscription renews in 3 days. PKR 1,500 will be charged',
      ]) {
        expect(parse(body, pkg: 'com.google.android.gm', title: 'Hostinger'), isNull, reason: body);
      }
    });
    test('a real renewal charge is still a transaction', () {
      expect(parse('Your subscription was renewed. PKR 1,500 charged to your card', title: 'Netflix')!.amount, 1500);
    });
    test('a short SMS alert from a non-bank app still works', () {
      expect(
        parse('PKR 1,200 received from Ali', pkg: 'com.google.android.apps.messaging', title: 'MEEZAN')!.amount,
        1200,
      );
    });
  });

  group('alerts that need a look', () {
    bool missed(String body, {String pkg = 'invo8.meezan.mb', String title = 'Meezan'}) =>
        looksLikeMissedTransaction(packageName: pkg, title: title, body: body);

    test('a debit in a foreign currency has no readable amount', () {
      expect(missed('Your card was debited USD 12.50 at AMAZON'), isTrue);
    });
    test('a normal transaction is not flagged, it is saved', () {
      expect(missed('PKR 500 debited from A/C **4521'), isFalse);
    });
    test('OTP is never flagged', () => expect(missed('Your OTP for debit is 123456'), isFalse));
    test('a failed payment is never flagged', () => expect(missed('Payment of USD 10 failed'), isFalse));
    test('a bank promo with no money word is not flagged', () => expect(missed('Try our new app today'), isFalse));
    test('an email that merely says "received" is never flagged', () {
      expect(
        missed(
          'macOS received this profile info. You shared some data on December 4 at 7:46 PM',
          pkg: 'com.google.android.gm',
          title: 'Google',
        ),
        isFalse,
      );
    });
    test('a foreign-currency debit from an unknown app is flagged', () {
      expect(
        missed('Your card was debited USD 12.50 at AMAZON', pkg: 'com.google.android.apps.messaging', title: 'HBL'),
        isTrue,
      );
    });
    test('a bank-app alert with digits but no rupee amount is flagged', () {
      expect(missed('Your account was debited 12.50 at AMAZON'), isTrue);
    });
    test('a bank-app alert with no digits at all is not flagged', () {
      expect(missed('Your account has been debited'), isFalse);
    });
    test('chat apps are never flagged', () {
      expect(missed('I sent you 500 yesterday', pkg: 'com.whatsapp', title: 'Ali'), isFalse);
    });
  });

  group('skipped alerts', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));
    SkippedAlert alert(String id, {int? at}) => SkippedAlert(
      id: id,
      bank: 'Meezan',
      text: 'debited USD 5',
      timeMs: at ?? DateTime.now().millisecondsSinceEpoch,
    );

    test('adds, ignores repeats and removes', () async {
      await SkippedAlerts.add(alert('a'));
      await SkippedAlerts.add(alert('a'));
      await SkippedAlerts.add(alert('b'));
      expect((await SkippedAlerts.load()).map((e) => e.id), ['b', 'a']);
      await SkippedAlerts.remove('a');
      expect((await SkippedAlerts.load()).map((e) => e.id), ['b']);
    });

    test('forgets alerts older than 30 days', () async {
      final old = DateTime.now().subtract(const Duration(days: 40)).millisecondsSinceEpoch;
      await SkippedAlerts.add(alert('old', at: old));
      expect(await SkippedAlerts.load(), isEmpty);
    });

    test('processing keeps an unreadable alert for review and still handles it', () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final handled = await processQueued([
        QueuedNotification(
          id: 'x',
          packageName: 'invo8.meezan.mb',
          title: 'Meezan',
          body: 'Your card was debited USD 12.50 at AMAZON',
          timeMs: DateTime.now().millisecondsSinceEpoch,
        ),
      ], db.expensesDao);
      expect(handled, ['x']);
      expect((await SkippedAlerts.load()).single.id, 'x');
    });

    test('an alert the user already ignored does not come back when re-delivered', () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final item = QueuedNotification(
        id: 'ign',
        packageName: 'invo8.meezan.mb',
        title: 'Meezan',
        body: 'Your card was debited USD 12.50 at AMAZON',
        timeMs: DateTime.now().millisecondsSinceEpoch,
      );
      await processQueued([item], db.expensesDao);
      expect((await SkippedAlerts.load()), hasLength(1));
      // What the Ignore button does.
      await NotificationCaptureService.markCaptured('ign');
      await SkippedAlerts.remove('ign');
      await processQueued([item], db.expensesDao);
      expect(await SkippedAlerts.load(), isEmpty);
    });

    test('two same-amount payments from one bank app in a row are both saved', () async {
      SharedPreferences.setMockInitialValues({});
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      const t = 1763900000000;
      await processQueued([
        const QueuedNotification(
          id: '1',
          packageName: 'invo8.meezan.mb',
          title: 'Meezan',
          body: 'PKR 500 debited at SHOP A',
          timeMs: t,
        ),
        const QueuedNotification(
          id: '2',
          packageName: 'invo8.meezan.mb',
          title: 'Meezan',
          body: 'PKR 500 debited at SHOP B',
          timeMs: t + 60000,
        ),
      ], db.expensesDao);
      final rows = await (db.select(db.expenses)..where((e) => e.source.equals('bank'))).get();
      expect(rows, hasLength(2));
    });
  });
}
