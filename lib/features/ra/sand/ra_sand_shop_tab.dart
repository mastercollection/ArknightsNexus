import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../domain/packs/ra_sand.dart';
import '../../../i18n/nexus_i18n.dart';
import '../../../ui/redesign/rd_widgets.dart';
import 'ra_sand_providers.dart';
import 'ra_sand_routes.dart';
import 'ra_sand_widgets.dart';

/// What the trading post can come up with, by item.
class RaSandShopTab extends ConsumerWidget {
  const RaSandShopTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final search = ref.watch(raSandSearchProvider)!;
    final goods = search.goods();
    return goods.isEmpty
        ? RaSandNothing(i18n: i18n)
        : RaSandList(
            name: 'shop',
            groups: [
              RaSandGroup(
                header: RaSandHeader(
                  title: i18n.t('ra_sand.tab.shop'),
                  count: goods.length,
                  note: i18n.t('ra_sand.shop.note'),
                ),
                count: goods.length,
                builder: (context, index) {
                  final (itemId, offers) = goods[index];
                  final item = search.catalogue.item(itemId);
                  return RaSandCard(
                    key: ValueKey('ra-sand-good-$itemId'),
                    onTap: () => context.push(raSandItemPath(itemId)),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          children: [
                            RaSandItemIcon(
                              item: item,
                              trapId: raSandTrapOf(search.catalogue, itemId),
                              size: 32,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                item?.name ?? itemId,
                                style:
                                    RdText.sectionTitle.copyWith(fontSize: 14),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        RaSandPrices(
                          catalogue: search.catalogue,
                          offers: offers,
                        ),
                      ],
                    ),
                  );
                },
              ),
            ],
          );
  }
}

/// The prices of one item: a line per coin, `×10 100` for ten at 100.
class RaSandPrices extends StatelessWidget {
  const RaSandPrices({
    required this.catalogue,
    required this.offers,
    super.key,
  });

  final RaSandCatalogue catalogue;
  final List<RaSandOffer> offers;

  @override
  Widget build(BuildContext context) {
    final coins = <String, List<RaSandOffer>>{};
    for (final offer in offers) {
      (coins[offer.coinId] ??= []).add(offer);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final MapEntry(key: coin, value: offers) in coins.entries)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(catalogue.nameOf(coin), style: RdText.small),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final offer in offers)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: RdColors.surface3,
                          borderRadius: BorderRadius.circular(RdRadii.chip),
                        ),
                        child: Text.rich(
                          TextSpan(
                            children: [
                              TextSpan(
                                text: '×${offer.count}  ',
                                style: const TextStyle(color: RdColors.text3),
                              ),
                              TextSpan(text: '${offer.price}'),
                            ],
                          ),
                          style: RdText.mono(
                            fontSize: 12.5,
                            color: RdColors.text,
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
      ],
    );
  }
}
