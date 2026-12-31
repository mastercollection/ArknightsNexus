import 'package:arknight_nexus/core/errors/app_failure.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/services/rogue_service.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_pack_service.dart';
import '../support/fixtures/packs/rogue/rogue_fixture.dart';

void main() {
  test('every part of a theme comes from its own shard', () async {
    final service = RogueService(rogueFixturePacks());

    expect((await service.index(RegionCode.kr)).topics, hasLength(6));
    for (final id in rogueFixture.guides.keys) {
      expect(
        (await service.guide(RegionCode.kr, id)).toJson(),
        rogueFixture.guides[id]!.toJson(),
      );
      expect(
        (await service.events(RegionCode.kr, id)).toJson(),
        rogueFixture.events[id]!.toJson(),
      );
      expect(
        (await service.mechanics(RegionCode.kr, id)).toJson(),
        rogueFixture.mechanics[id]!.toJson(),
      );
    }
  });

  test('a region without the packs fails as unavailable', () {
    final service = RogueService(FakePackService());
    expect(
      () => service.mechanics(RegionCode.kr, 'rogue_6'),
      throwsA(isA<PackUnavailableFailure>()),
    );
  });
}
