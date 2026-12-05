import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:url_launcher/url_launcher.dart';

import 'api.dart';
import 'driver.dart';
import 'strings.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const DriverApp());
}

const _accent = Color(0xFF1FBF86);
const _navy = Color(0xFF171C22);

class DriverApp extends StatefulWidget {
  const DriverApp({super.key, this.service});
  final DriverService? service;

  @override
  State<DriverApp> createState() => _DriverAppState();
}

class _DriverAppState extends State<DriverApp> {
  DriverService? service;

  @override
  void initState() {
    super.initState();
    if (allowedBase(apiBase) || widget.service != null) {
      service = widget.service ?? DriverService(Api(apiBase));
      service!.start();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = ThemeData(
      colorScheme: ColorScheme.fromSeed(seedColor: _accent, brightness: Brightness.dark, surface: const Color(0xFF202831)),
      scaffoldBackgroundColor: _navy,
      useMaterial3: true,
      fontFamily: 'sans-serif',
    );
    return MaterialApp(
      title: 'Med.ai Driver',
      debugShowCheckedModeBanner: false,
      theme: theme,
      home: service == null
          ? Scaffold(body: Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(Strings(false).t('notConfigured')))))
          : ListenableBuilder(listenable: service!, builder: (context, _) => Shell(service: service!)),
    );
  }
}

class Shell extends StatelessWidget {
  const Shell({super.key, required this.service});
  final DriverService service;

  @override
  Widget build(BuildContext context) {
    final s = Strings(service.english);
    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF12181D),
        title: Text(s.t('app'), style: const TextStyle(fontWeight: FontWeight.w800)),
        actions: [
          TextButton(onPressed: () => service.setEnglish(!service.english), child: Text(s.t('langOther'))),
          if (service.stage == Stage.ready || service.stage == Stage.notDriver)
            IconButton(tooltip: s.t('signOut'), onPressed: service.signOut, icon: const Icon(Icons.logout)),
        ],
      ),
      body: SafeArea(
        child: Column(children: [
          if (service.sandbox)
            Container(
              width: double.infinity,
              color: const Color(0xFF3B2F15),
              padding: const EdgeInsets.all(8),
              child: Text(s.t('sandbox'), textAlign: TextAlign.center, style: const TextStyle(color: Color(0xFFF2B441), fontWeight: FontWeight.w700)),
            ),
          Expanded(child: switch (service.stage) {
            Stage.loading => const Center(child: CircularProgressIndicator()),
            Stage.signedOut => SignIn(service: service),
            Stage.mustChange => SetPassword(service: service),
            Stage.notDriver => Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(s.t('notDriver')))),
            Stage.ready => Home(service: service),
          }),
        ]),
      ),
    );
  }
}

String _message(Strings s, Object e) {
  if (e is ApiError) {
    if (e.message == 'badMobile') return s.t('badMobile');
    if (e.status == 0) return s.t('offline');
    return e.message;
  }
  return e.toString();
}

class SignIn extends StatefulWidget {
  const SignIn({super.key, required this.service});
  final DriverService service;
  @override
  State<SignIn> createState() => _SignInState();
}

class _SignInState extends State<SignIn> {
  final mobile = TextEditingController(), password = TextEditingController();
  String? error;
  bool busy = false;

  @override
  Widget build(BuildContext context) {
    final s = Strings(widget.service.english);
    return ListView(padding: const EdgeInsets.all(20), children: [
      Text(s.t('signInTitle'), style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
      const SizedBox(height: 16),
      TextField(controller: mobile, keyboardType: TextInputType.phone, decoration: InputDecoration(labelText: s.t('mobile'), border: const OutlineInputBorder())),
      const SizedBox(height: 12),
      TextField(controller: password, obscureText: true, decoration: InputDecoration(labelText: s.t('password'), border: const OutlineInputBorder())),
      const SizedBox(height: 12),
      if (error != null || widget.service.error != null)
        Text(error ?? widget.service.error!, style: const TextStyle(color: Color(0xFFF2B441))),
      const SizedBox(height: 12),
      FilledButton(
        style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
        onPressed: busy
            ? null
            : () async {
                setState(() => busy = true);
                try {
                  await widget.service.signIn(mobile.text, password.text);
                } catch (e) {
                  setState(() => error = _message(s, e));
                } finally {
                  if (mounted) setState(() => busy = false);
                }
              },
        child: Text(s.t('signIn')),
      ),
    ]);
  }
}

class SetPassword extends StatefulWidget {
  const SetPassword({super.key, required this.service});
  final DriverService service;
  @override
  State<SetPassword> createState() => _SetPasswordState();
}

class _SetPasswordState extends State<SetPassword> {
  final current = TextEditingController(), next = TextEditingController();
  String? error;

  @override
  Widget build(BuildContext context) {
    final s = Strings(widget.service.english);
    return ListView(padding: const EdgeInsets.all(20), children: [
      Text(s.t('setPassword'), style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
      const SizedBox(height: 8),
      Text(s.t('setPasswordHelp')),
      const SizedBox(height: 16),
      TextField(controller: current, obscureText: true, decoration: InputDecoration(labelText: s.t('oneTime'), border: const OutlineInputBorder())),
      const SizedBox(height: 12),
      TextField(controller: next, obscureText: true, decoration: InputDecoration(labelText: s.t('newPassword'), border: const OutlineInputBorder())),
      if (error != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(error!, style: const TextStyle(color: Color(0xFFF2B441)))),
      const SizedBox(height: 16),
      FilledButton(
        style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
        onPressed: () async {
          try {
            await widget.service.changePassword(current.text, next.text);
          } catch (e) {
            setState(() => error = _message(s, e));
          }
        },
        child: Text(s.t('save')),
      ),
    ]);
  }
}

class Home extends StatelessWidget {
  const Home({super.key, required this.service});
  final DriverService service;

  @override
  Widget build(BuildContext context) {
    final s = Strings(service.english);
    final v = service.vehicle;
    return RefreshIndicator(
      onRefresh: service.refresh,
      child: ListView(padding: const EdgeInsets.all(14), children: [
        if (service.stale) _banner(s.t('stale'), warn: true),
        if (service.error != null) _banner(service.error!, warn: true),
        if (service.notice != null) _banner(s.t(service.notice!), warn: true),
        _card(context, [
          if (service.orgName != null) Text(service.orgName!, style: const TextStyle(color: Colors.white70)),
          if (v == null)
            Text(s.t('noVehicle'))
          else ...[
            Row(children: [
              Expanded(child: Text('${v['registration'] ?? v['id']}', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800))),
              _chip(s.status(v['status'] as String?), v['status'] == 'available' ? _accent : Colors.white24),
            ]),
            const SizedBox(height: 10),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: service.dutyOn,
              onChanged: service.busy || service.activeTrip != null ? null : service.setDuty,
              title: Text(service.dutyOn ? s.t('onDuty') : s.t('offDuty'), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
              subtitle: Text(service.dutyOn ? s.t('dutyHelpOn') : s.t('dutyHelpOff')),
            ),
            if (service.wantsDuty && !service.dutyOn) _banner(s.t('wentOffline'), warn: true),
            if (service.gpsProblem != null)
              Row(children: [
                Expanded(child: Text(s.t(service.gpsProblem!), style: const TextStyle(color: Color(0xFFF2B441)))),
                TextButton(
                    onPressed: () => service.gpsProblem == 'gpsOff' ? Geolocator.openLocationSettings() : Geolocator.openAppSettings(),
                    child: Text(s.t('openSettings'))),
              ]),
            if (service.sharing)
              Text(service.lastSent == null ? s.t('waitingFix') : '${s.t('lastSent')}: ${_time(service.lastSent!)}',
                  style: const TextStyle(color: Colors.white70)),
            if (service.dutyOn) ...[
              const SizedBox(height: 8),
              Text(s.t('batteryTip'), style: const TextStyle(fontSize: 13, color: Colors.white60)),
              TextButton(onPressed: Geolocator.openAppSettings, child: Text(s.t('openSettings'))),
              Text(s.t('fullScreenTip'), style: const TextStyle(fontSize: 13, color: Colors.white60)),
              TextButton(onPressed: service.askFullScreen, child: Text(s.t('openSettings'))),
            ],
          ],
        ]),
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 14, 4, 8),
          child: Text(s.t('trips'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
        ),
        if (service.jobs.isEmpty) Padding(padding: const EdgeInsets.all(8), child: Text(s.t('noJobs'), style: const TextStyle(color: Colors.white70))),
        for (final job in service.jobs) JobCard(service: service, job: job),
      ]),
    );
  }
}

String _time(DateTime t) => '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}:${t.second.toString().padLeft(2, '0')}';

Widget _card(BuildContext context, List<Widget> children) => Card(
      color: const Color(0xFF202831),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: const BorderSide(color: Color(0xFF303B47))),
      child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: children)),
    );

Widget _chip(String text, Color color) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(999)),
      child: Text(text, style: const TextStyle(fontWeight: FontWeight.w700, color: Colors.white)),
    );

Widget _banner(String text, {bool warn = false}) => Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: warn ? const Color(0xFF3B2F15) : const Color(0xFF123642),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: warn ? const Color(0xFFF2B441) : const Color(0xFF303B47)),
      ),
      child: Text(text),
    );

class JobCard extends StatelessWidget {
  const JobCard({super.key, required this.service, required this.job});
  final DriverService service;
  final Map<String, dynamic> job;

  @override
  Widget build(BuildContext context) {
    final s = Strings(service.english);
    final status = job['status'] as String?;
    final patient = (job['patient'] as Map?)?.cast<String, dynamic>();
    final destination = (job['destination'] as Map?)?.cast<String, dynamic>();
    final offer = status == 'awaiting_driver';
    final big = FilledButton.styleFrom(minimumSize: const Size.fromHeight(56), textStyle: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800));
    Widget step(String action, String key) => Padding(
          padding: const EdgeInsets.only(top: 10),
          child: FilledButton(style: big, onPressed: service.busy ? null : () => service.act(job, action), child: Text(s.t(key))),
        );
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: _card(context, [
        Row(children: [
          Expanded(child: Text('${s.t('request')} ${(job['id'] as String).substring(0, 8)}', style: const TextStyle(fontWeight: FontWeight.w800))),
          _chip(s.status(status), offer ? const Color(0xFFB77700) : _accent),
        ]),
        const SizedBox(height: 8),
        Text('${s.t('ambulance')}: ${job['assignment']?['ambulance_id'] ?? ''}'),
        if (patient != null) ...[
          Text('${s.t('emergency')}: ${s.emergency(patient['emergency'] as String?)}', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
          Text('${s.t('address')}: ${patient['address'] ?? ''}'),
          if ((patient['note'] ?? '').toString().isNotEmpty) Text('${s.t('note')}: ${patient['note']}'),
        ] else
          Text(s.t('detailsAfterAccept'), style: const TextStyle(color: Colors.white70)),
        if (destination != null) Text('${s.t('destination')}: ${destination['name']}'),
        if (patient != null)
          Wrap(spacing: 8, children: [
            OutlinedButton.icon(
                icon: const Icon(Icons.call),
                onPressed: () => launchUrl(Uri(scheme: 'tel', path: '${patient['phone']}')),
                label: Text(s.t('callPatient'))),
            OutlinedButton.icon(
                icon: const Icon(Icons.directions),
                onPressed: () => _directions(patient),
                label: Text(s.t('pickupMap'))),
            if (destination?['pin'] != null)
              OutlinedButton.icon(
                  icon: const Icon(Icons.local_hospital),
                  onPressed: () => _directions((destination!['pin'] as Map).cast<String, dynamic>()),
                  label: Text(s.t('hospitalMap'))),
          ]),
        if (offer) ...[
          step('accept', 'accept'),
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: OutlinedButton(
              style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
              onPressed: service.busy ? null : () => _reject(context, s),
              child: Text(s.t('reject')),
            ),
          ),
        ],
        if (status == 'dispatched') step('en_route', 'enRoute'),
        if (status == 'en_route') step('arrived', 'arrived'),
        if (status == 'arrived') step('onboard', 'onboard'),
        if (status == 'onboard') step('complete', 'complete'),
        if (status == 'cancel_requested') Padding(padding: const EdgeInsets.only(top: 8), child: _banner(s.t('cancelPending'), warn: true)),
      ]),
    );
  }

  void _directions(Map<String, dynamic> p) => launchUrl(
      Uri.parse('https://www.google.com/maps/dir/?api=1&destination=${p['lat']},${p['lng']}'),
      mode: LaunchMode.externalApplication);

  Future<void> _reject(BuildContext context, Strings s) async {
    final reason = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(s.t('rejectReason')),
        content: TextField(controller: reason, maxLength: 200, autofocus: true),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(s.t('cancel'))),
          FilledButton(onPressed: () => Navigator.pop(context, reason.text.trim().isNotEmpty), child: Text(s.t('reject'))),
        ],
      ),
    );
    if (ok == true) await service.act(job, 'reject', reason.text.trim());
  }
}
