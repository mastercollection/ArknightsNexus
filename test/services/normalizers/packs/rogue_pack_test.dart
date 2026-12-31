import 'dart:convert';

import 'package:arknight_nexus/core/errors/app_failure.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/packs/pack_spec.dart';
import 'package:arknight_nexus/domain/packs/rogue_events.dart';
import 'package:arknight_nexus/domain/packs/rogue_guide.dart';
import 'package:arknight_nexus/features/rogue/rogue_filter.dart';
import 'package:arknight_nexus/services/normalizers/packs/rogue/rogue_events_normalizer.dart';
import 'package:arknight_nexus/services/normalizers/packs/rogue_pack.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fixtures/packs/rogue/rogue_fixture.dart';

const _themes = [
  'rogue_1',
  'rogue_2',
  'rogue_3',
  'rogue_4',
  'rogue_5',
  'rogue_6',
];

RogueGuide _guide(int theme) => rogueFixtureGuides['rogue_$theme']!;
RogueEvents _events(int theme) => rogueFixtureEvents['rogue_$theme']!;

RogueOperation _operation(int theme, String id) => _guide(theme).operation(id)!;

/// The fixture with [change] applied to the raw details of [topicId].
PackInput _changed(
  String topicId,
  void Function(Map<String, Object?> detail) change,
) {
  final table = rogueFixtureTable();
  final details = table['details']! as Map;
  change((details[topicId]! as Map).cast());
  return rogueFixtureInput(table);
}

void main() {
  group('the rogue specs', () {
    for (final spec in <PackSpec<Object?>>[
      roguePack,
      rogueGuidePack,
      rogueEventsPack,
    ]) {
      test('${spec.id} reads its table, of the regions ahead too', () {
        expect(spec.enabled, isTrue);
        expect(spec.tables, [rogueTable]);
        for (final region in RegionCode.values) {
          expect(spec.sourceRegions(region), aheadRegionsOf(region));
        }
      });

      test('${spec.id} fails without the table or its themes', () {
        PackInput withTables(Map<String, Map<String, Object?>> tables) {
          final input = rogueFixtureInput();
          return PackInput(
            region: input.region,
            version: input.version,
            tables: tables,
          );
        }

        for (final tables in [
          <String, Map<String, Object?>>{},
          {rogueTable: <String, Object?>{}},
          {
            rogueTable: {'topics': <Object?>[], 'details': <Object?>[]},
          },
        ]) {
          expect(
            () => spec.normalize(withTables(tables)),
            throwsA(isA<ParseFailure>()),
          );
        }
      });
    }

    test('the guide and the events have one shard per theme', () {
      expect(roguePack.normalize(rogueFixtureInput()).keys, ['']);
      expect(rogueFixtureGuides.keys, _themes);
      expect(rogueFixtureEvents.keys, _themes);
      expect(_themes.every(isValidPackShard), isTrue);
    });

    test('the packs survive their own encoding', () {
      void check<T>(PackSpec<T> spec) {
        for (final data in spec.normalize(rogueFixtureInput()).values) {
          final json = jsonEncode(spec.encode(data));
          final decoded = spec.decode(jsonDecode(json) as Map<String, Object?>);
          expect(jsonEncode(spec.encode(decoded)), json);
        }
      }

      check(roguePack);
      check(rogueGuidePack);
      check(rogueEventsPack);
    });

    test('a theme with nothing but its name does not break the packs', () {
      final input = _changed('rogue_4', (detail) => detail.clear());
      final guide = rogueGuidePack.normalize(input)['rogue_4']!;
      expect(guide.operations, isEmpty);
      expect(guide.relics, isEmpty);
      expect(rogueEventsPack.normalize(input)['rogue_4']!.events, isEmpty);

      // One the table only announces is left out.
      final table = rogueFixtureTable();
      (table['details']! as Map).remove('rogue_6');
      expect(
        [
          for (final topic
              in roguePack.normalize(rogueFixtureInput(table))['']!.topics)
            topic.id,
        ],
        ['rogue_5', 'rogue_4', 'rogue_3', 'rogue_2', 'rogue_1'],
      );
    });
  });

  group('the theme index', () {
    test('lists the newest theme first with its line', () {
      expect(
        [for (final topic in rogueFixtureIndex.topics) topic.id],
        _themes.reversed,
      );
      final topic = rogueFixtureIndex.topic('rogue_1')!;
      expect(topic.name, '팬텀 & 크림슨 솔리테어');
      expect(topic.line, contains('이 불길한 고성만이 유일한 선택지'));
      expect(topic.startAt, 1657782000);
      expect(rogueFixtureIndex.topic('rogue_9'), isNull);
    });

    test('counts what the guide lists', () {
      for (final topic in rogueFixtureIndex.topics) {
        final guide = rogueFixtureGuides[topic.id]!;
        expect(topic.counts.operations, guide.operations.length);
        expect(topic.counts.relics, guide.relics.length);
        expect(topic.counts.squads, guide.squads.length);
        expect(topic.counts.endings, guide.endings.length);
        expect(
          topic.counts.events,
          groupRogueEvents(rogueFixtureEvents[topic.id]!.events).length,
          reason: topic.id,
        );
      }
    });

    test('counts the versions of an encounter once', () {
      final titles = [for (final event in _events(4).events) event.title];
      expect(titles.where((title) => title == '건곤일척'), hasLength(2));
      expect(
        rogueFixtureIndex.topic('rogue_4')!.counts.events,
        titles.length - 1,
      );
    });
  });

  group('floors', () {
    test('a name is one floor, however many portals repeat it', () {
      final floors = _guide(1).floors;
      expect([for (final floor in floors) floor.number], [1, 2, 3, 4, 5, 6]);
      expect(floors.first.name, '안개의 기로');
      expect(floors.first.texts, hasLength(1));
      expect(floors.last.isHidden, isTrue);
      expect(floors.first.isHidden, isFalse);
    });

    test('a hidden place keeps each of its descriptions', () {
      final hidden = _guide(3).floors.last;
      expect(hidden.name, '숨겨진 비경');
      expect(hidden.number, isNull);
      expect(hidden.isHidden, isTrue);
      expect(hidden.texts.toSet(), hasLength(8));
    });

    test('a copy without a number joins its floor', () {
      // zone_4 and zone_4_1 have one name.
      expect(
        [
          for (final floor in _guide(6).floors)
            if (floor.name == '희생자의 부패') floor.number,
        ],
        [4],
      );
      // The hidden copy of the last floor does not hide the floor.
      final last = _guide(4).floors.firstWhere((floor) => floor.number == 8);
      expect(last.texts, hasLength(2));
      expect(last.isHidden, isFalse);
    });

    test('a floor names the node types its nodes can become', () {
      final guide = _guide(4);
      final types = guide.floors.first.nodeTypes;
      expect(types, isNotEmpty);
      for (final id in types) {
        expect(guide.nodeType(id), isNotNull, reason: id);
      }
      expect(_guide(1).floors.first.nodeTypes, isEmpty);
    });

    test('a node type the table has twice is listed once', () {
      final ids = [for (final type in _guide(4).nodeTypes) type.id];
      expect(ids, contains('STORY'));
      expect(ids, isNot(contains('STORY_HIDDEN')));
      expect(_guide(1).nodeType('BATTLE_ELITE')!.name, '긴급 작전');
    });
  });

  group('operations', () {
    test('an emergency operation is part of its normal one', () {
      final operation = _operation(1, 'ro1_n_2_2');
      expect(operation.group, RogueOperationGroup.floor);
      expect(operation.floor, 2);
      expect(operation.code, 'ISW-NO');
      expect(operation.hasEmergency, isTrue);
      expect(operation.layouts.single.emergencyId, 'ro1_e_2_2');
      expect(operation.emergencyText, startsWith('제한 조건:'));
      expect(_operation(1, 'ro1_e_2_2').id, 'ro1_n_2_2');
      expect(
        _guide(1).operations.map((operation) => operation.id),
        isNot(contains('ro1_e_2_2')),
      );
    });

    test('ids without a floor go to bosses, encounters or the rest', () {
      expect(_operation(1, 'ro1_b_1').group, RogueOperationGroup.boss);
      expect(_operation(1, 'ro1_ev_1').group, RogueOperationGroup.encounter);
      for (final (theme, id) in [
        (1, 'ro1_t_1'),
        (4, 'ro4_t_8'),
        (4, 'ro4_duel_1'),
        (5, 'ro5_sv_1'),
        (6, 'ro6_c_1'),
      ]) {
        final operation = _operation(theme, id);
        expect(operation.group, RogueOperationGroup.other, reason: id);
        expect(operation.floor, isNull);
      }
      expect(_operation(4, 'ro4_t_8').hasEmergency, isTrue);
    });

    test('a row without a name is left out', () {
      expect(_guide(4).operation('ro4_b_9'), isNull);
    });

    test('rows that differ in their level file only are one operation', () {
      final operation = _operation(5, 'ro5_sv_1');
      expect(
        [for (final layout in operation.layouts) layout.id],
        ['ro5_sv_1', 'ro5_sv_1_b', 'ro5_sv_1_dlc1'],
      );
      expect(_operation(5, 'ro5_sv_1_b').id, 'ro5_sv_1');
      expect(
        operation.layoutOf('ro5_sv_1_b')!.levelId,
        endsWith('level_rogue5_sv-1-b'),
      );
    });

    test('the level files a stage may load instead are its layouts', () {
      final layouts = _operation(5, 'ro5_n_4_1').layouts;
      expect(layouts, hasLength(3));
      expect({for (final layout in layouts) layout.levelId}, hasLength(3));
      expect({for (final layout in layouts) layout.id}, {'ro5_n_4_1'});
      expect({for (final layout in layouts) layout.emergencyId}, {'ro5_e_4_1'});
    });

    test('a collectible that swaps a boss is linked from both sides', () {
      final from = _operation(1, 'ro1_b_6').swaps.single;
      expect(from.operationId, 'ro1_b_7');
      expect(from.isReplacement, isTrue);
      expect(from.relicId, 'rogue_1_relic_m16');

      final to = _operation(1, 'ro1_b_7').swaps.single;
      expect(to.operationId, 'ro1_b_6');
      expect(to.isReplacement, isFalse);

      expect(
        _guide(1).relic('rogue_1_relic_m16')!.swaps,
        [('ro1_b_6', 'ro1_b_7')],
      );
    });

    test('a swap by a hidden rule names no item', () {
      final swaps = _operation(4, 'ro4_b_4').swaps;
      expect(
        [for (final swap in swaps) swap.operationId],
        unorderedEquals(['ro4_b_5', 'ro4_b_4_b']),
      );
      expect([for (final swap in swaps) swap.relicId], everyElement(isNull));
      expect(jsonEncode(_guide(4).toJson()), isNot(contains('(( 더미')));
      // Two rows of one operation are one target.
      expect(_operation(5, 'ro5_b_10').swaps, hasLength(1));
      // Theme 5 also has a swap of theme 4's operations.
      expect(jsonEncode(_guide(5).toJson()), isNot(contains('ro4_')));
    });
  });

  group('collectibles', () {
    test('carry the archive number, both texts, rarity and condition', () {
      final relic = _guide(1).relic('rogue_1_relic_m16')!;
      expect(relic.number, '208');
      expect(relic.name, '망가진 인형');
      expect(relic.effect, isNotEmpty);
      expect(relic.text, isNotEmpty);
      expect(relic.rarity, RogueRarity.superRare);
      expect(relic.unlock, '엔딩 클리어');
      expect(relic.isCursed, isFalse);
      expect(_guide(1).relic('rogue_1_relic_c01')!.isCursed, isTrue);
    });

    test('a condition the game hides is not shown as one', () {
      final input = _changed('rogue_1', (detail) {
        final items = detail['items']! as Map;
        (items['rogue_1_relic_m16'] as Map)['unlockCondDesc'] = '？？？';
      });
      expect(
        rogueGuidePack
            .normalize(input)['rogue_1']!
            .relic('rogue_1_relic_m16')!
            .unlock,
        isEmpty,
      );
    });

    test('break lines where the table escapes the break twice', () {
      final input = _changed('rogue_1', (detail) {
        final item = (detail['items']! as Map)['rogue_1_relic_m16']! as Map;
        item['usage'] = r'희망 +1\n<@ro1.get>희망</> +2';
      });
      final relic = rogueGuidePack
          .normalize(input)['rogue_1']!
          .relic('rogue_1_relic_m16')!;
      expect(relic.effect, '희망 +1\n<@ro1.get>희망</> +2');
    });

    test('stand in the order of their archive numbers', () {
      for (var theme = 1; theme <= 6; theme++) {
        final numbers = [
          for (final relic in _guide(theme).relics)
            if (int.tryParse(relic.number) case final number?) number,
        ];
        expect(numbers.length, greaterThan(1), reason: 'rogue_$theme');
        expect(numbers, [...numbers]..sort(), reason: 'rogue_$theme');
      }
    });

    test('the graded versions belong to one entry', () {
      final guide = _guide(3);
      final relic = guide.relic('rogue_3_relic_legacy_16')!;
      expect([for (final version in relic.grades) version.grade], [0, 3, 6, 9]);
      expect(
        {for (final version in relic.grades) version.effect},
        hasLength(4),
      );
      expect(guide.relic('rogue_3_relic_legacy_16_b'), same(relic));
      expect(
        guide.relics.where((relic) => relic.id.contains('legacy_16')),
        hasLength(1),
      );
    });

    test('link to the encounters with a choice that names them', () {
      expect(_guide(2).relic('rogue_2_relic_fight_40')!.events, ['ro2_4']);
      expect(_guide(2).relic('rogue_2_relic_curse_1')!.events, isEmpty);
      // Named in the text of the choice only.
      expect(
        _guide(6).relic('rogue_6_relic_cargo_13')!.events,
        ['ro6_surprise'],
      );
      expect(
        _guide(4).relic('rogue_4_relic_final_11')!.events,
        ['ro4_fin4', 'ro4_fin5'],
      );
    });
  });

  group('squads', () {
    test('an upgrade is a level of its squad', () {
      final squad = _guide(2).squads.last;
      expect(squad.name, '마음가짐 분대');
      expect(squad.levels, hasLength(4));
      expect(squad.levels.first.unlock, isNot(squad.levels.last.unlock));
      expect(_guide(1).squads.first.levels, hasLength(1));
    });

    test('a random squad lists what it can turn into', () {
      final squad =
          _guide(4).squads.firstWhere((squad) => squad.id == 'rogue_4_band_22');
      expect(squad.levels, hasLength(1));
      expect(squad.outcomes, hasLength(2));
      expect(squad.outcomes, isNot(contains(squad.levels.first.effect)));
    });
  });

  group('difficulties', () {
    test('a grade has its rule, score and starting resources', () {
      final guide = _guide(3);
      final normal = guide.modes.first;
      expect(normal.id, 'NORMAL');
      expect(normal.name, '자연에 도전');
      expect([for (final grade in normal.grades) grade.grade], [0, 2, 12]);
      expect(normal.grades[0].scorePercent, 60);
      expect(normal.grades[0].start, {
        RogueResource.hp: 8,
        RogueResource.hope: 6,
        RogueResource.gold: 6,
        RogueResource.squadCapacity: 6,
      });
      expect(normal.grades[1].start[RogueResource.hp], 4);
      expect(guide.resources[RogueResource.hp], '목표 HP');
      expect(guide.resources[RogueResource.gold], '오리지늄각뿔');
    });

    test('a rule an update reworded is given in its last wording', () {
      final rule = _guide(3).modes.first.grades.last.rule;
      expect(rule, contains('확률적으로 다른'));
    });

    test('a summary that only repeats the rule is dropped', () {
      // Grade 0 of theme 1 says the same twice.
      final grade = _guide(1).modes[1].grades.first;
      expect(grade.rule, '만만치 않은 고성의 위협');
      expect(grade.summary, isEmpty);
      expect(_guide(3).modes.first.grades.last.summary, contains('+10%'));
    });

    test('the monthly and challenge modes promise no start', () {
      for (final mode in _guide(1).modes.skip(2)) {
        expect(mode.grades.single.start, isEmpty, reason: mode.id);
        expect(mode.grades.single.scorePercent, 0);
      }
    });
  });

  group('endings', () {
    test('link to their last operations and list the story hints', () {
      final ending = _guide(2).endings.first;
      expect(ending.name, '소중한 일상');
      expect(ending.text, isNotEmpty);
      expect(ending.operations, ['ro2_b_4']);
      expect(ending.stories, hasLength(3));
      expect(ending.stories.first.name, '사거리');
      expect(ending.stories.first.unlock, isNotEmpty);
      expect(_operation(2, 'ro2_b_4').endings, ['ro2_ending_1']);
    });

    test('an ending without a named boss has no link', () {
      expect(_guide(6).endings.first.operations, isEmpty);
    });

    test('the placeholder of an ending set apart is not shown', () {
      final aside =
          _guide(3).endings.firstWhere((ending) => ending.id == 'ro3_ending_c');
      expect(aside.change, isEmpty);
      expect(_guide(1).endings[1].change, isNotEmpty);
    });
  });

  group('encounters', () {
    test('a choice has its effect, collectible and next scene', () {
      final event = _events(2).event('ro2_4')!;
      expect(event.title, '전통 기술');
      expect(event.text, isNotEmpty);
      expect(event.choices, hasLength(3));
      expect(event.choices.first.effect, isNotEmpty);
      expect(event.choices.first.relicIds, ['rogue_2_relic_fight_40']);
      expect(event.choices.first.next, [0]);
      expect(event.scenes, hasLength(3));
      expect(event.unlinkedScenes, isEmpty);
    });

    test('a choice has every collectible its effect names', () {
      List<List<String>> relicsOf(int theme, String id) => [
            for (final choice in _events(theme).event(id)!.choices)
              choice.relicIds,
          ];

      // The table gives none of these choices an item.
      expect(relicsOf(6, 'ro6_surprise'), [
        ['rogue_6_relic_cargo_13'],
        <String>[],
        <String>[],
      ]);
      expect(relicsOf(4, 'ro4_fin4'), [
        ['rogue_4_relic_final_8', 'rogue_4_relic_final_11'],
        <String>[],
        <String>[],
        ['rogue_4_relic_final_8'],
      ]);
    });

    test('a name inside a longer one is not a collectible', () {
      List<String> named(String effect) {
        final input = _changed('rogue_4', (detail) {
          final items = detail['items']! as Map;
          Map<String, Object?> item(String id, String type, String name) =>
              {'id': id, 'type': type, 'name': name};
          items['petal'] = item('petal', 'RELIC', 'Petal');
          items['white'] = item('white', 'FRAGMENT', 'White Petal');
          items['twin_1'] = item('twin_1', 'RELIC', 'Twin');
          items['twin_2'] = item('twin_2', 'RELIC', 'Twin');
          final choices = detail['choices']! as Map;
          (choices['choice_ro4_fin4_1'] as Map)['description'] = effect;
        });
        return rogueEventsPack
            .normalize(input)['rogue_4']!
            .event('ro4_fin4')!
            .choices
            .first
            .relicIds;
      }

      expect(named('Gain <@ro4.get>Petal</>'), ['petal']);
      // The space before the tag is missing in some English texts.
      expect(named('Have<@ro4.get>Petal</>: gain 2'), ['petal']);
      expect(named('Gain Petals'), isEmpty);
      expect(named('Gain White Petal'), isEmpty);
      expect(named('Gain White Petal and Petal'), ['petal']);
      // Which of the two it is, the text does not say.
      expect(named('Gain Twin'), isEmpty);
    });

    test('a graded version named in a text is its collectible', () {
      final graded = _guide(4).relics.firstWhere((r) => r.grades.isNotEmpty);
      final input = _changed('rogue_4', (detail) {
        final version = (detail['items']! as Map)[graded.grades.last.id] as Map;
        final choices = detail['choices']! as Map;
        (choices['choice_ro4_fin4_1'] as Map)['description'] = version['name'];
      });
      final event =
          rogueEventsPack.normalize(input)['rogue_4']!.event('ro4_fin4')!;
      expect(event.choices.first.relicIds, [graded.id]);
    });

    test('a scene no choice names is kept apart', () {
      final event = _events(1).event('3')!;
      expect([for (final choice in event.choices) ...choice.next], isEmpty);
      expect(event.unlinkedScenes, [0, 1]);
    });

    test('copies of an encounter are one, and a blank one is left out', () {
      // ro3_rest1 and ro3_rest2 are the same word for word.
      expect(
        [for (final event in _events(3).events) event.id],
        ['ro3_pick1', 'ro3_rest1', 'ro3_story1'],
      );
      expect(_events(4).event('ro4_end3'), isNull);
    });

    test('copies of a choice are one with every scene it leads to', () {
      final input = _changed('rogue_2', (detail) {
        final choices = detail['choices']! as Map;
        final copy = {
          ...choices['choice_ro2_4_1'] as Map,
          'id': 'choice_ro2_4_9',
          'nextSceneId': 'scene_ro2_4_2',
        };
        choices['choice_ro2_4_9'] = copy;
      });
      final event =
          rogueEventsPack.normalize(input)['rogue_2']!.event('ro2_4')!;
      expect(event.choices, hasLength(3));
      expect(event.choices.first.next, [0, 1]);
    });

    test('a choice belongs to the longest id it continues', () {
      final input = _changed('rogue_2', (detail) {
        final scenes = detail['choiceScenes']! as Map;
        scenes['scene_ro2_4_x_enter'] = {
          'id': 'scene_ro2_4_x_enter',
          'title': 'X',
          'description': 'x',
        };
        (detail['choices']! as Map)['choice_ro2_4_x_1'] = {
          'id': 'choice_ro2_4_x_1',
          'title': 'only x',
        };
      });
      final events = rogueEventsPack.normalize(input)['rogue_2']!;
      expect(events.event('ro2_4_x')!.choices.single.title, 'only x');
      expect(events.event('ro2_4')!.choices, hasLength(3));
    });

    test('the kind is a node type of the theme, or empty', () {
      expect(_events(1).event('rest')!.kind, 'REST');
      expect(_events(1).event('3')!.kind, 'INCIDENT');
      expect(_events(4).event('ro4_sala1')!.kind, 'DUEL');
      expect(_events(6).event('ro6_final1')!.kind, 'FINAL');
      expect(_events(1).event('startbuff')!.kind, isEmpty);
      for (final MapEntry(key: topicId, value: events)
          in rogueFixtureEvents.entries) {
        for (final event in events.events) {
          if (event.kind.isNotEmpty) {
            expect(
              rogueFixtureGuides[topicId]!.nodeType(event.kind),
              isNotNull,
              reason: '$topicId ${event.id}',
            );
          }
        }
      }
    });
  });

  group('pictures and growth', () {
    test('an encounter has the picture of its opening scene', () {
      expect(_events(6).event('ro6_final1')!.image, 'pic_rogue_6_32');
      expect(rogueSceneImage('40_i05.png'), '40_i05');
      expect(rogueSceneImage('40_i05'), '40_i05');
      expect(rogueSceneImage(''), '');
    });

    RogueGrowth? growth(int theme, int grade) => _guide(theme)
        .modes
        .firstWhere((mode) => mode.id == 'NORMAL')
        .grades
        .firstWhere((entry) => entry.grade == grade)
        .growth;

    test('growth per floor is what the text says, not the raw number', () {
      // `bossValue` is 16, 17 and 18 there.
      for (final (grade, atk, hp) in [
        (2, 2, 2),
        (12, 12, 12),
        (16, 20, 20),
        (17, 20, 25),
        (18, 20, 30),
      ]) {
        final found = growth(2, grade)!;
        expect(
          (found.atkPercent, found.hpPercent),
          (atk, hp),
          reason: 'grade $grade',
        );
      }
      // Only the first line is about growth.
      expect(growth(4, 12)!.hpPercent, 10);
    });

    test('there is none where the game says nothing', () {
      expect(growth(1, 12), isNull);
      expect(growth(2, 0), isNull);
      expect(growth(6, 2), isNull);
    });
  });

  group('a region ahead', () {
    final guide = rogueAheadFixture.guides['rogue_6']!;
    final events = rogueAheadFixture.events['rogue_6']!;

    String encoded(RogueGuide guide) => jsonEncode(guide.toJson());
    String encodedEvents(RogueEvents events) => jsonEncode(events.toJson());

    test('adds operations, collectibles, squads, endings and floors', () {
      List<String> added<T>(
        List<T> entries,
        String? Function(T) source,
        String Function(T) id,
      ) =>
          [
            for (final entry in entries)
              if (source(entry) != null) '${source(entry)} ${id(entry)}',
          ];
      expect(
        added(guide.operations, (o) => o.unreleasedSource, (o) => o.id),
        ['cn ro6_n_7_1', 'cn ro6_b_5_b', 'cn ro6_b_7'],
      );
      expect(
        added(guide.relics, (r) => r.unreleasedSource, (r) => r.name),
        ['cn 装饰性佯谬', 'cn 谒日之祈'],
      );
      expect(
        added(guide.squads, (s) => s.unreleasedSource, (s) => s.id),
        ['cn rogue_6_band_23'],
      );
      expect(
        added(guide.endings, (e) => e.unreleasedSource, (e) => e.name),
        ['cn 旧日重燃'],
      );
      expect(
        added(guide.floors, (f) => f.unreleasedSource, (f) => '${f.number}'),
        ['cn 7'],
      );
      final grades = guide.modes.first.grades;
      expect(added(grades, (g) => g.unreleasedSource, (g) => '${g.grade}'), [
        'cn 16',
      ]);
      // The new floor stands before the places without a number.
      expect([for (final floor in guide.floors) floor.number].take(7), [
        for (var number = 1; number <= 7; number++) number,
      ]);
    });

    test('an operation the region has gains the new level files', () {
      final operation = guide.operation('ro6_n_3_1_dlc1')!;
      expect(operation.id, 'ro6_n_3_1');
      expect(operation.unreleasedSource, isNull);
      expect(operation.name, _operation(6, 'ro6_n_3_1').name);
      expect(
        [for (final layout in operation.layouts) layout.unreleasedSource],
        [null, 'cn'],
      );
    });

    test('a squad the region has gains the new upgrade', () {
      // As CN's rogue_6_band_25 to 27 are, the third level of squads KR has.
      PackInput input() {
        final ahead = rogueFixtureTable(RegionCode.cn);
        final detail =
            ((ahead['details']! as Map)['rogue_6']! as Map).cast<String, Map>();
        final items = detail['items']!;
        items['rogue_6_band_25'] = {
          ...items['rogue_6_band_2']! as Map,
          'id': 'rogue_6_band_25',
          'usage': '不受实托邦·方针影响',
        };
        detail['bandRef']!['rogue_6_band_25'] = {
          'itemId': 'rogue_6_band_25',
          'bandLevel': 2,
          'normalBandId': 'rogue_6_band_1',
        };
        return rogueFixtureInput(rogueFixtureTable(), ahead);
      }

      final guide = rogueGuidePack.normalize(input())['rogue_6']!;
      RogueSquad squadOf(RogueGuide guide) =>
          guide.squads.firstWhere((squad) => squad.id == 'rogue_6_band_1');
      final squad = squadOf(guide);
      expect(squad.unreleasedSource, isNull);
      expect(
        [for (final level in squad.levels) (level.id, level.unreleasedSource)],
        [
          ('rogue_6_band_1', null),
          ('rogue_6_band_2', null),
          ('rogue_6_band_25', 'cn'),
        ],
      );
      expect(squad.levels.last.effect, '不受实托邦·方针影响');
      expect(encoded(guide.released()), encoded(_guide(6)));
      // It is no squad of its own.
      final topic = roguePack.normalize(input())['']!.topic('rogue_6')!;
      expect(topic.ahead['cn']!.squads, 1);
    });

    test('an ending the region has gains the new last operation', () {
      final ending =
          guide.endings.firstWhere((ending) => ending.id == 'ro6_ending_2');
      expect(ending.unreleasedSource, isNull);
      expect(ending.operations, ['ro6_b_5', 'ro6_b_5_b']);
      expect(guide.operation('ro6_b_5_b')!.endings, ['ro6_ending_2']);
    });

    test('an encounter gains choices and scenes after its own', () {
      final event = events.event('ro6_final1')!;
      final own = _events(6).event('ro6_final1')!;
      expect(event.title, own.title);
      expect(event.scenes.length, own.scenes.length + 1);
      expect(event.scenes.last.unreleasedSource, 'cn');
      final added = [
        for (final choice in event.choices)
          if (choice.unreleasedSource != null) choice,
      ];
      expect(
        [for (final choice in added) choice.title],
        ['说服同伴', '帮助倒下的探险家同伴'],
      );
      // One leads to a scene the region has, one to a new one.
      expect(event.scenes[added.first.next.single].unreleasedSource, isNull);
      expect(event.scenes[added.last.next.first].unreleasedSource, 'cn');
      expect(events.event('ro6_end4')!.unreleasedSource, 'cn');
    });

    test('without the additions everything is as the region has it', () {
      expect(encoded(guide.released()), encoded(_guide(6)));
      expect(encodedEvents(events.released()), encodedEvents(_events(6)));
      for (final theme in _themes.take(5)) {
        expect(
          encoded(rogueAheadFixture.guides[theme]!),
          encoded(rogueFixtureGuides[theme]!),
        );
      }
    });

    test('the index counts the additions apart, by the same rules', () {
      final topic = rogueAheadFixture.index.topic('rogue_6')!;
      final own = rogueFixtureIndex.topic('rogue_6')!;
      expect(topic.counts.toJson(), own.counts.toJson());
      final ahead = topic.ahead['cn']!;
      expect(
        ahead.operations + topic.counts.operations,
        guide.operations.length,
      );
      expect(ahead.relics + topic.counts.relics, guide.relics.length);
      expect(ahead.squads + topic.counts.squads, guide.squads.length);
      expect(ahead.endings + topic.counts.endings, guide.endings.length);
      expect(
        ahead.events + topic.counts.events,
        groupRogueEvents(events.events).length,
      );
      expect(rogueAheadFixture.index.topic('rogue_5')!.ahead, isEmpty);
    });

    test('a theme the region does not have is not added', () {
      final table = rogueFixtureTable();
      (table['details']! as Map).remove('rogue_6');
      final input = rogueFixtureInput(table, rogueFixtureTable(RegionCode.cn));
      expect(rogueGuidePack.normalize(input).keys, isNot(contains('rogue_6')));
      expect(roguePack.normalize(input)['']!.topic('rogue_6'), isNull);
    });
  });
}
