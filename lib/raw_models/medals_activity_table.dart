import 'raw_helpers.dart';

/// `basicInfo` of `activity_table.json`, as far as it is about medals: the
/// events that give some, in the table's order.
List<RawMedalEvent> rawMedalEvents(Map<String, Object?> json) {
  return [
    for (final event
        in rawMapOf(json['basicInfo'], RawMedalEvent.fromJson).values)
      if (event.id.isNotEmpty &&
          (event.groupId != null || event.ungroupedMedalIds.isNotEmpty))
        event,
  ];
}

class RawMedalEvent {
  const RawMedalEvent({
    required this.id,
    this.name = '',
    this.startTime = 0,
    this.isReplicate = false,
    this.groupId,
    this.ungroupedMedalIds = const [],
  });

  final String id;
  final String name;
  final int startTime;
  final bool isReplicate;

  /// `medalGroupId`: the set of the event, shared with its rerun.
  final String? groupId;

  /// The medals of an event without a set.
  final List<String> ungroupedMedalIds;

  factory RawMedalEvent.fromJson(Map<String, Object?> json) {
    final groupId = rawOptString(json, 'medalGroupId');
    return RawMedalEvent(
      id: rawString(json, 'id'),
      name: rawString(json, 'name'),
      startTime: rawInt(json, 'startTime'),
      isReplicate: json['isReplicate'] == true,
      groupId: groupId == null || groupId.isEmpty ? null : groupId,
      ungroupedMedalIds: rawStringList(json['ungroupedMedalIds']),
    );
  }
}
