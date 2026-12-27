import 'dart:convert';

import 'package:arknight_nexus/domain/account_profile.dart';
import 'package:arknight_nexus/domain/operator.dart';
import 'package:arknight_nexus/services/sim/sim_loadout.dart';
import 'package:arknight_nexus/services/sim/sim_range.dart';
import 'package:flutter_test/flutter_test.dart';

import 'sim_test_support.dart';

/// The reach drawn like the game draws it: `O` the unit, looking right.
String _draw(SimReach reach) {
  if (reach.wholeMap) {
    return 'all';
  }
  if (reach.toEdge) {
    return 'line';
  }
  final rows = [0, for (final cell in reach.cells) cell.row]..sort();
  final cols = [0, for (final cell in reach.cells) cell.col]..sort();
  return [
    for (var row = rows.last; row >= rows.first; row--)
      [
        for (var col = cols.first; col <= cols.last; col++)
          row == 0 && col == 0
              ? 'O'
              : reach.cells.contains((row: row, col: col))
                  ? '#'
                  : '.',
      ].join(),
  ].join('/');
}

void main() {
  final operators = simOperators();
  OperatorDetail op(String id) => operators[id]!;

  SimRanges ranges(
    String id, {
    int elite = 2,
    int skill = 0,
    int skillLevel = 10,
    String? module,
    int stage = 3,
  }) {
    final loadout = SimLoadout(
      elite: elite,
      skill: skill,
      skillLevel: skillLevel,
      moduleId: module,
      moduleStage: stage,
    ).fitted(op(id));
    // The test asks for what the operator can have.
    expect(loadout.moduleId, module);
    return simRanges(op(id), loadout);
  }

  group('ranges', () {
    test('follow the elite phase', () {
      const id = 'char_340_shwaz';
      final e0 = ranges(id, elite: 0);
      final e2 = ranges(id);
      expect(_draw(e0.attack), isNot(_draw(e2.attack)));
      expect(e2.skill, isNull);
      expect(e2.views, [SimRangeView.attack]);
      expect(e2.of(SimRangeView.skill), e2.attack);
    });

    test('a skill brings its own range, from the level that has it', () {
      // Schwarz 3 reaches one tile further from mastery 1 on.
      const id = 'char_340_shwaz';
      expect(_draw(ranges(id, skill: 2, skillLevel: 7).skill!), 'O###');
      expect(_draw(ranges(id, skill: 2, skillLevel: 8).skill!), 'O####');
    });

    test('"attack range +1" lengthens the attack range', () {
      const surtr = 'char_350_surtr';
      expect(_draw(ranges(surtr).attack), 'O#');
      expect(ranges(surtr).skill, isNull);
      expect(_draw(ranges(surtr, skill: 1).skill!), 'O##');
      expect(_draw(ranges(surtr, skill: 2).skill!), 'O###');
      // Hellagur 3 gives one tile first, two later.
      const hellagur = 'char_188_helage';
      expect(
        _draw(ranges(hellagur, skill: 2, skillLevel: 1).skill!),
        'O##',
      );
      expect(_draw(ranges(hellagur, skill: 2).skill!), 'O###');
    });

    test('a module and a skill add up', () {
      const id = 'char_1034_jesca2';
      const module = 'uniequip_003_jesca2';
      expect(_draw(ranges(id, skill: 2).attack), 'O##');
      expect(_draw(ranges(id, skill: 2).skill!), 'O###');
      final longer = ranges(id, skill: 2, module: module, stage: 1);
      expect(_draw(longer.attack), 'O###');
      expect(_draw(longer.skill!), 'O####');
    });

    test('a talent lengthens the range, its module version once', () {
      const id = 'char_459_tachak';
      expect(_draw(ranges(id, elite: 0).attack), 'O##');
      expect(_draw(ranges(id).attack), 'O###');
      expect(
        _draw(ranges(id, module: 'uniequip_002_tachak').attack),
        'O###',
      );
    });

    test('talents that change the attack range', () {
      const frostleaf = 'char_193_frostl';
      expect(_draw(ranges(frostleaf, elite: 1).attack), '##../O###/##..');
      expect(_draw(ranges(frostleaf).attack), '###./O###/###.');

      const tomimi = 'char_411_tomimi';
      expect(_draw(ranges(tomimi, skill: 1).attack), '###./O###/###.');
      expect(_draw(ranges(tomimi, skill: 1).skill!), '#./O#/#.');
      expect(
        _draw(ranges(tomimi, skill: 1, module: 'uniequip_002_tomimi').skill!),
        '##/O#/##',
      );

      const umiri = 'char_4186_tmoris';
      expect(_draw(ranges(umiri).attack), '###./#O##/###.');
      expect(_draw(ranges(umiri).skill!), '####./#O###/####.');
      expect(ranges(umiri, elite: 1).skill, isNull);
    });

    test('a module that says "attack range expands"', () {
      // From the first stage on; it is what the maximum loadout has.
      const nightingale = 'char_179_cgbird';
      const hope = 'uniequip_002_cgbird';
      expect(_draw(ranges(nightingale).attack), '####/#O##/####');
      for (var stage = 1; stage <= 3; stage++) {
        final with_ = ranges(nightingale, module: hope, stage: stage);
        expect(_draw(with_.attack), '####./#O###/####.');
        // It is the attack range, not the area of a talent.
        expect(with_.talent, isNull);
        // Her first skill brings no range and starts from the module's.
        expect(with_.skill, isNull);
      }
      expect(SimLoadout.max(op(nightingale)).moduleId, hope);
      // The third skill has a range of its own.
      expect(
        _draw(ranges(nightingale, skill: 2, module: hope).skill!),
        _draw(ranges(nightingale, skill: 2).skill!),
      );
      // Her other module leaves the range alone.
      expect(
        _draw(ranges(nightingale, module: 'uniequip_003_cgbird').attack),
        '####/#O##/####',
      );

      const mostima = 'char_213_mostma';
      expect(_draw(ranges(mostima).attack), '###/O##/###');
      expect(
        _draw(ranges(mostima, module: 'uniequip_003_mostma').attack),
        '###./O###/###.',
      );
      const tecno = 'char_4164_tecno';
      expect(_draw(ranges(tecno).attack), '###./O###/###.');
      expect(
        _draw(ranges(tecno, module: 'uniequip_002_tecno').attack),
        '##../###./O###/###./##..',
      );
    });

    // Goes with the table of `sim_rules.dart` that stands in for the field.
    test('a module range from data that does not name it', () {
      final before = simOperators(moduleRanges: false);
      for (final (id, module) in const [
        ('char_179_cgbird', 'uniequip_002_cgbird'),
        ('char_213_mostma', 'uniequip_003_mostma'),
        ('char_4164_tecno', 'uniequip_002_tecno'),
      ]) {
        SimRanges of(OperatorDetail operator) => simRanges(
              operator,
              SimLoadout.max(operator).withModule(module, 1),
            );
        expect(before[id]!.modules.every((m) => m.attackRange == null), isTrue);
        expect(
          _draw(of(before[id]!).attack),
          _draw(of(op(id)).attack),
          reason: id,
        );
      }
    });

    test('the range the data gives a module goes before anything else', () {
      const nightingale = 'char_179_cgbird';
      final json = op(nightingale).toJson();
      final module = (json['modules']! as List<Object?>)
          .cast<Map<String, Object?>>()
          .singleWhere((m) => m['uniEquipId'] == 'uniequip_002_cgbird');
      module['attackRange'] = const OperatorRange(
        id: 'other',
        grids: [OperatorRangeGrid(row: 0, col: 0)],
      ).toJson();
      final changed = OperatorDetail.fromJson(
        jsonDecode(jsonEncode(json)) as Map<String, Object?>,
      );
      expect(
        _draw(simRanges(changed, SimLoadout.max(changed)).attack),
        'O',
      );
    });

    test('skills whose range only their text says', () {
      const fartooth = 'char_430_fartth';
      expect(ranges(fartooth).skill, isNull);
      expect(_draw(ranges(fartooth, skill: 2).skill!), 'line');
      const leizi = 'char_1043_leizi2';
      final spread = ranges(leizi, skill: 1);
      expect(_draw(spread.attack), '#./O#/#.');
      expect(spread.skill!.groundSteps, 3);
      expect(spread.skill!.cells, spread.attack.cells);
    });

    test('a skill over the whole map', () {
      expect(_draw(ranges('char_377_gdglow', skill: 2).skill!), 'all');
      expect(ranges('char_377_gdglow').skill, isNull);
    });

    test('the area of a module talent is not the attack range', () {
      const id = 'char_1014_nearl2';
      const module = 'uniequip_003_nearl2';
      final first = ranges(id, module: module, stage: 1);
      expect(first.talent, isNull);
      final third = ranges(id, module: module);
      expect(_draw(third.attack), _draw(first.attack));
      expect(_draw(third.talent!), '.#./#O#/.#.');
      expect(third.views.first, SimRangeView.attack);
      expect(third.views.last, SimRangeView.talent);
      // Frostleaf's module repeats the range her talent has anyway.
      expect(
        ranges('char_193_frostl', module: 'uniequip_002_frostl').talent,
        isNull,
      );
    });
  });

  group('loadout', () {
    test('at the maximum', () {
      final surtr = SimLoadout.max(op('char_350_surtr'));
      expect(surtr.elite, 2);
      expect(surtr.skill, 2);
      expect(surtr.skillLevel, 10);
      expect(surtr.moduleId, 'uniequip_002_surtr');
      expect(surtr.moduleStage, 3);

      // A robot has one phase, no skill and no module.
      final castle = SimLoadout.max(op('char_286_cast3'));
      expect(
        castle,
        const SimLoadout(elite: 0, skillLevel: 1),
      );
    });

    test('from the account: the best skill and the furthest module', () {
      final surtr = op('char_350_surtr');
      final owned = SimLoadout.owned(
        surtr,
        const AccountOperator(
          operatorId: 'char_350_surtr',
          elite: 2,
          level: 60,
          skillLevels: [7, 9, 8],
          modules: {'uniequip_002_surtr': 1, 'uniequip_003_surtr': 2},
        ),
      );
      expect(owned.skill, 1);
      expect(owned.skillLevel, 9);
      expect(owned.moduleId, 'uniequip_003_surtr');
      expect(owned.moduleStage, 2);

      final young = SimLoadout.owned(
        surtr,
        const AccountOperator(
          operatorId: 'char_350_surtr',
          elite: 1,
          level: 1,
          skillLevels: [4, 4, 4],
        ),
      );
      expect(young.elite, 1);
      expect(young.skill, 1);
      expect(young.moduleId, isNull);
    });

    test('drops what an elite phase does not open', () {
      final surtr = op('char_350_surtr');
      final low = SimLoadout.max(surtr).copyWith(elite: 0).fitted(surtr);
      expect(
        low,
        const SimLoadout(elite: 0, skill: 0, skillLevel: 4),
      );
      expect(simModules(surtr, 1), isEmpty);
      expect(simModules(surtr, 2).map((m) => m.uniEquipId), [
        'uniequip_002_surtr',
        'uniequip_003_surtr',
      ]);
    });

    test('survives its JSON', () {
      final full = SimLoadout.max(op('char_350_surtr'));
      expect(SimLoadout.tryParse(full.toJson()), full);
      const bare = SimLoadout(elite: 0);
      expect(SimLoadout.tryParse(bare.toJson()), bare);
      expect(SimLoadout.tryParse('x'), isNull);
      // Nonsense gives a loadout that fits.
      final odd = SimLoadout.tryParse({
        'elite': 'x',
        'skill': 99,
        'skillLevel': -4,
        'module': 7,
      })!
          .fitted(op('char_350_surtr'));
      expect(odd, const SimLoadout(elite: 0, skill: 0, skillLevel: 1));
    });
  });

  group('where a unit stands and what it costs of the limit', () {
    ({bool melee, bool ranged}) stands(String id, [String? module]) =>
        simStandsOn(
          op(id),
          SimLoadout.max(op(id)).withModule(module, 3),
        );

    test('position, branch and module', () {
      expect(stands('char_350_surtr'), (melee: true, ranged: false));
      expect(stands('char_377_gdglow'), (melee: false, ranged: true));
      // Push strokers may stand on ranged tiles as well.
      expect(stands('char_400_weedy'), (melee: true, ranged: true));
      expect(stands('char_130_doberm'), (melee: true, ranged: false));
      expect(
        stands('char_130_doberm', 'uniequip_002_doberm'),
        (melee: true, ranged: true),
      );
      expect(
        stands('char_4123_ela', 'uniequip_002_ela'),
        (melee: true, ranged: true),
      );
    });

    test('robots and one skill take no slot', () {
      bool counts(String id, int skill) => simCountsTowardsLimit(
            op(id),
            SimLoadout.max(op(id)).copyWith(skill: skill).fitted(op(id)),
          );
      expect(counts('char_286_cast3', 0), isFalse);
      expect(counts('char_1014_nearl2', 1), isFalse);
      expect(counts('char_1014_nearl2', 2), isTrue);
      expect(counts('char_350_surtr', 0), isTrue);
    });
  });
}
