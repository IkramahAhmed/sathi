import 'package:flutter/material.dart' show ThemeData;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/sky/sky.dart';
import '../core/utils/tz_utils.dart';
import '../features/prayer/domain/entities/prayer_name.dart';
import '../features/prayer/presentation/providers/prayer_providers.dart';
import 'providers.dart';
import 'theme.dart';

/// How the page under the sky looks.
enum AppLook {
  /// White by day and dark after sunset, together with the sky.
  auto,
  morning,
  night,
}

const _lookKey = 'app_look';

final lookProvider = NotifierProvider<LookNotifier, AppLook>(LookNotifier.new);

class LookNotifier extends Notifier<AppLook> {
  @override
  AppLook build() {
    final saved = ref.watch(sharedPreferencesProvider).getString(_lookKey);
    return AppLook.values.where((l) => l.name == saved).firstOrNull ?? AppLook.auto;
  }

  Future<void> choose(AppLook look) async {
    state = look;
    await ref.read(sharedPreferencesProvider).setString(_lookKey, look.name);
  }
}

/// Minutes since midnight on the clock of the user's city.
double minuteOfDay(DateTime instant, String timezoneId) {
  final at = toZoned(instant, timezoneId);
  return at.hour * 60 + at.minute + at.second / 60;
}

/// The sky right now. It moves in steps of three minutes: too slow to see a jump, and
/// the app is not redrawn more often than needed.
final skyProvider = Provider<Sky>((ref) {
  final zone = ref.watch(currentSettingsProvider.select((s) => s.timezoneId));
  final step = ref.watch(nowTickProvider.select((now) => minuteOfDay(now, zone) ~/ 3));
  final times = ref.watch(todayTimesProvider).times;
  // Near the poles a prayer time can be missing; those moments get an ordinary day.
  double at(PrayerName p, double usual) => times[p] == null ? usual : minuteOfDay(times[p]!, zone);
  return Sky.at(
    step * 3,
    fajr: at(PrayerName.fajr, 300),
    sunrise: at(PrayerName.sunrise, 390),
    dhuhr: at(PrayerName.dhuhr, 750),
    asr: at(PrayerName.asr, 960),
    maghrib: at(PrayerName.maghrib, 1110),
    isha: at(PrayerName.isha, 1200),
  );
});

final themeProvider = Provider<ThemeData>((ref) {
  final sky = ref.watch(skyProvider);
  final look = ref.watch(lookProvider);
  return AppTheme.forSky(sky, dark: look == AppLook.night || (look == AppLook.auto && sky.isDark));
});
