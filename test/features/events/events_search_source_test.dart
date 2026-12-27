import 'package:arknight_nexus/app/providers.dart';
import 'package:arknight_nexus/features/events/events_tool.dart';
import 'package:arknight_nexus/features/search/search_match.dart';
import 'package:arknight_nexus/features/search/sources/events_search_source.dart';
import 'package:arknight_nexus/features/search/sources/search_source.dart';
import 'package:arknight_nexus/features/shared/app_prefs.dart';
import 'package:arknight_nexus/features/tools/tool_registry.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fixtures/packs/events/events_fixture.dart';
import '../../support/noop_app_logger.dart';
import '../../support/tool_test_support.dart';
import 'events_test_support.dart';

const _source = EventsSearchSource();

final _available = Provider((ref) => _source.available(ref));
final _hits = FutureProvider.family<List<SearchHit>, String>(
  (ref, text) => _source.search(ref, searchFold(text)),
);
final _find = FutureProvider.family<SearchHit?, String>(
  (ref, id) => _source.find(ref, id),
);

void main() {
  ProviderContainer container({
    bool includeUnreleased = true,
    bool tool = true,
  }) {
    final container = ProviderContainer(
      overrides: [
        appLoggerProvider.overrideWithValue(NoopAppLogger()),
        packServiceProvider.overrideWithValue(eventsFakePacks()),
        includeUnreleasedProvider.overrideWithValue(includeUnreleased),
        nexusToolsProvider
            .overrideWithValue([fakeTool(eventsTool.id, available: tool)]),
      ],
    );
    addTearDown(container.dispose);
    return container;
  }

  test('is there only while its tool is', () {
    expect(container().read(_available), isTrue);
    expect(container(tool: false).read(_available), isFalse);
  });

  test('finds an event by name, with its month', () async {
    final hits = await container().read(_hits('설산 강림').future);
    expect([for (final hit in hits) hit.id], ['act46side']);
    expect(hits.single.title, '설산 강림 1101');
    expect(hits.single.subtitle, startsWith('2026년 4월'));
    expect(hits.single.unreleasedSource, isNull);
    expect(_source.locationOf(hits.single.id), '/tools/events/act46side');
  });

  test('a rerun says that it is one', () async {
    final name = eventsFixtureData().event('act13sre')!.name;
    final hits = await container().read(_hits(name).future);
    expect(
      hits.firstWhere((hit) => hit.id == 'act13sre').subtitle,
      contains(eventsTestI18n.t('events.rerun')),
    );
  });

  test('finds an upcoming event in its own language, its month an estimate',
      () async {
    final hits = await container().read(_hits('酸橙').future);
    expect([for (final hit in hits) hit.id], ['act53side']);
    expect(hits.single.unreleasedSource, 'cn');
    expect(
      hits.single.subtitle,
      contains(
        eventsTestI18n.t('events.upcoming.estimate', {
          'month': '',
        }).trim(),
      ),
    );
  });

  test('leaves upcoming events out with the other unreleased content',
      () async {
    final hidden = container(includeUnreleased: false);
    expect(await hidden.read(_hits('酸橙').future), isEmpty);
    // Their pages are hidden then, so a recent search has nothing to open.
    expect(await hidden.read(_find('act53side').future), isNull);
    expect(await hidden.read(_find('act46side').future), isNotNull);
  });

  test('finds an earlier hit of either kind again', () async {
    final all = container();
    expect((await all.read(_find('act46side').future))?.title, '설산 강림 1101');
    expect((await all.read(_find('act53side').future))?.title, isNotEmpty);
    expect(await all.read(_find('no_such').future), isNull);
  });

  test('nothing typed finds nothing', () async {
    expect(await container().read(_hits('').future), isEmpty);
  });
}
