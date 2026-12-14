import 'package:flutter_test/flutter_test.dart';
import 'package:med_ai/services/medicine_schedule.dart';

void main() {
  test('ongoing courses have no end date; fixed ones still do', () {
    for (final d in ['চলবে', 'চলমান', '', 'Continue', 'ongoing']) {
      expect(ongoingCourse(d), isTrue, reason: d);
    }
    for (final d in ['১ মাস', '7 days', '2 weeks']) {
      expect(ongoingCourse(d), isFalse, reason: d);
    }
  });

  test('meal alarms work with default meal times', () {
    final times = mealSlotTimes('১+০+১', 'খাবারের আগে', defaultMealMinutes);
    expect(times, {0: 540, 2: 1260});
  });

  test('prescription reader wording still gives dose slots', () {
    expect(slotDoses('১ + ০ + ১ টি'), [1, 0, 1]);
    expect(slotDoses('০+০+১টি'), [0, 0, 1]);
    expect(slotDoses('(1+0+1)'), [1, 0, 1]);
    expect(slotDoses('1-0-1 tab'), [1, 0, 1]);
    expect(slotDoses('রাতে'), [0, 0, 1]);
    expect(doseCount('দিনে ২ বার'), 2);
    expect(
      mealSlotTimes('১ + ০ + ১ টি', 'খাবারের আগে', defaultMealMinutes),
      {0: 540, 2: 1260},
    );
    expect(
      mealSlotTimes('০ + ০ + ১ টি', 'খাবারের পরে', defaultMealMinutes),
      {2: 1305},
    );
  });
}
