import '../../l10n/app_localizations.dart';
import 'day_line.dart';
import 'sky_top.dart';

/// The "Show me" examples. The names and numbers are made up, on purpose, so nobody
/// takes them for their own data.
abstract final class SkyExamples {
  static List<String> _three(String joined) => joined.split(',');

  static SkyExample prayer(AppLocalizations l10n) {
    final names = [l10n.prayerFajr, l10n.prayerDhuhr, l10n.prayerAsr, l10n.prayerMaghrib, l10n.prayerIsha];
    List<SkyLabel> labels(int done) => [
      for (final (i, name) in names.indexed) SkyLabel(name, i < done ? l10n.classesPrayed : ''),
    ];
    ArchesScene scene(int done) => ArchesScene(done: [for (var i = 0; i < 5; i++) i < done], along: 0.5);
    return SkyExample(
      before: scene(2),
      after: scene(3),
      labels: labels(2),
      labelsAfter: labels(3),
      note: '${l10n.prayerAsr}: ${l10n.classesPrayed}',
      slot: 2,
    );
  }

  static SkyExample khata(AppLocalizations l10n) {
    final [home, food, travel] = _three(l10n.exMoney);
    return SkyExample(
      before: const TowersScene([3000, 1200, 500]),
      after: const TowersScene([3000, 3400, 500]),
      labels: [SkyLabel(home, '3,000'), SkyLabel(food, '1,200'), SkyLabel(travel, '500')],
      labelsAfter: [SkyLabel(home, '3,000'), SkyLabel(food, '3,400'), SkyLabel(travel, '500')],
      note: '$food +2,200',
      slot: 1,
    );
  }

  static SkyExample udhaar(AppLocalizations l10n) {
    final [a, b, c] = _three(l10n.exPeople);
    List<SkyLabel> labels(String first) => [
      SkyLabel(a, first),
      SkyLabel(b, l10n.udhaarGive('700')),
      SkyLabel(c, l10n.udhaarGet('300')),
    ];
    return SkyExample(
      before: const BoatsScene([Boat(1200, toMe: false), Boat(700, toMe: false), Boat(300, toMe: true)]),
      after: const BoatsScene([Boat(0, toMe: false), Boat(700, toMe: false), Boat(300, toMe: true)]),
      labels: labels(l10n.udhaarGive('1,200')),
      labelsAfter: labels(l10n.skySettled),
      note: '$a: ${l10n.skySettled}',
      slot: 0,
    );
  }

  static SkyExample tasks(AppLocalizations l10n) {
    final names = _three(l10n.exTasks);
    List<SkyLabel> labels(int done) => [
      for (final (i, name) in names.indexed) SkyLabel(name, i < done ? l10n.done : l10n.taskWaiting),
    ];
    return SkyExample(
      before: const KitesScene([false, false, false]),
      after: const KitesScene([true, false, false]),
      labels: labels(0),
      labelsAfter: labels(1),
      note: '${names.first}: ${l10n.done}',
      slot: 0,
    );
  }

  static SkyExample news(AppLocalizations l10n) {
    final names = _three(l10n.exNews);
    List<SkyLabel> labels(int read) => [
      for (final (i, name) in names.indexed) SkyLabel(name, i < read ? l10n.newsRead : l10n.newsNew),
    ];
    return SkyExample(
      before: const BirdsScene([false, false, false]),
      after: const BirdsScene([true, false, false]),
      labels: labels(0),
      labelsAfter: labels(1),
      note: '${names.first}: ${l10n.newsRead}',
      slot: 0,
    );
  }

  static SkyExample classes(AppLocalizations l10n) {
    final [a, b, c] = _three(l10n.exClasses);
    final labels = [SkyLabel(a, '9:00'), SkyLabel(b, '11:00'), SkyLabel(c, '2:00')];
    return SkyExample(
      before: const PathScene(stops: 3, along: 0.1),
      after: const PathScene(stops: 3, along: 0.47),
      labels: labels,
      labelsAfter: labels,
      note: '10:50',
      slot: 1,
    );
  }

  static SkyExample goals(AppLocalizations l10n) {
    final [a, b, c] = _three(l10n.exGoals);
    List<SkyLabel> labels(String first) => [SkyLabel(a, first), SkyLabel(b, '20%'), SkyLabel(c, '35%')];
    return SkyExample(
      before: const PeaksScene([0.4, 0.2, 0.35]),
      after: const PeaksScene([0.85, 0.2, 0.35]),
      labels: labels('40%'),
      labelsAfter: labels('85%'),
      note: '$a: 85%',
      slot: 0,
    );
  }

  static SkyExample roza(AppLocalizations l10n) => SkyExample(
    before: const MoonScene(0.3),
    after: const MoonScene(0.7),
    labels: const [],
    labelsAfter: const [],
    note: '9 / 30 → 21 / 30',
    slot: 0,
  );
}
