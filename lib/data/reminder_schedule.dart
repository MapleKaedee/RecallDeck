import 'recall_time.dart';

class ScheduledReminder {
  const ScheduledReminder({
    required this.id,
    required this.hourUtc7,
    required this.isStreakAlert,
    required this.scheduledAtUtc,
    required this.title,
    required this.body,
  });

  final int id;
  final int hourUtc7;
  final bool isStreakAlert;
  final DateTime scheduledAtUtc;
  final String title;
  final String body;
}

class ReminderSchedulePlanner {
  const ReminderSchedulePlanner._();

  static const List<int> reminderHoursUtc7 = <int>[8, 13, 16, 19, 22];
  static const int streakReminderHourUtc7 = 22;
  static const int baseNotificationId = 2001;

  static List<ScheduledReminder> planNextReminders({
    required DateTime now,
    required bool studiedToday,
    required int currentStreakDays,
    required int dueCardsCount,
  }) {
    final nowUtc = now.toUtc();
    final wall = RecallTime.toUtcPlus7Wall(nowUtc);
    final reminders = <ScheduledReminder>[];

    for (var i = 0; i < reminderHoursUtc7.length; i++) {
      final hour = reminderHoursUtc7[i];
      final todaySlot = RecallTime.fromUtcPlus7Wall(
        wall.year,
        wall.month,
        wall.day,
        hour,
      );
      final isForTomorrow = studiedToday || !todaySlot.isAfter(nowUtc);
      final scheduledAtUtc = isForTomorrow
          ? todaySlot.add(const Duration(days: 1))
          : todaySlot;
      final effectiveStreakDays = (isForTomorrow && studiedToday)
          ? currentStreakDays
          : (isForTomorrow && currentStreakDays > 0 && !studiedToday)
          ? 0
          : currentStreakDays;
      final (title, body) = buildCopy(
        hourUtc7: hour,
        currentStreakDays: effectiveStreakDays,
        dueCardsCount: dueCardsCount,
      );
      reminders.add(
        ScheduledReminder(
          id: baseNotificationId + i,
          hourUtc7: hour,
          isStreakAlert: hour == streakReminderHourUtc7,
          scheduledAtUtc: scheduledAtUtc,
          title: title,
          body: body,
        ),
      );
    }

    return reminders;
  }

  static (String title, String body) buildCopy({
    required int hourUtc7,
    required int currentStreakDays,
    required int dueCardsCount,
  }) {
    final cardLabel = dueCardsCount == 1 ? '1 card' : '$dueCardsCount cards';
    return switch (hourUtc7) {
      8 => (
        'Morning review',
        dueCardsCount > 0
            ? 'Start your day with $cardLabel due in RecallDeck.'
            : 'Take a quick Japanese review to start your day.',
      ),
      13 => (
        'Midday check-in',
        dueCardsCount > 0
            ? 'You still have $cardLabel due today.'
            : 'Ready for a short Japanese study session?',
      ),
      16 => (
        'Afternoon study',
        dueCardsCount > 0
            ? 'Keep your momentum going — $cardLabel waiting.'
            : 'A quick flashcard session keeps words fresh.',
      ),
      19 => (
        'Evening review',
        dueCardsCount > 0
            ? 'Wind down with your $cardLabel remaining for today.'
            : 'Make time for a quick evening review.',
      ),
      streakReminderHourUtc7 =>
        currentStreakDays > 0
            ? (
                'Save your $currentStreakDays-day streak!',
                '2 hours left before 00:00 UTC+7 reset. Study at least 1 card now to keep your streak alive!',
              )
            : (
                'Last chance to study today',
                '2 hours left before 00:00 UTC+7 reset. Study 1 card before midnight to start a streak!',
              ),
      _ => (
        'Time to study',
        dueCardsCount > 0
            ? '$cardLabel due today in RecallDeck.'
            : 'Open RecallDeck for your daily review.',
      ),
    };
  }
}
