import '../../../core/errors/app_failure.dart';
import '../../../domain/packs/item_extras.dart';
import '../../../domain/packs/pack_spec.dart';
import '../../../raw_models/item_extras_building_data.dart';
import '../../../raw_models/item_extras_item_table.dart';

/// Shops, vouchers, packs, sanity items and furniture sets of a region; see
/// [ItemExtras].
const itemExtrasPack = ItemExtrasPackSpec();

const _itemTable = 'item_table.json';
const _buildingData = 'building_data.json';

final class ItemExtrasPackSpec extends PackSpec<ItemExtras> {
  const ItemExtrasPackSpec();

  @override
  String get id => 'item_extras';

  @override
  int get formatVersion => 1;

  @override
  List<String> get tables => const [_itemTable, _buildingData];

  @override
  Map<String, ItemExtras> normalize(PackInput input) {
    final table = RawItemExtrasTable.fromJson(_table(input, _itemTable));
    if (table.items.isEmpty) {
      throw const ParseFailure(
        'item_table.json has no `items`',
        source: _itemTable,
      );
    }
    final furniture = rawFurnitureNames(_table(input, _buildingData));
    final items = table.items;

    final shops = <String, List<ItemShopOffer>>{};
    final vouchers = <String, List<String>>{};
    for (final MapEntry(key: itemId, value: item) in items.entries) {
      final offers = [
        for (final shop in item.shops)
          if (shop.shopType.isNotEmpty)
            ItemShopOffer(shopId: shop.shopType, startTime: shop.startTs),
      ];
      if (offers.isNotEmpty) {
        shops[itemId] = offers;
      }
      final ids = [
        for (final id in item.voucherIds)
          if (items.containsKey(id)) id,
      ];
      if (ids.isNotEmpty) {
        vouchers[itemId] = ids;
      }
    }

    return {
      '': ItemExtras(
        shopNames: table.shopNames,
        shops: shops,
        vouchers: vouchers,
        packs: {
          for (final MapEntry(key: packId, value: content)
              in table.packs.entries)
            if (items.containsKey(packId)) packId: _contents(content, items),
        },
        sanity: {
          for (final MapEntry(:key, :value) in table.apSupplies.entries)
            if (items.containsKey(key))
              key: ItemSanitySupply(sanity: value.ap, expires: value.hasTs),
        },
        // One set has no item (`uni_set_dreamCastle`), so no page either.
        furniture: {
          for (final MapEntry(:key, :value) in table.furnitureSets.entries)
            if (items.containsKey(key))
              key: [
                for (final piece in value)
                  if (furniture[piece.id] case final name?)
                    FurniturePiece(name: name, count: piece.count),
              ],
        },
        validDays: {
          for (final MapEntry(:key, :value) in table.timeLimits.entries)
            if (items.containsKey(key)) key: value,
        },
        operators: {
          for (final MapEntry(:key, :value) in table.operators.entries)
            if (items.containsKey(key)) key: value,
        },
      ),
    };
  }

  /// Rewards without a row of their own are only counted: their ids say
  /// nothing to a reader.
  static ItemPackContents _contents(
    List<RawItemExtrasStack> content,
    Map<String, RawItemExtrasItem> items,
  ) {
    return ItemPackContents(
      items: [
        for (final stack in content)
          if (items.containsKey(stack.id))
            ItemPackEntry(itemId: stack.id, count: stack.count),
      ],
      otherCount: content.where((stack) => !items.containsKey(stack.id)).length,
    );
  }

  static Map<String, Object?> _table(PackInput input, String name) {
    final json = input.tables[name];
    if (json == null) {
      throw ParseFailure('$name is missing', source: name);
    }
    return json;
  }

  @override
  Map<String, Object?> encode(ItemExtras data) => data.toJson();

  @override
  ItemExtras decode(Map<String, Object?> json) => ItemExtras.fromJson(json);
}
