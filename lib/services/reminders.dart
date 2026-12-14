import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as data;
import 'package:timezone/timezone.dart' as tz;

import 'dose_alarm_bridge.dart';
import 'dose_groups.dart';

/// Title, body and pop-up text for one grouped alarm, written by the app state.
typedef DoseText = ({String title, String body, Map<String, Object> popup});
typedef DoseDescriber =
    DoseText Function(List<Map<String, dynamic>> rows, int hour, int minute);

class ReminderService {
  final plugin = FlutterLocalNotificationsPlugin();
  bool initialized = false;
  bool exactAlarmActive = false;
  bool _permissionBusy = false;
  static const _bridgeTimeout = Duration(seconds: 4);

  AndroidFlutterLocalNotificationsPlugin? get _android => plugin
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >();

  Future<bool> hasDeviceAlarmPermission() async =>
      await _android?.canScheduleExactNotifications().timeout(_bridgeTimeout) ==
      true;

  Future<bool> enableDeviceAlarms() async {
    if (_permissionBusy) return false;
    _permissionBusy = true;
    try {
      await init();
      final android = _android;
      if (android == null) return false;
      // Android 14+: lets the round alarm screen open over the lock screen.
      try {
        await android.requestFullScreenIntentPermission().timeout(
          const Duration(seconds: 25),
        );
      } catch (_) {}
      if (await hasDeviceAlarmPermission()) return true;
      return await android.requestExactAlarmsPermission().timeout(
            const Duration(seconds: 25),
          ) ==
          true;
    } finally {
      _permissionBusy = false;
    }
  }

  static bool zonesReady = false;
  static void ensureZones() {
    if (!zonesReady) {
      data.initializeTimeZones();
      zonesReady = true;
    }
  }

  Future<void> _pendingSchedules = Future.value();
  Future<void> init() async {
    if (initialized) return;
    ensureZones();
    await plugin
        .initialize(
          onDidReceiveNotificationResponse: (r) {
            if (r.payload != null) notificationTaps.add(r.payload!);
          },
          const InitializationSettings(
            android: AndroidInitializationSettings('ic_stat_medai'),
            iOS: DarwinInitializationSettings(
              requestAlertPermission: false,
              requestBadgePermission: false,
              requestSoundPermission: false,
            ),
          ),
        )
        .timeout(_bridgeTimeout);
    initialized = true;
    // Opened by tapping a notification while the app was closed.
    try {
      final launch = await plugin.getNotificationAppLaunchDetails();
      final payload = launch?.notificationResponse?.payload;
      if (launch?.didNotificationLaunchApp == true && payload != null) {
        notificationTaps.add(payload);
      }
    } catch (_) {}
  }

  Future<bool> schedule(
    List<Map<String, dynamic>> reminders,
    String zone, {
    bool exact = false,
    bool prompt = true,
    Map<String, String> medicineLabels = const {},
    DoseDescriber? describe,
  }) async {
    final snapshot = reminders
        .map((r) => Map<String, dynamic>.from(r))
        .toList();
    final future = _pendingSchedules.then(
      (_) => _schedule(
        snapshot,
        zone,
        exact: exact,
        prompt: prompt,
        medicineLabels: medicineLabels,
        describe: describe,
      ),
    );
    _pendingSchedules = future.then<void>(
      (_) {},
      onError: (Object _, StackTrace __) {},
    );
    return await future;
  }

  Future<bool> _schedule(
    List<Map<String, dynamic>> reminders,
    String zone, {
    required bool exact,
    required bool prompt,
    required Map<String, String> medicineLabels,
    DoseDescriber? describe,
  }) async {
    await init();
    final android = _android;
    var androidAllowed = await android?.areNotificationsEnabled().timeout(
      _bridgeTimeout,
    );
    if (androidAllowed == false && prompt) {
      androidAllowed = await android?.requestNotificationsPermission().timeout(
        const Duration(seconds: 25),
      );
    }
    final ios = plugin
        .resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin
        >();
    final iosAllowed = !prompt
        ? null
        : await ios
              ?.requestPermissions(alert: true, badge: true, sound: true)
              .timeout(const Duration(seconds: 25));
    if (androidAllowed == false || iosAllowed == false) return false;
    exactAlarmActive = android != null && await hasDeviceAlarmPermission();

    final location = tz.getLocation(zone);
    final now = tz.TZDateTime.now(location);
    final today = DateTime.utc(now.year, now.month, now.day);
    final items = <({Map<String, dynamic> row, tz.TZDateTime at})>[];
    for (final r in reminders) {
      final hour = r['hour'], minute = r['minute'];
      if (r['enabled'] != true ||
          r['id'] is! String ||
          r['medicine_id'] is! String ||
          hour is! int ||
          hour < 0 ||
          hour > 23 ||
          minute is! int ||
          minute < 0 ||
          minute > 59)
        continue;
      final start = DateTime.tryParse(r['start_date'] as String? ?? '');
      final end = DateTime.tryParse(r['end_date'] as String? ?? '');
      // Every dose is its own dated alarm, so doses at the same minute can share
      // one alarm. The app refreshes this window each day it is opened.
      for (var d = 0; d < 120; d++) {
        final slot = tz.TZDateTime(
          location,
          now.year,
          now.month,
          now.day + d,
          hour,
          minute,
        );
        final day = DateTime.utc(slot.year, slot.month, slot.day);
        if (end != null && day.isAfter(end)) break;
        if ((start == null || !day.isBefore(start)) &&
            !day.isBefore(today) &&
            slot.isAfter(now)) {
          items.add((row: r, at: slot));
        }
      }
    }
    final groups = groupDoses<tz.TZDateTime>(
      items,
      timeKey: (t) => '${t.year}-${t.month}-${t.day} ${t.hour}:${t.minute}',
    );
    final cap = defaultTargetPlatform == TargetPlatform.iOS ? 60 : 400;
    final desired =
        <
          int,
          ({DoseGroup<tz.TZDateTime> group, DoseText text, String payload})
        >{};
    for (final g in groups.take(cap)) {
      final text =
          describe?.call(g.rows, g.at.hour, g.at.minute) ??
          (
            title: 'Medication reminder',
            body: g.rows
                .map((r) => medicineLabels[r['medicine_id']] ?? '')
                .where((x) => x.isNotEmpty)
                .join(', '),
            popup: const <String, Object>{},
          );
      final payload = dosePayload(
        ids: g.ids,
        day: DateTime.utc(g.at.year, g.at.month, g.at.day),
        hour: g.at.hour,
        minute: g.at.minute,
        text: text.popup,
      );
      final key =
          'medai-dose-v4:${g.at.toIso8601String()}:$zone:$exactAlarmActive:$payload';
      desired[notificationId(key)] = (group: g, text: text, payload: payload);
    }

    final timer = Stopwatch()..start();
    void checkBudget() {
      if (timer.elapsed >= const Duration(seconds: 17)) {
        throw StateError(
          'Reminder update took too long. Tap Save and Schedule to continue.',
        );
      }
    }

    final pending = await plugin.pendingNotificationRequests().timeout(
      _bridgeTimeout,
    );
    final current = <int>{};
    for (final old in pending) {
      // Do not cancel refill alerts or notifications from other features.
      final ours =
          old.payload != null &&
          (old.payload!.startsWith(dosePayloadPrefix) ||
              old.title == 'Medication reminder');
      if (!ours) continue;
      final replacement = desired[old.id];
      if (replacement != null && old.payload == replacement.payload) {
        current.add(old.id);
      } else {
        checkBudget();
        await plugin.cancel(old.id).timeout(_bridgeTimeout);
      }
    }
    for (final entry in desired.entries.where(
      (entry) => !current.contains(entry.key),
    )) {
      checkBudget();
      final d = entry.value;
      await plugin
          .zonedSchedule(
            entry.key,
            d.text.title,
            d.text.body,
            d.group.at,
            _alarmDetails(),
            androidScheduleMode: exactAlarmActive
                ? AndroidScheduleMode.exactAllowWhileIdle
                : AndroidScheduleMode.inexactAllowWhileIdle,
            uiLocalNotificationDateInterpretation:
                UILocalNotificationDateInterpretation.absoluteTime,
            payload: d.payload,
          )
          .timeout(_bridgeTimeout);
    }
    if (defaultTargetPlatform == TargetPlatform.android) {
      final upcoming = desired.entries.toList()
        ..sort((a, b) => a.value.group.at.compareTo(b.value.group.at));
      await DoseAlarmBridge.scheduleScreens([
        for (final e in upcoming.take(48))
          (at: e.value.group.at, payload: e.value.payload, id: e.key),
      ]).timeout(_bridgeTimeout, onTimeout: () => false);
    }
    return true;
  }

  Future<DateTime> localDay(String zone) async {
    return dayNow(zone);
  }

  /// Minutes since midnight in [zone], for "which alarm is next".
  int minuteNow(String zone) {
    ensureZones();
    final now = tz.TZDateTime.now(tz.getLocation(zone));
    return now.hour * 60 + now.minute;
  }

  DateTime dayNow(String zone) {
    ensureZones();
    final now = tz.TZDateTime.now(tz.getLocation(zone));
    return DateTime.utc(now.year, now.month, now.day);
  }

  NotificationDetails _alarmDetails({bool test = false}) => NotificationDetails(
    android: AndroidNotificationDetails(
      'medai_medicine_audible_v3',
      'Medicine alarms',
      channelDescription: 'Audible alarms for scheduled medicine reminders',
      category: AndroidNotificationCategory.alarm,
      audioAttributesUsage: AudioAttributesUsage.alarm,
      sound: const UriAndroidNotificationSound(
        'content://settings/system/alarm_alert',
      ),
      playSound: true,
      importance: Importance.high,
      priority: Priority.high,
      visibility: NotificationVisibility.private,
      autoCancel: true,
      // Notification.FLAG_INSISTENT: repeat the tone, not the notification.
      additionalFlags: test ? null : Int32List.fromList([4]),
      timeoutAfter: test ? 10000 : null,
      // Opens the round Stop / Taken screen, also over the lock screen.
      fullScreenIntent: !test,
    ),
    iOS: const DarwinNotificationDetails(
      presentAlert: true,
      presentBanner: true,
      presentList: true,
      presentSound: true,
    ),
  );

  Future<bool> testAlarm() async {
    await init();
    final android = _android;
    if (await android?.areNotificationsEnabled().timeout(_bridgeTimeout) ==
        false) {
      if (await android?.requestNotificationsPermission().timeout(
            const Duration(seconds: 25),
          ) !=
          true) {
        return false;
      }
    }
    final id = notificationId('medai-alarm-audio-test');
    await plugin.cancel(id).timeout(_bridgeTimeout);
    await plugin
        .show(
          id,
          'Test medicine alarm',
          'Dismiss this test alert when finished.',
          _alarmDetails(test: true),
        )
        .timeout(_bridgeTimeout);
    return true;
  }

  Future<bool> refillAlert(String id) async {
    await init();
    final android = plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    final ios = plugin
        .resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin
        >();
    if (await android?.requestNotificationsPermission() == false) return false;
    if (await ios?.requestPermissions(alert: true, badge: true, sound: true) ==
        false)
      return false;
    await plugin.show(
      notificationId('refill:$id'),
      'Medicine supply is low',
      'Open Med.ai to check your remaining supply and review what you need to buy.',
      const NotificationDetails(
        android: AndroidNotificationDetails(
          'medai_refills',
          'Refill reminders',
          importance: Importance.defaultImportance,
          visibility: NotificationVisibility.private,
        ),
        iOS: DarwinNotificationDetails(),
      ),
    );
    return true;
  }

  static int notificationId(String id) {
    var hash = 0x811c9dc5;
    for (final code in id.codeUnits) {
      hash = ((hash ^ code) * 0x01000193) & 0x7fffffff;
    }
    return hash;
  }

  Future<void> cancelReminder(String id) async {
    await init();
    await plugin.cancel(notificationId(id)).timeout(_bridgeTimeout);
    // A grouped alarm that includes this reminder is cancelled too; callers
    // reschedule afterwards so the other medicines in it ring again.
    for (final entry in await plugin.pendingNotificationRequests().timeout(
      _bridgeTimeout,
    )) {
      final group = readDosePayload(entry.payload);
      if (entry.payload == id || (group?['ids'] as List?)?.contains(id) == true)
        await plugin.cancel(entry.id).timeout(_bridgeTimeout);
    }
  }

  Future<void> cancel() async {
    await init();
    await plugin.cancelAll();
  }
}

/// Payloads of tapped notifications, for screens that open from them.
final notificationTaps = StreamController<String>.broadcast();
