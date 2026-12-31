import 'package:arknight_nexus/core/errors/app_failure.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/packs/medals.dart';
import 'package:arknight_nexus/services/medal_service.dart';
import 'package:arknight_nexus/services/normalizers/packs/medals_pack.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_pack_service.dart';
import '../support/fixtures/packs/medals/medals_fixture.dart';

Medal _medal(List<MedalPeriod>? periods) =>
    Medal(id: 'a', name: 'A', typeId: 'page', periods: periods);

void main() {
  test("loads the region's pack and passes a failure on", () async {
    final packs = FakePackService()
      ..put(RegionCode.kr, medalsPack, medalsFixtureData());
    final service = MedalService(packs);
    expect((await service.load(RegionCode.kr)).medals, isNotEmpty);
    expect(packs.loads, ['kr|medals|']);
    await expectLater(
      service.load(RegionCode.en),
      throwsA(isA<PackUnavailableFailure>()),
    );
  });

  group('timing', () {
    const periods = [MedalPeriod(end: 100), MedalPeriod(start: 200, end: 300)];

    test('names the date that matters next', () {
      final medal = _medal(periods);
      expect(
        medalTimingAt(medal, 50),
        (status: MedalStatus.running, date: 100),
      );
      // The end is no longer part of it, the start is.
      expect(
        medalTimingAt(medal, 100),
        (status: MedalStatus.waiting, date: 200),
      );
      expect(
        medalTimingAt(medal, 200),
        (status: MedalStatus.running, date: 300),
      );
      expect(medalTimingAt(medal, 300), (status: MedalStatus.over, date: 300));
    });

    test('is unlimited without periods and in one without an end', () {
      expect(
        medalTimingAt(_medal(null), 50),
        (status: MedalStatus.unlimited, date: null),
      );
      final later = _medal(const [MedalPeriod(start: 200)]);
      expect(
        medalTimingAt(later, 50),
        (status: MedalStatus.waiting, date: 200),
      );
      expect(
        medalTimingAt(later, 250),
        (status: MedalStatus.unlimited, date: null),
      );
    });

    test('can be over without a date', () {
      expect(
        medalTimingAt(_medal(const []), 50),
        (status: MedalStatus.over, date: null),
      );
    });

    test('of a rerun on the shared fixture', () {
      final data = medalsFixtureData();
      final medal = data.medal('medal_activity_43side_10')!;
      // The rerun began on 2026-12-25 and gives its rewards until 2027-01-08.
      expect(
        medalTimingAt(medal, 1798300000),
        (status: MedalStatus.running, date: 1799434800),
      );
    });
  });
}
