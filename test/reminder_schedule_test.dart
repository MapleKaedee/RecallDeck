import 'package:flutter_test/flutter_test.dart';

import 'package:recalldeck/demo_data.dart';
import 'package:recalldeck/main.dart';
import 'package:recalldeck/models.dart';

class _FakeReminderBridge implements NotificationPlatformBridge {
  _FakeReminderBridge({
    this.status = NotificationPermissionStatus.granted,
    this.remindersEnabled = true,
  });

  NotificationPermissionStatus status;
  bool remindersEnabled;
  int cancelCalls = 0;
  int syncCalls = 0;
  ({
    bool studiedToday,
    int currentStreakDays,
    int dueCardsCount,
    String? lastStudiedDayUtc7,
  })? lastSyncArgs;

  @override
  bool isSupported = true;

  @override
  Future<NotificationPermissionStatus> getPermissionStatus() async => status;

  @override
  Future<NotificationPermissionStatus> requestPermission() async => status;

  @override
  Future<void> openNotificationSettings() async {}

  @override
  Future<NotificationSendResult> showNotification({
    required int id,
    required String title,
    required String body,
  }) async => NotificationSendResult.shown;

  @override
  Future<bool> getRemindersEnabled() async => remindersEnabled;

  @override
  Future<void> setRemindersEnabled(bool enabled) async {
    remindersEnabled = enabled;
  }

  @override
  Future<int> syncReminderSchedule({
    required bool studiedToday,
    required int currentStreakDays,
    required int dueCardsCount,
    String? lastStudiedDayUtc7,
  }) async {
    syncCalls++;
    lastSyncArgs = (
      studiedToday: studiedToday,
      currentStreakDays: currentStreakDays,
      dueCardsCount: dueCardsCount,
      lastStudiedDayUtc7: lastStudiedDayUtc7,
    );
    return ReminderSchedulePlanner.reminderHoursUtc7.length;
  }

  @override
  Future<void> cancelDailyReminders() async {
    cancelCalls++;
  }
}

void main() {
  group('RecallTime fixed UTC+7 daily reset', () {
    test('rolls over exactly at 00:00 UTC+7 (17:00 UTC)', () {
      final beforeMidnightUtc7 = DateTime.utc(2026, 12, 30, 16, 59, 59);
      final atMidnightUtc7 = DateTime.utc(2026, 12, 30, 17, 0, 0);

      expect(RecallTime.formatDayIso(beforeMidnightUtc7), '2026-12-30');
      expect(RecallTime.formatDayIso(atMidnightUtc7), '2026-12-31');

      expect(
        SrsScheduler.startOfDay(beforeMidnightUtc7).toUtc(),
        DateTime.utc(2026, 12, 29, 17, 0, 0),
      );
      expect(
        SrsScheduler.endOfDay(beforeMidnightUtc7).toUtc(),
        DateTime.utc(2026, 12, 30, 16, 59, 59, 999),
      );
      expect(
        SrsScheduler.startOfDay(atMidnightUtc7).toUtc(),
        DateTime.utc(2026, 12, 30, 17, 0, 0),
      );

      final streakBefore = StudyStreakCalculator.compute([
        beforeMidnightUtc7.millisecondsSinceEpoch,
      ], now: beforeMidnightUtc7);
      expect(streakBefore.currentDays, 1);
      expect(streakBefore.studiedToday, isTrue);

      final streakAfterReset = StudyStreakCalculator.compute([
        beforeMidnightUtc7.millisecondsSinceEpoch,
      ], now: atMidnightUtc7);
      expect(streakAfterReset.currentDays, 1);
      expect(streakAfterReset.studiedToday, isFalse);
    });
  });

  group('ReminderSchedulePlanner', () {
    test('schedules all 5 slots for today before 08:00 UTC+7', () {
      final nowUtc = RecallTime.fromUtcPlus7Wall(2026, 12, 31, 7, 30);
      final planned = ReminderSchedulePlanner.planNextReminders(
        now: nowUtc,
        studiedToday: false,
        currentStreakDays: 3,
        dueCardsCount: 24,
      );

      expect(planned.map((r) => r.hourUtc7), [8, 13, 16, 19, 22]);
      expect(planned.map((r) => r.id), [2001, 2002, 2003, 2004, 2005]);
      for (final item in planned) {
        final wall = RecallTime.toUtcPlus7Wall(item.scheduledAtUtc);
        expect(wall.day, 31);
        expect(wall.hour, item.hourUtc7);
        expect(wall.minute, 0);
      }
      expect(planned.last.isStreakAlert, isTrue);
      expect(planned.last.title, 'Save your 3-day streak!');
    });

    test('moves past slots to tomorrow mid-day while keeping upcoming slots today', () {
      final nowUtc = RecallTime.fromUtcPlus7Wall(2026, 12, 31, 14, 30);
      final planned = ReminderSchedulePlanner.planNextReminders(
        now: nowUtc,
        studiedToday: false,
        currentStreakDays: 0,
        dueCardsCount: 5,
      );

      final days = planned
          .map((r) => RecallTime.toUtcPlus7Wall(r.scheduledAtUtc).day)
          .toList();
      expect(days, [1, 1, 31, 31, 31]);
      expect(planned.last.title, 'Last chance to study today');
      expect(planned.last.body, contains('00:00 UTC+7'));
    });

    test('shifts all 5 slots to tomorrow once user studied today', () {
      final nowUtc = RecallTime.fromUtcPlus7Wall(2026, 12, 31, 10, 0);
      final planned = ReminderSchedulePlanner.planNextReminders(
        now: nowUtc,
        studiedToday: true,
        currentStreakDays: 4,
        dueCardsCount: 10,
      );

      for (final item in planned) {
        final wall = RecallTime.toUtcPlus7Wall(item.scheduledAtUtc);
        expect(wall.year, 2027);
        expect(wall.month, 1);
        expect(wall.day, 1);
      }
      expect(planned.last.title, 'Save your 4-day streak!');
    });
  });

  group('AppNotificationService.syncDailyReminders', () {
    test('cancels alarms when denied or disabled, syncs UTC+7 day when enabled', () async {
      final deniedBridge = _FakeReminderBridge(
        status: NotificationPermissionStatus.denied,
      );
      final deniedService = AppNotificationService(bridge: deniedBridge);
      expect(
        await deniedService.syncDailyReminders(
          streak: demoStudyStreak,
          dueCardsCount: 12,
          now: RecallTime.fromUtcPlus7Wall(2026, 12, 31, 10, 0),
        ),
        0,
      );
      expect(deniedBridge.cancelCalls, 1);
      expect(deniedBridge.syncCalls, 0);

      final disabledBridge = _FakeReminderBridge(
        status: NotificationPermissionStatus.granted,
        remindersEnabled: false,
      );
      final disabledService = AppNotificationService(bridge: disabledBridge);
      expect(
        await disabledService.syncDailyReminders(
          streak: demoStudyStreak,
          dueCardsCount: 12,
          now: RecallTime.fromUtcPlus7Wall(2026, 12, 31, 10, 0),
        ),
        0,
      );
      expect(disabledBridge.cancelCalls, 1);
      expect(disabledBridge.syncCalls, 0);

      final activeBridge = _FakeReminderBridge();
      final activeService = AppNotificationService(bridge: activeBridge);
      final count = await activeService.syncDailyReminders(
        streak: const StudyStreak(
          currentDays: 3,
          longestDays: 7,
          studiedToday: true,
          last7DaysStudied: [false, true, false, false, true, true, true],
        ),
        dueCardsCount: 18,
        now: DateTime.utc(2026, 12, 30, 17, 5), // 2026-12-31 00:05 UTC+7
      );
      expect(count, 5);
      expect(activeBridge.lastSyncArgs!.lastStudiedDayUtc7, '2026-12-31');
      expect(activeBridge.lastSyncArgs!.studiedToday, isTrue);
      expect(activeBridge.lastSyncArgs!.currentStreakDays, 3);
      expect(activeBridge.lastSyncArgs!.dueCardsCount, 18);

      // Pending streak (studied yesterday, not today).
      await activeService.syncDailyReminders(
        streak: const StudyStreak(
          currentDays: 3,
          longestDays: 7,
          studiedToday: false,
          last7DaysStudied: [false, true, false, false, true, true, false],
        ),
        dueCardsCount: 18,
        now: DateTime.utc(2026, 12, 30, 17, 5), // 2026-12-31 00:05 UTC+7
      );
      expect(activeBridge.lastSyncArgs!.lastStudiedDayUtc7, '2026-12-30');
      expect(activeBridge.lastSyncArgs!.studiedToday, isFalse);
    });
  });
}
