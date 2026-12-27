import 'raw_helpers.dart';

/// What the gacha pack reads of `gamedata_const.json`.
class RawGachaConstTable {
  const RawGachaConstTable({
    this.pullOrundum = 0,
    this.primeOrundum = 0,
    this.annihilationBase = 0,
  });

  /// `advancedGachaCrystalCost`.
  final int pullOrundum;

  /// `diamondToShdRate`.
  final int primeOrundum;

  /// `initCampaignTotalFee`: the weekly orundum of an account that has not
  /// raised it yet.
  final int annihilationBase;

  factory RawGachaConstTable.fromJson(Map<String, Object?> json) {
    return RawGachaConstTable(
      pullOrundum: rawInt(json, 'advancedGachaCrystalCost'),
      primeOrundum: rawInt(json, 'diamondToShdRate'),
      annihilationBase: rawInt(json, 'initCampaignTotalFee'),
    );
  }
}
