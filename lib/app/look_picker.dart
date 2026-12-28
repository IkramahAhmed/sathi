import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/sky/sky.dart';
import '../core/theme/app_tokens.dart';
import '../l10n/app_localizations.dart';
import 'look.dart';

/// Three small phones to choose from: follow the sky, always white, always dark.
class LookPicker extends ConsumerWidget {
  const LookPicker({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final chosen = ref.watch(lookProvider);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final look in AppLook.values) ...[
          if (look != AppLook.values.first) const SizedBox(width: Space.m),
          Expanded(
            child: _Choice(
              key: ValueKey('look-${look.name}'),
              look: look,
              selected: look == chosen,
              title: switch (look) {
                AppLook.auto => l10n.lookAuto,
                AppLook.morning => l10n.lookMorning,
                AppLook.night => l10n.lookNight,
              },
              hint: switch (look) {
                AppLook.auto => l10n.lookAutoHint,
                AppLook.morning => l10n.lookMorningHint,
                AppLook.night => l10n.lookNightHint,
              },
              onTap: () {
                HapticFeedback.selectionClick();
                ref.read(lookProvider.notifier).choose(look);
              },
            ),
          ),
        ],
      ],
    );
  }
}

class _Choice extends StatelessWidget {
  const _Choice({
    required this.look,
    required this.selected,
    required this.title,
    required this.hint,
    required this.onTap,
    super.key,
  });

  final AppLook look;
  final bool selected;
  final String title;
  final String hint;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = AppTokens.of(context);
    final text = Theme.of(context).textTheme;
    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Column(
          children: [
            Container(
              height: 88,
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: selected ? t.accent : t.separator, width: selected ? 2 : 1),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(13),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (look != AppLook.night) const Expanded(child: _Page(dark: false)),
                    if (look != AppLook.morning) const Expanded(child: _Page(dark: true)),
                  ],
                ),
              ),
            ),
            const SizedBox(height: Space.s),
            Text(title, style: text.titleSmall?.copyWith(color: selected ? t.accent : null)),
            Text(hint, textAlign: TextAlign.center, style: text.bodySmall),
          ],
        ),
      ),
    );
  }
}

/// A tiny page: its sky, and the paper under it.
class _Page extends StatelessWidget {
  const _Page({required this.dark});

  final bool dark;

  @override
  Widget build(BuildContext context) {
    final t = AppTokens.forSky(dark ? Sky.midnight : Sky.noon, dark: dark);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [t.skyTop, t.skyBottom],
              ),
            ),
          ),
        ),
        Expanded(child: ColoredBox(color: t.groupedBackground)),
      ],
    );
  }
}
