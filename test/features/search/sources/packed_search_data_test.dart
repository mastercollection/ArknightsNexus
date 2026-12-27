import 'dart:async';
import 'dart:convert';

import 'package:arknight_nexus/app/providers.dart';
import 'package:arknight_nexus/core/errors/app_failure.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/packs/autochess.dart';
import 'package:arknight_nexus/domain/packs/search_data.dart';
import 'package:arknight_nexus/features/autochess/autochess_tool.dart';
import 'package:arknight_nexus/features/crisis/crisis_tool.dart';
import 'package:arknight_nexus/features/enemies/enemies_tool.dart';
import 'package:arknight_nexus/features/gallery/gallery_tool.dart';
import 'package:arknight_nexus/features/medals/medals_tool.dart';
import 'package:arknight_nexus/features/ra/ra_tool.dart';
import 'package:arknight_nexus/features/ra/sand/ra_sand_providers.dart';
import 'package:arknight_nexus/features/ra/sand/ra_sand_search.dart';
import 'package:arknight_nexus/features/rogue/rogue_tool.dart';
import 'package:arknight_nexus/features/search/search_entry.dart';
import 'package:arknight_nexus/features/search/search_palette.dart';
import 'package:arknight_nexus/features/search/sources/search_source.dart';
import 'package:arknight_nexus/features/search/sources/search_sources.dart';
import 'package:arknight_nexus/features/shared/app_prefs.dart';
import 'package:arknight_nexus/features/sss/sss_tool.dart';
import 'package:arknight_nexus/services/normalizers/packs/autochess_pack.dart';
import 'package:arknight_nexus/services/normalizers/packs/crisis_history_pack.dart';
import 'package:arknight_nexus/services/normalizers/packs/crisis_pack.dart';
import 'package:arknight_nexus/services/normalizers/packs/gallery_pack.dart';
import 'package:arknight_nexus/services/normalizers/packs/medals_pack.dart';
import 'package:arknight_nexus/services/normalizers/packs/ra_anchor_pack.dart';
import 'package:arknight_nexus/services/normalizers/packs/ra_sand_pack.dart';
import 'package:arknight_nexus/services/normalizers/packs/rogue_pack.dart';
import 'package:arknight_nexus/services/normalizers/packs/search_index_pack.dart';
import 'package:arknight_nexus/services/normalizers/packs/tower_pack.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fake_pack_service.dart';
import '../../../support/fixtures/packs/autochess/autochess_fixture.dart';
import '../../../support/fixtures/packs/crisis/crisis_fixture.dart';
import '../../../support/fixtures/packs/crisis_history/crisis_history_fixture.dart';
import '../../../support/fixtures/packs/gallery/gallery_fixture.dart';
import '../../../support/fixtures/packs/medals/medals_fixture.dart';
import '../../../support/fixtures/packs/ra_anchor/ra_anchor_fixture.dart';
import '../../../support/fixtures/packs/ra_sand/ra_sand_fixture.dart';
import '../../../support/fixtures/packs/rogue/rogue_fixture.dart';
import '../../../support/fixtures/packs/tower/tower_fixture.dart';
import '../../../support/tool_test_support.dart';
import '../search_test_support.dart';

const _kr = RegionCode.kr;
const _packLoad = 'kr|search_index|';

/// The names of a few enemies of both seasons of Reclamation Algorithm.
const _enemies = {
  'enemy_7004_xbdeer': '레포리비스트 숏혼',
  'enemy_7063_xbchpy': '벨벳비스트',
};

final _autochess = autochessFixtureShards(_kr);

/// The packs of the seven tools, without the one for the search.
FakePackService _ownPacks() {
  final packs = rogueAheadFixture.packs()
    ..put(_kr, medalsPack, medalsFixtureData())
    ..put(_kr, raAnchorPack, raAnchorFixtureGuide(_kr))
    ..put(_kr, galleryPack, galleryFixtureData())
    ..put(_kr, crisisPack, crisisFixtureData(_kr))
    ..put(_kr, crisisHistoryPack, crisisHistoryFixtureData(_kr))
    ..put(_kr, towerPack, towerFixtureData());
  raSandFixtureParts.forEach(
    (shard, part) => packs.put(_kr, raSandPack, part, shard: shard),
  );
  _autochess.forEach(
    (shard, data) => packs.put(_kr, autochessPack, data, shard: shard),
  );
  return packs;
}

/// What the pack for the search says of the same data, as the app reads it.
SearchData _searchData({bool medals = true}) {
  final guide = raAnchorFixtureGuide(_kr);
  final data = SearchData(
    rogue: [
      for (final topic in rogueAheadFixture.index.topics)
        SearchTheme.of(topic, rogueAheadFixture.guides[topic.id]),
    ],
    medals: medals ? SearchMedals.of(medalsFixtureData()) : null,
    anchor: SearchRaAnchor.of(
      guide,
      // The level index is not published here.
      enemyStages: SearchRaAnchor.enemyStagesOf([
        for (final stage in guide.stages) (stage, stage.enemies),
      ]),
    ),
    sand: SearchRaSand.of(
      catalogue: raSandFixtureCatalogue,
      regions: raSandFixtureRegions,
      events: raSandFixtureEvents,
    ),
    autochess: [
      for (final info in _autochess[AutochessData.indexShard]!.index!.seasons)
        SearchAutochessSeason.of(_autochess[info.id]!.season!),
    ],
    gallery: SearchGalleryStory.listOf(galleryFixtureData()),
    matrix: SearchMatrixSeason.listOf(crisisFixtureData(_kr)),
    contracts: SearchContractSeason.listOf(crisisHistoryFixtureData(_kr)),
    towers: SearchTower.listOf(towerFixtureData()),
  );
  return searchIndexPack.decode(
    jsonDecode(jsonEncode(searchIndexPack.encode(data)))
        as Map<String, Object?>,
  );
}

final _tools = [
  for (final tool in [
    rogueTool,
    medalsTool,
    raTool,
    enemiesTool,
    autochessTool,
    galleryTool,
    crisisTool,
    sssTool,
  ])
    fakeTool(tool.id),
];

List<Override> _overrides(FakePackService packs) => [
      packServiceProvider.overrideWithValue(packs),
      includeUnreleasedProvider.overrideWithValue(true),
      raSandNamesOfProvider.overrideWith(
        (ref, _) async => const RaSandNames(enemies: _enemies),
      ),
    ];

ProviderContainer _container(FakePackService packs) =>
    searchContainer(tools: _tools, overrides: _overrides(packs));

/// Everything a row shows and opens.
List<Object?> _shown(SearchHit hit) => [
      hit.id,
      hit.title,
      hit.subtitle,
      hit.code,
      hit.label,
      hit.art,
      hit.artId,
      hit.icon,
      hit.unreleasedSource,
      hit.rank,
    ];

/// The seven tools, each with texts that find something of every kind.
final _searches = {
  'rogue': [
    for (final topic in rogueAheadFixture.index.topics) ...[
      topic.name,
      rogueAheadFixture.guides[topic.id]!.operations.first.name,
      rogueAheadFixture.guides[topic.id]!.relics.last.name,
    ],
  ],
  'medals': ['훈장', '미스', '벨벳'],
  'ra': ['고깃덩이', '레포리비스트', '벨벳비스트', '포획된', '맷돌', '战后', '코어'],
  'autochess': ['염국', '의', '전략'],
  'gallery': ['1', '메인', '장'],
  'crisis': ['#1', '1', '작전', '파이라이트'],
  'sss': ['의', '보안', '구역', '파견'],
};

void main() {
  for (final MapEntry(key: sourceId, value: texts) in _searches.entries) {
    test('$sourceId finds the same in one file', () async {
      final own = _container(_ownPacks());
      final packs = _ownPacks()..put(_kr, searchIndexPack, _searchData());
      final packed = _container(packs);
      var found = 0;
      for (final text in texts) {
        final wanted = await searchHits(own, sourceId, text);
        found += wanted.length;
        expect(
          [
            for (final hit in await searchHits(packed, sourceId, text))
              _shown(hit),
          ],
          [for (final hit in wanted) _shown(hit)],
          reason: text,
        );
      }
      expect(found, isPositive);
      expect(packs.loads, [_packLoad]);
    });
  }

  test('all seven share the one file', () async {
    final packs = _ownPacks()..put(_kr, searchIndexPack, _searchData());
    final container = _container(packs);
    for (final MapEntry(key: sourceId, value: texts) in _searches.entries) {
      await searchHits(container, sourceId, texts.first);
    }
    expect(packs.loads, [_packLoad]);
  });

  test('a hidden medal stays covered', () async {
    final hidden = medalsFixtureData().medals.firstWhere(
          (medal) => medal.isHidden,
        );
    final container =
        _container(FakePackService()..put(_kr, searchIndexPack, _searchData()));
    expect(
      hitIds(await searchHits(container, 'medals', hidden.name)),
      isNot(contains(hidden.id)),
    );
  });

  test('a stored hit that is gone does not load the packs of the tool',
      () async {
    final packs = _ownPacks()..put(_kr, searchIndexPack, _searchData());
    final container = _container(packs);
    for (final (sourceId, hitId) in [
      ('rogue', '${rogueAheadFixture.index.topics.first.id}/op/gone'),
      ('medals', 'gone'),
      ('ra', 'anchor/enemy/gone'),
      ('ra', 'sand/item/gone'),
      ('autochess', '$act1/bond/gone'),
      ('gallery', 'gone'),
      ('crisis', 'matrix/gone'),
      ('sss', 'gone'),
    ]) {
      final source =
          searchSources.firstWhere((source) => source.id == sourceId);
      final find = FutureProvider((ref) => source.find(ref, hitId));
      expect(await container.read(find.future), isNull, reason: hitId);
    }
    expect(packs.loads, [_packLoad]);
  });

  test("a part the file does not have comes from the tool's own pack",
      () async {
    final packs = _ownPacks()
      ..put(_kr, searchIndexPack, _searchData(medals: false));
    final container = _container(packs);
    expect(await searchHits(container, 'medals', '벨벳'), isNotEmpty);
    expect(await searchHits(container, 'sss', '의'), isNotEmpty);
    expect(packs.loads, [_packLoad, 'kr|medals|']);
  });

  for (final reason in [
    PackUnavailableReason.network,
    PackUnavailableReason.formatMismatch,
  ]) {
    test("the tools' own packs stand in: ${reason.name}", () async {
      final packs = _ownPacks()..fail(_kr, searchIndexPack.id, reason);
      final container = _container(packs);
      expect(await searchHits(container, 'medals', '벨벳'), isNotEmpty);
      expect(packs.loads, [_packLoad, 'kr|medals|']);
    });
  }

  testWidgets('without a connection a retry asks for the one file again',
      (tester) async {
    final packs = FakePackService()
      ..put(_kr, searchIndexPack, _searchData())
      ..fail(_kr, searchIndexPack.id, PackUnavailableReason.network)
      ..fail(_kr, medalsPack.id, PackUnavailableReason.network);
    await pumpTool(
      tester,
      tool: fakeTool('x'),
      otherTools: [fakeTool(medalsTool.id)],
      overrides: [...searchOverrides(), ..._overrides(packs)],
    );
    unawaited(openSearch(tester.element(find.byType(Navigator).last)));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.descendant(
        of: find.byKey(const Key('search-field')),
        matching: find.byType(EditableText),
      ),
      '벨벳',
    );
    await tester.pump(searchDebounce);
    await tester.pumpAndSettle();
    expect(packs.loads, containsAll([_packLoad, 'kr|medals|']));

    packs.recover(_kr, searchIndexPack.id);
    await tester.tap(find.byKey(const Key('search-retry')));
    await tester.pumpAndSettle();
    expect(shownHits(tester), contains(startsWith('medals-')));
    expect(find.byKey(const Key('search-failed')), findsNothing);
  });
}
