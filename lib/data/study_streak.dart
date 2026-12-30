import '../models.dart';
import 'recall_time.dart';

class StudyStreakCalculator {
  const StudyStreakCalculator._();

  /// Computes study streak metrics from raw review timestamps (epoch ms)
  /// using RecallDeck's fixed UTC+7 daily reset (`00:00 UTC+7`).
  static StudyStreak compute(
    Iterable<int> reviewedAtTimestampsMs, {
    required DateTime now,
  }) {
    final todayUtc = RecallTime.calendarDayKey(now);
    final studiedDays = <DateTime>{};

    for (final ts in reviewedAtTimestampsMs) {
      final dayUtc = RecallTime.calendarDayKey(
        DateTime.fromMillisecondsSinceEpoch(ts),
      );
      if (!dayUtc.isAfter(todayUtc)) {
        studiedDays.add(dayUtc);
      }
    }

    final studiedToday = studiedDays.contains(todayUtc);
    final yesterdayUtc = todayUtc.subtract(const Duration(days: 1));

    var currentDays = 0;
    DateTime? cursor;
    if (studiedToday) {
      cursor = todayUtc;
    } else if (studiedDays.contains(yesterdayUtc)) {
      cursor = yesterdayUtc;
    }
    while (cursor != null && studiedDays.contains(cursor)) {
      currentDays++;
      cursor = cursor.subtract(const Duration(days: 1));
    }

    var longestDays = 0;
    if (studiedDays.isNotEmpty) {
      final sortedDays = studiedDays.toList()..sort();
      var run = 1;
      longestDays = 1;
      for (var i = 1; i < sortedDays.length; i++) {
        if (sortedDays[i].difference(sortedDays[i - 1]).inDays == 1) {
          run++;
          if (run > longestDays) {
            longestDays = run;
          }
        } else {
          run = 1;
        }
      }
    }

    final last7DaysStudied = <bool>[
      for (var offset = 6; offset >= 0; offset--)
        studiedDays.contains(todayUtc.subtract(Duration(days: offset))),
    ];

    return StudyStreak(
      currentDays: currentDays,
      longestDays: longestDays,
      studiedToday: studiedToday,
      last7DaysStudied: last7DaysStudied,
    );
  }
}
