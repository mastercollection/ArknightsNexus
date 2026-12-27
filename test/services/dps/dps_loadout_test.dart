import 'package:arknight_nexus/domain/account_profile.dart';
import 'package:arknight_nexus/domain/user_data.dart';
import 'package:arknight_nexus/services/dps/dps_engine.dart';
import 'package:arknight_nexus/services/dps/dps_loadout.dart';
import 'package:flutter_test/flutter_test.dart';

import 'dps_fixtures.dart';

void main() {
  final chen = dpsOperators['char_010_chen']!;
  final exusiai = dpsOperators['char_103_angel']!;
  final kroos = dpsOperators['char_124_kroos']!;

  test('the full build is everything at its limit', () {
    final loadout = DpsLoadout.full(chen, id: 3);
    expect(loadout.elite, 2);
    expect(loadout.level, 90);
    expect(loadout.trust, 100);
    expect(loadout.moduleId, 'uniequip_003_chen');
    expect(loadout.moduleStage, 3);

    final low = DpsLoadout.full(kroos, id: 1);
    expect(low.elite, 1);
    expect(low.level, 55);
    expect(low.moduleId, isNull);
  });

  test('an account operator brings its levels, potential and module', () {
    final loadout = DpsLoadout.fromAccount(
      exusiai,
      const AccountOperator(
        operatorId: 'char_103_angel',
        elite: 2,
        level: 60,
        potential: 3,
        skillLevels: [9],
      ),
      id: 1,
    );
    expect(loadout.elite, 2);
    expect(loadout.level, 60);
    // The account counts from 0, the stats from 1.
    expect(loadout.potential, 4);
    expect(loadout.skillLevels, [9]);
    expect(loadout.moduleId, isNull);
    expect(loadout.trust, 100);

    final withModule = DpsLoadout.fromAccount(
      chen,
      const AccountOperator(
        operatorId: 'char_010_chen',
        elite: 2,
        level: 80,
        modules: {'uniequip_002_chen': 0, 'uniequip_003_chen': 2},
      ),
      id: 1,
    );
    expect(withModule.moduleId, 'uniequip_003_chen');
    expect(withModule.moduleStage, 2);
  });

  test('a plan brings its target', () {
    final loadout = DpsLoadout.fromPlan(
      chen,
      const UserPlanOperator(
        operatorId: 'char_010_chen',
        current: UserPlanOperatorState(elite: 1, level: 40),
        target: UserPlanOperatorState(
          elite: 2,
          level: 60,
          modules: [
            UserPlanModule(
              moduleId: 'uniequip_003_chen',
              currentStage: 0,
              targetStage: 1,
            ),
          ],
        ),
      ),
      id: 1,
    );
    expect(loadout.elite, 2);
    expect(loadout.level, 60);
    expect(loadout.moduleId, 'uniequip_003_chen');
    expect(loadout.moduleStage, 1);
  });

  test('fitting limits everything to what the operator can have', () {
    final loadout = const DpsLoadout(
      id: 1,
      operatorId: 'char_103_angel',
      elite: 0,
      level: 90,
      potential: 9,
      skillLevels: [10],
      moduleId: 'nope',
      moduleStage: 3,
    ).fitted(exusiai);
    expect(loadout.level, 50);
    expect(loadout.potential, 6);
    // Skills stop at level 4 before Elite 1.
    expect(loadout.skillLevels, [4]);
    expect(loadout.moduleId, isNull);
    expect(
      loadout.copyWith(elite: 1, skillLevels: [10]).fitted(exusiai).skillLevels,
      [7],
    );
  });

  test('a module counts from the level it opens at', () {
    final full = DpsLoadout.full(chen, id: 1);
    expect(full.moduleIn(chen), isNotNull);
    expect(full.copyWith(level: 59).moduleIn(chen), isNull);
    expect(full.copyWith(elite: 1).moduleIn(chen), isNull);
  });

  test('a skill is open from its promotion on', () {
    final full = DpsLoadout.full(exusiai, id: 1);
    expect(dpsOpenSkills(exusiai, full), [0]);
    expect(dpsOpenSkills(exusiai, full.copyWith(elite: 1)), isEmpty);
  });

  group('the saved state', () {
    test('comes back as it was', () {
      final state = DpsPageState(
        enemy: const DpsEnemy(
          defense: 700,
          resistance: 30,
          hp: 25000,
          count: 3,
          enemyId: 'enemy_1007_slime',
          enemyLevel: 1,
        ),
        loadouts: [
          DpsLoadout.full(chen, id: 1).copyWith(
            trust: 50,
            potential: 2,
            traitBonus: false,
            lines: {1: 3},
          ),
          DpsLoadout.full(kroos, id: 2),
        ],
      );
      final back = DpsPageState.fromJson(state.toJson());
      expect(back.enemy, state.enemy);
      expect(back.loadouts, hasLength(2));
      expect(back.toJson(), state.toJson());
      expect(back.loadouts.first.lines, {1: 3});
      expect(back.loadouts.first.traitBonus, isFalse);
    });

    test('keeps at most 24 loadouts', () {
      final loadout = DpsLoadout.full(kroos, id: 1).toJson();
      final back = DpsPageState.fromJson({
        'loadouts': [for (var i = 0; i < 30; i++) loadout],
      });
      expect(back.loadouts, hasLength(24));
      expect({for (final entry in back.loadouts) entry.id}, hasLength(24));
    });

    test('of another version or damaged falls back, entry by entry', () {
      expect(DpsPageState.fromJson(null).loadouts, isEmpty);
      final back = DpsPageState.fromJson({
        'enemy': {'def': 'x', 'res': 500, 'hp': -4, 'count': 0},
        'loadouts': [
          'x',
          {'elite': 2},
          {'op': 'char_124_kroos', 'elite': 9, 'skills': 'x', 'level': null},
        ],
      });
      expect(back.enemy, const DpsEnemy(resistance: 100, hp: 1));
      expect(back.loadouts.single.operatorId, 'char_124_kroos');
      expect(back.loadouts.single.elite, 2);
      expect(back.loadouts.single.level, 1);
    });
  });

  test('the mode and the allies are saved when they are not the usual', () {
    expect(const DpsPageState().toJson().keys, ['enemy', 'loadouts']);

    final json = const DpsPageState(mode: DpsMode.healing, allies: 3).toJson();
    final read = DpsPageState.fromJson(json);
    expect(read.mode, DpsMode.healing);
    expect(read.allies, 3);

    final odd = DpsPageState.fromJson({'mode': 7, 'allies': 99});
    expect(odd.mode, DpsMode.damage);
    expect(odd.allies, dpsMaxAllies);
  });

  test('a value set by hand is no longer the picked enemy', () {
    const enemy = DpsEnemy(defense: 100, enemyId: 'enemy_1', enemyLevel: 1);
    expect(enemy.withCount(4).enemyId, 'enemy_1');
    expect(enemy.withValues(defense: 200).enemyId, isNull);
    expect(enemy.withValues(resistance: 900).resistance, 100);
  });
}
