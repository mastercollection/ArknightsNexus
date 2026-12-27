import 'package:arknight_nexus/app/providers.dart';
import 'package:arknight_nexus/core/errors/app_failure.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/packs/preview.dart';
import 'package:arknight_nexus/features/enemies/enemies_tool.dart';
import 'package:arknight_nexus/features/search/sources/search_source.dart';
import 'package:arknight_nexus/features/search/sources/enemies_search_source.dart';
import 'package:arknight_nexus/features/search/sources/search_sources.dart';
import 'package:arknight_nexus/features/shared/app_prefs.dart';
import 'package:arknight_nexus/services/normalizers/packs/preview_pack.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fake_pack_service.dart';
import '../../../support/tool_test_support.dart';
import '../../enemies/enemy_test_support.dart';
import '../search_test_support.dart';

void main() {
  group('enemies', () {
    test('by name and archive code; hidden copies come last', () async {
      final duck = await searchHits(searchContainer(), 'enemies', '덕로드');
      expect(
        hitIds(duck),
        ['enemy_2001_duckmi', 'enemy_2001_duckmi_2', 'enemy_5062_yrduck'],
      );
      expect(duck.map((hit) => hit.subtitle).toSet(), hasLength(3));
      expect(
        hitIds(await searchHits(searchContainer(), 'enemies', 'b2')),
        ['enemy_1007_slime_2'],
      );
    });

    test('by race, which the row then names', () async {
      final found = await searchHits(searchContainer(), 'enemies', '감염 생물');
      expect(hitIds(found), contains('enemy_1007_slime'));
      expect(found.first.subtitle, contains('감염 생물'));
    });

    test('only with the enemy pages', () async {
      final without = searchContainer(tools: [fakeTool('x')]);
      expect(await searchHits(without, 'enemies', '덕로드'), isEmpty);
      expect(
        without.read(availableSearchSourcesProvider).map((s) => s.id),
        isNot(contains('enemies')),
      );
    });
  });

  group('enemies of the regions ahead', () {
    late FakePackService packs;
    setUp(() {
      packs = FakePackService()
        ..put(
          RegionCode.kr,
          previewPack,
          loadEnemiesAhead(),
          shard: PreviewShard.enemies,
        );
    });

    ProviderContainer container({bool unreleased = true}) => searchContainer(
          overrides: [
            packServiceProvider.overrideWithValue(packs),
            includeUnreleasedProvider.overrideWithValue(unreleased),
          ],
        );

    test('come after the region\'s own and name their region', () async {
      // The one from CN is a boss like those of the region.
      final bosses = await searchHits(container(), 'enemies', '보스');
      final ahead = bosses.indexWhere((hit) => hit.unreleasedSource != null);
      expect(ahead, greaterThan(0));
      expect(
        bosses.skip(ahead).map((hit) => hit.unreleasedSource),
        everyElement(isNotNull),
      );
      final found = await searchHits(container(), 'enemies', '滴答');
      expect(hitIds(found), ['enemy_10184_pppsbr']);
      expect(found.single.unreleasedSource, 'cn');
      expect(found.single.subtitle, contains('SD1'));
    });

    test('are those their archive lists', () async {
      expect(await searchHits(container(), 'enemies', '星术绒绒'), isEmpty);
    });

    test('are found again by their id', () async {
      const source = EnemiesSearchSource();
      final find = FutureProvider.autoDispose.family<SearchHit?, String>(
        (ref, id) => source.find(ref, id),
      );
      Future<SearchHit?> hit(ProviderContainer container, String id) async {
        container.listen(find(id), (_, __) {});
        // Those ahead are there a moment after the region's own.
        for (var turn = 0; turn < 5; turn++) {
          await container.read(find(id).future);
          await Future<void>.delayed(Duration.zero);
        }
        return container.read(find(id).future);
      }

      final hitAhead = await hit(container(), 'enemy_10184_pppsbr');
      expect(hitAhead?.title, '滴答冰淇淋');
      expect(source.locationOf(hitAhead!.id), enemyPath(hitAhead.id));
      expect(
        (await hit(container(), 'enemy_1007_slime'))?.unreleasedSource,
        isNull,
      );
      expect(
        await hit(container(unreleased: false), 'enemy_10184_pppsbr'),
        isNull,
      );
    });

    test('are not there without unreleased content', () async {
      expect(
        await searchHits(container(unreleased: false), 'enemies', '滴答'),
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
        hitIds(await searchHits(container(), 'enemies', 'b2')),
        ['enemy_1007_slime_2'],
      );
      expect(await searchHits(container(), 'enemies', '滴答'), isEmpty);
    });
  });
}
