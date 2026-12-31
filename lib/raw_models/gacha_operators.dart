import 'raw_helpers.dart';

/// What the gacha pack reads of `character_table.json`.
class RawGachaCharacter {
  const RawGachaCharacter({
    required this.name,
    required this.rarity,
    this.obtainApproach = '',
    this.kernel = false,
    this.obtainable = true,
    this.profession = '',
  });

  final String name;

  /// 1 to 6.
  final int rarity;

  /// `itemObtainApproach`, in the region's language.
  final String obtainApproach;

  /// `classicPotentialItemId` is set for the kernel operators.
  final bool kernel;
  final bool obtainable;
  final String profession;

  /// Operators a player can own; the table also has summons, devices and
  /// the characters of single modes.
  bool get isOperator =>
      obtainable && profession != 'TOKEN' && profession != 'TRAP';

  factory RawGachaCharacter.fromJson(Map<String, Object?> json) {
    return RawGachaCharacter(
      name: rawString(json, 'name').trim(),
      rarity: rawEnumInt(json, 'rarity', prefix: 'TIER_'),
      obtainApproach: rawString(json, 'itemObtainApproach').trim(),
      kernel: rawString(json, 'classicPotentialItemId').isNotEmpty,
      obtainable: json['isNotObtainable'] != true,
      profession: rawString(json, 'profession'),
    );
  }

  static Map<String, RawGachaCharacter> table(Map<String, Object?> json) =>
      rawMapOf(json, RawGachaCharacter.fromJson);
}

/// `uniEquipGetTime` of every operator's INITIAL module
/// (`uniequip_table.json`), in seconds since 1970.
Map<String, int> rawGachaModuleTimes(Map<String, Object?> uniequipTable) {
  final times = <String, int>{};
  for (final value in rawMap(uniequipTable['equipDict']).values) {
    final entry = rawMap(value);
    if (entry['type'] != 'INITIAL') {
      continue;
    }
    final id = rawString(entry, 'charId');
    final time = rawInt(entry, 'uniEquipGetTime');
    if (id.isNotEmpty && time > 0) {
      times[id] = time;
    }
  }
  return times;
}
