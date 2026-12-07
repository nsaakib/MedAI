import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api.dart';

const trackingStates = {'dispatched', 'en_route', 'arrived', 'onboard'};

enum Stage { loading, signedOut, mustChange, notDriver, ready }

/// Everything the driver sees comes from the server; nothing is assumed locally.
class DriverService extends ChangeNotifier {
  DriverService(this.api, {this.english = false});

  final Api api;
  bool english;
  Stage stage = Stage.loading;
  bool sandbox = false;
  String? org, orgName, error, gpsProblem;
  /// Key of a Strings message that stays until the driver acts (not cleared by the next poll).
  String? notice;
  Map<String, dynamic>? vehicle;
  List<Map<String, dynamic>> jobs = [];
  bool onDuty = false, stale = false, busy = false;
  DateTime? lastSent, updated;
  /// Server time minus phone time, in seconds, for offer countdowns.
  int clockOffset = 0;
  /// Map tiles and credit line from the server's configuration.
  String? tiles, attribution;
  /// The phone's latest GPS fix, also between sends.
  Position? here;
  /// The trip the driver just completed, until they choose what to do next.
  bool justFinished = false;

  Timer? _poll;
  StreamSubscription<Position>? _gps;
  DateTime? _lastTripSend, _lastAvailabilitySend;
  final Set<String> _announced = {}, _ringing = {};
  final _notes = FlutterLocalNotificationsPlugin();
  static const _screen = MethodChannel('org.medai.driver/screen');
  /// Android fixes a channel's sound when it is created, so the alarm sound needs a new channel id.
  static const offerChannel = 'offers_alarm';
  SharedPreferences? _prefs;

  /// The driver asked to be on duty on this phone.
  bool get wantsDuty => _prefs?.getBool('onDuty') ?? false;

  /// What the server says: on duty means the ambulance is available, reserved for an offer, or on a trip.
  bool get dutyOn => activeTrip != null || const {'available', 'reserved'}.contains(vehicle?['status']);

  bool get sharing => _gps != null;

  /// The offer waiting for this driver's answer, if any.
  Map<String, dynamic>? get offer {
    for (final j in jobs) {
      if (j['status'] == 'awaiting_driver') return j;
    }
    return null;
  }

  /// The trip on screen: an active trip, or one the patient asked to cancel.
  Map<String, dynamic>? get currentTrip {
    for (final j in jobs) {
      if (trackingStates.contains(j['status']) || j['status'] == 'cancel_requested') return j;
    }
    return null;
  }

  /// Seconds left to answer an offer, by the server's clock.
  int secondsLeft(Map<String, dynamic> job) {
    final deadline = (job['deadline'] as num?)?.toInt() ?? 0;
    final serverNow = DateTime.now().millisecondsSinceEpoch ~/ 1000 + clockOffset;
    return (deadline - serverNow).clamp(0, 600);
  }

  /// The whole answer window of an offer, for the countdown ring.
  int offerWindow(Map<String, dynamic> job) =>
      (((job['deadline'] as num?) ?? 0) - ((job['updated'] as num?) ?? 0)).toInt().clamp(30, 600);

  void dismissFinished() {
    justFinished = false;
    notifyListeners();
  }

  Map<String, dynamic>? get activeTrip {
    for (final j in jobs) {
      if (trackingStates.contains(j['status'])) return j;
    }
    return null;
  }

  Future<void> start() async {
    _prefs = await SharedPreferences.getInstance();
    english = _prefs!.getBool('english') ?? false;
    await _notes.initialize(const InitializationSettings(
        android: AndroidInitializationSettings('ic_stat_medai')));
    // The first test build used a quiet, one-time channel; remove it so only the alarm channel is listed.
    await _notes
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
        ?.deleteNotificationChannel('offers');
    try {
      final config = await api.call('GET', '/sos/config');
      sandbox = config is Map && config['mode'] == 'sandbox';
      if (config is Map) {
        final map = config['map'];
        if (map is Map) {
          tiles = map['tiles'] as String?;
          attribution = map['attribution'] as String?;
        }
        final serverTime = config['server_time'];
        if (serverTime is num) clockOffset = serverTime.toInt() - DateTime.now().millisecondsSinceEpoch ~/ 1000;
      }
    } catch (_) {}
    api.token = _prefs!.getString('token');
    if (api.token == null) {
      stage = Stage.signedOut;
      notifyListeners();
      return;
    }
    try {
      await _afterSignIn();
    } on ApiError catch (e) {
      if (e.status == 401) {
        await _forget();
      } else {
        error = e.message;
        stage = Stage.signedOut;
      }
      notifyListeners();
    }
  }

  void setEnglish(bool value) {
    english = value;
    _prefs?.setBool('english', value);
    notifyListeners();
  }

  Future<void> signIn(String mobile, String password) async {
    final login = driverLogin(mobile);
    if (login == null) throw ApiError(422, 'badMobile');
    final session = await api.call('POST', '/auth/login', {'email': login, 'password': password});
    api.token = session['token'] as String;
    await _prefs?.setString('token', api.token!);
    await _afterSignIn();
  }

  Future<void> _afterSignIn() async {
    final account = await api.call('GET', '/sos/account');
    if (account['must_change_password'] == true) {
      stage = Stage.mustChange;
      notifyListeners();
      return;
    }
    final roles = (await api.call('GET', '/sos/roles') as List).cast<Map>();
    final mine = roles.where((r) => r['role'] == 'driver').toList();
    if (mine.isEmpty) {
      stage = Stage.notDriver;
      notifyListeners();
      return;
    }
    org = mine.first['org_id'] as String;
    orgName = mine.first['org_name'] as String?;
    stage = Stage.ready;
    await _notes
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
        ?.requestNotificationsPermission();
    await refresh();
    _poll?.cancel();
    _poll = Timer.periodic(const Duration(seconds: 8), (_) => refresh());
    // Resume sharing after the app was restarted on duty or during a trip.
    if ((_prefs?.getBool('onDuty') ?? false) || activeTrip != null) {
      await _startGps();
    }
    notifyListeners();
  }

  Future<void> changePassword(String current, String next) async {
    await api.call('POST', '/sos/account/password', {'current': current, 'new': next});
    await _afterSignIn();
  }

  Future<void> signOut() async {
    await _stopGps();
    if (org != null && vehicle?['status'] == 'available') {
      try {
        await api.call('POST', '/sos/driver/$org/duty', {'on': false});
      } catch (_) {}
    }
    try {
      await api.call('POST', '/auth/logout');
    } catch (_) {}
    await _forget();
    notifyListeners();
  }

  Future<void> _forget() async {
    _poll?.cancel();
    await _stopGps();
    api.token = null;
    org = orgName = vehicle = notice = null;
    jobs = [];
    onDuty = false;
    await _prefs?.remove('token');
    await _prefs?.setBool('onDuty', false);
    stage = Stage.signedOut;
  }

  String get _base => '/sos/driver/${Uri.encodeComponent(org!)}';

  Future<void> refresh() async {
    if (stage != Stage.ready || org == null) return;
    try {
      final results = await Future.wait([api.call('GET', '$_base/vehicle'), api.call('GET', '$_base/jobs')]);
      vehicle = (results[0] as Map?)?.cast<String, dynamic>();
      jobs = (results[1] as List).map((j) => (j as Map).cast<String, dynamic>()).toList();
      stale = false;
      updated = DateTime.now();
      error = null;
      _announceOffers();
      if (activeTrip != null && _gps == null) await _startGps();
      // A trip that ended elsewhere (cancelled, handed back) must not leave sharing on when off duty.
      if (activeTrip == null && !wantsDuty && _gps != null) await _stopGps();
      // The server took the ambulance off duty (offer not answered, operator, or no signal):
      // stop sharing and tell the driver, instead of showing "on duty" that is no longer true.
      if (activeTrip == null && wantsDuty && !dutyOn && vehicle != null) {
        await _prefs?.setBool('onDuty', false);
        await _stopGps();
        notice = 'serverOffDuty';
      }
    } on ApiError catch (e) {
      if (e.status == 401) {
        await _forget();
      } else if (e.status == 403) {
        stage = Stage.mustChange;
      } else {
        stale = true;
      }
    }
    notifyListeners();
  }

  void _announceOffers() {
    final waiting = <String>{};
    for (final j in jobs) {
      final id = (j['assignment'] as Map?)?['id'] as String?;
      if (j['status'] != 'awaiting_driver' || id == null) continue;
      waiting.add(id);
      if (!_announced.add(id)) continue;
      // Ring for the offer's own window (deadline minus the moment it was offered), so no clock sync is needed.
      final window = ((j['deadline'] as num? ?? 0) - (j['updated'] as num? ?? 0)).toInt().clamp(30, 600);
      _ringing.add(id);
      _ring(id, window);
    }
    // Accepted, rejected, expired or given to someone else: stop ringing at once.
    final ended = _ringing.difference(waiting);
    for (final id in ended) {
      _silence(id);
    }
    _ringing.removeAll(ended);
  }

  /// Rings like an alarm (also on silent) and wakes a locked phone with a small alarm screen that
  /// shows no patient details. Falls back to a plain notification if the native side is missing.
  Future<void> _ring(String id, int window) async {
    final t = english
        ? {
            'title': 'New ambulance offer', 'body': 'Open the app to accept or reject.',
            'lockedBody': 'Unlock to see the offer and accept or reject it.', 'unlock': 'Unlock to view',
            'secondsLeft': 'seconds left', 'channel': 'Ambulance offers',
            'channelDescription': 'Rings like an alarm, even on silent, until the offer is answered or expires.',
          }
        : {
            'title': 'নতুন অ্যাম্বুলেন্স অফার', 'body': 'অ্যাপ খুলে গ্রহণ বা প্রত্যাখ্যান করুন।',
            'lockedBody': 'আনলক করে অফার দেখুন এবং গ্রহণ বা প্রত্যাখ্যান করুন।', 'unlock': 'আনলক করে দেখুন',
            'secondsLeft': 'সেকেন্ড বাকি', 'channel': 'অ্যাম্বুলেন্স অফার',
            'channelDescription': 'সাইলেন্ট মোডেও অ্যালার্মের মতো বাজে, অফারের উত্তর না দেওয়া বা সময় শেষ না হওয়া পর্যন্ত।',
          };
    try {
      await _screen.invokeMethod('showOffer', {'id': _noteId(id), 'seconds': window, 'text': t});
    } catch (_) {
      await _notes.show(
        _noteId(id),
        t['title'],
        t['body'],
        NotificationDetails(
          android: AndroidNotificationDetails(offerChannel, t['channel']!,
              channelDescription: t['channelDescription'],
              importance: Importance.max,
              priority: Priority.max,
              category: AndroidNotificationCategory.call,
              fullScreenIntent: true,
              visibility: NotificationVisibility.public,
              audioAttributesUsage: AudioAttributesUsage.alarm,
              sound: const UriAndroidNotificationSound('content://settings/system/alarm_alert'),
              playSound: true,
              enableVibration: true,
              vibrationPattern: Int64List.fromList([0, 800, 400, 800, 400, 800]),
              additionalFlags: Int32List.fromList([4]),
              timeoutAfter: window * 1000,
              ongoing: true,
              autoCancel: true),
        ),
      );
    }
  }

  int _noteId(String id) => id.hashCode & 0x7fffffff;

  /// Stops the ring and closes the alarm screen.
  void _silence(String id) {
    _screen.invokeMethod('cancelOffer', {'id': _noteId(id)}).catchError((_) => null);
    _notes.cancel(_noteId(id));
  }

  /// The driver has the offer open in the app: the alarm has done its job.
  void silenceOffer(Map<String, dynamic> job) {
    final id = job['assignment']?['id'] as String?;
    if (id != null) _silence(id);
  }

  Future<void> setDuty(bool on) async {
    justFinished = false;
    busy = true;
    notifyListeners();
    try {
      if (on) {
        notice = null;
        if (!await _gpsReady()) return;
        final result = await api.call('POST', '$_base/duty', {'on': true});
        vehicle = {...?vehicle, 'status': result['status']};
        await _prefs?.setBool('onDuty', true);
        await _startGps();
        // Android 14+ needs this special access before an offer can wake a locked screen. Ask once; the tip stays.
        if (!(_prefs?.getBool('askedFullScreen') ?? false)) {
          await _prefs?.setBool('askedFullScreen', true);
          await askFullScreen();
        }
      } else {
        final result = await api.call('POST', '$_base/duty', {'on': false});
        vehicle = {...?vehicle, 'status': result['status']};
        await _prefs?.setBool('onDuty', false);
        if (activeTrip == null) await _stopGps();
      }
      error = null;
    } on ApiError catch (e) {
      error = e.message;
    } finally {
      busy = false;
      notifyListeners();
    }
    await refresh();
  }

  /// Opens Android's "Full screen notifications" page for this app, only if the access is missing.
  Future<void> askFullScreen() async {
    try {
      await _notes
          .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
          ?.requestFullScreenIntentPermission();
    } on PlatformException {
      // Another permission screen is already open; the tip button lets the driver try again.
    }
  }

  Future<bool> _gpsReady() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      gpsProblem = 'gpsOff';
      return false;
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) permission = await Geolocator.requestPermission();
    if (permission == LocationPermission.denied || permission == LocationPermission.deniedForever) {
      gpsProblem = 'gpsDenied';
      return false;
    }
    gpsProblem = null;
    return true;
  }

  Future<void> _startGps() async {
    if (_gps != null || !await _gpsReady()) {
      notifyListeners();
      return;
    }
    onDuty = true;
    // A foreground service with a permanent notification keeps GPS running with the screen off.
    final settings = AndroidSettings(
      accuracy: LocationAccuracy.high,
      distanceFilter: 0,
      intervalDuration: const Duration(seconds: 5),
      foregroundNotificationConfig: ForegroundNotificationConfig(
        notificationTitle: 'Med.ai Driver',
        notificationText: english ? 'On duty · sharing location' : 'ডিউটিতে আছেন · অবস্থান শেয়ার হচ্ছে',
        notificationChannelName: english ? 'Location sharing' : 'অবস্থান শেয়ার',
        enableWakeLock: true,
        setOngoing: true,
        notificationIcon: AndroidResource(name: 'ic_stat_medai', defType: 'drawable'),
      ),
    );
    _gps = Geolocator.getPositionStream(locationSettings: settings).listen(_send, onError: (_) {
      gpsProblem = 'gpsOff';
      notifyListeners();
    });
    notifyListeners();
  }

  Future<void> _stopGps() async {
    await _gps?.cancel();
    _gps = null;
    onDuty = false;
  }

  Future<void> _send(Position p) async {
    here = p;
    if (org == null) return;
    final now = DateTime.now();
    final trip = activeTrip;
    final fix = {
      'lat': p.latitude,
      'lng': p.longitude,
      'accuracy': p.accuracy.clamp(0, 20000),
      'observed_at': p.timestamp.millisecondsSinceEpoch ~/ 1000,
    };
    try {
      if (trip != null) {
        if (_lastTripSend != null && now.difference(_lastTripSend!) < const Duration(seconds: 6)) return;
        _lastTripSend = now;
        await api.call('POST', '$_base/jobs/${trip['assignment']['id']}/location', fix);
      } else if (vehicle?['status'] == 'available') {
        if (_lastAvailabilitySend != null && now.difference(_lastAvailabilitySend!) < const Duration(seconds: 60)) return;
        _lastAvailabilitySend = now;
        await api.call('POST', '$_base/availability-location', fix);
      } else {
        return;
      }
      lastSent = now;
      gpsProblem = null;
    } on ApiError catch (e) {
      if (e.status == 409 && trip == null) {
        // The ambulance is no longer available (operator or no-signal rule): refresh shows why.
        await refresh();
      } else if (e.status == 401) {
        await _forget();
      }
      error = e.status == 0 ? null : e.message;
      stale = e.status == 0;
    }
    notifyListeners();
  }

  Future<void> act(Map<String, dynamic> job, String action, [String reason = '']) async {
    busy = true;
    notifyListeners();
    try {
      await api.call('POST', '$_base/jobs/${job['assignment']['id']}', {'action': action, 'reason': reason});
      error = null;
      if (action == 'complete') {
        // After a trip the ambulance is busy until the driver turns duty back on.
        await _prefs?.setBool('onDuty', false);
        await _stopGps();
        justFinished = true;
      }
      if (action == 'accept' || action == 'reject') {
        silenceOffer(job);
      }
      if (action == 'accept') {
        _lastTripSend = null;
        await _startGps();
      }
    } on ApiError catch (e) {
      error = e.message;
    } finally {
      busy = false;
    }
    await refresh();
  }

  @override
  void dispose() {
    _poll?.cancel();
    _gps?.cancel();
    super.dispose();
  }
}
