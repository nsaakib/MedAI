import 'package:flutter/services.dart';

/// The round alarm screen is native Android, so it can open over the lock
/// screen without opening the app. "Taken" taps wait there until the app
/// records them in the encrypted health record.
class DoseAlarmBridge {
  static const _channel = MethodChannel('medai/alarm');

  static Future<List<({List<String> ids, String day})>> pending() async {
    try {
      final rows = await _channel.invokeListMethod<Object?>('pendingTaken');
      return [
        for (final row in rows ?? const [])
          if (row is Map && row['ids'] is List && row['day'] is String)
            (
              ids: [for (final id in row['ids'] as List) '$id'],
              day: row['day'] as String,
            ),
      ];
    } on MissingPluginException {
      return const [];
    } on PlatformException {
      return const [];
    }
  }

  /// Removes the first [count] taps once they are saved.
  static Future<void> clear(int count) async {
    try {
      await _channel.invokeMethod('clearTaken', count);
    } on MissingPluginException {
      // Not Android.
    }
  }

  /// Opens the round alarm screen at each time, the way clock apps do, so it
  /// appears even when the screen is off. [items] hold the time, the alarm's
  /// payload and its notification id. Returns false when Android does not
  /// allow exact alarms; the notification still rings then.
  static Future<bool> scheduleScreens(
    List<({DateTime at, String payload, int id})> items,
  ) async {
    try {
      return await _channel.invokeMethod<bool>('scheduleScreens', [
            for (final i in items)
              {
                'at': i.at.millisecondsSinceEpoch,
                'payload': i.payload,
                'id': i.id,
              },
          ]) ??
          false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  /// Whether the round alarm may open while the phone is in use.
  static Future<bool> canShowOverApps() async {
    try {
      return await _channel.invokeMethod<bool>('canShowOverApps') ?? true;
    } on MissingPluginException {
      return true;
    } on PlatformException {
      return true;
    }
  }

  /// Opens Android's "Display over other apps" switch for Med.ai.
  static Future<void> openShowOverApps() async {
    try {
      await _channel.invokeMethod('openShowOverApps');
    } on MissingPluginException {
      // Not Android.
    } on PlatformException {
      // Settings screen missing on this phone.
    }
  }

  /// Called when "Taken" is tapped while the app is running.
  static void listen(Future<void> Function() onTaken) {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'taken') await onTaken();
    });
  }
}
