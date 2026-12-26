import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart' show DateFormat;

import '../../../app/providers.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/large_title_page.dart';
import '../../../l10n/app_localizations.dart';
import '../../prayer/presentation/l10n_helpers.dart';
import '../data/news_repository.dart';
import '../domain/news.dart';
import 'news_providers.dart';

/// The daily tech news list. Stories are English; the screen around them is translated.
class NewsScreen extends ConsumerWidget {
  const NewsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final news = ref.watch(newsProvider);

    Future<void> reload() async {
      try {
        ref.invalidate(newsProvider);
        await ref.read(newsProvider.future);
      } on NewsException {
        // The screen shows the problem itself.
      }
    }

    return LargeTitlePage(
      title: l10n.newsTitle,
      showBack: true,
      onRefresh: reload,
      children: news.when(
        skipLoadingOnRefresh: true,
        loading: () => const [
          Padding(
            padding: EdgeInsets.only(top: 48),
            child: Center(child: CircularProgressIndicator()),
          ),
        ],
        error: (error, _) => [
          _Message(
            icon: CupertinoIcons.wifi_slash,
            text: switch (error) {
              NewsException() => l10n.newsUnavailable,
              _ => l10n.genericError,
            },
            onRetry: reload,
          ),
        ],
        data: (result) => _list(context, ref, result),
      ),
    );
  }

  List<Widget> _list(BuildContext context, WidgetRef ref, NewsResult result) {
    final l10n = AppLocalizations.of(context);
    if (result.list.items.isEmpty) return [_Message(icon: CupertinoIcons.news, text: l10n.newsEmpty)];

    final locale = dateLocale(Localizations.localeOf(context));
    final date = DateTime.tryParse(result.list.date ?? '');
    final caption = [
      if (date != null) DateFormat.MMMMd(locale).format(date),
      if (result.savedCopy) l10n.newsSavedCopy,
    ].join(' · ');
    final now = ref.watch(clockProvider)();

    return [
      if (caption.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(bottom: Space.m),
          child: Text(caption, style: Theme.of(context).textTheme.labelMedium),
        ),
      _Stories(items: result.list.items, now: now),
    ];
  }
}

class _Message extends StatelessWidget {
  const _Message({required this.icon, required this.text, this.onRetry});

  final IconData icon;
  final String text;
  final Future<void> Function()? onRetry;

  @override
  Widget build(BuildContext context) {
    final t = AppTokens.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 64),
      child: Column(
        children: [
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(color: t.fill, shape: BoxShape.circle),
            child: Icon(icon, size: 32, color: t.accent),
          ),
          const SizedBox(height: Space.l),
          Text(text, textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodyLarge),
          if (onRetry != null) ...[
            const SizedBox(height: Space.l),
            FilledButton(onPressed: onRetry, child: Text(AppLocalizations.of(context).retry)),
          ],
        ],
      ),
    );
  }
}

/// The stories, with a row of topic filters above them.
class _Stories extends StatefulWidget {
  const _Stories({required this.items, required this.now});

  final List<NewsItem> items;
  final DateTime now;

  @override
  State<_Stories> createState() => _StoriesState();
}

class _StoriesState extends State<_Stories> {
  String? _topic;

  @override
  Widget build(BuildContext context) {
    final topics = {for (final item in widget.items) ?item.topic};
    // A refresh can bring a list without the chosen topic.
    final chosen = topics.contains(_topic) ? _topic : null;

    Widget chip(String label, String? topic) => Padding(
      padding: const EdgeInsetsDirectional.only(end: Space.s),
      child: ChoiceChip(
        label: Text(label),
        selected: chosen == topic,
        showCheckmark: false,
        shape: AppShape.chip,
        onSelected: (_) => setState(() => _topic = topic),
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (topics.length > 1)
          Padding(
            padding: const EdgeInsets.only(bottom: Space.m),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  chip(AppLocalizations.of(context).filterAll, null),
                  for (final topic in topics) chip(topic, topic),
                ],
              ),
            ),
          ),
        for (var i = 0; i < widget.items.length; i++)
          if (chosen == null || widget.items[i].topic == chosen)
            _StoryCard(rank: i + 1, item: widget.items[i], now: widget.now),
      ],
    );
  }
}

/// The icon and color that mark a topic sent by the server.
(IconData, Color) _topicStyle(String topic, AppTokens t) => switch (topic) {
  'AI models' => (CupertinoIcons.sparkles, t.tasksTint),
  'AI agents' => (CupertinoIcons.person_2, t.vaultTint),
  'AGI and ASI' => (CupertinoIcons.lightbulb, t.rozaTint),
  'Robotics' => (CupertinoIcons.gear, t.udhaarTint),
  'Layoffs and jobs' => (CupertinoIcons.briefcase, t.negative),
  'Tech market' => (CupertinoIcons.chart_bar, t.moneyTint),
  'AI security' => (CupertinoIcons.shield, t.negative),
  'Developer tools' => (CupertinoIcons.chevron_left_slash_chevron_right, t.reviewTint),
  'AI chips' => (CupertinoIcons.bolt, t.prayerTint),
  _ => (CupertinoIcons.news, t.accent),
};

class _StoryCard extends ConsumerWidget {
  const _StoryCard({required this.rank, required this.item, required this.now});

  final int rank;
  final NewsItem item;
  final DateTime now;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final t = AppTokens.of(context);
    final lead = rank == 1;

    String? age;
    final published = item.publishedAt;
    if (published != null) {
      final since = now.difference(published);
      age = since.inHours < 24
          ? l10n.newsHoursAgo('${since.inHours < 1 ? 1 : since.inHours}')
          : l10n.newsDaysAgo('${since.inDays}');
    }

    Future<void> open() async {
      final messenger = ScaffoldMessenger.of(context);
      var opened = false;
      try {
        opened = await ref.read(openStoryProvider)(item.url);
      } on Exception {
        // Reported below.
      }
      if (!opened) messenger.showSnackBar(SnackBar(content: Text(l10n.newsOpenFailed)));
    }

    final topic = item.topic;
    final style = topic == null ? null : _topicStyle(topic, t);
    final summary = item.summary;

    return Card(
      margin: const EdgeInsets.only(bottom: Space.m),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: open,
        child: Padding(
          padding: EdgeInsets.all(lead ? Space.xl : Space.l),
          // Headlines are English, so they read left to right in every app language.
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Text('#$rank', style: text.titleSmall?.copyWith(color: t.accent)),
                    const SizedBox(width: Space.s),
                    if (topic != null && style != null)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: Space.s, vertical: Space.xs),
                        decoration: ShapeDecoration(
                          color: style.$2.withValues(alpha: 0.14),
                          shape: AppShape.chip,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(style.$1, size: 13, color: style.$2),
                            const SizedBox(width: Space.xs),
                            Text(topic, style: text.labelSmall?.copyWith(color: t.label)),
                          ],
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: Space.s),
                Text(item.title, style: lead ? text.titleLarge : text.titleMedium),
                if (summary != null) ...[
                  const SizedBox(height: Space.s),
                  Text(
                    summary,
                    maxLines: lead ? 4 : 3,
                    overflow: TextOverflow.ellipsis,
                    style: text.bodyMedium?.copyWith(color: t.secondaryLabel),
                  ),
                ],
                const SizedBox(height: Space.m),
                Row(
                  children: [
                    Expanded(child: Text([item.source, ?age].join(' · '), style: text.labelMedium)),
                    Icon(CupertinoIcons.arrow_up_right, size: 16, color: t.tertiaryLabel),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
