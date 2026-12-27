import 'package:arknight_nexus/core/errors/app_failure.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/services/crisis_service.dart';
import 'package:arknight_nexus/services/normalizers/packs/crisis_pack.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_pack_service.dart';
import '../support/fixtures/packs/crisis/crisis_fixture.dart';

void main() {
  test('the service reads the crisis pack of the region', () async {
    final data = crisisFixtureData(RegionCode.kr);
    final packs = FakePackService()..put(RegionCode.kr, crisisPack, data);
    final service = CrisisService(packs);

    expect(await service.load(RegionCode.kr), same(data));
    expect(packs.loads, ['kr|crisis|']);
    await expectLater(
      service.load(RegionCode.jp),
      throwsA(isA<PackUnavailableFailure>()),
    );
  });
}
