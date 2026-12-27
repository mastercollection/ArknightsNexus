import 'raw_helpers.dart';

/// `crisis_table.json`: the seasons of the Contingency Contract that count a
/// risk level.
List<RawContractSeason> rawRiskSeasons(Map<String, Object?> table) => [
      for (final season
          in rawListOf(table['seasonInfo'], RawContractSeason.fromJson))
        if (season.id.isNotEmpty) season,
    ];

/// `seasonInfoDataMap` of `crisis_v2_table.json`: the seasons that count a
/// score.
List<RawContractSeason> rawScoredSeasons(Map<String, Object?> table) => [
      for (final season in rawMapOf(
        table['seasonInfoDataMap'],
        RawContractSeason.fromJson,
      ).values)
        if (season.id.isNotEmpty) season,
    ];

/// `scoreLevelToAppraiseDataMap` of `crisis_v2_table.json`: by the score a
/// rating starts at, its name without `RANK_`.
Map<int, String> rawContractRatings(Map<String, Object?> table) => {
      for (final MapEntry(:key, :value) in rawMapOf(
        table['scoreLevelToAppraiseDataMap'],
        (entry) => rawString(entry, 'appraiseType'),
      ).entries)
        if (int.tryParse(key) case final from? when value.isNotEmpty)
          from: value.startsWith('RANK_') ? value.substring(5) : value,
    };

class RawContractSeason {
  const RawContractSeason({
    required this.id,
    this.name = '',
    this.startTs = 0,
    this.endTs = 0,
    this.medalGroupId,
  });

  final String id;
  final String name;
  final int startTs;
  final int endTs;

  /// The set of its medals in `medal_table.json`; null for season #0.
  final String? medalGroupId;

  factory RawContractSeason.fromJson(Map<String, Object?> json) {
    return RawContractSeason(
      id: rawString(json, 'seasonId'),
      name: rawString(json, 'name'),
      startTs: rawInt(json, 'startTs'),
      endTs: rawInt(json, 'endTs'),
      medalGroupId: rawOptString(json, 'medalGroupId'),
    );
  }
}
