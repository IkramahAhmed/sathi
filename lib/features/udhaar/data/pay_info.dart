import 'package:shared_preferences/shared_preferences.dart';

/// The "how to pay me" line (Raast ID, JazzCash number, IBAN...) added to WhatsApp reminders
/// when someone owes the user money. Stored on the phone only.
class PayInfo {
  const PayInfo._();

  static const _key = 'udhaar_pay_info';
  static const maxLength = 200;

  static Future<String> load() async {
    final prefs = await SharedPreferences.getInstance();
    return (prefs.getString(_key) ?? '').trim();
  }

  static Future<void> save(String value) async {
    final prefs = await SharedPreferences.getInstance();
    final text = clean(value);
    if (text.isEmpty) {
      await prefs.remove(_key);
    } else {
      await prefs.setString(_key, text);
    }
  }

  /// Trims, keeps line breaks tidy and limits the length.
  static String clean(String value) {
    final lines = value.split('\n').map((l) => l.trim()).where((l) => l.isNotEmpty).join('\n');
    return lines.length > maxLength ? lines.substring(0, maxLength).trimRight() : lines;
  }
}
