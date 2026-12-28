import 'dart:ui' show Color;

/// The two colours of the sky at one moment, and how dark it is.
class Sky {
  const Sky(this.top, this.bottom, this.night);

  final Color top;
  final Color bottom;

  /// 0 is full day and 1 is full night.
  final double night;

  bool get isDark => night > 0.55;

  static const noon = Sky(Color(0xFF195A90), Color(0xFF2D6888), 0);
  static const midnight = Sky(Color(0xFF090F2A), Color(0xFF1B2750), 1);

  static const _fajr = Sky(Color(0xFF1C2857), Color(0xFF85536F), 0.7);
  static const _sunrise = Sky(Color(0xFF285482), Color(0xFF9C6350), 0.05);
  static const _asr = Sky(Color(0xFF29597B), Color(0xFF94683F), 0);
  static const _maghrib = Sky(Color(0xFF352B60), Color(0xFF9D464B), 0.25);
  static const _dusk = Sky(Color(0xFF151943), Color(0xFF543C67), 0.8);

  static Sky lerp(Sky a, Sky b, double t) =>
      Sky(Color.lerp(a.top, b.top, t)!, Color.lerp(a.bottom, b.bottom, t)!, a.night + (b.night - a.night) * t);

  /// The sky at [minute] of the day. All times are minutes after midnight at the
  /// user's city, so the sky always agrees with the prayer times.
  static Sky at(
    double minute, {
    required double fajr,
    required double sunrise,
    required double dhuhr,
    required double asr,
    required double maghrib,
    required double isha,
  }) {
    // In a far-north summer Isha can fall after midnight.
    final night = isha < maghrib ? isha + 1440 : isha;
    final steps = <(double, Sky)>[
      (0, midnight),
      (fajr - 50, midnight),
      (fajr + 15, _fajr),
      (sunrise, _sunrise),
      (sunrise + 110, noon),
      (dhuhr + 60, noon),
      (asr, _asr),
      (maghrib - 4, _maghrib),
      (night - 15, _dusk),
      (night + 60, midnight),
      (1440, midnight),
    ];
    var before = steps.first;
    for (final step in steps.skip(1)) {
      // On odd days two moments can swap places; the later step then waits its turn.
      final at = step.$1 < before.$1 ? before.$1 : step.$1;
      if (minute < at) return lerp(before.$2, step.$2, (minute - before.$1) / (at - before.$1));
      before = (at, step.$2);
    }
    return before.$2;
  }

  @override
  bool operator ==(Object other) =>
      other is Sky && other.top == top && other.bottom == bottom && other.night == night;

  @override
  int get hashCode => Object.hash(top, bottom, night);
}
