import 'package:arknight_nexus/app/providers.dart';
import 'package:arknight_nexus/core/errors/app_failure.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/features/crisis/crisis_tool.dart';
import 'package:arknight_nexus/features/search/sources/crisis_search_source.dart';
import 'package:arknight_nexus/features/search/sources/search_sources.dart';
import 'package:arknight_nexus/features/shared/app_prefs.dart';
import 'package:arknight_nexus/features/tools/nexus_tool.dart';
import 'package:arknight_nexus/i18n/nexus_i18n.dart';
import 'package:arknight_nexus/services/normalizers/packs/crisis_history_pack.dart';
import 'package:arknight_nexus/services/normalizers/packs/crisis_pack.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fake_pack_service.dart';
import '../../../support/fixtures/packs/crisis/crisis_fixture.dart';
import '../../../support/fixtures/packs/crisis_history/crisis_history_fixture.dart';
import '../../../support/tool_test_support.dart';
import '../search_test_support.dart';

FakePackService _packs(RegionCode region, {bool history = true}) {
  final packs = FakePackService()
    ..put(region, crisisPack, crisisFixtureData(region));
  if (history) {
    packs.put(region, crisisHistoryPack, crisisHistoryFixtureData(region));
  }
  return packs;
}

ProviderContainer _container(
  FakePackService packs, {
  RegionCode region = RegionCode.kr,
  bool includeUnreleased = true,
  List<NexusTool>? tools,
}) =>
    searchContainer(
      tools: tools ?? [fakeTool(crisisTool.id)],
      overrides: [
        packServiceProvider.overrideWithValue(packs),
        regionProvider.overrideWith((ref) => region),
        includeUnreleasedProvider.overrideWithValue(includeUnreleased),
      ],
    );

void main() {
  const source = CrisisSearchSource();
  const first = 'matrix/recalRune_season_1';
  const second = 'matrix/recalRune_season_2';

  test('contract seasons by name and by number', () async {
    final container = _container(_packs(RegionCode.kr));
    final byName = await searchHits(container, 'crisis', '파이라이트');
    expect(hitIds(byName), ['contract/rune_season_1_1']);
    expect(byName.single.title, '파이라이트 작전');
    expect(byName.single.subtitle, contains('위기 협약 #1'));
    expect(
      hitIds(await searchHits(container, 'crisis', '위기 협약 #12')),
      ['contract/rune_season_12_1'],
    );
  });

  test('seasons of the matrix by name and by stage', () async {
    final container = _container(_packs(RegionCode.kr));
    expect(
      hitIds(await searchHits(container, 'crisis', '홀로그램')),
      [second, first],
    );
    expect(
      hitIds(await searchHits(container, 'crisis', '애국자의 죽음')),
      [first],
    );
  });

  test('a hit opens its season', () {
    expect(source.locationOf(first), crisisSeasonPath('recalRune_season_1'));
    expect(
      source.locationOf('contract/rune_season_1_1'),
      crisisHistorySeasonPath('rune_season_1_1'),
    );
  });

  test('an unreleased season only while such content is wanted', () async {
    final all = await searchHits(
      _container(_packs(RegionCode.tw, history: false), region: RegionCode.tw),
      'crisis',
      '全像',
    );
    expect(hitIds(all), [second, first]);
    expect(all.first.unreleasedSource, isNotNull);
    expect(all.last.unreleasedSource, isNull);

    final container = _container(
      _packs(RegionCode.tw, history: false),
      region: RegionCode.tw,
      includeUnreleased: false,
    );
    expect(hitIds(await searchHits(container, 'crisis', '全像')), [first]);
    final find = FutureProvider((ref) => source.find(ref, second));
    expect(await container.read(find.future), isNull);
  });

  test('nothing is loaded before something is typed', () async {
    final packs = _packs(RegionCode.kr);
    expect(await searchHits(_container(packs), 'crisis', ''), isEmpty);
    expect(packs.loads, isEmpty);
  });

  test('without the contract seasons those of the matrix are found', () async {
    final container = _container(_packs(RegionCode.kr, history: false));
    expect(
      hitIds(await searchHits(container, 'crisis', '홀로그램')),
      [second, first],
    );
    expect(await searchHits(container, 'crisis', '파이라이트'), isEmpty);
    // A recent hit whose pack did not load is not one that is gone.
    final find =
        FutureProvider((ref) => source.find(ref, 'contract/rune_season_1_1'));
    await expectLater(
      container.read(find.future),
      throwsA(isA<PackUnavailableFailure>()),
    );
  });

  test('without the matrix the contract seasons are found', () async {
    final packs = _packs(RegionCode.kr)
      ..fail(RegionCode.kr, 'crisis', PackUnavailableReason.network);
    expect(
      hitIds(await searchHits(_container(packs), 'crisis', '파이라이트')),
      ['contract/rune_season_1_1'],
    );
  });

  test('without both it fails', () async {
    await expectLater(
      searchHits(_container(FakePackService()), 'crisis', '파이라이트'),
      throwsA(isA<PackUnavailableFailure>()),
    );
  });

  test('a recent hit is found again; one the region lacks is gone', () async {
    final container = _container(_packs(RegionCode.kr));
    final found = FutureProvider((ref) => source.find(ref, first));
    final gone = FutureProvider((ref) => source.find(ref, 'contract/nope'));
    expect((await container.read(found.future))?.id, first);
    expect(await container.read(gone.future), isNull);
  });

  test('only with its tool', () async {
    final container = _container(_packs(RegionCode.kr), tools: [fakeTool('x')]);
    expect(await searchHits(container, 'crisis', '파이라이트'), isEmpty);
    expect(
      container.read(availableSearchSourcesProvider).map((s) => s.id),
      isNot(contains('crisis')),
    );
  });
}
