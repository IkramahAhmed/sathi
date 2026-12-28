import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/widgets/large_title_page.dart';
import '../../../core/widgets/sky_button.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/article.dart';
import '../domain/news.dart';
import 'news_message.dart';
import 'news_providers.dart';

/// Opens [item] above the tab bar.
Future<void> openArticle(BuildContext context, NewsItem item) => Navigator.of(
  context,
  rootNavigator: true,
).push<void>(MaterialPageRoute(builder: (_) => ArticleScreen(item: item)));

/// The star and pin buttons of a story.
class StoryActions extends ConsumerWidget {
  const StoryActions({required this.item, this.color, super.key});

  final NewsItem item;

  /// For the sky bar, where the buttons are white.
  final Color? color;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final t = AppTokens.of(context);
    final marks = ref.watch(newsMarksProvider);
    final notifier = ref.read(newsMarksProvider.notifier);
    final starred = marks.isStarred(item);
    final pinned = marks.isPinned(item);

    Widget button(IconData icon, String tooltip, Color color, VoidCallback onPressed) => IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      icon: Icon(icon, size: 22, color: color),
    );

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        button(
          starred ? CupertinoIcons.star_fill : CupertinoIcons.star,
          starred ? l10n.newsUnstar : l10n.newsStar,
          starred ? t.sun : (color ?? t.secondaryLabel),
          () => notifier.toggleStar(item),
        ),
        button(
          pinned ? CupertinoIcons.pin_fill : CupertinoIcons.pin,
          pinned ? l10n.newsUnpin : l10n.newsPin,
          pinned ? (color ?? t.accent) : (color ?? t.secondaryLabel),
          () => notifier.togglePin(item),
        ),
      ],
    );
  }
}

/// The whole story in simple form, with a button to compare it with the original page.
class ArticleScreen extends ConsumerStatefulWidget {
  const ArticleScreen({required this.item, super.key});

  final NewsItem item;

  @override
  ConsumerState<ArticleScreen> createState() => _ArticleScreenState();
}

class _ArticleScreenState extends ConsumerState<ArticleScreen> {
  @override
  void initState() {
    super.initState();
    // Providers may not change while the page is being built.
    Future.microtask(() {
      if (mounted) ref.read(newsMarksProvider.notifier).markRead(widget.item);
    });
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final l10n = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final t = AppTokens.of(context);
    final summary = item.summary;

    final original = Padding(
      padding: const EdgeInsets.symmetric(vertical: Space.l),
      child: FilledButton.icon(
        style: quietButton(context),
        onPressed: () => openLink(context, ref, item.url),
        icon: const Icon(CupertinoIcons.globe, size: 18),
        label: Text(l10n.articleOriginal),
      ),
    );

    // What to show instead of the article, and why.
    List<Widget> shortVersion(String reason) => [
      if (summary != null) ...[
        const SizedBox(height: Space.l),
        Directionality(textDirection: TextDirection.ltr, child: Text(summary, style: text.bodyLarge)),
      ],
      const SizedBox(height: Space.l),
      Text(reason, style: text.bodyMedium?.copyWith(color: t.secondaryLabel)),
      original,
    ];

    return LargeTitlePage(
      title: l10n.newsTitle,
      showBack: true,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IosBarButton(
            icon: CupertinoIcons.share,
            tooltip: l10n.newsShare,
            onPressed: () => ref.read(shareStoryProvider)(item),
          ),
          StoryActions(item: item, color: Colors.white),
        ],
      ),
      // Stories are English, so they read left to right in every app language.
      children: [
        Directionality(
          textDirection: TextDirection.ltr,
          child: Text(item.title, style: text.headlineSmall),
        ),
        const SizedBox(height: Space.xs),
        Text('${item.source} · ${item.url.host.replaceFirst('www.', '')}', style: text.labelMedium),
        ...ref.watch(articleProvider(item.url)).when(
          loading: () => [
            original,
            const Padding(
              padding: EdgeInsets.only(top: Space.xl),
              child: Center(child: CircularProgressIndicator()),
            ),
          ],
          error: (_, _) => shortVersion(l10n.articleOffline),
          data: (blocks) => blocks.isEmpty
              ? shortVersion(l10n.articleBlocked)
              : [
                  original,
                  Directionality(
                    textDirection: TextDirection.ltr,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [for (final block in blocks) _Block(block)],
                    ),
                  ),
                  Text(l10n.articleNote, style: text.bodySmall?.copyWith(color: t.secondaryLabel)),
                  original,
                ],
        ),
      ],
    );
  }
}

class _Block extends StatelessWidget {
  const _Block(this.block);

  final ArticleBlock block;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final t = AppTokens.of(context);
    final body = text.bodyLarge?.copyWith(height: 1.5, fontFeatures: AppTypography.reading);
    return Padding(
      padding: const EdgeInsets.only(bottom: Space.l),
      child: switch (block.kind) {
        BlockKind.text => Text(block.text, style: body),
        BlockKind.heading => Text(block.text, style: text.titleLarge),
        BlockKind.bullet => Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [Text('•  ', style: body), Expanded(child: Text(block.text, style: body))],
        ),
        BlockKind.quote => Container(
          padding: const EdgeInsets.only(left: Space.m),
          decoration: BoxDecoration(border: Border(left: BorderSide(color: t.accent, width: 3))),
          child: Text(block.text, style: body?.copyWith(fontStyle: FontStyle.italic)),
        ),
        BlockKind.code => SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Text(block.text, style: text.bodySmall?.copyWith(fontFamily: 'monospace')),
        ),
      },
    );
  }
}
