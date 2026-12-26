import 'raw_helpers.dart';

/// The parts of `activity_table.json` the event packs read.
class RawEventsActivityTable {
  const RawEventsActivityTable({
    this.basicInfo = const {},
    this.zoneToActivity = const {},
    this.activityItems = const {},
    this.themes = const [],
    this.missions = const [],
    this.missionGroups = const {},
    this.details = const {},
  });

  /// Every event of the region, by event id.
  final Map<String, RawEventBasicInfo> basicInfo;

  /// Zone id to the event that owns the zone now. A rerun takes the zones
  /// over from its original.
  final Map<String, String> zoneToActivity;

  /// Event id to the ids of the items that only exist for it (currencies,
  /// tokens, clues).
  final Map<String, List<String>> activityItems;
  final List<RawEventTheme> themes;
  final List<RawEventMission> missions;

  /// Mission group id (the event id) to the ids of its missions, in the
  /// table's order.
  final Map<String, List<String>> missionGroups;

  /// `activity.<TYPE>.<event id>`: what only that kind of event has, as the
  /// table gives it, by event id.
  final Map<String, Map<String, Object?>> details;

  factory RawEventsActivityTable.fromJson(Map<String, Object?> json) {
    final details = <String, Map<String, Object?>>{};
    for (final byId in rawMap(json['activity']).values) {
      for (final MapEntry(:key, :value) in rawMap(byId).entries) {
        if (value is Map) {
          details[key] = rawMap(value);
        }
      }
    }
    return RawEventsActivityTable(
      basicInfo: rawMapOf(json['basicInfo'], RawEventBasicInfo.fromJson),
      zoneToActivity: {
        for (final MapEntry(:key, :value)
            in rawMap(json['zoneToActivity']).entries)
          if (value is String) key: value,
      },
      activityItems: {
        for (final MapEntry(:key, :value)
            in rawMap(json['activityItems']).entries)
          key: rawStringList(value),
      },
      themes: rawListOf(json['actThemes'], RawEventTheme.fromJson),
      missions: rawListOf(json['missionData'], RawEventMission.fromJson),
      missionGroups: {
        for (final group in rawListOf(json['missionGroup'], (json) => json))
          rawString(group, 'id'): rawStringList(group['missionIds']),
      },
      details: details,
    );
  }
}

class RawEventBasicInfo {
  const RawEventBasicInfo({
    required this.id,
    this.type = '',
    this.displayType = '',
    this.name = '',
    this.startTime = 0,
    this.endTime = 0,
    this.rewardEndTime = 0,
    this.hasStage = false,
    this.isReplicate = false,
  });

  final String id;

  /// `TYPE_ACT9D0`, `MINISTORY`, `CHECKIN_ONLY`, `BOSS_RUSH`, ...: the
  /// screen the game shows the event with.
  final String type;

  /// `SIDESTORY`, `MINISTORY`, `BRANCHLINE` or `NONE`. Recent side stories
  /// with a screen of their own say `NONE`.
  final String displayType;
  final String name;

  /// Epoch seconds.
  final int startTime;
  final int endTime;

  /// Until when rewards can be claimed and the shop stays open.
  final int rewardEndTime;
  final bool hasStage;

  /// Whether this is a rerun.
  final bool isReplicate;

  factory RawEventBasicInfo.fromJson(Map<String, Object?> json) {
    return RawEventBasicInfo(
      id: rawString(json, 'id'),
      type: rawString(json, 'type'),
      displayType: rawString(json, 'displayType'),
      name: rawString(json, 'name'),
      startTime: rawInt(json, 'startTime'),
      endTime: rawInt(json, 'endTime'),
      rewardEndTime: rawInt(json, 'rewardEndTime'),
      hasStage: json['hasStage'] == true,
      isReplicate: json['isReplicate'] == true,
    );
  }
}

/// An entry of `actThemes`: the banner of an event or of a season of a
/// permanent mode on the home screen, with the dates its parts open.
class RawEventTheme {
  const RawEventTheme({
    required this.funcId,
    this.id = '',
    this.type = '',
    this.startTs = 0,
    this.endTs = 0,
    this.timeNodes = const [],
  });

  /// The banner's own id (`dis_rogue_6`).
  final String id;

  /// `ACTIVITY`, `ACTIVITY_COMP` and `MAINLINE` for events; `ROGUELIKE`,
  /// `CRISIS`, `CRISISV2` and `SANDBOX_PERM` for the modes.
  final String type;

  /// The event id (for the `ACTIVITY` themes), else the id of what the mode
  /// opens (`rogue_6_entry_display_1`).
  final String funcId;

  /// Epoch seconds.
  final int startTs;
  final int endTs;
  final List<RawEventTimeNode> timeNodes;

  factory RawEventTheme.fromJson(Map<String, Object?> json) {
    return RawEventTheme(
      id: rawString(json, 'id'),
      type: rawString(json, 'type'),
      funcId: rawString(json, 'funcId'),
      startTs: rawInt(json, 'startTs'),
      endTs: rawInt(json, 'endTs'),
      timeNodes: rawListOf(json['timeNodes'], RawEventTimeNode.fromJson),
    );
  }
}

class RawEventTimeNode {
  const RawEventTimeNode({required this.title, required this.ts});

  final String title;

  /// Epoch seconds.
  final int ts;

  factory RawEventTimeNode.fromJson(Map<String, Object?> json) {
    return RawEventTimeNode(
      title: rawString(json, 'title'),
      ts: rawInt(json, 'ts'),
    );
  }
}

class RawEventMission {
  const RawEventMission({
    required this.id,
    this.sortId = 0,
    this.description = '',
    this.missionGroup = '',
    this.rewards = const [],
  });

  final String id;
  final int sortId;
  final String description;

  /// The event id.
  final String missionGroup;
  final List<RawEventReward> rewards;

  factory RawEventMission.fromJson(Map<String, Object?> json) {
    return RawEventMission(
      id: rawString(json, 'id'),
      sortId: rawInt(json, 'sortId'),
      description: rawString(json, 'description'),
      missionGroup: rawString(json, 'missionGroup'),
      rewards: rawListOf(json['rewards'], RawEventReward.fromJson),
    );
  }
}

/// `{type, id, count}` as every reward list of the event tables has it.
class RawEventReward {
  const RawEventReward({
    required this.type,
    required this.id,
    this.count = 0,
  });

  /// `ACTIVITY_ITEM`, `MATERIAL`, `CHAR`, `FURN`, `DIAMOND_SHD`, ...
  final String type;
  final String id;
  final int count;

  factory RawEventReward.fromJson(Map<String, Object?> json) {
    return RawEventReward(
      type: rawString(json, 'type'),
      id: rawString(json, 'id'),
      count: rawInt(json, 'count'),
    );
  }
}
