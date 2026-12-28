import 'dart:convert';

import 'news.dart';

/// Where the marks are kept. The app's backup includes the preferences.
const newsMarksKey = 'news_marks';

/// What the user did with the stories: read, starred or pinned them.
///
/// Starred and pinned stories are kept whole, because the server's list only goes
/// back seven days.
class NewsMarks {
  const NewsMarks({this.read = const {}, this.starred = const [], this.pinned = const []});

  /// Reads saved marks. Anything unreadable is skipped, never thrown.
  factory NewsMarks.decode(String? saved) {
    if (saved == null) return const NewsMarks();
    try {
      final json = jsonDecode(saved) as Map<String, dynamic>;
      List<NewsItem> items(String key) => [for (final raw in json[key] as List<dynamic>) ?NewsItem.fromJson(raw)];
      return NewsMarks(
        read: {for (final url in (json['read'] as List<dynamic>).whereType<String>()) Uri.parse(url)},
        starred: items('starred'),
        pinned: items('pinned'),
      );
    } on Object {
      return const NewsMarks();
    }
  }

  /// Oldest first. Old ones are dropped, see [withRead].
  final Set<Uri> read;

  /// Newest first.
  final List<NewsItem> starred;
  final List<NewsItem> pinned;

  /// More than the server ever sends for seven days.
  static const _readLimit = 600;

  String encode() => jsonEncode({
    'read': [for (final url in read) '$url'],
    'starred': starred,
    'pinned': pinned,
  });

  bool isRead(NewsItem item) => read.contains(item.url);
  bool isStarred(NewsItem item) => starred.any((s) => s.url == item.url);
  bool isPinned(NewsItem item) => pinned.any((p) => p.url == item.url);

  /// The stories whose articles stay on the phone after they leave the list.
  Set<Uri> get kept => {for (final item in starred) item.url, for (final item in pinned) item.url};

  NewsMarks withRead(NewsItem item) {
    final all = {...read, item.url};
    return NewsMarks(
      read: all.skip(all.length > _readLimit ? all.length - _readLimit : 0).toSet(),
      starred: starred,
      pinned: pinned,
    );
  }

  NewsMarks withUnread(NewsItem item) =>
      NewsMarks(read: {...read}..remove(item.url), starred: starred, pinned: pinned);

  NewsMarks toggleStar(NewsItem item) => NewsMarks(read: read, starred: _toggle(starred, item), pinned: pinned);

  NewsMarks togglePin(NewsItem item) => NewsMarks(read: read, starred: starred, pinned: _toggle(pinned, item));

  static List<NewsItem> _toggle(List<NewsItem> items, NewsItem item) {
    final without = [
      for (final i in items)
        if (i.url != item.url) i,
    ];
    return without.length < items.length ? without : [item, ...items];
  }
}
