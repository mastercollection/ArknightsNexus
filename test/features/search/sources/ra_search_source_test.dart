import 'package:arknight_nexus/app/providers.dart';
import 'package:arknight_nexus/core/errors/app_failure.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/packs/level_index.dart';
import 'package:arknight_nexus/domain/packs/ra_sand.dart';
import 'package:arknight_nexus/domain/packs/search_data.dart';
import 'package:arknight_nexus/features/enemies/enemies_tool.dart';
import 'package:arknight_nexus/features/ra/anchor/ra_anchor_paths.dart';
import 'package:arknight_nexus/features/ra/anchor/ra_anchor_season.dart';
import 'package:arknight_nexus/features/ra/ra_season.dart';
import 'package:arknight_nexus/features/ra/ra_tool.dart';
import 'package:arknight_nexus/features/ra/sand/ra_sand_search.dart';
import 'package:arknight_nexus/features/ra/sand/ra_sand_providers.dart';
import 'package:arknight_nexus/features/ra/sand/ra_sand_routes.dart';
import 'package:arknight_nexus/features/search/sources/ra_search_source.dart';
import 'package:arknight_nexus/features/search/sources/search_source.dart';
import 'package:arknight_nexus/features/tools/nexus_tool.dart';
import 'package:arknight_nexus/i18n/nexus_i18n.dart';
import 'package:arknight_nexus/services/level_index_service.dart';
import 'package:arknight_nexus/services/normalizers/packs/ra_anchor_pack.dart';
import 'package:arknight_nexus/services/normalizers/packs/ra_sand_pack.dart';
import 'package:arknight_nexus/services/pack_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fake_pack_service.dart';
import '../../../support/fixtures/packs/ra_anchor/ra_anchor_fixture.dart';
import '../../../support/fixtures/packs/ra_sand/ra_sand_fixture.dart';
import '../../../support/tool_test_support.dart';
import '../search_test_support.dart';

const _source = RaSearchSource();

/// The KR names of some enemies of the two seasons.
const _enemies = {
  'enemy_7004_xbdeer': '레포리비스트 숏혼',
  'enemy_7063_xbchpy': '벨벳비스트',
};

/// Both seasons published for KR.
FakePackService _packs({bool sand = true, bool anchor = true}) {
  final packs = sand ? raSandFixturePacks() : FakePackService();
  if (anchor) {
    packs.put(
      RegionCode.kr,
      raAnchorPack,
      raAnchorFixtureGuide(RegionCode.kr),
    );
  }
  return packs;
}

ProviderContainer _container({
  FakePackService? packs,
  List<NexusTool>? tools,
  List<RaSeason>? seasons,
  LevelIndexService? levels,
  List<Override> overrides = const [],
}) {
  final served = packs ?? _packs();
  return searchContainer(
    tools: tools ?? [fakeTool(raTool.id), fakeTool(enemiesTool.id)],
    overrides: [
      packServiceProvider.overrideWithValue(served),
      levelIndexServiceProvider
          .overrideWithValue(levels ?? LevelIndexService(served)),
      raSandNamesOfProvider.overrideWith(
        (ref, _) async => const RaSandNames(enemies: _enemies),
      ),
      if (seasons != null) raSeasonsProvider.overrideWithValue(seasons),
      ...overrides,
    ],
  );
}

void main() {
  test('an item of either season, each named with its season and kind',
      () async {
    final hits = await searchHits(_container(), 'ra', '고깃덩이');
    expect(hitIds(hits), [
      'anchor/item/sandbox_2_venison',
      'sand/item/sandbox_1_venison',
    ]);
    const i18n = NexusI18n(RegionCode.kr);
    expect(hits.first.subtitle, startsWith(i18n.t('ra.season.anchor')));
    expect(hits.last.subtitle, startsWith(i18n.t('ra.season.sand')));
    expect(hits.map((hit) => hit.subtitle).toSet(), hasLength(2));
    expect(
      _source.locationOf(hits.first.id),
      raAnchorItemPath('sandbox_2_venison'),
    );
    expect(
      _source.locationOf(hits.last.id),
      raSandItemPath('sandbox_1_venison'),
    );
  });

  test('what can be built has the picture of its device', () async {
    final hits = await searchHits(_container(), 'ra', '벼 모종');
    final building = hits.firstWhere(
      (hit) => hit.id == 'anchor/item/sandbox_2_building_producer_4',
    );
    expect(building.art, SearchArt.operator);
    expect(building.artId, 'trap_546_xb2fmr2');
    final recipe = hits.firstWhere((hit) => hit.id.contains('recipe'));
    expect(recipe.art, SearchArt.icon);
  });

  test('levels of a base building that share a name are one hit', () async {
    final hits = await searchHits(_container(), 'ra', '코어 에너지');
    expect(
      hitIds(hits),
      contains('anchor/item/sandbox_2_building_base_pdline_1'),
    );
    expect(hitIds(hits), isNot(contains(endsWith('pdline_2'))));
    expect(hitIds(hits), isNot(contains(endsWith('pdline_3'))));
  });

  test('the rare one of two animals with one name says so', () async {
    final hits = await searchHits(_container(), 'ra', '포획된');
    expect(hitIds(hits), [
      'sand/item/sandbox_1_animal_1',
      'sand/item/sandbox_1_animal_11',
    ]);
    expect(hits.first.subtitle, isNot(contains('섬광')));
    expect(hits.last.subtitle, endsWith('섬광'));
  });

  test("an enemy opens its season's page, or the archive where it has none",
      () async {
    final container = _container();
    final sand = await searchHits(container, 'ra', '레포리비스트 숏혼');
    expect(hitIds(sand), contains('sand/enemy/enemy_7004_xbdeer'));
    expect(
      _source.locationOf('sand/enemy/enemy_7004_xbdeer'),
      raSandEnemyPath('enemy_7004_xbdeer'),
    );
    final anchor = (await searchHits(container, 'ra', '벨벳비스트')).single;
    expect(anchor.id, 'anchor/enemy/enemy_7063_xbchpy');
    expect(anchor.subtitle, endsWith('RA-EX-1, RA-SUB-1'));
    expect(anchor.art, SearchArt.enemy);
    expect(_source.locationOf(anchor.id), enemyPath('enemy_7063_xbchpy'));
  });

  test('the maps of a stage add their enemies, and no more than three codes',
      () async {
    final hits = await searchHits(
      _container(levels: _EveryLevel('enemy_7063_xbchpy')),
      'ra',
      '벨벳비스트',
    );
    expect(hits.single.subtitle, endsWith('RA-1, RA-2, RA-5 +3'));
  });

  test("without the enemy pages, only the season's own enemies", () async {
    final container = _container(tools: [fakeTool(raTool.id)]);
    expect(await searchHits(container, 'ra', '벨벳비스트'), isEmpty);
    expect(
      hitIds(await searchHits(container, 'ra', '레포리비스트 숏혼')),
      contains('sand/enemy/enemy_7004_xbdeer'),
    );
  });

  test('events: an encounter has a page, a scene the events of its season',
      () async {
    final container = _container();
    final encounter = (await searchHits(container, 'ra', '맷돌')).single;
    expect(encounter.id, 'sand/event/questevent_main1');
    expect(encounter.subtitle, endsWith('기우'));
    expect(encounter.label, isEmpty);
    expect(
      _source.locationOf(encounter.id),
      raSandEncounterPath('questevent_main1'),
    );
    final scene = (await searchHits(container, 'ra', '战后的欢庆')).single;
    expect(scene.id, 'anchor/event/scene_afterparty_1_enter');
    expect(scene.label, 'CN 텍스트');
    expect(scene.unreleasedSource, isNull);
    expect(
      _source.locationOf(scene.id),
      raAnchorTabPath(RaAnchorTab.events),
    );
  });

  test('a scene in the language of the region has no note on it', () {
    final index = raSearchIndex(
      RaSearchData(
        anchor: SearchRaAnchor.of(raAnchorFixtureGuide(RegionCode.cn)),
      ),
      const NexusI18n(RegionCode.cn),
    );
    expect(index['anchor/event/scene_afterparty_1_enter']!.value.label, '');
  });

  test('encounters with one title show their ids', () {
    RaSandEncounter encounter(String id) => RaSandEncounter(
          id: id,
          kind: RaSandEncounterKind.values.first,
          scenes: [raSandFixtureEvents.encounters.first.scenes.first],
        );
    final index = raSearchIndex(
      RaSearchData(
        sand: SearchRaSand.of(
          events: RaSandEvents(
            encounters: [
              encounter('event_forest_1'),
              encounter('event_forest_2'),
            ],
          ),
        ),
      ),
      const NexusI18n(RegionCode.kr),
    );
    expect(
      index['sand/event/event_forest_1']!.value.subtitle,
      startsWith('event_forest_1 · '),
    );
    expect(
      index['sand/event/event_forest_2']!.value.subtitle,
      startsWith('event_forest_2 · '),
    );
  });

  test('a season that is off is not searched', () async {
    final hits = await searchHits(
      _container(seasons: const [raAnchorSeason]),
      'ra',
      '고깃덩이',
    );
    expect(hitIds(hits), ['anchor/item/sandbox_2_venison']);
  });

  test('a season that cannot be loaded leaves the other findable', () async {
    for (final (packs, id) in [
      (_packs(sand: false), 'anchor/item/sandbox_2_venison'),
      (_packs(anchor: false), 'sand/item/sandbox_1_venison'),
    ]) {
      expect(
        hitIds(await searchHits(_container(packs: packs), 'ra', '고깃덩이')),
        [id],
      );
    }
  });

  test(
      'a stored hit whose part cannot be loaded fails, one that is gone '
      'is gone', () async {
    final packs = _packs()
      ..fail(
        RegionCode.kr,
        raSandPack.id,
        PackUnavailableReason.notPublished,
      );
    final container = _container(packs: packs);
    final find = FutureProvider.family<SearchHit?, String>(_source.find);
    await expectLater(
      container.read(find('sand/item/sandbox_1_venison').future),
      throwsA(isA<PackUnavailableFailure>()),
    );
    expect(
      (await container.read(find('anchor/item/sandbox_2_venison').future))
          ?.title,
      '고깃덩이',
    );
    expect(await container.read(find('anchor/item/gone').future), isNull);
  });

  test('only with the tool', () async {
    final container = _container(
      tools: [fakeTool(raTool.id, available: false)],
    );
    expect(await searchHits(container, 'ra', '고깃덩이'), isEmpty);
  });
}

/// Has [enemyId] on every map.
class _EveryLevel extends LevelIndexService {
  _EveryLevel(this.enemyId) : super(_none);

  static final PackService _none = FakePackService();

  final String enemyId;

  @override
  Future<Map<String, LevelIndexEntry>> levels(
    RegionCode region,
    Iterable<String> levelIds,
  ) async =>
      {
        for (final levelId in levelIds)
          levelIndexKey(levelId): LevelIndexEntry(
            levelId: levelIndexKey(levelId),
            enemies: [LevelIndexEnemy(enemyId: enemyId)],
          ),
      };
}
