/// A certificate shop that sells an item.
final class ItemShopOffer {
  const ItemShopOffer({required this.shopId, required this.startTime});

  /// Key into [ItemExtras.shopNames] (`EPGS_SHOP`).
  final String shopId;

  /// From when the table's entry counts, in epoch seconds. Can lie ahead:
  /// the table names the next additions early. A past time is no start of
  /// sale, the oldest materials all carry the same one of 2025.
  final int startTime;

  bool isOpenAt(int epochSeconds) => startTime <= epochSeconds;

  factory ItemShopOffer.fromJson(Object? json) {
    final list = json! as List;
    return ItemShopOffer(
      shopId: list[0] as String,
      startTime: (list[1] as num).toInt(),
    );
  }

  List<Object?> toJson() => [shopId, startTime];
}

/// What a pack holds.
final class ItemPackContents {
  const ItemPackContents({this.items = const [], this.otherCount = 0});

  final List<ItemPackEntry> items;

  /// Rewards the item table does not name (stickers, magazine pages, a
  /// profile picture).
  final int otherCount;

  factory ItemPackContents.fromJson(Object? json) {
    final map = json! as Map;
    return ItemPackContents(
      items: _list(map['items'], ItemPackEntry.fromJson),
      otherCount: (map['other'] as num?)?.toInt() ?? 0,
    );
  }

  Map<String, Object?> toJson() => {
        if (items.isNotEmpty)
          'items': [for (final item in items) item.toJson()],
        if (otherCount != 0) 'other': otherCount,
      };
}

final class ItemPackEntry {
  const ItemPackEntry({required this.itemId, required this.count});

  final String itemId;
  final int count;

  factory ItemPackEntry.fromJson(Object? json) {
    final list = json! as List;
    return ItemPackEntry(
      itemId: list[0] as String,
      count: (list[1] as num).toInt(),
    );
  }

  List<Object?> toJson() => [itemId, count];
}

/// What a sanity item restores.
final class ItemSanitySupply {
  const ItemSanitySupply({required this.sanity, this.expires = false});

  final int sanity;

  /// Whether every copy has an expiry date.
  final bool expires;

  factory ItemSanitySupply.fromJson(Object? json) {
    final list = json! as List;
    return ItemSanitySupply(
      sanity: (list[0] as num).toInt(),
      expires: list.length > 1 && list[1] == 1,
    );
  }

  List<Object?> toJson() => [sanity, if (expires) 1];
}

/// A piece of a furniture set. Furniture is no item of the item table, so
/// it carries its name.
final class FurniturePiece {
  const FurniturePiece({required this.name, this.count = 1});

  final String name;
  final int count;

  factory FurniturePiece.fromJson(Object? json) {
    final list = json! as List;
    return FurniturePiece(
      name: list[0] as String,
      count: list.length > 1 ? (list[1] as num).toInt() : 1,
    );
  }

  List<Object?> toJson() => [name, if (count != 1) count];
}

/// The `item_extras` pack: what the item table says about items beyond the
/// rows of the region snapshot. Every map is keyed by item id.
final class ItemExtras {
  ItemExtras({
    this.shopNames = const {},
    this.shops = const {},
    this.packs = const {},
    this.vouchers = const {},
    this.sanity = const {},
    this.furniture = const {},
    this.validDays = const {},
    this.operators = const {},
  });

  /// The game's name of each certificate shop, by shop id.
  final Map<String, String> shopNames;

  /// The shops that sell an item for certificates.
  final Map<String, List<ItemShopOffer>> shops;

  /// The contents of the packs.
  final Map<String, ItemPackContents> packs;

  /// The vouchers an item can be chosen with, by the item; [choicesOf] is
  /// the other way round.
  final Map<String, List<String>> vouchers;

  final Map<String, ItemSanitySupply> sanity;

  /// The pieces of the furniture sets.
  final Map<String, List<FurniturePiece>> furniture;

  /// The table's `itemTimeLimit`: a number without a unit. All of them are
  /// 180, which is read as days.
  final Map<String, int> validDays;

  /// The operator a potential or trust item is for. The item table names it
  /// for the few items whose id does not (`p_char_002_amiya` does).
  final Map<String, String> operators;

  late final Map<String, List<String>> _choices = () {
    final choices = <String, List<String>>{};
    for (final MapEntry(key: itemId, value: ids) in vouchers.entries) {
      for (final id in ids) {
        (choices[id] ??= []).add(itemId);
      }
    }
    return choices;
  }();

  late final Map<String, List<String>> _packsOf = () {
    final packsOf = <String, List<String>>{};
    for (final MapEntry(key: packId, value: contents) in packs.entries) {
      for (final entry in contents.items) {
        final ids = packsOf[entry.itemId] ??= [];
        if (!ids.contains(packId)) {
          ids.add(packId);
        }
      }
    }
    return packsOf;
  }();

  /// The items the voucher [voucherId] lets the player choose from.
  List<String> choicesOf(String voucherId) => _choices[voucherId] ?? const [];

  /// The packs that hold [itemId].
  List<String> packsWith(String itemId) => _packsOf[itemId] ?? const [];

  /// The game's name of a shop; the id when the table has none.
  String shopName(String shopId) => shopNames[shopId] ?? shopId;

  factory ItemExtras.fromJson(Map<String, Object?> json) {
    return ItemExtras(
      shopNames: _map(json['shopNames'], (value) => value! as String),
      shops: _map(
        json['shops'],
        (value) => _list(value, ItemShopOffer.fromJson),
      ),
      packs: _map(json['packs'], ItemPackContents.fromJson),
      vouchers: _map(
        json['vouchers'],
        (value) => _list(value, (id) => id! as String),
      ),
      sanity: _map(json['sanity'], ItemSanitySupply.fromJson),
      furniture: _map(
        json['furniture'],
        (value) => _list(value, FurniturePiece.fromJson),
      ),
      validDays: _map(json['validDays'], (value) => (value! as num).toInt()),
      operators: _map(json['operators'], (value) => value! as String),
    );
  }

  Map<String, Object?> toJson() => {
        if (shopNames.isNotEmpty) 'shopNames': shopNames,
        if (shops.isNotEmpty)
          'shops': shops.map(
            (key, value) => MapEntry(
              key,
              [for (final offer in value) offer.toJson()],
            ),
          ),
        if (packs.isNotEmpty)
          'packs': packs.map((key, value) => MapEntry(key, value.toJson())),
        if (vouchers.isNotEmpty) 'vouchers': vouchers,
        if (sanity.isNotEmpty)
          'sanity': sanity.map((key, value) => MapEntry(key, value.toJson())),
        if (furniture.isNotEmpty)
          'furniture': furniture.map(
            (key, value) => MapEntry(
              key,
              [for (final piece in value) piece.toJson()],
            ),
          ),
        if (validDays.isNotEmpty) 'validDays': validDays,
        if (operators.isNotEmpty) 'operators': operators,
      };
}

List<T> _list<T>(Object? value, T Function(Object?) convert) =>
    (value as List? ?? const []).map(convert).toList();

Map<String, T> _map<T>(Object? value, T Function(Object?) convert) => {
      for (final MapEntry(:key, :value) in (value as Map? ?? const {}).entries)
        key as String: convert(value),
    };
