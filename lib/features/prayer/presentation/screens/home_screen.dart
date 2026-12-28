import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../../core/sky/examples.dart';
import '../../../stars/stars.dart';
import '../../domain/entities/prayer_name.dart';
import '../../domain/entities/jamaat.dart';
import '../../domain/entities/prayer_settings.dart';
import '../../domain/entities/prayer_times_day.dart';
import '../../../../l10n/app_localizations.dart';
import '../l10n_helpers.dart';
import '../providers/prayer_providers.dart';
import '../providers/settings_controller.dart';
import '../prayer_sky.dart';
import '../widgets/next_prayer_countdown.dart';
import '../widgets/prayer_row.dart';
import '../widgets/ramadan_banner.dart';
import '../widgets/status_banners.dart';
import '../widgets/location_feedback.dart';
import '../widgets/missed_days_card.dart';
import '../widgets/tasbeeh_counter.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../../../core/widgets/grouped_list.dart';
import '../../../../core/widgets/large_title_page.dart';

/// Home: dates, the next-prayer countdown and the five prayer rows.
class HomeScreen extends ConsumerWidget {
  const HomeScreen({this.highlight, super.key});

  /// A prayer to emphasise, set when the screen is opened from a notification.
  final PrayerName? highlight;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final locale = Localizations.localeOf(context);
    final settings = ref.watch(currentSettingsProvider);
    final today = ref.watch(todayTimesProvider);
    final tomorrow = ref.watch(tomorrowTimesProvider);
    // Only the countdown card needs the clock every second. The rest of the page
    // follows it by the minute, so it is not rebuilt 60 times a minute.
    final now = ref.watch(
      nowTickProvider.select((n) => DateTime(n.year, n.month, n.day, n.hour, n.minute)),
    );
    final next = ref.watch(nextPrayerProvider);
    final prayed = ref.watch(prayedTodayProvider).value ?? const <PrayerName>{};
    final hijri = ref.watch(hijriTodayProvider);
    final inRamadan = ref.watch(isRamadanProvider);
    final text = Theme.of(context).textTheme;

    final isFriday = today.isFriday;
    final sunrise = today.times[PrayerName.sunrise];

    final rows = <Widget>[
      for (final prayer in PrayerName.obligatory)
        // Prayer time can be null at extreme latitudes (polar day/night).
        if (today.times[prayer] case final prayerTime?)
          _row(context, ref, prayer, prayerTime, today, next, prayed, now, inRamadan, isFriday, settings, l10n, locale),
    ];

    final sky = prayerSky(context, ref);

    return LargeTitlePage(
      title: settings.cityName,
      titleKey: const ValueKey('city-title'),
      top: SkyTop(
        figure: next == null ? BigFigure.of(l10n.prayerTimesTitle) : const NextPrayerClock(),
        sentence: Text(
          next == null
              ? ''
              : l10n.skyUntil(
                  prayerLabel(l10n, next.prayer, jumma: next.isJumma),
                  formatClock(next.at, settings.timezoneId, locale),
                ),
          key: const ValueKey('next-prayer-text'),
        ),
        scene: sky.scene,
        labels: sky.labels,
        stars: ref.watch(todayStarsProvider),
        rule: l10n.rulePrayer,
        example: SkyExamples.prayer(l10n),
      ),
      trailing: IosBarButton(
        icon: CupertinoIcons.location,
        tooltip: l10n.locationRefresh,
        onPressed: () => _refreshLocation(context, ref),
      ),
      children: [
        const StatusBanners(),
        if (inRamadan) ...[
          RamadanBanner(
            today: today,
            tomorrow: tomorrow,
            now: now,
            timezoneId: settings.timezoneId,
          ),
          const SizedBox(height: Space.xs),
        ],
        GroupedSection(children: rows),
        const SizedBox(height: Space.l),
        Text(
          l10n.hijriDate(hijri.hDay, hijri.longMonthName, hijri.hYear),
          key: const ValueKey('hijri-date'),
          style: text.titleLarge,
        ),
        const SizedBox(height: Space.xs),
        Text(
          DateFormat.yMMMMEEEEd(dateLocale(locale)).format(today.date),
          key: const ValueKey('gregorian-date'),
          style: text.bodyMedium?.copyWith(color: AppTokens.of(context).secondaryLabel),
        ),
        if (sunrise != null) ...[
          const SizedBox(height: Space.xs),
          Text(
            l10n.sunriseAt(formatClock(sunrise, settings.timezoneId, locale)),
            key: const ValueKey('sunrise-text'),
            style: text.bodyMedium?.copyWith(color: AppTokens.of(context).secondaryLabel),
          ),
        ],
        const SizedBox(height: Space.m),
        const MissedDaysCard(),
        GroupedSection(
          children: [
            GroupedRow(
              key: const ValueKey('tasbeeh-row'),
              label: l10n.tasbeehTitle,
              onTap: () => TasbeehCounter.show(context),
            ),
          ],
        ),
      ],
    );
  }

  Widget _row(
    BuildContext context,
    WidgetRef ref,
    PrayerName prayer,
    DateTime prayerTime,
    PrayerTimesDay today,
    UpcomingPrayer? next,
    Set<PrayerName> prayed,
    DateTime now,
    bool inRamadan,
    bool isFriday,
    PrayerSettings settings,
    AppLocalizations l10n,
    Locale locale,
  ) {
    final ramadanSuffix = inRamadan
        ? (prayer == PrayerName.fajr
            ? l10n.ramadanSehriEndsSuffix
            : prayer == PrayerName.maghrib
                ? l10n.ramadanIftarSuffix
                : null)
        : null;
    final label = prayerLabel(l10n, prayer, jumma: isFriday);
    return PrayerRow(
      key: ValueKey('prayer-row-${prayer.name}'),
      prayer: prayer,
      name: ramadanSuffix != null ? '$label$ramadanSuffix' : label,
      time: formatClock(prayerTime, settings.timezoneId, locale),
      azanEnabled: settings.azanFor(prayer),
      prayed: prayed.contains(prayer),
      isNext: next != null && next.prayer == prayer && next.date == today.date,
      isHighlighted: highlight == prayer,
      isPast: prayerTime.isBefore(now),
      jamaatText: _jamaatText(l10n, settings, today, prayer, locale),
      onToggleAzan: (enabled) =>
          ref.read(settingsControllerProvider.notifier).setAzanEnabled(prayer, enabled: enabled),
      onTogglePrayed: (done) => togglePrayer(context, ref, prayer, done: done),
    );
  }

  Future<void> _refreshLocation(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final result = await ref.read(settingsControllerProvider.notifier).useCurrentLocation();
    if (result.isSuccess) {
      messenger.showSnackBar(
        SnackBar(content: Text(result.when(success: (fix) => l10n.locationUpdated(fix.cityName), failure: (_) => ''))),
      );
    } else {
      await showLocationFailure(ref, messenger, l10n);
    }
  }
}

/// "Jama'at 1:20 PM", or null when the mosque time is not set for [prayer].
String? _jamaatText(
  AppLocalizations l10n,
  PrayerSettings settings,
  PrayerTimesDay day,
  PrayerName prayer,
  Locale locale,
) {
  final at = jamaatTime(
    prayer: prayer,
    day: day,
    settings: settings.jamaat,
    timezoneId: settings.timezoneId,
  );
  return at == null ? null : l10n.jamaatAt(formatClock(at, settings.timezoneId, locale));
}
