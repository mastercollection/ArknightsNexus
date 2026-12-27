import 'dart:convert';

import 'package:arknight_nexus/core/errors/app_failure.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/packs/pack_spec.dart';
import 'package:arknight_nexus/domain/packs/story_cast.dart';
import 'package:arknight_nexus/services/normalizers/packs/story_cast/story_speakers.dart';
import 'package:arknight_nexus/services/normalizers/packs/story_cast_pack.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fixtures/packs/story_cast/story_cast_fixture.dart';

void main() {
  group('the speakers of a script', () {
    test('are read from both commands, in any case and either quote', () {
      expect(
        storySpeakers('''
[HEADER(key="title_test", is_skippable=true)]
[charslot(slot = "m", name = "avg_248_mgllan_1#1")]
[name="마젤란"]후우……\r
  [Name='마젤란']나무껍질?
[ NAME = "산탈라" , delay=0.1]응?
[multiline(name="산탈라")]저,
[multiline(name="산탈라",end=true)]저도……
[Multiline(delay=0.02, name='산탈라')]아야,
[multiline(end=true)]누구?
//[name="마젤란"]쓰지 않는 줄
지나가던 [name="나그네"] 한 명
\uFEFF[name="산탈라"]끝.
'''),
        {'마젤란': 2, '산탈라': 5},
      );
    });

    test('are nobody without a name, or with question marks or dots for one',
        () {
      expect(
        storySpeakers('''
[name=""]…
[name="  "]…
[name="???"]…
[name="??? "]…
[name="？？？"]…
[name="? ？"]…
[multiline(name="？？？")]…
[name="……"]…
[name=". . ."]…
[name="Talulah?"]…
'''),
        {'Talulah?': 1},
      );
      expect(storySpeakers(''), isEmpty);
    });

    test('lose the tags and the blanks around their names', () {
      expect(
        storySpeakers('[name=" <i>Tech Review</i> Reporter "]Doctor!'),
        {'Tech Review Reporter': 1},
      );
    });

    test('are one with a no-break space or a space in the name', () {
      expect(
        storySpeakers('[name="외근 오퍼레이터"]…\n[name="외근\u00A0 오퍼레이터"]…'),
        {'외근 오퍼레이터': 2},
      );
    });
  });

  StoryCastData cast(PackInput input) {
    final shards = storyCastPack.normalize(input);
    expect(shards.keys, ['']);
    return storyCastPack.decode(
      jsonDecode(jsonEncode(storyCastPack.encode(shards['']!)))
          as Map<String, Object?>,
    );
  }

  group('the pack', () {
    test('counts the lines of every speaker, most first', () {
      final data = cast(storyCastInput(RegionCode.kr));

      // With the same number of lines, in the order they first speak.
      expect(
        data.names,
        ['메커니스트', '마젤란', '기계장치', '클로저', 'Mon3tr', '산탈라'],
      );
      expect(data.sets, {
        'act17side': {
          'level_act17side_03_end': [4, 1],
        },
        'act19side': {
          'level_act19side_01_beg': [0, 3],
        },
        'act15mini': {
          'level_act15mini_st01': [1, 3, 2, 3, 5, 1],
        },
        'story_weedy_set_1': {
          'story_weedy_1_1': [3, 3],
        },
      });
    });

    test('knows an operator by exactly its name', () {
      final data = cast(storyCastInput(RegionCode.kr));

      // Not the reserve operator, the summon or the device of the same name.
      // The 기계장치 has no operator.
      expect(
        {
          for (final MapEntry(key: index, value: id) in data.operators.entries)
            data.names[index]: id,
        },
        {
          '메커니스트': 'char_4230_mcnist',
          '마젤란': 'char_248_mgllan',
          '클로저': 'char_4228_closur',
          'Mon3tr': 'char_4179_monstr',
          '산탈라': 'char_341_sntlla',
        },
      );
      expect(data.ofOperator('char_248_mgllan').single.setId, 'act15mini');
    });

    test('leaves out the full-width unknown voice too', () {
      final data = cast(storyCastInput(RegionCode.cn));

      expect(data.names, ['麦哲伦', '装置', '寒檀']);
      expect(
        [
          for (final speaker in data.ofSet('act15mini'))
            (speaker.operatorId, speaker.lines),
        ],
        [('char_248_mgllan', 3), (null, 3), ('char_341_sntlla', 1)],
      );
    });

    test('gives several spellings of a name the one with most lines', () {
      final data = cast(
        storyCastInput(
          RegionCode.kr,
          scripts: const MemoryScripts({
            // Full width and plain, across sets.
            'activities/act17side/level_act17side_03_end': '''
[name="크루스？"]…
[name="FROST"]…
''',
            'activities/act19side/level_act19side_01_beg': '''
[name="크루스?"]…
[name="크루스?"]…
[name="Frost"]…
''',
            // Capitals, within one.
            'activities/act15mini/level_act15mini_st01': '''
[name="Man in a Suit"]…
[name="Man In a Suit"]…
[name="Man In a Suit"]…
''',
          }),
        ),
      );
      expect(data.names, ['크루스?', 'Man In a Suit', 'FROST', 'Frost']);
      expect(data.sets['act17side']!.values.single, [0, 1, 2, 1]);
      expect(data.sets['act19side']!.values.single, [0, 2, 3, 1]);
      expect(data.sets['act15mini']!.values.single, [1, 3]);
    });

    test('fails without scripts, so that the published copy stays', () {
      final input = storyCastInput(RegionCode.kr);
      expect(
        () => storyCastPack.normalize(
          PackInput(
            region: input.region,
            version: input.version,
            tables: input.tables,
          ),
        ),
        throwsA(isA<ParseFailure>()),
      );
      expect(
        () => storyCastPack.normalize(
          storyCastInput(RegionCode.kr, scripts: const MemoryScripts()),
        ),
        throwsA(isA<ParseFailure>()),
      );
    });

    test('gives a name two operators have to neither', () {
      final input = storyCastInput(
        RegionCode.kr,
        scripts: const MemoryScripts({
          'activities/act15mini/level_act15mini_st01': '[name="쌍둥이"]…',
        }),
      );
      final data = cast(
        PackInput(
          region: input.region,
          version: input.version,
          scripts: input.scripts,
          tables: {
            ...input.tables,
            'character_table.json': {
              for (final id in ['char_1', 'char_2', 'char_3'])
                id: {
                  'name': '쌍둥이',
                  'isNotObtainable': false,
                  'profession': 'MEDIC',
                  'rarity': 'TIER_4',
                },
            },
          },
        ),
      );
      expect(data.names, ['쌍둥이']);
      expect(data.operators, isEmpty);
    });
  });
}
