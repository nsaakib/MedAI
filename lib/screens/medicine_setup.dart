import '../localization.dart';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../design.dart';
import '../models.dart';
import '../services/medicine_schedule.dart';
import '../services/dose_tracking.dart';

/// A meal time the way people say it: "দুপুর ২:৩০" or "2:30 PM".
String mealClock(int minute) {
  final h = minute ~/ 60, m = (minute % 60).toString().padLeft(2, '0');
  final hour = h % 12 == 0 ? 12 : h % 12;
  if (!bangla) return '$hour:$m ${h < 12 ? 'AM' : 'PM'}';
  final part = h < 4
      ? 'রাত'
      : h < 6
      ? 'ভোর'
      : h < 12
      ? 'সকাল'
      : h < 15
      ? 'দুপুর'
      : h < 18
      ? 'বিকাল'
      : h < 20
      ? 'সন্ধ্যা'
      : 'রাত';
  return digits('$part $hour:$m');
}

Future<bool> setupMeals(BuildContext context, AppState s) async {
  final selected = [
    ...(s.mealsConfigured ? s.mealMinutes : defaultMealMinutes),
  ];
  var before = s.beforeMealMinutes ?? defaultBeforeMealMinutes;
  var after = s.afterMealMinutes ?? defaultAfterMealMinutes;
  String? error;
  final result = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: Colors.white,
    builder: (sheet) => StatefulBuilder(
      builder: (c, refresh) {
        const meals = [
          ('Breakfast', Icons.wb_sunny_outlined, Color(0xFFFFF1DC)),
          ('Lunch', Icons.wb_twilight, Color(0xFFE5EFFF)),
          ('Dinner', Icons.nightlight_round, Color(0xFFEDE8FF)),
        ];
        // Earliest and latest sensible time for each meal, so the order
        // breakfast → lunch → dinner always holds.
        const limits = [(300, 720), (660, 1080), (1020, 1435)];
        void move(int i, int by) => refresh(() {
          final next = selected[i] + by;
          if (next < limits[i].$1 || next > limits[i].$2) return;
          selected[i] = next;
          error = null;
        });
        Widget round(IconData icon, VoidCallback tap) => Material(
          color: Colors.white,
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: tap,
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Icon(icon, size: 28, color: blue),
            ),
          ),
        );
        Widget choices(
          String label,
          List<int> options,
          int value,
          ValueChanged<int> set,
        ) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              tr(label),
              style: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: navy,
              ),
            ),
            gap(8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final o in options)
                  ChoiceChip(
                    label: Text(
                      tr('{value} min').replaceAll('{value}', digits(o)),
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: o == value ? Colors.white : navy,
                      ),
                    ),
                    selected: o == value,
                    showCheckmark: false,
                    selectedColor: blue,
                    backgroundColor: soft,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    onSelected: (_) => refresh(() => set(o)),
                  ),
              ],
            ),
          ],
        );
        return SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            20,
            0,
            20,
            20 + MediaQuery.of(c).viewInsets.bottom,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                tr('When do you eat?'),
                style: const TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.w800,
                  color: navy,
                ),
              ),
              gap(4),
              Text(
                tr('Alarms ring around these times. Use − and + to change.'),
                style: const TextStyle(fontSize: 16, color: ink2, height: 1.4),
              ),
              gap(16),
              for (var i = 0; i < 3; i++)
                Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
                  decoration: BoxDecoration(
                    color: meals[i].$3,
                    borderRadius: BorderRadius.circular(22),
                  ),
                  child: Row(
                    children: [
                      Icon(meals[i].$2, color: navy, size: 26),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              tr(meals[i].$1),
                              style: const TextStyle(
                                fontSize: 16,
                                color: ink2,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              mealClock(selected[i]),
                              style: const TextStyle(
                                fontSize: 24,
                                fontWeight: FontWeight.w800,
                                color: navy,
                              ),
                            ),
                          ],
                        ),
                      ),
                      round(Icons.remove, () => move(i, -15)),
                      const SizedBox(width: 8),
                      round(Icons.add, () => move(i, 15)),
                    ],
                  ),
                ),
              gap(10),
              choices(
                'Before-meal medicine: how early?',
                const [15, 30, 45, 60],
                before,
                (v) => before = v,
              ),
              gap(14),
              choices(
                'After-meal medicine: how long after?',
                const [5, 15, 30, 60],
                after,
                (v) => after = v,
              ),
              if (error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(
                    tr(error!),
                    style: const TextStyle(
                      color: danger,
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              gap(20),
              ActionButton(
                'Save meal times',
                icon: Icons.check,
                onTap: () {
                  if (selected[0] >= selected[1] ||
                      selected[1] >= selected[2]) {
                    refresh(
                      () => error =
                          'Breakfast must come before lunch, and lunch before dinner.',
                    );
                  } else {
                    Navigator.pop(sheet, true);
                  }
                },
              ),
            ],
          ),
        );
      },
    ),
  );
  if (result != true || !context.mounted) return false;
  final oldMeals = [...s.mealMinutes];
  final oldBefore = s.beforeMealMinutes;
  final oldAfter = s.afterMealMinutes;
  final oldReminders = s.reminders.map((r) => {...r}).toList();
  s.mealMinutes = selected;
  s.beforeMealMinutes = before;
  s.afterMealMinutes = after;
  var changed = 0;
  var needsReview = 0;
  for (final m in s.medicines.where((m) => m.verified)) {
    if (isPrn('${m.frequency} ${m.meal} ${m.instruction}')) continue;
    final next = sharedMealTimes(s, m);
    final previous = mealSlotTimes(
      m.frequency,
      m.meal,
      oldMeals.length == 3 ? oldMeals : defaultMealMinutes,
      before: oldBefore,
      after: oldAfter,
    );
    for (final row in s.reminders.where(
      (r) =>
          r['medicine_id'] == m.id &&
          r['enabled'] == true &&
          r['automatic'] == true,
    )) {
      final minute = (row['hour'] as int) * 60 + (row['minute'] as int);
      final inferred = previous?.entries
          .where((e) => e.value == minute)
          .firstOrNull
          ?.key;
      final slot = row['meal_slot'] as int? ?? inferred;
      if (slot == null) continue;
      final newMinute = next?[slot];
      if (newMinute == null) {
        if (activeScheduledDose(row, s.notification.dayNow(s.timezone)))
          needsReview++;
        continue;
      }
      if (newMinute == minute) continue;
      row['meal_slot'] = slot;
      row['hour'] = newMinute ~/ 60;
      row['minute'] = newMinute % 60;
      changed++;
    }
    changed += addSharedMealReminders(s, m);
  }
  try {
    await s.commit();
  } catch (e) {
    s.mealMinutes = oldMeals;
    s.beforeMealMinutes = oldBefore;
    s.afterMealMinutes = oldAfter;
    s.reminders
      ..clear()
      ..addAll(oldReminders);
    if (context.mounted)
      message(context, tr('Could not save meal times'), tr('$e'));
    return false;
  }
  var allowed = true;
  var scheduleFailed = false;
  if (changed > 0) {
    try {
      allowed = await s.applyReminders(prompt: false);
    } catch (_) {
      scheduleFailed = true;
    }
  }
  if (context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          scheduleFailed
              ? tr(
                  'Meal times saved. Open Medicine Reminders and tap Save and Schedule to retry the phone update.',
                )
              : !allowed
              ? tr(
                  'Meal times saved. Allow notifications and tap Save and Schedule in Medicine Reminders.',
                )
              : [
                  tr(
                    'Meal times saved. ${digits(changed)} reminder times updated or added.',
                  ),
                  if (changed > 0) tr(reminderDelivery(s)),
                  if (needsReview > 0)
                    tr(
                      '${digits(needsReview)} kept their previous times and need review.',
                    ),
                ].join(' '),
        ),
      ),
    );
  }
  return true;
}

Map<int, int>? sharedMealTimes(AppState s, Medicine m) => mealSlotTimes(
  m.frequency,
  m.meal,
  s.mealsConfigured ? s.mealMinutes : defaultMealMinutes,
  before: s.beforeMealMinutes,
  after: s.afterMealMinutes,
);

/// Alternate-day or weekly directions cannot follow daily meal alarms.
bool _notDaily(String instruction) => RegExp(
  r'alternate|every other|weekly|a week|সপ্তাহে|একদিন পর|এক দিন পর|দিন পর পর',
).hasMatch(rxText(instruction));

int addSharedMealReminders(AppState s, Medicine m) {
  if (!m.verified ||
      isPrn('${m.frequency} ${m.meal} ${m.instruction}') ||
      _notDaily(m.instruction) ||
      s.reminders.any((r) => r['medicine_id'] == m.id))
    return 0;
  final times = sharedMealTimes(s, m);
  final today = s.notification.dayNow(s.timezone);
  final start = DateTime.tryParse(m.courseStart ?? '') ?? today;
  final ongoing = ongoingCourse(m.duration);
  final days = ongoing ? null : courseDays(m.duration, start);
  if (times == null ||
      (!ongoing && days == null) ||
      s.reminders.length + times.length > 400)
    return 0;
  final end = days == null
      ? null
      : DateTime.utc(start.year, start.month, start.day + days - 1);
  if (end != null && end.isBefore(today)) return 0;
  // A time already past when the medicine is added starts tomorrow, so
  // History does not show a dose the person could never have taken as missed.
  final clock = DateTime.now();
  final passed = dateKey(start) == dateKey(today)
      ? clock.hour * 60 + clock.minute
      : -1;
  String startFor(int minute) => minute <= passed
      ? dateKey(DateTime.utc(start.year, start.month, start.day + 1))
      : dateKey(start);
  s.reminders.addAll([
    for (final e in times.entries)
      <String, dynamic>{
        'id': identifier(),
        'medicine_id': m.id,
        'hour': e.value ~/ 60,
        'minute': e.value % 60,
        'enabled': true,
        'automatic': true,
        'meal_slot': e.key,
        'start_date': startFor(e.value),
        if (end != null) 'end_date': dateKey(end),
      },
  ]);
  return times.length;
}

/// Medicines saved before meal times were set (a fresh install) or with an
/// ongoing course got no alarms. Give them their meal alarms now.
Future<int> backfillMealReminders(AppState s) async {
  var added = 0;
  for (final m in s.medicines.where((m) => m.verified)) {
    added += addSharedMealReminders(s, m);
  }
  if (added == 0) return 0;
  await s.commit();
  try {
    await s.applyReminders(prompt: false);
  } catch (_) {}
  return added;
}

String reminderDelivery(AppState s) {
  if (defaultTargetPlatform != TargetPlatform.android) {
    return 'Notifications are scheduled on this device.';
  }
  return s.notification.exactAlarmActive
      ? 'Medicine notifications are scheduled at their reminder times.'
      : 'Notifications are scheduled. Enable Alarms & reminders for exact alarm times.';
}

Future<void> enableMedicineAlerts(BuildContext c, AppState s) async {
  if (defaultTargetPlatform != TargetPlatform.android) return;
  try {
    final allowed = await s.notification.enableDeviceAlarms();
    if (!c.mounted) return;
    ScaffoldMessenger.of(c).showSnackBar(
      SnackBar(
        content: Text(
          tr(
            allowed
                ? 'Phone alarm permission is on. Tap Save and Schedule to apply your reminder changes.'
                : 'If needed, allow Alarms & reminders in Android settings. This button only manages access.',
          ),
        ),
      ),
    );
  } catch (_) {
    if (c.mounted)
      message(
        c,
        tr('Check phone alarm access'),
        tr(
          'Open Android Settings → Apps → Special access → Alarms & reminders. Then return and tap Save and Schedule.',
        ),
      );
  }
}

Future<int?> askUnits(
  BuildContext c,
  String title,
  String label, {
  int? initial,
  int min = 1,
}) async {
  var value = initial?.toString() ?? '';
  String? error;
  return showDialog<int>(
    context: c,
    builder: (dialog) => StatefulBuilder(
      builder: (context, refresh) => AlertDialog(
        title: Text(tr(title)),
        content: TextFormField(
          initialValue: value,
          autofocus: true,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(
            labelText: tr(label),
            errorText: tr(error),
          ),
          onChanged: (v) => value = v.trim(),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: Text(tr('Cancel')),
          ),
          TextButton(
            onPressed: () {
              final parsed = int.tryParse(value);
              if (parsed == null || parsed < min || parsed > 100000) {
                refresh(
                  () => error = 'Enter a whole number from $min to 100000.',
                );
              } else {
                Navigator.pop(dialog, parsed);
              }
            },
            child: Text(tr('Confirm')),
          ),
        ],
      ),
    ),
  );
}

Future<void> automaticSchedule(BuildContext c, AppState s, Medicine m) async {
  if (!m.verified || isPrn('${m.frequency} ${m.instruction} ${m.meal}')) {
    message(
      c,
      tr('Check the prescription'),
      tr(
        'Review the instructions first. As-needed medicines are not put on a fixed schedule.',
      ),
    );
    return;
  }
  if (m.instruction.isNotEmpty) {
    final acknowledged = await showDialog<bool>(
      context: c,
      builder: (d) => AlertDialog(
        title: Text(tr('Check special instructions')),
        content: Text(
          tr(
            '${m.instruction}\n\nContinue only if automatic clock times will not conflict with these directions.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d, false),
            child: Text(tr('Cancel')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(d, true),
            child: Text(tr('Continue')),
          ),
        ],
      ),
    );
    if (acknowledged != true || !c.mounted) return;
  }
  final (_, prescribedTiming) = explicitDose(m.frequency);
  final count = doseCount(prescribedTiming);
  if (count == null) {
    message(
      c,
      tr('Confirm the timing'),
      tr(
        'Med.ai could not read an exact fixed frequency. Check the prescription, or open Reminders to choose the prescribed times yourself.',
      ),
    );
    return;
  }
  final interval = intervalHours(prescribedTiming);
  final usesAnchor =
      interval != null ||
      count == 4 ||
      (count == 1 && slotDoses(prescribedTiming) == null);
  if (!usesAnchor && !s.mealsConfigured && !await setupMeals(c, s)) return;
  if (!c.mounted) return;
  int? anchor;
  if (usesAnchor) {
    final time = await showTimePicker(
      context: c,
      initialEntryMode: TimePickerEntryMode.dialOnly,
      initialTime: const TimeOfDay(hour: 8, minute: 0),
      helpText: interval != null
          ? 'Choose the prescribed first dose time'
          : 'Choose the confirmed first dose time',
    );
    if (time == null || !c.mounted) return;
    anchor = time.hour * 60 + time.minute;
  }
  final times = proposedTimes(
    m.frequency,
    m.meal,
    s.mealMinutes,
    before: s.beforeMealMinutes,
    after: s.afterMealMinutes,
    first: anchor,
    evenly: count == 4 && interval == null,
  );
  if (times == null || times.toSet().length != count) {
    message(
      c,
      tr('Timing needs confirmation'),
      tr(
        'Meal and interval instructions could not be combined safely. Set a confirmed meal offset or enter the prescribed times in Reminders.',
      ),
    );
    return;
  }
  final today = await s.notification.localDay(s.timezone);
  if (!c.mounted) return;
  final start = DateTime.tryParse(m.courseStart ?? '') ?? today;
  final ongoing = ongoingCourse(m.duration);
  final days = ongoing ? null : courseDays(m.duration, start);
  if (days == null && !ongoing) {
    message(
      c,
      tr('Enter the prescribed duration'),
      tr(
        'Set an explicit duration in days, weeks or months before enabling automatic alarms.',
      ),
    );
    return;
  }
  final end = days == null
      ? null
      : DateTime.utc(start.year, start.month, start.day + days - 1);
  if (end != null && end.isBefore(today)) {
    message(
      c,
      tr('Course has ended'),
      tr('Check the saved start date and duration with your prescription.'),
    );
    return;
  }
  final lastDay = end == null
      ? null
      : (anchor != null && times.any((t) => t < anchor!))
      ? DateTime.utc(end.year, end.month, end.day + 1)
      : end;
  final formatted = times
      .map((x) => TimeOfDay(hour: x ~/ 60, minute: x % 60).format(c))
      .join(' · ');
  final ok = await showDialog<bool>(
    context: c,
    builder: (d) => AlertDialog(
      title: Text(tr('Confirm reminder times')),
      content: Text(
        tr(
          '${m.name}\n$formatted\n${lastDay == null ? 'Ongoing — no end date' : 'Through ${dateKey(lastDay)}'}\n\n'
          '${count == 4 && interval == null ? 'These are proposed around-the-clock times. Use them only if the prescriber confirmed that spacing.\n\n' : ''}'
          'The prescription stays unchanged. Confirm these times follow it.',
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(d, false),
          child: Text(tr('Cancel')),
        ),
        TextButton(
          onPressed: () => Navigator.pop(d, true),
          child: Text(tr('Schedule')),
        ),
      ],
    ),
  );
  if (ok != true || !c.mounted) return;
  final previous = s.reminders.where((r) => r['medicine_id'] == m.id).toList();
  String dayForTime(DateTime day, int minute) => dateKey(
    DateTime.utc(
      day.year,
      day.month,
      day.day + (anchor != null && minute < anchor ? 1 : 0),
    ),
  );
  final mealSlots = sharedMealTimes(s, m);
  final rows = [
    for (final t in times)
      <String, dynamic>{
        'id': identifier(),
        'medicine_id': m.id,
        'hour': t ~/ 60,
        'minute': t % 60,
        'enabled': true,
        'automatic': true,
        if (mealSlots?.entries.where((e) => e.value == t).firstOrNull?.key
            case final slot?)
          'meal_slot': slot,
        'start_date': dayForTime(start, t),
        if (end != null) 'end_date': dayForTime(end, t),
      },
  ];
  if (s.reminders.length - previous.length + rows.length > 400) {
    message(
      c,
      tr('Too many reminder times'),
      tr('Remove unused reminders and try again.'),
    );
    return;
  }
  s.reminders.removeWhere((r) => r['medicine_id'] == m.id);
  s.reminders.addAll(rows);
  try {
    final allowed = await s.applyReminders();
    if (!allowed)
      throw StateError(
        'Enable medication notifications in your device settings.',
      );
    m.courseStart ??= dateKey(start);
    await s.commit();
    if (c.mounted)
      message(
        c,
        tr('Reminders scheduled'),
        tr(
          '${reminderDelivery(s)} Open Med.ai regularly to refresh long courses.',
        ),
      );
  } catch (e) {
    s.reminders.removeWhere((r) => r['medicine_id'] == m.id);
    s.reminders.addAll(previous);
    try {
      await s.applyReminders(prompt: false);
    } catch (_) {}
    if (c.mounted) message(c, tr('Could not schedule'), tr('$e'));
  }
}
