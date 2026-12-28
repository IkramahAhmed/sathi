import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saathi/core/backup/backup_restore_service.dart';
import 'package:saathi/core/storage/app_database.dart';
import 'package:sqlite3/sqlite3.dart' as sql;

void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('saathi_backup_test'));
  tearDown(() => dir.deleteSync(recursive: true));

  Future<File> saathiDb() async {
    final file = File('${dir.path}/real.sqlite');
    final db = AppDatabase(NativeDatabase(file));
    await db.prayerLogsDao.markDone(
      '2026-11-01',
      'fajr',
      DateTime.utc(2026, 11, 1),
    );
    await db.close();
    return file;
  }

  Uint8List container(List<int> db, {int extra = 0, int? declaredDbLen}) {
    final header = utf8.encode(
      jsonEncode({
        'format': 1,
        'schema': 14,
        'created': '2026-11-26T10:00:00',
        'prefs': {'khata_budget_food': 5000.0},
        'dbLen': declaredDbLen ?? db.length,
        'files': [],
      }),
    );
    final len = ByteData(4)..setUint32(0, header.length);
    return Uint8List.fromList([
      ...utf8.encode('SAATHIB1'),
      ...len.buffer.asUint8List(),
      ...header,
      ...db,
      ...List.filled(extra, 0),
    ]);
  }

  test('a real Saathi database passes validation', () async {
    final file = await saathiDb();
    expect(BackupRestoreService.validateDatabase(file, 18), isNull);
  });

  test('a backup made by the previous app version (17) is still accepted by this one (18)', () async {
    final file = await saathiDb();
    final raw = sql.sqlite3.open(file.path);
    raw.execute('DROP TABLE task_done_days');
    raw.execute('PRAGMA user_version = 17');
    raw.close();
    expect(BackupRestoreService.validateDatabase(file, 18), isNull);
  });

  test('a backup from a newer app version is rejected', () async {
    final file = await saathiDb();
    expect(
      BackupRestoreService.validateDatabase(file, 17),
      BackupProblem.newer,
    );
  });

  test("another app's SQLite file is rejected", () {
    final file = File('${dir.path}/other.sqlite');
    final other = sql.sqlite3.open(file.path);
    other.execute('CREATE TABLE notes (id INTEGER PRIMARY KEY, body TEXT)');
    other.execute('PRAGMA user_version = 3');
    other.close();
    expect(
      BackupRestoreService.validateDatabase(file, 17),
      BackupProblem.notSaathi,
    );
  });

  test('an empty SQLite file (version 0) is rejected', () {
    final file = File('${dir.path}/empty.sqlite');
    sql.sqlite3.open(file.path).close();
    expect(BackupRestoreService.validateDatabase(file, 17), isNotNull);
  });

  test('random bytes are rejected', () async {
    final file = File('${dir.path}/junk.sqlite')
      ..writeAsBytesSync(List.filled(4096, 7));
    expect(BackupRestoreService.validateDatabase(file, 17), isNotNull);
  });

  test(
    'a complete container is read, and a truncated one is refused',
    () async {
      final dbBytes = (await saathiDb()).readAsBytesSync();
      final good = File('${dir.path}/good.saathi')
        ..writeAsBytesSync(container(dbBytes));
      expect(await BackupRestoreService.readBackup(good), isNotNull);

      final bytes = container(dbBytes);
      final cut = File('${dir.path}/cut.saathi')
        ..writeAsBytesSync(bytes.sublist(0, bytes.length - 100));
      expect(await BackupRestoreService.readBackup(cut), isNull);

      final padded = File('${dir.path}/padded.saathi')
        ..writeAsBytesSync(container(dbBytes, extra: 10));
      expect(await BackupRestoreService.readBackup(padded), isNull);
    },
  );

  test('an older bare SQLite backup is still accepted', () async {
    final legacy = await saathiDb();
    expect(await BackupRestoreService.readBackup(legacy), isNotNull);
  });

  test('unrelated files are refused', () async {
    final text = File('${dir.path}/notes.txt')
      ..writeAsStringSync('hello world, not a backup');
    expect(await BackupRestoreService.readBackup(text), isNull);
  });

  test('keeps the two newest automatic backups and touches nothing else', () async {
    for (final name in [
      'saathi_auto_2026-12-05_0900.saathi',
      'saathi_auto_2026-12-26_0900.saathi',
      'saathi_auto_2026-11-28_0900.saathi',
      'saathi_auto_2026-12-19_0900.saathi',
      'my_receipt.jpg',
    ]) {
      File('${dir.path}/$name').writeAsStringSync('x');
    }
    await BackupRestoreService.pruneAutoBackups(dir);
    await BackupRestoreService.pruneAutoBackups(dir);
    final left = [for (final f in dir.listSync()) f.uri.pathSegments.last]..sort();
    expect(left, [
      'my_receipt.jpg',
      'saathi_auto_2026-12-19_0900.saathi',
      'saathi_auto_2026-12-26_0900.saathi',
    ]);
  });

  group('photo copies in old automatic backups', () {
    late File photo, backup;
    late List<int> dbBytes;

    setUp(() async {
      dbBytes = (await saathiDb()).readAsBytesSync();
      photo = File('${dir.path}/receipt_1.jpg')..writeAsBytesSync(List.filled(5000, 9));
      final header = utf8.encode(jsonEncode({
        'format': 1,
        'schema': 18,
        'created': '2026-12-20T10:00:00',
        'prefs': {'ai_terms': '{"points":10}'},
        'dbLen': dbBytes.length,
        'files': [
          {'path': photo.path, 'name': 'r0_receipt_1.jpg', 'len': 5000},
        ],
      }));
      Directory('${dir.path}/auto_backups').createSync();
      backup = File('${dir.path}/auto_backups/saathi_auto_2026-12-20_1000.saathi')
        ..writeAsBytesSync([
          ...utf8.encode('SAATHIB1'),
          ...(ByteData(4)..setUint32(0, header.length)).buffer.asUint8List(),
          ...header,
          ...dbBytes,
          ...photo.readAsBytesSync(),
        ]);
    });

    test('are removed, and the data and settings stay the same', () async {
      final before = backup.lengthSync();
      expect(await BackupRestoreService.removePhotoCopies(backup), isTrue);
      expect(backup.lengthSync(), lessThan(before - 4900));

      final bytes = backup.readAsBytesSync();
      expect(bytes.sublist(bytes.length - dbBytes.length), dbBytes);
      final header = jsonDecode(utf8.decode(bytes.sublist(12, bytes.length - dbBytes.length))) as Map;
      expect(header['prefs'], {'ai_terms': '{"points":10}'});
      expect(header['created'], '2026-12-20T10:00:00');
      expect(await BackupRestoreService.readBackup(backup), isNotNull);

      expect(photo.lengthSync(), 5000, reason: 'the original is never touched');
      expect(File('${dir.path}/auto_backup.tmp').existsSync(), isFalse);
      expect(await BackupRestoreService.removePhotoCopies(backup), isFalse, reason: 'nothing left to do');
    });

    test('stay when an original is missing or different', () async {
      final before = backup.readAsBytesSync();
      photo.writeAsBytesSync([1, 2, 3]);
      expect(await BackupRestoreService.removePhotoCopies(backup), isFalse);
      photo.deleteSync();
      expect(await BackupRestoreService.removePhotoCopies(backup), isFalse);
      expect(backup.readAsBytesSync(), before);
    });

    test('a damaged backup is left alone', () async {
      final cut = backup.readAsBytesSync().sublist(0, 200);
      backup.writeAsBytesSync(cut);
      expect(await BackupRestoreService.removePhotoCopies(backup), isFalse);
      expect(backup.readAsBytesSync(), cut);
    });
  });

  group('private vault', () {
    Future<File> dbWithVault() async {
      final file = File('${dir.path}/vault.sqlite');
      final db = AppDatabase(NativeDatabase(file));
      final now = DateTime.utc(2026, 11, 1);
      await db.expensesDao.add(
        ExpensesCompanion.insert(
          amount: 100,
          category: 'food',
          date: '2026-11-01',
          note: const Value('lunch'),
          createdAt: now,
        ),
      );
      await db.expensesDao.add(
        ExpensesCompanion.insert(
          amount: 999,
          category: 'other',
          date: '2026-11-01',
          note: const Value('SECRETGIFT'),
          source: const Value('vault'),
          createdAt: now,
        ),
      );
      final open = await db.udhaarDao.addContact(
        UdhaarContactsCompanion.insert(name: 'Ali', createdAt: now),
      );
      final hidden = await db.udhaarDao.addContact(
        UdhaarContactsCompanion.insert(
          name: 'SECRETFRIEND',
          createdAt: now,
          source: const Value('vault'),
        ),
      );
      for (final id in [open, hidden]) {
        await db.udhaarDao.addEntry(
          UdhaarEntriesCompanion.insert(
            contactId: id,
            amount: 50,
            type: 'gave',
            date: '2026-11-01',
            createdAt: now,
          ),
        );
      }
      await db.close();
      return file;
    }

    int count(String path, String sqlText) {
      final db = sql.sqlite3.open(path);
      try {
        return db.select(sqlText).first.values.first as int;
      } finally {
        db.dispose();
      }
    }

    test('stripping removes vault rows and leaves the rest', () async {
      final file = await dbWithVault();
      expect(BackupRestoreService.hasVault(file.path), isTrue);
      BackupRestoreService.stripVault(file.path);

      expect(BackupRestoreService.hasVault(file.path), isFalse);
      expect(count(file.path, 'SELECT COUNT(*) FROM expenses'), 1);
      expect(count(file.path, 'SELECT COUNT(*) FROM udhaar_contacts'), 1);
      expect(count(file.path, 'SELECT COUNT(*) FROM udhaar_entries'), 1);
      final text = String.fromCharCodes(file.readAsBytesSync());
      expect(text.contains('SECRETGIFT'), isFalse);
      expect(text.contains('SECRETFRIEND'), isFalse);
      expect(text.contains('lunch'), isTrue);
    });

    test('a restore keeps the vault that is on the phone', () async {
      final live = await dbWithVault();
      final backup = File('${dir.path}/backup.sqlite');
      live.copySync(backup.path);
      BackupRestoreService.stripVault(backup.path);

      BackupRestoreService.carryVault(from: live.path, into: backup.path);

      expect(count(backup.path, 'SELECT COUNT(*) FROM expenses'), 2);
      expect(
        count(
          backup.path,
          "SELECT COUNT(*) FROM expenses WHERE source = 'vault'",
        ),
        1,
      );
      expect(count(backup.path, 'SELECT COUNT(*) FROM udhaar_contacts'), 2);
      // Every ledger entry still points at a contact that exists.
      expect(
        count(
          backup.path,
          'SELECT COUNT(*) FROM udhaar_entries e JOIN udhaar_contacts c '
          'ON c.id = e.contact_id',
        ),
        2,
      );
      expect(
        count(
          backup.path,
          'SELECT COUNT(*) FROM udhaar_entries e JOIN udhaar_contacts c '
          "ON c.id = e.contact_id WHERE c.name = 'SECRETFRIEND'",
        ),
        1,
      );
    });

    test(
      'a very old file without a source column gets no vault contacts',
      () async {
        final live = await dbWithVault();
        final old = File('${dir.path}/old.sqlite');
        final db = sql.sqlite3.open(old.path);
        db.execute(
          'CREATE TABLE udhaar_contacts (id INTEGER PRIMARY KEY, name TEXT)',
        );
        db.execute(
          'CREATE TABLE udhaar_entries (id INTEGER PRIMARY KEY, contact_id INTEGER, amount REAL)',
        );
        db.dispose();

        BackupRestoreService.carryVault(from: live.path, into: old.path);

        expect(count(old.path, 'SELECT COUNT(*) FROM udhaar_contacts'), 0);
      },
    );

    test('a database without a vault reports none', () async {
      expect(BackupRestoreService.hasVault((await saathiDb()).path), isFalse);
    });
  });
}
