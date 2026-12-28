import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:saathi/app/router.dart';
import 'package:saathi/core/widgets/large_title_page.dart';

void main() {
  testWidgets('Back works on a page opened from a notification', (tester) async {
    final router = GoRouter(
      initialLocation: Routes.settings,
      routes: [
        GoRoute(path: Routes.home, builder: (_, _) => const Text('HOME')),
        GoRoute(path: Routes.settings, builder: (_, _) => const Text('SETTINGS')),
        GoRoute(
          path: Routes.verify,
          builder: (_, s) => LargeTitlePage(title: 'Check ${s.uri.query}', showBack: true, children: const []),
        ),
      ],
    );
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    openOnHome(router, '${Routes.verify}?prayer=isha&test=1');
    await tester.pumpAndSettle();
    expect(find.text('Check prayer=isha&test=1'), findsWidgets);

    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(find.text('HOME'), findsOneWidget);
  });
}
