import 'package:drift/drift.dart' show Value;
import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart' hide TextDirection;

import '../../../../app/providers.dart';
import '../../../../app/router.dart';
import '../../../../core/backup/backup_restore_service.dart';
import '../../../../core/storage/app_database.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../../../core/widgets/grouped_list.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../khata/background/budget_check.dart';
import '../../../khata/domain/quick_add.dart';
import '../quick_add_focus.dart';
import '../../../news/presentation/news_home_card.dart';
import '../../../khata/presentation/providers/khata_providers.dart';
import '../../../prayer/presentation/l10n_helpers.dart';
import '../../../prayer/presentation/providers/prayer_providers.dart';
import '../../../prayer/presentation/prayer_sky.dart';
import '../../../stars/stars.dart';
import '../../../tasks/data/task_reminders.dart';
import '../../../tasks/presentation/bill_prompt.dart';
import '../../../tasks/presentation/task_providers.dart';
import '../../../udhaar/data/quick_ledger_saver.dart';
import '../../../udhaar/domain/dues.dart';
import '../../../udhaar/domain/ledger_phrase.dart';
import '../../../udhaar/domain/quick_entry.dart';
import '../../../udhaar/presentation/udhaar_providers.dart';
import '../../../../core/utils/tz_utils.dart' show toZoned;
import '../../../../core/widgets/large_title_page.dart';
import '../../../../core/widgets/sky_button.dart';
import '../../../../core/utils/text_format.dart';

// ── Data ──────────────────────────────────────────────────────────────────────

final _todayKeyProvider = Provider<String>(
  (ref) => dateKey(ref.watch(todayDateProvider)),
);

final _overdueTasksProvider = StreamProvider<List<Task>>(
  (ref) => ref
      .watch(appDatabaseProvider)
      .tasksDao
      .watchOverdue(ref.watch(_todayKeyProvider), null),
);

final _todayTasksProvider = StreamProvider<List<Task>>(
  (ref) => ref
      .watch(appDatabaseProvider)
      .tasksDao
      .watchToday(ref.watch(_todayKeyProvider), null),
);

/// Everything still to do today, late ones first.
final _openTasksProvider = Provider<List<Task>>(
  (ref) => [...?ref.watch(_overdueTasksProvider).value, ...?ref.watch(_todayTasksProvider).value],
);

final _contactsProvider = StreamProvider<List<UdhaarContact>>(
  (ref) => ref.watch(appDatabaseProvider).udhaarDao.watchContacts(),
);

final _udhaarEntriesProvider = StreamProvider<List<UdhaarEntry>>(
  (ref) => ref.watch(appDatabaseProvider).udhaarDao.watchAllEntries(),
);

final _recurringProvider = StreamProvider<List<RecurringExpense>>(
  (ref) => ref.watch(appDatabaseProvider).recurringExpensesDao.watchAll(),
);

// ── Screen ────────────────────────────────────────────────────────────────────

class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  static String _greeting(AppLocalizations l10n, int hour) => switch (hour) {
    >= 4 && < 12 => l10n.greetMorning,
    >= 12 && < 17 => l10n.greetAfternoon,
    _ => l10n.greetEvening,
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final zone = ref.watch(currentSettingsProvider.select((s) => s.timezoneId));
    final next = ref.watch(nextPrayerProvider);
    // Minutes are enough here; the Prayer tab counts the seconds.
    final (minutes, hour) = ref.watch(
      nowTickProvider.select(
        (now) => (next == null ? 0 : (next.at.difference(now).inSeconds / 60).ceil(), toZoned(now, zone).hour),
      ),
    );
    final sky = prayerSky(context, ref);

    return LargeTitlePage(
      title: _greeting(l10n, hour),
      top: SkyTop(
        figure: next == null
            ? BigFigure.of(l10n.appName)
            : BigFigure([
                if (minutes >= 60) ...[('${minutes ~/ 60}', true), (l10n.unitHour, false)],
                if (minutes % 60 > 0 || minutes == 0) ...[('${minutes % 60}', true), (l10n.unitMin, false)],
              ]),
        sentence: Text(
          next == null
              ? l10n.prayerTimesTitle
              : l10n.skyUntil(
                  prayerLabel(l10n, next.prayer, jumma: next.isJumma),
                  formatClock(next.at, zone, Localizations.localeOf(context)),
                ),
        ),
        scene: sky.scene,
        labels: sky.labels,
        stars: ref.watch(todayStarsProvider),
        rule: l10n.homeRule,
        onFigureTap: () => context.go(Routes.prayer),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IosBarButton(
            icon: CupertinoIcons.lock,
            tooltip: l10n.vaultTitle,
            onPressed: () => context.push(Routes.vault),
          ),
          IosBarButton(
            icon: CupertinoIcons.slider_horizontal_3,
            tooltip: l10n.navSettings,
            onPressed: () => context.push(Routes.settings),
          ),
        ],
      ),
      children: [
        const QuickAddCard(),
        const SizedBox(height: Space.m),
        const _Numbers(),
        const Divider(height: 1),
        const _StarsRow(),
        const _BackupNudge(),
        const NewsHomeCard(),
        const _TasksCard(),
        const _ComingUpCard(),
        const SizedBox(height: Space.m),
        SectionTitle(l10n.dashTools),
        _Tools([
          (l10n.navTracker, Routes.tracker),
          (l10n.navTimetable, Routes.monthly),
          (l10n.classesTitle, Routes.classes),
          (l10n.navQibla, Routes.qibla),
          (l10n.toolRoza, Routes.roza),
          (l10n.toolGoals, Routes.goals),
          (l10n.toolAccounts, Routes.accounts),
          (l10n.reviewTitle, Routes.review),
          (l10n.termsTitle, Routes.terms),
        ]),
      ],
    );
  }
}

/// The other pages as plain words in two columns.
class _Tools extends StatelessWidget {
  const _Tools(this.tools);

  final List<(String, String)> tools;

  @override
  Widget build(BuildContext context) {
    Widget cell(int i) => Expanded(
      child: i >= tools.length
          ? const SizedBox.shrink()
          : PlainRow(title: tools[i].$1, onTap: () => context.push(tools[i].$2)),
    );
    return Column(
      children: [
        for (var i = 0; i < tools.length; i += 2) ...[
          if (i > 0) const Divider(height: 1),
          Row(children: [cell(i), const SizedBox(width: Space.l), cell(i + 1)]),
        ],
      ],
    );
  }
}

class _StarsRow extends ConsumerWidget {
  const _StarsRow();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return GroupedRow(
      label: l10n.starsToday(ref.watch(todayStarsProvider)),
      subtitle: l10n.starsHint,
      onTap: () => context.push(Routes.review),
    );
  }
}

// ── Quick add ─────────────────────────────────────────────────────────────────

class QuickAddCard extends ConsumerStatefulWidget {
  const QuickAddCard({this.takesFocus = true, super.key});

  /// Opens the keyboard when the home-screen button asks for it. Only one box may.
  final bool takesFocus;

  @override
  ConsumerState<QuickAddCard> createState() => _QuickAddCardState();
}

class _QuickAddCardState extends ConsumerState<QuickAddCard> {
  final _controller = TextEditingController();
  final _focus = FocusNode();
  final _fmt = NumberFormat('#,##0.##', 'en');

  @override
  void initState() {
    super.initState();
    // The home-screen button may have asked for focus before this card existed.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && widget.takesFocus && ref.read(quickAddFocusProvider)) _takeFocus();
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  bool _taking = false;

  /// Puts the cursor in the box and opens the keyboard. Android can ignore this
  /// while the app is still coming to the front, so it tries again for a moment.
  Future<void> _takeFocus() async {
    if (_taking) return;
    _taking = true;
    for (var i = 0; i < 12 && mounted; i++) {
      _focus.requestFocus();
      await Future<void>.delayed(const Duration(milliseconds: 150));
      if (!mounted) break;
      if (_focus.hasFocus) {
        // A cold start can still be settling, so the keyboard is asked for a few
        // times. Asking when it is already open does nothing.
        for (final wait in [0, 500, 1200]) {
          await Future<void>.delayed(Duration(milliseconds: wait));
          if (!mounted || !_focus.hasFocus) break;
          await SystemChannels.textInput.invokeMethod<void>('TextInput.show');
        }
        break;
      }
    }
    _taking = false;
    if (mounted) ref.read(quickAddFocusProvider.notifier).clear();
  }

  String _categoryLabel(QuickEntry e, AppLocalizations l10n) => e.isIncome
      ? e.incomeSource.label(l10n)
      : ref.read(categoryCatalogProvider).resolve(e.categoryKey).label(l10n);

  /// The contact chosen when the typed name fits more than one.
  int? _pickedId;
  bool _wasChoosing = false;

  QuickResolution? _resolve(String text) => resolveQuickText(
    text,
    contacts: ref.read(udhaarContactsProvider).value ?? const [],
    custom: [
      for (final c in ref.read(categoryCatalogProvider).custom)
        (key: c.key, name: c.customName ?? ''),
    ],
  );

  /// The line on the chip. A single matched contact is shown by its saved name.
  String _ledgerLine(LedgerResolution r, AppLocalizations l10n) {
    final p = r.phrase;
    final name = r.only?.name ?? p.name;
    return p.direction == LedgerDirection.gave
        ? l10n.quickLedgerGave(_fmt.format(p.amount), name)
        : l10n.quickLedgerGot(_fmt.format(p.amount), name);
  }

  Future<void> _submitLedger(LedgerResolution r) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    UdhaarContact? contact = r.only;
    if (r.needsChoice) {
      contact = r.matches.where((c) => c.id == _pickedId).firstOrNull;
      if (contact == null) {
        messenger
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(l10n.quickLedgerNeedPick(r.phrase.name))));
        return;
      }
    }
    final db = ref.read(appDatabaseProvider);
    final saved = await saveLedgerPhrase(db, r.phrase, contact: contact);
    _controller.clear();
    _pickedId = null;
    if (!mounted) return;
    setState(() {});
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(l10n.quickLedgerSaved(_ledgerLine(r, l10n))),
          action: SnackBarAction(label: l10n.undo, onPressed: () => undoLedgerSave(db, saved)),
        ),
      );
  }

  Future<void> _submit() async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final resolved = _resolve(_controller.text);
    if (resolved == null) {
      messenger.showSnackBar(
        SnackBar(content: Text(l10n.todayQuickAddNeedAmount)),
      );
      return;
    }
    if (resolved is LedgerResolution) return _submitLedger(resolved);
    final entry = (resolved as ExpenseResolution).entry;
    final db = ref.read(appDatabaseProvider);
    final now = DateTime.now();
    final id = await db.expensesDao.add(
      ExpensesCompanion.insert(
        amount: entry.amount,
        category: entry.categoryKey,
        type: Value(entry.isIncome ? 'income' : 'expense'),
        note: Value(entry.note),
        date: dateKey(now),
        createdAt: now.toUtc(),
      ),
    );
    if (!entry.isIncome) {
      checkBudgetAndNotify(
        db: db,
        yearMonth: DateFormat('yyyy-MM').format(now),
        categoryKey: entry.categoryKey,
        addedAmount: entry.amount,
      );
    }
    _controller.clear();
    if (!mounted) return;
    setState(() {});
    final amount = _fmt.format(entry.amount);
    final category = _categoryLabel(entry, l10n);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            entry.isIncome
                ? l10n.todayQuickAddedIncome(amount, category)
                : l10n.todayQuickAdded(amount, category),
          ),
          action: SnackBarAction(
            label: l10n.undo,
            onPressed: () => db.expensesDao.remove(id),
          ),
        ),
      );
  }

  /// The one-tap chip for a lending sentence, plus a choice when the name fits several people.
  Widget _ledgerPreview(LedgerResolution r, AppLocalizations l10n, ColorScheme scheme) {
    return Padding(
      padding: const EdgeInsetsDirectional.only(start: Space.m, top: Space.s),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ActionChip(
            key: const Key('quick-ledger-chip'),
            avatar: Icon(
              r.phrase.direction == LedgerDirection.gave ? Icons.north_east : Icons.south_west,
              size: 18,
            ),
            label: Text(_ledgerLine(r, l10n)),
            onPressed: () => _submitLedger(r),
          ),
          if (r.isNewPerson)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                l10n.quickLedgerNew,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
              ),
            ),
          if (r.needsChoice) ...[
            Padding(
              padding: const EdgeInsets.only(top: 6, bottom: 2),
              child: Text(
                l10n.quickLedgerPick(r.phrase.name),
                style: Theme.of(context).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
              ),
            ),
            Wrap(
              spacing: 8,
              children: [
                for (final c in r.matches)
                  ChoiceChip(
                    key: Key('quick-ledger-pick-${c.id}'),
                    label: Text(c.phone.isEmpty ? '${c.name} · #${c.id}' : '${c.name} · ${c.phone}'),
                    selected: _pickedId == c.id,
                    onSelected: (_) => setState(() => _pickedId = c.id),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    ref.watch(udhaarContactsProvider);
    final resolved = _resolve(_controller.text);
    final choosing = resolved is LedgerResolution && resolved.needsChoice;
    if (choosing && !_wasChoosing) {
      // The keyboard leaves little room, so bring the choices into view once.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) Scrollable.ensureVisible(context, duration: const Duration(milliseconds: 150));
      });
    }
    _wasChoosing = choosing;
    final entry = resolved is ExpenseResolution ? resolved.entry : null;
    ref.listen<bool>(quickAddFocusProvider, (_, wanted) {
      if (wanted && widget.takesFocus)
        WidgetsBinding.instance.addPostFrameCallback(
          (_) => mounted ? _takeFocus() : null,
        );
    });

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DecoratedBox(
          decoration: ShapeDecoration(color: AppTokens.of(context).fill, shape: const StadiumBorder()),
          child: Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(Space.xl, 5, 5, 5),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _controller,
                    focusNode: _focus,
                    textInputAction: TextInputAction.done,
                    onChanged: (_) => setState(() => _pickedId = null),
                    onSubmitted: (_) => _submit(),
                    decoration: InputDecoration(hintText: l10n.todayQuickAddHint, border: InputBorder.none),
                  ),
                ),
                SkyRoundButton(icon: CupertinoIcons.arrow_up, tooltip: l10n.save, onPressed: _submit),
              ],
            ),
          ),
        ),
        if (resolved is LedgerResolution) _ledgerPreview(resolved, l10n, scheme),
        if (entry != null)
          Padding(
            padding: const EdgeInsetsDirectional.only(start: Space.xl, top: Space.s),
            child: Text(
              l10n.todayQuickAddPreview(_fmt.format(entry.amount), _categoryLabel(entry, l10n)),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
      ],
    );
  }
}

// ── Tasks ─────────────────────────────────────────────────────────────────────

class _TasksCard extends ConsumerWidget {
  const _TasksCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final t = AppTokens.of(context);
    final today = ref.watch(_todayKeyProvider);
    final items = ref.watch(_openTasksProvider).take(6).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionTitle(
          l10n.navTasks,
          onTap: () => context.go(Routes.tasks),
          trailing: TextButton(onPressed: () => context.go(Routes.tasks), child: Text(l10n.todaySeeAll)),
        ),
        if (items.isEmpty) _Quiet(l10n.todayNothingDue),
        for (final (i, task) in items.indexed) ...[
          if (i > 0) const Divider(height: 1),
          PlainRow(
            title: task.title,
            titleColor: (task.dueDate ?? today).compareTo(today) < 0 ? t.negative : null,
            subtitle: task.dueTime,
            leading: EdgeCheckbox(
              value: false,
              onChanged: (_) async {
                await completeTask(
                  ref.read(appDatabaseProvider),
                  task,
                  prayerTime: ref.read(prayerTimeResolverProvider),
                );
                if (context.mounted) await offerBillToKhata(context, ref, task);
              },
            ),
            onTap: () => context.go(Routes.tasks),
          ),
        ],
      ],
    );
  }
}

/// One quiet line for a part that has nothing to show.
class _Quiet extends StatelessWidget {
  const _Quiet(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: Space.m),
    child: Text(
      text,
      style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: AppTokens.of(context).secondaryLabel),
    ),
  );
}

// ── Money ─────────────────────────────────────────────────────────────────────

/// The two numbers of the day, side by side: money spent and tasks left.
class _Numbers extends ConsumerWidget {
  const _Numbers();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final t = AppTokens.of(context);
    final text = Theme.of(context).textTheme;
    final fmt = NumberFormat('#,##0', 'en');
    final now = DateTime.now();
    final todayStr = dateKey(now);
    final entries =
        ref.watch(monthSpendingProvider((now.year, now.month))).value ??
        const <Expense>[];
    final budgets = ref.watch(budgetNotifierProvider);

    final spent = entries.where((e) => e.type != 'income').toList();
    final month = spent.fold(0.0, (s, e) => s + e.amount);
    final today = spent
        .where((e) => e.date == todayStr)
        .fold(0.0, (s, e) => s + e.amount);

    final catalog = ref.watch(categoryCatalogProvider);
    final budgeted = catalog.all
        .where((c) => (budgets[c.key] ?? 0) > 0)
        .map((c) => c.key)
        .toSet();
    final totalBudget = budgeted.fold(0.0, (s, key) => s + budgets[key]!);
    final budgetedSpend = spent
        .where((e) => budgeted.contains(catalog.resolve(e.category).key))
        .fold(0.0, (s, e) => s + e.amount);
    final left = totalBudget - budgetedSpend;

    Widget cell(String label, Widget number, String? note, String route, {bool bad = false}) => Expanded(
      child: InkWell(
        onTap: () => context.go(route),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: Space.m),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: text.bodySmall),
              const SizedBox(height: 2),
              FittedBox(fit: BoxFit.scaleDown, child: number),
              if (note != null)
                Text(
                  note,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: text.bodySmall?.copyWith(color: bad ? t.negative : null),
                ),
            ],
          ),
        ),
      ),
    );
    final number = text.headlineMedium;
    final overdue = ref.watch(_overdueTasksProvider).value?.length ?? 0;

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          cell(
            l10n.homeSpentMonth,
            Text.rich(
              TextSpan(
                children: [
                  TextSpan(text: 'Rs ', style: text.titleMedium?.copyWith(color: t.secondaryLabel)),
                  TextSpan(text: fmt.format(month)),
                ],
              ),
              textDirection: TextDirection.ltr,
              style: number,
            ),
            // One quiet line: the budget when there is one, else today's spending.
            totalBudget > 0
                ? '${left >= 0 ? l10n.todayBudgetLeft : l10n.todayOverBudget}: Rs ${fmt.format(left.abs())}'
                : '${l10n.todaySpentToday}: Rs ${fmt.format(today)}',
            Routes.khata,
            bad: totalBudget > 0 && left < 0,
          ),
          const VerticalDivider(width: Space.xxxl + 1),
          cell(
            l10n.homeTasksLeft,
            Text('${ref.watch(_openTasksProvider).length}', style: number),
            overdue > 0 ? l10n.taskOverdueCount('$overdue') : null,
            Routes.tasks,
            bad: true,
          ),
        ],
      ),
    );
  }
}

// ── Coming up ─────────────────────────────────────────────────────────────────

class _ComingUpCard extends ConsumerWidget {
  const _ComingUpCard();

  String _when(AppLocalizations l10n, int days) {
    if (days < 0) return l10n.todayDueLate('${-days}');
    if (days == 0) return l10n.todayDueToday;
    if (days == 1) return l10n.todayDueTomorrow;
    return l10n.todayDueInDays('$days');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final fmt = NumberFormat('#,##0', 'en');
    final todayKey = ref.watch(_todayKeyProvider);
    final today = DateTime.parse(todayKey);

    final dues = upcomingUdhaarDues(
      contacts: ref.watch(_contactsProvider).value ?? const [],
      entries: ref.watch(_udhaarEntriesProvider).value ?? const [],
      today: today,
    );
    final weekAway = dateKey(DateTime(today.year, today.month, today.day + 7));
    final recurring =
        (ref.watch(_recurringProvider).value ?? const <RecurringExpense>[])
            .where(
              (r) =>
                  r.nextDue.compareTo(todayKey) >= 0 &&
                  r.nextDue.compareTo(weekAway) <= 0,
            )
            .toList();

    final rows = <Widget>[
      for (final d in dues)
        PlainRow(
          onTap: () => context.go(Routes.udhaar),
          title: d.theyOweMe
              ? l10n.todayDueTheyOwe(d.contact.name, fmt.format(d.amount))
              : l10n.todayDueYouOwe(d.contact.name, fmt.format(d.amount)),
          subtitle: _when(l10n, d.daysLeft),
          subtitleColor: d.daysLeft < 0 ? AppTokens.of(context).negative : null,
        ),
      for (final r in recurring)
        PlainRow(
          onTap: () => context.go(Routes.khata),
          title: l10n.todayRecurring(
            r.note.isNotEmpty ? r.note : ref.watch(categoryCatalogProvider).resolve(r.category).label(l10n),
            fmt.format(r.amount),
            DateFormat.MMMd(dateLocaleOf(context)).format(DateTime.parse(r.nextDue)),
          ),
        ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionTitle(l10n.todayComingUp),
        if (rows.isEmpty) _Quiet(l10n.todayNothingComing),
        for (final (i, row) in rows.indexed) ...[if (i > 0) const Divider(height: 1), row],
      ],
    );
  }
}

// ── Backup reminder ───────────────────────────────────────────────────────────

class _BackupNudge extends ConsumerStatefulWidget {
  const _BackupNudge();

  @override
  ConsumerState<_BackupNudge> createState() => _BackupNudgeState();
}

class _BackupNudgeState extends ConsumerState<_BackupNudge> {
  static const _lastExportKey = 'last_export_at';
  static const _firstSeenKey = 'first_seen_at';
  static const _snoozeKey = 'backup_nudge_snooze_until';
  static const _interval = Duration(days: 14);
  bool _hidden = false;

  @override
  void initState() {
    super.initState();
    final prefs = ref.read(sharedPreferencesProvider);
    if (!prefs.containsKey(_firstSeenKey)) {
      prefs.setInt(_firstSeenKey, DateTime.now().millisecondsSinceEpoch);
    }
  }

  bool get _due {
    final prefs = ref.read(sharedPreferencesProvider);
    final now = DateTime.now().millisecondsSinceEpoch;
    if (now < (prefs.getInt(_snoozeKey) ?? 0)) return false;
    final since =
        prefs.getInt(_lastExportKey) ?? prefs.getInt(_firstSeenKey) ?? now;
    return now - since > _interval.inMilliseconds;
  }

  @override
  Widget build(BuildContext context) {
    if (_hidden || !_due) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;

    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Card(
        margin: EdgeInsets.zero,
        color: scheme.tertiaryContainer,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l10n.todayBackupTitle,
                style: text.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: scheme.onTertiaryContainer,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                l10n.todayBackupBody,
                style: text.bodySmall?.copyWith(
                  color: scheme.onTertiaryContainer,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () {
                      ref
                          .read(sharedPreferencesProvider)
                          .setInt(
                            _snoozeKey,
                            DateTime.now()
                                .add(const Duration(days: 7))
                                .millisecondsSinceEpoch,
                          );
                      setState(() => _hidden = true);
                    },
                    child: Text(l10n.todayLater),
                  ),
                  FilledButton(
                    onPressed: () async {
                      await BackupRestoreService.backup(
                        context,
                        ref.read(appDatabaseProvider),
                        ref.read(sharedPreferencesProvider),
                      );
                      if (mounted) setState(() {});
                    },
                    child: Text(l10n.todayBackupNow),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

