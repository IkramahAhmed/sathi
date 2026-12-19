import '../../../core/storage/app_database.dart';
import '../../khata/domain/quick_add.dart';
import 'ledger_phrase.dart';

/// What a line typed in Quick Add (or shared into Saathi) turns into.
abstract class QuickResolution {
  const QuickResolution();
}

/// A lending or borrowing sentence. [matches] are the contacts it could mean: none when the
/// person is new, one when it is clear, several when the user has to choose.
class LedgerResolution extends QuickResolution {
  const LedgerResolution(this.phrase, this.matches);
  final LedgerPhrase phrase;
  final List<UdhaarContact> matches;

  bool get isNewPerson => matches.isEmpty;
  bool get needsChoice => matches.length > 1;
  UdhaarContact? get only => matches.length == 1 ? matches.first : null;
}

/// An ordinary expense or income.
class ExpenseResolution extends QuickResolution {
  const ExpenseResolution(this.entry);
  final QuickEntry entry;
}

/// Decides what [text] means. A lending sentence wins when it uses a loan word ("lent",
/// "udhaar", "diye") or names someone who is already a contact; anything else with an
/// amount is an expense. Null when there is no amount at all.
///
/// [contacts] must not include private-vault contacts, so they can never be matched.
QuickResolution? resolveQuickText(
  String text, {
  List<UdhaarContact> contacts = const [],
  List<({String key, String name})> custom = const [],
}) {
  final phrase = parseLedgerPhrase(text);
  if (phrase != null) {
    final matches = matchContacts(phrase.name, contacts);
    if (phrase.strong || matches.isNotEmpty) return LedgerResolution(phrase, matches);
  }
  final entry = parseQuickAdd(text, custom: custom);
  return entry == null ? null : ExpenseResolution(entry);
}
