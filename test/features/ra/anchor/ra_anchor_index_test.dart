import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/features/ra/anchor/ra_anchor_index.dart';
import 'package:arknight_nexus/features/ra/anchor/ra_anchor_paths.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fixtures/packs/ra_anchor/ra_anchor_fixture.dart';

void main() {
  final index = RaAnchorIndex(raAnchorFixtureGuide(RegionCode.kr));
  final guide = index.guide;

  test('names are the region\'s, an unknown id stays an id', () {
    expect(index.nameOf('sandbox_2_wood'), '목재');
    expect(index.nameOf('nothing'), 'nothing');
    expect(index.item('nothing'), isNull);
    expect(index.stage('nothing'), isNull);
    expect(index.stageByCode('RA-5')?.id, 'sandbox_2_05');
  });

  test('a chain is the same from each of its levels', () {
    const ids = [
      'sandbox_2_building_base_pdline_1',
      'sandbox_2_building_base_pdline_2',
      'sandbox_2_building_base_pdline_3',
    ];
    for (final id in ids) {
      expect(index.chainOf(id).map((level) => level.itemId), ids, reason: id);
    }
    expect(index.chainOf('sandbox_2_wood'), isEmpty);
    expect(
      index.chains.map((chain) => chain.first.itemId),
      [
        'sandbox_2_building_base_pdline_1',
        'sandbox_2_building_base_pdline_9',
        'sandbox_2_building_base_path_1',
      ],
    );
  });

  test('what an item is made from and good for', () {
    expect(
      index.processesMaking('sandbox_2_plank').single.id,
      'sandbox_2_p_plank_wood',
    );
    expect(
      index.processesTaking('sandbox_2_wood').single.outputId,
      'sandbox_2_plank',
    );
    expect(
      index.blueprintMaking('sandbox_2_building_infrastructure_1')?.itemId,
      'sandbox_2_recipe_infrastructure_1',
    );
    expect(
      index.blueprintsTaking('sandbox_2_wood').map((e) => e.outputId),
      contains('sandbox_2_building_process_1'),
    );
    expect(
      index.dishesTaking('sandbox_2_venison').single.itemId,
      'sandbox_2_food_1',
    );
    expect(
      index.upgradesTaking('sandbox_2_basegoldEx').single.itemId,
      'sandbox_2_building_base_pdline_3',
    );
    expect(
      index.tasksTaking('sandbox_2_wood').map((task) => task.id),
      contains('quest_stage01_1'),
    );
  });

  test('drops leave out rows that give none', () {
    final gold = index.dropsOf('sandbox_2_gold');
    expect(gold, isNotEmpty);
    for (final (_, row) in gold) {
      expect(row.count, greaterThan(0));
    }
    expect(
      index.dropsOf('sandbox_2_venison').single.$1.sourceId,
      'enemy_7004_xbdeer',
    );
  });

  test('the maps of a stage, and those that are a guess', () {
    final scenario = index.stage('sandbox_2_05')!;
    expect(index.mapsOf(scenario), hasLength(6));
    expect(index.hasInferredMaps(scenario), isFalse);

    final frontier = index.stage('sandbox_2_20')!;
    expect(index.mapsOf(frontier), guide.pools[frontier.poolId]);
    expect(index.hasInferredMaps(frontier), isFalse);

    // The table names no pool for it: every pool's maps, each once.
    final last = index.stage('sandbox_2_23')!;
    expect(index.hasInferredMaps(last), isTrue);
    expect(
      index.mapsOf(last).toSet(),
      {for (final pool in guide.pools.values) ...pool},
    );
    expect(index.mapsOf(last).toSet(), hasLength(index.mapsOf(last).length));

    expect(index.stageOfMap('s2_0501')?.code, 'RA-5');
  });

  test('scenes that read the same are one', () {
    // The fixture has the first one twice under two ids.
    expect(guide.scenes, hasLength(3));
    expect(
      index.scenesByTitle.map((title, all) => MapEntry(title, all.length)),
      {'战后的欢庆': 1, '树？虫！': 1},
    );
  });

  test('a search finds by every word, in names of either language', () {
    expect(
      index.search(guide.items, '목재').map((item) => item.id),
      contains('sandbox_2_wood'),
    );
    expect(
      index.search(guide.items, '에너지 목재').map((item) => item.name).toSet(),
      {'목재 에너지 전환 장치'},
    );
    // By what goes in.
    expect(index.search(guide.processes, '목재').single.outputId, isNotNull);
    expect(index.search(guide.stages, 'ra-5').single.id, 'sandbox_2_05');
    expect(index.search(guide.stages, '守护').single.id, 'sandbox_2_05');
    expect(index.search(guide.items, '  '), hasLength(guide.items.length));
    expect(index.search(guide.items, 'zzz'), isEmpty);
  });

  test('a search says how much each tab has', () {
    final counts = index.countsOf('RA-5');
    expect(counts.keys, RaAnchorTab.values);
    expect(counts[RaAnchorTab.items], 0);
    expect(counts[RaAnchorTab.stages], 1);
    expect(index.countsOf('zzz').values, everyElement(0));
  });

  test('the address of a tab reads back', () {
    for (final tab in RaAnchorTab.values) {
      final uri = Uri.parse(raAnchorTabPath(tab));
      expect(uri.path, raAnchorPath);
      expect(RaAnchorTab.parse(uri.queryParameters['tab']), tab);
    }
    expect(RaAnchorTab.parse('nothing'), RaAnchorTab.items);
    expect(RaAnchorTab.parse(null), RaAnchorTab.items);
  });
}
