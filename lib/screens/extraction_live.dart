import '../localization.dart';

import 'package:flutter/material.dart';

import '../design.dart';
import '../models.dart';
import '../motion.dart';
import '../services/api.dart';
import 'documents_live.dart';

class ExtractionLive extends StatefulWidget {
  const ExtractionLive({super.key, required this.documentId});
  final String documentId;
  @override
  State<ExtractionLive> createState() => _ExtractionLiveState();
}

class _ExtractionLiveState extends State<ExtractionLive> {
  bool started = false, busy = true;
  String? error;
  String stage = 'Uploading prescription…';
  Map<String, dynamic>? result;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!started) {
      started = true;
      Future.microtask(extract);
    }
  }

  // Candidate index -> the user's answer to "Is it {name}?".
  final Map<int, bool> nameAnswer = {};

  Future<void> extract({bool allowCloud = false}) async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final s = Scope.of(context);
      final owner = s.userId, token = s.api.token;
      setState(() => stage = 'Uploading prescription…');
      await s.ensureDocumentUploaded(widget.documentId);
      if (!mounted) return;
      if (owner != s.userId || token != s.api.token) {
        throw ApiError(0, 'Your account changed. Open the prescription again.');
      }
      setState(() => stage = 'Reading your prescription…');
      final data = await s.api.request(
        'POST',
        '/documents/${widget.documentId}/extract',
        {'allow_cloud': allowCloud},
      );
      if (mounted && owner == s.userId && token == s.api.token) {
        setState(() {
          result = Map<String, dynamic>.from(data);
          nameAnswer.clear();
        });
      }
    } catch (e) {
      if (mounted)
        setState(
          () => error = e is ApiError
              ? e.message
              : e is StateError
              ? e.message.toString()
              : 'The prescription could not be processed. Check the connection and retry.',
        );
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  static const _fields = {
    'Strength': 'strength',
    'Dosage form': 'form',
    'Frequency': 'frequency',
    'Meal timing': 'meal',
    'Duration': 'duration',
    'Route': 'route',
    'Special instructions': 'instruction',
  };

  static const _checkKey = {
    'strength': 'strength',
    'form': 'form',
    'frequency': 'frequency',
    'meal': 'meal',
    'duration': 'duration',
  };

  Widget _consent(String provider) => Tile(
    color: blue.withAlpha(12),
    padding: 16,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Bubble(Icons.auto_awesome_outlined, size: 50),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                tr('Read this prescription with AI?'),
                style: const TextStyle(
                  fontSize: 21,
                  fontWeight: FontWeight.w800,
                  color: navy,
                ),
              ),
            ),
          ],
        ),
        gap(10),
        Text(
          tr(
            'To read it, your prescription photo is sent to {provider}, an outside AI service. The photo can show your name and other personal details. AI often misreads handwriting, so check every medicine against the photo.',
          ).replaceAll('{provider}', provider),
          style: const TextStyle(fontSize: 17, color: navy, height: 1.45),
        ),
        gap(14),
        ActionButton(
          'Yes, read it',
          icon: Icons.check,
          onTap: busy ? () {} : () => extract(allowCloud: true),
        ),
      ],
    ),
  );

  Widget _nameQuestion(int index, String suggested) {
    final answer = nameAnswer[index];
    if (answer == false) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF4D6),
        borderRadius: BorderRadius.circular(14),
      ),
      child: answer == true
          ? Row(
              children: [
                const Icon(Icons.check_circle, color: Colors.green),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    suggested,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      color: navy,
                    ),
                  ),
                ),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  tr('Is it {name}?').replaceAll('{name}', suggested),
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: navy,
                  ),
                ),
                gap(8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilledButton(
                      onPressed: () => setState(() => nameAnswer[index] = true),
                      child: Text(tr('Yes, use this name')),
                    ),
                    OutlinedButton(
                      onPressed: () =>
                          setState(() => nameAnswer[index] = false),
                      child: Text(tr('No, keep as written')),
                    ),
                  ],
                ),
              ],
            ),
    );
  }

  Widget _candidate(BuildContext c, int index, Map<String, dynamic> raw) {
    final suggested = '${raw['suggested_name'] ?? ''}';
    final check = {for (final f in raw['check'] as List? ?? []) '$f'};
    final candidate = {
      ...raw,
      if (suggested.isNotEmpty && nameAnswer[index] == true) 'name': suggested,
    };
    final name = candidate['name'].toString();
    final generic = '${raw['generic'] ?? ''}';
    final evidence = candidate['evidence'] as String? ?? '';
    // Already saved from this prescription: say so, so nobody saves it twice.
    final saved = Scope.of(c).medicines.any(
      (m) =>
          m.sourceDocumentId == widget.documentId &&
          m.name.trim().toLowerCase() == name.trim().toLowerCase(),
    );
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: border, width: 1.5),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0F2060FF),
            blurRadius: 14,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Bubble(Icons.medication_outlined, size: 50),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name.isEmpty ? tr('Unreadable name') : name,
                      style: const TextStyle(
                        fontSize: 21,
                        fontWeight: FontWeight.w800,
                        color: navy,
                      ),
                    ),
                    if (generic.isNotEmpty)
                      Text(
                        generic,
                        style: const TextStyle(fontSize: 15, color: ink2),
                      ),
                  ],
                ),
              ),
            ],
          ),
          if (suggested.isNotEmpty) _nameQuestion(index, suggested),
          if (suggested.isEmpty && check.contains('name'))
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                tr(
                  'Name not found in the medicine list. Check it against the photo.',
                ),
                style: const TextStyle(fontSize: 15, color: Color(0xFFB26A00)),
              ),
            ),
          gap(8),
          Align(
            alignment: Alignment.centerLeft,
            child: saved
                ? const Pill('Saved ✓', color: ok)
                : const Pill('Needs your review', color: Colors.orange),
          ),
          gap(10),
          for (final entry in _fields.entries)
            Container(
              margin: const EdgeInsets.symmetric(vertical: 3),
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
              decoration: check.contains(_checkKey[entry.value])
                  ? BoxDecoration(
                      color: const Color(0xFFFFF4D6),
                      borderRadius: BorderRadius.circular(10),
                    )
                  : null,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: 2,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          tr(entry.key),
                          style: const TextStyle(fontSize: 16, color: ink2),
                        ),
                        if (check.contains(_checkKey[entry.value]))
                          Text(
                            tr('Check this'),
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFFB26A00),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 3,
                    child: Builder(
                      builder: (_) {
                        final value = '${candidate[entry.value] ?? ''}';
                        return Text(
                          value.isEmpty ? tr('Not extracted') : value,
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: value.isEmpty
                                ? FontWeight.w500
                                : FontWeight.w700,
                            color: value.isEmpty ? ink2 : navy,
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          if (evidence.isNotEmpty) ...[
            gap(8),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: soft,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Text(
                tr('Source text: {value}').replaceAll('{value}', evidence),
                style: const TextStyle(fontSize: 15, color: navy, height: 1.4),
              ),
            ),
          ],
          gap(14),
          ActionButton(
            saved ? 'Saved. Edit again' : 'Review, edit and save medicine',
            icon: saved ? Icons.check_circle_outline : Icons.edit_outlined,
            onTap: () => go(
              c,
              'medicine',
              arguments: {
                ...candidate,
                'source_document_id': widget.documentId,
              },
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext c) => AppFrame(
    back: true,
    title: tr('Medicines found'),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          tr('Check each field against the original image before saving.'),
          style: const TextStyle(fontSize: 17, color: ink2, height: 1.4),
        ),
        gap(14),
        rowTile(
          Icons.image_outlined,
          tr('View Original Prescription'),
          tr('Compare names, strengths and instructions.'),
          () => Navigator.push(
            c,
            MaterialPageRoute(
              builder: (_) => DocumentViewer(id: widget.documentId),
            ),
          ),
        ),
        if (busy)
          Padding(
            padding: const EdgeInsets.all(25),
            child: Center(child: MedLoader(label: tr(stage))),
          ),
        if (error != null) ...[
          note(tr(error!)),
          SoftButton(
            'Retry extraction',
            icon: Icons.refresh,
            onTap: busy ? null : extract,
          ),
        ],
        if (result != null) ...[
          if (result!['status'] == 'consent_required')
            _consent('${result!['provider'] ?? 'AI'}'),
          if ((result!['candidates'] as List? ?? []).any(
            (x) => (x['check'] as List? ?? []).contains('frequency'),
          ))
            note(
              tr(
                'AI often gets how many times a day and how many days wrong. Check the yellow fields against the photo.',
              ),
            ),
          if (result!['status'] == 'not_configured')
            note(tr(result!['message']), color: blue),
          if (result!['status'] == 'no_readable_medicines')
            note(
              tr(
                'No readable medicines were returned. Use the image to enter details manually.',
              ),
            ),
          for (final (i, raw) in (result!['candidates'] as List? ?? []).indexed)
            _candidate(c, i, Map<String, dynamic>.from(raw)),
        ],
        gap(8),
        SoftButton(
          result?['status'] == 'consent_required'
              ? 'No, I will type it'
              : 'Enter manually',
          icon: Icons.edit_note,
          onTap: () => go(
            c,
            'medicine',
            arguments: {'source_document_id': widget.documentId},
          ),
        ),
        SoftButton(
          'Open medicine list',
          icon: Icons.list_alt,
          onTap: () => go(c, 'today'),
        ),
      ],
    ),
  );
}
