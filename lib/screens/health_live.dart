import '../localization.dart';

import 'package:flutter/material.dart';

import '../design.dart';
import '../models.dart';
import 'workspace.dart';

class HealthLive extends StatefulWidget {
  const HealthLive({super.key});
  @override
  State<HealthLive> createState() => _HealthLiveState();
}

/// When a reading was taken, in the phone's local time: "08/12/2026 · 9:05 PM".
String readingTime(Object? iso) {
  final when = DateTime.tryParse('${iso ?? ''}')?.toLocal();
  if (when == null) return '${iso ?? ''}';
  String two(int n) => n.toString().padLeft(2, '0');
  final h = when.hour, hour = h % 12 == 0 ? 12 : h % 12;
  final clock = '$hour:${two(when.minute)}';
  final date = '${two(when.day)}/${two(when.month)}/${when.year}';
  if (!bangla) return '$date · $clock ${h < 12 ? 'AM' : 'PM'}';
  // Bangla speakers name the part of the day instead of AM/PM.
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
  return digits('$date · $part $clock');
}

String _value(Object? v) {
  final n = v is num ? v : num.tryParse('$v');
  if (n == null) return '$v';
  return digits(n == n.roundToDouble() ? n.toInt() : n);
}

class _HealthLiveState extends State<HealthLive> {
  String kind = 'heart_rate';
  static const labels = {
    'heart_rate': 'Heart rate',
    'systolic_bp': 'Systolic blood pressure',
    'diastolic_bp': 'Diastolic blood pressure',
    'glucose': 'Glucose',
    'weight': 'Weight',
  };
  static const units = {
    'heart_rate': 'bpm',
    'systolic_bp': 'mmHg',
    'diastolic_bp': 'mmHg',
    'glucose': 'mg/dL',
    'weight': 'kg',
  };
  static const icons = {
    'heart_rate': Icons.favorite_border,
    'systolic_bp': Icons.speed,
    'diastolic_bp': Icons.speed,
    'glucose': Icons.water_drop_outlined,
    'weight': Icons.monitor_weight_outlined,
  };
  @override
  Widget build(BuildContext c) {
    final s = Scope.of(c);
    final readings = s.vitals.where((v) => v['kind'] == kind).toList()
      ..sort(
        (a, b) => (a['measured_at'] as String).compareTo(b['measured_at']),
      );
    final last = readings.isEmpty ? null : readings.last;
    return AppFrame(
      back: true,
      title: tr('My Health Overview'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SyncStatus(),
          BigChoices<String>(
            label: 'Measurement type',
            value: kind,
            options: [for (final e in labels.entries) (e.key, e.value)],
            onChanged: (v) => setState(() => kind = v),
          ),
          Container(
            margin: const EdgeInsets.only(bottom: 14),
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: const Color(0xFFEEF4FF),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: const Color(0xFFCFDBFF), width: 1.5),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Bubble(icons[kind]!, size: 50),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        tr(labels[kind]!),
                        style: const TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.w700,
                          color: navy,
                        ),
                      ),
                    ),
                  ],
                ),
                gap(14),
                if (last == null)
                  Text(
                    tr('No readings yet'),
                    style: const TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                      color: navy,
                    ),
                  )
                else
                  Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(text: _value(last['value'])),
                        TextSpan(
                          text: '  ${tr(last['unit'] as String)}',
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                            color: ink2,
                          ),
                        ),
                      ],
                    ),
                    style: const TextStyle(
                      fontSize: 40,
                      fontWeight: FontWeight.w800,
                      color: navy,
                    ),
                  ),
                gap(6),
                Text(
                  last == null
                      ? tr('Add your first measurement below.')
                      : tr('Last recorded {value}').replaceAll(
                          '{value}',
                          readingTime(last['measured_at']),
                        ),
                  style: const TextStyle(fontSize: 16, color: ink2),
                ),
                if (readings.length >= 2) ...[
                  gap(16),
                  SizedBox(
                    height: 160,
                    child: CustomPaint(
                      painter: ReadingChart(
                        readings
                            .map((v) => (v['value'] as num).toDouble())
                            .toList(),
                      ),
                      size: const Size(double.infinity, 160),
                    ),
                  ),
                  small(
                    'Trend shows only your entered measurements, spaced by entry order.',
                  ),
                ],
              ],
            ),
          ),
          ActionButton(
            tr('Add Manual Reading'),
            icon: Icons.add,
            onTap: () => add(c),
          ),
          gap(14),
          if (readings.isNotEmpty) Heading(tr('Recorded Measurements')),
          for (final v in readings.reversed.take(30))
            Tile(
              padding: 14,
              child: Row(
                children: [
                  Bubble(icons[kind]!),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${_value(v['value'])} ${tr(v['unit'] as String)}',
                          style: const TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.w700,
                            color: navy,
                          ),
                        ),
                        Text(
                          readingTime(v['measured_at']),
                          style: const TextStyle(fontSize: 15, color: ink2),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          gap(6),
          rowTile(
            Icons.people_outline,
            tr('Ask Your Care Team'),
            tr('Share your readings in a review request.'),
            () => go(c, 'handoff'),
          ),
          small(
            'These records do not provide automated diagnosis or emergency monitoring.',
          ),
        ],
      ),
    );
  }

  void add(BuildContext c) {
    final s = Scope.of(c);
    final form = GlobalKey<FormState>();
    String value = '';
    showDialog<void>(
      context: c,
      builder: (d) => AlertDialog(
        title: Text(tr('Add ${labels[kind]}')),
        content: Form(
          key: form,
          child: TextFormField(
            autofocus: true,
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: tr('Value (${units[kind]})'),
            ),
            onSaved: (v) => value = v!,
            validator: (v) {
              final n = double.tryParse(v ?? '');
              return tr(
                n == null || !n.isFinite || n <= 0 || n > 10000
                    ? 'Enter a positive measurement up to 10000'
                    : null,
              );
            },
          ),
        ),
        actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        actions: [
          Row(
            children: [
              Expanded(
                child: SoftButton('Cancel', onTap: () => Navigator.pop(d)),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: ActionButton(
                    'Save',
                    icon: null,
                    onTap: () async {
                      if (!form.currentState!.validate()) return;
                      form.currentState!.save();
                      s.vitals.add({
                        'id': identifier(),
                        'kind': kind,
                        'value': double.parse(value),
                        'unit': units[kind],
                        'measured_at': DateTime.now().toUtc().toIso8601String(),
                        'source': 'manual',
                      });
                      try {
                        await s.commit();
                        if (d.mounted) Navigator.pop(d);
                      } catch (e) {
                        if (d.mounted)
                          message(d, tr('Could not save'), tr(e.toString()));
                      }
                    },
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class ReadingChart extends CustomPainter {
  ReadingChart(this.values);
  final List<double> values;
  @override
  void paint(Canvas c, Size s) {
    final max = values.reduce((a, b) => a > b ? a : b),
        min = values.reduce((a, b) => a < b ? a : b);
    final span = (max - min).abs() < 1 ? 1.0 : max - min;
    final p = Path();
    for (int i = 0; i < values.length; i++) {
      final x = 8 + i * (s.width - 16) / (values.length - 1);
      final y = 12 + (1 - (values[i] - min) / span) * (s.height - 24);
      if (i == 0) {
        p.moveTo(x, y);
      } else {
        p.lineTo(x, y);
      }
      c.drawCircle(Offset(x, y), 3, Paint()..color = blue);
    }
    c.drawPath(
      p,
      Paint()
        ..color = blue
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
  }

  @override
  bool shouldRepaint(covariant ReadingChart oldDelegate) =>
      oldDelegate.values != values;
}
