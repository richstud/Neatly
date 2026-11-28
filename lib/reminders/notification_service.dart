import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import 'reminder.dart';
import 'reminder_db.dart';

/// Runs when the user taps "Snooze" / "Done" while the app is closed.
@pragma('vm:entry-point')
void onNotificationActionBackground(NotificationResponse response) {
  NotificationService.handleAction(response);
}

/// Schedules reminders with Android's alarm system so they ring even when
/// the app is closed. Notification IDs: reminderId * 100 + slot.
///   slot 0      – main alarm (once / daily / weekly / monthly / yearly)
///   slot 1..7   – one per weekday for "selected days"
///   slot 0..23  – the next 24 rings for "every X hours"
///   slot 99     – snooze
class NotificationService {
  static final _plugin = FlutterLocalNotificationsPlugin();
  static bool _ready = false;
  static const _hourlyAhead = 24;

  static AndroidFlutterLocalNotificationsPlugin? get _android =>
      _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();

  static Future<void> _initTimezone() async {
    tzdata.initializeTimeZones();
    try {
      // Phone's timezone id (e.g. Asia/Kolkata) from MainActivity. In the
      // background isolate this channel is unavailable and we fall back below;
      // snooze times are absolute instants, so the zone doesn't affect them.
      final name = await const MethodChannel('neatly/native').invokeMethod<String>('timezone');
      tz.setLocalLocation(tz.getLocation(name ?? 'Asia/Kolkata'));
    } catch (_) {
      try {
        tz.setLocalLocation(tz.getLocation('Asia/Kolkata'));
      } catch (_) {}
    }
  }

  static Future<void> init() async {
    if (_ready) return;
    await _initTimezone();
    await _plugin.initialize(
      const InitializationSettings(android: AndroidInitializationSettings('ic_notification')),
      onDidReceiveNotificationResponse: handleAction,
      onDidReceiveBackgroundNotificationResponse: onNotificationActionBackground,
    );
    _ready = true;
  }

  static NotificationDetails _details() => NotificationDetails(
        android: AndroidNotificationDetails(
          'reminders',
          'Reminders',
          channelDescription: 'Notifications for your saved reminders',
          importance: Importance.max,
          priority: Priority.high,
          actions: <AndroidNotificationAction>[
            AndroidNotificationAction('snooze10', 'Snooze 10 min', cancelNotification: true),
            AndroidNotificationAction('snooze60', 'Snooze 1 hour', cancelNotification: true),
            AndroidNotificationAction('done', 'Done', cancelNotification: true),
          ],
        ),
      );

  static Future<AndroidScheduleMode> _mode() async =>
      (await exactAlarmsAllowed())
          ? AndroidScheduleMode.exactAllowWhileIdle
          : AndroidScheduleMode.inexactAllowWhileIdle;

  // ---- permissions ---------------------------------------------------------

  static Future<bool> notificationsAllowed() async =>
      await _android?.areNotificationsEnabled() ?? false;

  static Future<bool> requestNotifications() async =>
      await _android?.requestNotificationsPermission() ?? false;

  static Future<bool> exactAlarmsAllowed() async =>
      await _android?.canScheduleExactNotifications() ?? false;

  static Future<void> requestExactAlarms() async => _android?.requestExactAlarmsPermission();

  // ---- scheduling ----------------------------------------------------------

  static Future<void> cancelFor(int reminderId) async {
    for (var slot = 0; slot < 100; slot++) {
      await _plugin.cancel(reminderId * 100 + slot);
    }
  }

  static Future<void> schedule(Reminder r) async {
    await init();
    final id = r.id;
    if (id == null) return;
    await cancelFor(id);
    if (!r.enabled) return;

    final mode = await _mode();
    final details = _details();
    final body = r.notes.isEmpty ? null : r.notes;
    final payload = jsonEncode({'id': id, 't': r.title, 'b': r.notes});

    Future<void> at(int slot, tz.TZDateTime when, DateTimeComponents? match) =>
        _plugin.zonedSchedule(
          id * 100 + slot,
          r.title,
          body,
          when,
          details,
          androidScheduleMode: mode,
          uiLocalNotificationDateInterpretation: UILocalNotificationDateInterpretation.absoluteTime,
          matchDateTimeComponents: match,
          payload: payload,
        );

    final now = tz.TZDateTime.now(tz.local);
    final start = tz.TZDateTime.from(r.startAt, tz.local);

    switch (r.repeat) {
      case RepeatType.once:
        if (start.isAfter(now)) await at(0, start, null);
      case RepeatType.daily:
        await at(0, Recur.nextDaily(start, now), DateTimeComponents.time);
      case RepeatType.weekly:
        await at(0, Recur.nextWeekday(start, start.weekday, now),
            DateTimeComponents.dayOfWeekAndTime);
      case RepeatType.days:
        for (final d in r.weekdays) {
          await at(d, Recur.nextWeekday(start, d, now), DateTimeComponents.dayOfWeekAndTime);
        }
      case RepeatType.monthly:
        await at(0, Recur.nextMonthly(start, now), DateTimeComponents.dayOfMonthAndTime);
      case RepeatType.yearly:
        await at(0, Recur.nextYearly(start, now), DateTimeComponents.dateAndTime);
      case RepeatType.hours:
        // Android has no "every N hours" repeat, so we line up the next 24
        // rings and top them up every time the app opens.
        var t = Recur.nextHourly(start, r.intervalHours, now);
        for (var i = 0; i < _hourlyAhead; i++) {
          await at(i, t, null);
          t = t.add(Duration(hours: r.intervalHours));
        }
    }
  }

  /// Called on every app start: re-creates all alarms (keeps hourly ones
  /// topped up and repairs anything a battery saver removed).
  static Future<void> rescheduleAll() async {
    await init();
    for (final r in await ReminderDb.all()) {
      await schedule(r);
    }
  }

  // ---- notification buttons -----------------------------------------------

  static Future<void> handleAction(NotificationResponse response) async {
    final action = response.actionId;
    final minutes = switch (action) {
      'snooze10' => 10,
      'snooze60' => 60,
      _ => 0,
    };
    if (minutes == 0) return; // "Done" or a plain tap: nothing more to do.

    try {
      if (!_ready) {
        await _initTimezone();
        await _plugin.initialize(
          const InitializationSettings(android: AndroidInitializationSettings('ic_notification')),
        );
      }
      final data = jsonDecode(response.payload ?? '{}') as Map<String, dynamic>;
      final id = (data['id'] as num?)?.toInt() ?? 0;
      final notes = (data['b'] as String?) ?? '';
      await _plugin.zonedSchedule(
        id * 100 + 99,
        (data['t'] as String?) ?? 'Reminder',
        notes.isEmpty ? 'Snoozed reminder' : notes,
        tz.TZDateTime.now(tz.local).add(Duration(minutes: minutes)),
        _details(),
        androidScheduleMode: await _mode(),
        uiLocalNotificationDateInterpretation: UILocalNotificationDateInterpretation.absoluteTime,
        payload: response.payload,
      );
    } catch (_) {
      // Snooze is best-effort; never crash the background isolate.
    }
  }
}
