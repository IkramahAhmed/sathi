import 'package:flutter/services.dart';

const _channel = MethodChannel('saathi/share');

/// Text other apps share to Saathi ("Share → Saathi"). [onText] is called for text that
/// arrived with the launch and for every later share while the app is open.
Future<void> listenForSharedText(void Function(String text) onText) async {
  _channel.setMethodCallHandler((call) async {
    if (call.method != 'shared') return;
    final text = call.arguments;
    if (text is String && text.trim().isNotEmpty) onText(text);
  });
  try {
    final first = await _channel.invokeMethod<String>('takeInitial');
    if (first != null && first.trim().isNotEmpty) onText(first);
  } on MissingPluginException {
    // Not on Android (or in a test): nothing was shared.
  } on PlatformException {
    // Treat a failed hand-over as "nothing shared"; the user can share again.
  }
}
