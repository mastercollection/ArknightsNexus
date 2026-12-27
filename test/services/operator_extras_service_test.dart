import 'package:arknight_nexus/core/errors/app_failure.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/services/normalizers/packs/operator_extras_pack.dart';
import 'package:arknight_nexus/services/operator_extras_service.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_pack_service.dart';
import '../support/fixtures/packs/operator_extras/operator_extras_fixture.dart';

void main() {
  late FakePackService packs;
  late OperatorExtrasService service;

  setUp(() {
    packs = FakePackService();
    for (final MapEntry(:key, :value)
        in operatorExtrasFixtureShards().entries) {
      packs.put(RegionCode.kr, operatorExtrasPack, value, shard: key);
    }
    service = OperatorExtrasService(packs);
  });

  test('loads the one shard of the operator', () async {
    final extras = await service.extras(RegionCode.kr, 'char_4080_lin');
    expect(extras!.records.single.id, 'story_lin_set_1');
    expect(packs.loads, ['kr|operator_extras|b00']);
  });

  test('gives nothing for an operator the pack does not list', () async {
    final extras = await service.extras(RegionCode.kr, 'char_002_amiya');
    expect(extras, isNotNull);
    expect(extras!.records, isEmpty);
    expect(extras.paradox, isNull);
  });

  test('is null while the pack is not published', () async {
    expect(await service.extras(RegionCode.jp, 'char_4080_lin'), isNull);
  });

  test('passes any other failure on', () async {
    packs.fail(
      RegionCode.kr,
      operatorExtrasPack.id,
      PackUnavailableReason.network,
    );
    await expectLater(
      service.extras(RegionCode.kr, 'char_4080_lin'),
      throwsA(isA<PackUnavailableFailure>()),
    );
  });
}
