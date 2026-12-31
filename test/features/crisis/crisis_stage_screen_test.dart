import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/packs/crisis.dart';
import 'package:arknight_nexus/domain/rich_text_segment.dart';
import 'package:arknight_nexus/features/crisis/crisis_results.dart';
import 'package:arknight_nexus/features/crisis/crisis_tool.dart';
import 'package:arknight_nexus/features/crisis/crisis_widgets.dart';
import 'package:arknight_nexus/features/stages/stage_detail_body.dart';
import 'package:arknight_nexus/i18n/nexus_i18n.dart';
import 'package:arknight_nexus/services/hologram_rules.dart';
import 'package:arknight_nexus/services/user_data_service.dart';
import 'package:arknight_nexus/ui/redesign/rd_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fixtures/packs/crisis/crisis_fixture.dart';
import '../../support/text_fit.dart';
import '../../support/tool_test_support.dart';
import '../home/home_test_support.dart';
import 'crisis_test_support.dart';

const _i18n = NexusI18n(RegionCode.kr);

String _t(String key, [Map<String, Object?> params = const {}]) =>
    _i18n.t(key, params);

String _score(WidgetTester tester) =>
    tester.widget<Text>(crisisKey('crisis-score')).data!;

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.scrollUntilVisible(
    crisisKey(key),
    200,
    scrollable: find
        .descendant(
          of: find.byKey(const PageStorageKey('crisis-contracts')),
          matching: find.byType(Scrollable),
        )
        .first,
  );
  await tester.pumpAndSettle();
  await tester.tap(crisisKey(key));
  await tester.pumpAndSettle();
}

/// On a phone the results are behind a tab.
Future<void> _openResults(WidgetTester tester) async {
  final tab = crisisKey('crisis-tab-results');
  if (tab.evaluate().isNotEmpty) {
    await tester.tap(tab);
    await tester.pumpAndSettle();
  }
}

Finder _in(String enemyId, String text) => find.descendant(
      of: crisisKey('crisis-enemy-$enemyId'),
      matching: find.text(text),
    );

void main() {
  final path = crisisStagePath(crisisFirstStage);

  for (final (label, size) in crisisSizes) {
    testWidgets('$label changes the score and the enemies', (tester) async {
      final user = await pumpCrisis(tester, size: size, location: path);
      expect(_score(tester), '0');
      expect(find.text(' / 25'), findsOneWidget);

      await _tap(tester, 'crisis-contract-enemy_patrt_5');
      await _tap(tester, 'crisis-contract-enemy_sotiab_3');
      expect(_score(tester), '8');
      // The other one of the group takes its place.
      await _tap(tester, 'crisis-contract-enemy_sotiab_2');
      expect(_score(tester), '7');
      await _tap(tester, 'crisis-contract-enemy_sotiab_3');

      await _openResults(tester);
      expect(find.text(_t('crisis.estimate')), findsOneWidget);
      expect(find.text(_t('crisis.number.lifePoints')), findsOneWidget);
      expect(_in('enemy_1083_sotiab', '×11'), findsOneWidget);
      expect(_in('enemy_1109_uabone_2', '×2'), findsOneWidget);
      expect(crisisKey('crisis-enemy-enemy_1083_sotiab_2'), findsNothing);
      // 45000 with +100 % and +200 %.
      expect(_in('enemy_1506_patrt', '180,000'), findsOneWidget);
      expect(
        _in('enemy_1506_patrt', _t('stages.changedFrom', {'value': '45,000'})),
        findsOneWidget,
      );
      expect(
        _in('enemy_1506_patrt', _t('crisis.enemies.more')),
        findsOneWidget,
      );
      expect(crisisKey('crisis-texts'), findsOneWidget);
      expectTextsWhole(tester, crisisKey('crisis-enemies'));

      await tester.pump(const Duration(seconds: 1));
      final stored = (await user.readToolState('crisis'))!['stages']! as Map;
      expect(
        stored[crisisFirstStage],
        containsAll(['enemy_patrt_5', 'enemy_sotiab_3']),
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('$label shows the help and the map', (tester) async {
      final stages = FakeCrisisStageService();
      await pumpCrisis(tester, size: size, location: path, stages: stages);
      await tester.tap(crisisKey('crisis-help'));
      await tester.pumpAndSettle();
      expect(find.text(_t('crisis.help.estimate')), findsOneWidget);
      await tester.tap(find.byTooltip(_t('kit.viewer.close')));
      await tester.pumpAndSettle();

      await tester.tap(crisisKey('crisis-map'));
      await tester.pumpAndSettle();
      expect(toolTopLocation(tester), crisisMapPath(crisisFirstStage));
      expect(find.text(_t('crisis.map.note')), findsOneWidget);
      final source = tester
          .widget<StageDetailBody>(find.byType(StageDetailBody))
          .source as LevelSource;
      expect(source.ref.levelId, 'Obt/Recalrune/level_recalrune_01-01');
      expect(source.ref.title, '#애국자의 죽음');
      expect(source.ref.source, isNull);
      expect(tester.takeException(), isNull);
    });

    testWidgets('$label lists every enemy without the index', (tester) async {
      await pumpCrisis(
        tester,
        size: size,
        location: path,
        packs: crisisPacks(RegionCode.kr, withIndex: false),
      );
      // No enemy shows that this one is on, so its text has to.
      await _tap(tester, 'crisis-contract-enemy_sotiab_3');
      await _openResults(tester);
      expect(find.text(_t('crisis.enemies.noIndex')), findsOneWidget);
      expect(crisisKey('crisis-enemy-enemy_1109_uabone_2'), findsOneWidget);
      expect(find.textContaining('×'), findsNothing);
      final contract = crisisFixtureData(RegionCode.kr)
          .find(crisisFirstStage)!
          .$2
          .contract('enemy_sotiab_3')!;
      expect(
        find.descendant(
          of: crisisKey('crisis-texts'),
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is CrisisText && widget.text == contract.description,
          ),
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('the results of a phone come back where they were scrolled to',
      (tester) async {
    final stages = FakeCrisisStageService();
    await pumpCrisis(
      tester,
      size: crisisSizes.first.$2,
      location: path,
      stages: stages,
    );
    const results = PageStorageKey('crisis-results');
    double offset() => tester
        .state<ScrollableState>(
          find
              .descendant(
                of: find.byKey(results),
                matching: find.byType(Scrollable),
              )
              .first,
        )
        .position
        .pixels;

    await _openResults(tester);
    await tester.drag(find.byKey(results), const Offset(0, -700));
    await tester.pumpAndSettle();
    final before = offset();
    expect(before, greaterThan(500));

    await tester.tap(crisisKey('crisis-tab-contracts'));
    await tester.pumpAndSettle();
    expect(find.byKey(results), findsNothing);
    await tester.tap(crisisKey('crisis-tab-results'));
    // Already in the first frame, with no loading panel between.
    await tester.pump();
    expect(crisisKey('crisis-enemies'), findsOneWidget);
    expect(offset(), before);
    await tester.pumpAndSettle();
    expect(offset(), before);
    expect(stages.refs, hasLength(1));
  });

  testWidgets('a stage without a level file keeps its contracts',
      (tester) async {
    await pumpCrisis(
      tester,
      size: crisisSizes.last.$2,
      location: crisisStagePath('level_recalrune_01-04'),
    );
    expect(find.text(_t('stages.noLevel')), findsOneWidget);
    expect(crisisKey('crisis-contract-base'), findsOneWidget);
  });

  testWidgets('the level of an unreleased season is that of its region',
      (tester) async {
    final stages = FakeCrisisStageService();
    await pumpCrisis(
      tester,
      size: crisisSizes.last.$2,
      region: RegionCode.tw,
      location: crisisStagePath('level_recalrune_02-01'),
      stages: stages,
    );
    expect(stages.refs.single.source, RegionCode.cn);
  });

  testWidgets('a stored choice is back, and can be reset', (tester) async {
    final user = UserDataService(HomeMemoryUserDataRepository());
    await user.writeToolState('crisis', {
      'stages': {
        crisisFirstStage: [
          'gone',
          'enemy_leveltype_attribute_b',
          'char_cost_2',
          'char_groatk_2',
          'char_groatk_3',
        ],
        'level_recalrune_01-02': 'broken',
      },
    });
    await pumpCrisis(
      tester,
      size: crisisSizes.last.$2,
      location: path,
      userData: user,
    );
    expect(_score(tester), '4');

    await tester.tap(crisisKey('crisis-reset'));
    await tester.pumpAndSettle();
    expect(_score(tester), '0');
    final reset = tester.widget<RdIconButton>(crisisKey('crisis-reset'));
    expect(reset.onPressed, isNull);

    // No point, but a choice all the same.
    await _tap(tester, 'crisis-contract-enemy_leveltype_attribute_b');
    expect(_score(tester), '0');
    expect(
      tester.widget<RdIconButton>(crisisKey('crisis-reset')).onPressed,
      isNotNull,
    );
  });

  testWidgets('an enemy opens its page, the source stage too', (tester) async {
    await pumpCrisis(tester, size: crisisSizes.last.$2, location: path);
    expect(crisisKey('crisis-original'), findsOneWidget);
    final boss = crisisKey('crisis-enemy-enemy_1506_patrt');
    expect(tester.widget<InkWell>(boss).onTap, isNotNull);
    // One the region's list lacks has no page.
    final other = crisisKey('crisis-enemy-enemy_1077_sotihd');
    expect(tester.widget<InkWell>(other).onTap, isNull);
  });

  testWidgets('an unknown stage leads back to the seasons', (tester) async {
    await pumpCrisis(
      tester,
      size: crisisSizes.last.$2,
      location: crisisStagePath('nothing'),
    );
    await tester.tap(find.text(_t('crisis.missing.action')));
    await tester.pumpAndSettle();
    expect(toolLocation(tester), crisisTool.path);
  });

  group('a text', () {
    test('has its numbers, and no braces for one that is unknown', () {
      final segments = crisisSegments(
        '生命值<@recalrune.nag>+{max_hp:0%}</>，<@recalrune.pos>{gone}</>x',
        const {'max_hp': 1.5},
      );
      expect(segments.join(), contains('150%'));
      expect(segments.join(), isNot(contains('{')));
      final nag = segments.whereType<RichHighlightRun>().first;
      expect(nag.color, RdColors.danger.toARGB32());
    });
  });

  test('a number on the side of the player names whom it is for', () {
    expect(
      crisisNumberText(
        _i18n,
        const HologramNumber(
          kind: HologramEffectKind.costFactor,
          value: 2,
          professions: ['Medic'],
        ),
      ),
      '${_i18n.profession('Medic')} ×2',
    );
    expect(
      crisisNumberText(
        _i18n,
        const HologramNumber(
          kind: HologramEffectKind.exclude,
          position: 'RANGED',
        ),
      ),
      _t('crisis.position.RANGED'),
    );
    expect(
      crisisNumberText(
        _i18n,
        const HologramNumber(kind: HologramEffectKind.redeployAdd, value: 200),
      ),
      _t('crisis.seconds', {'value': '+200'}),
    );
  });
}
