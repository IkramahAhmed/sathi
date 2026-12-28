import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/sky/sky_top.dart';
import '../l10n_helpers.dart';
import '../providers/prayer_providers.dart';

/// The time left until the next prayer, counting down every second. It is on its own so
/// that nothing else is drawn again each second.
class NextPrayerClock extends ConsumerWidget {
  const NextPrayerClock({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final next = ref.watch(nextPrayerProvider);
    final now = ref.watch(nowTickProvider);
    if (next == null) return const SizedBox.shrink();
    return RepaintBoundary(
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: BigFigure.of(shortClock(next.at.difference(now)), key: const ValueKey('next-prayer-clock')),
      ),
    );
  }
}
