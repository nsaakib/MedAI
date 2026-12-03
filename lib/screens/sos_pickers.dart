import 'dart:async';

import 'package:flutter/material.dart';

import '../services/api.dart';
import 'sos_text.dart';

class _PickerFrame extends StatelessWidget {
  const _PickerFrame({required this.title, required this.children});
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
    child: FractionallySizedBox(
      heightFactor: .9,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                IconButton(
                  tooltip: st('বন্ধ করুন', 'Close'),
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close, size: 28, color: sosInk),
                ),
              ],
            ),
            ...children,
          ],
        ),
      ),
    ),
  );
}

class SosAddressPicker extends StatefulWidget {
  const SosAddressPicker({
    super.key,
    required this.initial,
    required this.api,
    required this.searchEnabled,
  });
  final String initial;
  final Api api;
  final bool searchEnabled;

  @override
  State<SosAddressPicker> createState() => _SosAddressPickerState();
}

class _SosAddressPickerState extends State<SosAddressPicker> {
  late final field = TextEditingController(text: widget.initial);
  List<Map> results = [];
  bool searching = false;
  String? error;

  Future<void> search() async {
    final query = field.text.trim();
    if (!widget.searchEnabled || searching || query.length < 3) return;
    setState(() {
      searching = true;
      results = [];
      error = null;
    });
    try {
      final data =
          await widget.api
                  .request('POST', '/sos/pickup/search', {'address': query})
                  .timeout(const Duration(seconds: 6))
              as List;
      if (mounted && query == field.text.trim()) {
        setState(() {
          results = data.cast<Map>();
          if (results.isEmpty) {
            error = st(
              'ঠিকানা পাওয়া যায়নি। অন্যভাবে লিখে দেখুন।',
              'No address found. Try other words.',
            );
          }
        });
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => error = st(
            'এখন ঠিকানা খোঁজা যাচ্ছে না। ম্যাপে জায়গা দেখান।',
            'Address search is unavailable. Use the map instead.',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => searching = false);
    }
  }

  @override
  void dispose() {
    field.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _PickerFrame(
    title: st('রোগী কোথায় আছেন?', 'Where is the patient?'),
    children: [
      TextField(
        controller: field,
        maxLength: 220,
        textInputAction: TextInputAction.search,
        onChanged: (_) => setState(() {
          results = [];
          error = null;
        }),
        onSubmitted: (_) => search(),
        decoration: InputDecoration(
          labelText: st(
            'বাড়ি, রাস্তা বা পরিচিত জায়গা',
            'House, road or landmark',
          ),
          hintText: st(
            'যেমন: বড় মসজিদের পাশে, নীল গেটের বাড়ি',
            'e.g. beside the big mosque, house with a blue gate',
          ),
        ),
      ),
      if (widget.searchEnabled)
        FilledButton.icon(
          onPressed: searching || field.text.trim().length < 3 ? null : search,
          icon: const Icon(Icons.search),
          label: Text(st('ঠিকানা খুঁজুন', 'Search address')),
        )
      else
        Text(
          st(
            'চালক যেন সহজে চিনতে পারেন, এমন ঠিকানা বা জায়গা লিখুন। ম্যাপের পিনটিও ঠিক জায়গায় রাখুন।',
            'Write an address or landmark the driver can recognise. Keep the map pin on the right place too.',
          ),
        ),
      if (searching) const LinearProgressIndicator(),
      if (error != null) Text(error!),
      Expanded(
        child: ListView(
          children: [
            for (final match in results)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.place_outlined),
                title: Text(match['address'].toString()),
                onTap: () =>
                    Navigator.pop(context, Map<String, dynamic>.from(match)),
              ),
          ],
        ),
      ),
      OutlinedButton(
        onPressed: () => Navigator.pop(context, {'address': field.text.trim()}),
        child: Text(
          st('এই তথ্য যোগ করুন', 'Add this note to the map location'),
        ),
      ),
    ],
  );
}

class SosHospitalPicker extends StatefulWidget {
  const SosHospitalPicker({super.key, required this.api, this.initial});
  final Api api;
  final String? initial;

  @override
  State<SosHospitalPicker> createState() => _SosHospitalPickerState();
}

class _SosHospitalPickerState extends State<SosHospitalPicker> {
  late final name = TextEditingController(text: widget.initial);
  Timer? debounce;
  List<Map> results = [];
  bool loading = true, failed = false;
  int revision = 0;

  @override
  void initState() {
    super.initState();
    unawaited(load(++revision));
  }

  Future<void> load(int version) async {
    final q = Uri.encodeQueryComponent(name.text.trim());
    try {
      final response =
          await widget.api
                  .request('GET', '/sos/destinations?q=$q')
                  .timeout(const Duration(seconds: 5))
              as List;
      if (mounted && version == revision) {
        setState(() => results = response.cast<Map>());
      }
    } catch (_) {
      if (mounted && version == revision) setState(() => failed = true);
    } finally {
      if (mounted && version == revision) setState(() => loading = false);
    }
  }

  void search() {
    debounce?.cancel();
    final version = ++revision;
    setState(() {
      loading = true;
      failed = false;
      results = [];
    });
    debounce = Timer(const Duration(milliseconds: 300), () => load(version));
  }

  @override
  void dispose() {
    debounce?.cancel();
    name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _PickerFrame(
    title: st('কোন হাসপাতালে যাবেন?', 'Which hospital?'),
    children: [
      TextField(
        controller: name,
        maxLength: 220,
        onChanged: (_) => search(),
        decoration: InputDecoration(
          labelText: st('হাসপাতালের নাম', 'Hospital name'),
        ),
      ),
      if (loading) const LinearProgressIndicator(),
      if (failed)
        Text(
          st(
            'তালিকা পাওয়া যাচ্ছে না। নাম লিখে দিতে পারেন।',
            'The list is unavailable. You can type the name.',
          ),
        ),
      Expanded(
        child: ListView(
          children: [
            for (final hospital in results)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.local_hospital_outlined),
                title: Text(hospital['name'].toString()),
                subtitle: Text(hospital['address']?.toString() ?? ''),
                onTap: () => Navigator.pop(context, <String, dynamic>{
                  'name': hospital['name'],
                  if (hospital['id'] != null) 'hospital_id': hospital['id'],
                  if (hospital['address'] != null)
                    'address': hospital['address'],
                  'pin': {'lat': hospital['lat'], 'lng': hospital['lng']},
                }),
              ),
          ],
        ),
      ),
      FilledButton(
        onPressed: name.text.trim().isEmpty
            ? null
            : () => Navigator.pop(context, <String, dynamic>{
                'name': name.text.trim(),
              }),
        child: Text(st('এই নাম ব্যবহার করুন', 'Use this name')),
      ),
      TextButton(
        onPressed: () => Navigator.pop(context, <String, dynamic>{}),
        child: Text(st('হাসপাতাল ঠিক করিনি', 'No hospital chosen')),
      ),
    ],
  );
}
