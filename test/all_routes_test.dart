import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:med_ai/localization.dart';
import 'package:med_ai/main.dart';
import 'package:med_ai/models.dart';

/// Every screen a signed-in patient can open by name must build without an
/// error, in both languages, on a small phone.
void main() {
  const routes = [
    '/home',
    '/knowledge',
    '/add',
    '/today',
    '/prices',
    '/total-cost',
    '/budget',
    '/budget-result',
    '/quantities',
    '/basket',
    '/reminders',
    '/records',
    '/history',
    '/ai-studio',
    '/health-dashboard',
    '/health',
    '/private-profile',
    '/profile',
    '/pharmacies',
    '/doctors',
    '/care',
    '/handoff',
    '/cases',
    '/medicine',
  ];
  for (final language in ['en', 'bn']) {
    for (final route in routes) {
      testWidgets('$route opens cleanly ($language)', (tester) async {
        tester.view.physicalSize = const Size(360, 740);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        UiLanguage.use(language);
        addTearDown(() => UiLanguage.use('en'));
        final s = AppState();
        s.userId = 'a' * 32;
        s.api.token = 'local-test-only';
        s.name = 'Patient';
        await tester.pumpWidget(MedAiApp(state: s));
        await tester.pumpAndSettle();
        Navigator.of(
          tester.element(find.byType(Scaffold).first),
        ).pushNamed(route);
        for (var i = 0; i < 15; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(tester.takeException(), isNull);
        expect(find.byType(ErrorWidget), findsNothing);
        await tester.pumpWidget(const SizedBox());
        s.dispose();
      });
    }
  }
}
