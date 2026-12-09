import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:med_ai/localization.dart';
import 'package:med_ai/main.dart';
import 'package:med_ai/models.dart';

/// The elderly-friendly pass on the inner care screens: each one must lay out
/// on a small phone with large text, without overflow.
void main() {
  Future<AppState> open(
    WidgetTester tester,
    String route, {
    double width = 320,
    String language = 'en',
  }) async {
    tester.view.physicalSize = Size(width, 640);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    UiLanguage.use(language);
    addTearDown(() => UiLanguage.use('en'));
    final s = AppState();
    s.userId = 'a' * 32;
    s.api.token = 'local-test-only';
    s.name = 'Patient';
    s.vitals.addAll([
      {
        'id': 'v1',
        'kind': 'heart_rate',
        'value': 72.0,
        'unit': 'bpm',
        'measured_at': '2026-12-07T03:05:00Z',
        'source': 'manual',
      },
      {
        'id': 'v2',
        'kind': 'heart_rate',
        'value': 80.0,
        'unit': 'bpm',
        'measured_at': '2026-12-08T14:30:00Z',
        'source': 'manual',
      },
    ]);
    await tester.pumpWidget(MedAiApp(state: s));
    await tester.pumpAndSettle();
    Navigator.of(tester.element(find.byType(Scaffold).first)).pushNamed(route);
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    return s;
  }

  Future<void> close(WidgetTester tester, AppState s) async {
    await tester.pumpWidget(const SizedBox());
    s.dispose();
  }

  for (final width in [320.0, 390.0]) {
    testWidgets('pharmacies lays out with big choices at $width', (
      tester,
    ) async {
      final s = await open(tester, '/pharmacies', width: width);
      expect(find.text('3 km'), findsOneWidget);
      expect(find.byType(DropdownButtonFormField<int>), findsNothing);
      expect(find.text('Open Google Maps'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await close(tester, s);
    });

    testWidgets('nearby care opens and switches to pharmacies at $width', (
      tester,
    ) async {
      final s = await open(tester, '/care', width: width);
      expect(tester.takeException(), isNull);
      expect(find.text('What is the problem?'), findsOneWidget);
      await tester.tap(find.text('Pharmacy'));
      await tester.pump();
      expect(find.text('Search near me'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await close(tester, s);
    });

    testWidgets('doctors list lays out at $width', (tester) async {
      final s = await open(tester, '/doctors', width: width);
      expect(find.text('Find a doctor'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await close(tester, s);
    });

    testWidgets('private profile lays out at $width', (tester) async {
      final s = await open(tester, '/private-profile', width: width);
      expect(find.text('Personal details and documents'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await close(tester, s);
    });
  }

  testWidgets('health shows the latest reading large, in Bangla', (
    tester,
  ) async {
    final s = await open(tester, '/health', language: 'bn');
    expect(find.byType(DropdownButtonFormField<String>), findsNothing);
    // The latest of the two readings, in Bangla digits.
    expect(find.textContaining('৮০'), findsWidgets);
    expect(find.textContaining('৭২'), findsWidgets);
    expect(tester.takeException(), isNull);
    await close(tester, s);
  });

  testWidgets('switching measurement type shows its empty state', (
    tester,
  ) async {
    final s = await open(tester, '/health');
    await tester.ensureVisible(find.text('Weight'));
    await tester.tap(find.text('Weight'));
    await tester.pump();
    expect(find.text('No readings yet'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await close(tester, s);
  });
}
