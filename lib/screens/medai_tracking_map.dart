import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' show Distance, LatLng, LengthUnit;
import 'package:url_launcher/url_launcher.dart';

import 'sos_text.dart';

class MedAiTrackingMap extends StatefulWidget {
  const MedAiTrackingMap({
    super.key,
    required this.pickup,
    this.destination,
    this.center,
    this.vehicle,
    this.vehicleFresh = true,
    this.headingTo,
    this.route = const [],
    this.onLocate,
    this.locating = false,
    this.tiles,
    this.credit,
    this.onPickupChanged,
    this.accuracy,
  });

  /// [center] is the responding medical organization. [headingTo] is the point
  /// kept on screen together with the ambulance while the map follows it.
  final LatLng? pickup, destination, center, vehicle, headingTo;

  /// False when [vehicle] is only the last known position.
  final bool vehicleFresh;
  final List<LatLng> route;
  final VoidCallback? onLocate;
  final bool locating;
  final String? tiles, credit;
  final ValueChanged<LatLng>? onPickupChanged;
  final double? accuracy;

  @override
  State<MedAiTrackingMap> createState() => _MedAiTrackingMapState();
}

class _MedAiTrackingMapState extends State<MedAiTrackingMap>
    with TickerProviderStateMixin {
  final map = MapController();
  late final AnimationController travel;
  late final AnimationController lights;
  bool ready = false, follow = true, tileFailed = false;
  int tileVersion = 0;
  LatLng? from;
  double? heading;

  bool get still => MediaQuery.disableAnimationsOf(context);

  static LatLng _between(LatLng a, LatLng b, double t) => LatLng(
    a.latitude + (b.latitude - a.latitude) * t,
    a.longitude + (b.longitude - a.longitude) * t,
  );

  /// Where the marker is drawn: always between two reported GPS positions.
  LatLng? get shown {
    final to = widget.vehicle, start = from;
    return to == null || start == null ? to : _between(start, to, travel.value);
  }

  @override
  void initState() {
    super.initState();
    travel = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 4),
    )..addListener(_followVehicle);
    // About one change per half second, well under the flash rate that can
    // harm people with photosensitive epilepsy.
    lights = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _updateLights();
  }

  void _updateLights() {
    final run = widget.vehicle != null && widget.vehicleFresh && !still;
    if (run && !lights.isAnimating) lights.repeat();
    if (!run) lights.stop();
  }

  @override
  void didUpdateWidget(covariant MedAiTrackingMap old) {
    super.didUpdateWidget(old);
    if (old.tiles != widget.tiles) tileFailed = false;
    final to = widget.vehicle, previous = old.vehicle;
    if (to != previous) {
      if (to == null || previous == null) {
        travel.stop();
        from = heading = null;
        follow = true;
      } else {
        // Continue from where the marker is drawn now, not the previous fix.
        final start = from;
        final drawn = start == null
            ? previous
            : _between(start, previous, travel.value);
        const metres = Distance();
        // Shorter movements are usually GPS noise, not a direction of travel.
        if (metres.as(LengthUnit.Meter, previous, to) >= 15) {
          heading = metres.bearing(previous, to) * math.pi / 180;
        }
        travel.stop();
        from = null;
        if (!still && metres.as(LengthUnit.Meter, drawn, to) <= 3000) {
          from = drawn;
          // Started after this frame: its listener moves the map camera.
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && widget.vehicle == to) travel.forward(from: 0);
          });
          travel.removeListener(_followVehicle);
          travel.value = 0;
          travel.addListener(_followVehicle);
        }
      }
    }
    _updateLights();
    if (old.pickup != widget.pickup ||
        old.destination != widget.destination ||
        old.headingTo != widget.headingTo ||
        old.vehicle != widget.vehicle) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !ready) return;
        if (widget.vehicle != null) {
          _followVehicle();
        } else {
          final point = widget.pickup ?? widget.destination;
          if (point != null) map.move(point, math.max(map.camera.zoom, 15));
        }
      });
    }
  }

  void _followVehicle() {
    final point = shown, other = widget.headingTo;
    if (!ready || !follow || point == null) return;
    if (other == null) {
      map.move(point, map.camera.zoom);
    } else {
      map.fitCamera(
        CameraFit.coordinates(
          coordinates: [point, other],
          // Room for the whole marker above the sheet.
          padding: EdgeInsets.fromLTRB(
            48,
            math.min(48, map.camera.nonRotatedSize.height * .2),
            48,
            math.min(72, map.camera.nonRotatedSize.height * .45),
          ),
          maxZoom: 16.5,
        ),
      );
    }
  }

  @override
  void dispose() {
    travel.dispose();
    lights.dispose();
    map.dispose();
    super.dispose();
  }

  Marker _pin(LatLng point, IconData icon, Color color, String label) => Marker(
    point: point,
    width: 46,
    height: 46,
    child: Semantics(
      label: label,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white, width: 3),
          boxShadow: const [BoxShadow(color: Color(0x44000000), blurRadius: 8)],
        ),
        child: Icon(icon, color: Colors.white, size: 24),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final pickup = widget.pickup, destination = widget.destination;
    final center = widget.center, vehicle = widget.vehicle;
    final tiles = widget.tiles, credit = widget.credit ?? '';
    return Stack(
      fit: StackFit.expand,
      children: [
        MergeSemantics(
          child: Semantics(
            label: st('মানচিত্র', 'Map'),
            child: FlutterMap(
              mapController: map,
              options: MapOptions(
                backgroundColor: const Color(0xffe8edf5),
                initialCenter:
                    vehicle ?? pickup ?? const LatLng(23.8103, 90.4125),
                initialZoom: pickup == null ? 12 : 16,
                onMapReady: () {
                  ready = true;
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (mounted) _followVehicle();
                  });
                },
                onTap: widget.onPickupChanged == null
                    ? null
                    : (_, point) => widget.onPickupChanged!(point),
                onPositionChanged: (_, gesture) {
                  if (gesture && widget.vehicle != null && follow) {
                    setState(() => follow = false);
                  }
                },
              ),
              children: [
                if (tiles != null)
                  TileLayer(
                    key: ValueKey((tiles, tileVersion)),
                    urlTemplate: tiles,
                    userAgentPackageName: 'com.example.med_ai',
                    maxNativeZoom: 18,
                    errorTileCallback: (_, _, _) {
                      if (tileFailed) return;
                      WidgetsBinding.instance.addPostFrameCallback((_) {
                        if (mounted && widget.tiles == tiles && !tileFailed) {
                          setState(() => tileFailed = true);
                        }
                      });
                    },
                  ),
                if (widget.route.length > 1)
                  PolylineLayer(
                    polylines: [
                      Polyline(
                        points: widget.route,
                        strokeWidth: 6,
                        color: sosBlue,
                        borderStrokeWidth: 3,
                        borderColor: Colors.white,
                      ),
                    ],
                  ),
                if (pickup != null && (widget.accuracy ?? 0) > 0)
                  CircleLayer(
                    circles: [
                      CircleMarker(
                        point: pickup,
                        radius: widget.accuracy!.clamp(1, 2000).toDouble(),
                        useRadiusInMeter: true,
                        color: const Color(0x1f1250c4),
                        borderColor: const Color(0x801250c4),
                        borderStrokeWidth: 1,
                      ),
                    ],
                  ),
                MarkerLayer(
                  markers: [
                    if (center != null)
                      _pin(
                        center,
                        Icons.home_work,
                        sosGreen,
                        st('অ্যাম্বুলেন্স সেবাকেন্দ্র', 'Ambulance center'),
                      ),
                    if (destination != null)
                      _pin(
                        destination,
                        Icons.local_hospital,
                        const Color(0xff5b34b5),
                        st('গন্তব্য হাসপাতাল', 'Destination hospital'),
                      ),
                    if (pickup != null)
                      _pin(
                        pickup,
                        Icons.person,
                        sosInk,
                        st('রোগীর অবস্থান', 'Patient location'),
                      ),
                  ],
                ),
                if (vehicle != null)
                  AnimatedBuilder(
                    animation: travel,
                    builder: (_, _) => MarkerLayer(
                      markers: [
                        Marker(
                          point: shown!,
                          width: 76,
                          height: 76,
                          child: Semantics(
                            label: widget.vehicleFresh
                                ? st('অ্যাম্বুলেন্স', 'Ambulance')
                                : st(
                                    'অ্যাম্বুলেন্সের শেষ জানা অবস্থান',
                                    'Last known ambulance position',
                                  ),
                            child: Transform.rotate(
                              angle: heading ?? 0,
                              child: RepaintBoundary(
                                child: CustomPaint(
                                  painter: AmbulanceMarkerPainter(
                                    lights,
                                    live: widget.vehicleFresh,
                                    still: still,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
        const Positioned(
          left: 0,
          right: 0,
          bottom: -1,
          height: 23,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
              boxShadow: [
                BoxShadow(
                  color: Color(0x2e132d60),
                  blurRadius: 14,
                  offset: Offset(0, -5),
                ),
              ],
            ),
          ),
        ),
        Positioned(
          left: 8,
          top: 6,
          child: Material(
            color: Colors.white.withValues(alpha: .92),
            borderRadius: BorderRadius.circular(6),
            child: InkWell(
              onTap: credit.contains('OpenStreetMap')
                  ? () => launchUrl(
                      Uri.https('www.openstreetmap.org', '/copyright'),
                    )
                  : null,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                child: Text(
                  tiles == null
                      ? st(
                          'রাস্তার মানচিত্র পাওয়া যাচ্ছে না',
                          'Street map unavailable',
                        )
                      : credit,
                  textScaler: TextScaler.noScaling,
                  style: const TextStyle(fontSize: 12, color: sosInk),
                ),
              ),
            ),
          ),
        ),
        Positioned(
          right: 10,
          bottom: 32,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              if (tileFailed)
                _MapButton(
                  icon: Icons.refresh,
                  label: st('মানচিত্র আবার আনুন', 'Reload map'),
                  onTap: () => setState(() {
                    tileFailed = false;
                    tileVersion++;
                  }),
                ),
              if (vehicle != null && !follow)
                _MapButton(
                  icon: Icons.near_me,
                  label: st('অ্যাম্বুলেন্স দেখুন', 'Show ambulance'),
                  onTap: () {
                    setState(() => follow = true);
                    _followVehicle();
                  },
                )
              else if (vehicle == null && widget.onLocate != null)
                _MapButton(
                  icon: Icons.my_location,
                  label: st('আমার অবস্থান', 'My location'),
                  onTap: widget.locating ? null : widget.onLocate,
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _MapButton extends StatelessWidget {
  const _MapButton({required this.icon, required this.label, this.onTap});
  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: Material(
      color: Colors.white,
      elevation: 3,
      borderRadius: BorderRadius.circular(26),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 50),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, color: sosBlue, size: 24),
                const SizedBox(width: 8),
                Text(
                  label,
                  style: const TextStyle(
                    color: sosInk,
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

/// Top view of an ambulance pointing north, with alternating roof lights.
/// A position that is no longer live is drawn grey with its lights off.
class AmbulanceMarkerPainter extends CustomPainter {
  AmbulanceMarkerPainter(this.lights, {required this.live, this.still = false})
    : super(repaint: lights);
  final Animation<double> lights;
  final bool live, still;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 76, size.height / 76);
    void box(double x, double y, double w, double h, double r, Color color) =>
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(x, y, w, h),
            Radius.circular(r),
          ),
          Paint()..color = color,
        );
    const red = Color(0xffff1f2d), blue = Color(0xff1769ff);
    const off = Color(0xff8b93a5), tyre = Color(0xff1c2233);
    // One smooth pulse per half cycle: red on the left, then blue on the right.
    final wave = math.sin(lights.value * 2 * math.pi);
    final left = still ? .7 : math.max(0.0, wave);
    final right = still ? .7 : math.max(0.0, -wave);
    void glow(double x, Color color, double power) {
      final area = Rect.fromCircle(center: Offset(x, 30), radius: 26);
      canvas.drawCircle(
        area.center,
        26,
        Paint()
          ..shader = RadialGradient(
            colors: [
              color.withValues(alpha: .7 * power),
              color.withValues(alpha: 0),
            ],
          ).createShader(area),
      );
    }

    if (live) {
      glow(26, red, left);
      glow(50, blue, right);
    }
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(23, 9, 30, 60),
        const Radius.circular(9),
      ),
      Paint()
        ..color = const Color(0x66000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
    );
    for (final y in [17.0, 53.0]) {
      box(21, y, 4, 9, 2, tyre);
      box(51, y, 4, 9, 2, tyre);
    }
    final trim = live ? sosRed : off;
    box(23, 8, 30, 60, 8, live ? sosInk : const Color(0xff5c6475));
    box(24.5, 9.5, 27, 57, 7, live ? Colors.white : const Color(0xffd5d9e2));
    box(27, 15, 22, 9, 3, const Color(0xff26324f));
    box(24.5, 35, 2.5, 27, 0, trim);
    box(49, 35, 2.5, 27, 0, trim);
    box(27, 27, 22, 6, 2, tyre);
    final redLamp = Color.lerp(const Color(0xff741018), red, left)!;
    final blueLamp = Color.lerp(const Color(0xff0d2f75), blue, right)!;
    box(28, 28, 9.5, 4, 1.5, live ? redLamp : off);
    box(38.5, 28, 9.5, 4, 1.5, live ? blueLamp : off);
    box(35.5, 41, 5, 17, 1, trim);
    box(29.5, 47, 17, 5, 1, trim);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant AmbulanceMarkerPainter old) =>
      old.live != live || old.still != still || old.lights != lights;
}
