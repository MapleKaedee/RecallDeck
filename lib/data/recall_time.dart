/// Fixed UTC+7 timezone helpers used for RecallDeck's daily reset (`00:00 UTC+7`),
/// SRS due boundaries, study streak days, and daily reminder schedules.
class RecallTime {
  const RecallTime._();

  static const Duration utcOffset = Duration(hours: 7);
  static const String timeZoneLabel = 'UTC+7';

  /// Shifts an instant into UTC+7 wall-clock fields encoded inside a UTC DateTime.
  static DateTime toUtcPlus7Wall(DateTime dt) => dt.toUtc().add(utcOffset);

  /// Converts a UTC+7 wall-clock date/time back to the exact UTC instant.
  static DateTime fromUtcPlus7Wall(
    int year,
    int month,
    int day, [
    int hour = 0,
    int minute = 0,
    int second = 0,
    int millisecond = 0,
  ]) {
    return DateTime.utc(
      year,
      month,
      day,
      hour,
      minute,
      second,
      millisecond,
    ).subtract(utcOffset);
  }

  /// Exact instant of `00:00:00.000 UTC+7` for the UTC+7 calendar day of [dt].
  static DateTime startOfDay(DateTime dt) {
    final wall = toUtcPlus7Wall(dt);
    return fromUtcPlus7Wall(wall.year, wall.month, wall.day);
  }

  /// Exact instant of `23:59:59.999 UTC+7` for the UTC+7 calendar day of [dt].
  static DateTime endOfDay(DateTime dt) {
    final wall = toUtcPlus7Wall(dt);
    return fromUtcPlus7Wall(wall.year, wall.month, wall.day, 23, 59, 59, 999);
  }

  /// Pure calendar-day key (`YYYY-MM-DD 00:00:00Z`) for [dt] in UTC+7.
  static DateTime calendarDayKey(DateTime dt) {
    final wall = toUtcPlus7Wall(dt);
    return DateTime.utc(wall.year, wall.month, wall.day);
  }

  /// Formats [dt]'s UTC+7 calendar day as `YYYY-MM-DD`.
  static String formatDayIso(DateTime dt) {
    final wall = toUtcPlus7Wall(dt);
    final month = wall.month.toString().padLeft(2, '0');
    final day = wall.day.toString().padLeft(2, '0');
    return '${wall.year}-$month-$day';
  }
}
