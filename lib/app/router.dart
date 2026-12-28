import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../features/classes/presentation/classes_screen.dart';
import '../features/prayer/domain/entities/prayer_name.dart';
import '../features/dashboard/presentation/screens/dashboard_screen.dart';
import '../features/prayer/presentation/screens/home_screen.dart';
import '../features/prayer/presentation/screens/monthly_timetable_screen.dart';
import '../features/prayer/presentation/screens/onboarding_screen.dart';
import '../features/prayer/presentation/screens/permission_guide_screen.dart';
import '../features/prayer/presentation/screens/qaza_screen.dart';
import '../features/prayer/presentation/screens/qibla_screen.dart';
import '../features/backup/backup_screen.dart';
import '../features/prayer/presentation/screens/settings_screen.dart';
import '../features/prayer/presentation/screens/setup_check_screen.dart';
import '../features/prayer/presentation/screens/tracker_screen.dart';
import '../features/prayer/presentation/screens/ramadan_imsakiya_screen.dart';
import '../features/prayer/presentation/screens/verify_screen.dart';
import '../features/khata/presentation/screens/khata_screen.dart';
import '../features/khata/presentation/screens/monthly_summary_screen.dart';
import '../features/tasks/presentation/screens/tasks_screen.dart';
import '../features/udhaar/presentation/screens/udhaar_list_screen.dart';
import '../features/khata/presentation/screens/accounts_screen.dart';
import '../features/dashboard/presentation/quick_add_focus.dart';
import '../features/review/presentation/weekly_review_screen.dart';
import '../features/khata/presentation/screens/goals_screen.dart';
import '../features/prayer/presentation/screens/roza_screen.dart';
import '../features/vault/presentation/screens/vault_screen.dart';
import '../features/share/presentation/share_screen.dart';
import '../features/models/presentation/models_screen.dart';
import '../features/news/presentation/news_screen.dart';
import '../features/terms/presentation/terms_providers.dart';
import '../features/terms/presentation/terms_screen.dart';
import 'app_shell.dart';

part 'router.g.dart';

/// Opens [location] with Home under it, so Back has somewhere to go when the app was
/// started by a notification.
void openOnHome(GoRouter router, String location) {
  router.go(Routes.home);
  router.push(location);
}

abstract final class Routes {
  static const home = '/';
  static const prayer = '/prayer';
  static const tracker = '/tracker';
  static const qaza = '/qaza';
  static const monthly = '/monthly';
  static const qibla = '/qibla';
  static const khata = '/khata';
  static const udhaar = '/udhaar';
  static const settings = '/settings';
  static const backup = '/backup';
  static const onboarding = '/onboarding';
  static const oemGuide = '/oem-guide';
  static const verify = '/verify';
  static const setupCheck = '/setup-check';
  static const imsakiya = '/imsakiya';
  static const monthlySummary = '/monthly-summary';
  static const tasks = '/tasks';
  static const vault = '/vault';
  static const roza = '/roza';
  static const goals = '/goals';
  static const accounts = '/accounts';
  static const review = '/review';
  static const quickAdd = '/quick-add';
  static const share = '/share';
  static const news = '/news';
  static const models = '/models';
  static const terms = '/terms';
  static const classes = '/classes';
}

/// The first route to show. Overridden in `main()` once onboarding state is known.
@Riverpod(keepAlive: true)
String initialRoute(Ref ref) => Routes.home;

final GlobalKey<NavigatorState> _rootKey = GlobalKey<NavigatorState>(debugLabel: 'root');

@Riverpod(keepAlive: true)
GoRouter router(Ref ref) {
  return GoRouter(
    navigatorKey: _rootKey,
    initialLocation: ref.watch(initialRouteProvider),
    routes: [
      GoRoute(path: Routes.onboarding, builder: (_, _) => const OnboardingScreen()),
      GoRoute(path: Routes.oemGuide, builder: (_, _) => const PermissionGuideScreen()),
      GoRoute(path: Routes.qaza, builder: (_, _) => const QazaScreen()),
      GoRoute(path: Routes.tracker, builder: (_, _) => const TrackerScreen()),
      GoRoute(path: Routes.monthly, builder: (_, _) => const MonthlyTimetableScreen()),
      GoRoute(path: Routes.qibla, builder: (_, _) => const QiblaScreen()),
      GoRoute(path: Routes.imsakiya, builder: (_, _) => const RamadanImsakiyaScreen()),
      GoRoute(path: Routes.setupCheck, builder: (_, _) => const SetupCheckScreen()),
      GoRoute(path: Routes.monthlySummary, builder: (_, _) => const MonthlySummaryScreen()),
      GoRoute(path: Routes.vault, builder: (_, _) => const VaultScreen()),
      GoRoute(path: Routes.roza, builder: (_, _) => const RozaScreen()),
      GoRoute(path: Routes.goals, builder: (_, _) => const GoalsScreen()),
      GoRoute(path: Routes.accounts, builder: (_, _) => const AccountsScreen()),
      GoRoute(path: Routes.quickAdd, builder: (_, _) => const QuickAddEntry()),
      GoRoute(
        path: Routes.share,
        builder: (_, state) => ShareScreen(text: state.extra is String ? state.extra! as String : ''),
      ),
      GoRoute(path: Routes.news, builder: (_, _) => const NewsScreen()),
      GoRoute(path: Routes.models, builder: (_, _) => const ModelsScreen()),
      GoRoute(path: Routes.terms, builder: (_, state) => TermsScreen(track: state.uri.queryParameters['track'] == 'devops' ? TermTrack.devops : TermTrack.ai)),
      GoRoute(path: Routes.classes, builder: (_, _) => const ClassesScreen()),
      GoRoute(path: Routes.review, builder: (_, _) => const WeeklyReviewScreen()),
      GoRoute(path: Routes.backup, builder: (_, _) => const BackupScreen()),
      GoRoute(path: Routes.settings, builder: (_, _) => const SettingsScreen()),
      GoRoute(
        path: Routes.verify,
        builder: (_, state) {
          final prayer = PrayerName.values
                  .where((p) => p.name == state.uri.queryParameters['prayer'])
                  .firstOrNull ??
              PrayerName.fajr;
          final date = DateTime.tryParse(state.uri.queryParameters['date'] ?? '') ?? DateTime.now();
          return VerifyScreen(
            prayer: prayer,
            date: DateTime(date.year, date.month, date.day),
            isTest: state.uri.queryParameters['test'] == '1',
          );
        },
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => AppShell(shell: shell),
        branches: [
          StatefulShellBranch(routes: [
            GoRoute(path: Routes.home, builder: (_, _) => const DashboardScreen()),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
              path: Routes.prayer,
              builder: (_, state) => HomeScreen(
                highlight: PrayerName.values
                    .where((p) => p.name == state.uri.queryParameters['highlight'])
                    .firstOrNull,
              ),
            ),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(path: Routes.khata, builder: (_, _) => const KhataScreen()),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(path: Routes.udhaar, builder: (_, _) => const UdhaarListScreen()),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(path: Routes.tasks, builder: (_, _) => const TasksScreen()),
          ]),
        ],
      ),
    ],
  );
}
