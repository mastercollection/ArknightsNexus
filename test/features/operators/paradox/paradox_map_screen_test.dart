import 'package:arknight_nexus/core/errors/app_failure.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/operator.dart';
import 'package:arknight_nexus/domain/stage.dart';
import 'package:arknight_nexus/features/operators/paradox/paradox_map_screen.dart';
import 'package:arknight_nexus/features/stages/stage_detail_body.dart';
import 'package:arknight_nexus/features/stories/stories_providers.dart';
import 'package:arknight_nexus/i18n/nexus_i18n.dart';
import 'package:arknight_nexus/ui/redesign/rd_widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fake_pack_service.dart';
import '../../../support/tool_test_support.dart';
import 'operator_extras_support.dart';

const _lin = 'char_4080_lin';

/// One of each kind: in hand, on the map, brought later, without a skill.
const _squad = [
  StageSquadMember(
    operatorId: _lin,
    elite: 2,
    level: 60,
    skillIndex: 1,
    skillLevel: 10,
    modules: {'uniequip_002_lin': 3},
  ),
  StageSquadMember(
    operatorId: 'char_009_12fce',
    level: 30,
    placedAt: GridPosition(row: 1, col: 4),
  ),
  StageSquadMember(
    operatorId: 'char_124_kroos',
    elite: 1,
    level: 40,
    skillIndex: 0,
    skillLevel: 7,
    placedAt: GridPosition(row: 0, col: 0),
    hidden: true,
  ),
  StageSquadMember(operatorId: 'char_230_savage', elite: 2, level: 50),
];

Finder _member(String id) => find.byKey(ValueKey('paradox-member-$id'));

LevelSource _source(WidgetTester tester) =>
    tester.widget<StageDetailBody>(find.byType(StageDetailBody)).source
        as LevelSource;

void main() {
  for (final (label, size) in extrasSizes) {
    testWidgets('$label: the squad of the level is above its map',
        (tester) async {
      final stages = FakeParadoxStageService(squad: _squad);
      await pumpExtras(
        tester,
        operatorId: _lin,
        location: paradoxMapPath(_lin),
        size: size,
        stages: stages,
        overrides: [
          storyOperatorsOfProvider.overrideWith(
            (ref, region) async => StoryOperators([
              extrasOperator(
                _lin,
                modules: const [
                  OperatorModule(
                    uniEquipId: 'uniequip_002_lin',
                    uniEquipName: '모듈 이름',
                    uniEquipIcon: '',
                    typeIcon: '',
                    unlockEvolvePhase: 'PHASE_2',
                    charId: _lin,
                    unlockLevel: 50,
                    isSpecialEquip: false,
                  ),
                ],
                skills: const [
                  OperatorSkill(
                    id: 's1',
                    name: '하나',
                    recoveryType: '',
                    activationType: '',
                    description: '',
                  ),
                  OperatorSkill(
                    id: 's2',
                    name: '둘',
                    recoveryType: '',
                    activationType: '',
                    description: '',
                  ),
                ],
              ),
              extrasOperator('char_009_12fce'),
              extrasOperator('char_124_kroos'),
              extrasOperator('char_230_savage'),
            ]),
          ),
        ],
      );
      final ref = _source(tester).ref;
      expect(ref.levelId, 'Obt/Memory/level_memory_lin_1');
      expect(ref.title, "'자색의 린'");
      expect(ref.source, isNull);
      expect(find.textContaining('미실장'), findsNothing);

      expect(
        find.text(extrasText('paradox.squad.title', {'count': 4})),
        findsOneWidget,
      );
      expect(find.text(extrasText('paradox.squad.note')), findsOneWidget);
      expect(
        find.descendant(
          of: _member(_lin),
          matching: find.text('스킬 2 · 둘 · 마스터리 3'),
        ),
        findsOneWidget,
      );
      expect(find.text('모듈 · 모듈 이름 · 3단계'), findsOneWidget);
      expect(
        find.descendant(
          of: _member('char_009_12fce'),
          matching: find.text(
            extrasText('paradox.squad.placed', {'row': 2, 'column': 5}),
          ),
        ),
        findsOneWidget,
      );
      // Without a skill there is no line about one.
      expect(
        find.descendant(
          of: _member('char_009_12fce'),
          matching: find.textContaining('스킬'),
        ),
        findsNothing,
      );
      // A unit the level brings later is not on the map from the start.
      expect(
        find.descendant(
          of: _member('char_124_kroos'),
          matching: find.text(extrasText('paradox.squad.hidden')),
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);

      const all = ValueKey('paradox-squad-all');
      final counts = find.text('처음부터 배치됨 1명 · 전투 중에 등장 1명');
      if (label == 'phone') {
        expect(_member('char_230_savage'), findsNothing);
        expect(counts, findsOneWidget);
        await tapExtras(tester, find.byKey(all));
      } else {
        expect(find.byKey(all), findsNothing);
      }
      expect(_member('char_230_savage'), findsOneWidget);
      // Every member is there to say it.
      expect(counts, findsNothing);

      await tapExtras(tester, _member('char_009_12fce'));
      expect(toolTopLocation(tester), '/operators/char_009_12fce');
    });

    testWidgets('$label: back leads to the operator', (tester) async {
      await pumpExtras(
        tester,
        operatorId: _lin,
        location: paradoxMapPath(_lin),
        size: size,
        stages: FakeParadoxStageService(squad: _squad),
      );
      await tester
          .tap(find.byTooltip(NexusI18n(RegionCode.kr).t('common.back')).first);
      await tester.pumpAndSettle();
      expect(toolLocation(tester), '/operators/$_lin');
    });
  }

  testWidgets('a cut squad says who joins although they are cut off',
      (tester) async {
    await pumpExtras(
      tester,
      operatorId: _lin,
      location: paradoxMapPath(_lin),
      size: extrasSizes.first.$2,
      stages: FakeParadoxStageService(
        squad: const [
          StageSquadMember(operatorId: _lin, level: 1),
          StageSquadMember(operatorId: 'char_230_savage', level: 1),
          StageSquadMember(operatorId: 'char_009_12fce', level: 1),
          StageSquadMember(
            operatorId: 'char_124_kroos',
            level: 1,
            hidden: true,
          ),
        ],
      ),
    );
    expect(_member('char_124_kroos'), findsNothing);
    expect(
      find.text(extrasText('paradox.squad.hiddenCount', {'count': 1})),
      findsOneWidget,
    );
  });

  testWidgets('a level of a region ahead is read from there', (tester) async {
    await pumpExtras(
      tester,
      operatorId: 'char_4155_talr',
      location: paradoxMapPath('char_4155_talr'),
      size: extrasSizes.first.$2,
      stages: FakeParadoxStageService(squad: _squad),
    );
    expect(_source(tester).ref.source, RegionCode.cn);
    expect(find.text('미실장 · CN'), findsOneWidget);
  });

  testWidgets('without unreleased content its page has nothing',
      (tester) async {
    await pumpExtras(
      tester,
      operatorId: 'char_4155_talr',
      location: paradoxMapPath('char_4155_talr'),
      size: extrasSizes.first.$2,
      includeUnreleased: false,
    );
    expect(find.byType(StageDetailBody), findsNothing);
    expect(find.text(extrasText('paradox.empty')), findsOneWidget);
    await tester.tap(find.text(extrasText('paradox.toOperator')));
    await tester.pumpAndSettle();
    expect(toolLocation(tester), '/operators/char_4155_talr');
  });

  testWidgets('a region without the pack says that there is no data',
      (tester) async {
    await pumpExtras(
      tester,
      operatorId: _lin,
      location: paradoxMapPath(_lin),
      size: extrasSizes.first.$2,
      packs: FakePackService(),
    );
    expect(find.text(extrasText('extras.noData')), findsOneWidget);
  });

  testWidgets('one retry loads squad and map', (tester) async {
    final stages =
        FakeParadoxStageService(failure: const NetworkFailure('offline'));
    await pumpExtras(
      tester,
      operatorId: _lin,
      location: paradoxMapPath(_lin),
      size: extrasSizes.first.$2,
      stages: stages,
    );
    expect(find.byType(ToolFailureView), findsOneWidget);
    expect(find.byType(StageDetailBody), findsNothing);
    stages
      ..failure = null
      ..squad = _squad;
    await tester.tap(find.byType(RdButton));
    await tester.pumpAndSettle();
    expect(find.byType(StageDetailBody), findsOneWidget);
    expect(_member(_lin), findsOneWidget);
  });

  testWidgets('a missing level is the stage view\'s to report', (tester) async {
    await pumpExtras(
      tester,
      operatorId: _lin,
      location: paradoxMapPath(_lin),
      size: extrasSizes.first.$2,
      stages:
          FakeParadoxStageService(failure: const MissingLevelFailure('none')),
    );
    expect(find.byType(StageDetailBody), findsOneWidget);
    expect(
      find.text(NexusI18n(RegionCode.kr).t('stages.noLevel')),
      findsOneWidget,
    );
    expect(find.text(extrasText('paradox.squad.note')), findsNothing);
  });

  testWidgets('a level without a given squad says nothing about one',
      (tester) async {
    await pumpExtras(
      tester,
      operatorId: _lin,
      location: paradoxMapPath(_lin),
      size: extrasSizes.first.$2,
    );
    expect(find.byType(StageDetailBody), findsOneWidget);
    expect(find.text(extrasText('paradox.squad.note')), findsNothing);
  });
}
