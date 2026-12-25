import 'package:arknight_nexus/data_sources/data_version.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/recruit_data.dart';
import 'package:arknight_nexus/domain/region_reference.dart';
import 'package:arknight_nexus/domain/region_snapshot.dart';
import 'package:arknight_nexus/repositories/memory_region_cache_repository.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('MemoryRegionCacheRepository', () {
    test('starts empty', () async {
      final cache = MemoryRegionCacheRepository();

      expect(await cache.readSnapshot(RegionCode.kr), isNull);
      expect(await cache.readSummary(RegionCode.kr), isNull);
      expect(await cache.readStatus(RegionCode.kr), isNull);
      expect(await cache.readTerms(RegionCode.kr), isEmpty);
    });

    test('keeps terms per region and hands out copies', () async {
      final cache = MemoryRegionCacheRepository();
      final terms = {'ba.a': 'A'};
      await cache.writeTerms(RegionCode.kr, terms);
      terms['ba.b'] = 'B';

      final read = await cache.readTerms(RegionCode.kr);
      read['ba.c'] = 'C';

      expect(await cache.readTerms(RegionCode.kr), {'ba.a': 'A'});
      expect(await cache.readTerms(RegionCode.en), isEmpty);
    });

    test('keeps the recruitment and reference blocks of a snapshot', () async {
      final cache = MemoryRegionCacheRepository();
      await cache.writeSnapshot(
        RegionSnapshot(
          schemaVersionValue: RegionSnapshot.schemaVersion,
          region: RegionCode.kr,
          sourceRevision: 'etag',
          sourceVersion: const DataVersion(versionControl: '68.2.0'),
          fetchedAt: DateTime.utc(2026, 5, 17),
          recruit: const RecruitData(
            tags: [RecruitTag(id: 6, name: 'Caster')],
          ),
          reference: const RegionReference(races: {'drone': 'Drone'}),
        ),
      );

      final snapshot = (await cache.readSnapshot(RegionCode.kr))!;
      expect(snapshot.recruit.tags.single.name, 'Caster');
      expect(snapshot.reference.races, {'drone': 'Drone'});
    });
  });
}
