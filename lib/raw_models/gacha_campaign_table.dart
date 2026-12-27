import 'raw_helpers.dart';

/// What the gacha pack reads of `campaign_table.json` (Annihilation).
class RawGachaCampaignTable {
  const RawGachaCampaignTable({this.ladderFee = 0, this.missionFee = 0});

  /// What the kill counts of every operation add to the weekly limit once
  /// (`campaigns[].breakLadders[].breakFeeAdd`).
  final int ladderFee;

  /// The same of the missions (`campaignMissions[].breakFeeAdd`).
  final int missionFee;

  factory RawGachaCampaignTable.fromJson(Map<String, Object?> json) {
    int fees(Iterable<int> values) =>
        values.fold(0, (sum, value) => sum + value);
    return RawGachaCampaignTable(
      ladderFee: fees(
        rawMapOf(
          json['campaigns'],
          (entry) => fees(
            rawListOf(
              entry['breakLadders'],
              (ladder) => rawInt(ladder, 'breakFeeAdd'),
            ),
          ),
        ).values,
      ),
      missionFee: fees(
        rawMapOf(
          json['campaignMissions'],
          (entry) => rawInt(entry, 'breakFeeAdd'),
        ).values,
      ),
    );
  }
}
