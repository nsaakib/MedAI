import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:med_ai/models.dart';
import 'package:med_ai/screens/blood_live.dart';
import 'package:med_ai/services/blood.dart';

void main() {
  for (final screen in [const BloodHubLive(), const BloodRequestForm()]) {
    testWidgets('${screen.runtimeType} fits a small phone', (tester) async {
      tester.view.physicalSize = const Size(360, 740);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final s = AppState();
      await tester.pumpWidget(
        MaterialApp(home: Scope(state: s, child: screen)),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      s.dispose();
    });
  }

  test('a request keeps one notification number everywhere', () {
    expect(bloodNotificationId('abc'), bloodNotificationId('abc'));
    expect(bloodNotificationId('abc'), isNot(bloodNotificationId('abd')));
  });
}
