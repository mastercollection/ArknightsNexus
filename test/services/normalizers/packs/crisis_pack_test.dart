import 'dart:convert';

import 'package:arknight_nexus/core/errors/app_failure.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/packs/crisis.dart';
import 'package:arknight_nexus/raw_models/crisis_recal_rune.dart';
import 'package:arknight_nexus/raw_models/medal_table.dart';
import 'package:arknight_nexus/services/normalizers/packs/crisis_pack.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fixtures/packs/crisis/crisis_fixture.dart';

void main() {
  late CrisisData kr;
  late CrisisData cn;
  late CrisisData tw;
  late CrisisData en;

  setUpAll(() {
    kr = crisisFixtureData(RegionCode.kr);
    cn = crisisFixtureData(RegionCode.cn);
    tw = crisisFixtureData(RegionCode.tw);
    en = crisisFixtureData(RegionCode.en);
  });

  HologramStage stage(CrisisData data, String id) =>
      data.find('level_recalrune_$id')!.$2;
  HologramContract contract(CrisisData data, String stageId, String id) =>
      stage(data, stageId).contract(id)!;

  group('the crisis spec', () {
    test('is enabled and reads CN', () {
      expect(crisisPack.id, 'crisis');
      expect(crisisPack.enabled, isTrue);
      expect(crisisPack.sourceRegions(RegionCode.cn), isEmpty);
      for (final region in RegionCode.values) {
        if (region != RegionCode.cn) {
          expect(crisisPack.sourceRegions(region), [RegionCode.cn]);
        }
      }
    });

    test('gives one unsharded pack that survives its own encoding', () {
      final shards = crisisPack.normalize(crisisFixtureInput(RegionCode.kr));
      expect(shards.keys, ['']);

      final json = jsonEncode(crisisPack.encode(shards['']!));
      final decoded =
          crisisPack.decode(jsonDecode(json) as Map<String, Object?>);
      expect(jsonEncode(crisisPack.encode(decoded)), json);
    });

    test('fails when no region has a season', () {
      expect(
        () => crisisPack.normalize(
          crisisFixtureInput(RegionCode.kr, withSource: false),
        ),
        throwsA(isA<ParseFailure>()),
      );
    });

    test('finds a stage by its id only', () {
      expect(kr.find('level_recalrune_02-03')!.$1.number, 2);
      expect(kr.find('level_recalrune_09-01'), isNull);
    });
  });

  group('the seasons', () {
    test('are listed newest first with their four stages', () {
      for (final data in [kr, cn, tw, en]) {
        expect([for (final season in data.seasons) season.number], [2, 1]);
        for (final season in data.seasons) {
          expect(season.stages, hasLength(4));
        }
      }
      expect(cn.seasons.last.start, 1756368000);
    });

    test('have no label in the region they are from', () {
      for (final season in cn.seasons) {
        expect(season.source, isNull);
        expect(season.unreleased, isFalse);
      }
      expect(tw.seasons.last.source, isNull);
      expect(tw.seasons.last.start, 1772092800);
    });

    test('are texts from CN where the region has their medals', () {
      for (final data in [kr, en]) {
        for (final season in data.seasons) {
          expect(season.source, 'cn');
          expect(season.unreleased, isFalse);
        }
      }
    });

    test('are unreleased where the region lacks their medals', () {
      expect(tw.seasons.first.source, 'cn');
      expect(tw.seasons.first.unreleased, isTrue);
    });

    test('have a medal of their own and two per stage', () {
      for (final season in kr.seasons) {
        expect(season.medals, hasLength(9));
        expect(season.medals.first.stageId, isNull);
        for (final stage in season.stages) {
          expect(
            [for (final medal in season.medalsOf(stage.id)) medal.score],
            [8, 15],
          );
        }
      }
      final medals = kr.seasons.last.medals;
      expect(
        {
          for (final medal in medals)
            if (medals.first.needs.contains(medal.id)) medal.score,
        },
        {15},
      );
      expect(medals.first.needs, hasLength(4));
      expect(medals.first.name, '첫 번째 매트릭스 훈장');
      expect(medals[1].obtain, '#애국자의 죽음에서 평점 8 획득');
      // Season 2 has not reached TW, so its medals are those of CN.
      expect(tw.seasons.first.medals.first.name, '第二矩阵奖章');
    });
  });

  group('a stage', () {
    test('has the name the medals of the region give it', () {
      expect(stage(kr, '01-01').title, '#애국자의 죽음');
      expect(stage(kr, '02-01').title, '#소생, 떠오른 꿈나라');
      expect(stage(kr, '02-03').title, '#얼음 감옥 작전-3');
      expect(stage(en, '01-01').title, startsWith('#'));
      expect(stage(en, '01-01').title, isNot(contains('Score')));
      expect(stage(cn, '01-01').title, '#爱国者之死');
      expect(stage(tw, '02-01').title, '#苏醒，浮出梦乡');
    });

    test('names the stage it is modelled on and the scores for medals', () {
      final first = stage(kr, '01-01');
      expect(first.code, '7-18');
      expect(first.levelId, 'Obt/Recalrune/level_recalrune_01-01');
      expect(first.medalScores, [8, 15]);
      expect(first.description, isNotEmpty);
      expect(first.description, isNot(contains(r'\n')));
    });

    test('lists its contracts in the order of the game', () {
      expect(
        [
          for (final season in cn.seasons.reversed)
            for (final stage in season.stages) stage.contracts.length,
        ],
        [17, 17, 27, 20, 22, 20, 20, 21],
      );
      expect(stage(cn, '01-01').contracts.first.id, 'base');
    });
  });

  group('the names of enemies in a text', () {
    test('are those of the region, and everything else stays', () {
      final text = contract(kr, '01-01', 'enemy_patrt_5').description;
      expect(text, contains('<패트리어트>生命值<@recalrune.nag>+200%</>'));
      expect(text, isNot(contains('爱国者')));
      expect(
        contract(cn, '01-01', 'enemy_patrt_5').description,
        contains('<爱国者>'),
      );
    });

    test('are not touched in a season of the region itself', () {
      expect(
        contract(tw, '01-01', 'enemy_sotiab_3').description,
        isNot(contains('敌')),
      );
    });
  });

  group('a contract', () {
    test('keeps its score, its group and whether it is mandatory', () {
      final base = contract(kr, '01-01', 'base');
      expect((base.score, base.group, base.essential), (0, null, true));
      final group = contract(kr, '01-01', 'enemy_leveltype_attribute_b');
      expect((group.group, group.essential), ('enemy_leveltype', true));
      final free = contract(kr, '01-01', 'enemy_patrt_5');
      expect((free.score, free.essential), (5, false));
    });

    test('fills a placeholder from the first effect that has its key', () {
      final duholy = contract(kr, '01-04', 'enemy_duholydushdo_a_3');
      expect(duholy.description, contains('{max_hp:0%}'));
      // A later effect of the contract has 0.8.
      expect(duholy.values['max_hp'], 1.5);
    });

    test('keeps only the numbers its text asks for', () {
      expect(contract(kr, '01-01', 'enemy_patrt_5').values, isEmpty);
    });
  });

  group('an effect', () {
    HologramEffect effect(
      String key, {
      Map<String, Object?> selector = const {},
      Map<String, Object?> values = const {},
    }) =>
        hologramEffectsOf(
          RawRecalRuneEffect.fromJson({
            'key': key,
            'selector': selector,
            'blackboard': [
              for (final MapEntry(:key, :value) in values.entries)
                {
                  'key': key,
                  'value': value is num ? value : 0.0,
                  if (value is String) 'valueStr': value,
                },
            ],
          }),
        ).single;

    test('changes the enemies it names, or those of a rank', () {
      final [
        base,
        ...,
      ] = contract(kr, '01-01', 'base').effects;
      expect(base.kind, HologramEffectKind.enemyPart);
      expect(base.stats, {'maxHp': 1, 'atk': 0.25});
      expect(base.isFor('enemy_1', 'NORMAL'), isTrue);

      final ranks = contract(kr, '01-01', 'enemy_leveltype_attribute_b');
      expect(ranks.effects, hasLength(2));
      expect(ranks.effects.first.kind, HologramEffectKind.enemyFactor);
      expect(ranks.effects.last.kind, HologramEffectKind.enemyAdd);
      expect(ranks.effects.first.isFor('enemy_1', 'BOSS'), isTrue);
      expect(ranks.effects.first.isFor('enemy_1', 'ELITE'), isFalse);

      final named = contract(kr, '01-01', 'enemy_sotidm_3').effects.first;
      expect(named.enemies, ['enemy_1084_sotidm', 'enemy_1082_soticn']);
    });

    test('follows the filters of the selector', () {
      final only = effect(
        'enemy_attribute_mul',
        selector: {
          'enemyIdFilter': ['enemy_1'],
          'enemyIdExcludeFilter': ['enemy_2'],
          'enemyLevelTypeFilter': ['ELITE'],
        },
        values: {'atk': 2},
      );
      expect(only.isFor('enemy_1', 'ELITE'), isTrue);
      expect(only.isFor('enemy_1', 'NORMAL'), isFalse);
      expect(only.isFor('enemy_2', 'ELITE'), isFalse);

      // One the pack does not know: no number, the text has to say it.
      final unknown = effect(
        'enemy_attribute_mul',
        selector: {
          'mapTagFilter': ['x'],
        },
        values: {'atk': 2},
      );
      expect(unknown.kind, HologramEffectKind.other);
      expect(unknown.onEnemies, isTrue);
    });

    test('scales the attack range', () {
      final range = effect('enemy_attackradius_mul', values: {'scale': 1.5});
      expect(range.kind, HologramEffectKind.enemyFactor);
      expect(range.stats, {'rangeRadius': 1.5});
    });

    test('that sets no enemy stat is left to the text', () {
      final taunt = effect(
        'enemy_attribute_add',
        values: {'enemy': 'trap_086_larva', 'taunt_level': 1},
      );
      expect(taunt.kind, HologramEffectKind.other);
      final talent = effect(
        'enemy_talent_blackb_add',
        values: {'polluteddie.polluted_damage_low': 1},
      );
      expect(talent.talents, ['polluteddie.polluted_damage_low']);
      expect(talent.onEnemies, isTrue);
      expect(
        effect(
          'env_gbuff_new_with_verify',
          selector: {'professionMask': 1023},
          values: {'key': 'x'},
        ).onEnemies,
        isFalse,
      );
    });

    test('replaces an enemy or switches a group', () {
      final replace = contract(kr, '01-02', 'enemy_replace_laxe_2').effects;
      expect(
        replace.any(
          (effect) =>
              effect.kind == HologramEffectKind.enemyReplace &&
              effect.from == 'enemy_1034_laxe' &&
              effect.to == 'enemy_1339_bhrgrd',
        ),
        isTrue,
      );
      final groups = contract(kr, '01-01', 'enemy_sotiab_3').effects;
      expect(groups[0].groups, ['sotiab2']);
      expect(groups[0].kind, HologramEffectKind.groupsOn);
      expect(groups[1].groups, ['sotiab1']);
      expect(groups[1].kind, HologramEffectKind.groupsOff);
    });

    test('names the classes and the tiles it is for', () {
      final exclude = contract(kr, '01-01', 'char_exclude_medic_2').effects;
      expect(exclude.single.kind, HologramEffectKind.exclude);
      expect(exclude.single.professions, ['Medic']);

      final cost = contract(kr, '01-02', 'char_exclude_vansni_2').effects;
      expect(cost.single.kind, HologramEffectKind.costFactor);
      expect(cost.single.value, 2);
      expect(cost.single.professions, ['Sniper', 'Vanguard']);

      final ranged = contract(kr, '01-02', 'char_exclude_highland').effects;
      expect(ranged.single.professions, isEmpty);
      expect(ranged.single.position, 'RANGED');

      expect(
        effect(
          'global_forbid_location',
          values: {'location': '(3,2)|(4,10)|(3,2)'},
        ).tiles,
        ['3,2', '4,10'],
      );
    });
  });

  group('the names of the stages in the medals', () {
    RawMedal medal(String stageId, String score, String text) => RawMedal(
          id: '$stageId-$score',
          template: 'RecalRuneStageScoreSome',
          params: ['season', stageId, score],
          obtain: text,
        );

    test('are what stands between # and the common end', () {
      expect(
        hologramStageTitles([
          medal('a', '8', '#愛国者の死で評価値8を獲得。'),
          medal('b', '8', '#特殊戦演習で評価値8を獲得。'),
        ]),
        {'a': '#愛国者の死', 'b': '#特殊戦演習'},
      );
    });

    test('are unknown when the end cannot be told', () {
      expect(hologramStageTitles([medal('a', '8', '#A in 8')]), isEmpty);
      expect(hologramStageTitles([medal('a', '8', 'no sign')]), isEmpty);
    });
  });
}
