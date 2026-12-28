import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:saathi/core/storage/debug_leftovers.dart';

void main() {
  late Directory docs;
  setUp(() => docs = Directory.systemTemp.createTempSync('saathi_leftovers'));
  tearDown(() => docs.deleteSync(recursive: true));

  File put(String path) => File('${docs.path}/$path')
    ..createSync(recursive: true)
    ..writeAsStringSync('x');

  test('deletes only the debug assets and keeps all user data', () async {
    final keep = [put('saathi.sqlite'), put('receipts/receipt_1.jpg'), put('auto_backups/a.saathi')];
    put('flutter_assets/kernel_blob.bin');
    put('flutter_assets/fonts/x.otf');

    expect(await deleteDebugAssets(docs), isTrue);
    expect(Directory('${docs.path}/flutter_assets').existsSync(), isFalse);
    expect(keep.every((f) => f.existsSync()), isTrue);
    expect(await deleteDebugAssets(docs), isFalse);
  });

  test('leaves a folder without debug code alone', () async {
    final other = put('flutter_assets/something.txt');
    expect(await deleteDebugAssets(docs), isFalse);
    expect(other.existsSync(), isTrue);
  });
}
