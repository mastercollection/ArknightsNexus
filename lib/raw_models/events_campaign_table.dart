import 'events_activity_table.dart';
import 'events_stage_table.dart';
import 'raw_helpers.dart';

/// The parts of `campaign_table.json` (Annihilation) the event pack reads.
class RawEventsCampaignTable {
  const RawEventsCampaignTable({
    this.campaigns = const {},
    this.zoneNames = const {},
    this.rotations = const [],
  });

  /// By stage id.
  final Map<String, RawEventsCampaign> campaigns;

  /// `campaignZones`: zone id to the name of the region it stands for.
  final Map<String, String> zoneNames;

  /// `campaignRotateStageOpenTimes`: when each rotating operation is the
  /// open one.
  final List<RawEventsCampaignRotation> rotations;

  factory RawEventsCampaignTable.fromJson(Map<String, Object?> json) {
    return RawEventsCampaignTable(
      campaigns: rawMapOf(json['campaigns'], RawEventsCampaign.fromJson),
      zoneNames: {
        for (final MapEntry(:key, :value)
            in rawMap(json['campaignZones']).entries)
          if (value is Map)
            if (value['name'] case final String name when name.isNotEmpty)
              key: name,
      },
      rotations: rawListOf(
        json['campaignRotateStageOpenTimes'],
        RawEventsCampaignRotation.fromJson,
      ),
    );
  }
}

class RawEventsCampaign {
  const RawEventsCampaign({required this.stageId, this.ladders = const []});

  final String stageId;

  /// `breakLadders`: the reward of each kill count reached for the first
  /// time.
  final List<RawEventsBreakLadder> ladders;

  factory RawEventsCampaign.fromJson(Map<String, Object?> json) {
    return RawEventsCampaign(
      stageId: rawString(json, 'stageId'),
      ladders: rawListOf(json['breakLadders'], RawEventsBreakLadder.fromJson),
    );
  }
}

class RawEventsBreakLadder {
  const RawEventsBreakLadder({required this.killCnt, this.rewards = const []});

  final int killCnt;
  final List<RawEventReward> rewards;

  factory RawEventsBreakLadder.fromJson(Map<String, Object?> json) {
    return RawEventsBreakLadder(
      killCnt: rawInt(json, 'killCnt'),
      rewards: rawListOf(json['rewards'], RawEventReward.fromJson),
    );
  }
}

class RawEventsCampaignRotation {
  const RawEventsCampaignRotation({
    required this.stageId,
    required this.window,
  });

  final String stageId;
  final RawEventsWindow window;

  factory RawEventsCampaignRotation.fromJson(Map<String, Object?> json) {
    return RawEventsCampaignRotation(
      stageId: rawString(json, 'stageId'),
      window: RawEventsWindow.fromJson(json),
    );
  }
}
