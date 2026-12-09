import 'package:flutter/material.dart';

import '../design.dart';
import '../localization.dart';
import '../models.dart';
import '../services/dose_groups.dart';
import '../services/dose_tracking.dart';
import 'documents_live.dart';
import 'workspace.dart';

/// History: this week's doses as bars, then each day's events, newest first.
/// Everything here comes from records the app already keeps: dose logs,
/// reminders, readings and documents.
class HistoryLive extends StatelessWidget {
  const HistoryLive({super.key, required this.onCancelQueued});
  final Future<void> Function(BuildContext, String) onCancelQueued;

  @override
  Widget build(BuildContext c) {
    final s = Scope.of(c);
    final today = s.notification.dayNow(s.timezone);
    final now = s.notification.minuteNow(s.timezone);
    final names = {for (final m in s.medicines) m.id: m.name};
    final verified = {
      for (final m in s.medicines)
        if (m.verified) m.id,
    };
    final takenKeys = {for (final d in s.doses) d['scheduled_key']};

    // Due reminders of one day (today only up to now).
    List<Map<String, dynamic>> due(DateTime day) => [
      for (final r in s.reminders)
        if (verified.contains(r['medicine_id']) &&
            activeScheduledDose(r, day) &&
            (day != today ||
                (r['hour'] as int) * 60 + (r['minute'] as int) <= now))
          r,
    ];

    final week = [
      for (var i = 6; i >= 0; i--) today.subtract(Duration(days: i)),
    ];
    final bars = [
      for (final day in week)
        (
          day: day,
          due: due(day).length,
          taken: due(day)
              .where(
                (r) => takenKeys.contains(
                  scheduledDoseKey(r['id'] as String, day),
                ),
              )
              .length,
        ),
    ];
    final dueAll = bars.fold<int>(0, (a, b) => a + b.due);
    final takenAll = bars.fold<int>(0, (a, b) => a + b.taken);

    // Events by day.
    final events = <DateTime, List<_Event>>{};
    void add(DateTime day, _Event e) => (events[day] ??= []).add(e);
    for (final day in week) {
      final groups = groupDoses<int>([
        for (final r in due(day))
          (row: r, at: (r['hour'] as int) * 60 + (r['minute'] as int)),
      ], timeKey: (m) => '$m');
      for (final g in groups) {
        final done = g.rows
            .where(
              (r) =>
                  takenKeys.contains(scheduledDoseKey(r['id'] as String, day)),
            )
            .toList();
        final missed = g.rows.where((r) => !done.contains(r)).toList();
        final clock = doseClock(g.at ~/ 60, g.at % 60, bangla: bangla);
        if (done.isNotEmpty) {
          add(
            day,
            _Event(
              g.at,
              tr('{value} · Taken').replaceAll('{value}', clock),
              done.map((r) => names[r['medicine_id']] ?? '').join(', '),
              ok,
            ),
          );
        }
        if (missed.isNotEmpty) {
          add(
            day,
            _Event(
              g.at,
              tr('{value} · Missed').replaceAll('{value}', clock),
              missed.map((r) => names[r['medicine_id']] ?? '').join(', '),
              const Color(0xFFD9363E),
            ),
          );
        }
      }
    }
    DateTime? localDay(String? iso) {
      final t = DateTime.tryParse(iso ?? '')?.toLocal();
      return t == null ? null : DateTime.utc(t.year, t.month, t.day);
    }

    for (final v in s.vitals) {
      final day = localDay(v['measured_at'] as String?);
      if (day == null) continue;
      final t = DateTime.parse(v['measured_at'] as String).toLocal();
      add(
        day,
        _Event(
          t.hour * 60 + t.minute,
          tr('Reading saved'),
          '${tr(v['kind'] as String? ?? '')} · ${digits(v['value'] ?? '')} ${v['unit'] ?? ''}',
          blue,
        ),
      );
    }
    for (final d in s.documents) {
      final created = d['created'];
      if (created is! int) continue;
      final t = DateTime.fromMillisecondsSinceEpoch(created * 1000).toLocal();
      add(
        DateTime.utc(t.year, t.month, t.day),
        _Event(
          t.hour * 60 + t.minute,
          tr(
            d['uploaded'] == true
                ? 'Document added'
                : 'Document waiting to upload',
          ),
          tr(
            d['report_title'] as String? ?? d['kind'] as String? ?? 'Document',
          ),
          purple,
          open: () => Navigator.push(
            c,
            MaterialPageRoute<void>(
              builder: (_) => DocumentViewer(id: d['id'] as String),
            ),
          ),
          cancel: d['uploaded'] == true || s.syncing
              ? null
              : () => onCancelQueued(c, d['id'] as String),
        ),
      );
    }
    final days = events.keys.toList()..sort((a, b) => b.compareTo(a));

    String dayName(DateTime d) {
      if (d == today) return tr('Today');
      if (d == today.subtract(const Duration(days: 1))) return tr('Yesterday');
      return MaterialLocalizations.of(c).formatMediumDate(d);
    }

    return AppFrame(
      title: tr('History'),
      tab: 3,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (s.syncing || s.conflict || s.error != null) const SyncStatus(),
          Container(
            margin: const EdgeInsets.only(bottom: 16),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: border, width: 1.5),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x0F2060FF),
                  blurRadius: 14,
                  offset: Offset(0, 4),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  children: [
                    Text(
                      tr('This week'),
                      style: const TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w700,
                        color: navy,
                      ),
                    ),
                    if (dueAll > 0)
                      Text(
                        tr('{value} / {value} times taken')
                            .replaceFirst('{value}', digits(takenAll))
                            .replaceFirst('{value}', digits(dueAll)),
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                          color: ok,
                        ),
                      ),
                  ],
                ),
                gap(12),
                SizedBox(
                  height: 110,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      for (final (i, b) in bars.indexed) ...[
                        if (i > 0) const SizedBox(width: 6),
                        Expanded(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              Container(
                                height: b.due == 0
                                    ? 6
                                    : 8 + 64 * b.taken / b.due,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(8),
                                  color: b.due == 0
                                      ? border
                                      : b.taken < b.due
                                      ? const Color(0xFFD9363E)
                                      : null,
                                  gradient: b.due > 0 && b.taken >= b.due
                                      ? const LinearGradient(
                                          begin: Alignment.topCenter,
                                          end: Alignment.bottomCenter,
                                          colors: [
                                            Color(0xFF12B4F9),
                                            Color(0xFF285BFF),
                                          ],
                                        )
                                      : null,
                                ),
                              ),
                              gap(4),
                              Text(
                                b.day == today
                                    ? tr('Today')
                                    : MaterialLocalizations.of(
                                        c,
                                      ).narrowWeekdays[b.day.weekday % 7],
                                maxLines: 1,
                                overflow: TextOverflow.fade,
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: navy,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                gap(8),
                Text(
                  tr('Full bar = all medicines taken. Red = some were missed.'),
                  style: const TextStyle(fontSize: 15, color: ink2),
                ),
              ],
            ),
          ),
          if (days.isEmpty)
            note(
              tr('Your taken doses, readings and documents will appear here.'),
              color: blue,
            ),
          for (final day in days) ...[
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                dayName(day),
                style: const TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w700,
                  color: navy,
                ),
              ),
            ),
            for (final e in events[day]!..sort((a, b) => b.at.compareTo(a.at)))
              Container(
                margin: const EdgeInsets.only(bottom: 8),
                decoration: BoxDecoration(
                  color: soft,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: InkWell(
                  borderRadius: BorderRadius.circular(18),
                  onTap: e.open,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 14,
                          height: 14,
                          decoration: BoxDecoration(
                            color: e.color,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                e.title,
                                style: const TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w700,
                                  color: navy,
                                ),
                              ),
                              if (e.sub.trim().isNotEmpty)
                                Text(
                                  e.sub,
                                  style: const TextStyle(
                                    fontSize: 15,
                                    color: ink2,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        if (e.cancel != null)
                          IconButton(
                            tooltip: tr('Cancel queued upload'),
                            onPressed: e.cancel,
                            icon: const Icon(Icons.close, color: ink2),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            gap(8),
          ],
        ],
      ),
    );
  }
}

class _Event {
  _Event(this.at, this.title, this.sub, this.color, {this.open, this.cancel});
  final int at;
  final String title, sub;
  final Color color;
  final VoidCallback? open, cancel;
}
