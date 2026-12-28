import 'dart:convert';

import 'package:http/http.dart' as http;

/// Nothing could be downloaded.
class DownloadException implements Exception {
  const DownloadException();
}

/// Downloads public JSON and keeps the last good copy on the phone.
/// Nothing about the user is sent.
class SavedDownload<T> {
  SavedDownload(
    this._client, {
    required this.read,
    required this.write,
    required this.path,
    required this.fromJson,
    required this.isEmpty,
    this.query,
    this.timeout = const Duration(seconds: 15),
  });

  final http.Client _client;

  /// Where the last good reply is kept.
  final String? Function() read;
  final Future<void> Function(String body) write;

  /// Added to the server address, for example `/v1/news`.
  final String path;
  final Map<String, String>? query;
  final T Function(Map<String, dynamic>) fromJson;

  /// An empty saved copy is not worth showing.
  final bool Function(T) isEmpty;
  final Duration timeout;

  /// The server's reply, or the saved one when it cannot be reached.
  Future<({T value, bool savedCopy})> load(Uri server) async {
    try {
      return (value: await fetch(server), savedCopy: false);
    } on DownloadException {
      final copy = saved();
      if (copy == null) rethrow;
      return (value: copy, savedCopy: true);
    }
  }

  /// The server's reply. Throws [DownloadException] when it cannot be reached.
  Future<T> fetch(Uri server) async {
    try {
      final base = server.path.replaceAll(RegExp(r'/+$'), '');
      final response = await _client
          .get(server.replace(path: '$base$path', queryParameters: query), headers: {'accept': 'application/json'}).timeout(timeout);
      if (response.statusCode == 200) {
        final body = utf8.decode(response.bodyBytes);
        final value = _parse(body);
        // An empty reply must not replace a good copy.
        if (!isEmpty(value)) await write(body);
        return value;
      }
    } on Exception {
      // Offline, too slow or an unreadable reply.
    }
    throw const DownloadException();
  }

  T _parse(String body) {
    try {
      return fromJson(jsonDecode(body) as Map<String, dynamic>);
    } on TypeError {
      throw const FormatException('Unexpected reply');
    }
  }

  /// The last good reply, or null when there is none worth showing.
  T? saved() {
    final body = read();
    if (body == null) return null;
    try {
      final value = _parse(body);
      return isEmpty(value) ? null : value;
    } on FormatException {
      return null;
    }
  }
}
