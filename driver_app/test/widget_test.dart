import 'package:flutter_test/flutter_test.dart';
import 'package:medai_driver/api.dart';
import 'package:medai_driver/strings.dart';

void main() {
  test('drivers sign in with a Bangladesh mobile number', () {
    expect(driverLogin('01700000007'), '01700000007@driver.medai.local');
    expect(driverLogin('+8801700000007'), '01700000007@driver.medai.local');
    expect(driverLogin('017 0000-0007'), '01700000007@driver.medai.local');
    expect(driverLogin('12345'), isNull);
    expect(driverLogin('someone@example.test'), isNull);
  });

  test('server address must be HTTPS, or HTTP only to this phone', () {
    expect(allowedBase('https://medai.example'), isTrue);
    expect(allowedBase('http://127.0.0.1:18000'), isTrue);
    expect(allowedBase('http://192.168.0.5:8000'), isFalse);
    expect(allowedBase(''), isFalse);
  });

  test('Bangla is the default language', () {
    expect(Strings(false).t('onDuty'), 'ডিউটিতে আছি');
    expect(Strings(true).t('onDuty'), 'On duty');
    expect(Strings(false).status('awaiting_driver'), 'আপনার উত্তরের অপেক্ষায়');
    expect(Strings(false).status('assigned'), 'ট্রিপে আছে');
  });
}
