import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../domain/work_week.dart';

const _shiftsKey = 'visa_shifts';

/// Every saved shift. Kept in the preferences, which the app's backup includes.
final shiftsProvider = NotifierProvider<ShiftsNotifier, List<Shift>>(ShiftsNotifier.new);

class ShiftsNotifier extends Notifier<List<Shift>> {
  @override
  List<Shift> build() {
    final saved = ref.watch(sharedPreferencesProvider).getString(_shiftsKey);
    if (saved == null) return const [];
    try {
      return [for (final raw in jsonDecode(saved) as List<dynamic>) ?Shift.fromJson(raw)];
    } on Object {
      return const [];
    }
  }

  Future<void> add(Shift shift) => _save([...state, shift]);

  Future<void> remove(String id) => _save([
    for (final s in state)
      if (s.id != id) s,
  ]);

  Future<void> _save(List<Shift> shifts) async {
    state = shifts;
    await ref.read(sharedPreferencesProvider).setString(_shiftsKey, jsonEncode(shifts));
  }
}
