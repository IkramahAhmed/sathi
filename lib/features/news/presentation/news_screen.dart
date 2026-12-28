import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart' show DateFormat;

import '../../../app/providers.dart';
import '../../../app/router.dart';
import '../../../core/net/saved_download.dart';
import '../../../core/notifications/morning_reminder.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/utils/text_format.dart';
import '../../../core/widgets/grouped_list.dart';
import '../../../core/widgets/large_title_page.dart';
import '../../../core/widgets/morning_reminder_sheet.dart';
import '../../../l10n/app_localizations.dart';
import '../../prayer/presentation/l10n_helpers.dart';
import '../domain/news.dart';
import '../domain/news_marks.dart';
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
        await ref.read(newsProvider.notifier).reload();
      } on DownloadException {
        // The screen shows the problem itself.
      }
    }

    return LargeTitlePage(
      title: l10n.newsTitle,
      showBack: true,
      onRefresh: reload,
      trailing: MorningReminderBell(
        reminder: MorningReminder.news,
        hint: l10n.newsReminderHint,
        text: (title: l10n.newsNotifTitle, body: l10n.newsNotifBody),
      ),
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
    final savedAt = result.savedAt;

    return [
      if (savedAt != null)
        Padding(
          padding: const EdgeInsets.only(bottom: Space.m),
          child: Text(l10n.newsOffline(_savedTime(context, savedAt, now)), style: Theme.of(context).textTheme.labelMedium),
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

/// `7:05 AM`, with the date in front when it was not today.
String _savedTime(BuildContext context, DateTime savedAt, DateTime now) {
  final locale = Localizations.localeOf(context);
  final at = savedAt.toLocal();
  final today = now.toLocal();
  final time = formatTime12(at);
  final clock = locale.languageCode == 'ur' ? keepLtr(time) : time;
  if (DateTime(at.year, at.month, at.day) == DateTime(today.year, today.month, today.day)) return clock;
  return '${DateFormat.MMMd(dateLocale(locale)).format(at)}, $clock';
}

/// The stories of one day, with a day switch and a row of topic filters above them.
/// Which stories to show: everything of a day, a part of it, or the starred ones.
enum _Show { all, unread, starred }

class _Stories extends ConsumerStatefulWidget {
  const _Stories({required this.list, required this.now});

  final NewsList list;
  final DateTime now;

  @override
  ConsumerState<_Stories> createState() => _StoriesState();
}

class _StoriesState extends ConsumerState<_Stories> {
  /// Null means the newest day.
  String? _day;
  String? _topic;
  _Show _show = _Show.all;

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
    final marks = ref.watch(newsMarksProvider);
    final unread = items.where((i) => !marks.isRead(i)).length;
    final starredOnly = _show == _Show.starred;
    // Pinned stories stay on top of every day until they are unpinned.
    final pinned = _show == _Show.all && chosen == null ? marks.pinned : const <NewsItem>[];
    final shown = switch (_show) {
      _Show.starred => marks.starred,
      _Show.unread => items.where((i) => !marks.isRead(i)).toList(),
      _Show.all => [
        for (final item in items)
          if (chosen == null ? !marks.isPinned(item) : item.topic == chosen) item,
      ],
    };

    Widget chip(String label, {_Show show = _Show.all, String? topic}) => Padding(
      padding: const EdgeInsetsDirectional.only(end: Space.s),
      child: ChoiceChip(
        label: Text(label),
        selected: _show == show && chosen == topic,
        showCheckmark: false,
        shape: AppShape.chip,
        onSelected: (_) => setState(() {
          _show = show;
          _topic = topic;
        }),
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (days.isNotEmpty && !starredOnly)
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
                    Text('${l10n.newsCount('${items.length}')} · ${l10n.newsUnreadCount('$unread')}', style: text.labelMedium),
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
        Padding(
          padding: const EdgeInsets.only(bottom: Space.m),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                chip(l10n.filterAll),
                chip(l10n.newsUnread, show: _Show.unread),
                chip(l10n.newsStarred, show: _Show.starred),
                if (topics.length > 1)
                  for (final topic in topics) chip(topic, topic: topic),
              ],
            ),
          ),
        ),
        if (pinned.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsetsDirectional.only(start: Space.l, bottom: Space.s),
            child: Text(l10n.newsPinned, style: text.labelMedium),
          ),
          for (final item in pinned) _StoryCard(item: item, marks: marks, now: widget.now),
          const Divider(height: Space.xl),
        ],
        if (shown.isEmpty && pinned.isEmpty)
          NewsMessage(
            icon: starredOnly ? CupertinoIcons.star : CupertinoIcons.checkmark_circle,
            text: starredOnly ? l10n.newsNoStars : l10n.newsAllRead,
          ),
        for (final item in shown)
          _StoryCard(item: item, marks: marks, now: widget.now, lead: !starredOnly && item == items.first),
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
  const _StoryCard({required this.item, required this.marks, required this.now, this.lead = false});

  final NewsItem item;
  final NewsMarks marks;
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
    final read = marks.isRead(item);

    return Card(
      margin: const EdgeInsets.only(bottom: Space.m),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => openArticle(context, item),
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
                Text(
                  item.title,
                  style: (lead ? text.titleLarge : text.titleMedium)?.copyWith(color: read ? t.secondaryLabel : null),
                ),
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
                    Icon(
                      read ? CupertinoIcons.checkmark_alt : CupertinoIcons.circle_fill,
                      size: read ? 14 : 8,
                      color: read ? t.secondaryLabel : t.accent,
                      semanticLabel: read ? l10n.newsRead : l10n.newsUnread,
                    ),
                    const SizedBox(width: Space.s),
                    Expanded(
                      child: Text(
                        [if (read) l10n.newsRead, item.source, ?age].join(' · '),
                        style: text.labelMedium,
                      ),
                    ),
                    StoryActions(item: item),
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
