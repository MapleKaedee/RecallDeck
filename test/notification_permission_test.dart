import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:recalldeck/main.dart';

class _FakeNotificationBridge implements NotificationPlatformBridge {
  _FakeNotificationBridge({
    this.isSupported = true,
    this.status = NotificationPermissionStatus.notDetermined,
    this.nextRequestResult,
  });

  @override
  bool isSupported;

  NotificationPermissionStatus status;
  NotificationPermissionStatus? nextRequestResult;
  bool remindersEnabled = true;
  int getStatusCalls = 0;
  int requestPermissionCalls = 0;
  int openSettingsCalls = 0;
  int syncScheduleCalls = 0;
  int cancelRemindersCalls = 0;
  ({
    bool studiedToday,
    int currentStreakDays,
    int dueCardsCount,
    String? lastStudiedDayUtc7,
  })? lastSyncArgs;
  final List<({int id, String title, String body})> sentNotifications = [];

  @override
  Future<NotificationPermissionStatus> getPermissionStatus() async {
    getStatusCalls++;
    return status;
  }

  @override
  Future<NotificationPermissionStatus> requestPermission() async {
    requestPermissionCalls++;
    status = nextRequestResult ?? status;
    return status;
  }

  @override
  Future<void> openNotificationSettings() async {
    openSettingsCalls++;
  }

  @override
  Future<NotificationSendResult> showNotification({
    required int id,
    required String title,
    required String body,
  }) async {
    sentNotifications.add((id: id, title: title, body: body));
    return NotificationSendResult.shown;
  }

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
    syncScheduleCalls++;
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
    cancelRemindersCalls++;
  }
}

void main() {
  group('AppNotificationService', () {
    test(
      'requestPermissionIfFirstLaunch prompts only when notDetermined',
      () async {
        for (final initial in [
          NotificationPermissionStatus.granted,
          NotificationPermissionStatus.denied,
          NotificationPermissionStatus.permanentlyDenied,
          NotificationPermissionStatus.unsupported,
        ]) {
          final bridge = _FakeNotificationBridge(
            isSupported: initial != NotificationPermissionStatus.unsupported,
            status: initial,
          );
          final service = AppNotificationService(bridge: bridge);
          final result = await service.requestPermissionIfFirstLaunch();
          expect(result, initial);
          expect(bridge.requestPermissionCalls, 0);
        }

        final firstLaunchBridge = _FakeNotificationBridge(
          status: NotificationPermissionStatus.notDetermined,
          nextRequestResult: NotificationPermissionStatus.granted,
        );
        final service = AppNotificationService(bridge: firstLaunchBridge);
        final result = await service.requestPermissionIfFirstLaunch();
        expect(result, NotificationPermissionStatus.granted);
        expect(firstLaunchBridge.requestPermissionCalls, 1);
      },
    );

    test(
      'showNotification and sendTestNotification block delivery when denied',
      () async {
        for (final blocked in [
          NotificationPermissionStatus.notDetermined,
          NotificationPermissionStatus.denied,
          NotificationPermissionStatus.permanentlyDenied,
        ]) {
          final bridge = _FakeNotificationBridge(status: blocked);
          final service = AppNotificationService(bridge: bridge);

          expect(
            await service.showNotification(
              id: 7,
              title: 'RecallDeck',
              body: 'Cards due',
            ),
            NotificationSendResult.permissionDenied,
          );
          expect(
            await service.sendTestNotification(),
            NotificationSendResult.permissionDenied,
          );
          expect(bridge.sentNotifications, isEmpty);
          expect(bridge.requestPermissionCalls, 0);
        }
      },
    );

    test(
      'showNotification with requestPermissionIfNeeded requests once and sends only if granted',
      () async {
        final deniedBridge = _FakeNotificationBridge(
          status: NotificationPermissionStatus.denied,
          nextRequestResult: NotificationPermissionStatus.denied,
        );
        final deniedService = AppNotificationService(bridge: deniedBridge);
        expect(
          await deniedService.showNotification(
            id: 1,
            title: 'RecallDeck',
            body: 'Study time',
            requestPermissionIfNeeded: true,
          ),
          NotificationSendResult.permissionDenied,
        );
        expect(deniedBridge.requestPermissionCalls, 1);
        expect(deniedBridge.sentNotifications, isEmpty);

        final grantBridge = _FakeNotificationBridge(
          status: NotificationPermissionStatus.notDetermined,
          nextRequestResult: NotificationPermissionStatus.granted,
        );
        final grantService = AppNotificationService(bridge: grantBridge);
        expect(
          await grantService.showNotification(
            id: 2,
            title: 'RecallDeck',
            body: 'Study time',
            requestPermissionIfNeeded: true,
          ),
          NotificationSendResult.shown,
        );
        expect(grantBridge.requestPermissionCalls, 1);
        expect(grantBridge.sentNotifications.length, 1);
        expect(grantBridge.sentNotifications.first.id, 2);
        expect(grantBridge.sentNotifications.first.title, 'RecallDeck');
        expect(grantBridge.sentNotifications.first.body, 'Study time');
      },
    );

    test('showNotification sends directly when permission is granted', () async {
      final bridge = _FakeNotificationBridge(
        status: NotificationPermissionStatus.granted,
      );
      final service = AppNotificationService(bridge: bridge);

      expect(
        await service.showNotification(
          id: 42,
          title: 'RecallDeck',
          body: 'You have due cards.',
        ),
        NotificationSendResult.shown,
      );
      expect(bridge.requestPermissionCalls, 0);
      expect(bridge.sentNotifications.length, 1);
      expect(bridge.sentNotifications.first.id, 42);
    });
  });

  group('Notification permission UI flows', () {
    testWidgets(
      'first launch requests permission once only when notDetermined',
      (WidgetTester tester) async {
        final firstBridge = _FakeNotificationBridge(
          status: NotificationPermissionStatus.notDetermined,
          nextRequestResult: NotificationPermissionStatus.denied,
        );
        await tester.pumpWidget(
          RecallDeckApp(
            notificationService: AppNotificationService(bridge: firstBridge),
          ),
        );
        await tester.pumpAndSettle();
        expect(firstBridge.requestPermissionCalls, 1);
        expect(firstBridge.syncScheduleCalls, 0);
        expect(firstBridge.cancelRemindersCalls, greaterThanOrEqualTo(1));

        final grantedBridge = _FakeNotificationBridge(
          status: NotificationPermissionStatus.granted,
        );
        await tester.pumpWidget(
          RecallDeckApp(
            key: const ValueKey('granted_app'),
            notificationService: AppNotificationService(bridge: grantedBridge),
          ),
        );
        await tester.pumpAndSettle();
        expect(grantedBridge.requestPermissionCalls, 0);
        expect(grantedBridge.syncScheduleCalls, greaterThanOrEqualTo(1));

        final deniedBridge = _FakeNotificationBridge(
          status: NotificationPermissionStatus.denied,
        );
        await tester.pumpWidget(
          RecallDeckApp(
            key: const ValueKey('denied_app'),
            notificationService: AppNotificationService(bridge: deniedBridge),
          ),
        );
        await tester.pumpAndSettle();
        expect(deniedBridge.requestPermissionCalls, 0);
        expect(deniedBridge.syncScheduleCalls, 0);
      },
    );

    testWidgets(
      'menu dialog blocks test notification while denied, grants on Allow, syncs schedule, toggles switch, and sends test',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });
        final bridge = _FakeNotificationBridge(
          status: NotificationPermissionStatus.denied,
          nextRequestResult: NotificationPermissionStatus.granted,
        );
        await tester.pumpWidget(
          RecallDeckApp(
            notificationService: AppNotificationService(bridge: bridge),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('home_more_menu')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('home_menu_notifications')));
        await tester.pumpAndSettle();

        expect(find.text('Notifications denied'), findsOneWidget);
        expect(
          find.byKey(const Key('notification_schedule_card')),
          findsOneWidget,
        );
        expect(find.text('08:00'), findsOneWidget);
        expect(find.text('13:00'), findsOneWidget);
        expect(find.text('16:00'), findsOneWidget);
        expect(find.text('19:00'), findsOneWidget);
        expect(find.text('22:00 Streak'), findsOneWidget);
        expect(
          find.byKey(const Key('notification_dialog_request')),
          findsOneWidget,
        );

        await tester.tap(find.byKey(const Key('notification_dialog_send_test')));
        await tester.pumpAndSettle();
        expect(bridge.sentNotifications, isEmpty);
        expect(
          find.byKey(const Key('notification_feedback_banner')),
          findsOneWidget,
        );
        expect(find.textContaining('Permission required'), findsOneWidget);

        await tester.tap(find.byKey(const Key('notification_dialog_request')));
        await tester.pumpAndSettle();
        expect(bridge.requestPermissionCalls, 1);
        expect(bridge.syncScheduleCalls, greaterThanOrEqualTo(1));
        expect(find.text('Notifications allowed'), findsOneWidget);
        expect(
          find.byKey(const Key('notification_dialog_open_settings')),
          findsOneWidget,
        );

        // Toggle reminders OFF -> cancels daily reminders.
        final cancelsBefore = bridge.cancelRemindersCalls;
        await tester.tap(
          find.byKey(const Key('notification_reminders_switch')),
        );
        await tester.pumpAndSettle();
        expect(bridge.remindersEnabled, isFalse);
        expect(bridge.cancelRemindersCalls, greaterThan(cancelsBefore));

        // Toggle reminders ON -> reschedules all 5 UTC+7 slots.
        final syncsBefore = bridge.syncScheduleCalls;
        await tester.tap(
          find.byKey(const Key('notification_reminders_switch')),
        );
        await tester.pumpAndSettle();
        expect(bridge.remindersEnabled, isTrue);
        expect(bridge.syncScheduleCalls, greaterThan(syncsBefore));

        await tester.tap(find.byKey(const Key('notification_dialog_send_test')));
        await tester.pumpAndSettle();
        expect(bridge.sentNotifications.length, 1);
        expect(find.text('Test notification sent.'), findsOneWidget);
      },
    );

    testWidgets(
      'permanentlyDenied opens settings and refreshes status on resume',
      (WidgetTester tester) async {
        final bridge = _FakeNotificationBridge(
          status: NotificationPermissionStatus.permanentlyDenied,
        );
        await tester.pumpWidget(
          RecallDeckApp(
            notificationService: AppNotificationService(bridge: bridge),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('home_more_menu')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('home_menu_notifications')));
        await tester.pumpAndSettle();

        expect(find.text('Blocked in Android settings'), findsOneWidget);
        expect(
          find.byKey(const Key('notification_dialog_open_settings')),
          findsOneWidget,
        );

        await tester.tap(
          find.byKey(const Key('notification_dialog_open_settings')),
        );
        await tester.pump();
        expect(bridge.openSettingsCalls, 1);

        bridge.status = NotificationPermissionStatus.granted;
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pumpAndSettle();

        expect(find.text('Notifications allowed'), findsOneWidget);
        expect(find.text('Android settings'), findsOneWidget);
        expect(bridge.syncScheduleCalls, greaterThanOrEqualTo(1));
      },
    );
  });
}
