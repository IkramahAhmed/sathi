import '../../features/khata/domain/quick_add.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../storage/app_database.dart';
import '../storage/daos.dart';
import 'capture_memory.dart';
import 'skipped_alerts.dart';

const _channel = MethodChannel('com.ikramah.saathi/native');
const _eventChannel = EventChannel('com.ikramah.saathi/notifications');
const _capturedIdsKey = 'notification_captured_ids';

/// One notification waiting in the native capture queue.
class QueuedNotification {
  const QueuedNotification({
    required this.id,
    required this.packageName,
    required this.title,
    required this.body,
    required this.timeMs,
  });

  factory QueuedNotification.fromMap(Map<Object?, Object?> m) => QueuedNotification(
        id: m['id'] as String? ?? '',
        packageName: m['package'] as String? ?? '',
        title: m['title'] as String? ?? '',
        body: m['body'] as String? ?? '',
        timeMs: (m['time'] as num?)?.toInt() ?? 0,
      );

  final String id;
  final String packageName;
  final String title;
  final String body;
  final int timeMs;
}

/// Whether the native listener is actually running, not just permitted.
class CaptureHealth {
  const CaptureHealth({
    required this.hasAccess,
    required this.connected,
    required this.lastCandidateAt,
    required this.pending,
  });

  final bool hasAccess;
  final bool connected;
  final DateTime? lastCandidateAt;
  final int pending;
}

class NotificationCaptureService {
  /// Fires whenever the native listener queued something new.
  static Stream<void> get wakeUps => _eventChannel.receiveBroadcastStream().map((_) {});

  static Future<List<QueuedNotification>> peekQueue() async {
    final raw = await _channel.invokeListMethod<Object?>('peekCaptureQueue') ?? const [];
    return [for (final m in raw) QueuedNotification.fromMap(m! as Map<Object?, Object?>)];
  }

  /// Removes items from the native queue. Call only after they are handled.
  static Future<void> ackQueue(List<String> ids) async {
    if (ids.isEmpty) return;
    await _channel.invokeMethod('ackCaptureQueue', {'ids': ids});
  }

  static Future<CaptureHealth> health() async {
    final access = await hasAccess();
    try {
      final m = await _channel.invokeMapMethod<String, Object?>('captureHealth') ?? const {};
      final last = (m['lastCandidateAt'] as num?)?.toInt() ?? 0;
      return CaptureHealth(
        hasAccess: access,
        connected: m['connected'] as bool? ?? false,
        lastCandidateAt: last > 0 ? DateTime.fromMillisecondsSinceEpoch(last) : null,
        pending: (m['pending'] as num?)?.toInt() ?? 0,
      );
    } catch (_) {
      return CaptureHealth(hasAccess: access, connected: false, lastCandidateAt: null, pending: 0);
    }
  }

  /// Asks Android to reconnect the listener (it can drop after app updates).
  static Future<void> rebind() async {
    try {
      await _channel.invokeMethod('rebindCaptureListener');
    } catch (_) {}
  }

  /// True if the user has granted notification listener access.
  static Future<bool> hasAccess() async {
    try {
      return await _channel.invokeMethod<bool>('hasNotificationAccess') ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Opens Android Settings → Notification Access so user can enable it.
  static Future<void> openSettings() async {
    await _channel.invokeMethod('openNotificationAccessSettings');
  }

  // ── Deduplication ───────────────────────────────────────────────────────────

  static Future<Set<String>> _loadCapturedIds() async {
    final prefs = await SharedPreferences.getInstance();
    return (prefs.getStringList(_capturedIdsKey) ?? []).toSet();
  }

  static Future<void> markCaptured(String id) async {
    final prefs = await SharedPreferences.getInstance();
    final existing = prefs.getStringList(_capturedIdsKey) ?? [];
    if (existing.contains(id)) return;
    final updated = [...existing, id];
    // The DB dedup is the real safety net; this list only skips exact re-posts.
    const maxIds = 500;
    await prefs.setStringList(
      _capturedIdsKey,
      updated.length > maxIds ? updated.sublist(updated.length - maxIds) : updated,
    );
  }

  static Future<bool> alreadyCaptured(String id) async {
    final ids = await _loadCapturedIds();
    return ids.contains(id);
  }
}

/// Saves queued notifications as bank transactions.
///
/// Returns the ids that are fully handled (saved, duplicate, or not a
/// transaction) and so can be removed from the queue. An item whose save threw
/// is left out, so it is retried on the next drain.
Future<List<String>> processQueued(
  List<QueuedNotification> items,
  ExpensesDao dao, {
  void Function(NotificationTransaction tx, String category)? onSaved,
}) async {
  final fmt = DateFormat('yyyy-MM-dd');
  final handled = <String>[];
  var recent = await CaptureMemory.load();
  for (final item in items) {
    try {
      final tx = parseNotification(
        packageName: item.packageName,
        title: item.title,
        body: item.body,
        timeMs: item.timeMs,
      );
      if (tx == null) {
        // It looked like money but could not be read: keep it for the user to review.
        // An alert the user already added or ignored is marked captured and stays gone.
        if (!await NotificationCaptureService.alreadyCaptured(item.id) &&
            looksLikeMissedTransaction(
            packageName: item.packageName, title: item.title, body: item.body)) {
          await SkippedAlerts.add(SkippedAlert(
            id: item.id,
            bank: _bankName(item.packageName, item.title),
            text: item.body,
            timeMs: item.timeMs,
          ));
        }
      } else if (!await NotificationCaptureService.alreadyCaptured(item.id)) {
        final text = '${item.title} ${item.body}';
        final hash = stableHash(text);
        // Catch-up re-delivers whatever is still in the shade, possibly hours later,
        // so the id check above matters beyond the short duplicate window below.
        final duplicate = looksLikeDuplicate(
          recent,
          amount: tx.amount,
          credit: tx.isCredit,
          package: item.packageName,
          textHash: hash,
          timeMs: item.timeMs,
        );
        var saved = false;
        final category =
            tx.isCredit ? guessIncomeSource(text).name : guessExpenseCategory(text).name;
        if (!duplicate) {
          saved = await dao.addIfNew(ExpensesCompanion.insert(
            amount: tx.amount,
            date: fmt.format(tx.timestamp),
            type: Value(tx.isCredit ? 'income' : 'expense'),
            category: category,
            note: Value('${tx.bankName}: ${item.body}'),
            source: const Value('bank'),
            createdAt: tx.timestamp,
          ));
          recent = remember(
            recent,
            RecentCapture(
              amount: tx.amount,
              credit: tx.isCredit,
              package: item.packageName,
              textHash: hash,
              timeMs: item.timeMs,
            ),
          );
          await CaptureMemory.save(recent);
        }
        await NotificationCaptureService.markCaptured(item.id);
        if (saved) onSaved?.call(tx, category);
      }
      handled.add(item.id);
    } catch (e, st) {
      debugPrint('Bank capture failed for ${item.packageName}: $e\n$st');
    }
  }
  return handled;
}

/// Represents a transaction parsed from a notification.
class NotificationTransaction {
  const NotificationTransaction({
    required this.id,
    required this.packageName,
    required this.bankName,
    required this.title,
    required this.body,
    required this.amount,
    required this.isCredit,
    required this.timestamp,
  });

  final String id;
  final String packageName;
  final String bankName;
  final String title;
  final String body;
  final double amount;
  final bool isCredit;
  final DateTime timestamp;
}

/// Reads a bank or wallet alert the user pasted or shared (for example from MyPay or an
/// SMS) the same way a captured notification is read. Null when it is not a money movement.
NotificationTransaction? parseSharedAlert(String text, {DateTime? now}) {
  final at = now ?? DateTime.now();
  final lower = text.toLowerCase();
  final banks = {..._pkgToBank.values, ..._smsSenderToBank.values, 'MyPay'};
  final bank = banks.where((b) => lower.contains(b.toLowerCase())).firstOrNull ?? 'Shared alert';
  return parseNotification(
    packageName: 'shared.text',
    title: bank,
    body: text,
    timeMs: at.millisecondsSinceEpoch,
  );
}

const _ownPackage = 'com.ikramah.saathi';

// A bank or wallet alert is one or two lines. Anything much longer from a non-bank app
// is a newsletter or promo email ("trial ends soon, renewal price PKR 2599"), not money moving.
const _maxOtherAppLength = 400;

/// Parse a raw notification into a transaction (or null if not a transaction).
NotificationTransaction? parseNotification({
  required String packageName,
  required String title,
  required String body,
  required int timeMs,
}) {
  if (packageName == _ownPackage || _ignoredPackages.contains(packageName)) return null;

  final combined = '$title $body';
  final lower = combined.toLowerCase();
  final isBankApp = _pkgToBank.containsKey(packageName);
  if (_isNotATransaction(lower, isBankApp: isBankApp)) return null;
  // Bank apps only notify about money, but other apps (SMS, email) also carry
  // promos and chats with amounts, so they must name an actual money movement.
  if (!isBankApp && (combined.length > _maxOtherAppLength || !_hasMoneyVerb(lower))) return null;

  final amount = _extractAmount(combined);
  if (amount == null || amount <= 0) return null;

  final baseName = _bankName(packageName, title);
  final suffix = _extractAccountSuffix(body);
  return NotificationTransaction(
    id: '${packageName}_$timeMs',
    packageName: packageName,
    bankName: suffix != null ? '$baseName **$suffix' : baseName,
    title: title,
    body: body,
    amount: amount,
    isCredit: _isCredit(lower),
    timestamp: DateTime.fromMillisecondsSinceEpoch(timeMs),
  );
}

// ── Filters ───────────────────────────────────────────────────────────────────

final _refundRe = RegExp(r'\b(?:refund(?:ed)?|revers(?:ed|al)|cash ?back)\b');
final _otpRe = RegExp(r'\botp\b|one[- ]time (?:password|pin|code)|verification code|security code');
final _failedRe = RegExp(
    r'\b(?:failed|unsuccessful|declines?|declined|rejected|could not be processed|insufficient (?:funds|balance)|'
    r"(?:didn['’]?t|did not|does not|doesn['’]?t|could not|couldn['’]?t) (?:go through|get through|complete|succeed|be completed|be processed)|"
    r'(?:due to|because of) (?:low|insufficient|not enough) (?:funds|balance)|not enough (?:funds|balance))\b');
final _futureRe = RegExp(
    r'will be (?:debited|deducted|charged|credited)|\bis due\b|\bdue (?:on|date)\b|payment reminder|\bupcoming\b|'
    r'will (?:auto-?)?renew|\brenews? (?:on|in|automatically)\b|free trial|trial (?:ends|expires)|renewal (?:price|date|reminder)|expires in \d');
// Bill-splitting summaries ("You owe PKR 350") are debts, not money movements.
// A bank's own alert never says this, so it is only applied to other apps.
final _debtRe = RegExp(r'\byou owe\b|\bowes you\b');

// Chat, social and debt-tracking apps: amounts there are conversation, not transactions.
const _ignoredPackages = {
  'com.whatsapp',
  'com.whatsapp.w4b',
  'org.telegram.messenger',
  'com.facebook.orca',
  'com.facebook.katana',
  'com.instagram.android',
  'com.snapchat.android',
  'com.Splitwise.SplitwiseMobile',
};

bool _hasMoneyVerb(String lower) =>
    _refundRe.hasMatch(lower) ||
    _strongCreditRe.hasMatch(lower) ||
    _debitRe.hasMatch(lower) ||
    _creditRe.hasMatch(lower) ||
    _otherMoneyWordRe.hasMatch(lower);

final _otherMoneyWordRe = RegExp(
    r'\b(?:sent|transferred|transfer|txn|transaction|top-?up|recharged?|payment)\b');

// Marketing wording from payment apps ("Pay with SadaPay (Rs. 500+) to unlock your Messi card").
// It carries a rupee amount but no money moved.
final _promoRe = RegExp(
    r'\b(?:unlock|to win|you could win|win up to|use code|promo ?code|discounts?|\d+% off|limited[- ]time|'
    r'earn up to|get up to|refer (?:a )?friends?)\b');
// A real alert says the money already moved.
final _settledRe = RegExp(
    r'\b(?:debited|credited|you (?:spent|paid|sent|received)|(?:has|have) been (?:debited|credited)|'
    r'was (?:debited|credited)|(?:sent|received) (?:pkr|rs\.?))');

bool _isNotATransaction(String lower, {required bool isBankApp}) {
  if (_promoRe.hasMatch(lower) && !_settledRe.hasMatch(lower)) return true;
  if (!isBankApp && _debtRe.hasMatch(lower)) return true;
  if (_otpRe.hasMatch(lower)) return true;
  if (_futureRe.hasMatch(lower)) return true;
  // "Your failed transaction was reversed" is a real refund, so keep it.
  if (_failedRe.hasMatch(lower) && !_refundRe.hasMatch(lower)) return true;
  return false;
}

/// True for text that is clearly not a completed payment: a failed or declined one, an
/// OTP, an upcoming charge, or a promo. Used so a shared message is not saved as spending.
bool looksLikeNonPayment(String text) => _isNotATransaction(text.toLowerCase(), isBankApp: true);

// An amount in another currency ("USD 12.50", "$9.99", "20 EUR"): real money, but not one
// the parser can add to a rupee list.
final _foreignAmountRe = RegExp(
  r'(?:\b(?:usd|eur|gbp|aed|sar|cad|aud|inr|cny)\b|[\$€£¥])\s*\d|\d\s*(?:usd|eur|gbp|aed|sar|cad|aud|inr|cny)\b',
  caseSensitive: false,
);

/// Whether an alert looks like money moved but [parseNotification] rejected it only
/// because no rupee amount could be read. Such alerts are shown to the user to add by hand.
///
/// It must be clearly about money: a foreign-currency amount, or any digits in an alert
/// from a known bank app. Email, chat and promo notifications that merely say "received"
/// are not shown, so the list stays short and no private text is kept.
bool looksLikeMissedTransaction({
  required String packageName,
  required String title,
  required String body,
}) {
  if (packageName == _ownPackage || _ignoredPackages.contains(packageName)) return false;
  final combined = '$title $body';
  final lower = combined.toLowerCase();
  final isBankApp = _pkgToBank.containsKey(packageName);
  // OTPs, reminders, failed payments and debts are not missing transactions.
  if (_isNotATransaction(lower, isBankApp: isBankApp)) return false;
  if (!isBankApp && combined.length > _maxOtherAppLength) return false;
  if (!_hasMoneyVerb(lower)) return false;
  if (_extractAmount(combined) != null) return false;
  return _foreignAmountRe.hasMatch(lower) || (isBankApp && RegExp(r'\d').hasMatch(combined));
}

// ── Amount ────────────────────────────────────────────────────────────────────

const _cur = r'(?:rs\.?|pkr)';
const _num = r'[0-9][0-9,]*(?:\.[0-9]{1,2})?';

// Balance and fee amounts appear alongside the real amount and must not win.
final _balanceRe = RegExp(
  r'\b(?:avl|avail|available|current|remaining|closing|new)?\.?\s*bal(?:ance)?\.?\s*(?:is|:|=|of)?\s*' +
      _cur + r'\s*' + _num,
  caseSensitive: false,
);
final _feeRe = RegExp(
  r'\b(?:fee|charges?|fed|tax|commission)\s*(?:of|:|=)?\s*' + _cur + r'\s*' + _num,
  caseSensitive: false,
);
final _amountBeforeRe = RegExp(r'\b' + _cur + r'\s*(' + _num + ')', caseSensitive: false);
final _amountAfterRe =
    RegExp(r'(?<![\d.,])(' + _num + r')\s*(?:\brs\b|\bpkr\b|/-)', caseSensitive: false);

double? _extractAmount(String text) {
  final cleaned = text.replaceAll(_balanceRe, ' ').replaceAll(_feeRe, ' ');
  final match = _amountBeforeRe.firstMatch(cleaned) ?? _amountAfterRe.firstMatch(cleaned);
  if (match == null) return null;
  return double.tryParse(match.group(1)!.replaceAll(',', ''));
}

// ── Direction ─────────────────────────────────────────────────────────────────

// Checked in order: refunds, then phrases that name *you* as the receiver,
// then debit verbs, then generic credit words. A transfer alert like
// "debited from your A/C ... credited to Ali" must come out as a debit.
final _strongCreditRe = RegExp(
  r'\b(?:sent you|paid you|transferred (?:to|into) (?:your|ur)|credited (?:to|in|into) (?:your|ur)|received from|you (?:have )?received|you got)\b',
);
final _debitRe = RegExp(
  r'\b(?:debited|withdrawn|withdrawal|deducted|spent|charged|purchased?|paid|sent to|transfer(?:red)? from (?:your|ur)|bill payment|your payment|payment of)\b',
);
final _creditRe = RegExp(r'\b(?:credited|received|deposited|added|incoming|jama|wasool)\b|موصول|جمع');

bool _isCredit(String lower) {
  if (_refundRe.hasMatch(lower)) return true;
  if (_strongCreditRe.hasMatch(lower)) return true;
  if (_debitRe.hasMatch(lower)) return false;
  if (_creditRe.hasMatch(lower)) return true;
  return false;
}

// ── Bank name ─────────────────────────────────────────────────────────────────

const _pkgToBank = {
    'com.hbl.android': 'HBL',
    'com.meezan.internetbanking': 'Meezan',
    'invo8.meezan.mb': 'Meezan',
    'com.ubl.ubldirectapp': 'UBL',
    'com.mcb.android': 'MCB',
    'com.alfalahbankapp': 'Alfalah',
    'com.jazzcash.android': 'JazzCash',
    'com.easypaisa.app': 'EasyPaisa',
    'com.sadapay.app': 'SadaPay',
    'com.nayapay.android': 'NayaPay',
    'com.nayapay.app': 'NayaPay',
    'com.dibpak.android': 'DIB',
    'com.avanza.ambitwizdib': 'DIB',
    'com.askaribank.android': 'Askari',
    'com.jsbl.android': 'JS Bank',
    'com.faysalbank.android': 'Faysal',
    'com.bankalhabib.android': 'Al Habib',
    'com.scb.android': 'SCB',
    'com.abl.android': 'Allied',
};

// SMS shortcodes, so push and SMS of the same transaction show the same bank.
const _smsSenderToBank = {
  '8079': 'Meezan',
};

String _bankName(String packageName, String title) {
  final known = _pkgToBank[packageName];
  if (known != null) return known;
  // SMS-app notifications use the sender as the title ("MEEZAN", "8079").
  final t = title.trim();
  final sender = _smsSenderToBank[t];
  if (sender != null) return sender;
  if (t.isNotEmpty && t.length <= 20) return t;
  return packageName.split('.').last;
}

// ── Account suffix ────────────────────────────────────────────────────────────

// Prefer "your A/C" / "your AC#" (receiver = me) over a bare "A/C" that
// could refer to the sender's account in an IBFT alert.
final _myAccountRe = RegExp(
  r'(?:your|ur)\s+a/?c[#:\s]*(\**[\d*]{4,})',
  caseSensitive: false,
);
// Fallback: "A/C **NNNN" (masked) or "A/C NNNNNNNN" (8+ digit full number).
// The 8-digit lower bound avoids matching "TID:014120" or helpline numbers.
final _anyAccountRe = RegExp(
  r'\ba/?c[#:\s]+(\*+\d{1,4}|\d{8,})',
  caseSensitive: false,
);

/// Returns the last 4 digits of the account number found in [body], or null.
String? _extractAccountSuffix(String body) {
  final m = _myAccountRe.firstMatch(body) ?? _anyAccountRe.firstMatch(body);
  if (m == null) return null;
  final digits = m.group(1)!.replaceAll(RegExp(r'\D'), '');
  if (digits.length < 4) return null;
  return digits.substring(digits.length - 4);
}
