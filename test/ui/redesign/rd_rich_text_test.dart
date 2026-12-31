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

  test('a loss is red and a gain keeps the highlight colour', () {
    for (final family in ['ro', 'ro1', 'ro6']) {
      expect(rdHighlightColor('$family.lose'), RdColors.danger);
      expect(rdHighlightColor('$family.get'), RdColors.accentHover);
    }
  });

  group('rdMarkupColor', () {
    test('keeps the colours of the game texts', () {
      for (final argb in [
        // Stationary Security Service.
        0xFFFF4200, 0xFFEB2829, 0xFF828282,
        // Integrated Strategies.
        0xFF2FAC78, 0xFF9ED9FD, 0xFFC23361, 0xFF20B4A1, 0xFFE1A9AA,
        0xFFFFB525, 0xFFFF9E20, 0xFF0F907F, 0xFF9266B2, 0xFFE4817E,
      ]) {
        expect(
          rdMarkupColor(argb),
          Color(argb),
          reason: argb.toRadixString(16),
        );
      }
    });

    test('drops white and what the dark surface would swallow', () {
      for (final argb in [0xFFFFFFFF, 0xFF000000, 0xFF1D1D1D, 0xFF333333]) {
        expect(rdMarkupColor(argb), isNull, reason: argb.toRadixString(16));
      }
    });
  });

  group('RichTextContent', () {
    testWidgets('draws a colour of the markup', (tester) async {
      await _pump(
        tester,
        parseRichMarkup(
          '최대 <color=#FF4200>3</color>회, <@ro.lose>소모</>',
          colors: true,
          highlightFamilies: const {'ro'},
        ),
      );
      expect(_styleOf(tester, '3').color, const Color(0xFFFF4200));
      expect(_styleOf(tester, '3').fontWeight, FontWeight.w600);
      expect(_styleOf(tester, '소모').color, RdColors.danger);
    });

    testWidgets('draws an unreadable colour as plain text', (tester) async {
      await _pump(
        tester,
        parseRichMarkup(
          '가<color name=#000000>나</color><color name=#ffffff>다</color>'
          '<@ba.kw>라<color=#1d1d1d>마</color></>',
          colors: true,
        ),
      );
      final plain = _styleOf(tester, '가');
      for (final text in ['나', '다']) {
        final style = _styleOf(tester, text);
        expect(style.color, plain.color, reason: text);
        expect(style.fontWeight, plain.fontWeight, reason: text);
      }
      // Inside a highlight it looks like the rest of the highlight.
      expect(_styleOf(tester, '마').color, RdColors.accentHover);
    });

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
