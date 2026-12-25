import 'package:flutter_test/flutter_test.dart';
import 'package:med_ai/services/api.dart';

void main() {
  test('reads a single strength from the name for price searches', () {
    expect(lookupStrength('ZOPRIDE 50 MG', ''), '50mg');
    expect(lookupStrength('Zopride 50mg', '50'), '50mg');
    expect(lookupStrength('Zopride 50 MG', '25 mg'), '25 mg');
    expect(lookupStrength('Zopride 50', ''), '');
    expect(lookupStrength('Combination 5 mg + 50 mg', ''), '');
  });
}
