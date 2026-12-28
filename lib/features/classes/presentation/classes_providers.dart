import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../prayer/presentation/providers/reschedule_controller.dart';
import '../data/class_reminders.dart';
import '../domain/class_plan.dart';

final classPlanProvider = NotifierProvider<ClassPlanNotifier, ClassPlan>(ClassPlanNotifier.new);

class ClassPlanNotifier extends Notifier<ClassPlan> {
  @override
  ClassPlan build() => ClassPlan.decode(ref.watch(sharedPreferencesProvider).getString(classPlanKey));

  /// Saves [plan] and plans the reminders again, so the morning warning matches.
  Future<void> save(ClassPlan plan) async {
    state = plan;
    await ref.read(sharedPreferencesProvider).setString(classPlanKey, plan.encode());
    unawaited(ref.read(rescheduleControllerProvider.notifier).reschedule());
  }

  Future<void> addAll(Iterable<ClassSlot> slots) => save(state.copyWith(classes: [...state.classes, ...slots]));

  Future<void> replace(ClassSlot old, Iterable<ClassSlot> slots) => save(
    state.copyWith(
      classes: [
        for (final c in state.classes)
          if (c.id != old.id) c,
        ...slots,
      ],
    ),
  );
}
