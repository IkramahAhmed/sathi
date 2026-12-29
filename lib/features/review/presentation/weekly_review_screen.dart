import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart' show DateFormat, NumberFormat;

import '../../../l10n/app_localizations.dart';
import '../../khata/presentation/providers/khata_providers.dart';
import '../../prayer/presentation/l10n_helpers.dart';
import '../domain/weekly_review.dart';
import 'review_providers.dart';
import '../../../core/widgets/large_title_page.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/feature_card.dart';
import '../../prayer/presentation/providers/prayer_providers.dart' show todayDateProvider;
import '../../stars/stars.dart';

class WeeklyReviewScreen extends ConsumerWidget {
  const WeeklyReviewScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final review = ref.watch(weeklyReviewProvider);
    final stars = ref.watch(weekStarsProvider);
    final total = stars.fold(0, (a, b) => a + b);
    final today = ref.watch(todayDateProvider);
    final dayName = DateFormat.E(dateLocale(Localizations.localeOf(context)));

    return LargeTitleScaffold(
      title: l10n.reviewTitle,
      showBack: true,
      top: SkyTop(
        figure: BigFigure.of('$total', after: l10n.starsUnit(total)),
        sentence: Text(l10n.starsWeek),
        scene: WavesScene(stars),
        labels: [
          for (final (i, count) in stars.indexed)
            SkyLabel(dayName.format(DateTime(today.year, today.month, today.day - 6 + i)), '$count'),
        ],
        rule: '${l10n.starsHint}.',
      ),
      body: review.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, __) => Center(child: Text(l10n.genericError)),
        data: (r) => _Review(review: r),
      ),
    );
  }
}

class _Review extends ConsumerWidget {
  const _Review({required this.review});

  final WeeklyReview review;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final locale = dateLocale(Localizations.localeOf(context));
    final fmt = NumberFormat('#,##0', 'en');
    final day = DateFormat.MMMd(locale);
    final r = review;

    Widget section(String title, List<Widget> children, {FeatureSign? sign, IconData? icon}) => Padding(
      padding: const EdgeInsets.only(bottom: Space.m),
      child: FeatureCard(
        sign: sign,
        icon: icon,
        title: title,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: children),
      ),
    );

    Widget line(String value, {Color? color, bool bold = false}) => Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Text(value,
              style: text.bodyLarge?.copyWith(color: color, fontWeight: bold ? FontWeight.w700 : null)),
        );

    final children = <Widget>[
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Text(
          l10n.reviewRange(day.format(r.from), day.format(r.to)),
          style: text.labelLarge?.copyWith(color: scheme.onSurfaceVariant),
        ),
      ),
    ];

    if (r.isEmpty) {
      children.add(Padding(
        padding: const EdgeInsets.only(top: 32),
        child: Text(l10n.reviewEmpty,
            textAlign: TextAlign.center,
            style: text.bodyLarge?.copyWith(color: scheme.onSurfaceVariant)),
      ));
    }

    if (r.hasMoney) {
      final up = r.change > 0;
      final amount = fmt.format(r.change.abs());
      final percent = r.percent?.abs().round();
      final String vsLast;
      if (r.change == 0) {
        vsLast = l10n.reviewSameAsBefore;
      } else if (percent == null) {
        vsLast = l10n.reviewMoreNoPercent(amount);
      } else {
        vsLast = up ? l10n.reviewMoreThanBefore(amount, '$percent') : l10n.reviewLessThanBefore(amount, '$percent');
      }
      final catalog = ref.watch(categoryCatalogProvider);
      children.add(section(l10n.todayMoney, [
        line(l10n.reviewSpent(fmt.format(r.spent)), bold: true),
        line(vsLast, color: r.change == 0 ? scheme.onSurfaceVariant : up ? scheme.error : AppTokens.of(context).positive),
        if (r.biggestRiseKey != null)
          line(l10n.trendBiggestRise(catalog.resolve(r.biggestRiseKey!).label(l10n), fmt.format(r.biggestRise)),
              color: scheme.onSurfaceVariant),
      ], sign: FeatureSign.khata));
    }

    if (r.hasPrayers) {
      children.add(section(l10n.reviewPrayers, [
        line(l10n.reviewPrayed('${r.prayed}', '${r.possible}'), bold: true),
        LinearProgressIndicator(
          value: r.possible == 0 ? 0 : r.prayed / r.possible,
          minHeight: 8,
          borderRadius: BorderRadius.circular(4),
        ),
        if (r.weakest != null) ...[
          const SizedBox(height: 8),
          line(
            l10n.trackerWeakest(prayerLabel(l10n, r.weakest!), '${r.weakestDone}', '${r.countedDays}'),
            color: scheme.error,
          ),
        ],
      ], sign: FeatureSign.prayer));
    }

    if (r.hasTasks) {
      children.add(section(l10n.navTasks, [
        line(l10n.reviewTasksDone('${r.tasksDone}'), bold: true),
        line(
          r.tasksOverdue == 0 ? l10n.reviewNoOverdue : l10n.reviewTasksOverdue('${r.tasksOverdue}'),
          color: r.tasksOverdue == 0 ? AppTokens.of(context).positive : scheme.error,
        ),
      ], sign: FeatureSign.tasks));
    }

    if (r.hasFasts) {
      children.add(section(l10n.toolRoza, [
        line(l10n.reviewFastsKept('${r.fastsKept}', '${r.fastsMissed}'), bold: true),
      ], icon: CupertinoIcons.moon));
    }

    if (r.hasDebts) {
      children.add(section(l10n.reviewDebts, [
        if (r.owedToMe > 0) line(l10n.reviewOwedToMe(fmt.format(r.owedToMe)), color: AppTokens.of(context).positive, bold: true),
        if (r.iOwe > 0) line(l10n.reviewIOwe(fmt.format(r.iOwe)), color: scheme.error, bold: true),
        for (final d in r.dues)
          line(
            '${d.theyOweMe ? l10n.todayDueTheyOwe(d.contact.name, fmt.format(d.amount)) : l10n.todayDueYouOwe(d.contact.name, fmt.format(d.amount))}'
            ' · ${d.daysLeft < 0 ? l10n.todayDueLate('${-d.daysLeft}') : d.daysLeft == 0 ? l10n.todayDueToday : d.daysLeft == 1 ? l10n.todayDueTomorrow : l10n.todayDueInDays('${d.daysLeft}')}',
            color: d.daysLeft < 0 ? scheme.error : scheme.onSurfaceVariant,
          ),
      ], sign: FeatureSign.udhaar));
    }

    return ListView(padding: const EdgeInsets.fromLTRB(Space.xl, 0, Space.xl, 32), children: children);
  }
}
