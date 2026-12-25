import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import 'reminders.dart';

/// Keeps an active AI request running while another app opens or the screen
/// locks, and posts live progress plus completion/failure notifications using
/// AskAgain's own foreground service and monochrome status-bar icon.
class GenerationBackground {
  static const notificationPayload = 'generation';

  static const _channel = MethodChannel('askagain/background');
  static const _progressNotificationId = 1001;
  static const _resultNotificationId = 1002;
  static const _resultNotificationDetails = NotificationDetails(
    android: AndroidNotificationDetails(
      'askagain_generation_result_v2',
      'AI generation results',
      channelDescription: 'Notifies you when AI notes or question generation finishes or fails.',
      icon: 'ic_review',
      importance: Importance.high,
      priority: Priority.high,
      autoCancel: true,
    ),
  );

  // Reference-counted so overlapping background jobs keep the foreground
  // service alive until every job finishes.
  static int _activeJobs = 0;

  static bool get _isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  // --- Lifecycle & Notifications ---

  /// Starts the foreground service (on Android) or posts a fallback progress
  /// notification to keep background generation alive.
  static Future<void> start({
    String title = 'Creating Notes',
    String body =
        'You can use other apps or lock your screen while AskAgain works.',
  }) async {
    try {
      await Reminders.permit();
    } catch (_) {}

    final wasIdle = _activeJobs <= 0;
    _activeJobs++;

    if (_isAndroid && wasIdle) {
      try {
        await _channel.invokeMethod<bool>('start', {
          'title': title,
          'body': body,
        });
        return;
      } catch (_) {}
    }

    try {
      await Reminders.plugin.cancel(id: _resultNotificationId);
    } catch (_) {}
    await updateProgress(title: title, body: body);
  }

  /// Updates the ongoing progress notification with the latest stage and
  /// optional determinate progress counts.
  static Future<void> updateProgress({
    required String title,
    required String body,
    int? completed,
    int? total,
  }) async {
    if (_activeJobs <= 0) return;

    final determinate = completed != null && total != null && total > 0;
    final clampedCompleted = determinate ? completed.clamp(0, total) : 0;

    if (_isAndroid) {
      try {
        await _channel.invokeMethod<bool>('updateProgress', {
          'title': title,
          'body': body,
          'completed': determinate ? clampedCompleted : -1,
          'total': determinate ? total : 0,
        });
        return;
      } catch (_) {}
    }

    try {
      await Reminders.plugin.show(
        id: _progressNotificationId,
        title: title,
        body: body,
        notificationDetails: _progressNotificationDetails(
          determinate: determinate,
          completed: clampedCompleted,
          total: determinate ? total : 0,
        ),
        payload: notificationPayload,
      );
    } catch (_) {}
  }

  /// Posts a high-priority notification when generation finishes or fails.
  static Future<void> notifyResult({
    required String title,
    required String body,
  }) async {
    if (_isAndroid) {
      try {
        final posted = await _channel.invokeMethod<bool>('notifyResult', {
          'title': title,
          'body': body,
        });
        if (posted == true) return;
      } catch (_) {}
    }

    try {
      await Reminders.plugin.show(
        id: _resultNotificationId,
        title: title,
        body: body,
        notificationDetails: _resultNotificationDetails,
        payload: notificationPayload,
      );
    } catch (_) {}
  }

  /// Decrements the active job count and stops the foreground service once no
  /// jobs remain.
  static Future<void> stop() async {
    if (_activeJobs > 0) _activeJobs--;
    if (_activeJobs > 0) return;

    if (_isAndroid) {
      try {
        await _channel.invokeMethod<bool>('stop');
      } catch (_) {}
    }
    try {
      await Reminders.plugin.cancel(id: _progressNotificationId);
    } catch (_) {}
  }

  // --- Helpers ---

  static NotificationDetails _progressNotificationDetails({
    required bool determinate,
    required int completed,
    required int total,
  }) {
    return NotificationDetails(
      android: AndroidNotificationDetails(
        'askagain_generation_progress_v2',
        'AI generation progress',
        channelDescription: 'Shows live status while AskAgain creates notes or questions in the background.',
        icon: 'ic_review',
        importance: Importance.low,
        priority: Priority.low,
        ongoing: true,
        autoCancel: false,
        onlyAlertOnce: true,
        silent: true,
        showProgress: true,
        indeterminate: !determinate,
        maxProgress: total,
        progress: completed,
      ),
    );
  }
}
