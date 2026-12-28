import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_tokens.dart';

/// One tab of [SkyTabBar].
typedef SkyTab = ({IconData icon, IconData selectedIcon, String label});

/// The rounded tab bar that floats above the page. The open tab is a small piece of
/// the sky with its name. The bar is solid, not blurred: a live blur makes scrolling
/// stutter on phones with little memory.
class SkyTabBar extends StatelessWidget {
  const SkyTabBar({required this.tabs, required this.index, required this.onSelect, super.key});

  final List<SkyTab> tabs;
  final int index;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final t = AppTokens.of(context);
    final page = t.groupedBackground;
    return DecoratedBox(
      // The page fades out behind the bar, so text is never cut in half by it.
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [page.withValues(alpha: 0), page.withValues(alpha: 0.92), page],
          stops: const [0, 0.45, 1],
        ),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(Space.m, Space.s, Space.m, Space.s),
          child: Container(
            height: kTabBarBody,
            padding: const EdgeInsets.symmetric(horizontal: 7),
            decoration: ShapeDecoration(
              color: Color.alphaBlend(t.card, page),
              shape: StadiumBorder(side: BorderSide(color: t.separator)),
              shadows: const [BoxShadow(color: Color(0x240B1430), blurRadius: 24, offset: Offset(0, 8))],
            ),
            child: Row(
              children: [
                for (final (i, tab) in tabs.indexed)
                  // The open tab is wider, to have room for its name.
                  Expanded(
                    flex: i == index ? 21 : 10,
                    child: _Tab(tab: tab, selected: i == index, onTap: () => onSelect(i)),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Tab extends StatelessWidget {
  const _Tab({required this.tab, required this.selected, required this.onTap});

  final SkyTab tab;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = AppTokens.of(context);
    return Semantics(
      button: true,
      selected: selected,
      label: tab.label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: Container(
          height: 52,
          alignment: Alignment.center,
          decoration: selected ? ShapeDecoration(gradient: t.button, shape: const StadiumBorder()) : null,
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                selected ? tab.selectedIcon : tab.icon,
                size: 22,
                color: selected ? Colors.white : t.secondaryLabel,
              ),
              if (selected) ...[
                const SizedBox(width: 7),
                Flexible(
                  child: Text(
                    tab.label,
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.fade,
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(color: Colors.white),
                  ),
                ),
              ],
            ],
          ),
        ),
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
