import 'dart:math' as math;
import 'dart:typed_data';

/// One white line draws every screen: arches for prayers, towers for spending,
/// boats for lending, kites for tasks and so on. Because each picture is the same
/// number of points on one line, any picture can bend into any other.
///
/// All of this is plain arithmetic with no Flutter in it, so it is easy to test.
class DayLine {
  DayLine._(this.x, this.y, this.gold, this.lightX, this.lightY);

  static const int points = 420;

  /// Across the screen, in pixels.
  final Float64List x;

  /// Pixels above the ground.
  final Float64List y;

  /// 1 where the line is gold (done), 0 where it is white.
  final Float64List gold;

  /// Where the small light is: it goes ahead and shows what is next.
  double lightX;
  double lightY;

  DayLine copy() =>
      DayLine._(Float64List.fromList(x), Float64List.fromList(y), Float64List.fromList(gold), lightX, lightY);

  /// Sets this line to the mix of [a] and [b].
  void mix(DayLine a, DayLine b, double t) {
    for (var i = 0; i < points; i++) {
      x[i] = a.x[i] + (b.x[i] - a.x[i]) * t;
      y[i] = a.y[i] + (b.y[i] - a.y[i]) * t;
      gold[i] = a.gold[i] + (b.gold[i] - a.gold[i]) * t;
    }
    lightX = a.lightX + (b.lightX - a.lightX) * t;
    lightY = a.lightY + (b.lightY - a.lightY) * t;
  }

  /// Draws [scene] as one line [width] pixels wide.
  factory DayLine.of(DayScene scene, double width) {
    final line = DayLine._(Float64List(points), Float64List(points), Float64List(points), 0, 0);
    final n = scene.count;
    final slot = width * 0.9 / n;
    for (var i = 0; i < n; i++) {
      final pen = _Pen(slotCentre(i, n, width));
      pen.at(i == 0 ? -slot / 2 - width * 0.08 : -slot / 2, 0);
      scene.draw(pen, i, slot);
      pen.to(i == n - 1 ? slot / 2 + width * 0.08 : slot / 2, 0);
      final from = points * i ~/ n;
      final to = points * (i + 1) ~/ n;
      pen.spread(line, from, to);
      final sweep = scene.sweep(i);
      if (sweep != null) {
        for (var j = from; j < to; j++) {
          line.gold[j] = sweep > 0 && (j - from) / (to - from - 1) <= sweep ? 1 : 0;
        }
      }
    }
    final along = scene.goldAlong;
    if (along != null) {
      for (var j = 0; j < points; j++) {
        line.gold[j] = j <= along * points ? 1 : 0;
      }
    }
    scene.placeLight(line, n, width);
    return line;
  }

  static double slotCentre(int i, int n, double width) => width * (0.05 + 0.9 / n * (i + 0.5));

  /// Puts the light just above the highest point of slot [i].
  void _lightAbove(int i, int n, double width) {
    var top = 0.0;
    for (var j = points * i ~/ n; j < points * (i + 1) ~/ n; j++) {
      top = math.max(top, y[j]);
    }
    lightX = slotCentre(i, n, width);
    lightY = top + 16;
  }

  void _lightOn(double along) {
    final i = (along * points).floor().clamp(0, points - 1);
    lightX = x[i];
    lightY = y[i];
  }

  void _lightAtEnd(double width) {
    lightX = width * 0.95;
    lightY = 15;
  }

  /// Puts the light where the gold of slot [i] ends.
  void _lightOnGold(int i, int n) {
    final from = points * i ~/ n;
    var last = from;
    for (var j = from; j < points * (i + 1) ~/ n; j++) {
      if (gold[j] > 0.5) last = j;
    }
    lightX = x[last];
    lightY = y[last];
  }
}

/// Draws without lifting. x is measured from the middle of the slot, y up from the ground.
class _Pen {
  _Pen(this.centre);

  final double centre;
  final List<double> _px = [];
  final List<double> _py = [];
  final List<double> _pg = [];
  double _x = 0;
  double _y = 0;
  double ink = 0;

  void _put(double a, double b) {
    _px.add(centre + a);
    _py.add(b);
    _pg.add(ink);
  }

  void at(double a, double b) {
    _x = a;
    _y = b;
    _put(a, b);
  }

  void to(double a, double b) {
    for (var i = 1; i <= 12; i++) {
      _put(_x + (a - _x) * i / 12, _y + (b - _y) * i / 12);
    }
    _x = a;
    _y = b;
  }

  void curve(double p, double q, double u, double v, double a, double b) {
    for (var i = 1; i <= 18; i++) {
      final k = i / 18;
      final m = 1 - k;
      _put(
        m * m * m * _x + 3 * m * m * k * p + 3 * m * k * k * u + k * k * k * a,
        m * m * m * _y + 3 * m * m * k * q + 3 * m * k * k * v + k * k * k * b,
      );
    }
    _x = a;
    _y = b;
  }

  /// A full circle standing on the ground; [part] of it is gold.
  void ring(double radius, [double? part]) {
    final before = ink;
    for (var i = 1; i <= 60; i++) {
      final w = i / 60 * math.pi * 2;
      if (part != null) ink = i / 60 <= part ? 1 : 0;
      _put(math.sin(w) * radius, radius - math.cos(w) * radius);
    }
    ink = before;
  }

  /// Writes the drawing into [line] as evenly spaced points.
  void spread(DayLine line, int from, int to) {
    final length = List<double>.filled(_px.length, 0);
    for (var i = 1; i < _px.length; i++) {
      final dx = _px[i] - _px[i - 1];
      final dy = _py[i] - _py[i - 1];
      length[i] = length[i - 1] + math.sqrt(dx * dx + dy * dy);
    }
    var j = 0;
    final count = to - from;
    for (var i = 0; i < count; i++) {
      final s = length.last * i / (count - 1);
      while (j < length.length - 2 && length[j + 1] < s) {
        j++;
      }
      final gap = length[j + 1] - length[j];
      final k = gap == 0 ? 0.0 : ((s - length[j]) / gap).clamp(0.0, 1.0);
      line.x[from + i] = _px[j] + (_px[j + 1] - _px[j]) * k;
      line.y[from + i] = _py[j] + (_py[j + 1] - _py[j]) * k;
      line.gold[from + i] = _pg[k < 0.5 ? j : j + 1];
    }
  }
}

/// How far along the line a moment is, for scenes that follow the clock.
/// The light is at the middle of slot i exactly at [times] i.
double walk(double now, List<double> times, {double before = 90, double after = 90}) {
  if (times.isEmpty) return 0;
  final n = times.length;
  final stops = <(double, double)>[
    (times.first - before, 0),
    for (var i = 0; i < n; i++) (times[i], (i + 0.5) / n),
    (times.last + after, 1),
  ];
  if (now <= stops.first.$1) return 0;
  for (var i = 1; i < stops.length; i++) {
    final (a, from) = stops[i - 1];
    final (b, to) = stops[i];
    if (now < b) return b <= a ? to : from + (to - from) * (now - a) / (b - a);
  }
  return 1;
}

/// What the name under a shape says without words: gold is done, bold is where the
/// light is, and soft is later.
enum SkyMark { done, next, later }

/// What the line draws. Scenes compare by [key], so a screen that rebuilds with the
/// same data does not start a new movement.
sealed class DayScene {
  const DayScene();

  int get count;
  Object get key;

  /// Fills the shapes with a soft gold light where the line is gold.
  bool get glows => false;

  /// How the name under slot [i] looks.
  SkyMark mark(int i) => SkyMark.later;

  /// Part of slot [i] that is gold, or null when the pen chose the colours itself.
  double? sweep(int i) => null;

  /// Gold from the left edge to this share of the whole line.
  double? get goldAlong => null;

  void draw(_Pen p, int i, double slot);

  void placeLight(DayLine line, int n, double width);

  @override
  bool operator ==(Object other) => other is DayScene && other.runtimeType == runtimeType && other.key == key;

  @override
  int get hashCode => Object.hash(runtimeType, key);
}

/// A calm straight line, for screens that are not about counting anything.
class FlatScene extends DayScene {
  const FlatScene([this.light = 0.5]);

  /// Where the light stands, from 0 (start) to 1 (end).
  final double light;

  @override
  int get count => 1;
  @override
  Object get key => light;
  @override
  void draw(_Pen p, int i, double slot) => p.to(0, 0);
  @override
  void placeLight(DayLine line, int n, double width) => line._lightOn(0.08 + light * 0.84);
}

/// The five prayers. An arch turns gold when that prayer is done, and the light
/// walks past them with the day.
class ArchesScene extends DayScene {
  const ArchesScene({required this.done, required this.along});

  final List<bool> done;

  /// See [walk].
  final double along;

  static const _heights = [60.0, 74.0, 98.0, 74.0, 60.0];
  static const _widths = [21.0, 23.0, 27.0, 23.0, 21.0];

  @override
  int get count => done.length;
  @override
  Object get key => '${done.join()}${along.toStringAsFixed(3)}';
  @override
  bool get glows => true;
  @override
  double? sweep(int i) => done[i] ? 1 : 0;
  @override
  SkyMark mark(int i) {
    if (done[i]) return SkyMark.done;
    // The first prayer the light has not reached yet.
    final ahead = (along * count - 0.5).ceil();
    return i == ahead ? SkyMark.next : SkyMark.later;
  }
  @override
  void draw(_Pen p, int i, double slot) {
    final h = _heights[i % 5];
    final w = _widths[i % 5];
    p
      ..to(-w, 0)
      ..to(-w, h * 0.5)
      ..curve(-w, h * 0.76, -w * 0.3, h * 0.82, 0, h)
      ..curve(w * 0.3, h * 0.82, w, h * 0.76, w, h * 0.5)
      ..to(w, 0);
  }

  @override
  void placeLight(DayLine line, int n, double width) => line._lightOn(along);
}

/// Money. The more spent, the higher the tower; the light stands on the highest.
class TowersScene extends DayScene {
  const TowersScene(this.values);

  final List<double> values;

  double get _max => values.fold(0, math.max);
  int get _highest => math.max(0, values.indexOf(_max));

  @override
  int get count => math.max(1, values.length);
  @override
  Object get key => values.map((v) => v.toStringAsFixed(0)).join(',');
  @override
  bool get glows => true;
  @override
  double? sweep(int i) => _max > 0 && i == _highest ? 1 : 0;
  @override
  SkyMark mark(int i) => _max > 0 && i == _highest ? SkyMark.next : SkyMark.later;
  @override
  void draw(_Pen p, int i, double slot) {
    if (_max <= 0 || i >= values.length) return p.to(0, 0);
    final h = 22 + 64 * math.max(0, values[i]) / _max;
    final w = math.min(25.0, slot / 2 - 7);
    const q = 7.0;
    p
      ..to(-w, 0)
      ..to(-w, h - q)
      ..curve(-w, h, -w, h, -w + q, h)
      ..to(w - q, h)
      ..curve(w, h, w, h, w, h - q)
      ..to(w, 0);
  }

  @override
  void placeLight(DayLine line, int n, double width) =>
      _max <= 0 ? line._lightOn(0.5) : line._lightAbove(_highest, n, width);
}

/// One person in [BoatsScene].
class Boat {
  const Boat(this.amount, {required this.toMe});

  /// Zero when settled.
  final double amount;

  /// True when the money is coming to the user.
  final bool toMe;
}

/// Lending. A bigger sail is more money, a gold sail is money coming to you, and a
/// settled person is calm water.
class BoatsScene extends DayScene {
  const BoatsScene(this.boats);

  final List<Boat> boats;

  @override
  int get count => math.max(1, boats.length);
  @override
  Object get key => boats.map((b) => '${b.amount.round()}${b.toMe}').join(',');
  @override
  SkyMark mark(int i) {
    if (i >= boats.length) return SkyMark.later;
    if (boats[i].amount <= 0) return SkyMark.done;
    return i == boats.indexWhere((b) => b.amount > 0) ? SkyMark.next : SkyMark.later;
  }
  @override
  void draw(_Pen p, int i, double slot) {
    if (i >= boats.length) return p.to(0, 0);
    final boat = boats[i];
    if (boat.amount <= 0) {
      p
        ..ink = 1
        ..to(slot * 0.3, 0)
        ..ink = 0;
      return;
    }
    final most = boats.fold(1.0, (m, b) => math.max(m, b.amount));
    // Five people still need room between the boats.
    final z = (0.66 + 0.34 * math.sqrt(boat.amount / most)) * math.min(1, slot / 66);
    final l = 29 * z;
    p
      ..to(-l * 0.62, 0)
      ..ink = boat.toMe ? 1 : 0
      ..to(-l, 14)
      ..to(3 * z, 14)
      ..to(3 * z, 14 + 72 * z)
      ..curve(-3 * z, 14 + 44 * z, -13 * z, 28, -23 * z, 21)
      ..to(3 * z, 21)
      ..to(3 * z, 14)
      ..to(l, 14)
      ..to(l * 0.62, 0)
      ..to(-l * 0.62, 0)
      ..to(l * 0.62, 0)
      ..ink = 0;
  }

  @override
  void placeLight(DayLine line, int n, double width) {
    final next = boats.indexWhere((b) => b.amount > 0);
    next < 0 ? line._lightAtEnd(width) : line._lightAbove(next, n, width);
  }
}

/// Tasks. A kite waits on the ground and flies when the task is done.
class KitesScene extends DayScene {
  const KitesScene(this.done);

  final List<bool> done;

  @override
  int get count => math.max(1, done.length);
  @override
  Object get key => done.join();
  @override
  SkyMark mark(int i) {
    if (i >= done.length) return SkyMark.later;
    if (done[i]) return SkyMark.done;
    return i == done.indexOf(false) ? SkyMark.next : SkyMark.later;
  }
  @override
  void draw(_Pen p, int i, double slot) {
    if (i >= done.length) return p.to(0, 0);
    final k = done[i] ? 1.0 : 0.0;
    final y = done[i] ? 70.0 : 3.0;
    const z = 15.0;
    p
      ..to(0, 0)
      ..ink = k
      ..curve(k * 7, y * 0.4, -k * 7, y * 0.7, 0, y)
      ..to(z * 0.8, y + z)
      ..to(0, y + z * 2)
      ..to(-z * 0.8, y + z)
      ..to(0, y)
      ..curve(-k * 7, y * 0.7, k * 7, y * 0.4, 0, 0)
      ..ink = 0;
  }

  @override
  void placeLight(DayLine line, int n, double width) {
    final next = done.indexOf(false);
    next < 0 ? line._lightAtEnd(width) : line._lightAbove(next, n, width);
  }
}

/// News. One bird for each story; it flies away when the story is read.
class BirdsScene extends DayScene {
  const BirdsScene(this.read);

  final List<bool> read;

  @override
  int get count => math.max(1, read.length);
  @override
  Object get key => read.join();
  @override
  SkyMark mark(int i) {
    if (i >= read.length) return SkyMark.later;
    if (read[i]) return SkyMark.done;
    return i == read.indexOf(false) ? SkyMark.next : SkyMark.later;
  }
  @override
  void draw(_Pen p, int i, double slot) {
    if (i >= read.length) return p.to(0, 0);
    if (read[i]) {
      p
        ..ink = 1
        ..to(15, 0)
        ..ink = 0;
      return;
    }
    p
      ..to(-9, 0)
      ..to(-23, 11)
      ..curve(-15, 11, -12, 14, -8, 21)
      ..curve(-3, 33, 13, 32, 12, 21)
      ..to(20, 18)
      ..to(12, 15)
      ..curve(12, 7, 7, 0, -1, 0);
  }

  @override
  void placeLight(DayLine line, int n, double width) {
    final next = read.indexOf(false);
    next < 0 ? line._lightAtEnd(width) : line._lightAbove(next, n, width);
  }
}

/// A path with stops. The light walks along it: classes today, days of a plan.
class PathScene extends DayScene {
  const PathScene({required this.stops, required this.along});

  final int stops;
  final double along;

  @override
  int get count => math.max(1, stops);
  @override
  Object get key => '$stops ${along.toStringAsFixed(3)}';
  @override
  double? get goldAlong => along;
  @override
  SkyMark mark(int i) {
    final ahead = (along * count - 0.5).ceil();
    if (i < ahead) return SkyMark.done;
    return i == ahead ? SkyMark.next : SkyMark.later;
  }
  @override
  void draw(_Pen p, int i, double slot) {
    p.to(0, 0);
    if (stops == 0) return;
    p
      ..ring(11)
      ..to(0, 0);
  }

  @override
  void placeLight(DayLine line, int n, double width) => line._lightOn(along);
}

/// Saving goals. The light climbs each mountain as money is saved.
class PeaksScene extends DayScene {
  const PeaksScene(this.progress);

  /// 0 to 1 for each goal.
  final List<double> progress;

  static const _heights = [78.0, 98.0, 88.0, 72.0, 84.0];

  @override
  int get count => math.max(1, progress.length);
  @override
  Object get key => progress.map((p) => p.toStringAsFixed(3)).join(',');
  @override
  double? sweep(int i) => i >= progress.length ? 0 : (progress[i] >= 1 ? 1 : progress[i] * 0.5);
  /// The unfinished goal that is closest to done, or -1.
  int get _closest {
    var best = -1;
    for (var i = 0; i < progress.length; i++) {
      if (progress[i] < 1 && (best < 0 || progress[i] > progress[best])) best = i;
    }
    return best;
  }

  @override
  SkyMark mark(int i) {
    if (i < progress.length && progress[i] >= 1) return SkyMark.done;
    return i == _closest ? SkyMark.next : SkyMark.later;
  }
  @override
  void draw(_Pen p, int i, double slot) {
    if (i >= progress.length) return p.to(0, 0);
    final h = _heights[i % _heights.length];
    final w = math.min(slot * 0.42, 62.0);
    p
      ..to(-w, 0)
      ..to(-w * 0.35, h * 0.6)
      ..to(-w * 0.2, h * 0.55)
      ..to(0, h)
      ..to(w * 0.25, h * 0.6)
      ..to(w * 0.42, h * 0.66)
      ..to(w, 0);
  }

  @override
  void placeLight(DayLine line, int n, double width) {
    if (progress.isEmpty) return line._lightOn(0.5);
    final best = _closest;
    line._lightOnGold(best < 0 ? progress.length - 1 : best, n);
  }
}

/// The last days as waves, the last one being today.
class WavesScene extends DayScene {
  const WavesScene(this.values);

  final List<int> values;

  @override
  int get count => math.max(1, values.length);
  @override
  Object get key => values.join(',');
  @override
  double? sweep(int i) => i == values.length - 1 ? 1 : 0;
  @override
  SkyMark mark(int i) => i == values.length - 1 ? SkyMark.next : SkyMark.later;
  @override
  void draw(_Pen p, int i, double slot) {
    if (i >= values.length) return p.to(0, 0);
    final most = values.fold(10, math.max);
    final h = 88 * values[i] / most;
    p
      ..curve(-slot * 0.25, 0, -slot * 0.22, h, 0, h)
      ..curve(slot * 0.22, h, slot * 0.25, 0, slot / 2, 0);
  }

  @override
  void placeLight(DayLine line, int n, double width) => line._lightAbove(n - 1, n, width);
}

/// Fasts. The moon fills with each one kept.
class MoonScene extends DayScene {
  const MoonScene(this.part);

  static const double radius = 46;

  /// 0 is a new moon and 1 is a full one.
  final double part;

  @override
  int get count => 1;
  @override
  Object get key => part.toStringAsFixed(3);
  @override
  void draw(_Pen p, int i, double slot) => p
    ..to(0, 0)
    ..ring(radius, part)
    ..to(0, 0);
  @override
  void placeLight(DayLine line, int n, double width) =>
      part <= 0 ? line._lightOn(0.5) : line._lightOnGold(0, 1);
}
