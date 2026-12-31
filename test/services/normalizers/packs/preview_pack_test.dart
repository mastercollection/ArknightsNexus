import 'dart:convert';

import 'package:arknight_nexus/core/errors/app_failure.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/packs/preview.dart';
import 'package:arknight_nexus/services/normalizers/packs/preview_pack.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fixtures/packs/preview/preview_fixture.dart';

void main() {
  test('reads the regions ahead: EN, then CN, and nobody for CN', () {
    expect(previewPack.id, 'preview');
    expect(previewPack.enabled, isTrue);
    expect(previewPack.sourceRegions(RegionCode.cn), isEmpty);
    expect(previewPack.sourceRegions(RegionCode.en), [RegionCode.cn]);
    for (final region in [RegionCode.kr, RegionCode.jp, RegionCode.tw]) {
      expect(
        previewPack.sourceRegions(region),
        [RegionCode.en, RegionCode.cn],
      );
    }
  });

  test('CN has no pack', () {
    expect(
      previewPack.normalize(previewFixtureInput(region: RegionCode.cn)),
      isEmpty,
    );
  });

  test('has one shard per part, each with its own part only', () {
    final shards = previewPack.normalize(previewFixtureInput());

    expect(shards.keys, unorderedEquals(PreviewShard.all));
    const part = {
      PreviewShard.enemies: 'enemies',
      PreviewShard.stages: 'stages',
      PreviewShard.items: 'items',
      PreviewShard.modules: 'modules',
      PreviewShard.recruit: 'recruitAdded',
      PreviewShard.terms: 'terms',
      PreviewShard.devices: 'devices',
    };
    for (final MapEntry(key: shard, value: data) in shards.entries) {
      expect(data.bySource.keys, ['en', 'cn'], reason: shard);
      expect(
        {
          for (final content in data.bySource.values) ...content.toJson().keys,
        },
        {part[shard]},
        reason: shard,
      );
      final json = jsonEncode(previewPack.encode(data));
      final decoded = previewPack.decode(
        jsonDecode(json) as Map<String, Object?>,
      );
      expect(jsonEncode(previewPack.encode(decoded)), json, reason: shard);
    }
  });

  test('a region with nothing ahead of it still has every shard', () {
    // CN's own tables on both sides.
    final shards = previewPack.normalize(
      previewFixtureInput(
        region: RegionCode.en,
        change: (tables) =>
            tables[RegionCode.en] = previewFixtureTables(RegionCode.cn),
      ),
    );

    expect(shards.keys, unorderedEquals(PreviewShard.all));
    for (final data in shards.values) {
      expect(data.bySource.keys, ['cn']);
      expect(data.bySource['cn']!.toJson(), isEmpty);
    }
  });

  group('for TW', () {
    test('an enemy comes from the first region that has it', () {
      final data = previewFixtureShard(PreviewShard.enemies);

      expect(
        {
          for (final MapEntry(:key, :value) in data.bySource.entries)
            key: [for (final enemy in value.enemies) enemy.enemyId],
        },
        {
          // CN has the first one too.
          'en': ['enemy_2133_shdopl', 'enemy_2134_shrshep'],
          'cn': ['enemy_10184_pppsbr'],
        },
      );
      final hollow = data.enemy('enemy_2133_shdopl')!;
      expect(hollow.name, 'Null');
      expect(hollow.enemyIndex, 'BF0');
      expect(hollow.levels[0]!.maxHp, 5000);
      expect(data.enemy('enemy_10184_pppsbr')!.name, '滴答冰淇淋');
      expect(data.enemy('enemy_1007_slime'), isNull);
      // What the badge beside such an enemy names.
      expect(data.sourceOfEnemy('enemy_2133_shdopl'), 'en');
      expect(data.sourceOfEnemy('enemy_10184_pppsbr'), 'cn');
      expect(data.sourceOfEnemy('enemy_1007_slime'), isNull);
    });

    test('texts are cleaned like those of the snapshot', () {
      final input = previewFixtureInput();
      final before = jsonEncode(input.sources[RegionCode.cn]!.tables);
      // The table writes the break as a carriage return and a line feed.
      expect(before, contains(r'阻止不了它滴在手上。\r\n'));
      expect(before, contains(r'带走每一滴眼泪。\\n'));

      final enemy = previewFixtureShard(PreviewShard.enemies, input: input)
          .enemy('enemy_10184_pppsbr')!;
      final stage = previewFixtureShard(PreviewShard.stages, input: input)
          .bySource['cn']!
          .stages
          .single;

      expect(enemy.description, contains('阻止不了它滴在手上。\n可能出现在'));
      expect(enemy.description, isNot(contains('\r')));
      expect(stage.description, contains('带走每一滴眼泪。\n<@rolv.rem>'));
      expect(stage.description, isNot(contains(r'\n')));
      // The tables are the other packs' as well.
      expect(jsonEncode(input.sources[RegionCode.cn]!.tables), before);
    });

    test('the stages of a zone the game does not show are left out', () {
      final input = previewFixtureInput(
        change: (tables) {
          final cn = tables[RegionCode.cn]!;
          final stages = cn['stage_table.json']!['stages']! as Map;
          stages['act53side_sp01'] = {
            ...stages['act56side_01'] as Map,
            'stageId': 'act53side_sp01',
            'code': 'TO-P-1',
            'zoneId': 'act53side_zone4',
          };
          (cn['zone_table.json']!['zones']! as Map)['act53side_zone4'] = {
            'zoneID': 'act53side_zone4',
            'type': 'ACTIVITY',
            'zoneNameSecond': 'RPG关卡（不展示）',
          };
        },
      );

      expect(
        [
          for (final stage in previewFixtureShard(
            PreviewShard.stages,
            input: input,
          ).bySource['cn']!.stages)
            stage.stageId,
        ],
        ['act56side_01'],
      );
    });

    test('a stage brings its zone and its level file', () {
      final data = previewFixtureShard(PreviewShard.stages);

      expect(
        {
          for (final MapEntry(:key, :value) in data.bySource.entries)
            key: [
              for (final stage in value.stages)
                (stage.stageId, stage.code, stage.zoneName, stage.levelId),
            ],
        },
        {
          'en': [
            (
              'act21mini_01',
              'BD-1',
              'Pain of Growth',
              'Activities/act21mini/level_act21mini_01',
            ),
          ],
          'cn': [
            (
              'act56side_01',
              'DS-1',
              '美梦时间',
              'Activities/act56side/level_act56side_01',
            ),
          ],
        },
      );
    });

    test('an item is new when the item table lacks it', () {
      final data = previewFixtureShard(PreviewShard.items);

      expect(
        [for (final item in data.bySource['en']!.items) item.itemId],
        containsAll(['rogue_6_token_grow']),
      );
      expect(
        [
          for (final item in data.bySource['cn']!.items)
            (item.itemId, item.name, item.unreleasedSource),
        ],
        [
          ('LMTGS_COIN_7601', '寻访数据契约', null),
          // One an unreleased operator needs: the snapshot has it too.
          ('p_char_4229_aphris', '谬因的信物', null),
        ],
      );
    });

    test('a module is listed only for an operator the region has', () {
      final tables = previewFixtureTables(RegionCode.cn);
      final equips = tables['uniequip_table.json']!['equipDict']! as Map;
      expect(equips, contains('uniequip_002_aphris'));

      final data = previewFixtureShard(PreviewShard.modules);

      expect(
        {
          for (final MapEntry(:key, :value) in data.bySource.entries)
            key: {
              for (final MapEntry(key: id, value: modules)
                  in value.modules.entries)
                id: [for (final module in modules) module.uniEquipId],
            },
        },
        {
          'en': {
            'char_1020_reed2': ['uniequip_003_reed2'],
          },
          'cn': {
            'char_300_phenxi': ['uniequip_004_phenxi'],
          },
        },
      );
    });

    test('a module is in its own language, its costs in the region\'s', () {
      final module = previewFixtureShard(PreviewShard.modules)
          .bySource['en']!
          .modules['char_1020_reed2']!
          .single;

      expect(module.uniEquipName, "'A Private Corner of One's Own'");
      expect(module.releaseTime, 1797508800);
      expect(
        [for (final cost in module.itemCost!['1']!) (cost.id, cost.itemName)],
        [
          ('mod_unlock_token', '模組數據塊'),
          // Not among the fixture's TW items.
          ('30155', 'Nucleic Crystal Sinter'),
          ('4001', '龍門幣'),
        ],
      );
    });

    test('recruitment lists who is only in the other pool', () {
      final data = previewFixtureShard(PreviewShard.recruit);

      expect(data.bySource['en']!.recruitAdded, isEmpty);
      expect(
        [
          for (final entry in data.bySource['cn']!.recruitAdded)
            (entry.operatorId, entry.rarity),
        ],
        [('char_421_crow', 5), ('char_437_mizuki', 6)],
      );
      // Top operator, by the ids that are the same everywhere.
      expect(
        data.bySource['cn']!.recruitAdded.last.tagIds,
        containsAll([7, 9, 11]),
      );
    });

    test('recruitment is empty when the own pool cannot be read', () {
      final data = previewFixtureShard(
        PreviewShard.recruit,
        input: previewFixtureInput(
          change: (tables) => tables[RegionCode.tw]!['gacha_table.json']!
              .remove('recruitDetail'),
        ),
      );

      expect(data.bySource['cn']!.recruitAdded, isEmpty);
    });

    test('a term comes with the texts that link it', () {
      final data = previewFixtureShard(PreviewShard.terms);

      expect(data.bySource['en']!.terms.keys, ['ba.dt.rampage']);
      expect(
        data.bySource['en']!.terms['ba.dt.rampage'],
        startsWith('After Mania reaches 1000'),
      );
      // Known by then, and no CN text of the fixture links it.
      expect(data.bySource['cn']!.terms, isEmpty);
    });

    test('a term brings the terms its description links', () {
      final data = previewFixtureShard(
        PreviewShard.terms,
        input: previewFixtureInput(
          change: (tables) {
            final terms = tables[RegionCode.en]!['gamedata_const.json']![
                'termDescriptionDict']! as Map<String, Object?>;
            (terms['ba.dt.rampage']! as Map<String, Object?>)['description'] =
                r'Then <$ba.triggereffect>this</> and <$ba.stun>Stun</>';
          },
        ),
      );

      // `ba.stun` is TW's already.
      expect(
        data.bySource['en']!.terms.keys,
        ['ba.dt.rampage', 'ba.triggereffect'],
      );
    });
  });

  test('a device comes from the first region that names it', () {
    final data = previewFixtureShard(PreviewShard.devices);

    expect(data.bySource['cn']!.devices.keys, ['trap_296_iznsbr']);
    expect(data.device('trap_001_crate')!.$1, 'en');
    final (source, device) = data.device('trap_296_iznsbr')!;
    expect(source, 'cn');
    expect(device.name, '落魄士兵');
    expect(device.description, isNotEmpty);
    expect(data.device('char_421_crow'), isNull);
  });

  test('a missing table fails the pack', () {
    for (final region in [RegionCode.tw, RegionCode.cn]) {
      expect(
        () => previewPack.normalize(
          previewFixtureInput(
            change: (tables) => tables[region]!.remove('item_table.json'),
          ),
        ),
        throwsA(isA<ParseFailure>()),
        reason: region.value,
      );
    }
  });

  test('odd JSON gives empty parts', () {
    expect(previewPack.decode(const {}).bySource, isEmpty);
    final data = previewPack.decode(const {
      'sources': {
        'cn': {
          'enemies': 3,
          'modules': <Object?>[],
          'terms': {'a': 1},
          'devices': {'a': 1, 'b': <String, Object?>{}},
        },
        'en': null,
      },
    });
    expect(data.bySource.keys, ['cn']);
    expect(data.bySource['cn']!.toJson(), isEmpty);
  });
}
