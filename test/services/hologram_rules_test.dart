import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/packs/crisis.dart';
import 'package:arknight_nexus/domain/packs/level_index.dart';
import 'package:arknight_nexus/services/hologram_rules.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fixtures/packs/crisis/crisis_fixture.dart';

void main() {
  late CrisisData data;
  setUpAll(() => data = crisisFixtureData(RegionCode.kr));

  HologramStage stage(String id) => data.find('level_recalrune_$id')!.$2;
  List<String> on(HologramStage stage, List<String> chosen) =>
      [for (final contract in activeContracts(stage, chosen)) contract.id];

  Map<String, HologramEnemy> enemies(
    String id,
    List<String> chosen, {
    bool withIndex = true,
  }) {
    final stageId = 'level_recalrune_$id';
    return {
      for (final enemy in hologramEnemies(
        stage(id),
        activeContracts(stage(id), chosen),
        crisisFixtureDetail(stageId),
        entry: withIndex ? crisisFixtureIndex(stageId) : null,
      ))
        enemy.enemy.enemyId: enemy,
    };
  }

  group('the contracts of a stage', () {
    test('are grouped by how they are picked', () {
      final groups = hologramGroups(stage('01-01'));
      expect(
        [for (final group in groups) group.kind],
        [
          HologramGroupKind.fixed,
          HologramGroupKind.chooseOne,
          HologramGroupKind.free,
          ...List.filled(4, HologramGroupKind.exclusive),
        ],
      );
      expect([for (final c in groups.first.contracts) c.id], ['base']);
      expect(
        [for (final c in groups[1].contracts) c.id],
        ['enemy_leveltype_attribute_a', 'enemy_leveltype_attribute_b'],
      );
      // None is lost.
      for (final season in data.seasons) {
        for (final stage in season.stages) {
          expect(
            {
              for (final group in hologramGroups(stage))
                for (final contract in group.contracts) contract.id,
            },
            {for (final contract in stage.contracts) contract.id},
          );
        }
      }
    });

    test('that are mandatory are on from the start', () {
      expect(
        on(stage('01-01'), const []),
        ['base', 'enemy_leveltype_attribute_a'],
      );
    });

    test('keep one of a group, and nothing the stage does not have', () {
      expect(
        on(stage('01-01'), const [
          'gone',
          'char_groatk_2',
          'char_groatk_3',
          'enemy_leveltype_attribute_b',
        ]),
        ['base', 'enemy_leveltype_attribute_b', 'char_groatk_2'],
      );
    });

    test('are switched by a tap', () {
      final first = stage('01-01');
      List<String> tap(List<String> chosen, String id) =>
          toggleContract(first, activeContracts(first, chosen), id);

      // Mandatory ones cannot be switched off, only exchanged.
      expect(tap(const [], 'base'), contains('base'));
      expect(
        tap(const [], 'enemy_leveltype_attribute_a'),
        contains('enemy_leveltype_attribute_a'),
      );
      expect(
        tap(const [], 'enemy_leveltype_attribute_b'),
        ['base', 'enemy_leveltype_attribute_b'],
      );

      final picked = tap(const [], 'char_groatk_2');
      expect(picked, contains('char_groatk_2'));
      final exchanged = tap(picked, 'char_groatk_3');
      expect(exchanged, contains('char_groatk_3'));
      expect(exchanged, isNot(contains('char_groatk_2')));
      expect(tap(exchanged, 'char_groatk_3'), isNot(contains('char_groatk_3')));
      expect(tap(picked, 'gone'), picked);
    });

    test('give at most 25 in every stage', () {
      final scores = [
        for (final season in data.seasons)
          for (final stage in season.stages) maxHologramScore(stage),
      ];
      expect(scores, List.filled(8, 25));
    });

    test('add up their scores', () {
      expect(
        hologramScore(
          activeContracts(stage('01-01'), const [
            'enemy_patrt_5',
            'char_groatk_3',
          ]),
        ),
        8,
      );
    });
  });

  group('the enemies of 01-01', () {
    test('come with the group the level turns on by itself', () {
      final list = enemies('01-01', const []);
      expect(list['enemy_1083_sotiab']!.count, 11);
      expect(list['enemy_1083_sotiab_2']!.count, 2);
      expect(list, isNot(contains('enemy_1109_uabone_2')));
      expect(list, isNot(contains('enemy_1081_sotisd_2')));
      expect(list['enemy_1506_patrt']!.count, 1);
    });

    test('are others when a contract switches the groups', () {
      final list = enemies('01-01', const ['enemy_sotiab_3']);
      expect(list['enemy_1083_sotiab']!.count, 11);
      expect(list['enemy_1109_uabone_2']!.count, 2);
      expect(list, isNot(contains('enemy_1083_sotiab_2')));
    });

    test('have the numbers of all contracts together', () {
      // Patriot: 45000 HP, 1600 ATK. Base +100 % HP and +25 % ATK, its own
      // contract +200 % HP, the one for ranks 150 % HP.
      final list = enemies('01-01', const [
        'enemy_patrt_5',
        'enemy_leveltype_attribute_b',
        'enemy_movespeed_2',
      ]);
      final boss = list['enemy_1506_patrt']!;
      expect(boss.stats.maxHp, 45000 * 1.5 * (1 + 1 + 2));
      expect(boss.stats.atk, 1600 * 1.25);
      expect(boss.stats.def, 500);
      expect(boss.stats.attackSpeed, 150);
      expect(boss.stats.moveSpeed, closeTo(0.4 * 1.4, 1e-9));
      expect(boss.changed, {
        'maxHp': 45000,
        'atk': 1600,
        'moveSpeed': 0.4,
        'attackSpeed': 100,
      });
      expect(boss.hasMoreEffects, isTrue);

      // An elite is not in the contract for normal enemies and bosses.
      expect(list['enemy_1084_sotidm']!.stats.maxHp, 16000);
      expect(list['enemy_1084_sotidm']!.stats.attackSpeed, 100);
    });

    test('are all listed without counts when the index is missing', () {
      final list = enemies('01-01', const [], withIndex: false);
      expect(list, hasLength(11));
      expect(list.values.every((enemy) => enemy.count == null), isTrue);
      expect(list.values.any((enemy) => enemy.isConditional), isFalse);
      expect(list['enemy_1077_sotihd']!.stats.maxHp, 5800);
    });
  });

  test('a replaced enemy leaves the list and hands on its count', () {
    final before = enemies('01-02', const []);
    expect(before['enemy_1034_laxe']!.count, 2);
    expect(before, isNot(contains('enemy_1339_bhrgrd')));

    final after = enemies('01-02', const ['enemy_replace_laxe_2']);
    expect(after, isNot(contains('enemy_1034_laxe')));
    expect(after['enemy_1339_bhrgrd']!.count, 2);
  });

  test('a contract changes the enemy it brings', () {
    final before = enemies('02-02', const []);
    expect(before['enemy_1268_nhnrs']!.count, 3);
    expect(before, isNot(contains('enemy_1275_dwlock')));
    // Only the level names it, with no spawn: something may bring it.
    expect(before['enemy_1267_nhpbr_b']!.isConditional, isTrue);
    expect(before['enemy_1267_nhpbr_b']!.count, isNull);

    final after = enemies('02-02', const ['enemy_nhnrs_2']);
    expect(after, isNot(contains('enemy_1268_nhnrs')));
    final locks = after['enemy_1275_dwlock']!;
    expect(locks.count, 3);
    final base = [
      for (final contract in activeContracts(stage('02-02'), const []))
        for (final effect in contract.effects)
          if (effect.kind == HologramEffectKind.enemyPart &&
              effect.isFor('enemy_1275_dwlock', 'ELITE'))
            effect.stats['maxHp'] ?? 0,
    ].fold<double>(0, (sum, part) => sum + part);
    expect(locks.stats.maxHp, 12000 * (1 + base + 1));
  });

  test('an enemy of a branch comes with the contract that opens it', () {
    // Both come from branches only, and the level file has the devices of
    // two groups without spawns start them.
    const eater = 'enemy_1266_nhapos';
    const sentinel = 'enemy_1073_dscout_2';
    Set<String> branches(List<String> chosen, {bool withIndex = true}) {
      final list = enemies('02-04', chosen, withIndex: withIndex);
      expect(list['enemy_1272_nhtank'], isNotNull);
      for (final id in const [eater, sentinel]) {
        expect(list[id]?.count, isNull);
        expect(list[id]?.isConditional, list[id] == null ? null : withIndex);
      }
      return list.keys.toSet().intersection(const {eater, sentinel});
    }

    expect(branches(const []), isEmpty);
    // Names no enemy; another contract tells what its group brings.
    expect(branches(const ['enemy_skyland_2']), {eater});
    expect(branches(const ['enemy_skyland_3_a']), {sentinel});
    expect(branches(const ['enemy_skyland_3_b']), {eater});
    expect(branches(const [], withIndex: false), {eater, sentinel});
  });

  test('an enemy of a branch no contract tells of may always come', () {
    const id = 'enemy_1077_sotihd';
    final list = hologramEnemies(
      const HologramStage(
        id: 'x',
        levelId: 'x',
        code: 'x',
        title: 'x',
        contracts: [
          HologramContract(
            id: 'device',
            score: 1,
            effects: [
              HologramEffect(
                kind: HologramEffectKind.groupsOn,
                groups: ['device'],
              ),
            ],
          ),
        ],
      ),
      const [],
      crisisFixtureDetail('level_recalrune_01-01'),
      entry: const LevelIndexEntry(
        levelId: 'x',
        enemies: [LevelIndexEnemy(enemyId: id, branchCount: 1)],
      ),
    );
    expect(list.single.enemy.enemyId, id);
    expect(list.single.isConditional, isTrue);
  });

  group('a change', () {
    test('multiplies the factors and adds up the parts', () {
      final change = HologramEnemyChange()
        ..add(
          const HologramEffect(
            kind: HologramEffectKind.enemyAdd,
            stats: {'def': 100},
          ),
        )
        ..add(
          const HologramEffect(
            kind: HologramEffectKind.enemyFactor,
            stats: {'def': 2, 'atk': 1.5},
          ),
        )
        ..add(
          const HologramEffect(
            kind: HologramEffectKind.enemyFactor,
            stats: {'atk': 2},
          ),
        )
        ..add(
          const HologramEffect(
            kind: HologramEffectKind.enemyPart,
            stats: {'def': 0.5, 'maxHp': -3},
          ),
        )
        ..add(
          const HologramEffect(
            kind: HologramEffectKind.enemyPart,
            stats: {'def': 0.5},
          ),
        );
      final base = crisisFixtureDetail('level_recalrune_01-01')
          .enemies
          .firstWhere((enemy) => enemy.enemyId == 'enemy_1078_sotisc')
          .stats;
      final stats = change.applyTo(base);
      expect(stats.def, (300 + 100) * 2 * (1 + 0.5 + 0.5));
      expect(stats.atk, 300 * 1.5 * 2);
      expect(stats.maxHp, 0);
      // It has no range to scale.
      expect(
        (HologramEnemyChange()
              ..add(
                const HologramEffect(
                  kind: HologramEffectKind.enemyFactor,
                  stats: {'rangeRadius': 2},
                ),
              ))
            .applyTo(base)
            .rangeRadius,
        base.rangeRadius,
      );
    });

    test('takes an unset attack speed for the usual one', () {
      final base = crisisFixtureDetail('level_recalrune_02-02').enemies.first;
      expect(base.stats.attackSpeed, 0);
      final stats = (HologramEnemyChange()
            ..add(
              const HologramEffect(
                kind: HologramEffectKind.enemyAdd,
                stats: {'attackSpeed': 20},
              ),
            ))
          .applyTo(base.stats);
      expect(stats.attackSpeed, 120);
    });
  });

  group('what the contracts change for the player', () {
    test('is one number per kind and per classes', () {
      final numbers = hologramNumbers(
        activeContracts(stage('01-01'), const [
          'char_cost_2',
          'char_exclude_medic_2',
        ]),
      );
      expect(
        [
          for (final number in numbers)
            (number.kind, number.value, number.professions),
        ].toString(),
        [
          (HologramEffectKind.lifePoints, 2.0, const <String>[]),
          (HologramEffectKind.costAdd, 7.0, const <String>[]),
          (HologramEffectKind.exclude, 0.0, const ['Medic']),
        ].toString(),
      );
    });

    test('joins two of the same', () {
      HologramContract contract(HologramEffectKind kind, double value) =>
          HologramContract(
            id: '$value',
            score: 1,
            effects: [HologramEffect(kind: kind, value: value)],
          );
      double both(HologramEffectKind kind, double a, double b) =>
          hologramNumbers([contract(kind, a), contract(kind, b)]).single.value;

      expect(both(HologramEffectKind.costAdd, 3, 4), 7);
      expect(both(HologramEffectKind.costFactor, 2, 1.5), 3);
      expect(both(HologramEffectKind.deployLimit, -4, -1), -5);
      expect(both(HologramEffectKind.squadLimit, 7, 9), 7);
    });
  });

  test('the contracts that only their text explains are told apart', () {
    final first = stage('01-01');
    final active = activeContracts(first, const [
      'enemy_patrt_5',
      'enemy_movespeed_2',
      'enemy_sotiab_3',
      'char_highp_2',
    ]);
    List<String> ids(LevelIndexEntry? entry) => [
          for (final contract in textOnlyContracts(active, entry: entry))
            contract.id,
        ];
    expect(
      ids(crisisFixtureIndex(first.id)),
      ['base', 'enemy_patrt_5', 'char_highp_2'],
    );
    // A group none of the level's spawns is in switches something else.
    expect(
      ids(const LevelIndexEntry(levelId: 'x')),
      contains('enemy_sotiab_3'),
    );
    // Without the index the enemies are the same whatever group is on.
    expect(ids(null), contains('enemy_sotiab_3'));
  });
}
