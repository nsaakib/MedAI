import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:med_ai/widgets/answer_text.dart';

// Shapes copied from real Groq replies in the AI chat.
const english = '''**1. Report Overview**
- **Test**: Complete Blood Count (CBC)
- **Date**: November 1, 2026

---

| Test | Result | Units | Reference Interval | Flag |
|------|--------|-------|--------------------|------|
| Hemoglobin | 10.2 | g/dL | 12.0-16.0 | **Low** |
| WBC | 7000 | cells/µL | 4000-11000 | Normal |

*Citation: [R1]*

### 3. General Interpretation
- **Hemoglobin 10.2 g/dL**
  - **Observation**: below the reference range.
1. **Anemia Evaluation**
2. Ask about iron studies.
***
''';

const bangla = '''**রিপোর্টের সারসংক্ষেপ**
- **ধরন:** সম্পূর্ণ রক্ত গণনা (CBC)

---

### ১. পরীক্ষার ফলাফল
| পরীক্ষা | ফলাফল | একক |
|--------|--------|------|
| হিমোগ্লোবিন | ১০.২ | g/dL |
১. ফলো‑আপ পরীক্ষা কবে?
''';

void main() {
  test('rules, table pipes and markdown marks never reach the text', () {
    final blocks = parseAnswer(english);
    final shown = answerForSpeech(english);
    expect(shown, isNot(contains('---')));
    expect(shown, isNot(contains('|')));
    expect(shown, isNot(contains('**')));
    expect(shown, isNot(contains('###')));
    expect(shown, contains('Citation: [R1]'));

    final headings = blocks.whereType<AnswerHeading>().map((b) => b.text);
    expect(headings, containsAll(['1. Report Overview', '3. General Interpretation', '1. Anemia Evaluation']));

    final rows = blocks.whereType<AnswerTableRow>().toList();
    expect(rows, hasLength(2));
    expect(rows.first.title, 'Hemoglobin');
    expect(rows.first.cells, contains(('Result', '10.2')));
    expect(rows.first.cells, contains(('Flag', '**Low**')));

    final bullets = blocks.whereType<AnswerBullet>().toList();
    expect(bullets.where((b) => b.depth == 1), isNotEmpty);
    expect(bullets.any((b) => b.marker == '2.'), isTrue);
  });

  test('Bangla headings, digits and tables are tidied too', () {
    final blocks = parseAnswer(bangla);
    expect(
      blocks.whereType<AnswerHeading>().map((b) => b.text),
      containsAll(['রিপোর্টের সারসংক্ষেপ', '১. পরীক্ষার ফলাফল']),
    );
    final row = blocks.whereType<AnswerTableRow>().single;
    expect(row.title, 'হিমোগ্লোবিন');
    expect(row.cells, contains(('ফলাফল', '১০.২')));
    expect(blocks.whereType<AnswerBullet>().any((b) => b.marker == '১.'), isTrue);
    expect(answerForSpeech(bangla), isNot(contains('---')));
  });

  testWidgets('renders bold as a style, not as asterisks', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: SingleChildScrollView(child: AnswerText(english))),
      ),
    );
    final texts = tester
        .widgetList<SelectableText>(find.byType(SelectableText))
        .map((t) => t.data ?? t.textSpan!.toPlainText())
        .join('\n');
    expect(texts, isNot(contains('**')));
    expect(texts, isNot(contains('---')));
    expect(texts, contains('Hemoglobin'));
  });
}
