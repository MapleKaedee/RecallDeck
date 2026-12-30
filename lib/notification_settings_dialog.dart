import 'package:flutter/material.dart';

import 'data/notification_service.dart';
import 'models.dart';

Future<void> showNotificationSettingsDialog(
  BuildContext context, {
  required AppNotificationService notificationService,
  StudyStreak streak = StudyStreak.empty,
  int dueCardsCount = 0,
  VoidCallback? onScheduleUpdated,
}) {
  return showDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierColor: const Color(0x66000000),
    builder: (context) => NotificationSettingsDialog(
      notificationService: notificationService,
      streak: streak,
      dueCardsCount: dueCardsCount,
      onScheduleUpdated: onScheduleUpdated,
    ),
  );
}

class NotificationSettingsDialog extends StatefulWidget {
  const NotificationSettingsDialog({
    super.key,
    required this.notificationService,
    this.streak = StudyStreak.empty,
    this.dueCardsCount = 0,
    this.onScheduleUpdated,
  });

  final AppNotificationService notificationService;
  final StudyStreak streak;
  final int dueCardsCount;
  final VoidCallback? onScheduleUpdated;

  @override
  State<NotificationSettingsDialog> createState() =>
      _NotificationSettingsDialogState();
}

class _NotificationSettingsDialogState extends State<NotificationSettingsDialog>
    with WidgetsBindingObserver {
  NotificationPermissionStatus? _status;
  bool _remindersEnabled = true;
  bool _isBusy = false;
  String? _feedbackMessage;
  bool _feedbackIsError = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refreshStatus();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _refreshStatus(syncIfGranted: true);
    }
  }

  Future<void> _refreshStatus({bool syncIfGranted = false}) async {
    try {
      final status = await widget.notificationService.getPermissionStatus();
      final remindersEnabled = await widget.notificationService
          .getRemindersEnabled();
      if (syncIfGranted && status.isGranted) {
        await widget.notificationService.syncDailyReminders(
          streak: widget.streak,
          dueCardsCount: widget.dueCardsCount,
        );
        widget.onScheduleUpdated?.call();
      }
      if (!mounted) {
        return;
      }
      setState(() {
        _status = status;
        _remindersEnabled = remindersEnabled;
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _feedbackMessage = 'Could not check notification permission: $error';
        _feedbackIsError = true;
      });
    }
  }

  Future<void> _toggleReminders(bool enabled) async {
    if (_isBusy) {
      return;
    }
    setState(() {
      _isBusy = true;
      _feedbackMessage = null;
      _feedbackIsError = false;
    });
    try {
      await widget.notificationService.setRemindersEnabled(enabled);
      await widget.notificationService.syncDailyReminders(
        streak: widget.streak,
        dueCardsCount: widget.dueCardsCount,
      );
      widget.onScheduleUpdated?.call();
      if (!mounted) {
        return;
      }
      setState(() {
        _remindersEnabled = enabled;
        _isBusy = false;
        _feedbackMessage = enabled
            ? 'Daily reminders enabled (08:00, 13:00, 16:00, 19:00, 22:00 UTC+7).'
            : 'Daily reminders paused.';
        _feedbackIsError = false;
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _isBusy = false;
        _feedbackMessage = 'Could not update reminder schedule: $error';
        _feedbackIsError = true;
      });
    }
  }

  Future<void> _requestPermission() async {
    if (_isBusy) {
      return;
    }
    setState(() {
      _isBusy = true;
      _feedbackMessage = null;
      _feedbackIsError = false;
    });
    try {
      final status = await widget.notificationService.requestPermission();
      if (status.isGranted) {
        await widget.notificationService.syncDailyReminders(
          streak: widget.streak,
          dueCardsCount: widget.dueCardsCount,
        );
        widget.onScheduleUpdated?.call();
      }
      if (!mounted) {
        return;
      }
      setState(() {
        _status = status;
        _isBusy = false;
        if (status.isGranted) {
          _feedbackMessage = 'Notifications allowed.';
          _feedbackIsError = false;
        } else if (status == NotificationPermissionStatus.permanentlyDenied) {
          _feedbackMessage =
              'Notification permission is blocked. Open Android settings to allow it.';
          _feedbackIsError = true;
        } else {
          _feedbackMessage =
              'Permission denied. RecallDeck will not display notifications without it.';
          _feedbackIsError = true;
        }
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _isBusy = false;
        _feedbackMessage = 'Could not request notification permission: $error';
        _feedbackIsError = true;
      });
    }
  }

  Future<void> _openSettings() async {
    try {
      await widget.notificationService.openNotificationSettings();
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _feedbackMessage = 'Could not open settings: $error';
        _feedbackIsError = true;
      });
    }
  }

  Future<void> _sendTestNotification() async {
    if (_isBusy) {
      return;
    }
    setState(() {
      _isBusy = true;
      _feedbackMessage = null;
      _feedbackIsError = false;
    });
    try {
      final result = await widget.notificationService.sendTestNotification();
      final refreshed = await widget.notificationService.getPermissionStatus();
      if (!mounted) {
        return;
      }
      setState(() {
        _status = refreshed;
        _isBusy = false;
        switch (result) {
          case NotificationSendResult.shown:
            _feedbackMessage = 'Test notification sent.';
            _feedbackIsError = false;
          case NotificationSendResult.permissionDenied:
            _feedbackMessage =
                'Permission required. Allow notifications before RecallDeck can display notifications.';
            _feedbackIsError = true;
          case NotificationSendResult.unsupported:
            _feedbackMessage =
                'Notifications are only supported on Android devices.';
            _feedbackIsError = true;
        }
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _isBusy = false;
        _feedbackMessage = 'Could not send test notification: $error';
        _feedbackIsError = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final status = _status;
    final (
      IconData badgeIcon,
      Color badgeBg,
      Color badgeFg,
      String pillLabel,
      Color pillBg,
      Color pillFg,
      String statusTitle,
      String statusDescription,
    ) = switch (status) {
      null => (
        Icons.notifications_outlined,
        const Color(0xFFDDE5F3),
        const Color(0xFF1E50A2),
        'Checking',
        const Color(0xFFECE9E0),
        const Color(0xFF565862),
        'Checking permission...',
        'Reading notification permission status from Android.',
      ),
      NotificationPermissionStatus.granted => (
        Icons.notifications_active_outlined,
        const Color(0xFFDDE5F3),
        const Color(0xFF1E50A2),
        'Allowed',
        const Color(0xFFE3F3EA),
        const Color(0xFF1E6B45),
        'Notifications allowed',
        'RecallDeck has permission to display notifications on this device.',
      ),
      NotificationPermissionStatus.notDetermined => (
        Icons.notifications_none_outlined,
        const Color(0xFFF5E6C8),
        const Color(0xFF8A5300),
        'Off',
        const Color(0xFFF5E6C8),
        const Color(0xFF8A5300),
        'Permission not asked yet',
        'Allow notifications so RecallDeck can show alerts after you approve.',
      ),
      NotificationPermissionStatus.denied => (
        Icons.notifications_off_outlined,
        const Color(0xFFF5E6C8),
        const Color(0xFF8A5300),
        'Off',
        const Color(0xFFF5E6C8),
        const Color(0xFF8A5300),
        'Notifications denied',
        'RecallDeck will not display notifications until permission is granted.',
      ),
      NotificationPermissionStatus.permanentlyDenied => (
        Icons.notifications_off_outlined,
        const Color(0xFFFDF2F0),
        const Color(0xFFBE3119),
        'Blocked',
        const Color(0xFFFDF2F0),
        const Color(0xFFBE3119),
        'Blocked in Android settings',
        'Enable notifications for RecallDeck in Android app settings to allow alerts.',
      ),
      NotificationPermissionStatus.unsupported => (
        Icons.notifications_off_outlined,
        const Color(0xFFECE9E0),
        const Color(0xFF565862),
        'Off',
        const Color(0xFFECE9E0),
        const Color(0xFF565862),
        'Not supported',
        'Notification permissions are only available on Android.',
      ),
    };

    final isGranted = status?.isGranted ?? false;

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
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: badgeBg,
                      shape: BoxShape.circle,
                    ),
                    alignment: Alignment.center,
                    child: Icon(badgeIcon, color: badgeFg, size: 20),
                  ),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text(
                      'Notifications',
                      style: TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w500,
                        height: 24 / 19,
                        color: Color(0xFF1B1C22),
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: pillBg,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      pillLabel,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: pillFg,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Container(
                key: const Key('notification_status_card'),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFECE9E0),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      statusTitle,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF1B1C22),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      statusDescription,
                      style: const TextStyle(
                        fontSize: 12,
                        height: 17 / 12,
                        color: Color(0xFF565862),
                      ),
                    ),
                  ],
                ),
              ),
              if (status != null &&
                  status != NotificationPermissionStatus.unsupported) ...[
                const SizedBox(height: 12),
                Container(
                  key: const Key('notification_schedule_card'),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFFDCD8CC)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Expanded(
                            child: Text(
                              'Daily reminders (UTC+7)',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF1B1C22),
                              ),
                            ),
                          ),
                          SizedBox(
                            height: 28,
                            child: Switch(
                              key: const Key('notification_reminders_switch'),
                              value: isGranted && _remindersEnabled,
                              activeThumbColor: Colors.white,
                              activeTrackColor: const Color(0xFF1E50A2),
                              inactiveThumbColor: Colors.white,
                              inactiveTrackColor: const Color(0xFFDCD8CC),
                              onChanged: (!isGranted || _isBusy)
                                  ? null
                                  : _toggleReminders,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      const Wrap(
                        spacing: 4,
                        runSpacing: 4,
                        children: [
                          _ScheduleChip(label: '08:00'),
                          _ScheduleChip(label: '13:00'),
                          _ScheduleChip(label: '16:00'),
                          _ScheduleChip(label: '19:00'),
                          _ScheduleChip(label: '22:00 Streak', isStreak: true),
                        ],
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Reset 00:00 UTC+7 · Pauses once you study today',
                        style: TextStyle(
                          fontSize: 11,
                          height: 15 / 11,
                          color: Color(0xFF565862),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                SizedBox(
                  height: 42,
                  child: OutlinedButton.icon(
                    key: const Key('notification_dialog_send_test'),
                    onPressed: _isBusy ? null : _sendTestNotification,
                    icon: const Icon(Icons.send_outlined, size: 16),
                    label: const Text(
                      'Send test notification',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFF1E50A2),
                      side: const BorderSide(color: Color(0xFFDCD8CC)),
                      backgroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                    ),
                  ),
                ),
              ],
              if (_feedbackMessage != null) ...[
                const SizedBox(height: 14),
                Container(
                  key: const Key('notification_feedback_banner'),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: _feedbackIsError
                        ? const Color(0xFFFDF2F0)
                        : const Color(0xFFDDE5F3),
                    borderRadius: BorderRadius.circular(6),
                    border: Border(
                      left: BorderSide(
                        color: _feedbackIsError
                            ? const Color(0xFFBE3119)
                            : const Color(0xFF1E50A2),
                        width: 3,
                      ),
                    ),
                  ),
                  child: Text(
                    _feedbackMessage!,
                    style: TextStyle(
                      fontSize: 12,
                      height: 17 / 12,
                      color: _feedbackIsError
                          ? const Color(0xFF8C2312)
                          : const Color(0xFF1B1C22),
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 14),
              Wrap(
                alignment: WrapAlignment.end,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 6,
                children: [
                  if (status == NotificationPermissionStatus.granted) ...[
                    TextButton(
                      key: const Key('notification_dialog_open_settings'),
                      onPressed: _isBusy ? null : _openSettings,
                      style: TextButton.styleFrom(
                        foregroundColor: const Color(0xFF565862),
                        minimumSize: const Size(0, 40),
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      child: const Text(
                        'Android settings',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                    TextButton(
                      key: const Key('notification_dialog_close'),
                      onPressed: () => Navigator.of(context).pop(),
                      style: TextButton.styleFrom(
                        foregroundColor: const Color(0xFF1E50A2),
                        minimumSize: const Size(0, 40),
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      child: const Text(
                        'Close',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ] else ...[
                    TextButton(
                      key: const Key('notification_dialog_close'),
                      onPressed: () => Navigator.of(context).pop(),
                      style: TextButton.styleFrom(
                        foregroundColor: const Color(0xFF565862),
                        minimumSize: const Size(0, 40),
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      child: const Text(
                        'Close',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                    if (status == NotificationPermissionStatus.notDetermined ||
                        status == NotificationPermissionStatus.denied)
                      FilledButton(
                        key: const Key('notification_dialog_request'),
                        onPressed: _isBusy ? null : _requestPermission,
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFF1E50A2),
                          foregroundColor: Colors.white,
                          minimumSize: const Size(0, 40),
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        child: const Text(
                          'Allow notifications',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      )
                    else if (status ==
                        NotificationPermissionStatus.permanentlyDenied)
                      FilledButton(
                        key: const Key('notification_dialog_open_settings'),
                        onPressed: _isBusy ? null : _openSettings,
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFF1E50A2),
                          foregroundColor: Colors.white,
                          minimumSize: const Size(0, 40),
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        child: const Text(
                          'Open settings',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ScheduleChip extends StatelessWidget {
  const _ScheduleChip({required this.label, this.isStreak = false});

  final String label;
  final bool isStreak;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
      decoration: BoxDecoration(
        color: isStreak ? const Color(0xFFFFF3E0) : const Color(0xFFECE9E0),
        borderRadius: BorderRadius.circular(6),
        border: isStreak ? Border.all(color: const Color(0xFFFFB74D)) : null,
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: isStreak ? FontWeight.w700 : FontWeight.w500,
          color: isStreak ? const Color(0xFFE65100) : const Color(0xFF1B1C22),
        ),
      ),
    );
  }
}
