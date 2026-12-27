import 'dart:convert';

import 'package:arknight_nexus/core/errors/app_failure.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/packs/archive.dart';
import 'package:arknight_nexus/domain/packs/operator_extras.dart';
import 'package:arknight_nexus/domain/packs/pack_spec.dart';
import 'package:arknight_nexus/services/normalizers/packs/operator_extras_pack.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fixtures/packs/operator_extras/operator_extras_fixture.dart';

void main() {
  final input = operatorExtrasFixtureInput();
  final shards = operatorExtrasFixtureShards();
  OperatorExtras? extras(String id) =>
      shards[operatorPackShardOf(id)]!.operators[id];

  PackInput withTables(
    Map<String, Map<String, Object?>> tables, {
    Map<RegionCode, Map<String, Map<String, Object?>>> sources = const {},
  }) =>
      PackInput(
        region: input.region,
        version: input.version,
        tables: tables,
        sources: {
          for (final MapEntry(:key, :value) in sources.entries)
            key: PackSource(version: input.version, tables: value),
        },
      );

  test('is enabled, reads the regions ahead and has every shard', () {
    expect(operatorExtrasPack.id, 'operator_extras');
    expect(operatorExtrasPack.enabled, isTrue);
    expect(operatorExtrasPack.sourceRegions(RegionCode.cn), isEmpty);
    expect(
      operatorExtrasPack.sourceRegions(RegionCode.tw),
      [RegionCode.en, RegionCode.cn],
    );
    expect(shards.keys, operatorPackShards);
  });

  test('survives its own encoding', () {
    for (final shard in shards.values) {
      final json = jsonEncode(operatorExtrasPack.encode(shard));
      final decoded =
          operatorExtrasPack.decode(jsonDecode(json) as Map<String, Object?>);
      expect(jsonEncode(operatorExtrasPack.encode(decoded)), json);
    }
  });

  test('fails on a missing table and on one that lost a part', () {
    final table = input.tables['handbook_info_table.json']!;
    for (final tables in [
      <String, Map<String, Object?>>{},
      {
        'handbook_info_table.json': {...table, 'handbookDict': const {}},
      },
      {
        'handbook_info_table.json': {...table}..remove('handbookStageData'),
      },
    ]) {
      expect(
        () => operatorExtrasPack.normalize(withTables(tables)),
        throwsA(isA<ParseFailure>()),
      );
    }
  });

  group('the records of an operator', () {
    test('have name, conditions and stories', () {
      final lin = extras('char_4080_lin')!;
      expect(lin.records, hasLength(1));
      final record = lin.records.single;
      expect(record.id, 'story_lin_set_1');
      expect(record.name, '새로운 물결과 낡은 파도');
      expect(
        record.unlock,
        [
          const OperatorTextUnlock.promotion(2, 1),
          const OperatorTextUnlock.trust(50),
        ],
      );
      expect(record.stories.single.script, 'obt/memory/story_lin_1_1');
      expect(record.stories.single.intro, startsWith('슬럼가의 규칙은'));
      expect(record.unreleasedSource, isNull);
    });

    test('come in the game\'s order, with both stories of a set', () {
      final savage = extras('char_230_savage')!;
      expect(
        [for (final record in savage.records) record.id],
        ['story_savage_set_1', 'story_savage_set_2'],
      );
      expect(
        savage.records.last.unlock,
        [
          const OperatorTextUnlock.promotion(2, 60),
          const OperatorTextUnlock.trust(200),
        ],
      );
      expect(
        [for (final story in savage.records.last.stories) story.script],
        ['obt/memory/story_savage_2_1', 'obt/memory/story_savage_2_2'],
      );
    });

    test('open at elite 0 for an operator without a promotion', () {
      final extras12f = extras('char_009_12fce')!;
      expect(
        extras12f.records.single.unlock.first,
        const OperatorTextUnlock.promotion(0, 30),
      );
      expect(
        extras12f.paradox!.unlock,
        [const OperatorTextUnlock.promotion(0, 30)],
      );
    });

    test('of a region ahead follow the own ones and keep their language', () {
      final blkngt = extras('char_476_blkngt')!;
      expect(
        [
          for (final record in blkngt.records)
            (record.id, record.unreleasedSource),
        ],
        [('story_blkngt_set_1', null), ('story_blkngt_set_2', 'cn')],
      );
      expect(blkngt.released.records, hasLength(1));
      // An operator only the region ahead has.
      final jcinta = extras('char_4237_jcinta')!;
      expect(jcinta.records.single.unreleasedSource, 'cn');
      expect(jcinta.released.records, isEmpty);
      expect(jcinta.released.paradox, isNull);
    });
  });

  group('the Paradox Simulation of an operator', () {
    test('has level, conditions, rewards and a text without indents', () {
      final paradox = extras('char_4080_lin')!.paradox!;
      expect(paradox.stageId, 'mem_lin_1');
      expect(paradox.levelId, 'Obt/Memory/level_memory_lin_1');
      expect(paradox.name, "'자색의 린'");
      expect(paradox.unlock, [const OperatorTextUnlock.promotion(2, 1)]);
      expect(paradox.rewards, [(itemId: '4003', count: 200)]);
      expect(paradox.unreleasedSource, isNull);
      expect(paradox.description, startsWith('린이 어디에'));
      expect(paradox.description, isNot(contains('\n ')));
      expect(paradox.description.split('\n'), hasLength(2));
    });

    test('of a region ahead can belong to an operator the region has', () {
      final paradox = extras('char_4155_talr')!.paradox!;
      expect(paradox.unreleasedSource, 'cn');
      expect(paradox.stageId, 'mem_talr_1');
      expect(extras('char_4155_talr')!.released.paradox, isNull);
    });
  });

  test('an operator with neither is not listed', () {
    expect(extras('char_002_amiya'), isNull);
  });

  test('what two regions ahead have is taken from the nearest', () {
    final cn = operatorExtrasFixtureTables('cn');
    final shards = operatorExtrasPack.normalize(
      withTables(
        input.tables,
        sources: {RegionCode.en: cn, RegionCode.cn: cn},
      ),
    );
    final talr =
        shards[operatorPackShardOf('char_4155_talr')]!.operators.values.first;
    expect(talr.records.map((record) => record.unreleasedSource), ['en']);
    expect(talr.paradox!.unreleasedSource, 'en');
  });

  test('literal line breaks and italics of a table are cleaned', () {
    final table = jsonDecode(
      jsonEncode(operatorExtrasFixtureTables('kr')['handbook_info_table.json']),
    ) as Map<String, Object?>;
    final paradox = (table['handbookStageData']! as Map)['char_4080_lin']
        as Map<String, Object?>;
    paradox['description'] = r'    A <i>word</i>.\n    <@lv.item><Bush></>.';
    final shards = operatorExtrasPack.normalize(
      withTables({'handbook_info_table.json': table}),
    );
    expect(
      shards['b00']!.operators['char_4080_lin']!.paradox!.description,
      'A word.\n<@lv.item><Bush></>.',
    );
  });
}
