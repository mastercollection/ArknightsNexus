import 'raw_helpers.dart';

/// What the item extras pack reads of `item_table.json`.
class RawItemExtrasTable {
  const RawItemExtrasTable({
    this.items = const {},
    this.shopNames = const {},
    this.packs = const {},
    this.apSupplies = const {},
    this.furnitureSets = const {},
    this.timeLimits = const {},
    this.operators = const {},
  });

  /// Every item, with its shops and vouchers.
  final Map<String, RawItemExtrasItem> items;

  /// `itemShopNameDict`.
  final Map<String, String> shopNames;

  /// `itemPackInfos`: the contents by pack id.
  final Map<String, List<RawItemExtrasStack>> packs;
  final Map<String, RawItemExtrasApSupply> apSupplies;

  /// `uniCollectionInfo`: the furniture ids by set id.
  final Map<String, List<RawItemExtrasStack>> furnitureSets;

  /// `itemTimeLimit`.
  final Map<String, int> timeLimits;

  /// Item id to operator id, from `fullPotentialCharacters` (keyed by
  /// operator), `activityPotentialCharacters` and `favorCharacters` (keyed
  /// by item).
  final Map<String, String> operators;

  factory RawItemExtrasTable.fromJson(Map<String, Object?> json) {
    final operators = <String, String>{};
    void link(String itemId, String operatorId) {
      if (itemId.isNotEmpty && operatorId.isNotEmpty) {
        operators[itemId] = operatorId;
      }
    }

    for (final entry in rawMap(json['fullPotentialCharacters']).entries) {
      link(rawString(rawMap(entry.value), 'itemId'), entry.key);
    }
    for (final characters in [
      rawMap(json['activityPotentialCharacters']),
      rawMap(json['favorCharacters']),
    ]) {
      for (final entry in characters.entries) {
        link(entry.key, rawString(rawMap(entry.value), 'charId'));
      }
    }
    return RawItemExtrasTable(
      items: rawMapOf(json['items'], RawItemExtrasItem.fromJson),
      shopNames: {
        for (final MapEntry(:key, :value)
            in rawMap(json['itemShopNameDict']).entries)
          if (value != null && '$value'.isNotEmpty) key: '$value',
      },
      packs: {
        for (final MapEntry(:key, :value)
            in rawMap(json['itemPackInfos']).entries)
          key: rawListOf(
            rawMap(value)['content'],
            RawItemExtrasStack.fromJson,
          ),
      },
      apSupplies: rawMapOf(json['apSupplies'], RawItemExtrasApSupply.fromJson),
      furnitureSets: {
        for (final MapEntry(:key, :value)
            in rawMap(json['uniCollectionInfo']).entries)
          key: rawListOf(
            rawMap(value)['uniqueItem'],
            RawItemExtrasStack.fromJson,
          ),
      },
      timeLimits: {
        for (final MapEntry(:key, :value)
            in rawMap(json['itemTimeLimit']).entries)
          if (value is num) key: value.toInt(),
      },
      operators: operators,
    );
  }
}

class RawItemExtrasItem {
  const RawItemExtrasItem({this.shops = const [], this.voucherIds = const []});

  final List<RawItemExtrasShop> shops;

  /// The vouchers the item can be chosen with.
  final List<String> voucherIds;

  factory RawItemExtrasItem.fromJson(Map<String, Object?> json) {
    return RawItemExtrasItem(
      shops: rawListOf(json['shopRelateInfoList'], RawItemExtrasShop.fromJson),
      voucherIds: rawListOf(
        json['voucherRelateList'],
        (entry) => rawString(entry, 'voucherId'),
      ),
    );
  }
}

class RawItemExtrasShop {
  const RawItemExtrasShop({required this.shopType, this.startTs = 0});

  final String shopType;

  /// Epoch seconds.
  final int startTs;

  factory RawItemExtrasShop.fromJson(Map<String, Object?> json) {
    return RawItemExtrasShop(
      shopType: rawString(json, 'shopType'),
      startTs: rawInt(json, 'startTs'),
    );
  }
}

class RawItemExtrasStack {
  const RawItemExtrasStack({required this.id, this.count = 0});

  final String id;
  final int count;

  factory RawItemExtrasStack.fromJson(Map<String, Object?> json) {
    return RawItemExtrasStack(
      id: rawString(json, 'id'),
      count: rawInt(json, 'count'),
    );
  }
}

class RawItemExtrasApSupply {
  const RawItemExtrasApSupply({this.ap = 0, this.hasTs = false});

  final int ap;

  /// Whether a copy carries an expiry time.
  final bool hasTs;

  factory RawItemExtrasApSupply.fromJson(Map<String, Object?> json) {
    return RawItemExtrasApSupply(
      ap: rawInt(json, 'ap'),
      hasTs: json['hasTs'] == true,
    );
  }
}
