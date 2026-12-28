import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart' hide Step;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/large_title_page.dart';
import '../../../core/widgets/morning_reminder_sheet.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/learning.dart';
import '../domain/term.dart';
import 'terms_providers.dart';

/// One new AI term a day, a quiz about it, and old terms again before they are forgotten.
/// The terms are English; the screen around them is translated.
class TermsScreen extends ConsumerStatefulWidget {
  const TermsScreen({this.track = TermTrack.ai, super.key});

  /// The subject to open with.
  final TermTrack track;

  @override
  ConsumerState<TermsScreen> createState() => _TermsScreenState();
}

class _TermsScreenState extends ConsumerState<TermsScreen> {
  /// The question on screen. Kept after the right answer until Continue is tapped.
  Step? _quiz;
  late TermTrack _track = widget.track;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final learning = ref.watch(learningProvider(_track));
    final terms = _track.terms;
    final now = ref.watch(clockProvider)();
    final step = _quiz ?? learning.next(terms, now);
    final learned = [
      for (final term in terms)
        if (learning.progress.containsKey(term.name)) term,
    ];

    return LargeTitlePage(
      title: l10n.termsTitle,
      showBack: true,
      trailing: MorningReminderBell(
        reminder: _track.reminder,
        hint: l10n.termsReminderHint,
        text: _track.reminderText(learning),
      ),
      children: [
        SegmentedButton<TermTrack>(
          segments: [for (final track in TermTrack.values) ButtonSegment(value: track, label: Text(track.label))],
          selected: {_track},
          showSelectedIcon: false,
          onSelectionChanged: (chosen) => setState(() {
            _track = chosen.first;
            _quiz = null;
          }),
        ),
        const SizedBox(height: Space.l),
        Text(
          l10n.termsProgress('${learned.length}', '${terms.length}', '${learning.points}'),
          style: text.labelMedium,
        ),
        const SizedBox(height: Space.s),
        ClipRRect(
          borderRadius: BorderRadius.circular(3),
          child: LinearProgressIndicator(value: learned.length / terms.length, minHeight: 6),
        ),
        const SizedBox(height: Space.l),
        if (step == null)
          _Done(finished: learned.length == terms.length)
        else if (step.isNew && _quiz == null)
          _Lesson(step.term, onQuiz: () => setState(() => _quiz = step))
        else
          _Quiz(
            key: ValueKey(step.term.name),
            step: step,
            options: optionsFor(step.term, now),
            onRight: (firstTry) {
              // Hold the question, because saving the answer moves on to the next one.
              setState(() => _quiz = step);
              ref.read(learningProvider(_track).notifier).answered(step.term, firstTry: firstTry);
            },
            onContinue: () => setState(() => _quiz = null),
          ),
        if (learned.isNotEmpty) ...[
          const SizedBox(height: Space.xl),
          Text(l10n.termsLearned, style: text.titleMedium),
          const SizedBox(height: Space.s),
          Card(
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                for (final term in learned.reversed)
                  // The answer must not be one tap away from its own question.
                  if (step == null || term.name != step.term.name) _LearnedTile(term),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

String _groupName(TermGroup group, AppLocalizations l10n) => switch (group) {
  TermGroup.basics => l10n.termsBasics,
  TermGroup.models => l10n.termsModels,
  TermGroup.knowledge => l10n.termsKnowledge,
  TermGroup.agents => l10n.termsAgents,
  TermGroup.production => l10n.termsProduction,
  TermGroup.devBasics => l10n.termsBasics,
  TermGroup.devDelivery => l10n.termsDelivery,
  TermGroup.devContainers => l10n.termsContainers,
  TermGroup.devCloud => l10n.termsCloud,
  TermGroup.devReliability => l10n.termsReliability,
};

/// The meaning and the example, always left to right because they are English.
class _Explanation extends StatelessWidget {
  const _Explanation(this.term);

  final Term term;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final t = AppTokens.of(context);
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(term.meaning, style: text.bodyLarge?.copyWith(height: 1.4)),
          const SizedBox(height: Space.m),
          Container(
            padding: const EdgeInsets.all(Space.m),
            decoration: ShapeDecoration(color: t.fill, shape: AppShape.rounded(12)),
            child: Text(term.example, style: text.bodyMedium?.copyWith(height: 1.4)),
          ),
        ],
      ),
    );
  }
}

class _Lesson extends StatelessWidget {
  const _Lesson(this.term, {required this.onQuiz});

  final Term term;
  final VoidCallback onQuiz;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(Space.xl),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('${l10n.termsToday} · ${_groupName(term.group, l10n)}', style: text.labelMedium),
            const SizedBox(height: Space.s),
            Text(term.name, style: text.headlineMedium),
            const SizedBox(height: Space.m),
            _Explanation(term),
            const SizedBox(height: Space.xl),
            FilledButton(onPressed: onQuiz, child: Text(l10n.termsStartQuiz)),
          ],
        ),
      ),
    );
  }
}

class _Quiz extends StatefulWidget {
  const _Quiz({
    required this.step,
    required this.options,
    required this.onRight,
    required this.onContinue,
    super.key,
  });

  final Step step;
  final List<String> options;
  final void Function(bool firstTry) onRight;
  final VoidCallback onContinue;

  @override
  State<_Quiz> createState() => _QuizState();
}

class _QuizState extends State<_Quiz> {
  final _wrong = <String>{};
  bool _right = false;

  void _choose(String option) {
    if (option == widget.step.term.right) {
      HapticFeedback.mediumImpact();
      setState(() => _right = true);
      widget.onRight(_wrong.isEmpty);
    } else {
      HapticFeedback.heavyImpact();
      setState(() => _wrong.add(option));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final t = AppTokens.of(context);
    final term = widget.step.term;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(Space.xl),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(widget.step.isNew ? l10n.termsQuiz : l10n.termsReview, style: text.labelMedium),
            const SizedBox(height: Space.s),
            Text(l10n.termsQuestion(term.name), style: text.titleLarge),
            const SizedBox(height: Space.l),
            for (final option in widget.options)
              _Option(
                option,
                state: _wrong.contains(option)
                    ? false
                    : _right && option == term.right
                    ? true
                    : null,
                onTap: _right || _wrong.contains(option) ? null : () => _choose(option),
              ),
            if (_right) ...[
              Text(
                l10n.termsRight('${Learning.pointsFor(firstTry: _wrong.isEmpty)}'),
                style: text.titleMedium?.copyWith(color: t.positive),
              ),
              const SizedBox(height: Space.l),
              FilledButton(onPressed: widget.onContinue, child: Text(l10n.termsContinue)),
            ] else if (_wrong.isNotEmpty) ...[
              Text(l10n.termsWrong, style: text.titleMedium),
              const SizedBox(height: Space.s),
              _Explanation(term),
            ],
          ],
        ),
      ),
    );
  }
}

class _Option extends StatelessWidget {
  const _Option(this.label, {required this.state, required this.onTap});

  final String label;

  /// True for the right answer, false for a wrong try, null when not marked.
  final bool? state;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = AppTokens.of(context);
    final mark = switch (state) {
      true => (CupertinoIcons.checkmark_circle_fill, t.positive),
      false => (CupertinoIcons.xmark_circle_fill, t.negative),
      null => null,
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: Space.m),
      child: Material(
        color: mark == null ? t.fill : mark.$2.withValues(alpha: 0.14),
        shape: AppShape.rounded(12),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 52),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: Space.l, vertical: Space.m),
              child: Directionality(
                textDirection: TextDirection.ltr,
                child: Row(
                  children: [
                    Expanded(child: Text(label, style: Theme.of(context).textTheme.bodyLarge)),
                    if (mark != null) Icon(mark.$1, color: mark.$2),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Done extends StatelessWidget {
  const _Done({required this.finished});

  final bool finished;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final t = AppTokens.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(Space.xl),
        child: Column(
          children: [
            Icon(CupertinoIcons.checkmark_seal_fill, size: 48, color: t.positive),
            const SizedBox(height: Space.m),
            Text(l10n.termsDone, style: text.titleLarge, textAlign: TextAlign.center),
            const SizedBox(height: Space.xs),
            Text(
              finished ? l10n.termsAllDone : l10n.termsTomorrow,
              style: text.bodyMedium?.copyWith(color: t.secondaryLabel),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

class _LearnedTile extends StatelessWidget {
  const _LearnedTile(this.term);

  final Term term;

  @override
  Widget build(BuildContext context) => ExpansionTile(
    title: Text(term.name, style: Theme.of(context).textTheme.bodyLarge),
    shape: const Border(),
    childrenPadding: const EdgeInsets.fromLTRB(Space.l, 0, Space.l, Space.l),
    children: [_Explanation(term)],
  );
}
