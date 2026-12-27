import 'package:arknight_nexus/app/providers.dart';
import 'package:arknight_nexus/core/errors/app_failure.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/packs/preview.dart';
import 'package:arknight_nexus/features/shared/app_prefs.dart';
import 'package:arknight_nexus/services/normalizers/packs/preview_pack.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fake_pack_service.dart';
import '../../items/items_test_support.dart';
import '../search_test_support.dart';

void main() {
  group('items', () {
    test('materials before tokens of past modes, tokens included', () async {
      expect(
        hitIds(await searchHits(searchContainer(), 'items', '원암')),
        ['30011', '30013', '30012', '30014'],
      );
      expect(
        hitIds(await searchHits(searchContainer(), 'items', '실버애쉬')),
        ['p_char_172_svrash'],
      );
      expect(
        hitIds(await searchHits(searchContainer(), 'items', '감사 축제')),
        ['voucher_item_pick1401'],
      );
    });

    test('by id', () async {
      expect(
        hitIds(await searchHits(searchContainer(), 'items', '30012')),
        ['30012'],
      );
    });

    test('rows that would read the same carry the id', () async {
      final contracts =
          await searchHits(searchContainer(), 'items', '헤드헌팅 데이터 계약');
      expect(contracts, hasLength(3));
      expect(contracts.first.subtitle, startsWith('LMTGS_COIN_601 · '));
      final cube = await searchHits(searchContainer(), 'items', '원암 큐브');
      expect(cube.first.subtitle, isNot(contains('30012')));
    });
  });

  group('items of the regions ahead', () {
    late FakePackService packs;
    setUp(() {
      packs = FakePackService()
        ..put(
          RegionCode.kr,
          previewPack,
          loadItemsAhead(),
          shard: PreviewShard.items,
        );
    });

    ProviderContainer container({bool unreleased = true}) => searchContainer(
          overrides: [
            packServiceProvider.overrideWithValue(packs),
            includeUnreleasedProvider.overrideWithValue(unreleased),
          ],
        );

    test('are found by name and id and name their region', () async {
      final points = await searchHits(container(), 'items', '任务点数');
      expect(hitIds(points), ['autochess_mission_point']);
      expect(points.single.unreleasedSource, 'cn');
      final emotes = await searchHits(container(), 'items', 'emote');
      expect(hitIds(emotes), ['emoticon_building_basic']);
      expect(emotes.single.unreleasedSource, 'en');
    });

    test('come after the region\'s own', () async {
      final found = await searchHits(container(), 'items', 'lmtgs_coin');
      final ahead = found.indexWhere((hit) => hit.unreleasedSource != null);
      expect(ahead, greaterThan(0));
      expect(hitIds(found).skip(ahead), ['LMTGS_COIN_7601', 'LMTGS_COIN_7901']);
    });

    test('are not there without unreleased content', () async {
      expect(
        await searchHits(container(unreleased: false), 'items', '任务点数'),
        isEmpty,
      );
      expect(packs.loads.where((load) => load.contains('preview')), isEmpty);
    });

    test('are missing without the pack, and nothing else is', () async {
      packs.fail(
        RegionCode.kr,
        previewPack.id,
        PackUnavailableReason.network,
      );
      expect(
        hitIds(await searchHits(container(), 'items', '30012')),
        ['30012'],
      );
      expect(await searchHits(container(), 'items', '任务点数'), isEmpty);
    });
  });
}
