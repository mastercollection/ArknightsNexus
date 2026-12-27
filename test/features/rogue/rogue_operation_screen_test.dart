import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/level_ref.dart';
import 'package:arknight_nexus/features/rogue/rogue_tool.dart';
import 'package:arknight_nexus/features/stages/stage_detail_body.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fixtures/packs/rogue/rogue_fixture.dart';
import '../../support/tool_test_support.dart';
import 'rogue_test_support.dart';

String _t(String key, [Map<String, Object?> params = const {}]) =>
    rogueTestI18n.t(key, params);

Finder _key(String key) => find.byKey(ValueKey(key));

void main() {
  late RecordingStageService stages;
  setUp(() => stages = RecordingStageService());

  LevelRef shown(WidgetTester tester) =>
      (tester.widget<StageDetailBody>(find.byType(StageDetailBody)).source
              as LevelSource)
          .ref;

  for (final (label, size) in rogueSizes) {
    testWidgets('$label switches to the emergency operation', (tester) async {
      await pumpRogue(
        tester,
        location: rogueOperationPath('rogue_1', 'ro1_n_2_2'),
        size: size,
        stages: stages,
      );
      final operation = rogueFixtureGuides['rogue_1']!.operation('ro1_n_2_2')!;
      expect(shown(tester).title, '순찰대');
      expect(shown(tester).code, 'ISW-NO');
      expect(shown(tester).difficulty, 'NORMAL');
      expect(find.textContaining('제한 조건'), findsNothing);

      await tester.tap(_key('rogue-op-emergency'));
      await tester.pumpAndSettle();
      expect(shown(tester).difficulty, 'FOUR_STAR');
      expect(shown(tester).levelId, operation.layouts.single.levelId);
      expect(find.textContaining('제한 조건'), findsOneWidget);
      expect(
        {for (final ref in stages.refs) ref.difficulty},
        {'NORMAL', 'FOUR_STAR'},
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('$label switches between the layouts of an operation',
        (tester) async {
      await pumpRogue(
        tester,
        location: rogueOperationPath('rogue_4', 'ro4_n_1_1'),
        size: size,
        stages: stages,
      );
      final layouts =
          rogueFixtureGuides['rogue_4']!.operation('ro4_n_1_1')!.layouts;
      expect(layouts, hasLength(3));
      expect(shown(tester).levelId, layouts[0].levelId);
      await tester.tap(_key('rogue-layout-2'));
      await tester.pumpAndSettle();
      expect(shown(tester).levelId, layouts[2].levelId);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('the id of an emergency stage opens with the switch on',
      (tester) async {
    await pumpRogue(
      tester,
      location: rogueOperationPath('rogue_1', 'ro1_e_2_2'),
      stages: stages,
    );
    expect(shown(tester).difficulty, 'FOUR_STAR');
    expect(stages.refs.map((ref) => ref.difficulty), everyElement('FOUR_STAR'));
  });

  testWidgets('a boss has no switch and says what takes its place',
      (tester) async {
    await pumpRogue(
      tester,
      location: rogueOperationPath('rogue_1', 'ro1_b_6'),
      stages: stages,
    );
    expect(_key('rogue-op-emergency'), findsNothing);
    await tester.tap(_key('rogue-op-info'));
    await tester.pumpAndSettle();
    expect(find.text(_t('rogue.op.replacedBy')), findsOneWidget);
    expect(find.text('망가진 인형'), findsOneWidget);

    await tester.tap(_key('rogue-swap-ro1_b_7'));
    await tester.pumpAndSettle();
    expect(toolTopLocation(tester), rogueOperationPath('rogue_1', 'ro1_b_7'));
    expect(shown(tester).title, '마지막 소원');
  });

  testWidgets('an unknown operation says so and leads back to the tab',
      (tester) async {
    await pumpRogue(
      tester,
      location: rogueOperationPath('rogue_1', 'nothing'),
      stages: stages,
    );
    expect(find.text(_t('rogue.op.missing')), findsOneWidget);
    await tester.tap(find.byTooltip(_t('kit.back')));
    await tester.pumpAndSettle();
    expect(
      toolLocation(tester),
      roguePath('rogue_1', tab: RogueTab.operations),
    );
  });

  testWidgets('a level file only CN has is asked for there and may be missing',
      (tester) async {
    await pumpRogue(
      tester,
      location: rogueOperationPath('rogue_6', 'ro6_n_3_1'),
      packs: rogueAheadFixture.packs(),
      stages: stages,
    );
    expect(shown(tester).source, isNull);
    expect(find.text('배치 2 · CN'), findsOneWidget);

    await tester.tap(_key('rogue-layout-1'));
    await tester.pumpAndSettle();
    expect(shown(tester).source, RegionCode.cn);
    expect(shown(tester).levelId, contains('DLC1'));
    expect(find.text('미실장 · CN'), findsOneWidget);
    expect(stages.refs.last.source, RegionCode.cn);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a link opens what the lists hide', (tester) async {
    Future<void> open(String stageId) => pumpRogue(
          tester,
          location: rogueOperationPath('rogue_6', stageId),
          packs: rogueAheadFixture.packs(),
          stages: stages,
          includeUnreleased: false,
        );
    await open('ro6_b_7');
    expect(shown(tester).title, '熄日');
    expect(shown(tester).source, RegionCode.cn);
    await tester.pumpWidget(const SizedBox());

    // What the lists do show does not mention the rest.
    await open('ro6_n_3_1');
    expect(_key('rogue-layout-1'), findsNothing);
  });
}
