import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// A bank alert that was just saved, remembered for a little while so the same
/// transaction arriving a second time (bank app push, then SMS) is not saved twice.
class RecentCapture {
  const RecentCapture({
    required this.amount,
    required this.credit,
    required this.package,
    required this.textHash,
    required this.timeMs,
  });

  final double amount;
  final bool credit;
  final String package;
  final int textHash;
  final int timeMs;

  Map<String, Object> toJson() => {'a': amount, 'c': credit, 'p': package, 'h': textHash, 't': timeMs};

  static RecentCapture? fromJson(Object? j) {
    if (j is! Map) return null;
    try {
      return RecentCapture(
        amount: (j['a'] as num).toDouble(),
        credit: j['c'] as bool,
        package: j['p'] as String,
        textHash: (j['h'] as num).toInt(),
        timeMs: (j['t'] as num).toInt(),
      );
    } catch (_) {
      return null;
    }
  }
}

/// A hash that is the same on every run (String.hashCode is not promised to be).
int stableHash(String text) {
  var h = 0x811c9dc5;
  for (final c in text.codeUnits) {
    h = ((h ^ c) * 0x01000193) & 0x7fffffff;
  }
  return h;
}

/// How close in time two alerts must be to count as the same transaction.
const Duration kDuplicateWindow = Duration(minutes: 10);

/// Whether an alert is the same transaction as one just saved.
///
/// Different apps reporting the same amount in the same direction within a few
/// minutes are one transaction (the bank app and the SMS). Two alerts from the
/// *same* app are the same only if the text is identical, because two real
/// payments of the same amount a minute apart must both be kept.
bool looksLikeDuplicate(
  List<RecentCapture> recent, {
  required double amount,
  required bool credit,
  required String package,
  required int textHash,
  required int timeMs,
}) {
  final window = kDuplicateWindow.inMilliseconds;
  return recent.any((r) {
    if (r.amount != amount || r.credit != credit) return false;
    if ((timeMs - r.timeMs).abs() > window) return false;
    return r.package != package || r.textHash == textHash;
  });
}

/// Adds [capture], drops old ones and keeps the list short.
List<RecentCapture> remember(List<RecentCapture> recent, RecentCapture capture, {int max = 40}) {
  final cutoff = capture.timeMs - const Duration(hours: 2).inMilliseconds;
  final kept = [...recent.where((r) => r.timeMs >= cutoff), capture];
  return kept.length > max ? kept.sublist(kept.length - max) : kept;
}

abstract final class CaptureMemory {
  static const _key = 'recent_bank_captures';

  static Future<List<RecentCapture>> load() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    final raw = prefs.getString(_key);
    if (raw == null) return [];
    try {
      return [
        for (final j in jsonDecode(raw) as List)
          if (RecentCapture.fromJson(j) case final r?) r,
      ];
    } catch (_) {
      return [];
    }
  }

  static Future<void> save(List<RecentCapture> list) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, jsonEncode([for (final r in list) r.toJson()]));
  }
}
