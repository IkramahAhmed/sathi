import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../utils/logger.dart';

/// A debug build unpacks about 145 MB into `flutter_assets` in the documents folder, and
/// Android keeps it when a release build is installed over it. A release build never
/// reads it: its code and assets are inside the APK.
Future<void> removeDebugLeftovers() async {
  if (!kReleaseMode) return;
  try {
    await deleteDebugAssets(await getApplicationDocumentsDirectory());
  } catch (error, stackTrace) {
    appLog.warning('Debug leftovers could not be removed', error, stackTrace);
  }
}

/// Deletes only [documents]/flutter_assets, and only when it holds a debug build's code.
@visibleForTesting
Future<bool> deleteDebugAssets(Directory documents) async {
  final assets = Directory('${documents.path}/flutter_assets');
  if (!await File('${assets.path}/kernel_blob.bin').exists()) return false;
  await assets.delete(recursive: true);
  return true;
}
