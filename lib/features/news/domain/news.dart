/// One story of the daily tech news list.
class NewsItem {
  const NewsItem({
    required this.title,
    required this.url,
    required this.source,
    this.date,
    this.topic,
    this.summary,
    this.publishedAt,
  });

  final String title;
  final Uri url;
  final String source;

  /// The day whose list this story is in, `YYYY-MM-DD`.
  final String? date;
  final String? topic;
  final String? summary;
  final DateTime? publishedAt;

  /// Null without a title or a web link. [listDate] is used when it has no own date.
  static NewsItem? fromJson(Object? raw, {String? listDate}) {
    final item = raw as Map<String, dynamic>;
    final url = Uri.tryParse(item['url'] as String? ?? '');
    final title = item['title'] as String? ?? '';
    if (title.isEmpty || url == null || !(url.isScheme('https') || url.isScheme('http'))) return null;
    return NewsItem(
      title: title,
      url: url,
      source: item['source'] as String? ?? url.host,
      date: item['date'] as String? ?? listDate,
      topic: item['topic'] as String?,
      summary: item['summary'] as String?,
      publishedAt: DateTime.tryParse(item['publishedAt'] as String? ?? ''),
    );
  }

  Map<String, Object?> toJson() => {
    'title': title,
    'url': '$url',
    'source': source,
    'date': date,
    'topic': topic,
    'summary': summary,
    'publishedAt': publishedAt?.toIso8601String(),
  };
}

class NewsList {
  const NewsList({required this.date, required this.items});

  /// The day the server chose this list, `YYYY-MM-DD`. Null before its first run.
  final String? date;
  final List<NewsItem> items;

  /// The days that have stories, newest first.
  List<String> get days => {for (final item in items) ?item.date}.toList()..sort((a, b) => b.compareTo(a));

  /// Reads the `GET /v1/news` reply. Stories without a title or a web link are
  /// skipped. Throws when the reply does not have the expected shape.
  factory NewsList.fromJson(Map<String, dynamic> json) {
    final date = json['date'] as String?;
    final items = [for (final raw in json['items'] as List<dynamic>) ?NewsItem.fromJson(raw, listDate: date)];
    return NewsList(date: date, items: items);
  }
}
