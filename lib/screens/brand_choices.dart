import '../localization.dart';

import 'package:flutter/material.dart';

import '../models.dart';
import '../design.dart';
import '../services/api.dart';
import '../services/purchase_math.dart';

Future<void> showBrandChoices(
  BuildContext context,
  AppState state,
  Medicine medicine,
) async {
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => FractionallySizedBox(
      heightFactor: .72,
      child: _BrandChoices(state: state, medicine: medicine),
    ),
  );
}

class _BrandChoices extends StatefulWidget {
  const _BrandChoices({required this.state, required this.medicine});
  final AppState state;
  final Medicine medicine;

  @override
  State<_BrandChoices> createState() => _BrandChoicesState();
}

class _BrandChoicesState extends State<_BrandChoices> {
  late Future<dynamic> data;
  var saving = false;
  String? owner, failure;

  /// Arogga price per alternative id: a quote, or null when not found.
  final prices = <String, Map<String, dynamic>?>{};

  /// Alternatives whose price could not be checked (connection problem).
  final unreachable = <String>{};
  var fetching = false;

  String get path =>
      '/medicine-brands/${Uri.encodeComponent(widget.medicine.id)}';

  @override
  void initState() {
    super.initState();
    owner = widget.state.userId;
    data = fetchOptions();
  }

  Future<dynamic> fetchOptions() =>
      widget.state.api.request('GET', path).then((root) {
        fetchPrices(root);
        return root;
      });

  /// A block body: a setState callback must not return the Future.
  void reload() => setState(() {
    data = fetchOptions();
  });

  /// Looks up each alternative on Arogga so the list can be compared by
  /// price. A listing whose strength or form differs counts as not found.
  /// One at a time: each lookup reads several supplier pages, and parallel
  /// lookups overload the supplier and time out.
  Future<void> fetchPrices(dynamic root) async {
    if (fetching) return;
    fetching = true;
    final items = root is Map ? root['candidates'] as List? ?? [] : [];
    try {
      for (final raw in items.whereType<Map>()) {
        final id = raw['id'] as String;
        if (prices.containsKey(id)) continue;
        if (!mounted || owner != widget.state.userId) return;
        if (unreachable.remove(id)) setState(() {});
        Map<String, dynamic>? q;
        var reached = true;
        try {
          final response = await widget.state.api.request(
            'POST',
            '/market/resolve',
            {
              'name': raw['name'],
              'strength': raw['strength'],
              'form': raw['form'],
            },
          );
          q = Map<String, dynamic>.from(response as Map);
          final same =
              strengthKey(raw['strength'] as String) ==
                  strengthKey(q['strength'] as String) &&
              quantityFormKey(raw['form'] as String) ==
                  quantityFormKey(q['form'] as String);
          if (!same) q = null;
        } on ApiError catch (e) {
          reached = e.status == 409;
        } catch (_) {
          reached = false;
        }
        if (!mounted || owner != widget.state.userId) return;
        setState(() {
          if (reached) {
            prices[id] = q;
          } else {
            unreachable.add(id);
          }
        });
      }
    } finally {
      fetching = false;
      if (mounted) setState(() {});
    }
  }

  String priceLine(String id) {
    if (unreachable.contains(id)) {
      return tr('Could not check the price now');
    }
    if (!prices.containsKey(id)) return tr('Checking the Arogga price…');
    final q = prices[id];
    if (q == null) return tr('Not found on Arogga');
    return tr('Arogga: {value} each · {value}')
        .replaceFirst('{value}', money(q['unit_price_minor'] as int))
        .replaceFirst(
          '{value}',
          '${money(q['pack_price_minor'] as int)} / ${q['pack_label']}'
              '${q['available'] == true ? '' : ' · ${tr('Listed unavailable')}'}',
        );
  }

  bool cheaper(String id, int? mine) {
    final unit = prices[id]?['unit_price_minor'];
    return mine != null && unit is int && unit < mine;
  }

  Future<void> choose(String? id, String label) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(
          tr(
            id == null
                ? 'Clear preferred brand?'
                : 'Save $label as a preference?',
          ),
        ),
        content: Text(
          tr(
            'The prescription will remain unchanged. Ask a pharmacist to verify the exact product before buying or switching brands.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: Text(tr('Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: Text(tr('Confirm')),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true || owner != widget.state.userId) return;
    setState(() {
      saving = true;
      failure = null;
    });
    try {
      await widget.state.api.request('PUT', path, {
        'alternative_id': id,
        'confirmed': true,
      });
      if (mounted && owner == widget.state.userId) {
        reload();
      }
    } catch (_) {
      if (mounted)
        setState(
          () => failure =
              'The preference was not saved. Check your connection and the current prescription.',
        );
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    child: FutureBuilder<dynamic>(
      future: data,
      builder: (_, snapshot) {
        if (owner != widget.state.userId)
          return Center(child: Text(tr('Sign in again to view your records.')));
        final m = widget.medicine;
        final root = snapshot.data;
        final items = root is Map ? root['candidates'] as List? ?? [] : [];
        final selected = root is Map ? root['preferred_id'] : null;
        final mine = m.unitPrice > 0 ? m.unitPrice : null;
        return ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text(
              tr('Brand alternatives'),
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 10),
            Text(tr('Prescribed: ${m.name} ${m.strength} · ${m.form}')),
            if (mine != null)
              Text(
                tr(
                  'Your medicine: {value} each',
                ).replaceAll('{value}', money(mine)),
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            Text(
              tr(
                'Compare ingredient, strength, dosage form and release type. Product listings do not confirm stock. Ask a pharmacist before switching.',
              ),
            ),
            if (snapshot.connectionState != ConnectionState.done || saving)
              const LinearProgressIndicator(),
            if (snapshot.hasError) ...[
              Text(
                tr(
                  'Alternatives are unavailable. Sync the prescription and try again.',
                ),
              ),
              TextButton(onPressed: reload, child: Text(tr('Try again'))),
            ],
            if (!m.verified)
              Text(
                tr(
                  'Review and save this medicine before choosing alternatives.',
                ),
              ),
            if (snapshot.hasData && m.verified && items.isEmpty)
              Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Text(
                  tr(
                    'This brand, strength or dosage form is not yet supported. Check the saved spelling and strength. We will not guess an alternative.',
                  ),
                ),
              ),
            if (failure != null) Text(tr(failure!)),
            for (final raw in items.whereType<Map>())
              Tile(
                outlined: false,
                child: ListTile(
                  leading: Icon(
                    selected == raw['id']
                        ? Icons.check_circle
                        : Icons.medication_outlined,
                  ),
                  title: Text(tr('${raw['name']} · ${raw['strength']}')),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        "${raw['manufacturer']}\n${raw['ingredients']} · "
                        "${tr((raw['form_label'] ?? raw['form']) as String)} · "
                        "${tr(raw['release'] == 'delayed' ? 'Delayed release' : 'Regular release')}",
                      ),
                      const SizedBox(height: 4),
                      Text(
                        priceLine(raw['id'] as String),
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: cheaper(raw['id'] as String, mine)
                              ? const Color(0xFF0E7C3A)
                              : navy,
                        ),
                      ),
                      if (cheaper(raw['id'] as String, mine))
                        Text(
                          tr('Cheaper than yours'),
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF0E7C3A),
                          ),
                        ),
                    ],
                  ),
                  trailing: FilledButton.tonal(
                    style: medicineActionStyle,
                    onPressed: saving || selected == raw['id']
                        ? null
                        : () => choose(
                            raw['id'] as String,
                            raw['name'] as String,
                          ),
                    child: Text(
                      tr(selected == raw['id'] ? 'Preferred' : 'Select'),
                    ),
                  ),
                ),
              ),
            if (unreachable.isNotEmpty && !fetching)
              TextButton.icon(
                onPressed: () => fetchPrices(root),
                icon: const Icon(Icons.refresh),
                label: Text(tr('Check prices again')),
              ),
            if (selected != null)
              TextButton(
                onPressed: saving ? null : () => choose(null, ''),
                child: Text(tr('Clear preferred brand')),
              ),
          ],
        );
      },
    ),
  );
}
