import 'raw_helpers.dart';

/// The parts of `handbook_info_table.json` the `operator_extras` pack reads.
class RawOperatorExtrasTable {
  const RawOperatorExtrasTable({
    this.records = const {},
    this.paradoxes = const {},
  });

  /// The story sets (`handbookAvgList`) of the operators that have any.
  final Map<String, List<RawOperatorRecordSet>> records;

  /// `handbookStageData` by operator id.
  final Map<String, RawOperatorParadox> paradoxes;

  factory RawOperatorExtrasTable.fromJson(Map<String, Object?> json) {
    final handbook = {
      for (final MapEntry(:key, :value) in rawMap(json['handbookDict']).entries)
        if (key.startsWith('char_')) key: rawMap(value),
    };
    return RawOperatorExtrasTable(
      records: {
        for (final MapEntry(:key, :value) in handbook.entries)
          if (rawListOf(
            value['handbookAvgList'],
            RawOperatorRecordSet.fromJson,
          )
              case final sets when sets.isNotEmpty)
            key: sets,
      },
      paradoxes: rawMapOf(
        json['handbookStageData'],
        RawOperatorParadox.fromJson,
      ),
    );
  }
}

/// One condition of an `unlockParam` list: all of them must hold.
class RawOperatorExtrasUnlock {
  const RawOperatorExtrasUnlock({this.type = '', this.params = const []});

  /// `AWAKE` (elite, level) or `FAVOR` (trust in percent).
  final String type;
  final List<String> params;

  factory RawOperatorExtrasUnlock.fromJson(Map<String, Object?> json) {
    return RawOperatorExtrasUnlock(
      type: rawString(json, 'unlockType'),
      params: [
        for (final key in const ['unlockParam1', 'unlockParam2'])
          if (rawString(json, key) case final value when value.isNotEmpty)
            value,
      ],
    );
  }
}

/// A set of an operator's stories.
class RawOperatorRecordSet {
  const RawOperatorRecordSet({
    this.id = '',
    this.name = '',
    this.sort = 0,
    this.unlocks = const [],
    this.stories = const [],
  });

  final String id;
  final String name;
  final int sort;
  final List<RawOperatorExtrasUnlock> unlocks;
  final List<RawOperatorRecordStory> stories;

  factory RawOperatorRecordSet.fromJson(Map<String, Object?> json) {
    return RawOperatorRecordSet(
      id: rawString(json, 'storySetId'),
      name: rawString(json, 'storySetName'),
      sort: rawInt(json, 'sortId'),
      unlocks: rawListOf(
        json['unlockParam'],
        RawOperatorExtrasUnlock.fromJson,
      ),
      stories: rawListOf(json['avgList'], RawOperatorRecordStory.fromJson),
    );
  }
}

/// One story of a set.
class RawOperatorRecordStory {
  const RawOperatorRecordStory({
    this.sort = 0,
    this.intro = '',
    this.script = '',
  });

  final int sort;
  final String intro;

  /// `storyTxt`: `obt/memory/story_lin_1_1`.
  final String script;

  factory RawOperatorRecordStory.fromJson(Map<String, Object?> json) {
    return RawOperatorRecordStory(
      sort: rawInt(json, 'storySort'),
      intro: rawString(json, 'storyIntro'),
      script: rawString(json, 'storyTxt'),
    );
  }
}

/// The Paradox Simulation of an operator.
class RawOperatorParadox {
  const RawOperatorParadox({
    this.stageId = '',
    this.levelId = '',
    this.name = '',
    this.description = '',
    this.unlocks = const [],
    this.rewards = const [],
  });

  /// `mem_lin_1`; in no stage table.
  final String stageId;

  /// `Obt/Memory/level_memory_lin_1`.
  final String levelId;
  final String name;
  final String description;
  final List<RawOperatorExtrasUnlock> unlocks;
  final List<RawCost> rewards;

  factory RawOperatorParadox.fromJson(Map<String, Object?> json) {
    return RawOperatorParadox(
      stageId: rawString(json, 'stageId'),
      levelId: rawString(json, 'levelId'),
      name: rawString(json, 'name'),
      description: rawString(json, 'description'),
      unlocks: rawListOf(
        json['unlockParam'],
        RawOperatorExtrasUnlock.fromJson,
      ),
      rewards: rawListOf(json['rewardItem'], RawCost.fromJson),
    );
  }
}
