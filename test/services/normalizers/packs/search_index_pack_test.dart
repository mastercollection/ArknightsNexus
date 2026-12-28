import 'dart:convert';

import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/packs/autochess.dart';
import 'package:arknight_nexus/domain/packs/pack_spec.dart';
import 'package:arknight_nexus/domain/packs/ra_sand.dart';
import 'package:arknight_nexus/domain/packs/search_data.dart';
import 'package:arknight_nexus/services/normalizers/packs/autochess_pack.dart';
import 'package:arknight_nexus/services/normalizers/packs/crisis_history_pack.dart';
import 'package:arknight_nexus/services/normalizers/packs/crisis_pack.dart';
import 'package:arknight_nexus/services/normalizers/packs/gallery_pack.dart';
import 'package:arknight_nexus/services/normalizers/packs/medals_pack.dart';
import 'package:arknight_nexus/services/normalizers/packs/pack_registry.dart';
import 'package:arknight_nexus/services/normalizers/packs/ra_anchor_pack.dart';
import 'package:arknight_nexus/services/normalizers/packs/ra_sand_pack.dart';
import 'package:arknight_nexus/services/normalizers/packs/rogue_pack.dart';
import 'package:arknight_nexus/services/normalizers/packs/search_index_pack.dart';
import 'package:arknight_nexus/services/normalizers/packs/tower_pack.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fixtures/packs/autochess/autochess_fixture.dart';
import '../../../support/fixtures/packs/crisis/crisis_fixture.dart';
import '../../../support/fixtures/packs/crisis_history/crisis_history_fixture.dart';
import '../../../support/fixtures/packs/gallery/gallery_fixture.dart';
import '../../../support/fixtures/packs/medals/medals_fixture.dart';
import '../../../support/fixtures/packs/ra_anchor/ra_anchor_fixture.dart';
import '../../../support/fixtures/packs/ra_sand/ra_sand_fixture.dart';
import '../../../support/fixtures/packs/rogue/rogue_fixture.dart';
import '../../../support/fixtures/packs/tower/tower_fixture.dart';

void main() {
  group('the spec', () {
    test('is registered', () {
      expect(nexusPackSpecs, contains(searchIndexPack));
      expect(nexusPackSpecs, containsAll(searchIndexedPacks));
    });

    test('reads the tables and the regions of every pack it is made from', () {
      for (final pack in searchIndexedPacks) {
        expect(searchIndexPack.tables, containsAll(pack.tables));
        expect(searchIndexPack.sourceTables, containsAll(pack.sourceTables));
        for (final region in RegionCode.values) {
          expect(
            searchIndexPack.sourceRegions(region),
            containsAll(pack.sourceRegions(region)),
          );
        }
      }
      expect(
        searchIndexPack.sourceRegions(RegionCode.kr),
        [RegionCode.en, RegionCode.cn],
      );
      expect(searchIndexPack.sourceRegions(RegionCode.cn), isEmpty);
    });

    test('has the build revision that goes with those of its packs', () {
      // One of them went up: the names may have changed, so bump
      // SearchIndexPackSpec.buildRevision too, then correct this.
      expect(
        {for (final pack in searchIndexedPacks) pack.id: pack.buildRevision},
        {
          'rogue': 3,
          'rogue_guide': 3,
          'medals': 1,
          'ra_anchor': 2,
          'ra_sand': 4,
          'autochess': 3,
          'gallery': 2,
          'crisis': 1,
          'crisis_history': 1,
          'tower': 1,
        },
      );
      expect(searchIndexPack.buildRevision, 2);
    });
  });

  group('has what the pack of the tool gives', () {
    // Each input has the tables of one tool alone, so this is also what
    // becomes of a tool whose tables cannot be read: only its own part is
    // missing.
    void same(
      SearchData data,
      Object? Function(SearchData data) part,
      SearchData expected,
    ) {
      expect(part(data), isNotNull);
      expect(part(_throughJson(data)), isNotNull);
      final wanted = expected.toJson();
      final key = wanted.keys.single;
      expect(jsonEncode(data.toJson()[key]), jsonEncode(wanted[key]));
      expect(
        jsonEncode(_throughJson(data).toJson()),
        jsonEncode(data.toJson()),
      );
    }

    test('Integrated Strategies', () {
      final input = rogueFixtureInput(null, rogueFixtureTable(RegionCode.cn));
      final data = searchIndexPack.normalize(input)['']!;
      final guides = rogueGuidePack.normalize(input);
      same(
        data,
        (data) => data.rogue,
        SearchData(
          rogue: [
            for (final topic in roguePack.normalize(input)['']!.topics)
              SearchTheme.of(topic, guides[topic.id]),
          ],
        ),
      );
      expect(data.medals, isNull);
      expect(data.gallery, isNull);
      expect(
        data.rogue!.expand((theme) => theme.relics).map(
              (relic) => relic.unreleasedSource,
            ),
        containsAll([null, 'cn']),
      );
    });

    test('medals', () {
      final input = medalsInput(
        medalsFixtureTables(RegionCode.kr),
        sources: {RegionCode.cn: medalsFixtureTables(RegionCode.cn)},
      );
      same(
        searchIndexPack.normalize(input)['']!,
        (data) => data.medals,
        SearchData(medals: SearchMedals.of(medalsPack.normalize(input)['']!)),
      );
    });

    test('the gallery', () {
      final input = galleryInput(galleryFixtureTables(RegionCode.kr));
      same(
        searchIndexPack.normalize(input)['']!,
        (data) => data.gallery,
        SearchData(
          gallery: SearchGalleryStory.listOf(galleryPack.normalize(input)['']!),
        ),
      );
    });

    test('Stationary Security Service', () {
      final input = towerFixtureInput();
      same(
        searchIndexPack.normalize(input)['']!,
        (data) => data.towers,
        SearchData(towers: SearchTower.listOf(towerPack.normalize(input)['']!)),
      );
    });

    test('Stronghold Protocol, the newest season first', () {
      final input = autochessFixtureInput(RegionCode.kr);
      final shards = autochessPack.normalize(input);
      final data = searchIndexPack.normalize(input)['']!;
      same(
        data,
        (data) => data.autochess,
        SearchData(
          autochess: [
            for (final info in shards[AutochessData.indexShard]!.index!.seasons)
              SearchAutochessSeason.of(shards[info.id]!.season!),
          ],
        ),
      );
      expect(
        data.autochess!.map((season) => season.info.id),
        [act3, act2, act1],
      );
    });

    test('both modes with contracts', () {
      final crisis = crisisFixtureInput(RegionCode.tw);
      same(
        searchIndexPack.normalize(crisis)['']!,
        (data) => data.matrix,
        SearchData(
          matrix: SearchMatrixSeason.listOf(crisisPack.normalize(crisis)['']!),
        ),
      );
      final history = crisisHistoryFixtureInput(RegionCode.kr);
      same(
        searchIndexPack.normalize(history)['']!,
        (data) => data.contracts,
        SearchData(
          contracts: SearchContractSeason.listOf(
            crisisHistoryPack.normalize(history)['']!,
          ),
        ),
      );
    });

    test('Tales Within the Sand', () {
      final input = raSandFixtureInput();
      final parts = raSandPack.normalize(input);
      same(
        searchIndexPack.normalize(input)['']!,
        (data) => data.sand,
        SearchData(
          sand: SearchRaSand.of(
            catalogue: parts['items']! as RaSandCatalogue,
            regions: parts['regions']! as RaSandRegions,
            events: parts['events']! as RaSandEvents,
          ),
        ),
      );
    });

    test('Relaunch Anchor, with the enemies on the maps of its stages', () {
      final input = raAnchorFixtureInput(RegionCode.kr);
      // Without the level files the enemies would be missing.
      expect(
        () => searchIndexPack.normalize(input),
        throwsA(isA<StateError>()),
      );
      final guide = raAnchorPack.normalize(input)['']!;
      final stage = guide.stages.firstWhere(
        (stage) => stage.enemies.isEmpty && guide.levelIdsOf(stage).isNotEmpty,
      );
      final levels = _Levels({
        guide.levelIdsOf(stage).first.toLowerCase(): {
          'enemyDbRefs': [
            {'id': 'enemy_7063_xbchpy', 'useDb': true},
            {'id': 'enemy_7063_xbchpy#1', 'useDb': true},
          ],
          'waves': <Object?>[],
        },
      });
      final data = searchIndexPack.normalize(
        PackInput(
          region: input.region,
          version: input.version,
          tables: input.tables,
          sources: input.sources,
          levels: levels,
        ),
      )['']!;
      same(
        data,
        (data) => data.anchor,
        SearchData(
          anchor: SearchRaAnchor.of(
            guide,
            enemyStages: SearchRaAnchor.enemyStagesOf([
              for (final other in guide.stages)
                (
                  other,
                  other.id == stage.id ? ['enemy_7063_xbchpy'] : other.enemies,
                ),
            ]),
          ),
        ),
      );
      expect(
        data.anchor!.enemyStages['enemy_7063_xbchpy'],
        contains(stage.code),
      );
    });
  });

  test('a pack does not get a region that is not a source of its own', () {
    final input = crisisFixtureInput(RegionCode.kr);
    final cn = input.sources[RegionCode.cn]!;
    final data = searchIndexPack.normalize(
      PackInput(
        region: input.region,
        version: input.version,
        tables: input.tables,
        // The matrix is only ever taken from CN.
        sources: {RegionCode.en: cn, RegionCode.cn: cn},
      ),
    )['']!;
    expect(data.matrix!.map((season) => season.source).toSet(), {'cn'});
  });

  test('without any of the tables there is no pack', () {
    final input = medalsInput(const {});
    expect(
      () => searchIndexPack.normalize(input),
      throwsA(isA<StateError>()),
    );
  });
}

SearchData _throughJson(SearchData data) => searchIndexPack.decode(
      jsonDecode(jsonEncode(searchIndexPack.encode(data)))
          as Map<String, Object?>,
    );

class _Levels implements LevelDirectory {
  const _Levels(this._files);

  final Map<String, Map<String, Object?>> _files;

  @override
  Iterable<String> levelIds([String folder = '']) => _files.keys;

  @override
  Map<String, Object?>? read(String levelId) => _files[levelId];
}
