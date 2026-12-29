import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/feature_card.dart';
import '../../../core/widgets/grouped_list.dart';
import '../../../l10n/app_localizations.dart';
import 'article_screen.dart';
import 'news_providers.dart';

/// Tech news on the Home screen: the first unread stories of the newest day.
class NewsHomeCard extends ConsumerWidget {
  const NewsHomeCard({super.key});

  static const _shown = 3;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final t = AppTokens.of(context);
    final list = ref.watch(savedNewsProvider).value;
    final marks = ref.watch(newsMarksProvider);
    final day = list?.days.firstOrNull;
    final unread = [
      for (final item in list?.items ?? const [])
        if (item.date == day && !marks.isRead(item)) item,
    ];

    return FeatureCard(
      sign: FeatureSign.news,
      title: l10n.newsTitle,
      onTap: () => context.push(Routes.news),
      trailing: TextButton(
        onPressed: () => context.push(Routes.news),
        child: Text(unread.isEmpty ? l10n.todaySeeAll : l10n.newsUnreadCount('${unread.length}')),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (unread.isEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: Space.m),
              child: Text(
                list == null ? l10n.newsHomeEmpty : l10n.newsAllRead,
                style: text.bodyMedium?.copyWith(color: t.secondaryLabel),
              ),
            ),
          for (final (i, item) in unread.take(_shown).indexed) ...[
            if (i > 0) const Divider(height: 1),
            // Headlines are English, so they read left to right in every app language.
            Directionality(
              textDirection: TextDirection.ltr,
              child: PlainRow(title: item.title, subtitle: item.topic, onTap: () => openArticle(context, item)),
            ),
          ],
        ],
      ),
    );
  }
}
