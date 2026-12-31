import 'package:arknight_nexus/app/providers.dart';
import 'package:arknight_nexus/core/errors/app_failure.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/features/autochess/autochess_providers.dart';
import 'package:arknight_nexus/features/search/search_match.dart';
import 'package:arknight_nexus/features/search/sources/autochess_search_source.dart';
import 'package:arknight_nexus/features/search/sources/search_source.dart';
import 'package:arknight_nexus/features/shared/app_prefs.dart';
import 'package:arknight_nexus/features/tools/nexus_tool.dart';
import 'package:arknight_nexus/features/tools/tool_registry.dart';
import 'package:arknight_nexus/services/normalizers/packs/autochess_pack.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fake_pack_service.dart';
import '../../../support/fixtures/packs/autochess/autochess_fixture.dart';
import '../../../support/tool_test_support.dart';

const _source = AutochessSearchSource();

/// The seasons of the trimmed KR tables, act3 from CN among them.
FakePackService _packs() {
  final packs = FakePackService();
  autochessFixtureShards(RegionCode.kr).forEach(
    (shard, data) =>
        packs.put(RegionCode.kr, autochessPack, data, shard: shard),
  );
  return packs;
}

ProviderContainer _container({
  FakePackService? packs,
  bool includeUnreleased = true,
  List<NexusTool>? tools,
  List<Override> overrides = const [],
}) {
  final container = ProviderContainer(
    overrides: [
      packServiceProvider.overrideWithValue(packs ?? _packs()),
      includeUnreleasedProvider.overrideWithValue(includeUnreleased),
      nexusToolsProvider.overrideWithValue(tools ?? [fakeTool('autochess')]),
      ...overrides,
    ],
  );
  addTearDown(container.dispose);
  return container;
}

Future<List<SearchHit>> _search(ProviderContainer container, String text) =>
    container.read(
      FutureProvider((ref) => _source.search(ref, searchFold(text))).future,
    );

Future<SearchHit?> _find(ProviderContainer container, String id) =>
    container.read(FutureProvider((ref) => _source.find(ref, id)).future);

void main() {
  test('finds bonds, items and strategies of every season', () async {
    final container = _container();
    final bonds = await _search(container, '염국');
    final ids = [for (final hit in bonds) hit.id];
    expect(ids, contains('$act2/bond/yanShip'));
    expect(ids, contains('$act1/bond/yanShip'));
    // The seasons share the bond's name, so the rows say which is which.
    expect({for (final hit in bonds) hit.subtitle}, hasLength(bonds.length));
    expect(
      _source.locationOf('$act2/bond/yanShip'),
      '/tools/autochess/$act2/bonds?bond=yanShip',
    );

    final season = await container
        .read(autochessSeasonOfProvider((RegionCode.kr, act2)).future);
    final item = season!.items.first;
    final itemHit = (await _search(container, item.name))
        .firstWhere((hit) => hit.id == '$act2/item/${item.id}');
    expect(itemHit.title, item.name);
    expect(
      _source.locationOf(itemHit.id),
      '/tools/autochess/$act2/items?item=${item.id}',
    );
    final band = season.bands.first;
    expect(
      [for (final hit in await _search(container, band.name)) hit.id],
      contains('$act2/strategy/${band.id}'),
    );
    expect(
      _source.locationOf('$act2/strategy/${band.id}'),
      '/tools/autochess/$act2/strategies?strategy=${band.id}',
    );
    expect((await _find(container, itemHit.id))!.title, item.name);
    expect(await _find(container, '$act2/item/none'), isNull);
    expect(await _find(container, 'gone/item/none'), isNull);
  });

  test('loads nothing for one letter, but for one Chinese character', () async {
    final packs = _packs();
    final container = _container(packs: packs);
    expect(await _search(container, ''), isEmpty);
    expect(await _search(container, '염'), isEmpty);
    expect(packs.loads, isEmpty);
    expect(
      [for (final hit in await _search(container, '炎')) hit.id],
      contains('$act3/bond/yanShip'),
    );
  });

  test('marks a season of CN, and leaves it out when asked', () async {
    final hit = (await _search(_container(), '炎'))
        .firstWhere((hit) => hit.id == '$act3/bond/yanShip');
    expect(hit.unreleasedSource, 'cn');
    final hidden = _container(includeUnreleased: false);
    expect(await _search(hidden, '炎'), isEmpty);
    // A recent hit opens in either setting.
    expect(await _find(hidden, hit.id), isNotNull);
  });

  test('a season that cannot be loaded leaves the others findable', () async {
    final data = autochessFixtureShards(RegionCode.kr);
    final container = _container(
      overrides: [
        autochessSeasonOfProvider.overrideWith((ref, key) async {
          if (key.$2 == act2) {
            throw const NetworkFailure('offline');
          }
          return data[key.$2]!.season;
        }),
      ],
    );
    final ids = [for (final hit in await _search(container, '염국')) hit.id];
    expect(ids, contains('$act1/bond/yanShip'));
    expect(ids, isNot(contains('$act2/bond/yanShip')));
    await expectLater(
      _find(container, '$act2/bond/yanShip'),
      throwsA(isA<NetworkFailure>()),
    );
  });

  test('is there only while its tool is', () {
    bool available(List<NexusTool> tools) => _container(tools: tools)
        .read(Provider((ref) => _source.available(ref)));
    expect(available([fakeTool('autochess')]), isTrue);
    expect(available([fakeTool('autochess', available: false)]), isFalse);
    expect(available([fakeTool('enemies')]), isFalse);
  });

  test('finds nothing while the pack is not published', () async {
    expect(await _search(_container(packs: FakePackService()), '염국'), isEmpty);
  });
}
