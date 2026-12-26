import 'events_activity_table.dart';
import 'events_stage_table.dart';
import 'raw_helpers.dart';

/// The parts of `retro_table.json` (the permanent records of past events)
/// the event pack reads.
class RawEventsRetroTable {
  const RawEventsRetroTable({
    this.zoneToRetro = const {},
    this.retroActs = const {},
    this.trails = const {},
    this.stages = const {},
  });

  /// Zone id (`permanent_sidestory_1_zone1`) to record id.
  final Map<String, String> zoneToRetro;
  final Map<String, RawEventsRetroAct> retroActs;

  /// By record id.
  final Map<String, RawEventsRetroTrail> trails;

  /// The stages as the record has them: the ids of `stage_table`, with the
  /// record's zone and drops.
  final Map<String, RawEventsStage> stages;

  factory RawEventsRetroTable.fromJson(Map<String, Object?> json) {
    return RawEventsRetroTable(
      zoneToRetro: {
        for (final MapEntry(:key, :value)
            in rawMap(json['zoneToRetro']).entries)
          if (value is String) key: value,
      },
      retroActs: rawMapOf(json['retroActList'], RawEventsRetroAct.fromJson),
      trails: rawMapOf(json['retroTrailList'], RawEventsRetroTrail.fromJson),
      stages: rawMapOf(json['stageList'], RawEventsStage.fromJson),
    );
  }
}

class RawEventsRetroAct {
  const RawEventsRetroAct({
    required this.retroId,
    this.type = '',
    this.linkedActIds = const [],
    this.startTime = 0,
    this.trailStartTime = 0,
    this.name = '',
  });

  final String retroId;

  /// `SIDESTORY` or `BRANCHLINE`.
  final String type;

  /// The event's runs: the first run and its rerun.
  final List<String> linkedActIds;

  /// When the record opened, in epoch seconds.
  final int startTime;
  final int trailStartTime;
  final String name;

  factory RawEventsRetroAct.fromJson(Map<String, Object?> json) {
    return RawEventsRetroAct(
      retroId: rawString(json, 'retroId'),
      type: rawString(json, 'type'),
      linkedActIds: rawStringList(json['linkedActId']),
      startTime: rawInt(json, 'startTime'),
      trailStartTime: rawInt(json, 'trailStartTime'),
      name: rawString(json, 'name'),
    );
  }
}

/// The star rewards of a record.
class RawEventsRetroTrail {
  const RawEventsRetroTrail({
    required this.retroId,
    this.rewards = const [],
    this.relatedChar,
  });

  final String retroId;
  final List<RawEventsTrailReward> rewards;

  /// The operator the event gave.
  final String? relatedChar;

  factory RawEventsRetroTrail.fromJson(Map<String, Object?> json) {
    return RawEventsRetroTrail(
      retroId: rawString(json, 'retroId'),
      rewards: rawListOf(
        json['trailRewardList'],
        RawEventsTrailReward.fromJson,
      ),
      relatedChar: rawOptString(json, 'relatedChar'),
    );
  }
}

class RawEventsTrailReward {
  const RawEventsTrailReward({required this.starCount, required this.reward});

  final int starCount;
  final RawEventReward reward;

  factory RawEventsTrailReward.fromJson(Map<String, Object?> json) {
    return RawEventsTrailReward(
      starCount: rawInt(json, 'starCount'),
      reward: RawEventReward.fromJson(rawMap(json['rewardItem'])),
    );
  }
}
