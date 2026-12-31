import 'package:arknight_nexus/features/events/events_widgets.dart';
import 'package:arknight_nexus/features/operators/operators_common.dart';
import 'package:arknight_nexus/features/operators/paradox/paradox_map_screen.dart';
import 'package:arknight_nexus/features/operators/sections/operator_paradox_section.dart';
import 'package:arknight_nexus/features/stages/stage_map_preview.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fake_pack_service.dart';
import '../../../support/tool_test_support.dart';
import '../paradox/operator_extras_support.dart';

const _map = ValueKey('operator-paradox-map');

void main() {
  test('the section has its tab', () {
    expect(operatorParadoxSection.id, 'paradox');
    expect(operatorParadoxSection.available, isTrue);
  });

  for (final (label, size) in extrasSizes) {
    testWidgets('$label: shows briefing, condition, reward and the map button',
        (tester) async {
      await pumpExtras(
        tester,
        operatorId: 'char_4080_lin',
        tab: 'paradox',
        size: size,
      );
      expect(find.text("'자색의 린'"), findsOneWidget);
      expect(find.text('2차 정예화'), findsOneWidget);
      expect(
        find.textContaining('린이 어디에', findRichText: true),
        findsOneWidget,
      );
      // The id of the stage is no code to show.
      expect(find.textContaining('mem_lin_1'), findsNothing);
      final reward =
          tester.widget<EventRewardChip>(find.byType(EventRewardChip)).reward;
      expect((reward.id, reward.count), ('4003', 200));
      expect(
        tester.widget<StageMapPreview>(find.byType(StageMapPreview)).previewId,
        'mem_lin_1',
      );
      expect(find.byType(UnreleasedBadge), findsNothing);
      expect(tester.takeException(), isNull);

      await tapExtras(tester, find.byKey(_map));
      expect(toolTopLocation(tester), paradoxMapPath('char_4080_lin'));
    });

    testWidgets('$label: one of a region ahead says so', (tester) async {
      await pumpExtras(
        tester,
        operatorId: 'char_4155_talr',
        tab: 'paradox',
        size: size,
      );
      expect(find.text('미실장 · CN'), findsOneWidget);
      expect(
        find.text(extrasText('text.source', {'source': 'CN'})),
        findsOneWidget,
      );
      expect(find.byKey(_map), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a map without a picture leaves no gap', (tester) async {
    // The images of the tests are all missing.
    await pumpExtras(
      tester,
      operatorId: 'char_4080_lin',
      tab: 'paradox',
      size: extrasSizes.first.$2,
    );
    expect(tester.getSize(find.byType(StageMapPreview)).height, 0);
    final briefing =
        tester.getRect(find.textContaining('린이 어디에', findRichText: true));
    final reward = tester.getRect(
      find
          .ancestor(
            of: find.byType(EventRewardChip),
            matching: find.byType(Wrap),
          )
          .first,
    );
    expect(reward.top - briefing.bottom, 12);
  });

  testWidgets('without unreleased content that one is not there',
      (tester) async {
    await pumpExtras(
      tester,
      operatorId: 'char_4155_talr',
      tab: 'paradox',
      size: extrasSizes.first.$2,
      includeUnreleased: false,
    );
    expect(find.text(extrasText('paradox.empty')), findsOneWidget);
    expect(find.byKey(_map), findsNothing);
  });

  testWidgets('the markup of the briefing is not shown', (tester) async {
    await pumpExtras(
      tester,
      operatorId: 'char_230_savage',
      tab: 'paradox',
      size: extrasSizes.first.$2,
    );
    expect(
      find.textContaining('@lv', findRichText: true),
      findsNothing,
    );
    // A name in the game's own angle brackets stays.
    expect(
      find.textContaining('<휴대용 보급기>', findRichText: true),
      findsOneWidget,
    );
  });

  testWidgets('an operator without one says so', (tester) async {
    await pumpExtras(
      tester,
      operatorId: 'char_002_amiya',
      tab: 'paradox',
      size: extrasSizes.first.$2,
    );
    expect(find.text(extrasText('paradox.empty')), findsOneWidget);
  });

  testWidgets('a region without the pack says that there is no data',
      (tester) async {
    await pumpExtras(
      tester,
      operatorId: 'char_4080_lin',
      tab: 'paradox',
      size: extrasSizes.first.$2,
      packs: FakePackService(),
    );
    expect(find.text(extrasText('extras.noData')), findsOneWidget);
  });
}
