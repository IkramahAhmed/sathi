import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/providers.dart';
import '../../../../core/location/location_service.dart';
import '../../../../l10n/app_localizations.dart';

/// Tells the user why the location could not be read and, when the permission was turned
/// off for good, offers a button that opens this app's page in the phone settings.
Future<void> showLocationFailure(WidgetRef ref, ScaffoldMessengerState messenger, AppLocalizations l10n) async {
  final access = await ref.read(locationServiceProvider).access();
  final permissions = ref.read(permissionServiceProvider);
  final (message, openSettings) = switch (access) {
    LocationAccess.deniedForever => (l10n.locationDeniedForever, true),
    LocationAccess.denied => (l10n.locationDenied, false),
    LocationAccess.serviceOff => (l10n.locationServiceOff, false),
    LocationAccess.granted => (l10n.locationFailed, false),
  };
  messenger.showSnackBar(
    SnackBar(
      content: Text(message),
      duration: const Duration(seconds: 6),
      action: openSettings
          ? SnackBarAction(label: l10n.openSettings, onPressed: () => permissions.openSettings())
          : null,
    ),
  );
}
