import '../../../core/errors/app_failure.dart';
import '../../../domain/packs/crisis_history.dart';
import '../../../domain/packs/pack_spec.dart';
import '../../../raw_models/crisis_history_seasons.dart';
import '../../../raw_models/medal_table.dart';
import '../game_text.dart';

/// The seasons of the Contingency Contract; see [CrisisHistoryData].
const crisisHistoryPack = CrisisHistoryPackSpec();

const _riskTable = 'crisis_table.json';
const _scoredTable = 'crisis_v2_table.json';
const _medalTable = 'medal_table.json';

final class CrisisHistoryPackSpec extends PackSpec<CrisisHistoryData> {
  const CrisisHistoryPackSpec();

  @override
  String get id => 'crisis_history';

  @override
  int get formatVersion => 1;

  @override
  List<String> get tables => const [_riskTable, _scoredTable, _medalTable];

  @override
  Map<String, CrisisHistoryData> normalize(PackInput input) {
    final risk = input.tables[_riskTable] ?? const {};
    final scored = input.tables[_scoredTable] ?? const {};
    final medals = _Medals(
      RawMedalTable.fromJson(input.tables[_medalTable] ?? const {}),
    );
    final seasons = [
      for (final season in rawRiskSeasons(risk))
        _season(season, ContractSeriesKind.risk, medals),
      for (final season in rawScoredSeasons(scored))
        _season(season, ContractSeriesKind.scored, medals),
    ];
    if (seasons.isEmpty) {
      throw const ParseFailure(
        '$_riskTable and $_scoredTable have no season',
        source: _riskTable,
      );
    }
    seasons.sort((a, b) => b.start.compareTo(a.start));
    final ratings = [
      for (final MapEntry(key: from, value: name)
          in rawContractRatings(scored).entries)
        ContractRating(name: name, from: from),
    ]..sort((a, b) => a.from.compareTo(b.from));
    return {'': CrisisHistoryData(seasons: seasons, ratings: ratings)};
  }

  @override
  Map<String, Object?> encode(CrisisHistoryData data) => data.toJson();

  @override
  CrisisHistoryData decode(Map<String, Object?> json) =>
      CrisisHistoryData.fromJson(json);
}

/// The region's medals, by what a season asks for.
final class _Medals {
  _Medals(RawMedalTable table)
      : _byId = {for (final medal in table.medals) medal.id: medal},
        _groups = {
          for (final type in table.types.values)
            for (final group in type.groups) group.id: group.medalIds,
        },
        _advanced = {
          for (final medal in table.medals)
            if (medal.originMedalId case final origin?) origin: medal,
        };

  final Map<String, RawMedal> _byId;
  final Map<String, List<String>> _groups;

  /// By the medal they better. They are in no group.
  final Map<String, RawMedal> _advanced;

  /// The medals of the set [groupId], each with its advanced version.
  List<RawMedal> ofGroup(String? groupId) => [
        for (final id in _groups[groupId] ?? const <String>[])
          if (_byId[id] case final medal?) ...[
            medal,
            if (_advanced[id] case final advanced?) advanced,
          ],
      ];
}

ContractSeason _season(
  RawContractSeason season,
  ContractSeriesKind kind,
  _Medals table,
) {
  final medals = table.ofGroup(season.medalGroupId);
  return ContractSeason(
    id: season.id,
    kind: kind,
    number: int.tryParse(_number.firstMatch(season.id)?[1] ?? '') ?? 0,
    name: gameText(season.name).trim(),
    start: season.startTs,
    end: season.endTs,
    maps: contractMapsOf(medals),
    medals: [
      for (final medal in medals)
        ContractMedal(
          id: medal.id,
          name: gameText(medal.name).trim(),
          obtain: gameText(medal.obtain).trim(),
          description: gameText(medal.description).trim(),
          riskLevel: _riskLevelOf(medal),
          needs: medal.preMedalIds.length,
          advanced: medal.originMedalId != null,
        ),
    ],
  );
}

/// `rune_season_12_1`, `crisis_v2_season_5_1`: the last part is always 1.
final _number = RegExp(r'season_(\d+)');

/// `unlockParam`: the season, the maps, how many of them, the risk level.
const _riskTemplate = 'CrisisStageScoreSome';

/// The season, the map, the risk level, the deadline.
const _riskInTimeTemplate = 'CrisisStageScoreBeforeTime';

/// The season, the map, the categories, the score of all of them.
const _scoreTemplate = 'CrisisV2DimScoreTotal';

/// The medals whose second parameter names maps, joined with `;`; what is
/// done there may follow after a `^`.
const _mapTemplates = {
  _riskTemplate,
  _riskInTimeTemplate,
  _scoreTemplate,
  'CrisisV2DimScoreSome',
  'CrisisV2NodeSome',
};

/// The medals that are only for the season's main map.
const _mainMapTemplates = {_riskInTimeTemplate, _scoreTemplate};

/// The maps the medals of a season name, the main one first.
List<ContractMap> contractMapsOf(Iterable<RawMedal> medals) {
  final maps = <String, ContractMap>{};
  for (final medal in medals) {
    if (!_mapTemplates.contains(medal.template) || medal.params.length < 2) {
      continue;
    }
    for (final part in medal.params[1].split(';')) {
      final name = part.split('^').first.trim();
      if (name.isEmpty) {
        continue;
      }
      final map = ContractMap.named(
        name,
        isMain: _mainMapTemplates.contains(medal.template),
      );
      if (map.isMain || !maps.containsKey(map.id)) {
        maps[map.id] = map;
      }
    }
  }
  return [
    for (final map in maps.values)
      if (map.isMain) map,
    for (final map in maps.values)
      if (!map.isMain) map,
  ];
}

int? _riskLevelOf(RawMedal medal) => switch (medal) {
      RawMedal(template: _riskTemplate, params: [_, _, _, final level]) =>
        int.tryParse(level),
      RawMedal(template: _riskInTimeTemplate, params: [_, _, final level, _]) =>
        int.tryParse(level),
      _ => null,
    };
