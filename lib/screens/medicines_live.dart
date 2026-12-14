import '../localization.dart';
import 'purchase_flow.dart';

import 'dart:async';

import 'package:timezone/timezone.dart' as tz;

import 'package:flutter/material.dart';

import '../design.dart';
import '../models.dart';
import 'workspace.dart';
import 'schedule_home.dart';
import 'medicine_setup.dart';
import 'inventory_live.dart';
import 'brand_choices.dart';
import 'easy_dose.dart';
import '../services/dose_groups.dart';
import '../services/medicine_schedule.dart';
import '../services/dose_tracking.dart';

class MedicineListLive extends StatefulWidget {
  const MedicineListLive({super.key, this.sectionTitle, this.section});
  final String? sectionTitle;
  final int? section;
  @override
  State<MedicineListLive> createState() => _MedicineListLiveState();
}

class _MedicineListLiveState extends State<MedicineListLive> {
  Timer? refresh;
  @override
  void initState() {
    super.initState();
    refresh = Timer.periodic(const Duration(seconds: 20), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    refresh?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext c) {
    final s = Scope.of(c);
    final section = widget.section;
    final selected = section == null
        ? s.medicines
        : medicinesInSection(s, section);
    return AppFrame(
      back: true,
      title: tr(widget.sectionTitle ?? 'My medicines'),
      subtitle: tr('Your reviewed prescription and purchase status.'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (s.syncing ||
              s.conflict ||
              s.error != null ||
              s.pendingEvent != null)
            const SyncStatus(),
          Row(
            children: [
              for (final (i, (label, icon, route)) in const [
                ('New medicine', Icons.add_rounded, 'medicine'),
                ('Prescription', Icons.photo_camera_outlined, 'add'),
                (
                  'Prices & budget',
                  Icons.account_balance_wallet_outlined,
                  'prices',
                ),
              ].indexed) ...[
                if (i > 0) const SizedBox(width: 10),
                Expanded(
                  child: _QuickTile(i, tr(label), icon, () => go(c, route)),
                ),
              ],
            ],
          ),
          gap(14),
          if (runningOut(s).length > 1) ...[
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFFFDE7E7),
                foregroundColor: const Color(0xFFA3141A),
                minimumSize: const Size.fromHeight(54),
                textStyle: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                ),
              ),
              onPressed: () =>
                  buyMedicines(c, s, [for (final m in runningOut(s)) m.id]),
              icon: const Icon(Icons.shopping_cart_outlined),
              label: Text(
                tr(
                  'Buy the {value} running out',
                ).replaceAll('{value}', digits(runningOut(s).length)),
              ),
            ),
            gap(12),
          ],
          if (selected.isEmpty)
            note(
              tr(
                section == null
                    ? 'No medicines yet. Add an item from your prescription.'
                    : 'No medicines in this section.',
              ),
              color: blue,
            ),
          for (final m in selected)
            MedicineCard(key: ValueKey(m.id), medicine: m, section: section),
        ],
      ),
    );
  }
}

/// "Prices & budget" → "Prices &\nbudget": a line break at the space nearest
/// the middle; one word stays on one line.
String _twoLines(String label) {
  final spaces = [
    for (var i = 0; i < label.length; i++)
      if (label[i] == ' ') i,
  ];
  if (spaces.isEmpty) return label;
  final mid = label.length / 2;
  final at = spaces.reduce(
    (a, b) => (a - mid).abs() <= (b - mid).abs() ? a : b,
  );
  return '${label.substring(0, at)}\n${label.substring(at + 1)}';
}

class _QuickTile extends StatelessWidget {
  const _QuickTile(this.index, this.label, this.icon, this.onTap);
  final int index;
  final String label;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    const fills = [null, Color(0xFFE5EFFF), Color(0xFFD9F7EB)];
    const edges = [null, Color(0xFFBFD8FF), Color(0xFFAEEADD)];
    const inks = [Colors.white, blue, ok];
    return Material(
      color: Colors.transparent,
      child: Ink(
        decoration: BoxDecoration(
          gradient: index == 0 ? violetGradient : null,
          color: fills[index],
          borderRadius: BorderRadius.circular(20),
          border: edges[index] == null
              ? null
              : Border.all(color: edges[index]!, width: 1.5),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 96),
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icon, size: 30, color: inks[index]),
                  gap(4),
                  // Break only between words, and shrink a single long
                  // word ("Prescription") instead of splitting it.
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      _twoLines(label),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: index == 0 ? Colors.white : navy,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// One medicine: its pattern (1+0+1), when to take it, how many are left and
/// a Buy button when it is running low. The rest sits under "More".
class MedicineCard extends StatelessWidget {
  const MedicineCard({super.key, required this.medicine, this.section});
  final Medicine medicine;
  final int? section;

  @override
  Widget build(BuildContext c) {
    final s = Scope.of(c);
    final m = medicine;
    final perDay = dailyUnits(m.frequency, m.confirmedDoseUnits);
    final left = m.stockUnits ?? m.remainingCourse;
    final whole = m.quantity > 0 ? m.quantity : left;
    final days = perDay == null || perDay == 0 ? null : left ~/ perDay;
    final low = isRunningOut(m);
    final when = [
      switch (doseMealDirection(m.meal)) {
        -1 => tr('Before meals'),
        1 => tr('After meals'),
        _ => m.meal,
      },
      if (m.duration.isNotEmpty) durationText(m.duration),
    ].where((x) => x.trim().isNotEmpty).join(' · ');
    final card = Ink(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: border, width: 1.5),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0F2060FF),
            blurRadius: 14,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(
                    [m.name, m.strength].where((x) => x.isNotEmpty).join(' '),
                    style: const TextStyle(
                      fontSize: 21,
                      fontWeight: FontWeight.w700,
                      color: navy,
                    ),
                  ),
                ),
                if (m.frequency.isNotEmpty) ...[
                  const SizedBox(width: 8),
                  Text(
                    patternText(m.frequency),
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF145AE0),
                    ),
                  ),
                ],
              ],
            ),
            if (when.isNotEmpty)
              Text(when, style: const TextStyle(fontSize: 16, color: ink2)),
            if (!m.verified) ...[
              gap(6),
              Align(
                alignment: Alignment.centerLeft,
                child: Pill(tr('Needs review'), color: Colors.orange),
              ),
            ],
            if (whole > 0) ...[
              gap(8),
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: Container(
                  height: 12,
                  color: border,
                  alignment: Alignment.centerLeft,
                  child: FractionallySizedBox(
                    widthFactor: (left / whole).clamp(0.0, 1.0),
                    child: Container(
                      decoration: BoxDecoration(
                        color: low ? const Color(0xFFD9363E) : null,
                        gradient: low
                            ? null
                            : const LinearGradient(
                                colors: [blue, Color(0xFF00DCD0)],
                              ),
                      ),
                    ),
                  ),
                ),
              ),
              gap(6),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      days == null
                          ? tr(
                              '{value} left',
                            ).replaceAll('{value}', digits(left))
                          : tr('{value} left · {value} more days')
                                .replaceFirst('{value}', digits(left))
                                .replaceFirst('{value}', digits(days)),
                      style: const TextStyle(fontSize: 16, color: navy),
                    ),
                  ),
                  if (low)
                    FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFFFDE7E7),
                        foregroundColor: const Color(0xFFA3141A),
                        minimumSize: const Size(0, 40),
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                      ),
                      onPressed: () => buyMedicines(c, s, [m.id]),
                      child: Text(
                        tr('Buy'),
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                ],
              ),
            ],
            gap(10),
          ],
        ),
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Semantics(
        button: true,
        hint: tr('More options'),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(22),
            onTap: () => _options(c, s, m),
            child: card,
          ),
        ),
      ),
    );
  }

  /// One medicine's sheet: today's doses, how long it lasts, four big
  /// actions. Rarely used supply tools sit under "More".
  void _options(BuildContext c, AppState s, Medicine m) =>
      showModalBottomSheet<void>(
        context: c,
        isScrollControlled: true,
        showDragHandle: true,
        backgroundColor: Colors.white,
        builder: (sheet) => Scope(
          state: s,
          child: SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
              child: _MedicineSheet(
                outer: c,
                sheet: sheet,
                medicineId: m.id,
                section: section,
              ),
            ),
          ),
        ),
      );
}

class TodayDoseStatus extends StatefulWidget {
  const TodayDoseStatus({super.key, required this.medicine, this.section});
  final Medicine medicine;
  final int? section;
  @override
  State<TodayDoseStatus> createState() => _TodayDoseStatusState();
}

class _TodayDoseStatusState extends State<TodayDoseStatus> {
  final saving = <String>{};

  Future<void> mark(
    AppState s,
    String key,
    Map<String, dynamic> reminder,
  ) async {
    final day = s.notification.dayNow(s.timezone);
    if (!widget.medicine.verified || !s.medicines.contains(widget.medicine))
      return;
    if (key != scheduledDoseKey(reminder['id'] as String, day) ||
        !activeScheduledDose(reminder, day) ||
        s.doses.any((d) => d['scheduled_key'] == key) ||
        !saving.add(key))
      return;
    if (s.doses.length >= 5000) {
      saving.remove(key);
      message(
        context,
        tr('Intake history is full'),
        tr('This dose could not be saved.'),
      );
      return;
    }
    setState(() {});
    final row = <String, dynamic>{
      'id': identifier(),
      'medicine_id': widget.medicine.id,
      'logged_at': DateTime.now().toUtc().toIso8601String(),
      'scheduled_key': key,
    };
    s.doses.add(row);
    try {
      await s.commit();
    } catch (_) {
      s.doses.remove(row);
      if (mounted)
        message(
          context,
          tr('Dose not saved'),
          tr('Check available storage and try again.'),
        );
    } finally {
      saving.remove(key);
      if (mounted) setState(() {});
    }
  }

  bool manualSaving = false;
  Future<void> manualMark() async {
    if (manualSaving || !widget.medicine.verified) return;
    final s = Scope.of(context), owner = Scope.of(context).userId;
    setState(() => manualSaving = true);
    try {
      final units = await askUnits(
        context,
        tr('Mark taken'),
        tr('Individual units actually taken'),
        min: 1,
        initial: widget.medicine.confirmedDoseUnits,
      );
      if (units == null ||
          !mounted ||
          owner != s.userId ||
          !s.signedIn ||
          !s.medicines.contains(widget.medicine))
        return;
      if (s.doses.length >= 5000 ||
          widget.medicine.unitsTaken + units > 100000) {
        if (mounted)
          message(
            context,
            tr('Intake history is full'),
            tr('This dose could not be saved.'),
          );
        return;
      }
      final row = <String, dynamic>{
        'id': identifier(),
        'medicine_id': widget.medicine.id,
        'logged_at': DateTime.now().toUtc().toIso8601String(),
        'units': units,
      };
      final oldStock = widget.medicine.stockUnits;
      widget.medicine.unitsTaken += units;
      if (oldStock != null)
        widget.medicine.stockUnits = (oldStock - units)
            .clamp(0, 100000)
            .toInt();
      s.doses.add(row);
      try {
        await s.commit();
      } catch (_) {
        s.doses.remove(row);
        widget.medicine.unitsTaken -= units;
        widget.medicine.stockUnits = oldStock;
        if (mounted)
          message(
            context,
            tr('Dose not saved'),
            tr('Check available storage and try again.'),
          );
      }
    } finally {
      if (mounted) setState(() => manualSaving = false);
    }
  }

  @override
  Widget build(BuildContext c) {
    final s = Scope.of(c);
    final day = s.notification.dayNow(s.timezone);
    int minute(Map<String, dynamic> r) =>
        (r['hour'] as int) * 60 + (r['minute'] as int);
    final section = widget.section;
    final reminders =
        s.reminders
            .where(
              (r) =>
                  r['medicine_id'] == widget.medicine.id &&
                  activeScheduledDose(r, day) &&
                  (section == null ||
                      section == 3 ||
                      (r['meal_slot'] ?? scheduleSection(minute(r))) ==
                          section),
            )
            .toList()
          ..sort((a, b) => minute(a).compareTo(minute(b)));
    final manualToday = s.doses.where((row) {
      if (row['medicine_id'] != widget.medicine.id ||
          row['scheduled_key'] != null)
        return false;
      final stamp = DateTime.tryParse(row['logged_at'] as String? ?? '');
      if (stamp == null) return false;
      final local = tz.TZDateTime.from(stamp, tz.getLocation(s.timezone));
      return local.year == day.year &&
          local.month == day.month &&
          local.day == day.day;
    }).length;
    if (reminders.isEmpty)
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (manualToday > 0) Pill(tr('Dose recorded today'), color: mint),
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: FilledButton.tonalIcon(
              style: medicineActionStyle,
              icon: const Icon(Icons.check_circle_outline),
              label: Text(tr('Mark taken')),
              onPressed: !widget.medicine.verified || manualSaving
                  ? null
                  : manualMark,
            ),
          ),
        ],
      );
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            tr('Today’s doses'),
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
          for (final r in reminders)
            Builder(
              builder: (context) {
                final key = scheduledDoseKey(r['id'] as String, day);
                final taken = s.doses.any((d) => d['scheduled_key'] == key);
                return Row(
                  children: [
                    Expanded(
                      child: Text(
                        tr(
                          TimeOfDay(
                            hour: r['hour'] as int,
                            minute: r['minute'] as int,
                          ).format(context),
                        ),
                      ),
                    ),
                    if (taken)
                      Pill(tr('Taken'), color: mint)
                    else
                      FilledButton.tonalIcon(
                        style: medicineActionStyle,
                        onPressed:
                            !widget.medicine.verified || saving.contains(key)
                            ? null
                            : () => mark(s, key, r),
                        icon: const Icon(Icons.check_circle_outline),
                        label: Text(tr('Pending · Mark taken')),
                      ),
                  ],
                );
              },
            ),
        ],
      ),
    );
  }
}

class MedicineLive extends StatefulWidget {
  const MedicineLive({super.key, this.id, this.initial});
  final String? id;
  final Map<String, dynamic>? initial;
  @override
  State<MedicineLive> createState() => _MedicineLiveState();
}

class _MedicineLiveState extends State<MedicineLive> {
  final form = GlobalKey<FormState>();
  final fieldKeys = List.generate(10, (_) => GlobalKey());
  String? saveError;
  bool loaded = false,
      verified = false,
      busy = false,
      purchased = false,
      manualPrice = false,
      autoRemind = false,
      antibioticGroup = false;
  final quantityInput = TextEditingController();
  late final fields = [
    for (var i = 0; i < 10; i++)
      i == 8 ? quantityInput : TextEditingController(),
  ];
  // Owner's decision 2026-12-07: the quantity comes from frequency × duration;
  // it is typed only when it cannot be worked out, or the user changes it.
  bool quantityManual = false;
  String doseUnits = '';
  DateTime? courseDate;
  late Medicine medicine;
  late List<String> values;
  String? source;
  @override
  Widget build(BuildContext c) {
    final s = Scope.of(c);
    if (!loaded) {
      medicine =
          s.medicines.where((m) => m.id == widget.id).firstOrNull ??
          (widget.initial == null
              ? Medicine()
              : Medicine(
                  name: widget.initial!['name'] ?? '',
                  strength: widget.initial!['strength'] ?? '',
                  form: widget.initial!['form'] ?? '',
                  frequency: widget.initial!['frequency'] ?? '',
                  meal: widget.initial!['meal'] ?? '',
                  duration: widget.initial!['duration'] ?? '',
                  route: widget.initial!['route'] ?? '',
                  instruction: widget.initial!['instruction'] ?? '',
                  sourceDocumentId: widget.initial!['source_document_id'],
                ));
      values = [
        medicine.name,
        medicine.strength,
        medicine.form,
        medicine.frequency,
        medicine.meal,
        medicine.duration,
        medicine.route,
        medicine.instruction,
        widget.id == null ? '' : '${medicine.quantity}',
        medicine.unitPrice == 0
            ? ''
            : (medicine.unitPrice / 100).toStringAsFixed(2),
      ];
      courseDate = DateTime.tryParse(medicine.courseStart ?? '');
      for (var i = 0; i < 10; i++) {
        fields[i].text = values[i];
      }
      doseUnits = medicine.confirmedDoseUnits?.toString() ?? '';
      antibioticGroup = medicine.antibioticGroup;
      verified = medicine.verified;
      purchased = medicine.purchased;
      manualPrice = medicine.quoteId == null;
      source = medicine.sourceDocumentId ?? s.currentDocumentId;
      final calculated = autoQuantity();
      // Typed by the person only when a different number is already there;
      // an empty box keeps following the times and the course length.
      final existing = int.tryParse(rxText(quantityInput.text).trim());
      quantityManual = existing != null && existing != calculated;
      // No course length means nothing to calculate: leave the box empty
      // rather than showing the word "null".
      if (!quantityManual) quantityInput.text = calculated?.toString() ?? '';
      loaded = true;
    }
    final start = courseDate ?? DateTime.now();
    final days = courseDays(values[5], start);
    final perDay = dailyUnits(values[3], int.tryParse(rxText(doseUnits)));
    final calculated = autoQuantity();
    Widget field(int i) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextFormField(
        key: fieldKeys[i],
        controller: fields[i],
        onChanged: (v) {
          if (i == 8) {
            setState(() => quantityManual = true);
          } else if (const [2, 3, 4, 5, 7].contains(i)) {
            setState(() {
              values[i] = v.trim();
              syncQuantity();
            });
          }
        },
        style: const TextStyle(fontSize: 17),
        keyboardType: i >= 8
            ? const TextInputType.numberWithOptions(decimal: true)
            : TextInputType.text,
        decoration: InputDecoration(
          filled: true,
          fillColor: soft,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 18,
          ),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(20),
            borderSide: const BorderSide(color: Color(0xFFCFDBFF), width: 1.5),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(20),
            borderSide: const BorderSide(color: Color(0xFFCFDBFF), width: 1.5),
          ),
          labelText: tr(
            [
              'Medicine name',
              'Strength',
              'Dosage form',
              'Frequency as prescribed',
              'Meal timing',
              'Duration',
              'Route',
              'Special instructions',
              calculated != null && !quantityManual
                  ? 'Total quantity (calculated)'
                  : 'Quantity for this prescription or refill',
              'Unit price (BDT, optional)',
            ][i],
          ),
        ),
        onSaved: (v) =>
            values[i] = i == 8 ? rxText(v ?? '').trim() : (v ?? '').trim(),
        validator: (v) {
          if (i == 0 && (v == null || v.trim().isEmpty)) return tr('Required');
          if (i == 8 &&
              (int.tryParse(rxText(v ?? '').trim()) == null ||
                  (int.tryParse(rxText(v ?? '').trim()) ?? 0) < 1 ||
                  (int.tryParse(rxText(v ?? '').trim()) ?? 0) > 100000))
            return tr('Enter a quantity from 1 to 100000');
          if (i == 9 &&
              (v ?? '').trim().isNotEmpty &&
              (minorAmount(v ?? '') == null ||
                  (minorAmount(v ?? '') ?? 0) > 100000000))
            return tr('Enter a price with up to two decimals');
          return tr(null);
        },
      ),
    );
    Widget label(String text) => Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        tr(text),
        style: const TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.w700,
          color: navy,
        ),
      ),
    );
    return AppFrame(
      back: true,
      bottom: false,
      title: tr(widget.id == null ? 'New medicine' : 'Medication Details'),
      child: Form(
        key: form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            label('Medicine name and strength'),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 3, child: field(0)),
                const SizedBox(width: 8),
                Expanded(flex: 2, child: field(1)),
              ],
            ),
            EasyDoseEditor(
              form: values[2],
              frequency: values[3],
              meal: values[4],
              duration: values[5],
              onChanged: (form, frequency, meal, duration) => setState(() {
                for (final (index, value) in [
                  (2, form),
                  (3, frequency),
                  (4, meal),
                  (5, duration),
                ]) {
                  if (value == null) continue;
                  values[index] = value;
                  fields[index].text = value;
                }
                syncQuantity();
              }),
            ),
            gap(16),
            if (calculated != null)
              QuantityResult(
                total: calculated,
                perDay: perDay!,
                days: days!,
                unit: values[2],
                manual: quantityManual,
                onUseCalculated: () => setState(() {
                  quantityManual = false;
                  syncQuantity();
                }),
              ),
            if (calculated == null || quantityManual || showAll) field(8),
            if (countedForm(values[2]) &&
                slotDoses(values[3]) == null &&
                days != null &&
                explicitDose(values[3]).$1 == null)
              TextFormField(
                initialValue: doseUnits,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: tr('Units per dose as written'),
                  helperText: tr(
                    'Example: 1 if prescribed one tablet each time',
                  ),
                ),
                onChanged: (v) => setState(() {
                  doseUnits = v.trim();
                  syncQuantity();
                }),
                onSaved: (v) => doseUnits = v?.trim() ?? '',
                validator: (v) {
                  final text = rxText(v ?? '');
                  final amount = int.tryParse(text);
                  return tr(
                    text.isNotEmpty &&
                            (amount == null || amount < 1 || amount > 99)
                        ? 'Enter a whole number from 1 to 99'
                        : null,
                  );
                },
              ),
            if (calculated == null)
              small(
                tr(
                  days == null
                      ? 'No fixed course length, so enter the quantity yourself.'
                      : 'To calculate the total, choose the times and the amount per dose.',
                ),
              ),
            if (medicine.stockUnits == null && widget.id != null)
              small(
                tr('Track the supply after saving from your medicine list.'),
              ),
            if (showAll) ...[
              for (final i in const [2, 3, 4, 5, 6, 7, 9]) field(i),
              TextButton.icon(
                icon: const Icon(Icons.event_outlined),
                label: Text(
                  tr(
                    courseDate == null
                        ? 'Course start: today (tap to change)'
                        : 'Course start: ${dateKey(courseDate!)}',
                  ),
                ),
                onPressed: () async {
                  final today = DateTime.now();
                  final selected = await showDatePicker(
                    context: c,
                    initialDate: courseDate ?? today,
                    firstDate: (courseDate != null && courseDate!.year < 2020)
                        ? courseDate!
                        : DateTime(2020),
                    lastDate: DateTime(today.year + 5),
                  );
                  if (selected != null && mounted)
                    setState(() {
                      courseDate = selected;
                      syncQuantity();
                    });
                },
              ),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: antibioticGroup,
                onChanged: (v) => setState(() => antibioticGroup = v ?? false),
                title: Text(tr('Show under Antibiotics')),
                subtitle: Text(
                  tr(
                    'Use only if the medicine label or prescription identifies it as an antibiotic.',
                  ),
                ),
              ),
              if (medicine.quoteId != null)
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    tr('Use a manually checked price instead'),
                    style: TextStyle(fontSize: 12),
                  ),
                  subtitle: Text(
                    tr(
                      'Replaces the online quote; manual prices do not enable cart assistance.',
                    ),
                    style: TextStyle(fontSize: 11),
                  ),
                  value: manualPrice,
                  onChanged: (v) => setState(() => manualPrice = v),
                ),
              DropdownButtonFormField<String>(
                key: ValueKey(source),
                initialValue: source,
                decoration: InputDecoration(
                  labelText: tr('Source document (optional)'),
                ),
                items: [
                  DropdownMenuItem<String>(
                    value: null,
                    child: Text(tr('No linked document')),
                  ),
                  if (source != null &&
                      !s.documents.any((d) => d['id'] == source))
                    DropdownMenuItem<String>(
                      value: source,
                      child: Text(tr('Linked document (not loaded)')),
                    ),
                  for (final d in {
                    for (final d in s.documents)
                      if (d['id'] is String) d['id']: d,
                  }.values)
                    DropdownMenuItem(
                      value: d['id'] as String,
                      child: Text(
                        tr(
                          '${d['kind']} · ${(d['id'] as String).length > 8 ? (d['id'] as String).substring(0, 8) : d['id']}',
                        ),
                      ),
                    ),
                ],
                onChanged: busy ? null : (v) => setState(() => source = v),
                isExpanded: true,
              ),
              gap(12),
              if (medicine.stockUnits == null)
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    tr('Already purchased'),
                    style: TextStyle(fontSize: 13),
                  ),
                  subtitle: Text(
                    tr('Keep reminders; exclude from the shopping budget.'),
                    style: TextStyle(fontSize: 11),
                  ),
                  value: purchased,
                  onChanged: (v) => setState(() => purchased = v),
                ),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: autoRemind,
                onChanged: !verified
                    ? null
                    : (v) => setState(() => autoRemind = v ?? false),
                title: Text(tr('Set up reminders after saving')),
              ),
            ] else
              TextButton.icon(
                onPressed: () => setState(() => showAll = true),
                icon: const Icon(Icons.expand_more),
                label: Text(tr('More details from the prescription')),
              ),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              value: verified,
              onChanged: (v) => setState(() => verified = v ?? false),
              title: Text(
                tr('I checked these fields against the prescription.'),
                style: const TextStyle(fontSize: 15, color: navy),
              ),
            ),
            if (saveError != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(
                  saveError!,
                  style: const TextStyle(color: Colors.red),
                ),
              ),
            ActionButton(
              tr(
                busy
                    ? 'Saving…'
                    : (verified ? 'Save and turn on alarm' : 'Save Medication'),
              ),
              icon: null,
              onTap: busy ? null : save,
            ),
            if (widget.id != null)
              TextButton.icon(
                onPressed: busy ? null : remove,
                icon: const Icon(Icons.delete_outline, color: Colors.red),
                label: Text(
                  tr('Remove from medicine list'),
                  style: TextStyle(color: Colors.red),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> remove() async {
    setState(() => busy = true);
    final removed = await removeMedicine(context, Scope.of(context), medicine);
    if (!mounted) return;
    setState(() => busy = false);
    if (removed) Navigator.pop(context);
  }

  bool showAll = false;

  /// Total units for the course: units a day × days, when both are fixed.
  int? autoQuantity() {
    final days = courseDays(values[5], courseDate ?? DateTime.now());
    final perDay = dailyUnits(values[3], int.tryParse(rxText(doseUnits)));
    if (!countedForm(values[2]) ||
        days == null ||
        perDay == null ||
        days * perDay > 100000 ||
        isPrn('${values[3]} ${values[7]}'))
      return null;
    return days * perDay;
  }

  void syncQuantity() {
    if (quantityManual) return;
    final total = autoQuantity();
    if (total != null) quantityInput.text = '$total';
  }

  @override
  void dispose() {
    for (final f in fields) {
      f.dispose();
    }
    super.dispose();
  }

  Future<void> save() async {
    if (busy) return;
    FocusManager.instance.primaryFocus?.unfocus();
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    final invalid = form.currentState!.validateGranularly();
    if (invalid.isNotEmpty) {
      final error =
          invalid.first.errorText ??
          tr<String>('Check the highlighted fields.');
      setState(() => saveError = error);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && invalid.first.context.mounted) {
          Scrollable.ensureVisible(
            invalid.first.context,
            duration: const Duration(milliseconds: 250),
            alignment: 0.2,
          );
        }
      });
      return;
    }
    form.currentState!.save();
    // The quantity field sits under "More details", which may be collapsed
    // and so never saved: read it from its controller instead.
    values[8] = rxText(quantityInput.text).trim();
    final quantity = int.tryParse(values[8]);
    if (quantity == null || quantity < 1 || quantity > 100000) {
      setState(() {
        showAll = true;
        saveError = tr<String>('Enter a quantity from 1 to 100000');
      });
      return;
    }
    final s = Scope.of(context);
    String same(String x) => rxText(x).replaceAll(' ', '');
    final twin = s.medicines
        .where(
          (x) =>
              x.id != medicine.id &&
              same(x.name) == same(values[0]) &&
              same(x.strength) == same(values[1]),
        )
        .firstOrNull;
    if (twin != null && !s.medicines.any((x) => x.id == medicine.id)) {
      final again = await showDialog<bool>(
        context: context,
        builder: (d) => AlertDialog(
          title: Text(tr('Already in your list')),
          content: Text(
            tr(
              '{value} is already in your medicine list. Add it again?',
            ).replaceAll('{value}', '${values[0]} ${values[1]}'.trim()),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(d, false),
              child: Text(tr('Don\'t add')),
            ),
            TextButton(
              onPressed: () => Navigator.pop(d, true),
              child: Text(tr('Add again')),
            ),
          ],
        ),
      );
      if (!mounted) return;
      if (again != true) {
        Navigator.pop(context);
        return;
      }
    }
    final owner = s.userId;
    final previousMedicines = List<Medicine>.from(s.medicines);
    final previousReminders = s.reminders
        .map((r) => Map<String, dynamic>.from(r))
        .toList();
    final previousSelected = Set<String>.from(s.selectedIds);
    final previousPending = s.pendingEvent;
    final cancellations = <String>[];
    bool persisted = false;
    setState(() {
      busy = true;
      saveError = null;
    });
    try {
      if (s.userId == null)
        throw StateError(tr('Sign in before saving medicine details.'));
      // Saving a medicine must not depend on notification plugin initialization.
      final dhaka = DateTime.now().toUtc().add(const Duration(hours: 6));
      final start =
          courseDate ?? DateTime.utc(dhaka.year, dhaka.month, dhaka.day);
      if (!mounted) return;
      final dose =
          int.tryParse(rxText(doseUnits)) ?? explicitDose(values[3]).$1;
      final amount = int.parse(values[8]);
      final latest =
          s.medicines.where((x) => x.id == medicine.id).firstOrNull ?? medicine;
      final identityChanged =
          medicine.name != values[0] ||
          medicine.strength != values[1] ||
          medicine.form != values[2];
      final enteredPrice = minorAmount(values[9]) ?? 0;
      final effectivePrice =
          identityChanged && enteredPrice == medicine.unitPrice
          ? 0
          : enteredPrice;
      final keepQuote =
          !manualPrice &&
          !identityChanged &&
          medicine.quoteId != null &&
          medicine.productMatchConfirmed &&
          enteredPrice == medicine.unitPrice;
      final m = Medicine(
        id: medicine.id,
        name: values[0],
        strength: values[1],
        form: values[2],
        frequency: values[3],
        meal: values[4],
        duration: values[5],
        route: values[6],
        instruction: values[7],
        quantity: amount,
        stockUnits: identityChanged ? null : latest.stockUnits,
        unitsTaken: identityChanged ? 0 : latest.unitsTaken,
        confirmedDoseUnits: dose,
        courseStart: dateKey(start),
        refillThreshold: identityChanged ? null : latest.refillThreshold,
        paracetamolGroup: latest.paracetamolGroup,
        antibioticGroup: antibioticGroup,
        unitPrice: effectivePrice,
        purchased: purchased,
        quantityUnit: identityChanged ? 'unit' : medicine.quantityUnit,
        priceConfirmed: !keepQuote && effectivePrice > 0,
        quoteId: keepQuote ? medicine.quoteId : null,
        priceQuote: keepQuote ? medicine.priceQuote : null,
        productMatchConfirmed: keepQuote,
        verified: verified,
        sourceDocumentId: source,
      );
      // A medicine excluded solely because review was pending must become a
      // selection candidate when the user explicitly completes that review.
      if (!medicine.verified && m.verified && !m.purchased) {
        s.selectedIds.add(m.id);
      }
      if (m.neededToBuy == 0 || !m.verified) s.selectedIds.remove(m.id);
      if (!m.verified ||
          identityChanged ||
          latest.frequency != m.frequency ||
          latest.meal != m.meal ||
          latest.duration != m.duration ||
          latest.instruction != m.instruction ||
          (latest.courseStart != null && latest.courseStart != m.courseStart)) {
        for (final r in s.reminders) {
          if (r['medicine_id'] == m.id) r['enabled'] = false;
        }
        cancellations.addAll(
          s.reminders
              .where((r) => r['medicine_id'] == m.id)
              .map((r) => r['id'] as String),
        );
      }
      final index = s.medicines.indexWhere((x) => x.id == m.id);
      if (index < 0) {
        s.medicines.add(m);
      } else {
        s.medicines[index] = m;
      }
      var added = 0;
      try {
        added = autoRemind ? 0 : addSharedMealReminders(s, m);
      } catch (_) {
        // Keep the edited medicine even if optional reminder preparation fails.
        s.reminders
          ..clear()
          ..addAll(previousReminders.map((r) => Map<String, dynamic>.from(r)));
        for (final r in s.reminders) {
          if (cancellations.contains(r['id'])) r['enabled'] = false;
        }
      }
      await s.commit();
      persisted = true;
      if (s.userId != owner) return;
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(tr('Medicine saved on this device.'))),
        );
      }
      // Device scheduling is separate from durable medicine persistence.
      if (cancellations.isNotEmpty || added > 0) {
        if (autoRemind) {
          try {
            await Future.wait(
              cancellations.map((id) => s.notification.cancelReminder(id)),
            ).timeout(const Duration(seconds: 5));
          } catch (_) {}
        } else {
          unawaited(_refreshSavedMedicineAlarms(s, cancellations));
        }
      }
      if (mounted && autoRemind && m.verified) {
        await automaticSchedule(context, s, m);
      }
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (!persisted && s.userId == owner) {
        s.medicines
          ..clear()
          ..addAll(previousMedicines);
        s.reminders
          ..clear()
          ..addAll(previousReminders);
        s.selectedIds
          ..clear()
          ..addAll(previousSelected);
        s.pendingEvent = previousPending;
        s.emit();
      }
      if (mounted) {
        final text = persisted
            ? tr(
                'Medicine saved. Open Medicine Reminders to finish scheduling.',
              )
            : '${tr('Could not save')}: $e';
        setState(() => saveError = text);
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _refreshSavedMedicineAlarms(AppState s, List<String> ids) async {
    try {
      await Future.wait(
        ids.map((id) => s.notification.cancelReminder(id)),
      ).timeout(const Duration(seconds: 5));
      await s
          .applyReminders(prompt: false)
          .timeout(const Duration(seconds: 15));
    } catch (_) {
      // Saved reminder configuration remains available for explicit rescheduling.
    }
  }
}

class RemindersLive extends StatefulWidget {
  const RemindersLive({super.key});
  @override
  State<RemindersLive> createState() => _RemindersLiveState();
}

class _RemindersLiveState extends State<RemindersLive> {
  bool busy = false, permissionBusy = false;
  Medicine? _medicine(AppState s, Map<String, dynamic> r) =>
      s.medicines.where((m) => m.id == r['medicine_id']).firstOrNull;

  void _apply(AppState s) {
    s.changed();
    unawaited(s.applyReminders(prompt: false).catchError((Object _) => false));
  }

  Future<void> _setEnabled(
    AppState s,
    List<Map<String, dynamic>> rows,
    bool on,
  ) async {
    for (final r in rows) {
      if (!on) await s.notification.cancelReminder(r['id'] as String);
      r['enabled'] = on;
    }
    _apply(s);
  }

  @override
  Widget build(BuildContext c) {
    final s = Scope.of(c);
    final before = s.beforeMealMinutes, after = s.afterMealMinutes;
    final minutes = {
      for (final r in s.reminders)
        (r['hour'] as int) * 60 + (r['minute'] as int),
    }.toList()..sort();
    const fills = [Color(0xFFFFEED5), Color(0xFFE5EFFF), Color(0xFFEDE8FF)];
    const edges = [Color(0xFFFFD4B7), Color(0xFFBFD8FF), Color(0xFFD3C3FF)];
    return AppFrame(
      back: true,
      title: tr('Alarms'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            tr('When do you eat?'),
            style: const TextStyle(
              fontSize: 19,
              fontWeight: FontWeight.w700,
              color: navy,
            ),
          ),
          gap(14),
          Row(
            children: [
              for (final (i, label) in const [
                'Breakfast (meal)',
                'Lunch (meal)',
                'Dinner (meal)',
              ].indexed) ...[
                if (i > 0) const SizedBox(width: 10),
                Expanded(
                  child: Material(
                    color: fills[i],
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(18),
                      side: BorderSide(color: edges[i], width: 1.5),
                    ),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(18),
                      onTap: busy ? null : () => setupMeals(c, s),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 76),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              tr(label).replaceAll(' (meal)', ''),
                              style: const TextStyle(fontSize: 16, color: navy),
                            ),
                            Text(
                              s.mealsConfigured && i < s.mealMinutes.length
                                  ? doseClock(
                                      s.mealMinutes[i] ~/ 60,
                                      s.mealMinutes[i] % 60,
                                      bangla: bangla,
                                    )
                                  : tr('Set'),
                              style: const TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.w700,
                                color: navy,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
          gap(14),
          Text(
            before == null && after == null
                ? tr('Tap a time to change it.')
                : tr(
                        'Tap a time to change it. Before meals = {value} minutes before, after meals = {value} minutes after (can be changed).',
                      )
                      .replaceFirst('{value}', digits(before ?? 0))
                      .replaceFirst('{value}', digits(after ?? 0)),
            style: const TextStyle(fontSize: 15, color: ink2),
          ),
          gap(14),
          Text(
            tr('Rings together'),
            style: const TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w700,
              color: navy,
            ),
          ),
          Text(
            tr('One alarm for all medicines at the same time'),
            style: const TextStyle(fontSize: 15, color: ink2),
          ),
          gap(14),
          if (minutes.isEmpty)
            note(
              tr(
                s.medicines.any((m) => m.verified)
                    ? 'No alarms yet. Alarms are made when you add a medicine.'
                    : 'Review a medicine against your prescription before setting its reminders.',
              ),
              color: blue,
            ),
          for (final minute in minutes)
            Builder(
              builder: (c) {
                final rows = [
                  for (final r in s.reminders)
                    if ((r['hour'] as int) * 60 + (r['minute'] as int) ==
                        minute)
                      r,
                ];
                final on = rows.any((r) => r['enabled'] == true);
                final names = rows
                    .map((r) => tr(_medicine(s, r)?.name ?? 'Medicine'))
                    .join(', ');
                final label = doseSlotLabel(minute, [
                  for (final r in rows)
                    doseMealDirection(_medicine(s, r)?.meal),
                ], bangla: bangla);
                return Padding(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: Material(
                    color: Colors.white,
                    elevation: 2,
                    shadowColor: const Color(0x0F2060FF),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(20),
                      side: const BorderSide(
                        color: Color(0xFFE6EDFF),
                        width: 1.5,
                      ),
                    ),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(20),
                      onTap: () => _medicines(c, s, minute),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${doseClock(minute ~/ 60, minute % 60, bangla: bangla)} · $label',
                                    style: TextStyle(
                                      fontSize: 21,
                                      fontWeight: FontWeight.w700,
                                      height: 1.25,
                                      color: on ? navy : ink2,
                                    ),
                                  ),
                                  Text(
                                    names,
                                    style: const TextStyle(
                                      fontSize: 15,
                                      color: ink2,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 12),
                            Switch(
                              value: on,
                              onChanged: (v) => _setEnabled(s, rows, v),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          Container(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
            decoration: BoxDecoration(
              color: const Color(0xFFF5F8FF),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: const Color(0xFFE6EDFF), width: 1.5),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tr('Rings even when the phone is on silent'),
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: navy,
                  ),
                ),
                gap(4),
                Text(
                  tr(
                    'The first time, the phone asks for permission — tap "Allow".',
                  ),
                  style: const TextStyle(fontSize: 15, color: ink2),
                ),
                Wrap(
                  spacing: 4,
                  children: [
                    TextButton.icon(
                      onPressed: busy || permissionBusy
                          ? null
                          : () => _testSound(c, s),
                      icon: const Icon(Icons.volume_up_outlined),
                      label: Text(tr('Test alarm sound')),
                    ),
                    TextButton.icon(
                      onPressed: busy || permissionBusy
                          ? null
                          : () async {
                              setState(() => permissionBusy = true);
                              try {
                                await enableMedicineAlerts(c, s);
                              } finally {
                                if (mounted)
                                  setState(() => permissionBusy = false);
                              }
                            },
                      icon: const Icon(Icons.notification_important_outlined),
                      label: Text(tr('Allow alarms')),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _testSound(BuildContext c, AppState s) async {
    try {
      if (!await s.notification.testAlarm() && c.mounted) {
        message(
          c,
          tr('Notification permission needed'),
          tr('Allow Med.ai notifications and try again.'),
        );
      }
    } catch (_) {
      if (c.mounted)
        message(
          c,
          tr('Could not play alarm'),
          tr(
            'Check the Medicine alarms category and alarm volume in Android settings.',
          ),
        );
    }
  }

  /// The medicines of one alarm time: turn one off or remove it.
  void _medicines(BuildContext c, AppState s, int minute) =>
      showModalBottomSheet<void>(
        context: c,
        showDragHandle: true,
        backgroundColor: Colors.white,
        builder: (sheet) => StatefulBuilder(
          builder: (sheet, refresh) {
            final rows = [
              for (final r in s.reminders)
                if ((r['hour'] as int) * 60 + (r['minute'] as int) == minute) r,
            ];
            return SafeArea(
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(18, 0, 8, 18),
                children: [
                  Text(
                    doseClock(minute ~/ 60, minute % 60, bangla: bangla),
                    style: const TextStyle(
                      fontSize: 21,
                      fontWeight: FontWeight.w700,
                      color: navy,
                    ),
                  ),
                  for (final r in rows)
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            tr(_medicine(s, r)?.name ?? 'Medicine'),
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w600,
                              color: navy,
                            ),
                          ),
                        ),
                        Switch(
                          value: r['enabled'] == true,
                          onChanged: (v) async {
                            await _setEnabled(s, [r], v);
                            refresh(() {});
                          },
                        ),
                        IconButton(
                          tooltip: tr('Remove reminder'),
                          onPressed: () async {
                            await s.notification.cancelReminder(
                              r['id'] as String,
                            );
                            s.reminders.remove(r);
                            _apply(s);
                            if (rows.length == 1 && sheet.mounted) {
                              Navigator.pop(sheet);
                            } else {
                              refresh(() {});
                            }
                          },
                          icon: const Icon(
                            Icons.delete_outline,
                            color: ink2,
                            size: 26,
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            );
          },
        ),
      );

  Future<void> chooseMedicine(BuildContext c, AppState s) async {
    final choices = s.medicines
        .where(
          (m) =>
              m.verified && !isPrn('${m.frequency} ${m.instruction} ${m.meal}'),
        )
        .toList();
    if (choices.isEmpty) {
      message(
        c,
        tr('No eligible medicines'),
        tr('Review a medicine before creating its reminder.'),
      );
      return;
    }
    final selected = await showModalBottomSheet<Medicine>(
      context: c,
      useSafeArea: true,
      builder: (sheet) => ListView(
        shrinkWrap: true,
        children: [
          for (final m in choices)
            ListTile(
              title: Text(tr(m.name)),
              subtitle: Text(tr(m.strength)),
              onTap: () => Navigator.pop(sheet, m),
            ),
        ],
      ),
    );
    if (selected != null && c.mounted) await add(c, selected);
  }

  Future<void> add(BuildContext c, Medicine m) async {
    final s = Scope.of(c);
    if (s.reminders.length >= 50) {
      message(
        c,
        tr('Reminder limit'),
        tr('This release supports 50 daily reminders per account.'),
      );
      return;
    }
    final time = await showTimePicker(
      context: c,
      initialEntryMode: TimePickerEntryMode.dialOnly,
      initialTime: TimeOfDay.now(),
    );
    if (time == null || !c.mounted) return;
    if (s.reminders.any(
      (r) =>
          r['medicine_id'] == m.id &&
          r['enabled'] == true &&
          r['hour'] == time.hour &&
          r['minute'] == time.minute &&
          r['end_date'] == null,
    )) {
      message(
        c,
        tr('Reminder already set'),
        tr('This medicine already has a daily reminder at that time.'),
      );
      return;
    }
    s.reminders.add({
      'id': identifier(),
      'medicine_id': m.id,
      'hour': time.hour,
      'minute': time.minute,
      'enabled': true,
    });
    await s.commit();
  }
}

/// "১ + ০ + ১ টি" as read from a prescription → "1+0+1" (digits follow the
/// app language); anything else is shown as written.
String patternText(String frequency) {
  final slots = slotDoses(frequency);
  return digits(slots == null ? frequency : slots.join('+'));
}

/// "২ মাস" → "2 months" / "২ মাস", "চলবে" → "Ongoing", in the app language.
String durationText(String duration) {
  final m = RegExp(
    r'^(\d{1,4})\s*(days?|d|weeks?|wks?|months?|দিন|সপ্তাহ|মাস)$',
  ).firstMatch(rxText(duration));
  if (m == null) {
    return ongoingCourse(duration) ? tr('Ongoing') : digits(tr(duration));
  }
  final n = int.parse(m[1]!);
  final u = m[2]!;
  final unit = u.startsWith('w') || u == 'সপ্তাহ'
      ? 'week'
      : u.startsWith('m') || u == 'মাস'
      ? 'month'
      : 'day';
  return tr(
    n == 1 ? '{value} $unit' : '{value} ${unit}s',
  ).replaceAll('{value}', digits(n));
}

/// Asks, then takes one medicine off the list and cancels its alarms.
/// Used from the medicine's sheet (e.g. a medicine added twice) and its
/// edit screen.
Future<bool> removeMedicine(BuildContext c, AppState s, Medicine m) async {
  final ok = await showDialog<bool>(
    context: c,
    builder: (d) => AlertDialog(
      title: Text(tr('Remove this medicine?')),
      content: Text(
        tr(
          'This removes it from your current list and cancels its reminders. Source documents and historical dose logs are kept.',
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(d, false),
          child: Text(tr('Keep')),
        ),
        TextButton(
          onPressed: () => Navigator.pop(d, true),
          child: Text(tr('Remove')),
        ),
      ],
    ),
  );
  if (ok != true || !c.mounted) return false;
  try {
    for (final r in s.reminders.where((r) => r['medicine_id'] == m.id)) {
      try {
        await s.notification.cancelReminder(r['id'] as String);
      } catch (_) {}
    }
    s.reminders.removeWhere((r) => r['medicine_id'] == m.id);
    s.medicines.removeWhere((x) => x.id == m.id);
    s.selectedIds.remove(m.id);
    await s.commit();
    unawaited(s.applyReminders(prompt: false).catchError((Object _) => false));
    return true;
  } catch (e) {
    if (c.mounted) message(c, tr('Could not remove'), tr('$e'));
    return false;
  }
}

/// The card shows Buy when this is true: something is still to buy and it
/// lasts five days or less (or how long it lasts is unknown).
bool isRunningOut(Medicine m) {
  final perDay = dailyUnits(m.frequency, m.confirmedDoseUnits);
  final left = m.stockUnits ?? m.remainingCourse;
  final days = perDay == null || perDay == 0 ? null : left ~/ perDay;
  return m.neededToBuy > 0 && (days == null || days <= 5);
}

List<Medicine> runningOut(AppState s) =>
    s.medicines.where((m) => m.verified && isRunningOut(m)).toList();

class _MedicineSheet extends StatelessWidget {
  const _MedicineSheet({
    required this.outer,
    required this.sheet,
    required this.medicineId,
    this.section,
  });
  final BuildContext outer, sheet;
  final String medicineId;
  final int? section;

  @override
  Widget build(BuildContext context) {
    final s = Scope.of(context);
    final m = s.medicines.where((x) => x.id == medicineId).firstOrNull;
    if (m == null) return const SizedBox.shrink();
    final perDay = dailyUnits(m.frequency, m.confirmedDoseUnits);
    final left = m.stockUnits ?? m.remainingCourse;
    final days = perDay == null || perDay == 0 ? null : left ~/ perDay;
    final how = [
      if (m.frequency.isNotEmpty) patternText(m.frequency),
      switch (doseMealDirection(m.meal)) {
        -1 => tr('Before meals'),
        1 => tr('After meals'),
        _ => m.meal,
      },
    ].where((x) => x.trim().isNotEmpty).join(' · ');
    final supply = days == null
        ? tr('{value} left').replaceAll('{value}', digits(left))
        : tr('{value} left · {value} more days')
              .replaceFirst('{value}', digits(left))
              .replaceFirst('{value}', digits(days));

    Widget action(String label, IconData icon, Color fill, VoidCallback? tap) =>
        Expanded(
          child: Material(
            color: fill,
            borderRadius: BorderRadius.circular(20),
            child: InkWell(
              borderRadius: BorderRadius.circular(20),
              onTap: tap,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Column(
                  children: [
                    Icon(icon, size: 30, color: tap == null ? ink2 : blue),
                    gap(6),
                    Text(
                      tr(label),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: tap == null ? ink2 : navy,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          [m.name, m.strength].where((x) => x.isNotEmpty).join(' '),
          style: const TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.w800,
            color: navy,
          ),
        ),
        if (how.isNotEmpty)
          Text(how, style: const TextStyle(fontSize: 17, color: ink2)),
        gap(12),
        TodayDoseStatus(medicine: m, section: section),
        gap(12),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            color: isRunningOut(m)
                ? const Color(0xFFFDE7E7)
                : const Color(0xFFEAF8F2),
            borderRadius: BorderRadius.circular(18),
          ),
          child: Row(
            children: [
              Icon(
                Icons.inventory_2_outlined,
                color: isRunningOut(m)
                    ? const Color(0xFFA3141A)
                    : const Color(0xFF0A7A5C),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  supply,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: navy,
                  ),
                ),
              ),
              if (isRunningOut(m))
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFFA3141A),
                    minimumSize: const Size(0, 44),
                  ),
                  onPressed: () {
                    Navigator.pop(sheet);
                    buyMedicines(outer, s, [m.id]);
                  },
                  child: Text(
                    tr('Buy'),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
            ],
          ),
        ),
        gap(14),
        Row(
          children: [
            action('Edit', Icons.edit_outlined, soft, () {
              Navigator.pop(sheet);
              go(outer, 'medicine', arguments: m.id);
            }),
            const SizedBox(width: 10),
            action(
              'I bought it',
              Icons.add_shopping_cart,
              soft,
              () => recordSupply(context, s, m.id, 'purchase'),
            ),
          ],
        ),
        gap(10),
        Row(
          children: [
            action(
              'Alarm',
              Icons.alarm_add_outlined,
              soft,
              m.verified ? () => automaticSchedule(context, s, m) : null,
            ),
            const SizedBox(width: 10),
            action(
              'Other brands',
              Icons.compare_arrows,
              soft,
              () => showBrandChoices(context, s, m),
            ),
          ],
        ),
        gap(6),
        Theme(
          data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
          child: ExpansionTile(
            tilePadding: EdgeInsets.zero,
            title: Text(
              tr('More for this medicine'),
              style: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: navy,
              ),
            ),
            children: [
              for (final (label, change) in const [
                ('Log dose taken', 'dose'),
                ('Set on hand', 'stock'),
                ('Refill level', 'threshold'),
              ])
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(tr(label), style: const TextStyle(fontSize: 17)),
                  trailing: const Icon(Icons.chevron_right),
                  enabled: change != 'dose' || m.verified,
                  onTap: () => recordSupply(context, s, m.id, change),
                ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(
                  Icons.delete_outline,
                  color: Color(0xFFA3141A),
                ),
                title: Text(
                  tr('Remove from medicine list'),
                  style: const TextStyle(
                    fontSize: 17,
                    color: Color(0xFFA3141A),
                    fontWeight: FontWeight.w700,
                  ),
                ),
                onTap: () async {
                  if (await removeMedicine(context, s, m) && sheet.mounted) {
                    Navigator.pop(sheet);
                  }
                },
              ),
            ],
          ),
        ),
      ],
    );
  }
}
