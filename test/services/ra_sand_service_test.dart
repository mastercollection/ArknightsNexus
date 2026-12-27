import 'package:arknight_nexus/core/errors/app_failure.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/services/ra_sand_service.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fixtures/packs/ra_sand/ra_sand_fixture.dart';

void main() {
  test('each part comes from its own shard', () async {
    final packs = raSandFixturePacks();
    final service = RaSandService(packs);

    expect(
      (await service.catalogue(RegionCode.kr)).nameOf('sandbox_1_wood'),
      '목재',
    );
    expect(packs.loads, ['kr|ra_sand|items']);
    expect((await service.regions(RegionCode.kr)).sites, isNotEmpty);
    expect((await service.events(RegionCode.kr)).encounters, isNotEmpty);
    expect((await service.rift(RegionCode.kr)).goals, isNotEmpty);
    expect(packs.loads.toSet(), {
      'kr|ra_sand|items',
      'kr|ra_sand|regions',
      'kr|ra_sand|events',
      'kr|ra_sand|rift',
    });
  });

  test('a region without the pack fails', () async {
    final service = RaSandService(raSandFixturePacks());
    for (final load in [
      service.catalogue,
      service.regions,
      service.events,
      service.rift,
    ]) {
      await expectLater(
        load(RegionCode.cn),
        throwsA(isA<PackUnavailableFailure>()),
      );
    }
  });
}
