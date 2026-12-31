import '../../../domain/packs/autochess.dart';

/// Everything [rewards] give together, one entry per item, in the order the
/// items first come up.
List<AutochessReward> autochessRewardTotals(List<AutochessReward> rewards) {
  final totals = <(String, String), AutochessReward>{};
  for (final reward in rewards) {
    totals.update(
      (reward.itemType, reward.itemId),
      (total) => AutochessReward(
        points: reward.points,
        itemId: total.itemId,
        itemType: total.itemType,
        name: total.name,
        count: total.count + reward.count,
      ),
      ifAbsent: () => reward,
    );
  }
  return totals.values.toList();
}

/// What it costs to buy every good of [shop] as often as it can be bought;
/// one without a limit is not in it.
int autochessShopTotal(List<AutochessShopGood> shop) => shop.fold(
      0,
      (total, good) => total + good.price * (good.stock ?? 0),
    );
