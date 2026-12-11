import 'report_evidence.dart';
import '../localization.dart';

import 'package:flutter/material.dart';

import '../design.dart';
import '../models.dart';
import 'documents_live.dart';
import '../widgets/answer_text.dart';

class ReportChat extends StatefulWidget {
  const ReportChat({super.key, this.documentId});
  final String? documentId;
  @override
  State<ReportChat> createState() => _ReportChatState();
}

class _ReportChatState extends State<ReportChat> {
  final input = TextEditingController();
  final scroll = ScrollController();
  String language = 'auto';
  List<Map<String, dynamic>> turns = [];
  bool loading = true, sending = false, consent = false, configured = false;
  String? error, pendingId, pendingQuestion;
  bool started = false;
  String? activeAccount;
  // Values Med.ai read from this report (from /statistics), shown on top.
  List<Map<String, dynamic>> values = [];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final account = Scope.of(context).userId;
    if (!started || activeAccount != account) {
      started = true;
      activeAccount = account;
      turns = [];
      consent = false;
      configured = false;
      loading = true;
      input.clear();
      pendingId = null;
      pendingQuestion = null;
      error = null;
      values = [];
      load();
      loadValues();
    }
  }

  Future<void> loadValues() async {
    final id = widget.documentId;
    if (id == null) return;
    final state = Scope.of(context);
    try {
      final data = await state.api.request('GET', '/statistics');
      final reports = data is Map ? data['reports'] : null;
      if (!mounted || reports is! List) return;
      for (final r in reports.whereType<Map>()) {
        if (r['document_id'] != id) continue;
        setState(
          () => values = (r['extracted'] as List? ?? const [])
              .whereType<Map>()
              .map((v) => Map<String, dynamic>.from(v))
              .where((v) => v['value'] != null)
              .toList(),
        );
      }
    } catch (_) {
      // The card still shows the title and the link to the original.
    }
  }

  @override
  void dispose() {
    input.dispose();
    scroll.dispose();
    super.dispose();
  }

  Future<void> load() async {
    final state = Scope.of(context);
    final account = state.userId;
    try {
      final data = await state.api.request('GET', '/report-chat');
      if (!mounted || state.userId != account) return;
      setState(() {
        configured = data['configured'] == true;
        turns = (data['turns'] as List)
            .map((t) => Map<String, dynamic>.from(t as Map))
            .toList();
        error = null;
      });
    } catch (e) {
      if (mounted && state.userId == account)
        setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> send() async {
    final question = input.text.trim();
    if (question.isEmpty || sending) return;
    if (!consent && !await allowSharing()) return;
    if (!mounted) return;
    final state = Scope.of(context);
    final account = state.userId;
    if (pendingQuestion != question) {
      pendingQuestion = question;
      pendingId = identifier();
    }
    setState(() {
      sending = true;
      error = null;
    });
    try {
      final result = await state.api.request('POST', '/report-chat', {
        'question': question,
        'request_id': pendingId,
        'consent': consent,
        'language': language,
        'document_ids': widget.documentId == null
            ? <String>[]
            : [widget.documentId!],
      });
      if (!mounted || state.userId != account) return;
      setState(() {
        if (!turns.any((t) => t['request_id'] == result['request_id'])) {
          turns.add(Map<String, dynamic>.from(result as Map));
        }
        input.clear();
        pendingId = null;
        pendingQuestion = null;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && scroll.hasClients)
          scroll.animateTo(
            0,
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeOut,
          );
      });
    } catch (e) {
      if (mounted && state.userId == account)
        setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => sending = false);
    }
  }

  Future<void> clear() async {
    final accepted = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(tr('Clear chat history?')),
        content: Text(
          tr(
            'This deletes your saved conversation from Med.ai. Your reports are kept.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: Text(tr('Cancel')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            child: Text(tr('Clear')),
          ),
        ],
      ),
    );
    if (!mounted || accepted != true) return;
    final state = Scope.of(context);
    final account = state.userId;
    setState(() => sending = true);
    try {
      await state.api.request('DELETE', '/report-chat');
      if (mounted && state.userId == account)
        setState(() {
          turns.clear();
          pendingId = null;
          pendingQuestion = null;
        });
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => sending = false);
    }
  }

  Future<bool> allowSharing() async {
    final accepted = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(tr('Use report-aware AI?')),
        content: SingleChildScrollView(
          child: Text(
            tr(
              'For report analysis, relevant report text and your question are sent to the configured AI provider. If text is missing, the report image may be read by Groq. With Ollama, processing stays on your server. Verify results against the original.',
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: Text(tr('Cancel')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            child: Text(tr('Allow and send')),
          ),
        ],
      ),
    );
    if (!mounted) return false;
    setState(() => consent = accepted == true);
    return consent;
  }

  Widget bubble(String text, {required bool user}) => Align(
    alignment: user ? Alignment.centerRight : Alignment.centerLeft,
    child: Container(
      margin: EdgeInsets.only(top: 6, bottom: 6, left: user ? 48 : 0),
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
      decoration: BoxDecoration(
        gradient: user
            ? const LinearGradient(colors: [purple, Color(0xFF1F7BFF)])
            : null,
        color: user ? null : soft,
        borderRadius: BorderRadius.circular(22),
        border: user ? null : Border.all(color: border, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (user)
            Text(
              tr(text),
              style: const TextStyle(
                fontSize: 17,
                height: 1.5,
                color: Colors.white,
              ),
            )
          else
            AnswerText(text, fontSize: 17),
          if (!user) ...[
            const SizedBox(height: 6),
            Text(
              tr(
                "AI can make mistakes · not a replacement for a doctor's advice",
              ),
              style: const TextStyle(fontSize: 13, color: ink2),
            ),
          ],
        ],
      ),
    ),
  );

  Widget reportCard(BuildContext context) {
    final d = Scope.of(
      context,
    ).documents.where((d) => d['id'] == widget.documentId).firstOrNull;
    if (d == null) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: const Color(0xFFE5EFFF),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: const Color(0xFFBFD8FF), width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            tr(reportTitle(d)),
            style: const TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: navy,
            ),
          ),
          Text(
            '${tr('Lab report')} · ${reportDay(d)}',
            style: const TextStyle(fontSize: 15, color: ink2),
          ),
          for (final v in values.take(6))
            Container(
              margin: const EdgeInsets.only(top: 10),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      tr('${v['name']}'),
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: navy,
                      ),
                    ),
                  ),
                  Text(
                    '${v['value']} ${v['unit'] ?? ''}'.trim(),
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: navy,
                    ),
                  ),
                ],
              ),
            ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              style: TextButton.styleFrom(padding: EdgeInsets.zero),
              onPressed: () => Navigator.of(context).push<void>(
                MaterialPageRoute(
                  builder: (_) =>
                      DocumentViewer(id: widget.documentId!, tab: 1),
                ),
              ),
              child: Text(
                tr('See the original writing of the report'),
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  decoration: TextDecoration.underline,
                  color: Color(0xFF145AE0),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget questions() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      for (final (q, fill, edge) in const [
        ('What should I ask my doctor?', Color(0xFFEDE8FF), Color(0xFFD3C3FF)),
        (
          'Compare with my earlier report',
          Color(0xFFE5EFFF),
          Color(0xFFBFD8FF),
        ),
        ('Is this bad?', Color(0xFFD9F7EB), Color(0xFFAEEADD)),
      ])
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Material(
            color: fill,
            shape: StadiumBorder(side: BorderSide(color: edge, width: 1.5)),
            child: InkWell(
              customBorder: const StadiumBorder(),
              onTap: () {
                input.text = tr(q);
                input.selection = TextSelection.collapsed(
                  offset: input.text.length,
                );
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 14,
                ),
                child: Text(
                  tr(q),
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: navy,
                  ),
                ),
              ),
            ),
          ),
        ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final typing = MediaQuery.viewInsetsOf(context).bottom > 0;
    final showQuestions = !sending && configured && !typing;
    // Reversed list: [questions?] newest turn … oldest turn, intro, card.
    final lead = showQuestions ? 1 : 0;
    return Scaffold(
      backgroundColor: Colors.white,
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: SafeArea(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 8, 14, 6),
                  child: Row(
                    children: [
                      Tooltip(
                        message: tr('Back'),
                        child: Material(
                          color: Colors.white,
                          shape: const CircleBorder(
                            side: BorderSide(color: border, width: 1.5),
                          ),
                          child: InkWell(
                            customBorder: const CircleBorder(),
                            onTap: () => Navigator.maybePop(context),
                            child: const SizedBox(
                              width: 48,
                              height: 48,
                              child: Icon(
                                Icons.chevron_left,
                                color: navy,
                                size: 30,
                              ),
                            ),
                          ),
                        ),
                      ),
                      Expanded(
                        child: Text(
                          tr('Questions about the report'),
                          textAlign: TextAlign.center,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                            color: navy,
                          ),
                        ),
                      ),
                      const LanguageSwitch(),
                    ],
                  ),
                ),
                if (loading || sending) const LinearProgressIndicator(),
                Expanded(
                  child: SelectionArea(
                    child: ListView.builder(
                      key: const ValueKey('chat-messages'),
                      controller: scroll,
                      reverse: true,
                      keyboardDismissBehavior:
                          ScrollViewKeyboardDismissBehavior.onDrag,
                      padding: const EdgeInsets.all(16),
                      itemCount: turns.length + 1 + lead,
                      itemBuilder: (context, index) {
                        if (showQuestions && index == 0) return questions();
                        index -= lead;
                        if (index == turns.length)
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (widget.documentId != null)
                                reportCard(context),
                              Text(
                                tr(
                                  widget.documentId == null
                                      ? 'Ask about your saved reports. AI can make mistakes; verify values against the original.'
                                      : 'Ask about this report. AI can make mistakes; verify values against the original.',
                                ),
                                style: const TextStyle(
                                  fontSize: 14,
                                  color: ink2,
                                ),
                              ),
                              if (turns.isNotEmpty)
                                Align(
                                  alignment: Alignment.centerLeft,
                                  child: TextButton.icon(
                                    style: TextButton.styleFrom(
                                      padding: EdgeInsets.zero,
                                    ),
                                    onPressed: sending || loading
                                        ? null
                                        : clear,
                                    icon: const Icon(
                                      Icons.delete_outline,
                                      size: 18,
                                    ),
                                    label: Text(tr('Clear chat history')),
                                  ),
                                ),
                              const SizedBox(height: 6),
                            ],
                          );
                        final turn = turns[turns.length - 1 - index];
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            bubble(turn['question'] as String, user: true),
                            bubble(turn['answer'] as String, user: false),
                            ReportEvidence(
                              sources:
                                  (turn['report_details'] as List? ?? const [])
                                      .whereType<Map>()
                                      .map((s) => Map<String, dynamic>.from(s))
                                      .toList(),
                              onOpen: (id) => Navigator.of(context).push<void>(
                                MaterialPageRoute(
                                  builder: (_) => DocumentViewer(id: id),
                                ),
                              ),
                            ),
                            for (final raw in (turn['sources'] as List? ?? []))
                              Align(
                                alignment: Alignment.centerLeft,
                                child: TextButton(
                                  onPressed: () =>
                                      Navigator.of(context).push<void>(
                                        MaterialPageRoute(
                                          builder: (_) => DocumentViewer(
                                            id: raw['document_id'] as String,
                                            tab: 1,
                                          ),
                                        ),
                                      ),
                                  child: Text(
                                    tr('Source: {value}').replaceAll(
                                      '{value}',
                                      tr(
                                        '[${raw['label']}] ${raw['title']} · ${raw['date'] ?? 'Date not identified'}',
                                      ),
                                    ),
                                    style: const TextStyle(fontSize: 14),
                                  ),
                                ),
                              ),
                            const SizedBox(height: 8),
                          ],
                        );
                      },
                    ),
                  ),
                ),
                if (error != null)
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 90),
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Text(
                        tr(error!),
                        style: const TextStyle(color: Colors.deepOrange),
                      ),
                    ),
                  ),
                if (!loading && !configured)
                  TextButton(
                    onPressed: load,
                    child: Text(tr('AI setup needed · Check connection')),
                  ),
                Container(
                  key: const ValueKey('chat-composer'),
                  padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
                  decoration: const BoxDecoration(
                    border: Border(top: BorderSide(color: border, width: 1.5)),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(
                        child: TextField(
                          controller: input,
                          enabled: !sending,
                          minLines: 1,
                          maxLines: 4,
                          maxLength: 2000,
                          style: const TextStyle(fontSize: 17),
                          decoration: InputDecoration(
                            hintText: tr('Your question'),
                            counterText: '',
                            filled: true,
                            fillColor: soft,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 18,
                              vertical: 16,
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(30),
                              borderSide: const BorderSide(
                                color: Color(0xFFCFDBFF),
                                width: 1.5,
                              ),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(30),
                              borderSide: const BorderSide(
                                color: Color(0xFFCFDBFF),
                                width: 1.5,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Tooltip(
                        message: tr('Send message'),
                        child: Opacity(
                          opacity: loading || sending || !configured ? 0.5 : 1,
                          child: Material(
                            color: Colors.transparent,
                            child: Ink(
                              width: 58,
                              height: 58,
                              decoration: const BoxDecoration(
                                shape: BoxShape.circle,
                                gradient: LinearGradient(
                                  colors: [purple, Color(0xFF1F7BFF)],
                                ),
                              ),
                              child: InkWell(
                                customBorder: const CircleBorder(),
                                onTap: loading || sending || !configured
                                    ? null
                                    : send,
                                child: const Icon(
                                  Icons.send_rounded,
                                  color: Colors.white,
                                  size: 26,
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
      ),
    );
  }
}
