import '../localization.dart';

import 'dart:async';
import 'dart:ui' as ambulance_ui show Path;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'medai_tracking_map.dart';

import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../design.dart';
import '../models.dart';
import '../services/api.dart';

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
    padding: const EdgeInsets.only(top: 16, bottom: 8),
    child: Material(
      color: const Color(0xff154bb0),
      borderRadius: BorderRadius.circular(24),
      clipBehavior: Clip.antiAlias,
      child: Ink(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.centerLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xff122c70), Color(0xff1458c9), Color(0xff1f74bb)],
          ),
        ),
        child: InkWell(
          onTap: () => go(context, 'ambulance-sos'),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 17, 13, 17),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.emergency_outlined,
                            size: 15,
                            color: Color(0xffbce8ff),
                          ),
                          SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              tr('AMBULANCE SERVICE'),
                              style: TextStyle(
                                color: Color(0xffd1ebff),
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 1.1,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 7),
                      Text(
                        tr('Emergency Ambulance'),
                        style: TextStyle(
                          fontSize: 19,
                          height: 1.12,
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        tr('Request or track an ambulance'),
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: .92),
                          fontSize: 12,
                          height: 1.2,
                        ),
                      ),
                    ],
                  ),
                ),
                if (MediaQuery.sizeOf(context).width >= 345) ...[
                  const SizedBox(width: 6),
                  const ExcludeSemantics(
                    child: SizedBox(
                      width: 95,
                      height: 65,
                      child: CustomPaint(painter: _AmbulanceArtwork()),
                    ),
                  ),
                ],
                const Icon(
                  Icons.chevron_right_rounded,
                  color: Colors.white,
                  size: 21,
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class _AmbulanceArtwork extends CustomPainter {
  const _AmbulanceArtwork();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 110, size.height / 76);
    void box(
      double x,
      double y,
      double w,
      double h,
      double radius,
      Color color,
    ) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x, y, w, h),
          Radius.circular(radius),
        ),
        Paint()..color = color,
      );
    }

    void disk(double x, double y, double r, Color color) =>
        canvas.drawCircle(Offset(x, y), r, Paint()..color = color);
    const light = Color(0xffd9f3ff),
        dark = Color(0xff163471),
        sky = Color(0xff5cbbf0);
    disk(58, 37, 37, const Color(0xff3279d2));
    for (final y in [35.0, 44.0, 53.0]) {
      box(0, y, y == 44 ? 16 : 12, 2, 1, const Color(0xff8cd2f6));
    }
    box(15, 61, 90, 5, 2.5, const Color(0xff286abf));
    final body = ambulance_ui.Path()
      ..moveTo(20, 24)
      ..quadraticBezierTo(20, 20, 24, 20)
      ..lineTo(71, 20)
      ..quadraticBezierTo(75, 20, 75, 25)
      ..lineTo(88, 25)
      ..quadraticBezierTo(92, 25, 94, 30)
      ..lineTo(102, 43)
      ..lineTo(104, 45)
      ..lineTo(104, 58)
      ..quadraticBezierTo(104, 61, 101, 61)
      ..lineTo(24, 61)
      ..quadraticBezierTo(20, 61, 20, 57)
      ..close();
    canvas.drawPath(body, Paint()..color = light);
    box(20, 49, 84, 5, 1, sky);
    box(47, 14, 17, 6, 3, sky);
    box(52, 13, 7, 3, 1.5, light);
    final window = ambulance_ui.Path()
      ..moveTo(78, 30)
      ..lineTo(88, 30)
      ..lineTo(97, 43)
      ..lineTo(78, 43)
      ..close();
    canvas.drawPath(window, Paint()..color = const Color(0xff2265b1));
    box(39, 30, 6, 17, 2, const Color(0xff2671cb));
    box(33.5, 35.5, 17, 6, 2, const Color(0xff2671cb));
    for (final x in [35.0, 87.0]) {
      disk(x, 60, 8.5, dark);
      disk(x, 60, 3.6, light);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _AmbulanceArtwork oldDelegate) => false;
}

class EmergencySosLive extends StatefulWidget {
  const EmergencySosLive({super.key});
  @override
  State<EmergencySosLive> createState() => _EmergencySosLiveState();
}

class _EmergencySosLiveState extends State<EmergencySosLive>
    with WidgetsBindingObserver {
  static const _voice = MethodChannel('medai/voice');
  final phone = TextEditingController(),
      address = TextEditingController(),
      notes = TextEditingController(),
      lat = TextEditingController(),
      lng = TextEditingController();
  final equipment = <String>{};
  bool enabled = false,
      loaded = false,
      gps = false,
      sending = false,
      refreshing = false,
      voice = false,
      consent = false,
      editing = false;
  double? accuracy;
  String? advisory, account, category;
  Map<String, dynamic>? draft, request;
  Map<String, dynamic>? destination;
  List<Map<String, dynamic>> near = [];
  List<LatLng> road = [];
  Timer? timer;
  bool choosingVehicle = false, pinningHospital = false, roadEnabled = false;
  bool loadingRoad = false, addressSearch = false;
  int serverOffset = 0;
  DateTime? lastRouteAttempt;
  String? routeRequestId;
  int availabilityVersion = 0;
  int requestVersion = 0;
  String? mapTiles, mapCredit;
  static const limit = Duration(seconds: 7);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(refresh());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final s = Scope.of(context);
    if (!loaded || account != s.userId) {
      account = s.userId;
      loaded = true;
      enabled = false;
      lastRefreshed = null;
      refreshFailed = false;
      sandbox = configResolved = false;
      mapTiles = mapCredit = null;
      request = draft = null;
      destination = null;
      choosingVehicle = pinningHospital = roadEnabled = false;
      road = [];
      routeRequestId = null;
      lastRouteAttempt = null;
      near = [];
      phone.text = s.phone;
      address.clear();
      notes.clear();
      lat.clear();
      lng.clear();
      equipment.clear();
      category = null;
      consent = false;
      accuracy = null;
      sending = false;
      gps = false;
      advisory = null;
      timer ??= Timer.periodic(const Duration(seconds: 5), (_) {
        if (mounted) refresh();
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) refresh();
      });
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    timer?.cancel();
    for (final field in [phone, address, notes, lat, lng]) {
      field.dispose();
    }
    super.dispose();
  }

  bool sandbox = false;
  bool configResolved = false;

  bool active(String? state) => [
    'queued',
    'awaiting_driver',
    'dispatched',
    'en_route',
    'arrived',
    'onboard',
    'cancel_requested',
  ].contains(state);

  DateTime? lastRefreshed;
  bool refreshFailed = false;

  Future<void> refresh({bool manual = false}) async {
    if (!mounted || refreshing || sending) return;
    setState(() => refreshing = true);
    final s = Scope.of(context), owner = account, version = requestVersion;
    try {
      final config =
          await s.api.request('GET', '/sos/config').timeout(limit) as Map;
      if (!mounted || owner != account) return;
      setState(() {
        if (!configResolved && config['mode'] == 'sandbox')
          phone.text = '01700000000';
        sandbox = config['mode'] == 'sandbox';
        configResolved = true;
        enabled = config['enabled'] == true;
        roadEnabled = config['road_routing'] == true;
        addressSearch = config['address_search'] == true;
        final clock = config['server_time'];
        if (clock is int) {
          serverOffset = clock - DateTime.now().millisecondsSinceEpoch ~/ 1000;
        }
        final configMap = config['map'];
        mapTiles = configMap is Map ? configMap['tiles'] as String? : null;
        mapCredit = configMap is Map
            ? configMap['attribution'] as String?
            : null;
      });
      final rows = !s.signedIn
          ? const []
          : await s.api.request('GET', '/sos/requests').timeout(limit) as List;
      if (!mounted || owner != account || sending || version != requestVersion)
        return;
      setState(() {
        request = rows.isEmpty
            ? null
            : Map<String, dynamic>.from(rows.first as Map);
        lastRefreshed = DateTime.now();
        refreshFailed = false;
        if (active(request?['status'] as String?)) {
          draft = null;
          choosingVehicle = false;
        }
        if (draft == null) advisory = null;
      });
      unawaited(refreshRoad(s.api));
      if (manual &&
          enabled &&
          point != null &&
          !active(request?['status'] as String?)) {
        await nearby();
      }
      if (manual && mounted && owner == account) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              tr(
                enabled
                    ? 'Status updated from the server.'
                    : 'Status checked: live dispatch is disabled on this server. Refresh does not enable it.',
              ),
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted && owner == account && version == requestVersion) {
        setState(() {
          refreshFailed = true;
          advisory = e is ApiError && e.status == 401
              ? 'Sign in again to refresh your ambulance requests.'
              : e is ApiError && e.status == 403
              ? 'The server refused dispatch access. Ask the server owner to check the HTTPS proxy configuration.'
              : !configResolved && Api.baseUrl == 'http://127.0.0.1:18000'
              ? 'USB backend could not be reached. Keep the PC backend running, check USB debugging and retry.'
              : !configResolved
              ? 'Med.ai dispatch server could not be reached. Check your connection and retry.'
              : 'Could not update this request. Retry when connected. The last status may be stale.';
        });
      }
    } finally {
      if (mounted) setState(() => refreshing = false);
    }
  }

  Future<void> refreshRoad(Api api) async {
    final id = request?['id'] as String?;
    final status = request?['status'];
    final assignment = request?['assignment'] as Map?;
    if (id != routeRequestId) {
      routeRequestId = id;
      lastRouteAttempt = null;
      if (road.isNotEmpty) setState(() => road = []);
    }
    if (!roadEnabled ||
        id == null ||
        (status != 'dispatched' && status != 'en_route') ||
        assignment?['location'] == null) {
      if (road.isNotEmpty) setState(() => road = []);
      lastRouteAttempt = null;
      return;
    }
    final clock = DateTime.now();
    final previous = lastRouteAttempt;
    if (loadingRoad ||
        (previous != null &&
            clock.difference(previous) < const Duration(seconds: 15))) {
      return;
    }
    lastRouteAttempt = clock;
    loadingRoad = true;
    final owner = account;
    List<LatLng> points = [];
    try {
      final data =
          await api.request('GET', '/sos/requests/$id/route').timeout(limit)
              as Map;
      points = (data['points'] as List).cast<Map>().map(modelPoint).toList();
    } catch (_) {
      // A routing outage must not interrupt GPS tracking or dispatch.
    } finally {
      loadingRoad = false;
    }
    if (!mounted ||
        owner != account ||
        request?['id'] != id ||
        lastRouteAttempt != clock ||
        !['dispatched', 'en_route'].contains(request?['status']) ||
        (request?['assignment'] as Map?)?['location'] == null)
      return;
    setState(() => road = points);
  }

  Future<void> dial(String number) async {
    final safe = number.replaceAll(RegExp(r'[^+0-9]'), '');
    try {
      if (safe.isNotEmpty && await launchUrl(Uri(scheme: 'tel', path: safe)))
        return;
    } catch (_) {}
    if (mounted)
      message(context, tr('Use your phone dialer'), tr('Dial ' + number + '.'));
  }

  Map<String, dynamic>? get point {
    final a = double.tryParse(lat.text), b = double.tryParse(lng.text);
    if (a == null ||
        b == null ||
        !a.isFinite ||
        !b.isFinite ||
        a.abs() > 90 ||
        b.abs() > 180)
      return null;
    return {'lat': a, 'lng': b, if (accuracy != null) 'accuracy': accuracy};
  }

  void setPin(LatLng pin, [double? precision]) {
    if (!mounted) return;
    setState(() {
      lat.text = pin.latitude.toStringAsFixed(6);
      lng.text = pin.longitude.toStringAsFixed(6);
      accuracy = precision;
      near = [];
    });
  }

  Future<void> locate() async {
    if (gps || draft != null || sending) return;
    final owner = account;
    setState(() {
      gps = true;
      advisory = null;
    });
    try {
      if (!await Geolocator.isLocationServiceEnabled())
        throw StateError('GPS is off.');
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied)
        permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        throw StateError('Location denied.');
      }
      final p = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 10),
        ),
      );
      if (mounted && owner == account) {
        setPin(
          LatLng(p.latitude, p.longitude),
          p.accuracy.clamp(0, 20000).toDouble(),
        );
      }
    } catch (_) {
      if (mounted && owner == account)
        setState(() {
          editing = true;
          advisory =
              'GPS unavailable. Enter coordinates from a known pickup pin or call 999.';
        });
    } finally {
      if (mounted && owner == account) setState(() => gps = false);
    }
  }

  Future<void> nearby() async {
    final p = point;
    if (p == null || !consent) {
      message(
        context,
        tr('Check pickup'),
        tr('Set your pickup coordinates and allow location sharing first.'),
      );
      return;
    }
    final owner = account;
    final filters = ({...p}, equipment.toList()..sort(), category);
    final int version = ++availabilityVersion;
    try {
      final result =
          await Scope.of(context).api
                  .request('POST', '/sos/nearby', {
                    ...p,
                    'equipment': equipment.toList(),
                    'category': category,
                  })
                  .timeout(limit)
              as List;
      if (!mounted ||
          owner != account ||
          !consent ||
          version != availabilityVersion ||
          point.toString() != filters.$1.toString() ||
          (equipment.toList()..sort()).join(',') != filters.$2.join(',') ||
          category != filters.$3)
        return;
      setState(
        () => near = result
            .map((r) => Map<String, dynamic>.from(r as Map))
            .toList(),
      );
      if (near.isEmpty)
        message(
          context,
          tr('No verified partner online nearby'),
          tr('No ambulance is confirmed.'),
        );
    } catch (_) {
      if (mounted && owner == account)
        message(
          context,
          tr('Availability not confirmed'),
          tr('Call 999 if you need urgent help.'),
        );
    }
  }

  Future<void> speak() async {
    if (voice || sending) return;
    setState(() => voice = true);
    try {
      final language = await showModalBottomSheet<String>(
        context: context,
        builder: (c) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                title: Text(tr('Speak an ambulance request')),
                subtitle: Text(
                  tr(
                    'Your Android speech provider may process audio online. This shortcut only listens when opened.',
                  ),
                ),
              ),
              ListTile(
                title: Text(tr('বাংলা')),
                onTap: () => Navigator.pop(c, 'bn-BD'),
              ),
              ListTile(
                title: Text(tr('English')),
                onTap: () => Navigator.pop(c, 'en-US'),
              ),
            ],
          ),
        ),
      );
      if (!mounted || language == null) return;
      final command =
          (await _voice.invokeMethod<String>(
            'dictate',
            language,
          ))?.toLowerCase() ??
          '';
      if (!mounted) return;
      if (!RegExp(
            r'\bambulance\b|অ্যাম্বুলেন্স|এম্বুলেন্স',
          ).hasMatch(command) ||
          RegExp(r'\b(cancel|not|don.t)\b|বাতিল|না\b').hasMatch(command)) {
        message(
          context,
          tr('No request sent'),
          tr('Say you need an ambulance, or use the request button.'),
        );
        return;
      }
      if (point == null) await locate();
      if (mounted) await confirmRequest(voiceLocale: language);
    } catch (_) {
      if (mounted)
        message(
          context,
          tr('Voice unavailable'),
          tr('Use the manual request button or call 999.'),
        );
    } finally {
      if (mounted) setState(() => voice = false);
    }
  }

  Future<void> confirmRequest({String? voiceLocale}) async {
    if (gps || sending) return;
    if (draft != null) {
      await submit();
      return;
    }
    if (!enabled || !Scope.of(context).signedIn) return;
    if (point == null) await locate();
    if (!mounted) return;
    final p = point, number = phone.text.replaceAll(RegExp(r'\s+'), '');
    if (p == null ||
        !consent ||
        !RegExp(r'^(?:\+?88)?01[3-9][0-9]{8}$').hasMatch(number)) {
      message(
        context,
        tr('Check pickup details'),
        tr(
          'Add a pickup location, valid Bangladesh mobile number, and sharing consent.',
        ),
      );
      return;
    }
    final owner = account;
    final hospital = destination;
    final yes = voiceLocale == null
        ? true
        : await showDialog<bool>(
            context: context,
            builder: (c) => AlertDialog(
              title: Text(tr('Confirm ambulance request')),
              content: Text(
                tr(
                  'Share your pickup location, phone and optional details with the selected partner. A request does not confirm dispatch.',
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(c, false),
                  child: Text(tr('Cancel')),
                ),
                TextButton(
                  onPressed: () async {
                    try {
                      final answer = (await _voice.invokeMethod<String>(
                        'dictate',
                        voiceLocale,
                      ))?.toLowerCase().trim();
                      if (!c.mounted) return;
                      final ok =
                          answer == 'confirm ambulance' ||
                          answer == 'অ্যাম্বুলেন্স নিশ্চিত করুন';
                      if (ok) {
                        Navigator.pop(c, true);
                      } else {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              tr(
                                'Not confirmed. Say “confirm ambulance” or tap Send request.',
                              ),
                            ),
                          ),
                        );
                      }
                    } catch (_) {
                      if (c.mounted)
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              tr(
                                'Voice confirmation unavailable. Use Send request.',
                              ),
                            ),
                          ),
                        );
                    }
                  },
                  child: Text(tr('Confirm by voice')),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(c, true),
                  child: Text(tr('Send request')),
                ),
              ],
            ),
          );
    if (!mounted ||
        owner != account ||
        yes != true ||
        sending ||
        !Scope.of(context).signedIn)
      return;
    draft = {
      ...p,
      'phone': number,
      'address': address.text.trim(),
      'note': notes.text.trim(),
      'equipment': equipment.toList(),
      'category': category,
      'consent': true,
      'allow_reroute': true,
      if (hospital != null) 'destination': hospital,
      'request_key': identifier(),
    };
    await submit();
  }

  Future<void> submit() async {
    final body = draft;
    if (body == null || sending) return;
    final owner = account;
    requestVersion++;
    setState(() {
      sending = true;
      advisory = null;
    });
    try {
      final response =
          await Scope.of(
                context,
              ).api.request('POST', '/sos/requests', body).timeout(limit)
              as Map;

      if (mounted && owner == account) {
        setState(() {
          request = Map<String, dynamic>.from(response);
          draft = null;
          choosingVehicle = false;
        });
        if (response['status'] == 'no_coverage') {
          message(
            context,
            tr('No ambulance confirmed'),
            tr(coverageMessage(response['reason'] as String?)),
          );
        }
      }
    } catch (e) {
      if (mounted && owner == account)
        setState(() {
          if (e is ApiError && e.status >= 400 && e.status < 500) draft = null;
          advisory = draft == null
              ? '$e'
              : 'Receipt unconfirmed. Retry the same request or refresh status. For urgent help, call 999.';
        });
    } finally {
      if (mounted && owner == account) setState(() => sending = false);
    }
  }

  Future<void> cancel() async {
    final key = request?['id'], owner = account;
    if (key == null || sending) return;
    final yes = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(tr('Cancel the request?')),
        content: Text(
          tr('An accepted assignment requires confirmation from the partner.'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: Text(tr('Keep request')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: Text(tr('Request cancellation')),
          ),
        ],
      ),
    );
    if (!mounted || yes != true || owner != account || sending) return;
    requestVersion++;
    setState(() => sending = true);
    try {
      final updated =
          await Scope.of(context).api
                  .request('POST', '/sos/requests/$key/cancel', {})
                  .timeout(limit)
              as Map;
      if (mounted && owner == account)
        setState(() => request = Map<String, dynamic>.from(updated));
    } catch (_) {
      if (mounted && owner == account)
        setState(
          () => advisory =
              'Cancellation unconfirmed. Contact the center directly.',
        );
    } finally {
      if (mounted && owner == account) setState(() => sending = false);
    }
  }

  String coverageMessage(String? reason) => switch (reason) {
    'equipment_or_category_unavailable' =>
      'No nearby vehicle meets the requested category and equipment. Review the selected category, and keep any equipment you need.',
    'matching_vehicles_busy' =>
      'The matching vehicles are busy, offline, or already needed for another request.',
    'no_staffed_partner' =>
      sandbox
          ? 'No test operator is online within range. Open the operator dashboard and check the pickup location.'
          : 'No staffed partner was reachable within the pickup area.',
    'partners_exhausted' =>
      'No matching partner was able to confirm this request.',
    _ =>
      'The request ended without an accepted assignment. Check nearby partners before trying a new request.',
  };

  String describe(String? state) =>
      const {
        'queued': 'Request received · waiting for an operator',
        'awaiting_driver': 'Vehicle reserved · waiting for driver acceptance',
        'dispatched': 'Driver accepted · dispatch confirmed',
        'en_route': 'On the way',
        'arrived': 'At pickup location',
        'onboard': 'Patient on board',
        'no_coverage': 'No ambulance confirmed',
        'cancel_requested': 'Partner confirmation of cancellation pending',
        'cancelled': 'Cancelled',
        'completed': 'Trip completed',
      }[state] ??
      'Status not confirmed';

  String gpsAge(Object? value) {
    if (value is! int) return 'time unavailable';
    final age = ((DateTime.now().millisecondsSinceEpoch ~/ 1000) - value).clamp(
      0,
      86400,
    );
    return '${age}s ago';
  }

  LatLng modelPoint(Map p) =>
      LatLng((p['lat'] as num).toDouble(), (p['lng'] as num).toDouble());

  Future<void> openPortal() async {
    try {
      if (await launchUrl(
        Uri.parse('${Api.baseUrl}/sos/portal'),
        mode: LaunchMode.externalApplication,
      ))
        return;
    } catch (_) {}
    if (mounted)
      message(
        context,
        tr('Partner Operations'),
        tr('Could not open Partner Operations. Check your connection.'),
      );
  }

  Future<void> choosePickupAddress() async {
    final owner = account;
    final selected = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (_) => _PickupAddressPicker(
        initial: address.text,
        api: Scope.of(context).api,
        searchEnabled: addressSearch,
      ),
    );
    if (!mounted || owner != account || selected == null) return;
    if (selected['lat'] is num && selected['lng'] is num)
      setPin(modelPoint(selected));
    setState(() => address.text = selected['address'] as String);
  }

  Future<void> chooseHospital() async {
    final owner = account;
    final choice = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _HospitalPicker(
        api: Scope.of(context).api,
        channel: _voice,
        initial: destination,
      ),
    );
    if (!mounted || owner != account || choice == null) return;
    setState(() {
      destination = choice.isEmpty ? null : choice;
      pinningHospital = false;
    });
  }

  Widget tripStatus(String? state, Map? trip, Map? vehicle) {
    final org = request?['org'] as Map?, driver = trip?['driver'] as Map?;
    final hospital = request?['destination'] as Map?;
    final deadline = request?['deadline'] as num?;
    final left = deadline == null
        ? null
        : (deadline -
                  (DateTime.now().millisecondsSinceEpoch ~/ 1000 +
                      serverOffset))
              .clamp(0, 600);
    return Tile(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            tr(describe(state)),
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: navy,
            ),
          ),
          if (state == 'queued' && left != null)
            small(tr('Partner response window: ${left}s')),
          if (state == 'queued' && request?['rerouted'] == true)
            small(tr('Another matching partner is reviewing your request.')),
          if (state == 'no_coverage')
            Text(tr(coverageMessage(request?['reason'] as String?))),
          if (state == 'no_coverage' && !sandbox)
            small(tr('For urgent help, call 999.')),
          if (org != null) Text(org['name'].toString()),
          if (hospital != null)
            Text('${tr('Destination hospital')}: ${hospital['name']}'),
          if (trip != null && state != 'awaiting_driver') ...[
            Text('${tr('Ambulance')}: ${trip['ambulance_id']}'),
            small(
              tr(
                vehicle != null
                    ? 'Ambulance GPS · ${gpsAge(trip['location_recorded'])}'
                    : trip['location_recorded'] != null
                    ? 'GPS update expired. Waiting for a fresh position.'
                    : 'Waiting for the driver to share GPS.',
              ),
            ),
            if (vehicle != null &&
                ['dispatched', 'en_route'].contains(state) &&
                road.isEmpty &&
                !loadingRoad)
              small(
                tr('Road route unavailable. Showing the latest GPS position.'),
              ),
          ],
          if (refreshFailed)
            small(
              tr('Connection interrupted. Trip status may be out of date.'),
            ),
          Wrap(
            children: [
              if (driver != null && !sandbox)
                TextButton(
                  onPressed: () => dial(driver['phone'].toString()),
                  child: Text(tr('Call driver')),
                ),
              if (org != null && !sandbox)
                TextButton(
                  onPressed: () => dial(org['phone'].toString()),
                  child: Text(tr('Call center')),
                ),
              if (active(state) && state != 'cancel_requested')
                TextButton(
                  onPressed: sending ? null : cancel,
                  child: Text(tr('Cancel request')),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget pickupFields(Map<String, dynamic>? point, bool frozen) {
    final pin = point == null ? null : modelPoint(point);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.trip_origin, color: blue),
          title: Text(tr('Pickup')),
          subtitle: Text(
            address.text.trim().isNotEmpty
                ? address.text.trim()
                : pin == null
                ? tr('Search an address or drop a pin')
                : '${pin.latitude.toStringAsFixed(5)}, ${pin.longitude.toStringAsFixed(5)}',
          ),
          trailing: const Icon(Icons.search),
          onTap: frozen ? null : choosePickupAddress,
        ),
        if (accuracy != null && accuracy! > 100)
          small(tr('GPS precision is low. Check the pickup pin.')),
        const Divider(height: 1),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.local_hospital_outlined),
          title: Text(tr('Destination hospital')),
          subtitle: Text(
            destination?['name']?.toString() ??
                tr('Choose a hospital (optional)'),
          ),
          trailing: const Icon(Icons.chevron_right),
          onTap: frozen ? null : chooseHospital,
        ),
        if (destination != null && destination?['pin'] == null)
          TextButton(
            onPressed: frozen
                ? null
                : () => setState(() => pinningHospital = !pinningHospital),
            child: Text(
              tr(
                pinningHospital
                    ? 'Stop placing hospital pin'
                    : 'Pin hospital on map',
              ),
            ),
          ),
        ExpansionTile(
          key: PageStorageKey(('sos-manual-pickup', editing)),
          tilePadding: EdgeInsets.zero,
          title: Text(tr('Enter or correct pickup coordinates')),
          initiallyExpanded: editing,
          onExpansionChanged: (value) => editing = value,
          children: [
            Row(
              children: [
                for (final field in [(lat, 'Latitude'), (lng, 'Longitude')])
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: TextField(
                        controller: field.$1,
                        enabled: !frozen,
                        keyboardType: const TextInputType.numberWithOptions(
                          signed: true,
                          decimal: true,
                        ),
                        onChanged: (_) => setState(() {
                          accuracy = null;
                          near = [];
                        }),
                        decoration: InputDecoration(labelText: tr(field.$2)),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ],
    );
  }

  Widget vehicleFields(bool frozen) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Row(
        children: [
          Expanded(
            child: Text(
              tr('Choose an ambulance'),
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
          ),
          TextButton(
            onPressed: frozen
                ? null
                : () => setState(() => choosingVehicle = false),
            child: Text(tr('Edit trip')),
          ),
        ],
      ),
      if (destination != null)
        small('${tr('Destination hospital')}: ${destination!['name']}'),
      Wrap(
        spacing: 6,
        children: [
          for (final option in [
            (null, 'No preference'),
            ('basic', 'Basic'),
            ('advanced', 'Advanced'),
            ('neonatal', 'Neonatal'),
          ])
            ChoiceChip(
              label: Text(tr(option.$2)),
              selected: category == option.$1,
              onSelected: frozen
                  ? null
                  : (_) => setState(() {
                      category = option.$1;
                      near = [];
                    }),
            ),
        ],
      ),
      const SizedBox(height: 8),
      TextField(
        controller: phone,
        enabled: !frozen,
        maxLength: 20,
        keyboardType: TextInputType.phone,
        decoration: InputDecoration(labelText: tr('Pickup contact number')),
      ),
      ExpansionTile(
        key: const PageStorageKey('sos-equipment'),
        tilePadding: EdgeInsets.zero,
        title: Text(tr('Equipment and pickup details')),
        children: [
          Wrap(
            spacing: 6,
            children: [
              for (final item in [
                'oxygen',
                'stretcher',
                'monitor',
                'ventilator',
                'neonatal',
              ])
                FilterChip(
                  label: Text(tr(item)),
                  selected: equipment.contains(item),
                  onSelected: frozen
                      ? null
                      : (selected) => setState(() {
                          if (selected) {
                            equipment.add(item);
                          } else {
                            equipment.remove(item);
                          }
                          near = [];
                        }),
                ),
            ],
          ),
          TextField(
            controller: address,
            enabled: !frozen,
            maxLength: 220,
            decoration: InputDecoration(
              labelText: tr('Address or landmark (optional)'),
            ),
          ),
          TextField(
            controller: notes,
            enabled: !frozen,
            maxLength: 350,
            maxLines: 2,
            decoration: InputDecoration(
              labelText: tr('Emergency details (optional)'),
            ),
          ),
        ],
      ),
      CheckboxListTile(
        contentPadding: EdgeInsets.zero,
        value: consent,
        onChanged: frozen
            ? null
            : (value) => setState(() {
                consent = value ?? false;
                if (!consent) near = [];
              }),
        title: Text(tr('Share trip details with matching partners')),
        subtitle: Text(
          tr('One partner at a time, including a fallback if needed.'),
        ),
      ),
      if (consent)
        TextButton(
          onPressed: frozen ? null : nearby,
          child: Text(tr('Check nearby partners')),
        ),
      for (final entry in near)
        ListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          title: Text(entry['name'].toString()),
          subtitle: Text(
            '${entry['distance_km']} km · ${entry['dispatch_slots'] ?? entry['reported_available']} ${tr('matching dispatch slots')}',
          ),
        ),
      TextButton.icon(
        onPressed: frozen || voice ? null : speak,
        icon: const Icon(Icons.mic_none),
        label: Text(tr('Speak an ambulance request')),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final s = Scope.of(context), p = point;
    final state = request?['status'] as String?;
    final ongoing = active(state);
    final frozen = sending || draft != null || ongoing;
    final trip = request?['assignment'] as Map?;
    final recorded = trip?['location_recorded'] as num?;
    final fixIsFresh =
        recorded != null &&
        DateTime.now().millisecondsSinceEpoch ~/ 1000 - recorded <= 35;
    final vehicle = fixIsFresh ? (trip?['location'] as Map?) : null;
    final pickup = ongoing ? (request?['pickup'] as Map?) : p;
    final hospital = ongoing ? (request?['destination'] as Map?) : destination;
    final hospitalPin = hospital?['pin'] as Map?;
    final booking = enabled && s.signedIn && !ongoing;
    return AppFrame(
      back: true,
      scrollBody: false,
      actions: [
        if (!sandbox)
          IconButton(
            tooltip: tr('Call 999'),
            onPressed: () => dial('999'),
            icon: const Icon(Icons.call, color: blue),
          ),
        PopupMenuButton<String>(
          tooltip: tr('Ambulance options'),
          onSelected: (value) {
            if (value == 'portal') {
              openPortal();
            } else if (value == 'voice') {
              setState(() {
                choosingVehicle = true;
                pinningHospital = false;
              });
              speak();
            }
          },
          itemBuilder: (_) => [
            PopupMenuItem(
              value: 'portal',
              child: Text(tr('Partner Operations')),
            ),
            if (booking && !frozen && !voice && !gps)
              PopupMenuItem(
                value: 'voice',
                child: Text(tr('Speak an ambulance request')),
              ),
          ],
        ),
      ],
      footer: booking
          ? Material(
              color: Colors.white,
              elevation: 4,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 7, 16, 7),
                child: ActionButton(
                  tr(
                    sending
                        ? 'Submitting request…'
                        : draft != null
                        ? 'Retry same request'
                        : choosingVehicle
                        ? 'Request ambulance'
                        : 'Choose ambulance',
                  ),
                  icon: choosingVehicle
                      ? Icons.airport_shuttle_outlined
                      : Icons.arrow_forward,
                  onTap: sending || gps || voice || pinningHospital
                      ? null
                      : () {
                          if (choosingVehicle || draft != null) {
                            confirmRequest();
                          } else if (p == null) {
                            message(
                              context,
                              tr('Choose pickup'),
                              tr('Use GPS or tap the map.'),
                            );
                          } else {
                            setState(() {
                              choosingVehicle = true;
                              request = null;
                            });
                          }
                        },
                ),
              ),
            )
          : null,
      child: Stack(
        fit: StackFit.expand,
        children: [
          MedAiTrackingMap(
            pickup: pickup == null ? null : modelPoint(pickup),
            destination: hospitalPin == null ? null : modelPoint(hospitalPin),
            vehicle: vehicle == null ? null : modelPoint(vehicle),
            route: vehicle != null && ['dispatched', 'en_route'].contains(state)
                ? road
                : const [],
            accuracy: (pickup?['accuracy'] as num?)?.toDouble(),
            tiles:
                mapTiles ??
                ((!configResolved && Api.baseUrl == 'http://127.0.0.1:18000')
                    ? 'https://tile.openstreetmap.org/{z}/{x}/{y}.png'
                    : null),
            credit:
                mapCredit ??
                ((!configResolved && Api.baseUrl == 'http://127.0.0.1:18000')
                    ? '? OpenStreetMap contributors'
                    : null),
            onLocate: booking && !frozen && !gps && !choosingVehicle
                ? locate
                : null,
            onPickupChanged: !booking || frozen || gps || choosingVehicle
                ? null
                : (pin) {
                    if (pinningHospital && destination != null) {
                      setState(() {
                        destination = {
                          ...destination!,
                          'pin': {'lat': pin.latitude, 'lng': pin.longitude},
                        };
                        pinningHospital = false;
                      });
                    } else {
                      setPin(pin);
                    }
                  },
          ),
          DraggableScrollableSheet(
            initialChildSize: .45,
            minChildSize: .29,
            maxChildSize: .94,
            snap: true,
            snapSizes: const [.45, .72],
            builder: (context, scroll) => Material(
              color: Colors.white,
              elevation: 14,
              shadowColor: const Color(0x30132D60),
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(25),
              ),
              clipBehavior: Clip.antiAlias,
              child: SingleChildScrollView(
                controller: scroll,
                padding: const EdgeInsets.fromLTRB(18, 9, 18, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        width: 36,
                        height: 4,
                        decoration: BoxDecoration(
                          color: const Color(0xffd4dbea),
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                    ),
                    const SizedBox(height: 11),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            tr('Emergency Ambulance'),
                            style: const TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                              color: navy,
                            ),
                          ),
                        ),
                        if (sandbox) small(tr('Sandbox')),
                      ],
                    ),
                    if (sandbox) small(tr('Fictional requests only')),
                    if (pinningHospital)
                      Text(tr('Tap the hospital location on the map.')),
                    if (gps || sending) const LinearProgressIndicator(),
                    if (advisory != null) note(tr(advisory!)),
                    if (request != null && (!choosingVehicle || ongoing))
                      tripStatus(state, trip, vehicle),
                    if (booking)
                      choosingVehicle
                          ? vehicleFields(frozen)
                          : pickupFields(p, frozen),
                    if (!s.signedIn)
                      TextButton(
                        onPressed: () => go(context, 'login'),
                        child: Text(tr('Sign in for partner dispatch')),
                      )
                    else if (configResolved && !enabled && !ongoing)
                      note(
                        tr(
                          'Live partner dispatch has not been enabled on this server. For urgent help, call 999.',
                        ),
                      ),
                    if (sandbox)
                      TextButton(
                        onPressed: openPortal,
                        child: Text(tr('Open Partner Operations')),
                      ),
                    TextButton.icon(
                      onPressed: sending || refreshing
                          ? null
                          : () => refresh(manual: true),
                      icon: const Icon(Icons.refresh),
                      label: Text(tr('Refresh status')),
                    ),
                    if (lastRefreshed != null && !refreshFailed)
                      small(
                        tr(
                          'Last checked: ${TimeOfDay.fromDateTime(lastRefreshed!).format(context)}',
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PickupAddressPicker extends StatefulWidget {
  const _PickupAddressPicker({
    required this.initial,
    required this.api,
    required this.searchEnabled,
  });
  final String initial;
  final Api api;
  final bool searchEnabled;

  @override
  State<_PickupAddressPicker> createState() => _PickupAddressPickerState();
}

class _PickupAddressPickerState extends State<_PickupAddressPicker> {
  late final field = TextEditingController(text: widget.initial);
  List<Map> results = [];
  bool searching = false;
  String? error;

  Future<void> search() async {
    final query = field.text.trim();
    if (!widget.searchEnabled || searching || query.length < 3) return;
    setState(() {
      searching = true;
      results = [];
      error = null;
    });
    try {
      final data =
          await widget.api
                  .request('POST', '/sos/pickup/search', {'address': query})
                  .timeout(const Duration(seconds: 6))
              as List;
      if (mounted && query == field.text.trim()) {
        setState(() {
          results = data.cast<Map>();
          if (results.isEmpty) error = 'No matching addresses found.';
        });
      }
    } catch (_) {
      if (mounted) setState(() => error = 'Address search could not load.');
    } finally {
      if (mounted) setState(() => searching = false);
    }
  }

  @override
  void dispose() {
    field.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
    child: FractionallySizedBox(
      heightFactor: .82,
      child: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: TextField(
                controller: field,
                maxLength: 220,
                onChanged: (_) => setState(() {
                  results = [];
                  error = null;
                }),
                onSubmitted: (_) => search(),
                decoration: InputDecoration(
                  labelText: tr('Pickup address or landmark'),
                  suffixIcon: widget.searchEnabled
                      ? IconButton(
                          tooltip: tr('Search pickup address'),
                          onPressed: searching || field.text.trim().length < 3
                              ? null
                              : search,
                          icon: const Icon(Icons.search),
                        )
                      : null,
                ),
              ),
            ),
            if (searching) const LinearProgressIndicator(),
            if (error != null) Text(tr(error!)),
            if (!widget.searchEnabled)
              Text(tr('Enter a landmark and confirm its pin on the map.')),
            Expanded(
              child: ListView(
                children: [
                  for (final match in results)
                    ListTile(
                      leading: const Icon(Icons.place_outlined),
                      title: Text(match['address'].toString()),
                      onTap: () => Navigator.pop(
                        context,
                        Map<String, dynamic>.from(match),
                      ),
                    ),
                ],
              ),
            ),
            FilledButton(
              onPressed: () =>
                  Navigator.pop(context, {'address': field.text.trim()}),
              child: Text(tr('Use landmark and map pin')),
            ),
          ],
        ),
      ),
    ),
  );
}

class _HospitalPicker extends StatefulWidget {
  const _HospitalPicker({
    required this.api,
    required this.channel,
    this.initial,
  });

  final Api api;
  final MethodChannel channel;
  final Map<String, dynamic>? initial;

  @override
  State<_HospitalPicker> createState() => _HospitalPickerState();
}

class _HospitalPickerState extends State<_HospitalPicker> {
  late final name = TextEditingController(
    text: widget.initial?['name'] as String?,
  );
  Timer? debounce;
  List<Map> results = [];
  bool loading = true, failed = false, listening = false;
  int revision = 0;

  @override
  void initState() {
    super.initState();
    search();
  }

  void search({bool wait = false}) {
    debounce?.cancel();
    final version = ++revision;
    final q = Uri.encodeQueryComponent(name.text.trim());
    setState(() {
      loading = true;
      failed = false;
      results = [];
    });
    Future<void> load() async {
      try {
        final response =
            await widget.api
                    .request('GET', '/sos/destinations?q=$q')
                    .timeout(const Duration(seconds: 5))
                as List;
        if (mounted && version == revision) {
          setState(() => results = response.cast<Map>());
        }
      } catch (_) {
        if (mounted && version == revision) setState(() => failed = true);
      } finally {
        if (mounted && version == revision) setState(() => loading = false);
      }
    }

    if (wait) {
      debounce = Timer(const Duration(milliseconds: 300), load);
    } else {
      unawaited(load());
    }
  }

  Future<void> dictate() async {
    final language = UiLanguage.locale.value.languageCode == 'bn'
        ? 'bn-BD'
        : 'en-US';
    setState(() => listening = true);
    try {
      final spoken = (await widget.channel.invokeMethod<String>(
        'dictate',
        language,
      ))?.trim();
      if (!mounted || spoken == null || spoken.isEmpty) return;
      name.text = spoken.length > 220 ? spoken.substring(0, 220) : spoken;
      search();
    } catch (_) {
      if (mounted)
        message(
          context,
          tr('Voice unavailable'),
          tr('Type the hospital name to continue.'),
        );
    } finally {
      if (mounted) setState(() => listening = false);
    }
  }

  @override
  void dispose() {
    debounce?.cancel();
    name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
    child: FractionallySizedBox(
      heightFactor: .82,
      child: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: TextField(
                controller: name,
                maxLength: 220,
                onChanged: (_) => search(wait: true),
                decoration: InputDecoration(
                  labelText: tr('Search or enter hospital name'),
                  helperText: tr(
                    'Your speech provider may process voice input online.',
                  ),
                  helperMaxLines: 2,
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: IconButton(
                    tooltip: tr('Dictate hospital name'),
                    onPressed: listening ? null : dictate,
                    icon: const Icon(Icons.mic_none),
                  ),
                ),
              ),
            ),
            if (loading) const LinearProgressIndicator(),
            if (failed)
              Text(tr('Hospital directory unavailable. You can enter a name.')),
            Expanded(
              child: ListView(
                children: [
                  for (final hospital in results)
                    ListTile(
                      leading: const Icon(Icons.local_hospital_outlined),
                      title: Text(hospital['name'].toString()),
                      subtitle: Text(hospital['address']?.toString() ?? ''),
                      onTap: () => Navigator.pop(context, <String, dynamic>{
                        'name': hospital['name'],
                        if (hospital['id'] != null)
                          'hospital_id': hospital['id'],
                        if (hospital['address'] != null)
                          'address': hospital['address'],
                        'pin': {'lat': hospital['lat'], 'lng': hospital['lng']},
                      }),
                    ),
                ],
              ),
            ),
            OverflowBar(
              alignment: MainAxisAlignment.center,
              children: [
                TextButton(
                  onPressed: () => Navigator.pop(context, <String, dynamic>{}),
                  child: Text(tr('No destination')),
                ),
                FilledButton(
                  onPressed: name.text.trim().isEmpty
                      ? null
                      : () {
                          Navigator.pop(context, <String, dynamic>{
                            'name': name.text.trim(),
                            if (widget.initial?['name'] == name.text.trim() &&
                                widget.initial?['pin'] != null)
                              'pin': widget.initial!['pin'],
                          });
                        },
                  child: Text(tr('Use hospital name')),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}
