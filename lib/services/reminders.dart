import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/timezone.dart' as tz;

import '../data/notebook.dart';
import 'device_time_zone.dart';
import 'generation_background.dart';

/// Schedules and cancels local revision reminder notifications based on the
/// learner's study queue and reminder preferences.
class Reminders {
  static final plugin = FlutterLocalNotificationsPlugin();

  static const _legacyIdStart = 2;
  static const _legacyIdEnd = 15;
  static const _dailyWindowIdStart = 201;
  static const _followUpId = 215;
  static const _windowDays = 14;
  static const _defaultMinutes = 1080; // 18:00
  static const _quietStartMinutes = 1320; // 22:00
  static const _quietEndMinutes = 420; // 07:00

  static const _revisionNotificationDetails = NotificationDetails(
    android: AndroidNotificationDetails(
      'revision',
      'Revision reminders',
      icon: 'ic_review',
    ),
  );

  // --- Initialization & Permissions ---

  /// Configures the device timezone and initializes the local notifications
  /// plugin, invoking [onTap] when a revision reminder launches or resumes the app.
  static Future<void> init(VoidCallback onTap) async {
    String identifier;
    try {
      identifier = (await FlutterTimezone.getLocalTimezone()).identifier;
    } catch (_) {
      identifier = '';
    }
    configureDeviceTimeZone(identifier, DateTime.now().timeZoneOffset);

    await plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('ic_review'),
      ),
      onDidReceiveNotificationResponse: (response) {
        if (response.payload == GenerationBackground.notificationPayload) {
          return;
        }
        onTap();
      },
    );

    final launchDetails = await plugin.getNotificationAppLaunchDetails();
    if (launchDetails?.didNotificationLaunchApp == true &&
        launchDetails?.notificationResponse?.payload !=
            GenerationBackground.notificationPayload) {
      WidgetsBinding.instance.addPostFrameCallback((_) => onTap());
    }
  }

  /// Requests Android notification permission if supported on the current platform.
  static Future<bool> permit() async =>
      await plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >()
          ?.requestNotificationsPermission() ??
      false;

  // --- Scheduling ---

  /// Rebuilds the next 14 days of due-question reminders (plus a follow-up
  /// reminder) for [book], clearing any stale scheduled notifications first.
  static Future<void> refresh(Notebook book) async {
    try {
      await _cancelScheduledReminders();
      if (!book.active ||
          book.profile['remind'] != true ||
          book.questions.isEmpty) {
        return;
      }

      final now = tz.TZDateTime.now(tz.local);
      final minutes = _preferredReminderMinutes(book.profile);
      final hour = minutes ~/ 60;
      final minute = minutes % 60;
      final todayKey = today();

      final dueDates =
          book.questions
              .map((question) => question['due'] as String? ?? todayKey)
              .toList()
            ..sort();
      final firstDue = DateTime.tryParse(dueDates.first) ?? now;

      for (var day = 0; day < _windowDays; day++) {
        final scheduledAt = tz.TZDateTime(
          tz.local,
          now.year,
          now.month,
          now.day + day,
          hour,
          minute,
        );
        if (!scheduledAt.isAfter(now)) continue;

        final dateKey = scheduledAt.toIso8601String().split('T').first;
        final dueCount = book.questions
            .where(
              (question) =>
                  (question['due'] as String? ?? todayKey).compareTo(dateKey) <=
                  0,
            )
            .length;
        if (dueCount == 0) continue;

        await _scheduleReminder(
          id: _dailyWindowIdStart + day,
          body: '$dueCount questions due. Tap to open your revision queue.',
          scheduledDate: scheduledAt,
        );
      }

      // Schedule a catch-all follow-up after the 14-day window (or on the first
      // future due date if all questions are scheduled further out).
      final repeatStart = tz.TZDateTime(
        tz.local,
        now.year,
        now.month,
        now.day + _windowDays,
        hour,
        minute,
      );
      final firstReminder = tz.TZDateTime(
        tz.local,
        firstDue.year,
        firstDue.month,
        firstDue.day,
        hour,
        minute,
      );
      final followUp = firstReminder.isAfter(repeatStart)
          ? firstReminder
          : repeatStart;
      if (followUp.isAfter(now)) {
        await _scheduleReminder(
          id: _followUpId,
          body: 'Open your due questions in AskAgain.',
          scheduledDate: followUp,
        );
      }
    } catch (error, stack) {
      debugPrint('Reminder refresh failed: $error\n$stack');
    }
  }

  // --- Private Helpers ---

  static Future<void> _cancelScheduledReminders() async {
    // Cancel both legacy (2..15) and current (201..215) reminder IDs.
    for (var id = _legacyIdStart; id <= _legacyIdEnd; id++) {
      await plugin.cancel(id: id);
    }
    for (var id = _dailyWindowIdStart; id <= _followUpId; id++) {
      await plugin.cancel(id: id);
    }
  }

  static int _preferredReminderMinutes(StudyRecord profile) {
    final preferred = (profile['minutes'] as int? ?? _defaultMinutes).clamp(
      0,
      1439,
    );
    final inQuietHours =
        preferred >= _quietStartMinutes || preferred < _quietEndMinutes;
    return profile['quiet'] == true && inQuietHours
        ? _quietEndMinutes
        : preferred;
  }

  static Future<void> _scheduleReminder({
    required int id,
    required String body,
    required tz.TZDateTime scheduledDate,
  }) => plugin.zonedSchedule(
    id: id,
    title: 'Time to revise',
    body: body,
    scheduledDate: scheduledDate,
    notificationDetails: _revisionNotificationDetails,
    androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
  );
}
