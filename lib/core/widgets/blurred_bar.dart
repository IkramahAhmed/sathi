import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import '../theme/app_tokens.dart';

/// One switch for the tab-bar blur. If a phone ever stutters while scrolling, set
/// this to false: the bar becomes solid and costs nothing.
abstract final class AppEffects {
  static const bool blur = true;
}

/// Frosted background for the bottom tab bar. It is the only place that blurs, and
/// the blur is clipped to the bar, so scrolling content is never filtered.
class BlurredBar extends StatelessWidget {
  const BlurredBar({required this.builder, super.key});

  /// Builds the bar on top of the translucent (or solid) background colour.
  final Widget Function(BuildContext context, Color background) builder;

  @override
  Widget build(BuildContext context) {
    final t = AppTokens.of(context);
    final solid = !AppEffects.blur;
    final background = t.card.withValues(alpha: solid ? 1 : 0.78);
    final bar = DecoratedBox(
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: t.separator, width: 0.5)),
      ),
      child: builder(context, background),
    );
    if (solid) return bar;
    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
        child: bar,
      ),
    );
  }
}

/// How much of the page's bottom the tab bar covers. Set once by the app shell.
/// A Scaffold hides the bar's height from its floating button, so this is passed
/// down on its own.
class TabBarInset extends InheritedWidget {
  const TabBarInset({required this.height, required super.child, super.key});

  final double height;

  static double of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<TabBarInset>()?.height ?? 0;

  @override
  bool updateShouldNotify(TabBarInset oldWidget) => height != oldWidget.height;
}

/// Lifts a floating button above the tab bar. Tab pages extend underneath the bar,
/// so without this the button would sit behind it.
class AboveTabBar extends StatelessWidget {
  const AboveTabBar({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(bottom: TabBarInset.of(context)),
    child: child,
  );
}
