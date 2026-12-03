import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../design.dart';
import '../models.dart';
import '../services/api.dart';
import 'medai_tracking_map.dart';
import 'sos_pickers.dart';
import 'sos_text.dart';
import 'sos_trip.dart';

bool isSosRoute(String? name) {
  if (name == '/ambulance-sos') return true;
  final u = name == null ? null : Uri.tryParse(name);
  return u?.scheme == 'medai' &&
      u?.host == 'sos' &&
      u?.path == '/ambulance-sos';
}

class EmergencySosEntry extends StatelessWidget {
  const EmergencySosEntry({super.key});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Semantics(
      button: true,
      child: Material(
        color: sosRed,
        elevation: 4,
        shadowColor: const Color(0x66c5161d),
        borderRadius: BorderRadius.circular(20),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => go(context, 'ambulance-sos'),
          child: const Padding(
            padding: EdgeInsets.all(16),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 29,
                  backgroundColor: Colors.white,
                  child: Icon(Icons.emergency, size: 34, color: sosRed),
                ),
                SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'জরুরি অ্যাম্বুলেন্স',
                        style: TextStyle(
                          fontFamily: 'NotoSansBengali',
                          fontSize: 22,
                          height: 1.3,
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        'Emergency Ambulance',
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 15,
                          color: Colors.white,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(
                  Icons.arrow_forward_rounded,
                  color: Colors.white,
                  size: 30,
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

/// Sent as the request's `emergency` field. Keys match the server.
const emergencyTypes = [
  ('accident', 'Accident', 'দুর্ঘটনা', Icons.car_crash_outlined),
  ('unconscious', 'Unconscious', 'অজ্ঞান', Icons.airline_seat_flat_outlined),
  ('breathing', 'Breathing difficulty', 'শ্বাসকষ্ট', Icons.air),
  ('chest_pain', 'Chest pain', 'বুকে ব্যথা', Icons.monitor_heart_outlined),
  ('injury', 'Injury', 'আঘাত', Icons.healing_outlined),
  ('other', 'Other', 'অন্যান্য', Icons.more_horiz),
];

class EmergencySosLive extends StatefulWidget {
  const EmergencySosLive({super.key});
  @override
  State<EmergencySosLive> createState() => _EmergencySosLiveState();
}

class _EmergencySosLiveState extends State<EmergencySosLive>
    with WidgetsBindingObserver {
  static const limit = Duration(seconds: 7);
  static const activeStates = {
    'queued',
    'awaiting_driver',
    'dispatched',
    'en_route',
    'arrived',
    'onboard',
    'cancel_requested',
  };

  final phone = TextEditingController(), notes = TextEditingController();
  final scroll = ScrollController();
  final equipment = <String>{};
  String address = '';
  String? account, category, emergency, advisory, phoneError, resultId;
  LatLng? pickup;
  double? accuracy;
  Map<String, dynamic>? draft, request, destination;
  List<Map<String, dynamic>>? near;

  bool loaded = false, enabled = false, sandbox = false;
  bool configResolved = false, refreshing = false, refreshFailed = false;
  bool gps = false, gpsTried = false, gpsFailed = false, sending = false;
  // The phone setting that blocks GPS, opened by the main button.
  Future<bool> Function()? gpsSettings;
  bool gpsSettingsOpened = false;
  // Location is on but Med.ai is not allowed to use it.
  bool gpsDenied = false;
  bool checkingNear = false, confirming = false;
  bool roadEnabled = false, loadingRoad = false, addressSearch = false;
  int serverOffset = 0, requestVersion = 0, gpsVersion = 0;
  DateTime? lastRefreshed, lastRouteAttempt, roadAt;
  String? mapTiles, mapCredit, routeRequestId;
  RoadInfo road = const RoadInfo();
  // Kept on this screen so an expired fix can be shown as "last known".
  String? lastTripId;
  LatLng? lastVehicle;
  int? lastVehicleAt;
  Timer? timer;

  bool isActive(String? state) => activeStates.contains(state);
  int get serverNow =>
      DateTime.now().millisecondsSinceEpoch ~/ 1000 + serverOffset;

  bool get vehicleLive =>
      (request?['assignment'] as Map?)?['location'] is Map &&
      lastVehicleAt != null &&
      serverNow - lastVehicleAt! <= 35;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    SosLanguage.restore();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    unawaited(refresh());
    if (gpsSettingsOpened && pickup == null) {
      gpsSettingsOpened = false;
      unawaited(locate());
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final s = Scope.of(context);
    if (loaded && account == s.userId) return;
    account = s.userId;
    loaded = true;
    enabled = sandbox = configResolved = refreshFailed = false;
    gps = gpsTried = gpsFailed = sending = confirming = checkingNear = false;
    gpsSettings = null;
    gpsSettingsOpened = false;
    roadEnabled = addressSearch = false;
    gpsVersion++;
    requestVersion++;
    lastRefreshed = lastRouteAttempt = roadAt = null;
    mapTiles = mapCredit = routeRequestId = resultId = null;
    category = emergency = advisory = phoneError = null;
    request = draft = destination = null;
    pickup = lastVehicle = null;
    accuracy = null;
    lastTripId = null;
    lastVehicleAt = null;
    near = null;
    road = const RoadInfo();
    address = '';
    phone.text = s.phone;
    notes.clear();
    equipment.clear();
    timer ??= Timer.periodic(const Duration(seconds: 5), (_) => refresh());
    WidgetsBinding.instance.addPostFrameCallback((_) => refresh());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    timer?.cancel();
    phone.dispose();
    notes.dispose();
    scroll.dispose();
    super.dispose();
  }

  Future<void> refresh() async {
    if (!mounted || refreshing || sending) return;
    setState(() => refreshing = true);
    final s = Scope.of(context), owner = account, version = requestVersion;
    try {
      final config =
          await s.api.request('GET', '/sos/config').timeout(limit) as Map;
      if (!mounted || owner != account) return;
      setState(() {
        sandbox = config['mode'] == 'sandbox';
        if (!configResolved && sandbox) phone.text = '01700000000';
        configResolved = true;
        enabled = config['enabled'] == true;
        roadEnabled = config['road_routing'] == true;
        addressSearch = config['address_search'] == true;
        final clock = config['server_time'];
        if (clock is int) {
          serverOffset = clock - DateTime.now().millisecondsSinceEpoch ~/ 1000;
        }
        final tiles = config['map'];
        mapTiles = tiles is Map ? tiles['tiles'] as String? : null;
        mapCredit = tiles is Map ? tiles['attribution'] as String? : null;
      });
      final rows = !s.signedIn || s.needsSignIn
          ? null
          : await s.api.request('GET', '/sos/requests').timeout(limit) as List;
      if (!mounted ||
          owner != account ||
          sending ||
          version != requestVersion) {
        return;
      }
      setState(() {
        if (rows != null) {
          accept(
            rows.isEmpty ? null : Map<String, dynamic>.from(rows.first as Map),
          );
          if (isActive(request?['status'] as String?)) {
            draft = null;
            advisory = null;
          }
        }
        lastRefreshed = DateTime.now();
        refreshFailed = false;
      });
      unawaited(refreshRoad(s.api));
      if (rows != null &&
          enabled &&
          !gpsTried &&
          pickup == null &&
          !isActive(request?['status'] as String?)) {
        unawaited(locate());
      }
    } catch (_) {
      if (mounted && owner == account && version == requestVersion) {
        setState(() => refreshFailed = true);
      }
    } finally {
      if (mounted) setState(() => refreshing = false);
    }
  }

  /// Store the server's version of the request. Call inside setState.
  void accept(Map<String, dynamic>? next) {
    final previous = request;
    request = next;
    final id = next?['id'] as String?, state = next?['status'] as String?;
    if (id != lastTripId) {
      lastTripId = id;
      lastVehicle = null;
      lastVehicleAt = null;
    }
    if (next == null) return;
    final trip = next['assignment'] as Map?;
    if (trip == null || state == 'awaiting_driver') {
      lastVehicle = null;
      lastVehicleAt = null;
    } else if (trip['location'] is Map) {
      lastVehicle = point(trip['location'] as Map);
      lastVehicleAt = trip['location_recorded'] as int?;
    }
    if (isActive(state)) {
      confirming = false;
      resultId = id;
      return;
    }
    // Show how a request ended if it was followed here or ended recently.
    final updated = next['updated'];
    if (previous == null && updated is int && serverNow - updated < 1800) {
      resultId = id;
    }
  }

  Future<void> refreshRoad(Api api) async {
    final id = request?['id'] as String?, status = request?['status'];
    final trip = request?['assignment'] as Map?;
    if (id != routeRequestId) {
      routeRequestId = id;
      lastRouteAttempt = null;
    }
    if (!roadEnabled ||
        id == null ||
        (status != 'dispatched' && status != 'en_route') ||
        trip?['location'] == null) {
      if (mounted) setState(() => road = const RoadInfo());
      lastRouteAttempt = null;
      return;
    }
    final clock = DateTime.now(), previous = lastRouteAttempt;
    if (loadingRoad ||
        (previous != null &&
            clock.difference(previous) < const Duration(seconds: 15))) {
      return;
    }
    lastRouteAttempt = clock;
    loadingRoad = true;
    final owner = account;
    var found = const RoadInfo();
    try {
      found = RoadInfo.read(
        await api.request('GET', '/sos/requests/$id/route').timeout(limit)
            as Map,
      );
    } catch (_) {
      // A routing outage must not interrupt GPS tracking or dispatch.
    } finally {
      loadingRoad = false;
    }
    if (!mounted ||
        owner != account ||
        request?['id'] != id ||
        lastRouteAttempt != clock) {
      return;
    }
    setState(() {
      road = found;
      roadAt = DateTime.now();
    });
  }

  LatLng point(Map p) =>
      LatLng((p['lat'] as num).toDouble(), (p['lng'] as num).toDouble());

  Future<void> dial(String number) async {
    final safe = number.replaceAll(RegExp(r'[^+0-9]'), '');
    // ACTION_DIAL opens the phone's own dialer. A plain tel: link may first ask
    // which app to use when another calling app is installed.
    try {
      if (safe.isNotEmpty &&
          await const MethodChannel('medai/dial').invokeMethod('dial', safe) ==
              true) {
        return;
      }
    } catch (_) {}
    try {
      if (safe.isNotEmpty && await launchUrl(Uri(scheme: 'tel', path: safe))) {
        return;
      }
    } catch (_) {}
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (c) => Theme(
        data: sosTheme(context),
        child: AlertDialog(
          title: Text(
            st(
              'ফোন থেকে এই নম্বরে কল করুন',
              'Call this number from your phone',
            ),
          ),
          content: Text(
            safe,
            style: const TextStyle(fontSize: 32, fontWeight: FontWeight.w700),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c),
              child: Text(st('ঠিক আছে', 'OK')),
            ),
          ],
        ),
      ),
    );
  }

  void setPin(LatLng pin, {double? precision, String place = ''}) =>
      setState(() {
        gpsVersion++;
        gps = gpsFailed = false;
        gpsSettings = null;
        pickup = pin;
        accuracy = precision;
        address = place;
        near = null;
      });

  Future<void> locate() async {
    if (gps || draft != null || sending) return;
    final version = ++gpsVersion;
    setState(() {
      gps = gpsTried = true;
      gpsFailed = false;
      gpsSettings = null;
    });
    Future<bool> Function()? blockedBy;
    var denied = false;
    // A pin placed while GPS is still searching wins over the GPS result.
    bool current() => mounted && version == gpsVersion;
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        blockedBy = Geolocator.openLocationSettings;
        throw StateError('GPS is off.');
      }
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        if (permission == LocationPermission.deniedForever) {
          blockedBy = Geolocator.openAppSettings;
        }
        denied = true;
        throw StateError('Location denied.');
      }
      final p = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 10),
        ),
      );
      if (current()) {
        setPin(
          LatLng(p.latitude, p.longitude),
          precision: p.accuracy.clamp(0, 20000).toDouble(),
        );
      }
    } catch (_) {
      if (current()) {
        setState(() {
          gps = false;
          gpsFailed = true;
          gpsSettings = blockedBy;
          gpsDenied = denied;
        });
      }
    }
  }

  Future<void> openGpsSettings() async {
    gpsSettingsOpened = true;
    try {
      if (await gpsSettings!()) return;
    } catch (_) {}
    gpsSettingsOpened = false;
    if (mounted) await locate();
  }

  Map<String, dynamic> pickupJson(LatLng p) => {
    'lat': p.latitude,
    'lng': p.longitude,
    if (accuracy != null) 'accuracy': accuracy,
  };

  Future<void> nearby() async {
    final p = pickup;
    if (p == null || checkingNear) return;
    final owner = account, wanted = category;
    final gear = equipment.toList()..sort();
    setState(() => checkingNear = true);
    List<Map<String, dynamic>>? found;
    try {
      final rows =
          await Scope.of(context).api
                  .request('POST', '/sos/nearby', {
                    ...pickupJson(p),
                    'equipment': gear,
                    'category': wanted,
                  })
                  .timeout(limit)
              as List;
      found = rows.map((r) => Map<String, dynamic>.from(r as Map)).toList();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              st(
                'এখন কাছের সেবা দেখা যাচ্ছে না।',
                'Nearby services could not be checked.',
              ),
            ),
          ),
        );
      }
    }
    if (!mounted) return;
    setState(() {
      checkingNear = false;
      final same =
          owner == account &&
          p == pickup &&
          wanted == category &&
          (equipment.toList()..sort()).join() == gear.join();
      if (same) near = found;
    });
  }

  Future<void> send() async {
    if (sending) return;
    if (draft == null) {
      final p = pickup;
      final number = latinDigits(phone.text).replaceAll(RegExp(r'[\s-]+'), '');
      if (!enabled || p == null) return;
      if (!RegExp(r'^(?:\+?88)?01[3-9][0-9]{8}$').hasMatch(number)) {
        setState(
          () => phoneError = st(
            '১১ সংখ্যার মোবাইল নম্বর লিখুন, যেমন ০১৭১২৩৪৫৬৭৮',
            'Enter an 11-digit mobile number, such as 01712345678',
          ),
        );
        if (scroll.hasClients) {
          unawaited(
            scroll.animateTo(
              0,
              duration: const Duration(milliseconds: 250),
              curve: Curves.easeOut,
            ),
          );
        }
        return;
      }
      draft = {
        ...pickupJson(p),
        'phone': number,
        'address': address,
        'note': notes.text.trim(),
        'emergency': ?emergency,
        'equipment': equipment.toList(),
        'category': category,
        'consent': true,
        'allow_reroute': true,
        if (destination != null) 'destination': destination,
        'request_key': identifier(),
      };
    }
    final body = draft!, owner = account;
    requestVersion++;
    setState(() {
      sending = true;
      advisory = phoneError = null;
    });
    try {
      final response =
          await Scope.of(
                context,
              ).api.request('POST', '/sos/requests', body).timeout(limit)
              as Map;
      if (!mounted || owner != account) return;
      setState(() {
        accept(Map<String, dynamic>.from(response));
        resultId = request?['id'] as String?;
        draft = null;
        confirming = false;
      });
    } catch (e) {
      if (!mounted || owner != account) return;
      final refused = e is ApiError && e.status >= 400 && e.status < 500;
      setState(() {
        if (refused) draft = null;
        advisory = refused
            ? st(
                'অনুরোধ নেওয়া হয়নি। তথ্য দেখে আবার চেষ্টা করুন অথবা ৯৯৯-এ কল করুন।',
                'The request was not accepted: ${e.message}',
              )
            : st(
                'অনুরোধ পৌঁছেছে কি না নিশ্চিত নয়। “আবার পাঠান” চাপুন, একই অনুরোধ দুবার তৈরি হবে না। দেরি হলে ৯৯৯-এ কল করুন।',
                'We could not confirm your request arrived. Tap Send again; it will not create a second request. Call 999 if help is delayed.',
              );
      });
    } finally {
      if (mounted && owner == account) setState(() => sending = false);
    }
  }

  Future<void> cancel() async {
    final key = request?['id'], owner = account;
    if (key == null || sending) return;
    final accepted = !{
      'queued',
      'awaiting_driver',
    }.contains(request?['status']);
    final yes = await showDialog<bool>(
      context: context,
      builder: (c) => Theme(
        data: sosTheme(context),
        child: AlertDialog(
          title: Text(
            st('অ্যাম্বুলেন্স বাতিল করবেন?', 'Cancel the ambulance?'),
          ),
          content: accepted
              ? Text(
                  st(
                    'অ্যাম্বুলেন্স নিশ্চিত হয়ে গেছে, তাই সেবাকেন্দ্র বাতিল নিশ্চিত করবে।',
                    'The ambulance is already confirmed, so the center must confirm the cancellation.',
                  ),
                )
              : null,
          actionsOverflowButtonSpacing: 8,
          actions: [
            OutlinedButton(
              onPressed: () => Navigator.pop(c, true),
              child: Text(st('হ্যাঁ, বাতিল করুন', 'Yes, cancel')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(c, false),
              child: Text(st('না, রাখুন', 'No, keep it')),
            ),
          ],
        ),
      ),
    );
    if (!mounted || yes != true || owner != account || sending) return;
    requestVersion++;
    setState(() {
      sending = true;
      advisory = null;
    });
    try {
      final updated =
          await Scope.of(context).api
                  .request('POST', '/sos/requests/$key/cancel', {})
                  .timeout(limit)
              as Map;
      if (mounted && owner == account) {
        setState(() => accept(Map<String, dynamic>.from(updated)));
      }
    } catch (_) {
      if (mounted && owner == account) {
        setState(
          () => advisory = st(
            'বাতিল হয়েছে কি না নিশ্চিত নয়। সেবাকেন্দ্রে ফোন করুন।',
            'Cancellation is not confirmed. Call the center.',
          ),
        );
      }
    } finally {
      if (mounted && owner == account) setState(() => sending = false);
    }
  }

  Future<void> openPortal() async {
    try {
      await launchUrl(
        Uri.parse('${Api.baseUrl}/sos/portal'),
        mode: LaunchMode.externalApplication,
      );
    } catch (_) {}
  }

  Future<T?> sheet<T>(Widget child) => showModalBottomSheet<T>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    builder: (_) => Theme(data: sosTheme(context), child: child),
  );

  Future<void> choosePickupAddress() async {
    final owner = account;
    final chosen = await sheet<Map<String, dynamic>>(
      SosAddressPicker(
        initial: address,
        api: Scope.of(context).api,
        searchEnabled: addressSearch,
      ),
    );
    if (!mounted || owner != account || chosen == null) return;
    final place = chosen['address'] as String;
    if (chosen['lat'] is num && chosen['lng'] is num) {
      setPin(point(chosen), place: place);
    } else {
      setState(() => address = place);
    }
  }

  Future<void> chooseHospital() async {
    final owner = account;
    final chosen = await sheet<Map<String, dynamic>>(
      SosHospitalPicker(
        api: Scope.of(context).api,
        initial: destination?['name'] as String?,
      ),
    );
    if (!mounted || owner != account || chosen == null) return;
    setState(() => destination = chosen.isEmpty ? null : chosen);
  }

  // ---- Panels -------------------------------------------------------------

  List<Widget> locationStep(BuildContext context) => [
    Text(
      st('আপনার অবস্থান নিশ্চিত করুন', 'Confirm your location'),
      style: Theme.of(context).textTheme.headlineSmall,
    ),
    const SizedBox(height: 6),
    if (gps)
      Row(
        children: [
          const SizedBox.square(
            dimension: 22,
            child: CircularProgressIndicator(strokeWidth: 3),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              st('আপনার অবস্থান খোঁজা হচ্ছে…', 'Finding your location…'),
            ),
          ),
        ],
      )
    else if (pickup == null)
      SosNotice(
        gpsFailed && gpsDenied
            ? st(
                'Med.ai-কে লোকেশন ব্যবহারের অনুমতি দেওয়া হয়নি। অনুমতি দিন, অথবা নিচে ঠিকানা বা চেনা জায়গা লিখে ম্যাপে জায়গা দেখান।',
                'Med.ai is not allowed to use your location. Allow it, or write an address or landmark below and show the place on the map.',
              )
            : gpsFailed
            ? st(
                'অবস্থান পাওয়া যায়নি। ফোনের লোকেশন চালু করে আবার চেষ্টা করুন, অথবা নিচে ঠিকানা খুঁজুন।',
                'Location not found. Turn on location and try again, or search an address below.',
              )
            : st(
                'আপনার অবস্থান জানাতে নিচের বোতাম চাপুন।',
                'Use the button below to set your location.',
              ),
      )
    else
      Text(
        (accuracy ?? 0) > 100
            ? st(
                'অবস্থান পুরো সঠিক নাও হতে পারে। ম্যাপে রোগীর জায়গায় চাপ দিন।',
                'This may not be exact. Tap the patient’s place on the map.',
              )
            : st(
                'ঠিক না হলে ম্যাপে সঠিক জায়গায় চাপ দিন।',
                'If this is wrong, tap the correct place on the map.',
              ),
      ),
    const SizedBox(height: 10),
    SosRow(
      icon: Icons.search,
      title: address.isEmpty
          ? (addressSearch
                ? st('ঠিকানা খুঁজুন বা লিখুন', 'Search or add an address')
                : st(
                    'ঠিকানা বা চেনা জায়গা লিখুন',
                    'Add an address or landmark',
                  ))
          : address,
      onTap: choosePickupAddress,
    ),
  ];

  List<Widget> requestStep(BuildContext context, bool frozen) => [
    Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(
          st('রোগীর তথ্য', 'Patient details'),
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        if (!frozen)
          TextButton.icon(
            onPressed: () => setState(() => confirming = false),
            icon: const Icon(Icons.edit_location_alt_outlined),
            label: Text(st('অবস্থান বদলান', 'Change location')),
          ),
      ],
    ),
    const SizedBox(height: 8),
    TextField(
      controller: phone,
      enabled: !frozen,
      keyboardType: TextInputType.phone,
      style: const TextStyle(
        fontSize: 19,
        fontWeight: FontWeight.w700,
        color: sosInk,
      ),
      onChanged: (_) {
        if (phoneError != null) setState(() => phoneError = null);
      },
      decoration: InputDecoration(
        prefixIcon: const Icon(Icons.phone, color: sosInk),
        labelText: st('আপনার মোবাইল নম্বর', 'Your mobile number'),
        errorText: phoneError,
      ),
    ),
    const SizedBox(height: 16),
    Text(
      st('কী হয়েছে? (না দিলেও চলবে)', 'What happened? (optional)'),
      style: Theme.of(context).textTheme.titleMedium,
    ),
    const SizedBox(height: 8),
    Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final (key, en, bn, icon) in emergencyTypes)
          SosChoice(
            label: st(bn, en),
            icon: icon,
            selected: emergency == key,
            onTap: frozen
                ? null
                : () =>
                      setState(() => emergency = emergency == key ? null : key),
          ),
      ],
    ),
    const SizedBox(height: 10),
    ExpansionTile(
      tilePadding: EdgeInsets.zero,
      childrenPadding: const EdgeInsets.only(bottom: 10),
      expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
      shape: const Border(),
      title: Text(
        st('আরও তথ্য দিন (ঐচ্ছিক)', 'Add more details (optional)'),
        style: Theme.of(context).textTheme.titleMedium,
      ),
      children: [
        SosRow(
          icon: Icons.local_hospital_outlined,
          title:
              destination?['name']?.toString() ??
              st('কোন হাসপাতালে যাবেন?', 'Which hospital?'),
          onTap: frozen ? null : chooseHospital,
        ),
        const SizedBox(height: 14),
        Text(st('অ্যাম্বুলেন্সের ধরন', 'Ambulance type')),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (value, bn, en) in const [
              (null, 'যেকোনো', 'Any'),
              ('basic', 'সাধারণ', 'Basic'),
              ('advanced', 'উন্নত', 'Advanced'),
              ('neonatal', 'নবজাতক', 'Newborn'),
            ])
              SosChoice(
                label: st(bn, en),
                selected: category == value,
                onTap: frozen
                    ? null
                    : () => setState(() {
                        category = value;
                        near = null;
                      }),
              ),
          ],
        ),
        const SizedBox(height: 14),
        Text(st('যা অবশ্যই লাগবে', 'Must have')),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (value, bn, en) in const [
              ('oxygen', 'অক্সিজেন', 'Oxygen'),
              ('stretcher', 'স্ট্রেচার', 'Stretcher'),
              ('monitor', 'মনিটর', 'Monitor'),
              ('ventilator', 'ভেন্টিলেটর', 'Ventilator'),
              ('neonatal', 'নবজাতকের সরঞ্জাম', 'Newborn equipment'),
            ])
              SosChoice(
                label: st(bn, en),
                selected: equipment.contains(value),
                onTap: frozen
                    ? null
                    : () => setState(() {
                        if (!equipment.remove(value)) equipment.add(value);
                        near = null;
                      }),
              ),
          ],
        ),
        const SizedBox(height: 14),
        TextField(
          controller: notes,
          enabled: !frozen,
          maxLength: 280,
          maxLines: 2,
          decoration: InputDecoration(
            labelText: st(
              'চালককে কিছু জানাবেন?',
              'Anything else to tell them?',
            ),
          ),
        ),
        OutlinedButton.icon(
          onPressed: frozen || checkingNear ? null : nearby,
          icon: const Icon(Icons.home_work_outlined),
          label: Text(st('কাছের সেবাকেন্দ্র দেখুন', 'See nearby centers')),
        ),
        if (near != null && near!.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              st(
                'এখন কাছে কোনো সেবাকেন্দ্র অনলাইনে নেই।',
                'No center is online nearby right now.',
              ),
            ),
          ),
        for (final org in near ?? const <Map<String, dynamic>>[])
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.home_work, color: sosGreen),
            title: Text(org['name'].toString()),
            subtitle: Text(
              st(
                'সোজা দূরত্ব ${sn(org['distance_km'])} কিমি · উপযুক্ত অ্যাম্বুলেন্স ${sn(org['reported_available'])}টি',
                '${org['distance_km']} km in a straight line · ${org['reported_available']} suitable ambulance(s)',
              ),
            ),
          ),
      ],
    ),
    Text(
      st(
        'অনুরোধ করলে আপনার অবস্থান, নম্বর ও এই তথ্য অ্যাম্বুলেন্স সেবাকেন্দ্রকে জানানো হবে। একটি কেন্দ্র না পারলে আরেকটিকে জানানো হবে।',
        'Requesting shares your location, number and these details with an ambulance center, and with another if the first cannot help.',
      ),
      style: Theme.of(context).textTheme.bodySmall,
    ),
  ];

  Widget call999() => FilledButton.icon(
    style: FilledButton.styleFrom(backgroundColor: sosRed),
    onPressed: () => dial('999'),
    icon: const Icon(Icons.call, size: 26),
    label: Text(st('৯৯৯-এ কল করুন', 'Call 999')),
  );

  /// Scrolling content, and the actions that always stay visible under it.
  (List<Widget>, List<Widget>) panel(BuildContext context, bool authed) {
    final state = request?['status'] as String?;
    final text = Theme.of(context).textTheme;
    if (request != null && isActive(state)) {
      final driver = (request!['assignment'] as Map?)?['driver'] as Map?;
      final driverPhone = driver?['phone']?.toString() ?? '';
      return (
        [
          SosTripView(
            request: request!,
            road: road,
            roadFresh:
                roadAt != null &&
                DateTime.now().difference(roadAt!) <
                    const Duration(seconds: 60),
            live: vehicleLive,
            gpsAge: lastVehicleAt == null
                ? null
                : (serverNow - lastVehicleAt!).clamp(0, 86400),
            onCall: dial,
          ),
          if (state != 'cancel_requested')
            TextButton(
              onPressed: sending || !authed ? null : cancel,
              child: Text(st('অনুরোধ বাতিল করুন', 'Cancel request')),
            ),
          if (!authed)
            OutlinedButton(
              onPressed: () => go(context, 'login'),
              child: Text(
                st('নতুন খবর পেতে লগইন করুন', 'Sign in for live updates'),
              ),
            ),
        ],
        [
          if (state != 'awaiting_driver' && driverPhone.isNotEmpty)
            FilledButton.icon(
              onPressed: () => dial(driverPhone),
              style: FilledButton.styleFrom(backgroundColor: sosGreen),
              icon: const Icon(Icons.call),
              label: Text(st('চালককে কল করুন', 'Call driver')),
            ),
        ],
      );
    }
    if (request != null && resultId == request!['id'] && draft == null) {
      final failed = state == 'no_coverage';
      return (
        [SosResultView(request: request!, sandbox: sandbox)],
        [
          if (failed) call999(),
          OutlinedButton(
            onPressed: () => setState(() {
              resultId = null;
              confirming = pickup != null && failed;
            }),
            child: Text(
              failed
                  ? st('আবার চেষ্টা করুন', 'Try again')
                  : st('নতুন অনুরোধ', 'New request'),
            ),
          ),
        ],
      );
    }
    if (!configResolved) {
      return refreshFailed
          ? (
              [
                Text(
                  st('সংযোগ পাওয়া যাচ্ছে না', 'No connection'),
                  style: text.headlineSmall,
                ),
                const SizedBox(height: 6),
                Text(
                  st(
                    'ইন্টারনেট দেখে আবার চেষ্টা করুন। জরুরি হলে এখনই ৯৯৯-এ কল করুন।',
                    'Check your internet and try again. In an emergency, call 999 now.',
                  ),
                ),
              ],
              [
                call999(),
                OutlinedButton(
                  onPressed: refreshing ? null : refresh,
                  child: Text(st('আবার চেষ্টা করুন', 'Try again')),
                ),
              ],
            )
          : (
              [
                Text(st('একটু অপেক্ষা করুন…', 'One moment…')),
                const SizedBox(height: 12),
                const LinearProgressIndicator(),
              ],
              const [],
            );
    }
    if (!authed) {
      return (
        [
          Text(
            st('অ্যাম্বুলেন্স ডাকতে লগইন করুন', 'Sign in to request'),
            style: text.headlineSmall,
          ),
          const SizedBox(height: 6),
          Text(
            st(
              'জরুরি হলে লগইন ছাড়াই ৯৯৯-এ কল করতে পারেন।',
              'In an emergency you can call 999 without signing in.',
            ),
          ),
        ],
        [
          call999(),
          OutlinedButton(
            onPressed: () => go(context, 'login'),
            child: Text(st('লগইন করুন', 'Sign in')),
          ),
        ],
      );
    }
    if (!enabled) {
      return (
        [
          Text(
            st('এই সেবা এখন চালু নেই', 'This service is not available now'),
            style: text.headlineSmall,
          ),
          const SizedBox(height: 6),
          Text(
            st(
              'Med.ai থেকে এখন অ্যাম্বুলেন্স ডাকা যাচ্ছে না। জরুরি হলে ৯৯৯-এ কল করুন।',
              'Ambulances cannot be requested through Med.ai right now. In an emergency, call 999.',
            ),
          ),
        ],
        [call999()],
      );
    }
    if (!confirming && draft == null) {
      return (
        locationStep(context),
        [
          FilledButton(
            onPressed: gps
                ? null
                : pickup == null
                ? (gpsSettings == null ? locate : openGpsSettings)
                : () => setState(() => confirming = true),
            child: Text(
              pickup == null
                  ? (gpsSettings == null
                        ? st('আমার অবস্থান খুঁজুন', 'Find my location')
                        : gpsDenied
                        ? st('লোকেশনের অনুমতি দিন', 'Allow location')
                        : st('লোকেশন চালু করুন', 'Turn on location'))
                  : st('এই জায়গা ঠিক আছে', 'This location is correct'),
            ),
          ),
        ],
      );
    }
    return (
      requestStep(context, sending || draft != null),
      [
        FilledButton.icon(
          style: FilledButton.styleFrom(backgroundColor: sosRed),
          onPressed: sending ? null : send,
          icon: const Icon(Icons.emergency, size: 26),
          label: Text(
            sending
                ? st('পাঠানো হচ্ছে…', 'Sending…')
                : draft != null
                ? st('আবার পাঠান', 'Send again')
                : st('অ্যাম্বুলেন্স ডাকুন', 'Request ambulance'),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
    valueListenable: SosLanguage.bangla,
    builder: (context, _, _) => Theme(
      data: sosTheme(context),
      child: Builder(builder: screen),
    ),
  );

  Widget screen(BuildContext context) {
    final s = Scope.of(context);
    final authed = s.signedIn && !s.needsSignIn;
    final state = request?['status'] as String?;
    final ongoing = isActive(state);
    final trip = request?['assignment'] as Map?;
    final live = ongoing && vehicleLive;
    final at = ongoing ? request!['pickup'] as Map? : null;
    final spot = ongoing ? (at == null ? null : point(at)) : pickup;
    final hospital = (ongoing ? request!['destination'] : destination) as Map?;
    final hospitalPin = hospital?['pin'] as Map?;
    final org = ongoing ? request!['org'] as Map? : null;
    final movable =
        authed && enabled && !ongoing && !confirming && draft == null;
    final typing = MediaQuery.viewInsetsOf(context).bottom > 0;
    final (content, actions) = panel(context, authed);
    final age = lastRefreshed == null
        ? null
        : agoText(DateTime.now().difference(lastRefreshed!).inSeconds);
    return Scaffold(
      backgroundColor: Colors.white,
      bottomNavigationBar: typing || !authed
          ? null
          : const SafeArea(top: false, child: BottomBar(tab: 0)),
      body: SafeArea(
        bottom: !authed || typing,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 620),
            child: LayoutBuilder(
              builder: (context, box) => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  topBar(context),
                  if (sandbox)
                    Container(
                      color: const Color(0xffffe08a),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 5,
                      ),
                      child: Text(
                        st(
                          'পরীক্ষামূলক: আসল অ্যাম্বুলেন্স আসবে না',
                          'TEST MODE: no real ambulance will come',
                        ),
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: sosInk,
                        ),
                      ),
                    ),
                  if (!typing)
                    Expanded(
                      child: MedAiTrackingMap(
                        pickup: spot,
                        destination: hospitalPin == null
                            ? null
                            : point(hospitalPin),
                        center: org?['lat'] is num ? point(org!) : null,
                        vehicle: ongoing && trip != null ? lastVehicle : null,
                        vehicleFresh: live,
                        headingTo:
                            state == 'onboard' || state == 'cancel_requested'
                            ? (hospitalPin == null ? null : point(hospitalPin))
                            : spot,
                        route: live ? road.points : const [],
                        accuracy: ongoing
                            ? (at?['accuracy'] as num?)?.toDouble()
                            : accuracy,
                        tiles: mapTiles,
                        credit: mapCredit,
                        onLocate: movable ? locate : null,
                        locating: gps,
                        // Without streets a tap would be a guess.
                        onPickupChanged: movable && mapTiles != null
                            ? (pin) => setPin(pin)
                            : null,
                      ),
                    ),
                  // While typing the map is hidden and this panel fills the rest.
                  Flexible(
                    flex: typing ? 1 : 0,
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        maxHeight: typing
                            ? box.maxHeight
                            : box.maxHeight * (ongoing ? .56 : .66),
                      ),
                      child: Material(
                        color: Colors.white,
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(18, 0, 18, 10),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Flexible(
                                child: SingleChildScrollView(
                                  controller: scroll,
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      if (refreshFailed && configResolved)
                                        SosNotice(
                                          age == null
                                              ? st(
                                                  'সংযোগ নেই। এই তথ্য পুরোনো হতে পারে।',
                                                  'No connection. This may be out of date.',
                                                )
                                              : st(
                                                  'সংযোগ নেই। শেষ খবর $age।',
                                                  'No connection. Last update $age.',
                                                ),
                                        ),
                                      if (advisory != null)
                                        SosNotice(advisory!),
                                      ...content,
                                    ],
                                  ),
                                ),
                              ),
                              for (final action in actions) ...[
                                const SizedBox(height: 8),
                                action,
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  // Large text is capped here only, so 999 always fits at full size.
  Widget topBar(BuildContext context) => MediaQuery.withClampedTextScaling(
    maxScaleFactor: 1.15,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(4, 5, 10, 5),
      child: Row(
        children: [
          IconButton(
            tooltip: st('ফিরে যান', 'Back'),
            onPressed: () => Navigator.canPop(context)
                ? Navigator.pop(context)
                : home(context),
            icon: const Icon(Icons.arrow_back, color: sosInk, size: 28),
          ),
          TextButton(
            onPressed: SosLanguage.toggle,
            child: Text(SosLanguage.bangla.value ? 'English' : 'বাংলা'),
          ),
          PopupMenuButton<String>(
            tooltip: st('আরও', 'More'),
            iconColor: sosInk,
            onSelected: (_) => openPortal(),
            itemBuilder: (_) => [
              PopupMenuItem(
                value: 'portal',
                child: Text(
                  st('অ্যাম্বুলেন্স কর্মীদের পাতা', 'Ambulance staff page'),
                ),
              ),
            ],
          ),
          const Spacer(),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: sosRed,
              minimumSize: const Size(104, 50),
              padding: const EdgeInsets.symmetric(horizontal: 16),
            ),
            onPressed: () => dial('999'),
            icon: const Icon(Icons.call, size: 24),
            label: Text(
              st('৯৯৯', '999'),
              semanticsLabel: st('৯৯৯-এ কল করুন', 'Call 999'),
            ),
          ),
        ],
      ),
    ),
  );
}
