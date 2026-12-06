import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:medai_driver/api.dart';
import 'package:medai_driver/driver.dart';
import 'package:medai_driver/views.dart';

DriverService _service({List<Map<String, dynamic>> jobs = const [], Map<String, dynamic>? vehicle}) {
  final s = DriverService(Api('http://127.0.0.1:1'));
  s.stage = Stage.ready;
  s.jobs = jobs;
  s.vehicle = vehicle ?? {'id': 'TEST-1', 'registration': 'DHAKA-METRO-KHA-1', 'status': 'offline'};
  return s;
}

Future<void> _show(WidgetTester tester, DriverService s) async {
  await tester.pumpWidget(MaterialApp(home: Scaffold(body: ListenableBuilder(listenable: s, builder: (_, _) => Home(service: s)))));
  await tester.pump(const Duration(milliseconds: 400));
}

int _now() => DateTime.now().millisecondsSinceEpoch ~/ 1000;

void main() {
  testWidgets('off duty shows the big switch', (tester) async {
    await _show(tester, _service());
    expect(find.text('চালু করুন'), findsOneWidget);
    expect(find.text('আপনি এখন অফলাইন'), findsOneWidget);
  });

  testWidgets('an offer shows a countdown and only the rounded straight-line distance', (tester) async {
    final offer = {
      'id': 'r1', 'status': 'awaiting_driver', 'updated': _now(), 'deadline': _now() + 90,
      'assignment': {'id': 'a1', 'category': 'basic'},
      'offer': {'straight_km': 2.5, 'category': 'basic', 'equipment': ['oxygen']},
    };
    await _show(tester, _service(jobs: [offer]));
    expect(find.text('নতুন অ্যাম্বুলেন্স অফার'), findsOneWidget);
    expect(find.text('2.5 km'), findsOneWidget);
    expect(find.text('বেসিক · অক্সিজেন'), findsOneWidget);
    expect(find.text('গ্রহণ করুন'), findsOneWidget);
    expect(find.textContaining('গ্রহণ করার পর রোগীর তথ্য'), findsOneWidget);
    expect(int.parse((tester.widget<Text>(find.textContaining(RegExp(r'^\d+$'))).data)!), inInclusiveRange(88, 90));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a trip shows the current step and its one next action', (tester) async {
    final trip = {
      'id': 'r2', 'status': 'en_route', 'updated': _now(), 'deadline': _now(),
      'assignment': {'id': 'a2'},
      'patient': {'lat': 23.78, 'lng': 90.40, 'address': 'হলুদ গেট', 'phone': '01700000000', 'emergency': 'breathing'},
    };
    await _show(tester, _service(jobs: [trip]));
    expect(find.text('পিকআপে যাচ্ছেন'), findsOneWidget);
    expect(find.text('রোগীর কাছে পৌঁছেছি'), findsOneWidget);
    expect(find.textContaining('শ্বাসকষ্ট'), findsOneWidget);
  });

  testWidgets('after completing, the driver chooses duty or a break', (tester) async {
    final s = _service()..justFinished = true;
    await _show(tester, s);
    expect(find.text('ট্রিপ সম্পন্ন'), findsOneWidget);
    await tester.tap(find.text('এখন বিরতি নেব'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('চালু করুন'), findsOneWidget);
  });
}
