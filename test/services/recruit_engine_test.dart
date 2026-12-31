import 'dart:convert';
import 'dart:io';

import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/recruit_data.dart';
import 'package:arknight_nexus/raw_models/character.dart';
import 'package:arknight_nexus/services/normalizers/recruit_normalizer.dart';
import 'package:arknight_nexus/services/recruit_engine.dart';
import 'package:flutter_test/flutter_test.dart';

import '../features/recruit/recruit_fixture.dart';

// Tag ids of the fixture (the same on every server).
const _guard = 1;
const _sniper = 2;
const _defender = 3;
const _medic = 4;
const _supporter = 5;
const _specialist = 7;
const _vanguard = 8;
const _melee = 9;
const _ranged = 10;
const _topOperator = 11;
const _crowdControl = 12;
const _seniorOperator = 14;
const _healing = 15;
const _support = 16;
const _starter = 17;
const _dps = 19;
const _defense = 22;
const _slow = 23;
const _fastRedeploy = 25;
const _robot = 28;

void main() {
  final engine = RecruitEngine(recruitFixture);

  List<String> ids(RecruitCombination? combination) =>
      [for (final entry in combination!.candidates) entry.operatorId];

  group('coming operators', () {
    final coming =
        RecruitEngine(recruitFixture.withAdded(recruitComingFixture));
    RecruitChange? change(List<int> tagIds) =>
        coming.changeSince(engine, coming.evaluate(tagIds)!);

    test('leave a combination of others as it is', () {
      expect(change([_sniper]), isNull);
      // La Pluma is a guard, but not a one-star one.
      expect(change([_robot]), isNull);
    });

    test('are named with what the tags returned before', () {
      final healing = change([_seniorOperator, _healing])!;
      expect(ids(healing.before), ['char_128_plosis']);
      expect(
        [for (final entry in healing.added) entry.operatorId],
        ['char_473_mberry'],
      );
    });

    test('make tags match that nobody answered to', () {
      final melee = change([_supporter, _melee])!;
      expect(melee.before, isNull);
      expect(coming.evaluate([_supporter, _melee])!.guaranteedRarity, 4);
      // Two six-stars, which only come with the tag that forces them.
      final forced = coming.evaluate([_topOperator, _specialist])!;
      expect(ids(forced), ['char_437_mizuki']);
      expect(coming.changeSince(engine, forced)!.before, isNull);
      expect(change([_specialist]), isNull);
    });

    test('are compared at the same time and for the same operator', () {
      final short = coming.bands.first;
      // Roberta is a four-star: in the pool of the shortest time too, where
      // La Pluma is not.
      final support = coming.evaluate([_support], atMost: short)!;
      final changed = coming.changeSince(engine, support, atMost: short)!.added;
      expect([for (final entry in changed) entry.rarity], [4]);
      final guards = coming.evaluate([_guard], atMost: short)!;
      expect(coming.changeSince(engine, guards, atMost: short), isNull);
      expect(coming.changeSince(engine, guards), isNotNull);

      final castle = coming.evaluate([_guard], including: 'char_286_cast3')!;
      expect(
        coming.changeSince(engine, castle, including: 'char_286_cast3'),
        isNull,
      );
    });

    test('can move a result to a longer time', () {
      // Starters come at 7:30 and below; a made-up five-star starter makes
      // the nine hours return somebody.
      final later = RecruitEngine(
        recruitFixture.withAdded(const [
          RecruitPoolEntry(operatorId: 'x', rarity: 5, tagIds: [_starter]),
        ]),
      );
      final result = later.evaluate([_starter])!;
      expect(result.shorterTime, isFalse);
      final change = later.changeSince(engine, result)!;
      expect(change.before!.shorterTime, isTrue);
      expect([for (final entry in change.added) entry.operatorId], ['x']);
    });

    test('take a guarantee away', () {
      expect(coming.lostGuarantees(engine, 4), isEmpty);
      // A made-up four-star with the tag only five-stars have.
      final lower = RecruitEngine(
        recruitFixture.withAdded(const [
          RecruitPoolEntry(
            operatorId: 'x',
            rarity: 4,
            tagIds: [_crowdControl, _ranged],
          ),
        ]),
      );
      expect(engine.evaluate([_crowdControl])!.guaranteedRarity, 5);
      final lost = lower.lostGuarantees(engine, 5);
      expect([
        for (final result in lost) result.tagIds,
      ], [
        [_crowdControl],
      ]);
      expect(lost.single.guaranteedRarity, 4);
      expect(lower.lostGuarantees(engine, 4), isEmpty);
    });
  });

  group('evaluate', () {
    test('judges a combination at the longest recruitment', () {
      final sniper = engine.evaluate([_sniper])!;

      expect(sniper.band.maxMinutes, 540);
      expect(sniper.shorterTime, isFalse);
      // Kroos (3), May (4) and Blue Poison (5): the two-star Rangers is
      // below the band and Exusiai needs Top Operator.
      expect(ids(sniper), ['char_129_bluep', 'char_133_mm', 'char_124_kroos']);
      expect(sniper.guaranteedRarity, 3);
      expect(sniper.bestRarity, 5);
      expect(sniper.singleRarity, isFalse);
    });

    test('raises the guarantee when the low rarities are out of the band', () {
      // THRM-EX is a one-star specialist; at nine hours only Gravel, Rope
      // and Projekt Red are left.
      final specialist = engine.evaluate([_specialist])!;

      expect(specialist.guaranteedRarity, 4);
      expect(specialist.candidates, hasLength(3));
      expect(specialist.contains('char_376_therex'), isFalse);
    });

    test('gives six-stars only with Top Operator', () {
      final top = engine.evaluate([_topOperator])!;
      expect(top.guaranteedRarity, 6);
      expect(top.singleRarity, isTrue);
      expect(top.shorterTime, isFalse);
      expect(top.candidates, hasLength(4));

      expect(ids(engine.evaluate([_sniper, _topOperator])), [
        'char_103_angel',
      ]);
      for (final combination in engine.combinations([
        _sniper,
        _ranged,
        _dps,
      ])) {
        expect(combination.contains('char_103_angel'), isFalse);
      }
    });

    test('gives only five-stars with Senior Operator', () {
      final senior = engine.evaluate([_seniorOperator])!;

      expect(senior.guaranteedRarity, 5);
      expect(senior.singleRarity, isTrue);
      expect(senior.candidates, hasLength(8));
      // Nobody is a five-star and a six-star.
      expect(engine.evaluate([_seniorOperator, _topOperator]), isNull);
    });

    test('judges Robot at the shortest band and says so', () {
      final robot = engine.evaluate([_robot])!;

      expect(robot.shorterTime, isTrue);
      expect((robot.band.minMinutes, robot.band.maxMinutes), (10, 230));
      expect(robot.guaranteedRarity, 1);
      expect(robot.singleRarity, isTrue);
      expect(robot.candidates, hasLength(4));

      final lancet = engine.evaluate([_medic, _robot])!;
      expect(ids(lancet), ['char_285_medic2']);
      expect(lancet.band.maxMinutes, 230);
    });

    test('judges Starter at the middle band', () {
      final starter = engine.evaluate([_starter])!;

      expect(starter.shorterTime, isTrue);
      expect((starter.band.minMinutes, starter.band.maxMinutes), (240, 450));
      expect(starter.guaranteedRarity, 2);
      expect(starter.candidates, hasLength(3));
    });

    test('is null when the tags match nobody', () {
      expect(engine.evaluate([_robot, _starter]), isNull);
      expect(engine.evaluate([_sniper, _specialist]), isNull);
      expect(engine.evaluate(const []), isNull);
    });

    test('orders the tags as the tag list does and drops unknown ones', () {
      final combination = engine.evaluate([_healing, 999, _vanguard, _healing]);

      expect(combination!.tagIds, [_vanguard, _healing]);
      expect(ids(combination), ['char_151_myrtle']);
      expect(engine.evaluate([999]), isNull);
    });

    test('with an operator, uses the longest band that returns them', () {
      // Melee at nine hours has three- to five-stars; the two-star Yato
      // needs the band below.
      final melee = engine.evaluate([_melee], including: 'char_502_nblade')!;
      expect(melee.band.maxMinutes, 450);
      expect(melee.shorterTime, isTrue);
      expect(melee.guaranteedRarity, 2);
      expect(melee.contains('char_502_nblade'), isTrue);

      // Exusiai is a sniper, but never without Top Operator.
      expect(engine.evaluate([_sniper], including: 'char_103_angel'), isNull);
    });
  });

  group('the times a result holds for', () {
    (int, int) times(RecruitCombination combination) =>
        (combination.minMinutes, combination.maxMinutes);

    test('end where another band returns other operators', () {
      // Below 7:40 the two-star Rangers joins the snipers.
      final sniper = engine.evaluate([_sniper])!;
      expect(times(sniper), (460, 540));
      expect(sniper.anyShorterTime, isFalse);

      // Five-stars whatever the time.
      final senior = engine.evaluate([_seniorOperator])!;
      expect(times(senior), (10, 540));
      expect(senior.anyShorterTime, isTrue);
    });

    test('reach down to the shortest time for Robot and Starter', () {
      final robot = engine.evaluate([_robot])!;
      expect(times(robot), (10, 230));
      expect(robot.anyShorterTime, isTrue);

      // The same three two-stars in the two shorter bands.
      final starter = engine.evaluate([_starter])!;
      expect(starter.band.minMinutes, 240);
      expect(times(starter), (10, 450));
      expect(starter.anyShorterTime, isTrue);
      expect(starter.shorterTime, isTrue);
    });

    test('are one band when the next one changes the candidates', () {
      // Yato among the vanguards: with Texas between 4:00 and 7:30, without
      // her at 3:50 or less.
      final vanguard = engine.evaluate(
        [_vanguard],
        including: 'char_502_nblade',
      )!;
      expect(times(vanguard), (240, 450));
      expect(vanguard.anyShorterTime, isFalse);
      expect(vanguard.shorterTime, isTrue);
      expect(vanguard.candidates, hasLength(4));
      expect(
        engine.evaluate([_vanguard], atMost: engine.bands.first)!.candidates,
        hasLength(3),
      );

      // With Starter it is Yato alone at any time that returns two-stars.
      final starter = engine.evaluate(
        [_vanguard, _starter],
        including: 'char_502_nblade',
      )!;
      expect(times(starter), (10, 450));
      expect(starter.anyShorterTime, isTrue);
    });
  });

  group('at a chosen time', () {
    final shortest = engine.bands.first;
    final middle = engine.bands[1];

    test('a timer falls in a shorter band or in none', () {
      expect(engine.shorterBand(null), isNull);
      expect(engine.shorterBand(540), isNull);
      expect(engine.shorterBand(460), isNull);
      expect(engine.shorterBand(450), same(middle));
      expect(engine.shorterBand(300), same(middle));
      expect(engine.shorterBand(230), same(shortest));
      expect(engine.shorterBand(1), same(shortest));
      // Past the table: nothing to choose.
      expect(engine.shorterBand(600), isNull);
    });

    test('judges the tags in that band', () {
      // Medic at 3:50 or less: Perfumer, Ansel and Lancet-2, no Ptilopsis.
      final medic = engine.evaluate([_medic], atMost: shortest)!;
      expect(ids(medic), [
        'char_181_flower',
        'char_212_ansel',
        'char_285_medic2',
      ]);
      expect(medic.band, same(shortest));
      expect(medic.shorterTime, isTrue);
      expect(medic.guaranteedRarity, 1);

      // What the lookup of Lancet-2 lists is what that band gives.
      for (final row in engine.combinationsFor('char_285_medic2')) {
        final judged = engine.evaluate(row.tagIds, atMost: row.band)!;
        expect(ids(judged), ids(row), reason: '${row.tagIds}');
      }
      for (final row in engine.combinationsFor('char_502_nblade')) {
        final judged = engine.evaluate(row.tagIds, atMost: row.band)!;
        expect(ids(judged), ids(row), reason: '${row.tagIds}');
        expect(judged.contains('char_502_nblade'), isTrue);
      }
    });

    test('a result that the longest time gives too needs no shorter time', () {
      final senior = engine.evaluate([_seniorOperator], atMost: shortest)!;
      expect(senior.band, same(shortest));
      expect(senior.candidates, hasLength(8));
      expect(senior.shorterTime, isFalse);
      expect((senior.minMinutes, senior.maxMinutes), (10, 540));
    });

    test('still falls to a shorter band when nobody matches', () {
      final robot = engine.evaluate([_robot], atMost: middle)!;
      expect(robot.band, same(shortest));
      expect(robot.candidates, hasLength(4));
    });

    test('lists the combinations of that band', () {
      final results = engine.combinations(
        [_medic, _robot, _seniorOperator],
        atMost: shortest,
      );
      expect(
        [for (final result in results) result.tagIds],
        [
          [_medic, _seniorOperator],
          [_seniorOperator],
          [_medic, _robot],
          [_medic],
          [_robot],
        ],
      );
      expect(
        [for (final result in results) result.shorterTime],
        [false, false, true, true, true],
      );
    });

    test('a band the table does not have is no choice', () {
      const unknown = RecruitBand(
        minMinutes: 10,
        maxMinutes: 60,
        minRarity: 1,
        maxRarity: 1,
      );

      final medic = engine.evaluate([_medic], atMost: unknown)!;
      expect(medic.band, same(engine.longestBand));
      expect(medic.shorterTime, isFalse);
    });
  });

  group('combinations', () {
    test('lists every part of the selection that matches someone', () {
      final results = engine.combinations([
        _robot,
        _starter,
        _specialist,
        _seniorOperator,
        _sniper,
      ]);

      // Highest guarantee first, then the fewest candidates, then the
      // fewest tags, then the tag order.
      expect(
        [for (final result in results) result.tagIds],
        [
          [_sniper, _seniorOperator],
          [_specialist, _seniorOperator],
          [_seniorOperator],
          [_specialist],
          [_sniper],
          [_sniper, _starter],
          [_starter],
          [_specialist, _robot],
          [_robot],
        ],
      );
      expect(
        [for (final result in results) result.guaranteedRarity],
        [5, 5, 5, 4, 3, 2, 2, 1, 1],
      );
      expect(
        [for (final result in results) result.shorterTime],
        [false, false, false, false, false, true, true, true, true],
      );
    });

    test('has at most three tags in a combination', () {
      final results = engine.combinations([
        _ranged,
        _medic,
        _healing,
        _support,
        _seniorOperator,
      ]);

      expect(results.map((result) => result.tagIds.length).toSet(), {1, 2, 3});
      // Ptilopsis answers to all five.
      expect(
        results.where((result) => result.tagIds.length == 3),
        hasLength(10),
      );
    });

    test('is empty without tags', () {
      expect(engine.combinations(const []), isEmpty);
      expect(engine.combinations(const [999]), isEmpty);
    });
  });

  group('guaranteed', () {
    List<List<int>> tags(int minRarity) => [
          for (final result in engine.guaranteed(minRarity)) result.tagIds,
        ];

    test('lists the shortest combinations that guarantee four stars', () {
      expect(tags(4), [
        // Five-stars only.
        [_crowdControl],
        [24],
        [27],
        [_defender, _dps],
        [_dps, _defense],
        // Four-stars and better.
        [_specialist],
        [13],
        [_support],
        [_fastRedeploy],
        [26],
        [_sniper, _slow],
        [_vanguard, _healing],
        [_healing, 18],
        [_dps, _slow],
      ]);
    });

    test('lists the shortest combinations that guarantee five stars', () {
      expect(tags(5), [
        [_crowdControl],
        [24],
        [27],
        [_defender, _dps],
        [_medic, _support],
        [_ranged, _support],
        [_healing, _support],
        [_dps, _defense],
      ]);
    });

    test('leaves out the tags that force a rarity and longer versions', () {
      for (final minRarity in [4, 5]) {
        for (final result in engine.guaranteed(minRarity)) {
          expect(result.tagIds, isNot(contains(_topOperator)));
          expect(result.tagIds, isNot(contains(_seniorOperator)));
          expect(result.shorterTime, isFalse);
          expect(result.guaranteedRarity, greaterThanOrEqualTo(minRarity));
        }
      }
      // Specialist alone guarantees four stars, so no pair with it is listed.
      expect(
        tags(4).where(
          (tagIds) => tagIds.length > 1 && tagIds.contains(_specialist),
        ),
        isEmpty,
      );
    });

    test('nothing guarantees a six-star without Top Operator', () {
      expect(engine.guaranteed(6), isEmpty);
    });
  });

  group('combinationsFor', () {
    List<String> rows(String operatorId) => [
          for (final result in engine.combinationsFor(operatorId))
            '${result.tagIds.join('+')}: ${result.candidates.length}',
        ];

    test('lists the narrowest combinations of a five-star first', () {
      expect(rows('char_144_red'), [
        '$_specialist+$_crowdControl: 1',
        '$_specialist+$_seniorOperator: 1',
        '$_crowdControl+$_fastRedeploy: 1',
        '$_seniorOperator+$_fastRedeploy: 1',
        '$_fastRedeploy: 2',
        '$_melee+$_crowdControl: 2',
        '$_specialist: 3',
        '$_crowdControl: 3',
        '$_melee+$_seniorOperator: 4',
        '$_seniorOperator: 8',
        '$_melee: 14',
      ]);
    });

    test('a six-star needs Top Operator in every combination', () {
      final results = engine.combinationsFor('char_103_angel');

      expect(
        [for (final result in results) result.tagIds],
        [
          [_sniper, _topOperator],
          [_ranged, _topOperator, _dps],
          [_ranged, _topOperator],
          [_topOperator, _dps],
          [_topOperator],
        ],
      );
      for (final result in results) {
        expect(result.contains('char_103_angel'), isTrue);
        expect(result.shorterTime, isFalse);
      }
    });

    test('a robot is looked up at the shortest band', () {
      final results = engine.combinationsFor('char_285_medic2');

      expect(
        [for (final result in results) result.tagIds],
        [
          [_medic, _robot],
          [_healing, _robot],
          [_ranged, _robot],
          [_medic],
          [_ranged, _healing],
          [_robot],
          [_healing],
          [_ranged],
        ],
      );
      for (final result in results) {
        expect(result.band.maxMinutes, 230);
        expect(result.shorterTime, isTrue);
      }
      // Medic at that time: Lancet-2, Ansel and Perfumer, not Ptilopsis.
      expect(
        results.firstWhere((result) => result.tagIds.length == 1).candidates,
        hasLength(3),
      );
    });

    test('leaves out a combination a part of which is as narrow', () {
      // Sniper + Ranged returns the same three as Sniper alone.
      final tags = [
        for (final result in engine.combinationsFor('char_124_kroos'))
          result.tagIds,
      ];
      expect(tags, [
        [_sniper],
        [_ranged, _dps],
        [_dps],
        [_ranged],
      ]);
    });

    test('is empty for an operator recruitment does not return', () {
      expect(engine.combinationsFor('char_002_amiya'), isEmpty);
    });
  });

  group('tags', () {
    test('are sorted into four groups', () {
      List<int> inGroup(RecruitTagGroup group) =>
          [for (final tag in engine.tagsIn(group)) tag.id];

      expect(inGroup(RecruitTagGroup.rarity), [11, 14, 17, 28]);
      expect(inGroup(RecruitTagGroup.position), [9, 10]);
      expect(inGroup(RecruitTagGroup.profession), [1, 2, 3, 4, 5, 6, 7, 8]);
      expect(
        inGroup(RecruitTagGroup.affix),
        [12, 13, 15, 16, 18, 19, 20, 21, 22, 23, 24, 25, 26, 27, 29],
      );
      expect(
        RecruitTagGroup.values.expand(inGroup),
        unorderedEquals(recruitFixture.tags.map((tag) => tag.id)),
      );
    });

    test('a tag the table gives a rarity belongs to the rarity group', () {
      final custom = RecruitEngine(
        const RecruitData(
          tags: [RecruitTag(id: 40, name: 'Veteran')],
          pool: [
            RecruitPoolEntry(operatorId: 'a', rarity: 5, tagIds: [40]),
          ],
          specialTagRarities: {
            40: [5],
          },
        ),
      );

      expect(custom.groupOf(40), RecruitTagGroup.rarity);
    });

    test('names the tags that force a rarity', () {
      expect(
        [
          for (final (tag, rarities) in engine.specialTags)
            '${tag.name}: $rarities',
        ],
        ['고급 특별 채용: [6]', '특별 채용: [5]'],
      );
    });

    test('names the tags that need a shorter recruitment', () {
      expect(
        [
          for (final result in engine.shorterTimeTags)
            (
              engine.tag(result.tagIds.single)!.name,
              result.band.maxMinutes,
              result.guaranteedRarity,
            ),
        ],
        [('신입', 450, 2), ('로봇', 230, 1), ('원소', 230, 1)],
      );
    });
  });

  group('without a time table', () {
    final engine = RecruitEngine(
      RecruitData(
        tags: recruitFixture.tags,
        pool: recruitFixture.pool,
        specialTagRarities: recruitFixture.specialTagRarities,
        problem: 'no recruitRarityTable',
      ),
    );

    test('every rarity a tag does not force is in one band', () {
      expect(engine.hasTimes, isFalse);
      expect(engine.bands, hasLength(1));
      expect(
        (engine.longestBand.minRarity, engine.longestBand.maxRarity),
        (1, 5),
      );
      expect(engine.longestBand.maxMinutes, 0);
    });

    test('combinations still work and none asks for a shorter time', () {
      final sniper = engine.evaluate([_sniper])!;
      // With Rangers, still without Exusiai.
      expect(sniper.candidates, hasLength(4));
      expect(sniper.guaranteedRarity, 2);
      expect(sniper.shorterTime, isFalse);
      expect(engine.evaluate([_robot])!.shorterTime, isFalse);
      expect(engine.evaluate([_topOperator])!.guaranteedRarity, 6);
      expect(engine.shorterBand(230), isNull);
    });
  });

  group('matchRecruitTags', () {
    List<int> match(String input) =>
        matchRecruitTags(input, recruitFixture.tags);

    test('a word names the only tag that starts with it', () {
      expect(match('로'), [_robot]);
      expect(match('로 신'), [_robot, _starter]);
      expect(match('  신,로  '), [_starter, _robot]);
    });

    test('a word several tags start with names none', () {
      // 스나이퍼 and 스페셜리스트.
      expect(match('스'), isEmpty);
      expect(match('스나'), [_sniper]);
      expect(match('스 로'), [_robot]);
    });

    test('a whole name wins over a longer one that starts with it', () {
      const tags = [
        RecruitTag(id: 16, name: '支援'),
        RecruitTag(id: 28, name: '支援机械'),
      ];

      expect(matchRecruitTags('支', tags), isEmpty);
      expect(matchRecruitTags('支援', tags), [16]);
      expect(matchRecruitTags('支援机', tags), [28]);
    });

    test('a name of several words is one tag', () {
      // Its second and third word would name Senior Operator.
      expect(match('고급 특별 채용'), [_topOperator]);
      expect(match('특별 채용'), [_seniorOperator]);
      expect(match('고급 로봇'), [_topOperator, _robot]);
    });

    test('ignores case, hyphens and words that name nothing', () {
      const tags = [
        RecruitTag(id: 11, name: 'Top Operator'),
        RecruitTag(id: 14, name: 'Senior Operator'),
        RecruitTag(id: 18, name: 'DP-Recovery'),
        RecruitTag(id: 19, name: 'DPS'),
        RecruitTag(id: 25, name: 'Fast-Redeploy'),
      ];

      expect(matchRecruitTags('top operator', tags), [11]);
      expect(matchRecruitTags('FAST', tags), [25]);
      expect(matchRecruitTags('fast redeploy', tags), [25]);
      expect(matchRecruitTags('dp', tags), isEmpty);
      expect(matchRecruitTags('dps', tags), [19]);
      expect(matchRecruitTags('dp-r', tags), [18]);
      expect(matchRecruitTags('zzz senior', tags), [14]);
      expect(matchRecruitTags('operator', tags), isEmpty);
    });

    test('words are joined only for a name of as many words', () {
      const tags = [
        RecruitTag(id: 2, name: 'Sniper'),
        RecruitTag(id: 3, name: 'Defender'),
        RecruitTag(id: 5, name: 'Supporter'),
        RecruitTag(id: 11, name: 'Top Operator'),
        RecruitTag(id: 12, name: 'Crowd-Control'),
        RecruitTag(id: 14, name: 'Senior Operator'),
        RecruitTag(id: 22, name: 'Defense'),
        RecruitTag(id: 24, name: 'Debuff'),
      ];

      // "sn" and "debu" start Sniper and Debuff, which nobody typed.
      expect(matchRecruitTags('s n', tags), isEmpty);
      expect(matchRecruitTags('de bu', tags), isEmpty);
      expect(matchRecruitTags('sn', tags), [2]);
      expect(matchRecruitTags('debu', tags), [24]);
      // The names of two words still take two typed words.
      expect(matchRecruitTags('top op', tags), [11]);
      expect(matchRecruitTags('crowd con', tags), [12]);
      expect(matchRecruitTags('senior operator sn', tags), [14, 2]);
      // Three words are no name here: read one by one.
      expect(matchRecruitTags('top operator sniper', tags), [11, 2]);
    });

    test('names a tag once', () {
      expect(match('로 로봇 로'), [_robot]);
      expect(match(''), isEmpty);
    });
  });

  // The numbers of the plan, on the tables `tool/fetch_gamedata.dart`
  // downloads. Skipped by default; a region that was not downloaded passes
  // without checking anything.
  group('on the full tables', () {
    for (final region in RegionCode.values) {
      test(
        region.value,
        () {
          final dir = 'build/gamedata/${region.value}/gamedata/excel';
          final gacha = File('$dir/gacha_table.json');
          final characters = File('$dir/character_table.json');
          if (!gacha.existsSync() || !characters.existsSync()) {
            // ignore: avoid_print
            print('${region.value}: not downloaded');
            return;
          }
          final data = const RecruitNormalizer().normalize(
            jsonDecode(gacha.readAsStringSync()),
            RawCharacterTable.fromJson(
              jsonDecode(characters.readAsStringSync()) as Map<String, Object?>,
            ),
          );
          expect(data.problem, isNull);
          final engine = RecruitEngine(data);

          final tagIds = [for (final tag in data.tags) tag.id];
          var matching = 0;
          var atLongest = 0;
          for (var a = 0; a < tagIds.length; a++) {
            for (var b = a; b < tagIds.length; b++) {
              for (var c = b; c < tagIds.length; c++) {
                // a == b == c is one tag, a == b < c is skipped, a < b == c
                // is a pair.
                if (a == b && b != c) {
                  continue;
                }
                final result = engine.evaluate({
                  tagIds[a],
                  tagIds[b],
                  tagIds[c],
                });
                if (result != null) {
                  matching++;
                  if (!result.shorterTime) {
                    atLongest++;
                  }
                }
              }
            }
          }
          final four = engine.guaranteed(4);
          final five = engine.guaranteed(5);
          // ignore: avoid_print
          print(
            '${region.value}: pool ${data.pool.length}, '
            '$matching combinations ($atLongest at the longest time), '
            '${four.length} shortest for 4*, ${five.length} for 5*',
          );

          final cn = region == RegionCode.cn;
          expect(atLongest, cn ? greaterThanOrEqualTo(507) : 507);
          expect(four, hasLength(cn ? 37 : 35));
          expect(
            engine.evaluate([_robot])!.candidates,
            hasLength(cn ? greaterThanOrEqualTo(8) : 8),
          );
          expect(
            engine.evaluate([_starter])!.candidates,
            hasLength(cn ? greaterThanOrEqualTo(5) : 5),
          );
          expect(engine.guaranteed(6), isEmpty);
          for (final entry in data.pool) {
            final rows = engine.combinationsFor(entry.operatorId);
            expect(rows, isNotEmpty, reason: entry.operatorId);
            // The calculator, set to a row's time, shows the row.
            for (final row in rows) {
              final judged = engine.evaluate(
                row.tagIds,
                atMost: engine.shorterBand(
                  row.shorterTime ? row.band.maxMinutes : null,
                ),
              );
              expect(
                [for (final candidate in judged!.candidates) candidate],
                row.candidates,
                reason: '${entry.operatorId} ${row.tagIds}',
              );
            }
          }
        },
        tags: 'full-data',
      );
    }
  });
}
