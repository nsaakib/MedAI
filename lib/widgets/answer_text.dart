import 'package:flutter/material.dart';

/// Turns the AI's Markdown-ish reply into tidy, large-text blocks.
///
/// Models often answer with `---` rules, `| table |` rows, `**bold**`, nested
/// bullets and trailing spaces. Shown raw, that reads as clutter. Here:
/// rules disappear, tables become one "Label: value" card per row, headings
/// get their own style, bullets and numbered lines are aligned, and inline
/// `**bold**` becomes real bold text.
sealed class AnswerBlock {
  const AnswerBlock();
}

class AnswerHeading extends AnswerBlock {
  const AnswerHeading(this.text);
  final String text;
}

class AnswerParagraph extends AnswerBlock {
  const AnswerParagraph(this.text);
  final String text;
}

class AnswerBullet extends AnswerBlock {
  const AnswerBullet(this.text, {this.marker = '•', this.depth = 0});
  final String text, marker;
  final int depth;
}

class AnswerTableRow extends AnswerBlock {
  const AnswerTableRow(this.title, this.cells);
  final String title;
  final List<(String, String)> cells;
}

final _rule = RegExp(r'^\s*([-*_=─━•·]\s*){3,}$');
final _heading = RegExp(r'^\s*#{1,6}\s+(.*)$');
final _wholeBold = RegExp(r'^\s*\*\*([^*]+?)\*\*\s*:?\s*$');
final _bullet = RegExp(r'^(\s*)[-*+•●▪◦]\s+(.*)$');
final _numbered = RegExp(r'^(\s*)([0-9০-৯]{1,3})[.)]\s+(.*)$');
final _tableSeparator = RegExp(r'^\s*\|?\s*:?-{2,}:?\s*(\|\s*:?-{2,}:?\s*)*\|?\s*$');

String _clean(String text) => text
    .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), ' ')
    .replaceAll(RegExp(r'^\s*>\s?'), '')
    .replaceAll('`', '')
    .replaceAllMapped(
      RegExp(r'(?<!\*)\*(?!\*)([^*\n]+?)(?<!\*)\*(?!\*)'),
      (m) => m[1]!,
    )
    .replaceAll(RegExp(r'\s{2,}'), ' ')
    .trim();

/// Strips bold markers too; for headings and table labels that are bold anyway.
String _plain(String text) => _clean(text).replaceAll('**', '').trim();

List<String> _cells(String line) {
  var row = line.trim();
  if (row.startsWith('|')) row = row.substring(1);
  if (row.endsWith('|')) row = row.substring(0, row.length - 1);
  return row.split('|').map(_clean).toList();
}

List<AnswerBlock> parseAnswer(String answer) {
  final blocks = <AnswerBlock>[];
  final lines = answer.replaceAll('\r', '').split('\n');
  List<String>? header;
  for (var i = 0; i < lines.length; i++) {
    final raw = lines[i];
    final line = raw.trimRight();
    if (line.trim().isEmpty) {
      header = null;
      continue;
    }
    // Tables: first row is the header, the --- row is dropped, every
    // following row becomes a small card of "header: cell" pairs.
    if (line.trim().startsWith('|') && line.contains('|', 1)) {
      if (_tableSeparator.hasMatch(line)) continue;
      final cells = _cells(line);
      final next = i + 1 < lines.length ? lines[i + 1] : '';
      if (header == null && _tableSeparator.hasMatch(next)) {
        header = cells;
        continue;
      }
      final title = cells.isEmpty ? '' : _plain(cells.first);
      final pairs = <(String, String)>[];
      for (var c = 1; c < cells.length; c++) {
        final value = cells[c].trim();
        if (value.isEmpty || value == '-' || value == '—') continue;
        final label = header != null && c < header.length
            ? _plain(header[c])
            : '';
        pairs.add((label, value));
      }
      blocks.add(AnswerTableRow(title, pairs));
      continue;
    }
    header = null;
    if (_tableSeparator.hasMatch(line) || _rule.hasMatch(line)) continue;
    final h = _heading.firstMatch(line) ?? _wholeBold.firstMatch(line);
    if (h != null) {
      final text = _plain(h[1]!).replaceFirst(RegExp(r':$'), '');
      if (text.isNotEmpty) blocks.add(AnswerHeading(text));
      continue;
    }
    final b = _bullet.firstMatch(line);
    if (b != null) {
      final text = _clean(b[2]!);
      if (text.isNotEmpty) {
        blocks.add(
          AnswerBullet(text, depth: (b[1]!.length ~/ 2).clamp(0, 2)),
        );
      }
      continue;
    }
    final n = _numbered.firstMatch(line);
    if (n != null) {
      final text = _clean(n[3]!);
      // "1. **Title**" on its own line reads best as a numbered heading.
      if (_wholeBold.hasMatch(n[3]!)) {
        blocks.add(AnswerHeading('${n[2]}. ${_plain(n[3]!)}'));
      } else if (text.isNotEmpty) {
        blocks.add(
          AnswerBullet(
            text,
            marker: '${n[2]}.',
            depth: (n[1]!.length ~/ 2).clamp(0, 2),
          ),
        );
      }
      continue;
    }
    final text = _clean(line);
    if (text.isEmpty) continue;
    // Join soft-wrapped paragraph lines.
    if (blocks.isNotEmpty &&
        blocks.last is AnswerParagraph &&
        i > 0 &&
        lines[i - 1].trim().isNotEmpty &&
        !_rule.hasMatch(lines[i - 1])) {
      final last = blocks.removeLast() as AnswerParagraph;
      blocks.add(AnswerParagraph('${last.text} $text'));
    } else {
      blocks.add(AnswerParagraph(text));
    }
  }
  return blocks;
}

/// Inline `**bold**` → bold spans; everything else plain.
List<TextSpan> _spans(String text, TextStyle bold) {
  final spans = <TextSpan>[];
  final pattern = RegExp(r'\*\*(.+?)\*\*');
  var at = 0;
  for (final m in pattern.allMatches(text)) {
    if (m.start > at) spans.add(TextSpan(text: text.substring(at, m.start)));
    spans.add(TextSpan(text: m[1], style: bold));
    at = m.end;
  }
  if (at < text.length) spans.add(TextSpan(text: text.substring(at)));
  return [
    for (final s in spans)
      TextSpan(text: s.text?.replaceAll('**', ''), style: s.style),
  ];
}

class AnswerText extends StatelessWidget {
  const AnswerText(
    this.answer, {
    super.key,
    this.color = const Color(0xFF081872),
    this.fontSize = 16.5,
  });
  final String answer;
  final Color color;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final base = TextStyle(fontSize: fontSize, height: 1.5, color: color);
    final bold = const TextStyle(fontWeight: FontWeight.w700);
    final children = <Widget>[];
    for (final block in parseAnswer(answer)) {
      switch (block) {
        case AnswerHeading(:final text):
          children.add(
            Padding(
              padding: EdgeInsets.only(top: children.isEmpty ? 0 : 14, bottom: 4),
              child: SelectableText(
                text,
                style: base.copyWith(
                  fontSize: fontSize + 1.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          );
        case AnswerParagraph(:final text):
          children.add(
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: SelectableText.rich(
                TextSpan(style: base, children: _spans(text, bold)),
              ),
            ),
          );
        case AnswerBullet(:final text, :final marker, :final depth):
          children.add(
            Padding(
              padding: EdgeInsets.only(left: 4.0 + depth * 20, top: 3, bottom: 3),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: marker.length > 1 ? 30 : 20,
                    child: Text(
                      depth > 0 && marker == '•' ? '◦' : marker,
                      style: base.copyWith(fontWeight: FontWeight.w700),
                    ),
                  ),
                  Expanded(
                    child: SelectableText.rich(
                      TextSpan(style: base, children: _spans(text, bold)),
                    ),
                  ),
                ],
              ),
            ),
          );
        case AnswerTableRow(:final title, :final cells):
          children.add(
            Container(
              margin: const EdgeInsets.symmetric(vertical: 4),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFFE0E8FF), width: 1.5),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (title.isNotEmpty)
                    SelectableText(
                      title,
                      style: base.copyWith(fontWeight: FontWeight.w700),
                    ),
                  for (final (label, value) in cells)
                    SelectableText.rich(
                      TextSpan(
                        style: base.copyWith(fontSize: fontSize - 1),
                        children: [
                          if (label.isNotEmpty)
                            TextSpan(
                              text: '$label: ',
                              style: TextStyle(color: color.withValues(alpha: .7)),
                            ),
                          ..._spans(value, bold),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          );
      }
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    );
  }
}

/// Plain text for read-aloud: no symbols, tables read as sentences.
String answerForSpeech(String answer) => parseAnswer(answer)
    .map(
      (b) => switch (b) {
        AnswerHeading(:final text) => '$text.',
        AnswerParagraph(:final text) => text,
        AnswerBullet(:final text) => text,
        AnswerTableRow(:final title, :final cells) => [
          title,
          for (final (l, v) in cells) l.isEmpty ? v : '$l $v',
        ].where((x) => x.isNotEmpty).join(', '),
      }.replaceAll('**', ''),
    )
    .join('\n');
