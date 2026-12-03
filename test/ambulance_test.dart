import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:med_ai/design.dart';
import 'package:med_ai/main.dart';
import 'package:med_ai/models.dart';
import 'package:med_ai/screens/medai_tracking_map.dart';
import 'package:med_ai/screens/sos_live.dart';
import 'package:med_ai/screens/sos_text.dart';
import 'package:med_ai/services/api.dart';

/// Set MEDAI_SHOTS to a folder to save pictures of the screens for review.
final shots = Platform.environment['MEDAI_SHOTS'];

int now() => DateTime.now().millisecondsSinceEpoch ~/ 1000;

class Server {
  Map<String, dynamic> config = {
    'enabled': true,
    'mode': 'live',
    'map': {
      'tiles': 'https://tiles.example.test/{z}/{x}/{y}.png',
      'attribution': '© OpenStreetMap contributors',
    },
    'address_search': true,
    'road_routing': true,
  };
  Map<String, dynamic>? trip;
  final sent = <Map<String, dynamic>>[];
  bool down = false, dropReply = false;
  Map<String, dynamic> route = {
    'points': [
      {'lat': 23.80, 'lng': 90.40},
      {'lat': 23.805, 'lng': 90.405},
      {'lat': 23.81, 'lng': 90.41},
    ],
    'distance_m': 2340,
    'duration_s': 415,
  };

  http.Response reply(Object? body) => http.Response(
    jsonEncode(body),
    200,
    headers: {'content-type': 'application/json; charset=utf-8'},
  );

  Future<http.Response> handle(http.Request r) async {
    if (down) throw const SocketException('offline');
    final path = r.url.path;
    if (path.endsWith('/sos/config')) {
      return reply({...config, 'server_time': now()});
    }
    if (path.endsWith('/route')) return reply(route);
    if (path.endsWith('/cancel')) {
      trip = {...trip!, 'status': 'cancelled'};
      return reply(trip);
    }
    if (path.endsWith('/sos/pickup/search')) {
      return reply([
        {'address': 'Fictional pickup', 'lat': 23.81, 'lng': 90.41},
      ]);
    }
    if (path.endsWith('/sos/destinations')) {
      return reply([
        {'name': 'Test Hospital', 'address': 'Dhaka', 'lat': 23.8, 'lng': 90.4},
      ]);
    }
    if (path.endsWith('/sos/requests')) {
      if (r.method == 'GET') return reply([?trip]);
      final body = jsonDecode(r.body) as Map<String, dynamic>;
      sent.add(body);
      if (dropReply) {
        dropReply = false;
        throw const SocketException('reply lost');
      }
      return reply(
        trip = {
          'id': 'abcdef1234567890',
          'status': 'queued',
          'created': now(),
          'updated': now(),
          'pickup': {'lat': body['lat'], 'lng': body['lng']},
          'destination': body['destination'],
          'org': {
            'name': 'Test Center',
            'phone': '01711111111',
            'lat': 23.815,
            'lng': 90.415,
          },
        },
      );
    }
    return reply([]);
  }
}

Map<String, dynamic> tracked(String status, {int age = 3, bool fix = true}) => {
  'id': 'abcdef1234567890',
  'status': status,
  'updated': now(),
  'pickup': {'lat': 23.81, 'lng': 90.41},
  'destination': {'name': 'Test Hospital'},
  'org': {'name': 'Test Center', 'phone': '01711111111'},
  'assignment': {
    'id': 'a1',
    'ambulance_id': 'AMB-102',
    'state': status,
    'driver': {'name': 'Test Driver', 'phone': '01722222222'},
    'location': fix ? {'lat': 23.80, 'lng': 90.40} : null,
    'location_recorded': now() - age,
  },
};

Future<AppState> open(
  WidgetTester tester,
  Server server, {
  Size size = const Size(390, 844),
  double text = 1,
  bool signedIn = true,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);
  final api = Api(client: MockClient(server.handle));
  final s = AppState(api: api)..phone = '01712345678';
  if (signedIn) {
    s.userId = 'patient';
    api.token = 'test-token';
  }
  await tester.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      builder: (c, child) => MediaQuery(
        data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(text)),
        child: child!,
      ),
      home: Scope(state: s, child: const EmergencySosLive()),
    ),
  );
  await settle(tester);
  addTearDown(s.dispose);
  return s;
}

/// The ambulance lights never stop, so pumpAndSettle cannot be used with them.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 60));
  }
}

Future<void> close(WidgetTester tester) => tester.pumpWidget(const SizedBox());

Future<void> shot(WidgetTester tester, String name) async {
  if (shots == null) return;
  await expectLater(
    find.byType(MaterialApp),
    matchesGoldenFile(Uri.file('$shots/$name.png')),
  );
}

void main() {
  setUpAll(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (_) async => Directory.systemTemp.path,
        );
    for (final (family, file) in [
      ('Inter', 'assets/Inter.ttf'),
      ('NotoSansBengali', 'assets/NotoSansBengali.ttf'),
    ]) {
      await (FontLoader(family)..addFont(rootBundle.load(file))).load();
    }
    final icons = File(
      '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
    );
    if (icons.existsSync()) {
      final bytes = ByteData.sublistView(icons.readAsBytesSync());
      await (FontLoader('MaterialIcons')..addFont(Future.value(bytes))).load();
    }
  });
  setUp(() => SosLanguage.bangla.value = true);

  testWidgets('Bangla first: pin, confirm and request in three taps', (
    tester,
  ) async {
    final server = Server();
    await open(tester, server);
    expect(find.text('আপনার অবস্থান নিশ্চিত করুন'), findsOneWidget);
    expect(find.text('৯৯৯'), findsOneWidget);
    await tester.tapAt(const Offset(195, 200));
    await settle(tester);
    await shot(tester, '1_location');
    await tester.tap(find.text('এই জায়গা ঠিক আছে'));
    await settle(tester);
    await tester.tap(find.text('বুকে ব্যথা'));
    await settle(tester);
    await shot(tester, '2_request');
    expect(server.sent, isEmpty);
    await tester.tap(find.text('অ্যাম্বুলেন্স ডাকুন'));
    await settle(tester);
    final body = server.sent.single;
    expect(body['phone'], '01712345678');
    expect(body['emergency'], 'chest_pain');
    expect(body['note'], '');
    expect(body['consent'], true);
    expect(body['lat'], isA<double>());
    expect(find.text('অনুরোধ পাঠানো হয়েছে'), findsOneWidget);
    expect(
      find.textContaining('এখনো অ্যাম্বুলেন্স নিশ্চিত হয়নি'),
      findsOneWidget,
    );
    expect(find.text('অ্যাম্বুলেন্স নিশ্চিত হয়েছে'), findsNothing);
    await shot(tester, '3_sent');
    await close(tester);
  });

  testWidgets(
    'searched address, hospital and ambulance type reach the server',
    (tester) async {
      final server = Server();
      await open(tester, server);
      SosLanguage.bangla.value = false;
      await settle(tester);
      await tester.tap(find.text('Search or add an address'));
      await settle(tester);
      await tester.enterText(find.byType(TextField).last, 'Fictional');
      await settle(tester);
      await tester.tap(find.text('Search address'));
      await settle(tester);
      await tester.tap(find.text('Fictional pickup'));
      await settle(tester);
      await tester.tap(find.text('This location is correct'));
      await settle(tester);
      Future<void> press(String label) async {
        await tester.ensureVisible(find.text(label));
        await settle(tester);
        await tester.tap(find.text(label));
        await settle(tester);
      }

      await press('Add more details (optional)');
      await press('Which hospital?');
      await tester.tap(find.text('Test Hospital'));
      await settle(tester);
      await press('Basic');
      await press('Oxygen');
      await tester.tap(find.text('Request ambulance'));
      await settle(tester);
      final body = server.sent.single;
      expect((body['lat'], body['lng']), (23.81, 90.41));
      expect(body['address'], 'Fictional pickup');
      expect(body['category'], 'basic');
      expect(body['equipment'], ['oxygen']);
      expect(body['destination'], {
        'name': 'Test Hospital',
        'address': 'Dhaka',
        'pin': {'lat': 23.8, 'lng': 90.4},
      });
      await close(tester);
    },
  );

  testWidgets('location off opens the phone setting, then finds the place', (
    tester,
  ) async {
    const channel = MethodChannel('flutter.baseflow.com/geolocator');
    final messenger = tester.binding.defaultBinaryMessenger;
    var on = false, opened = 0;
    messenger.setMockMethodCallHandler(channel, (call) async {
      switch (call.method) {
        case 'isLocationServiceEnabled':
          return on;
        case 'openLocationSettings':
          opened++;
          return true;
        case 'checkPermission':
          return 2;
        case 'getCurrentPosition':
          return {
            'latitude': 23.81,
            'longitude': 90.41,
            'timestamp': DateTime.now().millisecondsSinceEpoch,
            'accuracy': 10.0,
          };
      }
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await open(tester, Server());
    expect(find.text('আমার অবস্থান খুঁজুন'), findsNothing);
    await tester.tap(find.text('লোকেশন চালু করুন'));
    await settle(tester);
    expect(opened, 1);
    on = true;
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await settle(tester);
    expect(find.text('এই জায়গা ঠিক আছে'), findsOneWidget);
    await close(tester);
  });

  testWidgets('999 goes to the phone dialer directly', (tester) async {
    const channel = MethodChannel('medai/dial');
    final messenger = tester.binding.defaultBinaryMessenger;
    final dialed = <Object?>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      dialed.add(call.arguments);
      return true;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await open(tester, Server());
    await tester.tap(find.text('৯৯৯'));
    await settle(tester);
    expect(dialed, ['999']);
    await close(tester);
  });

  testWidgets('a refused permission says so and opens the app settings', (
    tester,
  ) async {
    const channel = MethodChannel('flutter.baseflow.com/geolocator');
    final messenger = tester.binding.defaultBinaryMessenger;
    var opened = 0;
    messenger.setMockMethodCallHandler(channel, (call) async {
      switch (call.method) {
        case 'isLocationServiceEnabled':
          return true;
        case 'checkPermission':
          return 1;
        case 'openAppSettings':
          opened++;
          return true;
      }
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await open(tester, Server());
    expect(find.textContaining('অনুমতি দেওয়া হয়নি'), findsOneWidget);
    await tester.tap(find.text('লোকেশনের অনুমতি দিন'));
    await settle(tester);
    expect(opened, 1);
    await close(tester);
  });

  testWidgets('a lost reply is retried with the same request key', (
    tester,
  ) async {
    final server = Server()..dropReply = true;
    await open(tester, server);
    await tester.tapAt(const Offset(195, 200));
    await settle(tester);
    await tester.tap(find.text('এই জায়গা ঠিক আছে'));
    await settle(tester);
    await tester.tap(find.text('অ্যাম্বুলেন্স ডাকুন'));
    await settle(tester);
    expect(find.textContaining('নিশ্চিত নয়'), findsOneWidget);
    expect(find.text('অনুরোধ পাঠানো হয়েছে'), findsNothing);
    await tester.tap(find.text('আবার পাঠান'));
    await settle(tester);
    expect(server.sent, hasLength(2));
    expect(server.sent[0]['request_key'], server.sent[1]['request_key']);
    expect(find.text('অনুরোধ পাঠানো হয়েছে'), findsOneWidget);
    await close(tester);
  });

  testWidgets('a wrong phone number is explained and Bangla digits work', (
    tester,
  ) async {
    final server = Server();
    await open(tester, server);
    await tester.tapAt(const Offset(195, 200));
    await settle(tester);
    await tester.tap(find.text('এই জায়গা ঠিক আছে'));
    await settle(tester);
    await tester.enterText(find.byType(TextField).first, '123');
    await tester.tap(find.text('অ্যাম্বুলেন্স ডাকুন'));
    await settle(tester);
    expect(server.sent, isEmpty);
    expect(find.textContaining('১১ সংখ্যার'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, '০১৭১২৩৪৫৬৭৯');
    await tester.tap(find.text('অ্যাম্বুলেন্স ডাকুন'));
    await settle(tester);
    expect(server.sent.single['phone'], '01712345679');
    await close(tester);
  });

  testWidgets('tracking shows road ETA, distance and driver contact', (
    tester,
  ) async {
    final server = Server()..trip = tracked('en_route');
    await open(tester, server);
    expect(find.text('চালক রওনা হয়েছেন'), findsOneWidget);
    // Road distance only: free-flow minutes would understate Dhaka traffic.
    expect(find.text('রাস্তায় ২.৩ কিমি দূরে'), findsOneWidget);
    expect(find.textContaining('মিনিট'), findsNothing);
    expect(find.textContaining('পৌঁছানোর সময় বলা যাচ্ছে না'), findsOneWidget);
    expect(find.text('চালককে কল করুন'), findsOneWidget);
    expect(find.text('AMB-102'), findsOneWidget);
    expect(find.byType(PolylineLayer), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 100));
    await shot(tester, '4_tracking');
    await close(tester);
  });

  testWidgets('an old position is never shown as live and has no ETA', (
    tester,
  ) async {
    final server = Server()..trip = tracked('en_route');
    await open(tester, server);
    server.trip = tracked('en_route', age: 80, fix: false);
    await tester.pump(const Duration(seconds: 5));
    await settle(tester);
    final map = tester.widget<MedAiTrackingMap>(find.byType(MedAiTrackingMap));
    expect(map.vehicle, const LatLng(23.80, 90.40));
    expect(map.vehicleFresh, isFalse);
    expect(map.route, isEmpty);
    expect(find.textContaining('শেষ জানা জায়গা'), findsOneWidget);
    expect(find.textContaining('প্রায়'), findsNothing);
    await shot(tester, '5_stale');
    await close(tester);
  });

  testWidgets('no route service means no arrival time', (tester) async {
    final server = Server()
      ..trip = tracked('en_route')
      ..route = {'points': []};
    await open(tester, server);
    expect(find.text('পৌঁছানোর সময় এখন জানা যাচ্ছে না।'), findsOneWidget);
    expect(find.textContaining('কিমি দূরে'), findsNothing);
    // Straight-line distance is labelled as such and never becomes an ETA.
    expect(
      find.text('সোজা দূরত্ব প্রায় ১.৫ কিমি। রাস্তায় দূরত্ব বেশি হবে।'),
      findsOneWidget,
    );
    expect(find.textContaining('মিনিট'), findsNothing);
    await close(tester);
  });

  testWidgets('a request seen by the center is still not confirmed', (
    tester,
  ) async {
    final server = Server()
      ..trip = {
        'id': 'abcdef1234567890',
        'status': 'queued',
        'created': now(),
        'updated': now(),
        'seen_at': now(),
        'pickup': {'lat': 23.81, 'lng': 90.41},
        'org': {'name': 'Test Center', 'phone': '01711111111'},
      };
    await open(tester, server);
    expect(find.text('সেবাকেন্দ্রের স্ক্রিনে অনুরোধ এসেছে'), findsOneWidget);
    expect(
      find.textContaining('এখনো অ্যাম্বুলেন্স নিশ্চিত হয়নি'),
      findsOneWidget,
    );
    await close(tester);
  });

  testWidgets('a reserved vehicle is not announced as confirmed', (
    tester,
  ) async {
    final server = Server()..trip = tracked('awaiting_driver');
    await open(tester, server);
    expect(find.text('অপারেটর অনুরোধ দেখেছেন'), findsOneWidget);
    expect(find.text('চালককে কল করুন'), findsNothing);
    expect(find.text('AMB-102'), findsNothing);
    await close(tester);
  });

  testWidgets('the marker moves only between reported positions', (
    tester,
  ) async {
    Widget at(LatLng vehicle) => MaterialApp(
      home: MedAiTrackingMap(
        pickup: const LatLng(23.81, 90.41),
        headingTo: const LatLng(23.81, 90.41),
        vehicle: vehicle,
      ),
    );
    double lat() => tester
        .widgetList<MarkerLayer>(find.byType(MarkerLayer))
        .last
        .markers
        .single
        .point
        .latitude;
    await tester.pumpWidget(at(const LatLng(23.800, 90.40)));
    await settle(tester);
    expect(lat(), 23.800);
    await tester.pumpWidget(at(const LatLng(23.804, 90.40)));
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
    expect(lat(), inExclusiveRange(23.8005, 23.8035));
    await tester.pump(const Duration(seconds: 3));
    expect(lat(), closeTo(23.804, 1e-9));
    expect(tester.takeException(), isNull);
    await close(tester);
  });

  testWidgets('no ambulance found offers 999 and another try', (tester) async {
    final server = Server()
      ..trip = {
        'id': 'x1',
        'status': 'no_coverage',
        'reason': 'matching_vehicles_busy',
        'updated': now(),
      };
    await open(tester, server);
    expect(find.text('অ্যাম্বুলেন্স পাওয়া যায়নি'), findsOneWidget);
    expect(find.text('৯৯৯-এ কল করুন'), findsOneWidget);
    await shot(tester, '6_none');
    await tester.tap(find.text('আবার চেষ্টা করুন'));
    await settle(tester);
    expect(find.text('আপনার অবস্থান নিশ্চিত করুন'), findsOneWidget);
    await close(tester);
  });

  testWidgets('cancelling asks first and shows the server result', (
    tester,
  ) async {
    final server = Server()..trip = tracked('awaiting_driver');
    await open(tester, server);
    await tester.ensureVisible(find.text('অনুরোধ বাতিল করুন'));
    await tester.tap(find.text('অনুরোধ বাতিল করুন'));
    await settle(tester);
    expect(server.trip!['status'], 'awaiting_driver');
    await tester.tap(find.text('হ্যাঁ, বাতিল করুন'));
    await settle(tester);
    expect(find.text('অনুরোধ বাতিল হয়েছে'), findsOneWidget);
    await close(tester);
  });

  testWidgets('offline keeps the last status and says it may be old', (
    tester,
  ) async {
    final server = Server()..trip = tracked('en_route');
    await open(tester, server);
    server.down = true;
    await tester.pump(const Duration(seconds: 5));
    await settle(tester);
    expect(find.text('চালক রওনা হয়েছেন'), findsOneWidget);
    expect(find.textContaining('সংযোগ নেই'), findsOneWidget);
    await close(tester);
  });

  testWidgets('a service that becomes available replaces the closed message', (
    tester,
  ) async {
    final server = Server()..config = {'enabled': false, 'map': {}};
    await open(tester, server);
    expect(find.text('এই সেবা এখন চালু নেই'), findsOneWidget);
    server.config = {'enabled': true, 'map': {}};
    await tester.pump(const Duration(seconds: 5));
    await settle(tester);
    expect(find.text('এই সেবা এখন চালু নেই'), findsNothing);
    await close(tester);
  });

  testWidgets('signed-out people reach 999; other screens still need sign-in', (
    tester,
  ) async {
    final s = AppState(api: Api(client: MockClient(Server().handle)));
    await tester.pumpWidget(MedAiApp(state: s));
    await settle(tester);
    final nav = tester.state<NavigatorState>(find.byType(Navigator).first);
    nav.pushNamed('/ambulance-sos');
    await settle(tester);
    expect(find.byType(EmergencySosLive), findsOneWidget);
    expect(find.text('৯৯৯-এ কল করুন'), findsWidgets);
    expect(find.text('লগইন করুন'), findsOneWidget);
    nav.pushNamed('/home');
    await settle(tester);
    expect(find.byType(EmergencySosEntry), findsNothing);
    await close(tester);
    s.dispose();
  });

  testWidgets('emergency entry is visible on Home without scrolling', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 640);
    addTearDown(tester.view.reset);
    final api = Api(client: MockClient(Server().handle))..token = 'test';
    final s = AppState(api: api)
      ..userId = 'a' * 32
      ..name = 'Patient';
    await tester.pumpWidget(MedAiApp(state: s));
    await settle(tester);
    expect(
      tester.getRect(find.byType(EmergencySosEntry)).bottom,
      lessThan(400),
    );
    await shot(tester, '7_home');
    await close(tester);
    s.dispose();
  });

  for (final (size, scale) in [
    (const Size(320, 568), 1.0),
    (const Size(320, 568), 1.6),
    (const Size(390, 844), 2.0),
  ]) {
    testWidgets('every step fits $size at text scale $scale', (tester) async {
      final server = Server();
      await open(tester, server, size: size, text: scale);
      expect(tester.takeException(), isNull);
      await tester.tapAt(
        tester.getRect(find.byType(FlutterMap)).topRight +
            const Offset(-30, 24),
      );
      await settle(tester);
      await tester.tap(find.text('এই জায়গা ঠিক আছে'));
      await settle(tester);
      expect(tester.takeException(), isNull);
      final button = tester.getRect(find.text('অ্যাম্বুলেন্স ডাকুন'));
      expect(button.bottom, lessThan(size.height - 60));
      await shot(tester, 'small_request_${size.width.toInt()}_$scale');
      server.trip = tracked('en_route');
      await tester.pump(const Duration(seconds: 5));
      await settle(tester);
      expect(find.text('চালক রওনা হয়েছেন'), findsOneWidget);
      expect(tester.takeException(), isNull);
      // 999 and the driver stay on screen at full size, whatever the text size.
      for (final label in ['৯৯৯', 'চালককে কল করুন']) {
        final rect = tester.getRect(
          find.ancestor(
            of: find.text(label),
            matching: find.bySubtype<FilledButton>(),
          ),
        );
        expect(rect.height, greaterThanOrEqualTo(50));
        expect(rect.bottom, lessThan(size.height - 60));
        expect(rect.right, lessThanOrEqualTo(size.width));
      }
      await shot(tester, 'small_track_${size.width.toInt()}_$scale');
      await close(tester);
    });
  }

  testWidgets('text contrast, touch size and labels meet guidelines', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    final server = Server();
    await open(tester, server, size: const Size(390, 1100));
    Future<void> check() async {
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      // The app's shared bottom bar is outside this redesign.
      final panel = find.descendant(
        of: find.byType(EmergencySosLive),
        matching: find.bySubtype<ButtonStyleButton>(),
      );
      for (final e in panel.evaluate()) {
        if (e.findAncestorWidgetOfExactType<BottomBar>() != null) continue;
        expect(e.size!.height, greaterThanOrEqualTo(48), reason: '${e.widget}');
      }
    }

    await check();
    await tester.tapAt(const Offset(195, 200));
    await settle(tester);
    await tester.tap(find.text('এই জায়গা ঠিক আছে'));
    await settle(tester);
    await check();
    double lum(Color c) => c.computeLuminance() + .05;
    for (final color in [sosInk, sosQuiet, sosRed, sosBlue, sosGreen]) {
      expect(1.05 / lum(color), greaterThan(4.5), reason: '$color on white');
      expect(lum(sosWash) / lum(color), greaterThan(4.5));
    }
    handle.dispose();
    await close(tester);
  });

  test('the ambulance screens contain no voice or microphone feature', () {
    for (final name in ['live', 'pickers', 'trip', 'text']) {
      final source = File('lib/screens/sos_$name.dart').readAsStringSync();
      for (final word in ['medai/voice', 'dictate', 'Icons.mic']) {
        expect(source.contains(word), isFalse, reason: '$name: $word');
      }
    }
    // Dictation in AI Chat stays.
    expect(
      File('lib/screens/ai_studio.dart').readAsStringSync(),
      contains('medai/voice'),
    );
  });
}
