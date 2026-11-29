import 'package:flutter/cupertino.dart'
    show CupertinoButton, CupertinoIcons, CupertinoSliverNavigationBar, CupertinoSliverRefreshControl;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_tokens.dart';
import 'blurred_bar.dart';

/// A tab page in the iOS style: a large title that shrinks as you scroll, an
/// optional pull-to-refresh, and a list of children underneath.
///
/// It also makes the Android status bar transparent, which a page without an
/// AppBar would otherwise get wrong.
class LargeTitlePage extends StatelessWidget {
  const LargeTitlePage({
    required this.title,
    required this.children,
    this.titleKey,
    this.middle,
    this.trailing,
    this.onRefresh,
    this.showBack = false,
    this.floatingActionButton,
    this.horizontalPadding = Space.l,
    super.key,
  });

  final Widget? floatingActionButton;

  /// Space left and right of the children. Use 0 when they bring their own.
  final double horizontalPadding;

  /// Shows an iOS back arrow at the left, for screens opened on top of another one.
  final bool showBack;

  final String title;
  final Key? titleKey;

  /// The small title shown once the large one has scrolled away. Defaults to [title].
  final String? middle;

  /// Buttons at the right of the bar, usually [IosBarButton]s.
  final Widget? trailing;

  /// When set, pulling the page down calls this.
  final Future<void> Function()? onRefresh;

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final t = AppTokens.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final statusBar = AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
        statusBarBrightness: isDark ? Brightness.dark : Brightness.light,
        systemStatusBarContrastEnforced: false,
      ),
      child: SizedBox(height: MediaQuery.paddingOf(context).top, width: double.infinity),
    );

    return Scaffold(
      floatingActionButton: floatingActionButton,
      body: Stack(
        children: [
          CustomScrollView(
            // Pulling past the top only works with a bouncing page.
            physics: onRefresh == null
                ? null
                : const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
            slivers: [
              CupertinoSliverNavigationBar(
                largeTitle: Text(title, key: titleKey, style: TextStyle(color: t.label)),
                middle: middle == null ? null : Text(middle!, style: TextStyle(color: t.label)),
                backgroundColor: t.groupedBackground.withValues(alpha: 0.85),
                alwaysShowMiddle: false,
                automaticallyImplyLeading: false,
                transitionBetweenRoutes: false,
                leading: showBack
                    ? IosBarButton(
                        icon: CupertinoIcons.back,
                        tooltip: MaterialLocalizations.of(context).backButtonTooltip,
                        onPressed: () => Navigator.of(context).maybePop(),
                      )
                    : null,
                trailing: trailing,
              ),
              if (onRefresh != null) CupertinoSliverRefreshControl(onRefresh: onRefresh),
              SliverPadding(
                padding: EdgeInsets.fromLTRB(horizontalPadding, Space.s, horizontalPadding, Space.xxl + TabBarInset.of(context)),
                sliver: SliverList(delegate: SliverChildListDelegate(children)),
              ),
            ],
          ),
          // Painted last, so its status-bar settings win over the nav bar's own.
          Positioned(top: 0, left: 0, right: 0, child: IgnorePointer(child: statusBar)),
        ],
      ),
    );
  }
}

/// An icon button for the nav bar: at least 44 x 44, with a light tap.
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
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: CupertinoButton(
        padding: EdgeInsets.zero,
        minimumSize: const Size(44, 44),
        onPressed: () {
          HapticFeedback.selectionClick();
          onPressed();
        },
        child: child ?? Icon(icon, size: 24, color: AppTokens.of(context).accent),
      ),
    );
  }
}


/// A large-title page whose body scrolls on its own, such as a list under a row of
/// filters. The title shrinks when the list under it is scrolled.
class LargeTitleScaffold extends StatelessWidget {
  const LargeTitleScaffold({
    required this.title,
    required this.body,
    this.trailing,
    this.headerSlivers = const [],
    this.floatingActionButton,
    this.showBack = false,
    super.key,
  });

  /// Shows an iOS back arrow at the left, for screens opened on top of another one.
  final bool showBack;

  final String title;
  final Widget body;
  final Widget? trailing;

  /// Extra content under the title that scrolls away before the body scrolls.
  final List<Widget> headerSlivers;
  final Widget? floatingActionButton;

  @override
  Widget build(BuildContext context) {
    final t = AppTokens.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final statusBar = AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
        statusBarBrightness: isDark ? Brightness.dark : Brightness.light,
        systemStatusBarContrastEnforced: false,
      ),
      child: SizedBox(height: MediaQuery.paddingOf(context).top, width: double.infinity),
    );
    return Scaffold(
      // The keyboard covers the bottom instead of squeezing the list into a thin strip.
      resizeToAvoidBottomInset: false,
      floatingActionButton: floatingActionButton,
      body: Stack(
        children: [
          NestedScrollView(
            headerSliverBuilder: (context, _) => [
              CupertinoSliverNavigationBar(
                largeTitle: Text(title, style: TextStyle(color: t.label)),
                backgroundColor: t.groupedBackground.withValues(alpha: 0.85),
                alwaysShowMiddle: false,
                automaticallyImplyLeading: false,
                transitionBetweenRoutes: false,
                leading: showBack
                    ? IosBarButton(
                        icon: CupertinoIcons.back,
                        tooltip: MaterialLocalizations.of(context).backButtonTooltip,
                        onPressed: () => Navigator.of(context).maybePop(),
                      )
                    : null,
                trailing: trailing,
              ),
              ...headerSlivers,
            ],
            body: body,
          ),
          Positioned(top: 0, left: 0, right: 0, child: IgnorePointer(child: statusBar)),
        ],
      ),
    );
  }
}
