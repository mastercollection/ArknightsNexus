import 'dart:convert';
import 'dart:math';

import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/account_profile.dart';
import 'package:arknight_nexus/services/roster_share_code.dart';
import 'package:arknight_nexus/services/share_code.dart';
import 'package:flutter_test/flutter_test.dart';

import '../features/account/roster_ids_fixture.dart';

const _amiya = AccountOperator(
  operatorId: 'char_002_amiya',
  elite: 2,
  level: 80,
  potential: 5,
  skillLevels: [7, 9, 10],
  modules: {'uniequip_002_amiya': 3, 'uniequip_002_amiya2': 1},
);
const _exusiai = AccountOperator(
  operatorId: 'char_103_angel',
  elite: 1,
  level: 5,
  skillLevels: [4, 4],
  modules: {'uniequip_002_angel': 1, 'uniequip_003_angel': 2},
);
const _castle = AccountOperator(
  operatorId: 'char_286_cast3',
  elite: 0,
  level: 30,
  potential: 2,
);

Matcher _throwsCode(ShareCodeError error) => throwsA(
      isA<ShareCodeException>().having((e) => e.error, 'error', error),
    );

String _codeOf(String payload, {int version = 1, String kind = 'r'}) =>
    encodeShareCode(
      kind: kind,
      version: version,
      payload: utf8.encode(payload),
    );

void main() {
  test('gives back the operators, sorted by id', () {
    final code = encodeRosterCode(
      const SharedRoster(
        region: RegionCode.kr,
        operators: [_castle, _exusiai, _amiya],
      ),
    );
    expect(code, startsWith('r1.'));
    final roster = decodeRosterCode(code);
    expect(roster.region, RegionCode.kr);
    expect(
      [for (final operator in roster.operators) operator.toJson()],
      [_amiya.toJson(), _exusiai.toJson(), _castle.toJson()],
    );
  });

  test('a code written by version 1 opens for ever', () {
    final roster = decodeRosterCode(_fixedCode);
    expect(roster.region, RegionCode.kr);
    expect(
      [for (final operator in roster.operators) operator.toJson()],
      [_amiya.toJson(), _exusiai.toJson(), _castle.toJson()],
    );
  });

  test('an empty roster and one operator without skills', () {
    for (final operators in [
      const <AccountOperator>[],
      const [_castle],
    ]) {
      final roster = decodeRosterCode(
        encodeRosterCode(
          SharedRoster(region: RegionCode.kr, operators: operators),
        ),
      );
      expect(
        [for (final operator in roster.operators) operator.toJson()],
        [for (final operator in operators) operator.toJson()],
      );
    }
  });

  test('leaves out entries no code can hold', () {
    final roster = decodeRosterCode(
      encodeRosterCode(
        const SharedRoster(
          region: RegionCode.kr,
          operators: [
            AccountOperator(operatorId: '', elite: 0, level: 1),
            AccountOperator(operatorId: 'char_1_a\nb', elite: 0, level: 1),
            AccountOperator(
              operatorId: 'char_103_angel',
              elite: 7,
              level: 0,
              potential: 9,
              skillLevels: [0, 12],
              modules: {'odd,id': 1, 'uniequip_000_angel': 2},
            ),
          ],
        ),
      ),
    );
    expect(roster.operators.single.toJson(), {
      'operatorId': 'char_103_angel',
      'elite': 2,
      'level': 1,
      'potential': 5,
      'skillLevels': [1, 10],
      'modules': {'uniequip_000_angel': 2},
    });
  });

  test('a whole roster stays under 8 KB of text', () {
    final random = Random(7);
    final operators = [
      for (final id in rosterFixtureIds.split(' '))
        AccountOperator(
          operatorId: 'char_$id',
          elite: random.nextInt(3),
          level: 1 + random.nextInt(90),
          potential: random.nextInt(6),
          skillLevels: [
            for (var i = 0; i < 3; i++) 7 + random.nextInt(4),
          ],
          modules: {
            for (final number in ['002', '003'])
              if (random.nextBool())
                'uniequip_${number}_${id.split('_').skip(1).join('_')}':
                    1 + random.nextInt(3),
          },
        ),
    ];
    expect(operators.length, greaterThan(420));
    final code = encodeRosterCode(
      SharedRoster(region: RegionCode.kr, operators: operators),
    );
    expect(code.length, lessThan(8 * 1024));
    expect(
      [for (final entry in decodeRosterCode(code).operators) entry.toJson()],
      [
        for (final entry
            in operators..sort((a, b) => a.operatorId.compareTo(b.operatorId)))
          entry.toJson(),
      ],
    );
  });

  test('says what is wrong with a code', () {
    expect(() => decodeRosterCode(''), _throwsCode(ShareCodeError.malformed));
    expect(
      () => decodeRosterCode(_fixedCode.substring(0, _fixedCode.length - 9)),
      _throwsCode(ShareCodeError.malformed),
    );
    expect(
      () => decodeRosterCode(_codeOf('{}', kind: 'p')),
      _throwsCode(ShareCodeError.wrongKind),
    );
    expect(
      () => decodeRosterCode(_codeOf('kr', version: 2)),
      _throwsCode(ShareCodeError.newerVersion),
    );
  });

  test('refuses a payload that is not a roster', () {
    for (final payload in [
      '',
      'kr',
      'xx\n103_angel\n2\n90\n5\n777\n23',
      'kr\n103_angel\n3\n90\n5\n777\n23',
      'kr\n103_angel\n2\n00\n5\n777\n23',
      'kr\n103_angel\n2\n9\n5\n777\n23',
      'kr\n103_angel\n2\n90\n6\n777\n23',
      'kr\n103_angel\n2\n90\n5\n7b7\n23',
      'kr\n103_angel\n2\n90\n5\n777\n20',
      'kr\n103_angel\n2\n90\n5\n777\n23,23',
      'kr\n103_angel\n2\n90\n5\n777\nodd=3',
      'kr\n103_angel,103_angel\n22\n9090\n55\n777,777\n23,23',
      'kr\n<b>\n2\n90\n5\n777\n23',
      'kr\n103_angel\n2\n90\n5\n777\n23\nmore',
    ]) {
      expect(
        () => decodeRosterCode(_codeOf(payload)),
        _throwsCode(ShareCodeError.malformed),
        reason: jsonEncode(payload),
      );
    }
  });
}

const _fixedCode =
    'r1.Pcy5DYAwDADA3qvEhZ8EQsEsloUiFAERb8H2dNwAt5xAJOZbfR2Z1LzNZUXJnU1-3QrCBJkoKUEigX5wjBFBNDytluOpu_2BjIzCQQU_';
