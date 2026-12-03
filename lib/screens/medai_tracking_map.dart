import '../localization.dart';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' show LatLng;
import 'package:url_launcher/url_launcher.dart';

class MedAiTrackingMap extends StatefulWidget {
  const MedAiTrackingMap({
    super.key,
    required this.pickup,
    this.destination,
    this.vehicle,
    this.route = const [],
    this.onLocate,
    this.tiles,
    this.credit,
    this.onPickupChanged,
    this.accuracy,
  });
  final LatLng? pickup, destination, vehicle;
  final List<LatLng> route;
  final VoidCallback? onLocate;
  final String? tiles, credit;
  final ValueChanged<LatLng>? onPickupChanged;
  final double? accuracy;

  @override
  State<MedAiTrackingMap> createState() => _MedAiTrackingMapState();
}

class _MedAiTrackingMapState extends State<MedAiTrackingMap> {
  final map = MapController();
  bool ready = false, follow = true, tileFailed = false;
  int tileVersion = 0;

  @override
  void didUpdateWidget(covariant MedAiTrackingMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.tiles != widget.tiles) tileFailed = false;
    if (oldWidget.pickup != widget.pickup ||
        oldWidget.destination != widget.destination ||
        (follow &&
            oldWidget.vehicle != widget.vehicle &&
            widget.vehicle != null)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !ready) return;
        if (widget.vehicle != null &&
            widget.pickup != null &&
            oldWidget.vehicle == null &&
            widget.vehicle != widget.pickup) {
          map.fitCamera(
            CameraFit.coordinates(
              coordinates: [widget.pickup!, widget.vehicle!, ...widget.route],
              padding: const EdgeInsets.all(42),
              maxZoom: 16,
            ),
          );
          return;
        }
        final point = oldWidget.destination != widget.destination
            ? widget.destination
            : widget.vehicle ?? widget.pickup;
        if (point != null) map.move(point, map.camera.zoom);
      });
    }
  }

  @override
  void dispose() {
    map.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pickup = widget.pickup, destination = widget.destination;
    final vehicle = widget.vehicle;
    final tiles = widget.tiles;
    return Stack(
      fit: StackFit.expand,
      children: [
        FlutterMap(
          mapController: map,
          options: MapOptions(
            initialCenter: vehicle ?? pickup ?? const LatLng(23.8103, 90.4125),
            initialZoom: pickup == null ? 12 : 15,
            onMapReady: () => ready = true,
            onTap: widget.onPickupChanged == null
                ? null
                : (_, point) => widget.onPickupChanged!(point),
            onPositionChanged: (_, gesture) {
              if (gesture && vehicle != null && follow)
                setState(() => follow = false);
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
                  if (!tileFailed) {
                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      if (mounted && widget.tiles == tiles && !tileFailed) {
                        setState(() => tileFailed = true);
                      }
                    });
                  }
                },
              ),
            if (widget.route.length > 1)
              PolylineLayer(
                polylines: [
                  Polyline(
                    points: widget.route,
                    strokeWidth: 5,
                    color: const Color(0xff2157c4),
                  ),
                ],
              ),
            if (pickup != null &&
                widget.accuracy != null &&
                widget.accuracy! > 0)
              CircleLayer(
                circles: [
                  CircleMarker(
                    point: pickup,
                    radius: widget.accuracy!.clamp(1, 2000).toDouble(),
                    useRadiusInMeter: true,
                    color: const Color(0x242357c4),
                    borderColor: const Color(0x802357c4),
                    borderStrokeWidth: 1,
                  ),
                ],
              ),
            MarkerLayer(
              markers: [
                if (pickup != null)
                  Marker(
                    point: pickup,
                    width: 38,
                    height: 38,
                    child: const Tooltip(
                      message: 'Pickup location',
                      child: Icon(
                        Icons.location_pin,
                        size: 36,
                        color: Color(0xff123670),
                      ),
                    ),
                  ),
                if (destination != null)
                  Marker(
                    point: destination,
                    width: 36,
                    height: 36,
                    child: const Tooltip(
                      message: 'Destination hospital',
                      child: Icon(
                        Icons.local_hospital,
                        size: 30,
                        color: Color(0xff6941c6),
                      ),
                    ),
                  ),
                if (vehicle != null)
                  Marker(
                    point: vehicle,
                    width: 40,
                    height: 40,
                    child: const Tooltip(
                      message: 'Ambulance last reported location',
                      child: Material(
                        color: Color(0xff1460c2),
                        shape: CircleBorder(),
                        child: Icon(
                          Icons.airport_shuttle,
                          color: Colors.white,
                          size: 25,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
        Positioned(
          top: 9,
          left: 9,
          right: 65,
          child: Align(
            alignment: Alignment.topLeft,
            child: Material(
              color: Colors.white.withValues(alpha: .94),
              borderRadius: BorderRadius.circular(8),
              child: InkWell(
                onTap:
                    tiles?.startsWith('https://tile.openstreetmap.org/') == true
                    ? () => launchUrl(
                        Uri.https('www.openstreetmap.org', '/copyright'),
                      )
                    : null,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  child: Text(
                    tr(
                      tiles == null
                          ? 'Street map unavailable'
                          : widget.credit ?? '',
                    ),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
              ),
            ),
          ),
        ),
        if (tileFailed)
          Positioned(
            top: 42,
            left: 9,
            child: FilledButton.tonalIcon(
              onPressed: () => setState(() {
                tileFailed = false;
                tileVersion++;
              }),
              icon: const Icon(Icons.refresh),
              label: Text(tr('Retry street tiles')),
            ),
          ),
        if (widget.onLocate != null || vehicle != null)
          Positioned(
            top: 10,
            right: 10,
            child: Material(
              color: Colors.white,
              shape: const CircleBorder(),
              elevation: 2,
              child: IconButton(
                tooltip: tr(
                  vehicle == null
                      ? 'Use my GPS location'
                      : 'Center on ambulance',
                ),
                icon: const Icon(Icons.my_location, color: Color(0xff176bff)),
                onPressed: vehicle == null
                    ? widget.onLocate
                    : () {
                        if (!ready) return;
                        setState(() => follow = true);
                        map.move(vehicle, map.camera.zoom);
                      },
              ),
            ),
          ),
      ],
    );
  }
}
