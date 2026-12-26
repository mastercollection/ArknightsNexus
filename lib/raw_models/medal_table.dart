import 'raw_helpers.dart';

/// `medal_table.json`: every medal of the region and the sets some of them
/// form. Shared by the packs that show medals; what a medal is for (a tower,
/// an event, a contract) is up to them to read from [RawMedal.template] and
/// [RawMedal.params].
class RawMedalTable {
  const RawMedalTable({
    this.medals = const [],
    this.types = const {},
  });

  /// In the table's order.
  final List<RawMedal> medals;

  /// By type id (`towerMedal`), which is what [RawMedal.type] names.
  final Map<String, RawMedalType> types;

  factory RawMedalTable.fromJson(Map<String, Object?> json) {
    return RawMedalTable(
      medals: [
        for (final medal in rawListOf(json['medalList'], RawMedal.fromJson))
          if (medal.id.isNotEmpty) medal,
      ],
      types: rawMapOf(json['medalTypeData'], RawMedalType.fromJson),
    );
  }
}

class RawMedal {
  const RawMedal({
    required this.id,
    this.name = '',
    this.type = '',
    this.subType,
    this.slotId = 0,
    this.rarity = '',
    this.template = '',
    this.params = const [],
    this.obtain = '',
    this.description = '',
    this.preMedalIds = const [],
    this.advancedMedalId,
    this.originMedalId,
    this.displayTime = -1,
    this.isHidden = false,
  });

  final String id;
  final String name;

  /// A key of [RawMedalTable.types]. The regions file medals differently
  /// (SSS medals are `towerMedal` in KR and `affairsMedal` in CN), so tell a
  /// medal's subject by [template].
  final String type;

  /// `medalSubType`; only CN has it so far.
  final String? subType;

  /// Its place among the medals of its type.
  final int slotId;

  /// `T1`, `T2`, `T2D5`, `T3`.
  final String rarity;

  /// What unlocks it (`PassTower`, `PlayerLevel`, ...); empty for a medal
  /// that comes with other medals ([preMedalIds]).
  final String template;

  /// The template's arguments (`unlockParam`).
  final List<String> params;

  /// How to get it, in words (`getMethod`); a riddle for a hidden medal.
  final String obtain;
  final String description;
  final List<String> preMedalIds;

  /// The better version of this medal, and the version this one betters.
  final String? advancedMedalId;
  final String? originMedalId;

  /// Epoch seconds it appears from; -1 when it always did.
  final int displayTime;
  final bool isHidden;

  factory RawMedal.fromJson(Map<String, Object?> json) {
    return RawMedal(
      id: rawString(json, 'medalId'),
      name: rawString(json, 'medalName'),
      type: rawString(json, 'medalType'),
      subType: rawOptString(json, 'medalSubType'),
      slotId: rawInt(json, 'slotId'),
      rarity: rawString(json, 'rarity'),
      template: rawString(json, 'template'),
      params: rawStringList(json['unlockParam']),
      obtain: rawString(json, 'getMethod'),
      description: rawString(json, 'description'),
      preMedalIds: rawStringList(json['preMedalIdList']),
      advancedMedalId: rawOptString(json, 'advancedMedal'),
      originMedalId: rawOptString(json, 'originMedal'),
      displayTime: rawInt(json, 'displayTime', defaultValue: -1),
      isHidden: json['isHidden'] == true,
    );
  }
}

/// A page of the medal book.
class RawMedalType {
  const RawMedalType({
    required this.id,
    this.name = '',
    this.sortId = 0,
    this.groups = const [],
  });

  final String id;
  final String name;
  final int sortId;

  /// Empty for a type without sets.
  final List<RawMedalGroup> groups;

  factory RawMedalType.fromJson(Map<String, Object?> json) {
    return RawMedalType(
      id: rawString(json, 'medalGroupId'),
      name: rawString(json, 'medalName'),
      sortId: rawInt(json, 'sortId'),
      groups: rawListOf(json['groupData'], RawMedalGroup.fromJson),
    );
  }
}

/// A set of medals, mostly those of one event.
class RawMedalGroup {
  const RawMedalGroup({
    required this.id,
    this.name = '',
    this.description = '',
    this.medalIds = const [],
    this.sortId = 0,
  });

  final String id;
  final String name;
  final String description;
  final List<String> medalIds;
  final int sortId;

  factory RawMedalGroup.fromJson(Map<String, Object?> json) {
    return RawMedalGroup(
      id: rawString(json, 'groupId'),
      name: rawString(json, 'groupName'),
      description: rawString(json, 'groupDesc'),
      medalIds: rawStringList(json['medalId']),
      sortId: rawInt(json, 'sortId'),
    );
  }
}
