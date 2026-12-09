import '../localization.dart';

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../design.dart';
import '../motion.dart';
import '../models.dart';
import '../services/knowledge.dart';

String referenceDate(dynamic seconds) => seconds is int
    ? DateTime.fromMillisecondsSinceEpoch(
        seconds * 1000,
      ).toLocal().toString().split('.').first
    : 'Not available';

class KnowledgeLive extends StatefulWidget {
  const KnowledgeLive({super.key});
  @override
  State<KnowledgeLive> createState() => _KnowledgeLiveState();
}

class _KnowledgeLiveState extends State<KnowledgeLive> {
  Timer? expiryTimer;
  @override
  void initState() {
    super.initState();
    expiryTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
  }

  final input = TextEditingController();
  // True when results come from the downloaded copy.
  bool offline = false;
  String language = 'all';
  bool busy = false;
  String? error;
  String status = '';
  List<Map<String, dynamic>> results = [];
  @override
  void dispose() {
    expiryTimer?.cancel();
    input.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext c) {
    final s = Scope.of(c);
    final valid = ReferenceSearch.packFresh(s.knowledgePack, DateTime.now());
    const topics = [
      ('Diabetes', 'diabetes', Color(0xFFE5EFFF), Color(0xFFBFD8FF)),
      (
        'High blood pressure',
        'hypertension',
        Color(0xFFFFEED5),
        Color(0xFFFFD4B7),
      ),
      (
        'Food and nutrition',
        'nutrition diet',
        Color(0xFFD9F7EB),
        Color(0xFFAEEADD),
      ),
      ('Medicine rules', 'medicine dose', Color(0xFFEDE8FF), Color(0xFFD3C3FF)),
    ];
    return AppFrame(
      back: true,
      title: tr('Health information'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: input,
            maxLength: 300,
            textInputAction: TextInputAction.search,
            style: const TextStyle(fontSize: 18),
            decoration: InputDecoration(
              counterText: '',
              hintText: tr('Search'),
              filled: true,
              fillColor: const Color(0xFFF5F8FF),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 18,
                vertical: 18,
              ),
              prefixIcon: const Icon(Icons.search, size: 26, color: ink2),
              suffixIcon: busy
                  ? const Padding(
                      padding: EdgeInsets.all(14),
                      child: SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(strokeWidth: 2.5),
                      ),
                    )
                  : IconButton(
                      tooltip: tr('Search'),
                      onPressed: search,
                      icon: const Icon(Icons.arrow_forward, color: blue),
                    ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(29),
                borderSide: const BorderSide(
                  color: Color(0xFFCFDBFF),
                  width: 1.5,
                ),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(29),
                borderSide: const BorderSide(
                  color: Color(0xFFCFDBFF),
                  width: 1.5,
                ),
              ),
            ),
            onSubmitted: (_) => busy ? null : search(),
          ),
          gap(14),
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 2.6,
            children: [
              for (final (label, words, fill, edge) in topics)
                Material(
                  color: fill,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(18),
                    side: BorderSide(color: edge, width: 1.5),
                  ),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(18),
                    onTap: busy
                        ? null
                        : () {
                            input.text = words;
                            search();
                          },
                    child: Center(
                      child: Text(
                        tr(label),
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                          color: navy,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          gap(16),
          if (error != null) note(tr(error!), color: Colors.orange),
          if (results.isNotEmpty) ...[
            Text(
              tr('Checked information'),
              style: const TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.w700,
                color: navy,
              ),
            ),
            gap(10),
          ] else if (status.isNotEmpty && error == null)
            Text(tr(status), style: const TextStyle(fontSize: 15, color: ink2)),
          for (final hit in results)
            Container(
              margin: const EdgeInsets.only(bottom: 14),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: const Color(0xFFE6EDFF), width: 1.5),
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
                  Text(
                    tr(hit['citation']['title']),
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: navy,
                    ),
                  ),
                  gap(6),
                  SelectableText(
                    hit['excerpt'],
                    style: const TextStyle(
                      fontSize: 16,
                      height: 1.5,
                      color: navy,
                    ),
                  ),
                  gap(6),
                  Text(
                    tr(
                      'Source: {value}',
                    ).replaceAll('{value}', tr(hit['citation']['publisher'])),
                    style: const TextStyle(fontSize: 14, color: ink2),
                  ),
                  gap(10),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size.fromHeight(48),
                            shape: const StadiumBorder(),
                            side: const BorderSide(
                              color: Color(0xFFCFDBFF),
                              width: 1.5,
                            ),
                            foregroundColor: const Color(0xFF145AE0),
                          ),
                          onPressed: () => Navigator.push(
                            c,
                            MaterialPageRoute<void>(
                              builder: (_) => ReferenceDetail(
                                id: hit['reference_id'],
                                offline: offline,
                              ),
                            ),
                          ),
                          child: Text(
                            tr('Read all'),
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: FilledButton(
                          style: FilledButton.styleFrom(
                            minimumSize: const Size.fromHeight(48),
                            shape: const StadiumBorder(),
                            backgroundColor: const Color(0xFFF5F8FF),
                            foregroundColor: navy,
                          ),
                          onPressed: busy ? null : download,
                          child: Text(
                            tr(valid ? 'Saved offline' : 'Keep offline'),
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          gap(6),
          Text(
            tr(
              'Sources are approved by your configured care team. Retrieval does not verify clinical correctness, diagnose symptoms, or recommend treatment. Ask your care team when unsure.',
            ),
            style: const TextStyle(fontSize: 14, color: ink2),
          ),
        ],
      ),
    );
  }

  Future<void> search() async {
    final s = Scope.of(context);
    setState(() {
      busy = true;
      error = null;
      results = [];
    });
    try {
      if (ReferenceSearch.tokens(input.text).length > 20)
        throw StateError('Use up to 20 distinct search words.');
      if (offline) {
        if (!ReferenceSearch.packFresh(s.knowledgePack, DateTime.now()))
          throw StateError('Refresh your offline copy while connected.');
        final found = ReferenceSearch.offline(
          s.knowledgePack,
          input.text,
          language,
          DateTime.now(),
        );
        setState(() {
          results = found;
          status = found.isEmpty
              ? 'No matching source in the current offline copy.'
              : 'Exact passages from the downloaded copy.';
        });
      } else {
        final response = await s.api.request('POST', '/knowledge/search', {
          'query': input.text.trim(),
          'language': language,
          'limit': 5,
        });
        if (!mounted) return;
        setState(() {
          results = (response['results'] as List)
              .map((x) => Map<String, dynamic>.from(x))
              .toList();
          status = response['message'];
        });
      }
    } catch (e) {
      // Offline: use the downloaded copy if it is still current.
      if (!offline &&
          ReferenceSearch.packFresh(s.knowledgePack, DateTime.now())) {
        offline = true;
        if (mounted) setState(() => busy = false);
        return search();
      }
      if (mounted)
        setState(
          () => error = offline
              ? e.toString()
              : 'Could not search online. Check the connection, or keep a copy offline while connected.',
        );
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> download() async {
    final s = Scope.of(context);
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await s.downloadKnowledgePack();
      if (mounted)
        setState(() {
          results = [];
          status =
              'Saved ${(s.knowledgePack!['items'] as List).length} approved sources for offline reading.';
        });
    } catch (e) {
      if (mounted)
        setState(
          () => error = 'Download failed. No new offline copy was saved: $e',
        );
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }
}

class ReferenceDetail extends StatefulWidget {
  const ReferenceDetail({super.key, required this.id, required this.offline});
  final String id;
  final bool offline;
  @override
  State<ReferenceDetail> createState() => _ReferenceDetailState();
}

class _ReferenceDetailState extends State<ReferenceDetail> {
  Future<Map<String, dynamic>>? source;
  Timer? expiryTimer;
  @override
  void initState() {
    super.initState();
    expiryTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    expiryTimer?.cancel();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    source ??= load();
  }

  Future<Map<String, dynamic>> load() async {
    final s = Scope.of(context);
    if (!widget.offline)
      return Map<String, dynamic>.from(
        await s.api.request('GET', '/knowledge/${widget.id}'),
      );
    if (!ReferenceSearch.packFresh(s.knowledgePack, DateTime.now()))
      throw StateError('Offline copy expired. Connect and refresh.');
    final item = (s.knowledgePack!['items'] as List)
        .where((x) => x['id'] == widget.id)
        .firstOrNull;
    if (item == null ||
        item['review_due'] <= DateTime.now().millisecondsSinceEpoch ~/ 1000)
      throw StateError(
        'Reference is not available in the current offline copy.',
      );
    return Map<String, dynamic>.from(item);
  }

  @override
  Widget build(BuildContext c) => AppFrame(
    back: true,
    title: tr('Reference Details'),
    child: FutureBuilder<Map<String, dynamic>>(
      future: source,
      builder: (c, snapshot) {
        if (snapshot.hasError)
          return note(
            tr('This reference could not be opened: ${snapshot.error}'),
            color: Colors.orange,
          );
        if (!snapshot.hasData)
          return const Center(child: MedLoader(label: 'Loading…'));
        final d = snapshot.data!;
        if (widget.offline &&
            (!ReferenceSearch.packFresh(
                  Scope.of(c).knowledgePack,
                  DateTime.now(),
                ) ||
                d['review_due'] <=
                    DateTime.now().millisecondsSinceEpoch ~/ 1000))
          return note(
            tr(
              'This offline reference has expired. Connect and refresh the library.',
            ),
            color: Colors.orange,
          );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (widget.offline)
              note(
                tr(
                  'Downloaded copy. Current approval or withdrawal status cannot be confirmed offline.',
                ),
                color: Colors.orange,
              ),
            Text(
              tr(d['title']),
              style: const TextStyle(fontSize: 23, fontWeight: FontWeight.w700),
            ),
            gap(12),
            small(
              tr(
                'Publisher: ${d['publisher']}\nEdition: ${d['source_version']}\nLanguage: ${d['language']}\nAudience: ${d['audience']}\nJurisdiction: ${d['jurisdiction']}\nTeam approval: ${referenceDate(d['approved_at'])}\nReview due: ${referenceDate(d['review_due'])}',
              ),
            ),
            gap(18),
            if (d['content'] != null)
              SelectableText(
                d['content'],
                style: const TextStyle(fontSize: 13, height: 1.8),
              )
            else
              for (final p in d['passages'] as List)
                Padding(
                  padding: const EdgeInsets.only(bottom: 18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      small(tr(p['section'])),
                      gap(7),
                      SelectableText(
                        p['excerpt'],
                        style: const TextStyle(fontSize: 13, height: 1.8),
                      ),
                    ],
                  ),
                ),
            gap(15),
            ActionButton(
              tr('Open Original Source'),
              icon: Icons.open_in_new,
              onTap: () => open(c, d['source_url']),
            ),
            gap(15),
            small(tr('Source content SHA-256')),
            SelectableText(
              d['content_sha256'],
              style: const TextStyle(fontSize: 10, color: muted),
            ),
            gap(14),
            small(
              tr(
                'Approval status was checked when this source was opened, or at the displayed offline download time. Team review is not a diagnosis or an endorsement by the source publisher.',
              ),
            ),
          ],
        );
      },
    ),
  );
  Future<void> open(BuildContext c, String url) async {
    try {
      final uri = Uri.parse(url);
      if (uri.scheme != 'https') throw StateError('Invalid source URL');
      if (!await launchUrl(uri, mode: LaunchMode.externalApplication))
        throw StateError('No browser available');
    } catch (e) {
      if (c.mounted) message(c, tr('Could not open source'), tr(e.toString()));
    }
  }
}
