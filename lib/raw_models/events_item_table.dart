import 'raw_helpers.dart';

/// What the event packs read of `item_table.json`: the name, icon and kind
/// of each item.
class RawEventsItemTable {
  const RawEventsItemTable({this.items = const {}});

  final Map<String, RawEventsItem> items;

  factory RawEventsItemTable.fromJson(Map<String, Object?> json) {
    return RawEventsItemTable(
      items: rawMapOf(json['items'], RawEventsItem.fromJson),
    );
  }
}

class RawEventsItem {
  const RawEventsItem({
    required this.itemId,
    this.name = '',
    this.iconId = '',
    this.rarity = 0,
    this.itemType = '',
    this.classifyType = '',
  });

  final String itemId;
  final String name;
  final String iconId;

  /// 1 to 6 (`TIER_3` is 3).
  final int rarity;

  /// `MATERIAL`, `ACTIVITY_ITEM`, `CARD_EXP`, ...
  final String itemType;

  /// `MATERIAL` for what operators are raised with.
  final String classifyType;

  factory RawEventsItem.fromJson(Map<String, Object?> json) {
    return RawEventsItem(
      itemId: rawString(json, 'itemId'),
      name: rawString(json, 'name'),
      iconId: rawString(json, 'iconId'),
      rarity: rawEnumInt(json, 'rarity', prefix: 'TIER_'),
      itemType: rawString(json, 'itemType'),
      classifyType: rawString(json, 'classifyType'),
    );
  }
}
