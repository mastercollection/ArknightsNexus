import 'dart:convert';

import 'package:arknight_nexus/domain/packs/autochess.dart';
import 'package:arknight_nexus/services/normalizers/packs/autochess_pack.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/autochess_sample.dart';

Map<String, Object?> _json(AutochessData data) =>
    jsonDecode(jsonEncode(autochessPack.encode(data))) as Map<String, Object?>;

void main() {
  group('round trip', () {
    test('of a season keeps every field', () {
      final json = _json(const AutochessData(season: autochessSampleSeason));
      final decoded = autochessPack.decode(json);

      expect(decoded.index, isNull);
      expect(_json(decoded), json);

      final season = decoded.season!;
      expect(season.info.id, autochessSampleInfo.id);
      expect(season.info.endTime, autochessSampleInfo.endTime);
      expect(season.info.unreleasedSource, isNull);
      expect(season.rules.maxDeck, 10);
      expect(season.rules.maxBoard, 8);
      expect(season.rules.storeSize, 6);
      expect(season.rules.refreshPrice, 1);
      expect(season.rules.maxEquipment, 5);
      expect(season.rules.diyLimits, {5: 1});

      final [short, long] = season.modes;
      expect(short.type, AutochessModeType.single);
      expect(short.difficulty, AutochessDifficulty.funny);
      expect(short.effects, hasLength(2));
      expect(short.bondIds, contains(sampleSoloBond));
      expect(short.inactiveEnemyIds, ['enemy_1024_mortar']);
      expect(short.factor, isNull);
      expect(short.rounds, hasLength(9));
      expect(short.rounds.last.battles.single.bossId, sampleBoss);
      expect(short.shopLevels.last.itemCount, 2);
      expect(long.inactiveEnemyIds, isEmpty);
      expect(long.difficultyText, '+13');
      expect(long.factor, 1.2);
      expect(long.rounds, hasLength(15));
      expect(long.rounds[13].battles, hasLength(2));

      final piece = season.pieces.first;
      expect(piece.kind, AutochessPieceKind.preset);
      expect(piece.goldenId, 'sample_yan_1_b');
      expect(piece.normal.equipSlots, 2);
      expect(piece.golden.equipSlots, 4);
      expect(piece.golden.elite, 2);
      expect(piece.golden.traits.single.triggerKind, 'SERVER_GAIN');
      expect(piece.golden.traits.single.triggerText, '획득 시');
      final chen = season.pieces.singleWhere((p) => p.id == 'sample_yan_5_a');
      expect(chen.moduleId, 'uniequip_002_chen');
      expect(chen.skillIndex, 2);
      expect(chen.golden.moduleLevel, 3);
      expect(chen.golden.equipSlots, isNull);
      final amiya = season.pieces.singleWhere((p) => p.id == 'sample_mani_a');
      expect(amiya.tmplId, 'char_1037_amiya3');
      final diy = season.pieces
          .singleWhere((piece) => piece.kind == AutochessPieceKind.diy);
      expect(diy.charId, isNull);
      expect(diy.golden.moduleLevel, 3);

      final hammer = season.items.first;
      expect(hammer.damaztiBondId, sampleTextStepsBond);
      expect(hammer.givesBond, isFalse);
      expect(hammer.fuseWithId, samplePlainItem);
      expect(hammer.fuseResultId, sampleDamazti);
      final magic = season.items.last;
      expect(magic.kind, AutochessItemKind.magic);
      expect(magic.inShop, isFalse);
      expect(magic.price, isNull);

      expect(season.bands.last.skills.single.uses, 3);
      expect(season.bands.last.skills.single.limit, 'ROUND_RESET');
      expect(season.bands.last.relatedBondIds, [sampleCoreBond]);
      expect(season.choices.single.type, 'EQUIP_FREE');
      expect(season.bosses.single.hpByMode[sampleShortMode], 312048);
      expect(season.bosses.single.hpByMode[sampleLongMode], 624096);
      expect(season.enemies['FLY']!.single.firstHalf, isTrue);
      expect(season.enemies['INVISIBLE']!.single.firstHalf, isFalse);
      expect(season.enemyTypes.first.name, '비행');
      expect(season.stages.last.modeIds, [sampleLongMode]);
      expect(season.rewards.first.itemType, 'GOLD');
      expect(season.rewards.first.name, isNull);
      expect(season.rewardsRenew, isFalse);
      expect(season.shop.single.stock, 10);
      expect(season.shop.single.name, isNull);
      expect(season.shopPrizes.single.points, 3000);
      expect(season.shopPrizes.single.name, '동전 인형');
    });

    test('of a season whose rewards start over', () {
      final json = _json(
        const AutochessData(
          season: AutochessSeason(
            info: autochessSampleInfo,
            rules: AutochessRules(
              maxDeck: 10,
              maxBoard: 8,
              storeSize: 6,
              refreshPrice: 1,
            ),
            rewardsRenew: true,
            shop: [
              AutochessShopGood(itemId: 'x', name: 'X', count: 1, price: 2),
            ],
          ),
        ),
      );
      final season = autochessPack.decode(json).season!;
      expect(season.rewardsRenew, isTrue);
      expect(season.shop.single.name, 'X');
    });

    test('of the fields a guide shows beside the numbers', () {
      final json = _json(
        const AutochessData(
          season: AutochessSeason(
            info: autochessSampleInfo,
            rules: AutochessRules(
              maxDeck: 10,
              maxBoard: 8,
              storeSize: 6,
              refreshPrice: 1,
              piecePrices: {1: 2, 6: 4},
            ),
            modes: [AutochessMode(id: 'x', name: 'x', unlockText: 'y')],
            pieces: [
              AutochessPiece(
                id: 'x_a',
                goldenId: 'x_b',
                kind: AutochessPieceKind.normal,
                tier: 1,
                name: 'X',
                normal: AutochessPieceForm(),
                golden: AutochessPieceForm(),
                backupCharId: 'char_z',
                backupName: 'Z',
                profession: 'Medic',
              ),
            ],
            tokenId: 'token',
            tokenName: 'Token',
            pointName: 'Point',
            tips: ['One', 'Two'],
          ),
        ),
      );
      final season = autochessPack.decode(json).season!;
      expect(_json(AutochessData(season: season)), json);
      expect(season.rules.piecePrices, {1: 2, 6: 4});
      expect(season.modes.single.unlockText, 'y');
      expect(season.pieces.single.profession, 'Medic');
      expect(season.pieces.single.backupName, 'Z');
      expect(season.tokenId, 'token');
      expect(season.tokenName, 'Token');
      expect(season.pointName, 'Point');
      expect(season.tips, ['One', 'Two']);
    });

    test('leaves out what a season does not have', () {
      const mode = AutochessMode(id: 'x', name: 'x');
      expect(mode.toJson().keys, ['id', 'name', 'type', 'difficulty']);
      expect(AutochessMode.fromJson(mode.toJson()).inactiveEnemyIds, isEmpty);
    });

    test('of the index keeps the order and what makes a season differ', () {
      final json = _json(const AutochessData(index: autochessSampleIndex));
      final decoded = autochessPack.decode(json);

      expect(decoded.season, isNull);
      expect(_json(decoded), json);
      final [ahead, current, old] = decoded.index!.seasons;
      expect(ahead.unreleasedSource, 'cn');
      expect(ahead.endTime, isNull);
      expect(current.id, 'act2autochess');
      expect(old.name, current.name);
      expect(old.startTime, isNot(current.startTime));
    });
  });

  test('a value this version does not know becomes "other"', () {
    final json = _json(const AutochessData(season: autochessSampleSeason));
    final season = json['season']! as Map<String, Object?>;
    void set(String list, String field) =>
        ((season[list]! as List).first as Map<String, Object?>)[field] = 'NEW';
    set('modes', 'type');
    set('modes', 'difficulty');
    set('pieces', 'kind');
    set('bonds', 'rule');
    set('items', 'kind');
    final bond = (season['bonds']! as List).first as Map<String, Object?>;
    (bond['phases']! as Map<String, Object?>)['kind'] = 'NEW';

    final decoded = autochessPack.decode(json).season!;
    expect(decoded.modes.first.type, AutochessModeType.other);
    expect(decoded.modes.first.difficulty, AutochessDifficulty.other);
    expect(decoded.pieces.first.kind, AutochessPieceKind.other);
    expect(decoded.bonds.first.rule, AutochessBondRule.other);
    expect(decoded.bonds.first.phases!.kind, AutochessPhaseKind.other);
    expect(decoded.bonds.first.text, isNotEmpty);
    expect(decoded.items.first.kind, AutochessItemKind.other);
  });

  test('the sample has a bond of every scope and rule', () {
    final bonds = autochessSampleSeason.bonds;
    expect(
      {for (final bond in bonds) bond.scope},
      AutochessBondScope.values.toSet(),
    );
    expect(
      {for (final bond in bonds) bond.rule},
      AutochessBondRule.values.toSet()..remove(AutochessBondRule.other),
    );
    expect(autochessSampleSeason.pieces, hasLength(12));
    // Every id leads somewhere.
    final bondIds = {for (final bond in bonds) bond.id};
    final byBond = {
      for (final bond in bonds) bond.id: bond.pieceIds.toSet(),
    };
    for (final id in bondIds) {
      expect(
        {
          for (final piece in autochessSampleSeason.pieces)
            if (piece.bondIds.contains(id)) piece.id,
        },
        byBond[id],
        reason: id,
      );
    }
  });

  test('the sample switches off special enemies it has', () {
    final special = {
      for (final enemies in autochessSampleSeason.enemies.values)
        for (final enemy in enemies) enemy.enemyId,
    };
    for (final mode in autochessSampleSeason.modes) {
      expect(special, containsAll(mode.inactiveEnemyIds), reason: mode.id);
    }
  });

  group('the numbers of a bond', () {
    AutochessBond bond(String id) =>
        autochessSampleSeason.bonds.singleWhere((bond) => bond.id == id);

    test('grow with its stacks and stop at the maximum', () {
      final core = bond(sampleCoreBond);
      expect(core.textAt(0), contains('+23%</>'));
      expect(core.textAt(0), contains('+10.0%</>'));
      expect(core.textAt(10), contains('+32%</>'));
      expect(core.textAt(10), contains('+22.5%</>'));
      expect(core.textAt(1000), contains('+50.0%</>'));
      expect(core.textAt(3), isNot(contains('{')));
    });

    test('without a percentage are written as they are', () {
      final victoria = bond(sampleTextStepsBond);
      expect(victoria.textAt(0), contains('SP <@ba.vup>+5</>'));
      expect(victoria.textAt(10), contains('SP <@ba.vup>+7</>'));
    });

    test('round a half up, though it is stored a little below', () {
      const value = AutochessTextValue(base: 0.285, percent: true);
      expect(value.textAt(0), '29%');
    });

    test('can fall, down to the maximum', () {
      const value = AutochessTextValue(base: 1, perStack: -0.1, max: 0.5);
      expect(value.at(2), closeTo(0.8, 1e-9));
      expect(value.at(20), 0.5);
    });

    test('a placeholder without a number stays', () {
      const bond = AutochessBond(
        id: 'x',
        name: 'x',
        kind: AutochessBondKind.regular,
        counts: [1],
        text: '{0:0} and {1:0%}',
        values: [AutochessTextValue(base: 2)],
      );
      expect(bond.textAt(0), '2 and {1:0%}');
    });
  });

  test('a season runs from its start to its end', () {
    const season = AutochessSeasonInfo(
      id: 'x',
      name: 'x',
      startTime: 100,
      endTime: 200,
    );
    expect(season.isRunningAt(99), isFalse);
    expect(season.isRunningAt(100), isTrue);
    expect(season.isRunningAt(200), isTrue);
    expect(season.isRunningAt(201), isFalse);
    const permanent = AutochessSeasonInfo(id: 'x', name: 'x', startTime: 100);
    expect(permanent.isRunningAt(1 << 40), isTrue);
  });
}
