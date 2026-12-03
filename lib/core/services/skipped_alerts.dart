import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// A bank-looking alert that was seen but could not be read (for example, no amount
/// in Rs or PKR). It is kept so the user can add it by hand, so no transaction is
/// lost silently.
class SkippedAlert {
  const SkippedAlert({required this.id, required this.bank, required this.text, required this.timeMs});

  final String id;
  final String bank;
  final String text;
  final int timeMs;

  Map<String, Object> toJson() => {'id': id, 'b': bank, 'x': text, 't': timeMs};

  static SkippedAlert? fromJson(Object? j) {
    if (j is! Map) return null;
    try {
      return SkippedAlert(
        id: j['id'] as String,
        bank: j['b'] as String,
        text: j['x'] as String,
        timeMs: (j['t'] as num).toInt(),
      );
    } catch (_) {
      return null;
    }
  }
}

/// The alerts waiting for the user to look at, newest first, kept in settings.
abstract final class SkippedAlerts {
  static const _key = 'skipped_bank_alerts';
  static const int maxKept = 40;
  static const Duration maxAge = Duration(days: 30);

  static Future<List<SkippedAlert>> load() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    return _read(prefs);
  }

  static List<SkippedAlert> _read(SharedPreferences prefs) {
    final raw = prefs.getString(_key);
    if (raw == null) return [];
    try {
      final cutoff = DateTime.now().subtract(maxAge).millisecondsSinceEpoch;
      return [
        for (final j in jsonDecode(raw) as List)
          if (SkippedAlert.fromJson(j) case final a? when a.timeMs >= cutoff) a,
      ];
    } catch (_) {
      return [];
    }
  }

  static Future<void> _write(SharedPreferences prefs, List<SkippedAlert> list) =>
      prefs.setString(_key, jsonEncode([for (final a in list.take(maxKept)) a.toJson()]));

  static Future<void> add(SkippedAlert alert) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    final list = _read(prefs);
    if (list.any((a) => a.id == alert.id)) return;
    await _write(prefs, [alert, ...list]);
  }

  static Future<void> remove(String id) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    await _write(prefs, _read(prefs).where((a) => a.id != id).toList());
  }
}
