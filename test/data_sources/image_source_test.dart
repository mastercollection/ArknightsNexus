import 'package:arknight_nexus/data_sources/image_source.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('normalizeImageId', () {
    test('trims and accepts safe ids', () {
      expect(normalizeImageId('  char_002_amiya  '), 'char_002_amiya');
      expect(normalizeImageId('skchr_amiya_1[2]'), 'skchr_amiya_1[2]');
    });

    test('rejects empty and unsafe ids', () {
      expect(normalizeImageId(''), isNull);
      expect(normalizeImageId('   '), isNull);
      expect(normalizeImageId('a/b'), isNull);
      expect(normalizeImageId(r'a\b'), isNull);
      expect(normalizeImageId('..'), isNull);
      expect(normalizeImageId('a b'), isNull);
    });
  });

  group('buildImageDescriptor', () {
    test('returns null for invalid id', () {
      expect(buildImageDescriptor(CachedImageKind.portrait, '../x'), isNull);
    });

    test('builds portrait paths and url', () {
      final descriptor =
          buildImageDescriptor(CachedImageKind.portrait, 'char_002_amiya')!;
      expect(descriptor.relativePath, 'images/portraits/char_002_amiya.png');
      expect(
        descriptor.partRelativePath,
        'images/portraits/char_002_amiya.png.part',
      );
      expect(descriptor.candidateUrls, [
        '$imageRemoteBaseUrl/avatar/ASSISTANT/char_002_amiya.png',
        '$imageRemoteBaseUrl/avatar/ASSISTANT/char_002_amiya_2.png',
      ]);
    });

    test('maps moduleEquip original to default', () {
      final descriptor =
          buildImageDescriptor(CachedImageKind.moduleEquip, 'original')!;
      expect(descriptor.relativePath, 'images/modules/equip/default.png');
      expect(descriptor.candidateUrls, [
        '$imageRemoteBaseUrl/equip/default.png',
      ]);
    });

    test('prefixes skill icon url', () {
      final descriptor =
          buildImageDescriptor(CachedImageKind.skillIcon, 'amiya_1')!;
      expect(descriptor.candidateUrls, [
        '$imageRemoteBaseUrl/skills/skill_icon_amiya_1.png',
      ]);
    });

    test('builds item icon url', () {
      final descriptor =
          buildImageDescriptor(CachedImageKind.itemIcon, 'sugar')!;
      expect(descriptor.candidateUrls, [
        '$imageRemoteBaseUrl/items/sugar.png',
      ]);
    });

    test('moduleType adds uppercase candidate when id is not uppercase', () {
      final descriptor =
          buildImageDescriptor(CachedImageKind.moduleType, 'cmd-y')!;
      expect(descriptor.candidateUrls, [
        '$imageRemoteBaseUrl/equipt/cmd-y.png',
        '$imageRemoteBaseUrl/equipt/CMD-Y.png',
      ]);
    });

    test('moduleType uses single candidate when id is already uppercase', () {
      final descriptor =
          buildImageDescriptor(CachedImageKind.moduleType, 'CMD-Y')!;
      expect(descriptor.candidateUrls, [
        '$imageRemoteBaseUrl/equipt/CMD-Y.png',
      ]);
    });

    test('the portrait of a form may stand under its elite 2 id alone', () {
      List<String> files(String id) => [
            for (final url
                in buildImageDescriptor(CachedImageKind.portrait, id)!
                    .candidateUrls)
              url.split('/').last,
          ];
      expect(
        files('char_1037_amiya3'),
        ['char_1037_amiya3.png', 'char_1037_amiya3_2.png'],
      );
      // An outfit names its own picture.
      expect(files('char_1037_amiya3_2'), ['char_1037_amiya3_2.png']);
      expect(
        files('char_311_mudrok_summer#6'),
        ['char_311_mudrok_summer_6.png'],
      );
    });

    test('builds portrait card paths and url', () {
      final descriptor = buildImageDescriptor(
        CachedImageKind.portraitCard,
        ' char_002_amiya_1 ',
      )!;
      expect(descriptor.parentRelativePath, 'images/portrait_cards');
      expect(
        descriptor.relativePath,
        'images/portrait_cards/char_002_amiya_1.png',
      );
      expect(
        descriptor.partRelativePath,
        'images/portrait_cards/char_002_amiya_1.png.part',
      );
      expect(descriptor.candidateUrls, [
        '$imageRemoteBaseUrl/charpor/char_002_amiya_1.png',
      ]);
    });

    test('builds map preview paths and url', () {
      final descriptor =
          buildImageDescriptor(CachedImageKind.mapPreview, 'main_01-07')!;
      expect(descriptor.parentRelativePath, 'images/map_previews');
      expect(descriptor.relativePath, 'images/map_previews/main_01-07.png');
      expect(
        descriptor.partRelativePath,
        'images/map_previews/main_01-07.png.part',
      );
      expect(descriptor.candidateUrls, [
        '$imageRemoteBaseUrl/mapreview/main_01-07.png',
      ]);
    });

    test('the new kinds reject unsafe ids', () {
      for (final kind in [
        CachedImageKind.portraitCard,
        CachedImageKind.mapPreview,
      ]) {
        expect(buildImageDescriptor(kind, ''), isNull);
        expect(buildImageDescriptor(kind, '../secret'), isNull);
        expect(buildImageDescriptor(kind, 'a/b'), isNull);
        expect(buildImageDescriptor(kind, r'a\b'), isNull);
        expect(buildImageDescriptor(kind, 'a b'), isNull);
      }
      // Upstream has no preview for the `#` variants of a stage.
      expect(
        buildImageDescriptor(CachedImageKind.mapPreview, 'main_01-07#f#'),
        isNull,
      );
    });

    test('skin ids keep their + and turn their # into _', () {
      for (final (kind, folder) in [
        (CachedImageKind.portrait, 'avatar/ASSISTANT'),
        (CachedImageKind.portraitCard, 'charpor'),
        (CachedImageKind.fullArt, 'charpack'),
      ]) {
        // Amiya's Elite 1 art, as the KR skin table names it.
        final amiya = buildImageDescriptor(kind, 'char_002_amiya_1+')!;
        expect(amiya.relativePath, endsWith('/char_002_amiya_1+.png'));
        expect(
          amiya.candidateUrls.last,
          '$imageRemoteBaseUrl/$folder/char_002_amiya_1%2B.png',
        );
        expect(
          '${Uri.parse(amiya.candidateUrls.last)}',
          amiya.candidateUrls.last,
        );

        final summer = buildImageDescriptor(kind, 'char_311_mudrok_summer#6')!;
        expect(summer.relativePath, endsWith('/char_311_mudrok_summer_6.png'));
        expect(
          summer.candidateUrls.last,
          '$imageRemoteBaseUrl/$folder/char_311_mudrok_summer_6.png',
        );

        for (final id in ['', '+/x', '../#', 'a#b c', '#..']) {
          expect(buildImageDescriptor(kind, id), isNull, reason: id);
        }
      }
    });

    test('the other kinds take neither # nor +', () {
      for (final kind in CachedImageKind.values) {
        if (kind == CachedImageKind.portrait ||
            kind == CachedImageKind.portraitCard ||
            kind == CachedImageKind.fullArt) {
          continue;
        }
        expect(buildImageDescriptor(kind, 'a#1'), isNull, reason: kind.name);
        expect(buildImageDescriptor(kind, 'a+'), isNull, reason: kind.name);
      }
    });

    test('a portrait card is also looked for in lower case', () {
      final descriptor = buildImageDescriptor(
        CachedImageKind.portraitCard,
        'char_172_svrash_ambienceSynesthesia#4',
      )!;
      expect(descriptor.candidateUrls, [
        '$imageRemoteBaseUrl/charpor/char_172_svrash_ambienceSynesthesia_4.png',
        '$imageRemoteBaseUrl/charpor/char_172_svrash_ambiencesynesthesia_4.png',
      ]);
    });

    test('a full art is the 1024 px copy, then the original', () {
      final descriptor =
          buildImageDescriptor(CachedImageKind.fullArt, 'char_002_amiya_2')!;
      expect(descriptor.relativePath, 'images/full_art/char_002_amiya_2.png');
      expect(descriptor.candidateUrls, [
        '$imageRemoteBaseUrl/charpack/char_002_amiya_2b.png',
        '$imageRemoteBaseUrl/charpack/char_002_amiya_2.png',
      ]);
    });

    test('builds brand, medal and story image urls', () {
      List<String> urls(CachedImageKind kind, String id) =>
          buildImageDescriptor(kind, id)!.candidateUrls;
      expect(urls(CachedImageKind.brandLogo, 'epoque'), [
        '$imageRemoteBaseUrl/kvimg/brand_epoque.png',
      ]);
      expect(urls(CachedImageKind.medalIcon, 'medal_rogue_1_01'), [
        '$imageRemoteBaseUrl/medal/medal_rogue_1_01.png',
      ]);
      expect(urls(CachedImageKind.storyImage, 'bg_0_rhodes3'), [
        '$imageRemoteBaseUrl/avgs/bg_0_rhodes3.png',
        '$imageRemoteBaseUrl/avgs/bg/bg_0_rhodes3.png',
      ]);
    });

    test('an IS item falls back to the picture without its stage', () {
      List<String> urls(String id) =>
          buildImageDescriptor(CachedImageKind.rogueItemIcon, id)!
              .candidateUrls;
      expect(urls('rogue_1_relic_a01'), [
        '$imageRemoteBaseUrl/rogueitem/rogue_1_relic_a01.png',
      ]);
      expect(urls('rogue_3_totem_boss2_a'), [
        '$imageRemoteBaseUrl/rogueitem/rogue_3_totem_boss2_a.png',
        '$imageRemoteBaseUrl/rogueitem/rogue_3_totem_boss2.png',
      ]);
      expect(urls('rogue_3_totem_d'), hasLength(1));
    });

    test('the budgeted folders belong to kinds', () {
      final folders = {
        for (final kind in CachedImageKind.values)
          buildImageDescriptor(kind, 'x')!.parentRelativePath,
      };
      expect(folders, containsAll(budgetedImageDirectories));
    });

    test('every kind has its own folder', () {
      final folders = {
        for (final kind in CachedImageKind.values)
          buildImageDescriptor(kind, 'x')!.parentRelativePath,
      };
      expect(folders, hasLength(CachedImageKind.values.length));
    });
  });
}
