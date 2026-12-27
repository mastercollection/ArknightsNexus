import 'raw_helpers.dart';

/// `recalRuneData` of `crisis_v2_table.json`: the Holographic Combat Matrix.
/// A region that does not have the mode yet lacks the block.
class RawRecalRuneData {
  const RawRecalRuneData({this.seasons = const []});

  /// In the table's order.
  final List<RawRecalRuneSeason> seasons;

  factory RawRecalRuneData.fromTable(Map<String, Object?> table) {
    final data = rawMap(table['recalRuneData']);
    return RawRecalRuneData(
      seasons: [
        for (final season in _entries(
          data['seasons'],
          RawRecalRuneSeason.fromJson,
        ))
          if (season.id.isNotEmpty) season,
      ],
    );
  }
}

class RawRecalRuneSeason {
  const RawRecalRuneSeason({
    required this.id,
    this.sortId = 0,
    this.code = '',
    this.startTs = 0,
    this.mainMedalId = '',
    this.stages = const [],
  });

  final String id;
  final int sortId;

  /// `seasonCode`: the season's number.
  final String code;
  final int startTs;
  final String mainMedalId;
  final List<RawRecalRuneStage> stages;

  factory RawRecalRuneSeason.fromJson(Map<String, Object?> json) {
    return RawRecalRuneSeason(
      id: rawString(json, 'seasonId'),
      sortId: rawInt(json, 'sortId'),
      code: rawString(json, 'seasonCode'),
      startTs: rawInt(json, 'startTs'),
      mainMedalId: rawString(json, 'mainMedalId'),
      stages: _entries(json['stages'], RawRecalRuneStage.fromJson),
    );
  }
}

class RawRecalRuneStage {
  const RawRecalRuneStage({
    required this.id,
    this.levelId = '',
    this.juniorScore = 0,
    this.seniorScore = 0,
    this.juniorMedalId = '',
    this.seniorMedalId = '',
    this.name = '',
    this.code = '',
    this.description = '',
    this.sourceName = '',
    this.seriesName = '',
    this.runes = const [],
  });

  final String id;
  final String levelId;
  final int juniorScore;
  final int seniorScore;
  final String juniorMedalId;
  final String seniorMedalId;
  final String name;
  final String code;
  final String description;
  final String sourceName;
  final String seriesName;
  final List<RawRecalRune> runes;

  factory RawRecalRuneStage.fromJson(Map<String, Object?> json) {
    return RawRecalRuneStage(
      id: rawString(json, 'stageId'),
      levelId: rawString(json, 'levelId'),
      juniorScore: rawInt(json, 'juniorMedalScore'),
      seniorScore: rawInt(json, 'seniorMedalScore'),
      juniorMedalId: rawString(json, 'juniorMedalId'),
      seniorMedalId: rawString(json, 'seniorMedalId'),
      name: rawString(json, 'levelName'),
      code: rawString(json, 'levelCode'),
      description: rawString(json, 'levelDesc'),
      sourceName: rawString(json, 'sourceName'),
      seriesName: rawString(json, 'fixedRuneSeriesName'),
      runes: _entries(json['runes'], RawRecalRune.fromJson),
    );
  }
}

/// A contract of a stage.
class RawRecalRune {
  const RawRecalRune({
    required this.id,
    this.score = 0,
    this.sortId = 0,
    this.essential = false,
    this.exclusiveGroupId,
    this.description = '',
    this.effects = const [],
  });

  final String id;
  final int score;
  final int sortId;
  final bool essential;
  final String? exclusiveGroupId;
  final String description;
  final List<RawRecalRuneEffect> effects;

  factory RawRecalRune.fromJson(Map<String, Object?> json) {
    final packed = rawMap(json['packedRune']);
    final group = rawOptString(json, 'exclusiveGroupId');
    return RawRecalRune(
      id: rawString(json, 'runeId'),
      score: rawInt(json, 'score'),
      sortId: rawInt(json, 'sortId'),
      essential: json['essential'] == true,
      exclusiveGroupId: group == null || group.isEmpty ? null : group,
      description: rawString(packed, 'description'),
      effects: rawListOf(packed['runes'], RawRecalRuneEffect.fromJson),
    );
  }
}

class RawRecalRuneEffect {
  const RawRecalRuneEffect({
    required this.key,
    this.selector = const {},
    this.blackboard = const [],
  });

  final String key;

  /// As written: masks are names (`WARRIOR`) or bit sets (22), filters are
  /// lists or null.
  final Map<String, Object?> selector;
  final List<RawBlackboard> blackboard;

  factory RawRecalRuneEffect.fromJson(Map<String, Object?> json) {
    return RawRecalRuneEffect(
      key: rawString(json, 'key'),
      selector: rawMap(json['selector']),
      blackboard: rawListOf(json['blackboard'], RawBlackboard.fromJson),
    );
  }
}

/// The values of an object keyed by id, or of a list.
List<T> _entries<T>(
  Object? value,
  T Function(Map<String, Object?> json) convert,
) =>
    value is List
        ? rawListOf(value, convert)
        : rawMapOf(value, convert).values.toList();
