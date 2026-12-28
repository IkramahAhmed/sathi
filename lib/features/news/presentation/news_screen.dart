import 'dart:math' as math;

import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart' show DateFormat;

import '../../../app/providers.dart';
import '../../../app/router.dart';
import '../../../core/net/saved_download.dart';
import '../../../core/notifications/morning_reminder.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/utils/text_format.dart';
import '../../../core/widgets/grouped_list.dart';
import '../../../core/sky/examples.dart';
import '../../../core/widgets/large_title_page.dart';
import '../../../core/widgets/sky_button.dart';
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
      top: _sky(l10n, news.value?.list, ref.watch(newsMarksProvider)),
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
      GroupedRow(label: l10n.modelsTitle, onTap: () => context.push(Routes.models)),
      const Divider(height: 1),
      _Stories(list: result.list, now: now),
    ];
  }
}

/// Six stories of the newest day as birds. When all six are read, the next six land.
SkyTop _sky(AppLocalizations l10n, NewsList? list, NewsMarks marks) {
  final day = list?.days.firstOrNull;
  final items = [
    for (final item in list?.items ?? const <NewsItem>[])
      if (item.date == day) item,
  ];
  final unread = items.where((i) => !marks.isRead(i)).length;
  final first = items.indexWhere((i) => !marks.isRead(i));
  final from = first < 0 ? math.max(0, (items.length - 1) ~/ 6 * 6) : first ~/ 6 * 6;
  final shown = items.skip(from).take(6).toList();
  return SkyTop(
    figure: BigFigure.of('$unread', after: l10n.newsUnit),
    sentence: Text(items.isNotEmpty && unread == 0 ? l10n.newsAllFlown : l10n.newsBirds),
    scene: BirdsScene([for (final item in shown) marks.isRead(item)]),
    labels: [
      for (final item in shown)
        SkyLabel(_shortTopic(item), marks.isRead(item) ? l10n.newsRead : l10n.newsNew),
    ],
    rule: l10n.ruleNews,
    example: SkyExamples.news(l10n),
  );
}

/// The server's topic in one short word, to fit under a bird.
String _shortTopic(NewsItem item) => switch (item.topic) {
  'AI models' => 'Models',
  'AI agents' => 'Agents',
  'AGI and ASI' => 'AGI',
  'Robotics' => 'Robots',
  'Layoffs and jobs' => 'Jobs',
  'Tech market' => 'Market',
  'AI security' => 'Safety',
  'Developer tools' => 'Tools',
  'AI chips' => 'Chips',
  final topic? => firstWord(topic),
  null => 'Tech',
};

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

class _StoryCard extends ConsumerWidget {
  const _StoryCard({required this.item, required this.marks, required this.now, this.lead = false});

  final NewsItem item;
  final NewsMarks marks;
  final DateTime now;

  /// The day's most important story.
  final bool lead;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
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
    final summary = item.summary;
    final read = marks.isRead(item);

    return DecoratedBox(
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: t.separator))),
      child: InkWell(
        onTap: () => openArticle(context, item),
        // Headlines are English, so they read left to right in every app language.
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: Padding(
            padding: const EdgeInsets.only(top: Space.l, bottom: Space.s),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (topic != null) ...[
                  Text(topic, style: text.labelMedium?.copyWith(color: t.accent)),
                  const SizedBox(height: Space.xs),
                ],
                Text(
                  item.title,
                  style: (lead ? text.titleLarge : text.titleMedium)?.copyWith(
                    color: read ? t.secondaryLabel : null,
                    fontFeatures: AppTypography.reading,
                  ),
                ),
                if (summary != null) ...[
                  const SizedBox(height: Space.xs),
                  Text(
                    summary,
                    maxLines: 7,
                    overflow: TextOverflow.ellipsis,
                    style: text.bodyMedium?.copyWith(color: t.secondaryLabel, fontFeatures: AppTypography.reading),
                  ),
                ],
                const SizedBox(height: Space.s),
                Text([if (read) l10n.newsRead, item.source, ?age].join(' · '), style: text.labelMedium),
                const SizedBox(height: Space.xs),
                // On a narrow phone the star and pin move to a second line.
                Wrap(
                  spacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    _CardButton(
                      icon: read ? CupertinoIcons.checkmark_circle_fill : CupertinoIcons.checkmark_circle,
                      iconColor: read ? t.sun : null,
                      label: read ? l10n.newsRead : l10n.newsMarkRead,
                      tooltip: read ? l10n.newsMarkUnread : l10n.newsMarkRead,
                      onPressed: () => ref.read(newsMarksProvider.notifier).toggleRead(item),
                    ),
                    _CardButton(
                      icon: CupertinoIcons.share,
                      label: l10n.newsShare,
                      tooltip: l10n.newsShare,
                      onPressed: () => ref.read(shareStoryProvider)(item),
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

/// A small button with an icon and a word, under a story.
class _CardButton extends StatelessWidget {
  const _CardButton({
    required this.icon,
    required this.label,
    required this.tooltip,
    required this.onPressed,
    this.iconColor,
  });

  final IconData icon;
  final Color? iconColor;
  final String label;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: FilledButton.icon(
      style: quietButton(context).copyWith(
        minimumSize: const WidgetStatePropertyAll(Size(48, 40)),
        padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 11)),
        textStyle: WidgetStatePropertyAll(Theme.of(context).textTheme.titleSmall),
      ),
      onPressed: () {
        HapticFeedback.selectionClick();
        onPressed();
      },
      icon: Icon(icon, size: 18, color: iconColor),
      label: Text(label),
    ),
  );
}
