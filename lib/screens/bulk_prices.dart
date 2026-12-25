import '../localization.dart';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../design.dart';
import '../models.dart';
import '../services/api.dart';
import '../services/purchase_math.dart';

/// What differs between the medicine as entered and the listing found, in
/// words the user can check against the prescription.
List<String> matchWarnings(Medicine med, Map<String, dynamic> q) {
  final notes = {for (final n in q['match_notes'] as List? ?? []) '$n'};
  final listedStrength = '${q['strength'] ?? ''}';
  return [
    if (notes.contains('name_differs')) 'The name is not exactly the same.',
    if (med.strength.trim().isEmpty)
      'No strength was entered. Check that this is the right one.'
    else if (listedStrength.isNotEmpty &&
        !sameStrength(med.strength, listedStrength))
      'The strength is different from your medicine. Check the prescription.',
    if (med.form.trim().isNotEmpty &&
        quantityFormKey(med.form) != quantityFormKey('${q['form']}'))
      'The form (tablet, syrup...) is different.',
  ];
}

Future<String?> updateAllPrices(
  BuildContext c,
  AppState s,
  ValueChanged<String> progress,
) async {
  final account = s.userId;
  final medicines = s.medicines.where((m) => m.neededToBuy > 0).toList();
  if (medicines.isEmpty) return 'There is nothing to price.';
  final found = <({Medicine original, Map<String, dynamic> quote})>[];
  final issues = <String>[];
  var done = 0;
  for (final med in medicines) {
    if (!c.mounted || s.userId != account || !s.signedIn) return null;
    progress(
      'Checking ${digits(++done)}/${digits(medicines.length)} · ${med.name}',
    );
    try {
      // Searched like a person would: the name, plus the strength and form
      // when known. Differences are shown below; the user decides.
      final response = await s.api.request('POST', '/market/resolve', {
        'name': med.name,
        'strength': lookupStrength(med.name, med.strength),
        'form': med.form,
      });
      found.add((original: med, quote: Map<String, dynamic>.from(response as Map)));
    } catch (e) {
      // A readable reason, translated; never "Bad state: ..." or a raw error.
      final reason = e is StateError
          ? e.message
          : e is ApiError
          ? e.message
          : 'Could not check the price now';
      issues.add('${med.name}: ${tr(reason)}');
    }
  }
  if (!c.mounted || s.userId != account || !s.signedIn) return null;
  if (found.isEmpty) {
    await showDialog<void>(
      context: c,
      builder: (d) => AlertDialog(
        title: Text(tr('No prices updated')),
        content: SingleChildScrollView(child: Text(issues.join('\n\n'))),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d),
            child: Text(tr('Done')),
          ),
        ],
      ),
    );
    return 'Existing prices were kept.';
  }
  final confirmed = <String>{};
  final approved = await showDialog<bool>(
    context: c,
    builder: (d) => StatefulBuilder(
      builder: (context, redraw) => AlertDialog(
        title: Text(tr('Review price matches')),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                tr(
                  'Select each exact brand, strength and form. Prices are for the listed pack; prescribe and log quantities in individual units.',
                ),
              ),
              for (final item in found) ...[
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    tr(
                      item.original.name +
                          ' → ' +
                          (item.quote['product_name'] as String),
                    ),
                  ),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        tr(
                          '${item.quote['strength']} · ${item.quote['form']} · ${money(item.quote['pack_price_minor'] as int)} / ${item.quote['pack_label']}${item.quote['available'] == true ? '' : ' · ${tr('Listed unavailable')}'}',
                        ),
                      ),
                      for (final w in matchWarnings(item.original, item.quote))
                        Text(
                          '⚠ ${tr(w)}',
                          style: const TextStyle(
                            color: Color(0xFFB26A00),
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                    ],
                  ),
                  value: confirmed.contains(item.original.id),
                  onChanged: (v) => redraw(() {
                    if (v == true) {
                      confirmed.add(item.original.id);
                    } else {
                      confirmed.remove(item.original.id);
                    }
                  }),
                ),
                TextButton(
                  onPressed: () => launchUrl(
                    Uri.parse(item.quote['source_url'] as String),
                    mode: LaunchMode.externalApplication,
                  ),
                  child: Text(tr('View supplier listing')),
                ),
              ],
              for (final issue in issues)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(issue),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d, false),
            child: Text(tr('Cancel')),
          ),
          TextButton(
            onPressed: confirmed.isEmpty ? null : () => Navigator.pop(d, true),
            child: Text(tr('Apply selected prices')),
          ),
        ],
      ),
    ),
  );
  if (approved != true || !c.mounted || s.userId != account || !s.signedIn)
    return null;
  var updated = 0;
  for (final item in found) {
    if (!confirmed.contains(item.original.id)) continue;
    final live = s.medicines.where((m) => m.id == item.original.id).firstOrNull;
    if (live == null ||
        live.name != item.original.name ||
        live.strength != item.original.strength ||
        live.form != item.original.form ||
        live.neededToBuy == 0 ||
        (item.quote['expires_at'] as int) <=
            DateTime.now().millisecondsSinceEpoch ~/ 1000)
      continue;
    live.quoteId = item.quote['quote_id'] as String;
    live.quantityUnit = item.quote['base_unit'] as String;
    live.priceQuote = item.quote;
    live.productMatchConfirmed = true;
    live.unitPrice = item.quote['unit_price_minor'] as int;
    live.priceConfirmed = false;
    updated++;
  }
  if (updated > 0) await s.commit();
  return updated == 0
      ? 'No selected prices could be applied.'
      : tr(
          'Prices saved for {value} medicines. Other entries were kept.',
        ).replaceAll('{value}', digits(updated));
}
