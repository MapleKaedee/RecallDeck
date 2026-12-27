import 'dart:math' as math;

import '../formatters.dart';
import '../models.dart';

class SrsScheduleResult {
  const SrsScheduleResult({
    required this.state,
    required this.intervalDays,
    required this.easeFactor,
    required this.dueAt,
    required this.intervalLabel,
  });

  final CardState state;
  final int intervalDays;
  final double easeFactor;
  final DateTime dueAt;
  final String intervalLabel;
}

class SrsScheduler {
  static DateTime startOfDay(DateTime dt) =>
      DateTime(dt.year, dt.month, dt.day);

  static DateTime endOfDay(DateTime dt) =>
      DateTime(dt.year, dt.month, dt.day, 23, 59, 59, 999);

  static SrsScheduleResult schedule({
    required CardState currentState,
    required int intervalDays,
    required double easeFactor,
    required ReviewRating rating,
    required DateTime now,
  }) {
    final today = startOfDay(now);
    switch (rating) {
      case ReviewRating.again:
        return SrsScheduleResult(
          state: CardState.learning,
          intervalDays: 0,
          easeFactor: (easeFactor - 0.2).clamp(1.3, 3.0),
          dueAt: now.add(const Duration(minutes: 10)),
          intervalLabel: '< 10 min',
        );
      case ReviewRating.hard:
        if (currentState == CardState.review) {
          final nextDays = (intervalDays * 1.2).round().clamp(1, 3650);
          return SrsScheduleResult(
            state: CardState.review,
            intervalDays: nextDays,
            easeFactor: (easeFactor - 0.15).clamp(1.3, 3.0),
            dueAt: today.add(Duration(days: nextDays)),
            intervalLabel: formatIntervalDays(nextDays),
          );
        }
        return SrsScheduleResult(
          state: CardState.learning,
          intervalDays: 1,
          easeFactor: easeFactor,
          dueAt: today.add(const Duration(days: 1)),
          intervalLabel: '1 d',
        );
      case ReviewRating.good:
        if (currentState == CardState.review) {
          final nextDays = math.max(
            intervalDays + 1,
            (intervalDays * easeFactor).round(),
          );
          return SrsScheduleResult(
            state: CardState.review,
            intervalDays: nextDays,
            easeFactor: easeFactor,
            dueAt: today.add(Duration(days: nextDays)),
            intervalLabel: formatIntervalDays(nextDays),
          );
        }
        return SrsScheduleResult(
          state: CardState.review,
          intervalDays: 1,
          easeFactor: easeFactor,
          dueAt: today.add(const Duration(days: 1)),
          intervalLabel: '1 d',
        );
      case ReviewRating.easy:
        if (currentState == CardState.review) {
          final nextDays = math.max(
            intervalDays + 2,
            (intervalDays * easeFactor * 1.3).round(),
          );
          return SrsScheduleResult(
            state: CardState.review,
            intervalDays: nextDays,
            easeFactor: (easeFactor + 0.15).clamp(1.3, 3.0),
            dueAt: today.add(Duration(days: nextDays)),
            intervalLabel: formatIntervalDays(nextDays),
          );
        }
        return SrsScheduleResult(
          state: CardState.review,
          intervalDays: 4,
          easeFactor: (easeFactor + 0.15).clamp(1.3, 3.0),
          dueAt: today.add(const Duration(days: 4)),
          intervalLabel: '4 d',
        );
    }
  }
}
