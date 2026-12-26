import 'dart:convert';
import 'dart:io';

import 'package:arknight_nexus/domain/stage.dart';
import 'package:arknight_nexus/raw_models/level_data.dart';
import 'package:arknight_nexus/raw_models/raw_helpers.dart';
import 'package:arknight_nexus/services/normalizers/stage_rune_applier.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('the difficulty a stage is played at', () {
    StageSummary stage({
      String difficulty = 'NORMAL',
      String diffGroup = 'NONE',
    }) =>
        StageSummary(
          stageId: 'x',
          code: 'X-1',
          name: 'X',
          zoneId: 'zone',
          stageType: 'MAIN',
          difficulty: difficulty,
          diffGroup: diffGroup,
          apCost: 6,
        );

    test('follows the stage table, with Adverse Environment at four stars', () {
      expect(stageRuneDifficulty(stage()), 'NORMAL');
      expect(stageRuneDifficulty(stage(diffGroup: 'NORMAL')), 'NORMAL');
      expect(stageRuneDifficulty(stage(difficulty: 'FOUR_STAR')), 'FOUR_STAR');
      // `tough_10-06`: NORMAL in the table, FOUR_STAR runes in its file.
      expect(stageRuneDifficulty(stage(diffGroup: 'TOUGH')), 'FOUR_STAR');
      expect(stageRuneDifficulty(stage(difficulty: 'SIX_STAR')), 'SIX_STAR');
      expect(stageRuneDifficulty(stage(diffGroup: 'EASY')), 'EASY');
    });

    test('a mask holds for its own difficulties and ALL for every one', () {
      expect(runeAppliesAt('ALL', 'NORMAL'), isTrue);
      expect(runeAppliesAt('ALL', 'SIX_STAR'), isTrue);
      expect(runeAppliesAt('FOUR_STAR', 'FOUR_STAR'), isTrue);
      expect(runeAppliesAt('FOUR_STAR', 'NORMAL'), isFalse);
      expect(runeAppliesAt('NORMAL, FOUR_STAR', 'FOUR_STAR'), isTrue);
      expect(runeAppliesAt('NORMAL, FOUR_STAR', 'SIX_STAR'), isFalse);
      expect(runeAppliesAt('NONE', 'NORMAL'), isFalse);
      expect(runeAppliesAt('', 'NORMAL'), isFalse);
      // The bit set some levels write; CN has ALL for the same runes.
      expect(runeAppliesAt('7', 'NORMAL'), isTrue);
      expect(runeAppliesAt('7', 'FOUR_STAR'), isTrue);
    });

    test('a partial bit set is not a known mask', () {
      for (final mask in ['ALL', '7', 'NONE', 'NORMAL, FOUR_STAR', 'EASY']) {
        expect(isKnownDifficultyMask(mask), isTrue, reason: mask);
      }
      for (final mask in ['3', '', 'SEVEN_STAR']) {
        expect(isKnownDifficultyMask(mask), isFalse, reason: mask);
      }
    });
  });

  group('1-7', () {
    late RawLevelData level;

    setUpAll(() async {
      level = await _level('level_main_01-07.json');
    });

    test('has no rule at the normal difficulty', () {
      final rules = StageRuneApplier(level);

      expect(rules.rules, isEmpty);
      expect(rules.changesOptions, isFalse);
      expect(rules.enemyFactors('enemy_1002_nsabr'), isEmpty);
      expect(rules.initialDangerLevel, isNull);
    });

    test('Challenge Mode: one life point, stronger enemies, half the DP', () {
      final rules = StageRuneApplier(level, difficulty: 'FOUR_STAR');

      expect(rules.changesOptions, isTrue);
      final options = rules.options(_options);
      expect(options.maxLifePoint, 1);
      // `cbuff_cost_recovery` 2: the game's "recovery speed halved".
      expect(options.costIncreaseTime, 2);
      expect(options.initialCost, 10);
      expect(options.characterLimit, 8);
      expect(options.maxCost, 99);
      expect(options.moveMultiplier, 0.5);

      expect(rules.enemyFactors('enemy_1002_nsabr'), {
        'atk': 1.2,
        'def': 1.2,
        'maxHp': 1.2,
      });
      expect(
        [for (final rule in rules.rules) (rule.key, rule.kind)],
        [
          ('gbuff_lifepoint', StageRuleKind.lifePoint),
          ('ebuff_attribute', StageRuleKind.enemyAttributes),
          ('cbuff_cost_recovery', StageRuleKind.costRecovery),
        ],
      );
      expect(rules.rules[0].number('value'), 1);
      expect(rules.rules[1].number('max_hp'), 1.2);
      expect(rules.rules[1].ids('enemy'), isEmpty);
      expect(rules.rules[2].number('scale'), 2);
    });

    test('multiplies the stats and rounds the whole ones', () {
      final rules = StageRuneApplier(level, difficulty: 'FOUR_STAR');
      const stats = EnemyStats(
        maxHp: 1650,
        atk: 201,
        def: 99,
        magicResistance: 20,
        moveSpeed: 1.1,
        attackSpeed: 100,
        baseAttackTime: 2,
        blockCnt: 1,
        massLevel: 1,
        rangeRadius: 0,
        lifePointReduce: 1,
        hpRecoveryPerSec: 0,
        applyWay: 'MELEE',
        motion: 'WALK',
        immunities: ['stun'],
      );

      final changed = rules.applyRules(
        stats,
        factors: rules.enemyFactors('any'),
      );
      expect(changed.maxHp, 1980);
      expect(changed.atk, 241); // 241.2
      expect(changed.def, 119); // 118.8
      expect(changed.magicResistance, 20);
      expect(changed.moveSpeed, 1.1);
      expect(changed.immunities, ['stun']);
      // Nothing to apply gives the same stats back.
      expect(identical(rules.applyRules(stats), stats), isTrue);
    });
  });

  group('10-7 Adverse Environment', () {
    late RawLevelData level;

    setUpAll(() async {
      level = await _level('level_tough_10-06.json');
    });

    test('multiplies only the enemies a rule lists', () {
      final rules = StageRuneApplier(level, difficulty: 'FOUR_STAR');

      expect(rules.enemyFactors('enemy_1222_dpvt'), {
        'atk': 1.2,
        'def': 1.2,
        'maxHp': 1.2,
      });
      // Its own rule, with HP at ×1: not a change.
      expect(rules.enemyFactors('enemy_1220_dzoms'), {'atk': 1.2, 'def': 1.2});
      expect(rules.enemyFactors('enemy_unlisted'), isEmpty);
      expect(rules.changesOptions, isFalse);

      final listed = rules.rules.first;
      expect(listed.kind, StageRuleKind.enemyAttributes);
      expect(listed.ids('enemy'), [
        'enemy_1222_dpvt',
        'enemy_1223_dmech',
        'enemy_1229_darmy_2',
        'enemy_1224_dsuply_2',
      ]);
      // The list is not a number of the rule.
      expect(listed.number('enemy'), isNull);
    });

    test('is a plain level when read at the normal difficulty', () {
      final rules = StageRuneApplier(level);

      expect(rules.rules, isEmpty);
      expect(rules.enemyFactors('enemy_1222_dpvt'), isEmpty);
    });
  });

  group('15-3 six-star', () {
    late RawLevelData level;

    setUpAll(() async {
      level = await _level('level_main_15-02.json');
    });

    test('applies the base rules and lists what it does not read', () {
      final rules = StageRuneApplier(level, difficulty: 'SIX_STAR');

      expect(rules.options(_options).maxLifePoint, 1);
      // Two rules for every enemy: they multiply.
      expect(rules.enemyFactors('enemy_10073_mpcar'), {
        'atk': 1.1,
        'def': 1.1,
        'maxHp': 1.2,
        'moveSpeed': 1.3,
      });
      expect(
        [for (final rule in rules.rules) (rule.key, rule.kind)],
        [
          ('global_lifepoint', StageRuleKind.lifePoint),
          ('enemy_attribute_mul', StageRuleKind.enemyAttributes),
          // The level's own devices, which fight for the player.
          ('char_attribute_mul', StageRuleKind.allyAttributes),
          ('enemy_attribute_mul', StageRuleKind.enemyAttributes),
        ],
      );
      // The name other runes find the rule by is no value of it.
      expect(
        rules.rules[1].values.map((value) => value.key),
        ['atk', 'def', 'max_hp'],
      );
      expect(
        rules.rules[2].values.map((value) => value.key),
        ['max_hp', 'atk', 'def', 'char'],
      );
      expect(rules.rules[2].ids('char'), hasLength(6));
    });

    test('a group only a selectable condition switches on stays off', () {
      final normal = StageRuneApplier(level);
      final sixStar = StageRuneApplier(level, difficulty: 'SIX_STAR');

      expect(level.optionalRunes.keys, [
        'rune_level1_1',
        'rune_level1_2',
        'rune_level2_1',
        'rune_level2_2',
      ]);
      expect(normal.hiddenGroup('sixstar'), isFalse);
      expect(sixStar.hiddenGroup('sixstar'), isFalse);
      // No rune of the file names it: something else decides.
      expect(sixStar.hiddenGroup('elsewhere'), isNull);
    });
  });

  group('PV-S-5, with a group per difficulty and a replaced enemy', () {
    late RawLevelData level;

    setUpAll(() async {
      level = await _level('level_act38side_sub-1-5.json');
    });

    test('normal: the rule for every difficulty and the normal group', () {
      final rules = StageRuneApplier(level);

      expect(rules.enemyFactors('enemy_10031_cnvsld_2'), {
        'atk': 1.2,
        'def': 1.2,
        'maxHp': 1.2,
      });
      expect(rules.hiddenGroup('normal'), isTrue);
      expect(rules.hiddenGroup('fstar'), isFalse);
      expect(
        rules.spawnedEnemy('enemy_10031_cnvsld_2'),
        'enemy_10031_cnvsld_2',
      );
      expect(rules.changesOptions, isFalse);
      expect(
        [for (final rule in rules.rules) (rule.key, rule.kind)],
        [
          ('env_system_new', StageRuleKind.other),
          ('enemy_attribute_mul', StageRuleKind.enemyAttributes),
        ],
      );
    });

    test('Challenge Mode: both multipliers, the other group, another enemy',
        () {
      final rules = StageRuneApplier(level, difficulty: 'FOUR_STAR');

      final factors = rules.enemyFactors('enemy_10031_cnvsld_2');
      expect(factors.keys, ['atk', 'def', 'maxHp']);
      for (final factor in factors.values) {
        expect(factor, closeTo(1.32, 1e-9));
      }
      expect(rules.hiddenGroup('fstar'), isTrue);
      expect(rules.hiddenGroup('normal'), isFalse);
      expect(
        rules.spawnedEnemy('enemy_10031_cnvsld_2'),
        'enemy_10037_cnvpcar_2',
      );
      expect(rules.options(_options).maxLifePoint, 1);

      final replace = rules.rules.firstWhere(
        (rule) => rule.kind == StageRuleKind.enemyReplace,
      );
      expect(replace.ids('key'), ['enemy_10031_cnvsld_2']);
      expect(replace.ids('value'), ['enemy_10037_cnvpcar_2']);
      // The groups show in the schedule, not in the list.
      expect(
        rules.rules.where((rule) => rule.key.contains('hidden_group')),
        isEmpty,
      );
    });
  });

  test('reads the danger level a security service floor starts at', () async {
    final rules = StageRuneApplier(await _level('level_lt05_01_ex.json'));

    expect(rules.initialDangerLevel, 2);
    expect(rules.changesOptions, isFalse);
    // The effects themselves are listed as the level writes them.
    expect(
      [for (final rule in rules.rules) (rule.key, rule.kind)],
      [
        ('legion_mode_enemy_boost', StageRuleKind.other),
        ('enemy_damage_scale_when_whether_blocked', StageRuleKind.other),
      ],
    );
    expect(rules.rules.last.number('damage_scale'), 0.7);
  });

  test('reads the blackboard newer levels write as a map', () {
    // The runes of CR-EX-4 (`level_act32side_ex04`), whose condition reads
    // "more initial DP, but DP does not recover".
    final level = RawLevelData.fromJson({
      'options': const <String, Object?>{},
      'mapData': const <String, Object?>{},
      'runes': [
        {
          'difficultyMask': 'FOUR_STAR',
          'key': 'global_lifepoint',
          'blackboard': {'value': 1.0},
        },
        {
          'difficultyMask': 'FOUR_STAR',
          'key': 'enemy_attribute_mul',
          'blackboard': {'atk': 1.1, 'def': 1.2, 'max_hp': 1.2},
        },
        {
          'difficultyMask': 'FOUR_STAR',
          'key': 'global_cost_recovery_mul',
          'blackboard': {'scale': 99999.0},
        },
        {
          'difficultyMask': 'FOUR_STAR',
          'key': 'global_initial_cost_add',
          'blackboard': {'value': 25.0},
        },
      ],
    });
    final rules = StageRuneApplier(level, difficulty: 'FOUR_STAR');

    final options = rules.options(
      const StageOptions(
        characterLimit: 8,
        maxLifePoint: 3,
        initialCost: 0,
        maxCost: 99,
        costIncreaseTime: 1,
      ),
    );
    expect(options.maxLifePoint, 1);
    expect(options.initialCost, 25);
    expect(options.costIncreaseTime, 99999);
    expect(rules.enemyFactors('x'), {'atk': 1.1, 'def': 1.2, 'maxHp': 1.2});
  });

  group('rules made by hand', () {
    RawLevelData levelOf(
      List<RawLevelRune> runes, {
      List<RawTokenInst> tokens = const [],
    }) =>
        RawLevelData(
          options: const RawLevelOptions(
            characterLimit: 8,
            maxLifePoint: 3,
            initialCost: 10,
            maxCost: 99,
            costIncreaseTime: 1,
          ),
          mapData: const RawMapData(),
          runes: runes,
          tokenInsts: tokens,
        );

    RawLevelRune rune(
      String key,
      Map<String, Object> values, {
      String mask = 'ALL',
      String? professionMask,
      String? buildableMask,
    }) =>
        RawLevelRune(
          difficultyMask: mask,
          key: key,
          professionMask: professionMask,
          buildableMask: buildableMask,
          blackboard: [
            for (final MapEntry(:key, :value) in values.entries)
              RawBlackboard(
                key: key,
                value: value is num ? value.toDouble() : 0,
                valueStr: value is String ? value : null,
              ),
          ],
        );

    test('a smaller deployment limit, as 6-1 Challenge Mode has it', () {
      final rules = StageRuneApplier(
        levelOf([
          rune('global_placable_char_num_add', {'value': -2}),
        ]),
      );

      expect(rules.options(_options).characterLimit, 6);
      expect(rules.rules.single.kind, StageRuleKind.deployLimit);
    });

    test('the older name of the deployment limit rule, as 1-1 has it', () {
      final rules = StageRuneApplier(
        levelOf([
          rune('gbuff_placable_char_num', {'value': -4}),
        ]),
      );

      expect(rules.options(_options).characterLimit, 4);
      expect(rules.rules.single.kind, StageRuleKind.deployLimit);
    });

    test('a rule adds to a stat, before another multiplies it', () {
      final rules = StageRuneApplier(
        levelOf([
          // SL-S-1 and MT-EX-1 Challenge Mode.
          rune('enemy_attribute_mul', {'atk': 1.2, 'def': 1.2}),
          rune('enemy_attribute_add', {'atk': 750, 'enemy': 'a'}),
          rune('enemy_attribute_add', {'magic_resistance': 30}),
        ]),
      );

      expect(rules.enemyAdds('a'), {'atk': 750.0, 'magicResistance': 30.0});
      expect(rules.enemyAdds('b'), {'magicResistance': 30.0});
      EnemyStats of(String id) => rules.applyRules(
            _stats,
            factors: rules.enemyFactors(id),
            adds: rules.enemyAdds(id),
          );
      expect(of('a').atk, 2400); // (1250 + 750) × 1.2
      expect(of('b').atk, 1500);
      expect(of('b').magicResistance, 50);
      expect(
        [for (final rule in rules.rules) rule.kind],
        [
          StageRuleKind.enemyAttributes,
          StageRuleKind.enemyAttributeAdds,
          StageRuleKind.enemyAttributeAdds,
        ],
      );
      expect(rules.rules[1].number('atk'), 750);
      expect(rules.rules[1].ids('enemy'), ['a']);
    });

    test('attack range and weight have rules of their own', () {
      final rules = StageRuneApplier(
        levelOf([
          // R8-6, 1-10, 2-8 Challenge Mode and CW-10.
          rune('enemy_attackradius_mul', {'scale': 1.5, 'enemy': 'a'}),
          rune('ebuff_attack_radius', {'range_scale': 2}),
          rune('ebuff_weight', {'value': 2, 'enemy': 'a'}),
          rune('enemy_weight_add', {'value': -5, 'enemy': 'b'}),
        ]),
      );

      EnemyStats of(String id, [EnemyStats stats = _stats]) => rules.applyRules(
            stats,
            factors: rules.enemyFactors(id),
            adds: rules.enemyAdds(id),
          );
      expect(of('a').rangeRadius, 6);
      expect(of('a').massLevel, 5);
      expect(of('b').rangeRadius, 4);
      // A weight does not go below zero.
      expect(of('b').massLevel, 0);
      expect(
        rules.rules.any((rule) => rule.kind == StageRuleKind.other),
        isFalse,
      );
      // -1 says "melee", not a range.
      final melee =
          EnemyStats.fromJson({..._stats.toJson(), 'rangeRadius': -1});
      expect(of('a', melee).rangeRadius, -1);
    });

    test('a rule under the bit set 7 holds, one under another is listed', () {
      // IG-5 writes its DP limit under 7.
      RawLevelRune read(int mask) => RawLevelRune.fromJson({
            'difficultyMask': mask,
            'key': 'cbuff_max_cost',
            'blackboard': {'max_cost': 30.0},
          });

      final every = StageRuneApplier(levelOf([read(7)]));
      expect(every.options(_options).maxCost, 30);
      expect(every.rules.single.kind, StageRuleKind.maxCost);

      final unknown = StageRuneApplier(levelOf([read(3)]));
      expect(unknown.options(_options).maxCost, 99);
      expect(unknown.rules.single.kind, StageRuleKind.other);
      expect(unknown.rules.single.values.first.key, 'difficultyMask');
      expect(unknown.rules.single.values.first.text, '3');
      expect(unknown.rules.single.number('max_cost'), 30);
    });

    test('a group only a rule with an unknown mask names stays a maybe', () {
      final rules = StageRuneApplier(
        levelOf([
          rune('level_hidden_group_enable', {'key': 'a'}, mask: '3'),
        ]),
      );

      expect(rules.hiddenGroup('a'), isNull);
    });

    test('an attribute name the page does not know is listed, not applied', () {
      // 4-4 Challenge Mode writes `map_hp`.
      final rules = StageRuneApplier(
        levelOf([
          rune('ebuff_attribute', {'atk': 1, 'map_hp': 1.5, 'move_speed': 2}),
        ]),
      );

      expect(rules.enemyFactors('x'), {'moveSpeed': 2.0});
      expect(
        [
          for (final rule in rules.rules)
            (rule.kind, rule.values.map((value) => value.key).join(' ')),
        ],
        [
          (StageRuleKind.enemyAttributes, 'atk move_speed'),
          (StageRuleKind.other, 'map_hp'),
        ],
      );
    });

    test('an excluded enemy keeps its stats', () {
      final rules = StageRuneApplier(
        levelOf([
          rune('enemy_attribute_mul', {'max_hp': 2, 'enemy_exclude': 'a|b'}),
        ]),
      );

      expect(rules.enemyFactors('a'), isEmpty);
      expect(rules.enemyFactors('c'), {'maxHp': 2.0});
      expect(rules.rules.single.ids('enemy_exclude'), ['a', 'b']);
    });

    test('a rule without the value its kind reads is listed as written', () {
      final rules = StageRuneApplier(
        levelOf([
          rune('global_lifepoint', {'other': 1}),
          rune('enemy_attribute_mul', {'enemy': 'a'}),
        ]),
      );

      expect(rules.changesOptions, isFalse);
      expect(
        [for (final rule in rules.rules) rule.kind],
        [StageRuleKind.other, StageRuleKind.other],
      );
    });

    test('a later rule on a group overrides an earlier one', () {
      final rules = StageRuneApplier(
        levelOf([
          rune('level_hidden_group_enable', {'key': 'a|b'}),
          rune('level_hidden_group_disable', {'key': 'b'}),
          rune('level_hidden_group_enable', {'key': 'c'}, mask: 'FOUR_STAR'),
        ]),
      );

      expect(rules.hiddenGroup('a'), isTrue);
      expect(rules.hiddenGroup('b'), isFalse);
      expect(rules.hiddenGroup('c'), isFalse);
      expect(rules.hiddenGroup('d'), isNull);
      expect(rules.rules, isEmpty);
    });

    test('switches the devices a rule names on or off', () {
      RawTokenInst token(String alias) => RawTokenInst(
            characterKey: 'trap',
            position: const RawGridPosition(row: 0, col: 0),
            alias: alias,
          );
      final rules = StageRuneApplier(
        levelOf(
          [
            rune('level_predefines_enable', {'on#1': 1, 'off#1': 0}),
            rune('level_predefines_enable', {'on#2': 1}, mask: 'FOUR_STAR'),
          ],
          tokens: [token('on#1'), token('off#1'), token('on#2')],
        ),
      );

      expect(rules.deviceState('on#1'), isTrue);
      expect(rules.deviceState('off#1'), isFalse);
      expect(rules.deviceState('on#2'), isNull);
      expect(rules.deviceState(null), isNull);
      expect(rules.isPlaceable('on#2'), isTrue);
      expect(rules.isPlaceable('off#1'), isFalse);
      expect(rules.isPlaceable(null), isFalse);
      expect(rules.rules, isEmpty);
    });

    test('lists what a device rule places that is no device', () {
      // TW-S-1 Challenge Mode brings operators along.
      final rules = StageRuneApplier(
        levelOf([
          rune('level_predefines_enable', {'char_196_sunbr': 1}),
        ]),
      );

      expect(rules.rules.single.kind, StageRuleKind.other);
      expect(rules.rules.single.values.single.key, 'char_196_sunbr');
    });

    test('a DP limit, as the supply stages of episode 12 have it', () {
      // 12-13: "the most DP is far lower", and supplies raise it again.
      final rules = StageRuneApplier(
        levelOf([
          rune('cbuff_max_cost', {'max_cost': 20, 'max_cost_ceil': 99}),
        ]),
      );

      expect(rules.changesOptions, isTrue);
      expect(rules.options(_options).maxCost, 20);
      expect(
        [
          for (final rule in rules.rules)
            (rule.kind, rule.values.map((value) => value.key).join(' ')),
        ],
        [
          (StageRuleKind.maxCost, 'max_cost'),
          (StageRuleKind.other, 'max_cost_ceil'),
        ],
      );
    });

    test('lists the attribute multipliers of the player\'s units', () {
      final rules = StageRuneApplier(
        levelOf([
          // DV-EX-5 Challenge Mode: the level's own devices are stronger.
          rune(
            'char_attribute_mul',
            {
              'max_hp': 1.8,
              'char': 'trap_076_bgarms|trap_078_rmtarms',
              'atk': 1.2,
              'rune_alias': 'basic',
            },
            professionMask: '1023',
            buildableMask: 'ALL',
          ),
          // 4-2 Challenge Mode: every unit, half the DEF.
          rune('cbuff_attribute', {'def': 0.5, 'side': 1}),
        ]),
      );

      // Nothing the page shows is a number of the player's units.
      expect(rules.changesOptions, isFalse);
      expect(rules.enemyFactors('x'), isEmpty);
      final [devices, all, rest] = rules.rules;
      expect(devices.kind, StageRuleKind.allyAttributes);
      expect(devices.ids('char'), ['trap_076_bgarms', 'trap_078_rmtarms']);
      expect(devices.number('max_hp'), 1.8);
      expect(devices.number('atk'), 1.2);
      expect(all.kind, StageRuleKind.allyAttributes);
      expect(all.ids('char'), isEmpty);
      expect(all.number('def'), 0.5);
      // A value the kind does not read is listed as written.
      expect(rest.kind, StageRuleKind.other);
      expect(rest.key, 'cbuff_attribute');
      expect(rest.values.single.key, 'side');
    });

    test('a rule with a target the page does not read is listed whole', () {
      final rules = StageRuneApplier(
        levelOf([
          // 15-8 six-star: only the caster crystal gains DEF.
          rune('char_attribute_mul', {
            'def': 1.3,
            'enemy': 'trap_233_mpmage',
            'char': 'trap_229_mpcata|trap_233_mpmage',
          }),
          // SL-S-2 Challenge Mode.
          rune('char_attribute_mul', {
            'max_hp': 2,
            'char_id': 'trap_123_stmbot',
          }),
          // 15-13 six-star.
          rune('char_attribute_mul', {'atk': 0.9, 'side': 'ALLY'}),
        ]),
      );

      expect(
        [
          for (final rule in rules.rules)
            (rule.kind, rule.values.map((value) => value.key).join(' ')),
        ],
        [
          (StageRuleKind.other, 'def enemy char'),
          (StageRuleKind.other, 'max_hp char_id'),
          (StageRuleKind.allyAttributes, 'atk side'),
        ],
      );
    });

    test('a rule for some classes or positions is listed with its masks', () {
      final rules = StageRuneApplier(
        levelOf([
          // 5-1 Challenge Mode: "melee units deal half the damage".
          rune(
            'cbuff_attribute',
            {'atk': 0.5},
            professionMask: '1023',
            buildableMask: 'MELEE',
          ),
          rune('char_cost_mul', {'scale': 1.5}, professionMask: 'TANK'),
          rune('char_respawntime_mul', {'scale': 2}, professionMask: '1023'),
        ]),
      );

      expect(
        [
          for (final rule in rules.rules)
            (
              rule.kind,
              [
                for (final value in rule.values)
                  value.text == null ? value.key : '${value.key}=${value.text}',
              ].join(' '),
            ),
        ],
        [
          (StageRuleKind.other, 'atk professionMask=1023 buildableMask=MELEE'),
          (StageRuleKind.other, 'scale professionMask=TANK'),
          (StageRuleKind.other, 'scale'),
        ],
      );
    });

    test('reads the masks of a rune as a number or a name', () {
      RawLevelRune read(Map<String, Object?> json) => RawLevelRune.fromJson({
            'difficultyMask': 'ALL',
            'key': 'char_exclude',
            'blackboard': const <Object?>[],
            ...json,
          });

      final every = read({'professionMask': 1023, 'buildableMask': 'ALL'});
      expect(every.professionMask, '1023');
      expect(every.isScoped, isFalse);
      expect(read({}).isScoped, isFalse);
      expect(read({'professionMask': 'MEDIC'}).isScoped, isTrue);
      expect(read({'professionMask': 34}).professionMask, '34');
      expect(read({'buildableMask': 'RANGED'}).isScoped, isTrue);
    });

    test('negative totals stop at zero', () {
      final rules = StageRuneApplier(
        levelOf([
          rune('global_placable_char_num_add', {'value': -20}),
          rune('global_initial_cost_add', {'value': -20}),
        ]),
      );

      final options = rules.options(_options);
      expect(options.characterLimit, 0);
      expect(options.initialCost, 0);
    });
  });
}

const _stats = EnemyStats(
  maxHp: 6000,
  atk: 1250,
  def: 300,
  magicResistance: 20,
  moveSpeed: 1,
  attackSpeed: 100,
  baseAttackTime: 2,
  blockCnt: 1,
  massLevel: 3,
  rangeRadius: 2,
  lifePointReduce: 1,
  hpRecoveryPerSec: 0,
  applyWay: 'RANGED',
  motion: 'WALK',
);

/// The numbers of 1-7.
const _options = StageOptions(
  characterLimit: 8,
  maxLifePoint: 10,
  initialCost: 10,
  maxCost: 99,
  costIncreaseTime: 1,
  moveMultiplier: 0.5,
);

Future<RawLevelData> _level(String name) async {
  final text = await File('test/support/fixtures/stage/$name').readAsString();
  return RawLevelData.fromJson(
    Map<String, Object?>.from(jsonDecode(text) as Map),
  );
}
