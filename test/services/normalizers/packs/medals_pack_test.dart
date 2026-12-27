import 'dart:convert';

import 'package:arknight_nexus/core/errors/app_failure.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/packs/medals.dart';
import 'package:arknight_nexus/services/normalizers/packs/medals_pack.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fixtures/packs/medals/medals_fixture.dart';

/// The pack of one medal, changed by a test.
Medal _medal(Map<String, Object?> json) => medalsPack
    .normalize(
      medalsInput({
        'medal_table.json': {
          'medalList': [
            {'medalId': 'a', 'medalName': 'A', 'medalType': 'page', ...json},
          ],
          'medalTypeData': <String, Object?>{},
        },
        'activity_table.json': const {},
      }),
    )['']!
    .medals
    .single;

List<MedalPeriod>? _periods(List<(int, int)> closures) => _medal({
      'expireTimes': [
        for (final (start, end) in closures)
          {'start': start, 'end': end, 'type': 'TEMP'},
      ],
    }).periods;

void main() {
  test('the book has the pages of the table in its order, with its names', () {
    final kr = medalsFixtureData();
    expect(kr.types.first.id, 'playerMedal');
    expect(kr.types.first.name, '경력 훈장');
    expect(kr.types.last.id, 'hiddenMedal');
    expect(kr.types, hasLength(10));

    // CN has pages of its own.
    final cn = medalsFixtureData(RegionCode.cn);
    expect(
      {for (final type in cn.types) type.id: type.name},
      containsPair('milestoneMedal', '进程奖章'),
    );
    expect(cn.medal('medal_camp_rotate_01')!.typeId, 'affairsMedal');
  });

  test('a page no table lists goes by its id', () {
    final data = medalsPack.normalize(
      medalsInput({
        'medal_table.json': {
          'medalList': [
            {'medalId': 'a', 'medalName': 'A', 'medalType': 'newMedal'},
          ],
          'medalTypeData': <String, Object?>{},
        },
      }),
    )['']!;
    expect(data.types.single.id, 'newMedal');
    expect(data.types.single.name, 'newMedal');
  });

  test('a set holds the advanced medals no list of the table has', () {
    final data = medalsFixtureData();
    final set = data.set('medalGroupActivity43side')!;
    expect(set.name, '붉게 물든 벨벳 훈장 세트');
    expect(set.medalIds, hasLength(11));
    expect(
      set.medalIds.sublist(9),
      ['medal_activity_43side_10', 'medal_activity_43side_105'],
    );

    final origin = data.medal('medal_activity_43side_10')!;
    final advanced = data.medal('medal_activity_43side_105')!;
    expect(origin.advancedId, advanced.id);
    expect(origin.isAdvanced, isFalse);
    expect(advanced.originId, origin.id);
    expect(advanced.isAdvanced, isTrue);
    expect(advanced.rank, 2);
    expect(advanced.setId, set.id);
    expect(advanced.description, isEmpty);
    expect(advanced.condition, contains('최대 2회'));
    // It follows the medal it betters in the book as well.
    final ids = [for (final medal in data.medals) medal.id];
    expect(ids.indexOf(advanced.id), ids.indexOf(origin.id) + 1);
  });

  test('sets stand newest first and know their events, reruns too', () {
    final data = medalsFixtureData();
    expect(
      [
        for (final set in data.sets)
          if (set.unreleasedSource == null) set.id,
      ],
      [
        'medalGroupRogue06',
        'medalGroupActivity44side',
        'medalGroupActivity43side',
        'medalGroupActivityRune05',
      ],
    );
    expect(
      data.set('medalGroupActivity43side')!.eventIds,
      ['act43sre', 'act43side'],
    );
    expect(data.setOfEvent('act43side')!.id, 'medalGroupActivity43side');
    expect(data.setOfEvent('act43sre')!.id, 'medalGroupActivity43side');
    expect(data.event('act43sre')!.isRerun, isTrue);
    expect(data.set('medalGroupActivityRune05')!.eventIds, isEmpty);
    // An event with medals but without a set, and one with neither.
    expect(data.event('act21mini'), isNotNull);
    expect(data.setOfEvent('act21mini'), isNull);
    expect(data.medal('medal_activity_21mini_01')!.eventIds, ['act21mini']);
    expect(data.event('act9switch'), isNull);
  });

  test('a medal for a whole set has the medals it takes instead of a text', () {
    final medal = medalsFixtureData().medal('medal_activity_43side_01')!;
    expect(medal.condition, isEmpty);
    expect(medal.requiredIds, hasLength(9));
    expect(medal.requiredIds.first, 'medal_activity_43side_02');
    expect(medal.rank, 3);
  });

  test('a story medal knows its operator and record', () {
    final medal = medalsFixtureData().medal('medal_story_12fce_1')!;
    expect(medal.operatorId, 'char_009_12fce');
    expect(medal.storySetId, 'story_12fce_set_1');
  });

  test('hidden medals are marked', () {
    final data = medalsFixtureData();
    expect(data.medal('medal_hidden_eggstage_01')!.isHidden, isTrue);
    expect(data.medal('medal_player_lv_01')!.isHidden, isFalse);
  });

  group('texts', () {
    test('keep the names in angle brackets', () {
      final medal = medalsFixtureData().medal('medal_hidden_24side_02')!;
      expect(medal.condition, startsWith('<불을 쫓는 낙엽> 이벤트 기간 동안, 3★ 평가로'));
    });

    test('lose the italics of EN', () {
      final raw = medalsFixtureTables(RegionCode.en);
      expect(jsonEncode(raw['medal_table.json']), contains('<i>'));
      final data = medalsFixtureData(RegionCode.en);
      for (final medal in data.medals) {
        expect(medal.condition, isNot(contains('<')), reason: medal.id);
        expect(medal.description, isNot(contains('<')), reason: medal.id);
      }
    });

    test("lose the game's own marks and nothing else", () {
      final medal = _medal({
        'getMethod': r'Beat <@ba.vup>two</> <$ba.stun>foes</> of <Lone Trail>',
        'description': r' One\nline ',
      });
      expect(medal.condition, 'Beat two foes of <Lone Trail>');
      expect(medal.description, 'One\nline');
    });
  });

  group('the times a medal can be earned in', () {
    test('lie between those the table says it is expired in', () {
      final data = medalsFixtureData();
      final first = data.event('act43side')!;
      final rerun = data.event('act43sre')!;
      final periods = data.medal('medal_activity_43side_01')!.periods!;
      expect(periods, [
        // Until the event stopped giving its rewards.
        const MedalPeriod(end: 1764788400),
        MedalPeriod(start: rerun.startTime, end: 1799434800),
      ]);
      expect(periods.first.contains(first.startTime), isTrue);
      expect(periods.any((period) => period.contains(1770000000)), isFalse);
    });

    test('are not limited without any', () {
      expect(medalsFixtureData().medal('medal_player_lv_01')!.periods, isNull);
      expect(_periods([]), isNull);
      // Empty lists come as `{}`.
      expect(_medal({'expireTimes': const {}}).periods, isNull);
    });

    test('may begin with a date and have no end', () {
      expect(
        medalsFixtureData().medal('medal_growth_evolve1_01')!.periods,
        [const MedalPeriod(start: 1609304400)],
      );
    });

    test('may be over without a date', () {
      expect(
        medalsFixtureData().medal('medal_activity_1lock_01')!.periods,
        isEmpty,
      );
    });

    test('ignore an expiry in 2099 and bear overlaps', () {
      expect(_periods([(4092580799, -1)]), isNull);
      expect(
        _periods([(-1, 100), (50, 200), (300, 4092580799)]),
        [const MedalPeriod(start: 200, end: 300)],
      );
    });
  });

  group('what the region does not have yet', () {
    test('comes after its own, with the source and in its language', () {
      final data = medalsFixtureData();
      final ahead = data.medal('medal_activity_55side_01')!;
      expect(ahead.unreleasedSource, 'cn');
      expect(ahead.name, '“铁流”');
      // Its dates would be those of CN.
      expect(ahead.periods, isNull);

      final flags = [for (final medal in data.medals) medal.isUnreleased];
      expect(flags.lastIndexOf(false), lessThan(flags.indexOf(true)));
      // The next to come first.
      expect(
        [
          for (final set in data.sets)
            if (set.unreleasedSource != null) set.id,
        ],
        ['medalGroupActivity55side', 'medalGroupActivity56side'],
      );
      // What both have stays in the region's words.
      expect(data.medal('medal_player_lv_01')!.unreleasedSource, isNull);
      expect(data.medal('medal_player_lv_01')!.name, '노력가의 훈장 I');
    });

    test("stands on the page the region has the medal's neighbours on", () {
      final data = medalsFixtureData();
      // CN calls the subtype of the first `towerMedal` and that of the second
      // `campMedal`.
      expect(data.medal('medal_camp_rotate_33')!.typeId, 'campMedal');
      expect(data.medal('medal_tower_complete_21')!.typeId, 'towerMedal');
      expect(data.medal('medal_growth_char_09')!.typeId, 'growthMedal');
      expect(data.set('medalGroupActivity55side')!.typeId, 'activityMedal');
      // So no page of CN is needed.
      expect(data.types.every((type) => type.unreleasedSource == null), isTrue);
    });

    test('brings its page along when the region has none like it', () {
      final kr = medalsFixtureTables(RegionCode.kr);
      final cn = jsonDecode(jsonEncode(medalsFixtureTables(RegionCode.cn)))
          as Map<String, dynamic>;
      final table = cn['medal_table.json'] as Map<String, dynamic>;
      (table['medalTypeData'] as Map)['zooMedal'] = {
        'medalGroupId': 'zooMedal',
        'sortId': 9,
        'medalName': '动物奖章',
        'groupData': <String, Object?>{},
      };
      (table['medalList'] as List).add({
        'medalId': 'medal_zoo',
        'medalName': '猫',
        'medalType': 'zooMedal',
      });
      final data = medalsPack.normalize(
        medalsInput(
          kr,
          sources: {
            RegionCode.cn: {
              for (final MapEntry(:key, :value) in cn.entries)
                key: value as Map<String, Object?>,
            },
          },
        ),
      )['']!;
      expect(data.medal('medal_zoo')!.typeId, 'zooMedal');
      expect(data.types.last.name, '动物奖章');
      expect(data.types.last.unreleasedSource, 'cn');
    });

    test('has its events, also the rerun of a set the region has', () {
      final data = medalsFixtureData();
      expect(
        data.set('medalGroupActivity55side')!.eventIds,
        ['act55side'],
      );
      expect(data.event('act55side')!.unreleasedSource, 'cn');
      expect(
        data.set('medalGroupActivity44side')!.eventIds,
        ['act44side', 'act44sre'],
      );
      expect(data.event('act44sre')!.unreleasedSource, 'cn');
    });

    test('is nothing for CN', () {
      expect(medalsPack.sourceRegions(RegionCode.cn), isEmpty);
      expect(
        medalsPack.sourceRegions(RegionCode.tw),
        [RegionCode.en, RegionCode.cn],
      );
    });
  });

  test('a new medal in a set both have joins it', () {
    Map<String, Map<String, Object?>> tables(List<String> ids) => {
          'medal_table.json': {
            'medalList': [
              for (final id in ids)
                {'medalId': id, 'medalName': id, 'medalType': 'page'},
            ],
            'medalTypeData': {
              'page': {
                'groupData': [
                  {'groupId': 'set', 'groupName': 'Set', 'medalId': ids},
                ],
              },
            },
          },
        };
    final data = medalsPack.normalize(
      medalsInput(
        tables(['a', 'b']),
        sources: {
          RegionCode.cn: tables(['a', 'new', 'b']),
        },
      ),
    )['']!;
    expect(data.set('set')!.medalIds, ['a', 'b', 'new']);
    expect(data.medal('new')!.setId, 'set');
    expect(data.medal('new')!.isUnreleased, isTrue);
  });

  test('an unknown grade, a missing medal and odd fields do no harm', () {
    final medal = _medal({
      'rarity': 'GOLD',
      'preMedalIdList': ['nobody'],
      'advancedMedal': 'nobody',
      'originMedal': 'nobody',
      'unlockParam': const {},
      'template': 'CharStoryUnlock',
      'getMethod': null,
    });
    expect(medal.rank, 0);
    expect(medal.requiredIds, isEmpty);
    expect(medal.advancedId, isNull);
    expect(medal.isAdvanced, isFalse);
    expect(medal.storySetId, isNull);
  });

  test('a table without medals is an error, a missing activity table not', () {
    expect(
      () => medalsPack.normalize(medalsInput({})),
      throwsA(isA<ParseFailure>()),
    );
    final data = medalsPack.normalize(
      medalsInput({
        'medal_table.json':
            medalsFixtureTables(RegionCode.kr)['medal_table.json']!,
      }),
    )['']!;
    expect(data.events, isEmpty);
    expect(data.set('medalGroupActivity43side')!.eventIds, isEmpty);
  });

  test('is the same after its own encoding', () {
    final data = medalsPack.normalize(
      medalsInput(
        medalsFixtureTables(RegionCode.kr),
        sources: {RegionCode.cn: medalsFixtureTables(RegionCode.cn)},
      ),
    )['']!;
    expect(
      jsonEncode(medalsPack.encode(medalsFixtureData())),
      jsonEncode(medalsPack.encode(data)),
    );
  });
}
