import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/packs/autochess.dart';
import '../../../domain/packs/events.dart';
import '../../../i18n/nexus_i18n.dart';
import '../../../ui/redesign/rd_widgets.dart';
import '../../events/events_providers.dart';
import '../../events/events_widgets.dart';
import '../../shared/number_format.dart';
import 'guide_totals.dart';
import 'guide_widgets.dart';

/// The reward track: the sum of it, and each step behind a tap.
class InfoRewards extends ConsumerStatefulWidget {
  const InfoRewards({required this.season, super.key});

  final AutochessSeason season;

  @override
  ConsumerState<InfoRewards> createState() => _InfoRewardsState();
}

class _InfoRewardsState extends ConsumerState<InfoRewards> {
  bool _showsAll = false;

  @override
  Widget build(BuildContext context) {
    final i18n = ref.watch(i18nProvider);
    final season = widget.season;
    final lookup =
        ref.watch(eventsLookupProvider).valueOrNull ?? EventsLookup.empty;
    final unit = season.pointName.isEmpty
        ? i18n.t('autochess.reward.points')
        : season.pointName;
    String points(int count) => '$unit ${formatWholeNumber(count)}';
    Widget chip(AutochessReward reward, {String? caption}) => EventRewardChip(
          reward: _rewardOf(
            season,
            id: reward.itemId,
            type: reward.itemType,
            count: reward.count,
            name: reward.name,
          ),
          lookup: lookup,
          i18n: i18n,
          caption: caption,
        );
    return RdCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          RdHeading(i18n.t('autochess.info.rewards')),
          const SizedBox(height: 4),
          GuideNote(
            [
              i18n.t('autochess.reward.steps', {
                'count': season.rewards.length,
                'points': points(season.rewards.last.points),
              }),
              if (season.rewardsRenew) i18n.t('autochess.reward.renews'),
            ].join('\n'),
          ),
          const SizedBox(height: 10),
          if (_showsAll)
            RdAutoGrid(
              minTileWidth: 210,
              gap: 8,
              children: [
                for (final reward in season.rewards)
                  chip(reward, caption: points(reward.points)),
              ],
            )
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final total in autochessRewardTotals(season.rewards))
                  chip(total),
              ],
            ),
          const SizedBox(height: 10),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: RdChip(
              key: const ValueKey('autochess-rewards-toggle'),
              label: i18n.t(
                _showsAll
                    ? 'autochess.reward.showTotals'
                    : 'autochess.reward.showSteps',
              ),
              onPressed: () => setState(() => _showsAll = !_showsAll),
            ),
          ),
        ],
      ),
    );
  }
}

/// The season's shop with its prices, and what it gives for the sum spent.
class InfoShop extends ConsumerWidget {
  const InfoShop({required this.season, super.key});

  final AutochessSeason season;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final lookup =
        ref.watch(eventsLookupProvider).valueOrNull ?? EventsLookup.empty;
    final token = season.tokenName;
    final total = autochessShopTotal(season.shop);
    Widget chip({
      required String id,
      required String type,
      required int count,
      String? name,
      String? caption,
    }) =>
        EventRewardChip(
          reward: _rewardOf(
            season,
            id: id,
            type: type,
            count: count,
            name: name,
          ),
          lookup: lookup,
          i18n: i18n,
          caption: caption,
        );
    return RdCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          RdHeading(i18n.t('autochess.info.shop')),
          const SizedBox(height: 4),
          GuideNote(
            [
              if (token.isNotEmpty)
                i18n.t('autochess.shop.token', {'name': token}),
              if (total > 0)
                i18n.t(
                  'autochess.shop.total',
                  {'total': formatWholeNumber(total)},
                ),
            ].join('\n'),
          ),
          const SizedBox(height: 10),
          RdAutoGrid(
            minTileWidth: 230,
            gap: 8,
            children: [
              for (final good in season.shop)
                chip(
                  id: good.itemId,
                  type: good.itemType,
                  count: good.count,
                  name: good.name,
                  caption: [
                    i18n.t(
                      'autochess.shop.price',
                      {'price': formatWholeNumber(good.price)},
                    ),
                    switch (good.stock) {
                      final stock? =>
                        i18n.t('autochess.shop.stock', {'count': stock}),
                      null => i18n.t('autochess.shop.unlimited'),
                    },
                  ].join(' · '),
                ),
            ],
          ),
          if (season.shopPrizes.isNotEmpty)
            GuideBlock(
              title: i18n.t('autochess.shop.prizes'),
              children: [
                RdAutoGrid(
                  minTileWidth: 230,
                  gap: 8,
                  children: [
                    for (final prize in season.shopPrizes)
                      chip(
                        id: prize.itemId,
                        type: prize.itemType,
                        count: prize.count,
                        name: prize.name,
                        caption: i18n.t(
                          'autochess.shop.spent',
                          {'count': formatWholeNumber(prize.points)},
                        ),
                      ),
                  ],
                ),
              ],
            ),
        ],
      ),
    );
  }
}

/// The season's own token is no item of the region: its name is the
/// season's.
EventReward _rewardOf(
  AutochessSeason season, {
  required String id,
  required String type,
  required int count,
  String? name,
}) =>
    EventReward(
      type: type,
      id: id,
      count: count,
      name: name ??
          (id == season.tokenId && season.tokenName.isNotEmpty
              ? season.tokenName
              : null),
    );
