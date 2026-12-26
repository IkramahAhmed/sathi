import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart' show DateFormat;

import '../../../app/providers.dart';
import '../../../app/router.dart';
import '../../../core/net/saved_download.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/grouped_list.dart';
import '../../../core/widgets/large_title_page.dart';
import '../../../l10n/app_localizations.dart';
import '../../prayer/presentation/l10n_helpers.dart';
import '../data/news_repository.dart';
import '../domain/news.dart';
import 'article_screen.dart';
import 'news_message.dart';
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
      } on DownloadException {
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
          NewsMessage(
            icon: CupertinoIcons.wifi_slash,
            text: switch (error) {
              DownloadException() => l10n.newsUnavailable,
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
    if (result.list.items.isEmpty) return [NewsMessage(icon: CupertinoIcons.news, text: l10n.newsEmpty)];

    final now = ref.watch(clockProvider)();

    return [
      if (result.savedCopy)
        Padding(
          padding: const EdgeInsets.only(bottom: Space.m),
          child: Text(l10n.newsSavedCopy, style: Theme.of(context).textTheme.labelMedium),
        ),
      Card(
        margin: const EdgeInsets.only(bottom: Space.m),
        clipBehavior: Clip.antiAlias,
        child: GroupedRow(
          icon: CupertinoIcons.chart_bar_alt_fill,
          tint: AppTokens.of(context).tasksTint,
          label: l10n.modelsTitle,
          onTap: () => context.push(Routes.models),
        ),
      ),
      _Stories(list: result.list, now: now),
    ];
  }
}

/// The stories of one day, with a day switch and a row of topic filters above them.
class _Stories extends StatefulWidget {
  const _Stories({required this.list, required this.now});

  final NewsList list;
  final DateTime now;

  @override
  State<_Stories> createState() => _StoriesState();
}

class _StoriesState extends State<_Stories> {
  /// Null means the newest day.
  String? _day;
  String? _topic;

  String _dayName(String day) {
    final l10n = AppLocalizations.of(context);
    final date = DateTime.tryParse(day);
    if (date == null) return day;
    final now = widget.now;
    if (date == DateTime(now.year, now.month, now.day)) return l10n.khataToday;
    if (date == DateTime(now.year, now.month, now.day - 1)) return l10n.khataYesterday;
    return DateFormat.MMMMd(dateLocale(Localizations.localeOf(context))).format(date);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final days = widget.list.days;
    // A refresh can bring a list without the chosen day or topic.
    final at = days.contains(_day) ? days.indexOf(_day!) : 0;
    final items = days.isEmpty
        ? widget.list.items
        : [
            for (final item in widget.list.items)
              if (item.date == days[at]) item,
          ];
    final topics = {for (final item in items) ?item.topic};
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
        if (days.isNotEmpty)
          Row(
            children: [
              IconButton(
                tooltip: l10n.newsOlder,
                onPressed: at + 1 < days.length ? () => setState(() => _day = days[at + 1]) : null,
                icon: const Icon(Icons.chevron_left),
              ),
              Expanded(
                child: Column(
                  children: [
                    Text(_dayName(days[at]), style: text.titleMedium),
                    Text(l10n.newsCount('${items.length}'), style: text.labelMedium),
                  ],
                ),
              ),
              IconButton(
                tooltip: l10n.newsNewer,
                onPressed: at > 0 ? () => setState(() => _day = days[at - 1]) : null,
                icon: const Icon(Icons.chevron_right),
              ),
            ],
          ),
        const SizedBox(height: Space.s),
        if (topics.length > 1)
          Padding(
            padding: const EdgeInsets.only(bottom: Space.m),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  chip(l10n.filterAll, null),
                  for (final topic in topics) chip(topic, topic),
                ],
              ),
            ),
          ),
        for (final (i, item) in items.indexed)
          if (chosen == null || item.topic == chosen) _StoryCard(item: item, now: widget.now, lead: i == 0),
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

class _StoryCard extends StatelessWidget {
  const _StoryCard({required this.item, required this.now, required this.lead});

  final NewsItem item;
  final DateTime now;

  /// The day's most important story.
  final bool lead;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final t = AppTokens.of(context);

    String? age;
    final published = item.publishedAt;
    if (published != null) {
      final since = now.difference(published);
      age = since.inHours < 24
          ? l10n.newsHoursAgo('${since.inHours < 1 ? 1 : since.inHours}')
          : l10n.newsDaysAgo('${since.inDays}');
    }

    final topic = item.topic;
    final style = topic == null ? null : _topicStyle(topic, t);
    final summary = item.summary;

    return Card(
      margin: const EdgeInsets.only(bottom: Space.m),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Navigator.of(context).push<void>(
          MaterialPageRoute(builder: (_) => ArticleScreen(item: item)),
        ),
        child: Padding(
          padding: EdgeInsets.all(lead ? Space.xl : Space.l),
          // Headlines are English, so they read left to right in every app language.
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (topic != null && style != null) ...[
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Container(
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
                  ),
                  const SizedBox(height: Space.s),
                ],
                Text(item.title, style: lead ? text.titleLarge : text.titleMedium),
                if (summary != null) ...[
                  const SizedBox(height: Space.s),
                  Text(
                    summary,
                    maxLines: 7,
                    overflow: TextOverflow.ellipsis,
                    style: text.bodyMedium?.copyWith(color: t.secondaryLabel),
                  ),
                ],
                const SizedBox(height: Space.m),
                Row(
                  children: [
                    Expanded(child: Text([item.source, ?age].join(' · '), style: text.labelMedium)),
                    Icon(CupertinoIcons.chevron_forward, size: 16, color: t.tertiaryLabel),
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
