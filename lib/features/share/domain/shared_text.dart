import '../../../core/services/notification_capture_service.dart';
import '../../../core/storage/app_database.dart';
import '../../udhaar/domain/quick_entry.dart';

final _bankWords = RegExp(
  r'debited|credited|a/c|\baccount\b|\bbalance\b|\bwallet\b|\biban\b|raast|\btxn\b|\btrx\b|transaction',
  caseSensitive: false,
);

/// A shared text that reads like a bank or wallet alert.
class BankAlertResolution extends QuickResolution {
  const BankAlertResolution(this.tx);
  final NotificationTransaction tx;
}

/// What a shared text means. A bank or wallet alert wins, since its wording is the most
/// specific; otherwise it is read like a Quick Add line (loan sentence or expense).
QuickResolution? resolveSharedText(
  String text, {
  List<UdhaarContact> contacts = const [],
  List<({String key, String name})> custom = const [],
  DateTime? now,
}) {
  final quick = resolveQuickText(text, contacts: contacts, custom: custom);
  // A person's own message about a loan ("Rs 500 sent to Ali") must not become a bank entry:
  // it wins when it uses a loan word, or names a contact and has no bank wording.
  if (quick is LedgerResolution && (quick.phrase.strong || (!quick.isNewPerson && !_bankWords.hasMatch(text)))) {
    return quick;
  }
  final alert = parseSharedAlert(text, now: now);
  if (alert != null) return BankAlertResolution(alert);
  // "Payment of Rs 1,100 didn't go through" or a promo: nothing was spent, so offer nothing.
  if (quick is ExpenseResolution && looksLikeNonPayment(text)) return null;
  return quick;
}
