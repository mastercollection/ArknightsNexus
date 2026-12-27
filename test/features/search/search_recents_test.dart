import 'package:arknight_nexus/app/providers.dart';
import 'package:arknight_nexus/core/errors/app_failure.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/region_snapshot.dart';
import 'package:arknight_nexus/domain/user_data.dart';
import 'package:arknight_nexus/features/search/search_recents.dart';
import 'package:arknight_nexus/features/search/sources/search_source.dart';
import 'package:arknight_nexus/features/search/sources/search_sources.dart';
import 'package:arknight_nexus/features/shared/app_prefs.dart';
import 'package:arknight_nexus/features/shared/region_snapshot_providers.dart';
import 'package:arknight_nexus/features/tools/tool_registry.dart';
import 'package:arknight_nexus/i18n/nexus_i18n.dart';
import 'package:arknight_nexus/services/user_data_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/noop_app_logger.dart';
import '../../support/tool_test_support.dart';
import '../home/home_test_support.dart';
import 'search_test_support.dart';

SearchHit _hit(int n) => SearchHit(
      sourceId: 'items',
      id: 'item_$n',
      title: 'Item $n',
      subtitle: 'usage',
      art: SearchArt.item,
      artId: 'icon_$n',
    );

void main() {
  late HomeMemoryUserDataRepository repository;
  var snapshotReads = 0;

  ProviderContainer container({
    UserData userData = const UserData(),
    List<Override> overrides = const [],
  }) {
    repository = HomeMemoryUserDataRepository(userData);
    snapshotReads = 0;
    final RegionSnapshot snapshot = searchFixture();
    final result = ProviderContainer(
      overrides: [
        appLoggerProvider.overrideWithValue(NoopAppLogger()),
        userDataServiceProvider.overrideWithValue(UserDataService(repository)),
        nexusToolsProvider.overrideWithValue([fakeTool('x')]),
        ...searchOverrides(snapshot: snapshot),
        regionSnapshotOfProvider.overrideWith((ref, _) async {
          snapshotReads++;
          return snapshot;
        }),
        ...overrides,
      ],
    );
    addTearDown(result.dispose);
    return result;
  }

  Future<List<SearchHit>> shown(ProviderContainer container) async {
    final subscription = container.listen(recentSearchHitsProvider, (_, __) {});
    addTearDown(subscription.close);
    // The stored rows come first, what they are now a moment later.
    for (var turn = 0; turn < 5; turn++) {
      await container.read(recentSearchHitsProvider.future);
      await Future<void>.delayed(Duration.zero);
    }
    return container.read(recentSearchHitsProvider.future);
  }

  /// The stored form of a hit of the fixture's region.
  UserData storedHit(String source, String id, {String? unreleased}) =>
      UserData(
        toolState: {
          'search': {
            'recent': [
              {
                'source': source,
                'id': id,
                'region': 'kr',
                'title': 'stored',
                if (unreleased != null) 'unreleased': unreleased,
              },
            ],
          },
        },
      );

  test('keeps the last ten, newest first, each once', () async {
    final it = container();
    final recents = it.read(recentSearchesProvider.notifier);
    for (var n = 0; n < 12; n++) {
      await recents.add(_hit(n));
    }
    await recents.add(_hit(5));

    final list = await it.read(recentSearchesProvider.future);
    expect(
      [for (final recent in list) recent.hitId],
      [
        for (final n in [5, 11, 10, 9, 8, 7, 6, 4, 3, 2]) 'item_$n',
      ],
    );
    final stored = repository.data.toolState['search']!['recent']! as List;
    expect(stored, hasLength(10));
    expect((stored.first as Map)['id'], 'item_5');
  });

  test('comes back as it was stored, without the region data', () async {
    final first = container();
    await first.read(recentSearchesProvider.notifier).add(_hit(1));
    final again = container(userData: repository.data);

    final hit = (await shown(again)).single;
    expect(hit.title, 'Item 1');
    expect(hit.subtitle, 'usage');
    expect(hit.art, SearchArt.item);
    expect(hit.artId, 'icon_1');
    expect(snapshotReads, 0);
  });

  test('an operator released since then loses its badge', () async {
    final it = container(
      userData: storedHit('operators', 'char_102_texas', unreleased: 'cn'),
      // It is there for those who hide unreleased content, too.
      overrides: [includeUnreleasedProvider.overrideWithValue(false)],
    );
    final hit = (await shown(it)).single;
    expect(hit.title, '텍사스');
    expect(hit.unreleasedSource, isNull);
  });

  test('an unreleased one keeps its row without the region data', () async {
    final it = container(
      userData: storedHit('operators', 'char_102_texas', unreleased: 'cn'),
      overrides: [
        regionSnapshotOfProvider.overrideWith((ref, _) async => null),
        operatorServiceProvider.overrideWithValue(HomeFakeOperatorService()),
      ],
    );
    final hit = (await shown(it)).single;
    expect(hit.title, 'stored');
    expect(hit.unreleasedSource, 'cn');
  });

  test('is looked up again once the region data is loaded', () async {
    final it = container(userData: storedHit('items', '30012'));
    expect((await shown(it)).single.title, 'stored');
    expect(snapshotReads, 0);

    final loaded = container(userData: storedHit('items', '30012'));
    await loaded
        .read(regionSnapshotOfProvider(loaded.read(regionProvider)).future);
    expect((await shown(loaded)).single.title, '원암 큐브');

    final gone = container(userData: storedHit('items', 'gone'));
    await gone.read(regionSnapshotOfProvider(gone.read(regionProvider)).future);
    expect(await shown(gone), isEmpty);
  });

  test('in another region the entry is looked up again', () async {
    Map<String, Object?> stored(String source, String id, String title) => {
          'source': source,
          'id': id,
          'region': 'jp',
          'title': title,
        };
    final it = container(
      userData: UserData(
        toolState: {
          'search': {
            'recent': [
              stored('operators', 'char_102_texas', 'テキサス'),
              stored('items', 'gone', 'なし'),
              stored('tools', 'x', 'ツール'),
              stored('tools', 'not-there', 'ツール'),
              stored('actions', 'settings', '設定'),
              stored('unknown', 'a', 'b'),
            ],
          },
        },
      ),
    );
    final hits = await shown(it);
    expect(
      [for (final hit in hits) hit.title],
      ['텍사스', 'x.tool.title', '설정'],
    );
  });

  test('follows a change of the region', () async {
    final it = container();
    await it.read(recentSearchesProvider.notifier).add(
          const SearchHit(
            sourceId: 'operators',
            id: 'char_102_texas',
            title: '저장된 이름',
          ),
        );
    expect((await shown(it)).single.title, '저장된 이름');
    it.read(regionProvider.notifier).state = RegionCode.jp;
    // The fixture stands for every region here.
    expect((await shown(it)).single.title, '텍사스');
  });

  test('ignores what it cannot read', () async {
    final it = container(
      userData: const UserData(
        toolState: {
          'search': {
            'recent': [
              3,
              {'source': 'items'},
              {'source': 'items', 'id': 'a', 'title': 7},
              {'source': 'items', 'id': 'a', 'title': 'A', 'region': 'kr'},
            ],
          },
        },
      ),
    );
    expect((await shown(it)).single.title, 'A');
    final odd = container(
      userData: const UserData(
        toolState: {
          'search': {'recent': 'x'},
        },
      ),
    );
    expect(await shown(odd), isEmpty);
  });

  test('one that cannot be looked up does not hide the others', () async {
    final it = container(
      userData: UserData(
        toolState: {
          'search': {
            'recent': [
              for (final id in ['a', 'b'])
                {'source': id, 'id': id, 'region': 'cn', 'title': 'stored $id'},
            ],
          },
        },
      ),
      overrides: [
        searchSourcesProvider.overrideWithValue(
          const [_LookupSource('a', fails: true), _LookupSource('b')],
        ),
      ],
    );
    expect(
      [for (final hit in await shown(it)) hit.title],
      ['stored a', 'found b'],
    );
  });

  test('clear removes the stored list', () async {
    final it = container();
    await it.read(recentSearchesProvider.notifier).add(_hit(1));
    await it.read(recentSearchesProvider.notifier).clear();
    expect(await shown(it), isEmpty);
    expect(repository.data.toolState, isEmpty);
  });

  test('ten long entries stay far below the limit of a tool', () async {
    final it = container();
    for (var n = 0; n < 10; n++) {
      await it.read(recentSearchesProvider.notifier).add(
            SearchHit(
              sourceId: 'items',
              id: 'item_$n',
              title: '가' * 40,
              subtitle: '나' * 5000,
            ),
          );
    }
    expect(repository.data.toolState['search']!['recent'], hasLength(10));
  });
}

class _LookupSource extends SearchSource {
  const _LookupSource(this.id, {this.fails = false});

  @override
  final String id;
  final bool fails;

  @override
  String get titleKey => 'lookup.title';

  @override
  IconData get icon => Icons.circle_outlined;

  @override
  bool available(Ref ref) => true;

  @override
  Future<List<SearchHit>> search(Ref ref, String needle) async => const [];

  @override
  Future<SearchHit?> find(Ref ref, String hitId) async => fails
      ? throw const NetworkFailure('offline')
      : SearchHit(sourceId: id, id: hitId, title: 'found $hitId');

  @override
  String locationOf(String hitId) => '/tools';
}
