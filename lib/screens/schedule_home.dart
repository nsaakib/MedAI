import '../localization.dart';

import 'package:flutter/material.dart';

import '../design.dart';
import '../models.dart';
import '../services/medicine_schedule.dart';
import '../services/dose_tracking.dart';
import 'today_doses.dart';
import '../services/dose_alarm_bridge.dart';

List<Medicine> medicinesInSection(AppState s, int index) => [
  for (final m in s.medicines)
    if (index == 3 ? m.antibioticGroup : m.verified && _inTime(s, m, index)) m,
];

bool _inTime(AppState s, Medicine m, int index) {
  final day = s.notification.dayNow(s.timezone);
  final courseStart = DateTime.tryParse(m.courseStart ?? '');
  final span = courseStart == null ? null : courseDays(m.duration, courseStart);
  final saved = s.reminders
      .where((r) => r['medicine_id'] == m.id && r['enabled'] == true)
      .toList();
  if (saved.isNotEmpty) {
    return saved.any(
      (r) =>
          activeScheduledDose(r, day) &&
          (r['meal_slot'] ??
                  scheduleSection(
                    (r['hour'] as int) * 60 + (r['minute'] as int),
                  )) ==
              index,
    );
  }
  if (courseStart != null &&
      span != null &&
      (day.isBefore(courseStart) ||
          !day.isBefore(courseStart.add(Duration(days: span)))))
    return false;
  if (isPrn('${m.frequency} ${m.instruction} ${m.meal}')) return false;
  final slots = slotDoses(explicitDose(m.frequency).$2);
  return slots?.length == 3 && slots![index] > 0;
}

class MedicineHomeSections extends StatelessWidget {
  const MedicineHomeSections({super.key});
  static const labels = ['Morning', 'Afternoon', 'Night', 'Antibiotics'];
  static const palettes = [
    [Color(0xffffecae), Color(0xffffb87e)],
    [Color(0xffc4f2f6), Color(0xff97c9ff)],
    [Color(0xff252d67), Color(0xff503d9b)],
    [Color(0xffefe0fe), Color(0xffd7bdff)],
  ];
  static const icons = [
    Icons.wb_sunny_outlined,
    Icons.wb_twilight,
    Icons.nightlight_round,
    Icons.medication_outlined,
  ];

  @override
  Widget build(BuildContext context) {
    final s = Scope.of(context);
    final hasToday = s.reminders.any((r) => r['enabled'] == true);
    const tiles = [
      (
        'Statistics',
        'Pressure, sugar, report trends',
        'health-dashboard',
        Color(0xFFE5EFFF),
        Color(0xFFBFD8FF),
      ),
      (
        'Prices & budget',
        'Work it out before buying',
        'prices',
        Color(0xFFD9F7EB),
        Color(0xFFAEEADD),
      ),
      (
        'Nearby care',
        'Doctors and pharmacies',
        'care',
        Color(0xFFFFEED5),
        Color(0xFFFFD4B7),
      ),
      (
        'Health information',
        'Checked information',
        'knowledge',
        Color(0xFFEDE8FF),
        Color(0xFFD3C3FF),
      ),
      (
        'Care team',
        'News on your requests',
        'cases',
        Color(0xFFE0F4FF),
        Color(0xFFB5E5F5),
      ),
      (
        'Blood donation',
        'Ask for or give blood',
        'blood',
        Color(0xFFFFEEF0),
        Color(0xFFFFC9D0),
      ),
      (
        'Alarm settings',
        'Set your meal times',
        'reminders',
        Color(0xFFF2F5FF),
        Color(0xFFD6DEF7),
      ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const TodayDoseGroups(),
        if (hasToday) const ShowOverAppsNote(),
        if (!hasToday)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: note(
              tr('No medicine times yet. Add a medicine to get alarms.'),
              color: blue,
            ),
          ),
        SizedBox(
          height: 56,
          child: OutlinedButton(
            style: OutlinedButton.styleFrom(
              backgroundColor: const Color(0xFFF5F8FF),
              foregroundColor: const Color(0xFF145AE0),
              side: const BorderSide(color: Color(0xFFCFDBFF), width: 1.5),
              shape: const StadiumBorder(),
            ),
            onPressed: () => go(context, 'today'),
            child: Text(
              tr(hasToday ? 'See all medicines' : 'Add Medicine'),
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
          ),
        ),
        gap(16),
        Material(
          color: const Color(0xFFEEF2FF),
          borderRadius: BorderRadius.circular(22),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => go(context, 'care'),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          tr('See a doctor'),
                          style: const TextStyle(
                            fontSize: 21,
                            fontWeight: FontWeight.w700,
                            color: navy,
                          ),
                        ),
                        Text(
                          tr('Specialists, chamber hours'),
                          style: const TextStyle(fontSize: 16, color: ink2),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    width: 72,
                    height: 72,
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.white,
                    ),
                    child: const Icon(
                      Icons.medical_services_outlined,
                      color: blue,
                      size: 38,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        gap(20),
        Text(
          tr('More in Med.ai'),
          style: const TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w700,
            color: navy,
          ),
        ),
        gap(12),
        LayoutBuilder(
          builder: (c, box) {
            final single =
                box.maxWidth < 300 || MediaQuery.textScalerOf(c).scale(16) > 24;
            return Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                for (final (i, (title, sub, route, bg, line)) in tiles.indexed)
                  SizedBox(
                    // An odd last tile spans the row instead of leaving a gap.
                    width: single || (tiles.length.isOdd && i == tiles.length - 1)
                        ? box.maxWidth
                        : (box.maxWidth - 12) / 2,
                    child: Material(
                      color: bg,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20),
                        side: BorderSide(color: line, width: 1.5),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: () => go(c, route),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(minHeight: 104),
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.end,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const SizedBox(height: 24),
                                Text(
                                  tr(title),
                                  style: const TextStyle(
                                    fontSize: 19,
                                    fontWeight: FontWeight.w700,
                                    height: 1.3,
                                    color: navy,
                                  ),
                                ),
                                Text(
                                  tr(sub),
                                  style: const TextStyle(
                                    fontSize: 15,
                                    color: Color(0xFF33427A),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}

/// Android opens the round alarm while the phone is in use only for apps
/// allowed to "display over other apps". Asks once, on Home, until it is on.
class ShowOverAppsNote extends StatefulWidget {
  const ShowOverAppsNote({super.key});
  @override
  State<ShowOverAppsNote> createState() => _ShowOverAppsNoteState();
}

class _ShowOverAppsNoteState extends State<ShowOverAppsNote>
    with WidgetsBindingObserver {
  bool allowed = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    check();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) check();
  }

  Future<void> check() async {
    final ok = await DoseAlarmBridge.canShowOverApps();
    if (mounted && ok != allowed) setState(() => allowed = ok);
  }

  @override
  Widget build(BuildContext context) {
    if (allowed) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF4E0),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFFFD49A), width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.alarm, color: Color(0xFFB45F06), size: 28),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  tr('Show the alarm while you use the phone'),
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: navy,
                  ),
                ),
              ),
            ],
          ),
          gap(6),
          Text(
            tr(
              'Turn on "Display over other apps" for Med.ai. Then the big Taken button opens even when the screen is on.',
            ),
            style: const TextStyle(fontSize: 16, color: ink2, height: 1.4),
          ),
          gap(10),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: blue,
              minimumSize: const Size.fromHeight(50),
              textStyle: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
              ),
            ),
            onPressed: DoseAlarmBridge.openShowOverApps,
            child: Text(tr('Turn on')),
          ),
        ],
      ),
    );
  }
}
