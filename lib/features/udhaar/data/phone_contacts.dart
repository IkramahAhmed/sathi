import 'package:flutter/foundation.dart';
import 'package:flutter_contacts/flutter_contacts.dart';

import '../domain/phone.dart';

/// One name and number from the phone's contact list.
class PhoneContact {
  const PhoneContact({required this.name, required this.phone});

  final String name;

  /// The number in the form the Udhaar phone box takes (see [localPhone]).
  final String phone;
}

/// Why a search found nothing.
enum ContactsAccess { granted, denied }

/// The same person is often saved in several places (phone, SIM, Google, WhatsApp),
/// which gives the same name and number more than once. Keeps one of each, sorted by name.
List<PhoneContact> withoutRepeats(List<PhoneContact> rows) {
  final seen = <String>{};
  final unique = [
    for (final r in rows)
      if (seen.add('${r.name.toLowerCase()}|${r.phone}')) r,
  ];
  unique.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  return unique;
}

/// Reads the phone's contacts, read only. Nothing is stored: the caller keeps just
/// the name and number the user picks.
abstract final class PhoneContacts {
  /// Asks for permission the first time; afterwards just reports it.
  static Future<ContactsAccess> access() async {
    try {
      var status = await FlutterContacts.permissions.check(PermissionType.read);
      if (status != PermissionStatus.granted &&
          status != PermissionStatus.limited) {
        status = await FlutterContacts.permissions.request(PermissionType.read);
      }
      final ok =
          status == PermissionStatus.granted ||
          status == PermissionStatus.limited;
      return ok ? ContactsAccess.granted : ContactsAccess.denied;
    } catch (error) {
      debugPrint('Contacts permission failed: $error');
      return ContactsAccess.denied;
    }
  }

  /// Contacts whose name contains [query], one row per number, at most [limit].
  /// An empty [query] returns the first contacts by name.
  static Future<List<PhoneContact>> search(
    String query, {
    int limit = 6,
  }) async {
    try {
      final contacts = await FlutterContacts.getAll(
        properties: {ContactProperty.name, ContactProperty.phone},
        filter: query.trim().isEmpty ? null : ContactFilter.name(query.trim()),
        limit: query.trim().isEmpty ? 300 : 60,
      );
      final rows = <PhoneContact>[];
      for (final c in contacts) {
        final name = (c.displayName ?? '').trim();
        if (name.isEmpty) continue;
        final seen = <String>{};
        for (final p in c.phones) {
          final phone = localPhone(p.number);
          if (phone.isNotEmpty && seen.add(phone))
            rows.add(PhoneContact(name: name, phone: phone));
        }
      }
      return withoutRepeats(rows).take(limit).toList();
    } catch (error) {
      debugPrint('Contacts search failed: $error');
      return const [];
    }
  }
}
