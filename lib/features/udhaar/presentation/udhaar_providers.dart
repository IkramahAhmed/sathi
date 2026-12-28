import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../core/storage/app_database.dart';

/// The people in the Udhaar ledger. Private-vault contacts are left out on purpose.
final udhaarContactsProvider = StreamProvider<List<UdhaarContact>>(
  (ref) => ref.watch(appDatabaseProvider).udhaarDao.watchContacts(),
);

/// What each contact owes (positive) or is owed (negative), by contact id.
final udhaarBalancesProvider = StreamProvider<Map<int, double>>(
  (ref) => ref.watch(appDatabaseProvider).udhaarDao.watchBalances(),
);

final udhaarEntriesProvider = StreamProvider<List<UdhaarEntry>>(
  (ref) => ref.watch(appDatabaseProvider).udhaarDao.watchAllEntries(),
);
