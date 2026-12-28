import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../core/notifications/morning_reminder.dart';
import '../../../core/widgets/morning_reminder_sheet.dart';
import '../domain/all_terms.dart';
import '../domain/devops_terms.dart';
import '../domain/learning.dart';
import '../domain/term.dart';

/// The subjects to learn. Each has its own progress, points and morning notification.
enum TermTrack {
  ai('AI', 'ai_terms', MorningReminder.term, allTerms),
  devops('DevOps', 'devops_terms', MorningReminder.devopsTerm, devopsTerms);

  const TermTrack(this.label, this._key, this.reminder, this.terms);

  final String label;
  final String _key;
  final MorningReminder reminder;
  final List<Term> terms;

  /// The morning notification with the next term and its meaning. English, like the
  /// terms. Null when every term is learned.
  ReminderText? reminderText(Learning learning) {
    final term = learning.upcoming(terms);
    return term == null ? null : (title: '$label term: ${term.name}', body: term.meaning);
  }
}

/// Points and progress. Kept in the preferences, which the app's backup includes.
final learningProvider = NotifierProvider.family<LearningNotifier, Learning, TermTrack>(LearningNotifier.new);

class LearningNotifier extends Notifier<Learning> {
  LearningNotifier(this.track);

  final TermTrack track;

  @override
  Learning build() {
    final saved = ref.watch(sharedPreferencesProvider).getString(track._key);
    if (saved == null) return const Learning();
    try {
      return Learning.fromJson(jsonDecode(saved) as Map<String, dynamic>);
    } on Object {
      return const Learning();
    }
  }

  Future<void> answered(Term term, {required bool firstTry}) async {
    state = state.answered(term, ref.read(clockProvider)(), firstTry: firstTry);
    final prefs = ref.read(sharedPreferencesProvider);
    final apply = ref.read(applyMorningReminderProvider);
    final text = track.reminderText(state);
    await prefs.setString(track._key, jsonEncode(state));
    // The waiting notification still has the term that was just learned.
    await apply(prefs, track.reminder, text);
  }
}
