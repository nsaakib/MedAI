import '../localization.dart';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../design.dart';
import '../motion.dart';
import '../models.dart';
import '../services/doctors_directory.dart';
import 'workspace.dart';

class CareLive extends StatefulWidget {
  const CareLive({super.key});
  @override
  State<CareLive> createState() => _CareLiveState();
}

class _CareLiveState extends State<CareLive> {
  String area = '';
  bool pharmacy = false;
  String problem = problems.first.$1;
  List<DoctorListing>? doctors;
  bool unavailable = false;

  // Plain problems mapped to the directory's own specialty names, with the
  // design's tile colours.
  static const problems = [
    ('Medicine (problem)', 'Medicine', Color(0xFFE5EFFF), Color(0xFFBFD8FF)),
    ('Heart disease', 'Cardiology', Color(0xFFFFEED5), Color(0xFFFFD4B7)),
    ('Diabetes', 'Diabetes', Color(0xFFD9F7EB), Color(0xFFAEEADD)),
    ('Kidney', 'Nephrology', Color(0xFFEDE8FF), Color(0xFFD3C3FF)),
    ('Children', 'Pediatrics', Color(0xFFE0F4FF), Color(0xFFB5E5F5)),
    ('Bones', 'Orthopedics', Color(0xFFF2F5FF), Color(0xFFD6DEF7)),
  ];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final rows = await DoctorsDirectory.bundled();
      if (mounted) setState(() => doctors = rows);
    } catch (_) {
      if (mounted) setState(() => unavailable = true);
    }
    if (!DoctorsDirectory.hasRemote) return;
    try {
      final rows = await DoctorsDirectory.remote();
      if (rows.isNotEmpty && mounted) setState(() => doctors = rows);
    } catch (_) {}
  }

  Widget _tab(String label, bool on, VoidCallback tap) => Expanded(
    child: Material(
      color: on ? Colors.white : Colors.transparent,
      elevation: on ? 3 : 0,
      shadowColor: const Color(0x262060FF),
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: tap,
        child: SizedBox(
          height: 52,
          child: Center(
            child: Text(
              tr(label),
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: on ? navy : ink2,
              ),
            ),
          ),
        ),
      ),
    ),
  );

  Widget _doctor(BuildContext c, DoctorListing d) => Container(
    margin: const EdgeInsets.only(bottom: 14),
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(22),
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
        Row(
          children: [
            Container(
              width: 60,
              height: 60,
              decoration: const BoxDecoration(
                color: Color(0xFFEEF2FF),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.person_outline, color: blue, size: 32),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    tr(d.name),
                    style: const TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.w700,
                      color: navy,
                    ),
                  ),
                  Text(
                    tr(d.specialty),
                    style: const TextStyle(fontSize: 15, color: ink2),
                  ),
                ],
              ),
            ),
          ],
        ),
        gap(10),
        if (d.hospital.isNotEmpty)
          Text(
            tr('Chamber: {value}').replaceAll('{value}', tr(d.hospital)),
            style: const TextStyle(fontSize: 16, color: navy),
          ),
        Text(
          tr(d.hours.isEmpty ? 'Hours not listed' : d.hours),
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: Color(0xFF0A6B51),
          ),
        ),
        gap(10),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(50),
                  shape: const StadiumBorder(),
                  side: const BorderSide(color: Color(0xFFCFDBFF), width: 1.5),
                  foregroundColor: const Color(0xFF145AE0),
                ),
                onPressed: () => go(c, 'doctor-profile', arguments: d),
                child: Text(
                  tr('Profile'),
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
            if (d.phone != null) ...[
              const SizedBox(width: 8),
              Expanded(
                child: DecoratedBox(
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      colors: [Color(0xFF285BFF), Color(0xFF12B4F9)],
                    ),
                    borderRadius: BorderRadius.all(Radius.circular(25)),
                  ),
                  child: TextButton(
                    style: TextButton.styleFrom(
                      foregroundColor: Colors.white,
                      minimumSize: const Size.fromHeight(50),
                      shape: const StadiumBorder(),
                    ),
                    onPressed: () => launchUrl(d.phone!),
                    child: Text(
                      tr('Call chamber'),
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext c) {
    final specialty = problems.firstWhere((p) => p.$1 == problem).$2;
    final matches = (doctors ?? const <DoctorListing>[])
        .where((d) => d.matchesSpecialty(specialty))
        .toList();
    return AppFrame(
      back: true,
      title: tr('Nearby care'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(5),
            decoration: BoxDecoration(
              color: const Color(0xFFF5F8FF),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              children: [
                _tab(
                  'Doctor',
                  !pharmacy,
                  () => setState(() => pharmacy = false),
                ),
                const SizedBox(width: 8),
                _tab(
                  'Pharmacy',
                  pharmacy,
                  () => setState(() => pharmacy = true),
                ),
              ],
            ),
          ),
          gap(14),
          if (!pharmacy) ...[
            Text(
              tr('What is the problem?'),
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: navy,
              ),
            ),
            gap(14),
            GridView.count(
              crossAxisCount: 3,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
              childAspectRatio: 1.9,
              children: [
                for (final (label, _, fill, edge) in problems)
                  Material(
                    color: fill,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                      side: BorderSide(
                        color: problem == label ? navy : edge,
                        width: problem == label ? 2.5 : 1.5,
                      ),
                    ),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(16),
                      onTap: () => setState(() => problem = label),
                      child: Center(
                        child: Text(
                          tr(label),
                          textAlign: TextAlign.center,
                          maxLines: 2,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: navy,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            gap(14),
            if (doctors == null && !unavailable)
              const Center(child: CircularProgressIndicator())
            else if (matches.isEmpty)
              note(
                tr('No doctors for this problem in the list yet.'),
                color: blue,
              )
            else
              for (final d in matches.take(10)) _doctor(c, d),
            TextButton(
              onPressed: () =>
                  go(c, 'doctors', arguments: {'specialty': specialty}),
              child: Text(tr('See all doctors')),
            ),
          ] else ...[
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF285BFF), Color(0xFF12B4F9)],
                ),
                borderRadius: BorderRadius.circular(29),
              ),
              child: TextButton(
                style: TextButton.styleFrom(
                  foregroundColor: Colors.white,
                  minimumSize: const Size.fromHeight(58),
                  shape: const StadiumBorder(),
                ),
                onPressed: () => go(c, 'pharmacies'),
                child: Text(
                  tr('Search near me'),
                  style: const TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
            gap(14),
            Text(
              tr(
                'Distance is measured in a straight line, so the road may be a little longer.',
              ),
              style: const TextStyle(fontSize: 15, color: ink2),
            ),
            gap(14),
            TextField(
              onChanged: (v) => area = v,
              decoration: InputDecoration(
                labelText: tr('Area or city (optional)'),
                hintText: tr('Dhanmondi, Dhaka'),
              ),
            ),
            gap(10),
            OutlinedButton(
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
                shape: const StadiumBorder(),
                side: const BorderSide(color: Color(0xFFCFDBFF), width: 1.5),
                foregroundColor: const Color(0xFF145AE0),
              ),
              onPressed: () => open(c, 'pharmacy'),
              child: Text(
                tr('Search another area'),
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> open(BuildContext c, String kind) async {
    final query = area.trim().isEmpty
        ? '$kind near me'
        : '$kind in ${area.trim()}';
    try {
      if (!await launchUrl(
            Uri.https('www.google.com', '/maps/search/', {
              'api': '1',
              'query': query,
            }),
            mode: LaunchMode.externalApplication,
          ) &&
          c.mounted)
        message(
          c,
          tr('Could not open Maps'),
          tr('Check that a browser or Google Maps is available.'),
        );
    } catch (e) {
      if (c.mounted) message(c, tr('Could not open Maps'), tr(e.toString()));
    }
  }
}

class ReviewRequestLive extends StatefulWidget {
  const ReviewRequestLive({super.key});
  @override
  State<ReviewRequestLive> createState() => _ReviewRequestLiveState();
}

class _ReviewRequestLiveState extends State<ReviewRequestLive> {
  final form = GlobalKey<FormState>();
  final selected = <String>{};
  String reason = '';
  bool consent = false, busy = false;
  @override
  Widget build(BuildContext c) {
    final s = Scope.of(c);
    return AppFrame(
      back: true,
      title: tr('Request a Care Review'),
      subtitle: tr(
        'A member of your configured care team will review your request.',
      ),
      child: Form(
        key: form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SyncStatus(),
            note(
              tr(
                'This queue is not an emergency service and may not be monitored continuously. Do not wait here for urgent help.',
              ),
            ),
            TextFormField(
              maxLines: 5,
              maxLength: 4000,
              decoration: InputDecoration(
                labelText: tr('What would you like reviewed?'),
              ),
              onSaved: (v) => reason = v!.trim(),
              validator: (v) => tr(
                v == null || v.trim().length < 5
                    ? 'Describe your request'
                    : null,
              ),
            ),
            Heading(tr('Choose Documents to Share')),
            for (final d in s.documents.where((d) => d['uploaded'] == true))
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  tr(
                    d['report_title'] as String? ??
                        d['kind'] as String? ??
                        'Document',
                  ),
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                subtitle: Text(
                  [
                    tr(d['kind'] as String? ?? ''),
                    if (d['created'] is int)
                      MaterialLocalizations.of(c).formatMediumDate(
                        DateTime.fromMillisecondsSinceEpoch(
                          (d['created'] as int) * 1000,
                        ).toLocal(),
                      ),
                  ].where((x) => x.isNotEmpty).join(' · '),
                  style: const TextStyle(fontSize: 14),
                ),
                value: selected.contains(d['id']),
                onChanged: (v) => setState(() {
                  if (v == true) {
                    selected.add(d['id']);
                  } else {
                    selected.remove(d['id']);
                  }
                }),
              ),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              value: consent,
              onChanged: (v) => setState(() => consent = v ?? false),
              title: Text(
                tr(
                  'I agree to share my saved profile, medicines, measurements, dose logs and selected documents with clinicians in this Med.ai care team.',
                ),
                style: TextStyle(fontSize: 15, height: 1.5),
              ),
            ),
            small(tr('Only the papers you select are sent.')),
            gap(15),
            ActionButton(
              tr(busy ? 'Submitting…' : 'Submit Review Request'),
              icon: Icons.send_outlined,
              onTap: busy || !consent ? null : submit,
            ),
          ],
        ),
      ),
    );
  }

  Future<void> submit() async {
    if (!form.currentState!.validate()) return;
    form.currentState!.save();
    setState(() => busy = true);
    try {
      await Scope.of(context).submitCase(reason, selected.toList());
      if (mounted) Navigator.pushReplacementNamed(context, '/cases');
    } catch (e) {
      if (mounted)
        message(context, tr('Request not submitted'), tr(e.toString()));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }
}

class CasesLive extends StatefulWidget {
  const CasesLive({super.key});
  @override
  State<CasesLive> createState() => _CasesLiveState();
}

class _CasesLiveState extends State<CasesLive> {
  Future<List<dynamic>>? cases;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    cases ??= load();
  }

  Future<List<dynamic>> load() async =>
      await Scope.of(context).api.request('GET', '/cases') as List<dynamic>;
  Future<void> withdraw(BuildContext c, String id) async {
    final state = Scope.of(c);
    final accepted = await showDialog<bool>(
      context: c,
      builder: (d) => AlertDialog(
        title: Text(tr('Withdraw sharing?')),
        content: Text(
          tr(
            'This stops future care-team access to this request. Images shared in another active request remain accessible. Copies already viewed or downloaded cannot be recalled.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d, false),
            child: Text(tr('Cancel')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(d, true),
            child: Text(tr('Withdraw')),
          ),
        ],
      ),
    );
    if (accepted != true) return;
    try {
      await state.api.request('POST', '/cases/$id/withdraw');
      if (mounted)
        setState(() {
          cases = load();
        });
    } catch (e) {
      if (c.mounted) message(c, tr('Could not withdraw'), tr(e.toString()));
    }
  }

  @override
  Widget build(BuildContext c) {
    Widget tab(String label, bool on, VoidCallback tap) => Expanded(
      child: Material(
        color: on ? Colors.white : Colors.transparent,
        elevation: on ? 2 : 0,
        shadowColor: const Color(0x332060FF),
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: tap,
          child: SizedBox(
            height: 52,
            child: Center(
              child: Text(
                tr(label),
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  color: on ? navy : ink2,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    String day(int secs) {
      final d = DateTime.fromMillisecondsSinceEpoch(secs * 1000).toLocal();
      final n = DateTime.now();
      if (d.year == n.year && d.month == n.month && d.day == n.day)
        return tr('Today');
      return digits(MaterialLocalizations.of(c).formatMediumDate(d));
    }

    (String, Color, Color) status(String v) => switch (v) {
      'completed' => (
        'Answer received',
        const Color(0xFFDDF8EC),
        const Color(0xFF0B7A4B),
      ),
      'needs_information' => (
        'More information needed',
        const Color(0xFFFFEED5),
        const Color(0xFF9A4B00),
      ),
      'withdrawn' => ('Withdrawn', const Color(0xFFEEF1F7), ink2),
      'in_review' => (
        'Being reviewed',
        const Color(0xFFFFEED5),
        const Color(0xFF9A4B00),
      ),
      _ => ('Sent', const Color(0xFFE5EFFF), const Color(0xFF145AE0)),
    };
    return AppFrame(
      back: true,
      title: tr('Care team'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(5),
            decoration: BoxDecoration(
              color: const Color(0xFFF5F8FF),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              children: [
                tab(
                  'My requests',
                  true,
                  () => setState(() {
                    cases = load();
                  }),
                ),
                const SizedBox(width: 5),
                tab('New request', false, () => go(c, 'handoff')),
              ],
            ),
          ),
          gap(16),
          FutureBuilder<List<dynamic>>(
            future: cases,
            builder: (c, s) {
              if (s.hasError)
                return note(
                  tr('Could not load care-team updates. Connect and refresh.'),
                  color: blue,
                );
              if (!s.hasData)
                return const Center(child: MedLoader(label: 'Loading…'));
              if (s.data!.isEmpty)
                return note(tr('No review requests yet.'), color: blue);
              return Column(
                children: [
                  for (final item in s.data!)
                    Builder(
                      builder: (_) {
                        final (label, fill, ink) = status('${item['status']}');
                        final papers =
                            (item['document_ids'] as List?)?.length ?? 0;
                        return Container(
                          margin: const EdgeInsets.only(bottom: 14),
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(22),
                            border: Border.all(
                              color: const Color(0xFFE6EDFF),
                              width: 1.5,
                            ),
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
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    child: Text(
                                      tr(item['reason']),
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 18,
                                        fontWeight: FontWeight.w700,
                                        color: navy,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 5,
                                    ),
                                    decoration: BoxDecoration(
                                      color: fill,
                                      borderRadius: BorderRadius.circular(20),
                                    ),
                                    child: Text(
                                      tr(label),
                                      style: TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w700,
                                        color: ink,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              gap(6),
                              Text(
                                tr('Sent: {value}').replaceAll(
                                      '{value}',
                                      day(item['created'] as int),
                                    ) +
                                    (papers > 0
                                        ? ' · ${tr('{value} papers').replaceAll('{value}', digits('$papers'))}'
                                        : ''),
                                style: const TextStyle(
                                  fontSize: 15,
                                  color: ink2,
                                ),
                              ),
                              for (final n in item['notes'] ?? const [])
                                Container(
                                  margin: const EdgeInsets.only(top: 12),
                                  padding: const EdgeInsets.all(14),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFE8F8F1),
                                    borderRadius: BorderRadius.circular(16),
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        n['text'],
                                        style: const TextStyle(
                                          fontSize: 16,
                                          height: 1.5,
                                          color: navy,
                                        ),
                                      ),
                                      gap(4),
                                      Text(
                                        day(n['created'] as int),
                                        style: const TextStyle(
                                          fontSize: 13,
                                          color: ink2,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              if (item['status'] != 'withdrawn')
                                Align(
                                  alignment: Alignment.centerLeft,
                                  child: TextButton(
                                    onPressed: () => withdraw(c, item['id']),
                                    child: Text(
                                      tr('Withdraw sharing'),
                                      style: const TextStyle(fontSize: 14),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        );
                      },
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
