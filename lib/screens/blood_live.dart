import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../design.dart';
import '../models.dart';
import '../services/api.dart';
import '../services/blood.dart';

/// Bangla or English, following the app's language.
String b(String bn, String en) => bangla ? bn : en;

const bloodRed = Color(0xFFD7263D);
const bloodSoft = Color(0xFFFFEEF0);
const bloodGradient = LinearGradient(
  colors: [Color(0xFFE53950), Color(0xFFB3123A)],
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
);

const districts = <String, String>{
  'Bagerhat': 'বাগেরহাট',
  'Bandarban': 'বান্দরবান',
  'Barguna': 'বরগুনা',
  'Barishal': 'বরিশাল',
  'Bhola': 'ভোলা',
  'Bogura': 'বগুড়া',
  'Brahmanbaria': 'ব্রাহ্মণবাড়িয়া',
  'Chandpur': 'চাঁদপুর',
  'Chapai Nawabganj': 'চাঁপাইনবাবগঞ্জ',
  'Chattogram': 'চট্টগ্রাম',
  'Chuadanga': 'চুয়াডাঙ্গা',
  "Cox's Bazar": 'কক্সবাজার',
  'Cumilla': 'কুমিল্লা',
  'Dhaka': 'ঢাকা',
  'Dinajpur': 'দিনাজপুর',
  'Faridpur': 'ফরিদপুর',
  'Feni': 'ফেনী',
  'Gaibandha': 'গাইবান্ধা',
  'Gazipur': 'গাজীপুর',
  'Gopalganj': 'গোপালগঞ্জ',
  'Habiganj': 'হবিগঞ্জ',
  'Jamalpur': 'জামালপুর',
  'Jashore': 'যশোর',
  'Jhalokati': 'ঝালকাঠি',
  'Jhenaidah': 'ঝিনাইদহ',
  'Joypurhat': 'জয়পুরহাট',
  'Khagrachhari': 'খাগড়াছড়ি',
  'Khulna': 'খুলনা',
  'Kishoreganj': 'কিশোরগঞ্জ',
  'Kurigram': 'কুড়িগ্রাম',
  'Kushtia': 'কুষ্টিয়া',
  'Lakshmipur': 'লক্ষ্মীপুর',
  'Lalmonirhat': 'লালমনিরহাট',
  'Madaripur': 'মাদারীপুর',
  'Magura': 'মাগুরা',
  'Manikganj': 'মানিকগঞ্জ',
  'Meherpur': 'মেহেরপুর',
  'Moulvibazar': 'মৌলভীবাজার',
  'Munshiganj': 'মুন্সীগঞ্জ',
  'Mymensingh': 'ময়মনসিংহ',
  'Naogaon': 'নওগাঁ',
  'Narail': 'নড়াইল',
  'Narayanganj': 'নারায়ণগঞ্জ',
  'Narsingdi': 'নরসিংদী',
  'Natore': 'নাটোর',
  'Netrokona': 'নেত্রকোনা',
  'Nilphamari': 'নীলফামারী',
  'Noakhali': 'নোয়াখালী',
  'Pabna': 'পাবনা',
  'Panchagarh': 'পঞ্চগড়',
  'Patuakhali': 'পটুয়াখালী',
  'Pirojpur': 'পিরোজপুর',
  'Rajbari': 'রাজবাড়ী',
  'Rajshahi': 'রাজশাহী',
  'Rangamati': 'রাঙ্গামাটি',
  'Rangpur': 'রংপুর',
  'Satkhira': 'সাতক্ষীরা',
  'Shariatpur': 'শরীয়তপুর',
  'Sherpur': 'শেরপুর',
  'Sirajganj': 'সিরাজগঞ্জ',
  'Sunamganj': 'সুনামগঞ্জ',
  'Sylhet': 'সিলেট',
  'Tangail': 'টাঙ্গাইল',
  'Thakurgaon': 'ঠাকুরগাঁও',
};

String districtName(String d) => bangla ? (districts[d] ?? d) : d;

/// "আজ বিকাল ৪:০০" / "Today 4:00 PM".
String whenText(int epoch) {
  final t = DateTime.fromMillisecondsSinceEpoch(epoch * 1000).toLocal();
  final now = DateTime.now();
  final day = DateTime(
    t.year,
    t.month,
    t.day,
  ).difference(DateTime(now.year, now.month, now.day)).inDays;
  final h = t.hour, m = t.minute.toString().padLeft(2, '0');
  final hour = h % 12 == 0 ? 12 : h % 12;
  final part = h < 4
      ? 'রাত'
      : h < 12
      ? 'সকাল'
      : h < 15
      ? 'দুপুর'
      : h < 18
      ? 'বিকাল'
      : h < 20
      ? 'সন্ধ্যা'
      : 'রাত';
  final clock = bangla ? '$part $hour:$m' : '$hour:$m ${h < 12 ? 'AM' : 'PM'}';
  final date = switch (day) {
    0 => b('আজ', 'Today'),
    1 => b('কাল', 'Tomorrow'),
    -1 => b('গতকাল', 'Yesterday'),
    _ => '${t.day}/${t.month}',
  };
  return digits('$date $clock');
}

Future<void> callNumber(String phone) async {
  final safe = phone.replaceAll(RegExp(r'[^+0-9]'), '');
  if (safe.isEmpty) return;
  await launchUrl(Uri(scheme: 'tel', path: safe));
}

Future<void> openInMaps(Map<String, dynamic> r) async {
  final lat = r['lat'], lng = r['lng'];
  final query = lat is num && lng is num
      ? '$lat,$lng'
      : '${r['hospital']}, ${r['district']}, Bangladesh';
  await launchUrl(
    Uri.https('www.google.com', '/maps/search/', {'api': '1', 'query': query}),
    mode: LaunchMode.externalApplication,
  );
}

String errorText(Object e) => e is ApiError ? e.message : '$e';

/// Big round blood-group badge.
class GroupBadge extends StatelessWidget {
  const GroupBadge(this.group, {super.key, this.size = 58, this.light = false});
  final String group;
  final double size;
  final bool light;
  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: light ? Colors.white : bloodSoft,
    ),
    child: Text(
      group,
      style: TextStyle(
        fontSize: size * .34,
        fontWeight: FontWeight.w900,
        color: bloodRed,
      ),
    ),
  );
}

// ---- Home -----------------------------------------------------------------

/// Under the ambulance button on Home: a request that needs this donor, or a
/// one-time question whether they want to be a donor.
class BloodHomeCard extends StatefulWidget {
  const BloodHomeCard({super.key});
  @override
  State<BloodHomeCard> createState() => _BloodHomeCardState();
}

class _BloodHomeCardState extends State<BloodHomeCard>
    with WidgetsBindingObserver {
  static const storage = FlutterSecureStorage();
  bool askedBefore = true;
  String? user;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    Blood.instance.addListener(changed);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final s = Scope.of(context);
    if (s.userId != user) {
      user = s.userId;
      if (user != null) {
        storage.read(key: 'blood_asked_$user').then((v) {
          if (mounted) setState(() => askedBefore = v == '1');
        });
        Blood.instance.refresh(s.api);
        BloodPush.register(s.api);
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      Blood.instance.refresh(Scope.of(context).api);
    }
  }

  void changed() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    Blood.instance.removeListener(changed);
    super.dispose();
  }

  Future<void> remember() async {
    await storage.write(key: 'blood_asked_$user', value: '1');
    if (mounted) setState(() => askedBefore = true);
  }

  @override
  Widget build(BuildContext context) {
    final blood = Blood.instance;
    if (!blood.loaded) return const SizedBox.shrink();
    final promise = blood.answered.where((r) => r['my_role'] != null).toList();
    final waiting = blood.matching;
    if (promise.isNotEmpty) return _RequestCard(promise.first, promised: true);
    if (waiting.isNotEmpty) return _RequestCard(waiting.first);
    if (blood.donor == null && !askedBefore) {
      return Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        decoration: BoxDecoration(
          color: bloodSoft,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: const Color(0xFFFFC9D0), width: 1.5),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(Icons.bloodtype, color: bloodRed, size: 30),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    b(
                      'রক্ত দিয়ে জীবন বাঁচাতে চান?',
                      'Want to give blood and save a life?',
                    ),
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: navy,
                    ),
                  ),
                ),
              ],
            ),
            gap(6),
            Text(
              b(
                'আপনার জেলায় আপনার গ্রুপের কারো রক্ত লাগলে শুধু তখনই খবর পাবেন। যেকোনো সময় বন্ধ করতে পারবেন।',
                'You will hear only when someone in your district needs your blood group. Turn it off any time.',
              ),
              style: const TextStyle(fontSize: 16, color: ink2, height: 1.4),
            ),
            gap(10),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(48),
                      foregroundColor: navy,
                    ),
                    onPressed: remember,
                    child: Text(b('এখন না', 'Not now')),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: bloodRed,
                      minimumSize: const Size.fromHeight(48),
                    ),
                    onPressed: () async {
                      await remember();
                      if (context.mounted) await showDonorSetup(context);
                    },
                    child: Text(
                      b('হ্যাঁ, দাতা হব', 'Yes, I will'),
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      );
    }
    return const SizedBox.shrink();
  }
}

class _RequestCard extends StatelessWidget {
  const _RequestCard(this.r, {this.promised = false});
  final Map<String, dynamic> r;
  final bool promised;
  @override
  Widget build(BuildContext context) {
    final role = r['my_role'];
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        gradient: bloodGradient,
        borderRadius: BorderRadius.circular(24),
        boxShadow: const [
          BoxShadow(
            color: Color(0x33D7263D),
            blurRadius: 16,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(24),
          onTap: () => go(context, 'blood-request', arguments: r['id']),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                GroupBadge(r['blood_group'], light: true),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        promised
                            ? (role == 'donor'
                                  ? b('আপনি রক্ত দেবেন', 'You are giving blood')
                                  : b(
                                      'আপনি ব্যাকআপ দাতা',
                                      'You are a backup donor',
                                    ))
                            : digits(
                                b(
                                  'রক্ত লাগবে · ${r['bags']} ব্যাগ',
                                  'Blood needed · ${r['bags']} bag${r['bags'] == 1 ? '' : 's'}',
                                ),
                              ),
                        style: const TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                        ),
                      ),
                      gap(2),
                      Text(
                        '${r['hospital']} · ${whenText(r['needed_by'])}',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 15,
                          color: Color(0xFFFFE3E7),
                        ),
                      ),
                      gap(4),
                      Text(
                        digits(
                          b(
                            '${r['donors']}/${r['bags']} জন নিশ্চিত',
                            '${r['donors']}/${r['bags']} confirmed',
                          ),
                        ),
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right, color: Colors.white, size: 30),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ---- Hub ------------------------------------------------------------------

class BloodHubLive extends StatefulWidget {
  const BloodHubLive({super.key});
  @override
  State<BloodHubLive> createState() => _BloodHubLiveState();
}

class _BloodHubLiveState extends State<BloodHubLive> {
  @override
  void initState() {
    super.initState();
    Blood.instance.addListener(changed);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Blood.instance.refresh(Scope.of(context).api, force: true);
    });
  }

  void changed() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    Blood.instance.removeListener(changed);
    super.dispose();
  }

  @override
  Widget build(BuildContext c) {
    final s = Scope.of(c);
    final blood = Blood.instance;
    final donor = blood.donor;
    Widget section(String title, List<Map<String, dynamic>> rows) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        gap(18),
        Text(
          title,
          style: const TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w800,
            color: navy,
          ),
        ),
        gap(8),
        for (final r in rows) _RequestRow(r),
      ],
    );
    return AppFrame(
      back: true,
      title: b('রক্তদান', 'Blood donation'),
      subtitle: b(
        'রক্ত চান বা দিন, কাছের মানুষের সাথে।',
        'Ask for or give blood, close to home.',
      ),
      child: RefreshIndicator(
        onRefresh: () => blood.refresh(s.api, force: true),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _DonorCard(donor: donor),
            gap(12),
            Row(
              children: [
                Expanded(
                  child: _BigTile(
                    icon: Icons.bloodtype,
                    label: b('রক্ত চাই', 'I need blood'),
                    filled: true,
                    onTap: () => go(c, 'blood-new'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _BigTile(
                    icon: Icons.volunteer_activism_outlined,
                    label: donor == null
                        ? b('দাতা হোন', 'Become a donor')
                        : b('দাতার তথ্য', 'Donor details'),
                    onTap: () => showDonorSetup(c),
                  ),
                ),
              ],
            ),
            if (blood.error != null && !blood.loaded) ...[
              gap(12),
              note(blood.error!),
            ],
            if (blood.answered.isNotEmpty)
              section(
                b('আপনি যেগুলোতে সাড়া দিয়েছেন', 'You answered'),
                blood.answered,
              ),
            if (donor != null)
              section(
                digits(
                  b(
                    '${donor['blood_group']} রক্ত লাগবে · ${districtName(donor['district'])}',
                    '${donor['blood_group']} needed · ${districtName(donor['district'])}',
                  ),
                ),
                blood.matching,
              ),
            if (donor != null && blood.matching.isEmpty && blood.loaded)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  donor['available'] != true
                      ? b(
                          'আপনার রক্তদাতা সেটিং বন্ধ আছে।',
                          'Your donor alerts are off.',
                        )
                      : donor['resting'] == true
                      ? b(
                          'শেষ রক্ত দেওয়ার ৩ মাস হয়নি, তাই এখন অনুরোধ দেখানো হচ্ছে না।',
                          'Less than 3 months since you last gave blood, so requests are hidden for now.',
                        )
                      : b(
                          'এখন আপনার গ্রুপের কোনো অনুরোধ নেই।',
                          'No requests for your group right now.',
                        ),
                  style: const TextStyle(fontSize: 16, color: ink2),
                ),
              ),
            if (blood.mine.isNotEmpty)
              section(b('আমার অনুরোধ', 'My requests'), blood.mine),
            gap(20),
          ],
        ),
      ),
    );
  }
}

class _BigTile extends StatelessWidget {
  const _BigTile({
    required this.icon,
    required this.label,
    required this.onTap,
    this.filled = false,
  });
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool filled;
  @override
  Widget build(BuildContext context) => Material(
    color: Colors.transparent,
    child: Ink(
      decoration: BoxDecoration(
        gradient: filled ? bloodGradient : null,
        color: filled ? null : bloodSoft,
        borderRadius: BorderRadius.circular(22),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: onTap,
        child: SizedBox(
          height: 108,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 34, color: filled ? Colors.white : bloodRed),
              gap(6),
              Text(
                label,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: filled ? Colors.white : navy,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _DonorCard extends StatelessWidget {
  const _DonorCard({required this.donor});
  final Map<String, dynamic>? donor;
  @override
  Widget build(BuildContext c) {
    final s = Scope.of(c);
    final d = donor;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: border, width: 1.5),
      ),
      child: Row(
        children: [
          d == null
              ? const Icon(Icons.bloodtype_outlined, color: bloodRed, size: 40)
              : GroupBadge(d['blood_group'], size: 50),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  b('আমি রক্তদাতা', 'I am a donor'),
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: navy,
                  ),
                ),
                Text(
                  d == null
                      ? b(
                          'চালু করলে আপনার গ্রুপের অনুরোধ পাবেন',
                          'Turn on to get requests for your group',
                        )
                      : d['available'] == true
                      ? b(
                          'চালু · ${districtName(d['district'])}',
                          'On · ${districtName(d['district'])}',
                        )
                      : b('বন্ধ · কোনো খবর আসবে না', 'Off · no alerts'),
                  style: const TextStyle(fontSize: 15, color: ink2),
                ),
              ],
            ),
          ),
          Switch(
            value: d != null && d['available'] == true,
            activeThumbColor: Colors.white,
            activeTrackColor: bloodRed,
            onChanged: (on) async {
              if (d == null) {
                await showDonorSetup(c);
                return;
              }
              try {
                await Blood.instance.saveDonor(s.api, {
                  for (final k in [
                    'blood_group',
                    'district',
                    'last_donated',
                    'name',
                    'phone',
                  ])
                    k: d[k],
                  'available': on,
                });
              } catch (e) {
                if (c.mounted)
                  message(c, b('সেভ হয়নি', 'Not saved'), errorText(e));
              }
            },
          ),
        ],
      ),
    );
  }
}

class _RequestRow extends StatelessWidget {
  const _RequestRow(this.r);
  final Map<String, dynamic> r;
  @override
  Widget build(BuildContext context) {
    final closed = !['open', 'full'].contains(r['status']);
    final status = switch (r['status']) {
      'full' => b('যথেষ্ট দাতা পাওয়া গেছে', 'Enough donors'),
      'closed' => b('বন্ধ', 'Closed'),
      'expired' => b('সময় শেষ', 'Expired'),
      _ => digits(
        b(
          '${r['donors']}/${r['bags']} জন নিশ্চিত',
          '${r['donors']}/${r['bags']} confirmed',
        ),
      ),
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: closed ? soft : Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: border, width: 1.5),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: () => go(context, 'blood-request', arguments: r['id']),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                GroupBadge(r['blood_group'], size: 50),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        r['hospital'],
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                          color: navy,
                        ),
                      ),
                      Text(
                        digits(
                          '${b('${r['bags']} ব্যাগ', '${r['bags']} bags')} · ${whenText(r['needed_by'])}',
                        ),
                        style: const TextStyle(fontSize: 15, color: ink2),
                      ),
                      Text(
                        status,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: closed ? ink2 : bloodRed,
                        ),
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right, color: ink2),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ---- Donor setup ----------------------------------------------------------

Widget groupChips(String? value, ValueChanged<String> pick) => Wrap(
  spacing: 8,
  runSpacing: 8,
  children: [
    for (final g in Blood.groups)
      ChoiceChip(
        label: SizedBox(
          width: 40,
          // "AB+" is wider than the other groups: shrink it, never clip it.
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              g,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: g == value ? Colors.white : bloodRed,
              ),
            ),
          ),
        ),
        selected: g == value,
        showCheckmark: false,
        selectedColor: bloodRed,
        backgroundColor: bloodSoft,
        side: BorderSide.none,
        padding: const EdgeInsets.symmetric(vertical: 8),
        onSelected: (_) => pick(g),
      ),
  ],
);

Widget districtPicker(String? value, ValueChanged<String?> pick) =>
    DropdownButtonFormField<String>(
      initialValue: value,
      isExpanded: true,
      menuMaxHeight: 420,
      style: const TextStyle(fontSize: 17, color: navy),
      decoration: InputDecoration(
        labelText: b('জেলা', 'District'),
        filled: true,
        fillColor: soft,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(18)),
      ),
      items: [
        for (final d
            in (districts.keys.toList()
              ..sort((a, z) => districtName(a).compareTo(districtName(z)))))
          DropdownMenuItem(value: d, child: Text(districtName(d))),
      ],
      onChanged: pick,
    );

InputDecoration field(String label, {String? hint, IconData? icon}) =>
    InputDecoration(
      labelText: label,
      hintText: hint,
      prefixIcon: icon == null ? null : Icon(icon),
      filled: true,
      fillColor: soft,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(18)),
    );

Future<void> showDonorSetup(BuildContext context) async {
  final s = Scope.of(context);
  final d = Blood.instance.donor;
  String? group = d?['blood_group'];
  String? district = d?['district'];
  String? last = d?['last_donated'];
  var available = d == null ? true : d['available'] == true;
  final name = TextEditingController(text: d?['name'] ?? s.name);
  final phone = TextEditingController(text: d?['phone'] ?? s.phone);
  String? error;
  var busy = false;
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: Colors.white,
    builder: (sheet) => StatefulBuilder(
      builder: (c, refresh) => SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          20,
          0,
          20,
          20 + MediaQuery.of(c).viewInsets.bottom,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              b('রক্তদাতার তথ্য', 'Donor details'),
              style: const TextStyle(
                fontSize: 26,
                fontWeight: FontWeight.w800,
                color: navy,
              ),
            ),
            gap(4),
            Text(
              b(
                'আপনার নম্বর শুধু সেই মানুষ দেখবেন, যার অনুরোধে আপনি সাড়া দেবেন।',
                'Your number is shown only to the person whose request you answer.',
              ),
              style: const TextStyle(fontSize: 15, color: ink2, height: 1.4),
            ),
            gap(16),
            Text(
              b('রক্তের গ্রুপ', 'Blood group'),
              style: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: navy,
              ),
            ),
            gap(8),
            groupChips(group, (g) => refresh(() => group = g)),
            gap(16),
            districtPicker(district, (v) => refresh(() => district = v)),
            gap(12),
            TextField(
              controller: name,
              decoration: field(b('নাম', 'Name'), icon: Icons.person_outline),
            ),
            gap(12),
            TextField(
              controller: phone,
              keyboardType: TextInputType.phone,
              decoration: field(
                b('মোবাইল নম্বর', 'Mobile number'),
                icon: Icons.call_outlined,
              ),
            ),
            gap(12),
            Material(
              color: soft,
              borderRadius: BorderRadius.circular(18),
              child: ListTile(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18),
                ),
                leading: const Icon(Icons.event_outlined),
                title: Text(
                  b('শেষ কবে রক্ত দিয়েছেন?', 'When did you last give blood?'),
                ),
                subtitle: Text(
                  last == null
                      ? b('মনে নেই / কখনো না', "Don't remember / never")
                      : digits(last!),
                  style: const TextStyle(fontSize: 16),
                ),
                trailing: last == null
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.close),
                        onPressed: () => refresh(() => last = null),
                      ),
                onTap: () async {
                  final now = DateTime.now();
                  final picked = await showDatePicker(
                    context: c,
                    firstDate: DateTime(now.year - 5),
                    lastDate: now,
                    initialDate: DateTime.tryParse(last ?? '') ?? now,
                  );
                  if (picked != null) {
                    refresh(
                      () => last =
                          '${picked.year}-${picked.month.toString().padLeft(2, '0')}-${picked.day.toString().padLeft(2, '0')}',
                    );
                  }
                },
              ),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: available,
              activeTrackColor: bloodRed,
              onChanged: (v) => refresh(() => available = v),
              title: Text(
                b('অনুরোধ পেতে চাই', 'Send me requests'),
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                ),
              ),
              subtitle: Text(
                b('বন্ধ করলে কোনো খবর আসবে না', 'Off: no alerts at all'),
              ),
            ),
            if (error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  error!,
                  style: const TextStyle(color: danger, fontSize: 16),
                ),
              ),
            gap(6),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: bloodRed,
                minimumSize: const Size.fromHeight(56),
                textStyle: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
              onPressed: busy
                  ? null
                  : () async {
                      if (group == null ||
                          district == null ||
                          name.text.trim().isEmpty ||
                          !RegExp(
                            r'^\+?[0-9][0-9 -]{5,22}$',
                          ).hasMatch(phone.text.trim())) {
                        refresh(
                          () => error = b(
                            'গ্রুপ, জেলা, নাম আর সঠিক মোবাইল নম্বর দিন।',
                            'Choose a group and district, and enter your name and a valid number.',
                          ),
                        );
                        return;
                      }
                      refresh(() {
                        busy = true;
                        error = null;
                      });
                      try {
                        await Blood.instance.saveDonor(s.api, {
                          'blood_group': group,
                          'district': district,
                          'available': available,
                          'last_donated': last,
                          'name': name.text.trim(),
                          'phone': phone.text.trim(),
                        });
                        if (sheet.mounted) Navigator.pop(sheet);
                      } catch (e) {
                        refresh(() {
                          busy = false;
                          error = errorText(e);
                        });
                      }
                    },
              child: Text(
                busy ? b('সেভ হচ্ছে…', 'Saving…') : b('সেভ করুন', 'Save'),
              ),
            ),
            if (d != null)
              TextButton(
                onPressed: busy
                    ? null
                    : () async {
                        try {
                          await Blood.instance.leave(s.api);
                          if (sheet.mounted) Navigator.pop(sheet);
                        } catch (e) {
                          refresh(() => error = errorText(e));
                        }
                      },
                child: Text(
                  b('রক্তদাতার তালিকা থেকে বের হন', 'Stop being a donor'),
                  style: const TextStyle(color: danger, fontSize: 16),
                ),
              ),
          ],
        ),
      ),
    ),
  );
  name.dispose();
  phone.dispose();
}

// ---- New request ----------------------------------------------------------

class BloodRequestForm extends StatefulWidget {
  const BloodRequestForm({super.key});
  @override
  State<BloodRequestForm> createState() => _BloodRequestFormState();
}

class _BloodRequestFormState extends State<BloodRequestForm> {
  String? group, district;
  int bags = 1, whenChoice = 0;
  DateTime? custom;
  TimeOfDay time = TimeOfDay.fromDateTime(
    DateTime.now().add(const Duration(hours: 2)),
  );
  LatLng? pin;
  final hospital = TextEditingController(),
      name = TextEditingController(),
      phone = TextEditingController(),
      noteInput = TextEditingController();
  bool busy = false, started = false;
  String? error;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (started) return;
    started = true;
    final s = Scope.of(context);
    final d = Blood.instance.donor;
    district = d?['district'];
    name.text = s.name;
    phone.text = s.phone;
  }

  @override
  void dispose() {
    for (final x in [hospital, name, phone, noteInput]) {
      x.dispose();
    }
    super.dispose();
  }

  DateTime get neededAt {
    final now = DateTime.now();
    final day = switch (whenChoice) {
      0 => now,
      1 => now.add(const Duration(days: 1)),
      _ => custom ?? now,
    };
    return DateTime(day.year, day.month, day.day, time.hour, time.minute);
  }

  Future<void> myLocation() async {
    try {
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        throw b('লোকেশনের অনুমতি দিন।', 'Allow location access.');
      }
      final p = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          timeLimit: Duration(seconds: 20),
        ),
      );
      setState(() => pin = LatLng(p.latitude, p.longitude));
    } catch (e) {
      if (mounted)
        message(context, b('লোকেশন পাওয়া যায়নি', 'No location'), '$e');
    }
  }

  Future<void> submit() async {
    final s = Scope.of(context);
    if (group == null ||
        district == null ||
        hospital.text.trim().length < 2 ||
        name.text.trim().isEmpty ||
        !RegExp(r'^\+?[0-9][0-9 -]{5,22}$').hasMatch(phone.text.trim())) {
      setState(
        () => error = b(
          'গ্রুপ, জেলা, হাসপাতাল, নাম আর সঠিক মোবাইল নম্বর দিন।',
          'Fill in the group, district, hospital, name and a valid number.',
        ),
      );
      return;
    }
    if (neededAt.isBefore(DateTime.now().subtract(const Duration(hours: 1)))) {
      setState(
        () => error = b(
          'সময়টা পেরিয়ে গেছে। পরের কোনো সময় দিন।',
          'That time has passed.',
        ),
      );
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final r = await s.api.request('POST', '/blood/requests', {
        'blood_group': group,
        'district': district,
        'bags': bags,
        'hospital': hospital.text.trim(),
        'lat': pin?.latitude,
        'lng': pin?.longitude,
        'needed_by': neededAt.millisecondsSinceEpoch ~/ 1000,
        'name': name.text.trim(),
        'phone': phone.text.trim(),
        'note': noteInput.text.trim(),
      });
      unawaited(Blood.instance.refresh(s.api, force: true));
      if (!mounted) return;
      final reached = r['reached'] as int? ?? 0;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            digits(
              reached == 0
                  ? b(
                      'এখন আপনার জেলায় এই গ্রুপের কোনো দাতা পাওয়া যায়নি। নতুন দাতা যোগ হলে তারা দেখতে পাবেন।',
                      'No donors of this group in your district yet. New donors will see it.',
                    )
                  : b(
                      '$reached জন দাতার কাছে পাঠানো হয়েছে।',
                      'Sent to $reached donors.',
                    ),
            ),
          ),
        ),
      );
      Navigator.of(
        context,
      ).pushReplacementNamed('/blood-request', arguments: r['id']);
    } catch (e) {
      if (mounted) {
        setState(() {
          busy = false;
          error = errorText(e);
        });
      }
    }
  }

  Widget label(String text) => Padding(
    padding: const EdgeInsets.only(top: 18, bottom: 8),
    child: Text(
      text,
      style: const TextStyle(
        fontSize: 18,
        fontWeight: FontWeight.w800,
        color: navy,
      ),
    ),
  );

  @override
  Widget build(BuildContext c) {
    Widget round(IconData icon, VoidCallback? tap) => Material(
      color: bloodSoft,
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: tap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Icon(icon, size: 28, color: tap == null ? ink2 : bloodRed),
        ),
      ),
    );
    return AppFrame(
      back: true,
      title: b('রক্ত চাই', 'I need blood'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          label(b('কোন গ্রুপের রক্ত?', 'Which blood group?')),
          groupChips(group, (g) => setState(() => group = g)),
          label(b('কত ব্যাগ?', 'How many bags?')),
          Row(
            children: [
              round(
                Icons.remove,
                bags > 1 ? () => setState(() => bags--) : null,
              ),
              Expanded(
                child: Text(
                  digits(b('$bags ব্যাগ', '$bags bag${bags == 1 ? '' : 's'}')),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.w900,
                    color: navy,
                  ),
                ),
              ),
              round(Icons.add, bags < 10 ? () => setState(() => bags++) : null),
            ],
          ),
          label(b('কোথায়?', 'Where?')),
          districtPicker(district, (v) => setState(() => district = v)),
          gap(10),
          TextField(
            controller: hospital,
            decoration: field(
              b('হাসপাতালের নাম', 'Hospital name'),
              icon: Icons.local_hospital_outlined,
            ),
          ),
          gap(10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(50),
                  ),
                  onPressed: myLocation,
                  icon: const Icon(Icons.my_location),
                  label: Text(b('আমার অবস্থান', 'My location')),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(50),
                  ),
                  onPressed: () async {
                    final p = await Navigator.of(c).push<LatLng>(
                      MaterialPageRoute(builder: (_) => PinPicker(start: pin)),
                    );
                    if (p != null) setState(() => pin = p);
                  },
                  icon: const Icon(Icons.map_outlined),
                  label: Text(b('ম্যাপে বেছে নিন', 'Pick on map')),
                ),
              ),
            ],
          ),
          if (pin != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                b('✓ ম্যাপে জায়গা দেওয়া হয়েছে', '✓ Place set on the map'),
                style: const TextStyle(
                  fontSize: 15,
                  color: ok,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          label(b('কখন লাগবে?', 'When?')),
          Wrap(
            spacing: 8,
            children: [
              for (final (i, text) in [
                b('আজ', 'Today'),
                b('কাল', 'Tomorrow'),
                b('অন্য দিন', 'Other day'),
              ].indexed)
                ChoiceChip(
                  label: Text(
                    i == 2 && custom != null && whenChoice == 2
                        ? digits('${custom!.day}/${custom!.month}')
                        : text,
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      color: whenChoice == i ? Colors.white : navy,
                    ),
                  ),
                  selected: whenChoice == i,
                  showCheckmark: false,
                  selectedColor: navy,
                  backgroundColor: soft,
                  onSelected: (_) async {
                    if (i == 2) {
                      final now = DateTime.now();
                      final d = await showDatePicker(
                        context: c,
                        firstDate: now,
                        lastDate: now.add(const Duration(days: 30)),
                      );
                      if (d == null) return;
                      custom = d;
                    }
                    setState(() => whenChoice = i);
                  },
                ),
            ],
          ),
          gap(8),
          Material(
            color: soft,
            borderRadius: BorderRadius.circular(18),
            child: ListTile(
              leading: const Icon(Icons.schedule),
              title: Text(b('সময়', 'Time')),
              trailing: Text(
                whenText(
                  neededAt.millisecondsSinceEpoch ~/ 1000,
                ).split(' ').skip(1).join(' '),
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: navy,
                ),
              ),
              onTap: () async {
                final t = await showTimePicker(context: c, initialTime: time);
                if (t != null) setState(() => time = t);
              },
            ),
          ),
          label(b('যোগাযোগ', 'Contact')),
          TextField(
            controller: name,
            decoration: field(b('নাম', 'Name'), icon: Icons.person_outline),
          ),
          gap(10),
          TextField(
            controller: phone,
            keyboardType: TextInputType.phone,
            decoration: field(
              b('মোবাইল নম্বর', 'Mobile number'),
              icon: Icons.call_outlined,
            ),
          ),
          gap(10),
          TextField(
            controller: noteInput,
            maxLength: 300,
            maxLines: 2,
            decoration: field(
              b('আরও কিছু (ঐচ্ছিক)', 'Anything else (optional)'),
              hint: b('যেমন: রোগীর অপারেশন, ৩ তলা', 'e.g. surgery, 3rd floor'),
            ),
          ),
          Text(
            b(
              'আপনার নম্বর এই গ্রুপের দাতারা দেখতে পাবেন, যাতে ফোন করতে পারেন।',
              'Donors of this group will see your number so they can call.',
            ),
            style: const TextStyle(fontSize: 14, color: ink2),
          ),
          if (error != null)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(
                error!,
                style: const TextStyle(color: danger, fontSize: 16),
              ),
            ),
          gap(16),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: bloodRed,
              minimumSize: const Size.fromHeight(58),
              textStyle: const TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.w800,
              ),
            ),
            onPressed: busy ? null : submit,
            icon: const Icon(Icons.send_rounded),
            label: Text(
              busy
                  ? b('পাঠানো হচ্ছে…', 'Sending…')
                  : b('দাতাদের কাছে পাঠান', 'Send to donors'),
            ),
          ),
          gap(24),
        ],
      ),
    );
  }
}

/// Tap the map to put the pin on the hospital.
class PinPicker extends StatefulWidget {
  const PinPicker({super.key, this.start});
  final LatLng? start;
  @override
  State<PinPicker> createState() => _PinPickerState();
}

class _PinPickerState extends State<PinPicker> {
  late LatLng? pin = widget.start;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(b('হাসপাতালে চাপুন', 'Tap the hospital'))),
    body: FlutterMap(
      options: MapOptions(
        initialCenter: pin ?? const LatLng(23.7808, 90.4093),
        initialZoom: pin == null ? 12 : 15,
        onTap: (_, p) => setState(() => pin = p),
      ),
      children: [
        TileLayer(
          urlTemplate: const String.fromEnvironment(
            'MAP_TILE_URL',
            defaultValue: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
          ),
          userAgentPackageName: 'bd.medai.patient',
        ),
        if (pin != null)
          MarkerLayer(
            markers: [
              Marker(
                point: pin!,
                width: 48,
                height: 48,
                alignment: Alignment.topCenter,
                child: const Icon(Icons.location_on, color: bloodRed, size: 48),
              ),
            ],
          ),
      ],
    ),
    bottomNavigationBar: SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: bloodRed,
            minimumSize: const Size.fromHeight(56),
            textStyle: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
            ),
          ),
          onPressed: pin == null ? null : () => Navigator.pop(context, pin),
          child: Text(b('এই জায়গা', 'Use this place')),
        ),
      ),
    ),
  );
}

// ---- One request ----------------------------------------------------------

class BloodRequestDetail extends StatefulWidget {
  const BloodRequestDetail({super.key, required this.id});
  final String id;
  @override
  State<BloodRequestDetail> createState() => _BloodRequestDetailState();
}

class _BloodRequestDetailState extends State<BloodRequestDetail> {
  Map<String, dynamic>? r;
  String? error;
  bool busy = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => load());
  }

  Future<void> load() async {
    try {
      final got = await Scope.of(
        context,
      ).api.request('GET', '/blood/requests/${widget.id}');
      if (mounted) setState(() => r = Map<String, dynamic>.from(got));
    } catch (e) {
      if (mounted) setState(() => error = errorText(e));
    }
  }

  Future<void> act(String method, String path, [Object? body]) async {
    final s = Scope.of(context);
    setState(() => busy = true);
    try {
      final got = await s.api.request(
        method,
        '/blood/requests/${widget.id}$path',
        body,
      );
      if (mounted) setState(() => r = Map<String, dynamic>.from(got));
      unawaited(Blood.instance.refresh(s.api, force: true));
    } catch (e) {
      if (mounted) message(context, b('হয়নি', 'Not done'), errorText(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<bool> confirm(String title, String text) async =>
      await showDialog<bool>(
        context: context,
        builder: (d) => AlertDialog(
          title: Text(title),
          content: Text(
            text,
            style: const TextStyle(fontSize: 16, height: 1.4),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(d, false),
              child: Text(b('না', 'No')),
            ),
            TextButton(
              onPressed: () => Navigator.pop(d, true),
              child: Text(b('হ্যাঁ', 'Yes')),
            ),
          ],
        ),
      ) ==
      true;

  Widget progress(String text, int got, int want, Color color) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          digits('$text  $got/$want'),
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: navy,
          ),
        ),
        gap(4),
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: LinearProgressIndicator(
            value: want == 0 ? 0 : (got / want).clamp(0.0, 1.0),
            minHeight: 12,
            color: color,
            backgroundColor: border,
          ),
        ),
      ],
    ),
  );

  Widget person(String who, String name, String phone, {String? tag}) =>
      Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
        decoration: BoxDecoration(
          color: soft,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(who, style: const TextStyle(fontSize: 14, color: ink2)),
                  Text(
                    name,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: navy,
                    ),
                  ),
                  Text(
                    digits(phone),
                    style: const TextStyle(fontSize: 16, color: navy),
                  ),
                  if (tag != null)
                    Pill(
                      tag,
                      color: tag.contains('ব্যাকআপ') || tag.contains('Backup')
                          ? Colors.orange
                          : ok,
                    ),
                ],
              ),
            ),
            IconButton.filled(
              style: IconButton.styleFrom(
                backgroundColor: ok,
                minimumSize: const Size(54, 54),
              ),
              onPressed: () => callNumber(phone),
              icon: const Icon(Icons.call, color: Colors.white),
              tooltip: b('ফোন করুন', 'Call'),
            ),
          ],
        ),
      );

  @override
  Widget build(BuildContext c) {
    final r = this.r;
    if (r == null) {
      return AppFrame(
        back: true,
        title: b('রক্তের অনুরোধ', 'Blood request'),
        child: error != null
            ? note(error!)
            : const Padding(
                padding: EdgeInsets.all(40),
                child: Center(child: CircularProgressIndicator()),
              ),
      );
    }
    final open = ['open', 'full'].contains(r['status']);
    final role = r['my_role'];
    final mine = r['mine'] == true;
    return AppFrame(
      back: true,
      title: b('রক্তের অনুরোধ', 'Blood request'),
      child: RefreshIndicator(
        onRefresh: load,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                gradient: open ? bloodGradient : null,
                color: open ? null : soft,
                borderRadius: BorderRadius.circular(26),
              ),
              child: Row(
                children: [
                  GroupBadge(r['blood_group'], size: 72, light: open),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          digits(
                            b(
                              '${r['bags']} ব্যাগ লাগবে',
                              '${r['bags']} bag${r['bags'] == 1 ? '' : 's'} needed',
                            ),
                          ),
                          style: TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.w900,
                            color: open ? Colors.white : navy,
                          ),
                        ),
                        Text(
                          whenText(r['needed_by']),
                          style: TextStyle(
                            fontSize: 17,
                            color: open ? Colors.white : ink2,
                          ),
                        ),
                        if (!open)
                          Text(
                            r['status'] == 'closed'
                                ? b('বন্ধ করা হয়েছে', 'Closed')
                                : b('সময় শেষ', 'Expired'),
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              color: danger,
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            gap(16),
            progress(
              b('নিশ্চিত দাতা', 'Confirmed donors'),
              r['donors'],
              r['bags'],
              bloodRed,
            ),
            progress(
              b('ব্যাকআপ', 'Backups'),
              r['backups'],
              r['backups_wanted'],
              Colors.orange,
            ),
            gap(6),
            Material(
              color: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
                side: const BorderSide(color: border, width: 1.5),
              ),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.local_hospital, color: bloodRed),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '${r['hospital']}\n${districtName(r['district'])}',
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                              color: navy,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if ('${r['note']}'.isNotEmpty) ...[
                      gap(8),
                      Text(
                        '${r['note']}',
                        style: const TextStyle(fontSize: 16, color: ink2),
                      ),
                    ],
                    gap(10),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(50),
                      ),
                      onPressed: () => openInMaps(r),
                      icon: const Icon(Icons.map_outlined),
                      label: Text(
                        b('Google Maps-এ দেখুন', 'Open in Google Maps'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            gap(12),
            if (!mine)
              person(
                b('যিনি রক্ত চেয়েছেন', 'Asked by'),
                r['requester']['name'],
                r['requester']['phone'],
              ),
            if (mine) ...[
              Text(
                b('যারা সাড়া দিয়েছেন', 'Who answered'),
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: navy,
                ),
              ),
              gap(8),
              if ((r['responders'] as List? ?? []).isEmpty)
                Text(
                  b(
                    'এখনো কেউ সাড়া দেননি। দাতারা খবর পেয়েছেন।',
                    'No one yet. Donors have been told.',
                  ),
                  style: const TextStyle(fontSize: 16, color: ink2),
                ),
              for (final p in (r['responders'] as List? ?? []).cast<Map>())
                person(
                  p['role'] == 'donor'
                      ? b('দাতা', 'Donor')
                      : b('ব্যাকআপ', 'Backup'),
                  '${p['name']}',
                  '${p['phone']}',
                ),
            ],
            gap(14),
            if (!mine && open && role == null) ...[
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: bloodRed,
                  minimumSize: const Size.fromHeight(58),
                  textStyle: const TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                onPressed: busy || r['status'] == 'full'
                    ? null
                    : () => act('POST', '/respond', {'role': 'donor'}),
                icon: const Icon(Icons.favorite),
                label: Text(b('আমি রক্ত দেব', 'I will give blood')),
              ),
              gap(10),
              OutlinedButton(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(54),
                  foregroundColor: navy,
                  textStyle: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                onPressed: busy || r['status'] == 'full'
                    ? null
                    : () => act('POST', '/respond', {'role': 'backup'}),
                child: Text(b('ব্যাকআপ হিসেবে থাকব', 'Be a backup')),
              ),
            ],
            if (role != null && open) ...[
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFFEAF8F2),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Text(
                  role == 'donor'
                      ? b(
                          'ধন্যবাদ! আপনি রক্ত দেবেন। হাসপাতালে যাওয়ার আগে ফোন করে নিন।',
                          'Thank you! You are giving blood. Call before you go.',
                        )
                      : b(
                          'ধন্যবাদ! আপনি ব্যাকআপ। কোনো দাতা না আসতে পারলে আপনাকে জানানো হবে।',
                          'Thank you! You are a backup. You will be told if a donor cannot come.',
                        ),
                  style: const TextStyle(
                    fontSize: 16,
                    color: navy,
                    height: 1.4,
                  ),
                ),
              ),
              gap(10),
              OutlinedButton(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(54),
                  foregroundColor: danger,
                  side: const BorderSide(color: Color(0xFFF2B8B5)),
                  textStyle: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                onPressed: busy
                    ? null
                    : () async {
                        if (await confirm(
                          b('আসতে পারছেন না?', "Can't come?"),
                          b(
                            'আপনার জায়গা অন্য দাতাকে দেওয়া হবে।',
                            'Your place will go to another donor.',
                          ),
                        )) {
                          await act('DELETE', '/respond');
                        }
                      },
                child: Text(b('আসতে পারছি না', "I can't come")),
              ),
            ],
            if (mine && open)
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: ok,
                  minimumSize: const Size.fromHeight(56),
                  textStyle: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                onPressed: busy
                    ? null
                    : () async {
                        if (await confirm(
                          b('রক্ত পেয়েছেন?', 'Got the blood?'),
                          b(
                            'অনুরোধটি বন্ধ হবে, দাতাদের কাছ থেকে সরে যাবে।',
                            'The request closes for everyone.',
                          ),
                        )) {
                          await act('POST', '/close');
                        }
                      },
                icon: const Icon(Icons.check_circle_outline),
                label: Text(
                  b('রক্ত পেয়েছি, বন্ধ করুন', 'Got it, close request'),
                ),
              ),
            if (!mine)
              TextButton(
                onPressed: busy
                    ? null
                    : () async {
                        if (await confirm(
                          b('ভুয়া অনুরোধ?', 'Fake request?'),
                          b(
                            'এই অনুরোধটি রিপোর্ট করবেন?',
                            'Report this request?',
                          ),
                        )) {
                          try {
                            await Scope.of(context).api.request(
                              'POST',
                              '/blood/requests/${widget.id}/report',
                              {'reason': 'reported from app'},
                            );
                          } catch (_) {}
                          if (mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  b('রিপোর্ট করা হয়েছে।', 'Reported.'),
                                ),
                              ),
                            );
                          }
                        }
                      },
                child: Text(
                  b('রিপোর্ট করুন', 'Report'),
                  style: const TextStyle(color: ink2),
                ),
              ),
            gap(24),
          ],
        ),
      ),
    );
  }
}
