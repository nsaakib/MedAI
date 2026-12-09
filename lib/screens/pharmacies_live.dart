import '../localization.dart';

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../design.dart';
import '../models.dart';
import '../services/api.dart';
import '../motion.dart';

class PharmaciesLive extends StatefulWidget {
  const PharmaciesLive({super.key});
  @override
  State<PharmaciesLive> createState() => _PharmaciesLiveState();
}

class _PharmaciesLiveState extends State<PharmaciesLive> {
  LatLng? position;
  List<Map<String, dynamic>> pharmacies = [];
  bool busy = false;
  String? error;
  final area = TextEditingController();
  int radius = 3000;
  @override
  void dispose() {
    area.dispose();
    super.dispose();
  }

  Future<void> locate() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      if (!await Geolocator.isLocationServiceEnabled())
        throw StateError(
          'Turn on location services, or search an area in Google Maps below.',
        );
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied)
        permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever)
        throw StateError(
          'Location permission is unavailable. Enable it in settings, or search an area below.',
        );
      Position p;
      try {
        p = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.medium,
            timeLimit: Duration(seconds: 45),
          ),
        );
      } on TimeoutException {
        final cached = await Geolocator.getLastKnownPosition();
        final age = cached == null
            ? const Duration(days: 1)
            : DateTime.now().difference(cached.timestamp);
        if (cached == null ||
            age.isNegative ||
            age > const Duration(minutes: 5) ||
            cached.accuracy > 300) {
          throw StateError(
            'Could not obtain your location. Enable Precise location and Google Location Accuracy, then retry outdoors or use the area search below.',
          );
        }
        if (!mounted) return;
        final use = await showDialog<bool>(
          context: context,
          builder: (d) => AlertDialog(
            title: Text(tr('Use recent location?')),
            content: Text(
              tr(
                'Location is ${age.inMinutes} minute(s) old, estimated accuracy ${cached.accuracy.round()} m. Search around it?',
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(d, false),
                child: Text(tr('Cancel')),
              ),
              TextButton(
                onPressed: () => Navigator.pop(d, true),
                child: Text(tr('Use location')),
              ),
            ],
          ),
        );
        if (use != true) return;
        p = cached;
      }
      if (!mounted) return;
      final data = await Scope.of(context).api.request(
        'POST',
        '/pharmacies/nearby',
        {'latitude': p.latitude, 'longitude': p.longitude, 'radius_m': radius},
      );
      if (mounted)
        setState(() {
          position = LatLng(p.latitude, p.longitude);
          pharmacies = (data['items'] as List)
              .map((i) => Map<String, dynamic>.from(i))
              .toList();
        });
    } catch (e) {
      if (mounted) {
        setState(
          () => error = e is StateError
              ? e.message
              : e is ApiError
              ? e.message
              : 'Pharmacies could not be loaded. Check the connection and try again.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> maps([Map<String, dynamic>? pharmacy]) async {
    final query = pharmacy == null
        ? 'pharmacies near ${area.text.trim().isEmpty ? 'me' : area.text.trim()}'
        : '${pharmacy['latitude']},${pharmacy['longitude']}';
    final uri = pharmacy == null
        ? Uri.https('www.google.com', '/maps/search/', {
            'api': '1',
            'query': query,
          })
        : Uri.https('www.google.com', '/maps/dir/', {
            'api': '1',
            'destination': query,
          });
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication) && mounted)
      message(
        context,
        tr('Could not open maps'),
        tr('Open Google Maps and search for pharmacies in your area.'),
      );
  }

  Widget _pharmacy(Map<String, dynamic> p) {
    final km = digits(((p['distance_m'] as int) / 1000).toStringAsFixed(1));
    final address = p['address'].toString();
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: border, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Bubble(Icons.local_pharmacy_outlined, color: purple),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tr(p['name']),
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: navy,
                      ),
                    ),
                    Text(
                      tr(
                        '{value} km · straight line',
                      ).replaceAll('{value}', km),
                      style: const TextStyle(fontSize: 15, color: ink2),
                    ),
                  ],
                ),
              ),
            ],
          ),
          gap(8),
          Text(
            tr(address.isEmpty ? 'Address not mapped' : address),
            style: const TextStyle(fontSize: 15, color: navy, height: 1.4),
          ),
          if (p['opening_hours'] != null)
            Text(
              tr('Reported hours: ${p['opening_hours']}'),
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: Color(0xFF0A6B51),
              ),
            ),
          gap(10),
          Row(
            children: [
              Expanded(
                child: _pill(
                  'Directions',
                  Icons.directions_outlined,
                  () => maps(p),
                ),
              ),
              if (p['phone'] != null) ...[
                const SizedBox(width: 8),
                Expanded(
                  child: _pill(
                    'Call',
                    Icons.call_outlined,
                    () => launchUrl(Uri(scheme: 'tel', path: p['phone'])),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _pill(String label, IconData icon, VoidCallback onTap) =>
      OutlinedButton.icon(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size.fromHeight(48),
          shape: const StadiumBorder(),
          side: const BorderSide(color: Color(0xFFCFDBFF), width: 1.5),
          backgroundColor: soft,
          foregroundColor: const Color(0xFF145AE0),
        ),
        onPressed: onTap,
        icon: Icon(icon, size: 22),
        label: Text(
          tr(label),
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        ),
      );

  @override
  Widget build(BuildContext c) => AppFrame(
    back: true,
    title: tr('Nearby Pharmacies'),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        BigChoices<int>(
          label: 'Search radius',
          columns: 3,
          value: radius,
          options: const [
            (1000, '1 km'),
            (3000, '3 km'),
            (5000, '5 km'),
          ],
          onChanged: busy ? null : (v) => setState(() => radius = v),
        ),
        ActionButton(
          tr('Find Near My Location'),
          icon: Icons.my_location,
          onTap: busy ? null : locate,
        ),
        gap(10),
        Text(
          tr(
            'Distance is measured in a straight line, so the road may be a little longer.',
          ),
          style: const TextStyle(fontSize: 15, color: ink2, height: 1.4),
        ),
        gap(12),
        if (busy)
          const Padding(
            padding: EdgeInsets.all(25),
            child: Center(child: MedLoader(label: 'Finding pharmacies…')),
          ),
        if (error != null) ...[
          note(tr(error!)),
          SoftButton(
            'Open location permissions',
            icon: Icons.settings_outlined,
            onTap: Geolocator.openAppSettings,
          ),
          SoftButton(
            'Open location service settings',
            icon: Icons.location_on_outlined,
            onTap: Geolocator.openLocationSettings,
          ),
        ],
        if (position != null) ...[
          ClipRRect(
            borderRadius: BorderRadius.circular(22),
            child: SizedBox(
              height: 260,
              child: FlutterMap(
                key: ValueKey(
                  '${position!.latitude}/${position!.longitude}/$radius',
                ),
                options: MapOptions(initialCenter: position!, initialZoom: 14),
                children: [
                  TileLayer(
                    urlTemplate: const String.fromEnvironment(
                      'MAP_TILE_URL',
                      defaultValue:
                          'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                    ),
                    userAgentPackageName: 'bd.medai.patient',
                  ),
                  MarkerLayer(
                    markers: [
                      Marker(
                        point: position!,
                        width: 34,
                        height: 34,
                        child: const Icon(
                          Icons.my_location,
                          color: blue,
                          size: 30,
                        ),
                      ),
                      for (final p in pharmacies)
                        Marker(
                          point: LatLng(
                            (p['latitude'] as num).toDouble(),
                            (p['longitude'] as num).toDouble(),
                          ),
                          width: 44,
                          height: 44,
                          child: GestureDetector(
                            onTap: () => maps(p),
                            child: const Icon(
                              Icons.local_pharmacy,
                              color: purple,
                              size: 36,
                            ),
                          ),
                        ),
                    ],
                  ),
                  Align(
                    alignment: Alignment.bottomRight,
                    child: Material(
                      color: Colors.white,
                      child: InkWell(
                        onTap: () => launchUrl(
                          Uri.parse('https://www.openstreetmap.org/copyright'),
                          mode: LaunchMode.externalApplication,
                        ),
                        child: const Padding(
                          padding: EdgeInsets.all(6),
                          child: Text(
                            '© OpenStreetMap contributors',
                            style: TextStyle(fontSize: 12),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          gap(14),
          Heading(
            tr(
              '{value} mapped pharmacies',
            ).replaceAll('{value}', digits(pharmacies.length)),
          ),
          if (pharmacies.isEmpty)
            note(
              tr(
                'No pharmacies were mapped in this search area. Coverage may be incomplete; try Google Maps below.',
              ),
              color: blue,
            ),
          for (final p in pharmacies) _pharmacy(p),
        ],
        gap(10),
        Heading(tr('Search another area')),
        TextField(
          controller: area,
          style: const TextStyle(fontSize: 18),
          decoration: InputDecoration(
            labelText: tr('City or neighbourhood (optional)'),
            hintText: tr('Dhanmondi, Dhaka'),
          ),
        ),
        gap(12),
        SoftButton(
          'Open Google Maps',
          icon: Icons.map_outlined,
          onTap: () => maps(),
        ),
        gap(4),
        small(
          'Location is sent only for this search, not saved to your patient record. Listings do not confirm medicine stock.',
        ),
      ],
    ),
  );
}
