import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../domain/packs/ra_anchor.dart';
import '../../../i18n/nexus_i18n.dart';
import '../../../ui/redesign/rd_widgets.dart';
import 'ra_anchor_index.dart';
import 'ra_anchor_paths.dart';
import 'ra_anchor_shops_tab.dart';
import 'ra_anchor_widgets.dart';

/// `/tools/ra/anchor/shop/:shopId`: the slots of a shop and what each can
/// offer.
class RaAnchorShopScreen extends ConsumerWidget {
  const RaAnchorShopScreen({required this.shopId, super.key});

  static const routeName = 'ra-anchor-shop';

  final String shopId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    return RaAnchorPage(
      title: (index) => switch (index?.shop(shopId)) {
        final shop? => raAnchorShopName(i18n, index!, shop),
        null => i18n.t('ra_anchor.tab.shops'),
      },
      backTab: RaAnchorTab.shops,
      builder: (context, index) => switch (index.shop(shopId)) {
        final shop? => _ShopView(index: index, shop: shop, i18n: i18n),
        null => null,
      },
    );
  }
}

class _ShopView extends StatelessWidget {
  const _ShopView({
    required this.index,
    required this.shop,
    required this.i18n,
  });

  final RaAnchorIndex index;
  final RaAnchorShop shop;
  final NexusI18n i18n;

  @override
  Widget build(BuildContext context) {
    final groups = index.slotsOf(shop);
    final titles = _titles(groups);
    final sections = [
      for (final (place, group) in groups.indexed)
        _SlotSection(index, group, titles[place], i18n),
    ];
    // The overview stands above the first half of the slots.
    final cut = sections.length ~/ 2;
    return RaAnchorColumns(
      left: [_overview(context), ...sections.take(cut)],
      right: sections.skip(cut).toList(),
    );
  }

  /// The table names no list; the kinds of its goods say what it is, and a
  /// number tells those of the same kinds apart.
  List<String> _titles(List<RaAnchorSlotGroup> groups) {
    final titles = [
      for (final group in groups)
        {
          for (final id in group.pool.weights.keys)
            if (index.good(id) case final good?)
              raAnchorLabel(i18n, 'type', index.item(good.itemId)?.type ?? ''),
        }.join(' · '),
    ];
    final seen = <String, int>{};
    return [
      for (final title in titles)
        titles.where((other) => other == title).length == 1
            ? title
            : '$title ${seen.update(title, (n) => n + 1, ifAbsent: () => 1)}',
    ];
  }

  Widget _overview(BuildContext context) {
    // The stages agree on both today; the table could tell them apart.
    final shown = {
      for (final stage in shop.stages) raAnchorShopShown(i18n, shop, stage),
    };
    final refresh = {for (final stage in shop.stages) stage.canRefresh};
    final weighted = shop.slots.any(
      (slot) => index.guide.shopPools[slot.poolId]?.guaranteed.isEmpty ?? false,
    );
    final note = RdText.small.copyWith(height: 1.5);
    return RaAnchorSection(
      title: raAnchorLabel(i18n, 'shopKind', shop.kind),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final text in shown) RdPill(label: text),
              if (refresh.length == 1)
                RdPill(
                  label: i18n.t(
                    refresh.single
                        ? 'ra_anchor.shops.refresh'
                        : 'ra_anchor.shops.noRefresh',
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Text(i18n.t('ra_anchor.shops.shownNote'), style: note),
          const SizedBox(height: 4),
          Text(i18n.t('ra_anchor.shops.priceNote'), style: note),
          if (weighted) ...[
            const SizedBox(height: 4),
            Text(i18n.t('ra_anchor.shops.shareNote'), style: note),
          ],
          RaAnchorCaption(i18n.t('ra_anchor.tab.stages')),
          RaAnchorFoldedWrap(
            i18n: i18n,
            limit: 10,
            children: [
              for (final entry in shop.stages)
                if (index.stage(entry.stageId) case final stage?)
                  RdChip(
                    label: stage.code,
                    onPressed: () => context.push(raAnchorStagePath(stage.id)),
                  ),
            ],
          ),
        ],
      ),
    );
  }
}

/// The slots that draw from one pool, with its goods.
class _SlotSection extends StatefulWidget {
  const _SlotSection(this.index, this.group, this.title, this.i18n);

  final RaAnchorIndex index;
  final RaAnchorSlotGroup group;
  final String title;
  final NexusI18n i18n;

  @override
  State<_SlotSection> createState() => _SlotSectionState();
}

class _SlotSectionState extends State<_SlotSection> {
  static const _limit = 8;
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final i18n = widget.i18n;
    final index = widget.index;
    final (:pool, :priceFactor, :count, poolId: _) = widget.group;
    final goods = [
      for (final id in pool.weights.keys)
        if (index.good(id) case final good?) good,
    ];
    final guaranteed = [
      for (final id in pool.guaranteed)
        if (index.good(id) case final good?) good,
    ];
    final folds = goods.length > _limit + 2;
    return RaAnchorSection(
      title: widget.title,
      note:
          guaranteed.isEmpty ? null : i18n.t('ra_anchor.shops.guaranteedNote'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              RdPill(
                label: i18n.t(
                  count == 1 ? 'ra_anchor.shops.slot' : 'ra_anchor.shops.slots',
                  {'count': count},
                ),
              ),
              if (priceFactor != 1)
                RdPill(
                  label: raAnchorPriceFactor(i18n, priceFactor),
                  color: RdColors.accentSoft,
                  textColor: RdColors.accentText,
                ),
            ],
          ),
          SizedBox(height: guaranteed.isEmpty ? 6 : 12),
          if (guaranteed.isNotEmpty) ...[
            RaAnchorCaption(i18n.t('ra_anchor.shops.guaranteed'), first: true),
            for (final good in guaranteed)
              RaAnchorGoodRow(index: index, good: good, i18n: i18n),
            RaAnchorCaption(
              i18n.t('ra_anchor.shops.items', {'count': goods.length}),
            ),
          ],
          for (final good in folds && !_open ? goods.take(_limit) : goods)
            RaAnchorGoodRow(
              index: index,
              good: good,
              i18n: i18n,
              share: pool.shareOf(good.id),
            ),
          if (folds) ...[
            const SizedBox(height: 4),
            RdButton(
              label: i18n.t(
                _open ? 'ra_anchor.less' : 'ra_anchor.more',
                {'count': goods.length - _limit},
              ),
              icon: _open ? Icons.expand_less : Icons.expand_more,
              onPressed: () => setState(() => _open = !_open),
            ),
          ],
        ],
      ),
    );
  }
}

/// A good with its price and stock, and how likely a slot offers it.
class RaAnchorGoodRow extends StatelessWidget {
  const RaAnchorGoodRow({
    required this.index,
    required this.good,
    required this.i18n,
    this.share,
    super.key,
  });

  final RaAnchorIndex index;
  final RaAnchorGood good;
  final NexusI18n i18n;

  /// 0 to 1; null where the table does not settle it.
  final double? share;

  @override
  Widget build(BuildContext context) {
    final item = index.item(good.itemId);
    final share = this.share;
    return Semantics(
      button: item != null,
      child: InkWell(
        key: ValueKey('ra-anchor-good-${good.id}'),
        borderRadius: BorderRadius.circular(RdRadii.control),
        onTap: item == null ? null : () => openRaAnchorItem(context, item.id),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            children: [
              RaAnchorItemIcon(item: item, size: 36),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      [
                        index.nameOf(good.itemId),
                        if (good.count > 1) '×${good.count}',
                      ].join(' '),
                      style: const TextStyle(
                        fontSize: 14,
                        height: 1.35,
                        color: RdColors.text,
                      ),
                    ),
                    Text(
                      [
                        raAnchorPrice(index, good.price, good.coinId),
                        raAnchorStock(i18n, good),
                      ].join(' · '),
                      style: RdText.small.copyWith(height: 1.4),
                    ),
                  ],
                ),
              ),
              if (share != null) ...[
                const SizedBox(width: 10),
                Text(
                  raAnchorPercent(share),
                  style: RdText.body.copyWith(fontWeight: FontWeight.w600),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
