import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// Expects every one-line text under [of] to have the width it needs. A text
/// that does not wrap is cut without any exception where its place is too
/// narrow, and a number that lost a digit still looks like a number.
void expectTextsWhole(WidgetTester tester, Finder of) {
  final paragraphs = tester
      .renderObjectList<RenderParagraph>(
        find.descendant(of: of, matching: find.byType(RichText)),
      )
      .toList();
  expect(paragraphs, isNotEmpty);
  for (final paragraph in paragraphs) {
    if (paragraph.maxLines != 1 && paragraph.softWrap) {
      continue;
    }
    expect(
      paragraph.size.width,
      greaterThanOrEqualTo(
        paragraph.getMaxIntrinsicWidth(double.infinity) - 0.01,
      ),
      reason: paragraph.text.toPlainText(),
    );
  }
}
