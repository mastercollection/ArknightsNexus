import 'raw_helpers.dart';

class RawZoneTable {
  const RawZoneTable({this.zones = const {}, this.weeklyOpenDays = const {}});

  final Map<String, RawZoneEntry> zones;

  /// `weeklyAdditionInfo` `daysOfWeek`: the days a supply zone is open, by
  /// zone id, 1 (Monday) to 7 (Sunday).
  final Map<String, List<int>> weeklyOpenDays;

  factory RawZoneTable.fromJson(Map<String, Object?> json) {
    return RawZoneTable(
      zones: rawMapOf(json['zones'], RawZoneEntry.fromJson),
      weeklyOpenDays: {
        for (final entry in rawMap(json['weeklyAdditionInfo']).entries)
          if (rawMap(entry.value)['daysOfWeek'] case final List days)
            entry.key: [
              for (final day in days)
                if (day is num) day.toInt(),
            ],
      },
    );
  }
}

class RawZoneEntry {
  const RawZoneEntry({
    required this.zoneId,
    required this.zoneIndex,
    required this.type,
    this.zoneNameFirst,
    this.zoneNameSecond,
  });

  final String zoneId;
  final int zoneIndex;

  /// `MAINLINE`, `ACTIVITY`, `SIDESTORY`, `WEEKLY`, `CAMPAIGN`, ...
  final String type;

  /// Such as `Episode 1`.
  final String? zoneNameFirst;

  /// Such as `Evil Time Part 2`.
  final String? zoneNameSecond;

  factory RawZoneEntry.fromJson(Map<String, Object?> json) {
    return RawZoneEntry(
      zoneId: rawString(json, 'zoneID'),
      zoneIndex: rawInt(json, 'zoneIndex'),
      type: rawString(json, 'type'),
      zoneNameFirst: rawOptString(json, 'zoneNameFirst'),
      zoneNameSecond: rawOptString(json, 'zoneNameSecond'),
    );
  }
}
