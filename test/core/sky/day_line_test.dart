import 'package:flutter_test/flutter_test.dart';
import 'package:saathi/core/sky/day_line.dart';
import 'package:saathi/core/sky/sky.dart';

Sky _at(double minute, {double isha = 1200}) =>
    Sky.at(minute, fajr: 350, sunrise: 430, dhuhr: 750, asr: 970, maghrib: 1070, isha: isha);

void main() {
  group('Sky.at', () {
    test('is dark at midnight, bright at noon and dark again at night', () {
      expect(_at(0).isDark, isTrue);
      expect(_at(780).isDark, isFalse);
      expect(_at(780).top, Sky.noon.top);
      expect(_at(1430).top, Sky.midnight.top);
    });

    test('never jumps, also when Isha is after midnight or the times are out of order', () {
      final skies = <Sky Function(double)>[
        _at,
        (m) => _at(m, isha: 20),
        (m) => Sky.at(m, fajr: 100, sunrise: 90, dhuhr: 80, asr: 300, maghrib: 200, isha: 210),
      ];
      for (final sky in skies) {
        for (var m = 0.0; m < 1439; m++) {
          final a = sky(m);
          final b = sky(m + 1);
          expect((a.night - b.night).abs(), lessThan(1.01));
          expect(a.night, inInclusiveRange(0, 1));
        }
      }
    });
  });

  group('DayLine', () {
    final scenes = <DayScene>[
      const FlatScene(),
      const ArchesScene(done: [true, false, true, false, false], along: 0.3),
      const TowersScene([500, 20, 0]),
      const BoatsScene([Boat(100, toMe: true), Boat(0, toMe: false)]),
      const KitesScene([true, false]),
      const BirdsScene([true, false, false, false, false, false]),
      const PathScene(stops: 0, along: 0.5),
      const PathScene(stops: 9, along: 1),
      const PeaksScene([0, 0.5, 1]),
      const WavesScene([0, 0, 3, 40, 1, 0, 2]),
      const MoonScene(0),
      const MoonScene(1),
      const KitesScene([]),
      const TowersScene([]),
      const BoatsScene([]),
      const BirdsScene([]),
      const PeaksScene([]),
    ];

    test('every scene, also an empty one, is a full line with real numbers', () {
      for (final scene in scenes) {
        for (final width in [320.0, 412.0, 900.0]) {
          final line = DayLine.of(scene, width);
          final all = [...line.x, ...line.y, line.lightX, line.lightY];
          expect(all.every((v) => v.isFinite), isTrue, reason: '$scene at $width');
          expect(line.y.every((v) => v > -30 && v < 130), isTrue, reason: '$scene at $width');
        }
      }
    });

    test('a done prayer is gold and the others are white', () {
      final line = DayLine.of(const ArchesScene(done: [true, false, false, false, false], along: 0.3), 400);
      expect(line.gold[DayLine.points ~/ 10], 1);
      expect(line.gold[DayLine.points ~/ 2], 0);
    });

    test('half way between two scenes is half way', () {
      final a = DayLine.of(const FlatScene(), 400);
      final b = DayLine.of(const TowersScene([1, 2]), 400);
      final mid = a.copy()..mix(a, b, 0.5);
      expect(mid.y[100], closeTo((a.y[100] + b.y[100]) / 2, 0.001));
    });

    test('the same data is the same scene, so nothing moves again', () {
      expect(const ArchesScene(done: [true, false], along: 0.3), ArchesScene(done: [true, false].toList(), along: 0.3));
      expect(const ArchesScene(done: [true, false], along: 0.3) == const ArchesScene(done: [true, true], along: 0.3), isFalse);
    });
  });

  test('the light walks from one moment to the next', () {
    const times = [600.0, 700.0];
    expect(walk(0, times), 0);
    expect(walk(600, times), 0.25);
    expect(walk(650, times), 0.5);
    expect(walk(700, times), 0.75);
    expect(walk(1400, times), 1);
    expect(walk(5, const []), 0);
    expect(walk(600, const [600, 600]).isFinite, isTrue);
  });

  group('the names under the shapes', () {
    const done = SkyMark.done, next = SkyMark.next, later = SkyMark.later;
    List<SkyMark> marks(DayScene s) => [for (var i = 0; i < s.count; i++) s.mark(i)];

    test('prayers: gold when prayed, bold for the coming one, soft for the rest', () {
      expect(marks(const ArchesScene(done: [true, false, false, false, false], along: 0.42)), [done, later, next, later, later]);
      // Ticked early, and after the last prayer of the day.
      expect(marks(const ArchesScene(done: [true, true, true, false, false], along: 0.42)), [done, done, done, later, later]);
      expect(marks(const ArchesScene(done: [false, false, false, false, false], along: 1)), everyElement(later));
    });

    test('other screens', () {
      expect(marks(const KitesScene([true, false, false])), [done, next, later]);
      expect(marks(const BirdsScene([true, true])), [done, done]);
      expect(marks(const BoatsScene([Boat(0, toMe: true), Boat(5, toMe: true), Boat(9, toMe: false)])), [done, next, later]);
      expect(marks(const TowersScene([3, 9, 1])), [later, next, later]);
      expect(marks(const PeaksScene([1, 0.2, 0.6])), [done, later, next]);
      expect(marks(const PathScene(stops: 3, along: 0.4)), [done, next, later]);
      expect(marks(const WavesScene([1, 2])), [later, next]);
      expect(marks(const TowersScene([])), [later]);
    });
  });
}
