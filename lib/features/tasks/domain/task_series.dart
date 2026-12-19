import '../../../core/storage/app_database.dart';

/// Ties the copies of a repeating task together. Finishing a repeating task creates a new
/// row with a new id, so the history is kept under this key instead: title, repeat and list.
String taskSeriesKey(Task t) => seriesKeyOf(t.title, t.recurrence, t.listId);

String seriesKeyOf(String title, String recurrence, int? listId) =>
    '${title.trim().toLowerCase()}|$recurrence|${listId ?? ''}';

String _two(int n) => n.toString().padLeft(2, '0');

/// `yyyy-MM-dd`, the way tasks and history store a day.
String dayKeyOf(DateTime d) => '${d.year}-${_two(d.month)}-${_two(d.day)}';

/// The days a daily task was not ticked, newest first: from [start] to yesterday, looking back
/// at most [maxDays] days. Today is not "missed" yet.
List<DateTime> missedDays({
  required DateTime today,
  required DateTime start,
  required Set<String> doneDays,
  int maxDays = 7,
}) {
  final out = <DateTime>[];
  for (var i = 1; i <= maxDays; i++) {
    final day = DateTime(today.year, today.month, today.day - i);
    if (day.isBefore(DateTime(start.year, start.month, start.day))) break;
    if (!doneDays.contains(dayKeyOf(day))) out.add(day);
  }
  return out;
}

/// One repeating task as the history screen shows it.
class RepeatingSeries {
  const RepeatingSeries({
    required this.key,
    required this.title,
    required this.recurrence,
    required this.start,
    required this.pending,
  });

  final String key;
  final String title;
  final String recurrence;

  /// The first day this task existed. Days before it are never counted as missed.
  final DateTime start;

  /// The copy that is waiting to be done now, or null.
  final Task? pending;
}

/// Groups the repeating tasks in [tasks] into series, newest title wording first.
List<RepeatingSeries> repeatingSeries(Iterable<Task> tasks) {
  final byKey = <String, List<Task>>{};
  for (final t in tasks) {
    if (t.recurrence == 'none') continue;
    byKey.putIfAbsent(taskSeriesKey(t), () => []).add(t);
  }
  final out = <RepeatingSeries>[];
  for (final entry in byKey.entries) {
    final rows = entry.value..sort((a, b) => a.id.compareTo(b.id));
    var start = rows.first.createdAt.toLocal();
    start = DateTime(start.year, start.month, start.day);
    for (final r in rows) {
      final d = DateTime.tryParse(r.dueDate ?? '');
      if (d != null && d.isBefore(start)) start = DateTime(d.year, d.month, d.day);
    }
    final pending = rows.where((r) => !r.isCompleted).toList();
    out.add(
      RepeatingSeries(
        key: entry.key,
        title: rows.last.title,
        recurrence: rows.last.recurrence,
        start: start,
        pending: pending.isEmpty ? null : pending.last,
      ),
    );
  }
  out.sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
  return out;
}
