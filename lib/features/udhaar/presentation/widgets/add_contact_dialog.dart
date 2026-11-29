import 'dart:async';

import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/theme/app_tokens.dart';
import '../../../../l10n/app_localizations.dart';
import '../../data/phone_contacts.dart';

typedef ContactSearch = Future<List<PhoneContact>> Function(String query);
typedef ContactsAccessCheck = Future<ContactsAccess> Function();

/// The "Add Contact" box. Typing a name shows matching people from the phone's
/// contacts; picking one fills in the name and number. A name that is not in the
/// phone is typed in by hand, as before. Pops with (name, phone), or null.
class AddContactDialog extends StatefulWidget {
  const AddContactDialog({
    this.search = PhoneContacts.search,
    this.access = PhoneContacts.access,
    super.key,
  });

  final ContactSearch search;
  final ContactsAccessCheck access;

  @override
  State<AddContactDialog> createState() => _AddContactDialogState();
}

class _AddContactDialogState extends State<AddContactDialog> {
  final _name = TextEditingController();
  final _phone = TextEditingController();
  Timer? _debounce;
  List<PhoneContact> _suggestions = const [];
  bool _denied = false;

  /// The name and number that came from the phone's contacts. While the name is
  /// still that name, the number belongs to it; change the name and it is cleared.
  String? _pickedName;
  int _request = 0;

  @override
  void dispose() {
    _debounce?.cancel();
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  void _onNameChanged(String text) {
    // The number came with the picked contact. A different name is a different
    // person, so the number must not stay behind.
    if (_pickedName != null && text != _pickedName) {
      _pickedName = null;
      _phone.clear();
    }
    _debounce?.cancel();
    if (text.trim().length < 2) {
      setState(() => _suggestions = const []);
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 200), () => _load(text));
  }

  Future<void> _load(String query) async {
    final request = ++_request;
    try {
      if (await widget.access() != ContactsAccess.granted) {
        if (mounted) setState(() => _denied = true);
        return;
      }
      final found = await widget.search(query);
      if (!mounted || request != _request) return;
      setState(() {
        _denied = false;
        _suggestions = found;
      });
    } catch (_) {
      // Suggestions are a help only: if reading contacts fails, typing still works.
      if (mounted && request == _request) setState(() => _suggestions = const []);
    }
  }

  /// The contacts button: shows the first contacts even before typing.
  Future<void> _browse() async {
    _debounce?.cancel();
    await _load('');
  }

  void _pick(PhoneContact c) {
    // Setting the text in code does not fire onChanged, so no search starts here.
    _pickedName = c.name;
    _name.text = c.name;
    _phone.text = c.phone;
    setState(() => _suggestions = const []);
    FocusScope.of(context).unfocus();
  }

  Widget _suggestionTile(PhoneContact c, int i) => ListTile(
    // By position: two rows can share a name and number.
    key: ValueKey('suggest-$i'),
    dense: true,
    visualDensity: VisualDensity.compact,
    title: Text(c.name, maxLines: 1, overflow: TextOverflow.ellipsis),
    subtitle: Text(c.phone),
    onTap: () => _pick(c),
  );

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final t = AppTokens.of(context);
    final text = Theme.of(context).textTheme;

    return AlertDialog(
      title: Text(l10n.udhaarAddContact),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              key: const ValueKey('contact-name'),
              controller: _name,
              autofocus: true,
              textCapitalization: TextCapitalization.words,
              onChanged: _onNameChanged,
              decoration: InputDecoration(
                labelText: l10n.udhaarContactName,
                border: const OutlineInputBorder(),
                suffixIcon: IconButton(
                  key: const ValueKey('contact-browse'),
                  tooltip: l10n.udhaarPickContact,
                  icon: Icon(
                    CupertinoIcons.person_crop_circle,
                    color: t.accent,
                  ),
                  onPressed: _browse,
                ),
              ),
            ),
            if (_denied)
              Padding(
                padding: const EdgeInsets.only(top: Space.s),
                child: Text(l10n.udhaarContactsOff, style: text.bodySmall),
              ),
            if (_suggestions.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: Space.s),
                child: Material(
                  color: t.fill,
                  shape: AppShape.card,
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    children: [
                      for (var i = 0; i < _suggestions.length; i++)
                        _suggestionTile(_suggestions[i], i),
                    ],
                  ),
                ),
              ),
            const SizedBox(height: Space.m),
            TextField(
              key: const ValueKey('contact-phone'),
              controller: _phone,
              keyboardType: TextInputType.phone,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              onChanged: (_) => _pickedName = null,
              decoration: InputDecoration(
                labelText: l10n.udhaarPhone,
                hintText: '03001234567',
                prefixText: '+92 ',
                border: const OutlineInputBorder(),
              ),
              onSubmitted: (_) =>
                  Navigator.pop(context, (_name.text, _phone.text)),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, (_name.text, _phone.text)),
          child: Text(l10n.udhaarSave),
        ),
      ],
    );
  }
}
