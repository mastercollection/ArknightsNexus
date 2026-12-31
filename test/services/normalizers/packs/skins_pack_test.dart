import 'dart:convert';

import 'package:arknight_nexus/core/errors/app_failure.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/packs/pack_spec.dart';
import 'package:arknight_nexus/domain/packs/skins.dart';
import 'package:arknight_nexus/services/normalizers/packs/skins_pack.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fixtures/packs/skins/skins_fixture.dart';

const _day = 24 * 60 * 60;

Map<String, Object?> _skin(
  String id, {
  required int getTime,
  String obtain = 'Store',
  String charId = 'char_1_a',
  String content = '',
  String usage = '',
}) =>
    {
      'skinId': id,
      'charId': charId,
      'avatarId': id.replaceFirst('@', '_'),
      'portraitId': id.replaceFirst('@', '_'),
      'displaySkin': {
        'skinName': id,
        'skinGroupId': 'g',
        'skinGroupName': 'Group',
        'drawerList': ['Someone'],
        'obtainApproach': obtain,
        'getTime': getTime,
        'content': content,
        'usage': usage,
      },
    };

Map<String, Object?> _sale(String skinId, int start, int end, {String? id}) => {
      'cmd': 'SKINSHOP',
      'skinId': skinId,
      'param1': id ?? 'SS_$skinId',
      'startTime': start,
      'endTime': end,
    };

Map<String, Map<String, Object?>> _tables(
  List<Map<String, Object?>> skins, {
  List<Map<String, Object?>> sales = const [],
}) =>
    {
      'skin_table.json': {
        'charSkins': {
          for (final skin in skins) skin['skinId']! as String: skin,
        },
        'brandList': <String, Object?>{},
      },
      'shop_client_table.json': {
        'carousels': [
          {'items': sales},
        ],
      },
      'char_patch_table.json': <String, Object?>{},
    };

SkinsData _normalize(
  Map<String, Map<String, Object?>> tables, [
  Map<RegionCode, Map<String, Map<String, Object?>>> sources = const {},
]) {
  return skinsPack.normalize(
    PackInput(
      region: RegionCode.kr,
      version: skinsFixtureVersion,
      tables: tables,
      sources: {
        for (final MapEntry(:key, :value) in sources.entries)
          key: PackSource(version: skinsFixtureVersion, tables: value),
      },
    ),
  )['']!;
}

void main() {
  late SkinsData data;

  setUpAll(() => data = skinsFixtureData());

  group('the skins spec', () {
    test('is enabled and reads the ahead regions for unreleased outfits', () {
      expect(skinsPack.id, 'skins');
      expect(skinsTextPack.id, 'skins_text');
      for (final PackSpec<Object?> spec in [skinsPack, skinsTextPack]) {
        expect(spec.enabled, isTrue);
        expect(spec.sourceRegions(RegionCode.cn), isEmpty);
        expect(
          spec.sourceRegions(RegionCode.kr),
          [RegionCode.en, RegionCode.cn],
        );
      }
    });

    test('gives one unsharded pack that survives its own encoding', () {
      final shards = skinsPack.normalize(skinsFixtureInput());
      expect(shards.keys, ['']);
      final json = jsonEncode(skinsPack.encode(shards['']!));
      final decoded =
          skinsPack.decode(jsonDecode(json) as Map<String, Object?>);
      expect(jsonEncode(skinsPack.encode(decoded)), json);

      final texts = skinsTextPack.normalize(skinsFixtureInput());
      expect(texts.keys, ['']);
      final textJson = jsonEncode(skinsTextPack.encode(texts['']!));
      expect(
        jsonEncode(
          skinsTextPack.encode(
            skinsTextPack.decode(jsonDecode(textJson) as Map<String, Object?>),
          ),
        ),
        textJson,
      );
    });

    test('fails without the skin rows, not without a shop', () {
      expect(
        () => _normalize({'skin_table.json': {}}),
        throwsA(isA<ParseFailure>()),
      );
      final noShop = _normalize({
        'skin_table.json': skinsFixtureTables('kr')['skin_table.json']!,
      });
      expect(noShop.outfits, isNotEmpty);
      expect(noShop.outfits.expand((outfit) => outfit.sales), isEmpty);
    });
  });

  group('outfits', () {
    test('carry what the page shows', () {
      final outfit = data.outfit('char_1035_wisdel@sale#14')!;
      expect(outfit.operatorId, 'char_1035_wisdel');
      expect(outfit.name, '초신성');
      expect(outfit.brandId, 'sale');
      expect(outfit.series, '테스트 컬렉션/XV');
      expect(outfit.artist, '板板');
      expect(outfit.obtain, '구매센터');
      expect(outfit.obtainGroup, '구매센터');
      expect(outfit.releasedAt, 1760407200);
      expect(outfit.dynamicArt, isTrue);
      expect(outfit.ownVoice, isTrue);
      expect(outfit.isUnreleased, isFalse);
      expect(outfit.avatarId, 'char_1035_wisdel_sale#14');
      expect(outfit.portraitId, 'char_1035_wisdel_sale#14');
      expect(data.brand('sale')!.name, '테스트 컬렉션');
      expect(data.brand('sale')!.latinName, 'TEST COLLECTION');

      final event = data.outfit('char_212_ansel@epoque#29')!;
      expect(event.obtain, '이벤트');
      expect(event.dynamicArt, isFalse);
      expect(event.ownVoice, isFalse);
      expect(event.sales, isEmpty);
    });

    test('are only those of operators, newest first', () {
      expect(
        data.outfits.every((outfit) => outfit.id.startsWith('char_')),
        isTrue,
      );
      expect(
        data.arts.every((art) => art.operatorId.startsWith('char_')),
        isTrue,
      );
      final dates = [for (final outfit in data.outfits) outfit.releasedAt];
      expect(dates, [...dates]..sort((a, b) => b.compareTo(a)));
      expect(
        [for (final outfit in data.outfitsOf('char_2015_dusk')) outfit.id],
        ['char_2015_dusk@nian#12', 'char_2015_dusk@nian#7'],
      );
      expect(data.outfitsOf('char_nobody'), isEmpty);
    });

    test('of a further form belong to the operator and name its class', () {
      final guard = data.outfit('char_1001_amiya2@sale#16')!;
      expect(guard.operatorId, 'char_002_amiya');
      expect(guard.formProfession, 'Guard');
      expect(data.outfit('char_002_amiya@winter#1')!.formProfession, isNull);
    });

    test('the region does not have yet come from the region ahead', () {
      final unreleased = [
        for (final outfit in data.outfits)
          if (outfit.isUnreleased) outfit,
      ];
      expect(
        [for (final outfit in unreleased) outfit.id],
        ['char_1045_svash2@sale#20', 'char_1001_amiya2@casc#1'],
      );
      final outfit = unreleased.first;
      expect(outfit.unreleasedSource, 'cn');
      expect(outfit.name, '雪覆伦城');
      expect(outfit.obtain, '采购中心');
      // The filter files it under the region's own word.
      expect(outfit.obtainGroup, '구매센터');
      // A series only the region ahead has keeps its name there.
      expect(data.brand('crossover')!.name, '合作款');
      expect(data.brand('sale')!.name, '테스트 컬렉션');

      final alone = skinsFixtureData(withSource: false);
      expect(alone.outfits.any((outfit) => outfit.isUnreleased), isFalse);
    });
  });

  test('arts are listed in promotion order, with the ids of their rows', () {
    final amiya = data.artsOf('char_002_amiya');
    expect(
      [for (final art in amiya) (art.id, art.elite, art.formProfession)],
      [
        ('char_002_amiya#1', 0, null),
        ('char_002_amiya#1+', 1, null),
        ('char_002_amiya#2', 2, null),
        ('char_1001_amiya2#2', 2, 'Guard'),
        ('char_1037_amiya3#2', 2, 'Medic'),
      ],
    );
    expect(
      [for (final art in amiya) (art.avatarId, art.portraitId)],
      [
        ('char_002_amiya', 'char_002_amiya_1'),
        ('char_002_amiya_1+', 'char_002_amiya_1+'),
        ('char_002_amiya_2', 'char_002_amiya_2'),
        ('char_1001_amiya2_2', 'char_1001_amiya2_2'),
        ('char_1037_amiya3_2', 'char_1037_amiya3_2'),
      ],
    );
    expect(data.artsOf('char_2015_dusk').last.dynamicArt, isTrue);
    // No art but the default one.
    expect(data.artsOf('char_212_ansel'), hasLength(1));
  });

  test('ids that do not follow the usual form are kept', () {
    final skin = _skin('char_1_a@x#1', getTime: 1000 * _day)
      ..['avatarId'] = 'other_avatar'
      ..['portraitId'] = 'other_portrait';
    final outfit = _normalize(_tables([skin])).outfits.single;
    final decoded = Outfit.fromJson(
      jsonDecode(jsonEncode(outfit.toJson())) as Map<String, Object?>,
    );
    expect(decoded.avatarId, 'other_avatar');
    expect(decoded.portraitId, 'other_portrait');
  });

  group('sales', () {
    test('merge the lists of the shop and keep the reruns', () {
      expect(data.outfit('char_1037_amiya3@sale#13')!.sales, const [
        OutfitSale(start: 1734957000, end: 1737313199),
        OutfitSale(start: 1798029000, end: 1800385199),
      ]);
      expect(data.outfit('char_113_cqbw@epoque#7')!.sales, hasLength(8));
    });

    test('leave out what the KR table took over from CN', () {
      // KR lists `..._r2` twice, on CN's day and on its own; both tables
      // agree on the goods id.
      final raw = [
        for (final carousel
            in skinsFixtureTables('kr')['shop_client_table.json']!['carousels']!
                as List)
          for (final item in (carousel as Map)['items'] as List)
            if ((item as Map)['param1'] == 'SS_char_2015_dusk@nian#7_r2')
              item['startTime'],
      ];
      expect(raw, unorderedEquals([1705561200, 1721286000]));
      expect(data.outfit('char_2015_dusk@nian#7')!.sales, const [
        OutfitSale(start: 1659069000, end: 1660849199),
        OutfitSale(start: 1690527600, end: 1692298799),
        OutfitSale(start: 1721286000, end: 1723057199),
      ]);
    });

    test('leave out a sale before the release and one without a date', () {
      const release = 1000 * _day;
      final outfit = _normalize(
        _tables(
          [_skin('char_1_a@x#1', getTime: release)],
          sales: [
            _sale('char_1_a@x#1', -62135629200, -62135629200),
            _sale('char_1_a@x#1', release - 30 * _day, release - 20 * _day),
            _sale('char_1_a@x#1', release, release + 14 * _day),
            // 2098-12-15.
            _sale('char_1_a@x#1', 4069321200, 4071135599),
          ],
        ),
      ).outfits.single;
      expect(outfit.sales, const [
        OutfitSale(start: release, end: release + 14 * _day),
      ]);
    });

    test('of regions that sell on the same day are the region\'s own', () {
      const release = 1000 * _day;
      final tables = _tables(
        [_skin('char_1_a@x#1', getTime: release)],
        sales: [_sale('char_1_a@x#1', release, release + 14 * _day)],
      );
      final outfit = _normalize(tables, {RegionCode.cn: tables}).outfits.single;
      expect(outfit.sales, hasLength(1));
      expect(outfit.isUnreleased, isFalse);
    });

    test('that continue one another are one', () {
      const release = 1000 * _day;
      final outfit = _normalize(
        _tables(
          [_skin('char_1_a@x#1', getTime: release)],
          sales: [
            _sale(
              'char_1_a@x#1',
              release + 7 * _day + 3600,
              release + 9 * _day,
            ),
            _sale('char_1_a@x#1', release, release + 7 * _day),
            _sale('char_1_a@x#1', release + 90 * _day, release + 99 * _day),
          ],
        ),
      ).outfits.single;
      expect(outfit.sales, const [
        OutfitSale(start: release, end: release + 9 * _day),
        OutfitSale(start: release + 90 * _day, end: release + 99 * _day),
      ]);
      expect(outfit.hasRerun, isTrue);
      expect(outfit.saleAt(release + _day), outfit.sales.first);
      expect(outfit.saleAt(release + 20 * _day), isNull);
      expect(outfit.nextSaleAfter(release + 20 * _day), outfit.sales.last);
      expect(outfit.nextSaleAfter(release + 99 * _day), isNull);
    });
  });

  test('an outfit whose first sale is lost has a rerun all the same', () {
    // As the KR tables have it: released in 2022, one sale left, of 2024.
    const id = 'char_474_glady@boc#5';
    Outfit outfit(int release) => _normalize(
          _tables(
            [_skin(id, getTime: release)],
            sales: [_sale(id, 1714460400, 1716836399, id: 'SS_${id}_r1')],
          ),
        ).outfits.single;
    expect(outfit(1669359600).sales, hasLength(1));
    expect(outfit(1669359600).hasRerun, isTrue);
    // A first sale that starts some days late is none.
    expect(outfit(1714460400 - 7 * _day).hasRerun, isFalse);
  });

  group('texts', () {
    test('are those of the outfits, with the game\'s markup', () {
      final texts = skinTextsFixtureData().texts;
      expect(texts.keys.every((id) => id.contains('@')), isTrue);
      expect(texts.length, data.outfits.length);
      final ansel = texts['char_212_ansel@epoque#29']!;
      expect(ansel.usage, '안셀의 사복 중 하나.');
      expect(ansel.content, startsWith('<color name=#ffffff>EPOQUE 시리즈'));
      expect(ansel.description, startsWith('“야행성이'));
      // The source's own language.
      expect(
        texts['char_1045_svash2@sale#20']!.content,
        contains('忒斯特收藏'),
      );
    });

    test('lose a no-break space in a colour tag and HTML italics', () {
      final texts = skinsTextPack.normalize(
        PackInput(
          region: RegionCode.cn,
          version: skinsFixtureVersion,
          tables: _tables([
            _skin(
              'char_1_a@x#1',
              getTime: 1,
              content: '<color\u00a0name=#ffffff>A</color> <i>b</i>',
              usage: ' c ',
            ),
          ]),
        ),
      )['']!;
      expect(
        texts.texts['char_1_a@x#1']!.content,
        '<color name=#ffffff>A</color> b',
      );
      expect(texts.texts['char_1_a@x#1']!.usage, 'c');
    });
  });
}
