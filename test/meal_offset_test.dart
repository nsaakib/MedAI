import 'package:flutter_test/flutter_test.dart';
import 'package:med_ai/services/medicine_schedule.dart';

void main() {
  const meals = [570, 870, 1290]; // 9:30, 14:30, 21:30

  test('after-meal dose with no minutes entered rings 15 minutes after', () {
    expect(mealSlotTimes('0+1+0', 'after meal', meals), {1: 870 + 15});
  });

  test('before-meal dose with no minutes entered rings 30 minutes before', () {
    expect(mealSlotTimes('1+0+1', 'before meal', meals), {
      0: 570 - 30,
      2: 1290 - 30,
    });
  });

  test('entered minutes win over the defaults', () {
    expect(mealSlotTimes('0+1+0', 'after meal', meals, after: 40), {
      1: 870 + 40,
    });
  });
}
