import 'raw_helpers.dart';

/// The outfit sales of `shop_client_table.json`. The table has no prices.
///
/// It keeps them in two places that repeat each other in part: the banners
/// of the shop's front page (`carousels`) and its recommendation tabs
/// (`recommendList`).
class RawSkinsShopTable {
  const RawSkinsShopTable({this.sales = const []});

  final List<RawSkinSale> sales;

  factory RawSkinsShopTable.fromJson(Map<String, Object?> json) {
    final sales = <RawSkinSale>[];
    void add(
      String skinId,
      Map<String, Object?> times,
      String startKey,
      String endKey, {
      String? goodsId,
    }) {
      if (skinId.isEmpty) {
        return;
      }
      sales.add(
        RawSkinSale(
          skinId: skinId,
          start: rawInt(times, startKey),
          end: rawInt(times, endKey),
          goodsId: goodsId,
        ),
      );
    }

    for (final carousel in rawListOf(json['carousels'], (json) => json)) {
      for (final item in rawListOf(carousel['items'], (json) => json)) {
        if (rawString(item, 'cmd') == _outfitCommand) {
          add(
            rawString(item, 'skinId'),
            item,
            'startTime',
            'endTime',
            goodsId: rawString(item, 'param1'),
          );
        }
      }
    }
    for (final tab in rawListOf(json['recommendList'], (json) => json)) {
      for (final group in rawListOf(tab['groupList'], (json) => json)) {
        for (final data in rawListOf(group['dataList'], (json) => json)) {
          if (rawString(data, 'cmd') == _outfitCommand) {
            add(
              rawString(data, 'skinId'),
              tab,
              'startDatetime',
              'endDatetime',
            );
          }
        }
      }
      // A tab of a whole series lists its outfits in the template, with the
      // times they are on sale.
      final outfits = rawMap(rawMap(tab['templateParam'])['normalSkinParam']);
      for (final skinId in rawStringList(outfits['skinIds'])) {
        add(skinId, outfits, 'showStartTs', 'showEndTs');
      }
    }
    return RawSkinsShopTable(sales: sales);
  }

  static const _outfitCommand = 'SKINSHOP';
}

/// One time an outfit was on sale.
class RawSkinSale {
  const RawSkinSale({
    required this.skinId,
    required this.start,
    required this.end,
    this.goodsId,
  });

  final String skinId;

  /// Seconds since 1970.
  final int start;
  final int end;

  /// `SS_<skinId>` for the first sale, with `_r1`, `_r2` for reruns; only
  /// the banners name it.
  final String? goodsId;
}
