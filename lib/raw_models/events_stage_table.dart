import 'raw_helpers.dart';

/// The parts of `stage_table.json` the event pack reads: the stages with
/// what they drop, when each opens and the story sets of the events.
class RawEventsStageTable {
  const RawEventsStageTable({
    this.stages = const {},
    this.stageValidInfo = const {},
    this.storySets = const [],
  });

  /// In the table's order, which is the order the game lists them in.
  final Map<String, RawEventsStage> stages;

  /// When a stage is open, by stage id.
  final Map<String, RawEventsWindow> stageValidInfo;
  final List<RawEventsStorySet> storySets;

  factory RawEventsStageTable.fromJson(Map<String, Object?> json) {
    return RawEventsStageTable(
      stages: rawMapOf(json['stages'], RawEventsStage.fromJson),
      stageValidInfo:
          rawMapOf(json['stageValidInfo'], RawEventsWindow.fromJson),
      storySets: rawMapOf(
        json['storylineStorySets'],
        RawEventsStorySet.fromJson,
      ).values.toList(),
    );
  }
}

/// A stage as `stage_table.stages` and `retro_table.stageList` give it.
class RawEventsStage {
  const RawEventsStage({
    required this.stageId,
    this.zoneId = '',
    this.code = '',
    this.difficulty = '',
    this.diffGroup = '',
    this.levelId,
    this.apCost = 0,
    this.isStoryOnly = false,
    this.drops = const [],
  });

  final String stageId;
  final String zoneId;
  final String code;

  /// `NORMAL`, `FOUR_STAR` (Challenge Mode) or `SIX_STAR`.
  final String difficulty;

  /// `EASY` and `TOUGH` for the Story and Adverse Environment copies of a
  /// main story stage; `NORMAL`, `ALL` or `NONE` for the stage itself.
  final String diffGroup;
  final String? levelId;

  /// The sanity a clear costs; -1 for a stage paid with tickets.
  final int apCost;

  /// A stage a player picks from the zone's map: not the Challenge Mode of
  /// a stage and not its copy in another environment.
  bool get isBaseStage =>
      difficulty == 'NORMAL' && diffGroup != 'EASY' && diffGroup != 'TOUGH';

  /// A stage of the Adverse Environment, mostly the copy of another one.
  bool get isAdverse => difficulty == 'NORMAL' && diffGroup == 'TOUGH';
  final bool isStoryOnly;

  /// `stageDropInfo.displayDetailRewards`.
  final List<RawEventsDrop> drops;

  factory RawEventsStage.fromJson(Map<String, Object?> json) {
    return RawEventsStage(
      stageId: rawString(json, 'stageId'),
      zoneId: rawString(json, 'zoneId'),
      code: rawString(json, 'code'),
      difficulty: rawString(json, 'difficulty'),
      diffGroup: rawString(json, 'diffGroup'),
      levelId: rawOptString(json, 'levelId'),
      apCost: rawInt(json, 'apCost'),
      isStoryOnly: json['isStoryOnly'] == true,
      drops: rawListOf(
        rawMap(json['stageDropInfo'])['displayDetailRewards'],
        RawEventsDrop.fromJson,
      ),
    );
  }
}

class RawEventsDrop {
  const RawEventsDrop({
    required this.type,
    required this.id,
    this.dropType = '',
    this.occPercent = '',
  });

  final String type;
  final String id;

  /// `NORMAL` (the stage's own drop), `SPECIAL` (its rare extra),
  /// `ADDITIONAL` (the side drops every stage has), `COMPLETE` (the first
  /// clear with three stars) or `ONCE` (the first clear).
  final String dropType;

  /// How often it drops: `ALWAYS`, `ALMOST`, `USUAL`, `OFTEN` or
  /// `SOMETIMES`.
  final String occPercent;

  factory RawEventsDrop.fromJson(Map<String, Object?> json) {
    return RawEventsDrop(
      type: rawString(json, 'type'),
      id: rawString(json, 'id'),
      dropType: rawString(json, 'dropType'),
      occPercent: rawString(json, 'occPercent'),
    );
  }
}

/// `{startTs, endTs}` in epoch seconds; `endTs` is -1 for "never closes".
class RawEventsWindow {
  const RawEventsWindow({this.startTs = 0, this.endTs = -1});

  final int startTs;
  final int endTs;

  factory RawEventsWindow.fromJson(Map<String, Object?> json) {
    return RawEventsWindow(
      startTs: rawInt(json, 'startTs'),
      endTs: rawInt(json, 'endTs', defaultValue: -1),
    );
  }
}

/// An entry of `storylineStorySets`: how the story archive files an event.
class RawEventsStorySet {
  const RawEventsStorySet({
    this.type = '',
    this.activityId,
    this.coreRewardType = '',
    this.coreRewardId,
    this.description,
    this.reopenActivityId,
    this.retroId,
  });

  /// `MAINLINE`, `SS` (side stories and intermezzi) or `COLLECT`
  /// (vignettes).
  final String type;

  /// `relevantActivityId`: the event's first run.
  final String? activityId;

  /// `CHAR`, `CHAR_SKIN` or `NONE`.
  final String coreRewardType;
  final String? coreRewardId;

  /// The archive's blurb of the story.
  final String? description;

  /// The rerun, when the event had one.
  final String? reopenActivityId;

  /// Its permanent record, when it has one.
  final String? retroId;

  factory RawEventsStorySet.fromJson(Map<String, Object?> json) {
    final ss = rawMap(json['ssData']);
    final collect = rawMap(json['collectData']);
    return RawEventsStorySet(
      type: rawString(json, 'storySetType'),
      activityId: rawOptString(json, 'relevantActivityId'),
      coreRewardType: rawString(json, 'coreRewardType'),
      coreRewardId: rawOptString(json, 'coreRewardId'),
      description: rawOptString(ss, 'desc') ?? rawOptString(collect, 'desc'),
      reopenActivityId: rawOptString(ss, 'reopenActivityId'),
      retroId: rawOptString(ss, 'retroActivityId'),
    );
  }
}
