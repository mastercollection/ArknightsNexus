import 'package:arknight_nexus/app/providers.dart';
import 'package:arknight_nexus/core/errors/app_failure.dart';
import 'package:arknight_nexus/features/rogue/rogue_providers.dart';
import 'package:arknight_nexus/features/rogue/rogue_tool.dart';
import 'package:arknight_nexus/features/search/search_match.dart';
import 'package:arknight_nexus/features/search/sources/rogue_search_source.dart';
import 'package:arknight_nexus/features/search/sources/search_source.dart';
import 'package:arknight_nexus/features/shared/app_prefs.dart';
import 'package:arknight_nexus/features/tools/nexus_tool.dart';
import 'package:arknight_nexus/features/tools/tool_registry.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_pack_service.dart';
import '../../support/fixtures/packs/rogue/rogue_fixture.dart';
import '../../support/tool_test_support.dart';

const _source = RogueSearchSource();

ProviderContainer _container({
  FakePackService? packs,
  bool includeUnreleased = true,
  List<NexusTool>? tools,
  List<Override> overrides = const [],
}) {
  final container = ProviderContainer(
    overrides: [
      packServiceProvider.overrideWithValue(packs ?? rogueAheadFixture.packs()),
      includeUnreleasedProvider.overrideWithValue(includeUnreleased),
      nexusToolsProvider.overrideWithValue(tools ?? [fakeTool('rogue')]),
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
  test('finds themes, operations and collectibles by name', () async {
    final container = _container();
    final theme = rogueFixtureIndex.topic('rogue_6')!;
    final byTheme = await _search(container, theme.name);
    expect(byTheme.first.id, 'rogue_6');
    expect(_source.locationOf('rogue_6'), roguePath('rogue_6'));

    final operation = (await _search(container, '예산 부결')).single;
    expect(operation.id, 'rogue_6/op/ro6_n_3_1');
    expect(operation.subtitle, contains(theme.name));
    expect(
      _source.locationOf(operation.id),
      rogueOperationPath('rogue_6', 'ro6_n_3_1'),
    );

    final relic = rogueFixtureGuides['rogue_6']!.relics.first;
    final found = await _search(container, relic.name);
    expect(found.first.id, 'rogue_6/relic/${relic.id}');
    expect(
      _source.locationOf(found.first.id),
      rogueRelicPath('rogue_6', relic.id),
    );
    expect((await _find(container, found.first.id))!.title, relic.name);
    expect(await _find(container, 'rogue_6/relic/none'), isNull);
  });

  test('a theme that cannot be loaded leaves the others findable', () async {
    final container = _container(
      overrides: [
        rogueGuideOfProvider.overrideWith((ref, key) async {
          if (key.$2 == 'rogue_6') {
            throw const NetworkFailure('offline');
          }
          return rogueFixtureGuides[key.$2]!;
        }),
      ],
    );
    final other = rogueFixtureGuides.entries.firstWhere(
      (entry) => entry.key != 'rogue_6' && entry.value.relics.isNotEmpty,
    );
    final relic = other.value.relics.first;
    expect(
      [for (final hit in await _search(container, relic.name)) hit.id],
      contains('${other.key}/relic/${relic.id}'),
    );
    // The theme itself is known, what is in it is not.
    expect(await _find(container, 'rogue_6'), isNotNull);
    expect(await _search(container, '예산 부결'), isEmpty);
    await expectLater(
      _find(container, 'rogue_6/op/ro6_n_3_1'),
      throwsA(isA<NetworkFailure>()),
    );
  });

  test('loads nothing before the second character', () async {
    final packs = rogueFixture.packs();
    final container = _container(packs: packs);
    expect(await _search(container, ''), isEmpty);
    expect(await _search(container, '예'), isEmpty);
    expect(packs.loads, isEmpty);
    expect(await _search(container, '예산'), isNotEmpty);
    expect(packs.loads, isNotEmpty);
  });

  test('marks what CN alone has, and leaves it out when asked', () async {
    final hit = (await _search(_container(), '熄日')).single;
    expect(hit.unreleasedSource, 'cn');
    expect(
      await _search(_container(includeUnreleased: false), '熄日'),
      isEmpty,
    );
    // A recent hit opens in either setting.
    expect(
      await _find(_container(includeUnreleased: false), hit.id),
      isNotNull,
    );
  });

  test('is there only while its tool is', () {
    bool available(List<NexusTool> tools) => _container(tools: tools)
        .read(Provider((ref) => _source.available(ref)));
    expect(available([fakeTool('rogue')]), isTrue);
    expect(available([fakeTool('rogue', available: false)]), isFalse);
    expect(available([fakeTool('enemies')]), isFalse);
  });

  test('a missing pack fails instead of finding nothing', () {
    expect(
      _search(_container(packs: FakePackService()), '예산'),
      throwsA(isA<PackUnavailableFailure>()),
    );
  });
}
