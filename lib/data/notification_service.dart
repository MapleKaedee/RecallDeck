import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../models.dart';
import 'recall_time.dart';

enum NotificationPermissionStatus {
  granted,
  notDetermined,
  denied,
  permanentlyDenied,
  unsupported;

  bool get isGranted => this == NotificationPermissionStatus.granted;
}

enum NotificationSendResult { shown, permissionDenied, unsupported }

abstract class NotificationPlatformBridge {
  bool get isSupported;

  Future<NotificationPermissionStatus> getPermissionStatus();

  Future<NotificationPermissionStatus> requestPermission();

  Future<void> openNotificationSettings();

  Future<NotificationSendResult> showNotification({
    required int id,
    required String title,
    required String body,
  });

  Future<bool> getRemindersEnabled();

  Future<void> setRemindersEnabled(bool enabled);

  Future<int> syncReminderSchedule({
    required bool studiedToday,
    required int currentStreakDays,
    required int dueCardsCount,
    String? lastStudiedDayUtc7,
  });

  Future<void> cancelDailyReminders();
}

class AndroidNotificationPlatformBridge implements NotificationPlatformBridge {
  const AndroidNotificationPlatformBridge({
    this.channel = const MethodChannel(
      'com.maplekaedee.recalldeck/notifications',
    ),
  });

  final MethodChannel channel;

  @override
  bool get isSupported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  NotificationPermissionStatus _parseStatus(String? raw) {
    return switch (raw) {
      'granted' => NotificationPermissionStatus.granted,
      'not_determined' => NotificationPermissionStatus.notDetermined,
      'denied' => NotificationPermissionStatus.denied,
      'permanently_denied' => NotificationPermissionStatus.permanentlyDenied,
      _ => NotificationPermissionStatus.unsupported,
    };
  }

  NotificationSendResult _parseSendResult(String? raw) {
    return switch (raw) {
      'shown' => NotificationSendResult.shown,
      'permission_denied' => NotificationSendResult.permissionDenied,
      _ => NotificationSendResult.unsupported,
    };
  }

  @override
  Future<NotificationPermissionStatus> getPermissionStatus() async {
    if (!isSupported) {
      return NotificationPermissionStatus.unsupported;
    }
    final status = await channel.invokeMethod<String>('getPermissionStatus');
    return _parseStatus(status);
  }

  @override
  Future<NotificationPermissionStatus> requestPermission() async {
    if (!isSupported) {
      return NotificationPermissionStatus.unsupported;
    }
    final status = await channel.invokeMethod<String>('requestPermission');
    return _parseStatus(status);
  }

  @override
  Future<void> openNotificationSettings() async {
    if (!isSupported) {
      return;
    }
    await channel.invokeMethod<bool>('openNotificationSettings');
  }

  @override
  Future<NotificationSendResult> showNotification({
    required int id,
    required String title,
    required String body,
  }) async {
    if (!isSupported) {
      return NotificationSendResult.unsupported;
    }
    final result = await channel.invokeMethod<String>(
      'showNotification',
      <String, Object?>{'id': id, 'title': title, 'body': body},
    );
    return _parseSendResult(result);
  }

  @override
  Future<bool> getRemindersEnabled() async {
    if (!isSupported) {
      return false;
    }
    final enabled = await channel.invokeMethod<bool>('getRemindersEnabled');
    return enabled ?? true;
  }

  @override
  Future<void> setRemindersEnabled(bool enabled) async {
    if (!isSupported) {
      return;
    }
    await channel.invokeMethod<bool>('setRemindersEnabled', <String, Object?>{
      'enabled': enabled,
    });
  }

  @override
  Future<int> syncReminderSchedule({
    required bool studiedToday,
    required int currentStreakDays,
    required int dueCardsCount,
    String? lastStudiedDayUtc7,
  }) async {
    if (!isSupported) {
      return 0;
    }
    final count = await channel.invokeMethod<int>(
      'syncReminderSchedule',
      <String, Object?>{
        'studiedToday': studiedToday,
        'currentStreakDays': currentStreakDays,
        'dueCardsCount': dueCardsCount,
        'lastStudiedDayUtc7': lastStudiedDayUtc7,
      },
    );
    return count ?? 0;
  }

  @override
  Future<void> cancelDailyReminders() async {
    if (!isSupported) {
      return;
    }
    await channel.invokeMethod<bool>('cancelDailyReminders');
  }
}

class AppNotificationService {
  AppNotificationService({NotificationPlatformBridge? bridge})
    : bridge = bridge ?? const AndroidNotificationPlatformBridge();

  final NotificationPlatformBridge bridge;

  bool get isSupported => bridge.isSupported;

  Future<NotificationPermissionStatus> getPermissionStatus() {
    if (!isSupported) {
      return Future<NotificationPermissionStatus>.value(
        NotificationPermissionStatus.unsupported,
      );
    }
    return bridge.getPermissionStatus();
  }

  Future<NotificationPermissionStatus> requestPermission() {
    if (!isSupported) {
      return Future<NotificationPermissionStatus>.value(
        NotificationPermissionStatus.unsupported,
      );
    }
    return bridge.requestPermission();
  }

  Future<NotificationPermissionStatus> requestPermissionIfFirstLaunch() async {
    final current = await getPermissionStatus();
    if (current != NotificationPermissionStatus.notDetermined) {
      return current;
    }
    return requestPermission();
  }

  Future<void> openNotificationSettings() {
    if (!isSupported) {
      return Future<void>.value();
    }
    return bridge.openNotificationSettings();
  }

  Future<NotificationSendResult> showNotification({
    required int id,
    required String title,
    required String body,
    bool requestPermissionIfNeeded = false,
  }) async {
    if (!isSupported) {
      return NotificationSendResult.unsupported;
    }
    var status = await getPermissionStatus();
    if (!status.isGranted) {
      if (requestPermissionIfNeeded &&
          (status == NotificationPermissionStatus.notDetermined ||
              status == NotificationPermissionStatus.denied)) {
        status = await requestPermission();
      }
      if (!status.isGranted) {
        return NotificationSendResult.permissionDenied;
      }
    }
    return bridge.showNotification(id: id, title: title, body: body);
  }

  Future<NotificationSendResult> sendTestNotification({
    bool requestPermissionIfNeeded = false,
  }) {
    return showNotification(
      id: 1001,
      title: 'RecallDeck',
      body: 'Notifications are enabled for RecallDeck.',
      requestPermissionIfNeeded: requestPermissionIfNeeded,
    );
  }

  Future<bool> getRemindersEnabled() {
    if (!isSupported) {
      return Future<bool>.value(false);
    }
    return bridge.getRemindersEnabled();
  }

  Future<void> setRemindersEnabled(bool enabled) async {
    if (!isSupported) {
      return;
    }
    await bridge.setRemindersEnabled(enabled);
    if (!enabled) {
      await bridge.cancelDailyReminders();
    }
  }

  Future<int> syncDailyReminders({
    required StudyStreak streak,
    required int dueCardsCount,
    DateTime? now,
  }) async {
    if (!isSupported) {
      return 0;
    }
    final status = await getPermissionStatus();
    final enabled = await getRemindersEnabled();
    if (!status.isGranted || !enabled) {
      await bridge.cancelDailyReminders();
      return 0;
    }
    final referenceNow = now ?? DateTime.now();
    final String? lastStudiedDayUtc7;
    if (streak.studiedToday) {
      lastStudiedDayUtc7 = RecallTime.formatDayIso(referenceNow);
    } else if (streak.currentDays > 0) {
      final yesterday = RecallTime.startOfDay(
        referenceNow,
      ).subtract(const Duration(days: 1));
      lastStudiedDayUtc7 = RecallTime.formatDayIso(yesterday);
    } else {
      lastStudiedDayUtc7 = null;
    }
    return bridge.syncReminderSchedule(
      studiedToday: streak.studiedToday,
      currentStreakDays: streak.currentDays,
      dueCardsCount: dueCardsCount,
      lastStudiedDayUtc7: lastStudiedDayUtc7,
    );
  }
}
