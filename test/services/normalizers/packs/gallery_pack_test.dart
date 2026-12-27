import 'dart:convert';

import 'package:arknight_nexus/core/errors/app_failure.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/packs/gallery.dart';
import 'package:arknight_nexus/services/normalizers/packs/gallery_pack.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fixtures/packs/gallery/gallery_fixture.dart';

GalleryData _normalize(Map<String, Map<String, Object?>> tables) =>
    galleryPack.normalize(galleryInput(tables))['']!;

/// Tables of one illustration, changed by a test.
Map<String, Map<String, Object?>> _tables({
  Map<String, Object?> display = const {},
  Map<String, Object?> cgs = const {},
  Map<String, Object?> storylines = const {},
}) =>
    {
      'stage_table.json': {
        'cgGalleryGroups': {
          'set_a': {
            'storySetId': 'set_a',
            'storylineId': 'line',
            'displays': ['a_1'],
          },
        },
        'cgGalleryDisplays': {
          'a_1': {
            'displayId': 'a_1',
            'cgList': ['one'],
            'displayName': 'Title',
            'displayDesc': 'Caption',
            'relatedStoryId': 'obt/Main/level_a',
            ...display,
          },
        },
        'cgGalleryCgs': cgs,
        'storylines': storylines,
      },
      'story_review_table.json': {
        'main_3': {
          'id': 'main_3',
          'name': ' Second Wind ',
          'infoUnlockDatas': [
            {
              'storyTxt': 'obt/main/level_a',
              'storyCode': null,
              'storyName': 'Episode',
              'avgTag': 'Before',
            },
          ],
        },
      },
    };

void main() {
  test('stories stand under their storylines, both in the game\'s order', () {
    final data = galleryFixtureData();

    expect(
      {
        for (final line in data.lines)
          line.name: [for (final group in line.groups) group.name],
      },
      {
        '내일을 위하여': ['암흑 시대·상', '암흑 시대·하', '자비의 등대', '해리성 결합'],
        // The table lists the later of the two first.
        '방주': ['흑야의 회고록', '바벨'],
        '여름의 리듬': ['도솔레스 홀리데이'],
        '테라 기담': ['밀림의 화근'],
      },
    );
    expect(data.lines.first.id, 'mainLine');
  });

  test('a chapter has its number and an event has none', () {
    final data = galleryFixtureData();

    expect(data.group('setId_mainline_0_1')!.setId, 'main_0');
    expect(data.group('setId_mainline_0_1')!.chapter, 0);
    // The story sets call this chapter `act2mainss`; its episodes know better.
    expect(data.group('setId_mainline_3_1')!.setId, 'main_15');
    expect(data.group('setId_mainline_3_1')!.chapter, 15);
    expect(data.group('setId_ssLine_act9d0')!.setId, 'act9d0');
    expect(data.group('setId_ssLine_act9d0')!.chapter, isNull);
    expect(data.group('setId_ssLine_act99d0'), isNull);
  });

  test('an illustration has its title, caption, pictures and episode', () {
    final group = galleryFixtureData().group('setId_mainline_0_1')!;

    expect(group.illustrations, hasLength(7));
    expect(group.pictureCount, 8);
    final first = group.illustrations.first;
    expect(first.title, '배회');
    expect(first.caption, '그 이름만 기억하고 있다면 충분하겠지. 그녀에겐, 네가 필요해.');
    expect(first.pictures, ['bg_0_babel']);
    expect(first.episode, isNull);
    expect(group.illustrations[1].pictures, ['avg_0_2', 'avg_0_1']);

    final episode = group.illustrations[4].episode!;
    expect(episode.id, 'level_main_00-01_beg');
    expect(episode.code, '0-1');
    expect(episode.name, '붕괴');
    expect(episode.tag, '작전 전');
  });

  test('a picture put together from parts is one, its parts in order', () {
    final data = galleryFixtureData();

    final upright = data.group('setId_mainline_2_6')!.illustrations.last;
    expect(upright.pictures, ['50_g21_1', '50_g21_2']);
    expect(upright.pages.single.parts, ['50_g21_1', '50_g21_2']);
    expect(upright.pages.single.vertical, isTrue);
    // Named after an image of its middle, which adds nothing.
    final wide = data.group('setId_mainline_3_1')!.illustrations.last;
    expect(wide.pictures, ['60_i11_1L', '60_i11_1R']);
    expect(wide.pages.single.parts, ['60_i11_1L', '60_i11_1R']);
    expect(wide.pages.single.vertical, isFalse);
  });

  test('pictures of parts stand among others, each once', () {
    Map<String, Object?> composed(String type, List<String> parts) => {
          'compositeType': type,
          'compositeList': [
            for (final part in parts) {'cgId': part, 'width': 1, 'height': 1},
          ],
        };
    final illustration = _normalize(
      _tables(
        display: {
          'cgList': ['one', 'b2', 'b1', 'one', 'c1', '', 'two'],
        },
        cgs: {
          'one': {'compositeType': 'NONE', 'compositeList': null},
          'b2': composed('VERTICAL', ['b1', 'b2']),
          'c1': composed('HORIZONTAL', ['c1', 'c2', 'c3']),
        },
      ),
    ).lines.single.groups.single.illustrations.single;

    expect(
      illustration.pictures,
      ['one', 'b1', 'b2', 'c1', 'c2', 'c3', 'two'],
    );
    expect(
      [for (final page in illustration.pages) (page.parts, page.vertical)]
          .toString(),
      '[([one], false), ([b1, b2], true), ([c1, c2, c3], false), '
      '([two], false)]',
    );
  });

  test('a pack without joined pictures is still read', () {
    final json = {
      'lines': [
        {
          'id': '',
          'name': '',
          'groups': [
            {
              'id': 'a',
              'name': 'A',
              'items': [
                {
                  'id': '1',
                  'title': 'T',
                  'pics': ['x', 'y'],
                },
              ],
            },
          ],
        },
      ],
    };
    final group = galleryPack.decode(json).group('a')!;
    expect(group.illustrations.single.pages, hasLength(2));
    expect(group.unreleasedSource, isNull);
  });

  group('the stories of a region ahead', () {
    test('stand on their storyline, or with those on none', () {
      final data = galleryAheadFixtureData();
      final summer = data.lines.singleWhere((line) => line.id == 'ssLine_11');
      expect(
        [
          for (final group in summer.groups)
            (group.id, group.name, group.unreleasedSource),
        ],
        [
          ('setId_ssLine_act12side', '도솔레스 홀리데이', null),
          ('setId_ssLine_act53side', '直到大地变成一颗酸橙', 'cn'),
        ],
      );
      expect(data.lines.last.id, '');
      expect(
        data.lines.last.groups.single.id,
        'setId_ssLine_act52side',
      );

      final group = data.group('setId_ssLine_act53side')!;
      expect(group.setId, 'act53side');
      expect(group.illustrations, hasLength(3));
      expect(group.illustrations.first.title, '纷飞的心意');
      expect(group.illustrations.first.episode!.id, 'level_act53side_st01');
    });

    test('can be left out', () {
      final own = galleryFixtureData();
      expect(
        jsonEncode(galleryAheadFixtureData().released),
        jsonEncode(own),
      );
      expect(identical(own.released, own), isTrue);
    });

    test('are looked for in every region ahead', () {
      expect(
        galleryPack.sourceRegions(RegionCode.tw),
        [RegionCode.en, RegionCode.cn],
      );
      expect(galleryPack.sourceRegions(RegionCode.cn), isEmpty);
      // Without tables of one, the pack has the region's own.
      final data = galleryPack.normalize(
        galleryInput(
          galleryFixtureTables(RegionCode.kr),
          ahead: {RegionCode.cn: const {}},
        ),
      )['']!;
      expect(jsonEncode(data), jsonEncode(galleryFixtureData()));
    });
  });

  test('texts have real line breaks and no markup', () {
    final english = galleryFixtureData(RegionCode.en)
        .lines
        .expand((line) => line.groups)
        .expand((group) => group.illustrations)
        .map((illustration) => illustration.caption);
    expect(english.join(), contains('flank of the Gloriana.'));
    final chinese = galleryFixtureData(RegionCode.cn)
        .lines
        .single
        .groups
        .single
        .illustrations
        .single
        .caption;
    expect(chinese.split('\n'), hasLength(4));
    expect(chinese, isNot(contains('\r')));
  });

  test('the encoding gives the same data back', () {
    final data = _normalize(galleryFixtureTables(RegionCode.kr));
    final json = jsonEncode(galleryPack.encode(data));
    final decoded =
        galleryPack.decode(jsonDecode(json) as Map<String, Object?>);

    expect(jsonEncode(galleryPack.encode(decoded)), json);
  });

  test('odd entries are left out or shown with what there is', () {
    final plain = _normalize(_tables()).lines.single;
    expect(plain.id, '');
    expect(plain.groups.single.name, 'Second Wind');
    expect(plain.groups.single.chapter, 3);
    // The script is looked up whatever its case, and has no code.
    expect(plain.groups.single.illustrations.single.episode!.id, 'level_a');
    expect(plain.groups.single.illustrations.single.episode!.code, '');

    final unknown = _normalize(
      _tables(
        display: {'relatedStoryId': 'obt/main/other'},
        storylines: {
          'line': {'storylineId': 'line', 'storylineName': 'Line'},
        },
      ),
    ).lines.single;
    expect(unknown.name, 'Line');
    expect(unknown.groups.single.name, 'set_a');
    expect(unknown.groups.single.setId, isNull);
    expect(unknown.groups.single.illustrations.single.episode, isNull);

    expect(
      _normalize(_tables(display: {'cgList': <Object?>[]})).lines,
      isEmpty,
    );
  });

  test('without its tables the pack is not built', () {
    for (final table in galleryPack.tables) {
      final tables = _tables()..remove(table);
      expect(() => _normalize(tables), throwsA(isA<ParseFailure>()));
    }
    expect(
      () => _normalize({..._tables(), 'stage_table.json': {}}),
      throwsA(isA<ParseFailure>()),
    );
  });
}
