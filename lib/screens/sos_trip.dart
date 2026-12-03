import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart' show Distance, LatLng, LengthUnit;

import 'sos_text.dart';

/// Road route from the routing service. Never a straight line.
class RoadInfo {
  const RoadInfo({this.points = const [], this.metres, this.seconds});
  final List<LatLng> points;
  final num? metres, seconds;

  factory RoadInfo.read(Map data) => RoadInfo(
    points: [
      for (final p in (data['points'] as List).cast<Map>())
        LatLng((p['lat'] as num).toDouble(), (p['lng'] as num).toDouble()),
    ],
    metres: data['distance_m'] as num?,
    seconds: data['duration_s'] as num?,
  );
}

class SosNotice extends StatelessWidget {
  const SosNotice(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xfffff3d6),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.info_outline, color: sosInk, size: 24),
          const SizedBox(width: 10),
          Expanded(child: Text(text)),
        ],
      ),
    ),
  );
}

class SosRow extends StatelessWidget {
  const SosRow({
    super.key,
    required this.icon,
    required this.title,
    this.onTap,
  });
  final IconData icon;
  final String title;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: sosWash,
    borderRadius: BorderRadius.circular(14),
    clipBehavior: Clip.antiAlias,
    child: ListTile(
      minTileHeight: 58,
      leading: Icon(icon, size: 26),
      title: Text(title, maxLines: 2, overflow: TextOverflow.ellipsis),
      trailing: const Icon(Icons.chevron_right, color: sosInk),
      onTap: onTap,
    ),
  );
}

class SosChoice extends StatelessWidget {
  const SosChoice({
    super.key,
    required this.label,
    required this.selected,
    this.icon,
    this.onTap,
  });
  final String label;
  final IconData? icon;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? Colors.white : sosInk;
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? sosInk : sosWash,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: selected ? sosInk : sosLine),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 50, minWidth: 50),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // A tick as well as a color marks the selected answer.
                  if (selected || icon != null) ...[
                    Icon(selected ? Icons.check : icon, color: color, size: 22),
                    const SizedBox(width: 8),
                  ],
                  Flexible(
                    child: Text(
                      label,
                      style: TextStyle(
                        color: color,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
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

/// Headline and one plain sentence for each status the server can report.
(String, String) sosStatus(String? state, {bool seen = false}) =>
    switch (state) {
      'queued' when seen => (
        st(
          'সেবাকেন্দ্রের স্ক্রিনে অনুরোধ এসেছে',
          'Now on the center\'s screen',
        ),
        st(
          'সেবাকেন্দ্রের উত্তরের অপেক্ষায়। এখনো অ্যাম্বুলেন্স নিশ্চিত হয়নি।',
          'Waiting for the center to answer. No ambulance is confirmed yet.',
        ),
      ),
      'queued' => (
        st('অনুরোধ পাঠানো হয়েছে', 'Request sent'),
        st(
          'সেবাকেন্দ্রের উত্তরের অপেক্ষায়। এখনো অ্যাম্বুলেন্স নিশ্চিত হয়নি।',
          'Waiting for the center to answer. No ambulance is confirmed yet.',
        ),
      ),
      'awaiting_driver' => (
        st('অপারেটর অনুরোধ দেখেছেন', 'The operator has seen it'),
        st(
          'চালকের উত্তরের অপেক্ষায়। এখনো অ্যাম্বুলেন্স নিশ্চিত হয়নি।',
          'Waiting for the driver to accept. No ambulance is confirmed yet.',
        ),
      ),
      'dispatched' => (
        st('অ্যাম্বুলেন্স নিশ্চিত হয়েছে', 'Ambulance confirmed'),
        st(
          'চালক রাজি হয়েছেন, এখন রওনা হবেন।',
          'The driver accepted and will set off.',
        ),
      ),
      'en_route' => (
        st('চালক রওনা হয়েছেন', 'The driver is on the way'),
        st('ফোন কাছে রাখুন।', 'Keep your phone close.'),
      ),
      'arrived' => (
        st('অ্যাম্বুলেন্স পৌঁছেছে', 'The ambulance has arrived'),
        st('চালকের সঙ্গে দেখা করুন।', 'Please meet the driver.'),
      ),
      'onboard' => (
        st('রোগী অ্যাম্বুলেন্সে আছেন', 'Patient on board'),
        st('হাসপাতালের পথে।', 'On the way to hospital.'),
      ),
      'cancel_requested' => (
        st('বাতিলের অনুরোধ পাঠানো হয়েছে', 'Cancellation requested'),
        st(
          'সেবাকেন্দ্র এখনো বাতিল নিশ্চিত করেনি।',
          'The center has not confirmed it yet.',
        ),
      ),
      'completed' => (
        st('সেবা শেষ হয়েছে', 'Trip completed'),
        st('আপনার সুস্থতা কামনা করি।', 'We wish you well.'),
      ),
      'cancelled' => (
        st('অনুরোধ বাতিল হয়েছে', 'Request cancelled'),
        st('কোনো অ্যাম্বুলেন্স আসছে না।', 'No ambulance is coming.'),
      ),
      'no_coverage' => (
        st('অ্যাম্বুলেন্স পাওয়া যায়নি', 'No ambulance found'),
        st(
          'কোনো অ্যাম্বুলেন্স আসছে না। এখনই ৯৯৯-এ কল করুন।',
          'No ambulance is coming. Call 999 now.',
        ),
      ),
      _ => (
        st('অবস্থা জানা যায়নি', 'Status unknown'),
        st('জরুরি হলে ৯৯৯-এ কল করুন।', 'In an emergency, call 999.'),
      ),
    };

/// Metres between the reported ambulance and the pickup, ignoring roads.
double? straightLine(Map<String, dynamic> request) {
  final at = (request['assignment'] as Map?)?['location'] as Map?;
  final to = request['pickup'] as Map?;
  if (at == null || to?['lat'] is! num || to?['lng'] is! num) return null;
  return const Distance().as(
    LengthUnit.Meter,
    LatLng((at['lat'] as num).toDouble(), (at['lng'] as num).toDouble()),
    LatLng((to!['lat'] as num).toDouble(), (to['lng'] as num).toDouble()),
  );
}

class SosTripView extends StatelessWidget {
  const SosTripView({
    super.key,
    required this.request,
    required this.road,
    required this.roadFresh,
    required this.live,
    required this.gpsAge,
    required this.onCall,
  });
  final Map<String, dynamic> request;
  final RoadInfo road;
  final bool roadFresh;

  /// Whether the server still reports the position as current.
  final bool live;

  /// Seconds since the last reported ambulance position.
  final int? gpsAge;
  final ValueChanged<String> onCall;

  static const steps = [
    'queued',
    'awaiting_driver',
    'dispatched',
    'en_route',
    'arrived',
  ];
  static const icons = [
    Icons.send,
    Icons.support_agent,
    Icons.check_circle,
    Icons.airport_shuttle,
    Icons.place,
  ];

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final state = request['status'] as String?;
    final (title, detail) = sosStatus(state, seen: request['seen_at'] != null);
    final step = state == 'onboard' ? 4 : steps.indexOf(state ?? '');
    final trip = request['assignment'] as Map?;
    final confirmed = trip != null && state != 'awaiting_driver';
    final coming = state == 'dispatched' || state == 'en_route';
    final driver = confirmed ? trip['driver'] as Map? : null;
    final org = request['org'] as Map?;
    final hospital = request['destination'] as Map?;
    final orgPhone = org?['phone']?.toString() ?? '';
    final reference = '${request['id']}';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          liveRegion: true,
          header: true,
          child: Text(title, style: text.headlineSmall),
        ),
        const SizedBox(height: 3),
        Text(detail),
        if (state == 'queued' && request['rerouted'] == true)
          Text(
            st(
              'আরেকটি সেবাকেন্দ্রকে জানানো হয়েছে।',
              'Another center has been asked.',
            ),
          ),
        if (step >= 0) ...[
          const SizedBox(height: 12),
          Semantics(
            label: st(
              '৫ ধাপের মধ্যে ${sn(step + 1)} নম্বর ধাপ',
              'Step ${step + 1} of 5',
            ),
            child: Row(
              children: [
                for (var i = 0; i < steps.length; i++) ...[
                  if (i > 0)
                    Expanded(
                      child: Container(
                        height: 4,
                        color: i <= step ? sosGreen : sosLine,
                      ),
                    ),
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: i <= step ? sosGreen : sosWash,
                      border: Border.all(
                        color: i <= step ? sosGreen : const Color(0xff8c97b5),
                        width: 1.5,
                      ),
                    ),
                    child: Icon(
                      i < step ? Icons.check : icons[i],
                      size: 21,
                      color: i <= step ? Colors.white : sosQuiet,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
        if (coming) ...[
          const SizedBox(height: 14),
          // Road times assume empty roads and badly underestimate Dhaka
          // traffic, so the patient sees road distance only, never minutes.
          if (live && roadFresh && road.metres != null)
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: sosWash,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    st(
                      'রাস্তায় ${sn((road.metres! / 1000).toStringAsFixed(1))} কিমি দূরে',
                      '${(road.metres! / 1000).toStringAsFixed(1)} km away by road',
                    ),
                    style: text.headlineSmall?.copyWith(fontSize: 28),
                  ),
                  Text(
                    st(
                      'যানজটের কারণে পৌঁছানোর সময় বলা যাচ্ছে না। ম্যাপে অ্যাম্বুলেন্সটি দেখুন।',
                      'Traffic makes the arrival time unknown. Watch the ambulance on the map.',
                    ),
                    style: text.bodySmall,
                  ),
                ],
              ),
            )
          else ...[
            if (straightLine(request) case final metres? when live)
              Text(
                st(
                  'সোজা দূরত্ব প্রায় ${sn((metres / 1000).toStringAsFixed(1))} কিমি। রাস্তায় দূরত্ব বেশি হবে।',
                  'About ${(metres / 1000).toStringAsFixed(1)} km away in a straight line. The road distance is longer.',
                ),
                style: text.titleMedium,
              ),
            Text(
              st(
                'পৌঁছানোর সময় এখন জানা যাচ্ছে না।',
                'Arrival time is not available right now.',
              ),
            ),
          ],
        ],
        if (confirmed) ...[
          const SizedBox(height: 10),
          Row(
            children: [
              Icon(
                live ? Icons.gps_fixed : Icons.gps_off,
                size: 22,
                color: live ? sosGreen : sosRed,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  gpsAge == null
                      ? st(
                          'অ্যাম্বুলেন্সের অবস্থান এখনো পাওয়া যায়নি।',
                          'The ambulance location is not available yet.',
                        )
                      : live
                      ? st(
                          'অবস্থান পাওয়া গেছে ${agoText(gpsAge!)}',
                          'Location updated ${agoText(gpsAge!)}',
                        )
                      : st(
                          'এখন সরাসরি দেখা যাচ্ছে না। ম্যাপে শেষ জানা জায়গা, ${agoText(gpsAge!)}।',
                          'Live tracking is paused. The map shows the last known place, ${agoText(gpsAge!)}.',
                        ),
                ),
              ),
            ],
          ),
        ],
        const SizedBox(height: 14),
        if (orgPhone.isNotEmpty)
          OutlinedButton.icon(
            onPressed: () => onCall(orgPhone),
            icon: const Icon(Icons.support_agent),
            label: Text(st('সেবাকেন্দ্রে কল করুন', 'Call the center')),
          ),
        const SizedBox(height: 8),
        for (final (label, value) in [
          if (driver != null) (st('চালক', 'Driver'), driver['name']),
          if (confirmed)
            (st('অ্যাম্বুলেন্স নম্বর', 'Ambulance ID'), trip['ambulance_id']),
          if (org != null) (st('সেবাকেন্দ্র', 'Center'), org['name']),
          if (hospital != null) (st('হাসপাতাল', 'Hospital'), hospital['name']),
          (
            st('অনুরোধ নম্বর', 'Request ID'),
            reference.length > 8 ? reference.substring(0, 8) : reference,
          ),
        ])
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 2, child: Text(label, style: text.bodySmall)),
                Expanded(
                  flex: 3,
                  child: Text(
                    '$value',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class SosResultView extends StatelessWidget {
  const SosResultView({
    super.key,
    required this.request,
    required this.sandbox,
  });
  final Map<String, dynamic> request;
  final bool sandbox;

  @override
  Widget build(BuildContext context) {
    final state = request['status'] as String?;
    final (title, detail) = sosStatus(state);
    final failed = state == 'no_coverage';
    final reason = !failed
        ? null
        : switch (request['reason']) {
            'equipment_or_category_unavailable' => st(
              'আপনার চাওয়া ধরন বা সুবিধার অ্যাম্বুলেন্স কাছে নেই।',
              'No nearby ambulance has the type or equipment you chose.',
            ),
            'matching_vehicles_busy' => st(
              'কাছের অ্যাম্বুলেন্সগুলো এখন ব্যস্ত বা বন্ধ আছে।',
              'Nearby ambulances are busy or offline.',
            ),
            'no_staffed_partner' => st(
              'কাছে কোনো সেবাকেন্দ্র এখন অনলাইনে নেই।',
              'No ambulance center nearby is online.',
            ),
            _ => st(
              'কোনো সেবাকেন্দ্র অনুরোধ নিশ্চিত করতে পারেনি।',
              'No center was able to confirm the request.',
            ),
          };
    final (icon, color) = switch (state) {
      'no_coverage' => (Icons.error, sosRed),
      'completed' => (Icons.check_circle, sosGreen),
      _ => (Icons.cancel, sosQuiet),
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(icon, size: 36, color: color),
            const SizedBox(width: 12),
            Expanded(
              child: Semantics(
                liveRegion: true,
                header: true,
                child: Text(
                  title,
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(detail),
        if (reason != null) Text(reason),
        if (failed && sandbox)
          Text(
            st(
              'পরীক্ষা: অপারেটরের পাতা খোলা আছে কি না দেখুন।',
              'Test: check that the operator page is open.',
            ),
          ),
      ],
    );
  }
}
