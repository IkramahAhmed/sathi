import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../app/providers.dart';
import '../../../core/net/saved_download.dart';
import '../../../core/utils/logger.dart';
import '../data/article_repository.dart';
import '../data/news_repository.dart';
import '../data/news_store.dart';
import '../data/offline_news.dart';
import '../domain/article.dart';
import '../domain/news.dart';
import '../domain/news_marks.dart';

/// Overridden in tests.
final newsClientProvider = Provider<http.Client>((ref) {
  final client = http.Client();
  ref.onDispose(client.close);
  return client;
});

/// Opens a story on top of Saathi, so closing it returns to the list. Overridden in tests.
/// Opens the phone's share sheet. Overridden in tests.
final shareStoryProvider = Provider<Future<void> Function(NewsItem)>(
  (ref) => (item) => Share.share('${item.title}\n${item.url}', subject: item.title),
);

final openStoryProvider = Provider<Future<bool> Function(Uri)>(
  (ref) => (url) => launchUrl(url, mode: LaunchMode.inAppBrowserView),
);

/// The news kept on the phone. Null when the phone gives no folder: the news then
/// works online only. Overridden in tests.
final newsStoreProvider = FutureProvider<NewsStore?>((ref) async {
  try {
    return await NewsStore.open();
  } on Exception catch (error, stackTrace) {
    appLog.warning('No folder for offline news', error, stackTrace);
    return null;
  }
}, retry: (_, _) => null);

/// Null when nothing can be saved.
final offlineNewsProvider = FutureProvider<OfflineNews?>((ref) async {
  final store = await ref.watch(newsStoreProvider.future);
  return store == null ? null : OfflineNews(
          ref.watch(newsClientProvider),
          store,
          ref.watch(clockProvider),
          alsoKeep: () => ref.read(newsMarksProvider).kept,
        );
}, retry: (_, _) => null);

/// The copy on the phone, for the Home screen. Never downloads.
final savedNewsProvider = FutureProvider<NewsList?>((ref) async {
  final store = await ref.watch(newsStoreProvider.future);
  return NewsRepository(ref.watch(newsClientProvider), store).saved();
}, retry: (_, _) => null);

/// Read, starred and pinned stories.
final newsMarksProvider = NotifierProvider<NewsMarksNotifier, NewsMarks>(NewsMarksNotifier.new);

class NewsMarksNotifier extends Notifier<NewsMarks> {
  @override
  NewsMarks build() => NewsMarks.decode(ref.watch(sharedPreferencesProvider).getString(newsMarksKey));

  Future<void> markRead(NewsItem item) async {
    if (!state.isRead(item)) await _save(state.withRead(item));
  }

  Future<void> toggleRead(NewsItem item) =>
      _save(state.isRead(item) ? state.withUnread(item) : state.withRead(item));

  Future<void> toggleStar(NewsItem item) => _save(state.toggleStar(item));

  Future<void> togglePin(NewsItem item) => _save(state.togglePin(item));

  Future<void> _save(NewsMarks marks) async {
    state = marks;
    await ref.read(sharedPreferencesProvider).setString(newsMarksKey, marks.encode());
  }
}

/// What the screen shows.
class NewsResult {
  const NewsResult(this.list, {this.savedAt});

  final NewsList list;

  /// Set when the server could not be reached: [list] is the copy saved at this time.
  final DateTime? savedAt;
}

/// The news list. A saved copy shows at once and is replaced when the server answers,
/// so a slow connection never hides the news. Errors are not retried automatically
/// because the screen has its own button.
final newsProvider = AsyncNotifierProvider.autoDispose<NewsNotifier, NewsResult>(
  NewsNotifier.new,
  retry: (_, _) => null,
);

class NewsNotifier extends AsyncNotifier<NewsResult> {
  @override
  Future<NewsResult> build() async {
    final store = await ref.watch(newsStoreProvider.future);
    final saved = NewsRepository(ref.watch(newsClientProvider), store).saved();
    if (saved == null) return _download();
    unawaited(_update());
    return NewsResult(saved);
  }

  /// Asks the server again. Completes when it answered or could not be reached.
  Future<void> reload() async {
    if (state.hasValue && !state.hasError) return _update();
    ref.invalidateSelf();
    await future;
  }

  /// Replaces the list on the screen, keeping it there until then.
  Future<void> _update() async {
    await future;
    final result = await AsyncValue.guard(_download);
    if (ref.mounted) state = result;
  }

  Future<NewsResult> _download() async {
    final store = await ref.read(newsStoreProvider.future);
    final repository = NewsRepository(ref.read(newsClientProvider), store);
    final offline = ref.read(offlineNewsProvider.future);
    try {
      final list = await repository.fetch(newsServer);
      if (ref.mounted) ref.invalidate(savedNewsProvider);
      unawaited(offline.then((news) => news?.saveArticles(list)));
      return NewsResult(list);
    } on DownloadException {
      final saved = repository.saved();
      if (saved == null) rethrow;
      return NewsResult(saved, savedAt: store?.savedAt);
    }
  }
}

/// The article behind a story's link. Empty when the site does not allow reading it here.
final articleProvider = FutureProvider.autoDispose.family<List<ArticleBlock>, Uri>((ref, url) async {
  final client = ref.watch(newsClientProvider);
  return ArticleRepository(client, store: await ref.watch(newsStoreProvider.future)).load(url);
}, retry: (_, _) => null);
