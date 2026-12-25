import 'raw_helpers.dart';

class RawBuildingData {
  const RawBuildingData({
    this.manufactFormulas = const {},
    this.workshopFormulas = const {},
    this.chars = const {},
    this.buffs = const {},
    this.roomNames = const {},
  });

  final Map<String, RawManufactFormula> manufactFormulas;
  final Map<String, RawWorkshopFormula> workshopFormulas;

  /// Each operator's base skills, by character id.
  final Map<String, RawBuildingChar> chars;

  /// What every base skill is, by buff id.
  final Map<String, RawBuildingBuff> buffs;

  /// Room names by room id (`CONTROL`, `TRADING`, ...); rooms without a
  /// name are left out.
  final Map<String, String> roomNames;

  factory RawBuildingData.fromJson(Map<String, Object?> json) {
    return RawBuildingData(
      manufactFormulas:
          rawMapOf(json['manufactFormulas'], RawManufactFormula.fromJson),
      workshopFormulas:
          rawMapOf(json['workshopFormulas'], RawWorkshopFormula.fromJson),
      chars: rawMapOf(json['chars'], RawBuildingChar.fromJson),
      buffs: rawMapOf(json['buffs'], RawBuildingBuff.fromJson),
      roomNames: {
        for (final entry in rawMap(json['rooms']).entries)
          if (rawString(rawMap(entry.value), 'name').trim() case final name
              when name.isNotEmpty)
            entry.key: name,
      },
    );
  }
}

/// `chars[id]`: one slot per `buffChar` entry, each with the skill it holds
/// at every promotion that changes it.
class RawBuildingChar {
  const RawBuildingChar({this.slots = const []});

  final List<List<RawBuildingCharBuff>> slots;

  factory RawBuildingChar.fromJson(Map<String, Object?> json) {
    final slots = json['buffChar'];
    return RawBuildingChar(
      slots: [
        if (slots is List)
          for (final slot in slots)
            rawListOf(rawMap(slot)['buffData'], RawBuildingCharBuff.fromJson),
      ],
    );
  }
}

class RawBuildingCharBuff {
  const RawBuildingCharBuff({required this.buffId, required this.cond});

  final String buffId;

  /// The promotion and level that unlock it.
  final RawUnlockCond cond;

  factory RawBuildingCharBuff.fromJson(Map<String, Object?> json) {
    return RawBuildingCharBuff(
      buffId: rawString(json, 'buffId'),
      cond: RawUnlockCond.fromJson(rawMap(json['cond'])),
    );
  }
}

class RawBuildingBuff {
  const RawBuildingBuff({
    required this.buffName,
    this.roomType = '',
    this.description = '',
    this.buffColor = '',
  });

  final String buffName;

  /// Such as `CONTROL`.
  final String roomType;

  /// With `<@cc.*>` and `<$cc.*>` markup.
  final String description;

  /// Such as `#005752`.
  final String buffColor;

  factory RawBuildingBuff.fromJson(Map<String, Object?> json) {
    return RawBuildingBuff(
      buffName: rawString(json, 'buffName'),
      roomType: rawString(json, 'roomType'),
      description: rawString(json, 'description'),
      buffColor: rawString(json, 'buffColor'),
    );
  }
}

class RawManufactFormula {
  const RawManufactFormula({
    required this.formulaId,
    required this.itemId,
    required this.count,
    required this.weight,
    required this.costPoint,
    required this.formulaType,
    required this.buffType,
    this.costs = const [],
    this.requireRooms = const [],
  });

  final String formulaId;
  final String itemId;
  final int count;
  final int weight;
  final int costPoint;
  final String formulaType;
  final String buffType;
  final List<RawCost> costs;
  final List<RawBuildingRequireRoom> requireRooms;

  factory RawManufactFormula.fromJson(Map<String, Object?> json) {
    return RawManufactFormula(
      formulaId: rawString(json, 'formulaId'),
      itemId: rawString(json, 'itemId'),
      count: rawInt(json, 'count'),
      weight: rawInt(json, 'weight'),
      costPoint: rawInt(json, 'costPoint'),
      formulaType: rawString(json, 'formulaType'),
      buffType: rawString(json, 'buffType'),
      costs: rawListOf(json['costs'], RawCost.fromJson),
      requireRooms:
          rawListOf(json['requireRooms'], RawBuildingRequireRoom.fromJson),
    );
  }
}

class RawWorkshopFormula {
  const RawWorkshopFormula({
    required this.sortId,
    required this.formulaId,
    required this.rarity,
    required this.itemId,
    required this.count,
    required this.goldCost,
    required this.apCost,
    required this.formulaType,
    required this.buffType,
    required this.extraOutcomeRate,
    this.extraOutcomeGroup = const [],
    this.costs = const [],
    this.requireRooms = const [],
  });

  final int sortId;
  final String formulaId;
  final int rarity;
  final String itemId;
  final int count;
  final int goldCost;
  final int apCost;
  final String formulaType;
  final String buffType;
  final double extraOutcomeRate;
  final List<RawWorkshopExtraOutcome> extraOutcomeGroup;
  final List<RawCost> costs;
  final List<RawBuildingRequireRoom> requireRooms;

  factory RawWorkshopFormula.fromJson(Map<String, Object?> json) {
    return RawWorkshopFormula(
      sortId: rawInt(json, 'sortId'),
      formulaId: rawString(json, 'formulaId'),
      rarity: rawInt(json, 'rarity'),
      itemId: rawString(json, 'itemId'),
      count: rawInt(json, 'count'),
      goldCost: rawInt(json, 'goldCost'),
      apCost: rawInt(json, 'apCost'),
      formulaType: rawString(json, 'formulaType'),
      buffType: rawString(json, 'buffType'),
      extraOutcomeRate: rawDouble(json, 'extraOutcomeRate'),
      extraOutcomeGroup: rawListOf(
        json['extraOutcomeGroup'],
        RawWorkshopExtraOutcome.fromJson,
      ),
      costs: rawListOf(json['costs'], RawCost.fromJson),
      requireRooms:
          rawListOf(json['requireRooms'], RawBuildingRequireRoom.fromJson),
    );
  }
}

class RawWorkshopExtraOutcome {
  const RawWorkshopExtraOutcome({
    required this.weight,
    required this.itemId,
    required this.itemCount,
  });

  final int weight;
  final String itemId;
  final int itemCount;

  factory RawWorkshopExtraOutcome.fromJson(Map<String, Object?> json) {
    return RawWorkshopExtraOutcome(
      weight: rawInt(json, 'weight'),
      itemId: rawString(json, 'itemId'),
      itemCount: rawInt(json, 'itemCount'),
    );
  }
}

class RawBuildingRequireRoom {
  const RawBuildingRequireRoom({
    required this.roomId,
    required this.roomLevel,
    required this.roomCount,
  });

  final String roomId;
  final int roomLevel;
  final int roomCount;

  factory RawBuildingRequireRoom.fromJson(Map<String, Object?> json) {
    return RawBuildingRequireRoom(
      roomId: rawString(json, 'roomId'),
      roomLevel: rawInt(json, 'roomLevel'),
      roomCount: rawInt(json, 'roomCount'),
    );
  }
}
