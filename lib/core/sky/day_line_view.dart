import 'package:flutter/material.dart';

import '../theme/app_tokens.dart';
import 'day_line.dart';

/// Shows a [DayScene] and bends the line from whatever it showed before, even on
/// the screen the user just left. It only draws while something moves.
class DayLineView extends StatefulWidget {
  const DayLineView({required this.scene, this.stars = 0, super.key});

  final DayScene scene;

  /// Good things finished today. Each one is a star when the sky is dark.
  final int stars;

  /// Room above the ground for the tallest shape and the light on it.
  static const double height = 124;

  @override
  State<DayLineView> createState() => _DayLineViewState();
}

class _DayLineViewState extends State<DayLineView> with SingleTickerProviderStateMixin {
  /// The line as it was last seen on any screen, so the next screen can bend it.
  static DayLine? _lastSeen;

  late final AnimationController _move = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 750),
  )..addListener(_step);

  DayLine? _shown;
  DayLine? _from;
  DayLine? _to;
  double _width = 0;
  bool _visible = false;

  void _step() {
    final shown = _shown, from = _from, to = _to;
    if (shown == null || from == null || to == null) return;
    shown.mix(from, to, Curves.easeInOutCubic.transform(_move.value));
    if (_visible) _lastSeen = shown;
  }

  /// Starts towards the current scene.
  void _aim({required bool animate}) {
    final target = DayLine.of(widget.scene, _width);
    final start = _lastSeen ?? _shown;
    if (start == null || !animate || MediaQuery.disableAnimationsOf(context)) {
      _shown = target;
      _from = target;
      _to = target;
      _lastSeen = target;
      _move.value = 1;
      return;
    }
    _from = start.copy();
    _shown = start.copy();
    _to = target;
    _move.forward(from: 0);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // A tab that is not showing has its tickers off. When it comes back, the line
    // continues from the tab the user left.
    final visible = TickerMode.valuesOf(context).enabled;
    if (visible && !_visible && _width > 0) _aim(animate: true);
    _visible = visible;
  }

  @override
  void didUpdateWidget(DayLineView old) {
    super.didUpdateWidget(old);
    if (old.scene != widget.scene && _width > 0 && _visible) _aim(animate: true);
  }

  @override
  void dispose() {
    _move.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      if (box.maxWidth != _width) {
        final first = _width == 0;
        _width = box.maxWidth;
        _aim(animate: first);
      }
      final t = AppTokens.of(context);
      return RepaintBoundary(
        child: CustomPaint(
          size: Size(box.maxWidth, DayLineView.height),
          painter: _DayLinePainter(
            repaint: _move,
            line: () => _shown,
            scene: widget.scene,
            stars: widget.stars,
            night: t.night,
          ),
        ),
      );
    },
  );
}

class _DayLinePainter extends CustomPainter {
  _DayLinePainter({
    required Animation<double> repaint,
    required this.line,
    required this.scene,
    required this.stars,
    required this.night,
  }) : _move = repaint,
       super(repaint: repaint);

  final Animation<double> _move;
  final DayLine? Function() line;
  final DayScene scene;
  final int stars;
  final double night;

  static const _gold = Color(0xFFFFCB57);

  /// Stars fill the sky from both sides, so a few already look balanced.
  static const _places = [1, 9, 5, 11, 3, 7, 0, 10, 6, 2, 8, 4];
  static const _nudge = [5.0, -4.0, 2.0, -3.0, 5.0, -2.0];

  @override
  void paint(Canvas canvas, Size size) {
    final l = line();
    if (l == null) return;
    // Room for half the line's thickness at the bottom.
    final ground = size.height - 2;
    if (night > 0.15) _paintStars(canvas, size, ground);

    Path run(int a, int b) {
      final path = Path()..moveTo(l.x[a], ground - l.y[a]);
      for (var i = a + 1; i <= b; i++) {
        path.lineTo(l.x[i], ground - l.y[i]);
      }
      return path;
    }

    if (scene case MoonScene(:final part) when _move.value > 0.85) {
      _paintMoon(canvas, size, ground, part, (_move.value - 0.85) / 0.15);
    }

    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = Colors.white;
    canvas.drawPath(run(0, DayLine.points - 1), pen);

    final goldPen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.4
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = _gold;
    final glow = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [_gold.withValues(alpha: 0.12), _gold.withValues(alpha: 0.62)],
      ).createShader(Rect.fromLTRB(0, ground - 90, size.width, ground));
    for (var i = 0; i < DayLine.points;) {
      if (l.gold[i] < 0.5) {
        i++;
        continue;
      }
      var j = i;
      while (j < DayLine.points - 1 && l.gold[j + 1] >= 0.5) {
        j++;
      }
      final path = run(i, j);
      if (scene.glows) {
        canvas.drawPath(
          Path.from(path)
            ..lineTo(l.x[j], ground)
            ..close(),
          glow,
        );
      }
      canvas.drawPath(path, goldPen);
      i = j + 1;
    }

    final at = Offset(l.lightX, ground - l.lightY);
    canvas.drawCircle(
      at,
      44,
      Paint()
        ..shader = const RadialGradient(
          colors: [Color(0xBFFFE8AA), Color(0x38FFD678), Color(0x00FFD678)],
          stops: [0.06, 0.35, 1],
        ).createShader(Rect.fromCircle(center: at, radius: 44)),
    );
    canvas.drawCircle(at, 7, Paint()..color = const Color(0xFFFFF6DC));
  }

  void _paintMoon(Canvas canvas, Size size, double ground, double part, double show) {
    if (part <= 0) return;
    const r = MoonScene.radius - 7;
    final centre = Offset(size.width / 2, ground - MoonScene.radius);
    final z = 1 - 2 * part;
    // The right half, plus or minus half of an ellipse: exactly [part] of the disc.
    final half = Path()
      ..addArc(Rect.fromCircle(center: centre, radius: r), -1.5708, 3.1416)
      ..close();
    final oval = Path()
      ..addOval(Rect.fromCenter(center: centre, width: 2 * r * z.abs(), height: 2 * r));
    canvas.drawPath(
      Path.combine(z > 0 ? PathOperation.difference : PathOperation.union, half, oval),
      Paint()..color = _gold.withValues(alpha: 0.9 * show.clamp(0, 1)),
    );
  }

  void _paintStars(Canvas canvas, Size size, double ground) {
    final paint = Paint()..color = const Color(0xFFFFE9B0).withValues(alpha: (night * 1.3).clamp(0, 1));
    for (var i = 0; i < stars && i < _places.length; i++) {
      final place = _places[i];
      final u = (place + 0.5) / 12;
      // A gentle arc: 0 at the edges, 1 in the middle.
      final arc = 4 * u * (1 - u);
      final c = Offset(size.width * (0.05 + 0.9 * u), ground - 84 - 36 * arc + _nudge[place % 6]);
      const r = 5.0;
      const q = 1.5;
      canvas.drawPath(
        Path()
          ..moveTo(c.dx, c.dy - r)
          ..lineTo(c.dx + q, c.dy - q)
          ..lineTo(c.dx + r, c.dy)
          ..lineTo(c.dx + q, c.dy + q)
          ..lineTo(c.dx, c.dy + r)
          ..lineTo(c.dx - q, c.dy + q)
          ..lineTo(c.dx - r, c.dy)
          ..lineTo(c.dx - q, c.dy - q)
          ..close(),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_DayLinePainter old) =>
      old.scene != scene || old.stars != stars || old.night != night || old._move != _move;
}
