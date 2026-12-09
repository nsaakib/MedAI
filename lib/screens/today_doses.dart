import 'package:flutter/material.dart';

import '../design.dart';
import '../localization.dart';
import '../models.dart';
import '../services/dose_groups.dart';
import '../services/dose_tracking.dart';

/// Today's medicines on the home screen, one card per alarm time, the same
/// groups the alarm rings for. One tap marks the whole group as taken.
class TodayDoseGroups extends StatelessWidget {
  const TodayDoseGroups({super.key});

  @override
  Widget build(BuildContext context) {
    final s = Scope.of(context);
    final day = s.notification.dayNow(s.timezone);
    final now = s.notification.minuteNow(s.timezone);
    final verified = {
      for (final m in s.medicines)
        if (m.verified) m.id: m,
    };
    final groups = groupDoses<int>([
      for (final r in s.reminders)
        if (verified.containsKey(r['medicine_id']) &&
            activeScheduledDose(r, day))
          (row: r, at: (r['hour'] as int) * 60 + (r['minute'] as int)),
    ], timeKey: (m) => '$m');
    if (groups.isEmpty) return const SizedBox.shrink();
    final taken = {for (final d in s.doses) d['scheduled_key']};
    bool done(Map<String, dynamic> r) =>
        taken.contains(scheduledDoseKey(r['id'] as String, day));
    final next = groups
        .where((g) => g.at >= now && !g.rows.every(done))
        .firstOrNull;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (next != null) _NextAlarm(group: next, medicines: verified),
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Text(
                  tr("Today's medicines"),
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                    color: navy,
                  ),
                ),
              ),
              Text(
                tr('{value}/{value} taken')
                    .replaceFirst(
                      '{value}',
                      digits(groups.where((g) => g.rows.every(done)).length),
                    )
                    .replaceFirst('{value}', digits(groups.length)),
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF0A7A5C),
                ),
              ),
            ],
          ),
        ),
        for (final g in groups)
          _SlotRow(group: g, medicines: verified, day: day, done: done),
      ],
    );
  }
}

String _slot(DoseGroup<int> g, Map<String, Medicine> medicines) =>
    doseSlotLabel(g.at, [
      for (final r in g.rows)
        doseMealDirection(medicines[r['medicine_id']]?.meal),
    ], bangla: bangla);

String _clock(int minute) =>
    doseClock(minute ~/ 60, minute % 60, bangla: bangla);

/// The blue card: when the next alarm rings and how many medicines it covers.
class _NextAlarm extends StatelessWidget {
  const _NextAlarm({required this.group, required this.medicines});
  final DoseGroup<int> group;
  final Map<String, Medicine> medicines;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 16),
    padding: const EdgeInsets.all(18),
    decoration: BoxDecoration(
      gradient: const LinearGradient(
        colors: [Color(0xFF285BFF), Color(0xFF12B4F9)],
      ),
      borderRadius: BorderRadius.circular(24),
      boxShadow: const [
        BoxShadow(
          color: Color(0x472460F0),
          blurRadius: 22,
          offset: Offset(0, 10),
        ),
      ],
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          tr('Next alarm'),
          style: const TextStyle(
            color: Colors.white,
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
        ),
        gap(4),
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.end,
          spacing: 10,
          children: [
            Text(
              _clock(group.at),
              style: const TextStyle(
                color: Colors.white,
                fontSize: 44,
                fontWeight: FontWeight.w700,
                height: 1.05,
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(
                _slot(group, medicines),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 19,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
        gap(4),
        Text(
          tr(
            group.rows.length == 1
                ? '{value} medicine'
                : '{value} medicines — one alarm rings once',
          ).replaceAll('{value}', digits(group.rows.length)),
          style: const TextStyle(color: Colors.white, fontSize: 17),
        ),
      ],
    ),
  );
}

/// One row per alarm time. Tapping the circle marks every medicine of that
/// time as taken, the same as "Taken" on the alarm screen.
class _SlotRow extends StatefulWidget {
  const _SlotRow({
    required this.group,
    required this.medicines,
    required this.day,
    required this.done,
  });
  final DoseGroup<int> group;
  final Map<String, Medicine> medicines;
  final DateTime day;
  final bool Function(Map<String, dynamic>) done;

  @override
  State<_SlotRow> createState() => _SlotRowState();
}

class _SlotRowState extends State<_SlotRow> {
  bool busy = false;

  @override
  Widget build(BuildContext context) {
    final g = widget.group;
    final all = g.rows.every(widget.done);
    final names = g.rows
        .map((r) => widget.medicines[r['medicine_id']]?.name ?? '')
        .where((x) => x.trim().isNotEmpty)
        .join(', ');
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Semantics(
        button: !all,
        checked: all,
        label: all ? tr('All taken') : tr('Mark all taken'),
        child: Material(
          color: all ? const Color(0xFFE9FAF4) : Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(
              color: all ? const Color(0xFFAEEADD) : const Color(0xFFE6EDFF),
              width: 1.5,
            ),
          ),
          shadowColor: const Color(0x0F2060FF),
          elevation: 2,
          child: InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: all || busy ? null : _take,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 72),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                child: Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: all ? const Color(0xFF0A7A5C) : null,
                        border: all ? null : Border.all(color: blue, width: 3),
                      ),
                      child: busy
                          ? const Padding(
                              padding: EdgeInsets.all(8),
                              child: CircularProgressIndicator(strokeWidth: 3),
                            )
                          : all
                          ? const Icon(
                              Icons.check,
                              color: Colors.white,
                              size: 26,
                            )
                          : null,
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${_clock(g.at)} · ${_slot(g, widget.medicines)}',
                            style: const TextStyle(
                              fontSize: 19,
                              fontWeight: FontWeight.w700,
                              color: navy,
                            ),
                          ),
                          if (names.isNotEmpty)
                            Text(
                              names,
                              style: const TextStyle(fontSize: 16, color: ink2),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _take() async {
    final s = Scope.of(context);
    setState(() => busy = true);
    try {
      await s.takeDoses(widget.group.ids, widget.day);
    } catch (_) {
      if (mounted) {
        message(
          context,
          tr('Could not save'),
          tr('Check available storage and try again.'),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }
}
