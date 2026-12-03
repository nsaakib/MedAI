// Standalone Med.AI ambulance SIMULATION screen.
// Uses only Flutter SDK (no pubspec dependencies). Not a real emergency service.
import 'dart:async';

import '../models.dart';
import '../services/api.dart';
import 'package:flutter/material.dart';

class AmbulanceDemoScreen extends StatefulWidget {
  const AmbulanceDemoScreen({super.key});
  // For phone + USB: adb reverse tcp:18020 tcp:8020

  @override
  State<AmbulanceDemoScreen> createState() => _AmbulanceDemoScreenState();
}

class _AmbulanceDemoScreenState extends State<AmbulanceDemoScreen> {
  final _pickupLat = TextEditingController(text: '23.8100');
  final _pickupLng = TextEditingController(text: '90.4120');
  final _destLat = TextEditingController(text: '23.8050');
  final _destLng = TextEditingController(text: '90.3970');
  final _patient = TextEditingController(text: 'Demo patient');
  Api? _apiClient;
  Timer? _poll;
  String _type = 'basic';
  String _message = 'Only simulated ambulances. For actual emergencies in Bangladesh, call 999.';
  bool _busy = false;
  Map<String, dynamic>? _request;
  List<dynamic> _fleet = [];
  List<dynamic> _allRequests = [];
  int _tab = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_apiClient != null) return;
    _apiClient = Scope.of(context).api;
    _refresh();
    _poll = Timer.periodic(const Duration(seconds: 3), (_) {
      if (!_busy) _refresh(silent: true);
    });
  }

  @override
  void dispose() {
    _poll?.cancel();

    for (final c in [_pickupLat, _pickupLng, _destLat, _destLng, _patient]) { c.dispose(); }
    super.dispose();
  }

  Future<dynamic> _api(String path, {String method = 'GET', dynamic body}) async {
    return _apiClient!.request(method, '/ambulance-simulation$path', body);
  }

  Future<void> _refresh({bool silent = false}) async {
    try {
      final fleet = await _api('/demo/fleet') as List;
      final requests = await _api('/demo/requests') as List;
      Map<String, dynamic>? active;
      if (_request != null) {
        active = await _api('/demo/requests/${_request!['id']}') as Map<String, dynamic>;
      }
      if (!mounted) return;
      setState(() {
        _fleet = fleet;
        _allRequests = requests;
        if (active != null) _request = active;
        if (!silent) _message = 'Simulator connected. No real dispatch occurs.';
      });
    } catch (e) {
      if (mounted && !silent) setState(() => _message = 'Connection error: $e');
    }
  }

  Future<void> _action(String path, {dynamic body, bool newRequest = false}) async {
    if (_busy) return;
    setState(() { _busy = true; _message = 'Processing demo action…'; });
    try {
      final result = await _api(path, method: 'POST', body: body);
      if (!mounted) return;
      if (result is Map && result.containsKey('id')) {
        setState(() => _request = Map<String, dynamic>.from(result));
      }
      await _refresh(silent: true);
      if (mounted) setState(() => _message = newRequest ? 'Simulated request created; switch to Driver / Operator to accept.' : 'Simulation updated.');
    } catch (e) {
      if (mounted) setState(() => _message = 'Action failed: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _submit() {
    final numbers = [_pickupLat, _pickupLng, _destLat, _destLng].map((x) => double.tryParse(x.text.trim())).toList();
    if (numbers.any((x) => x == null) || numbers[0]!.abs() > 90 || numbers[2]!.abs() > 90 || numbers[1]!.abs() > 180 || numbers[3]!.abs() > 180) {
      setState(() => _message = 'Enter valid latitude and longitude coordinates.');
      return;
    }
    _action('/demo/requests', newRequest: true, body: {
      'pickup': {'lat':numbers[0], 'lng':numbers[1]},
      'destination': {'lat':numbers[2], 'lng':numbers[3]},
      'patient_label': _patient.text.trim(), 'vehicle_type':_type,
    });
  }

  Widget _field(TextEditingController controller, String label) => Expanded(
    child: TextField(controller: controller, keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
      decoration: InputDecoration(labelText: label, border: const OutlineInputBorder(), isDense: true)),
  );

  Widget _button(String text, VoidCallback action, {bool destructive = false}) =>
      Padding(padding: const EdgeInsets.only(right: 8, top: 8),
        child: OutlinedButton(onPressed: _busy ? null : action,
          style: OutlinedButton.styleFrom(foregroundColor: destructive ? Colors.red : const Color(0xff1b4eaa)), child: Text(text)));

  Widget _patientTab() {
    final r = _request;
    return ListView(padding: const EdgeInsets.all(16), children: [
      const Text('Emergency Ambulance — SIMULATION', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 19)),
      const SizedBox(height: 10),
      const Text('Demonstration only. No ambulance is contacted. For a real emergency in Bangladesh, call 999.',
        style: TextStyle(color: Colors.red, fontWeight: FontWeight.w600)),
      const SizedBox(height: 14),
      TextField(controller: _patient, maxLength: 80, decoration: const InputDecoration(labelText:'Test patient label', border: OutlineInputBorder())),
      const Text('Pickup coordinates'), const SizedBox(height: 6),
      Row(children: [_field(_pickupLat, 'Latitude'), const SizedBox(width: 8), _field(_pickupLng, 'Longitude')]),
      const SizedBox(height: 14),
      const Text('Destination coordinates'), const SizedBox(height: 6),
      Row(children: [_field(_destLat, 'Latitude'), const SizedBox(width: 8), _field(_destLng, 'Longitude')]),
      DropdownButton<String>(value: _type, isExpanded: true, items: const [
        DropdownMenuItem(value: 'basic', child: Text('Basic ambulance')),
        DropdownMenuItem(value: 'icu', child: Text('ICU ambulance')),
      ], onChanged:(v) => setState(() => _type = v ?? 'basic')),
      FilledButton(onPressed: _busy ? null : _submit, child: const Text('Request simulated ambulance')),
      const SizedBox(height: 14),
      Text('Available vehicles: ${_fleet.where((v) => v['available'] == true).length}', style: const TextStyle(fontWeight: FontWeight.w600)),
      const SizedBox(height: 8),
      SizedBox(height: 200, child: CustomPaint(painter: _FleetPainter(_fleet, r), child: const Align(alignment: Alignment.bottomCenter,
        child: Text('Schematic location view (not a street map)', style: TextStyle(fontSize: 11, color: Colors.black54))))),
      const SizedBox(height: 12),
      if (r != null) ...[
        Text('Request ${r['id']} • ${r['status']}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        Text('Simulated vehicle: ${r['vehicle_id'] ?? 'none'}'),
        Wrap(children: [
          if (!['completed','cancelled','declined'].contains(r['status']))
            _button('Cancel demo request', () => _action('/demo/requests/${r['id']}/cancel'), destructive: true),
          _button('Refresh', () => _refresh()),
        ]),
        ...((r['events'] as List?) ?? []).reversed.take(6).map((x) => Padding(padding: const EdgeInsets.symmetric(vertical: 3), child: Text('• $x', style: const TextStyle(fontSize: 12)))),
      ],
    ]);
  }

  Widget _operatorTab() => ListView(padding: const EdgeInsets.all(16), children: [
    const Text('Simulated Driver / Operator', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 19)),
    const Text('These controls simulate actions; no real ambulance provider is connected.', style: TextStyle(color: Colors.red)),
    _button('Refresh all requests', () => _refresh()),
    for (final item in _allRequests) _requestCard(Map<String, dynamic>.from(item)),
  ]);

  Widget _requestCard(Map<String, dynamic> item) {
    final id = item['id'] as String;
    final status = item['status'] as String;
    return Card(margin: const EdgeInsets.symmetric(vertical: 8), child: Padding(padding: const EdgeInsets.all(12), child: Column(
      crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Request $id', style: const TextStyle(fontWeight: FontWeight.bold)),
        Text('Vehicle ${item['vehicle_id']} • $status • ${item['vehicle_type']}'),
        Wrap(children: [
          if (status == 'offered') ...[
            _button('Driver accepts', () => _action('/demo/requests/$id/accept')),
            _button('Driver declines', () => _action('/demo/requests/$id/decline'), destructive: true),
          ],
          if (['assigned','en_route','arrived','in_trip'].contains(status))
            _button('Advance simulation', () => _action('/demo/requests/$id/advance')),
          _button('View on patient tab', () { setState(() { _request = item; _tab = 0; }); _refresh(silent: true); }),
        ]),
      ],
    )));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Med.AI Ambulance Demo'), backgroundColor: const Color(0xffedf3ff)),
    body: Column(children: [
      MaterialBanner(content: Text(_message, style: const TextStyle(fontSize: 12)), actions: [
        TextButton(onPressed: () => _refresh(), child: const Text('CHECK')),
      ]),
      Expanded(child: _tab == 0 ? _patientTab() : _operatorTab()),
    ]),
    bottomNavigationBar: NavigationBar(selectedIndex: _tab, onDestinationSelected: (i) => setState(() => _tab = i), destinations: const [
      NavigationDestination(icon: Icon(Icons.local_hospital_outlined), label: 'Patient'),
      NavigationDestination(icon: Icon(Icons.local_shipping_outlined), label: 'Driver / Operator'),
    ]),
  );
}

class _FleetPainter extends CustomPainter {
  _FleetPainter(this.fleet, this.request);
  final List<dynamic> fleet;
  final Map<String, dynamic>? request;
  @override
  void paint(Canvas canvas, Size size) {
    final bg = Paint()..color = const Color(0xffeef3fa);
    canvas.drawRRect(RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(12)), bg);
    final grid = Paint()..color = const Color(0xffd1dceb)..strokeWidth = 1;
    for (var x = 12.0; x < size.width; x += 28) { canvas.drawLine(Offset(x,0), Offset(x,size.height),grid); }
    for (var y = 12.0; y < size.height; y += 28) { canvas.drawLine(Offset(0,y), Offset(size.width,y),grid); }
    // Demo coordinates are anchored to an approximate Dhaka bounding box; not geographic routing.
    Offset map(double lat, double lng) => Offset(
      ((lng - 90.36)/0.12*size.width).clamp(8.0,size.width-8),
      ((23.86-lat)/0.12*size.height).clamp(8.0,size.height-8));
    for (final item in fleet) {
      final p = item['location'] as Map<String,dynamic>;
      final dot = map((p['lat'] as num).toDouble(), (p['lng'] as num).toDouble());
      canvas.drawCircle(dot, 6, Paint()..color = item['available'] == true ? Colors.blue : Colors.deepOrange);
    }
    if (request != null) {
      final pickup = request!['pickup'] as Map<String,dynamic>;
      final dest = request!['destination'] as Map<String,dynamic>;
      canvas.drawCircle(map((pickup['lat'] as num).toDouble(),(pickup['lng'] as num).toDouble()), 7, Paint()..color = Colors.green);
      canvas.drawCircle(map((dest['lat'] as num).toDouble(),(dest['lng'] as num).toDouble()), 7, Paint()..color = Colors.purple);
    }
  }
  @override
  bool shouldRepaint(covariant _FleetPainter old) => true;
}
