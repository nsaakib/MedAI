/// All purchase calculations use integer paisa and whole supplier packs.
int packsFor(int units, int unitsPerPack) {
  if (units < 1 || unitsPerPack < 1) throw ArgumentError('Invalid quantity');
  return (units + unitsPerPack - 1) ~/ unitsPerPack;
}

int packTotal(int units, int packSize, int packPrice) {
  if (packPrice < 1) throw ArgumentError('Unknown pack price');
  return packsFor(units, packSize) * packPrice;
}

/// Bangla digits and unit words in English: "৫০০ মিগ্রা" -> "500 mg".
/// Mirrors backend/app/bangla_rx.py so both sides compare the same way.
String asciiUnits(String value) {
  const bangla = '০১২৩৪৫৬৭৮৯';
  for (var i = 0; i < 10; i++) {
    value = value.replaceAll(bangla[i], '$i');
  }
  const units = [
    ('মাইক্রোগ্রাম', 'mcg'),
    ('এমসিজি', 'mcg'),
    ('মিলিগ্রাম', 'mg'),
    ('মি.গ্রা.', 'mg'),
    ('মি.গ্রা', 'mg'),
    ('মিগ্রা', 'mg'),
    ('এমজি', 'mg'),
    ('মিলিলিটার', 'ml'),
    ('এমএল', 'ml'),
    ('মিলি', 'ml'),
    ('গ্রাম', 'g'),
    ('আইইউ', 'iu'),
  ];
  for (final (word, unit) in units) {
    value = value.replaceAll(word, unit);
  }
  return value;
}

const _banglaForms = {
  'ট্যাবলেট': 'tablet',
  'ট্যাব': 'tablet',
  'ক্যাপসুল': 'capsule',
  'ক্যাপ': 'capsule',
  'সিরাপ': 'syrup',
  'সাসপেনশন': 'suspension',
  'ইনজেকশন': 'injection',
  'ড্রপ': 'drop',
  'ক্রিম': 'cream',
  'মলম': 'ointment',
  'জেল': 'gel',
  'ইনহেলার': 'inhaler',
};

String quantityFormKey(String value) {
  final plain = value.replaceAll(RegExp('[‌‍]'), '').trim();
  value = _banglaForms[plain] ?? value;
  final key = value.toLowerCase().replaceAll(RegExp('[^a-z]'), '');
  return {
        'tab': 'tablet',
        'tablets': 'tablet',
        'cap': 'capsule',
        'capsules': 'capsule',
        'syp': 'syrup',
        'inj': 'injection',
      }[key] ??
      key;
}

/// One spelling per strength: no spaces, lower case, ingredients sorted, so
/// "500 mg + 65 mg", "৫০০ মিগ্রা + ৬৫ মিগ্রা" and "65mg+500mg" are equal.
String strengthKey(String value) =>
    (asciiUnits(value).toLowerCase().replaceAll(RegExp(r'\s+'), '').split('+')
          ..removeWhere((p) => p.isEmpty)
          ..sort())
        .join('+');
