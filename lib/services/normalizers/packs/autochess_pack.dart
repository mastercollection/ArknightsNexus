import '../../../core/errors/app_failure.dart';
import '../../../data_sources/region_code.dart';
import '../../../domain/packs/autochess.dart';
import '../../../domain/packs/pack_spec.dart';
import '../../../raw_models/autochess_table.dart';
import 'autochess/autochess_normalizer.dart';

/// The seasons of the Stronghold Protocol; see [AutochessData].
const autochessPack = AutochessPackSpec();

const _activityTable = 'activity_table.json';
const _characterTable = 'character_table.json';
const _patchTable = 'char_patch_table.json';
const _itemTable = 'item_table.json';
const _stageTable = 'stage_table.json';

final class AutochessPackSpec extends PackSpec<AutochessData> {
  const AutochessPackSpec();

  @override
  String get id => 'autochess';

  @override
  int get formatVersion => 1;

  /// 2: the enemies that stand in for others, and which equipment is used up.
  /// 3: the enemies of every season in the index.
  @override
  int get buildRevision => 3;

  @override
  List<String> get tables => const [
        _activityTable,
        _characterTable,
        _patchTable,
        _itemTable,
        _stageTable,
      ];

  /// A season runs in one region long before the others.
  @override
  List<RegionCode> sourceRegions(RegionCode region) => aheadRegionsOf(region);

  @override
  Map<String, AutochessData> normalize(PackInput input) {
    final own = _tableOf(input.tables);
    if (own == null) {
      throw const ParseFailure('Missing table', source: _activityTable);
    }
    final names = _namesOf(input.tables);
    final seasons = <String, AutochessSeason>{};

    void addSeasons(
      RawAutochessTable table, {
      RegionCode? region,
      RawAutochessNames? sourceNames,
    }) {
      for (final id in table.seasons.keys) {
        final info = seasons.containsKey(id)
            ? null
            : autochessSeasonInfo(id, table, unreleasedSource: region?.value);
        if (info != null) {
          seasons[id] = normalizeAutochessSeason(
            info,
            table,
            names: names,
            sourceNames: sourceNames,
          );
        }
      }
    }

    addSeasons(own);
    for (final MapEntry(key: region, value: source) in input.sources.entries) {
      if (_tableOf(source.tables) case final table?) {
        addSeasons(
          table,
          region: region,
          sourceNames: _namesOf(source.tables),
        );
      }
    }
    if (seasons.isEmpty) {
      throw const ParseFailure(
        'No Stronghold Protocol season',
        source: _activityTable,
      );
    }
    final infos = [for (final season in seasons.values) season.info]
      ..sort((a, b) => b.startTime.compareTo(a.startTime));
    return {
      AutochessData.indexShard: AutochessData(
        index: AutochessIndex(
          seasons: infos,
          foes: {
            for (final info in infos)
              info.id: AutochessFoes.of(seasons[info.id]!),
          },
        ),
      ),
      for (final MapEntry(:key, :value) in seasons.entries)
        key: AutochessData(season: value),
    };
  }

  static RawAutochessTable? _tableOf(
    Map<String, Map<String, Object?>> tables,
  ) {
    final json = tables[_activityTable];
    return json == null ? null : RawAutochessTable.fromJson(json);
  }

  static RawAutochessNames _namesOf(
    Map<String, Map<String, Object?>> tables,
  ) =>
      RawAutochessNames(
        characters: tables[_characterTable] ?? const {},
        patches: tables[_patchTable] ?? const {},
        items: tables[_itemTable] ?? const {},
        stages: tables[_stageTable] ?? const {},
      );

  @override
  Map<String, Object?> encode(AutochessData data) => data.toJson();

  @override
  AutochessData decode(Map<String, Object?> json) =>
      AutochessData.fromJson(json);
}
