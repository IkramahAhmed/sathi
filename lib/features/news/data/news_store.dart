import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path_provider/path_provider.dart';

import '../domain/article.dart';

/// The news kept on the phone for reading without internet.
///
/// These are plain files outside the preferences, so they do not slow the app's
/// start, do not make backups bigger, and the background task and the open app
/// always see the same copy.
class NewsStore {
  const NewsStore(this._folder);

  final Directory _folder;

  static Future<NewsStore> open() async =>
      NewsStore(Directory('${(await getApplicationSupportDirectory()).path}/news'));

  File get _list => File('${_folder.path}/list.json');

  File _article(Uri url) => File('${_folder.path}/article_${sha1.convert(utf8.encode('$url'))}.json');

  /// The last list the server sent, as it was sent.
  String? readList() => _read(_list);

  void writeList(String body) => _write(_list, body);

  /// When the list was saved. Null when there is none.
  DateTime? get savedAt => _list.existsSync() ? _list.lastModifiedSync() : null;

  /// Null when it was never saved. Empty when the website had no readable article.
  List<ArticleBlock>? readArticle(Uri url) {
    final body = _read(_article(url));
    if (body == null) return null;
    try {
      return [
        for (final raw in jsonDecode(body) as List<dynamic>)
          if (raw case [final String kind, final String text]) ArticleBlock(BlockKind.values.byName(kind), text),
      ];
    } on Object {
      return null;
    }
  }

  void writeArticle(Uri url, List<ArticleBlock> blocks) =>
      _write(_article(url), jsonEncode([for (final b in blocks) [b.kind.name, b.text]]));

  /// Deletes the articles of stories that are no longer in the list.
  void keepOnly(Iterable<Uri> urls) {
    final keep = {_list.path, for (final url in urls) _article(url).path};
    try {
      for (final file in _folder.listSync().whereType<File>()) {
        if (!keep.contains(file.path)) file.deleteSync();
      }
    } on FileSystemException {
      // Nothing saved yet, or the background task got there first.
    }
  }

  String? _read(File file) {
    try {
      return file.readAsStringSync();
    } on FileSystemException {
      return null;
    }
  }

  /// Writes beside the file and then swaps, so a stopped app never leaves half a file.
  void _write(File file, String body) {
    try {
      _folder.createSync(recursive: true);
      File('${file.path}.$pid.tmp')
        ..writeAsStringSync(body, flush: true)
        ..renameSync(file.path);
    } on FileSystemException {
      // A full phone: the news still shows, it is just not saved.
    }
  }
}
