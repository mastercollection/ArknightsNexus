import 'package:arknight_nexus/core/errors/app_failure.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/services/crisis_history_service.dart';
import 'package:arknight_nexus/services/normalizers/packs/crisis_history_pack.dart';
import 'package:arknight_nexus/services/normalizers/packs/level_index_pack.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_pack_service.dart';
import '../support/fixtures/packs/crisis_history/crisis_history_fixture.dart';

void main() {
  test('reads the pack of the region', () async {
    final data = crisisHistoryFixtureData(RegionCode.kr);
    final packs = FakePackService()
      ..put(RegionCode.kr, crisisHistoryPack, data);
    final service = CrisisHistoryService(packs);

    expect(await service.load(RegionCode.kr), same(data));
    expect(packs.loads, ['kr|crisis_history|']);
    await expectLater(
      service.load(RegionCode.jp),
      throwsA(isA<PackUnavailableFailure>()),
    );
  });

  test('the maps no season names, from the level index', () async {
    final data = crisisHistoryFixtureData(RegionCode.kr);
    final packs = FakePackService();
    final service = CrisisHistoryService(packs);
    await expectLater(
      service.mapsWithoutSeason(RegionCode.kr, data),
      throwsA(isA<PackUnavailableFailure>()),
    );

    crisisHistoryFixtureLevels([
      'level_rune_01-01',
      'level_rune_03-01',
      'level_crisis_v2_01-06',
      // Named only as `_b`, by season #3.
      'level_crisis_v2_01-05',
      'level_crisis_v2_03-01',
    ]).forEach(
      (shard, levels) =>
          packs.put(RegionCode.kr, levelIndexPack, levels, shard: shard),
    );
    expect(
      [
        for (final map in await service.mapsWithoutSeason(RegionCode.kr, data))
          map.levelId,
      ],
      ['Obt/Rune/level_rune_01-01', 'Obt/Crisis/V2/level_crisis_v2_01-06'],
    );
  });
}
