import 'raw_helpers.dart';

/// What the gacha pack reads of `mission_table.json`: the points' rewards of
/// the regular missions. Tolerant like the other raw models of the pack.
class RawGachaMissionTable {
  const RawGachaMissionTable({
    this.dailyPeriods = const [],
    this.dailyRewards = const [],
    this.weeklyRewards = const [],
  });

  /// `dailyMissionPeriodInfo`: which reward groups a period has. Weekdays
  /// and weekends have one each.
  final List<RawGachaMissionPeriod> dailyPeriods;

  /// `periodicalRewards`.
  final List<RawGachaMissionReward> dailyRewards;
  final List<RawGachaMissionReward> weeklyRewards;

  factory RawGachaMissionTable.fromJson(Map<String, Object?> json) {
    return RawGachaMissionTable(
      dailyPeriods: rawListOf(
        json['dailyMissionPeriodInfo'],
        RawGachaMissionPeriod.fromJson,
      ),
      dailyRewards: rawMapOf(
        json['periodicalRewards'],
        RawGachaMissionReward.fromJson,
      ).values.toList(),
      weeklyRewards: rawMapOf(
        json['weeklyRewards'],
        RawGachaMissionReward.fromJson,
      ).values.toList(),
    );
  }
}

class RawGachaMissionPeriod {
  const RawGachaMissionPeriod({
    required this.startTime,
    this.rewardGroupIds = const [],
  });

  final int startTime;
  final List<String> rewardGroupIds;

  factory RawGachaMissionPeriod.fromJson(Map<String, Object?> json) {
    return RawGachaMissionPeriod(
      startTime: rawInt(json, 'startTime'),
      rewardGroupIds: rawListOf(
        json['periodList'],
        (entry) => rawString(entry, 'rewardGroupId'),
      ),
    );
  }
}

/// What a number of mission points gives.
class RawGachaMissionReward {
  const RawGachaMissionReward({
    required this.groupId,
    this.beginTime = 0,
    this.items = const {},
  });

  final String groupId;
  final int beginTime;

  /// Item id to its number.
  final Map<String, int> items;

  factory RawGachaMissionReward.fromJson(Map<String, Object?> json) {
    final items = <String, int>{};
    for (final entry in rawListOf(json['rewards'], (entry) => entry)) {
      final id = rawString(entry, 'id');
      items[id] = (items[id] ?? 0) + rawInt(entry, 'count');
    }
    return RawGachaMissionReward(
      groupId: rawString(json, 'groupId'),
      beginTime: rawInt(json, 'beginTime'),
      items: items,
    );
  }
}
