import 'package:flutter/material.dart';

import '../sky/day_line.dart';
import '../theme/app_tokens.dart';

/// The small sign of a feature: the same shape the line draws on that feature's own
/// page. A kite is always tasks and a bird is always news.
enum FeatureSign {
  prayer(ArchesScene(done: [false], along: 0)),
  khata(TowersScene([2, 5, 3])),
  udhaar(BoatsScene([Boat(1, toMe: false)])),
  tasks(KitesScene([false])),
  news(BirdsScene([false]));

  const FeatureSign(this.scene);

  final DayScene scene;

  static final Map<FeatureSign, Path> _paths = {};

  /// The shape without the ground beside it, 1 unit high or wide, around the middle.
  Path get path => _paths[this] ??= _trace();

  Path _trace() {
    final line = DayLine.of(scene, 200);
    var from = 0;
    var to = DayLine.points - 1;
    while (from < to && line.y[from + 1] < 0.5) {
      from++;
    }
    while (to > from && line.y[to - 1] < 0.5) {
      to--;
    }
    final path = Path()..moveTo(line.x[from], -line.y[from]);
    for (var i = from + 1; i <= to; i++) {
      path.lineTo(line.x[i], -line.y[i]);
    }
    final box = path.getBounds();
    final k = 1 / box.longestSide;
    return path.shift(-box.center).transform(Matrix4.diagonal3Values(k, k, 1).storage);
  }
}

/// Draws a [FeatureSign] as one line.
class SignIcon extends StatelessWidget {
  const SignIcon(this.sign, {required this.color, this.size = 22, super.key});

  final FeatureSign sign;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => CustomPaint(size: Size.square(size), painter: _SignPainter(sign, color));
}

class _SignPainter extends CustomPainter {
  const _SignPainter(this.sign, this.color);

  final FeatureSign sign;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..translate(size.width / 2, size.height / 2)
      ..scale(size.width);
    canvas.drawPath(
      sign.path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2 / size.width
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = color,
    );
  }

  @override
  bool shouldRepaint(_SignPainter old) => old.sign != sign || old.color != color;
}

/// One feature on a page with many: its own box, its sign on a small piece of the sky,
/// and its name. So it is always clear where one feature ends and the next begins.
class FeatureCard extends StatelessWidget {
  const FeatureCard({
    required this.title,
    this.child,
    this.sign,
    this.icon,
    this.note,
    this.noteColor,
    this.trailing,
    this.onTap,
    super.key,
  }) : assert((sign == null) != (icon == null), 'Give a sign or an icon');

  final String title;
  final FeatureSign? sign;
  final IconData? icon;

  /// One short line under the name, such as "Overdue (1)".
  final String? note;
  final Color? noteColor;

  /// A short button or number at the end of the title row.
  final Widget? trailing;

  /// Opens the feature from its title row.
  final VoidCallback? onTap;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final t = AppTokens.of(context);
    final text = Theme.of(context).textTheme;
    return Material(
      color: t.card,
      clipBehavior: Clip.antiAlias,
      shape: AppShape.rounded(Radii.card, side: BorderSide(color: t.separator)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          InkWell(
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 60),
              child: Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(Space.m, 10, Space.s, 10),
                child: Row(
                  children: [
                    SizedBox.square(
                      dimension: 36,
                      child: DecoratedBox(
                        decoration: ShapeDecoration(gradient: t.button, shape: AppShape.rounded(12)),
                        child: Center(
                          child: sign != null
                              ? SignIcon(sign!, color: Colors.white, size: 20)
                              : Icon(icon, size: 19, color: Colors.white),
                        ),
                      ),
                    ),
                    const SizedBox(width: Space.m - 2),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                          ),
                          if (note != null) Text(note!, style: text.bodySmall?.copyWith(color: noteColor)),
                        ],
                      ),
                    ),
                    ?trailing,
                  ],
                ),
              ),
            ),
          ),
          if (child != null) Padding(padding: const EdgeInsets.fromLTRB(Space.l, 0, Space.l, Space.s), child: child),
        ],
      ),
    );
  }
}
