import 'dart:convert';

import 'package:arknight_nexus/core/errors/app_failure.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/packs/pack_spec.dart';
import 'package:arknight_nexus/domain/packs/stories.dart';
import 'package:arknight_nexus/services/normalizers/packs/stories_pack.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fixtures/packs/stories/stories_fixture.dart';

void main() {
  late StoriesData data;

  setUpAll(() {
    data = storiesFixtureData();
  });

  group('the stories spec', () {
    test('is enabled and reads the regions ahead as well', () {
      expect(storiesPack.id, 'stories');
      expect(storiesPack.enabled, isTrue);
      expect(
        storiesPack.sourceRegions(RegionCode.tw),
        [RegionCode.en, RegionCode.cn],
      );
      expect(storiesPack.sourceRegions(RegionCode.cn), isEmpty);
    });

    test('gives one unsharded pack that survives its own encoding', () {
      final shards = storiesPack.normalize(storiesFixtureInput());
      expect(shards.keys, ['']);

      final json = jsonEncode(storiesPack.encode(shards['']!));
      final decoded =
          storiesPack.decode(jsonDecode(json) as Map<String, Object?>);
      expect(jsonEncode(storiesPack.encode(decoded)), json);
    });

    test('fails without episodes', () {
      final tables = storiesFixtureTables();
      tables['story_review_table.json'] = const {};
      expect(
        () => storiesPack.normalize(storiesFixtureInput(tables)),
        throwsA(isA<ParseFailure>()),
      );
    });

    test('keeps the archive when the other tables say nothing', () {
      final tables = storiesFixtureTables();
      tables['stage_table.json'] = const {'storylines': <Object?>[]};
      tables['handbook_info_table.json'] = const {};
      final data = storiesPack.normalize(storiesFixtureInput(tables))['']!;

      expect(data.sets, hasLength(12));
      expect(data.storylines, isEmpty);
      expect(data.set('act9d0')!.description, isEmpty);
      expect(data.set('story_rope_set_1')!.operatorId, isNull);
    });
  });

  group('the sets', () {
    test('are chapters by number, then events and collections, newest first',
        () {
      expect([
        for (final set in data.sets) (set.id, set.kind),
      ], [
        ('main_1', StoryKind.main),
        ('main_6', StoryKind.main),
        ('main_7', StoryKind.main),
        ('main_14', StoryKind.main),
        ('main_15', StoryKind.main),
        ('act9d0', StoryKind.event),
        ('act5d0', StoryKind.event),
        ('1stact', StoryKind.event),
        ('act13mini', StoryKind.mini),
        ('act8mini', StoryKind.mini),
        ('story_rope_set_1', StoryKind.record),
        ('story_doberm_set_1', StoryKind.record),
      ]);
    });

    test('have a chapter number, a start or an operator, by their kind', () {
      final chapter = data.set('main_14')!;
      expect(chapter.name, '자비의 등대');
      expect(chapter.chapter, 14);
      expect(chapter.startTime, isNull);

      final event = data.set('1stact')!;
      expect(event.chapter, isNull);
      expect(event.startTime, 1580886000);

      final record = data.set('story_rope_set_1')!;
      expect(record.operatorId, 'char_236_rope');
      expect(record.startTime, isNull);
      expect(record.episodes, hasLength(2));
    });

    test('have the game\'s text and words of the storyline page', () {
      final set = data.set('act9d0')!;
      expect(set.description, contains('W와 동료들의 이야기다.'));
      expect(set.tags, ['비기너', '특수 장치']);
      expect(set.galleryId, 'setId_ssLine_act9d0');
      // A collection has the text elsewhere in the table.
      expect(data.set('act8mini')!.description, startsWith('과거에서 온 자,'));
      // On no storyline.
      final other = data.set('act13mini')!;
      expect(other.description, isEmpty);
      expect(other.galleryId, isNull);
    });
  });

  group('the episodes', () {
    test('are in the order their stages unlock, whatever `storySort` says', () {
      // CB-ST2 opens after CB-8 and leads to CB-9.
      expect(
        [for (final e in data.set('act5d0')!.episodes) e.id],
        [
          'level_act5d0_08_end',
          'level_act5d0_st02',
          'level_act5d0_09_beg',
          'level_act5d0_09_end',
          'level_act5d0_10_beg',
        ],
      );
      expect(
        [for (final e in data.set('main_6')!.episodes) e.code],
        ['6-11', '6-12', '6-13', '6-14'],
      );
    });

    test('have a code, the game\'s word for the time and a stage', () {
      final episode = data.set('main_1')!.episodes.first;
      expect(episode.id, 'level_main_01-01_beg');
      expect(episode.script, 'obt/main/level_main_01-01_beg');
      expect(episode.code, '1-1');
      expect(episode.name, '절해고도');
      expect(episode.tag, '작전 전');
      expect(episode.stageId, 'main_01-01');
      expect(
        data.episodesAt('main_01-01').map((at) => (at.$1.id, at.$2.id)),
        [
          ('main_1', 'level_main_01-01_beg'),
          ('main_1', 'level_main_01-01_end'),
        ],
      );
      expect(data.episodesAt('none'), isEmpty);
      expect(episode.info, 'info/obt/main/level_main_01-01_beg');
    });

    test('can lack a synopsis, a code and a stage', () {
      final set = data.set('main_14')!;
      expect(set.episodes[set.indexOf('level_main_14-20_beg')].info, isEmpty);
      expect(set.indexOf('level_main_01-01_beg'), -1);
      final record = data.set('story_doberm_set_1')!.episodes.single;
      expect(record.code, isEmpty);
      expect(record.stageId, isNull);
    });
  });

  group('what a region ahead has', () {
    late StoriesData ahead;

    setUpAll(() {
      ahead = storiesAheadFixtureData();
    });

    test('comes after the region\'s own, of the nearest region first', () {
      expect(
        [
          for (final set in ahead.ahead)
            (set.id, set.unreleasedSource, set.name),
        ],
        [
          ('act21mini', 'en', 'Bolívar Diagnosed'),
          // The next to come first, whatever the table's order.
          ('act53side', 'cn', '直到大地变成一颗酸橙'),
          ('act52side', 'cn', '昨日海'),
          ('story_nights_set_2', 'cn', '女巫夜话'),
        ],
      );
      expect(
        ahead.sets.take(12).map((set) => set.id),
        data.sets.map((set) => set.id),
      );
      // A set the region has keeps its own words.
      expect(ahead.set('act9d0')!.name, data.set('act9d0')!.name);
      expect(ahead.set('act9d0')!.unreleasedSource, isNull);
    });

    test('has the words, dates and operators of that region', () {
      final event = ahead.set('act52side')!;
      expect(event.kind, StoryKind.event);
      expect(event.startTime, 1791500400);
      expect(event.tags, ['特殊地形', '特殊装置']);
      expect(event.galleryId, 'setId_ssLine_act52side');
      expect(event.episodes.map((episode) => (episode.code, episode.tag)), [
        ('YW-ST-1', '幕间'),
        ('YW-1', '行动前'),
        ('YW-1', '行动后'),
      ]);
      expect(event.episodes[1].stageId, 'act52side_01');
      expect(ahead.set('story_nights_set_2')!.operatorId, 'char_141_nights');
      // Both have it; EN is nearer.
      expect(ahead.set('act21mini')!.episodes, hasLength(2));
    });

    test('is in no count of a kind', () {
      expect(ahead.ofKind(StoryKind.event), hasLength(3));
      expect(ahead.ofKind(StoryKind.record), hasLength(2));
    });

    test('stands on the storylines the region has', () {
      List<String> steps(StoriesData data, String id) => [
            for (final line in data.storylines)
              if (line.id == id)
                for (final step in line.steps) step.setId,
          ];
      expect(steps(ahead, 'ssLine_8'), ['1stact', 'act52side']);
      expect(steps(ahead, 'ssLine_12'), ['act5d0', 'act21mini']);
      expect(ahead.storylines.map((line) => line.id), [
        for (final line in data.storylines) line.id,
      ]);
      expect(ahead.placeOf('act53side'), isNull);

      final own = ahead.placeOf('1stact')!;
      final theirs = ahead.placeOf('act52side')!;
      expect(ahead.countOn(own.line), 1);
      expect(ahead.numberOf(own), 1);
      expect(ahead.numberOf(theirs), isNull);
    });

    test('can be left out', () {
      expect(jsonEncode(ahead.released), jsonEncode(data));
      expect(identical(data.released, data), isTrue);
    });

    test('does no harm when its tables are not there', () {
      final input = storiesFixtureInput();
      final broken = PackInput(
        region: input.region,
        version: input.version,
        tables: input.tables,
        sources: {
          RegionCode.cn: PackSource(version: input.version, tables: const {}),
        },
      );
      expect(
        jsonEncode(storiesPack.normalize(broken)['']),
        jsonEncode(data),
      );
    });
  });

  test('entries are inserted behind the ones they follow', () {
    List<String> merged(List<String> own, List<String> theirs) => insertAhead(
          own,
          theirs,
          idOf: (id) => id,
          isAhead: (id) => id.startsWith('+'),
        );
    expect(merged(['a', 'b'], ['a', '+1', '+2', 'b', '+3']), [
      'a',
      '+1',
      '+2',
      'b',
      '+3',
    ]);
    // Another order, and one the region does not have.
    expect(merged(['b', 'a'], ['a', '+1', 'x', '+2', 'b']), [
      'b',
      'a',
      '+1',
      '+2',
    ]);
    expect(merged(['a'], ['+1', 'a']), ['+1', 'a']);
    expect(merged(const [], ['+1']), ['+1']);
  });

  group('the storylines', () {
    test('are in the game\'s order, with the act before its first set', () {
      expect(
        [for (final line in data.storylines) (line.name, line.independent)],
        [
          ('내일을 위하여', false),
          ('방주', false),
          ('깊은 바닷속으로', false),
          ('테라 기담', true),
        ],
      );
      expect(
        [
          for (final step in data.storylines.first.steps)
            (step.setId, step.act),
        ],
        [
          ('main_1', 'HOUR OF AN AWAKENING'),
          ('main_6', 'SHATTER OF A VISION'),
          ('main_7', ''),
          // The table names only an event for it; its pictures say which.
          ('main_15', 'NEXUS POINT OF FUTURE'),
        ],
      );
    });

    test('point to what to read before and after', () {
      final main = data.storylines.first.steps;
      expect(main[2].before, ['act9d0']);
      expect(main[1].before, isEmpty);

      // Without the set the archive lacks.
      final side = data.storylines[1].steps;
      expect([for (final step in side) step.setId], ['act9d0', 'act8mini']);
      expect(side.first.after, ['main_7']);
      expect(side.last.after, isEmpty);
    });

    test('are found by set', () {
      final place = data.placeOf('act8mini')!;
      expect(place.line.id, 'ssLine_1');
      expect(place.index, 1);
      expect(data.placeOf('act13mini'), isNull);
    });
  });
}
