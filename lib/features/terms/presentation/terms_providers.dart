import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../domain/learning.dart';
import '../domain/term.dart';

const _key = 'ai_terms';

/// Points and progress. Kept in the preferences, which the app's backup includes.
final learningProvider = NotifierProvider<LearningNotifier, Learning>(LearningNotifier.new);

class LearningNotifier extends Notifier<Learning> {
  @override
  Learning build() {
    final saved = ref.watch(sharedPreferencesProvider).getString(_key);
    if (saved == null) return const Learning();
    try {
      return Learning.fromJson(jsonDecode(saved) as Map<String, dynamic>);
    } on Object {
      return const Learning();
    }
  }

  Future<void> answered(Term term, {required bool firstTry}) async {
    state = state.answered(term, ref.read(clockProvider)(), firstTry: firstTry);
    await ref.read(sharedPreferencesProvider).setString(_key, jsonEncode(state));
  }
}
