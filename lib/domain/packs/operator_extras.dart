/// The data of the `operator_extras` pack: the records (story sets) of the
/// operators and their Paradox Simulations, in the shards of
/// `operatorPackShardOf`.
library;

import 'archive.dart' show OperatorTextUnlock;

/// One story of an [OperatorRecordSet].
final class OperatorRecordStory {
  const OperatorRecordStory({required this.script, this.intro = ''});

  /// `storyTxt`, the path of the script: `obt/memory/story_lin_1_1`.
  final String script;

  /// The game's line about the story.
  final String intro;

  factory OperatorRecordStory.fromJson(Map<String, Object?> json) =>
      OperatorRecordStory(
        script: json['script'] as String? ?? '',
        intro: json['intro'] as String? ?? '',
      );

  Map<String, Object?> toJson() => {
        'script': script,
        if (intro.isNotEmpty) 'intro': intro,
      };
}

/// One record of an operator; three sets of the game have two stories, all
/// others one.
final class OperatorRecordSet {
  const OperatorRecordSet({
    required this.id,
    required this.name,
    this.unlock = const [],
    this.stories = const [],
    this.unreleasedSource,
  });

  /// `storySetId`, the id of the set in the story archive.
  final String id;
  final String name;

  /// What opens it; all of these have to be met.
  final List<OperatorTextUnlock> unlock;

  /// In reading order.
  final List<OperatorRecordStory> stories;

  /// The region whose tables the record is from, in its language, when the
  /// pack's region does not have it yet.
  final String? unreleasedSource;

  factory OperatorRecordSet.fromJson(Map<String, Object?> json) =>
      OperatorRecordSet(
        id: json['id'] as String? ?? '',
        name: json['name'] as String? ?? '',
        unlock: _unlocks(json['unlock']),
        stories: _list(json['stories'], OperatorRecordStory.fromJson),
        unreleasedSource: json['source'] as String?,
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        if (unlock.isNotEmpty) 'unlock': _codes(unlock),
        if (stories.isNotEmpty)
          'stories': [for (final story in stories) story.toJson()],
        if (unreleasedSource != null) 'source': unreleasedSource,
      };
}

/// An item a Paradox Simulation gives.
typedef OperatorParadoxReward = ({String itemId, int count});

/// The Paradox Simulation of an operator.
final class OperatorParadox {
  const OperatorParadox({
    required this.stageId,
    required this.levelId,
    required this.name,
    this.description = '',
    this.unlock = const [],
    this.rewards = const [],
    this.unreleasedSource,
  });

  /// `mem_lin_1`: the id of the map's picture. No stage of the stage table.
  final String stageId;

  /// The level file, as a `LevelRef` takes it.
  final String levelId;
  final String name;

  /// With the markup of a stage briefing (`<@lv.item>`).
  final String description;

  /// What opens it; all of these have to be met.
  final List<OperatorTextUnlock> unlock;
  final List<OperatorParadoxReward> rewards;

  /// As [OperatorRecordSet.unreleasedSource]. The level file is that
  /// region's too.
  final String? unreleasedSource;

  factory OperatorParadox.fromJson(Map<String, Object?> json) =>
      OperatorParadox(
        stageId: json['stage'] as String? ?? '',
        levelId: json['level'] as String? ?? '',
        name: json['name'] as String? ?? '',
        description: json['text'] as String? ?? '',
        unlock: _unlocks(json['unlock']),
        rewards: _list(
          json['rewards'],
          (reward) => (
            itemId: reward['id'] as String? ?? '',
            count: (reward['count'] as num? ?? 1).toInt(),
          ),
        ),
        unreleasedSource: json['source'] as String?,
      );

  Map<String, Object?> toJson() => {
        'stage': stageId,
        'level': levelId,
        'name': name,
        if (description.isNotEmpty) 'text': description,
        if (unlock.isNotEmpty) 'unlock': _codes(unlock),
        if (rewards.isNotEmpty)
          'rewards': [
            for (final reward in rewards)
              {'id': reward.itemId, 'count': reward.count},
          ],
        if (unreleasedSource != null) 'source': unreleasedSource,
      };
}

/// The records and the Paradox Simulation of one operator.
final class OperatorExtras {
  const OperatorExtras({this.records = const [], this.paradox});

  /// The region's own first, then those of a region ahead, each in the
  /// game's order.
  final List<OperatorRecordSet> records;
  final OperatorParadox? paradox;

  /// This without what the region does not have yet.
  OperatorExtras get released => OperatorExtras(
        records: [
          for (final record in records)
            if (record.unreleasedSource == null) record,
        ],
        paradox: paradox?.unreleasedSource == null ? paradox : null,
      );

  factory OperatorExtras.fromJson(Map<String, Object?> json) => OperatorExtras(
        records: _list(json['records'], OperatorRecordSet.fromJson),
        paradox: switch (json['paradox']) {
          final Map<Object?, Object?> paradox =>
            OperatorParadox.fromJson(Map<String, Object?>.from(paradox)),
          _ => null,
        },
      );

  Map<String, Object?> toJson() => {
        if (records.isNotEmpty)
          'records': [for (final record in records) record.toJson()],
        if (paradox case final paradox?) 'paradox': paradox.toJson(),
      };
}

/// One file of the pack: the operators `operatorPackShardOf` puts in it, by
/// id. One that has neither records nor a simulation is not listed.
final class OperatorExtrasShard {
  const OperatorExtrasShard({this.operators = const {}});

  final Map<String, OperatorExtras> operators;

  factory OperatorExtrasShard.fromJson(Map<String, Object?> json) =>
      OperatorExtrasShard(
        operators: {
          for (final MapEntry(:key, :value)
              in (json['operators']! as Map).entries)
            key as String: OperatorExtras.fromJson(
              Map<String, Object?>.from(value as Map),
            ),
        },
      );

  Map<String, Object?> toJson() => {
        'operators': {
          for (final MapEntry(:key, :value) in operators.entries)
            key: value.toJson(),
        },
      };
}

List<OperatorTextUnlock> _unlocks(Object? json) => [
      if (json is List)
        for (final code in json) OperatorTextUnlock.fromCode(code),
    ];

List<String> _codes(List<OperatorTextUnlock> unlock) => [
      for (final condition in unlock)
        if (condition.toCode() case final code?) code,
    ];

List<T> _list<T>(Object? json, T Function(Map<String, Object?> json) convert) =>
    [
      if (json is List)
        for (final entry in json)
          if (entry is Map) convert(Map<String, Object?>.from(entry)),
    ];
