import 'package:flutter_test/flutter_test.dart';
import 'package:med_ai/services/dose_groups.dart';
import 'package:med_ai/services/medicine_schedule.dart';

Map<String, dynamic> row(String id, String medicine) => {
  'id': id,
  'medicine_id': medicine,
};

void main() {
  test('one group per time, sorted, a medicine once per time', () {
    final groups = groupDoses<int>([
      (row: row('r3', 'c'), at: 1260),
      (row: row('r2', 'b'), at: 480),
      (row: row('r1', 'a'), at: 480),
      (row: row('r4', 'a'), at: 480), // same medicine, same minute
    ], timeKey: (m) => '$m');
    expect(groups.map((g) => g.at), [480, 1260]);
    expect(groups.first.ids, ['r1', 'r2']);
    expect(groups.last.ids, ['r3']);
  });

  test('same time on different days stays separate', () {
    final a = DateTime(2026, 12, 7, 8);
    final b = DateTime(2026, 12, 8, 8);
    final groups = groupDoses<DateTime>([
      (row: row('r1', 'a'), at: b),
      (row: row('r2', 'b'), at: a),
    ], timeKey: (d) => d.toIso8601String());
    expect(groups.map((g) => g.at), [a, b]);
  });

  test('payload round-trips and rejects other notifications', () {
    final text = dosePayload(
      ids: ['r1', 'r2'],
      day: DateTime(2026, 12, 7),
      hour: 8,
      minute: 5,
      text: {'clock': '8:05 AM'},
    );
    expect(text, startsWith(dosePayloadPrefix));
    final data = readDosePayload(text)!;
    expect(data['ids'], ['r1', 'r2']);
    expect(data['day'], '2026-12-07');
    expect(data['clock'], '8:05 AM');
    expect(readDosePayload('other'), isNull);
    expect(readDosePayload('${dosePayloadPrefix}not json'), isNull);
    expect(readDosePayload(null), isNull);
  });

  test('slot label names the part of day and a shared meal timing', () {
    expect(doseSlotLabel(480, [-1, -1], bangla: true), 'সকাল · খাবারের আগে');
    expect(doseSlotLabel(1260, [1], bangla: false), 'Night · after meals');
    // Mixed timings, or none given: only the part of day.
    expect(doseSlotLabel(780, [-1, 1], bangla: false), 'Afternoon');
    expect(doseSlotLabel(780, [null], bangla: false), 'Afternoon');
    expect(doseMealDirection(''), isNull);
    expect(doseMealDirection('after meal'), 1);
  });

  test('clock is 12-hour, Bangla digits in Bangla', () {
    expect(doseClock(8, 5, bangla: false), '8:05 AM');
    expect(doseClock(0, 30, bangla: false), '12:30 AM');
    expect(doseClock(21, 0, bangla: true), '৯:০০');
  });

  test('quantity comes from times a day × course length', () {
    expect(dailyUnits('1+0+1', null), 2);
    expect(dailyUnits('2+2+2', null), 6);
    expect(courseDays('30 days', DateTime(2026, 12, 7)), 30);
    expect(courseDays('2 weeks', DateTime(2026, 12, 7)), 14);
  });
}
