import 'package:flutter/material.dart';

import 'data/recall_time.dart';
import 'models.dart';

Future<void> showStudyStreakDialog(
  BuildContext context, {
  required StudyStreak streak,
  DateTime? now,
}) {
  return showDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierColor: const Color(0x66000000),
    builder: (context) => StudyStreakDialog(streak: streak, now: now),
  );
}

class StudyStreakDialog extends StatelessWidget {
  const StudyStreakDialog({super.key, required this.streak, this.now});

  final StudyStreak streak;
  final DateTime? now;

  static const _weekdayLetters = <String>['M', 'T', 'W', 'T', 'F', 'S', 'S'];

  @override
  Widget build(BuildContext context) {
    final today = RecallTime.calendarDayKey(now ?? DateTime.now());
    final isActive = streak.studiedToday;
    final title = streak.currentDays == 0
        ? 'No active streak'
        : '${streak.currentDays} ${streak.currentDays == 1 ? 'day' : 'days'} streak';
    final (String statusText, Color statusColor) = switch (isActive) {
      true => ('Studied today · Streak active', const Color(0xFF1E6B45)),
      false when streak.currentDays > 0 => (
        'Study today to reach ${streak.currentDays + 1} days',
        const Color(0xFF8A5300),
      ),
      false => ('Study 1 card today to start', const Color(0xFF565862)),
    };
    final bestLabel =
        'Best: ${streak.longestDays} ${streak.longestDays == 1 ? 'day' : 'days'}';
    final days = streak.last7DaysStudied.length == 7
        ? streak.last7DaysStudied
        : StudyStreak.empty.last7DaysStudied;

    return Dialog(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      elevation: 24,
      shadowColor: Colors.black.withValues(alpha: 0.25),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 340),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: isActive
                          ? const Color(0xFFFFF3E0)
                          : const Color(0xFFECE9E0),
                      shape: BoxShape.circle,
                    ),
                    alignment: Alignment.center,
                    child: Icon(
                      isActive
                          ? Icons.local_fire_department
                          : Icons.local_fire_department_outlined,
                      size: 24,
                      color: isActive
                          ? const Color(0xFFF57C00)
                          : const Color(0xFF565862),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w500,
                            height: 26 / 20,
                            color: Color(0xFF1B1C22),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          statusText,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            height: 16 / 12,
                            color: statusColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Container(
                key: const Key('streak_weekly_card'),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFECE9E0),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Last 7 days',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                            color: Color(0xFF565862),
                          ),
                        ),
                        Text(
                          bestLabel,
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                            color: Color(0xFF565862),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        for (var i = 0; i < 7; i++)
                          _StreakDayDot(
                            letter:
                                _weekdayLetters[today
                                        .subtract(Duration(days: 6 - i))
                                        .weekday -
                                    1],
                            studied: days[i],
                            isToday: i == 6,
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              const Text(
                'Your streak increases by 1 each day after you study. Daily reset at 00:00 UTC+7 · Streak alert at 22:00 UTC+7.',
                style: TextStyle(
                  fontSize: 12,
                  height: 17 / 12,
                  color: Color(0xFF565862),
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                height: 48,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      key: const Key('streak_dialog_close'),
                      onPressed: () => Navigator.of(context).pop(),
                      style: TextButton.styleFrom(
                        foregroundColor: const Color(0xFF1E50A2),
                        minimumSize: const Size(0, 48),
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      child: const Text(
                        'Close',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w500,
                          height: 20 / 15,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StreakDayDot extends StatelessWidget {
  const _StreakDayDot({
    required this.letter,
    required this.studied,
    required this.isToday,
  });

  final String letter;
  final bool studied;
  final bool isToday;

  @override
  Widget build(BuildContext context) {
    final Color fillColor;
    final Border? border;
    if (studied) {
      fillColor = isToday ? const Color(0xFFF57C00) : const Color(0xFF1E50A2);
      border = null;
    } else {
      fillColor = Colors.white;
      border = Border.all(
        color: isToday ? const Color(0xFF1E50A2) : const Color(0xFFDCD8CC),
        width: isToday ? 1.5 : 1,
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 28,
          height: 28,
          decoration: BoxDecoration(
            color: fillColor,
            shape: BoxShape.circle,
            border: border,
          ),
          alignment: Alignment.center,
          child: studied
              ? const Icon(Icons.check, size: 15, color: Colors.white)
              : null,
        ),
        const SizedBox(height: 4),
        Text(
          letter,
          style: TextStyle(
            fontSize: 11,
            fontWeight: isToday ? FontWeight.w700 : FontWeight.w400,
            color: isToday ? const Color(0xFF1B1C22) : const Color(0xFF565862),
          ),
        ),
      ],
    );
  }
}
