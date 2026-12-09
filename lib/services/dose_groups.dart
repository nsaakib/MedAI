import 'dart:convert';

import 'medicine_schedule.dart';

/// Owner's decision 2026-12-07: one alarm per time, not one per medicine.
/// Every reminder due at the same minute of the same day rings together, so
/// the morning before-meal medicines ring once and the after-meal ones once.
class DoseGroup<T> {
  DoseGroup(this.at, this.rows);
  final T at;
  final List<Map<String, dynamic>> rows;
  List<String> get ids => [for (final r in rows) r['id'] as String]..sort();
}

/// Groups dose occurrences by their exact time. A medicine appears once per
/// time even if two of its reminder rows fall on the same minute.
List<DoseGroup<T>> groupDoses<T extends Comparable<Object>>(
  Iterable<({Map<String, dynamic> row, T at})> items, {
  required String Function(T) timeKey,
}) {
  final groups = <String, DoseGroup<T>>{};
  final seen = <String>{};
  for (final item in items) {
    final key = timeKey(item.at);
    if (!seen.add('$key|${item.row['medicine_id']}')) continue;
    groups.putIfAbsent(key, () => DoseGroup<T>(item.at, [])).rows.add(item.row);
  }
  for (final g in groups.values) {
    g.rows.sort((a, b) => (a['id'] as String).compareTo(b['id'] as String));
  }
  return groups.values.toList()..sort((a, b) => a.at.compareTo(b.at));
}

const dosePayloadPrefix = 'medai-dose:';

/// What the round alarm screen shows. It travels in the notification payload.
String dosePayload({
  required List<String> ids,
  required DateTime day,
  required int hour,
  required int minute,
  required Map<String, Object> text,
}) =>
    dosePayloadPrefix +
    jsonEncode({
      'ids': ids,
      'day': dateKey(day),
      'hour': hour,
      'minute': minute,
      ...text,
    });

Map<String, dynamic>? readDosePayload(String? payload) {
  if (payload == null || !payload.startsWith(dosePayloadPrefix)) return null;
  try {
    final data = jsonDecode(payload.substring(dosePayloadPrefix.length));
    return data is Map<String, dynamic> && data['ids'] is List ? data : null;
  } catch (_) {
    return null;
  }
}

/// The meal timing for a label: none when the prescription gives none, so a
/// blank entry is never shown as "with meals".
int? doseMealDirection(String? meal) =>
    meal == null || meal.trim().isEmpty ? null : mealDirection(meal);

/// "সকাল · খাবারের আগে" for a group: the part of day, and the meal timing
/// when all its medicines share one.
String doseSlotLabel(
  int minute,
  List<int?> directions, {
  required bool bangla,
}) {
  final part = scheduleSection(minute);
  final parts = bangla
      ? const ['সকাল', 'দুপুর', 'রাত']
      : const ['Morning', 'Afternoon', 'Night'];
  final shared = directions.toSet();
  final direction = shared.length == 1 ? shared.first : null;
  final meal = switch (direction) {
    -1 => bangla ? 'খাবারের আগে' : 'before meals',
    1 => bangla ? 'খাবারের পরে' : 'after meals',
    0 => bangla ? 'খাবারের সাথে' : 'with meals',
    _ => null,
  };
  return meal == null ? parts[part] : '${parts[part]} · $meal';
}

String _digits(String value, bool bangla) => bangla
    ? value.replaceAllMapped(
        RegExp(r'\d'),
        (m) => '০১২৩৪৫৬৭৮৯'[int.parse(m[0]!)],
      )
    : value;

/// 12-hour clock, in Bangla digits for Bangla.
String doseClock(int hour, int minute, {required bool bangla}) {
  final h = hour % 12 == 0 ? 12 : hour % 12;
  final text = '$h:${minute.toString().padLeft(2, '0')}';
  return bangla ? _digits(text, true) : '$text ${hour < 12 ? 'AM' : 'PM'}';
}

String bnDigits(String value) => _digits(value, true);
