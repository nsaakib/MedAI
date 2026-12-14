import 'package:flutter/material.dart';

import '../design.dart';
import '../localization.dart';
import '../services/medicine_schedule.dart';

/// Big tap targets for the usual prescription: which times of day, how many
/// each time, before or after meals, and for how long. It writes the same text
/// the detailed fields hold ("1+0+1", "after meal", "30 days"), so the
/// schedule, the alarms and the quantity read it as before.
class EasyDoseEditor extends StatelessWidget {
  const EasyDoseEditor({
    super.key,
    required this.form,
    required this.frequency,
    required this.meal,
    required this.duration,
    required this.onChanged,
  });
  final String form, frequency, meal, duration;
  final void Function(
    String? form,
    String? frequency,
    String? meal,
    String? duration,
  )
  onChanged;

  static const forms = [
    ('tablet', 'Tablet'),
    ('capsule', 'Capsule'),
    ('syrup', 'Syrup'),
  ];
  static const parts = ['Morning', 'Noon', 'Night'];

  @override
  Widget build(BuildContext context) {
    final doses = slotDoses(frequency);
    final threeTimes = doses == null || doses.length == 3;
    final slots = doses != null && doses.length == 3 ? doses : [0, 0, 0];
    final each = slots.where((x) => x > 0).firstOrNull ?? 1;
    final direction = mealDirection(meal);
    final (days, unit) = _duration(duration);

    void times(List<int> next) => onChanged(
      null,
      next.any((x) => x > 0) ? next.join('+') : '',
      null,
      null,
    );

    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _label(tr('Type')),
          _chips([
            for (final (value, label) in forms)
              (
                tr(label),
                rxText(form) == value ||
                    (value == 'tablet' &&
                        countedForm(form) &&
                        !rxText(form).startsWith('cap') &&
                        rxText(form) != 'ক্যাপসুল') ||
                    (value == 'capsule' &&
                        (rxText(form).startsWith('cap') ||
                            rxText(form) == 'ক্যাপসুল')),
                () => onChanged(value, null, null, null),
              ),
          ]),
          gap(14),
          _label(tr('When to take it? (tap to choose)')),
          if (!threeTimes)
            small(
              tr(
                'This prescription uses four times a day. Edit it under More details.',
              ),
            )
          else
            _chips([
              for (var i = 0; i < 3; i++)
                (
                  tr(parts[i]),
                  slots[i] > 0,
                  () => times([
                    for (var j = 0; j < 3; j++)
                      j == i ? (slots[j] > 0 ? 0 : each) : slots[j],
                  ]),
                ),
            ], tall: true),
          gap(14),
          _chips([
            (
              tr('Before meals'),
              direction == -1,
              () => onChanged(null, null, 'before meal', null),
            ),
            (
              tr('After meals'),
              direction == 1,
              () => onChanged(null, null, 'after meal', null),
            ),
          ]),
          gap(14),
          _label(tr('How many each time?')),
          _Stepper(
            value: each,
            text: tr('{value} each time').replaceAll('{value}', digits(each)),
            canDown: each > 1 && threeTimes && slots.any((x) => x > 0),
            canUp: each < 4 && threeTimes && slots.any((x) => x > 0),
            onDown: () => times([for (final x in slots) x > 0 ? each - 1 : 0]),
            onUp: () => times([for (final x in slots) x > 0 ? each + 1 : 0]),
          ),
          gap(14),
          _label(tr('For how long?')),
          _Stepper(
            value: days ?? 0,
            text: days == null
                ? tr('Not set')
                // "1 month", not "1 months".
                : tr(
                    days == 1
                        ? '{value} ${unit.substring(0, unit.length - 1)}'
                        : '{value} $unit',
                  ).replaceAll('{value}', digits(days)),
            canDown: (days ?? 0) > 1,
            canUp: (days ?? 0) < 365,
            onDown: () =>
                onChanged(null, null, null, '${(days ?? 2) - 1} $unit'),
            onUp: () => onChanged(null, null, null, '${(days ?? 0) + 1} $unit'),
          ),
          gap(8),
          _chips([
            for (final u in const ['days', 'weeks', 'months'])
              (
                tr(u),
                unit == u,
                () => onChanged(null, null, null, '${days ?? 1} $u'),
              ),
          ]),
        ],
      ),
    );
  }

  static (int?, String) _duration(String text) {
    final m = RegExp(
      r'^(\d{1,3})\s*(days?|d|weeks?|wks?|months?|দিন|সপ্তাহ|মাস)$',
    ).firstMatch(rxText(text));
    if (m == null) return (null, 'days');
    final u = m[2]!;
    final unit = u.startsWith('w') || u == 'সপ্তাহ'
        ? 'weeks'
        : u.startsWith('m') || u == 'মাস'
        ? 'months'
        : 'days';
    return (int.parse(m[1]!), unit);
  }

  Widget _label(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Text(
      text,
      style: const TextStyle(
        fontSize: 18,
        fontWeight: FontWeight.w700,
        color: navy,
      ),
    ),
  );

  Widget _chips(
    List<(String, bool, VoidCallback)> items, {
    bool tall = false,
  }) => Row(
    children: [
      for (final (i, (label, on, tap)) in items.indexed) ...[
        if (i > 0) const SizedBox(width: 8),
        Expanded(
          child: Semantics(
            button: true,
            selected: on,
            child: Material(
              color: Colors.transparent,
              child: Ink(
                decoration: BoxDecoration(
                  gradient: on
                      ? const LinearGradient(colors: [purple, blue])
                      : null,
                  color: on ? null : Colors.white,
                  borderRadius: BorderRadius.circular(18),
                  border: on
                      ? null
                      : Border.all(color: const Color(0xFFCFDBFF), width: 1.5),
                ),
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: tap,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minHeight: tall ? 80 : 60),
                    child: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            label,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 19,
                              fontWeight: FontWeight.w800,
                              color: on ? Colors.white : navy,
                            ),
                          ),
                          if (tall)
                            Text(
                              on ? tr('✓ Yes') : tr('No'),
                              style: TextStyle(
                                fontSize: 13,
                                color: on
                                    ? Colors.white
                                    : const Color(0xFF4E5E96),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    ],
  );
}

class _Stepper extends StatelessWidget {
  const _Stepper({
    required this.value,
    required this.text,
    required this.canDown,
    required this.canUp,
    required this.onDown,
    required this.onUp,
  });
  final int value;
  final String text;
  final bool canDown, canUp;
  final VoidCallback onDown, onUp;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(8),
    decoration: BoxDecoration(
      color: soft,
      borderRadius: BorderRadius.circular(22),
      border: Border.all(color: border, width: 1.5),
    ),
    child: Row(
      children: [
        _button(Icons.remove, tr('Less'), canDown ? onDown : null),
        Expanded(
          child: Text(
            text,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w800,
              color: navy,
            ),
          ),
        ),
        _button(Icons.add, tr('More'), canUp ? onUp : null),
      ],
    ),
  );

  Widget _button(IconData icon, String label, VoidCallback? tap) => SizedBox(
    width: 76,
    height: 68,
    child: IconButton.filledTonal(
      tooltip: label,
      onPressed: tap,
      style: IconButton.styleFrom(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      icon: Icon(icon, size: 28, color: navy),
    ),
  );
}

/// The calculated total, shown big: "60 tablets · 1+0+1 → 2 a day × 30 days".
class QuantityResult extends StatelessWidget {
  const QuantityResult({
    super.key,
    required this.total,
    required this.perDay,
    required this.days,
    required this.unit,
    required this.manual,
    required this.onUseCalculated,
  });
  final int total, perDay, days;
  final String unit;
  final bool manual;
  final VoidCallback onUseCalculated;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 12),
    padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
    decoration: BoxDecoration(
      gradient: gradient,
      borderRadius: BorderRadius.circular(22),
      boxShadow: const [
        BoxShadow(
          color: Color(0x40245FF0),
          blurRadius: 18,
          offset: Offset(0, 8),
        ),
      ],
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          tr('Total needed, calculated for you'),
          style: const TextStyle(
            color: Colors.white,
            fontSize: 15,
            fontWeight: FontWeight.w600,
          ),
        ),
        Text(
          tr('{value} units').replaceAll('{value}', digits(total)),
          style: const TextStyle(
            color: Colors.white,
            fontSize: 34,
            fontWeight: FontWeight.w700,
            height: 1.2,
          ),
        ),
        Text(
          tr('{value} a day × {value} days')
              .replaceFirst('{value}', digits(perDay))
              .replaceFirst('{value}', digits(days)),
          style: const TextStyle(color: Colors.white, fontSize: 16),
        ),
        if (manual) ...[
          const SizedBox(height: 8),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Colors.white,
              foregroundColor: navy,
              minimumSize: const Size(0, 48),
            ),
            onPressed: onUseCalculated,
            child: Text(
              tr('Use this number'),
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ],
    ),
  );
}
