import 'package:arknight_nexus/core/errors/app_failure.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/packs/autochess.dart';
import 'package:arknight_nexus/domain/packs/pack_spec.dart';
import 'package:arknight_nexus/services/normalizers/packs/autochess/autochess_text.dart';
import 'package:arknight_nexus/services/normalizers/packs/autochess_pack.dart';
import 'package:arknight_nexus/services/normalizers/packs/pack_registry.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fixtures/packs/autochess/autochess_fixture.dart';

final _kr = autochessFixtureShards(RegionCode.kr);
final _cn = autochessFixtureShards(RegionCode.cn);

final AutochessSeason _first = _kr[act1]!.season!;
final AutochessSeason _second = _kr[act2]!.season!;
final AutochessSeason _third = _cn[act3]!.season!;

AutochessMode _mode(AutochessSeason season, String id) =>
    season.modes.singleWhere((mode) => mode.id == id);

AutochessPiece _piece(AutochessSeason season, String id) =>
    season.pieces.singleWhere((piece) => piece.id == 'chess_char_${id}_a');

AutochessBond _bond(AutochessSeason season, String id) =>
    season.bonds.singleWhere((bond) => bond.id == id);

AutochessItem _item(AutochessSeason season, String id) =>
    season.items.singleWhere((item) => item.id == 'chess_item_$id');

AutochessBand _band(AutochessSeason season, String id) =>
    season.bands.singleWhere((band) => band.id == id);

List<AutochessTrait> _traits(AutochessPiece piece) =>
    [...piece.normal.traits, ...piece.golden.traits];

/// Every text in [json] with where it is.
Iterable<(String, String)> _texts(Object? json, [String path = '']) sync* {
  switch (json) {
    case final String text:
      yield (path, text);
    case final Map<Object?, Object?> map:
      for (final MapEntry(:key, :value) in map.entries) {
        yield* _texts(value, '$path/$key');
      }
    case final List<Object?> list:
      for (final entry in list) {
        yield* _texts(entry, path);
      }
  }
}

void main() {
  group('seasons', () {
    test('the spec is registered and reads the regions ahead', () {
      expect(nexusPackSpecs, contains(autochessPack));
      expect(autochessPack.enabled, isTrue);
      expect(autochessPack.formatVersion, 1);
      for (final region in RegionCode.values) {
        expect(autochessPack.sourceRegions(region), aheadRegionsOf(region));
      }
    });

    test('KR has its own two and the coming one, newest first', () {
      expect(_kr.keys, {AutochessData.indexShard, act1, act2, act3});
      final seasons = _kr[AutochessData.indexShard]!.index!.seasons;
      expect([for (final season in seasons) season.id], [act3, act2, act1]);
      expect(
        [for (final season in seasons) season.unreleasedSource],
        [
          'cn',
          null,
          null,
        ],
      );
      expect(seasons[1].name, '위수 협의: 맹약');
      expect(seasons[1].startTime, 1787209200);
      expect(seasons[1].endTime, 1790794799);
    });

    test('the index names the enemies of every season', () {
      final foes = _kr[AutochessData.indexShard]!.index!.foes;
      expect(foes.keys, [act3, act2, act1]);
      final second = foes[act2]!;
      expect(
        second.enemyIds,
        containsAll([
          for (final enemies in _second.enemies.values)
            for (final enemy in enemies) enemy.enemyId,
          for (final boss in _second.bosses) boss.handbookId,
        ]),
      );
      expect(second.enemyIds.toSet(), hasLength(second.enemyIds.length));
      // The rounds are played on the files of the first season too.
      expect(
        {for (final level in second.levelIds) level.split('/')[1]},
        contains(act1),
      );
    });

    test('CN has only the season with data, and it stays', () {
      expect(_cn.keys, {AutochessData.indexShard, act3});
      final season = _cn[AutochessData.indexShard]!.index!.seasons.single;
      expect(season.name, '卫戍协议:规程');
      expect(season.startTime, 1794124800);
      expect(season.endTime, isNull);
      expect(season.unreleasedSource, isNull);
      expect(_third.info.id, act3);
    });

    test('the version that started last counts, whatever its place', () {
      expect(_third.modes, hasLength(5));
      final tables = autochessFixtureTables(RegionCode.cn);
      final shared = tables[autochessActivityTable]!['autoChessData']! as Map;
      ((shared['versionInfoDict'] as Map)['V3_1'] as Map)['startTime'] =
          1799000000;
      final season =
          autochessFixtureShards(RegionCode.cn, tables: tables)[act3]!.season!;
      expect(season.modes, hasLength(1));
    });

    test('a season the region gets itself is no longer an unreleased one', () {
      final tables = autochessFixtureTables(RegionCode.kr);
      final activity = tables[autochessActivityTable]!;
      final cn = autochessFixtureTables(RegionCode.cn);
      final from = cn[autochessActivityTable]!;
      (activity['activity']! as Map)['AUTOCHESS'] =
          (from['activity']! as Map)['AUTOCHESS'];
      (activity['basicInfo']! as Map)[act3] = (from['basicInfo']! as Map)[act3];
      (activity['autoChessData']! as Map)['versionInfoDict'] =
          (from['autoChessData']! as Map)['versionInfoDict'];
      final shards = autochessFixtureShards(RegionCode.kr, tables: tables);
      expect(shards[act3]!.season!.info.unreleasedSource, isNull);
      expect(
        shards[AutochessData.indexShard]!.index!.seasons,
        hasLength(3),
      );
    });

    test('an operator the region has keeps its own name, items do not', () {
      final ahead = _kr[act3]!.season!;
      expect(ahead.info.unreleasedSource, 'cn');
      expect(_piece(ahead, '4_25').name, isNot(_piece(_third, '4_25').name));
      expect(_piece(ahead, '4_25').name, matches(RegExp('[가-힣]')));
      expect(
        _item(ahead, '3_15_e_a').name,
        _item(_third, '3_15_e_a').name,
      );
      expect(_bond(ahead, 'yanShip').name, '炎');
    });

    test('fails without the table or without a season', () {
      expect(
        () => autochessPack.normalize(
          autochessFixtureInput(RegionCode.cn, tables: {}),
        ),
        throwsA(isA<ParseFailure>()),
      );
      expect(
        () => autochessPack.normalize(
          autochessFixtureInput(
            RegionCode.cn,
            tables: {autochessActivityTable: {}},
          ),
        ),
        throwsA(isA<ParseFailure>()),
      );
    });
  });

  group('rules and modes', () {
    test('the limits of a season', () {
      expect(_second.rules.maxDeck, 10);
      expect(_second.rules.maxBoard, 8);
      expect(_second.rules.storeSize, 6);
      expect(_second.rules.refreshPrice, 1);
      expect(_second.rules.maxEquipment, isNull);
      expect(_second.rules.diyLimits, isEmpty);
      expect(
        _second.rules.piecePrices,
        {1: 2, 2: 3, 3: 3, 4: 3, 5: 4, 6: 4},
      );
      expect(_third.rules.maxEquipment, 5);
      expect(_third.rules.diyLimits, {5: 2, 6: 2});
    });

    test('the modes go by how they are played', () {
      expect(
        [for (final mode in _second.modes) mode.type],
        [
          AutochessModeType.local,
          AutochessModeType.single,
          AutochessModeType.single,
          AutochessModeType.multi,
        ],
      );
      expect(
        [for (final mode in _third.modes) mode.id],
        [
          'mode_training_2',
          'mode_single_funny',
          'mode_single_1',
          'mode_single_12',
          'mode_multi_hard',
        ],
      );
    });

    test('a mode of the second season', () {
      final mode = _mode(_second, 'mode_single_funny');
      expect(mode.code, 'AC-1');
      expect(mode.difficulty, AutochessDifficulty.funny);
      expect(mode.effects, isNotEmpty);
      expect(mode.difficultyText, isEmpty);
      expect(mode.factor, isNull);
      expect(mode.rounds, hasLength(9));
      expect(
        {for (final battle in mode.rounds.last.battles) battle.bossId},
        isNot(contains(null)),
      );
      expect(mode.unlockText, isNotEmpty);
    });

    test('a level of the third season has marks instead of effects', () {
      final mode = _mode(_third, 'mode_single_12');
      expect(mode.effects, isEmpty);
      expect(mode.difficultyText, '+11');
      expect(mode.factor, greaterThan(1));
      expect(mode.inactiveEnemyIds, isEmpty);
      expect(mode.rounds, hasLength(15));
      expect(_mode(_third, 'mode_single_1').rounds, hasLength(14));
      expect(_mode(_third, 'mode_single_1').inactiveEnemyIds, isNotEmpty);
      expect(
        _mode(_third, 'mode_single_funny').difficulty,
        AutochessDifficulty.fast,
      );
    });

    test('the last shop level has nothing to buy, whatever its filler', () {
      for (final season in [_first, _second, _third]) {
        for (final mode in season.modes) {
          for (final level in mode.shopLevels) {
            expect(
              level.upgradePrice == 0,
              level.level == mode.shopLevels.length,
              reason: '${season.info.id} ${mode.id} ${level.level}',
            );
          }
        }
      }
      expect(_mode(_third, 'mode_training_2').shopLevels, isEmpty);
    });

    test('the maps have their level file and modes', () {
      final stage = _second.stages.first;
      expect(stage.id, 'act1autochess_m01');
      expect(stage.levelId, 'Activities/ACT1AUTOCHESS/level_act1autochess_m01');
      expect(stage.modeIds, contains('mode_single_funny'));
      expect(
        _third.stages.last.levelId,
        'Activities/ACT3AUTOCHESS/level_act3autochess_m12',
      );
    });
  });

  group('operators', () {
    test('both forms of one', () {
      final piece = _piece(_second, '1_01');
      expect(piece.kind, AutochessPieceKind.preset);
      expect(piece.goldenId, 'chess_char_1_01_b');
      expect(piece.charId, 'char_498_inside');
      expect(piece.moduleId, 'uniequip_002_inside');
      expect(piece.name, '인사이더');
      expect(piece.profession, 'Sniper');
      expect(piece.tier, 1);
      expect(piece.skillIndex, 1);
      expect(piece.upgradeCount, 3);
      expect(piece.bondIds, ['lateranoShip', 'swiftShip']);
      expect(piece.backupCharId, isNull);
      expect(piece.normal.elite, 1);
      expect(piece.normal.level, 55);
      expect(piece.normal.skillLevel, 4);
      expect(piece.normal.equipSlots, isNull);
      expect(piece.normal.traits.single.triggerKind, 'IN_BATTLE');
      expect(piece.normal.traits.single.triggerText, '작전 능력');
      expect(piece.golden.elite, 2);
      expect(piece.golden.moduleLevel, greaterThan(0));
      expect(_piece(_second, '2_11').upgradeCount, 2);
      expect(_piece(_third, '1_06').normal.equipSlots, 2);
    });

    test('who stands in for an operator of the player', () {
      final piece = _piece(_second, '6_03');
      expect(piece.kind, AutochessPieceKind.normal);
      expect(piece.backupCharId, isNotNull);
      expect(piece.backupCharId, isNot(piece.charId));
      expect(piece.backupName, isNotEmpty);
    });

    test('hidden ones are nowhere', () {
      for (final (season, id) in [
        (_first, 'chess_char_1_15'),
        (_second, 'chess_char_1_05'),
        (_second, 'chess_char_4_15'),
        (_third, 'chess_char_3_22'),
      ]) {
        expect(
          [
            for (final piece in season.pieces) piece.id,
            for (final bond in season.bonds) ...bond.pieceIds,
          ],
          isNot(anyElement(startsWith(id))),
          reason: id,
        );
      }
    });

    test('a module level needs a module, but not for a free slot', () {
      for (final (season, id) in [
        (_first, '3_06'),
        (_second, '2_13'),
        (_third, '3_06'),
      ]) {
        expect(_piece(season, id).moduleId, isNull);
        expect(_piece(season, id).golden.moduleLevel, 0);
      }
      final slot = _piece(_third, '5_diy1');
      expect(slot.kind, AutochessPieceKind.diy);
      expect(slot.charId, isNull);
      expect(slot.name, isEmpty);
      expect(slot.profession, isNull);
      expect(slot.golden.moduleLevel, greaterThan(0));
      expect(slot.normal.traits, isEmpty);
    });

    test('a form of an operator has its own class', () {
      final piece = _piece(_third, '5_26');
      expect(piece.charId, 'char_002_amiya');
      expect(piece.tmplId, 'char_1037_amiya3');
      expect(piece.name, '阿米娅');
      expect(piece.profession, 'Medic');
    });
  });

  group('bonds', () {
    test('core ones first, with the operators once each', () {
      expect(_second.bonds.first.kind, AutochessBondKind.core);
      expect(_bond(_second, 'maniShip').kind, AutochessBondKind.regular);
      expect(_bond(_second, 'yanShip').pieceIds, [
        'chess_char_1_03_a',
        'chess_char_3_04_a',
        'chess_char_5_23_a',
        'chess_char_6_03_a',
      ]);
    });

    test('when each is on', () {
      for (final season in [_first, _second, _third]) {
        final yan = _bond(season, 'yanShip');
        expect(yan.rule, AutochessBondRule.atLeast);
        expect(yan.counts, [3]);
        expect(yan.scope, AutochessBondScope.board);
        // The first season has only a flag for it.
        expect(
          _bond(season, 'visiShip').scope,
          AutochessBondScope.boardAndDeck,
        );
        expect(_bond(season, 'maniShip').counts, [1]);
      }
      final solo = _bond(_second, 'soloShip');
      expect(solo.rule, AutochessBondRule.below);
      expect(solo.counts, [1, 2]);
      final golden = _bond(_second, 'suntShip');
      expect(golden.rule, AutochessBondRule.goldenAtLeast);
      expect(golden.scope, AutochessBondScope.boardAllPieces);
      expect(golden.counts, [2]);
    });

    test('a rule the app does not know stays one', () {
      final tables = autochessFixtureTables(RegionCode.kr);
      final bonds = autochessFixtureBlock(tables, act2)['bondInfoDict']! as Map;
      (bonds['yanShip'] as Map)['activeConditionTemplate'] = 'full_moon';
      final season =
          autochessFixtureShards(RegionCode.kr, tables: tables)[act2]!.season!;
      expect(_bond(season, 'yanShip').rule, AutochessBondRule.other);
    });

    test('the text is that of the effect, not the wrong description', () {
      final bond = _bond(_second, 'siracusaShip');
      expect(bond.text, startsWith('[시라쿠사]'));
      expect(bond.values, hasLength(3));
      expect(bond.textAt(0), isNot(contains('{')));
    });

    test('its numbers grow with the stacks up to a maximum', () {
      final yan = _bond(_third, 'yanShip');
      expect(yan.values.first.base, 0.23);
      expect(yan.values.first.perStack, 0.009);
      expect(yan.values.first.max, isNull);
      expect(yan.values.first.textAt(0), '23%');
      expect(yan.values.first.textAt(10), '32%');
      final slow = _bond(_third, 'sargonShip').values[1];
      expect(slow.max, 0.6);
      expect(slow.textAt(100000), '60%');
      final doc = _bond(_third, 'docShip').values.first;
      expect(doc.decimals, 1);
      expect(doc.textAt(1), '16.1%');
      expect(_bond(_third, 'arcaneShip').values[1].textAt(100), '-35');
    });

    test('steps only where a table has them', () {
      for (final season in [_first, _second]) {
        for (final bond in season.bonds) {
          expect(bond.phases, isNull, reason: bond.id);
        }
      }
      final yan = _bond(_third, 'yanShip').phases!;
      expect(yan.kind, AutochessPhaseKind.people);
      expect(yan.counts, [3, 6]);
      final swift = _bond(_third, 'swiftShip').phases!;
      expect(swift.kind, AutochessPhaseKind.stacks);
      expect(swift.counts, [40], reason: 'a first count of 0 is no step');
      expect(_bond(_third, 'soloShip').phases, isNull);
    });
  });

  group('items and strategies', () {
    test('an equipment and its golden form', () {
      final item = _item(_second, '3_04_e_a');
      expect(item.kind, AutochessItemKind.equipment);
      expect(item.tier, 3);
      expect(item.price, 2);
      expect(item.name, isNotEmpty);
      expect(item.goldenText, isNot(item.text));
      expect(item.inShop, isTrue);
      expect(item.givesBond, isFalse);
      expect(item.damaztiBondId, 'yanShip');
    });

    test('an equipment no number of copies upgrades has no golden form', () {
      for (final season in [_first, _second]) {
        final item = _item(season, '6_09_e_a');
        expect(item.text, isNotEmpty);
        expect(item.goldenText, isEmpty, reason: season.info.id);
      }
    });

    test('a magic item the shop does not offer', () {
      final item = _item(_second, '6_02_m');
      expect(item.kind, AutochessItemKind.magic);
      expect(item.inShop, isFalse);
      expect(item.goldenText, isEmpty);
    });

    test('equipment that is destroyed when it is put on says so', () {
      final item = _item(_second, '6_08_e_a');
      expect(item.kind, AutochessItemKind.equipment);
      expect(item.usedUp, isTrue);
      expect(AutochessItem.fromJson(item.toJson()).usedUp, isTrue);
      expect(_item(_second, '3_04_e_a').usedUp, isFalse);
      expect(_item(_second, '6_02_m').usedUp, isFalse);
    });

    test('one item gives a bond', () {
      for (final season in [_first, _second, _third]) {
        final giving = season.items.where((item) => item.givesBond).single;
        expect(giving.damaztiBondId, isNull);
      }
    });

    test('two items that fuse name each other and the result', () {
      final half = _item(_third, '3_16_e_a');
      expect(half.fuseWithId, 'chess_item_5_11_e_a');
      expect(half.fuseResultId, 'chess_item_6_06_e_a');
      expect(_item(_third, '5_11_e_a').fuseWithId, half.id);
      expect(_item(_third, '6_06_e_a').fuseResultId, isNull);
    });

    test('the modes of a strategy, however the table says it', () {
      expect(_band(_second, 'band_orchid').modeIds, [
        'mode_single_funny',
        'mode_single_normal',
        'mode_multi_abyss',
      ]);
      expect(_band(_second, 'band_amiya').modeIds, hasLength(4));
      expect(
        _band(_third, 'band_yan2').modeIds,
        isNot(contains('mode_single_funny')),
      );
      expect(_band(_third, 'band_yan2').modeIds, hasLength(4));
      expect(_band(_third, 'band_yan2').relatedBondIds, ['yanShip']);
    });

    test('the stages of a skill follow each other', () {
      expect(_band(_second, 'band_amiya').skills, isEmpty);
      final skills = _band(_third, 'band_rich').skills;
      expect(skills.length, greaterThan(2));
      expect(skills.first.kind, 'NONE');
      expect(skills.first.text, contains('未解锁'));
      expect(skills[1].text, contains('1级'));
      expect(skills[2].text, contains('2级'));
      expect(_band(_third, 'band_amiya').skills.single.limit, isEmpty);
    });

    test('a choice is there once', () {
      expect(_second.choices, hasLength(5));
      expect(_third.choices, hasLength(6));
    });
  });

  group('enemies and rewards', () {
    test('the HP of a boss by mode, from either kind of table', () {
      final first = _second.bosses.first;
      expect(first.hpByMode, {
        'mode_single_funny': 247500,
        'mode_single_normal': 675000,
        'mode_multi_abyss': 3600000,
      });
      expect(_third.bosses.first.hpByMode['mode_single_12'], 2080320);
      final linked = _second.bosses[1];
      expect(linked.enemyId, 'enemy_9032_aclionk');
      expect(linked.handbookId, 'enemy_1559_vtlionk');
      expect(_second.bosses.last.hidden, isTrue);
    });

    test('the enemies the levels put where others may come', () {
      expect(
        [
          for (final enemy in _second.standIns)
            (enemy.enemyId, enemy.kind, enemy.air),
        ],
        const [
          ('enemy_1422_lrsldr', AutochessStandInKind.normal, false),
          ('enemy_1427_lrnazg', AutochessStandInKind.elite, false),
          ('enemy_1425_lrcmra', AutochessStandInKind.special, false),
          ('enemy_1005_yokai', AutochessStandInKind.normal, true),
          ('enemy_1042_frostd', AutochessStandInKind.elite, true),
          ('enemy_1040_bombd', AutochessStandInKind.special, true),
        ],
      );
    });

    test('the special enemies by type', () {
      expect(
        [for (final type in _second.enemyTypes) type.id],
        ['FLY', 'INVISIBLE'],
      );
      expect(_second.enemyTypes.first.name, isNotEmpty);
      expect(
        [for (final enemy in _second.enemies['FLY']!) enemy.firstHalf],
        [true, false],
      );
      expect(_second.enemies['FLY']!.first.escortIds, isNotEmpty);
    });

    test('a track by its sums, with no name for what has none', () {
      expect(
        [for (final reward in _second.rewards.take(3)) reward.points],
        [100, 200, 350],
      );
      expect(_second.rewardsRenew, isFalse);
      for (final type in ['CHAR_SKIN', 'PLAYER_AVATAR']) {
        final reward = _second.rewards.singleWhere((r) => r.itemType == type);
        expect(reward.name, isNull);
      }
      expect(_second.tokenName, '위수 인증');
      expect(_second.pointName, '위수 인증');
      expect(_second.shop, isEmpty);
    });

    test('a track that starts over adds up the cost of its steps', () {
      expect(
        [for (final reward in _third.rewards) (reward.level, reward.points)],
        [(1, 2), (2, 4), (3, 6)],
      );
      expect(_third.rewardsRenew, isTrue);
      expect(_third.pointName, '任务点数');
      expect(_third.rewards.first.name, isNull);
      expect(
        _kr[act3]!.season!.rewards.first.name,
        '卫戍认证',
        reason: 'KR has no such item',
      );
    });

    test('the shop and what it gives on top', () {
      expect(_third.tokenName, '卫戍认证');
      expect(_third.shop, hasLength(4));
      final good = _third.shop.first;
      expect(good.itemId, '30145');
      expect((good.count, good.price, good.stock), (1, 600, 2));
      expect(good.name, isNull);
      expect(
        [for (final prize in _third.shopPrizes) (prize.points, prize.name)],
        [(3000, '乌萨斯齐心团'), (6000, '“卫戍之光”投币玩偶')],
      );
    });
  });

  group('texts', () {
    test('only a bond has placeholders, and it can fill them', () {
      for (final shards in [_kr, _cn]) {
        for (final MapEntry(:key, :value) in shards.entries) {
          for (final (path, text) in _texts(autochessPack.encode(value))) {
            expect(text, isNot(contains(r'\n')), reason: '$key $path');
            if (path != '/season/bonds/text') {
              expect(text, isNot(contains('{')), reason: '$key $path');
            }
          }
          for (final bond in value.season?.bonds ?? const <AutochessBond>[]) {
            expect(bond.textAt(0), isNot(contains('{')), reason: bond.id);
          }
        }
      }
    });

    test('a counter becomes its start or goes with its bracket', () {
      final starts = _traits(_piece(_third, '1_06')).first.text;
      expect(starts, contains('<@ba.vup>+1</>'));
      final counts = _traits(_piece(_third, '5_18')).first.text;
      expect(counts, contains('每消耗3资金，使'));
      expect(_item(_third, '3_15_e_a').text, contains('获得1资金'));
      final mlynar = _band(_third, 'band_mlynar');
      expect(mlynar.skills.single.text, mlynar.text);
    });

    test('autochessText and the format of a number', () {
      expect(autochessText(r'a\nb{@tag}'), 'a\nb');
      expect(autochessText('+{showtag_value_1}', value: 2), '+2');
      expect(
        autochessText('x<@ba.vup>(+{showtag_value_1})</> y'),
        'x y',
      );
      expect(
        autochessNumberFormat('{0:0%} {1:0.0%} {2:0.0} {3:0}', 1),
        (percent: true, decimals: 1),
      );
      expect(
        autochessNumberFormat('{0:0%} {1:0.0%} {2:0.0} {3:0}', 2),
        (percent: false, decimals: 1),
      );
      expect(
        autochessNumberFormat('{0:0%}', 0),
        (percent: true, decimals: 0),
      );
    });

    test('the hints of the game', () {
      expect(_second.tips, isNotEmpty);
      for (final tip in [..._second.tips, ..._third.tips]) {
        expect(tip, tip.trim());
      }
    });
  });
}
