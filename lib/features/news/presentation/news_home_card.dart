import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router.dart';
import '../../../core/theme/app_tokens.dart';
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
    final scheme = Theme.of(context).colorScheme;
    final t = AppTokens.of(context);
    final list = ref.watch(savedNewsProvider).value;
    final marks = ref.watch(newsMarksProvider);
    final day = list?.days.firstOrNull;
    final unread = [
      for (final item in list?.items ?? const [])
        if (item.date == day && !marks.isRead(item)) item,
    ];

    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: () => context.push(Routes.news),
            child: Padding(
              padding: const EdgeInsets.all(Space.m),
              child: Row(
                children: [
                  Icon(CupertinoIcons.news, color: scheme.primary),
                  const SizedBox(width: Space.s),
                  Expanded(
                    child: Text(l10n.newsTitle, style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                  ),
                  if (unread.isNotEmpty)
                    Text(l10n.newsUnreadCount('${unread.length}'), style: text.labelMedium),
                  const SizedBox(width: Space.xs),
                  Icon(CupertinoIcons.chevron_forward, size: 16, color: t.tertiaryLabel),
                ],
              ),
            ),
          ),
          if (unread.isEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(Space.l, 0, Space.l, Space.l),
              child: Text(
                list == null ? l10n.newsHomeEmpty : l10n.newsAllRead,
                style: text.bodyMedium?.copyWith(color: t.secondaryLabel),
              ),
            ),
          for (final item in unread.take(_shown))
            InkWell(
              onTap: () => openArticle(context, item),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: Space.l, vertical: Space.s),
                // Headlines are English, so they read left to right in every app language.
                child: Directionality(
                  textDirection: TextDirection.ltr,
                  child: Text(item.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: text.bodyLarge),
                ),
              ),
            ),
          if (unread.isNotEmpty) const SizedBox(height: Space.s),
        ],
      ),
    );
  }
}
