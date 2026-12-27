import 'dart:ui';

import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/packs/stories.dart';
import 'package:arknight_nexus/features/shared/chapter_label.dart';
import 'package:arknight_nexus/features/stories/stories_filter.dart';
import 'package:arknight_nexus/features/stories/stories_format.dart';
import 'package:arknight_nexus/features/stories/stories_state.dart';
import 'package:arknight_nexus/features/stories/story_source.dart';
import 'package:arknight_nexus/i18n/nexus_i18n.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fixtures/packs/stories/stories_fixture.dart';
import 'stories_test_support.dart';

void main() {
  final data = storiesFixtureData();

  group("the Doctor's name", () {
    String unnamed(String text, String word) =>
        storyWithDoctor(text, name: '', word: word);

    test('is the word of the region, said once', () {
      expect(unnamed('{@nickname} 박사님!', '박사'), '박사님!');
      expect(unnamed('Dr.{@nickname}, 여기야.', '박사'), '박사, 여기야.');
      expect(unnamed('{@nickname}博士，早。', '博士'), '博士，早。');
      expect(unnamed('ドクター{@nickname}、', 'ドクター'), 'ドクター、');
      expect(unnamed('Dr. {@nickname}?', 'Doctor'), 'Doctor?');
      expect(unnamed('I am {@nickname}.', 'Doctor'), 'I am Doctor.');
      expect(unnamed('박사님!', '박사'), '박사님!');
    });

    test('is the one that was set, with the title of the script', () {
      expect(
        storyWithDoctor('{@nickname} 박사님!', name: r'$1', word: '박사'),
        r'$1 박사님!',
      );
      expect(
        storyWithDoctor('Dr. {@nickname}?', name: 'Kim', word: 'Doctor'),
        'Dr. Kim?',
      );
    });
  });

  test('a color is used where it can be read', () {
    expect(storySpanColor(0xffffff), const Color(0xffffffff));
    expect(storySpanColor(0xf49800), const Color(0xfff49800));
    expect(storySpanColor(0x000000), isNull);
    expect(storySpanColor(0x000080), isNull);
    expect(storySpanColor(null), isNull);
  });

  test('a set is entered where it was left', () {
    final set = data.set('main_1')!;
    (String, StoryEntry) entry(StoryPlace? place) {
      final (episode, entry) = storyEntryOf(set, place)!;
      return (episode.id, entry);
    }

    const first = 'level_main_01-01_beg';
    expect(entry(null), (first, StoryEntry.start));
    // Not an episode of the set any more.
    expect(entry(const StoryPlace('x')), (first, StoryEntry.start));
    expect(
      entry(const StoryPlace(first, block: 4)),
      (first, StoryEntry.resume),
    );
    expect(
      entry(const StoryPlace(first, finished: true)),
      ('level_main_01-01_end', StoryEntry.next),
    );
    expect(
      entry(const StoryPlace('level_main_01-03_end', finished: true)),
      (first, StoryEntry.again),
    );
    expect(
      storyEntryOf(const StorySet(id: 'x', kind: StoryKind.main), null),
      isNull,
    );
  });

  test('episodes of one title are told apart by their part', () {
    List<String> titles(String id) => [
          for (final episode in data.set(id)!.episodes)
            storyEpisodeTitle(data.set(id)!, episode),
        ];
    expect(titles('story_rope_set_1'), ['꽃 향수 (1/2)', '꽃 향수 (2/2)']);
    // The tag tells these apart.
    expect(titles('main_1').take(2), ['1-1 절해고도', '1-1 절해고도']);
    expect(
      storyEpisodeTitle(
        data.set('main_1')!,
        const StoryEpisode(script: 'a/level_x'),
      ),
      'level_x',
    );
  });

  test('a speaker is an operator only when the name leaves no doubt', () {
    expect(storyTestOperators.named(' 아미야')?.id, 'char_002_amiya');
    expect(storyTestOperators.named('아미야?'), isNull);
    expect(storyTestOperators.named('쌍둥이'), isNull);
    expect(storyTestOperators.named('새 얼굴'), isNull);
  });

  test('a script of a region ahead names the operators from there', () {
    expect(storyTestOperators.named('阿米娅', source: 'cn')?.id, 'char_4');
    expect(storyTestOperators.named('阿米娅'), isNull);
    expect(storyTestOperators.named('阿米娅', source: 'en'), isNull);
    // KR's name of an operator is not in a script of CN.
    expect(storyTestOperators.named('로프', source: 'cn'), isNull);
  });

  test('a set of a region ahead has the date and the words of that region', () {
    const i18n = NexusI18n(RegionCode.kr);
    final ahead = storiesAheadFixtureData().set('act52side')!;
    expect(storySetLabel(i18n, ahead, storyTestOperators), startsWith('CN '));
    expect(storyDoctorWord(i18n, 'cn'), '博士');
    expect(storyDoctorWord(i18n, 'en'), 'Doctor');
    expect(storyDoctorWord(i18n, null), '박사');
    expect(storyTextRegion('cn', RegionCode.kr), RegionCode.cn);
    expect(storyTextRegion(null, RegionCode.kr), RegionCode.kr);
  });

  group('the search', () {
    Map<String, List<String>> search(String query) => {
          for (final (:set, :episodes) in searchStories(
            data.sets,
            query,
            storyTestOperators,
            chapterNames: (chapter) =>
                chapterNames(const NexusI18n(RegionCode.kr), chapter),
          ))
            set.id: [for (final episode in episodes) episode.id],
        };

    test('finds sets by name, chapter and operator', () {
      expect(search('자비의'), {'main_14': isEmpty});
      expect(search('episode 07'), {'main_7': isEmpty});
      expect(search('에피소드 7'), {'main_7': isEmpty});
      expect(search('로프'), {'story_rope_set_1': isEmpty});
      expect(search(' '), isEmpty);
      expect(search('없는 말'), isEmpty);
    });

    test('finds episodes by the start of the code and by name', () {
      expect(search('1-1'), {
        'main_1': ['level_main_01-01_beg', 'level_main_01-01_end'],
      });
      expect(search('빙원'), {
        'main_6': ['level_main_06-11_beg', 'level_main_06-12_end'],
      });
      expect(search('cb-9'), {
        'act5d0': ['level_act5d0_09_beg', 'level_act5d0_09_end'],
      });
    });
  });

  test('the stories of operators are listed by the operators\' names', () {
    expect(
      [
        for (final set
            in storySetsOf(data, StoryKind.record, storyTestOperators))
          set.id,
      ],
      // The snapshot does not have Dobermann.
      ['story_rope_set_1', 'story_doberm_set_1'],
    );
  });
}
