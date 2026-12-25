import '../localization.dart';

import 'dart:convert';

import 'package:flutter/material.dart';

import '../design.dart';
import '../models.dart';
import '../services/unit_budget.dart';
import '../motion.dart';
import 'bulk_prices.dart';
import 'arogga_cart.dart';
import 'workspace.dart';
import 'brand_choices.dart';
import 'price_lookup.dart';

enum PurchaseStep { prices, total, budget, result, quantities, basket }

class PurchaseFlowLive extends StatefulWidget {
  const PurchaseFlowLive({super.key, required this.step, this.only});
  final PurchaseStep step;

  /// Set by a medicine's Buy button: show and buy only these medicines.
  final Set<String>? only;
  @override
  State<PurchaseFlowLive> createState() => _PurchaseFlowLiveState();
}

class _PurchaseFlowLiveState extends State<PurchaseFlowLive> {
  final budgetInput = TextEditingController(),
      deliveryInput = TextEditingController();
  final form = GlobalKey<FormState>();
  Map<String, dynamic>? plan;
  bool busy = true, started = false, acceptIncomplete = false;
  String? error, priceProgress;
  int loadedVersion = -1;
  List<Map<String, dynamic>> get rows => (plan?['rows'] as List? ?? [])
      .map((r) => Map<String, dynamic>.from(r))
      .toList();
  bool get full => widget.step.index <= PurchaseStep.budget.index;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final s = Scope.of(context);
    if (!started) {
      started = true;
      budgetInput.text = s.budgetSet ? (s.budget / 100).toStringAsFixed(2) : '';
      deliveryInput.text = (s.delivery / 100).toStringAsFixed(2);
      Future.microtask(load);
    } else if (!busy && error == null && loadedVersion != s.version) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !busy && error == null) load();
      });
    }
  }

  @override
  void dispose() {
    budgetInput.dispose();
    deliveryInput.dispose();
    super.dispose();
  }

  Future<void> load() async {
    if (!mounted) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final s = Scope.of(context);
      final p = await s.purchasePlan(fullCost: full);
      if (mounted)
        setState(() {
          plan = p;
          loadedVersion = s.version;
          acceptIncomplete = false;
        });
    } catch (e) {
      if (mounted) setState(() => error = '$e');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext c) {
    return AppFrame(
      back: true,
      title: tr(widget.only == null ? 'Prices & budget' : 'Buy'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (Scope.of(c).needsSignIn || Scope.of(c).conflict)
            const SyncStatus(),
          if (widget.only == null) stepBar(c),
          gap(12),
          if (busy)
            const Padding(
              padding: EdgeInsets.all(28),
              child: Center(child: MedLoader(label: 'Updating your estimate…')),
            ),
          if (busy && priceProgress != null) small(tr(priceProgress!)),
          if (error != null) ...[
            note(
              tr(
                Scope.of(c).needsSignIn
                    ? 'Sign in again to fetch medicine prices and prepare your cart. Your saved medicine list is kept on this device.'
                    : error!,
              ),
            ),
            TextButton(onPressed: busy ? null : load, child: Text(tr('Retry'))),
          ],
          if (!busy && widget.step == PurchaseStep.budget) ...budgetForm(c),
          if (!busy && error != null && widget.step != PurchaseStep.budget)
            TextButton(
              onPressed: () => go(c, 'budget'),
              child: Text(tr('Set My Budget')),
            ),
          if (!busy &&
              error == null &&
              plan != null &&
              widget.step != PurchaseStep.budget) ...[
            if (rows.isEmpty) ...[
              note(tr('Create your medicine list first.'), color: blue),
              ActionButton(
                tr('Add Medicine Manually'),
                onTap: () => go(c, 'medicine'),
              ),
              gap(12),
              ActionButton(tr('Scan Prescription'), onTap: () => go(c, 'add')),
            ] else
              ...switch (widget.step) {
                PurchaseStep.prices => priceSummary(c),
                PurchaseStep.total => totalCost(c),
                PurchaseStep.budget => budgetForm(c),
                PurchaseStep.result => result(c),
                PurchaseStep.quantities => quantities(c),
                PurchaseStep.basket => basket(c),
              },
          ],
        ],
      ),
    );
  }

  Future<void> batchPrices(BuildContext c) async {
    if (busy) return;
    final s = Scope.of(c);
    setState(() {
      busy = true;
      priceProgress = 'Checking Arogga…';
    });
    try {
      final summary = await updateAllPrices(c, s, (status) {
        if (mounted) setState(() => priceProgress = status);
      });
      if (mounted && summary != null) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(tr(summary))));
      }
      if (mounted) await load();
    } catch (e) {
      if (mounted) setState(() => error = '$e');
    } finally {
      if (mounted)
        setState(() {
          busy = false;
          priceProgress = null;
        });
    }
  }

  Future<void> confirmMedicine(String id) async {
    final s = Scope.of(context);
    final m = s.medicines.where((m) => m.id == id).firstOrNull;
    if (m == null || busy) return;
    final original = jsonEncode(m.toJson());
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(tr('Review medicine for purchase')),
        content: SingleChildScrollView(
          child: Text(
            tr(
              'Compare these details with your prescription or medicine list. Confirm only if they are correct.\n\n'
              'Medicine: ${m.name}\nStrength: ${m.strength}\nForm: ${m.form}\n'
              'Purchase quantity: ${m.quantity} ${m.quantityUnit}\n'
              'Frequency: ${m.frequency}\nMeal: ${m.meal}\nDuration: ${m.duration}\n'
              'Route: ${m.route}\nInstructions: ${m.instruction}\n\n'
              'Confirmation records your review. It is not pharmacist approval and does not change dosing.',
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d, false),
            child: Text(tr('Cancel')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(d, true),
            child: Text(tr('Details correct — include')),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    final current = s.medicines.where((m) => m.id == id).firstOrNull;
    if (current == null || jsonEncode(current.toJson()) != original) {
      setState(
        () => error =
            'Medicine details changed during review. Review the latest details again.',
      );
      return;
    }
    setState(() => busy = true);
    try {
      current.verified = true;
      if (!current.purchased) s.selectedIds.add(id);
      await s.commit();
      await load();
    } catch (e) {
      if (mounted)
        setState(() {
          error = '$e';
          busy = false;
        });
    }
  }

  /// 1 · Prices → 2 · Budget → 3 · Buy, as in the design.
  Widget stepBar(BuildContext c) {
    final at = switch (widget.step) {
      PurchaseStep.prices || PurchaseStep.total => 0,
      PurchaseStep.basket => 2,
      _ => 1,
    };
    return Row(
      children: [
        for (final (i, (label, route)) in const [
          ('1 · Prices', '/prices'),
          ('2 · Budget', '/budget'),
          ('3 · Buy', '/basket'),
        ].indexed) ...[
          if (i > 0) const SizedBox(width: 8),
          Expanded(
            child: FilledButton(
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(50),
                padding: EdgeInsets.zero,
                backgroundColor: at == i ? navy : Colors.white,
                foregroundColor: at == i ? Colors.white : navy,
                side: at == i
                    ? null
                    : const BorderSide(color: Color(0xFFCFDBFF), width: 1.5),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              onPressed: () {
                if (at != i) Navigator.of(c).pushReplacementNamed(route);
              },
              child: Text(
                tr(label),
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: at == i ? Colors.white : navy,
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget amount(String label, int? value, {bool big = false}) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 9),
    child: Row(
      children: [
        Expanded(
          child: Text(tr(label), style: TextStyle(fontSize: big ? 17 : 15)),
        ),
        Flexible(
          child: Text(
            tr(value == null ? 'Not complete' : money(value)),
            textAlign: TextAlign.right,
            style: TextStyle(
              fontSize: big ? 30 : 17,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    ),
  );
  Widget missingNotice() => note(
    tr(
      'An estimate is incomplete while a medicine has no confirmed price. Unknown prices are never treated as free.',
    ),
  );

  List<Widget> priceSummary(BuildContext c) {
    final s = Scope.of(c);
    final total = plan!['known_full_total_minor'];
    final incomplete = (plan!['unpriced_count'] as int) > 0;
    return [
      Text(
        tr(
          'The price of what you need to finish the course. Quantities are calculated for you.',
        ),
        style: const TextStyle(fontSize: 16, color: ink2),
      ),
      gap(14),
      for (final row in rows)
        Builder(
          builder: (c) {
            final m = s.medicines.firstWhere((m) => m.id == row['medicine_id']);
            final price = row['line_total_minor'];
            final need = m.neededToBuy;
            return Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: Material(
                color: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                  side: const BorderSide(color: Color(0xFFE6EDFF), width: 1.5),
                ),
                child: InkWell(
                  borderRadius: BorderRadius.circular(20),
                  onTap: () => go(c, 'medicine', arguments: m.id),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Text(
                                [
                                  m.name,
                                  m.strength,
                                ].where((x) => x.isNotEmpty).join(' '),
                                style: const TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w700,
                                  color: navy,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              need <= 0
                                  ? tr('Enough')
                                  : price == null
                                  ? tr('No price yet')
                                  : tr(money(price)),
                              style: TextStyle(
                                fontSize: 19,
                                fontWeight: FontWeight.w700,
                                color: need > 0 && price == null
                                    ? const Color(0xFFB45309)
                                    : navy,
                              ),
                            ),
                          ],
                        ),
                        gap(6),
                        Text(
                          need <= 0
                              ? tr('No additional purchase needed')
                              : tr(
                                  'Need {value}',
                                ).replaceAll('{value}', digits(need)),
                          style: const TextStyle(fontSize: 15, color: ink2),
                        ),
                        gap(6),
                        OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(0, 44),
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            backgroundColor: const Color(0xFFF5F8FF),
                            foregroundColor: const Color(0xFF145AE0),
                            side: const BorderSide(
                              color: Color(0xFFCFDBFF),
                              width: 1.5,
                            ),
                            shape: const StadiumBorder(),
                          ),
                          onPressed: () => showBrandChoices(c, s, m),
                          child: Text(
                            tr('See cheaper brands'),
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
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
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xFF285BFF), Color(0xFF12B4F9)],
          ),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: Text(
                tr('Total cost'),
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
            ),
            Text(
              // Never show ৳0 when no medicine has a price yet.
              total == null ||
                      (incomplete &&
                          total == (plan!['delivery_reserve_minor'] ?? 0))
                  ? tr('Not known yet')
                  : tr(money(total)),
              style: const TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
          ],
        ),
      ),
      if (incomplete) ...[gap(10), missingNotice()],
      TextButton.icon(
        onPressed: busy ? null : () => batchPrices(c),
        icon: const Icon(Icons.refresh),
        label: Text(tr('Update prices from Arogga')),
      ),
      gap(8),
      // The budget calculator: enter an amount, see what fits.
      ActionButton(
        tr('Set My Budget'),
        icon: Icons.account_balance_wallet_outlined,
        onTap: () => go(c, 'budget'),
      ),
      gap(12),
      ActionButton(
        tr('View Total'),
        icon: Icons.receipt_long_outlined,
        onTap: () => go(c, 'total-cost'),
      ),
    ];
  }

  List<Widget> totalCost(BuildContext c) => [
    Tile(
      outlined: false,
      child: Column(
        children: [
          const Bubble(Icons.shopping_cart_outlined, size: 58),
          gap(12),
          amount(
            'Full purchase estimate',
            plan!['full_total_minor'],
            big: true,
          ),
          amount(
            'Known medicine cost',
            (plan!['known_full_total_minor'] as int) -
                (plan!['delivery_reserve_minor'] as int),
          ),
          amount('Delivery reserve', plan!['delivery_reserve_minor']),
          small(
            tr(
              'Delivery is a reserve you enter, not a supplier shipping quote. Final charges are shown on Arogga.',
            ),
          ),
        ],
      ),
    ),
    if ((plan!['unpriced_count'] as int) > 0) missingNotice(),
    note(
      tr(
        'Prices include whole sales packs. Any extra units are packaging surplus, not an instruction to take more medicine.',
      ),
      color: blue,
    ),
    ActionButton(
      tr(plan!['full_total_minor'] == null
          ? 'Use estimate for priced medicines'
          : 'Use Full Estimate'),
      onTap: (plan!['rows'] as List).any((r) => r['included'] == true)
          ? () => useBudget(c, false)
          : null,
    ),
    gap(12),
    ActionButton(
      tr('Set My Budget'),
      icon: Icons.account_balance_wallet_outlined,
      onTap: () => go(c, 'budget'),
    ),
    gap(12),
    TextButton(
      onPressed: () => go(c, 'pharmacies'),
      child: Text(tr('Buy in person · Find nearby pharmacies')),
    ),
  ];

  Widget partialPackNotice(Map row) => small(
    tr('Selected {count} of {total} required packs')
        .replaceAll('{count}', digits(row['packs']))
        .replaceAll('{total}', digits(row['required_packs'])),
  );

  List<Widget> budgetForm(BuildContext c) => [
    Tile(
      outlined: false,
      child: Form(
        key: form,
        child: Column(
          children: [
            TextFormField(
              controller: budgetInput,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(
                labelText: tr('Total budget (BDT, including delivery)'),
              ),
              validator: amountValid,
            ),
            gap(14),
            TextFormField(
              controller: deliveryInput,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(
                labelText: tr('Delivery reserve (BDT)'),
              ),
              validator: (v) => tr(
                amountValid(v) ??
                    ((minorAmount(v ?? '') ?? 0) > 10000000
                        ? 'Delivery reserve is too large'
                        : null),
              ),
            ),
            gap(12),
            small(
              tr(
                'The reserve is not a live delivery quote. Change it when the supplier shows the actual fee.',
              ),
            ),
          ],
        ),
      ),
    ),
    Tile(
      outlined: false,
      color: soft,
      child: amount(
        'Full purchase estimate',
        plan?['full_total_minor'],
        big: true,
      ),
    ),
    if ((plan?['unpriced_count'] as int? ?? 0) > 0) missingNotice(),
    note(
      tr(
        'See how many individual units fit your budget, then check separately what Arogga can supply in packs.',
      ),
    ),
    ActionButton(
      tr('Calculate Budget'),
      icon: Icons.calculate_outlined,
      onTap: () => useBudget(c, true),
    ),
  ];

  Future<void> useBudget(BuildContext c, bool custom) async {
    if (custom && !(form.currentState?.validate() ?? false)) return;
    final s = Scope.of(c);
    setState(() => busy = true);
    try {
      s.budgetSet = custom;
      if (custom) {
        s.budget = minorAmount(budgetInput.text)!;
        s.delivery = minorAmount(deliveryInput.text)!;
      }
      await s.commit();
      if (s.needsSignIn) {
        throw StateError(
          'Budget saved on this device. Sign in again to calculate prices and prepare the cart.',
        );
      }
      final next = await s.purchasePlan(automatic: true);
      s.selectedIds
        ..clear()
        ..addAll(
          (next['rows'] as List)
              .where((r) => r['included'] == true)
              .map<String>((r) => r['medicine_id'] as String),
        );
      await s.commit();
      if (c.mounted) go(c, custom ? 'budget-result' : 'quantities');
    } catch (e) {
      if (mounted) setState(() => error = '$e');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  List<Widget> individualEstimate(BuildContext c, int budget) {
    final state = Scope.of(c);
    final delivery = plan!['delivery_reserve_minor'] as int? ?? 0;
    final priced = <UnitNeed>[];
    final unavailable = <String>[];
    for (final row in rows) {
      final units =
          row['purchase_units'] as int? ?? row['prescribed_units'] as int? ?? 0;
      if (units <= 0) continue;
      final id = row['medicine_id'] as String;
      final label = [
        row['name'],
        row['strength'],
      ].whereType<String>().join(' ').trim();
      final med = state.medicines.where((m) => m.id == id).firstOrNull;
      final quote = row['quote'];
      final price = quote is Map
          ? estimatedUnitMinor(
              quote['pack_price_minor'] as int?,
              quote['units_per_pack'] as int?,
            )
          : med != null && med.priceConfirmed && med.quoteId == null
          ? med.unitPrice
          : null;
      if (med?.verified != true || price == null || price <= 0) {
        unavailable.add(
          '$label — ${med?.verified != true ? 'review prescription' : 'no verified unit price'}',
        );
        continue;
      }
      priced.add(UnitNeed(id, units, price, label: label));
    }
    final selected = allocateUnits(priced, budget - delivery);
    final subtotal = priced.fold<int>(
      0,
      (sum, m) => sum + m.unitMinor * selected[m.id]!,
    );
    final total = subtotal > 0 ? subtotal + delivery : 0;
    return [
      Heading(tr('Individual-unit budget estimate')),
      note(
        tr(
          'A cost estimate for a pharmacy that sells individual units. It is not an Arogga order or a change to your prescription. Confirm availability and ask your pharmacist about any shortfall.',
        ),
        color: blue,
      ),
      if (priced.isEmpty)
        Text(
          tr(
            'Review medicines and get a verified price to calculate quantities.',
          ),
        ),
      for (final m in priced)
        Tile(
          outlined: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                tr(m.label),
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              small(
                tr(
                  '${selected[m.id]} of ${m.requested} units · ${money(m.unitMinor)} per unit',
                ),
              ),
              if (selected[m.id] == 0)
                small(tr('Not affordable in this estimate.'))
              else
                Text(tr(money(m.unitMinor * selected[m.id]!))),
            ],
          ),
        ),
      for (final label in unavailable) small(tr(label)),
      Tile(
        outlined: false,
        color: soft,
        child: Column(
          children: [
            amount('Individual-unit subtotal', subtotal),
            amount('Delivery reserve included', subtotal > 0 ? delivery : 0),
            amount('Estimated total', total, big: true),
            amount('Budget remaining', budget - total),
          ],
        ),
      ),
      Heading(tr('Arogga pack estimate')),
    ];
  }

  List<Widget> result(BuildContext c) {
    final total = plan!['full_total_minor'] as int?;
    final budget = plan!['budget_minor'] as int?;
    return [
      if ((plan!['delivery_shortfall_minor'] as int? ?? 0) > 0)
        note(
          tr(
            'Budget is below the delivery reserve. No medicine purchase fits until the budget or reserve is adjusted.',
          ),
        ),
      if (budget != null) ...individualEstimate(c, budget),
      Tile(
        outlined: false,
        child: Column(
          children: [
            amount('Your budget', budget, big: true),
            amount('Full purchase estimate', total, big: true),
            if (plan!['shortfall_minor'] != null)
              amount(
                'Additional amount for full list',
                plan!['shortfall_minor'],
              ),
          ],
        ),
      ),
      if (total != null && total > 0 && budget != null) ...[
        Heading(tr('Budget progress')),
        ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: LinearProgressIndicator(
            minHeight: 12,
            value: (budget / total).clamp(0.0, 1.0),
          ),
        ),
        gap(15),
      ],
      Tile(
        outlined: false,
        child: Column(
          children: [
            amount('Delivery reserve', plan!['delivery_reserve_minor']),
            amount('Selected medicine cost', plan!['selected_subtotal_minor']),
            amount('Selected total', plan!['selected_total_minor'], big: true),
          ],
        ),
      ),
      if (plan!['incomplete'] == true)
        note(
          tr(
            'Your current basket does not include every medicine you still need. Review exclusions with a pharmacist; your prescription remains unchanged.',
          ),
        ),
      ActionButton(
        tr('Review Arogga Pack Quantities'),
        onTap: () => go(c, 'quantities'),
      ),
    ];
  }

  List<Widget> quantities(BuildContext c) {
    final s = Scope.of(c);
    return [
      if ((plan!['delivery_shortfall_minor'] as int? ?? 0) > 0) ...[
        note(
          tr(
            'Your total budget is below the delivery reserve. Available for medicines: ৳0. Adjust your budget or delivery reserve.',
          ),
        ),
        TextButton(
          onPressed: () => go(c, 'budget'),
          child: Text(tr('Adjust budget / delivery')),
        ),
      ],
      for (final row in rows)
        Tile(
          outlined: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  tr('${row['name']} ${row['strength']}'),
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                  ),
                ),
                subtitle: small(
                  tr('${row['prescribed_units']} prescribed units'),
                ),
                value: row['included'] == true,
                onChanged:
                    row['review_required'] == true ||
                        row['reason'] == 'Already purchased' ||
                        row['line_total_minor'] == null
                    ? null
                    : (v) async {
                        setState(() => busy = true);
                        if (v == true)
                          s.selectedIds.add(row['medicine_id']);
                        else
                          s.selectedIds.remove(row['medicine_id']);
                        try {
                          await s.commit();
                          await load();
                        } catch (e) {
                          if (mounted)
                            setState(() {
                              error = '$e';
                              busy = false;
                            });
                        }
                      },
              ),
              Pill(
                tr(
                  row['included'] == true
                      ? 'Included'
                      : row['reason'] == 'Already purchased'
                      ? 'Already purchased'
                      : 'Not Included',
                ),
                color: row['included'] == true ? mint : muted,
              ),
              gap(8),
              amount('Estimated price', row['line_total_minor']),
              if (row['required_packs'] != null) partialPackNotice(row),
              if (row['quote'] != null)
                small(
                  tr(
                    'Buy ${row['packs']} whole pack(s) · ${row['supplied_units']} units supplied',
                  ),
                ),
              if (row['affordable_units'] != null && row['required_packs'] == null)
                small(
                  tr(
                    'Individually affordable: ${row['affordable_units']} / ${row['purchase_units'] ?? row['prescribed_units']} units to buy. Cost comparison only.',
                  ),
                ),
              if (row['included'] != true)
                small(tr(row['reason']), color: muted),
              if (row['review_required'] == true)
                TextButton(
                  onPressed: () =>
                      confirmMedicine(row['medicine_id'] as String),
                  child: Text(tr('Confirm medicine details & include')),
                ),
              if (row['review_required'] == true)
                TextButton(
                  onPressed: () async {
                    await Navigator.of(
                      c,
                    ).pushNamed('/medicine', arguments: row['medicine_id']);
                    if (mounted) await load();
                  },
                  child: Text(tr('Review medicine to enable purchase')),
                ),
            ],
          ),
        ),
      Tile(
        outlined: false,
        color: soft,
        child: Column(
          children: [
            amount('Selected medicines', plan!['selected_subtotal_minor']),
            amount('Delivery charged for this basket', plan!['delivery_minor']),
            amount(
              'Configured delivery reserve',
              plan!['delivery_reserve_minor'],
            ),
            amount('Total', plan!['selected_total_minor'], big: true),
            if (plan!['remaining_minor'] != null)
              amount('Budget remaining', plan!['remaining_minor']),
          ],
        ),
      ),
      note(
        tr(
          'Only complete prescribed quantities are selected automatically. Individual affordability is not a dosing recommendation.',
        ),
      ),
      ActionButton(tr('Review Selections'), onTap: () => go(c, 'basket')),
    ];
  }

  List<Widget> basket(BuildContext c) =>
      widget.only == null ? fullBasket(c) : buyOnly(c);

  /// The Buy button's page: only the medicines that are running out.
  List<Widget> buyOnly(BuildContext c) {
    final picked = [
      for (final r in rows)
        if (widget.only!.contains(r['medicine_id'])) r,
    ];
    final ready = picked.any(
      (r) => r['included'] == true && r['cart_eligible'] == true,
    );
    return [
      for (final r in picked)
        Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: const Color(0xFFE6EDFF), width: 1.5),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '${r['name']} ${r['strength']}'.trim(),
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  color: navy,
                ),
              ),
              gap(4),
              Text(
                tr('{value} needed').replaceAll(
                  '{value}',
                  digits(r['prescribed_units'] ?? ''),
                ),
                style: const TextStyle(fontSize: 16, color: ink2),
              ),
              if (r['line_total_minor'] != null) ...[
                gap(6),
                Text(
                  money(r['line_total_minor']),
                  style: const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                    color: navy,
                  ),
                ),
              ] else ...[
                gap(8),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(48),
                  ),
                  onPressed: () async {
                    await Navigator.of(c).push(
                      MaterialPageRoute<void>(
                        builder: (_) => PriceLookupLive(
                          medicineId: r['medicine_id'] as String,
                        ),
                      ),
                    );
                    if (mounted) load();
                  },
                  icon: const Icon(Icons.search),
                  label: Text(tr('Find the price')),
                ),
              ],
            ],
          ),
        ),
      if (picked.isEmpty)
        note(tr('This medicine does not need buying right now.'), color: blue),
      gap(6),
      ActionButton(
        tr('Prepare Cart on Arogga'),
        icon: Icons.shopping_cart_outlined,
        onTap: plan!['cart_ready'] == true && ready ? () => openCart(c) : null,
      ),
      gap(12),
      ActionButton(
        tr('Buy at a Nearby Pharmacy'),
        icon: Icons.local_pharmacy_outlined,
        onTap: () => go(c, 'pharmacies'),
      ),
    ];
  }

  List<Widget> fullBasket(BuildContext c) => [
    if (plan!['cart_ready'] != true)
      note(
        tr(
          'Cart preparation needs at least one selected, reviewed medicine with a current exact product price, within your budget. Use Review Quantities to resolve the reason shown for each excluded item.',
        ),
      ),
    TextButton(
      onPressed: () => go(c, 'quantities'),
      child: Text(tr('Review quantities and medicine details')),
    ),
    for (final included in [true, false]) ...[
      Heading(tr(included ? 'Included' : 'Not Included')),
      for (final r in rows.where((r) => (r['included'] == true) == included))
        Tile(
          outlined: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                tr('${r['name']} ${r['strength']}'),
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              gap(6),
              small(
                tr(
                  '${r['prescribed_units']} prescribed units · ${r['reason']}',
                ),
              ),
              if (r['review_required'] == true)
                TextButton(
                  onPressed: () => confirmMedicine(r['medicine_id'] as String),
                  child: Text(tr('Confirm medicine details & include')),
                ),
              if (r['line_total_minor'] != null)
                amount('Estimated price', r['line_total_minor']),
              if (r['required_packs'] != null) partialPackNotice(r),
              if (r['included'] == true && r['cart_eligible'] != true)
                small(
                  tr(
                    'An exact, current Arogga product match is required for cart assistance.',
                  ),
                  color: Colors.orange,
                ),
            ],
          ),
        ),
    ],
    Tile(
      outlined: false,
      color: soft,
      child: Column(
        children: [
          amount('Medicines', plan!['selected_subtotal_minor']),
          amount('Delivery charged for this basket', plan!['delivery_minor']),
          amount(
            'Configured delivery reserve',
            plan!['delivery_reserve_minor'],
          ),
          amount('Basket total', plan!['selected_total_minor'], big: true),
        ],
      ),
    ),
    if (plan!['incomplete'] == true) ...[
      note(
        tr(
          'Incomplete prescription basket. Review excluded items with your pharmacist.',
        ),
      ),
      CheckboxListTile(
        contentPadding: EdgeInsets.zero,
        value: acceptIncomplete,
        onChanged: (v) => setState(() => acceptIncomplete = v ?? false),
        title: Text(
          tr(
            'I understand which medicines are excluded. This does not mark their details as reviewed or change my prescription.',
          ),
          style: TextStyle(fontSize: 12),
        ),
      ),
    ],
    if (plan!['duplicate_products'] == true)
      note(
        tr(
          'The same supplier product is matched to more than one medicine entry. Review duplicate entries before using the cart assistant.',
        ),
      ),
    ActionButton(
      tr('Prepare Cart on Arogga'),
      icon: Icons.shopping_cart_outlined,
      onTap:
          plan!['cart_ready'] != true ||
              plan!['incomplete'] == true && !acceptIncomplete
          ? null
          : () => openCart(c),
    ),
    gap(12),
    ActionButton(
      tr('Buy at a Nearby Pharmacy'),
      icon: Icons.local_pharmacy_outlined,
      onTap: () => go(c, 'pharmacies'),
    ),
    gap(10),
    TextButton(
      onPressed: () => go(c, 'budget'),
      child: Text(tr('Adjust budget')),
    ),
    small(
      tr(
        'The assistant works in your on-device Arogga session. You review the cart, handle login/prescription verification and complete payment manually.',
      ),
    ),
  ];

  Future<void> openCart(BuildContext c) async {
    setState(() => busy = true);
    try {
      final fresh = await Scope.of(c).purchasePlan();
      String signature(Map<String, dynamic> p) => jsonEncode(
        (p['rows'] as List)
            .where((r) => r['included'] == true)
            .map(
              (r) => [
                r['medicine_id'],
                r['line_total_minor'],
                r['packs'],
                r['quote']?['quote_id'],
              ],
            )
            .toList(),
      );
      if (signature(fresh) != signature(plan!) || fresh['cart_ready'] != true) {
        if (mounted)
          setState(() {
            plan = fresh;
            error =
                'The estimate changed. Refresh and review the basket before continuing.';
            acceptIncomplete = false;
          });
        return;
      }
      if (!c.mounted) return;
      await Navigator.push(
        c,
        MaterialPageRoute(
          builder: (_) => AroggaCartLive(
            rows: (fresh['rows'] as List)
                .where((r) => r['included'] == true)
                .map((r) => Map<String, dynamic>.from(r))
                .toList(),
          ),
        ),
      );
    } catch (e) {
      if (mounted) setState(() => error = '$e');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  String? amountValid(String? v) =>
      minorAmount(v ?? '') == null || (minorAmount(v ?? '') ?? 0) > 100000000
      ? 'Enter a non-negative BDT amount with up to two decimals'
      : null;
}

/// Buy button: select just these medicines and open their own Buy page,
/// not the whole medicine list.
Future<void> buyMedicines(
  BuildContext c,
  AppState s,
  List<String> ids,
) async {
  s.selectedIds
    ..clear()
    ..addAll(ids);
  try {
    await s.commit();
  } catch (_) {}
  if (c.mounted) go(c, 'basket', arguments: ids);
}
