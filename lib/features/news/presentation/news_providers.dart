import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';

import '../../../app/providers.dart';
import '../../../core/sync/sync_config.dart';
import '../data/article_repository.dart';
import '../data/news_repository.dart';
import '../domain/article.dart';

/// The public news server. It needs no key, so the news works without any setup.
final newsServer = Uri.parse('https://saathi-api.ikramahahmed177.workers.dev');

/// Overridden in tests.
final newsClientProvider = Provider<http.Client>((ref) {
  final client = http.Client();
  ref.onDispose(client.close);
  return client;
});

/// Opens a story on top of Saathi, so closing it returns to the list. Overridden in tests.
final openStoryProvider = Provider<Future<bool> Function(Uri)>(
  (ref) => (url) => launchUrl(url, mode: LaunchMode.inAppBrowserView),
);

/// Today's list. Loaded again each time the screen opens; errors are not retried
/// automatically because the screen has its own button.
final newsProvider = FutureProvider.autoDispose<NewsResult>((ref) async {
  final repository = NewsRepository(
    ref.watch(newsClientProvider),
    PrefsKeyValueStore(ref.watch(sharedPreferencesProvider)),
  );
  return repository.load(newsServer);
}, retry: (_, _) => null);

/// The article behind a story's link. Empty when the site does not allow reading it here.
final articleProvider = FutureProvider.autoDispose.family<List<ArticleBlock>, Uri>(
  (ref, url) => ArticleRepository(ref.watch(newsClientProvider)).load(url),
  retry: (_, _) => null,
);
