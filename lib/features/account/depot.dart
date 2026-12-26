import '../../domain/account_profile.dart';
import '../../domain/item.dart';
import '../../services/account/account_sync_parser.dart';

/// Blocks of the depot, in display order.
enum DepotGroup {
  /// What shops, headhunting and recruitment take.
  currency,

  /// `classifyType` MATERIAL without the tokens below.
  material,

  /// Tokens that raise the potential of an operator (or of a class).
  token,

  /// `classifyType` CONSUME: sanity potions, vouchers, supply packs.
  consumable,

  /// The rest of `classifyType` NORMAL: base materials, coupons.
  general,

  /// Everything the game does not show in its own depot (event items).
  other,
}

/// Item types spent in a shop, on headhunting or on recruitment: our own
/// reading of `itemType`, since the table has no class for currencies.
const _currencyTypes = {
  'GOLD',
  'DIAMOND',
  'DIAMOND_SHD',
  'HGG_SHD',
  'LGG_SHD',
  'CLASSIC_SHD',
  'EPGS_COIN',
  'REP_COIN',
  'RETRO_COIN',
  'LMTGS_COIN',
  'CRS_SHOP_COIN',
  'CRS_SHOP_COIN_V2',
  'SOCIAL_PT',
  'TKT_RECRUIT',
  'TKT_INST_FIN',
  'TKT_GACHA',
  'TKT_GACHA_10',
  'TKT_GACHA_PRSV',
  'CLASSIC_TKT_GACHA',
  'CLASSIC_TKT_GACHA_10',
  'LIMITED_TKT_GACHA_10',
  'LINKAGE_TKT_GACHA_10',
  'EXCLUSIVE_TKT_GACHA',
  'EXCLUSIVE_TKT_GACHA_10',
};

/// Purchase certificates are a currency with the `itemType` of a material.
const _purchaseCertificateId = '4006';

/// Tokens of an operator (`p_char_*`), the kernel ones (`class_p_char_*`) and
/// the ones of a class (`tier6_sniper`).
final _tokenId = RegExp(r'^((class_)?p_char|tier\d)_');

DepotGroup depotGroupOf(ItemEntry item) {
  if (item.itemId == _purchaseCertificateId ||
      _currencyTypes.contains(item.itemType.toUpperCase())) {
    return DepotGroup.currency;
  }
  return switch (item.classifyType.toUpperCase()) {
    'MATERIAL' => _tokenId.hasMatch(item.itemId) ||
            item.itemType.toUpperCase() == 'VOUCHER_FULL_POTENTIAL'
        ? DepotGroup.token
        : DepotGroup.material,
    'CONSUME' => DepotGroup.consumable,
    'NORMAL' => DepotGroup.general,
    _ => DepotGroup.other,
  };
}

/// The items somebody has, by group.
class Depot {
  const Depot._({
    required this.groups,
    required this.kinds,
    required this.unknown,
  });

  /// [items] are the region's; [counts] the stored amounts. The three
  /// currencies [profile] carries stand in when the counts have none of them.
  /// An import stores them with the counts, and an amount the user sets to 0
  /// leaves the counts: with one of them there, a missing one is used up.
  factory Depot.of(
    Iterable<ItemEntry> items,
    Map<String, int> counts, {
    AccountProfile? profile,
  }) {
    final currencies = {
      if (profile != null) ...{
        lmdItemId: profile.gold,
        orundumItemId: profile.orundum,
        originiumItemId: profile.originium,
      },
    };
    final amounts = {
      if (!currencies.keys.any(counts.containsKey)) ...currencies,
      ...counts,
    }..removeWhere((id, count) => count <= 0);

    final groups = {
      for (final group in DepotGroup.values) group: <ItemEntry>[],
    };
    final known = <String>{};
    for (final item in items) {
      final count = amounts[item.itemId];
      if (count != null && known.add(item.itemId)) {
        groups[depotGroupOf(item)]!.add(item.copyWith(ownedCount: count));
      }
    }
    for (final entries in groups.values) {
      // The game's own order; hidden items all have the same number.
      entries.sort((left, right) {
        final byOrder = left.sortId.compareTo(right.sortId);
        return byOrder != 0 ? byOrder : left.itemId.compareTo(right.itemId);
      });
    }
    groups.removeWhere((group, entries) => entries.isEmpty);
    return Depot._(
      groups: groups,
      kinds: known.length,
      unknown: amounts.length - known.length,
    );
  }

  /// Only groups with items; `ItemEntry.ownedCount` is the amount.
  final Map<DepotGroup, List<ItemEntry>> groups;

  /// Kinds of items in [groups].
  final int kinds;

  /// Kinds with an amount that the region's item data does not have.
  final int unknown;

  bool get isEmpty => kinds == 0 && unknown == 0;
}
