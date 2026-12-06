import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import 'driver.dart';
import 'strings.dart';

const accent = Color(0xFF1FBF86);
const amber = Color(0xFFF2B441);
const ink = Color(0xFF06261A);
const panel = Color(0xFF1B232A);
const muted = Color(0xFF9FB0AA);

/// Picks the one screen that matters now: an offer, a trip, a finished trip, or the duty switch.
class Home extends StatelessWidget {
  const Home({super.key, required this.service});
  final DriverService service;

  @override
  Widget build(BuildContext context) {
    final offer = service.offer, trip = service.currentTrip;
    final Widget view;
    if (offer != null) {
      view = OfferView(key: ValueKey('offer-${offer['assignment']['id']}'), service: service, job: offer);
    } else if (trip != null) {
      view = TripView(key: const ValueKey('trip'), service: service, job: trip);
    } else if (service.justFinished) {
      view = DoneView(key: const ValueKey('done'), service: service);
    } else {
      view = DutyView(key: const ValueKey('duty'), service: service);
    }
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 350),
      transitionBuilder: (child, a) => FadeTransition(
        opacity: a,
        child: SlideTransition(position: Tween(begin: const Offset(0, .04), end: Offset.zero).animate(a), child: child),
      ),
      child: view,
    );
  }
}

Widget banner(String text, {bool warn = true}) => Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: warn ? const Color(0xFF3B2F15) : const Color(0xFF123642),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Text(text, style: TextStyle(color: warn ? amber : Colors.white, fontSize: 15)),
    );

Widget chip(String text, Color color, {Color fg = Colors.white}) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(999)),
      child: Text(text, style: TextStyle(fontWeight: FontWeight.w700, color: fg)),
    );

ButtonStyle bigButton({Color bg = accent, Color fg = ink}) => FilledButton.styleFrom(
      backgroundColor: bg,
      foregroundColor: fg,
      minimumSize: const Size.fromHeight(64),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      textStyle: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
    );

String clock(DateTime t) =>
    '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}:${t.second.toString().padLeft(2, '0')}';

/// Expanding rings behind a round control, like a radar ping.
class Pulse extends StatefulWidget {
  const Pulse({super.key, required this.size, required this.active, required this.child, this.color = accent});
  final double size;
  final bool active;
  final Widget child;
  final Color color;
  @override
  State<Pulse> createState() => _PulseState();
}

class _PulseState extends State<Pulse> with SingleTickerProviderStateMixin {
  late final AnimationController c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1600));

  @override
  void initState() {
    super.initState();
    if (widget.active) c.repeat();
  }

  @override
  void didUpdateWidget(Pulse old) {
    super.didUpdateWidget(old);
    if (widget.active && !c.isAnimating) c.repeat();
    if (!widget.active) c.stop();
  }

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: widget.size * 1.6,
      height: widget.size * 1.6,
      child: Stack(alignment: Alignment.center, children: [
        if (widget.active)
          for (final shift in [0.0, 0.5])
            AnimatedBuilder(
              animation: c,
              builder: (_, _) {
                final t = (c.value + shift) % 1;
                return Container(
                  width: widget.size * (0.85 + 0.75 * t),
                  height: widget.size * (0.85 + 0.75 * t),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: widget.color.withValues(alpha: 0.7 * (1 - t)), width: 3),
                  ),
                );
              },
            ),
        widget.child,
      ]),
    );
  }
}

class DutyView extends StatelessWidget {
  const DutyView({super.key, required this.service});
  final DriverService service;

  @override
  Widget build(BuildContext context) {
    final s = Strings(service.english);
    final v = service.vehicle;
    final on = service.dutyOn;
    return RefreshIndicator(
      onRefresh: service.refresh,
      child: ListView(padding: const EdgeInsets.fromLTRB(18, 8, 18, 24), children: [
        if (service.stale) banner(s.t('stale')),
        if (service.error != null) banner(service.error!),
        if (service.notice != null) banner(s.t(service.notice!)),
        if (service.wantsDuty && !on && service.notice == null) banner(s.t('wentOffline')),
        Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (service.orgName != null) Text(service.orgName!, style: const TextStyle(color: muted)),
              Text('${v?['registration'] ?? v?['id'] ?? ''}',
                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, letterSpacing: .3)),
            ]),
          ),
          if (v != null) chip(s.status(v['status'] as String?), v['status'] == 'available' ? accent : Colors.white24,
              fg: v['status'] == 'available' ? ink : Colors.white),
        ]),
        const SizedBox(height: 16),
        if (v == null)
          banner(s.t('noVehicle'))
        else
          AnimatedContainer(
            duration: const Duration(milliseconds: 400),
            padding: const EdgeInsets.fromLTRB(20, 22, 20, 22),
            decoration: BoxDecoration(color: on ? const Color(0xFF14382C) : panel, borderRadius: BorderRadius.circular(28)),
            child: Column(children: [
              Text(on ? s.t('youOnDuty') : s.t('youOffline'),
                  style: TextStyle(fontSize: 16, color: on ? const Color(0xFF9FE3C8) : muted)),
              Pulse(
                size: 168,
                active: on,
                child: Semantics(
                  button: true,
                  label: s.t('knobLabel'),
                  child: Material(
                    color: on ? accent : const Color(0xFF2A343C),
                    shape: const CircleBorder(),
                    elevation: 10,
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: service.busy ? null : () => service.setDuty(!on),
                      child: SizedBox(
                        width: 168,
                        height: 168,
                        child: Center(
                          child: service.busy
                              ? CircularProgressIndicator(color: on ? ink : accent)
                              : Text(on ? s.t('knobOn') : s.t('knobOff'),
                                  textAlign: TextAlign.center,
                                  style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: on ? ink : Colors.white)),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Text(on ? s.t('dutyHelpOn') : s.t('dutyHelpOff'),
                  textAlign: TextAlign.center, style: TextStyle(color: on ? const Color(0xFF9FE3C8) : muted, fontSize: 15)),
            ]),
          ),
        if (service.gpsProblem != null) ...[
          const SizedBox(height: 12),
          banner(s.t(service.gpsProblem!)),
          OutlinedButton(
            onPressed: () => service.gpsProblem == 'gpsOff' ? Geolocator.openLocationSettings() : Geolocator.openAppSettings(),
            child: Text(s.t('openSettings')),
          ),
        ],
        const SizedBox(height: 14),
        Row(children: [
          Expanded(child: _stat(s.t('lastSent'), service.lastSent == null ? '—' : clock(service.lastSent!))),
          const SizedBox(width: 12),
          Expanded(
              child: _stat(s.t('accuracy'),
                  service.sharing && service.here != null ? '${service.here!.accuracy.round()} m' : '—')),
        ]),
        const SizedBox(height: 14),
        Theme(
          data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
          child: Material(
            color: panel,
            borderRadius: BorderRadius.circular(20),
            clipBehavior: Clip.antiAlias,
            child: ExpansionTile(
              title: Text(s.t('phoneSetup'), style: const TextStyle(fontWeight: FontWeight.w700)),
              childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              expandedCrossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(s.t('batteryTip'), style: const TextStyle(color: muted)),
                TextButton(onPressed: Geolocator.openAppSettings, child: Text(s.t('openSettings'))),
                Text(s.t('fullScreenTip'), style: const TextStyle(color: muted)),
                TextButton(onPressed: service.askFullScreen, child: Text(s.t('openSettings'))),
              ],
            ),
          ),
        ),
      ]),
    );
  }

  Widget _stat(String label, String value) => Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(20)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: const TextStyle(color: muted, fontSize: 13)),
          const SizedBox(height: 4),
          Text(value, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
        ]),
      );
}

class OfferView extends StatefulWidget {
  const OfferView({super.key, required this.service, required this.job});
  final DriverService service;
  final Map<String, dynamic> job;
  @override
  State<OfferView> createState() => _OfferViewState();
}

class _OfferViewState extends State<OfferView> with WidgetsBindingObserver {
  late final Timer tick = Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));
  Timer? _hush;

  @override
  void initState() {
    super.initState();
    tick;
    WidgetsBinding.instance.addObserver(this);
    _seen(WidgetsBinding.instance.lifecycleState);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) => _seen(state);

  // Once the driver has the offer on screen in the app for a moment, the ring stops (the owner's
  // decision: it rings until the offer is opened, answered or expires).
  void _seen(AppLifecycleState? state) {
    _hush?.cancel();
    if (state == AppLifecycleState.resumed) {
      _hush = Timer(const Duration(seconds: 2), () => widget.service.silenceOffer(widget.job));
    }
  }

  @override
  void dispose() {
    tick.cancel();
    _hush?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final service = widget.service, job = widget.job;
    final s = Strings(service.english);
    final left = service.secondsLeft(job);
    final window = service.offerWindow(job);
    final info = (job['offer'] as Map?)?.cast<String, dynamic>() ?? {};
    final km = info['straight_km'] as num?;
    final kit = ((info['equipment'] as List?) ?? []).map((e) => s.t('eq_$e')).join(' · ');
    final category = info['category'] ?? job['assignment']?['category'];
    final late = left <= 20;
    return Container(
      decoration: const BoxDecoration(
        gradient: RadialGradient(center: Alignment(0, -.45), radius: .9, colors: [Color(0xFF163A2E), Color(0xFF12181D)]),
      ),
      padding: const EdgeInsets.fromLTRB(22, 8, 22, 22),
      child: Column(children: [
        Text(s.t('newOffer'), style: const TextStyle(color: accent, fontSize: 17, fontWeight: FontWeight.w700)),
        Expanded(
          child: Center(
            child: Pulse(
              size: 210,
              active: true,
              color: late ? amber : accent,
              child: SizedBox(
                width: 210,
                height: 210,
                child: Stack(alignment: Alignment.center, children: [
                  SizedBox.expand(
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(end: left / window),
                      duration: const Duration(milliseconds: 900),
                      builder: (_, value, _) => CircularProgressIndicator(
                        value: value,
                        strokeWidth: 10,
                        strokeCap: StrokeCap.round,
                        backgroundColor: const Color(0xFF24313A),
                        color: late ? amber : accent,
                      ),
                    ),
                  ),
                  Column(mainAxisSize: MainAxisSize.min, children: [
                    Text('$left', style: const TextStyle(fontSize: 64, fontWeight: FontWeight.w800, height: 1)),
                    Text(s.t('secondsLeft'), style: const TextStyle(color: muted)),
                  ]),
                ]),
              ),
            ),
          ),
        ),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(22)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (km != null) _row(s.t('straightKm'), '${km.toStringAsFixed(1)} km'),
            if (category != null) _row(s.t('kind'), [s.t('cat_$category'), if (kit.isNotEmpty) kit].join(' · ')),
            const SizedBox(height: 6),
            Text(s.t('detailsAfterAccept'), style: const TextStyle(color: muted, fontSize: 13)),
          ]),
        ),
        const SizedBox(height: 16),
        Row(children: [
          Expanded(
            child: FilledButton(
              style: bigButton(bg: const Color(0xFF2A2F35), fg: const Color(0xFFFFB4A8)),
              onPressed: service.busy ? null : () => _reject(context, s),
              child: Text(s.t('reject')),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            flex: 2,
            child: FilledButton(
              style: bigButton(),
              onPressed: service.busy || left == 0 ? null : () => service.act(job, 'accept'),
              child: Text(s.t('accept')),
            ),
          ),
        ]),
      ]),
    );
  }

  Widget _row(String label, String value) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(children: [
          Expanded(child: Text(label, style: const TextStyle(color: muted))),
          const SizedBox(width: 8),
          Flexible(child: Text(value, textAlign: TextAlign.end, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16))),
        ]),
      );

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
    if (ok == true) await widget.service.act(widget.job, 'reject', reason.text.trim());
  }
}

LatLng? _point(Object? p) {
  if (p is! Map || p['lat'] is! num || p['lng'] is! num) return null;
  return LatLng((p['lat'] as num).toDouble(), (p['lng'] as num).toDouble());
}

class TripView extends StatelessWidget {
  const TripView({super.key, required this.service, required this.job});
  final DriverService service;
  final Map<String, dynamic> job;

  static const _order = ['dispatched', 'en_route', 'arrived', 'onboard'];
  static const _actions = ['en_route', 'arrived', 'onboard', 'complete'];
  static const _buttons = ['enRoute', 'arrived', 'onboard', 'complete'];
  static const _titles = ['titleStart', 'titleGoing', 'titleBoard', 'titleHospital'];
  static const _where = ['accepted', 'toPickup', 'atPickup', 'toHospital'];
  static const _steps = ['stepGo', 'stepThere', 'stepBoard', 'stepDone'];

  @override
  Widget build(BuildContext context) {
    final s = Strings(service.english);
    final status = job['status'] as String?;
    final step = math.max(0, _order.indexOf(status ?? ''));
    final patient = (job['patient'] as Map?)?.cast<String, dynamic>() ?? {};
    final destination = (job['destination'] as Map?)?.cast<String, dynamic>();
    final pickup = _point(patient);
    final hospital = _point(destination?['pin']);
    final target = step >= 3 ? hospital : pickup;
    final here = service.here != null
        ? LatLng(service.here!.latitude, service.here!.longitude)
        : _point(job['assignment']?['location']);
    final km = here != null && target != null ? const Distance().as(LengthUnit.Meter, here, target) / 1000 : null;
    return Column(children: [
      Expanded(
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 12), children: [
          if (status == 'cancel_requested') banner(s.t('cancelPending')),
          if (service.error != null) banner(service.error!),
          ClipRRect(
            borderRadius: BorderRadius.circular(24),
            child: SizedBox(height: 260, child: _map(here, pickup, hospital, target)),
          ),
          const SizedBox(height: 14),
          Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(s.t(_where[step]), style: const TextStyle(color: muted)),
                Text(s.t(_titles[step]), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
              ]),
            ),
            if (km != null)
              Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Text('${km.toStringAsFixed(1)} km', style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: accent)),
                Text(s.t('straightKm'), style: const TextStyle(color: muted, fontSize: 11)),
              ]),
          ]),
          const SizedBox(height: 14),
          Row(children: [
            for (var i = 0; i < 4; i++)
              Expanded(
                child: Padding(
                  padding: EdgeInsets.only(right: i < 3 ? 6 : 0),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 400),
                      height: 6,
                      decoration: BoxDecoration(
                        color: i < step ? accent : (i == step ? amber : const Color(0xFF2A343C)),
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(s.t(_steps[i]), style: TextStyle(fontSize: 12, color: i <= step ? Colors.white : muted)),
                  ]),
                ),
              ),
          ]),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(20)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${s.t('emergency')}: ${s.emergency(patient['emergency'] as String?)}',
                  style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              Text('${s.t('address')}: ${patient['address'] ?? ''}'),
              if ((patient['note'] ?? '').toString().isNotEmpty) Text('${s.t('note')}: ${patient['note']}'),
              if (destination != null) Text('${s.t('destination')}: ${destination['name'] ?? ''}'),
            ]),
          ),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(
              child: _action(Icons.call, s.t('callPatient'),
                  patient['phone'] == null ? null : () => launchUrl(Uri(scheme: 'tel', path: '${patient['phone']}'))),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _action(Icons.navigation_outlined, s.t('directions'),
                  target == null
                      ? null
                      : () => launchUrl(
                          Uri.parse('https://www.google.com/maps/dir/?api=1&destination=${target.latitude},${target.longitude}'),
                          mode: LaunchMode.externalApplication)),
            ),
          ]),
        ]),
      ),
      if (status != 'cancel_requested')
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 18),
          child: FilledButton(
            style: bigButton(),
            onPressed: service.busy ? null : () => service.act(job, _actions[step]),
            child: Text(s.t(_buttons[step])),
          ),
        ),
    ]);
  }

  Widget _action(IconData icon, String label, VoidCallback? onTap) => FilledButton.icon(
        style: FilledButton.styleFrom(
          backgroundColor: panel,
          foregroundColor: Colors.white,
          minimumSize: const Size.fromHeight(52),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        ),
        onPressed: onTap,
        icon: Icon(icon, size: 20),
        label: Text(label, style: const TextStyle(fontSize: 16)),
      );

  Widget _map(LatLng? here, LatLng? pickup, LatLng? hospital, LatLng? target) {
    final points = <LatLng>[?here, ?target];
    if (service.tiles == null || points.isEmpty) {
      return Container(
        color: const Color(0xFF1A2A2A),
        alignment: Alignment.center,
        child: Text(Strings(service.english).t('noFixYet'), style: const TextStyle(color: muted)),
      );
    }
    Marker pin(LatLng p, Color color, IconData icon) => Marker(
          point: p,
          width: 40,
          height: 40,
          child: Container(
            decoration: BoxDecoration(color: color, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 3)),
            child: Icon(icon, color: ink, size: 20),
          ),
        );
    return FlutterMap(
      // A new camera fit whenever the target or the first fix changes.
      key: ValueKey('${target?.latitude},${target?.longitude},${here == null}'),
      options: MapOptions(
        initialCameraFit: points.length > 1
            ? CameraFit.coordinates(coordinates: points, padding: const EdgeInsets.all(48), maxZoom: 16)
            : null,
        initialCenter: points.first,
        initialZoom: 15,
        interactionOptions: const InteractionOptions(flags: InteractiveFlag.all & ~InteractiveFlag.rotate),
      ),
      children: [
        TileLayer(urlTemplate: service.tiles, userAgentPackageName: 'org.medai.medai_driver'),
        if (here != null && target != null)
          PolylineLayer(polylines: [
            Polyline(points: [here, target], color: accent, strokeWidth: 4, pattern: StrokePattern.dotted()),
          ]),
        MarkerLayer(markers: [
          if (pickup != null) pin(pickup, amber, Icons.person_pin_circle),
          if (hospital != null) pin(hospital, const Color(0xFFFF8A80), Icons.local_hospital),
          if (here != null) pin(here, accent, Icons.airport_shuttle),
        ]),
        if (service.attribution != null)
          Align(
            alignment: Alignment.bottomRight,
            child: Container(
              color: const Color(0xCC12181D),
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              child: Text(service.attribution!, style: const TextStyle(fontSize: 10, color: muted)),
            ),
          ),
      ],
    );
  }
}

class DoneView extends StatelessWidget {
  const DoneView({super.key, required this.service});
  final DriverService service;

  @override
  Widget build(BuildContext context) {
    final s = Strings(service.english);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: const Duration(milliseconds: 600),
            curve: Curves.elasticOut,
            builder: (_, v, child) => Transform.scale(scale: v, child: child),
            child: Container(
              width: 120,
              height: 120,
              decoration: const BoxDecoration(color: accent, shape: BoxShape.circle),
              child: const Icon(Icons.check_rounded, color: ink, size: 72),
            ),
          ),
          const SizedBox(height: 18),
          Text(s.t('doneTitle'), style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          Text(s.t('doneText'), textAlign: TextAlign.center, style: const TextStyle(color: muted, fontSize: 15)),
          const SizedBox(height: 24),
          FilledButton(
            style: bigButton(),
            onPressed: service.busy ? null : () => service.setDuty(true),
            child: Text(s.t('backOnDuty')),
          ),
          const SizedBox(height: 8),
          TextButton(onPressed: service.dismissFinished, child: Text(s.t('takeBreak'), style: const TextStyle(color: muted))),
        ]),
      ),
    );
  }
}
