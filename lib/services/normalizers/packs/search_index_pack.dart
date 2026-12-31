import '../../../data_sources/region_code.dart';
import '../../../domain/packs/level_index.dart';
import '../../../domain/packs/pack_spec.dart';
import '../../../domain/packs/autochess.dart';
import '../../../domain/packs/ra_anchor.dart';
import '../../../domain/packs/ra_sand.dart';
import '../../../domain/packs/search_data.dart';
import '../../../raw_models/level_index_level.dart';
import 'autochess_pack.dart';
import 'crisis_history_pack.dart';
import 'crisis_pack.dart';
import 'gallery_pack.dart';
import 'level_index_pack.dart';
import 'medals_pack.dart';
import 'ra_anchor_pack.dart';
import 'ra_sand_pack.dart';
import 'rogue_pack.dart';
import 'tower_pack.dart';

/// The packs the search index is made from.
const List<PackSpec<Object?>> searchIndexedPacks = [
  roguePack,
  rogueGuidePack,
  medalsPack,
  raAnchorPack,
  raSandPack,
  autochessPack,
  galleryPack,
  crisisPack,
  crisisHistoryPack,
  towerPack,
];

/// What the search finds in the tools that have packs of their own, in one
/// file: the first search would load all of those packs otherwise, a megabyte
/// for names it needs a tenth of. See [SearchData].
///
/// The builder may copy those packs instead of building them, so this one
/// normalizes the tables again with their specs.
const searchIndexPack = SearchIndexPackSpec();

final class SearchIndexPackSpec extends PackSpec<SearchData> {
  const SearchIndexPackSpec();

  @override
  String get id => 'search_index';

  @override
  int get formatVersion => 1;

  /// Bump it with the build revision of a pack in [searchIndexedPacks] as
  /// well: a fix there may change a name here. `search_index_pack_test.dart`
  /// has the revisions this one was built with.
  @override
  int get buildRevision => 2;

  @override
  List<String> get tables => {
        for (final pack in searchIndexedPacks) ...pack.tables,
      }.toList();

  @override
  List<RegionCode> sourceRegions(RegionCode region) {
    final wanted = {
      for (final pack in searchIndexedPacks) ...pack.sourceRegions(region),
    };
    return [
      for (final source in aheadRegionsOf(region))
        if (wanted.remove(source)) source,
      ...wanted,
    ];
  }

  @override
  List<String> get sourceTables => {
        for (final pack in searchIndexedPacks) ...pack.sourceTables,
      }.toList();

  /// For the enemies on the maps of Relaunch Anchor.
  @override
  bool get needsLevels => true;

  @override
  Map<String, SearchData> normalize(PackInput input) {
    Map<String, T>? packed<T>(PackSpec<T> pack) {
      try {
        return pack.normalize(_inputOf(pack, input));
      } catch (_) {
        // The build of the pack itself reports it.
        return null;
      }
    }

    final themes = packed(roguePack)?['']?.topics;
    final guides = packed(rogueGuidePack);
    final sand = packed(raSandPack);
    final autochess = packed(autochessPack);
    final data = SearchData(
      rogue: themes == null || guides == null
          ? null
          : [
              for (final theme in themes)
                SearchTheme.of(theme, guides[theme.id]),
            ],
      medals: switch (packed(medalsPack)?['']) {
        null => null,
        final medals => SearchMedals.of(medals),
      },
      anchor: _anchorOf(packed(raAnchorPack)?[''], input.levels),
      sand: sand == null
          ? null
          : SearchRaSand.of(
              catalogue: sand[RaSandShard.items.name] as RaSandCatalogue?,
              regions: sand[RaSandShard.regions.name] as RaSandRegions?,
              events: sand[RaSandShard.events.name] as RaSandEvents?,
            ),
      autochess: autochess == null ? null : _autochessOf(autochess),
      gallery: switch (packed(galleryPack)?['']) {
        null => null,
        final gallery => SearchGalleryStory.listOf(gallery),
      },
      matrix: switch (packed(crisisPack)?['']) {
        null => null,
        final crisis => SearchMatrixSeason.listOf(crisis),
      },
      contracts: switch (packed(crisisHistoryPack)?['']) {
        null => null,
        final history => SearchContractSeason.listOf(history),
      },
      towers: switch (packed(towerPack)?['']) {
        null => null,
        final towers => SearchTower.listOf(towers),
      },
    );
    if (data.isEmpty) {
      throw StateError('No pack to search in for ${input.region.value}');
    }
    return {'': data};
  }

  static SearchRaAnchor? _anchorOf(
    RaAnchorGuide? guide,
    LevelDirectory? levels,
  ) {
    if (guide == null || levels == null) {
      return null;
    }
    return SearchRaAnchor.of(
      guide,
      enemyStages: SearchRaAnchor.enemyStagesOf([
        for (final stage in guide.stages)
          (
            stage,
            stage.enemies.isNotEmpty
                ? stage.enemies
                : {
                    for (final levelId in guide.levelIdsOf(stage))
                      ..._enemiesOf(levelIndexKey(levelId), levels),
                  },
          ),
      ]),
    );
  }

  /// The enemies the level index lists for the level [key].
  static Iterable<String> _enemiesOf(String key, LevelDirectory levels) {
    final json = levels.read(key);
    final level = json == null ? null : RawIndexLevel.tryParse(json);
    return level == null
        ? const []
        : [for (final enemy in indexLevel(key, level).enemies) enemy.enemyId];
  }

  static List<SearchAutochessSeason> _autochessOf(
    Map<String, AutochessData> shards,
  ) =>
      [
        for (final info in shards[AutochessData.indexShard]?.index?.seasons ??
            const <AutochessSeasonInfo>[])
          if (shards[info.id]?.season case final season?)
            SearchAutochessSeason.of(season),
      ];

  /// [input] as [pack] would get it on its own.
  static PackInput _inputOf(PackSpec<Object?> pack, PackInput input) =>
      PackInput(
        region: input.region,
        version: input.version,
        tables: input.tables,
        sources: {
          for (final source in pack.sourceRegions(input.region))
            if (input.sources[source] case final tables?) source: tables,
        },
      );

  @override
  Map<String, Object?> encode(SearchData data) => data.toJson();

  @override
  SearchData decode(Map<String, Object?> json) => SearchData.fromJson(json);
}
