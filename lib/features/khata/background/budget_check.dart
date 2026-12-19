import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/notifications/local_notification_scheduler.dart';
import '../../../core/notifications/notification_channels.dart';
import '../../../core/storage/app_database.dart';

enum BudgetAlert { none, warn80, exceeded, stillOver }

/// Which alert (if any) a new expense of [added] should trigger, given the category's
/// [budget] and the month's [total] already including it.
/// - warn80: this entry took the category from under 80% to 80% or more, but under 100%.
/// - exceeded: this entry took it from under 100% to 100% or more.
/// - stillOver: it was already over budget and this entry adds more. The notification
///   replaces the earlier one (same id), so the user sees the new overspend without a pile.
BudgetAlert budgetAlertFor({required double budget, required double total, required double added}) {
  if (budget <= 0 || added <= 0) return BudgetAlert.none;
  final pct = total / budget;
  final prevPct = (total - added) / budget;
  if (prevPct < 1.0 && pct >= 1.0) return BudgetAlert.exceeded;
  if (prevPct < 0.8 && pct >= 0.8) return BudgetAlert.warn80;
  if (prevPct >= 1.0) return BudgetAlert.stillOver;
  return BudgetAlert.none;
}

/// Fires the notification chosen by [budgetAlertFor].
Future<void> checkBudgetAndNotify({
  required AppDatabase db,
  required String yearMonth,
  required String categoryKey,
  required double addedAmount,
}) async {
  final prefs = await SharedPreferences.getInstance();
  final budget = prefs.getDouble('khata_budget_$categoryKey') ?? 0;
  if (budget <= 0) return;

  // Bank transactions never count towards budgets.
  final entries = await db.expensesDao.getMonthFrom(yearMonth, ['manual']);
  final total = entries
      .where((e) => e.type != 'income' && e.category == categoryKey)
      .fold(0.0, (s, e) => s + e.amount);

  final alert = budgetAlertFor(budget: budget, total: total, added: addedAmount);
  if (alert == BudgetAlert.none) return;

  final fmt = NumberFormat('#,##0', 'en');
  final plugin = FlutterLocalNotificationsPlugin();
  await LocalNotificationScheduler.initialize(plugin);

  final label = await _catLabel(db, categoryKey);
  final ids = _notificationIds(categoryKey);
  final body = 'Rs ${fmt.format(total.round())} of Rs ${fmt.format(budget.round())} used';

  if (alert == BudgetAlert.warn80) {
    await plugin.show(
      id: ids.warn,
      title: '80% budget used — $label',
      body: body,
      notificationDetails: _details(),
    );
  } else {
    await plugin.show(
      id: ids.over,
      title: alert == BudgetAlert.exceeded ? 'Budget exceeded — $label' : 'Still over budget — $label',
      body: total > budget ? '$body · Rs ${fmt.format((total - budget).round())} over' : body,
      notificationDetails: _details(),
    );
  }
}

NotificationDetails _details() => const NotificationDetails(
      android: AndroidNotificationDetails(
        NotificationChannels.khataAlert,
        'Budget alerts',
        channelDescription: 'Notifies when a spending category exceeds its budget',
        icon: NotificationChannels.drawableIcon,
        importance: Importance.high,
        priority: Priority.high,
      ),
    );

/// The category's name for the alert. Built-in names are English here because the
/// alert can fire while the app is closed; a custom category shows the name the user gave it.
Future<String> _catLabel(AppDatabase db, String key) async {
  if (key.startsWith('c')) {
    final id = int.tryParse(key.substring(1));
    if (id != null) {
      final row = await (db.select(db.customCategories)..where((t) => t.id.equals(id))).getSingleOrNull();
      if (row != null) return row.name;
    }
    return 'Other';
  }
  return switch (key) {
    'food' => 'Food',
    'transport' => 'Transport',
    'rent' => 'Rent',
    'health' => 'Health',
    'bills' => 'Bills',
    'shopping' => 'Shopping',
    _ => 'Other',
  };
}

/// One 80% alert and one 100% alert per category. Built-in categories keep the ids
/// they always had; custom ones use their own range, clear of prayer reminders.
({int warn, int over}) _notificationIds(String key) {
  const builtIn = ['food', 'transport', 'rent', 'health', 'bills', 'shopping', 'other'];
  final i = builtIn.indexOf(key);
  if (i >= 0) return (warn: 8780 + i, over: 8800 + i);
  final id = int.tryParse(key.startsWith('c') ? key.substring(1) : '') ?? 0;
  return (warn: 120000 + id * 2, over: 120000 + id * 2 + 1);
}
