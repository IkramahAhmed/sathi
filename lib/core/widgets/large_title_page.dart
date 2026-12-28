import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/cupertino.dart' show CupertinoButton, CupertinoIcons, CupertinoSliverRefreshControl;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderProxySliver;
import 'package:flutter/services.dart';

import '../../l10n/app_localizations.dart';
import '../sky/day_line.dart';
import '../sky/day_line_view.dart';
import '../sky/sky_top.dart';
import '../theme/app_tokens.dart';
import 'blurred_bar.dart';

export '../sky/day_line.dart';
export '../sky/sky_top.dart';

/// Every page of the app: the sky at the top, and a white or dark sheet under it that
/// slides up over the sky as the page scrolls.
///
/// With [top] the sky shows a big number and a picture. Without it the sky is small and
/// shows only the page's name over a calm line.
class LargeTitlePage extends StatefulWidget {
  const LargeTitlePage({
    required this.title,
    required this.children,
    this.titleKey,
    this.top,
    this.trailing,
    this.onRefresh,
    this.showBack = false,
    this.floatingActionButton,
    this.horizontalPadding = Space.xl,
    super.key,
  });

  final Widget? floatingActionButton;

  /// Space left and right of the children. Use 0 when they bring their own.
  final double horizontalPadding;

  /// Shows a back arrow, for screens opened on top of another one.
  final bool showBack;

  final String title;
  final Key? titleKey;
  final SkyTop? top;

  /// Buttons at the right of the bar, usually [IosBarButton]s.
  final Widget? trailing;

  /// When set, pulling the page down calls this.
  final Future<void> Function()? onRefresh;

  final List<Widget> children;

  @override
  State<LargeTitlePage> createState() => _LargeTitlePageState();
}

class _LargeTitlePageState extends State<LargeTitlePage> with _PlaysExample {
  @override
  Widget build(BuildContext context) {
    final w = widget;
    final rule = ruleLine(w.top);
    return Scaffold(
      floatingActionButton: w.floatingActionButton,
      body: CustomScrollView(
        // Pulling past the top only works with a bouncing page.
        physics: w.onRefresh == null
            ? null
            : const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
        slivers: [
          _header(
            context,
            title: w.title,
            titleKey: w.titleKey,
            top: w.top,
            step: exampleStep,
            trailing: w.trailing,
            showBack: w.showBack,
          ),
          if (w.onRefresh != null) CupertinoSliverRefreshControl(onRefresh: w.onRefresh),
          if (rule != null) SliverToBoxAdapter(child: rule),
          SliverPadding(
            padding: EdgeInsets.fromLTRB(
              w.horizontalPadding,
              Space.xs,
              w.horizontalPadding,
              Space.xxl + TabBarInset.of(context),
            ),
            sliver: SliverList(delegate: SliverChildListDelegate(w.children)),
          ),
        ],
      ),
    );
  }
}

/// The same page for a body that scrolls on its own, such as a long list under a row
/// of filters. The sky shrinks when that list is scrolled.
class LargeTitleScaffold extends StatefulWidget {
  const LargeTitleScaffold({
    required this.title,
    required this.body,
    this.top,
    this.trailing,
    this.headerSlivers = const [],
    this.floatingActionButton,
    this.showBack = false,
    super.key,
  });

  final bool showBack;
  final String title;
  final SkyTop? top;
  final Widget body;
  final Widget? trailing;

  /// Extra content under the sky that scrolls away before the body scrolls.
  final List<Widget> headerSlivers;
  final Widget? floatingActionButton;

  @override
  State<LargeTitleScaffold> createState() => _LargeTitleScaffoldState();
}

class _LargeTitleScaffoldState extends State<LargeTitleScaffold> with _PlaysExample {
  @override
  Widget build(BuildContext context) {
    final w = widget;
    final rule = ruleLine(w.top);
    final bar = _SkyDelegate.barHeight(context);
    return Scaffold(
      // The keyboard covers the bottom instead of squeezing the list into a thin strip.
      resizeToAvoidBottomInset: false,
      floatingActionButton: w.floatingActionButton,
      body: NestedScrollView(
        headerSliverBuilder: (context, _) => [
          // The bar stays on screen, so the outer scroll must stop when only the bar is
          // left. Otherwise the first rows of the body would slide under it.
          SliverOverlapAbsorber(
            handle: NestedScrollView.sliverOverlapAbsorberHandleFor(context),
            sliver: _header(
              context,
              title: w.title,
              top: w.top,
              step: exampleStep,
              trailing: w.trailing,
              showBack: w.showBack,
            ),
          ),
          if (rule != null) _Lowered(by: bar, child: SliverToBoxAdapter(child: rule)),
          for (final sliver in w.headerSlivers) _Lowered(by: bar, child: sliver),
        ],
        body: Padding(padding: EdgeInsets.only(top: bar), child: w.body),
      ),
    );
  }
}

/// Moves a sliver down without changing the scroll length. The absorber above leaves
/// out the height of the bar that stays on screen, and this puts it back.
class _Lowered extends SingleChildRenderObjectWidget {
  const _Lowered({required this.by, required super.child});

  final double by;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderLowered(by);

  @override
  void updateRenderObject(BuildContext context, _RenderLowered renderObject) => renderObject.by = by;
}

class _RenderLowered extends RenderProxySliver {
  _RenderLowered(this._by);

  double _by;
  set by(double value) {
    if (value == _by) return;
    _by = value;
    markNeedsLayout();
  }

  @override
  void performLayout() {
    // The child gets only the space that is left under the moved edge.
    final c = constraints;
    child!.layout(
      c.copyWith(
        remainingPaintExtent: math.max(0, c.remainingPaintExtent - _by),
        remainingCacheExtent: math.max(0, c.remainingCacheExtent - _by),
      ),
      parentUsesSize: true,
    );
    final laid = child!.geometry!;
    geometry = laid.copyWith(paintOrigin: laid.paintExtent > 0 ? _by : 0);
  }
}

/// Plays the "Show me" example of a page: the picture before, then after, then back to
/// the user's own. Leaving the page or tapping again stops it.
mixin _PlaysExample<T extends StatefulWidget> on State<T> {
  /// 0 is the user's own picture, 1 the example before and 2 the example after.
  int exampleStep = 0;
  Timer? _next;

  void _play() {
    HapticFeedback.selectionClick();
    _next?.cancel();
    if (exampleStep != 0) return setState(() => exampleStep = 0);
    setState(() => exampleStep = 1);
    _next = Timer(const Duration(milliseconds: 1300), () {
      setState(() => exampleStep = 2);
      _next = Timer(const Duration(milliseconds: 2900), () => setState(() => exampleStep = 0));
    });
  }

  @override
  void dispose() {
    _next?.cancel();
    super.dispose();
  }

  Widget? ruleLine(SkyTop? top) {
    final rule = top?.rule;
    if (rule == null) return null;
    return Builder(
      builder: (context) {
        final l10n = AppLocalizations.of(context);
        final t = AppTokens.of(context);
        return Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(Space.xl, 0, Space.m, 0),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  rule,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: t.secondaryLabel),
                ),
              ),
              if (top?.example != null)
                TextButton(
                  key: const ValueKey('show-me'),
                  onPressed: _play,
                  child: Text(exampleStep == 0 ? l10n.showMe : l10n.showMeStop),
                )
              else
                const SizedBox(height: 40),
            ],
          ),
        );
      },
    );
  }
}

Widget _header(
  BuildContext context, {
  required String title,
  required int step,
  required bool showBack,
  Key? titleKey,
  SkyTop? top,
  Widget? trailing,
}) => SliverPersistentHeader(
  pinned: true,
  delegate: _SkyDelegate(
    title: title,
    titleKey: titleKey,
    top: top,
    step: step,
    trailing: trailing,
    showBack: showBack,
    status: MediaQuery.paddingOf(context).top,
  ),
);

class _SkyDelegate extends SliverPersistentHeaderDelegate {
  _SkyDelegate({
    required this.title,
    required this.titleKey,
    required this.top,
    required this.step,
    required this.trailing,
    required this.showBack,
    required this.status,
  });

  static const double _bar = 54;

  /// The round top of the sheet, which stays on screen under the bar.
  static const double _corner = 26;
  static const double _figure = 98;
  static const double _labels = 44;
  static const double _name = 48;
  static const double _calmLine = 34;

  final String title;
  final Key? titleKey;
  final SkyTop? top;
  final int step;
  final Widget? trailing;
  final bool showBack;

  /// Height of the phone's own status bar.
  final double status;

  /// What stays on screen when the sky has shrunk.
  static double barHeight(BuildContext context) => MediaQuery.paddingOf(context).top + _bar + _corner;

  @override
  double get minExtent => status + _bar + _corner;

  @override
  double get maxExtent =>
      minExtent + (top == null ? _name + _calmLine : _figure + DayLineView.height + _labels);

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) {
    final t = AppTokens.of(context);
    final gone = (shrinkOffset / (maxExtent - minExtent)).clamp(0.0, 1.0);
    final fade = (1 - gone * 1.5).clamp(0.0, 1.0);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      // The sky is always dark enough for white status icons.
      value: SystemUiOverlayStyle.light.copyWith(
        statusBarColor: Colors.transparent,
        systemStatusBarContrastEnforced: false,
      ),
      child: MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.15,
        child: ClipRect(
          child: Stack(
            children: [
              // A pull past the top stretches the header, and the sky stretches with it.
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                height: math.max(maxExtent, maxExtent - shrinkOffset),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [t.skyTop, t.skyBottom],
                    ),
                  ),
                ),
              ),
              Positioned(
                top: status + _bar - shrinkOffset,
                left: 0,
                right: 0,
                height: maxExtent - minExtent,
                child: IgnorePointer(
                  ignoring: fade < 0.3,
                  child: Opacity(
                    opacity: fade,
                    child: top == null ? _Named(title: title, titleKey: titleKey) : _Pictured(top: top!, step: step),
                  ),
                ),
              ),
              Positioned(
                top: status,
                left: 0,
                right: 0,
                height: _bar,
                child: _Bar(
                  title: title,
                  titleKey: top == null ? null : titleKey,
                  // Without a number the name is large below, so the small one waits.
                  titleOpacity: top == null ? (gone * 2 - 1).clamp(0.0, 1.0) : 1,
                  showBack: showBack,
                  trailing: trailing,
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: -1,
                height: _corner + 1,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: t.groupedBackground,
                    borderRadius: const BorderRadius.vertical(top: Radius.circular(Radii.sheet)),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  bool shouldRebuild(_SkyDelegate old) => true;
}

class _Bar extends StatelessWidget {
  const _Bar({
    required this.title,
    required this.titleOpacity,
    required this.showBack,
    this.titleKey,
    this.trailing,
  });

  final String title;
  final Key? titleKey;
  final double titleOpacity;
  final bool showBack;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsetsDirectional.only(start: showBack ? Space.xs : Space.xl, end: Space.s),
    child: Row(
      children: [
        if (showBack)
          IosBarButton(
            icon: CupertinoIcons.back,
            tooltip: MaterialLocalizations.of(context).backButtonTooltip,
            onPressed: () => Navigator.of(context).maybePop(),
          ),
        Expanded(
          child: titleOpacity == 0
              ? const SizedBox.shrink()
              : Text(
                  title,
                  key: titleKey,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: Colors.white.withValues(alpha: titleOpacity),
                  ),
                ),
        ),
        if (trailing != null)
          IconButtonTheme(
            data: IconButtonThemeData(style: IconButton.styleFrom(foregroundColor: Colors.white)),
            child: IconTheme.merge(
              data: const IconThemeData(color: Colors.white),
              child: trailing!,
            ),
          ),
      ],
    ),
  );
}

/// The small sky: the page's name over a calm line.
class _Named extends StatelessWidget {
  const _Named({required this.title, this.titleKey});

  final String title;
  final Key? titleKey;

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      Positioned(
        left: Space.xl,
        right: Space.xl,
        top: 0,
        height: _SkyDelegate._name,
        child: Align(
          alignment: AlignmentDirectional.centerStart,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              title,
              key: titleKey,
              maxLines: 1,
              style: Theme.of(context).textTheme.headlineLarge?.copyWith(color: Colors.white),
            ),
          ),
        ),
      ),
      const Positioned(
        left: 0,
        right: 0,
        bottom: 12,
        height: DayLineView.height,
        child: IgnorePointer(child: DayLineView(scene: FlatScene(0.86))),
      ),
    ],
  );
}

/// The full sky: number, sentence, picture and the names under it.
class _Pictured extends StatelessWidget {
  const _Pictured({required this.top, required this.step});

  final SkyTop top;
  final int step;

  @override
  Widget build(BuildContext context) {
    final example = step == 0 ? null : top.example;
    final scene = switch (step) {
      1 => example?.before,
      2 => example?.after,
      _ => null,
    };
    final labels = switch (step) {
      1 => example?.labels,
      2 => example?.labelsAfter,
      _ => null,
    };
    final text = Theme.of(context).textTheme;
    final names = labels ?? top.labels;
    final shown = scene ?? top.scene;
    final t = AppTokens.of(context);
    return LayoutBuilder(
      builder: (context, box) => Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: Space.xl,
            right: Space.xl,
            top: 0,
            height: _SkyDelegate._figure,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: top.onFigureTap,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    height: 64,
                    child: Align(alignment: AlignmentDirectional.centerStart, child: top.figure),
                  ),
                  DefaultTextStyle.merge(
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: text.bodyLarge!.copyWith(color: t.skySoft, fontWeight: FontWeight.w500, fontSize: 16),
                    child: top.sentence,
                  ),
                ],
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            top: _SkyDelegate._figure,
            height: DayLineView.height,
            child: Directionality(
              // The line runs the same way as the names under it.
              textDirection: Directionality.of(context),
              child: Transform.flip(
                flipX: Directionality.of(context) == TextDirection.rtl,
                child: DayLineView(scene: shown, stars: top.stars),
              ),
            ),
          ),
          if (names.isNotEmpty)
            Positioned(
              left: box.maxWidth * 0.05,
              right: box.maxWidth * 0.05,
              top: _SkyDelegate._figure,
              bottom: 0,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (i, label) in names.indexed) Expanded(
                      // Two long names side by side never touch.
                      child: Padding(padding: const EdgeInsets.symmetric(horizontal: 3), child: _Name(label, shown.mark(i))),
                    ),
                ],
              ),
            ),
          if (step == 2 && example != null)
            Positioned(
              left: Space.m,
              right: Space.m,
              top: _SkyDelegate._figure - 26,
              child: Align(
                alignment: AlignmentDirectional(
                  (2 * (example.slot + 0.5) / example.scene2Count - 1).clamp(-1.0, 1.0),
                  0,
                ),
                child: _Note(example.note),
              ),
            ),
        ],
      ),
    );
  }
}

extension on SkyExample {
  int get scene2Count => math.max(1, after.count);
}

class _Name extends StatelessWidget {
  const _Name(this.label, this.mark);

  final SkyLabel label;
  final SkyMark mark;

  @override
  Widget build(BuildContext context) {
    final t = AppTokens.of(context);
    final (color, name, value) = switch (mark) {
      SkyMark.done => (t.skyGold, FontWeight.w600, FontWeight.w500),
      SkyMark.next => (Colors.white, FontWeight.w700, FontWeight.w600),
      SkyMark.later => (t.skySoft, FontWeight.w500, FontWeight.w400),
    };
    final body = Column(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        Text(
          label.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: TextStyle(color: color, fontSize: 13, height: 1.25, fontWeight: name),
        ),
        Text(
          label.value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: TextStyle(color: color, fontSize: 13, height: 1.25, fontWeight: value),
        ),
        const SizedBox(height: 8),
      ],
    );
    if (label.onTap == null) return body;
    return Semantics(
      button: true,
      label: label.spoken,
      excludeSemantics: label.spoken != null,
      child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: label.onTap, child: body),
    );
  }
}

/// The small white bubble that says what just changed.
class _Note extends StatelessWidget {
  const _Note(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: 1),
    duration: const Duration(milliseconds: 260),
    builder: (context, v, child) => Opacity(opacity: v, child: child),
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: const [BoxShadow(color: Color(0x400B1430), blurRadius: 18, offset: Offset(0, 6))],
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
        child: Text(
          text,
          style: const TextStyle(color: Color(0xFF14171F), fontSize: 14, fontWeight: FontWeight.w600),
        ),
      ),
    ),
  );
}

/// An icon button for the sky bar: at least 44 x 44, white, with a light tap.
class IosBarButton extends StatelessWidget {
  const IosBarButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.child,
    super.key,
  });

  /// Shown instead of [icon], for a picture that is not a font icon.
  final Widget? child;
  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: CupertinoButton(
      padding: EdgeInsets.zero,
      minimumSize: const Size(44, 44),
      onPressed: () {
        HapticFeedback.selectionClick();
        onPressed();
      },
      child: child ?? Icon(icon, size: 23, color: Colors.white),
    ),
  );
}
