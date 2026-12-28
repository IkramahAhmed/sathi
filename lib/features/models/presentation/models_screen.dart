import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart' show DateFormat;

import '../../../app/providers.dart';
import '../../../core/net/saved_download.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/large_title_page.dart';
import '../../../l10n/app_localizations.dart';
import '../../news/data/offline_news.dart' show newsServer;
import '../../news/presentation/news_message.dart';
import '../../news/presentation/news_providers.dart';
import '../../prayer/presentation/l10n_helpers.dart';
import '../domain/model_score.dart';

/// Where the scores come from. Their licence (CC BY 4.0) asks for this credit.
final scoresSource = Uri.parse('https://epoch.ai/benchmarks');

const _savedKey = 'models_last_list';

final modelsProvider = FutureProvider.autoDispose<({List<ModelComparison> value, bool savedCopy})>(
  (ref) => SavedDownload(
    ref.watch(newsClientProvider),
    read: () => ref.read(sharedPreferencesProvider).getString(_savedKey),
    write: (body) => ref.read(sharedPreferencesProvider).setString(_savedKey, body),
    path: '/v1/models',
    fromJson: modelsFromJson,
    isEmpty: (models) => models.isEmpty,
  ).load(newsServer),
  retry: (_, _) => null,
);

/// New AI models, each next to the version it replaces.
class ModelsScreen extends ConsumerWidget {
  const ModelsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;

    Future<void> reload() async {
      try {
        ref.invalidate(modelsProvider);
        await ref.read(modelsProvider.future);
      } on DownloadException {
        // The screen shows the problem itself.
      }
    }

    return LargeTitlePage(
      title: l10n.modelsTitle,
      showBack: true,
      onRefresh: reload,
      children: ref.watch(modelsProvider).when(
        skipLoadingOnRefresh: true,
        loading: () => const [
          Padding(padding: EdgeInsets.only(top: 48), child: Center(child: CircularProgressIndicator())),
        ],
        error: (error, _) => [
          NewsMessage(
            icon: CupertinoIcons.wifi_slash,
            text: error is DownloadException ? l10n.modelsUnavailable : l10n.genericError,
            onRetry: reload,
          ),
        ],
        data: (result) => [
          Padding(
            padding: const EdgeInsets.only(bottom: Space.m),
            child: Text(
              [l10n.modelsHint, if (result.savedCopy) l10n.newsSavedCopy].join(' · '),
              style: text.labelMedium,
            ),
          ),
          for (final item in result.value) _ModelCard(item),
          TextButton(
            onPressed: () => openLink(context, ref, scoresSource),
            child: Text(l10n.modelsSource),
          ),
        ],
      ),
    );
  }
}

class _ModelCard extends StatelessWidget {
  const _ModelCard(this.item);

  final ModelComparison item;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final t = AppTokens.of(context);
    final previous = item.previous;
    final released = item.released;
    final locale = dateLocale(Localizations.localeOf(context));

    final change = previous == null ? 0.0 : item.model.score - previous.score;
    final points = change.abs().toStringAsFixed(1);
    final (label, color) = switch (item.verdict) {
      Verdict.better => (l10n.modelsBetter(points), t.positive),
      Verdict.worse => (l10n.modelsWorse(points), t.negative),
      Verdict.same => (l10n.modelsSame, t.secondaryLabel),
      null => (l10n.modelsNew, t.accent),
    };

    return Card(
      margin: const EdgeInsets.only(bottom: Space.m),
      child: Padding(
        padding: const EdgeInsets.all(Space.l),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: Text(item.model.name, style: text.titleMedium)),
                const SizedBox(width: Space.m),
                Text(item.model.score.toStringAsFixed(1), style: text.titleLarge),
              ],
            ),
            const SizedBox(height: Space.xs),
            Text(
              [item.company, if (released != null) DateFormat.MMMd(locale).format(released)].join(' · '),
              style: text.labelMedium,
            ),
            const SizedBox(height: Space.m),
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: Space.s, vertical: Space.xs),
                  decoration: ShapeDecoration(color: color.withValues(alpha: 0.14), shape: AppShape.chip),
                  child: Text(label, style: text.labelMedium?.copyWith(color: t.label)),
                ),
                if (previous != null) ...[
                  const SizedBox(width: Space.s),
                  Expanded(
                    child: Text(
                      l10n.modelsBefore(previous.name, previous.score.toStringAsFixed(1)),
                      textAlign: TextAlign.end,
                      style: text.bodySmall?.copyWith(color: t.secondaryLabel),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}
