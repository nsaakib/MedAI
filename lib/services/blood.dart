import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import 'api.dart';

/// Blood requests between Med.ai users: the donor profile, the requests this
/// account can see, and the free Firebase alerts that bring new ones.
class Blood extends ChangeNotifier {
  Blood._();
  static final instance = Blood._();

  Map<String, dynamic>? donor;
  List<Map<String, dynamic>> matching = [], answered = [], mine = [];
  bool loaded = false, loading = false;
  String? error;
  DateTime? _last;

  static const groups = ['A+', 'A-', 'B+', 'B-', 'O+', 'O-', 'AB+', 'AB-'];

  List<Map<String, dynamic>> _rows(Object? value) => [
    for (final r in value as List? ?? const [])
      if (r is Map) Map<String, dynamic>.from(r),
  ];

  /// Reloads at most every [fresh] unless forced.
  Future<void> refresh(
    Api api, {
    bool force = false,
    Duration fresh = const Duration(seconds: 45),
  }) async {
    if (api.token == null || loading) return;
    if (!force && _last != null && DateTime.now().difference(_last!) < fresh) {
      return;
    }
    loading = true;
    try {
      final me = await api.request('GET', '/blood/me');
      final feed = await api.request('GET', '/blood/feed');
      donor = me['donor'] is Map
          ? Map<String, dynamic>.from(me['donor'] as Map)
          : null;
      matching = _rows(feed['matching']);
      answered = _rows(feed['answered']);
      mine = _rows(feed['mine']);
      loaded = true;
      error = null;
      _last = DateTime.now();
    } catch (e) {
      error = e is ApiError ? e.message : '$e';
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  Future<void> saveDonor(Api api, Map<String, dynamic> body) async {
    final r = await api.request('PUT', '/blood/me', body);
    donor = Map<String, dynamic>.from(r['donor'] as Map);
    await BloodPush.register(api);
    await refresh(api, force: true);
  }

  Future<void> leave(Api api) async {
    await api.request('DELETE', '/blood/me');
    donor = null;
    await refresh(api, force: true);
  }

  void clear() {
    donor = null;
    matching = [];
    answered = [];
    mine = [];
    loaded = false;
    _last = null;
    notifyListeners();
  }
}

// ---- Free alerts (Firebase Cloud Messaging) ------------------------------

const _apiKey = String.fromEnvironment('FIREBASE_API_KEY');
const _appId = String.fromEnvironment('FIREBASE_APP_ID');
const _senderId = String.fromEnvironment('FIREBASE_SENDER_ID');
const _projectId = String.fromEnvironment('FIREBASE_PROJECT_ID');

/// Alerts work only in a build made with the Firebase settings. Without them
/// donors still see requests whenever they open Med.ai.
bool get bloodPushConfigured =>
    _apiKey.isNotEmpty &&
    _appId.isNotEmpty &&
    _senderId.isNotEmpty &&
    _projectId.isNotEmpty;

const _options = FirebaseOptions(
  apiKey: _apiKey,
  appId: _appId,
  messagingSenderId: _senderId,
  projectId: _projectId,
);

const bloodPayloadPrefix = 'medai-blood:';

/// The same number for the same request, in every isolate and every run.
int bloodNotificationId(String requestId) {
  var h = 0x811c9dc5;
  for (final c in requestId.codeUnits) {
    h = ((h ^ c) * 0x01000193) & 0x7fffffff;
  }
  return 500000 + h % 400000000;
}

String _digits(String v) => v.replaceAllMapped(
  RegExp(r'\d'),
  (m) => '০১২৩৪৫৬৭৮৯'[int.parse(m[0]!)],
);

/// Shows, updates or removes the alert for one request.
Future<void> showBloodAlert(Map<String, dynamic> data) async {
  if (data['kind'] != 'blood') return;
  final id = '${data['request_id'] ?? ''}';
  if (id.isEmpty) return;
  final plugin = FlutterLocalNotificationsPlugin();
  await plugin.initialize(
    const InitializationSettings(
      android: AndroidInitializationSettings('ic_stat_medai'),
      iOS: DarwinInitializationSettings(
        requestAlertPermission: false,
        requestBadgePermission: false,
        requestSoundPermission: false,
      ),
    ),
  );
  final number = bloodNotificationId(id);
  final action = '${data['action']}';
  final group = '${data['group'] ?? ''}';
  final bags = _digits('${data['bags'] ?? ''}');
  final hospital = '${data['hospital'] ?? ''}';
  if (action == 'close') {
    await plugin.cancel(number);
    return;
  }
  final (title, body) = switch (action) {
    'new' => ('🩸 $group রক্ত লাগবে · $bags ব্যাগ', hospital),
    'promoted' => (
      'আপনি এখন নিশ্চিত দাতা',
      '$group রক্ত · $hospital। দেখতে চাপুন।',
    ),
    'answered' => ('একজন দাতা সাড়া দিয়েছেন', '$group রক্তের অনুরোধ · দেখতে চাপুন'),
    'withdrawn' => ('একজন দাতা আসতে পারছেন না', 'আপনার $group অনুরোধ আবার পাঠানো হয়েছে'),
    _ => ('Med.ai রক্তদান', 'দেখতে চাপুন'),
  };
  await plugin.show(
    number,
    title,
    body,
    const NotificationDetails(
      android: AndroidNotificationDetails(
        'medai_blood_v1',
        'Blood requests',
        channelDescription: 'Someone nearby needs your blood group',
        importance: Importance.high,
        priority: Priority.high,
        category: AndroidNotificationCategory.message,
        visibility: NotificationVisibility.public,
        autoCancel: true,
      ),
      iOS: DarwinNotificationDetails(presentAlert: true, presentSound: true),
    ),
    payload: '$bloodPayloadPrefix$id',
  );
}

@pragma('vm:entry-point')
Future<void> bloodBackgroundMessage(RemoteMessage message) async {
  WidgetsFlutterBinding.ensureInitialized();
  if (!bloodPushConfigured) return;
  await Firebase.initializeApp(options: _options);
  await showBloodAlert(message.data);
}

class BloodPush {
  static bool _started = false;
  static StreamSubscription<String>? _refresh;
  static StreamSubscription<RemoteMessage>? _foreground;

  /// Starts Firebase once. Call early in main().
  static Future<void> start() async {
    if (!bloodPushConfigured || _started || kIsWeb) return;
    try {
      await Firebase.initializeApp(options: _options);
      FirebaseMessaging.onBackgroundMessage(bloodBackgroundMessage);
      _started = true;
    } catch (_) {}
  }

  /// Sends this phone's alert address to Med.ai for the signed-in account.
  static Future<void> register(Api api) async {
    if (!_started || api.token == null) return;
    try {
      final messaging = FirebaseMessaging.instance;
      await messaging.requestPermission();
      // The registration token is what the server's FCM v1 send expects.
      // ignore: deprecated_member_use
      final token = await messaging.getToken();
      if (token != null) {
        await api.request('POST', '/blood/device', {'token': token});
      }
      // ignore: deprecated_member_use
      _refresh ??= messaging.onTokenRefresh.listen((t) {
        api.request('POST', '/blood/device', {'token': t}).catchError((_) {});
      });
      _foreground ??= FirebaseMessaging.onMessage.listen((m) {
        showBloodAlert(m.data).catchError((_) {});
        Blood.instance.refresh(api, force: true);
      });
    } catch (_) {}
  }
}
