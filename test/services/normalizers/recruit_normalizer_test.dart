import 'dart:convert';
import 'dart:io';

import 'package:arknight_nexus/domain/recruit_data.dart';
import 'package:arknight_nexus/raw_models/character.dart';
import 'package:arknight_nexus/services/normalizers/recruit_normalizer.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const normalizer = RecruitNormalizer();

  group('a complete table', () {
    late RecruitData recruit;

    setUpAll(() {
      recruit = normalizer.normalize(_gachaTable(), _characters());
    });

    test('has no problem', () {
      expect(recruit.problem, isNull);
      expect(recruit.isUsable, isTrue);
    });

    test('lists the named tags, trimmed', () {
      expect(recruit.tags.map((tag) => (tag.id, tag.name, tag.group)), [
        (1, 'Guard', 0),
        (6, 'Caster', 0),
        (8, 'Vanguard', 0),
        (9, 'Melee', 1),
        (10, 'Ranged', 1),
        (11, 'Top Operator', 2),
        (14, 'Senior Operator', 2),
        (19, 'DPS', 2),
        (28, 'Robot', 2),
      ]);
    });

    test('leaves out the tags nobody in the pool answers to', () {
      // The real tables carry a male and a female tag recruitment never
      // offers.
      final ids = recruit.tags.map((tag) => tag.id);
      expect(ids, isNot(contains(1012)));
      expect(ids, isNot(contains(2)));
      expect(
        ids.toSet(),
        {for (final entry in recruit.pool) ...entry.tagIds},
      );
    });

    test('matches the names of the rules text to operator ids', () {
      // In the character table's order, whatever the text's.
      expect(recruit.pool.map((entry) => entry.operatorId), [
        'char_caster',
        'char_guard',
        'char_robot',
        'char_top',
        'char_van',
      ]);
      expect(
        {for (final entry in recruit.pool) entry.operatorId: entry.rarity},
        {
          'char_caster': 5,
          'char_guard': 3,
          'char_robot': 1,
          'char_top': 6,
          'char_van': 3,
        },
      );
    });

    test('gives each operator its class, position, rarity and named tags', () {
      final tagIds = {
        for (final entry in recruit.pool) entry.operatorId: entry.tagIds,
      };
      expect(tagIds, {
        // Caster, Ranged, Senior Operator, DPS.
        'char_caster': [6, 10, 14, 19],
        // Guard, Melee, DPS; a tag name the table lacks is left out.
        'char_guard': [1, 9, 19],
        // No class tag for a class the table does not list.
        'char_robot': [9, 28],
        // Caster, Ranged, Top Operator.
        'char_top': [6, 10, 11],
        'char_van': [8, 9],
      });
    });

    test('groups the times into bands on the operator rarity scale', () {
      expect(recruit.bands.map((band) => band.toJson()), [
        {'minMinutes': 60, 'maxMinutes': 230, 'minRarity': 1, 'maxRarity': 4},
        {'minMinutes': 240, 'maxMinutes': 450, 'minRarity': 2, 'maxRarity': 5},
        {'minMinutes': 460, 'maxMinutes': 540, 'minRarity': 3, 'maxRarity': 5},
      ]);
      expect(recruit.specialTagRarities, {
        11: [6],
        14: [5],
      });
    });

    test('round trips through JSON', () {
      final decoded = RecruitData.fromJson(
        jsonDecode(jsonEncode(recruit.toJson())),
      );
      expect(decoded.toJson(), recruit.toJson());
    });
  });

  test('reads the CN layout: CRLF and a written-out line break', () {
    final table = _gachaTable()
      ..['recruitDetail'] = '<@rc.title>公开招募说明</>\r\n'
          '★\\n<@rc.eml>Lancet-2</>\r\n'
          '--------------------\r\n'
          '★★★\\nGuard / <@rc.eml>Vanguard</>\r\n'
          '--------------------\r\n'
          '★★★★★\\nCaster\r\n'
          '--------------------\r\n'
          '★★★★★★\\n<@rc.eml>Top</>';
    final recruit = normalizer.normalize(table, _characters());

    expect(recruit.problem, isNull);
    expect(recruit.pool, hasLength(5));
  });

  test('reads the fixture table', () async {
    Future<Object?> fixture(String name) async => jsonDecode(
          await File('test/support/fixtures/raw/$name').readAsString(),
        );
    final recruit = normalizer.normalize(
      await fixture('gacha_table.json'),
      RawCharacterTable.fromJson(
        await fixture('character_table.json') as Map<String, Object?>,
      ),
    );

    expect(recruit.problem, isNull);
    expect(recruit.tags.map((tag) => tag.name), ['Guard', 'DPS', 'Support']);
    expect(
      {for (final entry in recruit.pool) entry.operatorId: entry.tagIds},
      {
        'char_002_amiya': [16, 19],
        'char_101_bravo': <int>[],
        'char_100_alpha': [1],
      },
    );
    expect(recruit.bands, hasLength(3));
    expect(recruit.bands.first.maxMinutes, 70);
  });

  group('never fails the region', () {
    test('a missing table gives an empty block that says so', () {
      final recruit = normalizer.normalize(null, _characters());

      expect(recruit.problem, contains('missing'));
      expect(recruit.isUsable, isFalse);
      expect(recruit.pool, isEmpty);
      expect(recruit.tags, isEmpty);
    });

    test('a table of another shape gives an empty block that says so', () {
      for (final table in <Object?>[
        const <Object?>[],
        'text',
        3,
        const <String, Object?>{},
        const {'gachaTags': 'none', 'recruitDetail': 4, 'recruitPool': 1},
        const {
          'gachaTags': [1, 'two', <String, Object?>{}],
          'recruitDetail': <String, Object?>{},
          'recruitRarityTable': [1, 2],
          'specialTagRarityTable': 'x',
        },
      ]) {
        final recruit = normalizer.normalize(table, _characters());

        expect(recruit.problem, isNotNull, reason: '$table');
        expect(recruit.isUsable, isFalse, reason: '$table');
        expect(recruit.pool, isEmpty, reason: '$table');
      }
    });

    test('keeps the parts of a half-reshaped table it can read', () {
      final table = _gachaTable()
        ..remove('recruitRarityTable')
        ..['specialTagRarityTable'] = {
          '11': [5, 'x'],
          'top': [5],
          '14': 4,
        };
      final recruit = normalizer.normalize(table, _characters());

      expect(recruit.problem, 'no recruitRarityTable');
      expect(recruit.pool, hasLength(5));
      expect(recruit.bands, isEmpty);
      expect(recruit.specialTagRarities, {
        11: [6],
      });
    });

    test('a rules text that lists nobody is a problem', () {
      final recruit = normalizer.normalize(
        _gachaTable()..['recruitDetail'] = 'Rules without a single star line',
        _characters(),
      );

      expect(recruit.problem, 'recruitDetail lists no operators');
      // Without a pool no tag finds anyone.
      expect(recruit.tags, isEmpty);
      expect(recruit.bands, isNotEmpty);
    });
  });

  group('names', () {
    test('a name no operator has is skipped and counted', () {
      final table = _gachaTable()
        ..['recruitDetail'] = '★★★\nGuard / Nobody / Vanguard\n'
            '--------------------\n'
            '★★★★★\nCaster / Somebody Else';
      final recruit = normalizer.normalize(table, _characters());

      expect(recruit.pool.map((entry) => entry.operatorId), [
        'char_caster',
        'char_guard',
        'char_van',
      ]);
      expect(
        recruit.problem,
        '2 pool names match no operator: Nobody, Somebody Else',
      );
      // The rest is still good to use.
      expect(recruit.isUsable, isTrue);
      // Top Operator and Robot lost their only operators with the lines
      // the text no longer has.
      expect(recruit.tags.map((tag) => tag.id), [1, 6, 8, 9, 10, 14, 19]);
    });

    test('an unobtainable namesake, a summon or a device is not a match', () {
      final recruit = normalizer.normalize(
        _gachaTable()..['recruitDetail'] = '★★★\nGuard / Drone / Hidden',
        _characters(),
      );

      expect(recruit.pool.single.operatorId, 'char_guard');
      expect(
        recruit.problem,
        '2 pool names match no operator: Drone, Hidden',
      );
    });

    test('two operators of one name are told apart by the star line', () {
      final characters = _characters(
        extra: {
          'char_guard_alter': _character('Guard', 'WARRIOR', 6),
        },
      );
      final recruit = normalizer.normalize(
        _gachaTable()..['recruitDetail'] = '★★★\nGuard',
        characters,
      );

      expect(recruit.pool.single.operatorId, 'char_guard');
      expect(recruit.problem, isNull);
    });

    test(
        'a name off by one character is the one operator of that rarity it '
        'can be', () {
      // The TW rules text writes 奧斯塔 for the operator its character table
      // calls 奥斯塔.
      final characters = _characters(
        extra: {
          'char_346_aosta': _character('奥斯塔', 'SNIPER', 5),
          'char_other': _character('奥斯卡', 'SNIPER', 4),
        },
      );
      final recruit = normalizer.normalize(
        _gachaTable()..['recruitDetail'] = '★★★★★\n奧斯塔',
        characters,
      );

      expect(recruit.pool.single.operatorId, 'char_346_aosta');
      expect(recruit.problem, isNull);
    });

    test('a name is matched without its punctuation and spaces', () {
      // The EN rules text writes Justice Knight for the operator its
      // character table calls 'Justice Knight'.
      final characters = _characters(
        extra: {
          'char_4000_jnight': _character("'Justice Knight'", 'SNIPER', 1),
          // Another rarity: not the one the star line means.
          'char_other': _character('Justice-Knight', 'SNIPER', 4),
        },
      );
      final recruit = normalizer.normalize(
        _gachaTable()..['recruitDetail'] = '★\n<@rc.eml>Justice Knight</>',
        characters,
      );

      expect(recruit.pool.single.operatorId, 'char_4000_jnight');
      expect(recruit.problem, isNull);
    });

    test('a bare name that could be two operators stays unmatched', () {
      final characters = _characters(
        extra: {
          'char_a': _character("'Justice Knight'", 'SNIPER', 1),
          'char_b': _character('Justice-Knight', 'SNIPER', 1),
        },
      );
      final recruit = normalizer.normalize(
        _gachaTable()..['recruitDetail'] = '★\nJustice Knight',
        characters,
      );

      expect(recruit.pool, isEmpty);
      expect(recruit.problem, contains('Justice Knight'));
    });

    test('a near name that could be two operators stays unmatched', () {
      final characters = _characters(
        extra: {
          'char_a': _character('奥斯塔', 'SNIPER', 5),
          'char_b': _character('奧斯卡', 'SNIPER', 5),
        },
      );
      final recruit = normalizer.normalize(
        _gachaTable()..['recruitDetail'] = '★★★★★\n奧斯塔',
        characters,
      );

      expect(recruit.pool, isEmpty);
      expect(recruit.problem, '1 pool name matches no operator: 奧斯塔');
    });

    test('short names are never guessed', () {
      final characters = _characters(
        extra: {'char_w': _character('W2', 'SNIPER', 5)},
      );
      final recruit = normalizer.normalize(
        _gachaTable()..['recruitDetail'] = '★★★★★\nW3',
        characters,
      );

      expect(recruit.pool, isEmpty);
      expect(recruit.problem, contains('W3'));
    });
  });
}

Map<String, Object?> _gachaTable() {
  return {
    'gachaTags': [
      {'tagId': 1, 'tagName': 'Guard', 'tagGroup': 0},
      // A class nobody in the pool has.
      {'tagId': 2, 'tagName': 'Sniper', 'tagGroup': 0},
      {'tagId': 6, 'tagName': 'Caster', 'tagGroup': 0},
      {'tagId': 8, 'tagName': 'Vanguard', 'tagGroup': 0},
      {'tagId': 9, 'tagName': 'Melee', 'tagGroup': 1},
      {'tagId': 10, 'tagName': 'Ranged', 'tagGroup': 1},
      {'tagId': 11, 'tagName': 'Top Operator', 'tagGroup': 2},
      {'tagId': 14, 'tagName': 'Senior Operator', 'tagGroup': 2},
      {'tagId': 19, 'tagName': ' DPS ', 'tagGroup': 2},
      {'tagId': 28, 'tagName': 'Robot', 'tagGroup': 2},
      {'tagId': 30, 'tagName': '  ', 'tagGroup': 2},
      {'tagId': 1012, 'tagName': 'Male', 'tagGroup': 1012},
    ],
    'recruitDetail': '<@rc.title>Recruitment Rules</>\n'
        '<@rc.em>Operators that only appear in Recruitment are marked</>\n\n'
        '<@rc.subtitle>All Possible Operators</>\n'
        '★\n'
        '<@rc.eml>Lancet-2</>\n'
        '--------------------\n'
        '★★★\n'
        'Vanguard / <@rc.eml>Guard</>\n'
        '--------------------\n'
        '★★★★★\n'
        'Caster\n'
        '--------------------\n'
        '★★★★★★\n'
        'Top',
    'recruitRarityTable': {
      for (var minutes = 60; minutes <= 540; minutes += 10)
        '$minutes': {
          'rarityStart': minutes >= 460
              ? 2
              : minutes >= 240
                  ? 1
                  : 0,
          'rarityEnd': minutes >= 240 ? 4 : 3,
        },
    },
    'specialTagRarityTable': {
      '11': [5],
      '14': [4],
    },
  };
}

Map<String, Object?> _character(
  String name,
  String profession,
  int rarity, {
  String position = 'RANGED',
  List<String> tagList = const [],
  bool isNotObtainable = false,
}) {
  return {
    'name': name,
    'profession': profession,
    'rarity': 'TIER_$rarity',
    'position': position,
    'tagList': tagList,
    'isNotObtainable': isNotObtainable,
    'phases': <Object?>[],
    'skills': <Object?>[],
  };
}

RawCharacterTable _characters({Map<String, Object?> extra = const {}}) {
  return RawCharacterTable.fromJson({
    'char_caster': _character('Caster', 'CASTER', 5, tagList: ['DPS']),
    'char_guard': _character(
      'Guard',
      'WARRIOR',
      3,
      position: 'MELEE',
      // The second is not a recruitment tag.
      tagList: ['DPS', 'Soar'],
    ),
    'char_robot': _character(
      'Lancet-2',
      'MEDIC',
      1,
      position: 'MELEE',
      tagList: ['Robot'],
    ),
    'char_top': _character('Top', 'CASTER', 6),
    'char_van': _character(' Vanguard ', 'PIONEER', 3, position: 'MELEE'),
    'char_free': _character('Not In The Pool', 'SNIPER', 4),
    'char_hidden': _character('Hidden', 'CASTER', 3, isNotObtainable: true),
    'token_drone': _character('Drone', 'TOKEN', 3),
    'trap_drone': _character('Drone', 'TRAP', 3),
    ...extra,
  });
}
