import 'events_stage_table.dart';
import 'raw_helpers.dart';

/// The parts of `zone_table.json` the event pack reads.
class RawEventsZoneTable {
  const RawEventsZoneTable({
    this.zones = const {},
    this.zoneValidInfo = const {},
  });

  final Map<String, RawEventsZone> zones;

  /// When an event zone is open, by zone id.
  final Map<String, RawEventsWindow> zoneValidInfo;

  factory RawEventsZoneTable.fromJson(Map<String, Object?> json) {
    return RawEventsZoneTable(
      zones: rawMapOf(json['zones'], RawEventsZone.fromJson),
      zoneValidInfo: rawMapOf(json['zoneValidInfo'], RawEventsWindow.fromJson),
    );
  }
}

class RawEventsZone {
  const RawEventsZone({
    required this.zoneId,
    this.type = '',
    this.nameFirst,
    this.nameSecond,
  });

  final String zoneId;

  /// `ACTIVITY`, `SIDESTORY`, `BRANCHLINE`, `CLIMB_TOWER`, `CAMPAIGN`, ...
  final String type;
  final String? nameFirst;

  /// The name an event zone shows (its part of the event).
  final String? nameSecond;

  /// [nameFirst] and [nameSecond] as one line; null when the zone has
  /// neither.
  String? get name {
    final parts = [
      for (final part in [nameFirst, nameSecond])
        if (part != null && part.trim().isNotEmpty) part.trim(),
    ];
    return parts.isEmpty ? null : parts.join(' ');
  }

  factory RawEventsZone.fromJson(Map<String, Object?> json) {
    return RawEventsZone(
      zoneId: rawString(json, 'zoneID'),
      type: rawString(json, 'type'),
      nameFirst: rawOptString(json, 'zoneNameFirst'),
      nameSecond: rawOptString(json, 'zoneNameSecond'),
    );
  }
}
