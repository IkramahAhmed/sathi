/// Turns a number as typed ("0300…", "300…", "+92 300…", "0092300…") into the
/// digits wa.me expects, with the country code and no leading zeros.
/// Returns null when it cannot be a real phone number.
String? whatsAppNumber(String raw) {
  var digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
  if (digits.isEmpty) return null;
  if (digits.startsWith('00')) {
    digits = digits.substring(2);
  } else if (digits.startsWith('0')) {
    digits = '92${digits.substring(1)}';
  } else if (digits.length == 10 && digits.startsWith('3')) {
    digits = '92$digits';
  }
  return digits.length >= 10 && digits.length <= 15 ? digits : null;
}

/// A contact's number in the form the Udhaar phone box takes: digits only, with the
/// leading 0 ("+92 300 1234567" and "0300-1234567" both become "03001234567").
/// Returns an empty string when there is no number.
String localPhone(String raw) {
  var digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
  if (digits.startsWith('0092')) {
    digits = '0${digits.substring(4)}';
  } else if (digits.startsWith('92') && digits.length == 12) {
    digits = '0${digits.substring(2)}';
  } else if (digits.length == 10 && digits.startsWith('3')) {
    digits = '0$digits';
  }
  return digits;
}
