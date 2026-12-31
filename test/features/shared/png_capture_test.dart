import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:arknight_nexus/features/shared/png_capture.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Future<GlobalKey> _pumpCard(
  WidgetTester tester, {
  double width = 200,
  double height = 100,
}) async {
  final key = GlobalKey();
  await tester.pumpWidget(
    Center(
      child: OverflowBox(
        maxWidth: double.infinity,
        maxHeight: double.infinity,
        child: RepaintBoundary(
          key: key,
          child: SizedBox(
            width: width,
            height: height,
            child: const ColoredBox(color: Color(0xFF336699)),
          ),
        ),
      ),
    ),
  );
  return key;
}

Future<ui.Image> _decode(Uint8List png) async {
  final codec = await ui.instantiateImageCodec(png);
  return (await codec.getNextFrame()).image;
}

void main() {
  testWidgets('gives a PNG of the card at twice its size', (tester) async {
    final key = await _pumpCard(tester);
    final (image, pixel) = (await tester.runAsync(() async {
      final png = await capturePng(key);
      expect(png.sublist(1, 4), 'PNG'.codeUnits);
      final image = await _decode(png);
      final raw = await image.toByteData();
      return (image, raw!.getUint32(0));
    }))!;
    expect((image.width, image.height), (400, 200));
    expect(pixel, 0x336699FF);
  });

  testWidgets('lowers the ratio to stay under the pixel limit', (tester) async {
    final key = await _pumpCard(tester, width: 333, height: 777);
    final image = (await tester.runAsync(
      () async =>
          _decode(await capturePng(key, pixelRatio: 3, maxPixels: 100000)),
    ))!;
    expect(image.width * image.height, lessThanOrEqualTo(100000));
    expect(image.width * image.height, greaterThan(97000));
    expect(image.width / image.height, closeTo(333 / 777, 0.01));
  });

  testWidgets('keeps a long card within what a phone can draw', (tester) async {
    final key = await _pumpCard(tester, width: 50, height: 6000);
    final image =
        (await tester.runAsync(() async => _decode(await capturePng(key))))!;
    expect(image.height, 8192);
  });

  testWidgets('says so when there is no card', (tester) async {
    await tester.pumpWidget(const SizedBox());
    await expectLater(capturePng(GlobalKey()), throwsStateError);
  });
}
