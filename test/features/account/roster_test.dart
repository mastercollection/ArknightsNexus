import 'package:arknight_nexus/domain/account_profile.dart';
import 'package:arknight_nexus/domain/recruit_data.dart';
import 'package:arknight_nexus/features/account/missing_recruits_section.dart';
import 'package:arknight_nexus/features/account/roster.dart';
import 'package:arknight_nexus/features/account/roster_operators_sheet.dart';
import 'package:flutter_test/flutter_test.dart';

import 'account_fixtures.dart';

void main() {
  final roster = Roster.of(accountOperators, accountProfile.operators);

  test('counts the released operators and the ones the data does not have', () {
    expect(roster.operators, hasLength(10));
    expect(roster.operator('char_4241_renatu'), isNull);
    expect(roster.owned, hasLength(6));
    expect(roster.unknown, 1);
  });

  test('an unreleased operator counts once it is owned', () {
    final ahead = Roster.of(accountOperators, const [
      AccountOperator(operatorId: 'char_4241_renatu', elite: 0, level: 1),
    ]);
    expect(ahead.operators, hasLength(11));
    expect(ahead.operator('char_4241_renatu')!.isOwned, isTrue);
    expect(ahead.unknown, 0);

    // Unless the user hides unreleased content.
    final hidden = Roster.of(
      accountOperators,
      const [
        AccountOperator(operatorId: 'char_4241_renatu', elite: 0, level: 1),
      ],
      includeUnreleased: false,
    );
    expect(hidden.operators, hasLength(10));
    expect(hidden.unknown, 1);
  });

  test('Amiya counts once, with the skills and modules of every class', () {
    final amiya = roster.operator('char_002_amiya')!;
    expect(amiya.training!.skillLevels, [7, 7, 10, 8, 10]);
    expect(amiya.masteries, [0, 0, 3, 1, 3]);
    expect(
      {
        for (final MapEntry(:key, :value) in amiya.unlocked.entries)
          key.uniEquipId: value,
      },
      {'uniequip_002_amiya2': 1, 'uniequip_002_amiya': 3},
    );

    // Whatever the order, and with only another class in the account.
    final swapped = Roster.of(
      accountOperators,
      accountProfile.operators.reversed,
    ).operator('char_002_amiya')!;
    expect(swapped.training!.skillLevels, [7, 7, 10, 8, 10]);
    final alone = Roster.of(accountOperators, const [
      AccountOperator(operatorId: 'char_1001_amiya2', elite: 1, level: 5),
    ]);
    expect(alone.operator('char_002_amiya')!.isOwned, isTrue);
    expect(alone.unknown, 0);
  });

  test('counts elites, levels, potential, masteries and modules', () {
    final counts = roster.counts();
    expect(counts.total, 10);
    expect(counts.owned, 6);
    expect(counts.elites, [1, 2, 3]);
    // Exusiai, Amiya, Fang at elite 1 and Castle-3 at elite 0.
    expect(counts.maxLevel, 4);
    // Luo Xiaohei has no potential to raise.
    expect(counts.fullPotential, 3);
    expect(counts.masteredOperators, 3);
    expect(counts.masteries, [2, 1, 4]);
    expect(counts.modules, 8);
    expect(counts.unlockedModules, 5);
    expect(counts.lastStageModules, 2);
  });

  test('counts by rarity and class', () {
    final six = roster.counts(rarity: 6);
    expect((six.owned, six.total), (2, 3));
    expect(six.lastElite, 2);
    final three = roster.counts(rarity: 3);
    expect((three.owned, three.lastElite, three.canMaster), (1, 1, false));
    expect(three.modules, 0);
    final guards = roster.counts(profession: 'Guard');
    expect((guards.owned, guards.total), (3, 5));
    final sixGuards = roster.counts(rarity: 6, profession: 'Guard');
    expect((sixGuards.owned, sixGuards.total), (1, 2));
    expect(roster.counts(profession: 'Medic').total, 0);
  });

  test('sorts by rarity, then by training', () {
    expect(
      [
        for (final operator in sortedByTraining(roster.owned))
          operator.detail.id,
      ],
      [
        'char_103_angel',
        'char_350_surtr',
        'char_002_amiya',
        'char_4067_lolxh',
        'char_123_fang',
        'char_286_cast3',
      ],
    );
  });

  test('missing recruits are the pool without the owned operators', () {
    expect(
      [
        for (final operator in missingRecruits(roster, accountRecruit))
          operator.detail.id,
      ],
      [
        'char_172_svrash',
        'char_143_ghost',
        'char_151_myrtle',
        'char_502_nblade',
      ],
    );
    expect(
      missingRecruits(
        roster,
        const RecruitData(
          pool: [RecruitPoolEntry(operatorId: 'char_1_none', rarity: 6)],
        ),
      ),
      isEmpty,
    );
  });
}
