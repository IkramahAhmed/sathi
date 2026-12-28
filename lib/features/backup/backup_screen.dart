import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../core/backup/backup_restore_service.dart';
import '../../core/widgets/large_title_page.dart';
import '../../l10n/app_localizations.dart';

/// Opened from the weekly reminder: one button that shares a full backup.
class BackupScreen extends ConsumerWidget {
  const BackupScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return LargeTitlePage(
      title: l10n.todayBackupTitle,
      showBack: true,
      children: [
        Text(l10n.backupReminderBody, style: Theme.of(context).textTheme.bodyLarge),
        const SizedBox(height: 24),
        FilledButton(
          onPressed: () => BackupRestoreService.backup(
            context,
            ref.read(appDatabaseProvider),
            ref.read(sharedPreferencesProvider),
          ),
          child: Text(l10n.todayBackupNow),
        ),
      ],
    );
  }
}
