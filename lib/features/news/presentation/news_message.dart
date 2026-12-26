import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../l10n/app_localizations.dart';
import 'news_providers.dart';

/// Opens a web page on top of Saathi, and says so when it cannot.
Future<void> openLink(BuildContext context, WidgetRef ref, Uri url) async {
  final messenger = ScaffoldMessenger.of(context);
  final failed = AppLocalizations.of(context).newsOpenFailed;
  var opened = false;
  try {
    opened = await ref.read(openStoryProvider)(url);
  } on Exception {
    // Reported below.
  }
  if (!opened) messenger.showSnackBar(SnackBar(content: Text(failed)));
}

/// A centered icon and sentence for an empty or failed screen.
class NewsMessage extends StatelessWidget {
  const NewsMessage({required this.icon, required this.text, this.onRetry, super.key});

  final IconData icon;
  final String text;
  final Future<void> Function()? onRetry;

  @override
  Widget build(BuildContext context) {
    final t = AppTokens.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 64),
      child: Column(
        children: [
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(color: t.fill, shape: BoxShape.circle),
            child: Icon(icon, size: 32, color: t.accent),
          ),
          const SizedBox(height: Space.l),
          Text(text, textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodyLarge),
          if (onRetry != null) ...[
            const SizedBox(height: Space.l),
            FilledButton(onPressed: onRetry, child: Text(AppLocalizations.of(context).retry)),
          ],
        ],
      ),
    );
  }
}
