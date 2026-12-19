import 'package:intl/intl.dart';

import '../../../core/storage/app_database.dart';

/// How many recent entries a WhatsApp reminder lists.
const kReminderMaxEntries = 5;

/// The last [max] entries of a ledger, oldest first, one short line each.
///
/// [gave] and [received] turn a date and an amount into the wording of one line, so the
/// caller can use the app language. A note, if there is one, follows in brackets.
List<String> reminderEntryLines(
  List<UdhaarEntry> entries, {
  required String Function(String date, String amount) gave,
  required String Function(String date, String amount) received,
  int max = kReminderMaxEntries,
}) {
  final sorted = [...entries]
    ..sort((a, b) {
      final byDate = a.date.compareTo(b.date);
      return byDate != 0 ? byDate : a.createdAt.compareTo(b.createdAt);
    });
  final recent = sorted.length > max ? sorted.sublist(sorted.length - max) : sorted;
  final money = NumberFormat('#,##0', 'en');
  return [
    for (final e in recent)
      '• ${(e.type == 'gave' ? gave : received)(_shortDate(e.date), money.format(e.amount))}'
      '${_noteSuffix(e.note)}',
  ];
}

/// The full WhatsApp reminder: the usual line, the recent entries, and (only when [payInfo]
/// is given) how to pay. Empty parts are left out.
String buildReminderMessage({
  required String intro,
  List<String> entryLines = const [],
  String recentHeader = '',
  String payInfo = '',
  String payHeader = '',
}) {
  final parts = <String>[intro];
  if (entryLines.isNotEmpty) {
    parts.add([if (recentHeader.isNotEmpty) recentHeader, ...entryLines].join('\n'));
  }
  final pay = payInfo.trim();
  if (pay.isNotEmpty) {
    parts.add([if (payHeader.isNotEmpty) payHeader, pay].join('\n'));
  }
  return parts.join('\n\n');
}

const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

// Plain month names, so this works in tests and background runs without locale data.
String _shortDate(String isoDate) {
  final d = DateTime.tryParse(isoDate);
  return d == null ? isoDate : '${d.day} ${_months[d.month - 1]}';
}

String _noteSuffix(String note) {
  final t = note.trim().replaceAll(RegExp(r'\s+'), ' ');
  if (t.isEmpty) return '';
  return ' (${t.length > 40 ? '${t.substring(0, 40).trimRight()}…' : t})';
}
