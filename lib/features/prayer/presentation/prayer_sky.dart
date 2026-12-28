import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/look.dart' show minuteOfDay;
import '../../../app/router.dart';
import '../../../core/sky/day_line.dart';
import '../../../core/sky/sky_top.dart';
import '../../../core/utils/text_format.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/entities/prayer_name.dart';
import '../domain/entities/streaks.dart' show dateKey;
import 'l10n_helpers.dart';
import 'providers/prayer_providers.dart';
import 'providers/tracker_providers.dart';

/// Ticks or un-ticks [prayer] for today. When a photo is needed first, the camera
/// screen opens instead.
Future<void> togglePrayer(BuildContext context, WidgetRef ref, PrayerName prayer, {required bool done}) async {
  final date = ref.read(todayDateProvider);
  final router = GoRouter.maybeOf(context);
  final result = await ref.read(prayerActionsProvider).setDone(date, prayer, done: done);
  if (result == TickResult.needsProof) {
    router?.push('${Routes.verify}?prayer=${prayer.name}&date=${dateKey(date)}');
  }
}

/// Today's prayers as arches, and the name and time under each. Tapping an arch ticks
/// that prayer.
({ArchesScene scene, List<SkyLabel> labels}) prayerSky(BuildContext context, WidgetRef ref) {
  final l10n = AppLocalizations.of(context);
  final locale = Localizations.localeOf(context);
  final zone = ref.watch(currentSettingsProvider.select((s) => s.timezoneId));
  final today = ref.watch(todayTimesProvider);
  final prayed = ref.watch(prayedTodayProvider).value ?? const <PrayerName>{};
  // Two minutes move the light by about one pixel.
  final minute = ref.watch(nowTickProvider.select((now) => minuteOfDay(now, zone) ~/ 2 * 2.0));
  // A prayer can have no time in the far north on some days.
  final prayers = [
    for (final p in PrayerName.obligatory)
      if (today.times[p] != null) p,
  ];
  final starts = <double>[];
  for (final p in prayers) {
    final at = minuteOfDay(today.times[p]!, zone);
    // Isha can fall after midnight.
    starts.add(starts.isNotEmpty && at < starts.last ? at + 1440 : at);
  }
  return (
    scene: ArchesScene(
      done: [for (final p in prayers) prayed.contains(p)],
      along: walk(minute, starts),
    ),
    labels: [
      for (final p in prayers)
        if (prayerLabel(l10n, p, jumma: today.isFriday) case final name)
          SkyLabel(
            name,
            withoutAmPm(formatClock(today.times[p]!, zone, locale)),
            () => togglePrayer(context, ref, p, done: !prayed.contains(p)),
            l10n.markPrayed(name),
          ),
    ],
  );
}
