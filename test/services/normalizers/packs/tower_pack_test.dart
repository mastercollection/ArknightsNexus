import 'dart:convert';

import 'package:arknight_nexus/core/errors/app_failure.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/packs/pack_spec.dart';
import 'package:arknight_nexus/domain/packs/tower.dart';
import 'package:arknight_nexus/raw_models/medal_table.dart';
import 'package:arknight_nexus/services/normalizers/packs/tower_pack.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fixtures/packs/tower/tower_fixture.dart';

void main() {
  late TowerData data;

  setUpAll(() {
    data = towerFixtureData();
  });

  Object rewards(List<TowerReward> list) =>
      [for (final reward in list) (reward.itemId, reward.count)];

  group('the tower spec', () {
    test('is enabled and reads the regions ahead', () {
      expect(towerPack.id, 'tower');
      expect(towerPack.enabled, isTrue);
      expect(towerPack.sourceRegions(RegionCode.cn), isEmpty);
      expect(
        towerPack.sourceRegions(RegionCode.kr),
        [RegionCode.en, RegionCode.cn],
      );
    });

    test('gives one unsharded pack that survives its own encoding', () {
      final shards = towerPack.normalize(towerFixtureInput());
      expect(shards.keys, ['']);

      final json = jsonEncode(towerPack.encode(shards['']!));
      final decoded =
          towerPack.decode(jsonDecode(json) as Map<String, Object?>);
      expect(jsonEncode(towerPack.encode(decoded)), json);
    });

    test('fails on a table without the areas', () {
      final input = towerFixtureInput();
      final broken = PackInput(
        region: input.region,
        version: input.version,
        tables: {...input.tables, 'climb_tower_table.json': const {}},
      );

      expect(() => towerPack.normalize(broken), throwsA(isA<ParseFailure>()));
    });
  });

  group('an area', () {
    test('has its texts, boss, card and one copy of each curse card', () {
      final tower = data.tower('tower_n_09')!;

      expect(tower.name, '알스테리 디저트 제작 플랫폼');
      expect(tower.client, '알스테리 수도원');
      expect(tower.isTraining, isFalse);
      expect(tower.unreleasedSource, isNull);
      expect(tower.dangerText, contains('적의 HP, 공격력, 방어력 증가'));
      expect(tower.emergencyText, contains('긴급 보급 조건'));
      expect(tower.bossId, 'enemy_6015_ictruck');
      expect(tower.bossName, isNotEmpty);
      expect(data.card(tower.cardId)!.name, '오버플로우 컨버터');
      expect(tower.curseCardIds, ['cursecard_01']);
      expect(data.curseCard('cursecard_01')!.name, isNotEmpty);
    });

    test('pairs every floor with its emergency version', () {
      final floors = data.tower('tower_n_09')!.floors;

      expect([for (final floor in floors) floor.number], [1, 2, 3, 4, 5, 6]);
      expect(
        [for (final floor in floors) floor.kind],
        [
          TowerFloorKind.normal,
          TowerFloorKind.normal,
          TowerFloorKind.high,
          TowerFloorKind.normal,
          TowerFloorKind.normal,
          TowerFloorKind.boss,
        ],
      );
      expect(floors.first.normal.stageId, 'lt_09_01');
      expect(floors.first.emergency!.stageId, 'lt_09_01_ex');
      expect(
        [for (final floor in floors) floor.normal.danger],
        [0, 1, 2, 3, 4, 5],
      );
      expect(
        [for (final floor in floors) floor.emergency!.danger],
        [2, 3, 4, 5, 6, 7],
      );
    });

    test('keeps the drops of both versions of a floor', () {
      final floor = data.tower('tower_n_09')!.floors[1];

      Object drops(TowerStage stage) =>
          [for (final drop in stage.drops) (drop.itemId, drop.min, drop.max)];
      expect(
        drops(floor.normal),
        [('mod_update_token_1', 3, 3), ('mod_update_token_2', 1, 1)],
      );
      expect(
        drops(floor.emergency!),
        [('mod_update_token_1', 6, 6), ('mod_update_token_2', 2, 2)],
      );
    });

    test('takes the danger line out of a floor\'s description', () {
      final floor = data.tower('tower_n_09')!.floors.first;

      expect(floor.normal.description, isNotEmpty);
      expect(floor.normal.description, isNot(contains('<color')));
      // The same words are not stored twice.
      expect(floor.emergency!.description, isEmpty);
      expect(
        floor.descriptionOf(emergency: true),
        floor.descriptionOf(emergency: false),
      );
    });

    test('has the first-clear ladder', () {
      final ladder = data.tower('tower_n_09')!.ladder;

      expect([for (final step in ladder) step.floor], [1, 2, 3, 4, 5, 6]);
      expect(rewards(ladder.first.rewards), [('mod_update_token_1', 2)]);
      expect(rewards(ladder.last.rewards), [
        ('mod_update_token_1', 10),
        ('mod_update_token_2', 3),
        ('mod_unlock_token', 2),
      ]);
    });

    test('has its three medals told apart by the unlock flags', () {
      final medals = data.tower('tower_n_09')!.medals;

      expect(
        [for (final medal in medals) (medal.id, medal.kind, medal.hidden)],
        [
          ('medal_tower_complete_09', TowerMedalKind.clear, false),
          ('medal_hardtower_complete_09', TowerMedalKind.emergency, false),
          ('medal_hidden_tower_09', TowerMedalKind.perfect, true),
        ],
      );
      expect(medals.first.obtain, '[알스테리 디저트 제작 플랫폼] 완료');
    });

    test('a training ground has no emergency version, reward or medal', () {
      final tower = data.tower('tower_tr_01')!;

      expect(tower.isTraining, isTrue);
      expect(tower.hasEmergency, isFalse);
      expect(tower.floors, isNotEmpty);
      expect(tower.floors.first.normal.drops, isEmpty);
      expect(tower.ladder, isEmpty);
      expect(tower.medals, isEmpty);
      expect(tower.bossId, isNull);
    });
  });

  group('cards and equipment', () {
    test('a card has its two auxiliary modules', () {
      final card = data.card('card_01')!;

      expect(card.isSeasonCard, isTrue);
      expect(card.name, '에기르 오실로스코프');
      expect(card.description, contains('<color=#FF4200>패시브 효과:</color>'));
      expect(
        [for (final module in card.modules) module.name],
        ['강습 회로 칩', '매복 회로 칩'],
      );
      expect(data.card('card_tower_09')!.towerId, 'tower_n_09');
    });

    test('season cards come before area cards', () {
      final released = [
        for (final card in data.cards)
          if (card.unreleasedSource == null) card.isSeasonCard,
      ];
      expect(released.lastIndexOf(true), lessThan(released.indexOf(false)));
    });

    test('every class has equipment A, the default, and B', () {
      expect(data.equipment, hasLength(16));
      final vanguard = [
        for (final entry in data.equipment)
          if (entry.profession == 'Vanguard') entry,
      ];
      expect([for (final entry in vanguard) entry.type], ['A', 'B']);
      expect([for (final entry in vanguard) entry.isDefault], [true, false]);
    });
  });

  group('seasons', () {
    test('have dates, areas, cards and missions', () {
      final season = data.seasons.firstWhere((season) => season.number == 11);

      expect(season.name, '추억 보안 파견');
      expect((season.start, season.end), (1792090800, 1802717999));
      expect(season.towerIds, ['tower_n_09', 'tower_n_11']);
      expect(season.returningTowerIds, {'tower_n_09', 'tower_n_11'});
      expect(season.cardIds, ['card_04', 'card_05']);
      expect(season.missions, hasLength(3));
      expect(season.missions.first.description, '알스테리 디저트 제작 플랫폼 클리어');
      expect(
        rewards(season.missions.first.rewards),
        [('30054', 2), ('4001', 20000)],
      );
    });

    test('run from their first to their last second', () {
      const start = 1792090800;
      const end = 1802717999;

      expect(data.runningSeason(start - 1), isNull);
      expect(data.runningSeason(start)!.number, 11);
      expect(data.runningSeason(end)!.number, 11);
      expect(data.runningSeason(end + 1), isNull);
    });

    test('a season of a region ahead is to come whatever its dates', () {
      final season = data.seasons.last;

      expect((season.number, season.unreleasedSource), (12, 'cn'));
      expect(season.periodAt(season.start + 1), TowerSeasonPeriod.upcoming);
      expect(data.runningSeason(season.start + 1)?.number, isNot(12));
    });
  });

  group('what a region ahead has', () {
    test('is added with its source, and the region\'s own entries win', () {
      final ahead = data.tower('tower_n_21')!;

      expect(data.towers.last, same(ahead));
      expect(ahead.unreleasedSource, 'cn');
      expect(ahead.name, '日达诺夫园区');
      expect(ahead.bossName, '“枯槁者”维奇科');
      expect(data.card(ahead.cardId)!.unreleasedSource, 'cn');
      expect(data.tower('tower_n_09')!.name, '알스테리 디저트 제작 플랫폼');
      expect(data.card('card_05')!.unreleasedSource, isNull);
    });

    test('has real line breaks where CN writes them out', () {
      final ahead = data.tower('tower_n_21')!;

      expect(ahead.dangerText, contains('\n'));
      expect(jsonEncode(ahead.toJson()), isNot(contains(r'\\n')));
      expect(
        [for (final floor in ahead.floors) floor.normal.danger],
        [0, 1, 2, 3, 4, 5],
      );
    });

    test('is absent without a source', () {
      final alone = towerFixtureData(withSource: false);

      expect(alone.tower('tower_n_21'), isNull);
      expect(alone.seasons.last.number, 11);
    });

    test('does not bring back an area this region dropped', () {
      final input = towerFixtureInput();
      final own = jsonDecode(jsonEncode(input.tables)) as Map<String, Object?>;
      final table = own['climb_tower_table.json']! as Map<String, Object?>;
      (table['towers']! as Map).remove('tower_n_09');

      final result = towerPack.normalize(
        PackInput(
          region: input.region,
          version: input.version,
          tables: own.cast<String, Map<String, Object?>>(),
          sources: input.sources,
        ),
      )['']!;

      expect(result.tower('tower_n_09'), isNull);
      expect(result.tower('tower_n_21'), isNotNull);
    });
  });

  group('retired areas', () {
    test('keep the medals the table still lists', () {
      expect(data.retiredMedals.keys, ['tower_n_01']);
      expect(
        [for (final medal in data.retiredMedals['tower_n_01']!) medal.kind],
        [TowerMedalKind.clear, TowerMedalKind.perfect],
      );
    });

    test('are those numbered before the first area of the table', () {
      expect(data.isRetired('tower_n_01'), isTrue);
      expect(data.isRetired('tower_n_04'), isTrue);
      expect(data.isRetired('tower_n_05'), isFalse);
      // In a stage table newer than this pack.
      expect(data.isRetired('tower_n_22'), isFalse);
      expect(data.isRetired('tower_tr_01'), isFalse);
      expect(data.isRetired('main_01'), isFalse);
    });
  });

  test('the caps and the game\'s own rule texts', () {
    expect(
      rewards(data.rules.caps),
      [('mod_update_token_1', 60), ('mod_update_token_2', 24)],
    );
    expect(data.rules.ladderText, '한 차례의 작전에서 {0}단계 달성');
    expect(data.rules.moduleText, isNotEmpty);
  });

  group('splitTowerDanger', () {
    test('takes the level with the line break inside or after the tag', () {
      expect(
        splitTowerDanger('<color=#FF4200>초기 위험 등급: 3\n</color>설명'),
        (3, '설명'),
      );
      expect(
        splitTowerDanger(
          '<color=#FF4200>Initial Danger Level: 12</color>\nText',
        ),
        (12, 'Text'),
      );
      expect(
        splitTowerDanger(r'<color=#FF4200>初始险情等级：0\n</color>说明'),
        (0, '说明'),
      );
    });

    test('leaves any other text whole', () {
      expect(splitTowerDanger('설명 3'), (null, '설명 3'));
      expect(
        splitTowerDanger('<color=#FF4200>효과:</color> 3'),
        (null, '<color=#FF4200>효과:</color> 3'),
      );
      expect(splitTowerDanger(''), (null, ''));
    });
  });

  group('the medal table', () {
    late RawMedalTable medals;

    setUpAll(() {
      medals = RawMedalTable.fromJson(
        towerFixtureTables('kr')['medal_table.json']!,
      );
    });

    RawMedal medal(String id) =>
        medals.medals.singleWhere((medal) => medal.id == id);

    test('reads medals of any subject', () {
      final level = medal('medal_player_lv_01');

      expect(level.name, '노력가의 훈장 I');
      expect(level.obtain, '계정 레벨 50 달성');
      expect(level.params, ['50']);
      expect(level.rarity, 'T1');
      expect(level.template, isNotEmpty);
      expect(level.isHidden, isFalse);
      expect(medal('medal_hidden_tower_09').isHidden, isTrue);
    });

    test('reads a medal without template, obtain text or parameters', () {
      // The table writes the empty parameter list as `{}`.
      final complete = medal('medal_stage_complete_01');

      expect(complete.template, isEmpty);
      expect(complete.obtain, isEmpty);
      expect(complete.params, isEmpty);
      expect(complete.preMedalIds, isNotEmpty);
    });

    test('reads the types and the sets some of them have', () {
      expect(medals.types['towerMedal']!.name, '보안 파견 훈장');
      expect(medals.types['towerMedal']!.groups, isEmpty);

      final group = medals.types['activityMedal']!.groups.single;
      expect(group.id, 'medalGroupActivity11d0');
      expect(group.name, '월루몽드 훈장 세트');
      expect(group.medalIds, hasLength(11));
    });
  });
}
