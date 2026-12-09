import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:med_ai/localization.dart';
import 'package:med_ai/models.dart';
import 'package:med_ai/services/purchase_math.dart';

void main() {
  tearDown(() => UiLanguage.locale.value = const Locale('en'));

  test('money keeps English digits in English', () {
    UiLanguage.locale.value = const Locale('en');
    expect(money(50910), '৳509.10');
  });

  test('money and template numbers use Bangla digits in Bangla', () {
    UiLanguage.locale.value = const Locale('bn');
    expect(money(50910), '৳৫০৯.১০');
    expect(
      tr('5 prescribed units · Included'),
      'প্রেসক্রিপশনে ৫ একক · অন্তর্ভুক্ত',
    );
    // Medicine names placed into a template are left as written.
    expect(tr('Add Napa 500mg'), 'Napa 500mg যোগ করুন');
  });

  test('Bangla strength and form match the supplier listing', () {
    expect(strengthKey('৫০০ মিগ্রা'), strengthKey('500mg'));
    expect(strengthKey('৫০০ মিগ্রা + ৬৫ মিগ্রা'), strengthKey('65mg+500mg'));
    expect(strengthKey('500mg'), isNot(strengthKey('650mg')));
    expect(quantityFormKey('ট্যাবলেট'), quantityFormKey('Tablet'));
    expect(quantityFormKey('ক্যাপসুল'), quantityFormKey('capsules'));
  });
}
