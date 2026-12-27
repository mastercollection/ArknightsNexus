import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../domain/packs/ra_anchor.dart';
import '../../../i18n/nexus_i18n.dart';
import '../../../ui/redesign/rd_widgets.dart';
import '../../shared/number_format.dart';
import 'ra_anchor_index.dart';
import 'ra_anchor_items_tab.dart';
import 'ra_anchor_paths.dart';
import 'ra_anchor_providers.dart';
import 'ra_anchor_widgets.dart';

/// The shops of the stages, the one of the base, and what both buy back.
class RaAnchorShopsTab extends ConsumerWidget {
  const RaAnchorShopsTab({required this.index, super.key});

  final RaAnchorIndex index;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final query = ref.watch(raAnchorQueryProvider);
    final guide = index.guide;
    final shops = index.search(guide.shops, query);
    final goods = index.search(guide.baseGoods, query);
    final sold = index.search(guide.sellPrices, query);
    final baseSold = index.search(guide.baseSellPrices, query);
    return RaAnchorSections(
      tab: RaAnchorTab.shops,
      sections: [
        RaAnchorSectionView(
          id: 'field',
          title: i18n.t('ra_anchor.buildings.field'),
          count: shops.length,
          builder: () => RaAnchorList(
            name: 'shops-field',
            i18n: i18n,
            groups: [
              for (final kind in {for (final shop in guide.shops) shop.kind})
                if ([
                  for (final shop in shops)
                    if (shop.kind == kind) shop,
                ]
                    case final group)
                  RaAnchorGroup(
                    title: raAnchorLabel(i18n, 'shopKind', kind),
                    count: group.length,
                    builder: (place) => _ShopCard(index, group[place], i18n),
                  ),
            ],
          ),
        ),
        RaAnchorSectionView(
          id: 'base',
          title: i18n.t('ra_anchor.buildings.base'),
          count: goods.length,
          builder: () => RaAnchorList(
            name: 'shops-base',
            i18n: i18n,
            groups: [
              // One heading per kind of item, as in the list of items.
              for (final type in {
                for (final good in goods) index.item(good.itemId)?.type ?? '',
              })
                if ([
                  for (final good in goods)
                    if ((index.item(good.itemId)?.type ?? '') == type) good,
                ]
                    case final group)
                  RaAnchorGroup(
                    title: raAnchorLabel(i18n, 'type', type),
                    count: group.length,
                    builder: (place) =>
                        _BaseGoodCard(index, group[place], i18n),
                  ),
            ],
          ),
        ),
        RaAnchorSectionView(
          id: 'sell',
          title: i18n.t('ra_anchor.shops.sell'),
          count: sold.length + baseSold.length,
          builder: () => RaAnchorList(
            name: 'shops-sell',
            i18n: i18n,
            groups: [
              for (final (key, prices) in [
                ('ra_anchor.shops.sellField', sold),
                ('ra_anchor.shops.sellBase', baseSold),
              ])
                RaAnchorGroup(
                  title: i18n.t(key),
                  count: prices.length,
                  minTileWidth: 300,
                  builder: (place) => _SellCard(index, prices[place]),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// The codes of the stages that have [shop].
List<String> raAnchorShopStageCodes(RaAnchorIndex index, RaAnchorShop shop) => [
      for (final stage in shop.stages)
        if (index.stage(stage.stageId) case final stage?) stage.code,
    ];

/// The table has no names for its shops: what kind it is, and the stage
/// where only one has it.
String raAnchorShopName(
  NexusI18n i18n,
  RaAnchorIndex index,
  RaAnchorShop shop,
) {
  final codes = raAnchorShopStageCodes(index, shop);
  return [
    raAnchorLabel(i18n, 'shopKind', shop.kind),
    if (codes.length == 1) codes.single,
  ].join(' · ');
}

/// `6 of 8 slots are shown`; never which ones.
String raAnchorShopShown(
  NexusI18n i18n,
  RaAnchorShop shop,
  RaAnchorShopStage stage,
) =>
    i18n.t(
      'ra_anchor.shops.shown',
      {'shown': stage.shown, 'total': shop.slots.length},
    );

/// `40 Build Part`.
String raAnchorPrice(RaAnchorIndex index, int price, String coinId) =>
    '${formatPlanNumber(price)} ${index.nameOf(coinId)}';

/// `Price modifier ×0.5`: what a slot puts on the prices of its goods.
String raAnchorPriceFactor(NexusI18n i18n, double factor) => i18n.t(
      'ra_anchor.shops.priceFactor',
      {'factor': formatPlanNumber(factor)},
    );

/// What opens a good, in the region's language where its text is one the app
/// understands.
String raAnchorUnlockText(NexusI18n i18n, RaAnchorGoodUnlock unlock) {
  if (unlock.stageCode case final code?) {
    return i18n.t('ra_anchor.condition.stage', {'code': code});
  }
  if (unlock.baseLevel case final level?) {
    return '${i18n.t('ra_anchor.baseLevel')} $level';
  }
  if (unlock.merits case final count?) {
    return i18n.t('ra_anchor.shops.unlockMerits', {'count': count});
  }
  return unlock.text;
}

/// The price of a good of the base's shop, how often it can be bought and
/// what opens it.
List<String> raAnchorBaseGoodFacts(
  NexusI18n i18n,
  RaAnchorIndex index,
  RaAnchorGood good,
) =>
    [
      if (good.count > 1) '×${good.count}',
      raAnchorPrice(index, good.price, good.coinId),
      raAnchorStock(i18n, good),
      if (good.unlock case final unlock?) raAnchorUnlockText(i18n, unlock),
    ];

String raAnchorStock(NexusI18n i18n, RaAnchorGood good) => switch (good.stock) {
      null => i18n.t('ra_anchor.shops.unlimited'),
      final stock => i18n.t('ra_anchor.shops.stock', {'count': stock}),
    };

class _ShopCard extends StatelessWidget {
  const _ShopCard(this.index, this.shop, this.i18n);

  final RaAnchorIndex index;
  final RaAnchorShop shop;
  final NexusI18n i18n;

  @override
  Widget build(BuildContext context) {
    final codes = raAnchorShopStageCodes(index, shop);
    final stage = shop.stages.first;
    return RaAnchorTapCard(
      key: ValueKey('ra-anchor-shop-${shop.id}'),
      onTap: () => context.push(raAnchorShopPath(shop.id)),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            codes.isEmpty ? raAnchorShopName(i18n, index, shop) : codes.first,
            style: RdText.body.copyWith(fontWeight: FontWeight.w600),
          ),
          if (codes.length > 1) ...[
            const SizedBox(height: 3),
            Text(
              codes.skip(1).join(' · '),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: RdText.small.copyWith(height: 1.45),
            ),
          ],
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              RdPill(label: raAnchorShopShown(i18n, shop, stage)),
              RdPill(
                label: i18n.t(
                  'ra_anchor.shops.items',
                  {'count': index.itemCountOf(shop)},
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _BaseGoodCard extends StatelessWidget {
  const _BaseGoodCard(this.index, this.good, this.i18n);

  final RaAnchorIndex index;
  final RaAnchorGood good;
  final NexusI18n i18n;

  @override
  Widget build(BuildContext context) {
    final item = index.item(good.itemId);
    if (item == null) {
      return const SizedBox.shrink();
    }
    final facts = raAnchorBaseGoodFacts(i18n, index, good);
    return RaAnchorItemCard(
      item: item,
      extra: Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          for (final (place, fact) in facts.indexed)
            place == 0
                ? RdPill(
                    label: fact,
                    color: RdColors.accentSoft,
                    textColor: RdColors.accentText,
                  )
                : RdPill(label: fact),
        ],
      ),
    );
  }
}

/// An item and what it is bought back for, in one line.
class _SellCard extends StatelessWidget {
  const _SellCard(this.index, this.price);

  final RaAnchorIndex index;
  final RaAnchorSellPrice price;

  @override
  Widget build(BuildContext context) {
    final item = index.item(price.itemId);
    return RaAnchorTapCard(
      onTap: item == null ? null : () => openRaAnchorItem(context, item.id),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      child: Row(
        children: [
          RaAnchorItemIcon(item: item, size: 32),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              [
                index.nameOf(price.itemId),
                if (price.count > 1) '×${price.count}',
              ].join(' '),
              style: const TextStyle(
                fontSize: 14,
                height: 1.35,
                color: RdColors.text,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Text(
            raAnchorPrice(index, price.price, price.coinId),
            style: RdText.caption.copyWith(fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}
