import '../localization.dart';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../design.dart';
import '../models.dart';
import '../services/doctors_directory.dart';

const _secondary = ink2;

class DoctorsLive extends StatefulWidget {
  const DoctorsLive({super.key, this.initialDivision, this.initialSpecialty});
  final String? initialDivision, initialSpecialty;

  @override
  State<DoctorsLive> createState() => _DoctorsLiveState();
}

class _DoctorsLiveState extends State<DoctorsLive> {
  List<DoctorListing>? listings;
  String query = '';
  String? division, specialty;
  bool unavailable = false;
  bool refreshFailed = false;
  Map<String, DoctorRating> ratings = {};
  bool ratingsAsked = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (ratingsAsked) return;
    ratingsAsked = true;
    DoctorRatings.all(Scope.of(context).api)
        .then((r) {
          if (mounted) setState(() => ratings = r);
        })
        .catchError((_) {});
  }

  @override
  void initState() {
    super.initState();
    final area = widget.initialDivision;
    final field = widget.initialSpecialty;
    division = area == null || area.isEmpty ? null : area;
    specialty = field == null || field.isEmpty ? null : field;
    load();
  }

  Future<void> load() async {
    try {
      final rows = await DoctorsDirectory.bundled();
      if (!mounted) return;
      setState(() {
        listings = rows;
        unavailable = false;
        refreshFailed = false;
      });
    } catch (_) {
      if (mounted) setState(() => unavailable = true);
    }
    if (!DoctorsDirectory.hasRemote || !mounted) return;
    try {
      final rows = await DoctorsDirectory.remote();
      if (rows.isEmpty) throw StateError('Directory has no imported records.');
      if (!mounted) return;
      setState(() {
        listings = rows;
        unavailable = false;
        refreshFailed = false;
      });
    } catch (_) {
      if (mounted) setState(() => refreshFailed = true);
    }
  }

  Future<void> chooseSpecialty(List<String> choices) async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (c) => FractionallySizedBox(
        heightFactor: .65,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Heading(tr('Specialties')),
            ListTile(
              title: Text(tr('All specialties')),
              onTap: () => Navigator.pop(c, ''),
            ),
            for (final name in choices)
              ListTile(
                title: Text(tr(name)),
                selected: name == specialty,
                onTap: () => Navigator.pop(c, name),
              ),
          ],
        ),
      ),
    );
    if (mounted && choice != null) {
      setState(() => specialty = choice.isEmpty ? null : choice);
    }
  }

  @override
  Widget build(BuildContext context) {
    final rows = listings ?? const <DoctorListing>[];
    final divisions =
        rows.map((d) => d.division).where((s) => s.isNotEmpty).toSet().toList()
          ..sort();
    final specialties = rows.expand((d) => d.specialties).toSet().toList()
      ..sort();
    final matches = rows
        .where((d) => d.matches(query, division, specialty))
        .toList();
    return AppFrame(
      back: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            tr('Find a doctor'),
            style: TextStyle(
              fontSize: 29,
              color: navy,
              fontWeight: FontWeight.w800,
            ),
          ),
          const _Detail('Explore specialists and clinic hours.'),
          gap(14),
          _DoctorCard(
            padding: 0,
            child: TextField(
              style: const TextStyle(fontSize: 18),
              onChanged: (value) => setState(() => query = value),
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                filled: false,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                hintText: tr('Search by doctor, specialty or clinic'),
                prefixIcon: Icon(Icons.search, color: blue),
              ),
            ),
          ),
          gap(8),
          Row(
            children: [
              Expanded(child: Heading(tr('Specialties'))),
              TextButton(
                style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                onPressed: () => chooseSpecialty(specialties),
                child: Text(
                  tr('See all →'),
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _specialty(
                'Cardiology',
                Icons.favorite_border,
                const Color(0xff2541bf),
              ),
              const SizedBox(width: 8),
              _specialty(
                'Internal Medicine',
                Icons.add,
                const Color(0xff3451ca),
              ),
              const SizedBox(width: 8),
              _specialty(
                'Neurology',
                Icons.auto_awesome_outlined,
                const Color(0xff5041c2),
              ),
            ],
          ),
          if (specialty != null)
            Align(
              alignment: Alignment.centerLeft,
              child: InputChip(
                labelStyle: const TextStyle(fontSize: 16, color: navy),
                label: Text(tr(specialty!)),
                onDeleted: () => setState(() => specialty = null),
              ),
            ),
          gap(10),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            runSpacing: 8,
            children: [
              Text(
                tr('Matching doctors'),
                style: TextStyle(
                  color: navy,
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
              PopupMenuButton<String>(
                tooltip: tr('Filter by division'),
                onSelected: (area) =>
                    setState(() => division = area.isEmpty ? null : area),
                itemBuilder: (_) => [
                  PopupMenuItem(value: '', child: Text(tr('All divisions'))),
                  for (final area in divisions)
                    PopupMenuItem(value: area, child: Text(tr(area))),
                ],
                child: Container(
                  constraints: const BoxConstraints(minHeight: 48),
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  decoration: ShapeDecoration(
                    color: soft,
                    shape: const StadiumBorder(
                      side: BorderSide(color: Color(0xFFCFDBFF), width: 1.5),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.place_outlined, color: blue, size: 20),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          tr(division ?? 'All divisions'),
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Color(0xFF145AE0),
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const Icon(Icons.arrow_drop_down, color: blue),
                    ],
                  ),
                ),
              ),
            ],
          ),
          if (refreshFailed && listings != null)
            const _Detail(
              'Could not update the doctor list. Showing the last saved list.',
            ),
          if (listings == null && !unavailable)
            const Center(child: CircularProgressIndicator())
          else if (listings == null)
            SoftButton(
              'Directory unavailable. Retry',
              icon: Icons.refresh,
              onTap: load,
            )
          else if (matches.isEmpty)
            const _DoctorCard(
              child: _Detail(
                'No matching doctors. Try a different search or filter.',
              ),
            )
          else ...[
            for (final doctor in matches)
              _DoctorCard(
                key: ValueKey(doctor.id),
                padding: 12,
                onTap: () => go(context, 'doctor-profile', arguments: doctor),
                child: Row(
                  children: [
                    _Portrait(doctor, width: 72, height: 72),
                    const SizedBox(width: 11),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            tr(doctor.name),
                            style: const TextStyle(
                              color: navy,
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          _Detail(
                            '${doctor.specialty} · ${doctor.hospital}',
                            maxLines: 2,
                          ),
                          if (ratings[doctor.id] case final r? when r.count > 0)
                            _RatingLine(r),
                          Text(
                            tr(
                              doctor.hours.isEmpty
                                  ? 'Hours not listed'
                                  : doctor.hours,
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Color(0xFF0A6B51),
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    const DecoratedBox(
                      decoration: BoxDecoration(
                        color: navy,
                        borderRadius: BorderRadius.all(Radius.circular(10)),
                      ),
                      child: Padding(
                        padding: EdgeInsets.all(11),
                        child: Icon(
                          Icons.arrow_forward,
                          color: Colors.white,
                          size: 22,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }

  Widget _specialty(String label, IconData icon, Color color) {
    final selected = specialty == label;
    return Expanded(
      child: Semantics(
        selected: selected,
        child: Material(
          color: color,
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () => setState(() => specialty = selected ? null : label),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 6),
              child: Column(
                children: [
                  Icon(
                    selected ? Icons.check_circle_outline : icon,
                    color: Colors.white,
                    size: 30,
                  ),
                  gap(6),
                  Text(
                    tr(label),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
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

class DoctorProfileLive extends StatelessWidget {
  const DoctorProfileLive({super.key, required this.doctor});
  final DoctorListing doctor;

  @override
  Widget build(BuildContext context) => AppFrame(
    title: tr('Doctor profile'),
    brand: false,
    back: true,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Portrait(doctor, height: 246, width: double.infinity),
        gap(12),
        Text(
          tr(doctor.name),
          style: const TextStyle(
            fontSize: 28,
            color: navy,
            fontWeight: FontWeight.w800,
          ),
        ),
        _Detail('${doctor.specialty} · ${doctor.location}'),
        gap(12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _tag(
              'Specialty',
              doctor.specialty,
              const Color(0xffeef0ff),
              const Color(0xff4335a4),
            ),
            _tag(
              'Chamber',
              doctor.hospital,
              const Color(0xffeaf4ff),
              const Color(0xff18518f),
            ),
            _tag(
              'Location',
              doctor.location,
              const Color(0xffe6f8f3),
              const Color(0xff096453),
            ),
          ],
        ),
        gap(12),
        _chamber(doctor),
        _RateDoctor(doctor),
        _section('About the doctor', [
          doctor.field('designation'),
          doctor.field('qualifications'),
          doctor.field('special_interests'),
        ]),
        _section(
          'Listing source',
          [
            if (doctor.field('last_verified').isNotEmpty)
              'Source last checked: ${doctor.field('last_verified')}',
            if (doctor.field('bmdc_registration').isNotEmpty)
              'BMDC registration listed: ${doctor.field('bmdc_registration')}'
            else
              'BMDC registration not listed.',
          ],
          action: doctor.url('source_url') == null
              ? null
              : Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: SoftButton(
                    'Open listing source',
                    icon: Icons.open_in_new,
                    onTap: () => _open(context, doctor.url('source_url')!),
                  ),
                ),
        ),
        _primary(
          'View appointment information',
          () => go(context, 'doctor-appointment', arguments: doctor),
        ),
      ],
    ),
  );
}

class DoctorAppointmentLive extends StatelessWidget {
  const DoctorAppointmentLive({super.key, required this.doctor});
  final DoctorListing doctor;

  @override
  Widget build(BuildContext context) => AppFrame(
    title: tr('Appointment'),
    brand: false,
    back: true,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Portrait(doctor, height: 170, width: double.infinity),
        gap(14),
        _section(doctor.name, ['${doctor.specialty} · ${doctor.hospital}']),
        Heading(tr('Clinic schedule')),
        _chamber(doctor),
        _section('Confirm with the clinic', [
          'This directory does not show live availability or reserve appointments. Contact the clinic to confirm a date and time.',
          if (doctor.phone == null && doctor.url('appointment_url') == null)
            'No appointment contact is listed for this chamber.',
        ]),
        if (doctor.phone != null)
          _primary(
            'Call clinic · ${doctor.field('appointment_hotline')}',
            () => _open(context, doctor.phone!),
          ),
        if (doctor.phone != null) gap(10),
        if (doctor.url('appointment_url') case final url?)
          SoftButton(
            'Open clinic appointment page',
            icon: Icons.event_available_outlined,
            onTap: () => _open(context, url),
          ),
        if (doctor.url('source_url') case final url?)
          SoftButton(
            'View clinic listing',
            icon: Icons.open_in_new,
            onTap: () => _open(context, url),
          ),
      ],
    ),
  );
}

Widget _primary(String label, VoidCallback action) =>
    ActionButton(tr(label), icon: null, onTap: action);

const _cardShadow = [
  BoxShadow(color: Color(0x14183469), blurRadius: 18, offset: Offset(0, 6)),
  BoxShadow(color: Color(0x0c183469), blurRadius: 5, offset: Offset(0, 2)),
];

class _DoctorCard extends StatelessWidget {
  const _DoctorCard({
    super.key,
    required this.child,
    this.padding = 14,
    this.onTap,
  });
  final Widget child;
  final double padding;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    const radius = BorderRadius.all(Radius.circular(22));
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: DecoratedBox(
        decoration: const BoxDecoration(
          borderRadius: radius,
          boxShadow: _cardShadow,
        ),
        child: Material(
          color: Colors.white,
          borderRadius: radius,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(padding: EdgeInsets.all(padding), child: child),
          ),
        ),
      ),
    );
  }
}

Widget _tag(String label, String value, Color fill, Color foreground) =>
    Container(
      constraints: const BoxConstraints(maxWidth: 320),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(12),
        boxShadow: _cardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            tr(label),
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: foreground,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            tr(value),
            style: TextStyle(
              fontWeight: FontWeight.w700,
              color: foreground,
              fontSize: 16,
            ),
          ),
        ],
      ),
    );

Widget _chamber(DoctorListing doctor) => _section('Chamber & hours', [
  doctor.hospital,
  doctor.field('hospital_address'),
  doctor.hours.isEmpty
      ? 'Hours not listed. Call the clinic to confirm.'
      : doctor.hours,
  if (doctor.field('consultation_fee_bdt').isNotEmpty)
    'Listed consultation fee: ৳${doctor.field('consultation_fee_bdt')}',
]);

Widget _section(String title, List<String> lines, {Widget? action}) =>
    _DoctorCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            tr(title),
            style: const TextStyle(
              color: navy,
              fontSize: 18,
              fontWeight: FontWeight.w800,
            ),
          ),
          for (final line in lines.where((s) => s.isNotEmpty)) ...[
            gap(4),
            _Detail(line),
          ],
          if (action != null)
            Align(alignment: Alignment.centerLeft, child: action),
        ],
      ),
    );

class _Detail extends StatelessWidget {
  const _Detail(this.text, {this.maxLines});
  final String text;
  final int? maxLines;
  @override
  Widget build(BuildContext context) => Text(
    tr(text),
    maxLines: maxLines,
    overflow: maxLines == null ? null : TextOverflow.ellipsis,
    style: const TextStyle(fontSize: 16, color: _secondary, height: 1.4),
  );
}

class _Portrait extends StatelessWidget {
  const _Portrait(this.doctor, {required this.width, required this.height});
  final DoctorListing doctor;
  final double width, height;

  @override
  Widget build(BuildContext context) {
    final url = doctor.url('profile_image_url');
    // The directory has no photo for most doctors. A face is only drawn when
    // the record says the doctor's gender; otherwise initials, so a male
    // doctor is never shown with a female illustration (or the reverse).
    final illustration = switch (doctor.gender) {
      'male' => '1c241',
      'female' =>
        doctor.id.codeUnits.fold<int>(0, (a, b) => a + b).isEven
            ? 'a7274'
            : '03013',
      _ => null,
    };
    final Widget fallback = illustration == null
        ? _Initials(doctor, size: height)
        : Image.asset(
            'assets/doctor_illustration_$illustration.png',
            fit: BoxFit.cover,
            alignment: const Alignment(0, -.55),
            semanticLabel: 'Illustration, not a photo of this doctor',
          );
    return ClipRRect(
      borderRadius: BorderRadius.circular(height <= 64 ? 12 : 18),
      child: Container(
        width: width,
        height: height,
        color: const Color(0xffdfe9ff),
        child: url == null
            ? fallback
            : Image.network(
                url.toString(),
                fit: BoxFit.cover,
                alignment: const Alignment(0, -.55),
                errorBuilder: (_, _, _) => fallback,
                frameBuilder: (_, child, frame, synchronous) =>
                    synchronous || frame != null ? child : fallback,
              ),
      ),
    );
  }
}

class _Initials extends StatelessWidget {
  const _Initials(this.doctor, {required this.size});
  final DoctorListing doctor;
  final double size;

  @override
  Widget build(BuildContext context) {
    const palettes = [
      [Color(0xFFDCE7FF), Color(0xFF176BFF)],
      [Color(0xFFE6E0FF), Color(0xFF6848FF)],
      [Color(0xFFD9F7EB), Color(0xFF0F8A6A)],
      [Color(0xFFFFEED5), Color(0xFFB45309)],
    ];
    final p =
        palettes[doctor.id.codeUnits.fold<int>(0, (a, b) => a + b) %
            palettes.length];
    return Container(
      color: p[0],
      alignment: Alignment.center,
      child: Text(
        doctor.initials,
        semanticsLabel: doctor.name,
        style: TextStyle(
          fontSize: size * .36,
          fontWeight: FontWeight.w800,
          color: p[1],
          letterSpacing: 1,
        ),
      ),
    );
  }
}

Future<void> _open(BuildContext context, Uri uri) async {
  try {
    if (await launchUrl(uri, mode: LaunchMode.externalApplication)) return;
  } catch (_) {
    // The platform may have no app registered for this link.
  }
  if (context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          tr(
            uri.scheme == 'tel'
                ? 'Could not open the dialer. Clinic number: ${uri.path}'
                : 'Could not open the clinic link.',
          ),
        ),
      ),
    );
  }
}

class _RatingLine extends StatelessWidget {
  const _RatingLine(this.rating);
  final DoctorRating rating;

  @override
  Widget build(BuildContext context) {
    final avg = rating.average;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          const Icon(Icons.star_rounded, color: Color(0xFFE8A200), size: 20),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              avg == null
                  ? tr('Not enough ratings yet')
                  : '${avg.toStringAsFixed(1)} · ${tr('{n} ratings').replaceAll('{n}', '${rating.count}')}',
              style: const TextStyle(
                color: navy,
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Lets a signed-in patient give 1-5 stars. One rating per account; tapping
/// the same star again removes it.
class _RateDoctor extends StatefulWidget {
  const _RateDoctor(this.doctor);
  final DoctorListing doctor;

  @override
  State<_RateDoctor> createState() => _RateDoctorState();
}

class _RateDoctorState extends State<_RateDoctor> {
  int mine = 0;
  DoctorRating? summary;
  bool busy = false, asked = false;
  String? note;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (asked) return;
    asked = true;
    final api = Scope.of(context).api;
    final id = widget.doctor.id;
    DoctorRatings.all(api)
        .then((all) {
          if (mounted) setState(() => summary = all[id]);
        })
        .catchError((_) {});
    if (api.token != null) {
      DoctorRatings.mine(api, id)
          .then((v) {
            if (mounted) setState(() => mine = v);
          })
          .catchError((_) {});
    }
  }

  Future<void> rate(int stars) async {
    final api = Scope.of(context).api;
    if (api.token == null) {
      setState(() => note = tr('Sign in to rate this doctor.'));
      return;
    }
    final value = stars == mine ? 0 : stars;
    setState(() {
      busy = true;
      note = null;
    });
    try {
      final r = await DoctorRatings.rate(api, widget.doctor.id, value);
      if (!mounted) return;
      setState(() {
        mine = value;
        summary = r;
        note = value == 0
            ? tr('Your rating was removed.')
            : tr('Thank you. Your rating was saved.');
      });
    } catch (e) {
      if (mounted) setState(() => note = tr('$e'));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = summary;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF8E6),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFF1D58A)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            tr('Rate this doctor'),
            style: const TextStyle(
              color: navy,
              fontSize: 19,
              fontWeight: FontWeight.w800,
            ),
          ),
          if (s != null && s.count > 0) _RatingLine(s),
          Row(
            children: [
              for (var i = 1; i <= 5; i++)
                Semantics(
                  button: true,
                  selected: i <= mine,
                  label: tr('{n} stars').replaceAll('{n}', '$i'),
                  child: IconButton(
                    iconSize: 40,
                    padding: const EdgeInsets.all(2),
                    constraints: const BoxConstraints(
                      minWidth: 48,
                      minHeight: 48,
                    ),
                    onPressed: busy ? null : () => rate(i),
                    icon: Icon(
                      i <= mine
                          ? Icons.star_rounded
                          : Icons.star_outline_rounded,
                      color: const Color(0xFFE8A200),
                    ),
                  ),
                ),
            ],
          ),
          Text(
            note ??
                tr(
                  'One rating per account. The average shows after {n} people rate.',
                ).replaceAll('{n}', '${DoctorRatings.minimum}'),
            style: const TextStyle(color: _secondary, fontSize: 15),
          ),
        ],
      ),
    );
  }
}
