import '../../../core/storage/app_database.dart';
import '../../khata/domain/quick_add.dart' show findAmount;

/// Which way the money went, in the Udhaar ledger's own words.
/// `gave`: you gave, they owe you. `received`: they gave you, you owe them (or they paid back).
enum LedgerDirection { gave, received }

/// What a sentence like "430 lent to Ali" or "Ali ne 500 diye" says.
class LedgerPhrase {
  const LedgerPhrase({
    required this.amount,
    required this.direction,
    required this.name,
    required this.note,
    required this.strong,
  });

  final double amount;
  final LedgerDirection direction;

  /// The person as typed, tidied ("Hanzala Bro").
  final String name;

  /// What is left of the sentence once the amount, person and cue words are taken out.
  final String note;

  /// True when the sentence uses a word that only makes sense for a loan ("lent", "udhaar",
  /// "diye"). A sentence that is not strong only counts when the name is already a contact.
  final bool strong;
}

const _currencyWords = {'rs', 'pkr', 'rupees', 'rupay', 'rupaye', 'rupee'};

/// Words that never belong to a person's name.
const _filler = {
  'to',
  'from',
  'for',
  'ko',
  'ne',
  'se',
  'me',
  'my',
  'mere',
  'meri',
  'mera',
  'apne',
  'apni',
  'the',
  'a',
  'an',
  'and',
  'aur',
  'ka',
  'ki',
  'ke',
  'back',
  'wapas',
  'vapas',
  'ny',
  'kul',
  'total',
  'of',
  'i',
  'you',
  'we',
  'he',
  'she',
  'they',
  'main',
  'mein',
  'maine',
  'mene',
  'hum',
  'humne',
  'usne',
  'unhon',
  ..._currencyWords,
};

const _gaveVerbs = {
  'lent',
  'lend',
  'loaned',
  'loan',
  'gave',
  'give',
  'sent',
  'send',
  'paid',
  'pay',
  'repaid',
  'repay',
  'returned',
  'return',
  'advance',
  'advanced',
};

/// "Ali paid me 500", "Ali returned 500".
const _theyPaidVerbs = {'paid', 'pays', 'returned', 'repaid', 'sent', 'gave', 'gives', 'transferred'};

const _borrowVerbs = {'borrowed', 'took', 'taken', 'got', 'received', 'collected', 'borrow'};

/// Roman Urdu verbs: "ali ko 500 diye", "ali se 500 liye".
const _urduVerbs = {
  'diye',
  'diya',
  'dia',
  'diyay',
  'de',
  'dedi',
  'dediye',
  'liye',
  'liya',
  'lia',
  'liyay',
  'mile',
  'mila',
  'mili',
  'kiye',
  'kiya',
  'kia',
  'bheje',
  'bheja',
  'bhejay',
  'lautaye',
  'lautaya',
  'lota',
  'lotaye',
};

/// Words that only make sense for money lent or borrowed.
const _strong = {
  'lent',
  'lend',
  'loaned',
  'loan',
  'borrowed',
  'udhaar',
  'udhar',
  'uddhar',
  'qarz',
  'qarza',
  'owe',
  'owes',
  'repaid',
  'diye',
  'diya',
  'dia',
  'diyay',
  'liye',
  'liya',
  'lia',
  'liyay',
  'wapas',
  'vapas',
  'lautaye',
  'lautaya',
  'lota',
  'lotaye',
  'mile',
  'mila',
  'mili',
};

final _wordRe = RegExp('[\\p{L}\\p{N}#]+(?:[\'\u2019.][\\p{L}\\p{N}]+)*', unicode: true);
final _nameTokenRe = RegExp('^\\p{L}[\\p{L}\\p{N}]*(?:[\'\u2019.][\\p{L}\\p{N}]+)*\$', unicode: true);

bool _isName(String t) =>
    t != '#' &&
    !_filler.contains(t) &&
    !_gaveVerbs.contains(t) &&
    !_theyPaidVerbs.contains(t) &&
    !_borrowVerbs.contains(t) &&
    !_urduVerbs.contains(t) &&
    !_strong.contains(t) &&
    _nameTokenRe.hasMatch(t);

/// The words just before [end] (exclusive) that can be a name, at most three.
(int, int)? _nameBefore(List<String> t, int end) {
  var i = end;
  while (i > 0 && end - i < 3 && _isName(t[i - 1])) {
    i--;
  }
  return i == end ? null : (i, end);
}

/// The words from [start] on that can be a name, at most three.
(int, int)? _nameAfter(List<String> t, int start) {
  var i = start;
  while (i < t.length && i - start < 3 && _isName(t[i])) {
    i++;
  }
  return i == start ? null : (start, i);
}

String _title(String s) =>
    s.split(' ').where((w) => w.isNotEmpty).map((w) => w[0].toUpperCase() + w.substring(1)).join(' ');

/// Dates, clock times and long digit runs (phone numbers) are not amounts. They are
/// replaced by spaces of the same length, so a pasted "[16/12/2026, 10:15] Me: 430 lent to Ali"
/// still reads 430.
String _blankNoise(String s) => s.replaceAllMapped(
  RegExp(r'\d{1,4}[/.-]\d{1,2}[/.-]\d{1,4}|\d{1,2}:\d{2}(?::\d{2})?(?:\s?[ap]m)?|\+?\d[\d -]{7,}\d'),
  (m) => ' ' * m.group(0)!.length,
);

/// Verbs that say the person took money ("Ali ne 500 liye"), which flips "ne" to gave.
const _takingVerbs = {'liye', 'liya', 'lia', 'liyay', 'le', 'lein', 'lee'};

/// Reads a sentence about lending or borrowing, in English or Roman Urdu:
/// "430 lent to Ali", "gave Ali 430", "Ali ko 500 diye", "Ali ne 500 wapas kiye",
/// "borrowed 2k from Sara", "Ali paid me 300". Null when it names no amount, no
/// person, or no direction.
LedgerPhrase? parseLedgerPhrase(String input) {
  final lower = _blankNoise(input.trim().toLowerCase());
  if (lower.trim().isEmpty) return null;
  final amount = findAmount(lower);
  if (amount == null) return null;

  final marked = '${lower.substring(0, amount.start)} # ${lower.substring(amount.end)}';
  final tokens = [for (final m in _wordRe.allMatches(marked)) m.group(0)!];

  // Person and direction. The first rule that fits wins.
  (int, int)? span;
  LedgerDirection? direction;

  for (var k = 0; k < tokens.length && direction == null; k++) {
    final t = tokens[k];
    if (t == 'ko' || t == 'ne' || t == 'se') {
      final n = _nameBefore(tokens, k);
      if (n != null) {
        span = n;
        final took = t == 'ne' && tokens.skip(k + 1).any(_takingVerbs.contains);
        direction = (t == 'ko' || took) ? LedgerDirection.gave : LedgerDirection.received;
      }
    }
  }
  if (direction == null) {
    // "ali paid me 300", "ali returned 300"
    for (var k = 1; k < tokens.length && direction == null; k++) {
      if (!_theyPaidVerbs.contains(tokens[k])) continue;
      final n = _nameBefore(tokens, k);
      if (n != null) {
        span = n;
        direction = LedgerDirection.received;
      }
    }
  }
  if (direction == null) {
    // "lent 430 to ali", "paid 430 to ali"
    final verb = tokens.indexWhere(_gaveVerbs.contains);
    if (verb >= 0) {
      for (var k = verb + 1; k < tokens.length && direction == null; k++) {
        if (tokens[k] != 'to') continue;
        final n = _nameAfter(tokens, k + 1);
        if (n != null) {
          span = n;
          direction = LedgerDirection.gave;
        }
      }
      // "lent ali 430", "gave ali 430"
      if (direction == null && const {'lent', 'lend', 'loaned', 'gave', 'give', 'advanced'}.contains(tokens[verb])) {
        final n = _nameAfter(tokens, verb + 1);
        if (n != null) {
          span = n;
          direction = LedgerDirection.gave;
        }
      }
    }
  }
  if (direction == null) {
    // "borrowed 500 from ali", "received 500 from ali", "500 from ali"
    for (var k = 0; k < tokens.length && direction == null; k++) {
      if (tokens[k] != 'from') continue;
      final n = _nameAfter(tokens, k + 1);
      if (n != null) {
        span = n;
        direction = LedgerDirection.received;
      }
    }
  }
  if (direction == null || span == null) return null;

  final nameTokens = tokens.sublist(span.$1, span.$2);
  final used = {for (var i = span.$1; i < span.$2; i++) i};
  final note = <String>[];
  for (var i = 0; i < tokens.length; i++) {
    if (used.contains(i)) continue;
    final t = tokens[i];
    if (t == '#' ||
        _filler.contains(t) ||
        _gaveVerbs.contains(t) ||
        _theyPaidVerbs.contains(t) ||
        _borrowVerbs.contains(t) ||
        _urduVerbs.contains(t) ||
        _strong.contains(t)) {
      continue;
    }
    note.add(t);
  }
  final noteText = _title(note.join(' '));

  return LedgerPhrase(
    amount: amount.value,
    direction: direction,
    name: _title(nameTokens.join(' ')),
    note: noteText,
    strong: tokens.any(_strong.contains),
  );
}

// ── Finding the person among the contacts ───────────────────────────────────

List<String> _nameWords(String s) => [for (final m in _wordRe.allMatches(s.toLowerCase())) m.group(0)!];

int _distance(String a, String b) {
  if (a == b) return 0;
  if ((a.length - b.length).abs() > 1) return 2;
  var prev = List<int>.generate(b.length + 1, (i) => i);
  for (var i = 1; i <= a.length; i++) {
    final cur = List<int>.filled(b.length + 1, 0)..[0] = i;
    for (var j = 1; j <= b.length; j++) {
      final cost = a[i - 1] == b[j - 1] ? 0 : 1;
      cur[j] = [prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + cost].reduce((x, y) => x < y ? x : y);
    }
    prev = cur;
  }
  return prev[b.length];
}

/// The contacts [name] most likely means. The closest kind of match wins, so an exact name
/// is never mixed with partial ones. Empty when nobody fits.
/// 1. the whole name is the same; 2. every word typed is a word of the contact;
/// 3. every word typed starts a word of the contact ("hanz"); 4. one letter off ("alii").
List<UdhaarContact> matchContacts(String name, List<UdhaarContact> contacts) {
  final q = _nameWords(name);
  if (q.isEmpty) return const [];
  final withWords = [for (final c in contacts) (c, _nameWords(c.name))];

  List<UdhaarContact> pick(bool Function(List<String> words) test) => [
    for (final (c, words) in withWords)
      if (words.isNotEmpty && test(words)) c,
  ];

  final exact = pick((w) => w.join(' ') == q.join(' '));
  if (exact.isNotEmpty) return exact;
  final all = pick((w) => q.every(w.contains));
  if (all.isNotEmpty) return all;
  final prefix = pick((w) => q.every((t) => t.length >= 2 && w.any((x) => x.startsWith(t))));
  if (prefix.isNotEmpty) return prefix;
  return pick((w) => q.every((t) => t.length >= 4 && w.any((x) => x.length >= 3 && _distance(t, x) <= 1)));
}
