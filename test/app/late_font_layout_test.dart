import 'dart:io';

import 'package:arknight_nexus/app/late_font_layout.dart';
import 'package:arknight_nexus/ui/redesign/rd_layout.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Roboto of the Flutter checkout that runs the test.
ByteData _roboto() {
  final sdk = Platform.environment['FLUTTER_ROOT'];
  // The case of the file names is not the same on every platform.
  final file = Directory('$sdk/bin/cache/artifacts/material_fonts')
      .listSync()
      .whereType<File>()
      .singleWhere(
        (file) => file.path.toLowerCase().endsWith('roboto-regular.ttf'),
      );
  return ByteData.sublistView(file.readAsBytesSync());
}

/// Loads Roboto as [family] and tells the app, as the engine does: the test
/// engine's own message does not reach the binding.
Future<void> _loadFont(WidgetTester tester, String family) async {
  await tester.runAsync(
    () => (FontLoader(family)..addFont(Future.value(_roboto()))).load(),
  );
  await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
    'flutter/system',
    const JSONMessageCodec().encodeMessage({'type': 'fontsChange'}),
    (_) {},
  );
  // The binding handles the message in the real event loop.
  await tester.runAsync(() => Future<void>.delayed(Duration.zero));
  await tester.pumpAndSettle();
}

Widget _page(String family, {required bool wrapped}) {
  final grid = Directionality(
    textDirection: TextDirection.ltr,
    child: Align(
      alignment: Alignment.topLeft,
      child: SizedBox(
        width: 300,
        child: RdAutoGrid(
          columns: 1,
          equalHeight: true,
          children: [
            Text(
              'A line of words that breaks in other places with another font',
              key: const Key('text'),
              style: TextStyle(fontFamily: family, fontSize: 14),
            ),
          ],
        ),
      ),
    ),
  );
  return wrapped ? LateFontLayout(child: grid) : grid;
}

/// Height of the row after [family] arrived behind the first layout, and the
/// height the same row has when it is built with the font at hand.
Future<(double, double)> _heights(
  WidgetTester tester,
  String family, {
  required bool wrapped,
}) async {
  await tester.pumpWidget(_page(family, wrapped: wrapped));
  final before = tester.getSize(find.byKey(const Key('text'))).height;
  await _loadFont(tester, family);
  final late = tester.getSize(find.byKey(const Key('text'))).height;

  await tester.pumpWidget(const SizedBox());
  await tester.pumpWidget(_page(family, wrapped: wrapped));
  final fresh = tester.getSize(find.byKey(const Key('text'))).height;
  expect(fresh, isNot(before), reason: 'the fonts must differ in line breaks');
  return (late, fresh);
}

void main() {
  testWidgets('a row takes the height of a font that arrives late',
      (tester) async {
    final (late, fresh) = await _heights(tester, 'LateOne', wrapped: true);
    expect(late, fresh);
  });

  testWidgets('Flutter alone keeps the old height', (tester) async {
    // When this fails, Flutter resets both painters and LateFontLayout can go.
    final (late, fresh) = await _heights(tester, 'LateTwo', wrapped: false);
    expect(late, isNot(fresh));
  });

  testWidgets('the text scale of the platform stays in force', (tester) async {
    late TextScaler scaler;
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(textScaler: TextScaler.linear(1.5)),
        child: LateFontLayout(
          child: Builder(
            builder: (context) {
              scaler = MediaQuery.textScalerOf(context);
              return const SizedBox();
            },
          ),
        ),
      ),
    );
    final before = scaler;
    expect(before.scale(10), 15);

    await _loadFont(tester, 'LateThree');

    expect(scaler, isNot(before));
    expect(scaler.scale(10), 15);
  });
}
