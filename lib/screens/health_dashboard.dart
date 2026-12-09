import '../localization.dart';

import 'package:flutter/material.dart';

import '../design.dart';
import '../models.dart';
import 'report_chat.dart';
import 'health_live.dart';
import '../services/medicine_schedule.dart';

const _labels = {
  'systolic_bp': 'Systolic blood pressure',
  'diastolic_bp': 'Diastolic blood pressure',
  'glucose': 'Blood glucose',
  'heart_rate': 'Heart rate',
  'weight': 'Weight',
};

String healthLabel(String key) => _labels[key] ?? key.replaceAll('_', ' ');

class StudioSurface extends StatelessWidget {
  const StudioSurface({
    super.key,
    required this.child,
    this.radius = 20,
    this.padding = const EdgeInsets.all(15),
    this.color = Colors.white,
  });
  final Widget child;
  final double radius;
  final EdgeInsets padding;
  final Color color;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(radius),
      boxShadow: const [
        BoxShadow(
          color: Color(0x17122d70),
          blurRadius: 18,
          offset: Offset(0, 5),
        ),
      ],
    ),
    child: Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(radius),
      child: Padding(padding: padding, child: child),
    ),
  );
}

class HealthDashboard extends StatefulWidget {
  const HealthDashboard({super.key});

  @override
  State<HealthDashboard> createState() => _HealthDashboardState();
}

class _HealthDashboardState extends State<HealthDashboard> {
  String? account, error;
  bool loaded = false, busy = false, loading = false;
  Map<String, dynamic>? stats;
  int generation = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final state = Scope.of(context);
    if (!loaded || account != state.userId) {
      final epoch = ++generation;
      loaded = true;
      account = state.userId;
      stats = null;
      error = null;
      busy = false;
      loading = false;
      if (account != null) refresh(state, epoch);
    }
  }

  List<Map<String, dynamic>> rows(dynamic value) => (value as List? ?? const [])
      .map((r) => Map<String, dynamic>.from(r as Map))
      .toList();

  Future<void> refresh(AppState state, int epoch) async {
    if (loading || account == null) return;
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final data = await state.api.request('GET', '/statistics');
      if (mounted && generation == epoch)
        setState(() => stats = Map<String, dynamic>.from(data as Map));
    } catch (e) {
      if (mounted && generation == epoch) setState(() => error = e.toString());
    } finally {
      if (mounted && generation == epoch) setState(() => loading = false);
    }
  }

  Future<void> updateReport(
    AppState state,
    String id,
    String action, [
    Object? body,
  ]) async {
    if (busy || loading || account == null) return;
    final epoch = generation;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await state.api.request('POST', '/statistics/reports/$id/$action', body);
      if (mounted && generation == epoch) await refresh(state, epoch);
    } catch (e) {
      if (mounted && generation == epoch) setState(() => error = e.toString());
    } finally {
      if (mounted && generation == epoch) setState(() => busy = false);
    }
  }

  Future<void> addValue(AppState state, String id) async {
    final tests = rows(stats?['supported']);
    if (tests.isEmpty) return;
    final epoch = generation;
    var metric = tests.first;
    var unit = (metric['units'] as List).first as String;
    var value = '';
    final valueForm = GlobalKey<FormState>();
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, redraw) => AlertDialog(
          title: Text(tr('Enter value from report')),
          content: Form(
            key: valueForm,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    tr(
                      'Copy the exact number and unit from the original lab report.',
                    ),
                  ),
                  DropdownButton<String>(
                    value: metric['metric'] as String,
                    isExpanded: true,
                    items: [
                      for (final t in tests)
                        DropdownMenuItem(
                          value: t['metric'] as String,
                          child: Text(tr('${t['name']}')),
                        ),
                    ],
                    onChanged: (key) => redraw(() {
                      metric = tests.firstWhere((t) => t['metric'] == key);
                      unit = (metric['units'] as List).first as String;
                    }),
                  ),
                  DropdownButton<String>(
                    value: unit,
                    isExpanded: true,
                    items: [
                      for (final u in (metric['units'] as List).cast<String>())
                        DropdownMenuItem(value: u, child: Text(tr(u))),
                    ],
                    onChanged: (u) {
                      if (u != null) redraw(() => unit = u);
                    },
                  ),
                  TextFormField(
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: InputDecoration(
                      labelText: tr('Result value'),
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                    ),
                    onChanged: (v) => value = v.trim(),
                    validator: (_) {
                      final number = double.tryParse(value);
                      return tr(
                        number == null || !number.isFinite || number < 0
                            ? 'Enter the result as a number.'
                            : null,
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c),
              child: Text(tr('Cancel')),
            ),
            FilledButton(
              onPressed: () {
                if (valueForm.currentState?.validate() != true) return;
                Navigator.pop(c, {
                  'metric': metric['metric'],
                  'unit': unit,
                  'value': double.parse(value),
                });
              },
              child: Text(tr('Save value')),
            ),
          ],
        ),
      ),
    );
    if (mounted && generation == epoch && result != null)
      await updateReport(state, id, 'value', result);
  }

  @override
  Widget build(BuildContext context) {
    final state = Scope.of(context);
    final readings = state.vitals.where((r) => r['value'] is num).toList()
      ..sort((a, b) => '${a['measured_at']}'.compareTo('${b['measured_at']}'));
    final kinds = {..._labels.keys, ...readings.map((r) => '${r['kind']}')};
    final reports = state.documents
        .where((d) => d['kind'] == 'Lab Report')
        .toList();
    for (final report in rows(stats?['reports'])) {
      if (!reports.any((d) => d['id'] == report['document_id'])) {
        reports.add({
          ...report,
          'id': report['document_id'],
          'report_title': report['title'],
          'report_date': report['date'],
          'uploaded': true,
          'statistics_stub': true,
        });
      }
    }
    reports..sort(
      (a, b) => '${b['report_date'] ?? b['created']}'.compareTo(
        '${a['report_date'] ?? a['created']}',
      ),
    );
    return AppFrame(
      back: true,
      title: tr('Statistics'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const MeasureCard(),
          for (final kind in kinds.where((k) => !_labels.containsKey(k))) ...[
            _reading(kind, readings.where((r) => r['kind'] == kind).toList()),
            gap(12),
          ],
          gap(6),
          Text(
            tr('Lab report trends'),
            style: const TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w700,
              color: navy,
            ),
          ),
          gap(14),
          if (loading) const LinearProgressIndicator(),
          if (!loading && rows(stats?['series']).isEmpty)
            note(
              tr(
                reports.isEmpty
                    ? 'Uploaded lab reports will appear here.'
                    : 'No chartable values from synced report text yet. Upload a clear lab report and refresh.',
              ),
              color: blue,
            ),
          for (final series in rows(stats?['series']))
            _trendRow(series, reports),
          if (error != null) note(tr(error!), color: const Color(0xFFD9363E)),
        ],
      ),
    );
  }

  /// One lab value: its name, how it moved, and the latest value. Tapping
  /// opens questions about the report it came from.
  Widget _trendRow(
    Map<String, dynamic> series,
    List<Map<String, dynamic>> reports,
  ) {
    final points =
        rows(series['points']).where((p) => p['value'] is num).toList()..sort(
          (a, b) => '${a['date'] ?? ''}'.compareTo('${b['date'] ?? ''}'),
        );
    if (points.isEmpty) return const SizedBox.shrink();
    final last = points.last;
    final unit = '${series['unit'] ?? ''}'.trim();
    String value(Map<String, dynamic> p) => digits('${p['value']}');
    final trend = points.length >= 2
        ? tr('Earlier {value} → now {value}')
              .replaceFirst('{value}', value(points[points.length - 2]))
              .replaceFirst('{value}', value(last))
        : tr('{value} · only one report').replaceFirst(
            '{value}',
            last['date'] == null ? tr('Undated') : digits('${last['date']}'),
          );
    final id = last['document_id'] as String?;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: const Color(0xFFF5F8FF),
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: id == null
              ? null
              : () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => ReportChat(documentId: id),
                  ),
                ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        tr('${series['name']}'),
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: navy,
                        ),
                      ),
                      Text(
                        trend,
                        style: const TextStyle(fontSize: 15, color: ink2),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  '${value(last)}${unit.isEmpty ? '' : ' $unit'}',
                  style: const TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w700,
                    color: navy,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _reading(String kind, List<Map<String, dynamic>> rows) {
    final last = rows.isEmpty ? null : rows.last;
    final unit = last?['unit'];
    final series = rows.reversed
        .where((r) => r['unit'] == unit)
        .take(12)
        .toList()
        .reversed
        .toList();
    return StudioSurface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            tr(healthLabel(kind)),
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
          gap(7),
          if (last == null)
            Text(tr('No readings recorded'))
          else ...[
            Text(
              tr('${last['value']} ${unit ?? ''}'),
              style: const TextStyle(
                fontSize: 24,
                color: navy,
                fontWeight: FontWeight.w800,
              ),
            ),
            small(
              tr('Recorded ${last['measured_at']} · ${rows.length} readings'),
            ),
          ],
          if (series.length >= 2) ...[
            gap(8),
            SizedBox(
              width: double.infinity,
              height: 70,
              child: CustomPaint(
                painter: ReadingChart(
                  series.map((r) => (r['value'] as num).toDouble()).toList(),
                ),
              ),
            ),
            small(
              tr(
                'Most recent ${series.length} readings in the same unit, in date order.',
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Readings by type, as designed: tabs, the latest value large, the last
/// seven readings as a line, and today's reading entered right here.
class MeasureCard extends StatefulWidget {
  const MeasureCard({super.key});
  @override
  State<MeasureCard> createState() => _MeasureCardState();
}

class _MeasureCardState extends State<MeasureCard> {
  static const tabs = [
    ('bp', 'Pressure', 'mmHg'),
    ('glucose', 'Sugar', 'mg/dL'),
    ('weight', 'Weight', 'kg'),
    ('heart_rate', 'Pulse', 'bpm'),
  ];
  String tab = 'bp';
  bool adding = false, saving = false;
  final first = TextEditingController(), second = TextEditingController();
  String? problem;

  @override
  void dispose() {
    first.dispose();
    second.dispose();
    super.dispose();
  }

  List<Map<String, dynamic>> _of(AppState s, String kind) =>
      s.vitals.where((r) => r['kind'] == kind && r['value'] is num).toList()
        ..sort(
          (a, b) => '${a['measured_at']}'.compareTo('${b['measured_at']}'),
        );

  String _num(num v) => digits(v == v.roundToDouble() ? v.toInt() : v);

  String _ago(String? iso) {
    final t = DateTime.tryParse(iso ?? '')?.toLocal();
    if (t == null) return '';
    final days = DateTime.now().difference(t).inDays;
    return tr(
      days == 0
          ? 'Today'
          : days == 1
          ? 'Yesterday'
          : '{value} days ago',
    ).replaceAll('{value}', digits(days));
  }

  Future<void> _save(AppState s) async {
    final a = double.tryParse(rxText(first.text).trim());
    final b = double.tryParse(rxText(second.text).trim());
    bool okValue(double? n) => n != null && n.isFinite && n > 0 && n <= 10000;
    if (!okValue(a) || (tab == 'bp' && !okValue(b))) {
      setState(() => problem = tr('Enter a positive measurement up to 10000'));
      return;
    }
    final now = DateTime.now().toUtc().toIso8601String();
    final unit = tabs.firstWhere((t) => t.$1 == tab).$3;
    final rows = [
      for (final (kind, value)
          in tab == 'bp'
              ? [('systolic_bp', a!), ('diastolic_bp', b!)]
              : [(tab, a!)])
        {
          'id': identifier(),
          'kind': kind,
          'value': value,
          'unit': unit,
          'measured_at': now,
          'source': 'manual',
        },
    ];
    setState(() {
      saving = true;
      problem = null;
    });
    s.vitals.addAll(rows);
    try {
      await s.commit();
      first.clear();
      second.clear();
      if (mounted) setState(() => adding = false);
    } catch (e) {
      s.vitals.removeWhere(rows.contains);
      if (mounted) setState(() => problem = tr('Could not save'));
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = Scope.of(context);
    final main = _of(s, tab == 'bp' ? 'systolic_bp' : tab);
    final low = tab == 'bp'
        ? _of(s, 'diastolic_bp')
        : const <Map<String, dynamic>>[];
    final last = main.isEmpty ? null : main.last;
    final unit = tabs.firstWhere((t) => t.$1 == tab).$3;
    final value = last == null
        ? null
        : tab == 'bp' && low.isNotEmpty
        ? '${_num(last['value'] as num)}/${_num(low.last['value'] as num)}'
        : _num(last['value'] as num);
    final series = main.reversed
        .take(7)
        .toList()
        .reversed
        .map((r) => (r['value'] as num).toDouble())
        .toList();
    Widget gradientButton(
      String text,
      VoidCallback? onTap, {
      double height = 60,
    }) => DecoratedBox(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF285BFF), Color(0xFF12B4F9)],
        ),
        borderRadius: BorderRadius.circular(height / 2),
      ),
      child: TextButton(
        style: TextButton.styleFrom(
          foregroundColor: Colors.white,
          minimumSize: Size.fromHeight(height),
          shape: const StadiumBorder(),
        ),
        onPressed: onTap,
        child: Text(
          text,
          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
        ),
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              for (final (i, (id, label, _)) in tabs.indexed) ...[
                if (i > 0) const SizedBox(width: 6),
                Expanded(
                  child: Material(
                    color: tab == id ? navy : Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                      side: tab == id
                          ? BorderSide.none
                          : const BorderSide(
                              color: Color(0xFFCFDBFF),
                              width: 1.5,
                            ),
                    ),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(16),
                      onTap: () => setState(() {
                        tab = id;
                        adding = false;
                        problem = null;
                      }),
                      child: SizedBox(
                        height: 50,
                        child: Center(
                          child: Text(
                            tr(label),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: tab == id ? Colors.white : navy,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
          gap(14),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: const Color(0xFFE6EDFF), width: 1.5),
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
                if (value == null)
                  Text(
                    tr('No readings recorded'),
                    style: const TextStyle(fontSize: 17, color: ink2),
                  )
                else ...[
                  Text(
                    '${tr('Latest')} · ${_ago(last!['measured_at'] as String?)}',
                    style: const TextStyle(fontSize: 16, color: ink2),
                  ),
                  Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: value,
                          style: const TextStyle(
                            fontSize: 44,
                            fontWeight: FontWeight.w700,
                            color: navy,
                            height: 1.1,
                          ),
                        ),
                        TextSpan(
                          text: '  ${tr(unit)}',
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w600,
                            color: navy,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                if (series.length >= 2) ...[
                  gap(8),
                  SizedBox(
                    height: 120,
                    width: double.infinity,
                    child: CustomPaint(painter: ReadingChart(series)),
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        tr(
                          'Last {value} readings',
                        ).replaceAll('{value}', digits(series.length)),
                        style: const TextStyle(fontSize: 14, color: ink2),
                      ),
                      Text(
                        tr('Latest'),
                        style: const TextStyle(fontSize: 14, color: ink2),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          gap(14),
          if (!adding)
            gradientButton(
              tr("+ Enter today's reading"),
              () => setState(() => adding = true),
            )
          else
            Container(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
              decoration: BoxDecoration(
                color: const Color(0xFFF5F8FF),
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: const Color(0xFFCFDBFF), width: 1.5),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: first,
                          autofocus: true,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          style: const TextStyle(fontSize: 22),
                          decoration: InputDecoration(
                            labelText: tr(
                              tab == 'bp'
                                  ? 'Upper (systolic)'
                                  : 'New reading ({value})',
                            ).replaceAll('{value}', tr(unit)),
                          ),
                        ),
                      ),
                      if (tab == 'bp') ...[
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextField(
                            controller: second,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            style: const TextStyle(fontSize: 22),
                            decoration: InputDecoration(
                              labelText: tr('Lower (diastolic)'),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  if (problem != null) ...[
                    gap(6),
                    Text(
                      problem!,
                      style: const TextStyle(color: danger, fontSize: 15),
                    ),
                  ],
                  gap(10),
                  gradientButton(
                    tr('Save'),
                    saving ? null : () => _save(s),
                    height: 56,
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
