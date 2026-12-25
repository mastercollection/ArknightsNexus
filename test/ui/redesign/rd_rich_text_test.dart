import 'package:arknight_nexus/domain/rich_text_segment.dart';
import 'package:arknight_nexus/services/rich_description.dart';
import 'package:arknight_nexus/ui/redesign/rd_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Style of the span that shows [text], with the styles above it merged in.
TextStyle _styleOf(WidgetTester tester, String text) {
  final root = tester.widget<RichText>(find.byType(RichText)).text;
  TextStyle? found;
  void visit(InlineSpan span, TextStyle inherited) {
    final style = inherited.merge(span.style);
    if (span is TextSpan) {
      if (span.text == text) {
        found = style;
      }
      for (final child in span.children ?? const <InlineSpan>[]) {
        visit(child, style);
      }
    }
  }

  visit(root, const TextStyle());
  expect(found, isNotNull, reason: 'no span shows "$text"');
  return found!;
}

Future<void> _pump(WidgetTester tester, List<RichTextSegment> segments) {
  return tester.pumpWidget(
    MaterialApp(
      home: Scaffold(body: RichTextContent(segments: segments)),
    ),
  );
}

void main() {
  group('rdHighlightColor', () {
    test('every ba tag and a run without a tag keep the highlight colour', () {
      for (final tag in [null, 'ba.vup', 'ba.vdown', 'ba.rem', 'ba.talpu']) {
        expect(rdHighlightColor(tag), RdColors.accentHover, reason: '$tag');
      }
    });

    test('other families colour worsened values and remarks', () {
      expect(rdHighlightColor('cc.vdown'), RdColors.danger);
      expect(rdHighlightColor('cc.rem'), RdColors.warningText);
      expect(rdHighlightColor('lv.rem'), RdColors.warningText);
      expect(rdHighlightColor('cc.vup'), RdColors.accentHover);
      expect(rdHighlightColor('cc.kw'), RdColors.accentHover);
      expect(rdHighlightColor('unknown'), RdColors.accentHover);
    });
  });

  group('RichTextContent', () {
    testWidgets('colours a highlight by its tag', (tester) async {
      // control_bd_spd[000] of the KR `building_data.json`.
      await _pump(
        tester,
        parseRichMarkup(
          '제어 센터에 배치 시, 자신의 시간당 컨디션 소모 <@cc.vdown>+0.5</>, '
          r'제조소에 배치된 <$cc.g.bs><@cc.kw>블랙스틸 월드와이드</></> 오퍼레이터 '
          '1명당 생산력 <@cc.vup>+5%</>',
          highlightFamilies: const {'ba', 'cc'},
        ),
      );

      final worse = _styleOf(tester, '+0.5');
      expect(worse.color, RdColors.danger);
      expect(worse.fontWeight, FontWeight.w600);
      final better = _styleOf(tester, '+5%');
      expect(better.color, RdColors.accentHover);
      expect(better.fontWeight, FontWeight.w600);
      // The term keeps its link look whatever its family.
      final term = _styleOf(tester, '블랙스틸 월드와이드');
      expect(term.color, RdColors.accentHover);
      expect(term.decoration, TextDecoration.underline);
    });

    testWidgets('a remark of another family is amber', (tester) async {
      await _pump(tester, const [
        RichHighlightRun([RichTextRun('열정')], tag: 'cc.rem'),
      ]);

      expect(_styleOf(tester, '열정').color, RdColors.warningText);
    });

    testWidgets('operator highlights look as before', (tester) async {
      await _pump(tester, [
        // A KR talent (하루카): a value tag inside a remark tag.
        ...parseRichDescription(
          '<@ba.rem>2회차부터 공격력 <@ba.vup>+</>, 무한 지속</>',
        ),
        // What the potential-badge step leaves: a run without its tag.
        const RichHighlightRun([RichTextRun('(+3%)')]),
      ]);

      for (final text in ['2회차부터 공격력 ', '+', ', 무한 지속', '(+3%)']) {
        final style = _styleOf(tester, text);
        expect(style.color, RdColors.accentHover, reason: text);
        expect(style.fontWeight, FontWeight.w600, reason: text);
      }
    });

    test('detailBodyStyle keeps the description style of operator pages', () {
      expect(detailBodyStyle.fontSize, 14);
      expect(detailBodyStyle.height, 1.75);
      expect(detailBodyStyle.color, RdColors.body);
    });
  });
}
