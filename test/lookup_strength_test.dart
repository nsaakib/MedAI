import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:med_ai/services/api.dart';

void main() {
  test('Zopride uses the live quote when search returns 409', () async {
    var listed = '50mg';
    final api = Api(
      client: MockClient((req) async {
        if (req.url.path == '/api/market/resolve') {
          return http.Response('{"detail":"not found"}', 409);
        }
        expect(req.url.path, '/api/market/quote');
        expect(
          jsonDecode(req.body)['product_url'],
          'https://www.arogga.com/product/86910/zopride-50-tablet-50mg',
        );
        return http.Response(
          jsonEncode({
            'product_id': '86910',
            'product_name': 'Zopride 50',
            'form': 'tablet',
            'strength': listed,
            'quote_id': 'fresh',
          }),
          200,
        );
      }),
    );
    addTearDown(api.close);
    for (final name in ['ZOPRIDE', 'Tab. ZOPRIDE 50 MG', 'Zopride-50mg']) {
      final q = await api.resolvePrice(name, '', 'Tab.');
      expect(q['quote_id'], 'fresh');
    }
    for (final args in [
      ('Zopride XR', '50mg', 'Tab'),
      ('Zopride', '25mg', 'Tab'),
      ('Zopride', '50mg', 'Capsule'),
    ]) {
      await expectLater(
        api.resolvePrice(args.$1, args.$2, args.$3),
        throwsA(
          isA<ApiError>().having((e) => e.message, 'message', 'not found'),
        ),
      );
    }
    listed = '25mg';
    await expectLater(
      api.resolvePrice('ZOPRIDE', '50 MG', 'Tab'),
      throwsA(isA<ApiError>()),
    );
  });

  test('reads a single strength from the name for price searches', () {
    expect(lookupStrength('ZOPRIDE 50 MG', ''), '50mg');
    expect(lookupStrength('Zopride 50mg', '50'), '50mg');
    expect(lookupStrength('Zopride 50 MG', '25 mg'), '25 mg');
    expect(lookupStrength('Zopride 50', ''), '');
    expect(lookupStrength('Combination 5 mg + 50 mg', ''), '');
  });
}
