import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../core/theme/app_tokens.dart' show kTabBarHeight;
import '../core/widgets/blurred_bar.dart';
import '../l10n/app_localizations.dart';

/// Bottom navigation around the five main tabs. Settings and the vault open from the home screen.
///
/// The page extends underneath the frosted bar, so its content shows through the blur.
class AppShell extends StatelessWidget {
  const AppShell({required this.shell, super.key});

  final StatefulNavigationShell shell;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final mq = MediaQuery.of(context);
    // Pages run underneath the frosted bar, so they are told how tall it is and
    // pad their lists and lift their floating buttons by that much (TabBarInset).
    // The sheets and dialogs opened from a page keep the normal system padding.
    final barInset = kTabBarHeight + mq.padding.bottom;
    return Scaffold(
      extendBody: true,
      // Scaffold adds the bar's height to the page's bottom padding; undo that.
      body: MediaQuery(
        data: mq,
        child: TabBarInset(height: barInset, child: shell),
      ),
      bottomNavigationBar: BlurredBar(
        builder: (context, background) => NavigationBar(
          backgroundColor: background,
          selectedIndex: shell.currentIndex,
          onDestinationSelected: (i) {
            HapticFeedback.selectionClick();
            shell.goBranch(i, initialLocation: i == shell.currentIndex);
          },
          destinations: [
            NavigationDestination(
              icon: const Icon(CupertinoIcons.house),
              selectedIcon: const Icon(CupertinoIcons.house_fill),
              label: l10n.navHome,
            ),
            NavigationDestination(
              icon: const Icon(Icons.mosque_outlined),
              selectedIcon: const Icon(Icons.mosque),
              label: l10n.navPrayer,
            ),
            NavigationDestination(
              icon: const Icon(CupertinoIcons.creditcard),
              selectedIcon: const Icon(CupertinoIcons.creditcard_fill),
              label: l10n.navKhata,
            ),
            NavigationDestination(
              icon: const Icon(CupertinoIcons.person_2),
              selectedIcon: const Icon(CupertinoIcons.person_2_fill),
              label: l10n.udhaarTitle,
            ),
            NavigationDestination(
              icon: const Icon(CupertinoIcons.checkmark_circle),
              selectedIcon: const Icon(CupertinoIcons.checkmark_circle_fill),
              label: l10n.navTasks,
            ),
          ],
        ),
      ),
    );
  }
}
