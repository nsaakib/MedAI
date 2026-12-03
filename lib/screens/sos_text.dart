import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// The ambulance screens start in Bangla whatever the app language is, because
/// they may be used by someone who did not set up this phone. The choice made
/// here never changes the language of the rest of the app.
class SosLanguage {
  static final bangla = ValueNotifier<bool>(true);
  static const _storage = FlutterSecureStorage();
  static bool _restored = false;

  static Future<void> restore() async {
    if (_restored) return;
    _restored = true;
    try {
      bangla.value = await _storage.read(key: 'medai_sos_language') != 'en';
    } catch (_) {}
  }

  static Future<void> toggle() async {
    bangla.value = !bangla.value;
    try {
      await _storage.write(
        key: 'medai_sos_language',
        value: bangla.value ? 'bn' : 'en',
      );
    } catch (_) {}
  }
}

String st(String bangla, String english) =>
    SosLanguage.bangla.value ? bangla : english;

const _digits = '০১২৩৪৫৬৭৮৯';

/// Numbers in the script of the selected ambulance language.
String sn(Object value) => !SosLanguage.bangla.value
    ? '$value'
    : '$value'.replaceAllMapped(
        RegExp('[0-9]'),
        (m) => _digits[int.parse(m[0]!)],
      );

/// Accept numbers typed with a Bangla keyboard.
String latinDigits(String value) => value.replaceAllMapped(
  RegExp('[$_digits]'),
  (m) => '${_digits.indexOf(m[0]!)}',
);

String agoText(int seconds) => seconds < 60
    ? st('${sn(seconds)} সেকেন্ড আগে', '${seconds}s ago')
    : st('${sn(seconds ~/ 60)} মিনিট আগে', '${seconds ~/ 60} min ago');

const sosInk = Color(0xff0b1445),
    sosQuiet = Color(0xff46527a),
    sosRed = Color(0xffc5161d),
    sosBlue = Color(0xff1250c4),
    sosGreen = Color(0xff0b6b4a),
    sosLine = Color(0xffdfe5f2),
    sosWash = Color(0xfff3f6fc);

ThemeData sosTheme(BuildContext context) {
  final base = Theme.of(context);
  final family = SosLanguage.bangla.value ? 'NotoSansBengali' : 'Inter';
  TextStyle text(double size, FontWeight weight, [Color color = sosInk]) =>
      TextStyle(
        fontFamily: family,
        fontFamilyFallback: const ['NotoSansBengali', 'Inter'],
        fontSize: size,
        fontWeight: weight,
        color: color,
        height: 1.35,
      );
  // Buttons must not carry a text color, or it would override the foreground.
  TextStyle label(double size, FontWeight weight) => TextStyle(
    fontFamily: family,
    fontFamilyFallback: const ['NotoSansBengali', 'Inter'],
    fontSize: size,
    fontWeight: weight,
    height: 1.3,
  );
  final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(14));
  final outline = OutlineInputBorder(
    borderRadius: BorderRadius.circular(12),
    borderSide: const BorderSide(color: Color(0xff8c97b5)),
  );
  return base.copyWith(
    textTheme: base.textTheme.copyWith(
      headlineSmall: text(23, FontWeight.w700),
      titleMedium: text(18, FontWeight.w700),
      bodyLarge: text(17, FontWeight.w500),
      bodyMedium: text(16, FontWeight.w500),
      bodySmall: text(15, FontWeight.w500, sosQuiet),
    ),
    listTileTheme: ListTileThemeData(
      titleTextStyle: text(17, FontWeight.w700),
      subtitleTextStyle: text(15, FontWeight.w500, sosQuiet),
      iconColor: sosBlue,
      minVerticalPadding: 10,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(64, 60),
        backgroundColor: sosInk,
        foregroundColor: Colors.white,
        textStyle: label(19, FontWeight.w700),
        shape: shape,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(64, 54),
        foregroundColor: sosInk,
        side: const BorderSide(color: Color(0xff8c97b5), width: 1.4),
        textStyle: label(17, FontWeight.w700),
        shape: shape,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        minimumSize: const Size(64, 50),
        foregroundColor: sosBlue,
        textStyle: label(16, FontWeight.w700),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.all(16),
      labelStyle: text(16, FontWeight.w500, sosQuiet),
      errorStyle: text(15, FontWeight.w600, sosRed),
      errorMaxLines: 3,
      border: outline,
      enabledBorder: outline,
    ),
  );
}
