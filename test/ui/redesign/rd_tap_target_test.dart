import 'package:arknight_nexus/ui/redesign/rd_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<int Function()> pump(WidgetTester tester, Size size) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    var taps = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Wrap(
            children: [
              RdChip(label: 'Guard', height: 32, onPressed: () => taps++),
              const RdChip(label: 'Plain', height: 32),
            ],
          ),
        ),
      ),
    );
    return () => taps;
  }

  final drawn = find.descendant(
    of: find.byType(RdChip).first,
    matching: find.byType(Material),
  );

  testWidgets('a low chip takes 40 of room on a phone', (tester) async {
    final taps = await pump(tester, const Size(390, 844));
    expect(tester.getSize(find.byType(RdChip).first).height, 40);
    expect(tester.getSize(drawn).height, 32);
    expect(tester.getCenter(drawn).dy, 20);

    final chip = tester.getRect(drawn);
    await tester.tapAt(Offset(chip.center.dx, chip.top - 3));
    await tester.tapAt(Offset(chip.center.dx, chip.bottom + 3));
    await tester.tapAt(chip.center);
    expect(taps(), 3);
    await tester.tapAt(Offset(chip.center.dx, chip.bottom + 6));
    expect(taps(), 3);
    // Nothing to tap, nothing to make room for.
    expect(tester.getSize(find.byType(RdChip).last).height, 32);
  });

  testWidgets('large text grows a chip', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pump(tester, const Size(390, 844));
    final text = tester.getSize(find.text('Plain')).height;
    expect(text, greaterThan(32));
    expect(tester.getSize(find.byType(RdChip).last).height, text + 4);
  });

  testWidgets('and its own size beside a mouse', (tester) async {
    await pump(tester, const Size(1440, 900));
    expect(tester.getSize(find.byType(RdChip).first).height, 32);
  });
}
