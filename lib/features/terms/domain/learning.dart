import 'dart:math';

import 'term.dart';

/// Days until a term comes back, growing each time it is remembered.
const _intervals = [1, 3, 7, 14, 30];
const _maxReviewsPerDay = 5;

/// Calendar days since a fixed date, so clock changes and time zones cannot shift a day.
int dayNumber(DateTime date) => DateTime.utc(date.year, date.month, date.day).millisecondsSinceEpoch ~/ 86400000;

class TermProgress {
  const TermProgress({required this.level, required this.learned, required this.answered});

  /// Position in [_intervals].
  final int level;

  /// Day numbers of the first and of the latest right answer.
  final int learned;
  final int answered;

  int get due => answered + _intervals[level];

  static TermProgress? fromJson(Object? json) => switch (json) {
    [final int level, final int learned, final int answered] when level >= 0 && level < _intervals.length =>
      TermProgress(level: level, learned: learned, answered: answered),
    _ => null,
  };

  List<int> toJson() => [level, learned, answered];
}

/// What the learner should do now.
class Step {
  const Step(this.term, {required this.isNew});

  final Term term;
  final bool isNew;
}

class Learning {
  const Learning({this.points = 0, this.progress = const {}});

  final int points;
  final Map<String, TermProgress> progress;

  factory Learning.fromJson(Map<String, dynamic> json) => Learning(
    points: json['points'] as int,
    progress: {
      for (final e in (json['progress'] as Map<String, dynamic>).entries) e.key: ?TermProgress.fromJson(e.value),
    },
  );

  Map<String, dynamic> toJson() => {'points': points, 'progress': progress};

  /// Old terms first, then one new term a day. Null when today is done.
  Step? next(List<Term> terms, DateTime now) {
    final today = dayNumber(now);
    final reviewed = progress.values.where((p) => p.answered == today && p.learned != today).length;
    if (reviewed < _maxReviewsPerDay) {
      final due = [
        for (final term in terms)
          if ((progress[term.name]?.due ?? today + 1) <= today) term,
      ]..sort((a, b) => progress[a.name]!.due.compareTo(progress[b.name]!.due));
      if (due.isNotEmpty) return Step(due.first, isNew: false);
    }
    if (progress.values.any((p) => p.learned == today)) return null;
    for (final term in terms) {
      if (!progress.containsKey(term.name)) return Step(term, isNew: true);
    }
    return null;
  }

  /// The first term not learned yet: the one waiting now, or tomorrow's when today is
  /// done. Null when every term is learned.
  Term? upcoming(List<Term> terms) => terms.where((term) => !progress.containsKey(term.name)).firstOrNull;

  static int pointsFor({required bool firstTry}) => firstTry ? 10 : 5;

  /// Saves a right answer. After a wrong try the term starts again from one day.
  Learning answered(Term term, DateTime now, {required bool firstTry}) {
    final today = dayNumber(now);
    final old = progress[term.name];
    final level = old == null || !firstTry ? 0 : min(old.level + 1, _intervals.length - 1);
    return Learning(
      points: points + pointsFor(firstTry: firstTry),
      progress: {
        ...progress,
        term.name: TermProgress(level: level, learned: old?.learned ?? today, answered: today),
      },
    );
  }
}

/// The three options in an order that changes from day to day but not while answering.
List<String> optionsFor(Term term, DateTime now) =>
    [term.right, term.wrong.$1, term.wrong.$2]..shuffle(Random(dayNumber(now) * 31 + term.name.codeUnits.fold(0, (a, b) => a * 7 + b)));
