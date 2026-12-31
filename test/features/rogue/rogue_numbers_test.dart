import 'dart:convert';

import 'package:arknight_nexus/domain/packs/level_index.dart';
import 'package:arknight_nexus/domain/packs/rogue_guide.dart';
import 'package:arknight_nexus/features/rogue/rogue_enemies.dart';
import 'package:arknight_nexus/features/rogue/rogue_enemies_tab.dart';
import 'package:arknight_nexus/features/rogue/rogue_numbers.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fixtures/packs/rogue/rogue_fixture.dart';

const _duck = 'enemy_2133_shdopl';
const _copy = 'enemy_1347_fyshp_2_b';

/// [enemyId] of theme 6 as the fixture has it, which leaves the numbers of
/// levels out, with [changes] to its entry per level.
RogueEnemy _enemy(
  String enemyId, [
  Map<String, Map<String, Object?>> changes = const {},
]) {
  final json = jsonDecode(jsonEncode(rogueFixtureLevels.toJson())) as Map;
  for (final MapEntry(key: level, value: change) in changes.entries) {
    ((json['levels'] as Map)['obt/roguelike/ro6/level_rogue6_$level']
            as Map)['enemies']
        .cast<Map<String, Object?>>()
        .singleWhere((Map<String, Object?> enemy) => enemy['id'] == enemyId)
        .addAll(change);
  }
  return buildRogueEnemies(
    rogueFixtureGuides['rogue_6']!,
    LevelIndexShard.fromJson(json.cast()).levels,
    rogueFixtureSnapshot.enemies,
  ).singleWhere((enemy) => enemy.enemyId == enemyId);
}

RogueNumbersView? _numbers(RogueEnemy enemy) =>
    rogueNumbersOf(enemy, enemy.appearances, emergency: false);

List<String> _ids(List<RogueOperation> operations) =>
    [for (final operation in operations) operation.id];

void main() {
  test('an enemy no level changes has the numbers of the table', () {
    final view = _numbers(_enemy(_duck))!;
    expect(view.isSingle, isTrue);
    expect(view.someUnknown, isFalse);
    expect([
      view.hp.low,
      view.atk.low,
      view.def.low,
      view.res.low
    ], [
      5000,
      320,
      100,
      20,
    ]);
  });

  test('what a level leaves out stays the table\'s', () {
    // As the CN and KR files of ro6_b_5 do it.
    final enemy = _enemy('enemy_1331_cbsisy_2', {
      'b-5': {
        'values': {'hp': 60000},
      },
    });
    final view = _numbers(enemy)!;
    expect([
      view.hp.low,
      view.atk.low,
      view.def.low,
      view.res.low
    ], [
      60000,
      250,
      900,
      10,
    ]);
    expect(view.isSingle, isTrue);
  });

  test('operations that differ give a range and who has its ends', () {
    final view = _numbers(
      _enemy(_duck, {
        '1-1': {
          'stats': true,
          'values': {'hp': 6000, 'atk': 320},
        },
        '3-1': {
          'stats': true,
          'values': {'hp': 4500, 'def': 200},
        },
      }),
    )!;
    expect(view.isSingle, isFalse);
    expect((view.hp.low, view.hp.high), (4500, 6000));
    expect(_ids(view.hp.lowIn), ['ro6_n_3_1']);
    expect(_ids(view.hp.highIn), ['ro6_n_1_1']);
    expect(view.atk.isSingle, isTrue);
    expect(view.atk.lowIn, isEmpty);
    expect((view.def.low, view.def.high), (100, 200));
    expect(view.someUnknown, isFalse);
  });

  test('a level without its numbers in the index is left out and said', () {
    final some = _enemy(_duck, {
      '3-1': {'stats': true},
    });
    expect(_numbers(some)!.someUnknown, isTrue);
    expect(_numbers(some)!.hp.high, 5000);
    expect(
      _numbers(
        _enemy(_duck, {
          '1-1': {'stats': true},
          '3-1': {'stats': true},
        }),
      ),
      isNull,
    );
  });

  test('a copy only a level defines has the numbers of the level', () {
    // The index of before had the flag alone.
    expect(_enemy(_copy).stats, isNull);
    expect(_numbers(_enemy(_copy)), isNull);
    final view = _numbers(
      _enemy(_copy, {
        '3-1': {
          'values': {'hp': 25000, 'atk': 650, 'def': 100, 'res': 25.0},
        },
      }),
    )!;
    expect((view.hp.low, view.res.low), (25000, 25));
    // A part of them is no answer: there is no table to fill it from.
    expect(
      _numbers(
        _enemy(_copy, {
          '3-1': {
            'values': {'hp': 25000},
          },
        }),
      ),
      isNull,
    );
  });

  test('an enemy a level defines whole takes nothing from the table', () {
    RogueNumbersView? of(Map<String, num> values) => rogueNumbersOf(
          _enemy(_duck, {
            '1-1': {'stats': true, 'ownData': true, 'values': values},
          }),
          _enemy(_duck, {
            '1-1': {'stats': true, 'ownData': true, 'values': values},
          }).appearances.where(
                (appearance) => appearance.operation.id == 'ro6_n_1_1',
              ),
          emergency: false,
        );
    expect(of({'hp': 1}), isNull);
    expect(of({'hp': 1, 'atk': 2, 'def': 3, 'res': 4})!.atk.low, 2);
  });

  test('the text of a range runs from the low estimate to the high one', () {
    const range = RogueStatRange(low: 1000, high: 2000);
    expect(rogueRangeText(range, null, 6), '1,000–2,000');
    expect(rogueRangeText(range, 20, 1), '1,000–2,000');
    // 1 + 0.2 * 5 of the lowest, 1.2 ^ 5 of the highest.
    expect(rogueRangeText(range, 20, 6), '1,000–2,000 → 2,000–4,977');
    // What starts at 0 grows from 0.
    expect(
      rogueRangeText(const RogueStatRange(low: 0, high: 100), 20, 2),
      '0–100 → 0–120',
    );
  });
}
